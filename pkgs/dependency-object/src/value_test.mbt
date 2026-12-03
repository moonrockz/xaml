///|
test "default, local and cleared values" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = double("Width", panel, registry)
  let object = @dependency.DependencyObject::new(panel, registry~)
  let changes = record(object)
  assert_eq(object.get_value(width), 0.0)
  assert_eq(object.read_local_value(width), None)
  object.set_value(width, 10.0)
  assert_eq(object.get_value(width), 10.0)
  assert_eq(object.read_local_value(width), Some(10.0))
  object.clear_value(width)
  assert_eq(object.get_value(width), 0.0)
  assert_eq(object.read_local_value(width), None)
  debug_inspect(
    changes,
    content=(
      #|["Width 0 -> 10", "Width 10 -> 0"]
    ),
  )
}

///|
test "clearing nothing does nothing" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let calls = Ref(0)
  let width = double(
    "Width",
    panel,
    registry,
    metadata=@dependency.PropertyMetadata::new(changed=(_, _, _, _) => {
      calls.val += 1
    }),
  )
  let object = @dependency.DependencyObject::new(panel, registry~)
  let changes = record(object)
  object.clear_value(width)
  assert_eq(changes, [])
  assert_eq(calls.val, 0)
}

///|
test "a property of any type on any object" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let button = @dependency.register_owner_type("Button", registry~)
  let width = double("Width", panel, registry)
  let object = @dependency.DependencyObject::new(button, registry~)
  assert_eq(object.get_value(width), 0.0)
  object.set_value(width, 10.0)
  assert_eq(object.get_value(width), 10.0)
}

///|
test "an attached property belongs to the object on which it is set" {
  let registry = @dependency.PropertyRegistry::new()
  let grid = @dependency.register_owner_type("Grid", registry~)
  let button = @dependency.register_owner_type("Button", registry~)
  let row = @dependency.register_attached(
    "Row",
    grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let first = @dependency.DependencyObject::new(button, registry~)
  let second = @dependency.DependencyObject::new(button, registry~)
  first.set_value(row, 2)
  assert_eq(first.get_value(row), 2)
  assert_eq(second.get_value(row), 0)
}

///|
test "a value set through one owner is read through the other" {
  let registry = @dependency.PropertyRegistry::new()
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let font_size = double("FontSize", text_element, registry)
  let of_control = font_size.add_owner(control, registry~)
  let object = @dependency.DependencyObject::new(control, registry~)
  object.set_value(of_control, 20.0)
  assert_eq(object.get_value(font_size), 20.0)
}

///|
test "many properties on one object" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let properties = []
  for i in 0..<20 {
    properties.push(double("P\{i}", panel, registry))
  }
  let object = @dependency.DependencyObject::new(panel, registry~)
  // The order is not the order of registration.
  for i in 0..<20 {
    let i = i * 7 % 20
    object.set_value(properties[i], i.to_double() + 1.0)
  }
  for i, property in properties {
    assert_eq(object.get_value(property), i.to_double() + 1.0)
  }
  for i, property in properties {
    if i % 2 == 0 {
      object.clear_value(property)
    }
  }
  for i, property in properties {
    let expected = if i % 2 == 0 { None } else { Some(i.to_double() + 1.0) }
    assert_eq(object.read_local_value(property), expected)
  }
}

///|
test "the local values of an object" {
  let registry = @dependency.PropertyRegistry::new()
  let grid = @dependency.register_owner_type("Grid", registry~)
  let button = @dependency.register_owner_type("Button", registry~)
  ignore(double("Width", button, registry))
  let height = double("Height", button, registry)
  let row = @dependency.register_attached(
    "Row",
    grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let coerced = double(
    "Coerced",
    button,
    registry,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, value) => value + 1.0),
  )
  let checked = @dependency.register(
    "IsChecked",
    button,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let object = @dependency.DependencyObject::new(button, registry~)
  object.set_value(row, 1)
  object.set_value(height, 5.0)
  // A coerced default is not a local value.
  object.coerce_value(coerced)
  assert_eq(object.get_value(coerced), 1.0)
  object.set_current_value(checked, true)
  let before = object.local_values()
  object.clear_value(height)
  let texts = (values : Array[(@dependency.PropertyInfo, @dependency.AnyValue)]) => {
    values.map(item => "\{item.0}=\{text(item.1)}")
  }
  debug_inspect(
    texts(before),
    content=(
      #|["Button.Height=5", "Grid.Row=1", "Button.IsChecked=true"]
    ),
  )
  debug_inspect(
    texts(object.local_values()),
    content=(
      #|["Grid.Row=1", "Button.IsChecked=true"]
    ),
  )
}

///|
test "only the key changes a read-only property" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("ButtonBase", registry~)
  let key = @dependency.register_read_only(
    "IsPressed",
    button,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let pressed = key.property()
  let object = @dependency.DependencyObject::new(button, registry~)
  let changes = record(object)
  let message = "`ButtonBase.IsPressed` is read-only"
  assert_eq(failure(() => object.set_value(pressed, true)), message)
  assert_eq(failure(() => object.set_current_value(pressed, true)), message)
  assert_eq(object.get_value(pressed), false)
  object.set_with_key(key, true)
  assert_eq(object.get_value(pressed), true)
  assert_eq(failure(() => object.clear_value(pressed)), message)
  assert_eq(object.get_value(pressed), true)
  object.coerce_value(pressed)
  object.clear_with_key(key)
  assert_eq(object.get_value(pressed), false)
  debug_inspect(
    changes,
    content=(
      #|["IsPressed false -> true", "IsPressed true -> false"]
    ),
  )
}

///|
test "erased access has the rules of typed access" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("ButtonBase", registry~)
  let width = double("Width", button, registry, validate=v => v >= 0.0)
  let read_only = name => {
    @dependency.register_read_only(
      name,
      button,
      @dependency.bool_key,
      default_value=false,
      registry~,
    )
  }
  let pressed = read_only("IsPressed")
  let focused = read_only("IsFocused")
  let object = @dependency.DependencyObject::new(button, registry~)
  let number = value => @dependency.double_key.wrap(value)
  let yes = @dependency.bool_key.wrap(true)
  let string = @dependency.string_key.wrap("1")
  let erased = width.info()
  assert_true(erased.read_local_value(object) is None)
  erased.set_value(object, number(10.0))
  assert_eq(object.get_value(width), 10.0)
  assert_eq(text(erased.get_value(object)), "10")
  erased.set_current_value(object, number(11.0))
  assert_eq(erased.read_local_value(object).map(text), Some("11"))
  let info = pressed.property().info()
  let messages = [
    failure(() => erased.set_value(object, string)),
    failure(() => erased.set_current_value(object, string)),
    failure(() => erased.set_value(object, number(-1.0))),
    failure(() => info.set_value(object, yes)),
    failure(() => info.set_current_value(object, yes)),
    failure(() => info.clear_value(object)),
  ]
  inspect(
    messages.join("\n"),
    content=(
      #|a `String` value cannot be set on `ButtonBase.Width`, which has `Double` values
      #|a `String` value cannot be set on `ButtonBase.Width`, which has `Double` values
      #|-1 is not a valid value of `ButtonBase.Width`
      #|`ButtonBase.IsPressed` is read-only
      #|`ButtonBase.IsPressed` is read-only
      #|`ButtonBase.IsPressed` is read-only
    ),
  )
  assert_eq(object.get_value(width), 11.0)
  erased.clear_value(object)
  assert_eq(object.get_value(width), 0.0)
  // A key without its value type still belongs to one property.
  info.set_with_key(object, pressed.info(), yes)
  assert_eq(object.get_value(pressed.property()), true)
  let messages = [
    failure(() => info.set_with_key(object, focused.info(), yes)),
    failure(() => info.clear_with_key(object, focused.info())),
    failure(() => erased.set_with_key(object, pressed.info(), number(1.0))),
    failure(() => info.set_with_key(object, pressed.info(), string)),
  ]
  inspect(
    messages.join("\n"),
    content=(
      #|the key of `ButtonBase.IsFocused` cannot change `ButtonBase.IsPressed`
      #|the key of `ButtonBase.IsFocused` cannot change `ButtonBase.IsPressed`
      #|the key of `ButtonBase.IsPressed` cannot change `ButtonBase.Width`
      #|a `String` value cannot be set on `ButtonBase.IsPressed`, which has `Bool` values
    ),
  )
  assert_eq(object.get_value(pressed.property()), true)
  assert_eq(object.get_value(width), 0.0)
  info.clear_with_key(object, pressed.info())
  assert_eq(object.get_value(pressed.property()), false)
}

///|
test "a property of another registry" {
  let first = @dependency.PropertyRegistry::new()
  let second = @dependency.PropertyRegistry::new()
  let of_first = @dependency.register_owner_type("Panel", registry=first)
  let of_second = @dependency.register_owner_type("Panel", registry=second)
  let foreign = double("Width", of_first, first)
  let width = double("Width", of_second, second)
  let object = @dependency.DependencyObject::new(of_second, registry=second)
  let any = @dependency.double_key.wrap(10.0)
  let operations : Array[() -> Unit raise] = [
    () => object.set_value(foreign, 10.0),
    () => object.set_current_value(foreign, 10.0),
    () => object.clear_value(foreign),
    () => object.coerce_value(foreign),
    () => ignore(object.get_value(foreign)),
    () => ignore(object.read_local_value(foreign)),
    () => foreign.info().set_value(object, any),
    () => ignore(foreign.info().get_value(object)),
  ]
  for operation in operations {
    assert_eq(
      failure(operation),
      "`Panel.Width` belongs to another registry than the `Panel` object",
    )
  }
  assert_eq(object.get_value(width), 0.0)
}

///|
test "a rejected value changes nothing" {
  let registry = @dependency.PropertyRegistry::new()
  let image = @dependency.register_owner_type("Image", registry~)
  let opacity = double("Opacity", image, registry, validate=value => {
    value >= 0.0 && value <= 1.0
  })
  let object = @dependency.DependencyObject::new(image, registry~)
  object.set_value(opacity, 0.5)
  let changes = record(object)
  let message = "2 is not a valid value of `Image.Opacity`"
  assert_eq(failure(() => object.set_value(opacity, 2.0)), message)
  assert_eq(failure(() => object.set_current_value(opacity, 2.0)), message)
  assert_eq(object.get_value(opacity), 0.5)
  assert_eq(changes, [])
}

///|
test "values that are equal do not notify" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = double("Width", panel, registry)
  let object = @dependency.DependencyObject::new(panel, registry~)
  object.set_value(width, 10.0)
  let changes = record(object)
  object.set_value(width, 10.0)
  assert_eq(changes, [])
  let nan = 0.0 / 0.0
  object.set_value(width, nan)
  object.set_value(width, nan)
  object.set_current_value(width, nan)
  debug_inspect(
    changes,
    content=(
      #|["Width 10 -> NaN"]
    ),
  )
}

///|
test "a key by identity notifies another object with the same contents" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let key : @dependency.ValueKey[Array[Int32]] = @dependency.ValueKey::by_identity(
    "Tag",
  )
  let tag = @dependency.register("Tag", panel, key, default_value=[], registry~)
  let object = @dependency.DependencyObject::new(panel, registry~)
  let value = [1]
  object.set_value(tag, value)
  let changes = record(object)
  object.set_value(tag, value)
  assert_eq(changes.length(), 0)
  object.set_value(tag, [1])
  assert_eq(changes.length(), 1)
}
