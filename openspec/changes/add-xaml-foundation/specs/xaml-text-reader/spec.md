## Purpose

Defines how a XAML document in a `String` is read into a XAML node stream, with source positions
and diagnostics for malformed XML and XAML errors.

## ADDED Requirements

### Requirement: XAML syntax forms

The XAML text reader SHALL read object elements, attribute syntax, property element syntax
(`<Button.Content>`), content property syntax, collection syntax, attached member syntax
(`Grid.Row="1"`), namespace declarations and markup extension syntax (`{Ext arg, Name=value}`)
into node streams as [MS-XAML-2017] describes.

#### Scenario: Property element and attribute give the same nodes
- **WHEN** `<Button Content="OK"/>` and `<Button><Button.Content>OK</Button.Content></Button>` are read with the same schema context
- **THEN** both node streams contain start member `Content`, value `"OK"`, end member inside the `Button` object

#### Scenario: Content property
- **WHEN** `Button` registers `Content` as its content property and `<Button>OK</Button>` is read
- **THEN** the node stream contains start member `Content`, value `"OK"`, end member

#### Scenario: Markup extension
- **WHEN** `<Button Tag="{x:Null}"/>` is read
- **THEN** the member `Tag` contains a start object `x:Null` and an end object instead of a string value

### Requirement: Diagnostics with positions

The reader SHALL report each malformed-XML and XAML error as a diagnostic with a severity, a message
and a source range in line, column and UTF-16 offset. The reader SHALL NOT panic or raise on any input.

#### Scenario: Unclosed element
- **WHEN** `<Button>` is read
- **THEN** the reader reports an error diagnostic that names the unclosed `Button` element, with a range that covers its start tag

#### Scenario: Document type declaration
- **WHEN** `<!DOCTYPE Button><Button/>` is read
- **THEN** the reader reports an error diagnostic whose range covers the document type declaration

#### Scenario: Unknown member
- **WHEN** `<Button Colour="Red"/>` is read and `Button` has no `Colour` member
- **THEN** the reader reports an error diagnostic whose range covers the `Colour` attribute

#### Scenario: Unknown type
- **WHEN** `<Slider/>` is read and `Slider` is not registered in the default namespace
- **THEN** the reader reports an error diagnostic whose range covers the `Slider` element name

### Requirement: Deep nesting

The reader SHALL read documents with at least 100 000 nested elements without stack overflow on
wasm, wasm-gc, js and native.

#### Scenario: Deeply nested document
- **WHEN** a document of 100 000 nested `<Panel>` elements is read on each target
- **THEN** the reader returns a balanced node stream and no diagnostics
