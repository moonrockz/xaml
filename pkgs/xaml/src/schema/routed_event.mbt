// Routed events as members of XAML types, and the handlers that the event members of a document name.

///|
/// Add a routed event as a member of the type and as one that it attaches to other objects, so that `Click="OnOk"` on a button and
/// `Button.Click="OnOk"` on its panel add a handler. This is one pair of `add_paired_event_member`.
///
/// The value is the name of a handler in the `HandlerTable` of the load settings. The handler is added to the dependency object
/// of the object that has the member, which is an element. It can be an event that another type registered.
pub fn XamlTypeDefinition::add_routed_event_member(
  self : XamlTypeDefinition,
  name : String,
  event : @events.RoutedEventInfo,
) -> XamlTypeDefinition {
  let event_name = "\{self.name}.\{name}"
  self.add_event_pair(
    name,
    (type_, target, nodes, _, event_handlers) => {
      let handler = handler_name(event_name, nodes)
      let add = find_handler(event_handlers, handler, event)
      guard type_.dependency_object(target) is Some(element) else {
        raise ValueError(
          "the handler `\{handler}` needs an element, and the object has no dependency object",
        )
      }
      add(event, element) catch {
        error =>
          raise ValueError(
            "the handler `\{handler}` cannot be added: \{error_message(error)}",
          )
      }
    },
    Some(event),
  )
}

///|
/// The handler name that the event member `event_name` has as its value.
fn handler_name(
  event_name : String,
  nodes : ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)],
) -> String raise {
  let mut found = None
  for entry in nodes {
    let (node, span) = entry
    guard node is Value(String(name)) &&
      @nodes.is_handler_name(name) &&
      found is None else {
      let message = if found is None {
        "the value of \{event_name} must be a handler name, not \{node.describe()}"
      } else {
        "\{event_name} must have one handler name, and has \{node.describe()} too"
      }
      // The object writer knows the index.
      raise @nodes.XamlWriteError::InvalidNode(node~, index=0, message~, span~)
    }
    found = Some(name)
  }
  guard found is Some(name) else {
    raise ValueError("the value must be a handler name, and there is none")
  }
  name
}

///|
/// Adds a handler for an event to an element.
type HandlerAdder = (@events.RoutedEventInfo, @dependency.DependencyObject) -> Unit raise

///|
/// The handlers that the event members of documents name, which `LoadSettings` takes as `event_handlers`.
///
/// It has the place of the root object in WPF, whose methods are the handlers. A handler is found by its name and by the key of
/// the data that it takes, so one name can have handlers for data of different types.
pub struct HandlerTable {
  /// By name, and then by key. A handler for events with any data has no key.
  priv handlers : Map[String, Map[@dependency.ValueKeyId?, HandlerAdder]]
}

///|
pub fn HandlerTable::new() -> HandlerTable {
  { handlers: Map([]), }
}

///|
/// Add a handler for events with data of the key `args_key`, which is the `unit_key` of `moonrockz/dependency-object` for events
/// without data. The handler gets what `add_handler` of `moonrockz/dependency-object/events` gives it.
pub fn[A] HandlerTable::add(
  self : HandlerTable,
  name : String,
  args_key : @dependency.ValueKey[A],
  handler : (@dependency.DependencyObject, @events.RoutedEventArgs[A]) -> Unit raise,
) -> Unit raise ValueError {
  self.add_entry(name, Some(args_key.id()), (event, element) => {
    ignore(@events.add_handler(element, event.typed(args_key), handler))
  })
}

///|
/// Add a handler for events with any data, as a method in WPF that takes `RoutedEventArgs`. An event for whose data the name has
/// a handler of its own does not use it.
pub fn HandlerTable::add_routing(
  self : HandlerTable,
  name : String,
  handler : (@dependency.DependencyObject, @events.RoutingArgs) -> Unit raise,
) -> Unit raise ValueError {
  self.add_entry(name, None, (event, element) => {
    ignore(@events.add_routing_handler(element, event, handler))
  })
}

///|
fn HandlerTable::add_entry(
  self : HandlerTable,
  name : String,
  args_key : @dependency.ValueKeyId?,
  add : HandlerAdder,
) -> Unit raise ValueError {
  if !@nodes.is_handler_name(name) {
    raise ValueError("`\{name}` is not a valid handler name")
  }
  let of_name = self.handlers.get_or_init(name, () => Map([]))
  if of_name.contains(args_key) {
    let data = args_key.map_or("any", id => "`\{id}`")
    raise ValueError(
      "the handler table has a handler `\{name}` for \{data} data already",
    )
  }
  of_name[args_key] = add
}

///|
let handler_table_key : @nodes.ObjectKey[HandlerTable] = @nodes.ObjectKey::new()

///|
/// The table as the `event_handlers` of `LoadSettings`.
pub fn HandlerTable::to_handle(self : HandlerTable) -> @nodes.XamlObject {
  handler_table_key.wrap(
    @nodes.XamlTypeName::new(moonrockz_namespace, "HandlerTable"),
    self,
  )
}

///|
/// The table that `to_handle` wrapped, or `None` for any other object.
pub fn HandlerTable::from_handle(handle : @nodes.XamlObject) -> HandlerTable? {
  handler_table_key.unwrap(handle)
}

///|
/// The handler `name` for `event` in the table of the load settings.
fn find_handler(
  event_handlers : @nodes.XamlObject?,
  name : String,
  event : @events.RoutedEventInfo,
) -> HandlerAdder raise ValueError {
  guard event_handlers is Some(handle) else {
    raise ValueError(
      "event wiring requires a handler table, and the load has none for the handler `\{name}`",
    )
  }
  guard HandlerTable::from_handle(handle) is Some(table) else {
    raise ValueError(
      "`event_handlers` does not hold a handler table, which the handler `\{name}` needs",
    )
  }
  guard table.handlers.get(name) is Some(of_name) else {
    raise ValueError("the handler table has no handler `\{name}`")
  }
  let id = event.args_key_id()
  if of_name.get(Some(id)) is Some(add) {
    return add
  }
  guard of_name.get(None) is Some(add) else {
    let keys = of_name
      .keys()
      .filter_map(key => key.map(key => "`\{key}`"))
      .collect()
      .join(" and ")
    raise ValueError(
      "the type of the handler `\{name}` does not match the event: it takes \{keys} data, and `\{event}` has `\{id}` data",
    )
  }
  add
}
