// The XML events that the XAML text reader reads: an adapter over `Milky2018/xml` that resolves
// names in the namespace scope of their element, checks Namespaces in XML 1.0 and gives every error
// the range of the name it is about (design D5).
//
// Comments, processing instructions and the XML declaration are not events here, and CDATA sections
// are text.

///|
/// An `xmlns` attribute. The prefix is `""` for the default namespace, and the namespace is the one that names with
/// the prefix are in.
priv struct XmlDeclaration {
  prefix : String
  namespace_uri : String
  span : @nodes.SourceSpan
}

///|
priv struct XmlAttribute {
  name : XmlName
  value : String
  span : @nodes.SourceSpan
  /// The text between the quotation marks.
  value_span : @nodes.SourceSpan
}

///|
/// A start tag or an empty-element tag.
priv struct XmlStart {
  name : XmlName
  declarations : Array[XmlDeclaration]
  /// The attributes that are not namespace declarations.
  attributes : Array[XmlAttribute]
  span : @nodes.SourceSpan
}

///|
priv enum XmlEvent {
  Start(XmlStart)
  /// An empty-element tag. It has no end event.
  Empty(XmlStart)
  End(@nodes.SourceSpan)
  /// A CDATA section, or the text between two tags, comments, processing instructions and CDATA sections.
  Text(String, @nodes.SourceSpan)
  Eof
}

///|
/// The name and the range of the first attribute in the document, a namespace declaration included.
fn XmlStart::first_attribute(self : XmlStart) -> (String, @nodes.SourceSpan)? {
  let declaration = self.declarations
    .get(0)
    .map(d => {
      (if d.prefix == "" { "xmlns" } else { "xmlns:\{d.prefix}" }, d.span)
    })
  let attribute = self.attributes.get(0).map(a => (a.name.qualified(), a.span))
  match (declaration, attribute) {
    (Some(d), Some(a)) =>
      Some(if d.1.start.offset < a.1.start.offset { d } else { a })
    (Some(found), None) | (None, Some(found)) => Some(found)
    (None, None) => None
  }
}

///|
/// The namespace of a prefix.
priv struct BoundNamespace {
  /// The URI in the document, which decides whether two attributes have one name.
  declared : String
  /// The namespace that names with the prefix are in.
  namespace_uri : String
}

///|
/// The XML events of one document.
priv struct XmlSource {
  document : String
  reader : @xml.Reader
  /// The event after the last one, when it is read already.
  mut ahead : @xml.Event?
  /// The namespace that a declared one is read as.
  read_as : (String) -> String
  /// The namespace of each prefix in scope. The default namespace has the prefix `""`, and no entry
  /// where there is none.
  scope : Map[String, BoundNamespace]
  /// What the declarations of each open element replaced in `scope`.
  replaced : Array[Array[(String, BoundNamespace?)]]
  /// Whether the last event was an empty element, whose declarations are still in scope.
  mut in_empty_element : Bool
}

///|
fn XmlSource::new(
  text : String,
  read_as~ : (String) -> String = uri => uri,
) -> XmlSource {
  let xml = @schema.xml_namespace
  {
    document: text,
    reader: @xml.Reader::from_string(text),
    ahead: None,
    read_as,
    scope: { "xml": { declared: xml, namespace_uri: xml, } },
    replaced: [],
    in_empty_element: false,
  }
}

///|
/// The namespace that `prefix` names for the last event, or `None` when it is not declared. The
/// prefix `""` names the default namespace, which is the empty one without a declaration, as
/// `XmlReader.LookupNamespace` gives it.
fn XmlSource::namespace_of(self : XmlSource, prefix : String) -> String? {
  match self.scope.get(prefix) {
    Some(bound) => Some(bound.namespace_uri)
    None if prefix == "" => Some("")
    None => None
  }
}

///|
fn XmlSource::read(self : XmlSource) -> XmlEvent raise ReadError {
  if self.in_empty_element {
    self.in_empty_element = false
    self.leave_scope()
  }
  for ;; {
    let event = self.next_event()
    let span = span_of(event.span)
    match event.kind {
      Start(element) => return Start(self.enter(element, span))
      Empty(element) => {
        let start = self.enter(element, span)
        self.in_empty_element = true
        return Empty(start)
      }
      End(_) => {
        self.leave_scope()
        return End(span)
      }
      // White space around the root element has no meaning.
      Text(_) | CData(_) if self.replaced.is_empty() => ()
      CData(content) => return Text(content, span)
      Text(content) => return self.whole_text(content, span)
      Comment(_) | PI(..) | Decl(..) => ()
      DocType(_) =>
        raise read_error(
          "xml-doctype", "a XAML document cannot have a document type declaration",
          span,
        )
      Eof => return Eof
    }
  }
}

///|
fn XmlSource::next_event(self : XmlSource) -> @xml.Event raise ReadError {
  if self.ahead is Some(event) {
    self.ahead = None
    return event
  }
  self.reader.read_event() catch {
    At(error~, span~) =>
      raise read_error("xml-malformed", xml_message(error), span_of(span))
  }
}

///|
/// The text that starts with `content`. The parser gives each reference in it as an event of its own.
fn XmlSource::whole_text(
  self : XmlSource,
  content : String,
  span : @nodes.SourceSpan,
) -> XmlEvent raise ReadError {
  let mut event = self.next_event()
  let mut end = span.end
  let content = if event.kind is Text(_) {
    let whole = StringBuilder()
    whole.write_string(content)
    while event.kind is Text(more) {
      whole.write_string(more)
      end = position_of(event.span.end)
      event = self.next_event()
    }
    whole.to_string()
  } else {
    content
  }
  self.ahead = Some(event)
  Text(content, { ..span, end, })
}

///|
/// Resolve the names of `element` and bring its declarations into scope.
fn XmlSource::enter(
  self : XmlSource,
  element : @xml.XmlElement,
  span : @nodes.SourceSpan,
) -> XmlStart raise ReadError {
  let replaced = []
  self.replaced.push(replaced)
  let element_name = split_name(element.name, element_name_span(element, span))
  let declarations = []
  let named = []
  for attribute in element.attributes {
    let name = split_name(attribute.name, span_of(attribute.name_span))
    let prefix = match name {
      { prefix: "", local_name: "xmlns", .. } => ""
      { prefix: "xmlns", local_name, .. } => local_name
      _ => {
        named.push((name, attribute))
        continue
      }
    }
    let declared = attribute.value
    if @syntax.declaration_problem(prefix, declared) is Some(problem) {
      raise read_error("xml-namespace", problem, name.span)
    }
    replaced.push((prefix, self.scope.get(prefix)))
    let namespace_uri = if declared == "" {
      self.scope.remove(prefix)
      ""
    } else {
      let namespace_uri = (self.read_as)(declared)
      self.scope.set(prefix, { declared, namespace_uri, })
      namespace_uri
    }
    declarations.push({ prefix, namespace_uri, span: span_of(attribute.span), })
  }
  let (name, _) = self.resolve(element_name, self.scope.get(""))
  let seen : Map[(String, String), Unit] = Map([])
  let attributes = []
  for pair in named {
    let (name, attribute) = pair
    let (name, declared) = self.resolve(name, None)
    let expanded = (declared, name.local_name)
    if seen.contains(expanded) {
      raise read_error(
        "xml-namespace",
        "the element has two attributes \{quoted(name.local_name)} of the namespace \{quoted(declared)}",
        name.span,
      )
    }
    seen.set(expanded, ())
    attributes.push({
      name,
      value: attribute.value,
      span: span_of(attribute.span),
      value_span: span_of(attribute.value_span),
    })
  }
  { name, declarations, attributes, span, }
}

///|
/// Take the declarations of the innermost element out of scope.
fn XmlSource::leave_scope(self : XmlSource) -> Unit {
  let replaced = self.replaced.pop().unwrap_or([])
  for entry in replaced.rev_iter() {
    match entry {
      (prefix, Some(uri)) => self.scope.set(prefix, uri)
      (prefix, None) => self.scope.remove(prefix)
    }
  }
}

///|
/// `name` with its namespace, which is `unprefixed` for a name without a prefix, and the URI that the document declares
/// for it.
fn XmlSource::resolve(
  self : XmlSource,
  name : XmlName,
  unprefixed : BoundNamespace?,
) -> (XmlName, String) raise ReadError {
  if name.prefix == "" {
    guard unprefixed is Some({ declared, namespace_uri, }) else {
      return (name, "")
    }
    return ({ ..name, namespace_uri, }, declared)
  }
  if name.prefix == "xmlns" {
    raise read_error(
      "xml-namespace",
      "the prefix \"xmlns\" is reserved for namespace declarations",
      name.span,
    )
  }
  guard self.scope.get(name.prefix) is Some({ declared, namespace_uri, }) else {
    raise @syntax.undeclared_prefix(name.prefix, name.span)
  }
  ({ ..name, namespace_uri, }, declared)
}

///|
/// The prefix and the local name of `name`, or an error when it is not a QName.
fn split_name(
  name : String,
  span : @nodes.SourceSpan,
) -> XmlName raise ReadError {
  guard split_qname(name) is Some((prefix, local_name)) else {
    raise read_error(
      "xml-namespace",
      "\{quoted(name)} is not a qualified XML name",
      span,
    )
  }
  { prefix, local_name, namespace_uri: "", span, }
}

///|
fn xml_message(error : @xml.XmlErrorKind) -> String {
  match error {
    UnexpectedEof => "the document ends unexpectedly"
    InvalidSyntax(message) => message
    UnmatchedTag(expected~, found~) =>
      "the end tag </\{found}> does not match the start tag <\{expected}>"
    InvalidAttribute(message) => "invalid attribute: \{message}"
    InvalidEntity(message) => "invalid entity: \{message}"
  }
}

///|
fn span_of(span : @xml.SourceSpan) -> @nodes.SourceSpan {
  { start: position_of(span.start), end: position_of(span.end), }
}

///|
fn position_of(position : @xml.SourcePosition) -> @nodes.SourcePosition {
  { line: position.line, column: position.column, offset: position.offset, }
}

///|
/// The range of the name in the start tag of `element`, which starts right after the `<`.
fn element_name_span(
  element : @xml.XmlElement,
  tag : @nodes.SourceSpan,
) -> @nodes.SourceSpan {
  let start = {
    ..tag.start,
    column: tag.start.column + 1,
    offset: tag.start.offset + 1,
  }
  {
    start,
    end: {
      ..start,
      column: start.column + element.name.char_length(),
      offset: start.offset + element.name.length(),
    },
  }
}
