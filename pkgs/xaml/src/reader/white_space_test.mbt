// White space in element content: which text is content, its normalization and `xml:space`.

///|
/// The fixtures of the reader tests, and types with inline content as WPF has them.
fn inline_context() -> @schema.SchemaContext raise {
  let inlines = local_type("InlineList")
  fixture_context(more=[
    plain_type(inlines)
    .collection((_, _) => (), item_type=@schema.object_type)
    .whitespace_significant_collection(),
    plain_type(ui_type("Paragraph"), content="Inlines").add_member(
      "Inlines",
      value_type=inlines,
      getter=_ => Null,
    ),
    // The same collection in a member that can be set.
    with_members(plain_type(ui_type("Span"), content="Inlines"), [
      ("Inlines", inlines),
    ]),
    with_members(plain_type(ui_type("Run"), content="Text"), [
      ("Text", @schema.string_type),
    ]),
    with_members(plain_type(ui_type("Caption"), content="Text"), [
      ("Text", @schema.string_type),
    ]),
    plain_type(ui_type("LineBreak")).trim_surrounding_whitespace(),
    // A content property of a type that is not registered.
    with_members(plain_type(ui_type("Shell"), content="Body"), [
      ("Body", local_type("Missing")),
    ]),
  ])
}

///|
test "collapsed and trimmed text" {
  let content = (text : String) => {
    let shown = tree("<Button>\{text}</Button>")
    shown.strip_prefix("Button\n  Button.Content:\n    ").unwrap().to_owned()
  }
  assert_eq(content("  Save\n   all  "), "\"Save all\"")
  assert_eq(content("\r\n\tSave\t\r\n\r\nall\n"), "\"Save all\"")
  assert_eq(content("a&#13;&#10;&#9;&#32;b"), "\"a b\"")
  assert_eq(content("a <!-- --> b"), "\"a b\"")
  assert_eq(content(" <!-- --> a<![CDATA[ ]]> "), "\"a\"")
  assert_eq(content("<![CDATA[  a  b  ]]>"), "\"a b\"")
  // `XamlText.Paste`: a piece of text that is only white space is nothing beside another piece.
  assert_eq(content("a<!-- --> <!-- -->b"), "\"ab\"")
  assert_eq(content("a<![CDATA[ ]]>b"), "\"ab\"")
  assert_eq(content("a&amp; &amp;b"), "\"a& &b\"")
  // Only space, tab, LF and CR are white space.
  assert_eq(content("\u{A0}a\u{A0}\u{3000}"), "\"\u{A0}a\u{A0}\u{3000}\"")
  assert_eq(content("日本\n語"), "\"日本 語\"")
  assert_eq(content("日本\n 語"), "\"日本 語\"")
  assert_eq(content("😀 \n 😀"), "\"😀 😀\"")
}

///|
test "text around objects" {
  let shown = tree("<Panel>\n  a\n  b <Button/> c\n  <Button/>d </Panel>")
  assert_eq(
    shown,
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "a b "
      #|        Button
      #|        " c "
      #|        Button
      #|        "d"
    ),
  )
}

///|
test "text before a property element ends" {
  assert_eq(
    tree("<Panel> a <Panel.Background/> b </Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "a"
      #|  Panel.Background:
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "b"
    ),
  )
  assert_eq(
    tree("<Panel><Panel.Children> a <Button/> b </Panel.Children></Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "a "
      #|        Button
      #|        " b"
    ),
  )
}

///|
test "white space in collections" {
  let expected =
    #|Panel
    #|  Panel.Children:
    #|    get object
    #|      directive x:_Items:
    #|        Button
    #|        Button
  assert_eq(tree("<Panel> <Button/> <Button/> </Panel>"), expected)
  assert_eq(
    tree(
      "<Panel><Panel.Children> <Button/>\n<Button/> </Panel.Children></Panel>",
    ),
    expected,
  )
  assert_eq(
    tree("<local:ElementList> <Button/> <Button/> </local:ElementList>"),
    (
      #|local:ElementList
      #|  directive x:_Items:
      #|    Button
      #|    Button
    ),
  )
}

///|
/// The items of `text` in a significant collection: in `Paragraph`, in its property element and in the
/// collection itself, with `attributes` on the root element.
fn expect_inlines(
  text : String,
  expected : Array[String],
  attributes~ : String = "",
) -> Unit raise {
  let context = inline_context()
  let lines = (indent : Int32) => {
    let before = "\n" + " ".repeat(indent)
    expected
    .map(item => before + item.replace_all(old="\n", new=before))
    .join("")
  }
  let space = if attributes == "" {
    ""
  } else {
    "\n  directive {http://www.w3.org/XML/1998/namespace}space:\n    \"preserve\""
  }
  let held = "\{space}\n  Paragraph.Inlines:\n    get object\n      directive x:_Items:\{lines(8)}"
  assert_eq(
    tree("<Paragraph\{attributes}>\{text}</Paragraph>", context~),
    "Paragraph\{held}",
  )
  assert_eq(
    tree(
      "<Paragraph\{attributes}><Paragraph.Inlines>\{text}</Paragraph.Inlines></Paragraph>",
      context~,
    ),
    "Paragraph\{held}",
  )
  assert_eq(
    tree("<local:InlineList\{attributes}>\{text}</local:InlineList>", context~),
    "local:InlineList\{space}\n  directive x:_Items:\{lines(4)}",
  )
}

///|
test "white space in a significant collection" {
  expect_inlines("<Run/> <Run/>", ["Run", "\" \"", "Run"])
  expect_inlines("\n<Run/>\n\t<Run/>\r\n", ["Run", "\" \"", "Run"])
  expect_inlines(" a <Run/> b ", ["\"a \"", "Run", "\" b\""])
  expect_inlines("<Run/> <LineBreak/> <Run/>", ["Run", "LineBreak", "Run"])
  expect_inlines("<Run/> a <LineBreak/> b <Run/>", [
    "Run", "\" a\"", "LineBreak", "\"b \"", "Run",
  ])
  expect_inlines("<Run/> <!-- --> <Run/>", ["Run", "\" \"", "Run"])
  expect_inlines("a<!-- --> <Run/>", ["\"a\"", "Run"])
  expect_inlines("<Run/> <!-- -->a <!-- --> <Run/>", ["Run", "\"a \"", "Run"])
  // The object before is a child of the same member.
  expect_inlines("<Run/> <Button><LineBreak/></Button> a", [
    "Run", "\" \"", "Button\n  Button.Content:\n    LineBreak", "\" a\"",
  ])
}

///|
test "white space in a significant collection that can be set" {
  let context = inline_context()
  let expected =
    #|Span
    #|  Span.Inlines:
    #|    get object
    #|      directive x:_Items:
    #|        Run
    #|        " "
    #|        Run
  assert_eq(tree("<Span> <Run/> <Run/> </Span>", context~), expected)
  assert_eq(
    tree("<Span><Span.Inlines> <Run/> <Run/> </Span.Inlines></Span>", context~),
    expected,
  )
}

///|
test "white space beside an element that trims in any collection" {
  assert_eq(
    tree("<Panel>a <LineBreak/> b</Panel>", context=inline_context()),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "a"
      #|        LineBreak
      #|        "b"
    ),
  )
  // Namespace declarations do not change what the element is.
  assert_eq(
    tree(
      "<Panel>a <LineBreak xmlns:b=\"urn:b\"/> b</Panel>",
      context=inline_context(),
    ),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        "a"
      #|        xmlns:b=urn:b
      #|        LineBreak
      #|        "b"
    ),
  )
}

///|
test "white space in unknown content" {
  assert_eq(
    tree("<local:Nope><Button/> <Button/></local:Nope>"),
    (
      #|local:Nope
      #|  directive x:_UnknownContent:
      #|    Button
      #|    " "
      #|    Button
    ),
  )
  assert_eq(
    tree("<Button><Button.Nope> <Grid/> <Grid/> </Button.Nope></Button>"),
    (
      #|Button
      #|  Button.Nope:
      #|    Grid
      #|    " "
      #|    Grid
    ),
  )
  // Content of a known type without a place for content.
  assert_eq(
    tree("<local:Size> <Button/> <Button/> </local:Size>"),
    (
      #|local:Size
      #|  directive x:_UnknownContent:
      #|    Button
      #|    " "
      #|    Button
    ),
  )
}

///|
test "white space between property elements" {
  assert_eq(
    tree(
      "<Panel>\n <Panel.Background/>\n <Button/>\n <Panel.Tag> </Panel.Tag>\n</Panel>",
    ),
    (
      #|Panel
      #|  Panel.Background:
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|  Panel.Tag:
    ),
  )
}

///|
let preserved : String = "directive {http://www.w3.org/XML/1998/namespace}space:\n    \"preserve\""

///|
/// The tree of `<name xml:space="preserve">text</name>` without the directive.
fn preserved_tree(name : String, text : String) -> String raise {
  let shown = tree(
    "<\{name} xml:space=\"preserve\">\{text}</\{name}>",
    context=inline_context(),
  )
  guard shown.contains("\n  \{preserved}") else { fail(shown) }
  shown.replace(old="\n  \{preserved}", new="")
}

///|
test "preserved text" {
  assert_eq(
    preserved_tree("Button", "  Save\n all "),
    "Button\n  Button.Content:\n    \"  Save\n all \"",
  )
  assert_eq(
    preserved_tree("Button", "a&#13;b\r\nc"),
    "Button\n  Button.Content:\n    \"a\rb\nc\"",
  )
  assert_eq(
    preserved_tree("Button", " <!-- --> a <![CDATA[ ]]>"),
    "Button\n  Button.Content:\n    \"  a  \"",
  )
  assert_eq(
    preserved_tree("Panel", " a <LineBreak/> b "),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        " a "
      #|        LineBreak
      #|        " b "
    ),
  )
}

///|
test "xml:space is inherited until an element sets it" {
  let text = (attribute : String) => {
    let shown = tree(
      "<Panel xml:space=\"preserve\"><Button\{attribute}> a </Button> b </Panel>",
    )
    (shown.contains("\" a \""), shown.contains("\" b \""))
  }
  assert_eq(text(""), (true, true))
  assert_eq(text(" xml:space=\"preserve\""), (true, true))
  assert_eq(text(" xml:space=\"default\""), (false, true))
  // Any value but `preserve` is `default`, as in `XamlScanner`.
  assert_eq(text(" xml:space=\"Preserve\""), (false, true))
  // An attribute of an element without content is of no other element.
  let shown = tree("<Panel><Button xml:space=\"preserve\"/> a </Panel>")
  assert_true(shown.contains("\" a\""))
  // Property elements inherit it too.
  assert_true(
    preserved_tree("Button", "<Button.Content> a </Button.Content>").contains(
      "\" a \"",
    ),
  )
}

///|
test "preserved white space alone in a property element" {
  assert_eq(
    preserved_tree("Button", "<Button.Content> </Button.Content>"),
    "Button\n  Button.Content:\n    \" \"",
  )
  assert_eq(
    preserved_tree("Button", "<Button.Content> <Grid/> </Button.Content>"),
    "Button\n  Button.Content:\n    Grid",
  )
  assert_eq(
    preserved_tree("Button", "<x:Key> </x:Key>"),
    "Button\n  directive x:Key:\n    \" \"",
  )
  assert_eq(
    preserved_tree("Button", "<x:Arguments> <Grid/> </x:Arguments>"),
    "Button\n  directive x:Arguments:\n    Grid",
  )
  assert_eq(
    preserved_tree("Button", "<x:Arguments> </x:Arguments>"),
    "Button\n  directive x:Arguments:",
  )
}

///|
test "preserved white space alone in an element" {
  assert_eq(
    preserved_tree("Caption", " "),
    "Caption\n  Caption.Text:\n    \" \"",
  )
  assert_eq(
    preserved_tree("Caption", "<Caption.Text>a</Caption.Text> "),
    "Caption\n  Caption.Text:\n    \"a\"\n  Caption.Text:\n    \" \"",
  )
  assert_eq(preserved_tree("Button", " "), "Button")
  assert_eq(
    preserved_tree("local:Point", " "),
    "local:Point\n  directive x:_Initialization:\n    \" \"",
  )
  assert_eq(preserved_tree("local:Size", " "), "local:Size")
  assert_eq(preserved_tree("local:Nope", " "), "local:Nope")
  assert_eq(
    preserved_tree("Paragraph", " "),
    "Paragraph\n  Paragraph.Inlines:\n    get object\n      directive x:_Items:\n        \" \"",
  )
  assert_eq(preserved_tree("Panel", " "), "Panel")
  // A property keeps text from initializing the object.
  assert_eq(
    preserved_tree("local:Point", "<local:Point.X>1</local:Point.X> "),
    "local:Point\n  local:Point.X:\n    \"1\"",
  )
}

///|
test "white space alone under the default" {
  let context = inline_context()
  for name in ["Button", "Caption", "local:Size", "Panel", "Paragraph"] {
    assert_eq(tree("<\{name}> \n </\{name}>", context~), name)
    assert_eq(
      tree("<\{name} xml:space=\"default\"> </\{name}>", context~),
      "\{name}\n  " + preserved.replace(old="preserve\"", new="default\""),
    )
  }
  assert_eq(
    tree("<Button><Button.Content> </Button.Content></Button>"),
    "Button\n  Button.Content:",
  )
}

///|
test "preserved white space in collections" {
  assert_eq(
    preserved_tree("Panel", " <Button/> "),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
    ),
  )
  let space = " xml:space=\"preserve\""
  expect_inlines(
    "<Run/>\t <Run/> ",
    ["Run", "\"\t \"", "Run", "\" \""],
    attributes=space,
  )
  expect_inlines(
    "<Run/> <LineBreak/> ",
    ["Run", "\" \"", "LineBreak", "\" \""],
    attributes=space,
  )
  // Before the first item it needs an element with content and without declarations.
  expect_inlines(
    " <Run>a</Run>",
    ["\" \"", "Run\n  Run.Text:\n    \"a\""],
    attributes=space,
  )
  expect_inlines(" <Run></Run>", ["\" \"", "Run"], attributes=space)
  expect_inlines(" <Run/>", ["Run"], attributes=space)
  expect_inlines(
    " <Run xmlns:b=\"urn:b\"></Run>",
    ["xmlns:b=urn:b", "Run"],
    attributes=space,
  )
}

///|
test "types that are not registered keep white space as significant collections" {
  assert_eq(
    preserved_tree("local:Nope", " <Grid></Grid>"),
    (
      #|local:Nope
      #|  directive x:_UnknownContent:
      #|    " "
      #|    Grid
    ),
  )
  assert_eq(
    preserved_tree("local:Nope", " <Grid/>"),
    "local:Nope\n  directive x:_UnknownContent:\n    Grid",
  )
  assert_eq(preserved_tree("Shell", " "), "Shell\n  Shell.Body:\n    \" \"")
}

///|
test "white space around initialization text" {
  assert_eq(
    tree("<local:PointList><local:Point> 1 2 </local:Point></local:PointList>"),
    (
      #|local:PointList
      #|  directive x:_Items:
      #|    local:Point
      #|      directive x:_Initialization:
      #|        "1 2"
    ),
  )
  assert_eq(
    preserved_tree("local:Point", " 1 2 "),
    "local:Point\n  directive x:_Initialization:\n    \" 1 2 \"",
  )
  // White space that is not content leaves the element empty.
  let empty = "local:Point\n  directive x:_Initialization:\n    \"\""
  assert_eq(tree("<local:Point> </local:Point>"), empty)
  assert_eq(
    tree("<local:Point X=\"1\"> </local:Point>"),
    (
      #|local:Point
      #|  directive x:_Initialization:
      #|    ""
      #|  local:Point.X:
      #|    "1"
    ),
  )
  // `XamlScanner` reports preserved white space, so the element is not empty then.
  let shown = tree(
    "<local:Point X=\"1\" xml:space=\"preserve\"> </local:Point>",
  )
  assert_false(shown.contains("_Initialization"))
}

///|
test "the range of normalized text is that of the text in the document" {
  let text = document("<Button>  Save\n   all  </Button>")
  let (nodes, _) = drain(@reader.XamlTextReader::new(text, fixture_context()))
  let value = nodes.iter().find_first(entry => entry.0 is Value(_)).unwrap()
  assert_eq(covered(text, value.1.unwrap()), "  Save\n   all  ")
}
