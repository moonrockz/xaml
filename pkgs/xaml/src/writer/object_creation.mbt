// How the object writer creates an object.

///|
/// Create the object of `object`.
fn XamlObjectWriter::create(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> Unit raise @nodes.XamlWriteError {
  let type_ = object.type_
  let site = object.start
  if type_.is_abstract() {
    raise site.error("\{type_.name} is abstract")
  }
  guard type_.default_constructor() is Some(selected) else {
    raise site.error("\{type_.name} has no constructor without parameters")
  }
  let instance = self.invoke(type_, type_, selected, [], site)
  object.instance = Some(instance)
  object.runtime = self.runtime_type(instance, type_)
}

///|
/// The object of type `type_` that `selected`, a constructor or a factory method of `owner`, gives.
fn XamlObjectWriter::invoke(
  self : XamlObjectWriter,
  type_ : @schema.XamlType,
  owner : @schema.XamlType,
  selected : @schema.XamlConstructor,
  arguments : ArrayView[@nodes.XamlValue],
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  let instance = selected.invoke(owner.name.type_arguments, arguments) catch {
    error => {
      let called = match selected.factory_method {
        Some(name) => "the factory method \{name}"
        None => "a constructor"
      }
      raise site.error(
        "\{called} of \{owner.name} failed: \{@schema.error_message(error)}",
      )
    }
  }
  self.types.context.check_result(type_, selected, instance) catch {
    error => raise site.error(error.message())
  }
  instance
}

///|
/// The registered type of `value`, or `declared` when its type is not registered.
fn XamlObjectWriter::runtime_type(
  self : XamlObjectWriter,
  value : @nodes.XamlValue,
  declared : @schema.XamlType,
) -> @schema.XamlType {
  match @schema.value_type_name(value) {
    Some(name) if name != declared.name =>
      self.types.get_type(name).unwrap_or(declared)
    _ => declared
  }
}
