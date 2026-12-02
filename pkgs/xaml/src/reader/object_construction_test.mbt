// The object reader: objects that loading constructs with arguments.

///|
let size_members : Array[(String, @nodes.XamlTypeName)] = [
  ("Width", @schema.double_type),
  ("Height", @schema.double_type),
]

///|
fn size() -> @nodes.XamlValue {
  ui_element("Size", [("Width", Double(3.0)), ("Height", Double(4.0))])
}

///|
test "immutable type by constructor-argument members" {
  expect_saved(
    saved_context([immutable_type("Size", size_members)]),
    size(),
    (
      #|Size
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "3"
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "4"
    ),
  )
}

///|
test "constructor-argument members that are written too" {
  // `Label` has the name of a parameter but another type, and `Note` is no argument.
  let members = [("Width", @schema.double_type), ("Label", @schema.string_type)]
  let definition = kept_type(ui_type("Size"), [("Note", @schema.string_type)])
    |> with_arguments([("Width", @schema.double_type)])
  ignore(
    definition
    .add_member(
      "Title",
      value_type=@schema.string_type,
      constructor_argument="label",
      getter=kept_getter("Label"),
      setter=kept_setter("Label"),
    )
    .add_constructor(
      parameters_of([
        ("Width", @schema.double_type),
        ("Label", @schema.object_type),
      ]),
      (_, _) => fail("not this one"),
    ),
  )
  expect_saved_for_text(
    saved_context([with_constructor(definition, "Size", members)]),
    ui_element("Size", [
      ("Width", Double(1.0)),
      ("Label", String("a")),
      ("Note", String("b")),
    ]),
    (
      #|Size
      #|  Size.Note:
      #|    "b"
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
    ),
  )
}

///|
test "argument of a save reader" {
  let definition = kept_type(ui_type("Size"), []).add_member(
    "Width",
    value_type=@schema.double_type,
    constructor_argument="width",
    getter=_ => Double(1.0),
    visibility=Hidden,
    save_reader=target => element_of(target).values.get("Width"),
  )
  let context = saved_context([
    with_constructor(definition, "Size", [("Width", @schema.double_type)]),
  ])
  let with_width = (text : String) => {
    "Size\n  directive x:Arguments:\n    x:Double\n      directive x:_Initialization:\n        \"\{text}\""
  }
  expect_saved(
    context,
    ui_element("Size", [("Width", Double(2.0))]),
    with_width("2"),
  )
  // An unset value has to come from the getter, because the constructor needs one.
  assert_eq(
    show(object_nodes(context, ui_element("Size", []))),
    with_width("1"),
  )
}

///|
test "no constructor for the arguments" {
  let definition = kept_type(ui_type("Size"), [])
    |> with_arguments(size_members)
  expect_unsaved(
    saved_context([
      with_constructor(
        definition,
        "Size",
        [..size_members, ("Depth", @schema.double_type)],
      ),
    ]),
    size(),
    ["Size", "no constructor matches its constructor arguments"],
  )
}

///|
test "no way to construct" {
  let definition = kept_type(ui_type("Size"), [
    ("Width", @schema.double_type),
    ("Height", @schema.double_type),
  ])
  let context = saved_context([
    with_constructor(definition, "Size", size_members),
    saved_type(ui_type("Border"), [("Child", @schema.object_type)]),
  ])
  let texts = ["Size", "no default constructor or instance descriptor"]
  expect_unsaved(context, size(), texts)
  expect_unsaved(context, ui_element("Border", [("Child", size())]), texts)
  let text =
    #|<Size xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
    #|  <x:Arguments><x:Double>3</x:Double><x:Double>4</x:Double></x:Arguments>
    #|</Size>
  let loaded = loaded_from(context, @reader.XamlTextReader::new(text, context))
  expect_same_graph(size(), loaded, text)
  expect_unsaved(context, loaded, texts)
}

///|
let color_members : Array[(String, @nodes.XamlTypeName)] = [
  ("R", @schema.byte_type),
  ("G", @schema.byte_type),
  ("B", @schema.byte_type),
]

///|
/// `Color` with the factory method `FromRgb` and the descriptor `describe`, and `Palette` of `urn:gauges` with the
/// factory method `Mix`, which makes a `Color` of one name.
fn color_context(
  describe : @schema.InstanceDescriber,
) -> @schema.SchemaContext raise {
  let color = kept_type(
      ui_type("Color"),
      [..color_members, ("Title", @schema.string_type)],
    )
    .add_factory_method(
      "FromRgb",
      parameters_of(color_members),
      element_maker(ui_type("Color"), color_members),
    )
    .instance_descriptor(describe)
  let title = [("Title", @schema.string_type)]
  let palette = saved_type(gauges_type("Palette"), []).add_factory_method(
    "Mix",
    parameters_of(title),
    element_maker(ui_type("Color"), title),
  )
  saved_context([color, palette])
}

///|
fn red() -> @nodes.XamlValue {
  ui_element("Color", [("R", Byte(255)), ("G", Byte(0)), ("B", Byte(0))])
}

///|
test "factory method" {
  let from_rgb = (ui_type("Color"), "FromRgb")
  expect_saved(
    color_context(described_by(["R", "G", "B"], factory_method=from_rgb)),
    red(),
    (
      #|Color
      #|  directive x:FactoryMethod:
      #|    "FromRgb"
      #|  directive x:Arguments:
      #|    x:Byte
      #|      directive x:_Initialization:
      #|        "255"
      #|    x:Byte
      #|      directive x:_Initialization:
      #|        "0"
      #|    x:Byte
      #|      directive x:_Initialization:
      #|        "0"
    ),
  )
}

///|
test "factory method of another type" {
  let context = color_context(
    described_by(["Title"], factory_method=(gauges_type("Palette"), "Mix")),
  )
  let color = ui_element("Color", [("Title", String("red"))])
  expect_saved(
    context,
    color,
    (
      #|xmlns:p=urn:gauges
      #|Color
      #|  directive x:FactoryMethod:
      #|    "p:Palette.Mix"
      #|  directive x:Arguments:
      #|    x:String
      #|      directive x:_Initialization:
      #|        "red"
    ),
  )
  assert_eq(declared(context, color), [
    ("", ui),
    ("p", "urn:gauges"),
    ("x", x_uri),
  ])
}

///|
test "factory method of a generic type" {
  let closed = (name : String) => {
    @nodes.XamlTypeName::new(ui, name, type_arguments=[@schema.string_type])
  }
  let context = (made : @nodes.XamlTypeName, owner : String) => {
    let describe = described_by([], factory_method=(closed(owner), "Make"))
    let make = (type_ : @schema.XamlTypeDefinition) => {
      type_.add_factory_method("Make", [], (_, _) => new_element(made))
    }
    let definition = @schema.XamlTypeDefinition::new(
        ui,
        made.name,
        type_parameters=if made.arity() > 0 { ["T"] } else { [] },
      )
      .object_key(element_key)
      .instance_descriptor(describe)
    let palette = @schema.XamlTypeDefinition::new(ui, "Palette", type_parameters=[
      "T",
    ])
    saved_context([make(definition), make(palette)])
  }
  expect_saved(
    context(closed("Vial"), "Vial"),
    new_element(closed("Vial")),
    (
      #|Vial(x:String)
      #|  directive x:FactoryMethod:
      #|    "Make"
    ),
  )
  // System.Xaml writes `Palette(x:String).Make`, which it cannot load.
  let color = ui_type("Color")
  expect_unsaved(context(color, "Palette"), new_element(color), [
    "Color", "Make", "Palette(", "generic",
  ])
}

///|
test "factory method without arguments" {
  let color = kept_type(ui_type("Color"), [("Title", @schema.string_type)])
    .add_factory_method("Create", [], (_, _) => ui_element("Color", []))
    .instance_descriptor(
      described_by(
        [],
        complete=false,
        factory_method=(ui_type("Color"), "Create"),
      ),
    )
  expect_saved(
    saved_context([color]),
    ui_element("Color", [("Title", String("red"))]),
    (
      #|Color
      #|  directive x:FactoryMethod:
      #|    "Create"
      #|  Color.Title:
      #|    "red"
    ),
  )
}

///|
/// `Pen`, which a constructor makes from its brush, with a descriptor that gives `members`.
fn pen_context(
  members : Array[String],
  parameter~ : @nodes.XamlTypeName = @schema.object_type,
  complete~ : Bool = false,
) -> @schema.SchemaContext raise {
  let taken = [("Brush", parameter)]
  let pen = kept_type(ui_type("Pen"), [("Thickness", @schema.double_type)])
    |> with_arguments(taken)
    |> with_constructor("Pen", taken)
  named_context(more=[pen.instance_descriptor(described_by(members, complete~))])
}

///|
test "incomplete descriptor" {
  let pen = ui_element("Pen", [("Brush", label()), ("Thickness", Double(2.0))])
  expect_saved_for_text(
    pen_context(["Brush"]),
    pen,
    (
      #|Pen
      #|  Pen.Thickness:
      #|    "2"
      #|  directive x:Arguments:
      #|    Label
    ),
  )
}

///|
/// Settings that put the construction of an object before its members.
let construction_first : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(
  construction_first=true,
)

///|
test "construction first" {
  let named = (name : String, describe : @schema.InstanceDescriber) => {
    let taken = [("Brush", @schema.object_type)]
    let definition = kept_type(ui_type(name), [
        ("Title", @schema.string_type),
        ("Thickness", @schema.double_type),
        ("Cap", @schema.object_type),
      ])
      |> with_arguments(taken)
      |> with_constructor(name, taken)
    definition
    .add_factory_method(
      "Make",
      parameters_of(taken),
      element_maker(ui_type(name), taken),
    )
    .instance_descriptor(describe)
    .aliased_member(Name, "Title")
  }
  let context = named_context(more=[
    named("Pen", described_by(["Brush"], complete=false)),
    named(
      "Made",
      described_by(
        ["Brush"],
        complete=false,
        factory_method=(ui_type("Made"), "Make"),
      ),
    ),
  ])
  let values : Array[(String, @nodes.XamlValue)] = [
    ("Brush", label()),
    ("Title", String("a")),
    ("Thickness", Double(2.0)),
    ("Cap", label()),
  ]
  expect_saved(
    context,
    ui_element("Pen", values),
    (
      #|Pen
      #|  directive x:Arguments:
      #|    Label
      #|  Pen.Title:
      #|    "a"
      #|  Pen.Thickness:
      #|    "2"
      #|  Pen.Cap:
      #|    Label
    ),
    settings=construction_first,
  )
  expect_saved(
    context,
    ui_element("Made", values),
    (
      #|Made
      #|  directive x:FactoryMethod:
      #|    "Make"
      #|  directive x:Arguments:
      #|    Label
      #|  Made.Title:
      #|    "a"
      #|  Made.Thickness:
      #|    "2"
      #|  Made.Cap:
      #|    Label
    ),
    settings=construction_first,
  )
}

///|
test "keys and empty texts with the construction first" {
  let taken = [("Brush", @schema.object_type)]
  let pen = kept_type(ui_type("Pen"), [])
    |> with_arguments(taken)
    |> with_constructor("Pen", taken)
  let note = saved_type(
    ui_type("Note"),
    [("Text", @schema.string_type), ("Next", @schema.object_type)],
    content="Text",
  )
  let context = named_context(more=[
    pen,
    note,
    saved_dictionary(ui_type("Worded"), key=@schema.string_type),
    saved_dictionary(ui_type("Lookup")),
  ])
  let note = ui_element("Note", [("Text", String("")), ("Next", label())])
  expect_saved(
    context,
    ui_dictionary("Worded", [
      (String("a"), String(" ")),
      (String(""), ui_element("Pen", [("Brush", label())])),
      (String("b"), note),
    ]),
    (
      #|Worded
      #|  directive x:_Items:
      #|    x:String
      #|      directive x:Key:
      #|        "a"
      #|      directive x:_Initialization:
      #|        " "
      #|    Pen
      #|      directive x:Key:
      #|        ""
      #|      directive x:Arguments:
      #|        Label
      #|    Note
      #|      directive x:Key:
      #|        "b"
      #|      Note.Text:
      #|        ""
      #|      Note.Next:
      #|        Label
    ),
    settings=construction_first,
  )
  // The element of a key comes behind the construction.
  expect_saved(
    context,
    ui_dictionary("Lookup", [(Int(5), String(" "))]),
    (
      #|Lookup
      #|  directive x:_Items:
      #|    x:String
      #|      directive x:_Initialization:
      #|        " "
      #|      directive x:Key:
      #|        x:Int32
      #|          directive x:_Initialization:
      #|            "5"
    ),
    settings=construction_first,
  )
}

///|
test "construction before a generated name" {
  // Nothing but the order changes: the numbers of the names stay.
  let pen = ui_element("Pen", [("Brush", label()), ("Thickness", Double(2.0))])
  expect_saved(
    pen_context(["Brush"]),
    ui_element("Panel", [("Tag", pen), ("Child", pen)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
      #|  Panel.Child:
      #|    Pen
      #|      directive x:Arguments:
      #|        Label
      #|      directive x:Name:
      #|        "__ReferenceID0"
      #|      Pen.Thickness:
      #|        "2"
    ),
    settings=construction_first,
  )
}

///|
test "wrong arguments of a descriptor" {
  let from_rgb = (ui_type("Color"), "FromRgb")
  expect_unsaved(
    color_context(described_by(["R", "G"], factory_method=from_rgb)),
    red(),
    ["Color", "the wrong number of arguments"],
  )
  expect_unsaved(
    color_context(
      described_by(["R"], factory_method=(ui_type("Color"), "FromHsv")),
    ),
    red(),
    ["Color", "no valid constructor or method"],
  )
  expect_unsaved(
    pen_context(["Brush"], parameter=@schema.double_type),
    ui_element("Pen", [("Brush", Int(2))]),
    ["Pen", "Int32", "Double"],
  )
  expect_unsaved(color_context(_ => fail("no descriptor")), red(), [
    "Color", "no descriptor",
  ])
}

///|
/// `Named`, which a complete descriptor constructs from its `Value`, with the `x:Name` alias `Title`, and `Unnamed`
/// without the alias but with a store.
fn complete_context() -> @schema.SchemaContext raise {
  let definition = (name : String) => {
    let taken = [("Value", @schema.int32_type)]
    let made = kept_type(ui_type(name), [
        ("Title", @schema.string_type),
        ("Other", @schema.int32_type),
      ])
      |> with_arguments(taken)
      |> with_constructor(name, taken)
    made.instance_descriptor(described_by(["Value"]))
  }
  attached_context(more=[
    definition("Named").aliased_member(Name, "Title"),
    definition("Unnamed") |> with_store,
  ])
}

///|
test "members beside a complete descriptor" {
  let context = complete_context()
  let values : Array[(String, @nodes.XamlValue)] = [
    ("Value", Int(1)),
    ("Other", Int(2)),
  ]
  let arguments =
    #|  directive x:Arguments:
    #|    x:Int32
    #|      directive x:_Initialization:
    #|        "1"
  assert_eq(
    show(object_nodes(context, ui_element("Unnamed", values))),
    "Unnamed\n\{arguments}",
  )
  // A type with a name and an object with attached members get their other members too.
  expect_saved_for_text(
    context,
    ui_element("Named", [..values, ("Title", String("a"))]),
    "Named\n  Named.Other:\n    \"2\"\n  Named.Title:\n    \"a\"\n\{arguments}",
  )
  expect_saved_for_text(
    context,
    with_attached("Unnamed", [("Row", Int(3))], values~),
    "Unnamed\n  Unnamed.Other:\n    \"2\"\n  attached Grid.Row:\n    \"3\"\n\{arguments}",
  )
}

///|
test "name that a constructor takes" {
  let definition = kept_type(ui_type("Named"), []).add_member(
    "Title",
    value_type=@schema.string_type,
    constructor_argument="title",
    getter=kept_getter("Title"),
    setter=kept_setter("Title"),
  )
  let named = with_constructor(definition, "Named", [
    ("Title", @schema.string_type),
  ])
  let value = ui_element("Named", [("Title", String("a"))])
  expect_saved_for_text(
    named_context(more=[named.aliased_member(Name, "Title")]),
    ui_element("Panel", [("Tag", value), ("Child", value)]),
    (
      #|Panel
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "a"
      #|  Panel.Child:
      #|    Named
      #|      directive x:Name:
      #|        "a"
      #|      directive x:Arguments:
      #|        x:String
      #|          directive x:_Initialization:
      #|            "a"
    ),
  )
}

///|
test "shared argument" {
  let shared = label()
  let pen = () => ui_element("Pen", [("Brush", shared)])
  expect_saved(
    pen_context(["Brush"]),
    ui_element("Panel", [("Child", pen()), ("Content", pen())]),
    (
      #|Panel
      #|  Panel.Child:
      #|    Pen
      #|      directive x:Arguments:
      #|        Label
      #|          directive x:Name:
      #|            "__ReferenceID0"
      #|  Panel.Content:
      #|    Pen
      #|      directive x:Arguments:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
    ),
  )
}

///|
test "object that its own argument holds" {
  let brush = label()
  let pen = ui_element("Pen", [("Brush", brush)])
  element(brush).values["Tag"] = pen
  let context = pen_context(["Brush"])
  let nodes = object_nodes(context, pen)
  assert_eq(
    show(nodes),
    (
      #|Pen
      #|  directive x:Name:
      #|    "__ReferenceID0"
      #|  directive x:Arguments:
      #|    Label
      #|      Label.Tag:
      #|        x:Reference
      #|          directive x:_PositionalParameters:
      #|            "__ReferenceID0"
    ),
  )
  let text = saved_text(context, nodes, SystemXaml)
  ignore(loaded_from(context, @reader.XamlTextReader::new(text, context))) catch {
    error => {
      let message = load_error(error)
      assert_true(message.contains("x:Arguments"))
      assert_true(message.contains("__ReferenceID0"))
      return
    }
  }
  fail("loaded")
}

///|
test "collection with arguments" {
  let taken = [("Size", @schema.int32_type)]
  let definition = as_list(kept_type(ui_type("Bag"), []))
    |> with_arguments(taken)
    |> with_constructor("Bag", taken)
  expect_saved(
    named_context(more=[definition]),
    new_element(ui_type("Bag"), values=[("Size", Int(3))], items=[label()]),
    (
      #|Bag
      #|  directive x:Arguments:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "3"
      #|  directive x:_Items:
      #|    Label
    ),
  )
}

///|
test "abstract type" {
  let taken = [("Value", @schema.int32_type)]
  let name = ui_type("Shape")
  let context_of = (describe : @schema.InstanceDescriber) => {
    let definition = immutable_type("Shape", taken)
      .abstract_type()
      .add_factory_method(
        "Create",
        parameters_of(taken),
        element_maker(name, taken),
      )
      .instance_descriptor(describe)
    saved_context([definition])
  }
  let value = ui_element("Shape", [("Value", Int(1))])
  expect_unsaved(context_of(described_by(["Value"])), value, [
    "Shape", "abstract",
  ])
  expect_saved(
    context_of(described_by(["Value"], factory_method=(name, "Create"))),
    value,
    (
      #|Shape
      #|  directive x:FactoryMethod:
      #|    "Create"
      #|  directive x:Arguments:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "1"
    ),
  )
}

///|
let margin_members : Array[(String, @nodes.XamlTypeName)] = [
  ("Left", @schema.double_type),
  ("Right", @schema.double_type),
]

///|
test "extension without a descriptor" {
  let margin = ui_element("MarginExtension", [
    ("Left", Double(1.0)),
    ("Right", Double(2.0)),
  ])
  let context = named_context(more=[
    as_extension(immutable_type("MarginExtension", margin_members)),
  ])
  expect_saved(
    context,
    margin,
    (
      #|MarginExtension
      #|  directive x:_PositionalParameters:
      #|    "1"
      #|    "2"
    ),
    // Only braces have positional parameters in text.
    modes=[],
  )
  expect_saved(
    context,
    ui_element("Panel", [("Tag", margin), ("Child", margin)]),
    (
      #|Panel
      #|  Panel.Child:
      #|    MarginExtension
      #|      directive x:_PositionalParameters:
      #|        "1"
      #|        "2"
      #|      directive x:Name:
      #|        "__ReferenceID0"
      #|  Panel.Tag:
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
    ),
  )
  // The default constructor comes first.
  let name = ui_type("MarginExtension")
  let definition = kept_type(name, margin_members).add_constructor(
      [],
      element_maker(name, []),
    )
    |> with_constructor("MarginExtension", margin_members)
  expect_saved(
    saved_context([as_extension(definition)]),
    margin,
    (
      #|MarginExtension
      #|  MarginExtension.Left:
      #|    "1"
      #|  MarginExtension.Right:
      #|    "2"
    ),
  )
}

///|
test "descriptor of an extension with text arguments" {
  let taken = [("Left", @schema.double_type), ("Top", @schema.double_type)]
  let pad = ui_type("PadExtension")
  let context_of = (describe : @schema.InstanceDescriber) => {
    let definition = saved_type(pad, [..taken, ("Note", @schema.string_type)])
      .instance_descriptor(describe)
      .add_factory_method(
        "Create",
        parameters_of(taken),
        element_maker(pad, taken),
      )
      |> with_constructor("PadExtension", taken)
    saved_context([
      as_extension(definition),
      saved_type(ui_type("Other"), []),
      saved_type(ui_type("Panel"), [("Tag", @schema.object_type)]),
    ])
  }
  let value = ui_element("Panel", [
    (
      "Tag",
      ui_element("PadExtension", [
        ("Left", Double(4.0)),
        ("Top", Double(8.0)),
        ("Note", String("a")),
      ]),
    ),
  ])
  let context = context_of(described_by(["Left", "Top"]))
  let nodes = object_nodes(context, value)
  assert_eq(
    show(nodes),
    (
      #|Panel
      #|  Panel.Tag:
      #|    PadExtension
      #|      directive x:_PositionalParameters:
      #|        "4"
      #|        "8"
    ),
  )
  assert_eq(
    saved_text(context, nodes, SystemXaml),
    "<Panel xmlns=\"urn:ui\" Tag=\"{Pad 4, 8}\"/>",
  )
  let incomplete = described_by(["Left", "Top"], complete=false)
  expect_saved(
    context_of(incomplete),
    value,
    (
      #|Panel
      #|  Panel.Tag:
      #|    PadExtension
      #|      directive x:_PositionalParameters:
      #|        "4"
      #|        "8"
      #|      PadExtension.Left:
      #|        "4"
      #|      PadExtension.Note:
      #|        "a"
      #|      PadExtension.Top:
      #|        "8"
    ),
  )
  let make = described_by(
    ["Left", "Top"],
    factory_method=(ui_type("Other"), "Make"),
  )
  expect_unsaved(context_of(make), value, [
    "PadExtension", "no valid constructor or method", "Make", "Other",
  ])
  // Positional parameters are for a constructor, so a factory method cannot have them.
  let create = described_by(["Left", "Top"], factory_method=(pad, "Create"))
  expect_saved(
    context_of(create),
    value,
    (
      #|Panel
      #|  Panel.Tag:
      #|    PadExtension
      #|      PadExtension.Left:
      #|        "4"
      #|      PadExtension.Note:
      #|        "a"
      #|      PadExtension.Top:
      #|        "8"
    ),
  )
}

///|
test "factory method of an extension" {
  let taken = [("Value", @schema.int32_type)]
  let name = ui_type("MadeExtension")
  let definition = kept_type(name, [])
    .add_factory_method(
      "Create",
      parameters_of(taken),
      element_maker(name, taken),
    )
    .instance_descriptor(
      described_by(["Value"], factory_method=(name, "Create")),
    )
  expect_saved(
    saved_context([as_extension(definition)]),
    ui_element("MadeExtension", [("Value", Int(5))]),
    (
      #|MadeExtension
      #|  directive x:FactoryMethod:
      #|    "Create"
      #|  directive x:Arguments:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "5"
    ),
  )
}

///|
/// `Wrap`, an extension whose complete descriptor gives its `Value` and perhaps its `Other` for a constructor with
/// parameters of the type `parameter`, and `Inner`, an extension with members only. With `members`, `Wrap` also has
/// a default constructor and those members.
fn wrap_context(
  parameter~ : @nodes.XamlTypeName = @schema.object_type,
  members? : Array[String],
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let name = ui_type("WrapExtension")
  let definition = match members {
    Some(members) => saved_type(name, members.map(member_ => (member_, object)))
    None => kept_type(name, [])
  }
  let wrap = as_extension(definition).instance_descriptor(target => {
      let given = if element_of(target).values.contains("Other") {
        ["Value", "Other"]
      } else {
        ["Value"]
      }
      described_by(given)(target)
    })
    |> with_constructor("WrapExtension", [("Value", parameter)])
    |> with_constructor("WrapExtension", [
      ("Value", parameter),
      ("Other", parameter),
    ])
  let inner = as_extension(
    saved_type(ui_type("InnerExtension"), [("Tag", object), ("Note", object)]),
  )
  named_context(more=[wrap, inner, ..more])
}

///|
fn wrap(
  value : @nodes.XamlValue,
  other? : @nodes.XamlValue,
) -> @nodes.XamlValue {
  let element = ui_element("WrapExtension", [("Value", value)])
  if other is Some(other) &&
    element is Object(handle) &&
    element_key.unwrap(handle) is Some({ values, .. }) {
    values["Other"] = other
  }
  element
}

///|
fn inner(tag : @nodes.XamlValue) -> @nodes.XamlValue {
  ui_element("InnerExtension", [("Tag", tag)])
}

///|
/// The node tree of the extension `value`. It loads as an equal graph, and so does the text of an object that has it in a
/// member.
fn loaded_extension(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
) -> String raise {
  let nodes = object_nodes(context, value)
  expect_loads(context, value, nodes, modes=[])
  let panel = ui_element("Panel", [("Tag", value)])
  expect_loads(context, panel, object_nodes(context, panel))
  show(nodes)
}

///|
test "arguments that are not positional" {
  let nodes = (value : @nodes.XamlValue) => {
    loaded_extension(wrap_context(), wrap(value))
  }
  assert_eq(
    nodes(String("a")),
    (
      #|WrapExtension
      #|  directive x:_PositionalParameters:
      #|    "a"
    ),
  )
  // An object parameter has no converter for a number.
  assert_eq(
    nodes(Int(5)),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "5"
    ),
  )
  assert_eq(
    nodes(label(name="a")),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    Label
      #|      Label.Name:
      #|        "a"
    ),
  )
}

///|
test "null arguments of an extension" {
  let nodes = (parameter : @nodes.XamlTypeName) => {
    show(object_nodes(wrap_context(parameter~), wrap(Null)))
  }
  let empty =
    #|WrapExtension
    #|  directive x:_PositionalParameters:
    #|    ""
  assert_eq(nodes(@schema.string_type), empty)
  assert_eq(nodes(@schema.double_type), empty)
  assert_eq(
    loaded_extension(wrap_context(), wrap(Null)),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    x:NullExtension
    ),
  )
}

///|
test "extension as a positional parameter" {
  let nodes = (value : @nodes.XamlValue) => {
    loaded_extension(wrap_context(), wrap(value))
  }
  assert_eq(
    nodes(inner(String("a"))),
    (
      #|WrapExtension
      #|  directive x:_PositionalParameters:
      #|    InnerExtension
      #|      InnerExtension.Tag:
      #|        "a"
    ),
  )
  assert_eq(
    nodes(wrap(inner(@schema.type_value(ui_type("Label"))))),
    (
      #|WrapExtension
      #|  directive x:_PositionalParameters:
      #|    WrapExtension
      #|      directive x:_PositionalParameters:
      #|        InnerExtension
      #|          InnerExtension.Tag:
      #|            x:TypeExtension
      #|              directive x:_PositionalParameters:
      #|                "Label"
    ),
  )
  // An object in `Inner` cannot be in braces. System.Xaml writes a reference to an object that it left out.
  assert_eq(
    nodes(wrap(inner(label()))),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    WrapExtension
      #|      directive x:Arguments:
      #|        InnerExtension
      #|          InnerExtension.Tag:
      #|            Label
    ),
  )
}

///|
test "shared objects beside arguments that are not positional" {
  // The first argument is described as text, and then as an object before the second one.
  let shared = label()
  let held = inner(shared)
  element(held).values["Note"] = String("b")
  expect_saved(
    wrap_context(),
    wrap(String("a"), other=held),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
      #|    InnerExtension
      #|      InnerExtension.Note:
      #|        "b"
      #|      InnerExtension.Tag:
      #|        Label
    ),
  )
  expect_saved(
    wrap_context(),
    wrap(held, other=shared),
    (
      #|WrapExtension
      #|  directive x:Arguments:
      #|    InnerExtension
      #|      InnerExtension.Note:
      #|        "b"
      #|      InnerExtension.Tag:
      #|        Label
      #|          directive x:Name:
      #|            "__ReferenceID0"
      #|    x:Reference
      #|      directive x:_PositionalParameters:
      #|        "__ReferenceID0"
    ),
  )
}

///|
test "default constructor instead of positional parameters" {
  let context = wrap_context(members=["Value"])
  expect_saved(
    context,
    wrap(Int(5)),
    (
      #|WrapExtension
      #|  WrapExtension.Value:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "5"
    ),
  )
  expect_saved(
    context,
    wrap(wrap(inner(label()))),
    (
      #|WrapExtension
      #|  WrapExtension.Value:
      #|    WrapExtension
      #|      WrapExtension.Value:
      #|        InnerExtension
      #|          InnerExtension.Tag:
      #|            Label
    ),
  )
  // What the members leave out is written where it comes next, once.
  let shared = label()
  let card = ui_element("Card", [("Name", String("a")), ("Child", shared)])
  expect_saved(
    wrap_context(members=[]),
    ui_element("Panel", [
      ("Child", wrap(inner(card))),
      ("Target", card),
      ("Tag", label(name="b")),
    ]),
    (
      #|Panel
      #|  Panel.Child:
      #|    WrapExtension
      #|  Panel.Tag:
      #|    Label
      #|      Label.Name:
      #|        "b"
      #|  Panel.Target:
      #|    Card
      #|      Card.Name:
      #|        "a"
      #|      Card.Child:
      #|        Label
    ),
    loads=false,
  )
}

///|
test "references of a failed attempt" {
  let first = label(name="a")
  let held = inner(first)
  element(held).values["Note"] = label()
  let card = ui_element("Card", [("Child", label(name="a"))])
  let panel = ui_element("Panel", [
    ("Child", first),
    ("Content", wrap(held)),
    ("Target", card),
  ])
  // The reference to the first label is not in the document, so the second one can have its name.
  expect_saved(
    wrap_context(members=[]),
    panel,
    (
      #|Panel
      #|  Panel.Content:
      #|    WrapExtension
      #|  Panel.Child:
      #|    Label
      #|      Label.Name:
      #|        "a"
      #|  Panel.Target:
      #|    Card
      #|      Card.Child:
      #|        Label
      #|          Label.Name:
      #|            "a"
    ),
    loads=false,
  )
}

///|
test "extension of a converter as a positional parameter" {
  let (definition, converter) = at_extension()
  let point_definition = saved_type(point_type(), [], type_converter=converter)
  let context = wrap_context(parameter=point_type(), more=[
    definition, point_definition,
  ])
  expect_saved(
    context,
    wrap(point(1.0, 2.0)),
    (
      #|WrapExtension
      #|  directive x:_PositionalParameters:
      #|    AtExtension
      #|      AtExtension.X:
      #|        "1"
      #|      AtExtension.Y:
      #|        "2"
    ),
    modes=[],
  )
}

///|
/// The number of objects of `type_` in the nodes of `value`.
fn count_objects(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  type_ : String,
) -> Int32 raise {
  object_nodes(context, value)
  .filter(node => node is StartObject(name) && name == ui_type(type_))
  .length()
}

///|
test "failed attempts within failed attempts" {
  // Each level describes its argument again, which must not double the work.
  let depth = 100
  let mut value = inner(label())
  for _ in 0..<depth {
    value = wrap(value)
  }
  let context = wrap_context(members=["Value"])
  assert_eq(count_objects(context, value, "WrapExtension"), depth)
  // The converter of a box gives a new extension each time.
  let box_type = ui_type("Box")
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, _) => false,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, destination) => destination is MarkupExtension,
    convert_to=(_, value, _) => {
      match element(value).values.get("Value") {
        Some(next) => wrap(next)
        None => inner(label())
      }
    },
  )
  let context = wrap_context(parameter=box_type, more=[
    saved_type(box_type, [], type_converter=converter),
  ])
  let mut value = ui_element("Box", [])
  for _ in 0..<depth {
    value = ui_element("Box", [("Value", value)])
  }
  assert_eq(count_objects(context, value, "WrapExtension"), depth)
}

///|
/// An object of a markup extension of the XAML language, made with a constructor of as many parameters.
fn language_extension(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  arguments : Array[@nodes.XamlValue],
) -> @nodes.XamlValue raise {
  guard context.get_type(name) is Some(type_) &&
    type_.positional_signature(arguments.length()) is Some(signature) else {
    fail("no constructor")
  }
  signature.invoke([], arguments)
}

///|
test "markup extensions of the XAML language" {
  let context = named_context()
  let tagged = (
    name : @nodes.XamlTypeName,
    arguments : Array[@nodes.XamlValue],
    values : Array[(String, @nodes.XamlValue)],
  ) => {
    let extension = language_extension(context, name, arguments)
    guard extension is Object(handle) && context.get_type(name) is Some(type_) else {
      fail("no extension")
    }
    for entry in values {
      guard type_.find_member(entry.0) is Some(definition) &&
        definition.setter() is Some(set) else {
        fail("no \{entry.0}")
      }
      set(handle, entry.1)
    }
    let nodes = object_nodes(context, ui_element("Panel", [("Tag", extension)]))
    let text = saved_text(context, nodes, SystemXaml)
    guard text.find("Tag=") is Some(start) else { fail(text) }
    text[start + 4:text.length() - 2].to_owned()
  }
  let label_type = @schema.type_value(ui_type("Label"))
  assert_eq(tagged(@schema.null_extension_type, [], []), "\"{x:Null}\"")
  assert_eq(
    tagged(@schema.type_extension_type, [label_type], []),
    "\"{x:Type Label}\"",
  )
  assert_eq(
    tagged(@schema.type_extension_type, [], [("TypeName", String("Label"))]),
    "\"{x:Type TypeName=Label}\"",
  )
  assert_eq(
    tagged(@schema.static_extension_type, [String("Label.Default")], []),
    "\"{x:Static Label.Default}\"",
  )
  assert_eq(
    tagged(@schema.static_extension_type, [String("Default")], [
      ("MemberType", label_type),
    ]),
    "\"{x:Static Default, MemberType=Label}\"",
  )
  assert_eq(
    tagged(@schema.array_extension_type, [label_type], []),
    "\"{x:Array Type=Label}\"",
  )
  assert_eq(
    tagged(@schema.reference_type, [String("a")], []),
    "\"{x:Reference Name=a}\"",
  )
}

///|
test "converter that gives the static member of a value" {
  let name = ui_type("Shade")
  let dark = new_element(name)
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, _) => false,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, destination) => destination is MarkupExtension,
    convert_to=(context, _, _) => {
      language_extension(
        context.schema_context,
        @schema.static_extension_type,
        [String("Shade.Dark")],
      )
    },
  )
  let shade = kept_type(name, [], type_converter=converter).add_static_member(
    "Dark",
    value=dark,
  )
  let context = named_context(more=[shade])
  expect_saved(
    context,
    ui_element("Panel", [("Tag", dark), ("Child", dark)]),
    (
      #|Panel
      #|  Panel.Child:
      #|    x:StaticExtension
      #|      directive x:_PositionalParameters:
      #|        "Shade.Dark"
      #|  Panel.Tag:
      #|    x:StaticExtension
      #|      directive x:_PositionalParameters:
      #|        "Shade.Dark"
    ),
  )
}
