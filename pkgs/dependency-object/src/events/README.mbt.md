# moonrockz/dependency-object/events

Routed events with the behavior of WPF, for the [elements](../README.mbt.md#the-logical-tree) of `moonrockz/dependency-object`.
`@events` in the examples is this package, and `@dependency` is `moonrockz/dependency-object`.

## Register events

A program registers each event on the type that raises it, with a routing strategy and the
[key](../README.mbt.md#value-keys) of its data. An event without data has the key `unit_key`.

```mbt check
///|
let button_base_type : @dependency.OwnerType = try! @dependency.register_owner_type(
  "ButtonBase",
  element=true,
)

///|
let button_type : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Button",
  base=button_base_type,
)

///|
let click : @events.RoutedEvent[Unit] = try! @events.register_routed_event(
  "Click",
  Bubble,
  button_base_type,
  @dependency.unit_key,
)

///|
test "register and look up" {
  guard @events.lookup_routed_event(button_type, "Click") is Some(found) else {
    fail("no such event")
  }
  assert_eq(found, click.info())
  inspect(found, content="ButtonBase.Click")
}
```

| Strategy | The handlers run |
| --- | --- |
| `Bubble` | on the element that raises the event, and then on its ancestors up to the root |
| `Tunnel` | on the root first, and then down to the element |
| `Direct` | only on the element |

A `RoutedEvent[A]` has data of type `A`. Its `info` is the event without this type, a `RoutedEventInfo`, for code that has events
of many types. `lookup_routed_event` gives one too, and its `typed` gives the `RoutedEvent[A]` back for the right key. All handles
of one event are equal.

An owner type can have one event with a name. A type that derives from it can use the name for another event, and the lookup gives
the event of the nearest type. `add_owner` makes an event one of another type too, so that the lookup finds it there. When that
type has another event of the same name, `add_owner` is no error, as in WPF, and the lookup goes on to find the first one.

Events are in the registry of the process, unless you pass another one with `registry~`. See
[Registries](../README.mbt.md#registries).
