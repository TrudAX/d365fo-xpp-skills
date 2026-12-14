Spec revision: 2

# Add-XppProjectItem

Adds D365 F&O elements to a Visual Studio X++ project (`.rnrproj`) the way Visual Studio does, removes them, or creates the project. It also rewrites the element files and the project file in the Visual Studio file format, so that git diffs show only real changes. Idempotent: running it twice changes nothing the second time.

## Parameters

| Parameter | Meaning |
|---|---|
| `-Project <path>` | The `.rnrproj`, or a folder that holds exactly one at most two levels below it. With `-Create`: the path of the `.rnrproj` to create. |
| `-Element <spec>[,<spec>...]` | `AxType\Name` or `AxType/Name` (a trailing `.xml` is ignored), or the path of the element's `.xml` file. A spec that is rooted, or has more than two segments, is a path. Several values, or one comma-separated string. Mandatory except with `-Create`. |
| `-Remove` | Remove the elements' items instead of adding them (deleted or renamed elements). The files don't need to exist. |
| `-Create` | Create the project when the `.rnrproj` doesn't exist yet. Needs `-Model`. When it exists, it is used as it is. |
| `-Model <name>` | The model for `-Create`: the model name (`ContosoCustomizations`), not the package folder. |
| `-Template <rnrproj>` | With `-Create`: the project to copy. Default: a sibling project (step 3). |
| `-NoNormalize` | Don't rewrite the element files or the project file's line endings. |
| `-PackagesDir <path>` | PackagesLocalDirectory. Default: found as SKILL.md describes (*Finding PackagesLocalDirectory*). |

## Report

```
created project  C:\Repos\Contoso\Projects\ABC124_NewFeature\ABC124_NewFeature\ABC124_NewFeature.rnrproj (template C:\Repos\Contoso\Projects\ABC123_Feature\ABC123_Feature\ABC123_Feature.rnrproj)
created solution C:\Repos\Contoso\Projects\ABC124_NewFeature\ABC124_NewFeature.sln
fixed   project file : LF line endings
fixed   AxClass\ABCFoo : LF line endings, newline at end of file
added   AxClass\ABCFoo -> Classes
exists  AxTableExtension\SalesTable.ABC
added   AxLabelFile\Contoso_en-US -> Label Files
added   Contoso.en-US.label.txt (label resource of Contoso_en-US)
error   AxClass\ABCBar : source file not found: C:\Repos\Contoso\Metadata\...\AxClass\ABCBar.xml
saved   C:\Repos\Contoso\Projects\ABC124_NewFeature\ABC124_NewFeature\ABC124_NewFeature.rnrproj
```

Other lines: `created project ... (built-in template)`; `error <spec> : expected 'AxType\Name' or a path to the element .xml`; `error <path> : belongs to model '<A>', the project is on model '<B>'`; `error <AxType\Name> : malformed XML - <message>` (the item is still added). With `-Remove`: `removed AxClass\ABCOld`, `removed Contoso.en-US.label.txt (label resource of AxLabelFile\Contoso_en-US)`, `absent AxClass\ABCGone (not in the project)`. `saved` appears only when the project file changed.

## Exit codes

- 0: every element OK.
- 1: some element spec unreadable, its file missing or in another model, or its XML malformed.
- 2: `SETUP FAILED: <reason>`: no PackagesLocalDirectory, project not found or ambiguous, no `<Model>` in the project, unknown model, `-Create` without `-Model`.

## Facts

### File formats Visual Studio writes

| File | Encoding | Line breaks | End of file |
|---|---|---|---|
| Element XML (`<model>\Ax<Type>\<Name>.xml`) | UTF-8 without BOM | CRLF | no line break after the closing root tag |
| `.rnrproj` | UTF-8 without BOM (keep a BOM an existing project has) | CRLF | no final line break |
| `.sln` | UTF-8 with BOM, and the file starts with an empty line | CRLF | final line break |
| `.label.txt` | UTF-8 with BOM | CRLF | final line break |

- The Write tool saves LF line endings: that's why every edited element file goes through this helper.
- Normalizing an element file: read the bytes, decode as UTF-8, drop a leading BOM, turn every line break into CRLF, strip trailing CR and LF; write the bytes back (UTF-8 without BOM) only when the text changed. Report what was wrong: `UTF-8 BOM`, `LF line endings` (an LF without a CR before it), `newline at end of file`. Never touch indentation (element files use tabs) or anything else.
- Never normalize `.label.txt` files: they aren't project elements, and their final line break is correct.

### Project file

- The root `Project` element is in the MSBuild 2003 namespace (`schemas.microsoft.com/developer/msbuild/2003` with the `http` scheme). Take the namespace from the loaded root element, create new nodes in it, and use a namespace manager for XPath.
- The model is `/Project/PropertyGroup/Model`.
- Load with `PreserveWhitespace = $true`, so the file keeps its formatting, and insert whitespace nodes yourself: two spaces of indentation per level, CRLF line breaks.
- Save through an `XmlWriter` with `Indent` false, `NewLineHandling` None and UTF-8 with the file's original BOM choice, then turn every line break of the result into CRLF and write it. A project file with LF line endings is fixed even when nothing else changes (unless `-NoNormalize`).
- Visual Studio's item layout, after the `PropertyGroup`s and before the `Import` elements: one `ItemGroup` of `Folder` items, then one `ItemGroup` of `Content` items, each sorted by `Include`, ordinal and case-insensitive. A label file has a second item, its text file, which depends on it and has no `Link`:

```xml
  <ItemGroup>
    <Folder Include="Classes\" />
    <Folder Include="Label Files\" />
  </ItemGroup>
  <ItemGroup>
    <Content Include="AxClass\ABCFoo">
      <SubType>Content</SubType>
      <Name>ABCFoo</Name>
      <Link>Classes\ABCFoo</Link>
    </Content>
    <Content Include="AxLabelFile\Contoso_en-US">
      <SubType>Content</SubType>
      <Name>Contoso_en-US</Name>
      <Link>Label Files\Contoso_en-US</Link>
    </Content>
    <Content Include="Contoso.en-US.label.txt">
      <SubType>Content</SubType>
      <Name>Contoso.en-US.label.txt</Name>
      <DependentUpon>AxLabelFile\Contoso_en-US</DependentUpon>
    </Content>
  </ItemGroup>
```

- The label text file's name is the `LabelContentFileName` of the `AxLabelFile` XML (`<LabelContentFileName>Contoso.en-US.label.txt</LabelContentFileName>`). Sorting is by `Include` text only: a label text file named `ABC.en-US.label.txt` sorts before every `Ax...` item, as in Visual Studio.

### Visual Studio folders by element type

| Type | Folder | Type | Folder |
|---|---|---|---|
| AxClass | Classes | AxMenuItemAction | Action Menu Items |
| AxTable | Tables | AxMenuItemDisplay | Display Menu Items |
| AxTableExtension | Table Extensions | AxMenuItemOutput | Output Menu Items |
| AxView | Views | AxMenuItemActionExtension | Action Menu Item Extensions |
| AxViewExtension | View Extensions | AxMenuItemDisplayExtension | Display Menu Item Extensions |
| AxMap | Maps | AxMenuItemOutputExtension | Output Menu Item Extensions |
| AxMapExtension | Map Extensions | AxDataEntityView | Data Entities |
| AxForm | Forms | AxDataEntityViewExtension | Data Entity Extensions |
| AxFormExtension | Form Extensions | AxCompositeDataEntityView | Composite Data Entities |
| AxEnum | Base Enums | AxAggregateDataEntity | Aggregate Data Entities |
| AxEnumExtension | Base Enum Extensions | AxReport | Reports |
| AxEdtExtension | EDT Extensions | AxLabelFile | Label Files |
| AxQuerySimpleExtension | Query Extensions | AxResource | Resources |
| AxMenu | Menus | AxTile | Tiles |
| AxMenuExtension | Menu Extensions | AxSecurityPrivilege | Security Privileges |
| AxService | Services | AxSecurityDuty | Security Duties |
| AxServiceGroup | Service Groups | AxSecurityRole | Security Roles |
| AxConfigurationKey | Configuration Keys | AxSecurityPolicy | Security Policies |
| AxLicenseCode | License Codes | AxSecurityDutyExtension | Security Duty Extensions |
| AxMacroDictionary | Macros | AxSecurityRoleExtension | Security Role Extensions |

- `AxEdt` and `AxQuery` are filed by the concrete kind in the root element's `i:type` attribute (match the attribute by local name): AxEdtString EDT Strings, AxEdtInt EDT Integers, AxEdtInt64 EDT Integer64s, AxEdtReal EDT Reals, AxEdtEnum EDT Enums, AxEdtDate EDT Dates, AxEdtUtcDateTime EDT UtcDateTimes, AxEdtGuid EDT Guids, AxEdtContainer EDT Containers, AxEdtTime EDT Times; AxQuerySimple Simple Queries, AxQueryComposite Composite Queries. Unknown kind: `Extended Data Types` or `Queries`.
- Any other type: drop `Ax`, put a space before each capital that follows a lower-case letter, and add `s` (`AxWorkflowApproval` gives `Workflow Approvals`).

### New project

- Layout, the one Visual Studio uses: `<root>\<Name>\<Name>.sln` and `<root>\<Name>\<Name>\<Name>.rnrproj`, where `<root>` is the folder that holds the sibling projects. The `.sln` is written only when `<root>\<Name>` has none.
- **Template:** a sibling project of the same repository, so the new project carries the repository's own settings (build targets version, source control properties). Copy it with these changes: `Model` set to the model; `Name` and `RootNamespace` set to the new name; `ProjectGuid` set to a new GUID in braces, lower case (`{0f8e2a4c-...}`); any `StartupObject` property removed (it names an element of the sibling); every `ItemGroup` removed, with the whitespace before it (items, folders and references belong to the sibling). Keep everything else, including the `Import` elements.
- **Built-in structure**, when there is no sibling. Property references in conditions and values use MSBuild's usual property syntax, as Visual Studio writes them:
  - XML declaration with `utf-8`; root `Project` with `ToolsVersion="14.0"`, `DefaultTargets="Build"` and the MSBuild namespace.
  - A first `PropertyGroup`: `Configuration` (condition: the Configuration property is empty; value `Debug`), `Platform` (condition: Platform is empty; value `AnyCPU`), `BuildTasksDirectory` (condition: BuildTasksDirectory is empty; value: the MSBuildProgramFiles32 property followed by `\MSBuild\Microsoft\Dynamics\AX`), then `Model`, `TargetFrameworkVersion` `v4.6`, `OutputPath` `bin`, `SchemaVersion` `2.0`, `GenerateCrossReferences` `True`, `RunAppCheckerRules` `False`, `LogAppcheckerDiagsAsErrors` `False`, `DeployOnline` `False`, `ProjectGuid`, `Name`, `RootNamespace`.
  - A second `PropertyGroup` with the condition Configuration and Platform joined by `|` equal `Debug|AnyCPU`: `Configuration` `Debug`, `DBSyncInBuild` `False`, `GenerateFormAdaptors` `False`, an empty `Company` (written as an opening tag, a line break with the indentation, and the closing tag), `Partition` `initial`, `PlatformTarget` `AnyCPU`, `DataEntityExpandParentChildRelations` `False`, `DataEntityUseLabelTextAsFieldName` `False`.
  - A third `PropertyGroup` with the condition Configuration equal `Debug`: `DebugSymbols` `true`, `EnableUnmanagedDebugging` `false`.
  - Two `Import` elements: `Microsoft.Common.targets` in the folder of the MSBuildBinPath property, and the build tasks targets file in the folder of the BuildTasksDirectory property. The targets file is the highest-versioned `Microsoft.Dynamics.Framework.Tools.BuildTasks.<version>.targets` in the 32-bit Program Files folder's `MSBuild\Microsoft\Dynamics\AX` (compare versions as `[version]`, not as text), default `Microsoft.Dynamics.Framework.Tools.BuildTasks.17.0.targets`.
- **Solution file**, written new (a sibling `.sln` often carries source-control sections tied to its own project): an empty first line, `Microsoft Visual Studio Solution File, Format Version 12.00`, `# Visual Studio Version 17`, `VisualStudioVersion = 17.0.31903.59`, `MinimumVisualStudioVersion = 10.0.40219.1`, then

```
Project("{FC65038C-1B2F-41E1-A629-BED71D161FFF}") = "<Name>", "<Name>\<Name>.rnrproj", "{<PROJECT GUID>}"
EndProject
```

  then a `Global` block with four sections, indented with tabs: `SolutionConfigurationPlatforms` (preSolution) with `Debug|Any CPU = Debug|Any CPU`; `ProjectConfigurationPlatforms` (postSolution) with `{<PROJECT GUID>}.Debug|Any CPU.ActiveCfg = Debug|Any CPU` and `{<PROJECT GUID>}.Debug|Any CPU.Build.0 = Debug|Any CPU`; `SolutionProperties` (preSolution) with `HideSolutionNode = FALSE`; `ExtensibilityGlobals` (postSolution) with `SolutionGuid = {<NEW GUID>}`. GUIDs in the `.sln` are upper case; the project GUID is the one in the `.rnrproj`. `FC65038C-...` is the X++ project type.

## Algorithm

1. Find PackagesLocalDirectory.
2. **Project.** With `-Create` and a `.rnrproj` path that doesn't exist: `-Model` is required; the model must exist (a package with `Descriptor\<Model>.xml`, else setup failure); create the project (step 3). Otherwise resolve `-Project` (a file, or exactly one `.rnrproj` at most two levels below the folder). Read it, take its model, and find the model folder (`<package>\<descriptor Name>`). Any failure: `SETUP FAILED: <message>`, exit 2.
3. **Create.** Template: `-Template`, else the sibling `.rnrproj` files in `<root>` (both `<root>\*\*\*.rnrproj` and the flat `<root>\*\*.rnrproj`), those on the same model first, newest first; none: the built-in structure. Write the `.rnrproj` (UTF-8 without BOM, CRLF, no final line break) and print `created project`, then the `.sln` when `<root>\<Name>` has none, and print `created solution`.
4. Split the `-Element` values on commas and trim them; drop empty ones. Unless `-NoNormalize`, note when the project file has LF line endings (`fixed   project file : LF line endings`); it is then saved at the end.
5. **Remove mode.** For each spec, reduce it to `AxType\Name` (a path: its folder name and file name without `.xml`). Remove every `Content` whose `Include` equals it (case-insensitive), with the whitespace node before it, and then every `Content` whose `DependentUpon` equals it. An `ItemGroup` left empty goes too, with the whitespace before it; `Folder` items stay. Print `removed` or `absent`. Save when anything changed. Exit 1 if a spec was unreadable, else 0.
6. **Add mode.** For each spec:
   1. A path to an existing `.xml`: the type is its folder name, the name its file name without `.xml`, and the folder above the type folder must be the project's model (else `error ... belongs to model`). Otherwise `AxType\Name` gives the file `<model dir>\<AxType>\<Name>.xml`. The type must start with `Ax`. A missing file is an error; go to the next spec.
   2. Unless `-NoNormalize`, normalize the file and print `fixed` with what was wrong.
   3. Load the XML; a failure is an `error ... malformed XML` (count it, but continue).
   4. If no `Content` has this `Include` (case-insensitive): create it with `SubType` `Content`, `Name` the element name and `Link` `<folder>\<Name>`, children indented six spaces and the closing tag four. Insert it before the first sibling `Content` whose `Include` sorts after it, or at the end of the group. When the project has no `Content` group yet, create one before the first `Import`. Then add `<Folder Include="<folder>\" />` the same way if it's missing; a new `Folder` group goes before the `Content` group. Print `added <AxType\Name> -> <folder>`, else `exists`.
   5. For an `AxLabelFile`, add the label text item (`Include` and `Name` the `LabelContentFileName`, `DependentUpon` `AxLabelFile\<Name>`, no `Link`) if missing, and print it.
7. Save the project when anything changed (`saved <path>`). Exit 1 if any element failed, else 0.

## Acceptance checks

Use a scratch root under `%TEMP%` and delete it at the end. Use `-NoNormalize` whenever the elements are real files of the model, so the checks change nothing in the repository.

1. The file parses with `[System.Management.Automation.Language.Parser]::ParseFile` without errors, has no byte above 127, and its first line is `# Add-XppProjectItem - spec revision 2`.
2. `-Create` `<scratch>\HelperCheck\HelperCheck\HelperCheck.rnrproj` with the task's model, `-Template` one of the repository's projects, and `-Element` one class and one EDT of that model that exist (another type when the model has no EDT), with `-NoNormalize`. Check: the `.rnrproj` has no BOM, only CRLF line breaks and no final line break; its `ProjectGuid` is new; `Name`, `RootNamespace` and `Model` are right; none of the template's items is left; the class and EDT items and their two folders are in Visual Studio's layout (compare the indentation with the template); `<scratch>\HelperCheck\HelperCheck.sln` starts with a BOM and an empty line and names the project path and its GUID in upper case.
3. Run the same command again: both elements print `exists`, and the file is byte-for-byte unchanged.
4. `-Remove` the class: `removed`; again: `absent`. Add the model's label file, if it has one, with `-NoNormalize`: the `AxLabelFile` item and its `.label.txt` item appear; `-Remove` it: both go.
5. `-Create` `<scratch2>\Bare\Bare\Bare.rnrproj` in an empty scratch root: the built-in structure, valid XML, three `PropertyGroup`s, two `Import`s, the newest targets file name.
6. On first real use, after an element file was saved with LF line endings: the helper prints `fixed ... LF line endings`, and `git diff` of that file shows only the real change.
