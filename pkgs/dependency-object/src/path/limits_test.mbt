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

///|
/// `many` objects, each of which is the `Child` of the one before it.
priv struct Chain {
  objects : Array[@dependency.DependencyObject]
  child : @dependency.DependencyProperty[@dependency.DependencyObject?]
  width : @dependency.DependencyProperty[Int32]
  path : @path.PropertyPath
}

///|
fn Chain::new() -> Chain raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Panel", registry~)
  let child = @dependency.register(
    "Child",
    owner,
    child_key,
    default_value=None,
    registry~,
  )
  let width = @dependency.register(
    "Width",
    owner,
    @dependency.int_key,
    default_value=1,
    registry~,
  )
  @path.register_optional(child_key, @dependency.object_key, registry~)
  let objects = Array::makei(many, _ => {
    @dependency.DependencyObject::new(owner, registry~)
  })
  for i in 1..<many {
    objects[i - 1].set_value(child, Some(objects[i]))
  }
  let path = @path.parse("Child.".repeat(many - 1) + "Width", registry~)
  { objects, child, width, path, }
}

///|
test "get and set through 100,000 objects" {
  let chain = Chain::new()
  let source = @dependency.object_key.wrap(chain.objects[0])
  chain.path.set(source, number(5))
  assert_eq(chain.objects[many - 1].get_value(chain.width), 5)
  assert_eq(chain.path.get(source).read(@dependency.int_key), Some(5))
}

///|
test "observe 100,000 objects" {
  let { objects, width, child, path, } = Chain::new()
  let log = []
  let observer = path.observe(@dependency.object_key.wrap(objects[0]), result => {
    log.push(result_text(result))
  })
  objects[many - 1].set_value(width, 2)
  // Everything after the second object is watched again.
  let second = objects[1].get_value(child)
  objects[1].clear_value(child)
  objects[1].set_value(child, second)
  objects[many - 1].set_value(width, 3)
  assert_eq(log, ["1", "2", "at `Child`: the value before it is null", "2", "3"])
  observer.dispose()
}
