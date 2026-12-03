///|
/// Run `handler` for `event` on each element of type `owner`, or of a type that derives from it, from the next raise on. There is
/// no way to remove it.
///
/// On one element, the handlers of its type run first, then those of each base type, the nearest one first, and then those of
/// the element. The rest is as for `add_handler`.
pub fn[A] register_class_handler(
  owner : @dependency.OwnerType,
  event : RoutedEvent[A],
  handler : (@dependency.DependencyObject, RoutedEventArgs[A]) -> Unit raise,
  handled_events_too~ : Bool = false,
  registry~ : @dependency.PropertyRegistry = @dependency.PropertyRegistry::default(),
) -> Unit raise @dependency.DependencyError {
  register_class_routing_handler(
    owner,
    event.info,
    event.untyped(handler),
    handled_events_too~,
    registry~,
  )
}

///|
/// As `register_class_handler`, for a handler that does not need the data and so can be one of events with data of different
/// types.
pub fn register_class_routing_handler(
  owner : @dependency.OwnerType,
  event : RoutedEventInfo,
  handler : (@dependency.DependencyObject, RoutingArgs) -> Unit raise,
  handled_events_too~ : Bool = false,
  registry~ : @dependency.PropertyRegistry = @dependency.PropertyRegistry::default(),
) -> Unit raise @dependency.DependencyError {
  event.check_owner(owner, registry)
  if !owner.is_element() {
    raise InvalidRegistration(
      "`\{owner}` cannot have class handlers, because it is not an element type",
    )
  }
  let token = @dependency.HandlerToken::new()
  let added = { event, token, handled_events_too, run: handler, }
  let of_event = event_table(registry).class_handlers.get_or_init(event, () => {
    Map([])
  })
  of_event.get_or_init(owner, () => []).push(added)
}

///|
/// Release all class handlers of a registry that is no longer needed, so that targets that count references can free it and what
/// the handlers use. The default registry keeps its class handlers, as WPF does.
pub fn release_class_handlers(
  registry : @dependency.PropertyRegistry,
) -> Unit raise @dependency.DependencyError {
  if registry.id() == @dependency.PropertyRegistry::default().id() {
    raise InvalidRegistration(
      "the class handlers of the default registry cannot be released",
    )
  }
  if registry.extension(event_table_key) is Some(table) {
    table.class_handlers = Map([])
  }
}
