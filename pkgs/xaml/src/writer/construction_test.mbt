// How the object writer creates objects: the construction directives, constructors and factory methods, and
// initialization text.

///|
fn parameter(
  name : String,
  type_name : @nodes.XamlTypeName,
) -> @schema.XamlParameter {
  @schema.XamlParameter::new(name, type_name)
}

///|
/// A type that has no zero-parameter constructor, but one for each list of parameters. They record their
/// arguments.
fn constructed_type(
  trace : Array[String],
  name : @nodes.XamlTypeName,
  signatures : Array[Array[@schema.XamlParameter]],
) -> @schema.XamlTypeDefinition {
  let definition = @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
  ).object_key(element_key)
  for parameters in signatures {
    let names = parameters.map(p => p.type_name.name).join(", ")
    ignore(
      definition.add_constructor(parameters, (_, arguments) => {
        trace.push(
          "new \{name.name}(\{names}) \{arguments.iter().map(shown).collect().join(", ")}",
        )
        new_element(name, trace)
      }),
    )
  }
  definition
}

///|
/// A factory method that records its arguments and gives `value`.
fn recorded_method(
  trace : Array[String],
  name : String,
  value : () -> @nodes.XamlValue,
) -> @schema.ConstructorFunction {
  (_, arguments) => {
    trace.push("\{name} \{arguments.iter().map(shown).collect().join(", ")}")
    value()
  }
}

///|
fn construction_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let double = @schema.double_type
  let four = ["left", "top", "right", "bottom"].map(n => parameter(n, double))
  let color = () => new_element(ui("Color"), trace)
  context_of([
    recorded_type(trace, ui("Probe"), members=[("Tag", @schema.object_type)]),
    constructed_type(trace, ui("Thickness"), [
      [],
      [parameter("uniform", double)],
      four,
    ]).add_member("Left", value_type=double, setter=recorded_setter("Left")),
    constructed_type(trace, ui("Size"), [
      [],
      [parameter("width", double), parameter("height", double)],
    ]),
    constructed_type(trace, ui("Gap"), [
      [parameter("size", @schema.int32_type)],
      [parameter("size", double)],
    ]),
    recorded_type(trace, ui("Button")),
    recorded_type(trace, ui("Label")),
    constructed_type(trace, ui("Holder"), [
      [parameter("content", @schema.object_type)],
      [parameter("content", ui("Button"))],
    ]),
    constructed_type(trace, ui("Pair"), [
      [parameter("content", ui("Button"))],
      [parameter("content", ui("Label"))],
    ]),
    @schema.XamlTypeDefinition::new("urn:ui", "Color")
    .add_factory_method(
      "FromRgb",
      ["red", "green", "blue"].map(n => parameter(n, @schema.byte_type)),
      recorded_method(trace, "FromRgb", color),
    )
    .add_factory_method("Null", [], recorded_method(trace, "Null", () => Null))
    .add_factory_method(
      "Brush",
      [],
      recorded_method(trace, "Brush", () => new_element(ui("Brush"), trace)),
    )
    .add_factory_method("Fail", [], (_, _) => {
      raise @schema.ValueError("no colour")
    }),
    @schema.XamlTypeDefinition::new("urn:local", "Palette").add_factory_method(
      "Accent",
      [],
      recorded_method(trace, "Accent", color),
    ),
    recorded_type(trace, ui("Brush")),
    recorded_type(trace, local_type("Point"), type_converter=point_converter, members=[
      ("X", @schema.string_type),
      ("Tag", @schema.object_type),
    ]),
    recorded_type(trace, local_type("Gauge")),
    @schema.XamlTypeDefinition::new("urn:local", "List", type_parameters=["T"])
    .add_constructor([], (type_arguments, _) => {
      trace.push("new List of \{type_arguments[0].name}")
      new_element(local_type("List", type_arguments=[..type_arguments]), trace)
    })
    .add_factory_method("Make", [], (type_arguments, _) => {
      trace.push("Make of \{type_arguments[0].name}")
      new_element(local_type("List", type_arguments=[..type_arguments]), trace)
    }),
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      setter=recorded_setter("Grid.Row"),
    ),
  ])
}

///|
test "initialization text" {
  let trace = []
  let result = load(
    construction_context(trace),
    "<Probe><Probe.Tag><x:Int32>5</x:Int32></Probe.Tag></Probe>",
  )
  assert_eq(loaded(result).values.get("Tag"), Some(Int(5)))
  assert_eq(trace, ["new Probe", "Probe.Tag = Int32 5"])
}

///|
test "object created by a type converter" {
  let result = load(
    construction_context([]),
    "<Probe><Probe.Tag><local:Point>1 2</local:Point></Probe.Tag></Probe>",
  )
  guard loaded(result).values.get("Tag") is Some(value) else { fail("no Tag") }
  assert_eq(loaded(value).values.get("Y"), Some(String("2")))
}

///|
test "initialization text that does not convert" {
  let context = construction_context([])
  expect_load_error(
    context,
    "<local:Point>1 2 3</local:Point>",
    ["{urn:local}Point", "\"1 2 3\"", "not two numbers"],
    "1 2 3",
  )
  expect_node_error(
    context,
    object(ui("Size"), [directive("_Initialization", [text("1 2")])]),
    2,
    ["{urn:ui}Size", "converter"],
  )
  expect_node_error(
    context,
    object(local_type("Point"), [
      directive("_Initialization", [object(ui("Size"), [])]),
    ]),
    2,
    ["_Initialization", "{urn:local}Point"],
  )
}

///|
test "initialization text that converts to null" {
  // `XamlObjectWriter` takes null as no object, so the end of the object creates one.
  let trace = []
  ignore(
    load(
      construction_context(trace),
      "<Probe><Probe.Tag><local:Point>nothing</local:Point></Probe.Tag></Probe>",
    ),
  )
  assert_eq(trace, ["new Probe", "new Point", "Probe.Tag = Point"])
}

///|
let two_numbers : Array[@nodes.XamlNode] = directive("Arguments", [
  [Value(Double(1.0))],
  [Value(Double(2.0))],
])

///|
test "members that do not create the object" {
  let space = member_of(
    Directive(namespace_uri=@schema.xml_namespace, name="space"),
    [text("preserve")],
  )
  let base = member_of(
    Directive(namespace_uri=@schema.xml_namespace, name="base"),
    [text("urn:a")],
  )
  for
    first in [
      directive("Key", [text("a")]),
      directive("Uid", [text("a")]),
      directive("TypeArguments", [text("x:String")]),
      space,
      base,
    ] {
    let trace = []
    ignore(
      load_nodes(
        construction_context(trace),
        object(ui("Size"), [first, two_numbers]),
      ),
    )
    assert_eq(trace, ["new Size(Double, Double) Double 1, Double 2"])
  }
}

///|
test "name creates the object" {
  let trace = []
  expect_node_error(
    construction_context(trace),
    object(ui("Size"), [directive("Name", [text("a")]), two_numbers]),
    4,
    ["Arguments", "{urn:ui}Size"],
  )
  assert_eq(trace, ["new Size() "])
}

///|
test "late construction directives" {
  for
    name in [
      "Arguments", "FactoryMethod", "TypeArguments", "_PositionalParameters",
    ] {
    expect_node_error(
      construction_context([]),
      object(ui("Thickness"), [
        prop(ui("Thickness"), "Left", [text("1")]),
        directive(name, [text("a")]),
      ]),
      4,
      [name, "{urn:ui}Thickness"],
    )
  }
  // The text reader keeps the directive after a property element.
  let context = context_of([
    recorded_type([], local_type("Brush")),
    recorded_type([], ui("Pen"), members=[("Brush", local_type("Brush"))]).add_constructor(
      [@schema.XamlParameter::new("thickness", @schema.double_type)],
      (_, _) => Null,
    ),
  ])
  expect_load_error(
    context,
    "<Pen><Pen.Brush><local:Brush/></Pen.Brush><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>",
    ["Arguments", "{urn:ui}Pen"],
    "<x:Arguments>",
  )
}

///|
test "late initialization text" {
  let trace = []
  let result = load_nodes(
    construction_context(trace),
    object(local_type("Point"), [
      prop(local_type("Point"), "X", [text("0")]),
      directive("_Initialization", [text("1 2")]),
    ]),
  )
  assert_eq(loaded(result).values.get("X"), Some(String("1")))
  assert_eq(trace, ["new Point", "Point.X = \"0\""])
}

///|
test "member after initialization text" {
  let context = construction_context([])
  let with_member = (next : Array[@nodes.XamlNode]) => {
    object(local_type("Point"), [
      directive("_Initialization", [text("1 2")]),
      next,
    ])
  }
  expect_node_error(
    context,
    with_member(prop(local_type("Point"), "Tag", [text("a")])),
    4,
    ["Tag", "{urn:local}Point"],
  )
  let point = load_nodes(
    context,
    with_member(attached(ui("Grid"), "Row", [text("3")])),
  )
  assert_eq(loaded(point).values.get("Grid.Row"), Some(Int(3)))
  ignore(load_nodes(context, with_member(directive("Name", [text("p")]))))
}

///|
/// Loading an element `name` whose `x:Arguments` holds `arguments`.
fn with_arguments(name : String, arguments : String) -> String {
  "<\{name}><x:Arguments>\{arguments}</x:Arguments></\{name}>"
}

///|
test "arguments by arity" {
  let trace = []
  ignore(
    load(
      construction_context(trace),
      with_arguments(
        "Thickness", "<x:Double>1</x:Double><x:Double>2</x:Double><x:Double>3</x:Double><x:Double>4</x:Double>",
      ),
    ),
  )
  assert_eq(trace, [
    "new Thickness(Double, Double, Double, Double) Double 1, Double 2, Double 3, Double 4",
  ])
}

///|
test "no constructor for the count" {
  expect_load_error(
    construction_context([]),
    with_arguments("Thickness", "<x:Double>1</x:Double><x:Double>2</x:Double>"),
    ["{urn:ui}Thickness", "2 argument"],
    "<x:Arguments>",
  )
}

///|
test "arguments select among constructors of one count" {
  let select = (name : String, argument : String) => {
    let trace = []
    ignore(load(construction_context(trace), with_arguments(name, argument)))
    trace.last()
  }
  // The exact type, primitive widening and the more specific parameter.
  assert_eq(
    select("Gap", "<x:Int32>4</x:Int32>"),
    Some("new Gap(Int32) Int32 4"),
  )
  assert_eq(
    select("Gap", "<x:Single>4</x:Single>"),
    Some("new Gap(Double) Double 4"),
  )
  assert_eq(select("Gap", "<x:Byte>4</x:Byte>"), Some("new Gap(Int32) Int32 4"))
  assert_eq(select("Holder", "<Button/>"), Some("new Holder(Button) Button"))
  assert_eq(select("Holder", "<Label/>"), Some("new Holder(Object) Label"))
  assert_eq(select("Pair", "<Label/>"), Some("new Pair(Label) Label"))
}

///|
test "string argument against numeric overloads" {
  expect_load_error(
    construction_context([]),
    with_arguments("Gap", "<x:String>4</x:String>"),
    ["{urn:ui}Gap", "1 argument", "String"],
    "<x:Arguments>",
  )
}

///|
test "ambiguous arguments" {
  expect_node_error(
    construction_context([]),
    object(ui("Pair"), [directive("Arguments", [[Value(Null)]])]),
    1,
    ["{urn:ui}Pair", "more than one"],
  )
}

///|
test "empty arguments" {
  let trace = []
  ignore(
    load_nodes(
      construction_context(trace),
      object(ui("Size"), [directive("Arguments", [])]),
    ),
  )
  assert_eq(trace, ["new Size() "])
}

///|
test "named factory method" {
  let trace = []
  let result = load(
    construction_context(trace),
    "<Color x:FactoryMethod=\"FromRgb\"><x:Arguments><x:Byte>255</x:Byte><x:Byte>0</x:Byte><x:Byte>0</x:Byte></x:Arguments></Color>",
  )
  assert_eq(trace, ["FromRgb Byte 255, Byte 0, Byte 0"])
  assert_eq(loaded(result).type_name, ui("Color"))
}

///|
test "factory method of another type" {
  let trace = []
  let result = load(
    construction_context(trace),
    "<Color x:FactoryMethod=\"local:Palette.Accent\"/>",
  )
  assert_eq(trace, ["Accent "])
  assert_eq(loaded(result).type_name, ui("Color"))
}

///|
test "factory methods that fail" {
  let fails = (name : String, names : Array[String]) => {
    expect_load_error(
      construction_context([]),
      "<Color x:FactoryMethod=\"\{name}\"/>",
      names,
      "x:FactoryMethod=\"\{name}\"",
    )
  }
  fails("FromHsv", ["{urn:ui}Color", "FromHsv"])
  fails("Null", ["{urn:ui}Color", "Null", "null"])
  fails("Brush", ["{urn:ui}Color", "Brush", "{urn:ui}Brush"])
  fails("Fail", ["{urn:ui}Color", "Fail", "no colour"])
  fails("Missing.Make", ["Missing"])
  fails("local:Palette.Missing", ["{urn:local}Palette", "Missing"])
  fails("", ["FactoryMethod"])
  expect_load_error(
    construction_context([]),
    "<Color x:FactoryMethod=\"FromRgb\"><x:Arguments><x:Byte>1</x:Byte></x:Arguments></Color>",
    ["FromRgb", "{urn:ui}Color", "1 argument"],
    "<x:Arguments>",
  )
  expect_node_error(
    construction_context([]),
    object(ui("Color"), [directive("FactoryMethod", [[Value(Int(1))]])]),
    2,
    ["FactoryMethod", "Int(1)"],
  )
}

///|
test "generic object" {
  let trace = []
  let context = construction_context(trace)
  ignore(load(context, "<local:List x:TypeArguments=\"x:String\"/>"))
  ignore(
    load(
      context, "<local:List x:TypeArguments=\"x:Int32\" x:FactoryMethod=\"Make\"/>",
    ),
  )
  assert_eq(trace, ["new List of String", "Make of Int32"])
}

///|
test "ordinary type in braces" {
  let trace = []
  ignore(load(construction_context(trace), "<Probe Tag=\"{local:Gauge}\"/>"))
  assert_eq(trace, ["new Probe", "new Gauge", "Probe.Tag = Gauge"])
}

///|
test "positional parameter on an ordinary type" {
  let trace = []
  expect_load_error(
    construction_context(trace),
    "<Probe Tag=\"{local:Gauge 5}\"/>",
    ["{urn:local}Gauge", "positional parameters need a markup extension"],
    "5",
  )
  assert_eq(trace, ["new Probe"])
}
