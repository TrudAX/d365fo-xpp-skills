Spec revision: 1

# Invoke-XppFormPattern helper

Shows D365FO form patterns, and checks or applies the patterns of a form, with the platform's own pattern engine: the code behind the form designer's *Apply pattern*. The X++ compiler doesn't check patterns, so this is the only check before someone opens the form in Visual Studio.

Everything below was run on a development VM with metadata assemblies 7.0.7996: the API calls, the outputs, and the acceptance checks.

## Parameters

| Parameter | Meaning |
|---|---|
| `-List` | List the active patterns. |
| `-Pattern <name>` | Alone: print the control tree the pattern requires. With `-Form`: use this design pattern instead of the form's (saved only with `-Apply`). |
| `-Version <v>` | With `-Pattern` alone: show this version instead of the active one. |
| `-Form <path>` | The form's `AxForm\<Form>.xml` file. Check the design and every sub-pattern container. |
| `-Apply` | With `-Form`: apply the patterns and save the form. |
| `-PackagesDir <path>` | PackagesLocalDirectory, when the search below doesn't find it. |

Without `-List`, `-Pattern` or `-Form`: print a usage line, exit 2.

## Output

`-List`, sorted by category, then name (some patterns have no category):

```
Active form patterns (category | name | version | friendly name):
 | ToolbarListDouble | 1.2 | Toolbar and List - Double
FormPatternGuideline | SimpleList | 1.1 | Simple List
GuidelineSubPattern | FieldsFieldGroups | 1.1 | Fields and Field Groups
```

`-Pattern SimpleList`:

```
Pattern SimpleList 1.1 (Simple List)
FormDesign  {Style=SimpleList, ColumnsMode=Fixed, Columns=1, ArrangeMethod=Vertical}
  - ActionPane "Application Bar" [required, many, any children]  {Style=Standard, WidthMode=SizeToAvailable, Width=-1, HeightMode=SizeToContent, Height=-1}
  - Group "Custom Filter Group" [required] sub-pattern: CustomAndQuickFilters
  - Grid "Simple List Grid" [required, any children]  {Style=Tabular, WidthMode=SizeToAvailable, Width=-1, HeightMode=SizeToAvailable, Height=-1}
  - Group "Footer" [optional] sub-pattern: FieldsFieldGroups | Custom | FillText | ImagePreview
Children must appear in this order unless marked "any order". A node with a sub-pattern is a container control whose <Pattern> must be one of the listed sub-patterns; run -Pattern <sub-pattern> for its contents.
```

`-Form`, then `-Form -Apply` on a form whose filter group is missing:

```
Form ABCVehicleBrand - pattern SimpleList 1.1 - 2 problem(s):
  Design: missing required child Group "Custom Filter Group" with sub-pattern CustomAndQuickFilters
  Design/MainGrid (Grid): Style is Auto, pattern wants Equals Tabular
Property problems are fixed by -Apply. Missing or extra controls must be fixed in the XML first.

NOT APPLIED - the control structure doesn't match. Nothing was saved.
  cannot apply: Design: SimpleList 1.1
  Design: missing required child Group "Custom Filter Group" with sub-pattern CustomAndQuickFilters
  Design/MainGrid (Grid): Style is Auto, pattern wants Equals Tabular
```

Success: `Form <name> - pattern <p> <v> - OK, the form matches its patterns.`, or after `-Apply`, `... - APPLIED and saved; the form matches its patterns.` Leave out `<v>` when it is empty.

Exit codes: 0 = OK, matches, or applied; 1 = the form doesn't match, has no design pattern, or `-Apply` was refused; 2 = setup failure, printed as `SETUP FAILED: <message>`, and an unknown name for `-Pattern` alone.

## Facts

**PackagesLocalDirectory** is found as `d365-xpp-compile` describes. The helper needs only this: `-PackagesDir` if given, else the folder in the `D365_PACKAGES_DIR` environment variable, else `<drive>:\AosService\PackagesLocalDirectory` on the first ready drive that has it. A folder counts only if it contains `bin\xppc.exe`. The helper uses it only to load the assemblies.

**Assemblies.** Load with `[Reflection.Assembly]::LoadFrom` from `<PackagesLocalDirectory>\bin`, in this order: `Microsoft.Dynamics.AX.Metadata.dll`, `Microsoft.Dynamics.AX.Metadata.Patterns.dll`, `Microsoft.Dynamics.AX.Metadata.Storage.dll`. Their dependencies (`Metadata.Core`, the `Metadata.Management.*` DLLs) resolve from the same folder by themselves.

**Pattern catalog** (namespace `Microsoft.Dynamics.AX.Metadata.Patterns`):

- `New-Object ...PatternFactory -ArgumentList $true`: `$true` includes the standard patterns, which are embedded in the Patterns DLL (nothing is read from disk). `$false` gives an empty catalog. 162 patterns, 63 of them active.
- `AllPatterns`. `GetPatternsByName(name, $false)` returns every version of a name, or an empty list. `GetPatternByName(name, version, $false)` returns null for a version that doesn't exist, so pick from `GetPatternsByName`: the requested version if given (a `-Version` that doesn't exist is a setup failure that lists the versions there are), else the one with `Active`, else the first.
- `Pattern`: `Name`, `Version` (a string: `1.1`, or old ones like `UX7 1.0`), `Active`, `FriendlyName`, `Category`, `Root` (the `PatternNode` of the design or container itself; its `Type` is `FormDesign` for a form pattern).
- `PatternNode`: `Type` (control type: `ActionPane`, `Group`, `Grid`...), `FriendlyName`, `RequireOne` (required), `AllowMany`, `IsOneOf` (its `SubNodes` are alternatives), `Unordered`, `ChildrenUnconstrained`, `SubPatterns` (strings), `SubNodes`, `RestrictedProperties`.
- `PropertyRestriction`: `Name`, `Op` (`Equals`, `Not`, `Contains`), `ExpectedValue` (empty means "must be empty"), `Condition` (text, often empty).
- **`Custom` is not in the catalog.** It is a valid sub-pattern (164 references) and design pattern, meaning "no pattern". Looking it up fails, so skip it: don't test or apply a design or container whose pattern is `Custom`, but do check the patterned controls inside it.

**Analyzer:** `New-Object ...PatternAnalyzer`, then `TestPattern(control, pattern, $null)` returns a `PatternResult` tree. The control is anything `IPatternable` (`Microsoft.Dynamics.AX.Metadata.MetaModel`: `Name`, `Pattern`, `PatternVersion`): the form's `Design` (`AxFormDesign`) or any `AxFormControl`. `PatternResult`:

- `Control`, `Node` (the pattern node it matched), `Violations` (`PropertyViolation`: `PropertyName`, `ActualValue`, `Op`, `PatternValue`), `ExtraChildren` (true when the control has children that no pattern node matched).
- `ChildResults`: `IReadOnlyDictionary<PatternNode, List<PatternResult>>`, indexed by the child pattern node that matched; for an `IsOneOf` node, by the option node. It's a `Dictionary` underneath, so its lookup methods and indexer work from PowerShell. Enumerate it with `.GetEnumerator()`: a PowerShell `foreach` over the dictionary itself runs once, with the dictionary as the item. A list holds several results when the node `AllowMany`.
- The analyzer doesn't enter a container whose node has `SubPatterns`: test that container separately, with its own `Pattern` and `PatternVersion`.

**Matching caveat:** the analyzer matches child controls to pattern nodes by control type and order, not by name. A control in the wrong place is reported twice, as a missing required child and as "not allowed here"; a missing control can be reported on its neighbour, and an extra control of a matching type can take a slot meant for another. When a report looks odd, compare the form's controls with the `-Pattern` tree.

**Apply:** `[Microsoft.Dynamics.AX.Metadata.Patterns.Extensions]::ApplyPattern(control, pattern)` (static) returns false when the control structure doesn't match. When it returns true, it has set `Pattern`, `PatternVersion` and every enforced property, in memory only. It doesn't enter sub-pattern containers: apply each one separately. A check uses the version the form declares; apply uses the active version, so it also moves `PatternVersion` to it (confirmed: `UX7 1.0` became `1.1`).

**Reading and saving the form** (namespace `Microsoft.Dynamics.AX.Metadata.Storage`):

- The form file is `<root>\<Package>\<Model>\AxForm\<Form>.xml`, and `<root>\<Package>\Descriptor\<Model>.xml` describes its model. Create the provider on that root: `(New-Object ...MetadataProviderFactory).CreateDiskProvider(<root>)`. The root is PackagesLocalDirectory for a form under it, the repository's metadata folder when the path goes into a repository whose package folders are linked into PackagesLocalDirectory, or a scratch copy.
- Don't put the provider on PackagesLocalDirectory for every path: `ModelManifest.GetModelInfoFromFilePath(path)` compares paths without following links, so it returns null for the repository path of a linked package.
- The provider creates the standard empty `Ax*` folders in the model folder and an `XppMetadata` folder in the package folder when they are missing (real model folders already have them).
- `$modelInfo = provider.ModelManifest.GetModelInfoFromFilePath(path)`, then `provider.Forms.Read(<file name without .xml>, (New-Object Microsoft.Dynamics.AX.Metadata.MetaModel.ModelLoadInfo -ArgumentList $modelInfo))`. Read through the load info of the model that holds the file, not from whichever model has a form of that name. A missing form returns null. Inconsistent metadata throws, for example `Metadata for Form:'X' is Corrupted. control:'Y' in SourceCode node doesn't exist in Design Node.` after a control with methods was deleted from the design: report the message.
- Children of a control: its `Controls` collection, which only container control types have; treat a missing property as no children.
- Save: `provider.Forms.Update($axForm, provider.ModelManifest.ConstructSaveInfo($modelInfo))`. It rewrites the whole form file in the Visual Studio format (UTF-8 without BOM, CRLF, no newline at the end). A form whose `<SourceCode>` has a `<Members>` element comes back byte for byte; one without it gains `<Members i:nil="true" xmlns="" />`, which is harmless (about half the standard SimpleList forms have none), and writes the form's entry in the compiler cache, `<Package>\XppMetadata\<Model>\AxForm\<Form>.xml`.

## Algorithm

1. Find PackagesLocalDirectory, load the three assemblies, and create the catalog. Any failure: `SETUP FAILED`, exit 2.
2. `-List`: print the active patterns. Exit 0.
3. `-Pattern` without `-Form`: look the pattern up (with `-Version`). Unknown: say so, suggest `-List`, exit 2. Print the header (add ` - NOT the active version` when it isn't active), then the root line: `Root.Type` and its restrictions. Then walk `SubNodes` recursively, indented two spaces per level starting at one level, one line per node: `- <Type> "<FriendlyName>" [<flags>]`, then ` sub-pattern: A | B` when it has sub-patterns, then `  {<restrictions>}`. Flags: `required` or `optional`, then `many`, `one of the following`, `any order`, `any children` as they apply. Don't descend into a node that has sub-patterns. A restriction prints as `Name=Value` for `Equals`, else `Name Not Value` or `Name Contains Value`, with `''` for an empty value and ` (if <Condition>)` when there is one. End with the note shown in the sample. Exit 0.
4. `-Form`: resolve the path; it must be in an `AxForm` folder. Take the root three folders above `AxForm`, create the provider, get the model info (null: "no model descriptor for this file under <root>; pass the path under PackagesLocalDirectory"), and read the form (null or an exception: report it). All of these are setup failures, exit 2.
5. With `-Pattern`, set the design's `Pattern` to it and its `PatternVersion` to empty. If the design has no `Pattern`: `Form <name> has no <Pattern> on its Design. Set it (or pass -Pattern <name> -Apply), then run again.`, exit 1.
6. Check (a function, also used after apply), for a control, its path and a pattern name and version:
   - `Custom`: find the top-most descendants that have a `Pattern` (walk down, stop at each one found) and check each of them with its own pattern and version.
   - Otherwise look the pattern up with the given version (unknown name: problem `<path>: unknown pattern '<name>'`), run `TestPattern`, read the result (step 7), then check each container that step 7 queued, with its own pattern and version.
   - The form check starts with the design, path `Design`, and the design's pattern and version.
7. Read a result, with the path of its control (`Design`, then `/<Name> (<Type>)` per level):
   1. Each violation: `<path>: <PropertyName> is <ActualValue, or (not set)>, pattern wants <Op> <PatternValue>`.
   2. If the result's node has sub-patterns, stop: the container's content belongs to its own check.
   3. For each child node of the result's node: its options are its `SubNodes` if `IsOneOf`, else the node itself. If no option has results in `ChildResults` and the node is `RequireOne`: `<path>: missing required child <Type "FriendlyName"> [with sub-pattern A | B]`, options joined with ` or `.
   4. For each child result: remember its control. If its option node has sub-patterns, the control's `Pattern` must be one of them: empty gives `needs <Pattern> set to one of: A | B`, another value gives `Pattern <p> is not allowed here; use one of: A | B`, a listed one queues the control for its own check. Then read the child result recursively.
   5. If `ExtraChildren` is true, every child control not remembered in 4: `<path>/<Name> (<Type>): not allowed by the pattern here (wrong type, wrong position, or extra)`.
8. Without `-Apply`: print the header and the problems (or OK), plus the hint line about `-Apply` when there are problems. Exit 0 or 1.
9. With `-Apply`: apply the active version of the design's pattern to the design, unless it is `Custom`. Then walk the whole control tree top-down and apply the active version of each control's pattern, skipping empty and `Custom` ones. Collect every false result and every unknown pattern name with its path.
10. If anything failed: print `NOT APPLIED - the control structure doesn't match. Nothing was saved.`, a `cannot apply: <path>: <pattern> <version>` line per failure, then the problems of a fresh check, indented. Save nothing. Exit 1.
11. Otherwise save (an exception: `SAVE FAILED: <message>`, exit 2), read the form again with the same load info, run the check, and print the result: `Form <name> - pattern <p> <v> - APPLIED and saved; the form matches its patterns.` and exit 0, or `... - APPLIED and saved; <n> problem(s) remain:` with the problems and exit 1.

## Acceptance checks

Run them before relying on a newly written helper. None of them changes a real file.

1. `-List` prints the active patterns, including `SimpleList`, `SimpleListDetails-Grid`, `FieldsFieldGroups` and `ToolbarList`, and exits 0.
2. `-Pattern SimpleList` prints the tree in the sample and exits 0. `-Pattern NoSuchPattern` exits 2.
3. `-Form` on standard forms in `PackagesLocalDirectory\ApplicationSuite\Foundation\AxForm`: one with `<Pattern xmlns="">SimpleList</Pattern>` and one with `SimpleListDetails` whose tab pages use `Custom` (for example `CustBillingCode`). Both report OK and exit 0; the files' last-write times don't change. If a package is linked into PackagesLocalDirectory from a repository, check one of its forms through the repository path too.
4. `-Apply` on a copy only. Copy `<Package>\Descriptor\<Model>.xml` and a SimpleList form whose `<SourceCode>` has a `<Members>` element (for example `IndOpCodes_BR` in `ApplicationSuite\Foundation`) to `%TEMP%\<scratch>\<Package>\Descriptor` and `...\<Package>\<Model>\AxForm`.
   - Delete the grid's `<Style>` element. `-Form` exits 1 with `Style is Auto, pattern wants Equals Tabular`; `-Apply` exits 0 with `APPLIED and saved`, and the file is identical to the original copy again.
   - Delete the filter group control instead. `-Apply` exits 1 with `NOT APPLIED`, and the file is unchanged. (Deleting the action pane makes the form unreadable when its buttons have methods: see the read exception above.)
   - Delete the scratch folder afterwards.
