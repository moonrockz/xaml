///|
fn Scene::set(
  self : Scene,
  path : String,
  value : @dependency.AnyValue,
) -> Unit raise {
  self.ui.parse(path).set(@dependency.object_key.wrap(self.border), value)
}

///|
fn number(value : Int32) -> @dependency.AnyValue {
  @dependency.int_key.wrap(value)
}

///|
test "set" {
  let scene = Scene::new()
  scene.set("Child.Width", number(20))
  assert_eq(scene.panel.read_local_value(scene.width), Some(20))
  scene.set("Child.(Grid.Row)", number(2))
  assert_eq(scene.get("Child.(Grid.Row)"), "2")
  scene.set("Origin.X", number(4))
  assert_eq(scene.get("Origin.X"), "4")
  scene.set("Cells[1]", number(5))
  assert_eq(scene.border.get_value(scene.cells).cells, [10, 5, 12])
  scene.set("Child", child_key.wrap(None))
  assert_true(scene.border.get_value(scene.child) is None)
}

///|
test "a path that cannot be set changes nothing" {
  let scene = Scene::new()
  inspect(
    failure(() => scene.set(".", number(1))),
    content="the path `.` has no segment to set",
  )
  let cases : Array[(String, String)] = [
    ("Child.Height.A", "at `Height`: `Panel` has no such member"),
    ("Child.Height", "at `Height`: `Panel` has no such member"),
    ("Origin.Fixed", "at `Fixed`: it has no setter and is read-only"),
    ("Cells[a]", "at `[a]`: the argument \"a\" is no `Int` value: "),
  ]
  for case in cases {
    assert_true(
      failure(() => scene.set(case.0, number(1))).has_prefix(case.1),
      msg=case.0,
    )
  }
  scene.border.clear_value(scene.child)
  inspect(
    failure(() => scene.set("Child.Width", number(1))),
    content="at `Width`: the value before it is null",
  )
  assert_eq(scene.panel.get_value(scene.width), 10)
  assert_true(scene.border.get_value(scene.cells).log.is_empty())
}

///|
test "values of another type" {
  let scene = Scene::new()
  let text = @dependency.string_key.wrap("20")
  inspect(
    failure(() => scene.set("Child.Width", text)),
    content="a `String` value cannot be set on `Panel.Width`, which has `Int` values",
  )
  inspect(
    failure(() => scene.set("Origin.X", text)),
    content="at `X`: it has `Int` values, and cannot be set to a `String` value",
  )
  inspect(
    failure(() => scene.set("Cells[1]", text)),
    content="at `[1]`: it has `Int` values, and cannot be set to a `String` value",
  )
  assert_true(scene.border.get_value(scene.cells).log.is_empty())
}

///|
test "errors of the property are raised as they are" {
  let scene = Scene::new()
  inspect(
    failure(() => scene.set("Child.Width", number(-1))),
    content="-1 is not a valid value of `Panel.Width`",
  )
  assert_eq(scene.panel.get_value(scene.width), 10)
  inspect(
    failure(() => scene.set("Child.ActualWidth", number(1))),
    content="`Panel.ActualWidth` is read-only",
  )
  ignore(
    scene.panel.add_change_handler((_, _, _, _) => raise Failed("handler")),
  )
  assert_true(fails_with("handler", () => scene.set("Child.Width", number(20))))
  assert_eq(scene.panel.get_value(scene.width), 20)
}

///|
test "errors of a setter are raised as they are" {
  let scene = Scene::new()
  ignore(
    scene.border.get_value(scene.origin).changed.subscribe(() => {
      raise Failed("setter")
    }),
  )
  assert_true(fails_with("setter", () => scene.set("Origin.X", number(4))))
}
