# xaml-event-wiring Specification

## Purpose
Defines routed event members in the XAML schema context and how loading wires XAML event members to
handlers that the caller registers by name in a handler table, because MoonBit has no reflection
over code-behind methods. This capability supports handler names for registered routed events, as
attributes and as property elements. Ordinary non-routed events, markup extensions that produce
handlers and enumerating registered routed events are out of scope.

Scenarios use the default namespace `urn:ui` with the XAML types `UIElement`, `ButtonBase` (base
`UIElement`, event members `Click` and `Pressed` for the bubble events `ButtonBase.Click` and
`ButtonBase.Pressed`, whose data has the key `Unit`, the shared key of `moonrockz/dependency-object`),
`Button` (base `ButtonBase`), `SpecialButton` (base `Button`) and `StackPanel` (base `UIElement`, whose `Children` content collection
adds its items as logical children), all mapped to element dependency objects of the default
registry. `AquariumFilter` is a type that does not derive from `UIElement` and registers the event
member `Clean` for its bubble event `AquariumFilter.Clean` with the `Unit` key. Loading "with a
handler table" means with `LoadSettings.event_handlers` set to that table's `to_handle()`.

## Requirements

### Requirement: Routed event members

`add_routed_event_member(name, event)` on a XAML type definition SHALL register an `Event` and an
`AttachedEvent` member of that name as a pair of the foundation's `add_paired_event_member`, with one
`EventAdder` built for the event. Both SHALL have the event as
their `routed_event`, which SHALL be none for other members, including those registered
directly with `add_event_member`. `is_event` SHALL be true for both kinds and `is_attached` for
`AttachedEvent`.

#### Scenario: Event member lookup
- **WHEN** `ButtonBase` registers the routed event member `Click` and `Click` is looked up on `Button`
- **THEN** the result is a member of kind `Event` named `Click`, declared on `ButtonBase`, whose `routed_event` equals the handle of `ButtonBase.Click`, and `is_event` is true and `is_attached` is false

#### Scenario: Attachable event lookup
- **WHEN** the attachable member `Click` is looked up on `ButtonBase`
- **THEN** the result is a member of kind `AttachedEvent` whose routed event is `ButtonBase.Click`, and `is_event` and `is_attached` are true

#### Scenario: One adder for both member kinds
- **WHEN** `ButtonBase` registers the routed event member `Click`
- **THEN** the `Event` member `Click` and the `AttachedEvent` member `Click` are a pair, each one's `paired_event()` giving the other, each has an `event_adder()`, and calling either with the five arguments of `EventAdder` (the `Button` XAML type, a `Button` object, the node array holding the one value node `"OnOk"`, a span and the handle of a handler table that holds `OnOk`) attaches `OnOk` to that button for `ButtonBase.Click`

#### Scenario: Event member without a routed event
- **WHEN** `Button` registers `add_event_member("Tapped", adder=a)` directly
- **THEN** `routed_event` of `Tapped` is none

### Requirement: Event member resolution

An event member registered on the element's type or a base type SHALL resolve unqualified. When the
element's type is assignable to `Owner`, `Owner.Name` SHALL resolve the instance member of `Owner`
(property, then event) first, then its attachable member. Otherwise `Owner.Name` SHALL resolve only
an attachable member, attached properties on `Owner` and its base types before attached events, each
nearest first, keeping the member's declaring type.

#### Scenario: Attached event declared on a base type
- **WHEN** `<StackPanel Button.Click="OnAny"/>` is read
- **THEN** `Button.Click` resolves to the `AttachedEvent` member whose routed event is `ButtonBase.Click` and whose declaring type is `ButtonBase`

#### Scenario: Attached property before an event
- **WHEN** `Button` declares the attached property `Tap`, `ButtonBase` registers the routed event member `Tap`, and `<StackPanel Button.Tap="1"/>` is read
- **THEN** `Button.Tap` resolves to the attached property `Tap` of `Button`, not an event member

### Requirement: Unknown and duplicate event members fail at load

Reading SHALL emit an unknown or repeated event member as member nodes without a diagnostic, as the
foundation lets unknown and duplicate members reach the node stream (its D17). Loading SHALL fail with
the foundation's unknown-member or duplicate-member error, which names the member and its source
range, when it reaches that member and before any adder runs for it.

#### Scenario: Instance and qualified spelling of one event
- **WHEN** `<Button Click="OnFirst" Button.Click="OnSecond"/>` is read and then loaded with both handlers in the table
- **THEN** both spellings resolve to the `Event` member `Click` of `ButtonBase`, reading emits both `Click` members without a diagnostic, and loading fails with a duplicate-member error that names `Click` at the range of `Button.Click`

#### Scenario: Event of an owner that is not an ancestor
- **WHEN** `<Button Clean="OnClean"/>` and `<Button AquariumFilter.Clean="OnClean"/>` are read and loaded with `OnClean` in the handler table
- **THEN** the first emits an unknown member `Clean` without a diagnostic and loading fails with an unknown-member error that names `Clean` and its source range; in the second `AquariumFilter.Clean` resolves to the `AttachedEvent` member whose routed event is `AquariumFilter.Clean`, and loading succeeds

#### Scenario: Unknown attached event
- **WHEN** `<StackPanel Button.Tapped="OnTap"/>` is read and loaded, and no type in the chain of `Button` registers `Tapped`
- **THEN** reading emits an unknown attachable member `Button.Tapped` without a diagnostic, and loading fails with an error that names `Button.Tapped` and its source range

### Requirement: Event member conflicts

A routed event member SHALL occupy its type's instance name space, with properties and static
members, and its attachable name space, with attached properties. `build()` SHALL fail with an error
that names the type and the member when another member of the same space has that name.

#### Scenario: Event and property with one name
- **WHEN** `ButtonBase` registers the property `Click` and the routed event member `Click`
- **THEN** `build()` fails and the error names `ButtonBase` and `Click`

#### Scenario: Event and attached property with one name
- **WHEN** `ButtonBase` registers the attached property `Click` and the routed event member `Click`
- **THEN** `build()` fails and the error names `ButtonBase` and `Click`

### Requirement: Node encoding of event members

The node stream SHALL encode an `Event` member as a `Member` node member and an `AttachedEvent`
member as an `Attached` one, never a `Directive`, and the text writer SHALL write them like other
members. A text round trip SHALL give equal node streams, except that an `AttachedEvent` member MAY
come back as its paired `Event` member, which shares its adder. A spelling that would reread as an
unpaired member, another adder or a member already set SHALL be a write error.

#### Scenario: Event member nodes
- **WHEN** `<StackPanel Button.Click="OnAny"><Button Click="OnOk"/></StackPanel>` is read
- **THEN** the `Click` attribute of the button gives a start member that names a `Member` with name `Click`, and `Button.Click` gives a start member that names an `Attached` member with name `Click`

#### Scenario: Text round trip of event members
- **WHEN** that document is read, written with the text writer, and read again
- **THEN** the two node streams are equal and both event members keep their node kinds

#### Scenario: Attached event spelled through a derived owner
- **WHEN** `<Button SpecialButton.Click="OnOk"/>` is read, written with the text writer and read again, and each node stream is loaded with `OnOk` in the handler table and `Click` is raised on the loaded button
- **THEN** the first read gives the `AttachedEvent` member `Click` declared on `ButtonBase`, the writer spells it `ButtonBase.Click`, the second read gives the `Event` member `Click` of `ButtonBase`, and for each stream the adder is called once with the `Button` type and `OnOk` runs once with sender equal to the button

#### Scenario: Derived-owner spelling that would duplicate a member
- **WHEN** `<Button Click="OnFirst" SpecialButton.Click="OnSecond"/>` is read, the node stream is loaded with both handlers in the table and `Click` is raised on the loaded button, and the same node stream is written with the text writer
- **THEN** the read gives the `Event` member `Click` and the `AttachedEvent` member `Click` declared on `ButtonBase`, loading succeeds and raising runs `OnFirst` and then `OnSecond`, and writing fails with an error that names `ButtonBase.Click` and `Button` instead of writing a second `Click` member that would read back as a duplicate

#### Scenario: Two independent adders
- **WHEN** a schema in which `ButtonBase` registers no routed event member `Click` but two separate members, `add_event_member("Click", adder=a)` and `add_event_member("Click", adder=b, attached=true)`, reads `<Button SpecialButton.Click="OnOk"/>` and the node stream is written with the text writer
- **THEN** the read gives the `AttachedEvent` member `Click` with the adder `b`, and writing fails with an error that names `ButtonBase.Click` and `Button`, because the spelling would reread as the unpaired `Event` member with the adder `a`

#### Scenario: Loading event nodes
- **WHEN** the node stream of that document is passed to `load` with `OnAny` and `OnOk` in the handler table, and `Click` is raised on the button
- **THEN** `OnOk` runs and then `OnAny` runs

#### Scenario: Attached property and event collision through load
- **WHEN** `Button` declares the attached property `Tap`, `ButtonBase` registers the routed event member `Tap`, and `<StackPanel Button.Tap="1"/>` is read and loaded
- **THEN** the start member names the attached property `Tap` of `Button` and its setter receives the value, and no handler is looked up

### Requirement: Event property elements

A property element that resolves to an event member SHALL accept one handler name and SHALL yield the
same member and value nodes as the attribute form.

#### Scenario: Event as a property element
- **WHEN** `<Button><Button.Click>OnOk</Button.Click></Button>` and `<Button Click="OnOk"/>` are read
- **THEN** both give the same start member `Click` of kind `Event` and the same value `OnOk`

#### Scenario: Loading an event property element
- **WHEN** `<Button><Button.Click>OnOk</Button.Click></Button>` is loaded with `OnOk` in the handler table and `Click` is raised on the button
- **THEN** `OnOk` runs once with sender equal to the button

#### Scenario: Padded handler names
- **WHEN** `<Button><Button.Click>  OnOk  </Button.Click></Button>` and `<Button Click="  OnOk  "/>` are each read and loaded with `OnOk` in the handler table
- **THEN** the property element gives the value `OnOk`, trimmed by the foundation's white-space normalization of element text, and loading succeeds; the attribute gives the untrimmed value `  OnOk  `, and loading fails with an error that names `Click` and the source range and states that an event value must be a handler name

### Requirement: Handler table

A handler table SHALL key handlers by handler name and the identity of the argument key they accept,
and registration and dispatch SHALL share one typed codec tied to that key. One name MAY be
registered under several keys. Adding a name that does not match MS-XAML-2017 §7.4.14, or a name and
key that are already in the table, SHALL fail with an error that names the handler and the key.

#### Scenario: Duplicate name and key
- **WHEN** `OnOk` is added to a handler table twice for the `Unit` key
- **THEN** the second addition fails with an error that names `OnOk`

#### Scenario: Invalid handler name
- **WHEN** `On Ok` is added to a handler table for the `Unit` key
- **THEN** the addition fails with an error that names `On Ok` and states it is not a valid handler name

#### Scenario: One name under two keys
- **WHEN** `OnInput` is added for the `Unit` key and for a `KeyInfo` key, `ButtonBase` has `Click` with the `Unit` key and `KeyPress` with the `KeyInfo` key, and `<Button Click="OnInput" KeyPress="OnInput"/>` is loaded
- **THEN** loading succeeds, raising `Click` runs the `Unit` handler and raising `KeyPress` runs the `KeyInfo` handler

#### Scenario: Two events sharing a key
- **WHEN** `OnAny` is added once for the `Unit` key and `<Button Click="OnAny" Pressed="OnAny"/>` is loaded
- **THEN** loading succeeds, and raising `Click` and raising `Pressed` each run `OnAny` once

### Requirement: Handlers for events with any data

A handler table SHALL accept, for a name, one handler that takes the `RoutingArgs` view, and loading
SHALL use it for each event for whose argument key the name has no handler of its own. Adding a second
one for a name SHALL fail with an error that names the handler.

#### Scenario: One handler for two kinds of data
- **WHEN** `OnInput` is added with `add_routing`, `ButtonBase` has `Click` with the `Unit` key and `KeyPress` with the `KeyInfo` key, and `<Button Click="OnInput" KeyPress="OnInput"/>` is loaded
- **THEN** loading succeeds, and raising `Click` and raising `KeyPress` each run `OnInput` once with that event

#### Scenario: Handler of the key first
- **WHEN** `OnInput` is added with `add_routing` and for the `KeyInfo` key, and the same document is loaded
- **THEN** raising `KeyPress` runs only the `KeyInfo` handler, and raising `Click` runs the other one

### Requirement: Handler table handle

A handler table SHALL reach the adders only through the foundation's erased
`LoadSettings.event_handlers` handle, with no new `LoadSettings` field. `HandlerTable::to_handle`
SHALL wrap a table with a private identity `ObjectKey[HandlerTable]`, and `from_handle` SHALL return
it for that handle and none for another key. Loading an event member with a handle that holds no
table SHALL fail with an error that names the member, the handler name and the source range.

#### Scenario: Table passed through load settings
- **WHEN** `<Button Click="OnOk"/>` is loaded with `event_handlers` set to `to_handle` of a table that holds `OnOk`, and `Click` is raised on the button
- **THEN** `OnOk` runs once

#### Scenario: Handle round trip
- **WHEN** a handler table is wrapped with `to_handle` and the handle is passed to `from_handle`
- **THEN** `from_handle` returns that table

#### Scenario: Handle of another key
- **WHEN** `<Button Click="OnOk"/>` is loaded with `event_handlers` set to a handle that another `ObjectKey` wrapped
- **THEN** loading fails with an error that names `Click`, `OnOk` and the source range, and states that `event_handlers` does not hold a handler table

### Requirement: Wire an event attribute

At an `Event` member's end member, the object writer SHALL call the member's `EventAdder` once, not
a setter, with the target's XAML type, the target, the member's unchanged top-level value nodes, its
source range and `LoadSettings.event_handlers`. The adder SHALL unwrap the handler table from that
handle and add the matching handler with `handled_events_too` false. The missing-setter error SHALL
NOT apply to event members.

#### Scenario: Button click handler
- **WHEN** `<Button Click="OnOk"/>` is loaded with a handler table that maps `OnOk` to a handler for the `Unit` key, and `Click` is raised on the loaded button
- **THEN** `OnOk` runs once with sender and `source` equal to the button

#### Scenario: Event member without a setter
- **WHEN** `<Button Click="OnOk"/>` is passed to `parse`, and independently its text-reader node stream is passed to `load`, each with `OnOk` in the handler table
- **THEN** each succeeds without a missing-setter error, and the adder is called once per path with the `Button` type, the exact value nodes (the one value node `"OnOk"`), the attribute's span and the unchanged handle

#### Scenario: Inherited event on a separately keyed receiver
- **WHEN** `ButtonBase` and `SpecialButton` each have their own object key, `SpecialButton` registers a base view to `ButtonBase`'s key and a dependency-object link of its own, and `<SpecialButton Click="OnOk"/>` is loaded with `OnOk` in the handler table and `Click` is raised on it
- **THEN** the adder that `ButtonBase` registered receives the `SpecialButton` XAML type and the `SpecialButton` handle as a pair, reaches the element through that type's `dependency_object`, and `OnOk` runs once with sender equal to that element

#### Scenario: Handlers in node-stream order
- **WHEN** `<Button Click="OnFirst" Pressed="OnSecond"/>` is loaded with both handlers in the table and each adder records its call
- **THEN** the `Click` adder runs before the `Pressed` adder, raising `Click` runs only `OnFirst`, and raising `Pressed` runs only `OnSecond`

#### Scenario: Wired handler skips handled events
- **WHEN** `<Button Click="OnOk"/>` is loaded and a class handler for `Button` marks `Click` handled
- **THEN** raising `Click` on the button does not run `OnOk`

### Requirement: Wire an attached event attribute

The object writer SHALL dispatch an `AttachedEvent` member to its `EventAdder`, which SHALL attach the
handler to the element that bears the member, with `handled_events_too` false. Delivery SHALL follow
the event's routing strategy and handled state.

#### Scenario: Panel catches a bubbled click
- **WHEN** `<StackPanel Button.Click="OnAny"><Button/></StackPanel>` is loaded with `OnAny` in the handler table and `Click` is raised on the inner button
- **THEN** `OnAny` runs once with sender equal to the stack panel and `source` equal to the button

#### Scenario: Handled before the bearing element
- **WHEN** that document is loaded and the button's own `Click` handler sets `handled` to true before the event bubbles
- **THEN** `OnAny` does not run

### Requirement: Events do not require x:Class

Loading a document with event members SHALL NOT require a root `x:Class`; the handler table SHALL
bind the names. When `x:Class` is present, the foundation's `x:Class` rules SHALL still apply. This
is a deliberate difference from MS-XAML-2017 §6.2.1.2.

#### Scenario: Events without x:Class
- **WHEN** `<StackPanel><Button Click="OnOk"/></StackPanel>` with no `x:Class` is loaded with `OnOk` in the handler table
- **THEN** loading succeeds and raising `Click` on the button runs `OnOk`

#### Scenario: Mismatched x:Class with events
- **WHEN** `<Button x:Class="MyApp.OtherButton" Click="OnOk"/>` is loaded with a root `Button` instance whose type is registered with the full name `MyApp.MainButton`, and `OnOk` is in the handler table
- **THEN** loading fails with the foundation's `x:Class` mismatch error, which names `MyApp.OtherButton` and `MyApp.MainButton`, at the source range of `x:Class`

### Requirement: Unknown handler name

Loading SHALL fail with an error that names the event member, the handler name and the source range
of the member when no entry of the handler table has that name, under any key. Names SHALL be
compared case-sensitively.

#### Scenario: Missing handler
- **WHEN** `<Button Click="OnCancel"/>` is loaded with a handler table that has no `OnCancel`
- **THEN** loading fails with an error that names `Click`, `OnCancel` and the source range of the attribute

#### Scenario: Name that differs in case
- **WHEN** `<Button Click="onok"/>` is loaded with `OnOk` in the handler table
- **THEN** loading fails with the unknown handler error that names `Click` and `onok`

### Requirement: Wrong handler type

Loading SHALL fail with an error that names the event member, the handler name and the source range
when the handler table has entries for the name only under keys other than the argument key of the
member's routed event.

#### Scenario: Handler for other arguments
- **WHEN** `<Button Click="OnKey"/>` is loaded and `OnKey` was added to the table only for key-event data
- **THEN** loading fails with an error that names `Click`, `OnKey` and the source range, and states the handler type does not match the event

### Requirement: Event attribute without a handler table

If `LoadSettings.event_handlers` is none, loading a document that sets an event member SHALL fail
with an error that names the member, the handler name and the source range and states that event
wiring requires a handler table.

#### Scenario: No handler table
- **WHEN** `<Button Click="OnOk"/>` is loaded with `event_handlers` left at its default of none
- **THEN** loading fails with an error that names `Click`, `OnOk` and the source range, and states that event wiring requires a handler table

#### Scenario: Document without events
- **WHEN** `<Button/>` is loaded without a handler table
- **THEN** loading succeeds

### Requirement: Event values are handler names

An event member SHALL hold exactly one string value that matches MS-XAML-2017 §7.4.14, untrimmed.
The object writer SHALL always call the adder; the adder SHALL reject a missing, invalid or extra
value, a get object, a non-string value, and a nested object or markup extension, which arrives as
its start node, is never constructed or evaluated and is diagnosed at that node's span, before it
looks up the handler table or attaches a handler. Each error SHALL name the member and the range.

#### Scenario: Markup extension as event value
- **WHEN** `<Button Click="{x:Null}"/>` is loaded with a handler table
- **THEN** the adder runs once and no handler is added, and loading fails with an error that names `Click` and the source range of the `x:Null` start node, and states that an event value must be a handler name

#### Scenario: Extension that returns a handler name
- **WHEN** `<Button Click="{local:Name OnOk}"/>` is loaded with `OnOk` in the handler table, where `Name` is a registered markup extension that returns its argument as a string and records each call of its constructor and provide-value callback
- **THEN** loading fails with an error that names `Click` and the source range, and the extension's constructor and provide-value callback never run

#### Scenario: Object as event value
- **WHEN** a node stream sets the `Click` member of a button to a start object of `Button` and is passed to `load`
- **THEN** loading fails with an error that names `Click`, and no `Button` constructor runs for the value

#### Scenario: Invalid handler name in markup
- **WHEN** `<Button Click="On Ok"/>` is loaded with a handler table
- **THEN** the adder runs once and no handler is added, and loading fails with an error that names `Click`, `On Ok` and the source range

#### Scenario: Malformed event members in a node stream
- **WHEN** node streams set the `Click` member of a button with no value, with two values `OnOk` and `OnOk`, with a get object, and with the integer value 1, and each is passed to `load` with `OnOk` in the handler table
- **THEN** for each, the adder runs once and no handler is added, and loading fails with an error that names `Click`

#### Scenario: Malformed value without a handler table
- **WHEN** `<Button Click="On Ok"/>` is loaded with `event_handlers` left at none
- **THEN** loading fails with the event value error that names `Click` and `On Ok`, not the missing handler table error, because the adder checks the value first

### Requirement: Event targets are elements of the event's registry

Setting an event member on an object whose XAML type gives no element dependency object SHALL fail
with an error that names the member, the object's type and the source range. When the element's
registry differs from the event's, loading SHALL fail before the handler is added, with an error that
names the member, the handler, the target type and both registry ids.

#### Scenario: Attached event on a non-element
- **WHEN** `<Brush Button.Click="OnAny"/>` is loaded and `Brush` maps to a dependency object type without the element flag
- **THEN** loading fails with an error that names the member `ButtonBase.Click`, the type `Brush` and the span of the written `Button.Click`

#### Scenario: Target of another registry
- **WHEN** the XAML type `IsoButton` maps to element dependency objects of an isolated registry R and registers the event member `Click` for the default registry's `ButtonBase.Click`, and `<IsoButton Click="OnOk"/>` is loaded with `OnOk` in the handler table
- **THEN** loading fails with an error that names `Click`, `OnOk`, `IsoButton`, R's id and the default registry's id, and no handler is added

### Requirement: Event members are not saved

The object reader SHALL skip `Event` and `AttachedEvent` members, including entries that attached
stores report, so saving SHALL NOT write the handlers added to an object, as System.Xaml
`XamlObjectReader` skips members whose `IsEvent` is true and WPF `XamlWriter.Save` writes no handlers.

#### Scenario: Saved button without its handler
- **WHEN** `<Button Click="OnOk" Content="OK"/>` is loaded with a handler table and the button is saved
- **THEN** the saved element is `<Button xmlns="urn:ui" Content="OK"/>` with no `Click` attribute

#### Scenario: Attached store with an attached event
- **WHEN** `Grid` declares the attached property `Row`, a button's attached store reports `Grid.Row` with value 1 and the attached event member `ButtonBase.Click`, and the button is saved
- **THEN** the saved element writes `Grid.Row` with value 1 and no `Click` member
