// What handlers of events hold is freed, as the rest is in `reclamation_test.mbt`.

///|
let press : @events.RoutedEvent[Unit] = try! @events.register_routed_event(
  "Press",
  Bubble,
  panel_type,
  @dependency.unit_key,
)

///|
/// Add a handler that has `element` and a marker, and counts its runs.
fn add_capturing(
  element : @dependency.DependencyObject,
  runs : Ref[Int32],
) -> @dependency.HandlerToken raise {
  let marker = @probes.Marker::new()
  @events.add_handler(element, press, (_, _) => {
    if marker_key.unwrap(marker_key.wrap(marker)) is Some(_) &&
      element.owner_type() == panel_type {
      runs.val += 1
    }
  })
}

///|
fn raise_press(element : @dependency.DependencyObject) -> Unit raise {
  @events.raise_event(element, @events.RoutedEventArgs::new((), event=press))
}

///|
fn captured_by_removed_handlers() -> Unit raise {
  let element = marked_panel()
  let runs = Ref(0)
  let tokens = [add_capturing(element, runs), add_capturing(element, runs)]
  raise_press(element)
  assert_eq(runs.val, 2)
  for token in tokens {
    assert_true(@events.remove_handler(element, token))
  }
  raise_press(element)
  assert_eq(runs.val, 2)
}

///|
test "an element that its handlers captured is freed after remove_handler" {
  @probes.check_freed(captured_by_removed_handlers)
}

///|
fn captured_by_released_handlers() -> Unit raise {
  let element = marked_panel()
  let runs = Ref(0)
  let token = add_capturing(element, runs)
  ignore(add_capturing(element, runs))
  @events.release_handlers(element)
  raise_press(element)
  assert_eq(runs.val, 0)
  assert_false(@events.remove_handler(element, token))
}

///|
test "an element that its handlers captured is freed after release_handlers" {
  @probes.check_freed(captured_by_released_handlers)
}

///|
/// The first handler of a panel that stays in use.
let long_lived_runs : Ref[Int32] = Ref(0)

///|
fn removed_handler() -> Unit raise {
  // Another handler keeps the list of the panel.
  if long_lived_runs.val == 0 {
    ignore(
      @events.add_handler(long_lived, press, (_, _) => long_lived_runs.val += 1),
    )
  }
  let token = add_capturing(long_lived, Ref(0))
  assert_true(@events.remove_handler(long_lived, token))
  raise_press(long_lived)
}

///|
test "a removed handler is freed while its element is in use" {
  @probes.check_freed(removed_handler)
}

///|
/// Class handlers with the registry, a type and an element of it.
fn captured_by_class_handlers() -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  registry.set_extension(marker_key, @probes.Marker::new())
  let button = @dependency.register_owner_type(
    "Button",
    element=true,
    registry~,
  )
  let click = @events.register_routed_event(
    "Click",
    Bubble,
    button,
    @dependency.unit_key,
    registry~,
  )
  let element = @dependency.DependencyObject::new(button, registry~)
  let runs = Ref(0)
  for _ in 0..<2 {
    @events.register_class_handler(
      button,
      click,
      (sender, _) => {
        if sender == element && registry.id() == button.registry_id() {
          runs.val += 1
        }
      },
      registry~,
    )
  }
  let args = @events.RoutedEventArgs::new((), event=click)
  @events.raise_event(element, args)
  assert_eq(runs.val, 2)
  @events.release_class_handlers(registry)
  @events.raise_event(element, args)
  assert_eq(runs.val, 2)
}

///|
test "a registry that its class handlers captured is freed after release_class_handlers" {
  @probes.check_freed(captured_by_class_handlers)
}
