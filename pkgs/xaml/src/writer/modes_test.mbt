// The output of both writer modes where they differ (design D26, difference 27). The line numbers are those of
// `XamlXmlWriter.cs` in dotnet/wpf, unless a comment names another file. Most outputs of the mode `SystemXaml` were
// compared with those of System.Xaml in .NET 10, except where a comment names a defect that is not copied.

///|
/// Check what each mode writes for `root` after the standard declarations. The output of `RoundTrip` has to be
/// read as the same nodes.
fn expect_modes(
  root : Array[@nodes.XamlNode],
  round_trip~ : String,
  system_xaml~ : String,
  context? : @schema.SchemaContext,
) -> Unit raise {
  expect_written(root, round_trip, context?)
  assert_eq(written(root, context?, mode=SystemXaml), system_xaml)
}

///|
/// Check that the mode `SystemXaml` fails for `root`, after the standard declarations, at the node `index` of
/// `root`.
fn expect_system_failure(
  root : Array[@nodes.XamlNode],
  index : Int32,
  names : Array[String],
  context? : @schema.SchemaContext,
) -> Unit raise {
  expect_failure(
    [..standard, ..root],
    standard.length() + index,
    names,
    context?,
    mode=SystemXaml,
  )
}

///|
/// A context with `EchoExtension`, which has a zero-parameter constructor and one for `Count`.
fn counting_context() -> @schema.SchemaContext raise {
  fixture_context(more=[countable_echo()])
}

///|
test "forms that both modes share" {
  let pen = ui("Pen")
  for
    entry in [
      (
        object(button, [prop(button, "Tag", [text("{a")])]),
        "<Button Tag=\"{}{a\"/>",
      ),
      (
        object(button, [prop(button, "Content", [text("a")])]),
        "<Button>a</Button>",
      ),
      (
        object(button, [prop(button, "Content", [text("")])]),
        "<Button Content=\"\"/>",
      ),
      (
        object(button, [prop(button, "Content", [label])]),
        "<Button><Label/></Button>",
      ),
      (
        object(pen, [
          prop(pen, "Tag", [object(@schema.null_extension_type, [])]),
        ]),
        "<Pen Tag=\"{x:Null}\"/>",
      ),
      (
        object(panel, [
          prop(panel, "Width", [text("1")]),
          prop(panel, "Child", [label]),
          prop(panel, "Children", [got([label])]),
        ]),
        "<Panel Width=\"1\"><Panel.Child><Label/></Panel.Child><Label/></Panel>",
      ),
      (
        object(button, [prop(button, "Content", [text("  OK")])]),
        "<Button xml:space=\"preserve\">  OK</Button>",
      ),
      (
        object(local_type("Holder"), [
          prop(local_type("Holder"), "Tags", [got([label])]),
        ]),
        "<local:Holder><local:Holder.Tags><Label/></local:Holder.Tags></local:Holder>",
      ),
      (
        object(local_type("Unknown", type_arguments=[ui("Label")]), [
          attached(ui("Grid"), "Span", [text("1")]),
        ]),
        "<local:Unknown x:TypeArguments=\"Label\" Grid.Span=\"1\"/>",
      ),
      // `:853-861`: an attached member of the type itself has no owner.
      (
        object(ui("Dock"), [attached(ui("Dock"), "Side", [text("1")])]),
        "<Dock Side=\"1\"/>",
      ),
    ] {
    expect_modes(entry.0, round_trip=entry.1, system_xaml=entry.1)
  }
}

///|
/// `TryContentPropertyInTryAttributesState.WriteObject` (`:1766-1772`): an object in the content property is not
/// tried in braces, so the positional parameter is expanded (`:1173-1186`).
test "extension in content" {
  let echo_a = echo([positional([text("a")])])
  expect_modes(
    object(button, [prop(button, "Content", [echo_a])]),
    round_trip="<Button Content=\"{local:Echo a}\"/>",
    system_xaml="<Button><local:Echo Count=\"a\"/></Button>",
    context=counting_context(),
  )
  // `:1179-1182`: the expansion needs a zero-parameter constructor.
  expect_system_failure(
    object(button, [prop(button, "Content", [echo_a])]),
    3,
    ["EchoExtension", "zero-argument"],
  )
}

///|
/// The states `InMember` and `InMemberAfterEndObject` go on with `InRecord` (`:987`), which has no attributes.
test "attributes after an element in both modes" {
  expect_modes(
    object(button, [
      prop(button, "Content", [text("OK")]),
      prop(button, "Tag", [echo([positional([text("a")])])]),
    ]),
    round_trip="<Button Content=\"OK\" Tag=\"{local:Echo a}\"/>",
    system_xaml="<Button>OK<Button.Tag><local:Echo Count=\"a\"/></Button.Tag></Button>",
    context=counting_context(),
  )
  expect_modes(
    object(button, [
      prop(button, "Content", [text("OK")]),
      prop(button, "Tag", [text("")]),
    ]),
    round_trip="<Button Content=\"OK\" Tag=\"\"/>",
    system_xaml="<Button>OK<Button.Tag></Button.Tag></Button>",
  )
  expect_modes(
    object(panel, [
      prop(panel, "Child", [label]),
      prop(panel, "Tag", [text("")]),
    ]),
    round_trip="<Panel Child=\"{Label}\" Tag=\"\"/>",
    system_xaml="<Panel><Panel.Child><Label/></Panel.Child><Panel.Tag></Panel.Tag></Panel>",
  )
}

///|
/// `:1187-1203`: an implicit directive and a collection directive end the attributes too.
test "construction directives in both modes" {
  let pen = ui("Pen")
  expect_modes(
    object(pen, [directive("Arguments", [label]), prop(pen, "Tag", [text("a")])]),
    round_trip="<Pen Tag=\"a\"><x:Arguments><Label/></x:Arguments></Pen>",
    system_xaml="<Pen><x:Arguments><Label/></x:Arguments><Pen.Tag>a</Pen.Tag></Pen>",
  )
  expect_modes(
    object(@schema.string_type, [
      directive("_Initialization", [text("b")]),
      directive("Uid", [text("a")]),
    ]),
    round_trip="<x:String x:Uid=\"a\">b</x:String>",
    system_xaml="<x:String>b<x:Uid>a</x:Uid></x:String>",
  )
  expect_modes(
    object(pen, [directive("Arguments", [text("a")])]),
    round_trip="<Pen><x:Arguments>a</x:Arguments></Pen>",
    system_xaml="<Pen><x:Arguments>a</x:Arguments></Pen>",
  )
}

///|
/// No state with an open member and no value overrides `WriteEndMember` (`:1223`, `:1578`, `:1682`, `:1725`).
test "members without values in both modes" {
  let arguments = object(button, [directive("Arguments", [])])
  expect_written(arguments, "<Button><x:Arguments/></Button>")
  expect_system_failure(arguments, 2, ["Arguments", "no value"])
  let content = object(button, [prop(button, "Content", [])])
  expect_written(content, "<Button><Button.Content/></Button>")
  expect_system_failure(content, 2, ["Content"])
}

///|
/// `InMemberAfterValue` (`:1416-1453`) has no `WriteValue`.
test "two texts in a row in both modes" {
  let root = object(local_type("StringList"), [
    directive("_Items", [text("a"), text("b")]),
  ])
  expect_failure([..standard, ..root], 6, ["one value"])
  expect_system_failure(root, 3, ["_Items", "two texts"])
}

///|
/// `XamlXmlWriter` does not know the order in which a reader gives attributes.
test "name alias in both modes" {
  let box = ui("Box")
  expect_modes(
    object(box, [prop(box, "Tag", [text("a")]), prop(box, "Name", [text("b")])]),
    round_trip="<Box Tag=\"a\"><Box.Name>b</Box.Name></Box>",
    system_xaml="<Box Tag=\"a\" Name=\"b\"/>",
  )
}

///|
/// `:1612-1617`: a generic extension is not tried in braces. A nested one gets its type arguments as the first
/// argument, because `WriteTypeArguments` (`:541-551`) writes a member.
test "generic extensions in both modes" {
  let wrap = local_type("WrapExtension", type_arguments=[@schema.string_type])
  expect_modes(
    tagged(object(wrap, [])),
    round_trip="<Button><Button.Tag><local:Wrap x:TypeArguments=\"x:String\"/></Button.Tag></Button>",
    system_xaml="<Button><Button.Tag><local:Wrap x:TypeArguments=\"x:String\"/></Button.Tag></Button>",
  )
  let nested = (members : Array[Array[@nodes.XamlNode]]) => {
    tagged(
      echo([prop(local_type("EchoExtension"), "Next", [object(wrap, members)])]),
    )
  }
  assert_eq(
    written(nested([]), mode=SystemXaml),
    "<Button Tag=\"{local:Echo Next={local:Wrap x:TypeArguments=x:String}}\"/>",
  )
  let pair = local_type("WrapExtension", type_arguments=[
    local_type("Pair", type_arguments=[button, button]),
  ])
  assert_eq(
    written(
      tagged(
        echo([
          prop(local_type("EchoExtension"), "Next", [
            object(pair, [prop(pair, "Foo", [text("a")])]),
          ]),
        ]),
      ),
      mode=SystemXaml,
    ),
    "<Button Tag=\"{local:Echo Next={local:Wrap x:TypeArguments=&quot;local:Pair(Button, Button)&quot;, Foo=a}}\"/>",
  )
  // Positional parameters cannot follow the type arguments, so the extensions get elements.
  expect_system_failure(nested([positional([text("a")])]), 5, ["no constructor"])
}

///|
/// `XamlMarkupExtensionWriter.cs`, `InMember.WriteStartObject` (`:555`) and `WriteNonPositionalParameterMember`
/// (`:396`).
test "braces in both modes" {
  let echo_type = local_type("EchoExtension")
  // The nested type is not a markup extension.
  expect_modes(
    tagged(echo([prop(echo_type, "Next", [label])])),
    round_trip="<Button><Button.Tag><local:Echo><local:Echo.Next><Label/></local:Echo.Next></local:Echo></Button.Tag></Button>",
    system_xaml="<Button><Button.Tag><local:Echo><local:Echo.Next><Label/></local:Echo.Next></local:Echo></Button.Tag></Button>",
  )
  // The owner of an attached member keeps its suffix in braces, and loses it in an element.
  let attached_size = attached(local_type("MakeExtension"), "Size", [text("1")])
  expect_modes(
    tagged(echo([attached_size])),
    round_trip="<Button Tag=\"{local:Echo local:Make.Size=1}\"/>",
    system_xaml="<Button Tag=\"{local:Echo local:MakeExtension.Size=1}\"/>",
  )
  expect_modes(
    object(button, [attached_size]),
    round_trip="<Button local:Make.Size=\"1\"/>",
    system_xaml="<Button local:Make.Size=\"1\"/>",
  )
}

///|
/// `XamlMarkupExtensionWriter.cs`, `LookupPrefix` (`:92` and `:109`), does not look for shadowed prefixes.
/// `:1145` does, so an attribute becomes an element.
test "shadowed prefixes of attributes in both modes" {
  let nodes = (members : Array[@nodes.XamlNode]) => {
    let nodes : Array[@nodes.XamlNode] = [
      declare_ns("a", "urn:local"),
      declare_ns("", "urn:other"),
      StartObject(local_type("ElementList")),
      StartMember(Directive(namespace_uri=language, name="_Items")),
      declare_ns("a", "urn:v"),
      declare_ns("u", "urn:ui"),
      StartObject(button),
      ..members,
    ]
    nodes
  }
  inspect(
    write_all(nodes(prop(button, "Tag", [echo([])])), mode=SystemXaml),
    content=(
      #|<a:ElementList xmlns="urn:other" xmlns:a="urn:local"><u:Button xmlns:a="urn:v" xmlns:u="urn:ui" Tag="{a:Echo}"/></a:ElementList>
    ),
  )
  inspect(
    write_all(
      nodes(attached(local_type("MakeExtension"), "Size", [text("1")])),
      mode=SystemXaml,
    ),
    content=(
      #|<a:ElementList xmlns="urn:other" xmlns:a="urn:local"><u:Button xmlns:a="urn:v" xmlns:u="urn:ui"><p:Make.Size xmlns:p="urn:local">1</p:Make.Size></u:Button></a:ElementList>
    ),
  )
}

///|
/// `WriteUndefinedNamespaces` (`:553`) would write an element `x:TypeArguments`, which a reader gives as a member
/// of a type without type arguments. Both modes write the attribute ("Generic type names").
test "missing prefix of type arguments in both modes" {
  let pair = local_type("Pair", type_arguments=[ui("Label"), ui("Label")])
  let nodes = [
    declare_ns("", "urn:other"),
    declare_ns("l", "urn:local"),
    ..object(pair, []),
  ]
  for mode in [@writer.RoundTrip, SystemXaml] {
    inspect(
      write_all(nodes, mode~),
      content=(
        #|<l:Pair xmlns="urn:other" xmlns:l="urn:local" xmlns:p="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:TypeArguments="p:Label, p:Label"/>
      ),
    )
  }
}

///|
/// `XamlMarkupExtensionWriter.cs`, `WriteString` (`:284`) and `FormatStringInCorrectSyntax` (`:255`).
test "arguments in quotation marks in both modes" {
  for
    entry in [
      ("{x:Null}", "&quot;{}{x:Null}&quot;", "&quot;{x:Null}&quot;"),
      ("a\tb", "&quot;a&#x9;b&quot;", "a&#x9;b"),
      ("a b", "&quot;a b&quot;", "&quot;a b&quot;"),
      ("a\\\"", "&quot;a\\\\\\&quot;&quot;", "&quot;a\\\\\\&quot;&quot;"),
      ("", "&quot;&quot;", "&quot;&quot;"),
    ] {
    expect_modes(
      tagged(echo([positional([text(entry.0)])])),
      round_trip="<Button Tag=\"{local:Echo \{entry.1}}\"/>",
      system_xaml="<Button Tag=\"{local:Echo \{entry.2}}\"/>",
    )
  }
  let context = fixture_context(more=[
    with_constructor(extension_type("EchoExtension"), [
      ("value", @schema.object_type),
    ]).add_member(
      "Value",
      value_type=@schema.object_type,
      constructor_argument="value",
      bracket_pairs=[('[', ']')],
      setter=(_, _) => (),
    ),
  ])
  expect_modes(
    tagged(echo([positional([text("a[b")])])),
    round_trip="<Button Tag=\"{local:Echo &quot;a[b&quot;}\"/>",
    system_xaml="<Button Tag=\"{local:Echo a[b}\"/>",
    context~,
  )
}

///|
/// `GetTypeName` (`:665-674`) always drops the suffix.
test "suffix in both modes" {
  let context = fixture_context(more=[
    extension_type("EchoExtension"),
    extension_type("Echo"),
    extension_type("Extension"),
  ])
  expect_modes(
    listed(echo([])),
    round_trip="<local:ElementList><local:EchoExtension/></local:ElementList>",
    system_xaml="<local:ElementList><local:Echo/></local:ElementList>",
    context=fixture_context(more=[
      extension_type("EchoExtension"),
      plain_type(local_type("Echo")),
    ]),
  )
  expect_modes(
    tagged(object(local_type("Echo"), [])),
    round_trip="<Button><Button.Tag><local:Echo/></Button.Tag></Button>",
    system_xaml="<Button Tag=\"{local:Echo}\"/>",
    context~,
  )
  let empty_stem = listed(object(local_type("Extension"), []))
  expect_written(
    empty_stem,
    "<local:ElementList><local:Extension/></local:ElementList>",
    context~,
  )
  expect_system_failure(empty_stem, 2, ["Extension", "XML name"], context~)
}

///|
/// `FindPrefix` (`:407-424`) declares a new prefix when the nearest one is shadowed.
test "shadowed prefix in both modes" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("a", "urn:ui"),
    declare_ns("", "urn:other"),
    StartObject(panel),
    StartMember(Member(owner=panel, name="Child")),
    declare_ns("b", "urn:ui"),
    StartObject(panel),
    StartMember(Member(owner=panel, name="Child")),
    declare_ns("b", "urn:v"),
    ..object(button, []),
  ]
  inspect(
    write_all(nodes),
    content=(
      #|<a:Panel xmlns="urn:other" xmlns:a="urn:ui"><a:Panel.Child><b:Panel xmlns:b="urn:ui"><b:Panel.Child><a:Button xmlns:b="urn:v"/></b:Panel.Child></b:Panel></a:Panel.Child></a:Panel>
    ),
  )
  inspect(
    write_all(nodes, mode=SystemXaml),
    content=(
      #|<a:Panel xmlns="urn:other" xmlns:a="urn:ui"><a:Panel.Child><b:Panel xmlns:b="urn:ui"><b:Panel.Child><p:Button xmlns:b="urn:v" xmlns:p="urn:ui"/></b:Panel.Child></b:Panel></a:Panel.Child></a:Panel>
    ),
  )
}

///|
/// `:1140-1153` and `WriteMemberAsElement` (`:811-827`): the property element declares the prefix of its name.
test "missing prefixes in both modes" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", "urn:ui"),
    ..object(button, [
      directive("Uid", [text("a")]),
      prop(button, "Tag", [text("b")]),
    ]),
  ]
  inspect(
    write_all(nodes),
    content=(
      #|<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:Uid="a" Tag="b"/>
    ),
  )
  inspect(
    write_all(nodes, mode=SystemXaml),
    content=(
      #|<Button xmlns="urn:ui"><x:Uid xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">a</x:Uid><Button.Tag>b</Button.Tag></Button>
    ),
  )
  // `XamlMarkupExtensionWriter.LookupPrefix` fails for a missing prefix, so the extension gets an element.
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", "urn:ui"),
    ..tagged(object(@schema.null_extension_type, [])),
  ]
  inspect(
    write_all(nodes),
    content=(
      #|<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Tag="{x:Null}"/>
    ),
  )
  inspect(
    write_all(nodes, mode=SystemXaml),
    content=(
      #|<Button xmlns="urn:ui"><Button.Tag><x:Null xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"/></Button.Tag></Button>
    ),
  )
}

///|
/// `DefinePrefix` (`:463-489`) knows only the prefixes before the name, and numbers the preferred one.
test "generated prefixes in both modes" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", "urn:other"),
    StartObject(panel),
    StartMember(Member(owner=panel, name="Child")),
    declare_ns("ui", "urn:v"),
    ..object(button, []),
  ]
  let context = fixture_context(prefixes=[("urn:ui", "ui")])
  inspect(
    write_all(nodes, context~),
    content=(
      #|<ui1:Panel xmlns="urn:other" xmlns:ui1="urn:ui"><ui1:Panel.Child><ui1:Button xmlns:ui="urn:v"/></ui1:Panel.Child></ui1:Panel>
    ),
  )
  inspect(
    write_all(nodes, context~, mode=SystemXaml),
    content=(
      #|<ui:Panel xmlns="urn:other" xmlns:ui="urn:ui"><ui:Panel.Child><ui1:Button xmlns:ui="urn:v" xmlns:ui1="urn:ui"/></ui:Panel.Child></ui:Panel>
    ),
  )
}

///|
/// `WriteStartAttribute` (`:880-890`) writes a name without a prefix when the prefix is empty.
test "directive under the default namespace in both modes" {
  let nodes : Array[@nodes.XamlNode] = [
    declare_ns("", language),
    ..object(@schema.string_type, [directive("Uid", [text("a")])]),
  ]
  expect_failure(nodes, 2, ["Uid"])
  // `DefinePrefix` gives the element the empty prefix also when the stream declares nothing.
  for nodes in [nodes, nodes[1:].to_owned()] {
    inspect(
      write_all(nodes, mode=SystemXaml),
      content=(
        #|<String xmlns="http://schemas.microsoft.com/winfx/2006/xaml" Uid="a"/>
      ),
    )
  }
}

///|
/// `WriteXmlSpaceOrThrow` (`:1325-1335`) and `FindFrameWithXmlSpacePreserve` (`:1337-1366`).
test "text in a property element in both modes" {
  let root = object(panel, [
    prop(panel, "Child", [label]),
    prop(panel, "Tag", [text("  a")]),
  ])
  expect_written(
    root, "<Panel xml:space=\"preserve\"><Panel.Child><Label/></Panel.Child><Panel.Tag>  a</Panel.Tag></Panel>",
  )
  expect_system_failure(root, 6, [
    "Tag", "xml:space=\"preserve\" cannot be written on a member",
  ])
}

///|
/// `WriteXmlSpace` (`:338-341`) writes an attribute, which an `XmlWriter` refuses after content and twice.
test "xml:space that cannot be added in both modes" {
  let after_content = object(button, [
    prop(button, "Tag", [label]),
    prop(button, "Content", [text("  a")]),
  ])
  expect_written(
    after_content, "<Button xml:space=\"preserve\"><Button.Tag><Label/></Button.Tag>  a</Button>",
  )
  expect_system_failure(after_content, 6, ["already has content"])
  let twice = object(button, [
    space("preserve"),
    prop(button, "Content", [text("  a")]),
  ])
  expect_written(twice, "<Button xml:space=\"preserve\">  a</Button>")
  expect_system_failure(twice, 5, ["already has the attribute xml:space"])
}

///|
/// `InMember.WriteValue` (`:1246-1323`) and `InMemberAfterValueWithSignificantWhitespace` (`:1460-1502`).
test "white space between items in both modes" {
  let run = object(ui("Run"), [])
  let line_break = object(ui("LineBreak"), [])
  for
    entry in [
      ([run, text("a ")], 6),
      ([run, text("a  b")], 6),
      ([run, text("a\nb"), run], 6),
    ] {
    expect_system_failure(inlines(entry.0), entry.1, ["first item"])
  }
  for
    entry in [
      // Only the round trip looks at elements that trim the white space around them.
      (
        [text("a "), line_break],
        "<Paragraph xml:space=\"preserve\">a <LineBreak/></Paragraph>",
        "<Paragraph>a <LineBreak/></Paragraph>",
      ),
      (
        [run, text("a  b")],
        "<Paragraph xml:space=\"preserve\"><Run/>a  b</Paragraph>",
        "",
      ),
      (
        [text("a "), run, text(" b"), run, text(" "), run],
        "<Paragraph>a <Run/> b<Run/> <Run/></Paragraph>",
        "<Paragraph>a <Run/> b<Run/> <Run/></Paragraph>",
      ),
      (
        [text(" a"), run],
        "<Paragraph xml:space=\"preserve\"> a<Run/></Paragraph>",
        "<Paragraph xml:space=\"preserve\"> a<Run/></Paragraph>",
      ),
      (
        [text("a ")],
        "<Paragraph xml:space=\"preserve\">a </Paragraph>",
        "<Paragraph xml:space=\"preserve\">a </Paragraph>",
      ),
      // `:1293-1310` writes the two texts above and below that start with a space twice.
      (
        [text(" a "), run],
        "<Paragraph xml:space=\"preserve\"> a <Run/></Paragraph>",
        "<Paragraph xml:space=\"preserve\"> a <Run/></Paragraph>",
      ),
    ] {
    expect_written(inlines(entry.0), entry.1)
    if entry.2 != "" {
      assert_eq(written(inlines(entry.0), mode=SystemXaml), entry.2)
    }
  }
  // `:1477-1487` adds the attribute to a property element.
  let spaced = plain_type(local_type("Spaced"))
  let context = fixture_context(more=[
    with_members(spaced, [("Other", local_type("InlineList"))]),
  ])
  assert_eq(
    written(
      object(local_type("Spaced"), [
        prop(local_type("Spaced"), "Other", [got([text("a ")])]),
      ]),
      context~,
      mode=SystemXaml,
    ),
    "<local:Spaced><local:Spaced.Other xml:space=\"preserve\">a </local:Spaced.Other></local:Spaced>",
  )
}

///|
/// `InMemberTryAttributesAfterValue.WriteObject` (`:1667-1679`): a text or an extension with another value after it is written in an element as it is.
test "text before an object in an unknown member in both modes" {
  let mixed = (first : Array[@nodes.XamlNode]) => {
    object(button, [prop(button, "Colour", [first, label])])
  }
  expect_modes(
    mixed(text("a")),
    round_trip="<Button><Button.Colour>a<Label/></Button.Colour></Button>",
    system_xaml="<Button><Button.Colour>a<Label/></Button.Colour></Button>",
  )
  expect_modes(
    mixed(text(" a")),
    round_trip="<Button xml:space=\"preserve\"><Button.Colour> a<Label/></Button.Colour></Button>",
    system_xaml="<Button><Button.Colour> a<Label/></Button.Colour></Button>",
  )
  expect_modes(
    mixed(object(@schema.null_extension_type, [])),
    round_trip="<Button><Button.Colour><x:Null/><Label/></Button.Colour></Button>",
    system_xaml="<Button><Button.Colour>{x:Null}<Label/></Button.Colour></Button>",
  )
}

///|
/// `WriteMemberAsAttribute` (`:829-867`) does not ask how a reader finds the name.
test "spellings of another member in both modes" {
  let grid = ui("Grid")
  let instance = object(grid, [attached(grid, "Row", [text("1")])])
  expect_failure([..standard, ..instance], 4, ["Row"])
  assert_eq(written(instance, mode=SystemXaml), "<Grid Row=\"1\"/>")
  let item = listed(
    echo([
      member_of(Directive(namespace_uri="urn:local", name="Count"), [text("1")]),
    ]),
  )
  expect_failure([..standard, ..item], 6, ["Count"])
  assert_eq(
    written(item, mode=SystemXaml),
    "<local:ElementList><local:Echo local:Count=\"1\"/></local:ElementList>",
  )
  let holder = local_type("Holder")
  let assigned = object(holder, [
    prop(holder, "Tags", [got([object(local_type("TagList"), [])])]),
  ])
  expect_failure([..standard, ..assigned], 5, ["Tags"])
  assert_eq(
    written(assigned, mode=SystemXaml),
    "<local:Holder><local:Holder.Tags><local:TagList/></local:Holder.Tags></local:Holder>",
  )
}

///|
/// `WriteMemberAsAttribute` writes the owner of an event too, paired or not (`:848-862`).
test "attached events in both modes" {
  let independent = event_context(definition => {
    definition
    .add_event_member("Click", adder=(_, _, _, _, _) => ())
    .add_event_member("Click", adder=(_, _, _, _, _) => (), attached=true)
  })
  let root = object(button, [
    attached(ui("ButtonBase"), "Click", [text("OnOk")]),
  ])
  expect_failure([..standard, ..root], 4, ["Click"], context=independent)
  assert_eq(
    written(root, context=independent, mode=SystemXaml),
    "<Button ButtonBase.Click=\"OnOk\"/>",
  )
}

///|
/// `InMemberTryAttributes.WriteObject` (`:1608-1627`) and the state `InRecord` do not ask where a directive is
/// allowed.
test "directives that are only attributes in both modes" {
  expect_modes(
    object(button, [directive("Uid", [label])]),
    round_trip="<Button x:Uid=\"{Label}\"/>",
    system_xaml="<Button><x:Uid><Label/></x:Uid></Button>",
  )
  let root = object(panel, [
    prop(panel, "Children", [got([label])]),
    directive("Uid", [text("a")]),
  ])
  assert_eq(written(root), "<Panel x:Uid=\"a\"><Label/></Panel>")
  assert_eq(
    written(root, mode=SystemXaml),
    "<Panel><Label/><x:Uid>a</x:Uid></Panel>",
  )
}

///|
/// `InMember.WriteValue` (`:1246-1323`) writes an empty text, which closes the start tag.
test "empty initialization text in both modes" {
  let empty = [directive("_Initialization", [text("")])]
  let point = object(local_type("Point"), empty)
  expect_modes(
    point,
    round_trip="<local:Point></local:Point>",
    system_xaml="<local:Point></local:Point>",
  )
  expect_failure([..standard, ..object(button, empty)], 5, ["initialization"])
  assert_eq(
    written(object(button, empty), mode=SystemXaml),
    "<Button></Button>",
  )
}

///|
/// `InRecordTryAttributes.WriteStartMember` (`:1131-1211`) writes a key where it comes.
test "key of an entry in both modes" {
  let map = local_type("Map")
  let make = object(local_type("MakeExtension"), [
    directive("Arguments", [text("a")]),
    directive("Key", [text("k")]),
  ])
  expect_modes(
    object(map, [prop(map, "Entries", [got([make])])]),
    round_trip="<local:Map><local:Make x:Arguments=\"a\" x:Key=\"k\"/></local:Map>",
    system_xaml="<local:Map><local:Make><x:Arguments>a</x:Arguments><x:Key>k</x:Key></local:Make></local:Map>",
  )
}

///|
test "errors that both modes share" {
  let failures : Array[(Array[@nodes.XamlNode], Int32, String)] = [
    (object(button, [prop(button, "Tag", [text("a\u{0}b")])]), 2, "U+0"),
    (object(button, [prop(button, "Width", [[Value(Int(1))]])]), 2, "only text"),
    (object(button, [prop(button, "Tag", [got([label])])]), 2, "Tag"),
    ([StartObject(button), EndMember], 1, "end member"),
    (
      object(button, [
        prop(button, "Tag", [text("a")]),
        prop(button, "Tag", [text("b")]),
      ]),
      4,
      "Tag",
    ),
  ]
  for failure in failures {
    let (root, index, name) = failure
    expect_failure([..standard, ..root], 3 + index, [name])
    expect_system_failure(root, index, [name])
  }
}

///|
/// `Dispose` (`:113-136`) drops a text that is not written yet. Both modes write it (difference 20).
test "closing with open frames in both modes" {
  for mode in [@writer.RoundTrip, SystemXaml] {
    let nodes : Array[@nodes.XamlNode] = [
      StartObject(button),
      StartMember(Member(owner=button, name="Tag")),
      Value(String("a")),
    ]
    assert_eq(written(nodes, mode~), "<Button Tag=\"a\"/>")
  }
}

///|
test "indentation in the mode SystemXaml" {
  let nested = object(panel, [
    prop(panel, "Child", [label]),
    prop(panel, "Children", [got([object(button, [])])]),
  ])
  assert_eq(
    written(nested, mode=SystemXaml, indent=true),
    "<Panel>\n  <Panel.Child>\n    <Label/>\n  </Panel.Child>\n  <Button/>\n</Panel>",
  )
  let root = object(panel, [
    space("preserve"),
    prop(panel, "Children", [got([nested])]),
  ])
  assert_eq(
    written(root, mode=SystemXaml, indent=true),
    written(root, mode=SystemXaml),
  )
}
