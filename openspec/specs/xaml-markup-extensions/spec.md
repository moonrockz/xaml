# xaml-markup-extensions Specification

## Purpose
Defines markup extensions: the attribute syntax and its node form, positional arguments matched to
constructors, the service context that markup extensions and type converters receive, and the
built-in extensions `x:Null`, `x:Type`, `x:Static` and `x:Array`.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`; `Probe`,
`Panel` and `Gauge` are registered in `urn:ui` and the custom extensions in `urn:local`.

## Requirements

### Requirement: Markup extension syntax

The reader SHALL read an attribute value in braces as a markup extension, as System.Xaml `MeScanner`
does: positional arguments before named `Name=value` arguments, separated by commas; nested extensions
as values; `'` or `"` quoting; and `\` to escape the next character. Unquoted argument text SHALL be
trimmed and white space inside quotes kept.

#### Scenario: Positional, named and nested arguments
- **WHEN** `<Probe Tag="{local:Echo 'a, b', Count=2, Next={x:Null}}"/>` is read
- **THEN** the `Tag` member holds start object `EchoExtension`, member `x:_PositionalParameters` with value `"a, b"`, member `Count` with value `"2"`, member `Next` with a start object `x:NullExtension`, and end object

### Requirement: Named arguments

Named arguments SHALL resolve against the extension type and the in-scope prefixes, dotted attached
members included. Malformed names and unbound prefixes SHALL be errors at the attribute. As in
System.Xaml `MeScanner`, an unknown name SHALL give an unknown member node, or a directive when it has a
prefix and no dot, and two names of one member SHALL both be emitted; loading reports them.

#### Scenario: Dotted attached member
- **WHEN** `<Probe Tag="{local:Echo Grid.Row=1}"/>` is read and `Grid` in `urn:ui` registers the attached member `Row`
- **THEN** the extension holds the attached member `Grid.Row` with the value `"1"`

#### Scenario: Unbound prefix in a name
- **WHEN** `<Probe Tag="{local:Echo q:Grid.Row=1}"/>` is read and `q` is not declared
- **THEN** the reader reports an error diagnostic that names `q` and covers the `Tag` value

#### Scenario: Duplicate resolved member
- **WHEN** `<Probe Tag="{local:Echo Count=1, local:EchoExtension.Count=2}"/>` is read and loaded
- **THEN** the extension holds two start members `Count` without a reader diagnostic, and loading fails with a duplicate-member error that names `Count` and covers `local:EchoExtension.Count`

#### Scenario: Unknown named argument
- **WHEN** `<Probe Tag="{local:Echo Colour=1}"/>` is read and loaded, and `EchoExtension` has no member `Colour`
- **THEN** the extension holds `Member(EchoExtension, Colour)` with the value `"1"` without a reader diagnostic, and loading fails with an unknown-member error that names `Colour` and covers `Colour`

#### Scenario: Unknown named argument with a prefix
- **WHEN** `<Probe Tag="{local:Echo local:Colour=1}"/>` is read and `EchoExtension` has no member `Colour`
- **THEN** the extension holds `Directive(urn:local, Colour)` with the value `"1"` without a reader diagnostic

### Requirement: Markup extension nesting limit

The reader SHALL allow 128 levels of markup-extension nesting by default, a setting separate from the
element depth limit, and SHALL diagnose deeper nesting at the attribute, as System.Xaml's
`MePullParser` reports `MarkupExtensionDepthExceeded`. Quoted and unquoted nesting SHALL both count.

#### Scenario: Nesting over the default limit
- **WHEN** an attribute holds 129 nested `{local:Echo Next=...}` extensions, once unquoted and once with the second level quoted and the rest unquoted inside the quotes
- **THEN** the reader reports an error diagnostic for the nesting depth that covers the attribute, in both cases

#### Scenario: Nesting at the default limit
- **WHEN** the same two attributes hold 128 nested extensions
- **THEN** the reader gives 128 start objects and no diagnostic, in both cases

#### Scenario: Deep nesting in one attribute
- **WHEN** the nesting limit is raised to 10 000, an attribute holds 10 000 nested `{local:Echo Next=...}` extensions, and it is read on wasm, wasm-gc, js and native
- **THEN** the reader returns a balanced node stream without stack overflow

### Requirement: Quoted nested extensions

A quoted argument that starts with an unescaped `{` SHALL be parsed as a nested extension, as
`MeScanner` does. A `{}` prefix inside the quotes SHALL keep the text literal.

#### Scenario: Quoted extension
- **WHEN** `<Probe Tag="{local:Echo Next='{x:Null}'}"/>` is read
- **THEN** the member `Next` holds a start object `x:NullExtension`

#### Scenario: Quoted extension inside a quoted extension
- **WHEN** `<Probe Tag="{local:Echo Next='{local:Echo Next=\'{x:Null}\'}'}"/>` is read
- **THEN** the member `Next` holds an `EchoExtension` whose member `Next` holds a start object `x:NullExtension`

#### Scenario: Escaped quoted text
- **WHEN** `<Probe Tag="{local:Echo Next='{}{x:Null}'}"/>` is read
- **THEN** the member `Next` holds the string value `"{x:Null}"`

### Requirement: Bracket characters

Bracket pairs SHALL be registered on members and inherited, as System.Xaml's
`MarkupExtensionBracketCharactersAttribute`. A named argument SHALL use the pairs of the extension's
member with the name as written; positional text SHALL use those of the members mapped to the parameters
of the longest constructor, the last registered on a tie. Inside a pair the reader SHALL NOT split at
commas or `=`; mismatched or unclosed pairs are errors. `build()` SHALL reject the pairs that
System.Xaml rejects.

#### Scenario: Invalid pair
- **WHEN** a member registers the pair `|` `|`, `a` `]`, `{` `}` or one with a character beyond U+FFFF
- **THEN** `build()` fails with an error that names the type, the member and both characters, as System.Xaml throws for such a pair

#### Scenario: Indexer with a comma
- **WHEN** `<Probe Tag="{local:Bind Items[0,1], Mode=OneWay}"/>` is read, the longest constructor of `BindExtension` has arity 1 and maps its parameter to the member `Path`, and `Path` registers the pair `[` `]`
- **THEN** the positional parameter is the single value `"Items[0,1]"` and `Mode` has the value `"OneWay"`

#### Scenario: Pairs follow the longest constructor
- **WHEN** the same text is read, `BindExtension` also registers a constructor of arity 2 that maps its parameters to `Source` and `Converter`, and neither registers a pair
- **THEN** the positional parameters are `"Items[0"` and `"1]"`, because the arity-2 constructor decides the positional pairs

#### Scenario: No registered pair
- **WHEN** the same text is read and no member of `BindExtension` registers a bracket pair
- **THEN** the positional parameters are `"Items[0"` and `"1]"`, and `Mode` has the value `"OneWay"`

#### Scenario: Unclosed pair
- **WHEN** `<Probe Tag="{local:Bind Items[0, Mode=OneWay}"/>` is read with the pair registered
- **THEN** the reader reports an error diagnostic that names the unclosed `[` and covers the `Tag` value

#### Scenario: Mismatched pair
- **WHEN** `<Probe Tag="{local:Bind Items[0)}"/>` is read and `Path` registers the pairs `[` `]` and `(` `)`
- **THEN** the reader reports an error diagnostic that names the `)` and covers the `Tag` value

### Requirement: Escaped braces

An attribute value that begins with `{}` SHALL be read as the literal text that follows the `{}`. A value
that does not begin with `{`, leading white space included, SHALL be read as text.

#### Scenario: Literal brace
- **WHEN** `<Probe Tag="{}{0:N2}"/>` is read
- **THEN** the `Tag` member holds the string value `"{0:N2}"`

#### Scenario: Leading white space
- **WHEN** `<Probe Tag=" {x:Null}"/>` is read
- **THEN** the `Tag` member holds the string value `" {x:Null}"`

### Requirement: Markup extension syntax errors

The reader SHALL report an error diagnostic that covers the attribute value for an unclosed brace or
quote, a quotation mark inside unquoted text, a positional argument after a named argument, an empty name
before `=`, a missing type name, and text or white space after the closing brace, as `MeScanner` and
`MePullParser` do.

#### Scenario: Unclosed extension
- **WHEN** `<Probe Tag="{local:Echo a"/>` is read
- **THEN** the reader reports an error diagnostic that names the unclosed markup extension and covers the `Tag` value

#### Scenario: Positional after named
- **WHEN** `<Probe Tag="{local:Echo Count=2, a}"/>` is read
- **THEN** the reader reports an error diagnostic that names the positional argument `a`

#### Scenario: White space after the closing brace
- **WHEN** `<Probe Tag="{x:Null} "/>` is read
- **THEN** the reader reports an error diagnostic that covers the `Tag` value

#### Scenario: Misplaced quotation mark
- **WHEN** `<Probe Tag="{local:Echo a'b'}"/>` is read
- **THEN** the reader reports an error diagnostic that covers the `Tag` value

#### Scenario: Named argument without a value
- **WHEN** `<Probe Tag="{local:Echo a, Count=}"/>` is read
- **THEN** the reader reports an error diagnostic that names `Count` and covers the `Tag` value

### Requirement: Extra commas

The reader SHALL accept commas after the last argument, and SHALL accept only named arguments after two
commas in a row, as `MePullParser` does.

#### Scenario: Comma after the last argument
- **WHEN** `<Probe Tag="{local:Echo a,}"/>` is read
- **THEN** the positional parameters are the single value `"a"` and the reader reports no diagnostic

#### Scenario: Positional argument after two commas
- **WHEN** `<Probe Tag="{local:Echo a, , b}"/>` is read
- **THEN** the reader reports an error diagnostic that names `b` and covers the `Tag` value

### Requirement: Extension type resolution

Inside `{…}` the reader SHALL look up `NameExtension`, then `Name`, without filtering by kind, as
System.Xaml `MeScanner.ResolveTypeName` does; MS-XAML-2017 §8.6.7.2 filters by kind, and this release
follows System.Xaml. "Ordinary types in braces" defines a found type that is not a markup extension.
No type SHALL be an unknown type node, which loading reports. An element name SHALL resolve first to
`Name`, then to `NameExtension`, as System.Xaml `XamlNamespace.GetXamlType` does.

#### Scenario: Extension suffix
- **WHEN** `{x:Null}` is read
- **THEN** the start object names `x:NullExtension`

#### Scenario: Extension suffix in element syntax
- **WHEN** `<local:Echo/>` is read, `EchoExtension` is a registered markup extension and no type `Echo` is registered
- **THEN** the start object names `local:EchoExtension`

#### Scenario: Both names registered
- **WHEN** `Echo` and `EchoExtension` are both registered markup extensions in `urn:local` and `{local:Echo}` and `<local:Echo/>` are read
- **THEN** the braces name `EchoExtension` and the element names `Echo`

#### Scenario: Unknown extension
- **WHEN** `<Probe Tag="{local:Missing}"/>` is read and loaded, and neither `MissingExtension` nor `Missing` is a registered markup extension
- **THEN** the `Tag` member holds start object `Missing` in `urn:local` without a reader diagnostic, and loading fails with an unknown-type error that names `Missing` and covers `{local:Missing`

#### Scenario: Ordinary type with the extension name
- **WHEN** `EchoExtension` is a registered type that is not a markup extension, `Echo` is a registered markup extension, both in `urn:local`, and `<Probe Tag="{local:Echo}"/>` is read
- **THEN** the `Tag` member holds start object `EchoExtension` and the reader reports no diagnostic

### Requirement: Ordinary types in braces

A type found inside `{…}` that is not a markup extension SHALL be read as a start object of that type
with no diagnostic, as System.Xaml's `MePullParser` emits whatever type it found (Owner, 2026-12-01).
Loading SHALL construct and assign it without evaluation. Positional parameters on it SHALL fail at
load with an error naming the type, as `XamlObjectWriter` reports `NonMEWithPositionalParameters`.

#### Scenario: Ordinary type in braces
- **WHEN** `<Probe Tag="{local:Gauge}"/>` is read and loaded, `Gauge` is a registered type with a zero-parameter constructor that is not a markup extension, and no `GaugeExtension` is registered
- **THEN** reading gives start object `Gauge` under `Tag` with no diagnostic, and loading assigns a new `Gauge` to `Tag`

#### Scenario: Positional parameter on an ordinary type
- **WHEN** `<Probe Tag="{local:Gauge 5}"/>` is read and loaded with the same `Gauge`
- **THEN** reading gives start object `Gauge` with `x:_PositionalParameters` `"5"` and no diagnostic, and loading fails with an error that names `Gauge`, states that positional parameters need a markup extension and covers `5`, the first parameter

### Requirement: Positional arguments

The object writer SHALL select the positional signature by argument count, as System.Xaml does.
`build()` SHALL reject a custom markup extension with two positional signatures of one count
(`MarkupExtensionWithDuplicateArity`). Text SHALL convert through the selected parameters' converters;
nested results SHALL be checked for assignability. One-argument `x:Type` uses the type-value signature.
MAUI's content-property fallback is not adopted (Owner, 2026-12-01).

#### Scenario: Two positional signatures of one count
- **WHEN** `PadExtension` registers one-argument constructors with an `x:String` parameter and with an `x:Double` parameter, and the schema context is built
- **THEN** `build()` fails with a conflict that names `local:PadExtension` and the count 1

#### Scenario: Type extension with one argument
- **WHEN** `{x:Type local:Gauge}` is loaded
- **THEN** the one-argument `x:TypeExtension` signature takes the type-value parameter, and `local:Gauge` is resolved to the `TypeValue` of `Gauge`

#### Scenario: Nested result not assignable
- **WHEN** `{local:Pad {x:Type local:Gauge}, 8}` is loaded and the first parameter of the arity-2 constructor is `x:Double`
- **THEN** loading fails with an error that names `local:Pad` and the type of the nested result and covers `{x:Type`

#### Scenario: Two positional arguments
- **WHEN** `{local:Pad 4, 8}` is loaded and `PadExtension` has a constructor of arity 2 with `x:Double` parameters
- **THEN** the constructor receives the doubles 4 and 8

#### Scenario: No constructor of arity 1
- **WHEN** `{local:Echo hello}` is loaded, `EchoExtension` has only a constructor of arity 0 and the content property `Text`
- **THEN** loading fails with an error that names `local:Echo` and the count 1 and covers `hello`, and `Text` is not set

#### Scenario: No matching constructor
- **WHEN** `{local:Pad 1, 2, 3}` is loaded and `PadExtension` has no constructor of arity 3
- **THEN** loading fails with an error that names `local:Pad` and the count 3 and covers `1`, the first parameter

#### Scenario: Argument that does not convert
- **WHEN** `{local:Pad 4, wide}` is loaded and the second parameter is `x:Double`
- **THEN** loading fails with an error that names `local:Pad` and `"wide"` and covers `wide`

### Requirement: Markup extension evaluation

An extension SHALL be evaluated after its pending child values resolve and after its end callback; its
result SHALL be assigned at the destination or returned as the root value. `x:Name` on an extension
SHALL register the extension instance. A provider error SHALL fail the load with the extension type,
the callback error and the span when available. Target fields of the service context are optional when
there is no destination.

#### Scenario: Value assigned
- **WHEN** `<Probe Tag="{x:Null}"/>` is loaded
- **THEN** the `Tag` setter receives the null value

#### Scenario: Extension at the root
- **WHEN** `<x:Null/>` is loaded as the document
- **THEN** the load result is the null value

#### Scenario: Named extension
- **WHEN** `<Probe><Probe.Tag><local:Echo x:Name="e"/></Probe.Tag></Probe>` is loaded and `EchoExtension` has a zero-parameter constructor
- **THEN** the root name scope returns the `EchoExtension` instance for `e`, and `Tag` receives the provided value

#### Scenario: Provider error
- **WHEN** `<Probe Tag="{local:Fail}"/>` is loaded and the provide-value callback of `FailExtension` raises `"no value"`
- **THEN** loading fails with an error that names `local:FailExtension` and `"no value"` and covers `{local:Fail`

#### Scenario: Extension waiting for a forward reference
- **WHEN** `<Panel><Probe Tag="{local:Find ok}"/><Button x:Name="ok"/></Panel>` is loaded, `Button` is registered in `urn:ui`, and `FindExtension` returns a re-evaluation (not direct) fix-up token for `ok`
- **THEN** the extension is evaluated again after the `Button` is complete, and `Tag` receives its value then

### Requirement: Service context

Markup extensions and type converters SHALL receive one `ServiceContext` with the target object and
member, the root object, the schema context, `resolve_type`, `resolve_prefix` and `prefixes`, a name
resolver, `parents` from the nearest outward and the root `xml:base`, as System.Xaml
`IProvideValueTarget`, `IRootObjectProvider`, `IXamlSchemaContextProvider`, `IXamlTypeResolver`,
`IXamlNamespaceResolver`, `IXamlNameResolver`, `IUriContext` and MAUI and Avalonia parent stacks.

#### Scenario: Target and parents
- **WHEN** `<Panel><Probe Tag="{local:Where}"/></Panel>` is loaded and `WhereExtension` records its context
- **THEN** the recorded target is the `Probe` object and its `Tag` member, the root is the `Panel`, and the parents are the `Probe` and then the `Panel`

#### Scenario: Extension at the root
- **WHEN** `<local:Where/>` is loaded as the document
- **THEN** the recorded target object and member are absent, the root is the `WhereExtension` itself, and there are no parents

#### Scenario: Prefix resolution in a converter
- **WHEN** a type converter of the `Target` member resolves `local:Gauge` through its context in `<Probe xmlns="urn:ui" xmlns:local="urn:ui" Target="local:Gauge"/>`
- **THEN** it receives the type `Gauge` in `urn:ui`

#### Scenario: Base URI
- **WHEN** `<Panel xml:base="https://example.org/app/"><Probe Tag="{local:Where}"/></Panel>` is loaded
- **THEN** the recorded context gives the base URI `https://example.org/app/`

#### Scenario: Invalid base URI
- **WHEN** `<Panel xml:base="http://[bad"/>` is loaded
- **THEN** loading fails with an error that names `xml:base` and its source range

### Requirement: Target of a value

For a value of a member, attached members and named arguments of extensions included, the target SHALL be
the object and the member. For an item or a dictionary value it SHALL be the container without a member,
and for the text of a positional parameter the destination of its extension. This is what System.Xaml
gives (`ContextServices.GetTargetProperty`).

#### Scenario: Attached member and named argument
- **WHEN** `<Probe Grid.Row="{local:Where}" Tag="{local:Hold Item={local:Where}}"/>` is loaded
- **THEN** the first target is the `Probe` with the attached member `Grid.Row`, and the second is the `HoldExtension` with its member `Item`

#### Scenario: Item of a retrieved collection
- **WHEN** `<Panel><Panel.Tags><local:Where/></Panel.Tags></Panel>` is loaded and the getter of `Tags` gives a collection
- **THEN** the target object is that collection, and there is no target member

#### Scenario: Positional parameters
- **WHEN** `<Probe Tag="{local:Wrap {local:Where}}"/>` is loaded, and then `<Probe Tag="{local:Spot here}"/>`, where the converter of the parameter of `SpotExtension` records its context
- **THEN** the `WhereExtension` has no target, and the converter has the `Probe` and its member `Tag`

### Requirement: Values without a target

Extensions in `x:Arguments` and positional parameters and an extension at the root SHALL have no target.
The value of another directive, `x:Key` and initialization text included, SHALL have the object of the
directive, if it exists, and no member. A key usually comes before its object, and initialization text has
an object only when it replaces it, as it does for a supplied root.

#### Scenario: Keys, initialization text and arguments
- **WHEN** a converter or an extension gives the key of an entry, the object of an initialization text and an argument in `x:Arguments`, and each records its context
- **THEN** none of them has a target

#### Scenario: Initialization text of a supplied root
- **WHEN** `<Point>1,2</Point>` is loaded with a root object and the converter of `Point` records its context
- **THEN** the target is the supplied `Point`, without a member

#### Scenario: Key after a member
- **WHEN** a `Probe` in a dictionary has its `Tag` before `<x:Key><local:Where/></x:Key>`
- **THEN** the target of the `WhereExtension` is the `Probe`, without a member

#### Scenario: Supplied root
- **WHEN** `<Page Title="{local:Where}"/>` is loaded with a root object
- **THEN** the recorded root and target object are that object, and it is the only parent

#### Scenario: Before the root exists
- **WHEN** a `Wrapper` at the root has `<x:Arguments><local:Where/></x:Arguments>`
- **THEN** the recorded root object is absent, and there are no parents

### Requirement: Parents of a value

`parents` SHALL list the objects that exist for the enclosing elements and extensions, the nearest first,
as MAUI `IProvideParentValues` does. A container that a getter gives and an object that is not created yet
SHALL NOT be in the list. An evaluation that is repeated SHALL get the list of the first one.

#### Scenario: Nested extensions
- **WHEN** `<Panel><Probe Tag="{local:Hold Item={local:Where}}"/></Panel>` is loaded
- **THEN** the parents are the `HoldExtension`, the `Probe` and the `Panel`, and not the collection in `Children`

#### Scenario: Object that is not created
- **WHEN** `<Panel><Wrapper><x:Arguments><local:Where/></x:Arguments></Wrapper></Panel>` is loaded
- **THEN** the parents are the `Panel` only

### Requirement: Service context when saving

When saving, type converters and value serializers SHALL receive a `ServiceContext` with
`schema_context`, a `lookup_prefix` that reuses the prefix assigned to a XAML namespace or allocates one
for a namespace not yet seen, which the saved document declares on the root, and a `name_provider` that
gives the name of a referenced object, as System.Xaml `INamespacePrefixLookup` and `IXamlNameProvider`.
Load-only services are absent.

#### Scenario: Prefix for a type name in a value
- **WHEN** a `Probe` whose `Kind`, declared with the type `TypeValue`, holds the type value of `Gauge` in `urn:gauges` is saved and `urn:gauges` is declared with the prefix `p`
- **THEN** the converter of `Kind` writes `"p:Gauge"`

#### Scenario: Namespace needed only by converter output
- **WHEN** a `Probe` in `urn:ui` whose `Kind` holds the type value of `Gauge` in `urn:gauges` is saved, and no object or member in the graph is in `urn:gauges`
- **THEN** `lookup_prefix` allocates a prefix for `urn:gauges`, the root declares it, and `Kind` is written with that prefix

#### Scenario: Name requested by a converter
- **WHEN** the converter of `Target` asks the save context's name provider for the name of a `Label` that has none
- **THEN** it receives a generated `__ReferenceID` name, and the `Label` is written with that `x:Name`

### Requirement: Null and type extensions

`{x:Null}` SHALL give the null value. `x:Type` and `x:TypeExtension` SHALL both resolve to the extension
`x:TypeExtension`, which SHALL return its `Type` member value or resolve `TypeName` with its type
arguments, the last one set, as System.Xaml `TypeExtension` does. Its result SHALL be a value of the built-in type
`TypeValue` in `urn:moonrockz:xaml`. A missing input or an unresolved name SHALL be an error.

#### Scenario: Type value
- **WHEN** `<Probe Tag="{x:Type local:Gauge}"/>` is loaded and `Gauge` is registered in `urn:local`
- **THEN** the `Tag` setter receives a `TypeValue` for `Gauge`

#### Scenario: Both spellings
- **WHEN** `{x:Type local:Gauge}` and `{x:TypeExtension local:Gauge}` are read
- **THEN** both start objects name `x:TypeExtension`, and loading gives equal `TypeValue` values

#### Scenario: Unresolved type
- **WHEN** `<Probe Tag="{x:Type local:Missing}"/>` is loaded
- **THEN** loading fails with an error that names `local:Missing` and covers `local:Missing`

#### Scenario: Type and type name
- **WHEN** an `x:TypeExtension` gets `Type` and then `TypeName`, and another one gets them in the other order
- **THEN** the first gives the type that `TypeName` names and the second the value of `Type`

#### Scenario: No type given
- **WHEN** `<Probe><Probe.Tag><x:Type/></Probe.Tag></Probe>` is loaded
- **THEN** loading fails with an error that names `x:Type` and states that it needs `Type` or `TypeName`

### Requirement: Static extension

A static member SHALL register as a field or a property. `{x:Static prefix:Type.Member}` and the
`Member` member SHALL give the value of `Member`, searching fields from `Type` through its bases, then
properties in the same order, and accepting registered enumeration values, as System.Xaml
`StaticExtension.GetFieldOrPropertyValue` does. `MemberType` with an unqualified `Member` SHALL be
accepted. An unknown type or member SHALL be an error that names it.

#### Scenario: Static member value
- **WHEN** `<Probe Tag="{x:Static local:Colors.Red}"/>` is loaded and `Colors` registers the static member `Red`
- **THEN** the `Tag` setter receives the value of `Red`

#### Scenario: Inherited static member
- **WHEN** `<Probe Tag="{x:Static local:DerivedOwner.Value}"/>` is loaded and `BaseOwner`, the base of `DerivedOwner`, registers the static member `Value`
- **THEN** the `Tag` setter receives the value of `Value`

#### Scenario: Base field before derived property
- **WHEN** `BaseOwner` registers the static field `Value` with `"field"`, `DerivedOwner` registers the static property `Value` with `"property"`, and `<Probe Tag="{x:Static local:DerivedOwner.Value}"/>` is loaded
- **THEN** the `Tag` setter receives `"field"`

#### Scenario: Enumeration value
- **WHEN** `<Probe Tag="{x:Static local:Edges.Left}"/>` is loaded and `Edges` is an enumeration with the value `Left`
- **THEN** the `Tag` setter receives the `Edges` value `Left`

#### Scenario: Member type with an unqualified member
- **WHEN** `<Probe><Probe.Tag><x:Static MemberType="local:Colors" Member="Red"/></Probe.Tag></Probe>` is loaded
- **THEN** the `Tag` setter receives the value of `Red`

#### Scenario: Unknown static member
- **WHEN** `<Probe Tag="{x:Static local:Colors.Teal}"/>` is loaded and `Colors` has no static member `Teal`
- **THEN** loading fails with an error that names `local:Colors.Teal` and covers `{x:Static`

### Requirement: Array extension

`x:Array` SHALL require a resolved item type in its `Type` member and give a list of its items in
document order. An item whose type is not assignable to it, and null for a value type, SHALL be an
error. A loaded array SHALL retain its declared item type as a `XamlTypeName`, so saving writes it
unchanged, even when the array is empty or holds derived items.

#### Scenario: Array of strings
- **WHEN** `<x:Array Type="x:String"><x:String>a</x:String><x:String>b</x:String></x:Array>` is the value of `Tag`
- **THEN** the `Tag` setter receives the list `"a"`, `"b"` with the item type `x:String`

#### Scenario: Wrong item type
- **WHEN** an `x:Array` with `Type="x:String"` contains `<x:Int32>1</x:Int32>`
- **THEN** loading fails with an error that names `x:Int32`, `x:String` and the source range of the `x:Array`, because `ArrayExtension.ProvideValue` checks the items

#### Scenario: Null item
- **WHEN** `x:Array` elements with `Type="x:Object"` and `Type="x:Int32"` contain `<x:Null/>`
- **THEN** the first gives a list with one null item, and the second fails with an error that names `x:Array` and `x:Int32`, as .NET `ArrayExtension` does

#### Scenario: Missing item type
- **WHEN** an `x:Array` without `Type` is loaded
- **THEN** loading fails with an error that names `x:Array` and states that it needs `Type`
