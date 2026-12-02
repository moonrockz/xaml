// The object reader: values as text, through value serializers, converters and the markup extensions that they give.

///|
fn point_type() -> @nodes.XamlTypeName {
  ui_type("Point")
}

///|
fn point(x : Double, y : Double) -> @nodes.XamlValue {
  new_element(point_type(), values=[("X", Double(x)), ("Y", Double(y))])
}

///|
fn point_text(value : @nodes.XamlValue, separator : String) -> String raise {
  let { values, .. } = element(value)
  guard (values.get("X"), values.get("Y")) is (Some(Double(x)), Some(Double(y))) else {
    raise @schema.ValueError("no point")
  }
  "\{x}\{separator}\{y}"
}

///|
/// A converter that reads the text of points and, with a separator, writes it.
fn point_converter(separator? : String) -> @schema.TypeConverter {
  let format : ((@schema.ServiceContext, @nodes.XamlValue) -> String raise)? = separator.map(separator => {
      (_, value) => point_text(value, separator)
    },
  )
  @schema.TypeConverter::from_text(
    (_, text) => {
      let separator = if text.contains(",") { "," } else { " " }
      guard text.split(separator).collect() is [x, y] else {
        raise @schema.ValueError("\{text} is no point")
      }
      let x = @string.parse_double(x)
      let y = @string.parse_double(y)
      point(x, y)
    },
    format?,
  )
}

///|
/// A value serializer that writes a point with a space.
let point_serializer : @schema.ValueSerializer = @schema.ValueSerializer::new(convert_to_string=(
  _,
  value,
) => point_text(value, " "))

///|
/// `Point` with two members, and `Probe` with `Origin` of the type `Point` and `Tag`.
fn point_context(
  converter? : @schema.TypeConverter,
  serializer? : @schema.ValueSerializer,
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let definition = saved_type(
    point_type(),
    [("X", @schema.double_type), ("Y", @schema.double_type)],
    type_converter?=converter,
  )
  if serializer is Some(serializer) {
    ignore(definition.value_serializer(serializer))
  }
  saved_context(
    [
      definition,
      saved_type(ui_type("Probe"), [
        ("Origin", point_type()),
        ("Tag", @schema.object_type),
        ("Kind", @schema.type_value_type),
      ]),
      saved_type(ui_type("Polyline"), [])
      |> with_container("Points", ui_type("PointList")),
      saved_list(ui_type("PointList"), item=point_type()),
      saved_dictionary(ui_type("Places"), key=point_type()),
      ..more,
    ],
  )
}

///|
fn probe(name : String, value : @nodes.XamlValue) -> @nodes.XamlValue {
  ui_element("Probe", [(name, value)])
}

///|
test "converted collection item" {
  let points = ui_list("PointList", [point(1.0, 2.0)])
  expect_saved(
    point_context(converter=point_converter(), serializer=point_serializer),
    ui_element("Polyline", [("Points", points)]),
    (
      #|Polyline
      #|  Polyline.Points:
      #|    get object
      #|      directive x:_Items:
      #|        Point
      #|          directive x:_Initialization:
      #|            "1 2"
    ),
  )
}

///|
test "value serializer first" {
  expect_saved(
    point_context(
      converter=point_converter(separator=","),
      serializer=point_serializer,
    ),
    probe("Origin", point(1.0, 2.0)),
    (
      #|Probe
      #|  Probe.Origin:
      #|    "1 2"
    ),
  )
  expect_saved(
    point_context(converter=point_converter(separator=",")),
    probe("Origin", point(1.0, 2.0)),
    (
      #|Probe
      #|  Probe.Origin:
      #|    "1,2"
    ),
  )
}

///|
test "no way back from text" {
  let expected =
    #|Probe
    #|  Probe.Origin:
    #|    Point
    #|      Point.X:
    #|        "1"
    #|      Point.Y:
    #|        "2"
  let value = probe("Origin", point(1.0, 2.0))
  expect_saved(point_context(serializer=point_serializer), value, expected)
  let writes_only = @schema.TypeConverter::new(
    can_convert_from=(_, _) => false,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(_, value, _) => String(point_text(value, ",")),
  )
  expect_saved(point_context(converter=writes_only), value, expected)
  // No way to text.
  expect_saved(point_context(converter=point_converter()), value, expected)
  expect_saved(point_context(), value, expected)
}

///|
test "serializer that does not write every value" {
  let serializer = @schema.ValueSerializer::new(
    can_convert_to_string=(_, value) => {
      (element(value).values.get("X") == Some(Double(1.0))) catch {
        _ => false
      }
    },
    convert_to_string=(_, value) => point_text(value, " "),
  )
  let context = point_context(
    converter=point_converter(separator=","),
    serializer~,
  )
  expect_saved(
    context,
    ui_list("PointList", [point(1.0, 2.0), point(3.0, 2.0)]),
    (
      #|PointList
      #|  directive x:_Items:
      #|    Point
      #|      directive x:_Initialization:
      #|        "1 2"
      #|    Point
      #|      directive x:_Initialization:
      #|        "3,2"
    ),
  )
}

///|
test "type converter of the value in an object member" {
  expect_saved(
    point_context(converter=point_converter(separator=",")),
    probe("Tag", point(1.0, 2.0)),
    (
      #|Probe
      #|  Probe.Tag:
      #|    Point
      #|      directive x:_Initialization:
      #|        "1,2"
    ),
  )
}

///|
test "serializer of a member with the converter of the value" {
  let shape = saved_type(ui_type("Shape"), []).add_member(
    "Origin",
    value_type=@schema.object_type,
    getter=kept_getter("Origin"),
    setter=kept_setter("Origin"),
    value_serializer=@schema.ValueSerializer::new(convert_to_string=(_, value) => {
      point_text(value, ";")
    }),
  )
  let value = ui_element("Shape", [("Origin", point(1.0, 2.0))])
  let saved = (converter : @schema.TypeConverter?) => {
    show(object_nodes(point_context(converter?, more=[shape]), value))
  }
  assert_eq(
    saved(Some(point_converter())),
    (
      #|Shape
      #|  Shape.Origin:
      #|    "1;2"
    ),
  )
  assert_eq(
    saved(None),
    (
      #|Shape
      #|  Shape.Origin:
      #|    Point
      #|      Point.X:
      #|        "1"
      #|      Point.Y:
      #|        "2"
    ),
  )
}

///|
test "converter of a member" {
  let shape = saved_type(ui_type("Shape"), []).add_member(
    "Width",
    value_type=@schema.double_type,
    getter=kept_getter("Width"),
    setter=kept_setter("Width"),
    type_converter=@schema.TypeConverter::from_text(
      (_, text) => Double(@string.parse_double(text.trim_end(chars="px"))),
      format=(_, value) => {
        guard value is Double(width) else {
          raise @schema.ValueError("no width")
        }
        "\{width}px"
      },
    ),
  )
  let context = point_context(more=[shape])
  expect_saved(
    context,
    ui_element("Shape", [("Width", Double(2.5))]),
    (
      #|Shape
      #|  Shape.Width:
      #|    "2.5px"
    ),
  )
  expect_unsaved(context, ui_element("Shape", [("Width", Bool(true))]), [
    "Shape.Width", "no width",
  ])
}

///|
test "converter of a type with object content" {
  let converter = @schema.TypeConverter::from_text(
    (_, text) => ui_element("Button", [("Content", String(text))]),
    format=(_, _) => "text",
  )
  let button = (content_type : @nodes.XamlTypeName) => {
    saved_type(
      ui_type("Button"),
      [("Content", content_type)],
      content="Content",
      type_converter=converter,
    )
  }
  let value = probe("Tag", ui_element("Button", [("Content", String("OK"))]))
  let written =
    #|Probe
    #|  Probe.Tag:
    #|    Button
    #|      Button.Content:
    #|        "OK"
  for type_ in [@schema.object_type, @schema.string_type] {
    expect_saved(point_context(more=[button(type_)]), value, written)
  }
  assert_eq(
    show(object_nodes(point_context(more=[button(point_type())]), value)),
    (
      #|Probe
      #|  Probe.Tag:
      #|    Button
      #|      directive x:_Initialization:
      #|        "text"
    ),
  )
}

///|
test "dictionary keys as text" {
  expect_saved(
    point_context(converter=point_converter(separator=",")),
    ui_dictionary("Places", [(point(1.0, 2.0), Int(1))]),
    (
      #|Places
      #|  directive x:_Items:
      #|    x:Int32
      #|      directive x:Key:
      #|        "1,2"
      #|      directive x:_Initialization:
      #|        "1"
    ),
  )
}

///|
test "null from a converter is the empty text" {
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, type_) => type_ == @schema.string_type,
    convert_from=(_, _) => point(0.0, 0.0),
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(_, _, _) => Null,
  )
  expect_saved(
    point_context(converter~),
    ui_element("Probe", [("Origin", point(0.0, 0.0)), ("Tag", point(0.0, 0.0))]),
    (
      #|Probe
      #|  Probe.Origin:
      #|    ""
      #|  Probe.Tag:
      #|    Point
      #|      directive x:_Initialization:
      #|        ""
    ),
    // An element with the empty text is an element without text.
    loads=false,
  )
}

///|
test "converter failures" {
  let failing = @schema.TypeConverter::from_text(
    (_, _) => raise @schema.ValueError("not used"),
    format=(_, _) => raise @schema.ValueError("too far away"),
  )
  let context = point_context(converter=failing)
  expect_unsaved(context, probe("Origin", point(1.0, 2.0)), [
    "Probe.Origin", "too far away",
  ])
  expect_unsaved(context, probe("Tag", point(1.0, 2.0)), [
    "Point", "too far away",
  ])
  let wrong = @schema.TypeConverter::new(
    can_convert_from=(_, _) => true,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(_, _, _) => Int(5),
  )
  expect_unsaved(
    point_context(converter=wrong),
    probe("Origin", point(1.0, 2.0)),
    ["Probe.Origin", "Int32"],
  )
}

///|
/// `AtExtension` with the members `X` and `Y`, and a converter of points to it.
fn at_extension() -> (@schema.XamlTypeDefinition, @schema.TypeConverter) {
  let definition = saved_type(ui_type("AtExtension"), [
    ("X", @schema.double_type),
    ("Y", @schema.double_type),
  ]).markup_extension((target, _) => {
    let { values, .. } = element_of(target)
    new_element(point_type(), values=values.iter().collect())
  })
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, type_) => type_ == @schema.string_type,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, _) => true,
    convert_to=(_, value, destination) => {
      match destination {
        Text => String(point_text(value, ","))
        MarkupExtension => {
          let { values, .. } = element(value)
          new_element(ui_type("AtExtension"), values=values.iter().collect())
        }
      }
    },
  )
  (definition, converter)
}

///|
test "markup extension of a converter" {
  let (definition, converter) = at_extension()
  let context = point_context(converter~, more=[definition])
  // The extension comes before the text of the converter, but not before that of a value serializer.
  expect_saved(
    context,
    ui_element("Probe", [("Origin", point(1.0, 2.0)), ("Tag", point(3.0, 4.0))]),
    (
      #|Probe
      #|  Probe.Origin:
      #|    AtExtension
      #|      AtExtension.X:
      #|        "1"
      #|      AtExtension.Y:
      #|        "2"
      #|  Probe.Tag:
      #|    AtExtension
      #|      AtExtension.X:
      #|        "3"
      #|      AtExtension.Y:
      #|        "4"
    ),
    loads=false,
  )
  expect_saved(
    context,
    point(1.0, 2.0),
    (
      #|AtExtension
      #|  AtExtension.X:
      #|    "1"
      #|  AtExtension.Y:
      #|    "2"
    ),
    loads=false,
  )
  let context = point_context(converter~, serializer=point_serializer, more=[
    definition,
  ])
  assert_eq(
    show(object_nodes(context, probe("Origin", point(1.0, 2.0)))),
    (
      #|Probe
      #|  Probe.Origin:
      #|    "1 2"
    ),
  )
}

///|
/// `Gauge` and the generic `List` of `urn:gauges`, which has no preferred prefix.
fn gauges_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new("urn:gauges", name)
}

///|
test "type value in a type-value member" {
  let list = @schema.XamlTypeDefinition::new("urn:gauges", "List", type_parameters=[
      "T",
    ])
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(gauges_type("List")))
  let context = point_context(more=[list, saved_type(gauges_type("Gauge"), [])])
  let closed = @nodes.XamlTypeName::new("urn:gauges", "List", type_arguments=[
    @schema.string_type,
  ])
  let value = probe("Kind", @schema.type_value(closed))
  expect_saved(
    context,
    value,
    (
      #|xmlns:p=urn:gauges
      #|Probe
      #|  Probe.Kind:
      #|    "p:List(x:String)"
    ),
  )
  // Nothing but the text needs the namespaces.
  assert_eq(declared(context, value), [
    ("", ui),
    ("p", "urn:gauges"),
    ("x", x_uri),
  ])
}

///|
test "prefix that a converter asks for before the root needs one" {
  let converter = @schema.TypeConverter::from_text((_, _) => point(0.0, 0.0), format=(
    context,
    _,
  ) => {
    guard context.lookup_prefix is Some(prefix_of) else {
      raise @schema.ValueError("no prefixes")
    }
    let prefix = prefix_of("urn:gauges")
    "\{prefix}\{prefix_of("urn:gauges")}"
  })
  let context = point_context(converter~)
  assert_eq(
    show(object_nodes(context, point(0.0, 0.0))),
    (
      #|xmlns:p=urn:gauges
      #|Point
      #|  directive x:_Initialization:
      #|    "pp"
    ),
  )
}

///|
test "services of a save" {
  let converter = @schema.TypeConverter::from_text((_, _) => point(0.0, 0.0), format=(
    context,
    _,
  ) => {
    assert_true(context.name_provider is Some(_))
    assert_true(context.resolve_type is None)
    assert_true(context.resolve_prefix is None)
    assert_true(context.prefixes is None)
    assert_true(context.name_resolver is None)
    assert_true(context.target_object is None)
    assert_true(context.root_object is None)
    "a"
  })
  assert_true(
    show(object_nodes(point_context(converter~), point(0.0, 0.0))).contains(
      "\"a\"",
    ),
  )
}

///|
test "values of the language types" {
  let values : Array[@nodes.XamlValue] = [
    Bool(false),
    Byte(b'\xFF'),
    Int16(-3),
    Int(-2147483648),
    Int64(9223372036854775807),
    Single(0.1),
    Double(1.0e300),
    Double(0.0 / 0.0),
    Char(120),
    String(" a {b} "),
    String(""),
    @schema.time_span_value(@schema.XamlTimeSpan::new(123456789)),
    @schema.uri_value(@schema.XamlUri::parse("http://a/b?c")),
    @schema.decimal_value(@schema.XamlDecimal::new(150N, 2)),
  ]
  for value in values {
    guard @schema.value_type_name(value) is Some(type_) else { fail("no type") }
    let holder = saved_type(ui_type("Holder"), [
      ("Typed", type_),
      ("Tag", @schema.object_type),
    ])
    let context = saved_context([holder])
    let root = ui_element("Holder", [("Typed", value), ("Tag", value)])
    let nodes = object_nodes(context, root)
    let is_text = (node : @nodes.XamlNode) => node is Value(String(_))
    assert_eq(nodes.filter(is_text).length(), 2)
    if value != value {
      // Not equal to itself.
      continue
    }
    expect_loads(context, root, nodes)
  }
}
