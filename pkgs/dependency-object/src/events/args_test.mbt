// The arguments of a raise and their sources.

///|
let no_event : String = "the arguments have no routed event"

///|
test "arguments without an event" {
  let tree = Tree::new()
  tree.listen_to_all(tree.ui.click)
  let args = @events.RoutedEventArgs::new(())
  assert_true(args.event() is None)
  assert_eq(failure(() => @events.raise_event(tree.button, args)), no_event)
  assert_eq(failure(() => args.set_handled(true)), no_event)
  assert_eq(failure(() => args.set_source(Some(Object(tree.button)))), no_event)
  assert_false(args.handled())
  assert_eq(tree.sources(args.routing()), "none/none")
  assert_eq(tree.take_log(), [])
  args.set_event(tree.ui.click)
  assert_eq(args.event(), Some(tree.ui.click.info()))
  @events.raise_event(tree.button, args)
  assert_eq(tree.take_log(), ["button", "panel", "window"])
}

///|
test "a handler takes back that an event is handled" {
  let tree = Tree::new()
  ignore(
    tree.listen(tree.button, tree.ui.click, then=args => {
      assert_false(args.handled())
      args.set_handled(true)
    }),
  )
  ignore(
    tree.listen(tree.button, tree.ui.click, handled_events_too=true, then=args => {
      assert_true(args.handled())
      args.set_handled(false)
    }),
  )
  ignore(tree.listen(tree.panel, tree.ui.click))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "button", "panel"])
}

///|
test "a handler gives the arguments another event" {
  let tree = Tree::new()
  tree.listen_to_all(tree.ui.click)
  let pressed = tree.ui.event("Pressed", Bubble, tree.ui.button_base)
  ignore(
    tree.listen(tree.button, tree.ui.click, then=args => args.set_event(pressed)),
  )
  ignore(
    tree.listen(tree.window, tree.ui.click, then=args => {
      assert_eq(args.event(), Some(pressed.info()))
    }),
  )
  let args = tree.click()
  assert_eq(tree.take_log(), ["button", "button", "panel", "window", "window"])
  assert_eq(args.event(), Some(pressed.info()))
}

///|
test "the events of arguments have one data key" {
  // Two keys can stand for one type, and the handlers of the event read the data with its key.
  let tree = Tree::new()
  let other_key : @dependency.ValueKey[Unit] = @dependency.ValueKey::new(
    "OtherUnit",
  )
  let other = @events.register_routed_event(
    "Other",
    Bubble,
    tree.ui.button,
    other_key,
    registry=tree.ui.registry,
  )
  let message = "`ButtonBase.Click` has `Unit` data, not `OtherUnit` data"
  ignore(
    tree.listen(tree.button, tree.ui.click, then=args => {
      assert_eq(failure(() => args.set_event(other)), message)
    }),
  )
  ignore(tree.listen(tree.panel, tree.ui.click))
  let args = tree.click()
  assert_eq(args.event(), Some(tree.ui.click.info()))
  assert_eq(tree.take_log(), ["button", "panel"])
  let unused = @events.RoutedEventArgs::new(())
  unused.set_event(other)
  assert_eq(unused.event(), Some(other.info()))
}

///|
test "handlers get the data" {
  let tree = Tree::new()
  let info_key : @dependency.ValueKey[Ref[Int32]] = @dependency.ValueKey::by_identity(
    "KeyInfo",
  )
  let key_press = @events.register_routed_event(
    "KeyPress",
    Bubble,
    tree.ui.ui_element,
    info_key,
    registry=tree.ui.registry,
  )
  let seen = []
  for element in [tree.button, tree.window] {
    ignore(
      tree.listen(element, key_press, then=args => {
        seen.push(args.data.val)
        args.data.val += 1
      }),
    )
  }
  let args = @events.RoutedEventArgs::new(Ref(13), event=key_press)
  @events.raise_event(tree.button, args)
  assert_eq(seen, [13, 14])
  assert_eq(args.data.val, 15)
}

///|
/// Add handlers to all three elements that record both sources.
fn Tree::record_sources(self : Tree) -> Array[String] raise {
  let seen = []
  for element in [self.button, self.panel, self.window] {
    ignore(
      self.listen(element, self.ui.click, then=args => {
        seen.push(self.sources(args.routing()))
      }),
    )
  }
  seen
}

///|
test "the sender is the source" {
  let tree = Tree::new()
  let seen = tree.record_sources()
  let args = tree.click()
  assert_eq(seen, ["button/button", "button/button", "button/button"])
  assert_eq(tree.sources(args.routing()), "button/button")
}

///|
test "arguments with a source" {
  let tree = Tree::new()
  let seen = tree.record_sources()
  let other = tree.ui.new_object(tree.ui.panel)
  for source in [tree.window, other] {
    let args = @events.RoutedEventArgs::new(
      (),
      event=tree.ui.click,
      source=Object(source),
    )
    @events.raise_event(tree.button, args)
    let name = tree.name(source)
    assert_eq(seen, Array::make(3, "button/\{name}"))
    assert_eq(tree.sources(args.routing()), "\{name}/\{name}")
    seen.clear()
  }
}

///|
test "a cleared source" {
  let tree = Tree::new()
  let args = @events.RoutedEventArgs::new(
    (),
    event=tree.ui.click,
    source=Object(tree.window),
  )
  args.set_source(None)
  assert_eq(tree.sources(args.routing()), "none/window")
  args.set_source(Some(Object(tree.panel)))
  assert_eq(tree.sources(args.routing()), "panel/window")
}

///|
test "a source that is no element" {
  let tree = Tree::new()
  let brush = @dependency.register_owner_type(
    "Brush",
    registry=tree.ui.registry,
  )
  let args = @events.RoutedEventArgs::new((), event=tree.ui.click)
  args.set_source(Some(Object(tree.ui.new_object(brush))))
  assert_eq(tree.sources(args.routing()), "Brush/Brush")
}

///|
test "a source that is no dependency object" {
  let tree = Tree::new()
  let seen = tree.record_sources()
  let args = @events.RoutedEventArgs::new(
    (),
    event=tree.ui.click,
    source=Value(@dependency.string_key.wrap("mouse")),
  )
  @events.raise_event(tree.button, args)
  assert_eq(seen, ["button/mouse", "button/mouse", "button/mouse"])
  assert_eq(tree.sources(args.routing()), "mouse/mouse")
}

///|
test "a handler changes the source" {
  let tree = Tree::new()
  ignore(
    tree.listen(tree.panel, tree.ui.click, then=args => {
      args.set_source(Some(Object(tree.panel)))
    }),
  )
  let seen = tree.record_sources()
  let args = tree.click()
  assert_eq(seen, ["button/button", "panel/button", "panel/button"])
  assert_eq(tree.sources(args.routing()), "button/button")
}

///|
test "a handler raises its arguments again" {
  let tree = Tree::new()
  let seen = []
  ignore(
    tree.listen(tree.panel, tree.ui.click, then=args => {
      @events.raise_event(tree.window, args)
      seen.push(tree.sources(args.routing()))
      assert_true(args.handled())
    }),
  )
  ignore(
    tree.listen(tree.window, tree.ui.click, then=args => {
      seen.push(tree.sources(args.routing()))
      args.set_handled(true)
    }),
  )
  ignore(tree.click())
  assert_eq(tree.take_log(), ["panel", "window"])
  assert_eq(seen, ["window/button", "button/button"])
}

///|
test "a raise in a handler fails" {
  let tree = Tree::new()
  let seen = []
  let fails = Ref(true)
  ignore(
    tree.listen(tree.panel, tree.ui.click, then=args => {
      assert_true(
        fails_with("window", () => @events.raise_event(tree.window, args)),
      )
    }),
  )
  ignore(
    tree.listen(tree.window, tree.ui.click, then=args => {
      seen.push(tree.sources(args.routing()))
      if fails.val {
        fails.val = false
        raise Failed("window")
      }
    }),
  )
  let args = tree.click()
  assert_eq(tree.take_log(), ["panel", "window", "window"])
  assert_eq(seen, ["window/button", "window/button"])
  assert_eq(tree.sources(args.routing()), "button/button")
}
