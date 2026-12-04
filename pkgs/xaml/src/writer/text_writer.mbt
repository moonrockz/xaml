///|
/// What a XAML text writer does where the output of System.Xaml `XamlXmlWriter` would not be read as the
/// same nodes (design D26).
#derive(Eq, Debug)
pub(all) enum WriterMode {
  /// Write a form that is read as the same nodes, or report an error when there is none.
  RoundTrip
  /// Write the forms and report the errors of `XamlXmlWriter`.
  SystemXaml
}

///|
/// A writer of a XAML node stream as a XAML document, in the style of System.Xaml `XamlXmlWriter`.
///
/// It keeps the nodes and writes the document when the root object ends, because the form of a node can
/// depend on the nodes after it. `text` gives the document after a successful `close`. Once the writer
/// has reported an error, it has no document and every later call reports the same error.
pub struct XamlTextWriter {
  priv mode : WriterMode
  priv indent : Bool
  priv validator : @nodes.NodeStreamValidator
  priv document : Document
  priv mut span : @nodes.SourceSpan?
  priv mut error : @nodes.XamlWriteError?
  priv mut text : String?
  priv mut closed : Bool
}

///|
/// A writer that resolves names with `schema_context`. `indent` puts elements on lines of their own,
/// with two spaces for each level, where a reader ignores the white space.
pub fn XamlTextWriter::new(
  schema_context : @schema.SchemaContext,
  mode~ : WriterMode = RoundTrip,
  indent~ : Bool = false,
) -> XamlTextWriter {
  let types = TypeLookup::new(schema_context)
  {
    mode,
    indent,
    validator: @nodes.NodeStreamValidator::new(member_rule=name => {
      types.member_rule(name)
    }),
    document: Document::new(types),
    span: None,
    error: None,
    text: None,
    closed: false,
  }
}

///|
/// The document once `close` has succeeded, else `None`.
pub fn XamlTextWriter::text(self : XamlTextWriter) -> String? {
  if self.closed && self.error is None {
    self.text
  } else {
    None
  }
}

///|
pub impl @nodes.XamlWriter for XamlTextWriter with fn set_source_span(
  self,
  span,
) {
  self.span = span
  self.validator.set_source_span(span)
}

///|
pub impl @nodes.XamlWriter for XamlTextWriter with fn write_node(self, node) {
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
/// Complete the open members and objects, innermost first, and end the document.
pub impl @nodes.XamlWriter for XamlTextWriter with fn close(self) {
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
pub extend XamlTextWriter with @nodes.XamlWriter::{
  write_node,
  close,
  set_source_span,
}

///|
fn XamlTextWriter::add(
  self : XamlTextWriter,
  node : @nodes.XamlNode,
) -> Unit raise @nodes.XamlWriteError {
  self.validator.check(node)
  let document = self.document
  document.nodes.push((node, self.span))
  try {
    document.add(node)
    if self.validator.depth() == 0 && node is EndObject {
      self.text = Some(write_document(document, self.mode, indent=self.indent))
    }
  } catch {
    Unwritable(index, message) => {
      let (node, span) = document.nodes[index]
      raise InvalidNode(node~, index~, message~, span~)
    }
  }
}
