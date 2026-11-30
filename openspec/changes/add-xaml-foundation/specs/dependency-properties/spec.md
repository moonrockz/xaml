## Purpose

Defines dependency objects and dependency properties: registration, metadata, local values, coercion,
effective value resolution and change notification, usable with or without XAML.

## ADDED Requirements

### Requirement: Register a dependency property

The `dependency` package SHALL register a dependency property with a name, an owner type, a typed value
conversion and property metadata (default value, optional change callback, optional coercion callback),
plus an optional validation callback. Registration SHALL fail when the owner type already has a property
with that name, or when the default value fails validation. A registered property identity and its metadata
SHALL be immutable.

#### Scenario: Duplicate registration
- **WHEN** `Width` is registered on `Panel` twice
- **THEN** the second registration fails with an error that names `Panel.Width`

#### Scenario: Invalid default value
- **WHEN** `Opacity` is registered with default 2.0 and a validation callback that accepts 0.0 to 1.0
- **THEN** registration fails with an error that names `Opacity` and the default value

### Requirement: Effective value resolution

`get_value` SHALL return the effective value of a property on a dependency object: the coerced value
when a coercion callback applies, else the local value when one is set, else the metadata default value.
`clear_value` SHALL remove the local value. `read_local_value` SHALL return the local value or an
unset marker.

#### Scenario: Default, local and cleared values
- **WHEN** `Width` has default 0.0, then `set_value(Width, 10.0)`, then `clear_value(Width)`
- **THEN** `get_value(Width)` returns 0.0, then 10.0, then 0.0, and `read_local_value(Width)` is unset at the end

#### Scenario: Coercion
- **WHEN** `Value` has a coercion callback that clamps to `Maximum` = 10 and `set_value(Value, 15)` is called
- **THEN** `get_value(Value)` returns 10 and `read_local_value(Value)` returns 15

### Requirement: Validation of set values

`set_value` SHALL reject a value that fails the property's validation callback and SHALL keep the
previous local value.

#### Scenario: Rejected value
- **WHEN** `set_value(Opacity, 2.0)` is called and validation accepts 0.0 to 1.0
- **THEN** the call returns an error and `get_value(Opacity)` is unchanged

### Requirement: Change notification

When an operation changes the effective value of a property, the dependency object SHALL call the
property's change callback once with the property, the old effective value and the new effective value,
and then each registered object change handler in registration order. An operation that does not change
the effective value SHALL NOT notify.

#### Scenario: No notification for an equal value
- **WHEN** `Width` is 10.0 and `set_value(Width, 10.0)` is called
- **THEN** no change callback or handler is called

#### Scenario: Coerce on dependency change
- **WHEN** `Maximum` changes from 10 to 5, its change callback calls `coerce_value(Value)`, and `Value` has local value 8
- **THEN** `Value` notifies one change from 8 to 5

### Requirement: Attached properties

A dependency property registered with `register_attached` SHALL be settable and readable on any
dependency object, with the same resolution and notification rules.

#### Scenario: Attached property on another type
- **WHEN** `Grid.Row` is registered as attached and `set_value(Grid.Row, 2)` is called on a `Button` dependency object
- **THEN** `get_value(Grid.Row)` on that `Button` returns 2 and on another `Button` returns the default 0

### Requirement: Metadata overrides

A derived owner type SHALL be able to override the metadata of an inherited property, and resolution on an
object of that type SHALL use the override's default value and callbacks.

#### Scenario: Overridden default
- **WHEN** `Control.Padding` has default 0 and `Button` overrides it with default 4
- **THEN** `get_value(Padding)` on a new `Button` returns 4 and on a new `Control` returns 0
