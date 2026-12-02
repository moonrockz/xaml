///|
/// A pull source of a XAML node stream, in the style of System.Xaml `XamlReader` (design D4).
///
/// `read` advances to the next node and returns false at the end of the stream. Once it returns
/// false it keeps returning false and the diagnostics no longer change. `node` is the current node:
/// `None` before the first `read` and after the end.
pub(open) trait XamlReader {
  fn read(Self) -> Bool
  fn node(Self) -> XamlNode?
  fn diagnostics(Self) -> ReadOnlyArray[Diagnostic]
}

///|
/// A sink for a XAML node stream, in the style of System.Xaml `XamlWriter`.
///
/// `close` ends the stream. A writer reports an unbalanced stream from `write_node` as soon as a node
/// cannot follow the nodes before it, and from `close` when objects or members are still open.
/// A writer that reports an error produces no result, even when later nodes would balance the stream.
pub(open) trait XamlWriter {
  fn write_node(Self, XamlNode) -> Unit raise XamlWriteError
  fn close(Self) -> Unit raise XamlWriteError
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
  /// A namespace declaration that a start object or get object does not follow.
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
  /// in the stream; at the end of the stream `node` is `None` and `index` is the node count.
  UnbalancedStream(
    reason~ : UnbalancedReason,
    node~ : XamlNode?,
    index~ : Int32
  )
  /// The writer cannot use a node of a balanced stream, such as an unregistered member.
  InvalidNode(node~ : XamlNode, index~ : Int32, message~ : String)
  /// `transfer` stopped because the reader reported errors.
  ReaderFailed(diagnostics~ : ReadOnlyArray[Diagnostic])
}

///|
/// A description of the error for people.
pub fn XamlWriteError::message(self : XamlWriteError) -> String {
  match self {
    UnbalancedStream(reason~, node~, index~) => {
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
        DanglingNamespaceDeclaration =>
          "namespace declaration not followed by an object"
        DuplicateMember => "member set twice on one object"
        SecondValueInMember(Member(name~, ..) | Attached(name~, ..)) =>
          "second value in the member \{name}, which holds at most one"
        SecondValueInMember(Directive(namespace_uri~, name~)) =>
          "second value in the directive {\{namespace_uri}}\{name}, which holds at most one"
        UnclosedNodes => "objects or members still open"
        MissingRoot => "no root object"
      }
      "unbalanced node stream: \{what} at \{at}"
    }
    InvalidNode(node~, index~, message~) =>
      "invalid node \{index} (\{node.describe()}): \{message}"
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
  /// Every property and attached member, collection-typed ones included, and every directive that
  /// is not a collection directive.
  AtMostOne
  /// Collection directives, such as `x:_Items`, and event members.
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
  Object(members~ : Array[XamlMemberName])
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
  }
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
    raise UnbalancedStream(reason~, node=Some(node), index=self.index)
  }
  if node is (StartObject(_) | GetObject | Value(_)) &&
    self.frames.last() is Some(Member(frame)) {
    frame.count += 1
  }
  match node {
    NamespaceDeclaration(..) => self.pending_namespaces = true
    StartObject(_) | GetObject => {
      self.frames.push(Object(members=[]))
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
          members.push(rule.identity)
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
    (NamespaceDeclaration(..) | StartObject(_), Some(Object(..))) =>
      Some(ObjectOutsideMember)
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
    raise UnbalancedStream(reason~, node=None, index=self.index)
  }
}

///|
/// Write every node of `reader` to `writer` in order, then close `writer`.
///
/// It stops at the first writer error and raises it. As soon as the reader reports an error
/// diagnostic, it raises `ReaderFailed` with the reader's errors, writes no further node and does not
/// close the writer, so the writer produces no result.
pub fn[R : XamlReader, W : XamlWriter] transfer(
  reader : R,
  writer : W,
) -> Unit raise XamlWriteError {
  let mut seen = 0
  let check_reader = () => {
    let diagnostics = reader.diagnostics()
    if diagnostics.length() != seen {
      seen = diagnostics.length()
      let errors = diagnostics.filter(d => d.is_error())
      if !errors.is_empty() {
        raise ReaderFailed(diagnostics=errors)
      }
    }
  }
  while reader.read() {
    check_reader()
    // A reader that keeps to the contract has a node after `read` returns true.
    guard reader.node() is Some(node) else { continue }
    writer.write_node(node)
  }
  check_reader()
  writer.close()
}

///|
/// A reader over a fixed list of nodes. It reports no diagnostics.
pub struct NodeListReader {
  priv nodes : ReadOnlyArray[XamlNode]
  priv mut position : Int32
}

///|
pub fn NodeListReader::new(nodes : ArrayView[XamlNode]) -> NodeListReader {
  { nodes: ReadOnlyArray::from_array(nodes), position: -1, }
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
pub impl XamlWriter for NodeListWriter with fn close(self) {
  errdefer {
    self.failed = true
  }
  self.validator.finish()
  self.closed = true
}

///|
/// Read every node of `reader`.
pub fn[R : XamlReader] read_all(reader : R) -> Array[XamlNode] {
  let nodes = []
  while reader.read() {
    guard reader.node() is Some(node) else { break }
    nodes.push(node)
  }
  nodes
}
