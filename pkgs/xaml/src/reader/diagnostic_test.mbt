// Spans of nodes, XML events inside text, diagnostics and what happens after an error.

///|
/// The nodes of `text`, each with the source text that its span covers.
fn spans(text : String) -> Array[(String, String)] raise {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(text, fixture_context()),
  )
  assert_eq(diagnostics.length(), 0)
  let found = []
  for entry in nodes {
    let (node, span) = entry
    guard span is Some(span) else { fail("\{node.describe()} has no span") }
    let name = match node {
      NamespaceDeclaration(prefix~, ..) => "xmlns \{prefix}"
      StartObject(name) => show_type(name)
      GetObject => "get object"
      EndObject => "end object"
      StartMember(name) => show_member(name)
      EndMember => "end member"
      Value(_) => "value"
    }
    found.push((name, covered(text, span)))
  }
  found
}

///|
test "spans of the nodes of an attribute" {
  let text = "<Button xmlns=\"urn:ui\"\n  Content=\"OK\"/>"
  assert_eq(spans(text), [
    ("xmlns ", "xmlns=\"urn:ui\""),
    ("Button", text),
    ("Button.Content", "Content=\"OK\""),
    ("value", "OK"),
    ("end member", "Content=\"OK\""),
    ("end object", text),
  ])
  let (nodes, _) = drain(@reader.XamlTextReader::new(text, fixture_context()))
  guard nodes[1].1 is Some(button) && nodes[3].1 is Some(value) else {
    fail("no spans")
  }
  assert_eq(button.start, { line: 1, column: 1, offset: 0, })
  assert_eq(value.start, { line: 2, column: 12, offset: 34, })
  assert_eq(value.end, { line: 2, column: 14, offset: 36, })
}

///|
test "one document at two positions" {
  let text = "<Button xmlns=\"urn:ui\"/>"
  let read = (text : String) => {
    let (nodes, diagnostics) = drain(
      @reader.XamlTextReader::new(text, fixture_context()),
    )
    assert_eq(diagnostics.length(), 0)
    nodes
  }
  let moved = (position : @nodes.SourcePosition) => {
    ..position,
    line: position.line + 1,
    offset: position.offset + 1,
  }
  let expected = read(text).map(entry => {
    let span = entry.1.map(span => @nodes.SourceSpan::{
      start: moved(span.start),
      end: moved(span.end),
    })
    (entry.0, span)
  })
  assert_true(expected.iter().all(entry => entry.1 is Some(_)))
  assert_eq(read("\n\{text}"), expected)
}

///|
test "spans of implicit content" {
  assert_eq(spans("<Panel xmlns=\"urn:ui\"><Button/></Panel>"), [
    ("xmlns ", "xmlns=\"urn:ui\""),
    ("Panel", "<Panel xmlns=\"urn:ui\">"),
    ("Panel.Children", "<Button/>"),
    ("get object", "<Button/>"),
    ("directive x:_Items", "<Button/>"),
    ("Button", "<Button/>"),
    ("end object", "<Button/>"),
    ("end member", "<Button/>"),
    ("end object", "<Button/>"),
    ("end member", "<Button/>"),
    ("end object", "</Panel>"),
  ])
}

///|
test "spans of text and property elements" {
  assert_eq(
    spans(
      "<Button xmlns=\"urn:ui\"><Button.Tag>a&amp;b<!-- c --><![CDATA[d]]></Button.Tag><Grid.Row/>e</Button>",
    )[1:],
    [
      ("Button", "<Button xmlns=\"urn:ui\">"),
      ("Button.Tag", "<Button.Tag>"),
      ("value", "a&amp;b<!-- c --><![CDATA[d]]>"),
      ("end member", "</Button.Tag>"),
      ("attached Grid.Row", "<Grid.Row/>"),
      ("end member", "<Grid.Row/>"),
      ("Button.Content", "e"),
      ("value", "e"),
      ("end member", "e"),
      ("end object", "</Button>"),
    ],
  )
}

///|
test "spans of initialization text" {
  assert_eq(spans("<a:Point xmlns:a=\"urn:local\">1 2</a:Point>")[2:], [
    ("directive x:_Initialization", "1 2"),
    ("value", "1 2"),
    ("end member", "1 2"),
    ("end object", "</a:Point>"),
  ])
  // Text that is not there is an empty range where it would be.
  let (nodes, _) = drain(
    @reader.XamlTextReader::new(
      "<a:Point xmlns:a=\"urn:local\"></a:Point>",
      fixture_context(),
    ),
  )
  guard nodes[3] is (Value(String("")), Some(span)) else { fail("no value") }
  assert_eq(span.start, span.end)
  assert_eq(span.start.offset, 29)
}

///|
test "spans count UTF-16 units and characters" {
  let text = "<Button xmlns=\"urn:ui\" Tag=\"😀\" Content=\"é\"/>"
  assert_eq(spans(text)[3], ("value", "😀"))
  let (nodes, _) = drain(@reader.XamlTextReader::new(text, fixture_context()))
  guard nodes[6].1 is Some(span) else { fail("no span") }
  assert_eq(span.start, { line: 1, column: 41, offset: 41, })
}

///|
test "comment and processing instruction in text" {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(
      "<?xml version=\"1.0\"?><Button xmlns=\"urn:ui\">Save<!-- c --> all<?pi x?></Button>",
      fixture_context(),
    ),
  )
  assert_eq(diagnostics.length(), 0)
  assert_eq(
    show(nodes.map(entry => entry.0)),
    (
      #|Button
      #|  Button.Content:
      #|    "Save all"
    ),
  )
}

///|
test "CDATA joins the text" {
  assert_eq(
    tree("<Button><![CDATA[a<b]]> c</Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    "a<b c"
    ),
  )
  assert_eq(
    tree("<Button>a&#x20;&lt;<![CDATA[&lt;]]></Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    "a <&lt;"
    ),
  )
}

///|
test "comments between elements are not content" {
  assert_eq(
    tree("<local:Point><!-- c --><?pi?><![CDATA[]]></local:Point>"),
    (
      #|local:Point
      #|  directive x:_Initialization:
      #|    ""
    ),
  )
  assert_eq(
    tree("<Panel><!-- c --><Button/><?pi?><Button/></Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
}

///|
test "unclosed element" {
  expect_error("<Button>", "xml-malformed", "<Button>", names=["Button"])
  expect_error("<Button>text", "xml-malformed", "<Button>", names=["Button"])
}

///|
test "document type declaration" {
  expect_error(
    "<!DOCTYPE Button><Button/>",
    "xml-doctype",
    "<!DOCTYPE Button>",
    names=["document type"],
  )
  expect_error(
    "<?xml version='1.0'?>\n<!DOCTYPE Button [<!ENTITY a \"b\">]>\n<Button>&a;</Button>",
    "xml-doctype", "<!DOCTYPE Button [<!ENTITY a \"b\">]>",
  )
}

///|
test "XML namespace constraints" {
  expect_error(
    "<Button xmlns:p=\"urn:p\" xmlns:q=\"urn:p\" p:Tag=\"1\" q:Tag=\"2\"/>",
    "xml-namespace",
    "q:Tag",
    names=["Tag", "urn:p"],
  )
  expect_error(
    document("<Button local:a:b=\"1\"/>"),
    "xml-namespace",
    "local:a:b",
    names=["local:a:b"],
  )
  expect_error("<Button xmlns:p=\"\"/>", "xml-namespace", "xmlns:p", names=[
    "\"p\"",
  ])
}

///|
/// Read `text` to its error. The nodes before it are `nodes`, some of which the reader may not give,
/// and reading on changes nothing.
fn expect_nodes_before_error(
  text : String,
  nodes : Array[String],
  message : String,
) -> Unit raise {
  let reader = @reader.XamlTextReader::new(text, fixture_context())
  let (found, diagnostics) = drain(reader)
  let found = found.map(entry => entry.0.describe())
  assert_true(found.length() <= nodes.length())
  assert_eq(found, nodes[:found.length()].to_owned())
  assert_eq(diagnostics.length(), 1)
  assert_true(diagnostics[0].message.contains(message))
  for _ in 0..<3 {
    assert_false(reader.read())
    assert_true(reader.node() is None)
    assert_true(reader.source_span() is None)
    assert_eq(reader.diagnostics(), diagnostics)
  }
}

///|
let panel_with_button : Array[String] = [
  "namespace declaration \"\" = \"urn:ui\"", "start object {urn:ui}Panel", "start member {urn:ui}Panel.Children",
  "get object", "start member {http://schemas.microsoft.com/winfx/2006/xaml}_Items (directive)",
  "start object {urn:ui}Button", "end object",
]

///|
test "nodes before an error" {
  expect_nodes_before_error(
    "<Panel xmlns=\"urn:ui\"><Button/><Pair xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" x:TypeArguments=\"x:String,\"/></Panel>",
    panel_with_button, "x:TypeArguments",
  )
}

///|
test "nodes before an XML error" {
  expect_nodes_before_error(
    "<Panel xmlns=\"urn:ui\"><Button/><Label></Panel>",
    [..panel_with_button, "start object {urn:ui}Label"],
    "Label",
  )
}

///|
test "a reader stops at the first error" {
  expect_error(
    document("<Button><Button.Content Width=\"1\"/><x:Name/></Button>"),
    "misplaced-attribute",
    "Width=\"1\"",
  )
  // Content after the root is an XML error, after the whole root was read.
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new("<Button/><Button/>", fixture_context()),
  )
  assert_eq(nodes.length(), 2)
  assert_eq(diagnostics.length(), 1)
}

///|
test "reading transfers to a node writer with spans" {
  let writer = @nodes.NodeListWriter::new()
  let reader = @reader.XamlTextReader::new(
    document("<Panel><Button Width=\"1\">a</Button></Panel>"),
    fixture_context(),
  )
  @nodes.transfer(reader, writer)
  guard writer.nodes() is Some(nodes) else { fail("the writer is not closed") }
  assert_eq(nodes.length(), 19)
}
