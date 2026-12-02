## Purpose

Defines how a XAML node stream is written as a XAML document in a `String`, in the style of
System.Xaml `XamlXmlWriter`.

Unless a scenario says otherwise, types live in `urn:ui` and the stream declares `""` for `urn:ui`,
`x` for the 2006 XAML language namespace and `local` for `urn:local` before the root. `Button`'s
content property is `Content`, of type `x:Object`; `Tag`, of type `x:Object`, is not a content
property of any type; `Panel`'s content property is the collection `Children`.

## ADDED Requirements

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
- **THEN** the writer returns the document without stack overflow, and reading it gives the same node stream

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

The writer SHALL use attribute syntax for a member only where rereading preserves member order, as
`XamlXmlWriter` does, and property element or content syntax otherwise.

#### Scenario: Attribute syntax for a string member
- **WHEN** start object `Button` holds only the member `Tag` with `"OK"`
- **THEN** the output is `<Button Tag="OK"/>`

#### Scenario: Attribute after element content
- **WHEN** start object `Panel` holds the member `Child` with a `Label` object and then the member `Width` with `"3"`
- **THEN** `Width` is written as a property element after `Panel.Child`, so rereading keeps the member order

### Requirement: Content property in text form

The writer SHALL write a content member's objects, and its nonempty text when `x:String` is assignable
to the member's type, as element content, as `XamlXmlWriter` does. It SHALL use an attribute for a
content member only for `""` or a value whose type does not accept strings. Implicit directives
(`x:_Items`, `x:_Initialization`, `x:_PositionalParameters`, `x:_UnknownContent`) and collection
directives SHALL never be attributes.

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

The writer SHALL resolve every emitted name against its actual scope, nested type arguments included,
and reuse a declaration in scope for any URI of a type. For a namespace with none, it SHALL declare one
on the current element as System.Xaml does: the empty prefix if never used for another namespace,
else the preferred prefix, else `p`, numbered past prefixes used for other namespaces.

#### Scenario: Default prefix first
- **WHEN** a stream with no namespace declarations has start object `Button` in `urn:ui` and `urn:ui` has the preferred prefix `ui`
- **THEN** the output is `<Button xmlns="urn:ui"/>`

#### Scenario: Preferred prefix when the default is taken
- **WHEN** a stream declares `""` for `urn:other` on the root, and a nested `Button` in `urn:ui` has no declaration and `urn:ui` has the preferred prefix `ui`
- **THEN** the `Button` element is written as `ui:Button` with `xmlns:ui="urn:ui"`

#### Scenario: Generated prefix
- **WHEN** the same stream is written and `urn:ui` has no preferred prefix
- **THEN** the output declares `p` for `urn:ui` on the `Button` element, and reading the output gives start object `Button` in `urn:ui`

#### Scenario: Declaration of another URI of the type
- **WHEN** `Button` is registered under `urn:ui` and `urn:ui-legacy`, and the stream declares only `urn:ui-legacy` as the default namespace
- **THEN** the output writes `<Button>` in the default namespace and declares nothing more

### Requirement: Directive prefixes

Directive attributes, `x:TypeArguments` and directives inside `{…}` SHALL use a non-empty prefix,
because an unprefixed attribute has no namespace (Namespaces in XML 1.0 §6.2). The writer SHALL reuse
an in-scope non-empty prefix whose URI resolves the directive to the same identity, else declare `x`
for the XAML language namespace, else `p`, numbered `1`, `2`, … past prefixes used for other namespaces.

#### Scenario: Directive under the 2009 URI
- **WHEN** the stream declares `x` for `http://schemas.microsoft.com/winfx/2009/xaml` and holds the directive `x:Name` of the XAML language namespace
- **THEN** the output writes `x:Name` with the 2009 declaration and declares no 2006 namespace

#### Scenario: XAML language namespace only as the default
- **WHEN** the stream declares only `""` for the 2006 XAML language namespace, `x` for `urn:other` and `ui` for `urn:ui` before the root start object `Button`, whose member `Tag` holds start object `x:String` with the directive `x:Uid` `"a"` and `x:_Initialization` `"b"`
- **THEN** the `String` element inherits the default declaration, the output declares `p` for the 2006 XAML language namespace on it, not on the element that declares `""`, and writes the directive as `p:Uid="a"`, and reading it gives the same node stream with the added declaration of `p`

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
namespace scope. Generic extensions, outer or nested, SHALL use element syntax. If the stream cannot be
represented the writer SHALL report an error.

#### Scenario: Nested extensions as an attribute
- **WHEN** the member `Tag` holds an `x:TypeExtension` whose positional parameter is `"local:Gauge"`
- **THEN** the output attribute is `Tag="{x:Type local:Gauge}"`

#### Scenario: Short name taken in curly syntax
- **WHEN** `Echo` and `EchoExtension` are both registered markup extensions in `urn:local` and the member `Tag` holds an `Echo` object
- **THEN** the output writes `Tag` in element syntax, because `{local:Echo}` resolves to `EchoExtension` first

#### Scenario: Generic extension
- **WHEN** the member `Tag` holds a generic markup extension `Wrap` with the type argument `x:String`
- **THEN** the output writes `Tag` as a property element holding a `local:Wrap` element with `x:TypeArguments="x:String"`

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

When a markup extension with `x:_PositionalParameters` must be written in element syntax, the writer
SHALL expand them only when the type has a zero-argument constructor and a unique constructor of that
count whose parameters all map by constructor-argument name and type to writable members, as
`XamlXmlWriter` does (`x:Type` of count 1 maps to `Type`). Otherwise it SHALL fail, naming the type
and the failed condition.

#### Scenario: Reference as a collection item
- **WHEN** a collection item is start object `x:Reference` with the positional parameter `"a"`, and the built-in `x:Reference` maps its one constructor parameter to the writable member `Name`
- **THEN** the output item is `<x:Reference Name="a"/>`, a save transformation outside the exact node-stream round trip

#### Scenario: Type extension as a collection item
- **WHEN** a collection item is start object `x:TypeExtension` with the positional parameter `"local:Gauge"`
- **THEN** the output item is `<x:Type Type="local:Gauge"/>`

#### Scenario: No matching constructor
- **WHEN** a markup extension with two positional parameters must be written in element syntax and its type has no constructor of count 2 whose parameters map to writable members
- **THEN** the writer returns an error that names the type and states that no constructor matches the positional parameters

#### Scenario: Parameter mapped to a read-only member
- **WHEN** a markup extension `PadExtension` with one positional parameter must be written in element syntax, and its one-parameter constructor maps to the member `Size`, which has a getter and no setter
- **THEN** the writer returns an error that names `PadExtension` and states that no constructor matches the positional parameters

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

The writer SHALL write significant white space as element text with `xml:space="preserve"` where it is
needed. A value whose element text rereading would discard (white-space-only text in a content member
whose type is not `x:String`) or that would conflict with an explicit `xml:space="default"` SHALL stay
an attribute.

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

### Requirement: Unpreservable white space

Significant white space in a property element after element children, or in a later item of a
white-space significant collection, without `xml:space="preserve"` in scope SHALL be an error, as
`XamlXmlWriter` reports `CannotWriteXmlSpacePreserveOnMember` and `WhiteSpaceInCollection`.

#### Scenario: Forced element text
- **WHEN** start object `Panel` holds the member `Child` with a `Label` object and then the member `Tag` with `"  a"`, which must be a property element, and no `xml:space="preserve"` is in scope
- **THEN** the writer returns an error that names the value node and states that `xml:space="preserve"` cannot be written on a member

### Requirement: Round trip

For balanced reader streams the writer accepts, unknown names included, rereading the output SHALL
give an equal stream, except for an added `xml:space`, added namespace declarations, declaration
order on one element and an `AttachedEvent` member reread as its paired `Event` member ("Attached
event spelling"). A member set twice or two prefixes for one URI on one element SHALL fail writing.
Positional expansion is not a round trip.

#### Scenario: Round trip of property elements, collections and markup extensions
- **WHEN** a document with property elements, a collection, a generic type, a markup extension and `xml:space="preserve"` text is read, written and read again
- **THEN** the second node stream equals the first node stream

#### Scenario: Member set twice fails writing
- **WHEN** the reader's stream of `<Button Content="A"><Button.Content>B</Button.Content></Button>`, which holds two start members `Content` on the `Button`, is written
- **THEN** the writer returns an error that names the member `Content` and no document

#### Scenario: Generated directive prefix on a child
- **WHEN** a hand-built stream declares `""` for the 2006 XAML language namespace, `x` for `urn:other` and `ui` for `urn:ui` before the root start object `Button`, whose member `Tag` holds start object `x:String` with the directive `x:Uid` `"a"` and `x:_Initialization` `"b"`, and the stream is written and the output read again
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
declaration that breaks Namespaces in XML 1.0 (`xml` or `xmlns` misuse, or an empty URI for a
non-empty prefix) SHALL be errors. One URI under different prefixes on different elements SHALL be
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
`Attached(owner, name)` as `Owner.name`, a directive with a non-empty prefix, `UnknownDirective` as a
prefixed attribute (an error for a non-text value) and `x:_UnknownContent` as element content.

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
