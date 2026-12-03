///|
test "a registered event" {
  let ui = Ui::new()
  let click = ui.click.info()
  assert_eq(click.name(), "Click")
  assert_eq(click.strategy(), Bubble)
  assert_eq(click.owner_type(), ui.button_base)
  assert_eq(click.registry_id(), ui.registry.id())
  assert_eq(click.args_key_id(), @dependency.unit_key.id())
  inspect(click, content="ButtonBase.Click")
  debug_inspect(click, content="ButtonBase.Click")
}

///|
test "events without a registry are in the default registry" {
  let button = @dependency.register_owner_type(
    "DefaultRegistry.Button",
    element=true,
  )
  let click = @events.register_routed_event(
    "Click",
    Bubble,
    button,
    @dependency.unit_key,
  )
  assert_eq(@events.lookup_routed_event(button, "Click"), Some(click.info()))
  assert_eq(
    click.info().registry_id(),
    @dependency.PropertyRegistry::default().id(),
  )
}

///|
test "an isolated registry shares no events with the default registry" {
  let name = "Isolated.ButtonBase"
  let registry = @dependency.PropertyRegistry::new()
  let isolated = @dependency.register_owner_type(name, registry~)
  ignore(
    @events.register_routed_event(
      "Click",
      Bubble,
      isolated,
      @dependency.unit_key,
      registry~,
    ),
  )
  let button_base = @dependency.register_owner_type(name)
  assert_eq(@events.lookup_routed_event(button_base, "Click"), None)
}

///|
test "an isolated registry must be given" {
  let ui = Ui::new()
  let messages = [
    failure(() => {
      @events.register_routed_event(
        "Tap",
        Bubble,
        ui.button_base,
        @dependency.unit_key,
      )
    }),
    failure(() => @events.lookup_routed_event(ui.button_base, "Click")),
    failure(() => ui.click.add_owner(ui.button_base)),
  ]
  for message in messages {
    assert_true(message.contains("`ButtonBase`"))
    assert_true(message.contains("registry~"))
  }
  assert_eq(
    @events.lookup_routed_event(ui.button_base, "Tap", registry=ui.registry),
    None,
  )
}

///|
test "two registries with the same names have different events" {
  let first = Ui::new()
  let second = Ui::new()
  assert_not_eq(first.click.info(), second.click.info())
  assert_eq(first.find_click(first.button), Some(first.click.info()))
  assert_eq(second.find_click(second.button), Some(second.click.info()))
  let by_event = Map([
    (first.click.info(), "first"),
    (second.click.info(), "second"),
  ])
  assert_eq(by_event.get(second.click.info()), Some("second"))
}

///|
test "an event name is unique on its owner type" {
  let ui = Ui::new()
  inspect(
    failure(() => ui.event("Click", Tunnel, ui.button_base)),
    content="the event `ButtonBase.Click` is registered already",
  )
  assert_eq(ui.find_click(ui.button_base), Some(ui.click.info()))
  inspect(
    failure(() => ui.event("", Bubble, ui.button_base)),
    content="an event of `ButtonBase` needs a name",
  )
  let other = ui.event("Click", Bubble, ui.panel)
  assert_not_eq(other.info(), ui.click.info())
  // A property can have the name of an event.
  ignore(
    @dependency.register(
      "Click",
      ui.button_base,
      @dependency.bool_key,
      default_value=false,
      registry=ui.registry,
    ),
  )
}

///|
test "an event is found on the types that derive from its owner" {
  let ui = Ui::new()
  let pressed = ui.event("Pressed", Direct, ui.button)
  assert_eq(ui.find_click(ui.button), Some(ui.click.info()))
  assert_eq(ui.find_click(ui.ui_element), None)
  let find_pressed = owner => {
    @events.lookup_routed_event(owner, "Pressed", registry=ui.registry)
  }
  assert_eq(find_pressed(ui.button), Some(pressed.info()))
  assert_eq(find_pressed(ui.button_base), None)
}

///|
test "the data key gives the type of an event back" {
  let ui = Ui::new()
  let info_key : @dependency.ValueKey[Int32] = @dependency.ValueKey::new(
    "ClickInfo",
  )
  let click = @events.register_routed_event(
    "Click",
    Bubble,
    ui.button,
    info_key,
    registry=ui.registry,
  )
  guard ui.find_click(ui.button) is Some(derived) &&
    ui.find_click(ui.button_base) is Some(base) else {
    fail("no event")
  }
  assert_eq(derived.typed(info_key).info(), click.info())
  assert_eq(base.typed(@dependency.unit_key).info(), ui.click.info())
  inspect(
    failure(() => derived.typed(@dependency.unit_key)),
    content="`Button.Click` has `ClickInfo` data, not `Unit` data",
  )
  inspect(
    failure(() => base.typed(info_key)),
    content="`ButtonBase.Click` has `Unit` data, not `ClickInfo` data",
  )
}

///|
test "an added owner has the same event" {
  let ui = Ui::new()
  for _ in 0..<2 {
    let added = ui.click.add_owner(ui.panel, registry=ui.registry)
    assert_eq(added.info(), ui.click.info())
    assert_eq(ui.find_click(ui.panel), Some(ui.click.info()))
  }
  assert_eq(ui.click.info().owner_type(), ui.button_base)
  inspect(
    failure(() => ui.event("Click", Bubble, ui.panel)),
    content="the event `Panel.Click` is registered already",
  )
}

///|
test "the first event of a name on an owner type stays the one that is found" {
  let ui = Ui::new()
  let own = ui.event("Click", Bubble, ui.panel)
  let added = ui.click.add_owner(ui.panel, registry=ui.registry)
  assert_eq(added.info(), ui.click.info())
  assert_eq(ui.find_click(ui.panel), Some(own.info()))
}

///|
test "an owner type of another registry is rejected" {
  let first = Ui::new()
  let second = Ui::new()
  for registry in [first.registry, second.registry] {
    assert_eq(
      failure(() => second.click.add_owner(first.panel, registry~)),
      "`Panel`, `ButtonBase.Click` and `registry~` have to belong to one registry, but belong to \{first.registry.id()}, \{second.registry.id()} and \{registry.id()}",
    )
  }
  assert_eq(first.find_click(first.panel), None)
}
