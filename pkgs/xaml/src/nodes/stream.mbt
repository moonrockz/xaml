///|
/// A pull source of a XAML node stream, in the style of System.Xaml `XamlReader` (design D4).
///
/// `read` advances to the next node and returns false at the end of the stream. Once it returns
/// false it keeps returning false and the diagnostics no longer change. `node` is the current node
/// and `source_span` its range in the source text, as System.Xaml `IXamlLineInfo` gives it: both are
/// `None` before the first `read` and after the end, and a reader without line information keeps
/// the default `source_span`, which is `None`. Spans are not part of node values.
pub(open) trait XamlReader {
  fn read(Self) -> Bool
  fn node(Self) -> XamlNode?
  fn diagnostics(Self) -> ReadOnlyArray[Diagnostic]
  fn source_span(Self) -> SourceSpan? = _
}

///|
impl XamlReader with fn source_span(_self) {
  None
}

///|
/// A sink for a XAML node stream, in the style of System.Xaml `XamlWriter`.
///
/// `set_source_span` sets the range of the nodes that follow, as System.Xaml
/// `IXamlLineInfoConsumer` does; `None` clears it, and errors carry the range active at the failing
/// node. The default ignores spans. A writer reports an unbalanced stream from `write_node` as soon
/// as a node cannot follow the nodes before it. `close` ends the stream: it completes the members
/// and objects still open, innermost first, as System.Xaml `XamlObjectWriter` does when disposed
/// (design D8). A writer that reports an error produces no result, even when later nodes would
/// balance the stream.
pub(open) trait XamlWriter {
  fn write_node(Self, XamlNode) -> Unit raise XamlWriteError
  fn close(Self) -> Unit raise XamlWriteError
  fn set_source_span(Self, SourceSpan?) -> Unit = _
}

///|
impl XamlWriter with fn set_source_span(_self, _span) {
  ()
}

///|
/// Why a node stream is not balanced.
#derive(Eq, Debug)
pub(all) enum UnbalancedReason {
  /// An end object with no open start object or get object.
  EndObjectWithoutObject
  /// An end member with no open start member.
  EndMemberWithoutMember
  /// A value that is not inside a member.
  ValueOutsideMember
  /// A start member that is not directly inside an object.
  MemberOutsideObject
  /// A start object or get object directly inside an object instead of inside a member.
  ObjectOutsideMember
  /// A get object at the root of the stream, where there is no member value to get.
  GetObjectAtRoot
  /// A node after the end of the root object.
  NodeAfterRoot
  /// A namespace declaration directly inside an object, before a start member (design D8, F1).
  NamespaceDeclarationInObject
  /// A namespace declaration that a start object does not follow.
  DanglingNamespaceDeclaration
  /// A start member for a member that the current object already has.
  DuplicateMember
  /// A second value, start object or get object in a member that holds at most one (design D8).
  SecondValueInMember(XamlMemberName)
  /// The stream ended while objects or members were open.
  UnclosedNodes
  /// The stream ended with no root object.
  MissingRoot
}

///|
/// An error that a XAML writer reports.
#derive(Eq, Debug)
pub(all) suberror XamlWriteError {
  /// The stream is not balanced. `node` is the offending node and `index` its zero-based position
  /// in the stream; at the end of the stream `node` is `None` and `index` is the node count. `span`
  /// is the source range active when the writer failed, if any.
  UnbalancedStream(
    reason~ : UnbalancedReason,
    node~ : XamlNode?,
    index~ : Int32,
    span~ : SourceSpan?,
  )
  /// The writer cannot use a node of a balanced stream, such as an unregistered member. `span` is
  /// the source range active when the writer failed, if any.
  InvalidNode(
    node~ : XamlNode,
    index~ : Int32,
    message~ : String,
    span~ : SourceSpan?,
  )
  /// `transfer` stopped because the reader reported errors.
  ReaderFailed(diagnostics~ : ReadOnlyArray[Diagnostic])
}

///|
/// ` at line L, column C` for a span, else nothing.
fn location(span : SourceSpan?) -> String {
  match span {
    Some(span) => " at line \{span.start.line}, column \{span.start.column}"
    None => ""
  }
}

///|
/// A description of the error for people.
pub fn XamlWriteError::message(self : XamlWriteError) -> String {
  match self {
    UnbalancedStream(reason~, node~, index~, span~) => {
      let at = match node {
        Some(node) => "node \{index} (\{node.describe()})"
        None => "the end of the stream after \{index} nodes"
      }
      let what = match reason {
        EndObjectWithoutObject =>
          "end object without a start object or get object"
        EndMemberWithoutMember => "end member without a start member"
        ValueOutsideMember => "value outside a member"
        MemberOutsideObject => "start member outside an object"
        ObjectOutsideMember =>
          "object directly inside an object, outside a member"
        GetObjectAtRoot => "get object at the root of the stream"
        NodeAfterRoot => "node after the end of the root object"
        NamespaceDeclarationInObject =>
          "namespace declaration inside an object, before a start member"
        DanglingNamespaceDeclaration =>
          "namespace declaration not followed by an object"
        DuplicateMember => "member set twice on one object"
        SecondValueInMember(Member(name~, ..) | Attached(name~, ..)) =>
          "second value in the member \{name}, which holds at most one"
        SecondValueInMember(
          Directive(namespace_uri~, name~)
          | UnknownDirective(namespace_uri~, name~),
        ) =>
          "second value in the directive {\{namespace_uri}}\{name}, which holds at most one"
        UnclosedNodes => "objects or members still open"
        MissingRoot => "no root object"
      }
      "unbalanced node stream: \{what} at \{at}\{location(span)}"
    }
    InvalidNode(node~, index~, message~, span~) =>
      "invalid node \{index} (\{node.describe()})\{location(span)}: \{message}"
    ReaderFailed(diagnostics~) => {
      let first = diagnostics.iter().map(d => d.message).collect()
      "the reader reported \{diagnostics.length()} error(s): \{first.join("; ")}"
    }
  }
}

///|
/// How many values, start objects and get objects a member holds.
#derive(Eq, Debug)
pub(all) enum ValueCardinality {
  /// Every property and attached member, collection-typed ones included, and every other directive.
  AtMostOne
  /// Collection directives, such as `x:_Items`, `x:_UnknownContent`, event members and names that
  /// resolve to nothing.
  Several
}

///|
/// What a writer knows about the member that a start member names (design D8, 2F17).
///
/// Two start members of one object with the same `identity` assign one member twice. A
/// schema-backed writer gives the resolved member's name as the identity, so `Member(Button,
/// Content)` and `Member(ContentControl, Content)` are one member when `Button` inherits `Content`,
/// and gives the name itself for a name that resolves to nothing.
#derive(Eq, Debug)
pub(all) struct MemberRule {
  identity : XamlMemberName
  values : ValueCardinality
}

///|
priv struct MemberFrame {
  name : XamlMemberName
  values : ValueCardinality
  mut count : Int32
}

///|
priv enum Frame {
  Object(members~ : Map[XamlMemberName, Unit])
  Member(MemberFrame)
}

///|
/// The balance rules of a node stream, for writers to apply before they act on a node.
///
/// It holds the open objects and members of the stream seen so far.
pub struct NodeStreamValidator {
  priv frames : Array[Frame]
  priv member_rule : (XamlMemberName) -> MemberRule
  priv mut index : Int32
  priv mut pending_namespaces : Bool
  priv mut root_done : Bool
  priv mut span : SourceSpan?
}

///|
/// A validator. `member_rule` gives the identity and value cardinality of each member; without it,
/// members are told apart by name and may hold several values, which is all that a writer without
/// a schema can check (`NodeListWriter`).
pub fn NodeStreamValidator::new(
  member_rule? : (XamlMemberName) -> MemberRule,
) -> NodeStreamValidator {
  {
    frames: [],
    member_rule: member_rule.unwrap_or(name => {
      identity: name,
      values: Several,
    }),
    index: 0,
    pending_namespaces: false,
    root_done: false,
    span: None,
  }
}

///|
/// Set the source range of the nodes that follow, which errors carry; `None` clears it.
pub fn NodeStreamValidator::set_source_span(
  self : NodeStreamValidator,
  span : SourceSpan?,
) -> Unit {
  self.span = span
}

///|
/// The end member and end object nodes that close the open frames, innermost first, as `close`
/// writes them.
pub fn NodeStreamValidator::closing_nodes(
  self : NodeStreamValidator,
) -> Array[XamlNode] {
  self.frames
  .rev_iter()
  .map(frame => {
    match frame {
      Object(..) => XamlNode::EndObject
      Member(_) => EndMember
    }
  })
  .collect()
}

///|
/// The number of nodes accepted so far.
pub fn NodeStreamValidator::count(self : NodeStreamValidator) -> Int32 {
  self.index
}

///|
/// The number of open objects and members.
pub fn NodeStreamValidator::depth(self : NodeStreamValidator) -> Int32 {
  self.frames.length()
}

///|
/// Accept `node`, or raise `UnbalancedStream` and leave the state unchanged.
pub fn NodeStreamValidator::check(
  self : NodeStreamValidator,
  node : XamlNode,
) -> Unit raise XamlWriteError {
  let rule = match node {
    StartMember(name) => Some((self.member_rule)(name))
    _ => None
  }
  if self.rejection(node, rule) is Some(reason) {
    raise UnbalancedStream(
      reason~,
      node=Some(node),
      index=self.index,
      span=self.span,
    )
  }
  if node is (StartObject(_) | GetObject | Value(_)) &&
    self.frames.last() is Some(Member(frame)) {
    frame.count += 1
  }
  match node {
    NamespaceDeclaration(..) => self.pending_namespaces = true
    StartObject(_) | GetObject => {
      self.frames.push(Object(members=Map([])))
      self.pending_namespaces = false
    }
    EndObject => {
      self.frames.pop() |> ignore
      if self.frames.is_empty() {
        self.root_done = true
      }
    }
    StartMember(name) =>
      if rule is Some(rule) {
        if self.frames.last() is Some(Object(members~)) {
          members.set(rule.identity, ())
        }
        self.frames.push(Member({ name, values: rule.values, count: 0, }))
      }
    EndMember => self.frames.pop() |> ignore
    Value(_) => ()
  }
  self.index += 1
}

///|
/// Why `node` cannot follow the nodes accepted so far, or `None` when it can.
fn NodeStreamValidator::rejection(
  self : NodeStreamValidator,
  node : XamlNode,
  rule : MemberRule?,
) -> UnbalancedReason? {
  if self.root_done {
    return Some(NodeAfterRoot)
  }
  // A get object has no element of its own, so namespace declarations cannot precede it.
  if self.pending_namespaces &&
    !(node is (NamespaceDeclaration(..) | StartObject(_))) {
    return Some(DanglingNamespaceDeclaration)
  }
  let top = self.frames.last()
  // A member that holds at most one item rejects a second value, start object or get object.
  let second = (frame : MemberFrame) => {
    if frame.values is AtMostOne && frame.count > 0 {
      Some(SecondValueInMember(frame.name))
    } else {
      None
    }
  }
  match (node, top) {
    (NamespaceDeclaration(..), Some(Object(..))) =>
      Some(NamespaceDeclarationInObject)
    (StartObject(_), Some(Object(..))) => Some(ObjectOutsideMember)
    (StartObject(_), Some(Member(frame))) => second(frame)
    (NamespaceDeclaration(..) | StartObject(_), _) => None
    (GetObject, None) => Some(GetObjectAtRoot)
    (GetObject, Some(Object(..))) => Some(ObjectOutsideMember)
    (GetObject, Some(Member(frame))) => second(frame)
    (EndObject, Some(Object(..))) => None
    (EndObject, _) => Some(EndObjectWithoutObject)
    (StartMember(name), Some(Object(members~))) => {
      let identity = match rule {
        Some(rule) => rule.identity
        None => name
      }
      if members.contains(identity) {
        Some(DuplicateMember)
      } else {
        None
      }
    }
    (StartMember(_), _) => Some(MemberOutsideObject)
    (EndMember, Some(Member(_))) => None
    (EndMember, _) => Some(EndMemberWithoutMember)
    (Value(_), Some(Member(frame))) => second(frame)
    (Value(_), _) => Some(ValueOutsideMember)
  }
}

///|
/// Accept the end of the stream, or raise `UnbalancedStream` when nodes are open or there was no
/// root object.
pub fn NodeStreamValidator::finish(
  self : NodeStreamValidator,
) -> Unit raise XamlWriteError {
  let reason = if self.pending_namespaces {
    Some(DanglingNamespaceDeclaration)
  } else if !self.frames.is_empty() {
    Some(UnclosedNodes)
  } else if !self.root_done {
    Some(MissingRoot)
  } else {
    None
  }
  if reason is Some(reason) {
    raise UnbalancedStream(reason~, node=None, index=self.index, span=self.span)
  }
}

///|
/// A check of a reader's diagnostics that raises `ReaderFailed` with its error diagnostics once it
/// reports one.
priv struct ReaderCheck {
  mut seen : Int32
}

///|
fn[R : XamlReader] ReaderCheck::check(
  self : ReaderCheck,
  reader : R,
) -> Unit raise XamlWriteError {
  let diagnostics = reader.diagnostics()
  if diagnostics.length() != self.seen {
    self.seen = diagnostics.length()
    let errors = diagnostics.filter(d => d.is_error())
    if !errors.is_empty() {
      raise ReaderFailed(diagnostics=errors)
    }
  }
}

///|
/// Write every node of `reader` to `writer` in order, each after its `source_span` through
/// `set_source_span`, so an absent span clears the previous location; then close `writer` once and
/// raise any error of `close` (design D4, D8, F21, F22).
///
/// It stops at the first writer error and raises it. As soon as the reader reports an error
/// diagnostic, it raises `ReaderFailed` with the reader's errors, writes no further node and does not
/// close the writer, so the writer produces no result. A reader that ends with objects or members
/// open is an unbalanced stream (`UnclosedNodes`), raised without closing the writer, so truncated
/// input is not completed by `close`.
pub fn[R : XamlReader, W : XamlWriter] transfer(
  reader : R,
  writer : W,
) -> Unit raise XamlWriteError {
  let errors = ReaderCheck::{ seen: 0, }
  let mut count = 0
  let mut depth = 0
  while reader.read() {
    errors.check(reader)
    // A reader that keeps to the contract has a node after `read` returns true.
    guard reader.node() is Some(node) else { continue }
    writer.set_source_span(reader.source_span())
    writer.write_node(node)
    count += 1
    match node {
      StartObject(_) | GetObject | StartMember(_) => depth += 1
      EndObject | EndMember => if depth > 0 { depth -= 1 }
      NamespaceDeclaration(..) | Value(_) => ()
    }
  }
  errors.check(reader)
  if depth > 0 {
    raise UnbalancedStream(
      reason=UnclosedNodes,
      node=None,
      index=count,
      span=None,
    )
  }
  writer.close()
}

///|
/// A reader over a fixed list of nodes, with optional source spans. It reports no diagnostics.
pub struct NodeListReader {
  priv nodes : ReadOnlyArray[XamlNode]
  priv spans : ReadOnlyArray[SourceSpan?]
  priv mut position : Int32
}

///|
/// A reader over `nodes`, which gives no spans.
pub fn NodeListReader::new(nodes : ArrayView[XamlNode]) -> NodeListReader {
  { nodes: ReadOnlyArray::from_array(nodes), spans: [], position: -1, }
}

///|
/// A reader over nodes each with its source span, such as a text reader gives.
pub fn NodeListReader::with_spans(
  nodes : ArrayView[(XamlNode, SourceSpan?)],
) -> NodeListReader {
  {
    nodes: ReadOnlyArray::from_iter(nodes.iter().map(entry => entry.0)),
    spans: ReadOnlyArray::from_iter(nodes.iter().map(entry => entry.1)),
    position: -1,
  }
}

///|
pub impl XamlReader for NodeListReader with fn read(self) {
  if self.position < self.nodes.length() {
    self.position += 1
  }
  self.position < self.nodes.length()
}

///|
pub impl XamlReader for NodeListReader with fn node(self) {
  self.nodes.get(self.position)
}

///|
pub impl XamlReader for NodeListReader with fn diagnostics(_self) {
  ReadOnlyArray::from_array([])
}

///|
pub impl XamlReader for NodeListReader with fn source_span(self) {
  self.spans.get(self.position).unwrap_or(None)
}

///|
pub extend NodeListReader with XamlReader::{
  read,
  node,
  diagnostics,
  source_span,
}

///|
/// A writer that checks that a stream is balanced and keeps its nodes.
pub struct NodeListWriter {
  priv validator : NodeStreamValidator
  priv written : Array[XamlNode]
  priv mut closed : Bool
  priv mut failed : Bool
}

///|
pub fn NodeListWriter::new() -> NodeListWriter {
  {
    validator: NodeStreamValidator::new(),
    written: [],
    closed: false,
    failed: false,
  }
}

///|
/// The nodes of the stream once `close` has succeeded and no error was reported, else `None`.
pub fn NodeListWriter::nodes(self : NodeListWriter) -> ReadOnlyArray[XamlNode]? {
  if self.closed && !self.failed {
    Some(ReadOnlyArray::from_array(self.written))
  } else {
    None
  }
}

///|
pub impl XamlWriter for NodeListWriter with fn write_node(self, node) {
  errdefer {
    self.failed = true
  }
  self.validator.check(node)
  self.written.push(node)
}

///|
/// Complete the open members and objects, innermost first, and end the stream.
pub impl XamlWriter for NodeListWriter with fn close(self) {
  errdefer {
    self.failed = true
  }
  for node in self.validator.closing_nodes() {
    self.validator.check(node)
    self.written.push(node)
  }
  self.validator.finish()
  self.closed = true
}

///|
pub extend NodeListWriter with XamlWriter::{write_node, close, set_source_span}

///|
/// Read every node of `reader`. As soon as the reader reports an error diagnostic it raises
/// `ReaderFailed` with the reader's errors, as `transfer` does; warnings stay in the reader's
/// `diagnostics`.
pub fn[R : XamlReader] read_all(
  reader : R,
) -> Array[XamlNode] raise XamlWriteError {
  let errors = ReaderCheck::{ seen: 0, }
  let nodes = []
  while reader.read() {
    errors.check(reader)
    guard reader.node() is Some(node) else { break }
    nodes.push(node)
  }
  errors.check(reader)
  nodes
}
