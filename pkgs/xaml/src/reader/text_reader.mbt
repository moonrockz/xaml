///|
using @syntax {
  is_construction_directive,
  is_escaped,
  is_language_namespace,
  is_markup_extension,
  is_markup_space,
  is_quotation_mark,
  known_member,
  member_text,
  quoted,
  read_error,
  split_qname,
  value_text,
  type Content,
  type FirstValue,
  type NamedMember,
  type NamedType,
  type Names,
  type NextTag,
  type ReadError,
  type TypeLookup,
  type XmlName,
}

///|
/// A pull reader of the nodes of a XAML document, in the style of System.Xaml `XamlXmlReader`.
///
/// It reads the document as `read` asks for nodes. At the first XML or XAML error `read` returns false
/// and `diagnostics` holds the error. Unknown types, members and directives are not errors: they are
/// nodes that keep their names.
pub struct XamlTextReader {
  priv xml : CompatibleXml
  priv names : Names
  /// How many object elements can be open, as System.Xaml `XamlPullParser.MaxXamlNestingDepth`.
  priv max_depth : Int32
  /// How many markup extensions can be open, as System.Xaml `MePullParser.MaxMarkupExtensionDepth`.
  priv max_extension_depth : Int32
  /// The object elements that are open, the innermost last.
  priv frames : Array[ObjectFrame]
  priv text : PendingText
  priv pool : NodePool
  /// The nodes to read next.
  priv ready : NodeQueue
  priv mut current : (@nodes.XamlNode, @nodes.SourceSpan)?
  priv mut finished : Bool
  priv mut diagnostics : ReadOnlyArray[@nodes.Diagnostic]
}

///|
/// An open object element.
priv struct ObjectFrame {
  content : Content
  /// The range of the content that opened the implicit member that is open, or the get object in the
  /// open property element.
  mut opened : @nodes.SourceSpan
  /// Whether the element has a property element or content. Attributes are neither.
  mut has_content : Bool
  /// The queue that the nodes of the element go to.
  sink : NodeQueue
  /// The instancing attributes, held back while a construction directive element can come before
  /// them, with the `x:Key` elements that stay behind them.
  held : NodeQueue
  /// Where nodes go now: `sink` or `held`.
  mut route : NodeQueue
  /// Whether a construction directive element moved ahead of the attributes.
  mut moved : Bool
}

///|
/// The text since the last tag.
priv struct PendingText {
  content : StringBuilder
  /// Whether the text is only white space.
  mut is_space : Bool
  mut span : @nodes.SourceSpan?
}

///|
/// A reader of the XAML document `text` that resolves names with `schema_context`. The namespaces
/// `clr-namespace:N` and `clr-namespace:N;assembly=` are in the scope `local_scope`, the scope of the
/// application that reads the document. Without one they resolve to nothing. An object element in
/// `max_depth` others is an error, and so is a markup extension in `max_extension_depth` others of one
/// attribute value.
///
/// `understood_namespaces` are namespaces that the application understands although the schema context may register
/// nothing in them, as `knownNamespaces` of WPF `XmlCompatibilityReader`.
pub fn XamlTextReader::new(
  text : String,
  schema_context : @schema.SchemaContext,
  local_scope? : String,
  max_depth~ : Int32 = 512,
  max_extension_depth~ : Int32 = 128,
  understood_namespaces~ : ReadOnlyArray[String] = [],
) -> XamlTextReader {
  let namespaces = NamespaceMap::new(
    schema_context, local_scope, understood_namespaces,
  )
  let xml = CompatibleXml::new(text, namespaces)
  {
    xml,
    names: {
      types: TypeLookup::new(schema_context),
      local_scope,
      namespace_of: prefix => xml.namespace_of(prefix),
    },
    max_depth,
    max_extension_depth,
    frames: [],
    text: { content: StringBuilder(), is_space: true, span: None, },
    pool: NodePool::new(),
    ready: NodeQueue::new(),
    current: None,
    finished: false,
    diagnostics: [],
  }
}

///|
pub impl @nodes.XamlReader for XamlTextReader with fn read(self) {
  while self.ready.is_empty() && !self.finished {
    self.read_event() catch {
      ReadError(diagnostic) => {
        self.diagnostics = [diagnostic]
        self.finished = true
      }
    }
  }
  self.current = self.pool.pop(self.ready)
  self.current is Some(_)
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
pub extend XamlTextReader with @nodes.XamlReader::{
  read,
  node,
  diagnostics,
  source_span,
}

///|
/// The queue that nodes go to now.
fn XamlTextReader::route(self : XamlTextReader) -> NodeQueue {
  match self.frames.last() {
    Some(frame) => frame.route
    None => self.ready
  }
}

///|
fn XamlTextReader::emit(
  self : XamlTextReader,
  node : @nodes.XamlNode,
  span : @nodes.SourceSpan,
) -> Unit {
  self.pool.push(self.route(), (node, span))
}

///|
/// Start a member in the body of `frame`. The first instancing member releases the attributes that are
/// held back. Before it, construction directives move ahead of them, and so does an `x:Key` that
/// follows a construction directive (System.Xaml `NodeStreamSorter`).
fn XamlTextReader::start_member(
  self : XamlTextReader,
  frame : ObjectFrame,
  name : @nodes.XamlMemberName,
  span : @nodes.SourceSpan,
) -> Unit {
  if is_construction_directive(name) {
    frame.route = frame.sink
    frame.moved = true
  } else if name != @syntax.key_directive {
    self.release_attributes(frame)
  } else if !frame.moved && !frame.held.is_empty() {
    frame.route = frame.held
  }
  self.emit(StartMember(name), span)
}

///|
/// Put the attributes of `frame` that are held back behind the nodes that moved ahead of them.
fn XamlTextReader::release_attributes(
  self : XamlTextReader,
  frame : ObjectFrame,
) -> Unit {
  self.pool.append(frame.sink, frame.held)
  frame.route = frame.sink
}

///|
/// Read the next XML event. Every name is resolved before a node of the event is emitted.
fn XamlTextReader::read_event(self : XamlTextReader) -> Unit raise ReadError {
  match self.xml.read() {
    Start(start) => self.start_element(start, false)
    Empty(start) => self.start_element(start, true)
    End(span) => self.end_element(span)
    Text(content, span) => {
      let is_preserved = self.frames.last() is Some(frame) &&
        frame.content.preserves_space
      self.text.add(content, span, is_preserved~)
    }
    Eof => self.finished = true
  }
}

///|
fn XamlTextReader::start_element(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  let name = start.name
  if name.is_dotted() {
    self.start_property_element(start, is_empty)
  } else if self.names.types.context.directive(
      name.namespace_uri,
      name.local_name,
    )
    is Some(directive) {
    self.start_directive_element(directive, start, is_empty)
  } else if name.local_name == "XData" &&
    is_language_namespace(name.namespace_uri) {
    raise read_error(
      "unsupported-xdata",
      "the data island \{name.qualified()} is not supported",
      name.span,
    )
  } else {
    self.start_object(start, is_empty)
  }
}

///|
/// Read the start tag of a directive in element form, such as `<x:Arguments>`.
fn XamlTextReader::start_directive_element(
  self : XamlTextReader,
  directive : @schema.XamlMember,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  if !directive.allowed_locations.element {
    raise read_error(
      "misplaced-directive",
      "the directive \{start.name.qualified()} cannot be an element",
      start.span,
    )
  }
  let frame = self.parent_of_member(start)
  self.start_member_element(
    frame,
    known_member(directive),
    start.span,
    is_empty,
  )
}

///|
/// Read the start tag of a property element such as `<Button.Content>`.
fn XamlTextReader::start_property_element(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  let frame = self.parent_of_member(start)
  let found = self.names.dotted_member(frame.content.type_, start.name)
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
  if frame.content.open is (Explicit(outer) | ExplicitItems(outer)) {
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
  self.flush_text(frame, MemberTag)
  self.close_implicit_member(frame)
  frame.has_content = true
  frame.content.open_element(target)
  self.start_member(frame, target.name, span)
  if is_empty {
    self.emit(EndMember, span)
    frame.content.close_member()
  }
}

///|
/// Read the start tag of an object element.
fn XamlTextReader::start_object(
  self : XamlTextReader,
  start : XmlStart,
  is_empty : Bool,
) -> Unit raise ReadError {
  if self.frames.length() >= self.max_depth {
    raise read_error(
      "depth-limit",
      "the element \{start.name.qualified()} exceeds the nesting limit of \{self.max_depth} object elements",
      start.span,
    )
  }
  // `x:TypeArguments` is part of the type name, not a member.
  let type_argument_index = start.attributes.search_by(attribute => {
    attribute.name.is_type_arguments()
  })
  let type_arguments = match type_argument_index {
    Some(index) => {
      let attribute = start.attributes.remove(index)
      if start.attributes
        .iter()
        .find_first(other => other.name.is_type_arguments())
        is Some(second) {
        // The two XAML language namespaces are one, and nothing else can report the second list.
        raise read_error(
          "malformed-type-arguments",
          "\{attribute.name.qualified()} and \{second.name.qualified()} are the same directive",
          second.span,
        )
      }
      self.names.type_arguments(attribute.name, attribute.value, attribute.span)
    }
    None => []
  }
  let type_ = self.names.type_of(
    start.name.namespace_uri,
    start.name.local_name,
    type_arguments,
    start.name.span,
  )
  let attributes = self
    .attributes_in_order(type_, start)
    .map(entry => (entry.0, entry.1, self.attribute_value(entry.1)))
  // The prefix `xml` is bound in every document, and no writer can declare it.
  let declarations = start.declarations.filter(d => d.prefix != "xml")
  if self.frames.last() is Some(parent) {
    let value : FirstValue = {
      type_name: type_.name,
      is_markup_extension: type_.definition is Some(t) &&
      t.is_markup_extension(),
      has_key: attributes
      .iter()
      .any(entry => entry.0.name == @syntax.key_directive),
    }
    self.flush_text(
      parent,
      ObjectTag({
        value,
        is_empty,
        has_declarations: !declarations.is_empty(),
        trims: type_.trims(),
      }),
    )
    parent.has_content = true
    let opening = parent.content.open_for_object(self.names.types, value)
    self.open_implicit(parent, opening, start.span)
  }
  for declaration in declarations {
    self.emit(
      NamespaceDeclaration(
        prefix=declaration.prefix,
        namespace_uri=declaration.namespace_uri,
      ),
      declaration.span,
    )
  }
  self.emit(StartObject(type_.name), start.span)
  let sink = self.route()
  let frame = {
    content: Content::new(
      type_,
      forced_constructor=attributes
        .iter()
        .any(entry => type_.is_forced_by(entry.0)),
      preserves_space=self.preserves_space(start),
    ),
    opened: start.span,
    has_content: false,
    sink,
    held: NodeQueue::new(),
    route: sink,
    moved: false,
  }
  self.frames.push(frame)
  for entry in attributes {
    let (target, attribute, value) = entry
    if target.name != @syntax.key_directive &&
      !is_construction_directive(target.name) {
      frame.route = frame.held
    }
    self.emit(StartMember(target.name), attribute.span)
    self.pool.append(self.route(), value)
    self.emit(EndMember, attribute.span)
  }
  if is_empty {
    self.end_object(start.span)
  }
}

///|
/// Whether white space is preserved in the element `start`: its own `xml:space` decides, else that of the
/// element around it. Every value but `preserve` is the default, as in System.Xaml `XamlScanner`.
fn XamlTextReader::preserves_space(
  self : XamlTextReader,
  start : XmlStart,
) -> Bool {
  let own = start.attributes
    .iter()
    .find_first(attribute => {
      attribute.name.namespace_uri == @schema.xml_namespace &&
      attribute.name.local_name == "space"
    })
  match own {
    Some(attribute) => attribute.value == "preserve"
    None => self.frames.last() is Some(parent) && parent.content.preserves_space
  }
}

///|
/// The attributes of `start`, an element of type `type_`, with the members they set: construction
/// directives first, then other directives, the `x:Name` alias and the rest, each in document order
/// (System.Xaml `XamlScanner.PostprocessAttributes`).
fn XamlTextReader::attributes_in_order(
  self : XamlTextReader,
  type_ : NamedType,
  start : XmlStart,
) -> Array[(NamedMember, XmlAttribute)] raise ReadError {
  let attributes = start.attributes.mapi((index, attribute) => {
    let target = self.names.attribute(type_, attribute.name)
    ((type_.attribute_group(target), index), target, attribute)
  })
  attributes.sort_by_key(entry => entry.0)
  attributes.map(entry => (entry.1, entry.2))
}

///|
/// Read an end tag, of a property element or of an object element.
fn XamlTextReader::end_element(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  guard self.frames.last() is Some(frame) else { return }
  self.flush_text(frame, EndTag)
  let content = frame.content
  match content.open {
    Explicit(_) => {
      self.emit(EndMember, span)
      content.close_member()
    }
    ExplicitItems(_) => {
      self.emit(EndMember, frame.opened)
      self.emit(EndObject, frame.opened)
      self.emit(EndMember, span)
      content.close_member()
    }
    _ => {
      self.close_implicit_member(frame)
      if !frame.has_content && content.type_.needs_initialization() {
        self.add_initialization(frame, "", { ..span, end: span.start, })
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
  guard self.frames.last() is Some(frame) else { return }
  self.release_attributes(frame)
  self.emit(EndObject, span)
  ignore(self.frames.pop())
  guard self.frames.last() is Some(parent) else { return }
  if parent.content.open is Content {
    self.emit(EndMember, parent.opened)
  }
  parent.content.end_object(trims=frame.content.type_.trims())
}

///|
/// Start the implicit member that content at `span` opens in `frame`.
fn XamlTextReader::open_implicit(
  self : XamlTextReader,
  frame : ObjectFrame,
  opening : @syntax.Opening,
  span : @nodes.SourceSpan,
) -> Unit {
  match opening {
    InOpenMember => return
    OpensItems => self.start_member(frame, @syntax.items_directive, span)
    OpensUnknownContent =>
      self.start_member(frame, @syntax.unknown_content_directive, span)
    OpensContent(target) => self.start_member(frame, target.member_name(), span)
    OpensContentItems(target) => {
      self.start_member(frame, target.member_name(), span)
      self.open_items_of_member(span)
    }
    OpensItemsOfMember => self.open_items_of_member(span)
    OpensInitialization =>
      self.start_member(frame, @syntax.initialization_directive, span)
  }
  frame.opened = span
}

///|
/// Emit the text since the last tag, which is in `frame`, when it is content. `next` is the tag that
/// follows it.
fn XamlTextReader::flush_text(
  self : XamlTextReader,
  frame : ObjectFrame,
  next : NextTag,
) -> Unit {
  guard self.text.take() is Some((text, span)) && text != "" else { return }
  let types = self.names.types
  guard frame.content.text(types, text, next) is Some(content) else {
    // `XamlScanner` reports preserved white space, so the element is not empty.
    if frame.content.preserves_space {
      frame.has_content = true
    }
    return
  }
  frame.has_content = true
  let opening = frame.content.open_for_text(types, next)
  self.open_implicit(frame, opening, span)
  self.emit(Value(String(content)), span)
  if opening is OpensInitialization {
    self.emit(EndMember, span)
  } else if frame.content.open is Content {
    self.emit(EndMember, frame.opened)
    frame.content.close_member()
  }
}

///|
/// Get the collection that the open member holds and open its items.
fn XamlTextReader::open_items_of_member(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  self.emit(GetObject, span)
  self.emit(StartMember(@syntax.items_directive), span)
}

///|
/// Close an implicit member, which ends at a property element and at the end of its object.
fn XamlTextReader::close_implicit_member(
  self : XamlTextReader,
  frame : ObjectFrame,
) -> Unit {
  match frame.content.open {
    Items | UnknownContent | Content => self.emit(EndMember, frame.opened)
    ContentItems => {
      self.emit(EndMember, frame.opened)
      self.emit(EndObject, frame.opened)
      self.emit(EndMember, frame.opened)
    }
    Nothing | Explicit(_) | ExplicitItems(_) => return
  }
  frame.content.close_member()
}

///|
fn XamlTextReader::add_initialization(
  self : XamlTextReader,
  frame : ObjectFrame,
  text : String,
  span : @nodes.SourceSpan,
) -> Unit {
  self.start_member(frame, @syntax.initialization_directive, span)
  self.emit(Value(String(text)), span)
  self.emit(EndMember, span)
}

///|
/// Add a piece of text. Unless white space is preserved, a piece that is only white space is nothing beside another
/// piece (System.Xaml `XamlText.Paste`).
fn PendingText::add(
  self : PendingText,
  content : String,
  span : @nodes.SourceSpan,
  is_preserved~ : Bool,
) -> Unit {
  let is_space = @syntax.is_space(content)
  if !is_preserved && self.span is Some(_) {
    if is_space {
      return
    }
    if self.is_space {
      ignore(self.take())
    }
  }
  self.is_space = self.is_space && is_space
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
  self.is_space = true
  self.span = None
  Some((content, span))
}
