///|
/// Something that counts itself while it exists.
pub type Marker

///|
pub extern "C" fn Marker::new() -> Marker = "probe_new_marker"

///|
extern "C" fn markers() -> Int32 = "probe_markers"

///|
/// Run `fixture` and fail when a marker that it made still exists.
pub fn check_freed(fixture : () -> Unit raise) -> Unit raise {
  let before = markers()
  fixture()
  assert_eq(markers(), before)
}
