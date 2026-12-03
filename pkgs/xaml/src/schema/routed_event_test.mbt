// Routed events as members, and the handlers that documents name.

///|
/// The key of events with the text of a key as their data.
let key_info_key : @dependency.ValueKey[String] = @dependency.ValueKey::new(
  "KeyInfo",
)

///|
/// Types with events, a table of handlers, and what the handlers record.
priv struct EventUi {
  ui : Ui
  click : @events.RoutedEvent[Unit]
  pressed : @events.RoutedEvent[Unit]
  key_press : @events.RoutedEvent[String]
  clean : @events.RoutedEvent[Unit]
  context : @schema.SchemaContext
  handlers : @schema.HandlerTable
  log : Array[String]
}

///|
/// `Click`, `Pressed` and `KeyPress` are events of `ButtonBase`, from which `Button` and `SpecialButton` derive. `handlers` are
/// the names of handlers without data in the table.
fn EventUi::new(
  handlers : Array[String],
  more~ : (Ui) -> Array[@schema.XamlTypeDefinition] raise = _ => [],
) -> EventUi raise {
  let ui = Ui::new()
  let registry = ui.registry
  let owner = (name : String, base : @dependency.OwnerType) => {
    @dependency.register_owner_type(name, base~, registry~)
  }
  let button_base = owner("ButtonBase", ui.element)
  let button = owner("CommandButton", button_base)
  let panel = owner("StackPanel", ui.element)
  let filter = @dependency.register_owner_type("AquariumFilter", registry~)
  let event = (name : String, owner : @dependency.OwnerType) => {
    @events.register_routed_event(
      name,
      Bubble,
      owner,
      @dependency.unit_key,
      registry~,
    )
  }
  let click = event("Click", button_base)
  let pressed = event("Pressed", button_base)
  let clean = event("Clean", filter)
  let key_press = @events.register_routed_event(
    "KeyPress",
    Bubble,
    button_base,
    key_info_key,
    registry~,
  )
  let content = @dependency.register(
    "Content",
    button,
    @dependency.string_key,
    default_value="",
    registry~,
  )
  let types = [
    ui_definition("UIElement").dependency_objects(ui.element),
    ui_definition("ButtonBase", base="UIElement")
    .dependency_objects(button_base)
    .add_routed_event_member("Click", click.info())
    .add_routed_event_member("Pressed", pressed.info())
    .add_routed_event_member("KeyPress", key_press.info()),
    object_definition("Button", button, registry, base="ButtonBase").add_dependency_member(
      "Content", content, @schema.string_conversion,
    ),
    object_definition(
      "SpecialButton",
      owner("SpecialButton", button),
      registry,
      base="Button",
    ),
    panel_definition("StackPanel", panel, registry).base_type(
      ui_type("UIElement"),
    ),
    ui_definition("AquariumFilter")
    .dependency_owner(filter)
    .add_routed_event_member("Clean", clean.info()),
  ]
  types.append(more(ui))
  let created = {
    ui,
    click,
    pressed,
    key_press,
    clean,
    context: context_of(types),
    handlers: @schema.HandlerTable::new(),
    log: [],
  }
  for name in handlers {
    created.handlers.add(name, @dependency.unit_key, created.recorder(name))
  }
  created
}

///|
/// A handler that records `label`, the type of the element that has it and that of the source.
fn[A] EventUi::recorder(
  self : EventUi,
  label : String,
) -> (@dependency.DependencyObject, @events.RoutedEventArgs[A]) -> Unit raise {
  (sender, args) => {
    guard args.source() is Some(Object(source)) else { fail("no source") }
    let from = if source == sender {
      ""
    } else {
      " from \{source.owner_type()}"
    }
    self.log.push("\{label} on \{sender.owner_type()}\{from}")
  }
}

///|
fn EventUi::settings(
  self : EventUi,
  root_object? : @nodes.XamlObject,
) -> @xaml.LoadSettings {
  @xaml.LoadSettings::new(
    root_object?,
    event_handlers=self.handlers.to_handle(),
  )
}

///|
fn EventUi::loaded(
  self : EventUi,
  text : String,
) -> @dependency.DependencyObject raise {
  loaded(text, self.context, settings=self.settings())
}

///|
/// Raise `event` on `element`, and give what the handlers record.
fn[A] EventUi::raise_on(
  self : EventUi,
  element : @dependency.DependencyObject,
  event : @events.RoutedEvent[A],
  data : A,
) -> String raise {
  self.log.clear()
  @events.raise_event(element, @events.RoutedEventArgs::new(data, event~))
  self.log.join(", ")
}

///|
/// What a click on `element` records.
fn EventUi::click_on(
  self : EventUi,
  element : @dependency.DependencyObject,
) -> String raise {
  self.raise_on(element, self.click, ())
}

///|
fn EventUi::nodes_of(
  self : EventUi,
  text : String,
) -> Array[@nodes.XamlNode] raise {
  @nodes.read_all(@reader.XamlTextReader::new(ui_document(text), self.context))
}

///|
/// The object that `nodes` describe.
fn EventUi::loaded_nodes(
  self : EventUi,
  nodes : Array[@nodes.XamlNode],
) -> @dependency.DependencyObject raise {
  let { root, .. } = @xaml.load(
    @nodes.NodeListReader::new(nodes),
    self.context,
    settings=self.settings(),
  )
  guard @schema.as_dependency_object(root) is Some(object) else {
    fail("no dependency object")
  }
  object
}

///|
/// `nodes` as text, without the namespaces of the first element.
fn EventUi::written(
  self : EventUi,
  nodes : Array[@nodes.XamlNode],
) -> String raise {
  let writer = @writer.XamlTextWriter::new(self.context)
  @nodes.transfer(@nodes.NodeListReader::new(nodes), writer)
  writer
  .text()
  .unwrap()
  .replace(old=" xmlns=\"urn:ui\"", new="")
  .replace(
    old=" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\"",
    new="",
  )
}

///|
/// The names of the members in `nodes`.
fn member_names(nodes : Array[@nodes.XamlNode]) -> Array[@nodes.XamlMemberName] {
  nodes.filter_map(node => {
    if node is StartMember(name) {
      Some(name)
    } else {
      None
    }
  })
}

///|
let click_of_base : @nodes.XamlMemberName = Member(
  owner=ui_type("ButtonBase"),
  name="Click",
)

///|
let attached_click_of_base : @nodes.XamlMemberName = Attached(
  owner=ui_type("ButtonBase"),
  name="Click",
)

///|
test "a routed event is a member and an attached member" {
  let ui = EventUi::new(["OnOk"], more=_ => {
    [
      ui_definition("Image").add_event_member("Tapped", adder=(_, _, _, _, _) => {
        ()
      }),
    ]
  })
  let button = type_in(ui.context, "Button")
  guard button.find_member("Click") is Some(event) &&
    ui.context.attached_member(ui_type("ButtonBase"), "Click") is Some(attached) else {
    fail("no member")
  }
  assert_eq(event.member_name(), click_of_base)
  assert_eq(attached.member_name(), attached_click_of_base)
  assert_true(event.is_event() && !event.is_attached())
  assert_true(attached.is_event() && attached.is_attached())
  let pairs = [(event, attached), (attached, event)]
  for pair in pairs {
    assert_eq(pair.0.routed_event, Some(ui.click.info()))
    assert_eq(
      pair.0.paired_event().map(found => found.member_name()),
      Some(pair.1.member_name()),
    )
    let object = @dependency.DependencyObject::new(
      ui.click.info().owner_type(),
      registry=ui.ui.registry,
    )
    guard pair.0.event_adder() is Some(add) else { fail("no adder") }
    add(
      button,
      @schema.dependency_object_key.wrap(button.name, object),
      [(Value(String("OnOk")), None)],
      None,
      Some(ui.handlers.to_handle()),
    )
    assert_eq(ui.click_on(object), "OnOk on ButtonBase")
  }
  guard type_in(ui.context, "Image").find_member("Tapped") is Some(tapped) &&
    button.find_member("Content") is Some(content) else {
    fail("no member")
  }
  assert_eq(tapped.routed_event, None)
  assert_eq(content.routed_event, None)
}

///|
test "a routed event takes the names of properties and attached properties" {
  let ui = Ui::new()
  let click = @events.register_routed_event(
    "Click",
    Bubble,
    ui.button,
    @dependency.unit_key,
    registry=ui.registry,
  )
  let with_event = () => {
    ui_definition("ButtonBase").add_routed_event_member("Click", click.info())
  }
  for
    definition in [
      with_event().add_member("Click"),
      with_event().add_attached_member("Click"),
    ] {
    let messages = conflicts_of([definition])
    assert_eq(messages.length(), 1)
    assert_true(
      messages[0].contains("ButtonBase") && messages[0].contains("Click"),
    )
  }
}

///|
test "handlers of a document" {
  let ui = EventUi::new(["OnOk", "OnAny"])
  let nodes = ui.nodes_of(
    "<StackPanel Button.Click='OnAny'><Button Click='OnOk'/></StackPanel>",
  )
  assert_eq(member_names(nodes).filter(name => !(name is Directive(..))), [
    attached_click_of_base,
    Member(owner=ui_type("StackPanel"), name="Children"),
    click_of_base,
  ])
  // The same nodes after writing and reading them.
  assert_eq(ui.nodes_of(ui.written(nodes)), nodes)
  let panel = ui.loaded_nodes(nodes)
  let button = panel.logical_children()[0]
  assert_eq(
    ui.click_on(button),
    "OnOk on CommandButton, OnAny on StackPanel from CommandButton",
  )
  assert_eq(ui.click_on(panel), "OnAny on StackPanel")
  // A handler of a document does not run for an event that is handled.
  let token = @events.add_handler(button, ui.click, (_, args) => {
    args.set_handled(true)
  })
  assert_eq(ui.click_on(button), "OnOk on CommandButton")
  assert_true(@events.remove_handler(button, token))
  @events.register_class_handler(
    button.owner_type(),
    ui.click,
    (_, args) => args.set_handled(true),
    registry=ui.ui.registry,
  )
  assert_eq(ui.click_on(button), "")
}

///|
test "an attached property before an event" {
  let registered = Ref(None)
  let ui = EventUi::new([], more=ui => {
    let owner = @dependency.register_owner_type("Tab", registry=ui.registry)
    let tap = @events.register_routed_event(
      "Tap",
      Bubble,
      ui.element,
      @dependency.unit_key,
      registry=ui.registry,
    )
    let tap_property = @dependency.register_attached(
      "Tap",
      owner,
      @dependency.int_key,
      default_value=0,
      registry=ui.registry,
    )
    registered.val = Some(tap_property)
    [
      ui_definition("TabBase").add_routed_event_member("Tap", tap.info()),
      ui_definition("Tab", base="TabBase")
      .dependency_owner(owner)
      .add_attached_dependency_member(
        "Tap", tap_property, @schema.int_conversion,
      ),
    ]
  })
  let panel = ui.loaded("<StackPanel Tab.Tap='1'/>")
  assert_eq(panel.get_value(registered.val.unwrap()), 1)
}

///|
test "events of other types" {
  let ui = EventUi::new(["OnFirst", "OnSecond", "OnClean"])
  assert_eq(
    ui.raise_on(
      ui.loaded("<Button AquariumFilter.Clean='OnClean'/>"),
      ui.clean,
      (),
    ),
    "OnClean on CommandButton",
  )
  let error = (text : String) => {
    // Reading has no diagnostic.
    ignore(ui.nodes_of(text))
    load_error(text, ui.context, settings=ui.settings())
  }
  for
    text, expected in {
      "<Button Click='OnFirst' Button.Click='OnSecond'/>": (
        "member set twice on one object at node 6 (start member {urn:ui}ButtonBase.Click)",
        "Button.Click='OnSecond'",
      ),
      "<Button Clean='OnClean'/>": (
        "unknown member Clean of {urn:ui}Button", "Clean='OnClean'",
      ),
      "<StackPanel Button.Tapped='OnFirst'/>": (
        "unknown attached member Tapped of {urn:ui}Button", "Button.Tapped='OnFirst'",
      ),
    } {
    let (message, place) = error(text)
    assert_true(message.contains(expected.0))
    assert_eq(place, expected.1)
  }
}

///|
test "an attached event of a derived type" {
  let ui = EventUi::new(["OnFirst", "OnSecond"])
  let nodes = ui.nodes_of("<Button SpecialButton.Click='OnFirst'/>")
  assert_true(member_names(nodes).contains(attached_click_of_base))
  let text = ui.written(nodes)
  inspect(text, content="<Button ButtonBase.Click=\"OnFirst\"/>")
  let again = ui.nodes_of(text)
  assert_true(member_names(again).contains(click_of_base))
  for stream in [nodes, again] {
    let button = ui.loaded_nodes(stream)
    assert_eq(ui.click_on(button), "OnFirst on CommandButton")
  }
  // Two members of one object, which no text has.
  let both = ui.nodes_of(
    "<Button Click='OnFirst' SpecialButton.Click='OnSecond'/>",
  )
  assert_eq(
    ui.click_on(ui.loaded_nodes(both)),
    "OnFirst on CommandButton, OnSecond on CommandButton",
  )
  let message = try ui.written(both) catch {
    @nodes.XamlWriteError::InvalidNode(message~, ..) => message
    error => raise error
  } noraise {
    text => fail("written as \{text}")
  }
  assert_true(
    message.contains("ButtonBase.Click") && message.contains("Button"),
  )
}

///|
test "events as property elements" {
  let ui = EventUi::new(["OnOk"])
  let attribute = ui.nodes_of("<Button Click='OnOk'/>")
  for
    text in [
      "<Button><Button.Click>OnOk</Button.Click></Button>", "<Button><Button.Click>  OnOk  </Button.Click></Button>",
    ] {
    assert_eq(ui.nodes_of(text), attribute)
    assert_eq(ui.click_on(ui.loaded(text)), "OnOk on CommandButton")
  }
}

///|
test "the name of a handler for events with different data" {
  let ui = EventUi::new(["OnInput"])
  ui.handlers.add("OnInput", key_info_key, (sender, args) => {
    ui.recorder("\{args.data} OnInput")(sender, args)
  })
  let button = ui.loaded(
    "<Button Click='OnInput' Pressed='OnInput' KeyPress='OnInput'/>",
  )
  assert_eq(ui.click_on(button), "OnInput on CommandButton")
  assert_eq(ui.raise_on(button, ui.pressed, ()), "OnInput on CommandButton")
  assert_eq(
    ui.raise_on(button, ui.key_press, "Enter"),
    "Enter OnInput on CommandButton",
  )
}

///|
test "a handler for events with any data" {
  let ui = EventUi::new([])
  let on_any : (@dependency.DependencyObject, @events.RoutingArgs) -> Unit raise = (
    _,
    args,
  ) => ui.log.push(args.event().map_or("", event => "any \{event}"))
  ui.handlers.add_routing("OnInput", on_any)
  let document = "<Button Click='OnInput' KeyPress='OnInput'/>"
  let button = ui.loaded(document)
  assert_eq(ui.click_on(button), "any ButtonBase.Click")
  assert_eq(
    ui.raise_on(button, ui.key_press, "Enter"),
    "any ButtonBase.KeyPress",
  )
  let error = try ui.handlers.add_routing("OnInput", on_any) catch {
    @schema.ValueError(message) => message
  } noraise {
    _ => fail("added")
  }
  inspect(
    error,
    content="the handler table has a handler `OnInput` for any data already",
  )
  // The one for the data of the event comes first.
  ui.handlers.add("OnInput", key_info_key, (_, args) => ui.log.push(args.data))
  let button = ui.loaded(document)
  assert_eq(ui.click_on(button), "any ButtonBase.Click")
  assert_eq(ui.raise_on(button, ui.key_press, "Enter"), "Enter")
}

///|
test "names in a handler table" {
  let { handlers, .. } = EventUi::new(["OnOk"])
  let error = (name : String) => {
    try handlers.add(name, @dependency.unit_key, (_, _) => ()) catch {
      @schema.ValueError(message) => message
    } noraise {
      _ => fail("added")
    }
  }
  inspect(
    error("OnOk"),
    content="the handler table has a handler `OnOk` for `Unit` data already",
  )
  inspect(error("On Ok"), content="`On Ok` is not a valid handler name")
  handlers.add("onok", @dependency.unit_key, (_, _) => ())
}

///|
test "the handle of a handler table" {
  let { handlers, .. } = EventUi::new([])
  guard @schema.HandlerTable::from_handle(handlers.to_handle()) is Some(table) else {
    fail("no table")
  }
  assert_true(physical_equal(table, handlers))
  let key : @nodes.ObjectKey[@schema.HandlerTable] = @nodes.ObjectKey::new()
  let other = key.wrap(handlers.to_handle().type_name(), handlers)
  assert_true(@schema.HandlerTable::from_handle(other) is None)
}
