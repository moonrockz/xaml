// The default base type x:Object and the zero-parameter constructors of primitives (task 2.16).

///|
test "implicit base type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"]).add_member(
        "Value",
        value_type=@schema.type_parameter("T"),
      ),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  assert_eq(button.base_type, Some(@schema.object_type))
  assert_true(context.is_assignable(ui_type("Button"), @schema.object_type))
  let object = context.get_type(@schema.object_type).unwrap()
  assert_eq(object.base_type, None)
  let closed = context.resolve_type(
    @nodes.XamlTypeName::new(ui, "Box", type_arguments=[@schema.string_type]),
  )
  assert_eq(closed.base_type, Some(@schema.object_type))
}

///|
test "every type is assignable to x:Object" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Control").add_member(
        "Tag",
        value_type=@schema.object_type,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("Control"),
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new_clr("App", "App.Views", "Page"))
    .build()
  let names = [
    @schema.object_type,
    ui_type("Control"),
    ui_type("Button"),
    @nodes.XamlTypeName::new(
      @schema.clr_namespace_uri("App.Views", "App"),
      "Page",
    ),
  ]
  for
    namespace_uri in [
      @nodes.xaml_language_namespace, @schema.moonrockz_namespace,
    ] {
    for t in context.types_in(namespace_uri) {
      names.push(t.name)
    }
  }
  for name in names {
    assert_true(context.is_assignable(name, @schema.object_type))
    // Every type other than `x:Object` has a base type.
    let t = context.get_type(name).unwrap()
    assert_eq(t.base_type is None, name == @schema.object_type)
  }
  // An explicit base type is kept.
  assert_eq(
    context.get_type(ui_type("Button")).unwrap().base_type,
    Some(ui_type("Control")),
  )
  // Nothing of x:Object is inherited that a type does not register: its converter stays its own.
  assert_true(
    context.get_type(ui_type("Control")).unwrap().type_converter() is None,
  )
}

///|
test "primitive value types have zero-parameter constructors" {
  let context = @schema.SchemaContextBuilder::new().build()
  let zeros : Array[(@nodes.XamlTypeName, @nodes.XamlValue)] = [
    (@schema.boolean_type, Bool(false)),
    (@schema.byte_type, Byte(0)),
    (@schema.int16_type, Int16(0)),
    (@schema.int32_type, Int(0)),
    (@schema.int64_type, Int64(0)),
    (@schema.single_type, Single(0.0)),
    (@schema.double_type, Double(0.0)),
    (@schema.char_type, Char(0)),
    (
      @schema.decimal_type,
      @schema.decimal_value(@schema.XamlDecimal::new(0N, 0)),
    ),
    (
      @schema.time_span_type,
      @schema.time_span_value(@schema.XamlTimeSpan::new(0)),
    ),
  ]
  for entry in zeros {
    let (name, zero) = entry
    let t = context.get_type(name).unwrap()
    guard t.default_constructor() is Some(c) else {
      fail("\{name} has no zero-parameter constructor")
    }
    assert_eq(c.invoke([], []), zero)
  }
  // Reference types without a zero-parameter constructor in .NET have none here.
  for name in [@schema.string_type, @schema.uri_type] {
    assert_true(context.get_type(name).unwrap().default_constructor() is None)
  }
}
