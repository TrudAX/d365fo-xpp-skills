---
name: d365-xpp-compile
description: Set up the task's Visual Studio project and git branch, then build a Dynamics 365 Finance & Operations (D365 F&O, AX7) X++ project (.rnrproj) on a CHE or VHD dev VM as Visual Studio does (xppc, labels, table and entity sync, AOS restart) and analyse the compile errors. Use this before the first edit of every task that creates or modifies X++ / AOT elements (classes, tables, forms, extensions, EDTs, enums, menu items, entities, security, labels), and after the changes to add them to the project and build until clean, unasked. Also for "build/compile the project", "deploy it so I can test", "check that it compiles", "run xppc", or pasted X++ compiler errors.
---

# D365 X++ project build

Before the first edit: **the task's project and git branch.** After every X++ change: **add the changed elements to the project → build → analyse and fix → repeat until clean → full build before handing back.**

## What a build does

On a CHE or VHD development VM, X++ is built into the running environment: the AOS runs the binaries in `PackagesLocalDirectory\<Package>\bin`. Visual Studio's *Build* can't run from the command line, and X++ compiles a whole package anyway, so the build helper does what a Visual Studio build does, for the package of the project's model:

1. Stops the batch service and IIS (the AOS) if they run. This needs an elevated session.
2. Compiles the package with `xppc.exe` into `<Package>\bin`: incremental, or everything with `-Full`.
3. Compiles the package's labels with `LabelC.exe` when they changed since the last build.
4. Syncs the project's tables, views and data entities (and the elements its extensions extend) with `SyncEngine.exe`, a partial sync, when their files changed since the last sync.
5. Starts again what it stopped, also when the compile failed.

`-CheckOnly` only compiles, into a scratch folder: nothing is stopped, deployed or synced, and the AOS keeps running the deployed binaries. It still updates the package's compiler cache, as Visual Studio does: after deleting an element that a check-only build compiled, build once with `-RemoveStaleCache`. Use it for quick iterations while fixing errors, or when someone else is testing on the VM.

## Helpers

This skill ships specs, not scripts. Two Windows PowerShell helpers do the repeated work:

| Helper | Spec | What it does |
|---|---|---|
| `Add-XppProjectItem` | `references/Add-XppProjectItem.md` | Adds elements to the project as Visual Studio does (`-Remove` removes them, `-Create` creates the project from a sibling), and rewrites element files and the project file in the Visual Studio file format. |
| `Invoke-XppProjectBuild` | `references/Invoke-XppProjectBuild.md` | Pre-checks, compile, labels, sync, AOS stop and start, and the report. `-CheckOnly`, `-Full`, `-Sync`, `-RemoveStaleCache`, `-AllWarnings`, `-CheckLabels`. |

- **Where:** `%USERPROFILE%\.d365-xpp\helpers\<HelperName>.ps1`, unless the project instructions (CLAUDE.md or AGENTS.md) name another helper folder (for example a team folder in the repository); a helper found there is used as it is. Below, `<helpers>` means that folder.
- **Revision:** each spec starts with `Spec revision: <n>`, and the helper's first line is `# <HelperName> - spec revision <n>`. When the helper is missing or its revision differs from the spec, write it from the spec (tell the user the path), then run the spec's acceptance checks before relying on it; checks that need a real build or a real edit run during the first build loop. Only the latest revision matters.
- **Writing one:** Windows PowerShell 5.1 syntax only, ASCII-only source, a short structured report (no raw logs), exit codes 0 = OK, 1 = problems found, 2 = setup failure. Logs, state and scratch files go under `%TEMP%`.
- **Bugs:** when you find and fix a bug in a helper while using it, tell the user that the spec needs the same fix.
- **Running:** from PowerShell, `& "<helpers>\Invoke-XppProjectBuild.ps1" -Project "C:\Repos\Contoso\Projects\ABC123_Feature\ABC123_Feature\ABC123_Feature.rnrproj"`. From Bash: `powershell.exe -NoProfile -File "<helpers>\Invoke-XppProjectBuild.ps1" -Project ...`. If the execution policy blocks a local script, tell the user rather than changing the policy.
- Give build calls a tool timeout of 600000 ms: a full compile of a large package takes about 30 s, a sync about 2 minutes. If it might take longer, run it in the background and wait for it.

## Finding PackagesLocalDirectory

PackagesLocalDirectory is the folder that holds `bin\xppc.exe` and one folder per package (`<Package>\Descriptor`, `<Package>\<Model>\Ax...`, `<Package>\bin`). The helpers, and the other skills of this plugin, find it in this order:

1. A path the user or the project instructions give (a helper's `-PackagesDir`): used when `<path>\bin\xppc.exe` exists, otherwise an error, with no fallback.
2. The environment variable `D365_PACKAGES_DIR`, when `bin\xppc.exe` exists under it.
3. `<drive>:\AosService\PackagesLocalDirectory` with `bin\xppc.exe` on each ready drive, in drive order; the first match wins.

When none matches, stop: the skill needs a CHE or VHD development VM. The Unified Developer Experience (UDE), where custom metadata lives outside PackagesLocalDirectory and the AOS runs in the cloud, isn't supported; use Visual Studio there.

## Task setup: project and branch (before the first edit)

Every task that creates or changes X++ elements gets its own Visual Studio project and, when the code is in git, its own branch. Questions and investigations that change nothing need neither.

**Names** come from the project rules: the project instructions first, otherwise the pattern of the existing projects (the repository's `Projects\` folder) and branches. Usually the ticket number plus a short description, for example project `ABC123_SalesRelease` and branch `feature/ABC123-sales-release`. If the rules need a ticket number and you don't have one, ask.

1. **Project.** Use the one the user or the project instructions name, or the task's existing project (search for `**/*ABC123*.rnrproj`). Otherwise create it with `Add-XppProjectItem -Create -Model <model>` next to the sibling projects, in Visual Studio's layout `<root>\<Name>\<Name>\<Name>.rnrproj` (the `.sln` goes in `<root>\<Name>`). The model is the one the elements live in: the `<package>\<model>\Ax...` folder of their files. The helper copies a sibling project as the template. One project per task.
2. **Git branch,** only when the model folder is in a git repository.
   - Already on this task's branch: stay on it. Otherwise, with a clean working tree, create the task branch from the up-to-date default branch (the one the rules name, else the remote's default) and switch to it.
   - **Uncommitted changes: don't switch.** They may belong to another task. Stop and ask the user.
   - Say which branch you created. Switching changes the code in the model folders, which Visual Studio and the AOS read; Visual Studio may ask to reload.
   - Project rules win: some repositories commit straight to the main branch, others use TFVC; then skip this step. Never commit, push or open a pull request unless the user asks.

## The loop

1. **Use the task's project.** If the name is a real judgement call, ask the user.
2. **Add every element you created or modified** with `Add-XppProjectItem`, including menu items, enum extensions, label files (`AxLabelFile`) and security objects. Don't add elements you only read; remove deleted or renamed ones with `-Remove`. Don't edit the `.rnrproj` by hand.
   - Run it after editing element files even when the element is already in the project: file edits usually save LF line endings, and the helper restores the Visual Studio format so the git diff stays clean.
3. **Build** with `Invoke-XppProjectBuild`. `-CheckOnly` is fine while fixing errors.
4. **Analyse** the report (below) and fix the cause in the element XML. Repeat steps 2 and 3.
   - If the same error survives three fix attempts, stop and explain it to the user instead of guessing further.
5. **Run a full build (`-Full`, without `-CheckOnly`)** before you tell the user you're done or test the change, and after renaming or deleting elements or changing method signatures or other shared APIs.
   - **New elements don't exist for the AOS until a full build.** An incremental build compiles them and reports SUCCEEDED, but it doesn't write the runtime metadata (`<Package>\bin\*.md`). The client then says "The specified class '...' does not exist" or "The menu item with name ... does not exist".
   - Incremental builds only recompile changed elements. A caller broken by your signature change shows up **only** in a full build, as an `[other]` error.
   - After renames or deletes, add `-RemoveStaleCache`. Otherwise the old type stays in the compiler cache (`<Package>\XppMetadata`) and can hide those errors.
   - `-Sync` forces the sync of the project's tables, views and entities, for example after a database restore.

## Reading the report

```
Checks  :
  [format]  AxClass\ABCFoo: LF line endings ...   -> run Add-XppProjectItem on it
  [missing] / [xml] ...                           -> blocking; nothing is built until fixed
  [ignored] AxTable\ABCFoo: AxTable[ABCFoo]/Fields[ABCQty]/HelpText: out of order, must come before Label
                                                  -> the element compiles WITHOUT this property; fix the XML
  [cache]   stale compiler cache ...              -> rerun with -RemoveStaleCache
AOS     : stopped IIS and batch service
Compile : 31 s, xppc exit code 1; logs ...
Labels  : skipped, the compile failed
Sync    : skipped, the compile failed
AOS     : IIS started, batch service started; ...
ERRORS (2; 1 in project elements)
  1. [project] Class ABCFoo, run, line 12 col 9  (NotDeclared)
     'undefinedVar' is not declared.
     at C:\...\AxClass\ABCFoo.xml:23              <- line in the XML file to edit
     > undefinedVar = 5;                           <- the source line
  2. [other]   Class ABCBar, bar, line 6 col 16  (ParameterMissing)
RESULT: FAILED - ...
```

- **`[ignored]`** lists XML elements that Visual Studio and xppc silently skip: an unknown property name, a wrong XML namespace (a menu item root without `xmlns="Microsoft.Dynamics.AX.Metadata.V1"` is read as completely empty), or a property out of order. The compiler never reports these, so the result is FAILED until you move, rename or re-namespace the element as the message says. Copy the order from a standard element of the same type.
- **`FATAL ERRORS`** come from the text log (for example an invalid character in a class source) and stop the compile of that element.
- **`[project]` errors** are in your elements. Fix them.
- **`[other]` errors** are in elements outside the project. In a full build right after your change, they are almost always callers or subclasses you broke. Fix the caller, or reconsider the change. If the element isn't in your diff and doesn't use anything you changed, the error existed before: tell the user, don't rewrite unrelated code.
- **`DEPLOY PROBLEMS`** are label compile or sync errors (logs in `%TEMP%\xppc-logs\<module>`). A sync error usually means a table change the database can't take as is, for example a shorter field or a new unique index on duplicate data.
- **Warnings** are listed for project elements only (`-AllWarnings` lists the rest). Fix the ones your change introduced and leave existing ones unless asked. Incremental builds report warnings only for recompiled elements; use `-Full` to see all of them.
- **`line/col`** are the numbers Visual Studio's code editor shows. For classes and tables, `at file:line` gives the exact XML line; a `(column beyond line end - verify)` note means the mapping may be off. For forms, search the form XML for the method.
- **A type or method that does exist is reported as missing** (`ClassDoesNotExist`, `ClassDoesNotContainMethod`): its package, or the package of the extension that adds it, isn't in this package's `ModuleReferences`. Ask the user before adding a package reference.
- **Chain of Command and event handler errors:** follow `d365-xpp-extensions`.

## Full sync and dropped tables

The build syncs only the project's elements. A wider sync is needed after an EDT's string size changed, after pulling many changes, or after a database restore. It can run from the command line, like Visual Studio's *Synchronize database*. **Ask the user first:** a full sync takes 15 minutes or more on a large database, the AOS is down meanwhile, and it drops tables that are no longer in the metadata, with their data.

1. Build without errors first. The sync reads the compiled metadata, not the XML.
2. Stop the batch service and IIS if they run (`iisreset /stop`), and start again only what you stopped.
3. Run it in the background, with the output in a log file:

```
& "<PackagesLocalDirectory>\bin\SyncEngine.exe" -syncmode=fullall "-metadatabinaries=<PackagesLocalDirectory>" "-connect=Data Source=localhost;Initial Catalog=AxDB;Integrated Security=True;Enlist=True;Application Name=SyncEngine" -fallbacktonative=False
```

4. **Read the log, not only the exit code:** the engine continues on errors by default. Search for `error|fail|exception`, and leave out lines that start with `Schema has not changed` or `Syncing Table` (they contain table names) and the `Log level - Warning` lines, of which about a thousand are normal.

- **Selected tables and views:** `-syncmode=partiallist -synclist=T1,T2` instead of `fullall`.
- **Drop tables whose elements you deleted,** without a full sync: `-syncmode=drop -droplist=T1,T2` (about 25 s). The rows in `SQLDICTIONARY` and `TABLEIDTABLE` stay.

## Reporting back

Say what was built and how, for example: "Full build of package ContosoCustomizations, labels compiled, ABCVehicleBrand synced, AOS restarted: 0 errors; project elements have 1 warning, pre-existing." Say so when a build was only `-CheckOnly`: then nothing is deployed and the change can't be tested yet. List any warnings your change introduced and any `[other]` errors you left alone, with the reason.

After a deploying build, test the change in the client with `d365-xpp-mcp-test` when the D365 MCP tools are available. The first page load takes about a minute, and the first call through the D365 MCP data tools takes about 75 s more. Don't mistake either for a hang.

## Gotchas

- Don't run two builds of the same package at once, or while Visual Studio is building it. They share the `XppMetadata` cache and the package bin.
- The build restarts the AOS: tell the user before building on a VM others are testing on, or use `-CheckOnly`.
- The build needs an elevated session (the agent started as administrator). If the helper refuses, say so and use `-CheckOnly` until the user can run elevated.
- A build killed halfway (a tool timeout, a closed session) can leave IIS and the batch service stopped. Check `W3SVC` and `DynamicsAxBatch` and start what was running (`iisreset /start`, then the batch service).
- The sync state is kept per module under `%TEMP%\xppc-state`, not in the database. After a database restore, build once with `-Sync`. Deleting the state makes the next build compile the labels and sync the project's tables again.
- The sync covers the project's tables, views and data entities. A change that needs a wider sync (an EDT's string size used by tables outside the project, or a full sync after many changes) isn't detected: see [Full sync and dropped tables](#full-sync-and-dropped-tables).
- "No diagnostics log was written" means xppc itself failed; its console output is in the report and in `xppc.out.txt` in the log folder. Usual causes are a concurrent build or low disk space.
- A sudden burst of errors in unrelated elements (unresolved .NET types) means the package's own `bin` folder is incomplete: run one `-Full` build.
- `xppc` always compiles the whole package; its `-classes=` filter is accepted and ignored. Its `-modelmodule` is the package folder name, which isn't always the descriptor's `ModelModule`.
- The build doesn't update the cross-reference database, so `d365-xpp-xref` doesn't see your changes until you update it (that skill's *Updating the database*) or Visual Studio builds them with cross references.
- **.NET types:** a local xppc resolves any assembly in `PackagesLocalDirectory\bin`, but the Azure DevOps pipeline build only has the assemblies that some package declares as a reference (`<Package>\<Model>\AxReference\<Assembly>.xml`). A local build can pass while the pipeline fails with "Referenced assembly '...' failed to load". Before using a .NET type in X++, check that its assembly has an `AxReference` in the model's package or a package it references (`Descriptor\<Model>.xml` → `ModuleReferences`), and that the public signatures you call don't expose types from other assemblies. If none does, ask the user before adding a reference.
- Without `-CheckLabels`, xppc does **not** check label references: an unknown `@ABC:Foo` compiles and shows up raw in the UI. When you add labels, check them in `<model>\AxLabelFile\LabelResources\en-US\<File>.en-US.label.txt` (`Id=Text` lines, comment lines start with a space and `;`; UTF-8 with BOM, CRLF), or build with `-CheckLabels`. Its output is noisy on legacy code that references label files missing from the box.
