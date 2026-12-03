///|
priv struct Brush {
  color : String
}

///|
test "a key reads back what it wrapped" {
  let width = @dependency.double_key.wrap(10.0)
  assert_eq(@dependency.double_key.unwrap(width), Some(10.0))
  assert_eq(@dependency.float_key.unwrap(width), None)
  let other : @dependency.ValueKey[Double] = @dependency.ValueKey::new("Double")
  assert_eq(other.unwrap(width), None)
}

///|
test "a wrapped value has the identity of its key" {
  let width = @dependency.double_key.wrap(10.0)
  assert_eq(width.key_id(), @dependency.double_key.id())
  assert_not_eq(width.key_id(), @dependency.string_key.id())
  let names = Map([
    (@dependency.double_key.id(), "a number"),
    (@dependency.string_key.id(), "a text"),
  ])
  assert_eq(names.get(width.key_id()), Some("a number"))
  inspect(width.key_id(), content="Double")
}

///|
test "each primitive type has a shared key" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let object = @dependency.DependencyObject::new(panel, registry~)
  let names = [
    @dependency.bool_key.wrap(true),
    @dependency.byte_key.wrap(b'a'),
    @dependency.int16_key.wrap(1),
    @dependency.int_key.wrap(1),
    @dependency.int64_key.wrap(1),
    @dependency.float_key.wrap(1.0),
    @dependency.double_key.wrap(1.0),
    @dependency.char_key.wrap('a'),
    @dependency.string_key.wrap("a"),
    @dependency.unit_key.wrap(()),
    @dependency.object_key.wrap(object),
  ].map(value => value.key_id().to_string())
  inspect(
    names.join(" "),
    content="Bool Byte Int16 Int Int64 Float Double Char String Unit DependencyObject",
  )
  assert_eq(
    @dependency.object_key.unwrap(@dependency.object_key.wrap(object)),
    Some(object),
  )
}

///|
test "a key of an own type" {
  let key : @dependency.ValueKey[Brush] = @dependency.ValueKey::by_identity(
    "Brush",
  )
  let red = { color: "red", }
  assert_true(key.unwrap(key.wrap(red)) is Some(brush) && brush.color == "red")
}
