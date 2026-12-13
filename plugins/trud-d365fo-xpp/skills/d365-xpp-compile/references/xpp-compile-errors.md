# X++ compile diagnostics: meanings and fixes

The monikers are taken from real xppc output: `build.xml` → `<Moniker>`, shown in brackets in the report. The messages are abbreviated. Generic compiler errors (syntax, undeclared names, wrong field or method names, missing parameters) aren't listed: their message says enough.

## Contents
- [Errors](#errors)
- [Warnings worth fixing in new code](#warnings-worth-fixing-in-new-code)
- [Warnings usually left alone](#warnings-usually-left-alone)
- [Metadata and form diagnostics](#metadata-and-form-diagnostics)
- [Not reported by xppc](#not-reported-by-xppc)

## Errors

| Moniker | Usual cause and fix |
|---|---|
| `ClassDoesNotExist`, `ClassDoesNotContainMethod` on a name that does exist | The element, or the extension class that adds the method (or the table extension that adds a field), is in a package this package doesn't reference (`Descriptor\<Model>.xml` → `ModuleReferences`). Check the real API in the element XML under `PackagesLocalDirectory\<package>\<model>\Ax<Type>\`. Don't add package references without asking the user. |

Chain of Command, event handler and extension-class errors (`ChainOfCommandNextCallMustBeUnconditioned` and the like): follow the `d365-xpp-extensions` skill, whose rules were compile-tested.

## Warnings worth fixing in new code

| Moniker | Fix |
|---|---|
| `CastFromExtensibleEnum`, `ExtensibleEnumInNumericalAssignment`, `ExtensibleEnumInComparisonAgainstNumericalValue` | Never treat an extensible enum as an int. Compare with the enum literal (`SalesStatus::Backorder`). Convert with `enum2Symbol`/`symbol2Enum` or `enum2Str`. |
| `TypeConversionLosesRange`, `TypeConversionLosesRangeAndPrecision`, `IntegerDivAndModLosePrecision` | Use the right type (int64, real, EDT) or convert explicitly (`real2int`, `any2Int64`). |
| `ImplicitConversionFromDateToUtcDateTime` | Use `DateTimeUtil::newDateTime(date, time)`. |
| `InternalUseOnlyTypeInaccessible`, `InternalUseOnlyMethodInaccessible` | You called an API that Microsoft marked internal. It compiles with a warning but isn't supported: find a public API. |

## Warnings usually left alone

Warnings in existing code that you didn't touch are baseline noise; a large customization package can have several hundred. Leave them unless the user asks. Examples: `TaskListItem` (TODO comments; informational), `IsRuntimeServicesMode`.

## Metadata and form diagnostics

These have paths like `AxTable/Name/Fields/F` and no line number. The fix is in element properties, not code.

| Moniker | Fix |
|---|---|
| `ErrorFormDesignPatternUnspecified`, `ErrorFormControlPatternUnspecified` | New forms and control groups need a pattern (VS: *Apply pattern*), or an explicit *Custom* pattern. |
| `DuplicateLabelDetected` | Two entities share a label. Warning only. |
| `RelationHasNoContraints`, `InvalidProperty` (relation type) | Complete the table relation: add constraints, and set `RelationshipType` (Association/Aggregation/Composition). |
| `ConfigurationKeyDoesNotExist` | The referenced configuration key is missing, or it's in an unreferenced package. |
| `FieldGroupWithNoFields`, `ClusteredIndexMaxSize`, `ViewWithIndexes`, `DataEntityRelationRelatedDataEntityCardinalityMustBeSpecified` | Fix the property named in the message. |

## Not reported by xppc

- **Ignored XML.** A property out of order, an unknown property or a wrong XML namespace is silently dropped. The build reports it as `[ignored]` before compiling.
- **Missing labels.** Nothing in the compile catches them; see `-CheckLabels`. Label files are `Id=Text` lines followed by an optional ` ;comment` line, UTF-8 with BOM, CRLF.
- **Pipeline-only .NET errors.** "Referenced assembly '...' failed to load" appears only in the Azure DevOps build, for an assembly no package declares as an `AxReference`; see SKILL.md, *Gotchas*.
- **Database sync problems**, such as index or field-length changes on existing data. These show up only when the table is synced.
- **Best-practice rules.** VS runs these only when the project enables them.
- **Runtime-only issues**, such as a menu item without a privilege, security not assigned to a duty or role, or a data entity mapping. Check these by review.
