// The order of attributes, and construction directives in element form that move ahead of the first
// instancing member.

///|
test "attribute order" {
  assert_eq(
    tree(
      "<local:Box Width=\"2\" Name=\"b\" x:Uid=\"u\" x:FactoryMethod=\"Make\"/>",
    ),
    (
      #|local:Box
      #|  directive x:FactoryMethod:
      #|    "Make"
      #|  directive x:Uid:
      #|    "u"
      #|  local:Box.Name:
      #|    "b"
      #|  local:Box.Width:
      #|    "2"
    ),
  )
}

///|
test "attributes of one kind keep their order" {
  assert_eq(
    tree(
      "<local:Box Height=\"1\" x:Uid=\"u\" Grid.Row=\"2\" xml:lang=\"en\" x:Colour=\"c\" xml:base=\"b\" Width=\"3\" x:Key=\"k\" x:Arguments=\"a\"/>",
    ),
    (
      #|local:Box
      #|  directive {http://www.w3.org/XML/1998/namespace}base:
      #|    "b"
      #|  directive x:Arguments:
      #|    "a"
      #|  directive x:Uid:
      #|    "u"
      #|  directive {http://www.w3.org/XML/1998/namespace}lang:
      #|    "en"
      #|  directive x:Key:
      #|    "k"
      #|  local:Box.Height:
      #|    "1"
      #|  attached Grid.Row:
      #|    "2"
      #|  directive x:Colour:
      #|    "c"
      #|  local:Box.Width:
      #|    "3"
    ),
  )
}

///|
test "construction directive element after attributes" {
  assert_eq(
    tree(
      "<Pen Thickness=\"2\"><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>",
    ),
    (
      #|Pen
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
      #|  Pen.Thickness:
      #|    "2"
    ),
  )
}

///|
test "construction directive element after a property element" {
  assert_eq(
    tree(
      "<Pen><Pen.Brush><local:Brush/></Pen.Brush><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>",
    ),
    (
      #|Pen
      #|  Pen.Brush:
      #|    local:Brush
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
    ),
  )
}

///|
test "construction directive element after implicit content" {
  assert_eq(
    tree(
      "<Panel><Button/><x:Arguments><x:Double>1</x:Double></x:Arguments></Panel>",
    ),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Button
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
    ),
  )
}

///|
test "construction directive element after directives" {
  assert_eq(
    tree(
      "<Pen x:Key=\"k\" x:Name=\"p\"><x:Arguments><x:Double>1</x:Double></x:Arguments></Pen>",
    ),
    (
      #|Pen
      #|  directive x:Key:
      #|    "k"
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "1"
      #|  directive x:Name:
      #|    "p"
    ),
  )
}

///|
test "several construction directive elements, up to the first instancing member" {
  assert_eq(
    tree(
      "<Pen Thickness=\"2\"><x:FactoryMethod>Make</x:FactoryMethod><x:Arguments>1</x:Arguments><Pen.Brush/><x:Arguments>2</x:Arguments></Pen>",
    ),
    (
      #|Pen
      #|  directive x:FactoryMethod:
      #|    "Make"
      #|  directive x:Arguments:
      #|    "1"
      #|  Pen.Thickness:
      #|    "2"
      #|  Pen.Brush:
      #|  directive x:Arguments:
      #|    "2"
    ),
  )
}

///|
test "a key element moves only after a construction directive element" {
  assert_eq(
    tree(
      "<Pen Thickness=\"2\"><x:Key>a</x:Key><x:Arguments>1</x:Arguments><x:Key>b</x:Key></Pen>",
    ),
    (
      #|Pen
      #|  directive x:Arguments:
      #|    "1"
      #|  directive x:Key:
      #|    "b"
      #|  Pen.Thickness:
      #|    "2"
      #|  directive x:Key:
      #|    "a"
    ),
  )
}

///|
test "initialization text moves ahead of attached members" {
  assert_eq(
    tree("<local:Point Grid.Row=\"1\">2</local:Point>"),
    (
      #|local:Point
      #|  directive x:_Initialization:
      #|    "2"
      #|  attached Grid.Row:
      #|    "1"
    ),
  )
}

///|
test "objects inside a moved directive keep their own order" {
  assert_eq(
    tree(
      "<Pen Thickness=\"1\"><x:Arguments><Pen Thickness=\"2\"><x:Arguments><local:Box Width=\"3\"/></x:Arguments></Pen></x:Arguments><Pen.Brush><Pen Thickness=\"4\"><x:Arguments/></Pen></Pen.Brush></Pen>",
    ),
    (
      #|Pen
      #|  directive x:Arguments:
      #|    Pen
      #|      directive x:Arguments:
      #|        local:Box
      #|          local:Box.Width:
      #|            "3"
      #|      Pen.Thickness:
      #|        "2"
      #|  Pen.Thickness:
      #|    "1"
      #|  Pen.Brush:
      #|    Pen
      #|      directive x:Arguments:
      #|      Pen.Thickness:
      #|        "4"
    ),
  )
}
