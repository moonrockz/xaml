# Proposal

## Why

MoonBit has no library that reads, writes, loads or saves XAML. The owner's direction (2026-12-01) is
to be compliant with the XAML offerings of .NET (WPF and System.Xaml, .NET MAUI and Avalonia) and not
to invent semantics. The first release is XAML as a serialization format: `parse` text into a
registered object graph and `save` an object graph back to text, as System.Xaml
`XamlServices.Parse` and `XamlServices.Save` do (Owner, 2026-12-01). This change is that release and
the XAML pipeline that later work (dependency properties in XAML, events, property paths, styles,
templates, framework presets, code generation) builds on. The language features that shape its
public model are in it now, because adding them later would break that model. It depends on no
other change.

## What Changes

- Add a XAML node stream: immutable node values and the reader and writer contracts that produce and
  consume them, in the style of System.Xaml `XamlReader` and `XamlWriter`, with an optional source
  span for the current node (`source_span()` on readers, `set_source_span` on writers), balance,
  cardinality and duplicate-member rules, writer failures that name the node and its span or index,
  and `close()` completing open frames as System.Xaml's object writer does; the text writer's `close()`
  also commits a pending member value, which `XamlXmlWriter` drops (Owner, 2026-12-01). Type names
  carry type arguments.
  Namespace declarations precede start objects only, as in System.Xaml and Avalonia.
- Add a XAML schema context built from explicit registrations, because MoonBit has no reflection:
  types under one or more XAML namespace URIs with a preferred prefix and the URIs they subsume,
  CLR-style namespace names in scopes that stand for assemblies, members with setters and getters,
  aliased members, constructors and factory methods with ordered parameter types, static and attached
  members looked up through the base chain in separate instance and attachable name spaces, event
  member kinds with an adder hook that uses foundation types only, an `ObjectKey` per type with
  instance operations and base views for separately keyed derived types, generic types keyed by
  arity, collection and dictionary behavior with item and key types and enumerators, `x:Object` as
  the default base type, name-scope access, and the type flags of System.Xaml (whitespace, usable
  during initialization). The XAML language namespace has its 2006 URI, the 2009 URI as a full
  equivalent (a MAUI-compatibility extension), and the full `XamlLanguage` directive and primitive
  type sets with directive value types, collection flags and locations. Resolved type values have
  their own built-in type, `TypeValue`.
- Add type converters and value serializers in the style of System.ComponentModel `TypeConverter`
  and System.Xaml `ValueSerializer`: registered on members (attached members included) and types,
  both directions (`ConvertFrom`/`ConvertTo`, `ConvertFromString`/`ConvertToString`), with the service
  context (optional for `convert_from`, as WPF property paths pass none) and the invariant culture, and built-in converters for the language primitives, enumerations
  (with flags) and nullable values.
- Add save registrations: default values and should-serialize checks (`DefaultValueAttribute`,
  `ShouldSerialize` methods), constructor-argument members (`ConstructorArgumentAttribute`) and
  instance descriptors that name a constructor or factory method with its arguments
  (`InstanceDescriptor`), and an optional save reader per member that supplies the saved value in
  place of the getter (for `add-xaml-dependency-integration`).
- Add a XAML text reader in the style of `XamlXmlReader`: every XAML syntax form except `x:XData`,
  generic type names, white-space normalization and `xml:space`, a `max_depth` setting (512 by
  default, as System.Xaml), and diagnostics with source ranges for malformed XML, markup
  compatibility and syntax. As in System.Xaml, unknown types, members and directives, directive
  attributes in locations their directive does not allow (as `UnknownDirective` nodes), duplicate
  members and content without a target reach the node stream, and the object writer reports them
  (Owner, 2026-12-01).
- Add markup compatibility in the reader in the WPF/System.Xaml profile of `XmlCompatibilityReader`:
  `mc:Ignorable`, `mc:ProcessContent`, `mc:PreserveElements`, `mc:PreserveAttributes`,
  `mc:MustUnderstand`, `mc:AlternateContent` with `mc:Choice` and `mc:Fallback`, and namespace
  subsumption (`XmlnsCompatibleWithAttribute`), with a host-supplied list of understood namespaces:
  WPF-compatible reading, preserve hints validated, editing preservation out of scope.
- Add a XAML text writer in the style of `XamlXmlWriter` that defines prefixes as System.Xaml does,
  rejects a second prefix for one URI on one element as it does, writes each element's namespace
  declarations in ascending prefix order as it does, by ordinal comparison (Owner, 2026-12-01),
  writes unknown names back,
  accepts string and null payloads, escapes values, chooses attribute and curly syntax only where
  rereading preserves the stream, and writes `xml:space="preserve"` where text needs it.
- Add markup extensions: the syntax with nesting (128 levels by default, as System.Xaml), quoting
  and the `{}` escape, bracket pairs on members, positional arguments matched to constructors by
  argument count only, with duplicate counts rejected at `build()` (Owner, 2026-12-01; no MAUI
  content-property fallback), a service context shared with type converters, and the built-in
  `x:Null`, `x:Type`, `x:Static`, `x:Array` and `x:Reference`.
- Add name scopes: `x:Name` and the `Name` alias with validation, root scope selection, nearest
  enclosing scope, and `x:Reference` with forward-reference fix-ups in the reference's scope chain.
- Add an object writer in the style of `XamlObjectWriter`: construction with `x:Arguments` and
  `x:FactoryMethod`, collections and dictionaries with implicit keys, objects usable during
  initialization, begin and end initialization callbacks (`ISupportInitialize`), and a
  caller-supplied root instance in `LoadSettings`.
- Add an object reader in the style of `XamlObjectReader` that turns a registered object graph into a
  node stream: members in System.Xaml order, read-only collections and dictionaries as get objects,
  shared references and cycles written once with a generated `x:Name` and referenced with
  `x:Reference`, default values left out, immutable types written with `x:Arguments` or
  `x:FactoryMethod`, and values written as attribute text through value serializers and type
  converters. Shared references are scoped by name scope, and the identity table uses an optional
  object key hash.
- Add entry points in the root package in the style of `XamlServices`: `parse` (text to objects),
  `load` (any node reader to objects) and `save` (objects to text, or a `SaveError`), with
  `save(parse(text))` and `parse(save(graph))` round trips for graphs whose saved representation the
  object writer can reconstruct.
- **BREAKING** for the implemented, unpublished task group 1 code: `XamlTypeName`, the type registry
  key, `ObjectFactory`, `ValueConverter` (replaced by `TypeConverter`) and `MarkupContext` (replaced
  by `ServiceContext`) change (task group 2), and so do `XamlValue` (a UTF-16 `Char`, NaN equality,
  stack-safe traits), `ObjectKey` (an optional hash, base views, registration per type),
  `XamlMemberKind` (`Event` and `AttachedEvent`), `XamlMemberName` (`UnknownDirective`), `type_type`
  (renamed `type_value_type`), the node
  stream validator (cardinality and duplicate members) and `transfer` (spans through
  `set_source_span`, closing errors).

### Release milestone

Task groups 1 to 9 are a releasable serialization milestone (Owner, 2026-12-01). After the task moves
of the second review (2F1) it ships exactly:

- the node stream, the schema context, type converters and value serializers, and namespaces with
  CLR-style and `using:` names in scopes and the local scope;
- the text reader without markup compatibility: every syntax form except `x:XData`, white space and
  `xml:space`, markup extension syntax and the nesting limits;
- the text writer;
- the object writer with construction directives, collections, dictionaries and keys, the built-in
  markup extensions (`x:Null`, `x:Type`, `x:Static`, `x:Array`, `x:Reference`) with count-based
  positional arguments, `xml:space`, `xml:lang`, unaliased `x:Uid` and the inert compile-time
  directives, `x:Code` included, the bottom-up and usable-during-initialization orders, initialization
  callbacks on the construction paths of groups 6 and 7, and `LoadSettings` with `local_scope`,
  `max_depth`, `max_extension_depth` and `event_handlers`;
- name scopes on constructed roots with direct `x:Reference` fix-ups;
- the object reader, and `parse`, `load` and `save`.

The milestone saves registered custom markup extensions and converter-produced extensions as nodes,
but loads only the built-in extensions; loading custom extensions, multi-name fix-up tokens and
producer reruns come with group 11, and name-scope reuse on a supplied root with group 12 (3F2).

Groups 10 to 13 follow before the change is archived:

- Group 10: markup compatibility, WPF-compatible reading; preserve hints validated; editing
  preservation out of scope; the host-understood namespaces of `LoadSettings`. The milestone release
  does not support documents that use markup compatibility.
- Group 11: registered custom markup extensions with the full extension context (parents, root
  `xml:base`), and reruns of extensions and converters that return fix-up tokens.
- Group 12: the root instance in `LoadSettings` with its callback scenario and name-scope reuse, the
  `x:Class` check and root `xml:base`.
- Group 13: integration checks over every feature and the framework-source checks of the design.

### Out of scope

Each of these is a follow-up change:

- XAML members mapped to dependency properties, the link from XAML types to dependency owner types,
  conversion to `AnyValue`, and WPF `XamlWriter.Save` behavior for dependency objects
  (`add-xaml-dependency-integration`, which depends on this change and on `add-dependency-object`).
- The property system, element tree and property value inheritance (`add-dependency-object`).
- Routed and attached events and XAML event wiring with a handler table (`add-routed-events`).
- Property paths and the property path type converter (`add-property-paths`).
- Deferred template content and template name scopes.
- Framework presets: registrations for the WPF, MAUI and Avalonia namespace URIs and types, MAUI
  `OnPlatform`, `OnIdiom` and `targetPlatform`, Avalonia `x:True`, `x:False` and `ResolveByName`.
  This change uses those URIs only as examples.
- `x:Shared` semantics.
- `xml:lang` and `x:Uid` alias semantics beyond accepting the directives.
- BAML, compiled XAML and code generation. Compiling `x:Code` and `x:Subclass` is out of scope;
  loading accepts `x:Code` and ignores its value, as System.Xaml does (Owner, 2026-12-01).
- Reader and writer APIs of System.Xaml beyond the node stream contract: `Skip`, `ReadSubtree`,
  `closeWriter: false`, `IXamlIndexingReader` and `SkipDuplicatePropertyCheck`.
- Parameter arrays in constructor and factory selection.
- Type- and member-level `XamlDeferringLoader.Save`.
- MAUI's extra 2009 primitives (`x:DateTime`, the unsigned types, `x:SByte`), BCL type converters
  beyond the language primitives, and `IUriContext` root injection.
- Writing markup compatibility content: ignored content and unchosen alternate content are not part
  of the node stream, so `save` and the text writer never write them (as System.Xaml).
- Saving event handlers, `x:Class` and code-behind, which `XamlServices.Save` does not write either.
- Raw XML data islands (`x:XData`) and `IXmlSerializable` member serialization.
- CLR array-rank suffixes in type names (`T[]`, `T[,]`); reading one is a diagnostic (Owner,
  2026-12-01).
- Markup compatibility conformance to ECMA-376 fifth edition where WPF's `XmlCompatibilityReader`
  differs from it, and passthrough of application-defined extensions.
- WPF's `XamlSetTypeConverterAttribute` interception hook (Owner, 2026-12-01): it is deferred with
  WPF styling and triggers (`Setter`, `Trigger` and `Condition` carry it), and a framework preset
  change adds it.
- Service context features beyond the ones the design lists: ambient queries (`IAmbientProvider`),
  the destination type service, line information to extensions, external name scopes and assignment
  interception. The name resolver offers no enumeration of names and no completion events.
- Content wrappers on save (`ContentWrapperAttribute`).
- Styles, resources lookup, bindings and any UI framework or rendering.
- File and stream I/O. The library takes and returns `String` values.

### Framework comparison

WPF has two serializers: System.Xaml `XamlServices.Save` (`XamlObjectReader` into `XamlXmlWriter`),
which this change follows, and `System.Windows.Markup.XamlWriter.Save`, whose dependency-object
behavior `add-xaml-dependency-integration` follows. .NET MAUI and Avalonia have no XAML serializer:
they load XAML (MAUI `LoadFromXaml`, Avalonia `AvaloniaXamlLoader` and compiled XAML) and never write
it (Owner, 2026-12-01). Their loading behavior is compared in the design.

## Capabilities

### New Capabilities

- `xaml-node-stream`: XAML node values, node kinds, line information, and the reader and writer contracts.
- `xaml-schema-context`: registered XAML types, members, constructors, flags, directives, primitive types and save registrations.
- `xaml-type-converters`: registered type converters and value serializers, their lookup order, built-in converters and the conversion context.
- `xaml-namespaces`: XAML namespace mapping, the XAML language namespace URIs and CLR-style namespace names.
- `xaml-markup-compatibility`: markup compatibility in the text reader in the WPF `XmlCompatibilityReader` profile.
- `xaml-text-reader`: reading a XAML document into a node stream, with white-space rules and diagnostics.
- `xaml-text-writer`: writing a node stream as a XAML document.
- `xaml-markup-extensions`: markup extension syntax, positional arguments, the service context and the built-in extensions.
- `xaml-name-scopes`: name scopes, `x:Name` and its alias, and `x:Reference` with forward references.
- `xaml-object-construction`: constructing objects from a node stream with the object writer.
- `xaml-object-reader`: reading a registered object graph into a node stream with the object reader.
- `xaml-services`: the `parse`, `load` and `save` entry points and their round trips.

### Modified Capabilities

None.

## Impact

- Published module `moonrockz/xaml` (`pkgs/xaml`):
  - `moonrockz/xaml/nodes` (implemented in task group 1) changes: type arguments, cardinality
    rules, optional source spans and `transfer` closing, primitive `XamlValue` cases (a UTF-16
    `Char`), NaN equality, and `ObjectKey` hashes and base views.
  - `moonrockz/xaml/schema` (implemented in task group 1) changes: type identity across URIs keyed
    by generic arity, scopes, namespace subsumption, the service context, type converters and value
    serializers in place of `ValueConverter`, constructors and factory methods with parameter types,
    base-chain static and attached lookup, getters, enumerators, default values, should-serialize
    checks, instance descriptors, aliases with clear, flags, one identity per built-in extension
    name, member names for every kind, and the full language namespace. It imports no other
    `moonrockz` module (design D1).
  - New `moonrockz/xaml/reader` (text reader and object reader) and `moonrockz/xaml/writer` (text
    writer, object writer and `LoadSettings`). The root package `moonrockz/xaml` keeps `version()`
    and gains `parse`, `load` and `save` with `SaveSettings` (design D18).
- No dependency on `moonrockz/dependency-object`: this change depends on no other change and can be
  released first (Owner, 2026-12-01). `add-xaml-dependency-integration` adds that dependency later.
- Change dependencies: `add-xaml-dependency-integration` depends on this change and on
  `add-dependency-object`. `add-routed-events` and `add-property-paths` depend on this change for
  their XAML parts (object writer, object reader, `LoadSettings`, `ServiceContext`, type converters)
  and on `add-xaml-dependency-integration` for the link to dependency owner types.
- Third-party dependency `Milky2018/xml@0.6.1`, pinned, used by `moonrockz/xaml/reader` and, if task
  5.1 chooses its checked `Writer`, by `moonrockz/xaml/writer` (design D5).
- No published API changes: `moonrockz/xaml` is unpublished (0.0.0) until the first release, which
  this change makes possible.
