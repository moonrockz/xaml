// Markup extensions in attribute values: the syntax, the names, the limits and the ranges.

///|
/// `BindExtension`, of which `Path` can have `pairs`, with a constructor for each list of parameters.
fn bind_type(
  pairs : Array[(Char, Char)],
  constructors : Array[Array[String]],
) -> @schema.XamlTypeDefinition {
  let string = @schema.string_type
  let definition = @schema.XamlTypeDefinition::new(local_uri, "BindExtension")
    .add_member(
      "Path",
      value_type=string,
      bracket_pairs=pairs,
      constructor_argument="path",
    )
    .add_member("Source", value_type=string, constructor_argument="source")
    .add_member(
      "Converter",
      value_type=string,
      constructor_argument="converter",
    )
    .add_member("Mode", value_type=string)
    .add_constructor([], (_, _) => Null)
    .markup_extension((_, _) => Null)
  for parameters in constructors {
    ignore(
      definition.add_constructor(
        parameters.map(name => @schema.XamlParameter::new(name, string)),
        (_, _) => Null,
      ),
    )
  }
  definition
}

///|
/// The types of the `xaml-markup-extensions` fixtures and `more`.
fn markup_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  fixture_context(
    more=[
        with_members(plain_type(ui_type("Probe")), [
          ("Tag", @schema.object_type),
        ]),
        plain_type(local_type("Gauge")),
        extension_type("EchoExtension"),
      ] +
      more,
  )
}

///|
/// The tree of what the `Tag` of a `Probe` holds when its attribute is `value`.
fn tag(value : String, context? : @schema.SchemaContext) -> String raise {
  let context = match context {
    Some(context) => context
    None => markup_context()
  }
  let text = tree("<Probe Tag=\"\{value}\"/>", context~)
  guard text.strip_prefix("Probe\n  Probe.Tag:\n    ") is Some(held) else {
    fail(text)
  }
  held.replace_all(old="\n    ", new="\n").to_owned()
}

///|
/// The tree of the positional parameters of `{local:name arguments}`, which has no other members.
fn positional(
  name : String,
  arguments : String,
  context? : @schema.SchemaContext,
) -> String raise {
  let text = tag("{local:\{name} \{arguments}}", context?)
  let before = "local:\{name}Extension\n  directive x:_PositionalParameters:\n    "
  guard text.strip_prefix(before) is Some(held) else { fail(text) }
  held.replace_all(old="\n    ", new="\n").to_owned()
}

///|
/// Check that `value` is an error that covers all of it and has every text of `names` in its message.
fn expect_tag_error(
  value : String,
  names~ : Array[String] = [],
  code~ : String = "malformed-markup-extension",
  context? : @schema.SchemaContext,
) -> Unit raise {
  let context = match context {
    Some(context) => context
    None => markup_context()
  }
  expect_error(
    document("<Probe Tag=\"\{value}\"/>"),
    code,
    value,
    names~,
    context~,
  )
}

///|
test "positional, named and nested arguments" {
  assert_eq(
    tag("{local:Echo 'a, b', Count=2, Next={x:Null}}"),
    (
      #|local:EchoExtension
      #|  directive x:_PositionalParameters:
      #|    "a, b"
      #|  local:EchoExtension.Count:
      #|    "2"
      #|  local:EchoExtension.Next:
      #|    x:NullExtension
    ),
  )
  assert_eq(
    tag("{local:Echo {x:Null}, b, {local:Echo c}, Count=2}"),
    (
      #|local:EchoExtension
      #|  directive x:_PositionalParameters:
      #|    x:NullExtension
      #|    "b"
      #|    local:EchoExtension
      #|      directive x:_PositionalParameters:
      #|        "c"
      #|  local:EchoExtension.Count:
      #|    "2"
    ),
  )
}

///|
test "white space in a markup extension" {
  let expected =
    #|local:EchoExtension
    #|  directive x:_PositionalParameters:
    #|    "a b"
    #|    " c "
    #|  local:EchoExtension.Count:
    #|    "2"
  assert_eq(tag("{local:Echo a b,' c ',Count=2}"), expected)
  assert_eq(tag("{  local:Echo   a b  , ' c '  ,  Count  =  2  }"), expected)
  // The XML parser reads a line break in an attribute as a space.
  assert_eq(tag("{local:Echo\n  a b,\r\n  ' c ',\n\tCount=2\n}"), expected)
  // A line break from a character reference is white space around an argument too.
  assert_eq(tag("{local:Echo &#10;a b&#13;,' c '&#9;,Count=2}"), expected)
  assert_eq(positional("Echo", "a&#13;b"), "\"a\rb\"")
  // Only a space ends a type name, as in `MeScanner`.
  expect_tag_error("{local:Echo&#10;a}")
}

///|
test "quoted arguments" {
  assert_eq(positional("Echo", "'a, b=c}'"), "\"a, b=c}\"")
  assert_eq(positional("Echo", "''"), "\"\"")
  assert_eq(positional("Echo", "' '"), "\" \"")
  assert_eq(positional("Echo", "&quot;a'b&quot;"), "\"a'b\"")
  assert_eq(positional("Echo", "'a&quot;b'"), "\"a\"b\"")
  assert_eq(positional("Echo", "'a\\'b'"), "\"a'b\"")
  assert_eq(positional("Echo", "' {x:Null}'"), "\" {x:Null}\"")
}

///|
test "escapes with a backslash" {
  assert_eq(positional("Echo", "a\\,b\\=c\\}d\\\\e\\f"), "\"a,b=c}d\\ef\"")
  assert_eq(positional("Echo", "\\{x:Null\\}"), "\"{x:Null}\"")
  assert_eq(positional("Echo", "\\'a\\'"), "\"'a'\"")
  // The white space after the last backslash is trimmed first, as `MeScanner` does.
  assert_eq(positional("Echo", "a\\ "), "\"a\"")
  // Balanced braces need no escape.
  assert_eq(positional("Echo", "a{0}b"), "\"a{0}b\"")
}

///|
test "an attribute value that is not a markup extension" {
  assert_eq(tag("{}{0:N2}"), "\"{0:N2}\"")
  assert_eq(tag("{}"), "\"\"")
  assert_eq(tag("{}\\a"), "\"\\a\"")
  assert_eq(tag(" {x:Null}"), "\" {x:Null}\"")
  assert_eq(tag("a{x:Null}"), "\"a{x:Null}\"")
  assert_eq(tag(""), "\"\"")
  // Only an attribute value can be a markup extension.
  assert_eq(
    tree("<Button>{x:Null}</Button>"),
    (
      #|Button
      #|  Button.Content:
      #|    "{x:Null}"
    ),
  )
}

///|
test "an argument that begins with an escape is text" {
  let expected =
    #|local:EchoExtension
    #|  local:EchoExtension.Next:
    #|    "{x:Null}"
  assert_eq(tag("{local:Echo Next='{}{x:Null}'}"), expected)
  assert_eq(tag("{local:Echo Next={}{x:Null}}"), expected)
  assert_eq(positional("Echo", "{}{0:N2}"), "\"{0:N2}\"")
}

///|
test "quoted extensions" {
  assert_eq(
    tag("{local:Echo Next='{x:Null}'}"),
    (
      #|local:EchoExtension
      #|  local:EchoExtension.Next:
      #|    x:NullExtension
    ),
  )
  assert_eq(
    tag("{local:Echo Next='{local:Echo Next=\\'{x:Null}\\'}'}"),
    (
      #|local:EchoExtension
      #|  local:EchoExtension.Next:
      #|    local:EchoExtension
      #|      local:EchoExtension.Next:
      #|        x:NullExtension
    ),
  )
  assert_eq(
    tag("{local:Echo '{local:Echo a, Count=1}', b}"),
    (
      #|local:EchoExtension
      #|  directive x:_PositionalParameters:
      #|    local:EchoExtension
      #|      directive x:_PositionalParameters:
      #|        "a"
      #|      local:EchoExtension.Count:
      #|        "1"
      #|    "b"
    ),
  )
  // The quoted text is a markup extension of its own, so nothing can follow it.
  expect_tag_error("{local:Echo Next='{x:Null} '}")
  expect_tag_error("{local:Echo Next='{x:Null}a'}")
  expect_tag_error("{local:Echo Next='{x:Null'}")
  expect_tag_error("{local:Echo Next='{'}")
}

///|
test "directives and attached members can hold a markup extension" {
  assert_eq(
    tree(
      "<Probe x:Key=\"{x:Type Panel}\" Grid.Row=\"{x:Null}\"/>",
      context=markup_context(),
    ),
    (
      #|Probe
      #|  directive x:Key:
      #|    x:TypeExtension
      #|      directive x:_PositionalParameters:
      #|        "Panel"
      #|  attached Grid.Row:
      #|    x:NullExtension
    ),
  )
}

///|
test "named arguments" {
  for
    entry in [
      ("Count", "local:EchoExtension.Count"),
      ("local:Count", "local:EchoExtension.Count"),
      ("local:Echo.Count", "local:EchoExtension.Count"),
      ("local:EchoExtension.Count", "local:EchoExtension.Count"),
      ("Grid.Row", "attached Grid.Row"),
      ("x:Name", "directive x:Name"),
      // Names that nothing is registered as.
      ("Colour", "local:EchoExtension.Colour"),
      // `XamlContext.GetNoDotAttributeProperty` knows no namespace for the extension, so a prefixed name
      // becomes a directive.
      ("local:Colour", "directive local:Colour"),
      ("Grid.Span", "attached Grid.Span"),
      ("local:Echo.Span", "local:EchoExtension.Span"),
      ("x:Colour", "directive x:Colour"),
      ("x:Members", "unknown directive x:Members"),
    ] {
    assert_eq(
      tag("{local:Echo \{entry.0}=1}"),
      "local:EchoExtension\n  \{entry.1}:\n    \"1\"",
    )
  }
}

///|
test "a prefixed argument in any namespace of the extension" {
  let context = markup_context(more=[
    extension_type("SharedExtension").add_namespace(ui),
  ])
  assert_eq(
    tree(
      "<Probe xmlns:u=\"urn:ui\" Tag=\"{local:Shared u:Count=1}\"/>",
      context~,
    ),
    (
      #|xmlns:u=urn:ui
      #|Probe
      #|  Probe.Tag:
      #|    local:SharedExtension
      #|      local:SharedExtension.Count:
      #|        "1"
    ),
  )
}

///|
test "a named argument that is set twice" {
  assert_eq(
    tag("{local:Echo Count=1, local:EchoExtension.Count=2}"),
    (
      #|local:EchoExtension
      #|  local:EchoExtension.Count:
      #|    "1"
      #|  local:EchoExtension.Count:
      #|    "2"
    ),
  )
}

///|
test "malformed names and unbound prefixes" {
  let code = "undeclared-prefix"
  expect_tag_error("{local:Echo q:Grid.Row=1}", names=["\"q\""], code~)
  expect_tag_error("{local:Echo q:Count=1}", names=["\"q\""], code~)
  expect_tag_error("{q:Echo}", names=["\"q\""], code~)
  expect_tag_error("{local:Echo {q:Echo}}", names=["\"q\""], code~)
  for
    name in [
      "a b", "1a", "local:", ":Count", "a:b:c", ".Row", "Grid.", "Co\\unt",
    ] {
    expect_tag_error("{local:Echo \{name}=1}")
  }
  for name in ["1a", "local:", "x:b:c", "lo\\cal:Echo", "''", "local:Echo[]"] {
    expect_tag_error("{\{name}}")
  }
}

///|
test "names in braces" {
  // `NameExtension` comes first, of any kind.
  let both = markup_context(more=[extension_type("Echo")])
  assert_eq(tag("{local:Echo}", context=both), "local:EchoExtension")
  let ordinary = fixture_context(more=[
    with_members(plain_type(ui_type("Probe")), [("Tag", @schema.object_type)]),
    plain_type(local_type("EchoExtension")),
    extension_type("Echo"),
  ])
  assert_eq(tag("{local:Echo}", context=ordinary), "local:EchoExtension")
  assert_eq(tag("{local:EchoExtension}"), "local:EchoExtension")
  assert_eq(tag("{x:Null}"), "x:NullExtension")
  assert_eq(tag("{x:Type Panel}"), tag("{x:TypeExtension Panel}"))
  assert_true(tag("{x:Type Panel}").has_prefix("x:TypeExtension\n"))
  // A name without a prefix is in the default namespace.
  assert_eq(tag("{Panel}"), "Panel")
}

///|
test "names in braces without a default namespace" {
  // The results of `XamlXmlReader`, also when the namespace is declared away.
  for declarations in ["xmlns:a=\"urn:ui\"", "xmlns:a=\"urn:ui\" xmlns=\"\""] {
    let held = (value : String) => {
      let text = document_tree(
        "<a:Probe \{declarations} Tag=\"\{value}\"/>",
        markup_context(),
      )
      text.split("Probe.Tag:\n").last().unwrap_or("").to_owned()
    }
    assert_eq(held("{Panel}"), "    {}Panel")
    assert_eq(
      held("{Binding a, Path=b, Grid.Row=1, Next={Panel(a:Panel)}}"),
      (
        #|    {}Binding
        #|      directive x:_PositionalParameters:
        #|        "a"
        #|      {}Binding.Path:
        #|        "b"
        #|      attached {}Grid.Row:
        #|        "1"
        #|      {}Binding.Next:
        #|        {}Panel(Panel)
      ),
    )
  }
}

///|
test "an unknown type in braces" {
  assert_eq(tag("{local:Missing}"), "local:Missing")
  assert_eq(
    tag("{local:Missing a, Count=1}"),
    (
      #|local:Missing
      #|  directive x:_PositionalParameters:
      #|    "a"
      #|  local:Missing.Count:
      #|    "1"
    ),
  )
}

///|
test "type arguments in braces" {
  let context = markup_context(more=[
    extension_type("PickExtension", type_parameters=["T"]),
    extension_type("PairExtension", type_parameters=["A", "B"]),
  ])
  assert_eq(
    tag("{local:Pick(local:Echo) a}", context~),
    (
      #|local:PickExtension(local:EchoExtension)
      #|  directive x:_PositionalParameters:
      #|    "a"
    ),
  )
  // A space and a comma end a type name, so a name that has them needs quotes.
  assert_eq(
    tag("{'local:Pair(x:String, x:Int32)' Count=1}", context~),
    (
      #|local:PairExtension(x:String, x:Int32)
      #|  local:PairExtension(x:String, x:Int32).Count:
      #|    "1"
    ),
  )
  expect_tag_error("{local:Pair(x:String,x:Int32)}", context~)
  // Types are keyed by arity.
  assert_eq(tag("{local:Pick}", context~), "local:Pick")
}

///|
test "ordinary types in braces" {
  assert_eq(tag("{local:Gauge}"), "local:Gauge")
  assert_eq(
    tag("{local:Gauge 5}"),
    (
      #|local:Gauge
      #|  directive x:_PositionalParameters:
      #|    "5"
    ),
  )
}

///|
test "markup extensions that are not closed" {
  let names = ["local:Echo", "not closed"]
  expect_tag_error("{local:Echo a", names~)
  expect_tag_error("{local:Echo", names~)
  expect_tag_error("{local:Echo a,", names~)
  expect_tag_error("{local:Echo a, {x:Null}", names~)
  expect_tag_error("{local:Echo Count=", names~)
  expect_tag_error("{local:Echo Count=1", names~)
  expect_tag_error("{", names=["not closed"])
  expect_tag_error("{ ", names=["not closed"])
}

///|
test "misplaced quotation marks" {
  let names = ["quotation mark"]
  expect_tag_error("{local:Echo 'a}", names~)
  expect_tag_error("{local:Echo 'a\\'}", names~)
  expect_tag_error("{local:Echo a'b'}", names~)
  expect_tag_error("{local:Echo Count=a'b'}", names~)
}

///|
test "positional arguments after named ones" {
  expect_tag_error("{local:Echo Count=2, a}", names=["positional", "\"a\""])
  expect_tag_error("{local:Echo Count=2, 'a b'}", names=["\"a b\""])
  expect_tag_error("{local:Echo Count=2, {x:Null}}", names=["positional"])
}

///|
test "names that are missing" {
  expect_tag_error("{local:Echo =2}", names=["name", "\"=\""])
  expect_tag_error("{local:Echo a, =2}", names=["name", "\"=\""])
  for text in ["{ }", "{=a}", "{,a}", "{a=b}", "{{x:Null}}", "{{}}"] {
    expect_tag_error(text, names=["type name"])
  }
}

///|
test "text after a markup extension" {
  let names = ["after"]
  expect_tag_error("{x:Null} ", names~)
  expect_tag_error("{x:Null}a", names~)
  expect_tag_error("{x:Null}}", names~)
  expect_tag_error("{x:Null}{x:Null}", names~)
}

///|
test "arguments without a comma between them" {
  expect_tag_error("{local:Echo 'a' b}")
  expect_tag_error("{local:Echo 'a'b}")
  expect_tag_error("{local:Echo {x:Null} b}")
  expect_tag_error("{local:Echo 'Count'=2}")
  expect_tag_error("{local:Echo a=b=c}")
  expect_tag_error("{local:Echo Count='1' Next=2}")
  // A comma does not separate arguments inside braces, and cannot be there.
  expect_tag_error("{local:Echo a{b,c}}")
}

///|
test "commas without an argument" {
  // `MePullParser` takes commas after the first argument, and XamlX does too.
  let expected =
    #|local:EchoExtension
    #|  directive x:_PositionalParameters:
    #|    "a"
  assert_eq(tag("{local:Echo a,}"), expected)
  assert_eq(tag("{local:Echo a, ,}"), expected)
  let expected =
    #|local:EchoExtension
    #|  directive x:_PositionalParameters:
    #|    "a"
    #|  local:EchoExtension.Count:
    #|    "1"
  assert_eq(tag("{local:Echo a, , Count=1,}"), expected)
  // Only named arguments follow two commas.
  expect_tag_error("{local:Echo a, , b}", names=["\"b\""])
  expect_tag_error("{local:Echo , a}")
  expect_tag_error("{local:Echo ,}")
}

///|
test "a named argument without a value" {
  let names = ["Count", "value"]
  expect_tag_error("{local:Echo Count=}", names~)
  expect_tag_error("{local:Echo a, Count=}", names~)
  expect_tag_error("{local:Echo Count=, Next=2}", names~)
}

///|
test "bracket pairs of positional arguments" {
  let square = [('[', ']')]
  let context = (
    pairs : Array[(Char, Char)],
    constructors : Array[Array[String]],
  ) => markup_context(more=[bind_type(pairs, constructors)])
  assert_eq(
    tag(
      "{local:Bind Items[0,1], Mode=OneWay}",
      context=context(square, [["path"]]),
    ),
    (
      #|local:BindExtension
      #|  directive x:_PositionalParameters:
      #|    "Items[0,1]"
      #|  local:BindExtension.Mode:
      #|    "OneWay"
    ),
  )
  // No member has a pair.
  assert_eq(
    tag("{local:Bind Items[0,1], Mode=OneWay}", context=context([], [["path"]])),
    (
      #|local:BindExtension
      #|  directive x:_PositionalParameters:
      #|    "Items[0"
      #|    "1]"
      #|  local:BindExtension.Mode:
      #|    "OneWay"
    ),
  )
  // The longest constructor decides.
  assert_eq(
    positional(
      "Bind",
      "Items[0,1]",
      context=context(square, [["path"], ["source", "converter"]]),
    ),
    "\"Items[0\"\n\"1]\"",
  )
  // Each parameter has the pairs of its own member.
  assert_eq(
    positional(
      "Bind",
      "a[b, c[d,e]",
      context=context(square, [["source", "path"]]),
    ),
    "\"a[b\"\n\"c[d,e]\"",
  )
  // Text after the last parameter has the pairs of the last parameter.
  assert_eq(
    positional("Bind", "a, b[c,d]", context=context(square, [["path"]])),
    "\"a\"\n\"b[c,d]\"",
  )
}

///|
test "bracket pairs of named arguments" {
  let context = markup_context(more=[
    bind_type([('[', ']')], [["source", "converter"]]),
  ])
  assert_eq(
    tag("{local:Bind Path=Items[0,a=2], Mode=OneWay}", context~),
    (
      #|local:BindExtension
      #|  local:BindExtension.Path:
      #|    "Items[0,a=2]"
      #|  local:BindExtension.Mode:
      #|    "OneWay"
    ),
  )
  expect_tag_error("{local:Bind Mode=Items[0,1]}", names=["\"1]\""], context~)
  // The name as written counts, so a dotted or prefixed name has no pairs.
  for name in ["local:Bind.Path", "local:Path"] {
    expect_tag_error(
      "{local:Bind \{name}=Items[0,1]}",
      names=["\"1]\""],
      context~,
    )
  }
}

///|
test "text inside bracket pairs" {
  let context = markup_context(more=[
    bind_type([('[', ']'), ('(', ')')], [["path"]]),
  ])
  assert_eq(positional("Bind", "a[(b,c),d=e]", context~), "\"a[(b,c),d=e]\"")
  assert_eq(positional("Bind", "a[{b}'c]", context~), "\"a[{b}'c]\"")
  assert_eq(positional("Bind", "a[b\\]c]", context~), "\"a[b]c]\"")
  assert_eq(positional("Bind", "a]b", context~), "\"a]b\"")
  assert_eq(positional("Bind", "'a[b'", context~), "\"a[b\"")
  // The pairs belong to the extension that the text is an argument of.
  assert_eq(
    positional("Bind", "{local:Echo b[c,d]}", context~),
    (
      #|local:EchoExtension
      #|  directive x:_PositionalParameters:
      #|    "b[c"
      #|    "d]"
    ),
  )
  expect_tag_error(
    "{local:Bind Items[0, Mode=OneWay}",
    names=["\"[\"", "not closed"],
    context~,
  )
  expect_tag_error("{local:Bind Items[0)}", names=["\")\""], context~)
  expect_tag_error("{local:Bind Path=Items[0)}", names=["\")\""], context~)
}

///|
test "a parameter stands for a member of its name in any case" {
  let context = markup_context(more=[
    @schema.XamlTypeDefinition::new(local_uri, "PathExtension")
    .add_member("Path", value_type=@schema.string_type, bracket_pairs=[
      ('[', ']'),
    ])
    .add_constructor(
      [@schema.XamlParameter::new("path", @schema.string_type)],
      (_, _) => Null,
    )
    .markup_extension((_, _) => Null),
  ])
  assert_eq(positional("Path", "a[0,1]", context~), "\"a[0,1]\"")
}

///|
/// `depth` nested extensions. With `quoted` the second is in quotes.
fn nested_extensions(depth : Int32, quoted : Bool) -> String {
  let open = "{local:Echo Next="
  let inner = nested(
    open,
    "}",
    depth - (if quoted { 2 } else { 1 }),
    content="{x:Null}",
  )
  if quoted {
    "\{open}'\{inner}'}"
  } else {
    inner
  }
}

///|
test "nesting limit of markup extensions" {
  let context = markup_context()
  for quoted in [false, true] {
    let read = (depth : Int32, max_extension_depth : Int32?) => {
      let reader = @reader.XamlTextReader::new(
        document("<Probe Tag=\"\{nested_extensions(depth, quoted)}\"/>"),
        context,
        max_extension_depth?,
      )
      let (nodes, diagnostics) = drain(reader)
      if diagnostics.length() > 0 {
        return diagnostics.iter().map(d => d.code).join(" ")
      }
      let objects = nodes.filter(entry => entry.0 is StartObject(_)).length()
      "\{objects - 1} extensions"
    }
    assert_eq(read(128, None), "128 extensions")
    assert_eq(read(129, None), "extension-depth-limit")
    expect_tag_error(
      nested_extensions(129, quoted),
      code="extension-depth-limit",
      names=["128"],
      context~,
    )
    assert_eq(read(3, Some(3)), "3 extensions")
    assert_eq(read(4, Some(3)), "extension-depth-limit")
    assert_eq(read(3, Some(0)), "extension-depth-limit")
  }
}

///|
test "deeply nested markup extensions" {
  let depth = 10000
  let reader = @reader.XamlTextReader::new(
    document("<Probe Tag=\"\{nested_extensions(depth, false)}\"/>"),
    markup_context(),
    max_extension_depth=depth,
  )
  let open : Array[@nodes.XamlNodeKind] = []
  let mut objects = 0
  while reader.read() {
    guard reader.node() is Some(node) else { fail("no node") }
    match node {
      StartObject(_) => {
        objects += 1
        open.push(EndObject)
      }
      StartMember(_) => open.push(EndMember)
      EndObject | EndMember => assert_eq(open.pop(), Some(node.kind()))
      _ => ()
    }
  }
  assert_eq(reader.diagnostics().length(), 0)
  assert_eq(objects, depth + 1)
  assert_true(open.is_empty())
}

///|
/// The source text that each node of the value of `Tag` covers.
fn covered_by_tag(text : String) -> Array[String] raise {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(text, markup_context()),
  )
  assert_eq(diagnostics.length(), 0)
  let start = nodes
    .search_by(entry => entry.0 is StartMember(Member(name="Tag", ..)))
    .unwrap()
  nodes[start + 1:nodes.length() - 2].map(entry => {
    covered(text, entry.1.unwrap())
  })
}

///|
test "the nodes of a markup extension cover its parts" {
  assert_eq(
    covered_by_tag(
      document(
        "<Probe Tag=\"{local:Echo a b, {x:Null}, ' c', Count = 2 , Next={ x:Null }}\"/>",
      ),
    ),
    [
      "{local:Echo", "a b", "a b", "{x:Null", "}", " c", "a b", "Count", "2", "Count",
      "Next", "{ x:Null", "}", "Next", "}",
    ],
  )
  // Positions in the text of a quoted extension are not positions in the document.
  let quoted = "{local:Echo Next=\\'a\\'}"
  assert_eq(
    covered_by_tag(document("<Probe Tag=\"{local:Echo '\{quoted}'}\"/>")),
    ["{local:Echo", quoted, quoted, quoted, quoted, quoted, quoted, quoted, "}"],
  )
}

///|
test "a value with references gives its nodes the range of the value" {
  let value = "{local:Echo &lt;a, Count=1}"
  assert_eq(
    covered_by_tag(document("<Probe Tag=\"\{value}\"/>")),
    Array::make(8, value),
  )
}

///|
test "lines and columns in a markup extension" {
  let text = "<Probe xmlns=\"urn:ui\" xmlns:l=\"urn:local\"\r\n Tag=\"{l:Echo '😀',\r\n  b,\n\tCount=1}\"/>"
  let (nodes, _) = drain(@reader.XamlTextReader::new(text, markup_context()))
  let spans = nodes.filter_map(entry => {
    if entry.0 is Value(_) {
      entry.1
    } else {
      None
    }
  })
  assert_eq(spans.map(span => covered(text, span)), ["😀", "b", "1"])
  assert_eq(spans.map(span => (span.start.line, span.start.column)), [
    (2, 16),
    (3, 3),
    (4, 8),
  ])
  assert_eq(spans.map(span => (span.end.line, span.end.column)), [
    (2, 17),
    (3, 4),
    (4, 9),
  ])
}

///|
test "no node of an element with a malformed markup extension" {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(
      document("<Panel><Button/><Probe Tag=\"{x:Null\"/></Panel>"),
      markup_context(),
    ),
  )
  assert_eq(diagnostics.length(), 1)
  assert_false(
    nodes.iter().any(entry => entry.0 == StartObject(ui_type("Probe"))),
  )
}
