// The members of objects whose type derives from the one that declares them: their operations take the
// handles of the declaring type, which base views give (design D8).

///|
priv struct Control {
  trace : Array[String]
}

///|
priv struct PushButton {
  control : Control
}

///|
let control_key : @nodes.ObjectKey[Control] = @nodes.ObjectKey::new()

///|
let push_button_key : @nodes.ObjectKey[PushButton] = @nodes.ObjectKey::new()

///|
fn control_of(target : @nodes.XamlObject) -> Control raise {
  guard control_key.unwrap(target) is Some(control) else {
    raise @schema.ValueError("not a Control")
  }
  control
}

///|
/// `Control` with the read-only collection `Items`, and `Button`, which derives from it with a key of its own
/// and a base view.
fn derived_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let new_button = () => {
    @nodes.XamlValue::Object(
      push_button_key.wrap(ui("Button"), { control: { trace, }, }),
    )
  }
  context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Control")
    .object_key(control_key)
    .add_constructor([], (_, _) => {
      Object(control_key.wrap(ui("Control"), { trace, }))
    })
    .add_factory_method("Create", [], (_, _) => new_button())
    .add_member("Tag", value_type=@schema.object_type, setter=(target, value) => {
      control_of(target).trace.push("Control.Tag = \{shown(value)}")
    })
    .add_member("Name", value_type=@schema.object_type, setter=(target, value) => {
      control_of(target).trace.push("Control.Name = \{shown(value)}")
    })
    .add_member("Items", value_type=local_type("List"), getter=target => {
      let trace = control_of(target).trace
      trace.push("Control.Items")
      new_element(local_type("List"), trace)
    }),
    recorded_list(trace, local_type("List")),
    @schema.XamlTypeDefinition::new("urn:ui", "Button", base_type=ui("Control"))
    .object_key(push_button_key)
    .base_view(push_button_key, control_key, button => button.control)
    .add_constructor([], (_, _) => new_button())
    // Hides the `Name` of `Control`.
    .add_member("Name", value_type=@schema.object_type, setter=(target, value) => {
      guard push_button_key.unwrap(target) is Some(button) else {
        raise @schema.ValueError("not a Button")
      }
      button.control.trace.push("Button.Name = \{shown(value)}")
    }),
  ])
}

///|
test "inherited setter" {
  let trace = []
  let context = derived_context(trace)
  ignore(load(context, "<Button Tag=\"a\" Name=\"b\" Control.Name=\"c\"/>"))
  assert_eq(trace, [
    "Control.Tag = \"a\"", "Button.Name = \"b\"", "Control.Name = \"c\"",
  ])
}

///|
test "a member of another type" {
  expect_node_error(
    derived_context([]),
    object(ui("Control"), [prop(ui("Button"), "Name", [text("a")])]),
    1,
    ["Name", "{urn:ui}Button", "{urn:ui}Control"],
  )
}

///|
test "derived object from a factory method" {
  let trace = []
  ignore(
    load(
      derived_context(trace),
      "<Control x:FactoryMethod=\"Create\" Tag=\"a\" Name=\"b\"/>",
    ),
  )
  // `Name` is the member of `Control`, which the element names, not the one that hides it in `Button`.
  assert_eq(trace, ["Control.Tag = \"a\"", "Control.Name = \"b\""])
}
