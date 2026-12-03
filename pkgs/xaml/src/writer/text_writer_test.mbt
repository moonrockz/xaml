// The scenarios of `xaml-text-writer` on documents, payloads, forms of members and prefixes.

///|
let button : @nodes.XamlTypeName = ui("Button")

///|
let label : Array[@nodes.XamlNode] = object(ui("Label"), [])

///|
test "declarations are sorted by prefix" {
  inspect(
    write_all([..standard, ..object(button, [])]),
    content=(
      #|<Button xmlns="urn:ui" xmlns:local="urn:local" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"/>
    ),
  )
  inspect(
    write_all(
      [
        declare_ns("", "urn:ui"),
        declare_ns("a", "urn:a"),
        declare_ns("B", "urn:b"),
        ..object(button, []),
      ],
    ),
    content=(
      #|<Button xmlns="urn:ui" xmlns:B="urn:b" xmlns:a="urn:a"/>
    ),
  )
}

///|
test "escaped attribute values" {
  expect_written(
    object(button, [prop(button, "Tag", [text("A & B")])]),
    "<Button Tag=\"A &amp; B\"/>",
  )
  expect_written(
    object(button, [prop(button, "Tag", [text("a\nb\tc\r<\"'>")])]),
    "<Button Tag=\"a&#xA;b&#x9;c&#xD;&lt;&quot;'&gt;\"/>",
  )
}

///|
test "escaped text" {
  expect_written(
    object(button, [prop(button, "Content", [text("a ]]> <b> & \"c\"")])]),
    "<Button>a ]]&gt; &lt;b&gt; &amp; \"c\"</Button>",
  )
}

///|
test "value payloads" {
  let tagged = (value : @nodes.XamlValue) => {
    [..standard, ..object(button, [prop(button, "Tag", [[Value(value)]])])]
  }
  expect_failure(tagged(String("a\u{0}b")), 5, ["node 5", "U+0"])
  expect_failure(tagged(String("a\u{FFFE}")), 5, ["U+FFFE"])
  let width : Array[@nodes.XamlNode] = [
    ..standard,
    ..object(button, [prop(button, "Width", [[Value(Int(10))]])]),
  ]
  expect_failure(width, 5, ["only text and null can be written"])
  let key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  expect_failure(tagged(Object(key.wrap(button, "a"))), 5, [
    "only text and null",
  ])
  inspect(
    written(object(button, [prop(button, "Tag", [[Value(Null)]])])),
    content=(
      #|<Button Tag="{x:Null}"/>
    ),
  )
}

///|
test "lone surrogates" {
  let units : Array[UInt16] = [0x61, 0xD800]
  let lone = String::from_array(units.map(unit => unit.unsafe_to_char()))
  let tagged = (value : String) => {
    [..standard, ..object(button, [prop(button, "Tag", [text(value)])])]
  }
  expect_failure(tagged(lone), 5, ["surrogate U+D800"])
  expect_failure(tagged(lone + "b"), 5, ["surrogate U+D800"])
  expect_written(
    object(button, [prop(button, "Tag", [text("\u{1F600}")])]),
    "<Button Tag=\"\u{1F600}\"/>",
  )
}

///|
test "attributes and property elements" {
  expect_written(
    object(button, [prop(button, "Tag", [text("OK")])]),
    "<Button Tag=\"OK\"/>",
  )
  let panel = ui("Panel")
  expect_written(
    object(panel, [
      prop(panel, "Child", [label]),
      prop(panel, "Width", [text("3")]),
    ]),
    "<Panel><Panel.Child><Label/></Panel.Child><Panel.Width>3</Panel.Width></Panel>",
  )
}

///|
test "members that the reader would move" {
  let box_type = ui("Box")
  expect_written(
    object(box_type, [
      prop(box_type, "Tag", [text("a")]),
      prop(box_type, "Name", [text("b")]),
    ]),
    "<Box Tag=\"a\"><Box.Name>b</Box.Name></Box>",
  )
  expect_written(
    object(box_type, [
      prop(box_type, "Tag", [text("a")]),
      directive("Arguments", []),
    ]),
    "<Box><Box.Tag>a</Box.Tag><x:Arguments/></Box>",
  )
  // Two attributes fit before the construction directive, if the last member before it is an element.
  expect_written(
    object(box_type, [
      prop(box_type, "Width", [text("1")]),
      prop(box_type, "Tag", [text("a")]),
      directive("Arguments", []),
    ]),
    "<Box Width=\"1\"><Box.Tag>a</Box.Tag><x:Arguments/></Box>",
  )
  expect_round_trip(
    "<Pen Tag=\" a\"><x:Arguments/></Pen>", "<Pen Tag=\" a\"><x:Arguments/></Pen>",
  )
}

///|
test "members that need an attribute" {
  expect_round_trip(
    "<x:String x:Uid=\"a\">b</x:String>", "<x:String x:Uid=\"a\">b</x:String>",
  )
  expect_round_trip(
    "<Button Content=\"{local:Echo a}\"/>", "<Button Content=\"{local:Echo a}\"/>",
  )
  expect_round_trip(
    "<Button Content=\"OK\" Tag=\"{local:Echo a}\"/>", "<Button Content=\"OK\" Tag=\"{local:Echo a}\"/>",
  )
  expect_round_trip(
    "<Button Content=\"OK\" Tag=\"\"/>", "<Button Content=\"OK\" Tag=\"\"/>",
  )
  expect_round_trip(
    "<Button Content=\"OK\" Width=\"3\"/>", "<Button>OK<Button.Width>3</Button.Width></Button>",
  )
  // The reader takes any type in braces, and `x:Uid` is only an attribute.
  expect_round_trip(
    "<Button x:Uid=\"{Label}\"/>", "<Button x:Uid=\"{Label}\"/>",
  )
  let panel = object(ui("Panel"), [
    prop(ui("Panel"), "Children", [got([label])]),
  ])
  expect_failure(
    [..standard, ..object(button, [directive("Uid", [panel])])],
    4,
    ["Uid"],
  )
}

///|
test "a directive that is only an attribute moves before an element" {
  // Only a stream that no reader gives has this order.
  let panel = ui("Panel")
  inspect(
    written(
      object(panel, [
        prop(panel, "Child", [label]),
        directive("Uid", [text("a")]),
        prop(panel, "Width", [text("3")]),
      ]),
    ),
    content=(
      #|<Panel x:Uid="a"><Panel.Child><Label/></Panel.Child><Panel.Width>3</Panel.Width></Panel>
    ),
  )
}

///|
test "a key that makes an entry stays an attribute" {
  expect_round_trip(
    "<local:Map><local:Make x:Arguments=\"a\" x:Key=\"k\"/></local:Map>", "<local:Map><local:Make x:Arguments=\"a\" x:Key=\"k\"/></local:Map>",
  )
  // An extension with a key in a property element is assigned when the key is an element.
  expect_round_trip(
    "<local:Map><local:Make><x:Key>k</x:Key></local:Make></local:Map>", "<local:Map><local:Make><x:Key>k</x:Key></local:Make></local:Map>",
  )
}

///|
test "members without values" {
  expect_written(
    object(button, [directive("Arguments", [])]),
    "<Button><x:Arguments/></Button>",
  )
  expect_written(
    object(button, [prop(button, "Content", [])]),
    "<Button><Button.Content/></Button>",
  )
  let list = local_type("StringList")
  expect_failure([..standard, ..object(list, [directive("_Items", [])])], 5, [
    "_Items",
  ])
  let panel = ui("Panel")
  inspect(
    written(object(panel, [prop(panel, "Children", [got([])])])),
    content=(
      #|<Panel/>
    ),
  )
  let holder = local_type("Holder")
  inspect(
    written(object(holder, [prop(holder, "Tags", [[GetObject, EndObject]])])),
    content=(
      #|<local:Holder><local:Holder.Tags/></local:Holder>
    ),
  )
}

///|
test "content members" {
  expect_written(
    object(button, [prop(button, "Content", [text("OK")])]),
    "<Button>OK</Button>",
  )
  expect_written(
    object(button, [prop(button, "Content", [text("")])]),
    "<Button Content=\"\"/>",
  )
  expect_written(
    object(@schema.int32_type, [directive("_Initialization", [text("5")])]),
    "<x:Int32>5</x:Int32>",
  )
  let panel = ui("Panel")
  expect_written(
    object(panel, [prop(panel, "Children", [got([label, text("a"), label])])]),
    "<Panel><Label/>a<Label/></Panel>",
  )
}

///|
test "default prefix first" {
  let context = fixture_context(prefixes=[("urn:ui", "ui")])
  inspect(
    write_all(object(button, []), context~),
    content=(
      #|<Button xmlns="urn:ui"/>
    ),
  )
}

///|
test "prefixes when the default is taken" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", "urn:other"),
    ..object(@nodes.XamlTypeName::new("urn:other", "Thing"), [
      directive("_UnknownContent", [object(button, [])]),
    ]),
  ]
  inspect(
    write_all(nodes, context=fixture_context(prefixes=[("urn:ui", "ui")])),
    content=(
      #|<Thing xmlns="urn:other"><ui:Button xmlns:ui="urn:ui"/></Thing>
    ),
  )
  let context = fixture_context()
  let text = write_all(nodes, context~)
  inspect(
    text,
    content=(
      #|<Thing xmlns="urn:other"><p:Button xmlns:p="urn:ui"/></Thing>
    ),
  )
  expect_same_nodes(text, nodes, context)
}

///|
/// The stream of the scenario "Shadowed prefix".
fn shadowed_prefix() -> Array[@nodes.XamlNode] {
  let panel = ui("Panel")
  let other = @nodes.XamlTypeName::new("urn:other", "Thing")
  [
    declare_ns("a", "urn:ui"),
    declare_ns("", "urn:other"),
    ..object(other, [
      directive("_UnknownContent", [
        [
          declare_ns("b", "urn:ui"),
          ..object(panel, [
            prop(panel, "Children", [
              got([[declare_ns("b", "urn:v"), ..object(button, [])]]),
            ]),
          ]),
        ],
      ]),
    ]),
  ]
}

///|
test "shadowed prefix" {
  let context = fixture_context()
  let text = write_all(shadowed_prefix(), context~)
  inspect(
    text,
    content=(
      #|<Thing xmlns="urn:other" xmlns:a="urn:ui"><b:Panel xmlns:b="urn:ui"><a:Button xmlns:b="urn:v"/></b:Panel></Thing>
    ),
  )
  expect_same_nodes(text, shadowed_prefix(), context)
}

///|
test "attached member in an undeclared namespace" {
  let dock = @nodes.XamlTypeName::new("urn:dock", "Dock")
  let context = fixture_context(more=[
    plain_type(dock).add_attached_member("Side", value_type=@schema.string_type),
  ])
  expect_written(
    object(button, [
      prop(button, "Tag", [label]),
      attached(dock, "Side", [text("Left")]),
    ]),
    "<Button xmlns=\"urn:ui\" xmlns:local=\"urn:local\" xmlns:p=\"urn:dock\" xmlns:x=\"\{language}\"><Button.Tag><Label/></Button.Tag><p:Dock.Side>Left</p:Dock.Side></Button>",
    context~,
  )
}

///|
test "member without a namespace" {
  let dock = @nodes.XamlTypeName::new("", "Dock")
  let side = attached(dock, "Side", [text("Left")])
  let context = fixture_context()
  // The name of the owner has no prefix, so there can be no default namespace.
  let nodes = [
    declare_ns("local", "urn:local"),
    ..object(local_type("Point"), [side]),
  ]
  let written = write_all(nodes, context~)
  inspect(
    written,
    content=(
      #|<local:Point xmlns:local="urn:local" Dock.Side="Left"/>
    ),
  )
  expect_same_nodes(written, nodes, context)
  expect_written(
    object(button, [prop(button, "Tag", [object(local_type("Point"), [side])])]),
    "<Button><Button.Tag><local:Point xmlns=\"\" Dock.Side=\"Left\"/></Button.Tag></Button>",
    context~,
  )
  let names = ["Dock.Side", "default namespace"]
  let side_after_label = [
    prop(button, "Tag", [label]),
    attached(dock, "Side", [label]),
  ]
  // The element declares the default namespace, or its own name uses the one around it.
  expect_failure(
    [declare_ns("", "urn:ui"), ..object(button, side_after_label)],
    6,
    names,
  )
  expect_failure(
    [
      declare_ns("", "urn:ui"),
      ..object(button, [prop(button, "Tag", [object(button, [side])])]),
    ],
    4,
    names,
  )
}

///|
test "names in text without a namespace" {
  let no_default = " xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" xmlns:u=\"urn:ui\""
  for
    text in [
      "<u:Button\{no_default} Tag=\"{Binding}\"/>",
      "<u:Button\{no_default} Tag=\"{Binding a, Path={Label}}\"/>",
      "<u:Button\{no_default} x:TypeArguments=\"Missing(u:Label), Label\"/>",
      "<u:Button\{no_default}><u:Button.Tag><Label Tag=\"{Label(Label) a}\"/></u:Button.Tag></u:Button>",
      "<Button xmlns=\"urn:ui\"><Button.Tag><u:Button xmlns=\"\" xmlns:u=\"urn:ui\" Tag=\"{Binding a}\"/></Button.Tag></Button>",
    ] {
    let context = fixture_context()
    let nodes = read_text(text, context)
    expect_same_nodes(write_all(nodes, context~), nodes, context)
  }
  // The elements get a prefix of their own when the stream has no declarations.
  let binding = @nodes.XamlTypeName::new("", "Binding")
  let context = fixture_context()
  let bound = object(button, [
    prop(button, "Tag", [
      object(binding, [directive("_PositionalParameters", [text("a")])]),
    ]),
  ])
  let written = write_all(bound, context~)
  inspect(
    written,
    content=(
      #|<p:Button xmlns:p="urn:ui" Tag="{Binding a}"/>
    ),
  )
  expect_same_nodes(written, bound, context)
  // So do those of a type argument and of the owner of a member.
  let missing = @nodes.XamlTypeName::new("", "Missing")
  let held = @nodes.XamlTypeName::new("", "Dock", type_arguments=[missing])
  for
    nodes in [
      object(
        @nodes.XamlTypeName::new("urn:ui", "Button", type_arguments=[
          @nodes.XamlTypeName::new("urn:local", "Pair", type_arguments=[held]),
        ]),
        [],
      ),
      object(button, [attached(missing, "Side", [text("a")])]),
    ] {
    expect_same_nodes(write_all(nodes, context~), nodes, context)
  }
  // The default namespace hides the name.
  expect_failure([declare_ns("", "urn:ui"), ..bound], 3, [
    "Binding", "default namespace",
  ])
}

///|
test "declaration of another namespace of the type" {
  let context = fixture_context(more=[
    plain_type(ui("Gadget")).add_namespace("urn:ui-legacy"),
  ])
  inspect(
    write_all(
      [declare_ns("", "urn:ui-legacy"), ..object(ui("Gadget"), [])],
      context~,
    ),
    content=(
      #|<Gadget xmlns="urn:ui-legacy"/>
    ),
  )
}

///|
test "a using declaration stays" {
  let gauge = @schema.XamlTypeDefinition::new_clr(
    "MyApp", "MyApp.Controls", "Gauge",
  ).add_member("Value", value_type=@schema.object_type)
  let context = fixture_context(more=[gauge])
  for
    text in [
      "<local:Gauge xmlns:local=\"using:MyApp.Controls\"/>", "<local:Gauge xmlns:local=\"using:MyApp.Controls\"><local:Gauge.Value><local:Gauge/></local:Gauge.Value></local:Gauge>",
      "<local:Gauge xmlns:local=\"clr-namespace:MyApp.Controls;assembly=MyApp\"/>",
    ] {
    let nodes = read_text(text, context)
    assert_eq(write_all(nodes, context~), text)
  }
}

///|
test "directive under the 2009 namespace" {
  inspect(
    write_all(
      [
        declare_ns("", "urn:ui"),
        declare_ns("x", @schema.xaml_language_namespace_2009),
        ..object(button, [directive("Name", [text("a")])]),
      ],
    ),
    content=(
      #|<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2009/xaml" x:Name="a"/>
    ),
  )
}

///|
test "XAML language namespace only as the default" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", language),
    declare_ns("x", "urn:other"),
    declare_ns("ui", "urn:ui"),
    ..object(button, [
      prop(button, "Tag", [
        object(@schema.string_type, [
          directive("_Initialization", [text("b")]),
          directive("Uid", [text("a")]),
        ]),
      ]),
    ]),
  ]
  let context = fixture_context()
  let text = write_all(nodes, context~)
  inspect(
    text,
    content=(
      #|<ui:Button xmlns="http://schemas.microsoft.com/winfx/2006/xaml" xmlns:ui="urn:ui" xmlns:x="urn:other"><ui:Button.Tag><String xmlns:p="http://schemas.microsoft.com/winfx/2006/xaml" p:Uid="a">b</String></ui:Button.Tag></ui:Button>
    ),
  )
  expect_same_nodes(text, nodes, context)
}

///|
test "directive on an element in an undeclared namespace" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(plain_type(ui("Button")))
    .add_type(with_members(extension_type("EchoExtension"), []))
    .add_directive("urn:ui", "Custom")
    .build()
  let expect = (nodes : Array[@nodes.XamlNode], output : String) => {
    let written = write_all(nodes, context~)
    assert_eq(written, output)
    expect_same_nodes(written, nodes, context)
  }
  let uid = directive("Uid", [text("a")])
  let array = @schema.array_extension_type
  expect(object(array, [uid]), "<x:Array xmlns:x=\"\{language}\" x:Uid=\"a\"/>")
  // The name can be in braces.
  let echo = object(local_type("EchoExtension"), [uid])
  expect(
    object(array, [prop(array, "Type", [echo])]),
    "<x:Array xmlns=\"urn:local\" xmlns:x=\"\{language}\" Type=\"{Echo x:Uid=a}\"/>",
  )
  let custom = member_of(Directive(namespace_uri="urn:ui", name="Custom"), [
    text("a"),
  ])
  expect(
    object(button, [custom]),
    "<p:Button xmlns:p=\"urn:ui\" p:Custom=\"a\"/>",
  )
  // A directive in another element needs no prefix here.
  expect(
    object(array, [prop(array, "Items", [got([object(array, [uid])])])]),
    "<Array xmlns=\"\{language}\"><Array xmlns:x=\"\{language}\" x:Uid=\"a\"/></Array>",
  )
}

///|
test "directive on an element that declares its namespace as the default" {
  expect_failure(
    [
      declare_ns("", language),
      ..object(@schema.string_type, [directive("Uid", [text("a")])]),
    ],
    2,
    ["Uid"],
  )
}

///|
test "namespace declaration conflicts" {
  let root = object(button, [])
  expect_failure(
    [declare_ns("p", "urn:a"), declare_ns("p", "urn:b"), ..root],
    1,
    ["already has a declaration of the prefix \"p\""],
  )
  expect_failure(
    [declare_ns("a", "urn:ui"), declare_ns("b", "urn:ui"), ..root],
    1,
    ["\"urn:ui\" already has the prefix \"a\""],
  )
  for
    entry in [
      ("xml", "http://www.w3.org/XML/1998/namespace"),
      ("xmlns", "urn:a"),
      ("p", ""),
      ("a:b", "urn:a"),
      ("p", "http://www.w3.org/2000/xmlns/"),
    ] {
    expect_failure([declare_ns(entry.0, entry.1), ..root], 0, [])
  }
  let panel = ui("Panel")
  inspect(
    write_all(
      [
        declare_ns("a", "urn:ui"),
        ..object(panel, [
          prop(panel, "Child", [[declare_ns("b", "urn:ui"), ..root]]),
        ]),
      ],
    ),
    content=(
      #|<a:Panel xmlns:a="urn:ui"><a:Panel.Child><b:Button xmlns:b="urn:ui"/></a:Panel.Child></a:Panel>
    ),
  )
}

///|
test "unknown names" {
  expect_round_trip(
    "<Slider Value=\"3\">a</Slider>", "<Slider Value=\"3\">a</Slider>",
  )
  expect_round_trip(
    "<Slider>a<Label/>b</Slider>", "<Slider>a<Label/>b</Slider>",
  )
  expect_round_trip(
    "<Slider><Slider.Parts><Label/><Label/></Slider.Parts></Slider>", "<Slider><Slider.Parts><Label/><Label/></Slider.Parts></Slider>",
  )
  expect_round_trip("<Button Colour=\"Red\"/>", "<Button Colour=\"Red\"/>")
  expect_round_trip("<Button x:Members=\"a\"/>", "<Button x:Members=\"a\"/>")
  expect_round_trip(
    "<Button x:Members=\"{x:Null}\"/>", "<Button x:Members=\"{x:Null}\"/>",
  )
  expect_round_trip(
    "<Button local:Custom=\"a\"/>", "<Button local:Custom=\"a\"/>",
  )
  expect_written(
    object(button, [attached(ui("Grid"), "Span", [text("2")])]),
    "<Button Grid.Span=\"2\"/>",
  )
}

///|
test "a name without a namespace" {
  let thing = @nodes.XamlTypeName::new("", "Thing")
  inspect(
    write_all(object(thing, [prop(thing, "A", [text("b")])])),
    content=(
      #|<Thing A="b"/>
    ),
  )
  inspect(
    written(object(button, [prop(button, "Tag", [object(thing, [])])])),
    content=(
      #|<Button><Button.Tag><Thing xmlns=""/></Button.Tag></Button>
    ),
  )
}

///|
test "unwritable streams" {
  inspect(
    write_all(
      [
        ..standard,
        StartObject(button),
        StartMember(Member(owner=button, name="Tag")),
        Value(String("a")),
      ],
    ).replace(old=standard_declarations, new=""),
    content=(
      #|<Button Tag="a"/>
    ),
  )
  expect_failure([..standard, StartObject(button), EndMember], 4, ["end member"])
  expect_failure(
    [..standard, ..object(button, [prop(button, "Tag", [got([])])])],
    5,
    ["Tag"],
  )
  expect_failure(
    [
      ..standard,
      ..object(button, [
        prop(button, "Tag", [text("a")]),
        prop(ui("Control"), "Tag", [text("b")]),
      ]),
    ],
    7,
    ["Tag"],
  )
  expect_failure(
    [
      ..standard,
      ..object(button, [prop(button, "Tag", [text("a"), text("b")])]),
    ],
    6,
    ["Tag"],
  )
  expect_failure(
    [..standard, ..object(button, [prop(button, "a b", [text("a")])])],
    4,
    ["\"a b\" is not an XML name"],
  )
  expect_failure([StartObject(@nodes.XamlTypeName::new("urn:ui", "1"))], 0, [
    "\"1\"",
  ])
  expect_failure([..standard, ..object(button, []), StartObject(button)], 5, [])
}

///|
test "a writer keeps its first error" {
  let writer = @writer.XamlTextWriter::new(fixture_context())
  writer.write_node(StartObject(button))
  let first = try writer.write_node(EndMember) catch {
    error => error.message()
  } noraise {
    _ => fail("no error")
  }
  for node in ([EndObject, StartObject(button)] : Array[@nodes.XamlNode]) {
    let next = try writer.write_node(node) catch {
      error => error.message()
    } noraise {
      _ => fail("no error")
    }
    assert_eq(next, first)
  }
  let closing = try writer.close() catch {
    error => error.message()
  } noraise {
    _ => fail("no error")
  }
  assert_eq(closing, first)
  assert_eq(writer.text(), None)
}

///|
test "a member set twice fails writing" {
  let context = fixture_context()
  let nodes = read_text(
    document(
      "<Button Content=\"A\"><Button.Content>B</Button.Content></Button>",
    ),
    context,
  )
  expect_failure(nodes, 7, ["Content"], context~)
}

///|
test "a spelling that names another member is an error" {
  let echo_type = local_type("EchoExtension")
  let list = local_type("ElementList")
  let context = fixture_context(more=[
    with_members(extension_type("EchoExtension"), [
      ("Count", @schema.object_type),
    ]).add_constructor([], (_, _) => Null),
  ])
  expect_failure(
    [
      ..standard,
      ..object(list, [
        directive("_Items", [
          object(echo_type, [
            member_of(Directive(namespace_uri="urn:local", name="Count"), [
              text("1"),
            ]),
          ]),
        ]),
      ]),
    ],
    6,
    ["Count"],
    context~,
  )
  expect_failure(
    [
      ..standard,
      ..object(ui("Grid"), [attached(ui("Grid"), "Row", [text("1")])]),
    ],
    4,
    ["Row"],
  )
}

///|
test "a get object that would be assigned is an error" {
  let holder = local_type("Holder")
  let tags = local_type("TagList")
  expect_failure(
    [
      ..standard,
      ..object(holder, [prop(holder, "Tags", [got([object(tags, [])])])]),
    ],
    5,
    ["Tags"],
  )
  expect_written(
    object(holder, [prop(holder, "Tags", [got([label])])]),
    "<local:Holder><local:Holder.Tags><Label/></local:Holder.Tags></local:Holder>",
  )
}

///|
/// A context in which `SpecialButton` and `Button` derive from `ButtonBase`, which `add_event` gives an event.
fn event_context(
  add_event : (@schema.XamlTypeDefinition) -> @schema.XamlTypeDefinition,
) -> @schema.SchemaContext raise {
  let base = ui("ButtonBase")
  fixture_context(more=[
    add_event(plain_type(base)),
    plain_type(button, base~),
    plain_type(ui("SpecialButton"), base~),
  ])
}

///|
test "attached events" {
  let paired = event_context(definition => {
    definition.add_paired_event_member("Click", adder=(_, _, _, _, _) => ())
  })
  let nodes = read_text(
    document("<Button SpecialButton.Click=\"OnOk\"/>"),
    paired,
  )
  let output = write_all(nodes, context=paired)
  assert_eq(
    output.replace(old=standard_declarations, new=""),
    "<Button ButtonBase.Click=\"OnOk\"/>",
  )
  let name = "Click"
  let owner = ui("ButtonBase")
  let instance : @nodes.XamlNode = StartMember(Member(owner~, name~))
  assert_true(nodes.contains(StartMember(Attached(owner~, name~))))
  assert_eq(
    read_text(output, paired),
    nodes.map(node => {
      if node == StartMember(Attached(owner~, name~)) {
        instance
      } else {
        node
      }
    }),
  )
  let twice = read_text(
    document("<Button Click=\"OnFirst\" SpecialButton.Click=\"OnSecond\"/>"),
    paired,
  )
  expect_failure(twice, 7, ["Click"], context=paired)
  let independent = event_context(definition => {
    definition
    .add_event_member("Click", adder=(_, _, _, _, _) => ())
    .add_event_member("Click", adder=(_, _, _, _, _) => (), attached=true)
  })
  expect_failure(
    read_text(document("<Button SpecialButton.Click=\"OnOk\"/>"), independent),
    4,
    ["Click"],
    context=independent,
  )
}
