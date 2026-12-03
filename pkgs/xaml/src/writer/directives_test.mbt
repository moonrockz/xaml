// Directives that the object writer ignores or sets as members.

///|
/// `Page` and `Label`, whose aliases are `Id` for `x:Uid` and `Language` for `xml:lang`.
fn directive_context(trace : Array[String]) -> @schema.SchemaContext raise {
  context_of([
    recorded_type(trace, ui("Page"), members=[("Title", @schema.string_type)]),
    recorded_type(trace, ui("Label"), members=[
      ("Id", @schema.int32_type),
      ("Language", @schema.string_type),
      ("Text", @schema.string_type),
    ])
    .aliased_member(Uid, "Id")
    .aliased_member(Lang, "Language"),
    recorded_type(trace, ui("SubLabel"), base=ui("Label")),
    recorded_type(trace, local_type("ViewModel")),
    @schema.XamlTypeDefinition::new("urn:local", "Numbers").add_static_member(
      "Eight",
      value=Int(8),
    ),
  ])
}

///|
test "compile-time directives" {
  let trace = []
  let context = directive_context(trace)
  ignore(
    load(
      context, "<Page x:ClassModifier=\"internal\" x:DataType=\"local:ViewModel\" x:CompileBindings=\"True\"/>",
    ),
  )
  assert_eq(trace, ["new Page"])
  for
    directive in [
      "x:FieldModifier=\"public\"", "x:Subclass=\"A.B\"", "x:Shared=\"False\"", "x:SynchronousMode=\"Async\"",
      "x:AsyncRecords=\"5\"", "x:ConnectionId=\"3\"", "x:ConnectionId=\" 0x10 \"",
      "x:Uid=\"u\"", "xml:lang=\"de\"", "xml:space=\"preserve\"",
    ] {
    trace.clear()
    ignore(load(context, "<Page \{directive} Title=\"Home\"/>"))
    assert_eq(trace, ["new Page", "Page.Title = \"Home\""])
  }
}

///|
test "invalid values of ignored directives" {
  let trace = []
  let context = directive_context(trace)
  for
    entry in [
      ("ConnectionId", "none"),
      ("ConnectionId", ""),
      ("ConnectionId", "2147483648"),
      ("AsyncRecords", "ten"),
      ("CompileBindings", "maybe"),
    ] {
    let (name, value) = entry
    trace.clear()
    expect_load_error(
      context,
      "<Page x:\{name}=\"\{value}\" Title=\"Home\"/>",
      [name, "\"\{value}\""],
      value,
    )
    assert_eq(trace, ["new Page"])
  }
}

///|
/// A directive of a program has the conversion of its type.
test "custom directives" {
  let trace = []
  let builder = @schema.SchemaContextBuilder::new()
    .add_directive("urn:local", "Count", value_type=@schema.int32_type)
    .add_directive("urn:local", "Note")
    .add_directive("urn:local", "Counts", item_type=@schema.int32_type)
    .add_type(recorded_type(trace, ui("Page")))
  let context = builder.build()
  ignore(
    load(
      context, "<Page local:Count=\"3\" local:Note=\"any\"><local:Counts><x:Int32>1</x:Int32><x:Int32>2</x:Int32></local:Counts></Page>",
    ),
  )
  assert_eq(trace, ["new Page"])
  expect_load_error(
    context,
    "<Page local:Count=\"some\"/>",
    ["Count", "\"some\""],
    "some",
  )
  expect_load_error(
    context,
    "<Page><local:Counts><Page/></local:Counts></Page>",
    ["Counts", "{\{language}}Int32", "Page"],
    "<Page/>",
  )
}

///|
/// The objects and markup extensions in a directive that nothing uses are created and evaluated as in a member.
test "objects in ignored directives" {
  let trace = []
  let context = directive_context(trace)
  let load = (text : String) => {
    trace.clear()
    ignore(load(context, text))
    trace.copy()
  }
  for
    value in [
      "{x:Null}", "{x:Static local:Numbers.Eight}", "{}{x:Static local:Numbers.Nine}",
    ] {
    assert_eq(load("<Page x:FieldModifier=\"\{value}\"/>"), ["new Page"])
  }
  expect_load_error(
    context,
    "<Page x:FieldModifier=\"{x:Static local:Numbers.Nine}\"/>",
    ["Nine"],
    "{x:Static",
  )
  assert_eq(
    load(
      "<Page><x:Code><Label Text=\"a\"/></x:Code><Page.Title>Home</Page.Title></Page>",
    ),
    ["new Page", "new Label", "Label.Text = \"a\"", "Page.Title = \"Home\""],
  )
  // Only text is converted.
  assert_eq(load("<Page><x:ConnectionId><Label/></x:ConnectionId></Page>"), [
    "new Page", "new Label",
  ])
  assert_eq(
    load(
      "<Page><x:ClassAttributes><Label/><x:Null/><x:Int32>1</x:Int32></x:ClassAttributes></Page>",
    ),
    ["new Page", "new Label"],
  )
  expect_load_error(
    context,
    "<Page><x:Code><Slider/></x:Code></Page>",
    ["unknown type", "Slider"],
    "<Slider/>",
  )
}

///|
test "members of a class" {
  let trace = []
  let context = directive_context(trace)
  ignore(
    load(
      context, "<Page><x:Members><x:Property Name=\"Extra\" Type=\"x:String\"/><x:Null/><x:Property Type=\"local:Unknown(Page)\" Modifier=\"public\"/></x:Members></Page>",
    ),
  )
  assert_eq(trace, ["new Page"])
  for
    entry in [
      ("<Label/>", "<Label/>"),
      ("text", "text"),
      ("<x:Int32>1</x:Int32>", "<x:Int32>"),
    ] {
    expect_load_error(
      context,
      "<Page><x:Members>\{entry.0}</x:Members></Page>",
      ["}Members takes a ", "{\{language}}Member"],
      entry.1,
    )
  }
  expect_load_error(
    context,
    "<Page><x:Members><x:Member Name=\"a\"/></x:Members></Page>",
    ["Member", "abstract"],
    "<x:Member Name=\"a\"/>",
  )
  expect_load_error(
    context,
    "<Page><x:Members><x:Property Type=\"z:Text\"/></x:Members></Page>",
    ["Type", "z:Text"],
    "z:Text",
  )
}

///|
test "white-space directive" {
  // `xml:space` does not create the object, and `xml:lang` does.
  let context = directive_context([])
  let late = (name : String) => {
    object(ui("Page"), [
      member_of(Directive(namespace_uri=@schema.xml_namespace, name~), [
        text("preserve"),
      ]),
      directive("Arguments", []),
    ])
  }
  ignore(load_nodes(context, late("space")))
  expect_node_error(context, late("lang"), 4, ["Arguments"])
}

///|
test "code directive" {
  let trace = []
  let context = directive_context(trace)
  ignore(
    load(
      context, "<Page><x:Code>void Run() {}</x:Code><Page.Title>Home</Page.Title></Page>",
    ),
  )
  assert_eq(trace, ["new Page", "Page.Title = \"Home\""])
  trace.clear()
  ignore(load(context, "<Page x:Code=\"void Run() {}\"/>"))
  assert_eq(trace, ["new Page"])
}

///|
test "aliased directives" {
  let trace = []
  let context = directive_context(trace)
  ignore(load(context, "<Label x:Uid=\"7\"/>"))
  ignore(load(context, "<SubLabel x:Uid=\"{x:Static local:Numbers.Eight}\"/>"))
  ignore(load(context, "<SubLabel xml:lang=\"de\"/>"))
  assert_eq(trace, [
    "new Label", "Label.Id = Int32 7", "new SubLabel", "SubLabel.Id = Int32 8", "new SubLabel",
    "SubLabel.Language = \"de\"",
  ])
  expect_load_error(
    context,
    "<Label x:Uid=\"seven\"/>",
    ["{urn:ui}Label", "Id", "\"seven\""],
    "seven",
  )
  // An aliased `x:Uid` creates the object.
  expect_node_error(
    context,
    object(ui("Label"), [
      directive("Uid", [text("7")]),
      directive("Arguments", []),
    ]),
    4,
    ["Arguments"],
  )
}

///|
test "directive and alias member" {
  let trace = []
  let context = directive_context(trace)
  let uid = directive("Uid", [text("7")])
  let id = prop(ui("Label"), "Id", [text("8")])
  let label = ui("Label")
  expect_node_error(context, object(label, [uid, id]), 4, ["{urn:ui}Label.Id"])
  expect_node_error(context, object(label, [id, uid]), 4, ["{urn:ui}Label.Id"])
  expect_load_error(
    context,
    "<Label xml:lang=\"de\" Text=\"a\" Language=\"en\"/>",
    ["{urn:ui}Label.Language"],
    "Language=\"en\"",
  )
  assert_eq(trace, [
    "new Label", "Label.Id = Int32 7", "new Label", "Label.Id = Int32 8", "new Label",
    "Label.Language = \"de\"", "Label.Text = \"a\"",
  ])
}
