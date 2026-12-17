---
name: d365-xpp-xref
description: Find where a Dynamics 365 Finance & Operations (D365 F&O, AX7) X++ element is used, from the cross-reference database (DYNAMICSXREFDB) instead of source files. Use this when the user asks "where is X used", "who calls method Y", "which classes use SalesLine.SalesPrice", "find references", "what extends/implements class Z", "which methods have attribute A", or wants an impact analysis before changing a field, method, EDT, enum or class. Also before writing a Chain of Command extension or event handler, to find the model's existing class for that element.
---

# D365 X++ cross references

Visual Studio's *Find references* reads the cross-reference database that the X++ compiler fills during a build (`DYNAMICSXREFDB` on the local SQL Server of a development VM). Querying it with `sqlcmd` answers "who uses this?" in a second and a few lines, where searching the XML of ApplicationSuite takes minutes and floods the context. Prefer it to Grep over `PackagesLocalDirectory` for any usage question. The queries below are read-only SELECTs with Windows authentication; only [Updating the database](#updating-the-database) writes.

## Steps

1. **Build the target path** (see [Path format](#path-format)). For a field, EDT, enum, table, form or menu item, also find its metadata path, or usages in forms, data entities, queries and field groups are missed.
2. **If you aren't sure of a path, look it up** with the [element path query](#element-paths). Stored names don't always match the AOT casing, and a typo returns nothing.
3. **Run the [references query](#references-to-an-element)**, filtered as narrowly as the question allows (module, source path, kind). Start at the Object level: one row per referencing element, the shortest output.
4. **Drill down only if needed:** the Member level for the methods, the Line level for every reference with its line and column. Then open just the source files you need.
5. **Report** the list, and say that it reflects the last build that updated cross references (see Gotchas).

**Before writing a Chain of Command method or an event handler,** run the [extension query](#extension-and-handler-classes) on the class, table or form, filtered to the user's model (`@module = N'ContosoCustomizations'`). If the model already has an `[ExtensionOf]` class (or a handler class) for that element, add the method there instead of creating a second class. Projects usually keep one per element and model.

## Running a query

Write the query to a `.sql` file in the session's scratch folder or under %TEMP%, then run it. The same line works from PowerShell and from Bash:

```
sqlcmd -S . -E -d DYNAMICSXREFDB -b -W -s "|" -i 'C:\Users\<user>\AppData\Local\Temp\xref.sql'
```

From Bash you can skip the file: put the query in a quoted heredoc, `sqlcmd -S . -E -d DYNAMICSXREFDB -b -W -s "|" <<'SQL'`, and end it with a line `SQL`.

- **Give `-i` a backslash path.** sqlcmd also reads `/` as an option switch: `-i C:/Users/...` fails with "The -E and the -U/-P options are mutually exclusive".
- **One query per sqlcmd call:** the queries create the temporary table `#t`.
- **Keep element paths inside the SQL,** not in command-line arguments: Git Bash rewrites an argument such as `/Tables/SalesLine` into `C:/Program Files/Git/Tables/SalesLine`.
- **Don't pipe a PowerShell here-string into sqlcmd:** PowerShell can prefix a byte order mark, and sqlcmd fails with "Incorrect syntax near" an invisible character.
- **Output:** a header, a dashes line, `|`-separated rows, then `<n> row(s)`, followed by ` - row limit hit` when `@top` cut the result. Narrow the filters rather than raising `@top`. `-b` makes a SQL error exit with code 1. A connection failure prints `Login failed` or a `network-related` error: check the server (`-S`) and database (`-d`) names. If an ODBC Driver 18 sqlcmd reports an untrusted certificate, add `-C` (not tested here: the tested VM has the Driver 17 sqlcmd).

**Values.** Each query starts with DECLARE lines: set the values, and leave an unused filter `NULL`. Write values as `N'...'` literals (double any `'`). Text values are LIKE patterns: `*` or `%` is a wildcard, and the query escapes `[` and `_` itself, so write names as they are (unescaped, the `_` in `SalesTable_Extension` would match any character). A value without a wildcard matches exactly, case-insensitive. Start patterns with a fixed prefix: a leading `*` scans all ~5 million names (about 30 s).

## References to an element

```sql
SET NOCOUNT ON;
DECLARE @target   nvarchar(450) = N'/Tables/SalesLine/Fields/SalesPrice', -- X++ path
        @mdTarget nvarchar(450) = N'Table/SalesLine/TableFieldReal/SalesPrice', -- metadata path, or NULL
        @module   nvarchar(255) = NULL, -- module (model) of the referencing element, e.g. N'ApplicationSuite'
        @source   nvarchar(450) = NULL, -- referencing path, e.g. N'/Classes/*', N'Form/*', N'/Classes/ABC*'
        @kind     tinyint       = NULL, -- reference kind number, see Reference kinds
        @top      int           = 500, @n int;
SET @target   = REPLACE(REPLACE(REPLACE(@target,   '[', '[[]'), '_', '[_]'), '*', '%');
SET @mdTarget = REPLACE(REPLACE(REPLACE(@mdTarget, '[', '[[]'), '_', '[_]'), '*', '%');
SET @module   = REPLACE(REPLACE(REPLACE(@module,   '[', '[[]'), '_', '[_]'), '*', '%');
SET @source   = REPLACE(REPLACE(REPLACE(@source,   '[', '[[]'), '_', '[_]'), '*', '%');
SELECT Id, Path INTO #t FROM dbo.Names WHERE Path LIKE @target
UNION SELECT Id, Path FROM dbo.Names WHERE Path LIKE @mdTarget OPTION (RECOMPILE);
SELECT TOP (@top) LEFT(s.Path, x.p - 1) AS Object, m.Module, COUNT(*) AS Refs
FROM #t t
JOIN dbo.[References] r ON r.TargetId = t.Id
JOIN dbo.Names s ON s.Id = r.SourceId
LEFT JOIN dbo.Modules m ON m.Id = s.ModuleId
CROSS APPLY (SELECT CHARINDEX('/', s.Path + '/', CHARINDEX('/', s.Path + '/', 2) + 1) AS p) x
WHERE (@module IS NULL OR m.Module LIKE @module)
  AND (@source IS NULL OR s.Path LIKE @source)
  AND (@kind IS NULL OR r.Kind = @kind)
GROUP BY LEFT(s.Path, x.p - 1), m.Module
ORDER BY Object
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
PRINT CONCAT(@n, ' row(s)', CASE WHEN @n >= @top THEN ' - row limit hit' END);
```

`x.p` is the end of the referencing element's path: `Object` is `/Classes/SalesLineType` or `Form/SalesTable`, and the rest is the member. Keep the target lookup in `#t`: with `t.Path LIKE @target OR t.Path LIKE @mdTarget` in the main query, a `NULL` `@mdTarget` plus a module filter made SQL Server start from the module's names (54 s instead of 0.2 s). `OPTION (RECOMPILE)` lets the optimizer drop the unused `NULL` filters.

**Member level** (one row per method): replace the SELECT, GROUP BY and ORDER BY lines with

```sql
SELECT TOP (@top) LEFT(s.Path, x.p - 1) AS Object, SUBSTRING(s.Path, x.p, 450) AS Member,
       m.Module, COUNT(*) AS Refs, MIN(r.Line) AS FirstLine
...
GROUP BY LEFT(s.Path, x.p - 1), SUBSTRING(s.Path, x.p, 450), m.Module
ORDER BY Object, Member
```

**Line level** (every reference): replace them with this SELECT and ORDER BY, and drop the GROUP BY:

```sql
SELECT TOP (@top) s.Path AS Source, m.Module, r.Line, r.[Column],
       CHOOSE(r.Kind, 'MethodCall', 'TypeReference', 'InterfaceImplementation', 'ClassExtended', 'TestCall',
              'Property', 'Attribute', 'TestHelperCall', 'Tag', 'MethodOverride') AS Kind, t.Path AS Target
...
ORDER BY s.Path, r.Line, r.[Column]
```

Examples: the direct subclasses of a class are `@target = N'/Classes/RunBase', @kind = 4`; the overrides of one of its methods are `@target = N'/Classes/RunBase/Methods/dialog', @kind = 10`; the methods marked obsolete are `@target = N'/Classes/SysObsoleteAttribute', @kind = 7` (see [Reference kinds](#reference-kinds) for attribute names). Leave `@mdTarget` `NULL` when the element has no metadata path (methods, class members, attributes).

## Element paths

Lists the paths that exist, with their module, which also answers "which model owns X":

```sql
SET NOCOUNT ON;
DECLARE @pattern nvarchar(450) = N'/Tables/SalesLine/Fields/Sales*', @top int = 500, @n int;
SET @pattern = REPLACE(REPLACE(REPLACE(@pattern, '[', '[[]'), '_', '[_]'), '*', '%');
SELECT TOP (@top) n.Path, m.Module
FROM dbo.Names n
LEFT JOIN dbo.Modules m ON m.Id = n.ModuleId
WHERE n.Path LIKE @pattern
ORDER BY n.Path
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
PRINT CONCAT(@n, ' row(s)', CASE WHEN @n >= @top THEN ' - row limit hit' END);
```

Metadata paths of an element: `Table/SalesLine/*/SalesPrice` (field), `Edt*/SalesPrice` (EDT), `Form/SalesTable` (form).

## Extension and handler classes

```sql
SET NOCOUNT ON;
DECLARE @of     nvarchar(450) = N'/Forms/SalesTable', -- class, table or form; its parts are included
        @module nvarchar(255) = NULL, -- e.g. N'ContosoCustomizations'
        @top    int = 500, @n int;
SET @of     = REPLACE(REPLACE(REPLACE(@of,     '[', '[[]'), '_', '[_]'), '*', '%');
SET @module = REPLACE(REPLACE(REPLACE(@module, '[', '[[]'), '_', '[_]'), '*', '%');
SELECT Id, Path INTO #t FROM dbo.Names WHERE Path LIKE @of
UNION SELECT Id, Path FROM dbo.Names WHERE Path LIKE @of + '/%' OPTION (RECOMPILE);
SELECT TOP (@top) s.Path AS Source, m.Module, MIN(r.Line) AS Line, MAX(t.Path) AS Extends
FROM #t t
JOIN dbo.[References] r ON r.TargetId = t.Id AND r.Kind = 2
JOIN dbo.Names s ON s.Id = r.SourceId
LEFT JOIN dbo.Modules m ON m.Id = s.ModuleId
WHERE (@module IS NULL OR m.Module LIKE @module)
  AND EXISTS (SELECT 1 FROM dbo.[References] a JOIN dbo.Names an ON an.Id = a.TargetId
              WHERE a.SourceId = r.SourceId AND a.Kind = 7 AND a.Line = r.Line
                AND an.Path = '/Classes/ExtensionOf')
GROUP BY s.Path, m.Module
ORDER BY m.Module, s.Path
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
PRINT CONCAT(@n, ' row(s)', CASE WHEN @n >= @top THEN ' - row limit hit' END);
```

`[ExtensionOf(formDataSourceStr(SalesTable, SalesLine))]` is stored as references on the attribute's line: an `Attribute` reference to `/Classes/ExtensionOf`, and `TypeReference`s to `/Forms/SalesTable` and `/Forms/SalesTable/DataSources/SalesLine`. The query matches the element and its parts on that line, so `Extends` shows the most specific part (data source, data field, control) a data source or control extension extends. `@of + '/%'` keeps out sibling elements such as `/Forms/SalesTableListPage`, which `/Forms/SalesTable*` would include.

**Event handlers of the element:** replace `an.Path = '/Classes/ExtensionOf'` with

```sql
an.Path IN ('/Classes/SubscribesTo', '/Classes/PreHandlerFor', '/Classes/PostHandlerFor',
            '/Classes/DataEventHandlerAttribute', '/Classes/FormEventHandlerAttribute',
            '/Classes/FormDataSourceEventHandlerAttribute', '/Classes/FormDataFieldEventHandlerAttribute',
            '/Classes/FormControlEventHandlerAttribute')
```

`Source` then lists the handler methods (`/Classes/<HandlerClass>/Methods/<method>`). For a delegate's subscribers (`SubscribesTo`), `@of` is the class or table that declares the delegate.

## Updating the database

`xppc -xrefonly` refreshes one package from its source. It writes no assembly, so the AOS can keep running. It changes `DYNAMICSXREFDB`: do it when the user asks, or offer it when the result is stale. It took about 3 minutes for a large customization package. Compile the package without errors first, and don't run it during another build of that package.

```
& "<PackagesLocalDirectory>\bin\xppc.exe" "-metadata=<PackagesLocalDirectory>" "-compilermetadata=<PackagesLocalDirectory>" -modelmodule=<Package> "-output=<an empty folder under %TEMP%>" "-referenceFolder=<PackagesLocalDirectory>" "-refPath=<PackagesLocalDirectory>\<Package>\bin" "-refPath=<PackagesLocalDirectory>\bin" -xrefonly -xrefSqlServer=localhost -xrefDbName=DYNAMICSXREFDB "-log=<log file>" "-xmlLog=<xml log file>"
```

Run it from `PackagesLocalDirectory\bin`. Compare the number of the module's names before and after (the count query under *Gotchas*).

## Path format

The database holds two path formats, one per provider:

| Element | X++ code (Xppc provider) | Metadata (Metadata provider) |
|---|---|---|
| Table / class / form | `/Tables/SalesLine`, `/Classes/SalesLineType`, `/Forms/SalesTable` | `Table/SalesLine`, `Class/<Class>`, `Form/SalesTable` |
| Table field | `/Tables/SalesLine/Fields/SalesPrice` | `Table/SalesLine/TableFieldReal/SalesPrice` (node by field type: `TableFieldString`, `TableFieldEnum`, `TableFieldInt64`...) |
| Table or class method | `/Tables/SalesLine/Methods/insert`, `/Classes/SalesLineType/Methods/validateWrite` | `Table/SalesLine/Method/<method>` (display and edit methods bound in metadata) |
| Class member variable | `/Classes/SalesLineType/Fields/salesLine` | |
| EDT / enum / enum value | `/Edts/SalesPrice`, `/Enums/SalesStatus`, `/Enums/SalesStatus/EnumValues/Invoiced` | `EdtReal/SalesPrice` (by base type: `EdtString`, `EdtEnum`...), `Enum/SalesStatus` |
| Display menu item | `/MenuItemDisplays/SalesTable` | `MenuItemDisplay/SalesTable` |
| Label | `/Labels/@SYS12345`, `/Labels/@<LabelFile>:<LabelId>` (used by both providers) | |

- X++ paths start with `/` and use plural type names. `/Forms/<Form>/...` sources are X++ code of the form, its data sources and controls.
- Metadata paths have no leading `/` and use the AOT node types. Their sources end with `?<Property>`, the property that holds the reference (`Form/SalesTable/FormDataSourceRoot/SalesLine/FormDataSourceField/SalesPrice?DataField`, `MenuItemAction/<Item>?Object`), and their line and column are 0. Form controls and data sources, data entity mappings, queries, views, field groups, indexes, menus and security reference elements only this way: `SalesLine.SalesPrice` has about 150 X++ referencing elements and about 100 more through `Table/SalesLine/TableFieldReal/SalesPrice`.

For anything else, find the path with the element path query, for example `/<Type>/<Object>*` or `<Type>/<Object>*`.

## Reference kinds

| Kind | Meaning |
|---|---|
| `MethodCall` (1) | Method call, or use of a class member variable |
| `TypeReference` (2) | Use of a type or a table field: declarations, field reads and writes, `select` statements. Almost all metadata references have this kind |
| `InterfaceImplementation` (3) | Class implements the target interface |
| `ClassExtended` (4) | Class extends the target class |
| `Property` (6) | Metadata property reference, e.g. `/Property/IsDelegate` |
| `Attribute` (7) | Attribute applied. The target is the attribute class under its full name: `[SysObsolete]` is `/Classes/SysObsoleteAttribute`, `[DataEventHandler]` is `/Classes/DataEventHandlerAttribute`. `ExtensionOf`, `SubscribesTo`, `PreHandlerFor` and `PostHandlerFor` are class names without the suffix (`/Classes/ExtensionOf`) |
| `Tag` (9) | Test tags |
| `MethodOverride` (10) | Method overrides the target method |

`[ExtensionOf(classStr(SalesLineType))]` is stored as two references on the attribute's line: an `Attribute` reference to `/Classes/ExtensionOf` and a `TypeReference` to `/Classes/SalesLineType`. So `@target = N'/Classes/SalesLineType', @kind = 7` finds nothing; use the extension query, which matches both.

## Gotchas

- **The data is only as fresh as the last build that updated cross references.** Standard models come pre-filled on a development VM. For custom code, recent changes are missing until the package is built in Visual Studio with cross references, or [updated from the command line](#updating-the-database). Say so when the result looks incomplete.
- **A model can be missing entirely.** "No extension class" or "no reference" from a model proves nothing if that model was never built with cross references. Check how many element paths it has: `SELECT COUNT(*) FROM dbo.Names n JOIN dbo.Modules m ON m.Id = n.ModuleId WHERE m.Module = N'ContosoCustomizations'`. A handful of rows (or none) means it isn't cross-referenced: search its `AxClass` folder instead.
- **Field references don't distinguish reads from writes:** both are `TypeReference`. To tell them apart, use the Line level and open the reported lines.
- **Stored names don't always match the AOT casing** (for example `/Classes/Runbase`). Matching is case-insensitive, so this only matters when you compare the output with file names.
- **About a third of the `References` rows are orphans** whose source element was deleted. Always inner-join both `SourceId` and `TargetId` to `Names`, as the queries do.
- **Large targets** (a whole table such as `/Tables/CustTable`, or a wildcard) can return tens of thousands of references. Stay at the Object level and add filters (`@module`, `@source`, `@kind`) instead of raising `@top`.
- **Schema:** `Names(Id, Path, ProviderId, ModuleId)`, `References(SourceId, TargetId, Kind, Line, Column)`, `Modules(Id, Module)`, `Providers(Id, Provider)` with 1 = `Xppc.exe` and 2 = `Metadata`. `Names.Path` is unique and indexed, case-insensitive.
