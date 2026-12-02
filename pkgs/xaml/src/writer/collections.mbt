// The collections, dictionaries and get objects of the object writer.

///|
/// Start the object that the getter of the open member gives. It is already in its place, so it is not
/// assigned at its end.
fn XamlObjectWriter::start_get_object(
  self : XamlObjectWriter,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  // The validator lets a get object start in a member only.
  guard self.objects.last() is Some({ open_member: Some(target), .. } as parent) else {
    return
  }
  if self.skips_object(target, site) {
    return
  }
  guard target.role is Property(definition) else {
    raise site.error("a get object reads a property, and this member is none")
  }
  let name = member_text(definition.member_name())
  let (instance, own) = parent.member_of(definition, target.site)
  guard own.getter() is Some(get) else {
    raise site.error("\{name} of \{parent.type_.name} has no getter")
  }
  let value = get(instance) catch {
    error =>
      raise site.error(
        "cannot get \{name} of \{parent.type_.name}: \{@schema.error_message(error)}",
      )
  }
  if value is Null {
    raise site.error("\{name} of \{parent.type_.name} is null")
  }
  let declared = match definition.value_type {
    Some(value_type) =>
      self.types.resolve_type(value_type) catch {
        error => raise site.error(unknown_type(value_type, error))
      }
    None => self.runtime_type(value, parent.type_)
  }
  let object = ObjectFrame::new(declared, site, self.next_namespaces())
  object.instance = Some(value)
  object.runtime = self.runtime_type(value, declared)
  object.retrieved_from = Some(definition)
  self.objects.push(object)
}

///|
/// Add `value` to the open items of `container`. `item` is the object that gives it, if one does. A collection
/// evaluates a markup extension unless its item type takes it and is not `x:Object` (System.Xaml
/// `XamlObjectWriter.Logic_DoAssignmentToParentCollection`).
fn XamlObjectWriter::add_item(
  self : XamlObjectWriter,
  container : ObjectFrame,
  item : ObjectFrame?,
  value : @nodes.XamlValue,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  let type_ = container.type_
  guard container.instance is Some(Object(instance)) else {
    raise site.error("cannot add an item to a value of \{type_.name}")
  }
  let value = match self.extension_of(value) {
    Some((extension, extension_type)) if !type_.is_dictionary() &&
      !(type_.item_type is Some(item_type) &&
      item_type != @schema.object_type &&
      self.types.context.accepts(item_type, value)) =>
      self.provide_value(
        item.unwrap_or(container),
        extension,
        extension_type,
        site,
      )
    _ => value
  }
  self.check_item(type_, type_.item_type, value, "an item", site)
  let add : () -> Unit raise = if type_.is_dictionary() {
    let key = match item {
      Some({ key: Some(key), .. }) => key
      _ => self.implicit_key(container, item, value, site)
    }
    self.check_item(type_, type_.key_type, key, "an x:Key", site)
    guard container.runtime.entry_adder() is Some(add) else {
      raise site.error("\{container.runtime.name} takes no keys")
    }
    () => add(instance, key, value)
  } else {
    guard container.runtime.item_adder() is Some(add) else {
      raise site.error("\{container.runtime.name} takes no items without keys")
    }
    () => add(instance, value)
  }
  add() catch {
    error =>
      raise site.error(
        "cannot add \{value_text(value)} to \{type_.name}: \{@schema.error_message(error)}",
      )
  }
}

///|
/// Check that `value`, the item or key `what`, is a value of `expected`, which the container `type_`
/// declares.
fn XamlObjectWriter::check_item(
  self : XamlObjectWriter,
  type_ : @schema.XamlType,
  expected : @nodes.XamlTypeName?,
  value : @nodes.XamlValue,
  what : String,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  if expected is Some(expected) && !self.types.context.accepts(expected, value) {
    raise site.error(
      "\{type_.name} takes \{what} of \{expected}, not \{value_text(value)}",
    )
  }
}

///|
/// The key of a dictionary item without `x:Key`: the value of the member that is the `x:Key` alias of its
/// type (System.Xaml `XamlObjectWriter.GetKeyFromInstance`).
fn XamlObjectWriter::implicit_key(
  self : XamlObjectWriter,
  container : ObjectFrame,
  item : ObjectFrame?,
  value : @nodes.XamlValue,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  let type_ = match item {
    Some(item) => Some(item.type_)
    None =>
      @schema.value_type_name(value).bind(name => self.types.get_type(name))
  }
  guard type_ is Some(type_) &&
    type_.aliased_member(Key) is Some(definition) &&
    value is Object(instance) else {
    let place = match container.retrieved_from {
      Some(member_) => member_text(member_.member_name())
      None => container.type_.name.to_string()
    }
    raise site.error("\{value_text(value)} has no x:Key in \{place}")
  }
  let name = member_text(definition.member_name())
  guard self.runtime_type(value, type_).own_member(definition) is Some(own) &&
    own.getter() is Some(get) else {
    raise site.error("\{name}, the x:Key of \{type_.name}, has no getter")
  }
  get(instance) catch {
    error =>
      raise site.error(
        "cannot get \{name}, the x:Key of \{type_.name}: \{@schema.error_message(error)}",
      )
  }
}

///|
/// The text `value` of `x:Key` as a key of the dictionary that holds `object`.
fn XamlObjectWriter::convert_key(
  self : XamlObjectWriter,
  object : ObjectFrame,
  value : @nodes.XamlValue,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  guard self.objects.get(self.objects.length() - 2)
    is Some({ open_member: Some({ role: Items, .. }), type_: container, .. }) &&
    container.is_dictionary() &&
    container.key_type is Some(key_type) &&
    self.types.get_type(key_type) is Some(key_type) else {
    return value
  }
  self.convert_to(object, key_type, value, site, "x:Key")
}
