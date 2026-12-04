// Markup extensions and converters that wait for names and run again. The records were compared with System.Xaml on
// .NET 10.

///|
/// Run an extension or converter that gets `text`, the command and the names of objects, and record the run and what it
/// finds. The value is the object of a single name, else a text. The commands are
///
/// - `get`: look up the names, and wait for all of them when one is not there
/// - `each`: wait for the names one after the other
/// - `never`: wait for the names without looking
/// - `direct`: wait for an object that is assigned directly.
fn ask(
  trace : Array[String],
  text : String,
  context : @schema.ServiceContext?,
) -> @nodes.XamlValue raise {
  guard context is Some({ name_resolver: Some(resolver), .. }) else {
    fail("no resolver")
  }
  let words = text.split(" ").map(word => word.to_owned()).collect()
  let names = words[1:]
  trace.push("run \{text}")
  let wait = (names : ArrayView[String]) => {
    match
      resolver.fixup_token(names, can_assign_directly=words[0] == "direct") {
      Some(token) => @nodes.XamlValue::Object(token)
      None => String("none")
    }
  }
  let found = []
  if words[0] is ("get" | "each") {
    for name in names {
      match resolver.resolve(name) {
        Some({ value, fully_initialized, }) => {
          trace.push(
            "\{name} is \{if fully_initialized { "there" } else { "started" }}",
          )
          found.push(value)
        }
        None => {
          trace.push("\{name} is missing")
          return wait(if words[0] == "each" { [name] } else { names })
        }
      }
    }
  } else {
    return wait(names)
  }
  if found is [value] {
    value
  } else {
    String("[\{names.join(" ")}]")
  }
}

///|
/// The types of `reference_context` with `AskExtension`, whose argument is for `ask`, and with converters that take
/// the same text: for the member `Ask` of `Probe`, for `local:At`, which the text creates, for the keys of
/// `local:Keyed` and for `Name`, the `x:Name` alias of `local:Titled`.
fn ask_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let ask_type = local_type("AskExtension")
  let converter = (give : (@nodes.XamlValue) -> @nodes.XamlValue raise) => {
    @schema.TypeConverter::from_text((context, text) => {
      let value = ask(trace, text, context)
      // A token goes to the writer, and every other value makes the object.
      if value is Object(handle) && element_key.unwrap(handle) is None {
        value
      } else {
        give(value)
      }
    })
  }
  let made = (name : @nodes.XamlTypeName) => {
    (value : @nodes.XamlValue) => {
      let made = new_element(name, trace)
      loaded(made).values["Name"] = String("\{name.name}(\{who(value)})")
      made
    }
  }
  let text_type = (name : @nodes.XamlTypeName) => {
    @schema.XamlTypeDefinition::new(
      name.namespace_uri,
      name.name,
      type_converter=converter(made(name)),
    )
    .object_key(element_key)
    .initialization(begin=_ => trace.push("begin \{name.name}"), end=_ => {
      trace.push("end \{name.name}")
    })
  }
  let titled = local_type("Titled")
  reference_context(trace, more=[
    node_type(trace, ui("Probe")).add_member(
      "Ask",
      value_type=@schema.object_type,
      type_converter=converter(value => value),
      setter=(target, value) => {
        trace.push("set \{who(Object(target))}.Ask = \{who(value)}")
        element_of(target).values["Ask"] = value
      },
    ),
    @schema.XamlTypeDefinition::new("urn:local", ask_type.name)
    .object_key(element_key)
    .add_member("Item", value_type=@schema.object_type, setter=(_, value) => {
      trace.push("item \{who(value)}")
    })
    .add_constructor(
      [@schema.XamlParameter::new("text", @schema.string_type)],
      (_, arguments) => {
        let made = new_element(ask_type, trace)
        loaded(made).values["Text"] = arguments[0]
        made
      },
    )
    .initialization(begin=_ => (), end=_ => trace.push("end ask"))
    .markup_extension((target, context) => {
      guard element_of(target).values["Text"] is String(text) else {
        fail("no text")
      }
      ask(trace, text, Some(context))
    }),
    text_type(local_type("At")),
    text_type(local_type("KeyText")),
    recorded_dictionary(trace, local_type("Keyed"), key=local_type("KeyText")),
    @schema.XamlTypeDefinition::new("urn:local", "Titled")
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(titled, trace))
    .add_member(
      "Name",
      value_type=@schema.string_type,
      type_converter=converter(value => String("name_\{who(value)}")),
      setter=(target, value) => element_of(target).values["Name"] = value,
    )
    .aliased_member(Name, "Name"),
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Row",
      value_type=@schema.object_type,
      setter=(_, _) => (),
    ),
  ])
}

///|
/// The root, its names and the record of loading `text`, without the begin callbacks and the names that are set.
fn load_asks(
  text : String,
) -> (@nodes.XamlValue, @writer.LoadedNameScope, Array[String]) raise {
  let trace = []
  let (root, names) = load_names(ask_context(trace), text)
  let entries = trace.filter(entry => {
    !entry.contains(".Name = ") &&
    !entry.has_prefix("register") &&
    !entry.has_prefix("begin")
  })
  (root, names, entries)
}

///|
/// Check the record of `load_asks`.
fn expect_asks(text : String, expected : Array[String]) -> Unit raise {
  let (_, _, entries) = load_asks(text)
  if entries != expected {
    fail(
      "\{text}\n  gives \{entries.join("; ")}\n  and not \{expected.join("; ")}",
    )
  }
}

///|
/// Check that loading `text` fails for a reason with every text of `names`, at the text `covers`, and give the record.
fn expect_ask_error(
  text : String,
  names : Array[String],
  covers : String,
) -> Array[String] raise {
  let trace = []
  expect_load_error(ask_context(trace), text, names, covers)
  trace
}

///|
test "an extension that waits for a name" {
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask get ok}\"/><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "end ask", "run get ok", "ok is missing", "end ok", "run get ok", "ok is there",
      "set Probe.Tag = ok", "end Probe", "end Button", "end Panel",
    ],
  )
}

///|
test "a token for several names" {
  let record = (first : String, second : String) => {
    expect_asks(
      "<Panel><Probe Tag=\"{local:Ask get a b}\"/><Button x:Name=\"\{first}\"/><Button x:Name=\"\{second}\"/></Panel>",
      [
        "end ask",
        "run get a b",
        "a is missing",
        "end \{first}",
        "end \{second}",
        "run get a b",
        "a is there",
        "b is there",
        "set Probe.Tag = [a b]",
        "end Probe",
        "end Panel",
      ],
    )
  }
  record("a", "b")
  record("b", "a")
  // One name twice.
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask get a a}\"/><Button x:Name=\"a\"/><Button/></Panel>",
    [
      "end ask", "run get a a", "a is missing", "end a", "run get a a", "a is there",
      "a is there", "set Probe.Tag = [a a]", "end Probe", "end Button", "end Panel",
    ],
  )
}

///|
test "a second token" {
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask each a b}\"/><Button x:Name=\"a\"/><Button x:Name=\"b\"/><Button/></Panel>",
    [
      "end ask", "run each a b", "a is missing", "end a", "run each a b", "a is there",
      "b is missing", "end b", "run each a b", "a is there", "b is there", "set Probe.Tag = [a b]",
      "end Probe", "end Button", "end Panel",
    ],
  )
}

///|
test "tokens that are assigned directly" {
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask direct ok}\" Ask=\"direct ok\"/><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "end ask", "run direct ok", "run direct ok", "end ok", "set Probe.Tag = ok",
      "set Probe.Ask = ok", "end Probe", "end Button", "end Panel",
    ],
  )
  for names in ["", " a b"] {
    ignore(
      expect_ask_error(
        "<Panel><Probe Tag=\"{local:Ask direct\{names}}\"/></Panel>",
        ["AskExtension", "one name"],
        "{local:Ask",
      ),
    )
  }
}

///|
test "a converter that waits" {
  expect_asks(
    "<Panel><Probe Ask=\"get ok\"/><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "run get ok", "ok is missing", "end ok", "run get ok", "ok is there", "set Probe.Ask = ok",
      "end Probe", "end Button", "end Panel",
    ],
  )
}

///|
test "names that are missing at the end" {
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask get nobody}\" Ask=\"get nobody\"/><Button/></Panel>",
    [
      "end ask", "run get nobody", "nobody is missing", "run get nobody", "nobody is missing",
      "end Button", "run get nobody", "nobody is missing", "set Probe.Tag = none",
      "run get nobody", "nobody is missing", "set Probe.Ask = none", "end Probe",
      "end Panel",
    ],
  )
  // A direct reference without its object stops the load before that.
  let trace = expect_ask_error(
    "<Panel><Probe Tag=\"{local:Ask get nobody}\"/><Label Target=\"{x:Reference other}\"/></Panel>",
    ["unresolved", "other"],
    "{x:Reference",
  )
  assert_eq(trace.filter(entry => entry == "run get nobody").length(), 1)
  assert_false(trace.any(entry => entry.contains("nobody at")))
}

///|
test "a producer that always waits" {
  // A token for an object that is complete, or for no name, waits for the end.
  for names in [" ok", ""] {
    expect_asks(
      "<Panel><Button x:Name=\"ok\"/><Probe Tag=\"{local:Ask never\{names}}\"/><Button/></Panel>",
      [
        "end ok",
        "end ask",
        "run never\{names}",
        "end Button",
        "run never\{names}",
        "set Probe.Tag = none",
        "end Probe",
        "end Panel",
      ],
    )
  }
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask never ok}\"/><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "end ask", "run never ok", "end ok", "run never ok", "end Button", "run never ok",
      "set Probe.Tag = none", "end Probe", "end Panel",
    ],
  )
  // Also one in a name scope inside.
  expect_asks(
    "<Panel><Button x:Name=\"ok\"/><local:Card><Probe Tag=\"{local:Ask never ok}\"/></local:Card><Button/></Panel>",
    [
      "end ok", "end ask", "run never ok", "end Button", "run never ok", "set Probe.Tag = none",
      "end Probe", "end Card", "end Panel",
    ],
  )
}

///|
test "objects that are not complete at the end" {
  expect_asks(
    "<Panel x:Name=\"root\"><Probe x:Name=\"a\" Tag=\"{local:Ask get root}\"/><Probe x:Name=\"b\" Tag=\"{local:Ask get a}\"/><Probe x:Name=\"c\" Target=\"{x:Reference root}\" Tag=\"{local:Ask get c}\"/><Button x:Name=\"d\" Tag=\"{local:Ask get d}\"/></Panel>",
    [
      "end ask", "run get root", "root is missing", "end ask", "run get a", "a is missing",
      "end ask", "run get c", "c is missing", "end ask", "run get d", "d is missing",
      "set c.Target = root", "run get root", "root is started", "set a.Tag = root",
      "run get a", "a is started", "set b.Tag = a", "run get c", "c is started",
      "set c.Tag = c", "run get d", "d is started", "set d.Tag = d", "end d", "end c",
      "end b", "end root", "end a",
    ],
  )
}

///|
test "an object that its own producer waits for" {
  // The object waits for nothing else when the producer runs again.
  expect_asks(
    "<Panel><Probe x:Name=\"a\" Tag=\"{local:Ask each b a}\"/><Button x:Name=\"b\"/><Button/></Panel>",
    [
      "end ask", "run each b a", "b is missing", "end b", "run each b a", "b is there",
      "a is there", "set a.Tag = [b a]", "end a", "end Button", "end Panel",
    ],
  )
}

///|
test "a token in a nested scope" {
  // The inner `ok` is not for the outer extension.
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask get ok}\"/><local:Card><Probe Tag=\"{local:Ask get ok}\"/><Label x:Name=\"ok\"/></local:Card><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "end ask", "run get ok", "ok is missing", "end ask", "run get ok", "ok is missing",
      "end ok", "run get ok", "ok is there", "set Probe.Tag = ok", "end Probe", "end Card",
      "end ok", "run get ok", "ok is there", "set Probe.Tag = ok", "end Probe", "end Button",
      "end Panel",
    ],
  )
  // The name comes after the scope of the extension, also for a second token.
  expect_asks(
    "<Panel><local:Card><Probe Tag=\"{local:Ask each a b}\"/></local:Card><Button x:Name=\"a\"/><Button x:Name=\"b\"/><Button/></Panel>",
    [
      "end ask", "run each a b", "a is missing", "end a", "run each a b", "a is there",
      "b is missing", "end b", "run each a b", "a is there", "b is there", "set Probe.Tag = [a b]",
      "end Probe", "end Card", "end Button", "end Panel",
    ],
  )
}

///|
test "items that wait" {
  expect_asks(
    "<Panel><Panel.Tags><local:Ask>get ok</local:Ask><Label/></Panel.Tags><Button x:Name=\"ok\"/><Button/></Panel>".replace(
      old="<local:Ask>get ok</local:Ask>",
      new="<local:Ask><x:Arguments><x:String>get ok</x:String></x:Arguments></local:Ask>",
    ),
    [
      "end ask", "run get ok", "ok is missing", "end Label", "end ok", "run get ok",
      "ok is there", "add ok", "add Label", "end Button", "end Panel",
    ],
  )
}

///|
test "keys that wait" {
  let (_, _, entries) = load_asks(
    "<Panel><Panel.Tag><local:Keyed><Label x:Key=\"get ok\"/><Label x:Key=\"get\"/></local:Keyed></Panel.Tag><Button x:Name=\"ok\"/><Button/></Panel>",
  )
  assert_eq(entries, [
    "new Keyed", "run get ok", "ok is missing", "end Label", "run get", "end Label",
    "set Panel.Tag = Keyed", "end ok", "run get ok", "ok is there", "Keyed adds KeyText => Label",
    "Keyed adds KeyText => Label", "end Button", "end Panel",
  ])
  expect_asks(
    "<Panel><Panel.Resources><Label><x:Key><local:Ask><x:Arguments><x:String>get ok</x:String></x:Arguments></local:Ask></x:Key></Label></Panel.Resources><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "end ask", "run get ok", "ok is missing", "end Label", "end ok", "run get ok",
      "ok is there", "add ok: Label", "end Button", "end Panel",
    ],
  )
}

///|
test "producers at the root" {
  let (root, _, entries) = load_asks(
    "<local:Ask><x:Arguments><x:String>get nobody</x:String></x:Arguments></local:Ask>",
  )
  assert_eq(root, String("none"))
  assert_eq(entries, [
    "end ask", "run get nobody", "nobody is missing", "run get nobody", "nobody is missing",
  ])
  let (root, names, entries) = load_asks(
    "<local:At x:Name=\"at\">get nobody</local:At>",
  )
  assert_eq(who(root), "At(none)")
  assert_true(names.find("at") == Some(root))
  assert_eq(entries, [
    "run get nobody", "nobody is missing", "run get nobody", "nobody is missing",
  ])
  // An extension has its own name.
  let (root, names, _) = load_asks(
    "<local:Ask x:Name=\"me\"><x:Arguments><x:String>get me</x:String></x:Arguments></local:Ask>",
  )
  assert_eq(who(root), "AskExtension")
  assert_true(names.find("me") == Some(root))
}

///|
test "initialization text that waits" {
  let (root, names, entries) = load_asks(
    "<Panel><Label Target=\"{x:Reference at}\"/><Panel><Panel.Tag><local:At x:Name=\"at\">get ok</local:At></Panel.Tag></Panel><Button x:Name=\"ok\"/><Button/></Panel>",
  )
  let at = value_in(items_of(root, "Children")[1], "Tag")
  assert_eq(who(at), "At(ok)")
  assert_true(names.find("at") == Some(at))
  // The object has no end callback, and a reference to it waits too.
  assert_eq(entries, [
    "run get ok", "ok is missing", "end ok", "run get ok", "ok is there", "set Panel.Tag = At(ok)",
    "end Panel", "set Label.Target = At(ok)", "end Label", "end Button", "end Panel",
  ])
}

///|
test "initialization text of items and keys that waits" {
  let (root, names, entries) = load_asks(
    "<Panel><Panel.Tags><local:At x:Name=\"at\">each a b</local:At><Label/></Panel.Tags><Button x:Name=\"a\"/><Button x:Name=\"b\"/><Button/></Panel>",
  )
  let items = items_of(root, "Tags")
  assert_eq(items.map(who), ["At([a b])", "Label"])
  assert_true(names.find("at") == Some(items[0]))
  assert_eq(entries, [
    "run each a b", "a is missing", "end Label", "end a", "run each a b", "a is there",
    "b is missing", "end b", "run each a b", "a is there", "b is there", "add At([a b])",
    "add Label", "end Button", "end Panel",
  ])
  expect_asks(
    "<Panel><Panel.Resources><local:At x:Key=\"k\">get ok</local:At><Label><x:Key><local:At>get ok</local:At></x:Key></Label></Panel.Resources><Button x:Name=\"ok\"/><Button/></Panel>",
    [
      "run get ok", "ok is missing", "run get ok", "ok is missing", "end Label",
      "end ok", "run get ok", "ok is there", "run get ok", "ok is there", "add k: At(ok)",
      "add At(ok): Label", "end Button", "end Panel",
    ],
  )
}

///|
test "initialization text that waits for the end" {
  // The object has its name when the next producer runs.
  let (root, _, entries) = load_asks(
    "<Panel><local:At x:Name=\"at\">get nobody</local:At><Probe Tag=\"{local:Ask get at}\"/></Panel>",
  )
  let children = items_of(root, "Children")
  assert_eq(children.map(who), ["At(none)", "Probe"])
  assert_true(value_in(children[1], "Tag") == children[0])
  assert_eq(entries, [
    "run get nobody", "nobody is missing", "end ask", "run get at", "at is missing",
    "run get nobody", "nobody is missing", "run get at", "at is there", "set Probe.Tag = At(none)",
    "end Probe", "end Panel",
  ])
  // A direct reference comes before all producers.
  ignore(
    expect_ask_error(
      "<Panel><local:At x:Name=\"at\">get nobody</local:At><Label Target=\"{x:Reference at}\"/></Panel>",
      ["unresolved", "at"],
      "{x:Reference",
    ),
  )
}

///|
test "members of an object that does not exist yet" {
  ignore(
    expect_ask_error(
      "<Panel><local:At Grid.Row=\"1\">get a b</local:At></Panel>",
      ["Row", "At", "a, b"],
      "Grid.Row=\"1\"",
    ),
  )
  // Names are checked at once.
  ignore(
    expect_ask_error(
      "<Panel><local:At x:Name=\"1\">get ok</local:At><Button x:Name=\"ok\"/></Panel>",
      ["x:Name", "\"1\""],
      "1",
    ),
  )
  ignore(
    expect_ask_error(
      "<Panel><Button x:Name=\"at\"/><local:At x:Name=\"at\">get ok</local:At><Button x:Name=\"ok\"/></Panel>",
      ["register", "at"],
      "at",
    ),
  )
}

///|
test "tokens in directives and positional parameters" {
  for
    entry in [
      (
        "<Wrapper><x:Arguments><local:At>get a b</local:At></x:Arguments></Wrapper>",
        "x:Arguments", "<local:At>",
      ),
      (
        "<Label Tag=\"{local:Wrap {local:Ask get a b}}\"/>", "positional parameter",
        "{local:Ask",
      ),
      ("<Label x:Name=\"{local:Ask get a b}\"/>", "x:Name", "{local:Ask"),
      (
        "<Wrapper><x:Arguments><Probe Ask=\"get a b\"/></x:Arguments></Wrapper>",
        "x:Arguments", "get a b",
      ),
    ] {
    let (text, directive, covers) = entry
    ignore(
      expect_ask_error(
        "<Panel>\{text}<Button x:Name=\"a\"/><Button x:Name=\"b\"/></Panel>",
        [directive, "a, b"],
        covers,
      ),
    )
  }
}

///|
test "a late name" {
  // The member that names the object gets its value late, from a converter, an extension that runs again, or an
  // extension whose members wait.
  for
    name in [
      "get ok", "{local:Ask get text}", "{local:Hold Item={x:Reference text}}",
    ] {
    let (root, names, _) = load_asks(
      "<Panel><Label Target=\"{x:Reference name_ok}\"/><local:Titled Name=\"\{name}\"/><Button x:Name=\"ok\"/><x:String x:Name=\"text\">name_ok</x:String><Label Target=\"{x:Reference name_ok}\"/></Panel>",
    )
    let children = items_of(root, "Children")
    assert_true(names.find("name_ok") == Some(children[1]))
    for i in [0, 4] {
      assert_true(value_in(children[i], "Target") == children[1])
    }
  }
}

///|
test "a direct reference gives no name" {
  let (root, names, _) = load_asks(
    "<Panel><local:Titled Name=\"{x:Reference text}\"/><x:String x:Name=\"text\">other</x:String></Panel>",
  )
  assert_eq(items_of(root, "Children").map(who), ["other", "other"])
  assert_true(names.find("other") is None)
}

///|
test "an extension that waits twice" {
  // Its first evaluation comes after its item, and it waits again.
  expect_asks(
    "<Panel><Probe Tag=\"{local:Ask get b, Item={x:Reference a}}\"/><Button x:Name=\"a\"/><Button x:Name=\"b\"/><Button/></Panel>",
    [
      "end a", "item a", "end ask", "run get b", "b is missing", "end b", "run get b",
      "b is there", "set Probe.Tag = b", "end Probe", "end Button", "end Panel",
    ],
  )
}

///|
test "a cycle of first evaluations" {
  let trace = expect_ask_error(
    "<Panel><Label x:Name=\"a\" Tag=\"{local:Hold Item={x:Reference b}}\"/><Label x:Name=\"b\" Tag=\"{local:Hold Item={x:Reference a}}\"/></Panel>",
    ["HoldExtension", "cycle"],
    "{local:Hold",
  )
  assert_eq(trace.filter(entry => entry.has_prefix("hold")), [
    "hold b", "hold a",
  ])
  assert_false(trace.any(entry => entry.contains("provide")))
  // Producers that run again find the objects at the end, and the evaluations then wait for each other.
  let trace = expect_ask_error(
    "<Panel><Label x:Name=\"a\" Tag=\"{local:Hold Item={local:Ask get b}}\"/><Label x:Name=\"b\" Tag=\"{local:Hold Item={local:Ask get a}}\"/></Panel>",
    ["HoldExtension", "cycle"],
    "{local:Hold",
  )
  assert_eq(trace.filter(entry => entry.has_prefix("hold")), [
    "hold b", "hold a",
  ])
  // An ancestor is complete only after the value.
  ignore(
    expect_ask_error(
      "<Panel x:Name=\"root\"><Label Tag=\"{local:Hold Item={local:Ask get root}}\"/></Panel>",
      ["HoldExtension", "cycle"],
      "{local:Hold",
    ),
  )
}

///|
test "the place of a producer that runs again" {
  let places = []
  let wait = (text : String, context : @schema.ServiceContext?) => {
    guard context
      is Some(
        { name_resolver: Some(resolver), resolve_prefix: Some(prefix), .. } as context,
      ) else {
      fail("no services")
    }
    places.push("\{text}: \{place_in(context)} \{prefix("q").unwrap_or("-")}")
    match (resolver.resolve("ok"), resolver.fixup_token(["ok"])) {
      (Some({ value, .. }), _) => value
      (None, Some(token)) => Object(token)
      _ => fail("no token")
    }
  }
  let wait_type = local_type("WaitExtension")
  let context = names_context([], more=[
    node_type([], ui("Probe")).add_member(
      "Wait",
      value_type=@schema.object_type,
      type_converter=@schema.TypeConverter::from_text((context, text) => {
        wait(text, context)
      }),
      setter=recorded_setter("Wait"),
    ),
    @schema.XamlTypeDefinition::new("urn:local", wait_type.name)
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(wait_type, []))
    .markup_extension((_, context) => wait("extension", Some(context))),
  ])
  ignore(
    load(
      context, "<Panel xml:base=\"urn:base\"><Label xmlns:q=\"urn:q\"><Probe Tag=\"{local:Wait}\" Wait=\"text\"/></Label><Label xmlns:q=\"urn:other\" x:Name=\"ok\"/></Panel>",
    ),
  )
  let place = (what : String, name : String) => {
    "\{what}: Probe \{name}; root Panel; in [Probe, Label, Panel] base urn:base urn:q"
  }
  let first = [place("extension", "Tag"), place("text", "Wait")]
  assert_eq(places, [..first, ..first])
}

///|
test "errors of a second run" {
  let context = (give : () -> @nodes.XamlValue raise) => {
    let mut runs = 0
    names_context([], more=[
      recorded_type([], local_type("LaterExtension")).markup_extension((
        _,
        context,
      ) => {
        runs += 1
        guard runs == 1 && context.name_resolver is Some(resolver) else {
          return give()
        }
        resolver.fixup_token(["ok"]).map_or(Null, token => Object(token))
      }),
    ])
  }
  let text = "<Panel><Label Name=\"{local:Later}\"/><Button x:Name=\"ok\"/></Panel>"
  expect_load_error(
    context(() => raise @schema.ValueError("no luck")),
    text,
    ["LaterExtension", "no luck"],
    "{local:Later",
  )
  expect_load_error(
    context(() => Int(5)),
    text,
    ["Name", "String", "Int(5)"],
    "{local:Later",
  )
}

///|
test "a token of another place" {
  // Each extension gives the token that the first one got, and waits in its own place.
  let trace = []
  let mut kept : @nodes.XamlObject? = None
  let cached = recorded_type(trace, local_type("CachedExtension")).markup_extension((
      _,
      context,
    ) => {
      guard context.name_resolver is Some(resolver) else { fail("no resolver") }
      if resolver.resolve("ok") is Some({ value, .. }) {
        return value
      }
      if kept is None {
        kept = resolver.fixup_token(["ok"])
      }
      kept.map_or(Null, token => Object(token))
    },
  )
  let context = names_context(trace, more=[cached])
  let text = "<Panel><local:Card><Label Tag=\"{local:Cached}\"/><Button x:Name=\"ok\"/></local:Card><Label Tag=\"{local:Cached}\"/><Button x:Name=\"ok\"/></Panel>"
  // The token of a load that is over names only what the producer waits for.
  for _ in 0..<2 {
    let (root, _) = load_names(context, text)
    guard items_of(root, "Children") is [card, label, button] &&
      items_of(card, "Children") is [inner_label, inner_button] else {
      fail("other children")
    }
    assert_true(value_in(label, "Tag") == button)
    assert_true(value_in(inner_label, "Tag") == inner_button)
  }
}

///|
test "many producers that wait" {
  let count = 10_000
  let asks = (names : (Int32) -> String) => {
    let output = StringBuilder()
    for i in 0..<count {
      output.write_string("<Probe x:Name=\"n\{i}\" Ask=\"get \{names(i)}\"/>")
    }
    output.to_string()
  }
  let check = (text : String, runs : Int32) => {
    let trace = []
    ignore(load(ask_context(trace), text))
    assert_eq(trace.filter(entry => entry.has_prefix("run")).length(), runs)
    assert_eq(
      trace.filter(entry => entry.has_prefix("end n")).length(),
      count + 1,
    )
  }
  let last = "<Button x:Name=\"n\{count}\"/>"
  check("<Panel>\{asks(i => "n\{i + 1} n\{count}")}\{last}</Panel>", 2 * count)
  // In a circle they wait for the end of the document.
  check("<Panel>\{last}\{asks(i => "n\{(i + 1) % count}")}</Panel>", 2 * count)
}
