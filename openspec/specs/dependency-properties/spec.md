# dependency-properties Specification

## Purpose
Defines dependency objects and dependency properties in `moonrockz/dependency-object`: registration,
metadata and overrides, validation, coercion, value precedence, current values and change
notification, with WPF `DependencyObject` semantics and no dependency on XAML.

## Requirements

### Requirement: Independent of XAML

The `moonrockz/dependency-object` module SHALL NOT depend on any `moonrockz/xaml` package or on an XML
parser.

#### Scenario: Usable without XAML
- **WHEN** a program imports only `moonrockz/dependency-object`, registers `Width` on `Panel` and sets it on a `Panel` object
- **THEN** the program builds on wasm, wasm-gc, js and native and reads the value back without any `moonrockz/xaml` package

### Requirement: Default and explicit property registries

Every registration and lookup function SHALL use the process-wide default property registry unless
the caller passes a registry. A registry created by the caller SHALL share no owner types,
properties or extension tables with the default registry or with any other registry.

#### Scenario: Registration goes to the default registry
- **WHEN** `Panel` is registered and `Width` is registered on it without passing a registry
- **THEN** looking up `Panel.Width` without passing a registry finds it

#### Scenario: Isolated registry
- **WHEN** a test creates a registry and registers `Panel` and `Panel.Width` in it
- **THEN** looking up `Panel.Width` in the default registry finds nothing, and registering `Panel` in the default registry succeeds

### Requirement: Registry identity

Each registry SHALL have a `RegistryId` that is equal only for the same registry and that SHALL NOT
hold a reference to the registry. Owner types, dependency objects and erased property handles SHALL
report the `RegistryId` of their registry, so that records of other packages, such as routed events,
can name their registry without holding it. Of these only a dependency object SHALL hold its registry.

#### Scenario: Isolated registry without the argument
- **WHEN** `Panel` is registered in `R1`, and `Width` is registered on it, or a `Panel` object is created, without passing a registry
- **THEN** the call fails with an error that names `Panel` and says that it belongs to another registry

#### Scenario: Identically named registrations in two registries
- **WHEN** registries `R1` and `R2` each register `Panel` and `Panel.Width`
- **THEN** the ids of `R1` and `R2` differ, and the `Panel` type, a `Panel` object and the `Width` handle of each registry report that registry's id

### Requirement: Identity accessors

`DependencyObject::registry()` SHALL return the object's registry, and objects, owner types, erased
property handles (`PropertyInfo`, from `DependencyProperty::info`), erased keys (`PropertyKeyInfo`,
from `DependencyPropertyKey::info`) and value keys (`ValueKey::id`, `AnyValue::key_id`) SHALL offer
public `Eq` and `Hash` identities. `OwnerType` SHALL expose `base_type` and `is_element`, and
`get_metadata(property, owner_type)` SHALL return the merged metadata for that type.

#### Scenario: Registry of an object
- **WHEN** registry `R1` registers `Button` and creates a `Button` object
- **THEN** `registry()` of the object has the id of `R1`, and its `owner_type()` equals `R1`'s `Button`

#### Scenario: Handles as table keys
- **WHEN** a hash map is keyed by the `PropertyInfo` of `Width` obtained from `info()` and then looked up with the handle returned by looking up `Panel.Width`
- **THEN** the lookup finds the entry, and the handles of `Panel.Width` in two registries are not equal

#### Scenario: Erased keys as table keys
- **WHEN** `IsPressed` and `IsFocused` are read-only with keys `K1` and `K2`, and a hash map is keyed by `info()` of `K1`
- **THEN** a second `info()` of `K1` is equal to the first and finds the entry, `property()` of it equals `IsPressed.info()`, and `info()` of `K2` is not equal to it and finds nothing

#### Scenario: Value key identity
- **WHEN** 10.0 is wrapped with the shared `Double` key
- **THEN** `key_id()` of the value equals `id()` of the `Double` key and differs from `id()` of the `String` key

#### Scenario: Owner type accessors
- **WHEN** `FrameworkElement` is registered as an element type and `Button` derives from it
- **THEN** `base_type()` of `Button` is `FrameworkElement`, `is_element()` of `Button` is true, and `base_type()` of `FrameworkElement` is nothing

#### Scenario: Metadata for a type
- **WHEN** `Control.Padding` has default 0 and `Button`, derived from `Control`, overrides it with default 4
- **THEN** `get_metadata(Padding, Button)` reports default 4 and `get_metadata(Padding, Control)` reports default 0

### Requirement: Registry isolation

An operation that combines values of two registries SHALL fail with an error that names both values.
Property operations and direct or collection links SHALL reject registry mismatches before mutation;
this SHALL cover a property used on an object through typed or erased access, a base type,
`add_owner` and `override_metadata`. Logical content SHALL check the incoming element's registry
after storing the value and unlinking outgoing content, before detaching or linking the incoming
element.

#### Scenario: Property of another registry
- **WHEN** registries `R1` and `R2` each register `Panel` and `Panel.Width` with default 0.0, and `set_value` with `R1`'s `Width` and 10.0 is called on a `Panel` object of `R2`
- **THEN** the call fails with an error that names `Panel.Width` and the object's type, and `get_value` with `R2`'s `Width` on that object returns 0.0

#### Scenario: Owner of another registry
- **WHEN** `R2` registers `Control` and `add_owner` adds `R1`'s `Panel.Width` to `R2`'s `Control`
- **THEN** the call fails with an error that names `Panel.Width` and `Control`, and looking up `Control.Width` in `R2` finds nothing

#### Scenario: Override for a type of another registry
- **WHEN** `override_metadata` is called with `R1`'s `Panel.Width` for `R2`'s `Control` with default 5.0
- **THEN** the call fails with an error that names `Panel.Width` and `Control`, and `R1`'s `Width` keeps its metadata

### Requirement: Owner types

A registry SHALL register owner types by name with an optional base type from the same registry.
Registering a type name the registry already has SHALL fail with an error that names the type. A
base type from another registry SHALL be rejected.

#### Scenario: Derived type
- **WHEN** `Control` is registered and then `Button` is registered with base type `Control`
- **THEN** the registry reports `Button` as derived from `Control` and `Control` as not derived from `Button`

#### Scenario: Duplicate type name
- **WHEN** `Button` is registered twice in one registry
- **THEN** the second registration fails with an error that names `Button`

#### Scenario: Base type of another registry
- **WHEN** `R2` registers `Button` with `R1`'s `Control` as its base type
- **THEN** the registration fails with an error that names `Button` and `Control`, and `R2` has no `Button`

### Requirement: Dependency objects

A dependency object SHALL be created for a registered owner type and SHALL resolve its values with
that type's registry. It SHALL be able to carry one host value, set once with `set_host` and read with
`host`, that returns the MoonBit value embedding the dependency object. `release_host` SHALL drop the
object's reference to its host; `host` SHALL then return nothing, and `set_host` SHALL still fail.

#### Scenario: Host value
- **WHEN** a `Button` value embeds a dependency object and sets itself as the object's host value
- **THEN** code that holds only the dependency object reads the `Button` back through the matching value key, and a second attempt to set the host value fails

#### Scenario: Released host
- **WHEN** that object's host is released with `release_host`
- **THEN** `host` returns nothing, `set_host` with the `Button` fails, and the object's property values are unchanged

### Requirement: Releasing object cycles

On native and linear wasm, after its release step, each of these SHALL be reclaimed when dropped: a
hosted object after `release_host`; a linked tree after its subtrees are detached; an object after
the handlers that capture it are removed; an isolated registry whose extension records store its
`RegistryId`, with no step. Probes SHALL live in an unpublished test package; `wasm-gc` and `js` run
the fixtures without GC assertions. The README states each step per backend.

#### Scenario: Hosted leaf
- **WHEN** on native and linear wasm a `Button` that hosts its dependency object calls `release_host` and both are dropped
- **THEN** the reclamation test observes both freed

#### Scenario: Handler that captures its object
- **WHEN** a change handler captures the object it is added to, `remove_change_handler` removes it, and the object is dropped
- **THEN** the reclamation test observes the object and the handler freed on native and linear wasm

#### Scenario: Linked tree
- **WHEN** a `Panel` with two children is detached child by child and every element is dropped
- **THEN** the reclamation test observes every element freed on native and linear wasm

#### Scenario: Isolated registry with records
- **WHEN** an isolated registry has owner types, properties with metadata for derived types and an added owner, and, in an extension table, records that hold its `RegistryId` and these types and handles, and the registry is dropped
- **THEN** the reclamation test observes the registry and its records freed on native and linear wasm

#### Scenario: Fixtures on garbage-collected targets
- **WHEN** the four fixtures run on `wasm-gc` and `js`
- **THEN** each completes its release steps and behavioural assertions without any reclamation assertion, and `pkgs/dependency-object/src` contains no target-specific probe code

### Requirement: Object extension slots

A dependency object SHALL store per-object data under a `ValueKey[T]` with `set_extension` and return
it with `extension`, so that other packages of the module, such as the routed event handler lists of
`add-routed-events`, keep data on the object. A slot SHALL be readable only through its key, and
writing it SHALL NOT notify or change any property value.

#### Scenario: Slot read through its key
- **WHEN** a package stores a list under its key on a `Button` object
- **THEN** reading that key on the `Button` returns the list, reading it on another `Button` returns nothing, and no change handler runs

### Requirement: Register a dependency property

`register` SHALL create a dependency property from a name, an owner type, a value key `ValueKey[T]`
with its equality (or an explicit `equal` function), a required `default_value : T`, optional
metadata and an optional validation callback. It SHALL fail when the owner type already has a
property or added owner with that name, or when the default value fails validation.

#### Scenario: Duplicate name
- **WHEN** `Width` is registered on `Panel` twice
- **THEN** the second registration fails with an error that names `Panel.Width`

#### Scenario: Same name on another owner type
- **WHEN** `Width` is registered on `Panel` and on `Image`, which do not derive from each other
- **THEN** both registrations succeed and return different properties

#### Scenario: Invalid default value
- **WHEN** `Opacity` is registered with default 2.0 and a validation callback that accepts 0.0 to 1.0
- **THEN** registration fails with an error that names `Opacity` and the default value

### Requirement: Value equality

A property SHALL decide "changed" with one comparator: its `equal` argument, else its value key's.
The built-in comparators of the shared `Float` and `Double` keys SHALL treat two NaNs as equal, as
WPF's `Object.Equals` does. Values without a suitable `Eq` SHALL use an explicit comparator or a key
that compares by identity. Notification, current values and `equal_values` SHALL use the same
comparator.

#### Scenario: NaN set over NaN
- **WHEN** `Ratio`, a `Double` property, holds local NaN and `set_value(Ratio, NaN)` is called
- **THEN** no change callback or handler runs

#### Scenario: NaN current value over a NaN base
- **WHEN** `Ratio` has local NaN and `set_current_value(Ratio, NaN)` is called
- **THEN** nothing is notified and no current value is stored, so `read_local_value(Ratio)` returns the local NaN

#### Scenario: Erased NaN equality
- **WHEN** `equal_values` of the handle of `Ratio` compares NaN with NaN, and NaN with 1.0
- **THEN** it returns true and false

#### Scenario: Identity comparator
- **WHEN** `Tag` uses a key made with `ValueKey::by_identity`, holds a value `v`, and is set to `v` again and then to a distinct value with the same contents
- **THEN** the first set does not notify and the second notifies once

### Requirement: Registration metadata

`register` and `register_read_only` SHALL install the supplied change callback, coercion callback and
options for the owner type and its subclasses, and the default metadata SHALL hold only the default
value, as WPF `Register`. `register_attached` and `register_attached_read_only` SHALL use the supplied
metadata as the default metadata, as WPF `RegisterAttached`. Supplied metadata that has a default value
SHALL fail, because `default_value` gives it.

#### Scenario: Default value in registration metadata
- **WHEN** `Padding` is registered on `Control` with `default_value` 0 and metadata with default 4
- **THEN** the registration fails with an error that names `Control.Padding`, and looking up `Control.Padding` finds nothing

#### Scenario: Override for the registering type
- **WHEN** `Width` and the read-only `IsPressed` are registered on `ButtonBase` without metadata, `Height` with a change callback, and each is then overridden for `ButtonBase` with another default, `IsPressed` with its key
- **THEN** the override of `Width` succeeds, and those of `IsPressed` and `Height` fail as a second override, as in WPF, where `Register` without metadata gives the type none and `RegisterReadOnly` always does

#### Scenario: Ordinary property on an unrelated type
- **WHEN** `Width` is registered on `Panel` with a change callback and a coercion callback that clamps to 100, and `set_value(Width, 150.0)` is called on a `Button` that does not derive from `Panel`
- **THEN** `get_value(Width)` on the `Button` returns 150.0 and the change callback does not run

#### Scenario: Ordinary property on a derived type
- **WHEN** `StackPanel` derives from `Panel` and `set_value(Width, 150.0)` is called on a `StackPanel`
- **THEN** `get_value(Width)` returns 100.0 and the change callback runs once

#### Scenario: Attached property metadata on any type
- **WHEN** `Grid.Row` is registered attached with a change callback, and `set_value(Grid.Row, 2)` is called on a `Button`
- **THEN** the change callback runs once

### Requirement: Property identity is immutable

A registered property's name, owner type, value type, validation callback and default metadata SHALL
NOT change after registration. Metadata passed to an override SHALL NOT change after the override is
applied.

#### Scenario: Metadata reads are stable
- **WHEN** `Width` is registered on `Panel` with default 0.0 and `Button` later overrides it with default 4.0
- **THEN** `get_metadata(Width, Panel)` still reports default 0.0, and `info()` of `Width` reports the same name, owner type, value key id and flags as before the override

### Requirement: Any property on any dependency object

Any dependency property SHALL be readable and settable on any dependency object of the same
registry, whatever its owner type. An object SHALL use the metadata of its type, else of its nearest
base type that has metadata, else the property's default metadata. Owner types SHALL govern name
lookup only.

#### Scenario: Property read on an unrelated type
- **WHEN** `Width` is registered on `Panel` with default 0.0 and `get_value(Width)` is called on a `Button` that does not derive from `Panel`
- **THEN** the call returns 0.0

#### Scenario: Property set on an unrelated type
- **WHEN** `set_value(Width, 10.0)` is called on that `Button`
- **THEN** `get_value(Width)` on the `Button` returns 10.0

### Requirement: Attached properties

`register_attached` SHALL register a dependency property with the same rules as `register`, marked
attached. An attached property SHALL resolve, store and notify on any dependency object exactly as
other dependency properties do.

#### Scenario: Attached property on another type
- **WHEN** `Grid.Row` is registered as attached with default 0 and `set_value(Grid.Row, 2)` is called on a `Button`
- **THEN** `get_value(Grid.Row)` returns 2 on that `Button` and 0 on another `Button`, and the property reports that it is attached

### Requirement: Read-only properties

`register_read_only` and `register_attached_read_only` SHALL return a `DependencyPropertyKey[T]` with
the property. On a read-only property, `set_value` and `clear_value` SHALL fail and `set_with_key` and
`clear_with_key` with its key SHALL succeed. `set_current_value` SHALL always fail on a read-only
property, as WPF has no key form of `SetCurrentValue`. Reading and `coerce_value` SHALL need no key.

#### Scenario: Set without the key
- **WHEN** `IsPressed` is registered read-only on `ButtonBase` and `set_value(IsPressed, true)` is called
- **THEN** the call fails with an error that names `ButtonBase.IsPressed` as read-only and the value is unchanged

#### Scenario: Set with the key
- **WHEN** `set_with_key` is called with the key of `IsPressed` and true
- **THEN** `get_value(IsPressed)` returns true

#### Scenario: Clear with and without the key
- **WHEN** `IsPressed` has the default false and the value true, and `clear_value(IsPressed)` and then `clear_with_key` with its key are called
- **THEN** the first call fails with an error that names `ButtonBase.IsPressed` as read-only, and after the second `get_value(IsPressed)` returns false with one change from true to false

#### Scenario: Current value on a read-only property
- **WHEN** `set_current_value(IsPressed, true)` is called
- **THEN** the call fails with an error that names `ButtonBase.IsPressed` as read-only and the value is unchanged

### Requirement: Add an owner type

`add_owner` SHALL make a property resolvable by name on another owner type of the same registry and
SHALL return the same property. Metadata passed to it SHALL apply as an override for that type. It
SHALL fail before the name is added when the new owner already has a property with that name, or when
metadata is passed for a read-only property. Without metadata it SHALL be allowed on a read-only
property.

#### Scenario: Same identity
- **WHEN** `TextElement.FontSize` is added to `Control` as an owner
- **THEN** looking up `Control.FontSize` returns the same property as `TextElement.FontSize`, and a value set through one is read through the other

#### Scenario: Name clash
- **WHEN** `Control` already has a property named `FontSize` and `TextElement.FontSize` is added to `Control` as an owner
- **THEN** `add_owner` fails with an error that names `Control.FontSize`

#### Scenario: Read-only property with metadata
- **WHEN** `IsPressed` is read-only on `ButtonBase` and `add_owner` adds it to `ToggleSwitch` with metadata
- **THEN** the call fails with an error that names `ButtonBase.IsPressed` as read-only, and looking up `ToggleSwitch.IsPressed` finds nothing

#### Scenario: Read-only property without metadata
- **WHEN** `add_owner` adds `IsPressed` to `ToggleSwitch` without metadata, and the key holder then calls `override_metadata` for `ToggleSwitch` with the key and default true
- **THEN** both calls succeed, looking up `ToggleSwitch.IsPressed` returns the same property, and a new `ToggleSwitch` reads true

### Requirement: Property lookup

Looking up a property by owner type and name SHALL search the owner type, then its base types in
order, and SHALL return an erased property handle with the property's name, owner type, value key,
and its attached and read-only flags, or nothing.

#### Scenario: Lookup through a base type
- **WHEN** `Padding` is registered on `Control` and `Button` derives from `Control`
- **THEN** looking up `Padding` on `Button` returns the handle of `Control.Padding`

#### Scenario: Unknown name
- **WHEN** looking up `Missing` on `Button`
- **THEN** the lookup returns nothing

### Requirement: Erased values

An `AnyValue` SHALL carry a value and the identity of the `ValueKey[T]` that wrapped it, and SHALL
give the value back as `T` only through that key. `PropertyInfo::equal_values` SHALL compare two
`AnyValue`s with the property's equality and SHALL return false when either has another key.

#### Scenario: Read back through the key
- **WHEN** 10.0 is wrapped with the `Double` value key
- **THEN** unwrapping it with the `Double` value key returns 10.0 and unwrapping it with another key returns nothing

#### Scenario: Erased equality
- **WHEN** `equal_values` of the handle of `Width` compares 10.0 with 10.0, 10.0 with 11.0, and 10.0 with the `String` value `"10"`
- **THEN** it returns true, false and false

### Requirement: Erased property access

Erased get, set, set current value, clear and coerce SHALL use `AnyValue`, SHALL fail when the value's key
is not the property's value key, and SHALL apply the typed read-only, validation and registry rules;
erased `set_current_value` SHALL fail on a read-only property. Erased `set_with_key` and
`clear_with_key` SHALL accept only the property's own `PropertyKeyInfo`; another property's key, or
a key used with a writable property, SHALL fail and leave the value unchanged.

#### Scenario: Wrong value key
- **WHEN** an `AnyValue` wrapped with the `String` key is set through the erased handle of `Width`, whose value type is `Double`
- **THEN** the call fails with an error that names `Panel.Width` and the value is unchanged

#### Scenario: Erased read
- **WHEN** the erased handle of `Width` reads an object whose `Width` is 10.0
- **THEN** unwrapping the result with the `Double` value key returns 10.0

#### Scenario: Erased coercion
- **WHEN** `Value` has local value 15 and was coerced to `Maximum` 10, `Maximum` is raised to 20, and `coerce_value` is called through the erased handle of `Value`
- **THEN** `get_value(Value)` returns 15, as after the typed `coerce_value`

#### Scenario: Erased write to a read-only property
- **WHEN** `set_value` and `set_current_value` are called through the erased handle of the read-only `IsPressed` without its key
- **THEN** both calls fail with an error that names `ButtonBase.IsPressed` as read-only and the value is unchanged, and erased `set_with_key` with `info()` of its key succeeds

#### Scenario: Erased write with a wrong key
- **WHEN** `IsPressed` and `IsFocused` are read-only with keys `K1` and `K2`, and erased `set_with_key` and `clear_with_key` on `IsPressed` are called with `K2`, and erased `set_with_key` on the writable `Width` is called with `K1`
- **THEN** each call fails with an error that names the property it was called on, and every value is unchanged

### Requirement: Value precedence

`get_value` SHALL return the effective value: the base value, taken from the local value, else the
inherited value, else the metadata default, with any current value applied over it, and then
coercion. A default value SHALL be coerced only as "Coercion of default values" states.
`read_local_value` SHALL return the current value when one is set, else the local value, else unset.

#### Scenario: Default, local and cleared values
- **WHEN** `Width` has default 0.0, then `set_value(Width, 10.0)`, then `clear_value(Width)`
- **THEN** `get_value(Width)` returns 0.0, then 10.0, then 0.0, and `read_local_value(Width)` is unset at the end

### Requirement: Local value enumeration

`local_values` SHALL return a snapshot of the properties of an object for which `read_local_value` is
not unset, attached properties and current values included, each with that value, in property
registration order, as WPF `DependencyObject.GetLocalValueEnumerator` does. Later changes to the
object SHALL NOT change a snapshot already returned.

#### Scenario: Local and attached values
- **WHEN** a `Button` has default `Width`, `set_value(Height, 5.0)` and `set_value(Grid.Row, 1)`, where `Height` was registered before `Grid.Row`
- **THEN** `local_values` returns `Height` with 5.0 and then `Grid.Row` with 1, and not `Width`

#### Scenario: Current value enumerated
- **WHEN** a `CheckBox` has no local `IsChecked` and `set_current_value(IsChecked, true)` is called
- **THEN** `local_values` lists `IsChecked` with true

#### Scenario: Snapshot
- **WHEN** `local_values` is taken and then `clear_value(Height)` is called
- **THEN** the snapshot still lists `Height` with 5.0

### Requirement: Clear value

An authorized `clear_value` SHALL remove the local value and any current value of the property on
that object, leave every other layer unchanged and resolve the remaining base: an inherited base
SHALL be coerced again, also when there was no local value, and a plain default SHALL be used uncoerced.
Clearing a property with nothing stored SHALL succeed and SHALL NOT notify.

#### Scenario: Clear without a local value
- **WHEN** `clear_value(Width)` is called on an object that has no local, current, coerced or inherited value for `Width`
- **THEN** the call succeeds and no change callback or handler runs

#### Scenario: Clear to an inherited base is coerced
- **WHEN** `TextElement.FontSize` is inheritable, `A`'s type coerces values above 16 to 16, `A` inherits 20 from `Root` and has local `FontSize` 10, and `clear_value(FontSize)` is called on `A`
- **THEN** `get_value(FontSize)` on `A` returns 16 and one change from 10 to 16 is notified

#### Scenario: Clear with only an inherited value
- **WHEN** the coercion of `A` clamps to a limit, `A` inherits 20 from `Root` with the limit 16, the limit is lowered to 14 without another call, and `clear_value(FontSize)` is called on `A`, which has no local value
- **THEN** `get_value(FontSize)` on `A` returns 14 and one change from 16 to 14 is notified, as WPF coerces whatever is not the default

### Requirement: Validation

The validation callback SHALL belong to the property and SHALL NOT be overridable. It SHALL run on
the default value at registration, on the default of an override only when the override supplies
one, and on every value passed to `set_value` and `set_current_value`. A rejected value SHALL leave
all stored values unchanged.

#### Scenario: Rejected value
- **WHEN** `Opacity` is 0.5, validation accepts 0.0 to 1.0, and `set_value(Opacity, 2.0)` is called
- **THEN** the call fails with an error that names `Opacity` and the value, and `get_value(Opacity)` returns 0.5

#### Scenario: Override without a default
- **WHEN** `Opacity`'s validation callback counts its calls, and after registration `Image` overrides `Opacity` with only a change callback
- **THEN** the override succeeds and the validation callback is not called by it

### Requirement: Coercion

The coercion callback `(DependencyObject, T) -> T raise` of the metadata for the object's type SHALL
compute the effective value from the base value, or from the current value while one is set, except
for default values as "Coercion of default values" states. Coercion SHALL run before the new entry is
committed. A coerced value SHALL NOT be validated again. `coerce_value` SHALL run the coercion again
and SHALL notify when the effective value changes.

#### Scenario: Coerced value
- **WHEN** `Value` has a coercion callback that clamps to `Maximum` = 10 and `set_value(Value, 15)` is called
- **THEN** `get_value(Value)` returns 10 and `read_local_value(Value)` returns 15

#### Scenario: Coerced value is not validated
- **WHEN** `Value` accepts only values below 100 and its coercion callback returns 200 for every base value
- **THEN** `set_value(Value, 5)` succeeds and `get_value(Value)` returns 200

#### Scenario: Coercion error leaves the set uncommitted
- **WHEN** `Value` is 3, and its coercion callback first sets `Maximum` to 50 on the same object and then fails, while `set_value(Value, 7)` runs
- **THEN** `set_value` returns the callback's error, `get_value(Value)` and `read_local_value(Value)` still return 3, `Maximum` is 50, and no change of `Value` is notified

#### Scenario: Coercion that sets its own property
- **WHEN** `Value` is 0, its coercion callback returns what it gets and first sets `Value` to 2 when it gets 1, and `set_value(Value, 1)` is called
- **THEN** `Value` notifies a change from 0 to 2 and then one from 0 to 1, because the old value is taken before coercion, and `get_value(Value)` returns 1

### Requirement: Coercion of default values

A default value SHALL NOT be coerced when it is read with nothing stored, or when `clear_value` makes
it the base value, as WPF, Avalonia and MAUI agree. `coerce_value`, and any other re-evaluation that
falls back to the default, such as removal from a parent, SHALL coerce it, as WPF does, and store the
result until the next re-evaluation.

#### Scenario: Default is not coerced on read
- **WHEN** `Value` has default 0, its coercion callback clamps to `Minimum` = 1, and nothing is stored
- **THEN** `get_value(Value)` returns 0 and no change is notified

#### Scenario: Default is not coerced after clear_value
- **WHEN** `set_value(Value, 5)` is called and then `clear_value(Value)`
- **THEN** `get_value(Value)` returns 0 and one change from 5 to 0 is notified

#### Scenario: coerce_value coerces the default
- **WHEN** nothing is stored for `Value` and `coerce_value(Value)` is called
- **THEN** `get_value(Value)` returns 1, one change from 0 to 1 is notified, and `read_local_value(Value)` is unset

#### Scenario: Fallback to the default on removal is coerced
- **WHEN** `TextElement.FontSize` is an inheritable attached property with default 12, `A`'s type overrides it with a coercion of values below 14 to 14, `A` inherits 20 from `Root`, and `Root` removes `A`
- **THEN** `get_value(FontSize)` on `A` returns 14 and one change from 20 to 14 is notified

### Requirement: Current values

`set_current_value` SHALL validate a value and replace any current or coerced modifier: a value that
differs from the base applies as a current value without changing which layer supplies the base; a
value equal to the base clears a prior current value and re-coerces from the base. It SHALL notify
when the effective value changes. If coercion changes the current value, the result SHALL be stored
as an ordinary coerced value. `clear_value` or a new base value SHALL discard a current value.

#### Scenario: Current value over a local value
- **WHEN** `IsChecked` has local value false and `set_current_value(IsChecked, true)` is called
- **THEN** `get_value(IsChecked)` returns true and `read_local_value(IsChecked)` returns true, as WPF's `ReadLocalValue` returns the current value

#### Scenario: Current value over the default value
- **WHEN** `IsChecked` has default false and no local value, and `set_current_value(IsChecked, true)` is called
- **THEN** `get_value(IsChecked)` returns true and `read_local_value(IsChecked)` returns true

#### Scenario: Current value discarded by clear_value
- **WHEN** `IsChecked` has default false, `set_current_value(IsChecked, true)` is called, then `clear_value(IsChecked)`
- **THEN** `get_value(IsChecked)` returns false, `read_local_value(IsChecked)` is unset, and one change from true to false is notified

#### Scenario: Coercion replaces the current value
- **WHEN** `Value` has local value 5, its coercion callback clamps to `Maximum` = 10, and `set_current_value(Value, 15)` is called
- **THEN** `get_value(Value)` returns 10 and `read_local_value(Value)` returns 5, because a coerced result that differs from the current value is an ordinary coerced value

#### Scenario: Second coercion after the current value is dropped
- **WHEN** after that `Maximum` is raised to 20 and `coerce_value(Value)` is called
- **THEN** `get_value(Value)` returns 5 and one change from 10 to 5 is notified, because coercion starts again from the local base value

#### Scenario: Explicit coercion reapplies a current value
- **WHEN** `Value` has local value 5, `Maximum` is 20, `set_current_value(Value, 15)` is called and then `coerce_value(Value)`
- **THEN** `get_value(Value)` and `read_local_value(Value)` both return 15 and `coerce_value` notifies nothing

#### Scenario: Current value that is not valid any more
- **WHEN** the validation callback accepts 15 when `set_current_value(Value, 15)` is called and rejects it when `coerce_value(Value)` is called after that
- **THEN** `coerce_value` fails with an error that names `Value` and 15, coercion does not run, and the current value stays, because WPF `CoerceValue` sets the current value again

#### Scenario: Current value discarded by a new local value
- **WHEN** a current value true is set over local value false, then `set_value(IsChecked, false)` is called
- **THEN** `get_value(IsChecked)` returns false

#### Scenario: Current value equal to the base clears a prior current value
- **WHEN** `IsChecked` has local value false and current value true, and `set_current_value(IsChecked, false)` is called
- **THEN** `get_value(IsChecked)` and `read_local_value(IsChecked)` return false, no current value remains, and one change from true to false is notified

#### Scenario: Current value equal to the base re-coerces
- **WHEN** `Value` has local value 5, `Maximum` is 20, `set_current_value(Value, 15)` is called, `Maximum` is lowered to 4 without calling `coerce_value`, and `set_current_value(Value, 5)` is called
- **THEN** the second call drops the current value, coerces the base 5 to 4, `get_value(Value)` returns 4 and one change from 15 to 4 is notified

### Requirement: Metadata overrides

`override_metadata` SHALL attach metadata for one owner type to a property. Resolution on an object
SHALL use the metadata of its type or of its nearest base type that has metadata, else the default
metadata. An omitted default value or coercion callback SHALL be taken from the nearest base metadata
available when the override is applied; a later override of a base type SHALL leave already merged
metadata unchanged.

#### Scenario: Overridden default
- **WHEN** `Control.Padding` has default 0, `Button` derives from `Control`, and `Button` overrides it with default 4
- **THEN** `get_value(Padding)` returns 4 on a new `Button` and 0 on a new `Control`

#### Scenario: Omitted default is inherited
- **WHEN** `Control.Padding` has default 0 and a coercion callback, and `Button` overrides it with only a change callback
- **THEN** a `Button` resolves `Padding` with default 0 and the `Control` coercion callback

#### Scenario: Later base override leaves merged metadata unchanged
- **WHEN** `Control` derives from `FrameworkElement`, `FrameworkElement.Margin` has default 0, `Button` (derived from `Control`) overrides it with only a change callback, and `Control` then overrides it with default 2
- **THEN** `get_metadata(Margin, Button)` reports default 0, `get_metadata(Margin, Control)` reports default 2, and a type derived from `Control` without its own override reads 2

### Requirement: Merge of change callbacks and options

An override SHALL chain change callbacks: the callbacks of the base metadata run first, then the
override's. Each extension option SHALL state its merge rule. For `inherits` and `logical_content`,
an option omitted from an override SHALL keep the base metadata's setting, and an option given
explicitly, such as `inherits(false)`, SHALL replace it.

#### Scenario: Chained change callbacks
- **WHEN** `Control.Padding` has a change callback, `Button` overrides it with another change callback, and `Padding` changes on a `Button`
- **THEN** the `Control` callback runs and then the `Button` callback, each once

#### Scenario: Option kept by an override
- **WHEN** the attached `TextElement.FontSize` sets `inherits(true)` and `Button` overrides it with only a default value
- **THEN** `inherits()` of `get_metadata(FontSize, Button)` is still true

#### Scenario: Option replaced by an override
- **WHEN** `Border` overrides `TextElement.FontSize` with `inherits(false)`
- **THEN** `inherits()` of `get_metadata(FontSize, Border)` is false, and of `get_metadata(FontSize, Button)` still true

### Requirement: Override rules

An override SHALL be allowed once per owner type and property, for any registered type. Only an
explicitly supplied default value SHALL be validated. A read-only property SHALL need its key. An override made
after objects exist SHALL NOT be rejected; it SHALL apply to later reads of values that are not
stored, SHALL leave stored values and stored coercion results as they are, and SHALL NOT notify. That
last behavior is MoonBit-defined and outside the compatibility contract.

#### Scenario: Second override fails
- **WHEN** `Button` overrides `Padding` twice
- **THEN** the second override fails with an error that names `Control.Padding` and `Button`

#### Scenario: Override default fails validation
- **WHEN** `Opacity` accepts 0.0 to 1.0 and `Image` overrides it with default 3.0
- **THEN** the override fails with an error that names `Opacity` and the default value

#### Scenario: Override of a read-only property without its key
- **WHEN** `Button` overrides the read-only `IsPressed` without its key
- **THEN** the override fails with an error that names `ButtonBase.IsPressed` as read-only

#### Scenario: Override of a read-only property with another key
- **WHEN** `Button` overrides the read-only `IsPressed` with the key of `IsFocused`, and the writable `Width` with any key
- **THEN** each override fails with an error that names the property, and its metadata is unchanged

#### Scenario: Late override (MoonBit-defined, outside the compatibility contract)
- **WHEN** `B1`, a `Button` with nothing stored for `Padding`, and `B2`, a `Button` with local `Padding` 2, exist, and `Button` then overrides `Padding` with default 4
- **THEN** the override succeeds, no change is notified, the next `get_value(Padding)` returns 4 on `B1` and 2 on `B2`, and a new `Button` reads 4

### Requirement: Change notification

When an operation changes the effective value, judged by the property's equality, the object SHALL
commit the new state, run the metadata change callbacks once with the old and new values, then copy
its handler list and run the copied object change handlers in registration order. A nested
notification SHALL take its own copy. An operation that leaves the effective value equal SHALL NOT
notify.

#### Scenario: No notification for an equal value
- **WHEN** `Width` is 10.0 and `set_value(Width, 10.0)` is called
- **THEN** no change callback or handler runs

#### Scenario: Callbacks before handlers
- **WHEN** `Width` has a change callback, two object change handlers are added, and `Width` changes
- **THEN** the change callback runs, then the first handler, then the second, and each reads the new value from the object

#### Scenario: Metadata callback removes a handler
- **WHEN** `Width`'s change callback removes the object's only change handler and `Width` changes twice
- **THEN** the handler never runs, because the handler list is copied after the metadata callbacks

#### Scenario: Metadata callback adds a handler
- **WHEN** `Width`'s change callback adds a change handler on its first call only, and `Width` changes once
- **THEN** the added handler runs once for that change

#### Scenario: Coerce on dependency change
- **WHEN** `Maximum` changes from 10 to 5, its change callback calls `coerce_value(Value)`, and `Value` has local value 8
- **THEN** `Value` notifies one change from 8 to 5

### Requirement: Change handler tokens

`add_change_handler(obj, handler)` SHALL return a `HandlerToken`; `remove_change_handler(obj, token)`
SHALL remove only that handler, or return false and change nothing for a token already removed or
of another object. A handler added or removed by an object change handler SHALL take effect from the
next notification; one added or removed by a metadata change callback, in the current one.
`HandlerToken::new()` SHALL mint a token unequal to every earlier one, with public `Eq` and `Hash`.

#### Scenario: Remove during notification
- **WHEN** the first of two handlers removes the second while `Width` changes
- **THEN** the second handler still runs for that change and does not run for the next change

#### Scenario: Token of another object
- **WHEN** a handler is added to `A` with token `t`, and `remove_change_handler(B, t)` is called on another object `B`, then `remove_change_handler(A, t)` twice
- **THEN** the call on `B` returns false and `A`'s handler still runs on the next change of `A`, the first call on `A` returns true, and the second returns false

#### Scenario: Minted tokens
- **WHEN** two tokens are minted with `HandlerToken::new()` and a third is returned by `add_change_handler`
- **THEN** the three tokens are pairwise unequal, and each is equal to itself and finds its own entry in a hash map keyed by tokens

### Requirement: Nested changes

A change made from a coercion callback, change callback or handler SHALL run with its notifications
immediately, inside the outer notification.

#### Scenario: Nested change from a change callback
- **WHEN** `Maximum`'s change callback calls `coerce_value(Value)` and an object change handler records each notification
- **THEN** the handler records the `Value` change before the `Maximum` change

### Requirement: Shared nesting guard

A property mutation SHALL enter the shared guard of `guard_nesting` before validation, custom
equality, coercion and notification, and a tree edit that can run inheritance callbacks before its
validation; each SHALL restore the depth on every exit. Nesting past the constant `nesting_limit`
SHALL fail with a nesting-limit error naming the property or label instead of overflowing the stack.
Mutations, tree edits and routed event raises SHALL share this one depth.

#### Scenario: Runaway nesting
- **WHEN** `A`'s change handler sets `A` to its new value plus 1 on every change
- **THEN** the outermost `set_value` fails with a nesting-limit error that names `A`, and the process does not crash on any target

#### Scenario: Recursive coercion
- **WHEN** `B`'s coercion callback calls `set_value(B, base + 1)` on the same object every time it runs
- **THEN** the outermost `set_value` fails with a nesting-limit error that names `B`, and the process does not crash on any target

#### Scenario: Recursive validator
- **WHEN** `V`'s validation callback calls `set_value(V, x + 1)` on a fixed object, records any error it catches, and returns true
- **THEN** on every target the recursion stops at `nesting_limit`, the innermost call records a nesting-limit error that names `V`, and the process does not crash

#### Scenario: Recursive comparator
- **WHEN** `E`'s explicit equality function calls `set_value(E, a + 1)` on a fixed object, records any error it catches, and returns false
- **THEN** on every target the recursion stops at `nesting_limit`, the innermost call records a nesting-limit error that names `E`, and the process does not crash

#### Scenario: Callback-driven tree edit
- **WHEN** every element the fixture creates has a handler for the inheritable `FontSize` that creates a fresh parent with local `FontSize` one above the element's new value and a fresh element, and adds the fresh element to that parent; and the first such element is added to a parent with `FontSize` 20
- **THEN** on every target the chain of nested adds fails with a nesting-limit error that reaches the first caller, the process does not crash, and a later independent add succeeds

#### Scenario: Mixed recursion
- **WHEN** a stand-in `Click` raise runs its handlers inside `guard_nesting("Click", ...)`, each `Click` handler toggles `Width` between 0 and 1, and every effective change of `Width` raises `Click` synchronously
- **THEN** the guard fails at the configured depth, the nesting-limit error reaches the first caller on every target, and a later independent raise of `Click` whose handler does not toggle `Width` succeeds

#### Scenario: Depth restored after an error
- **WHEN** after the runaway nesting error, `C`'s change handler makes 10 nested changes of `C` from a top-level `set_value`
- **THEN** every change succeeds and notifies

### Requirement: Errors from callbacks and handlers

An error from a coercion callback SHALL leave the operation that ran it uncommitted. An error from a
change callback or handler SHALL propagate out of the operation that triggered it and SHALL skip the
remaining callbacks and handlers of that notification. In every case the values committed before the
error, including those of completed nested mutations, SHALL stay, and the nesting depth SHALL be
restored.

#### Scenario: Handler error
- **WHEN** `Width` has two change handlers, the first fails on its first call only, and `set_value(Width, 10.0)` is called
- **THEN** `set_value` returns the handler's error, the second handler does not run, `get_value(Width)` returns 10.0, and a later `set_value(Width, 11.0)` runs both handlers

#### Scenario: Metadata callback error
- **WHEN** `Width` has a base and a derived change callback and one change handler, and the base callback fails for `set_value(Width, 10.0)`
- **THEN** `set_value` returns its error, neither the derived callback nor the handler runs, and `get_value(Width)` returns 10.0

### Requirement: Registry extension tables

A registry SHALL store extension tables keyed by a value key, with `set_extension` and `extension`,
so that other packages of the module keep per-registry data, such as routed events, class handlers
and property path registrations, in the same registry as owner types and properties.

#### Scenario: Per-registry extension
- **WHEN** a package stores a table under its value key in a test registry
- **THEN** reading that key from the test registry returns the table and reading it from the default registry returns nothing
