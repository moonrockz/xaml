///|
test "the metadata of a registration is for the owner type and derived types" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let stack_panel = @dependency.register_owner_type(
    "StackPanel",
    base=panel,
    registry~,
  )
  let button = @dependency.register_owner_type("Button", registry~)
  let calls = Ref(0)
  let metadata = @dependency.PropertyMetadata::new(
    changed=(_, _, _, _) => calls.val += 1,
    coerce=(_, value : Double) => value.min(100.0),
  )
  let width = double("Width", panel, registry, metadata~)
  let row = @dependency.register_attached(
    "Row",
    panel,
    @dependency.double_key,
    default_value=0.0,
    metadata~,
    registry~,
  )
  let effective = (property, owner) => {
    calls.val = 0
    let object = @dependency.DependencyObject::new(owner, registry~)
    object.set_value(property, 150.0)
    (object.get_value(property), calls.val)
  }
  debug_inspect(effective(width, panel), content="(100, 1)")
  debug_inspect(effective(width, stack_panel), content="(100, 1)")
  debug_inspect(effective(width, button), content="(150, 0)")
  // The metadata of an attached property is for every type.
  debug_inspect(effective(row, button), content="(100, 1)")
}

///|
/// Metadata with a default value and nothing else.
fn default_of(value : Double) -> @dependency.PropertyMetadata[Double] {
  @dependency.PropertyMetadata::new(default_value=value)
}

///|
/// A registry with the type `Control` and the type `Button`, which derives from it.
fn control_and_button() -> (
  @dependency.PropertyRegistry,
  @dependency.OwnerType,
  @dependency.OwnerType,
) raise {
  let registry = @dependency.PropertyRegistry::new()
  let control = @dependency.register_owner_type("Control", registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=control,
    registry~,
  )
  (registry, control, button)
}

///|
test "an override gives a type another default value" {
  let (registry, control, button) = control_and_button()
  let padding = double("Padding", control, registry)
  padding.override_metadata(button, default_of(4.0))
  let value = owner => {
    @dependency.DependencyObject::new(owner, registry~).get_value(padding)
  }
  assert_eq(value(button), 4.0)
  assert_eq(value(control), 0.0)
  assert_eq(padding.get_metadata(button).default_value(), 4.0)
  assert_eq(padding.get_metadata(control).default_value(), 0.0)
  // What was registered stays.
  inspect(padding.info(), content="Control.Padding")
  assert_eq(padding.info().owner_type(), control)
  assert_eq(padding.info().value_key_id(), @dependency.double_key.id())
}

///|
test "an override keeps what it does not have" {
  let (registry, control, button) = control_and_button()
  let calls = []
  let padding = double(
    "Padding",
    control,
    registry,
    default_value=1.0,
    metadata=@dependency.PropertyMetadata::new(
      changed=(_, _, _, _) => calls.push("Control"),
      coerce=(_, value : Double) => value.min(10.0),
    ),
  )
  padding.override_metadata(
    button,
    @dependency.PropertyMetadata::new(changed=(_, property, old, new) => {
      calls.push("Button \{property.info()} \{old} -> \{new}")
    }),
  )
  let object = @dependency.DependencyObject::new(button, registry~)
  assert_eq(object.get_value(padding), 1.0)
  object.set_value(padding, 20.0)
  assert_eq(object.get_value(padding), 10.0)
  debug_inspect(
    calls,
    content=(
      #|["Control", "Button Control.Padding 1 -> 10"]
    ),
  )
}

///|
test "an override replaces the coercion" {
  let (registry, control, button) = control_and_button()
  let clamp = (limit : Double) => {
    @dependency.PropertyMetadata::new(coerce=(_, value : Double) => {
      value.min(limit)
    })
  }
  let padding = double("Padding", control, registry, metadata=clamp(10.0))
  padding.override_metadata(button, clamp(50.0))
  let object = @dependency.DependencyObject::new(button, registry~)
  object.set_value(padding, 100.0)
  assert_eq(object.get_value(padding), 50.0)
}

///|
test "an error of a callback of the base type stops the notification" {
  let (registry, control, button) = control_and_button()
  let padding = double(
    "Padding",
    control,
    registry,
    metadata=@dependency.PropertyMetadata::new(changed=(_, _, _, _) => {
      raise Failed("Control")
    }),
  )
  let derived = Ref(0)
  padding.override_metadata(
    button,
    @dependency.PropertyMetadata::new(changed=(_, _, _, _) => derived.val += 1),
  )
  let object = @dependency.DependencyObject::new(button, registry~)
  let changes = record(object)
  assert_true(fails_with("Control", () => object.set_value(padding, 10.0)))
  assert_eq(object.get_value(padding), 10.0)
  assert_eq(derived.val, 0)
  assert_eq(changes, [])
}

///|
test "a later override of the base type does not reach merged metadata" {
  let registry = @dependency.PropertyRegistry::new()
  let element = @dependency.register_owner_type("FrameworkElement", registry~)
  let control = @dependency.register_owner_type(
    "Control",
    base=element,
    registry~,
  )
  let derived = name => {
    @dependency.register_owner_type(name, base=control, registry~)
  }
  let button = derived("Button")
  let label = derived("Label")
  let margin = double("Margin", element, registry)
  margin.override_metadata(
    button,
    @dependency.PropertyMetadata::new(changed=(_, _, _, _) => ()),
  )
  margin.override_metadata(control, default_of(2.0))
  assert_eq(margin.get_metadata(button).default_value(), 0.0)
  assert_eq(margin.get_metadata(control).default_value(), 2.0)
  assert_eq(margin.get_metadata(label).default_value(), 2.0)
}

///|
test "options are kept or replaced" {
  let registry = @dependency.PropertyRegistry::new()
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let button = @dependency.register_owner_type("Button", registry~)
  let border = @dependency.register_owner_type("Border", registry~)
  let font_size = @dependency.register_attached(
    "FontSize",
    text_element,
    @dependency.double_key,
    default_value=12.0,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
    registry~,
  )
  font_size.override_metadata(button, default_of(14.0))
  font_size.override_metadata(
    border,
    @dependency.PropertyMetadata::new(inherits=false),
  )
  assert_true(font_size.get_metadata(button).inherits())
  assert_false(font_size.get_metadata(border).inherits())
  assert_false(
    double("Width", border, registry).get_metadata(border).inherits(),
  )
}

///|
test "the content of a value" {
  let (registry, control, button) = control_and_button()
  let content = @dependency.register(
    "Content",
    control,
    @dependency.object_key,
    default_value=@dependency.DependencyObject::new(control, registry~),
    metadata=@dependency.PropertyMetadata::new(logical_content=value => {
      Some(value)
    }),
    registry~,
  )
  let object = @dependency.DependencyObject::new(control, registry~)
  let element = owner => content.get_metadata(owner).logical_content(object)
  assert_eq(element(control), Some(object))
  content.override_metadata(
    button,
    @dependency.PropertyMetadata::new(logical_content=_ => None),
  )
  assert_eq(element(button), None)
  let label = @dependency.register_owner_type("Label", registry~)
  assert_eq(element(label), None)
}

///|
test "metadata can be used for many types" {
  let (registry, control, button) = control_and_button()
  let calls = Ref(0)
  let metadata = @dependency.PropertyMetadata::new(changed=(_, _, _, _) => {
    calls.val += 1
  })
  let padding = double("Padding", control, registry, metadata~)
  padding.override_metadata(button, metadata)
  @dependency.DependencyObject::new(button, registry~).set_value(padding, 1.0)
  assert_eq(calls.val, 2)
  @dependency.DependencyObject::new(control, registry~).set_value(padding, 1.0)
  assert_eq(calls.val, 3)
}

///|
test "a type has metadata of its own once" {
  let (registry, control, button) = control_and_button()
  let padding = double("Padding", control, registry)
  padding.override_metadata(button, default_of(4.0))
  assert_eq(
    failure(() => padding.override_metadata(button, default_of(5.0))),
    "`Control.Padding` has metadata for `Button` already",
  )
  assert_eq(padding.get_metadata(button).default_value(), 4.0)
  // The registration gives the owner type metadata when it has some, and always for a read-only property.
  padding.override_metadata(control, default_of(1.0))
  let changed = @dependency.PropertyMetadata::new(changed=(_, _, _, _) => ())
  let margin = double("Margin", control, registry, metadata=changed)
  assert_eq(
    failure(() => margin.override_metadata(control, default_of(1.0))),
    "`Control.Margin` has metadata for `Control` already",
  )
  let key = @dependency.register_read_only(
    "ActualWidth",
    control,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  assert_eq(
    failure(() => {
      key.property().override_metadata(control, default_of(1.0), key~)
    }),
    "`Control.ActualWidth` has metadata for `Control` already",
  )
  let key = @dependency.register_attached_read_only(
    "Count",
    control,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  key.property().override_metadata(control, default_of(1.0), key~)
  assert_eq(key.property().get_metadata(control).default_value(), 1.0)
}

///|
test "the default value of an override is validated" {
  let registry = @dependency.PropertyRegistry::new()
  let shape = @dependency.register_owner_type("Shape", registry~)
  let image = @dependency.register_owner_type("Image", registry~)
  let calls = Ref(0)
  let opacity = double("Opacity", shape, registry, default_value=1.0, validate=value => {
    calls.val += 1
    value >= 0.0 && value <= 1.0
  })
  assert_eq(
    failure(() => opacity.override_metadata(image, default_of(3.0))),
    "3 is not a valid default value of `Shape.Opacity` for `Image`",
  )
  calls.val = 0
  opacity.override_metadata(
    image,
    @dependency.PropertyMetadata::new(changed=(_, _, _, _) => ()),
  )
  assert_eq(calls.val, 0)
}

///|
test "the default value of a registration is its argument" {
  let (registry, control, _) = control_and_button()
  assert_eq(
    failure(() => double("Padding", control, registry, metadata=default_of(4.0))),
    "the metadata of the registration of `Control.Padding` cannot have a default value, which is the argument `default_value`",
  )
  assert_eq(@dependency.lookup_property(control, "Padding", registry~), None)
}

///|
test "metadata of a read-only property needs its key" {
  let (registry, control, button) = control_and_button()
  let read_only = name => {
    @dependency.register_read_only(
      name,
      control,
      @dependency.double_key,
      default_value=0.0,
      registry~,
    )
  }
  let width = double("Width", control, registry)
  let actual_width = read_only("ActualWidth")
  let actual_height = read_only("ActualHeight")
  let property = actual_width.property()
  let metadata = default_of(1.0)
  assert_eq(
    failure(() => property.override_metadata(button, metadata)),
    "`Control.ActualWidth` is read-only",
  )
  assert_eq(
    failure(() => {
      property.override_metadata(button, metadata, key=actual_height)
    }),
    "the key of `Control.ActualHeight` cannot change `Control.ActualWidth`",
  )
  assert_eq(
    failure(() => width.override_metadata(button, metadata, key=actual_width)),
    "the key of `Control.ActualWidth` cannot change `Control.Width`",
  )
  assert_eq(property.get_metadata(button).default_value(), 0.0)
  assert_eq(width.get_metadata(button).default_value(), 0.0)
  property.override_metadata(button, metadata, key=actual_width)
  assert_eq(property.get_metadata(button).default_value(), 1.0)
}

///|
test "metadata for a type of another registry" {
  let first = @dependency.PropertyRegistry::new()
  let second = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry=first)
  let control = @dependency.register_owner_type("Control", registry=second)
  let width = double("Width", panel, first)
  let message = "`Panel.Width` has no metadata for `Control`, which belongs to another registry"
  assert_eq(
    failure(() => width.override_metadata(control, default_of(5.0))),
    message,
  )
  assert_eq(failure(() => width.get_metadata(control)), message)
  assert_eq(width.get_metadata(panel).default_value(), 0.0)
}

///|
test "an override that comes after the objects" {
  let (registry, control, button) = control_and_button()
  let padding = double("Padding", control, registry)
  let new_button = () => @dependency.DependencyObject::new(button, registry~)
  let without_value = new_button()
  let with_value = new_button()
  with_value.set_value(padding, 2.0)
  let changes = record(without_value)
  padding.override_metadata(button, default_of(4.0))
  assert_eq(without_value.get_value(padding), 4.0)
  assert_eq(with_value.get_value(padding), 2.0)
  assert_eq(new_button().get_value(padding), 4.0)
  assert_eq(changes, [])
}

///|
test "an added owner with metadata" {
  let registry = @dependency.PropertyRegistry::new()
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=control,
    registry~,
  )
  let font_size = double("FontSize", text_element, registry, default_value=12.0)
  ignore(font_size.add_owner(control, metadata=default_of(14.0), registry~))
  guard @dependency.lookup_property(button, "FontSize", registry~)
    is Some(found) else {
    fail("FontSize is not found")
  }
  let object = @dependency.DependencyObject::new(button, registry~)
  assert_eq(text(found.get_value(object)), "14")
  // A name that is in use leaves the metadata unchanged, and metadata that fails leaves the name free.
  let label = @dependency.register_owner_type("Label", registry~)
  ignore(double("FontSize", label, registry))
  assert_eq(
    failure(() => {
      font_size.add_owner(label, metadata=default_of(16.0), registry~)
    }),
    "`Label.FontSize` is registered already",
  )
  assert_eq(font_size.get_metadata(label).default_value(), 12.0)
  let image = @dependency.register_owner_type("Image", registry~)
  font_size.override_metadata(image, default_of(16.0))
  assert_eq(
    failure(() => {
      font_size.add_owner(image, metadata=default_of(18.0), registry~)
    }),
    "`TextElement.FontSize` has metadata for `Image` already",
  )
  assert_eq(@dependency.lookup_property(image, "FontSize", registry~), None)
}

///|
test "an added owner of a read-only property" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("ButtonBase", registry~)
  let toggle = @dependency.register_owner_type("ToggleSwitch", registry~)
  let key = @dependency.register_read_only(
    "IsPressed",
    button,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let pressed = key.property()
  let metadata = @dependency.PropertyMetadata::new(default_value=true)
  assert_eq(
    failure(() => pressed.add_owner(toggle, metadata~, registry~)),
    "`ButtonBase.IsPressed` is read-only",
  )
  assert_eq(@dependency.lookup_property(toggle, "IsPressed", registry~), None)
  ignore(pressed.add_owner(toggle, registry~))
  pressed.override_metadata(toggle, metadata, key~)
  assert_eq(
    @dependency.lookup_property(toggle, "IsPressed", registry~),
    Some(pressed.info()),
  )
  let object = @dependency.DependencyObject::new(toggle, registry~)
  assert_eq(object.get_value(pressed), true)
}
