# Proposal

## Why

`add-xaml-foundation` loads and saves registered object graphs and depends on no other change, so it
can ship first (Owner, 2026-12-01). XAML documents for WPF, MAUI and Avalonia set dependency
properties, attached ones included, and saving such objects follows WPF `XamlWriter.Save`, which
writes the values that are set locally. This change connects the XAML pipeline to
`moonrockz/dependency-object` once both exist.

## What Changes

- `moonrockz/xaml/schema` imports `moonrockz/dependency-object` as `@dependency`. It is the only
  `moonrockz/xaml` package that does (Owner, 2026-12-01).
- A XAML type definition links to a dependency owner type with a function that reaches the
  dependency object inside a `XamlObject` of that type. `XamlType::dependency_owner` and
  `XamlType::dependency_object` read the link back; `XamlType::declared_dependency_owner` reads only
  a declared link, and `SchemaContext::xaml_type_for_owner` returns an owner type's canonical XAML
  type: the first type in registration order that declares a link to it (several may; a definition
  declares at most one). This change defines both lookups; the foundation knows no owner types. A
  type without its own link or converter
  takes each from its nearest base registration (converters stop before `x:Object`), run on the
  derived object through the foundation's base view; `build()` rejects a missing base view and a
  mapping whose property comes from another registry than its owner type.
- A XAML type can register a conversion from `XamlValue` to `AnyValue`
  (`XamlType::any_value_converter`). Every XAML language primitive and `x:Object` has one with a
  stated accepted value form and value key, using the shared primitive value keys of
  `moonrockz/dependency-object`. `x:Object` dispatches to the runtime type's converter, else the
  dependency link, else keeps the handle; explicit null converts to a distinct null key.
- A XAML instance member maps to a dependency property with conversions between `XamlValue` and the
  property's value type; its declaring type must be linked. A XAML attached member maps to an
  attached dependency property with a value type, a getter, an optional target type and the
  dependency owner type it declares for (the declaring type's link, else given explicitly, which a
  linkless declaring type must do), and
  loading reaches the dependency object through the receiving object, so static owners such as
  `TextOptions` need no link. `build()` rejects a linked target type from another registry than the
  property. A linked object whose link returns no dependency object is a load or save error.
- Loading sets the value through `set_value`. A failed conversion or a rejected value is a load error
  with the member, the input value, its source range and the reason. A read-only scalar has no
  setter; items are appended to the existing per-instance collection or dictionary that the getter
  returns, the effective value (`get_value`), as WPF does (Owner, 2026-12-01).
- Saving writes a writable dependency-property member when `read_local_value` is present, as WPF
  `XamlWriter.Save` does: the mapping registers no foundation default, so a local value equal to the
  default is written, and a registered should-serialize check can veto. Read-only scalars are not
  written; a read-only collection or dictionary is written when its effective value is nonempty and
  it holds a local value, and the local value is what is written: instance mappings use the
  foundation's `save_reader?` (its task 2.10) returning `read_local_value`, with object-reader
  support (its task 8.3); attached mappings save the merged attached-store entry. Attached
  dependency properties merge with the type's attached member store, once per property under its
  canonical member (the first one whose recorded owner is the property's owner type; without one
  the property is omitted as unmapped, Owner 2026-12-01); a direct
  member suppresses its attached aliases in the merged store, and the dependency-property value
  wins over the store's entry. An attached value on a receiver outside its member's target type is
  written (Owner, 2026-12-01): saving writes the attached value, and this change's loader rejects it
  at the target check.
- Round trip: for a graph whose saved form the object writer can reconstruct, with the same schema
  and member conversions that preserve each property's equality, each saved dependency-property
  assignment reloads to an equal `read_local_value` when constructors, setters and callbacks keep
  the serialized assignments; omitted properties come from construction and loading.

### Out of scope

- Everything in `add-xaml-foundation`: the node stream, schema context, text reader and writer,
  object writer, object reader, type converters, `parse`, `load` and `save`.
- The property system itself (`add-dependency-object`).
- Routed event members and XAML event wiring (`add-routed-events`) and property path values
  (`add-property-paths`). Both use this change's link to dependency owner types.
- Saving expressions, bindings, resource references, styles, templates and animated values; WPF
  `XamlWriter.Save` serialization of `Expression` values through `ExpressionConverter`. None of them
  exist yet.
- Code generation of dependency-property registrations from MoonBit declarations.
- WPF's `XamlDesignerSerializationManager`, the `ShouldSerializeX` overloads that take it or
  `XamlWriterMode`, and overriding `DependencyObject.ShouldSerializeProperty`; a registered
  should-serialize check stands in as a veto.
- The `[DefaultValue]` comparison and `ShouldSerialize<Name>(DependencyObject)` methods that WPF
  checks before the dependency-property test.

## Capabilities

### New Capabilities

- `xaml-dependency-properties`: linking XAML types to dependency owner types, converting XAML values
  to `AnyValue`, mapping XAML members to dependency properties when loading, and writing dependency
  objects when saving.

### Modified Capabilities

None. The `xaml-schema-context`, `xaml-object-construction` and `xaml-object-reader` capabilities of
the in-flight `add-xaml-foundation` change are extended through `xaml-dependency-properties`.

## Impact

- Published module `moonrockz/xaml` (`pkgs/xaml`):
  - `moonrockz/xaml/schema` imports `"moonrockz/dependency-object" @dependency` and gains
    `XamlTypeDefinition::dependency_owner`, `XamlType::dependency_owner`,
    `XamlType::dependency_object`, `XamlType::declared_dependency_owner`,
    `SchemaContext::xaml_type_for_owner`, `XamlType::any_value_converter`, the `XamlObject` and
    null value keys, ready-made primitive conversions, and dependency-property instance and attached
    members (an attached mapping declares its value type, getter and optional target type).
  - `moonrockz/xaml/reader`, `moonrockz/xaml/writer` and the root package have no API change; the
    object writer and object reader reach dependency properties only through schema members.
  - `pkgs/xaml/moon.mod` gains the dependency on `moonrockz/dependency-object` at the shared root
    version.
- Published module `moonrockz/dependency-object` is not changed.
- Change dependencies: depends on `add-xaml-foundation` (schema context with object keys and base views for
  separately keyed derived types, object writer with its get-object rules, object reader with its
  default and should-serialize order, attached member stores, type converters, the root `parse`,
  `load` and `save` of its task group 9, and the foundation's `save_reader?` (task 2.10) and
  object-reader support (task 8.3))
  and on `add-dependency-object` (registry and its isolation, owner types, `add_owner`,
  `DependencyProperty[T]`, `ValueKey[T]` with the shared keys, `AnyValue`, `get_value`,
  `RegistryId`, `DependencyObject::registry_id()`, `Eq` and `Hash` on `OwnerType` and `PropertyInfo`,
  `read_local_value` and `local_values`, which this re-plan added to `add-dependency-object` as WPF
  `GetLocalValueEnumerator`). `add-routed-events` and `add-property-paths` depend on this change for
  their XAML parts.
- No new third-party dependency. Both modules are unpublished (0.0.0).
