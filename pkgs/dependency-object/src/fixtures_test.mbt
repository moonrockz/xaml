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
