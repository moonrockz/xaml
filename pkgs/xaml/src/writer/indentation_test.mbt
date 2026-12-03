// The scenarios of `xaml-text-writer` on indentation.

///|
/// Check that `root`, after the standard declarations, is written with indentation as the lines `output`, and
/// that reading them gives the same nodes.
fn expect_indented(
  root : Array[@nodes.XamlNode],
  output : Array[String],
) -> Unit raise {
  let found = written(root, indent=true)
  assert_eq(found, output.join("\n"))
  expect_same_nodes(document(found), [..standard, ..root], fixture_context())
}

///|
fn items(
  values : Array[Array[@nodes.XamlNode]],
) -> Array[Array[@nodes.XamlNode]] {
  [prop(ui("Panel"), "Children", [got(values)])]
}

///|
test "indented elements" {
  expect_indented(object(button, []), ["<Button/>"])
  expect_indented(object(panel, items([object(button, [])])), [
    "<Panel>", "  <Button/>", "</Panel>",
  ])
  expect_indented(
    object(
      panel,
      [
        prop(panel, "Child", [object(panel, items([object(button, []), label]))]),
        ..items([
          object(button, [prop(button, "Content", [text("a")])]),
          object(button, [prop(button, "Content", [label])]),
        ]),
      ],
    ),
    [
      "<Panel>", "  <Panel.Child>", "    <Panel>", "      <Button/>", "      <Label/>",
      "    </Panel>", "  </Panel.Child>", "  <Button>a</Button>", "  <Button>", "    <Label/>",
      "  </Button>", "</Panel>",
    ],
  )
  expect_indented(
    object(local_type("Holder"), [
      prop(local_type("Holder"), "Tags", [got([label, object(button, [])])]),
      directive("Arguments", [label, label]),
    ]),
    [
      "<local:Holder>", "  <local:Holder.Tags>", "    <Label/>", "    <Button/>",
      "  </local:Holder.Tags>", "  <x:Arguments>", "    <Label/>", "    <Label/>",
      "  </x:Arguments>", "</local:Holder>",
    ],
  )
}

///|
test "elements without content stay on one line" {
  expect_indented(
    object(panel, [
      prop(panel, "Child", []),
      prop(panel, "Children", [
        got([
          object(local_type("Point"), [directive("_Initialization", [text("")])]),
        ]),
      ]),
    ]),
    ["<Panel>", "  <Panel.Child/>", "  <local:Point></local:Point>", "</Panel>"],
  )
}

///|
test "no indentation where white space is content" {
  let run = object(ui("Run"), [])
  let nested = object(panel, items([object(button, [])]))
  // Mixed content.
  expect_indented(inlines([run, text("x")]), ["<Paragraph><Run/>x</Paragraph>"])
  expect_indented(object(panel, items([nested, text("x")])), [
    "<Panel><Panel><Button/></Panel>x</Panel>",
  ])
  // A white-space significant collection, and everything in it.
  expect_indented(inlines([run, nested]), [
    "<Paragraph><Run/><Panel><Button/></Panel></Paragraph>",
  ])
  let spaced = prop(local_type("Unknown"), "Items", [label, nested])
  expect_indented(object(local_type("Unknown"), [spaced]), [
    "<local:Unknown>", "  <local:Unknown.Items><Label/><Panel><Button/></Panel></local:Unknown.Items>",
    "</local:Unknown>",
  ])
  // A type that is not registered.
  expect_indented(
    object(ui("Slider"), [directive("_UnknownContent", [label, nested])]),
    ["<Slider><Label/><Panel><Button/></Panel></Slider>"],
  )
  // A preserved scope, and a child that ends it.
  let ended = object(panel, [space("default"), ..items([object(button, [])])])
  expect_indented(object(panel, [space("preserve"), ..items([ended])]), [
    "<Panel xml:space=\"preserve\"><Panel xml:space=\"default\"><Button/></Panel></Panel>",
  ])
}

///|
test "added white space setting turns indentation off" {
  expect_indented(
    object(panel, [
      prop(panel, "Child", [object(panel, items([object(button, [])]))]),
      prop(panel, "Tag", [text(" a")]),
    ]),
    [
      "<Panel xml:space=\"preserve\"><Panel.Child><Panel><Button/></Panel></Panel.Child><Panel.Tag> a</Panel.Tag></Panel>",
    ],
  )
}
