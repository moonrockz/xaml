// References by name, and when the objects that wait for them end. The traces of objects that wait for each
// other were compared with System.Xaml on .NET 10.

///|
/// The types of `names_context` and `Wrapper`, whose constructor takes a value, `local:WrapExtension` and
/// `local:HoldExtension`, which give their argument and their `Item`, and `local:Early`, which is usable during
/// initialization, and what `more` adds.
fn reference_context(
  trace : Array[String],
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let argument = [@schema.XamlParameter::new("value", @schema.object_type)]
  let hold = local_type("HoldExtension")
  names_context(
    trace,
    more=[
      @schema.XamlTypeDefinition::new(
        "urn:ui",
        "Wrapper",
        content_property="Content",
      )
      .object_key(element_key)
      .add_member("Content", value_type=@schema.object_type, setter=(
        target,
        value,
      ) => element_of(target).values["Content"] = value)
      .add_constructor(argument, (_, arguments) => {
        trace.push("wrap \{who(arguments[0])}")
        let made = new_element(ui("Wrapper"), trace)
        loaded(made).values["value"] = arguments[0]
        made
      }),
      recorded_extension(trace, "WrapExtension", [
        ("value", @schema.object_type),
      ]),
      @schema.XamlTypeDefinition::new("urn:local", "HoldExtension")
      .object_key(element_key)
      .add_member("Item", value_type=@schema.object_type, setter=(target, value) => {
        trace.push("hold \{who(value)}")
        element_of(target).values["Item"] = value
      })
      .add_constructor([], (_, _) => new_element(hold, trace))
      .initialization(begin=_ => (), end=_ => trace.push("end hold"))
      .markup_extension((target, _) => {
        let item = element_of(target).values.get("Item").unwrap_or(Null)
        trace.push("provide \{who(item)}")
        item
      }),
      node_type(trace, local_type("Early")).usable_during_initialization(true),
      ..more,
    ],
  )
}

///|
/// The root and the record of loading `text`, without the names that are set and without the root.
fn load_references(text : String) -> (@nodes.XamlValue, Array[String]) raise {
  let trace = []
  let (root, _) = load_names(reference_context(trace), text)
  let entries = trace
    .iter()
    .filter(entry => {
      !entry.contains(".Name = ") &&
      !entry.has_prefix("register") &&
      !entry.has_prefix("begin")
    })
    .collect()
  (root, entries)
}

///|
/// Check the record of `load_references`.
fn expect_references(text : String, expected : Array[String]) -> Unit raise {
  let (_, entries) = load_references(text)
  if entries != expected {
    fail(
      "\{text}\n  gives \{entries.join("; ")}\n  and not \{expected.join("; ")}",
    )
  }
}

///|
/// Check that loading `text` fails for a reason with every text of `names`, at the text `covers`, and that
/// `absent` is in no entry of the record.
fn expect_reference_error(
  text : String,
  names : Array[String],
  covers : String,
  absent? : String,
) -> Unit raise {
  let trace = []
  expect_load_error(reference_context(trace), text, names, covers)
  if absent is Some(absent) {
    for entry in trace {
      if entry.contains(absent) {
        fail("\{entry} in \{text}")
      }
    }
  }
}

///|
test "backward references" {
  let (root, entries) = load_references(
    "<Panel><Button x:Name=\"ok\"/><Label Target=\"{x:Reference ok}\"/><Label Target=\"{x:Reference Name=ok}\"/><Label><Label.Target><x:Reference Name=\"ok\"/></Label.Target></Label></Panel>",
  )
  let children = items_of(root, "Children")
  for label in children[1:] {
    assert_true(value_in(label, "Target") == children[0])
  }
  assert_eq(entries, [
    "end ok", "set Label.Target = ok", "end Label", "set Label.Target = ok", "end Label",
    "set Label.Target = ok", "end Label", "end Panel",
  ])
}

///|
test "references to values" {
  let (root, _) = load_references(
    "<Panel><Panel.Tags><x:Int32 x:Name=\"n\">5</x:Int32></Panel.Tags><Label Target=\"{x:Reference n}\"/></Panel>",
  )
  guard items_of(root, "Children") is [label] else { fail("no child") }
  assert_true(value_in(label, "Target") == Int(5))
}

///|
test "a reference to a markup extension" {
  let (root, _) = load_references(
    "<Panel><Label><Label.Tag><x:Array x:Name=\"items\" Type=\"x:String\"/></Label.Tag></Label><Label Tag=\"{x:Reference items}\"/></Panel>",
  )
  guard items_of(root, "Children") is [first, second] else { fail("no child") }
  assert_eq(who(value_in(first, "Tag")), "[]")
  assert_eq(shown(value_in(second, "Tag")), "ArrayExtension")
}

///|
test "references without a name" {
  for reference in ["{x:Reference}", "{x:Reference Name=''}"] {
    expect_reference_error(
      "<Label Target=\"\{reference}\"/>",
      ["Reference", "Name"],
      "{x:Reference",
    )
  }
}

///|
test "a reference to an ancestor" {
  let (root, entries) = load_references(
    "<Panel x:Name=\"root\"><Label x:Name=\"child\" Target=\"{x:Reference root}\"/></Panel>",
  )
  guard items_of(root, "Children") is [label] else { fail("no child") }
  assert_true(value_in(label, "Target") == root)
  assert_eq(entries, ["set child.Target = root", "end root", "end child"])
}

///|
test "references in a circle" {
  expect_references(
    "<Panel><Label x:Name=\"me\" Target=\"{x:Reference me}\"/></Panel>",
    ["set me.Target = me", "end me", "end Panel"],
  )
  expect_references(
    "<Panel><Label x:Name=\"a\" Target=\"{x:Reference b}\"/><Label x:Name=\"b\" Target=\"{x:Reference a}\"/></Panel>",
    ["set a.Target = b", "set b.Target = a", "end b", "end a", "end Panel"],
  )
  expect_references(
    "<Panel x:Name=\"r\"><Label x:Name=\"a\" Target=\"{x:Reference r}\"/><Label x:Name=\"b\" Target=\"{x:Reference a}\"/><Label x:Name=\"c\" Target=\"{x:Reference c}\"/></Panel>",
    [
      "set a.Target = r", "set b.Target = a", "set c.Target = c", "end c", "end b",
      "end r", "end a",
    ],
  )
}

///|
test "forward references" {
  let (root, entries) = load_references(
    "<Panel><Label x:Name=\"a\" Target=\"{x:Reference ok}\"/><Button x:Name=\"ok\" Tag=\"OK\"/></Panel>",
  )
  let children = items_of(root, "Children")
  assert_true(value_in(children[0], "Target") == children[1])
  assert_eq(entries, [
    "set ok.Tag = OK", "end ok", "set a.Target = ok", "end a", "end Panel",
  ])
}

///|
test "a reference in its own scope chain" {
  let card = "<local:Card><Label Target=\"{x:Reference ok}\"/></local:Card>"
  expect_reference_error(
    "<Panel>\{card}<local:Card><Button x:Name=\"ok\"/></local:Card></Panel>",
    ["ok"],
    "{x:Reference",
  )
  // An enclosing scope can have the name, before and after the reference.
  let (root, _) = load_references(
    "<Panel>\{card}<Button x:Name=\"ok\"/>\{card}</Panel>",
  )
  let children = items_of(root, "Children")
  for card in [children[0], children[2]] {
    guard items_of(card, "Children") is [label] else { fail("no label") }
    assert_true(value_in(label, "Target") == children[1])
  }
}

///|
test "an inner name hides a complete outer one" {
  expect_references(
    "<Panel><Label x:Name=\"a\"/><local:Card x:Name=\"card\"><Panel x:Name=\"a\"><Button x:Name=\"b\" Tag=\"{x:Reference a}\"/></Panel></local:Card></Panel>",
    ["end a", "set b.Tag = a", "end a", "end b", "end card", "end Panel"],
  )
  // The name comes after the reference.
  let (root, _) = load_references(
    "<Panel><local:Card><Label Tag=\"{x:Reference a}\"/><Button x:Name=\"a\"/></local:Card><Window x:Name=\"a\"/></Panel>",
  )
  guard items_of(items_of(root, "Children")[0], "Children") is [label, button] else {
    fail("no label")
  }
  assert_true(value_in(label, "Tag") == button)
}

///|
test "a reference to the scope object around it" {
  expect_references(
    "<Panel><local:Card x:Name=\"card\"><Label x:Name=\"child\" Target=\"{x:Reference card}\"/></local:Card></Panel>",
    ["set child.Target = card", "end card", "end child", "end Panel"],
  )
  // The name of the card comes after its content.
  expect_references(
    "<Panel><local:Card><Label x:Name=\"in\" Target=\"{x:Reference card}\"/><local:Card.Name>card</local:Card.Name></local:Card></Panel>",
    ["set in.Target = card", "end card", "end in", "end Panel"],
  )
}

///|
test "a fix-up comes before the next sibling" {
  let trace = []
  ignore(
    load(
      reference_context(trace),
      "<Panel><Label x:Name=\"a\" Target=\"{x:Reference b}\"/><Label x:Name=\"b\"/><Label x:Name=\"c\"/></Panel>",
    ),
  )
  assert_eq(
    trace.iter().filter(entry => !entry.contains(".Name = ")).collect(),
    [
      "begin Panel", "begin Label", "begin Label", "end b", "set a.Target = b", "end a",
      "begin Label", "end c", "end Panel",
    ],
  )
}

///|
test "a chain of references" {
  expect_references(
    "<Panel><Label x:Name=\"a\" Target=\"{x:Reference b}\"/><Label x:Name=\"b\" Target=\"{x:Reference c}\"/><Label x:Name=\"c\"/><Label x:Name=\"d\"/></Panel>",
    [
      "end c", "set b.Target = c", "end b", "set a.Target = b", "end a", "end d",
      "end Panel",
    ],
  )
}

///|
test "objects that complete each other, in order" {
  expect_references(
    "<Panel><Panel x:Name=\"p\"><Label x:Name=\"q\" Target=\"{x:Reference z}\"/></Panel><Label x:Name=\"r\" Target=\"{x:Reference z}\"/><Label x:Name=\"s\" Target=\"{x:Reference q}\"/><Label x:Name=\"t\" Target=\"{x:Reference p}\"/><Label x:Name=\"z\"/></Panel>",
    [
      "end z", "set q.Target = z", "end q", "set r.Target = z", "end r", "set s.Target = q",
      "end s", "end p", "set t.Target = p", "end t", "end Panel",
    ],
  )
}

///|
test "an end waits for the references of descendants" {
  expect_references(
    "<Panel><Panel x:Name=\"p\"><Panel x:Name=\"q\"><Panel.Content><Label x:Name=\"r\" Target=\"{x:Reference z}\"/></Panel.Content></Panel></Panel><Button x:Name=\"z\"/></Panel>",
    ["end z", "set r.Target = z", "end r", "end q", "end p", "end Panel"],
  )
}

///|
test "an early object waits at its end" {
  expect_references(
    "<Panel><Panel x:Name=\"o\"><Panel.Target><local:Early x:Name=\"u\"><Label x:Name=\"in\" Target=\"{x:Reference z}\"/></local:Early></Panel.Target></Panel><Button x:Name=\"z\"/></Panel>",
    [
      "set o.Target = Early", "end z", "set in.Target = z", "end in", "end u", "end o",
      "end Panel",
    ],
  )
  // A queue of its collection delays also its add.
  expect_references(
    "<Panel><Panel.Tags><x:Reference Name=\"z\"/><local:Early x:Name=\"u\"/></Panel.Tags><Button x:Name=\"z\"/></Panel>",
    ["end u", "end z", "add z", "add u", "end Panel"],
  )
}

///|
test "forward references as items" {
  let (root, entries) = load_references(
    "<Panel><Panel.Tags><x:String>a</x:String><x:Reference Name=\"ok\"/><x:String>b</x:String></Panel.Tags><Button x:Name=\"ok\"/></Panel>",
  )
  assert_eq(items_of(root, "Tags").map(who), ["a", "ok", "b"])
  assert_eq(entries, ["add a", "end ok", "add ok", "add b", "end Panel"])
  // The items end before their adds.
  expect_references(
    "<Panel><Panel x:Name=\"p\"><Panel.Tags><Label x:Name=\"i\" Target=\"{x:Reference z}\"/><Label x:Name=\"j\"/></Panel.Tags></Panel><Button x:Name=\"z\"/></Panel>",
    [
      "end j", "end z", "set i.Target = z", "end i", "add i", "add j", "end p", "end Panel",
    ],
  )
  // The name is in the same collection.
  expect_references(
    "<Panel><Panel.Tags><x:Reference Name=\"z\"/><Button x:Name=\"z\"/></Panel.Tags></Panel>",
    ["end z", "add z", "add z", "end Panel"],
  )
}

///|
test "a collection that two members give" {
  let trace = []
  let shared = new_element(local_type("Tags"), trace)
  let both : @schema.MemberGetter = _ => shared
  let context = names_context(trace, more=[
    recorded_type([], ui("Pair"))
    .add_member("A", value_type=local_type("Tags"), getter=both)
    .add_member("B", value_type=local_type("Tags"), getter=both)
    .initialization(begin=_ => (), end=_ => trace.push("end pair")),
  ])
  let name = "<Button x:Name=\"z\"/>"
  for
    entry in [
      // The second member queues behind the first one, also when its own items are there.
      (
        "<Pair><Pair.A><x:Reference Name=\"z\"/></Pair.A><Pair.B><x:String>b</x:String></Pair.B></Pair>\{name}",
        ["end z", "add z", "add b", "end pair"],
      ),
      (
        "<Pair><Pair.A><x:String>a</x:String><x:Reference Name=\"z\"/></Pair.A></Pair><Pair><Pair.B><x:String>b</x:String></Pair.B></Pair>\{name}",
        ["add a", "end z", "add z", "add b", "end pair", "end pair"],
      ),
      // The queue ends while the second member is open.
      (
        "<Pair><Pair.A><x:Reference Name=\"z\"/></Pair.A><Pair.B><x:String>b</x:String>\{name}<x:String>c</x:String></Pair.B></Pair>",
        ["end z", "add z", "add b", "add z", "add c", "end pair"],
      ),
      // The second member is in an item of the first one.
      (
        "<Pair><Pair.A><x:Reference Name=\"z\"/><Pair><Pair.B><x:String>b</x:String></Pair.B></Pair></Pair.A></Pair>\{name}",
        ["end pair", "end z", "add z", "add b", "add Pair", "end pair"],
      ),
    ] {
    trace.clear()
    ignore(load(context, "<Panel>\{entry.0}</Panel>"))
    assert_eq(
      trace
      .iter()
      .filter(line => {
        line.has_prefix("add") || line == "end z" || line == "end pair"
      })
      .collect(),
      entry.1,
    )
  }
}

///|
test "dictionary entries with forward references" {
  let after = "<x:String x:Key=\"b\">b</x:String></Panel.Resources><Button x:Name=\"later\"/></Panel>"
  for
    entry in [
      (
        "<x:Reference x:Key=\"a\" Name=\"later\"/>",
        ["end later", "add a: later"],
      ),
      (
        "<Label x:Name=\"i\" x:Key=\"{x:Reference later}\"/>",
        ["end i", "end later", "add later: i"],
      ),
      (
        "<Label x:Name=\"i\"><x:Key><x:Reference Name=\"later\"/></x:Key></Label>",
        ["end i", "end later", "add later: i"],
      ),
      // A key that has the reference in it, as an object and as an extension.
      (
        "<Label x:Name=\"i\"><x:Key><Label x:Name=\"k\" Target=\"{x:Reference later}\"/></x:Key></Label>",
        ["end later", "set k.Target = later", "end k", "end i", "add k: i"],
      ),
      (
        "<Label x:Name=\"i\"><x:Key><x:Array Type=\"x:Object\"><x:Reference Name=\"later\"/></x:Array></x:Key></Label>",
        ["end i", "end later", "add [later]: i"],
      ),
    ] {
    expect_references(
      "<Panel><Panel.Resources>\{entry.0}\{after}",
      [..entry.1, "add b: b", "end Panel"],
    )
  }
}

///|
test "an implicit key that waits" {
  let trace = []
  let tagged = recorded_type([], local_type("Tagged"), members=[
    ("Ref", @schema.object_type),
  ]).aliased_member(Key, "Ref")
  let context = names_context(trace, more=[
    tagged,
    @schema.XamlTypeDefinition::new("urn:local", "Keys").add_static_member(
      "One",
      value=new_element(local_type("Tagged"), []),
    ),
  ])
  let (root, _) = load_names(
    context, "<Panel><Panel.Resources><local:Tagged Ref=\"{x:Reference later}\"/><x:String x:Key=\"b\">b</x:String></Panel.Resources><Button x:Name=\"later\"/></Panel>",
  )
  assert_eq(trace.iter().filter(line => line.has_prefix("add")).collect(), [
    "add later: Tagged", "add b: b",
  ])
  ignore(root)
  // A value that an extension or a reference gives has its own key.
  trace.clear()
  ignore(
    load(
      context, "<Panel><Panel.Tags><local:Tagged x:Name=\"t\" Ref=\"k\"/></Panel.Tags><Panel.Resources><x:Reference Name=\"t\"/><x:Reference Name=\"u\"/></Panel.Resources><local:Tagged x:Name=\"u\" Ref=\"l\"/></Panel>",
    ),
  )
  assert_eq(trace.iter().filter(line => line.has_prefix("add")).collect(), [
    "add Tagged", "add k: Tagged", "add l: Tagged",
  ])
}

///|
test "keys that no dictionary uses" {
  expect_references(
    "<Panel><Panel.Content><Label x:Name=\"a\" x:Key=\"{x:Reference z}\"/></Panel.Content><Button x:Name=\"z\"/></Panel>",
    ["end a", "end z", "end Panel"],
  )
  expect_references("<Label x:Key=\"{x:Reference z}\"/>", ["end Label"])
  expect_reference_error(
    "<Panel><Label x:Key=\"{x:Reference z}\"/></Panel>",
    ["z"],
    "{x:Reference",
  )
}

///|
test "extensions that wait for references" {
  let (root, entries) = load_references(
    "<Panel><Label x:Name=\"a\"><Label.Tag><x:Array Type=\"x:Object\"><x:Reference Name=\"ok\"/><x:String>s</x:String></x:Array></Label.Tag></Label><Button x:Name=\"ok\"/></Panel>",
  )
  guard items_of(root, "Children") is [label, _] else { fail("no child") }
  assert_eq(who(value_in(label, "Tag")), "[ok, s]")
  assert_eq(entries, ["end ok", "set a.Tag = [ok, s]", "end a", "end Panel"])
  // The end callback comes before the value, which an item and a key wait for as well.
  let hold = "{local:Hold Item={x:Reference z}}"
  expect_references(
    "<Panel><Label x:Name=\"a\" Tag=\"\{hold}\"/><Button x:Name=\"z\"/></Panel>",
    [
      "end z", "hold z", "end hold", "provide z", "set a.Tag = z", "end a", "end Panel",
    ],
  )
  expect_references(
    "<Panel><Panel.Tags><local:HoldExtension Item=\"{x:Reference z}\"/><x:String>b</x:String></Panel.Tags><Button x:Name=\"z\"/></Panel>",
    ["end z", "hold z", "end hold", "provide z", "add z", "add b", "end Panel"],
  )
  expect_references(
    "<Panel><Panel.Resources><Label x:Name=\"i\" x:Key=\"\{hold}\"/></Panel.Resources><Button x:Name=\"z\"/></Panel>",
    [
      "end i", "end z", "hold z", "end hold", "provide z", "add z: i", "end Panel",
    ],
  )
}

///|
test "an extension at the root that waits" {
  let (root, _) = load_references(
    "<x:Array Type=\"x:Object\"><Label x:Name=\"a\" Target=\"{x:Reference b}\"/><Label x:Name=\"b\" Target=\"{x:Reference a}\"/></x:Array>",
  )
  assert_eq(who(root), "[a, b]")
  expect_reference_error(
    "<x:Reference Name=\"no\"/>",
    ["no"],
    "<x:Reference Name=\"no\"/>",
  )
}

///|
test "an extension that has its own name in it" {
  expect_references(
    "<Panel><Label x:Name=\"p\" Target=\"{local:Hold x:Name=h, Item={x:Reference h}}\"/></Panel>",
    [
      "hold HoldExtension", "end hold", "provide HoldExtension", "set p.Target = HoldExtension",
      "end p", "end Panel",
    ],
  )
  // The references name the extensions, and these are there before their values.
  expect_references(
    "<Panel><Label x:Name=\"p\" Target=\"{local:Hold x:Name=h, Item={x:Reference g}}\"/><Label x:Name=\"q\" Target=\"{local:Hold x:Name=g, Item={x:Reference h}}\"/></Panel>",
    [
      "hold HoldExtension", "hold HoldExtension", "end hold", "end hold", "provide HoldExtension",
      "set p.Target = HoldExtension", "end p", "provide HoldExtension", "set q.Target = HoldExtension",
      "end q", "end Panel",
    ],
  )
}

///|
test "a name that a reference gives" {
  // The alias member takes the text `nm` of the object `s`.
  let named = "<Panel.Tags><x:String x:Name=\"s\">nm</x:String></Panel.Tags>"
  let (root, _) = load_references(
    "<Panel>\{named}<Label Name=\"{x:Reference s}\"/><Label Target=\"{x:Reference nm}\"/></Panel>",
  )
  let children = items_of(root, "Children")
  assert_true(value_in(children[1], "Target") == children[0])
  // A member that waits for the name does not register it.
  let (root, _) = load_references(
    "<Panel><Label Name=\"{x:Reference s}\"/><Panel>\{named}</Panel></Panel>",
  )
  assert_eq(items_of(root, "Children").map(who), ["nm", "Panel"])
  expect_reference_error(
    "<Panel><Label Name=\"{x:Reference s}\"/><Panel>\{named}</Panel><Label Target=\"{x:Reference nm}\"/></Panel>",
    ["nm"],
    "{x:Reference",
  )
  // The name of a reference can be a reference, which then gives another one.
  expect_references(
    "<Panel><Label x:Name=\"p\"><Label.Target><x:Reference><x:Reference.Name><x:Reference Name=\"s\"/></x:Reference.Name></x:Reference></Label.Target></Label><Panel>\{named}</Panel><Label x:Name=\"nm\"/></Panel>",
    ["add nm", "end Panel", "end nm", "set p.Target = nm", "end p", "end Panel"],
  )
}

///|
test "values of extensions in a circle" {
  let array = (name : String) => {
    "<Label.Tag><x:Array Type=\"x:Object\"><x:Reference Name=\"\{name}\"/></x:Array></Label.Tag>"
  }
  let first = "<x:Array Type=\"x:Object\">"
  expect_reference_error(
    "<Panel><Label x:Name=\"a\">\{array("b")}</Label><Label x:Name=\"b\">\{array("a")}</Label></Panel>",
    ["ArrayExtension", "cycle"],
    first,
    absent=".Tag",
  )
  for
    text in [
      "<Panel x:Name=\"a\"><Label>\{array("a")}</Label></Panel>",
      "<Panel><Label x:Name=\"a\">\{array("a")}</Label></Panel>",
      "<Panel><Label x:Name=\"a\">\{array("b")}</Label><Label x:Name=\"b\" Target=\"{x:Reference a}\"/></Panel>",
    ] {
    expect_reference_error(
      text,
      ["ArrayExtension", "cycle"],
      first,
      absent=".Tag",
    )
  }
  // An array beside a circle of references only waits for it.
  expect_references(
    "<Panel><Label x:Name=\"p\">\{array("a")}</Label><Label x:Name=\"a\" Target=\"{x:Reference b}\"/><Label x:Name=\"b\" Target=\"{x:Reference a}\"/></Panel>",
    [
      "set a.Target = b", "set b.Target = a", "end b", "end a", "set p.Tag = [a]",
      "end p", "end Panel",
    ],
  )
}

///|
test "unresolved references" {
  expect_reference_error(
    "<Panel><Label Target=\"{x:Reference nobody}\"/></Panel>",
    ["nobody"],
    "{x:Reference",
    absent="end ",
  )
  let text = "<Panel x:Name=\"r\"><Label Target=\"{x:Reference r}\"/><Label Target=\"{x:Reference a}\"/><Label Target=\"{x:Reference r}\"/><Label Tag=\"{x:Reference b}\"/></Panel>"
  let source = document(text)
  let column = (name : String) => {
    source.find("{x:Reference \{name}").unwrap_or(0) + 1
  }
  let trace = []
  expect_load_error(
    reference_context(trace),
    text,
    ["a at line 1, column \{column("a")}", "b at line 1, column \{column("b")}"],
    "{x:Reference",
  )
  // Nothing is assigned after the first one.
  assert_eq(trace.iter().filter(entry => entry.contains("Target")).collect(), [
    "set Label.Target = r",
  ])
  assert_false(trace.iter().any(entry => entry.has_prefix("end")))
}

///|
test "unresolved references without spans" {
  let reference = (name : String) => {
    [
      object(ui("Label"), [
        prop(ui("Label"), "Target", [
          object(@schema.reference_type, [
            prop(@schema.reference_type, "Name", [text(name)]),
          ]),
        ]),
      ]),
    ]
  }
  let root = object(ui("Panel"), [
    directive("Name", [text("p")]),
    prop(ui("Panel"), "Content", reference("a")),
    prop(ui("Panel"), "Target", reference("b")),
  ])
  let writer = @writer.XamlObjectWriter::new(reference_context([]))
  let first = standard.length() + 7
  let reader = @nodes.NodeListReader::new([..standard, ..root])
  try @nodes.transfer(reader, writer) catch {
    InvalidNode(message~, index~, span~, ..) => {
      assert_eq(index, first)
      assert_true(span is None)
      assert_eq(
        message,
        "unresolved names: a at node \{first}, b at node \{first + 11}",
      )
    }
    error => raise error
  } noraise {
    _ => fail("no error")
  }
}

///|
test "references in a document without its end" {
  let label = (members : Array[Array[@nodes.XamlNode]]) => {
    object(ui("Label"), members)
  }
  let target = (name : String) => {
    prop(ui("Label"), "Target", [
      object(@schema.reference_type, [
        prop(@schema.reference_type, "Name", [text(name)]),
      ]),
    ])
  }
  for
    entry in [
      // `close` writes the end nodes, and the references that wait then stay open, as in System.Xaml.
      (label([directive("Name", [text("p")]), target("p")]), ["begin Label"]),
      (label([target("nobody")]), ["begin Label"]),
      (
        label([
          prop(ui("Label"), "Children", [
            [GetObject],
            [
              StartMember(
                Directive(
                  namespace_uri=@nodes.xaml_language_namespace,
                  name="_Items",
                ),
              ),
            ],
            label([target("b")]),
            label([directive("Name", [text("b")])]),
            [EndMember, EndObject],
          ]),
        ]),
        [
          "begin Label", "begin Label", "begin Label", "end b", "set Label.Target = b",
          "end Label", "end Label",
        ],
      ),
    ] {
    let trace = []
    let writer = @writer.XamlObjectWriter::new(reference_context(trace))
    for node in [..standard, ..entry.0[:entry.0.length() - 1]] {
      writer.write_node(node)
    }
    writer.close()
    assert_true(writer.result() is Some(_))
    assert_eq(
      trace
      .iter()
      .filter(line => !line.contains(".Name") && !line.has_prefix("register"))
      .collect(),
      entry.1,
    )
  }
}

///|
test "late errors name the reference" {
  let failing = recorded_type([], ui("Slot"))
    .add_member("Target", value_type=@schema.object_type, setter=(_, _) => {
      raise @schema.ValueError("full")
    })
    .add_member("Text", value_type=@schema.string_type, setter=(_, _) => ())
    .add_member("Items", value_type=local_type("Full"), getter=_ => {
      new_element(local_type("Full"), [])
    })
  let full = @schema.XamlTypeDefinition::new("urn:local", "Full")
    .object_key(element_key)
    .collection((_, _) => raise @schema.ValueError("full"))
  let context = names_context([], more=[failing, full])
  for
    entry in [
      ("<Slot Target=\"{x:Reference z}\"/>", "full", "{x:Reference"),
      ("<Slot Text=\"{x:Reference z}\"/>", "{urn:ui}Button", "{x:Reference"),
      (
        "<Slot><Slot.Items><x:Reference Name=\"z\"/></Slot.Items></Slot>", "full",
        "<x:Reference Name=\"z\"/>",
      ),
    ] {
    expect_load_error(
      context,
      "<Panel>\{entry.0}<Button x:Name=\"z\"/></Panel>",
      [entry.1],
      entry.2,
    )
  }
}

///|
test "forward references in directives" {
  let after = "<Label x:Name=\"later\"/></Panel>"
  let wrapper = (argument : String) => {
    "<Panel><Wrapper><x:Arguments>\{argument}</x:Arguments></Wrapper>\{after}"
  }
  for
    entry in [
      (
        wrapper("<x:Reference Name=\"later\"/>"),
        "x:Arguments",
        "<x:Reference Name=\"later\"/>",
      ),
      (
        wrapper("<Label Target=\"{x:Reference later}\"/>"),
        "x:Arguments",
        "{x:Reference",
      ),
      (
        wrapper("<local:Early Target=\"{x:Reference later}\"/>"),
        "x:Arguments",
        "{x:Reference",
      ),
      (
        wrapper(
          "<x:Array Type=\"x:Object\"><x:Reference Name=\"later\"/></x:Array>",
        ),
        "x:Arguments",
        "<x:Reference Name=\"later\"/>",
      ),
      (
        "<Panel><Label Tag=\"{local:Wrap {x:Reference later}}\"/>\{after}",
        "WrapExtension",
        "{x:Reference",
      ),
      (
        "<Panel><Label Tag=\"{local:Wrap {local:Hold Item={x:Reference later}}}\"/>\{after}",
        "WrapExtension",
        "{x:Reference",
      ),
      (
        "<Panel><Label x:FactoryMethod=\"{x:Reference later}\"/>\{after}",
        "x:FactoryMethod",
        "{x:Reference",
      ),
      (
        "<Panel><Label x:Name=\"{x:Reference later}\"/>\{after}",
        "x:Name",
        "{x:Reference",
      ),
    ] {
    let (text, directive, covers) = entry
    expect_reference_error(text, ["later", directive], covers)
  }
}

///|
test "backward references in directives" {
  let before = "<Panel><Label x:Name=\"early\"/>"
  let (root, _) = load_references(
    "\{before}<Wrapper><x:Arguments><x:Reference Name=\"early\"/></x:Arguments></Wrapper><Label Tag=\"{local:Wrap {x:Reference early}}\"/></Panel>",
  )
  let children = items_of(root, "Children")
  assert_true(value_in(children[1], "value") == children[0])
  assert_true(value_in(children[2], "Tag") == children[0])
}

///|
test "references in ignored directives" {
  let (root, _) = load_references(
    "<Panel><x:Code><x:Reference Name=\"nobody\"/></x:Code></Panel>",
  )
  assert_eq(who(root), "Panel")
}

///|
/// `names_context` with `local:At`, whose text is a name, for which its converter gives a token that is assigned directly.
fn text_reference_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let at = @schema.XamlTypeDefinition::new(
      "urn:local",
      "At",
      type_converter=@schema.TypeConverter::from_text((context, name) => {
        guard context is Some({ name_resolver: Some(resolver), .. }) else {
          fail("no resolver")
        }
        guard resolver.fixup_token([name], can_assign_directly=true)
          is Some(token) else {
          fail("no token")
        }
        Object(token)
      }),
    )
    .object_key(element_key)
    .initialization(begin=_ => trace.push("begin At"), end=_ => {
      trace.push("end At")
    })
  names_context(trace, more=[
    at,
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Row",
      value_type=@schema.object_type,
      setter=(_, _) => (),
    ),
  ])
}

///|
test "initialization text that refers to an object" {
  let trace = []
  let context = text_reference_context(trace)
  let (root, names) = load_names(
    context, "<Panel><Panel.Tag><local:At x:Name=\"at\">ok</local:At></Panel.Tag><local:At>ok</local:At><Button x:Name=\"ok\"/></Panel>",
  )
  // The named object comes in its place, and nothing is made that could have a name or an end callback.
  let children = items_of(root, "Children")
  assert_eq(children.map(who), ["ok", "ok"])
  assert_true(value_in(root, "Tag") == children[0])
  assert_true(names.find("at") is None)
  assert_true(names.find("ok") == Some(children[1]))
  assert_false(trace.any(entry => entry.contains("At")))
  // There is no object for a member.
  expect_load_error(
    context,
    "<Panel><local:At Grid.Row=\"1\">ok</local:At><Button x:Name=\"ok\"/></Panel>",
    ["Row", "At", "ok"],
    "Grid.Row=\"1\"",
  )
  expect_load_error(
    context,
    "<Panel><Panel.Tag><local:At x:Name=\"at\">at</local:At></Panel.Tag></Panel>",
    ["unresolved", "at"],
    "<local:At x:Name=\"at\">",
  )
}

///|
test "tokens that this release does not give" {
  // Reruns come with the rest of the service context.
  let ask = (names : Array[String], direct : Bool) => {
    recorded_type([], local_type("AskExtension")).markup_extension((_, context) => {
      guard context.name_resolver is Some(resolver) else { fail("no resolver") }
      assert_true(resolver.resolve("z") is None)
      match resolver.fixup_token(names, can_assign_directly=direct) {
        Some(token) => Object(token)
        None => Null
      }
    })
  }
  for entry in [(["z"], false, "directly"), (["z", "y"], true, "one name")] {
    expect_load_error(
      names_context([], more=[ask(entry.0, entry.1)]),
      "<Panel><Label Tag=\"{local:Ask}\"/><Label x:Name=\"z\"/></Panel>",
      ["AskExtension", entry.2],
      "{local:Ask",
    )
  }
  let (root, _) = load_names(
    names_context([], more=[ask(["z"], true)]),
    "<Panel><Label Tag=\"{local:Ask}\"/><Label x:Name=\"z\"/></Panel>",
  )
  let children = items_of(root, "Children")
  assert_true(value_in(children[0], "Tag") == children[1])
}

///|
/// Load a document with many references and check how many objects end, also with the stack of a deep document.
fn expect_many_ends(text : String, count : Int32) -> Unit raise {
  let trace = []
  let settings = @writer.LoadSettings::new(max_depth=1_000_000)
  ignore(load(reference_context(trace), text, settings~))
  let ends = trace.iter().filter(entry => entry.has_prefix("end ")).count()
  assert_eq(ends, count)
}

///|
test "many references" {
  let count = 20_000
  let labels = (target : (Int32) -> Int32) => {
    let output = StringBuilder()
    for i in 0..<count {
      output.write_string(
        "<Label x:Name=\"n\{i}\" Target=\"{x:Reference n\{target(i)}}\"/>",
      )
    }
    output.to_string()
  }
  let last = "<Label x:Name=\"n\{count}\"/>"
  // Each object waits for the next one.
  expect_many_ends("<Panel>\{labels(i => i + 1)}\{last}</Panel>", count + 2)
  // All objects wait for the last one.
  expect_many_ends("<Panel>\{labels(_ => count)}\{last}</Panel>", count + 2)
  // The objects wait for each other in a circle.
  expect_many_ends("<Panel>\{labels(i => (i + 1) % count)}</Panel>", count + 1)
}

///|
test "references in deep documents" {
  let levels = 20_000
  // Each object waits for the root, which waits for all of them.
  let panel = "<Panel Target=\"{x:Reference root}\">"
  expect_many_ends(
    "<Panel x:Name=\"root\">\{panel.repeat(levels)}\{"</Panel>".repeat(levels + 1)}",
    levels + 1,
  )
  // Each extension waits for the one in it.
  let hold = "<local:HoldExtension><local:HoldExtension.Item>"
  let close = "</local:HoldExtension.Item></local:HoldExtension>"
  expect_many_ends(
    "<Panel><Label><Label.Tag>\{hold.repeat(levels)}<x:Reference Name=\"z\"/>\{close.repeat(levels)}</Label.Tag></Label><Label x:Name=\"z\"/></Panel>",
    levels + 3,
  )
}
