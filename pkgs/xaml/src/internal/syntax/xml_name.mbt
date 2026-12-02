// XML names, and the errors that end reading.

///|
/// The namespace of the `xmlns` prefix, which no document may bind.
pub const XmlnsNamespace = "http://www.w3.org/2000/xmlns/"

///|
/// Reading cannot go on.
pub(all) suberror ReadError {
  ReadError(@nodes.Diagnostic)
}

///|
/// The name of an element or an attribute. `prefix` and `namespace_uri` are `""` for none.
pub(all) struct XmlName {
  prefix : String
  local_name : String
  namespace_uri : String
  span : @nodes.SourceSpan
}

///|
/// The name as the document writes it.
pub fn XmlName::qualified(self : XmlName) -> String {
  if self.prefix == "" {
    self.local_name
  } else {
    "\{self.prefix}:\{self.local_name}"
  }
}

///|
/// Whether the name has the form `Owner.Member`.
pub fn XmlName::is_dotted(self : XmlName) -> Bool {
  self.local_name.contains(".")
}

///|
/// The prefix and the local name of `name`, or `None` when it is not a QName.
pub fn split_qname(name : String) -> (String, String)? {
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
/// Why a document may not bind `prefix` to `namespace_uri`, or `None` when it may.
pub fn declaration_problem(prefix : String, namespace_uri : String) -> String? {
  if prefix == "xmlns" {
    Some("the prefix \"xmlns\" cannot be declared")
  } else if prefix == "xml" {
    if namespace_uri == @schema.xml_namespace {
      None
    } else {
      Some(
        "the prefix \"xml\" always names the namespace \{quoted(@schema.xml_namespace)}",
      )
    }
  } else if namespace_uri == @schema.xml_namespace ||
    namespace_uri == XmlnsNamespace {
    Some(
      "the namespace \{quoted(namespace_uri)} is reserved and cannot be declared here",
    )
  } else if prefix != "" && namespace_uri == "" {
    Some(
      "the prefix \{quoted(prefix)} cannot be bound to the empty namespace name",
    )
  } else {
    None
  }
}

///|
pub fn read_error(
  code : String,
  message : String,
  span : @nodes.SourceSpan,
) -> ReadError {
  ReadError(@nodes.Diagnostic::error(code, message, span~))
}

///|
pub fn undeclared_prefix(
  prefix : String,
  span : @nodes.SourceSpan,
) -> ReadError {
  read_error(
    "undeclared-prefix",
    "the namespace prefix \{quoted(prefix)} is not declared",
    span,
  )
}

///|
pub fn quoted(text : String) -> String {
  "\"\{text}\""
}
