## Purpose

Defines how `moonrockz/xaml/schema` converts XAML text to property paths of
`moonrockz/dependency-object/path` and back, resolving prefixes, owner types and indexer argument
types with the XAML namespace declarations in scope, as WPF's `PropertyPathConverter` does.

## ADDED Requirements

### Requirement: Property path type

`property_path_type(namespace, name, registry?)` SHALL provide a XAML type definition that a host
registers under a namespace and name of its choice, with the property path type converter as its
type converter and a registered `ObjectKey[PropertyPath]` that reads the path back and compares by
path equality. The converter SHALL parse with the given registry, the default unless one is passed.

#### Scenario: Member typed as a property path
- **WHEN** a schema registers the property path type as `PropertyPath` in `urn:ui` and the member `Target` of `Probe` with that value type, and `<Probe xmlns="urn:ui" Target="Child.Width"/>` is loaded
- **THEN** the `Target` setter receives a value that the property path key reads back as the path with the segments `Child` and `Width`

#### Scenario: Property element text
- **WHEN** `<Probe xmlns="urn:ui"><Probe.Target>Items[0]</Probe.Target></Probe>` is loaded
- **THEN** the `Target` setter receives the path with the property `Items` and an indexer with the argument `0`

#### Scenario: Values compared by path equality
- **WHEN** two `Probe` objects are loaded with `Target="(local:Grid.Row)"` and `Target="(Grid.Row)"`, where `local` and the default namespace both map to `urn:ui`
- **THEN** the two values read back through `ObjectKey[PropertyPath]` are equal

#### Scenario: Identically named owners in two registries
- **WHEN** two registries each register an owner type `Grid` with an attached property `Row`, the property path type is created with the first registry, the XAML type `Grid` in `urn:ui` links to the second registry's `Grid`, and `Target="(Grid.Row)"` is loaded
- **THEN** loading fails with an error that names the `Target` member, the owner `Grid` and the registry mismatch

### Requirement: Namespace resolution in paths

The converter SHALL resolve a written prefix with the declarations in scope at the element that holds
the value (`resolve_prefix`), an unprefixed owner with the default namespace in scope, and the owner
name to a XAML type through `resolve_type`. An unknown-prefix error SHALL be reported only when a
prefix is written. The type's `dependency_owner` SHALL be the owner type, and the member SHALL
resolve along its base chain.

#### Scenario: Prefixed attached property path
- **WHEN** `<Probe xmlns="urn:ui" xmlns:local="urn:ui" Target="(local:Grid.Row)"/>` is loaded and `Grid` in `urn:ui` is linked to the owner type `Grid`, which registers the attached property `Row`
- **THEN** the `Target` setter receives a path with one type-qualified segment for `Row` of `Grid`

#### Scenario: Unprefixed owner uses the default namespace
- **WHEN** `<Probe xmlns="urn:ui" Target="Background.(SolidColorBrush.Color)"/>` is loaded and `SolidColorBrush` in `urn:ui` is linked to an owner type with the dependency property `Color`
- **THEN** the path's second segment is the type-qualified segment for `Color` of `SolidColorBrush`

#### Scenario: Static owner
- **WHEN** the XAML type `TextOptions` declares the owner type `TextOptions` without an object function, and `<Probe xmlns="urn:ui" Target="(TextOptions.TextFormattingMode)"/>` is loaded and saved
- **THEN** the path has one type-qualified segment for that attached property, and the saved text is the same

#### Scenario: Unprefixed owner without a default namespace
- **WHEN** `<u:Probe xmlns:u="urn:ui" Target="(Grid.Row)"/>` is loaded and no default namespace is in scope
- **THEN** loading fails with an error that names the `Target` member and the unresolved type `Grid`, and does not report an unknown prefix

#### Scenario: Qualified plain property
- **WHEN** `<Probe xmlns="urn:ui" Target="(Shape.Label)"/>` is loaded and `Shape` in `urn:ui` is linked to an owner type that registers the plain property `Label` and has no dependency property `Label`
- **THEN** the path has one type-qualified segment for the plain property `Label` of `Shape`

#### Scenario: Declaration on an ancestor
- **WHEN** `xmlns:local="urn:ui"` is declared on the root element and `Target="(local:Grid.Row)"` is on a child object element
- **THEN** the prefix resolves and the path is converted

#### Scenario: Declaration shadowed on an object element
- **WHEN** the root element declares `xmlns:p="urn:ui"`, a child `<Probe>` object element declares `xmlns:p="urn:gauges"` and has `Target="(p:Gauge.Level)"`, and a later sibling `<Probe>` has `Target="(p:Grid.Row)"`
- **THEN** the first path's owner is `Gauge` in `urn:gauges` and the second path's owner is `Grid` in `urn:ui`

### Requirement: Typed indexer arguments in XAML

The converter SHALL resolve a typed argument's type prefix with the value's namespace scope and
invoke the argument converter (parse function or type converter) with absent context on the trimmed
text, as WPF, then `any_value_converter`. All path converters in a schema context SHALL share
argument-type identities, which follow the resolved XAML type. An undeclared prefix or unknown type
SHALL be a load error; a missing or failed conversion, an argument-conversion load error.

#### Scenario: XAML language integer argument
- **WHEN** `<Probe xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Target="Items[(x:Int32)42]"/>` is loaded
- **THEN** the indexer has one argument typed with the XAML type `x:Int32` and the integer value 42

#### Scenario: Argument converter context
- **WHEN** `<Probe xmlns="urn:ui" xmlns:u="urn:ui" Target="Items[(u:Key)a]"/>` is loaded and the type `Key` in `urn:ui` has a type converter that records its `ServiceContext`
- **THEN** the converter's `convert_from` receives the text `a` and an absent context, on wasm, wasm-gc, js and native

#### Scenario: Two property path types in one schema
- **WHEN** a schema registers the property path type as `PropertyPath` in `urn:ui` and again as `Path` in `urn:other`, and `Items[(u:Key)a]` is loaded once through each, with `u` bound to `urn:ui`
- **THEN** the two typed arguments have equal argument-type identities, and the two paths are equal

#### Scenario: Argument conversion failure
- **WHEN** `<Probe xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Target="Items[(x:Int32)forty]"/>` is loaded
- **THEN** loading fails with an error that names the `Target` member, the value `"Items[(x:Int32)forty]"` and its source range, and includes the argument conversion diagnostic for `forty` with its UTF-16 range in the value

#### Scenario: Undeclared argument prefix
- **WHEN** `<Probe xmlns="urn:ui" Target="Items[(sys:Int32)1]"/>` is loaded and no prefix `sys` is in scope
- **THEN** loading fails with an error that names the `Target` member and the unknown prefix `sys`

#### Scenario: Unknown argument type
- **WHEN** `<Probe xmlns="urn:ui" Target="Items[(Kind)x]"/>` is loaded and `urn:ui` has no type `Kind`
- **THEN** loading fails with an error that names the `Target` member and the unknown argument type `Kind`

#### Scenario: Literal parenthesized argument
- **WHEN** `<Probe xmlns="urn:ui" Target="Items[(key)]"/>` is loaded
- **THEN** the indexer has one untyped argument with the text `(key)`

### Requirement: Property path conversion errors

When the text is not a valid property path, loading SHALL fail with an error that names the member,
or the initialized type when there is no member, the value and its source range in the XML, and that
includes the path diagnostic's message and its half-open UTF-16 range within the decoded string the
converter received. Loading SHALL not panic.

#### Scenario: Malformed property path
- **WHEN** `<Probe xmlns="urn:ui" Target="Items[0"/>` is loaded
- **THEN** loading fails with an error that names the `Target` member, the value `"Items[0"` and its source range, and the unclosed indexer diagnostic with the range from offset 5 to 7 of the value

#### Scenario: Malformed root property path
- **WHEN** `<PropertyPath xmlns="urn:ui">Items[0</PropertyPath>` is loaded as a root object initialized from its text
- **THEN** loading fails with an error that names the initialized type `PropertyPath`, the value `"Items[0"` and the source range of the text, and the unclosed indexer diagnostic with the range [5, 7)

#### Scenario: Range in the decoded value
- **WHEN** `<Probe xmlns="urn:ui" Target="&#x1F600;Items[0"/>` is loaded
- **THEN** the error's outer range covers the attribute value in the XML source, and the unclosed indexer diagnostic has the range [7, 9) in the decoded string, on wasm, wasm-gc, js and native

#### Scenario: Unknown prefix
- **WHEN** `<Probe xmlns="urn:ui" Target="(ui:Grid.Row)"/>` is loaded and no prefix `ui` is in scope
- **THEN** loading fails with an error that names the `Target` member and the unknown prefix `ui`

#### Scenario: XAML type without an owner type
- **WHEN** `Target="(Probe.Row)"` is loaded and the XAML type `Probe` is not linked to a dependency owner type
- **THEN** loading fails with an error that names the `Target` member and the unresolved owner `Probe`

#### Scenario: Unsupported syntax
- **WHEN** `Target="Items/Name"` is loaded
- **THEN** loading fails with an error that names the `Target` member and the unsupported `/`

### Requirement: Property paths on save

The converter SHALL print a path with re-escaping, so the text reloads to an equal path (Owner
round-trip rule), writing each qualified segment under its member's declaring owner and the XAML
type that `SchemaContext::xaml_type_for_owner(owner)` of the save schema returns. A typed argument
SHALL save under its own XAML type with its retained text, an empty one as one escaped space.
Prefixes SHALL come from `lookup_prefix`, which declares a namespace not yet declared.

#### Scenario: Saved attached property path
- **WHEN** a `Probe` whose `Target` holds the path with one type-qualified segment for `Row` of `Grid` is saved, and `Grid` in `urn:ui` is the root namespace
- **THEN** the saved element has `Target="(Grid.Row)"`, and parsing it gives an equal path

#### Scenario: Remapped prefix
- **WHEN** the path was loaded from `Target="(local:Grid.Row)"` with `local` bound to `urn:ui`, and the saved document declares `urn:ui` as the default namespace
- **THEN** the saved segment is `(Grid.Row)`, and parsing it gives an equal path

#### Scenario: Prefix collision
- **WHEN** the path was loaded from `Target="(p:Gauge.Level)"` with `p` bound to `urn:gauges`, and the saved document binds `p` to another namespace and `g` to `urn:gauges`
- **THEN** the saved segment is `(g:Gauge.Level)`

#### Scenario: Namespace used only in path text
- **WHEN** the owner `Gauge` in `urn:gauges` appears only inside the path text and no element of the saved graph uses `urn:gauges`
- **THEN** the saved document declares `urn:gauges` with the prefix that `lookup_prefix` gave, and the saved segment uses that prefix

#### Scenario: Derived XAML type that inherits the link
- **WHEN** the path was loaded from `Target="(Button.Background)"`, `Background` is registered by the owner type `ButtonBase`, and the XAML type `Button` inherits its owner link from the XAML type `ButtonBase`
- **THEN** the saved segment is `(ButtonBase.Background)`, and parsing it gives an equal path

#### Scenario: Owner declared by two XAML types
- **WHEN** the XAML types `Grid` and then `GridAlias` in `urn:ui` both declare links to the owner type `Grid`, and a path loaded from `Target="(GridAlias.Row)"` is saved
- **THEN** the saved segment is `(Grid.Row)`, the type that `xaml_type_for_owner(Grid)` returns, and parsing it gives an equal path

#### Scenario: Name added to another owner
- **WHEN** the path was loaded from `Target="(Control.FontSize)"`, where `FontSize` of `TextElement` was added to the owner type `Control`, and both owner types have XAML types in `urn:ui`
- **THEN** the saved segment is `(TextElement.FontSize)`, as WPF writes `dp.OwnerType`, and parsing it gives an equal path

#### Scenario: Typed argument
- **WHEN** a path loaded from `Target="Items[(x:Int32)42]"` is saved and the saved document declares the XAML language namespace with the prefix `x`
- **THEN** the saved value is `Items[(x:Int32)42]`, parsing it gives an equal path, and the reloaded indexer argument has the value 42

#### Scenario: Empty typed string
- **WHEN** a path loaded from `Target="Items[(x:String)^ ]"` is saved and reloaded
- **THEN** the saved value is `Items[(x:String)^ ]`, and the reloaded indexer argument is typed with `x:String` and the empty string

#### Scenario: Typed argument through another path type
- **WHEN** the schema registers the property path type as `PropertyPath` in `urn:ui` and as `Path` in `urn:other`, and a path loaded from `Items[(u:Key)a]` through `PropertyPath` is saved as the value of a member typed `Path`
- **THEN** saving succeeds with `Items[(u:Key)a]`, where `u` is the prefix `lookup_prefix` gives `urn:ui`, and reloading gives an equal path

### Requirement: Paths that cannot be saved

Saving SHALL fail with an error naming both registry ids when the path's registry differs from the
converter's. It SHALL fail with an error that names the member and the owner or argument for an owner
type for which `xaml_type_for_owner` returns none, a generic owner or argument XAML type, or a typed
argument unless the save schema resolves the same text-to-value registration (by registration
identity, not type name).

#### Scenario: Owner without a XAML type
- **WHEN** the path names an owner type that no XAML type declares a link to, so `xaml_type_for_owner` returns none
- **THEN** saving fails with an error that names the `Target` member and the owner type

#### Scenario: Argument type without a XAML type
- **WHEN** the path has a typed argument whose type was resolved by a standalone resolver and names no XAML type in the schema context
- **THEN** saving fails with an error that names the `Target` member and the argument

#### Scenario: Argument-type name collision
- **WHEN** the path has a typed argument `Int32` from a standalone resolver's own scope, and the save schema has the XAML type `x:Int32`
- **THEN** saving fails with an error that names the `Target` member and the argument, instead of writing `(x:Int32)`

#### Scenario: Generic owner type
- **WHEN** the path's qualified segment has an owner type whose canonical XAML type is generic
- **THEN** saving fails with an error that names the `Target` member and the generic owner type

#### Scenario: Path from another registry
- **WHEN** a path parsed with a test `PropertyRegistry` is saved through a property path type created with the default registry
- **THEN** saving fails with an error that names the `Target` member and both registry ids

#### Scenario: Same type name in another schema
- **WHEN** a path loaded from `Target="Items[(u:Key)a]"` with one schema context is saved with a second schema context that also registers `Key` in `urn:ui`, with its own type converter
- **THEN** saving fails with an error that names the `Target` member and the argument, instead of writing `(u:Key)a`
