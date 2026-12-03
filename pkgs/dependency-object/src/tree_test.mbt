///|
/// A registry with a type `FrameworkElement`, from which the element types of a test derive.
priv struct Toolkit {
  registry : @dependency.PropertyRegistry
  element : @dependency.OwnerType
  panel : @dependency.OwnerType
  button : @dependency.OwnerType
}

///|
fn Toolkit::new() -> Toolkit raise {
  let registry = @dependency.PropertyRegistry::new()
  let element = @dependency.register_owner_type(
    "FrameworkElement",
    element=true,
    registry~,
  )
  let panel = @dependency.register_owner_type("Panel", base=element, registry~)
  let button = @dependency.register_owner_type(
    "Button",
    base=element,
    registry~,
  )
  { registry, element, panel, button, }
}

///|
/// A type that derives from `FrameworkElement`.
fn Toolkit::register_type(
  self : Toolkit,
  name : String,
) -> @dependency.OwnerType raise {
  @dependency.register_owner_type(
    name,
    base=self.element,
    registry=self.registry,
  )
}

///|
fn Toolkit::new_object(
  self : Toolkit,
  owner : @dependency.OwnerType,
) -> @dependency.DependencyObject raise {
  @dependency.DependencyObject::new(owner, registry=self.registry)
}

///|
/// The message of WPF for an element that has another parent.
let has_parent : String = "Specified element is already the logical child of another element. Disconnect it first."

///|
/// The message of WPF for a tree that is too deep.
let is_loop : String = "Logical tree depth exceeded while traversing the tree. This could indicate a cycle in the tree."

///|
/// Fail unless `children` are the logical children of `parent`, and it is their parent.
fn assert_children(
  parent : @dependency.DependencyObject,
  children : Array[@dependency.DependencyObject],
) -> Unit raise {
  assert_eq(parent.logical_children(), children)
  for child in children {
    assert_eq(child.logical_parent(), Some(parent))
  }
}

///|
test "an object of a type that derives from an element type is an element" {
  let { registry, panel, button, .. } = Toolkit::new()
  let parent = @dependency.DependencyObject::new(panel, registry~)
  let child = @dependency.DependencyObject::new(button, registry~)
  assert_eq(parent.logical_children(), [])
  assert_eq(child.logical_parent(), None)
  parent.add_logical_child(child)
  assert_children(parent, [child])
  assert_eq(child.route_parent(), Some(parent))
  assert_eq(parent.route_parent(), None)
}

///|
test "objects that are not elements" {
  let kit = Toolkit::new()
  let brush_type = @dependency.register_owner_type(
    "Brush",
    registry=kit.registry,
  )
  let panel = kit.new_object(kit.panel)
  let button = kit.new_object(kit.button)
  let brush = kit.new_object(brush_type)
  assert_eq(
    failure(() => brush.add_logical_child(button)),
    "a `Brush` object has no logical children, because `Brush` is not an element type",
  )
  assert_eq(button.logical_parent(), None)
  assert_eq(brush.logical_children(), [])
  panel.add_logical_child(brush)
  panel.insert_logical_child(0, brush)
  panel.remove_logical_child(brush)
  brush.remove_logical_child(button)
  assert_eq(brush.logical_parent(), None)
  assert_eq(panel.logical_children(), [])
}

///|
test "children have the order in which they were added and inserted" {
  let kit = Toolkit::new()
  let panel = kit.new_object(kit.panel)
  guard! Array::makei(5, _ => kit.new_object(kit.button)) is [a, b, c, d, e]
  panel.add_logical_child(a)
  panel.add_logical_child(b)
  panel.insert_logical_child(1, c)
  assert_children(panel, [a, c, b])
  panel.insert_logical_child(0, d)
  panel.insert_logical_child(4, e)
  assert_children(panel, [d, a, c, b, e])
  // The result is a copy.
  panel.logical_children().clear()
  assert_children(panel, [d, a, c, b, e])
}

///|
test "an index that is out of range" {
  let kit = Toolkit::new()
  let panel = kit.new_object(kit.panel)
  let children = [kit.new_object(kit.button), kit.new_object(kit.button)]
  children.each(child => panel.add_logical_child(child))
  let button = kit.new_object(kit.button)
  for index in [3, -1] {
    assert_eq(
      failure(() => panel.insert_logical_child(index, button)),
      "the index \{index} is not one of the 3 possible ones",
    )
  }
  // The index counts also when the object is no element and is ignored.
  let brush = kit.new_object(
    @dependency.register_owner_type("Brush", registry=kit.registry),
  )
  panel.insert_logical_child(2, brush)
  assert_eq(
    failure(() => panel.insert_logical_child(3, brush)),
    "the index 3 is not one of the 3 possible ones",
  )
  assert_children(panel, children)
  assert_eq(button.logical_parent(), None)
}

///|
test "elements of two registries cannot be linked" {
  let first = Toolkit::new()
  let second = Toolkit::new()
  let panel = first.new_object(first.panel)
  let button = second.new_object(second.button)
  let message = "a `Button` object cannot be a logical child of a `Panel` object of another registry"
  assert_eq(failure(() => panel.add_logical_child(button)), message)
  assert_eq(failure(() => panel.insert_logical_child(0, button)), message)
  assert_eq(button.logical_parent(), None)
  assert_eq(panel.logical_children(), [])
}

///|
test "an element has one logical parent" {
  let kit = Toolkit::new()
  guard! Array::makei(2, _ => kit.new_object(kit.panel)) is [panel1, panel2]
  guard! Array::makei(2, _ => kit.new_object(kit.button)) is [a, b]
  panel1.add_logical_child(a)
  panel1.add_logical_child(b)
  assert_eq(failure(() => panel2.add_logical_child(a)), has_parent)
  assert_eq(failure(() => panel2.insert_logical_child(0, a)), has_parent)
  assert_eq(panel2.logical_children(), [])
  panel2.remove_logical_child(a)
  // It has this parent already, and keeps its place.
  panel1.add_logical_child(a)
  panel1.insert_logical_child(2, a)
  assert_children(panel1, [a, b])
}

///|
test "an element is not its own parent" {
  let kit = Toolkit::new()
  let root = kit.new_object(kit.panel)
  let panel = kit.new_object(kit.panel)
  assert_eq(
    failure(() => panel.add_logical_child(panel)),
    "Element cannot be its own parent.",
  )
  assert_eq(panel.logical_parent(), None)
  root.add_logical_child(panel)
  // WPF checks the parent first.
  assert_eq(failure(() => panel.add_logical_child(panel)), has_parent)
}

///|
test "remove logical children" {
  let kit = Toolkit::new()
  let panel = kit.new_object(kit.panel)
  let children = Array::makei(5, _ => kit.new_object(kit.button))
  guard! children is [a, b, c, d, e]
  children.each(child => panel.add_logical_child(child))
  for
    step in [(a, [b, c, d, e]), (e, [b, c, d]), (c, [b, d]), (d, [b]), (b, [])] {
    let (child, rest) = step
    panel.remove_logical_child(child)
    assert_eq(child.logical_parent(), None)
    assert_children(panel, rest)
  }
  panel.remove_logical_child(a)
  panel.add_logical_child(c)
  panel.insert_logical_child(0, a)
  assert_children(panel, [a, c])
}

///|
test "an ancestor can become a child, and the walk finds the loop" {
  let kit = Toolkit::new()
  guard! Array::makei(3, _ => kit.new_object(kit.panel)) is [root, a, b]
  root.add_logical_child(a)
  a.add_logical_child(b)
  assert_eq(failure(() => b.add_logical_child(root)), is_loop)
  assert_children(b, [root])
  // The walk that failed does not go over any children any more.
  b.remove_logical_child(root)
  assert_eq(root.logical_parent(), None)
  assert_eq(b.logical_children(), [])
  root.add_logical_child(kit.new_object(kit.button))
}
