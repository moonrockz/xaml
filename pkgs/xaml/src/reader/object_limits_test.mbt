// The object reader: graphs of 100,000 objects, deep and wide.

///|
let many : Int32 = 100_000

///|
/// Read `value` to the end and check the number of start objects and get objects of `type_` and of references.
fn expect_objects(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  type_ : String,
  objects : Int32,
  references : Int32,
) -> Unit raise {
  let reader = @reader.XamlObjectReader::new(value, context)
  assert_eq(reader.diagnostics().iter().map(d => d.message).collect(), [])
  let mut depth = 0
  let mut found = 0
  let mut found_references = 0
  while reader.read() {
    match reader.node() {
      Some(StartObject(name)) => {
        depth += 1
        if name == ui_type(type_) {
          found += 1
        }
        if name == @schema.reference_type {
          found_references += 1
        }
      }
      Some(GetObject) => depth += 1
      Some(EndObject) => depth -= 1
      _ => ()
    }
  }
  assert_eq((depth, found, found_references), (0, objects, references))
}

///|
/// `many` objects, each held by the previous one through `hold`.
fn chain(
  first : @nodes.XamlValue,
  hold : (@nodes.XamlValue) -> @nodes.XamlValue,
) -> @nodes.XamlValue {
  for _ in 1..<many; value = first {
    continue hold(value)
  } nobreak {
    value
  }
}

///|
test "deep members" {
  let value = chain(label(), inner => ui_element("Label", [("Child", inner)]))
  expect_objects(named_context(), value, "Label", many, 0)
}

///|
test "deep members that refer to their parents" {
  let root = label()
  for _ in 1..<many; parent = root {
    let child = ui_element("Label", [("Tag", parent)])
    element(parent).values["Child"] = child
    continue child
  }
  expect_objects(named_context(), root, "Label", many, many - 1)
}

///|
test "deep collections" {
  let value = chain(ui_list("ButtonList", []), inner => {
    ui_list("ButtonList", [inner])
  })
  expect_objects(named_context(), value, "ButtonList", many, 0)
}

///|
test "deep dictionary values and keys" {
  let context = saved_context([saved_dictionary(ui_type("Lookup"))])
  let values = chain(ui_dictionary("Lookup", []), inner => {
    ui_dictionary("Lookup", [(Int(1), inner)])
  })
  expect_objects(context, values, "Lookup", many, 0)
  let keys = chain(ui_dictionary("Lookup", []), inner => {
    ui_dictionary("Lookup", [(inner, Int(1))])
  })
  expect_objects(context, keys, "Lookup", many, 0)
}

///|
test "deep constructor arguments" {
  let pairs = chain(ui_element("Pair", []), inner => {
    ui_element("Pair", [("Value", inner)])
  })
  expect_objects(constructed_context(), pairs, "Pair", many, 0)
  // Positional parameters, and a label at the end, with which each attempt at them fails.
  let context = wrap_context()
  for last in [@nodes.XamlValue::String("a"), label()] {
    let value = chain(wrap(last), inner => wrap(inner))
    expect_objects(context, value, "WrapExtension", many, 0)
  }
}

///|
test "deep lists" {
  let value = chain(@nodes.XamlValue::list([]), inner => {
    @nodes.XamlValue::list([inner])
  })
  let reader = @reader.XamlObjectReader::new(value, named_context())
  assert_true(reader.diagnostics().is_empty())
}

///|
test "deep name scopes" {
  let value = chain(ui_element("Card", []), inner => {
    ui_element("Card", [("Child", inner), ("Name", String("a"))])
  })
  expect_objects(named_context(), panel_of([value]), "Card", many, 0)
}

///|
test "wide collection" {
  let items = Array::makei(many, _ => label())
  expect_objects(
    named_context(),
    ui_list("ButtonList", items),
    "Label",
    many,
    0,
  )
  // Every second item refers to the one before.
  let items = Array::makei(many, i => items[i / 2])
  expect_objects(
    named_context(),
    ui_list("ButtonList", items),
    "Label",
    many / 2,
    many / 2,
  )
}
