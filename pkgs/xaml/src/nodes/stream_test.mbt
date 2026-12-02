///|
let ui = "urn:ui"

///|
let button : @nodes.XamlTypeName = @nodes.XamlTypeName::new(ui, "Button")

///|
let content : @nodes.XamlMemberName = Member(owner=button, name="Content")

///|
/// The node stream of `<Button xmlns="urn:ui" Content="OK"/>`.
fn button_nodes() -> Array[@nodes.XamlNode] {
  [
    NamespaceDeclaration(prefix="", namespace_uri=ui),
    StartObject(button),
    StartMember(content),
    Value(String("OK")),
    EndMember,
    EndObject,
  ]
}

///|
/// Write `nodes` to a validating writer and close it.
fn write_all(
  nodes : Array[@nodes.XamlNode],
) -> @nodes.NodeListWriter raise @nodes.XamlWriteError {
  let writer = @nodes.NodeListWriter::new()
  for node in nodes {
    @nodes.XamlWriter::write_node(writer, node)
  }
  @nodes.XamlWriter::close(writer)
  writer
}

///|
/// The unbalanced-stream reason and index that writing `nodes` reports.
fn unbalanced(
  nodes : Array[@nodes.XamlNode],
) -> (@nodes.UnbalancedReason, Int32)? {
  let result : Result[_, @nodes.XamlWriteError] = Ok(write_all(nodes)) catch {
    e => Err(e)
  }
  match result {
    Err(UnbalancedStream(reason~, index~, ..)) => Some((reason, index))
    _ => None
  }
}

///|
test "a balanced stream is accepted and kept" {
  let panel = @nodes.XamlTypeName::new(ui, "Panel")
  let typed : Array[@nodes.XamlNode] = [
    StartObject(panel),
    StartMember(Member(owner=panel, name="Width")),
    Value(Double(10)),
    EndMember,
    EndObject,
  ]
  for nodes in [button_nodes(), typed] {
    assert_eq(write_all(nodes).nodes(), Some(ReadOnlyArray::from_array(nodes)))
  }
}

///|
test "value outside a member names the value node" {
  let result = Ok(write_all([StartObject(button), Value(String("OK"))])) catch {
    e => Err(e)
  }
  guard result is Err(UnbalancedStream(reason~, node~, index~, ..)) else {
    fail("expected an unbalanced-stream error")
  }
  assert_eq(reason, ValueOutsideMember)
  assert_eq(node, Some(Value(String("OK"))))
  assert_eq(index, 1)
}

///|
test "a rejected stream produces no result" {
  let writer = @nodes.NodeListWriter::new()
  @nodes.XamlWriter::write_node(writer, StartObject(button))
  let result = Ok(@nodes.XamlWriter::write_node(writer, EndMember)) catch {
    e => Err(e)
  }
  assert_true(
    result is Err(UnbalancedStream(reason=EndMemberWithoutMember, ..)),
  )
  assert_eq(writer.nodes(), None)
}

///|
test "each unbalanced-stream reason" {
  assert_eq(unbalanced([EndObject]), Some((EndObjectWithoutObject, 0)))
  assert_eq(
    unbalanced([StartObject(button), StartMember(content), EndObject]),
    Some((EndObjectWithoutObject, 2)),
  )
  assert_eq(
    unbalanced([StartObject(button), EndMember]),
    Some((EndMemberWithoutMember, 1)),
  )
  assert_eq(unbalanced([Value(Int(1))]), Some((ValueOutsideMember, 0)))
  assert_eq(unbalanced([StartMember(content)]), Some((MemberOutsideObject, 0)))
  assert_eq(
    unbalanced([StartObject(button), StartMember(content), StartMember(content)]),
    Some((MemberOutsideObject, 2)),
  )
  assert_eq(
    unbalanced([StartObject(button), StartObject(button)]),
    Some((ObjectOutsideMember, 1)),
  )
  assert_eq(
    unbalanced([StartObject(button), GetObject]),
    Some((ObjectOutsideMember, 1)),
  )
  assert_eq(unbalanced([GetObject]), Some((GetObjectAtRoot, 0)))
  assert_eq(
    unbalanced([StartObject(button), EndObject, StartObject(button)]),
    Some((NodeAfterRoot, 2)),
  )
  assert_eq(
    unbalanced([NamespaceDeclaration(prefix="", namespace_uri=ui), EndObject]),
    Some((DanglingNamespaceDeclaration, 1)),
  )
  assert_eq(
    unbalanced([
      StartObject(button),
      StartMember(content),
      EndMember,
      StartMember(content),
    ]),
    Some((DuplicateMember, 3)),
  )
  // `close` completes open frames, so an unclosed stream is reported only by `transfer`.
  assert_eq(unbalanced([StartObject(button), StartMember(content)]), None)
  assert_eq(
    unbalanced([NamespaceDeclaration(prefix="", namespace_uri=ui)]),
    Some((DanglingNamespaceDeclaration, 1)),
  )
  assert_eq(unbalanced([]), Some((MissingRoot, 0)))
}

///|
test "nested objects, get objects and namespace declarations inside members" {
  let items : @nodes.XamlMemberName = Directive(
    namespace_uri=@nodes.xaml_language_namespace,
    name="_Items",
  )
  let panel = @nodes.XamlTypeName::new(ui, "Panel")
  let children : @nodes.XamlMemberName = Member(owner=panel, name="Children")
  let writer = write_all([
    StartObject(panel),
    StartMember(children),
    GetObject,
    StartMember(items),
    NamespaceDeclaration(prefix="b", namespace_uri=ui),
    StartObject(button),
    EndObject,
    Value(String("text")),
    EndMember,
    EndObject,
    EndMember,
    EndObject,
  ])
  assert_eq(writer.nodes().map(n => n.length()), Some(12))
}

///|
test "end of stream is stable" {
  let reader = @nodes.NodeListReader::new([StartObject(button), EndObject])
  assert_eq(reader.node(), None)
  assert_true(reader.read())
  assert_eq(reader.node(), Some(StartObject(button)))
  assert_true(reader.read())
  assert_false(reader.read())
  let diagnostics = reader.diagnostics()
  for _ in 0..<5 {
    assert_false(reader.read())
    assert_eq(reader.node(), None)
  }
  assert_eq(reader.diagnostics(), diagnostics)
}

///|
/// A writer that accepts nodes until it reaches `fail_at`, and records what it accepted.
struct FailingWriter {
  fail_at : Int32
  written : Array[@nodes.XamlNode]
}

///|
impl @nodes.XamlWriter for FailingWriter with fn write_node(self, node) {
  if self.written.length() == self.fail_at {
    raise InvalidNode(node~, index=self.fail_at, message="rejected", span=None)
  }
  self.written.push(node)
}

///|
impl @nodes.XamlWriter for FailingWriter with fn close(_self) {
  ()
}

///|
test "transfer stops at a writer error" {
  let nodes = button_nodes()[1:].to_owned()
  assert_eq(nodes.length(), 5)
  let writer = { fail_at: 2, written: [], }
  let result = Ok(@nodes.transfer(@nodes.NodeListReader::new(nodes), writer)) catch {
    e => Err(e)
  }
  assert_eq(
    result,
    Err(InvalidNode(node=nodes[2], index=2, message="rejected", span=None)),
  )
  assert_eq(writer.written, nodes[:2].to_owned())
}

///|
test "transfer writes every node and closes the writer" {
  let writer = @nodes.NodeListWriter::new()
  @nodes.transfer(@nodes.NodeListReader::new(button_nodes()), writer)
  assert_eq(writer.nodes(), Some(ReadOnlyArray::from_array(button_nodes())))
}

///|
/// A reader that yields its nodes and reports one error diagnostic.
struct ErrorReader {
  inner : @nodes.NodeListReader
}

///|
impl @nodes.XamlReader for ErrorReader with fn read(self) {
  self.inner.read()
}

///|
impl @nodes.XamlReader for ErrorReader with fn node(self) {
  self.inner.node()
}

///|
impl @nodes.XamlReader for ErrorReader with fn diagnostics(_self) {
  ReadOnlyArray::from_array([@nodes.Diagnostic::error("broken", "broken input")])
}

///|
test "transfer does not close the writer after reader errors" {
  let writer = @nodes.NodeListWriter::new()
  let reader = ErrorReader::{
    inner: @nodes.NodeListReader::new(button_nodes()),
  }
  let result = Ok(@nodes.transfer(reader, writer)) catch { e => Err(e) }
  guard result is Err(ReaderFailed(diagnostics~)) else {
    fail("expected ReaderFailed")
  }
  assert_eq(diagnostics.length(), 1)
  assert_eq(writer.nodes(), None)
}

///|
test "node kinds" {
  let kinds = button_nodes().map(n => n.kind())
  assert_eq(kinds, [
    NamespaceDeclaration,
    StartObject,
    StartMember,
    Value,
    EndMember,
    EndObject,
  ])
  assert_eq(content.name(), "Content")
}

///|
test "error messages name the problem" {
  let result = Ok(write_all([StartObject(button), Value(String("OK"))])) catch {
    e => Err(e)
  }
  guard result is Err(error) else { fail("expected an error") }
  let message = error.message()
  assert_true(message.contains("value outside a member"))
  assert_true(message.contains("node 1"))
}

///|
test "a namespace declaration cannot precede a get object" {
  assert_eq(
    unbalanced([
      StartObject(button),
      StartMember(content),
      NamespaceDeclaration(prefix="b", namespace_uri=ui),
      GetObject,
    ]),
    Some((DanglingNamespaceDeclaration, 3)),
  )
}

///|
test "a writer that reported an error produces no result" {
  let writer = @nodes.NodeListWriter::new()
  @nodes.XamlWriter::write_node(writer, StartObject(button))
  let rejected = try @nodes.XamlWriter::write_node(writer, Value(Null)) catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(rejected)
  // The rest of the stream balances, but the error stands.
  @nodes.XamlWriter::write_node(writer, EndObject)
  @nodes.XamlWriter::close(writer)
  assert_eq(writer.nodes(), None)
}

///|
/// A reader that reports an error diagnostic once it reaches node `fail_at`, and keeps reading.
struct MidStreamErrorReader {
  inner : @nodes.NodeListReader
  fail_at : Int32
  mut position : Int32
}

///|
impl @nodes.XamlReader for MidStreamErrorReader with fn read(self) {
  self.position += 1
  self.inner.read()
}

///|
impl @nodes.XamlReader for MidStreamErrorReader with fn node(self) {
  self.inner.node()
}

///|
impl @nodes.XamlReader for MidStreamErrorReader with fn diagnostics(self) {
  if self.position >= self.fail_at {
    ReadOnlyArray::from_array([
      @nodes.Diagnostic::error("broken", "broken input"),
    ])
  } else {
    ReadOnlyArray::from_array([])
  }
}

///|
test "transfer stops at the first reader error" {
  let nodes = button_nodes()
  let reader = {
    inner: @nodes.NodeListReader::new(nodes),
    fail_at: 3,
    position: 0,
  }
  let writer = { fail_at: 100, written: [], }
  let result = try @nodes.transfer(reader, writer) catch {
    ReaderFailed(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(result)
  assert_eq(writer.written, nodes[:2].to_owned())
}
