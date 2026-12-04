# routed-events Specification

## Purpose
Defines routed events on the elements of `moonrockz/dependency-object`: registration and lookup,
routes by strategy, event arguments and handled state, class handlers, and instance and attached
event handlers, following WPF `EventManager`, `RoutedEvent` and `UIElement` routing.

Scenarios use registered element owner types `UIElement`, `ButtonBase` (base `UIElement`),
`Button` (base `ButtonBase`) and `Panel` (base `UIElement`); the bubble event `Click` owned by
`ButtonBase`; and the logical tree `window` (a `Panel`) > `panel` (a `Panel`) > `button` (a `Button`).

## Requirements

### Requirement: Register a routed event

Registering a routed event with a name, exactly one routing strategy (tunnel, bubble or direct),
an owner type and the key of its argument data SHALL return a new event identity with that name,
strategy and owner type. It SHALL use the default registry unless a registry is given, and the
event's identity SHALL include that registry's identity. Its text form SHALL be `Owner.Name`.

#### Scenario: Register Click
- **WHEN** `Click` is registered with strategy bubble on `ButtonBase`
- **THEN** the event's name is `Click`, its strategy is bubble, its owner type is `ButtonBase` and its text form is `ButtonBase.Click`

#### Scenario: Isolated registry
- **WHEN** `Click` is registered on `ButtonBase` in a registry created by the caller, and the default registry has a `ButtonBase` of its own
- **THEN** looking up `Click` on the `ButtonBase` of the default registry returns no event, and looking it up on the first `ButtonBase` without its registry fails with an error that names `ButtonBase`

### Requirement: Registration failures

Registering a routed event SHALL fail when the owner type already has a routed event of that name,
directly or through `add_owner`, with an error that names `Owner.Name`, and when the owner type is
not registered in the registry. A failed registration SHALL leave the registry unchanged.

#### Scenario: Duplicate event name
- **WHEN** `Click` is registered twice on `ButtonBase`
- **THEN** the second registration fails with an error that names `ButtonBase.Click`

#### Scenario: Same name on another owner
- **WHEN** `Click` is registered on `ButtonBase` and on `Panel`
- **THEN** both registrations succeed and the two events are not equal

#### Scenario: Unregistered owner type
- **WHEN** `Click` is registered on an owner type that the registry does not contain
- **THEN** the registration fails with an error that names the owner type

### Requirement: Look up events by owner and name

Looking up a routed event by owner type and name SHALL search the owner type and then each base
type, nearest first, and SHALL return the erased handle of the first event registered or added
under that name on the nearest owner that has one, or no event. It SHALL NOT search derived types.

#### Scenario: Name found through a base type
- **WHEN** `Click` is looked up on `Button`
- **THEN** the result is the erased handle of the `Click` event owned by `ButtonBase`

#### Scenario: Derived types are not searched
- **WHEN** `Pressed` is registered on `Button` and `Pressed` is looked up on `ButtonBase`
- **THEN** the lookup returns no event

### Requirement: Typed recovery of a looked-up event

The erased handle of a routed event SHALL publicly give its name, owner type, strategy, registry id
and argument key id. A `ValueKey[A]` whose id equals the event's argument key SHALL recover the
`RoutedEvent[A]` with the same identity. Any other key SHALL fail with an error that names the event
and both keys.

#### Scenario: Identity accessors
- **WHEN** `Click` is registered on `ButtonBase` in a registry R with the `Unit` key and looked up on `Button`
- **THEN** the handle's registry id equals R's id and its argument key id equals the `Unit` key's id

#### Scenario: Matching key
- **WHEN** `Click` is looked up on `Button` and recovered with the `Unit` key
- **THEN** the recovered event equals the `Click` event of `ButtonBase`

#### Scenario: Derived event with other data
- **WHEN** `Button` registers its own bubble event `Click` with a `ClickInfo` key, and `Click` is looked up on `Button` and on `ButtonBase`
- **THEN** the handle from `Button` recovers with the `ClickInfo` key and fails with the `Unit` key, and the handle from `ButtonBase` recovers with the `Unit` key and fails with the `ClickInfo` key

### Requirement: Add an owner

`add_owner` SHALL add a routed event's identity to another owner type and SHALL return that identity;
the event's owner type SHALL NOT change. Repeating it SHALL change nothing. It SHALL succeed when
the owner already has a different event of that name, and lookup by that name on the owner SHALL
return the earliest entry, as WPF `GlobalEventManager.AddOwner` checks identity only.

#### Scenario: Same identity on a new owner
- **WHEN** `Click` of `ButtonBase` is added as an owner to `Panel` and `Click` is looked up on `Panel`
- **THEN** the result equals the `Click` event of `ButtonBase` and its owner type is still `ButtonBase`

#### Scenario: Repeated add_owner
- **WHEN** `Click` of `ButtonBase` is added as an owner to `Panel` twice
- **THEN** both calls return the `Click` event of `ButtonBase`, and lookup of `Click` on `Panel` returns it

#### Scenario: Name already used on the new owner
- **WHEN** `Panel` registers its own `Click` and `Click` of `ButtonBase` is then added as an owner to `Panel`
- **THEN** `add_owner` succeeds and returns the `Click` event of `ButtonBase`, and lookup of `Click` on `Panel` returns the `Click` event that `Panel` registered

#### Scenario: Registering after add_owner
- **WHEN** `Click` of `ButtonBase` is added as an owner to `Panel` and `Panel` then registers its own `Click`
- **THEN** the registration fails with an error that names `Panel.Click`

### Requirement: Registry isolation

An event SHALL store its registry's id, not the registry. `add_owner` and class-handler registration
SHALL take an optional registry (the default registry otherwise) and SHALL fail before the registry
changes when its id differs from the owner type's or the event's, or when those differ. Adding an
instance handler SHALL fail before the handler list changes when the element and the event come from
different registries. Each error SHALL name the owner type or element and the event.

#### Scenario: Identically named events in two registries
- **WHEN** registries R1 and R2 each register `UIElement`, `ButtonBase`, `Button`, `Panel` and the bubble event `Click` on `ButtonBase`
- **THEN** the two `Click` events are not equal, and lookup of `Click` on `Button` in each registry returns that registry's event

#### Scenario: Cross-registry operations
- **WHEN** the `Click` event of R2 is used with `add_owner` on R1's `Panel`, `register_class_handler` on R1's `Button`, and `add_handler` on an element of R1
- **THEN** each call fails with an error that names the owner type or element and `ButtonBase.Click`, R1 is unchanged, and the element has no handler

#### Scenario: Registry argument that does not match
- **WHEN** `register_class_handler` is called for R1's `Button` and R1's `Click` with the registry argument R2
- **THEN** the call fails with an error that names `Button` and `ButtonBase.Click`, and neither registry has a new class handler

### Requirement: Registry checks before a raise

Raising SHALL enter the shared nesting guard, then check that the arguments have a routed event and
that the sender is an element of the event's registry, before it sets `source` or `original_source`. A
mismatch SHALL name the element and the event, SHALL leave the arguments unchanged and SHALL run no
handler. Class handlers SHALL be read from the sender's registry.

#### Scenario: Sender from another registry
- **WHEN** arguments for R2's `Click` created with source `w2`, an element of R2, are raised on an element of R1
- **THEN** raising fails with an error that names the R1 element and `ButtonBase.Click`, no handler runs, and `source` and `original_source` are still `w2`

### Requirement: Event arguments

Event arguments SHALL carry the argument data, the routed event, a `handled` flag that starts false
and that handlers can set to true or back to false, `source` and `original_source`. Setting `handled`
and raising SHALL fail without a routed event. A handler MAY set the routed event during a raise to
one with the same data key, as WPF allows for events not raised by the input system; the route and
handlers of that raise SHALL NOT change.

#### Scenario: Raise without a routed event
- **WHEN** arguments created without a routed event are raised on `button`
- **THEN** raising fails with an error that states the arguments have no routed event, and no handler runs

#### Scenario: Setting handled without a routed event
- **WHEN** arguments are created without a routed event and `handled` is set to true
- **THEN** the call fails with an error that states the arguments have no routed event, and `handled` is still false

#### Scenario: Handled can be reset
- **WHEN** the first `Click` handler on `button` sets `handled` to true and the second, added with `handled_events_too`, sets it to false
- **THEN** a handler on `panel` without `handled_events_too` runs

#### Scenario: Change the event while routing
- **WHEN** a `Click` handler on `button` sets the routed event of its arguments to another bubble event with the same data key
- **THEN** the call succeeds, the `Click` handlers on `panel` and `window` still run in that raise, and the arguments hold the new event afterwards

#### Scenario: Event with another data key
- **WHEN** a `Click` handler on `button` sets the routed event of its arguments to an event whose data has the same type and another key
- **THEN** the call fails with an error that names `ButtonBase.Click` and both keys, the arguments keep `Click`, and the raise goes on

### Requirement: Source and original source

Arguments MAY be created with a source, which sets both fields. A source is absent or an
`EventSource`: a dependency object, element or not, or any host value. Setting `source` SHALL
require a routed event. When both fields are empty, setting `source` SHALL set both; otherwise only
`source`, so clearing it leaves `original_source`. Raising SHALL set `source` to the sender after its
checks. Handlers SHALL see the current fields. A successful raise SHALL restore `source` to
`original_source`.

#### Scenario: Sources during a raise
- **WHEN** `Click` is raised on `button` with new arguments
- **THEN** every handler sees `source` and `original_source` equal to `button`

#### Scenario: Arguments created with a source
- **WHEN** arguments for `Click` are created with source `window` and raised on `button`
- **THEN** every handler sees `source` equal to `button` and `original_source` equal to `window`, and after the raise `source` is `window`

#### Scenario: Setting the source without a routed event
- **WHEN** `source` is set on arguments that have no routed event
- **THEN** the call fails with an error that states the arguments have no routed event, and `source` and `original_source` are unchanged

#### Scenario: Clearing the source
- **WHEN** arguments for `Click` are created with source `window`, `source` is set to none, and then `source` is set to `panel`
- **THEN** after clearing, `source` is absent and `original_source` is `window`, and after the last call `source` is `panel` and `original_source` is still `window`

#### Scenario: Non-element source
- **WHEN** `source` is set on new arguments for `Click` to a dependency object whose owner type has no element flag
- **THEN** the call succeeds and both `source` and `original_source` are that object

#### Scenario: Host value as source
- **WHEN** arguments for `Click` are created with a source that holds a host value wrapped by a `ValueKey[String]`, and are raised on `button`
- **THEN** every handler sees `source` equal to `button` and `original_source` holding that host value, and after the raise `source` holds the host value again and unwraps with that key

#### Scenario: Handler changes the source
- **WHEN** a `Click` handler on `panel` sets `source` to `panel`
- **THEN** the handler on `window` sees `source` equal to `panel` and `original_source` equal to `button`, and after the raise `source` is `button`

### Requirement: Nested raises with shared arguments

A handler MAY raise the arguments it received again. The nested raise SHALL build its own route and
handler snapshot and SHALL apply the same source, handled and failure rules to the shared arguments.
When it returns, the outer raise SHALL resume with the state it left.

#### Scenario: Nested raise of the same arguments
- **WHEN** during a `Click` raise on `button`, the handler on `panel` raises the same arguments on `window`, whose handler without `handled_events_too` records `source` and sets `handled` to true
- **THEN** the `window` handler runs once, during the nested raise, and sees `source` equal to `window`; after the nested raise the `panel` handler sees `source` equal to `button` and `handled` true, and the outer raise does not run the `window` handler again

#### Scenario: Failure in a nested raise
- **WHEN** during a `Click` raise on `button`, the handler on `panel` raises the same arguments on `window`, whose handler raises an error on its first call only, and the `panel` handler catches that error
- **THEN** the outer raise resumes with `source` equal to `window`, the `window` handler runs again in the outer raise and sees `source` equal to `window`, and after the outer raise `source` is `button`

### Requirement: Routes by strategy

A direct event's route SHALL be the sender only. A bubble event's route SHALL be the sender, then
each `route_parent` up to the root. A tunnel event's route SHALL be the bubble route reversed. The
route parent of an element SHALL be its logical parent, or none at the root.

#### Scenario: Bubble route
- **WHEN** `Click` is raised on `button` and `button`, `panel` and `window` each have a `Click` handler
- **THEN** the handlers run in the order `button`, `panel`, `window`

#### Scenario: Tunnel route
- **WHEN** a tunnel event is raised on `button` and `button`, `panel` and `window` each have a handler for it
- **THEN** the handlers run in the order `window`, `panel`, `button`

#### Scenario: Direct route
- **WHEN** a direct event is raised on `panel` and `button`, `panel` and `window` each have a handler for it
- **THEN** only the handler on `panel` runs

### Requirement: Route and handlers are fixed before handlers run

Raising SHALL build the route and copy the handler list of every route element before it runs any
handler. Handlers that are added or removed, and elements that are added, removed or moved, during
a raise SHALL NOT change which handlers that raise runs.

#### Scenario: Handler removed during a raise
- **WHEN** a `Click` handler on `button` removes the `Click` handler of `panel`, and `Click` is raised on `button` twice
- **THEN** the handler on `panel` runs during the first raise and not during the second

#### Scenario: Element moved during a raise
- **WHEN** a `Click` handler on `button` removes `panel` from `window`
- **THEN** the `Click` handler on `window` still runs during that raise

### Requirement: Route length limit

A route SHALL allow 4,097 elements, as WPF's `BuildRouteHelper` checks `cElements++ >
MAX_ELEMENTS_IN_ROUTE` from 0. The 4,098th SHALL trigger the tree-loop error "Potential cycle in
tree found while building the event route." before any handler runs. Raising SHALL set `source` to
the sender through the normal setter after its checks and before building the route, as
WPF does, and a tree-loop failure SHALL leave that value in place. Building the route SHALL NOT change
`source`.

#### Scenario: Deep chain at the limit
- **WHEN** a bubble event is raised on the deepest element of a chain of 4,097 elements
- **THEN** the handler on the root runs

#### Scenario: Deep chain over the limit
- **WHEN** a bubble event is raised with new arguments on the deepest element of a chain of 4,098 elements
- **THEN** raising fails with the tree-loop error, no handler runs, and the arguments' `source` and `original_source` both equal that deepest element

#### Scenario: Parent cycle
- **WHEN** `window` is added to `button` as a logical child, which fails and leaves a loop in the tree, and `Click` is raised on `button` with arguments created with source `window`
- **THEN** raising fails with a tree-loop error, no handler runs, `source` is `button` and `original_source` is still `window`, and after `window` is removed from `button` the arguments can be raised

#### Scenario: No source adjustment along the route
- **WHEN** `Click` is raised on `button` with arguments created with source `other`, an element of the same registry outside the tree of `window`
- **THEN** the handlers on `button`, `panel` and `window` all see `source` equal to `button`, as no route element retargets it

### Requirement: Handler order on one element

On each route element, class handlers SHALL run first: those registered for the element's own type
in registration order, then those of each base type, nearest first. Instance handlers SHALL run
next, in the order they were added. A tunnel route SHALL reverse the element order only.

#### Scenario: Class handlers before instance handlers
- **WHEN** class handlers C1 then C2 are registered for `Button`, C3 for `ButtonBase`, instance handlers I1 then I2 are added to `button`, and `Click` is raised on `button`
- **THEN** the handlers run in the order C1, C2, C3, I1, I2

#### Scenario: Tunnel keeps handler order
- **WHEN** instance handlers T1 then T2 are added to `window` for a tunnel event raised on `button`
- **THEN** T1 runs before T2, and both run before any handler on `panel`

### Requirement: Handled events

A handler, class or instance, SHALL run only when the arguments are not handled or the handler was
registered with `handled_events_too`. Raising SHALL visit every remaining route element after the
event is handled.

#### Scenario: Handled stops ordinary handlers
- **WHEN** a `Click` handler on `button` sets `handled` to true
- **THEN** a `Click` handler on `panel` without `handled_events_too` does not run, and one on `window` with `handled_events_too` runs

#### Scenario: Class handler marks handled
- **WHEN** a class handler for `Button` sets `handled` to true and `button` has an instance `Click` handler without `handled_events_too`
- **THEN** the instance handler does not run

### Requirement: Class handlers

Class handlers SHALL be registered for an element owner type and a routed event in the registry,
with optional `handled_events_too`. They SHALL apply to every element of that type and of derived
types, to raises that start after registration, and SHALL NOT be removable one by one. They SHALL
live as long as their registry: `release_class_handlers` SHALL release every class handler of an
isolated registry, including closures that capture it, and SHALL fail on the default registry.

#### Scenario: Inherited class handler
- **WHEN** a class handler for `Click` is registered on `UIElement` and `Click` is raised on `button`
- **THEN** the class handler runs for `button`, for `panel` and for `window`

#### Scenario: Teardown of an isolated registry
- **WHEN** a class handler that captures its isolated registry R is registered on `Button`, `release_class_handlers(R)` is called, and `Click` is raised on a `Button` of R
- **THEN** the class handler does not run, and instance handlers still run

#### Scenario: Teardown of the default registry
- **WHEN** `release_class_handlers` is called with the default registry
- **THEN** the call fails with an error that states the default registry cannot be released, and its class handlers still run

#### Scenario: Class handler on a non-element type
- **WHEN** a class handler is registered on an owner type that is not an element type
- **THEN** the registration fails with an error that names the owner type

### Requirement: Instance handlers and tokens

Adding a handler for a routed event to an element SHALL return a `HandlerToken`. Removing a handler by its
token SHALL remove only that handler and SHALL return true; removing with a token that is already
removed or belongs to another element SHALL return false and change nothing.

#### Scenario: Same handler added twice
- **WHEN** one handler function is added twice for `Click` to `button` and `Click` is raised on `button`
- **THEN** the function runs twice

#### Scenario: Remove by token
- **WHEN** a handler is added twice to `button`, the first token is removed, and `Click` is raised on `button`
- **THEN** the function runs once, and removing the first token again returns false

### Requirement: Release the handlers of an element

`release_handlers(element)` SHALL remove every instance handler of the element, so that nothing in this
package keeps them alive, also those that a XAML document attached, for which there is no token. A raise
that has already copied its handlers SHALL finish with them.

#### Scenario: Element captured by its own handler
- **WHEN** a handler that captures `button` is added to it, `release_handlers(button)` is called, and `Click` is raised on `button`
- **THEN** the handler does not run, its token removes nothing, and on native and linear wasm `button` is reclaimed when the program drops it

### Requirement: Handlers independent of the payload type

A handler that takes the `RoutingArgs` view SHALL be accepted for any routed event, as an instance
handler with `add_routing_handler` or a class handler with `register_class_routing_handler`, under the
same order, handled, token and registry rules as typed handlers. The view SHALL read the routed event,
`handled`, `source` and `original_source`, and writes to `handled` and `source` through it SHALL
change the active arguments.

#### Scenario: One callback for two payload types
- **WHEN** `KeyPress` is a bubble event of `UIElement` with a `KeyInfo` data key, one routing callback that sets `handled` to true is added to `panel` for `Click` and for `KeyPress`, `window` has ordinary handlers for both, and `Click` and then `KeyPress` are raised on `button`
- **THEN** the callback runs once per raise and sees the raised event, and neither handler on `window` runs

#### Scenario: Routing class handler
- **WHEN** a routing class handler is registered on `UIElement` for `KeyPress` and sets `source` to `panel` when it runs for `panel`, and `KeyPress` is raised on `button`
- **THEN** the class handler runs for `button`, `panel` and `window`, the instance handler on `window` sees `source` equal to `panel`, and after the raise `source` is `button`

### Requirement: Attached events

Any routed event SHALL be accepted on any element, whether or not the element's type owns the
event or derives from its owner, so that an ancestor handles events raised by its descendants.
The handler's sender SHALL be the element it was added to.

#### Scenario: Panel handles a button's click
- **WHEN** a `Click` handler is added to `panel`, whose type does not derive from `ButtonBase`, and `Click` is raised on `button`
- **THEN** the handler runs with sender `panel` and `source` `button`

### Requirement: Events require elements

Adding a handler to, or raising an event on, a dependency object whose type is not an element type
SHALL fail with an error that names the type, because only elements have route parents.

#### Scenario: Raise on a non-element
- **WHEN** `Click` is raised on a dependency object of a registered owner type without the element flag
- **THEN** raising fails with an error that names that owner type and no handler runs

### Requirement: Handler failure

When a handler raises an error, raising SHALL stop without running the remaining handlers and SHALL
propagate the error to the caller of raise. `source` SHALL NOT be reset to `original_source` and
`handled` SHALL keep its value, as in WPF's `RaiseEventImpl`. A later raise of the same arguments
SHALL set `source` again.

#### Scenario: Error in a handler
- **WHEN** the `Click` handler on `panel` sets `source` to `panel` and then raises an error during a raise on `button`
- **THEN** raise fails with that error, the handler on `window` does not run, the arguments' `source` is `panel` and `original_source` is `button`

#### Scenario: Arguments raised again after an error
- **WHEN** those arguments are raised on `button` again and no handler fails
- **THEN** every handler sees `source` equal to `button` until a handler changes it

### Requirement: Nested raise limit

A raise started from a handler SHALL run immediately. Each raise SHALL count against the nesting
depth that `add-dependency-object` shares with nested change notifications, and nesting deeper than
its constant `nesting_limit` SHALL fail with the nesting-limit error instead of overflowing the stack.

#### Scenario: Unbounded recursion
- **WHEN** a `Click` handler on `button` raises `Click` on `button` again every time it runs
- **THEN** the raise past `nesting_limit` fails with the nesting-limit error, which propagates to the first caller, on every target

#### Scenario: Mixed recursion through a property change
- **WHEN** each `Click` handler on `button` toggles `Width` of `button` between 0 and 1, and every effective change of `Width` raises `Click` on `button` synchronously
- **THEN** the shared guard fails at the configured depth with the nesting-limit error, which reaches the first caller

#### Scenario: Recovery after mixed recursion
- **WHEN** after that failure the fixture disables its recursive branch and raises `Click` on `button` through a finite sequence of nested raises and `Width` changes that reaches a depth of exactly `nesting_limit`
- **THEN** the sequence succeeds on wasm, wasm-gc, js and native

### Requirement: Preview and bubble pairs

A preview (tunnel) and bubble event pair SHALL be a documented convention with no extra mechanism:
the raiser raises the tunnel event and then the bubble event with the same arguments object, so the
second raise starts from the `handled` value that the first raise ended with.

#### Scenario: Handled preview
- **WHEN** the tunnel event `PreviewTap` and the bubble event `Tap` are registered with one data key, a `PreviewTap` handler on `window` sets `handled`, and the raiser then sets the arguments' event to `Tap` and raises them on `button`
- **THEN** no `Tap` handler without `handled_events_too` runs, and a `Tap` handler on `button` added with `handled_events_too` sees `handled` true

#### Scenario: Unhandled preview
- **WHEN** no `PreviewTap` handler sets `handled` and the raiser then raises the same arguments as `Tap` on `button`
- **THEN** the `Tap` handlers on `button`, `panel` and `window` run
