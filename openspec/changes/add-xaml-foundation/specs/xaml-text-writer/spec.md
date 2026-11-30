## Purpose

Defines how a XAML node stream is written as a XAML document in a `String`.

## ADDED Requirements

### Requirement: Write well-formed XAML

The XAML text writer SHALL write a balanced node stream as a well-formed XAML document. It SHALL
write each namespace declaration that the stream contains, escape text and attribute values, and
use attribute syntax for a member whose only content is a string value.

#### Scenario: Attribute syntax for a string member
- **WHEN** the node stream of `Button` with member `Content` = `"A & B"` is written
- **THEN** the output writes `Content` as an attribute with the value `A &amp; B`, and reading the output gives the same node stream

### Requirement: Round trip

For every balanced node stream that the text reader produced without errors, writing the stream and
reading the output with the same schema context SHALL produce an equal node stream.

#### Scenario: Round trip of property elements, collections and markup extensions
- **WHEN** a document with property elements, a collection and a markup extension is read, written and read again
- **THEN** the second node stream equals the first node stream

### Requirement: Unwritable streams

The writer SHALL return an error, and no partial output, for a stream that is unbalanced or that names
a XAML namespace with no namespace declaration in scope.

#### Scenario: Unbalanced stream
- **WHEN** a stream ends with an open start member
- **THEN** the writer returns an error and no document
