// The evaluation of markup extensions. Every evaluation goes through `provide_value`.

///|
/// The value that `extension`, a markup extension of type `type_`, gives with `services`.
fn provide_value(
  extension : @nodes.XamlObject,
  type_ : @schema.XamlType,
  services : @schema.ServiceContext,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  guard type_.value_provider() is Some(provide) else {
    raise site.error("\{type_.name} is not a markup extension")
  }
  provide(extension, services) catch {
    error =>
      raise site.error(
        "\{type_.name} gives no value: \{@schema.error_message(error)}",
      )
  }
}

///|
/// `value` with its type when it is a markup extension.
fn XamlObjectWriter::extension_of(
  self : XamlObjectWriter,
  value : @nodes.XamlValue,
) -> (@nodes.XamlObject, @schema.XamlType)? {
  if value is Object(extension) &&
    self.types.get_type(extension.type_name()) is Some(type_) &&
    type_.is_markup_extension() {
    Some((extension, type_))
  } else {
    None
  }
}

///|
/// The value of the value node of `site` in the member `target` of `object`. A markup extension is evaluated
/// unless the member takes it (System.Xaml `XamlObjectWriter.WriteEndMember`).
fn XamlObjectWriter::node_value(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
  value : @nodes.XamlValue,
  site : Site,
) -> MemberValue raise @nodes.XamlWriteError {
  guard self.extension_of(value) is Some((extension, type_)) else {
    return { value, site, is_raw: true, }
  }
  let takes_extension = match target.role {
    Property({ value_type: Some(expected), .. }) =>
      self.types.get_type(expected) is Some(expected) &&
      expected.is_markup_extension() &&
      self.types.context.accepts(expected.name, value)
    // System.Xaml evaluates the arguments of markup extensions only.
    Arguments => !object.type_.is_markup_extension()
    Class => true
    _ => false
  }
  if takes_extension {
    return { value, site, is_raw: false, }
  }
  let services = self.value_services(object)
  let value = produced(object.scope, () => {
    provide_value(extension, type_, services, site)
  })
  { value, site, is_raw: false, }
}
