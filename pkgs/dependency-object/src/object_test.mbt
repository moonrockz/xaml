///|
/// A control as a program writes it: it embeds its dependency object.
priv struct Button {
  object : @dependency.DependencyObject
  text : String
}

///|
let button_key : @dependency.ValueKey[Button] = @dependency.ValueKey::by_identity(
  "Button",
)

///|
fn button_object() -> @dependency.DependencyObject raise {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("Button", registry~)
  @dependency.DependencyObject::new(button, registry~)
}

///|
test "an object knows its registry and its type" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("Button", registry~)
  let object = @dependency.DependencyObject::new(button, registry~)
  assert_eq(object.registry().id(), registry.id())
  assert_eq(object.owner_type(), button)
}

///|
test "objects are equal by identity" {
  let first = button_object()
  let second = @dependency.DependencyObject::new(
    first.owner_type(),
    registry=first.registry(),
  )
  assert_eq(first, first)
  assert_not_eq(first, second)
  let names = Map([(first, "first"), (second, "second")])
  assert_eq(names.get(second), Some("second"))
}

///|
test "the host value is set once" {
  let object = button_object()
  assert_true(object.host() is None)
  let button = { object, text: "OK", }
  object.set_host(button_key.wrap(button))
  assert_true(
    object.host() is Some(host) &&
    button_key.unwrap(host) is Some(found) &&
    physical_equal(found, button) &&
    found.object == object &&
    found.text == "OK",
  )
  inspect(
    failure(() => object.set_host(button_key.wrap(button))),
    content="the host value of a `Button` object can be set only once",
  )
}

///|
test "a released host is gone and cannot be set again" {
  let object = button_object()
  object.set_host(button_key.wrap({ object, text: "OK", }))
  object.release_host()
  assert_true(object.host() is None)
  inspect(
    failure(() => object.set_host(button_key.wrap({ object, text: "No", }))),
    content="the host value of a `Button` object can be set only once",
  )
}

///|
test "releasing before a host was set changes nothing" {
  let object = button_object()
  object.release_host()
  object.set_host(button_key.wrap({ object, text: "OK", }))
  assert_true(object.host() is Some(_))
}

///|
test "an extension slot belongs to one object and one key" {
  let first = button_object()
  let second = button_object()
  let handlers : @dependency.ValueKey[Array[String]] = @dependency.ValueKey::by_identity(
    "Handlers",
  )
  let other : @dependency.ValueKey[Array[String]] = @dependency.ValueKey::by_identity(
    "Handlers",
  )
  let list = ["on_click"]
  first.set_extension(handlers, list)
  first.set_extension(other, ["other"])
  assert_true(
    first.extension(handlers) is Some(found) && physical_equal(found, list),
  )
  assert_eq(first.extension(other), Some(["other"]))
  assert_true(second.extension(handlers) is None)
  first.remove_extension(handlers)
  first.remove_extension(handlers)
  second.remove_extension(handlers)
  assert_true(first.extension(handlers) is None)
  assert_eq(first.extension(other), Some(["other"]))
  first.remove_extension(other)
  assert_true(first.extension(other) is None)
  first.set_extension(other, ["again"])
  assert_eq(first.extension(other), Some(["again"]))
}
