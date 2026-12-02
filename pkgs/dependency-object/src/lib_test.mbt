///|
test "version is a three-part numeric version" {
  let parts = @dependency-object.version().split(".").to_array()
  assert_eq(parts.length(), 3)
  for part in parts {
    assert_false(part.is_empty())
    assert_true(part.iter().all(c => c >= '0' && c <= '9'))
  }
}
