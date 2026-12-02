// The XML events that the XAML text reader reads: an adapter over `Milky2018/xml` that resolves
// names in the namespace scope of their element, checks Namespaces in XML 1.0 and gives every error
// the range of the name it is about (design D5).
//
// Comments, processing instructions and the XML declaration are not events here, and CDATA sections
// are text.

///|
/// The namespace of the `xmlns` prefix, which no document may bind.
const XmlnsNamespace = "http://www.w3.org/2000/xmlns/"

///|
/// Reading cannot go on.
priv suberror ReadError {
  ReadError(@nodes.Diagnostic)
}

///|
/// The name of an element or an attribute. `prefix` and `namespace_uri` are `""` for none.
priv struct XmlName {
  prefix : String
  local_name : String
  namespace_uri : String
  span : @nodes.SourceSpan
}

///|
/// An `xmlns` attribute. The prefix is `""` for the default namespace.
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
  Text(String, @nodes.SourceSpan)
  Eof
}

///|
/// The name as the document writes it.
fn XmlName::qualified(self : XmlName) -> String {
  if self.prefix == "" {
    self.local_name
  } else {
    "\{self.prefix}:\{self.local_name}"
  }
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
/// The XML events of one document.
priv struct XmlSource {
  document : String
  reader : @xml.Reader
  /// The namespace of each prefix in scope. The default namespace has the prefix `""`, and no entry
  /// where there is none.
  scope : Map[String, String]
  /// What the declarations of each open element replaced in `scope`.
  replaced : Array[Array[(String, String?)]]
  /// Whether the last event was an empty element, whose declarations are still in scope.
  mut in_empty_element : Bool
}

///|
fn XmlSource::new(text : String) -> XmlSource {
  {
    document: text,
    reader: @xml.Reader::from_string(text),
    scope: { "xml": @schema.xml_namespace },
    replaced: [],
    in_empty_element: false,
  }
}

///|
/// The namespace that `prefix` names for the last event, or `None` when it is not declared. The
/// prefix `""` names the default namespace.
fn XmlSource::namespace_of(self : XmlSource, prefix : String) -> String? {
  self.scope.get(prefix)
}

///|
fn XmlSource::read(self : XmlSource) -> XmlEvent raise ReadError {
  if self.in_empty_element {
    self.in_empty_element = false
    self.leave_scope()
  }
  for ;; {
    let event = self.reader.read_event() catch {
      At(error~, span~) =>
        raise read_error("xml-malformed", xml_message(error), span_of(span))
    }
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
      Text(content) | CData(content) =>
        if !self.replaced.is_empty() {
          return Text(content, span)
        }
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
    let namespace_uri = attribute.value
    check_declaration(prefix, namespace_uri, name.span)
    replaced.push((prefix, self.scope.get(prefix)))
    if namespace_uri == "" {
      self.scope.remove(prefix)
    } else {
      self.scope.set(prefix, namespace_uri)
    }
    declarations.push({ prefix, namespace_uri, span: span_of(attribute.span), })
  }
  let name = self.resolve(element_name, self.scope.get_or_default("", ""))
  let seen : Map[(String, String), Unit] = Map([])
  let attributes = []
  for pair in named {
    let (name, attribute) = pair
    let name = self.resolve(name, "")
    let expanded = (name.namespace_uri, name.local_name)
    if seen.contains(expanded) {
      raise read_error(
        "xml-namespace",
        "the element has two attributes \{quoted(name.local_name)} of the namespace \{quoted(name.namespace_uri)}",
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
/// `name` with its namespace, which is `unprefixed` for a name without a prefix.
fn XmlSource::resolve(
  self : XmlSource,
  name : XmlName,
  unprefixed : String,
) -> XmlName raise ReadError {
  if name.prefix == "" {
    return { ..name, namespace_uri: unprefixed, }
  }
  if name.prefix == "xmlns" {
    raise read_error(
      "xml-namespace",
      "the prefix \"xmlns\" is reserved for namespace declarations",
      name.span,
    )
  }
  guard self.scope.get(name.prefix) is Some(namespace_uri) else {
    raise undeclared_prefix(name.prefix, name.span)
  }
  { ..name, namespace_uri, }
}

///|
/// The prefix and the local name of `name`, or `None` when it is not a QName.
fn split_qname(name : String) -> (String, String)? {
  let (prefix, local_name) = match name.find(":") {
    None => (None, name)
    Some(index) => (Some(name[:index].to_owned()), name[index + 1:].to_owned())
  }
  if @nodes.is_ncname(local_name) && prefix.map(@nodes.is_ncname) != Some(false) {
    Some((prefix.unwrap_or(""), local_name))
  } else {
    None
  }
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
/// Check that a document may bind `prefix` to `namespace_uri`.
fn check_declaration(
  prefix : String,
  namespace_uri : String,
  span : @nodes.SourceSpan,
) -> Unit raise ReadError {
  let problem = if prefix == "xmlns" {
    "the prefix \"xmlns\" cannot be declared"
  } else if prefix == "xml" {
    if namespace_uri == @schema.xml_namespace {
      return
    }
    "the prefix \"xml\" always names the namespace \{quoted(@schema.xml_namespace)}"
  } else if namespace_uri == @schema.xml_namespace ||
    namespace_uri == XmlnsNamespace {
    "the namespace \{quoted(namespace_uri)} is reserved and cannot be declared here"
  } else if prefix != "" && namespace_uri == "" {
    "the prefix \{quoted(prefix)} cannot be bound to the empty namespace name"
  } else {
    return
  }
  raise read_error("xml-namespace", problem, span)
}

///|
fn read_error(
  code : String,
  message : String,
  span : @nodes.SourceSpan,
) -> ReadError {
  ReadError(@nodes.Diagnostic::error(code, message, span~))
}

///|
fn undeclared_prefix(prefix : String, span : @nodes.SourceSpan) -> ReadError {
  read_error(
    "undeclared-prefix",
    "the namespace prefix \{quoted(prefix)} is not declared",
    span,
  )
}

///|
fn quoted(text : String) -> String {
  "\"\{text}\""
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
