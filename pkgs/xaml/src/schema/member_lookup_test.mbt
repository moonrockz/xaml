///|
test "instance and attached member of one name" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "TextElement")
      .add_member("FontSize", value_type=@schema.double_type)
      .add_attached_member("FontSize", value_type=@schema.double_type),
    )
    .build()
  let text_element = context.get_type(local_type("TextElement")).unwrap()
  assert_eq(
    text_element.find_member("FontSize").map(m => m.kind),
    Some(Property),
  )
  assert_eq(
    text_element.attached_member("FontSize").map(m => m.kind),
    Some(Attached),
  )
  guard context.resolve_attached_member(lns, "TextElement.FontSize")
    is Some(attachable) else {
    fail("TextElement.FontSize is not attachable")
  }
  assert_eq(attachable.kind, Attached)
  assert_eq(
    attachable.member_name(),
    Attached(owner=local_type("TextElement"), name="FontSize"),
  )
}

///|
test "duplicate attachable member" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Grid")
    .add_attached_member("Row")
    .add_attached_member("Row"),
  )
  let found = conflicts(builder)
  assert_eq(found, [DuplicateMember(local_type("Grid"), "Row")])
  assert_true(found[0].message().contains("Grid"))
  assert_true(found[0].message().contains("Row"))
}

///|
test "static member lookup" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Colors").add_static_member(
        "Red",
        value_type=@schema.string_type,
        value=String("#FF0000"),
      ),
    )
    .build()
  let colors = context.get_type(local_type("Colors")).unwrap()
  guard colors.static_member("Red") is Some(red) else { fail("Red is missing") }
  assert_eq(red.value(), String("#FF0000"))
  assert_eq(red.kind, Property)
  assert_eq(red.declaring_type, local_type("Colors"))
  assert_eq(red.value_type, Some(@schema.string_type))
  assert_true(colors.static_member("Blue") is None)
  // A static member is not an instance member.
  assert_true(colors.find_member("Red") is None)
}

///|
test "a static member with a getter" {
  let count = Ref(0)
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Clock").add_static_member(
        "Ticks",
        kind=Field,
        getter=() => {
          count.val += 1
          Int(count.val)
        },
      ),
    )
    .build()
  let ticks = context
    .get_type(local_type("Clock"))
    .unwrap()
    .static_member("Ticks")
    .unwrap()
  assert_eq(ticks.value(), Int(1))
  assert_eq(ticks.value(), Int(2))
  assert_eq(ticks.kind, Field)
}

///|
test "a static member needs exactly one of a value and a getter" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Colors")
    .add_static_member("None")
    .add_static_member("Both", value=Int(1), getter=() => Int(2)),
  )
  assert_eq(conflicts(builder), [
    InvalidStaticMember(local_type("Colors"), "None"),
    InvalidStaticMember(local_type("Colors"), "Both"),
  ])
}

///|
test "static and instance members share a name space" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Colors")
    .add_member("Red")
    .add_static_member("Red", value=Int(1))
    .add_attached_member("Blue")
    .add_static_member("Blue", value=Int(2)),
  )
  assert_eq(conflicts(builder), [DuplicateMember(local_type("Colors"), "Red")])
}

///|
/// `BaseOwner` and `DerivedOwner`, which derives from it.
fn owners(
  base : @schema.XamlTypeDefinition,
  derived : @schema.XamlTypeDefinition,
) -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new().add_type(base).add_type(derived).build()
}

///|
test "inherited static member" {
  let context = owners(
    @schema.XamlTypeDefinition::new(lns, "BaseOwner").add_static_member(
      "Value",
      value=String("base"),
    ),
    @schema.XamlTypeDefinition::new(
      lns,
      "DerivedOwner",
      base_type=local_type("BaseOwner"),
    ),
  )
  guard context
    .get_type(local_type("DerivedOwner"))
    .unwrap()
    .static_member("Value")
    is Some(value) else {
    fail("Value is not inherited")
  }
  assert_eq(value.declaring_type, local_type("BaseOwner"))
  assert_eq(value.value(), String("base"))
}

///|
test "base field before derived property" {
  let context = owners(
    @schema.XamlTypeDefinition::new(lns, "BaseOwner").add_static_member(
      "Value",
      kind=Field,
      value=String("field"),
    ),
    @schema.XamlTypeDefinition::new(
      lns,
      "DerivedOwner",
      base_type=local_type("BaseOwner"),
    ).add_static_member("Value", value=String("property")),
  )
  let derived = context.get_type(local_type("DerivedOwner")).unwrap()
  let value = derived.static_member("Value").unwrap()
  assert_eq(value.value(), String("field"))
  assert_eq(value.declaring_type, local_type("BaseOwner"))
  // A derived field hides a base field.
  let hidden = owners(
    @schema.XamlTypeDefinition::new(lns, "BaseOwner").add_static_member(
      "Value",
      kind=Field,
      value=String("base"),
    ),
    @schema.XamlTypeDefinition::new(
      lns,
      "DerivedOwner",
      base_type=local_type("BaseOwner"),
    ).add_static_member("Value", kind=Field, value=String("derived")),
  )
  assert_eq(
    hidden
    .get_type(local_type("DerivedOwner"))
    .unwrap()
    .static_member("Value")
    .unwrap()
    .value(),
    String("derived"),
  )
}

///|
test "enumeration values are static fields" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Edges").enumeration(Int32, [
        ("Left", 1L),
        ("Top", 2L),
      ]),
    )
    .build()
  guard context.get_type(local_type("Edges")).unwrap().static_member("Left")
    is Some(left) else {
    fail("Left is missing")
  }
  assert_eq(left.kind, Field)
  assert_eq(
    left.value(),
    @schema.enum_value({ type_name: local_type("Edges"), bits: 1, }),
  )
}

///|
test "attached member lookup through the base chain" {
  let context = owners(
    @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member(
      "Row",
      value_type=@schema.int32_type,
    ),
    @schema.XamlTypeDefinition::new(
      lns,
      "DerivedOwner",
      base_type=local_type("Grid"),
    ).add_attached_member("Column"),
  )
  guard context.resolve_attached_member(lns, "Grid.Row") is Some(row) else {
    fail("Grid.Row is missing")
  }
  assert_eq(row.declaring_type, Some(local_type("Grid")))
  guard context.resolve_attached_member(lns, "DerivedOwner.Row")
    is Some(inherited) else {
    fail("DerivedOwner.Row is not inherited")
  }
  assert_eq(inherited.declaring_type, Some(local_type("Grid")))
  assert_eq(
    inherited.member_name(),
    Attached(owner=local_type("Grid"), name="Row"),
  )
  assert_true(context.resolve_attached_member(lns, "Grid.Column") is None)
  assert_true(
    context.attached_member(local_type("DerivedOwner"), "Column") is Some(_),
  )
}

///|
test "a derived attached member replaces the base one" {
  let context = owners(
    @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member("Row"),
    @schema.XamlTypeDefinition::new(
      lns,
      "DerivedOwner",
      base_type=local_type("Grid"),
    ).add_attached_member("Row"),
  )
  assert_eq(
    context
    .resolve_attached_member(lns, "DerivedOwner.Row")
    .bind(m => m.declaring_type),
    Some(local_type("DerivedOwner")),
  )
}

///|
test "the attachable lookup returns no instance member" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Button").add_member("Click"),
    )
    .build()
  assert_true(context.resolve_attached_member(lns, "Button.Click") is None)
}

///|
test "more than one dot" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member("Row"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Row").add_attached_member("Extra"),
    )
    .build()
  assert_true(context.resolve_attached_member(lns, "Grid.Row.Extra") is None)
  assert_true(context.resolve_attached_member(lns, "Grid.Row") is Some(_))
  assert_true(context.resolve_attached_member(lns, "Row.Extra") is Some(_))
  assert_true(context.resolve_attached_member(lns, ".Row") is None)
  assert_true(context.resolve_attached_member(lns, "Grid.") is None)
}

///|
test "static members of a generic type are closed" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Box", type_parameters=["T"]).add_static_member(
        "Empty",
        value_type=@schema.type_parameter("T"),
        value=Null,
      ),
    )
    .build()
  let closed = context.resolve_type(
    @nodes.XamlTypeName::new(lns, "Box", type_arguments=[@schema.int32_type]),
  )
  let empty = closed.static_member("Empty").unwrap()
  assert_eq(empty.value_type, Some(@schema.int32_type))
  assert_eq(empty.declaring_type, closed.name)
}

///|
/// The member `Changed` of `Leaf`, whose base is `Derived`, whose base is `Base`.
fn changed_of_leaf(
  base : (@schema.XamlTypeDefinition) -> @schema.XamlTypeDefinition,
  derived : (@schema.XamlTypeDefinition) -> @schema.XamlTypeDefinition,
) -> @schema.XamlMember raise {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(base(@schema.XamlTypeDefinition::new(lns, "Base")))
    .add_type(
      derived(
        @schema.XamlTypeDefinition::new(
          lns,
          "Derived",
          base_type=local_type("Base"),
        ),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Leaf",
        base_type=local_type("Derived"),
      ),
    )
    .build()
  let leaf = context.get_type(local_type("Leaf")).unwrap()
  // The member appears once among the type's members as well.
  let listed = leaf.members().filter(m => m.name == "Changed").to_array()
  assert_eq(listed.length(), 1)
  let found = leaf.find_member("Changed").unwrap()
  assert_eq(listed[0].member_name(), found.member_name())
  assert_eq(listed[0].kind, found.kind)
  found
}

///|
test "a derived event does not hide a base property" {
  let found = changed_of_leaf(
    t => t.add_member("Changed", value_type=@schema.string_type),
    t => t.add_event_member("Changed", adder=(_, _, _, _, _) => ()),
  )
  assert_eq(found.kind, Property)
  assert_eq(found.declaring_type, Some(local_type("Base")))
}

///|
test "a derived paired event leaves only its attached event beside a base property" {
  let found = changed_of_leaf(
    t => t.add_member("Changed", value_type=@schema.string_type),
    t => t.add_paired_event_member("Changed", adder=(_, _, _, _, _) => ()),
  )
  assert_eq(found.kind, Property)
  assert_true(found.paired_event() is None)
}

///|
test "a derived property hides a base event" {
  let found = changed_of_leaf(
    t => t.add_event_member("Changed", adder=(_, _, _, _, _) => ()),
    t => t.add_member("Changed", value_type=@schema.string_type),
  )
  assert_eq(found.kind, Property)
  assert_eq(found.declaring_type, Some(local_type("Derived")))
}
