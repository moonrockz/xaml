// The names of types registered with the `Extension` suffix, which documents can leave out.

///|
/// A markup extension that has the members of the `xaml-markup-extensions` fixtures.
fn extension_type(
  name : String,
  type_parameters~ : Array[String] = [],
) -> @schema.XamlTypeDefinition {
  with_members(
    @schema.XamlTypeDefinition::new(local_uri, name, type_parameters~)
    .add_constructor([], (_, _) => Null)
    .markup_extension((_, _) => Null),
    [
      ("Count", @schema.int32_type),
      ("Next", @schema.object_type),
      ("Text", @schema.string_type),
    ],
  )
}

///|
test "an element name can leave out the Extension suffix" {
  let context = fixture_context(more=[extension_type("EchoExtension")])
  assert_eq(tree("<local:Echo/>", context~), "local:EchoExtension")
  assert_eq(tree("<local:EchoExtension/>", context~), "local:EchoExtension")
  assert_eq(tree("<x:Null/>", context~), "x:NullExtension")
  assert_eq(tree("<local:Missing/>", context~), "local:Missing")
}

///|
test "an element name is the name without a suffix first" {
  let context = fixture_context(more=[
    extension_type("EchoExtension"),
    extension_type("Echo"),
  ])
  assert_eq(tree("<local:Echo/>", context~), "local:Echo")
  assert_eq(tree("<local:EchoExtension/>", context~), "local:EchoExtension")
}

///|
test "the owner of a member can leave out the Extension suffix" {
  let context = fixture_context(more=[extension_type("EchoExtension")])
  let expected =
    #|local:EchoExtension
    #|  local:EchoExtension.Count:
    #|    "1"
  assert_eq(tree("<local:Echo local:Echo.Count=\"1\"/>", context~), expected)
  assert_eq(
    tree(
      "<local:Echo><local:Echo.Count>1</local:Echo.Count></local:Echo>",
      context~,
    ),
    expected,
  )
}

///|
test "generic names and type arguments can leave out the Extension suffix" {
  let context = fixture_context(more=[
    extension_type("EchoExtension"),
    extension_type("PickExtension", type_parameters=["T"]),
  ])
  assert_eq(
    tree("<local:Pick x:TypeArguments=\"local:Echo\"/>", context~),
    "local:PickExtension(local:EchoExtension)",
  )
  assert_eq(
    tree(
      "<local:Pick x:TypeArguments=\"x:String\" local:Pick.Count=\"1\"/>",
      context~,
    ),
    (
      #|local:PickExtension(x:String)
      #|  local:PickExtension(x:String).Count:
      #|    "1"
    ),
  )
  // A type with an unknown type argument is unknown, so its name stays as written.
  assert_eq(
    tree("<local:Pick x:TypeArguments=\"local:Missing\"/>", context~),
    "local:Pick(local:Missing)",
  )
}
