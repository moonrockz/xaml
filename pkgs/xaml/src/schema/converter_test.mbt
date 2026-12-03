///|
let lns : String = "urn:local"

///|
fn local_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(lns, name)
}

///|
fn builtin_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new().build()
}

///|
/// Convert `text` as the type `name` converts it, without a context.
fn convert_text(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  text : String,
) -> @nodes.XamlValue raise {
  context.get_type(name).unwrap().convert_from(String(text))
}

///|
/// The conversion error of converting `text` as the type `name`, or `None` when it converts.
fn conversion_error(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  text : String,
) -> @schema.ConversionError? {
  try context.get_type(name).unwrap().convert_from(String(text)) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
}

///|
/// Assert that converting `text` as the type `name` fails with an error that names the type and
/// the text.
fn assert_fails(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  text : String,
) -> Unit raise {
  guard conversion_error(context, name, text)
    is Some(ConversionFailed(subject~, input~, ..) as error) else {
    fail("\"\{text}\" converts as \{name}")
  }
  assert_eq(subject, OfType(name))
  assert_eq(input, @debug.to_string(text))
  assert_true(error.message().contains(name.name))
  assert_true(error.message().contains(text))
}

///|
/// The text of `value` by the converter of the type `name`.
fn to_text(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  value : @nodes.XamlValue,
) -> String raise {
  let converter = context.get_type(name).unwrap().type_converter().unwrap()
  guard converter.convert_to(@schema.ServiceContext::new(context), value, Text)
    is String(text) else {
    fail("the converter did not give text")
  }
  text
}

///|
#derive(Eq)
priv struct Thickness {
  left : Double
  top : Double
  right : Double
  bottom : Double
}

///|
let thickness_key : @nodes.ObjectKey[Thickness] = @nodes.ObjectKey::new(equal=(
  a,
  b,
) => a == b)

///|
let thickness_converter : @schema.TypeConverter = @schema.TypeConverter::from_text(
  (_, text) => {
    let parts = []
    for part in text.split(",") {
      parts.push(@string.parse_double(part.to_owned()))
    }
    guard parts is [left, top, right, bottom] else {
      raise @schema.ValueError("not a thickness")
    }
    @nodes.XamlValue::Object(
      thickness_key.wrap(local_type("Thickness"), { left, top, right, bottom, }),
    )
  },
  format=(_, value) => {
    guard value is Object(handle) && thickness_key.unwrap(handle) is Some(t) else {
      raise @schema.ValueError("not a thickness")
    }
    "\{t.left},\{t.top},\{t.right},\{t.bottom}"
  },
)

///|
test "conversion without a context" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Prefixed",
        type_converter=@schema.TypeConverter::from_text((services, text) => {
          guard services.bind(s => s.resolve_prefix) is Some(resolve) else {
            raise @schema.ValueError("the converter needs resolve_prefix")
          }
          String(resolve(text).unwrap_or(""))
        }),
      ),
    )
    .build()
  let int32 = context.get_type(@schema.int32_type).unwrap()
  assert_eq(int32.type_converter().unwrap().convert_from(String("7")), Int(7))
  assert_true(
    int32.type_converter().unwrap().can_convert_from(@schema.string_type),
  )
  guard conversion_error(context, local_type("Prefixed"), "p")
    is Some(ConversionFailed(subject~, message~, ..)) else {
    fail("the converter converts without a context")
  }
  assert_eq(subject, OfType(local_type("Prefixed")))
  assert_eq(message, "the converter needs resolve_prefix")
}

///|
test "converter in both directions" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Thickness",
        type_converter=thickness_converter,
      ),
    )
    .build()
  let value = @nodes.XamlValue::Object(
    thickness_key.wrap(local_type("Thickness"), {
      left: 1.0,
      top: 2.0,
      right: 3.0,
      bottom: 4.0,
    }),
  )
  let text = to_text(context, local_type("Thickness"), value)
  assert_eq(text, "1,2,3,4")
  assert_eq(convert_text(context, local_type("Thickness"), text), value)
}

///|
test "converter that cannot convert to text" {
  let brush = @schema.TypeConverter::from_text((_, text) => String(text))
  assert_false(brush.can_convert_to(Text))
  assert_false(brush.can_convert_to(MarkupExtension))
  assert_true(brush.can_convert_from(@schema.string_type))
  assert_false(brush.can_convert_from(@schema.int32_type))
}

///|
test "invariant culture" {
  let context = builtin_context()
  assert_eq(convert_text(context, @schema.double_type, "12.5"), Double(12.5))
  assert_fails(context, @schema.double_type, "12,5")
  assert_fails(context, @schema.double_type, "1,000")
}

///|
/// `Panel` with the member `Margin`, `Grid` with the attached member `Span`, and `Brush` and its
/// derived `SolidBrush`.
fn lookup_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new()
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Panel").add_member(
      "Margin",
      value_type=@schema.double_type,
      type_converter=@schema.TypeConverter::from_text((_, text) => {
        if text == "wide" {
          Double(10.0)
        } else {
          raise @schema.ValueError("not a margin")
        }
      }),
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member(
      "Span",
      value_type=@schema.int32_type,
      type_converter=@schema.TypeConverter::from_text((_, text) => {
        if text == "all" {
          Int(-1)
        } else {
          raise @schema.ValueError("not a span")
        }
      }),
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(
      lns,
      "Brush",
      type_converter=thickness_converter,
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(
      lns,
      "SolidBrush",
      base_type=local_type("Brush"),
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Plain", base_type=@schema.object_type),
  )
  .build()
}

///|
test "member converter overrides the type converter" {
  let context = lookup_context()
  let margin = context
    .get_type(local_type("Panel"))
    .unwrap()
    .find_member("Margin")
    .unwrap()
  assert_eq(context.convert_member_value(margin, String("wide")), Double(10.0))
  assert_true(
    physical_equal(
      context.member_type_converter(margin).unwrap(),
      margin.type_converter().unwrap(),
    ),
  )
  // The value type's converter is not consulted.
  let error = try context.convert_member_value(margin, String("2.5")) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard error is Some(ConversionFailed(subject~, input~, message~)) else {
    fail("the member converter accepted 2.5")
  }
  assert_eq(subject, OfMember(margin.member_name()))
  assert_eq(input, "\"2.5\"")
  assert_eq(message, "not a margin")
}

///|
test "attached member converter" {
  let context = lookup_context()
  let span = context.attached_member(local_type("Grid"), "Span").unwrap()
  assert_eq(context.convert_member_value(span, String("all")), Int(-1))
}

///|
test "converter inherited from a base type, but not from x:Object" {
  let context = lookup_context()
  let brush = context.get_type(local_type("Brush")).unwrap()
  let solid = context.get_type(local_type("SolidBrush")).unwrap()
  assert_true(
    physical_equal(
      solid.type_converter().unwrap(),
      brush.type_converter().unwrap(),
    ),
  )
  assert_true(
    context.get_type(@schema.object_type).unwrap().type_converter() is Some(_),
  )
  assert_true(
    context.get_type(local_type("Plain")).unwrap().type_converter() is None,
  )
}

///|
test "a member of a value type converts with the value type's converter" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Probe").add_member(
        "Width",
        value_type=@schema.double_type,
      ),
    )
    .build()
  let width = context
    .get_type(local_type("Probe"))
    .unwrap()
    .find_member("Width")
    .unwrap()
  assert_eq(context.convert_member_value(width, String("2.5")), Double(2.5))
  guard (try context.convert_member_value(width, String("wide")) catch {
      e => Some(e)
    } noraise {
      _ => None
    })
    is Some(ConversionFailed(subject~, input~, ..) as error) else {
    fail("wide converted")
  }
  assert_eq(subject, OfMember(width.member_name()))
  assert_eq(input, "\"wide\"")
  assert_true(error.message().contains("Width"))
}

///|
let point_key : @nodes.ObjectKey[(Int32, Int32)] = @nodes.ObjectKey::new(equal=(
  a,
  b,
) => a == b)

///|
fn point(x : Int32, y : Int32) -> @nodes.XamlValue {
  Object(point_key.wrap(local_type("Point"), (x, y)))
}

///|
let point_serializer : @schema.ValueSerializer = @schema.ValueSerializer::new(convert_to_string=(
  _,
  value,
) => {
  guard value is Object(handle) && point_key.unwrap(handle) is Some((x, y)) else {
    raise @schema.ValueError("not a point")
  }
  "\{x} \{y}"
})

///|
let point_converter : @schema.TypeConverter = @schema.TypeConverter::from_text(
  (_, text) => {
    let parts = []
    for part in text.split(" ") {
      parts.push(@string.parse_int(part.to_owned()))
    }
    guard parts is [x, y] else { raise @schema.ValueError("not a point") }
    point(x, y)
  },
  format=(_, value) => {
    guard value is Object(handle) && point_key.unwrap(handle) is Some((x, y)) else {
      raise @schema.ValueError("not a point")
    }
    "\{x},\{y}"
  },
)

///|
test "member and nullable value serializers" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Point",
        type_converter=point_converter,
      ).value_serializer(point_serializer),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Probe")
      .add_member(
        "Tag",
        value_type=@schema.object_type,
        value_serializer=point_serializer,
        type_converter=point_converter,
      )
      .add_member("Spot", value_type=local_type("Point"), nullable=true)
      .add_member("Name", value_type=@schema.string_type),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Point3",
        base_type=local_type("Point"),
      ),
    )
    .build()
  let services = @schema.ServiceContext::new(context)
  let probe = context.get_type(local_type("Probe")).unwrap()
  let tag = probe.find_member("Tag").unwrap()
  let tag_serializer = context.member_value_serializer(tag).unwrap()
  assert_true(physical_equal(tag_serializer, tag.value_serializer().unwrap()))
  assert_eq(tag_serializer.convert_to_string(services, point(1, 2)), "1 2")
  assert_eq(context.convert_member_value(tag, String("1 2")), point(1, 2))
  assert_false(tag_serializer.can_convert_from_string(services, "1 2"))
  let spot = probe.find_member("Spot").unwrap()
  assert_true(spot.nullable)
  assert_false(tag.nullable)
  let spot_serializer = context.member_value_serializer(spot).unwrap()
  assert_eq(spot_serializer.convert_to_string(services, point(1, 2)), "1 2")
  // A derived type inherits the value serializer; the built-in one of x:String is its own.
  assert_true(
    context.get_type(local_type("Point3")).unwrap().value_serializer()
    is Some(_),
  )
  let name = probe.find_member("Name").unwrap()
  let string_serializer = context.member_value_serializer(name).unwrap()
  assert_eq(string_serializer.convert_to_string(services, String("a")), "a")
  assert_true(
    context.get_type(@schema.object_type).unwrap().value_serializer() is None,
  )
}

///|
test "valid primitives" {
  let context = builtin_context()
  assert_eq(convert_text(context, @schema.int16_type, " 42 "), Int16(42))
  assert_eq(convert_text(context, @schema.boolean_type, "true"), Bool(true))
  assert_eq(convert_text(context, @schema.boolean_type, " FALSE "), Bool(false))
  assert_eq(convert_text(context, @schema.int32_type, "-7"), Int(-7))
  assert_eq(convert_text(context, @schema.int32_type, "+7"), Int(7))
  assert_eq(convert_text(context, @schema.int32_type, "0x10"), Int(16))
  assert_eq(convert_text(context, @schema.int32_type, "#ff"), Int(255))
  assert_eq(convert_text(context, @schema.int32_type, "&HFFFFFFFF"), Int(-1))
  assert_eq(
    convert_text(context, @schema.int32_type, "-2147483648"),
    Int(-2147483648),
  )
  assert_eq(
    convert_text(context, @schema.int64_type, "9223372036854775807"),
    Int64(9223372036854775807L),
  )
  assert_eq(convert_text(context, @schema.byte_type, "255"), Byte(b'\xFF'))
  assert_eq(convert_text(context, @schema.byte_type, "-0"), Byte(b'\x00'))
  assert_eq(
    convert_text(context, @schema.double_type, " -1.5e3 "),
    Double(-1500.0),
  )
  assert_eq(convert_text(context, @schema.double_type, ".5"), Double(0.5))
  assert_eq(convert_text(context, @schema.double_type, "5."), Double(5.0))
  assert_eq(
    convert_text(context, @schema.double_type, "-infinity"),
    Double(@double.neg_infinity),
  )
  assert_eq(
    convert_text(context, @schema.double_type, "1e400"),
    Double(@double.infinity),
  )
  assert_eq(convert_text(context, @schema.single_type, "1.5"), Single(1.5))
  assert_eq(
    convert_text(context, @schema.decimal_type, "1.50"),
    @schema.decimal_value(@schema.XamlDecimal::new(150N, 2)),
  )
  assert_eq(
    @schema.as_decimal(convert_text(context, @schema.decimal_type, "1.5e2"))
    .unwrap()
    .scale(),
    0,
  )
  for
    text in [
      "", "1 2", "0x", "1e", "e5", "--1", "1.2.3", "Infinityx", "٣", "1_0",
    ] {
    assert_fails(context, @schema.double_type, text)
  }
  for text in ["2147483648", "-2147483649", "1.0", "0x1FFFFFFFF", "-0x1"] {
    assert_fails(context, @schema.int32_type, text)
  }
}

///|
test "primitives to text" {
  let context = builtin_context()
  assert_eq(to_text(context, @schema.double_type, Double(0.1)), "0.1")
  assert_eq(to_text(context, @schema.boolean_type, Bool(true)), "True")
  let doubles : Array[(Double, String)] = [
    (1.0e15, "1E+15"),
    (1.0e14, "100000000000000"),
    (0.0001, "0.0001"),
    (0.00001, "1E-05"),
    (123456789012345680000.0, "1.2345678901234568E+20"),
    (-0.0, "-0"),
    (0.0, "0"),
    (-2.5, "-2.5"),
    (5.0e-324, "5E-324"),
    (1.7976931348623157e308, "1.7976931348623157E+308"),
    (@double.infinity, "Infinity"),
    (@double.neg_infinity, "-Infinity"),
    (0.30000000000000004, "0.30000000000000004"),
  ]
  for entry in doubles {
    assert_eq(to_text(context, @schema.double_type, Double(entry.0)), entry.1)
  }
  let singles : Array[(Double, String)] = [
    (16777216.0, "16777216"),
    (1.0e7, "1E+07"),
    (0.1, "0.1"),
    (3.4028234663852886e38, "3.4028235E+38"),
  ]
  for entry in singles {
    assert_eq(
      to_text(context, @schema.single_type, Single(Float::from_double(entry.0))),
      entry.1,
    )
  }
  assert_eq(to_text(context, @schema.int16_type, Int16(-2)), "-2")
  assert_eq(to_text(context, @schema.byte_type, Byte(b'\xFF')), "255")
  assert_eq(
    to_text(
      context,
      @schema.decimal_type,
      @schema.decimal_value(@schema.XamlDecimal::new(-150N, 2)),
    ),
    "-1.50",
  )
  // A value of another type does not convert.
  let error = try to_text(context, @schema.int32_type, Double(1.0)) catch {
    _ => None
  } noraise {
    text => Some(text)
  }
  assert_eq(error, None)
}

///|
test "out of range" {
  let context = builtin_context()
  assert_fails(context, @schema.byte_type, "300")
  assert_fails(context, @schema.byte_type, "-1")
  assert_fails(context, @schema.int16_type, "32768")
  assert_fails(context, @schema.int64_type, "9223372036854775808")
}

///|
test "character conversion" {
  let context = builtin_context()
  assert_fails(context, @schema.char_type, "ab")
  assert_eq(convert_text(context, @schema.char_type, "é"), Char(0xE9))
  assert_fails(context, @schema.char_type, "😀")
  assert_eq(convert_text(context, @schema.char_type, " a "), Char('a'))
  assert_eq(convert_text(context, @schema.char_type, " "), Char(' '))
  assert_eq(convert_text(context, @schema.char_type, ""), Char(0))
  assert_eq(to_text(context, @schema.char_type, Char(0)), "")
  assert_eq(to_text(context, @schema.char_type, Char(0xE9)), "é")
}

///|
test "NaN round trip" {
  let context = builtin_context()
  let text = to_text(context, @schema.double_type, Double(@double.not_a_number))
  assert_eq(text, "NaN")
  assert_eq(
    convert_text(context, @schema.double_type, text),
    Double(@double.not_a_number),
  )
  let single_text = to_text(
    context,
    @schema.single_type,
    Single(Float::from_double(@double.not_a_number)),
  )
  assert_eq(single_text, "NaN")
  assert_eq(
    convert_text(context, @schema.single_type, single_text),
    Single(Float::from_double(@double.not_a_number)),
  )
}

///|
test "URI text" {
  let context = builtin_context()
  let value = convert_text(context, @schema.uri_type, "images/my photo.png")
  assert_eq(
    @schema.as_uri(value).map(u => u.text()),
    Some("images/my photo.png"),
  )
  assert_eq(to_text(context, @schema.uri_type, value), "images/my photo.png")
  assert_fails(context, @schema.uri_type, "http://[bad")
}

///|
fn span_of(
  days : Int64,
  hours : Int64,
  minutes : Int64,
  seconds : Int64,
) -> @nodes.XamlValue {
  @schema.time_span_value(
    @schema.XamlTimeSpan::new(
      (((days * 24L + hours) * 60L + minutes) * 60L + seconds) * 10_000_000L,
    ),
  )
}

///|
test "time span text" {
  let context = builtin_context()
  let t = @schema.time_span_type
  assert_eq(convert_text(context, t, "1.02:03:04"), span_of(1, 2, 3, 4))
  assert_eq(convert_text(context, t, "2"), span_of(2, 0, 0, 0))
  assert_eq(convert_text(context, t, " 1:02:03:04 "), span_of(1, 2, 3, 4))
  assert_eq(convert_text(context, t, "01:30"), span_of(0, 1, 30, 0))
  assert_eq(convert_text(context, t, "-1.02:03"), span_of(-1, -2, -3, 0))
  assert_eq(
    convert_text(context, t, "00:00:00.5"),
    @schema.time_span_value(@schema.XamlTimeSpan::new(5_000_000L)),
  )
  assert_eq(to_text(context, t, span_of(0, 1, 30, 0)), "01:30:00")
  assert_eq(to_text(context, t, span_of(-1, -2, -3, -4)), "-1.02:03:04")
  assert_eq(
    to_text(context, t, @schema.time_span_value(@schema.XamlTimeSpan::new(1L))),
    "00:00:00.0000001",
  )
  assert_eq(
    convert_text(context, t, "10675199.02:48:05.4775807"),
    @schema.time_span_value(@schema.XamlTimeSpan::new(9223372036854775807L)),
  )
  assert_eq(
    to_text(
      context,
      t,
      @schema.time_span_value(
        @schema.XamlTimeSpan::new(-9223372036854775807L - 1L),
      ),
    ),
    "-10675199.02:48:05.4775808",
  )
  assert_eq(
    convert_text(context, t, "-10675199.02:48:05.4775808"),
    @schema.time_span_value(
      @schema.XamlTimeSpan::new(-9223372036854775807L - 1L),
    ),
  )
  for
    text in [
      "10675200.00:00:00", "24:00", "1:60", "1:00:60", "00:00:00.12345678", "", "1.5",
      "a", "1:2:3:4:5", "10675199.02:48:05.4775808", "-10675199.02:48:05.4775809",
      "-10675199.23:59:59.9999999", "-10675200",
    ] {
    assert_fails(context, t, text)
  }
}

///|
test "decimal text is rounded once" {
  // Each result is that of `decimal.Parse` on .NET 10.
  let context = builtin_context()
  let many_digits = "1" + "0".repeat(100_000)
  for
    case in [
      ("00000000000000000000000000000000000000001e1", "10"),
      ("7922816251426433759354395033.346", "7922816251426433759354395033.3"),
      ("-7922816251426433759354395033.346", "-7922816251426433759354395033.3"),
      ("7922816251426433759354395033.55", "7922816251426433759354395034"),
      ("79228162514264337593543950334.5", "79228162514264337593543950334"),
      (
        "79228162514264337593543950334.50000000000000000000000000000000000001", "79228162514264337593543950335",
      ),
      (
        "79228162514264337593543950335.4999999999999999999999999999999", "79228162514264337593543950335",
      ),
      ("2345678901234567890.12345678945", "2345678901234567890.1234567894"),
      (
        "2345678901234567890.123456789450000000000001", "2345678901234567890.1234567895",
      ),
      ("1.5000000000000000000000000000000000", "1.5000000000000000000000000000"),
      ("5e-29", "0.0000000000000000000000000000"),
      (
        "5.0000000000000000000000000000000000000001e-29", "0.0000000000000000000000000001",
      ),
      ("99e-30", "0.0000000000000000000000000001"),
      ("6e-30", "0.0000000000000000000000000000"),
      ("-1e-29", "0.0000000000000000000000000000"),
      ("1e-999999", "0.0000000000000000000000000000"),
      ("0e-999999", "0.0000000000000000000000000000"),
      ("0e999999", "0"),
      ("1e28", "10000000000000000000000000000"),
      ("\{many_digits}e-100000", "1.0000000000000000000000000000"),
    ] {
    let (text, expected) = case
    let found = convert_text(context, @schema.decimal_type, text)
    assert_eq(@schema.as_decimal(found).map(d => d.to_string()), Some(expected))
  }
  for
    text in [
      "1e29", "79228162514264337593543950335.5", "7.9228162514264337593543950336e28",
      "1e999999",
    ] {
    assert_fails(context, @schema.decimal_type, text)
  }
}

///|
test "string and object pass through" {
  let context = builtin_context()
  let object = context
    .get_type(@schema.object_type)
    .unwrap()
    .type_converter()
    .unwrap()
  assert_true(object.can_convert_from(@schema.int32_type))
  assert_eq(object.convert_from(String("42")), String("42"))
  assert_eq(object.convert_from(Int(42)), Int(42))
  assert_eq(convert_text(context, @schema.string_type, " a "), String(" a "))
}

///|
/// `Edges`, a flags enumeration on `Byte`; `Anchor`, a non-flags one; `Wide` on `UInt64`; and
/// `Align`, non-flags with `Left` 0 and `Right` 1.
fn enum_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new()
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Edges").enumeration(
      Byte,
      [("Left", 1L), ("Top", 2L)],
      flags=true,
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Anchor").enumeration(Int32, [
      ("Left", 1L),
      ("Center", 2L),
    ]),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Wide").enumeration(UInt64, [
      ("Max", -1L),
    ]),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Align").enumeration(Int32, [
      ("Left", 0L),
      ("Right", 1L),
    ]),
  )
  .build()
}

///|
fn edges(bits : UInt64) -> @nodes.XamlValue {
  @schema.enum_value({ type_name: local_type("Edges"), bits, })
}

///|
test "enumeration converter" {
  let context = enum_context()
  let e = local_type("Edges")
  assert_eq(convert_text(context, e, "Left, Top"), edges(3))
  assert_eq(convert_text(context, e, " Top ,Left"), edges(3))
  assert_eq(to_text(context, e, edges(3)), "Left, Top")
  assert_eq(convert_text(context, e, "2"), edges(2))
  assert_eq(to_text(context, e, edges(2)), "Top")
  assert_fails(context, e, "Left, 2")
  assert_fails(context, e, "2, Left")
  assert_eq(
    convert_text(context, local_type("Anchor"), "Left, Center"),
    @schema.enum_value({ type_name: local_type("Anchor"), bits: 3, }),
  )
  assert_fails(context, e, "256")
  assert_fails(context, e, "-1")
  assert_fails(context, e, "Bottom")
  assert_fails(context, e, "left")
  assert_fails(context, e, "Left,")
  assert_fails(context, e, "")
  let wide = local_type("Wide")
  assert_eq(
    convert_text(context, wide, "18446744073709551615"),
    @schema.enum_value({ type_name: wide, bits: 0xFFFF_FFFF_FFFF_FFFFUL, }),
  )
  assert_eq(
    to_text(
      context,
      wide,
      @schema.enum_value({ type_name: wide, bits: 0xFFFF_FFFF_FFFF_FFFFUL, }),
    ),
    "Max",
  )
  assert_fails(context, wide, "18446744073709551616")
  let anchor = local_type("Anchor")
  assert_eq(
    convert_text(context, anchor, "-5"),
    @schema.enum_value({
      type_name: anchor,
      bits: (-5L).reinterpret_as_uint64(),
    }),
  )
}

///|
test "enumeration text on save" {
  let context = enum_context()
  let align = local_type("Align")
  let error = try
    to_text(context, align, @schema.enum_value({ type_name: align, bits: 7, }))
  catch {
    e => Some(@schema.error_message(e))
  } noraise {
    _ => None
  }
  guard error is Some(message) else { fail("7 was written") }
  assert_true(message.contains("Align"))
  assert_true(message.contains("7"))
  assert_eq(
    to_text(context, align, @schema.enum_value({ type_name: align, bits: 0, })),
    "Left",
  )
  // An unnamed flags value is its number; zero without a name is 0.
  assert_eq(to_text(context, local_type("Edges"), edges(4)), "4")
  assert_eq(to_text(context, local_type("Edges"), edges(5)), "5")
  assert_eq(to_text(context, local_type("Edges"), edges(0)), "0")
  let anchor = local_type("Anchor")
  assert_true(
    (try
      to_text(
        context,
        anchor,
        @schema.enum_value({ type_name: anchor, bits: 3, }),
      )
    catch {
      _ => None
    } noraise {
      text => Some(text)
    })
    is None,
  )
}

///|
test "an enumeration value outside its backing type" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Small").enumeration(Byte, [
      ("Big", 256L),
      ("Fine", 255L),
    ]),
  )
  assert_eq(conflicts(builder), [InvalidEnumValue(local_type("Small"), "Big")])
}

///|
test "nullable number" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Probe").add_member(
        "Limit",
        value_type=@schema.int32_type,
        nullable=true,
      ),
    )
    .build()
  let limit = context
    .get_type(local_type("Probe"))
    .unwrap()
    .find_member("Limit")
    .unwrap()
  assert_true(limit.nullable)
  assert_eq(context.convert_member_value(limit, String("5")), Int(5))
}

///|
test "type names as values" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Gauge"))
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "List", type_parameters=["T"]),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Probe").add_member(
        "Kind",
        value_type=@schema.type_value_type,
      ),
    )
    .build()
  let kind = context
    .get_type(ui_type("Probe"))
    .unwrap()
    .find_member("Kind")
    .unwrap()
  let services = @schema.ServiceContext::for_load(
    context,
    resolve_prefix=prefix => {
      match prefix {
        "local" => Some(ui)
        "l" => Some(lns)
        "x" => Some(@nodes.xaml_language_namespace)
        _ => None
      }
    },
    prefixes=() => [],
  )
  assert_eq(
    context.convert_member_value(kind, String("local:Gauge"), context=services),
    @schema.type_value(ui_type("Gauge")),
  )
  let list_of_string = @nodes.XamlTypeName::new(lns, "List", type_arguments=[
    @schema.string_type,
  ])
  assert_eq(
    context.convert_member_value(
      kind,
      String("l:List(x:String)"),
      context=services,
    ),
    @schema.type_value(list_of_string),
  )
  // Unknown names and conversion without a context fail, naming the member and the text.
  for case in [Some(services), None] {
    let error = try
      context.convert_member_value(kind, String("local:Missing"), context?=case)
    catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    guard error is Some(ConversionFailed(subject~, input~, ..)) else {
      fail("local:Missing converted")
    }
    assert_eq(subject, OfMember(kind.member_name()))
    assert_eq(input, "\"local:Missing\"")
  }
  // Saving writes the name with the document's prefixes.
  let save = @schema.ServiceContext::for_save(
    context,
    lookup_prefix=namespace_uri => {
      if namespace_uri == lns {
        "local"
      } else {
        "x"
      }
    },
    name_provider=_ => "",
  )
  let converter = context.member_type_converter(kind).unwrap()
  assert_true(converter.can_convert_to(Text))
  assert_eq(
    converter.convert_to(save, @schema.type_value(list_of_string), Text),
    String("local:List(x:String)"),
  )
}

///|
test "registered parse functions" {
  let color_key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new(equal=(a, b) => {
    a == b
  })
  let color = (name : String) => {
    @nodes.XamlValue::Object(color_key.wrap(local_type("Color"), name))
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Color",
        type_converter=@schema.TypeConverter::from_text(
          (_, _) => color("from the converter"),
          format=(_, value) => {
            guard value is Object(handle) &&
              color_key.unwrap(handle) is Some(name) else {
              raise @schema.ValueError("not a color")
            }
            if name == "red" {
              "#FF0000"
            } else {
              name
            }
          },
        ),
      ).parse_function(text => {
        if text == "#FF0000" {
          color("red")
        } else {
          raise @schema.ValueError("not a color")
        }
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Probe")
      .add_member("Fill", value_type=local_type("Color"))
      .add_member(
        "Stroke",
        value_type=local_type("Color"),
        type_converter=@schema.TypeConverter::from_text((_, _) => {
          color("from the member")
        }),
      ),
    )
    .build()
  let probe = context.get_type(local_type("Probe")).unwrap()
  let fill = probe.find_member("Fill").unwrap()
  assert_eq(context.convert_member_value(fill, String("#FF0000")), color("red"))
  // The type converter writes the text that the parse function reads.
  let converter = context.member_type_converter(fill).unwrap()
  let text = converter.convert_to(
    @schema.ServiceContext::new(context),
    color("red"),
    Text,
  )
  assert_eq(text, String("#FF0000"))
  assert_eq(context.convert_member_value(fill, text), color("red"))
  // A member converter comes before the parse function.
  let stroke = probe.find_member("Stroke").unwrap()
  assert_eq(
    context.convert_member_value(stroke, String("#FF0000")),
    color("from the member"),
  )
  // The parse function's error names the member.
  let error = try context.convert_member_value(fill, String("blue")) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(
    error,
    Some(
      ConversionFailed(
        subject=OfMember(fill.member_name()),
        input="\"blue\"",
        message="not a color",
      ),
    ),
  )
}

///|
test "asking whether a value converts" {
  let no_text = @schema.TypeConverter::new(convert_from=(_, value) => value, can_convert_from=(
    _,
    source,
  ) => source == @schema.int32_type)
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Probe")
      .add_member("Tag", value_type=@schema.object_type, type_converter=no_text)
      .add_member("Width", value_type=@schema.double_type)
      .add_member("Anything"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Parsed", type_converter=no_text).parse_function(text => {
          String(text)
        },
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "Plain"))
    .build()
  let probe = context.get_type(local_type("Probe")).unwrap()
  let converts = (name : String, value : @nodes.XamlValue) => {
    context.can_convert_member_value(probe.find_member(name).unwrap(), value)
  }
  assert_false(converts("Tag", String("one")))
  assert_true(converts("Tag", Int(1)))
  assert_false(converts("Tag", Null))
  assert_true(converts("Width", String("wide")))
  assert_false(converts("Width", Int(1)))
  assert_false(converts("Anything", String("one")))
  let parsed = context.get_type(local_type("Parsed")).unwrap()
  assert_true(parsed.can_convert_from(String("one")))
  assert_true(parsed.can_convert_from(Int(1)))
  assert_false(parsed.can_convert_from(Bool(true)))
  let plain = context.get_type(local_type("Plain")).unwrap()
  assert_false(plain.can_convert_from(String("one")))
}
