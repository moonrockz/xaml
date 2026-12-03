// The scenarios of `xaml-text-writer` on documents that are read, written and read again, and on deep ones.

///|
test "round trip of property elements, collections and markup extensions" {
  let text =
    #|<Panel Width="3" Tag="{local:Echo &quot;a, b&quot;, Next={x:Null}}"><Panel.Child><local:Pair x:TypeArguments="x:String, Label"><local:Pair.First><Button Content="{local:Echo c}"/></local:Pair.First></local:Pair></Panel.Child><Button xml:space="preserve">  a  b </Button><Paragraph>a <Run>b</Run> c</Paragraph></Panel>
  expect_round_trip(text, text)
}

///|
test "declaration order is not compared" {
  let text =
    #|<Button xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" xmlns="urn:ui"/>
  let context = fixture_context()
  let nodes = read_text(text, context)
  let output = write_all(nodes, context~)
  inspect(
    output,
    content=(
      #|<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"/>
    ),
  )
  expect_same_nodes(output, nodes, context)
}

///|
test "a document with an unknown member stays as it is" {
  let text =
    #|<Button xmlns="urn:ui" Colour="Red"/>
  let context = fixture_context()
  let nodes = read_text(text, context)
  assert_eq(write_all(nodes, context~), text)
  inspect(
    show(nodes),
    content=(
      #|namespace declaration "" = "urn:ui"
      #|start object {urn:ui}Button
      #|  start member {urn:ui}Button.Colour
      #|    value String("Red")
    ),
  )
}

///|
test "a document after markup compatibility" {
  let context = fixture_context()
  let nodes = read_text(
    "<Panel xmlns=\"urn:ui\" xmlns:local=\"urn:local\" xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:d=\"urn:design\" xmlns:v2=\"urn:v2\" mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\" d:DesignWidth=\"100\"><d:Note/><mc:AlternateContent><mc:Choice Requires=\"v2\"><v2:Slider/></mc:Choice><mc:Choice Requires=\"local\"><Paragraph>left <d:Group xmlns:w=\"urn:w\"> inner<w:Thing/></d:Group> right</Paragraph></mc:Choice><mc:Fallback><Label/></mc:Fallback></mc:AlternateContent></Panel>",
    context,
  )
  let text = write_all(nodes, context~)
  inspect(
    text,
    content=(
      #|<Panel xmlns="urn:ui" xmlns:d="urn:design" xmlns:local="urn:local" xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" xmlns:v2="urn:v2"><Paragraph>left inner<p:Thing xmlns:p="urn:w"/> right</Paragraph></Panel>
    ),
  )
  expect_same_nodes(text, nodes, context)
}

///|
test "a document that declares the prefix xml" {
  let context = fixture_context()
  let nodes = read_text(
    "<Button xmlns=\"urn:ui\" xmlns:xml=\"http://www.w3.org/XML/1998/namespace\" xml:lang=\"en\"/>",
    context,
  )
  let text = write_all(nodes, context~)
  inspect(
    text,
    content=(
      #|<Button xmlns="urn:ui" xml:lang="en"/>
    ),
  )
  assert_true(read_text(text, context) == nodes)
}

///|
test "added preservation" {
  let context = fixture_context()
  let nodes = read_text(document("<Button Content=\"  OK\"/>"), context)
  let found = read_text(write_all(nodes, context~), context)
  assert_eq(
    found,
    [
      ..nodes[:nodes.length() - 4],
      ..space("preserve"),
      ..nodes[nodes.length() - 4:],
    ],
  )
}

///|
test "positional expansion gives other nodes" {
  let context = fixture_context(more=[countable_echo()])
  let output = written(listed(echo([positional([text("a")])])), context~)
  inspect(
    output,
    content=(
      #|<local:ElementList><local:Echo Count="a"/></local:ElementList>
    ),
  )
  let echo_type = local_type("EchoExtension")
  assert_eq(
    comparable(read_text(document(output), context), context),
    [..listed(echo([prop(echo_type, "Count", [text("a")])]))],
  )
}

///|
/// Forms that the property test found: a member has to have the one form that keeps its neighbors as they are.
test "members between texts" {
  let string = @schema.string_type
  let mixed = text_type(local_type("Mixed"))
  let context = fixture_context(more=[
    with_members(mixed.add_constructor([], (_, _) => Null), [
      ("Name", string),
      ("Tag", @schema.object_type),
    ])
    .aliased_member(Name, "Name")
    .collection((_, _) => ()),
  ])
  // An element keeps the texts apart.
  expect_round_trip(
    "<local:Mixed>b<local:Mixed.Name>c</local:Mixed.Name>a</local:Mixed>",
    "<local:Mixed>b<local:Mixed.Name>c</local:Mixed.Name>a</local:Mixed>",
    context~,
  )
  // The element of `Name` would need the constructor, and `a` would be an item.
  expect_round_trip(
    "<local:Mixed Name=\"{Label}\"><Dock.Side>b</Dock.Side>a</local:Mixed>",
    "<local:Mixed Name=\"{Label}\"><Dock.Side>b</Dock.Side>a</local:Mixed>",
    context~,
  )
  // White space is only read directly before the end tag.
  expect_round_trip(
    "<x:String xml:space=\"preserve\" Panel.Tag=\"{Label}\">  </x:String>",
    "<x:String xml:space=\"preserve\" Panel.Tag=\"{Label}\">  </x:String>",
    context~,
  )
}

///|
/// The reader gives the element of `x:Key` after the attributes, unless a construction directive in an element comes
/// before it.
test "attributes and the element of a key" {
  let point = local_type("Point")
  // The declaration keeps the key out of braces.
  let key = directive("Key", [[declare_ns("d", "urn:d"), ..label]])
  let spaces = directive("_Initialization", [text("   ")])
  let arguments = directive("Arguments", [])
  let factory = directive("FactoryMethod", [text("f")])
  let uid = directive("Uid", [text("u")])
  let side = attached(ui("Dock"), "Side", [text("1")])
  let expect_failure = (
    members : Array[Array[@nodes.XamlNode]],
    node : Int32,
    name : String,
  ) => {
    expect_failure(
      [..standard, ..object(point, members)],
      standard.length() + node,
      [name],
    )
  }
  // White space is only text behind the key, which then needs an attribute, but not one after it.
  expect_failure([spaces, key, side], 2, "white space")
  expect_failure([spaces, key, side, uid], 2, "white space")
  expect_written(
    object(point, [spaces, key]),
    "<local:Point xml:space=\"preserve\"><x:Key><Label xmlns:d=\"urn:d\"/></x:Key>   </local:Point>",
  )
  // The attribute `x:Uid` can move, but not the key.
  expect_failure([key, arguments, uid], 1, "Key after the members")
  expect_written(
    object(point, [factory, key, arguments, uid]),
    "<local:Point x:Uid=\"u\"><x:FactoryMethod>f</x:FactoryMethod><x:Key><Label xmlns:d=\"urn:d\"/></x:Key><x:Arguments/></local:Point>",
  )
  expect_written(
    object(point, [factory, key, spaces]),
    "<local:Point xml:space=\"preserve\"><x:FactoryMethod>f</x:FactoryMethod><x:Key><Label xmlns:d=\"urn:d\"/></x:Key>   </local:Point>",
  )
}

///|
test "members that the content leaves out" {
  let panel = ui("Panel")
  let empty = prop(panel, "Children", [got([])])
  let name = prop(panel, "Name", [text("n")])
  let factory = directive("FactoryMethod", [text("f")])
  let output = written(object(panel, [name, empty, factory]))
  inspect(
    output,
    content=(
      #|<Panel><Panel.Name>n</Panel.Name><x:FactoryMethod>f</x:FactoryMethod></Panel>
    ),
  )
  expect_same_nodes(
    document(output),
    [..standard, ..object(panel, [name, factory])],
    fixture_context(),
  )
  // Only a get object without any member is nothing.
  let count = prop(local_type("ElementList"), "Count", [text("1")])
  expect_failure(
    [
      ..standard,
      ..object(panel, [
        prop(panel, "Children", [[GetObject, ..count, EndObject]]),
      ]),
    ],
    standard.length() + 3,
    ["a get object"],
  )
}

///|
test "only directives move" {
  // An element `local:Pair.First` would be a member of another type.
  let pair = local_type("Pair", type_arguments=[
    local_type("Missing", type_arguments=[@schema.string_type]),
    button,
  ])
  expect_failure(
    [
      ..standard,
      ..object(pair, [
        directive("_UnknownContent", [text("a")]),
        prop(pair, "First", [text("b")]),
      ]),
    ],
    standard.length() + 4,
    ["Pair.First", "element"],
  )
}

///|
let deep : Int32 = 100000

///|
test "deep nesting" {
  let border = ui("Border")
  let root : Array[@nodes.XamlNode] = []
  for _ in 0..<deep {
    root.push(StartObject(border))
    root.push(StartMember(Member(owner=border, name="Child")))
  }
  root.push(Value(String("a")))
  for _ in 0..<deep {
    root.push(EndMember)
    root.push(EndObject)
  }
  let nodes = [..standard, ..root]
  let context = fixture_context()
  for mode in [@writer.RoundTrip, SystemXaml] {
    let output = write_all(nodes, context~, mode~)
    let found = read_text(output, context, max_depth=deep + 10)
    assert_true(
      found.length() == nodes.length() && found[3:] == nodes[3:],
      msg="other nodes",
    )
  }
}

///|
test "deep markup extensions" {
  let echo_type = local_type("EchoExtension")
  let value : Array[@nodes.XamlNode] = []
  for _ in 0..<deep {
    value.push(StartObject(echo_type))
    value.push(StartMember(Member(owner=echo_type, name="Next")))
  }
  value.push(Value(String("a")))
  for _ in 0..<deep {
    value.push(EndMember)
    value.push(EndObject)
  }
  let context = fixture_context()
  for mode in [@writer.RoundTrip, SystemXaml] {
    let output = written(tagged(value), context~, mode~)
    assert_true(
      output.has_prefix(
        "<Button Tag=\"{local:Echo Next={local:Echo Next={local:Echo",
      ),
    )
    assert_true(output.has_suffix("Next=a" + "}".repeat(deep) + "\"/>"))
  }
}

///|
test "many members" {
  // Only an attribute gives the positional parameter of a type that is not an extension.
  let attributes = StringBuilder()
  for number in 0..<10000 {
    attributes.write_string(" M\{number}=\"{Label a}\"")
  }
  let text = "<Panel\{attributes.to_string()}/>"
  let context = fixture_context()
  let nodes = read_text(document(text), context)
  assert_true(write_all(nodes, context~) == document(text), msg="other text")
}

///|
/// The streams hold `many` namespaces, so a search through them for each name takes minutes.
test "many namespaces" {
  let many = 5000
  let context = fixture_context()
  let panel = ui("Panel")
  let node = (number : Int32) => {
    @nodes.XamlTypeName::new("urn:n\{number}", "Node")
  }
  let children = object(panel, [
    prop(panel, "Children", [got(Array::makei(many, i => object(node(i), [])))]),
  ])
  let declared = [
    ..Array::makei(many, i => declare_ns("n\{i}", "urn:n\{i}")),
    ..children,
  ]
  let chain : Array[@nodes.XamlNode] = []
  for number in 0..<many {
    chain.push(StartObject(node(number)))
    chain.push(StartMember(Member(owner=node(number), name="Next")))
  }
  chain.push(Value(String("a")))
  for _ in 0..<many {
    chain.push(EndMember)
    chain.push(EndObject)
  }
  for nodes in [children, declared, chain] {
    for mode in [@writer.RoundTrip, SystemXaml] {
      let output = write_all(nodes, context~, mode~)
      let found = read_text(output, context, max_depth=many + 10)
      assert_true(
        comparable(found, context) == comparable(nodes, context),
        msg="other nodes",
      )
    }
  }
}

///|
/// Each text needs an attribute, and the object before it would be an element.
test "many members with white space" {
  let members = StringBuilder()
  for number in 0..<5000 {
    members.write_string(" Q\{number}=\"{Label}\" P\{number}=\" a \"")
  }
  let source = document("<Panel xml:space=\"default\"\{members.to_string()}/>")
  let context = fixture_context()
  let nodes = read_text(source, context)
  assert_true(write_all(nodes, context~) == source, msg="other text")
  // No attribute before the text helps it.
  let list = local_type("InlineList")
  let nodes = object(
    list,
    [
      ..Array::makei(5000, i => attached(ui("Dock"), "Q\{i}", [label])),
      directive("_Items", [text("   ")]),
    ],
  )
  expect_failure(
    [..standard, ..nodes],
    standard.length() + nodes.length() - 3,
    ["white space"],
    context~,
  )
}

///|
test "many members of a generic type" {
  let many = 2000
  let bag = with_members(
    plain_type(local_type("Bag"), parameters=["T"]),
    Array::makei(many, i => ("M\{i}", @schema.object_type)),
  )
  let context = fixture_context(more=[bag])
  let name = local_type("Bag", type_arguments=[@schema.string_type])
  let nodes = [
    ..standard,
    ..object(name, Array::makei(many, i => prop(name, "M\{i}", [text("v")]))),
  ]
  for mode in [@writer.RoundTrip, SystemXaml] {
    let output = write_all(nodes, context~, mode~)
    assert_true(read_text(output, context)[3:] == nodes[3:], msg="other nodes")
  }
  let dotted = Array::makei(many, i => " local:Bag.M\{i}=\"v\"").join("")
  let text = document("<local:Bag x:TypeArguments=\"x:String\"\{dotted}/>")
  assert_true(read_text(text, context)[3:] == nodes[3:], msg="other nodes")
}
