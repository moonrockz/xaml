///|
/// What a `ContentControl` can have as its content.
#derive(Eq, Debug)
priv enum Content {
  Nothing
  Text(String)
  Element(@dependency.DependencyObject)
}

///|
let content_key : @dependency.ValueKey[Content] = @dependency.ValueKey::new(
  "Content",
)

///|
/// Register the type `ContentControl` and its property `Content`.
fn Toolkit::register_content(
  self : Toolkit,
  coerce? : (@dependency.DependencyObject, Content) -> Content raise,
) -> (@dependency.OwnerType, @dependency.DependencyProperty[Content]) raise {
  let control = self.register_type("ContentControl")
  let property = @dependency.register(
    "Content",
    control,
    content_key,
    default_value=Nothing,
    metadata=@dependency.PropertyMetadata::new(
      logical_content=content => {
        match content {
          Element(element) => Some(element)
          Nothing | Text(_) => None
        }
      },
      coerce?,
    ),
    registry=self.registry,
  )
  (control, property)
}

///|
test "the element in the content is the logical child" {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  let object = kit.new_object(control)
  guard! Array::makei(2, _ => kit.new_object(kit.button)) is [a, b]
  object.set_value(content, Element(a))
  assert_children(object, [a])
  object.set_value(content, Element(b))
  assert_children(object, [b])
  assert_eq(a.logical_parent(), None)
  object.set_value(content, Text("b"))
  assert_eq(object.logical_children(), [])
  assert_eq(b.logical_parent(), None)
  object.set_value(content, Element(a))
  object.clear_value(content)
  assert_eq(object.logical_children(), [])
  assert_eq(a.logical_parent(), None)
}

///|
test "content from a collection" {
  let { kit, panel2, items2, a, b, .. } = Panels::new()
  let (control, content) = kit.register_content()
  items2.add(a)
  items2.add(b)
  let object = kit.new_object(control)
  object.set_value(content, Element(b))
  assert_children(object, [b])
  assert_children(panel2, [a])
  assert_eq(items2.iter().to_array(), [a, b])
}

///|
test "content from another control" {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  guard! Array::makei(2, _ => kit.new_object(control)) is [c1, c2]
  guard! Array::makei(2, _ => kit.new_object(kit.button)) is [b, d]
  c1.set_value(content, Element(b))
  c2.set_value(content, Element(b))
  assert_children(c2, [b])
  assert_eq(c1.logical_children(), [])
  assert_eq(c1.get_value(content), Element(b))
  // The first control does not unlink what is not its child.
  c1.set_value(content, Element(d))
  assert_children(c1, [d])
  assert_children(c2, [b])
}

///|
test "the coerced value is the content" {
  let kit = Toolkit::new()
  let other : Ref[@dependency.DependencyObject?] = Ref(None)
  let (control, content) = kit.register_content(coerce=(_, value) => {
    match other.val {
      Some(element) => Element(element)
      None => value
    }
  })
  let panel = kit.new_object(kit.panel)
  guard! Array::makei(2, _ => kit.new_object(kit.button)) is [b, d]
  panel.add_logical_child(b)
  panel.add_logical_child(d)
  let object = kit.new_object(control)
  other.val = Some(d)
  object.set_value(content, Element(b))
  assert_eq(object.get_value(content), Element(d))
  assert_eq(object.read_local_value(content), Some(Element(b)))
  assert_children(object, [d])
  assert_children(panel, [b])
}

///|
test "a control as its own content" {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  let object = kit.new_object(control)
  assert_eq(
    failure(() => object.set_value(content, Element(object))),
    "Element cannot be its own parent.",
  )
  assert_eq(object.get_value(content), Element(object))
  assert_eq(object.logical_parent(), None)
}

///|
test "content that is not an element" {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  let brush_type = @dependency.register_owner_type(
    "Brush",
    registry=kit.registry,
  )
  let object = kit.new_object(control)
  let brush = kit.new_object(brush_type)
  object.set_value(content, Element(brush))
  assert_eq(object.get_value(content), Element(brush))
  assert_eq(object.logical_children(), [])
  object.clear_value(content)
}

///|
test "content of an object that is not an element" {
  let kit = Toolkit::new()
  let (_, content) = kit.register_content()
  let brush_type = @dependency.register_owner_type(
    "Brush",
    registry=kit.registry,
  )
  content.override_metadata(
    brush_type,
    @dependency.PropertyMetadata::new(logical_content=value => {
      match value {
        Element(element) => Some(element)
        _ => None
      }
    }),
  )
  let brush = kit.new_object(brush_type)
  let button = kit.new_object(kit.button)
  assert_eq(
    failure(() => brush.set_value(content, Element(button))),
    "a `Brush` object has no logical children, because `Brush` is not an element type",
  )
  assert_eq(button.logical_parent(), None)
  brush.clear_value(content)
}

///|
test "content of another registry" {
  let r1 = Toolkit::new()
  let r2 = Toolkit::new()
  let (control, content) = r1.register_content()
  let object = r1.new_object(control)
  let button = r2.new_object(r2.button)
  let message = "a `Button` object cannot be a logical child of a `ContentControl` object of another registry"
  assert_eq(failure(() => object.set_value(content, Element(button))), message)
  assert_eq(object.get_value(content), Element(button))
  assert_eq(button.logical_parent(), None)
  // The old content is unlinked before the check, and the new one stays with its parent.
  let panel = r2.new_object(r2.panel)
  panel.add_logical_child(button)
  let a = r1.new_object(r1.button)
  object.set_value(content, Element(a))
  assert_children(object, [a])
  assert_eq(failure(() => object.set_value(content, Element(button))), message)
  assert_eq(object.get_value(content), Element(button))
  assert_eq(a.logical_parent(), None)
  assert_eq(object.logical_children(), [])
  assert_children(panel, [button])
}

///|
test "the content is linked before callbacks and handlers run" {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  let special = @dependency.register_owner_type(
    "SpecialControl",
    base=control,
    registry=kit.registry,
  )
  let seen = []
  content.override_metadata(
    special,
    @dependency.PropertyMetadata::new(changed=(object, _, _, _) => {
      seen.push(("changed", object.logical_children()))
    }),
  )
  let object = kit.new_object(special)
  let button = kit.new_object(kit.button)
  ignore(
    object.add_change_handler((object, _, _, _) => {
      seen.push(("handler", object.logical_children()))
    }),
  )
  object.set_value(content, Element(button))
  assert_eq(seen, [("changed", [button]), ("handler", [button])])
}

///|
/// Content with something beside its element.
#derive(Eq)
priv struct Titled {
  title : String
  element : @dependency.DependencyObject
}

///|
test "another value with the same element" {
  let kit = Toolkit::new()
  let button = kit.new_object(kit.button)
  let content = @dependency.register(
    "Content",
    kit.panel,
    @dependency.ValueKey::new("Titled"),
    default_value=None,
    metadata=@dependency.PropertyMetadata::new(logical_content=(value : Titled?) => {
      value.map(value => value.element)
    }),
    registry=kit.registry,
  )
  guard! Array::makei(2, _ => kit.new_object(kit.panel)) is [panel, other]
  panel.set_value(content, Some({ title: "a", element: button, }))
  panel.remove_logical_child(button)
  other.add_logical_child(button)
  panel.set_value(content, Some({ title: "b", element: button, }))
  assert_children(other, [button])
}
