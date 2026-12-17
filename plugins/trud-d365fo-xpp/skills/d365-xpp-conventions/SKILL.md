---
name: d365-xpp-conventions
description: Conventions for creating Dynamics 365 Finance & Operations (D365 F&O, AX7) X++ elements as metadata XML - tables, fields (also in table extensions), EDTs, relations, setup forms and their patterns, RunBase/RunBaseBatch classes and other periodic operations, extensions, Chain of Command and event handler classes, menu items and privileges. Use this before writing the XML of any of these, even when the user only says "create a table for X", "add a field", or "make a job that updates Y".
---

# D365 X++ element conventions

Defaults for new elements, taken from the TRUDUtils Visual Studio add-in that generated them for years. Apply them without being asked. The user's explicit instructions win; so do the conventions already visible in the target model (if its key EDTs extend another type than `Num`, or its extension classes follow another scheme, follow the model).

## Before writing anything

- **Task project and git branch:** set them up first, as `d365-xpp-compile` describes (*Task setup*).
- **Prefix and model:** the ones the user or the project instructions (CLAUDE.md or AGENTS.md) name; otherwise infer them from existing elements in the target model. Ask only if neither tells you.
- **Table design: ask when in doubt.** If the request leaves a table, field, index or relation open (which table, type or size, mandatory, key, relation target, per company), ask once, with your proposed default for each point. This skill's defaults aren't doubts.
- **No labels unless asked.** Write literal text in `Label`, `HelpText`, `Caption` and X++ strings (`info("...")`, `checkFailed("...")`). Don't create label files or use label IDs (not even `@SYS` ones) unless the user asks for labels.
- **No trivial comments in X++:** none that repeat the code (`// Find the record`), no `///` headers that only restate the signature.
- **One return point per method:** a result variable (`boolean ret = true;`) instead of early returns.
- **Security errors: stop and ask.** The skill is for dev VMs with full rights. On access denied or a permission, policy or login error, report it and ask; don't work around it, unless the user or the project instructions say how.
- **Reuse existing extensions.** Before creating `<Element>.<Model>` or an extension class, look in the model folder for one (`AxTableExtension\SalesTable.*.xml`; a class with `[ExtensionOf(tableStr(SalesTable))]`, or the *Extension and handler classes* query of `d365-xpp-xref`) and add to it.
- **XML:** copy the root element (with its `xmlns` attributes) and the property order from a standard element of the same type. Element order and namespaces matter: forms use `xmlns="Microsoft.Dynamics.AX.Metadata.V6"` and menu items `xmlns="Microsoft.Dynamics.AX.Metadata.V1"` on the root, while tables, EDTs, classes and privileges have none. Anything misplaced is silently ignored; `d365-xpp-compile` reports it as `[ignored]`.
- **After writing:** add the elements to the project and build it (`d365-xpp-compile`). The build syncs the project's new or changed tables, views and data entities; a change that needs a wider sync (for example an EDT used by tables outside the project) needs a full sync: say so (`d365-xpp-compile`, *Full sync and dropped tables*).

## New table

A setup table (code + description) comes with its EDT, a form, a display menu item and two privileges, unless the user asks for less. Other tables (transactions, logs, parameters) get only what was asked, with the same table properties. Example names for prefix ABC and entity "Vehicle brand":

- **Table** `ABCVehicleBrand`: `Label` "Vehicle brands", `TableGroup` Group, `TitleField1` the key, `TitleField2` Description, `CacheLookup` Found, `CreatedBy`, `CreatedDateTime`, `ModifiedBy`, `ModifiedDateTime` and `AllowRowVersionChangeTracking` Yes.
- **Key EDT** `ABCVehicleBrandId`: string, `Extends` `Num` (no `StringSize` when it extends), `Label` "Vehicle brand", `HelpText` "Identification of the vehicle brand", `ReferenceTable` + `TableReferences` to the key field.
- **Key field** `VehicleBrandId` (entity name without the prefix): `AllowEdit` No (it stays editable on a new record), `IgnoreEDTRelation` Yes, `Mandatory` Yes.
- **Description field** `Description` with EDT `Description`.
- **Index** `VehicleBrandIdIdx` on the key, `AlternateKey` Yes; it is the table's `ClusteredIndex`, `PrimaryIndex` and `ReplacementKey`. Indexes are unique by default: a non-unique one needs `AllowDuplicates` Yes.
- **Field groups:** `AutoReport` (key), `AutoLookup`, `AutoIdentification` (`AutoPopulate` Yes, key), `AutoSummary`, `AutoBrowse`, and `Overview` (label "Overview": key, Description).
- **Method** `public static ABCVehicleBrand find(ABCVehicleBrandId _vehicleBrandId, boolean _forUpdate = false)`.

## New fields

- **Every field has an EDT.** Use the EDT the user names, creating it if it doesn't exist (`<Prefix><Name>`, label and help text on the EDT). Without one, pick a fitting standard EDT, else the type default: Int `Integer`, Real `Amount`, Date `TransDate`, DateTime `TransDateTime`, Time `TimeHour24`, Int64 `RefRecId`, Enum `NoYesId`, Container `InfologData`, Memo `FreeTxt`. A string without a fitting standard EDT gets a new EDT with a `StringSize`. Set `StringSize` only on an EDT without `Extends`.
- **Label and HelpText on the field only when they differ from the EDT's.**
- **Name from the label:** PascalCase, special characters removed, `V` prefix if it starts with a digit.
- **Field group:** add the field to the group the user names; create a missing group with that label and the PascalCase label as its name.
- **Relation:** if the field's EDT, or an EDT it extends, has a `ReferenceTable` (or old-style `Relations`), add an `AxTableRelationForeignKey` named after the related table (`<RelatedTable>_<Field>` if taken): `Cardinality` ZeroMore, `RelatedTableCardinality` ZeroOne (ExactlyOne for a mandatory field), `RelationshipType` Association, `OnDelete` Restricted, and an `AxTableRelationConstraintField` with `Field`, `RelatedField` and `SourceEDT`. Copy the EDT relation's fixed-value conditions as `AxTableRelationConstraintRelatedFixed`.
- **Display method** (when asked for one): `[SysClientCacheDataMethodAttribute(true)] public display <EDT> <name>()`.
- **Table extension:** fields go into the model's `<Table>.<Model>` extension. Prefix the names of new fields, field groups, indexes and relations there (`ABCVehicleBrandId`).

## Forms

- **Setup table → simple list** form (`SimpleList` pattern): same name as the table, `Caption` = table label, root data source `InsertIfEmpty` No, action pane, quick filter, grid of the `Overview` field group.
- **List and details** (`SimpleListDetails-Grid`, "tabular") when the record has more fields than fit in a grid row, or lines.
- **Read `references/forms.md`** for both layouts before writing the form XML.
- Then **check the form** with the `Invoke-XppFormPattern` helper (see *Helpers*): `-Form <form .xml>`; `-Apply` stamps every property the patterns enforce (Style, WidthMode, ArrangeMethod, PatternVersion...). The compiler doesn't check patterns.

## RunBase classes

For a periodic job, a dialog operation, a data update or a file import, write a RunBase class (not SysOperation, unless the user asks for it or the model's existing operations use it). Read `references/runbase.md` first: it has the defaults for dialog parameters, a query, a caller form and a file upload.

- `extends RunBaseBatch implements BatchRetryable`; `isRetryable()` returns true; `canRunInNewSession()` returns false.
- `canGoBatch()` returns **false**, unless the user asks for batch processing or the work is long-running (many records, scheduled, recurring); then true, and `run()` must work without a client.
- Name it after the action (`ABCVehicleBrandUpdate`). `description()` returns a literal string, which is also the menu item label.

## Extensions

| Element | Name |
|---|---|
| Table, form, enum, EDT, view, data entity, menu, menu item, security role/duty extension | `<Element>.<Model>`, e.g. `SalesTable.ContosoCustomizations` |
| Extension class of a class, table, view, data entity, map | `<Element>_<Model>_Extension`, e.g. `SalesTable_ContosoCustomizations_Extension` |
| Extension class of a form | `<Form>Form_<Model>_Extension` (`Form` keeps it apart from the table of the same name) |
| Form data source / data field / control | `<Form>Form_<DataSource>DS_<Model>_Extension`, `<Form>Form_<DataSource>DS_<Field>_<Model>_Extension`, `<Form>Form_<Control>_<Model>_Extension` |
| Event handler class | `<Element>_<Model>_EventHandler`, form: `<Form>Form_<Model>_EventHandler` |

Class names are limited to 80 characters; if longer, use the prefix instead of the model name. Extension classes are `final`. One event handler class per element (form, table, class): don't mix handlers for several elements in one class. For the code inside them (Chain of Command, event handlers, form extensions, lookups), use `d365-xpp-extensions`.

## Menu items and privileges

- **Menu item:** name = the object's name; display for a form, action for a class, output for a report. `Label` = form caption or class `description()`. `HelpText` "Set up <label>" for a setup form, "<label> operation" for a class.
- **Privileges:** `<MenuItem>View` (entry point `Grant` with `Read` Allow) and `<MenuItem>Maintain` (`Grant` with `Correct`, `Create`, `Delete`, `Read` and `Update` all Allow). Labels "<menu item label> view" / "<menu item label> maintain". An action menu item usually needs only the Maintain privilege. A data entity gets one privilege, `<Entity>Maintain`, granting `Correct`, `Create`, `Delete`, `Read` and `Update` under `DataEntityPermissions` (`IntegrationMode` All); no separate View privilege unless the user asks. Add privileges to a duty or role only when asked.

## Helpers

A helper is a Windows PowerShell 5.1 script that you write from its spec in `references/` and then reuse.

- **Location:** `%USERPROFILE%\.d365-xpp\helpers\<HelperName>.ps1`, unless the project instructions name another helper folder (for example a team folder in the repository); a helper found there is used as it is.
- **Revision:** a spec starts with `Spec revision: <n>`; the helper's first line is `# <HelperName> - spec revision <n>`. If the helper is missing or its revision differs from the spec, write it from the spec (tell the user the path) and run the spec's acceptance checks before relying on it. Only the latest revision matters; keep nothing older.
- **Bugs:** if you find and fix a bug in a helper while using it, tell the user that the spec needs the same fix.
- **Rules:** Windows PowerShell 5.1 syntax only, ASCII-only source, a short structured report you can act on (no raw logs), exit codes 0 = OK, 1 = problems found, 2 = setup failure. Logs, state and scratch output go under `%TEMP%`.
- From Bash, run a helper with `powershell.exe -NoProfile -File "<helper>" <arguments>`. If the execution policy blocks a local script, tell the user rather than changing the policy.

### `Invoke-XppFormPattern` (spec: `references/Invoke-XppFormPattern.md`)

Runs the platform's own pattern engine, the code behind the form designer's *Apply pattern*.

| Call | What it does |
|---|---|
| `-Pattern SimpleListDetails-Grid` | Prints the control tree the pattern requires: type, required/optional, "many", sub-patterns, enforced property values. |
| `-List` | Lists the active patterns. |
| `-Form <form .xml>` | Checks the design and every sub-pattern container: missing required controls, controls the pattern doesn't allow, property values that differ. Reads only. |
| `-Form <form .xml> -Apply` | Applies the patterns and saves the form, in the Visual Studio file format, with its compiler-cache entry. Saves nothing if the control structure doesn't match. `-Pattern <name>` sets the design pattern first. |

Exit codes: 0 = OK, 1 = the form doesn't match, 2 = setup failure. The form path may be under PackagesLocalDirectory or in the repository whose package is linked there. The analyzer matches controls by type and order, not by name: a control in the wrong place shows up as missing and as not allowed, and a missing control can be reported on its neighbour; compare with the `-Pattern` tree. After `-Apply`, add the form to the project as for any edited element (`d365-xpp-compile`).
