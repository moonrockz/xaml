// Generic type names: the `x:TypeArguments` directive.

///|
fn generic_types() -> Array[@schema.XamlTypeDefinition] {
  let item = @schema.type_parameter("T")
  [
    @schema.XamlTypeDefinition::new(local_uri, "Pair", type_parameters=[
      "K", "V",
    ]),
    @schema.XamlTypeDefinition::new(local_uri, "List", type_parameters=["T"])
    .add_namespace(ui)
    .collection((_, _) => (), item_type=item)
    |> with_members([("Capacity", @schema.int32_type), ("First", item)]),
  ]
}

///|
fn generic_context() -> @schema.SchemaContext raise {
  fixture_context(more=generic_types())
}

///|
test "element with type arguments" {
  let context = generic_context()
  assert_eq(
    tree(
      "<local:Pair x:TypeArguments=\"x:String, local:List(x:Int32)\"/>",
      context~,
    ),
    "local:Pair(x:String, local:List(x:Int32))",
  )
}

///|
test "type arguments are named by their identities" {
  let context = generic_context()
  // `List` is also in the default namespace, and the 2009 language types are the 2006 ones.
  assert_eq(
    tree(
      "<List x:TypeArguments=\"List(y:Null)\" xmlns:y=\"http://schemas.microsoft.com/winfx/2009/xaml\"/>",
      context~,
    ),
    (
      #|xmlns:y=http://schemas.microsoft.com/winfx/2009/xaml
      #|local:List(local:List(x:NullExtension))
    ),
  )
}

///|
test "a closed type has members and items" {
  let context = generic_context()
  assert_eq(
    tree(
      "<local:List Capacity=\"4\" x:TypeArguments=\"x:String\"><x:String>a</x:String></local:List>",
      context~,
    ),
    (
      #|local:List(x:String)
      #|  local:List(x:String).Capacity:
      #|    "4"
      #|  directive x:_Items:
      #|    x:String
      #|      directive x:_Initialization:
      #|        "a"
    ),
  )
}

///|
test "unknown type arguments make an unknown type" {
  let context = generic_context()
  assert_eq(
    tree(
      "<List x:TypeArguments=\"Slider(Button)\" Capacity=\"4\">a</List>",
      context~,
    ),
    (
      #|local:List(Slider(Button))
      #|  local:List(Slider(Button)).Capacity:
      #|    "4"
      #|  directive x:_UnknownContent:
      #|    "a"
    ),
  )
}

///|
test "type arguments on a non-generic type" {
  assert_eq(tree("<Button x:TypeArguments=\"x:String\"/>"), "Button(x:String)")
}

///|
test "a generic type without type arguments" {
  assert_eq(tree("<local:Pair/>", context=generic_context()), "local:Pair")
}

///|
test "malformed type arguments" {
  let context = generic_context()
  let expect = (text : String, names : Array[String]) => {
    expect_error(
      document("<local:Pair x:TypeArguments=\"\{text}\"/>"),
      "malformed-type-arguments",
      "x:TypeArguments=\"\{text}\"",
      names=["x:TypeArguments", ..names],
      context~,
    )
  }
  expect("x:String,", ["x:String,"])
  expect("", [])
  expect("x:String x:String", ["x:String x:String"])
  expect("List(x:String", ["List(x:String"])
  expect("q:List", ["\"q\""])
  expect("x:String[]", ["x:String[]"])
  expect("x:String, List(x:Int32[,])", ["List(x:Int32[,])"])
}

///|
test "a type argument without a default namespace" {
  let x = "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\""
  // `Button` is registered in `urn:ui` only.
  for declarations in ["xmlns:u=\"urn:ui\"", "xmlns:u=\"urn:ui\" xmlns=\"\""] {
    for
      argument in [
        ("Button", "{}Button"),
        (
          "Button(u:List(Button), x:String)", "{}Button(local:List({}Button), x:String)",
        ),
      ] {
      let text = "<u:List \{declarations} \{x} x:TypeArguments=\"\{argument.0}\"/>"
      let tree = document_tree(text, generic_context())
      assert_eq(
        tree.split("\n").last().unwrap_or(""),
        "local:List(\{argument.1})",
      )
      let name = @nodes.XamlTypeName::new("", "Button")
      expect_unknown_type(text, generic_context(), name, text)
    }
  }
}

///|
/// Declares the prefix `y` for the 2009 XAML language namespace.
let x_2009 : String = "xmlns:y=\"http://schemas.microsoft.com/winfx/2009/xaml\""

///|
test "type arguments with the prefixes of both XAML language namespaces" {
  let context = generic_context()
  for names in [("x", "y"), ("y", "x")] {
    let (first, second) = names
    let repeated = "\{second}:TypeArguments=\"x:Int32\""
    expect_error(
      document(
        "<local:List \{x_2009} \{first}:TypeArguments=\"x:String\" Capacity=\"1\" \{repeated}/>",
      ),
      "malformed-type-arguments",
      repeated,
      names=["\{first}:TypeArguments", "\{second}:TypeArguments"],
      context~,
    )
  }
}

///|
test "other directives with the prefixes of both XAML language namespaces" {
  // Both are in the node stream, as every member that is set twice, and loading reports the second one.
  for name in ["Name", "Key", "Uid", "FactoryMethod", "Shared"] {
    let directive = "directive x:\{name}:"
    assert_eq(
      tree("<local:Brush \{x_2009} x:\{name}=\"a\" y:\{name}=\"b\"/>"),
      "xmlns:y=http://schemas.microsoft.com/winfx/2009/xaml\nlocal:Brush\n  \{directive}\n    \"a\"\n  \{directive}\n    \"b\"",
    )
  }
}
