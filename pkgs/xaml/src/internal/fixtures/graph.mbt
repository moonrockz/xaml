// The comparison of two graphs of elements.

///|
/// Check that the graph of `actual` has the shape and the values of the graph of `expected`: equal objects in
/// the same places, shared in the same way. A member that is null and one that was never set are the same, and
/// so are a generated name and no name, and an empty container and one that no getter has made. `source` describes `actual`.
pub fn expect_same_graph(
  expected : @nodes.XamlValue,
  actual : @nodes.XamlValue,
  source : String,
) -> Unit raise {
  let pending = [(expected, actual, "the root")]
  // The elements of the two graphs that are in one place.
  let pairs : Array[(Element, Element)] = []
  while pending.pop() is Some((left, right, path)) {
    let check = (same : Bool, what : String) => {
      if !same {
        fail("\{what} differs at \{path} in \{source}")
      }
    }
    let items = match (left, @schema.as_array(left)) {
      (List(items), _) => Some(items)
      (_, Some(array)) => Some(array.items)
      _ => None
    }
    if items is Some(items) {
      guard @schema.as_array(right) is Some(array) else {
        fail("no array at \{path} in \{source}")
      }
      check(items.length() == array.items.length(), "the length")
      if @schema.as_array(left) is Some({ item_type, .. }) {
        check(item_type == array.item_type, "the item type")
      }
      for i, item in items {
        pending.push((item, array.items[i], "\{path}[\{i}]"))
      }
      continue
    }
    let left_element = if left is Object(handle) {
      element_key.unwrap(handle)
    } else {
      None
    }
    let right_element = if right is Object(handle) {
      element_key.unwrap(handle)
    } else {
      None
    }
    guard (left_element, right_element) is (Some(left), Some(right)) else {
      check(left == right, "the value")
      continue
    }
    check(left.type_name == right.type_name, "the type")
    let mut is_known = false
    for pair in pairs {
      let is_left = physical_equal(pair.0, left)
      check(is_left == physical_equal(pair.1, right), "the identity")
      is_known = is_known || is_left
    }
    if is_known {
      continue
    }
    pairs.push((left, right))
    for name in [..left.values.keys(), ..right.values.keys()] {
      let left_value = left.values.get(name).unwrap_or(Null)
      let right_value = right.values.get(name).unwrap_or(Null)
      let is_generated = left_value is (Null | String("")) &&
        (
          (right_value is String(text) && text.has_prefix("__ReferenceID")) ||
          (name == "Name" && right_value is Null)
        )
      // A getter makes its container when it is first asked for it.
      let is_untouched = match (left.values.get(name), right.values.get(name)) {
        (Some(own), None) | (None, Some(own)) =>
          own is Object(handle) &&
          element_key.unwrap(handle) is Some({ values, items, .. }) &&
          values.is_empty() &&
          items.is_empty()
        _ => false
      }
      if !is_generated && !is_untouched {
        pending.push((left_value, right_value, "\{path}.\{name}"))
      }
    }
    check(left.items.length() == right.items.length(), "the number of items")
    for i, item in left.items {
      let other = right.items[i]
      pending.push((item.0, other.0, "the key of \{path}[\{i}]"))
      pending.push((item.1, other.1, "\{path}[\{i}]"))
    }
    check(
      left.attached.length() == right.attached.length(),
      "the number of attached members",
    )
    for entry in left.attached {
      let (name, value) = entry
      guard right.attached.iter().find_first(other => other.0 == name)
        is Some((_, other)) else {
        fail("no \{name.name()} at \{path} in \{source}")
      }
      pending.push((value, other, "\{path}.(\{name.name()})"))
    }
  }
}
