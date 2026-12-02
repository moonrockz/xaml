///|
/// The state of a `Control`.
priv struct ControlState {
  mut tag : @nodes.XamlValue
  trace : Array[String]
}

///|
/// A `ButtonBase`, whose `Control` part is shared, not copied.
priv struct ButtonBaseState {
  control : ControlState
  mut pressed : Bool
}

///|
/// A `Button`, whose `ButtonBase` part is shared.
priv struct ButtonState {
  base : ButtonBaseState
}

///|
let control_key : @nodes.ObjectKey[ControlState] = @nodes.ObjectKey::new()

///|
let button_base_key : @nodes.ObjectKey[ButtonBaseState] = @nodes.ObjectKey::new()

///|
let button_key : @nodes.ObjectKey[ButtonState] = @nodes.ObjectKey::new()

///|
fn control_of(target : @nodes.XamlObject) -> ControlState raise {
  guard control_key.unwrap(target) is Some(state) else {
    raise @schema.ValueError("not a Control")
  }
  state
}

///|
/// `Control` with the member `Tag`, initialization callbacks, a collection add operation and
/// enumerator, an instance descriptor, an attached member store and markup extension behavior, all
/// registered with the key of `Control`.
fn control_definition() -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(lns, "Control")
  .object_key(control_key)
  .add_member(
    "Tag",
    value_type=@schema.object_type,
    setter=(target, value) => control_of(target).tag = value,
    getter=target => control_of(target).tag,
  )
  .add_member("Label", value_type=@schema.string_type)
  .initialization(begin=target => control_of(target).trace.push("begin"), end=target => {
    control_of(target).trace.push("end")
  })
  .collection((target, item) => {
    control_of(target).trace.push("add")
    control_of(target).tag = item
  })
  .item_enumerator(target => [control_of(target).tag])
  .instance_descriptor(target => {
    factory_method: None,
    arguments: [control_of(target).tag],
    complete: true,
  })
  .attached_member_store(target => {
    [(Attached(owner=local_type("Grid"), name="Row"), control_of(target).tag)]
  })
  .markup_extension((target, _) => control_of(target).tag)
}

///|
fn new_button() -> (@nodes.XamlObject, ControlState) {
  let control = { tag: Null, trace: [], }
  let button = { base: { control, pressed: false, }, }
  (button_key.wrap(local_type("Button"), button), control)
}

///|
test "key recorded on the type" {
  let label_key : @nodes.ObjectKey[ControlState] = @nodes.ObjectKey::new()
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Label")
      .object_key(label_key)
      .add_constructor([], (_, _) => {
        Object(label_key.wrap(local_type("Label"), { tag: Null, trace: [], }))
      })
      .add_member("Text", setter=(target, value) => {
        guard label_key.unwrap(target) is Some(state) else {
          raise @schema.ValueError("not a Label")
        }
        state.tag = value
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "FancyLabel",
        base_type=local_type("Label"),
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "Plain"))
    .build()
  let label = context.get_type(local_type("Label")).unwrap()
  assert_true(label.has_object_key(label_key))
  assert_false(label.has_object_key(control_key))
  assert_eq(label.object_key_id(), Some(label_key.id()))
  let handle = construct(label)
  assert_true(label.is_keyed_instance(handle))
  assert_false(
    label.is_keyed_instance(
      control_key.wrap(local_type("Label"), { tag: Null, trace: [], }),
    ),
  )
  // A derived type without a key of its own shares its base type's key.
  assert_true(
    context
    .get_type(local_type("FancyLabel"))
    .unwrap()
    .has_object_key(label_key),
  )
  assert_eq(
    context.get_type(local_type("Plain")).unwrap().object_key_id(),
    None,
  )
}

///|
test "inherited setter on a separately keyed type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      )
      .object_key(button_key)
      .base_view(button_key, control_key, b => b.base.control),
    )
    .build()
  let button_type = context.get_type(local_type("Button")).unwrap()
  let (button, control) = new_button()
  let tag = button_type.find_member("Tag").unwrap()
  tag.setter().unwrap()(button, String("set"))
  assert_eq(control.tag, String("set"))
  assert_eq(tag.getter().unwrap()(button), String("set"))
  // The member keeps its declaring type, and the base type's own member is unchanged.
  assert_eq(tag.declaring_type, Some(local_type("Control")))
  let control_type = context.get_type(local_type("Control")).unwrap()
  let plain = { tag: Null, trace: [], }
  control_type.find_member("Tag").unwrap().setter().unwrap()(
    control_key.wrap(local_type("Control"), plain),
    Int(1),
  )
  assert_eq(plain.tag, Int(1))
}

///|
test "inherited callbacks and type operations run through base views" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      )
      .object_key(button_key)
      .base_view(button_key, control_key, b => b.base.control),
    )
    .build()
  let button_type = context.get_type(local_type("Button")).unwrap()
  let (button, control) = new_button()
  button_type.begin_init().unwrap()(button)
  button_type.item_adder().unwrap()(button, String("item"))
  button_type.end_init().unwrap()(button)
  assert_eq(control.trace, ["begin", "add", "end"])
  assert_eq(button_type.item_enumerator().unwrap()(button).iter().collect(), [
    String("item"),
  ])
  assert_eq(
    button_type.instance_descriptor().unwrap()(button).arguments
    .iter()
    .collect(),
    [String("item")],
  )
  assert_eq(button_type.attached_member_store().unwrap()(button).length(), 1)
  assert_eq(
    button_type.value_provider().unwrap()(
      button,
      @schema.ServiceContext::new(context),
    ),
    String("item"),
  )
}

///|
test "composed base views" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "ButtonBase",
        base_type=local_type("Control"),
      )
      .object_key(button_base_key)
      .base_view(button_base_key, control_key, b => b.control)
      .add_member("IsPressed", setter=(target, value) => {
        guard button_base_key.unwrap(target) is Some(state) else {
          raise @schema.ValueError("not a ButtonBase")
        }
        state.pressed = value is Bool(true)
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("ButtonBase"),
      )
      .object_key(button_key)
      .base_view(button_key, button_base_key, b => b.base),
    )
    .build()
  let button_type = context.get_type(local_type("Button")).unwrap()
  let (button, control) = new_button()
  button_type.find_member("Tag").unwrap().setter().unwrap()(button, Int(7))
  assert_eq(control.tag, Int(7))
  button_type.begin_init().unwrap()(button)
  assert_eq(control.trace, ["begin"])
  button_type.find_member("IsPressed").unwrap().setter().unwrap()(
    button,
    Bool(true),
  )
  guard button_key.unwrap(button) is Some(state) else { fail("not a Button") }
  assert_true(state.base.pressed)
}

///|
test "missing base view" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Control")
      .object_key(control_key)
      .add_member("Tag", setter=(target, value) => {
        control_of(target).tag = value
      })
      .add_member("Label"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      ).object_key(button_key),
    )
  let found = conflicts(builder)
  assert_eq(found, [
    MissingBaseView(
      local_type("Button"),
      base=local_type("Control"),
      operation="Tag",
    ),
  ])
  let message = found[0].message()
  assert_true(message.contains("Button"))
  assert_true(message.contains("Control"))
  assert_true(message.contains("Tag"))
}

///|
test "a missing base view for every inherited operation" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      ).object_key(button_key),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "SharedButton",
        base_type=local_type("Button"),
      ),
    )
  let operations = conflicts(builder).map(c => {
    guard c is MissingBaseView(t, base~, operation~) else { return "" }
    assert_eq(t, local_type("Button"))
    assert_eq(base, local_type("Control"))
    operation
  })
  // Reported once, on the type that registers the key; `Label` has no operations.
  assert_eq(operations, [
    "Tag", "add", "items", "instance descriptor", "attached member store", "provide value",
    "begin init", "end init",
  ])
}

///|
test "a view to an unrelated key does not reach the base key" {
  let other_key : @nodes.ObjectKey[ControlState] = @nodes.ObjectKey::new()
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Control")
      .object_key(control_key)
      .add_member("Tag", setter=(target, value) => {
        control_of(target).tag = value
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      )
      .object_key(button_key)
      .base_view(button_key, other_key, b => b.base.control),
    )
  assert_eq(conflicts(builder).length(), 1)
}

///|
test "a derived type that shares its base key needs no view" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Panel",
        base_type=local_type("Control"),
      ),
    )
    .build()
  let panel_type = context.get_type(local_type("Panel")).unwrap()
  assert_true(panel_type.has_object_key(control_key))
  let state = { tag: Null, trace: [], }
  let panel = control_key.wrap(local_type("Panel"), state)
  panel_type.find_member("Tag").unwrap().setter().unwrap()(panel, Int(3))
  panel_type.end_init().unwrap()(panel)
  assert_eq(state.tag, Int(3))
  assert_eq(state.trace, ["end"])
}

///|
test "operations registered without a key need no view" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Control").add_member("Tag", setter=(
        _,
        _,
      ) => ()),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      ).object_key(button_key),
    )
    .build()
  assert_true(
    context.get_type(local_type("Button")).unwrap().find_member("Tag")
    is Some(_),
  )
}

///|
test "assignability follows the base chain" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      )
      .object_key(button_key)
      .base_view(button_key, control_key, b => b.base.control),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "Label"))
    .build()
  let (button, _) = new_button()
  assert_true(context.is_instance_of(Object(button), local_type("Button")))
  assert_true(context.is_instance_of(Object(button), local_type("Control")))
  assert_true(context.is_instance_of(Object(button), @schema.object_type))
  assert_false(context.is_instance_of(Object(button), local_type("Label")))
  assert_true(context.is_instance_of(Int(1), @schema.int32_type))
  assert_false(context.is_instance_of(Int(1), @schema.double_type))
  assert_false(context.is_instance_of(Null, local_type("Control")))
}

///|
test "a member on an object of a derived type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(control_definition())
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      )
      .object_key(button_key)
      .base_view(button_key, control_key, b => b.base.control)
      // Hides the `Tag` of `Control`.
      .add_member("Tag", value_type=@schema.string_type, setter=(_, _) => {
        raise @schema.ValueError("the Tag of Button")
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member("Row"),
    )
    .build()
  let control_type = context.get_type(local_type("Control")).unwrap()
  let button_type = context.get_type(local_type("Button")).unwrap()
  let (button, control) = new_button()
  let inherited = control_type.find_member("Tag").unwrap()
  let hidden = button_type.own_member(inherited).unwrap()
  assert_eq(hidden.declaring_type, Some(local_type("Control")))
  hidden.setter().unwrap()(button, String("set"))
  assert_eq(control.tag, String("set"))
  let own = button_type.find_member("Tag").unwrap()
  assert_eq(
    button_type.own_member(own).unwrap().declaring_type,
    Some(local_type("Button")),
  )
  assert_true(control_type.own_member(own) is None)
  // An attached member is the same one on every object.
  let row = context.attached_member(local_type("Grid"), "Row").unwrap()
  assert_eq(
    button_type.own_member(row).unwrap().declaring_type,
    Some(local_type("Grid")),
  )
}

///|
test "a hidden member of a generic base type" {
  let parameter = @schema.type_parameter("T")
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Box", type_parameters=["T"]).add_member(
        "Value",
        value_type=parameter,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "NamedBox",
        type_parameters=["T"],
        base_type=@nodes.XamlTypeName::new(lns, "Box", type_arguments=[
          parameter,
        ]),
      ).add_member("Value", value_type=@schema.string_type),
    )
    .build()
  let closed = (name : String) => {
    context
    .get_type(
      @nodes.XamlTypeName::new(lns, name, type_arguments=[@schema.int32_type]),
    )
    .unwrap()
  }
  let value = closed("Box").find_member("Value").unwrap()
  assert_eq(
    closed("NamedBox").own_member(value).unwrap().value_type,
    Some(@schema.int32_type),
  )
}
