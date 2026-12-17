# D365FO X++ Development (`trud-d365fo-xpp`)

Skills that help an AI agent develop in X++ for Microsoft Dynamics 365 Finance and Operations (D365FO) on a standard development VM.

## Install

```
/plugin install trud-d365fo-xpp --marketplace TrudAX/d365fo-xpp-skills
```

## Written for Claude Opus 5.5

The skills assume a model at the level of Claude Opus 5.5. They don't teach X++, PowerShell, SQL or git. They hold what such a model doesn't know or gets wrong: rules that were compiled and run, exact names, arguments and file formats, database schemas, traps found in practice, and the author's conventions.

The plugin contains only Markdown and one image. Where a skill needs a tool (the build, the project file update, the form pattern check, the trace parameter mapping), it carries a precise specification, and the agent writes the tool from it as a PowerShell script on first use and reuses it afterwards. Each tool is written to the `.d365-xpp\helpers` folder in your user profile, or to the folder your project instructions (CLAUDE.md or AGENTS.md) name, and the agent tells you its path. You can read, keep or delete these scripts like any other file the agent writes; when a new plugin version changes a specification, the agent writes that tool again.

## Skills

### `d365-xpp-compile`

Before the agent creates or changes X++ elements (classes, tables, forms, extensions, EDTs, enums, menu items, data entities, security objects, labels), the skill makes it set up the task: the task's own Visual Studio project and, when the code is in git, its own branch, both named by your project's rules (the project instructions, or the pattern of the existing projects and branches). The agent doesn't switch branches over uncommitted changes, and never commits or pushes unless you ask. After the changes, the skill makes the agent:

1. Add the changed elements to the task's Visual Studio project (`.rnrproj`), the way Visual Studio does, and remove deleted ones. The element XML and the project file are normalized to the Visual Studio file format (UTF-8 without BOM, CRLF, no newline at end of file), so git diffs stay clean.
2. Build the project the way a Visual Studio build does on a CHE or VHD development VM, where X++ is built into the running environment: stop the AOS (IIS) and the batch service, compile the package with `xppc.exe` into `PackagesLocalDirectory\<Package>\bin`, compile the package's labels when they changed, sync the project's tables, views and data entities when they changed, and start IIS and the batch service again, so the change can be tested right away. A check-only build compiles into a scratch folder and leaves the running environment alone.
3. Analyse the result: every error, marked as in the project or outside it, warnings for the project's elements only, and the exact XML file line and source text for each code error. The agent fixes the errors and builds again, then runs a full build before handing the work back.

Before compiling, the build checks every project element file for XML that Visual Studio and the compiler silently ignore: a property out of order, an unknown property name, or a wrong XML namespace. Such an element compiles without error but loses those properties. The check reads the element classes in the D365FO metadata assembly to know the exact order and namespace of every property.

### `d365-xpp-conventions`

When the agent creates X++ elements, the skill makes it apply the defaults that the TRUDUtils Visual Studio add-in generated, without being asked:

- **Tables:** a key EDT with its table reference, the key field set up as non-editable, mandatory, and the alternate, primary, clustered and replacement key. The audit fields, row version change tracking, `CacheLookup` Found, the standard field groups plus `Overview`, and a `find` method.
- **Fields:** an EDT for every field, labels on the EDT rather than on the field, foreign-key relations taken from the EDT, and field groups.
- **Forms:** simple list and list-and-details (tabular grid) layouts for setup tables, plus the display menu item and View/Maintain privileges.
- **RunBase classes:** defaults for dialog parameters, a query, a caller record or file upload. It runs in batch only when that's asked for or needed.
- **Names:** extensions, extension classes, event handler classes (one per element), menu items and privileges (one Maintain privilege for a data entity). Existing extensions in the model are reused.
- **Code:** literal text unless you ask for labels, one return point per method, no trivial comments.
- **Questions instead of guesses** on an unclear table design, and a stop on security errors.

The project's own conventions (the project instructions, or the existing elements in the model) take precedence. The form pattern check runs the platform's form pattern engine, the code behind the form designer's *Apply pattern*: it lists the controls a pattern requires, and reports or fixes the places where a form doesn't match its pattern. The X++ compiler doesn't check patterns.

### `d365-xpp-extensions`

When the agent writes or reviews an extension of standard code (a Chain of Command wrapper, an event handler, a form, data source or control extension, a lookup, or a field added to a RunBase or SysOperation dialog), the skill gives it the rules that are easy to get wrong from memory, and recipes to copy: which mechanism fits, what can and can't be wrapped, where `next` may stand, when a table wrapper or data event isn't called, where a field must be assigned to be saved, the order of form events, how to stop a save, lookup and dialog recipes, and patterns that compile and are wrong. The rules were compiled and run on application version 10.0.39, and the skill lists the few that weren't. It runs and changes nothing by itself.

### `d365-xpp-process-guide`

When the agent builds or changes a Warehouse Management mobile app flow on the Process Guide framework, the skill gives it the framework's run-time behaviour as the source implements it: when a step advances or re-prompts, that steps without a page run in the same server call, how the navigation route splices steps, how control names become keys of the pass, and how buttons map to actions. It also covers the two registrations that fail silently when they're wrong (matching enum names and the opt-in method), and templates for a controller, steps, page builders, Yes/No prompts and conditional navigation, which compiled as written on application version 10.0.39. It runs and changes nothing by itself.

### `d365-xpp-mcp-test`

After a deploying build, the skill makes the agent test the change in the running environment through the form and data tools of the D365 ERP MCP server, instead of clicking the browser: open the menu item, fill a RunBase dialog, answer a message box, filter and mark grid rows, read the infolog, and run warehouse mobile app flows in the `WHSWorkExecute` emulator. It needs the MCP server's tools in the agent's session; if they aren't there, the agent asks you to set them up.

### `d365-xpp-xref`

When you ask where an X++ element is used ("which classes use `SalesLine.SalesPrice`", "who calls this method", "what extends this class"), the skill makes the agent query the cross-reference database that the X++ compiler fills during a build (`DYNAMICSXREFDB`, the same data as Visual Studio's *Find references*), instead of searching thousands of source files. It also lists the existing `[ExtensionOf]` classes of a class, table or form, so that a new Chain of Command method goes into the model's existing extension class. The results reflect the last build that updated cross references; when you ask, the agent updates them for one package from the command line.

### `d365-xpp-trace-parser`

When you have captured a trace (with *Include SQL parameter values*), the skill imports it into a Trace Parser database if you haven't done so, and makes the agent answer questions like "which code set this field on this record?" from the database: find the trace and its busiest threads, find the SQL statements on a table with the values each call bound, search all bound values for one value, print the X++ call stack of any statement, and list which methods ran in what order. It handles the traps of the trace schema: durations in 100-ns ticks, session ids that repeat per trace, and parent links that break in batch traces.

## Requirements

- A Windows D365FO development environment with `<drive>:\AosService\PackagesLocalDirectory\bin\xppc.exe`: a cloud-hosted (CHE) or local (VHD) development VM, where the AOS runs in IIS on the same machine.
- Windows PowerShell 5.1 (included in Windows) and `sqlcmd` (installed with SQL Server on a development VM).
- For the build: an elevated session (run the agent as administrator), because the build stops and starts IIS and the batch service, and a Windows account that can change the AOS database (`AxDB` on the local SQL Server by default) for the sync. A check-only build needs neither.
- For `d365-xpp-xref`: the `DYNAMICSXREFDB` database on the VM's SQL Server, readable by your Windows account (the default on a development VM).
- For `d365-xpp-trace-parser`: a trace imported into a Trace Parser database on a SQL Server your Windows account can read (usually the local one).
- For `d365-xpp-mcp-test`: the D365 ERP MCP server's tools in your agent's session.
- An agent that runs commands on the D365FO machine, such as Claude Code, or Cowork on the same machine. In claude.ai chat the skills load, but they can't reach the D365FO machine.
- Not supported or tested: the Unified Developer Experience (UDE), where custom metadata lives outside `PackagesLocalDirectory`.

## What the skills run and change

The plugin contains no scripts. The skills tell the agent which commands and queries to run, and the agent writes the PowerShell helper scripts described above from the specifications in the plugin. Everything runs locally. Nothing connects to the internet: the only connections are to the local SQL Server (or the server you name), the git remote you configured, and, for `d365-xpp-mcp-test`, the D365 environment whose MCP tools you added to your agent.

The build does what a Visual Studio build does on a CHE or VHD development VM. This is how X++ development works there: the AOS runs the package binaries that the build writes, so the build changes the running environment. A check-only build only compiles into a scratch folder and changes none of this, apart from the compiler cache.

- **Writes** the helper scripts to the `.d365-xpp\helpers` folder in your user profile (or the folder your project instructions name), when they are missing or their specification changed.
- **Runs** `xppc.exe`, `LabelC.exe` and `SyncEngine.exe` from `PackagesLocalDirectory\bin`, and `iisreset.exe`.
- **Stops and starts** IIS and the `DynamicsAxBatch` batch service around each build. It starts only what was running before. This restarts the AOS.
- **Writes** the compiled package to `PackagesLocalDirectory\<Package>\bin` and its label resources to `PackagesLocalDirectory\<Package>\Resources`, as Visual Studio does. Build logs, the build state (which label and table files were seen at the last label compile and sync) and check-only output go to your temp folder.
- **Changes** the AOS database schema, when you agree to it: a full sync (`-syncmode=fullall`), with IIS stopped meanwhile, or dropping the tables of deleted elements (`-syncmode=drop`). A full sync removes tables that are no longer in the metadata.
- **Changes** the AOS database schema in the build: a partial sync (`SyncEngine.exe -syncmode=partiallist`) of the project's tables, views and data entities, and the elements its extensions extend, when their files changed since the last sync or when asked. It connects with Windows authentication to `AxDB` on the local server.
- **Loads** the D365FO metadata assemblies from `PackagesLocalDirectory\bin` into a PowerShell session: to check the element XML against the metadata classes, and to read the form pattern catalog and form metadata.
- **Updates** the package's `XppMetadata` compiler cache, in check-only builds too. Visual Studio updates the same cache, and it isn't source-controlled.
- **Edits** the `.rnrproj` project file of the task (items added or removed; CRLF line endings), and the element XML files the agent changed (line-ending and BOM normalization only). For a new task it creates a `.rnrproj` and `.sln`.
- **Edits** a form XML file when the agent applies the form's patterns: it sets the properties the patterns require and saves the form through the D365FO metadata API, which also refreshes that form's entry in the `XppMetadata` cache. Checking a form only reads it, but the metadata API creates the standard empty `Ax*` element folders of the model, and the package's `XppMetadata` folder, when they are missing.
- **Runs** `sqlcmd.exe` with Windows authentication against the local SQL Server, or the server you name (`d365-xpp-xref`, `d365-xpp-trace-parser`). The agent writes each query to a small `.sql` file in your temp folder first.
- **Reads** the `DYNAMICSXREFDB` cross-reference database with `SELECT` queries (`d365-xpp-xref`). A query may fill a temporary table that lives only for that `sqlcmd` session.
- **Updates** `DYNAMICSXREFDB` for one package with `xppc.exe -xrefonly`, as a Visual Studio build with cross references does, only when you ask for it or agree to it (`d365-xpp-xref`). The build itself never writes to that database.
- **Imports** a trace file you name into a Trace Parser database with the console mode of the Trace Parser program, when you ask for it (`d365-xpp-trace-parser`).
- **Reads** a Trace Parser database with `SELECT` queries only, using Windows authentication (`d365-xpp-trace-parser`). To find it, the agent lists the databases on the server (`sys.databases` in `master`) and checks which hold the Trace Parser tables; it asks you when there are several.
- **Deletes** compiler-cache files whose source element no longer exists, only when asked to clean stale cache entries.
- **Uses** the D365 ERP MCP server's tools that you added to your agent (`d365-xpp-mcp-test`): it opens forms, sets values and clicks buttons in the environment as your user, as you would in the browser, and may create test data there.

Outside the build, `d365-xpp-compile` tells the agent to run `git` in the repository that holds the model: `git status` and `git branch` to check the state, `git fetch` from your configured remote, and `git switch -c` to create and switch to the task's branch when the working tree is clean. It never tells the agent to commit, push or open a pull request; the agent does that only when you ask.

## Privacy

This plugin collects no data. It contains no code; the commands and helper scripts the agent runs from its instructions run only on your machine. They make no internet connections (only the local SQL Server connections described above), send no telemetry, and send nothing to the plugin author or to any other service. The only network access the skills ask for is `git fetch` from the git remote you already configured, and the D365 MCP tools you added to your agent yourself.

- **What the agent reads:** your D365FO source files, Visual Studio project files, compiler logs, the form pattern definitions shipped with the platform, the cross-reference database (element paths, module names, and line numbers), for `d365-xpp-trace-parser` the trace database you imported (method names, SQL statements and the values they bound), and for `d365-xpp-mcp-test` the forms and data it opens in your environment.
- **What stays on your machine:** the helper scripts in your user profile, the `.sql` query files in your temp folder (they can contain the values you searched for, such as an order number), and the build logs, state and check-only output in your temp folder, which you can delete at any time (without the state, the next build compiles the labels and syncs the project's tables again).
- **What the agent sees:** the output the agent reads in your conversation (file paths, element names, compiler messages, cross-reference results, trace rows, form contents). It's handled under the terms of your agent's provider (for Claude, your Claude plan's terms), like anything else in the conversation.
- **Personal data:** the plugin collects none. A trace, and the forms the agent opens in a test, can contain business data from your D365FO environment, including user names and customer, order or item data. The agent prints only what it needs, but whatever it prints is in your conversation. Capture traces and run tests on environments where that's acceptable.

Questions: open an issue at https://github.com/TrudAX/d365fo-xpp-skills/issues.

## License

MIT. See [LICENSE](LICENSE).
