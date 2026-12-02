// When the object writer assigns objects to their parents and calls their initialization callbacks.

///|
/// `definition` with callbacks that record their calls.
fn with_callbacks(
  definition : @schema.XamlTypeDefinition,
  trace : Array[String],
) -> @schema.XamlTypeDefinition {
  definition.initialization(
    begin=target => trace.push("begin \{target.type_name().name}"),
    end=target => trace.push("end \{target.type_name().name}"),
  )
}

///|
/// `Panel` with the collections `Children` and `Tags` and the dictionary `Resources`, and `Button`, `Style`,
/// `Point` and `EchoExtension`, all with callbacks. `usable` makes objects usable during initialization.
fn order_context(
  trace : Array[String],
  usable~ : Bool,
) -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let list = local_type("List")
  let table = local_type("Table")
  let make = (
    name : @nodes.XamlTypeName,
    members : Array[(String, @nodes.XamlTypeName)],
  ) => recorded_type(trace, name, members~)
  let echo = recorded_extension(trace, "EchoExtension", [("value", object)])
  context_of([
    with_callbacks(
      recorded_type(trace, ui("Panel"), content="Children", members=[
        ("Child", object),
      ])
      .add_member(
        "Children",
        value_type=list,
        getter=own_collection(trace, list),
      )
      .add_member("Tags", value_type=list, getter=own_collection(trace, list))
      .add_member(
        "Resources",
        value_type=table,
        getter=own_collection(trace, table),
      ),
      trace,
    ),
    with_callbacks(
      make(ui("Button"), [("Content", object)]).usable_during_initialization(
        usable,
      ),
      trace,
    ),
    with_callbacks(
      make(ui("Style"), [("Tag", object)]).usable_during_initialization(usable),
      trace,
    ),
    with_callbacks(
      recorded_type(
        trace,
        local_type("Point"),
        type_converter=point_converter,
        members=[("X", object)],
      ).usable_during_initialization(usable),
      trace,
    ),
    with_callbacks(recorded_list(trace, list), trace),
    recorded_dictionary(trace, table),
    with_callbacks(echo, trace),
  ])
}

///|
/// What loading `text` records.
fn order_of(text : String, usable~ : Bool) -> Array[String] raise {
  let trace = []
  ignore(load(order_context(trace, usable~), text))
  trace
}

///|
test "bottom-up by default" {
  assert_eq(order_of("<Panel><Button Content=\"OK\"/></Panel>", usable=false), [
    "new Panel", "begin Panel", "new Button", "begin Button", "Button.Content = \"OK\"",
    "List adds Button", "end Button", "end Panel",
  ])
  assert_eq(
    order_of(
      "<Panel><Panel.Child><Button Content=\"OK\"/></Panel.Child></Panel>",
      usable=false,
    ),
    [
      "new Panel", "begin Panel", "new Button", "begin Button", "Button.Content = \"OK\"",
      "Panel.Child = Button", "end Button", "end Panel",
    ],
  )
}

///|
test "top-down for usable during initialization" {
  assert_eq(order_of("<Panel><Button Content=\"OK\"/></Panel>", usable=true), [
    "new Panel", "begin Panel", "new Button", "begin Button", "List adds Button",
    "Button.Content = \"OK\"", "end Button", "end Panel",
  ])
  assert_eq(
    order_of("<Panel><Panel.Child><Button/></Panel.Child></Panel>", usable=true),
    [
      "new Panel", "begin Panel", "new Button", "begin Button", "Panel.Child = Button",
      "end Button", "end Panel",
    ],
  )
}

///|
test "dictionary items stay bottom-up" {
  for usable in [false, true] {
    assert_eq(
      order_of(
        "<Panel><Panel.Resources><Style x:Key=\"a\" Tag=\"t\"/></Panel.Resources></Panel>",
        usable~,
      ),
      [
        "new Panel", "begin Panel", "new Style", "begin Style", "Style.Tag = \"t\"",
        "Table adds \"a\" => Style", "end Style", "end Panel",
      ],
    )
  }
}

///|
test "markup extensions are never early" {
  let trace = []
  let echo = recorded_extension(trace, "EchoExtension", [
    ("value", @schema.object_type),
  ])
  let context = context_of([
    recorded_type(trace, ui("Panel"), members=[("Child", @schema.object_type)]),
    recorded_type(trace, ui("Base"), members=[("Tag", @schema.object_type)])
    .usable_during_initialization(true)
    .add_factory_method("Create", [], (_, _) => {
      new_element(local_type("EchoExtension"), trace)
    }),
    // A markup extension cannot be usable during initialization itself.
    with_callbacks(
      echo.base_type(ui("Base")).usable_during_initialization(false),
      trace,
    ),
  ])
  ignore(load(context, "<Panel Child=\"{local:Echo hi, Count=1}\"/>"))
  assert_eq(trace, [
    "new Panel", "new EchoExtension(\"hi\")", "begin EchoExtension", "EchoExtension.Count = Int32 1",
    "end EchoExtension", "EchoExtension gives its value", "Panel.Child = \"hi\"",
  ])
  trace.clear()
  // The element names no markup extension, so the object is assigned without evaluation.
  ignore(
    load(
      context, "<Panel><Panel.Child><Base x:FactoryMethod=\"Create\" Tag=\"a\"/></Panel.Child></Panel>",
    ),
  )
  assert_eq(trace, [
    "new Panel", "begin EchoExtension", "EchoExtension.Tag = \"a\"", "Panel.Child = EchoExtension",
    "end EchoExtension",
  ])
}

///|
test "objects from initialization text" {
  for usable in [false, true] {
    assert_eq(
      order_of(
        "<Panel><Panel.Tags><local:Point>1 2</local:Point></Panel.Tags></Panel>",
        usable~,
      ),
      ["new Panel", "begin Panel", "List adds Point", "end Point", "end Panel"],
    )
  }
}

///|
test "initialization text after a member" {
  // The text gives another object. An object that its parent already has stays there, as in System.Xaml.
  let point = local_type("Point")
  let late = object(ui("Panel"), [
    prop(ui("Panel"), "Child", [
      object(point, [
        prop(point, "X", [text("a")]),
        directive("_Initialization", [text("1 2")]),
      ]),
    ]),
  ])
  let trace = []
  ignore(load_nodes(order_context(trace, usable=false), late))
  assert_eq(trace, [
    "new Panel", "begin Panel", "new Point", "begin Point", "Point.X = \"a\"", "Panel.Child = Point",
    "end Point", "end Panel",
  ])
  trace.clear()
  let panel = loaded(load_nodes(order_context(trace, usable=true), late))
  assert_eq(trace, [
    "new Panel", "begin Panel", "new Point", "begin Point", "Panel.Child = Point",
    "Point.X = \"a\"", "end Point", "end Panel",
  ])
  assert_eq(loaded(panel.values["Child"]).values.get("X"), Some(String("a")))
}

///|
test "initialization text after a member of the root" {
  // The root has no parent that it could be in, so the result is the object that the text gives.
  let point = local_type("Point")
  let late = object(point, [
    prop(point, "X", [text("a")]),
    directive("_Initialization", [text("1 2")]),
  ])
  for usable in [false, true] {
    let root = loaded(load_nodes(order_context([], usable~), late))
    assert_eq(root.values.get("X"), Some(String("1")))
  }
}

///|
test "callbacks of derived objects" {
  // The callbacks of `Control` take the base view of the `Button` that its factory method gives.
  let trace = []
  let context = context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Control")
    .object_key(control_key)
    .initialization(begin=target => control_of(target).trace.push("begin"), end=target => {
      control_of(target).trace.push("end")
    })
    .add_factory_method("Create", [], (_, _) => {
      Object(push_button_key.wrap(ui("Button"), { control: { trace, }, }))
    }),
    @schema.XamlTypeDefinition::new("urn:ui", "Button", base_type=ui("Control"))
    .object_key(push_button_key)
    .base_view(push_button_key, control_key, button => button.control),
  ])
  ignore(load(context, "<Control x:FactoryMethod=\"Create\"/>"))
  assert_eq(trace, ["begin", "end"])
}

///|
test "a callback that fails" {
  let failing = (fails_at_begin : Bool) => {
    let callback = (fails : Bool) => {
      let callback : @schema.InitializationCallback = _ => {
        if fails {
          raise @schema.ValueError("not now")
        }
      }
      callback
    }
    context_of([
      recorded_type([], ui("Button")).initialization(
        begin=callback(fails_at_begin),
        end=callback(!fails_at_begin),
      ),
    ])
  }
  for entry in [(true, "begin"), (false, "end")] {
    expect_load_error(
      failing(entry.0),
      "<Button/>",
      ["{urn:ui}Button", entry.1, "not now"],
      "<Button/>",
    )
  }
}
