///|
/// The text of the path from `text`, which has to parse to an equal path and to have the same text then.
fn Ui::round_trip(self : Ui, text : String) -> String raise {
  let path = self.parse(text)
  let printed = path.print()
  let again = self.parse(printed)
  if again != path || describe(again) != describe(path) {
    fail(
      "\{@debug.to_string(text)} gives \{describe(path)}, and \{@debug.to_string(printed)} gives \{describe(again)}",
    )
  }
  assert_eq(again.print(), printed)
  printed
}

///|
test "print" {
  let ui = Ui::new(prefixes=["local", "ui"])
  for
    case in [
      ("", "."),
      (" .Child . Width ", "Child.Width"),
      ("(Child).Width", "Child.Width"),
      ("( Child ).Width", "( Child ).Width"),
      ("()", "()"),
      ("( ).Width", "( ).Width"),
      ("A(B.C)", "A(B.C)"),
      ("(A[B])", "(A[B])"),
      ("(A/B)", "(A/B)"),
      ("(#view)", "(#view)"),
      ("((Width))", "((Width))"),
      ("(A)(B)", "A)(B"),
      ("Items . [0] . [ 1 , 2 ]", "Items[0][1,2]"),
      ("Lookup[a^,b]", "Lookup[a^,b]"),
      ("Lookup[^ key^ ]", "Lookup[^ key^ ]"),
      ("Lookup[f[1,2]]", "Lookup[f^[1^,2^]]"),
      ("Items[ ]", "Items[ ]"),
      ("Items[()]", "Items[^(^)]"),
      ("Items[,]", "Items[,]"),
      ("Items[(key)]", "Items[^(key^)]"),
      ("Lookup[(sys:String)^ ]", "Lookup[(sys:String)^ ]"),
      ("Lookup[(sys:String)^ key^ ]", "Lookup[(sys:String)key]"),
      ("Lookup[(sys:String)a)b]", "Lookup[(sys:String)a^)b]"),
      ("( Control . FontSize )", "(Control.FontSize)"),
      ("(ui:Grid.Row)[0]", "(ui:Grid.Row)[0]"),
    ] {
    assert_eq(ui.round_trip(case.0), case.1)
  }
  inspect(ui.parse("Child.Width"), content="Child.Width")
}

///|
test "print with other names for the types" {
  let ui = Ui::new()
  let namer = @path.PathNamer::new(owner=owner => "ui:\{owner.name()}", argument_type=name => {
    "x:\{name}"
  })
  for
    case in [
      ("(local:Grid.Row)", "(ui:Grid.Row)"),
      ("(Control.FontSize).A", "(ui:TextElement.FontSize).A"),
      ("Items[(sys:Int32)42,a]", "Items[(x:Int32)42,a]"),
    ] {
    assert_eq(ui.parse(case.0).print_with(namer), case.1)
  }
}

///|
test "an error of the namer is raised" {
  let ui = Ui::new()
  let namer = @path.PathNamer::new(
    owner=owner => fail("no name for \{owner}"),
    argument_type=name => fail("no name for \{name}"),
  )
  for text in ["A.(Grid.Row)", "[(sys:Int32)1]"] {
    let raised = try ui.parse(text).print_with(namer) catch {
      Failure(_) => true
      error => raise error
    } noraise {
      _ => false
    }
    assert_true(raised)
  }
}
