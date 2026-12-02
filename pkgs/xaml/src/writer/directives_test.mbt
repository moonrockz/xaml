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
      "x:AsyncRecords=\"5\"", "x:ConnectionId=\"3\"", "x:ConnectionId=\"none\"",
      "x:Uid=\"u\"", "xml:lang=\"de\"", "xml:space=\"preserve\"",
    ] {
    trace.clear()
    ignore(load(context, "<Page \{directive} Title=\"Home\"/>"))
    assert_eq(trace, ["new Page", "Page.Title = \"Home\""])
  }
  trace.clear()
  // The content of these directives is not constructed.
  ignore(
    load(
      context, "<Page><x:Members><x:Property Name=\"Extra\" Type=\"x:String\"/></x:Members><x:ClassAttributes><Label/></x:ClassAttributes></Page>",
    ),
  )
  assert_eq(trace, ["new Page"])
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
