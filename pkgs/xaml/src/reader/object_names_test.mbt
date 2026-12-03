// The object reader: shared objects, cycles, names and name scopes.

///|
/// `Panel` with the members of the scenarios and the getter-only collection `Children`, `Label` and `Node`, all with
/// the `x:Name` alias `Name`, the name scope `Card` with the same alias, and what `more` adds.
fn named_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let named = (name : String) => {
    saved_type(ui_type(name), [
      ("Name", @schema.string_type),
      ("Child", object),
      ("Content", object),
      ("Target", object),
      ("Tag", object),
      ("Next", object),
      ("Items", ui_type("ButtonList")),
    ]).aliased_member(Name, "Name")
  }
  saved_context(
    [
      named("Panel") |> with_container("Children", ui_type("ButtonList")),
      named("Label"),
      as_scope(named("Card")),
      saved_type(ui_type("Plain"), [("Tag", object), ("Child", object)]),
      saved_list(ui_type("ButtonList")),
      ..more,
    ],
  )
}

///|
/// A `Label`, with a `Name` if there is one.
fn label(name? : String) -> @nodes.XamlValue {
  match name {
    Some(name) => ui_element("Label", [("Name", String(name))])
    None => ui_element("Label", [])
  }
}

///|
/// A `Panel` with `items` in `Children`.
fn panel_of(items : Array[@nodes.XamlValue]) -> @nodes.XamlValue {
  ui_element("Panel", [("Children", ui_list("ButtonList", items))])
}

///|
test "one object in two places" {
  let shared = label()
  expect_saved(
    named_context(),
    ui_element("Panel", [("Tag", shared), ("Child", shared)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  Panel.Child:
      #|    Label
      #|      directive x:Name:
      #|        "__ReferenceID0"
    ),
  )
}

///|
/// The key of `Thickness` values, with their width.
let thickness_key : @nodes.ObjectKey[Double] = @nodes.ObjectKey::new(equal=(
  left,
  right,
) => left == right)

///|
test "generated name that an object has already" {
  let taken = label(name="__ReferenceID0")
  let shared = label()
  let context = named_context(more=[link_type()])
  // Before the object that needs a name.
  expect_saved(
    context,
    ui_element("Panel", [("Child", taken), ("Content", shared), ("Tag", shared)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID1"
      #|  Panel.Child:
      #|    Label
      #|      Label.Name:
      #|        "__ReferenceID0"
      #|  Panel.Content:
      #|    Label
      #|      directive x:Name:
      #|        "__ReferenceID1"
    ),
  )
  let expect_name = (items : Array[@nodes.XamlValue], text : String) => {
    let panel = panel_of(items)
    let nodes = object_nodes(context, panel)
    assert_true(nodes.contains(Value(String(text))))
    expect_loads(context, panel, nodes)
  }
  // After it.
  expect_name([shared, shared, taken], "__ReferenceID1")
  // In a name scope, where it would hide the other one.
  let card = ui_element("Card", [("Child", taken), ("Tag", shared)])
  expect_name([shared, card], "__ReferenceID1")
  let names = ["__ReferenceID2", "__ReferenceID0", "__ReferenceID1"]
  expect_name(
    [shared, shared, ..names.map(name => label(name~))],
    "__ReferenceID3",
  )
  // A converter has the name before the other object comes.
  let nodes = object_nodes(
    context,
    panel_of([ui_element("Link", [("To", shared)]), shared, taken]),
  )
  assert_true(nodes.contains(Value(String("to __ReferenceID1"))))
  assert_true(nodes.contains(Value(String("__ReferenceID1"))))
}

///|
test "equal values are not shared" {
  let name = ui_type("Thickness")
  let thickness = (width : Double) => {
    @nodes.XamlValue::Object(thickness_key.wrap(name, width))
  }
  let definition = @schema.XamlTypeDefinition::new(ui, "Thickness")
    .object_key(thickness_key)
    .add_constructor([], (_, _) => thickness(0.0))
    .add_member(
      "Width",
      value_type=@schema.double_type,
      getter=target => Double(thickness_key.unwrap(target).unwrap_or(0.0)),
      setter=(_, _) => (),
    )
  let value = thickness(2.0)
  expect_saved(
    named_context(more=[definition]),
    ui_element("Panel", [("Tag", value), ("Child", value)]),
    (
      #|Panel
      #|  Panel.Child:
      #|    Thickness
      #|      Thickness.Width:
      #|        "2"
      #|  Panel.Tag:
      #|    Thickness
      #|      Thickness.Width:
      #|        "2"
    ),
    // The setter of the value sets nothing.
    loads=false,
  )
}

///|
/// The type `Gauge`, whose converter writes its `Value` and reads it back.
fn gauge_type() -> @schema.XamlTypeDefinition {
  let name = ui_type("Gauge")
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, type_) => type_ == @schema.string_type,
    convert_from=(_, text) => new_element(name, values=[("Value", text)]),
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(_, value, _) => {
      element(value).values.get("Value").unwrap_or(Null)
    },
  )
  saved_type(name, [("Value", @schema.string_type)], type_converter=converter)
}

///|
test "object with text in two places" {
  let gauge = ui_element("Gauge", [("Value", String("8"))])
  let panel = ui_element("Panel", [("Tag", gauge), ("Child", gauge)])
  let nodes = object_nodes(named_context(more=[gauge_type()]), panel)
  assert_eq(
    show(nodes),
    (
      #|Panel
      #|  Panel.Child:
      #|    Gauge
      #|      directive x:_Initialization:
      #|        "8"
      #|  Panel.Tag:
      #|    Gauge
      #|      directive x:_Initialization:
      #|        "8"
    ),
  )
}

///|
test "markup extension in two places" {
  let definition = saved_type(ui_type("MarginExtension"), [
    ("Left", @schema.string_type),
  ]).markup_extension((_, _) => Null)
  let margin = ui_element("MarginExtension", [("Left", String("1"))])
  expect_saved(
    named_context(more=[definition]),
    ui_element("Panel", [("Tag", margin), ("Child", margin)]),
    (
      #|Panel
      #|  Panel.Child:
      #|    MarginExtension
      #|      directive x:Name:
      #|        "__ReferenceID0"
      #|      MarginExtension.Left:
      #|        "1"
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
    ),
    loads=false,
  )
}

///|
test "parent reference" {
  let first = ui_element("Label", [])
  let second = ui_element("Label", [("Next", first)])
  element(first).values["Next"] = second
  expect_saved(
    named_context(),
    first,
    (
      #|Label
      #|  directive x:Name:
      #|    "__ReferenceID0"
      #|  Label.Next:
      #|    Label
      #|      Label.Next:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
    ),
  )
}

///|
test "existing name reused" {
  let caption = label(name="caption")
  expect_saved(
    named_context(),
    ui_element("Panel", [("Tag", caption), ("Child", caption)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "caption"
      #|  Panel.Child:
      #|    Label
      #|      Label.Name:
      #|        "caption"
    ),
  )
}

///|
test "named scope object in two places" {
  let card = ui_element("Card", [("Name", String("card")), ("Tag", label())])
  expect_saved(
    named_context(),
    ui_element("Panel", [("Tag", card), ("Child", card)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "card"
      #|  Panel.Child:
      #|    Card
      #|      Card.Name:
      #|        "card"
      #|      Card.Tag:
      #|        Label
    ),
  )
}

///|
test "empty name treated as absent" {
  let shared = label(name="")
  let panel = ui_element("Panel", [("Tag", shared), ("Child", shared)])
  let expected =
    #|Panel
    #|  Panel.Tag:
    #|    x:Reference
    #|      directive x:_PositionalParameters:
    #|        "__ReferenceID0"
    #|  Panel.Child:
    #|    Label
    #|      directive x:Name:
    #|        "__ReferenceID0"
  expect_saved(named_context(), panel, expected)
  // An object that nothing refers to gets no name and does not write the empty one.
  assert_eq(show(object_nodes(named_context(), label(name=""))), "Label")
}

///|
test "non-text name" {
  let tagged = saved_type(ui_type("Tagged"), [("Id", @schema.int32_type)]).aliased_member(
    Name,
    "Id",
  )
  let shared = ui_element("Tagged", [("Id", Int(5))])
  expect_unsaved(
    named_context(more=[tagged]),
    ui_element("Panel", [("Tag", shared), ("Child", shared)]),
    ["Tagged.Id", "Int(5)", "must be a string"],
  )
}

///|
test "name of another type that converts to text" {
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, type_) => type_ == @schema.string_type,
    convert_from=(_, text) => text,
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(_, value, _) => String("id\{value_number(value)}"),
  )
  let tagged = saved_type(ui_type("Tagged"), [])
    .add_member(
      "Id",
      value_type=@schema.object_type,
      getter=kept_getter("Id"),
      setter=kept_setter("Id"),
      type_converter=converter,
    )
    .aliased_member(Name, "Id")
  let shared = ui_element("Tagged", [("Id", Int(5))])
  assert_eq(
    show(
      object_nodes(
        named_context(more=[tagged]),
        ui_element("Panel", [("Tag", shared), ("Child", shared)]),
      ),
    ),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "id5"
      #|  Panel.Child:
      #|    Tagged
      #|      Tagged.Id:
      #|        "id5"
    ),
  )
}

///|
fn value_number(value : @nodes.XamlValue) -> Int32 raise {
  guard value is Int(number) else { raise @schema.ValueError("no number") }
  number
}

///|
test "hidden name" {
  // Saving does not write the alias, so it is not the name.
  let shy = saved_type(ui_type("Shy"), [])
    .add_member(
      "Name",
      value_type=@schema.string_type,
      getter=kept_getter("Name"),
      setter=kept_setter("Name"),
      visibility=Hidden,
    )
    .aliased_member(Name, "Name")
  let shared = ui_element("Shy", [("Name", String("a"))])
  expect_saved(
    named_context(more=[shy]),
    ui_element("Panel", [("Tag", shared), ("Child", shared)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  Panel.Child:
      #|    Shy
      #|      directive x:Name:
      #|        "__ReferenceID0"
    ),
    loads=false,
  )
}

///|
test "order of a named object" {
  let button = ui_element("Plain", [])
  element(button).values["Tag"] = button
  element(button).values["Child"] = label()
  expect_saved(
    named_context(),
    button,
    (
      #|Plain
      #|  Plain.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  directive x:Name:
      #|    "__ReferenceID0"
      #|  Plain.Child:
      #|    Label
    ),
  )
}

///|
test "duplicate name in one scope" {
  expect_unsaved(
    named_context(),
    panel_of([label(name="a"), label(name="a")]),
    ["name a", "Children[1]", "Children[0]", "already registered in this scope"],
  )
}

///|
test "one name in two scopes" {
  let card = () => ui_element("Card", [("Child", label(name="a"))])
  expect_saved(
    named_context(),
    panel_of([card(), card()]),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Card
      #|          Card.Child:
      #|            Label
      #|              Label.Name:
      #|                "a"
      #|        Card
      #|          Card.Child:
      #|            Label
      #|              Label.Name:
      #|                "a"
    ),
  )
}

///|
test "object shared by sibling scopes" {
  let shared = label()
  let card = () => ui_element("Card", [("Child", shared), ("Tag", shared)])
  expect_saved(
    named_context(),
    panel_of([card(), card()]),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Card
      #|          Card.Tag:
      #|            x:Reference
      #|              directive x:_PositionalParameters:
      #|                "__ReferenceID0"
      #|          Card.Child:
      #|            Label
      #|              directive x:Name:
      #|                "__ReferenceID0"
      #|        Card
      #|          Card.Tag:
      #|            x:Reference
      #|              directive x:_PositionalParameters:
      #|                "__ReferenceID1"
      #|          Card.Child:
      #|            Label
      #|              directive x:Name:
      #|                "__ReferenceID1"
    ),
    // Each card gets its own label.
    loads=false,
  )
}

///|
test "shared object visible from a nested scope" {
  let shared = label()
  // The inside of the card comes after the second item.
  for
    items in [
      [shared, ui_element("Card", [("Child", shared)])],
      [ui_element("Card", [("Child", shared)]), shared],
    ] {
    let panel = panel_of(items)
    let nodes = object_nodes(named_context(), panel)
    expect_loads(named_context(), panel, nodes)
    let text = show(nodes)
    assert_true(
      text.contains(
        (
          #|        Card
          #|          Card.Child:
          #|            x:Reference
          #|              directive x:_PositionalParameters:
          #|                "__ReferenceID0"
        ),
      ),
    )
    assert_true(
      text.contains(
        (
          #|        Label
          #|          directive x:Name:
          #|            "__ReferenceID0"
        ),
      ),
    )
  }
}

///|
test "scope object's name in the enclosing scope" {
  let card = ui_element("Card", [
    ("Name", String("a")),
    ("Child", label(name="a")),
  ])
  let context = named_context()
  let panel = panel_of([card])
  expect_loads(context, panel, object_nodes(context, panel))
  expect_unsaved(context, panel_of([card, label(name="a")]), [
    "already registered in this scope",
  ])
}

///|
test "root that is a name scope" {
  let context = named_context()
  let card = ui_element("Card", [
    ("Name", String("a")),
    ("Child", label(name="b")),
  ])
  expect_loads(context, card, object_nodes(context, card))
  // The root is named in its own scope.
  element(card).values["Child"] = label(name="a")
  expect_unsaved(context, card, ["name a", "Child", "the root"])
}

///|
test "shadowed name" {
  let first = label(name="a")
  let card = ui_element("Card", [
    ("Content", label(name="a")),
    ("Target", first),
  ])
  expect_unsaved(named_context(), panel_of([first, card]), [
    "the reference a at Children[1].Target", "stand for Children[0]", "Children[1].Content has that name",
    "the {urn:ui}Card at Children[1]",
  ])
}

///|
test "name that an enclosing scope has before" {
  let inner = label(name="a")
  // `Target` comes first and finds the complete outer label at once.
  let card = ui_element("Card", [("Content", inner), ("Target", inner)])
  let context = named_context()
  expect_unsaved(context, panel_of([label(name="a"), card]), [
    "the reference a at Children[1].Target", "stand for Children[1].Content", "Children[0] has that name",
    "the {urn:ui}Panel at the root",
  ])
  let panel = panel_of([card, label(name="a")])
  expect_loads(context, panel, object_nodes(context, panel))
  // The outer object is not complete, so the reference waits for the inner one.
  let root = ui_element("Panel", [("Name", String("a")), ("Child", card)])
  expect_loads(context, root, object_nodes(context, root))
}

///|
test "container behind a getter and in another member" {
  let button = label()
  let list = ui_list("ButtonList", [button])
  let panel = ui_element("Panel", [("Children", list), ("Tag", list)])
  expect_saved(
    named_context(),
    panel,
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
      #|  Panel.Tag:
      #|    ButtonList
      #|      directive x:_Items:
      #|        Label
      #|          directive x:Name:
      #|            "__ReferenceID0"
    ),
    loads=false,
  )
}

///|
test "named collection kept" {
  let list = ui_list("ButtonList", [label()])
  expect_saved(
    named_context(),
    ui_element("Panel", [("Items", list), ("Tag", list)]),
    (
      #|Panel
      #|  Panel.Items:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  Panel.Tag:
      #|    ButtonList
      #|      directive x:Name:
      #|        "__ReferenceID0"
      #|      directive x:_Items:
      #|        Label
    ),
  )
}

///|
test "key inside a name scope" {
  let key = label()
  let card = ui_element("Card", [("Child", key)])
  let dictionary = saved_dictionary(ui_type("Lookup"))
  let context = named_context(more=[dictionary])
  let value = ui_dictionary("Lookup", [(key, card)])
  let nodes = object_nodes(context, value)
  assert_eq(
    show(nodes),
    (
      #|Lookup
      #|  directive x:_Items:
      #|    Card
      #|      Card.Child:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
      #|      directive x:Key:
      #|        Label
      #|          directive x:Name:
      #|            "__ReferenceID0"
    ),
  )
  expect_loads(context, value, nodes)
}

///|
/// A type `Link` whose converter writes the name of the object in `To`.
fn link_type() -> @schema.XamlTypeDefinition {
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, type_) => type_ == @schema.string_type,
    convert_from=(_, text) => text,
    can_convert_to=(_, destination) => destination is Text,
    convert_to=(context, value, _) => {
      guard context.name_provider is Some(name_of) &&
        element(value).values.get("To") is Some(Object(target)) else {
        raise @schema.ValueError("no name")
      }
      String("to \{name_of(target)}")
    },
  )
  saved_type(
    ui_type("Link"),
    [("To", @schema.object_type)],
    type_converter=converter,
  )
}

///|
fn link(to : @nodes.XamlValue) -> @nodes.XamlValue {
  ui_element("Link", [("To", to)])
}

///|
test "names for converters" {
  let context = named_context(more=[link_type(), gauge_type()])
  let before = label()
  let after = ui_element("Plain", [])
  let gauge = ui_element("Gauge", [("Value", String("8"))])
  let absent = label()
  let root = panel_of([
    before,
    link(before),
    link(after),
    link(after),
    link(label(name="own")),
    link(gauge),
    link(absent),
    after,
    gauge,
    gauge,
  ])
  assert_eq(
    show(object_nodes(context, root)),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Label
      #|          directive x:Name:
      #|            "__ReferenceID0"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to __ReferenceID0"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to __ReferenceID1"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to __ReferenceID1"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to own"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to __ReferenceID2"
      #|        Link
      #|          directive x:_Initialization:
      #|            "to __ReferenceID3"
      #|        Plain
      #|          directive x:Name:
      #|            "__ReferenceID1"
      #|        Gauge
      #|          directive x:Name:
      #|            "__ReferenceID2"
      #|          directive x:_Initialization:
      #|            "8"
      #|        Gauge
      #|          directive x:_Initialization:
      #|            "8"
    ),
  )
}

///|
test "failing name request" {
  let shy = saved_type(ui_type("Shy"), [])
    .add_member(
      "Name",
      value_type=@schema.string_type,
      getter=_ => raise @schema.ValueError("no name today"),
      setter=kept_setter("Name"),
    )
    .aliased_member(Name, "Name")
  expect_unsaved(
    named_context(more=[link_type(), shy]),
    panel_of([link(ui_element("Shy", []))]),
    ["Shy.Name", "no name today"],
  )
}

///|
/// A graph of the types `Dots` and `Dot` whose objects have a key with a hash, or one that only compares them.
fn dots(is_hashed : Bool) -> (@schema.SchemaContext, @nodes.XamlValue) raise {
  let hash : ((Dot) -> Int32)? = if is_hashed {
    Some(dot => dot.number % 7)
  } else {
    None
  }
  let key : @nodes.ObjectKey[Dot] = @nodes.ObjectKey::new(hash?)
  let dot_of = (target : @nodes.XamlObject) => {
    guard key.unwrap(target) is Some(dot) else {
      raise @schema.ValueError("no dot")
    }
    dot
  }
  let dot = @schema.XamlTypeDefinition::new(ui, "Dot")
    .object_key(key)
    .add_constructor([], (_, _) => {
      Object(key.wrap(ui_type("Dot"), { number: 0, next: None, }))
    })
    .add_member(
      "Next",
      value_type=@schema.object_type,
      getter=target => dot_of(target).next.unwrap_or(Null),
      setter=(target, value) => dot_of(target).next = Some(value),
      default_value=Null,
    )
  let objects = Array::makei(30, number => {
    @nodes.XamlValue::Object(key.wrap(ui_type("Dot"), { number, next: None, }))
  })
  for i, value in objects {
    if value is Object(handle) {
      dot_of(handle).next = Some(objects[i * 7 % 30])
    }
  }
  (saved_context([dot, saved_list(ui_type("Dots"))]), ui_list("Dots", objects))
}

///|
priv struct Dot {
  number : Int32
  mut next : @nodes.XamlValue?
}

///|
test "identity with and without a hash" {
  let (context, value) = dots(true)
  let nodes = object_nodes(context, value)
  let (context, value) = dots(false)
  assert_eq(object_nodes(context, value), nodes)
  let references = nodes.filter(node => {
    node == StartObject(@schema.reference_type)
  })
  assert_eq(references.length(), 30)
}
