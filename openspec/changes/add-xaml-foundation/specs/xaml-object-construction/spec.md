## Purpose

Defines how an object writer constructs an object graph from a XAML node stream through the schema
context factories, setters and value converters, and the load entry point that reads and constructs.

## ADDED Requirements

### Requirement: Construct registered objects

The object writer SHALL create each object with its registered factory, set each member with its
registered setter in node stream order, and return the root object when the stream ends.

#### Scenario: Load a simple object
- **WHEN** `<Button Content="OK"/>` is loaded with a schema context whose `Button` factory and `Content` setter are registered
- **THEN** the result is a `Button` object whose `Content` is `"OK"`

### Requirement: Value conversion

When a string value is set on a member whose registered value type is not `String`, the object writer
SHALL convert the string with the value converter of the member or of its type, and SHALL report an
error that names the member and the value when no converter exists or conversion fails.

#### Scenario: Converted value
- **WHEN** `<Panel Width="12.5"/>` is loaded and `Width` has a double converter
- **THEN** the `Width` setter receives the double 12.5

#### Scenario: Conversion failure
- **WHEN** `<Panel Width="wide"/>` is loaded
- **THEN** loading fails with an error that names the `Width` member, the value `"wide"` and its source range

### Requirement: Collections and dictionaries

The object writer SHALL add the items of a collection member through the registered add operation of
the collection type, and SHALL add dictionary items by their `x:Key` directive value.

#### Scenario: Dictionary item without a key
- **WHEN** an item of a dictionary member has no `x:Key`
- **THEN** loading fails with an error that names the item and the dictionary member

### Requirement: Named objects

The object writer SHALL record each object that has an `x:Name` directive, and the load result SHALL
give access to the named objects by name. A duplicate name in one document SHALL be an error.

#### Scenario: Find a named object
- **WHEN** a document contains `<Button x:Name="ok"/>` inside a panel and is loaded
- **THEN** the load result returns that `Button` object for the name `ok`

### Requirement: Dependency properties as members

A schema context SHALL let a registration map a XAML member to a dependency property, so that the
object writer sets the value on the dependency object through the dependency property system.

#### Scenario: Attached dependency property from XAML
- **WHEN** `<Grid><Button Grid.Row="1"/></Grid>` is loaded and `Grid.Row` maps to the attached dependency property `Row` of `Grid`
- **THEN** reading `Row` from the `Button` dependency object returns 1
