# Trace Parser database schema (for ad-hoc queries)

Read this when the recipes in SKILL.md and the `Find-TraceBind` helper don't answer the question. All queries are read-only; always filter by trace through `UserSessionProcessThreads`.

## Tables

| Table | Columns | Notes |
|---|---|---|
| `Traces` | `TraceId`, `TraceName`, `TimeStampBegin`, `TimeStampEnd` | One row per imported trace. The times are `datetime` in local time. |
| `UserSessions` | `SessionId` + `TraceId`, `UserId`, `SessionName` | Session ids repeat in every trace: join on both columns. |
| `Users` | `UserId`, `UserName` | |
| `UserSessionProcessThreads` | `UserSessionProcessThreadId`, `SessionId`, `TraceId` | One row per thread of a session. Its id is the "thread" every other table uses. |
| `TraceLines` | `TraceLineId`, `UserSessionProcessThreadId`, `Sequence`, `SequenceEnd`, `ParentSequence`, `CallTypeId`, `MethodHash`, `QueryStatementHash`, `MessageHash`, `TimeStamp`, `TimeStampEnd`, `InclusiveDurationNano`, `ExclusiveDurationNano`, `DatabaseDurationNano`, `DatabaseCalls`, `RowFetchCount`, `HasChildren`, `EventName` | One row per X++ call, SQL statement or event. |
| `MethodNames` | `MethodHash`, `Name` | `Class::method`, `Forms.<Form>+<Control>::method`, or kernel names (`FormRun::init`, `PropertyChange::::::`). |
| `QueryStatements` | `QueryStatementHash`, `Statement` (`varchar(max)`) | The SQL text with `?` placeholders. |
| `QueryBindParameters` | `TraceLineId`, `ParameterIndex` (0-based), `BindValue` (text) | The bound values of one SQL call, by `?` position. Indexed by `TraceLineId` only. |
| `QueryTables` | `QueryTableHash`, `TableNames` | Tables of a statement (`TraceLines.QueryTableHash`). |
| `Messages` | `MessageHash`, `MessageText` | Text of kernel events (`TraceLines.MessageHash`, `CallTypeId` 8192 and 0): session handling, database access, forms engine, reflection. Not the infolog. |

Indexes on `TraceLines`: `(UserSessionProcessThreadId, Sequence)` unique, `(..., ParentSequence)`, `(..., QueryStatementHash)`, `(..., MethodHash)`. Queries that filter by thread are fast; a filter on `QueryStatementHash` or `MethodHash` alone scans unless the trace's threads are joined in.

The database has a function `dbo.FromFileTime(<bigint>)` that turns a `TimeStamp` into a UTC `datetime`.

## Column meanings

- **`CallTypeId`:** `8` = X++ method, `64` = SQL statement (the line that has the bind values), `8192` = kernel event (`EventName` such as "Database access related.", text in `Messages`), `0` = kernel marker with a message (forms engine, interaction). `32` and `128` lines carry no method, statement or message; ignore them.
- **`Sequence`:** a counter over the whole trace, unique and in time order across threads. `SequenceEnd` is the last sequence inside the call, so a call encloses every line with `Sequence` between its `Sequence` and `SequenceEnd` in the same thread. `TraceLineId` doesn't follow time across threads.
- **`ParentSequence`:** the `Sequence` of the calling line in the same thread, `0` for a thread root (and for `32`/`128` lines). Unreliable in batch traces with lock keep-alive threads (see the skill's Gotchas).
- **Times:** `TimeStamp`/`TimeStampEnd` are Windows FILETIME values (100-ns ticks since 1601, UTC). `TimeStampEnd` is `0` on every SQL line and on X++ calls still open when the trace stopped. The `*DurationNano` columns are 100-ns ticks too: divide by 10,000 for milliseconds.

## Query patterns

Everything one thread did between two sequence numbers (for example between two statements found with the helper):

```sql
DECLARE @thread int = 57, @fromSeq int = 1203000, @toSeq int = 1204000;
SELECT tl.Sequence, tl.ParentSequence, tl.CallTypeId, tl.TraceLineId,
       CAST(tl.InclusiveDurationNano / 10000.0 AS decimal(18,1)) AS InclMs,
       COALESCE(mn.Name, LEFT(qs.Statement, 200)) AS What
FROM dbo.TraceLines tl
LEFT JOIN dbo.MethodNames mn ON mn.MethodHash = tl.MethodHash AND tl.CallTypeId = 8
LEFT JOIN dbo.QueryStatements qs ON qs.QueryStatementHash = tl.QueryStatementHash AND tl.CallTypeId = 64
WHERE tl.UserSessionProcessThreadId = @thread AND tl.Sequence BETWEEN @fromSeq AND @toSeq
  AND tl.CallTypeId IN (8, 64)
ORDER BY tl.Sequence;
```

Direct children of one call (what a method called, in order):

```sql
DECLARE @thread int = 57, @callSequence int = 1203100;
SELECT tl.Sequence, tl.TraceLineId, CAST(tl.InclusiveDurationNano / 10000.0 AS decimal(18,1)) AS InclMs,
       COALESCE(mn.Name, LEFT(qs.Statement, 200)) AS What
FROM dbo.TraceLines tl
LEFT JOIN dbo.MethodNames mn ON mn.MethodHash = tl.MethodHash AND tl.CallTypeId = 8
LEFT JOIN dbo.QueryStatements qs ON qs.QueryStatementHash = tl.QueryStatementHash AND tl.CallTypeId = 64
WHERE tl.UserSessionProcessThreadId = @thread AND tl.ParentSequence = @callSequence AND tl.CallTypeId IN (8, 64)
ORDER BY tl.Sequence;
```

Slowest SQL statements of a trace, with execution counts:

```sql
DECLARE @trace int = 3;
SELECT TOP 20 tl.QueryStatementHash, COUNT_BIG(*) AS Calls,
       CAST(SUM(tl.InclusiveDurationNano) / 10000.0 AS decimal(18,1)) AS TotalMs,
       MIN(LEFT(qs.Statement, 200)) AS Statement
FROM dbo.TraceLines tl
JOIN dbo.UserSessionProcessThreads p ON p.UserSessionProcessThreadId = tl.UserSessionProcessThreadId AND p.TraceId = @trace
JOIN dbo.QueryStatements qs ON qs.QueryStatementHash = tl.QueryStatementHash
WHERE tl.CallTypeId = 64
GROUP BY tl.QueryStatementHash
ORDER BY SUM(tl.InclusiveDurationNano) DESC;
```

All bind values of one SQL call, raw, by position (`Find-TraceBind -TraceLineId` names them):

```sql
SELECT b.ParameterIndex, b.BindValue FROM dbo.QueryBindParameters b WHERE b.TraceLineId = 812345 ORDER BY b.ParameterIndex;
```

Kernel event messages of a thread (skip the very frequent reflection events):

```sql
DECLARE @thread int = 57;
SELECT tl.Sequence, tl.TraceLineId, tl.EventName, m.MessageText
FROM dbo.TraceLines tl JOIN dbo.Messages m ON m.MessageHash = tl.MessageHash
WHERE tl.UserSessionProcessThreadId = @thread AND tl.EventName <> 'Execution time use of reflection.'
ORDER BY tl.Sequence;
```
