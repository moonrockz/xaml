// The scenarios of `xaml-text-writer` on generic types, markup extensions and positional parameters.

///|
fn echo(members : Array[Array[@nodes.XamlNode]]) -> Array[@nodes.XamlNode] {
  object(local_type("EchoExtension"), members)
}

///|
fn positional(values : Array[Array[@nodes.XamlNode]]) -> Array[@nodes.XamlNode] {
  directive("_PositionalParameters", values)
}

///|
/// A `Button` with `value` in its member `Tag`.
fn tagged(value : Array[@nodes.XamlNode]) -> Array[@nodes.XamlNode] {
  object(button, [prop(button, "Tag", [value])])
}

///|
/// A list that holds `item`.
fn listed(item : Array[@nodes.XamlNode]) -> Array[@nodes.XamlNode] {
  object(local_type("ElementList"), [directive("_Items", [item])])
}

///|
/// The markup extension `EchoExtension` with a zero-parameter constructor, one for `Count` and the members
/// `members`.
fn countable_echo() -> @schema.XamlTypeDefinition {
  with_constructor(extension_type("EchoExtension"), [
    ("count", @schema.object_type),
  ])
  .add_constructor([], (_, _) => Null)
  .add_member(
    "Count",
    value_type=@schema.object_type,
    constructor_argument="count",
    setter=(_, _) => (),
  )
}

///|
test "generic elements" {
  let pair = local_type("Pair", type_arguments=[
    @schema.string_type, @schema.int32_type,
  ])
  expect_written(
    object(pair, []),
    "<local:Pair x:TypeArguments=\"x:String, x:Int32\"/>",
  )
  expect_written(
    object(pair, [prop(pair, "First", [label])]),
    "<local:Pair x:TypeArguments=\"x:String, x:Int32\"><local:Pair.First><Label/></local:Pair.First></local:Pair>",
  )
  let nested = local_type("Pair", type_arguments=[pair, button])
  expect_written(
    object(nested, []),
    "<local:Pair x:TypeArguments=\"local:Pair(x:String, x:Int32), Button\"/>",
  )
  expect_written(
    object(local_type("Unknown", type_arguments=[pair]), []),
    "<local:Unknown x:TypeArguments=\"local:Pair(x:String, x:Int32)\"/>",
  )
}

///|
test "type arguments declare their namespaces" {
  let pair = local_type("Pair", type_arguments=[
    @schema.string_type, @schema.int32_type,
  ])
  inspect(
    write_all(object(pair, [])),
    content=(
      #|<Pair xmlns="urn:local" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:TypeArguments="x:String, x:Int32"/>
    ),
  )
}

///|
test "inherited member in element syntax" {
  expect_written(
    tagged(label),
    "<Button><Button.Tag><Label/></Button.Tag></Button>",
  )
}

///|
test "escaped braces" {
  expect_written(tagged(text("{literal}")), "<Button Tag=\"{}{literal}\"/>")
  expect_written(tagged(text("{}a")), "<Button Tag=\"{}{}a\"/>")
}

///|
test "markup extensions in attributes" {
  expect_written(
    tagged(
      object(@schema.type_extension_type, [positional([text("local:Gauge")])]),
    ),
    "<Button Tag=\"{x:Type local:Gauge}\"/>",
  )
  expect_written(
    tagged(
      echo([
        positional([text("a, b")]),
        prop(local_type("EchoExtension"), "Next", [
          echo([positional([text("c")])]),
        ]),
      ]),
    ),
    "<Button Tag=\"{local:Echo &quot;a, b&quot;, Next={local:Echo c}}\"/>",
  )
  expect_written(
    tagged(
      echo([
        prop(local_type("EchoExtension"), "Count", [text("1")]),
        directive("Key", [text("k")]),
        attached(ui("Dock"), "Side", [text("Left")]),
      ]),
    ),
    "<Button Tag=\"{local:Echo Count=1, x:Key=k, Dock.Side=Left}\"/>",
  )
}

///|
test "arguments in quotation marks" {
  for
    entry in [
      ("", "&quot;&quot;"),
      (" a", "&quot; a&quot;"),
      ("a\tb", "&quot;a&#x9;b&quot;"),
      ("a'b", "&quot;a'b&quot;"),
      ("a\"b", "&quot;a\\&quot;b&quot;"),
      ("a\\b", "&quot;a\\\\b&quot;"),
      ("a=b", "&quot;a=b&quot;"),
      ("a}", "&quot;a}&quot;"),
      ("{x:Null}", "&quot;{}{x:Null}&quot;"),
      ("{}", "&quot;{}{}&quot;"),
      ("a[b", "a[b"),
    ] {
    expect_written(
      tagged(echo([positional([text(entry.0)])])),
      "<Button Tag=\"{local:Echo \{entry.1}}\"/>",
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
  expect_written(
    tagged(echo([positional([text("a[b")])])),
    "<Button Tag=\"{local:Echo &quot;a[b&quot;}\"/>",
    context~,
  )
  expect_written(
    tagged(echo([prop(local_type("EchoExtension"), "Value", [text("a[b]")])])),
    "<Button Tag=\"{local:Echo Value=&quot;a[b]&quot;}\"/>",
    context~,
  )
}

///|
test "names that braces would change" {
  let context = fixture_context(more=[
    extension_type("EchoExtension"),
    extension_type("Echo"),
  ])
  expect_written(
    tagged(object(local_type("Echo"), [])),
    "<Button><Button.Tag><local:Echo/></Button.Tag></Button>",
    context~,
  )
  expect_written(
    tagged(object(local_type("EchoExtension"), [])),
    "<Button Tag=\"{local:Echo}\"/>",
    context~,
  )
  expect_written(
    listed(object(local_type("EchoExtension"), [])),
    "<local:ElementList><local:EchoExtension/></local:ElementList>",
    context~,
  )
}

///|
test "generic extensions" {
  let wrap = local_type("WrapExtension", type_arguments=[@schema.string_type])
  expect_written(
    tagged(object(wrap, [])),
    "<Button><Button.Tag><local:Wrap x:TypeArguments=\"x:String\"/></Button.Tag></Button>",
  )
  expect_round_trip(
    "<Button Tag=\"{local:Wrap(x:String) a}\"/>", "<Button Tag=\"{local:Wrap(x:String) a}\"/>",
  )
  expect_round_trip(
    "<Button Tag=\"{'local:Pair(x:String, x:Int32)' a}\"/>", "<Button Tag=\"{&quot;local:Pair(x:String, x:Int32)&quot; a}\"/>",
  )
}

///|
test "names of markup extensions in element syntax" {
  expect_written(
    listed(object(@schema.array_extension_type, [])),
    "<local:ElementList><x:Array/></local:ElementList>",
  )
  let generic_echo = fixture_context(more=[
    extension_type("EchoExtension"),
    plain_type(local_type("Echo"), parameters=["T"]),
  ])
  expect_written(
    listed(object(local_type("EchoExtension"), [])),
    "<local:ElementList><local:Echo/></local:ElementList>",
    context=generic_echo,
  )
  expect_written(
    listed(object(local_type("Extension"), [])),
    "<local:ElementList><local:Extension/></local:ElementList>",
    context=fixture_context(more=[extension_type("Extension")]),
  )
}

///|
test "positional parameters in element syntax" {
  inspect(
    written(listed(object(@schema.reference_type, [positional([text("a")])]))),
    content=(
      #|<local:ElementList><x:Reference>a</x:Reference></local:ElementList>
    ),
  )
  inspect(
    written(
      listed(
        object(@schema.type_extension_type, [positional([text("local:Gauge")])]),
      ),
    ),
    content=(
      #|<local:ElementList><x:Type Type="local:Gauge"/></local:ElementList>
    ),
  )
  let context = fixture_context(more=[countable_echo()])
  let nodes = listed(echo([positional([echo([])])]))
  let output = written(nodes, context~)
  inspect(
    output,
    content=(
      #|<local:ElementList><local:Echo Count="{local:Echo}"/></local:ElementList>
    ),
  )
}

///|
test "positional parameters that cannot be expanded" {
  let fails = (
    definition : @schema.XamlTypeDefinition,
    values : Array[String],
    reasons : Array[String],
  ) => {
    let type_name = definition.type_name()
    expect_failure(
      [..standard, ..listed(object(type_name, [positional(values.map(text))]))],
      6,
      [type_name.name, ..reasons],
      context=fixture_context(more=[definition]),
    )
  }
  fails(countable_echo(), ["a", "b"], ["no constructor"])
  let read_only = with_constructor(extension_type("PadExtension"), [
    ("size", @schema.object_type),
  ]).add_member(
    "Size",
    value_type=@schema.object_type,
    constructor_argument="size",
    getter=_ => Null,
  )
  fails(read_only.add_constructor([], (_, _) => Null), ["1"], [
    "Size is read-only",
  ])
  let two = with_constructor(countable_echo(), [
    ("count", @schema.object_type),
    ("other", @schema.object_type),
  ]).add_member(
    "Other",
    value_type=@schema.object_type,
    constructor_argument="other",
    setter=(_, _) => (),
  )
  fails(two, ["1"], ["no constructor"])
  fails(
    with_constructor(extension_type("EchoExtension"), [
      ("value", @schema.object_type),
    ]),
    ["1"],
    ["no zero-argument constructor"],
  )
}
