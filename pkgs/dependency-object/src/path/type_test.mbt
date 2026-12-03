///|
test "a type is registered for the paths of one registry" {
  let ui = Ui::new()
  let key : @dependency.ValueKey[Int32] = @dependency.ValueKey::new("Size")
  let size = @path.register_value_type(key, registry=ui.registry)
  size.add_property("Double", @dependency.int_key, get=value => 2 * value)
  let source = key.wrap(4)
  assert_eq(ui.parse("Double").get(source).read(@dependency.int_key), Some(8))
  inspect(
    result_text(@path.parse("Double").get(source)),
    content="at `Double`: a path cannot step into a `Size` value, because the type is not registered",
  )
}

///|
test "members are registered once" {
  let ui = Ui::new()
  let registry = ui.registry
  let add = point => {
    @path.PathType::add_property(point, "X", @dependency.int_key, get=(
      point : Point,
    ) => point.x)
  }
  add(@path.register_value_type(point_key, registry~))
  inspect(
    failure(() => add(@path.register_value_type(point_key, registry~))),
    content="`Point.X` is registered for paths already",
  )
  let row = @path.register_value_type(row_key, registry~)
  let index = () => {
    row.add_indexer(@path.int_parameter, @dependency.int_key, get=(row, i) => {
      row.cells[i]
    })
  }
  index()
  inspect(
    failure(() => index()),
    content="the indexer of `Row` is registered for paths already",
  )
  inspect(
    failure(() => row.add_property("", @dependency.int_key, get=_ => 0)),
    content="a property of `Row` needs a name",
  )
  @path.register_optional(child_key, @dependency.object_key, registry~)
  inspect(
    failure(() => {
      @path.register_optional(child_key, @dependency.object_key, registry~)
    }),
    content="the inner value of `DependencyObject?` is registered already",
  )
}

///|
test "the members of dependency objects belong to their types" {
  let ui = Ui::new()
  inspect(
    failure(() => {
      @path.register_value_type(@dependency.object_key, registry=ui.registry)
    }),
    content="the members of dependency objects are registered for their owner types, with `register_object_type`",
  )
  inspect(
    failure(() => @path.register_object_type(ui.owner("Shape"))),
    content="`Shape` belongs to another registry, which has to be given as `registry~`",
  )
}

///|
test "a property of the control that has the object" {
  let ui = Ui::new()
  let registry = ui.registry
  let shape = @path.register_object_type(ui.owner("Shape"), registry~)
  shape.add_property("Label", @dependency.string_key, get=object => {
    guard object.host().bind(host => button_key.unwrap(host)) is Some(button) else {
      raise Failed("the shape has no host")
    }
    button.label
  })
  for owner in ["Shape", "Ellipse"] {
    let object = @dependency.DependencyObject::new(ui.owner(owner), registry~)
    object.set_host(button_key.wrap({ object, label: "s", }))
    assert_eq(get_text(ui.parse("Label"), object), "\"s\"")
    assert_eq(get_text(ui.parse("(Shape.Label)"), object), "\"s\"")
    object.release_host()
    let result = ui.parse("Label").get(@dependency.object_key.wrap(object))
    inspect(
      result_text(result),
      content="at `Label`: it cannot be read: the shape has no host",
    )
  }
}

///|
test "an indexer with two parameters" {
  let ui = Ui::new()
  let key : @dependency.ValueKey[Map[(String, Int32), Int32]] = @dependency.ValueKey::by_identity(
    "Table",
  )
  let table = @path.register_value_type(key, registry=ui.registry)
  table.add_indexer(
    @path.string_parameter.then(@path.int_parameter),
    @dependency.int_key,
    get=(table, at) => table.get_or_default(at, -1),
    set=(table, at, value) => table[at] = value,
  )
  let source = key.wrap(Map([(("a", 1), 5)]))
  let path = ui.parse("[a, (sys:Int32)1]")
  assert_eq(path.get(source).read(@dependency.int_key), Some(5))
  path.set(source, @dependency.int_key.wrap(6))
  assert_eq(ui.parse("[a,1]").get(source).read(@dependency.int_key), Some(6))
  inspect(
    result_text(ui.parse("[a]").get(source)),
    content="at `[a]`: the number of arguments is 1, and the indexer takes 2",
  )
  inspect(
    result_text(ui.parse("[a,b]").get(source))
    .split(":")
    .take(2)
    .collect()
    .join(":"),
    content="at `[a,b]`: the argument \"b\" is no `Int` value",
  )
}

///|
test "a number as an argument is read as .NET reads it" {
  let row = Row::new([0, 1, 2, 3])
  let ui = Ui::new()
  let type_ = @path.register_value_type(row_key, registry=ui.registry)
  type_.add_indexer(@path.int_parameter, @dependency.int_key, get=(_, i) => i)
  for
    case in [
      ("1", Some(1)),
      ("+042", Some(42)),
      ("^ -1^ ", Some(-1)),
      ("2147483647", Some(2147483647)),
      ("-2147483648", Some(-2147483648)),
      ("2147483648", None),
      ("-2147483649", None),
      ("99999999999999999999", None),
      ("1_0", None),
      ("0x1", None),
      ("- 1", None),
      (" ", None),
      ("-", None),
      ("1.0", None),
    ] {
    let path = ui.parse("[\{case.0}]")
    assert_eq(path.get(row_key.wrap(row)).read(@dependency.int_key), case.1)
  }
}

///|
test "members are added to a type that is registered already" {
  let ui = Ui::new()
  let register_point = () => {
    @path.register_value_type(point_key, registry=ui.registry)
  }
  register_point().add_property("X", @dependency.int_key, get=point => point.x)
  register_point().add_property("Y", @dependency.int_key, get=point => {
    point.x + 1
  })
  let point = point_key.wrap(Point::new(1))
  assert_eq(ui.parse("X").get(point).read(@dependency.int_key), Some(1))
  assert_eq(ui.parse("Y").get(point).read(@dependency.int_key), Some(2))
}
