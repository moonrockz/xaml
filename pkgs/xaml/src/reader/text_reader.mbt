///|
/// A pull reader of the nodes of a XAML document, in the style of System.Xaml `XamlXmlReader`.
///
/// It reads the document as `read` asks for nodes. At the first XML or XAML error `read` returns false
/// and `diagnostics` holds the error. Unknown types, members and directives are not errors: they are
/// nodes that keep their names.
pub struct XamlTextReader {
  priv xml : XmlSource
  priv names : Names
  /// The object elements that are open, the innermost last.
  priv frames : Array[ObjectFrame]
  priv text : PendingText
  /// The nodes that the last XML event gave, of which the first `taken` are read.
  priv ready : Array[(@nodes.XamlNode, @nodes.SourceSpan)]
  priv mut taken : Int32
  priv mut current : (@nodes.XamlNode, @nodes.SourceSpan)?
  priv mut finished : Bool
  priv mut diagnostics : ReadOnlyArray[@nodes.Diagnostic]
}

///|
/// An open object element.
priv struct ObjectFrame {
  type_ : NamedType
  mut open : OpenMember
  /// Whether the element has a property element or content. Attributes are neither.
  mut has_content : Bool
  /// Whether a member is set that text cannot replace, so that the object needs its constructor.
  mut forced_constructor : Bool
}

///|
/// The member of an object element that is open. The spans are those of the content that opened an
/// implicit member.
priv enum OpenMember {
  Nothing
  /// `x:_Items` or `x:_UnknownContent`, which hold all content up to a property element or the end.
  Contiguous(@nodes.SourceSpan)
  /// The content property with one object.
  Content(@nodes.SourceSpan)
  /// The content property with a get object and its `x:_Items`.
  ContentItems(@nodes.SourceSpan)
  /// A property element.
  Explicit(NamedMember)
  /// A property element with a get object and its `x:_Items`.
  ExplicitItems(NamedMember, @nodes.SourceSpan)
}

///|
/// The text since the last tag.
priv struct PendingText {
  content : StringBuilder
  mut span : @nodes.SourceSpan?
}

///|
/// What the choice between a get object and an assignment asks about a first value.
priv struct FirstValue {
  type_name : @nodes.XamlTypeName
  is_markup_extension : Bool
  has_key : Bool
}

///|
/// A reader of the XAML document `text` that resolves names with `schema_context`.
pub fn XamlTextReader::new(
  text : String,
  schema_context : @schema.SchemaContext,
) -> XamlTextReader {
  let xml = XmlSource::new(text)
  {
    xml,
    names: { context: schema_context, xml, },
    frames: [],
    text: { content: StringBuilder(), span: None, },
    ready: [],
    taken: 0,
    current: None,
    finished: false,
    diagnostics: [],
  }
}

///|
pub impl @nodes.XamlReader for XamlTextReader with fn read(self) {
  while self.taken == self.ready.length() && !self.finished {
    self.ready.clear()
    self.taken = 0
    self.read_event() catch {
      ReadError(diagnostic) => {
        self.diagnostics = [diagnostic]
        self.ready.clear()
        self.finished = true
      }
    }
  }
  if self.taken < self.ready.length() {
    self.current = Some(self.ready[self.taken])
    self.taken += 1
    true
  } else {
    self.current = None
    false
  }
}

///|
pub impl @nodes.XamlReader for XamlTextReader with fn node(self) {
  self.current.map(entry => entry.0)
}

///|
pub impl @nodes.XamlReader for XamlTextReader with fn diagnostics(self) {
  self.diagnostics
}

///|
pub impl @nodes.XamlReader for XamlTextReader with fn source_span(self) {
  self.current.map(entry => entry.1)
}

///|
fn XamlTextReader::emit(
  self : XamlTextReader,
  node : @nodes.XamlNode,
  span : @nodes.SourceSpan,
) -> Unit {
  self.ready.push((node, span))
}

///|
/// Read the next XML event. Every name is resolved before a node of the event is emitted.
fn XamlTextReader::read_event(self : XamlTextReader) -> Unit raise ReadError {
  match self.xml.read() {
    Start(start) => self.start_element(start, false)
    Empty(start) => self.start_element(start, true)
    End(span) => self.end_element(span)
    Text(content, span) => self.text.add(content, span)
    Eof => self.finished = true
  }
}

///|
fn XamlTextReader::start_element(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  if is_dotted(start.name) {
    self.start_property_element(start, is_empty)
  } else {
    self.start_object(start, is_empty)
  }
}

///|
/// Read the start tag of a property element such as `<Button.Content>`.
fn XamlTextReader::start_property_element(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  let frame = self.parent_of_member(start)
  let found = self.names.dotted_member(
    frame.type_,
    start.name,
    start.name.namespace_uri,
  )
  if found.name is Member(..) {
    frame.forced_constructor = true
  }
  self.start_member_element(frame, found, start.span, is_empty)
}

///|
/// The object element that the property element or directive element `start` is in. It is an error
/// when there is none, when `start` is directly in another such element, and when it has an attribute.
fn XamlTextReader::parent_of_member(
  self : XamlTextReader,
  start : XmlStart,
) -> ObjectFrame raise ReadError {
  let name = start.name.qualified()
  guard self.frames.last() is Some(frame) else {
    raise read_error(
      "misplaced-property-element",
      "\{name} names a member, so it cannot be the root element",
      start.span,
    )
  }
  if frame.open is (Explicit(outer) | ExplicitItems(outer, _)) {
    raise read_error(
      "misplaced-property-element",
      "\{name} names a member, so it cannot be directly in the element of the member \{outer.label()}",
      start.span,
    )
  }
  if start.first_attribute() is Some((attribute, span)) {
    raise read_error(
      "misplaced-attribute",
      "\{name} names a member, so it cannot have the attribute \{attribute}",
      span,
    )
  }
  frame
}

///|
/// Start the member that an element in `frame` names.
fn XamlTextReader::start_member_element(
  self : XamlTextReader,
  frame : ObjectFrame,
  target : NamedMember,
  span : @nodes.SourceSpan,
  is_empty : Bool,
) -> Unit {
  self.flush_text(frame, None)
  self.close_implicit_member(frame)
  frame.has_content = true
  self.emit(StartMember(target.name), span)
  if is_empty {
    self.emit(EndMember, span)
  } else {
    frame.open = Explicit(target)
  }
}

///|
/// Read the start tag of an object element.
fn XamlTextReader::start_object(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  let type_ = self.names.type_of(
    start.name.namespace_uri,
    start.name.local_name,
    start.name.span,
  )
  let attributes = []
  let mut has_key = false
  for attribute in start.attributes {
    let target = self.names.attribute(type_, attribute.name)
    if target.name == key_directive {
      has_key = true
    }
    attributes.push((target, attribute))
  }
  if self.frames.last() is Some(parent) {
    let value = {
      type_name: type_.name,
      is_markup_extension: type_.definition is Some(t) &&
      t.is_markup_extension(),
      has_key,
    }
    self.flush_text(
      parent,
      // System.Xaml sees the namespace declarations before the element.
      if start.declarations.is_empty() {
        Some(value)
      } else {
        None
      },
    )
    self.open_content_for_object(parent, value, start.span)
  }
  for declaration in start.declarations {
    self.emit(
      NamespaceDeclaration(
        prefix=declaration.prefix,
        namespace_uri=declaration.namespace_uri,
      ),
      declaration.span,
    )
  }
  self.emit(StartObject(type_.name), start.span)
  let frame = {
    type_,
    open: Nothing,
    has_content: false,
    forced_constructor: false,
  }
  self.frames.push(frame)
  for entry in attributes {
    let (target, attribute) = entry
    if forces_constructor(target) {
      frame.forced_constructor = true
    }
    self.emit(StartMember(target.name), attribute.span)
    self.emit_attribute_value(attribute)
    self.emit(EndMember, attribute.span)
  }
  if is_empty {
    self.end_object(start.span)
  }
}

///|
/// Whether an attribute that sets `target` keeps text from initializing the object, as System.Xaml
/// `XamlScanner` marks members that force the constructor.
fn forces_constructor(target : NamedMember) -> Bool {
  match target.definition {
    Some(definition) =>
      definition.is_event() ||
      !(definition.is_attached() || definition.is_directive())
    None => target.name is Member(..)
  }
}

///|
/// The value of an attribute. Group 4 of the change reads markup extensions here.
fn XamlTextReader::emit_attribute_value(
  self : XamlTextReader,
  attribute : XmlAttribute,
) -> Unit {
  self.emit(Value(String(attribute.value)), attribute.value_span)
}

///|
/// Read an end tag, of a property element or of an object element.
fn XamlTextReader::end_element(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  guard self.frames.last() is Some(frame) else { return }
  self.flush_text(frame, None)
  match frame.open {
    Explicit(_) => {
      self.emit(EndMember, span)
      frame.open = Nothing
    }
    ExplicitItems(_, opened) => {
      self.emit(EndMember, opened)
      self.emit(EndObject, opened)
      self.emit(EndMember, span)
      frame.open = Nothing
    }
    _ => {
      self.close_implicit_member(frame)
      if !frame.has_content &&
        frame.type_.definition is Some(definition) &&
        converts_from_text(definition) &&
        (definition.is_abstract() || definition.default_constructor() is None) {
        // Only text can create the object, so the empty content is its text.
        self.emit_initialization("", { ..span, end: span.start, })
      }
      self.end_object(span)
    }
  }
}

///|
/// End the innermost object element, and the content property that holds it alone.
fn XamlTextReader::end_object(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  self.emit(EndObject, span)
  ignore(self.frames.pop())
  if self.frames.last() is Some(parent) && parent.open is Content(opened) {
    self.emit(EndMember, opened)
    parent.open = Nothing
  }
}

///|
/// Open the member of `frame` that takes an object, if none is open.
fn XamlTextReader::open_content_for_object(
  self : XamlTextReader,
  frame : ObjectFrame,
  value : FirstValue,
  span : @nodes.SourceSpan,
) -> Unit {
  frame.has_content = true
  match frame.open {
    Nothing => self.open_content(frame, value, false, span)
    Explicit(target) =>
      if self.needs_get_object(target, Some(value), false) {
        self.open_items_of_member(span)
        frame.open = ExplicitItems(target, span)
      }
    Contiguous(_) | Content(_) | ContentItems(_) | ExplicitItems(_, _) => ()
  }
}

///|
/// Emit the text since the last tag, which is content of `frame`. `next` is the object element that
/// follows it.
fn XamlTextReader::flush_text(
  self : XamlTextReader,
  frame : ObjectFrame,
  next : FirstValue?,
) -> Unit {
  guard self.text.take() is Some((content, span)) else { return }
  let content = content_text(content)
  if content == "" {
    return
  }
  frame.has_content = true
  match frame.open {
    Nothing => {
      let definition = frame.type_.definition
      let content_member = definition.bind(t => t.content_member())
      let value = {
        type_name: @schema.string_type,
        is_markup_extension: false,
        has_key: false,
      }
      if content_member is Some(target) &&
        self.names.context.member_accepts_string(target) {
        self.open_content_member(frame, target, value, true, span)
      } else if !frame.forced_constructor &&
        definition is Some(t) &&
        converts_from_text(t) {
        self.emit_initialization(content, span)
        return
      } else {
        self.open_content(frame, value, true, span)
      }
    }
    Explicit(target) =>
      // Text for the member's converter is its value. Otherwise System.Xaml has moved past the text
      // when it chooses, so the element that follows decides.
      if !self.member_converts_from_text(target) &&
        self.needs_get_object(target, next, false) {
        self.open_items_of_member(span)
        frame.open = ExplicitItems(target, span)
      }
    Contiguous(_) | Content(_) | ContentItems(_) | ExplicitItems(_, _) => ()
  }
  self.emit(Value(String(content)), span)
  if frame.open is Content(opened) {
    self.emit(EndMember, opened)
    frame.open = Nothing
  }
}

///|
/// The text of an element as its value. Group 4 of the change processes white space here.
fn content_text(text : String) -> String {
  text
}

///|
/// Open the implicit member of `frame` for `value`: the items of a collection or dictionary, else the
/// content property, else `x:_UnknownContent` (System.Xaml `XamlPullParser.P_ElementContent`).
fn XamlTextReader::open_content(
  self : XamlTextReader,
  frame : ObjectFrame,
  value : FirstValue,
  is_text : Bool,
  span : @nodes.SourceSpan,
) -> Unit {
  if frame.type_.definition is Some(definition) {
    if definition.is_collection() || definition.is_dictionary() {
      self.emit(StartMember(items_directive), span)
      frame.open = Contiguous(span)
      return
    }
    if definition.content_member() is Some(target) {
      self.open_content_member(frame, target, value, is_text, span)
      return
    }
  }
  self.emit(StartMember(unknown_content_directive), span)
  frame.open = Contiguous(span)
}

///|
fn XamlTextReader::open_content_member(
  self : XamlTextReader,
  frame : ObjectFrame,
  target : @schema.XamlMember,
  value : FirstValue,
  is_text : Bool,
  span : @nodes.SourceSpan,
) -> Unit {
  self.emit(StartMember(target.member_name()), span)
  if self.needs_get_object(known_member(target), Some(value), is_text) {
    self.open_items_of_member(span)
    frame.open = ContentItems(span)
  } else {
    frame.open = Content(span)
  }
}

///|
/// Get the collection that the open member holds and open its items.
fn XamlTextReader::open_items_of_member(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  self.emit(GetObject, span)
  self.emit(StartMember(items_directive), span)
}

///|
/// Close an implicit member, which ends at a property element and at the end of its object.
fn XamlTextReader::close_implicit_member(
  self : XamlTextReader,
  frame : ObjectFrame,
) -> Unit {
  match frame.open {
    Contiguous(opened) | Content(opened) => self.emit(EndMember, opened)
    ContentItems(opened) => {
      self.emit(EndMember, opened)
      self.emit(EndObject, opened)
      self.emit(EndMember, opened)
    }
    Nothing | Explicit(_) | ExplicitItems(_, _) => return
  }
  frame.open = Nothing
}

///|
fn XamlTextReader::emit_initialization(
  self : XamlTextReader,
  text : String,
  span : @nodes.SourceSpan,
) -> Unit {
  self.emit(StartMember(initialization_directive), span)
  self.emit(Value(String(text)), span)
  self.emit(EndMember, span)
}

///|
/// Whether the content of the collection member `target` is added to the collection that the member
/// holds, instead of assigned (System.Xaml `LogicStream_CheckForStartGetCollectionFromMember`).
/// `value` is the first value, or `None` when its type is not known, and `is_text` whether it is text.
fn XamlTextReader::needs_get_object(
  self : XamlTextReader,
  target : NamedMember,
  value : FirstValue?,
  is_text : Bool,
) -> Bool {
  let context = self.names.context
  guard target.definition is Some(definition) &&
    !definition.is_directive() &&
    definition.value_type is Some(value_type) &&
    context.get_type(value_type) is Some(collection) &&
    (collection.is_collection() || collection.is_dictionary()) else {
    return false
  }
  if definition.setter() is None {
    return true
  }
  if is_text && converts_from_text(collection) {
    return false
  }
  guard value is Some(value) else { return false }
  // A markup extension can give a collection, except `x:Array`, and an object with a key is an entry.
  !context.is_assignable(value.type_name, value_type) &&
  (
    !value.is_markup_extension ||
    value.has_key ||
    value.type_name == @schema.array_extension_type
  )
}

///|
/// Whether text is converted for the member `target` itself, not for its items.
fn XamlTextReader::member_converts_from_text(
  self : XamlTextReader,
  target : NamedMember,
) -> Bool {
  guard target.definition is Some(definition) else { return false }
  let context = self.names.context
  context.member_type_converter(definition) is Some(_) ||
  (
    definition.value_type.bind(t => context.get_type(t)) is Some(t) &&
    converts_from_text(t)
  )
}

///|
/// Whether text can create a value of `definition`: with its type converter, which an enumeration has
/// too, or with its parse function.
fn converts_from_text(definition : @schema.XamlType) -> Bool {
  definition.type_converter() is Some(_) ||
  definition.parse_function() is Some(_)
}

///|
fn language_directive(name : String) -> @nodes.XamlMemberName {
  Directive(namespace_uri=@nodes.xaml_language_namespace, name~)
}

///|
let items_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_items,
)

///|
let initialization_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_initialization,
)

///|
let unknown_content_directive : @nodes.XamlMemberName = language_directive(
  "_UnknownContent",
)

///|
let key_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_key,
)

///|
fn PendingText::add(
  self : PendingText,
  content : String,
  span : @nodes.SourceSpan,
) -> Unit {
  self.content.write_string(content)
  self.span = match self.span {
    Some(first) => Some({ start: first.start, end: span.end, })
    None => Some(span)
  }
}

///|
/// The pending text with its range, which is no longer pending.
fn PendingText::take(self : PendingText) -> (String, @nodes.SourceSpan)? {
  guard self.span is Some(span) else { return None }
  let content = self.content.to_string()
  self.content.reset()
  self.span = None
  Some((content, span))
}
