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

///|
test "NaN equals NaN" {
  let nan = 0.0 / 0.0
  assert_true(@nodes.XamlValue::Double(nan) == Double(nan))
  assert_eq(
    @nodes.XamlValue::Double(nan).hash(),
    @nodes.XamlValue::Double(nan).hash(),
  )
  assert_true(
    @nodes.XamlValue::list([Double(nan)]) ==
    @nodes.XamlValue::list([Double(nan)]),
  )
  assert_false(@nodes.XamlValue::Double(nan) == Double(1.0))
  assert_true(@nodes.XamlValue::Double(0.0) == Double(-0.0))
  assert_eq(
    @nodes.XamlValue::Double(0.0).hash(),
    @nodes.XamlValue::Double(-0.0).hash(),
  )
}

///|
test "distinct numeric cases are not equal" {
  assert_false(@nodes.XamlValue::Int(1) == Int64(1L))
  assert_false(@nodes.XamlValue::Int(1) == Double(1.0))
  assert_false(@nodes.XamlValue::Null == String(""))
}

///|
/// A list nested in a list `depth` times around `Int(1)`.
fn nested_value(depth : Int32) -> @nodes.XamlValue {
  let mut value : @nodes.XamlValue = Int(1)
  for _ in 0..<depth {
    value = @nodes.XamlValue::list([String("a"), value])
  }
  value
}

///|
test "a deeply nested value list is compared, hashed and debug-formatted" {
  let depth = 10000
  let first = nested_value(depth)
  let second = nested_value(depth)
  assert_true(first == second)
  assert_false(first == nested_value(depth - 1))
  assert_eq(first.hash(), second.hash())
  let debug = @debug.to_string(first)
  assert_true(debug.has_prefix("List([String(\"a\"), List([String(\"a\"), "))
  assert_eq(debug, @debug.to_string(second))
  let node : @nodes.XamlNode = Value(first)
  assert_true(node == Value(second))
  assert_eq(@debug.to_string(node), "Value(\{debug})")
}

///|
test "debug output of values" {
  let values : Array[@nodes.XamlValue] = [
    Null,
    Bool(true),
    Int(-1),
    Int64(2L),
    Double(1.5),
    String("q\"t"),
    @nodes.XamlValue::list([]),
  ]
  assert_eq(values.map(v => @debug.to_string(v)), [
    "Null", "Bool(true)", "Int(-1)", "Int64(2)", "Double(1.5)", "String(\"q\\\"t\")",
    "List([])",
  ])
}
