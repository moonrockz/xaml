// How the object writer converts and checks member values.

///|
/// A converter of a `local:Point` from two numbers, and of `nothing` to null.
let point_converter : @schema.TypeConverter = @schema.TypeConverter::from_text((
  _,
  text,
) => {
  if text == "nothing" {
    return Null
  }
  guard text.split(" ").collect() is [x, y] else {
    raise @schema.ValueError("not two numbers")
  }
  let value = new_element(local_type("Point"), [])
  let point = loaded(value)
  point.values["X"] = String(x.to_owned())
  point.values["Y"] = String(y.to_owned())
  value
})

///|
/// A converter that does not convert from text.
let textless_converter : @schema.TypeConverter = @schema.TypeConverter::new(
  convert_from=(_, value) => value,
  can_convert_from=(_, _) => false,
)

///|
/// `Probe` with members that convert, decline and fail.
fn conversion_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let one = @schema.TypeConverter::from_text((_, text) => {
    guard text == "one" else { raise @schema.ValueError("not one") }
    Int(1)
  })
  let wide = @schema.TypeConverter::from_text((_, text) => {
    guard text == "wide" else { raise @schema.ValueError("not wide") }
    Double(10)
  })
  let span = @schema.TypeConverter::from_text((_, text) => {
    guard text == "all" else { raise @schema.ValueError("not all") }
    Int(-1)
  })
  let from_point = @schema.TypeConverter::new(
    convert_from=(_, _) => String("converted"),
    can_convert_from=(_, source) => source == local_type("Point"),
  )
  let probe = recorded_type(trace, ui("Probe"), members=[
    ("Width", @schema.double_type),
    ("Name", @schema.string_type),
    ("Plain", local_type("Plain")),
    ("Edges", local_type("Edges")),
    ("Anything", @schema.object_type),
  ]).add_member(
    "Optional",
    value_type=@schema.double_type,
    nullable=true,
    setter=recorded_setter("Optional"),
  )
  for
    entry in [
      ("One", @schema.object_type, one),
      ("Margin", @schema.double_type, wide),
      ("Declined", @schema.object_type, textless_converter),
      ("Size", local_type("Point"), textless_converter),
      ("FromPoint", @schema.object_type, from_point),
      ("Converted", @schema.string_type, from_point),
    ] {
    let (name, value_type, type_converter) = entry
    ignore(
      probe.add_member(
        name,
        value_type~,
        type_converter~,
        setter=recorded_setter(name),
      ),
    )
  }
  context_of([
    probe,
    recorded_type(trace, local_type("Point"), type_converter=point_converter),
    recorded_type(trace, local_type("Plain")),
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Span",
      value_type=@schema.int32_type,
      type_converter=span,
      setter=recorded_setter("Grid.Span"),
    ),
    @schema.XamlTypeDefinition::new("urn:local", "Edges").enumeration(Int32, [
      ("Left", 1L),
    ]),
  ])
}

///|
test "converted value" {
  let trace = []
  let context = conversion_context(trace)
  ignore(load(context, "<Probe Width=\"12.5\" Name=\" a \" Anything=\"5\"/>"))
  assert_eq(trace, [
    "new Probe", "Probe.Width = Double 12.5", "Probe.Name = \" a \"", "Probe.Anything = \"5\"",
  ])
}

///|
test "conversion failure" {
  let trace = []
  let context = conversion_context(trace)
  expect_load_error(
    context,
    "<Probe Width=\"wide\"/>",
    ["Width", "\"wide\"", "{urn:ui}Probe", "\"wide\" is not a valid x:Double"],
    "wide",
  )
  assert_eq(trace, ["new Probe"])
}

///|
test "error from a node list" {
  let writer = @writer.XamlObjectWriter::new(conversion_context([]))
  let nodes = [
    ..standard,
    ..object(ui("Probe"), [prop(ui("Probe"), "Width", [text("wide")])]),
  ]
  let error = try
    @nodes.transfer(@nodes.NodeListReader::new(nodes), writer)
  catch {
    error => error
  } noraise {
    _ => fail("no error")
  }
  guard error
    is InvalidNode(node=Value(String("wide")), index=5, message~, span=None) else {
    fail(error.message())
  }
  assert_true(message.contains("Width") && message.contains("\"wide\""))
}

///|
test "member converter on an object member" {
  let trace = []
  ignore(load(conversion_context(trace), "<Probe One=\"one\"/>"))
  assert_eq(trace, ["new Probe", "Probe.One = Int32 1"])
  // It comes before the converter of the value type.
  trace.clear()
  let text = "<Probe Margin=\"wide\" Grid.Span=\"all\"/>"
  ignore(load(conversion_context(trace), text))
  assert_eq(trace, [
    "new Probe", "Probe.Margin = Double 10", "Probe.Grid.Span = Int32 -1",
  ])
}

///|
test "converter that declines the value" {
  let trace = []
  ignore(load(conversion_context(trace), "<Probe Declined=\"one\"/>"))
  assert_eq(trace, ["new Probe", "Probe.Declined = \"one\""])
}

///|
test "declined value that does not fit" {
  let trace = []
  let context = conversion_context(trace)
  expect_load_error(
    context,
    "<Probe Size=\"one\"/>",
    ["Size", "\"one\"", "{urn:local}Point"],
    "one",
  )
  // A type without a converter.
  expect_load_error(
    context,
    "<Probe Plain=\"one\"/>",
    ["Plain", "\"one\"", "{urn:local}Plain"],
    "one",
  )
  assert_eq(trace, ["new Probe", "new Probe"])
}

///|
test "raw values that are not text" {
  let trace = []
  let context = conversion_context(trace)
  let point = new_element(local_type("Point"), [])
  let probe = (name : String, value : @nodes.XamlValue) => {
    object(ui("Probe"), [prop(ui("Probe"), name, [[Value(value)]])])
  }
  // An assignable value is not converted, and another one only by a converter that accepts it.
  ignore(load_nodes(context, probe("FromPoint", point)))
  ignore(load_nodes(context, probe("Converted", point)))
  ignore(load_nodes(context, probe("Optional", Null)))
  ignore(load_nodes(context, probe("Plain", Null)))
  assert_eq(trace, [
    "new Probe", "Probe.FromPoint = Point", "new Probe", "Probe.Converted = \"converted\"",
    "new Probe", "Probe.Optional = null", "new Probe", "Probe.Plain = null",
  ])
  // An Int32 is not widened to a Double, and null is no value of a value type.
  expect_node_error(context, probe("Width", Int(5)), 2, [
    "Width", "Int(5)", "Double",
  ])
  expect_node_error(context, probe("Width", Null), 2, [
    "Width", "null", "Double",
  ])
  expect_node_error(context, probe("Edges", Null), 2, ["Edges", "null"])
}

///|
test "object element assigned as is" {
  let trace = []
  let result = load(
    conversion_context(trace),
    "<Probe><Probe.FromPoint><local:Point/></Probe.FromPoint></Probe>",
  )
  assert_eq(trace, ["new Probe", "new Point", "Probe.FromPoint = Point"])
  assert_eq(loaded(result).values.length(), 1)
  expect_load_error(
    conversion_context([]),
    "<Probe><Probe.Width><local:Point/></Probe.Width></Probe>",
    ["Width", "{urn:local}Point", "Double"],
    "<local:Point/>",
  )
}

///|
test "prefix resolution in a converter" {
  let seen = []
  let converter = @schema.TypeConverter::from_text((context, text) => {
    guard context is Some(context) &&
      context.resolve_type is Some(resolve) &&
      context.resolve_prefix is Some(prefix) &&
      context.prefixes is Some(prefixes) else {
      raise @schema.ValueError("no services")
    }
    seen.push("z is \{prefix("z").unwrap_or("not bound")}")
    seen.push(
      prefixes()
      .iter()
      .map(entry => "\{entry.prefix}=\{entry.namespace_uri}")
      .collect()
      .join(" "),
    )
    guard resolve(text) is Some(name) else {
      raise @schema.ValueError("unresolved")
    }
    @schema.type_value(name)
  })
  let trace = []
  let context = context_of([
    recorded_type(trace, ui("Probe"), members=[("Tag", @schema.object_type)]).add_member(
      "Target",
      value_type=@schema.type_value_type,
      type_converter=converter,
      setter=recorded_setter("Target"),
    ),
    recorded_type(trace, ui("Gauge")),
    recorded_type(trace, ui("PadExtension")),
    recorded_type(trace, local_type("Meter")),
  ])
  ignore(
    load(
      context, "<Probe Target=\"local:Meter\"><Probe.Tag><Probe xmlns:local=\"urn:ui\" xmlns:z=\"urn:z\" Target=\"local:Pad\"/></Probe.Tag></Probe>",
    ),
  )
  assert_eq(trace, [
    "new Probe", "Probe.Target = type Meter", "new Probe", "Probe.Target = type PadExtension",
    "Probe.Tag = Probe",
  ])
  assert_eq(seen, [
    "z is not bound",
    "=urn:ui x=\{language} xml=\{@schema.xml_namespace} local=urn:local",
    "z is urn:z",
    "=urn:ui x=\{language} z=urn:z xml=\{@schema.xml_namespace} local=urn:ui",
  ])
  ignore(
    load(
      context, "<Probe xmlns:z=\"using:Anywhere\" Target=\"Gauge\" Tag=\"{}{\"/>",
    ),
  )
  expect_load_error(
    context,
    "<Probe Target=\"local:Missing\"/>",
    ["Target", "\"local:Missing\"", "unresolved"],
    "local:Missing",
  )
}

///|
test "type name conversion" {
  let trace = []
  let context = context_of([
    recorded_type(trace, ui("Probe"), members=[
      ("Kind", @schema.type_value_type),
    ]),
    recorded_type(trace, local_type("Gauge")),
  ])
  let result = load(context, "<Probe Kind=\"local:Gauge\"/>")
  assert_eq(
    loaded(result).values.get("Kind").bind(@schema.as_type_name),
    Some(local_type("Gauge")),
  )
}
