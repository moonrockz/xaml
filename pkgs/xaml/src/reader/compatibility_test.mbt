// Markup compatibility: ignorable, processed and preserved content, required namespaces, and what removed markup leaves.

///|
let marked_declarations : String = " xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:d=\"urn:design\" xmlns:v2=\"urn:v2\" xmlns:u=\"urn:ui\""

///|
/// `text` with the declarations of the compatibility tests on its root element.
fn marked(text : String) -> String {
  document(text, declarations=marked_declarations)
}

///|
/// The node tree of `text`, whose root element gets the declarations, without those declarations.
fn marked_tree(
  text : String,
  understood_namespaces? : ReadOnlyArray[String],
  local_scope? : String,
) -> String raise {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(
      marked(text),
      fixture_context(),
      understood_namespaces?,
      local_scope?,
    ),
  )
  assert_eq(diagnostics.iter().map(d => d.message).collect(), [])
  show(nodes.map(entry => entry.0), declarations=marked_declarations)
}

///|
/// Check the error of `text`, whose root element gets the declarations.
fn expect_marked_error(
  text : String,
  code : String,
  part : String,
  names~ : Array[String],
) -> Unit raise {
  expect_error(marked(text), code, part, names~)
}

///|
/// The tree of a `Panel` with `items`, each the tree of an item, in `Children`.
fn panel_tree(items : Array[String]) -> String {
  if items.is_empty() {
    return "Panel"
  }
  let lines = [
    "Panel", "  Panel.Children:", "    get object", "      directive x:_Items:",
  ]
  for item in items {
    for line in item.split("\n") {
      lines.push("        \{line}")
    }
  }
  lines.join("\n")
}

///|
test "preserved content is not passed through" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:PreserveElements=\"d:Note\"><d:Note/></Panel>",
    ),
    "Panel",
  )
}

///|
test "compatibility attributes and declarations" {
  let mc = "http://schemas.openxmlformats.org/markup-compatibility/2006"
  let nodes = document_nodes(
    "<Panel xmlns=\"urn:ui\" xmlns:mc=\"\{mc}\" xmlns:d=\"urn:design\" mc:Ignorable=\"d\"/>",
    fixture_context(),
  )
  assert_eq(nodes, [
    NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
    NamespaceDeclaration(prefix="mc", namespace_uri=mc),
    NamespaceDeclaration(prefix="d", namespace_uri="urn:design"),
    StartObject(ui_type("Panel")),
    EndObject,
  ])
}

///|
test "unknown compatibility names" {
  let code = "unknown-compatibility-name"
  expect_marked_error("<Panel mc:Ignore=\"d\"/>", code, "mc:Ignore=\"d\"", names=[
    "mc:Ignore",
  ])
  expect_marked_error(
    "<Panel><mc:Alternative/></Panel>",
    code,
    "<mc:Alternative/>",
    names=["mc:Alternative"],
  )
  expect_marked_error(
    "<Panel mc:Ignorable.Foo=\"d\"/>",
    code,
    "mc:Ignorable.Foo=\"d\"",
    names=["mc:Ignorable.Foo"],
  )
}

///|
test "declarations of a skipped element" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\"><Button/><d:Note xmlns:q=\"urn:q\"/></Panel>",
    ),
    panel_tree(["Button"]),
  )
}

///|
test "wrapper prefix used by its child" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><d:Group xmlns:w=\"urn:ui\"><w:Button w:Tag=\"a\" Content=\"{w:Button}\"/></d:Group></Panel>",
    ),
    panel_tree([
      "Button\n  Button.Tag:\n    \"a\"\n  Button.Content:\n    Button",
    ]),
  )
}

///|
test "compatibility attributes of skipped elements" {
  expect_marked_error(
    "<Panel mc:Ignorable=\"d\"><d:Note mc:ProcessContent=\"Group\"/></Panel>",
    "malformed-compatibility-list",
    "mc:ProcessContent=\"Group\"",
    names=["mc:ProcessContent", "format", "Group"],
  )
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\"><d:Note><Label mc:ProcessContent=\"Group\"/></d:Note></Panel>",
    ),
    "Panel",
  )
}

///|
test "deep compatibility scopes" {
  let depth = 100000
  let open = "<Panel mc:Ignorable=\"d\" d:Width=\"1\">"
  let text = marked(nested(open, "</Panel>", depth))
  // Two nodes for each panel, six for its children except the innermost, and six declarations.
  assert_eq(count_balanced(text), 2 * depth + 6 * (depth - 1) + 6)
}

///|
test "deep wrappers" {
  // Wrappers do not count for `max_depth`, whose default is 512 here.
  for depth in [600, 100000] {
    let wrapped = nested(
      "<d:Group mc:Ignorable=\"v2\">",
      "</d:Group>",
      depth,
      content="<Button v2:Hint=\"a\"/>",
    )
    assert_eq(
      marked_tree(
        "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\">\{wrapped}</Panel>",
      ),
      panel_tree(["Button"]),
    )
  }
}

///|
test "malformed XML in a discarded subtree" {
  let error = (content : String, code : String, part : String) => {
    expect_marked_error(
      "<Panel mc:Ignorable=\"d\"><d:Note>\{content}</d:Note></Panel>",
      code,
      part,
      names=[],
    )
  }
  error("<a></b>", "xml-malformed", "</b")
  error("<q:a/>", "undeclared-prefix", "q:a")
  error("<a q:b=\"1\"/>", "undeclared-prefix", "q:b")
}

///|
test "nodes before a compatibility error" {
  let text = marked("<Panel><Button/><mc:Fallback/></Panel>")
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(text, fixture_context()),
  )
  assert_true(
    nodes.iter().any(entry => entry.0 == StartObject(ui_type("Button"))),
  )
  assert_eq(diagnostics.map(d => (d.code, d.message)), [
    (
      "malformed-alternate-content", "mc:Fallback is valid only in AlternateContent",
    ),
  ])
}

///|
test "ignorable namespace that is understood" {
  assert_eq(
    marked_tree("<Panel mc:Ignorable=\"u\"><u:Button u:Tag=\"a\"/></Panel>"),
    panel_tree(["Button\n  Button.Tag:\n    \"a\""]),
  )
  // The namespaces that XML and markup compatibility define and both XAML language namespaces.
  inspect(
    marked_tree(
      "<Panel xmlns:y=\"http://schemas.microsoft.com/winfx/2009/xaml\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" mc:Ignorable=\"xml xmlns mc x y xsi\" x:Uid=\"a\" y:Key=\"b\" xml:lang=\"c\" xsi:type=\"d\"/>",
    ),
    content=(
      #|xmlns:y=http://schemas.microsoft.com/winfx/2009/xaml
      #|xmlns:xsi=http://www.w3.org/2001/XMLSchema-instance
      #|Panel
      #|  directive x:Uid:
      #|    "a"
      #|  directive x:Key:
      #|    "b"
      #|  directive {http://www.w3.org/XML/1998/namespace}lang:
      #|    "c"
      #|  directive {http://www.w3.org/2001/XMLSchema-instance}type:
      #|    "d"
    ),
  )
}

///|
test "unknown namespace that is not ignorable" {
  inspect(
    marked_tree("<Panel d:Width=\"5\"><d:Note/></Panel>"),
    content=(
      #|Panel
      #|  directive {urn:design}Width:
      #|    "5"
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        {urn:design}Note
    ),
  )
}

///|
test "listed namespace is not ignored" {
  let text = "<Panel mc:Ignorable=\"v2\" v2:Hint=\"x\"/>"
  inspect(
    marked_tree(text, understood_namespaces=["urn:v2"]),
    content=(
      #|Panel
      #|  directive {urn:v2}Hint:
      #|    "x"
    ),
  )
  assert_eq(marked_tree(text), "Panel")
}

///|
test "design-time attributes and elements" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\" d:DesignWidth=\"100\"><d:Preview><mc:Bogus/></d:Preview><Button/></Panel>",
    ),
    panel_tree(["Button"]),
  )
  // `mc:Ignorable` also applies to the attributes before it.
  assert_eq(
    marked_tree(
      "<Panel d:A=\"1\" mc:ProcessContent=\"d:Group\" d:B=\"{d:C}\" mc:Ignorable=\"d\" d:D=\"{\"/>",
    ),
    "Panel",
  )
}

///|
test "ignorable declaring element" {
  assert_eq(
    marked_tree("<Panel><d:Note mc:Ignorable=\"d\"><Button/></d:Note></Panel>"),
    "Panel",
  )
}

///|
test "scope of ignorable namespaces" {
  inspect(
    marked_tree(
      "<Panel><Label mc:Ignorable=\"d\" d:Hint=\"a\"/><Button d:Hint=\"b\"/></Panel>",
    ),
    content=(
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Label
      #|        Button
      #|          directive {urn:design}Hint:
      #|            "b"
    ),
  )
  // The same namespace on an inner element does not end the outer scope.
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d v2\"><Label mc:Ignorable=\"d d\"></Label><Button d:Hint=\"b\" v2:Hint=\"c\"/></Panel>",
    ),
    panel_tree(["Label", "Button"]),
  )
}

///|
test "ignorable members" {
  // Attributes of property elements and directive elements go before XAML rejects attributes there.
  inspect(
    marked_tree(
      "<Button mc:Ignorable=\"d\"><Button.Content d:Hint=\"a\">b</Button.Content><d:Button.Tag>c</d:Button.Tag></Button>",
    ),
    content=(
      #|Button
      #|  Button.Content:
      #|    "b"
    ),
  )
}

///|
test "undeclared prefixes" {
  for
    attribute in [
      "Ignorable=\"q\"", "ProcessContent=\"q:A\"", "PreserveElements=\"q:A\"", "PreserveAttributes=\"q:*\"",
      "MustUnderstand=\"x q\"",
    ] {
    expect_marked_error(
      "<Panel mc:\{attribute}/>",
      "undeclared-prefix",
      "mc:\{attribute}",
      names=["\"q\""],
    )
  }
}

///|
test "white space in lists" {
  // Only spaces separate entries, and .NET trims the white space of Unicode around the list.
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"&#xA0;&#9; d  v2 &#x85;\" d:A=\"1\" v2:A=\"1\"/>",
    ),
    "Panel",
  )
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"\" mc:ProcessContent=\" \" mc:PreserveElements=\"\" mc:PreserveAttributes=\"\" mc:MustUnderstand=\"\"/>",
    ),
    "Panel",
  )
  expect_marked_error(
    "<Panel mc:Ignorable=\"d&#9;v2\"/>",
    "undeclared-prefix",
    "mc:Ignorable=\"d&#9;v2\"",
    names=["d\tv2"],
  )
}

///|
test "wrapper whose content is kept" {
  for
    wrapper in [
      ("d:Group", "d:Group"),
      ("d:*", "d:Box"),
      ("d:Other d:Group", "d:Group"),
    ] {
    let (listed, name) = wrapper
    assert_eq(
      marked_tree(
        "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"\{listed}\"><\{name} Foo=\"1\" x:Key=\"a\"><Button/></\{name}></Panel>",
      ),
      panel_tree(["Button"]),
    )
  }
}

///|
test "nearest list of wrappers" {
  let tree = (inner : String) => {
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><Panel \{inner}><d:Group><Button/></d:Group></Panel><d:Group><Label/></d:Group></Panel>",
    )
  }
  let kept = panel_tree([panel_tree(["Button"]), "Label"])
  assert_eq(tree(""), kept)
  assert_eq(tree("mc:Ignorable=\"v2\" mc:ProcessContent=\"v2:Group\""), kept)
  assert_eq(
    tree("mc:Ignorable=\"d\" mc:ProcessContent=\"d:Box\""),
    panel_tree(["Panel", "Label"]),
  )
}

///|
test "lists of namespaces that are not ignorable" {
  let code = "not-ignorable"
  let names = ["urn:design", "must be declared ignorable first"]
  expect_marked_error(
    "<Panel mc:Ignorable=\"d\"><Label mc:ProcessContent=\"d:Group\"/></Panel>",
    code,
    "mc:ProcessContent=\"d:Group\"",
    names~,
  )
  for
    attribute in [
      "mc:PreserveElements=\"d:Note\"", "mc:PreserveAttributes=\"d:*\"",
    ] {
    expect_marked_error("<Panel \{attribute}/>", code, attribute, names~)
  }
}

///|
test "list syntax" {
  for
    name in [
      "mc:ProcessContent", "mc:PreserveElements", "mc:PreserveAttributes",
    ] {
    let error = (list : String, names : Array[String]) => {
      let attribute = "\{name}=\"\{list}\""
      expect_marked_error(
        "<Panel mc:Ignorable=\"d\" \{attribute}/>",
        "malformed-compatibility-list",
        attribute,
        names=[name, ..names],
      )
    }
    for list in ["Group", "d:", ":Group", "d:a:b", "d:Group :"] {
      error(list, ["format is not valid"])
    }
    error("d:9a", ["9a", "not a valid XML name"])
    error("d:Group d:Group", ["duplicate", "Group", "urn:design"])
    error("d:* d:*", ["duplicate", "*", "urn:design"])
    error("d:* d:Group", ["duplicate", "Group", "urn:design"])
    error("d:Group d:*", [
      "urn:design", "both a specific and a wildcard declaration",
    ])
  }
}

///|
test "preserved attribute is left out" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:PreserveAttributes=\"d:Hint\" d:Hint=\"x\"/>",
    ),
    "Panel",
  )
}

///|
/// The text in `Content` of the tree `tree` of a `Button`.
fn button_text(tree : String) -> String raise {
  guard tree.strip_prefix("Button\n  Button.Content:\n    \"") is Some(rest) &&
    rest.strip_suffix("\"") is Some(text) else {
    fail(tree)
  }
  text.to_owned()
}

///|
test "text around removed markup" {
  let text = (content : String) => {
    button_text(
      marked_tree(
        "<Button mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\">\{content}</Button>",
      ),
    )
  }
  assert_eq(text("left <d:Note/> right"), "left right")
  assert_eq(text("<d:Group>OK</d:Group>"), "OK")
  assert_eq(
    text("left <d:Group xml:space=\"preserve\">  inner  </d:Group> right"),
    "left inner right",
  )
  assert_eq(text("a<!-- --><d:Note>b</d:Note><d:Group/><![CDATA[c]]>"), "ac")
  // As beside a comment, a piece that is only white space is nothing beside another piece.
  assert_eq(text("a<d:Note/> <d:Group>b</d:Group>"), "ab")
}

///|
test "preserved space around removed markup" {
  inspect(
    marked_tree(
      "<Button xml:space=\"preserve\" mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\">left <d:Group xml:space=\"default\">  inner  </d:Group><d:Note/> right</Button>",
    ),
    content=(
      #|Button
      #|  directive {http://www.w3.org/XML/1998/namespace}space:
      #|    "preserve"
      #|  Button.Content:
      #|    "left   inner   right"
    ),
  )
}

///|
test "range of text around removed markup" {
  let text = marked(
    "<Button mc:Ignorable=\"d\">\n  left <d:Note/>\n  right\n</Button>",
  )
  let (nodes, _) = drain(@reader.XamlTextReader::new(text, fixture_context()))
  guard nodes.iter().find_first(entry => entry.0 is Value(_))
    is Some((Value(value), Some(span))) else {
    fail("no text")
  }
  assert_eq(value, String("left right"))
  // As for text around a comment, from the first piece to the last.
  assert_eq(covered(text, span), "\n  left <d:Note/>\n  right\n")
}

///|
test "scope of an empty wrapper" {
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><d:Group mc:Ignorable=\"v2\"/><v2:Note/></Panel>",
    ),
    panel_tree(["{urn:v2}Note"]),
  )
}

///|
test "construction directives in a wrapper" {
  // The order of members is decided after compatibility.
  inspect(
    marked_tree(
      "<Pen mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\" Thickness=\"2\" x:Key=\"k\"><d:Group><x:Arguments d:Hint=\"a\"><x:Double>1</x:Double></x:Arguments></d:Group></Pen>",
    ),
    content=(
      #|Pen
      #|  directive x:Key:
      #|    "k"
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
      #|  Pen.Thickness:
      #|    "2"
    ),
  )
}

///|
test "required namespaces" {
  assert_eq(marked_tree("<Panel mc:MustUnderstand=\"u x mc\"/>"), "Panel")
  assert_eq(
    marked_tree("<Panel mc:MustUnderstand=\"v2\"/>", understood_namespaces=[
      "urn:v2",
    ]),
    "Panel",
  )
  for
    text in [
      "<Panel mc:MustUnderstand=\"v2\"/>", "<Panel mc:Ignorable=\"v2\" mc:MustUnderstand=\"v2\"/>",
      "<Panel mc:Ignorable=\"d\"><d:Note mc:MustUnderstand=\"v2\"/></Panel>",
    ] {
    expect_marked_error(text, "not-understood", "mc:MustUnderstand=\"v2\"", names=[
      "urn:v2",
    ])
  }
}

///|
test "required namespaces and the local scope" {
  let documents = [
    "clr-namespace:App", "clr-namespace:App;assembly=", "clr-namespace:App;assembly=MyApp",
  ].map(uri => "<Panel xmlns:l=\"\{uri}\" mc:MustUnderstand=\"l\"/>")
  for text in documents {
    assert_eq(
      marked_tree(text, local_scope="MyApp"),
      "xmlns:l=clr-namespace:App;assembly=MyApp\nPanel",
    )
    expect_marked_error(text, "not-understood", "mc:MustUnderstand=\"l\"", names=[
      "clr-namespace:App",
    ])
  }
  // A namespace of the host is understood in both spellings.
  assert_eq(
    marked_tree(documents[0], understood_namespaces=["clr-namespace:App"]),
    "xmlns:l=clr-namespace:App\nPanel",
  )
}

///|
test "required namespaces and subsumption" {
  let panel = plain_type(ui_type("Panel"))
  let mc = "xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" mc:MustUnderstand=\"old\""
  let context = @schema.SchemaContextBuilder::new()
    .add_type(panel)
    .add_namespace_subsumption(newer="urn:ui", older="urn:old")
    .build()
  ignore(
    document_nodes(
      "<Panel xmlns=\"urn:ui\" xmlns:old=\"urn:old\" \{mc}/>",
      context,
    ),
  )
  // `urn:ui` is not supported, because its replacement does not resolve, and so are those that end at it.
  let context = @schema.SchemaContextBuilder::new()
    .add_type(panel)
    .add_namespace_subsumption(newer="urn:ui", older="urn:old")
    .add_namespace_subsumption(newer="urn:ui-next", older="urn:ui")
    .build()
  for uri in ["urn:ui", "urn:old"] {
    expect_error(
      "<Panel xmlns=\"urn:ui\" xmlns:old=\"\{uri}\" \{mc}/>",
      "not-understood",
      "mc:MustUnderstand=\"old\"",
      names=["\"urn:ui\""],
      context~,
    )
  }
}

///|
test "removed root element" {
  let wrapped = (content : String) => {
    "<d:Group mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\">\{content}</d:Group>"
  }
  assert_eq(marked_tree(wrapped("<Button/>")), "Button")
  // One object is read, and the XML from the next one on only has to be well-formed.
  for rest in ["\n", "text", "<Label/>", "<Label>a</Label><mc:Fallback/>"] {
    assert_eq(
      marked_tree(wrapped(" <Button>a</Button>\{rest}")),
      "Button\n  Button.Content:\n    \"a\"",
    )
    assert_eq(marked_tree(wrapped("\n<Button/>\{rest}")), "Button")
  }
  expect_marked_error(wrapped("<Button/><a></b>"), "xml-malformed", "</b", names=[])
  expect_marked_error(
    wrapped("<Button/>text<mc:Bogus/>"),
    "unknown-compatibility-name",
    "<mc:Bogus/>",
    names=[],
  )
  let root = "<d:Group\{marked_declarations} mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\">"
  for content in ["", " ", "<d:Note/>", "<d:Group/>"] {
    expect_marked_error(wrapped(content), "missing-root", root, names=[
      "removes every object",
    ])
  }
  let skipped = "<d:Note mc:Ignorable=\"d\"/>"
  expect_marked_error(skipped, "missing-root", marked(skipped), names=[
    "removes every object",
  ])
  for content in ["text", "text<Button>a</Button>"] {
    expect_marked_error(wrapped(content), "missing-root", "text", names=[])
  }
}
