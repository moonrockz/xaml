///|
/// Two panels with the collections of their children, and three buttons.
priv struct Panels {
  kit : Toolkit
  panel1 : @dependency.DependencyObject
  panel2 : @dependency.DependencyObject
  items1 : @dependency.ElementCollection
  items2 : @dependency.ElementCollection
  a : @dependency.DependencyObject
  b : @dependency.DependencyObject
  c : @dependency.DependencyObject
}

///|
fn Panels::new() -> Panels raise {
  let kit = Toolkit::new()
  let panel1 = kit.new_object(kit.panel)
  let panel2 = kit.new_object(kit.panel)
  {
    kit,
    panel1,
    panel2,
    items1: @dependency.ElementCollection::new(panel1),
    items2: @dependency.ElementCollection::new(panel2),
    a: kit.new_object(kit.button),
    b: kit.new_object(kit.button),
    c: kit.new_object(kit.button),
  }
}

///|
test "read a collection" {
  let { items1: items, a, b, c, .. } = Panels::new()
  assert_eq(items.length(), 0)
  items.add(a)
  items.add(b)
  assert_eq(items.length(), 2)
  assert_eq(items.get(0), Some(a))
  assert_eq(items.get(1), Some(b))
  assert_eq(items.get(2), None)
  assert_eq(items.get(-1), None)
  assert_true(items.contains(b))
  assert_false(items.contains(c))
  // The elements are those at the time of the call.
  let found = items.iter()
  items.remove(a)
  assert_eq(found.to_array(), [a, b])
}

///|
test "a collection links what it gets and unlinks what it loses" {
  let { panel1, items1: items, a, b, c, .. } = Panels::new()
  let check : (Array[@dependency.DependencyObject]) -> Unit raise = expected => {
    assert_eq(items.iter().to_array(), expected)
    assert_children(panel1, expected)
    for element in [a, b, c] {
      if !expected.contains(element) {
        assert_eq(element.logical_parent(), None)
      }
      assert_eq(items.contains(element), expected.contains(element))
    }
  }
  items.add(a)
  check([a])
  items.replace(0, b)
  check([b])
  items.insert(0, c)
  check([c, b])
  items.insert(2, a)
  check([c, b, a])
  items.remove(b)
  check([c, a])
  items.remove_at(0)
  check([a])
  items.add(b)
  items.add(c)
  check([a, b, c])
  items.clear()
  check([])
  items.clear()
  items.add(a)
  check([a])
}

///|
test "an index that a collection does not have" {
  let { items1: items, a, b, .. } = Panels::new()
  items.add(a)
  for index in [-1, 2] {
    assert_eq(
      failure(() => items.insert(index, b)),
      "the index \{index} is not one of the 2 possible ones",
    )
  }
  for index in [-1, 1] {
    let message = "the index \{index} is not one of the 1 possible ones"
    assert_eq(failure(() => items.replace(index, b)), message)
    assert_eq(failure(() => items.remove_at(index)), message)
  }
  assert_eq(items.iter().to_array(), [a])
  assert_eq(b.logical_parent(), None)
}

///|
test "a collection rejects an element of another parent" {
  let { panel2, items1, a, b, .. } = Panels::new()
  panel2.add_logical_child(a)
  items1.add(b)
  assert_eq(failure(() => items1.add(a)), has_parent)
  assert_eq(failure(() => items1.insert(0, a)), has_parent)
  assert_eq(failure(() => items1.replace(0, a)), has_parent)
  assert_eq(items1.iter().to_array(), [b])
  assert_children(panel2, [a])
}

///|
test "a collection rejects an element that is in another slot" {
  let { panel1, items1: items, a, b, .. } = Panels::new()
  items.add(a)
  items.add(b)
  let message = "\{@debug.to_string(a)} is in the collection already, at the index 0"
  assert_eq(failure(() => items.add(a)), message)
  assert_eq(failure(() => items.insert(2, a)), message)
  assert_eq(failure(() => items.replace(1, a)), message)
  // Nothing happens when the slot has this element.
  items.replace(0, a)
  assert_eq(items.iter().to_array(), [a, b])
  assert_children(panel1, [a, b])
}

///|
test "a collection has only elements, and only of its registry" {
  let { kit, panel1, items1: items, .. } = Panels::new()
  let brush_type = @dependency.register_owner_type(
    "Brush",
    registry=kit.registry,
  )
  let brush = kit.new_object(brush_type)
  assert_eq(
    failure(() => items.add(brush)),
    "a `Brush` object cannot be in an element collection, because `Brush` is not an element type",
  )
  assert_eq(
    failure(() => @dependency.ElementCollection::new(brush)),
    "a `Brush` object has no logical children, because `Brush` is not an element type",
  )
  let other = Toolkit::new()
  let button = other.new_object(other.button)
  assert_eq(
    failure(() => items.add(button)),
    "a `Button` object cannot be a logical child of a `Panel` object of another registry",
  )
  assert_eq(button.logical_parent(), None)
  assert_eq(items.length(), 0)
  assert_eq(panel1.logical_children(), [])
}

///|
test "a collection gets an element that its owner has already" {
  let { panel1, items1: items, a, b, .. } = Panels::new()
  panel1.add_logical_child(a)
  items.add(b)
  items.add(a)
  assert_eq(items.iter().to_array(), [b, a])
  // The element keeps its place among the logical children.
  assert_children(panel1, [a, b])
}

///|
test "a collection removes an element that it does not have" {
  let { panel1, panel2, items1: items, a, b, .. } = Panels::new()
  panel1.add_logical_child(a)
  panel2.add_logical_child(b)
  items.remove(a)
  items.remove(b)
  assert_eq(a.logical_parent(), None)
  assert_eq(panel1.logical_children(), [])
  assert_children(panel2, [b])
}

///|
test "a direct removal leaves the slot" {
  let { panel1, panel2, items1: items, a, b, .. } = Panels::new()
  items.add(a)
  items.add(b)
  panel1.remove_logical_child(a)
  assert_eq(a.logical_parent(), None)
  assert_children(panel1, [b])
  assert_eq(items.iter().to_array(), [a, b])
  // The collection does not unlink the element from its new parent.
  panel2.add_logical_child(a)
  assert_eq(failure(() => items.add(a)), has_parent)
  items.remove(a)
  assert_eq(items.iter().to_array(), [b])
  assert_children(panel2, [a])
}

///|
test "the place of an item among the logical children" {
  let { kit, panel1, items1: items, a, b, c, .. } = Panels::new()
  guard! Array::makei(2, _ => kit.new_object(kit.button)) is [d, e]
  for element in [a, b, c] {
    items.add(element)
  }
  panel1.remove_logical_child(b)
  items.insert(1, d)
  assert_eq(items.iter().to_array(), [a, d, b, c])
  assert_children(panel1, [a, d, c])
  panel1.add_logical_child(e)
  items.remove(b)
  // No later slot has a logical child of the panel, so this one comes last.
  items.replace(2, b)
  assert_eq(items.iter().to_array(), [a, d, b])
  assert_children(panel1, [a, d, e, b])
}
