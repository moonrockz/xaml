///|
test "a name is used once on an owner type" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let image = @dependency.register_owner_type("Image", registry~)
  let stack_panel = @dependency.register_owner_type(
    "StackPanel",
    base=panel,
    registry~,
  )
  let width = owner => {
    @dependency.register(
      "Width",
      owner,
      @dependency.double_key,
      default_value=0.0,
      registry~,
    )
  }
  let of_panel = width(panel)
  inspect(
    failure(() => width(panel)),
    content="`Panel.Width` is registered already",
  )
  let of_image = width(image)
  assert_not_eq(of_panel.info(), of_image.info())
  // A derived type can use the name again, as in WPF.
  let of_stack_panel = width(stack_panel)
  assert_eq(
    @dependency.lookup_property(stack_panel, "Width", registry~),
    Some(of_stack_panel.info()),
  )
  assert_eq(
    @dependency.lookup_property(panel, "Width", registry~),
    Some(of_panel.info()),
  )
  inspect(
    failure(() => {
      @dependency.register(
        "",
        panel,
        @dependency.double_key,
        default_value=0.0,
        registry~,
      )
    }),
    content="a property of `Panel` needs a name",
  )
}

///|
test "the default value is validated once and a failed registration leaves the name free" {
  let registry = @dependency.PropertyRegistry::new()
  let image = @dependency.register_owner_type("Image", registry~)
  let calls = Ref(0)
  let opacity = default_value => {
    @dependency.register(
      "Opacity",
      image,
      @dependency.double_key,
      default_value~,
      validate=value => {
        calls.val += 1
        value >= 0.0 && value <= 1.0
      },
      registry~,
    )
  }
  inspect(
    failure(() => opacity(2.0)),
    content="2 is not a valid default value of `Image.Opacity`",
  )
  assert_eq(@dependency.lookup_property(image, "Opacity", registry~), None)
  calls.val = 0
  ignore(opacity(1.0))
  assert_eq(calls.val, 1)
}

///|
test "a message without a text of the value names its key" {
  let registry = @dependency.PropertyRegistry::new()
  let image = @dependency.register_owner_type("Image", registry~)
  let plain : @dependency.ValueKey[Array[Int32]] = @dependency.ValueKey::by_identity(
    "Points",
  )
  let shown : @dependency.ValueKey[Array[Int32]] = @dependency.ValueKey::new(
    "Points",
    show=points => "\{points.length()} points",
  )
  let messages = [plain, shown].mapi((i, key) => {
    failure(() => {
      @dependency.register(
        "Points\{i}",
        image,
        key,
        default_value=[],
        validate=_ => false,
        registry~,
      )
    })
  })
  inspect(
    messages.join("\n"),
    content=(
      #|a `Points` value is not a valid default value of `Image.Points0`
      #|0 points is not a valid default value of `Image.Points1`
    ),
  )
}

///|
test "lookup searches the base types" {
  let registry = @dependency.PropertyRegistry::new()
  let control = @dependency.register_owner_type("Control", registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=control,
    registry~,
  )
  let padding = @dependency.register(
    "Padding",
    control,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  guard @dependency.lookup_property(button, "Padding", registry~) is Some(found) else {
    fail("Padding is not found")
  }
  assert_eq(found, padding.info())
  assert_eq(found.name(), "Padding")
  assert_eq(found.owner_type(), control)
  assert_eq(found.value_key_id(), @dependency.double_key.id())
  assert_false(found.is_attached())
  assert_false(found.is_read_only())
  inspect(found, content="Control.Padding")
  assert_eq(@dependency.lookup_property(button, "Missing", registry~), None)
}

///|
test "the four registrations set the flags" {
  let registry = @dependency.PropertyRegistry::new()
  let grid = @dependency.register_owner_type("Grid", registry~)
  let row = @dependency.register_attached(
    "Row",
    grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  assert_true(row.info().is_attached())
  assert_false(row.info().is_read_only())
  let pressed = @dependency.register_read_only(
    "IsPressed",
    grid,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  assert_false(pressed.property().info().is_attached())
  assert_true(pressed.property().info().is_read_only())
  let count = @dependency.register_attached_read_only(
    "Count",
    grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  assert_true(count.property().info().is_attached())
  assert_true(count.property().info().is_read_only())
}

///|
test "handles are keys of tables" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  let table = Map([(width.info(), "width")])
  guard @dependency.lookup_property(panel, "Width", registry~) is Some(found) else {
    fail("Width is not found")
  }
  assert_eq(table.get(found), Some("width"))
}

///|
test "erased keys are keys of tables" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("ButtonBase", registry~)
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
  let table = Map([(pressed.info(), "pressed")])
  assert_eq(pressed.info(), pressed.info())
  assert_eq(table.get(pressed.info()), Some("pressed"))
  assert_eq(pressed.info().property(), pressed.property().info())
  assert_not_eq(focused.info(), pressed.info())
  assert_eq(table.get(focused.info()), None)
}

///|
test "an added owner finds the same property" {
  let registry = @dependency.PropertyRegistry::new()
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let font_size = @dependency.register_attached(
    "FontSize",
    text_element,
    @dependency.double_key,
    default_value=12.0,
    registry~,
  )
  let of_control = font_size.add_owner(control, registry~)
  assert_eq(of_control.info(), font_size.info())
  assert_eq(
    @dependency.lookup_property(control, "FontSize", registry~),
    Some(font_size.info()),
  )
  assert_eq(of_control.info().owner_type(), text_element)
  inspect(
    failure(() => font_size.add_owner(control, registry~)),
    content="`Control.FontSize` is registered already",
  )
}

///|
test "add_owner fails when the name is in use" {
  let registry = @dependency.PropertyRegistry::new()
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let font_size = owner => {
    @dependency.register(
      "FontSize",
      owner,
      @dependency.double_key,
      default_value=12.0,
      registry~,
    )
  }
  let of_text = font_size(text_element)
  let of_control = font_size(control)
  inspect(
    failure(() => of_text.add_owner(control, registry~)),
    content="`Control.FontSize` is registered already",
  )
  assert_eq(
    @dependency.lookup_property(control, "FontSize", registry~),
    Some(of_control.info()),
  )
}

///|
test "add_owner fails for an owner of another registry" {
  let first = @dependency.PropertyRegistry::new()
  let second = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry=first)
  let control = @dependency.register_owner_type("Control", registry=second)
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
    registry=first,
  )
  for registry in [first, second] {
    let message = failure(() => width.add_owner(control, registry~))
    assert_true(message.contains("`Panel.Width`"))
    assert_true(message.contains("`Control`"))
  }
  assert_eq(
    @dependency.lookup_property(control, "Width", registry=second),
    None,
  )
}

///|
test "erased values are compared with the equality of the property" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  ).info()
  let wrap = value => @dependency.double_key.wrap(value)
  assert_true(width.equal_values(wrap(10.0), wrap(10.0)))
  assert_false(width.equal_values(wrap(10.0), wrap(11.0)))
  assert_false(
    width.equal_values(wrap(10.0), @dependency.string_key.wrap("10")),
  )
  let nan = @dependency.double_key.wrap(0.0 / 0.0)
  assert_true(width.equal_values(nan, nan))
  assert_false(width.equal_values(nan, wrap(1.0)))
  let scale = @dependency.register(
    "Scale",
    panel,
    @dependency.float_key,
    default_value=1.0,
    registry~,
  ).info()
  let nan = @dependency.float_key.wrap((0.0 : Float) / 0.0)
  assert_true(scale.equal_values(nan, nan))
  let rounded = @dependency.register(
    "Rounded",
    panel,
    @dependency.double_key,
    default_value=0.0,
    equal=(a, b) => a.floor() == b.floor(),
    registry~,
  ).info()
  assert_true(rounded.equal_values(wrap(1.2), wrap(1.8)))
}

///|
test "a key by identity compares objects and not their contents" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let key : @dependency.ValueKey[Array[Int32]] = @dependency.ValueKey::by_identity(
    "Tag",
  )
  let first = [1]
  let tag = @dependency.register(
    "Tag",
    panel,
    key,
    default_value=first,
    registry~,
  ).info()
  assert_true(tag.equal_values(key.wrap(first), key.wrap(first)))
  assert_false(tag.equal_values(key.wrap(first), key.wrap([1])))
}
