// The object reader: collections, dictionaries, arrays, null and type values.

///|
/// A collection type.
fn saved_list(
  name : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
  base? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  as_list(saved_type(name, [], base?), item?)
}

///|
/// Make the type a collection.
fn as_list(
  definition : @schema.XamlTypeDefinition,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  definition
  .collection(
    (target, value) => element_of(target).items.push((Null, value)),
    item_type?=item,
  )
  .item_enumerator(target => {
    ReadOnlyArray::from_array(element_of(target).items.map(item => item.1))
  })
}

///|
/// A dictionary type.
fn saved_dictionary(
  name : @nodes.XamlTypeName,
  key? : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  saved_type(name, [])
  .dictionary(
    (target, key, value) => element_of(target).items.push((key, value)),
    key_type?=key,
    item_type?=item,
  )
  .entry_enumerator(target => {
    ReadOnlyArray::from_array(element_of(target).items)
  })
}

///|
/// A getter of a container of the type `type_` that each object makes for itself.
fn own_container(
  name : String,
  type_ : @nodes.XamlTypeName,
) -> @schema.MemberGetter {
  target => {
    element_of(target).values.get_or_init(name, () => new_element(type_))
  }
}

///|
/// Add the member `name` with a getter only, which gives a container of the type `type_`.
fn with_container(
  definition : @schema.XamlTypeDefinition,
  name : String,
  type_ : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  definition.add_member(
    name,
    value_type=type_,
    getter=own_container(name, type_),
  )
}

///|
/// A collection or dictionary of the type `name` of `urn:ui`.
fn ui_list(name : String, items : Array[@nodes.XamlValue]) -> @nodes.XamlValue {
  new_element(ui_type(name), items~)
}

///|
fn ui_dictionary(
  name : String,
  entries : Array[(@nodes.XamlValue, @nodes.XamlValue)],
) -> @nodes.XamlValue {
  new_element(ui_type(name), entries~)
}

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
test "writable collection elided" {
  let context = container_context()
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
    // `Items` of a new `Panel` is null, so there is nothing to retrieve.
    loads=false,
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
test "elided collection that a new object has" {
  let panel = saved_type(ui_type("Panel"), []).add_member(
    "Items",
    value_type=ui_type("ButtonList"),
    getter=own_container("Items", ui_type("ButtonList")),
    setter=kept_setter("Items"),
  )
  expect_saved(
    saved_context([
      panel,
      saved_type(ui_type("Button"), []),
      saved_list(ui_type("ButtonList")),
    ]),
    ui_element("Panel", [("Items", ui_list("ButtonList", [button()]))]),
    (
      #|Panel
      #|  Panel.Items:
      #|    get object
      #|      directive x:_Items:
      #|        Button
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
) -> @schema.SchemaContext raise {
  let entry = saved_type(ui_type("Entry"), [])
    .add_member(
      "Id",
      value_type=@schema.object_type,
      getter=kept_getter("Id"),
      setter=kept_setter("Id"),
      save_reader?=saved,
      visibility~,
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
test "hidden alias" {
  // As in System.Xaml, the key is left out because the item has it, whether or not the member is written.
  assert_eq(
    show(
      object_nodes(
        entry_context(visibility=Hidden),
        ui_dictionary("ResourceDictionary", [(String("a"), entry(String("a")))]),
      ),
    ),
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
