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
