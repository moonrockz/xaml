// What an observer of a path holds is freed, as the rest is in `reclamation_test.mbt`.

///|
fn init {
  try! @path.register_optional(tag_key, @dependency.object_key)
}

///|
/// A button with a marker.
fn marked_button() -> @dependency.DependencyObject raise {
  let button = @dependency.DependencyObject::new(button_type)
  button.set_extension(marker_key, @probes.Marker::new())
  button
}

///|
/// Observe `Tag.Tag` with a callback that holds `source` and a marker.
fn observe_tag(
  source : @dependency.DependencyObject,
  runs : Ref[Int32],
) -> @path.PathObserver raise {
  let marker = @probes.Marker::new()
  let wrapped = @dependency.object_key.wrap(source)
  @path.parse("Tag.Tag").observe(wrapped, _ => {
    if marker_key.unwrap(marker_key.wrap(marker)) is Some(_) &&
      source.owner_type() == button_type {
      runs.val += 1
    }
  })
}

///|
fn disposed_observer() -> Unit raise {
  let source = marked_button()
  let middle = marked_button()
  source.set_value(tag, Some(middle))
  let runs = Ref(0)
  let observer = observe_tag(source, runs)
  middle.set_value(tag, Some(marked_button()))
  assert_eq(runs.val, 2)
  observer.dispose()
  middle.clear_value(tag)
  assert_eq(runs.val, 2)
}

///|
test "the objects on a path and the observer are freed after dispose" {
  @probes.check_freed(disposed_observer)
}

///|
/// A button that stays in use.
let used_button : @dependency.DependencyObject = try! @dependency.DependencyObject::new(
  button_type,
)

///|
/// An observer that stays in use.
let used_observer : @path.PathObserver = try! observe_tag(used_button, Ref(0))

///|
fn replaced_object() -> Unit raise {
  ignore(used_observer)
  let middle = marked_button()
  middle.set_value(tag, Some(marked_button()))
  used_button.set_value(tag, Some(middle))
  used_button.clear_value(tag)
}

///|
test "an object that leaves the path is freed while the observer is in use" {
  @probes.check_freed(replaced_object)
}

///|
fn observer_of_an_object_in_use() -> Unit raise {
  let observer = observe_tag(used_button, Ref(0))
  observer.dispose()
}

///|
test "a disposed observer is freed while the object is in use" {
  @probes.check_freed(observer_of_an_object_in_use)
}

///|
/// The observer that the fixture below leaves in use.
let kept_observer : Ref[@path.PathObserver?] = Ref(None)

///|
/// The argument of the path and its registry have a marker.
fn disposed_observer_in_use() -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  registry.set_extension(marker_key, @probes.Marker::new())
  let owner = @dependency.register_owner_type("Button", registry~)
  let object = @dependency.DependencyObject::new(owner, registry~)
  let resolver = @path.PathResolver::new(argument_type=(_, _) => {
    Some(
      @path.ArgumentType::new("Marker", _ => {
        marker_key.wrap(@probes.Marker::new())
      }),
    )
  })
  let observer = @path.parse("[(Marker)x]", resolver~, registry~).observe(
    @dependency.object_key.wrap(object),
    _ => (),
  )
  observer.dispose()
  kept_observer.val = Some(observer)
}

///|
test "a disposed observer that is in use holds nothing" {
  @probes.check_freed(disposed_observer_in_use)
}

///|
/// A value with members that hold a marker.
fn registered_members() -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  let marker = @probes.Marker::new()
  let button = @path.register_value_type(
    button_key,
    inner=button => Some(@dependency.object_key.wrap(button.object)),
    registry~,
  )
  button.add_property("Marker", marker_key, get=button => button.marker)
  button.add_indexer(@path.int_parameter, marker_key, get=(_, _) => marker)
  let owner = @dependency.register_owner_type("Button", registry~)
  let object = @dependency.DependencyObject::new(owner, registry~)
  let source = button_key.wrap({ object, marker: @probes.Marker::new(), })
  for text in ["Marker", "[0]"] {
    let path = @path.parse(text, registry~)
    assert_true(path.get(source).read(marker_key) is Some(_))
    path.observe(source, _ => ()).dispose()
  }
}

///|
test "a registry with the members of paths is freed" {
  @probes.check_freed(registered_members)
}
