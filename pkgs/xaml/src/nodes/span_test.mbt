// Source spans through readers, writers and transfer; closing writers (task 2.14).

///|
fn span_at(line : Int32) -> @nodes.SourceSpan {
  {
    start: { line, column: 1, offset: line * 10, },
    end: { line, column: 5, offset: line * 10 + 4, },
  }
}

///|
/// A writer that applies the balance rules with the spans that it receives, records each node with
/// its span, and counts its `close` calls; `close_error` makes `close` fail.
struct SpanWriter {
  validator : @nodes.NodeStreamValidator
  written : Array[(@nodes.XamlNode, @nodes.SourceSpan?)]
  mut span : @nodes.SourceSpan?
  mut closes : Int32
  close_error : @nodes.XamlWriteError?
}

///|
fn SpanWriter::new(close_error? : @nodes.XamlWriteError) -> SpanWriter {
  {
    validator: @nodes.NodeStreamValidator::new(),
    written: [],
    span: None,
    closes: 0,
    close_error,
  }
}

///|
impl @nodes.XamlWriter for SpanWriter with fn set_source_span(self, span) {
  self.span = span
  self.validator.set_source_span(span)
}

///|
impl @nodes.XamlWriter for SpanWriter with fn write_node(self, node) {
  self.validator.check(node)
  self.written.push((node, self.span))
}

///|
impl @nodes.XamlWriter for SpanWriter with fn close(self) {
  self.closes += 1
  if self.close_error is Some(error) {
    raise error
  }
  self.validator.finish()
}

///|
/// The error of transferring `reader` to `writer`, if any.
fn transfer_error(
  reader : @nodes.NodeListReader,
  writer : SpanWriter,
) -> @nodes.XamlWriteError? {
  try @nodes.transfer(reader, writer) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "transfer passes each node's span before the node" {
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(button), Some(span_at(1))),
    (StartMember(content), Some(span_at(2))),
    (Value(String("OK")), None),
    (EndMember, Some(span_at(2))),
    (EndObject, Some(span_at(1))),
  ])
  let writer = SpanWriter::new()
  @nodes.transfer(reader, writer)
  assert_eq(writer.written.map(entry => entry.1), [
    Some(span_at(1)),
    Some(span_at(2)),
    None,
    Some(span_at(2)),
    Some(span_at(1)),
  ])
  assert_eq(writer.closes, 1)
}

///|
test "an unlocated node after a located one" {
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(button), Some(span_at(1))),
    (Value(String("OK")), None),
  ])
  let result = transfer_error(reader, SpanWriter::new())
  guard result is Some(UnbalancedStream(reason~, node~, index~, span~)) else {
    fail("expected an unbalanced-stream error")
  }
  assert_eq(reason, ValueOutsideMember)
  assert_eq(node, Some(Value(String("OK"))))
  assert_eq(index, 1)
  // The absent span cleared the location of the first node.
  assert_eq(span, None)
  // A located failing node carries its span, and the message shows it.
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(button), Some(span_at(1))),
    (Value(String("OK")), Some(span_at(3))),
  ])
  guard transfer_error(reader, SpanWriter::new()) is Some(error) else {
    fail("expected an error")
  }
  guard error is UnbalancedStream(span~, ..) else { fail("wrong error") }
  assert_eq(span, Some(span_at(3)))
  assert_true(error.message().contains("line 3"))
}

///|
test "a writer without span support" {
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(button), Some(span_at(1))),
    (StartMember(content), Some(span_at(1))),
    (EndMember, Some(span_at(1))),
    (StartMember(content), Some(span_at(2))),
  ])
  let writer = @nodes.NodeListWriter::new()
  let result = Ok(@nodes.transfer(reader, writer)) catch { e => Err(e) }
  guard result is Err(UnbalancedStream(reason~, index~, span~, ..)) else {
    fail("expected an unbalanced-stream error")
  }
  assert_eq(reason, DuplicateMember)
  assert_eq(index, 3)
  assert_eq(span, None)
}

///|
test "a node-list reader that ends with open frames" {
  let reader = @nodes.NodeListReader::new([
    StartObject(button),
    StartMember(content),
  ])
  let writer = SpanWriter::new()
  assert_eq(
    transfer_error(reader, writer),
    Some(UnbalancedStream(reason=UnclosedNodes, node=None, index=2, span=None)),
  )
  // The writer is not closed, so it does not complete the truncated stream.
  assert_eq(writer.closes, 0)
  assert_eq(writer.written.length(), 2)
}

///|
test "close completes open members and objects" {
  let writer = @nodes.NodeListWriter::new()
  let panel = @nodes.XamlTypeName::new(ui, "Panel")
  let children : @nodes.XamlMemberName = Member(owner=panel, name="Children")
  let nodes : Array[@nodes.XamlNode] = [
    StartObject(panel),
    StartMember(children),
    StartObject(button),
    StartMember(content),
    Value(String("OK")),
  ]
  for node in nodes {
    @nodes.XamlWriter::write_node(writer, node)
  }
  @nodes.XamlWriter::close(writer)
  assert_eq(
    writer.nodes().map(nodes => nodes.iter().collect()),
    Some([
      StartObject(panel),
      StartMember(children),
      StartObject(button),
      StartMember(content),
      Value(String("OK")),
      EndMember,
      EndObject,
      EndMember,
      EndObject,
    ]),
  )
}

///|
test "close with nothing to complete" {
  let writer = @nodes.NodeListWriter::new()
  let result = Ok(@nodes.XamlWriter::close(writer)) catch { e => Err(e) }
  assert_true(result is Err(UnbalancedStream(reason=MissingRoot, ..)))
  let writer = @nodes.NodeListWriter::new()
  @nodes.XamlWriter::write_node(writer, StartObject(button))
  @nodes.XamlWriter::write_node(writer, StartMember(content))
  @nodes.XamlWriter::write_node(
    writer,
    NamespaceDeclaration(prefix="y", namespace_uri="urn:y"),
  )
  let dangling = Ok(@nodes.XamlWriter::close(writer)) catch { e => Err(e) }
  assert_true(
    dangling is Err(UnbalancedStream(reason=DanglingNamespaceDeclaration, ..)),
  )
  assert_eq(writer.nodes(), None)
}

///|
test "transfer returns the close error and closes once" {
  let close_error = @nodes.XamlWriteError::InvalidNode(
    node=EndObject,
    index=5,
    message="end initialization failed",
    span=None,
  )
  let writer = SpanWriter::new(close_error~)
  assert_eq(
    transfer_error(@nodes.NodeListReader::new(button_nodes()), writer),
    Some(close_error),
  )
  assert_eq(writer.closes, 1)
  assert_eq(writer.written.length(), 6)
}

///|
test "node and span before the first read and after the end" {
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(button), Some(span_at(1))),
    (EndObject, Some(span_at(1))),
  ])
  assert_eq(reader.node(), None)
  assert_eq(@nodes.XamlReader::source_span(reader), None)
  assert_true(reader.read())
  assert_eq(@nodes.XamlReader::source_span(reader), Some(span_at(1)))
  assert_true(reader.read())
  assert_false(reader.read())
  assert_eq(reader.node(), None)
  assert_eq(@nodes.XamlReader::source_span(reader), None)
  // A reader without spans gives none.
  let plain = @nodes.NodeListReader::new(button_nodes())
  assert_true(plain.read())
  assert_eq(@nodes.XamlReader::source_span(plain), None)
}

///|
/// A reader that keeps the default `source_span`.
struct PlainReader {
  inner : @nodes.NodeListReader
}

///|
impl @nodes.XamlReader for PlainReader with fn read(self) {
  self.inner.read()
}

///|
impl @nodes.XamlReader for PlainReader with fn node(self) {
  self.inner.node()
}

///|
impl @nodes.XamlReader for PlainReader with fn diagnostics(_self) {
  []
}

///|
test "default source span" {
  let reader = PlainReader::{
    inner: @nodes.NodeListReader::new(button_nodes()),
  }
  assert_true(@nodes.XamlReader::read(reader))
  assert_eq(@nodes.XamlReader::source_span(reader), None)
  // The default `set_source_span` of `NodeListWriter` ignores spans.
  let writer = @nodes.NodeListWriter::new()
  @nodes.XamlWriter::set_source_span(writer, Some(span_at(1)))
  @nodes.transfer(reader, writer) |> ignore
}

///|
test "unknown directive" {
  let unknown : @nodes.XamlMemberName = UnknownDirective(
    namespace_uri=@nodes.xaml_language_namespace,
    name="Members",
  )
  assert_eq(unknown.name(), "Members")
  assert_true(
    unknown !=
    Directive(namespace_uri=@nodes.xaml_language_namespace, name="Members"),
  )
  assert_true(
    @nodes.XamlNode::StartMember(unknown)
    .describe()
    .contains("unknown directive"),
  )
  // A node list passes it through.
  let writer = write_all([
    StartObject(button),
    StartMember(unknown),
    Value(String("a")),
    EndMember,
    EndObject,
  ])
  assert_eq(writer.nodes().map(n => n.length()), Some(5))
}

///|
test "a namespace declaration inside an object frame" {
  assert_eq(
    unbalanced([
      StartObject(button),
      NamespaceDeclaration(prefix="y", namespace_uri="urn:y"),
      StartMember(content),
    ]),
    Some((NamespaceDeclarationInObject, 1)),
  )
  let message = @nodes.XamlWriteError::UnbalancedStream(
    reason=NamespaceDeclarationInObject,
    node=None,
    index=1,
    span=None,
  ).message()
  assert_true(message.contains("namespace declaration inside an object"))
}

///|
test "read all nodes or the reader's errors" {
  assert_eq(
    @nodes.read_all(@nodes.NodeListReader::new(button_nodes())),
    button_nodes(),
  )
  let reader = ErrorReader::{
    inner: @nodes.NodeListReader::new(button_nodes()),
  }
  let result = try @nodes.read_all(reader) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard result is Some(ReaderFailed(diagnostics~)) else {
    fail("expected ReaderFailed")
  }
  assert_eq(diagnostics.length(), 1)
}
