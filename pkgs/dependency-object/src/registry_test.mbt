///|
test "registration without a registry goes to the default registry" {
  let panel = @dependency.register_owner_type("DefaultRegistry.Panel")
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
  )
  assert_eq(@dependency.lookup_property(panel, "Width"), Some(width.info()))
  assert_eq(panel.registry_id(), @dependency.PropertyRegistry::default().id())
}

///|
test "an isolated registry shares nothing with the default registry" {
  let registry = @dependency.PropertyRegistry::new()
  let isolated = @dependency.register_owner_type("Isolated.Panel", registry~)
  ignore(
    @dependency.register(
      "Width",
      isolated,
      @dependency.double_key,
      default_value=0.0,
      registry~,
    ),
  )
  let panel = @dependency.register_owner_type("Isolated.Panel")
  assert_eq(@dependency.lookup_property(panel, "Width"), None)
}

///|
test "an isolated registry must be given" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  let messages = [
    failure(() => {
      @dependency.register(
        "Height",
        panel,
        @dependency.double_key,
        default_value=0.0,
      )
    }),
    failure(() => @dependency.DependencyObject::new(panel)),
    failure(() => @dependency.lookup_property(panel, "Width")),
    failure(() => width.add_owner(panel)),
    failure(() => @dependency.register_owner_type("StackPanel", base=panel)),
  ]
  for message in messages {
    assert_true(message.contains("`Panel`"))
    assert_true(message.contains("another registry"))
  }
}

///|
test "two registries with the same names have different identities" {
  let ids = []
  let infos = []
  for _ in 0..<2 {
    let registry = @dependency.PropertyRegistry::new()
    let panel = @dependency.register_owner_type("Panel", registry~)
    let width = @dependency.register(
      "Width",
      panel,
      @dependency.double_key,
      default_value=0.0,
      registry~,
    )
    let object = @dependency.DependencyObject::new(panel, registry~)
    assert_eq(panel.registry_id(), registry.id())
    assert_eq(object.registry_id(), registry.id())
    assert_eq(width.info().registry_id(), registry.id())
    ids.push(registry.id())
    infos.push(width.info())
  }
  assert_not_eq(ids[0], ids[1])
  assert_not_eq(infos[0], infos[1])
  assert_not_eq(infos[0].owner_type(), infos[1].owner_type())
  let by_registry = Map([(ids[0], "first"), (ids[1], "second")])
  assert_eq(by_registry.get(ids[1]), Some("second"))
  assert_not_eq(ids[0].to_string(), ids[1].to_string())
}

///|
test "a derived type derives from its base and not the reverse" {
  let registry = @dependency.PropertyRegistry::new()
  let control = @dependency.register_owner_type("Control", registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=control,
    registry~,
  )
  assert_true(button.derives_from(control))
  assert_true(button.derives_from(button))
  assert_false(control.derives_from(button))
  assert_eq(button.name(), "Button")
}

///|
test "a derived type inherits the element flag" {
  let registry = @dependency.PropertyRegistry::new()
  let element = @dependency.register_owner_type(
    "FrameworkElement",
    element=true,
    registry~,
  )
  let button = @dependency.register_owner_type(
    "Button",
    base=element,
    registry~,
  )
  let brush = @dependency.register_owner_type("Brush", registry~)
  assert_eq(button.base_type(), Some(element))
  assert_true(button.is_element())
  assert_eq(element.base_type(), None)
  assert_false(brush.is_element())
}

///|
test "a type name is unique in its registry" {
  let registry = @dependency.PropertyRegistry::new()
  ignore(@dependency.register_owner_type("Button", registry~))
  inspect(
    failure(() => @dependency.register_owner_type("Button", registry~)),
    content="`Button` is registered already",
  )
  inspect(
    failure(() => @dependency.register_owner_type("", registry~)),
    content="an owner type needs a name",
  )
}

///|
test "a base type of another registry is rejected" {
  let first = @dependency.PropertyRegistry::new()
  let second = @dependency.PropertyRegistry::new()
  let control = @dependency.register_owner_type("Control", registry=first)
  inspect(
    failure(() => {
      @dependency.register_owner_type("Button", base=control, registry=second)
    }),
    content="`Button` cannot derive from `Control`, which belongs to another registry",
  )
  // `second` has no `Button`, so its name is free.
  ignore(@dependency.register_owner_type("Button", registry=second))
}

///|
test "an extension table belongs to one registry" {
  let registry = @dependency.PropertyRegistry::new()
  let key : @dependency.ValueKey[Array[String]] = @dependency.ValueKey::by_identity(
    "EventTable",
  )
  let table = ["Click"]
  registry.set_extension(key, table)
  assert_true(
    registry.extension(key) is Some(found) && physical_equal(found, table),
  )
  assert_true(@dependency.PropertyRegistry::default().extension(key) is None)
  registry.set_extension(key, ["Loaded"])
  assert_eq(registry.extension(key), Some(["Loaded"]))
}
