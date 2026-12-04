# xaml-node-stream Specification

## Purpose
Defines the XAML node stream: the node values that describe an object tree without XML syntax, and
the reader and writer contracts that produce and consume them, as System.Xaml `XamlReader` and
`XamlWriter` do.

## Requirements

### Requirement: Node kinds

The `nodes` package SHALL define an immutable XAML node as one of: namespace declaration, start
object, get object, end object, start member, end member and value. `NamespaceDeclaration` SHALL
carry `prefix` (`""` for the default) and `namespace_uri`; `StartObject` a `XamlTypeName`;
`StartMember` a `XamlMemberName`: `Member(owner, name)`, `Attached(owner, name)`,
`Directive(namespace_uri, name)` or `UnknownDirective(namespace_uri, name)`, which never resolves to
a registered directive.

#### Scenario: A simple object as nodes
- **WHEN** the document `<Button xmlns="urn:ui" Content="OK"/>` is read with a schema context that registers `Button` with member `Content`
- **THEN** the node stream is: namespace declaration (`""` to `urn:ui`), start object `Button`, start member `Member(Button, Content)`, value `"OK"`, end member, end object

#### Scenario: Unknown directive with a registered name
- **WHEN** an object writer receives start object `Page`, start member `UnknownDirective(http://schemas.microsoft.com/winfx/2006/xaml, Members)`, value `"a"`, end member and end object
- **THEN** the writer reports an unknown-member error that names `Members` and the XAML language namespace at that start member, although `x:Members` is a registered directive

### Requirement: Unresolved names in node streams

Node names SHALL NOT have to resolve in a schema context: a stream MAY name unknown types, members and
directives, as System.Xaml `XamlXmlReader` emits unknown `XamlType` and `XamlMember` nodes (Owner,
2026-12-01). Readers, `NodeListWriter` and the text writer SHALL pass them through; the object writer
SHALL report each one at its node, with the node's span when one exists.

#### Scenario: Unknown member through a node list
- **WHEN** the nodes of `<Button xmlns="urn:ui" Colour="Red"/>` are transferred from a text reader to a `NodeListWriter`, and `Button` has no member `Colour`
- **THEN** the transfer succeeds and the node list holds start member `Member(Button, Colour)` with the value `"Red"`

#### Scenario: Unknown member at the object writer
- **WHEN** the same nodes are transferred to an object writer
- **THEN** the transfer fails with an error that names `Colour` as an unknown member of `Button` and carries the span of the `Colour` attribute

### Requirement: Type names with type arguments

A XAML type name SHALL consist of a XAML namespace URI, a name and an ordered list of type arguments,
each itself a XAML type name. Two type names SHALL be equal, and hash alike, only when their namespace
URIs, names and type arguments are equal, so a closed generic type's identity includes its canonical
arguments.

#### Scenario: Generic type name
- **WHEN** a type name `List` in `urn:ui` has the type argument `x:String`
- **THEN** it is not equal to `List` in `urn:ui` without type arguments, and is equal to another `List` with the type argument `x:String`

### Requirement: Type name text

Formatting a type name with a prefix lookup SHALL produce `prefix:Name(Arg1, Arg2)`, with no `prefix:`
for the prefix `""`, and SHALL fail when a namespace has no prefix. Parsing with a prefix resolver
SHALL rebuild the name and SHALL reject malformed syntax, unknown prefixes and array-rank suffixes.
Equality, comparison, hashing, formatting, parsing and debug output of `XamlTypeName` and `XamlValue`
SHALL use explicit work stacks, so deep nesting cannot overflow a target's stack.

#### Scenario: Formatting and parsing type names
- **WHEN** `List` in `urn:ui` with the type arguments `x:String` and `Gauge` in `urn:g` is formatted with a prefix lookup that maps `urn:ui` to `""`, the XAML language namespace to `x` and `urn:g` to `g`, and the text is parsed back with the matching prefix resolver
- **THEN** the text is `List(x:String, g:Gauge)` and parsing gives an equal type name

#### Scenario: Malformed type name text
- **WHEN** the texts `List(x:String`, `q:Gauge` with `q` unbound, and `x:String[]` are parsed with a prefix resolver, and `Gauge` in `urn:g` is formatted with a prefix lookup that has no prefix for `urn:g`
- **THEN** each parse fails, naming the malformed syntax, the unknown prefix `q` and the array-rank suffix respectively, and the formatting fails naming `urn:g`

#### Scenario: Deeply nested generic name
- **WHEN** a type name nests `List` in `List` to a depth of 10 000 and is compared, hashed, debug-formatted and formatted as `prefix:Name(Arg)` text on wasm, wasm-gc, js and native
- **THEN** equal names compare equal with equal hashes, the text parses back to an equal name, and no target overflows its stack

### Requirement: Primitive values

A node value SHALL be one of: null, Boolean, Byte, Int16, Int32, Int64, Single, Double, Char, String,
a list of values, or an object handle. Char SHALL be one UTF-16 code unit, as `System.Char`. Values of
`x:Decimal`, `x:TimeSpan` and `x:Uri` SHALL be object handles of those types. Value equality SHALL
treat NaN as equal to NaN, as .NET `Double.Equals` and `Single.Equals` do.

#### Scenario: Distinct numeric cases
- **WHEN** the Int32 value 1 and the Int64 value 1 are compared
- **THEN** they are not equal

#### Scenario: NaN equality
- **WHEN** the Double value NaN is compared with the Double value NaN, and the Single value NaN with the Single value NaN
- **THEN** each pair is equal, a list holding NaN equals another list holding NaN, and the Single NaN is not equal to the Double NaN

#### Scenario: Deeply nested value list
- **WHEN** a value list nests a list in a list to a depth of 10 000 and is compared, hashed and debug-formatted on wasm, wasm-gc, js and native
- **THEN** equal lists compare equal with equal hashes and no target overflows its stack

### Requirement: Typed value payloads

The object writer and the node-list writer SHALL accept value nodes of every value kind. The text
writer SHALL accept only strings and null (`xaml-text-writer`).

#### Scenario: Typed value in a node list
- **WHEN** a node-list writer receives start object `Panel`, start member `Width`, the Double value 10, end member and end object
- **THEN** the writer accepts the stream and its node list holds the Double value 10

### Requirement: Balanced node streams

A complete stream SHALL have exactly one root start object. A member SHALL open inside an object, and
a nested object or value SHALL occur inside a member. Each closing node SHALL match the innermost open
frame. A reader whose stream ends with open frames SHALL be unbalanced.

#### Scenario: Value outside a member
- **WHEN** a writer receives start object `Button` and then a value node
- **THEN** the writer reports an unbalanced-stream error that names the value node and its index and does not construct or write a partial result

#### Scenario: Unclosed member
- **WHEN** a node-list reader yields start object `Button` and start member `Content` and then ends, and its nodes are transferred to a writer
- **THEN** the transfer reports an unbalanced-stream error for the reader's unclosed nodes and does not close the writer

### Requirement: Member cardinality

A property, an attached property and a directive SHALL hold at most one value or object, collection-typed
properties included. Only collection directives, `x:_UnknownContent`, event members and names that resolve
to nothing SHALL hold several. A member SHALL be assigned at most once per object. Schema-backed writers
SHALL check both on the resolved member, or by name for a name that resolves to nothing; `NodeListWriter`
SHALL check duplicate member names only. The text reader reports neither.

#### Scenario: Two values in a scalar member
- **WHEN** an object writer receives start object `Panel`, start member `Width`, value `"1"`, value `"2"`, end member and end object, and `Width` has the value type `x:Double`
- **THEN** the writer reports an error that names `Width` and the second value node

#### Scenario: Second object is not constructed
- **WHEN** an object writer receives start object `Panel`, start member `Tag`, a `Button` and then start object `Label`
- **THEN** the writer reports an error that names `Tag` and the start object `Label`, and no constructor of `Label` runs

#### Scenario: Two values in an event member
- **WHEN** an object writer receives start object `Button`, start member `Member(Button, Tapped)` for a registered `Event` member, values `"A"` and `"B"`, end member and end object
- **THEN** the writer reports no cardinality error and calls the member's event adder once with both value nodes

#### Scenario: Several values in unknown content
- **WHEN** a schema-backed writer receives start object `Slider`, which is not registered, with `x:_UnknownContent` holding the value `"a"`, a `Label` and the value `"b"`
- **THEN** the writer reports no cardinality error

#### Scenario: Two values in a collection directive
- **WHEN** an object writer receives a get object whose `x:_Items` member holds the values `"a"` and `"b"` for a collection of `x:String`
- **THEN** the writer accepts both values

#### Scenario: Two objects in a collection-typed property
- **WHEN** an object writer receives start object `Panel`, start member `Children` (a collection-typed property), two start objects `Button` with their end objects, end member and end object
- **THEN** the writer reports a cardinality error that names `Children` and the second start object, because items of a collection-typed property go through a get object and `x:_Items`

#### Scenario: Duplicate member through two owners
- **WHEN** an object writer receives start object `Button` with start member `Member(Button, Content)` and later `Member(ContentControl, Content)`, both resolving to the `Content` member that `Button` inherits from `ContentControl`
- **THEN** the writer reports a duplicate-member error that names `Content` and the second start member

#### Scenario: Duplicate member name in a node list
- **WHEN** a `NodeListWriter` receives start object `Button` with two start members `Member(Button, Content)`, each holding one value
- **THEN** the writer reports a duplicate-member error at the second start member

### Requirement: Namespace declaration placement

A namespace declaration run SHALL be followed by a start object, either at the start of the stream or
inside an open member, as System.Xaml `XamlObjectWriter` and `XamlXmlReader` require. A run directly
inside an object frame, before a start member, and one before a get object, value, end member, end
object or the end of the stream SHALL be an unbalanced-stream error.

#### Scenario: Declaration before a nested object
- **WHEN** a writer receives start object `Button`, start member `Content`, namespace declaration (`y`, `urn:y`), start object `Label`, end object, end member and end object
- **THEN** the writer accepts the stream

#### Scenario: Declaration before a start member
- **WHEN** a writer receives start object `Button`, namespace declaration (`y`, `urn:y`) and then start member `Content`
- **THEN** the writer reports an unbalanced-stream error for a namespace declaration inside an object frame

#### Scenario: Dangling declaration
- **WHEN** a writer receives start object `Button`, start member `Content`, namespace declaration (`y`, `urn:y`) and then a value node
- **THEN** the writer reports an unbalanced-stream error for a dangling namespace declaration

### Requirement: Writer failures

A failing writer SHALL report the offending node and its zero-based index and SHALL return no result.
Assignments and callbacks that already ran MAY remain observable. `close()` on a writer with open frames
SHALL complete the open members and objects in order, innermost first, as System.Xaml
`XamlObjectWriter` does when disposed (Owner). The text writer's `close()` also commits a pending member
value, which `XamlXmlWriter` drops (Owner, 2026-12-01).

#### Scenario: Close completes open frames
- **WHEN** an object writer receives start object `Button`, start member `Content` and value `"OK"`, and is then closed
- **THEN** closing ends the member and the object, sets `Content` to `"OK"` and returns the `Button`

#### Scenario: Failure after a setter ran
- **WHEN** an object writer sets `Content` on a `Button` and then fails on the next member
- **THEN** the writer returns the error with the failing node's index and no object, and the `Content` setter's call stays recorded

### Requirement: Pull reader contract

A XAML reader SHALL expose `read()`, which advances to the next node and returns false at the end of
the stream, and SHALL expose the current node and the diagnostics collected so far. After `read()`
returns false, it SHALL keep returning false. `node()` and `source_span()` SHALL be `None` before the
first `read()` and after `read()` returns false.

#### Scenario: End of stream is stable
- **WHEN** a reader returns false from `read()`
- **THEN** each later call to `read()` returns false, the diagnostics do not change, and `node()` and `source_span()` are `None`

#### Scenario: Before the first read
- **WHEN** a text reader is created and `read()` has not been called
- **THEN** `node()` and `source_span()` are `None`

### Requirement: Line information

`XamlReader` SHALL expose `source_span() -> SourceSpan?` for the current node (1-based line and column,
0-based UTF-16 start and end), as System.Xaml `IXamlLineInfo` does, with a default of `None`. Spans
SHALL NOT be part of node values. `XamlWriter` SHALL expose `set_source_span(SourceSpan?)` with a no-op
default; `XamlWriteError` SHALL carry the active span. A diagnostic SHALL include the span when one
exists and otherwise the node index.

#### Scenario: Range of a failing node
- **WHEN** the nodes of `<Panel xmlns="urn:ui" Width="wide"/>` are transferred from a text reader to an object writer and conversion of `"wide"` fails
- **THEN** the error carries the source span of the `Width` attribute value

#### Scenario: Equal documents at different positions
- **WHEN** `<Button xmlns="urn:ui"/>` and the same document preceded by a blank line are read
- **THEN** the node streams are equal and only the spans differ

#### Scenario: Unlocated node after a located one
- **WHEN** a writer receives a node with a span and then a node without one, and fails on the second
- **THEN** the error carries no span and names the second node's index, because an absent span clears the previous location

#### Scenario: Writer without span support
- **WHEN** nodes are transferred from a text reader to a `NodeListWriter` that keeps the default `set_source_span` and a duplicate member fails
- **THEN** the error carries no span and names the failing node's index

#### Scenario: Deferred conversion error
- **WHEN** a value's conversion is deferred until its object is complete and then fails
- **THEN** the error carries the span saved with that value, not the span of the node being written

### Requirement: Node stream transfer

The library SHALL provide `transfer`, which writes every node of a reader to a writer in order, passing
each node's `source_span()` through `set_source_span` before the node. It SHALL stop at the first writer
error or the first error diagnostic of the reader. A reader that ends with open frames SHALL fail the
transfer as unbalanced without closing the writer; after a balanced end it SHALL close the writer once
and propagate close errors.

#### Scenario: Transfer stops at a writer error
- **WHEN** a writer reports an error at the third node of a five-node stream
- **THEN** the transfer returns that error and does not write the fourth or fifth node

#### Scenario: Transfer stops at a reader error
- **WHEN** a text reader reports an error diagnostic while a transfer is running
- **THEN** the transfer fails with the reader's error diagnostics, writes no further node and does not close the writer

#### Scenario: Truncated text input
- **WHEN** the nodes of the truncated document `<Panel xmlns="urn:ui"><Button>` are transferred to an object writer
- **THEN** the transfer fails with the text reader's error at the end of input and does not close the writer, so the truncated input is not completed

#### Scenario: Close error
- **WHEN** every node of a balanced stream is written and closing the writer fails because a registered end-initialization callback raises
- **THEN** the transfer returns the close error
