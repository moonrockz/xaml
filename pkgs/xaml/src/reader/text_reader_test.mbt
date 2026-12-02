// The syntax forms: object elements, attributes, property elements, content, collections and
// initialization text.

///|
test "property element and attribute give the same nodes" {
  let expected =
    #|Button
    #|  Button.Content:
    #|    "OK"
  assert_eq(tree("<Button Content=\"OK\"/>"), expected)
  assert_eq(tree("<Button Content=\"OK\"></Button>"), expected)
  assert_eq(
    tree("<Button><Button.Content>OK</Button.Content></Button>"),
    expected,
  )
}

///|
test "content property" {
  assert_eq(
    tree("<Button>OK</Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    "OK"
    ),
  )
  assert_eq(
    tree("<Button><Label>OK</Label></Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    Label
      #|      Label.Content:
      #|        "OK"
    ),
  )
}

///|
test "namespace declarations come before their object in document order" {
  assert_eq(
    tree(
      "<Button xmlns:b=\"urn:b\" xmlns:a=\"urn:a\"><Label xmlns:c=\"urn:c\" xmlns=\"urn:d\"/></Button>",
    ),
    (
      #|xmlns:b=urn:b
      #|xmlns:a=urn:a
      #|Button
      #|  Button.Content:
      #|    xmlns:c=urn:c
      #|    xmlns=urn:d
      #|    {urn:d}Label
    ),
  )
}

///|
test "an empty property element" {
  let expected =
    #|Button
    #|  Button.Content:
  assert_eq(tree("<Button><Button.Content/></Button>"), expected)
  assert_eq(
    tree("<Button><Button.Content></Button.Content></Button>"),
    expected,
  )
}

///|
test "attached members in attribute and element form" {
  assert_eq(
    tree(
      "<Button Grid.Row=\"1\"><Grid.Column><x:Int32>2</x:Int32></Grid.Column></Button>",
    ),
    (
      #|Button
      #|  attached Grid.Row:
      #|    "1"
      #|  attached Grid.Column:
      #|    x:Int32
      #|      directive x:_Initialization:
      #|        "2"
    ),
  )
}

///|
test "items of a read-only collection member" {
  assert_eq(
    tree("<Panel><Button/><Button/></Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
  assert_eq(
    tree(
      "<Panel><Panel.Children><Button/>text<Button/></Panel.Children></Panel>",
    ),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        "text"
      #|        Button
    ),
  )
}

///|
test "the namespace declarations of a first item follow the implicit nodes" {
  assert_eq(
    tree("<Panel><Button xmlns:a=\"urn:a\"/></Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        xmlns:a=urn:a
      #|        Button
    ),
  )
}

///|
test "direct assignment to a writable collection member" {
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Buttons><local:ButtonList/></local:Shape.Buttons></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Buttons:
      #|    local:ButtonList
    ),
  )
  // As the content property.
  assert_eq(
    tree("<local:Menu><local:ButtonList/></local:Menu>"),
    (
      #|local:Menu
      #|  local:Menu.Entries:
      #|    local:ButtonList
    ),
  )
}

///|
test "items of a writable collection member" {
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Buttons><Button/><Button/></local:Shape.Buttons></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Buttons:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
  assert_eq(
    tree("<local:Menu><Button/><Button/></local:Menu>"),
    (
      #|local:Menu
      #|  local:Menu.Entries:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|        Button
    ),
  )
}

///|
test "a markup extension element is assigned to a writable collection member" {
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Buttons><local:FindExtension/></local:Shape.Buttons></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Buttons:
      #|    local:FindExtension
    ),
  )
  // With a key it is an entry, and an array is never a collection object, so both are items.
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Rows><local:FindExtension x:Key=\"k\"/></local:Shape.Rows></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Rows:
      #|    get object
      #|      directive x:_Items:
      #|        local:FindExtension
      #|          directive x:Key:
      #|            "k"
    ),
  )
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Rows><x:ArrayExtension/></local:Shape.Rows></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Rows:
      #|    get object
      #|      directive x:_Items:
      #|        x:ArrayExtension
    ),
  )
}

///|
test "items of a collection object" {
  assert_eq(
    tree(
      "<local:StringList><x:String>a</x:String><x:String>b</x:String></local:StringList>",
    ),
    (
      #|local:StringList
      #|  directive x:_Items:
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
      #|    x:String
      #|      directive x:_Initialization:
      #|        "b"
    ),
  )
  assert_eq(
    tree("<local:Table><Button x:Key=\"a\"/></local:Table>"),
    (
      #|local:Table
      #|  directive x:_Items:
      #|    Button
      #|      directive x:Key:
      #|        "a"
    ),
  )
}

///|
test "a property element ends the items" {
  assert_eq(
    tree(
      "<Panel><Button/><Panel.Background><local:Brush/></Panel.Background><Button/></Panel>",
    ),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|  Panel.Background:
      #|    local:Brush
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
    ),
  )
}

///|
test "text in a writable collection member with a type converter" {
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Points>1 2</local:Shape.Points></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Points:
      #|    "1 2"
    ),
  )
}

///|
test "object content takes text before the type converter" {
  let context = fixture_context(more=[
    with_members(
      plain_type(local_type("Link"), content="Content", converts=true),
      [("Content", @schema.object_type)],
    ),
  ])
  assert_eq(
    tree("<local:Link>OK</local:Link>", context~),
    (
      #|local:Link
      #|  local:Link.Content:
      #|    "OK"
    ),
  )
}

///|
test "content of another type does not take text" {
  assert_eq(
    tree("<local:Dot>1 2</local:Dot>"),
    (
      #|local:Dot
      #|  directive x:_Initialization:
      #|    "1 2"
    ),
  )
  // It does take an element.
  assert_eq(
    tree("<local:Dot><Thickness>1</Thickness></local:Dot>"),
    (
      #|local:Dot
      #|  local:Dot.Value:
      #|    Thickness
      #|      directive x:_Initialization:
      #|        "1"
    ),
  )
}

///|
test "a member that was set forces the constructor" {
  let expected =
    #|local:Dot
    #|  local:Dot.Width:
    #|    "1"
    #|  local:Dot.Value:
    #|    "2"
  assert_eq(tree("<local:Dot Width=\"1\">2</local:Dot>"), expected)
  assert_eq(
    tree("<local:Dot><local:Dot.Width>1</local:Dot.Width>2</local:Dot>"),
    expected,
  )
  // An unknown member does too.
  assert_eq(
    tree("<local:Dot Colour=\"1\">2</local:Dot>"),
    (
      #|local:Dot
      #|  local:Dot.Colour:
      #|    "1"
      #|  local:Dot.Value:
      #|    "2"
    ),
  )
}

///|
test "primitive element" {
  assert_eq(
    tree("<x:Int32>5</x:Int32>"),
    (
      #|x:Int32
      #|  directive x:_Initialization:
      #|    "5"
    ),
  )
}

///|
test "converter-backed collection item" {
  assert_eq(
    tree("<local:PointList><local:Point>1 2</local:Point></local:PointList>"),
    (
      #|local:PointList
      #|  directive x:_Items:
      #|    local:Point
      #|      directive x:_Initialization:
      #|        "1 2"
    ),
  )
}

///|
test "types with a parse function and enumerations are converted from text" {
  let context = fixture_context(more=[
    @schema.XamlTypeDefinition::new(local_uri, "Version").parse_function(text => {
      String(text)
    }),
    @schema.XamlTypeDefinition::new(local_uri, "Dock").enumeration(Int32, [
      ("Left", 0),
    ]),
  ])
  for name in ["Version", "Dock"] {
    assert_eq(
      tree("<local:\{name}>Left</local:\{name}>", context~),
      "local:\{name}\n  directive x:_Initialization:\n    \"Left\"",
    )
    assert_eq(
      tree("<local:\{name}></local:\{name}>", context~),
      "local:\{name}\n  directive x:_Initialization:\n    \"\"",
    )
  }
}

///|
test "empty element forms with a type converter" {
  assert_eq(
    tree("<local:Point></local:Point>"),
    (
      #|local:Point
      #|  directive x:_Initialization:
      #|    ""
    ),
  )
  assert_eq(tree("<local:Point/>"), "local:Point")
  assert_eq(tree("<x:Int32></x:Int32>"), "x:Int32")
  assert_eq(tree("<x:Object></x:Object>"), "x:Object")
  assert_eq(tree("<x:Int32/>"), "x:Int32")
  // A property element is content.
  assert_eq(
    tree("<local:Point><local:Point.X>1</local:Point.X></local:Point>"),
    (
      #|local:Point
      #|  local:Point.X:
      #|    "1"
    ),
  )
}

///|
test "empty element forms without a type converter" {
  assert_eq(tree("<local:Size></local:Size>"), "local:Size")
  assert_eq(tree("<local:Size/>"), "local:Size")
}

///|
test "content without a target" {
  assert_eq(
    tree("<local:Box>hello</local:Box>"),
    (
      #|local:Box
      #|  directive x:_UnknownContent:
      #|    "hello"
    ),
  )
  assert_eq(
    tree("<local:Shape>circle</local:Shape>"),
    (
      #|local:Shape
      #|  directive x:_UnknownContent:
      #|    "circle"
    ),
  )
  // Contiguous content shares one member.
  assert_eq(
    tree(
      "<local:Box>a<Button/>b<local:Box.Width>1</local:Box.Width>c</local:Box>",
    ),
    (
      #|local:Box
      #|  directive x:_UnknownContent:
      #|    "a"
      #|    Button
      #|    "b"
      #|  local:Box.Width:
      #|    "1"
      #|  directive x:_UnknownContent:
      #|    "c"
    ),
  )
}

///|
test "unknown types" {
  assert_eq(
    tree("<Panel><Slider Value=\"3\">a</Slider></Panel>"),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Slider
      #|          Slider.Value:
      #|            "3"
      #|          directive x:_UnknownContent:
      #|            "a"
    ),
  )
}

///|
test "a second child of a single content property starts the member again" {
  assert_eq(
    tree("<Button><Label/><Label/></Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    Label
      #|  Button.Content:
      #|    Label
    ),
  )
}

///|
test "reader state before the first node and after the last" {
  let reader = @reader.XamlTextReader::new(
    document("<Button/>"),
    fixture_context(),
  )
  assert_true(reader.node() is None)
  assert_true(reader.source_span() is None)
  while reader.read() {
    assert_true(reader.node() is Some(_))
    assert_true(reader.source_span() is Some(_))
  }
  assert_true(reader.node() is None)
  assert_true(reader.source_span() is None)
  assert_false(reader.read())
  assert_eq(reader.diagnostics().length(), 0)
}

///|
test "text in a writable collection content property with a type converter" {
  let context = fixture_context(more=[
    with_members(plain_type(local_type("Route"), content="Stops"), [
      ("Stops", local_type("PointCollection")),
    ]),
  ])
  assert_eq(
    tree("<local:Route>1 2</local:Route>", context~),
    (
      #|local:Route
      #|  local:Route.Stops:
      #|    "1 2"
    ),
  )
}

///|
test "the element after a text decides for a writable collection without a type converter" {
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Buttons>a<Button/></local:Shape.Buttons></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Buttons:
      #|    get object
      #|      directive x:_Items:
      #|        "a"
      #|        Button
    ),
  )
  // System.Xaml does not see an element behind its namespace declarations.
  assert_eq(
    tree(
      "<local:Shape><local:Shape.Buttons>a<Button xmlns:a=\"urn:a\"/></local:Shape.Buttons></local:Shape>",
    ),
    (
      #|local:Shape
      #|  local:Shape.Buttons:
      #|    "a"
      #|    get object
      #|      directive x:_Items:
      #|        xmlns:a=urn:a
      #|        Button
    ),
  )
}

///|
test "an empty element of an abstract type with a type converter" {
  let context = fixture_context(more=[
    plain_type(local_type("Figure"), converts=true).abstract_type(),
  ])
  assert_eq(
    tree("<local:Figure></local:Figure>", context~),
    (
      #|local:Figure
      #|  directive x:_Initialization:
      #|    ""
    ),
  )
}

///|
test "neither the name nor a directive forces the constructor, an attached event does" {
  let context = fixture_context(more=[
    with_members(plain_type(local_type("Mark"), converts=true), [
      ("Name", @schema.string_type),
    ]).aliased_member(Name, "Name"),
    plain_type(local_type("Mouse")).add_event_member(
      "Down",
      adder=(_, _, _, _, _) => (),
      attached=true,
    ),
  ])
  assert_eq(
    tree("<local:Mark Name=\"n\" x:Uid=\"u\">a</local:Mark>", context~),
    (
      #|local:Mark
      #|  directive x:_Initialization:
      #|    "a"
      #|  directive x:Uid:
      #|    "u"
      #|  local:Mark.Name:
      #|    "n"
    ),
  )
  assert_eq(
    tree("<local:Mark local:Mouse.Down=\"d\">a</local:Mark>", context~),
    (
      #|local:Mark
      #|  attached local:Mouse.Down:
      #|    "d"
      #|  directive x:_UnknownContent:
      #|    "a"
    ),
  )
}

///|
test "a property element does not force the constructor for the text before it" {
  assert_eq(
    tree("<local:Dot>1 2<local:Dot.Width>3</local:Dot.Width></local:Dot>"),
    (
      #|local:Dot
      #|  directive x:_Initialization:
      #|    "1 2"
      #|  local:Dot.Width:
      #|    "3"
    ),
  )
}
