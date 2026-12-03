// Handlers of types.

///|
/// Register a class handler that records `label` and the element, and then calls `then`.
fn Tree::listen_on_class(
  self : Tree,
  owner : @dependency.OwnerType,
  label : String,
  handled_events_too? : Bool,
  then~ : (@events.RoutedEventArgs[Unit]) -> Unit raise = _ => (),
) -> Unit raise {
  @events.register_class_handler(
    owner,
    self.ui.click,
    (sender, args) => {
      self.log.push("\{label} \{self.name(sender)}")
      then(args)
    },
    handled_events_too?,
    registry=self.ui.registry,
  )
}

///|
test "a class handler runs for elements of derived types" {
  let tree = Tree::new()
  tree.listen_on_class(tree.ui.ui_element, "class")
  tree.listen_on_class(tree.ui.button_base, "base")
  ignore(tree.click())
  assert_eq(tree.take_log(), [
    "base button", "class button", "class panel", "class window",
  ])
}

///|
test "the order of the handlers on one element" {
  let tree = Tree::new()
  let { ui, button, .. } = tree
  ignore(tree.listen(button, ui.click, label="I1"))
  tree.listen_on_class(ui.button_base, "C3")
  tree.listen_on_class(ui.button, "C1")
  tree.listen_on_class(ui.button, "C2")
  ignore(tree.listen(button, ui.click, label="I2"))
  ignore(tree.click())
  let expected = [
    "C1 button", "C2 button", "C3 button", "I1 button", "I2 button",
  ]
  assert_eq(tree.take_log(), expected)
}

///|
test "a tunnel event keeps the order of class handlers" {
  let tree = Tree::new()
  let preview = tree.ui.event("PreviewClick", Tunnel, tree.ui.button_base)
  for label, owner in { "C1": tree.ui.panel, "C2": tree.ui.ui_element } {
    @events.register_class_handler(
      owner,
      preview,
      (sender, _) => tree.log.push("\{label} \{tree.name(sender)}"),
      registry=tree.ui.registry,
    )
  }
  tree.listen_to_all(preview)
  @events.raise_event(
    tree.button,
    @events.RoutedEventArgs::new((), event=preview),
  )
  assert_eq(tree.take_log(), [
    "C1 window", "C2 window", "window", "C1 panel", "C2 panel", "panel", "C2 button",
    "button",
  ])
}

///|
test "a class handler handles an event" {
  let tree = Tree::new()
  tree.listen_on_class(tree.ui.button, "class", then=args => {
    args.set_handled(true)
  })
  tree.listen_on_class(tree.ui.button_base, "skipped")
  tree.listen_on_class(tree.ui.ui_element, "too", handled_events_too=true)
  ignore(tree.listen(tree.button, tree.ui.click))
  ignore(tree.click())
  assert_eq(tree.take_log(), [
    "class button", "too button", "too panel", "too window",
  ])
}

///|
test "a class handler that is registered during a raise" {
  let tree = Tree::new()
  let first = Ref(true)
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => {
      if first.val {
        first.val = false
        tree.listen_on_class(tree.ui.ui_element, "late")
      }
    }),
  )
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button"])
  ignore(tree.click())
  assert_eq(tree.take_log(), [
    "late button", "button", "late panel", "late window",
  ])
}

///|
test "a class handler for events with other data" {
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
  for event in [tree.ui.click.info(), key_press.info()] {
    @events.register_class_routing_handler(
      tree.ui.ui_element,
      event,
      (sender, args) => {
        tree.log.push("class \{tree.name(sender)}")
        if sender == tree.panel {
          args.set_source(Some(Object(sender)))
        }
      },
      registry=tree.ui.registry,
    )
  }
  ignore(
    tree.listen(tree.window, key_press, then=args => {
      assert_eq(tree.sources(args.routing()), "panel/button")
      assert_eq(args.data, "Enter")
    }),
  )
  let args = @events.RoutedEventArgs::new("Enter", event=key_press)
  @events.raise_event(tree.button, args)
  assert_eq(tree.take_log(), [
    "class button", "class panel", "class window", "window",
  ])
  assert_eq(tree.sources(args.routing()), "button/button")
  ignore(tree.click())
  assert_eq(tree.take_log(), ["class button", "class panel", "class window"])
}

///|
test "the class handlers of a registry are released" {
  let tree = Tree::new()
  tree.listen_on_class(tree.ui.button, "class", then=_ => {
    @events.release_class_handlers(tree.ui.registry)
  })
  tree.listen_on_class(tree.ui.ui_element, "base")
  ignore(tree.listen(tree.button, tree.ui.click))
  // The raise that runs goes on with the handlers that it has.
  ignore(tree.click())
  assert_eq(tree.take_log(), [
    "class button", "base button", "button", "base panel", "base window",
  ])
  ignore(tree.click())
  assert_eq(tree.take_log(), ["button"])
  tree.listen_on_class(tree.ui.button, "new")
  ignore(tree.click())
  assert_eq(tree.take_log(), ["new button", "button"])
  @events.release_class_handlers(@dependency.PropertyRegistry::new())
}

///|
test "the class handlers of the default registry stay" {
  let button = @dependency.register_owner_type("ClassTest.Button", element=true)
  let click = @events.register_routed_event(
    "Click",
    Bubble,
    button,
    @dependency.unit_key,
  )
  let runs = Ref(0)
  @events.register_class_handler(button, click, (_, _) => runs.val += 1)
  inspect(
    failure(() => {
      @events.release_class_handlers(@dependency.PropertyRegistry::default())
    }),
    content="the class handlers of the default registry cannot be released",
  )
  @events.raise_event(
    @dependency.DependencyObject::new(button),
    @events.RoutedEventArgs::new((), event=click),
  )
  assert_eq(runs.val, 1)
}

///|
test "only element types have class handlers" {
  let tree = Tree::new()
  let brush = @dependency.register_owner_type(
    "Brush",
    registry=tree.ui.registry,
  )
  inspect(
    failure(() => tree.listen_on_class(brush, "class")),
    content="`Brush` cannot have class handlers, because it is not an element type",
  )
}

///|
test "class handlers of another registry" {
  let first = Tree::new()
  let second = Tree::new()
  let registries = [first.ui.registry, second.ui.registry]
  let register = (
    owner : @dependency.OwnerType,
    event : @events.RoutedEvent[Unit],
    registry : Int32,
  ) => {
    let message = failure(() => {
      @events.register_class_handler(
        owner,
        event,
        (_, _) => fail("ran"),
        registry=registries[registry],
      )
    })
    assert_true(message.contains("`Button`"))
    assert_true(message.contains("`ButtonBase.Click`"))
  }
  for registry in 0..<2 {
    register(first.ui.button, second.ui.click, registry)
  }
  register(first.ui.button, first.ui.click, 1)
  ignore(first.click())
  ignore(second.click())
}
