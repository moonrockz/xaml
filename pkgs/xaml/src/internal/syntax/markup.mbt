// What decides how the text of a markup extension splits into arguments (design D13).

///|
/// Whether a `{}` at the start of `text` makes the rest of it literal.
pub fn is_escaped(text : String) -> Bool {
  text.has_prefix("{}")
}

///|
/// Whether the attribute value or quoted argument `text` is a markup extension.
pub fn is_markup_extension(text : String) -> Bool {
  text.has_prefix("{") && !is_escaped(text)
}

///|
/// System.Xaml `KnownStrings.WhitespaceChars`.
pub fn is_markup_space(unit : UInt16) -> Bool {
  unit is (' ' | '\t' | '\n' | '\r' | '\u{0C}')
}

///|
pub fn is_quotation_mark(unit : UInt16) -> Bool {
  unit is ('\'' | '"')
}

///|
/// The bracket pairs of the arguments for each parameter of the longest constructor of the type.
pub fn NamedType::parameter_pairs(
  self : NamedType,
) -> Array[ReadOnlyArray[(Char, Char)]] {
  guard self.definition is Some(definition) &&
    definition.is_markup_extension() &&
    definition.longest_constructor() is Some(longest) else {
    return []
  }
  longest.parameters
  .iter()
  .map(parameter => self.bracket_pairs(parameter.name))
  .collect()
}

///|
/// The bracket pairs of the positional argument `index`, of the `parameters` that `parameter_pairs`
/// gives. `MeScanner` keeps those of the last parameter for arguments without one.
pub fn positional_pairs(
  parameters : Array[ReadOnlyArray[(Char, Char)]],
  index : Int32,
) -> ReadOnlyArray[(Char, Char)] {
  let last = parameters.length() - 1
  parameters.get(Int32::min(index, last)).unwrap_or([])
}

///|
/// The bracket pairs of the member that `name` stands for in the text of the markup extension: the one
/// of that name or with that constructor parameter, in any case (System.Xaml
/// `XamlSchemaContext.BuildBracketCharacterCacheForType`).
pub fn NamedType::bracket_pairs(
  self : NamedType,
  name : String,
) -> ReadOnlyArray[(Char, Char)] {
  guard self.definition is Some(definition) && definition.is_markup_extension() else {
    return []
  }
  let name = name.to_lower()
  definition
  .members()
  .find_first(target => {
    target.bracket_pairs.length() > 0 &&
    (
      target.name.to_lower() == name ||
      target.constructor_argument.map(argument => argument.to_lower()) ==
      Some(name)
    )
  })
  .map(target => target.bracket_pairs)
  .unwrap_or([])
}
