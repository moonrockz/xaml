///|
/// The message of WPF for a change of children that a walk goes over.
let is_walked : String = "Cannot modify the logical children for this node at this time because a tree walk is in progress."

///|
/// Run `f` at each change of `object`.
fn on_change(
  object : @dependency.DependencyObject,
  f : () -> Unit raise,
) -> Unit {
  ignore(object.add_change_handler((_, _, _, _) => f()))
}

///|
/// Run `f` at the first change of `object`.
fn on_first_change(
  object : @dependency.DependencyObject,
  f : () -> Unit raise,
) -> Unit {
  let done = Ref(false)
  on_change(object, () => {
    if !done.val {
      done.val = true
      f()
    }
  })
}

///|
test "a handler sees the whole edit" {
  let fonts = Fonts::new()
  let panel = fonts.root(20.0)
  let a = fonts.element("a")
  let seen = []
  on_change(a, () => {
    seen.push((a.logical_parent() == Some(panel), panel.logical_children()))
  })
  panel.add_logical_child(a)
  panel.remove_logical_child(a)
  assert_eq(seen, [(true, [a]), (false, [])])
}

///|
test "an error of a handler keeps the edit" {
  let fonts = Fonts::new()
  let panel = fonts.root(20.0)
  let a = fonts.element("a")
  on_change(a, () => raise Failed("a"))
  assert_true(fails_with("a", () => panel.add_logical_child(a)))
  assert_children(panel, [a])
  assert_true(fails_with("a", () => panel.remove_logical_child(a)))
  assert_children(panel, [])
  assert_eq(a.logical_parent(), None)
}

///|
test "an element that a failed walk did not reach" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let b = fonts.element("b")
  root.add_logical_child(a)
  root.add_logical_child(b)
  fonts.log.clear()
  on_first_change(a, () => raise Failed("a"))
  assert_true(fails_with("a", () => root.set_value(fonts.size, 30.0)))
  // In WPF `b` can be 30 now, without a notification.
  fonts.assert_sizes([(root, 30.0), (a, 30.0), (b, 20.0)])
  fonts.assert_log(["a 20 -> 30"])
  root.set_value(fonts.size, 40.0)
  fonts.assert_log(["a 30 -> 40", "b 20 -> 40"])
}

///|
test "a tree edit evaluates what a failed walk did not reach" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let top = fonts.element("top")
  let a = fonts.element("a")
  let b = fonts.element("b")
  root.add_logical_child(top)
  top.add_logical_child(a)
  top.add_logical_child(b)
  on_first_change(a, () => raise Failed("a"))
  assert_true(fails_with("a", () => root.remove_logical_child(top)))
  fonts.assert_sizes([(top, 12.0), (a, 12.0), (b, 20.0)])
  fonts.log.clear()
  fonts.root(30.0).add_logical_child(top)
  fonts.assert_log(["top 12 -> 30", "a 12 -> 30", "b 20 -> 30"])
}

///|
test "a handler changes the source during a walk" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let b = fonts.element("b")
  root.add_logical_child(a)
  root.add_logical_child(b)
  fonts.log.clear()
  on_first_change(a, () => root.set_value(fonts.size, 40.0))
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["a 20 -> 30", "a 30 -> 40", "b 20 -> 40"])
  fonts.assert_sizes([(a, 40.0), (b, 40.0)])
}

///|
test "a coercion changes the source" {
  let fonts = Fonts::new()
  let source : Ref[@dependency.DependencyObject?] = Ref(None)
  let eager = fonts.register_type(
    "Eager",
    @dependency.PropertyMetadata::new(coerce=(_, size) => {
      if size == 50.0 && source.val is Some(root) {
        root.set_value(fonts.size, 60.0)
      }
      size
    }),
  )
  let root = fonts.root(20.0)
  source.val = Some(root)
  let a = fonts.element("a", owner=eager)
  let a1 = fonts.element("a1")
  chain([root, a, a1])
  fonts.log.clear()
  // During a walk for a value.
  root.set_value(fonts.size, 50.0)
  fonts.assert_sizes([(root, 60.0), (a, 60.0), (a1, 60.0)])
  fonts.assert_log(["a 20 -> 60", "a1 20 -> 60"])
  // During an edit of the tree.
  root.remove_logical_child(a)
  source.val = None
  root.set_value(fonts.size, 50.0)
  source.val = Some(root)
  fonts.log.clear()
  root.add_logical_child(a)
  fonts.assert_sizes([(root, 60.0), (a, 60.0), (a1, 60.0)])
  fonts.assert_log(["a 12 -> 60", "a1 12 -> 60"])
}

///|
test "a coercion changes the source of the value that it coerces" {
  let fonts = Fonts::new()
  let next : Ref[Double?] = Ref(None)
  let root = fonts.root(20.0)
  let eager = fonts.register_type(
    "Eager",
    @dependency.PropertyMetadata::new(coerce=(_, size) => {
      if next.val is Some(value) {
        next.val = None
        root.set_value(fonts.size, value)
      }
      size
    }),
  )
  let a = fonts.element("a", owner=eager)
  root.add_logical_child(a)
  a.set_value(fonts.size, 10.0)
  fonts.log.clear()
  next.val = Some(30.0)
  a.clear_value(fonts.size)
  fonts.assert_log(["a 10 -> 30"])
  next.val = Some(40.0)
  a.coerce_value(fonts.size)
  fonts.assert_log(["a 30 -> 40"])
  next.val = Some(50.0)
  a.set_current_value(fonts.size, 16.0)
  fonts.assert_log(["a 40 -> 50", "a 50 -> 16"])
  // The base value below the current value is the new one.
  root.set_value(fonts.size, 50.0)
  a.set_current_value(fonts.size, 50.0)
  assert_eq(a.read_local_value(fonts.size), None)
}

///|
/// A chain of elements in a list, from the root down.
fn Fonts::chain(
  self : Fonts,
  count : Int32,
) -> Array[@dependency.DependencyObject] raise {
  let elements = [self.root(20.0)]
  for i in 1..<count {
    let element = self.kit.new_object(self.kit.panel)
    elements[i - 1].add_logical_child(element)
    elements.push(element)
  }
  elements
}

///|
test "a chain that is deeper than a walk goes" {
  let fonts = Fonts::new()
  let elements = fonts.chain(5000)
  fonts.assert_sizes([(elements[4999], 20.0)])
  assert_eq(
    failure(() => elements[0].set_value(fonts.size, 30.0)),
    "Logical tree depth exceeded while traversing the tree. This could indicate a cycle in the tree.",
  )
  fonts.assert_sizes([
    (elements[0], 30.0),
    (elements[4096], 30.0),
    (elements[4097], 20.0),
  ])
}

///|
test "a chain that is as deep as a walk goes" {
  let fonts = Fonts::new()
  let elements = fonts.chain(4097)
  elements[0].set_value(fonts.size, 30.0)
  fonts.assert_sizes([(elements[4096], 30.0)])
  elements[4096].add_logical_child(fonts.element("last"))
  fonts.assert_log(["last 12 -> 30"])
  assert_eq(failure(() => elements[0].set_value(fonts.size, 40.0)), is_loop)
}

///|
test "a root with 10,000 children" {
  let fonts = Fonts::new()
  let root = fonts.kit.new_object(fonts.kit.panel)
  let items = @dependency.ElementCollection::new(root)
  let changes = Ref(0)
  for _ in 0..<10000 {
    let child = fonts.kit.new_object(fonts.kit.button)
    on_change(child, () => changes.val += 1)
    items.add(child)
  }
  root.set_value(fonts.size, 20.0)
  assert_eq(changes.val, 10000)
  items.clear()
  assert_eq(changes.val, 20000)
  assert_eq(root.logical_children(), [])
}

///|
test "a tree is repaired after a loop" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let b = fonts.element("b")
  chain([root, a, b])
  fonts.log.clear()
  assert_eq(failure(() => b.add_logical_child(root)), is_loop)
  b.remove_logical_child(root)
  assert_eq(root.logical_parent(), None)
  assert_eq(b.logical_children(), [])
  fonts.assert_sizes([(a, 20.0), (b, 20.0)])
  fonts.assert_log([])
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["a 20 -> 30", "b 20 -> 30"])
}

///|
test "elements of a loop that has no source" {
  let fonts = Fonts::new()
  let border = fonts.register_border()
  let a = fonts.element("a")
  let b = fonts.element("b", owner=border)
  let c = fonts.element("c", owner=border)
  a.add_logical_child(b)
  b.add_logical_child(c)
  a.set_value(fonts.size, 20.0)
  assert_eq(failure(() => c.add_logical_child(a)), is_loop)
  // `a` is its own ancestor.
  a.clear_value(fonts.size)
  c.remove_logical_child(a)
  a.remove_logical_child(b)
  assert_eq(failure(() => c.add_logical_child(b)), is_loop)
  // No element of this loop inherits, so the search for a source ends at its limit.
  let leaf = fonts.element("leaf")
  c.add_logical_child(leaf)
  leaf.set_value(fonts.size, 30.0)
  leaf.clear_value(fonts.size)
  fonts.assert_sizes([(leaf, 12.0)])
}

///|
test "the children that a walk goes over cannot change" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let other = fonts.kit.new_object(fonts.kit.panel)
  let a = fonts.element("a")
  let b = fonts.element("b")
  let c = fonts.element("c")
  root.add_logical_child(a)
  root.add_logical_child(b)
  other.add_logical_child(c)
  let messages = []
  on_change(a, () => {
    let x = fonts.element("x")
    for
      edit in [
        () => root.add_logical_child(x),
        () => root.insert_logical_child(0, x),
        () => root.remove_logical_child(b),
        // The walk is checked before the parent.
        () => root.add_logical_child(c),
        () => root.remove_logical_child(c),
      ] {
      messages.push(failure(edit))
    }
    // A walk that a handler causes, over the same children, does not end the first one.
    if root.get_value(fonts.size) == 30.0 {
      root.set_value(fonts.size, 40.0)
      messages.push(failure(() => root.add_logical_child(x)))
    }
  })
  root.set_value(fonts.size, 30.0)
  assert_eq(messages, Array::make(11, is_walked))
  assert_children(root, [a, b])
  assert_children(other, [c])
  // The error goes through the walk when the handler does not catch it.
  on_first_change(b, () => root.remove_logical_child(a))
  assert_eq(failure(() => root.set_value(fonts.size, 50.0)), is_walked)
  // Then the children can change again.
  root.remove_logical_child(b)
  assert_children(root, [a])
}

///|
test "a handler adds a child to the element that has changed" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let a = fonts.element("a")
  let b = fonts.element("b")
  let x = fonts.element("x")
  root.add_logical_child(a)
  root.add_logical_child(b)
  fonts.log.clear()
  on_change(a, () => a.add_logical_child(x))
  root.set_value(fonts.size, 30.0)
  fonts.assert_log(["a 20 -> 30", "x 12 -> 30", "b 20 -> 30"])
}

///|
test "a handler moves the element that was added" {
  let fonts = Fonts::new()
  let root1 = fonts.root(20.0)
  let root2 = fonts.root(30.0)
  let a = fonts.element("a")
  let a1 = fonts.element("a1")
  a.add_logical_child(a1)
  on_first_change(a, () => {
    root1.remove_logical_child(a)
    root2.add_logical_child(a)
  })
  root1.add_logical_child(a)
  assert_children(root2, [a])
  fonts.assert_log(["a 12 -> 20", "a 20 -> 12", "a 12 -> 30", "a1 12 -> 30"])
}

///|
/// Add a new element to `parent`. When it inherits a value, its handler adds another one to another parent, and so on.
fn Fonts::add_again(
  self : Fonts,
  parent : @dependency.DependencyObject,
  edits : Ref[Int32],
) -> Unit raise {
  let element = self.kit.new_object(self.kit.panel)
  on_change(element, () => {
    self.add_again(self.root(element.get_value(self.size) + 1.0), edits)
  })
  edits.val += 1
  parent.add_logical_child(element)
}

///|
test "edits that cause each other end at the nesting limit" {
  let fonts = Fonts::new()
  let root = fonts.root(20.0)
  let edits = Ref(0)
  assert_eq(
    failure(() => fonts.add_again(root, edits)),
    "`TextElement.FontSize` is more than 128 levels deep in changes that cause each other",
  )
  assert_eq(edits.val, @dependency.nesting_limit)
  let a = fonts.element("a")
  root.add_logical_child(a)
  fonts.assert_log(["a 12 -> 20"])
}

///|
/// A panel with the font size 20 and the collection of its children, of which `a` and `b` are the first two. `c` has no
/// parent.
priv struct Items {
  fonts : Fonts
  panel : @dependency.DependencyObject
  items : @dependency.ElementCollection
  a : @dependency.DependencyObject
  b : @dependency.DependencyObject
  c : @dependency.DependencyObject
}

///|
fn Items::new() -> Items raise {
  let fonts = Fonts::new()
  let panel = fonts.root(20.0)
  let items = @dependency.ElementCollection::new(panel)
  guard! ["a", "b", "c"].map(name => fonts.element(name)) is [a, b, c]
  items.add(a)
  items.add(b)
  fonts.log.clear()
  { fonts, panel, items, a, b, c, }
}

///|
/// Fail unless the collection has these elements.
fn Items::assert_items(
  self : Items,
  expected : Array[@dependency.DependencyObject],
) -> Unit raise {
  assert_eq(self.items.iter().to_array(), expected)
}

///|
test "a collection stores an element before it is linked" {
  let { items, panel, c, .. } as fixture = Items::new()
  let { a, b, .. } = fixture
  on_change(c, () => {
    fixture.assert_items([a, b, c])
    assert_eq(c.logical_parent(), Some(panel))
  })
  items.add(c)
  fixture.fonts.assert_log(["c 12 -> 20"])
}

///|
test "a collection frees a slot before the element is unlinked" {
  let { items, a, b, fonts, .. } as fixture = Items::new()
  on_change(a, () => {
    fixture.assert_items([b])
    assert_eq(a.logical_parent(), None)
  })
  items.remove(a)
  on_change(b, () => fixture.assert_items([]))
  items.remove_at(0)
  fonts.assert_log(["a 20 -> 12", "b 20 -> 12"])
}

///|
test "a collection unlinks an element before it replaces it" {
  let { items, panel, a, b, c, fonts, } as fixture = Items::new()
  on_change(a, () => {
    fixture.assert_items([a, b])
    assert_eq(a.logical_parent(), None)
    assert_eq(c.logical_parent(), None)
  })
  on_change(c, () => {
    fixture.assert_items([c, b])
    assert_eq(c.logical_parent(), Some(panel))
  })
  items.replace(0, c)
  fonts.assert_log(["a 20 -> 12", "c 12 -> 20"])
  assert_children(panel, [c, b])
}

///|
test "an error while an element is replaced" {
  let { items, panel, a, b, c, fonts, } as fixture = Items::new()
  on_change(a, () => raise Failed("a"))
  assert_true(fails_with("a", () => items.replace(0, c)))
  fixture.assert_items([a, b])
  assert_children(panel, [b])
  assert_eq(a.logical_parent(), None)
  assert_eq(c.logical_parent(), None)
  fonts.assert_log(["a 20 -> 12"])
}

///|
test "a handler changes the collection while an element is replaced" {
  for
    case in [
      (
        (items : @dependency.ElementCollection, _c) => items.clear(),
        "the collection was changed at the index 1 while its element was replaced",
      ),
      ((items, c) => items.insert(0, c), "is in the collection already"),
    ] {
    let (edit, message) = case
    let { items, b, c, .. } = Items::new()
    on_first_change(b, () => edit(items, c))
    assert_true(failure(() => items.replace(1, c)).contains(message))
    assert_eq(items.iter().to_array().contains(c), items.contains(c))
    assert_eq(b.logical_parent(), None)
  }
}

///|
test "edits of a collection during a walk over its elements" {
  let removed = fixture => {
    let { items, a, .. } : Items = fixture
    items.remove(a)
  }
  let edits : Array[((Items) -> Unit raise, (Items) -> Array[_])] = [
    // The slots are free before the link is checked, and the links stay, as in WPF.
    (removed, fixture => [fixture.b]),
    (fixture => fixture.items.remove_at(0), fixture => [fixture.b]),
    (fixture => fixture.items.clear(), _ => []),
    // These check the link first.
    (fixture => fixture.items.add(fixture.c), fixture => [fixture.a, fixture.b]),
    (
      fixture => fixture.items.insert(0, fixture.c),
      fixture => [fixture.a, fixture.b],
    ),
    (
      fixture => fixture.items.replace(0, fixture.c),
      fixture => [fixture.a, fixture.b],
    ),
  ]
  for item in edits {
    let (edit, rest) = item
    let { panel, a, b, c, fonts, .. } as fixture = Items::new()
    on_change(a, () => edit(fixture))
    assert_eq(failure(() => panel.set_value(fonts.size, 30.0)), is_walked)
    fixture.assert_items(rest(fixture))
    assert_children(panel, [a, b])
    assert_eq(c.logical_parent(), None)
    fonts.assert_log(["a 20 -> 30"])
  }
}

///|
test "an error while a collection is cleared" {
  let { items, panel, a, b, fonts, .. } as fixture = Items::new()
  on_change(a, () => {
    assert_children(panel, [b])
    raise Failed("a")
  })
  assert_true(fails_with("a", () => items.clear()))
  fixture.assert_items([])
  assert_eq(a.logical_parent(), None)
  assert_children(panel, [b])
  fonts.assert_log(["a 20 -> 12"])
  // The collection can get the element again.
  items.add(b)
  fixture.assert_items([b])
}

///|
test "a collection is cleared one element after the other" {
  let { items, panel, a, b, fonts, .. } = Items::new()
  on_change(a, () => {
    assert_eq(a.logical_parent(), None)
    assert_eq(b.logical_parent(), Some(panel))
  })
  on_change(b, () => {
    assert_eq(a.logical_parent(), None)
    assert_eq(b.logical_parent(), None)
  })
  items.clear()
  fonts.assert_log(["a 20 -> 12", "b 20 -> 12"])
}

///|
/// The elements of `Items`, and a type with content.
fn Items::register_content(
  self : Items,
) -> (
  (String) -> @dependency.DependencyObject raise,
  @dependency.DependencyProperty[Content],
) raise {
  let (control, content) = self.fonts.kit.register_content()
  (
    name => {
      let object = self.fonts.kit.new_object(control)
      object.set_value(self.fonts.size, 30.0)
      ignore(
        object.add_change_handler((_, property, _, _) => {
          self.fonts.log.push("\{name} \{property.name()}")
        }),
      )
      object
    },
    content,
  )
}

///|
test "the steps of a change of the content" {
  let { panel, b, c: a, fonts, .. } as fixture = Items::new()
  let (new_control, content) = fixture.register_content()
  let control = new_control("control")
  control.set_value(content, Element(a))
  let name = parent => {
    if parent == Some(control) {
      "control"
    } else if parent == Some(panel) {
      "panel"
    } else {
      "nothing"
    }
  }
  let record : () -> Unit raise = () => {
    let parents = (name(a.logical_parent()), name(b.logical_parent()))
    fonts.log.push("parents \{parents.0} \{parents.1}")
  }
  fonts.log.clear()
  on_change(a, record)
  on_change(b, record)
  on_change(control, record)
  control.set_value(content, Element(b))
  fonts.assert_log([
    "c 30 -> 12", "parents nothing panel", "b 20 -> 12", "parents nothing nothing",
    "b 12 -> 30", "parents nothing control", "control Content", "parents nothing control",
  ])
}

///|
test "the content comes from children that a walk goes over" {
  let { panel, b, fonts, .. } as fixture = Items::new()
  let (new_control, content) = fixture.register_content()
  let control = new_control("control")
  on_change(b, () => control.set_value(content, Element(b)))
  assert_eq(failure(() => panel.set_value(fonts.size, 40.0)), is_walked)
  assert_eq(control.get_value(content), Element(b))
  assert_eq(b.logical_parent(), Some(panel))
  assert_eq(control.logical_children(), [])
}

///|
test "the content changes during a walk over the children of the control" {
  let { a: parented, b: e, c, panel, fonts, .. } as fixture = Items::new()
  let (new_control, content) = fixture.register_content()
  let size = fonts.size
  // There is old content.
  let control = new_control("control")
  control.set_value(content, Element(c))
  let new = fonts.element("new")
  on_change(c, () => control.set_value(content, Element(new)))
  assert_eq(failure(() => control.set_value(size, 40.0)), is_walked)
  assert_eq(control.get_value(content), Element(new))
  assert_children(control, [c])
  assert_eq(new.logical_parent(), None)
  // There is old content, but another control has it.
  let control1 = new_control("control1")
  let control2 = new_control("control2")
  panel.remove_logical_child(e)
  control1.add_logical_child(e)
  let old = fonts.element("old")
  control1.set_value(content, Element(old))
  control2.set_value(content, Element(old))
  let next = Ref(new)
  on_change(e, () => control1.set_value(content, Element(next.val)))
  assert_eq(failure(() => control1.set_value(size, 40.0)), is_walked)
  assert_eq(control1.get_value(content), Element(new))
  assert_children(control1, [e])
  assert_children(control2, [old])
  assert_eq(new.logical_parent(), None)
  // There is no old content, so only the last step fails.
  control1.clear_value(content)
  next.val = parented
  assert_eq(failure(() => control1.set_value(size, 50.0)), is_walked)
  assert_eq(control1.get_value(content), Element(parented))
  assert_children(control1, [e])
  assert_eq(parented.logical_parent(), None)
}

///|
test "a handler sets the content while it changes" {
  let { c: a, fonts, .. } as fixture = Items::new()
  let (new_control, content) = fixture.register_content()
  let control = new_control("control")
  guard! ["b", "d"].map(name => fonts.element(name)) is [b, d]
  control.set_value(content, Element(a))
  on_first_change(a, () => control.set_value(content, Element(d)))
  control.set_value(content, Element(b))
  assert_eq(control.get_value(content), Element(d))
  // As in WPF, the first change goes on.
  assert_children(control, [d, b])
}

///|
test "the content is a logical child already" {
  let { c, fonts, .. } as fixture = Items::new()
  let (new_control, content) = fixture.register_content()
  let control = new_control("control")
  control.add_logical_child(c)
  fonts.log.clear()
  let parents = []
  on_change(c, () => parents.push(c.logical_parent()))
  control.set_value(content, Element(c))
  fonts.assert_log(["c 30 -> 12", "c 12 -> 30", "control Content"])
  assert_eq(parents, [None, Some(control)])
  assert_children(control, [c])
}
