// The adapter over the XML events of `Milky2018/xml`: resolved names, scopes, spans and the
// constraints of Namespaces in XML 1.0.

///|
/// The source text that `span` covers.
fn covered(text : String, span : @nodes.SourceSpan) -> String {
  text[span.start.offset:span.end.offset].to_owned()
}

///|
fn describe_start(kind : String, element : XmlStart) -> String {
  let name = element.name
  let declarations = element.declarations.map(d => {
    "\{d.prefix}=\{d.namespace_uri}"
  })
  let attributes = element.attributes.map(a => {
    "{\{a.name.namespace_uri}}\{a.name.local_name}=\{a.value}"
  })
  "\{kind} {\{name.namespace_uri}}\{name.local_name} [\{declarations.join(", ")}] [\{attributes.join(", ")}]"
}

///|
/// Every event of `text` as one line, with the text that the span of an end tag or text covers.
fn events(text : String) -> Array[String] raise ReadError {
  let source = XmlSource::new(text)
  let lines = []
  for ;; {
    match source.read() {
      Start(element) => lines.push(describe_start("start", element))
      Empty(element) => lines.push(describe_start("empty", element))
      End(span) => lines.push("end \{covered(text, span)}")
      Text(content, span) =>
        lines.push("text \{content} <- \{covered(text, span)}")
      Eof => return lines
    }
  }
}

///|
/// The diagnostic that reading `text` ends with.
fn failure(text : String) -> @nodes.Diagnostic raise {
  let found = try events(text) catch {
    ReadError(diagnostic) => Some(diagnostic)
  } noraise {
    _ => None
  }
  guard found is Some(diagnostic) else { fail("no error in \{text}") }
  diagnostic
}

///|
/// Check that reading `text` reports an error with `code` whose range covers `part`.
fn expect_failure(text : String, code : String, part : String) -> Unit raise {
  let diagnostic = failure(text)
  assert_true(diagnostic.is_error())
  assert_eq(diagnostic.code, code)
  guard diagnostic.span is Some(span) else { fail("no span") }
  assert_eq(covered(text, span), part)
}

///|
test "names resolve in the scope of their element" {
  let text =
    #|<a xmlns="urn:1" xmlns:p="urn:p" p:x="1" y="2"><b xmlns=""/><p:c xmlns:p="urn:q"><p:d/></p:c><p:e/>t</a>
  assert_eq(events(text), [
    "start {urn:1}a [=urn:1, p=urn:p] [{urn:p}x=1, {}y=2]", "empty {}b [=] []", "start {urn:q}c [p=urn:q] []",
    "empty {urn:q}d [] []", "end </p:c>", "empty {urn:p}e [] []", "text t <- t",
    "end </a>",
  ])
}

///|
test "declarations, comments and processing instructions are not events" {
  let text = "<?xml version=\"1.0\"?>\n<!-- c --><?pi x?>\n<a>b<!-- c --><![CDATA[<&]]><?pi?></a>\n<!-- c -->\n"
  assert_eq(events(text), [
    "start {}a [] []", "text b <- b", "text <& <- <![CDATA[<&]]>", "end </a>",
  ])
}

///|
test "text is one event up to the next markup" {
  // The parser gives a reference and the text around it as events of their own.
  assert_eq(events("<a>b&lt; &#32;c<!-- --> &amp;<![CDATA[&lt;]]>d&gt;</a>"), [
    "start {}a [] []", "text b<  c <- b&lt; &#32;c", "text  & <-  &amp;", "text &lt; <- <![CDATA[&lt;]]>",
    "text d> <- d&gt;", "end </a>",
  ])
}

///|
test "prefixes are looked up in the scope of the last element" {
  let source = XmlSource::new(
    "<a xmlns='urn:1' xmlns:p='urn:p'><b xmlns='' xmlns:p='urn:q'/><c/></a>",
  )
  assert_true(source.read() is Start(_))
  assert_eq(source.namespace_of(""), Some("urn:1"))
  assert_eq(source.namespace_of("p"), Some("urn:p"))
  assert_eq(source.namespace_of("xml"), Some(@schema.xml_namespace))
  assert_true(source.read() is Empty(_))
  assert_eq(source.namespace_of(""), Some(""))
  assert_eq(source.namespace_of("p"), Some("urn:q"))
  assert_true(source.read() is Empty(_))
  assert_eq(source.namespace_of(""), Some("urn:1"))
  assert_eq(source.namespace_of("p"), Some("urn:p"))
  assert_eq(source.namespace_of("q"), None)
}

///|
test "spans of names, values and attributes" {
  let text = "<p:😀é xmlns:p='u'\n  p:b = 'c&amp;d'/>"
  let source = XmlSource::new(text)
  guard source.read() is Empty(element) else { fail("no empty element") }
  assert_eq(covered(text, element.name.span), "p:😀é")
  assert_eq(element.name.span.start, { line: 1, column: 2, offset: 1, })
  assert_eq(element.name.span.end, { line: 1, column: 6, offset: 6, })
  assert_eq(covered(text, element.span), text)
  assert_eq(covered(text, element.declarations[0].span), "xmlns:p='u'")
  let attribute = element.attributes[0]
  assert_eq(covered(text, attribute.span), "p:b = 'c&amp;d'")
  assert_eq(covered(text, attribute.name.span), "p:b")
  assert_eq(covered(text, attribute.value_span), "c&amp;d")
  assert_eq(attribute.value, "c&d")
  assert_eq(attribute.span.start.line, 2)
  assert_eq(attribute.span.start.column, 3)
}

///|
test "two attributes with one expanded name" {
  expect_failure(
    "<Button xmlns:p=\"urn:p\" xmlns:q=\"urn:p\" p:Tag=\"1\" q:Tag=\"2\"/>", "xml-namespace",
    "q:Tag",
  )
  // An unprefixed attribute has no namespace, whatever the default namespace is.
  assert_eq(events("<a xmlns='u' xmlns:p='u' b='1' p:b='2'/>").length(), 1)
}

///|
test "names that are not qualified names" {
  let local_scope = "xmlns:local=\"urn:local\""
  for
    case in [
      ("<Button \{local_scope} local:a:b=\"1\"/>", "local:a:b"),
      ("<Button local:a:b=\"1\"/>", "local:a:b"),
      ("<Button :a=\"1\"/>", ":a"),
      ("<Button a:=\"1\"/>", "a:"),
      ("<Button \{local_scope} local:1=\"1\"/>", "local:1"),
      ("<Button xmlns:=\"1\"/>", "xmlns:"),
      ("<Button xmlns:a:b=\"1\"/>", "xmlns:a:b"),
      ("<local:a:b \{local_scope}/>", "local:a:b"),
      ("<a><:b/></a>", ":b"),
    ] {
    expect_failure(case.0, "xml-namespace", case.1)
  }
}

///|
test "reserved prefixes and namespace names" {
  let xml = @schema.xml_namespace
  let xmlns = "http://www.w3.org/2000/xmlns/"
  for
    case in [
      ("<a xmlns:xmlns='\{xmlns}'/>", "xmlns:xmlns"),
      ("<a xmlns:xml='urn:a'/>", "xmlns:xml"),
      ("<a xmlns:xml=''/>", "xmlns:xml"),
      ("<a xmlns:p='\{xml}'/>", "xmlns:p"),
      ("<a xmlns:p='\{xmlns}'/>", "xmlns:p"),
      ("<a xmlns='\{xml}'/>", "xmlns"),
      ("<a xmlns='\{xmlns}'/>", "xmlns"),
      ("<xmlns:a/>", "xmlns:a"),
    ] {
    expect_failure(case.0, "xml-namespace", case.1)
  }
  assert_eq(events("<a xmlns:xml='\{xml}' xml:lang='en'/>").length(), 1)
}

///|
test "a prefix bound to the empty namespace name" {
  expect_failure("<Button xmlns:p=\"\"/>", "xml-namespace", "xmlns:p")
}

///|
test "undeclared prefixes" {
  expect_failure("<q:a/>", "undeclared-prefix", "q:a")
  expect_failure("<a q:b='1'/>", "undeclared-prefix", "q:b")
  expect_failure(
    "<a><b xmlns:q='u'/><c q:d='1'/></a>", "undeclared-prefix", "q:d",
  )
  assert_true(failure("<a q:b='1'/>").message.contains("\"q\""))
}

///|
test "malformed XML and document type declarations" {
  expect_failure("<Button>", "xml-malformed", "<Button>")
  assert_true(failure("<Button>").message.contains("Button"))
  expect_failure(
    "<!DOCTYPE Button><Button/>", "xml-doctype", "<!DOCTYPE Button>",
  )
  for text in ["", "<a", "<a/><b/>", "<a>&unknown;</a>", "<a></b>", "text"] {
    assert_eq(failure(text).code, "xml-malformed")
  }
}

///|
test "a nesting of 100 000 elements" {
  let depth = 100000
  let text = StringBuilder()
  text.write_string("<a xmlns:p='u'>")
  for _ in 1..<depth {
    text.write_string("<p:a>")
  }
  for _ in 1..<depth {
    text.write_string("</p:a>")
  }
  text.write_string("</a>")
  let source = XmlSource::new(text.to_string())
  let mut starts = 0
  let mut ends = 0
  for ;; {
    match source.read() {
      Start(_) => starts += 1
      End(_) => ends += 1
      Empty(_) | Text(_, _) => fail("unexpected event")
      Eof => break
    }
  }
  assert_eq(starts, depth)
  assert_eq(ends, depth)
}
