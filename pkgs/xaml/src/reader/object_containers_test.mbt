// The object reader: collections, dictionaries, arrays, null and type values.

///|
/// `Panel` with the getter-only collection `Children` and dictionary `Resources`, the settable collection `Items` and
/// `Tag`, with `Label`, `Button`, the collections `ButtonList` and `SortedButtonList`, the dictionaries
/// `ResourceDictionary`, with text keys, and `Lookup`, and what `more` adds.
fn container_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let panel = saved_type(ui_type("Panel"), [
      ("Items", ui_type("ButtonList")),
      ("Tag", @schema.object_type),
      ("Table", ui_type("ResourceDictionary")),
    ])
    |> with_container("Children", ui_type("ButtonList"))
    |> with_container("Resources", ui_type("ResourceDictionary"))
  saved_context(
    [
      panel,
      saved_type(ui_type("Label"), [("Name", @schema.string_type)]),
      saved_type(ui_type("Button"), [("Tag", @schema.object_type)]),
      saved_list(ui_type("ButtonList")),
      saved_list(ui_type("SortedButtonList"), base=ui_type("ButtonList")),
      saved_dictionary(ui_type("ResourceDictionary"), key=@schema.string_type),
      saved_dictionary(ui_type("Lookup")),
      ..more,
    ],
  )
}

///|
fn button() -> @nodes.XamlValue {
  ui_element("Button", [])
}

///|
test "items of a read-only collection" {
  let panel = ui_element("Panel", [
    ("Children", ui_list("ButtonList", [button(), button()])),
  ])
  expect_saved(
    container_context(),
    panel,
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
}

///|
test "empty and absent containers" {
  let context = container_context()
  for children in [@nodes.XamlValue::Null, ui_list("ButtonList", [])] {
    let panel = ui_element("Panel", [("Children", children)])
    assert_eq(show(object_nodes(context, panel)), "Panel")
  }
  // An empty collection of a settable member is a new object.
  expect_saved(
    context,
    ui_element("Panel", [("Items", ui_list("ButtonList", []))]),
    (
      #|Panel
      #|  Panel.Items:
      #|    ButtonList
    ),
  )
}

///|
test "collection as the root" {
  expect_saved(
    container_context(),
    ui_list("ButtonList", [button(), Null, Int(5), String("a")]),
    (
      #|ButtonList
      #|  directive x:_Items:
      #|    Button
      #|    x:NullExtension
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "5"
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
    ),
  )
}

///|
test "collection without an enumerator" {
  let context = saved_context([
    saved_type(ui_type("Panel"), [])
    |> with_container("Children", ui_type("Bag")),
    saved_type(ui_type("Bag"), []).collection((_, _) => ()),
  ])
  expect_unsaved(
    context,
    ui_element("Panel", [("Children", ui_list("Bag", [button()]))]),
    ["Bag", "cannot be enumerated"],
  )
}

///|
test "failing enumerator" {
  let bag = saved_type(ui_type("Bag"), [])
    .collection((_, _) => ())
    .item_enumerator(_ => raise @schema.ValueError("no items"))
  expect_unsaved(saved_context([bag]), ui_list("Bag", []), ["Bag", "no items"])
}

///|
/// A context with a `Panel` whose new objects have what `initial` gives in the settable `Items`.
fn items_context(
  initial : () -> @nodes.XamlValue raise,
) -> @schema.SchemaContext raise {
  let panel = kept_type(ui_type("Panel"), [])
    .add_constructor([], (_, _) => ui_element("Panel", [("Items", initial())]))
    .add_member(
      "Items",
      value_type=ui_type("ButtonList"),
      getter=kept_getter("Items"),
      setter=kept_setter("Items"),
    )
  saved_context([
    panel,
    saved_type(ui_type("Button"), []),
    saved_list(ui_type("ButtonList")),
    saved_list(ui_type("SortedButtonList"), base=ui_type("ButtonList")),
  ])
}

///|
test "writable collection elided" {
  let context = items_context(() => ui_list("ButtonList", []))
  expect_saved(
    context,
    ui_element("Panel", [("Items", ui_list("ButtonList", [button(), button()]))]),
    (
      #|Panel
      #|  Panel.Items:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
  expect_saved(
    context,
    ui_element("Panel", [("Items", ui_list("SortedButtonList", [button()]))]),
    (
      #|Panel
      #|  Panel.Items:
      #|    SortedButtonList
      #|      directive x:_Items:
      #|        Button
    ),
  )
  expect_saved(
    context,
    ui_element("Panel", [("Items", ui_list("ButtonList", [Null, button()]))]),
    (
      #|Panel
      #|  Panel.Items:
      #|    ButtonList
      #|      directive x:_Items:
      #|        x:NullExtension
      #|        Button
    ),
  )
}

///|
test "writable collection that a new object does not have" {
  // System.Xaml writes the items alone, which fails for null and adds them to what is there otherwise.
  let initial : Array[() -> @nodes.XamlValue raise] = [
    () => Null,
    () => ui_list("ButtonList", [button()]),
    () => ui_list("SortedButtonList", []),
  ]
  let panel = ui_element("Panel", [("Items", ui_list("ButtonList", [button()]))])
  let expected =
    #|Panel
    #|  Panel.Items:
    #|    ButtonList
    #|      directive x:_Items:
    #|        Button
  for start in initial {
    expect_saved(items_context(start), panel, expected)
  }
  // The load of such an object fails as well.
  let failing = items_context(() => raise @schema.ValueError("no panel"))
  expect_saved(failing, panel, expected, loads=false)
  expect_saved(
    container_context(),
    ui_element("Panel", [
      ("Table", ui_dictionary("ResourceDictionary", [(String("a"), button())])),
    ]),
    (
      #|Panel
      #|  Panel.Table:
      #|    ResourceDictionary
      #|      directive x:_Items:
      #|        Button
      #|          directive x:Key:
      #|            "a"
    ),
  )
}

///|
test "writable collection of an object with arguments" {
  let arguments = [("Title", @schema.string_type)]
  let frame = kept_type(ui_type("Frame"), [("Items", ui_type("ButtonList"))])
    |> with_arguments(arguments)
    |> with_constructor("Frame", arguments)
  expect_saved_for_text(
    container_context(more=[frame]),
    ui_element("Frame", [
      ("Title", String("a")),
      ("Items", ui_list("ButtonList", [button()])),
    ]),
    (
      #|Frame
      #|  directive x:Arguments:
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
      #|  Frame.Items:
      #|    ButtonList
      #|      directive x:_Items:
      #|        Button
    ),
  )
}

///|
test "container whose first item could be its value" {
  // In the text of System.Xaml the inner container is read as the value of the member.
  expect_saved(
    container_context(),
    ui_element("Panel", [
      (
        "Items",
        ui_list("ButtonList", [ui_list("SortedButtonList", []), button()]),
      ),
      (
        "Table",
        ui_dictionary("ResourceDictionary", [
          (String("a"), ui_dictionary("ResourceDictionary", [])),
        ]),
      ),
    ]),
    (
      #|Panel
      #|  Panel.Items:
      #|    ButtonList
      #|      directive x:_Items:
      #|        SortedButtonList
      #|        Button
      #|  Panel.Table:
      #|    ResourceDictionary
      #|      directive x:_Items:
      #|        ResourceDictionary
      #|          directive x:Key:
      #|            "a"
    ),
  )
}

///|
test "explicit key" {
  let panel = ui_element("Panel", [
    (
      "Resources",
      ui_dictionary("ResourceDictionary", [
        (String("accent"), button()),
        (String("text"), String("a")),
        (String("none"), Null),
      ]),
    ),
  ])
  expect_saved(
    container_context(),
    panel,
    (
      #|Panel
      #|  Panel.Resources:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|          directive x:Key:
      #|            "accent"
      #|        x:String
      #|          directive x:Key:
      #|            "text"
      #|          directive x:_Initialization:
      #|            "a"
      #|        x:NullExtension
      #|          directive x:Key:
      #|            "none"
    ),
  )
}

///|
test "key of another runtime type than the key type" {
  expect_saved(
    container_context(),
    ui_dictionary("Lookup", [
      (Int(5), button()),
      (String("a"), button()),
      (Null, button()),
    ]),
    (
      #|Lookup
      #|  directive x:_Items:
      #|    Button
      #|      directive x:Key:
      #|        x:Int32
      #|          directive x:_Initialization:
      #|            "5"
      #|    Button
      #|      directive x:Key:
      #|        x:String
      #|          directive x:_Initialization:
      #|            "a"
      #|    Button
      #|      directive x:Key:
      #|        x:NullExtension
    ),
  )
}

///|
/// An `Entry` whose `x:Key` alias is `Id`, with a save reader when `saved` gives one.
fn entry_context(
  saved? : @schema.SaveReader,
  visibility~ : @schema.SerializationVisibility = Visible,
  should_serialize? : (@nodes.XamlObject) -> Bool raise,
) -> @schema.SchemaContext raise {
  let entry = saved_type(ui_type("Entry"), [])
    .add_member(
      "Id",
      value_type=@schema.object_type,
      getter=kept_getter("Id"),
      setter=kept_setter("Id"),
      save_reader?=saved,
      visibility~,
      should_serialize?,
    )
    .aliased_member(Key, "Id")
  container_context(more=[entry])
}

///|
fn entry(id : @nodes.XamlValue) -> @nodes.XamlValue {
  ui_element("Entry", [("Id", id)])
}

///|
test "implicit key left out" {
  let target = @schema.type_value(ui_type("Button"))
  expect_saved(
    entry_context(),
    ui_dictionary("Lookup", [(target, entry(target))]),
    (
      #|Lookup
      #|  directive x:_Items:
      #|    Entry
      #|      Entry.Id:
      #|        x:TypeExtension
      #|          directive x:_PositionalParameters:
      #|            "Button"
    ),
  )
}

///|
test "key unequal to the alias value" {
  let target = @schema.type_value(ui_type("Button"))
  expect_saved(
    entry_context(),
    ui_dictionary("ResourceDictionary", [(String("Button"), entry(target))]),
    (
      #|ResourceDictionary
      #|  directive x:_Items:
      #|    Entry
      #|      Entry.Id:
      #|        x:TypeExtension
      #|          directive x:_PositionalParameters:
      #|            "Button"
      #|      directive x:Key:
      #|        "Button"
    ),
  )
}

///|
test "alias whose save reader gives another value" {
  let dictionary = ui_dictionary("ResourceDictionary", [
    (String("a"), entry(String("a"))),
  ])
  let tree = (saved : @schema.SaveReader) => {
    show(object_nodes(entry_context(saved~), dictionary))
  }
  let with_b =
    #|ResourceDictionary
    #|  directive x:_Items:
    #|    Entry
    #|      directive x:Key:
    #|        "a"
    #|      Entry.Id:
    #|        "b"
  assert_eq(tree(_ => Some(String("b"))), with_b)
  let with_key =
    #|ResourceDictionary
    #|  directive x:_Items:
    #|    Entry
    #|      directive x:Key:
    #|        "a"
  assert_eq(tree(_ => None), with_key)
  let with_id =
    #|ResourceDictionary
    #|  directive x:_Items:
    #|    Entry
    #|      Entry.Id:
    #|        "a"
  assert_eq(tree(_ => Some(String("a"))), with_id)
}

///|
/// Check that the only key of `context`, a dictionary of text keys with `value`, is read as `expected` and loaded again.
fn expect_key_kept(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  expected : String,
) -> Unit raise {
  let dictionary = ui_dictionary("ResourceDictionary", [(String("a"), value)])
  let nodes = object_nodes(context, dictionary)
  assert_eq(show(nodes), expected)
  let loaded = loaded_from(context, @nodes.NodeListReader::new(nodes))
  assert_eq(element(loaded).items[0].0, String("a"))
}

///|
test "alias that is not written" {
  let expected =
    #|ResourceDictionary
    #|  directive x:_Items:
    #|    Entry
    #|      directive x:Key:
    #|        "a"
  // System.Xaml leaves the key out, so that the entry gets the key null.
  expect_key_kept(
    entry_context(visibility=Hidden),
    entry(String("a")),
    expected,
  )
  expect_key_kept(
    entry_context(should_serialize=_ => false),
    entry(String("a")),
    expected,
  )
}

///|
test "alias with its default value" {
  // A new `Entry` has the key already.
  let entry = saved_type(ui_type("Entry"), [])
    .add_member(
      "Id",
      value_type=@schema.string_type,
      getter=target => {
        element_of(target).values.get_or_default("Id", String("a"))
      },
      setter=kept_setter("Id"),
      default_value=String("a"),
    )
    .aliased_member(Key, "Id")
  expect_key_kept(
    container_context(more=[entry]),
    ui_element("Entry", []),
    (
      #|ResourceDictionary
      #|  directive x:_Items:
      #|    Entry
    ),
  )
}

///|
/// `Tag` of a `Panel`.
fn with_tag(tag : @nodes.XamlValue) -> @nodes.XamlValue {
  ui_element("Panel", [("Tag", tag)])
}

///|
test "list of strings" {
  expect_saved(
    container_context(),
    with_tag(@nodes.XamlValue::list([String("a"), String("b")])),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:ArrayExtension
      #|      x:ArrayExtension.Type:
      #|        "x:String"
      #|      x:ArrayExtension.Items:
      #|        get object
      #|          directive x:_Items:
      #|            x:String
      #|              directive x:_Initialization:
      #|                "a"
      #|            x:String
      #|              directive x:_Initialization:
      #|                "b"
    ),
  )
}

///|
test "empty array keeps its type" {
  let gauge = local_type("Gauge")
  let context = container_context(more=[saved_type(gauge, [])])
  let expected =
    #|Panel
    #|  Panel.Tag:
    #|    x:ArrayExtension
    #|      x:ArrayExtension.Type:
    #|        "local:Gauge"
  let array = @schema.array_value(@schema.XamlArray::new(gauge, []))
  expect_saved(context, with_tag(array), expected)
  let loaded = loaded_from(
    context,
    @reader.XamlTextReader::new(
      document(
        "<Panel><Panel.Tag><x:Array Type=\"local:Gauge\"/></Panel.Tag></Panel>",
      ),
      context,
    ),
  )
  assert_eq(show(object_nodes(context, loaded)), expected)
}

///|
/// The text of the item type of the array that `Tag` holds.
fn item_type_of(
  context : @schema.SchemaContext,
  items : Array[@nodes.XamlValue],
) -> String raise {
  let panel = with_tag(@nodes.XamlValue::list(items))
  let nodes = object_nodes(context, panel)
  expect_loads(context, panel, nodes)
  guard nodes.iter().find_first(node => node is Value(_))
    is Some(Value(String(text))) else {
    fail("no item type")
  }
  text
}

///|
test "item type of a list" {
  let shape = ui_type("Shape")
  let round = ui_type("Round")
  let context = container_context(more=[
    saved_type(shape, []),
    saved_type(round, [], base=shape),
    saved_type(ui_type("Circle"), [], base=round),
    saved_type(ui_type("Oval"), [], base=round),
    saved_type(ui_type("Square"), [], base=shape),
  ])
  let shape = (name : String) => ui_element(name, [])
  assert_eq(item_type_of(context, [shape("Circle"), shape("Circle")]), "Circle")
  assert_eq(item_type_of(context, [shape("Circle"), shape("Oval")]), "Round")
  assert_eq(
    item_type_of(context, [
      shape("Circle"),
      Null,
      shape("Oval"),
      shape("Square"),
    ]),
    "Shape",
  )
  assert_eq(item_type_of(context, [shape("Circle"), button()]), "x:Object")
  assert_eq(item_type_of(context, [shape("Circle"), Int(1)]), "x:Object")
  assert_eq(item_type_of(context, [Int(1), Int(2)]), "x:Int32")
  // An array of `x:Int32` takes no null.
  assert_eq(item_type_of(context, [Int(1), Null]), "x:Object")
  assert_eq(item_type_of(context, [Null]), "x:Object")
  assert_eq(item_type_of(context, []), "x:Object")
}

///|
test "lists in lists" {
  expect_saved(
    container_context(),
    @nodes.XamlValue::list([@nodes.XamlValue::list([Int(1)])]),
    (
      #|xmlns=urn:moonrockz:xaml
      #|x:ArrayExtension
      #|  x:ArrayExtension.Type:
      #|    "Array"
      #|  x:ArrayExtension.Items:
      #|    get object
      #|      directive x:_Items:
      #|        x:ArrayExtension
      #|          x:ArrayExtension.Type:
      #|            "x:Int32"
      #|          x:ArrayExtension.Items:
      #|            get object
      #|              directive x:_Items:
      #|                x:Int32
      #|                  directive x:_Initialization:
      #|                    "1"
    ),
  )
}

///|
test "null and type in an object position" {
  let gauge = ui_type("Gauge")
  let probe = saved_type(ui_type("Probe"), [("Other", @schema.object_type)]).add_member(
    "Tag",
    value_type=@schema.object_type,
    getter=kept_getter("Tag"),
    setter=kept_setter("Tag"),
  )
  let context = saved_context([probe, saved_type(gauge, [])])
  expect_saved(
    context,
    ui_element("Probe", [("Other", @schema.type_value(gauge))]),
    (
      #|Probe
      #|  Probe.Other:
      #|    x:TypeExtension
      #|      directive x:_PositionalParameters:
      #|        "Gauge"
      #|  Probe.Tag:
      #|    x:NullExtension
    ),
  )
}
