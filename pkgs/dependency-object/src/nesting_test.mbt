// The guard stops every recursion through user code before the stack is full, on every target.

///|
/// Check that a top-level change can nest as deep as the limit, which it cannot when an error left some depth behind.
fn check_depth_is_restored() -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let property = double("C", owner, registry)
  let object = @dependency.DependencyObject::new(owner, registry~)
  let changes = record(object)
  let limit = @dependency.nesting_limit.to_double()
  ignore(
    object.add_change_handler((object, _, _, _) => {
      let value = object.get_value(property)
      if value < limit {
        object.set_value(property, value + 1.0)
      }
    }),
  )
  object.set_value(property, 1.0)
  assert_eq(changes.length(), @dependency.nesting_limit)
}

///|
/// The message for `label` one level past the limit.
fn nesting_message(label : String) -> String {
  "`\{label}` is more than \{@dependency.nesting_limit} levels deep in changes that cause each other"
}

///|
test "a handler that changes its property again" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let property = double("A", owner, registry)
  let object = @dependency.DependencyObject::new(owner, registry~)
  ignore(
    object.add_change_handler((object, _, _, _) => {
      object.set_value(property, object.get_value(property) + 1.0)
    }),
  )
  assert_eq(
    failure(() => object.set_value(property, 1.0)),
    nesting_message("Control.A"),
  )
  // The values that were set before the limit stay.
  assert_eq(object.get_value(property), @dependency.nesting_limit.to_double())
  check_depth_is_restored()
}

///|
test "a coercion that changes its property again" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let own : Ref[@dependency.DependencyProperty[Double]?] = Ref(None)
  let property = double(
    "B",
    owner,
    registry,
    metadata=@dependency.PropertyMetadata::new(coerce=(object, value) => {
      if own.val is Some(property) {
        object.set_value(property, value + 1.0)
      }
      value
    }),
  )
  own.val = Some(property)
  let object = @dependency.DependencyObject::new(owner, registry~)
  assert_eq(
    failure(() => object.set_value(property, 1.0)),
    nesting_message("Control.B"),
  )
  assert_eq(object.get_value(property), 0.0)
  check_depth_is_restored()
}

///|
/// Check the property that `register` makes with a callback that changes the property again and catches the error.
fn check_callback_without_errors(
  register : (
    @dependency.OwnerType,
    @dependency.PropertyRegistry,
    (Double) -> Unit,
  ) -> @dependency.DependencyProperty[Double] raise,
) -> Unit raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let object = @dependency.DependencyObject::new(owner, registry~)
  let own : Ref[@dependency.DependencyProperty[Double]?] = Ref(None)
  let calls = Ref(0)
  let messages = []
  let property = register(owner, registry, value => {
    guard own.val is Some(property) else { return }
    calls.val += 1
    object.set_value(property, value + 1.0) catch {
      error => messages.push(error.to_string())
    }
  })
  own.val = Some(property)
  object.set_value(property, 1.0)
  assert_eq(calls.val, @dependency.nesting_limit)
  assert_eq(messages, [nesting_message(property.info().to_string())])
  check_depth_is_restored()
}

///|
test "a validation that changes its property again" {
  check_callback_without_errors((owner, registry, callback) => {
    double("V", owner, registry, validate=value => {
      callback(value)
      true
    })
  })
}

///|
test "a comparison that changes its property again" {
  check_callback_without_errors((owner, registry, callback) => {
    double("E", owner, registry, equal=(a, _) => {
      callback(a)
      false
    })
  })
}

///|
test "a change that raises an event that makes the change" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let width = double("Width", owner, registry)
  let object = @dependency.DependencyObject::new(owner, registry~)
  // This is what a raise of a routed event does.
  let click = () => {
    @dependency.guard_nesting("Click", () => {
      object.set_value(width, 1.0 - object.get_value(width))
    })
  }
  ignore(object.add_change_handler((_, _, _, _) => click()))
  // Clicks are at the odd levels.
  let last = if @dependency.nesting_limit % 2 == 0 {
    "Click"
  } else {
    "Control.Width"
  }
  assert_eq(failure(click), nesting_message(last))
  assert_eq(@dependency.guard_nesting("Click", () => 1), 1)
  check_depth_is_restored()
}
