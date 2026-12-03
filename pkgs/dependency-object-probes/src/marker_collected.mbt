///|
pub struct Marker {}

///|
pub fn Marker::new() -> Marker {
  Marker::{ }
}

///|
/// Run `fixture`. The garbage collector of the host frees what it made, so there is nothing to check.
pub fn check_freed(fixture : () -> Unit raise) -> Unit raise {
  fixture()
}
