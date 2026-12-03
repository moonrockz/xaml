// The object reader: objects, the order of their members and the namespaces of the document.

///|
/// `Button`, `Label` and `Panel` with the members of the scenarios, and what `more` adds. Only a null in `Tag`
/// is written.
fn button_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let definitions = more.copy()
  for name in ["Button", "Label", "Panel"] {
    definitions.push(
      saved_type(ui_type(name), [
        ("Name", @schema.string_type),
        ("Width", @schema.double_type),
        ("Height", @schema.double_type),
        ("Child", @schema.object_type),
        ("Content", @schema.object_type),
      ])
      .add_member(
        "Tag",
        value_type=@schema.object_type,
        setter=kept_setter("Tag"),
        getter=kept_getter("Tag"),
        should_serialize=target => element_of(target).values.contains("Tag"),
      )
      .content_property("Content"),
    )
  }
  saved_context(definitions)
}

///|
test "simple object" {
  let context = button_context()
  let button = ui_element("Button", [("Content", String("OK"))])
  let nodes = object_nodes(context, button)
  let owner = ui_type("Button")
  assert_eq(nodes, [
    NamespaceDeclaration(prefix="", namespace_uri=ui),
    StartObject(owner),
    StartMember(Member(owner~, name="Content")),
    Value(String("OK")),
    EndMember,
    EndObject,
  ])
  expect_loads(context, button, nodes)
}

///|
test "primitive root" {
  let context = button_context()
  let nodes = object_nodes(context, Int(5))
  assert_eq(nodes, [
    NamespaceDeclaration(
      prefix="x",
      namespace_uri=@nodes.xaml_language_namespace,
    ),
    StartObject(@schema.int32_type),
    StartMember(
      Directive(
        namespace_uri=@nodes.xaml_language_namespace,
        name="_Initialization",
      ),
    ),
    Value(String("5")),
    EndMember,
    EndObject,
  ])
  expect_loads(context, Int(5), nodes)
}

///|
test "reading after the end" {
  let reader = @reader.XamlObjectReader::new(Int(5), button_context())
  while reader.read() {
    assert_true(reader.node() is Some(_))
    assert_true(reader.source_span() is None)
  }
  assert_false(reader.read())
  assert_true(reader.node() is None)
  assert_true(reader.diagnostics().is_empty())
}

///|
test "members without a getter or a setter" {
  let panel = saved_type(ui_type("Panel"), [("Width", @schema.double_type)])
    .add_member("Count", value_type=@schema.int32_type, getter=_ => Int(1))
    .add_member(
      "Secret",
      value_type=@schema.string_type,
      setter=kept_setter("Secret"),
    )
    .add_event_member("Click", adder=(_, _, _, _, _) => ())
    .add_member(
      "Cache",
      value_type=@schema.int32_type,
      getter=_ => Int(1),
      setter=(_, _) => (),
      visibility=Hidden,
    )
  expect_saved(
    saved_context([panel]),
    ui_element("Panel", [("Width", Double(2.0))]),
    (
      #|Panel
      #|  Panel.Width:
      #|    "2"
    ),
  )
}

///|
test "order of a mixed object" {
  let button = ui_element("Button", [
    ("Width", Double(3.0)),
    ("Height", Double(5.0)),
    ("Tag", Null),
    ("Child", ui_element("Label", [])),
    ("Content", String("OK")),
    ("Name", String("a")),
  ])
  expect_saved(
    button_context(),
    button,
    (
      #|Button
      #|  Button.Tag:
      #|    x:NullExtension
      #|  Button.Height:
      #|    "5"
      #|  Button.Name:
      #|    "a"
      #|  Button.Width:
      #|    "3"
      #|  Button.Child:
      #|    Label
      #|  Button.Content:
      #|    "OK"
    ),
  )
}

///|
test "members of equal length and case order" {
  // By code unit, `AB` comes before `B` and `B` before `a`.
  let order = saved_type(ui_type("Order"), [
    ("a", @schema.int32_type),
    ("B", @schema.int32_type),
    ("AB", @schema.int32_type),
  ])
  expect_saved(
    saved_context([order]),
    ui_element("Order", [("a", Int(1)), ("B", Int(2)), ("AB", Int(3))]),
    (
      #|Order
      #|  Order.AB:
      #|    "3"
      #|  Order.B:
      #|    "2"
      #|  Order.a:
      #|    "1"
    ),
  )
}

///|
test "text in a content member that does not accept strings" {
  let gauge = saved_type(
    ui_type("Gauge"),
    [("Value", @schema.double_type), ("Width", @schema.double_type)],
    content="Value",
  )
  expect_saved(
    saved_context([gauge]),
    ui_element("Gauge", [("Value", Double(2.0)), ("Width", Double(3.0))]),
    (
      #|Gauge
      #|  Gauge.Value:
      #|    "2"
      #|  Gauge.Width:
      #|    "3"
    ),
  )
}

///|
/// The written members of an `Order` with the Int32 members `A` to `D`, the object member `E` and the
/// dependencies `depends_on`, without the members of `absent`.
fn order_of(
  depends_on : (String) -> Array[String],
  absent~ : Array[String] = [],
) -> String raise {
  let definition = saved_type(ui_type("Order"), [])
  let values : Array[(String, @nodes.XamlValue)] = []
  for name in ["A", "B", "C", "D", "E"] {
    ignore(
      definition.add_member(
        name,
        value_type=if name == "E" {
          ui_type("Label")
        } else {
          @schema.int32_type
        },
        setter=kept_setter(name),
        getter=kept_getter(name),
        default_value=Null,
        depends_on=depends_on(name),
      ),
    )
    if !absent.contains(name) {
      values.push(
        (name, if name == "E" { ui_element("Label", []) } else { Int(1) }),
      )
    }
  }
  let context = saved_context([definition, saved_type(ui_type("Label"), [])])
  let order = ui_element("Order", values)
  let nodes = object_nodes(context, order)
  expect_loads(context, order, nodes)
  let names = nodes.filter_map(node => {
    if node is StartMember(name) {
      Some(name.name())
    } else {
      None
    }
  })
  names.join(" ")
}

///|
test "dependent members" {
  let depends = (pairs : Array[(String, String)]) => {
    (name : String) => pairs.filter(pair => pair.0 == name).map(pair => pair.1)
  }
  assert_eq(order_of(_ => []), "A B C D E")
  assert_eq(order_of(depends([("A", "B")])), "B C D A E")
  assert_eq(order_of(depends([("A", "E")])), "B C D E A")
  assert_eq(order_of(depends([("A", "B")]), absent=["B"]), "C D E A")
  // A chain and a cycle, in which the walk starts at `A` and comes to its prerequisites first.
  assert_eq(order_of(depends([("A", "B"), ("B", "C")])), "C D B A E")
  assert_eq(order_of(depends([("A", "B"), ("B", "A")])), "C D E B A")
  assert_eq(order_of(depends([("A", "A")])), "B C D E A")
  // An object that depends on an attribute comes last.
  assert_eq(order_of(depends([("E", "A"), ("B", "C")])), "A C D B E")
}

///|
test "dependent member written later" {
  let slider = (value_depends : Array[String], maximum_depends : Array[String]) => {
    @schema.XamlTypeDefinition::new(ui, "Slider")
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(ui_type("Slider")))
    .add_member(
      "Value",
      value_type=@schema.double_type,
      setter=kept_setter("Value"),
      getter=kept_getter("Value"),
      depends_on=value_depends,
    )
    .add_member(
      "Maximum",
      value_type=@schema.double_type,
      setter=kept_setter("Maximum"),
      getter=kept_getter("Maximum"),
      depends_on=maximum_depends,
    )
  }
  let value = ui_element("Slider", [
    ("Value", Double(5.0)),
    ("Maximum", Double(10.0)),
  ])
  expect_saved(
    saved_context([slider(["Maximum"], [])]),
    value,
    (
      #|Slider
      #|  Slider.Maximum:
      #|    "10"
      #|  Slider.Value:
      #|    "5"
    ),
  )
  expect_saved(
    saved_context([slider(["Maximum"], ["Value"])]),
    value,
    (
      #|Slider
      #|  Slider.Value:
      #|    "5"
      #|  Slider.Maximum:
      #|    "10"
    ),
  )
}

///|
/// The namespace declarations at the start of the nodes of `value`. It fails when one comes later.
fn declared(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
) -> Array[(String, String)] raise {
  let found = []
  let mut is_open = true
  let nodes = object_nodes(context, value)
  for node in nodes {
    if node is NamespaceDeclaration(prefix~, namespace_uri~) {
      assert_true(is_open)
      found.push((prefix, namespace_uri))
    } else {
      is_open = false
    }
  }
  expect_loads(context, value, nodes)
  found
}

///|
let x_uri : String = @nodes.xaml_language_namespace

///|
test "prefixes for used namespaces" {
  let gauge = @nodes.XamlTypeName::new("urn:gauges", "Gauge")
  let context = button_context(more=[saved_type(gauge, [])])
  let panel = ui_element("Panel", [("Child", new_element(gauge)), ("Tag", Null)])
  assert_eq(declared(context, panel), [
    ("", ui),
    ("p", "urn:gauges"),
    ("x", x_uri),
  ])
}

///|
test "prefix for a CLR-style namespace" {
  let dial = @nodes.XamlTypeName::new(
    "clr-namespace:Company.Controls;assembly=lib", "Dial",
  )
  let knob = @nodes.XamlTypeName::new(
    "clr-namespace:Company.Common;assembly=lib", "Knob",
  )
  let clr_type = (clr_namespace : String, name : String) => {
    let type_name = @nodes.XamlTypeName::new(
      @schema.clr_namespace_uri(clr_namespace, "lib"),
      name,
    )
    @schema.XamlTypeDefinition::new_clr("lib", clr_namespace, name)
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(type_name))
  }
  let context = button_context(more=[
    clr_type("Company.Controls", "Dial"),
    clr_type("Company.Common", "Knob"),
    clr_type("Xaml", "Part"),
    clr_type("X.M.L", "Part"),
    clr_type("X.M.L.N.S", "Part"),
    clr_type("2D.Shapes", "Part"),
  ])
  let panel = ui_element("Panel", [
    ("Child", new_element(dial)),
    ("Content", new_element(knob)),
  ])
  assert_eq(declared(context, panel), [
    ("", ui),
    ("cc", dial.namespace_uri),
    ("cc1", knob.namespace_uri),
  ])
  // `x` and `xml` stay free.
  let panel = ui_element("Panel", [
    (
      "Child",
      new_element(
        @nodes.XamlTypeName::new("clr-namespace:Xaml;assembly=lib", "Part"),
      ),
    ),
    (
      "Content",
      new_element(
        @nodes.XamlTypeName::new("clr-namespace:X.M.L;assembly=lib", "Part"),
      ),
    ),
  ])
  assert_eq(declared(context, panel).map(entry => entry.0), ["", "p", "p1"])
  // These initials are no prefix. `XamlObjectReader` gives them, and its document cannot be written.
  for clr_namespace in ["X.M.L.N.S", "2D.Shapes"] {
    let part = @nodes.XamlTypeName::new(
      @schema.clr_namespace_uri(clr_namespace, "lib"),
      "Part",
    )
    let panel = ui_element("Panel", [("Child", new_element(part))])
    assert_eq(declared(context, panel), [("", ui), ("p", part.namespace_uri)])
  }
}

///|
test "root in the XAML language namespace" {
  let array = @nodes.XamlValue::list([ui_element("Button", [])])
  assert_eq(declared(button_context(), array), [("", ui), ("x", x_uri)])
}

///|
test "mixed-case prefixes" {
  let gauge = @nodes.XamlTypeName::new("urn:gauges", "Gauge")
  let dial = @nodes.XamlTypeName::new("urn:dials", "Dial")
  let context = @schema.SchemaContextBuilder::new()
    .add_preferred_prefix("urn:gauges", "a")
    .add_preferred_prefix("urn:dials", "B")
    .add_type(saved_type(gauge, []))
    .add_type(saved_type(dial, []))
    .add_type(
      saved_type(ui_type("Panel"), [
        ("Child", @schema.object_type),
        ("Tag", @schema.object_type),
      ]),
    )
    .build()
  let panel = ui_element("Panel", [
    ("Child", new_element(gauge)),
    ("Tag", new_element(dial)),
  ])
  assert_eq(declared(context, panel), [
    ("", ui),
    ("B", "urn:dials"),
    ("a", "urn:gauges"),
  ])
}

///|
test "generic types" {
  let box = @nodes.XamlTypeName::new(ui, "Box", type_arguments=[
    @schema.string_type,
  ])
  let context = saved_context([
    @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"])
    .object_key(element_key)
    .add_constructor([], (arguments, _) => {
      new_element(
        @nodes.XamlTypeName::new(ui, "Box", type_arguments=arguments[:]),
      )
    })
    .add_member(
      "Value",
      value_type=@schema.type_parameter("T"),
      getter=kept_getter("Value"),
      setter=kept_setter("Value"),
    ),
  ])
  let value = new_element(box, values=[("Value", String("a"))])
  expect_saved(
    context,
    value,
    (
      #|Box(x:String)
      #|  Box(x:String).Value:
      #|    "a"
    ),
  )
  assert_eq(declared(context, value), [("", ui), ("x", x_uri)])
}

///|
test "unregistered type" {
  expect_unsaved(
    button_context(),
    ui_element("Panel", [("Child", new_element(local_type("Missing")))]),
    ["Missing"],
  )
}

///|
test "failing getter" {
  let panel = saved_type(ui_type("Panel"), []).add_member(
    "Width",
    value_type=@schema.double_type,
    setter=kept_setter("Width"),
    getter=_ => raise @schema.ValueError("no width"),
  )
  expect_unsaved(saved_context([panel]), ui_element("Panel", []), [
    "Panel", "Width", "no width",
  ])
}
