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
    of_string.hash(),
    @nodes.XamlTypeName::new("urn:ui", "List", type_arguments=[x_string()]).hash(),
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
  assert_eq(first.hash(), second.hash())
  let text = first.to_text(prefix_of)
  assert_eq(text.length(), depth * "List()".length() + "x:String".length())
  assert_true(@nodes.XamlTypeName::parse(text, namespace_of) == first)
}
