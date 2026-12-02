// Markup extensions in attribute values as nodes, as System.Xaml `MePullParser` gives them (design D13).

///|
/// A reader of one markup extension, with an explicit stack for the extensions in it.
priv struct MarkupParser {
  names : Names
  max_depth : Int32
  pool : NodePool
  nodes : NodeQueue
  /// The extensions that are open, the innermost last.
  open : Array[OpenExtension]
}

///|
/// A markup extension that has no `}` yet.
priv struct OpenExtension {
  type_ : NamedType
  /// The type name as written.
  label : String
  text : MarkupText
  /// Whether `text` is this extension, and not one that this extension is an argument of.
  is_whole_text : Bool
  /// The bracket pairs of the arguments for each parameter of the longest constructor.
  parameters : Array[ReadOnlyArray[(Char, Char)]]
  /// The index of the positional argument that comes next.
  mut index : Int32
  mut place : MarkupPlace
  /// Whether only named arguments can follow.
  mut is_named : Bool
  /// The range of the member that is open: the positional parameters or a named argument.
  mut member_span : @nodes.SourceSpan?
}

///|
/// What comes before the next token of an extension.
priv enum MarkupPlace {
  AfterTypeName
  AfterArgument
  AfterComma
}

///|
/// The nodes of the value of `attribute`: text or a markup extension.
fn XamlTextReader::attribute_value(
  self : XamlTextReader,
  attribute : XmlAttribute,
) -> NodeQueue raise ReadError {
  let nodes = NodeQueue::new()
  let value = attribute.value
  if is_markup_extension(value) {
    let parser = {
      names: self.names,
      max_depth: self.max_extension_depth,
      pool: self.pool,
      nodes,
      open: [],
    }
    parser.parse(MarkupText::of_attribute(attribute, self.xml.document))
  } else {
    let text = if is_escaped(value) { value[2:].to_owned() } else { value }
    self.pool.push(nodes, (Value(String(text)), attribute.value_span))
  }
  nodes
}

///|
fn MarkupParser::emit(
  self : MarkupParser,
  node : @nodes.XamlNode,
  span : @nodes.SourceSpan,
) -> Unit {
  self.pool.push(self.nodes, (node, span))
}

///|
/// Read the markup extension that `text` is.
fn MarkupParser::parse(
  self : MarkupParser,
  text : MarkupText,
) -> Unit raise ReadError {
  self.open_text(text, None)
  while self.open.last() is Some(extension) {
    let pairs : ReadOnlyArray[(Char, Char)] = if extension.is_named {
      []
    } else {
      extension.positional_pairs()
    }
    let token = extension.text.next(pairs)
    match (extension.place, token) {
      (_, End) => raise extension.not_closed()
      (_, Close(offset)) => self.close(extension, offset)
      (AfterArgument, Comma) => {
        extension.place = AfterComma
        extension.index += 1
      }
      (AfterComma, Comma) => {
        // `MePullParser` takes only named arguments after two commas.
        self.end_member(extension)
        extension.is_named = true
      }
      (AfterTypeName, Comma) =>
        raise extension.error("an argument must come before a comma")
      (AfterArgument, _) =>
        raise extension.error("a comma must come between two arguments")
      (_, Equals) =>
        raise extension.error("the name of an argument must come before \"=\"")
      (_, Name(name)) => self.named_argument(extension, name)
      (_, Text(argument)) if extension.is_named =>
        raise extension.error(
          "the positional argument \{quoted(argument.value())} cannot follow a named argument or an empty one",
        )
      (_, Open(_)) if extension.is_named =>
        raise extension.error(
          "a positional argument cannot follow a named argument or an empty one",
        )
      (_, Text(_) | Open(_)) => self.argument(extension, token)
    }
  }
}

///|
/// Read the value `token` of an argument of `extension`. A positional argument opens the positional
/// parameters.
fn MarkupParser::argument(
  self : MarkupParser,
  extension : OpenExtension,
  token : MarkupToken,
) -> Unit raise ReadError {
  match token {
    Text(argument) if argument.is_quoted && is_markup_extension(argument.raw) =>
      self.open_text(extension.text.of_argument(argument), Some(extension))
    Text(argument) => {
      let span = extension.text.span(argument.start, argument.end)
      self.start_positional(extension, span)
      self.emit(Value(String(argument.value())), span)
      self.end_argument(extension)
    }
    Open(offset) =>
      self.open_extension(extension.text, offset, false, Some(extension))
    _ => ()
  }
}

///|
/// Read the name of a named argument of `extension` with the value that follows it.
fn MarkupParser::named_argument(
  self : MarkupParser,
  extension : OpenExtension,
  name : MarkupArgument,
) -> Unit raise ReadError {
  self.end_member(extension)
  extension.is_named = true
  let target = self.names.named_argument(
    extension.type_,
    name.raw,
    extension.text.error_span,
  )
  let span = extension.text.span(name.start, name.end)
  self.emit(StartMember(target.name), span)
  extension.member_span = Some(span)
  // The `=` that ended the name.
  ignore(extension.text.next([]))
  match extension.text.next(extension.type_.bracket_pairs(name.raw)) {
    Text(_) | Open(_) as value => self.argument(extension, value)
    End => raise extension.not_closed()
    Name(next) =>
      raise extension.error(
        "a comma must come between the argument \{quoted(name.raw)} and \{quoted(next.raw)}",
      )
    Close(_) | Comma | Equals =>
      raise extension.error("the argument \{quoted(name.raw)} has no value")
  }
}

///|
/// Open the extension that `text` is. `parent` is the extension that it is an argument of.
fn MarkupParser::open_text(
  self : MarkupParser,
  text : MarkupText,
  parent : OpenExtension?,
) -> Unit raise ReadError {
  text.offset = 1
  self.open_extension(text, 0, true, parent)
}

///|
/// Open the extension of which the `{` is at `offset` in `text`.
fn MarkupParser::open_extension(
  self : MarkupParser,
  text : MarkupText,
  offset : Int32,
  is_whole_text : Bool,
  parent : OpenExtension?,
) -> Unit raise ReadError {
  if self.open.length() >= self.max_depth {
    raise read_error(
      "extension-depth-limit",
      "the attribute value exceeds the nesting limit of \{self.max_depth} markup extensions",
      text.error_span,
    )
  }
  let name = text.next_type_name()
  let type_ = self.names.type_in_braces(name.raw, text.error_span)
  let span = text.span(offset, name.end)
  if parent is Some(parent) {
    self.start_positional(parent, span)
  }
  self.emit(StartObject(type_.name), span)
  self.open.push({
    type_,
    label: name.raw,
    text,
    is_whole_text,
    parameters: type_.parameter_pairs(),
    index: 0,
    place: AfterTypeName,
    is_named: false,
    member_span: None,
  })
}

///|
/// Close `extension`, the innermost one, at the `}` at `offset`.
fn MarkupParser::close(
  self : MarkupParser,
  extension : OpenExtension,
  offset : Int32,
) -> Unit raise ReadError {
  let text = extension.text
  self.end_member(extension)
  self.emit(EndObject, text.span(offset, offset + 1))
  if extension.is_whole_text && text.offset < text.text.length() {
    let what = if text.skip_space() { "text" } else { "white space" }
    raise extension.error("\{what} cannot come after the last \"}\"")
  }
  ignore(self.open.pop())
  if self.open.last() is Some(parent) {
    self.end_argument(parent)
  }
}

///|
/// Open the positional parameters of `extension` for the argument at `span`, unless they are open or
/// the argument is a named one.
fn MarkupParser::start_positional(
  self : MarkupParser,
  extension : OpenExtension,
  span : @nodes.SourceSpan,
) -> Unit {
  if extension.member_span is None {
    self.emit(StartMember(positional_parameters_directive), span)
    extension.member_span = Some(span)
  }
}

///|
fn MarkupParser::end_argument(
  self : MarkupParser,
  extension : OpenExtension,
) -> Unit {
  if extension.is_named {
    self.end_member(extension)
  }
  extension.place = AfterArgument
}

///|
/// End the member of `extension` that is open, if any.
fn MarkupParser::end_member(
  self : MarkupParser,
  extension : OpenExtension,
) -> Unit {
  if extension.member_span is Some(span) {
    self.emit(EndMember, span)
    extension.member_span = None
  }
}

///|
fn OpenExtension::error(self : OpenExtension, message : String) -> ReadError {
  self.text.error("\{message} in the markup extension \{quoted(self.label)}")
}

///|
fn OpenExtension::not_closed(self : OpenExtension) -> ReadError {
  self.text.error(
    "the markup extension \{quoted(self.label)} is not closed: no \"}\" follows",
  )
}

///|
/// The bracket pairs of the next positional argument. `MeScanner` keeps those of the last parameter for
/// arguments without one.
fn OpenExtension::positional_pairs(
  self : OpenExtension,
) -> ReadOnlyArray[(Char, Char)] {
  let last = self.parameters.length() - 1
  self.parameters.get(Int32::min(self.index, last)).unwrap_or([])
}

///|
/// The bracket pairs of the arguments for each parameter of the longest constructor of the type.
fn NamedType::parameter_pairs(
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
/// The bracket pairs of the member that `name` stands for in the text of the markup extension: the one
/// of that name or with that constructor parameter, in any case (System.Xaml
/// `XamlSchemaContext.BuildBracketCharacterCacheForType`).
fn NamedType::bracket_pairs(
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
