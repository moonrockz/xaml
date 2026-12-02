// How a value becomes text (design D19 and D22).

///|
/// What turns the values of a place into text: the value serializer and the converter of a member, a key type, a
/// parameter type or the type of the value itself.
priv struct Conversion {
  /// The place, for an error message.
  what : String
  serializer : @schema.ValueSerializer?
  /// The built-in converter of `x:Object` is none, as in System.Xaml.
  converter : @schema.TypeConverter?
  /// Whether loading converts text for the place.
  reads_text : Bool
}

///|
/// The form of a value, with the function that gives it.
priv enum Form {
  /// The text of a string.
  Plain(String)
  Serialized(@schema.ValueSerializer)
  /// The markup extension that the converter gives.
  Extension(@schema.TypeConverter)
  Converted(@schema.TypeConverter)
  /// No text.
  Element
}

///|
/// The form of `value`: text of the value serializer, then the markup extension of the converter, then text of the
/// converter. Text counts only when loading reads it back, which `reads_serialized` says for the value serializer
/// (System.Xaml `SerializerContext.TryValueSerializeToString` and what follows its calls).
fn GraphWalk::form_of(
  self : GraphWalk,
  value : @nodes.XamlValue,
  conversion : Conversion,
  reads_serialized : Bool,
) -> Form {
  let { serializer, converter, reads_text, .. } = conversion
  let context = self.services
  match value {
    Null => Element
    String(text) => Plain(text)
    _ =>
      if serializer is Some(serializer) &&
        reads_serialized &&
        serializer.can_convert_to_string(context, value) {
        Serialized(serializer)
      } else if converter is Some(converter) &&
        converter.can_convert_to(context~, MarkupExtension) {
        Extension(converter)
      } else if converter is Some(converter) &&
        reads_text &&
        converter.can_convert_to(context~, Text) {
        Converted(converter)
      } else {
        Element
      }
  }
}

///|
/// The form of `value` in a place that takes text, which the converter of the place or of the type reads back.
fn GraphWalk::form_in_place(
  self : GraphWalk,
  value : @nodes.XamlValue,
  conversion : Conversion,
) -> Form {
  let reads_serialized = conversion.reads_text ||
    (conversion.serializer is Some(_) && self.type_reads_text(value))
  self.form_of(value, conversion, reads_serialized)
}

///|
/// The text of `value` in a form that is text. Null from a converter is the empty text.
fn GraphWalk::text_of(
  self : GraphWalk,
  value : @nodes.XamlValue,
  conversion : Conversion,
  form : Form,
) -> String raise SaveFailure {
  let converted = match form {
    Plain(text) => return text
    Serialized(serializer) =>
      @nodes.XamlValue::String(
        serializer.convert_to_string(self.services, value),
      ) catch {
        error =>
          raise save_failure("cannot write \{conversion.what} as text", error)
      }
    Converted(converter) =>
      converter.convert_to(self.services, value, Text) catch {
        error =>
          raise save_failure("cannot write \{conversion.what} as text", error)
      }
    Extension(_) | Element => Null
  }
  match converted {
    String(text) => text
    Null => ""
    _ =>
      raise SaveFailure(
        "cannot write \{conversion.what} as text: its converter gave \{value_text(converted)}",
      )
  }
}

///|
/// The markup extension of `converter` for `value`.
fn GraphWalk::extension_for(
  self : GraphWalk,
  value : @nodes.XamlValue,
  conversion : Conversion,
  converter : @schema.TypeConverter,
) -> @nodes.XamlValue raise SaveFailure {
  converter.convert_to(self.services, value, MarkupExtension) catch {
    error =>
      raise save_failure(
        "cannot write \{conversion.what} as a markup extension",
        error,
      )
  }
}

///|
/// The conversion of values of `type_`.
fn GraphWalk::conversion_of(
  self : GraphWalk,
  type_ : @schema.XamlType,
) -> Conversion {
  let converter = self.without_object_converter(type_.type_converter())
  let reads_text = (converter is Some(_) || type_.parse_function() is Some(_)) &&
    type_.can_convert_from(String(""), context=self.services)
  {
    what: type_.name.to_string(),
    serializer: type_.value_serializer(),
    converter,
    reads_text,
  }
}

///|
fn no_conversion(type_ : @schema.XamlType) -> Conversion {
  {
    what: type_.name.to_string(),
    serializer: None,
    converter: None,
    reads_text: false,
  }
}

///|
/// The conversion of the values of a member, by its own serializer and converter before those of its value type.
fn GraphWalk::member_conversion(
  self : GraphWalk,
  definition : @schema.XamlMember,
) -> Conversion {
  let what = member_label(definition)
  let conversion = match self.value_type(definition) {
    Some(type_) => { ..self.conversion_of(type_), what, }
    None => { what, serializer: None, converter: None, reads_text: false, }
  }
  let serializer = match definition.value_serializer() {
    Some(own) => Some(own)
    None => conversion.serializer
  }
  match self.without_object_converter(definition.type_converter()) {
    Some(own) => {
      let reads_text = own.can_convert_from(
        context=self.services,
        @schema.string_type,
      )
      { what, serializer, converter: Some(own), reads_text, }
    }
    None => { ..conversion, serializer, }
  }
}

///|
fn GraphWalk::value_type(
  self : GraphWalk,
  definition : @schema.XamlMember,
) -> @schema.XamlType? {
  definition.value_type.bind(name => self.types.get_type(name))
}

///|
fn GraphWalk::without_object_converter(
  self : GraphWalk,
  converter : @schema.TypeConverter?,
) -> @schema.TypeConverter? {
  match (converter, self.object_converter) {
    (Some(converter), Some(built_in)) if physical_equal(converter, built_in) =>
      None
    _ => converter
  }
}

///|
/// Whether loading converts text to the type of `value`.
fn GraphWalk::type_reads_text(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> Bool {
  guard @schema.value_type_name(value) is Some(name) &&
    self.types.get_type(name) is Some(type_) else {
    return false
  }
  self.conversion_of(type_).reads_text
}

///|
/// Whether the content member of `type_` uses the built-in converter of `x:String` or `x:Object`. The converter of
/// such a type is not used for its objects (System.Xaml `ObjectMarkupInfo.ForObject`).
fn GraphWalk::has_object_content(
  self : GraphWalk,
  type_ : @schema.XamlType,
) -> Bool {
  guard type_.content_member() is Some(content) else { return false }
  let converter = match content.type_converter() {
    Some(own) => Some(own)
    None =>
      match self.value_type(content) {
        Some(type_) => type_.type_converter()
        None => return content.value_type is None
      }
  }
  guard converter is Some(converter) else { return false }
  [self.string_converter, self.object_converter]
  .iter()
  .any(built_in => {
    built_in is Some(built_in) && physical_equal(converter, built_in)
  })
}
