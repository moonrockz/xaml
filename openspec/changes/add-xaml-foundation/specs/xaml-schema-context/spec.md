## Purpose

Defines the XAML schema context: the explicit registrations of XAML types, members, directives,
namespace mappings and value converters that give meaning to names, because MoonBit has no reflection.

## ADDED Requirements

### Requirement: Explicit type registration

A schema context builder SHALL register a XAML type by XAML namespace URI and name, with its members,
an optional content property, an optional factory and optional value converters. `build()` SHALL
return an immutable schema context.

#### Scenario: Look up a registered type
- **WHEN** `Button` is registered in `urn:ui` and the context is built
- **THEN** looking up (`urn:ui`, `Button`) returns the `Button` type with its members

#### Scenario: Unknown type
- **WHEN** a lookup names (`urn:ui`, `Slider`) and `Slider` is not registered
- **THEN** the lookup returns no type

### Requirement: Conflicting registrations

`build()` SHALL fail with an error that names each conflict when two registrations use the same
namespace URI and type name, or when a type registers two members with the same name.

#### Scenario: Duplicate type
- **WHEN** `Button` is registered twice in `urn:ui`
- **THEN** `build()` fails and the error names `urn:ui` and `Button`

### Requirement: Built-in XAML language namespace

Every schema context SHALL contain the XAML language namespace
`http://schemas.microsoft.com/winfx/2006/xaml` with at least the directives `x:Key`, `x:Name`,
`x:Uid` and the markup extensions `x:Null` and `x:Type`.

#### Scenario: Directive lookup
- **WHEN** a context is built with no registrations
- **THEN** looking up the directive `Key` in the XAML language namespace returns the `x:Key` directive

### Requirement: Attached members

A schema context SHALL resolve `Owner.Member` names to the attached member `Member` of the registered
type `Owner`.

#### Scenario: Attached member lookup
- **WHEN** `Grid` registers the attached member `Row`
- **THEN** resolving `Grid.Row` in the namespace of `Grid` returns the attached member `Row` of `Grid`
