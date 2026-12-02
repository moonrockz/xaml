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
