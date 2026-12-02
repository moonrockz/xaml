// The text of markup extensions as tokens, as System.Xaml `MeScanner` reads them (design D13). Offsets
// are in UTF-16 units.

///|
/// The text of one markup extension: an attribute value, or a quoted argument without its quotation
/// marks and escapes.
priv struct MarkupText {
  text : String
  /// The offset of the next token.
  mut offset : Int32
  ranges : MarkupRanges
  /// The range of an error, which is the attribute value.
  error_span : @nodes.SourceSpan
}

///|
/// Where the parts of a `MarkupText` are in the document.
priv enum MarkupRanges {
  /// All parts have this range, because references or escapes hide where they are.
  Whole(@nodes.SourceSpan)
  Parts(MarkupCursor)
}

///|
/// A position in an attribute value without references. It only moves forward, so that finding the
/// ranges of all parts takes linear time.
priv struct MarkupCursor {
  document : String
  /// The offset in the value.
  mut offset : Int32
  /// The position of that offset in the document.
  mut position : @nodes.SourcePosition
}

///|
priv enum MarkupToken {
  /// `{` at an offset.
  Open(Int32)
  /// `}` at an offset.
  Close(Int32)
  Comma
  Equals
  /// The trimmed text before an `=`.
  Name(MarkupArgument)
  Text(MarkupArgument)
  End
}

///|
/// The text of an argument from `start` to `end`, trimmed or without its quotation marks, and with its
/// escapes.
priv struct MarkupArgument {
  raw : String
  is_quoted : Bool
  start : Int32
  end : Int32
}

///|
/// Whether a `{}` at the start of `text` makes the rest of it literal.
fn is_escaped(text : String) -> Bool {
  text.has_prefix("{}")
}

///|
/// Whether the attribute value or quoted argument `text` is a markup extension.
fn is_markup_extension(text : String) -> Bool {
  text.has_prefix("{") && !is_escaped(text)
}

///|
/// The text of the value of `attribute`, which is in `document`.
fn MarkupText::of_attribute(
  attribute : XmlAttribute,
  document : String,
) -> MarkupText {
  let span = attribute.value_span
  let mut has_reference = false
  for offset in span.start.offset..<span.end.offset {
    if document.at(offset) == '&' {
      has_reference = true
      break
    }
  }
  {
    text: attribute.value,
    offset: 0,
    ranges: if has_reference {
      Whole(span)
    } else {
      Parts({ document, offset: 0, position: span.start, })
    },
    error_span: span,
  }
}

///|
/// The text of the quoted argument `argument` of `self`.
fn MarkupText::of_argument(
  self : MarkupText,
  argument : MarkupArgument,
) -> MarkupText {
  {
    text: argument.value(),
    offset: 0,
    ranges: Whole(self.span(argument.start, argument.end)),
    error_span: self.error_span,
  }
}

///|
fn MarkupText::error(self : MarkupText, message : String) -> ReadError {
  read_error("malformed-markup-extension", message, self.error_span)
}

///|
/// The range of the part from `start` to `end`. No part can start before the last one ended.
fn MarkupText::span(
  self : MarkupText,
  start : Int32,
  end : Int32,
) -> @nodes.SourceSpan {
  match self.ranges {
    Whole(span) => span
    Parts(cursor) => {
      let start = cursor.position_of(start)
      { start, end: cursor.position_of(end), }
    }
  }
}

///|
fn MarkupCursor::position_of(
  self : MarkupCursor,
  offset : Int32,
) -> @nodes.SourcePosition {
  let document = self.document
  while self.offset < offset && self.position.offset < document.length() {
    let { line, column, offset: at, } = self.position
    let unit = document.at(at)
    self.position = if unit == '\r' || unit == '\n' {
      // The XML parser reads CR LF as one space.
      let is_pair = unit == '\r' &&
        at + 1 < document.length() &&
        document.at(at + 1) == '\n'
      let width = if is_pair { 2 } else { 1 }
      { line: line + 1, column: 1, offset: at + width, }
    } else {
      // Columns count characters.
      let width = if unit.is_trailing_surrogate() { 0 } else { 1 }
      { line, column: column + width, offset: at + 1, }
    }
    self.offset += 1
  }
  self.position
}

///|
/// The UTF-16 units of `text` from `start` to `end`.
fn units(text : String, start : Int32, end : Int32) -> String {
  let part = StringBuilder()
  part.write_substring(text, start, end - start)
  part.to_string()
}

///|
/// System.Xaml `KnownStrings.WhitespaceChars`.
fn is_markup_space(unit : UInt16) -> Bool {
  unit is (' ' | '\t' | '\n' | '\r' | '\u{0C}')
}

///|
fn is_quotation_mark(unit : UInt16) -> Bool {
  unit is ('\'' | '"')
}

///|
fn is_unit(unit : UInt16, char : Char) -> Bool {
  unit.to_int() == char.to_int()
}

///|
/// Go to the next unit that is not white space. False at the end of the text.
fn MarkupText::skip_space(self : MarkupText) -> Bool {
  while self.offset < self.text.length() {
    if !is_markup_space(self.text.at(self.offset)) {
      return true
    }
    self.offset += 1
  }
  false
}

///|
/// Read the next token. A comma or an `=` inside one of `pairs` does not end text.
fn MarkupText::next(
  self : MarkupText,
  pairs : ReadOnlyArray[(Char, Char)],
) -> MarkupToken raise ReadError {
  guard self.skip_space() else { return End }
  let offset = self.offset
  let token = match self.text.at(offset) {
    '{' =>
      if offset + 1 < self.text.length() && self.text.at(offset + 1) == '}' {
        return self.next_text(pairs, false)
      } else {
        MarkupToken::Open(offset)
      }
    '}' => Close(offset)
    ',' => Comma
    '=' => Equals
    _ => return self.next_text(pairs, false)
  }
  self.offset += 1
  token
}

///|
/// Read the type name after the `{` of an extension, which can be quoted.
fn MarkupText::next_type_name(
  self : MarkupText,
) -> MarkupArgument raise ReadError {
  guard self.skip_space() else {
    raise self.error("a markup extension is not closed: no \"}\" follows")
  }
  if !(self.text.at(self.offset) is ('{' | '}' | ',' | '=')) &&
    self.next_text([], true) is Text(name) &&
    name.raw != "" {
    return name
  }
  raise self.error("a type name must follow the \"{\" of a markup extension")
}

///|
/// Read quoted text, or text up to a comma, an `=` or the `}` of its extension. A space ends a type
/// name too.
fn MarkupText::next_text(
  self : MarkupText,
  pairs : ReadOnlyArray[(Char, Char)],
  is_type_name : Bool,
) -> MarkupToken raise ReadError {
  let text = self.text
  let start = self.offset
  if is_quotation_mark(text.at(start)) {
    return Text(self.next_quoted())
  }
  let length = text.length()
  // Text can have balanced braces, which need no escape.
  let mut braces = 0
  let brackets = []
  while self.offset < length {
    let offset = self.offset
    let unit = text.at(offset)
    if unit == '\\' {
      self.offset = Int32::min(offset + 2, length)
      continue
    }
    if pairs.search_by(pair => is_unit(unit, pair.0)) is Some(index) {
      brackets.push(pairs[index])
    } else if brackets.last() is Some((opening, closing)) {
      if is_unit(unit, closing) {
        ignore(brackets.pop())
      } else if pairs.iter().any(pair => is_unit(unit, pair.1)) {
        raise self.error(
          "\{quoted(units(text, offset, offset + 1))} does not close the \{quoted(opening.to_string())} before it",
        )
      }
    } else if unit == '{' {
      braces += 1
    } else if unit == '}' && braces > 0 {
      braces -= 1
    } else if unit is ('}' | ',' | '=') || (is_type_name && unit == ' ') {
      break
    } else if is_quotation_mark(unit) {
      raise self.error(
        "a quotation mark follows \{quoted(units(text, start, offset))}, but quotation marks go around a whole argument",
      )
    }
    self.offset += 1
  }
  let end = self.offset
  if brackets.last() is Some((opening, _)) {
    raise self.error("the \{quoted(opening.to_string())} is not closed")
  }
  if braces > 0 && end < length {
    raise self.error(
      "the \"{\" in \{quoted(units(text, start, end))} is not closed",
    )
  }
  let mut last = end
  while last > start && is_markup_space(text.at(last - 1)) {
    last -= 1
  }
  let argument = {
    raw: units(text, start, last),
    is_quoted: false,
    start,
    end: last,
  }
  if end < length && text.at(end) == '=' {
    Name(argument)
  } else {
    Text(argument)
  }
}

///|
/// Read the argument in quotation marks that starts at the offset.
fn MarkupText::next_quoted(self : MarkupText) -> MarkupArgument raise ReadError {
  let text = self.text
  let mark = text.at(self.offset)
  let start = self.offset + 1
  let mut end = start
  while end < text.length() {
    let unit = text.at(end)
    if unit == mark {
      self.offset = end + 1
      return { raw: units(text, start, end), is_quoted: true, start, end, }
    }
    end += if unit == '\\' { 2 } else { 1 }
  }
  raise self.error("a quotation mark is not closed")
}

///|
/// The text that the argument stands for, as System.Xaml `MeScanner.RemoveEscapes` gives it: without a
/// `{}` at the start and without the `\` before each escaped unit.
fn MarkupArgument::value(self : MarkupArgument) -> String {
  let raw = self.raw
  let length = raw.length()
  let value = StringBuilder()
  let mut start = if is_escaped(raw) { 2 } else { 0 }
  let mut offset = start
  while offset < length {
    if raw.at(offset) == '\\' {
      value.write_substring(raw, start, offset - start)
      start = offset + 1
      // The escaped unit can be a `\` itself.
      offset += 2
    } else {
      offset += 1
    }
  }
  value.write_substring(raw, start, length - start)
  value.to_string()
}
