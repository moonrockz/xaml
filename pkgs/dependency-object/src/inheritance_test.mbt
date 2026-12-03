///|
/// Elements with the attached property `TextElement.FontSize`, which inherits and is 12 by default, and a log of the changes
/// of all properties.
priv struct Fonts {
  kit : Toolkit
  size : @dependency.DependencyProperty[Double]
  log : Array[String]
}

///|
fn Fonts::new() -> Fonts raise {
  let kit = Toolkit::new()
  let text_element = @dependency.register_owner_type(
    "TextElement",
    registry=kit.registry,
  )
  let size = @dependency.register_attached(
    "FontSize",
    text_element,
    @dependency.double_key,
    default_value=12.0,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
    registry=kit.registry,
  )
  { kit, size, log: [], }
}

///|
/// A new element, whose changes are logged as `A 12 -> 20`.
fn Fonts::element(
  self : Fonts,
  name : String,
  owner~ : @dependency.OwnerType = self.kit.panel,
) -> @dependency.DependencyObject raise {
  let object = self.kit.new_object(owner)
  ignore(
    object.add_change_handler((_, _, old, new) => {
      self.log.push("\{name} \{text(old)} -> \{text(new)}")
    }),
  )
  object
}

///|
/// A root with a font size and no log.
fn Fonts::root(
  self : Fonts,
  size : Double,
) -> @dependency.DependencyObject raise {
  let root = self.kit.new_object(self.kit.panel)
  root.set_value(self.size, size)
  root
}

///|
/// A type with its own metadata for `FontSize`.
fn Fonts::register_type(
  self : Fonts,
  name : String,
  metadata : @dependency.PropertyMetadata[Double],
) -> @dependency.OwnerType raise {
  let owner = self.kit.register_type(name)
  self.size.override_metadata(owner, metadata)
  owner
}

///|
/// A type whose `FontSize` is 16 at most.
fn Fonts::register_capped(self : Fonts) -> @dependency.OwnerType raise {
  self.register_type(
    "Capped",
    @dependency.PropertyMetadata::new(coerce=(_, size) => size.min(16.0)),
  )
}

///|
/// A type on which `FontSize` is not inherited.
fn Fonts::register_border(self : Fonts) -> @dependency.OwnerType raise {
  self.register_type(
    "Border",
    @dependency.PropertyMetadata::new(inherits=false),
  )
}

///|
/// A type whose `FontSize` is 14 by default.
fn Fonts::register_label(self : Fonts) -> @dependency.OwnerType raise {
  self.register_type(
    "Label",
    @dependency.PropertyMetadata::new(default_value=14.0),
  )
}

///|
/// Link each element to the one before it.
fn chain(elements : Array[@dependency.DependencyObject]) -> Unit raise {
  for i in 1..<elements.length() {
    elements[i - 1].add_logical_child(elements[i])
  }
}

///|
/// Fail unless `expected` are the changes since the last call.
fn Fonts::assert_log(self : Fonts, expected : Array[String]) -> Unit raise {
  assert_eq(self.log, expected)
  self.log.clear()
}

///|
/// Fail unless the elements have these font sizes.
fn Fonts::assert_sizes(
  self : Fonts,
  expected : Array[(@dependency.DependencyObject, Double)],
) -> Unit raise {
  for item in expected {
    let (element, size) = item
    assert_eq(element.get_value(self.size), size)
  }
}

///|
test "a child inherits from its parent" {
  let fonts = Fonts::new()
  let panel = fonts.root(20.0)
  let button = fonts.element("button", owner=fonts.kit.button)
  panel.add_logical_child(button)
  assert_eq(button.get_value(fonts.size), 20.0)
  assert_eq(button.read_local_value(fonts.size), None)
  assert_eq(button.local_values().length(), 0)
  fonts.assert_log(["button 12 -> 20"])
}

///|
test "an inherited value is coerced" {
  let fonts = Fonts::new()
  let panel = fonts.root(20.0)
  let a = fonts.element("a", owner=fonts.register_capped())
  let a1 = fonts.element("a1")
  a.add_logical_child(a1)
  // `a1` has the coerced value as its source.
  panel.add_logical_child(a)
  fonts.assert_log(["a 12 -> 16", "a1 12 -> 16"])
}

///|
test "a property that does not inherit" {
  let { kit, .. } = Fonts::new()
  let width = double("Width", kit.element, kit.registry)
  let panel = kit.new_object(kit.panel)
  let button = kit.new_object(kit.button)
  panel.set_value(width, 100.0)
  panel.add_logical_child(button)
  assert_eq(button.get_value(width), 0.0)
  panel.set_value(width, 200.0)
  assert_eq(button.get_value(width), 0.0)
}

///|
test "each element has its own default value" {
  let fonts = Fonts::new()
  let panel = fonts.element("panel")
  let label = fonts.element("label", owner=fonts.register_label())
  panel.add_logical_child(label)
  fonts.assert_sizes([(panel, 12.0), (label, 14.0)])
  fonts.assert_log([])
}

///|
test "an attached property inherits through all types" {
  let fonts = Fonts::new()
  let window = fonts.element("window", owner=fonts.kit.register_type("Window"))
  let border = fonts.element("border", owner=fonts.kit.register_type("Border"))
  let button = fonts.element("button", owner=fonts.kit.button)
  chain([window, border, button])
  window.set_value(fonts.size, 20.0)
  fonts.assert_sizes([(border, 20.0), (button, 20.0)])
}

///|
test "an ordinary property inherits on the types with such metadata" {
  let kit = Toolkit::new()
  let control = kit.register_type("Control")
  let inherits = @dependency.PropertyMetadata::new(inherits=true)
  let foreground = @dependency.register(
    "Foreground",
    control,
    @dependency.string_key,
    default_value="Black",
    metadata=inherits,
    registry=kit.registry,
  )
  let control_type = name => {
    @dependency.register_owner_type(name, base=control, registry=kit.registry)
  }
  let window = kit.new_object(control_type("Window"))
  let border_type = kit.register_type("Border")
  foreground.override_metadata(border_type, inherits)
  let border = kit.new_object(border_type)
  let button = kit.new_object(control_type("LabelledButton"))
  chain([window, border, button])
  window.set_value(foreground, "Red")
  assert_eq(border.get_value(foreground), "Red")
  assert_eq(button.get_value(foreground), "Red")
  // A type can also get the metadata with `add_owner`.
  let image_type = kit.register_type("Image")
  ignore(
    foreground.add_owner(image_type, metadata=inherits, registry=kit.registry),
  )
  let image = kit.new_object(image_type)
  border.add_logical_child(image)
  assert_eq(image.get_value(foreground), "Red")
}

///|
test "a value passes through an element that does not inherit" {
  let fonts = Fonts::new()
  let root = fonts.element("root")
  let middle = fonts.element("middle", owner=fonts.register_border())
  let leaf = fonts.element("leaf", owner=fonts.register_label())
  chain([root, middle, leaf])
  root.set_value(fonts.size, 20.0)
  fonts.assert_sizes([(middle, 12.0), (leaf, 20.0)])
  fonts.assert_log(["root 12 -> 20", "leaf 14 -> 20"])
  // It does not supply a value of its own, and a clear finds the source above it.
  middle.set_value(fonts.size, 50.0)
  leaf.set_value(fonts.size, 10.0)
  leaf.clear_value(fonts.size)
  fonts.assert_log(["middle 12 -> 50", "leaf 20 -> 10", "leaf 10 -> 20"])
}

///|
test "a change is notified on a parent, then on its children in their order" {
  let fonts = Fonts::new()
  let root = fonts.element("root")
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  let b = fonts.element("b")
  chain([root, a, a1])
  root.add_logical_child(b)
  root.set_value(fonts.size, 20.0)
  fonts.assert_log(["root 12 -> 20", "a 12 -> 20", "a1 12 -> 20", "b 12 -> 20"])
  // A local value is not replaced, and is the source for the elements below.
  a.set_value(fonts.size, 14.0)
  fonts.assert_log(["a 20 -> 14", "a1 20 -> 14"])
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["root 20 -> 30", "b 20 -> 30"])
  fonts.assert_sizes([(a, 14.0), (a1, 14.0)])
  // Without it, both inherit again.
  a.clear_value(fonts.size)
  fonts.assert_log(["a 14 -> 30", "a1 14 -> 30"])
}

///|
test "a value that equals the default value is inherited" {
  let fonts = Fonts::new()
  let label = fonts.register_label()
  let root = fonts.element("root")
  let child = fonts.element("child", owner=label)
  let middle = fonts.element("middle")
  let leaf = fonts.element("leaf", owner=label)
  root.add_logical_child(child)
  chain([root, middle, leaf])
  root.set_value(fonts.size, 12.0)
  // WPF does not notify `leaf`, because the value of `middle` does not change.
  fonts.assert_log(["child 14 -> 12", "leaf 14 -> 12"])
  root.clear_value(fonts.size)
  fonts.assert_log(["child 12 -> 14", "leaf 12 -> 14"])
}

///|
test "equal values are not notified" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a", owner=fonts.register_capped())
  let coercions = Ref(0)
  let counted = fonts.register_type(
    "Counted",
    @dependency.PropertyMetadata::new(coerce=(_, size) => {
      coercions.val += 1
      size
    }),
  )
  let a1 = fonts.element("a1", owner=counted)
  chain([root, a, a1])
  fonts.log.clear()
  coercions.val = 0
  root.set_value(fonts.size, 20.0)
  root.set_value(fonts.size, 30.0)
  fonts.assert_sizes([(a, 16.0), (a1, 16.0)])
  fonts.assert_log([])
  // The walk does not go below `a`, whose value is 16 as before.
  assert_eq(coercions.val, 0)
}

///|
test "a current value over an inherited one" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  chain([root, a, a1])
  fonts.log.clear()
  a.set_current_value(fonts.size, 16.0)
  fonts.assert_log(["a 20 -> 16", "a1 20 -> 16"])
  assert_eq(a.get_value(fonts.size), 16.0)
  assert_eq(a.read_local_value(fonts.size), Some(16.0))
  a.coerce_value(fonts.size)
  fonts.assert_log([])
  // A new inherited value replaces it.
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["a 16 -> 30", "a1 16 -> 30"])
  assert_eq(a.read_local_value(fonts.size), None)
  // So does a clear.
  a.set_current_value(fonts.size, 16.0)
  a.clear_value(fonts.size)
  fonts.assert_log(["a 30 -> 16", "a1 30 -> 16", "a 16 -> 30", "a1 16 -> 30"])
}

///|
test "a current value over a local one stays" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  root.add_logical_child(a)
  a.set_value(fonts.size, 14.0)
  a.set_current_value(fonts.size, 16.0)
  fonts.log.clear()
  root.set_value(fonts.size, 30.0)
  fonts.assert_sizes([(a, 16.0)])
  fonts.assert_log([])
}

///|
test "a local value that equals the inherited one is a new source" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  chain([root, a, a1])
  a1.set_current_value(fonts.size, 16.0)
  fonts.log.clear()
  a.set_value(fonts.size, 20.0)
  fonts.assert_log(["a1 16 -> 20"])
}

///|
test "a clear coerces the inherited value" {
  let fonts = Fonts::new()
  let limit = Ref(16.0)
  let limited = fonts.register_type(
    "Limited",
    @dependency.PropertyMetadata::new(coerce=(_, size) => size.min(limit.val)),
  )
  let root = fonts.root(20.0)
  let a = fonts.element("a", owner=limited)
  root.add_logical_child(a)
  a.set_value(fonts.size, 10.0)
  fonts.log.clear()
  a.clear_value(fonts.size)
  fonts.assert_log(["a 10 -> 16"])
  // This is so also without a local value.
  limit.val = 14.0
  a.clear_value(fonts.size)
  fonts.assert_log(["a 16 -> 14"])
}

///|
test "a move notifies twice" {
  let fonts = Fonts::new()
  let root1 = fonts.root(20.0)
  let root2 = fonts.root(30.0)
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  a.add_logical_child(a1)
  fonts.assert_log([])
  root1.add_logical_child(a)
  fonts.assert_log(["a 12 -> 20", "a1 12 -> 20"])
  root1.remove_logical_child(a)
  fonts.assert_log(["a 20 -> 12", "a1 20 -> 12"])
  root2.add_logical_child(a)
  fonts.assert_log(["a 12 -> 30", "a1 12 -> 30"])
  a.set_value(fonts.size, 14.0)
  fonts.log.clear()
  root2.remove_logical_child(a)
  fonts.assert_sizes([(a, 14.0), (a1, 14.0)])
  fonts.assert_log([])
}

///|
test "a new parent with an equal value" {
  let fonts = Fonts::new()
  let root = fonts.root(12.0)
  let a = fonts.element("a")
  root.add_logical_child(a)
  fonts.assert_log([])
  // An element that begins to supply the value is a new source for those below it.
  let middle = fonts.element("middle")
  let leaf = fonts.element("leaf", owner=fonts.register_label())
  middle.add_logical_child(leaf)
  root.add_logical_child(middle)
  fonts.assert_log(["leaf 14 -> 12"])
  root.remove_logical_child(middle)
  fonts.assert_log(["leaf 12 -> 14"])
}

///|
test "an element that does not inherit in an added subtree" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let middle = fonts.element("middle", owner=fonts.register_border())
  let leaf = fonts.element("leaf")
  middle.add_logical_child(leaf)
  root.add_logical_child(middle)
  fonts.assert_log(["leaf 12 -> 20"])
  let late = fonts.element("late")
  middle.add_logical_child(late)
  fonts.assert_log(["late 12 -> 20"])
  fonts.assert_sizes([(middle, 12.0), (leaf, 20.0), (late, 20.0)])
  assert_eq(middle.read_local_value(fonts.size), None)
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["leaf 20 -> 30", "late 20 -> 30"])
}

///|
test "a value passes an element that has its own" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let border = fonts.register_border()
  let outer = fonts.element("outer", owner=border)
  let inner = fonts.element("inner", owner=border)
  let leaf = fonts.element("leaf")
  outer.set_value(fonts.size, 14.0)
  chain([root, outer, inner])
  inner.set_value(fonts.size, 15.0)
  fonts.log.clear()
  inner.add_logical_child(leaf)
  fonts.assert_log(["leaf 12 -> 20"])
  outer.set_current_value(fonts.size, 16.0)
  inner.clear_value(fonts.size)
  fonts.assert_log(["outer 14 -> 16", "inner 15 -> 12"])
  root.clear_value(fonts.size)
  fonts.assert_log(["leaf 20 -> 12"])
  fonts.assert_sizes([(outer, 16.0), (inner, 12.0)])
}

///|
test "a coercion of an element that does not inherit changes the source" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let middle = fonts.element(
    "middle",
    owner=fonts.register_type(
      "Border",
      @dependency.PropertyMetadata::new(inherits=false, coerce=(_, size) => {
        root.set_value(fonts.size, size)
        size
      }),
    ),
  )
  chain([root, middle])
  middle.set_value(fonts.size, 30.0)
  let leaf = fonts.element("leaf")
  middle.add_logical_child(leaf)
  fonts.assert_sizes([(leaf, 30.0)])
}

///|
test "a current value below an element that does not inherit" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let middle = fonts.element("middle", owner=fonts.register_border())
  let leaf = fonts.element("leaf")
  middle.add_logical_child(leaf)
  leaf.set_current_value(fonts.size, 16.0)
  fonts.log.clear()
  root.add_logical_child(middle)
  fonts.assert_log(["leaf 16 -> 20"])
}

///|
test "a removal below an element that does not inherit" {
  let fonts = Fonts::new()
  let root = fonts.element("root")
  let middle = fonts.element("middle", owner=fonts.register_border())
  let leaf1 = fonts.element("leaf1")
  let leaf2 = fonts.element("leaf2")
  chain([root, middle, leaf1])
  middle.add_logical_child(leaf2)
  root.set_value(fonts.size, 20.0)
  fonts.assert_log(["root 12 -> 20", "leaf1 12 -> 20", "leaf2 12 -> 20"])
  middle.remove_logical_child(leaf1)
  fonts.assert_log(["leaf1 20 -> 12"])
  root.remove_logical_child(middle)
  fonts.assert_log(["leaf2 20 -> 12"])
}

///|
test "an added subtree is evaluated below a local value" {
  let fonts = Fonts::new()
  let foreground = @dependency.register_attached(
    "Foreground",
    fonts.size.info().owner_type(),
    @dependency.string_key,
    default_value="Black",
    metadata=@dependency.PropertyMetadata::new(inherits=true),
    registry=fonts.kit.registry,
  )
  let root = fonts.root(20.0)
  root.set_value(foreground, "Red")
  let elements = ["a", "a1", "a2"].map(name => fonts.element(name))
  elements[0].set_value(fonts.size, 14.0)
  chain(elements)
  fonts.log.clear()
  root.add_logical_child(elements[0])
  fonts.assert_log([
    "a \"Black\" -> \"Red\"", "a1 \"Black\" -> \"Red\"", "a2 \"Black\" -> \"Red\"",
  ])
  fonts.assert_sizes(elements.map(element => (element, 14.0)))
}

///|
test "the default value is coerced after a removal" {
  let fonts = Fonts::new()
  let raised = fonts.register_type(
    "Raised",
    @dependency.PropertyMetadata::new(coerce=(_, size) => size.max(14.0)),
  )
  let root = fonts.root(20.0)
  let a = fonts.element("a", owner=raised)
  let a1 = fonts.element("a1")
  chain([root, a, a1])
  fonts.log.clear()
  root.remove_logical_child(a)
  fonts.assert_log(["a 20 -> 14", "a1 20 -> 14"])
  // The stored result is replaced by the next inherited value.
  root.add_logical_child(a)
  fonts.assert_log(["a 14 -> 20", "a1 14 -> 20"])
}

///|
test "many inherited properties arrive and leave in their order" {
  let { kit, log, .. } as fonts = Fonts::new()
  let properties = Array::makei(6, i => {
    @dependency.register_attached(
      "P\{i}",
      kit.element,
      @dependency.int_key,
      default_value=0,
      metadata=@dependency.PropertyMetadata::new(inherits=i != 3),
      registry=kit.registry,
    )
  })
  let root = kit.new_object(kit.panel)
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  a.set_value(properties[2], 22)
  a.set_value(properties[3], 33)
  a.add_logical_child(a1)
  for i in [5, 0, 4, 3, 2] {
    root.set_value(properties[i], i + 1)
  }
  log.clear()
  root.add_logical_child(a)
  fonts.assert_log([
    "a 0 -> 1", "a 0 -> 5", "a 0 -> 6", "a1 0 -> 1", "a1 0 -> 5", "a1 0 -> 6",
  ])
  let values = (object : @dependency.DependencyObject) => {
    properties.map(property => object.get_value(property))
  }
  assert_eq(values(a), [1, 0, 22, 33, 5, 6])
  assert_eq(values(a1), [1, 0, 22, 0, 5, 6])
  root.remove_logical_child(a)
  fonts.assert_log([
    "a 1 -> 0", "a 5 -> 0", "a 6 -> 0", "a1 1 -> 0", "a1 5 -> 0", "a1 6 -> 0",
  ])
  assert_eq(values(a), [0, 0, 22, 33, 0, 0])
  assert_eq(values(a1), [0, 0, 22, 0, 0, 0])
}

///|
test "an evaluation that ends early stores no default values" {
  let fonts = Fonts::new()
  let weight = @dependency.register_attached(
    "FontWeight",
    fonts.size.info().owner_type(),
    @dependency.int_key,
    default_value=400,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
    registry=fonts.kit.registry,
  )
  let label = fonts.kit.register_type("Label")
  let root = fonts.root(20.0)
  root.set_value(weight, 700)
  let failed = fonts.kit.new_object(label)
  let failing = failed.add_change_handler((_, _, _, _) => raise Failed("size"))
  assert_true(fails_with("size", () => root.add_logical_child(failed)))
  assert_true(failed.remove_change_handler(failing))
  root.remove_logical_child(failed)
  let detached = fonts.kit.new_object(label)
  ignore(
    detached.add_change_handler((_, _, _, _) => {
      root.remove_logical_child(detached)
    }),
  )
  root.add_logical_child(detached)
  // An override is for all values that are not stored.
  weight.override_metadata(
    label,
    @dependency.PropertyMetadata::new(default_value=500),
  )
  for object in [failed, detached] {
    fonts.assert_sizes([(object, 12.0)])
    assert_eq(object.get_value(weight), 500)
  }
}
