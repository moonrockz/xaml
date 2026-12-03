// The scenarios of `parse`, `load` and `save`.

///|
/// The fixtures that other packages use too.
using @fixtures {
  ui,
  ui_type,
  local_type,
  element,
  element_of,
  element_key,
  new_element,
  ui_element,
  kept_getter,
  kept_setter,
  kept_type,
  saved_type,
  saved_context,
  saved_list,
  saved_dictionary,
  with_container,
  ui_list,
  as_scope,
  with_store,
  with_attached,
  attached_name,
  stored_value,
  store_value,
  with_constructor,
  with_arguments,
  immutable_type,
  described_by,
  parameters_of,
  element_maker,
  as_extension,
  point,
  point_type,
  point_converter,
  expect_same_graph,
  random,
}

///|
let modes : Array[@xaml.WriterMode] = [RoundTrip, SystemXaml]

///|
/// `Button`, `Panel`, `Label`, `Node` and the name scope `Card`, with the members of the scenarios, and what `more`
/// adds.
fn service_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let string = @schema.string_type
  let double = @schema.double_type
  let named = (
    name : String,
    content : String,
    members : Array[(String, @nodes.XamlTypeName)],
  ) => {
    saved_type(
      ui_type(name),
      [("Name", string), ("Tag", object), ("Content", object), ..members],
      content~,
    ).aliased_member(Name, "Name")
  }
  let button = named("Button", "Content", []).add_member(
    "IsEnabled",
    value_type=@schema.boolean_type,
    getter=target => {
      element_of(target).values.get("IsEnabled").unwrap_or(Bool(true))
    },
    setter=kept_setter("IsEnabled"),
    default_value=Bool(true),
  )
  let panel = named("Panel", "Children", [("Width", double), ("Child", object)])
    |> with_container("Children", ui_type("ElementList"))
  saved_context(
    [
      button,
      panel,
      named("Label", "Content", [("Target", object), ("Owner", object)]),
      named("Node", "Content", [("Next", object), ("Peer", object)]),
      as_scope(named("Card", "Content", [])),
      saved_list(ui_type("ElementList")),
      ..more,
    ],
  )
}

///|
/// A `Panel` with `items` in `Children` and the other values `values`.
fn panel_of(
  items : Array[@nodes.XamlValue],
  values~ : Array[(String, @nodes.XamlValue)] = [],
) -> @nodes.XamlValue {
  ui_element("Panel", [("Children", ui_list("ElementList", items)), ..values])
}

///|
/// The items in `Children`.
fn children(panel : @nodes.XamlValue) -> Array[@nodes.XamlValue] raise {
  element(element(panel).values["Children"]).items.map(item => item.1)
}

///|
/// The error of `run`.
fn[T] write_error(
  run : () -> T raise @nodes.XamlWriteError,
) -> @nodes.XamlWriteError raise {
  try run() catch {
    error => error
  } noraise {
    _ => fail("no error")
  }
}

///|
fn message_of(error : @nodes.XamlWriteError) -> String {
  match error {
    ReaderFailed(diagnostics~) => diagnostics.map(d => d.message).join("\n")
    _ => error.message()
  }
}

///|
/// Check that the message of `error` has every text of `texts`.
fn expect_texts(
  error : @nodes.XamlWriteError,
  texts : Array[String],
) -> Unit raise {
  let message = message_of(error)
  for text in texts {
    if !message.contains(text) {
      fail("\{text} is not in \{message}")
    }
  }
}

///|
/// Save `value` in each mode, check that each text loads as an equal graph and give the texts.
fn round_trip(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
) -> Array[String] raise {
  modes.map(mode => saved_and_parsed(context, value, mode, "the graph"))
}

///|
/// Save `value`, check that the text is parsed to an equal graph and give the text. An error names `source`.
fn saved_and_parsed(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  writer_mode : @xaml.WriterMode,
  source : String,
) -> String raise {
  let settings = @xaml.SaveSettings::new(writer_mode~)
  let text = @xaml.save(value, context, settings~) catch {
    error => fail("cannot save \{source}: \{message_of(error)}")
  }
  let { root, .. } = @xaml.parse(text, context) catch {
    error => fail("cannot parse \{source}: \{message_of(error)} in \{text}")
  }
  expect_same_graph(value, root, "\{source}: \{text}")
  text
}

///|
test "parse a document" {
  let text =
    #|<Panel xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"><Button x:Name="ok" Content="OK"/></Panel>
  let { root, root_name_scope, } = @xaml.parse(text, service_context())
  guard children(root) is [button] else { fail("no button") }
  assert_true(element(button).type_name == ui_type("Button"))
  assert_eq(element(button).values["Content"], String("OK"))
  assert_true(root_name_scope.find("ok") == Some(button))
}

///|
test "malformed XML" {
  let text = "<Panel xmlns=\"urn:ui\"><Button></Panel>"
  let context = service_context()
  let error = write_error(() => @xaml.parse(text, context))
  guard error is ReaderFailed(diagnostics~) else { fail("another error") }
  assert_eq(diagnostics.map(d => d.code), ["xml-malformed"])
  assert_true(diagnostics[0].span is Some(_))
}

///|
test "document without a root" {
  for text in ["", " \n ", "<!-- nothing -->"] {
    let context = service_context()
    let error = write_error(() => @xaml.parse(text, context))
    assert_true(error is ReaderFailed(..))
  }
}

///|
test "object writer error" {
  let text = "<Panel xmlns=\"urn:ui\" Width=\"wide\"/>"
  let context = service_context()
  let error = write_error(() => @xaml.parse(text, context))
  expect_texts(error, ["Width", "\"wide\""])
  guard error is InvalidNode(span=Some(span), ..) else { fail("no span") }
  assert_eq(text[span.start.offset:span.end.offset].to_owned(), "wide")
}

///|
test "load settings" {
  let dial = @nodes.XamlTypeName::new(
    "clr-namespace:Company;assembly=lib", "Dial",
  )
  let context = saved_context([
    saved_type(dial, [("Next", @schema.object_type)]),
  ])
  let text = "<Dial xmlns='clr-namespace:Company'><Dial.Next><Dial/></Dial.Next></Dial>"
  let settings = @xaml.LoadSettings::new(local_scope="lib")
  let { root, .. } = @xaml.parse(text, context, settings~)
  assert_true(element(root).type_name == dial)
  expect_texts(write_error(() => @xaml.parse(text, context)), ["Dial"])
  let expect_code = (
    text : String,
    settings : @xaml.LoadSettings,
    code : String,
  ) => {
    let error = write_error(() => @xaml.parse(text, context, settings~))
    guard error is ReaderFailed(diagnostics~) else { fail("another error") }
    assert_eq(diagnostics.map(d => d.code), [code])
  }
  expect_code(
    text,
    @xaml.LoadSettings::new(local_scope="lib", max_depth=1),
    "depth-limit",
  )
  expect_code(
    "<Dial xmlns='clr-namespace:Company' Next='{Dial Next={Dial}}'/>",
    @xaml.LoadSettings::new(local_scope="lib", max_extension_depth=1),
    "extension-depth-limit",
  )
}

///|
test "load into an object" {
  let context = service_context()
  let root = panel_of([])
  guard root is Object(root_object) else { fail("not an object") }
  let settings = @xaml.LoadSettings::new(root_object~)
  let parsed = @xaml.parse(
    "<Panel xmlns='urn:ui'><Button Content='a'/></Panel>",
    context,
    settings~,
  )
  assert_true(parsed.root == root)
  // The settings have no state of the load.
  let copied = @xaml.load(
    @reader.XamlObjectReader::new(
      panel_of([ui_element("Button", [("Content", String("b"))])]),
      context,
    ),
    context,
    settings~,
  )
  assert_true(copied.root == root)
  assert_eq(children(root).map(button => element(button).values["Content"]), [
    String("a"),
    String("b"),
  ])
  expect_texts(
    write_error(() => {
      @xaml.parse("<Button xmlns='urn:ui'/>", context, settings~)
    }),
    ["Panel", "Button"],
  )
}

///|
test "copy a graph" {
  let context = service_context()
  let button = (text : String) => {
    ui_element("Button", [("Content", String(text))])
  }
  let panel = panel_of([button("a"), button("b")])
  let reader = @reader.XamlObjectReader::new(panel, context)
  let { root, .. } = @xaml.load(reader, context)
  expect_same_graph(panel, root, "the copy")
  assert_true(root != panel)
  for i, child in children(panel) {
    assert_true(child != children(root)[i])
  }
}

///|
/// `Pen` and `MadePen`, which a constructor and the factory method `Make` create from their brush, each with an incomplete
/// descriptor.
fn pen_types() -> Array[@schema.XamlTypeDefinition] {
  let taken = [("Brush", @schema.object_type)]
  let thick = (name : String) => {
    kept_type(ui_type(name), [("Thickness", @schema.double_type)])
    |> with_arguments(taken)
  }
  let pen = with_constructor(thick("Pen"), "Pen", taken).instance_descriptor(
    described_by(["Brush"], complete=false),
  )
  let made = ui_type("MadePen")
  let made_pen = thick("MadePen")
    .add_factory_method(
      "Make",
      parameters_of(taken),
      element_maker(made, taken),
    )
    .instance_descriptor(
      described_by(["Brush"], complete=false, factory_method=(made, "Make")),
    )
  [pen, made_pen]
}

///|
fn pen(name : String) -> @nodes.XamlValue {
  ui_element(name, [
    ("Brush", ui_element("Label", [])),
    ("Thickness", Double(2.0)),
  ])
}

///|
test "members before construction arguments" {
  let context = service_context(more=pen_types())
  let value = pen("Pen")
  let error = write_error(() => {
    @xaml.load(@reader.XamlObjectReader::new(value, context), context)
  })
  expect_texts(error, ["Pen", "has no constructor without parameters"])
  let settings = @reader.ObjectReaderSettings::new(construction_first=true)
  let reader = @reader.XamlObjectReader::new(value, context, settings~)
  expect_same_graph(value, @xaml.load(reader, context).root, "the copy")
}

///|
test "error without a span" {
  let narrow = saved_type(ui_type("Narrow"), []).add_member(
    "Width",
    value_type=@schema.double_type,
    getter=kept_getter("Width"),
    setter=(_, _) => raise @schema.ValueError("too wide"),
  )
  let context = service_context(more=[narrow])
  let value = ui_element("Narrow", [("Width", Double(9.0))])
  let error = write_error(() => {
    @xaml.load(@reader.XamlObjectReader::new(value, context), context)
  })
  expect_texts(error, ["Width", "too wide"])
  assert_true(error is InvalidNode(span=None, ..))
}

///|
test "save an object" {
  let context = service_context()
  let save = (value : @nodes.XamlValue) => @xaml.save(value, context)
  let button = ui_element("Button", [("Tag", String("OK"))])
  assert_eq(save(button), "<Button xmlns=\"urn:ui\" Tag=\"OK\"/>")
  assert_eq(
    save(ui_element("Button", [("Content", String("OK"))])),
    "<Button xmlns=\"urn:ui\">OK</Button>",
  )
  assert_eq(
    save(panel_of([button], values=[("Width", Double(10.0))])),
    "<Panel xmlns=\"urn:ui\" Width=\"10\">\n  <Button Tag=\"OK\"/>\n</Panel>",
  )
}

///|
test "object reader failure" {
  let size = with_constructor(kept_type(ui_type("Size"), []), "Size", [
    ("Width", @schema.double_type),
  ])
  let panel = ui_element("Panel", [("Child", ui_element("Size", []))])
  let context = service_context(more=[size])
  let error = write_error(() => @xaml.save(panel, context))
  assert_true(error is ReaderFailed(..))
  expect_texts(error, ["Size", "no default constructor"])
}

///|
test "text writer failure" {
  let label = ui_element("Label", [("Content", String("a\u{0}b"))])
  let panel = ui_element("Panel", [("Child", label)])
  let context = service_context()
  let error = write_error(() => @xaml.save(panel, context))
  guard error is InvalidNode(node=Value(value), span=None, ..) else {
    fail("another error")
  }
  assert_eq(value, String("a\u{0}b"))
}

///|
test "writer mode setting" {
  let extension = (name : String) => {
    as_extension(saved_type(local_type(name), []))
  }
  let context = service_context(more=[
    extension("Echo"),
    extension("EchoExtension"),
  ])
  let panel = panel_of([new_element(local_type("EchoExtension"))])
  let settings = @xaml.SaveSettings::new(writer_mode=SystemXaml)
  let text = @xaml.save(panel, context, settings~)
  assert_true(text.contains("<local:Echo/>"))
  assert_true(@xaml.save(panel, context).contains("<local:EchoExtension/>"))
}

///|
test "null root" {
  for text in round_trip(service_context(), Null) {
    assert_eq(
      text, "<x:Null xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\"/>",
    )
  }
}

///|
test "content visibility setting" {
  let panel = panel_of([ui_element("Button", [])])
  let settings = @xaml.SaveSettings::new(
    require_explicit_content_visibility=true,
  )
  assert_eq(
    @xaml.save(panel, service_context(), settings~),
    "<Panel xmlns=\"urn:ui\"/>",
  )
}

///|
test "incomplete construction" {
  let context = service_context(more=pen_types())
  for text in round_trip(context, pen("Pen")) {
    assert_eq(
      text,
      (
        #|<Pen xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Thickness="2">
        #|  <x:Arguments>
        #|    <Label/>
        #|  </x:Arguments>
        #|</Pen>
      ),
    )
  }
  for text in round_trip(context, pen("MadePen")) {
    assert_true(text.contains(" x:FactoryMethod=\"Make\" Thickness=\"2\">"))
  }
}

///|
/// `Point`, which a text with a space creates and which has a store, and `Grid` with the attached member `Row`.
fn stored_point_types() -> Array[@schema.XamlTypeDefinition] {
  let double = @schema.double_type
  let point = saved_type(
      point_type(),
      [("X", double), ("Y", double)],
      type_converter=point_converter(separator=" "),
    )
    |> with_store
  let grid = @schema.XamlTypeDefinition::new(ui, "Grid").add_attached_member(
    "Row",
    value_type=@schema.int32_type,
    getter=stored_value("Row"),
    setter=store_value("Row"),
  )
  [point, grid]
}

///|
test "attached member of an object with text" {
  let point = with_attached("Point", [("Row", Int(1))], values=[
    ("X", Double(1.0)),
    ("Y", Double(2.0)),
  ])
  let context = service_context(more=stored_point_types())
  for text in round_trip(context, ui_element("Button", [("Tag", point)])) {
    assert_true(text.contains("<Point Grid.Row=\"1\">1 2</Point>"))
  }
}

///|
test "empty content before an object" {
  let label = ui_element("Label", [
    ("Content", String("")),
    ("Name", String("a")),
    ("Target", ui_element("Button", [])),
    ("Tag", String("b")),
  ])
  let context = service_context()
  let settings = @xaml.SaveSettings::new(writer_mode=RoundTrip)
  let text = @xaml.save(label, context, settings~)
  assert_eq(
    text,
    (
      #|<Label xmlns="urn:ui" Name="a" Content="" Tag="b">
      #|  <Label.Target>
      #|    <Button/>
      #|  </Label.Target>
      #|</Label>
    ),
  )
  expect_same_graph(label, @xaml.parse(text, context).root, text)
}

///|
test "text content kept" {
  let button = ui_element("Button", [("Content", String("  OK"))])
  assert_eq(
    round_trip(service_context(), panel_of([button]))[0],
    (
      #|<Panel xmlns="urn:ui">
      #|  <Button xml:space="preserve">  OK</Button>
      #|</Panel>
    ),
  )
}

///|
test "carriage return in content" {
  let button = ui_element("Button", [("Content", String("a\r\nb"))])
  for text in round_trip(service_context(), button) {
    assert_eq(
      text, "<Button xmlns=\"urn:ui\" xml:space=\"preserve\">a&#xD;\nb</Button>",
    )
  }
}

///|
test "shared reference and cycle" {
  let label = ui_element("Label", [])
  let root = ui_element("Node", [("Tag", label), ("Peer", label)])
  element(root).values["Next"] = ui_element("Node", [("Next", root)])
  ignore(round_trip(service_context(), root))
}

///|
/// 20 `Node` elements in a chain of `Next`, each with a `Peer` that refers to the one before it, and the first one to the
/// last.
fn ring_text() -> String {
  let text = StringBuilder()
  let count = 20
  for index in 0..<count {
    if index == 0 {
      text.write_string(
        "<Node xmlns='urn:ui' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'",
      )
    } else {
      text.write_string("<Node.Next><Node")
    }
    let peer = (index + count - 1) % count
    text.write_string(" Name='n\{index}' Peer='{x:Reference n\{peer}}'>")
  }
  text.write_string("</Node></Node.Next>".repeat(count - 1))
  text.write_string("</Node>")
  text.to_string()
}

///|
test "strongly cyclic graphs parsed and dropped" {
  let context = service_context()
  let text = ring_text()
  let first = @xaml.parse(text, context).root
  for round in 0..<300 {
    let { root, .. } = @xaml.parse(text, context)
    expect_same_graph(first, root, text)
    // Half of the graphs are dropped as they are, and half after the caller took the cycles apart.
    if round % 2 == 0 {
      let mut node = root
      while node is Object(_) {
        let values = element(node).values
        guard values.get("Peer") is Some(Object(_)) else { fail("no peer") }
        values.remove("Peer")
        node = values.get("Next").unwrap_or(Null)
      }
    }
  }
}

///|
test "defaults and immutable types" {
  let members = [
    ("Width", @schema.double_type),
    ("Height", @schema.double_type),
  ]
  let size = ui_element("Size", [
    ("Width", Double(3.0)),
    ("Height", Double(4.0)),
  ])
  let button = ui_element("Button", [("Tag", size)])
  let context = service_context(more=[immutable_type("Size", members)])
  for text in round_trip(context, button) {
    assert_false(text.contains("IsEnabled"))
    assert_true(text.contains("<x:Arguments>"))
  }
  element(button).values["IsEnabled"] = Bool(false)
  for text in round_trip(context, button) {
    assert_true(text.contains("IsEnabled=\"False\""))
  }
}

///|
test "sharing across sibling scopes" {
  let label = ui_element("Label", [])
  let card = () => ui_element("Card", [("Content", label)])
  let context = service_context()
  let text = @xaml.save(panel_of([card(), card()]), context)
  guard children(@xaml.parse(text, context).root) is [first, second] else {
    fail("no cards")
  }
  let first = element(first).values["Content"]
  let second = element(second).values["Content"]
  assert_true(element(first).type_name == ui_type("Label"))
  assert_true(element(second).type_name == ui_type("Label"))
  assert_true(first != second)
}

///|
test "generated name on reload" {
  let label = ui_element("Label", [("Name", String(""))])
  let panel = ui_element("Panel", [("Tag", label), ("Child", label)])
  let context = service_context()
  for text in round_trip(context, panel) {
    let label = element(@xaml.parse(text, context).root).values["Tag"]
    assert_eq(element(label).values["Name"], String("__ReferenceID0"))
  }
}

///|
test "text round trip" {
  let context = service_context()
  let text =
    #|<Panel xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"><Button x:Name="ok" Content="OK"/><Label Target="{x:Reference ok}"/></Panel>
  let { root, .. } = @xaml.parse(text, context)
  // An equal graph has the button in `Target` too.
  ignore(round_trip(context, root))
  guard children(root) is [button, label] else { fail("no items") }
  assert_true(element(label).values["Target"] == button)
}

///|
test "typed key saved and loaded again" {
  let numbered = saved_dictionary(ui_type("Numbered"), key=@schema.int32_type)
  let context = service_context(more=[numbered])
  let text =
    #|<Numbered xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"><Button x:Key="7"/></Numbered>
  let { root, .. } = @xaml.parse(text, context)
  assert_true(element(root).items is [(Int(7), _)])
  for text in round_trip(context, root) {
    assert_true(text.contains("x:Key=\"7\""))
  }
}

///|
/// Check that each mode saves `value`, in which a `Wrapper` needs itself, and that the text does not load.
fn expect_not_reloaded(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
) -> Unit raise {
  for writer_mode in modes {
    let settings = @xaml.SaveSettings::new(writer_mode~)
    let text = @xaml.save(value, context, settings~)
    assert_true(text.contains("x:Arguments") && text.contains("x:Reference"))
    let error = write_error(() => @xaml.parse(text, context))
    expect_texts(error, ["x:Arguments", "Wrapper", "__ReferenceID0"])
  }
}

///|
/// `x:Property` is for `x:Members`, and an object as others everywhere else.
test "member definition saved and loaded again" {
  let context = service_context()
  let { root, .. } = @xaml.parse(
    "<Button xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\"><Button.Tag><x:Property Name=\"Owner\" Type=\"x:String\"/></Button.Tag></Button>",
    context,
  )
  let text = @xaml.save(root, context)
  inspect(
    text,
    content=(
      #|<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
      #|  <Button.Tag>
      #|    <x:Property Name="Owner" Type="x:String"/>
      #|  </Button.Tag>
      #|</Button>
    ),
  )
  assert_eq(@xaml.save(@xaml.parse(text, context).root, context), text)
}

///|
test "object that its own arguments need" {
  let wrapper = immutable_type("Wrapper", [("Value", @schema.object_type)])
  let context = service_context(more=[wrapper])
  let own = ui_element("Wrapper", [])
  element(own).values["Value"] = own
  expect_not_reloaded(context, own)
  let direct = ui_element("Wrapper", [])
  element(direct).values["Value"] = ui_element("Label", [("Owner", direct)])
  expect_not_reloaded(context, direct)
  let transitive = ui_element("Wrapper", [])
  let label = ui_element("Label", [("Owner", transitive)])
  element(transitive).values["Value"] = ui_element("Panel", [("Child", label)])
  expect_not_reloaded(context, transitive)
  expect_not_reloaded(context, panel_of([transitive]))
}

///|
test "types that can only be loaded" {
  let language = "xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'"
  // `Size` does not tell its arguments, and `Bag` does not list its items.
  let size = with_constructor(kept_type(ui_type("Size"), []), "Size", [
    ("Width", @schema.double_type),
  ])
  let bag = saved_type(ui_type("Bag"), []).collection((target, item) => {
    element_of(target).items.push((Null, item))
  })
  let context = service_context(more=[size, bag])
  for
    entry in [
      (
        "Size",
        "<Size xmlns='urn:ui' \{language}><x:Arguments><x:Double>3</x:Double></x:Arguments></Size>",
      ),
      ("Bag", "<Bag xmlns='urn:ui' \{language}><x:Null/></Bag>"),
    ] {
    let (name, text) = entry
    let { root, .. } = @xaml.parse(text, context)
    assert_true(element(root).type_name == ui_type(name))
    for writer_mode in modes {
      let settings = @xaml.SaveSettings::new(writer_mode~)
      let error = write_error(() => @xaml.save(root, context, settings~))
      assert_true(error is ReaderFailed(..))
      expect_texts(error, [name])
    }
  }
}

///|
/// The state of a `Gauge`, which a `Dial` holds.
priv struct GaugeState {
  mut value : @nodes.XamlValue
  mut is_ready : Bool
}

///|
priv struct DialState {
  gauge : GaugeState
  mut label : @nodes.XamlValue
}

///|
test "parse function and URI" {
  // The converter writes a color, and only the parse function reads one.
  let color = saved_type(
    ui_type("Color"),
    [("Name", @schema.string_type)],
    type_converter=@schema.TypeConverter::from_text(
      (_, _) => raise @schema.ValueError("not the parse function"),
      format=(_, value) => {
        guard element(value).values.get("Name") == Some(String("red")) else {
          raise @schema.ValueError("not red")
        }
        "#FF0000"
      },
    ),
  ).parse_function(text => {
    guard text == "#FF0000" else { raise @schema.ValueError("not a color") }
    ui_element("Color", [("Name", String("red"))])
  })
  let probe = saved_type(ui_type("Probe"), [
    ("Fill", ui_type("Color")),
    ("Link", @schema.uri_type),
  ])
  let context = saved_context([color, probe])
  for
    attribute in [
      (
        "Fill=\"#FF0000\"",
        "Fill",
        ui_element("Color", [("Name", String("red"))]),
      ),
      (
        "Link=\"images/my photo.png\"",
        "Link",
        @schema.uri_value(@schema.XamlUri::parse("images/my photo.png")),
      ),
    ] {
    let text = "<Probe xmlns=\"urn:ui\" \{attribute.0}/>"
    let { root, .. } = @xaml.parse(text, context)
    let expected = ui_element("Probe", [(attribute.1, attribute.2)])
    expect_same_graph(expected, root, text)
    assert_eq(round_trip(context, root), [text, text])
  }
}

///|
test "root with a key of its own and inherited members" {
  let gauge_key : @nodes.ObjectKey[GaugeState] = @nodes.ObjectKey::new()
  let dial_key : @nodes.ObjectKey[DialState] = @nodes.ObjectKey::new()
  let gauge_of = (target : @nodes.XamlObject) => {
    guard gauge_key.unwrap(target) is Some(state) else {
      raise @schema.ValueError("not a Gauge")
    }
    state
  }
  let dial_of = (target : @nodes.XamlObject) => {
    guard dial_key.unwrap(target) is Some(state) else {
      raise @schema.ValueError("not a Dial")
    }
    state
  }
  let gauge = @schema.XamlTypeDefinition::new(ui, "Gauge")
    .object_key(gauge_key)
    .add_member(
      "Value",
      value_type=@schema.double_type,
      getter=target => gauge_of(target).value,
      setter=(target, value) => gauge_of(target).value = value,
    )
    .initialization(begin=target => gauge_of(target).is_ready = false, end=target => {
      gauge_of(target).is_ready = true
    })
  let new_dial = (value : @nodes.XamlValue, label : @nodes.XamlValue) => {
    dial_key.wrap(ui_type("Dial"), {
      gauge: { value, is_ready: false, },
      label,
    })
  }
  let dial = @schema.XamlTypeDefinition::new(
      ui,
      "Dial",
      base_type=ui_type("Gauge"),
    )
    .object_key(dial_key)
    .base_view(dial_key, gauge_key, dial => dial.gauge)
    .add_constructor([], (_, _) => Object(new_dial(Null, Null)))
    .add_member(
      "Label",
      value_type=@schema.string_type,
      getter=target => dial_of(target).label,
      setter=(target, value) => dial_of(target).label = value,
    )
  let context = saved_context([gauge, dial])
  for writer_mode in modes {
    let settings = @xaml.SaveSettings::new(writer_mode~)
    let value = @nodes.XamlValue::Object(new_dial(Double(1.5), String("a")))
    let text = @xaml.save(value, context, settings~)
    assert_eq(text, "<Dial xmlns=\"urn:ui\" Label=\"a\" Value=\"1.5\"/>")
    guard @xaml.parse(text, context).root is Object(handle) else {
      fail("no object")
    }
    let { gauge, label, } = dial_of(handle)
    assert_eq(label, String("a"))
    assert_eq(gauge.value, Double(1.5))
    assert_true(gauge.is_ready)
  }
  // Getters of the base type and of the derived type give the same handle, so it is written once.
  let shelf = saved_type(ui_type("Shelf"), [
    ("First", ui_type("Gauge")),
    ("Second", ui_type("Dial")),
  ])
  let context = saved_context([gauge, dial, shelf])
  let value = @nodes.XamlValue::Object(new_dial(Double(1.5), String("a")))
  for writer_mode in modes {
    let settings = @xaml.SaveSettings::new(writer_mode~)
    let text = @xaml.save(
      ui_element("Shelf", [("First", value), ("Second", value)]),
      context,
      settings~,
    )
    inspect(
      text,
      content=(
        #|<Shelf xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Second="{x:Reference __ReferenceID0}">
        #|  <Shelf.First>
        #|    <Dial x:Name="__ReferenceID0" Label="a" Value="1.5"/>
        #|  </Shelf.First>
        #|</Shelf>
      ),
    )
    let { root, .. } = @xaml.parse(text, context)
    let { values, .. } = element(root)
    guard values.get("First") is Some(Object(first)) else { fail("no First") }
    assert_eq(first.type_name(), ui_type("Dial"))
    assert_eq(values.get("Second"), Some(Object(first)))
    assert_eq(dial_of(first).gauge.value, Double(1.5))
  }
}
