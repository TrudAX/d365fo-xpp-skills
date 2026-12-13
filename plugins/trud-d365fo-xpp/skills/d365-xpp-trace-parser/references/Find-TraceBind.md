Spec revision: 1

# Find-TraceBind helper

Names the bind values of SQL calls in a Trace Parser database by the column they were bound to. The database stores a call's values only by position (`QueryBindParameters.ParameterIndex`), so "which value went into `WORKTEMPLATECODE`" means parsing the statement text, and an insert binds 40 or more values. Three modes:

- **Table:** every call of the statements that write (or read) a table, with the values of chosen columns, filtered by column values, in time order.
- **Value:** every statement and column a value was bound to, plus statements that carry it as a literal in their text, in time order.
- **Line:** all parameters of one SQL call, by name.

Read-only: `SELECT` statements only, Windows authentication.

## Parameters

| Parameter | Meaning |
|---|---|
| `-TraceId <int>` | `Traces.TraceId`. Required in Table and Value mode. |
| `-Table <name>` | Table mode. Physical name as in the SQL text, case-insensitive, `*` wildcard (`'TEMPDB."DBO".T12345*'` for a TempDB table; `TEMPDB.DBO.T12345*` is accepted too, because `powershell.exe -File` drops the double quotes). |
| `-Columns <list>` | Table mode. Columns to print, or `*` for every parameter as `NAME=value`. Without `-Columns` and `-Filter`: `*`. |
| `-Filter <text>` | Table mode. `COL=value;COL2=A*`: `;` between conditions, `*` the only wildcard, case-insensitive. Filter columns are printed too. |
| `-Value <text>` | Value mode. Exact value, or a pattern with `*`. |
| `-TraceLineId <long>` | Line mode. An SQL trace line (`CallTypeId` 64). |
| `-Operation` | `Write` (Insert, Update, Delete), `Insert`, `Update`, `Delete`, `Select`, `Any`. Default `Write` in Table mode, `Any` in Value mode. |
| `-Thread <int>` | Only this `UserSessionProcessThreadId`. 0 = all. |
| `-StatementHash <long>` | Table mode: only this statement. |
| `-Top <int>` | Rows to print. Default 500 (Table), 200 (Value). |
| `-Server`, `-Database`, `-TimeoutSeconds` | Default `.`, auto-detect, 300. |

Exactly one of `-Table`, `-Value`, `-TraceLineId`. Declare `-Columns` as a string array and split every element on commas: `powershell -File` passes `-Columns WORKID,RECID` as one string.

## Output

Tab-separated, a summary line first. Table mode:

```
Calls on 'WHSWORKTABLE' in trace 3 where WORKID=WORK-000123: 2. '-' = column not bound by that statement.
TraceLineId	Thread	Sequence	Op	StatementHash	WORKID	RECID	WORKTEMPLATECODE
812345	57	1203456	INSERT	-1234567890123456789	WORK-000123	5637150001	Pick to stage
812991	57	1204210	UPDATE	4567890123456789012	-	5637150001	-
```

With `-Columns *` the value columns become one `Parameters` column, `ACTUALTIME=0 | AUTOEXECUTE=0 | ...`, with unnamed positions as `?7=value`. When rows were cut, the summary adds `(showing N, raise -Top)`. When calls are marked `!` (Table mode step 5), a `WARNING:` line follows the summary with their number, and a `NOTE:` line lists the calls that captured no values.

Value mode (`Kind` is `bind` or `literal`; `Value` is a sample of the matching value):

```
Value 'WORK-000123' in Any statements of trace 3: 3 row(s).
Kind	Op	Table	Column	Calls	Threads	FirstSeq	FirstTraceLineId	StatementHash	Value
literal	INSERT	WHSTMPWORKLINE	WORKID	1	1	1201100	811020	-6123450009876543210	'WORK-000123'
bind	INSERT	WHSWORKTABLE	WORKID	1	1	1203456	812345	-1234567890123456789	WORK-000123
bind	INSERT	WHSWORKLINE	WORKID	2	1	1203901	812402	7712345000123456780	WORK-000123
```

Line mode:

```
Trace line 812345 (thread 57, sequence 1203456): INSERT WHSWORKTABLE, statement -1234567890123456789, 45 placeholders, 45 values.
Index	Name	Value
0	ACTUALTIME	0
```

Exit codes: 0 = rows found; 1 = nothing found (no statement on the table, no call passed the filter, value not found, line not found or not an SQL line); 2 = setup failure (database not found or not unique, connection or query error, bad `-Filter`, no mode or two modes, no `-TraceId`). On exit 2 print `ERROR: ...` and what to pass.

## Facts

- Connect with `System.Data.SqlClient.SqlConnection`, connection string `Server=<server>;Database=<db>;Integrated Security=SSPI;Application Name=d365-xpp-trace-parser;ConnectRetryCount=0` (without the last setting a wrong database name fails after 10 s instead of at once). Pass every value (trace, thread, hash, table pattern, value) as a command parameter (`Parameters.AddWithValue`), never concatenated into the SQL. Prefix each batch with `SET NOCOUNT ON;` and set `CommandTimeout`.
- Without `-Database`, connect to `master` and run the discovery query below. Use the database when exactly one is returned, otherwise exit 2 listing the names found.
- Values are stored per SQL trace line (`CallTypeId` 64) in `QueryBindParameters (TraceLineId, ParameterIndex, BindValue)`. `ParameterIndex` is 0-based and follows the order of the `?` placeholders in `QueryStatements.Statement`. Values exist only when the trace was captured with *Include SQL parameter values*.
- Bind values are text: enums and booleans as integers, reals in scientific notation (`1.2E1` for 12, `1.E0` for 1, `-4.19E0`), `date` and `utcdatetime` as the date part only, without leading zeros (`2026-4-3`).
- The kernel's `INSERT ... VALUES` binds every column of its column list, `DATAAREAID`, `PARTITION` and `RECVERSION` included (all 51 such statements in a test trace). Regular tables have `RECID` in the list. TempDB tables don't: their statement reads it back with `OUTPUT  INSERTED.RECID` (two spaces in the real text) between the column list and `VALUES`.
- `insert_recordset` (`INSERT INTO T (cols) SELECT ...`) writes the X++ variables of its select list as literals (`N'WAVE-000123' AS F3`, `5637144576 AS PARTITION`); only some items are `?`. Those values aren't in `QueryBindParameters`, and each distinct set of values makes a new statement hash. This is why Value mode also searches the statement text. The `?` after the select list (joins, `WHERE`) filter the source tables, not the inserted columns.
- Write statement shapes seen in practice:
  - `INSERT INTO <TABLE> (...) VALUES (...)`, `INSERT INTO <TABLE> (...) OUTPUT INSERTED.RECID VALUES (...)`, `INSERT INTO <TABLE> (...) SELECT ...`;
  - `UPDATE <TABLE> SET ... WHERE ...`, and for `update_recordset` with a join or an index hint `UPDATE T1 SET ... FROM <TABLE> T1 ...`;
  - `DELETE FROM <TABLE> WHERE ...`, and for `delete_from` with an index hint `DELETE <TABLE> FROM <TABLE> WITH( INDEX(...)) WHERE ...`.
- Other first words occur and their placeholders stay unnamed: `{CALL` (stored procedures), `EXECUTE`, `TRUNCATE`, `DECLARE`, and `<SCRUBBED DIRECT SQL QUERY>`, which replaces the text of direct SQL (the `Statement` class) and can still have bind values.
- `COL LIKE ? ESCAPE '\'` is common. `IN (?,?)` and `BETWEEN ?` were not seen.
- A call can capture a different number of values than its statement has placeholders (rare: `SELECT @@SPID`, scrubbed statements), or none at all, even for a write. Its mapping can't be trusted.

## SQL

Database discovery (in `master`):

```sql
SELECT d.name FROM sys.databases d
WHERE d.state = 0 AND d.database_id > 4 AND HAS_DBACCESS(d.name) = 1
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.TraceLines') IS NOT NULL
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.QueryBindParameters') IS NOT NULL
  AND OBJECT_ID(QUOTENAME(d.name) + N'.dbo.Traces') IS NOT NULL
ORDER BY d.name;
```

Operation filters, `@table` being `-Table` as a LIKE pattern:

```sql
-- Insert
qs.Statement LIKE 'INSERT INTO ' + @table + ' %'
-- Update
(qs.Statement LIKE 'UPDATE ' + @table + ' %' OR qs.Statement LIKE 'UPDATE T1 SET % FROM ' + @table + ' T1 %')
-- Delete
(qs.Statement LIKE 'DELETE FROM ' + @table + ' %' OR qs.Statement LIKE 'DELETE ' + @table + ' FROM %')
-- Select
(qs.Statement LIKE 'SELECT %' AND (qs.Statement LIKE '% FROM ' + @table + ' %' OR qs.Statement LIKE '% JOIN ' + @table + ' %'))
```

`Write` is Insert, Update or Delete; `Any` adds Select. Value mode has no table: filter on the first word only (`qs.Statement LIKE 'INSERT %'`, `'UPDATE %'`, `'DELETE %'`, `'SELECT %'`; `Any` = no filter).

Statements of a table:

```sql
SELECT qs.QueryStatementHash, MIN(qs.Statement) AS Statement
FROM dbo.QueryStatements qs
JOIN dbo.TraceLines tl ON tl.QueryStatementHash = qs.QueryStatementHash AND tl.CallTypeId = 64
JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
WHERE <operation filter> AND (@thread = 0 OR tl.UserSessionProcessThreadId = @thread) AND (@hash = 0 OR qs.QueryStatementHash = @hash)
GROUP BY qs.QueryStatementHash
ORDER BY MIN(tl.Sequence)
OPTION (RECOMPILE);
```

Calls of one statement with the needed values. `<indexes>` is the comma list of parameter indexes, built from integers the helper computed. For `-Columns *`, join all of the call's parameters (no `IN` filter); when no index is needed, leave the join out and select `NULL` for both columns:

```sql
SELECT tl.TraceLineId, tl.UserSessionProcessThreadId AS Thread, tl.Sequence,
       (SELECT COUNT(*) FROM dbo.QueryBindParameters bc WHERE bc.TraceLineId = tl.TraceLineId) AS BindCount,
       b.ParameterIndex, b.BindValue
FROM dbo.TraceLines tl
JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
LEFT JOIN dbo.QueryBindParameters b ON b.TraceLineId = tl.TraceLineId AND b.ParameterIndex IN (<indexes>)
WHERE tl.QueryStatementHash = @hash AND tl.CallTypeId = 64 AND (@thread = 0 OR tl.UserSessionProcessThreadId = @thread)
ORDER BY tl.Sequence
OPTION (RECOMPILE);
```

Value as a bind value (`b.BindValue = @value`, or `LIKE @value` for a pattern):

```sql
WITH hits AS (
    SELECT tl.QueryStatementHash, b.ParameterIndex, b.BindValue, tl.TraceLineId, tl.Sequence, tl.UserSessionProcessThreadId,
           ROW_NUMBER() OVER (PARTITION BY tl.QueryStatementHash, b.ParameterIndex ORDER BY tl.Sequence) AS Rn
    FROM dbo.QueryBindParameters b
    JOIN dbo.TraceLines tl ON tl.TraceLineId = b.TraceLineId AND tl.CallTypeId = 64
    JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
    JOIN dbo.QueryStatements qs ON qs.QueryStatementHash = tl.QueryStatementHash
    WHERE b.BindValue = @value AND (@thread = 0 OR tl.UserSessionProcessThreadId = @thread) AND <first-word filter>)
SELECT TOP (@top) h.QueryStatementHash, h.ParameterIndex, COUNT_BIG(*) AS Calls,
       COUNT(DISTINCT h.UserSessionProcessThreadId) AS Threads, MIN(h.Sequence) AS FirstSeq,
       MAX(CASE WHEN h.Rn = 1 THEN h.TraceLineId END) AS FirstTraceLineId, MIN(h.BindValue) AS SampleValue,
       (SELECT q.Statement FROM dbo.QueryStatements q WHERE q.QueryStatementHash = h.QueryStatementHash) AS Statement
FROM hits h
GROUP BY h.QueryStatementHash, h.ParameterIndex
ORDER BY MIN(h.Sequence)
OPTION (RECOMPILE);
```

Value as a literal: the same shape without `QueryBindParameters` (`FROM dbo.QueryStatements qs JOIN dbo.TraceLines tl ...`, `Rn` partitioned by `QueryStatementHash` only), filtered by `qs.Statement LIKE @literal`. `TraceLineId` order doesn't follow `Sequence` across threads, so take the first call by `Sequence` as above, never `MIN(TraceLineId)`.

Line mode: the line with its statement (`TraceLines` joined to `QueryStatements`, `CallTypeId = 64`), then `SELECT ParameterIndex, BindValue FROM dbo.QueryBindParameters WHERE TraceLineId = @line ORDER BY ParameterIndex`.

## Algorithm

### Naming the operands of a statement

One function takes a statement and returns the placeholder count, a display name per placeholder (`?<i>` when unnamed), a lookup from accepted names to placeholder index, and a way to name an operand at any position (used for literals). Upper-case all names.

1. **Placeholders:** scan the statement once, tracking whether you are inside a single-quoted literal (a doubled `''` stays inside). Jump from one `'` or `?` to the next with `String.IndexOfAny`: a per-character PowerShell loop costs about 7 microseconds per character, and statements reach 14 KB. Every `?` outside a literal is a placeholder; its 0-based ordinal is its `ParameterIndex`.
2. **Insert header:** match `^\s*INSERT\s+INTO\s+(\S+)\s*\(([^)]*)\)\s*(OUTPUT\s+[^()]*?\s+)?(VALUES\s*\(|SELECT\s)` (case-insensitive). The column list is group 2 split on commas, trimmed.
3. **INSERT ... VALUES:** placeholder i is column i of the list. Nothing else to do.
4. **INSERT ... SELECT** (`insert_recordset`): the select list starts after the header match and ends at the first `FROM` as a whole word (not inside `VALIDFROM` or `FROMDATE`) at parenthesis depth 0 outside literals (or at the end). Split it at depth-0 commas outside literals. An operand (placeholder or literal) inside item k is named column k of the insert list. Operands after the select list are named by step 5.
5. **Comparison:** take the last 256 characters before the operand (for a literal, drop an `N` prefix); a regex over the whole text before it costs about 66 ms per placeholder on a large statement. If it ends with `((?:\w+\.)?\w+)\s*(?:\bNOT\s+)?(=|<>|!=|>=|<=|>|<|\bLIKE)\s*$`, the operand is that column: `SET WORKSTATUS=?`, `WHERE T1.ITEMID=?`, `DESCRIPTION LIKE ?`, `NAME NOT LIKE ?`. If it ends with `(\w+)\s*=\s*\(\s*\1\s*[-+]\s*$`, it's a relative update, `SET INVENTQTY=(INVENTQTY+?)`: name it by that column. Otherwise, if the text after the operand starts with `^\s*(=|<>|!=|>=|<=|>|<)\s*((?:\w+\.)?\w+)` and that is not a number, the operand is the left side of a comparison, `(?>=STARTTIME)`: name it by that column. Anything else stays unnamed (aggregates in `HAVING`, function arguments, `{CALL` parameters).
6. **Names** (placeholders only, in order): the display name is the column without its alias, except after the select list of an `INSERT ... SELECT`, where it keeps the alias (`T2.WAVEID`) so a source filter isn't read as an inserted column. The first placeholder with a name gets it; later ones get `NAME#2`, `NAME#3`: `UPDATE ... SET RECVERSION=? WHERE ... RECVERSION=?` gives `RECVERSION` and `RECVERSION#2`. The alias form (`T2.ITEMID`) is also accepted in `-Columns` and `-Filter` when no other placeholder took it.

### Statement target

Op is the first word, upper-cased. Table: the name after `INSERT INTO`, after `DELETE FROM`, or after `DELETE` when `FROM` follows it; after `UPDATE`, unless that is an alias `T<n>`, then the table in `FROM <TABLE> T<n>`; for other statements the first name after ` FROM `. Upper-case it.

### Table mode

1. If `-Table` starts with `TEMPDB.DBO.` (case-insensitive), replace that prefix with `TEMPDB."DBO".`. Turn `-Table` into a LIKE pattern: escape `[` as `[[]`, `_` as `[_]`, `%` as `[%]`, then `*` becomes `%`. Load the statements of the table.
2. Parse `-Columns` and `-Filter`. A filter part without `=`, or with an empty column, is a setup error. Filter columns are added to the printed columns unless `*` was asked.
3. For each statement: name its operands. Skip the statement when a filter column has no placeholder in it, so `COL=*` keeps only statements that bind `COL`. Fetch its calls with only the needed indexes (all indexes for `*`).
4. Group the rows by `TraceLineId`. A call passes when every filter value matches its bound value (a missing value counts as empty text). Match with `-like` after escaping the filter value with `[System.Management.Automation.WildcardPattern]::Escape()` and turning the escaped `` `* `` back into `*`, so `*` is the only wildcard.
5. Mark the call's Op with `!` when `BindCount` differs from the placeholder count, including 0 for a statement with placeholders, and count those calls. A call with no values at all can't pass a filter like `RECID=<x>`: list the calls of the kept statements that captured no values on a line `NOTE: <n> call(s) captured no values, so no filter can match them: <TraceLineIds>` (in a test trace, 21 of 29,386 calls, 6 of them writes).
6. Count every passing call; print up to `-Top` of them sorted by `Sequence`, so the inserts, updates and deletes of a record read as its history. A requested column the statement doesn't bind prints `-`; a bound column without a captured value prints empty. Replace tabs and line breaks in values with a space.
7. Exit 1 when no statement matched (say that a TempDB table has a generated name) or no call passed.

### Value mode

1. Bind search: `=` when `-Value` has no `*`, else LIKE with the escaping of Table mode step 1.
2. Literal search: for a value of digits only, `@literal` is `%[^0-9A-Z_.]<value>[^0-9A-Z_.]%`; otherwise `%'<value>'%` (with `'` in the value doubled), then escaped and with `*` turned into `%` as in Table mode step 1, as a LIKE pattern. Find the literal positions in each hit's statement with a regex built from the same value: `'<escaped value>'` with `*` becoming `[^']*`, case-insensitive; for digits `(?<![\w.])<value>(?![\w.])`. Skip a statement where the regex finds nothing (a LIKE `%` can span literals).
3. For each bind row: target (Op, Table) and the display name of its `ParameterIndex`. For each literal position: one row, named by step 4 or 5 of the naming rules; an unnamed one gets the column name `?`.
4. Run both queries with `TOP (@top + 1)`. Merge both lists, sort by `FirstSeq`, print up to `-Top`; when either query returned more, add `(showing N, raise -Top)` to the summary.

### Line mode

Read the line; exit 1 when it doesn't exist or isn't `CallTypeId` 64. Print the summary with target, hash, placeholder and value counts, then one row per placeholder with its display name and value, and rows named `?<i>` for any values beyond the placeholders.

## Acceptance checks

Run on an imported trace, with a trace id and a table that has inserts and updates (from the *Statements on a table* recipe in SKILL.md).

1. `-TraceId <t> -Table <T> -Operation Insert -Columns RECID -Top 3` exits 0, and each printed `RECID` equals the raw `BindValue` at the position of `RECID` in the column list (check one line with the raw bind query of `trace-schema.md`).
2. `-Table <T> -Operation Update -Columns RECVERSION,RECVERSION#2,RECID` names both `RECVERSION` placeholders of a `SET ... RECVERSION=? WHERE ... RECVERSION=?` statement.
3. `-Table <T> -Operation Write -Filter 'RECID=<a RECID from check 1>'` lists the insert first, then the updates of that record, in `Sequence` order.
4. `-Value <that RECID>` lists the insert, with the line from check 1 as `FirstTraceLineId`.
5. `-TraceLineId <line from check 1>` prints one named row per column of the insert, none named `?<i>`.
6. If the trace has a TempDB insert with `OUTPUT  INSERTED.RECID`, every placeholder of it is named, also when `-Table` is passed as `TEMPDB.DBO.T<n>*` through `powershell.exe -File`. If it has an `insert_recordset` with an `N'...' AS F<n>` literal, `-Value` with that text returns a `literal` row named by the insert column, also with a `*` pattern. Find candidates with `qs.Statement LIKE 'INSERT INTO TEMPDB.%OUTPUT%INSERTED.RECID%'` and with `qs.Statement LIKE 'INSERT INTO % SELECT %' AND qs.Statement LIKE '%N''%'' AS F%'`: the *Statements on a table* recipe cuts the text before those parts.
7. `-Database NoSuchDb` exits 2 with an `ERROR:` line; `-Table NOSUCHTABLE` exits 1.
