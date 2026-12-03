///|
test "dependency properties" {
  let scene = Scene::new()
  assert_eq(scene.get("Child.Width"), "10")
  let result = scene.ui
    .parse("Child.Width")
    .get(@dependency.object_key.wrap(scene.border))
  assert_eq(result.read(@dependency.int_key), Some(10))
  assert_eq(result.read(@dependency.string_key), None)
}

///|
test "registered members of values" {
  let scene = Scene::new()
  assert_eq(scene.get("Origin.X"), "3")
  assert_eq(scene.get("Cells[2]"), "12")
  assert_eq(scene.get("Cells[(sys:Int32)1]"), "11")
  // The object of a control that is a value.
  scene.border.get_value(scene.content).object.set_value(
    scene.ui.int("Width", "Button", 1),
    5,
  )
  assert_eq(scene.get("Content.Width"), "5")
  assert_eq(scene.get("Content.Label"), "\"OK\"")
}

///|
test "the source path gives the source" {
  let scene = Scene::new()
  guard scene.ui.parse(".").get(@dependency.object_key.wrap(scene.border))
    is Value(value) &&
    @dependency.object_key.unwrap(value) is Some(found) else {
    fail("no object")
  }
  assert_true(found == scene.border)
}

///|
test "a dependency property comes before registered members, and the value before its object" {
  let scene = Scene::new()
  let ui = scene.ui
  let registry = ui.registry
  let add = (type_ : String, name : String) => {
    @path.register_object_type(ui.owner(type_), registry~).add_property(
      name,
      @dependency.string_key,
      get=_ => "\{name} of \{type_}",
    )
  }
  ignore(ui.int("Tag", "Control", 1))
  ignore(ui.int("Size", "Control", 2))
  add("Control", "Tag")
  add("Control", "Label")
  add("Control", "Kind")
  add("Button", "Kind")
  let button = @path.register_value_type(button_key, registry~)
  button.add_property("Size", @dependency.string_key, get=_ => "of the value")
  assert_eq(scene.get("Content.Tag"), "1")
  assert_eq(scene.get("Content.Size"), "2")
  assert_eq(scene.get("Content.Label"), "\"OK\"")
  assert_eq(scene.get("Content.Kind"), "\"Kind of Button\"")
  assert_eq(scene.get("Content.(Control.Kind)"), "\"Kind of Control\"")
}

///|
test "the indexer of the value comes before that of its object, and a nearer type before its base" {
  let scene = Scene::new()
  let ui = scene.ui
  let registry = ui.registry
  let log = []
  for name in ["Shape", "Ellipse", "Control"] {
    @path.register_object_type(ui.owner(name), registry~).add_indexer(
      @path.string_parameter,
      @dependency.string_key,
      get=(_, text) => {
        log.push(name)
        "\{name} \{text}"
      },
    )
  }
  assert_eq(scene.get("Content[0]"), "\"Control 0\"")
  let button = @path.register_value_type(button_key, registry~)
  button.add_indexer(@path.int_parameter, @dependency.int_key, get=(_, i) => i)
  log.clear()
  assert_eq(scene.get("Content[0]"), "0")
  assert_true(log.is_empty())
  let ellipse = @dependency.DependencyObject::new(
    ui.owner("Ellipse"),
    registry~,
  )
  assert_eq(get_text(ui.parse("[0]"), ellipse), "\"Ellipse 0\"")
  assert_eq(log, ["Ellipse"])
}

///|
test "qualified dependency properties are read from any object" {
  let scene = Scene::new()
  let ui = scene.ui
  let button = scene.border.get_value(scene.content).object
  guard @dependency.lookup_property(
      ui.owner("Grid"),
      "Row",
      registry=ui.registry,
    )
    is Some(row) else {
    fail("no property")
  }
  row.set_value(button, @dependency.int_key.wrap(2))
  assert_eq(get_text(ui.parse("(Grid.Row)"), button), "2")
  assert_eq(scene.get("Content.(Grid.Row)"), "2")
  assert_eq(get_text(ui.parse("(Panel.Width)"), button), "0")
  assert_eq(scene.get("Child.(Panel.Width)"), "10")
}

///|
test "qualified registered properties are read from objects of their type" {
  let scene = Scene::new()
  let ui = scene.ui
  @path.register_object_type(ui.owner("Shape"), registry=ui.registry).add_property(
    "Label",
    @dependency.string_key,
    get=object => object.owner_type().name(),
  )
  let path = ui.parse("(Shape.Label)")
  let new_object = name => {
    @dependency.DependencyObject::new(ui.owner(name), registry=ui.registry)
  }
  assert_eq(get_text(path, new_object("Ellipse")), "\"Ellipse\"")
  inspect(
    get_text(path, new_object("Button")),
    content="at `(Shape.Label)`: `Button` does not derive from `Shape`",
  )
  inspect(
    scene.get("Caption.(Panel.Width)"),
    content="at `(Panel.Width)`: it needs a dependency object, and a `String` value has none",
  )
  inspect(
    scene.get("Origin.(Panel.Width)"),
    content="at `(Panel.Width)`: it needs a dependency object, and a `Point` value has none",
  )
}

///|
test "a path that does not end" {
  let scene = Scene::new()
  let ui = scene.ui
  let text = " Child . Height.A"
  guard ui.parse(text).get(@dependency.object_key.wrap(scene.border))
    is Failure(failure) else {
    fail("expected a failure")
  }
  assert_true(failure.reason is UnknownMember)
  assert_eq(failure.segment, 1)
  assert_eq(text[failure.start:failure.end], "Height")
  inspect(failure, content="at `Height`: `Panel` has no such member")
  for
    case in [
      (
        "Caption.Length", "at `Length`: a path cannot step into a `String` value, because the type is not registered",
      ),
      ("Origin.Y", "at `Y`: `Point` has no such member"),
      ("Origin[0]", "at `[0]`: `Point` has no such member"),
      ("Child[0]", "at `[0]`: `Panel` has no such member"),
      ("( Child )", "at `( Child )`: `Border` has no such member"),
      ("()", "at `()`: `Border` has no such member"),
      (
        "Cells[2, 3]", "at `[2,3]`: the number of arguments is 2, and the indexer takes 1",
      ),
      (
        "Cells[(sys:String)2]", "at `[(sys:String)2]`: the argument `(sys:String)2` is a `String` value, and the indexer takes a `Int` value",
      ),
    ] {
    assert_eq(scene.get(case.0), case.1)
  }
  assert_true(scene.border.get_value(scene.cells).log.is_empty())
}

///|
test "an error of a getter is a failure" {
  let scene = Scene::new()
  scene.border.set_value(scene.origin, Point::new(-1))
  guard scene.ui
    .parse("Origin.X")
    .get(@dependency.object_key.wrap(scene.border))
    is Failure({ reason: Raised(Failed("no X")), segment: 1, message, .. }) else {
    fail("expected the error of the getter")
  }
  inspect(message, content="at `X`: it cannot be read: no X")
}

///|
test "null" {
  let scene = Scene::new()
  scene.border.clear_value(scene.child)
  guard scene.ui.parse("Child").get(@dependency.object_key.wrap(scene.border))
    is Value(value) else {
    fail("expected a value")
  }
  assert_true(child_key.unwrap(value) is Some(None))
  for segment in ["Width", "(Panel.Width)", "[0]"] {
    let path = if segment is ['[', ..] {
      "Child\{segment}"
    } else {
      "Child.\{segment}"
    }
    guard scene.ui.parse(path).get(@dependency.object_key.wrap(scene.border))
      is Failure({ reason: NullValue, segment: 1, message, .. }) else {
      fail("expected a null value")
    }
    assert_eq(message, "at `\{segment}`: the value before it is null")
  }
}

///|
test "members of an optional value itself" {
  let scene = Scene::new()
  let optional = @path.register_value_type(
    child_key,
    registry=scene.ui.registry,
  )
  optional.add_property("HasValue", @dependency.bool_key, get=value => {
    value is Some(_)
  })
  let path = scene.ui.parse("Child.HasValue")
  let has_value = () => {
    path
    .get(@dependency.object_key.wrap(scene.border))
    .read(@dependency.bool_key)
  }
  assert_eq(has_value(), Some(true))
  scene.border.clear_value(scene.child)
  assert_eq(has_value(), Some(false))
}

///|
test "objects of another registry" {
  let scene = Scene::new()
  let other = Scene::new()
  let log = []
  @path.register_object_type(
    other.ui.owner("Button"),
    registry=other.ui.registry,
  ).add_indexer(@path.int_parameter, @dependency.int_key, get=(_, i) => {
    log.push(i)
    i
  })
  @path.register_value_type(button_key, registry=scene.ui.registry).add_indexer(
    @path.int_parameter,
    @dependency.int_key,
    get=(_, i) => {
      log.push(i)
      i
    },
  )
  let foreign = other.border.get_value(other.content)
  scene.border.set_value(scene.content, foreign)
  let expected = "the `Button` object belongs to \{other.ui.registry.id()}, and the path to \{scene.ui.registry.id()}"
  let row = scene.ui.parse("(Grid.Row)")
  assert_eq(get_text(row, foreign.object), "at `(Grid.Row)`: \{expected}")
  assert_eq(
    get_text(scene.ui.parse("[0]"), foreign.object),
    "at `[0]`: \{expected}",
  )
  assert_eq(scene.get("Content.(Grid.Row)"), "at `(Grid.Row)`: \{expected}")
  assert_eq(scene.get("Content[0]"), "at `[0]`: \{expected}")
  assert_true(log.is_empty())
}
