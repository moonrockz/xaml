///|
/// A pseudo-random number below `limit`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 16) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// An object with a property `Value` that is coerced to a maximum and takes only values of 0 and more, and `NaN`.
priv struct Subject {
  object : @dependency.DependencyObject
  maximum : Ref[Double]
  value : @dependency.DependencyProperty[Double]
}

///|
fn Subject::new() -> Subject raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let maximum = Ref(10.0)
  let value = double(
    "Value",
    owner,
    registry,
    default_value=3.0,
    validate=value => value.is_nan() || value >= 0.0,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, value) => {
      if value > maximum.val {
        maximum.val
      } else {
        value
      }
    }),
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  { object, maximum, value, }
}

///|
/// Values that are equal often, so that operations that change nothing are frequent.
fn random_value(state : Ref[UInt32]) -> Double {
  match random(state, 7) {
    0 => 0.0 / 0.0
    1 => -1.0
    n => n.to_double()
  }
}

///|
/// Make a random operation on `subject` and return its text.
fn Subject::step(self : Subject, state : Ref[UInt32]) -> String raise {
  let { object, maximum, value, } = self
  let next = random_value(state)
  let (text, f) : (String, () -> Unit raise) = match random(state, 8) {
    0 | 1 => ("set \{next}", () => object.set_value(value, next))
    2 | 3 =>
      ("set current \{next}", () => object.set_current_value(value, next))
    4 => ("clear", () => object.clear_value(value))
    5 | 6 => ("coerce", () => object.coerce_value(value))
    _ => {
      let next = random(state, 8).to_double()
      ("maximum \{next}", () => maximum.val = next)
    }
  }
  f() catch {
    @dependency.DependencyError::InvalidValue(_) => return "\{text} (invalid)"
    error => raise error
  }
  text
}

///|
test "what is notified is what get_value gives before and after each operation" {
  let equal = (a : Double, b : Double) => a == b || (a.is_nan() && b.is_nan())
  for seed in 0U..<300U {
    let state = Ref(seed)
    let subject = Subject::new()
    let { object, value, .. } = subject
    let changes : Array[(Double, Double)] = []
    ignore(
      object.add_change_handler((_, property, old, new) => {
        assert_eq(property, value.info())
        guard @dependency.double_key.unwrap(old) is Some(old) &&
          @dependency.double_key.unwrap(new) is Some(new) else {
          fail("not a Double")
        }
        changes.push((old, new))
      }),
    )
    let steps = []
    for _ in 0..<30 {
      let before = object.get_value(value)
      changes.clear()
      steps.push(subject.step(state))
      let after = object.get_value(value)
      let expected = match changes {
        [] => equal(before, after)
        [(old, new)] =>
          equal(old, before) && equal(new, after) && !equal(old, new)
        _ => false
      }
      if !expected {
        fail("\{before} -> \{after} after \{steps.join(", ")}")
      }
    }
  }
}
