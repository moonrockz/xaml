# xaml-services Specification

## Purpose
Defines the entry points of the root package in the style of System.Xaml `XamlServices`: `parse`
turns XAML text into a registered object graph, `load` does the same from any node reader, and `save`
turns an object graph into XAML text, with the round trips between them.

Graph equality compares the root type, serialized members, list item order and dictionary key and
value entries. Values serialized as text compare by value. Within the reach of a representable
`x:Reference`, reference objects correspond one to one. Authored `x:Name` alias values must be equal;
an alias that was absent or empty may be absent or hold the name that `save` generated.

A graph has a reconstructible save representation when all of this holds:

- No type is load-only: the object reader can read and construct each object.
- No array, and no entry of a dictionary, is in its own items or key.
- No object that construction arguments hold, at any depth, reaches itself or stands before its definition in the
  document. An object that the arguments share with an earlier item of the same list is defined in time.
- Nothing needs a name in the construction arguments or the key of an object that is a name scope.
- A name is in reach for every reference, and loading can set the `x:Name` alias of an object that gets one.
- A document can hold each value. It has no place for an empty text with the element of an `x:Key` beside it, or for
  characters that XML does not allow.

This is a property of the graph and not of the result: for such a graph a failing `save` or `parse` is a
defect. The writer mode `SystemXaml` loses more, as `XamlXmlWriter` does (design D26): an empty text and a text with
white space that needs `xml:space`, unless they are attributes, and the name of an object with construction
directives in elements.

Unless a scenario says otherwise, `Button`'s content property is `Content`, of type `x:Object`; `Tag`,
of type `x:Object`, is not a content property; `Panel`'s content property is `Children`.

## Requirements

### Requirement: Parse

`parse` SHALL read a XAML document from a `String` with a schema context and optional `LoadSettings`
through the text reader into the object writer, as `XamlServices.Parse` does, and SHALL return the
root object and its name scope, or the reader's diagnostics, or the object writer's error with its
source range. It SHALL NOT return a partial object graph.

#### Scenario: Parse a document
- **WHEN** `<Button xmlns="urn:ui" Content="OK"/>` is parsed
- **THEN** the result is a `Button` whose `Content` is `"OK"`

#### Scenario: Malformed XML
- **WHEN** `<Panel xmlns="urn:ui"><Button></Panel>` is parsed
- **THEN** the result is the reader's error diagnostics and no object

#### Scenario: Object writer error
- **WHEN** `<Panel xmlns="urn:ui" Width="wide"/>` is parsed
- **THEN** the result is one error that names `Width`, `"wide"` and the source range of the value, and no object

### Requirement: Load from a node reader

`load` SHALL write the nodes of any XAML reader into the object writer, as `XamlServices.Load(XamlReader)`
does, passing through the source spans the reader gives, with the same result and failure rules as
`parse`.

#### Scenario: Copy a graph
- **WHEN** an object reader over a `Panel` holding two `Button` objects is loaded
- **THEN** the result is a new `Panel` graph equal to the first and sharing no object with it

#### Scenario: Members before construction arguments
- **WHEN** the object reader over the `Pen` of "Incomplete descriptor" is loaded, with its default settings and with `construction_first`
- **THEN** the first load fails, because `Thickness` comes before `x:Arguments` in the stream, as with `XamlServices.Load`, and the second gives an equal `Pen`

#### Scenario: Error without a span
- **WHEN** an object reader over a `Panel` whose `Width` holds a value the setter rejects is loaded
- **THEN** the error names `Width` and carries no source span, because the object reader has no line information

### Requirement: Save

`save(value, schema, settings?)` SHALL apply `SaveSettings` to the object reader, write the node stream
with the text writer, as `XamlServices.Save` does, and return either a complete XAML string or the
error of the object reader or the text writer, and no text. `save` SHALL report serialization failures;
a successful save MAY still produce text that fails to load under the chosen `LoadSettings`.

#### Scenario: Save an object
- **WHEN** a `Button` whose `Tag` is `"OK"` is saved
- **THEN** the result is `<Button xmlns="urn:ui" Tag="OK"/>`

#### Scenario: Save text content
- **WHEN** a `Button` whose `Content` is `"OK"` is saved
- **THEN** the result is `<Button xmlns="urn:ui">OK</Button>`

#### Scenario: Save a nested graph
- **WHEN** a `Panel` whose `Children` holds a `Button` with `Tag` `"OK"` and whose `Width` is 10 is saved
- **THEN** the result is `<Panel xmlns="urn:ui" Width="10">`, an LF, two spaces and `<Button Tag="OK"/>`, an LF and `</Panel>`

#### Scenario: Object reader failure
- **WHEN** a graph that contains a `Size` with no way to construct is saved
- **THEN** the result is the error that names `Size` and no text

#### Scenario: Text writer failure
- **WHEN** a graph whose `Label` has the `Content` `"a\u{0}b"` is saved
- **THEN** the result is the text writer's error that names the value and no text

#### Scenario: Writer mode setting
- **WHEN** an object graph with an `EchoExtension` item, in a schema that also registers `Echo` in `urn:local`, is saved with the writer mode `SystemXaml` in `SaveSettings` and with the default settings
- **THEN** the first text holds `local:Echo` and the second `local:EchoExtension`

#### Scenario: Null root
- **WHEN** null is saved and the text is parsed
- **THEN** the text is `<x:Null xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"/>` and the parsed root is null

#### Scenario: Content visibility setting
- **WHEN** a `Panel` with items in its read-only `Children`, which registers no content visibility, is saved with `require_explicit_content_visibility`
- **THEN** the result has no `Children` items

### Requirement: Construction first in saved text

In the writer mode `RoundTrip`, which keeps the order of the nodes, `save` SHALL read the graph with
`construction_first`, so that the text creates each object before it sets members. In the mode
`SystemXaml` it SHALL keep the order of `XamlObjectReader`, whose members with text become attributes,
which the text reader gives after the construction.

#### Scenario: Incomplete construction
- **WHEN** the `Pen` of "Incomplete descriptor", and a `Pen` whose descriptor gives a factory method with the brush and is not complete, are saved in each writer mode and parsed
- **THEN** each parsed `Pen` has its brush and the `Thickness` 2

#### Scenario: Attached member of an object with text
- **WHEN** the `Tag` of a `Probe`, of type `x:Object`, holds a `Point` that is written as text and whose store lists `Grid.Row` 1, and the `Probe` is saved in each writer mode and parsed
- **THEN** the parsed `Point` has the same value and `Grid.Row` 1

#### Scenario: Empty content before an object
- **WHEN** a `Label` with the `Name` `"a"`, the `Content` `""`, the `Tag` `"b"` and a `Button` in `Target` is saved in the mode `RoundTrip`
- **THEN** `Name`, `Content` and `Tag` are attributes, because an element gives no empty text, and the parsed `Label` is equal

### Requirement: Indented output

`save` SHALL use two-space indentation with LF line breaks on every target for element-only content and
SHALL write no XML declaration, as `XamlServices.Save` writes with `Indent = true` and
`OmitXmlDeclaration = true` (Owner, 2026-12-01; deliberate difference 18). Text in an element SHALL be
inline, unchanged by indentation, with a character reference for a carriage return. Content that
element text cannot keep, such as a single tab, MAY be an attribute.

#### Scenario: Text content kept
- **WHEN** a `Button` whose string content property `Content` holds `"  OK"` is saved
- **THEN** the element text is `  OK` exactly, written inline with `xml:space="preserve"` on the element, and no indentation is added inside it

#### Scenario: Carriage return in content
- **WHEN** a `Button` whose `Content` holds `"a\r\nb"` is saved and the text is parsed
- **THEN** the saved text writes the carriage return as a character reference, and the parsed `Content` is `"a\r\nb"`

### Requirement: Round trip from objects

For graphs whose saved representation the object writer can reconstruct, `parse(save(graph))` with the
same schema context SHALL preserve the serialized graph, shared references and cycles included.
`save` MAY emit a forward reference that construction cannot resolve; an unresolved direct or
transitive dependency of `x:Arguments` SHALL fail on reload with an error that names the directive and
the unresolved names.

#### Scenario: Shared reference and cycle
- **WHEN** a `Node` graph where the root's `Next` holds a second `Node` whose `Next` holds the root, and whose `Tag` and `Peer` hold one `Label`, is saved and parsed
- **THEN** the parsed root's `Next` has `Next` that is the parsed root itself, and its `Tag` and `Peer` are one object

#### Scenario: Defaults and immutable types
- **WHEN** a `Button` with `IsEnabled` at its default and a `Margin` holding an immutable `Size` of 3 and 4 is saved and parsed
- **THEN** the text has no `IsEnabled` and has `x:Arguments` for the `Size`, and the parsed graph equals the saved one

#### Scenario: Sharing across sibling scopes
- **WHEN** one `Label` is held inside two sibling `Card` name scopes, and the graph is saved and parsed
- **THEN** the parsed graph has one `Label` in each `Card`, because the object was written in full in each scope

#### Scenario: Generated name on reload
- **WHEN** a `Panel` whose `Tag` and `Child` hold one `Label` with an empty `Name` alias is saved and parsed
- **THEN** the parsed `Label` has `Name` `"__ReferenceID0"`, and the parsed graph counts as equal to the saved one

### Requirement: Round trip from text

With equivalent load settings and a fresh root for each load, when parsing succeeds and the result has
a reconstructible save representation, reparsing the saved text SHALL give an equivalent graph. A
serialization failure SHALL be reported by `save`; a graph without a reconstructible representation
MAY save and then fail to reload. The saved text MAY differ from the original in member order,
prefixes, white space between elements and markup compatibility content.

#### Scenario: Text round trip
- **WHEN** `<Panel xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"><Button x:Name="ok" Content="OK"/><Label Target="{x:Reference ok}"/></Panel>` is parsed, saved and parsed again
- **THEN** the two parsed graphs are equal, and in both the `Target` of the `Label` is the `Button`

### Requirement: Failed round trip through construction arguments

When an object reachable through its own constructor arguments is saved, `save` SHALL write the
reference, and `parse` of that text SHALL fail with an error that names `x:Arguments` and the
unresolved names, whether the dependency is direct or transitive, as System.Xaml `XamlObjectWriter`
rejects unresolved direct and transitive fix-ups of `x:Arguments`.

#### Scenario: Object as its own argument
- **WHEN** the only construction argument of a `Wrapper` is the `Wrapper` itself, and the graph is saved and the text parsed
- **THEN** saving succeeds with `x:Reference` in `x:Arguments`, and parsing fails with an error that names `x:Arguments` and the unresolved name of the `Wrapper`

#### Scenario: Cycle through constructor arguments
- **WHEN** an immutable `Wrapper`, written with `x:Arguments`, holds an object whose `Owner` is the `Wrapper`, and the graph is saved and the text parsed
- **THEN** saving succeeds and parsing fails with an error that names `x:Arguments` and the unresolved name of the `Wrapper`

#### Scenario: Transitive dependency of constructor arguments
- **WHEN** a `Wrapper` written with `x:Arguments` holds a `Box` whose `Item` holds a `Label` whose `Owner` is the `Wrapper`, and the graph is saved and the text parsed
- **THEN** saving succeeds and parsing fails with an error that names `x:Arguments` and the unresolved name of the `Wrapper`
