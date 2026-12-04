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
    Hash::hash(@nodes.XamlValue::Double(nan)),
    Hash::hash(@nodes.XamlValue::Double(nan)),
  )
  assert_true(
    @nodes.XamlValue::list([Double(nan)]) ==
    @nodes.XamlValue::list([Double(nan)]),
  )
  assert_false(@nodes.XamlValue::Double(nan) == Double(1.0))
  assert_true(@nodes.XamlValue::Double(0.0) == Double(-0.0))
  assert_eq(
    Hash::hash(@nodes.XamlValue::Double(0.0)),
    Hash::hash(@nodes.XamlValue::Double(-0.0)),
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
  assert_eq(Hash::hash(first), Hash::hash(second))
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

///|
test "Byte, Int16, Single and Char are distinct cases" {
  let byte : @nodes.XamlValue = Byte(b'\x01')
  let int16 : @nodes.XamlValue = Int16(1)
  let single : @nodes.XamlValue = Single(1.0)
  let char : @nodes.XamlValue = Char(0x61)
  let values : Array[@nodes.XamlValue] = [
    byte,
    int16,
    Int(1),
    Int64(1L),
    single,
    Double(1.0),
    char,
    String("a"),
  ]
  for i, a in values {
    for j, b in values {
      assert_eq(a == b, i == j, msg="\{i} \{j}")
    }
  }
  assert_true(byte == Byte(b'\x01'))
  assert_true(char == Char(0x61))
  assert_false(char == Char(0x62))
  assert_true(single == Single(1.0))
  assert_eq(Hash::hash(int16), Hash::hash(@nodes.XamlValue::Int16(1)))
}

///|
test "Single NaN equals Single NaN but not Double NaN" {
  let nan : Float = Float::from_double(0.0 / 0.0)
  let single : @nodes.XamlValue = Single(nan)
  assert_true(single == Single(nan))
  assert_eq(Hash::hash(single), Hash::hash(@nodes.XamlValue::Single(nan)))
  assert_false(single == Double(0.0 / 0.0))
  assert_true(
    @nodes.XamlValue::list([single]) == @nodes.XamlValue::list([single]),
  )
  assert_true(@nodes.XamlValue::Single(0.0) == Single(-0.0))
  assert_eq(
    Hash::hash(@nodes.XamlValue::Single(0.0)),
    Hash::hash(@nodes.XamlValue::Single(-0.0)),
  )
}

///|
test "debug output of the narrow cases" {
  let values : Array[@nodes.XamlValue] = [
    Byte(b'\xFF'),
    Int16(-2),
    Single(1.5),
    Char(0xE9),
  ]
  assert_eq(values.map(v => @debug.to_string(v)), [
    "Byte(255)", "Int16(-2)", "Single(1.5)", "Char(U+00E9)",
  ])
}

///|
test "two handles of one object" {
  let label_type = @nodes.XamlTypeName::new("urn:ui", "Label")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let label = { label: "a", }
  let first = key.wrap(label_type, label)
  let second = key.wrap(label_type, label)
  assert_true(first == second)
  assert_false(first.is_value())
  assert_eq(first.key_id(), key.id())
  assert_eq(first.key_id(), second.key_id())
  assert_eq(first.object_hash(), None)
  assert_eq(Hash::hash(first), Hash::hash(second))
}

///|
test "a value type key classifies its handles as values" {
  let thickness_type = @nodes.XamlTypeName::new("urn:ui", "Thickness")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new(equal=(a, b) => {
    a.label == b.label
  })
  let first = key.wrap(thickness_type, { label: "1,2", })
  let second = key.wrap(thickness_type, { label: "1,2", })
  assert_true(first == second)
  assert_true(first.is_value())
  assert_true(second.is_value())
}

///|
test "a handle carries its runtime type whatever member holds it" {
  let button_type = @nodes.XamlTypeName::new("urn:ui", "Button")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new()
  let button = key.wrap(button_type, { label: "ok", })
  let as_control : @nodes.XamlValue = Object(button)
  let as_button : @nodes.XamlValue = Object(button)
  guard (as_control, as_button) is (Object(a), Object(b)) else {
    fail("expected objects")
  }
  assert_eq(a.type_name(), button_type)
  assert_eq(a.key_id(), b.key_id())
  assert_true(a == b)
}

///|
test "an object key hash" {
  let label_type = @nodes.XamlTypeName::new("urn:ui", "Label")
  let key : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new(hash=w => {
    w.label.hash()
  })
  let label = { label: "a", }
  let first = key.wrap(label_type, label)
  assert_eq(first.object_hash(), Some("a".hash()))
  assert_false(first.is_value())
  // Handles of one object hash alike, through the key's hash as well.
  assert_eq(Hash::hash(first), Hash::hash(key.wrap(label_type, label)))
  let values : @nodes.ObjectKey[Widget] = @nodes.ObjectKey::new(
    equal=(a, b) => a.label == b.label,
    hash=w => w.label.hash(),
  )
  let one = values.wrap(label_type, { label: "x", })
  let two = values.wrap(label_type, { label: "x", })
  assert_true(one == two)
  assert_eq(Hash::hash(one), Hash::hash(two))
  let table : Map[@nodes.XamlObject, Int32] = Map([])
  table[one] = 1
  assert_eq(table.get(two), Some(1))
}
