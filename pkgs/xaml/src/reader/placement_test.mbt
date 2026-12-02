// Where property elements and their attributes are errors.

///|
test "an attribute on a property element" {
  expect_error(
    document("<Button><Button.Content Width=\"3\">OK</Button.Content></Button>"),
    "misplaced-attribute",
    "Width=\"3\"",
    names=["Width", "Button.Content"],
  )
  // Directives are no exception, and the first attribute is reported.
  expect_error(
    document("<Button><Button.Content x:Uid=\"1\" xmlns:a=\"urn:a\"/></Button>"),
    "misplaced-attribute",
    "x:Uid=\"1\"",
  )
}

///|
test "a prefix declared on a property element" {
  expect_error(
    document(
      "<Button><Button.Content xmlns:y=\"urn:y\"><y:Label/></Button.Content></Button>",
    ),
    "misplaced-attribute",
    "xmlns:y=\"urn:y\"",
    names=["xmlns:y", "Button.Content"],
  )
  expect_error(
    document("<Button><Button.Content xmlns=\"urn:y\" Width=\"3\"/></Button>"),
    "misplaced-attribute",
    "xmlns=\"urn:y\"",
  )
}

///|
test "a property element at the root" {
  expect_error(
    "<Button.Content xmlns=\"urn:ui\">OK</Button.Content>",
    "misplaced-property-element",
    "<Button.Content xmlns=\"urn:ui\">",
    names=["Button.Content"],
  )
}

///|
test "a property element inside a property element" {
  expect_error(
    document(
      "<Button><Button.Content><Button.Tag>x</Button.Tag></Button.Content></Button>",
    ),
    "misplaced-property-element",
    "<Button.Tag>",
    names=["Button.Tag", "Button.Content"],
  )
  // Also when the outer one holds items.
  expect_error(
    document(
      "<Panel><Panel.Children><Button/><Panel.Background/></Panel.Children></Panel>",
    ),
    "misplaced-property-element",
    "<Panel.Background/>",
  )
}

///|
test "a dotted name without a member name" {
  expect_error(
    document("<Button><Button./></Button>"),
    "malformed-member-name",
    "Button.",
  )
  expect_error(
    document("<Button Grid.=\"1\"/>"),
    "malformed-member-name",
    "Grid.",
  )
}
