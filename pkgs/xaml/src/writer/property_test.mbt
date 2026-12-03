// Random documents that are read, written and read again.

///|
/// The next number below `limit` of a linear congruential sequence.
fn next_random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 8) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] pick(state : Ref[UInt32], values : Array[T]) -> T {
  values[next_random(state, values.length())]
}

///|
fn chance(state : Ref[UInt32], percent : Int32) -> Bool {
  next_random(state, 100) < percent
}

///|
/// The fixture types and types for rare combinations of content, constructors and converters.
fn random_context() -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let string = @schema.string_type
  let converting = (name : String, content : String?, has_constructor : Bool) => {
    let definition = text_type(local_type(name), content?)
    if has_constructor {
      definition.add_constructor([], (_, _) => Null)
    } else {
      definition
    }
  }
  fixture_context(more=[
    // Text creates the object unless a member comes first.
    with_members(converting("Mixed", None, true), [
      ("Name", string),
      ("Tag", object),
    ])
    .aliased_member(Name, "Name")
    .collection((_, _) => ()),
    with_members(converting("Dot", Some("Value"), true), [
      ("Value", local_type("Gauge")),
      ("Name", string),
      ("Tag", object),
    ]).aliased_member(Name, "Name"),
    with_members(converting("Note", Some("Text"), false), [
      ("Text", string),
      ("Tag", object),
    ]),
    with_members(plain_type(ui("Gadget"), content="Parts"), [
      ("Parts", local_type("TagList")),
      ("Label", local_type("Point")),
    ]).add_namespace("urn:ui-legacy"),
    with_members(plain_type(local_type("Spaced"), content="Items"), [
      ("Items", local_type("InlineList")),
      ("Other", local_type("InlineList")),
      ("Tag", object),
    ]),
    with_members(
      plain_type(local_type("Page"), content="Body").whitespace_significant_collection(),
      [("Body", object), ("Extra", string)],
    ),
    extension_type("SpotExtension").add_constructor([], (_, _) => Null),
    plain_type(local_type("Spot")),
  ])
}

///|
let element_names : Array[String] = [
  "Button", "Button", "Label", "Panel", "Panel", "Border", "Box", "Pen", "Grid",
  "Paragraph", "Paragraph", "Run", "LineBreak", "Slider", "Gadget", "local:ElementList",
  "local:StringList", "local:InlineList", "local:TagList", "local:Table", "local:Holder",
  "local:Holder", "local:Map", "local:Map", "local:Make", "local:Point", "local:Gauge",
  "local:Echo", "local:EchoExtension", "local:Mixed", "local:Mixed", "local:Dot",
  "local:Note", "local:Spaced", "local:Page", "local:Spot", "local:SpotExtension",
  "local:Unknown", "x:String", "x:Int32", "x:Null", "x:Type", "x:Array", "x:Unknown",
  "q:Thing", "y:Thing", "local:Pair x:TypeArguments='x:String, Button'", "local:Wrap x:TypeArguments='local:Pair(x:String, local:Unknown)'",
  "local:Pair x:TypeArguments='Missing(x:String), Button'",
]

///|
let attribute_names : Array[String] = [
  "Tag", "Tag", "Width", "Content", "Content", "Name", "Child", "Count", "Next",
  "X", "Text", "First", "Tags", "Table", "Entries", "Value", "Items", "Other", "Parts",
  "Label", "Body", "Extra", "Foo", "x:Key", "x:Key", "x:Name", "x:Uid", "x:Arguments",
  "x:FactoryMethod", "x:Members", "x:Custom", "xml:space", "xml:lang", "xml:base",
  "Dock.Side", "Dock.Size", "Grid.Row", "Grid.Span", "local:Custom", "local:Count",
  "Button.Tag", "Control.Tag", "Panel.Tag", "local:Point.X", "q:Custom", "q:Thing.A",
]

///|
let member_names : Array[String] = [
  "Tag", "Tag", "Width", "Content", "Name", "Child", "Children", "Count", "X", "Text",
  "First", "Tags", "Tags", "Table", "Entries", "Value", "Items", "Other", "Inlines",
  "Parts", "Label", "Body", "Extra", "Foo",
]

///|
let values : Array[String] = [
  "", "", " ", "a", "a", "b", " a", "a ", "a  b", "a&#xA;b", "a&#x9;", "&#xD;", "{}",
  "{}{a}", "a{b}", "{x:Null}", "{Label}", "{Button Tag=a, Content=b}", "{local:Map}",
  "{local:Echo a}", "{local:Echo 'a, b', Count=c}", "{local:Echo Count=a}", "{local:Echo Count=a, x:Uid=b}",
  "{local:Echo x:Uid=b, Count=' '}", "{local:Echo Count={local:Echo b}, Next={local:Wrap(x:String) ''}}",
  "{local:Echo {local:Make x:Key=a}, {x:Null}}", "{local:Make x:Key=a}", "{local:Make x:Arguments=a}",
  "{local:Make a, x:Key=b}", "{local:Wrap(x:String)}", "{'local:Pair(x:String, Button)' First=a}",
  "{local:Unknown a, Foo=1, Dock.Side=b}", "{q:Thing local:Custom=a}", "{x:Type TypeName=Button}",
  "{x:Type Button}", "{local:Echo Dock.Side='{}{', x:Custom=1}", "{local:Mixed}",
  "{local:Point X=1}", "{local:Spot}", "{local:Point}", "{local:Echo x:FactoryMethod=a, Count=b}",
  "{Binding}", "{Binding a, Path={Label}}", "{local:Echo {Binding}, Dock.Side=a}",
  "{local:Wrap(Missing(Label))}",
]

///|
let texts : Array[String] = [
  " ", " ", "\n", "  ", "a", "a", " a", "a ", " a ", "a  b", "a\nb", "&#xD;", "<![CDATA[ ]]>",
  "<!-- c -->", "&lt;",
]

///|
let inner_declarations : Array[String] = [
  "xmlns='urn:local'", "xmlns=''", "xmlns:local='urn:ui'", "xmlns:a='urn:ui'", "xmlns:q='urn:ui'",
  "xmlns:q='urn:r'", "xmlns:x='urn:x'", "xmlns='urn:ui-legacy'", "xmlns:y='http://schemas.microsoft.com/winfx/2009/xaml'",
  "xmlns='http://schemas.microsoft.com/winfx/2006/xaml'",
]

///|
/// The declarations and lists of a root element with markup compatibility.
let markup_declarations : String = " xmlns:mc='http://schemas.openxmlformats.org/markup-compatibility/2006' xmlns:d='urn:design' mc:Ignorable='d' mc:ProcessContent='d:Group' d:Width='1'"

///|
/// Tags that markup compatibility removes, with `?` for a declaration.
let removed_tags : Array[(String, String)] = [
  ("<d:Group ?>", "</d:Group>"),
  ("<d:Group xml:space='preserve'> ", " </d:Group>"),
  (
    "<mc:AlternateContent ?><mc:Choice Requires='d'>a</mc:Choice><mc:Choice Requires='local'>",
    "</mc:Choice></mc:AlternateContent>",
  ),
  (
    "<mc:AlternateContent><mc:Choice Requires='d'/><mc:Fallback>", "</mc:Fallback> </mc:AlternateContent>",
  ),
]

///|
/// `name` with the prefix `u` when it has none, in some of the documents that declare this prefix for the fixture
/// types.
fn with_prefix(state : Ref[UInt32], style : Style, name : String) -> String {
  if !style.has_default &&
    !name.split(" ").next().unwrap_or("").contains(":") &&
    chance(state, 70) {
    "u:\{name}"
  } else {
    name
  }
}

///|
/// What all elements of a random document have in common.
priv struct Style {
  /// Whether the root has markup compatibility.
  has_markup : Bool
  /// Whether the fixture types are in the default namespace of the root, which else has none.
  has_default : Bool
}

///|
fn random_attributes(
  state : Ref[UInt32],
  output : StringBuilder,
  style : Style,
) -> Unit {
  let seen = []
  while chance(state, 45) {
    let name = pick(state, attribute_names)
    let name = if name.contains(".") {
      with_prefix(state, style, name)
    } else {
      name
    }
    guard !seen.contains(name) else { continue }
    seen.push(name)
    let value = if name == "xml:space" {
      pick(state, ["preserve", "preserve", "default", "other", "{x:Null}"])
    } else {
      let value = pick(state, values)
      if value.has_prefix("{Label") || value.has_prefix("{Button") {
        "{\{with_prefix(state, style, value[1:].to_owned())}"
      } else {
        value
      }
    }
    output.write_string(" \{name}=\"\{value}\"")
  }
}

///|
/// Write a random element with elements in it up to the depth `depth`.
fn random_element(
  state : Ref[UInt32],
  output : StringBuilder,
  depth : Int32,
  is_root : Bool,
  style : Style,
) -> Unit {
  let start = with_prefix(state, style, pick(state, element_names))
  let name = start.split(" ").next().unwrap_or("").to_owned()
  output.write_string("<\{start}")
  if is_root {
    let declared = if style.has_default {
      standard_declarations
    } else {
      standard_declarations.replace(old=" xmlns=", new=" xmlns:u=")
    }
    output.write_string(declared + " xmlns:q=\"urn:q\" xmlns:y=\"urn:y\"")
    if style.has_markup {
      output.write_string(markup_declarations)
    }
  } else if chance(state, 15) {
    output.write_string(" \{pick(state, inner_declarations)}")
  }
  random_attributes(state, output, style)
  if chance(state, 25) {
    output.write_string("/>")
    return
  }
  output.write_char('>')
  random_content(state, output, depth, Some(name), style)
  output.write_string("</\{name}>")
}

///|
/// Write random content. `owner` is the element that can have members, if any.
fn random_content(
  state : Ref[UInt32],
  output : StringBuilder,
  depth : Int32,
  owner : String?,
  style : Style,
) -> Unit {
  while chance(state, 65) {
    if style.has_markup && chance(state, 25) {
      if chance(state, 30) {
        output.write_string("<d:Note Tag='a'>b</d:Note>")
      } else {
        let (start, end) = pick(state, removed_tags)
        let declaration = pick(state, ["", ..inner_declarations])
        output.write_string(start.replace(old="?", new=declaration))
        random_content(state, output, depth - 1, owner, style)
        output.write_string(end)
      }
      continue
    }
    if owner is Some(owner) && chance(state, 35) {
      let name = if chance(state, 25) {
        pick(state, ["x:Key", "x:Arguments", "x:FactoryMethod"])
      } else if chance(state, 15) {
        pick(state, ["Dock.Side", "Control.Tag", "local:Unknown.A"])
      } else {
        "\{owner}.\{pick(state, member_names)}"
      }
      output.write_string("<\{name}>")
      random_content(state, output, depth, None, style)
      output.write_string("</\{name}>")
    } else if depth > 0 && chance(state, 60) {
      random_element(state, output, depth - 1, false, style)
    } else {
      output.write_string(pick(state, texts))
    }
  }
}

///|
/// Whether the writer may fail for `error` on a stream of a reader.
fn is_expected_failure(error : @nodes.XamlWriteError) -> Bool {
  match error {
    UnbalancedStream(reason=DuplicateMember | SecondValueInMember(_), ..) =>
      true
    InvalidNode(message~, ..) =>
      message.contains("already has the prefix") ||
      message.contains("already has a declaration") ||
      message.contains("has no namespace, and its element")
    _ => false
  }
}

///|
/// Write the streams of `count` random documents and read them again. The result has the number of
/// documents that can be written, and the shortest document for each kind of failure. The mode `SystemXaml`
/// only has to give a document or an error.
fn check_random_documents(
  seed : UInt32,
  count : Int32,
  has_markup : Bool,
) -> (Int32, Map[String, (String, String)]) raise {
  let state = Ref(seed)
  let context = random_context()
  let failures : Map[String, (String, String)] = Map([])
  let mut written = 0
  let add_failure = (kind : String, text : String, details : String) => {
    if failures.get(kind) is Some((shortest, _)) &&
      shortest.length() <= text.length() {
      return
    }
    failures.set(kind, (text, details))
  }
  for _ in 0..<count {
    let output = StringBuilder()
    let style = { has_markup, has_default: chance(state, 75), }
    random_element(state, output, 3, true, style)
    let text = output.to_string()
    let nodes = @nodes.read_all(@reader.XamlTextReader::new(text, context)) catch {
      _ => continue
    }
    let indent = chance(state, 50)
    ignore(write_all(nodes, context~, mode=SystemXaml, indent~)) catch {
      _ => ()
    }
    let writer = @writer.XamlTextWriter::new(context, indent~)
    @nodes.transfer(@nodes.NodeListReader::new(nodes), writer) catch {
      error if is_expected_failure(error) => continue
      error => {
        let kind = if error is InvalidNode(message~, ..) {
          message
        } else {
          "unbalanced"
        }
        add_failure(kind, text, error.message())
        continue
      }
    }
    written += 1
    let rewritten = writer.text().unwrap_or("")
    let found = @nodes.read_all(@reader.XamlTextReader::new(rewritten, context)) catch {
      error => {
        add_failure("not read", text, "\{error.message()}: \{rewritten}")
        continue
      }
    }
    if comparable(found, context) != comparable(nodes, context) {
      add_failure("other nodes", text, "\{rewritten}\n\{show(nodes)}")
    }
    let kept = declarations(found)
    if !declarations(nodes).iter().all(d => kept.contains(d)) {
      add_failure("other declarations", text, rewritten)
    }
  }
  (written, failures)
}

///|
test "random streams without declarations" {
  let state = Ref(2U)
  let context = random_context()
  let mut written = 0
  for _ in 0..<3000 {
    let output = StringBuilder()
    random_element(state, output, 3, true, {
      has_markup: false,
      has_default: true,
    })
    let text = output.to_string()
    let nodes = @nodes.read_all(@reader.XamlTextReader::new(text, context)) catch {
      _ => continue
    }
    let nodes = nodes.filter(node => !(node is NamespaceDeclaration(..)))
    let writer = @writer.XamlTextWriter::new(context)
    @nodes.transfer(@nodes.NodeListReader::new(nodes), writer) catch {
      UnbalancedStream(reason=DuplicateMember | SecondValueInMember(_), ..) =>
        continue
      error => fail("\{error.message()} for \{text}")
    }
    written += 1
    expect_same_nodes(writer.text().unwrap_or(""), nodes, context)
  }
  assert_true(written > 500)
}

///|
test "random documents keep their nodes" {
  for has_markup in [false, true] {
    let (written, failures) = check_random_documents(1, 3000, has_markup)
    for kind, failure in failures {
      println("\{kind}: \{failure.0}\n\{failure.1}\n")
    }
    assert_eq(failures.length(), 0)
    assert_true(written > 500)
  }
}

///|
/// A random element with attributes, a key in an element, construction directives and text that can be white space.
fn random_keyed_element(state : Ref[UInt32]) -> String {
  let name = pick(state, [
    "local:Point", "local:Mixed", "local:Note", "local:Dot", "local:Table", "local:Gauge",
    "local:Unknown", "Button", "Panel", "Paragraph", "x:String",
  ])
  let output = StringBuilder()
  output.write_string("<\{name}")
  for
    attribute in [
      "Dock.Side='1'", "Dock.Size='{Button Tag=a}'", "Name='n'", "Tag='{Label}'",
      "X=' 1 '", "x:Uid='u'", "x:FactoryMethod='f'", "xml:lang='e'", "xml:space='preserve'",
      "xml:space='default'",
    ] {
    if chance(state, 25) && !output.to_string().contains(attribute[:9]) {
      output.write_string(" \{attribute}")
    }
  }
  output.write_char('>')
  let parts = []
  for
    choices in [
      [
        "<x:Key><Label xmlns:d='urn:d'/></x:Key>", "<x:Key><Label/></x:Key>", "<x:Key>a</x:Key>",
      ],
      ["<x:Arguments><x:String>a</x:String></x:Arguments>"],
      ["<x:FactoryMethod>g</x:FactoryMethod>"],
      ["<Dock.Size>2</Dock.Size>"],
      ["<Grid.Row><Label/></Grid.Row>"],
      ["<Button/>"],
      ["   ", "a", " a "],
    ] {
    if chance(state, 45) {
      parts.push(pick(state, choices))
    }
  }
  shuffle(state, parts)
  for part in parts {
    output.write_string(part)
  }
  output.write_string("</\{name}>")
  if chance(state, 30) {
    "<local:Table>\{output}</local:Table>"
  } else {
    output.to_string()
  }
}

///|
fn[T] shuffle(state : Ref[UInt32], values : Array[T]) -> Unit {
  for place in 0..<values.length() {
    values.swap(place, place + next_random(state, values.length() - place))
  }
}

///|
/// `nodes` with the members of each object in a random order.
fn with_shuffled_members(
  state : Ref[UInt32],
  nodes : Array[@nodes.XamlNode],
) -> Array[@nodes.XamlNode] {
  // The nodes before each open object, and the members of the object around it.
  let open = []
  let mut current : Array[@nodes.XamlNode] = []
  let mut members : Array[Array[@nodes.XamlNode]] = []
  for node in nodes {
    current.push(node)
    match node {
      StartObject(_) | GetObject => {
        open.push((current, members))
        current = []
        members = []
      }
      EndMember => {
        members.push(current)
        current = []
      }
      EndObject => {
        guard open.pop() is Some((before, outer)) else { break }
        shuffle(state, members)
        current = [..before, ..members.flatten(), node]
        members = outer
      }
      _ => ()
    }
  }
  current
}

///|
/// `nodes` for comparison without the directives that are only attributes, and those in a fixed order.
fn without_movable(
  nodes : Array[@nodes.XamlNode],
  context : @schema.SchemaContext,
) -> (Array[@nodes.XamlNode], Array[String]) {
  let kept = []
  let movable = []
  let mut skipped = 0
  for node in comparable(nodes, context) {
    if node is StartMember(Directive(name="Uid" | "lang", ..)) {
      skipped = 3
    }
    if skipped > 0 {
      skipped -= 1
      movable.push(node.describe())
    } else {
      kept.push(node)
    }
  }
  movable.sort()
  (kept, movable)
}

///|
test "random member orders" {
  let state = Ref(3U)
  let context = random_context()
  let mut written = 0
  for _ in 0..<10000 {
    let text = document(random_keyed_element(state))
    let nodes = @nodes.read_all(@reader.XamlTextReader::new(text, context)) catch {
      _ => continue
    }
    let nodes = with_shuffled_members(state, nodes)
    // No form gives some of the orders.
    let output = write_all(nodes, context~) catch { _ => continue }
    written += 1
    let found = read_text(output, context)
    if without_movable(found, context) != without_movable(nodes, context) {
      fail("other nodes in \{output}:\n\{show(found)}\nfor\n\{show(nodes)}")
    }
  }
  assert_true(written > 2000)
}
