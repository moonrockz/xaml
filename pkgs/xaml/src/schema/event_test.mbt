// Event member kinds, event adders, paired event members and the member cardinality rule (task 2.15).

///|
/// An event adder that records the type, the value nodes and the start member span of each call
/// under `label`.
fn recording_adder(label : String, calls : Array[String]) -> @schema.EventAdder {
  (t, _, values, span, _) => {
    let nodes = values.iter().map(entry => entry.0.describe()).collect()
    let at = match span {
      Some(s) => s.start.line.to_string()
      None => "-"
    }
    calls.push("\{label} \{t.name.name} [\{nodes.join(", ")}] @\{at}")
  }
}

///|
/// Call the event adder of `m` on a new object of `t` with one value node.
fn call_adder(
  t : @schema.XamlType,
  m : @schema.XamlMember,
  value : String,
) -> Unit raise {
  let key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()
  guard m.event_adder() is Some(adder) else {
    fail("\{m.name} has no event adder")
  }
  adder(t, key.wrap(t.name, ()), [(Value(String(value)), None)], None, None)
}

///|
test "kind predicates and node names" {
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Button")
      .add_member("Content")
      .add_event_member("Click", adder=recording_adder("click", calls)),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Gestures")
      .add_attached_member("Hold", value_type=@schema.boolean_type)
      .add_event_member(
        "Tap",
        adder=recording_adder("tap", calls),
        attached=true,
      ),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  let click = button.find_member("Click").unwrap()
  let tap = context.attached_member(ui_type("Gestures"), "Tap").unwrap()
  assert_eq(click.kind, Event)
  assert_eq(tap.kind, AttachedEvent)
  assert_true(click.is_event())
  assert_true(tap.is_event())
  assert_false(click.is_attached())
  assert_true(tap.is_attached())
  assert_true(click.setter() is None)
  assert_true(tap.setter() is None)
  assert_eq(click.member_name(), Member(owner=ui_type("Button"), name="Click"))
  assert_eq(tap.member_name(), Attached(owner=ui_type("Gestures"), name="Tap"))
  // The other kinds.
  let content = button.find_member("Content").unwrap()
  assert_eq(content.kind, Property)
  assert_false(content.is_event())
  assert_false(content.is_attached())
  assert_eq(
    content.member_name(),
    Member(owner=ui_type("Button"), name="Content"),
  )
  let hold = context.attached_member(ui_type("Gestures"), "Hold").unwrap()
  assert_eq(hold.kind, Attached)
  assert_false(hold.is_event())
  assert_true(hold.is_attached())
  assert_eq(
    hold.member_name(),
    Attached(owner=ui_type("Gestures"), name="Hold"),
  )
  let key = context.directive(@nodes.xaml_language_namespace, "Key").unwrap()
  assert_false(key.is_event())
  assert_false(key.is_attached())
  assert_true(key.is_directive())
  assert_eq(
    key.member_name(),
    Directive(namespace_uri=@nodes.xaml_language_namespace, name="Key"),
  )
  assert_true(key.event_adder() is None)
  assert_true(content.event_adder() is None)
}

///|
test "event member with an adder" {
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Button").add_event_member(
        "Tapped",
        adder=recording_adder("a", calls),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "UIElement").add_event_member(
        "Hovered",
        adder=recording_adder("b", calls),
        attached=true,
      ),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  let tapped = button.find_member("Tapped").unwrap()
  let element = context.get_type(ui_type("UIElement")).unwrap()
  let hovered = element.attached_member("Hovered").unwrap()
  assert_eq(tapped.kind, Event)
  assert_eq(hovered.kind, AttachedEvent)
  assert_true(tapped.setter() is None && tapped.getter() is None)
  assert_true(hovered.setter() is None && hovered.getter() is None)
  call_adder(button, tapped, "OnTap")
  call_adder(button, hovered, "OnHover")
  // The adder takes the value nodes unchanged and the start member span.
  let key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()
  let span : @nodes.SourceSpan = {
    start: { line: 4, column: 1, offset: 30, },
    end: { line: 4, column: 9, offset: 38, },
  }
  tapped.event_adder().unwrap()(
    button,
    key.wrap(button.name, ()),
    [(Value(String("A")), None), (Value(String("B")), Some(span))],
    Some(span),
    None,
  )
  assert_eq(calls, [
    "a Button [value String(\"OnTap\")] @-", "b Button [value String(\"OnHover\")] @-",
    "a Button [value String(\"A\"), value String(\"B\")] @4",
  ])
  assert_true(tapped.paired_event() is None)
  assert_true(hovered.paired_event() is None)
}

///|
test "paired registration" {
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ButtonBase").add_paired_event_member(
        "Click",
        adder=recording_adder("a", calls),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("ButtonBase"),
      ),
    )
    .build()
  for name in ["ButtonBase", "Button"] {
    let t = context.get_type(ui_type(name)).unwrap()
    let instance = t.find_member("Click").unwrap()
    let attachable = t.attached_member("Click").unwrap()
    assert_eq(instance.kind, Event)
    assert_eq(attachable.kind, AttachedEvent)
    assert_eq(
      instance.paired_event().map(m => m.member_name()),
      Some(Attached(owner=ui_type("ButtonBase"), name="Click")),
    )
    assert_eq(
      attachable.paired_event().map(m => m.member_name()),
      Some(Member(owner=ui_type("ButtonBase"), name="Click")),
    )
    call_adder(t, instance, "OnInstance")
    call_adder(t, attachable, "OnAttached")
  }
  assert_eq(calls, [
    "a ButtonBase [value String(\"OnInstance\")] @-", "a ButtonBase [value String(\"OnAttached\")] @-",
    "a Button [value String(\"OnInstance\")] @-", "a Button [value String(\"OnAttached\")] @-",
  ])
}

///|
test "a pair of a generic type" {
  let box_of = argument => {
    @nodes.XamlTypeName::new(ui, "Box", type_arguments=[argument])
  }
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"]).add_paired_event_member(
        "Click",
        adder=recording_adder("a", calls),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Ints",
        base_type=box_of(@schema.int32_type),
      ),
    )
    .build()
  let closed = box_of(@schema.int32_type)
  for name in [closed, ui_type("Ints")] {
    let t = context.resolve_type(name)
    assert_eq(
      t
      .find_member("Click")
      .bind(m => m.paired_event())
      .map(m => m.member_name()),
      Some(Attached(owner=closed, name="Click")),
    )
    let event = t.attached_member("Click").bind(m => m.paired_event()).unwrap()
    assert_eq(event.member_name(), Member(owner=closed, name="Click"))
    assert_eq(event.kind, Event)
    call_adder(t, event, "One")
  }
  assert_eq(calls.length(), 2)
}

///|
test "a redeclared instance member leaves no pair" {
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ButtonBase").add_paired_event_member(
        "Click",
        adder=recording_adder("a", calls),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("ButtonBase"),
      ).add_member("Click"),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  assert_eq(button.find_member("Click").unwrap().kind, Property)
  assert_true(button.find_member("Click").unwrap().paired_event() is None)
  assert_true(button.attached_member("Click").unwrap().paired_event() is None)
}

///|
test "separate registrations are not paired" {
  let calls = []
  let adder = recording_adder("a", calls)
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ButtonBase")
      .add_event_member("Click", adder~)
      .add_event_member("Click", adder~, attached=true),
    )
    .build()
  let t = context.get_type(ui_type("ButtonBase")).unwrap()
  let instance = t.find_member("Click").unwrap()
  let attachable = t.attached_member("Click").unwrap()
  assert_eq(instance.kind, Event)
  assert_eq(attachable.kind, AttachedEvent)
  assert_true(instance.paired_event() is None)
  assert_true(attachable.paired_event() is None)
  call_adder(t, instance, "One")
  call_adder(t, attachable, "Two")
  assert_eq(calls, [
    "a ButtonBase [value String(\"One\")] @-", "a ButtonBase [value String(\"Two\")] @-",
  ])
}

///|
test "paired member beside an attached property" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new().add_type(
      @schema.XamlTypeDefinition::new(ui, "ButtonBase")
      .add_attached_member("Click")
      .add_paired_event_member("Click", adder=(_, _, _, _, _) => ()),
    ),
  )
  assert_eq(found, [DuplicateMember(ui_type("ButtonBase"), "Click")])
}

///|
test "duplicate attachable member with an event" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new().add_type(
      @schema.XamlTypeDefinition::new(ui, "Grid")
      .add_attached_member("Row", value_type=@schema.int32_type)
      .add_event_member("Row", adder=(_, _, _, _, _) => (), attached=true),
    ),
  )
  assert_eq(found, [DuplicateMember(ui_type("Grid"), "Row")])
  // An instance event shares the instance name space.
  let found = conflicts(
    @schema.SchemaContextBuilder::new().add_type(
      @schema.XamlTypeDefinition::new(ui, "Button")
      .add_member("Click")
      .add_event_member("Click", adder=(_, _, _, _, _) => ()),
    ),
  )
  assert_eq(found, [DuplicateMember(ui_type("Button"), "Click")])
}

///|
test "base attached property and derived event" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Grid").add_attached_member(
        "Changed",
        value_type=@schema.boolean_type,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "DerivedOwner",
        base_type=ui_type("Grid"),
      ).add_event_member("Changed", adder=(_, _, _, _, _) => (), attached=true),
    )
    .build()
  guard context.resolve_attached_member(ui, "DerivedOwner.Changed")
    is Some(found) else {
    fail("DerivedOwner.Changed does not resolve")
  }
  assert_eq(found.kind, Attached)
  assert_eq(found.declaring_type, Some(ui_type("Grid")))
  // Without an attached property of that name the attached event is found.
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Grid"))
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "DerivedOwner",
        base_type=ui_type("Grid"),
      ).add_event_member("Changed", adder=(_, _, _, _, _) => (), attached=true),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Leaf",
        base_type=ui_type("DerivedOwner"),
      ),
    )
    .build()
  assert_eq(
    context
    .resolve_attached_member(ui, "Leaf.Changed")
    .map(m => m.member_name()),
    Some(Attached(owner=ui_type("DerivedOwner"), name="Changed")),
  )
}

///|
test "instance event is not attachable" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Button").add_event_member("Click", adder=(
        _,
        _,
        _,
        _,
        _,
      ) => ()),
    )
    .build()
  assert_true(context.resolve_attached_member(ui, "Button.Click") is None)
  assert_true(context.attached_member(ui_type("Button"), "Click") is None)
}

///|
test "inherited event adder on a separately keyed type" {
  let element_key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()
  let derived_key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()
  let calls = []
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "UIElement")
      .object_key(element_key)
      .add_event_member("Tapped", adder=(t, target, _, _, _) => {
        let own = t.is_keyed_instance(target)
        calls.push("\{t.name.name} own key: \{own}")
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("UIElement"),
      )
      .object_key(derived_key)
      .add_constructor([], (_, _) => {
        Object(derived_key.wrap(ui_type("Button"), ()))
      }),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  let tapped = button.find_member("Tapped").unwrap()
  assert_eq(tapped.declaring_type, Some(ui_type("UIElement")))
  let handle = construct(button)
  tapped.event_adder().unwrap()(button, handle, [], None, None)
  assert_eq(calls, ["Button own key: true"])
}

///|
test "member cardinality rule" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ContentControl")
      .add_member("Content")
      .add_member("Width", value_type=@schema.double_type)
      .add_member("Children", value_type=@schema.object_list_type)
      .add_event_member("Tapped", adder=(_, _, _, _, _) => ())
      .add_event_member("Hovered", adder=(_, _, _, _, _) => (), attached=true),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("ContentControl"),
      ),
    )
    .build()
  let rule = (name : @nodes.XamlMemberName) => context.member_rule(name)
  let control = ui_type("ContentControl")
  let button = ui_type("Button")
  assert_eq(rule(Member(owner=button, name="Content")), {
    identity: Member(owner=control, name="Content"),
    values: AtMostOne,
  })
  assert_eq(rule(Member(owner=button, name="Children")).values, AtMostOne)
  assert_eq(rule(Member(owner=button, name="Tapped")).values, Several)
  assert_eq(rule(Attached(owner=button, name="Hovered")), {
    identity: Attached(owner=control, name="Hovered"),
    values: Several,
  })
  let x = @nodes.xaml_language_namespace
  for
    name in ["_Items", "_PositionalParameters", "_UnknownContent", "Arguments"] {
    assert_eq(rule(Directive(namespace_uri=x, name~)).values, Several)
  }
  assert_eq(rule(Directive(namespace_uri=x, name="Key")).values, AtMostOne)
  // A name that resolves to nothing is its own identity and holds what the document has there.
  let unknown : @nodes.XamlMemberName = Member(owner=button, name="Colour")
  assert_eq(rule(unknown), { identity: unknown, values: Several, })
  let unknown_directive : @nodes.XamlMemberName = UnknownDirective(
    namespace_uri=x,
    name="Members",
  )
  assert_eq(rule(unknown_directive), {
    identity: unknown_directive,
    values: Several,
  })
  // The validator with the rule accepts two values in an event member and rejects them in Width.
  let validate = (member_name : String) => {
    let validator = @nodes.NodeStreamValidator::new(member_rule=rule)
    let nodes : Array[@nodes.XamlNode] = [
      StartObject(button),
      StartMember(Member(owner=button, name=member_name)),
      Value(String("A")),
      Value(String("B")),
      EndMember,
      EndObject,
    ]
    try {
      for node in nodes {
        validator.check(node)
      }
      validator.finish()
      None
    } catch {
      UnbalancedStream(reason~, index~, ..) => Some((reason, index))
      _ => None
    }
  }
  assert_eq(validate("Tapped"), None)
  assert_eq(
    validate("Width"),
    Some((SecondValueInMember(Member(owner=button, name="Width")), 3)),
  )
}
