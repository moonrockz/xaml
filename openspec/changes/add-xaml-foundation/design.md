# Design

## Context

Task group 1 is implemented: `moonrockz/xaml/nodes` and `moonrockz/xaml/schema` (see their
`pkg.generated.mbti`). System.Xaml separates the XAML language from object construction with a node
stream: readers produce nodes, writers consume them, and `XamlServices` composes the two: `Parse` is
`XamlXmlReader` into `XamlObjectWriter`, and `Save` is `XamlObjectReader` into `XamlXmlWriter`. WPF's
property system lives in WindowsBase, apart from XAML parsing; here it is the module
`moonrockz/dependency-object` of the change `add-dependency-object`, and the XAML side of it is the
change `add-xaml-dependency-integration`. [MS-XAML-2017] defines the language and its object mapping.

Owner decision (2026-12-01): XAML as a serialization format is the first landable capability. This
change loads and saves registered object graphs, depends on no other change, and is the first release;
its tasks put the serialization milestone first. The owner also put first-class type converters
(System.ComponentModel `TypeConverter` both ways) and full markup compatibility (ECMA-376 Part 3 as
WPF `XmlCompatibilityReader` implements it) in this change.

System.Xaml behavior cited below was read from dotnet/wpf `main` on 2026-12-01, under
`src/Microsoft.DotNet.Wpf/src/`: `System.Xaml/System/Xaml/XamlObjectReader.cs`, `XamlServices.cs`,
`XamlXmlWriter.cs`, `Schema/XamlMember.cs`, `XamlType.cs`, `Schema/BuiltInValueConverter.cs`,
`Schema/XamlMemberInvoker.cs`, `InfosetObjects/XamlObjectWriter.cs`, `Runtime/ClrObjectRuntime.cs`,
`Shared/System/Windows/Markup/XmlCompatibilityReader.cs`, `Shared/.../TypeConverterHelper.cs` and
`System.Xaml/Resources/Strings.resx`.

The second review of 2026-12-01 (item IDs `2F…`) settled seven conflicts against source and cites
each file where it states a framework's behavior: System.Xaml `TypeReflector.cs`,
`XamlParserContext.cs`, `MePullParser.cs`, `MeScanner.cs`, `XamlScanner.cs`, `XamlText.cs`,
`StaticExtension.cs` and `ObjectWriterContext.cs`; .NET `EnumConverter.cs` and `Enum.cs`; WPF
`WpfXamlLoader.cs` and `WpfXamlType.cs`; MAUI `TypeConversionExtensions.cs` and `XamlParser.cs`;
Avalonia and XamlX `TypeSystemHelpers.cs`, `ConstructableObjectTransformer.cs` and
`WhitespaceNormalization.cs`.

The owner's decisions of 2026-12-01 on the former differences 18 to 22 cite, under the same root,
`XamlScanner.cs`, `Context/XamlContext.cs`, `XamlPullParser.cs`, `MeScanner.cs`, `XamlXmlWriter.cs`,
`XamlLanguage.cs`, `XamlServices.cs`, `XamlObjectReader.cs`, `InfosetObjects/XamlObjectWriter.cs`,
`Runtime/ClrObjectRuntime.cs` and `Resources/Strings.resx` by line, as read that day.

The owner's direction (2026-12-01) is compliance with WPF/System.Xaml, .NET MAUI and Avalonia, with
System.Xaml as the reference semantics unless MAUI and Avalonia agree against it. Every remaining
difference must be forced by MoonBit and is listed under "Deliberate differences".

MoonBit constraints that shape the design:

- No runtime reflection, no `Object` base type, no `Any` type and no dynamic type tests across
  arbitrary types. No method overloading, no struct inheritance, no closure equality.
- Four backends (wasm, wasm-gc, js, native) with no shared I/O primitives in the core library. Stack
  overflow is unrecoverable on wasm.

Prior art on mooncakes.io: `KKKIIO/selene_xaml` (an MS-XAML-2017 object-mapping profile for the
Selene framework) and the XML parsers compared in D5.

## Goals / Non-Goals

**Goals:**

- A node stream that round trips: for balanced reader streams the writer accepts, text reader then
  text writer preserves the node stream and member order, except for an added `xml:space` directive,
  added namespace declarations and the order of declarations on one element (3F1, 3F-OD4). Positional
  expansion is a save transformation, not a round trip (D23). An `AttachedEvent` member whose written
  spelling rereads as the `Event` member paired with it (one registration, one adder) changes kind;
  writing fails when the spelling would bind another member or adder or set a member twice (D11,
  `add-routed-events`).
- The XAML language features that shape the public model (namespaces, generics, markup
  compatibility, white space, markup extensions, service context, name scopes, construction,
  dictionary keys, `x:Static`, `x:Array`, `x:Reference`, initialization order) are in this change, so
  that follow-up changes add features without breaking it.
- Diagnostics with source positions for malformed XML and for XAML errors; no panics.
- Object construction with no reflection: everything that XAML can name is registered.
- Saving with no reflection: everything that `XamlObjectReader` reflects on (getters, enumerators,
  defaults, `ShouldSerialize`, constructor arguments, instance descriptors, attached property stores)
  is registered, so `parse(save(graph))` gives an equal graph for every graph whose saved
  representation the object writer can reconstruct (services spec).
- A releasable serialization milestone (task groups 1 to 9) before the rest of the language.

**Non-Goals:**

- See "Out of scope" in proposal.md. In addition: byte-for-byte text preservation (white space
  inside tags and attribute quote style) is not a goal of the text writer.

## Language compliance

Each row compares the language feature with the reference implementations and states this change's
behavior and the label of the decision. Task 13.2 checked the cells that the research had left open, in the
sources of dotnet/maui 7aaf8f5a (the runtime loader), AvaloniaUI/Avalonia 91cc8647 and its XamlX f28a1415. "None" means that the
framework has nothing for the feature.

| Feature | WPF / System.Xaml | .NET MAUI | Avalonia | This change | Label |
| --- | --- | --- | --- | --- | --- |
| Language namespace URIs | 2006 URI only (`XamlLanguage.XamlNamespaces`); the 2009 URI is unknown | 2009 URI with a subset of directives (`TypeArguments`, `DataType`, `FactoryMethod`, `Arguments`, `ClassModifier`, `Shared`) besides the 2006 names | 2006 URI | Both URIs, full equivalence, 2006 preferred; a MAUI-compatibility extension (D11) | Owner (2026-12-01, F27) |
| XAML namespace to types | `XmlnsDefinitionAttribute`, `XmlnsPrefixAttribute`, `XmlNsInfo` preference order | `XmlnsDefinitionAttribute`, `XmlnsPrefixAttribute` | `XmlnsDefinitionAttribute` (Avalonia.Metadata) | Registrations under several URIs, System.Xaml preference order, shortest preferred prefix (D11) | Owner (brief) |
| CLR namespaces | `clr-namespace:N;assembly=A` | `clr-namespace:N;assembly=A`, `using:N` | `clr-namespace:N;assembly=A`, `using:N` | Registered scopes stand for assemblies; the qualifier selects a scope (D11) | Owner (brief); scopes Call |
| `xmlns` on property elements | Rejected by `XamlXmlReader` and `XamlObjectWriter` (`XamlXmlWriter` partly writes it) | Accepted | Rejected | Rejected (D8) | Owner (2026-12-01, F1) |
| Generics | `x:TypeArguments` (XAML 2009; WPF compiled XAML only on the root) | `x:TypeArguments` | `x:TypeArguments` | `x:TypeArguments` on any element, `Name(Arg)` syntax, types keyed by arity (D11) | Owner (brief) |
| Array-rank type names | `T[]`, `T[,]` in `GenericTypeNameParser` | No syntax, but the name goes to `Type.GetType`, which reads `T[]` (`TypeArgumentsParser.cs:94-138`, `XamlParser.cs:456-466`) | No syntax: `T[]` is looked up as a type name and not found (`SreTypeSystem.cs:135-139`, `TypeReferenceResolver.cs:119`); with `clr-namespace:` the runtime loader asks `Type.GetType` (`SreTypeSystem.cs:79-87`) | Out of scope; an error at the type name (D11) | Owner (2026-12-01, F23) |
| Nesting depth | `XamlPullParser.MaxXamlNestingDepth` 512, a switch disables it | No limit, recursive (`XamlParser.cs:59-218`) | No limit, recursive (`XDocumentXamlParser.cs:190-281`) | `max_depth` load setting, default 512 (D17) | Owner (2026-12-01, F33) |
| Markup compatibility | `XmlCompatibilityReader`, which differs from ECMA-376 in places; `PreserveElements`/`PreserveAttributes` validated only | `mc:Ignorable` | `mc:Ignorable` | The WPF profile; ECMA-376 conformance and passthrough out of scope (D17) | Owner (2026-12-01) |
| Namespace subsumption | `XmlnsCompatibleWithAttribute`, chains, cycle error | None: a namespace is compared with the `XmlnsDefinitionAttribute`s (`XmlTypeXamlExtensions.cs:58-63`) | `CompatibleXmlReader` takes a map without chains (`CompatibleXmlReader.cs:70-79`), and Avalonia gives it only the design namespace, mapped to itself (`AvaloniaXamlIlCompiler.cs:175-178`) | Registered subsumption, chains, build errors (D17) | Owner (2026-12-01) |
| Type converters | `TypeConverter`: member, then type, base type, enum, built-in, `Nullable<T>` → `T`; invariant culture | `TypeConverter`/`IExtendedTypeConverter`: property or attached getter, then type, then built-ins; invariant | `TypeConverter` on property, intrinsics, enums, primitives, static `Parse`, then type | System.Xaml order; registered parse function as a converter (D19) | Owner (2026-12-01) |
| Enumeration text | `EnumConverter` splits on `,` and parses each item with `Enum.Parse(type, item, true)`: names ignore case, numbers allowed inside a list (`EnumConverter.cs:90-98`) | `Enum.Parse` on the whole string, case-sensitive by default; a number only when the text starts with a digit or sign, else every item must be a name (`TypeConversionExtensions.cs:182-183`, `Enum.cs:935-938`) | The whole text as a number, else (flags only) a list of names (`TypeSystemHelpers.cs:61-103`) | Case-sensitive names; one number or a list of names, no numbers inside a list (MAUI and Avalonia agree); name lists on any enumeration (WPF and MAUI); `Enum.Format` on save (D19) | Owner (2026-12-01); list rule Call (tie-break, 2F45) |
| Converter interception | `XamlSetTypeConverterAttribute` hook in `XamlObjectWriter`, carried by WPF `Setter`, `Trigger` and `Condition` (dotnet/wpf `Setter.cs:15`, `Trigger.cs:15`, `Condition.cs:15`) | None | None | Deferred with styles and triggers (proposal) | Owner (2026-12-01, F53) |
| Value serializers | `ValueSerializer` on save only, before `TypeConverter` | None | None | System.Xaml (D19) | Owner (2026-12-01) |
| Object serializer | `XamlServices.Save`: `XamlObjectReader` into `XamlXmlWriter` | None | None | System.Xaml (D20 to D24) | Owner (2026-12-01) |
| Shared references | Generated `__ReferenceID0`, `x:Reference` | None | None | System.Xaml (D24) | Owner (2026-12-01) |
| Defaults on save | `DefaultValueAttribute`, then `ShouldSerialize` | None | None | System.Xaml (D21) | Owner (2026-12-01) |
| Immutable types on save | Default constructor, `InstanceDescriptor`, `ConstructorArgumentAttribute`; `x:FactoryMethod` from a method descriptor | None | None | System.Xaml (D23) | Owner (2026-12-01) |
| White space | System.Xaml rules, `xml:space`, `WhitespaceSignificantCollectionAttribute`, `TrimSurroundingWhitespaceAttribute` | Each text is trimmed and keeps its inner white space, and white space between elements is dropped; no `xml:space` (`XamlParser.cs:139-147, 201-208`) | `WhitespaceSignificantCollectionAttribute`, `TrimSurroundingWhitespaceAttribute` (Avalonia.Metadata), `xml:space` (`XDocumentXamlParser.cs:333-357`) | System.Xaml rules and flags (D17) | Owner (brief) |
| East Asian line breaks | `XamlText.CollapseWhitespace` drops the space only for a two-character run that starts with `\n` (`XamlText.cs:225-245`) | Trims only (`XamlParser.cs:139-146`) | Every run becomes one space (`WhitespaceNormalization.cs:34-80`) | No East Asian rule (D17) | Call (tie-break, 2F23) |
| Carriage returns in text | `XamlText.Paste` strips decoded `\r` | Kept | Kept (`WhitespaceNormalization.cs:95-110`) | Kept (D17) | Call (tie-break, 2F25) |
| Markup extension syntax | Nesting, quoting, `\` escape, `{}` escape, `MarkupExtensionBracketCharactersAttribute` on members; nesting limit 128 (`MePullParser.MaxMarkupExtensionDepth`) | Nesting, quoting, `{}` escape | Nesting, quoting, `{}` escape | System.Xaml syntax with bracket pairs registered on members and a 128-level default limit (D13) | Owner (brief); bracket pairs and limit Call |
| Positional arguments | Constructor by argument count; a second constructor of one count is `MarkupExtensionWithDuplicateArity`; `TypeExtension` fixed to its `Type` signature (`XamlType.cs:1680-1723`) | `ContentPropertyAttribute` for one argument | Exact argument types among equal counts, else the first of that count (`ConstructableObjectTransformer.cs:15-47`) | Constructor by count only; duplicate counts fail `build()`; no content-property fallback (D13) | Owner (2026-12-01, F43, 2F-OD1) |
| Service context | `IProvideValueTarget`, `IRootObjectProvider`, `IXamlTypeResolver`, `IXamlNamespaceResolver`, `IXamlNameResolver`, `IAmbientProvider` | `IProvideValueTarget`, `IRootObjectProvider`, `IXamlTypeResolver`, `IReferenceProvider`, `IProvideParentValues` | `IProvideValueTarget`, `IRootObjectProvider`, `IXamlTypeResolver`, parent stack provider | One context record for extensions and converters; parents instead of ambient lookup (D14) | Owner (brief); parents Call |
| Converter context | `TypeConverter` with `ITypeDescriptorContext` (same services) | `IExtendedTypeConverter` with service provider | `TypeConverter` with context | Same context as markup extensions (D14) | Owner (brief) |
| Name scopes | `INameScope`, `NameScopePropertyAttribute`; duplicate name is an error | `INameScope`; duplicate is an error | `INameScope`; duplicate is an error | Registered scope operations or a name-scope property, nearest enclosing scope, duplicate is an error (D15) | Owner (brief) |
| `Name` alias | `RuntimeNamePropertyAttribute`; both set is an error | `x:Name` only | `Name` and `x:Name` both register | Registered `x:Name` alias; both set is an error (D15) | Owner (brief) |
| `x:Reference` | `System.Windows.Markup.Reference` (also named `ReferenceExtension`), fix-up tokens | `x:Reference` | None: the intrinsics are `x:Null`, `x:True`, `x:False`, `x:Type` and `x:Static` (`XamlIntrinsicsTransformer.cs:22-57`), so the name is an unknown type. `ResolveByNameExtension` waits for a name (`ResolveByNameExtension.cs:20-41`) | Forward-reference fix-ups in the reference's scope chain (D15) | Owner (decision 8) |
| `x:Static`, `x:Array` | `StaticExtension`, `ArrayExtension` | `x:Static`, `x:Array` | `x:Static`; no `x:Array`, which names the abstract `System.Array` (`TypeReferenceResolver.cs:65-67`) | Registered static members; `x:Array` as a list (D13) | Owner (decision 8) |
| Root instance | `XamlObjectWriterSettings.RootObjectInstance`; `Logic_ValidateXClass` against the instance, else the root type | `LoadFromXaml(this)` | `AvaloniaXamlLoader.Load(this)` | Optional root object; `x:Class` checked against it, else against the root type (D16) | Owner (brief) |
| Construction | `x:Arguments`, `x:FactoryMethod` (XAML 2009); resolved arguments go to the CLR binder (`XamlTypeInvoker`, `ClrObjectRuntime`) | `x:Arguments`, `x:FactoryMethod`, the first compatible factory method (`CreateValuesVisitor`) | `x:Arguments` as an element (`XArgumentsTransformer.cs:15-27`); no `x:FactoryMethod`: nothing reads the directive, so it is an error when the document is compiled (`XamlEmitContext.cs:180-185`) | The CLR binder rules this release supports on resolved arguments; a tie is an error (D16) | Owner (brief); rules Call (2F13) |
| Primitive types | `XamlLanguage` primitives incl. `x:Decimal`, `x:TimeSpan`, `x:Uri` | `x:Boolean` to `x:TimeSpan`, plus `x:DateTime` | XamlX primitives | `XamlLanguage` set (D12) | Owner (brief) |
| `x:Uri` text | `TypeUriConverter`: `new Uri(text, UriKind.RelativeOrAbsolute)` | `Uri.TryCreate(text, RelativeOrAbsolute)`, null when it fails (`CreateValuesVisitor.cs:381-420`) | `Uri.TryCreate` with the same kind, but text that starts with `/` is relative on every system, and empty text and text that fails are errors (`AvaloniaXamlIlLanguageParseIntrinsics.cs:316-326`) | The same acceptance, specified by a test corpus run against .NET; original text kept (D12) | Owner (2026-12-01, 2F-OD3) |
| Directive elements in a disallowed location | Accepted: `XamlScanner` reads a directive element without checking `AllowedLocation` (`XamlScanner.cs:293-301`) | Read as an object element: a child without `.` that is not `x:Arguments` or a template goes to `ReadNode` (`maui_XamlParser.cs:76-137`) | Read as an object element through `ParseNewInstance` (`xamlx_parser.cs:248-281`) | Read diagnostic (D8) | Owner (2026-12-01, 3F-OD3) |
| Directive attributes in a disallowed location | Emitted as `new XamlDirective(ns, name)`, a directive with no schema entry (`XamlContext.cs:185-199`), which `XamlObjectWriter` rejects as unknown (`XamlObjectWriter.cs:594-596`) | Names that it does not know are dropped; `x:Arguments` is read as an attribute, but its text gives no arguments (`XamlParser.cs:250, 265-316`, `CreateValuesVisitor.cs:286-306`) | Read as a directive (`XDocumentXamlParser.cs:219-226`); one that nothing reads is an error when the document is compiled (`XamlEmitContext.cs:180-185`) | Emitted as an `UnknownDirective` node with its namespace and name; loading reports it (D8, D17) | Call (3F5) |
| Namespace declaration order | `XamlXmlWriter` sorts each element's prefixes ascending (`XamlXmlWriter.cs:533, 761-776`); `XamlObjectReader` also gives its root declarations ascending (it sorts them descending and reads them from a stack, `XamlObjectReader.cs:79-101, 2544-2573`); both compare with `TypeConverterHelper.InvariantEnglishUS`, which is `CultureInfo.InvariantCulture` (`TypeConverterHelper.cs:32`) | None | None | Both ascending, by ordinal comparison (D11, D20, difference 22) | Owner (2026-12-01, 3F-OD4, 3F6; ordinal comparison decided in the fourth review) |
| `x:Key` element | XAML 2009 | None: read as an object element (`XamlParser.cs:131-137`), whose type is unknown (`XamlParser.cs:524`); the attribute takes only text (`ApplyPropertiesVisitor.cs:146-151`) | None: read as an object element (`XDocumentXamlParser.cs:266-271`), whose type is unknown (`TypeReferenceResolver.cs:119`); the attribute also takes markup extensions | Accepted (reader spec) | Owner (brief; confirmed 2026-12-02, delegated to a reviewer) |
| Implicit keys | `DictionaryKeyPropertyAttribute` (`Style.TargetType`) | Only `Style`, with the full name of its target type (`ResourceDictionary.cs:602-615`, `ApplyPropertiesVisitor.cs:826-838`) | None: the key is `x:Key` or there is none (`ConvertPropertyValuesToAssignmentsTransformer.cs:28-33, 169-226`) | `x:Key` alias member (D16) | Owner (brief) |
| Initialization order | Bottom-up; `UsableDuringInitializationAttribute` top-down | All objects are created first, then bottom-up: an object has its members before its parent gets it (`CreateValuesVisitor.cs:29`, `ApplyPropertiesVisitor.cs:43`, `XamlNode.cs:152-177`), but resource dictionaries are filled first; no `ISupportInitialize` | Bottom-up; `UsableDuringInitializationAttribute` top-down (`TopDownInitializationTransformer.cs:20-91`, `ObjectInitializationNodeEmitter.cs:19-61`) | System.Xaml order with the flag (D16) | Owner (brief) |
| Compile-time directives | `x:Class`, `x:ClassModifier`, `x:FieldModifier` used by the build; `x:Code` declared for attributes (`XamlLanguage.cs:132-133, 441-444`), read as an element too (`XamlScanner.cs:293-301`), ignored at load (`ClrObjectRuntime.cs:288-295`) | `x:DataType`, `x:Class` used by the compiler | `x:DataType`, `x:CompileBindings` used by the compiler | Accepted and inert at load, except that `x:Class` is checked (D16); `x:Code` read as an attribute or an element and its value ignored, as System.Xaml (D8) | Owner (brief); `x:Code` Owner (2026-12-01, 3F-OD1) |
| Unknown types and members | `XamlXmlReader` emits them as nodes (`XamlScanner.cs:386-387, 785-791`, `XamlContext.cs:123-138, 203-214`); `XamlObjectWriter` rejects them (`XamlObjectWriter.cs:338-342, 594-597`) | Errors of the load: a type when it is created (`CreateValuesVisitor.cs:51-61`, `XamlParser.cs:523-524`), a member when it is set (`ApplyPropertiesVisitor.cs:478`) | Errors after parsing, when the document is compiled (`TypeReferenceResolver.cs:119`, `PropertyReferenceResolver.cs:79-80`) | Nodes from the reader, load errors from the object writer (D17) | Owner (2026-12-01) |
| Prefixes on one element | `XamlXmlWriter` rejects a second prefix for one URI in one element's scope (`XamlXmlWriter.cs:739-754`) | None | None | System.Xaml (D11) | Owner (2026-12-01) |
| Saved line breaks | `XamlServices.Save` sets only `Indent` and `OmitXmlDeclaration` (`XamlServices.cs:131`), so `NewLineChars` is the platform's line break | None | None | LF on every target (D18) | Owner (2026-12-01) |
| Closing a writer with open frames | `XamlObjectWriter.Dispose` ends every open frame (`XamlObjectWriter.cs:953-972`); `XamlXmlWriter.Dispose` only closes or flushes its `XmlWriter` and never writes a deferred attribute value (`XamlXmlWriter.cs:113-136, 1600-1606`) | None | None | Open members and objects are completed in order; the text writer also commits a pending member value (D8, difference 20) | Owner (2026-12-01, 2F-OD2, 3F-OD2) |

## Decisions

Decisions D6, D7, D9 and D10 of the earlier plan moved to other changes (see "Related changes"). The
remaining numbers are kept so that references from code and Beads stay valid.

### D1. No dependency on another change or `moonrockz` module (Owner)

Decided by the owner on 2026-12-01: this change depends on no other change, so it can ship as the
first release. `moonrockz/xaml` holds `nodes`, `schema`, `reader`, `writer` and the root package, and
imports no other `moonrockz` module. The dependency-property member mapping, the link from XAML types
to dependency owner types and the conversion to `AnyValue` moved to `add-xaml-dependency-integration`,
which adds the `"moonrockz/dependency-object" @dependency` import to `schema` only (the owner's earlier
decision 2: only `schema` imports `moonrockz/dependency-object`). Schema registrations stay open for it:
it adds options to type and member definitions, not new node or writer behavior.

### D2. `XamlValue` is the XAML pipeline's value type; dependency properties are typed (Owner)

Decided by the owner on 2026-12-01 (decision 3). Node values and schema callbacks use one `XamlValue`
enum; `Object` carries a registered object handle (D8). Typed dependency-property values and their
conversions to and from `XamlValue` belong to `add-xaml-dependency-integration`.

### D3. The schema context is an immutable value built by a builder (Call)

Registrations go into a `SchemaContextBuilder`; `build()` returns an immutable `SchemaContext` and
reports every duplicate or conflicting registration at once. .NET attributes become registration
options: `ContentPropertyAttribute`, `RuntimeNamePropertyAttribute`, `DictionaryKeyPropertyAttribute`,
`UidPropertyAttribute`, `XmlLangPropertyAttribute`, `NameScopePropertyAttribute`,
`WhitespaceSignificantCollectionAttribute`, `TrimSurroundingWhitespaceAttribute`,
`UsableDuringInitializationAttribute`, `MarkupExtensionBracketCharactersAttribute`,
`TypeConverterAttribute`, `ValueSerializerAttribute`, `DefaultValueAttribute`,
`ConstructorArgumentAttribute`, `DependsOnAttribute`, `DesignerSerializationVisibilityAttribute` and
`XmlnsCompatibleWithAttribute`. `ShouldSerialize` methods, `IEnumerable`, `IDictionary`,
`InstanceDescriptor` and `IAttachedPropertyStore` become registered functions. The XAML language
namespace (D11) and its directives and types are built in.
Lookups by XAML namespace URI and local name, and by type identity, return the same `XamlType` (D11).
Member kinds (2F4, Call): `XamlMemberKind` is `Property | Attached | Directive | Event |
AttachedEvent`. `is_attached` is true for `Attached` and `AttachedEvent`; `is_event` is true for both
event kinds. An event member has an adder in place of a setter. This change ships first and depends
on no other change, so the hook uses foundation types only: `moonrockz/xaml/schema` defines
`EventAdder = (XamlType, @nodes.XamlObject, ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)],
@nodes.SourceSpan?, @nodes.XamlObject?) -> Unit raise` (target type, target, the member's top-level
value nodes each with its own span, the span of its start member, and the erased
`LoadSettings.event_handlers` handle, passed unchanged),
`XamlTypeDefinition::add_event_member(name, adder~, attached? = false)`,
`XamlTypeDefinition::add_paired_event_member(name, adder~)`, which registers both kinds of one name
with one adder in one call and records them as a pair (Call; the text writer's event-kind
normalization in D11 applies only within a pair), `XamlMember::paired_event()` and
`XamlMember::event_adder()`. Event values (Owner, 2026-12-01): the object writer passes an event
member's value node unchanged to the member's `EventAdder` and states nothing about handler-name
syntax. It does not convert, trim, construct or evaluate an event member's content; at the end member
it passes the member's top-level nodes in order, each with the span the reader gave it, a `Value`
node as it is and a nested object as its `StartObject` or `GetObject` node, whose subtree it skips,
and no node for an empty member, in one adder call however many nodes the member holds. Event
members are exempt from the object writer's value cardinality check, so the adder diagnoses extra
values (Call). An
inherited adder receives the original runtime XAML type and handle as a pair, never a base-key
handle; adaptation to a base key happens inside key-specific operations, so event adders need no base
view (3X2).
Handler-name rules (one name, the MS-XAML-2017 §7.4.14 grammar, no markup extension) are owned by
`add-routed-events`, whose adders apply them. `add-routed-events` wraps its `HandlerTable` in an `ObjectKey`
handle placed in `event_handlers`, unwraps it in the adders it builds, and supplies
`add_routed_event_member` on top of `add_paired_event_member`; `schema` here does not import `@events`.
Call: the erased handle replaces a typed `handler_table` field, which would make the foundation
depend on `add-routed-events`. `XamlMember::member_name` matches every kind
explicitly and gives `Directive` only for directives, so event kinds encode as `Member` and
`Attached`; the missing-setter error applies to property assignments only, and event kinds go to
their adders in node-stream order.

Member lookup (2F21, 2F8): the context-free attachable lookup of `Owner.Name` finds an attached
property on `Owner` or its bases, nearest first, then an attached event; it never returns an
instance `Event`. The text reader applies the contextual rule of System.Xaml
`XamlContext.GetDottedProperty` (`XamlContext.cs:75-141, 368-381`; D17): when the element's type is
assignable to `Owner`, the instance member of `Owner` (property, then event) comes first, so
`<Button Click="A" Button.Click="B"/>` sets one member twice. Instance, static and instance-event
members of one type share one name space; attached properties and attached events share a separate
attachable name space, as System.Xaml `TypeReflector` keeps `_nonAttachableMemberCache` and
`_attachableMemberCache` (`TypeReflector.cs:31-32`) and WPF `TextElement` declares both `FontSize`
and `GetFontSize`. A duplicate within either space fails `build()`. `Owner.Name` needs exactly one
`.` (2F15).

Type registrations (2F3, 2F10, 2F11, 2F14): a type with instance operations registers its
`ObjectKey` (`XamlTypeDefinition::object_key`), so `build()` can check base views (D8). A type may
register access to its instance name scope (lookup and register operations) and name a name-scope
property, an instance or attached member, which counts at the root only, as System.Xaml `TypeReflector.LookupNameScopeProperty`
and `ObjectWriterContext.LookupNameScopeDictionary` do (D15). `usable_during_initialization` takes
inherit, true or false; true on a markup extension is a build conflict
(`UsableDuringInitializationOnME`). A collection registers an add operation, an optional `item_type`
(default `x:Object`) and an optional item enumerator; a dictionary registers an add operation,
optional `key_type` and `item_type` (default `x:Object`) and an optional entry enumerator; closed
generic types substitute their arguments into both (System.Xaml `XamlType.ItemType`, `KeyType`). A
type other than `x:Object` that omits `base_type` has the base `x:Object` (`XamlType.LookupBaseType`).
A default that is already assignable, or `Null`, passes through; a text default is converted at
`build()` with a schema-only service context. A `DependsOn` name that is not a member is ignored, as
`XamlMember.LookupDependsOn` does; a dependency cycle is no error (D20). Attached members may register
serialization visibility. Registrations may carry a full CLR-style name for `x:Class`; two types with
one `(scope, clr_namespace, name, arity)` fail `build()`.

Content property and alias registrations support inherit, set and clear (F18): an omitted
registration inherits, and clearing leaves the member available by name, as System.Xaml lets a
derived type clear an inherited designation.

### D4. Readers are pull readers with line information (Call)

`XamlReader` is a trait with `read() -> Bool`, `node() -> XamlNode?` and `diagnostics()`, the
System.Xaml shape. A pull reader lets the object writer and text writer stream without building a
tree and keeps the reader free of recursion over input nesting. Source ranges stay out of node values
(D8). Spans (2F16): `XamlReader` has `source_span() -> SourceSpan?` (1-based line and column, 0-based
UTF-16 start and end) with the default `None`, as System.Xaml `IXamlLineInfo` gives a point when it
has one; the object reader gives none (D20). `XamlWriter` has `set_source_span(SourceSpan?)` with a
no-op default, the counterpart of `IXamlLineInfoConsumer`; one generic `transfer[R : XamlReader, W :
XamlWriter]` cannot reach a separate consumer trait, so the methods sit on the two traits. `transfer`
sets the span before each node; an absent span clears the previous location (F22). `XamlWriteError`
carries the active span, and a deferred conversion error uses the span saved with its value. A
diagnostic includes the span when one exists and otherwise the node index. `node()` and
`source_span()` are `None` before the first `read()` and after `read()` returns false (2F19). `load`
passes through available spans.

### D5. XML tokenization uses `Milky2018/xml@0.6.1` (Owner)

Decided by the owner on 2026-12-01: `reader` depends on `Milky2018/xml@0.6.1`, pinned. The source is
`moonbit-community/xml-mbt`. The XAML text reader consumes the events of its `Reader` and keeps its
own XAML namespace scope stack, because `NamespaceReader::read_event` replaces the span of a prefix
error with the span of the whole tag (2F26). No XML tokenizer of our own is written.

Reasons:

- It meets what XAML needs from XML. It has XML 1.0 and Namespaces 1.0 with namespace-resolved names
  and declarations, and entity decoding with bounded expansion. Every event and attribute has a source
  span with line, column and a UTF-16 offset, and every parse failure is an `XmlError::At` with a span.
  These map directly to the reader's diagnostics.
- It is the most thoroughly tested parser on mooncakes.io. It is generated from the W3C XML
  Conformance Test Suite 20130923: 1,821 tests pass on wasm, wasm-gc, js and native, with one
  documented known failure. Its tests also include property tests and mutation fuzzing.
- It is the ecosystem's supported choice. `moonbitlang/ooxml` in `moonbitlang/office.mbt` uses it,
  and the repository is actively maintained against current MoonBit releases.

Alternatives considered: a tokenizer of our own (repeats work the conformance suite validates),
`moonbitstack/moonxml` (a tree and editing library, far larger than a reader needs),
`moonbit-community/XMLParser` (no namespace-aware reader, no source spans) and `marianoguerra/xml`
(a minimal pull parser for feeds).

Consequences:

- The parser buffers the whole document, which fits the `String` argument of `parse`.
- `Reader` does not check Namespaces in XML 1.0; only `NamespaceReader` does, in functions private to
  its package. The adapter in `moonrockz/xaml/reader` therefore checks QNames, reserved bindings, empty
  prefix bindings and duplicate expanded attribute names itself and reports each at its `name_span`.
- Version 0.6.1 was run before task group 3: it reads 100 000 nested elements on wasm, wasm-gc, js
  and native, and gives UTF-16 offsets and columns counted in characters.
- It stops at the first XML well-formedness error. The XAML reader reports that error as one
  diagnostic. The document is read incrementally, so nodes before the first XML or XAML error may
  already have been yielded (2F26).
- It does not validate against a DTD and does not resolve external entities. The XAML reader reports
  a DOCTYPE as a diagnostic.
- `xml:space`, white-space normalization and markup compatibility are XAML-level concerns handled in
  `reader` (D17), not in the parser.
- The text writer does not use the parser's `Writer`, and `moonrockz/xaml/writer` does not import
  `Milky2018/xml` (task 5.1, 2F49). An event of that `Writer` is a whole
  start tag, but a declaration can be needed after the name of the element is chosen. Its errors carry no
  node index, which the XAML writer has to report. It also escapes quotation marks in text. What the XAML
  writer needs instead is small: one escaping function, and a check of characters and surrogates at the
  node that holds them. The text writer spec requires character references for `\t`, `\n` and `\r` in
  attributes and `\r` in text without fixing their spelling. The writer uses `&#x9;`, `&#xA;` and `&#xD;`.
- The 100 000-level nesting test (task 3.7) runs through the parser. A failure is reported upstream
  and recorded here before task group 3 closes.
- Upgrades change the pin deliberately and rerun the reader tests on all four targets.

### D8. Object handles, balance rules and built-in directives (Call)

- `XamlObject` is a type name and an opaque payload. The payload is a closure that stores the object
  in the slot of the `ObjectKey[T]` that wrapped it, so only the code that holds the key reads the
  object back as a `T`. The technique is type-safe on all four backends and needs no `Any` type or
  downcast. Each handle records the id of its key, so a different key never runs the payload. Two
  handles are equal when they have the same type and key and their objects are equal: the same object
  by default, or equal by the key's `equal` function. Type values (`TypeValue`, below) compare by
  type name, including type arguments. A handle carries its runtime XAML type and key; a key with a value
  equality classifies its handles as values, emitted inline and never as `x:Reference` (F17).
- Owner, 2026-12-01 (F5): `ObjectKey` takes an optional `hash : (T) -> Int` consistent with its
  equality. The object reader's identity table indexes by (key, hash) and falls back to a linear
  search per key when no hash exists (D24).
- Base views (F10): `ObjectKey::unwrap` returns `None` for another key, so inherited setters,
  getters and callbacks registered with a base key cannot run on a derived object wrapped with its
  own key. A derived type with its own key that inherits an operation registered with a base key
  (setter, getter, add operation, enumerator, store or callback) registers a base view, an adapter
  from its handle to each such base key's representation, or shares the base key. Inherited event
  adders take the unadapted (type, handle) pair (D3) and need no view, so a derived type whose only
  inherited operations are event adders builds without one. Because a type with instance operations
  registers its `ObjectKey` (D3, 2F3), base views compose along the base chain and `build()` can find
  a missing one: it fails naming the derived type, the base type and the inherited member or callback
  whose key cannot be reached. Identity is preserved, `x:Reference` included. Assignability then
  follows the base chain, not names alone. Nodes name a member by its declaring type, and `resolve_member` gives
  that type's operations. The object writer therefore uses the resolved member for identity, value type
  and converter, and calls the getter or setter of the member with that identity on the runtime type of
  the object, which the schema has already put behind the base view.
- `XamlValue` equality treats NaN as equal to NaN, `Single` included, as .NET `Double.Equals` and
  `Single.Equals` do (F52); the derived `Eq` is replaced. Equality, comparison, hashing, formatting,
  parsing and debug output of the recursive `XamlTypeName` and `XamlValue` use explicit work stacks
  (2F18): the derived traits on them (`nodes/node.mbt:7`, `nodes/value.mbt:6`) and
  `@debug.to_string` in `nodes/stream.mbt` recurse. Formatting with a prefix lookup gives
  `prefix:Name(Arg1, Arg2)` (no `prefix:` for `""`) and fails for a namespace without a prefix;
  parsing with a prefix resolver rejects malformed syntax, unknown prefixes and array-rank suffixes.
- Node payloads (2F19): `NamespaceDeclaration` carries `prefix` (`""` for the default) and
  `namespace_uri`; `StartObject` a `XamlTypeName`; `StartMember` a `XamlMemberName`.
- Node stream members name their owner: `Member(owner, name)` names the declaring type,
  `Attached(owner, name)` the owner type, and `Directive(namespace, name)` the namespace.
  `UnknownDirective(namespace, name)` (Call, 3F5) stands for System.Xaml's `new XamlDirective(ns,
  name)`, a directive with no schema entry (`XamlContext.cs:185-199`): it names a directive that the
  reader found in a location its directive does not allow and never resolves to the registered
  directive of that name. Nodes carry names, not schema entries, so `nodes` does not depend on
  `schema`. Source positions stay out of
  nodes (D4), so node streams compare equal across a round trip.
- `NodeStreamValidator` applies the balance rules for every writer: exactly one root start object, a
  member only inside an object, a nested object or value only inside a member, closing nodes that
  match the innermost frame. It rejects a get object at the root, a node after the root object, a
  member set twice on one object and an empty stream (F19). Owner, 2026-12-01 (F1): a namespace
  declaration run must be followed by a start object, at the start of the stream or inside an open
  member; a run directly inside an object frame, before a start member, is an unbalanced-stream error,
  as `XamlXmlReader`, `XamlObjectWriter` (`NoPropertyInCurrentFrame_NS`) and Avalonia reject `xmlns`
  on property elements. MAUI accepts it; that is a recorded difference. The writer never needs
  property-element syntax to carry a declaration. The implemented validator already behaves so.
- Cardinality (F19, 2F17, MS-XAML-2017 §5.3.1 and §6.3.1): every property or attached member,
  collection-typed ones included, and every non-collection directive except `x:_UnknownContent` (D26) holds at most one value, start
  object or get object; only collection directives hold several items. A member is assigned at most
  once per object (System.Xaml `XamlDuplicateMemberException`). The validator in schema-free `nodes`
  cannot resolve members, so schema-backed writers check cardinality and duplicates on the resolved
  member, and `NodeListWriter` checks duplicate member names only. Event members (`Event`,
  `AttachedEvent`) are exempt from the value cardinality check: the object writer passes all their
  top-level nodes to one adder call (D3), whose owner diagnoses extra values; the duplicate-member
  check still applies to them. System.Xaml reports a second text at its node (`_nextNodeMustBeEndMember`)
  and a second object when it is assigned, after its constructor and setters have run
  (`XamlObjectWriter.cs:2029-2045`). Here both are reported at their first node (difference 28).
- Failures (F21): a failing writer reports the offending node, its span when one exists, else its
  zero-based index, and returns no result; assignments and callbacks already run may remain
  observable.
- Closing (Owner, 2026-12-01, 2F-OD2, 3F-OD2): `close()` on a writer with open frames completes the
  open members and objects in order. The object writer's `close()` follows System.Xaml:
  `XamlObjectWriter.Dispose` writes `EndMember` and `EndObject` for every open frame
  (`XamlObjectWriter.cs:953-972`). The text writer's `close()` also commits a buffered member value,
  which `XamlXmlWriter` drops: its `WriteValue` keeps an attribute candidate in `deferredValue`
  (`XamlXmlWriter.cs:1600-1606`), which only a later end member or start object writes (`:1648-1679`),
  and `Dispose` only closes or flushes its `XmlWriter` (`:113-136`) (deliberate difference 20).
- `transfer` writes all nodes, with their spans, and closes the writer once after a clean end of
  input, propagating close errors (F22). A reader that ends with open frames is reported by
  `transfer` as an unbalanced stream before closing, so truncated text input stays diagnosed even
  though `close()` completes frames. As soon as the reader reports an error diagnostic, `transfer`
  raises `ReaderFailed` with the reader's error diagnostics, writes no further node and does not close
  the writer, so no partial result is produced.
- Type definitions inherit members, the content property, the type converter, collection and
  dictionary behavior, markup extension behavior, aliases, flags, value serializers, enumerators,
  instance descriptors and attached member stores from their base types, as .NET attributes are
  inherited (2F65); a type that inherits conflicting defaults for one member fails `build()`.
  Constructors and factory methods are not inherited. Static and attached member lookup searches the
  named type and then its base chain, as System.Xaml `StaticExtension` and `TypeReflector` do, and an
  inherited attached member keeps its declaring identity (F13; the builder keeps attached members
  only for the type itself today). A member that a derived type declares again replaces the base
  member, except that an event never replaces a base property: `XamlType.LookupMember` looks for a
  property in the whole hierarchy before it looks for an event, "by design, for backcompat"
  (`XamlType.cs:1095-1129`). Member name spaces are in D3 (2F8).
- Static members (2F12) register as a field or a property. `x:Static` searches fields from the named
  type through its bases, then properties in the same order, as
  `StaticExtension.GetFieldOrPropertyValue` does (`StaticExtension.cs:95-135`), so a base field wins
  over a derived property.
- Directives (2F7, `XamlLanguage.cs:127-186, 442`): each exposes its value type, collection flag and
  allowed locations as `XamlLanguage` declares them, except `x:Code` (attribute and element, below),
  `x:DataType` (`x:String`, attribute) and `x:CompileBindings` (`x:Boolean`, attribute),
  which `XamlLanguage` lacks. `x:AsyncRecords` and `x:ConnectionId` have the value type `x:Int32`; in `XamlLanguage`
  they are strings with an Int32 converter (`XamlLanguage.cs:122-137`). Collection directives (`x:Arguments`, `x:_Items`,
  `x:_PositionalParameters`, `x:ClassAttributes` with `x:Object` items, `x:Members` with `x:Member`
  items) may hold several items. Custom directives may be registered outside the XAML and XML
  namespaces; a collision is `DuplicateDirective`.
- Directive locations (Owner, 2026-12-01, 3F-OD3; Call, 3F5). Elements: System.Xaml's `XamlScanner`
  reads a directive element as a property element without checking `AllowedLocation`
  (`XamlScanner.cs:293-301`), so `<Button><x:Name>ok</x:Name></Button>` sets the name there. MAUI
  treats a child element without `.` that is not `x:Arguments` or a template as an object element
  (`maui_XamlParser.cs:76-137`), and XamlX sends it to `ParseNewInstance` (`xamlx_parser.cs:248-281`).
  Neither has a location check; both look for a type `Name` in the XAML namespace, and we infer that
  both then fail on type lookup (not run). By the tie-break the reader reports a directive element in
  a location its directive does not allow, decided in task 3.2. Attributes (Call, 3F5, as System.Xaml):
  System.Xaml replaces a directive attribute whose `AllowedLocation` lacks `Attribute` with `new
  XamlDirective(ns, name)`, a directive with no schema entry (`XamlContext.cs:185-199`), and
  `XamlObjectWriter.WriteStartMember` rejects it because `property.IsUnknown` holds ("Cannot set
  unknown member", `XamlObjectWriter.cs:594-596`). The reader emits such an attribute as an
  `UnknownDirective(namespace, name)` member with no read diagnostic, and the object writer reports
  it at its start member as an unknown member. A `Directive` node would resolve to the registered
  directive, so the separate node kind carries the distinction. The text writer writes an
  `UnknownDirective` as a prefixed attribute, which rereads as the same node, and reports an error
  when its value cannot be written as attribute text.
- `x:Code`, `xml:base`, `x:Member` and `x:Property` (2F6): Owner, 2026-12-01 (3F-OD1): `x:Code` is
  read as an attribute or an element, as in System.Xaml, where `XamlLanguage.Code` allows attributes
  (`XamlLanguage.cs:132-133, 441-444`) and `XamlScanner` reads a directive element without checking
  its locations (`XamlScanner.cs:293-301`). The object writer accepts both forms and drops the value,
  as `ClrObjectRuntime.SetValue` returns for every directive (`ClrObjectRuntime.cs:288-295`).
  Compiling `x:Code` is out of scope.
- Values of directives that nothing uses (Owner, 2026-12-02, delegated to a reviewer; this replaces the former
  difference 29): they are made as the values of members and dropped when they would be set, which is how
  `XamlObjectWriter.WriteEndMember` and `ClrObjectRuntime.SetValue` treat a directive. So invalid text in
  `x:ConnectionId`, `x:AsyncRecords` and `x:CompileBindings` is an error, a markup extension runs, and an object is
  constructed, has its name and can wait for others. A reference as the value is an error (`ForwardRefDirectives`), also
  to an object before it that is still open. Items of `x:Members` are `x:Member` objects or null. Checked with .NET 10.
  .NET casts the value of `x:ConnectionId` to wire it and fails with an `InvalidCastException` or a
  `NullReferenceException` for an object or null; there is no wiring here, so it is dropped as in the other
  directives. `x:ClassAttributes` takes any object, because MoonBit has no attributes. A custom directive has the
  conversion of its value type; a `XamlDirective` gets its converter as an argument.
  `xml:base` is accepted once, on the root, as an absolute URI, as `Logic_CheckBaseUri` allows
  (`XamlObjectWriter.cs:1653-1669`); elsewhere it is an error. The schema registers the members of
  `x:Member` and `x:Property` (`Name`, `Type`, `Modifier`, `Attributes`), and `x:Property` can be constructed, as
  `PropertyDefinition`. The text of its `Type` can name a type that is not registered, as with
  `XamlTypeTypeConverter`.
- The XAML language namespace has the directives of `XamlLanguage.AllDirectives` and the types of
  `XamlLanguage.AllTypes` except `x:XData` (schema context spec), plus `x:DataType` and
  `x:CompileBindings` (`x:DataType` read by MAUI and Avalonia, `x:CompileBindings` by Avalonia, with
  the `x` prefix). As in System.Xaml `XamlLanguage.LookupXamlType`, the short and suffixed names of
  `Array`, `Null`, `Reference`, `Static` and `Type` resolve to one identity (F15; `schema/builtin.mbt`
  registers `Type` and `TypeExtension` separately today). The identity carries the CLR type's name:
  `x:NullExtension`, `x:TypeExtension`, `x:StaticExtension`, `x:ArrayExtension`, and `x:Reference`,
  because System.Xaml's reference type is `System.Windows.Markup.Reference`. Each has its System.Xaml
  members, content property, constructors and constructor-argument mappings; `x:Property` derives
  from abstract `x:Member`. `x:ArrayExtension.Items`, an `IList` in System.Xaml, is a built-in
  collection of `x:Object` items, `ObjectList` in `urn:moonrockz:xaml` (Call, task 2.13).
- Type values (2F9): System.Xaml has, apart from `TypeExtension`, a schema type for `System.Type`
  with `TypeTypeConverter` (`BuiltInValueConverter.cs:157`), and `XamlObjectReader` writes a `Type`
  value as QName text in a member declared `Type` and as `x:Type` only in object positions. MoonBit
  has no `System.Type`, so resolved type values have the built-in type `TypeValue` in the namespace
  `urn:moonrockz:xaml`, outside the XAML language namespaces (deliberate difference 12). The
  implemented `type_type` (`schema/builtin.mbt:35`) is renamed `type_value_type`, not deleted, and
  `type_value(name)` makes its handles. A member declared with it converts `prefix:Name` text, type
  arguments included, and saves as that text; in an `x:Object` position a type value is written as
  `x:Type`.

### D11. Namespaces and type identity (Owner direction, Call mechanism)

- A type registers a name, an optional CLR-style namespace name `N` with a scope, and zero or more
  XAML namespace URIs; it needs at least one of the two. Its identity is a `XamlTypeName` with its
  preferred namespace. Among its URIs the preferred one follows System.Xaml's order
  (`XmlNsInfo.NamespaceComparer.CompareNamespacesByPreference`, 2F29): a URI that transitively
  subsumes the other; an unsubsumed URI before a subsumed one; more subsumed namespaces first; a URI
  with a preferred prefix first; a shorter prefix (UTF-16 units) first; then UTF-16 ordinal order of
  the URIs (`String::lexical_compare`, because MoonBit's `String` `Compare` is not UTF-16 ordinal).
  `build()` rejects empty URIs and empty, non-NCName, `xml` or `xmlns` prefixes; both language URIs
  have the built-in prefix `x`. For each registered type the preferred URI after subsumption must
  not resolve to another type (it may resolve to none, as in a subsumption chain whose type is
  registered only under an older URI; Call 2026-12-01); `build()` rejects a registration that breaks this. The schema keeps one
  `XamlType` per identity and an index from every (URI, name, generic arity) to it, which replaces
  the implemented single (URI, name) key (F12).
- CLR-style namespaces (2F27): every CLR-style registration names a non-empty scope `S`, and its URI
  is `clr-namespace:N;assembly=S`, as System.Xaml (`XmlNsInfo.LoadClrToXmlNs`,
  `ClrNamespaceUriParser.GetUri`) always writes the assembly. That URI is the preferred namespace only
  when the type registers no XAML namespace URI; otherwise it is the last secondary URI. A duplicate
  `(scope, N, name, arity)` fails `build()`.
- The text reader names types and directives by identity, so a document that uses a secondary URI
  gives the same nodes as one that uses the preferred URI. The text writer looks for an in-scope
  declaration of any of the type's URIs before it defines a new one, as `XamlXmlWriter` does, so the
  round trip holds.
- The XAML language namespace has the URIs `http://schemas.microsoft.com/winfx/2006/xaml` (preferred)
  and `http://schemas.microsoft.com/winfx/2009/xaml`. Owner, 2026-12-01 (F27): the two are fully
  equivalent, a MAUI-compatibility extension: System.Xaml's `XamlLanguage.XamlNamespaces` holds only
  the 2006 URI, and MAUI's `ParsePropertyName` accepts a subset of names under 2009 (deliberate
  difference 17). One directive with the prefixes of both URIs on one element is a member set twice, which loading
  reports. The two attributes have different expanded names, so XML allows them. `x:TypeArguments` is no member
  in the node stream, so the reader reports the second one (Call). When writing a directive the writer
  reuses an in-scope prefix whose URI resolves it
  to the same identity (F25). Directive attributes, `x:TypeArguments` and directives inside `{…}` use
  a non-empty prefix, because unprefixed attributes have no namespace (Namespaces in XML 1.0 §6.2):
  `x` for the XAML language namespace, else `p`, numbered `1`, `2`, … past prefixes used for other
  namespaces (2F43). Framework URIs (the WPF presentation URI, the MAUI 2021 URI
  `http://schemas.microsoft.com/dotnet/2021/maui`, `https://github.com/avaloniaui`) are examples in
  tests and documentation only; registering them is a follow-up preset change.
- Scopes (F28, Call): registrations name a scope, the MoonBit analogue of an assembly.
  `clr-namespace:N;assembly=A` resolves within scope `A`. Reading with local scope `A` maps
  `clr-namespace:N` and `clr-namespace:N;assembly=` to `clr-namespace:N;assembly=A`, as
  `XamlXmlReader` maps a CLR namespace without an assembly to the local assembly
  (`XamlXmlReader.cs:345-358`); without a configured local scope (a `LoadSettings` and reader
  setting) they keep the URI as written and name unknown types (2F27). `clr-namespace:` accepts only
  `N` or `N;assembly=A` with non-empty `N`, and `using:N` non-empty `N` without clauses; other forms
  are reader errors. A name under an unregistered qualifier is an unknown type, which loading reports
  (D17). WPF, MAUI and Avalonia all use the qualifier to select an assembly.
- `using:N` (2F28; MAUI `XmlTypeExtensions.cs:57-75`, XamlX `NamespaceInfoHelper.cs:56-65` and
  `TypeReferenceResolver.cs:84-90`; System.Xaml has no `using:`) searches every scope that registers
  `N` for the type name and arity: one match resolves; several are an ambiguous-type error naming the
  scopes, at the reader; no match, whether or not a scope registers `N`, is an unknown type, which
  loading reports (D17). The text writer reuses an in-scope `using:N` declaration that resolves the
  type to the same identity.
- Unprefixed names (F29, 2F30, MS-XAML-2017 §8.5.4; `XamlScanner`, `XamlContext`,
  `GenericTypeNameParser`): after markup compatibility, an unprefixed simple attribute names a member
  of the enclosing element's type. Unprefixed object elements, dotted attributes and property
  elements, markup extension names and type names (type arguments and `Type.Member` values included)
  resolve in the default namespace. With none in scope, they are in the empty
  namespace and so are unknown names: `XmlReader` gives `NamespaceURI` and `LookupNamespace("")` as
  `""`, `XamlScanner` and `XamlContext` reject only `null`, and MAUI (`XamlParser.cs:183-191`) and
  XamlX (`XDocumentXamlParser.cs:69, 237`) also carry the empty namespace. This holds for `{Binding}` and
  `x:TypeArguments="B"` too (checked with .NET 10): `GenericTypeNameParser.ParseIfTrivalName` rejects an empty
  namespace, but `XamlTypeName.ParseInternal` then calls `ParseName`, which rejects only `null`. While loading,
  `IXamlNamespaceResolver` gives null for `""` without a declaration and `""` after `xmlns=""`
  (`ObjectWriterContext.FindNamespaceByPrefix`), and type values and `x:Type` fail in both cases.
  A name that resolves to nothing, in any namespace that markup compatibility does not ignore, is an
  unknown type, member or directive that the reader emits and loading reports (D17).
- Preferred prefixes are registered per URI; several for one URI choose the shortest, then the
  ordinal least, as `XmlNsInfo` does, with no build error (F30). The text writer defines prefixes as
  `XamlXmlWriter.DefinePrefix` does (F35): the empty prefix if it was never used for another
  namespace in the document, else the preferred prefix (`p` without one), numbered `1`, `2` and so on
  past prefixes the document's prefix history used for other namespaces. Owner, 2026-12-01
  (3F-OD4): every declaration of one element, explicit or generated, is written in ascending prefix
  order, as `XamlXmlWriter.WriteDeferredNamespaces` writes `frame.GetSortedPrefixMap()`
  (`XamlXmlWriter.cs:533, 761-776`), so the round trip compares the declarations on one element as a
  set. Prefixes compare by ordinal UTF-16 order, where `XamlXmlWriter` compares in the invariant
  culture (`XamlXmlWriter.cs:773-776`, `TypeConverterHelper.cs:32`; Owner, 2026-12-01, difference
  22), so `B` sorts before `a`. Every emitted name resolves against its actual scope.
- Writer namespace conflicts (2F46; Owner, 2026-12-01: as `XamlXmlWriter`): each object element has
  one prefix-to-URI map and one URI-to-prefix map, as `XamlXmlWriter.Frame.AssignNamespacePrefix`
  keeps them (`XamlXmlWriter.cs:739-754`). A second declaration of a prefix on one element is an error
  (`XamlXmlWriterPrefixAlreadyDefinedInCurrentScope`, "The prefix '{0}' is already defined in current
  scope.", `Strings.resx:1068`), and so is a second prefix for a URI that already has one on that
  element (`XamlXmlWriterNamespaceAlreadyHasPrefixInCurrentScope`, "Namespace '{0}' already has a
  prefix defined in current scope.", `Strings.resx:1065`). Both apply to explicit declaration nodes;
  generated declarations never conflict, because `FindPrefix` reuses an in-scope prefix of the URI
  before it defines one (`XamlXmlWriter.cs:407-424`), except for a directive on an element that declares
  its URI as the default, which is an error in the mode `RoundTrip`. When the stream has no declaration for
  the two, the element gets a prefix instead of the default namespace, as in `<x:Array x:Uid="a"/>`.
  `XamlXmlWriter` writes `<Array Uid="a"/>` there (checked with .NET 10), and so does the mode `SystemXaml`. The prefix `xml` is an error ("The prefix 'xml'
  is reserved.", `XamlXmlWriter.cs:238-241`), as are `xmlns` and an empty URI for a non-empty prefix
  (Namespaces in XML 1.0). One URI under different prefixes on different elements, and a prefix
  declared again on a nested element, are allowed, because each element has its own maps. A document
  that declares two prefixes for one URI on one element, an older URI that subsumption maps to the
  newer one included (D17), reads without error but does not write; the round trip excludes it. So
  does a stream that assigns one member twice on one object, which the reader emits (D17) and the
  text writer rejects, as `XamlXmlWriter` throws `XamlXmlWriterDuplicateMember`
  (`XamlXmlWriter.cs:509-518`) (3F1).
  Event-kind normalization (Call, from the `add-routed-events` review): an `Attached(Owner, Name)`
  event member is written `Owner.Name`, and on an element whose type is assignable to `Owner` the
  reader resolves that spelling to `Owner`'s instance member first: `GetDottedProperty` calls
  `GetInstanceOrAttachableProperty`, which tries `GetXamlProperty` (`xamlType.GetMember`) and only
  then the attachable member (`wpfx/XamlContext.cs:42-49, 112-121, 368-381`). Normalization is
  allowed only for an explicitly paired registration: `add_paired_event_member(name, adder~)`
  registers the `Event` and the `AttachedEvent` member of one name on one owner with one adder in one
  call and records the pair (`XamlMember::paired_event()`). Two separate `add_event_member` calls
  never pair, even when they pass the same function, because MoonBit closures have no identity to
  compare. When the instance member found is the paired `Event` member and the object does not set
  it, the change of kind is outside the equal-stream guarantee: the same adder receives the same
  value on the same object. In every other case writing fails with an error that names the member:
  the spelling would bind an instance property, an unpaired event member or another adder, or the
  object also holds the member that the spelling would reread as, so that rereading would set it
  twice and loading would fail as `XamlObjectWriter` does (`XamlObjectWriter.cs:1515-1528`). No
  other spelling is tried.
  Unknown types and members are written by name, as `XamlXmlWriter` writes every type and member from
  its name and namespaces (`XamlXmlWriter.cs:811-878`). `GetObject` on a non-container, cardinality
  violations of resolved members, invalid NCNames and lone surrogates (checked as UTF-16 units) are
  errors.
- `XamlTypeName` gains `type_arguments : ReadOnlyArray[XamlTypeName]`. Type definitions are keyed by
  namespace, local name and generic arity, as System.Xaml `XamlNamespace` looks generic types up by
  arity; a closed type's identity includes its canonical arguments, which are resolved, validated and
  substituted into member, parameter, base and collection types (F12). The text form is
  `prefix:Name(Arg1, Arg2)`, as in System.Xaml `XamlTypeName.ToString` with a prefix lookup.
- Owner, 2026-12-01 (F23): CLR array-rank suffixes (`T[]`, `T[,]`), which `GenericTypeNameParser`
  keeps, are out of scope and an error at the type name; MoonBit has no CLR array types and `x:Array`
  covers the XAML use.

Alternative: one type per (URI, name), with aliases resolved at read time only. Rejected because node
equality, `is_assignable` and dictionary keys would then depend on which URI the document used.

### D12. Primitive values (Call)

`XamlValue` gains `Byte(Byte)`, `Int16(Int16)`, `Single(Float)` and a distinct `Char` case backed by
`UInt16` that carries one UTF-16 code unit, as `System.Char` does; its conversion rejects
supplementary characters (F24). `x:Decimal`, `x:TimeSpan` and `x:Uri` have no core MoonBit type;
`schema` defines `XamlDecimal` (a `BigInt` coefficient whose absolute value is below 2^96 and a scale
from 0 to 28, equal by numeric value as `System.Decimal`, 2F66), `XamlTimeSpan` (an `Int64` count of
100-nanosecond ticks, read with invariant `TimeSpan.Parse` semantics, day-only input included, and
written in the `c` format, F52) and `XamlUri`, carried as object handles with keys that compare by
value. Owner, 2026-12-01 (2F-OD3): `x:Uri` accepts relative or absolute text as System.Xaml
`TypeUriConverter` does with `new Uri(text, UriKind.RelativeOrAbsolute)`, which accepts some text a
strict RFC 3986 check rejects, such as an unescaped space in a path. `XamlUri` keeps the original
string and saves it unchanged; invalid input is a conversion error. MoonBit has no `System.Uri`, so
the acceptance set is specified by a test corpus run against .NET (task 2.4), and any input class the
implementation does not reproduce is listed as a deliberate difference (difference 21). This replaces
the earlier strict RFC 3986 check. `x:Char` (2F50, .NET `CharConverter`) keeps one UTF-16 unit, trims
longer text, reads empty text as U+0000 and writes U+0000 as empty text. `schema` also defines `XamlArray`, the item
type and the items that `x:Array` gives (F7); an `XamlArray` handle has the XAML type `Array` in
`urn:moonrockz:xaml`, alongside `TypeValue` (Call 2026-12-01). `x:Object` accepts any value. Converters follow the
invariant-culture .NET type converters (type converters spec). Value equality treats NaN as equal to
NaN (D8).

Alternatives: strings for the three types (loses validation and equality), or more `XamlValue` cases
(puts library-specific types into `nodes`).

### D13. Markup extension syntax and arguments (Owner direction, Call mechanism)

- The reader parses attribute values with System.Xaml's markup extension grammar: positional
  arguments first, named arguments after, nesting, `'` and `"` quoting, `\` escapes and the leading `{}`
  escape. Unquoted argument text is trimmed and white space inside quotes kept; a quoted argument that
  starts with an unescaped `{` is a nested extension, and `{}` inside the quotes keeps it literal
  (F42, `MeScanner`). Bracket pairs (System.Xaml `MarkupExtensionBracketCharactersAttribute`, which WPF
  uses with `[]` for binding paths) are registered on individual members; members inherit them,
  nesting is tracked, and mismatched or unclosed pairs are diagnosed (F41, `XamlSchemaContext` and
  `MeScanner`). Positional text uses the pairs of the members mapped to the parameters of the longest
  registered constructor, the last registered on a tie, as `XamlParserContext.InitLongestConstructor`
  picks it (`XamlParserContext.cs:174-193`); a named argument uses the pairs of the extension's member
  with the name as written, so a dotted or prefixed name has none (`MeScanner.GetBracketCharacterForProperty`,
  2F36). MAUI and XamlX have no bracket pairs (XamlX's `MeScanner` copy says "custom brackets aren't
  supported"), so an extension without registered pairs reads alike in all three and the registration is
  the only way to get System.Xaml's behaviour.
  Positional arguments go into one `x:_PositionalParameters` member, as `XamlXmlReader` writes them.
- Named arguments (2F37, MS-XAML-2017 §8.6.7.2, `MeScanner.ResolvePropertyName`) resolve against the
  extension type and the in-scope prefixes, dotted attached members included; malformed names and
  unbound prefixes are errors at the attribute. Owner, 2026-12-01: an unknown member is emitted as an
  unknown member node and two names that resolve to one member are both emitted, because
  `MeScanner.ResolvePropertyName` uses the attribute rules of `XamlContext` (`MeScanner.cs:314-341`);
  loading reports them (D17). An unknown name with a prefix and no dot is a directive, even in the
  namespace of the extension, because `MeScanner` passes no tag namespace to
  `XamlContext.GetNoDotAttributeProperty` (`XamlContext.cs:163-218`).
- Extra commas follow `MePullParser` and XamlX, which accept `{E a,}`; MAUI rejects it. The names in the
  bracket-pair cache ignore case (`XamlSchemaContext.BuildBracketCharacterCacheForType`).
- A pair of equal characters, and one with a letter, a digit, white space, `=`, `,`, `'`, `"`, `{`, `}` or `\`,
  fails `build()`. System.Xaml throws for it when it reads the first extension of the type
  (`SpecialBracketCharacters.IsValidBracketCharacter`). Its characters are UTF-16 units, so one beyond U+FFFF
  fails too.
- Bracket pairs apply to one argument and not to the extensions in it. `MeScanner` keeps the pairs of the
  outer argument while it reads a nested extension that has no constructor with parameters. That changes
  only positional arguments that such an extension cannot take and names with a bracket in them, so every
  document that loads reads alike.
- Nesting limit (2F38): the reader allows 128 levels of markup-extension nesting by default, as
  `MePullParser.MaxMarkupExtensionDepth` (`MePullParser.cs:15-28, 107-115`,
  `MarkupExtensionDepthExceeded`), through `max_extension_depth`, separate from `max_depth`. Quoted
  and unquoted nesting both count. With the limit raised, a 10 000-level unquoted fixture gives a
  balanced stream on all four targets. Quoting every level is not a fixture, because each level of quoting
  escapes the escapes inside it and the text grows exponentially.
- Owner, 2026-12-01 (F43, 2F-OD1): the object writer selects the positional signature by argument
  count only, as System.Xaml `XamlType.LookupAllPositionalParameters` keys constructors by parameter
  count (`XamlType.cs:1680-1723`). `build()` rejects a custom markup extension with two positional
  signatures of one count (System.Xaml `MarkupExtensionWithDuplicateArity`). Text arguments are
  converted through the selected parameters' converters, nested arguments are evaluated first and
  their results checked for assignability, and a count or conversion failure is a ranged error.
  One-argument `x:Type` uses its type-value signature, as System.Xaml hard-codes `TypeExtension` to
  its `Type` constructor. Avalonia prefers exact argument types among equal counts
  (`ConstructableObjectTransformer.cs:15-47`), MAUI does not join it, so WPF applies, and the earlier "and parameter types" wording is withdrawn. MAUI's content-property
  fallback for one unnamed argument stays dropped. This replaces the implemented `positional`
  member-name list. `x:Arguments` is separate and uses the binder rules of D16 (2F13).
- `x:Static` searches fields from the named type through its bases, then properties in the same
  order (2F12, D8), accepts registered enumeration values, and accepts `MemberType` with an
  unqualified `Member` (F13, System.Xaml `StaticExtension`). `x:Array` requires a resolved item type and gives a `XamlArray` that retains its
  declared item type as a `XamlTypeName`, so saving writes it unchanged even when empty or holding
  derived items (F7). `x:Type` returns a supplied type value or resolves `TypeName` (`TypeExtension`
  accepts either) and gives a `TypeValue` (D8); missing inputs are diagnosed. `x:Null` keeps its
  implemented behavior.
- Type names resolve as System.Xaml does: in braces, `NameExtension` first and then `Name`, with no
  markup-extension filter (`MeScanner.ResolveTypeName`, `MeScanner.cs:287-311`). `SchemaContext::lookup_type_in_braces`
  takes the arity and the local scope. Owner, 2026-12-01
  (3F-OD5, replacing 2F39): a result that is not a markup extension is emitted as a start object with
  no diagnostic, as `MePullParser.Logic_StartElement` emits `StartObject` for whatever type the
  scanner found (`MePullParser.cs:502-513`). Loading constructs and assigns it without evaluation;
  positional parameters on it fail at load, as `XamlObjectWriter` throws
  `NonMEWithPositionalParameters` for a type that is not a markup extension
  (`XamlObjectWriter.cs:1230-1236`). No result is an unknown type that the reader emits and loading
  reports, as `ResolveTypeName` falls back to an unknown type (`MeScanner.cs:307`; Owner, 2026-12-01).
  MS-XAML-2017 §8.6.7.2 filters by kind; this release follows System.Xaml. As an element name, `Name` first and then `NameExtension` (`Schema/XamlNamespace.cs`,
  `GetXamlType`). The XAML language namespace maps both spellings of `Array`, `Null`, `Reference`,
  `Static` and `Type` to one type (`XamlLanguage.LookupXamlType`).
- `x:Name` on an extension registers the extension instance; a provider error fails the load with
  the extension type, the callback error and the span when available (2F40).
- The writer in the mode `RoundTrip` (D26) uses curly syntax only for an eligible attribute member, and only when the emitted name
  resolves back to the original registered type and the expression preserves argument values and
  namespace scope (F34, `XamlXmlWriter` attribute selection); it quotes and escapes argument strings
  before XML escaping (`XamlMarkupExtensionWriter`), and otherwise uses element syntax or reports an
  error. Generic extensions, outer or nested, use element syntax unless their positional parameters need
  the attribute (D26). An argument is quoted with `"` when
  it is empty or contains white space, `'`, `"`, `,`, `=`, `{`, `}`, `\` or a registered bracket
  character; `\` and the quote are escaped and a leading `{` is written as `{}` (2F44). Because braces try `NameExtension` first, a registered `Echo` beside `EchoExtension` is
  written in element syntax. It escapes string values that begin with `{` as `{}`. It drops the
  `Extension` suffix of a markup extension type name in attribute and element syntax, as
  `XamlXmlWriter.GetTypeName` does for every markup extension type (used by
  `XamlMarkupExtensionWriter` and `WriteStartElementForObject`; checked against dotnet/wpf `main` on
  2026-12-01). Owner (2026-12-01): in element syntax the writer keeps the full name only when the short name would
  resolve to another type of the namespace, because element lookup tries `Name` first; System.Xaml
  does not check this, and its round trip then changes the type. In braces the short name always
  resolves back, because `NameExtension` is tried first. Stripping `Extension` needs a non-empty stem,
  and the collision check is arity-aware (2F48).

### D14. One service context for markup extensions and type converters (Owner direction, Call shape)

`MarkupContext` is replaced by a `ServiceContext` record of functions and values, each the
counterpart of one System.Xaml service: `target_object` and `target_member`
(`IProvideValueTarget`), `root_object` (`IRootObjectProvider`), `schema_context`
(`IXamlSchemaContextProvider`), `resolve_type` for `prefix:Name` with type arguments
(`IXamlTypeResolver`; the implemented `MarkupContext` field keeps its name), `resolve_prefix` and
`prefixes` for the namespace declarations in scope (`IXamlNamespaceResolver`), `name_resolver` (D15,
`IXamlNameResolver`), `parents`, the objects under construction from the nearest outward, and
`base_uri`, the validated root `xml:base` (`IUriContext`). `schema_context` is available on load and
on save (F45, `ServiceProviderContext`); for saving the context also has `lookup_prefix`
(`INamespacePrefixLookup`) and `name_provider` (`IXamlNameProvider`), which System.Xaml's
`TypeDescriptorAndValueSerializerContext` gives converters and value serializers; services of the
other direction are absent. Target fields are optional when there is no destination, as for a root
extension. Out of scope for this release (proposal): ambient queries (`IAmbientProvider`), the
destination type service, line information to extensions, external name scopes and assignment
interception. `x:ConnectionId` is accepted without wiring. `ValueConverter` is replaced by `TypeConverter` (D19) and
`ValueProvider` keeps its object argument with the new context. On save, `lookup_prefix` reuses an
assigned prefix or allocates one for a namespace not yet seen, and the saved document declares it on
the root, as `XamlObjectReader` `SerializerContext.FindPrefix` does (2F41). A record is used instead of `IServiceProvider.GetService(Type)`
because MoonBit has no `Type` objects to ask for; each System.Xaml service maps to one field. The
parent list stands in for `IAmbientProvider`, as MAUI's `IProvideParentValues` and Avalonia's parent
stack do; ambient member lookup can be built on it later without changing the record (Call).
`add-property-paths` uses `resolve_prefix`, `resolve_type` and `schema_context` for its type converter.

What each field gives (source check of task group 11; `ContextServices.cs:14-45`; checked with .NET 10). The
spec lists the target of each kind of value. The root object is absent until the root is created, and for
a root extension it is the extension. The converter of initialization text that replaces an instance has this
instance as its target (checked with .NET 10). `resolve_type` gives `None` for a name that resolves to nothing, where
`IXamlTypeResolver` throws, because the caller names the member in its own error. `parents` has no counterpart in System.Xaml,
whose ambient lookup goes through the frames of the writer. It has the objects of elements and extensions, as MAUI
`IProvideParentValues` does (Call): a container that a getter gives has no element, so that the parents of a child of a
`Panel` start with the `Panel` and not with the collection in `Children`. It is a linked list, so that the lists of
nested objects share their tails. A value that is no object, such as an `x:Int32` with an `x:Name`, is in none of the
fields, which hold object handles. A context that is kept does not change. It holds the objects in its fields, and its
name resolver finds nothing and gives no token after the load. The root `xml:base` is checked before the root is created
(`Logic_CheckBaseUri`, `XamlObjectWriter.cs:2092-2097`). There is no setting for a base URI that the document does not
have (`XamlReaderSettings.BaseUri`).

### D15. Name scopes and references (Owner decision 8, Call mechanism)

Checked against dotnet/wpf `main` on 2026-12-01 (`System.Xaml/System/Xaml/InfosetObjects/
XamlObjectWriter.cs`, `Context/NameFixupGraph.cs`, `Context/ServiceProviderContext.cs`,
`System/Windows/Markup/Reference.cs`):

- The root always has a name scope. Below the root, only an object whose type registers scope operations
  (D3, 2F3; `INameScope`) starts a scope, and the writer uses those operations, so a prepopulated scope
  keeps its names. A name-scope property counts at the root only (`ObjectWriterContext.cs:796-825,
  876-945`): WPF puts `NameScopePropertyAttribute` on `DependencyObject`, and not every element is a
  scope. Lookup for `x:Reference` searches outward from the nearest scope.
- The name of a scope object goes into the enclosing scope. The name of the root goes into the root
  scope. For a root that is a scope itself this follows MAUI (`NamescopingVisitor`,
  `RegisterXNamesVisitor`) and Avalonia (`AddNameScopeRegistration`), by the tie-break rule. System.Xaml
  means the same ("Don't register a named object on itself. Unless this is the root.") but passes `false`
  for the root when the name comes from a member (`Logic_RegisterName_OnParent`,
  `XamlObjectWriter.cs:2161-2166`), so the name lands in an outer scope that references can see and
  `RootNameScope` does not have (checked with .NET 10).
- The default scope is an object, because a name-scope property needs a value: the built-in type
  `NameScope` of `urn:moonrockz:xaml`, beside `TypeValue`, with scope operations. The scope in a property
  can be of any type that has them. Any other value is an error, where System.Xaml fails with an
  `InvalidCastException`. A type registers such a property as hidden to keep it out of saved documents, as
  WPF does for `NameScope.NameScope`.
- The root scope is chosen when the load needs a name for the first time (`LookupNameScopeDictionary` keeps it on
  the frame). Initialization text that then replaces the root leaves the scope as it is, also when it was the scope of the replaced
  object. The scope of a supplied root can hold the root itself under a name before the load. A reference from a
  child to this name waits, as for a name in the document, because the root is not complete. Both checked with .NET 10.
- Scopes hold any XAML value, as `INameScope` holds any `object`: `<x:Int32 x:Name="n">5</x:Int32>` can be
  referenced. Values are equal but never the same object, so a second one with the name is a duplicate, as
  two boxes are in .NET. The name of a markup extension names the extension object.
- The scope of an object does not exist before the object. Names and references in the `x:Arguments` of a
  name scope, or of a root with a name-scope property, are an error, as in System.Xaml
  (`HuntAroundForARootNameScope`, `NameScopeDictionary(null)`, checked with .NET 10). In those of any other
  object they work.
- `x:Name` and the registered `x:Name` alias both register; `x:Name` also sets the alias member, as
  `XamlObjectWriter` does; setting both is an error. Names must be nonempty and valid under System.Xaml's
  `NameValidationHelper` rules, which accept modifier letters that the published `XamlName` grammar
  omits (2F35), and a missing or empty `x:Reference` name is an error (F47, System.Xaml and Avalonia `NameScope`,
  `Reference.ProvideValue`). Registering the same instance again is idempotent; a different instance
  under the same name fails.
- The root scope (F47, `ObjectWriterContext`) is the root instance's own scope, else its registered
  name scope property (created if empty), else a scope the writer creates.
- During the load the name resolver returns a registered object only when it is fully initialized
  (`ObjectWriterContext.cs:962-986`). In the last reruns it returns every registered object and reports
  whether it is fully initialized. An ancestor
  is still on the writer stack, so an `x:Reference` to it keeps a fix-up (2F34). For a name that is not registered it returns a fix-up token for
  one or more names; a token asked for with "assign directly" takes exactly one name
  (`GetFixupToken(names, canAssignDirectly)`). A token for a name whose object is complete already, or for no name,
  waits for the end of the load, as in `NameFixupGraph`, because only the end of an object resolves it. So a
  producer asks for the names that are missing.
- Resolution (F46, 2F34, 3F3; `ObjectWriterContext`, `ServiceProviderContext`, `NameFixupGraph`):
  during loading a reference searches outward from its scope and selects the first scope that
  registers the name, as `ObjectWriterContext.ResolveName` takes the first scope whose `FindName`
  returns an object and breaks whether or not it may use it (`ObjectWriterContext.cs:962-986`). If
  that target is off the writer stack and its initialization has completed, the reference resolves
  to it; otherwise it keeps a fix-up for that lookup in the reference's original scope chain and
  never falls back to an outer namesake, and a sibling scope never satisfies it. A direct token names one name; a re-evaluation token
  waits for all its names. At the end of load, remaining direct fix-ups are assigned to registered
  targets in their saved scope chains, then remaining producers rerun in their saved context with
  token creation disabled; lookup may then return objects that are not fully initialized. A cycle
  among pending first evaluations is an error. Ancestor, self and mutual-sibling references are tested. Pending references are
  allowed in collection items and dictionary keys, and affected adds are replayed in document order.
  Unresolved tokens and unresolved argument subtrees in construction directives are rejected. The
  resolver is exposed to extensions and converters. Cycles that block evaluation are rejected.
- A token waits until each of its names belongs to an object that is complete (its end object):
  `XamlObjectWriter` calls `TriggerNameResolution` after the named object leaves the object stack,
  because "References are only returned to completed object". That happens in its end object, before
  the next node, and goes on from object to object while one completes another. So the destination, the
  site, the scope chain and what still waits outlive the frames of their objects. An `x:Reference` token is assigned
  directly: `Reference.ProvideValue` asks for a token with `canAssignDirectly: true`, and the writer
  sets the named object without calling `ProvideValue` again (`ProcessNameFixup_Simple`). Any other
  token makes the writer call the extension's `ProvideValue` (or the converter) again with its saved
  context (`ProcessNameFixup_Reparse`, `MarkupExtensionRerun`).
- A producer runs again with everything that its first run had, and it can return another token
  (`newToken.Target = token.Target`, `XamlObjectWriter.cs:2595`). A converter of an initialization text runs again too; the object that it gives
  is named, but its end callback is skipped, as in .NET. A token in a positional parameter is an error, also one that a
  converter returns, where .NET finds no constructor. Two cases work in which .NET fails (deliberate difference 36): a producer at the
  root, for which `XamlObjectWriter.Result` is the token, and the converter of a key.
- Whether an object counts as fully initialized in the last reruns is decided when the document ends
  (`_uninitializedObjectsAtParseEnd`). Before that, the object whose only missing value is the one that the producer
  gives counts as complete (`IsFullyInitialized`). The last reruns come in document order; System.Xaml
  groups them by the parent object in the order of a dictionary. The holder then needs the value, when it is an
  object that the producer found with its resolver, as for a direct reference; System.Xaml lets the holder
  need every value. A first run that comes only after the last reruns adds no need in both.
- A program over generated documents with extensions and converters that wait gave the same errors, the same calls
  before the document ended and the same values in both. The other documents are those of the deliberate
  differences 32 and 36, and those with a named initialization text that waits in an `x:Array` in an `x:Key`:
  there System.Xaml gives the name to the next object, because it uses a stack frame again with the old name.
- An extension with unresolved members or items, also the built-in `x:Array`, has its first evaluation
  when they resolve (`Logic_DeferProvideValue`). At the end of the load, extensions that wait for objects
  that wait for their values are a cycle and fail (`GetRemainingObjectDependencies`,
  `ThrowProvideValueCycle`, checked with .NET 10). An array with a reference to its own ancestor is one.
  For objects that wait for each other without extensions, System.Xaml starts its walk of the remaining
  end callbacks "at an arbitrary point"; this module starts at the object with the first remaining
  reference in document order and, as System.Xaml, takes the last need of each object first. It also assigns
  the remaining direct references in document order, where System.Xaml groups them by name. The documents of
  a generator gave the same errors and the same calls in both, in another order only after the document.
- Queued adds: an add waits behind earlier ones of the same collection object, also one that another
  member returned. The value of an extension keeps the position of its item. The items of a collection object
  that does not wait are added at once. System.Xaml fails in these cases, with a `KeyNotFoundException`, an
  `ArgumentOutOfRangeException` or an `ArgumentException`, or adds later items first (checked with .NET 10).
  A queued item that is itself an extension is added as it is, as `ExecutePendingAdds` does
  (`XamlObjectWriter.cs:2641-2690`). Collections with queued adds are found by key and hash, and linearly
  when the key of their type has no hash.
- A key that waits delays the dictionary and not its item (`Logic_PendKeyFixupToken`,
  `Logic_DeferProvideValue`, `XamlObjectWriter.cs:1499-1513`). A list or a member drops
  the key but still waits for its reference, and a missing name is an error; the root and constructor arguments
  drop the reference too. `x:Name` and `x:Uid` accept no reference that waits. An alias member that gets its
  text late from a producer registers it (`ProcessNameFixup_Reparse`), but not one that a direct reference sets
  (`ProcessNameFixup_Simple`).
- When `close` writes the missing end nodes of a stream, references that still wait are not set, missing names are
  not reported, and the objects that wait have no end callback, because `Dispose` skips
  `CompleteNameReferences` (`XamlObjectWriter.cs:563, 957`, checked with .NET 10). `transfer` reports such a
  stream before it closes the writer.
- At the end of the document the writer marks name resolution complete, assigns the remaining
  direct tokens whose names are registered, and calls the remaining extensions once more; in that
  call a token request returns nothing, so the extension resolves or fails (`CompleteNameReferences`,
  `GetFixupToken` returns null once `NameResolutionComplete` is set). Direct tokens whose names are still
  unregistered fail the load with one error that lists each name with the range of its reference
  (`UnresolvedForwardReferences`). Pending assignments live in a work list, not in recursion.
  `CompleteNameReferences` runs three steps in order (`XamlObjectWriter.cs:2305-2359`): "Resolve any
  pending simple fixups", then "Run any remaining reparses", then "Run all pending ProvideValues and
  EndInits". So a direct reference to an object whose end was delayed by its own descendants'
  fix-ups is assigned before that object's delayed end callback runs.

### D16. Object writer construction order and root instance (Owner direction, Call mechanism)

- Construction trigger (2F2): an object is created when a member starts that is not a construction
  directive (`x:Arguments`, `x:FactoryMethod`, `x:TypeArguments`, `x:_Initialization`,
  `x:_PositionalParameters`, `xml:base`), `x:Key`, or `x:Uid` on a type without a `Uid` alias, or at its
  end object, as `XamlObjectWriter.WriteStartMember` and `IsDirectiveAllowedOnNullInstance` do
  (`XamlObjectWriter.cs:615-665, 1118-1134`). `xml:space` is ignored and never
  creates the object, as WPF's `WpfXamlLoader` withholds it from the object writer "because it
  induces object instantiation" (`WpfXamlLoader.cs:249-261, 381-385`). Once a frame has an instance,
  a supplied root included, `x:Arguments`, `x:FactoryMethod`, `x:TypeArguments` and
  `x:_PositionalParameters` are errors at their range (`LateConstructionDirective`,
  `IsTextConstructionDirective`, `:1107-1116`). `xml:base` may come late, and late `x:_Initialization`,
  which the text reader never gives, replaces the instance as in `Logic_CreateFromInitializationValue`.
  After `x:_Initialization` only directives and attached members are accepted. With the text reader's attribute order (D17, 2F20), `<Size x:Name="a"><x:Arguments>…`
  loads from text.
- The construction path is chosen before instance members are assigned (F9): reuse a supplied root,
  retrieve a get object instance, construct from `x:_Initialization` with the type converter, or call
  the selected constructor or factory, the zero-parameter constructor by default. `ObjectFactory`
  becomes constructors and named factory methods with ordered parameter types (F11).
- `x:Arguments` (2F13; System.Xaml `XamlTypeInvoker` and `ClrObjectRuntime` pass resolved arguments
  to the CLR binder): resolved values are matched with the binder rules this release supports, exact
  type, a more specific assignable type, primitive widening, and `Null` for reference and nullable
  parameters; a tie is an ambiguity error and a missing match is diagnosed at the directive.
  Parameter arrays are out of scope. A factory method receives the type arguments of the closed type that
  registers it; System.Xaml does not bind type parameters of a method either
  (`ClrObjectRuntime.cs:108-134`). A null or unassignable factory result is an error. This is separate from positional markup-extension
  text (D13).
- Raw values: when the selected converter declines the source type, or there is none, the value passes
  through and only the check for assignability can reject it
  (`ClrObjectRuntime.CreateObjectWithTypeConverter`, `ClrObjectRuntime.cs:653-685`). The conversion
  functions of the schema raise there, so the object writer asks the converter first
  (`can_convert_from`, `can_convert_member_value`).
- Assignability (Call; null: Owner, 2026-12-02, delegated to a reviewer): a member takes an instance of its value type and, unless the type is a built-in value
  type or an enumeration or the member is nullable, null. System.Xaml has no such check, and reflection sets an
  `Int32` as a `Double` and null as the zero value (checked with .NET 10). Avalonia rejects both
  (`XamlTransformHelpers.TryGetCorrectlyTypedValue` and the `{x:Null}` pseudo type). MAUI rejects the first
  with `IsInstanceOfType`, so the tie-break decides it. Null is difference 31. WPF's `XamlReader` fails for a
  dependency property of type `double` with "is not a valid value for property" (checked with .NET 10). MAUI does not set
  null to such a bindable property (`TrySetValue`, `ApplyPropertiesVisitor.cs:629-701`). It then looks for a CLR property of
  this name, and `TrySetProperty` calls its setter with null (`:712-740`), which reflection turns into the zero value. So an
  attached bindable property is an error there. CLR properties get the zero value in both frameworks. The MoonBit setter
  of a member gets the value itself, and no such conversion is between.
- Aliased `x:Uid` and `xml:lang` set their alias member, with its converter and a duplicate check through
  either spelling (`XamlObjectWriter.cs:1620-1632`). Without an alias they are ignored.
- Get objects and adds (F31): a get object reads the member through its getter and diagnoses a
  missing or null result; missing keys, failed key conversions and rejected adds are diagnosed.
- Keys (2F31, `XamlObjectWriter` key handling): raw `x:Key` text converts with the dictionary's key
  type. Completed objects, provided values and implicit alias keys pass to the add operation
  unchanged. An explicit null key is distinct from an absent key. Dictionary items are added at their
  end object under `x:Key` or, without it, under the value of the `x:Key` alias member.
- Assignment order (2F32, `XamlObjectWriter`): ordinary objects are assigned to their parent member
  at their end object (bottom-up) unless early assignment applies: types with the
  usable-during-initialization flag are assigned right after creation (top-down), so that element
  types join the logical tree and receive inherited values while their members are set. Dictionary
  entries and markup extensions are never assigned early. An add waits while its item, its key or
  their descendants hold unresolved references, and later adds to the same collection queue behind
  it in document order. A child may finish initialization before its parent replays a queued add.
  Objects created from initialization text skip begin and early assignment and follow the ordinary
  end rules.
- `LoadSettings`, in `moonrockz/xaml/writer`, is the counterpart of `XamlObjectWriterSettings`. The
  object writer, `parse` and `load` take it as an optional argument. It has `root_object`, the
  host-understood namespaces (D17), the local scope (D11), `max_depth`, `max_extension_depth`
  (D13) and `event_handlers : @nodes.XamlObject?`, the erased handle passed to every event
  adder (D3), into which `add-routed-events` puts its handler table. With a root instance, the root
  element's type must be the instance's type or a base of it.
- `root_object : @nodes.XamlObject?` (Call, source check of task group 12). It is a handle, as `event_handlers`. System.Xaml
  takes any object, also a boxed `Int32`, but a value of a built-in type has nothing to populate. The instance
  is taken at the start of the root: type check, then begin (`WriteStartObject`, `XamlObjectWriter.cs:363-385`), before
  `xml:base`. Members are resolved on the type of the element, as for other objects. `x:Arguments`,
  `x:FactoryMethod`, `x:_PositionalParameters` and `x:TypeArguments` members are late, but the attribute
  `x:TypeArguments` belongs to the type of the element. Initialization text is not late: it
  replaces the instance, also from text, so a caller that populates `this` must not load such a document. `ObjectWriterContext.RootInstance`
  keeps the instance that the first caller saw, so System.Xaml gives the old or the new root after that, depending on
  whether a service asked before. Here it is always the new one (deliberate difference 37). All checked with .NET 10.
- Settings of `XamlObjectWriterSettings` without a counterpart: the handlers `AfterBeginInitHandler`, `BeforePropertiesHandler`,
  `AfterPropertiesHandler`, `AfterEndInitHandler` and `XamlSetValueHandler`, `ExternalNameScope` and `RegisterNamesOnExternalNamescope`
  (D14), `SkipDuplicatePropertyCheck`, `SkipProvideValueOnRoot`, `IgnoreCanConvert`, `PreferUnconvertedDictionaryKeys`, `SourceBamlUri` and
  `AccessLevel`. No requirement of this change needs them.
- `x:Class` (F8, 2F33, `Logic_ValidateXClass`): a string on the root that equals the registered full
  name of the root instance's runtime type, whether supplied or returned by a factory (a factory that
  returns `MainPage` for a `Page` element), or of the root element's type when the instance is null. The
  member creates the root at its start, as it is neither a construction directive nor one that is allowed before, and is
  checked at its end. The comparison is exact, white space included. A generic type has no full
  name, because `Type.FullName` of one holds the assemblies of its arguments. Misplacement
  (`DirectiveNotAtRoot`), a non-string value (`DirectiveMustBeString`) and a mismatch are errors at
  the directive's range. System.Xaml's retry with the assembly root namespace has no counterpart,
  because MoonBit has no assemblies (deliberate difference 13). `x:Class` is never required: event
  members do not require it either (`add-routed-events` records the MS-XAML-2017 §6.2.1.2 gap, R2).

### D17. Reader white space and markup compatibility (Owner, Call mechanism)

- White space follows the System.Xaml white-space processing rules (F32, `XamlPullParser` and
  `XamlText`): content admission first (below), then under `xml:space="default"` collapse and trim at content
  boundaries and beside trim-marked children; under `preserve` admitted text stays as decoded.
  `xml:space` is emitted as a directive member so the writer can write it back.
- No East Asian line-break rule (2F23, Call by tie-break): System.Xaml's `XamlText.CollapseWhitespace`
  skips the space only when the white-space run is exactly two characters starting with `\n`, and
  decodes surrogates with `+ 0x1000` (`XamlText.cs:225-245, 316`), so a lone `\n` between CJK
  characters becomes a space there too; Avalonia collapses every run to one space with no East Asian
  rule (`WhitespaceNormalization.cs:34-80`) and MAUI only trims (`XamlParser.cs:139-146, 203`). MAUI
  and Avalonia agree against the rule, so `<Button>日本\n語</Button>` gives `"日本 語"`. The earlier
  fixture of East Asian ranges is withdrawn.
- Carriage returns (2F25): decoded `\r` is kept, as MAUI and Avalonia do
  (`WhitespaceNormalization.cs:95-110`), which agree against System.Xaml's `XamlText.Paste` stripping
  it. This follows the tie-break rule and is not a forced difference.
- Attribute order (2F20, `XamlScanner.PostprocessAttributes` and `NodeStreamSorter`): on each object
  element the reader orders attributes as construction directives, other directives, the `x:Name`
  alias, then other attributes, and moves construction-directive elements ahead of the first
  instancing member, so `<Pen Thickness="2"><x:Arguments>…</x:Arguments></Pen>` loads. The move works
  on member nodes: the reader buffers from the start object through the first top-level instancing
  member after the attributes, implicit content included, and later construction directives stay where
  they are. Only construction directives and `x:Key` are not instancing
  (`NodeStreamSorter.CheckForOutOfOrderCtorDirectives`).
- Member resolution (2F21, `XamlContext.GetDottedProperty`, `XamlContext.cs:75-141, 368-381`): for
  `Owner.Member` on an element, if the element is generic and `Owner` names its generic type, the
  member resolves on the element's closed type, and when that finds nothing the lookup continues with
  the non-generic `Owner` (`XamlContext.cs:96-112`); if the element's type is assignable to `Owner`,
  the instance member of `Owner` (property, then event), then its attachable member; otherwise only an
  attachable member of `Owner`. An unqualified attribute resolves the element type's instance member,
  then its attachable member (`<Grid Row="0"/>`). Two spellings that resolve to one member on one
  object both reach the node stream, and loading reports the duplicate (below). WPF `WpfXamlType.FindMember` resolves routed events of the type or
  its bases as instance members (`WpfXamlType.cs:115-140, 222-280`).
- White-space-only text (`XamlPullParser.Logic_IsDiscardableWhitespace`, `XamlPullParser.cs:1150-1238`;
  `XamlScanner` never reports such text before the first content when `xml:space` is `default`). The first
  matching row decides:

  | Where the text is | Kept when |
  | --- | --- |
  | In an unknown member, `x:_UnknownContent` included | Always |
  | In open items or another collection directive | The collection type is white-space significant |
  | Before a non-empty object element that declares no namespace | The open member, else the content property, else the object itself has a white-space significant collection type |
  | Before an end tag, preserved, in a property element | No object came before it in that element |
  | Before an end tag, preserved, on a type with a content property | That property has the type `x:String` or a white-space significant collection type; whether it is already set does not matter |
  | Before an end tag, preserved, on a type without a content property | The type converts from text and no member has forced its constructor |
  | Anywhere else | Never |

  Kept text is then trimmed as any other text (`Logic_ApplyFinalTextTrimming`, `:940-980`): at the end
  before an end tag, a property element or an element that trims; at the start when no object came before
  it in the member or the object before it trims. The reader therefore needs, when it flushes text, the
  kind of the next XML event with its resolved type, the previous child of the open member (set at an end
  object, cleared at an end member) and the inherited `xml:space`.
- Text admission (`XamlPullParser.CanAcceptString`): `SchemaContext::member_accepts_string` is true
  when the member's converter is the built-in string or object converter, or its type is a collection
  of `x:String` or `x:Object` items. The schema answers it because the built-in converters are private
  to it. The reader does not use `member_rule`, which belongs to the validating writers.
- Initialization text (2F22, `XamlPullParser`): if no string-accepting content member applies,
  nothing has forced construction and the type has a type converter, the reader emits the normalized
  text, or the `xml:space`-preserved text, as `x:_Initialization`. `<T></T>` with no content, a type
  converter and no zero-parameter constructor gets `x:_Initialization` `""`; `<T/>` does not, and
  neither does a type without a converter, as `XamlPullParser` emits it only when `!hasContent &&
  hasTypeConverter && !isConstructable` (`XamlPullParser.cs:306-316`, 3F5). Primitive value types
  register zero-parameter constructors.
- Content and XML events (2F24, `XamlPullParser`, `XamlScanner`, `XamlText`): any attribute on a
  property element or directive element is an error, as is a property element at the root or nested
  directly in another property element. Content on a type with no content property, collection or
  eligible `x:_Initialization`, an unknown type included, goes into `x:_UnknownContent`, and loading
  reports it (below). XML declarations, comments and
  processing instructions are ignored without splitting a text run; CDATA joins the text. `XamlText.Paste`
  gets one piece of text at a time and drops one that is only white space beside another, so
  `a<!-- --> <Run/>` gives `"a"`. MAUI skips such pieces too (`XamlParser.cs:139, 207`), and XamlX keeps the
  space.
- Writer white space in the mode `RoundTrip` (F32, 2F42, D26): attribute syntax only where rereading preserves
  member order; indentation only where the reader discards it, never in white-space significant
  collections, preserved scopes or mixed content; string content written inline;
  `xml:space="preserve"` only where element text needs it; a carriage return as a character
  reference. Text reader → text writer → text reader yields an equal node stream for every stream the
  writer accepts, except for an `xml:space` directive and namespace declarations the writer added and
  the order of declarations on one element; positional-parameter expansion is a transformation, not
  a round trip (3F1). A value whose element text would be discarded on rereading
  (whitespace-only text in a non-string content member) or would conflict with an explicit
  `xml:space="default"` stays an attribute. Where `XamlXmlWriter` throws
  `CannotWriteXmlSpacePreserveOnMember` and `WhiteSpaceInCollection`, the object element gets
  `xml:space="preserve"`; only the mode `SystemXaml` reports those errors.
- Nesting depth (Owner, 2026-12-01, F33): the text reader takes `max_depth`, default 512 as
  `XamlPullParser.MaxXamlNestingDepth`, carried by `LoadSettings` for `parse`; deeper elements are a
  diagnostic. The check runs after compatibility filtering, so `max_depth` counts surviving object
  elements; XML well-formedness still applies inside discarded subtrees (2F55). The reader, object writer and object reader use explicit stacks, so tests raise the
  limit to show 100 000 levels are stack-safe on all four targets.
- Unknown names (Owner, 2026-12-01; this replaces the former deliberate difference 18): the reader
  reports no unknown type, member or directive, no duplicate member and no content without a target;
  it emits nodes for them, as `XamlXmlReader` does, and the object writer reports them at load with
  the node's span when one exists. A type name in an element or in braces that resolves to nothing is
  a start object of that name, with its type arguments, in its namespace (`XamlScanner.cs:386-387`,
  `XamlContext.cs:263-288`, `MeScanner.cs:307`); types are keyed by arity, so type arguments on a
  non-generic type name an unknown type. A simple attribute or an unprefixed named argument that names nothing is
  `Member(element type, name)`; an unresolved `Owner.Name` is `Member(Owner, Name)` when the element's type is
  assignable to `Owner` or `Owner` names its generic type, else `Attached(Owner, Name)`
  (`XamlContext.cs:123-138`); a non-dotted attribute in another namespace, or a
  prefixed named argument in any (D13), that names no directive is
  `Directive(namespace, name)` (`XamlContext.cs:203-214`); a directive attribute in a location its
  directive does not allow is `UnknownDirective(namespace, name)` (D8). Content without a target is
  `x:_UnknownContent` (`XamlPullParser.cs:920-931`). The object writer reports an unknown type at its
  start object ("Cannot create unknown type '{0}'.", `XamlObjectWriter.cs:338-342`,
  `Strings.resx:261`), `x:_UnknownContent` at its start member (`TypeHasNoContentProperty`,
  `XamlObjectWriter.cs:590-593`), an unknown member or directive at its start member ("Cannot set
  unknown member '{0}'.", `XamlObjectWriter.cs:594-597`, `Strings.resx:270`), each naming the
  namespace URI, and a second assignment of one member as a duplicate (`XamlDuplicateMemberException`,
  `XamlObjectWriter.cs:1515-1528`). The text writer writes these nodes back by name (D11).
- Failure semantics (F21): reader diagnostics cover malformed XML, markup compatibility and XAML
  syntax (malformed names and type arguments, unbound prefixes, misplaced attributes, property
  elements and directives, and the depth limits). The reader reports the first XML failure; at the
  first XAML error it stops yielding nodes and keeps its diagnostics stable, so a valid prefix may
  already have been yielded. At a compatibility error the reader likewise stops yielding nodes;
  earlier nodes may have been yielded (2F55).
- Owner, 2026-12-01: full markup compatibility in the WPF/System.Xaml profile of
  `XmlCompatibilityReader` (`Shared/System/Windows/Markup/XmlCompatibilityReader.cs`), which
  `XamlXmlReader.Initialize` wraps around its XML reader with `IsXmlNamespaceSupported` as the
  understood-namespace callback. The reader applies it between the XML events of `Milky2018/xml` and
  XAML node production, with a scope stack, not recursion. Conformance to ECMA-376 fifth edition and
  passthrough of application-defined extensions are out of scope (F38). Where the profile diverges
  from ECMA-376 §7.3 and §9.4, the reader follows WPF: `mc:PreserveElements` and
  `mc:PreserveAttributes` are validated but nothing is preserved; `mc:ProcessContent` and the preserve
  lists require the namespace ignorable on the same element; `mc:MustUnderstand` is checked on skipped
  elements; markup compatibility content is never written back.
- Validation and scoping (F39, F40, `XamlScanner`, `XmlCompatibilityReader`): compatibility attributes
  on each encountered start tag are validated before the element is skipped, and descendants of a
  discarded subtree are not. Namespace declarations are emitted only from surviving object elements;
  declarations scoped only to skipped subtrees are discarded. A skipped element uses the nearest
  in-scope `ProcessContent` list for its namespace and, on a match, its child elements and character
  data are processed in its place.
- Wrapper bindings (2F51; `XamlParserContext.FindNamespaceByPrefix`, `XamlParserContext.cs:72-87`:
  "Prefix defs on MarkupCompat Tags have effect but don't appear in the Xml node stream"): bindings on
  removed `ProcessContent` and `AlternateContent` wrappers stay in scope for name resolution in their
  retained content and produce no namespace declaration node. A text value that needs a wrapper-only
  prefix after reading, such as a type name in a member value, is not resolvable by the object
  writer, as in System.Xaml, whose object writer resolves prefixes in text values only from namespace
  nodes (`ObjectWriterContext.FindNamespaceByPrefix`, `ObjectWriterContext.cs:221-237`). The earlier
  wording that such bindings are emitted before the next surviving start object is withdrawn.
- Choice selection (2F52, `XmlCompatibilityReader.HandleChoice`): a `Choice` has an unqualified,
  nonempty `Requires`. Before a choice wins, its prefixes resolve in order up to the first unsupported
  namespace; an undeclared prefix is an error only when reached. After a choice wins, later `Choice`
  and `Fallback` elements are still checked for structure and attributes, but their prefix lists and
  bodies are skipped. Extra visible attributes on `Choice` and `Fallback`, local `xmlns` included, are
  rejected. `Choice` and `Fallback` placement and order apply to the effective children after
  ignorable-content filtering and `ProcessContent` promotion (2F54). Any other element is an error, but an element
  with `mc:Ignorable`, `mc:ProcessContent` or a preserve list gets a scope before WPF asks whether the scope is that
  of an `mc:AlternateContent`, so it stays (.NET 10). An element with `mc:MustUnderstand` alone gets none. The reader
  does the same.
- Understood namespaces: the always-known xmlns, xml, XML Schema instance and markup compatibility
  namespaces (`_predefinedNamespaces`), and every namespace the schema context resolves, as
  `IsXmlNamespaceSupported` asks `XamlSchemaContext.TryGetCompatibleXamlNamespace`. Call: both XAML
  language URIs are understood, because D11 registers both; System.Xaml does not special-case the 2009
  URI. Every CLR-style namespace in the local scope is understood, also when the document writes the scope, because
  .NET resolves a namespace of an assembly that is loaded, whatever types it has.
- Host-understood namespaces (Owner, 2026-12-01): the text reader takes a list of namespace URIs, and
  `LoadSettings` carries it for `parse`, as `XmlCompatibilityReader`'s constructor takes
  `knownNamespaces` (which `XamlXmlReader` itself leaves empty). Each listed URI maps to itself,
  installed before other mappings, as the `XmlCompatibilityReader` constructor does (F26). A listed
  namespace is understood
  exactly as a known namespace is in `XmlCompatibilityReader.IsNamespaceKnown`: it satisfies
  `mc:MustUnderstand` and `mc:Choice` `Requires`, and `ShouldIgnoreNamespace` never ignores it, so
  content in it that the schema context does not register reaches the node stream as unknown types
  and members, which loading reports.
- Behavior and messages follow the source: `mc:Ignorable` scopes over the element and its descendants
  and applies to the declaring element; skipped subtrees are not validated; `mc:ProcessContent` and the
  preserve lists need the namespace ignorable on the same element (`IsIgnorableAtCurrentScope`);
  `mc:PreserveElements` and `mc:PreserveAttributes` are validated and their items ignored, because
  `ShouldPreserveElement` and `ShouldPreserveAttribute` are not implemented; `mc:MustUnderstand` is per
  element and checked on skipped elements; the first `mc:Choice` whose `Requires` prefixes are all
  understood wins, else `mc:Fallback`. Each error is a diagnostic with the range of the attribute or
  element and the counterpart of an `XCR*` message (`XCRUndefinedPrefix`, `XCRMustUnderstandFailed`,
  `XCRChoiceOnlyInAC`, `XCRFallbackOnlyInAC`, `XCRChoiceAfterFallback`, `XCRMultipleFallbackFound`,
  `XCRChoiceNotFound`,
  `XCRInvalidACChild`, `XCRRequiresAttribNotFound`, `XCRInvalidRequiresAttribute`,
  `XCRInvalidAttribInElement`, `XCRNSProcessContentNotIgnorable`, `XCRNSPreserveNotIgnorable`,
  `XCRInvalidFormat`, `XCRDuplicateProcessContent`, `XCRInvalidProcessContent`,
  `XCRUnknownCompatElement`, `XCRUnknownCompatAttrib`). WPF throws at the first; the reader reports it
  and gives no further nodes, as for any error diagnostic.
- Place in the reader (source check of task group 10, .NET 10): compatibility works on the start tags
  after the XML checks and before the XAML rules for members and their order, so ranges are those of the
  document. The mapping of namespaces applies to element names, prefixed attribute names, declaration nodes and
  the prefix lookup of the reader (`XmlCompatibilityReader.LookupNamespace`), so `x:TypeArguments` and the names of
  markup extensions use it too. The XML check for two attributes with one name compares the declared URIs, as
  `XmlTextReader` does before the mapping. Text of removed wrappers, and in `mc:AlternateContent` outside its branches, stays in
  order and joins the text around it, as text beside a comment does.
- Removed root (.NET 10): the first object that is left is the root, and the XAML of the document ends with it.
  `XamlXmlReader` looks ahead to the next object, so errors of markup compatibility before that one are
  reported. The reader also reports XML errors after it, which `XamlXmlReader` does not reach. A document
  without an object, and text before the first one, are errors with the code `missing-root`.
- Lists (.NET 10): `String.Trim` removes the white space of Unicode around a list, and only U+0020 separates its
  entries, so a tab between two prefixes is part of one undeclared prefix. `XmlReader.LookupNamespace` knows `xmlns`.
- Subsumption: `XmlnsCompatibleWithAttribute(old, new)` becomes a schema registration that a namespace
  subsumes an older URI. The reader maps the older URI to the newest one, following chains while each
  replacement resolves (F26, `XamlSchemaContext`); the chain is followed hop by hop, each hop one
  System.Xaml compatibility lookup. Each compatibility lookup checks the declared
  replacement URI; if it does not resolve, the namespace is unsupported and the original URI is not
  retried; an unresolved first hop leaves the original URI and does not satisfy `MustUnderstand`
  (2F53, `XamlSchemaContext.TryGetCompatibleXamlNamespace`). The mapping works as
  `XmlCompatibilityReader.DeclareNamespaceCompatibility` and `MapNewNamespace` do, and namespace
  declaration nodes carry the mapped URI, as `XmlCompatibilityReader` maps `xmlns` attribute values.
  Every hop asks the list of the host first, whose entries map to themselves. A later hop that does
  not resolve ends the chain at the last namespace that does (deliberate difference 34). Whether a namespace
  is understood is a question about the URI that it is read as, so the namespaces of such a chain are not.
  Two newer namespaces for one older one, and cycles, are build conflicts (System.Xaml
  `DuplicateXmlnsCompat`, `XmlnsCompatCycle`).
- Namespace declarations of ignorable and markup compatibility namespaces stay nodes, as `XamlScanner`
  enqueues every `xmlns` attribute; `mc:` attributes and elements and ignored content do not.
- Writing: `XamlXmlWriter` has no markup compatibility code, so ignored content and unchosen
  alternatives are lost on a round trip. The text writer and `save` do the same; the node stream after
  markup compatibility processing is what round trips, where the writer accepts it. Two prefixes that map to one namespace
  follow the rules of the text writer for that case.
- Not adopted: `XamlXmlReaderSettings.SkipXmlCompatibilityProcessing`; no requirement needs raw markup
  compatibility nodes.

### D18. Entry points in the root package: `parse`, `load` and `save` (Call, Owner names)

The root package `moonrockz/xaml` imports `reader` and `writer` and provides, as `XamlServices`:

- `parse(text, schema, settings? : LoadSettings)`: the text reader into the object writer
  (`XamlServices.Parse`). It returns the root object and its name scope, or the reader's diagnostics,
  or the object writer's error. The owner named Parse and Save; `XamlServices.Load(Stream)` and its
  file overloads have no counterpart, because the library takes and returns `String`. `local_scope` and
  the two depth limits of the settings go to the text reader, the settings as a whole to the object writer.
- `load(reader, schema, settings? : LoadSettings)`: any `XamlReader` into the object writer
  (`XamlServices.Load(XamlReader)`), so an object reader copies a graph. A stream with members before
  construction directives fails, as in System.Xaml: the object reader puts members with text before
  `x:Arguments` and `x:_Initialization`, and only text between them moves them back (checked with .NET 10).
  The setting `construction_first` of the object reader puts the construction first.
- `save(value, schema, settings? : SaveSettings) -> String raise XamlWriteError` (F37): applies
  `SaveSettings` to the object reader and returns either a complete XAML string or the error of
  the object reader or the text writer. It is the object reader into the text writer with indentation
  (`XamlServices.Save` writes with `Indent = true` and `OmitXmlDeclaration = true`,
  `XamlServices.cs:131`). Call: two spaces, the `XmlWriterSettings` default. Owner, 2026-12-01: LF
  line breaks on every target, so saved output is portable and identical on wasm, wasm-gc, js and
  native, where .NET's `NewLineChars` default is the platform's line break (deliberate difference 18,
  2F49). Writing uses explicit work stacks. `SaveSettings` holds
  `require_explicit_content_visibility`, the only setting of `XamlObjectReaderSettings` that applies
  (the others concern assemblies, visibility and line information, which have no counterpart), and the
  writer mode (D26).

All three raise the `XamlWriteError` of `transfer`: `ReaderFailed` with the error diagnostics of the
reader, or the error of the writer with its span if there is one. Both writers fail at the first error.
Warnings do not fail a load and are no part of the result; a caller who wants them makes the reader, calls
`load` and asks the reader. A node reader without a root, or one that ends with open nodes, is an error
(`transfer`), where `XamlServices.Load` returns null or completes the graph.

Order of construction (Owner, 2026-12-02, delegated to a reviewer; from the source check of task group 9). `XamlXmlWriter` writes the members with
text, which come before `x:Arguments` and `x:_Initialization`, as attributes, and `NodeStreamSorter` gives
them after the construction, so the text of .NET loads although its nodes do not. The writer mode `RoundTrip`
keeps the order of the nodes with property elements, so that a `Pen` did not load again and a `Point` with
text lost its attached members without an error. `save` therefore reads with `construction_first` in this
mode, and in the order of System.Xaml in the mode `SystemXaml`. The object reader keeps the order of
System.Xaml by default. Alternative: the writer reorders the members; rejected, because it would then write
other nodes than it gets.

The property tests of `save` showed that the order of the other members matters as well. The mode `RoundTrip`
can write members as attributes only in the order in which the reader gives attributes: directives, the
`x:Name` alias, the rest (`PostprocessAttributes`), and an `x:Key` before the text of its object. An empty key
and an empty content text exist only as attributes, so that `save` failed for them behind an object. The setting
therefore gives that order, which also gives attributes instead of property elements for names.
An empty text with such a key is in no document: `<x:String><x:Key>…</x:Key></x:String>` reads as a string
without a text. `save` reports it in the mode `RoundTrip`, and in the mode `SystemXaml` the text does not load,
as with System.Xaml (checked with .NET 10).

Save and reload contract (2F63; `XamlObjectWriter` direct and transitive fix-ups, generated names in
`XamlObjectReader`): `save` reports serialization failures. A successful save can still produce XAML
that fails to load under the chosen `LoadSettings`; an unresolved direct or transitive `x:Arguments`
dependency fails on reload and names the directive and the names. Graph equality keeps authored
alias values and allows an absent alias to receive the name that save generated. Graphs are compared
across object save and reload; node streams only across text reader → text writer → text reader.

What can be reconstructed (checked with .NET 10). The Purpose of `xaml-services` lists when a graph comes back. The
conditions for construction arguments are those of `XamlObjectWriter`: an object with a reference to itself, or with
one to an object around it, is not complete when the arguments are needed, also when it is an earlier item of a list
(`HasUnresolvedChildren`), while the items of an array and keys can have such cycles. The object reader of System.Xaml
goes through members in the order of registration and writes them in the sorted order, so that an argument can refer to an
object that a later member defines. `XamlServices.Save` writes that document and `XamlServices.Parse` rejects it, and so do
`save` and `parse`. The property tests make graphs with these conditions and leave out, for the mode `SystemXaml`, what
`XamlXmlWriter` writes in a form that does not reread: empty texts in elements, texts and characters with white space
in elements, behind `x:Arguments` and in keys, and references to objects with `x:Arguments`, whose `x:Name` is an element.
The graphs also have what System.Xaml takes for granted or rejects when it saves (difference 33): writable containers that a
new object does not have or has with items, entries with a hidden key member, factory methods of other types and of generic
types, and names like the generated ones.

Memory (2F64; measured with MoonBit 0.10.20 in release builds on Windows). A program parsed and dropped a chain of 60
objects in which each one also refers to the one before it. Peak working set after 100, 1000 and 4000 rounds:

| Target | Cyclic graph | The same graph without its cycles, or with the cycles removed before the drop |
| --- | --- | --- |
| native | 20, 47 and 135 MB, about 0.5 KB for each object | 17 MB each time |
| wasm | 59, 66 and 125 MB | 59 MB each time |
| wasm-gc | 66, 82 and 82 MB, and 84 MB after 20 000 rounds | 63, 79 and 79 MB |
| js | 91, 121 and 181 MB, and 181 MB after 20 000 rounds | 71, 119 and 179 MB |

native and wasm count references and have no cycle collector, so a caller there must break the cycles of a graph, as the
README says. A named root that is its own name scope is such a cycle too (161 and 142 MB after 4000 rounds), because its
scope has its name. `NameScope` has no removal of names, so the type has to let its scope go. Loads that fail with
references that still wait, and saves of cyclic graphs and those that fail, leave nothing behind on native and wasm. The
readers and writers therefore hold no cycles of their own. The tests parse and drop such graphs on all targets without
measuring memory, because a limit would depend on the machine.

Alternative: put `parse` in `writer`, which would then import `reader`; rejected to keep the writers
free of XML parsing.

### D19. Type converters and value serializers (Owner, Call mechanism)

Owner, 2026-12-01: first-class type converters compliant with System.ComponentModel `TypeConverter` as
System.Xaml, WPF, MAUI and Avalonia use it. This replaces the implemented `ValueConverter`.

- `TypeConverter` is a record of four functions: `can_convert_from(context?, source type)`,
  `convert_from(context?, value)`, `can_convert_to(context?, destination)` and
  `convert_to(context, value, destination)`, where the destination is text or a markup extension
  (System.Xaml asks `CanConvertTo(typeof(string))` and `CanConvertTo(typeof(MarkupExtension))`).
  Loading and saving always pass a context. `convert_from` also accepts an absent context, which
  `add-property-paths` uses for typed indexer arguments, as WPF's `PropertyPath` converts them with
  `tc.ConvertFromString(null, CultureInfo.InvariantCulture, param)` (`PropertyPath.cs:777-781`); the
  built-in converters other than the `TypeValue` converter need no context, and a converter that
  needs a service raises, which
  surfaces as a conversion error. There
  is no culture argument: System.Xaml always passes `TypeConverterHelper.InvariantEnglishUS`, which is
  `CultureInfo.InvariantCulture` (`ClrObjectRuntime.CreateObjectWithTypeConverter`,
  `XamlObjectReader.ConvertToValue`), so converters are invariant by contract (Call).
- `ValueSerializer` is `can_convert_to_string`, `convert_to_string`, `can_convert_from_string` and
  `convert_from_string`, with the context. System.Xaml uses it only when saving; `XamlObjectWriter`
  never calls `ConvertFromString`, so loading does not either.
- Lookup follows `XamlMember.LookupTypeConverter` (the member's, attached members included, else the
  value type's) and `XamlType.LookupTypeConverter` (the type's, else the nearest base type's unless it
  is `Object`, else the enumeration converter, else `BuiltInValueConverter`, else for `Nullable<T>` the
  converter of `T`). Value serializers (2F50, `XamlType.LookupValueSerializer`): member, type, base
  types, the built-in one for the exact type, then the underlying type's serializer for a nullable
  value.
- Built-ins: the language primitives with invariant .NET rules, `String` and `Object` pass through,
  the type-value type `TypeValue` (D8, 2F9) through `resolve_type` and `lookup_prefix`
  (`TypeTypeConverter`), enumerations, nullable values through the underlying type. Registrations
  expose capability checks and conversions in both directions, and saving uses the output operations
  (F54).
- Enumerations register their backing width and signedness, named values and a flags marker (F50,
  2F45): one in-range decimal integer, or a comma-separated list of names, trimmed and combined with
  bitwise OR. A numeric entry inside a list is an error: .NET `EnumConverter.ConvertFrom` parses each
  item with `Enum.Parse` and so accepts `Left, 2` (`EnumConverter.cs:90-98`), but MAUI calls
  `Enum.Parse` on the whole string, which requires every list item to be a name
  (`TypeConversionExtensions.cs:182-183`, `Enum.cs:935-938, 1043-1110`), and XamlX `TryGetEnumValue`
  parses the whole text as a number, else (flags only) requires every item to be a field name
  (`TypeSystemHelpers.cs:61-103`); MAUI and Avalonia agree against WPF. This reverses the earlier
  acceptance of numbers in lists (F50). Name lists are accepted on non-flags enumerations, as WPF and
  MAUI do, where Avalonia alone rejects them. The unsigned 64-bit limit is tested on all targets. On
  save an unnamed value of a non-flags enumeration is rejected and flags are formatted as
  `Enum.Format` does. Owner, 2026-12-01: names match case exactly, because MAUI (`Enum.Parse`,
  `IConverterOptions.IgnoreCase` false by default) and Avalonia agree against WPF. This differs from
  WPF and System.Xaml, whose `EnumConverter` ignores case, so a WPF document that writes `center` for
  `Center` does not load.
- Avalonia converts with a static `Parse(string)` method before a type-level converter
  (`XamlTransformHelpers.TryConvertValue`). MoonBit has no reflection, so a type registers a parse
  function. For text input a member converter wins; otherwise a registered parse function, then the
  type converter; the save round-trip check uses the same selection (F51, 2F50, XamlX conversion
  order). A converter registered on the same type stays available for output and for other source
  types. Conversion errors name the member or type, the input and the error, with the span when
  available.
- Loading (F48, `XamlObjectWriter` value path, `ClrObjectRuntime`): for a raw value node, conversion is
  considered for strings and for non-null values that are not directly assignable, with the selected
  converter if it accepts the source type, member converters on `x:String` and `x:Object` members
  included; the built-in String and Object converters pass values through; assignability is checked
  before setting. It converts member values, `x:_Initialization` text, positional arguments given as
  text, `x:Key` with the dictionary key type, and aliased directives. Completed object elements and
  ordinary markup extension results are assigned without member conversion (`Logic_ProvideValue`).
  Failures are `TypeConverterFailed` ("Failed to create a '{0}' from the text '{1}'.") with the member,
  the text and the source range.
- Saving (F49, 2F50, `XamlObjectReader.GetPropertyValueInfoInternal`): member strings are written
  directly and null takes the `x:Null` path. For other values both the member converter and the actual
  value type's converter are checked: the value serializer when it can convert to text and the
  converter can convert from text; then the converter's markup extension; then round-trippable text;
  otherwise the runtime-object path writes `x:_Initialization` text inside an element of the runtime
  type, else an object element. A member declared with `TypeValue` uses its type-name converter and
  the `x:Object` fallback emits `x:Type`; both keep generic arguments and the document's prefixes. If writing
  a member value or dictionary key as text would discard attached properties, saving fails and names
  them (`ThrowIfPropertiesAreAttached`).
  An object that is written as text is not in the `ReferenceTable`, so that `XamlServices.Save` overflows the
  stack when its attached properties have it again (checked with .NET 10). Here this is an error.
- `XamlSetTypeConverterAttribute` interception is deferred (Owner, 2026-12-01, F53) with WPF styling
  and triggers, which are out of scope: `Setter`, `Trigger` and `Condition` carry it (dotnet/wpf
  `Setter.cs:15`, `Trigger.cs:15`, `Condition.cs:15`, 3F8). A framework preset change adds it.

### D20. Object reader (Owner, Call mechanism)

Owner, 2026-12-01: `XamlServices.Save` style saving is in the first release. The object reader lives
in `moonrockz/xaml/reader` (Call: it is a `XamlReader`, as the text reader is) and implements the same
pull-reader trait, with no line information.

- Like `XamlObjectReader`, it builds the whole markup description before the first `read()`, because
  names of shared objects must be known when the first occurrence is written. The walk uses an
  explicit work stack. Release builds read 100 000 objects in a collection in 0.3 s on wasm-gc, 0.5 s on js,
  1.3 s on native and 1.1 s on wasm, and 100 000 objects nested in members in 0.8 s, 0.8 s, 2.2 s and 1.9 s (task
  8.8).
  The nodes of 5000 random graphs with shared objects, cycles, names, name scopes, containers and constructor
  arguments are those of `XamlObjectReader` on .NET 10, with the same errors, except for 47 with an extension
  that it writes as a dangling reference (D23) and one that the reference check rejects (D24).
- Namespace declarations come first, before the root, as `GetSortedNamespaceNodes` emits them: the
  registered preferred prefix, `x` for the XAML language namespace, `p`, `p1`, `p2` and so on, and the
  empty prefix for the root type's namespace (`ReserveDefaultPrefixForRootObject`), or for the first other
  namespace when the root is in the XAML language namespace (`FindPrefix`). A CLR-style
  namespace without a preferred prefix (2F61, `XamlSchemaContext.GetPrefixForClrNs`) gets `local`
  without a scope; with a scope, the lowercased initials of its segments (`cc` for
  `Company.Controls`), `p` if that is `x` or `xml`, `local` if empty; collisions add a number. It is `p`
  also for `xmlns` and for what is no prefix, such as `2s` for `2D.Shapes` (difference 33). Root
  declarations are written in ascending prefix order: `GetSortedNamespaceNodes` sorts them in "reverse
  alphabetical order of prefixes" and the reader pushes them on a stack (`XamlObjectReader.cs:79-101,
  2544-2573`, checked with .NET 10; 3F6 read the sort alone and had them descending),
  but by ordinal comparison where `CompareByValue` uses the invariant culture (difference 22);
  `x` is kept for a root in the XAML language namespace. This is checked in task 8.1.
- Members written (`GetXamlSerializableProperties`, `CanPropertyXamlRoundtrip`): readable and writable
  members, and read-only members whose type is a collection or dictionary (written as a get object,
  left out when empty); not events, write-only members, other read-only members, `Hidden` members, or
  members already used as constructor arguments (`PropertyUsedInMethodSignature`). A getter-only
  member writes the contents of its existing container; the container's identity is outside the
  round-trip guarantee, and its items take part in reference tracking (2F57, `XamlObjectReader`
  writes getter-only containers inline without registering them).
- Order (`PropertySorterForXmlSyntax`, then `ReorderPropertiesWithDO` for `DependsOn`):
  `x:FactoryMethod`, attributable markup extensions, text values, `x:_Initialization`, `x:Arguments`,
  the rest, directives first, ordinal names, the content member last; `x:Key` takes part in this
  sorting as a directive. For attributable markup extensions, positional parameters sort first, then
  dependency ordering applies (F55). Members are sorted with the XML or curly comparator, then
  dependents are taken out, ordered by a depth-first walk and put back (2F60): at the end of the leading
  attributable members when they are attributable and depend on those only, else at the end, behind the
  content member too (`XamlObjectReader.cs:1032-1140`). The walk has no check for cycles ("if it is
  desired to detect cycles, this is the place", `:3140-3180`), and neither has this reader. Call: a stable sort; System.Xaml uses
  `List.Sort`, which is not stable, but the ordinal name tie-break leaves no equal keys.
- Content in text form (2F5; `XamlObjectReader.IsPropertyContent`,
  `XamlXmlWriter.TryContentPropertyInTryAttributesState`): atomic text counts as implicit content only
  when `x:String` is assignable to the content member's type. The text writer writes a content
  member's objects and nonempty string-assignable text as element content, and uses an attribute only
  for `""` or a value whose type does not accept strings. Implicit directives (`x:_Items`,
  `x:_Initialization`, `x:_PositionalParameters`) and collection directives are never attributes.
- Collections and dictionaries are enumerated with the registered enumerators (System.Xaml uses
  `IEnumerable` and `IDictionaryEnumerator` through `XamlTypeInvoker.GetItems`). An equal key is left
  out only when its alias passes the round-trip member check (`ShouldOmitKey`) and the document has the value
  of the alias or it is the default. `ShouldOmitKey` does not ask whether the alias is written, so `XamlServices.Save` loses
  the key of an entry whose alias is hidden or has a check that answers false (difference 33, checked with .NET
  10). The alias value is the one that saving writes, so a save reader that gives another value or none keeps the
  key (Call; System.Xaml has no save readers). An explicit non-null
  key whose runtime type differs from the declared key type is an object node; otherwise the key
  type's text rules apply (F55, 2F60). A container in a writable member always has its start object (Owner,
  2026-12-02, delegated to a reviewer). `XamlObjectReader` leaves it out when it has the type of the member and nothing
  but items, the first of which is no markup extension (`RemoveObjectNodesForCollectionOrDictionary`). It does not ask
  what a new object has in the member: for one that starts as null it writes a document that fails with "Collection
  property is null", and for one that starts with items the load adds to them; and an item that the member takes is
  read as its value (difference 33, checked with .NET 10). In .NET a `List<T>` hides this, because it is written with its
  `Capacity`. Only a new object could tell whether the items are enough, and `save` calls no constructor: a
  constructor can have side effects, and on native and wasm an object with a hosted dependency object is never freed, so
  that each `save` would leak one. .NET 10 loads the longer form in all these cases. Content wrappers are out of scope for
  this release (F31).
- Null is `x:Null`. A type value in a member declared with `TypeValue` is `prefix:Name` text, and
  `x:Type` only in an `x:Object` position (2F9). An `XamlArray` keeps its declared item type; a plain
  list uses the nearest common base of its non-null items, else `x:Object`, also when that base takes no
  null and there is one among the items (deliberate difference 11, 2F65). Save emits `Type` as
  QName text and nonempty items as `Items`, get object, `x:_Items` (F7). System.Xaml never writes
  `x:Static`; neither does this reader.
- Markup extension construction (F55, 2F60): with a descriptor, positional parameters, then
  zero-arity construction, then object arguments; without one, zero-argument construction, then
  positional syntax, then `x:Arguments`. The descriptor's target, arity and assignability are validated. System.Xaml's
  completeness exceptions for names and attached values are kept.
- Attached members come from the registered attached member store (System.Xaml
  `AttachablePropertyServices` and `IAttachedPropertyStore`); an entry that does not resolve is
  `ObjectReaderAttachedPropertyNotFound` (2F62, `XamlObjectReader.cs:1881-1886`). An entry is written
  only when its member passes the ordinary eligibility rule of "Members written" first:
  `CanPropertyXamlRoundtrip` requires a non-event member that is read-visible and either
  write-visible or of a type usable as read-only (`XamlObjectReader.cs:1888, 2321-2325`), so
  `AttachedEvent` entries and getter-only entries of other types are skipped. Then
  `ForAttachedProperty` skips hidden members and applies `ShouldWriteProperty`
  (`XamlObjectReader.cs:356-364`), so default values and should-serialize checks apply (3X1). Type- and
  member-level `XamlDeferringLoader.Save` is out of scope.

### D21. Default values and should-serialize checks (Owner)

Owner, 2026-12-01, following `ShouldWriteProperty` (F6, 2F59; `XamlObjectReader.cs:918-951`): after
eligibility filtering, a writable member with a registered default is written exactly when its value
differs from the default; otherwise a should-serialize check decides when registered
(`XamlMemberInvoker.ShouldSerializeValue`); otherwise a writable member is written and a read-only
one is written unless explicit content visibility is required (`require_explicit_content_visibility`)
and absent. The setting is consulted only when neither the default nor the check decides
(`XamlObjectReader.cs:918-951`), so a check that answers false leaves a read-only container out with
or without the setting (3X1). Empty getter-only containers are omitted; written nulls are `x:Null`. A check that raises
is `ShouldSerializeFailed`. Default values compare with `XamlValue` equality.

Save readers (Call, requested by `add-xaml-dependency-integration`, Owner decision 4 there): a member
or attached member may register `save_reader? : (@nodes.XamlObject) -> @nodes.XamlValue? raise`
beside `getter?`, read back with `XamlMember::save_reader()`. When present, the object reader takes
the value it compares with the default and writes from the save reader, and `None` (unset) leaves the
member out. The getter stays the one that loading uses for get objects and that the emptiness test of
a getter-only container reads. Without a save reader, saving reads the getter as before for an
instance member. For an attached-store entry without a save reader it follows System.Xaml, whose
two reads differ: `XamlObjectReader` emits the store's value, passing `ap.Value` to
`MemberMarkupInfo.ForAttachedProperty` (`src/XamlObjectReader.cs:1893`, children built from that
value at `:371`), while `ShouldWriteProperty` compares the default with
`context.Runtime.GetValue(source, property)`, the getter (`:364, 918-929`). Eligibility
("Members written") still requires the getter, so a save reader without a getter fails `build()`. System.Xaml has one getter for both; the option exists
so that a dependency-property mapping can load through the effective value and save the local value,
as WPF's `ElementMarkupObject` writes `DO.ReadLocalValue(DP)` (`ElementMarkupObject.cs:777-819`). A
save reader that raises is a save error naming the type and the member.
`add-xaml-dependency-integration` registers no foundation default for dependency-property mappings, so
its should-serialize check decides for them.

### D22. Values as text (Owner)

Owner, 2026-12-01: simple values become attribute text through value serializers and type converters
(D19). An object that has text in an object position is written as `x:_Initialization` text, as
`ForObject` does. Whether the text becomes an attribute, element text or a property element is the
text writer's choice, as in `XamlXmlWriter` (`InRecordTryAttributes`, `TryCurlyForm`), including the
`{}` escape; content members follow the text-form rule of D20 (2F5).

### D23. Construction of immutable objects on save (Owner)

Owner, 2026-12-01, following `AddRecordConstructionMembers`: a type with a constructor of arity zero
is written with members; else its instance descriptor gives `x:Arguments`, and `x:FactoryMethod` when
it names a factory method (written `Method`, or `prefix:Type.Method` when declared on another type, as
`AddFactoryMethodAndValidateArguments`); else the constructor whose parameter count equals the number
of constructor-argument members and whose names and types match them. Arguments are objects, never
attribute text. Incomplete descriptors keep the remaining members. Errors are the counterparts of
`ObjectReaderNoDefaultConstructor`, `ObjectReaderNoMatchingConstructor`,
`ObjectReaderInstanceDescriptorIncompatibleArguments`, `...IncompatibleArgumentTypes` and
`...InvalidMethod`. A descriptor gives the type and name of a factory method, as `MemberInfo` does.
`descriptor_constructor` selects the constructor or the overload of the factory method by the arguments,
which must fit without widening, because MoonBit has no `ConstructorInfo`. Markup extension objects use the same rules with `x:_PositionalParameters`
(`TryAddPositionalParameters`).

The order of work is that of `XamlObjectReader` with these differences, each where it writes a document
that cannot be loaded or loses a value (checked with .NET 10):

- When an argument cannot be a positional parameter, the arguments before it are described again or kept
  for `x:Arguments`. `XamlObjectReader` keeps its reference table and writes `x:Reference` to an extension
  that is not in the document.
- A factory method has no positional parameters, because they select a constructor. `XamlObjectReader`
  writes both.
- An `x:Name` alias that the constructor takes names the object. `XamlObjectReader` generates another name.
- A constructor that takes the constructor-argument members does not make the object complete, because the
  count that `GetConstructorInfo` compares includes read-only members.
- A factory method of another generic type is an error. `XamlObjectReader` writes `Palette(x:String).Make`, and
  `XamlObjectWriter` fails with an internal error for it, because `XamlPropertyName.Parse` takes no type arguments, and
  without them it does not find the type. No other form names such a method (Call; loading could accept the
  type arguments instead, beyond System.Xaml).

A constructor argument comes from the save reader of its member when that has a value, and else from the
getter. Null for a parameter whose converter writes text is the positional parameter `""`, as in
System.Xaml, which a string parameter does not read as null. Members with text come before `x:Arguments`, so
such a stream loads only through its text, where the text reader gives the construction first
(`LateConstructionDirective`), or with `construction_first` (D18). The built-in extensions have getters and, for `x:Type` and `x:Static`,
instance descriptors as in System.Xaml, so that a converter can give them.

The text writer expands positional parameters in element syntax
(`ExpandPositionalParameters`, `XamlXmlWriter`) only when the type has a zero-argument constructor, as
many members with a constructor argument as there are parameters (`XamlXmlWriter.cs:1915-1955`), and
there is a unique constructor of that count whose parameters all map by constructor-argument name and
type to writable members (`x:Type` count 1 maps to `Type`); otherwise it reports an error naming the
type and the failed condition (F36, 2F47). Expansion is a save transformation outside the exact
node-stream round trip.

### D24. Shared references and cycles (Owner)

Owner, 2026-12-01, following `ObjectMarkupInfo.ForObject` and `ReferenceTable`:

- An object is recorded before its members are read, so a second encounter, on any path including a
  cycle, becomes an `x:Reference` whose positional parameter is the object's name.
- The name (F4, `XamlObjectReader`): a nonempty `x:Name` alias value whose serialized form is one
  string is reused (it must be a string, `ObjectReaderXamlNamePropertyMustBeString`); null and empty
  aliases count as absent. Else `__ReferenceID` and a counter from 0 per save
  (`SerializerContext.AllocateIdentifier`), written as the `x:Name` directive. Names are generated for
  reference targets and for name requests made through the save context; other objects, the root
  included, get none.
- A generated name is never one that an object of the graph has (Owner, 2026-12-02, delegated to a reviewer). Loading a document with generated names
  gives them to the `x:Name` aliases, so a graph that was saved, loaded and changed can have `__ReferenceID0` already, and
  `XamlObjectReader` then fails with `ObjectReaderXamlNamedElementAlreadyRegistered` (checked with .NET 10). When such a
  name comes after the generated one, which can be in the text of a converter by then, the object reader
  reads the graph again and skips the names that it knows now. Without such names there is one pass and the
  numbers are those of System.Xaml.
- Identity is the object key's identity comparison (D8); keys with a value equality make values,
  which are never shared, as .NET value types and text values are not. Objects written with
  `x:_Initialization` and arrays are not recorded either (`ForTypeConverted`, `ForArray`); markup extension
  objects are (checked with .NET 10). Owner, 2026-12-01 (F5): the
  identity table indexes by (key, hash) when the key registers a hash, and falls back to a linear
  search per key. Reading a collection of 100 000 objects without members takes with a hash 0.34 s on
  wasm-gc, 0.30 s on js, 0.53 s on native and 0.70 s on wasm, and without one 102 s, 175 s, 221 s and 492 s
  (release builds, task 8.6), so a key for many objects needs a hash.
- Scopes (F3, `ReferenceTable(parent)`, whose `Find` searches the current scope and its parents): each
  name scope has its own reference table chained to the enclosing one. A second encounter becomes
  `x:Reference` only when the first definition is in the current table or an enclosing one;
  otherwise the object is written again in that sibling scope. Scope bodies are deferred as in
  System.Xaml, but the alias of the scope object is read before, so that a reference to it uses that name;
  `XamlObjectReader` generates one and then writes both, which fails to load (checked with .NET 10).
  A non-root scope object's own name registers in the enclosing scope, matching `XamlObjectWriter`, where
  `EnsureNoDuplicateNames` checks it among the names inside. Scopes are types with scope operations only
  (D15). A duplicate existing name in one scope is
  `ObjectReaderXamlNamedElementAlreadyRegistered`.
- Shadowing (2F58; Owner, 2026-12-01): a reference is representable when its emitted name resolves
  to the intended object at the reference site, following the object writer's scopes; `save` checks
  every written `x:Reference` and fails on one that a nearer scope's name shadows. The error names the
  reference (its name and the path of the member that holds it), the intended object's path and the
  shadowing name scope (the type and path of the object that owns it), where a path is the member
  names and zero-based item indexes from the root, such as `Children[1].Content`. A reference is checked twice:
  against all names of the document, and against those that the writer has at that place. `ResolveName` takes a
  complete object of an enclosing scope at once, before its own scope gets the name, so an inner object that
  comes after a reference to it can lose to an outer one. A complete object means here one whose element has ended,
  also when it still waits for a reference, so that a few graphs that would load are rejected. Duplicate checks
  follow the object writer's registration scopes. System.Xaml checks only duplicate names within one
  scope (`XamlObjectReader.cs:1776-1782`), and its `ReferenceTable.Find` searches enclosing scopes
  without a shadowing check (`XamlObjectReader.cs:2424-2458`) (deliberate difference 19).
- The first full occurrence is first in traversal order, so after sorting a reference may come before
  the definition in the document; loading resolves it as a forward reference (D15). A cycle through
  constructor arguments is written and then fails to load (`ForwardRefDirectives`), as in System.Xaml;
  the round-trip guarantee covers only graphs whose saved representation the object writer can
  reconstruct (F2).

### D25. Initialization callbacks (Owner, checked against source)

Owner, 2026-12-01: `ISupportInitialize` belongs here. A type registers `begin_init` and `end_init`
callbacks, inherited by derived types, as the interface is. The object writer calls them where
`XamlObjectWriter` calls `Runtime.InitializationGuard` (dotnet/wpf `main`,
`InfosetObjects/XamlObjectWriter.cs`, read 2026-12-01):

- Begin: in `Logic_CreateAndAssignToParentStart` right after creation, before a usable-during-
  initialization object is assigned to its parent (`Logic_BeginInit`, then
  `Logic_DoAssignmentToParentStart`), and for a caller-supplied root instance when it is taken.
  Objects that a get object retrieves are not created, so they get neither callback; objects created
  from initialization text skip begin (2F32).
- End: in `WriteEndObject`, after a bottom-up object is assigned to its parent and after pending
  collection adds (`Logic_DoAssignmentToParentProperty`, then `ExecutePendingAdds`, then
  `Logic_EndInit`), and for a markup extension before `ProvideValue`.
- Delayed end: an object with unresolved children (forward references in it or below it) gets its end
  callback when the fix-ups complete (`CompleteDeferredInitialization`), at the latest in
  `CompleteNameReferences` at the end of the load. Usable-during-initialization assignment is
  suppressed inside dictionaries (`Logic_DoAssignmentToParentStart`, `inDictionary`), because the key
  can come later.
- Order (F44, `XamlObjectWriter` end object, root evaluation and end-of-load fix-ups): begin runs
  before any early assignment. Dictionary items wait for their keys, and extensions wait for
  evaluation. An extension is evaluated after its pending child values resolve and after its end
  callback; its result is assigned at the destination or returned as the root value. End runs after
  pending adds and successful fix-ups. Unresolved references are reported before initialization
  completes.

### D26. How the text writer chooses a form (Call)

`XamlXmlWriter` is a state machine that writes while nodes arrive. Its output is the reference for the
form of each node. The source check before task group 5 found streams of the reader that it writes in a
form that does not reread. The writer here therefore keeps the nodes and writes the document when the root
object ends or at `close()`. It then knows the members that follow, the next tag after a text and every
prefix in use. Errors that depend on later nodes carry the index and the span of the node they name.

Forms of `XamlXmlWriter` (`XamlXmlWriter.cs:1066-1209, 1589-1763`), which the mode `SystemXaml` writes:

| Member | Form |
| --- | --- |
| `x:_PositionalParameters` | Expanded into the members that its parameters map to (`ExpandPositionalParameters`) |
| Other implicit directive | Its values as element content, with no tag |
| Collection directive, such as `x:Arguments` | Directive element |
| Content member with objects | Element content |
| Content member with text, `x:String` assignable to its type | Element content; `""` is an attribute if one is possible, else empty element content |
| Content member with other text | Attribute if one is possible, else property element |
| Other member with one text value | Attribute if one is possible, else property element |
| Other member with one markup extension | Curly text in an attribute if both are possible, else property element |
| Member with a get object, an object or several values | Property element |
| Member without values | Error: no state accepts the end member |

- An attribute is possible until the first member in element form. A namespace declaration before the
  value and a second value or object also rule it out, and so does, for an attached member or a directive,
  a prefix that is missing or shadowed (`:1140-1153`).
- Curly text allows positional parameters first, then members with one text value or one extension each.
  A namespace declaration, a get object, another implicit directive, a collection directive, a nested type
  that is not a markup extension, an outer type that is generic or not a markup extension (`:1612-1617`),
  or a name without a prefix in scope rules it out for the whole attribute (`XamlMarkupExtensionWriter`).
  The nodes are then written in element syntax.
- A get object has no tag of its own.

The mode `RoundTrip` starts from the same forms. Where they would reread as other nodes, the round trip
that `AGENTS.md` requires decides (difference 27):

- The start tag. In a stream of the reader, the members that were attributes come before the members that
  were elements, except that construction directives come first in either form (D17). A start tag can
  therefore always hold again what it held. Two rules follow from that:
  - A construction directive in element form does not end the attributes. `XamlXmlWriter` writes property
    elements after it, and for `<x:String x:Name="s">a</x:String>` an `<x:Name>` element that no reader
    accepts.
  - Some members reread as the same nodes only as attributes: a directive that is allowed only there, an
    empty text, an extension with positional parameters at any depth, and an `x:Key` that makes a markup
    extension an entry instead of the value of a writable dictionary member. The writer finds the last such
    member of the object. If every member before it can be an attribute, all of them are. So
    `<Button Content="OK" Tag="{local:Echo a}"/>` is written as it was, and
    `<Button Content="OK" Width="3"/>` as `XamlXmlWriter` writes it, with `OK` as element text.
- Member order: rereading gives construction directives, other directives, the `x:Name` alias and then
  other attributes. A member that would move is a property element.
- Curly text also takes a content member, a generic extension and an object of any other type when the
  attribute is needed, because the reader accepts all of them. `XamlXmlWriter` expands positional
  parameters there, which needs a zero-parameter constructor.
- The reader moves the element of an `x:Key` behind the attributes, unless the element of a construction
  directive comes before it. The writer uses that for a key behind members that are attributes. A key before
  them needs the form that keeps it there, also when the only attribute is `xml:space` that the writer adds or
  a directive that can move, and the writer fails when there is none.
- How the key of an object, its namespace declarations and an empty element tag are written can change
  what the content around the object is read as: an entry or a value, and white space or nothing. The
  content decides these three for the objects in it.
- Prefixes: `XamlXmlWriter` declares a missing prefix on a property element, which the reader rejects
  (D8), and a new one when the nearest declaration is shadowed and an outer one is visible. The writer
  declares it on the object element and reuses the outer one. A missing prefix does not rule out an
  attribute or curly text.
- White space: the writer adds `xml:space="preserve"` to the object element when the reader's
  normalization would change a text in it, in property elements, later items and text beside trimming
  elements too. `XamlXmlWriter.HasSignificantWhitespace` does not look at trimming elements, and
  `XamlXmlWriter` fails for property elements and later items. Descendants keep their text in the preserved
  scope, because the writer adds no indentation there. An initialization text of white space goes behind the
  element of an `x:Key`, before which it would be dropped. With an attribute, which the writer adds if there is
  none, the reader still gives the text first. It gives the key after every attribute, so this is no form for a
  member that comes after the key.
- Curly arguments are quoted for registered brackets and a leading `{` as well (D13).
- The writer fails for a spelling that names another member, for a get object that would be assigned, for
  an empty text value that cannot be an attribute and for a second text value in a row. `XamlXmlWriter`
  fails only for the last.

Owner, 2026-12-02: this is a setting. `XamlTextWriter` takes `mode : WriterMode`, and `SaveSettings`
carries it for `save`:

- `RoundTrip`, the default: the rules above. `AGENTS.md` requires the round trip, and a caller who saves a
  document does not lose data without an error.
- `SystemXaml`: the output and the errors of `XamlXmlWriter`, for callers who compare with .NET output or
  prefer its result to an error. Differences 15 and 27 do not apply. It is one switch and not one for each
  case, because the reference is one implementation. A missing prefix is declared where `XamlXmlWriter`
  declares it, a directive with only the empty prefix in scope is written without one, the `Extension`
  suffix is always dropped, curly arguments are quoted only for its fixed set of characters, and white
  space follows `HasSignificantWhitespace` and `isFirstElementOfWhitespaceSignificantCollection`. One defect
  is not copied: `InMember.WriteValue` writes a first item with a leading space twice
  (`XamlXmlWriter.cs:1293-1310`). Such an item gets `xml:space="preserve"` and is written once. Nor does
  it drop a text with a trailing space before an object with namespace declarations (`:1471-1475`).
  `x:TypeArguments` is always an attribute, as "Generic type names" requires, and a namespace that it needs
  is declared on the object element (Owner, 2026-12-02, delegated to a reviewer). `XamlXmlWriter` writes an `x:TypeArguments` element when a prefix is
  missing (`WriteUndefinedNamespaces`), which its reader gives as a member of a type without arguments.
  A text that needs `xml:space="preserve"` is an error when its element already has content or an
  `xml:space`, because `XmlWriter` refuses the attribute there. So the mode cannot write a text with such
  white space under an `xml:space` of its own.

Shared by both modes: the checks of payloads, characters, NCNames, namespace conflicts, cardinality,
duplicate members and get objects on other members than containers; LF line breaks, ordinal prefix order,
indentation and the commit at `close()`; and no XML declaration. The writer rules in D11, D13 and D17 that
keep names, arguments or text the same on rereading are for `RoundTrip`. `WriterMode` can get more cases
later. The modes differ only in the choice of forms, so the writer keeps one traversal and one serializer.

The lookups that decide what a spelling names are those of the text reader (`Names` in
`pkgs/xaml/src/internal/syntax/names.mbt`), and so are white-space admission and normalization. Reader and
writer share that internal package, so the writer uses the same code and not a copy.

Names that resolve to nothing and `x:_UnknownContent` hold several values, because the reader gives them so
for `<Slider>a<Label/>b</Slider>` and `XamlXmlWriter` writes them. Loading reports the unknown name first.

## Deliberate differences

Differences 1 to 14 are forced by MoonBit. The package READMEs repeat them all. The second review
(2026-12-01) removed the former difference 14 (closing a writer with open frames was an error; Owner,
2F-OD2: `close()` now completes open frames as System.Xaml does) and renumbered the list. The owner's
decisions of 2026-12-01 then removed the former differences 18 (unknown and duplicate members
reported by the reader), 19 (several prefixes for one URI on one element) and 22 (`x:Code` only as an
element), which now follow System.Xaml (D17, D11, D8); relabelled the former 20 and 21 (now 18 and
19) as Owner decisions; and gave the `x:Code` load error, which System.Xaml does not raise,
difference 20. The list is renumbered. The third review (2026-12-01) removed that `x:Code` difference
(Owner, 3F-OD1: `x:Code` is ignored at load, as System.Xaml) and gave its number to the text writer's
`close()` (3F-OD2), and added 22 (a Call) and 23 (forced by MoonBit, numbered last so that
references stay valid). The fourth review (2026-12-01) removed that 22: a directive attribute in a
disallowed location now reaches the node stream as an `UnknownDirective` node that loading reports,
as in System.Xaml (D8). The ordinal prefix order became 22.

1. Registrations replace reflection and .NET attributes: types, members, constructors, factory
   methods, static members, aliases and flags are registered explicitly (D3).
2. CLR-style namespace names map to registrations in named scopes, the analogue of assemblies; the
   `assembly=` qualifier selects a scope (D11).
3. Constructors and factory methods register their ordered parameter types, because MoonBit has no
   runtime parameter types to reflect on; `x:Arguments` selection then applies the supported CLR
   binder rules to those types (D16, 2F13).
4. `x:Decimal`, `x:TimeSpan`, `x:Uri` and `x:Array` values are schema-defined types carried as object
   handles; `x:Single` is MoonBit `Float` (D12).
5. `x:Array` gives an `XamlArray` with its declared item type and a list of items, because MoonBit has
   no arrays typed at run time (D13).
6. Objects are `XamlObject` handles read back through `ObjectKey[T]`, because MoonBit has no `Object`
   base type or downcast (D8). A derived type with its own key registers a base view, because MoonBit
   has no struct inheritance (D8), and a key may register a hash, because MoonBit has no identity hash
   (D24).
7. The service context is a record of fields, not `IServiceProvider.GetService(Type)` (D14).
8. Type converters and value serializers are registered records of functions with no culture
   argument; the culture System.Xaml passes is always the invariant one (D19). Enumerations, nullable
   value types and parse functions are registrations, because there is no `Enum`, `Nullable<T>` or
   reflected `Parse` method (D19).
9. Saving reads registered getters, item and entry enumerators, default values, should-serialize
   checks, constructor-argument members, instance descriptors and attached member stores instead of
   reflecting on properties, `IEnumerable`, attributes, `ShouldSerialize` methods,
   `InstanceDescriptor` and `AttachablePropertyServices` (D20 to D23).
10. Object identity is the object key's identity comparison, and keys with a value equality stand for
    .NET value types (D24), because MoonBit has no reference-type/value-type split visible at run time.
11. A plain list that did not come from `x:Array` is saved as `x:Array` whose `Type` is the items'
    common XAML type, else `x:Object`, because a `XamlValue::List` has no element type (D20);
    System.Xaml uses the array's element type.
12. Resolved type values have the built-in type `TypeValue` in `urn:moonrockz:xaml`, because MoonBit
    has no `System.Type`; System.Xaml uses its schema type for `System.Type` (D8, 2F9).
13. `x:Class` has no retry with an assembly root namespace, and never names a generic type, whose
    `Type.FullName` has assembly names, because MoonBit has no assemblies (D16, F8).
14. CLR array-rank suffixes in type names are an error, because MoonBit has no CLR array types and
    `x:Array` covers the XAML use (D11, Owner, 2026-12-01, F23).

Differences 15–21 are Owner decisions, not forced by MoonBit; 22 and 23, numbered last so that
references stay valid, are forced by MoonBit:

15. In element syntax the writer keeps the `Extension` suffix only when the short name would resolve
    to another type (D13), to keep the round trip that AGENTS.md requires. System.Xaml always drops it
    (Owner, 2026-12-01).
16. Enumeration names match case exactly, as MAUI and Avalonia do; WPF's `EnumConverter` ignores
    case (D19, Owner, 2026-12-01).
17. The 2009 XAML language URI is fully equivalent to the 2006 one, a MAUI-compatibility extension:
    System.Xaml knows only the 2006 URI and MAUI accepts a subset of names under 2009 (D11, Owner,
    2026-12-01, F27).
18. Saved text uses LF line breaks on every target, so output is portable and identical on wasm,
    wasm-gc, js and native; `XamlServices.Save` leaves `XmlWriterSettings.NewLineChars` at its
    default, the platform's line break (`XamlServices.cs:131`) (D18, Owner, 2026-12-01, 2F49).
19. `save` checks that each written `x:Reference` resolves to the intended object at the reference
    site and fails on shadowing with an error that names the reference, the intended object's path
    and the shadowing name scope, and it checks the name of a scope object in the enclosing scope;
    System.Xaml checks only duplicate names within one scope, that of a scope object included
    (`XamlObjectReader.cs:1776-1782, 2424-2458`) (D24, Owner, 2026-12-01, 2F58).
20. The text writer's `close()` commits a buffered member value before completing open frames, so a
    stream that ends after start object `Button`, start member `Tag` and value `"a"` writes
    `<Button Tag="a"/>`. `XamlXmlWriter` keeps such a value in `deferredValue` until a later node
    (`XamlXmlWriter.cs:1600-1606, 1648-1679`), and `Dispose` never writes it (`:113-136`) (D8, Owner,
    2026-12-01, 3F-OD2).
21. `x:Uri` input classes that .NET `Uri(text, UriKind.RelativeOrAbsolute)` accepts or rejects and the
    implementation does not reproduce (D12, Owner, 2026-12-01, 2F-OD3). The task 2.4 corpus
    (`pkgs/xaml/src/schema/uri_corpus_test.mbt`, 470 inputs) was recorded with .NET 10.0.13 on
    Windows, where System.Xaml runs; every input agrees except one class, forced by MoonBit, which
    has no Unicode category tables: when .NET checks a host as a UNC name (after a DNS label check
    fails, for example on length), `UncNameHelper` accepts only `char.IsLetter` characters besides
    ASCII digits, `-`, `_` and `.`. The implementation counts a non-ASCII code unit as a letter unless
    it is a surrogate, private use, or in the Latin-1 symbol, general punctuation, currency, symbol
    (U+2190 to U+2BFF), CJK punctuation or full-width punctuation ranges, so other non-letters, such
    as the Arabic-Indic digit U+0660, count as letters: `http://` followed by 70 U+0660 and `/` is
    rejected by .NET and accepted here.
22. Namespace declarations are sorted by ordinal prefix comparison: ascending on each element in the
    text writer and on the root in the object reader, so `B` sorts before `a`. System.Xaml
    sorts the same ways but compares prefixes with `TypeConverterHelper.InvariantEnglishUS`, which is
    `CultureInfo.InvariantCulture` (`XamlXmlWriter.cs:773-776`, `XamlObjectReader.cs:2569-2573`,
    `TypeConverterHelper.cs:32`), so prefixes that differ in case or punctuation can sort
    differently. Owner, 2026-12-01 (fourth review): recorded as forced by MoonBit, which has no
    culture-aware collation; prefixes are NCNames, in practice ASCII (D11, D20, 3F-OD4, 3F6).
23. `x:Single` text is parsed as a `Double` and then rounded to a `Single`, because MoonBit's core
    library has no correctly rounded text-to-`Float` parser (`@string.parse_double` only). Double
    rounding can differ from .NET `Single.Parse` in the last digit for inputs with more than 17
    significant digits that lie close to the midpoint between two `Single` values (D12, D19, task
    2.7).

Differences 24 and 25 are Owner decisions from task group 3 (2026-12-01), where System.Xaml's reader
misreads or loses input:

24. An empty directive element such as `<x:Arguments/>` is a member without values. `XamlScanner` marks
    it as a non-empty property element (`XamlScanner.cs:339-360`), so `XamlPullParser` looks for an end
    tag that does not come. MAUI reads the next sibling as its content.
25. Two attributes that set the member with the `x:Name` alias, such as `Name="a" Box.Name="b"`, are
    both emitted, and loading reports the duplicate, as for every member that is spelled twice (D17).
    `XamlScanner` keeps only the last one (`XamlScanner.cs:661-667`).

Difference 26 comes from task group 4 and follows MS-XAML-2017 §8.6.7.2 (Owner, 2026-12-02):

26. A named argument with a prefix that is not declared, as in `{local:Echo q:Count=1}`, is an error.
    `MeScanner` finds no namespace for `q` and takes the argument as `Count`, because the tag namespace
    it compares with is null as well (`XamlContext.cs:167-171`); MAUI does the same.

Difference 27 comes from the source check of task group 5 and follows the round-trip rule of `AGENTS.md`
(Owner, 2026-12-02):

27. Where the output of `XamlXmlWriter` would reread as other nodes, the text writer uses another form or
    fails by default (D26). Difference 15 is one case of it. The writer mode `SystemXaml` turns both off.

Differences 28 to 31 come from task group 6 (Owner, 2026-12-02, delegated to a reviewer):

28. A second object in a member that holds one is an error at its start, before it is constructed.
    System.Xaml constructs it and fails when it assigns it (D8). Loading gives no result in both.
29. Removed: the values of directives that the object writer ignores are
    converted, as in System.Xaml (D8).
30. `x:Arguments` works on a dictionary type. System.Xaml treats the arguments as entries of the dictionary
    and fails with `MissingKey` (`XamlObjectWriter.Logic_DoAssignmentToParentCollection`, checked with .NET 10).
31. Null for a member of a built-in value type or an enumeration that is not nullable is an error, as in
    Avalonia. WPF's `XamlReader` rejects it for a dependency property and MAUI's `TrySetValue` for a bindable
    property. Only a CLR property gets the zero value, in System.Xaml and MAUI, because reflection sets it (D16).

Difference 32 comes from task group 7 (Owner, 2026-12-02, delegated to a reviewer):

32. A collection gets its items in document order also when a markup extension among them waits for a
    reference, and when two members give the same collection and it waits. System.Xaml fails in most of these
    cases and adds later items first in the others (D15, checked with .NET 10).

Difference 33 comes from task group 8 (Owner, 2026-12-02, delegated to a reviewer):

33. Where `XamlObjectReader` writes a document that does not load or that loses a value or a name, the object
    reader writes another one: a name scope with an `x:Name` alias has only that name (D24), the key of a
    name scope in a dictionary is read in the scope of the item, as it is loaded, an entry has its key when the
    `x:Key` alias is not written (D20), a container in a writable member always has its own element (D20), the initials of a CLR-style
    namespace that are no prefix or are `xmlns` give `p` (D20), and the construction cases in D23. A generated name is
    not one that the graph has (D24), where `XamlObjectReader` fails. Other output of
    `XamlObjectReader` that does not load stays the same, such as arrays in a cycle and an object that its own
    arguments hold.

Differences 34 and 35 come from the source check of task group 10, checked with .NET 10 (Owner, 2026-12-02,
delegated to a reviewer):

34. When a later namespace in a chain of subsumptions does not resolve, the chain ends at the last one that does.
    `XmlCompatibilityReader` gives the original URI or raises `ArgumentNullException`, depending on what it
    looked up before, because it keeps null for the unresolved namespace (`MapNewNamespace`).
35. An empty element tag means the same as a start tag and an end tag. `XmlCompatibilityReader` rejects a
    selected `<mc:Choice Requires="u"/>` although it takes `<mc:Choice Requires="u"></mc:Choice>`, and it keeps
    the `mc:Ignorable` of an empty processed wrapper for the element after it.

Difference 36 comes from the source check of task group 11, checked with .NET 10 (Owner, 2026-12-02, delegated to a reviewer):

36. An extension at the root, or the converter of a root initialization text, that returns a fix-up token runs again at
    the end of the load. System.Xaml gives its internal `NameFixupToken` as the result of the load. A token
    from the converter of an `x:Key` text delays the entry, as one from an extension does in both. System.Xaml
    adds the text as the key then, and fails when the dictionary does not take it. Two producers can still wait
    for one name at the end, a token can be given in more than one place, and an item extension can give
    an extension that waits. System.Xaml fails with a `KeyNotFoundException` or an `InvalidCastException`, or adds
    the token as the item.

Difference 37 comes from the source check of task group 12, checked with .NET 10 (Owner, 2026-12-02, delegated to a reviewer):

37. After initialization text has replaced a supplied root, services give the new object as the root. System.Xaml
    gives the old one when a service asked for the root before, and the new one otherwise (`ObjectWriterContext.RootInstance`).

Difference 38 comes from the code review before the pull request (2026-12-02):

38. The text reader gives no node for a declaration of the prefix `xml` for its own namespace, which Namespaces in XML 1.0
    allows. `XamlXmlReader` throws for it on the root ("An item with the same key has already been added. Key: xml") and gives a
    `NamespaceDeclaration` for it on another element, which `XamlXmlWriter` rejects ("The prefix 'xml' is reserved.", both checked
    with .NET 10). With the node, a valid document would be read and not written.

Decided by the tie-break rule, not differences: the name of a root that is a name scope in its own scope
(MAUI and Avalonia, D15), no East Asian line-break rule and kept carriage
returns (MAUI and Avalonia, D17), no widening when a member is set (MAUI and Avalonia, D16), text beside a trimming element that is trimmed also when the element
declares namespaces (XamlX `WhitespaceNormalization.Apply`; MAUI trims all text; `XamlPullParser` sees the
declaration first and does not trim), a named argument without a value that is always an error (MAUI
`GetNextPiece` and XamlX `ReadCurrent`; `MePullParser` accepts it after a positional argument), no numeric entries in enumeration lists (MAUI
and Avalonia, D19), rejected directive elements in disallowed locations (MAUI and Avalonia read them as object
elements; Owner, 2026-12-01, 3F-OD3; D8), and an unprefixed attribute that never names a directive: on an
element of the XAML language namespace, such as `<x:Array Key="a"/>`, System.Xaml falls back to the
directive `x:Key` (`XamlContext.GetNoDotAttributeProperty`), while MAUI and XamlX read only prefixed
attributes as directives (`XamlParser.cs:245-290`, `XDocumentXamlParser.cs:215-240`).

Recorded extensions (2F65), accepted beyond System.Xaml: `x:DataType` and `x:CompileBindings` under
the 2006 namespace, `using:N` namespaces (D11) and Avalonia-style parse functions (D19).

Recorded differences from MAUI alone, where WPF/System.Xaml and Avalonia agree against it (Owner,
2026-12-01): `xmlns` on property elements is rejected (F1, D8), and one unnamed markup extension
argument does not fall back to the content property (F43, D13). MS-XAML-2017 §6.2.1.2 requires a root
`x:Class` for event members; neither runtime loader enforces it, and `add-routed-events` records that
difference (R2).

Event handlers from a handler table instead of code-behind are a difference of `add-routed-events`
and are listed there.

## Related changes

- `add-dependency-object`: the module `moonrockz/dependency-object` with the property system, element
  tree and property value inheritance. The former decisions D6 (precedence and notification), D7
  (attached properties) and D9 (registry and metadata overrides) live there, revised.
- `add-xaml-dependency-integration`: the `@dependency` import of `schema`, the link from XAML types to
  dependency owner types (`XamlType::dependency_owner`, `XamlType::dependency_object`),
  `XamlType::any_value_converter`, XAML members mapped to dependency properties, and WPF
  `XamlWriter.Save` behavior for dependency objects (locally set values only). The dependency halves
  of the former D1 and D2 and the former task group 8 live there. It depends on this change and on
  `add-dependency-object`.
- `add-routed-events`: routed and attached events, `add_routed_event_member` on the foundation's
  event member kinds and `EventAdder` (D3), and wiring event attributes through a handler table
  passed in the erased `LoadSettings.event_handlers` handle. The foundation's object writer passes an
  event member's value node unchanged to the member's `EventAdder` and states nothing about
  handler-name syntax; the handler-name rules (one name, the MS-XAML-2017 §7.4.14 grammar, no markup
  extension) are owned by `add-routed-events` and run in its adders (D3). Depends on this change's
  object writer, `LoadSettings`, `parse` and `load` (D16, D18), and on
  `add-xaml-dependency-integration` for `XamlType::dependency_object`. Event members are never saved
  (D20).
- `add-property-paths`: property paths in `moonrockz/dependency-object/path` and the property path
  type converter in `schema`, registered as D19 defines. The former decision D10 lives there. Depends
  on this change's service context (D14) and type converters (D19), and on
  `add-xaml-dependency-integration` for `XamlType::dependency_owner`,
  `XamlType::any_value_converter` and the reverse lookup `SchemaContext::xaml_type_for_owner`, which
  `add-xaml-dependency-integration` defines and `add-property-paths` uses to write a qualified
  segment's owner on save.

Dependency direction: this change depends on no other change and is the first release.
`add-xaml-dependency-integration`, `add-routed-events` and `add-property-paths` build on it.

## Risks / Trade-offs

- [Task group 2 changes implemented, tested code] → It lands before the reader, with the existing
  tests updated in the same group, so later groups build on the final model.
- [No reflection means a lot of registration code, now for saving too] → Accepted for the
  foundation; save registrations are optional, and a type without them fails to save with an error
  that names it. A later change can generate registrations from MoonBit declarations.
- [The object reader keeps a table of visited objects; MoonBit has no identity hash for arbitrary
  values] → Object keys give each wrapped object an identity comparison and an optional hash (D8,
  D24). With a hash the table is indexed by (key, hash); without one the search per key is linear per
  lookup, so 100 000 objects under one key cost about 5×10⁹ comparisons. Task 8.6 measures both paths
  with a 100 000-object graph, and the README tells registrations to supply a hash.
- [Saved text can put a reference before its definition] → Loading resolves forward references
  (D15); the round-trip property tests cover random graphs with sharing and cycles.
- [Markup extension semantics vary between frameworks] → System.Xaml semantics without MAUI's
  content-property fallback (F43); framework-specific extensions come with the preset changes.
- [Depth limit 512 rejects documents that MAUI or Avalonia might load] → `max_depth` is a setting,
  as System.Xaml's limit can be switched off (F33).
- [Forward references keep objects pending] → Pending assignments are bounded by the number of
  references and resolved in a loop; the load fails cleanly when names stay unresolved.
- [Markup compatibility adds a second state machine to the reader] → It is a scope stack between the
  XML events and node production, tested per error with property tests for arbitrary input.
- [The compliance table describes MAUI and Avalonia at one commit] → The commits are named above the
  table. A task that touches a feature checks the current source.

## Open Questions

None. The owner answered the earlier questions on 2026-12-01: enumeration case, `ISupportInitialize`,
host-understood namespaces and the `Extension` suffix. The owner also decided the open items of the
2026-12-01 review: `xmlns` on property elements rejected (F1), an optional `ObjectKey` hash (F5),
array-rank suffixes out of scope (F23), full 2009 URI equivalence (F27), `max_depth` 512 (F33), no
MAUI positional fallback (F43), `XamlSetTypeConverter` deferred (F53), and event members without a
root `x:Class` (R2, in `add-routed-events`). After the second review the owner decided positional
markup-extension signatures by argument count only (2F-OD1), `close()` completing open frames
(2F-OD2) and `x:Uri` acceptance as .NET's URI converter through a test corpus (2F-OD3). On
2026-12-01 the owner also decided the former differences 18 to 22: unknown and duplicate members,
unknown types and content without a target reach the node stream and loading reports them (D17);
the text writer rejects a second prefix for one URI on one element (D11); LF line breaks (D18) and
the shadowing check on save (D24) stay as Owner differences; and `x:Code` is read as an attribute
or an element with one load error (D8). Event values pass to the `EventAdder` unchanged (D3). After
the third review (2026-12-01) the owner decided that `x:Code` is ignored at load (3F-OD1, replacing
the load error), that the text writer's `close()` commits a pending value (3F-OD2, difference 20),
that directive elements in disallowed locations are read diagnostics decided in task 3.2 (3F-OD3),
that the text writer sorts each element's declarations ascending (3F-OD4), and that a known ordinary
type in braces is read as a start object (3F-OD5, replacing 2F39). After the fourth review
(2026-12-01) the owner decided that the object reader's prefix order uses ordinal
comparison, recorded with the text writer's as difference 22, forced by MoonBit.

The reverse lookup from a dependency owner type to its XAML type (`XamlType::declared_dependency_owner`,
`xaml_type_for_owner`) belongs to `add-xaml-dependency-integration`: this change knows no dependency
owner types (D1).
