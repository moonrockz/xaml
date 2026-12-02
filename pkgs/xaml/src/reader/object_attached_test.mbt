// The object reader: the members in the attached member store of an object.

///|
fn grid_type() -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(ui, "Grid")
}

///|
/// `Button` with a store and `grid` with the attached members `Row`, an Int32, and `Note`, an object, added.
fn attached_context(
  grid~ : @schema.XamlTypeDefinition = grid_type(),
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  ignore(
    grid
    .add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      getter=stored_value("Row"),
      setter=store_value("Row"),
    )
    .add_attached_member(
      "Note",
      value_type=@schema.object_type,
      getter=stored_value("Note"),
      setter=store_value("Note"),
    ),
  )
  point_context(
    converter=point_converter(separator=" "),
    more=[
      saved_type(ui_type("Button"), [("Content", @schema.object_type)])
      |> with_store,
      saved_list(ui_type("ItemList")),
      saved_list(ui_type("Buttons")) |> with_store,
      grid,
      ..more,
    ],
  )
}

///|
test "attached member written" {
  let note = button()
  expect_saved(
    attached_context(),
    with_attached("Button", [("Row", Int(1)), ("Note", note)], values=[
      ("Content", note),
    ]),
    (
      #|Button
      #|  attached Grid.Note:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  attached Grid.Row:
      #|    "1"
      #|  Button.Content:
      #|    Button
      #|      directive x:Name:
      #|        "__ReferenceID0"
    ),
  )
}

///|
test "attached members of a collection" {
  let buttons = with_attached("Buttons", [("Row", Int(1))], items=[button()])
  expect_saved(
    attached_context(),
    buttons,
    (
      #|Buttons
      #|  attached Grid.Row:
      #|    "1"
      #|  directive x:_Items:
      #|    Button
    ),
  )
}

///|
test "attached container" {
  let context = attached_context(
    grid=grid_type()
      .add_attached_member(
        "Extras",
        value_type=ui_type("ItemList"),
        getter=stored_value("Extras"),
        setter=store_value("Extras"),
      )
      .add_attached_member(
        "Parts",
        value_type=ui_type("ItemList"),
        getter=stored_value("Parts"),
      ),
  )
  let list = () => ui_list("ItemList", [button()])
  expect_saved(
    context,
    with_attached("Button", [("Extras", list())]),
    (
      #|Button
      #|  attached Grid.Extras:
      #|    ItemList
      #|      directive x:_Items:
      #|        Button
    ),
  )
  assert_eq(
    show(object_nodes(context, with_attached("Button", [("Parts", list())]))),
    (
      #|Button
      #|  attached Grid.Parts:
      #|    get object
      #|      directive x:_Items:
      #|        Button
    ),
  )
  assert_eq(
    show(
      object_nodes(
        context,
        with_attached("Button", [("Parts", ui_list("ItemList", []))]),
      ),
    ),
    "Button",
  )
}

///|
test "attached event in the store" {
  let gestures = @schema.XamlTypeDefinition::new(ui, "Gestures").add_event_member(
    "Tap",
    adder=(_, _, _, _, _) => (),
    attached=true,
  )
  let context = saved_context([
    saved_type(ui_type("Button"), []) |> with_store,
    gestures,
    grid_type().add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      getter=stored_value("Row"),
      setter=store_value("Row"),
    ),
  ])
  let button = new_element(ui_type("Button"), attached=[
    (attached_name("Row"), Int(1)),
    (Attached(owner=ui_type("Gestures"), name="Tap"), String("handler")),
  ])
  assert_eq(
    show(object_nodes(context, button)),
    (
      #|Button
      #|  attached Grid.Row:
      #|    "1"
    ),
  )
}

///|
test "attached values that the rules leave out" {
  let context = attached_context(
    grid=grid_type()
      .add_attached_member(
        "Span",
        value_type=@schema.int32_type,
        getter=stored_value("Span"),
        setter=store_value("Span"),
        default_value=Int(0),
      )
      .add_attached_member(
        "Column",
        value_type=@schema.int32_type,
        getter=stored_value("Column"),
        setter=store_value("Column"),
        should_serialize=_ => false,
      )
      .add_attached_member(
        "Cache",
        value_type=@schema.int32_type,
        getter=stored_value("Cache"),
      )
      .add_attached_member(
        "Secret",
        value_type=@schema.int32_type,
        getter=stored_value("Secret"),
        setter=store_value("Secret"),
        visibility=Hidden,
      ),
  )
  let button = with_attached("Button", [
    ("Span", Int(0)),
    ("Column", Int(2)),
    ("Cache", Int(1)),
    ("Secret", Int(1)),
  ])
  assert_eq(show(object_nodes(context, button)), "Button")
}

///|
/// `Grid.Span` with the default 0 and a getter that gives `got`.
fn span_context(
  got : Int32,
  saved? : @schema.SaveReader,
) -> @schema.SchemaContext raise {
  attached_context(
    grid=grid_type().add_attached_member(
      "Span",
      value_type=@schema.int32_type,
      getter=_ => Int(got),
      setter=store_value("Span"),
      default_value=Int(0),
      save_reader?=saved,
    ),
  )
}

///|
test "attached store value and getter differ" {
  let button = with_attached("Button", [("Span", Int(1))])
  let with_span = (text : String) => {
    "Button\n  attached Grid.Span:\n    \"\{text}\""
  }
  assert_eq(show(object_nodes(span_context(2), button)), with_span("1"))
  assert_eq(show(object_nodes(span_context(0), button)), "Button")
  // A save reader comes before both.
  assert_eq(
    show(object_nodes(span_context(0, saved=_ => Some(Int(3))), button)),
    with_span("3"),
  )
  assert_eq(
    show(object_nodes(span_context(2, saved=_ => None), button)),
    "Button",
  )
  assert_eq(
    show(object_nodes(span_context(2, saved=_ => Some(Int(0))), button)),
    "Button",
  )
}

///|
test "unknown attached member" {
  let context = attached_context()
  expect_unsaved(context, with_attached("Button", [("Span", Int(1))]), [
    "Grid.Span", "there is no attachable member of that name",
  ])
  let other = new_element(ui_type("Button"), attached=[
    (Attached(owner=ui_type("Missing"), name="Span"), Int(1)),
  ])
  expect_unsaved(context, other, [
    "Missing.Span", "there is no attachable member of that name",
  ])
}

///|
test "failing attached member store" {
  let button = saved_type(ui_type("Button"), []).attached_member_store(_ => {
    raise @schema.ValueError("no store")
  })
  expect_unsaved(saved_context([button]), ui_element("Button", []), [
    "Button", "no store",
  ])
}

///|
/// A `Point` with `Grid.Row` 1, whose type has a store and a converter to text.
fn point_with_row() -> @nodes.XamlValue {
  with_attached("Point", [("Row", Int(1))], values=[
    ("X", Double(1.0)),
    ("Y", Double(2.0)),
  ])
}

///|
/// `Probe` and `Places` as in `point_context`, with a `Point` that has a store.
fn stored_point_context() -> @schema.SchemaContext raise {
  saved_context([
    saved_type(
      point_type(),
      [("X", @schema.double_type), ("Y", @schema.double_type)],
      type_converter=point_converter(separator=" "),
    )
    |> with_store,
    saved_type(ui_type("Probe"), [
      ("Origin", point_type()),
      ("Tag", @schema.object_type),
    ]),
    saved_dictionary(ui_type("Places"), key=point_type()),
    grid_type()
    .add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      getter=stored_value("Row"),
      setter=store_value("Row"),
    )
    .add_attached_member(
      "Extra",
      value_type=@schema.object_type,
      getter=stored_value("Extra"),
      setter=store_value("Extra"),
    ),
  ])
}

///|
test "object with text that its attached members have" {
  let context = stored_point_context()
  let extra = (value : @nodes.XamlValue, other : @nodes.XamlValue) => {
    element(value).attached.push((attached_name("Extra"), other))
  }
  let expect_failure = (value : @nodes.XamlValue) => {
    expect_unsaved(context, probe("Tag", value), ["Point", "itself"])
  }
  let own = point(1.0, 2.0)
  extra(own, own)
  expect_failure(own)
  let (first, second) = (point(1.0, 2.0), point(3.0, 4.0))
  extra(first, second)
  extra(second, @nodes.XamlValue::list([Int(1), first]))
  expect_failure(first)
  // An object between them has a name.
  let outer = point(1.0, 2.0)
  let holder = probe("Tag", outer)
  extra(outer, holder)
  expect_saved_for_text(
    context,
    holder,
    (
      #|Probe
      #|  directive x:Name:
      #|    "__ReferenceID0"
      #|  Probe.Tag:
      #|    Point
      #|      attached Grid.Extra:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
      #|      directive x:_Initialization:
      #|        "1 2"
    ),
  )
  // The same object in two places is written twice.
  let shared = point(1.0, 2.0)
  let twice = point(3.0, 4.0)
  extra(twice, @nodes.XamlValue::list([shared, shared]))
  assert_true(
    @reader.XamlObjectReader::new(probe("Tag", twice), context)
    .diagnostics()
    .is_empty(),
  )
}

///|
test "attached member on a converted value" {
  let context = stored_point_context()
  expect_unsaved(context, probe("Origin", point_with_row()), [
    "Probe.Origin", "Grid.Row",
  ])
  expect_unsaved(
    context,
    ui_dictionary("Places", [(point_with_row(), Int(1))]),
    ["x:Key", "Point", "Grid.Row"],
  )
}

///|
test "attached member on an object with text" {
  let context = stored_point_context()
  expect_saved_for_text(
    context,
    probe("Tag", point_with_row()),
    (
      #|Probe
      #|  Probe.Tag:
      #|    Point
      #|      attached Grid.Row:
      #|        "1"
      #|      directive x:_Initialization:
      #|        "1 2"
    ),
  )
}

///|
test "text before an attached member" {
  expect_saved(
    stored_point_context(),
    probe("Tag", point_with_row()),
    (
      #|Probe
      #|  Probe.Tag:
      #|    Point
      #|      directive x:_Initialization:
      #|        "1 2"
      #|      attached Grid.Row:
      #|        "1"
    ),
    settings=construction_first,
  )
}
