///|
fn decimal(coefficient : String, scale : Int32) -> @schema.XamlDecimal raise {
  @schema.XamlDecimal::new(@string.parse_bigint(coefficient), scale)
}

///|
test "decimals are equal by numeric value" {
  let one_and_a_half = decimal("15", 1)
  assert_true(one_and_a_half == decimal("150", 2))
  assert_true(one_and_a_half == decimal("15000000", 7))
  assert_false(one_and_a_half == decimal("-15", 1))
  assert_false(one_and_a_half == decimal("16", 1))
  assert_true(decimal("0", 0) == decimal("0", 28))
  assert_true(decimal("0", 3) == decimal("-0", 0))
  assert_eq(Hash::hash(one_and_a_half), Hash::hash(decimal("150", 2)))
  assert_eq(Hash::hash(decimal("0", 5)), Hash::hash(decimal("0", 0)))
  assert_eq(one_and_a_half.coefficient(), @bigint.BigInt::from_int(15))
  assert_eq(one_and_a_half.scale(), 1)
}

///|
test "decimal text keeps its scale" {
  assert_eq(decimal("150", 2).to_string(), "1.50")
  assert_eq(decimal("-5", 3).to_string(), "-0.005")
  assert_eq(decimal("42", 0).to_string(), "42")
  assert_eq(decimal("0", 1).to_string(), "0.0")
}

///|
test "decimal limits" {
  let max = "79228162514264337593543950335" // 2^96 - 1
  assert_eq(decimal(max, 0).to_string(), max)
  assert_eq(decimal("-" + max, 28).scale(), 28)
  for bad in [("79228162514264337593543950336", 0), ("1", 29), ("1", -1)] {
    let (coefficient, scale) = bad
    let failed = try decimal(coefficient, scale) |> ignore catch {
      @schema.ValueError(message) => message.contains("x:Decimal")
      _ => false
    } noraise {
      _ => false
    }
    assert_true(failed, msg="\{coefficient} \{scale}")
  }
}

///|
test "decimal, time span and array values" {
  let a = @schema.decimal_value(decimal("15", 1))
  assert_true(a == @schema.decimal_value(decimal("150", 2)))
  assert_false(a == @schema.decimal_value(decimal("15", 0)))
  guard a is Object(handle) else { fail("expected a handle") }
  assert_eq(handle.type_name(), @schema.decimal_type)
  assert_eq(@schema.as_decimal(a).map(d => d.to_string()), Some("1.5"))
  let span = @schema.XamlTimeSpan::new(36_000_000_000L)
  let b = @schema.time_span_value(span)
  assert_true(
    b == @schema.time_span_value(@schema.XamlTimeSpan::new(36_000_000_000L)),
  )
  assert_false(b == @schema.time_span_value(@schema.XamlTimeSpan::new(1L)))
  guard b is Object(handle) else { fail("expected a handle") }
  assert_eq(handle.type_name(), @schema.time_span_type)
  assert_eq(@schema.as_time_span(b).map(t => t.ticks()), Some(36_000_000_000L))
  // Different values do not all have one hash.
  let hashes = [
    a,
    @schema.decimal_value(decimal("15", 0)),
    b,
    @schema.time_span_value(@schema.XamlTimeSpan::new(1L)),
    @schema.uri_value(@schema.XamlUri::parse("a")),
    @schema.uri_value(@schema.XamlUri::parse("b")),
    @schema.enum_value({ type_name: @schema.int32_type, bits: 1, }),
    @schema.enum_value({ type_name: @schema.int32_type, bits: 2, }),
  ].map(value => Hash::hash(value))
  assert_eq(Set::from_iter(hashes.iter()).length(), hashes.length())
  assert_eq(Hash::hash(a), Hash::hash(@schema.decimal_value(decimal("150", 2))))
  assert_eq(@schema.as_time_span(a), None)
  assert_eq(@schema.as_decimal(b), None)
}

///|
test "arrays keep their item type and compare items" {
  let nan = 0.0 / 0.0
  let first = @schema.XamlArray::new(@schema.double_type, [
    Double(nan),
    Double(1.0),
  ])
  assert_true(
    first ==
    @schema.XamlArray::new(@schema.double_type, [Double(nan), Double(1.0)]),
  )
  assert_false(
    first ==
    @schema.XamlArray::new(@schema.string_type, [Double(nan), Double(1.0)]),
  )
  assert_false(
    first == @schema.XamlArray::new(@schema.double_type, [Double(1.0)]),
  )
  assert_eq(
    Hash::hash(first),
    Hash::hash(
      @schema.XamlArray::new(@schema.double_type, [Double(nan), Double(1.0)]),
    ),
  )
  let empty = @schema.XamlArray::new(@schema.string_type, [])
  assert_eq(empty.item_type, @schema.string_type)
  assert_eq(empty.items.length(), 0)
}

///|
test "the narrow primitive types are registered" {
  let context = @schema.SchemaContextBuilder::new().build()
  for
    name in [
      @schema.byte_type, @schema.int16_type, @schema.single_type, @schema.char_type,
      @schema.decimal_type, @schema.time_span_type, @schema.uri_type,
    ] {
    assert_true(context.get_type(name) is Some(_), msg=name.to_string())
  }
}
