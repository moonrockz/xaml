///|
/// The message of the `DependencyError` that `f` fails with.
fn[T] failure(f : () -> T raise) -> String raise {
  try f() catch {
    error =>
      if error is @dependency.DependencyError::_ {
        error.to_string()
      } else {
        raise error
      }
  } noraise {
    _ => fail("expected a DependencyError")
  }
}

///|
/// A property with `Double` values.
fn double(
  name : String,
  owner : @dependency.OwnerType,
  registry : @dependency.PropertyRegistry,
  default_value~ : Double = 0.0,
  validate? : (Double) -> Bool,
  equal? : (Double, Double) -> Bool,
  metadata? : @dependency.PropertyMetadata[Double],
) -> @dependency.DependencyProperty[Double] raise {
  @dependency.register(
    name,
    owner,
    @dependency.double_key,
    default_value~,
    validate?,
    equal?,
    metadata?,
    registry~,
  )
}

///|
/// The text of a value of the types that the tests use.
fn text(value : @dependency.AnyValue) -> String {
  if @dependency.double_key.unwrap(value) is Some(value) {
    "\{value}"
  } else if @dependency.int_key.unwrap(value) is Some(value) {
    "\{value}"
  } else if @dependency.bool_key.unwrap(value) is Some(value) {
    "\{value}"
  } else if @dependency.string_key.unwrap(value) is Some(value) {
    @debug.to_string(value)
  } else {
    "?"
  }
}

///|
/// The changes that `object` notifies from now on, such as `Width 0 -> 10`.
fn record(object : @dependency.DependencyObject) -> Array[String] {
  let changes = []
  ignore(
    object.add_change_handler((_, property, old, new) => {
      changes.push("\{property.name()} \{text(old)} -> \{text(new)}")
    }),
  )
  changes
}

///|
/// An error that a callback of a test raises.
priv suberror Failed {
  Failed(String)
}

///|
/// Whether `f` fails with `Failed(reason)`.
fn[T] fails_with(reason : String, f : () -> T raise) -> Bool raise {
  try f() catch {
    Failed(actual) => actual == reason
    error => raise error
  } noraise {
    _ => false
  }
}
