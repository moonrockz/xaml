// The evaluation of markup extensions. Every evaluation goes through `XamlObjectWriter::provide_value`.

///|
/// The value that `extension`, a markup extension of type `type_`, gives at `object`.
fn XamlObjectWriter::provide_value(
  self : XamlObjectWriter,
  object : ObjectFrame,
  extension : @nodes.XamlObject,
  type_ : @schema.XamlType,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  guard type_.value_provider() is Some(provide) else {
    raise site.error("\{type_.name} is not a markup extension")
  }
  provide(extension, self.services(object)) catch {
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
    _ => false
  }
  if takes_extension {
    return { value, site, is_raw: false, }
  }
  let value = self.provide_value(object, extension, type_, site)
  { value, site, is_raw: false, }
}
