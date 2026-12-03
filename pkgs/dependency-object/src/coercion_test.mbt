// The model is `RangeBase` of WPF, which coerces `Value` to the range from `Minimum` to `Maximum`.

///|
/// An object with such properties, on which a change of a limit does not coerce `Value`.
priv struct Range {
  object : @dependency.DependencyObject
  minimum : @dependency.DependencyProperty[Double]
  maximum : @dependency.DependencyProperty[Double]
  value : @dependency.DependencyProperty[Double]
}

///|
fn Range::new(
  minimum~ : Double = 0.0,
  maximum~ : Double = 10.0,
  validate? : (Double) -> Bool,
) -> Range raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let minimum = double("Minimum", owner, registry, default_value=minimum)
  let maximum = double("Maximum", owner, registry, default_value=maximum)
  let value = double(
    "Value",
    owner,
    registry,
    validate?,
    metadata=@dependency.PropertyMetadata::new(coerce=(object, value) => {
      let value = value.max(object.get_value(minimum))
      value.min(object.get_value(maximum))
    }),
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  { object, minimum, maximum, value, }
}

///|
/// The effective value and the local value of `Value`.
fn Range::values(self : Range) -> (Double, Double?) raise {
  (self.object.get_value(self.value), self.object.read_local_value(self.value))
}

///|
test "a value is coerced and the local value stays" {
  let range = Range::new()
  let changes = record(range.object)
  range.object.set_value(range.value, 15.0)
  debug_inspect(range.values(), content="(10, Some(15))")
  range.object.set_value(range.maximum, 20.0)
  range.object.coerce_value(range.value)
  debug_inspect(range.values(), content="(15, Some(15))")
  debug_inspect(
    changes,
    content=(
      #|["Value 0 -> 10", "Maximum 10 -> 20", "Value 10 -> 15"]
    ),
  )
}

///|
test "a coerced value is not validated" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let value = double(
    "Value",
    owner,
    registry,
    validate=value => value < 100.0,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, _) => 200.0),
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  object.set_value(value, 5.0)
  assert_eq(object.get_value(value), 200.0)
}

///|
test "an error of a coercion leaves the old value" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let maximum = double("Maximum", owner, registry)
  let value = double(
    "Value",
    owner,
    registry,
    metadata=@dependency.PropertyMetadata::new(coerce=(object, value) => {
      if value == 7.0 {
        object.set_value(maximum, 50.0)
        raise Failed("seven")
      }
      value
    }),
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  object.set_value(value, 3.0)
  let changes = record(object)
  assert_true(fails_with("seven", () => object.set_value(value, 7.0)))
  assert_eq(object.get_value(value), 3.0)
  assert_eq(object.read_local_value(value), Some(3.0))
  debug_inspect(
    changes,
    content=(
      #|["Maximum 0 -> 50"]
    ),
  )
}

///|
test "a coercion that sets its own property" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let own : Ref[@dependency.DependencyProperty[Double]?] = Ref(None)
  let value = double(
    "Value",
    owner,
    registry,
    metadata=@dependency.PropertyMetadata::new(coerce=(object, value) => {
      if value == 1.0 && own.val is Some(property) {
        object.set_value(property, 2.0)
      }
      value
    }),
  )
  own.val = Some(value)
  let object = @dependency.DependencyObject::new(owner, registry~)
  let changes = record(object)
  object.set_value(value, 1.0)
  assert_eq(object.get_value(value), 1.0)
  debug_inspect(
    changes,
    content=(
      #|["Value 0 -> 2", "Value 0 -> 1"]
    ),
  )
}

///|
test "a default is coerced only by coerce_value" {
  let range = Range::new(minimum=1.0)
  let changes = record(range.object)
  debug_inspect(range.values(), content="(0, None)")
  range.object.set_value(range.value, 5.0)
  range.object.clear_value(range.value)
  debug_inspect(range.values(), content="(0, None)")
  range.object.coerce_value(range.value)
  debug_inspect(range.values(), content="(1, None)")
  // The result stays until the next evaluation.
  range.object.set_value(range.minimum, 0.0)
  debug_inspect(range.values(), content="(1, None)")
  range.object.coerce_value(range.value)
  debug_inspect(range.values(), content="(0, None)")
  debug_inspect(
    changes,
    content=(
      #|[
      #|  "Value 0 -> 5",
      #|  "Value 5 -> 0",
      #|  "Value 0 -> 1",
      #|  "Minimum 1 -> 0",
      #|  "Value 1 -> 0",
      #|]
    ),
  )
}

///|
test "a change of one property coerces another" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let of_value : Ref[@dependency.DependencyProperty[Double]?] = Ref(None)
  let maximum = double(
    "Maximum",
    owner,
    registry,
    default_value=10.0,
    metadata=@dependency.PropertyMetadata::new(changed=(object, _, _, _) => {
      if of_value.val is Some(value) {
        object.coerce_value(value)
      }
    }),
  )
  let value = double(
    "Value",
    owner,
    registry,
    metadata=@dependency.PropertyMetadata::new(coerce=(object, value) => {
      value.min(object.get_value(maximum))
    }),
  )
  of_value.val = Some(value)
  let object = @dependency.DependencyObject::new(owner, registry~)
  object.set_value(value, 8.0)
  let changes = record(object)
  object.set_value(maximum, 5.0)
  // The nested change is notified first.
  debug_inspect(
    changes,
    content=(
      #|["Value 8 -> 5", "Maximum 10 -> 5"]
    ),
  )
}

///|
test "a current value over a local value and over the default" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ToggleButton", registry~)
  let checked = @dependency.register(
    "IsChecked",
    owner,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  let changes = record(object)
  let values = () => {
    (object.get_value(checked), object.read_local_value(checked))
  }
  object.set_current_value(checked, true)
  debug_inspect(values(), content="(true, Some(true))")
  object.clear_value(checked)
  debug_inspect(values(), content="(false, None)")
  object.set_value(checked, false)
  object.set_current_value(checked, true)
  debug_inspect(values(), content="(true, Some(true))")
  // A new local value discards the current value, also when it is equal to the old local value.
  object.set_value(checked, false)
  debug_inspect(values(), content="(false, Some(false))")
  object.set_current_value(checked, true)
  // A current value equal to the base leaves no current value, so there is nothing to apply again.
  object.set_current_value(checked, false)
  object.coerce_value(checked)
  debug_inspect(values(), content="(false, Some(false))")
  debug_inspect(
    changes,
    content=(
      #|[
      #|  "IsChecked false -> true",
      #|  "IsChecked true -> false",
      #|  "IsChecked false -> true",
      #|  "IsChecked true -> false",
      #|  "IsChecked false -> true",
      #|  "IsChecked true -> false",
      #|]
    ),
  )
}

///|
test "a current value equal to the default is not a local value" {
  let range = Range::new()
  range.object.set_current_value(range.value, 0.0)
  debug_inspect(range.values(), content="(0, None)")
}

///|
test "a coercion replaces the current value" {
  let range = Range::new()
  range.object.set_value(range.value, 5.0)
  let changes = record(range.object)
  range.object.set_current_value(range.value, 15.0)
  debug_inspect(range.values(), content="(10, Some(5))")
  range.object.set_value(range.maximum, 20.0)
  range.object.coerce_value(range.value)
  debug_inspect(range.values(), content="(5, Some(5))")
  debug_inspect(
    changes,
    content=(
      #|["Value 5 -> 10", "Maximum 10 -> 20", "Value 10 -> 5"]
    ),
  )
}

///|
test "coerce_value sets the current value again" {
  let valid = Ref(true)
  let range = Range::new(maximum=20.0, validate=value => {
    valid.val || value != 15.0
  })
  range.object.set_value(range.value, 5.0)
  range.object.set_current_value(range.value, 15.0)
  let changes = record(range.object)
  range.object.coerce_value(range.value)
  debug_inspect(range.values(), content="(15, Some(15))")
  // So the value is validated again too.
  valid.val = false
  assert_eq(
    failure(() => range.object.coerce_value(range.value)),
    "15 is not a valid value of `RangeBase.Value`",
  )
  debug_inspect(range.values(), content="(15, Some(15))")
  assert_eq(changes, [])
}

///|
test "a current value equal to the base coerces the base" {
  let range = Range::new(maximum=20.0)
  range.object.set_value(range.value, 5.0)
  range.object.set_current_value(range.value, 15.0)
  range.object.set_value(range.maximum, 4.0)
  let changes = record(range.object)
  range.object.set_current_value(range.value, 5.0)
  debug_inspect(range.values(), content="(4, Some(5))")
  debug_inspect(
    changes,
    content=(
      #|["Value 15 -> 4"]
    ),
  )
}

///|
test "coerce a value whose type is not known" {
  let range = Range::new()
  range.object.set_value(range.value, 15.0)
  range.object.set_value(range.maximum, 20.0)
  range.value.info().coerce_value(range.object)
  debug_inspect(range.values(), content="(15, Some(15))")
  let other = Range::new()
  let message = failure(() => other.value.info().coerce_value(range.object))
  assert_eq(failure(() => range.object.coerce_value(other.value)), message)
}
