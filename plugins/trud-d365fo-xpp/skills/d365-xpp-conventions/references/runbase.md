# RunBase classes

You know the RunBase framework. This file holds only the defaults for new classes and the traps, on top of the rules in SKILL.md (*RunBase classes*). Example names: class `ABCVehicleBrandUpdate`, query table `ABCVehicleBrand`.

## Every class

- `static construct()`, `static description()` returning the literal label, and `static main(Args)` that calls `runOperation()` when `prompt()` returns true.
- One member and one `parm<Name>` method per dialog parameter; its dialog field is `dlg<Name>`. Pass label and help to `dialog.addFieldValue(extendedTypeStr(EDT), value, "Label", "Help")` only when they differ from the EDT's. Mandatory parameters: `dlg<Name>.mandatory_RU(true)`.
- `run()` starts with `if (!this.validate()) { throw error("Validation failed"); }`.
- `#localmacro.CurrentList` holds every dialog parameter; raise `CurrentVersion` when it changes. `unpack()` returns false for any other version, through a result variable. A class without dialog parameters packs only `[#CurrentVersion]`: an empty `CurrentList` doesn't compile.
- End with `info(strFmt("%1 record(s) processed", processedCounter))`.

## Records to include (query)

- Build the query in `initQuery()`, called from `initParmDefault()`, and pack `queryRun.pack()` after `#CurrentList`. In `unpack()`, fall back to `initQuery()` when `SysQuery::isPackedOk(queryCon)` is false.
- Show progress: `this.progressInit(RunBase::getDescription(classIdGet(this)), SysQuery::countTotal(queryRun), #AviSearch)` (macro library `#AviFiles`), then `progress.incCount()` per record.

## Started from a form

- **One record:** throw `Error::missingRecord(funcName())` in `main` when `_args.dataset()` isn't the expected table. With a query, call `runObject.getLast()` in `main` before you set the caller's range: `prompt()` calls it otherwise and overwrites the range with the last saved query.
- **Several marked records:** loop over the caller's form data source (`FormDataUtil::getFormDataSource(callerRecord)`) in `run()`, re-select each record `forupdate` by RecId, and call `research(true)` at the end. Keep `canGoBatch()` false: the form data source doesn't exist in batch. Show the number of marked records in the dialog.

## File upload

- `FileUploadBuild` with `FileUploadTemporaryStorageStrategy` in `dialog()`; keep `OkButton` disabled from `dialogPostRun` until `notifyUploadCompleted`.
- In `run()`, read `fileUploadResult.openResult()` with `CommaTextStreamIo::constructForRead(stream)`, and call `fileUploadResult.deleteResult()` in `finally`.
- Keep `canGoBatch()` false: the file is in the user's session.
- If the model references the DEVCommon package (TrudAX/XppTools), read the file with `DEVFileReaderCSV` (`readCSVFile(stream)`, `readHeaderRow()`, `readNextRow()`, `getStringByName('Column')`) or `DEVFileReaderExcel` (`openFile(stream)`, same row methods) instead.

## Menu item

An action menu item with the class name, `ObjectType` Class, `Label` = `description()`, `HelpText` "<label> operation". A form button for it is a `MenuFunctionButton` with `MenuItemType` Action, `DataSource` = the caller data source, and `MultiSelect` Yes for several records.
