// How the object writer converts and sets the values of members.

///|
/// `value` as the converter of `target` converts it. Text is always offered to the converter, and another
/// value only when it does not fit. A converter that does not take the value leaves it as it is (System.Xaml
/// `ClrObjectRuntime.CreateObjectWithTypeConverter`).
fn XamlObjectWriter::convert(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : @schema.XamlMember,
  value : @nodes.XamlValue,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  let context = self.types.context
  if !(value is String(_)) && self.fits(target, value) {
    return value
  }
  let services = self.value_services(object)
  if !context.can_convert_member_value(target, value, context=services) {
    return value
  }
  produced(object.scope, () => {
    context.convert_member_value(target, value, context=services) catch {
      error => raise site.error(error.message())
    }
  })
}

///|
/// `value` as the converter of `type_` converts it, or as it is when the converter does not take it. `scope` is the index
/// of its name scope, and `what` names its place in an error.
fn convert_to(
  scope : Int32,
  type_ : @schema.XamlType,
  value : @nodes.XamlValue,
  services : @schema.ServiceContext,
  site : Site,
  what : String,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  if !type_.can_convert_from(value, context=services) {
    return value
  }
  produced(scope, () => {
    type_.convert_from(value, context=services) catch {
      error => raise site.error("\{what}: \{error.message()}")
    }
  })
}

///|
/// Whether `value` as it is can be the value of `target`.
fn XamlObjectWriter::fits(
  self : XamlObjectWriter,
  target : @schema.XamlMember,
  value : @nodes.XamlValue,
) -> Bool {
  match target.value_type {
    Some(value_type) =>
      self.types.context.accepts(value_type, value, nullable=target.nullable)
    None => true
  }
}

///|
/// Set the member `definition` of `object`, which starts at `member_site`, to `value`, which the node of
/// `site` gives. A directive takes any value, and a collection directive those of its item type. Nothing uses them.
fn XamlObjectWriter::set_member(
  self : XamlObjectWriter,
  object : ObjectFrame,
  definition : @schema.XamlMember,
  member_site : Site,
  value : @nodes.XamlValue,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  let name = member_text(definition.member_name())
  if definition.is_directive() {
    if definition.item_type is Some(item_type) &&
      !self.types.context.accepts(item_type, value) {
      raise site.error("\{name} takes a \{item_type}, not \{value_text(value)}")
    }
    return
  }
  let (instance, own) = object.member_of(definition, member_site)
  guard own.setter() is Some(set) else {
    raise member_site.error("\{name} of \{object.type_.name} has no setter")
  }
  if !self.fits(definition, value) {
    let expected = definition.value_type.map(t => t.to_string()).unwrap_or("")
    raise site.error("\{name} takes a \{expected}, not \{value_text(value)}")
  }
  set(instance, value) catch {
    error =>
      raise site.error(
        "cannot set \{name} of \{object.type_.name} to \{value_text(value)}: \{@schema.error_message(error)}",
      )
  }
}

///|
/// The handle of the object and the member `definition` with the operations that take it.
fn ObjectFrame::member_of(
  self : ObjectFrame,
  definition : @schema.XamlMember,
  site : Site,
) -> (@nodes.XamlObject, @schema.XamlMember) raise @nodes.XamlWriteError {
  let name = member_text(definition.member_name())
  guard self.instance is Some(Object(instance)) else {
    raise site.error("\{name} cannot be set on a value of \{self.type_.name}")
  }
  guard self.runtime.own_member(definition) is Some(own) else {
    raise site.error("\{name} is not a member of \{self.runtime.name}")
  }
  (instance, own)
}

///|
/// Give the nodes of the event `definition` to its adder, unchanged and in one call (Owner, 2026-12-01). The
/// adder takes the object as it is, not a base view, with the type of the object.
fn ObjectFrame::add_event(
  self : ObjectFrame,
  definition : @schema.XamlMember,
  nodes : Array[(@nodes.XamlNode, @nodes.SourceSpan?)],
  site : Site,
  event_handlers : @nodes.XamlObject?,
) -> Unit raise @nodes.XamlWriteError {
  let name = member_text(definition.member_name())
  guard self.instance is Some(Object(instance)) else {
    raise site.error("\{name} cannot be set on a value of \{self.type_.name}")
  }
  guard definition.event_adder() is Some(add) else {
    raise site.error("\{name} has no event adder")
  }
  add(
    self.runtime,
    instance,
    ReadOnlyArray::from_array(nodes),
    site.span,
    event_handlers,
  ) catch {
    // Its own place is nearer than the member.
    @nodes.XamlWriteError::InvalidNode(message~, span=Some(_) as span, ..) =>
      raise { ..site, span, }.error(message)
    @nodes.XamlWriteError::InvalidNode(message~, ..) =>
      raise site.error(message)
    error =>
      raise site.error(
        "cannot add \{name} of \{self.type_.name}: \{@schema.error_message(error)}",
      )
  }
}
