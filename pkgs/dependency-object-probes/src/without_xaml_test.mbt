///|
/// This module imports `moonrockz/dependency-object` and nothing else, which imports no other module. So the properties work
/// without `moonrockz/xaml` and an XML parser.
test "a program without XAML" {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", element=true, registry~)
  let width = @dependency.register(
    "Width",
    panel,
    @dependency.double_key,
    default_value=0.0,
    registry~,
  )
  let object = @dependency.DependencyObject::new(panel, registry~)
  object.set_value(width, 100.0)
  assert_eq(object.get_value(width), 100.0)
}
