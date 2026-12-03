// Markup compatibility: which branch of alternate content is read, and how alternate content must look.

///|
/// `content` in an `mc:AlternateContent` in a `Panel`.
fn alternate(content : String) -> String {
  "<Panel><mc:AlternateContent>\{content}</mc:AlternateContent></Panel>"
}

///|
/// Check the error of alternate content with `content`.
fn expect_alternate_error(
  content : String,
  part : String,
  names : Array[String],
) -> Unit raise {
  expect_marked_error(
    alternate(content),
    "malformed-alternate-content",
    part,
    names~,
  )
}

///|
test "selected branch" {
  let choice = "<mc:Choice Requires=\"v2\"><v2:Slider/></mc:Choice>"
  let understood = "<mc:Choice Requires=\"u\"><Label/></mc:Choice>"
  let second = "<mc:Choice Requires=\"u\"><Panel/></mc:Choice>"
  let fallback = "<mc:Fallback><Button/></mc:Fallback>"
  for
    entry in [
      (choice + understood + second + fallback, panel_tree(["Label"])),
      (choice + fallback, panel_tree(["Button"])),
      (choice, "Panel"),
      (understood, panel_tree(["Label"])),
    ] {
    let (content, expected) = entry
    assert_eq(marked_tree(alternate(content)), expected)
  }
  assert_eq(
    marked_tree(alternate(choice + fallback), understood_namespaces=["urn:v2"]),
    panel_tree(["{urn:v2}Slider"]),
  )
}

///|
test "alternate content in a property element" {
  inspect(
    marked_tree(
      "<Button><Button.Content><mc:AlternateContent><mc:Choice Requires=\"v2\"><v2:Icon/></mc:Choice><mc:Fallback>OK</mc:Fallback></mc:AlternateContent></Button.Content></Button>",
    ),
    content=(
      #|Button
      #|  Button.Content:
      #|    "OK"
    ),
  )
  // A branch can hold members.
  inspect(
    marked_tree(
      "<Button><mc:AlternateContent><mc:Choice Requires=\"u\"><Button.Tag>a</Button.Tag></mc:Choice></mc:AlternateContent>b</Button>",
    ),
    content=(
      #|Button
      #|  Button.Tag:
      #|    "a"
      #|  Button.Content:
      #|    "b"
    ),
  )
}

///|
test "text beside the branches" {
  let text = (prefix : String) => {
    button_text(
      marked_tree(
        "<Button>left <mc:AlternateContent> before <mc:Choice Requires=\"\{prefix}\"> inside </mc:Choice> after </mc:AlternateContent> right</Button>",
      ),
    )
  }
  assert_eq(text("u"), "left before inside after right")
  assert_eq(text("v2"), "left before after right")
}

///|
test "empty branches" {
  for
    content in [
      "<mc:Choice Requires=\"u\"/>", "<mc:Choice Requires=\"u\"></mc:Choice>", "<mc:Choice Requires=\"v2\"/><mc:Fallback/>",
      "<mc:Choice Requires=\"u\"/><mc:Fallback><Button/></mc:Fallback>",
    ] {
    assert_eq(marked_tree(alternate(content)), "Panel")
  }
}

///|
test "ignored and processed elements in alternate content" {
  let tree = (content : String) => {
    marked_tree(
      "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><mc:AlternateContent>\{content}</mc:AlternateContent></Panel>",
    )
  }
  let choice = "<mc:Choice Requires=\"u\"><Label/></mc:Choice>"
  let fallback = "<mc:Fallback><Button/></mc:Fallback>"
  let label = panel_tree(["Label"])
  assert_eq(tree("<d:Note/><d:Group>\{choice}</d:Group>"), label)
  // The choices and the fallback of all wrappers are those of one alternate content.
  assert_eq(
    tree(
      "<d:Group mc:Ignorable=\"v2\"><v2:Note/><d:Group>\{choice}</d:Group></d:Group><d:Group>\{fallback}</d:Group>",
    ),
    label,
  )
  // The branches in an element that goes are gone with it.
  assert_eq(tree("<d:Note>\{fallback}</d:Note>\{choice}"), label)
}

///|
test "alternate content in a branch" {
  let inner = "<mc:AlternateContent><mc:Choice Requires=\"v2\"/><mc:Fallback><Label/></mc:Fallback></mc:AlternateContent>"
  let expected = panel_tree(["Label", "Button"])
  for
    content in [
      "<mc:Choice Requires=\"u\">\{inner}<Button/></mc:Choice>",
      "<mc:Choice Requires=\"v2\"/><mc:Fallback>\{inner}<Button/></mc:Fallback>",
    ] {
    assert_eq(marked_tree(alternate(content)), expected)
  }
}

///|
test "branches outside alternate content" {
  let error = (text : String, part : String, name : String) => {
    expect_marked_error(text, "malformed-alternate-content", part, names=[
      name, "valid only in AlternateContent",
    ])
  }
  let choice = "<mc:Choice Requires=\"u\"/>"
  error("<Panel>\{choice}</Panel>", choice, "mc:Choice")
  error("<Panel><mc:Fallback/></Panel>", "<mc:Fallback/>", "mc:Fallback")
  // A branch is not alternate content.
  error(
    alternate("<mc:Choice Requires=\"u\">\{choice}</mc:Choice>"),
    choice,
    "mc:Choice",
  )
  error(
    alternate("<mc:Choice Requires=\"u\"><mc:Fallback/></mc:Choice>"),
    "<mc:Fallback/>",
    "mc:Fallback",
  )
}

///|
test "structure of alternate content" {
  let choice = "<mc:Choice Requires=\"v2\"/>"
  expect_alternate_error(
    "\{choice}<mc:Fallback/><mc:Choice Requires=\"u\"/>",
    "<mc:Choice Requires=\"u\"/>",
    ["mc:Choice", "cannot follow a Fallback"],
  )
  expect_alternate_error(
    "\{choice}<mc:Fallback/><mc:Fallback></mc:Fallback>",
    "<mc:Fallback>",
    ["only one Fallback"],
  )
  let no_choice = ["must contain one or more Choice elements"]
  expect_alternate_error(
    "<mc:Fallback><Button/></mc:Fallback>", "<mc:Fallback>", no_choice,
  )
  expect_alternate_error("", "<mc:AlternateContent>", no_choice)
  expect_marked_error(
    "<Panel><mc:AlternateContent/></Panel>",
    "malformed-alternate-content",
    "<mc:AlternateContent/>",
    names=no_choice,
  )
  let child = "is not a valid child of AlternateContent"
  for
    entry in [
      ("<Button/>", "Button"),
      ("<Button mc:MustUnderstand=\"u\"/>", "Button"),
      ("<v2:Slider/>", "v2:Slider"),
      ("<mc:AlternateContent/>", "mc:AlternateContent"),
      ("<mc:AlternateContent mc:Ignorable=\"d\"/>", "mc:AlternateContent"),
    ] {
    let (element, name) = entry
    expect_alternate_error("\{element}\{choice}", element, [name, child])
    expect_alternate_error("\{choice}\{element}", element, [name, child])
  }
  expect_marked_error(
    "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><mc:AlternateContent><d:Group><Button/></d:Group></mc:AlternateContent></Panel>",
    "malformed-alternate-content",
    "<Button/>",
    names=["Button", child],
  )
}

///|
test "element with lists of its own in alternate content" {
  // Its scope hides that of the alternate content, in WPF too.
  let choice = "<mc:Choice Requires=\"u\"><Label/></mc:Choice>"
  assert_eq(
    marked_tree(alternate("<Button mc:Ignorable=\"d\" d:Hint=\"a\"/>\{choice}")),
    panel_tree(["Button", "Label"]),
  )
  let inner = "<mc:Choice Requires=\"u\"/>"
  expect_alternate_error("<Panel mc:Ignorable=\"\">\{inner}</Panel>", inner, [
    "valid only in AlternateContent",
  ])
}

///|
test "attributes of a choice" {
  let missing = "must contain a Requires attribute"
  for
    tag in [
      "<mc:Choice>", "<mc:Choice mc:Requires=\"u\">", "<mc:Choice u:Requires=\"u\">",
    ] {
    expect_alternate_error("\{tag}<Button/></mc:Choice>", tag, [
      "mc:Choice", missing,
    ])
  }
  // Also after a choice that has won.
  let winner = "<mc:Choice Requires=\"u\"><Label/></mc:Choice>"
  expect_alternate_error(
    "\{winner}<mc:Choice><Button/></mc:Choice>",
    "<mc:Choice>",
    [missing],
  )
  let prefix = "must contain a valid namespace prefix"
  expect_alternate_error("<mc:Choice Requires=\" \"/>", "Requires=\" \"", [
    prefix,
  ])
  expect_alternate_error(
    "\{winner}<mc:Choice Requires=\"\"/>",
    "Requires=\"\"",
    [prefix],
  )
  assert_eq(
    marked_tree(alternate("\{winner}<mc:Choice Requires=\" \"/>")),
    panel_tree(["Label"]),
  )
}

///|
test "other attributes of branches" {
  let winner = "<mc:Choice Requires=\"u\"><Label/></mc:Choice>"
  for
    entry in [
      ("Order=\"1\"", "Order"),
      ("xmlns:q=\"urn:q\"", "xmlns:q"),
      ("xml:space=\"preserve\"", "xml:space"),
      ("x:Requires=\"u\"", "x:Requires"),
    ] {
    let (attribute, name) = entry
    let names = [name, "is not valid for mc:Choice"]
    expect_alternate_error(
      "<mc:Choice Requires=\"u\" \{attribute}/>",
      attribute,
      names,
    )
    expect_alternate_error(
      "\{winner}<mc:Choice \{attribute} Requires=\"q\"/>",
      attribute,
      names,
    )
    expect_alternate_error("\{winner}<mc:Fallback \{attribute}/>", attribute, [
      name, "is not valid for mc:Fallback",
    ])
  }
  // Ignored attributes and those of the alternate content itself have no effect.
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\"><mc:AlternateContent Order=\"1\" x:Key=\"a\" xmlns:w=\"urn:ui\" xml:space=\"preserve\"><mc:Choice Requires=\"w\" d:Hint=\"a\" mc:Ignorable=\"v2\" v2:Hint=\"b\"><w:Label v2:Hint=\"c\"/></mc:Choice><mc:Fallback d:Hint=\"d\"/></mc:AlternateContent></Panel>",
    ),
    panel_tree(["Label"]),
  )
}

///|
test "prefixes of a choice" {
  let fallback = "<mc:Fallback><Button/></mc:Fallback>"
  // The first namespace that is not understood ends the check.
  assert_eq(
    marked_tree(alternate("<mc:Choice Requires=\"v2 q\"/>\{fallback}")),
    panel_tree(["Button"]),
  )
  for requires in ["q", "u q"] {
    let attribute = "Requires=\"\{requires}\""
    expect_marked_error(
      alternate("<mc:Choice \{attribute}/>"),
      "undeclared-prefix",
      attribute,
      names=["\"q\""],
    )
  }
  let label = panel_tree(["Label"])
  for requires in ["u", " u  x ", "mc xml xmlns u"] {
    assert_eq(
      marked_tree(
        alternate(
          "<mc:Choice Requires=\"\{requires}\"><Label/></mc:Choice><mc:Choice Requires=\"q\"><v2:Slider/></mc:Choice>\{fallback}",
        ),
      ),
      label,
    )
  }
  // An ignorable namespace is not understood.
  assert_eq(
    marked_tree(
      "<Panel mc:Ignorable=\"d\"><mc:AlternateContent><mc:Choice Requires=\"d\"><Label/></mc:Choice>\{fallback}</mc:AlternateContent></Panel>",
    ),
    panel_tree(["Button"]),
  )
}

///|
test "alternate content at the root" {
  assert_eq(
    marked_tree(
      "<mc:AlternateContent><mc:Choice Requires=\"v2\"/><mc:Fallback><Button/></mc:Fallback></mc:AlternateContent>",
    ),
    "Button",
  )
  expect_marked_error(
    "<mc:AlternateContent><mc:Choice Requires=\"v2\"/></mc:AlternateContent>",
    "missing-root",
    "<mc:AlternateContent\{marked_declarations}>",
    names=[],
  )
}
