// Handlers of elements.

///|
test "a handler that is added twice" {
  let tree = Tree::new()
  let log = []
  let add = () => {
    @events.add_handler(tree.button, tree.ui.click, (_, _) => log.push("ran"))
  }
  let first = add()
  let second = add()
  ignore(tree.click())
  assert_eq(log, ["ran", "ran"])
  log.clear()
  assert_true(@events.remove_handler(tree.button, first))
  ignore(tree.click())
  assert_eq(log, ["ran"])
  assert_false(@events.remove_handler(tree.button, first))
  // The token of another element.
  assert_false(@events.remove_handler(tree.panel, second))
  assert_true(@events.remove_handler(tree.button, second))
  assert_false(@events.remove_handler(tree.button, second))
  ignore(tree.click())
  assert_eq(log, ["ran"])
}

///|
test "all handlers of an element are released" {
  let tree = Tree::new()
  let pressed = tree.ui.event("Pressed", Bubble, tree.ui.button_base)
  let token = tree.listen(tree.button, tree.ui.click, then=_ => {
    @events.release_handlers(tree.button)
  })
  ignore(tree.listen(tree.button, tree.ui.click, label="second"))
  ignore(tree.listen(tree.button, pressed))
  ignore(tree.listen(tree.panel, tree.ui.click))
  // The raise that runs goes on with the handlers that it has.
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "second button", "panel"])
  ignore(tree.click())
  @events.raise_event(
    tree.button,
    @events.RoutedEventArgs::new((), event=pressed),
  )
  assert_eq(tree.take_log(), ["panel"])
  assert_false(@events.remove_handler(tree.button, token))
  @events.release_handlers(tree.button)
  ignore(tree.listen(tree.button, tree.ui.click))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button", "panel"])
}

///|
test "an event of a type that has nothing to do with the element" {
  let tree = Tree::new()
  ignore(
    @events.add_handler(tree.panel, tree.ui.click, (sender, args) => {
      tree.log.push("\{tree.name(sender)} \{tree.sources(args.routing())}")
    }),
  )
  ignore(tree.click())
  assert_eq(tree.take_log(), ["panel button/button"])
}

///|
test "only elements have events" {
  let ui = Ui::new()
  let brush = ui.new_object(
    @dependency.register_owner_type("Brush", registry=ui.registry),
  )
  let message = "`ButtonBase.Click` cannot be used on a `Brush` object, because `Brush` is not an element type"
  assert_eq(
    failure(() => @events.add_handler(brush, ui.click, (_, _) => ())),
    message,
  )
  let args = @events.RoutedEventArgs::new((), event=ui.click)
  assert_eq(failure(() => @events.raise_event(brush, args)), message)
  assert_true(args.source() is None)
  assert_false(@events.remove_handler(brush, @dependency.HandlerToken::new()))
}

///|
test "an event of another registry" {
  let first = Tree::new()
  let second = Ui::new()
  let add = [
    () => @events.add_handler(first.button, second.click, (_, _) => fail("ran")),
    () => {
      @events.add_routing_handler(first.button, second.click.info(), (_, _) => {
        fail("ran")
      })
    },
  ]
  for add in add {
    assert_eq(
      failure(() => add()),
      "`ButtonBase.Click` of \{second.registry.id()} cannot be used on a `Button` object of \{first.ui.registry.id()}",
    )
  }
  ignore(first.click())
}

///|
test "one handler for events with other data" {
  let tree = Tree::new()
  let info_key : @dependency.ValueKey[String] = @dependency.ValueKey::new(
    "KeyInfo",
  )
  let key_press = @events.register_routed_event(
    "KeyPress",
    Bubble,
    tree.ui.ui_element,
    info_key,
    registry=tree.ui.registry,
  )
  let callback = (
    sender : @dependency.DependencyObject,
    args : @events.RoutingArgs,
  ) => {
    assert_true(sender == tree.panel && !args.handled())
    guard args.event() is Some(event) else { fail("no event") }
    tree.log.push("\{event} \{tree.sources(args)}")
    args.set_source(Some(Object(sender)))
    args.set_handled(true)
  }
  let tokens = [tree.ui.click.info(), key_press.info()].map(event => {
    @events.add_routing_handler(tree.panel, event, callback)
  })
  ignore(tree.listen(tree.window, tree.ui.click))
  ignore(tree.listen(tree.window, key_press))
  let args = tree.click()
  assert_true(args.handled())
  @events.raise_event(
    tree.button,
    @events.RoutedEventArgs::new("Enter", event=key_press),
  )
  assert_eq(tree.take_log(), [
    "ButtonBase.Click button/button", "UIElement.KeyPress button/button",
  ])
  assert_true(@events.remove_handler(tree.panel, tokens[0]))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["window"])
}

///|
test "the order of both kinds of handlers" {
  let tree = Tree::new()
  ignore(tree.listen(tree.button, tree.ui.click, label="1"))
  ignore(
    @events.add_routing_handler(tree.button, tree.ui.click.info(), (_, _) => {
      tree.log.push("2")
    }),
  )
  ignore(tree.listen(tree.button, tree.ui.click, label="3"))
  ignore(tree.click())
  assert_eq(tree.take_log(), ["1 button", "2", "3 button"])
}
