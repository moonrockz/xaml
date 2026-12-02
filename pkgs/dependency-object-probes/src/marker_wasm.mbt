///|
/// Something large enough to see in the size of the memory.
#warnings("-unused_field")
pub struct Marker {
  priv bytes : Bytes
}

///|
pub fn Marker::new() -> Marker {
  { bytes: Bytes::make(4096, b'\xff'), }
}

///|
extern "wasm" fn memory_pages() -> Int32 =
  #|(func (result i32) (memory.size))

///|
/// Run `fixture` so often that its markers need more than 1,000 pages of 64 KiB when nothing frees them, and fail when
/// the memory grows by more than 16 pages.
pub fn check_freed(fixture : () -> Unit raise) -> Unit raise {
  let before = memory_pages()
  for _ in 0..<16000 {
    fixture()
  }
  assert_true(memory_pages() - before <= 16)
}
