# Proposal

## Why

Binding source paths in WPF, MAUI and Avalonia, and storyboard target paths in WPF, motivate a
shared path model. Style setters use property identifiers. MoonBit has no property path type, so
none of the binding or animation work can be built on `moonrockz/dependency-object`. This change
adds WPF `PropertyPath` semantics now, so that later binding and animation work uses one tested path
model instead of each inventing its own.

## What Changes

- Add the package `moonrockz/dependency-object/path` with an immutable property path model and a
  parser for the WPF PropertyPath XAML syntax: dotted property names, type-qualified segments
  `(Owner.Member)` with an optional namespace prefix (a dependency property, attached or not, or a
  registered instance property of the owner, also after a dot, as in
  `Background.(SolidColorBrush.Color)`), and indexers with one or more arguments, typed arguments
  such as `[(sys:Int32)42]`, WPF's bracket-nesting and trailing white-space rules and the `^`
  escape. The parser takes a resolver for prefixes, owner types and argument types, and a
  `PropertyRegistry`, and reports diagnostics with UTF-16 ranges.
- A path records its registry and keeps resolved members and argument-type identities apart from
  their spellings. It compares by identity: a qualified segment by its member, whose declaring owner
  is the registering owner type (as WPF's `NormalizePath` does), and a typed argument by its
  argument-type identity and retained text. Printing gives text that parses back to an equal path,
  keeping parentheses around plain names only where bare text would parse differently.
- Add value-type and owner-type registration in the `PropertyRegistry` (the global default unless
  one is passed, through its extension tables): instance plain properties and one default indexer,
  each with a getter, an optional setter and an optional change source that returns an unsubscribe
  function, plus an optional embedded dependency object and an optional absent-value test. An
  owner-type registration reaches its receiver from the dependency object (through `host()` or the
  object itself), with base views for derived owner types that have their own receiver type. The
  indexer declares its value key, parameter count, accepted argument types and text conversion.
  MoonBit has no reflection, so this stands in for .NET property lookup.
- Add evaluation: get the value at the end of a path, an explicit absent result, or a failure that
  names the segment and the reason, without raising. Set the value of the last segment: resolution,
  writability, type and validation failures change nothing, and a failure from a change
  notification propagates after the value is committed. Parsing, evaluation, setting and
  observation do not cross registries.
- Add observation: subscribe to every segment up to the first failing or absent producer, commit
  before delivering the initial result, deliver inside the shared nesting guard, validate the cached
  receivers before each delivery so that, with stable reads, every delivered result equals a fresh
  `get`, re-read and
  re-target on change, notify only when the result differs from the last delivered result, list
  unwatched segments, and dispose every subscription, also when the initial callback raises.
  Evaluation and re-targeting are iterative.
- Add the XAML property path type converter to `moonrockz/xaml/schema`: a property path type whose
  registered `TypeConverter` parses attribute text with a given registry and a resolver over the
  XAML namespace declarations in scope (an undeclared prefix or unknown argument type is a load
  error), converts typed arguments with invariant rules and no conversion context, as WPF, and on
  save writes each qualified segment under its declaring owner's canonical XAML registration and each
  typed argument under its own XAML type, with the prefix from `lookup_prefix`; a path from another
  registry, or an argument whose text-to-value registration the save schema does not share, fails.

### Out of scope

- Data binding, binding modes, value converters of bindings, fallback values and `RelativeSource`.
  Paths are in scope; bindings that use them are not.
- WPF current-item syntax (`/`) and path parameters (`(0)`, typed
  `PropertyPath(String, Object[])` construction).
- Segments that start with `#` (Owner exclusion; WPF gives `#` no meaning, and Avalonia uses it for
  element names).
- Avalonia binding-source syntax: `$parent`, `$self`, `#name`, `!` negation, `^` stream binding,
  `?.` null-conditional access and type casts `(Type)` and `((Type)Property)`.
- Generic owner types and generic argument types in paths (`(` or `)` in a type name is an
  unsupported-syntax diagnostic, and saving a generic XAML type in a path fails).
- Static properties in type-qualified segments (WPF allows binding to a static property).
- Named indexers and indexer overloads (WPF `PropertyPathWorker` chooses by argument count and
  type; MAUI chooses among overloads of the default indexer). This release registers one default
  indexer with one parameter list per type (Owner, 2026-12-01).
- Weak references and weak event subscriptions (see design, "Deliberate differences").
- Markup extension bracket handling for paths inside markup extension arguments
  (`MarkupExtensionBracketCharacters`); `add-xaml-foundation` adds it to its markup extension parser.

## Capabilities

### New Capabilities

- `property-paths`: the property path model and syntax, value-type registration, evaluation and
  change observation in `moonrockz/dependency-object/path`.
- `xaml-property-path-values`: converting XAML attribute and text values to property paths and back
  in `moonrockz/xaml/schema`.

### Modified Capabilities

None.

## Impact

- Published module `moonrockz/dependency-object` (`pkgs/dependency-object`) gains the package
  `moonrockz/dependency-object/path`. It imports the root package `moonrockz/dependency-object`
  (alias `@dependency`) and nothing from `moonrockz/xaml` and no XML parser (Owner decision 2).
- Published module `moonrockz/xaml` (`pkgs/xaml`): `moonrockz/xaml/schema` imports
  `"moonrockz/dependency-object/path" @path` and gains the property path type definition and its
  type converter. No other `moonrockz/xaml` package imports the path package.
- Depends on `add-dependency-object` (`PropertyRegistry` with a global default, `RegistryId` and
  extension tables, `OwnerType` with `base_type` and `add_owner`, `DependencyProperty[T]`,
  `PropertyInfo` with `owner_type` and `equal_values`, `DependencyPropertyKey[T]` and `set_with_key`,
  `ValueKey[T]` with the shared keys and `AnyValue`, host values with `host()` and `release_host`,
  `DependencyObject::registry()`, `add_change_handler` with `HandlerToken` (its task 3.4),
  `guard_nesting`, commit-before-notify, and registry isolation) and, for the XAML part, on
  `add-xaml-foundation` (`TypeConverter` registration, the text-input lookup, `ObjectKey`
  registration, the `ServiceContext` on load and on save with `schema_context` and `lookup_prefix`,
  the object writer and object reader, and the root `load` and `save` of its task group 9) and on `add-xaml-dependency-integration` (`XamlType::dependency_owner` and its
  inheritance by derived types, `SchemaContext::xaml_type_for_owner` from an owner type to its
  canonical declaring XAML type,
  `XamlType::any_value_converter` and the `@dependency` import of `schema`). Independent of
  `add-routed-events`; no change depends on this one.
- Takes over the property path parts of the earlier `add-xaml-foundation` plan (its design D10, its
  `property-paths` spec, its "Property path values" requirement and its task group 5); the revised
  `add-xaml-foundation` no longer contains them.
- No existing public API changes; both modules are unpublished (0.0.0).
