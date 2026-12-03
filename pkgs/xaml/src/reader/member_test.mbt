// Which member an attribute or a property element names.

///|
/// `ContentControl` with the member `Content` and the attached member `Hint`, `Link`, which derives
/// from it, and types of which two members or two types share a name.
fn control_context() -> @schema.SchemaContext raise {
  let object = @schema.object_type
  fixture_context(
    more=[
      ..generic_types(),
      with_members(plain_type(ui_type("ContentControl"), content="Content"), [
        ("Content", object),
      ]).add_attached_member("Hint", value_type=object),
      plain_type(ui_type("Link")).base_type(ui_type("ContentControl")),
      // The same name as an instance member and an attached member.
      with_members(plain_type(ui_type("TextElement")), [("FontSize", object)]).add_attached_member(
        "FontSize",
        value_type=object,
      ),
      // A type without type parameters that shares the name of a generic one.
      plain_type(local_type("List")).add_attached_member(
        "Sort",
        value_type=object,
      ),
    ],
  )
}

///|
test "qualified inherited member" {
  let context = control_context()
  let expected =
    #|Link
    #|  ContentControl.Content:
    #|    "OK"
  assert_eq(tree("<Link ContentControl.Content=\"OK\"/>", context~), expected)
  assert_eq(tree("<Link Link.Content=\"OK\"/>", context~), expected)
  assert_eq(tree("<Link Content=\"OK\"/>", context~), expected)
  assert_eq(
    tree(
      "<Link><ContentControl.Content>OK</ContentControl.Content></Link>",
      context~,
    ),
    expected,
  )
}

///|
test "qualified attached member on an unrelated type" {
  assert_eq(
    tree("<Button Grid.Row=\"1\"/>"),
    (
      #|Button
      #|  attached Grid.Row:
      #|    "1"
    ),
  )
}

///|
test "a qualified name prefers the instance member only on an object of the owner" {
  let context = control_context()
  assert_eq(
    tree("<TextElement TextElement.FontSize=\"1\"/>", context~),
    (
      #|TextElement
      #|  TextElement.FontSize:
      #|    "1"
    ),
  )
  assert_eq(
    tree("<Button TextElement.FontSize=\"1\"/>", context~),
    (
      #|Button
      #|  attached TextElement.FontSize:
      #|    "1"
    ),
  )
  // An attached member of an owner that the object is, and an instance member of one that it is not.
  assert_eq(
    tree("<Link ContentControl.Hint=\"1\" Panel.Background=\"2\"/>", context~),
    (
      #|Link
      #|  attached ContentControl.Hint:
      #|    "1"
      #|  attached Panel.Background:
      #|    "2"
    ),
  )
}

///|
test "qualified member of a generic element" {
  let context = control_context()
  let expected =
    #|local:List(x:String)
    #|  local:List(x:String).Capacity:
    #|    "4"
  assert_eq(
    tree(
      "<local:List x:TypeArguments=\"x:String\" local:List.Capacity=\"4\"/>",
      context~,
    ),
    expected,
  )
  assert_eq(
    tree(
      "<local:List x:TypeArguments=\"x:String\"><local:List.Capacity>4</local:List.Capacity></local:List>",
      context~,
    ),
    expected,
  )
}

///|
test "the owner of an unprefixed qualified name is in the default namespace" {
  // Only `local:Line` is registered, so `Line` in the default namespace is another, unknown type.
  let context = fixture_context(more=[
    @schema.XamlTypeDefinition::new(local_uri, "Line", type_parameters=["T"])
    |> with_members([("Capacity", @schema.int32_type)]),
  ])
  assert_eq(
    tree(
      "<local:Line x:TypeArguments=\"x:String\" Line.Capacity=\"4\"/>",
      context~,
    ),
    (
      #|local:Line(x:String)
      #|  attached Line.Capacity:
      #|    "4"
    ),
  )
}

///|
test "non-generic owner of the same name" {
  let context = control_context()
  assert_eq(
    tree(
      "<local:List x:TypeArguments=\"x:String\" local:List.Sort=\"Up\"/>",
      context~,
    ),
    (
      #|local:List(x:String)
      #|  attached local:List.Sort:
      #|    "Up"
    ),
  )
  // A member that neither type has belongs to the type of the element.
  assert_eq(
    tree(
      "<local:List x:TypeArguments=\"x:String\" local:List.Colour=\"Red\"/>",
      context~,
    ),
    (
      #|local:List(x:String)
      #|  local:List(x:String).Colour:
      #|    "Red"
    ),
  )
}

///|
test "unqualified attachable member" {
  let context = control_context()
  assert_eq(
    tree("<Grid Row=\"0\"/>", context~),
    (
      #|Grid
      #|  attached Grid.Row:
      #|    "0"
    ),
  )
  assert_eq(
    tree("<TextElement FontSize=\"1\"/>", context~),
    (
      #|TextElement
      #|  TextElement.FontSize:
      #|    "1"
    ),
  )
}

///|
test "a prefixed attribute in the namespace of its element" {
  assert_eq(
    tree("<local:Box local:Width=\"1\" local:Colour=\"2\"/>"),
    (
      #|local:Box
      #|  local:Box.Width:
      #|    "1"
      #|  local:Box.Colour:
      #|    "2"
    ),
  )
  // In another namespace it is a directive of that namespace.
  assert_eq(
    tree("<Button local:Width=\"1\"/>"),
    (
      #|Button
      #|  directive local:Width:
      #|    "1"
    ),
  )
}

///|
test "two spellings of one member" {
  assert_eq(
    tree("<Button Content=\"A\" Button.Content=\"B\"/>"),
    (
      #|Button
      #|  Button.Content:
      #|    "A"
      #|  Button.Content:
      #|    "B"
    ),
  )
}

///|
test "two spellings of one event" {
  let context = fixture_context(more=[
    plain_type(local_type("Link")).add_event_member("Click", adder=(
      _,
      _,
      _,
      _,
      _,
    ) => ()),
  ])
  assert_eq(
    tree("<local:Link Click=\"A\" local:Link.Click=\"B\"/>", context~),
    (
      #|local:Link
      #|  local:Link.Click:
      #|    "A"
      #|  local:Link.Click:
      #|    "B"
    ),
  )
}

///|
test "a member set as an attribute and as an element" {
  assert_eq(
    tree("<Button Content=\"A\"><Button.Content>B</Button.Content></Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    "A"
      #|  Button.Content:
      #|    "B"
    ),
  )
}

///|
test "unknown members" {
  let writer = @nodes.NodeListWriter::new()
  let text = "<Button xmlns=\"urn:ui\" Colour=\"Red\"/>"
  @nodes.transfer(@reader.XamlTextReader::new(text, fixture_context()), writer)
  guard writer.nodes() is Some(nodes) else { fail("no node list") }
  assert_eq(nodes.iter().collect(), [
    NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
    StartObject(ui_type("Button")),
    StartMember(Member(owner=ui_type("Button"), name="Colour")),
    Value(String("Red")),
    EndMember,
    EndObject,
  ])
  assert_eq(
    tree("<Button Colour=\"Red\"/>"),
    (
      #|Button
      #|  Button.Colour:
      #|    "Red"
    ),
  )
  assert_eq(
    tree("<Button Button.Colour=\"Red\" Grid.Span=\"2\"/>"),
    (
      #|Button
      #|  Button.Colour:
      #|    "Red"
      #|  attached Grid.Span:
      #|    "2"
    ),
  )
  let context = control_context()
  assert_eq(
    tree(
      "<Link ContentControl.Colour=\"Red\" x:Object.Size=\"1\" Other.Size=\"2\"/>",
      context~,
    ),
    (
      #|Link
      #|  ContentControl.Colour:
      #|    "Red"
      #|  x:Object.Size:
      #|    "1"
      #|  attached Other.Size:
      #|    "2"
    ),
  )
}

///|
test "members of an unknown type" {
  assert_eq(
    tree(
      "<Slider Slider.Value=\"1\" x:Object.Size=\"2\" Grid.Row=\"3\"><Slider.Ticks>4</Slider.Ticks></Slider>",
    ),
    (
      #|Slider
      #|  Slider.Value:
      #|    "1"
      #|  x:Object.Size:
      #|    "2"
      #|  attached Grid.Row:
      #|    "3"
      #|  Slider.Ticks:
      #|    "4"
    ),
  )
}

///|
test "an event forces the constructor, an attached member does not" {
  let context = fixture_context(more=[
    plain_type(local_type("Link"), converts=true).add_event_member("Click", adder=(
      _,
      _,
      _,
      _,
      _,
    ) => ()),
  ])
  assert_eq(
    tree("<local:Link Click=\"A\">b</local:Link>", context~),
    (
      #|local:Link
      #|  local:Link.Click:
      #|    "A"
      #|  directive x:_UnknownContent:
      #|    "b"
    ),
  )
  assert_eq(
    tree(
      "<local:Link Grid.Row=\"1\"><Grid.Column>2</Grid.Column>b</local:Link>",
      context~,
    ),
    (
      #|local:Link
      #|  attached Grid.Row:
      #|    "1"
      #|  attached Grid.Column:
      #|    "2"
      #|  directive x:_Initialization:
      #|    "b"
    ),
  )
}

///|
/// The first `.` ends the owner, as in `XamlXmlReader` (checked with .NET 10).
test "names with more than one dot" {
  let text = "<Button A.B.=\"1\" Button.A.B=\"2\" A..B=\"3\"/>"
  let writer = @nodes.NodeListWriter::new()
  let reader = @reader.XamlTextReader::new(document(text), fixture_context())
  @nodes.transfer(reader, writer)
  guard writer.nodes() is Some(nodes) else { fail("no node list") }
  let names = nodes
    .iter()
    .filter_map(node => {
      if node is StartMember(name) {
        Some(name)
      } else {
        None
      }
    })
    .collect()
  assert_eq(names, [
    Attached(owner=ui_type("A"), name="B."),
    Member(owner=ui_type("Button"), name="A.B"),
    Attached(owner=ui_type("A"), name=".B"),
  ])
  assert_eq(
    tree("<Button Tag=\"{local:Echo A.B.=1}\"><A.B.>2</A.B.></Button>"),
    (
      #|Button
      #|  Button.Tag:
      #|    local:Echo
      #|      attached A.B.:
      #|        "1"
      #|  attached A.B.:
      #|    "2"
    ),
  )
}
