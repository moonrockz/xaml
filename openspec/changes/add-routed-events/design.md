# Design

## Context

See proposal.md for motivation. This change builds on two in-flight changes and does not redefine
what they own:

- `add-dependency-object`: the module `moonrockz/dependency-object` with `PropertyRegistry`, its
  global default registry (`PropertyRegistry::default()`), its `RegistryId` (`PropertyRegistry::id()`)
  and extension tables, `OwnerType` with `base_type`, `is_element` and public `Eq` and `Hash`,
  dependency objects with host values, object extension slots and `DependencyObject::registry()` (the
  registry, not only its id), the logical element tree (`logical_parent`, `add_logical_child`, ...)
  and `route_parent`, `ValueKey[T]` with the shared `Unit` key and public `Eq` and `Hash`, `AnyValue`
  with `key_id`, `HandlerToken`, and the constant `nesting_limit` with the shared `guard_nesting`
  counter (review item 2D5 gives the accessors).
- `add-xaml-foundation`: the schema context of `moonrockz/xaml/schema`, including the member kinds
  `Event` and `AttachedEvent`, `XamlMember::is_attached` (true for `Attached` and `AttachedEvent`),
  `XamlMember::is_event` (true for both event kinds) and the erased adder hook, which uses
  foundation types only and does not import `@events` (review item 2F4): `EventAdder =
  (XamlType, @nodes.XamlObject, ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)], @nodes.SourceSpan?, @nodes.XamlObject?) -> Unit raise`,
  `XamlTypeDefinition::add_event_member(name, adder~, attached? = false)` and
  `XamlMember::event_adder()`; `ObjectKey[T]` with `wrap` and `unwrap` in `moonrockz/xaml/nodes`;
  the separate instance and attachable member name spaces (2F8); the reader's contextual member
  resolution (2F21); the object writer, which dispatches event members to their `EventAdder` in
  node-stream order, and the object reader with its save rule (2F59); `LoadSettings` with its
  erased handle `event_handlers : @nodes.XamlObject?`, passed unchanged to every adder; the `parse`
  and `load` entry points of the root package (System.Xaml `XamlServices.Parse` and `Load`); and
  source ranges of failing nodes. It depends on no other change.
- `add-xaml-dependency-integration`: the `@dependency` import of `moonrockz/xaml/schema` and the link
  from a XAML type to its dependency owner type and to the dependency object behind a `XamlObject`
  (`XamlType::dependency_owner` and `XamlType::dependency_object`, its D3).

Owner direction (2026-12-01): follow WPF and System.Xaml unless Avalonia and MAUI agree against them,
and list every remaining difference as a forced MoonBit difference. MoonBit has no reflection, no
struct inheritance, no `Any` type and no closure equality, and some backends manage memory by
reference counting.

Framework sources read for this design (downloaded copies): WPF `RoutedEventArgs.cs`,
`UIElement.cs` (`RaiseEventImpl`), `RoutedEvent.cs` (`IsLegalHandler`), `EventManager.cs`,
`GlobalEventManager.cs`, `EventRoute.cs`, `WpfXamlType.cs` (`FindMember`,
`FindRoutedEventBackedProperty`); System.Xaml `XamlContext.cs` (`GetDottedProperty`),
`XamlObjectWriter.cs`, `XamlPullParser.cs`, `XamlMember.cs` and `MemberReflector.cs`; Avalonia
`RoutedEventArgs.cs` and the runtime loader's `EventTests.cs`; MS-XAML-2017 §5.3.1.2-3, §6.2.1.2 and
§7.4.14. Paths are relative to the review scratchpad; `dl-r3/` holds files fetched from
github.com/dotnet/wpf and github.com/AvaloniaUI/Avalonia on 2026-12-01.

### Comparison

| Behavior | WPF | Avalonia | MAUI | This change |
|---|---|---|---|---|
| Registration | `EventManager.RegisterRoutedEvent(name, RoutingStrategy, handlerType, ownerType)`, process-wide | `RoutedEvent.Register<TOwner, TArgs>(name, RoutingStrategies)`, process-wide | No routed events; CLR events on `Element` | `register_routed_event(name, strategy, owner, args_key, registry?)`, default registry unless given |
| Strategy | Exactly one of Tunnel, Bubble, Direct | Flags; one event may tunnel and bubble | n/a | Exactly one (WPF) |
| Duplicate name | `DuplicateEventName` per owner | — | n/a | Error per owner (WPF) |
| Lookup by name | `GetRoutedEventFromName` searches base types | `RoutedEventRegistry.GetRegistered(type)` | n/a | Owner, then base types (WPF) |
| Extra owner | `RoutedEvent.AddOwner(Type)`; `GlobalEventManager.AddOwner` adds by identity, no name check | No `AddOwner` | n/a | `add_owner`, same identity, idempotent, no name-clash error (WPF) |
| Typed lookup | Returns `RoutedEvent`; handler type checked when a delegate is added | Returns `RoutedEvent` | n/a | Erased `RoutedEventInfo` (`Eq`); `ValueKey[A]` recovers `RoutedEvent[A]` |
| Arguments | `RoutedEventArgs` subclasses; `Handled`, `Source`, `OriginalSource`, `RoutedEvent` | `RoutedEventArgs` subclasses; `Handled`, `Source`, `RoutedEvent`, `Route`; no `OriginalSource` | `EventArgs` | `RoutedEventArgs[A]` with typed data `A`, and the `RoutingArgs` view |
| Source type | `object` (`dl-wpf/RoutedEventArgs.cs:67-71, 176-204, 233-236`) | `object?` (`dl-av/RoutedEventArgs.cs:31-35, 58`) | n/a | `EventSource?`: a dependency object or any host value (Owner, 3R-OD1) |
| Handler for any event | `RoutedEventHandler` is legal for every event (`RoutedEvent.IsLegalHandler`) | Handler of a base args type | n/a | A `RoutingArgs` handler, for instance and class handlers |
| Route parent | Visual parent, else logical parent | Visual parent (`Interactive` parent) | n/a | `route_parent`: the logical parent, or none at the root; combined visual and logical routes out of scope |
| Route limit | `MAX_ELEMENTS_IN_ROUTE` is 4,096 and `BuildRouteHelper` checks `cElements++ > MAX_ELEMENTS_IN_ROUTE` from 0: 4,097 elements allowed, the 4,098th triggers `TreeLoop`; `Source` is already the sender (`dl-wpf/UIElement.cs:1685-1708, 2305-2310, 4778`) | — | n/a | 4,097 elements allowed, the 4,098th triggers the tree-loop error, and `source` is set to the sender (WPF, Owner) |
| Per-element order | Class handlers (most derived first), then instance | Class handlers, then instance | n/a | WPF order |
| Handled | Skip unless `handledEventsToo` | Same | n/a | Same |
| Class handlers | `RegisterClassHandler(type, event, handler, handledEventsToo)`, not removable | `AddClassHandler`, returns `IDisposable` | n/a | Not removable (WPF); an isolated registry releases them all at teardown |
| Attached events | `UIElement.AddHandler` with any event | `AddHandler` with any event | None | Any event on any element |
| Removal | `RemoveHandler` by delegate equality | `RemoveHandler` by delegate; `AddDisposableHandler` | `-=` | Token returned by `add_handler` |
| XAML lookup | `WpfXamlType.FindMember` resolves any routed event registered on the type or a base type, after dependency properties | — | — | Event members found through the type and its base types; `Owner.Name` follows System.Xaml `GetDottedProperty` |
| XAML wiring | System.Xaml `EventConverter` binds a root-object method; WPF `AddHandler`, `handledEventsToo` false | Compiler emits `AddHandler(event, h, Direct\|Bubble, false)` | `ApplyPropertiesVisitor.TryConnectEvent` on root methods | Handler table passed to load; adder, not setter |
| Events without `x:Class` | MS-XAML-2017 §6.2.1.2 forbids them; System.Xaml `EventConverter` does not enforce it and binds against the root object | The runtime loader wires `Click='OnClick'` on a supplied `rootInstance` with no `x:Class` (`AvaloniaRuntimeXamlLoader.Load(xaml, rootInstance: target)`, `dl-r3/EventTests.cs:10-24`) | `TryConnectEvent` binds on `rootElement.GetType()`, no `x:Class` check | Accepted; the handler table plays the root object's role (Owner) |
| Event member kinds | System.Xaml: a known attachable event member is `MemberType.Attachable` with an `isEvent: true` reflector, so `IsAttachable` and `IsEvent` both hold (`wpfsrc/XamlMember.cs:128-146, 331-339`; `dl-r3/MemberReflector.cs:44-52`). WPF `FindRoutedEventBackedProperty` builds one member per lookup from the routed event: the attachable lookup tries a static adder, then the CLR event, else synthesizes `WpfXamlMember(re, true)`; the instance lookup tries the CLR event, then a static adder, else `WpfXamlMember(re, false)` (`dl-wpf/WpfXamlType.cs:222-275`). MS-XAML-2017 allows at most one of `[is attachable]`, `[is event]`, `[is directive]` (§5.3.1.3) and one member per name (§5.3.1.2; `pdf/ms.txt:936-941`) | — | — | Dual flags as System.Xaml: `is_event` and `is_attached` both true for `AttachedEvent`. Each routed event member registers a same-name `Event` and `AttachedEvent` pair up front, a registration policy (Owner; see Deliberate differences) |
| Loading events without a binding source | System.Xaml `EventConverter` needs `IRootObjectProvider`; legacy `XamlParser` reported `ParserNoEvents` ("Must compile XAML file that specifies events.") | Runtime loader reflects on root | Reflects on root | Error unless a handler table is given |
| Event value | Handler name, as attribute or property element, or a markup extension that returns a delegate | Handler name | Handler name | Exactly one handler name (MS-XAML-2017 §7.4.14), as attribute or property element |

## Goals / Non-Goals

**Goals:**

- WPF routing semantics on the logical tree, usable without XAML.
- Deterministic, documented handler order, tested by property tests on all four targets.
- XAML event attributes and event property elements wired without reflection, with diagnostics that
  name the member, the handler and the source range.

**Non-Goals:**

- See "Out of scope" in proposal.md. In addition: no performance work such as WPF's per-type route
  caches or pooled `EventRoute` objects.

## Decisions

### D1. Package placement (Owner)

Owner, 2026-12-01: routed and attached events are the package `moonrockz/dependency-object/events`,
and XAML event wiring is in `moonrockz/xaml`. `moonrockz/dependency-object` imports nothing from
`moonrockz/xaml`; within `moonrockz/xaml` only `schema` imports it, here as
`"moonrockz/dependency-object/events" @events`. The object writer in `moonrockz/xaml/writer` reaches
events only through schema members and their `EventAdder`s, and passes `LoadSettings.event_handlers`
to them unchanged, so it neither imports `@events` nor names `HandlerTable`.

### D2. Registration, identity and lookup (Owner)

Owner, 2026-12-01: routed events are registered in the shared `PropertyRegistry`, which also holds
owner types, dependency properties and class handlers; the default registry is used unless one is
passed, as `EventManager.RegisterRoutedEvent` is process-wide.

- Identity is the registration: the registry's `RegistryId`, an id, a name and an owner type.
  Equality is by registry id and event id. The text form is `Owner.Name`, as WPF
  `RoutedEvent.ToString`.
- A duplicate name on one owner fails (WPF `DuplicateEventName`, checked in
  `EventManager.RegisterRoutedEvent` against the owner's list, which includes names added by
  `add_owner`). Routed event names and dependency property names are separate name spaces, as WPF
  keeps separate tables.
- `lookup_routed_event`, the lookup by owner and name, searches base types, nearest first (WPF internal
  `EventManager.GetRoutedEventFromName(name, ownerType, includeSupers: true)`), which is how
  `Button.Click` reaches `ButtonBase.ClickEvent`. On one owner it returns the earliest entry of that
  name.
- Lookup returns the erased handle `RoutedEventInfo` (Call: the counterpart of `PropertyInfo` in
  `add-dependency-object`), because the caller may not know the data type. `RoutedEvent::info()`
  returns the handle of a typed event; `RoutedEventInfo` implements `Eq` with the same identity.
  `RoutedEventInfo::typed` with a `ValueKey[A]` whose id equals the event's argument key returns the
  `RoutedEvent[A]` with the same identity; another key fails with an error that names the event and
  both keys. WPF checks the handler type only when a delegate is added; here the check moves to
  recovering the typed event.
- Identity accessors (Call, review item 3X3): `RoutedEventInfo` gives `name()`, `owner_type()`,
  `strategy()`, `registry_id() -> RegistryId` and `args_key_id() -> ValueKeyId`, and `RoutedEvent[A]`
  gives them through `info()`, as `DependencyProperty[T]` does. XAML wiring looks up the handler table by
  `args_key_id()` (D10).
- Names (Call): `register_routed_event(name, strategy, owner, args_key, registry?)` has the order of WPF
  `EventManager.RegisterRoutedEvent`, and `lookup_routed_event(owner, name, registry?)` fails for an owner
  type of another registry, as `lookup_property` does.
- Errors (Call): the functions of this package fail with the `DependencyError` of the root package, which
  has one more kind, `InvalidEvent`, and whose kinds other packages can make. The root package also
  makes `PropertyRegistry::check_owner` public, which this package needs for its tables.
- `add_owner` (WPF `RoutedEvent.AddOwner`) adds the event's identity to the owner's list and returns
  it. Its owner type does not change. As WPF `GlobalEventManager.AddOwner`, which tests only
  `Contains(routedEvent)`, repeating it changes nothing, and a different event with the same name may
  be added; lookup by that name on the owner returns the earliest entry. Dependency-property
  `add_owner` keeps its name-clash error, as WPF `DependencyProperty.AddOwner` throws
  `PropertyAlreadyRegistered`.
- Registry access without cycles (Call, review items 2R1 and D9 of `add-dependency-object`): an event
  stores its registry's `RegistryId`, not the registry, so a registry and the events it owns form no
  reference cycle. `add_owner` and `register_class_handler` take `registry?` (default
  `PropertyRegistry::default()`) and check its id against the owner type's and the event's before
  they mutate it. Raising looks up class handlers in `sender.registry()` after checking that its id
  equals the event's.
- Registry isolation (the registry isolation rule of `add-dependency-object`, review item D13):
  `add_owner`, class-handler registration, instance-handler attachment and raising reject owner
  types, events and elements from another registry with an error before they mutate, assign any
  argument field or dispatch (D5).

### D3. Exactly one strategy per event (Owner)

Owner, 2026-12-01: `RoutingStrategy` is `Tunnel | Bubble | Direct`, one per event, as WPF
`RoutingStrategy`. Avalonia's `RoutingStrategies` flags, where one event tunnels and then bubbles and
`AddHandler` filters by strategy, are not followed. Preview and bubble pairs stay a WPF convention:
two events, raised one after the other with the same arguments object. The README documents the
convention and the `routed-events` spec tests it.

### D4. Typed arguments: `RoutedEventArgs[A]` and the `RoutingArgs` view (Call)

WPF and Avalonia extend `RoutedEventArgs` by subclassing and check handler delegate types. MoonBit
has no struct inheritance, so arguments are a generic struct `RoutedEventArgs[A]` that holds the
event's data `A` and a shared routing state (routed event, `handled`, `source`, `original_source`)
(Avalonia `RoutedEvent<TEventArgs>` is the closest precedent). A `RoutedEvent[A]` only accepts typed
handlers and arguments of the same `A`, so the compiler checks what WPF checks at run time.

- Registration takes a `ValueKey[A]` (from `add-dependency-object`) for the data type. The key is the
  run-time identity of the handler type, used where types are erased: the XAML handler table (D10).
  Events without data use the shared `Unit` key of the root package (`A = Unit`).
- A typed handler is `(sender, RoutedEventArgs[A]) -> Unit raise`, where `sender` is the element the
  handler was added to, as in WPF.
- One erased form inside (Call): a handler entry takes the sender and the `RoutingArgs`, and a typed
  handler is an adapter over it. So there is one list, one way to add to it and one raise. The state has
  the data as an `AnyValue` that the key of the event wrapped, which the adapter unwraps. Two keys can
  stand for one type, so `RoutedEventArgs::set_event` fails for an event with another key than the one
  that the arguments have; the handlers of a raise in progress could not read the data any more.
- `RoutedEventArgs::new(data, event?, source?)` makes arguments (Call). `data` is a field, and the state is
  read and set with functions of the names above.
- Handlers independent of the payload type (review item 2R12): WPF `RoutedEvent.IsLegalHandler`
  accepts `RoutedEventHandler` for every event (`dl-wpf/RoutedEvent.cs:85-91`). Here a handler of
  type `(sender, RoutingArgs) -> Unit raise` may be added to any event with `add_routing_handler` or
  registered with `register_class_routing_handler`, both taking `RoutedEventInfo`. `RoutingArgs` is a
  view of the active arguments' routing state: it reads the routed event (as `RoutedEventInfo`),
  `handled`, `source` and `original_source`, and its writes to `handled` and `source` change the
  active arguments under the same rules. `RoutedEventArgs::routing()` returns the same view.
- State (review item 2R8): `handled` starts false. Setting `handled` or `source` requires a routed
  event and otherwise fails, as the WPF `Handled` and `Source` setters throw
  `RoutedEventArgsMustHaveRoutedEvent` (`dl-wpf/RoutedEventArgs.cs`). Arguments may be created
  without a routed event and given one later, and may start with a source, which sets both `source`
  and `original_source` (WPF `RoutedEventArgs(routedEvent, source)`). Source type (Owner, 3R-OD1):
  `source` and `original_source` are `EventSource?`, where `EventSource` is `Object(DependencyObject)`
  or `Value(AnyValue)` (Call: the variant names), so a source may be absent, a dependency object that
  is or is not an element, or any host value. WPF types `Source` and `OriginalSource` as `object`
  (`dl-wpf/RoutedEventArgs.cs:67-71, 176-204, 233-236`) and Avalonia types `Source` as `object?`
  (`dl-av/RoutedEventArgs.cs:31-35, 58`); without an `Any` type the enum is the erased form. Raise
  paths still set `source` to `Object(sender)`. When both fields are empty, setting `source`
  sets both; otherwise it sets `source` only, so clearing `source` leaves `original_source`, as the
  WPF `Source` setter does. A successful raise restores `source` to `original_source` (D5 step 7).
- A handler may set the routed event or `source` during a raise: WPF throws
  `RoutedEventCannotChangeWhileRouting` only when the arguments are user-initiated and a handler is
  running (`RoutedEventArgs.cs`), and the public `UIElement.RaiseEvent` clears the user-initiated
  flag (`Generated/UIElement.cs`); only the input system, which is out of scope, raises trusted
  events. A new routed event does not change the route or the handler snapshot of the raise in
  progress, because WPF uses it only before the route is built.
- Alternative: a trait that argument types implement to expose routing state. Rejected because every
  argument type would repeat the state fields and because the handler table still needs a key per
  data type.

### D5. Raising (Owner)

Owner, 2026-12-01, following WPF `UIElement.RaiseEvent`, `RaiseEventImpl`
(`dl-wpf/UIElement.cs:2290-2333`) and `EventRoute`, with the registry checks of review item 2R9 moved
before any argument field is assigned:

1. Enter `guard_nesting` of `add-dependency-object` (D7).
2. Fail if the arguments have no routed event, if the sender is not an element, or if the sender's
   registry id differs from the event's (D2).
3. Nothing else is checked on the route. Every logical parent is an element of the registry of its
   child, because `add-dependency-object` links no others (`check_link` in `tree.mbt`). A failure in
   step 2 names the element and the event and leaves the arguments unchanged. WPF has no isolated
   registries and no such check.
4. Set `source` to the sender through the normal setter (when both fields are empty this also sets
   `original_source`) before building the route, as `RaiseEventImpl` runs `args.Source = sender`
   before `BuildRouteHelper` (`dl-wpf/UIElement.cs:2305-2310`).
5. Build the route: Direct is the sender; Bubble is the sender and then each `route_parent`; Tunnel
   is the Bubble list reversed. `route_parent` of `add-dependency-object` returns the logical
   parent, or none at the root; routes that combine visual and logical ancestry are out of scope.
   `BuildRouteHelper` starts `cElements` at 0 and checks `cElements++ > MAX_ELEMENTS_IN_ROUTE`
   (4,096) for each element (`dl-wpf/UIElement.cs:1685-1708, 4778`), so 4,097 elements (depth 4,096
   above the sender) are allowed and the 4,098th triggers the tree-loop error with WPF's `TreeLoop`
   message ("Potential cycle in tree found while building the event route."), the same depth limit
   as the walks of `add-dependency-object`. A tree-loop failure (Owner, 2026-12-01, decision 7)
   leaves the value that step 4 set in place, so the arguments end as WPF's do. Building the route
   writes no argument field here. WPF can retarget `Source` while it builds the route:
   `BuildRouteHelper` calls `AdjustEventSource` on each element (`dl-wpf/UIElement.cs:1710-1729`),
   which `UIElement` leaves as a no-op (`dl-wpf/Generated_UIElement.cs:449`) and
   `FrameworkElement` overrides to set `args.Source = this` when the current source is not its
   logical descendant (`dl-wpf/FrameworkElement.cs:2816-2842`). With a single logical tree and no
   templates there is no foreign subtree, so this change has no such adjustment (out of scope in
   the proposal).
6. For each element, copy its handler list now: class handlers of its type in registration order,
   then of each base type nearest first, then instance handlers in the order added. Each entry keeps
   its `handled_events_too` flag. Changes to the tree or to handlers after this step do not affect
   this raise. Run each entry whose flag is set or whose arguments are not handled. Every element is
   visited after `handled` becomes true. Handlers see the current fields of the arguments: a handler
   may change `source` or `handled`, and later handlers see it.
7. When every entry has run, reset `source` to `original_source`.

The work is a loop over an array; no step recurses over the tree. Step 6 copies in the walk of step 5, and
only an element with handlers for the event gets an entry, so a raise without handlers is one walk.

Nested raises with shared arguments (review item 2R10): a handler may raise the same arguments
object again. The nested raise builds its own route and snapshot and applies the same source and
failure rules to the shared arguments; when it returns, the outer raise resumes with the state it
left, including `handled` and the reset `source`. This is what WPF does, because `RaiseEventImpl`
keeps no copy of the arguments' state.

### D6. Handler failure (WPF, checked against source)

A handler that raises stops the raise: the remaining handlers and route elements do not run, and the
error propagates to the caller of raise. `source` is not reset: it keeps the value it had when the
handler raised, and `handled` keeps its value. This is WPF's behavior: in `UIElement.RaiseEventImpl`
(`dl-wpf/UIElement.cs:2290-2333`) `args.Source = args.OriginalSource` is the last statement of the
`try` block, and the `finally` block only writes trace events; `EventRoute.InvokeHandlersImpl` has
no `catch`. The arguments stay usable, because the next raise sets `source` again (D5 step 4).

### D7. Nested raise limit (Call)

A handler may raise events; the nested raise runs immediately, as in WPF. Unbounded recursion
overflows the stack, which is unrecoverable on wasm, so each raise runs inside `guard_nesting` of
`add-dependency-object`, entered before any check (D5 step 1), and fails with its nesting-limit error
past `nesting_limit`. Nested raises and nested change notifications share one depth counter, so
recursion through both is bounded. This applies the Owner rationale (2026-12-01, decision 9) for the
change-notification limit to raises.

The mixed-recursion fixture is shared with `add-dependency-object` (review item D19): each `Click`
handler toggles `Width` between 0 and 1, and every effective change of `Width` raises `Click`
synchronously. The shared guard fails at the configured depth and the error reaches the first caller.
After the failure the fixture disables its recursive branch and raises `Click` through a finite
sequence that reaches exactly `nesting_limit`, which succeeds on all four targets (review item 2R14),
so the guard's depth was restored. 
The limit of 128 was measured for changes of properties. How many levels fit in the stack before it
overflows, with this package (measured 2026-12-02, each level a handler; Node 24 with
its default stack for js, `moonrun` for wasm and wasm-gc):

| Recursion | js debug / release | wasm-gc | wasm | native |
|---|---|---|---|---|
| A handler raises the event again | 736 / 768 | 960 / 992 | 1120 / 1184 | 896 / 1984 |
| The same with ten calls of other functions per level | 288 / 304 | 416 / 432 | 416 / 464 | 304 / 832 |
| A raise and a property change in turn | 624 / 640 | 768 / 800 | 896 / 928 | 736 / 1920 |
| The same with ten calls per level | 264 / 280 | 384 / 384 | 384 / 416 | 280 / 800 |
| A handler sets logical content, whose inherited change raises | 384 / 384 | 480 / 496 | 528 / 560 | 432 / 1280 |

So 128 stays, with about twice that much in the worst case. A handler that the XAML loader added is the
handler in the table behind the same function as one of `add_handler`, and a test raises through one to
the limit on all four targets in debug and release builds.

### D8. Class handlers (Owner)

Owner, 2026-12-01, following WPF `EventManager.RegisterClassHandler(classType, routedEvent, handler,
handledEventsToo)`: class handlers are registered per owner type in the registry, apply to that type
and derived types, cannot be removed, and run before instance handlers on each element. Avalonia's
removable class handlers (`AddClassHandler` returns `IDisposable`) are not followed. A class handler
registered after a raise starts applies from the next raise (step 6 of D5). Registering a class
handler for an owner type and an event from different registries, or with a `registry` argument whose
id differs from theirs, fails before the registry changes (D2).

Class handlers and instance handlers need an element type (Call, following WPF where only
`UIElement`, `ContentElement` and `UIElement3D` have `AddHandler`, `RaiseEvent` and class handler
support). MoonBit cannot express that in the type, so it is a run-time check (see Deliberate
differences).

Lifetime (Call, review item 2R11): class handlers live as long as their registry; this package keeps
them in an extension table of that registry. A class handler that captures its registry, or an
element of it, forms a cycle that a reference-counted backend does not reclaim. An isolated registry
therefore has a teardown step, `release_class_handlers(registry)`, that releases this package's
class-handler storage of that registry, including closures that capture the registry. A raise that has
copied its handlers finishes with them (D5 step 6), and later raises find none until new ones are registered. The default registry lives for the process, as WPF's class
handlers do, and releasing it fails. WPF has no isolated registries and needs no teardown; see
Deliberate differences.

Checked against WPF (.NET 10, 2026-12-02): 1,500 random cases with the generator of `random_test.mbt`,
each with five types, seven logical-only elements, three events and 40 steps, gave the same 110,422
handler runs in the same order with the same event, `handled`, `source` and `original_source`. The
steps and the handlers register class handlers, add and remove instance handlers, move elements, set
all fields of the arguments, raise again with the same arguments, and fail. Not compared: elements
with a visual tree, sources that are not elements, handlers of WPF's own input events, and the
differences below.

### D9. Instance handlers, attached events and tokens (Owner)

Owner, 2026-12-01: `add_handler(element, event, handler, handled_events_too=false)` accepts any event
on any element with no owner check, as WPF `UIElement.AddHandler`; that is what makes attached
events (`Owner.Event` in XAML) work. The only checks are the element flag and the registry: an
element and an event from different registries fail before the handler list changes (D2). It
returns the `HandlerToken` of `add-dependency-object`, minted through the public way that change
gives other packages to create shared tokens (review item 3X3), so this package defines no token
type of its own; `remove_handler(element, token)` removes that entry. `add_routing_handler` (D4) follows the same rules and shares the same list and tokens.

- `remove_handler` returns `true` when it removed an entry and `false` for a token that was already
  removed or belongs to another element, and changes nothing then (Call). WPF `RemoveHandler` ignores
  a handler that is not present.
- `release_handlers(element)` removes all instance handlers of an element (forced by MoonBit). WPF
  removes a handler that XAML attached by its delegate, which is the method of the root object. Here
  the handler table attaches it and nobody gets the token, and on a target that counts references a
  handler that captures its element keeps it alive.
- Instance handler lists live with the element, in an object extension slot of
  `add-dependency-object` under this package's private `ValueKey`, as WPF keeps them in the
  `EventHandlersStore` of an uncommon field on the object (Call). An element without handlers has no list,
  for which the root package gets `DependencyObject::remove_extension`. A removal makes a new list, because
  `Array::remove` leaves the entry in the buffer on targets that count references.

### D10. XAML event members and the handler table (Owner, with Call details)

Owner, 2026-12-01: event members are wired through handlers registered by name in a handler table
passed to load, in place of the System.Xaml method lookup on the root object (`EventConverter`,
`Delegate.CreateDelegate`). The member kinds `Event` and `AttachedEvent`, `is_attached`, `is_event`,
`EventAdder`, `add_event_member`, `XamlMember::event_adder()` and `LoadSettings.event_handlers` are
part of `add-xaml-foundation` (review item 2F4); this change supplies `add_routed_event_member`,
the adders it builds, and `HandlerTable` with its handle.

- Scope: this change supports handler names for registered routed events, as attributes and as
  property elements. Ordinary (non-routed) events, markup extensions that produce delegates, and
  enumerating registered routed events (WPF `GetRoutedEvents`, `GetRoutedEventsForOwner`) are out of
  scope.
- `XamlTypeDefinition::add_routed_event_member(name, routed_event : @events.RoutedEventInfo)`
  registers the member on a XAML type (Call: on the type definition, like the foundation's
  `add_event_member`). It builds
  one `EventAdder` for the event and registers it as the foundation's
  `add_paired_event_member(name, adder=a)` does (both call one function), which registers the `Event` and the `AttachedEvent`
  member with that adder and records them as a pair (`XamlMember::paired_event()`), so
  `XamlMember::event_adder()` returns that adder for both. Two separate `add_event_member` calls
  would not be a pair, even with the same function, because MoonBit closures have no identity the
  writer could compare. It records the event with both members, which have the
  public field `routed_event : @events.RoutedEventInfo?`, as they have `dependency_property`. It is `None`
  for every other member, including event members
  registered directly with `add_event_member`. A type may register an event that another owner
  registered (for example one it was added to with `add_owner`); the member's declaring type is the
  registering XAML type.
- Paired registration (Owner, 2026-12-01, decision 6): registering both kinds under one name is a
  recorded policy of this change, needed so that both the instance and the attachable lookup find
  the event without reflection. It is not System.Xaml or WPF behavior. WPF registers no XAML members
  up front: `FindRoutedEventBackedProperty` finds the routed event at lookup time and builds one
  member for that lookup, preferring a static adder or the CLR event and otherwise synthesizing
  `new WpfXamlMember(re, isAttachable)` (`dl-wpf/WpfXamlType.cs:222-275`). The dual flags of the
  `AttachedEvent` member do follow System.Xaml, whose known attachable event member is
  `MemberType.Attachable` with an `isEvent: true` reflector (`wpfsrc/XamlMember.cs:128-146`).
- Name spaces (review item 2F8 of the foundation): a routed event member occupies its type's
  instance name space, with properties and static members, as kind `Event`, and its attachable name
  space, with attached properties, as kind `AttachedEvent`. A duplicate within either space fails
  `build()`.
- Member resolution (review items 2R3 and 2R4; System.Xaml `XamlContext.GetDottedProperty`,
  `wpfx/XamlContext.cs:75-141, 368-381`; WPF `WpfXamlType.FindMember` and
  `FindRoutedEventBackedProperty`, `dl-wpf/WpfXamlType.cs:115-140, 222-280`; the reader rule is
  foundation item 2F21):
  - An event member registered on the element's type or a base type resolves unqualified as kind
    `Event`. WPF finds any routed event registered on the type or a base type
    (`EventManager.GetRoutedEventFromName` with base types, `dl-wpf/EventManager.cs:246-253`) and,
    for the instance lookup, returns its CLR event member, else its static adder member, else a
    synthesized non-attachable member, so a routed event resolves with or without a CLR event
    (`dl-wpf/WpfXamlType.cs:222-227, 264-275`).
  - When the element's type is assignable to `Owner`, `Owner.Name` resolves the instance member of
    `Owner` first (property, then event), then its attachable member. `Click` and `Button.Click` on
    one `Button` therefore resolve to one member and are a duplicate member.
  - Unknown and duplicate event members are diagnosed at load (foundation Owner decision D17, review
    item 3R2): reading emits them without a diagnostic, as System.Xaml creates an unknown or unknown
    attachable member instead of failing (`wpfx/XamlContext.cs:123-137`), and loading fails with the
    foundation's unknown-member or duplicate-member error, as System.Xaml's object writer rejects
    an unknown member (`wpfsrc/XamlObjectWriter.cs:594-597`) and a repeated one
    (`wpfsrc/XamlObjectWriter.cs:1515-1528`).
  - Otherwise `Owner.Name` resolves only an attachable member: an attached property on `Owner` or its
    base types, nearest first, then an attached event on `Owner` or its base types, nearest first.
    The member keeps its declaring type: `Button.Click` on a `StackPanel` is the `AttachedEvent`
    member declared on `ButtonBase`. WPF's `FindMember` checks dependency properties before routed
    events in both lookups, which this order keeps for the attachable case.
  - An event registered on an owner that is not an ancestor of the element's type (WPF
    `AquariumFilter.Clean`) is reachable only qualified, because unqualified lookup never searches
    that owner. No flag hides an event from unqualified lookup.
- Node encoding: `Event` members are `Member(owner, name)` node members and `AttachedEvent` members
  are `Attached(owner, name)` node members, never `Directive` nodes; the foundation's
  `XamlMember::member_name` gives this encoding (its task 2.15). `moonrockz/xaml/nodes` does not
  change.
- Round trip through a derived owner (review item 3R1): `Owner.Name` resolves the instance or
  attachable member when the element's type is assignable to `Owner`, else only the attachable
  member (`wpfx/XamlContext.cs:110-121`). With `SpecialButton` deriving from `Button`,
  `<Button SpecialButton.Click="OnOk"/>` gives the `AttachedEvent` member `Click` declared on
  `ButtonBase`; the writer spells it `ButtonBase.Click`, which on a `Button` resolves to the `Event`
  member. This event-kind normalization is allowed only for an explicitly paired registration (one
  `add_paired_event_member` call: one name, one owner, one adder), because then the normalized
  stream wires the same handler on the same element through the same adder. System.Xaml's dotted
  lookup tries the instance member before the attachable one (`GetInstanceOrAttachableProperty`,
  `wpfx/XamlContext.cs:368-381`), so when `Owner`'s instance member of that name is not the paired
  member (an instance property, or an `Event` member registered by a separate `add_event_member`
  call with its own adder), the spelling would bind another member or adder, and the text writer
  reports an error that names the member and the object's type. When the object also sets the
  paired `Event` member, as in
  `<Button Click="OnFirst" SpecialButton.Click="OnSecond"/>`, which reads as two distinct members
  and loads with both handlers, the written spelling would read back as a second `Event` member
  `Click`, and loading would reject it as a duplicate, as System.Xaml resolves the dotted name by
  `CanAssignTo` (`wpfx/XamlContext.cs:112-121`) and its object writer rejects a member already in
  the object's assigned set (`wpfsrc/XamlObjectWriter.cs:1515-1528`). The text writer then reports
  an error that names the member (`ButtonBase.Click`) and the object's type instead of writing a
  stream that no longer loads. `add-xaml-foundation` records this exception in its text writer's
  round-trip contract. System.Xaml meets this case less often, because it finds an attachable
  event only through a static `Add<Name>Handler` method of the owner
  (`wpfsrc/TypeReflector.cs:778-785, 957-973`); the paired registration is this change's policy
  (above). Keeping the written qualifier as a spelling hint was rejected: no reference
  implementation keeps one.
- Property elements (review item 2R5): a property element that resolves to an event member accepts
  one handler name and yields the same member and value nodes as the attribute, as System.Xaml turns
  the element's text into a `Value` node that `EventConverter` converts (the legacy
  `ParserNoEventTag` resource belongs to the pre-System.Xaml parser only). The text writer writes
  event members like other members, as attribute or property element by its usual rules.
- Text normalization (review item 3R6): the reader, not the adder, normalizes property-element text
  by the foundation's white-space rules, so `<Button.Click>  OnOk  </Button.Click>` gives `OnOk`;
  attribute text is not trimmed, so `Click="  OnOk  "` reaches the adder untrimmed and fails the
  handler-name check. System.Xaml does the same: element text goes through
  `Logic_ApplyFinalTextTrimming` (`src/XamlPullParser.cs:686-697`) and is emitted as a `Value` node
  when the member has a type converter (`:739-744`), while an attribute's `Value` node is its
  `AttributeText` (`:877-883`).
- Event values (review item 2R7): an event member holds exactly one string value that matches the
  `x:XamlEvent` text syntax of MS-XAML-2017 §7.4.14 (the pattern of its Table 79, which also allows a
  modifier letter (Lm) at the start, as C# method names do; not trimmed; `is_handler_name` of `nodes`, with the
  table of Unicode categories of `is_object_name`), compared
  case-sensitively. These checks run inside the event's `EventAdder`, on the value nodes that the
  foundation's object writer passes unchanged: a missing, invalid or extra value, a get object, a
  non-string value, and a nested start object or markup extension, which arrives as its start node,
  is never constructed, converted or evaluated, and is diagnosed at that start node's span, are
  rejected. `HandlerTable::add` applies the same name rule. System.Xaml allows a markup extension
  that returns a delegate, which is out of scope (Owner, 2026-12-01).
- Adder invocation (review items 2R2 and 3R3): an event member's adder is the foundation's
  `EventAdder`,
  `(XamlType, @nodes.XamlObject, ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)], @nodes.SourceSpan?, @nodes.XamlObject?) -> Unit raise`.
  An `InvalidNode` error of the adder keeps its message and its span, with the member's span when it has
  none, and the node and index are those of the start member, because the adder does not know the index.
  The writer adds the member, the type and the member's span to any other error.
  At the member's end member the object writer always calls it once, with the target's XAML type,
  the target, the member's unchanged top-level value nodes (nested objects as their start node,
  never constructed), its span and `LoadSettings.event_handlers`; the writer checks nothing about the
  value. The adder that `add_routed_event_member` builds runs its steps in this order, and each
  error stops it before any handler is attached:
  1. Value: the value nodes are one handler name (above). A malformed value is therefore reported
     even when there is no handler table.
  2. Table: it unwraps the handle with `HandlerTable::from_handle` (below): `None` is the
     missing-table error, and a handle that the table's key does not unwrap is an error that names
     the member and the handler and states that `event_handlers` does not hold a handler table.
  3. Handler: it looks up (handler name, the event's `args_key_id()`).
  4. Element (review item 3X2): the target type and handle arrive as a pair, and for an inherited
     member the type is the original runtime type, not the declaring type, as the foundation passes
     inherited adders the runtime type with its handle. The adder reaches the element through
     `XamlType::dependency_object` of that runtime type (`add-xaml-dependency-integration`), which
     applies the runtime type's own link or base views, and attaches the handler with
     `handled_events_too` false (WPF `UIElement.AddHandler(event, handler, false)`; Avalonia emits
     the same). `add_handler` checks the element flag and the registry before it adds (D9), so the
     adder does not repeat these checks, and they come after the lookup of the handler. The error
     names the handler, the event, the owner type and both registry ids, and the writer adds the
     canonical member (declaring type and name, such as `ButtonBase.Click`), the XAML type and the
     member's span (review items 2R9, 3R4).
- The object writer calls the adders of `Event` and `AttachedEvent` members in node-stream order;
  the foundation limits the missing-setter error to property assignments (`xaml-object-construction`,
  "Members without setters"). Both `parse` and `load` take this path.
- The writer attaches the handler to the element that bears the member, for `Event` and
  `AttachedEvent` alike. Delivery then follows the event's routing strategy and handled state; the
  writer does not check that the event can reach that element.
- Event members do not require a root `x:Class` (Owner, 2026-12-01). MS-XAML-2017 §6.2.1.2 makes
  member nodes with `[is event]` invalid unless the root sets `x:Class`. The System.Xaml
  `EventConverter` and MAUI `ApplyPropertiesVisitor.TryConnectEvent` do not enforce this and bind
  handler names against the root object; the handler table plays that role here. When `x:Class` is
  present it is still validated by the foundation's `x:Class` rules.
- `HandlerTable` lives in `moonrockz/xaml/schema` (Call: the only XAML package that may import
  `@events`). `add(name, args_key, handler)` validates the name (§7.4.14) and stores the handler
  under (name, argument key identity); adding a pair that is already present fails, and one name may
  be registered under several keys, as WPF's markup compiler builds the delegate from the event's
  signature and MAUI `TryConnectEvent` selects among overloads. When no entry has the name, the error
  is an unknown handler; when entries exist only for other keys, the error is a wrong handler type.
- `HandlerTable::add_routing(name, handler)` adds a handler for events with any data. In compiled WPF a
  method that takes `RoutedEventArgs` can handle every routed event, because C# lets the method take a base
  type of the delegate's parameter, and MAUI creates the delegate from the method, which .NET allows too.
  System.Xaml `EventConverter` binds the method by its name, for which .NET wants equal types (checked on
  .NET 10), so it is the only one that refuses. A handler for the key of the event comes first, as a better
  overload does in C#.
- Handler codec (review item 2R6): `ValueKey[A]` recovers an `A`, not a handler, so the table does
  not unwrap handlers through the argument key. Registration and dispatch share one typed codec for
  `Handler[A]` tied to the argument key: `add` stores, with the entry, a closure that captures the
  `ValueKey[A]` and the typed handler and, given a `RoutedEventInfo` and an element, recovers the
  `RoutedEvent[A]` through `RoutedEventInfo::typed` with that key and calls `@events.add_handler`.
  The adder looks up (handler name, `RoutedEventInfo::args_key_id()`, compared with the
  `ValueKey::id() -> ValueKeyId` stored by `add`) and calls that closure. Two events that share an argument key use the same entry.
- Handler table handle (Call): the foundation's `LoadSettings` carries no typed handler table,
  because a field typed `HandlerTable` would make `add-xaml-foundation` depend on this change. This
  change adds no `LoadSettings` field. `HandlerTable` keeps a private `ObjectKey[HandlerTable]` with
  identity equality; `HandlerTable::to_handle(self) -> @nodes.XamlObject` wraps the table with it
  under the type name `HandlerTable` of `urn:moonrockz:xaml`, and `HandlerTable::from_handle(
  @nodes.XamlObject) -> HandlerTable?` unwraps it, returning `None` for a handle of another key. The
  handle never enters a node stream, and the name is not registered as a XAML type. A caller passes
  `event_handlers=Some(table.to_handle())` in the `LoadSettings` that the object writer, `parse` and
  `load` take.
- If `LoadSettings.event_handlers` is `None`, the first event member fails with an error that says
  event wiring requires a handler table (Call). WPF's legacy `XamlParser` reported `ParserNoEvents`
  ("Must compile XAML file that specifies events.") for this case; the modern path (`WpfXamlLoader`,
  System.Xaml `EventConverter`) instead needs a root object to bind against. The comparison is to
  that legacy message only.
- Event members are never saved (review item 2R13): the object reader skips `Event` and
  `AttachedEvent` members, including entries reported by attached stores, as part of the eligibility
  filtering that precedes the foundation's save rule (2F59). System.Xaml
  `XamlObjectReader.CanPropertyXamlRoundtrip` rejects members whose `IsEvent` is true, and WPF
  `XamlWriter.Save` writes only property descriptors.

## Deliberate differences

Each difference from WPF is forced by MoonBit. Some entries name a difference from Avalonia or
MS-XAML-2017 instead of, or as well as, WPF:

- **Handler removal by token.** MoonBit closures have no equality, so `RemoveHandler(event, handler)`
  cannot find a handler. `add_handler` returns a `HandlerToken` instead, like Avalonia
  `AddDisposableHandler`. Handlers that a document attached have no token, so `release_handlers` removes
  all handlers of an element.
- **Typed arguments.** No struct inheritance: arguments are `RoutedEventArgs[A]` with data `A`, not a
  subclass, and a typed handler's type is checked by the compiler in code and by key identity in
  XAML. A handler for every event uses the `RoutingArgs` view instead of WPF's base
  `RoutedEventArgs` parameter; the view gives the routing state, not the data.
- **Erased lookup.** Without an `Any` type, lookup by name returns `RoutedEventInfo`, and the caller
  recovers `RoutedEvent[A]` with its `ValueKey[A]`; WPF returns `RoutedEvent` and checks the handler
  type when a delegate is added. For the same reason `source` and `original_source` are an
  `EventSource` (a dependency object or an `AnyValue`) where WPF and Avalonia use `object`; any value
  is still accepted (Owner, 3R-OD1).
- **One strategy per event.** Not a difference from WPF; it is a difference from Avalonia, whose
  events can combine tunnel and bubble.
- **Handler table instead of code-behind methods.** No reflection: handlers are registered by name
  and argument key.
- **Element check at run time.** WPF exposes `AddHandler` and `RaiseEvent` only on element classes;
  without inheritance the check is on the owner type's element flag.
- **Explicit registry with a global default.** Owner decision 4 of `add-dependency-object`; the
  default registry gives WPF's process-wide behavior. Registry identity is part of event identity,
  and operations across registries fail, because isolated registries do not exist in WPF. A
  registry mismatch leaves the arguments unchanged, because the sender is checked before `source` is
  set. A tree-loop failure still ends with `source` set to the sender, as in
  WPF, because `source` is set before the route is built (D5 steps 3 to 5).
- **Class-handler teardown.** Reference counting: a class handler that captures its registry forms a
  cycle on some backends, so an isolated registry releases its class handlers with
  `release_class_handlers`. WPF class handlers live for the process and need no release step.
- **Nested raise limit.** Stack overflow is unrecoverable on wasm.
- **Events without `x:Class`** (Owner, 2026-12-01). A difference from MS-XAML-2017 §6.2.1.2, not from
  WPF: event members load without a root `x:Class`, as System.Xaml `EventConverter` and MAUI
  `TryConnectEvent` load them, binding names through the handler table where they bind against the
  root object.
- **Paired event members** (Owner, 2026-12-01, decision 6; review item 3R5). No reflection: the
  schema context cannot build a member at lookup time from a routed event, as WPF
  `FindRoutedEventBackedProperty` does (`dl-wpf/WpfXamlType.cs:222-275`), so one routed event
  registers a same-name `Event` and `AttachedEvent` member up front, which both lookups find. This
  automatic same-name pairing is a recorded registration policy of this change. The dual flags
  follow System.Xaml: the `AttachedEvent` member has both `is_event` and `is_attached`, as a
  System.Xaml known attachable event is `MemberType.Attachable` with an `isEvent: true` reflector
  (`wpfsrc/XamlMember.cs:128-146, 331-339`; `dl-r3/MemberReflector.cs:44-52`). Both differ from
  MS-XAML-2017, which requires one member per name (§5.3.1.2) and at most one of `[is attachable]`,
  `[is event]` and `[is directive]` (§5.3.1.3). A consequence is the round trip through a derived
  owner, which normalizes the member kind within the pair or reports an error (D10). The pair is
  recorded by the foundation's `add_paired_event_member`, so the text writer normalizes only members
  that share one adder by registration, never two separately registered members of one name.

## Risks / Trade-offs

- [Handlers and class handlers hold strong references; a handler that captures its element forms a
  cycle, and some backends use reference counting] → `remove_handler` releases an entry,
  `release_handlers` all of an element, and
  `release_class_handlers` releases an isolated registry's class handlers; the README says detached
  elements should have their handlers removed. The reclamation fixture with events, class handlers
  that capture their registry and a handler that captures its element is a joint, later
  verification gate (review item 3X4): it does not block the `add-dependency-object` host API tasks
  that it tests; once class handlers exist (task 3.6), both this change and the reclamation check of
  `add-dependency-object` (review item D9) require it to pass on native and linear wasm before the
  host API is frozen. Events
  store registry ids without holding the registry (D2), and where a backend still retains a cycle,
  the releasable host association of `add-dependency-object` applies.
- [Copying handler lists on every raise costs allocations] → Accepted for WPF's snapshot semantics;
  a later change can cache class-handler lists per type, as WPF does, without changing behavior.
- [The foundation's object writer API is being revised] → This change names `LoadSettings`,
  `event_handlers`, `parse`, `load`, `EventAdder`, `add_event_member`, `add_paired_event_member`,
  `XamlMember::paired_event()`, `XamlMember::event_adder()`
  and the object writer as `add-xaml-foundation` defines them, and `XamlType::dependency_object` as
  `add-xaml-dependency-integration` defines it; task groups 4 and 5 adapt to any later renames.
- [The handler table travels as an erased handle] → A handle of another key is not a handler table;
  the adder reports it as a load error naming the member and the handler (D10), and tests cover it.

## Change dependencies

Depends on `add-dependency-object` (all task groups, including `DependencyObject::registry()`, the
identity accessors of review item 2D5, the shared `HandlerToken` of review item 3X3, its registry
isolation rule and its reclamation check). Task groups 4 and 5 also depend on `add-xaml-foundation`
through its group 9 (`parse`, `load` and `save`, review item 3X4), which closes its serialization
milestone of groups 1 to 9: the event member kinds, `EventAdder`, `add_event_member`,
`add_paired_event_member`, `XamlMember::paired_event()` and `XamlMember::event_adder()`, `ObjectKey`, member name spaces and contextual resolution, base views,
object writer and object reader, the missing-setter rule and `LoadSettings` with `event_handlers`.
The `x:Class` mismatch test of task 5.1 also needs its task 12.1 (`root_object` and the `x:Class`
check). Both groups also depend on `add-xaml-dependency-integration` (the `@dependency` import of
`schema` and the XAML type to dependency object link, `XamlType::dependency_object`). Independent of
`add-property-paths`. No change depends on this one.

## Open Questions

None. Listing registered routed events is deferred (proposal, Out of scope).
