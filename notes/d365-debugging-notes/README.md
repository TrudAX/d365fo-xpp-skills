# D365FO debugging notes

Short findings from real investigations with an AI agent on D365FO environments. Each was confirmed on data at the time; standard behaviour only, no client specifics.

## Reading data

- **OData paging needs `$orderby`.** Reading a whole entity through `@odata.nextLink` pages without `$orderby` returns the right total, but some rows twice and others not at all. Order by the entity key, and check that the number of distinct keys equals the number of rows.
- **MCP entity SQL** (`data_find_entities_sql` of the ERP MCP server) works on data entities, not tables: entity set names, aliases required, numeric enum values (the result adds `_Label` columns). No `IN`, `HAVING`, scalar subqueries or CTEs, and only the fields the entity exposes. A count over a very large entity hits the server's 60 s timeout, so filter. See [d365mcp-proxy/MCP-REFERENCE.md](../d365mcp-proxy/MCP-REFERENCE.md).
- **Partial database copies.** A copy that keeps only the newest rows of big tables can miss `InventDim` records that open `InventSum` or `WHSInventReserve` rows still reference. Warehouse logic (location directives, on-hand by license plate) then can't see that stock, and a flow that works on the source fails on the copy. Copy every `InventDim` referenced by `InventSum` with `Closed = 0`, or check for orphans first.
- **Table properties aren't in the database.** Whether a table has *Allow row version change tracking* (for example after a table extension changed it) doesn't show in its columns. Check the deployed metadata from X++: `new DictTable(tableName2Id('<Table>')).allowRowVersionChangeTracking()`.

- **Who deleted it, and when?** `AIFCHANGETRACKINGDELETEDOBJECT` has `CHANGEDTABLEID`, `CHANGEDTABLERECID` and `DELETETIME` for deleted records of tables with change tracking. It held about 10 days in one environment. `BATCHHISTORY` then shows which job ran at that time.

## Batch, data management and throughput

- **A batch task that "runs" for days may never have started.** If `BATCH.STATUS = 2` (Executing) and `SESSIONIDX = 0` long after `STARTDATETIME`, the task has no session and does nothing, while its server works normally. It also blocks every later run of a recurring job. Cancel it and the next run goes through. Rare: 14 of 5.8 million tasks in two weeks.

  ```sql
  SELECT RECID, BATCHJOBID, CAPTION, SERVERID, STARTDATETIME FROM BATCH
  WHERE STATUS = 2 AND SESSIONIDX = 0 AND STARTDATETIME < DATEADD(minute, -10, SYSUTCDATETIME());
  ```

- **Slow data export: find the slow step first.** In `DMFDEFINITIONGROUPEXECUTION`, `STARTDATETIME` to `ENDDATETIME` is the read into staging, and `WRITESTARTDATETIME` to `WRITEENDDATETIME` is the file. `TARGETSTATUS` 2 is executing, 3 error, 4 finished. When every Excel export shows seconds for staging, a long wait, and a write that ends in error after exactly 10 minutes, the Excel writer hangs: the entity isn't slow. CSV exports go on working, and restarting the data management service fixed it.
- **Picking lists that don't get faster with more threads.** Each picking list line creates a `WMSOrder`, whose id comes from a number sequence. Without preallocation (`NUMBERSEQUENCETABLE.FETCHAHEAD = 0`), every line locks the same row. One environment stayed flat at 3,000 to 4,000 lines a minute with 67 tasks and with 168. Query Store shows it as lock waits on `SELECT ... FROM NUMBERSEQUENCETABLE WITH (UPDLOCK)`. Turn on preallocation, and compare the setting between environments: test and production can differ.
- **"Field '<id>' must be filled in" from an integration** on a field that a number sequence fills: the sequence is probably set to *Manual*, and then it returns an empty value. Compare `NUMBERSEQUENCETABLE.MANUAL` with an environment that works. The *History* button of the number sequence form shows who changed it.
- **`SalesUpdateRemain.updateDeliverRemainder` per line gets slow on big orders.** Each call recalculates the whole order's estimate (`SalesTable.setEstimate`) when the credit limit check needs it. On a 530-line order that was about 29 s per line.

## Warehouse waves

- **Waves often run in batch** (warehouse parameter *Process waves in batch*), so a trace started in the browser doesn't see them. To trace one, run `WHSPostEngine::post(WHSWaveTable::find(<waveId>))` in the traced session: it runs the wave steps in the calling session in both modes.
- **Look at the logs before tracing.** `WHSWaveExecutionHistory` is always written. `WHSWorkCreateHistory` records each location directive and work template decision, but it switches itself off at `WHSParameters.WorkCreateHistoryLogUntilDate`: extend that date before you reproduce.
- **A failed run drops the shipment from the wave** ("Shipment ... has not been processed because one or more lines could not be allocated"). Processing the wave again then finishes in 0 s and logs nothing. Add the shipment back with `WHSWaveLine::createFromWaveIdAndShipment(<waveId>, <shipmentId>, true)` inside a transaction.
- **A multi-item sales work has one put line with a blank item, unit and lot**, by standard design (`WhsWorkCreate.createRemainingWorkLines`).
- **Multi-item puts** use only location directives with *Multiple SKU* = Yes or a scope that covers multiple items. A warehouse with only single-item put directives always gets a blank put location for multi-item work.
- **Location limits:** a `WHSLocationLimit` row with only the warehouse filled (no unit, quantity 0) matches every location. Single-item puts then log "Stocking limit exceeded ... 0.00"; multi-item puts read the limit as a license plate count and skip every location without logging.
- **Location limits are cached per AOS** (`WHSLocationLimitAccessor`, in `SysGlobalObjectCache`). After the data is fixed, other AOS and batch servers keep the old value until they restart. Map a wave run to its server through `BatchHistory` (caption `Execute Wave <waveId>`, `ServerId`). `WHSLocationLimitAccessor::construct().clearCache()` clears only the current server; a cross-server flush through `SysCacheFlush` reaches a server only if that cache scope had an insert there first.

## MXT X++ interpreter from an agent

[MXT](https://github.com/TrudAX/MXTXppInterpreter) runs X++ scripts in an environment, and its *Run a script from an agent* form (`MXTAgentMCPExecute`) can be driven through the ERP MCP form tools: set `Script`, click `ExecuteButton`, read `Result`, `Status` and `Messages`.

- Compile errors leave `Status` at "Not run", with "Line x, position y" in the messages; run-time errors give "Failed".
- Results of 90,000 characters and scripts that run over two minutes came back fine. Keep scripts light anyway on shared environments, and read-only unless asked: every run is logged.
- Not supported: the `sleep()` function (use `System.Threading.Thread::Sleep(ms)`), `foreach` (loop over a container with `conPeek`), `firstonly40` (use `firstonly`, `firstonly10`, `firstonly100` or `firstonly1000`). One build rejected `catch (System.Exception ex)`; a plain `catch` worked.
- For structured output, build a `Newtonsoft.Json.Linq.JArray` or `JObject` and return `ToString(Newtonsoft.Json.Formatting::None, null)`.
- Use it when no entity exposes the data (for example `WHSReplenWorkLink` or wave execution internals) or when the answer needs X++ logic. For plain reads, SQL or the entity tools are faster.
