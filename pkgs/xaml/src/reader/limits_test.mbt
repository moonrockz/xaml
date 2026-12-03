// The nesting limit, deeply nested documents and malformed input.

///|
/// `open` and `close`, both `depth` times, around `content`.
fn nested(
  open : String,
  close : String,
  depth : Int32,
  content~ : String = "",
) -> String {
  let text = StringBuilder()
  for _ in 0..<depth {
    text.write_string(open)
  }
  text.write_string(content)
  for _ in 0..<depth {
    text.write_string(close)
  }
  text.to_string()
}

///|
test "default limit" {
  let context = fixture_context()
  // An object element counts, a property element does not.
  let open = "<Panel xmlns=\"urn:ui\"><Panel.Children>"
  let close = "</Panel.Children></Panel>"
  let (_, diagnostics) = drain(
    @reader.XamlTextReader::new(nested(open, close, 512), context),
  )
  assert_eq(diagnostics.length(), 0)
  let text = nested(open, close, 513)
  expect_error(
    text,
    "depth-limit",
    "<Panel xmlns=\"urn:ui\">",
    names=["512"],
    context~,
  )
  let (_, diagnostics) = drain(@reader.XamlTextReader::new(text, context))
  guard diagnostics[0].span is Some(span) else { fail("no span") }
  assert_eq(span.start.offset, 512 * open.length())
}

///|
test "a limit of the caller" {
  let context = fixture_context()
  let read = (text : String, max_depth : Int32) => {
    let (_, diagnostics) = drain(
      @reader.XamlTextReader::new(text, context, max_depth~),
    )
    diagnostics.iter().map(d => d.code).collect()
  }
  let text = "<Panel xmlns=\"urn:ui\"><Button/></Panel>"
  assert_eq(read(text, 2), [])
  assert_eq(read(text, 1), ["depth-limit"])
  assert_eq(read(text, 0), ["depth-limit"])
}

///|
/// Read `text` without a limit and give the number of its nodes after checking that they balance.
fn count_balanced(text : String) -> Int32 raise {
  let reader = @reader.XamlTextReader::new(
    text,
    fixture_context(),
    max_depth=100000,
  )
  let open : Array[@nodes.XamlNodeKind] = []
  let mut count = 0
  while reader.read() {
    guard reader.node() is Some(node) else { fail("no node") }
    count += 1
    match node {
      StartObject(_) | GetObject => open.push(EndObject)
      StartMember(_) => open.push(EndMember)
      EndObject | EndMember => assert_eq(open.pop(), Some(node.kind()))
      NamespaceDeclaration(..) | Value(_) => ()
    }
  }
  assert_eq(reader.diagnostics().length(), 0)
  assert_true(open.is_empty())
  count
}

///|
test "deeply nested document" {
  let depth = 100000
  let text = document(nested("<Panel>", "</Panel>", depth))
  // Two nodes for each panel, six for its children except the innermost, and three declarations.
  assert_eq(count_balanced(text), 2 * depth + 6 * (depth - 1) + 3)
}

///|
test "deeply nested members with attributes held back" {
  let depth = 100000
  let text = "<Panel xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\">" +
    nested(
      "<Pen Thickness=\"1\"><x:Key>",
      "</x:Key></Pen>",
      depth - 1,
      content="a",
    ) +
    "</Panel>"
  // Each pen has itself, its thickness and its key. The panel has its children and two declarations.
  assert_eq(count_balanced(text), 7 * (depth - 1) + 1 + 8 + 2)
}

///|
/// The next number of a sequence that looks random, and is the same on every target.
fn next_random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 8) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Documents that use every form the reader knows.
let samples : Array[String] = [
  document(
    "<Panel><Button x:Key=\"a\" Content=\"b\">c<Grid.Row>1</Grid.Row></Button>text<Slider/></Panel>",
  ),
  document(
    "<Pen Thickness=\"2\" x:Uid=\"u\"><x:Arguments><x:Double>1</x:Double></x:Arguments><Pen.Brush><local:Brush/></Pen.Brush></Pen>",
  ),
  document(
    "<local:Shape xmlns:a=\"using:b\"><local:Shape.Points>1 2</local:Shape.Points><local:Shape.Rows><a:Row x:TypeArguments=\"x:String, local:List(x:Int32)\"/></local:Shape.Rows></local:Shape>",
  ),
  "<?xml version=\"1.0\"?><!-- c -->" +
  document(
    "<local:Dot>&lt;a&#x41;<![CDATA[<b>]]><?pi d?><local:Point></local:Point></local:Dot>",
  ),
]

///|
/// What a mutation inserts: the characters and fragments that the syntax depends on, and text that is
/// not well-formed Unicode.
let fragments : Array[String] = [
  "<", ">", "/", "\"", "'", "=", ":", ".", "&", ";", " ", "\n", "\r", "\u{0}", "\u{FFFE}",
  "😀", "]]>", "<!--", "-->", "<![CDATA[", "<?", "?>", "<!DOCTYPE a>", "&#xD800;",
  "&#0;", "xmlns=\"\"", "xmlns:x=\"\"", " x:Key=\"k\"", " x:TypeArguments=\"(\"",
  "<x:Key>", "</x:Key>", "<Button.Content>", "</Button.Content>", "<Button", "</Panel>",
  "<x:XData/>", "<.a/>", "<a./>", "clr-namespace:", "{", "}",
]

///|
/// Attribute values that use every form of markup extension syntax.
let extension_samples : Array[String] = [
  document(
    "<Probe Tag=\"{local:Echo 'a, b', c\\,d, Count=2, Next={x:Null}}\" x:Key=\"{}{a}\"/>",
  ),
  document(
    "<Probe Tag=\"{local:Bind Items[(0,1),a=b], Path=a[0,1](2), Mode=&quot;x&quot;}\"/>",
  ),
  document(
    "<Probe Tag=\"{local:Echo Next='{local:Echo \\'{x:Type local:Echo}\\', local:Echo.Count=1}',\r\n Grid.Row={}{0}}\"/>",
  ),
]

///|
let extension_fragments : Array[String] = [
  "{", "}", "{}", "'", "&quot;", "\\", "\\'", ",", "=", "[", "]", "(", ")", " ",
  "\n", "&#10;", "a", "😀", "{x:Null}", "'{x:Null}'", "'{", "}'", "{local:Echo ",
  "{local:Bind ", "{q:Echo}", "{Panel}", "Count=", "Grid.Row=", "Path=", "x:Key=",
  "local:", ".", ":",
]

///|
/// Documents with white space that is content and white space that is not.
let space_samples : Array[String] = [
  document(
    "<Paragraph> a <Run> b\n c </Run> <LineBreak/> <Run/>\t<Run xml:space=\"preserve\"> </Run> </Paragraph>",
  ),
  document(
    "<Paragraph xml:space=\"preserve\"> <Run>a</Run> <Paragraph xml:space=\"default\"> <Run/> <Run/> </Paragraph> </Paragraph>",
  ),
  document(
    "<Panel xml:space=\"preserve\"> <Panel.Background> </Panel.Background> <Caption> </Caption> <local:Point> </local:Point> <local:Nope> <Run> </Run> </local:Nope> </Panel>",
  ),
]

///|
let space_fragments : Array[String] = [
  " ", "\n", "\r\n", "\t", "\r", "&#13;", "&#32;", "\u{A0}", "a", "😀", "<!-- -->",
  "<![CDATA[ ]]>", "<![CDATA[]]>", "<Run/>", "<Run> </Run>", "<Run>", "</Run>", "<LineBreak/>",
  "<LineBreak xmlns:b=\"b\"/>", "<Paragraph.Inlines> </Paragraph.Inlines>", "<Paragraph.Inlines/>",
  "<x:Arguments> </x:Arguments>", "<x:Key> </x:Key>", " xml:space=\"preserve\"",
  " xml:space=\"default\"", " xml:space=\"\"",
]

///|
/// `BindExtension` with two bracket pairs, and the other types of the markup extension tests.
fn any_extension_context() -> @schema.SchemaContext raise {
  markup_context(more=[bind_type([('[', ']'), ('(', ')')], [["path"]])])
}

///|
/// `text` with a part removed, repeated or replaced, or with one of `fragments` inserted.
fn mutate(
  text : String,
  fragments : Array[String],
  random : Ref[UInt32],
) -> String {
  let start = next_random(random, text.length() + 1)
  let end = Int32::min(text.length(), start + next_random(random, 12))
  let fragment = fragments[next_random(random, fragments.length())]
  // The cuts can be inside a surrogate pair.
  let before = units(text, 0, start)
  let part = units(text, start, end)
  let after = units(text, end, text.length())
  let inserted = match next_random(random, 4) {
    0 => ""
    1 => part + part
    2 => fragment
    _ => fragment + part
  }
  before + inserted + after
}

///|
/// The UTF-16 units of `text` from `start` to `end`, which can be half a surrogate pair.
fn units(text : String, start : Int32, end : Int32) -> String {
  let part = StringBuilder()
  part.write_substring(text, start, end - start)
  part.to_string()
}

///|
/// Read `text` and check what holds for every input: the reader ends, gives nodes that nest, and
/// reports at most one diagnostic, in the text.
fn check_any_input(
  text : String,
  context : @schema.SchemaContext,
) -> Bool raise {
  let reader = @reader.XamlTextReader::new(text, context)
  let open : Array[@nodes.XamlNodeKind] = []
  while reader.read() {
    guard reader.node() is Some(node) && reader.source_span() is Some(span) else {
      fail("no node or span in \{text}")
    }
    assert_true(0 <= span.start.offset && span.start.offset <= span.end.offset)
    assert_true(span.end.offset <= text.length())
    match node {
      StartObject(_) | GetObject => open.push(EndObject)
      StartMember(_) => open.push(EndMember)
      EndObject | EndMember => assert_eq(open.pop(), Some(node.kind()))
      NamespaceDeclaration(..) | Value(_) => ()
    }
  }
  assert_false(reader.read())
  match reader.diagnostics().iter().collect() {
    [] => {
      assert_true(open.is_empty())
      true
    }
    [diagnostic] => {
      guard diagnostic.span is Some(span) else { fail("no span in \{text}") }
      assert_true(diagnostic.is_error())
      assert_true(
        0 <= span.start.offset && span.start.offset <= span.end.offset,
      )
      assert_true(span.end.offset <= text.length())
      false
    }
    _ => fail("several diagnostics in \{text}")
  }
}

///|
/// Read 500 mutations of each of `samples`. At least a fortieth of them and more than a sixth must be
/// accepted and rejected, so that both outcomes are tested.
fn check_mutations(
  samples : Array[String],
  fragments : Array[String],
  context : @schema.SchemaContext,
) -> Unit raise {
  let random = Ref(20261201U)
  let count = 500 * samples.length()
  let mut accepted = 0
  for sample in samples {
    for _ in 0..<500 {
      let mut text = sample
      for _ in 0..<=next_random(random, 3) {
        text = mutate(text, fragments, random)
      }
      if check_any_input(text, context) {
        accepted += 1
      }
    }
  }
  assert_true(accepted > count / 40)
  assert_true(count - accepted > count / 6)
}

///|
test "malformed input gives one diagnostic and never a panic" {
  check_mutations(samples, fragments, fixture_context())
}

///|
test "malformed markup extensions give one diagnostic and never a panic" {
  check_mutations(
    extension_samples,
    extension_fragments,
    any_extension_context(),
  )
}

///|
test "mutated white space never gives a panic" {
  check_mutations(space_samples, space_fragments, inline_context())
}

///|
/// Up to `limit` random `pieces` in a row.
fn pieces_in_a_row(
  pieces : Array[String],
  limit : Int32,
  random : Ref[UInt32],
) -> String {
  Array::makei(next_random(random, limit + 1), _ => {
    pieces[next_random(random, pieces.length())]
  }).join("")
}

///|
test "any text in braces" {
  let context = any_extension_context()
  let random = Ref(7U)
  for _ in 0..<3000 {
    let value = pieces_in_a_row(extension_fragments, 12, random)
    for start in ["", "{", "{local:Echo ", "{local:Bind "] {
      for end in ["", "}"] {
        let text = document("<Probe Tag=\"\{start}\{value}\{end}\"/>")
        ignore(check_any_input(text, context))
      }
    }
  }
}

///|
test "any white space between elements" {
  let context = inline_context()
  let random = Ref(11U)
  let pieces = [
    " ", "\n", "\t ", "&#13;", "a", "<!-- -->", "<![CDATA[ ]]>", "<Run/>", "<Run> b </Run>",
    "<LineBreak/>",
  ]
  for _ in 0..<2000 {
    let content = pieces_in_a_row(pieces, 8, random)
    for
      name in ["Paragraph", "Panel", "Button", "local:Nope", "local:InlineList"] {
      let text = document("<\{name}>\{content}</\{name}>")
      assert_true(check_any_input(text, context))
      // Collapsed text has single spaces only.
      let (nodes, _) = drain(@reader.XamlTextReader::new(text, context))
      for entry in nodes {
        if entry.0 is Value(String(value)) {
          assert_true(value != "")
          assert_false(value.contains("  "))
          assert_false(value.contains("\n"))
          assert_false(value.contains("\t"))
          assert_false(value.contains("\r"))
        }
      }
      let text = document(
        "<\{name} xml:space=\"preserve\">\{content}</\{name}>",
      )
      assert_true(check_any_input(text, context))
    }
  }
}

///|
test "every prefix of a document" {
  for
    entry in [
      (samples, fixture_context()),
      (extension_samples, any_extension_context()),
      (space_samples, inline_context()),
      (marked_samples, fixture_context()),
    ] {
    let (samples, context) = entry
    for sample in samples {
      for length in 0..<sample.length() {
        assert_false(check_any_input(sample[:length].to_owned(), context))
      }
      assert_true(check_any_input(sample, context))
    }
  }
}

///|
test "text that is not well-formed Unicode" {
  let context = fixture_context()
  for lone in [units("😀", 0, 1), units("😀", 1, 2)] {
    for
      text in [
        lone,
        "<Button>\{lone}</Button>",
        "<Button Content=\"\{lone}\"/>",
        "<Button\{lone}/>",
      ] {
      ignore(check_any_input(text, context))
    }
  }
}

///|
test "deeply nested type arguments" {
  let text = "<Button xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" x:TypeArguments=\"" +
    nested("List(", ")", 100000, content="x:String") +
    "\"/>"
  assert_true(check_any_input(text, fixture_context()))
}
