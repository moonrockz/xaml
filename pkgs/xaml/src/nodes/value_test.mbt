///|
struct Widget {
  label : String
}

///|
test "an object key reads back what it wrapped" {
  let widget_type = @nodes.XamlTypeName::new("urn:ui", "Widget")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let handle = key.wrap(widget_type, { label: "hello", })
  assert_eq(handle.type_name(), widget_type)
  assert_eq(key.unwrap(handle).map(w => w.label), Some("hello"))
}

///|
test "another key does not read the object" {
  let widget_type = @nodes.XamlTypeName::new("urn:ui", "Widget")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let other : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let handle = key.wrap(widget_type, { label: "hello", })
  assert_true(other.unwrap(handle) is None)
  assert_true(key.unwrap(handle) is Some(_))
}

///|
test "handles are equal when they wrap the same object" {
  let widget_type = @nodes.XamlTypeName::new("urn:ui", "Widget")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let widget = { label: "hello", }
  let first = key.wrap(widget_type, widget)
  assert_true(first == key.wrap(widget_type, widget))
  assert_false(first == key.wrap(widget_type, { label: "hello", }))
  assert_true(@nodes.XamlValue::Object(first) == Object(first))
}

///|
test "a key with an equality compares wrapped values" {
  let widget_type = @nodes.XamlTypeName::new("urn:ui", "Widget")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new(equal=(a, b) => {
    a.label == b.label
  })
  let other : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new(equal=(a, b) => {
    a.label == b.label
  })
  let first = key.wrap(widget_type, { label: "hello", })
  assert_true(first == key.wrap(widget_type, { label: "hello", }))
  assert_false(first == key.wrap(widget_type, { label: "bye", }))
  assert_false(first == other.wrap(widget_type, { label: "hello", }))
}

///|
test "list values are copies" {
  let items : Array[@nodes.XamlValue] = [Int(1), String("two")]
  let value = @nodes.XamlValue::list(items)
  items.push(Null)
  guard value is List(list) else { fail("expected a list") }
  assert_eq(list.length(), 2)
  assert_eq(value, @nodes.XamlValue::list([Int(1), String("two")]))
}
