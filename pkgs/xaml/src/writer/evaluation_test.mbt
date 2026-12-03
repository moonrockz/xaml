// The evaluation of markup extensions in the object writer.

///|
/// A markup extension that records its constructors and members, and that gives its argument, or its `Text`
/// when it has none.
fn recorded_extension(
  trace : Array[String],
  name : String,
  parameters : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  let name = local_type(name)
  recorded_type(trace, name, content="Text", members=[
    ("Text", @schema.object_type),
    ("Count", @schema.int32_type),
  ])
  .add_constructor(
    parameters.map(entry => @schema.XamlParameter::new(entry.0, entry.1)),
    (_, arguments) => {
      let shown = arguments.iter().map(shown).collect().join(", ")
      trace.push("new \{name.name}(\{shown})")
      let made = new_element(name, trace)
      loaded(made).values["Text"] = arguments[0]
      made
    },
  )
  .markup_extension((target, _) => {
    let element = element_of(target)
    trace.push("\{name.name} gives its value")
    element.values.get("Text").unwrap_or(Null)
  })
}

///|
fn extension_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let double = @schema.double_type
  let static_owner = (name : String, base : @nodes.XamlTypeName) => {
    @schema.XamlTypeDefinition::new("urn:local", name, base_type=base)
  }
  context_of([
    recorded_type(trace, ui("Probe"), members=[
      ("Tag", object),
      ("Width", double),
      ("Extension", local_type("EchoExtension")),
    ]),
    recorded_type(trace, ui("Button"), members=[("Content", object)]),
    recorded_list(trace, local_type("List")),
    recorded_list(
      trace,
      local_type("EchoList"),
      item=local_type("EchoExtension"),
    ),
    recorded_dictionary(trace, local_type("Table")),
    recorded_type(trace, local_type("Gauge")),
    recorded_type(trace, ui("Style"), members=[("TargetType", object)]).aliased_member(
      Key,
      "TargetType",
    ),
    recorded_extension(trace, "EchoExtension", [("value", object)]),
    recorded_extension(trace, "PadExtension", [
      ("horizontal", double),
      ("vertical", double),
    ]),
    recorded_type(trace, local_type("FailExtension")).markup_extension((_, _) => {
      raise @schema.ValueError("no value")
    }),
    static_owner("Colors", object).add_static_member("Red", value=String("red")),
    static_owner("BaseOwner", object)
    .add_static_member("Value", kind=Field, value=String("field"))
    .add_static_member("Other", kind=Property, value=String("other")),
    static_owner("DerivedOwner", local_type("BaseOwner")).add_static_member(
      "Value",
      kind=Property,
      value=String("property"),
    ),
    @schema.XamlTypeDefinition::new("urn:local", "Edges").enumeration(Int32, [
      ("Left", 1L),
      ("Right", 2L),
    ]),
  ])
}

///|
/// The value of `Tag` that loading `text`, a `Probe`, gives.
fn tag_of(text : String) -> @nodes.XamlValue raise {
  let result = load(extension_context([]), text)
  guard loaded(result).values.get("Tag") is Some(value) else {
    fail("no Tag in \{text}")
  }
  value
}

///|
/// Check that loading `text`, with the standard declarations, sets nothing and fails for a reason with every
/// text of `names`, with an error that covers the text `covers`.
fn expect_extension_error(
  text : String,
  names : Array[String],
  covers : String,
) -> Unit raise {
  let trace = []
  expect_load_error(extension_context(trace), text, names, covers)
  assert_false(trace.iter().any(entry => entry.has_prefix("Probe.")))
}

///|
test "null extension" {
  let trace = []
  let context = extension_context(trace)
  ignore(load(context, "<Probe Tag=\"{x:Null}\"/>"))
  assert_eq(trace, ["new Probe", "Probe.Tag = null"])
  assert_true(load(context, "<x:Null/>") is Null)
  assert_true(load(context, "<x:NullExtension/>") is Null)
  expect_extension_error(
    "<Probe Width=\"{x:Null}\"/>",
    ["Width", "null", "Double"],
    "{x:Null",
  )
}

///|
test "type values without a default namespace" {
  let trace = []
  let seen = []
  let resolving = @schema.TypeConverter::from_text((context, _) => {
    guard context is Some({ resolve_prefix: Some(prefix), .. }) else {
      raise @schema.ValueError("no services")
    }
    seen.push(prefix(""))
    Null
  })
  let context = context_of([
    recorded_type(trace, ui("Gauge")),
    @schema.XamlTypeDefinition::new("urn:ui", "List", type_parameters=["T"]).collection((
        _,
        _,
      ) => (),
    ),
    recorded_type(trace, ui("Probe"), members=[
      ("Tag", @schema.object_type),
      ("Kind", @schema.type_value_type),
    ]).add_member(
      "Seen",
      value_type=@schema.object_type,
      type_converter=resolving,
      setter=recorded_setter("Seen"),
    ),
  ])
  let error = (attributes : String, names : Array[String], place : String) => {
    let text = "<u:Probe xmlns:u=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" \{attributes}/>"
    let writer = @writer.XamlObjectWriter::new(context)
    let (message, span) = try
      @nodes.transfer(@reader.XamlTextReader::new(text, context), writer)
    catch {
      InvalidNode(message~, span=Some(span), ..) => (message, span)
      error => raise error
    } noraise {
      _ => fail(text)
    }
    for name in names {
      assert_true(message.contains(name))
    }
    assert_eq(text[span.start.offset:span.end.offset].to_owned(), place)
  }
  // `IXamlNamespaceResolver` of System.Xaml gives null for the first one and `""` for the second one, and
  // `IXamlTypeResolver` finds no type with either.
  for declaration in ["", "xmlns=\"\" "] {
    error("\{declaration}Kind=\"Gauge\"", ["Gauge"], "Gauge")
    error("\{declaration}Kind=\"{x:Type Gauge}\"", ["Gauge"], "Gauge")
    error(
      "\{declaration}Tag=\"{Binding a}\"",
      ["unknown type", "Binding"],
      "{Binding",
    )
    error(
      "\{declaration}Tag=\"{u:List(Gauge)}\"",
      ["List", "Gauge"],
      "{u:List(Gauge)",
    )
    error("\{declaration}Seen=\"a\" Tag=\"{Gauge}\"", ["Gauge"], "{Gauge")
  }
  assert_eq(seen, [None, Some("")])
}

///|
test "type extension" {
  let gauge = @schema.type_value(local_type("Gauge"))
  for
    tag in [
      "Tag=\"{x:Type local:Gauge}\"/>", "Tag=\"{x:TypeExtension local:Gauge}\"/>",
      "Tag=\"{x:Type Type=local:Gauge}\"/>", "Tag=\"{x:Type TypeName=local:Gauge}\"/>",
      "Tag=\"{x:Type TypeName=x:String, Type=local:Gauge}\"/>", "Tag=\"{x:Type Type=x:String, TypeName=local:Gauge}\"/>",
      "><Probe.Tag><x:Type TypeName=\"local:Gauge\"/></Probe.Tag></Probe>",
    ] {
    assert_eq(tag_of("<Probe \{tag}"), gauge)
  }
  expect_extension_error(
    "<Probe Tag=\"{x:Type local:Missing}\"/>",
    ["local:Missing"],
    "local:Missing",
  )
  expect_extension_error(
    "<Probe Tag=\"{x:Type TypeName=local:Missing}\"/>",
    ["x:Type", "local:Missing"],
    "{x:Type",
  )
  expect_extension_error(
    "<Probe><Probe.Tag><x:Type/></Probe.Tag></Probe>",
    ["x:Type", "Type or TypeName"],
    "<x:Type/>",
  )
}

///|
test "static extension" {
  for
    entry in [
      ("{x:Static local:Colors.Red}", "\"red\""),
      ("{x:Static Member=local:Colors.Red}", "\"red\""),
      ("{x:Static Red, MemberType=local:Colors}", "\"red\""),
      ("{x:Static local:DerivedOwner.Other}", "\"other\""),
      ("{x:Static local:DerivedOwner.Value}", "\"field\""),
    ] {
    assert_eq(shown(tag_of("<Probe Tag=\"\{entry.0}\"/>")), entry.1)
  }
  assert_eq(
    shown(
      tag_of(
        "<Probe><Probe.Tag><x:Static MemberType=\"local:Colors\" Member=\"Red\"/></Probe.Tag></Probe>",
      ),
    ),
    "\"red\"",
  )
  assert_eq(
    tag_of("<Probe Tag=\"{x:Static local:Edges.Left}\"/>"),
    @schema.enum_value({ type_name: local_type("Edges"), bits: 1, }),
  )
  for
    entry in [
      ("local:Colors.Teal", "local:Colors.Teal"),
      ("local:Missing.Red", "local:Missing"),
      ("local:Edges.Middle", "local:Edges.Middle"),
      ("Red", "Red"),
    ] {
    let (name, named) = entry
    expect_extension_error(
      "<Probe Tag=\"{x:Static \{name}}\"/>",
      ["x:Static", named],
      "{x:Static",
    )
  }
}

///|
/// The item type and the items of the array that `value` is.
fn array_text(value : @nodes.XamlValue) -> String raise {
  guard @schema.as_array(value) is Some(array) else { fail("no array") }
  "\{array.item_type.name}[\{array.items.iter().map(shown).collect().join(", ")}]"
}

///|
test "array extension" {
  let tag = (array : String) => "<Probe><Probe.Tag>\{array}</Probe.Tag></Probe>"
  let strings = "<x:String>a</x:String><x:String>b</x:String>"
  let cases = [
    ("<x:Array Type=\"x:String\">\{strings}</x:Array>", "String[\"a\", \"b\"]"),
    (
      "<x:ArrayExtension Type=\"{x:Type x:String}\">\{strings}</x:ArrayExtension>",
      "String[\"a\", \"b\"]",
    ),
    ("<x:Array Type=\"x:String\"/>", "String[]"),
    (
      "<x:Array Type=\"x:Object\"><local:Gauge/><x:Null/><x:Int32>1</x:Int32></x:Array>",
      "Object[Gauge, null, Int32 1]",
    ),
  ]
  for entry in cases {
    assert_eq(array_text(tag_of(tag(entry.0))), entry.1)
  }
  expect_extension_error(
    tag("<x:Array Type=\"x:String\"><x:Int32>1</x:Int32></x:Array>"),
    ["Int32", "String"],
    "<x:Array Type=\"x:String\">",
  )
  expect_extension_error(
    tag("<x:Array Type=\"x:Int32\"><x:Null/></x:Array>"),
    ["Int32", "null"],
    "<x:Array Type=\"x:Int32\">",
  )
  expect_extension_error(
    tag("<x:Array>\{strings}</x:Array>"),
    ["x:Array", "Type"],
    "<x:Array>",
  )
}

///|
test "custom extensions" {
  let trace = []
  let context = extension_context(trace)
  ignore(load(context, "<Probe Tag=\"{local:Echo hi, Count=2}\"/>"))
  assert_eq(trace, [
    "new Probe", "new EchoExtension(\"hi\")", "EchoExtension.Count = Int32 2", "EchoExtension gives its value",
    "Probe.Tag = \"hi\"",
  ])
  trace.clear()
  // The result of an extension is not converted.
  expect_load_error(
    context,
    "<Probe Width=\"{local:Echo 5}\"/>",
    ["Width", "\"5\"", "Double"],
    "{local:Echo",
  )
  trace.clear()
  let result = load(
    context, "<Probe><Probe.Tag><local:Echo><Button Content=\"{local:Echo Text=b}\"/></local:Echo></Probe.Tag></Probe>",
  )
  assert_eq(trace, [
    "new Probe", "new EchoExtension", "new Button", "new EchoExtension", "EchoExtension.Text = \"b\"",
    "EchoExtension gives its value", "Button.Content = \"b\"", "EchoExtension.Text = Button",
    "EchoExtension gives its value", "Probe.Tag = Button",
  ])
  assert_eq(loaded(loaded(result).values["Tag"]).type_name, ui("Button"))
}

///|
test "two positional arguments" {
  let trace = []
  ignore(load(extension_context(trace), "<Probe Tag=\"{local:Pad 4, 8}\"/>"))
  assert_eq(trace, [
    "new Probe", "new PadExtension(Double 4, Double 8)", "PadExtension gives its value",
    "Probe.Tag = Double 4",
  ])
}

///|
test "positional argument errors" {
  let pad = "{urn:local}PadExtension"
  expect_extension_error(
    "<Probe Tag=\"{local:Pad {x:Type local:Gauge}, 8}\"/>",
    [pad, "horizontal", "TypeValue"],
    "{x:Type",
  )
  expect_extension_error(
    "<Probe Tag=\"{local:Pad 1, 2, 3}\"/>",
    [pad, "3"],
    "1",
  )
  expect_extension_error(
    "<Probe Tag=\"{local:Pad 4, wide}\"/>",
    [pad, "\"wide\""],
    "wide",
  )
}

///|
test "no constructor of arity 1" {
  let trace = []
  let context = context_of([
    recorded_type(trace, ui("Probe"), members=[("Tag", @schema.object_type)]),
    recorded_type(trace, local_type("EchoExtension"), content="Text", members=[
      ("Text", @schema.string_type),
    ]).markup_extension((_, _) => Null),
  ])
  expect_load_error(
    context,
    "<Probe Tag=\"{local:Echo hello}\"/>",
    ["{urn:local}EchoExtension", "1"],
    "hello",
  )
  assert_eq(trace, ["new Probe"])
}

///|
test "provider error" {
  expect_extension_error(
    "<Probe Tag=\"{local:Fail}\"/>",
    ["{urn:local}FailExtension", "no value"],
    "{local:Fail",
  )
  expect_extension_error(
    "<Probe><Probe.Tag><local:Fail/></Probe.Tag></Probe>",
    ["{urn:local}FailExtension", "no value"],
    "<local:Fail/>",
  )
}

///|
test "extensions in construction arguments" {
  let pair = (parameters : Array[@nodes.XamlTypeName]) => {
    let definition = @schema.XamlTypeDefinition::new("urn:ui", "Pair")
    for name in parameters {
      ignore(
        definition.add_constructor(
          [@schema.XamlParameter::new("value", name)],
          (_, arguments) => new_element(ui(shown(arguments[0])), []),
        ),
      )
    }
    context_of([
      definition,
      recorded_type([], ui("Button")),
      recorded_type([], ui("Label")),
    ])
  }
  let text = "<Pair><x:Arguments><x:Null/></x:Arguments></Pair>"
  expect_load_error(
    pair([ui("Button"), ui("Label")]),
    text,
    ["{urn:ui}Pair", "Button", "Label"],
    "<x:Arguments>",
  )
  expect_load_error(
    pair([ui("Button"), ui("Label")]),
    "<Pair x:Arguments=\"{x:Null}\"/>",
    ["{urn:ui}Pair", "Button", "Label"],
    "x:Arguments=\"{x:Null}\"",
  )
}

///|
test "extensions in collections and dictionaries" {
  let trace = []
  let context = extension_context(trace)
  ignore(
    load(
      context, "<local:List><local:Echo Text=\"a\"/><x:Null/><x:Static Member=\"local:Colors.Red\"/></local:List>",
    ),
  )
  assert_eq(trace, [
    "new List", "new EchoExtension", "EchoExtension.Text = \"a\"", "EchoExtension gives its value",
    "List adds \"a\"", "List adds null", "List adds \"red\"",
  ])
  trace.clear()
  ignore(
    load(
      context, "<local:Table><Style TargetType=\"{x:Type local:Gauge}\"/><Style x:Key=\"{x:Type Style}\"/><Style TargetType=\"a\"><x:Key><x:Null/></x:Key></Style><local:Echo x:Key=\"b\" Text=\"c\"/></local:Table>",
    ),
  )
  assert_eq(trace, [
    "new Table", "new Style", "Style.TargetType = type Gauge", "Table adds type Gauge => Style",
    "new Style", "Table adds type Style => Style", "new Style", "Style.TargetType = \"a\"",
    "Table adds null => Style", "new EchoExtension", "EchoExtension.Text = \"c\"",
    "EchoExtension gives its value", "Table adds \"b\" => \"c\"",
  ])
}

///|
/// An `EchoExtension` with the text `text`, which no stream creates.
fn echo_value(
  trace : Array[String],
  text : @nodes.XamlValue,
) -> @nodes.XamlValue raise {
  let made = new_element(local_type("EchoExtension"), trace)
  loaded(made).values["Text"] = text
  made
}

///|
test "raw markup extension values" {
  let trace = []
  let context = extension_context(trace)
  let value = echo_value(trace, String("a"))
  let probe = (name : String) => {
    object(ui("Probe"), [prop(ui("Probe"), name, [[Value(value)]])])
  }
  let list = (name : String, value : @nodes.XamlValue) => {
    object(local_type(name), [directive("_Items", [[Value(value)]])])
  }
  // The value is evaluated, except where its type is expected.
  ignore(load_nodes(context, probe("Tag")))
  ignore(load_nodes(context, probe("Extension")))
  ignore(load_nodes(context, list("List", value)))
  ignore(load_nodes(context, list("EchoList", value)))
  assert_eq(trace, [
    "new Probe", "EchoExtension gives its value", "Probe.Tag = \"a\"", "new Probe",
    "Probe.Extension = EchoExtension", "new List", "EchoExtension gives its value",
    "List adds \"a\"", "new EchoList", "EchoList adds EchoExtension",
  ])
  trace.clear()
  // An extension that gives an extension is evaluated once for a property, and again when a collection takes
  // the value.
  let nested = echo_value(trace, value)
  let tag = prop(ui("Probe"), "Tag", [[Value(nested)]])
  ignore(load_nodes(context, object(ui("Probe"), [tag])))
  let echo_type = local_type("EchoExtension")
  let outer = object(echo_type, [prop(echo_type, "Text", [[Value(nested)]])])
  ignore(
    load_nodes(
      context,
      object(local_type("List"), [directive("_Items", [outer])]),
    ),
  )
  assert_eq(trace, [
    "new Probe", "EchoExtension gives its value", "Probe.Tag = EchoExtension", "new List",
    "new EchoExtension", "EchoExtension gives its value", "EchoExtension.Text = EchoExtension",
    "EchoExtension gives its value", "EchoExtension gives its value", "List adds \"a\"",
  ])
  trace.clear()
  let positional = object(echo_type, [
    directive("_PositionalParameters", [[Value(value)]]),
  ])
  ignore(
    load_nodes(
      context,
      object(ui("Probe"), [prop(ui("Probe"), "Tag", [positional])]),
    ),
  )
  assert_eq(trace, [
    "new Probe", "EchoExtension gives its value", "new EchoExtension(\"a\")", "EchoExtension gives its value",
    "Probe.Tag = \"a\"",
  ])
}

///|
test "names in braces at load" {
  expect_extension_error(
    "<Probe Tag=\"{local:Echo Count=1, local:EchoExtension.Count=2}\"/>",
    ["Count"],
    "local:EchoExtension.Count",
  )
  expect_extension_error(
    "<Probe Tag=\"{local:Echo Colour=1}\"/>",
    ["unknown member", "Colour"],
    "Colour",
  )
  expect_extension_error(
    "<Probe Tag=\"{local:Missing}\"/>",
    ["unknown type", "Missing"],
    "{local:Missing",
  )
}
