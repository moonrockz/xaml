// The directive `x:Class`, compared with a .NET 10 program.

///|
/// `Page` and `MainPage`, which derives from it, with full names in `MyApp`, `Plain` without one, the generic type `Box`,
/// and `local:ClassExtension`, whose value is the full name of `Page`.
fn class_context(trace : Array[String]) -> @schema.SchemaContext raise {
  context_of([
    recorded_type(trace, ui("Page"), members=[("Content", @schema.object_type)])
    .clr_namespace("MyApp", "MyApp")
    .add_factory_method("Create", [], (_, _) => {
      new_element(ui("MainPage"), trace)
    }),
    recorded_type(trace, ui("MainPage"), base=ui("Page")).clr_namespace(
      "MyApp", "MyApp",
    ),
    recorded_type(trace, ui("Plain")),
    @schema.XamlTypeDefinition::new("urn:ui", "Box", type_parameters=["T"])
    .object_key(element_key)
    .clr_namespace("MyApp", "MyApp")
    .add_constructor([], (type_arguments, _) => {
      new_element(
        @nodes.XamlTypeName::new("urn:ui", "Box", type_arguments~),
        trace,
      )
    }),
    where_extension(trace, "ClassExtension", () => String("MyApp.Page")),
  ])
}

///|
test "class of the root" {
  let trace = []
  let context = class_context(trace)
  let main_page = new_element(ui("MainPage"), trace)
  let page = loaded(load(context, "<Page x:Class=\"MyApp.Page\"/>"))
  assert_true(page.type_name == ui("Page"))
  // The type of the object counts, and not the one of the element.
  let made = loaded(
    load(
      context, "<Page x:Class=\"MyApp.MainPage\" x:FactoryMethod=\"Create\"/>",
    ),
  )
  assert_true(made.type_name == ui("MainPage"))
  let settings = into(main_page)
  let text = "<Page x:Class=\"MyApp.MainPage\"/>"
  assert_true(load(context, text, settings~) == main_page)
  assert_eq(trace, ["new Page"])
}

///|
test "another class" {
  let trace = []
  let context = class_context(trace)
  expect_load_error(
    context,
    "<Page x:Class=\"MyApp.OtherPage\"/>",
    ["x:Class", "\"MyApp.OtherPage\"", "\"MyApp.MainPage\""],
    "x:Class=\"MyApp.OtherPage\"",
    settings=into(new_element(ui("MainPage"), trace)),
  )
  // The text is compared exactly, and a derived type or another case is no match.
  for
    name in [
      "MyApp.OtherPage", "MyApp.MainPage", " MyApp.Page ", "", "Page", "myapp.page",
    ] {
    expect_load_error(
      context,
      "<Page x:Class=\"\{name}\" Content=\"a\"/>",
      ["x:Class", "\"\{name}\"", "\"MyApp.Page\""],
      "x:Class=\"\{name}\"",
    )
  }
  // The root is created at the start of `x:Class`, and the members after it are not set.
  assert_eq(trace, Array::make(6, "new Page"))
}

///|
test "class before the factory method" {
  expect_node_error(
    class_context([]),
    object(ui("Page"), [
      directive("Class", [text("MyApp.Page")]),
      directive("FactoryMethod", [text("Create")]),
    ]),
    4,
    ["FactoryMethod", "{urn:ui}Page"],
  )
}

///|
test "a class that is no string" {
  let trace = []
  let context = class_context(trace)
  let extension = new_element(local_type("ClassExtension"), trace)
  for
    values in [
      [object(local_type("ClassExtension"), [])],
      [[@nodes.XamlNode::Value(extension)]],
      [
        object(@schema.string_type, [
          directive("_Initialization", [text("MyApp.Page")]),
        ]),
      ],
      // The content is not read.
      [object(ui("Unknown"), [])],
      [[Value(Int(1))]],
      [[Value(Null)]],
      [],
    ] {
    expect_node_error(
      context,
      object(ui("Page"), [directive("Class", values)]),
      1,
      ["x:Class", "takes a string"],
    )
  }
  for value in ["{x:Null}", "{local:Class}"] {
    expect_load_error(
      context,
      "<Page x:Class=\"\{value}\"/>",
      ["x:Class", "takes a string"],
      "x:Class=\"\{value}\"",
    )
  }
  assert_eq(places(trace), [])
}

///|
test "class of a type without a full name" {
  let context = class_context([])
  for
    entry in [
      ("<Plain x:Class=\"MyApp.Plain\"/>", "MyApp.Plain", "{urn:ui}Plain"),
      (
        "<Box x:TypeArguments=\"x:Int32\" x:Class=\"MyApp.Box\"/>", "MyApp.Box",
        "Box",
      ),
    ] {
    let (text, name, type_name) = entry
    expect_load_error(
      context,
      text,
      ["x:Class", "\"\{name}\"", type_name, "no full name"],
      "x:Class=\"\{name}\"",
    )
  }
}

///|
test "class after a token" {
  expect_node_error(
    replaced_context([]),
    object(ui("Text"), [
      directive("_Initialization", [text("wait")]),
      directive("Class", [text("MyApp.Text")]),
    ]),
    4,
    ["x:Class", "nobody"],
  )
}

///|
test "class of an object that text creates" {
  // The text reader gives the text of the content before the other directives.
  let converter = @schema.TypeConverter::from_text((_, text) => {
    if text == "null" {
      Null
    } else {
      new_element(ui(text), [])
    }
  })
  let typed = (name : String) => {
    recorded_type([], ui(name), type_converter=converter).clr_namespace(
      "MyApp", "MyApp",
    )
  }
  let context = context_of([typed("Page"), typed("MainPage")])
  let load_class = (name : String, text : String) => {
    load(context, "<Page x:Class=\"MyApp.\{name}\">\{text}</Page>")
  }
  assert_true(
    loaded(load_class("MainPage", "MainPage")).type_name == ui("MainPage"),
  )
  // Without an object from the text, the directive creates the root.
  assert_true(loaded(load_class("Page", "null")).type_name == ui("Page"))
}

///|
test "class away from the root" {
  let trace = []
  let context = class_context(trace)
  for name in ["MyApp.Page", "MyApp.Other", "{x:Null}"] {
    expect_load_error(
      context,
      "<Page><Page.Content><Page x:Class=\"\{name}\"/></Page.Content></Page>",
      ["x:Class", "only on the root"],
      "x:Class=\"\{name}\"",
    )
  }
  expect_load_error(
    context,
    "<Page Content=\"{local:Class x:Class=MyApp.Page}\"/>",
    ["x:Class", "only on the root"],
    "x:Class",
  )
}

///|
test "class twice" {
  expect_node_error(
    class_context([]),
    object(ui("Page"), [
      directive("Class", [text("MyApp.Page")]),
      directive("Class", [text("MyApp.Page")]),
    ]),
    4,
    ["Class"],
  )
}
