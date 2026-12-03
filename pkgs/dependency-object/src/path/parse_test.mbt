///|
test "names, white space and dots" {
  let ui = Ui::new()
  let path = ui.parse("Child.Width")
  assert_eq(describe(path), "\"Child\" \"Width\"")
  assert_eq(ui.parse(" .Child . Width "), path)
  for text in [".", "", "  ", " . "] {
    assert_eq(ui.parse(text).segments().length(), 0)
  }
  assert_eq(ui.read("Two words.Ünï"), "\"Two words\" \"Ünï\"")
  assert_true(ui.parse("Child.Height") != path)
  assert_true(ui.parse("Child") != path)
}

///|
test "indexers with and without a dot before them" {
  let ui = Ui::new()
  for text in ["Items[0]", "Items.[0]", "Items [0]", "Items . [ 0 ]"] {
    assert_eq(ui.read(text), "\"Items\" [\"0\"]")
  }
  assert_eq(ui.read("[0]"), "[\"0\"]")
  assert_eq(ui.read(".[0][1]"), "[\"0\"] [\"1\"]")
}

///|
test "a name in parentheses is the text between them" {
  let ui = Ui::new()
  assert_eq(ui.parse("(Width)"), ui.parse("Width"))
  assert_eq(ui.read("( Width )"), "\" Width \"")
  assert_true(ui.parse("( Width )") != ui.parse("Width"))
  assert_eq(ui.read("()"), "\"\"")
  assert_eq(ui.read("( )"), "\" \"")
  assert_eq(ui.read("(A[B]/C)"), "\"A[B]/C\"")
  assert_eq(ui.read("((Width))"), "\"(Width)\"")
  // Only a segment that has nothing but parentheses names an owner type.
  assert_eq(ui.read("A(B.C)"), "\"A(B.C)\"")
  // WPF does not mind a closing parenthesis that comes first.
  assert_eq(ui.read("A)(B"), "\"A)(B\"")
  assert_eq(ui.read("(2147483648)"), "\"2147483648\"")
  assert_true(ui.asked.is_empty())
}

///|
test "members of owner types" {
  let ui = Ui::new()
  let shape = @path.register_object_type(
    ui.owner("Shape"),
    registry=ui.registry,
  )
  shape.add_property("Label", @dependency.string_key, get=_ => "s")
  for
    case in [
      ("(Grid.Row)", "<Grid.Row>"),
      ("(local:Grid.Row)", "<Grid.Row>"),
      (" (  local:Grid . Row  ) ", "<Grid.Row>"),
      (
        "Background.(SolidColorBrush.Color)", "\"Background\" <SolidColorBrush.Color>",
      ),
      ("(Shape.Label)", "<Shape.Label registered>"),
      ("(Ellipse.Label)", "<Shape.Label registered>"),
      ("(Control.FontSize)", "<TextElement.FontSize>"),
      ("(Button.FontSize)", "<TextElement.FontSize>"),
    ] {
    assert_eq(ui.read(case.0), case.1)
  }
  assert_eq(ui.parse("(Ellipse.Label)"), ui.parse("(Shape.Label)"))
  assert_true(ui.parse("(Shape.Label)") != ui.parse("Label"))
}

///|
test "a dependency property comes before a registered property, and a nearer type before its base" {
  let ui = Ui::new()
  for name in ["Shape", "Ellipse"] {
    let type_ = @path.register_object_type(ui.owner(name), registry=ui.registry)
    type_.add_property("Label", @dependency.string_key, get=_ => name)
    type_.add_property("Size", @dependency.string_key, get=_ => name)
  }
  ignore(ui.int("Size", "Shape", 0))
  assert_eq(ui.read("(Ellipse.Label)"), "<Ellipse.Label registered>")
  assert_eq(ui.read("(Shape.Label)"), "<Shape.Label registered>")
  assert_eq(ui.read("(Ellipse.Size)"), "<Shape.Size>")
}

///|
test "types and members that do not exist" {
  let ui = Ui::new()
  inspect(
    ui.read("(Dock.Side)"),
    content="UnknownOwner [1, 10): there is no owner type `Dock`",
  )
  inspect(
    ui.read("A.( Grid.Span )"),
    content="UnknownProperty [4, 13): there is no property `Grid.Span`",
  )
  inspect(
    ui.read("(ui:Grid.Row)"),
    content="UnknownPrefix [1, 8): the prefix `ui` is not declared",
  )
}

///|
test "an owner type of another registry" {
  let ui = Ui::new()
  let other = Ui::new()
  let found = try
    @path.parse("(Grid.Row)", resolver=other.resolver(), registry=ui.registry)
  catch {
    @path.PathParseError(code=RegistryMismatch, start=1, end=9, message~) =>
      message
    error => raise error
  } noraise {
    _ => "no error"
  }
  inspect(
    found,
    content="`Grid` belongs to another registry, which has to be given as `registry~`",
  )
}

///|
test "paths are equal when what they name is" {
  let ui = Ui::new(prefixes=["local", "ui"])
  assert_eq(ui.parse("(local:Grid.Row)"), ui.parse("( ui:Grid . Row )"))
  assert_eq(ui.parse("(Control.FontSize)"), ui.parse("(TextElement.FontSize)"))
  assert_eq(ui.parse("Items[(a:Int32)1]"), ui.parse("Items[ (b:Int32)^ 1]"))
  assert_true(ui.parse("Items[(a:Int32)1]") != ui.parse("Items[(a:Int32)01]"))
  assert_true(ui.parse("Items[(a:Int32)1]") != ui.parse("Items[(a:String)1]"))
  assert_true(ui.parse("Items[(a:Int32)1]") != ui.parse("Items[1]"))
  assert_true(ui.parse("Items[1,2]") != ui.parse("Items[1]"))
  // The same names in another registry are other members.
  let other = Ui::new()
  assert_true(other.parse("(Grid.Row)") != ui.parse("(Grid.Row)"))
  assert_true(other.parse("Width") != ui.parse("Width"))
  assert_eq(ui.parse("Width").registry_id(), ui.registry.id())
}

///|
test "arguments of indexers" {
  let ui = Ui::new()
  for
    case in [
      ("ColorGrid[20, 30].Result", "\"ColorGrid\" [\"20\", \"30\"] \"Result\""),
      ("Items[ ]", "\"Items\" [\"\"]"),
      ("Items[,]", "\"Items\" [\"\", \"\"]"),
      ("Items[a b , c]", "\"Items\" [\"a b\", \"c\"]"),
      ("Lookup[key^  ]", "\"Lookup\" [\"key\"]"),
      ("Lookup[foo)]", "\"Lookup\" [\"foo)\"]"),
      ("Lookup[f(o)o]", "\"Lookup\" [\"f(o)o\"]"),
      ("[a[1],b]", "[\"a[1]\", \"b\"]"),
      ("Cells[f[1, 2] ]", "\"Cells\" [\"f[1, 2]\"]"),
      ("Cells[f[1 ]]", "\"Cells\" [\"f[1 ]\"]"),
      ("Cells[f[a[b]]", "\"Cells\" [\"f[a[b]\"]"),
      ("Lookup[a^,b^]]", "\"Lookup\" [\"a,b]\"]"),
      ("Lookup[f[^]]]", "\"Lookup\" [\"f[]]\"]"),
      ("Lookup[^ key^ ]", "\"Lookup\" [\" key \"]"),
      ("Lookup[^(sys:Int32)1]", "\"Lookup\" [\"(sys:Int32)1\"]"),
      ("Lookup[^^^a^😀]", "\"Lookup\" [\"^a😀\"]"),
    ] {
    assert_eq(ui.read(case.0), case.1)
  }
  assert_true(ui.asked.is_empty())
}

///|
test "arguments with a type" {
  let ui = Ui::new()
  for
    case in [
      ("Items[(sys:Int32)42]", "\"Items\" [Int32 \"42\" = 42]"),
      ("[(sys:Int32)1, key]", "[Int32 \"1\" = 1, \"key\"]"),
      ("[(sys:String)^ key^ ]", "[String \"key\" = \"key\"]"),
      ("[ (sys:String)a)b]", "[String \"a)b\" = \"a)b\"]"),
      ("[(sys:String)^ ]", "[String \"\" = \"\"]"),
      ("[(sys^:String)f[(]]", "[String \"f[(]\" = \"f[(]\"]"),
      ("Items[(Kind)x]", "\"Items\" [\"(Kind)x\"]"),
      ("Items[(Kind) x^ ]", "\"Items\" [\"(Kind) x \"]"),
    ] {
    assert_eq(ui.read(case.0), case.1)
  }
}

///|
test "parentheses without a type or without a value are text" {
  let ui = Ui::new()
  for
    case in [
      ("Items[(key)]", "(key)"),
      ("Items[(sys:Int32) ]", "(sys:Int32)"),
      ("Items[(2147483648)]", "(2147483648)"),
      // As Avalonia and MAUI.
      ("Items[()]", "()"),
      ("Items[()x]", "()x"),
      // Avalonia reads no other text, so these are as in WPF.
      ("Items[() x]", " x"),
      ("Items[ ()x]", "x"),
      ("Items[()^x]", "x"),
      ("Items[()a[1]]", "a[1]"),
    ] {
    assert_eq(ui.read(case.0), "\"Items\" [\{@debug.to_string(case.1)}]")
  }
  assert_eq(ui.read("[(),a]"), "[\"\", \"a\"]")
  assert_eq(ui.read("[a,()x]"), "[\"a\", \"x\"]")
  assert_true(ui.asked.is_empty())
}

///|
test "arguments that are no value of their type" {
  let ui = Ui::new()
  let text = ui.read("Items[(sys:Int32)forty]")
  assert_true(
    text.has_prefix(
      "ArgumentConversion [6, 22): \"forty\" is no `sys:Int32` value: ",
    ),
  )
  inspect(
    ui.read("Items[1,(ui:Kind)x]"),
    content="UnknownPrefix [9, 16): the prefix `ui` is not declared",
  )
  inspect(
    ui.read("Items[(sys:Other)x]"),
    content="UnknownArgumentType [7, 16): there is no type `sys:Other` for an argument",
  )
}

///|
test "malformed paths" {
  let ui = Ui::new()
  for
    case in [
      ("Items[0", "UnclosedIndexer [5, 7): an indexer has no `]`"),
      ("Lookup[key^", "UnclosedIndexer [6, 11): an indexer has no `]`"),
      ("[(a", "UnclosedIndexer [0, 3): an indexer has no `]`"),
      ("[(a^", "UnclosedIndexer [0, 4): an indexer has no `]`"),
      ("[a[]", "UnclosedIndexer [0, 4): an indexer has no `]`"),
      ("😀[0", "UnclosedIndexer [2, 4): an indexer has no `]`"),
      ("(Grid.Row", "UnmatchedParenthesis [0, 9): a parenthesis has no match"),
      ("A.B).C", "UnmatchedParenthesis [2, 4): a parenthesis has no match"),
      ("Items[0]Name", "PathSyntax [8, 9): `N` cannot be here"),
      ("Items[0] 😀", "PathSyntax [9, 11): `😀` cannot be here"),
      ("Items]", "PathSyntax [5, 6): `]` cannot be here"),
      ("]", "PathSyntax [0, 1): `]` cannot be here"),
      ("A.]", "PathSyntax [2, 3): `]` cannot be here"),
      ("X[a[[1]],b]", "PathSyntax [8, 9): `,` cannot be here"),
      ("Child..Width", "EmptySegment [6, 6): a segment has no name"),
      ("Child.", "EmptySegment [6, 6): a segment has no name"),
      ("..Child", "EmptySegment [1, 1): a segment has no name"),
      ("Items[]", "EmptyIndexer [5, 7): an indexer needs an argument"),
    ] {
    assert_eq(ui.read(case.0), case.1)
  }
}

///|
test "syntax that is not supported" {
  let ui = Ui::new()
  for
    case in [
      ("Items/Name", "[5, 6): `/`, the current item,"),
      ("/", "[0, 1): `/`, the current item,"),
      ("#view.Name", "[0, 1): `#` at the start of a segment"),
      ("A.#b", "[2, 3): `#` at the start of a segment"),
      ("(0).Name", "[0, 3): `(0)`, a path parameter,"),
      ("( +1 )", "[0, 6): `( +1 )`, a path parameter,"),
      ("Items[(0)]", "[6, 9): `(0)`, a path parameter,"),
      (
        "(local:Box(x:Int32).Value)", "[1, 19): `local:Box(x:Int32)`, a generic type,",
      ),
      (
        "Items[(x:List(x:Int32))a]", "[7, 21): `x:List(x:Int32`, a generic type,",
      ),
    ] {
    assert_eq(
      ui.read(case.0),
      "UnsupportedSyntax \{case.1} is not supported in a path",
    )
  }
  assert_true(ui.asked.is_empty())
}

///|
test "the default registry, without a resolver" {
  let path = @path.parse("Child.Items[0]")
  assert_eq(path.registry_id(), @dependency.PropertyRegistry::default().id())
  let error = try @path.parse("(Grid.Row)") catch {
    error => error
  } noraise {
    _ => fail("expected an error")
  }
  inspect(error, content="there is no owner type `Grid`, at [1, 9) of the path")
}
