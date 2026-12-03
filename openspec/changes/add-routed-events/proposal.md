# Proposal

## Why

WPF and Avalonia UI code, and the XAML written for them, rely on routed events: a `Click` raised
by a button travels the element tree, so a panel can handle the clicks of all its buttons, and
`<Button Click="OnOk"/>` wires a handler from markup. `add-dependency-object` provides elements and
the logical tree but no events, and `add-xaml-foundation` can construct objects but cannot wire
event members. This change adds both, following WPF (Owner, 2026-12-01).

## What Changes

- Add the package `moonrockz/dependency-object/events` with routed events in the style of WPF
  `EventManager`, `RoutedEvent`, `RoutedEventArgs` and `UIElement.AddHandler`/`RaiseEvent`:
  - Registration in the shared `PropertyRegistry` (the default registry unless one is given), with
    exactly one routing strategy: tunnel, bubble or direct. A `RoutedEvent[A]` is typed by its
    argument data and has an identity made of its registry id, an id, a name and an owner type. Lookup
    by owner and name through base types returns an erased `RoutedEventInfo` (`Eq`, also given by
    `RoutedEvent::info()`); the matching `ValueKey[A]` recovers the `RoutedEvent[A]` with the same
    identity, and another key fails. `add_owner` makes the same event resolvable on another owner
    type; repeating it changes nothing, and it does not fail when the owner already has another
    event of that name (WPF `GlobalEventManager.AddOwner`).
  - Registry isolation: events store their registry id, not the registry. `add_owner` and
    `register_class_handler` take an optional registry and check its id against the owner type and
    the event; raising reads class handlers from `sender.registry()`. Operations across registries
    fail before they mutate, change the arguments or dispatch.
  - `RoutedEventArgs[A]` with the routed event, `handled` (false at first), `source` and
    `original_source`; setting `handled` or `source` requires a routed event, `source` may be absent,
    a dependency object (element or not) or any host value, as WPF and Avalonia type it as `object`
    (Owner, 2026-12-01), and clearing it leaves `original_source`. A `RoutingArgs` view of the routing
    state lets one handler serve events of any payload type, as WPF's `RoutedEventHandler` does.
  - Raising: inside the shared nesting guard, the sender is checked against
    the event's registry, which all elements of its tree have, before `source` is set, so a registry mismatch leaves the arguments
    unchanged; then every element's handler list is copied before any handler runs. Per element, class handlers of the most derived type run
    first, then base types', then instance handlers in the order added. A handler runs when the event
    is not handled or it was added with `handled_events_too`. As with WPF's
    `MAX_ELEMENTS_IN_ROUTE` (4,096) check, 4,097 elements are allowed and the 4,098th triggers a
    tree-loop error, after which `source` holds the sender, as in WPF. A handler error stops the raise without
    resetting `source`, as WPF does. Nested raises of shared arguments see and leave the shared state,
    and share `nesting_limit` with nested change notifications.
  - Class handlers registered per owner type, static and inherited, released only when an isolated
    registry is torn down (`release_class_handlers`); instance handlers on any element for any event
    (attached events), kept in an object extension slot and removed through the `HandlerToken` that
    adding returns, or all at once with `release_handlers`.
  - The preview and bubble event pair is a documented convention, not a mechanism.
- Extend `moonrockz/xaml/schema` with `add_routed_event_member` on a type definition, the member
  field `routed_event`, and a `HandlerTable` keyed by handler name and argument key identity,
  using the member kinds `Event` and `AttachedEvent` and the erased adder hook that
  `add-xaml-foundation` adds: `add_routed_event_member` registers both member kinds as a pair through
  one `add_paired_event_member` call with an `EventAdder` built from the routed event, and `HandlerTable` wraps
  itself in an `ObjectKey` handle (`to_handle`, `from_handle`) for `LoadSettings.event_handlers`. Event members registered on a type or a base type resolve unqualified;
  `Owner.Event` resolves as System.Xaml's dotted-member rule does (instance member first when the
  element's type is assignable to `Owner`, otherwise the attachable member, attached properties
  first). An event of an owner that is not an ancestor resolves only qualified.
- Wire event members through the foundation's erased `LoadSettings.event_handlers` handle, which the
  object writer and `parse` and `load` in the root package `moonrockz/xaml` take; this change adds
  no `LoadSettings` field. The foundation's object writer dispatches each event member to its
  `EventAdder`, not to a setter, passing the handle unchanged; the adders of this change unwrap the
  handler table from it and attach the handler to the element that bears the member, with
  `handled_events_too` false. Unknown and duplicate event members reach the node stream and loading
  reports them, as the foundation decides for all members. Event members do not require a
  root `x:Class` (Owner, 2026-12-01). An event value is exactly one handler name (MS-XAML-2017
  §7.4.14), written as an attribute or as a property element. Unknown handler names, handlers of the
  wrong type, invalid or non-literal event values, targets of another registry, and event members
  without a handler table (or with an `event_handlers` handle that holds none) are errors that name
  the member, the handler name and the source range.
- The object reader skips event members; the text writer writes event members it is given like other
  members. A text round trip keeps event members, except that an attached event written through a
  derived owner may come back as the instance event member paired with it, which shares its adder.
  When the spelling would bind an unpaired member or another adder, or duplicate an instance event
  member the object also sets, writing reports an error, an exception that `add-xaml-foundation`
  records in its text writer's round-trip contract.
- Registering a routed event member pairs a same-name instance and attachable member, a recorded
  policy (Owner, 2026-12-01) so both lookups find the event without reflection; the attachable
  member is both event and attachable, as in System.Xaml.

### Out of scope

- Input: keyboard, mouse, pointer, touch and focus events and their routing rules.
- Element lifetime events (`Loaded`, `Unloaded`, `Initialized`, attached to tree).
- The visual tree. Routes use `route_parent`, which returns the logical parent, or none at the
  root. Routes that combine visual and logical ancestry are out of scope.
- Ordinary (non-routed) events in XAML: this change supports handler names for registered routed
  events only.
- Enumerating registered routed events (WPF `EventManager.GetRoutedEvents` and
  `GetRoutedEventsForOwner`).
- Source adjustment when a route crosses tree boundaries (WPF `AdjustEventSource`, logical content
  in templates); `source` and `original_source` stay separate fields so it can be added.
- Weak events, `EventSetter`, `EventTrigger` and styles, commands, gesture recognizers, and
  Avalonia's `Raised` and `RouteFinished` observables.
- `RoutedEventConverter` and `RoutedEventValueSerializer` (routed events as XAML values).
- Event values other than handler names in XAML: markup extensions or objects that produce handlers.
- Code generation of handler tables from `x:Class` code-behind.

## Capabilities

### New Capabilities

- `routed-events`: routed event registration and lookup, routing strategies and routes, event
  arguments and the routing view, handled state, class handlers and their teardown, instance and
  attached event handlers and their removal.
- `xaml-event-wiring`: event members in the XAML schema context, the handler table, and wiring
  XAML event members to handlers during loading, with its diagnostics.

### Modified Capabilities

None. The `xaml-schema-context` and `xaml-object-construction` capabilities of the in-flight
`add-xaml-foundation` change are extended through `xaml-event-wiring` instead of modified.

## Impact

- Published module `moonrockz/dependency-object` (`pkgs/dependency-object`) gains the package
  `moonrockz/dependency-object/events`. It imports the module's root package (registry, owner
  types, element tree, `ValueKey[T]`) and nothing from `moonrockz/xaml`.
- Published module `moonrockz/xaml` (`pkgs/xaml`):
  - `moonrockz/xaml/schema` imports `"moonrockz/dependency-object/events" @events` (Owner,
    2026-12-01: only `schema` imports `moonrockz/dependency-object`) and gains
    `add_routed_event_member`, `XamlMember::routed_event` and `HandlerTable` with `to_handle` and
    `from_handle`.
  - `moonrockz/xaml/writer`: no API change; `LoadSettings` keeps the foundation's `event_handlers`
    handle. The object writer always calls an event member's adder once, at its end member, with the
    unchanged value nodes; the adders of this change validate the value before they look up the
    handler table or attach a handler. The writer does not import `@events`.
  - The root package `moonrockz/xaml`: no API change; `parse` and `load` already pass
    `LoadSettings` through.
  - `moonrockz/xaml/reader` has no API change; it resolves event members through the schema
    context as it resolves other members, as attributes and as property elements.
  - `moonrockz/xaml/nodes` does not change.
- Depends on `add-dependency-object` (registry with a global default, `RegistryId` and extension
  tables, owner types with `base_type` and the element flag, `DependencyObject::registry()`, logical
  tree with `route_parent`, `ValueKey[T]` and the `Unit` key, object extension slots, `HandlerToken`,
  `nesting_limit`, its registry isolation rule and its reclamation check on reference-counted
  backends). The XAML part also depends on `add-xaml-foundation` (the `Event` and `AttachedEvent`
  member kinds, `EventAdder`, `add_event_member`, `add_paired_event_member`, `XamlMember::paired_event()` and
  `XamlMember::event_adder()`, `ObjectKey`, member
  name spaces and resolution, object writer, object reader, `parse`, `load` and `LoadSettings` with
  `event_handlers`, and source ranges of failing nodes) and on
  `add-xaml-dependency-integration` (`XamlType::dependency_object` and the `@dependency` import of
  `moonrockz/xaml/schema`). Independent of `add-property-paths`.
- No new third-party dependency.
