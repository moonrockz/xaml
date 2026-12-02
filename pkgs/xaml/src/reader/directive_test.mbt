// Directives in attribute and element form, and where each is allowed.

///|
test "directive in element form" {
  assert_eq(
    tree(
      "<Thickness><x:Arguments><x:Double>4</x:Double></x:Arguments></Thickness>",
    ),
    (
      #|Thickness
      #|  directive x:Arguments:
      #|    x:Double
      #|      directive x:_Initialization:
      #|        "4"
    ),
  )
}

///|
test "an empty directive element" {
  let expected =
    #|Thickness
    #|  directive x:Arguments:
  assert_eq(tree("<Thickness><x:Arguments/></Thickness>"), expected)
  assert_eq(
    tree("<Thickness><x:Arguments></x:Arguments></Thickness>"),
    expected,
  )
}

///|
test "several objects in a directive element" {
  assert_eq(
    tree(
      "<Thickness><x:Arguments><x:Double/>2<local:Point xmlns:a=\"urn:a\"/></x:Arguments></Thickness>",
    ),
    (
      #|Thickness
      #|  directive x:Arguments:
      #|    x:Double
      #|    "2"
      #|    xmlns:a=urn:a
      #|    local:Point
    ),
  )
}

///|
test "a directive element does not force the constructor" {
  assert_eq(
    tree("<local:Dot><x:Key>k</x:Key>1 2</local:Dot>"),
    (
      #|local:Dot
      #|  directive x:Key:
      #|    "k"
      #|  directive x:_Initialization:
      #|    "1 2"
    ),
  )
}

///|
test "an object as a key" {
  assert_eq(
    tree(
      "<local:Table><Button><x:Key><x:Int32>5</x:Int32></x:Key></Button></local:Table>",
    ),
    (
      #|local:Table
      #|  directive x:_Items:
      #|    Button
      #|      directive x:Key:
      #|        x:Int32
      #|          directive x:_Initialization:
      #|            "5"
    ),
  )
}

///|
test "a directive element that is allowed only as an attribute" {
  expect_error(
    document("<Button><x:Name>ok</x:Name></Button>"),
    "misplaced-directive",
    "<x:Name>",
    names=["x:Name"],
  )
  expect_error(
    document("<Button><x:Uid/></Button>"),
    "misplaced-directive",
    "<x:Uid/>",
    names=["x:Uid"],
  )
  expect_error(
    document("<Button><xml:space>preserve</xml:space></Button>"),
    "misplaced-directive",
    "<xml:space>",
    names=["xml:space"],
  )
}

///|
test "a directive attribute that is allowed only as an element" {
  assert_eq(
    tree("<Panel x:Members=\"a\"/>"),
    (
      #|Panel
      #|  unknown directive x:Members:
      #|    "a"
    ),
  )
}

///|
test "an unknown directive" {
  assert_eq(
    tree("<Button x:Colour=\"Red\"/>"),
    (
      #|Button
      #|  directive x:Colour:
      #|    "Red"
    ),
  )
}

///|
test "an attribute on a directive element" {
  expect_error(
    document(
      "<Thickness><x:Arguments Mode=\"1\"><x:Double>4</x:Double></x:Arguments></Thickness>",
    ),
    "misplaced-attribute",
    "Mode=\"1\"",
    names=["Mode", "x:Arguments"],
  )
  expect_error(
    document("<Thickness><x:Arguments xmlns:a=\"urn:a\"/></Thickness>"),
    "misplaced-attribute",
    "xmlns:a=\"urn:a\"",
  )
}

///|
test "a directive element without an object element" {
  expect_error(
    document("<x:Arguments/>"),
    "misplaced-property-element",
    "<x:Arguments\{standard_declarations}/>",
    names=["x:Arguments"],
  )
  expect_error(
    document(
      "<Button><Button.Content><x:Key>a</x:Key></Button.Content></Button>",
    ),
    "misplaced-property-element",
    "<x:Key>",
    names=["x:Key", "Button.Content"],
  )
}

///|
test "data island" {
  for
    uri in [
      @nodes.xaml_language_namespace, @schema.xaml_language_namespace_2009,
    ] {
    expect_error(
      "<Button xmlns=\"urn:ui\" xmlns:x=\"\{uri}\"><Button.Tag><x:XData><data/></x:XData></Button.Tag></Button>",
      "unsupported-xdata",
      "x:XData",
      names=["x:XData", "not supported"],
    )
  }
}
