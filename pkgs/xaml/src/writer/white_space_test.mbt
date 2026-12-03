// The scenarios of `xaml-text-writer` on white space and on text that element form loses.

///|
let panel : @nodes.XamlTypeName = ui("Panel")

///|
let paragraph : @nodes.XamlTypeName = ui("Paragraph")

///|
/// A `Paragraph` with `items` in its white-space significant collection.
fn inlines(items : Array[Array[@nodes.XamlNode]]) -> Array[@nodes.XamlNode] {
  object(paragraph, [prop(paragraph, "Inlines", [got(items)])])
}

///|
fn space(value : String) -> Array[@nodes.XamlNode] {
  member_of(
    Directive(
      namespace_uri="http://www.w3.org/XML/1998/namespace",
      name="space",
    ),
    [text(value)],
  )
}

///|
test "preserved white space" {
  expect_written(
    object(button, [prop(button, "Content", [text("  OK")])]),
    "<Button xml:space=\"preserve\">  OK</Button>",
  )
  expect_written(
    object(button, [prop(button, "Content", [text("a\rb")])]),
    "<Button xml:space=\"preserve\">a&#xD;b</Button>",
  )
  expect_written(
    object(button, [prop(button, "Content", [text("a b")])]),
    "<Button>a b</Button>",
  )
  expect_written(
    object(button, [prop(button, "Content", [text("   ")])]),
    "<Button Content=\"   \"/>",
  )
  expect_written(
    object(button, [space("default"), prop(button, "Content", [text("  OK")])]),
    "<Button xml:space=\"default\" Content=\"  OK\"/>",
  )
  expect_written(
    object(panel, [
      space("preserve"),
      prop(panel, "Child", [label]),
      prop(panel, "Tag", [text("  a")]),
    ]),
    "<Panel xml:space=\"preserve\"><Panel.Child><Label/></Panel.Child><Panel.Tag>  a</Panel.Tag></Panel>",
  )
  expect_written(
    object(panel, [
      prop(panel, "Child", [label]),
      prop(panel, "Tag", [text("  a")]),
    ]),
    "<Panel xml:space=\"preserve\"><Panel.Child><Label/></Panel.Child><Panel.Tag>  a</Panel.Tag></Panel>",
  )
  // Braces cannot hold a get object, so no attribute can follow.
  expect_failure(
    [
      ..standard,
      ..object(panel, [
        space("default"),
        prop(panel, "Children", [got([label])]),
        prop(panel, "Tag", [text("  a")]),
      ]),
    ],
    16,
    ["white space"],
  )
}

///|
test "white space between items" {
  let line_break = object(ui("LineBreak"), [])
  let run = object(ui("Run"), [])
  expect_written(
    inlines([text("a "), line_break]),
    "<Paragraph xml:space=\"preserve\">a <LineBreak/></Paragraph>",
  )
  expect_written(
    inlines([run, text("a  b")]),
    "<Paragraph xml:space=\"preserve\"><Run/>a  b</Paragraph>",
  )
  expect_written(
    inlines([text("a "), run, text(" "), run]),
    "<Paragraph>a <Run/> <Run/></Paragraph>",
  )
  // The first white space is read only before an element that is not empty.
  expect_written(
    object(paragraph, [
      space("preserve"),
      prop(paragraph, "Inlines", [got([text(" "), run])]),
    ]),
    "<Paragraph xml:space=\"preserve\"> <Run></Run></Paragraph>",
  )
}

///|
test "a child keeps the white space setting" {
  let child = object(button, [prop(button, "Content", [text("  b")])])
  expect_written(
    object(panel, [prop(panel, "Children", [got([text("  a"), child])])]),
    "<Panel xml:space=\"preserve\">  a<Button>  b</Button></Panel>",
  )
}

///|
test "text that element form loses" {
  let list = local_type("StringList")
  expect_failure(
    [..standard, ..object(list, [directive("_Items", [text("a"), text("b")])])],
    6,
    ["one value"],
  )
  expect_failure(
    [
      ..standard,
      ..object(panel, [
        prop(panel, "Children", [got([label])]),
        prop(panel, "Tag", [text("")]),
      ]),
    ],
    13,
    ["empty text"],
  )
  // The reader takes any type in braces, so the empty text can stay an attribute here.
  expect_written(
    object(panel, [
      prop(panel, "Child", [label]),
      prop(panel, "Tag", [text("")]),
    ]),
    "<Panel Child=\"{Label}\" Tag=\"\"/>",
  )
}

///|
test "white space beside the element of a key" {
  let initialization = directive("_Initialization", [text("\t")])
  let number = object(@schema.int32_type, [
    directive("_Initialization", [text("5")]),
  ])
  let key = directive("Key", [number])
  // White space before the element would be no text.
  let output = "<x:String xml:space=\"preserve\"><x:Key><x:Int32>5</x:Int32></x:Key>\t</x:String>"
  let nodes = object(@schema.string_type, [initialization, key])
  assert_eq(written(nodes), output)
  let found = read_text(document(output), fixture_context())
  assert_eq(
    found[standard.length():].to_owned(),
    object(@schema.string_type, [initialization, space("preserve"), key]),
  )
  // Without an attribute, the reader would give the key first.
  let list = local_type("ElementList")
  let items = directive("_Items", [nodes])
  assert_eq(
    written(object(list, [space("preserve"), items])),
    "<local:ElementList xml:space=\"preserve\">\{output}</local:ElementList>",
  )
  expect_failure(
    [
      ..standard,
      ..object(@schema.string_type, [
        space("default"),
        directive("_Initialization", [text("\t")]),
        key,
      ]),
    ],
    8,
    ["white space"],
  )
}

///|
test "empty initialization text" {
  let empty = [directive("_Initialization", [text("")])]
  expect_written(
    object(local_type("Point"), empty),
    "<local:Point></local:Point>",
  )
  let list = local_type("StringList")
  let output = written(
    object(list, [directive("_Items", [object(@schema.string_type, empty)])]),
  )
  inspect(
    output,
    content=(
      #|<local:StringList><x:String></x:String></local:StringList>
    ),
  )
  let trace = []
  let context = context_of([
    recorded_list(trace, list, item=@schema.string_type),
  ])
  ignore(load(context, output))
  assert_eq(trace, ["new StringList", "StringList adds \"\""])
  // `Button` has a zero-parameter constructor, so the reader gives a `Button` without members.
  expect_failure([..standard, ..object(button, empty)], 5, ["initialization"])
}
