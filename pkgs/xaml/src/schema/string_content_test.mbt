// Which content members take the text of an element (design D17, System.Xaml
// `XamlPullParser.CanAcceptString`).

///|
/// Whether the member `Content`, with `value_type` and `type_converter`, accepts text. `Labels` is a
/// collection of strings, `Anything` one of objects, `Numbers` one of integers, and `Table` a
/// dictionary of strings.
fn accepts_string(
  value_type? : @nodes.XamlTypeName,
  type_converter? : @schema.TypeConverter,
) -> Bool raise {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Labels").collection(
        (_, _) => (),
        item_type=@schema.string_type,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Anything").collection((_, _) => ()),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Numbers").collection(
        (_, _) => (),
        item_type=@schema.int32_type,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Table").dictionary(
        (_, _, _) => (),
        item_type=@schema.string_type,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Thickness",
        type_converter=thickness_converter,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Owner").add_member(
        "Content",
        value_type?,
        type_converter?,
      ),
    )
    .build()
  guard context.get_type(local_type("Owner")) is Some(owner) &&
    owner.find_member("Content") is Some(content) else {
    fail("Content is missing")
  }
  context.member_accepts_string(content)
}

///|
test "members of string and object types accept text" {
  assert_true(accepts_string(value_type=@schema.string_type))
  assert_true(accepts_string(value_type=@schema.object_type))
}

///|
test "members of other types do not accept text" {
  assert_false(accepts_string(value_type=local_type("Thickness")))
  assert_false(accepts_string(value_type=@schema.int32_type))
  // No value type means no type converter, so nothing says that text fits.
  assert_false(accepts_string())
}

///|
test "a member's own converter decides before its type" {
  assert_false(
    accepts_string(
      value_type=@schema.string_type,
      type_converter=thickness_converter,
    ),
  )
}

///|
test "collections of strings or objects accept text" {
  assert_true(accepts_string(value_type=local_type("Labels")))
  assert_true(accepts_string(value_type=local_type("Anything")))
  assert_false(accepts_string(value_type=local_type("Numbers")))
  assert_false(accepts_string(value_type=local_type("Table")))
}
