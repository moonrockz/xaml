// White space in element content (design D17): which text of only white space is content, as System.Xaml
// `XamlPullParser.Logic_IsDiscardableWhitespace` decides, and how the text that is content changes.

///|
/// The tag after a run of text.
pub(all) enum NextTag {
  EndTag
  /// The start tag of a property element or directive element.
  MemberTag
  ObjectTag(NextObject)
}

///|
/// What the text before an object element asks about it.
pub(all) struct NextObject {
  value : FirstValue
  is_empty : Bool
  has_declarations : Bool
  trims : Bool
}

///|
/// The object element after the text, unless it has namespace declarations, which System.Xaml sees before
/// the element.
fn NextTag::visible_object(self : NextTag) -> NextObject? {
  match self {
    ObjectTag(next) if !next.has_declarations => Some(next)
    _ => None
  }
}

///|
/// `text`, the text before `next`, as content. `None` when it is white space that is not content.
pub fn Content::text(
  self : Content,
  context : @schema.SchemaContext,
  text : String,
  next : NextTag,
) -> String? {
  if is_space(text) && !self.keeps_space(context, next) {
    return None
  }
  if self.preserves_space {
    return Some(text)
  }
  let trims_end = match next {
    EndTag | MemberTag => true
    ObjectTag(next) => next.trims
  }
  let collapsed = collapse_space(
    text,
    trims_start=self.previous_trims.unwrap_or(true),
    trims_end~,
  )
  if collapsed == "" {
    None
  } else {
    Some(collapsed)
  }
}

///|
/// Whether white space alone before `next` is content.
fn Content::keeps_space(
  self : Content,
  context : @schema.SchemaContext,
  next : NextTag,
) -> Bool {
  let definition = self.type_.definition
  let content_member = definition.bind(t => t.content_member())
  let own_type_is_significant = definition
    .map(t => t.is_whitespace_significant_collection())
    .unwrap_or(true)
  let open_member = match self.open {
    UnknownContent => return true
    Items => return own_type_is_significant
    ContentItems | Content =>
      return content_member.map(t => holds_significant_space(context, t)) ==
        Some(true)
    ExplicitItems(target) | Explicit(target) => {
      guard target.definition is Some(found) &&
        target.name != unknown_content_directive else {
        return true
      }
      if self.open is ExplicitItems(_) {
        return holds_significant_space(context, found)
      }
      if found.is_collection_directive() {
        return target.name == items_directive && own_type_is_significant
      }
      Some(found)
    }
    Nothing => None
  }
  match next {
    ObjectTag(_) =>
      next.visible_object() is Some(next) &&
      !next.is_empty &&
      (match (open_member, content_member) {
        (Some(target), _) | (None, Some(target)) =>
          holds_significant_space(context, target)
        (None, None) => own_type_is_significant
      })
    EndTag if self.preserves_space =>
      if open_member is Some(_) {
        self.previous_trims is None
      } else if content_member is Some(target) {
        target.value_type == Some(@schema.string_type) ||
        holds_significant_space(context, target)
      } else {
        !self.forced_constructor &&
        definition is Some(t) &&
        converts_from_text(t)
      }
    EndTag | MemberTag => false
  }
}

///|
/// Whether the type of `target` is a collection in which white space is significant. System.Xaml takes
/// each unknown type for one (`TypeReflector.UnknownReflector`).
fn holds_significant_space(
  context : @schema.SchemaContext,
  target : @schema.XamlMember,
) -> Bool {
  guard target.value_type is Some(value_type) else { return false }
  match context.get_type(value_type) {
    Some(found) => found.is_whitespace_significant_collection()
    None => true
  }
}

///|
/// Whether white space between the elements in an element of this type can be content. An unknown type
/// always gives true.
pub fn NamedType::holds_space(
  self : NamedType,
  context : @schema.SchemaContext,
) -> Bool {
  guard self.definition is Some(definition) else { return true }
  definition.is_whitespace_significant_collection() ||
  (
    definition.content_member() is Some(target) &&
    holds_significant_space(context, target)
  )
}

///|
/// Whether white space between the elements in the property element of this member can be content.
pub fn NamedMember::holds_space(
  self : NamedMember,
  context : @schema.SchemaContext,
) -> Bool {
  match self.definition {
    Some(definition) =>
      !definition.is_collection_directive() &&
      holds_significant_space(context, definition)
    None => true
  }
}

///|
/// System.Xaml `XamlText.IsWhitespaceChar`.
fn is_space_unit(unit : UInt16) -> Bool {
  unit is (' ' | '\t' | '\n' | '\r')
}

///|
pub fn is_space(text : String) -> Bool {
  for offset in 0..<text.length() {
    if !is_space_unit(text.at(offset)) {
      return false
    }
  }
  true
}

///|
/// `text` with one space for each run of white space, and none at the start and the end that are trimmed.
fn collapse_space(
  text : String,
  trims_start~ : Bool,
  trims_end~ : Bool,
) -> String {
  let length = text.length()
  let collapsed = StringBuilder()
  let mut offset = 0
  while offset < length {
    let start = offset
    while offset < length && is_space_unit(text.at(offset)) {
      offset += 1
    }
    let is_trimmed = (start == 0 && trims_start) ||
      (offset == length && trims_end)
    if offset > start && !is_trimmed {
      collapsed.write_char(' ')
    }
    let word = offset
    while offset < length && !is_space_unit(text.at(offset)) {
      offset += 1
    }
    collapsed.write_substring(text, word, offset - word)
  }
  collapsed.to_string()
}
