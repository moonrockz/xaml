# property-value-inheritance Specification

## Purpose
Defines property value inheritance in `moonrockz/dependency-object`: how an element takes the value
of an inheritable property from its logical ancestors, and when inherited values are re-evaluated and
notified, following WPF and Avalonia. Unless a scenario says otherwise, `FontSize` is the attached
property `TextElement.FontSize`, registered with `inherits(true)` and default 12.

## Requirements

### Requirement: Inheritable properties

A property SHALL inherit on an element when the metadata for its type sets `inherits(true)`. The
element's inherited base SHALL be the value of its nearest supplying ancestor: one on which the
property inherits and which holds a local, current, stored coerced or inherited value. With none it
SHALL use its own default. Coercion SHALL follow the dependency-property rules, including their
exceptions for an untouched default and a clear that returns to the default.

#### Scenario: Child inherits from its parent
- **WHEN** a `Panel` has local `FontSize` 20 and a `Button` is added as its logical child
- **THEN** `get_value(FontSize)` on the `Button` returns 20 and `read_local_value(FontSize)` on it is unset

#### Scenario: Coercion on top of an inherited value
- **WHEN** the `Button` metadata of `FontSize` coerces values above 16 to 16 and its parent's `FontSize` is 20
- **THEN** `get_value(FontSize)` on the `Button` returns 16

#### Scenario: Property that does not inherit
- **WHEN** `Width` does not set `inherits` and a `Panel` with `Width` 100 has a child `Button`
- **THEN** `get_value(Width)` on the `Button` returns the default

#### Scenario: Own default when no ancestor supplies a value
- **WHEN** `Button` overrides `FontSize` with default 14, and a `Panel` with nothing stored for `FontSize` has a `Button` child
- **THEN** `get_value(FontSize)` returns 12 on the `Panel` and 14 on the `Button`

### Requirement: Inheritance through elements of any type

Ordinary registration SHALL make a property inheritable on its owner and derived types when the
resolved metadata enables inheritance; an override or `add_owner` metadata SHALL be able to enable it
on another element type. An attached property SHALL inherit on any element type whose resolved
metadata enables inheritance. Non-elements SHALL neither inherit nor pass values on. The README SHALL
recommend attached registration for inheritance across unrelated types.

#### Scenario: Value passes an unrelated type
- **WHEN** a `Window` sets `TextElement.FontSize` to 20, a `Border` is the `Window`'s child and a `Button` is the `Border`'s child
- **THEN** `get_value(TextElement.FontSize)` returns 20 on the `Border` and on the `Button`

#### Scenario: Ordinary property enabled by an override
- **WHEN** `Foreground` is registered with `register` on `Control` with `inherits(true)` and default `"Black"`, `Window` and `Button` derive from `Control` and `Border` does not, `Border` overrides `Foreground` with `inherits(true)`, a `Border` is a `Window`'s child and a `Button` the `Border`'s child, and the `Window` sets `Foreground` to `"Red"`
- **THEN** `get_value(Foreground)` returns `"Red"` on the `Border` and on the `Button`

### Requirement: Inheritance turned off on a type

An override that omits `inherits` SHALL keep the base setting, and an override that sets
`inherits(false)` SHALL turn inheritance off on that type. An element of such a type SHALL neither
take nor supply the inherited value. The value SHALL pass through it to its descendants, so that they
read the same for every order in which the tree is built and the values are set.

#### Scenario: Intermediate element that does not inherit
- **WHEN** `Border` overrides `FontSize` with `inherits(false)`, `Button` overrides it with default 14, `Root` has child `Middle`, a `Border` at its default, which has child `Leaf`, a `Button`, and `Root` sets `FontSize` to 20
- **THEN** `Middle` reads 12 and does not notify, and `Leaf` reads 20 and notifies one change from 14 to 20

### Requirement: Propagation of value changes

A walk SHALL start when an element supplies another value, gets a new source for it, or starts or
stops supplying one, even when the value is equal. Descendants SHALL be re-evaluated depth-first in
child order, and each whose stored value changes SHALL notify. The walk SHALL pass through elements
with inheritance disabled and stop below an eligible element whose effective value and supplying
status stay. Failures follow "Order of tree edits"; `FlowDirection` re-coercion is out of scope.

#### Scenario: Notification order in a walk
- **WHEN** `Root` has children `A` and `B`, `A` has child `A1`, none has a local `FontSize`, and `FontSize` is set to 20 on `Root`
- **THEN** changes are notified on `Root`, `A`, `A1` and `B`, in that order

#### Scenario: Inheritance blocked by a local value
- **WHEN** `A` has local `FontSize` 14, `A1` is its child, and `FontSize` changes from 12 to 20 on `Root`
- **THEN** `A` and `A1` keep 14, neither notifies, and `B` changes to 20

#### Scenario: Entry starts and stops supplying a value
- **WHEN** `Button` overrides `FontSize` with default 14, `Root` with nothing stored has a `Button` child, and `Root` sets a local `FontSize` of 12, equal to its default, and then clears it
- **THEN** `Root` notifies nothing, and the `Button` notifies a change from 14 to 12 on the set and from 12 to 14 on the clear

#### Scenario: Eligible intermediate element at its default
- **WHEN** `Button` overrides `FontSize` with default 14, `Root` has child `Middle`, a `Panel` with nothing stored, which has child `Leaf`, a `Button`, and `Root` sets a local `FontSize` of 12
- **THEN** `Root` and `Middle` read 12 and notify nothing, and `Leaf` reads 12 and notifies one change from 14 to 12, because `Middle` starts supplying a stored inherited entry (Owner difference O1: WPF's walk stops at `Middle` and `Leaf` is not notified)

#### Scenario: Equal local value is a new source
- **WHEN** `Root` has `FontSize` 20, its child `A` inherits it, `A1` is `A`'s child and holds a current value of 16, and `A` sets a local `FontSize` of 20
- **THEN** `A` notifies nothing, and `A1` notifies one change from 16 to 20, because the new source discards its current value

### Requirement: Equal inherited values do not notify

An element whose inherited value is replaced by an equal value, by the property's equality, SHALL
NOT notify. A walk SHALL stop invalidating the property below an eligible element only when both its
effective value and its supplying status are unchanged; an element that starts or stops supplying
an equal value SHALL pass the walk on to its descendants.

#### Scenario: Equal inherited value
- **WHEN** `Root` has local `FontSize` 20 and child `A`, which has child `A1`, and `Root` sets a local `FontSize` of 20 again
- **THEN** no element notifies

#### Scenario: Coerced to an equal value
- **WHEN** `A`'s metadata coerces `FontSize` above 16 to 16, `A1` is `A`'s child, and `Root`'s `FontSize` changes from 20 to 30
- **THEN** `Root` notifies, `A` stays 16 and does not notify, and `A1` is not re-evaluated and does not notify

### Requirement: Current value over an inherited value

The inherited base SHALL be resolved while a current value overlays it, and a new inherited base
SHALL discard that current value. A local base SHALL keep precedence over a new inherited value, so a
current value over a local base stays. `clear_value` SHALL remove both the local and the current value.

#### Scenario: Current value is the one that is read and supplied
- **WHEN** `Root` has `FontSize` 20, its child `A` inherits it, `A1` is `A`'s child, and `set_current_value(FontSize, 16)` is called on `A`
- **THEN** `A` and `A1` each notify one change from 20 to 16, and `get_value(FontSize)` and `read_local_value(FontSize)` on `A` return 16 (Owner difference O4: WPF loses the current value when `A` has no inheritance cache)

#### Scenario: New inherited base discards the current value
- **WHEN** `Root` has `FontSize` 20, its child `A` inherits it and holds a current value of 16, and `Root`'s `FontSize` changes to 30
- **THEN** `A` notifies one change from 16 to 30 and `read_local_value(FontSize)` on `A` is unset

#### Scenario: Current value over a local base stays
- **WHEN** `A` has local `FontSize` 14 and a current value of 16, and `Root`'s `FontSize` changes from 20 to 30
- **THEN** `A` stays 16 and does not notify

### Requirement: Clearing a value on an intermediate element

`clear_value` on an element SHALL remove its local and current value so that it inherits again, and
SHALL re-evaluate and notify its descendants as for any change of the value it supplies.

#### Scenario: Clear on an intermediate element
- **WHEN** `Root` has `FontSize` 20, its child `A` has local `FontSize` 14, `A1` is `A`'s child, and `clear_value(FontSize)` is called on `A`
- **THEN** `A` and `A1` each notify one change from 14 to 20

### Requirement: Re-evaluation on reparenting

After the commit a walk SHALL visit the whole subtree depth-first in child order and notify each changed
element. An attach SHALL offer what the new parent supplies or what passes through it: an unchanged
effective value and supplying status ends a property on that branch, a changed coerced value is a new
source. A detach SHALL replace each inherited value whose source is outside the subtree. Both SHALL
pass through elements with inheritance disabled.

#### Scenario: Reparent notifies
- **WHEN** `Root1` has `FontSize` 20, `Root2` has `FontSize` 30, `A` with child `A1` is removed from `Root1` and added to `Root2`
- **THEN** the removal notifies `A` and `A1` from 20 to 12, and the add notifies them from 12 to 30

#### Scenario: Destination is the only source
- **WHEN** `A`, with no parent, child `A1` and nothing stored for `FontSize`, is added to `Root3`, which has `FontSize` 30
- **THEN** `A` and then `A1` notify one change from 12 to 30

#### Scenario: Reparent to an equal value does not notify
- **WHEN** `A`, with no parent and the default `FontSize` 12, is added to `Root4`, which has local `FontSize` 12
- **THEN** no element notifies

#### Scenario: Detached subtree keeps its local values
- **WHEN** `A` has local `FontSize` 14 and is removed from `Root1`
- **THEN** `A` keeps 14 and notifies nothing

#### Scenario: Attach across an element with inheritance disabled
- **WHEN** `Border` overrides `FontSize` with `inherits(false)`, `Middle`, a `Border` with child `Leaf`, a `Button`, has no parent, and `Middle` is added to `Root5`, which has `FontSize` 20; then `Root5` sets `FontSize` to 30
- **THEN** the add notifies one change of `Leaf` from 12 to 20 and nothing on `Middle`, which reads 12 (Owner difference O2: in WPF `Leaf` reads 20 or 12, depending on the inheritance caches of both, and does not notify), and the set notifies one change of `Leaf` from 20 to 30

#### Scenario: Attach to an element with inheritance disabled
- **WHEN** that `Border` type has the element `Middle`, a child of `Root5`, which has `FontSize` 20, and `Leaf`, a `Button` with default 12, is added to `Middle`
- **THEN** `Leaf` notifies one change from 12 to 20 and reads 20 (Owner difference O2)

#### Scenario: Own value of an element with inheritance disabled
- **WHEN** that `Middle` has local `FontSize` 14, and `Leaf` is added to it
- **THEN** `Leaf` reads 20, and `Middle` 14

#### Scenario: Detach across an element with inheritance disabled
- **WHEN** `Middle`, of that `Border` type, is a child of `Root` and has the children `Leaf1` and `Leaf2`, `Root`'s `FontSize` is set to 20, then `Middle` removes `Leaf1`, and then `Root` removes `Middle`
- **THEN** the set notifies `Leaf1` and `Leaf2` from 12 to 20, the first removal `Leaf1` from 20 to 12 and the second `Leaf2` from 20 to 12, so no element keeps the value of an ancestor that it does not have any more

#### Scenario: Attach walk continues below a local value
- **WHEN** `A`, with no parent and local `FontSize` 14, has child `A1`, which has child `A2`, and `A` is added to `Root6`, whose `FontSize` is 20 and whose inheritable attached `TextElement.Foreground` (default `"Black"`) is `"Red"`
- **THEN** no element changes `FontSize`, and `A`, `A1` and `A2` each notify one change of `Foreground` to `"Red"`, in that order

#### Scenario: Equal intermediate element starts supplying on attach
- **WHEN** `Button` overrides `FontSize` with default 14, `Middle`, a `Panel` with nothing stored and no parent, has child `Leaf`, a `Button`, and `Middle` is added to `Root8`, which has local `FontSize` 12
- **THEN** `Middle` reads 12 and notifies nothing, and `Leaf` reads 12 and notifies one change from 14 to 12, because `Middle` starts supplying a stored inherited entry with an equal value

#### Scenario: Coerced value as a new source on attach
- **WHEN** `A`'s type coerces `FontSize` above 16 to 16, `A` has child `A1`, and `A` with no parent is added to `Root7`, whose `FontSize` is 20
- **THEN** `A` notifies 12 to 16 and `A1` notifies 12 to 16, taking `A`'s coerced value as its source
