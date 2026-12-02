// What a program drops is freed on native and wasm, which count references. The fixtures are functions of their own, so
// that nothing of them stays on the stack. js and wasm-gc run the same fixtures.

///|
let marker_key : @dependency.ValueKey[@probes.Marker] = @dependency.ValueKey::by_identity(
  "Marker",
)

///|
/// A control with a dependency object.
priv struct Button {
  object : @dependency.DependencyObject
  marker : @probes.Marker
}

///|
let button_key : @dependency.ValueKey[Button] = @dependency.ValueKey::by_identity(
  "Button",
)

///|
let button_type : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Button",
)

///|
fn hosted_leaf() -> Unit raise {
  let object = @dependency.DependencyObject::new(button_type)
  object.set_extension(marker_key, @probes.Marker::new())
  let button = { object, marker: @probes.Marker::new(), }
  object.set_host(button_key.wrap(button))
  guard object.host() is Some(host) &&
    button_key.unwrap(host) is Some(found) &&
    marker_key.unwrap(marker_key.wrap(found.marker)) is Some(_) else {
    fail("the host is missing")
  }
  assert_true(found.object == object)
  object.release_host()
  assert_true(object.host() is None)
}

///|
test "a hosted object is freed after release_host" {
  @probes.check_freed(hosted_leaf)
}

///|
/// A record that another package keeps in a registry, such as a routed event.
priv struct Record {
  registry : @dependency.RegistryId
  owner : @dependency.OwnerType
  property : @dependency.PropertyInfo
  key : @dependency.PropertyKeyInfo
  marker : @probes.Marker
}

///|
let records_key : @dependency.ValueKey[Array[Record]] = @dependency.ValueKey::by_identity(
  "Records",
)

///|
fn isolated_registry() -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  registry.set_extension(marker_key, @probes.Marker::new())
  let control = @dependency.register_owner_type("Control", registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=control,
    registry~,
  )
  let image = @dependency.register_owner_type("Image", registry~)
  // The closures of a property hold a marker each.
  let of_validate = @probes.Marker::new()
  let of_equal = @probes.Marker::new()
  let width = @dependency.register(
    "Width",
    control,
    @dependency.double_key,
    default_value=0.0,
    validate=value => {
      marker_key.unwrap(marker_key.wrap(of_validate)) is Some(_) && value >= 0.0
    },
    equal=(a, b) => {
      marker_key.unwrap(marker_key.wrap(of_equal)) is Some(_) && a == b
    },
    registry~,
  )
  let pressed = @dependency.register_read_only(
    "IsPressed",
    control,
    marker_key,
    default_value=@probes.Marker::new(),
    registry~,
  )
  ignore(width.add_owner(image, registry~))
  registry.set_extension(records_key, [
    {
      registry: registry.id(),
      owner: button,
      property: width.info(),
      key: pressed.info(),
      marker: @probes.Marker::new(),
    },
  ])
  guard registry.extension(records_key) is Some([record]) else {
    fail("the record is missing")
  }
  assert_eq(record.registry, registry.id())
  assert_eq(record.key.property().registry_id(), record.registry)
  assert_eq(
    @dependency.lookup_property(record.owner, "Width", registry~),
    Some(record.property),
  )
  assert_true(marker_key.unwrap(marker_key.wrap(record.marker)) is Some(_))
  assert_true(
    record.property.equal_values(
      @dependency.double_key.wrap(1.0),
      @dependency.double_key.wrap(1.0),
    ),
  )
}

///|
test "an isolated registry with records is freed" {
  @probes.check_freed(isolated_registry)
}
