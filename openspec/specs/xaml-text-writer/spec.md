# xaml-text-writer Specification

## Purpose
Defines how a XAML node stream is written as a XAML document in a `String`, in the style of
System.Xaml `XamlXmlWriter`.

Unless a scenario says otherwise, types live in `urn:ui` and the stream declares `""` for `urn:ui`,
`x` for the 2006 XAML language namespace and `local` for `urn:local` before the root. `Button`'s
content property is `Content`, of type `x:Object`; `Tag`, of type `x:Object`, is not a content
property of any type; `Panel`'s content property is the collection `Children`. The writer mode is
`RoundTrip` ("Writer modes").

## Requirements

### Requirement: Write well-formed XAML

The XAML text writer SHALL write a balanced node stream as a well-formed XAML document with no XML
declaration. It SHALL write each namespace declaration on the object element it precedes, in
ascending ordinal prefix order per element (Owner; `XamlXmlWriter` uses the invariant culture,
difference 22). It SHALL escape text and attribute values, write `\t`, `\n` and `\r` in attributes
and `\r` in text as character references, and use explicit work stacks.

#### Scenario: Declarations sorted by prefix
- **WHEN** the stream declares `x`, `""` and `local` in that order before the root start object `Button`
- **THEN** the root element declares `xmlns`, `xmlns:local` and `xmlns:x` in that order

#### Scenario: Mixed-case prefixes
- **WHEN** the stream declares `a` for `urn:a` and `B` for `urn:b` in that order before the root start object `Button`
- **THEN** the root element declares `xmlns:B` before `xmlns:a`, the ascending ordinal order

#### Scenario: Escaped attribute value
- **WHEN** the node stream of `Button` with member `Tag` = `"A & B"` is written
- **THEN** the output is `<Button Tag="A &amp; B"/>` with no XML declaration, and reading the output gives the same node stream

#### Scenario: Line breaks and tabs in an attribute value
- **WHEN** the member `Tag` has the value `"a\nb\tc"`
- **THEN** the output writes the line feed and the tab as character references, so reading the output gives `"a\nb\tc"` back

#### Scenario: Deep nesting
- **WHEN** a stream nests `Border` objects through the member `Child` to a depth of 100 000 and is written on wasm, wasm-gc, js and native
- **THEN** the writer returns the document without stack overflow, and reading it with `max_depth` raised above 100 000 gives the same node stream

### Requirement: Value payloads

The text writer SHALL accept string values and null, which it writes as `x:Null`. It SHALL reject
other payload kinds with an error naming the node and its source span when one was supplied, otherwise
its zero-based index, and SHALL produce no document.

#### Scenario: Forbidden character
- **WHEN** the member `Tag` has the string value `"a\u{0}b"`
- **THEN** the writer returns an error that names the value node and its index, and no document

#### Scenario: Raw integer
- **WHEN** the member `Width` has the Int32 value 10
- **THEN** the writer returns an error that names the value node and states that only text and null can be written

#### Scenario: Opaque handle
- **WHEN** the member `Tag` has an object handle as a value node
- **THEN** the writer returns an error that names the value node, and no document

#### Scenario: Null value
- **WHEN** the member `Tag` has the null value
- **THEN** the output writes `Tag="{x:Null}"`

### Requirement: Attribute syntax selection

The writer SHALL write a member that holds one text value or one curly extension as an attribute while
every earlier member of the object is an attribute, as `XamlXmlWriter` does, or a construction directive
(Call), and any other member in element form. A member that rereading would move before or behind another
SHALL be a property element.

#### Scenario: Attribute syntax for a string member
- **WHEN** start object `Button` holds only the member `Tag` with `"OK"`
- **THEN** the output is `<Button Tag="OK"/>`

#### Scenario: Attribute after element content
- **WHEN** start object `Panel` holds the member `Child` with a `Label` object and then the member `Width` with `"3"`
- **THEN** `Width` is written as a property element after `Panel.Child`, so rereading keeps the member order

#### Scenario: Name alias after another member
- **WHEN** start object `Box`, whose member `Name` is the alias of `x:Name`, holds `Tag` with `"a"` and then `Name` with `"b"`
- **THEN** the output is `<Box Tag="a"><Box.Name>b</Box.Name></Box>`, because rereading moves a `Name` attribute before `Tag`

#### Scenario: Construction directive after a member
- **WHEN** start object `Box` holds `Tag` with `"a"` and then `x:Arguments` without values
- **THEN** `Tag` is written as a property element before `<x:Arguments/>`, and reading the output gives the same node stream

#### Scenario: Attribute after construction arguments
- **WHEN** the reader's stream of `<Pen Tag=" a"><x:Arguments/></Pen>`, which holds `x:Arguments` and then `Tag`, is written
- **THEN** the output is `<Pen Tag=" a"><x:Arguments/></Pen>`, and reading it gives the same node stream

### Requirement: Members that need an attribute

Where only an attribute rereads as the same nodes, the writer SHALL use one, and SHALL write all members
before it on the object as attributes too, content members and collection directives with one text value
included. There it SHALL write an object of any type in braces that reread as the same nodes. A directive
allowed only as an attribute SHALL be one even when an earlier member cannot be. For another member the
writer SHALL then use element form where it can.

#### Scenario: Directive after initialization text
- **WHEN** the reader's stream of `<x:String x:Uid="a">b</x:String>`, which holds `x:_Initialization` and then `x:Uid`, is written
- **THEN** the output is `<x:String x:Uid="a">b</x:String>`, because `x:Uid` is allowed only as an attribute

#### Scenario: Key element before construction arguments and an attribute-only directive
- **WHEN** start object `Button` holds `x:Key` with a `Label` object that has a declaration of its own, then `x:Arguments` without values and then `x:Uid` with `"u"`
- **THEN** the writer returns an error that names `x:Key` and no document, because with the attribute `x:Uid` the reader gives the element of the key after `x:Arguments`

#### Scenario: Member that only an attribute can name
- **WHEN** start object `Pair`, one of whose type arguments is unknown, holds `x:_UnknownContent` with `"a"` and then its member `First` with `"b"`
- **THEN** the writer returns an error that names `First` and no document, because only a directive can move before the content

#### Scenario: Object in an attribute-only directive
- **WHEN** start object `Button` holds `x:Uid` with a `Panel` object that holds a get object in `Children`
- **THEN** the writer returns an error that names `x:Uid` and no document, because braces cannot hold a get object

#### Scenario: Object that is no extension in an attribute-only directive
- **WHEN** start object `Button` holds `x:Uid` with a `Label` object without members
- **THEN** the output is `<Button x:Uid="{Label}"/>`, because the reader accepts any type in braces

#### Scenario: Content extension with a positional parameter
- **WHEN** `EchoExtension` has only a one-parameter constructor and the stream of `<Button Content="{local:Echo a}"/>` is written
- **THEN** the output is `<Button Content="{local:Echo a}"/>`, because element syntax has no positional parameters

#### Scenario: Content text before an extension with a positional parameter
- **WHEN** the stream of `<Button Content="OK" Tag="{local:Echo a}"/>` is written
- **THEN** the output is `<Button Content="OK" Tag="{local:Echo a}"/>`, because `Tag` could not follow element content as an attribute

#### Scenario: Empty text after content text
- **WHEN** the stream of `<Button Content="OK" Tag=""/>` is written
- **THEN** the output is `<Button Content="OK" Tag=""/>`, because an empty property element has no value

#### Scenario: Key that makes an entry
- **WHEN** `Map` has the writable dictionary content member `Entries`, `MakeExtension` is a markup extension, and the stream of `<Map><local:Make x:Arguments="a" x:Key="k"/></Map>`, which holds a get object in `Entries`, is written
- **THEN** the output keeps `x:Arguments` and `x:Key` as attributes, because without the key attribute the reader assigns the extension to `Entries`

### Requirement: Members without values

The writer SHALL write a member without values as an empty property element or directive element. An
implicit directive without values SHALL be an error, as in `XamlXmlWriter`. A get object without items
SHALL write nothing for a content member and an empty property element for another one.

#### Scenario: Get object with another member
- **WHEN** start object `Panel` holds a get object in its content member `Children` that has the member `Count` and no items
- **THEN** the writer in the mode `RoundTrip` returns an error that names `Count` and no document

#### Scenario: Empty arguments
- **WHEN** start object `Button` holds `x:Arguments` without values
- **THEN** the output is `<Button><x:Arguments/></Button>`, and reading it gives the same node stream

#### Scenario: Empty content member
- **WHEN** start object `Button` holds its content member `Content` without a value
- **THEN** the output is `<Button><Button.Content/></Button>`, and reading it gives the same node stream

### Requirement: Content property in text form

The writer SHALL write a content member's objects, and its nonempty text when `x:String` is assignable
to the member's type, as element content, as `XamlXmlWriter` does, unless it needs an attribute ("Members
that need an attribute"). It SHALL write other text of a content member as any member's. Implicit
directives (`x:_Items`, `x:_Initialization`, `x:_PositionalParameters`, `x:_UnknownContent`) SHALL never be
attributes.

#### Scenario: Text content as element text
- **WHEN** start object `Button` holds only its content member `Content` with `"OK"`
- **THEN** the output is `<Button>OK</Button>`

#### Scenario: Empty text content
- **WHEN** start object `Button` holds only `Content` with `""`
- **THEN** the output is `<Button Content=""/>`

#### Scenario: Initialization text
- **WHEN** start object `x:Int32` holds `x:_Initialization` with `"5"`
- **THEN** the output is `<x:Int32>5</x:Int32>`, not an attribute

### Requirement: Prefixes for undeclared namespaces

For every emitted name, nested type arguments included, the writer SHALL reuse the nearest declaration
of any URI of the type whose prefix no inner element binds to another URI. When there is none, it SHALL
declare one on the object element that holds the name: the empty prefix if never used for another
namespace, else the preferred prefix, else `p`, numbered past prefixes used for other namespaces.

#### Scenario: Default prefix first
- **WHEN** a stream with no namespace declarations has start object `Button` in `urn:ui` and `urn:ui` has the preferred prefix `ui`
- **THEN** the output is `<Button xmlns="urn:ui"/>`

#### Scenario: Preferred prefix when the default is taken
- **WHEN** a stream declares `""` for `urn:other` on the root, and a nested `Button` in `urn:ui` has no declaration and `urn:ui` has the preferred prefix `ui`
- **THEN** the `Button` element is written as `ui:Button` with `xmlns:ui="urn:ui"`

#### Scenario: Generated prefix
- **WHEN** the same stream is written and `urn:ui` has no preferred prefix
- **THEN** the output declares `p` for `urn:ui` on the `Button` element, and reading the output gives start object `Button` in `urn:ui`

#### Scenario: Shadowed prefix
- **WHEN** the root declares `a` for `urn:ui` and `""` for `urn:other`, a nested `Panel` declares `b` for `urn:ui`, and a `Button` inside it declares `b` for `urn:v`
- **THEN** the element is `a:Button` with no added declaration, because `a` is still visible and only `b` is shadowed

#### Scenario: Attached member in an undeclared namespace
- **WHEN** start object `Button` holds a `Label` in `Tag` and then `Attached(Dock, Side)` with `"Left"`, `Dock` is in `urn:dock`, and no prefix is declared for it
- **THEN** the `Button` element declares the prefix, because a property element cannot, and the member is a property element after `Button.Tag`

#### Scenario: Declaration of another URI of the type
- **WHEN** `Button` is registered under `urn:ui` and `urn:ui-legacy`, and the stream declares only `urn:ui-legacy` as the default namespace
- **THEN** the output writes `<Button>` in the default namespace and declares nothing more

### Requirement: Names without a namespace

A name without a namespace has no prefix and needs a place without a default namespace. The writer SHALL declare
`xmlns=""` on the element that holds the name, and SHALL fail when that element declares a default namespace or
when another name in its start tag uses the one in scope.

#### Scenario: Member without a namespace
- **WHEN** start object `Button` with the declaration (`""`, `urn:ui`) holds `Attached(Dock, Side)`, where `Dock` has no namespace
- **THEN** the writer returns an error that names `Dock.Side` and no document, because the name of the owner is read in the default namespace, and on a `local:Point` element the same member is written as `Dock.Side` with `xmlns=""`

#### Scenario: Markup extension without a namespace
- **WHEN** a stream without declarations has start object `Button` in `urn:ui`, whose `Tag` holds start object `Binding` without a namespace with the positional parameter `"a"`
- **THEN** the output is `<p:Button xmlns:p="urn:ui" Tag="{Binding a}"/>`, and with the declaration (`""`, `urn:ui`) on `Button` the writer returns an error that names `Binding`

### Requirement: Directive prefixes

Directive attributes, `x:TypeArguments` and directives inside `{…}` SHALL use a non-empty prefix, because
an unprefixed attribute has no namespace. The writer SHALL reuse an in-scope one whose URI resolves the
directive to the same identity, else declare `x` for the XAML language namespace, else `p`, numbered past
prefixes used for other namespaces. An element in the same undeclared namespace SHALL get that prefix.
The writer SHALL fail if the stream declares the URI as the default there.

#### Scenario: Directive under the 2009 URI
- **WHEN** the stream declares `x` for `http://schemas.microsoft.com/winfx/2009/xaml` and holds the directive `x:Name` of the XAML language namespace
- **THEN** the output writes `x:Name` with the 2009 declaration and declares no 2006 namespace

#### Scenario: XAML language namespace only as the default
- **WHEN** the stream declares only `""` for the 2006 XAML language namespace, `x` for `urn:other` and `ui` for `urn:ui` before the root start object `Button`, whose member `Tag` holds start object `x:String` with `x:_Initialization` `"b"` and then the directive `x:Uid` `"a"`
- **THEN** the `String` element inherits the default declaration, the output declares `p` for the 2006 XAML language namespace on it, not on the element that declares `""`, and writes the directive as `p:Uid="a"`, and reading it gives the same node stream with the added declaration of `p`

#### Scenario: Element in the namespace of its directive
- **WHEN** a stream with no namespace declarations has start object `x:Array`, which holds `x:Uid` with `"a"`
- **THEN** the output is `<x:Array xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:Uid="a"/>`, and without the directive it is `<Array xmlns="http://schemas.microsoft.com/winfx/2006/xaml"/>`

#### Scenario: Default declaration on the same element
- **WHEN** the stream declares only `""` for the 2006 XAML language namespace before the root start object `x:String`, which holds `x:Uid` with `"a"`
- **THEN** the writer returns an error that names the directive, because a second prefix for that URI on one element is a conflict

### Requirement: Generic type names

The writer SHALL write the type arguments of an object element type as an `x:TypeArguments` attribute
with the `prefix:Name(Arg)` syntax for nested arguments. A property element tag SHALL name the owner as
its object element does.

#### Scenario: Generic element
- **WHEN** start object `Pair` has the type arguments `x:String` and `x:Int32`
- **THEN** the output element has `x:TypeArguments="x:String, x:Int32"` and reading it gives the same type name

#### Scenario: Property element of a generic element
- **WHEN** the same `Pair` holds a `Label` in its member `First`
- **THEN** the property element tag is `<Pair.First>`, with no type arguments

#### Scenario: Inherited member in element syntax
- **WHEN** start object `Button` holds a `Label` in the member `Tag` declared on its base type `Control`
- **THEN** the property element tag is `<Button.Tag>`, not `<Control.Tag>`

### Requirement: Escaped braces

The writer SHALL write an attribute value that begins with `{` with the `{}` escape prefix, so the
reader does not read it as a markup extension.

#### Scenario: Literal brace
- **WHEN** the member `Tag` has the string value `"{literal}"`
- **THEN** the output attribute is `Tag="{}{literal}"`

### Requirement: Markup extensions in attribute form

The writer SHALL use curly syntax only for an eligible attribute member, and only when the emitted name
resolves back to the original registered type and the expression preserves argument values and
namespace scope. A generic extension, outer or nested, SHALL use element syntax, unless the attribute is
needed for its positional parameters; its name SHALL then be quoted when it contains a comma or a space.

#### Scenario: Nested extensions as an attribute
- **WHEN** the member `Tag` holds an `x:TypeExtension` whose positional parameter is `"local:Gauge"`
- **THEN** the output attribute is `Tag="{x:Type local:Gauge}"`

#### Scenario: Short name taken in curly syntax
- **WHEN** `Echo` and `EchoExtension` are both registered markup extensions in `urn:local` and the member `Tag` holds an `Echo` object
- **THEN** the output writes `Tag` in element syntax, because `{local:Echo}` resolves to `EchoExtension` first

#### Scenario: Generic extension
- **WHEN** the member `Tag` holds a generic markup extension `Wrap` with the type argument `x:String`
- **THEN** the output writes `Tag` as a property element holding a `local:Wrap` element with `x:TypeArguments="x:String"`

#### Scenario: Generic extension with a positional parameter
- **WHEN** the streams of `<Button Tag="{local:Wrap(x:String) a}"/>` and `<Button Tag="{'local:Pair(x:String, x:Int32)' a}"/>` are written
- **THEN** before XML escaping the attribute values are `{local:Wrap(x:String) a}` and `{"local:Pair(x:String, x:Int32)" a}`, and reading them gives the same node streams

### Requirement: Markup extension argument quoting

In curly syntax the writer SHALL quote an argument that is empty or contains white space, `'`, `"`,
`,`, `=`, `{`, `}`, `\` or a registered bracket character of its member. Quotes SHALL be `"`, as
`XamlMarkupExtensionWriter` writes them; `\` and the quote SHALL be escaped with `\`, a leading `{`
SHALL be written as `{}`, and XML escaping SHALL apply afterwards.

#### Scenario: Nested expression with a quoted comma
- **WHEN** the member `Tag` holds `EchoExtension` whose positional parameter is `"a, b"` and whose member `Next` holds `EchoExtension` with the positional parameter `"c"`
- **THEN** before XML escaping the attribute value is `{local:Echo "a, b", Next={local:Echo c}}`, the output escapes each `"` as `&quot;`, and reading it gives the same node stream

#### Scenario: Literal extension text as an argument
- **WHEN** the positional parameter of an `EchoExtension` in `Tag` is the string `"{x:Null}"`
- **THEN** the argument is written quoted, and reading the output gives the string `"{x:Null}"`, not a null extension

#### Scenario: Unclosed bracket
- **WHEN** the positional parameter of an `EchoExtension` in `Tag` is `"a[b"` and its member registers the bracket pair `[` `]`
- **THEN** the argument is written quoted, and reading the output gives `"a[b"`

### Requirement: Markup extension type names

The writer SHALL write the name of a markup extension type without its `Extension` suffix, in
attribute and element syntax, as System.Xaml `XamlXmlWriter.GetTypeName` does, when the stem is
non-empty. In element syntax it SHALL keep the full name when the short name with the same number of
type arguments resolves to another type of that namespace, so the round trip holds.

#### Scenario: Element syntax without the suffix
- **WHEN** an `x:ArrayExtension` object is written in element syntax
- **THEN** the output element is `x:Array`

#### Scenario: Short name taken by another type
- **WHEN** `EchoExtension` and a type `Echo` are registered in `urn:local` and an `EchoExtension` object is written in element syntax
- **THEN** the output element is `local:EchoExtension` and reading it gives start object `EchoExtension`

#### Scenario: Short name of another arity
- **WHEN** `EchoExtension` and a generic type `Echo` with one type argument are registered in `urn:local` and an `EchoExtension` object is written in element syntax
- **THEN** the output element is `local:Echo`, because the generic `Echo` has another arity

#### Scenario: Empty stem
- **WHEN** a markup extension type named `Extension` in `urn:local` is written in element syntax
- **THEN** the output element is `local:Extension`

### Requirement: Positional parameters in element syntax

When `x:_PositionalParameters` must be in element syntax, the writer SHALL expand them, as
`XamlXmlWriter` does, only when the type has a zero-argument constructor, its positional signature of that
count has as many parameters as the type has members with a constructor argument, and each parameter maps
to such a writable member by name and type. Otherwise it SHALL fail, naming the type and the condition. The
expanded members SHALL be written as any others.

#### Scenario: Reference as a collection item
- **WHEN** a collection item is start object `x:Reference` with the positional parameter `"a"`, and the built-in `x:Reference` maps its one constructor parameter to the writable member `Name`
- **THEN** the output item is `<x:Reference>a</x:Reference>`, because `Name` is the content property, a save transformation outside the exact node-stream round trip

#### Scenario: Type extension as a collection item
- **WHEN** a collection item is start object `x:TypeExtension` with the positional parameter `"local:Gauge"`
- **THEN** the output item is `<x:Type Type="local:Gauge"/>`

#### Scenario: No matching constructor
- **WHEN** a markup extension with two positional parameters must be written in element syntax and its type has no constructor of count 2 whose parameters map to writable members
- **THEN** the writer returns an error that names the type and states that no constructor matches the positional parameters

#### Scenario: Parameter mapped to a read-only member
- **WHEN** a markup extension `PadExtension` with one positional parameter must be written in element syntax, and its one-parameter constructor maps to the member `Size`, which has a getter and no setter
- **THEN** the writer returns an error that names `PadExtension` and states that `Size` is read-only

#### Scenario: More constructor arguments than parameters
- **WHEN** a markup extension with one positional parameter must be written in element syntax, and its type has constructors of count 1 and 2 and two members with a constructor argument
- **THEN** the writer returns an error that names the type and states that no constructor matches the positional parameters, as `XamlXmlWriter` compares the two counts

#### Scenario: No zero-argument constructor
- **WHEN** a markup extension with one positional parameter must be written in element syntax and its type has no zero-argument constructor
- **THEN** the writer returns an error that names the type and states that it has no zero-argument constructor

### Requirement: Indentation

The writer SHALL take a setting that indents output with two spaces per level and LF line breaks. It
SHALL insert indentation only where the reader discards it: never inside a white-space significant
collection, a preserved scope or mixed content, and never into a string value, which it writes
inline. Without the setting it SHALL add no white space between elements.

#### Scenario: Indented nesting
- **WHEN** start object `Panel` holding one `Button` item is written with indentation
- **THEN** the `Button` element is on its own line after an LF, indented by two spaces, and `</Panel>` is on the next line

#### Scenario: Mixed content
- **WHEN** a `Paragraph` whose `Inlines` collection is white-space significant holds a `Run` and the string `"x"` and is written with indentation
- **THEN** no white space is added between the `Run` element and the text `x`

### Requirement: Preserved white space

The writer SHALL add `xml:space="preserve"` to an object element when normalization would change text in
its content or its property elements, unless it is in scope already. A value whose element text rereading
would discard or that conflicts with an explicit `xml:space="default"` of the object SHALL be an attribute,
or, where it cannot be one, a property element if that keeps the text, else an error.

#### Scenario: Leading spaces in content
- **WHEN** the content member of `Button` has the value `"  OK"` and the stream has no `xml:space` directive
- **THEN** the output is `<Button xml:space="preserve">  OK</Button>` and reading it gives the value `"  OK"`

#### Scenario: Carriage return
- **WHEN** the content member of `Button` has the value `"a\rb"`
- **THEN** the output writes the carriage return as a character reference and reading it gives `"a\rb"`

#### Scenario: White-space-only content stays an attribute
- **WHEN** the content member `Content` of `Button`, of type `x:Object`, has the value `"   "`
- **THEN** the output is `<Button Content="   "/>`, because rereading discards white-space-only element text for a member that is not `x:String`

#### Scenario: Explicit default keeps an attribute
- **WHEN** a `Button` holds the directive `xml:space` with `"default"` and the content value `"  OK"`
- **THEN** the output writes `Content="  OK"` as an attribute, and reading it gives `"  OK"`

#### Scenario: Preserved scope
- **WHEN** start object `Panel` holds `xml:space` with `"preserve"`, a `Label` in `Child` and then `Tag` with `"  a"`
- **THEN** `Tag` is the property element `<Panel.Tag>  a</Panel.Tag>`, and reading the output gives the same node stream

#### Scenario: White space beside a trimming element
- **WHEN** a `Paragraph` whose `Inlines` collection is white-space significant holds the items `"a "` and `LineBreak`, and `LineBreak` trims surrounding white space
- **THEN** the `Paragraph` element has `xml:space="preserve"`, because rereading would trim `"a "`

#### Scenario: Text in a property element after an element
- **WHEN** start object `Panel` holds the member `Child` with a `Label` object and then the member `Tag` with `"  a"`, and no `xml:space` is in scope
- **THEN** the `Panel` element has `xml:space="preserve"`, `Tag` is the property element `<Panel.Tag>  a</Panel.Tag>`, and reading the output gives the same members

#### Scenario: Later item with a run of spaces
- **WHEN** a `Paragraph` whose `Inlines` collection is white-space significant holds the items `Run` and `"a  b"` and no `xml:space` is in scope
- **THEN** the `Paragraph` element has `xml:space="preserve"`, and reading the output gives the same items

#### Scenario: White space beside the element of a key
- **WHEN** start object `x:String` holds `x:_Initialization` with a tab and then `x:Key` with an `x:Int32` object, and no `xml:space` is in scope
- **THEN** the output has `xml:space="preserve"` and the tab behind the `x:Key` element, and reading it gives the same text and key

### Requirement: Text that element form loses

Two text values in a row, and an empty text value that cannot be an attribute, SHALL be errors, because
they reread as one value and as none. The writer SHALL write empty `x:_Initialization` text as a start tag
and an end tag, and SHALL fail for it when the reader gives an object without members for that, except for
`x:String`, which loads as `""` either way.

#### Scenario: Adjacent text values
- **WHEN** a collection of `x:String` holds the items `"a"` and `"b"` as two value nodes
- **THEN** the writer returns an error that names the second value node and no document

#### Scenario: Empty text after an element
- **WHEN** start object `Panel` holds a get object with a `Label` in `Children` and then `Tag` with `""`
- **THEN** the writer returns an error that names the value node, because `<Panel.Tag></Panel.Tag>` rereads as a member without a value

#### Scenario: Empty text after an object that braces can hold
- **WHEN** start object `Panel` holds a `Label` in `Child` and then `Tag` with `""`
- **THEN** the output is `<Panel Child="{Label}" Tag=""/>`, and reading it gives the same node stream

#### Scenario: Empty initialization text
- **WHEN** `local:Point` has a type converter and no zero-parameter constructor, and start object `local:Point` holds `x:_Initialization` `""`
- **THEN** the output is `<local:Point></local:Point>`, not `<local:Point/>`, and reading it gives the same node stream

#### Scenario: Empty string object
- **WHEN** a collection item is start object `x:String` with `x:_Initialization` `""`
- **THEN** the output item is `<x:String></x:String>`, which loads as `""`

### Requirement: Round trip

For reader streams the writer accepts, rereading SHALL give an equal stream, except for an added
`xml:space`, added namespace declarations, their order on one element and a paired attached event
("Attached event spelling"). A member set twice or two prefixes for one URI on one element SHALL fail.
Other streams may also differ by a moved attribute-only directive, an empty get object, `x:Null` for
null, an empty `x:String` and positional expansion.

#### Scenario: Round trip of property elements, collections and markup extensions
- **WHEN** a document with property elements, a collection, a generic type, a markup extension and `xml:space="preserve"` text is read, written and read again
- **THEN** the second node stream equals the first node stream

#### Scenario: Member set twice fails writing
- **WHEN** the reader's stream of `<Button Content="A"><Button.Content>B</Button.Content></Button>`, which holds two start members `Content` on the `Button`, is written
- **THEN** the writer returns an error that names the member `Content` and no document

#### Scenario: Generated directive prefix on a child
- **WHEN** a hand-built stream declares `""` for the 2006 XAML language namespace, `x` for `urn:other` and `ui` for `urn:ui` before the root start object `Button`, whose member `Tag` holds start object `x:String` with `x:_Initialization` `"b"` and then the directive `x:Uid` `"a"`, and the stream is written and the output read again
- **THEN** the `String` element inherits the default declaration, the writer declares `p` for the 2006 XAML language namespace on it, because `x` is bound to `urn:other`, and writes `p:Uid="a"`, and the reread stream equals the hand-built one after ignoring the generated `xmlns:p` declaration

#### Scenario: Declaration order is not compared
- **WHEN** `<Button xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" xmlns="urn:ui"/>` is read, written and read again
- **THEN** the output declares `xmlns` before `xmlns:x`, and the two node streams are equal when the declarations on one element are compared as a set

#### Scenario: Round trip with an unknown member
- **WHEN** `<Button xmlns="urn:ui" Colour="Red"/>` is read with a schema context in which `Button` has no member `Colour`, written and read again
- **THEN** the output is `<Button xmlns="urn:ui" Colour="Red"/>`, and the second node stream equals the first, both holding `Member(Button, Colour)` with `"Red"`

#### Scenario: Added preservation
- **WHEN** the stream of `<Button Content="  OK"/>` with no `xml:space` directive is written and the output read again
- **THEN** the second node stream equals the first except for the `xml:space` directive with `"preserve"` on `Button`

#### Scenario: Round trip of unknown content
- **WHEN** `<Slider>a<Label/>b</Slider>` and `<Slider><Slider.Parts><Label/><Label/></Slider.Parts></Slider>` are read with a schema context in which `Slider` is not registered, written and read again
- **THEN** the output equals the documents with their declarations, and the second node streams equal the first

### Requirement: Output that rereads as another node

Where the output of `XamlXmlWriter` would reread as another type, member or value, the writer SHALL use
a form that rereads as the same node, and SHALL return an error that names the node when no form does.

#### Scenario: Directive in the namespace of its extension
- **WHEN** a collection item is start object `EchoExtension`, which has the member `Count`, with `Directive(urn:local, Count)` `"1"`
- **THEN** the writer returns an error that names the directive, because `local:Count` on a `local:Echo` element rereads as the member `Count`

#### Scenario: Get object that rereads as an assigned value
- **WHEN** `Tags` is a writable member of the collection type `TagList`, whose items are `x:Object`, and a stream holds a get object in `Tags` with a `TagList` as its first item
- **THEN** the writer returns an error that names the get object, because rereading assigns that `TagList` to `Tags`

#### Scenario: Attached member with an instance member of its name
- **WHEN** `Grid` registers the member `Row` and the attached member `Row`, and start object `Grid` holds `Attached(Grid, Row)` with `"1"`
- **THEN** the writer returns an error that names `Row`, because `Grid.Row` on a `Grid` rereads as the instance member

### Requirement: Writer modes

The writer SHALL take a mode, `RoundTrip` by default (Owner, 2026-12-02). In the mode `SystemXaml` it
SHALL choose forms, prefixes, quoting and `xml:space` and report errors as `XamlXmlWriter` does, even where
the output rereads as other nodes or not at all. Only these requirements apply in it: "Write well-formed
XAML", "Value payloads", "Generic type names", "Escaped braces", "Indentation", "Namespace declaration
conflicts", "Unknown names" and "Unwritable streams".

#### Scenario: Extension in content in the SystemXaml mode
- **WHEN** the stream of `<Button Content="{local:Echo a}"/>` is written in the mode `SystemXaml`, and `EchoExtension` has a zero-parameter constructor and a one-parameter constructor whose parameter maps to its member `Count`
- **THEN** the output is `<Button><local:Echo Count="a"/></Button>`

#### Scenario: Text in a property element in the SystemXaml mode
- **WHEN** start object `Panel` holds the member `Child` with a `Label` object and then the member `Tag` with `"  a"`, and the mode is `SystemXaml`
- **THEN** the writer returns an error that names the value node and states that `xml:space="preserve"` cannot be written on a member

#### Scenario: Later item in the SystemXaml mode
- **WHEN** a `Paragraph` whose `Inlines` collection is white-space significant holds the items `Run` and `"a  b"`, and the mode is `SystemXaml`
- **THEN** the writer returns an error that names the value node, as `XamlXmlWriter` reports `WhiteSpaceInCollection`

#### Scenario: Shadowed prefix in the SystemXaml mode
- **WHEN** the stream of the scenario "Shadowed prefix" is written in the mode `SystemXaml`
- **THEN** the writer declares a new prefix for `urn:ui` on the `Button`, as `XamlXmlWriter.FindPrefix` does

#### Scenario: Member without values in the SystemXaml mode
- **WHEN** start object `Button` holds `x:Arguments` without values and the mode is `SystemXaml`
- **THEN** the writer returns an error that names the end member, as `XamlXmlWriter` allows no end member there

#### Scenario: Empty stem in the SystemXaml mode
- **WHEN** a markup extension type named `Extension` is written in element syntax in the mode `SystemXaml`
- **THEN** the writer returns an error that names the start object, because the name without its suffix is not an NCName

#### Scenario: Name alias in both modes
- **WHEN** start object `Box`, whose member `Name` is the alias of `x:Name`, holds `Tag` with `"a"` and then `Name` with `"b"`
- **THEN** the mode `SystemXaml` writes `<Box Tag="a" Name="b"/>`, and the mode `RoundTrip` writes `Name` as a property element

#### Scenario: Suffix in both modes
- **WHEN** `EchoExtension` and a type `Echo` are registered in `urn:local` and an `EchoExtension` object is written in element syntax
- **THEN** the mode `SystemXaml` writes `local:Echo`, and the mode `RoundTrip` writes `local:EchoExtension`

#### Scenario: Empty text after an element in the SystemXaml mode
- **WHEN** start object `Panel` holds a `Label` in `Child` and then `Tag` with `""`, and the mode is `SystemXaml`
- **THEN** the output writes an empty property element `Panel.Tag` and the writer returns no error

#### Scenario: Literal extension text in the SystemXaml mode
- **WHEN** the positional parameter of an `EchoExtension` in `Tag` is the string `"{x:Null}"` and the mode is `SystemXaml`
- **THEN** before XML escaping the attribute value is `{local:Echo "{x:Null}"}`, which rereads as a nested extension

#### Scenario: Forbidden character in the SystemXaml mode
- **WHEN** the member `Tag` has the string value `"a\u{0}b"` and the mode is `SystemXaml`
- **THEN** the writer returns an error that names the value node and its index, and no document

### Requirement: Attached event spelling

The writer SHALL spell an `Attached(Owner, Name)` event member `Owner.Name`. On an element whose type
is assignable to `Owner`, rereading resolves that spelling to `Owner`'s instance member first, as
System.Xaml does. The writer SHALL allow that only when the instance member is the `Event` member
paired with it ("Paired event members") and the object does not set it; when the spelling would bind
another member or adder, or set a member twice, writing SHALL fail naming the member.

#### Scenario: Paired attached event reread as the instance member
- **WHEN** `ButtonBase` registers `add_paired_event_member("Click", adder=a)`, `Button` and `SpecialButton` derive from `ButtonBase`, and the reader's stream of `<Button SpecialButton.Click="OnOk"/>`, which holds `Attached(ButtonBase, Click)`, is written and the output read again
- **THEN** the output writes `ButtonBase.Click="OnOk"`, and the reread stream equals the first except that it holds `Member(ButtonBase, Click)` in place of `Attached(ButtonBase, Click)`, both members having the adder `a`

#### Scenario: Two independent adders
- **WHEN** `ButtonBase` registers `add_event_member("Click", adder=a)` and `add_event_member("Click", adder=b, attached=true)` in two calls, `Button` and `SpecialButton` derive from `ButtonBase`, and the reader's stream of `<Button SpecialButton.Click="OnOk"/>`, which holds `Attached(ButtonBase, Click)`, is written
- **THEN** the writer returns an error that names the member `Click`, because `ButtonBase.Click` on a `Button` would reread as the `Event` member with the adder `a`, which is not paired with it, and no document

#### Scenario: Event respelling that would duplicate a member
- **WHEN** `ButtonBase` registers `add_paired_event_member("Click", adder=a)`, `Button` and `SpecialButton` derive from `ButtonBase`, and the reader's stream of `<Button Click="OnFirst" SpecialButton.Click="OnSecond"/>`, which holds `Member(ButtonBase, Click)` and `Attached(ButtonBase, Click)`, is written
- **THEN** the writer returns an error that names the member `Click`, because `ButtonBase.Click` on a `Button` rereads as the instance member already set, and no document

### Requirement: Namespace declaration conflicts

As `XamlXmlWriter` keeps one prefix map and one namespace map per element (Owner, 2026-12-01), a
second declaration of a prefix on one element, a second prefix for one URI on one element, and a
declaration of the prefix `xml` or one that breaks Namespaces in XML 1.0 (`xmlns` misuse, or an empty URI
for a non-empty prefix) SHALL be errors. One URI under different prefixes on different elements SHALL be
allowed.

#### Scenario: Duplicate prefix
- **WHEN** the stream declares `p` for `urn:a` and `p` for `urn:b` before one start object
- **THEN** the writer returns an error that names the second declaration and no document

#### Scenario: Two prefixes for one URI
- **WHEN** the stream declares `a` and `b` for `urn:ui` before one start object
- **THEN** the writer returns an error that names the second declaration and states that `urn:ui` already has a prefix on that element, and no document

#### Scenario: One URI on nested elements
- **WHEN** the stream declares `a` for `urn:ui` before the root and `b` for `urn:ui` before a nested start object
- **THEN** the output declares `xmlns:a="urn:ui"` on the root and `xmlns:b="urn:ui"` on the nested element

### Requirement: Unknown names

The writer SHALL write a type, member or directive that the schema context does not resolve by its
name and namespace, as `XamlXmlWriter` writes every type and member (Owner, 2026-12-01): a start
object as an element, `Member(owner, name)` as an attribute or a property element of its element,
`Attached(owner, name)` as `Owner.name`, a directive as a known one, `UnknownDirective` as an attribute
(in `RoundTrip` an error for a value that cannot be one) and `x:_UnknownContent` as element content.

#### Scenario: Unknown type with an unknown member and content
- **WHEN** the stream of `<Slider Value="3">a</Slider>` in `urn:ui` is written, `Slider` is not registered, and its nodes hold `Member(Slider, Value)` with `"3"` and `x:_UnknownContent` with `"a"`
- **THEN** the output is `<Slider Value="3">a</Slider>` with the declarations, and reading it gives the same node stream

#### Scenario: Unknown attached member
- **WHEN** start object `Button` holds `Attached(Grid, Span)` with `"2"` and `Grid` registers no `Span`
- **THEN** the output attribute is `Grid.Span="2"`

#### Scenario: Directive in a disallowed location
- **WHEN** the reader's stream of `<Page x:Members="a"/>` holds `UnknownDirective(http://schemas.microsoft.com/winfx/2006/xaml, Members)` with `"a"`, and it is written and read again
- **THEN** the output attribute is `x:Members="a"`, and the second node stream equals the first

### Requirement: Unwritable streams

The writer SHALL return an error, and no partial output, for a get object in a member whose type is
not a collection or dictionary, a cardinality violation, a member assigned twice on one object, a name
that is not an NCName, a lone surrogate (checked as UTF-16 units) or an out-of-order closing node.
`close()` with open frames SHALL commit a pending member value and complete the open members and
objects in order (Owner, 2026-12-01; `XamlXmlWriter` drops a pending attribute value on dispose).

#### Scenario: Closing with open frames
- **WHEN** the writer receives start object `Button`, start member `Tag` and value `"a"`, and is then closed
- **THEN** the output is `<Button Tag="a"/>`

#### Scenario: Out-of-order closing node
- **WHEN** the writer receives start object `Button` and then end member
- **THEN** the writer returns an error that names the end member node and its index, and no document

#### Scenario: Lone surrogate
- **WHEN** the member `Tag` has a string value holding the lone UTF-16 unit `0xD800`
- **THEN** the writer returns an error that names the value node, and no document

#### Scenario: Get object on a scalar member
- **WHEN** start object `Button` holds start member `Tag` and then a get object, and `x:Object`, the type of `Tag`, is not a collection or dictionary type
- **THEN** the writer returns an error that names the get object node, and no document
