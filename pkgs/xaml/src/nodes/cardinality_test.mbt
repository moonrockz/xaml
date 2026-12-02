///|
let panel : @nodes.XamlTypeName = @nodes.XamlTypeName::new(ui, "Panel")

///|
let content_control : @nodes.XamlTypeName = @nodes.XamlTypeName::new(
  ui, "ContentControl",
)

///|
let width : @nodes.XamlMemberName = Member(owner=panel, name="Width")

///|
let children : @nodes.XamlMemberName = Member(owner=panel, name="Children")

///|
let tapped : @nodes.XamlMemberName = Member(owner=button, name="Tapped")

///|
let items : @nodes.XamlMemberName = Directive(
  namespace_uri=@nodes.xaml_language_namespace,
  name="_Items",
)

///|
/// The member rule of a schema-backed writer for the test schema: `Button` inherits `Content` from
/// `ContentControl`, `Tapped` is an event member and `x:_Items` is a collection directive.
fn test_rule(name : @nodes.XamlMemberName) -> @nodes.MemberRule {
  match name {
    Member(owner~, name="Content") if owner == button ||
      owner == content_control =>
      {
        identity: Member(owner=content_control, name="Content"),
        values: AtMostOne,
      }
    Member(name="Tapped", ..) => { identity: name, values: Several, }
    Directive(name="_Items", ..) => { identity: name, values: Several, }
    _ => { identity: name, values: AtMostOne, }
  }
}

///|
/// The unbalanced-stream reason and index that a validator with `test_rule` reports for `nodes`.
fn checked(
  nodes : Array[@nodes.XamlNode],
) -> (@nodes.UnbalancedReason, Int32, @nodes.XamlNode?)? {
  let validator = @nodes.NodeStreamValidator::new(member_rule=test_rule)
  let result = try {
    for node in nodes {
      validator.check(node)
    }
    validator.finish()
  } catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  match result {
    Some(UnbalancedStream(reason~, index~, node~, ..)) =>
      Some((reason, index, node))
    _ => None
  }
}

///|
test "two values in a scalar member" {
  let nodes : Array[@nodes.XamlNode] = [
    StartObject(panel),
    StartMember(width),
    Value(String("1")),
    Value(String("2")),
    EndMember,
    EndObject,
  ]
  assert_eq(
    checked(nodes),
    Some((SecondValueInMember(width), 3, Some(Value(String("2"))))),
  )
  let validator = @nodes.NodeStreamValidator::new(member_rule=test_rule)
  let message = try {
    for node in nodes {
      validator.check(node)
    }
    ""
  } catch {
    e => e.message()
  }
  assert_true(message.contains("Width"))
  assert_true(message.contains("node 3"))
}

///|
test "two values in an event member" {
  assert_eq(
    checked([
      StartObject(button),
      StartMember(tapped),
      Value(String("A")),
      Value(String("B")),
      EndMember,
      EndObject,
    ]),
    None,
  )
}

///|
test "two values in a collection directive" {
  assert_eq(
    checked([
      StartObject(panel),
      StartMember(children),
      GetObject,
      StartMember(items),
      Value(String("a")),
      Value(String("b")),
      EndMember,
      EndObject,
      EndMember,
      EndObject,
    ]),
    None,
  )
}

///|
test "two objects in a collection-typed property" {
  let nodes : Array[@nodes.XamlNode] = [
    StartObject(panel),
    StartMember(children),
    StartObject(button),
    EndObject,
    NamespaceDeclaration(prefix="b", namespace_uri=ui),
    StartObject(button),
    EndObject,
    EndMember,
    EndObject,
  ]
  assert_eq(
    checked(nodes),
    Some((SecondValueInMember(children), 5, Some(StartObject(button)))),
  )
}

///|
test "a get object after a value" {
  assert_eq(
    checked([StartObject(panel), StartMember(children), Value(Null), GetObject]),
    Some((SecondValueInMember(children), 3, Some(GetObject))),
  )
}

///|
test "duplicate member through two owners" {
  let second : @nodes.XamlNode = StartMember(
    Member(owner=content_control, name="Content"),
  )
  assert_eq(
    checked([
      StartObject(button),
      StartMember(content),
      Value(String("a")),
      EndMember,
      second,
      Value(String("b")),
      EndMember,
      EndObject,
    ]),
    Some((DuplicateMember, 4, Some(second))),
  )
}

///|
test "a node list writer checks duplicate member names only" {
  // Two values in one member and one member through two owners are accepted.
  let writer = write_all([
    StartObject(button),
    StartMember(content),
    Value(String("a")),
    Value(String("b")),
    EndMember,
    StartMember(Member(owner=content_control, name="Content")),
    Value(String("c")),
    EndMember,
    EndObject,
  ])
  assert_eq(writer.nodes().map(n => n.length()), Some(9))
  assert_eq(
    unbalanced([
      StartObject(button),
      StartMember(content),
      Value(String("a")),
      EndMember,
      StartMember(content),
    ]),
    Some((DuplicateMember, 4)),
  )
}

///|
test "namespace declaration placement" {
  let label = @nodes.XamlTypeName::new(ui, "Label")
  let declaration : @nodes.XamlNode = NamespaceDeclaration(
    prefix="y",
    namespace_uri="urn:y",
  )
  assert_eq(
    checked([
      StartObject(button),
      StartMember(content),
      declaration,
      StartObject(label),
      EndObject,
      EndMember,
      EndObject,
    ]),
    None,
  )
  assert_eq(
    unbalanced([StartObject(button), declaration, StartMember(content)]),
    Some((NamespaceDeclarationInObject, 1)),
  )
  assert_eq(
    unbalanced([
      StartObject(button),
      StartMember(content),
      declaration,
      Value(String("OK")),
    ]),
    Some((DanglingNamespaceDeclaration, 3)),
  )
}
