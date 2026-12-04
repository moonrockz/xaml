///|
let x_ns : String = @nodes.xaml_language_namespace

///|
fn x_string() -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(x_ns, "String")
}

///|
/// The prefix lookup of the formatting scenario: `urn:ui` is the default namespace.
fn prefix_of(namespace_uri : String) -> String? {
  match namespace_uri {
    "urn:ui" => Some("")
    "urn:g" => Some("g")
    _ if namespace_uri == x_ns => Some("x")
    _ => None
  }
}

///|
/// The prefix resolver that matches `prefix_of`.
fn namespace_of(prefix : String) -> String? {
  match prefix {
    "" => Some("urn:ui")
    "g" => Some("urn:g")
    "x" => Some(x_ns)
    _ => None
  }
}

///|
test "a generic type name includes its type arguments" {
  let list = @nodes.XamlTypeName::new("urn:ui", "List")
  let of_string = @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[
    x_string(),
  ])
  assert_false(list == of_string)
  assert_true(
    of_string ==
    @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[x_string()]),
  )
  assert_eq(
    Hash::hash(of_string),
    Hash::hash(
      @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[x_string()]),
    ),
  )
  assert_eq(of_string.arity(), 1)
  assert_eq(list.arity(), 0)
}

///|
test "type arguments are copied" {
  let arguments = [x_string()]
  let name = @nodes.XamlTypeName::new(
    "urn:ui",
    "List",
    type_arguments=arguments,
  )
  arguments.push(x_string())
  assert_eq(name.type_arguments.length(), 1)
}

///|
test "format and parse a generic type name" {
  let name = @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[
    x_string(),
    @nodes.XamlTypeName::new("urn:g", "Gauge"),
  ])
  let text = name.to_text(prefix_of)
  assert_eq(text, "List(x:String, g:Gauge)")
  assert_eq(@nodes.XamlTypeName::parse(text, namespace_of), name)
  assert_eq(
    @nodes.XamlTypeName::parse(" List ( x:String ,g:Gauge ) ", namespace_of),
    name,
  )
}

///|
test "parse a list of type arguments" {
  let names = @nodes.XamlTypeName::parse_list(
    "x:String, List(x:String)", namespace_of,
  )
  assert_eq(names, [
    x_string(),
    @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[x_string()]),
  ])
}

///|
/// `List(List(...(x:String)...))` with `depth` levels of `List`.
fn nested_list(depth : Int32) -> @nodes.XamlTypeName {
  let mut name = x_string()
  for _ in 0..<depth {
    name = @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[name])
  }
  name
}

///|
test "a deeply nested generic name is compared, hashed, formatted and parsed" {
  let depth = 10000
  let first = nested_list(depth)
  let second = nested_list(depth)
  assert_true(first == second)
  assert_false(first == nested_list(depth - 1))
  assert_eq(Hash::hash(first), Hash::hash(second))
  let text = first.to_text(prefix_of)
  assert_eq(text.length(), depth * "List()".length() + "x:String".length())
  assert_true(@nodes.XamlTypeName::parse(text, namespace_of) == first)
  assert_eq(Compare::compare(first, second), 0)
  let shallower = nested_list(depth - 1)
  assert_true(Compare::compare(shallower, first) != 0)
  assert_eq(
    Compare::compare(shallower, first) < 0,
    Compare::compare(first, shallower) > 0,
  )
  let debug = @debug.to_string(first)
  assert_true(debug.has_prefix("{urn:ui}List({urn:ui}List("))
  assert_eq(debug, @debug.to_string(second))
}

///|
test "type names compare by namespace, name, then type arguments" {
  let list = @nodes.XamlTypeName::new("urn:ui", "List")
  let of_string = @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[
    x_string(),
  ])
  let of_two = @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[
    x_string(),
    x_string(),
  ])
  assert_true(Compare::compare(list, of_string) < 0)
  assert_true(Compare::compare(of_string, of_two) < 0)
  assert_true(Compare::compare(of_two, of_string) > 0)
  assert_true(
    Compare::compare(
      @nodes.XamlTypeName::new("urn:a", "Z"),
      @nodes.XamlTypeName::new("urn:b", "A"),
    ) <
    0,
  )
}

///|
/// The error that parsing `text` with `namespace_of` raises.
fn parse_error(text : String) -> @nodes.TypeNameError? {
  try @nodes.XamlTypeName::parse(text, namespace_of) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "malformed type name text" {
  guard parse_error("List(x:String")
    is Some(MalformedTypeName(text~, offset~, ..) as e) else {
    fail("expected malformed syntax")
  }
  assert_eq(text, "List(x:String")
  assert_eq(offset, 13)
  assert_true(e.message().contains("List(x:String"))
  guard parse_error("q:Gauge") is Some(UnknownTypeNamePrefix(prefix~, ..) as e) else {
    fail("expected an unknown prefix")
  }
  assert_eq(prefix, "q")
  assert_true(e.message().contains("\"q\""))
  guard parse_error("x:String[]") is Some(ArrayTypeName(text~) as e) else {
    fail("expected an array-rank suffix")
  }
  assert_eq(text, "x:String[]")
  assert_true(e.message().contains("x:String[]"))
  assert_true(e.message().contains("array"))
  assert_true(parse_error("List(x:String)[,]") is Some(ArrayTypeName(..)))
  let formatted : @nodes.TypeNameError? = try
    @nodes.XamlTypeName::new("urn:g", "Gauge").to_text(_ => None) |> ignore
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard formatted is Some(e) else { fail("expected a formatting error") }
  assert_eq(e, NoPrefixForNamespace(namespace_uri="urn:g"))
  assert_true(e.message().contains("urn:g"))
}

///|
test "other malformed type names" {
  for
    text in [
      "", "List()", "List(x:String,)", "List(x:String))", "x:", ":Name", "1List",
      "List x:String", "x:String, x:Int32",
    ] {
    assert_true(parse_error(text) is Some(MalformedTypeName(..)), msg=text)
  }
  // No default namespace in scope.
  let unprefixed : @nodes.TypeNameError? = try
    @nodes.XamlTypeName::parse("Button", _ => None) |> ignore
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard unprefixed is Some(UnknownTypeNamePrefix(prefix="", ..) as e) else {
    fail("expected no default namespace")
  }
  assert_true(e.message().contains("no default namespace"))
}
