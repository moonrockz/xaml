# xaml-text-reader Specification

## Purpose
Defines how a XAML document in a `String` is read into a XAML node stream, in the style of System.Xaml
`XamlXmlReader`, with white-space processing, source positions and diagnostics for malformed XML and
XAML errors.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`, and the
registered types live in `urn:ui` (`Button`, `Panel`, `Label`, `Thickness`, `Grid`, `Pen`) and
`urn:local`. `Button` has the content property `Content`; `Panel` has the content property `Children`;
`Grid` has the attached property `Row`.

## Requirements

### Requirement: XAML syntax forms

The XAML text reader SHALL read object elements, attribute syntax, property element syntax
(`<Button.Content>`), content property syntax, collection syntax, attached member syntax
(`Grid.Row="1"`), directive attributes and elements, namespace declarations and markup extension
syntax into node streams as [MS-XAML-2017] and System.Xaml `XamlXmlReader` describe.

#### Scenario: Property element and attribute give the same nodes
- **WHEN** `<Button Content="OK"/>` and `<Button><Button.Content>OK</Button.Content></Button>` are read with the same schema context
- **THEN** both node streams contain start member `Content`, value `"OK"`, end member inside the `Button` object

#### Scenario: Content property
- **WHEN** `<Button>OK</Button>` is read
- **THEN** the node stream contains start member `Content`, value `"OK"`, end member

#### Scenario: Markup extension
- **WHEN** `<Button Tag="{x:Null}"/>` is read
- **THEN** the member `Tag` contains a start object `x:NullExtension` and an end object instead of a string value

#### Scenario: Directive in element form
- **WHEN** `<Thickness><x:Arguments><x:Double>4</x:Double></x:Arguments></Thickness>` is read
- **THEN** the node stream contains start member `x:Arguments` holding one `x:Double` object

### Requirement: Node spans

The text reader SHALL give every node it yields a `source_span()`: a namespace declaration its `xmlns`
attribute; a start object its start tag; a start member, value and end member from an attribute the
attribute, its value or the markup-extension token; text values the text run; implicit members the
content that caused them; an end object its end tag or empty-element tag.

#### Scenario: Spans of an attribute's nodes
- **WHEN** `<Button xmlns="urn:ui"\n  Content="OK"/>` is read
- **THEN** every node has a span; the start object's span starts at line 1, column 1, offset 0, and the value `"OK"` has line 2 with the UTF-16 range of `OK`

#### Scenario: Spans of implicit content
- **WHEN** `<Panel><Button/></Panel>` is read
- **THEN** the implicit start member `Children` has the span of the `Button` element, and the end object of `Panel` has the span of `</Panel>`

### Requirement: Attribute order

On each object element the reader SHALL order attributes as construction directives, other
directives, the `x:Name` alias, then other attributes. It SHALL move construction-directive elements
ahead of the first instancing member, up to the first instancing member after the attributes, implicit
content included. Every member except construction directives and `x:Key` is instancing, as in
System.Xaml's `NodeStreamSorter`.

#### Scenario: Attribute order
- **WHEN** `<local:Box Width="2" Name="b" x:Uid="u" x:FactoryMethod="Make"/>` is read and `Name` is the `x:Name` alias of `Box`
- **THEN** the members follow in the order `x:FactoryMethod`, `x:Uid`, `Name`, `Width`

#### Scenario: Construction directive element after attributes
- **WHEN** `<Pen Thickness="2"><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>` is read and loaded
- **THEN** the `x:Arguments` member precedes `Thickness` in the node stream, and loading constructs the `Pen` from the argument before setting `Thickness`

#### Scenario: Construction directive element after a property element
- **WHEN** `<Pen><Pen.Brush><local:Brush/></Pen.Brush><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>` is loaded, and `Pen` also has a constructor without parameters
- **THEN** the reader keeps `x:Arguments` after `Brush`, and the object writer reports a late construction-directive error that covers `<x:Arguments>`

#### Scenario: Construction directive element after implicit content
- **WHEN** `<Panel><Button/><x:Arguments><x:Double>1</x:Double></x:Arguments></Panel>` is read
- **THEN** the reader keeps `x:Arguments` after the implicit `Children` member

#### Scenario: Construction directive element after directives
- **WHEN** `<Pen x:Key="k" x:Name="p"><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>` is read
- **THEN** the members follow in the order `x:Key`, `x:Arguments`, `x:Name`

### Requirement: Member resolution

For `Owner.Member` on an element, the reader SHALL resolve on the element's closed type when the
element is generic and `Owner` names its generic type. When that finds nothing, it SHALL use the
non-generic `Owner`: when the element's type is assignable to it, its instance member (property, then
event), then its attachable member; otherwise only its attachable member, as System.Xaml
`XamlContext.GetDottedProperty` does.

#### Scenario: Qualified inherited member
- **WHEN** `<Button ContentControl.Content="OK"/>` is read and `Button` derives from `ContentControl`
- **THEN** the member is the instance member `Content` of `ContentControl`

#### Scenario: Qualified attached member on an unrelated type
- **WHEN** `<Button Grid.Row="1"/>` is read
- **THEN** the member is the attached member `Row` of `Grid`

#### Scenario: Qualified member of a generic element
- **WHEN** `<local:List x:TypeArguments="x:String" local:List.Capacity="4"/>` is read
- **THEN** `Capacity` resolves on `List(x:String)`

#### Scenario: Non-generic owner of the same name
- **WHEN** `<local:List x:TypeArguments="x:String" local:List.Sort="Up"/>` is read, the generic `List` has no member `Sort` and a non-generic `List` has the attached member `Sort`
- **THEN** the member is the attached member `Sort` of the non-generic `List`

### Requirement: Unqualified member resolution

An unqualified attribute SHALL resolve the element type's instance member, then its attachable member.
Two spellings that resolve to one member on one object SHALL both be emitted, with no reader
diagnostic; loading reports the duplicate, as System.Xaml's object writer does (Owner, 2026-12-01).

#### Scenario: Unqualified attachable member
- **WHEN** `<Grid Row="0"/>` is read and `Grid` has no instance member `Row`
- **THEN** the member is the attached member `Row` of `Grid`

#### Scenario: Two spellings of one member
- **WHEN** `<Button Content="A" Button.Content="B"/>` is read
- **THEN** the node stream holds two start members `Content` on the `Button` and the reader reports no diagnostic

#### Scenario: Two spellings of one event
- **WHEN** `<Button Click="A" Button.Click="B"/>` is read and `Button` has a member `Click` of kind `Event`
- **THEN** both resolve to the same instance event, the node stream holds two start members `Click` on the `Button`, and the reader reports no diagnostic

### Requirement: Collection content

The reader SHALL emit `x:_Items` directly for the content of collection and dictionary objects. For a
collection or dictionary member, it SHALL apply System.Xaml's collection preamble (`XamlPullParser`)
to choose a get object with `x:_Items` or direct assignment of the content.

#### Scenario: Items of a read-only collection member
- **WHEN** `Panel` has the content property `Children`, a collection member with a getter, and `<Panel><Button/><Button/></Panel>` is read
- **THEN** the node stream contains start member `Children`, get object, start member `x:_Items`, two `Button` objects, end member, end object, end member

#### Scenario: Direct assignment to a writable collection member
- **WHEN** `<Panel><Panel.Children><local:ButtonList/></Panel.Children></Panel>` is read, `Children` is writable and `ButtonList` is assignable to the type of `Children`
- **THEN** the node stream contains start member `Children`, start object `ButtonList`, end object, end member, and no get object

#### Scenario: Items of a collection object
- **WHEN** `<local:StringList><x:String>a</x:String><x:String>b</x:String></local:StringList>` is read and `StringList` is a collection type
- **THEN** the `StringList` object holds start member `x:_Items` with the two `x:String` objects and no get object

### Requirement: Initialization text

If no string-accepting content member applies, nothing has forced construction and the type has a type
converter, the reader SHALL emit the normalized text, or the `xml:space`-preserved text, as
`x:_Initialization`. `<T></T>` with no content, a type converter and no zero-parameter constructor SHALL
get `x:_Initialization` `""`; `<T/>` SHALL NOT, and neither SHALL a type without a converter, as
System.Xaml `XamlPullParser` does.

#### Scenario: Primitive element
- **WHEN** `<x:Int32>5</x:Int32>` is read
- **THEN** the node stream is start object `x:Int32`, start member `x:_Initialization`, value `"5"`, end member, end object

#### Scenario: Converter-backed collection item
- **WHEN** `<local:PointList><local:Point> 1 2 </local:Point></local:PointList>` is read and `Point` has a type converter, no content property and no zero-parameter constructor
- **THEN** the item is start object `Point`, start member `x:_Initialization`, value `"1 2"`, end member, end object

#### Scenario: Preserved initialization text
- **WHEN** `<local:Point xml:space="preserve"> 1 2 </local:Point>` is read
- **THEN** the `x:_Initialization` value is `" 1 2 "`

#### Scenario: Empty element forms
- **WHEN** `<local:Point></local:Point>`, `<local:Point/>`, `<x:Int32></x:Int32>` and `<x:Object></x:Object>` are read, and primitive value types and `x:Object` have zero-parameter constructors
- **THEN** the first has `x:_Initialization` with `""`, and the others have no `x:_Initialization` member

#### Scenario: Empty element without a converter
- **WHEN** `<local:Size></local:Size>` is read and `Size` has no type converter and no zero-parameter constructor
- **THEN** the `Size` object has no `x:_Initialization` member

### Requirement: Namespace declarations on property elements

An `xmlns` attribute on a property element SHALL be an error diagnostic at the attribute's source
range, as System.Xaml `XamlXmlReader` and Avalonia reject it (Owner, 2026-12-01). MAUI accepts it;
that is a recorded difference.

#### Scenario: Prefix declared on a property element
- **WHEN** `<Button><Button.Content xmlns:y="urn:y"><y:Label/></Button.Content></Button>` is read
- **THEN** the reader reports an error diagnostic whose range covers the `xmlns:y` attribute

### Requirement: Declaration of the prefix xml

A declaration of the prefix `xml` for its own namespace SHALL have no node and SHALL change nothing else on an
object element, because the prefix is bound in every document.

#### Scenario: Declared on the root
- **WHEN** `<Button xmlns:xml="http://www.w3.org/XML/1998/namespace" xml:lang="en"/>` is read
- **THEN** the node stream is that of `<Button xml:lang="en"/>`, and the text writer writes it

### Requirement: Property element placement and content targets

Any attribute on a property element or directive element SHALL be an error, as SHALL a property element
at the root or nested directly in another property element. Content on a type with no content property,
collection or eligible `x:_Initialization`, an unknown type included, SHALL be emitted as the member
`x:_UnknownContent` with no reader diagnostic, as System.Xaml's `XamlPullParser` does (Owner,
2026-12-01); loading reports it.

#### Scenario: Attribute on a property element
- **WHEN** `<Button><Button.Content Width="3">OK</Button.Content></Button>` is read
- **THEN** the reader reports an error diagnostic whose range covers the `Width` attribute

#### Scenario: Attribute on a directive element
- **WHEN** `<Thickness><x:Arguments Mode="1"><x:Double>4</x:Double></x:Arguments></Thickness>` is read
- **THEN** the reader reports an error diagnostic whose range covers the `Mode` attribute

#### Scenario: Property element at the root
- **WHEN** `<Button.Content xmlns="urn:ui">OK</Button.Content>` is read
- **THEN** the reader reports an error diagnostic that covers the `Button.Content` element

#### Scenario: Property element inside a property element
- **WHEN** `<Button><Button.Content><Button.Tag>x</Button.Tag></Button.Content></Button>` is read
- **THEN** the reader reports an error diagnostic that covers the `Button.Tag` element

#### Scenario: Content without a target
- **WHEN** `<local:Box>hello</local:Box>` is read and `Box` has no content property, is not a collection and has no type converter
- **THEN** the `Box` object holds start member `x:_UnknownContent` with the value `"hello"`, and the reader reports no diagnostic

### Requirement: XML events inside text

XML declarations, comments and processing instructions SHALL be ignored without splitting a text run,
and CDATA sections SHALL join the surrounding text. Unless white space is preserved, a piece of text between
them that is only white space SHALL be left out beside another piece, as `XamlText.Paste` does.

#### Scenario: Comment and processing instruction in text
- **WHEN** `<?xml version="1.0"?><Button>Save<!-- c --> all<?pi x?></Button>` is read
- **THEN** the `Content` value is the single value `"Save all"`

#### Scenario: White space beside a comment
- **WHEN** `<Button>a<!-- c --> <!-- d -->b</Button>` is read, and then with `xml:space="preserve"`
- **THEN** the `Content` value is `"ab"`, and with the attribute `"a b"`

#### Scenario: CDATA joins the text
- **WHEN** `<Button><![CDATA[a<b]]> c</Button>` is read
- **THEN** the `Content` value is the single value `"a<b c"`

### Requirement: Directive locations

A directive element whose directive does not allow elements SHALL be an error diagnostic naming the
directive at the element (Owner, 2026-12-01; System.Xaml accepts it, MAUI and Avalonia read it as an
object element). A directive attribute whose directive does not allow attributes SHALL be emitted as
an `UnknownDirective` member with no read diagnostic, which loading reports, as in System.Xaml. The
`x:XData` element SHALL be diagnosed at its element name as unsupported.

#### Scenario: Name directive as an element
- **WHEN** `<Button><x:Name>ok</x:Name></Button>` is read
- **THEN** the reader reports an error diagnostic that names `x:Name` and covers the element

#### Scenario: Element-only directive as an attribute
- **WHEN** `<Page x:Members="a"/>` is read and then loaded, and `x:Members` allows only elements
- **THEN** reading emits start member `UnknownDirective(http://schemas.microsoft.com/winfx/2006/xaml, Members)` with the value `"a"` and no diagnostic, and loading fails with an unknown-member error that names `x:Members` and covers the attribute

#### Scenario: Data island
- **WHEN** `<Button><Button.Tag><x:XData><data/></x:XData></Button.Tag></Button>` is read
- **THEN** the reader reports an error diagnostic that names `x:XData` as unsupported and covers its element name

### Requirement: Generic type names

The reader SHALL apply an `x:TypeArguments` directive to the type name of its element and SHALL NOT
emit it as a member. Type arguments SHALL use the type-name syntax `prefix:Name` with nested
arguments as `prefix:Name(Arg1, Arg2)`, separated by commas; unprefixed arguments use the default
namespace. An array-rank suffix (`T[]`) SHALL be an error.

#### Scenario: Element with type arguments
- **WHEN** `<local:Pair x:TypeArguments="x:String, local:List(x:Int32)"/>` is read and `Pair` and `List` are generic with two and one type parameters
- **THEN** the node stream contains start object `Pair` with the type arguments `x:String` and `List(x:Int32)` and no `x:TypeArguments` member

#### Scenario: Malformed type arguments
- **WHEN** `<local:Pair x:TypeArguments="x:String,"/>` is read
- **THEN** the reader reports an error diagnostic that names the `x:TypeArguments` value and covers the attribute

#### Scenario: Type arguments on a non-generic type
- **WHEN** `<Button x:TypeArguments="x:String"/>` is read and `Button` has no type parameters
- **THEN** the node stream holds start object `Button` with the type argument `x:String`, an unknown type because types are keyed by arity, and the reader reports no diagnostic

#### Scenario: Array-rank suffix
- **WHEN** `<local:List x:TypeArguments="x:String[]"/>` is read
- **THEN** the reader reports an error diagnostic that names `x:String[]` and covers the `x:TypeArguments` attribute

### Requirement: Keys in element form

The reader SHALL read an `x:Key` property element, as XAML 2009 allows, so that a dictionary key can
be an object.

#### Scenario: Object as a key
- **WHEN** a dictionary item contains `<x:Key><x:Int32>5</x:Int32></x:Key>`
- **THEN** the item has the member `x:Key` holding an `x:Int32` object

### Requirement: White-space normalization

The reader SHALL apply System.Xaml's content admission before normalizing. Under
`xml:space="default"`, it SHALL turn each white-space character into a space, collapse runs to one
space, and trim at content boundaries and beside children of types that trim surrounding white space.
No East Asian line-break removal SHALL apply, as in MAUI and Avalonia; System.Xaml's rule applies only
to a newline followed by one more white-space character.

#### Scenario: Normalized content text
- **WHEN** `<Button>  Save\n   all  </Button>` is read
- **THEN** the value is `"Save all"`

#### Scenario: Line feed between East Asian characters
- **WHEN** `<Button>日本\n語</Button>` is read
- **THEN** the value is `"日本 語"`

### Requirement: White space between elements

White space is space, tab, LF and CR. The reader SHALL drop white-space-only text except where
System.Xaml's `XamlPullParser` keeps it: in unknown members and `x:_UnknownContent`, in white-space
significant collections, and, when preserved, alone before an end tag. Under `xml:space="default"`, kept
text SHALL become one space, and white space next to an element whose type trims surrounding white space
SHALL be dropped in every collection.

#### Scenario: Significant collection
- **WHEN** a `Paragraph` whose `Inlines` type is a white-space significant collection contains `<Run>a</Run> <Run>b</Run>`
- **THEN** the `Inlines` items are the `Run` with `a`, the string `" "` and the `Run` with `b`

#### Scenario: Trimmed element
- **WHEN** the same collection contains `<Run>a</Run> <LineBreak/> <Run>b</Run>` and `LineBreak` trims surrounding white space
- **THEN** the items are the two `Run` objects and the `LineBreak`, with no string items

#### Scenario: Ordinary collection
- **WHEN** `<Panel> <Button/> <Button/> </Panel>` is read and the `Children` type is not white-space significant
- **THEN** the `Children` items are the two `Button` objects only

#### Scenario: Unknown content
- **WHEN** `<local:Nope><Button/> <Button/></local:Nope>` is read and `Nope` is not registered
- **THEN** `x:_UnknownContent` holds a `Button`, the string `" "` and a `Button`

### Requirement: Preserved white space

Under `xml:space="preserve"`, on an element or inherited from an ancestor until a descendant sets
`xml:space="default"`, the reader SHALL keep admitted text as decoded, carriage returns included, as
MAUI and Avalonia do (System.Xaml's `XamlText` strips them). The reader SHALL emit `xml:space` as a
directive member, so the text writer can write it back.

#### Scenario: Preserved text
- **WHEN** `<Button xml:space="preserve">  Save\n all </Button>` is read
- **THEN** the content value is `"  Save\n all "` and the node stream contains the `xml:space` directive with `"preserve"`

#### Scenario: Preserved carriage return
- **WHEN** `<Button xml:space="preserve">a&#13;b</Button>` is read
- **THEN** the content value is `"a\rb"`

### Requirement: Preserved white-space-only text

Under `xml:space="preserve"`, white-space-only text before an end tag SHALL be kept when it is alone in a
property element, when the content property has the type `x:String` or a white-space significant
collection type, or when the type has no content property and can be created from text. Before the first
item of a significant collection it SHALL be kept only when a non-empty element without namespace
declarations follows, as `Logic_IsDiscardableWhitespace` decides.

#### Scenario: Alone in a property element
- **WHEN** `<Button xml:space="preserve"><Button.Content> </Button.Content></Button>` is read
- **THEN** the member `Content` holds the value `" "`

#### Scenario: String content property
- **WHEN** `<Label xml:space="preserve"> </Label>` is read and the content property `Text` of `Label` has the type `x:String`
- **THEN** the member `Text` holds the value `" "`

#### Scenario: String content property that is already set
- **WHEN** `<Label xml:space="preserve"><Label.Text>a</Label.Text> </Label>` is read with the same `Label`
- **THEN** the node stream holds two start members `Text`, with the values `"a"` and `" "`, and the reader reports no diagnostic

#### Scenario: Object content property
- **WHEN** `<Button xml:space="preserve"> </Button>` is read and `Content` has the type `x:Object`
- **THEN** the `Button` has no member `Content`

#### Scenario: Initialization text
- **WHEN** `<local:Point xml:space="preserve"> </local:Point>` is read and `Point` has a type converter and no content property
- **THEN** the member `x:_Initialization` holds the value `" "`

#### Scenario: Ordinary collection
- **WHEN** `<Panel xml:space="preserve"> <Button/> </Panel>` is read and the `Children` type is not white-space significant
- **THEN** the `Children` items are the one `Button`

#### Scenario: Before the first item
- **WHEN** `<Paragraph xml:space="preserve"> <Run>a</Run></Paragraph>` and `<Paragraph xml:space="preserve"> <Run/></Paragraph>` are read and the `Inlines` type is white-space significant
- **THEN** the first has the items `" "` and `Run`, and the second only the `Run`

### Requirement: Diagnostics with positions

The reader SHALL report each malformed-XML, markup compatibility and XAML syntax error as a diagnostic
with a severity, a message and a source range in line, column and UTF-16 offset. Unknown types,
members and directives and duplicate members SHALL NOT be reader diagnostics. The reader SHALL NOT
panic or raise on any input.

#### Scenario: Unclosed element
- **WHEN** `<Button>` is read
- **THEN** the reader reports an error diagnostic that names the unclosed `Button` element, with a range that covers its start tag

#### Scenario: Document type declaration
- **WHEN** `<!DOCTYPE Button><Button/>` is read
- **THEN** the reader reports an error diagnostic whose range covers the document type declaration

### Requirement: XML namespace constraints

The reader SHALL enforce Namespaces in XML 1.0 as an error diagnostic at the offending name: an element
or attribute name that is not a QName, a reserved prefix or namespace URI bound otherwise, a prefix
bound to the empty URI, and two attributes of one element with the same expanded name.

#### Scenario: Duplicate expanded attribute name
- **WHEN** `<Button xmlns:p="urn:p" xmlns:q="urn:p" p:Tag="1" q:Tag="2"/>` is read
- **THEN** the reader reports an error diagnostic whose range covers `q:Tag`

#### Scenario: Name with two colons
- **WHEN** `<Button local:a:b="1"/>` is read
- **THEN** the reader reports an error diagnostic whose range covers `local:a:b`

#### Scenario: Prefix bound to the empty URI
- **WHEN** `<Button xmlns:p=""/>` is read
- **THEN** the reader reports an error diagnostic whose range covers `xmlns:p`

### Requirement: String content admission

Text SHALL go to the content property when the member's type converter is the built-in `x:String` or
`x:Object` converter, or when the member's type is a collection of `x:String` or `x:Object` items, as
System.Xaml's `CanAcceptString`. Text in a writable collection member whose type has a type converter
SHALL be the member's value, not an item.

#### Scenario: Object content accepts text
- **WHEN** `<Button>OK</Button>` is read, `Content` has the type `x:Object` and `Button` has a type converter
- **THEN** the text is the value of `Content`, not of `x:_Initialization`

#### Scenario: Content of another type does not accept text
- **WHEN** `<local:Dot>1 2</local:Dot>` is read, the content property of `Dot` has the type `Thickness` and `Dot` has a type converter
- **THEN** the text is the value of `x:_Initialization`

#### Scenario: Text in a writable collection member
- **WHEN** `<local:Shape><local:Shape.Points>1 2</local:Shape.Points></local:Shape>` is read, and `Points` is writable and its collection type has a type converter
- **THEN** the member `Points` holds the value `"1 2"` and no get object

### Requirement: Unknown names

The reader SHALL emit nodes for names that resolve to nothing, as `XamlXmlReader` does (Owner,
2026-12-01): a type as a start object of its name, namespace and type arguments; a simple attribute
or named argument as `Member(element type, name)`; `Owner.Name` as `Member(Owner, Name)` when the
element's type is assignable to `Owner`, else `Attached(Owner, Name)`; a non-dotted attribute of
another namespace as `Directive(namespace, name)`. A member set twice SHALL be emitted twice.

#### Scenario: Unknown member
- **WHEN** `<Button Colour="Red"/>` is read and `Button` has no `Colour` member
- **THEN** the node stream holds start member `Member(Button, Colour)` with the value `"Red"`, and the reader reports no diagnostic

#### Scenario: Unknown type
- **WHEN** `<Panel><Slider Value="3">a</Slider></Panel>` is read and `Slider` is not registered in the default namespace
- **THEN** the node stream holds start object `Slider` in `urn:ui` with start member `Member(Slider, Value)` and start member `x:_UnknownContent` with the value `"a"`, and the reader reports no diagnostic

#### Scenario: Unknown qualified members
- **WHEN** `<Button Button.Colour="Red" Grid.Span="2"/>` is read and neither `Colour` nor `Span` is registered
- **THEN** the members are `Member(Button, Colour)` and `Attached(Grid, Span)`

#### Scenario: Unknown directive
- **WHEN** `<Button x:Colour="Red"/>` is read
- **THEN** the member is `Directive(http://schemas.microsoft.com/winfx/2006/xaml, Colour)`, and the reader reports no diagnostic

#### Scenario: Member set twice
- **WHEN** `<Button Content="A"><Button.Content>B</Button.Content></Button>` is read
- **THEN** the node stream holds two start members `Content` on the `Button`, and the reader reports no diagnostic

### Requirement: Failure semantics

At the first XML or XAML error the reader SHALL stop yielding nodes and keep its diagnostics stable on
later reads; nodes before that error MAY already have been yielded.

#### Scenario: Nodes before an error
- **WHEN** `<Panel><Button/><local:Pair x:TypeArguments="x:String,"/></Panel>` is read
- **THEN** the nodes up to the `Button` object may have been yielded, then `read()` returns false and the diagnostics hold the malformed type-arguments error and stay unchanged

#### Scenario: Nodes before an XML error
- **WHEN** `<Panel><Button/><Label></Panel>` is read
- **THEN** the nodes up to the `Button` object may have been yielded, then `read()` returns false and the diagnostics hold the mismatched end-tag error

### Requirement: Nesting depth

The reader SHALL take a `max_depth` setting, 512 by default as System.Xaml's `MaxXamlNestingDepth`
(Owner, 2026-12-01). An object element nested deeper SHALL be an error diagnostic at its start tag.
With the limit raised, the reader SHALL read 100 000 nested elements without stack overflow on wasm,
wasm-gc, js and native.

#### Scenario: Default limit
- **WHEN** a document of 513 nested `<Panel>` elements is read with the default settings
- **THEN** the reader reports an error diagnostic that states the nesting limit 512 and covers the start tag of the 513th `Panel`

#### Scenario: Deeply nested document
- **WHEN** a document of 100 000 nested `<Panel>` elements is read on each target with `max_depth` 100 000
- **THEN** the reader returns a balanced node stream and no diagnostics
