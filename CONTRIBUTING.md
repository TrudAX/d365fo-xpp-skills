# Adding and changing skills

This repo is a Claude plugin marketplace (`trudax-d365fo`) with one plugin, `trud-d365fo-xpp`, that's listed in the Claude directory. Every push to `main` becomes a new directory version, and people who installed the plugin receive it. Follow the checklist below for every new skill or change.

## Where things go

```
.claude-plugin/marketplace.json                 marketplace catalog (one entry per plugin)
plugins/trud-d365fo-xpp/                        the plugin folder: the only part people install
  .claude-plugin/plugin.json                    manifest: name (never change it), version, description, links
  .claude-plugin/icon.png                       directory icon
  README.md                                     directory listing text: skills, what the skills run, privacy
  LICENSE
  skills/<skill-name>/SKILL.md                  one folder per skill
  skills/<skill-name>/references/               extra docs Claude reads on demand, including helper specs (optional)
README.md, CONTRIBUTING.md, CLAUDE.md, LICENSE  repo docs (not installed)
notes/                                          general notes (not installed, not reviewed, still public)
```

Everything a skill uses must be inside `plugins/trud-d365fo-xpp/`. Only that folder is installed.

`notes/` holds general notes that aren't part of the plugin. Commits that change only `notes/` or other files outside the plugin folder don't create a directory version or a review. Never reference `notes/` from the plugin, and follow the rules in [notes/README.md](notes/README.md): the repo is public.

## Write for the model that runs the skills

The skills are written for Claude Opus 5.5. A skill holds only what such a model doesn't know or gets wrong: rules that were compiled and run, exact names, arguments and file formats, database schemas, traps found in practice, and the author's own conventions. Don't explain X++, PowerShell, SQL or git basics, and don't repeat Microsoft Learn. When you aren't sure whether the model knows something, test it without the skill first.

State how a rule was confirmed. Rules that weren't compiled or run go in a "not run" list, as `d365-xpp-extensions` does.

## No scripts in the plugin

The directory accepts scripts only from verified organizations, so the plugin folder holds **only Markdown, text, JSON, YAML and PNG, JPEG, GIF, WebP or ICO images**. No `.ps1`, `.js`, `.py`, `.cs`, `.sql` or other code files, and no binaries.

Work that a script used to do is written in one of two ways:

- **Recipe:** the exact command, SQL query or API call in the skill's Markdown, which Claude runs directly. Use it for anything one command or one query does.
- **Helper spec:** for multi-step logic that runs many times per task and must be reliable or parse output, a `references/<HelperName>.md` file that specifies a Windows PowerShell 5.1 helper. Claude writes the helper from the spec on first use and reuses it.

### Helper specs

- The spec's first line is `Spec revision: <n>`. Raise it with every change to the spec: Claude rewrites a helper whose first line (`# <HelperName> - spec revision <n>`) carries another revision. Only the latest revision matters.
- Helpers are written to `%USERPROFILE%\.d365-xpp\helpers\`, unless the project instructions (CLAUDE.md or AGENTS.md) name another folder (for example a team folder in the repository, where a reviewed helper can be shared and is used as it is). Not under `%LOCALAPPDATA%`: in the Claude desktop app on Windows, folders written there are visible only to the app.
- A spec gives the purpose, parameters, an example of the report, exit codes (0 = OK, 1 = problems found, 2 = setup failure), the facts the helper needs (exe names and exact arguments, file locations, XML structure, .NET types and methods, SQL, encodings, edge cases found in practice), the algorithm as numbered prose steps, and acceptance checks for a freshly written helper.
- A spec is not a script: no code block longer than about 15 lines, except SQL queries and XML samples. Describe the logic in prose.
- Helpers use Windows PowerShell 5.1 syntax only (no `?:`, `??`, `?.`, or `&&`/`||` chains), ASCII-only source, and print a short structured report instead of raw logs. They write their own logs and state under `%TEMP%`. A helper that writes files Visual Studio reads (`.rnrproj`, `.sln`, element XML) sets CRLF itself.
- When a helper bug is found in use, fix the spec and raise its revision.
- The `d365-xpp-compile` build helper does what a Visual Studio build does on a CHE or VHD development VM: it stops and starts IIS and the batch service (elevated session), writes the package binaries and label resources in `PackagesLocalDirectory\<Package>`, and syncs the project's tables. Keep that behaviour in that helper (its check-only mode must stay free of it), and describe any change in the plugin README's **What the skills run and change**. Other helpers and recipes need no admin rights and change nothing outside the files they are given and `%TEMP%`, unless the README says so.

### What the directory scan flags

The scan reads every file in the plugin, **including Markdown, code blocks and comments**, with static heuristics, and it has flagged harmless code in this repo before. In any file of the plugin:

- don't show environment-variable reads in `${env:NAME}` form, and don't put a literal `http://` or `https://` URL in the same file as an environment-variable mention (credential heuristic);
- don't write MSBuild property text in dollar-parenthesis form; describe it in words;
- don't show package manager commands (`npm`, `pip`, `nuget`, `Install-Module`, `choco`), `Invoke-Expression`, `Start-Process`, splatting or encoded commands;
- don't name things key, token, secret or password unless they are credentials (they never are here).

## Checklist for a new skill

1. **Create `plugins/trud-d365fo-xpp/skills/<skill-name>/SKILL.md`.**
   - Use kebab-case for the name and follow the existing pattern, `d365-xpp-<topic>`.
   - Start from the template below. Anthropic's `skill-creator` skill can help draft and test it.
2. **Write the description as the situations that should trigger the skill,** not as a summary of the file. Claude decides when to load a skill from its description alone, and every description is in context in every session, so keep it short.
3. **Keep the `SKILL.md` body under about 500 lines.** Move long material into `references/*.md` and say in `SKILL.md` when to read each file.
4. **Recipes and helper specs only,** as described in [No scripts in the plugin](#no-scripts-in-the-plugin).
5. **Keep client details out.** This repo is public: no client or company names, model or package names, ticket numbers, server names, drive paths, or URLs from real projects. Use neutral examples such as `ContosoCustomizations`, `ABC123_Feature`, the `ABC` prefix, and `C:\Repos\Contoso\...`.
6. **Update the docs:**
   - `plugins/trud-d365fo-xpp/README.md`: add the skill under **Skills**. Extend **What the skills run and change** and **Privacy** if the skill runs, writes, deletes, or reads anything new. The directory's security scan compares the plugin's behaviour with this README, and anything undisclosed can fail the version.
   - Root `README.md`: add the skill to the table.
   - `plugin.json` `description` and the marketplace entry `description`: update them if the plugin's scope changed.
7. **Raise `version` in `plugin.json`.** Installed copies stay on the version they have until this number changes. Use semantic versioning: a new skill raises the minor number (`0.1.0` → `0.2.0`), and a fix raises the patch number (`0.2.0` → `0.2.1`).
8. **Validate and test** (see [Validate and test](#validate-and-test)).
9. **Commit and push to `main`,** then follow [Release](#release).

### `SKILL.md` template

```markdown
---
name: d365-xpp-<topic>
description: <What it does, in one sentence.> Use this when <the situations: what the user asks or what Claude just did, the D365FO element types or file names involved, phrases the user might type>.
---

# <Title>

<Why the skill exists and how it works, in a few lines. Explain reasons, not only rules: Claude follows instructions better when it understands them.>

## Steps

1. ...

## Helpers

<Only if the skill has helper specs: where the helper is written, when it is rewritten, and how it is called.>

## Gotchas

- ...
```

## Repository rules

- **Line endings:** `.gitattributes` has one rule, `* text=auto eol=lf`, so every file is stored and checked out with LF. Don't add other line-ending rules: the directory scanner refuses any `text`, `eol`, `crlf` or `binary=` rule whose line doesn't have `eol=lf` as its only eol setting (`* text=auto` and `*.ps1 text eol=crlf` were refused), and then scans nothing.
- **Files:** readable text and plain images only. Keep each file under 256 KiB and the plugin under 512 files. Use file names that are valid on both Windows and macOS.

## Validate and test

Run these from the repo root. If the `claude` command isn't on your PATH, use the `claude.exe` that the Claude desktop app keeps for Claude Code.

```bash
claude plugin validate ./plugins/trud-d365fo-xpp
```

```bash
claude plugin validate .
```

Both must print `Validation passed`. They don't run the directory's file-type, safety and policy checks.

Try the plugin from your working copy before pushing:

```bash
claude --plugin-dir ./plugins/trud-d365fo-xpp
```

In that session, check that the new skill is listed and triggers on a realistic request. Test a helper spec the way users meet it: delete the helper, let a fresh session write it from the spec, and run the spec's acceptance checks on a D365FO VM against a real project. For error paths, use a throwaway element and remove it afterwards.

## Release

1. **Push to `main`.** A GitHub webhook notifies the Claude directory within minutes, and the directory scans the new commit.
2. **Check the result** in the developer portal at claude.ai/directory/manage, on the plugin's **Versions** tab.
   - **Passes:** the version is published, either automatically with auto-publish or when you select **Publish**. A version can also be held for an Anthropic reviewer.
   - **Doesn't pass:** fix the problem, push again, and select **Check for new commits**.
3. **Update your own installed copy:**

```bash
claude plugin marketplace update trudax-d365fo
```

```bash
claude plugin update trud-d365fo-xpp@trudax-d365fo
```

## Adding a second plugin

Most new D365FO skills belong in `trud-d365fo-xpp`. Create a separate plugin only for a clearly different audience or install choice.

1. Create `plugins/<plugin-name>/` with the same layout, including its own `README.md` (at least 40 words, with the run, change, and privacy disclosures) and `LICENSE`.
2. Add an entry to `.claude-plugin/marketplace.json` whose `name` equals the plugin's `plugin.json` name.
3. Submit it in the developer portal as its own **Plugin bundle**. Each plugin folder is a separate directory listing.
4. Choose the plugin name carefully: it's permanent once people install it. Change only `displayName` after release.
