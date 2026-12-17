# RunBase classes

You know the RunBase framework. This file holds only the defaults for new classes and the traps, on top of the rules in SKILL.md (*RunBase classes*). Example names: class `ABCVehicleBrandUpdate`, query table `ABCVehicleBrand`.

## Every class

- `static construct()`, `static description()` returning the literal label, and `static main(Args)` that calls `runOperation()` when `prompt()` returns true.
- One member and one `parm<Name>` method per dialog parameter; its dialog field is `dlg<Name>`. Pass label and help to `dialog.addFieldValue(extendedTypeStr(EDT), value, "Label", "Help")` only when they differ from the EDT's. Mandatory parameters: `dlg<Name>.mandatory_RU(true)`.
- `run()` starts with `if (!this.validate()) { throw error("Validation failed"); }`.
- `#localmacro.CurrentList` holds every dialog parameter; raise `CurrentVersion` when it changes. `unpack()` returns false for any other version, through a result variable. A class without dialog parameters packs only `[#CurrentVersion]`: an empty `CurrentList` doesn't compile.
- End with `info(strFmt("%1 record(s) processed", processedCounter))`.

## Records to include (query)

- `showQueryValues()` returns true and `queryRun()` returns the member. Build the query in `initQuery()`, called from `initParmDefault()`, and pack `queryRun.pack()` after `#CurrentList`. In `unpack()`, fall back to `initQuery()` when `SysQuery::isPackedOk(queryCon)` is false.
- Show progress: `this.progressInit(RunBase::getDescription(classIdGet(this)), SysQuery::countTotal(queryRun), #AviSearch)` (macro library `#AviFiles`), then `progress.incCount()` per record.

## Started from a form

- **One record:** `throw error(Error::missingRecord(funcName()))` in `main` when `_args.dataset()` isn't the expected table. It is 0 when the class is opened by itself.
- **One record, with a query:** in `main`, call `runObject.getLast()`, then `initQuery()` again, then set the caller's range. Without `getLast()`, `prompt()` loads the last saved query over your range; without the new query, other saved filters stay beside it.
- **Several marked records:** loop over the caller's form data source (`FormDataUtil::getFormDataSource(callerRecord)`) in `run()`. `getFirst(true)` is empty when none is marked: use the current record then. To update, re-select each record `forupdate` by RecId and call `research(true)` at the end. Keep `canGoBatch()` false: the form data source doesn't exist in batch. Show the number of marked records in the dialog.

## File upload

- `FileUploadBuild` with `FileUploadTemporaryStorageStrategy` in `dialog()`; keep `OkButton` disabled from `dialogPostRun` until `notifyUploadCompleted`. That event says nothing about the result: check `getUploadStatus()`. Disable the button again on `notifyUploadAttemptStarted`.
- In `run()`, read `fileUploadResult.openResult()` with `CommaTextStreamIo::constructForRead(stream)`, and call `fileUploadResult.deleteResult()` in `finally`.
- **The usual read loop loses lines without an error.** `read()` returns a last line that has no line end, but the status is no longer `Ok`, so a loop that tests the status after the read drops it. A file with LF line ends reads as empty. Write it like this:

  ```xpp
  textIo.inRecordDelimiter('');                       // accepts CRLF and LF
  textIo.read();                                      // header row
  while (textIo.status() == IO_Status::Ok)            // status before the read...
  {
      line = textIo.read();
      if (conLen(line))                               // ...the line after it
      {
          // conPeek(line, 1), ...
      }
  }
  ```

- Keep `canGoBatch()` false: the file is in the user's session.
- If the model references the DEVCommon package (TrudAX/XppTools), read the file with `DEVFileReaderCSV` (`readCSVFile(stream)`, `readHeaderRow()`, `readNextRow()`, `getStringByName('Column')`) or `DEVFileReaderExcel` (`openFile(stream)`, same row methods) instead.

## Menu item

An action menu item with the class name, `ObjectType` Class, `Label` = `description()`, `HelpText` "<label> operation". A form button for it is a `MenuFunctionButton` with `MenuItemType` Action, `DataSource` = the caller data source, `NeedsRecord` Yes, and `MultiSelect` Yes for several records.
