///|
fn generic(
  name : String,
  arguments : Array[@nodes.XamlTypeName],
) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, name, type_arguments=arguments)
}

///|
fn generic_context() -> @schema.SchemaContext raise {
  let t = @schema.type_parameter("T")
  @schema.SchemaContextBuilder::new()
  .add_type(@schema.XamlTypeDefinition::new(ui, "Tuple", type_parameters=["A"]))
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Tuple", type_parameters=["A", "B"]),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Pair", type_parameters=["K", "V"]),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"])
    .add_member("Value", value_type=t)
    .add_member("Items", value_type=generic("List", [t]))
    .add_attached_member("Tag", value_type=t),
  )
  .add_type(@schema.XamlTypeDefinition::new(ui, "List", type_parameters=["T"]))
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Base", type_parameters=["U"]).add_member(
      "Item",
      value_type=@schema.type_parameter("U"),
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(
      ui,
      "Derived",
      type_parameters=["T"],
      base_type=generic("Base", [generic("List", [t])]),
    ).add_member("Own", value_type=t),
  )
  .build()
}

///|
test "types are keyed by generic arity" {
  let context = generic_context()
  let one = context.resolve_type(generic("Tuple", [@schema.string_type]))
  let two = context.resolve_type(
    generic("Tuple", [@schema.string_type, @schema.int32_type]),
  )
  assert_eq(one.name, generic("Tuple", [@schema.string_type]))
  assert_eq(
    two.name,
    generic("Tuple", [@schema.string_type, @schema.int32_type]),
  )
  assert_eq(one.type_parameters.length(), 1)
  assert_eq(two.type_parameters.length(), 2)
  assert_true(context.lookup_type(ui, "Tuple") is None)
  assert_true(context.lookup_type(ui, "Tuple", arity=2) is Some(_))
  assert_true(context.lookup_type(ui, "Tuple", arity=3) is None)
}

///|
test "a wrong number of type arguments names the counts" {
  let context = generic_context()
  let pair = generic("Pair", [@schema.string_type])
  let result = Ok(context.resolve_type(pair)) catch { e => Err(e) }
  guard result is Err(ArityMismatch(name~, expected~, given~) as error) else {
    fail("expected an arity mismatch")
  }
  assert_eq(name, pair)
  assert_eq(expected, ReadOnlyArray::from_array([2]))
  assert_eq(given, 1)
  let message = error.message()
  assert_true(message.contains("Pair"))
  assert_true(message.contains("2"))
  assert_true(message.contains("1"))
  assert_true(context.get_type(pair) is None)
}

///|
test "type arguments are substituted into member and base types" {
  let context = generic_context()
  let closed = generic("Box", [@schema.int32_type])
  let box_type = context.resolve_type(closed)
  assert_eq(box_type.name, closed)
  guard box_type.find_member("Value") is Some(value) else {
    fail("Value is missing")
  }
  assert_eq(value.value_type, Some(@schema.int32_type))
  assert_eq(value.declaring_type, Some(closed))
  assert_eq(value.member_name(), Member(owner=closed, name="Value"))
  assert_eq(
    box_type.find_member("Items").unwrap().value_type,
    Some(generic("List", [@schema.int32_type])),
  )
  assert_eq(
    box_type.attached_member("Tag").unwrap().value_type,
    Some(@schema.int32_type),
  )
  assert_true(context.get_type(closed) is Some(_))
  // The open type keeps its type parameters.
  let open = context.lookup_type(ui, "Box", arity=1).unwrap()
  assert_eq(
    open.find_member("Value").unwrap().value_type,
    Some(@schema.type_parameter("T")),
  )
}

///|
test "a generic base type receives the derived type's arguments" {
  let context = generic_context()
  let derived = context.resolve_type(generic("Derived", [@schema.string_type]))
  let list_of_string = generic("List", [@schema.string_type])
  assert_eq(derived.base_type, Some(generic("Base", [list_of_string])))
  let item = derived.find_member("Item").unwrap()
  assert_eq(item.value_type, Some(list_of_string))
  assert_eq(item.declaring_type, Some(generic("Base", [list_of_string])))
  assert_eq(
    derived.find_member("Own").unwrap().value_type,
    Some(@schema.string_type),
  )
  assert_true(
    context.is_assignable(
      generic("Derived", [@schema.string_type]),
      generic("Base", [list_of_string]),
    ),
  )
  assert_false(
    context.is_assignable(
      generic("Derived", [@schema.string_type]),
      generic("Base", [@schema.string_type]),
    ),
  )
}

///|
test "an unresolved type argument names the argument" {
  let context = generic_context()
  let missing = @nodes.XamlTypeName::new("urn:local", "Missing")
  let result = Ok(context.resolve_type(generic("Box", [missing]))) catch {
    e => Err(e)
  }
  guard result is Err(UnknownType(name) as error) else {
    fail("expected an unknown type")
  }
  assert_eq(name, missing)
  assert_true(error.message().contains("Missing"))
}

///|
test "duplicate generic types conflict only with the same arity" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Tuple", type_parameters=["A"]),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Tuple", type_parameters=["B"]),
    )
  assert_eq(conflicts(builder), [
    DuplicateType(namespace_uri=ui, name="Tuple", arity=1),
  ])
}

///|
test "a type parameter that the type does not declare is a conflict" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"]).add_member(
      "Value",
      value_type=@schema.type_parameter("Q"),
    ),
  )
  assert_eq(conflicts(builder), [
    UnknownTypeParameter(generic("Box", [@schema.type_parameter("T")]), "Q"),
  ])
}

///|
test "a deeply nested closed type resolves" {
  let context = generic_context()
  let mut name = @schema.int32_type
  for _ in 0..<10000 {
    name = generic("Box", [name])
  }
  let box_type = context.resolve_type(name)
  assert_true(box_type.name == name)
  assert_true(
    box_type.find_member("Value").unwrap().value_type ==
    Some(name.type_arguments[0]),
  )
}
