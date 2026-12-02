// The object writer as a writer of a node stream, and the objects and members that it creates and sets.

///|
/// `Button`, `Panel` and `local:Box`, and `Grid` with the attached member `Row`.
fn simple_context(trace : Array[String]) -> @schema.SchemaContext raise {
  context_of([
    recorded_type(trace, ui("Button"), members=[
      ("Content", @schema.object_type),
      ("Tag", @schema.object_type),
    ]),
    recorded_type(trace, ui("Panel"), members=[
      ("Width", @schema.double_type),
      ("Tag", @schema.object_type),
    ]),
    recorded_type(trace, ui("Label")),
    recorded_type(trace, local_type("Box"), members=[
      ("Child", ui("Button")),
      ("Text", @schema.string_type),
    ]),
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      setter=recorded_setter("Grid.Row"),
    ),
  ])
}

///|
test "load a simple object" {
  let trace = []
  let result = load(simple_context(trace), "<Button Content=\"OK\"/>")
  let button = loaded(result)
  assert_eq(button.type_name, ui("Button"))
  assert_eq(button.values.get("Content"), Some(String("OK")))
  assert_eq(trace, ["new Button", "Button.Content = \"OK\""])
}

///|
test "members are set in the order of the stream" {
  let trace = []
  let result = load(
    simple_context(trace),
    "<local:Box Text=\"a\" Grid.Row=\"2\"><local:Box.Child><Button Tag=\"b\"/></local:Box.Child></local:Box>",
  )
  assert_eq(trace, [
    "new Box", "Box.Text = \"a\"", "Box.Grid.Row = Int32 2", "new Button", "Button.Tag = \"b\"",
    "Box.Child = Button",
  ])
  assert_eq(loaded(result).values.get("Grid.Row"), Some(Int(2)))
}

///|
test "a result only after a successful close" {
  let writer = @writer.XamlObjectWriter::new(simple_context([]))
  for node in [..standard, ..object(ui("Button"), [])] {
    writer.write_node(node)
  }
  assert_true(writer.result() is None)
  writer.close()
  assert_true(writer.result() is Some(Object(_)))
}

///|
test "close completes the open members and objects" {
  let trace = []
  let writer = @writer.XamlObjectWriter::new(simple_context(trace))
  writer.write_node(StartObject(ui("Button")))
  writer.write_node(StartMember(Member(owner=ui("Button"), name="Content")))
  writer.write_node(Value(String("OK")))
  writer.close()
  assert_true(writer.result() is Some(Object(_)))
  assert_eq(trace, ["new Button", "Button.Content = \"OK\""])
}

///|
test "the same error after an error" {
  let writer = @writer.XamlObjectWriter::new(simple_context([]))
  let failure = (node : @nodes.XamlNode) => {
    try writer.write_node(node) catch {
      error => Some(error)
    } noraise {
      _ => None
    }
  }
  let first = failure(StartObject(ui("Slider")))
  guard first is Some(InvalidNode(index=0, message~, ..)) else {
    fail("no error")
  }
  assert_true(message.contains("Slider"))
  assert_eq(failure(StartObject(ui("Button"))), first)
  let closed = try writer.close() catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_eq(closed, first)
  assert_true(writer.result() is None)
}

///|
test "unbalanced streams" {
  let context = simple_context([])
  let button = object(ui("Button"), [])
  expect_node_error(context, [..button, ..button], 2, ["root"])
  let empty = @writer.XamlObjectWriter::new(context)
  let error = try empty.close() catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_true(error is Some(UnbalancedStream(reason=MissingRoot, ..)))
}

///|
test "type without a parameterless constructor" {
  let parameters = (names : Array[String]) => {
    names.map(name => @schema.XamlParameter::new(name, @schema.double_type))
  }
  let context = context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Thickness")
    .add_constructor(parameters(["uniform"]), (_, _) => Null)
    .add_constructor(parameters(["left", "top", "right", "bottom"]), (_, _) => {
      Null
    }),
    @schema.XamlTypeDefinition::new("urn:ui", "Shape")
    .abstract_type()
    .add_constructor([], (_, _) => Null),
  ])
  expect_load_error(
    context,
    "<Thickness/>",
    ["{urn:ui}Thickness"],
    "<Thickness/>",
  )
  expect_load_error(
    context,
    "<Shape/>",
    ["{urn:ui}Shape", "abstract"],
    "<Shape/>",
  )
}

///|
test "a constructor that fails" {
  let context = context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Broken").add_constructor([], (
      _,
      _,
    ) => raise @schema.ValueError("no handle")),
    @schema.XamlTypeDefinition::new("urn:ui", "Nothing").add_constructor([], (
      _,
      _,
    ) => Null),
  ])
  expect_load_error(
    context,
    "<Broken/>",
    ["{urn:ui}Broken", "no handle"],
    "<Broken/>",
  )
  expect_load_error(
    context,
    "<Nothing/>",
    ["{urn:ui}Nothing", "null"],
    "<Nothing/>",
  )
}

///|
test "a setter that fails" {
  let context = context_of([
    recorded_type([], ui("Panel")).add_member(
      "Width",
      value_type=@schema.double_type,
      setter=(_, _) => raise @schema.ValueError("too wide"),
    ),
  ])
  expect_load_error(
    context,
    "<Panel Width=\"12.5\"/>",
    ["{urn:ui}Panel", "Width", "too wide"],
    "12.5",
  )
}

///|
test "read-only member" {
  let context = context_of([
    recorded_type([], ui("Panel")).add_member(
      "Count",
      value_type=@schema.int32_type,
      getter=_ => Int(0),
    ),
  ])
  expect_load_error(
    context,
    "<Panel Count=\"3\"/>",
    ["{urn:ui}Panel", "Count"],
    "Count=\"3\"",
  )
}

///|
test "attached member on a value that is no object handle" {
  expect_load_error(
    simple_context([]),
    "<x:Int32 Grid.Row=\"1\"/>",
    ["Row", "Int32"],
    "Grid.Row=\"1\"",
  )
}

///|
test "unknown member" {
  let context = simple_context([])
  expect_load_error(
    context,
    "<Button Colour=\"Red\"/>",
    ["unknown member", "Colour", "{urn:ui}Button"],
    "Colour=\"Red\"",
  )
  expect_load_error(
    context,
    "<Button Grid.Column=\"1\"/>",
    ["unknown attached member", "Column", "{urn:ui}Grid"],
    "Grid.Column=\"1\"",
  )
}

///|
test "unknown type" {
  let context = simple_context([])
  expect_load_error(
    context,
    "<Panel><Panel.Tag><Slider/></Panel.Tag></Panel>",
    ["unknown type", "{urn:ui}Slider"],
    "<Slider/>",
  )
  expect_load_error(
    context,
    "<Panel xmlns:z=\"urn:zzz\"><Panel.Tag><z:Widget/></Panel.Tag></Panel>",
    ["unknown type", "{urn:zzz}Widget"],
    "<z:Widget/>",
  )
}

///|
test "unknown directives" {
  let context = simple_context([])
  expect_load_error(
    context,
    "<Button x:Nonsense=\"1\"/>",
    ["unknown directive", "{\{language}}Nonsense"],
    "x:Nonsense=\"1\"",
  )
  // `x:Members` is a directive that is allowed as an element only.
  expect_load_error(
    context,
    "<Button x:Members=\"a\"/>",
    ["unknown directive", "{\{language}}Members"],
    "x:Members=\"a\"",
  )
  expect_load_error(
    context,
    "<Button xmlns:z=\"urn:zzz\" z:Wide=\"1\"/>",
    ["unknown directive", "{urn:zzz}Wide"],
    "z:Wide=\"1\"",
  )
}

///|
test "content without a target" {
  expect_load_error(
    simple_context([]),
    "<local:Box>hello</local:Box>",
    ["{urn:local}Box", "no content property"],
    "hello",
  )
}

///|
test "two spellings of one member" {
  let context = simple_context([])
  expect_load_error(
    context,
    "<Button Content=\"A\" Button.Content=\"B\"/>",
    ["Content"],
    "Button.Content=\"B\"",
  )
  expect_load_error(
    context,
    "<Button Content=\"A\"><Button.Content>B</Button.Content></Button>",
    ["Content"],
    "<Button.Content>",
  )
  // The two XAML language namespaces are one.
  for name in ["Name", "Uid", "FactoryMethod", "Shared"] {
    expect_load_error(
      context,
      "<Button xmlns:y=\"http://schemas.microsoft.com/winfx/2009/xaml\" x:\{name}=\"a\" y:\{name}=\"b\"/>",
      ["set twice", name],
      "y:\{name}=\"b\"",
    )
  }
}

///|
test "two values in one member" {
  expect_node_error(
    simple_context([]),
    object(ui("Button"), [prop(ui("Button"), "Tag", [text("a"), text("b")])]),
    3,
    ["Tag"],
  )
  let trace = []
  expect_node_error(
    simple_context(trace),
    object(ui("Panel"), [
      prop(ui("Panel"), "Tag", [
        object(ui("Button"), []),
        object(ui("Label"), []),
      ]),
    ]),
    4,
    ["Tag", "start object {urn:ui}Label"],
  )
  assert_eq(trace, ["new Panel", "new Button", "Panel.Tag = Button"])
}

///|
test "several values in unknown content" {
  let slider = object(ui("Slider"), [
    directive("_UnknownContent", [text("a"), object(ui("Label"), []), text("b")]),
  ])
  inspect(written(slider), content="<Slider>a<Label/>b</Slider>")
  // The object writer reports the type, which is not registered, and not the values.
  expect_node_error(simple_context([]), slider, 0, [
    "unknown type {urn:ui}Slider",
  ])
}

///|
test "effects that stay after a failure" {
  let trace = []
  let context = simple_context(trace)
  expect_load_error(
    context,
    "<local:Box Text=\"a\"><local:Box.Child><Button Content=\"b\" Tag=\"c\" Colour=\"red\"/></local:Box.Child></local:Box>",
    ["Colour"],
    "Colour=\"red\"",
  )
  // The objects and members before the failure are made, and nothing after it.
  assert_eq(trace, [
    "new Box", "Box.Text = \"a\"", "new Button", "Button.Content = \"b\"", "Button.Tag = \"c\"",
  ])
  trace.clear()
  expect_node_error(
    context,
    object(ui("Button"), [
      prop(ui("Button"), "Content", [text("b")]),
      prop(ui("Button"), "Colour", [text("red")]),
    ]),
    4,
    ["Colour"],
  )
  assert_eq(trace, ["new Button", "Button.Content = \"b\""])
}

///|
test "deep nesting" {
  let levels = 100_000
  let context = context_of([
    recorded_type([], ui("Border"), content="Child", members=[
      ("Child", @schema.object_type),
    ]),
    recorded_list([], local_type("List")),
  ])
  let settings = @writer.LoadSettings::new(max_depth=levels)
  for name in ["Border", "local:List"] {
    let text = "<\{name}>".repeat(levels) + "</\{name}>".repeat(levels)
    let mut inner = loaded(load(context, text, settings~))
    let mut depth = 1
    while inner.values.get(if name == "Border" { "Child" } else { "0" })
          is Some(child) {
      inner = loaded(child)
      depth += 1
    }
    assert_eq(depth, levels)
  }
}
