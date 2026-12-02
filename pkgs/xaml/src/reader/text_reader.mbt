///|
/// A pull reader of the nodes of a XAML document, in the style of System.Xaml `XamlXmlReader`.
///
/// It reads the document as `read` asks for nodes. At the first XML or XAML error `read` returns false
/// and `diagnostics` holds the error. Unknown types, members and directives are not errors: they are
/// nodes that keep their names.
pub struct XamlTextReader {
  priv xml : XmlSource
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
  type_ : NamedType
  mut open : OpenMember
  /// Whether the element has a property element or content. Attributes are neither.
  mut has_content : Bool
  /// Whether a member is set that text cannot replace, so that the object needs its constructor.
  mut forced_constructor : Bool
  /// The queue that the nodes of the element go to.
  sink : NodeQueue
  /// The instancing attributes, held back while a construction directive element can come before
  /// them, with the `x:Key` elements that stay behind them.
  held : NodeQueue
  /// Where nodes go now: `sink` or `held`.
  mut route : NodeQueue
  /// Whether a construction directive element moved ahead of the attributes.
  mut moved : Bool
  /// Whether `xml:space` is `preserve`, here or on the nearest ancestor that sets it.
  preserves_space : Bool
  /// Whether the last object in the open member trims the white space around it. `None` when no object
  /// came before.
  mut previous_trims : Bool?
}

///|
/// The member of an object element that is open. The spans are those of the content that opened an
/// implicit member.
priv enum OpenMember {
  Nothing
  /// `x:_Items`, which holds all content up to a property element or the end.
  Items(@nodes.SourceSpan)
  /// `x:_UnknownContent`, which holds as much.
  UnknownContent(@nodes.SourceSpan)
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
/// A reader of the XAML document `text` that resolves names with `schema_context`. The namespaces
/// `clr-namespace:N` and `clr-namespace:N;assembly=` are in the scope `local_scope`, the scope of the
/// application that reads the document. Without one they resolve to nothing. An object element in
/// `max_depth` others is an error, and so is a markup extension in `max_extension_depth` others of one
/// attribute value.
pub fn XamlTextReader::new(
  text : String,
  schema_context : @schema.SchemaContext,
  local_scope? : String,
  max_depth~ : Int32 = 512,
  max_extension_depth~ : Int32 = 128,
) -> XamlTextReader {
  let xml = XmlSource::new(text)
  {
    xml,
    names: { context: schema_context, local_scope, xml, },
    max_depth,
    max_extension_depth,
    frames: [],
    text: { content: StringBuilder(), span: None, },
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
  } else if name != key_directive {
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
  let name = start.name
  if is_dotted(name) {
    self.start_property_element(start, is_empty)
  } else if self.names.context.directive(name.namespace_uri, name.local_name)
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
  let found = self.names.dotted_member(
    frame.type_,
    start.name,
    start.name.namespace_uri,
  )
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
  self.flush_text(frame, MemberTag)
  self.close_implicit_member(frame)
  frame.has_content = true
  // The text before the element did not need the constructor yet.
  if target.name is Member(..) {
    frame.forced_constructor = true
  }
  self.start_member(frame, target.name, span)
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
  if self.frames.length() >= self.max_depth {
    raise read_error(
      "depth-limit",
      "the element \{start.name.qualified()} exceeds the nesting limit of \{self.max_depth} object elements",
      start.span,
    )
  }
  // `x:TypeArguments` is part of the type name, not a member.
  let type_argument_index = start.attributes.search_by(attribute => {
    is_type_arguments(attribute.name)
  })
  let type_arguments = match type_argument_index {
    Some(index) => self.names.type_arguments(start.attributes.remove(index))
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
  if self.frames.last() is Some(parent) {
    let value = {
      type_name: type_.name,
      is_markup_extension: type_.definition is Some(t) &&
      t.is_markup_extension(),
      has_key: attributes.iter().any(entry => entry.0.name == key_directive),
    }
    self.flush_text(
      parent,
      ObjectTag({
        value,
        is_empty,
        has_declarations: !start.declarations.is_empty(),
        trims: type_.trims(),
      }),
    )
    self.open_content_for_object(parent, value, start.span)
  }
  for declaration in start.declarations {
    self.emit(
      NamespaceDeclaration(
        prefix=declaration.prefix,
        namespace_uri=self.names.declared_namespace(declaration.namespace_uri),
      ),
      declaration.span,
    )
  }
  self.emit(StartObject(type_.name), start.span)
  let sink = self.route()
  let frame = {
    type_,
    open: Nothing,
    has_content: false,
    forced_constructor: false,
    sink,
    held: NodeQueue::new(),
    route: sink,
    moved: false,
    preserves_space: self.preserves_space(start),
    previous_trims: None,
  }
  self.frames.push(frame)
  for entry in attributes {
    let (target, attribute, value) = entry
    if forces_constructor(target) && !is_name_alias(type_, target) {
      frame.forced_constructor = true
    }
    if target.name != key_directive && !is_construction_directive(target.name) {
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
    None => self.frames.last() is Some(parent) && parent.preserves_space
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
  let construction = []
  let directives = []
  let names = []
  let others = []
  for attribute in start.attributes {
    let target = self.names.attribute(type_, attribute.name)
    let group = if is_construction_directive(target.name) {
      construction
    } else if target.definition is Some(definition) && definition.is_directive() {
      directives
    } else if is_name_alias(type_, target) {
      names
    } else {
      others
    }
    group.push((target, attribute))
  }
  construction + directives + names + others
}

///|
/// Whether `target` is the member of `type_` that stands for `x:Name`.
fn is_name_alias(type_ : NamedType, target : NamedMember) -> Bool {
  type_.definition is Some(definition) &&
  definition.aliased_member(Name) is Some(found) &&
  found.member_name() == target.name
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
/// Read an end tag, of a property element or of an object element.
fn XamlTextReader::end_element(
  self : XamlTextReader,
  span : @nodes.SourceSpan,
) -> Unit {
  guard self.frames.last() is Some(frame) else { return }
  self.flush_text(frame, EndTag)
  match frame.open {
    Explicit(_) => {
      self.emit(EndMember, span)
      frame.close_member()
    }
    ExplicitItems(_, opened) => {
      self.emit(EndMember, opened)
      self.emit(EndObject, opened)
      self.emit(EndMember, span)
      frame.close_member()
    }
    _ => {
      self.close_implicit_member(frame)
      if !frame.has_content &&
        frame.type_.definition is Some(definition) &&
        converts_from_text(definition) &&
        (definition.is_abstract() || definition.default_constructor() is None) {
        // Only text can create the object, so the empty content is its text.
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
  if parent.open is Content(opened) {
    self.emit(EndMember, opened)
    parent.close_member()
  } else {
    parent.previous_trims = Some(frame.type_.trims())
  }
}

///|
/// Forget the open member, which has its end node.
fn ObjectFrame::close_member(self : ObjectFrame) -> Unit {
  self.open = Nothing
  self.previous_trims = None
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
    Items(_)
    | UnknownContent(_)
    | Content(_)
    | ContentItems(_)
    | ExplicitItems(_, _) => ()
  }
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
  guard self.content_text(frame, text, next) is Some(content) else {
    // `XamlScanner` reports preserved white space, so the element is not empty.
    if frame.preserves_space {
      frame.has_content = true
    }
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
        self.add_initialization(frame, content, span)
        return
      } else {
        self.open_content(frame, value, true, span)
      }
    }
    Explicit(target) =>
      // Text for the member's converter is its value. Otherwise System.Xaml has moved past the text
      // when it chooses, so the element that follows decides.
      if !self.member_converts_from_text(target) &&
        self.needs_get_object(
          target,
          next.visible_object().map(next => next.value),
          false,
        ) {
        self.open_items_of_member(span)
        frame.open = ExplicitItems(target, span)
      }
    Items(_)
    | UnknownContent(_)
    | Content(_)
    | ContentItems(_)
    | ExplicitItems(_, _) => ()
  }
  self.emit(Value(String(content)), span)
  if frame.open is Content(opened) {
    self.emit(EndMember, opened)
    frame.close_member()
  }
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
      self.start_member(frame, items_directive, span)
      frame.open = Items(span)
      return
    }
    if definition.content_member() is Some(target) {
      self.open_content_member(frame, target, value, is_text, span)
      return
    }
  }
  self.start_member(frame, unknown_content_directive, span)
  frame.open = UnknownContent(span)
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
  self.start_member(frame, target.member_name(), span)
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
    Items(opened) | UnknownContent(opened) | Content(opened) =>
      self.emit(EndMember, opened)
    ContentItems(opened) => {
      self.emit(EndMember, opened)
      self.emit(EndObject, opened)
      self.emit(EndMember, opened)
    }
    Nothing | Explicit(_) | ExplicitItems(_, _) => return
  }
  frame.close_member()
}

///|
fn XamlTextReader::add_initialization(
  self : XamlTextReader,
  frame : ObjectFrame,
  text : String,
  span : @nodes.SourceSpan,
) -> Unit {
  self.start_member(frame, initialization_directive, span)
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
  @schema.directive_unknown_content,
)

///|
let positional_parameters_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_positional_parameters,
)

///|
let key_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_key,
)

///|
/// Whether `name` is a directive that says how to construct its object.
fn is_construction_directive(name : @nodes.XamlMemberName) -> Bool {
  guard name is Directive(namespace_uri~, name~) else { return false }
  if namespace_uri == @nodes.xaml_language_namespace {
    name == @schema.directive_initialization ||
    name == @schema.directive_positional_parameters ||
    name == @schema.directive_arguments ||
    name == "FactoryMethod" ||
    name == "TypeArguments"
  } else {
    namespace_uri == @schema.xml_namespace && name == "base"
  }
}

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
