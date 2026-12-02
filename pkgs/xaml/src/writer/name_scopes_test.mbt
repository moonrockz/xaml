// The names of objects and the scopes that hold them.

///|
/// The types of the values that `scope` has for `names`, or `-`.
fn found_in(
  scope : @writer.LoadedNameScope,
  names : Array[String],
) -> Array[String] raise {
  let found = []
  for name in names {
    found.push(scope.find(name).map(shown).unwrap_or("-"))
  }
  found
}

///|
test "find a named object" {
  let (root, scope) = load_names(
    names_context([]),
    "<Panel><Button x:Name=\"ok\"/></Panel>",
  )
  guard items_of(root, "Children") is [button] else { fail("no child") }
  assert_true(scope.find("ok") == Some(button))
  assert_true(scope.find("cancel") is None)
}

///|
test "no name scope before a successful close" {
  let writer = @writer.XamlObjectWriter::new(names_context([]))
  for node in [..standard, ..object(ui("Button"), [])] {
    writer.write_node(node)
  }
  assert_true(writer.root_name_scope() is None)
  writer.close()
  assert_true(writer.root_name_scope() is Some(_))
  expect_node_error(
    names_context([]),
    object(ui("Button"), [directive("Name", [text("1")])]),
    2,
    ["\"1\""],
  )
}

///|
test "names of values" {
  let (_, scope) = load_names(
    names_context([]),
    "<Panel><Panel.Tags><x:Int32 x:Name=\"n\">5</x:Int32><x:String x:Name=\"s\">t</x:String><x:Int32 x:Name=\"zero\"/></Panel.Tags></Panel>",
  )
  assert_eq(found_in(scope, ["n", "s", "zero"]), ["Int32 5", "\"t\"", "Int32 0"])
}

///|
test "the name of a markup extension names the extension" {
  let (root, scope) = load_names(
    names_context([]),
    "<Label><Label.Tag><x:Array x:Name=\"items\" Type=\"x:String\"/></Label.Tag><Label.Target><x:Null x:Name=\"none\"/></Label.Target></Label>",
  )
  assert_eq(who(value_in(root, "Tag")), "[]")
  assert_eq(found_in(scope, ["items", "none"]), [
    "ArrayExtension", "NullExtension",
  ])
}

///|
test "a type without an alias" {
  let plain = recorded_type([], local_type("Plain"))
  let (root, scope) = load_names(
    names_context([], more=[plain]),
    "<local:Plain x:Name=\"p\"/>",
  )
  assert_true(scope.find("p") == Some(root))
}

///|
test "the root scope is the root itself" {
  let trace = []
  let (root, scope) = load_names(
    names_context(trace),
    "<local:Card x:Name=\"card\"><Button x:Name=\"ok\"/></local:Card>",
  )
  assert_eq(found_in(scope, ["card", "ok"]), ["Card", "Button"])
  assert_true(root == Object(scope.object))
  assert_eq(trace, [
    "begin Card", "set Card.Name = card", "register card in card", "begin Button",
    "set Button.Name = ok", "register ok in card", "end ok", "end card",
  ])
}

///|
test "a root from a factory method that is a name scope" {
  let base = recorded_type([], ui("Base"), content="Content", members=[
    ("Content", @schema.object_type),
  ]).add_factory_method("Create", [], (_, _) => {
    new_element(local_type("Deck"), [])
  })
  let deck = with_scope(
    recorded_type([], local_type("Deck"), base=ui("Base")),
    [],
  )
  let (root, scope) = load_names(
    names_context([], more=[base, deck]),
    "<Base x:FactoryMethod=\"Create\"><Button x:Name=\"ok\"/></Base>",
  )
  assert_true(root == Object(scope.object))
  assert_eq(found_in(scope, ["ok"]), ["Button"])
}

///|
test "a scope that the writer creates" {
  let (_, scope) = load_names(names_context([]), "<Panel/>")
  assert_eq(scope.object.type_name(), @schema.name_scope_type)
  scope.register("late", Int(1))
  assert_eq(found_in(scope, ["late"]), ["Int32 1"])
}

///|
test "an empty name-scope property of the root" {
  for content in ["<Button x:Name=\"ok\"/>", ""] {
    let page = with_scope_property(node_type([], ui("Page")))
    let (root, scope) = load_names(
      names_context([], more=[page]),
      "<Page>\{content}</Page>",
    )
    assert_true(value_in(root, "NameScope") == Object(scope.object))
    assert_eq(found_in(scope, ["ok"]), [
      if content.is_empty() {
        "-"
      } else {
        "Button"
      },
    ])
  }
}

///|
test "a scope in the name-scope property of the root" {
  let header = @schema.NameScope::new()
  header.register("header", String("h"))
  let page = with_scope_property(
    recorded_type([], ui("Page"), content="Content", members=[
      ("Content", @schema.object_type),
    ]),
  ).add_factory_method("Create", [], (_, _) => {
    let made = new_element(ui("Page"), [])
    loaded(made).values["NameScope"] = @schema.name_scope_value(header)
    made
  })
  let (root, scope) = load_names(
    names_context([], more=[page]),
    "<Page x:FactoryMethod=\"Create\"><Button x:Name=\"ok\"/></Page>",
  )
  assert_true(value_in(root, "NameScope") == Object(scope.object))
  assert_eq(found_in(scope, ["ok", "header"]), ["Button", "\"h\""])
  assert_true(header.find("ok") is Some(_))
}

///|
test "a name-scope property below the root" {
  let (root, scope) = load_names(
    names_context([]),
    "<Panel><local:Part x:Name=\"part\"><Button x:Name=\"ok\"/></local:Part></Panel>",
  )
  assert_eq(found_in(scope, ["part", "ok"]), ["Part", "Button"])
  guard items_of(root, "Children") is [part] else { fail("no child") }
  assert_true(value_in(part, "NameScope") is Null)
}

///|
test "name-scope properties that do not work" {
  let give = (value : @nodes.XamlValue) => {
    let get : @schema.MemberGetter = _ => value
    Some(get)
  }
  let fails : @schema.MemberGetter = _ => raise @schema.ValueError("not now")
  let set : @schema.MemberSetter = (_, _) => raise @schema.ValueError("full")
  for
    entry in [
      (give(String("scope")), None, "String"),
      (give(List([])), None, "a list"),
      (give(Null), None, "no setter"),
      (None, Some(set), "no getter"),
      (Some(fails), Some(set), "not now"),
      (give(Null), Some(set), "full"),
    ] {
    let (getter, setter, reason) = entry
    let page = recorded_type([], ui("Page"))
      .add_member("NameScope", value_type=@schema.object_type, getter?, setter?)
      .name_scope_property("NameScope")
    let context = context_of([page])
    let names = ["{urn:ui}Page.NameScope", reason]
    expect_load_error(context, "<Page/>", names, "<Page/>")
    expect_load_error(context, "<Page x:Name=\"a\"/>", names, "a")
  }
}

///|
test "invalid names" {
  for attribute in ["x:Name", "Name"] {
    for name in ["1st", "a b", "a\u{1D400}"] {
      expect_load_error(
        names_context([]),
        "<Button \{attribute}=\"\{name}\"/>",
        ["\"\{name}\"", "x:Name"],
        name,
      )
    }
    expect_node_error(
      names_context([]),
      object(ui("Button"), [directive("Name", [text("")])]),
      2,
      ["\"\"", "x:Name"],
    )
  }
  expect_load_error(
    names_context([]),
    "<Button x:Name=\"{x:Null}\"/>",
    ["x:Name", "null"],
    "{x:Null",
  )
  let (_, scope) = load_names(
    names_context([]),
    "<Button x:Name=\"a\u{2B0}\"/>",
  )
  assert_eq(found_in(scope, ["a\u{2B0}"]), ["Button"])
}

///|
test "names inside a nested scope" {
  let trace = []
  let (root, scope) = load_names(
    names_context(trace),
    "<Window><local:Card x:Name=\"card\"><Button x:Name=\"ok\"/></local:Card></Window>",
  )
  assert_eq(found_in(scope, ["card", "ok"]), ["Card", "-"])
  guard items_of(root, "Children") is [Object(card)] else { fail("no card") }
  assert_eq(own_scope(card).find("ok").map(shown), Some("Button"))
  assert_true(own_scope(card).find("card") is None)
  assert_eq(trace, [
    "begin Window", "begin Card", "set Card.Name = card", "begin Button", "set Button.Name = ok",
    "register ok in card", "end ok", "end card", "end Window",
  ])
}

///|
test "a scope object named like its child" {
  for attribute in ["x:Name", "Name"] {
    let (root, scope) = load_names(
      names_context([]),
      "<Window><local:Card \{attribute}=\"a\"><Button \{attribute}=\"a\"/></local:Card></Window>",
    )
    assert_eq(found_in(scope, ["a"]), ["Card"])
    guard items_of(root, "Children") is [Object(card)] else { fail("no card") }
    assert_eq(own_scope(card).find("a").map(shown), Some("Button"))
  }
}

///|
test "duplicate names" {
  let number = "<x:Int32 x:Name=\"n\">5</x:Int32>"
  for
    entry in [
      ("<Panel><Button x:Name=\"n\"/>", "<Label x:Name=\"n\"/></Panel>"),
      ("<Panel><Panel.Tags>\{number}", "\{number}</Panel.Tags></Panel>"),
    ] {
    let (first, second) = entry
    let text = document(first + second)
    let reader = @reader.XamlTextReader::new(text, names_context([]))
    let writer = @writer.XamlObjectWriter::new(names_context([]))
    let place = try @nodes.transfer(reader, writer) catch {
      InvalidNode(message~, span=Some(span), ..) => {
        assert_true(message.contains("\"n\""))
        assert_eq(span.end.offset - span.start.offset, 1)
        span.start.offset
      }
      error => raise error
    } noraise {
      _ => fail("no error")
    }
    assert_eq(Some(place), text.rev_find("\"n\"").map(at => at + 1))
  }
  ignore(
    load_names(
      names_context([]),
      "<Window><local:Card><Button x:Name=\"ok\"/></local:Card><local:Card><Button x:Name=\"ok\"/></local:Card></Window>",
    ),
  )
}

///|
test "register an object again" {
  let (root, scope) = load_names(
    names_context([]),
    "<Panel><Button x:Name=\"ok\"/></Panel>",
  )
  guard items_of(root, "Children") is [button] else { fail("no child") }
  scope.register("ok", button)
  assert_true(scope.find("ok") == Some(button))
}

///|
test "the name alias" {
  for attribute in ["x:Name", "Name"] {
    let trace = []
    let (root, scope) = load_names(
      names_context(trace),
      "<local:Card \{attribute}=\"ok\"/>",
    )
    assert_true(scope.find("ok") == Some(root))
    assert_eq(trace, [
      "begin Card", "set Card.Name = ok", "register ok in ok", "end ok",
    ])
  }
  // Also as an element, with text and with an object.
  for value in ["ok", "<x:String>ok</x:String>"] {
    let (root, scope) = load_names(
      names_context([]),
      "<Button><Button.Name>\{value}</Button.Name></Button>",
    )
    assert_true(scope.find("ok") == Some(root))
  }
}

///|
test "an alias that converts the name" {
  // `x:Name` registers its text, and the alias member the value that its setter receives.
  let upper = @schema.TypeConverter::new(convert_from=(_, value) => {
    guard value is String(text) else { raise @schema.ValueError("no text") }
    String(text.to_upper())
  })
  let tagged = recorded_type([], ui("Tagged"))
    .add_member(
      "Id",
      value_type=@schema.string_type,
      setter=recorded_setter("Id"),
      type_converter=upper,
    )
    .aliased_member(Name, "Id")
  let context = context_of([tagged])
  for entry in [("x:Name", "a"), ("Id", "A")] {
    let (root, scope) = load_names(context, "<Tagged \{entry.0}=\"a\"/>")
    assert_true(scope.find(entry.1) == Some(root))
    assert_true(value_in(root, "Id") == String("A"))
  }
}

///|
test "a name and its alias" {
  for name in ["a", "b"] {
    expect_load_error(
      names_context([]),
      "<Button Name=\"\{name}\" x:Name=\"b\"/>",
      ["duplicate", "{urn:ui}Button.Name"],
      "Name=\"\{name}\"",
    )
  }
}

///|
test "a name and constructor arguments" {
  let wrapper = recorded_type([], ui("Wrapper")).add_constructor(
    [@schema.XamlParameter::new("value", @schema.object_type)],
    (_, _) => new_element(ui("Wrapper"), []),
  )
  let (root, scope) = load_names(
    names_context([], more=[wrapper]),
    "<Wrapper x:Name=\"w\"><x:Arguments><Button x:Name=\"b\"/></x:Arguments></Wrapper>",
  )
  assert_true(scope.find("w") == Some(root))
  assert_eq(found_in(scope, ["b"]), ["Button"])
}

///|
test "names in the arguments of a name scope" {
  // The scope does not exist yet, as in System.Xaml.
  let with_argument = (name : String) => {
    recorded_type([], local_type(name)).add_constructor(
      [@schema.XamlParameter::new("value", @schema.object_type)],
      (_, _) => new_element(local_type(name), []),
    )
  }
  let context = names_context([], more=[
    with_scope(with_argument("Deck"), []),
    with_scope_property(with_argument("Page")),
  ])
  for entry in [("Deck", false), ("Page", false), ("Deck", true)] {
    let (name, nested) = entry
    let element = "<local:\{name}><x:Arguments><Button x:Name=\"b\"/></x:Arguments></local:\{name}>"
    expect_load_error(
      context,
      if nested {
        "<Panel>\{element}</Panel>"
      } else {
        element
      },
      ["the name b", "name scope", "{urn:local}\{name}"],
      "b",
    )
  }
}
