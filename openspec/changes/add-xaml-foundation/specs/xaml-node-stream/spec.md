## Purpose

Defines the XAML node stream: the node values that describe an object tree without XML syntax, and
the reader and writer contracts that produce and consume them.

## ADDED Requirements

### Requirement: Node kinds

The `nodes` package SHALL define a XAML node as one of: namespace declaration, start object,
get object, end object, start member, end member and value. Node values SHALL be immutable.

#### Scenario: A simple object as nodes
- **WHEN** the document `<Button xmlns="urn:ui" Content="OK"/>` is read with a schema context that registers `Button` with member `Content`
- **THEN** the node stream is: namespace declaration (`""` to `urn:ui`), start object `Button`, start member `Content`, value `"OK"`, end member, end object

### Requirement: Balanced node streams

A writer SHALL report an error when a node stream is not balanced: an end object without a start
object or get object, an end member without a start member, a value outside a member, or a stream
that ends with open objects or members.

#### Scenario: Value outside a member
- **WHEN** a writer receives start object `Button` and then a value node
- **THEN** the writer reports an unbalanced-stream error that names the value node and does not construct or write a partial result

### Requirement: Pull reader contract

A XAML reader SHALL expose `read()`, which advances to the next node and returns false at the end of
the stream, and SHALL expose the current node and the diagnostics collected so far. After `read()`
returns false, it SHALL keep returning false.

#### Scenario: End of stream is stable
- **WHEN** a reader returns false from `read()`
- **THEN** each later call to `read()` returns false and the diagnostics do not change

### Requirement: Node stream transfer

The library SHALL provide a transfer operation that writes every node of a reader to a writer in
order and stops at the first writer error.

#### Scenario: Transfer stops at a writer error
- **WHEN** a writer reports an error at the third node of a five-node stream
- **THEN** the transfer returns that error and does not write the fourth or fifth node
