///|
test "the subscription of a dependency property ends" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Panel", registry~)
  let width = @dependency.register(
    "Width",
    owner,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  let mut calls = 0
  let end = (dependency_access(width.info(), object).subscribe)(() => calls += 1)
  object.set_value(width, 1)
  end()
  object.set_value(width, 2)
  assert_eq(calls, 1)
}
