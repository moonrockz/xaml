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
let width : @dependency.DependencyProperty[Double] = try! @dependency.register(
  "Width",
  button_type,
  @dependency.double_key,
  default_value=0.0,
)

///|
fn captured_object() -> Unit raise {
  let object = @dependency.DependencyObject::new(button_type)
  object.set_extension(marker_key, @probes.Marker::new())
  let of_handler = @probes.Marker::new()
  let value = Ref(0.0)
  let token = object.add_change_handler((_, _, _, _) => {
    if marker_key.unwrap(marker_key.wrap(of_handler)) is Some(_) {
      value.val = object.get_value(width)
    }
  })
  object.set_value(width, 1.0)
  assert_eq(value.val, 1.0)
  assert_true(object.remove_change_handler(token))
  object.set_value(width, 2.0)
  assert_eq(value.val, 1.0)
}

///|
test "an object that its handler captured is freed after remove_change_handler" {
  @probes.check_freed(captured_object)
}

///|
let tag_key : @dependency.ValueKey[@dependency.DependencyObject?] = @dependency.ValueKey::new(
  "Tag",
)

///|
let tag : @dependency.DependencyProperty[@dependency.DependencyObject?] = try! @dependency.register(
  "Tag",
  button_type,
  tag_key,
  default_value=None,
)

///|
fn own_value() -> Unit raise {
  let object = @dependency.DependencyObject::new(button_type)
  object.set_extension(marker_key, @probes.Marker::new())
  object.set_value(width, 1.0)
  object.set_value(tag, Some(object))
  object.clear_value(tag)
  assert_eq(object.get_value(tag), None)
}

///|
test "an object that was its own value is freed after clear_value" {
  @probes.check_freed(own_value)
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
  let of_metadata = @probes.Marker::new()
  let of_override = @probes.Marker::new()
  let is_there = marker => marker_key.unwrap(marker_key.wrap(marker)) is Some(_)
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
    metadata=@dependency.PropertyMetadata::new(
      changed=(_, _, _, _) => assert_true(is_there(of_metadata)),
      coerce=(_, value) => {
        assert_true(is_there(of_metadata))
        value
      },
    ),
    registry~,
  )
  let pressed = @dependency.register_read_only(
    "IsPressed",
    control,
    marker_key,
    default_value=@probes.Marker::new(),
    registry~,
  )
  let metadata : @dependency.PropertyMetadata[Double] = @dependency.PropertyMetadata::new(
    default_value=1.0,
    changed=(_, _, _, _) => assert_true(is_there(of_override)),
  )
  width.override_metadata(button, metadata)
  ignore(width.add_owner(image, metadata~, registry~))
  registry.set_extension(records_key, [
    {
      registry: registry.id(),
      owner: button,
      property: width.info(),
      key: pressed.info(),
      marker: @probes.Marker::new(),
    },
  ])
  let object = @dependency.DependencyObject::new(button, registry~)
  object.set_value(width, 2.0)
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

///|
let panel_type : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Panel",
  element=true,
)

///|
/// A panel with a marker.
fn marked_panel() -> @dependency.DependencyObject raise {
  let panel = @dependency.DependencyObject::new(panel_type)
  panel.set_extension(marker_key, @probes.Marker::new())
  panel
}

///|
fn linked_tree() -> Unit raise {
  let panel = marked_panel()
  let children = [marked_panel(), marked_panel()]
  children.each(child => panel.add_logical_child(child))
  assert_eq(panel.logical_children(), children)
  children.each(child => panel.remove_logical_child(child))
  assert_eq(panel.logical_children(), [])
}

///|
test "a linked tree is freed after each element is unlinked" {
  @probes.check_freed(linked_tree)
}

///|
let child : @dependency.DependencyProperty[@dependency.DependencyObject?] = try! @dependency.register(
  "Child",
  panel_type,
  tag_key,
  default_value=None,
  metadata=@dependency.PropertyMetadata::new(logical_content=value => value),
)

///|
/// A panel that stays in use.
let long_lived : @dependency.DependencyObject = try! @dependency.DependencyObject::new(
  panel_type,
)

///|
let long_lived_items : @dependency.ElementCollection = try! @dependency.ElementCollection::new(
  long_lived,
)

///|
/// Each way in which an element leaves a parent and a collection that the program goes on to use.
fn removed_elements() -> Unit raise {
  long_lived.set_value(child, Some(marked_panel()))
  long_lived.set_value(child, Some(marked_panel()))
  long_lived.clear_value(child)
  let direct = marked_panel()
  long_lived.add_logical_child(direct)
  long_lived.remove_logical_child(direct)
  let items = long_lived_items
  for _ in 0..<3 {
    items.add(marked_panel())
  }
  items.clear()
  for _ in 0..<3 {
    items.add(marked_panel())
  }
  let first = marked_panel()
  items.insert(0, first)
  items.replace(1, marked_panel())
  items.remove(first)
  items.remove_at(2)
  items.remove_at(0)
  items.remove_at(0)
  assert_eq(items.length(), 0)
  assert_eq(long_lived.logical_children(), [])
}

///|
test "a removed element is freed while its former parent is in use" {
  @probes.check_freed(removed_elements)
}
