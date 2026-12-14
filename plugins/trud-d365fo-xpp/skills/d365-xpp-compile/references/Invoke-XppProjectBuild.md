Spec revision: 2

# Invoke-XppProjectBuild

Builds the package of a Visual Studio X++ project (`.rnrproj`) the way a Visual Studio build does on a CHE or VHD development VM, and prints a short report of what matters for that project: pre-checks of the element files, every compile error tagged `[project]` or `[other]` with the XML file line, the project's warnings, and the label compile, sync and AOS restart results. SKILL.md says when to use which switch.

## Parameters

| Parameter | Meaning |
|---|---|
| `-Project <path>` | The `.rnrproj`, or a folder that holds exactly one at most two levels below it (several: setup failure that lists them). Mandatory unless `-CheckXml` is given. |
| `-PackagesDir <path>` | PackagesLocalDirectory. Default: found as SKILL.md describes (*Finding PackagesLocalDirectory*). |
| `-CheckOnly` | Compile into a scratch folder only. Nothing is stopped, deployed, label-compiled or synced; no elevation needed. xppc still updates the package's compiler cache (`<package>\XppMetadata`), as Visual Studio does. |
| `-OutputDir <path>` | With `-CheckOnly`: the scratch folder, default `%TEMP%\xppc-scratch\<Module>`. Keep it stable so incremental builds stay fast. Without `-CheckOnly`: setup failure (the build writes to the package bin). |
| `-Full` | Full compile instead of `-incremental`. Also compiles the labels when they didn't change. |
| `-Sync` | Sync the project's tables, views and data entities even when their files didn't change since the last sync (after a database restore). |
| `-SqlServer`, `-SqlDatabase` | The AOS database for the sync. Defaults `localhost` and `AxDB`. |
| `-RemoveStaleCache` | Delete stale compiler-cache files instead of only listing them. |
| `-AllWarnings` | Also list warnings of elements outside the project. |
| `-CheckLabels` | Check that the labels the project elements reference exist, and that the model's label files have no duplicate IDs. Off by default: legacy code often references label files that aren't on the box. |
| `-MaxWarnings <n>` | Default 100. A longer warning list is cut with `... <k> more in <build.xml path>`. |
| `-CheckXml <file>[,<file>...]` | Run only the file checks of step 4 (`[format]`, `[xml]`, `[ignored]`) on these element files, wherever they are, print them and exit: 0 when clean, 1 otherwise. For the acceptance checks, and for checking a hand-written element file before it is in a project. |

PowerShell variable names are case-insensitive and share the namespace of the parameters: don't reuse a parameter's name for another variable (`$full` is `-Full`).

## Report

```
=== X++ project build: ABC123_Feature ===
Project : C:\Repos\Contoso\Projects\ABC123_Feature\ABC123_Feature\ABC123_Feature.rnrproj
Model   : ContosoCustomizations (package ContosoCustomizations); 14 project elements
Compiler: K:\AosService\PackagesLocalDirectory\bin\xppc.exe (incremental)
Output  : K:\AosService\PackagesLocalDirectory\ContosoCustomizations\bin (package bin, used by the AOS)
Checks  :
  [format]  AxClass\ABCFoo: LF line endings (fix: run Add-XppProjectItem on it)
  [ignored] AxTable\ABCFoo: AxTable[ABCFoo]/Fields[ABCQty]/HelpText: out of order, must come before Label
  [cache]   stale compiler cache (source deleted/renamed): K:\...\XppMetadata\ContosoCustomizations\AxClass\ABCOld.xml  -> rerun with -RemoveStaleCache
AOS     : stopped IIS and batch service
Compile : 31 s, xppc exit code 1; logs <temp>\xppc-logs\ContosoCustomizations\build.log, ...\build.xml
Labels  : skipped, the compile failed
Sync    : skipped, the compile failed
AOS     : IIS started, batch service started; the first page load after the restart takes about a minute

ERRORS (2; 1 in project elements)
  1. [project] Class ABCFoo, run, line 12 col 9  (NotDeclared)
     'undefinedVar' is not declared.
     at C:\Repos\Contoso\Metadata\ContosoCustomizations\ContosoCustomizations\AxClass\ABCFoo.xml:23
     > undefinedVar = 5;
  2. [other]   Form ABCBarForm, DataSource/ABCBar/Method/active, line 6 col 16  (ClassDoesNotContainMethod)
     Class 'ABCFoo' does not contain a definition for method 'oldName' ...
     in C:\Repos\...\AxForm\ABCBarForm.xml

RESULT: FAILED - 2 errors, 0 warnings in project elements, 41 warnings elsewhere (not listed); incremental - only elements changed since the last build in this folder were recompiled; 1 XML element(s) the metadata reader ignores, see [ignored] under Checks
```

Other lines and sections, in this order where they occur:

- `Checks  : 14 element files OK` when there is nothing to note. Other notes: `[missing] <AxType\Name>: no source file <path>`, `[xml] <AxType\Name>: malformed XML - <innermost exception message>`, `[label] ...` (with `-CheckLabels`), `[cache] removed stale compiler cache <file>` (with `-RemoveStaleCache`), `[note] ignored-XML check skipped: <reason>`, and `[format] project file: LF line endings (...)`.
- `RESULT: NOT COMPILED - fix the <n> [missing]/[xml] problem(s) above first.` right after Checks, before anything is stopped.
- `Output  : <dir> (scratch, -CheckOnly: nothing deployed, the AOS keeps running)` with `-CheckOnly`, and no AOS, Labels or Sync lines.
- `Labels  : compiled (12 s)`, `unchanged, not compiled`, or `FAILED (LabelC exit code <c>); log <labelc.err>`. No Labels line when the package has no label files.
- `Sync    : ABCVehicleTable, SalesTable (95 s)`, `... unchanged since the last sync, not synced (-Sync forces it)`, or `FAILED (SyncEngine exit code <c>) for <names>; log <syncengine.log>`. No Sync line when the project has nothing to sync.
- The first AOS line says what was stopped: `stopped IIS and batch service`, `stopped IIS (the batch service was not running)`, `stopped the batch service (IIS was not running)`, or `IIS and the batch service were not running`. The last AOS line says what was started: `IIS started, batch service started`, only the one that was stopped, or `nothing was running, nothing started`; a start failure takes that service's place (`iisreset /start FAILED: <output>`, `batch service start FAILED: <message>`).
- `WARNINGS in project elements (<n>)` (with `-AllWarnings`: `WARNINGS (<total>; <n> in project elements)`), listed like errors after the ERRORS section.
- `FATAL ERRORS (<n>)` followed by the unique `Fatal Error` lines of the text log, then `RESULT: FAILED - xppc exit code <c>, <n> fatal error(s)`.
- `DEPLOY PROBLEMS (<n>)` with `label compile: <labelc.err text>` and `sync: <error line>` entries, then `RESULT: FAILED - compiled, but the label compile or DB sync failed; <summary>`.
- `RESULT: SUCCEEDED - <summary>`.
- `SETUP FAILED: <reason>`, `RESULT: BUILD FAILED - <exception message>`, `RESULT: COMPILER FAILED - no diagnostics log was written. xppc output:` followed by the last 60 lines of the xppc console output and the path of `xppc.out.txt`.

Summary: `<e> errors, <w> warnings in project elements, <o> warnings elsewhere (not listed)`, or with `-AllWarnings` `<e> errors, <all> warnings`. Without `-Full` add `; first build in this output folder, so everything was compiled` or `; incremental - only elements changed since the last build in this folder were recompiled`. Add `; <n> label problem(s), see [label] under Checks` and `; <n> XML element(s) the metadata reader ignores, see [ignored] under Checks` when there are any.

## Exit codes

- 0: `RESULT: SUCCEEDED`.
- 1: `RESULT: FAILED` or `NOT COMPILED`: compile errors, fatal errors, a nonzero xppc exit code, label compile or sync errors, `[missing]`/`[xml]` files, `[ignored]` XML or `[label]` problems. `[format]` and `[cache]` notes alone don't fail the build.
- 2: `SETUP FAILED`, `BUILD FAILED` (an exception during the build, for example `iisreset /stop` failed) or `COMPILER FAILED` (xppc wrote no diagnostics log).

## Facts

### Module, model and package

- Find the model's package: the folder under PackagesLocalDirectory whose `Descriptor\<Model>.xml` exists, `<Model>` being the project's `<Model>` value. The descriptor's root is `AxModelInfo` (no XML namespace); its `Name` is the model name, and the model folder is `<package>\<Name>`. Every `Descriptor\*.xml` of that package is one of its models. Compare names case-insensitively: a package folder can differ from its model in case only.
- **The module is the package folder name.** Pass it to `-modelmodule` of xppc and LabelC, and use it for the DLL name, the log, scratch and state names. Don't use the descriptor's `ModelModule`: it can name a module xppc doesn't know. Seen in practice: a model whose descriptor said `ModelModule` X lived in package folder Y; `-modelmodule=X` failed with "No module ... could be found", and building module Y worked. When the two differ, add `; descriptor ModelModule <X> not used` to the Model line.
- The compiled package is `<output>\Dynamics.AX.<Module>.dll`. When it is missing before the compile, this is the first build into that folder and everything is compiled.

### Running the tools

- Run every exe with `System.Diagnostics.Process`: `UseShellExecute` false, working directory = the exe's folder, each argument wrapped in double quotes and joined with spaces, stdout and stderr redirected and both read with `ReadToEndAsync()` before `WaitForExit()` (synchronous reads can deadlock on xppc's volume of output). Save the combined output to the tool's output file.
- **xppc** is `<PLD>\bin\xppc.exe`. Arguments, in this order: `-metadata=<PLD>`, `-compilermetadata=<PLD>`, `-modelmodule=<Module>`, `-output=<output dir>`, `-referenceFolder=<PLD>`, `-refPath=<package>\bin`, `-refPath=<PLD>\bin`, `-log=<log dir>\build.log`, `-xmlLog=<log dir>\build.xml`, then `-incremental` unless `-Full`. Console output goes to `<log dir>\xppc.out.txt`.
  - Without the two `-refPath` values, .NET types used by referenced packages don't resolve and a burst of errors appears in unrelated elements.
  - xppc accepts `-classes=` and similar filters but still compiles the whole package. Don't use them.
  - xppc updates the cross-reference database (`DYNAMICSXREFDB`) only with `-xref`. Don't pass it: the plugin's README discloses no writes to that database.
- **LabelC** is `<PLD>\bin\LabelC.exe`: `-metadata=<PLD>`, `-modelmodule=<Module>`, `-output=<package>\Resources`, `-outlog=<log dir>\labelc.log`, `-errlog=<log dir>\labelc.err`; console output to `labelc.out.txt`. It failed when its exit code isn't 0 or `labelc.err` has any text (delete `labelc.err` before the run).
- **SyncEngine** is `<PLD>\bin\SyncEngine.exe`: `-syncmode=partiallist`, `-synclist=<names joined with commas>`, `-metadatabinaries=<PLD>`, `-connect=<connection string>`, `-fallbacktobinaries`; console output to `syncengine.log`. Connection string: `Data Source=<SqlServer>;Initial Catalog=<SqlDatabase>;Integrated Security=True;Enlist=True;Application Name=SyncEngine`. On a nonzero exit code, report up to 15 unique non-empty log lines that match `error|exception|failed`, or `sync: SyncEngine exit code <c>` when none match. A sync takes about 2 minutes.
- **AOS services:** the batch service is the Windows service `DynamicsAxBatch`, IIS is `W3SVC`. Stop: the batch service first (`Stop-Service -Force -WarningAction SilentlyContinue`; without the last switch PowerShell prints "Waiting for service" warnings into the report) if it is Running, then IIS with `iisreset.exe /stop` from the Windows `System32` folder if `W3SVC` is Running (a nonzero exit code is an error that carries its output). Start: `iisreset.exe /start`, then `Start-Service DynamicsAxBatch -WarningAction SilentlyContinue`, each only if this run stopped it. Record each service as stopped right after stopping it, so that a failure halfway still restarts what was already stopped.
- **Elevation:** the current Windows identity is in the built-in Administrator role (`WindowsPrincipal.IsInRole`). Needed unless `-CheckOnly`.

### The diagnostics log (build.xml)

```xml
<Diagnostics GenerationTime="...">
  <Items>
    <Diagnostic>
      <DiagnosticType>Compile</DiagnosticType>
      <Severity>Error</Severity>
      <Path>dynamics://Class/ABCFoo/Method/run</Path>
      <ElementType>Class Method</ElementType>
      <Moniker>NotDeclared</Moniker>
      <Line>12</Line>
      <Column>9</Column>
      <EndLine>12</EndLine>
      <EndColumn>21</EndColumn>
      <Message>'undefinedVar' is not declared.</Message>
    </Diagnostic>
  </Items>
</Diagnostics>
```

- No XML namespace. `Severity` is `Error`, `Warning` or `Informational`; ignore Informational (`TaskListItem` TODOs, `IsRuntimeServicesMode`).
- `Path` is `dynamics://<Kind>/<Name>[/<member path>]` for code (`Class`, `Table`, `Form`, `TableExtension`, ...; the member path can be `Method/run` or `DataSource/ABCBar/Method/active`), or `Ax<Kind>/<Name>[/...]` for metadata diagnostics such as `AxTable/ABCFoo/Fields/ABCQty`, which have line 0. The element file is `<package>\<model>\Ax<Kind>\<Name>.xml`; look in the project's model first, then in the package's other models.
- `ElementType` starts with `Form` for anything inside a form (`Form Method`, ...).
- Fatal errors, for example an invalid character in a class source, are not in build.xml: they are the lines of `build.log` that contain `Fatal Error`.

### Mapping a code line to the XML file

xppc reports the line and column of class and table code in Visual Studio's combined code view: the class declaration without its closing-brace line, followed by the body of every method, back to back, in file order. To find the XML line:

1. Read the file as text and find, in order, every `<Declaration><![CDATA[...]]>` and `<Source><![CDATA[...]]>` (regex `<(Declaration|Source)><!\[CDATA\[(.*?)\]\]>`, single-line mode).
2. For each block, its first file line is 1 + the number of line breaks before the CDATA content. If the content starts with a line break, drop it and add 1. Drop one line break at the end of the content, then split it into lines. For the Declaration block, drop the last line when it is only `}` (after trimming).
3. If the first block isn't a Declaration, don't map (print `in <file>`).
4. Walk the blocks with the reported line number, subtracting each block's line count, until it falls inside one; the file line is that block's first file line plus the offset. Print `at <file>:<line>` and `> <the source line, trimmed>`. When the column is beyond the line's length + 1, add `  (column beyond line end - verify)` to the `at` line.

Don't map form diagnostics (form code has nested data sources and controls); print `in <file>` and let the agent search the form XML for the method.

### Ignored-XML check (`[ignored]`)

Visual Studio and xppc read element files with a DataContractSerializer, which silently skips an element with an unknown name, in the wrong XML namespace, or out of order. The element compiles but loses those properties; a menu item root without its namespace loses all of them. The check rebuilds the serializer's view from the metadata classes:

- Load `<PLD>\bin\Microsoft.Dynamics.AX.Metadata.dll` once per run with `[System.Reflection.Assembly]::LoadFrom`, after `Add-Type -AssemblyName System.Runtime.Serialization`. If that fails, skip the check with a `[note]`.
- The type of an element named `AxSomething` is `Microsoft.Dynamics.AX.Metadata.MetaModel.AxSomething`; fall back to any type in the assembly with that `Name`. A root with no type: no check.
- An `i:type` attribute (namespace `[System.Xml.Schema.XmlSchema]::InstanceNamespace`) names the concrete type of its element (`AxEdtString`, `AxTableFieldInt`, ...); drop any prefix before `:`. An unknown one is an issue (`unknown i:type '<value>'`).
- The XML namespace of a class level is the `Namespace` of the `DataContractAttribute` declared on that exact class (not inherited); none means empty. The root element must be in its type's namespace; otherwise report the one issue `<AxRoot> is in XML namespace '<x>', must be in '<y>': the whole element is read as empty (set xmlns="<y>" on the root)` and stop for that file. Menu items use `Microsoft.Dynamics.AX.Metadata.V1`, forms `Microsoft.Dynamics.AX.Metadata.V6`; classes, tables, EDTs and privileges have none.
- The members of a type, in serializer order: walk the base-class chain and start with the most basic class. For each class level take the properties and fields declared on it (Instance, Public, NonPublic, DeclaredOnly) that carry `DataMemberAttribute`; the XML name is the attribute's `Name`, else the member name; the namespace is that level's namespace. Within a level, sort by the attribute's `Order` (default -1), then by name, ordinal. In PowerShell, `[Array]::Sort(keys, items, comparer)` with object arrays binds the generic overload and sorts a copy, leaving reflection order (check 3 then reports hundreds of false `out of order` issues): sort a typed list, or cast both arrays to `[Array]` and the comparer to `[System.Collections.IComparer]`. Cache the list per type: a large form visits the same types thousands of times.
- Checking an element against its type: skip primitives, enums, strings and types without members. Go through the child elements in order. A name not in the member list (case-sensitive) is `not a property of <Type>`; a namespace other than the member's is `in XML namespace '<x>', must be in '<y>' (check the xmlns attributes)`; an index lower than the last accepted child's is `out of order, must come before <last accepted name>`. Otherwise accept the child and descend:
  - A collection member (its type implements `IEnumerable` and isn't string): check each grandchild element against the item type, the last generic argument of the first generic type found walking up the member type's base chain.
  - A member whose type carries `DataContractAttribute` (inherited) or is abstract: check the child itself against that type.
- Issue paths join element names with `/`, and an element that has a `Name` child gets `[<that name>]`; a collection item takes the collection's path: `AxTable[ABCFoo]/Fields[ABCQty]/HelpText`. A rejected child doesn't move the "last accepted" position, so the children after it are compared with the same one (`HelpText` and `ExtendedDataType` after `Label` give two issues).
- Run on standard `SalesTable` (table and form), `SalesFormLetter`, the `CustTable` menu item, the `SalesId` EDT, `SalesOrderHeaderV2Entity`, the `SalesStatus` enum, the `CustTableMaintain` privilege and the `SalesUpdate` query, the check reports nothing; the whole set takes about 8 s, mostly the assembly load.

### Change state for labels and sync

- State files: `%TEMP%\xppc-state\<Module>.labels.txt` and `<Module>.sync.txt`. One line per file: the full path in lower case, a tab, its `LastWriteTimeUtc.Ticks`; sorted by path.
- "Changed" means: no state file, a different number of files, or any path whose stamp differs. Save the new stamps only after a successful label compile or sync.
- Label files: every file under `<package>\<model>\AxLabelFile`, recursively, for every model of the package.
- Sync set: the project items of type `AxTable`, `AxTableExtension`, `AxView`, `AxViewExtension`, `AxDataEntityView` and `AxDataEntityViewExtension`. An extension syncs under the name of the element it extends, the part of its name before the first `.` (`SalesTable.ContosoExt` syncs `SalesTable`). Names distinct, stamps over the project's own element files.

### Label check (`-CheckLabels`)

- References in each project element file except `AxLabelFile`: `@<FileId>:<LabelId>` (`@([A-Za-z][A-Za-z0-9_]*):([A-Za-z0-9_]+)`) and legacy `@SYS12345` (`@([A-Z]{2,6})(\d+)\b`). Check each distinct reference once per file.
- Label text files: `<PLD>\<package>\<model>\AxLabelFile\LabelResources\<lang>\<FileId>.<lang>.label.txt`, in any package. Prefer en-US, else any language. Lines are `<LabelId>=<text>`; lines that start with a space are comments; the first line starts with a BOM. Legacy files keep the `@` in the ID (`@SYS1=Time transactions`), so look up a legacy reference with its `@`, and a new-style one by the part after the colon. IDs are case-insensitive.
- Report `[label] <AxType\Name>: <ref> - label file '<FileId>' not found` or `<ref> does not exist in label file '<FileId>'`. Then check every `*.label.txt` under the project model's `AxLabelFile\LabelResources` for an ID that occurs twice (`[label] duplicate label id '<id>' in <file>`): it breaks the label compile in Visual Studio.

### Compiler cache (`[cache]`)

The package's compiler cache mirrors its sources: `<package>\XppMetadata\<Model>\<AxType>\<Name>.xml` for `<package>\<Model>\<AxType>\<Name>.xml`. A cache file whose source no longer exists (renamed or deleted element) is stale; it can hide errors in callers of the old name. Visual Studio updates the same cache, and it isn't source-controlled.

## Algorithm

1. **CheckXml mode.** With `-CheckXml`, find PackagesLocalDirectory, load the metadata assembly, run the file checks of step 4.3 on each file (named by its path in the notes), print `Checks  :` with the notes (or `<n> element files OK`), and exit 1 if there was any note, else 0.
2. **Setup.** Resolve the project file. Read it (`XmlDocument`; the root namespace is MSBuild's, use a namespace manager): the `Model` of the first `PropertyGroup` that has one, and every `ItemGroup/Content` whose `Include` matches `^(Ax[A-Za-z]+)\\(.+)$` as an item of that type and name. No model: setup failure. Find PackagesLocalDirectory and the model's package and module. With `-CheckOnly`, the output and log folder is `-OutputDir` or `%TEMP%\xppc-scratch\<Module>`. Otherwise `-OutputDir` is a setup failure, a session that isn't elevated is a setup failure (`The build stops and starts IIS and the batch service, which needs an elevated session (run as administrator). Use -CheckOnly to only compile.`), the output is `<package>\bin` and the logs go to `%TEMP%\xppc-logs\<Module>`. Create both folders. Any failure here: `SETUP FAILED: <message>`, exit 2.
3. **Header:** the five lines of the example.
4. **Pre-checks** (nothing is stopped yet):
   1. Load the metadata assembly.
   2. The project file with LF line endings is a `[format]` note.
   3. For each project item, the file `<model dir>\<AxType>\<Name>.xml`: missing is `[missing]`; otherwise read the bytes, decode as UTF-8, and note `UTF-8 BOM`, `LF line endings` (an LF without a CR before it) and `newline at end of file` as one `[format]` note; a load error (after removing the BOM) is `[xml]` with the innermost exception message; a well-formed file goes through the ignored-XML check, one `[ignored]` note per issue. `[missing]` and `[xml]` are blocking.
   4. With `-CheckLabels`, the label check.
   5. The compiler-cache check: list or, with `-RemoveStaleCache`, delete each stale file.
   6. Print the Checks block. Any blocking note: `RESULT: NOT COMPILED ...`, exit 1.
5. **Compile, labels and sync**, in a try/catch/finally:
   1. Delete `build.log`, `build.xml` and `xppc.out.txt` in the log folder; without `-CheckOnly` also delete those three names in the package bin, where earlier versions of this build wrote them. Note whether `Dynamics.AX.<Module>.dll` exists in the output folder.
   2. Without `-CheckOnly`, stop the AOS services and print the AOS line.
   3. Run xppc with a stopwatch; print the Compile line.
   4. If `build.xml` exists, parse it. The compile succeeded when the exit code is 0 and no diagnostic has severity Error. Without `-CheckOnly`: when it succeeded, compile the labels if the package has label files and (`-Full`, or no `<package>\Resources` folder, or the label files changed), then sync if the sync set isn't empty and (`-Sync` or its files changed); when it failed, `skipped, the compile failed` for each of the two that would otherwise run (no Labels line when the package has no label files, no Sync line when the sync set is empty). Collect these lines and the deploy problems instead of printing them.
   5. Catch: keep the exception message.
   6. Finally, when services were stopped: print the collected Labels and Sync lines, start the services, and print the AOS line with `; the first page load after the restart takes about a minute`. This runs whatever happened above.
   7. Print any lines still collected. After an exception: `RESULT: BUILD FAILED - <message>`, exit 2. Without `build.xml`: `RESULT: COMPILER FAILED ...` with the xppc console output, exit 2.
6. **Diagnostics.** Turn each Error and Warning into: severity, kind, name and member from the path, line, column, moniker, trimmed message, element type, and whether the name is one of the project items' names (case-insensitive, any type). Print each as `<n>. [project] ` or `<n>. [other]   `, then `<Kind> <Name>`, the member path without a leading `Method/`, `line <l> col <c>` when the line is above 0, and `(<Moniker>)`; the message on the next line, indented; then the file location: the mapped `at` and `>` lines for code outside forms, else `in <file>` when the element file is found.
   1. ERRORS: project errors first, then the others, numbered together.
   2. Warnings: the project's, or with `-AllWarnings` the project's followed by the rest, cut at `-MaxWarnings`.
7. **Result**, first match wins: errors (exit 1); a nonzero xppc exit code, with the FATAL ERRORS section, or without fatal lines `RESULT: FAILED - xppc exit code <c> without error diagnostics. xppc output:` and the console output (exit 1); deploy problems (exit 1); label or ignored-XML problems (`RESULT: FAILED - <summary>`, exit 1); otherwise `RESULT: SUCCEEDED - <summary>`, exit 0.

## Acceptance checks

Run these after writing the helper, in this order; fix the helper until they pass.

1. The file parses with `[System.Management.Automation.Language.Parser]::ParseFile` without errors, has no byte above 127, and its first line is `# Invoke-XppProjectBuild - spec revision 2`.
2. `-Project <a path that doesn't exist>` prints `SETUP FAILED: ...` and exits 2.
3. `-CheckXml` on the standard files listed under *Ignored-XML check* (in `ApplicationSuite\Foundation`) prints no `[ignored]` line and exits 0. Then copy `AxMenuItemDisplay\CustTable.xml` and `AxEdt\SalesId.xml` to a folder under `%TEMP%` and make three broken copies: the menu item without `xmlns="Microsoft.Dynamics.AX.Metadata.V1"` (one issue: the whole element is read as empty), the menu item with an extra `<ABCUnknown>1</ABCUnknown>` after `<Name>` (`not a property of AxMenuItemDisplay`), and the EDT with two adjacent properties swapped (`out of order`). Save one copy with LF line endings: it also gets `[format] ... LF line endings`. Exit code 1. Delete the folder.
4. `-CheckOnly -Full -AllWarnings` on the task's project: the header, Checks, Compile and RESULT lines appear, the exit code matches the RESULT, and `W3SVC` and `DynamicsAxBatch` keep their status. For up to three class or table diagnostics, the `>` line holds the code the message talks about. A second run without `-Full` says `incremental`.
5. The first build without `-CheckOnly` (the real one in the build loop) is the last check: note the status of `W3SVC` and `DynamicsAxBatch` before; after the build they must be the same. When the package has label files, the Labels line appears; when the project has tables, views or entities, the Sync line appears; an immediate second build says `unchanged` for both.
