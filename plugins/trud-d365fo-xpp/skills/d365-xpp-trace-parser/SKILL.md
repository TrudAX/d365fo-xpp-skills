---
name: d365-xpp-trace-parser
description: Read a D365 F&O (AX7) trace imported into a Trace Parser SQL database - which statement wrote a value, its bind values and call stack, which methods ran in what order. Use when the user captured a trace (.etl) and asks why a field got a value, which code created or changed a record, what a batch job or wave did, or says "read the trace", "the trace is imported", "find in the trace where X was set", "link the trace to the X++ logic".
---

# D365FO trace analysis from the Trace Parser database

Trace Parser imports a trace into an ordinary SQL Server database: every X++ call, every SQL statement that reached the database and, when the trace was captured with SQL parameter values, the values each statement bound. Questions like "which code set `WorkTemplateCode` on this record?" take hours in the Trace Parser UI and seconds in SQL: find the statement that wrote the value, then its X++ call stack, then read those methods in the source.

Everything here except the import reads the database with `SELECT` only. The schema and more queries are in `references/trace-schema.md`. The recipes, the helper spec and the facts below were run and checked on a Trace Parser 7.0 database holding a 2.7-million-line wave-processing batch trace and an interactive form trace.

## Before you start

- **The trace must include SQL parameter values** (Settings > Trace: *Include SQL parameter values*). Without it the statements are there, but no values.
- **It must be imported into a Trace Parser database,** in the Trace Parser desktop app or [from the command line](#importing-a-trace).
- **Have the X++ source of the same code version** (`PackagesLocalDirectory`): the trace gives method names, not code.
- Ask the user what they already know: the record (work id, order number, RecId), the field, and which trace (name or time).

## Importing a trace

From PowerShell (Git Bash rewrites arguments that start with `/`), into an existing Trace Parser database:

```
& "C:\Program Files (x86)\Microsoft Dynamics Trace Parser\Microsoft.Dynamics.AX.Tracing.TraceParser.exe" /consoleonly /server=localhost /database=<trace database> "/import=<file>.etl" "/log=<log file>" | Out-String
```

- The pipe makes PowerShell wait for the program. Run it in the background: a 419 MB trace (18 million lines) took 17 minutes to read, and then much longer to move into `TraceLines`.
- **Don't trust the exit code or "Trace has been imported".** A failed import, such as a wrong file path, returns 0 and prints both that text and an `Error:` line, and it leaves an empty row in `Traces`. Check the output for `Error:`.
- **You can query before the import ends.** While the rows are moving, `dbo.StageTraceLines` already holds every line, with the same columns as `TraceLines`, and `MethodNames`, `QueryStatements` and `QueryBindParameters` are filled. Run the recipes on it, with `WITH (NOLOCK)`.

## Running the queries

Save each query as a `.sql` file under `%TEMP%` and run `sqlcmd -S <server> -E -d <database> -W -s "|" -i <file>`. The server is usually the local default instance, `.`. Set the values in the `DECLARE` lines at the top of each recipe.

- `-W` cuts text columns at 256 characters. To read a whole statement, run without `-W` and with `-y 0` (the two can't be combined).
- Non-ASCII values print as `?` on the console. Write them to a Unicode file with `-u -o <file>` and read that.
- If `sqlcmd` isn't on the PATH, it is in `C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\<version>\Tools\Binn\`.
- Recipes with optional filters (`@thread = 0 OR ...`) end with `OPTION (RECOMPILE)`: without it SQL Server can't seek on the thread and the query is several times slower.

**Find the database** (run in `master`). Use the one it returns; if it returns several, ask which holds the trace:

```sql
SELECT d.name FROM sys.databases d
WHERE d.state = 0 AND d.database_id > 4 AND HAS_DBACCESS(d.name) = 1
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.TraceLines') IS NOT NULL
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.QueryBindParameters') IS NOT NULL
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.Traces') IS NOT NULL;
```

## Steps

1. **Find the trace and the thread** (recipes *Traces* and *Sessions and busiest threads*). A batch job, wave or posting usually runs in one thread that holds most of the lines, with a `BatchRun` method as its main call. `Thread` is `UserSessionProcessThreadId`, the value every other query takes.
2. **Find the statement that wrote the value**, with the `Find-TraceBind` helper (see Helpers):
   - Table and column known: the recipe *Statements on a table* lists the statements; then `-TraceId 3 -Table WHSWORKTABLE -Operation Insert -Columns WORKID,WORKTEMPLATECODE -Filter 'WORKID=WORK-000123'` prints each call with its values.
   - Only a value known: `-TraceId 3 -Value 'WORK-000123'` finds every table and column it was bound to, or written into as a literal, in time order. Values written to temporary or staging tables first (`*TMP*`) often show where the decision was made.
   - **Later changes go by RecId.** Updates and deletes usually bind only `RECID` (and `RECVERSION`), not the work or order number. Get the record's RecId from its insert (`-Columns WORKID,RECID`), then `-Table WHSWORKTABLE -Operation Write -Filter 'RECID=5637150001'` prints its insert, updates and delete as one history.
   Every row has the **TraceLineId** of the call.
3. **Get the call stack** of that line (recipe *Call stack*). Read the confirmed chain from the bottom up: the statement, the table method (`insert`, `update`), the business methods that called it.
4. **See what ran around it** (recipe *Methods in run order*): a class's methods in the order they first ran, with call counts. Pick the business class of the chain: when the statement came from an event handler or a table method, that is the class a frame or two above it. Loops show up as high counts between two sequence numbers. The per-call variant gives each call's TraceLineId, for its own call stack.
5. **Read the X++.** Open the methods from the stack in `PackagesLocalDirectory\<Package>\<Model>\AxClass\<Class>.xml` and the matching extensions (the `d365-xpp-xref` skill finds callers and extension classes). Find the line that assigns the field and match each condition with the values in the trace.
6. **Confirm with the data** of the environment the trace came from before you explain the cause: the final record should match the last value the trace wrote.
7. **Report** the chain of methods, the method and condition that decided the value, and the evidence: trace line ids, statement hashes and values.

## Recipes

### Traces

```sql
SELECT t.TraceId, t.TraceName, t.TimeStampBegin, t.TimeStampEnd,
       (SELECT COUNT(*) FROM dbo.UserSessionProcessThreads p WHERE p.TraceId = t.TraceId) AS Threads
FROM dbo.Traces t ORDER BY t.TraceId;
```

### Sessions and busiest threads

`MainMethod` is the thread's longest top-level X++ call.

```sql
DECLARE @trace int = 3;
SELECT us.SessionId, us.SessionName, u.UserName, COUNT(*) AS Threads
FROM dbo.UserSessions us
JOIN dbo.Users u ON u.UserId = us.UserId
JOIN dbo.UserSessionProcessThreads p ON p.SessionId = us.SessionId AND p.TraceId = us.TraceId
WHERE us.TraceId = @trace
GROUP BY us.SessionId, us.SessionName, u.UserName ORDER BY us.SessionId;

SELECT TOP 20 x.Thread, x.SessionId, x.Lines, x.SqlLines, x.FirstSeq, x.LastSeq,
       CAST(f.InclusiveDurationNano / 10000.0 AS decimal(18,1)) AS MainMs, f.Name AS MainMethod
FROM (SELECT p.UserSessionProcessThreadId AS Thread, p.SessionId, COUNT_BIG(*) AS Lines,
             SUM(CASE WHEN tl.CallTypeId = 64 THEN 1 ELSE 0 END) AS SqlLines,
             MIN(tl.Sequence) AS FirstSeq, MAX(tl.Sequence) AS LastSeq
      FROM dbo.UserSessionProcessThreads p
      JOIN dbo.TraceLines tl ON tl.UserSessionProcessThreadId = p.UserSessionProcessThreadId
      WHERE p.TraceId = @trace
      GROUP BY p.UserSessionProcessThreadId, p.SessionId) x
OUTER APPLY (SELECT TOP 1 mn.Name, t1.InclusiveDurationNano
             FROM dbo.TraceLines t1 JOIN dbo.MethodNames mn ON mn.MethodHash = t1.MethodHash
             WHERE t1.UserSessionProcessThreadId = x.Thread AND t1.CallTypeId = 8 AND t1.ParentSequence = 0
             ORDER BY t1.InclusiveDurationNano DESC) f
ORDER BY x.Lines DESC;
```

### Statements on a table

The write statements on a table with their call counts. `@table` is a LIKE pattern: `TEMPDB."DBO".T12345%` for a TempDB table. The `UPDATE T1 ... FROM` and `DELETE <table> FROM` forms are `update_recordset` and `delete_from` with a join or index hint; a filter on `UPDATE <table>` and `DELETE FROM <table>` alone misses them. For reads, use `SELECT %` with `% FROM <table> %` or `% JOIN <table> %`.

```sql
DECLARE @trace int = 3, @thread int = 0, @table varchar(300) = 'WHSWORKTABLE';
SELECT qs.QueryStatementHash, COUNT_BIG(*) AS Calls, MIN(tl.Sequence) AS FirstSeq, LEFT(MIN(qs.Statement), 250) AS Statement
FROM dbo.QueryStatements qs
JOIN dbo.TraceLines tl ON tl.QueryStatementHash = qs.QueryStatementHash AND tl.CallTypeId = 64
JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
WHERE (qs.Statement LIKE 'INSERT INTO ' + @table + ' %'
    OR qs.Statement LIKE 'UPDATE ' + @table + ' %' OR qs.Statement LIKE 'UPDATE T1 SET % FROM ' + @table + ' T1 %'
    OR qs.Statement LIKE 'DELETE FROM ' + @table + ' %' OR qs.Statement LIKE 'DELETE ' + @table + ' FROM %')
  AND (@thread = 0 OR tl.UserSessionProcessThreadId = @thread)
GROUP BY qs.QueryStatementHash
ORDER BY MIN(tl.Sequence)
OPTION (RECOMPILE);
```

### Methods in run order

Methods matching a LIKE pattern, in the order they first ran in each thread. `FirstSeq`/`LastSeq` show which calls happened inside another call (its `Sequence`..`SequenceEnd` range). `TotalMs` of nested or recursive calls overlaps. For one row per call, select `tl.TraceLineId, tl.UserSessionProcessThreadId, tl.Sequence, tl.SequenceEnd`, the duration, `tl.DatabaseCalls` and `mn.Name` without `GROUP BY`, ordered by thread and `Sequence`.

```sql
DECLARE @trace int = 3, @thread int = 0;
DECLARE @name nvarchar(400) = N'WhsWorkCreate::%', @exclude nvarchar(400) = N'%::parm%';
SELECT TOP 300 tl.UserSessionProcessThreadId AS Thread, COUNT_BIG(*) AS Calls,
       MIN(tl.Sequence) AS FirstSeq, MAX(tl.Sequence) AS LastSeq,
       CAST(SUM(tl.InclusiveDurationNano) / 10000.0 AS decimal(18,1)) AS TotalMs, mn.Name
FROM dbo.TraceLines tl
JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
JOIN dbo.MethodNames mn ON mn.MethodHash = tl.MethodHash
WHERE tl.CallTypeId = 8 AND mn.Name LIKE @name AND mn.Name NOT LIKE @exclude
  AND (@thread = 0 OR tl.UserSessionProcessThreadId = @thread)
GROUP BY tl.UserSessionProcessThreadId, mn.Name
ORDER BY tl.UserSessionProcessThreadId, MIN(tl.Sequence)
OPTION (RECOMPILE);
```

### Call stack

The X++ call stack of one trace line (an SQL statement or a method call), outermost first. `Part` 3 is the **confirmed chain**: it follows `ParentSequence` from the line upward through the X++ calls that enclose it, so every frame is the caller of the next. Runs of 3 or more identical frames (kernel recursion such as `PropertyChange::::::`) print once with a count.

When the chain stops short of the thread root (see Gotchas: batch traces), `Part` 1 says where it was cut, and `Part` 2 lists the **unconfirmed** enclosing calls above it: X++ calls of the same thread whose `Sequence`..`SequenceEnd` range encloses the top of the chain. The real callers are among them, but so are calls that had already returned and only look open. Names that occur 3 or more times there are such calls (lock helpers in a loop) and are collapsed into one row. Decide the real callers from the X++ source and the call order. No `Part` 1 row means the chain reaches the thread root. Add patterns to the `Noise` expression when a lock helper of your feature floods the list.

```sql
DECLARE @line bigint = 812345;
DECLARE @thread int, @seq int;
SELECT @thread = UserSessionProcessThreadId, @seq = Sequence FROM dbo.TraceLines WHERE TraceLineId = @line;

WITH enc AS (            -- X++ calls whose range encloses the line; Noise = lock keep-alive and finalizer frames
    SELECT tl.TraceLineId, tl.Sequence, tl.ParentSequence, tl.InclusiveDurationNano, mn.Name,
           CASE WHEN mn.Name LIKE 'ReqReaderWriterLock%' OR mn.Name LIKE 'ReqInstrumentationLoggerReqReaderWriterLock%'
                  OR mn.Name LIKE 'Connection::%' OR mn.Name LIKE 'SysInstrumentation%' THEN 1 ELSE 0 END AS Noise
    FROM dbo.TraceLines tl JOIN dbo.MethodNames mn ON mn.MethodHash = tl.MethodHash
    WHERE tl.UserSessionProcessThreadId = @thread AND tl.CallTypeId = 8
      AND tl.Sequence < @seq AND tl.SequenceEnd >= @seq),
chain AS (               -- confirmed chain: follow ParentSequence through enc, stop at noise
    SELECT 0 AS Up, tl.TraceLineId, tl.Sequence, tl.ParentSequence, tl.InclusiveDurationNano,
           CAST(COALESCE(mn.Name, LEFT(qs.Statement, 200)) AS nvarchar(400)) AS Name
    FROM dbo.TraceLines tl
    LEFT JOIN dbo.MethodNames mn ON mn.MethodHash = tl.MethodHash
    LEFT JOIN dbo.QueryStatements qs ON qs.QueryStatementHash = tl.QueryStatementHash AND tl.CallTypeId = 64
    WHERE tl.TraceLineId = @line
    UNION ALL
    SELECT c.Up + 1, e.TraceLineId, e.Sequence, e.ParentSequence, e.InclusiveDurationNano, CAST(e.Name AS nvarchar(400))
    FROM chain c JOIN enc e ON e.Sequence = c.ParentSequence AND e.Noise = 0),
top1 AS (SELECT TOP 1 Sequence, ParentSequence FROM chain ORDER BY Up DESC),
above AS (               -- unconfirmed: enclosing calls above the chain, only when it stops short of the root
    SELECT e.*, COUNT(*) OVER (PARTITION BY e.Name) AS Cnt
    FROM enc e CROSS JOIN top1 t
    WHERE e.Noise = 0 AND e.Sequence < t.Sequence AND t.ParentSequence <> 0),
runs AS (                -- runs of identical frames in the chain
    SELECT c.*, COUNT(*) OVER (PARTITION BY c.Name, c.Grp) AS RunLen
    FROM (SELECT ch.*, ch.Up - ROW_NUMBER() OVER (PARTITION BY ch.Name ORDER BY ch.Up) AS Grp FROM chain ch) c)
SELECT 1 AS Part, t.ParentSequence AS Sequence, NULL AS InclMs, p.TraceLineId,
       'CHAIN CUT at parent: ' + COALESCE(mn.Name, '(no enclosing X++ call)') AS Name
FROM top1 t
LEFT JOIN dbo.TraceLines p ON p.UserSessionProcessThreadId = @thread AND p.Sequence = t.ParentSequence
LEFT JOIN dbo.MethodNames mn ON mn.MethodHash = p.MethodHash
WHERE t.ParentSequence <> 0
UNION ALL
SELECT 2, a.Sequence, CAST(a.InclusiveDurationNano / 10000.0 AS decimal(18,1)), a.TraceLineId, a.Name
FROM above a WHERE a.Cnt < 3
UNION ALL
SELECT 2, MIN(a.Sequence), NULL, NULL, 'COLLAPSED x' + CAST(COUNT(*) AS varchar(10)) + ' ' + a.Name
FROM above a WHERE a.Cnt >= 3 GROUP BY a.Name
UNION ALL
SELECT 3, r.Sequence, CAST(r.InclusiveDurationNano / 10000.0 AS decimal(18,1)), r.TraceLineId, r.Name
FROM runs r WHERE r.RunLen < 3
UNION ALL
SELECT 3, MIN(r.Sequence), CAST(MAX(r.InclusiveDurationNano) / 10000.0 AS decimal(18,1)), MIN(r.TraceLineId),
       r.Name + ' (x' + CAST(COUNT(*) AS varchar(10)) + ' nested)'
FROM runs r WHERE r.RunLen >= 3 GROUP BY r.Name, r.Grp
ORDER BY Part, Sequence
OPTION (MAXRECURSION 0);
```

## Helpers

`Find-TraceBind` names the bind values of SQL calls by column, which takes parsing the statement text; its spec is `references/Find-TraceBind.md`. Modes: `-Table` (calls on a table with chosen columns and a `-Filter`), `-Value` (where a value was bound or written as a literal) and `-TraceLineId` (all parameters of one call).

- **Location:** `%USERPROFILE%\.d365-xpp\helpers\Find-TraceBind.ps1`, unless the project instructions (CLAUDE.md or AGENTS.md) name another helper folder (for example a team folder in the repository); a helper found there is used as it is.
- **Revision:** the spec starts with `Spec revision: <n>`, the helper with `# Find-TraceBind - spec revision <n>`. If the helper is missing or its revision differs, write it from the spec (tell the user the path), then run the spec's acceptance checks before relying on it. Only the latest revision matters.
- **Rules:** Windows PowerShell 5.1 syntax, ASCII-only source, a short tab-separated report, exit codes 0 = rows found, 1 = nothing found, 2 = setup failure. It writes no files.
- **Run:** `powershell.exe -NoProfile -File "<path>\Find-TraceBind.ps1" -TraceId 3 -Value 'WORK-000123'`, or call it with `&` from PowerShell. Add `-Database` (and `-Server`) when the server has more than one Trace Parser database. If the execution policy blocks a local script, tell the user rather than changing the policy.
- **Bugs:** when you find and fix a bug in the helper, tell the user that the spec needs the same fix.

## Reading the output

- **Value columns of `-Table`:** `-` means the statement doesn't bind that column (it may be a literal in the SQL text); empty means it's bound but empty, or the call captured no values at all (its Op is marked `!` and a `NOTE:` line lists it: no filter can match it, so check it by hand when a record's history has a gap). A statement that doesn't bind a `-Filter` column is skipped, so `-Filter 'COL=*'` keeps only statements that set `COL`.
- **Parameter names:** positions follow the `?` placeholders. `INSERT ... VALUES` uses the column list; `INSERT ... SELECT` (`insert_recordset`) maps the n-th select item to the n-th insert column; everything else uses the column compared with the `?` (`SET STATUS=?`, `WHERE T1.ITEMID=?`, `SET QTY=(QTY+?)`). A repeated column becomes `COLUMN#2` (`RECVERSION` in `SET`, `RECVERSION#2` in `WHERE`); an aliased one is also reachable as `T2.COLUMN`. In an `insert_recordset`, a `?` after the select list keeps its alias (`T2.WAVEID`): it filters the source, it isn't an inserted value. Unnamed positions print as `?<n>`.
- **`!` after the Op:** the call captured a different number of values than the statement has placeholders; don't trust its mapping.
- **`literal` rows of `-Value`:** the value is in the statement text, not bound. Each such statement has its own hash, usually one call.

## Gotchas

- **Durations aren't nanoseconds.** `TraceLines.TimeStamp` is a Windows FILETIME (100-ns ticks, UTC), and the `*DurationNano` columns use the same 100-ns unit: `InclusiveDurationNano = TimeStampEnd - TimeStamp` on every completed X++ call. Divide by 10,000 for milliseconds. SQL views that divide by 1,000,000 show times 10 times too small. SQL lines have `TimeStampEnd = 0` but a duration. `Traces.TimeStampBegin`/`End` are local time, not UTC.
- **`Sequence` is trace-wide.** It's unique in the whole trace and follows time across threads, so `FirstSeq` orders events from different threads. `TraceLineId` doesn't: order by `Sequence`. `UserSessions` is identified by `(SessionId, TraceId)`: session numbers repeat in every trace in the database, so always filter by trace.
- **Batch traces break the parent links.** Lock keep-alive threads (`ReqReaderWriterLock...`, used by wave processing, MRP and other parallel batch work) and finalizers (`Connection::finalize`) are recorded inside the same thread. After the first lock, the parent links of later calls can point into those frames, so the confirmed chain may be only the last few frames, and calls that already returned look open. Confirm the callers in the source.
- **Not every value is a bind value.** The kernel writes `DATAAREAID`, `PARTITION` and constants into the SQL text as literals, and `insert_recordset` writes the X++ variables of its select list as literals (`N'WAVE-000123' AS F3`). `-Value` finds those as `literal` rows. Enums and booleans appear as integers, reals in scientific notation (`1.2E1` for 12, `1.E0` for 1: filter on that form); `date` and `utcdatetime` values as the date part only, without leading zeros (`2026-4-3`).
- **Physical names.** The SQL text uses upper-case physical table names. TempDB temporary tables get generated names such as `TEMPDB."DBO".T12345<SERVER>_<session>_<guid>`, and their inserts return `RECID` through `OUTPUT INSERTED.RECID` instead of binding it. In-memory temporary tables never reach SQL, so they aren't in the trace at all; regular tables named `...Tmp...` are traced normally.
- **Direct SQL is scrubbed.** Statements run through the `Statement` class appear as `<SCRUBBED DIRECT SQL QUERY>`; their bind values can still be there.
- **SQL lines vs X++ lines.** SQL statements are trace lines with `CallTypeId = 64` and carry the bind values; X++ methods are `CallTypeId = 8`. The X++ method that issued a statement also carries its statement hash, so don't count both when you count executions.
- **Reads that never reached the database leave no SQL line.** A `find` served from the record cache, or a select the cache answered, shows only as an X++ call. The X++ line's `DatabaseCalls` counts the statements under it: when it is 0, the data came from a cache.
- **Millions of `Execution time use of reflection.` events** made up almost all of one 18-million-line trace. They came from X++ creating a record buffer per row in a loop over 200,000 rows. When they dominate, look for the method with the highest exclusive time, not for slow SQL.
- **Large traces are fine.** The recipes and the helper take a few seconds on a 2.7-million-line trace. Narrow with the thread, the operation, a filter and `TOP` rather than printing everything.
