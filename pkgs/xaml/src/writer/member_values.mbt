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
  let services = self.services(object)
  if !context.can_convert_member_value(target, value, context=services) {
    return value
  }
  context.convert_member_value(target, value, context=services) catch {
    error => raise site.error(error.message())
  }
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
/// Set the member `target` of `object` to `value`, which the node of `site` gives.
fn XamlObjectWriter::set_member(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
  value : @nodes.XamlValue,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  let name = member_text(target.definition.member_name())
  let (instance, own) = self.member_of(object, target)
  guard own.setter() is Some(set) else {
    raise target.site.error("\{name} of \{object.type_.name} has no setter")
  }
  if !self.fits(target.definition, value) {
    let expected = target.definition.value_type
      .map(t => t.to_string())
      .unwrap_or("")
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
/// The handle of `object` and the member `target` with the operations that take it.
fn XamlObjectWriter::member_of(
  _self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> (@nodes.XamlObject, @schema.XamlMember) raise @nodes.XamlWriteError {
  let name = member_text(target.definition.member_name())
  guard object.instance is Some(Object(instance)) else {
    raise target.site.error(
      "\{object.type_.name} has no members to set, such as \{name}",
    )
  }
  guard object.runtime.own_member(target.definition) is Some(own) else {
    raise target.site.error("\{name} is not a member of \{object.runtime.name}")
  }
  (instance, own)
}
