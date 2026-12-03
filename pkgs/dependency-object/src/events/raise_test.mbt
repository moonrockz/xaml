// Routes, and which handlers run on them.

///|
test "the routes of the strategies" {
  let tree = Tree::new()
  let cases : Array[(@events.RoutingStrategy, _, _)] = [
    (Bubble, tree.button, ["button", "panel", "window"]),
    (Tunnel, tree.button, ["window", "panel", "button"]),
    (Direct, tree.panel, ["panel"]),
  ]
  for i, entry in cases {
    let (strategy, sender, expected) = entry
    let event = tree.ui.event("Event\{i}", strategy, tree.ui.ui_element)
    tree.listen_to_all(event)
    @events.raise_event(sender, @events.RoutedEventArgs::new((), event~))
    assert_eq(tree.take_log(), expected)
  }
}

///|
test "a tunnel event keeps the order on each element" {
  let tree = Tree::new()
  let preview = tree.ui.event("PreviewClick", Tunnel, tree.ui.button_base)
  ignore(tree.listen(tree.panel, preview, label="P1"))
  for label in ["T1", "T2"] {
    ignore(tree.listen(tree.window, preview, label~))
  }
  ignore(tree.listen(tree.panel, preview, label="P2"))
  @events.raise_event(
    tree.button,
    @events.RoutedEventArgs::new((), event=preview),
  )
  assert_eq(tree.take_log(), ["T1 window", "T2 window", "P1 panel", "P2 panel"])
}

///|
test "handlers that change during a raise" {
  let tree = Tree::new()
  let token = Ref(None)
  let first = Ref(true)
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => {
      guard first.val && token.val is Some(token) else { return }
      first.val = false
      assert_true(@events.remove_handler(tree.panel, token))
      ignore(tree.listen(tree.panel, tree.ui.click, label="new"))
    }),
  )
  token.val = Some(tree.listen(tree.panel, tree.ui.click, label="old"))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "old panel"])
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "new panel"])
}

///|
test "an element that moves during a raise" {
  let tree = Tree::new()
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => {
      tree.window.remove_logical_child(tree.panel)
    }),
  )
  ignore(tree.listen(tree.window, tree.ui.click))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "window"])
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button"])
}

///|
test "handled events" {
  let tree = Tree::new()
  ignore(
    tree.listen(tree.button, tree.ui.click, then=args => args.set_handled(true)),
  )
  ignore(tree.listen(tree.panel, tree.ui.click))
  ignore(tree.listen(tree.window, tree.ui.click, handled_events_too=true))
  let args = tree.click()
  assert_eq(tree.take_log(), ["button", "window"])
  assert_true(args.handled())
}

///|
/// A chain of `count` elements, from the root to the deepest.
fn Ui::chain(
  self : Ui,
  count : Int32,
) -> (@dependency.DependencyObject, @dependency.DependencyObject) raise {
  let root = self.new_object(self.panel)
  let mut last = root
  for _ in 1..<count {
    let next = self.new_object(self.panel)
    last.add_logical_child(next)
    last = next
  }
  (root, last)
}

///|
let tree_loop : String = "Potential cycle in tree found while building the event route."

///|
test "the longest route" {
  let ui = Ui::new()
  let (root, last) = ui.chain(4097)
  let preview = ui.event("PreviewClick", Tunnel, ui.button_base)
  let log = []
  for event in [ui.click, preview] {
    for label, element in { "root": root, "last": last } {
      ignore(@events.add_handler(element, event, (_, _) => log.push(label)))
    }
    @events.raise_event(last, @events.RoutedEventArgs::new((), event~))
  }
  assert_eq(log, ["last", "root", "root", "last"])
  // One more element is too many for both.
  let below = ui.new_object(ui.panel)
  last.add_logical_child(below)
  for event in [ui.click, preview] {
    let args = @events.RoutedEventArgs::new((), event~)
    assert_eq(failure(() => @events.raise_event(below, args)), tree_loop)
    assert_true(args.source() is Some(Object(source)) && source == below)
    assert_true(
      args.original_source() is Some(Object(source)) && source == below,
    )
  }
  assert_eq(log.length(), 4)
}

///|
test "a tree with a loop" {
  let tree = Tree::new()
  tree.listen_to_all(tree.ui.click)
  ignore(failure(() => tree.button.add_logical_child(tree.window)))
  let args = @events.RoutedEventArgs::new(
    (),
    event=tree.ui.click,
    source=Object(tree.window),
  )
  assert_eq(failure(() => @events.raise_event(tree.button, args)), tree_loop)
  assert_eq(tree.sources(args.routing()), "button/window")
  assert_eq(tree.take_log(), [])
  tree.button.remove_logical_child(tree.window)
  @events.raise_event(tree.button, args)
  assert_eq(tree.take_log(), ["button", "panel", "window"])
}

///|
test "a handler that fails" {
  let tree = Tree::new()
  let fails = Ref(true)
  ignore(
    tree.listen(tree.panel, tree.ui.click, then=args => {
      args.set_source(Some(Object(tree.panel)))
      args.set_handled(true)
      if fails.val {
        raise Failed("panel")
      }
    }),
  )
  let args = @events.RoutedEventArgs::new((), event=tree.ui.click)
  ignore(tree.listen(tree.window, tree.ui.click, handled_events_too=true))
  assert_true(fails_with("panel", () => @events.raise_event(tree.button, args)))
  assert_eq(tree.take_log(), ["panel"])
  assert_eq(tree.sources(args.routing()), "panel/button")
  assert_true(args.handled())
  // The arguments can be raised again.
  fails.val = false
  args.set_handled(false)
  let seen = tree.record_sources()
  @events.raise_event(tree.button, args)
  assert_eq(seen, ["button/button"])
  assert_eq(tree.sources(args.routing()), "button/button")
}

///|
test "a sender of another registry" {
  let first = Tree::new()
  let second = Tree::new()
  first.listen_to_all(first.ui.click)
  let args = @events.RoutedEventArgs::new(
    (),
    event=second.ui.click,
    source=Object(second.window),
  )
  let message = failure(() => @events.raise_event(first.button, args))
  assert_eq(
    message,
    "`ButtonBase.Click` of \{second.ui.registry.id()} cannot be used on a `Button` object of \{first.ui.registry.id()}",
  )
  assert_eq(second.sources(args.routing()), "window/window")
  assert_eq(first.take_log(), [])
}

///|
test "a preview event and its bubble event" {
  let tree = Tree::new()
  let preview = tree.ui.event("PreviewTap", Tunnel, tree.ui.ui_element)
  let tap = tree.ui.event("Tap", Bubble, tree.ui.ui_element)
  let handles = Ref(false)
  ignore(
    tree.listen(tree.window, preview, label="preview", then=args => {
      args.set_handled(handles.val)
    }),
  )
  tree.listen_to_all(tap)
  ignore(
    tree.listen(
      tree.button,
      tap,
      label="also handled",
      handled_events_too=true,
      then=args => assert_eq(args.handled(), handles.val),
    ),
  )
  let raise_both = () => {
    let args = @events.RoutedEventArgs::new((), event=preview)
    @events.raise_event(tree.button, args)
    args.set_event(tap)
    @events.raise_event(tree.button, args)
  }
  raise_both()
  assert_eq(tree.take_log(), [
    "preview window", "button", "also handled button", "panel", "window",
  ])
  handles.val = true
  raise_both()
  assert_eq(tree.take_log(), ["preview window", "also handled button"])
}
