# D365FO X++ skills for Claude

A Claude plugin marketplace for Microsoft Dynamics 365 Finance and Operations (D365FO) development. It currently has one plugin, **`trud-d365fo-xpp`**. More X++ development skills will be added to it over time.

| Plugin | Skills | What it does |
|---|---|---|
| [`trud-d365fo-xpp`](plugins/trud-d365fo-xpp) | `d365-xpp-compile` | Before the AI agent changes X++ elements, it sets up the task's Visual Studio project and git branch; afterwards it adds the elements to the project and builds it the way Visual Studio does on a CHE or VHD development VM: `xppc` into the package bin (including a check for XML the compiler silently ignores), labels, a sync of the changed tables and entities, and an AOS restart, so the change can be tested. It analyses and fixes the compile errors. |
| | `d365-xpp-conventions` | When the agent creates tables, fields, forms, RunBase classes, extensions, menu items or privileges, it applies the defaults of the TRUDUtils add-in (audit fields, keys, field groups, EDTs and relations, form patterns, naming) and checks forms against their pattern with the platform's pattern engine. |
| | `d365-xpp-extensions` | When the agent writes or reviews a Chain of Command wrapper, an event handler, a form extension, a lookup or a dialog field, it applies rules that are easy to get wrong from memory (what can be wrapped, where `next` may stand, when a table wrapper isn't called, the order of form events) and compile-checked recipes for field, reference group and multi-select lookups and for RunBase and SysOperation dialogs. |
| | `d365-xpp-process-guide` | When the agent builds or changes a Warehouse Management mobile app flow on the Process Guide framework, it knows the framework's run-time behaviour (when a step advances, re-prompts or chains without a round trip, how the route splices, how control names become pass keys), the registration that fails silently when it's wrong, and templates for conditional steps and Yes/No prompts. |
| | `d365-xpp-mcp-test` | After a deploying build, the agent tests the change in the running environment through the D365 ERP MCP server's form tools: RunBase dialogs, message boxes, grids, the infolog, and warehouse mobile app flows in the `WHSWorkExecute` emulator. |
| | `d365-xpp-xref` | Answers "where is this used?" (callers, field usages, subclasses, overrides, existing `[ExtensionOf]` classes) by querying the local cross-reference database `DYNAMICSXREFDB`, instead of searching source files. |
| | `d365-xpp-trace-parser` | Reads a trace imported into a Trace Parser database: which SQL statement wrote a value and with which bind values, the X++ call stack of any statement, and which methods ran in what order, so the agent can link the trace to the X++ code. |

## Written for Claude Opus 5.5

The skills assume a model at the level of Claude Opus 5.5. They don't teach X++, PowerShell, SQL or git, and they don't repeat Microsoft Learn. They hold what such a model doesn't know or gets wrong: rules that were compiled and run, exact names, arguments and file formats, database schemas, traps found in practice, and the author's conventions.

The plugin contains no scripts, only Markdown. Where a skill needs a tool, such as the build, it carries a precise specification, and the agent writes the tool from it on first use (into a `.d365-xpp\helpers` folder in your user profile, or a folder your project instructions (CLAUDE.md or AGENTS.md) name) and reuses it afterwards.

## Install in Claude Code

```
/plugin install trud-d365fo-xpp --marketplace TrudAX/d365fo-xpp-skills
```

The skills load by themselves when the task matches: the compile skill around X++ changes, the conventions skill when the agent creates elements, the extensions skill when the agent writes or reviews an extension of standard code, the process guide skill for warehouse mobile flows, the test skill when a change should be checked in the client, the cross-reference skill when you ask where an element is used, and the trace skill when you ask the agent to read an imported trace. You can also invoke them directly, for example `/trud-d365fo-xpp:d365-xpp-compile`.

To get new versions, run `/plugin marketplace update trudax-d365fo`, then update the plugin from `/plugin`. From a terminal, run `claude plugin marketplace update trudax-d365fo`, then `claude plugin update trud-d365fo-xpp@trudax-d365fo`.

## Requirements

A Windows D365FO development VM, cloud-hosted (CHE) or local (VHD), with `AosService\PackagesLocalDirectory\bin\xppc.exe`, and Windows PowerShell 5.1. The build needs an elevated session, because it restarts the AOS. The cross-reference skill also needs read access to the `DYNAMICSXREFDB` database on the VM's SQL Server, the trace skill read access to the Trace Parser database the trace was imported into, and the test skill the D365 ERP MCP server's tools in the agent's session. The plugin's [README](plugins/trud-d365fo-xpp/README.md) describes exactly what the skills run, write, and change.

## Other recommended software

Besides the requirements above, this software lets the AI agent do more of a D365 task: work in web pages that need your sign-in, test in a running environment, run X++ scripts, and create Word and Excel documents.

### Install manually

| Software | Purpose |
|---|---|
| [Claude in Chrome](https://chromewebstore.google.com/detail/claude/fcoeoabgfenejglbffodgkkbkcdhcgfn) (extension for Google Chrome) | Lets the agent use web pages with your own sign-ins: the D365 client, LCS, Azure DevOps, the ticket system. On a development VM it also reaches the local D365 MCP route through the signed-in browser session ([notes/d365mcp-local-vhd](notes/d365mcp-local-vhd)). |
| D365 ERP MCP server | Form and data tools to test a change in a running environment, used by `d365-xpp-mcp-test`. It's part of D365 and is set up in each environment. The agent reaches it through the browser route above on a development VM. On cloud sandboxes, most projects can't get an Entra app: then the stdio proxy [claude-code-d365fo-mcp](https://github.com/axpolik/claude-code-d365fo-mcp) uses your Azure CLI sign-in. With an Entra app, Claude Code connects directly, or through the local HTTP proxy when the app has only a client secret. [notes/d365mcp-proxy](notes/d365mcp-proxy) compares the ways and has the setup. |
| [MXT X++ interpreter](https://github.com/TrudAX/MXTXppInterpreter) | Runs X++ scripts in an environment, to check data or logic without deploying code ([notes/d365-debugging-notes](notes/d365-debugging-notes)). It's a D365 model, deployed once to each environment where scripts should run. |
| [LibreOffice](https://www.libreoffice.org/) | Creates Word and Excel files, such as a design document or a list of records to review. A Node.js script writes the content as a flat ODF file (`.fodt`, `.fods`), and LibreOffice converts it to `.docx` or `.xlsx`, calculates the formulas, and exports PDF, PNG or CSV to check the layout and the values. |

### The AI agent can install these

Ask the agent, or let it install one when a task needs it.

| Software | Purpose |
|---|---|
| Node.js | Runs the stdio MCP proxy and the scripts that write Word and Excel files. |
| Python | Runs the HTTP MCP proxy in [notes/d365mcp-proxy](notes/d365mcp-proxy), and the scripts of [Anthropic's document skills](https://github.com/anthropics/skills) for Word, Excel and PDF files, with Python packages such as `openpyxl` and `pypdf`. |
| Azure CLI | Signs in to Azure for the stdio MCP proxy and for Azure DevOps REST calls. You sign in with `az login`. |
| GitHub CLI | Creates and reviews pull requests in GitHub repositories. You sign in with `gh auth login`. |

## Adding skills

See [CONTRIBUTING.md](CONTRIBUTING.md). It covers the repository layout, the skill folder and `SKILL.md` template, writing for the model that runs the skills, recipes and helper specs instead of scripts (and what trips the Claude directory's scan), keeping client details out of this public repo, which READMEs to update, the version bump, validation, and how a push becomes a new directory version. [CLAUDE.md](CLAUDE.md) points Claude Code sessions in this repo at the same rules.

## License

MIT. See [LICENSE](LICENSE).
