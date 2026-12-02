// The object writer: it creates the objects that a node stream describes while the nodes arrive (design
// D16).

///|
/// A writer of a XAML node stream that creates the objects that the stream describes, in the style of
/// System.Xaml `XamlObjectWriter`.
///
/// It works while the nodes arrive: constructors, setters and converters run in the order of the stream,
/// and what they did stays when a later node fails. `result` gives the root object after a successful
/// `close`. Once the writer has reported an error, it has no result and every later call reports the same
/// error.
pub struct XamlObjectWriter {
  priv types : TypeLookup
  priv validator : @nodes.NodeStreamValidator
  /// The open objects, the root first.
  priv objects : Array[ObjectFrame]
  /// The namespaces for the next object, once a declaration came before it.
  priv mut declared : Namespaces?
  priv mut span : @nodes.SourceSpan?
  priv mut error : @nodes.XamlWriteError?
  priv mut result : @nodes.XamlValue?
  priv mut closed : Bool
}

///|
/// A writer that creates objects with the types of `schema_context`.
pub fn XamlObjectWriter::new(
  schema_context : @schema.SchemaContext,
) -> XamlObjectWriter {
  let types = TypeLookup::{ context: schema_context, closed: Map([]), }
  {
    types,
    validator: @nodes.NodeStreamValidator::new(member_rule=name => {
      types.member_rule(name)
    }),
    objects: [],
    declared: None,
    span: None,
    error: None,
    result: None,
    closed: false,
  }
}

///|
/// The root object once `close` has succeeded, else `None`. It is `Null` when the document stands for
/// null.
pub fn XamlObjectWriter::result(self : XamlObjectWriter) -> @nodes.XamlValue? {
  if self.closed && self.error is None {
    self.result
  } else {
    None
  }
}

///|
pub impl @nodes.XamlWriter for XamlObjectWriter with fn set_source_span(
  self,
  span,
) {
  self.span = span
  self.validator.set_source_span(span)
}

///|
pub impl @nodes.XamlWriter for XamlObjectWriter with fn write_node(self, node) {
  if self.error is Some(error) {
    raise error
  }
  self.add(node) catch {
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error => {
      self.error = Some(error)
      raise error
    }
  }
}

///|
/// Complete the open members and objects, innermost first, as System.Xaml `XamlObjectWriter.Dispose` does.
pub impl @nodes.XamlWriter for XamlObjectWriter with fn close(self) {
  for node in self.validator.closing_nodes() {
    @nodes.XamlWriter::write_node(self, node)
  }
  if self.error is Some(error) {
    raise error
  }
  self.validator.finish() catch {
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error => {
      self.error = Some(error)
      raise error
    }
  }
  self.closed = true
}

///|
/// The validator has checked the balance of the stream, so an end node finds its object or member.
fn XamlObjectWriter::add(
  self : XamlObjectWriter,
  node : @nodes.XamlNode,
) -> Unit raise @nodes.XamlWriteError {
  self.validator.check(node)
  let site = { node, index: self.validator.count() - 1, span: self.span, }
  match node {
    NamespaceDeclaration(prefix~, namespace_uri~) =>
      self.declared = Some(self.next_namespaces().add(prefix, namespace_uri))
    StartObject(name) => {
      let type_ = self.types.resolve_type(name) catch {
        error => raise site.error(unknown_type(name, error))
      }
      self.objects.push(ObjectFrame::new(type_, site, self.next_namespaces()))
      self.declared = None
    }
    GetObject => raise site.error("the object writer does not read members yet")
    StartMember(name) => self.start_member(name, site)
    Value(value) =>
      if self.objects.last() is Some({ open_member: Some(target), .. }) {
        target.value = Some((value, site))
      }
    EndMember =>
      if self.objects.last()
        is Some({ open_member: Some(target), .. } as object) {
        self.end_member(object, target)
        object.open_member = None
      }
    EndObject =>
      if self.objects.last() is Some(object) {
        self.end_object(object)
        ignore(self.objects.pop())
      }
  }
}

///|
/// The namespaces that the next object starts with.
fn XamlObjectWriter::next_namespaces(self : XamlObjectWriter) -> Namespaces {
  match (self.declared, self.objects.last()) {
    (Some(declared), _) => declared
    (None, Some(object)) => object.namespaces
    (None, None) => initial_namespaces
  }
}

///|
fn XamlObjectWriter::start_member(
  self : XamlObjectWriter,
  name : @nodes.XamlMemberName,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  guard self.objects.last() is Some(object) else { return }
  guard self.types.resolve_member(name) is Some(definition) else {
    raise site.error(unknown_member(name))
  }
  if definition.is_directive() &&
    definition.name == @schema.directive_unknown_content {
    raise site.error("\{object.type_.name} has no content property")
  }
  guard !definition.is_directive() && !definition.is_event() else {
    raise site.error("the object writer does not load \{member_text(name)} yet")
  }
  if object.instance is None {
    self.create(object)
  }
  object.open_member = Some({ definition, site, value: None, })
}

///|
fn XamlObjectWriter::end_member(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> Unit raise @nodes.XamlWriteError {
  if target.value is Some((value, site)) {
    let converted = self.convert(object, target.definition, value, site)
    self.set_member(object, target, converted, site)
  }
}

///|
/// Create the object when no member did, and give it to the member that holds it.
fn XamlObjectWriter::end_object(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> Unit raise @nodes.XamlWriteError {
  if object.instance is None {
    self.create(object)
  }
  guard object.instance is Some(value) else { return }
  match self.objects.get(self.objects.length() - 2) {
    None => self.result = Some(value)
    Some(parent) =>
      if parent.open_member is Some(target) {
        self.set_member(parent, target, value, object.start)
      }
  }
}

///|
/// The services of converters and markup extensions at `object`.
fn XamlObjectWriter::services(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> @schema.ServiceContext {
  let names = self.names(object)
  @schema.ServiceContext::for_load(
    self.types.context,
    resolve_prefix=names.namespace_of,
    prefixes=() => {
      ReadOnlyArray::from_array(
        object.namespaces
        .to_array()
        .map(entry => { prefix: entry.0, namespace_uri: entry.1, }),
      )
    },
    resolve_type=text => names.registered_type(text),
  )
}

///|
/// The names of the document where `object` is.
fn XamlObjectWriter::names(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> @syntax.Names {
  let namespaces = object.namespaces
  {
    context: self.types.context,
    local_scope: None,
    namespace_of: prefix => namespaces.get(prefix),
  }
}
