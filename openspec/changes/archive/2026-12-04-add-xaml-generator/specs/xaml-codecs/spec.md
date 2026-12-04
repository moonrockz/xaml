# Spec Delta

## ADDED Requirements

### Requirement: Cases with members

A choice SHALL be able to have a case that is an element of its own: the case has a XAML name, its values are members, and a function
creates it from them. Members of a case SHALL have the same rules as those of a struct. In the scenarios `Figure` is an enum in
`urn:figures` with the cases `Circle(radius~ : Double)`, `Group(Array[Figure])` with its list as content, and `Empty`.

#### Scenario: Case with a value
- **WHEN** `<Group xmlns="urn:figures"><Circle Radius="1.5"/></Group>` is read as a `Figure` and written
- **THEN** the value is `Group([Circle(radius=1.5)])`, and the document is the same

#### Scenario: Member that is missing
- **WHEN** `<Circle xmlns="urn:figures"/>` is read as a `Figure`
- **THEN** reading fails with an error that names `Radius` and `Circle` and has the source range of the element

#### Scenario: One case in two places
- **WHEN** one `Circle` value is twice in a written group
- **THEN** the document has it once with a reference in the other place, and reading gives one value in both places

#### Scenario: Case that nests deeply
- **WHEN** 5 000 groups, each inside the one before, are written and read again with a `max_depth` of 10 000 on wasm, wasm-gc, js and native
- **THEN** the result has them all and the stack does not overflow

#### Scenario: Case with the name of another type
- **WHEN** a case and a described struct have the same namespace and name in one document
- **THEN** `from_text` fails with an error that names the XAML type

### Requirement: Cases without values

A choice SHALL be able to have a case without values, which is an element without members. Such a case SHALL never be written as a
reference.

#### Scenario: Empty case in two places
- **WHEN** a group with two `Empty` is written and read again
- **THEN** the document has `<Empty/>` twice, and the result has both

#### Scenario: Empty case as a default
- **WHEN** a member of the type `Figure` has the default `Empty`, and a value with `Empty` is written
- **THEN** the document does not have the member, and reading it gives `Empty`

#### Scenario: Content in an empty case
- **WHEN** `<Empty xmlns="urn:figures">a</Empty>` is read as a `Figure`
- **THEN** reading fails with an error that names `Empty`
