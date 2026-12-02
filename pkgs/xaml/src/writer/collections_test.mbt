// The collections, dictionaries and get objects of the object writer.

///|
/// `Panel` with the read-only content `Children`, a collection of `Button`, and the members `Tags`, whose
/// getter gives null, `Own`, which is no collection, `Written`, which has no getter, and `Broken`, whose
/// getter raises.
fn panel_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let buttons = local_type("ButtonList")
  context_of([
    recorded_type(trace, ui("Panel"), content="Children", members=[
      ("Width", @schema.double_type),
    ])
    .add_member(
      "Children",
      value_type=buttons,
      getter=own_collection(trace, buttons),
    )
    .add_member("Tags", value_type=buttons, getter=_ => Null)
    .add_member(
      "Own",
      value_type=ui("Button"),
      getter=own_collection(trace, ui("Button")),
    )
    .add_member("Written", value_type=buttons, setter=(_, _) => ())
    .add_member("Broken", value_type=buttons, getter=_ => {
      raise @schema.ValueError("not ready")
    }),
    recorded_type(trace, ui("Button"), members=[
      ("Content", @schema.object_type),
    ]),
    recorded_list(trace, buttons, item=ui("Button")),
    recorded_list(trace, local_type("List")),
    recorded_list(trace, local_type("PointList"), item=local_type("Point")),
    recorded_type(trace, local_type("Point"), type_converter=point_converter),
  ])
}

///|
test "items of a read-only collection" {
  let trace = []
  let result = load(
    panel_context(trace),
    "<Panel><Button Content=\"1\"/><Button Content=\"2\"/></Panel>",
  )
  assert_eq(loaded(result).type_name, ui("Panel"))
  assert_eq(trace, [
    "new Panel", "new Button", "Button.Content = \"1\"", "ButtonList adds Button",
    "new Button", "Button.Content = \"2\"", "ButtonList adds Button",
  ])
}

///|
test "converter-backed collection item" {
  let trace = []
  let result = load(
    panel_context(trace),
    "<local:PointList><local:Point>1 2</local:Point></local:PointList>",
  )
  assert_eq(trace, ["new PointList", "PointList adds Point"])
  let point = loaded(loaded(result).values["0"])
  assert_eq(point.values.get("Y"), Some(String("2")))
}

///|
test "raw and null items" {
  let trace = []
  let items = (values : Array[@nodes.XamlValue]) => {
    object(local_type("List"), [
      directive("_Items", values.map(value => [@nodes.XamlNode::Value(value)])),
    ])
  }
  ignore(load_nodes(panel_context(trace), items([String(" a "), Int(5), Null])))
  assert_eq(trace, [
    "new List", "List adds \" a \"", "List adds Int32 5", "List adds null",
  ])
}

///|
test "an item of another type" {
  expect_load_error(
    panel_context([]),
    "<Panel><Button/><local:Point>1 2</local:Point></Panel>",
    ["{urn:local}ButtonList", "{urn:local}Point", "{urn:ui}Button"],
    "<local:Point>",
  )
}

///|
test "rejected add" {
  let context = context_of([
    recorded_list([], local_type("Full")).collection((_, value) => {
      guard value is String("a") else { raise @schema.ValueError("no room") }
    }),
  ])
  expect_load_error(
    context,
    "<local:Full><x:String>a</x:String><x:String>b</x:String></local:Full>",
    ["{urn:local}Full", "no room"],
    "<x:String>",
  )
  // The span is that of the second item.
  let items = directive("_Items", [text("a"), text("b")])
  expect_node_error(context, object(local_type("Full"), [items]), 3, ["no room"])
}

///|
test "get objects without a value" {
  let context = panel_context([])
  let panel = (name : String) => {
    object(ui("Panel"), [
      prop(ui("Panel"), name, [got([object(ui("Button"), [])])]),
    ])
  }
  expect_node_error(context, panel("Tags"), 2, ["Tags", "{urn:ui}Panel", "null"])
  expect_node_error(context, panel("Written"), 2, [
    "Written", "{urn:ui}Panel", "no getter",
  ])
  expect_node_error(context, panel("Broken"), 2, [
    "Broken", "{urn:ui}Panel", "not ready",
  ])
  expect_load_error(
    context,
    "<Panel><Panel.Tags><Button/></Panel.Tags></Panel>",
    ["Tags", "{urn:ui}Panel", "null"],
    "<Button/>",
  )
}

///|
test "a get object on a member that is not a container" {
  let trace = []
  let context = panel_context(trace)
  let panel = (members : Array[@nodes.XamlNode]) => {
    object(ui("Panel"), [
      prop(ui("Panel"), "Own", [[GetObject], members, [EndObject]]),
    ])
  }
  // The object that the getter gives takes members, and nothing is assigned to `Own`.
  ignore(load_nodes(context, panel(prop(ui("Button"), "Content", [text("a")]))))
  assert_eq(trace, ["new Panel", "Button.Content = \"a\""])
  expect_node_error(context, panel(directive("_Items", [text("a")])), 3, [
    "{urn:ui}Button", "no collection",
  ])
  expect_node_error(context, panel(directive("Arguments", [text("a")])), 3, [
    "Arguments",
  ])
}

///|
test "inherited collection getter" {
  let trace = []
  ignore(
    load(
      derived_context(trace),
      "<Button><Button.Items>a</Button.Items></Button>",
    ),
  )
  assert_eq(trace, ["Control.Items", "List adds \"a\""])
}

///|
/// `Panel` with the dictionaries `Resources`, of any key and item, and `Numbered`, of `x:Int32` keys, and
/// `Style` with the `x:Key` alias `TargetType`.
fn dictionary_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let resources = local_type("Resources")
  let numbered = local_type("Numbered")
  context_of([
    recorded_type(trace, ui("Panel"))
    .add_member(
      "Resources",
      value_type=resources,
      getter=own_collection(trace, resources),
    )
    .add_member(
      "Numbered",
      value_type=numbered,
      getter=own_collection(trace, numbered),
    ),
    recorded_dictionary(trace, resources),
    recorded_dictionary(
      trace,
      numbered,
      key=@schema.int32_type,
      item=ui("Style"),
    ),
    recorded_type(trace, ui("Style"), members=[
      ("TargetType", @schema.object_type),
      ("Tag", @schema.object_type),
    ]).aliased_member(Key, "TargetType"),
    recorded_type(trace, ui("SubStyle"), base=ui("Style")),
    recorded_type(trace, ui("Button")),
  ])
}

///|
test "dictionary items" {
  let trace = []
  ignore(
    load(
      dictionary_context(trace),
      "<Panel><Panel.Resources><Button x:Key=\"a\"/><x:String x:Key=\"b\">text</x:String></Panel.Resources></Panel>",
    ),
  )
  assert_eq(trace, [
    "new Panel", "new Button", "Resources adds \"a\" => Button", "Resources adds \"b\" => \"text\"",
  ])
}

///|
test "typed key text" {
  let trace = []
  ignore(
    load(
      dictionary_context(trace),
      "<Panel><Panel.Numbered><Style x:Key=\"7\"/></Panel.Numbered></Panel>",
    ),
  )
  assert_eq(trace, ["new Panel", "new Style", "Numbered adds Int32 7 => Style"])
}

///|
test "key as an element" {
  let trace = []
  let context = dictionary_context(trace)
  ignore(
    load(
      context, "<Panel><Panel.Numbered><Style><x:Key><x:Int32>7</x:Int32></x:Key></Style></Panel.Numbered></Panel>",
    ),
  )
  assert_eq(trace, ["new Panel", "new Style", "Numbered adds Int32 7 => Style"])
  // Text in an object is not converted.
  expect_load_error(
    context,
    "<Panel><Panel.Numbered><Style><x:Key><x:String>7</x:String></x:Key></Style></Panel.Numbered></Panel>",
    ["{urn:local}Numbered", "x:Key", "\"7\"", "Int32"],
    "<Style>",
  )
}

///|
test "implicit key" {
  let trace = []
  ignore(
    load(
      dictionary_context(trace),
      "<Panel><Panel.Resources><Style TargetType=\"a\"/><SubStyle TargetType=\"b\"/><Style/></Panel.Resources></Panel>",
    ),
  )
  assert_eq(trace, [
    "new Panel", "new Style", "Style.TargetType = \"a\"", "Resources adds \"a\" => Style",
    "new SubStyle", "SubStyle.TargetType = \"b\"", "Resources adds \"b\" => SubStyle",
    "new Style", "Resources adds null => Style",
  ])
}

///|
test "explicit null key" {
  let trace = []
  let context = dictionary_context(trace)
  let style = object(ui("Style"), [
    directive("Key", [[Value(Null)]]),
    prop(ui("Style"), "TargetType", [text("a")]),
  ])
  ignore(
    load_nodes(
      context,
      object(local_type("Resources"), [directive("_Items", [style])]),
    ),
  )
  assert_eq(trace, [
    "new Resources", "new Style", "Style.TargetType = \"a\"", "Resources adds null => Style",
  ])
  expect_node_error(
    context,
    object(local_type("Numbered"), [directive("_Items", [style])]),
    2,
    ["{urn:local}Numbered", "x:Key", "null", "Int32"],
  )
}

///|
test "dictionary item without a key" {
  let context = dictionary_context([])
  expect_load_error(
    context,
    "<Panel><Panel.Resources><Button/></Panel.Resources></Panel>",
    ["{urn:ui}Button", "x:Key", "{urn:ui}Panel.Resources"],
    "<Button/>",
  )
  expect_node_error(
    context,
    object(local_type("Resources"), [directive("_Items", [text("a")])]),
    2,
    ["\"a\"", "x:Key", "{urn:local}Resources"],
  )
}

///|
test "key that does not convert" {
  expect_load_error(
    dictionary_context([]),
    "<Panel><Panel.Numbered><Style x:Key=\"first\"/></Panel.Numbered></Panel>",
    ["x:Key", "\"first\""],
    "first",
  )
}

///|
test "keys outside a dictionary" {
  let trace = []
  ignore(load(dictionary_context(trace), "<Style x:Key=\"a\" Tag=\"b\"/>"))
  assert_eq(trace, ["new Style", "Style.Tag = \"b\""])
}

///|
test "arguments of a dictionary" {
  let trace = []
  let sized = recorded_dictionary(trace, local_type("Sized")).add_constructor(
    [@schema.XamlParameter::new("size", @schema.int32_type)],
    (_, arguments) => {
      trace.push("new Sized(\{shown(arguments[0])})")
      new_element(local_type("Sized"), trace)
    },
  )
  ignore(
    load(
      context_of([sized]),
      "<local:Sized><x:Arguments><x:Int32>4</x:Int32></x:Arguments><x:String x:Key=\"a\">b</x:String></local:Sized>",
    ),
  )
  assert_eq(trace, ["new Sized(Int32 4)", "Sized adds \"a\" => \"b\""])
}
