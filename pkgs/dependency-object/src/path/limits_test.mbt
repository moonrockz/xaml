///|
let many : Int32 = 100_000

///|
test "a path of 100,000 segments" {
  let text = Array::make(many, "Child").join(".")
  let path = @path.parse(text)
  assert_eq(path.segments().length(), many)
  assert_eq(path.print(), text)
  assert_eq(@path.parse(text), path)
  let indexers = "[0]".repeat(many)
  assert_eq(@path.parse(indexers).print(), indexers)
}

///|
test "100,000 parentheses around a name" {
  let name = "(".repeat(many - 1) + "Width" + ")".repeat(many - 1)
  let path = @path.parse("(\{name})")
  guard path.segments()[:] is [Property(found)] else { fail("not one name") }
  assert_eq(found, name)
  assert_eq(path.print(), "(\{name})")
  let error = try @path.parse("(".repeat(many)) catch {
    error => error.to_string()
  } noraise {
    _ => ""
  }
  assert_eq(error, "a parenthesis has no match, at [0, 100000) of the path")
}

///|
test "100,000 brackets in an argument" {
  let brackets = "[".repeat(many)
  let path = @path.parse("X[a[\{brackets}]]")
  guard path.segments()[:] is [_, Indexer([Text(found)])] else {
    fail("not one argument")
  }
  assert_eq(found, "a[\{brackets}]")
  assert_eq(@path.parse(path.print()), path)
}
