// Loads into a root object that the caller supplies. The records were compared with those of a .NET 10 program that
// uses `XamlObjectWriterSettings.RootObjectInstance`, except for the parents, which System.Xaml does not have.

///|
/// The types of `reference_context`, `Page` with `Title` and `Broken`, whose setter raises, `local:MainPage`, which
/// derives from it and has `Extra`, the generic type `local:Box`, and `local:WhereExtension`, which records its place.
fn page_context(
  trace : Array[String],
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  reference_context(
    trace,
    more=[
      node_type(trace, ui("Page"))
      .add_member(
        "Title",
        value_type=@schema.object_type,
        setter=recorded_setter("Title"),
      )
      .add_member("Broken", value_type=@schema.object_type, setter=(_, _) => {
        raise @schema.ValueError("it is broken")
      }),
      recorded_type(trace, local_type("MainPage"), base=ui("Page"), members=[
        ("Extra", @schema.object_type),
      ]),
      with_callbacks(
        @schema.XamlTypeDefinition::new("urn:local", "Box", type_parameters=[
          "T",
        ]),
        trace,
      ),
      with_callbacks(
        where_extension(trace, "WhereExtension", () => String("value")),
        trace,
      ),
      ..more,
    ],
  )
}

///|
/// The settings of a load into `root`.
fn into(root : @nodes.XamlValue) -> @writer.LoadSettings raise {
  guard root is Object(root_object) else { fail("not an object") }
  @writer.LoadSettings::new(root_object~)
}

///|
test "populate a given root" {
  let trace = []
  let context = page_context(trace)
  for name in [ui("Page"), local_type("MainPage")] {
    trace.clear()
    let root = new_element(name, trace)
    let text = "<Page Title=\"Home\"/>"
    assert_true(load(context, text, settings=into(root)) == root)
    assert_true(value_in(root, "Title") == String("Home"))
    assert_eq(trace, [
      "begin \{name.name}",
      "\{name.name}.Title = \"Home\"",
      "end \{name.name}",
    ])
  }
}

///|
test "a root object with a base view" {
  // The setters of `Control` take the view of the `Button`, and `Name` is the member of the element's type.
  let trace = []
  let button = push_button_key.wrap(ui("Button"), { control: { trace, }, })
  let result = load(
    derived_context([]),
    "<Control Tag=\"a\" Name=\"b\"/>",
    settings=@writer.LoadSettings::new(root_object=button),
  )
  assert_true(result == Object(button))
  assert_eq(trace, ["Control.Tag = \"a\"", "Control.Name = \"b\""])
}

///|
test "a root object of another type" {
  let trace = []
  let context = page_context(trace)
  let box = (argument : @nodes.XamlTypeName) => {
    new_element(local_type("Box", type_arguments=[argument]), trace)
  }
  for
    entry in [
      (
        "<Page/>",
        new_element(ui("Button"), trace),
        ["{urn:ui}Page", "{urn:ui}Button"],
      ),
      // `Page` does not derive from it.
      (
        "<local:MainPage/>",
        new_element(ui("Page"), trace),
        ["{urn:local}MainPage", "{urn:ui}Page"],
      ),
      (
        "<Page/>",
        new_element(ui("Stranger"), trace),
        ["{urn:ui}Page", "{urn:ui}Stranger"],
      ),
      (
        "<local:Box x:TypeArguments=\"x:Int32\"/>",
        box(@schema.string_type),
        ["Box", "Int32", "String"],
      ),
    ] {
    let (text, root, names) = entry
    expect_load_error(context, text, names, text, settings=into(root))
    assert_eq(trace, [])
  }
  let root = box(@schema.int32_type)
  let text = "<local:Box x:TypeArguments=\"x:Int32\"/>"
  assert_true(load(context, text, settings=into(root)) == root)
  assert_eq(trace, ["begin Box", "end Box"])
}

///|
test "members of the element's type" {
  let trace = []
  expect_load_error(
    page_context(trace),
    "<Page Extra=\"1\"/>",
    ["unknown member", "Extra", "{urn:ui}Page"],
    "Extra=\"1\"",
    settings=into(new_element(local_type("MainPage"), trace)),
  )
  assert_eq(trace, ["begin MainPage"])
}

///|
test "a root object for an object element" {
  let trace = []
  let context = page_context(trace)
  let root = new_element(local_type("MainPage"), trace)
  assert_true(load(context, "<x:Object/>", settings=into(root)) == root)
  assert_eq(trace, ["begin MainPage", "end MainPage"])
  // It takes a type that is not registered too.
  let stranger = new_element(ui("Stranger"), trace)
  assert_true(load(context, "<x:Object/>", settings=into(stranger)) == stranger)
  // An extension gives its value only for its own element.
  let extension = new_element(local_type("WhereExtension"), [])
  assert_true(
    load(context, "<x:Object/>", settings=into(extension)) == extension,
  )
}

///|
test "a root object that is a value" {
  let key : @nodes.ObjectKey[Ref[Int32]] = @nodes.ObjectKey::new(equal=(a, b) => {
    a.val == b.val
  })
  let context = context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Thickness")
    .object_key(key)
    .add_member("Left", value_type=@schema.int32_type, setter=(target, value) => {
      if key.unwrap(target) is Some(thickness) && value is Int(left) {
        thickness.val = left
      }
    }),
  ])
  let thickness = Ref(1)
  let result = load(
    context,
    "<Thickness Left=\"2\"/>",
    settings=@writer.LoadSettings::new(
      root_object=key.wrap(ui("Thickness"), thickness),
    ),
  )
  assert_true(result is Object(_))
  assert_eq(thickness.val, 2)
}

///|
test "a root object that is a markup extension" {
  let trace = []
  let result = load(
    page_context(trace),
    "<local:Where Name=\"w\"/>",
    settings=into(new_element(local_type("WhereExtension"), trace)),
  )
  assert_true(result == String("value"))
  assert_eq(trace, [
    "begin WhereExtension", "end WhereExtension", "w: -; root w; in []",
  ])
}

///|
test "load into a collection twice" {
  let trace = []
  let context = context_of([recorded_list(trace, local_type("List"))])
  let root = new_element(local_type("List"), trace)
  loaded(root).values["0"] = String("old")
  let settings = into(root)
  for _ in 0..<2 {
    let text = "<local:List><x:String>new</x:String></local:List>"
    assert_true(load(context, text, settings~) == root)
  }
  assert_eq(loaded(root).values.values().map(who).collect(), [
    "old", "new", "new",
  ])
}

///|
test "a load into a root object that fails" {
  let trace = []
  let context = page_context(trace)
  let root = new_element(ui("Page"), trace)
  expect_load_error(
    context,
    "<Page Title=\"Home\" Broken=\"1\"/>",
    ["Broken", "it is broken"],
    "1",
    settings=into(root),
  )
  assert_true(value_in(root, "Title") == String("Home"))
  assert_eq(trace, ["begin Page", "Page.Title = \"Home\""])
  let fails = recorded_type(trace, ui("Fails")).initialization(
    begin=_ => raise @schema.ValueError("not now"),
    end=_ => (),
  )
  expect_load_error(
    context_of([fails]),
    "<Fails/>",
    ["begin", "{urn:ui}Fails", "not now"],
    "<Fails/>",
    settings=into(new_element(ui("Fails"), trace)),
  )
}

///|
test "a stream that ends in a root object" {
  let trace = []
  let root = new_element(ui("Page"), trace)
  let writer = @writer.XamlObjectWriter::new(
    page_context(trace),
    settings=into(root),
  )
  writer.write_node(StartObject(ui("Page")))
  // The object exists from its start on.
  assert_eq(trace, ["begin Page"])
  writer.close()
  assert_true(writer.result() == Some(root))
  assert_eq(trace, ["begin Page", "end Page"])
}

///|
test "late construction directives on a root object" {
  let trace = []
  let context = page_context(trace)
  for
    name in [
      "Arguments", "FactoryMethod", "TypeArguments", "_PositionalParameters",
    ] {
    expect_node_error(
      context,
      object(ui("Page"), [directive(name, [text("a")])]),
      1,
      [name, "{urn:ui}Page"],
      settings=into(new_element(ui("Page"), trace)),
    )
  }
  expect_load_error(
    context,
    "<Page x:FactoryMethod=\"Create\"/>",
    ["FactoryMethod"],
    "x:FactoryMethod=\"Create\"",
    settings=into(new_element(ui("Page"), trace)),
  )
  // These are no construction directives.
  let root = new_element(ui("Page"), trace)
  let others = object(ui("Page"), [
    directive("Key", [text("k")]),
    directive("Uid", [text("u")]),
  ])
  assert_true(load_nodes(context, others, settings=into(root)) == root)
}

///|
test "services with a root object" {
  let trace = []
  ignore(
    load(
      page_context(trace),
      "<Page Title=\"{local:Where}\" xml:base=\"urn:a\"><Label Tag=\"{local:Where Name=in}\"/></Page>",
      settings=into(new_element(local_type("MainPage"), trace)),
    ),
  )
  assert_eq(places(trace), [
    "WhereExtension: MainPage Title; root MainPage; in [MainPage] base urn:a", "in: Label Tag; root MainPage; in [Label, MainPage] base urn:a",
  ])
}

///|
/// The types of `page_context` with `Text`, a name scope that text creates. The converter gives a `Text` with the text
/// as its name, for `null` null, for `wait` a token while there are tokens, and for `ask` it looks up a name before.
fn replaced_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let converter = @schema.TypeConverter::from_text((context, text) => {
    record_place(trace, "text \{text}", context)
    guard context is Some({ name_resolver: Some(resolver), .. }) else {
      fail("no resolver")
    }
    match text {
      "null" => return Null
      "wait" =>
        if resolver.fixup_token(["nobody"]) is Some(token) {
          return Object(token)
        }
      "ask" => ignore(resolver.resolve("nobody"))
      _ => ()
    }
    named_text(text, trace)
  })
  let definition = @schema.XamlTypeDefinition::new(
      "urn:ui",
      "Text",
      type_converter=converter,
    )
    .object_key(element_key)
    .add_constructor([], (_, _) => named_text("made", trace))
    .initialization(
      begin=target => trace.push("begin \{who(Object(target))}"),
      end=target => trace.push("end \{who(Object(target))}"),
    )
  page_context(trace, more=[with_scope(definition, trace)])
}

///|
fn named_text(name : String, trace : Array[String]) -> @nodes.XamlValue raise {
  let made = new_element(ui("Text"), trace)
  loaded(made).values["Name"] = String(name)
  made
}

///|
test "text that replaces a root object" {
  for
    entry in [
      ("new", "new", ["text new: old; root old; in [old]", "end new"]),
      // Without an object from the text, the root is created.
      (
        "null",
        "made",
        ["text null: old; root old; in [old]", "begin made", "end made"],
      ),
      // An object that comes after the end of its element has no end callback.
      (
        "wait",
        "wait",
        [
          "text wait: old; root old; in [old]", "text wait: old; root old; in [old]",
        ],
      ),
    ] {
    let (text, name, calls) = entry
    let trace = []
    let result = load(
      replaced_context(trace),
      "<Text>\{text}</Text>",
      settings=into(named_text("old", trace)),
    )
    assert_eq(who(result), name)
    assert_eq(trace, ["begin old", ..calls])
  }
}

///|
test "services after the root object is replaced" {
  let trace = []
  let replaced = object(ui("Text"), [
    directive("_Initialization", [text("new")]),
    directive("Key", [object(local_type("WhereExtension"), [])]),
  ])
  ignore(
    load_nodes(
      replaced_context(trace),
      replaced,
      settings=into(named_text("old", trace)),
    ),
  )
  assert_eq(places(trace), [
    "text new: old; root old; in [old]", "WhereExtension: new; root new; in [new]",
  ])
}

///|
test "the name scope of a replaced root object" {
  // The scope is chosen when a name is first needed, and stays, as in System.Xaml.
  for entry in [("new", "new"), ("ask", "old")] {
    let (text, owner) = entry
    let trace = []
    let (root, scope) = load_names(
      replaced_context(trace),
      "<Text x:Name=\"r\">\{text}</Text>",
      settings=into(named_text("old", trace)),
    )
    assert_eq(who(root), text)
    assert_eq(who(Object(scope.object)), owner)
    assert_true(scope.find("r") == Some(root))
  }
}

///|
/// A name scope that holds a `Label` named `header`, and that object.
fn scope_with_header(
  trace : Array[String],
) -> (@nodes.XamlValue, @nodes.XamlValue) raise {
  let root = new_element(local_type("Card"), trace)
  let header = new_element(ui("Label"), trace)
  loaded(header).values["Name"] = String("header")
  guard root is Object(handle) else { fail("no object") }
  own_scope(handle).register("header", header)
  (root, header)
}

///|
test "names of a root object that is a name scope" {
  let trace = []
  let context = page_context(trace)
  let (root, header) = scope_with_header(trace)
  let text = "<local:Card><Button x:Name=\"ok\"/></local:Card>"
  let (result, scope) = load_names(context, text, settings=into(root))
  assert_true(result == root)
  assert_true(root == Object(scope.object))
  assert_true(scope.find("header") == Some(header))
  assert_true(trace.contains("register ok in Card"))
  guard items_of(root, "Children") is [button] else { fail("no child") }
  scope.register("ok", button)
  assert_true(scope.find("ok") == Some(button))
  // The scope keeps the name, so a second load fails.
  expect_load_error(
    context,
    text,
    ["the name ok", "already"],
    "ok",
    settings=into(root),
  )
}

///|
test "references to names that the root object had before" {
  let trace = []
  let (root, header) = scope_with_header(trace)
  ignore(
    load(
      page_context(trace),
      "<local:Card><Label Target=\"{x:Reference header}\"/><Label Target=\"{x:Reference later}\"/><Button x:Name=\"later\"/></local:Card>",
      settings=into(root),
    ),
  )
  guard items_of(root, "Children") is [first, second, later] else {
    fail("no children")
  }
  assert_true(value_in(first, "Target") == header)
  assert_true(value_in(second, "Target") == later)
  assert_eq(trace, [
    "begin Card", "begin Label", "set Label.Target = header", "end Label", "begin Label",
    "begin Button", "set Button.Name = later", "register later in Card", "end later",
    "set Label.Target = later", "end Label", "end Card",
  ])
}

///|
test "a name that the root object has for another object" {
  let (root, _) = scope_with_header([])
  expect_load_error(
    page_context([]),
    "<local:Card><Button x:Name=\"header\"/></local:Card>",
    ["the name header", "already"],
    "header",
    settings=into(root),
  )
}

///|
test "a root object whose scope has its name before" {
  // A reference to it waits for the end of the document, as when the document names it.
  let load_into = (is_named_before : Bool, content : String) => {
    let trace = []
    let root = new_element(local_type("Card"), trace)
    loaded(root).values["Name"] = String("root")
    if is_named_before && root is Object(handle) {
      own_scope(handle).register("root", root)
    }
    let name = if is_named_before { "" } else { " x:Name=\"root\"" }
    ignore(
      load(
        page_context(trace),
        "<local:Card\{name}>\{content}</local:Card>",
        settings=into(root),
      ),
    )
    trace
    .iter()
    .filter(entry => entry.has_prefix("set Label") || entry.has_prefix("end"))
    .collect()
  }
  for is_named_before in [false, true] {
    assert_eq(
      load_into(is_named_before, "<Label Target=\"{x:Reference root}\"/>"),
      ["set Label.Target = root", "end root", "end Label"],
    )
    let message = try
      load_into(
        is_named_before, "<local:Card.Tag><x:Array Type=\"x:Object\"><x:Reference Name=\"root\"/></x:Array></local:Card.Tag>",
      )
    catch {
      @nodes.InvalidNode(message~, ..) => message
      error => raise error
    } noraise {
      _ => fail("no error")
    }
    assert_true(message.contains("cycle"))
  }
}

///|
test "name-scope properties of a root object" {
  let trace = []
  let context = page_context(trace, more=[
    with_scope_property(
      recorded_type(trace, local_type("ScopePage"), base=ui("Page")),
    ),
  ])
  // The property of the element's type counts, and not one of the derived type.
  for entry in [("Page", false), ("local:ScopePage", true)] {
    let (element, is_used) = entry
    let page = new_element(local_type("ScopePage"), trace)
    let (_, scope) = load_names(
      context,
      "<\{element}><Button x:Name=\"ok\"/></\{element}>",
      settings=into(page),
    )
    assert_eq(value_in(page, "NameScope") == Object(scope.object), is_used)
    assert_eq(value_in(page, "NameScope") is Null, !is_used)
    assert_true(scope.find("ok") is Some(_))
  }
}
