///|
/// The message of the `DependencyError` that `f` fails with.
fn[T] failure(f : () -> T raise) -> String raise {
  try f() catch {
    error =>
      if error is @dependency.DependencyError::_ {
        error.to_string()
      } else {
        raise error
      }
  } noraise {
    _ => fail("expected a DependencyError")
  }
}

///|
/// The types of the scenarios in a registry of their own, with the bubble event `Click` of `ButtonBase`.
priv struct Ui {
  registry : @dependency.PropertyRegistry
  ui_element : @dependency.OwnerType
  button_base : @dependency.OwnerType
  button : @dependency.OwnerType
  panel : @dependency.OwnerType
  click : @events.RoutedEvent[Unit]
}

///|
fn Ui::new() -> Ui raise {
  let registry = @dependency.PropertyRegistry::new()
  let ui_element = @dependency.register_owner_type(
    "UIElement",
    element=true,
    registry~,
  )
  let derived = (name, base) => {
    @dependency.register_owner_type(name, base~, registry~)
  }
  let button_base = derived("ButtonBase", ui_element)
  {
    registry,
    ui_element,
    button_base,
    button: derived("Button", button_base),
    panel: derived("Panel", ui_element),
    click: @events.register_routed_event(
      "Click",
      Bubble,
      button_base,
      @dependency.unit_key,
      registry~,
    ),
  }
}

///|
/// A new event without data.
fn Ui::event(
  self : Ui,
  name : String,
  strategy : @events.RoutingStrategy,
  owner : @dependency.OwnerType,
) -> @events.RoutedEvent[Unit] raise {
  @events.register_routed_event(
    name,
    strategy,
    owner,
    @dependency.unit_key,
    registry=self.registry,
  )
}

///|
/// The event `Click` of `owner` without its type, or `None`.
fn Ui::find_click(
  self : Ui,
  owner : @dependency.OwnerType,
) -> @events.RoutedEventInfo? raise {
  @events.lookup_routed_event(owner, "Click", registry=self.registry)
}

///|
/// The tree `window` > `panel` > `button`, with what its handlers record.
priv struct Tree {
  ui : Ui
  window : @dependency.DependencyObject
  panel : @dependency.DependencyObject
  button : @dependency.DependencyObject
  log : Array[String]
}

///|
fn Ui::new_object(
  self : Ui,
  owner : @dependency.OwnerType,
) -> @dependency.DependencyObject raise {
  @dependency.DependencyObject::new(owner, registry=self.registry)
}

///|
fn Tree::new() -> Tree raise {
  let ui = Ui::new()
  let window = ui.new_object(ui.panel)
  let panel = ui.new_object(ui.panel)
  let button = ui.new_object(ui.button)
  window.add_logical_child(panel)
  panel.add_logical_child(button)
  { ui, window, panel, button, log: [], }
}

///|
fn Tree::name(self : Tree, object : @dependency.DependencyObject) -> String {
  if object == self.window {
    "window"
  } else if object == self.panel {
    "panel"
  } else if object == self.button {
    "button"
  } else {
    object.owner_type().name()
  }
}

///|
fn Tree::source_name(self : Tree, source : @events.EventSource?) -> String {
  match source {
    None => "none"
    Some(Object(object)) => self.name(object)
    Some(Value(value)) =>
      @dependency.string_key.unwrap(value).unwrap_or("another value")
  }
}

///|
/// The sources as `source/original_source`.
fn Tree::sources(self : Tree, args : @events.RoutingArgs) -> String {
  "\{self.source_name(args.source())}/\{self.source_name(args.original_source())}"
}

///|
/// Add a handler that records `label` and the element, and then calls `then`.
fn[A] Tree::listen(
  self : Tree,
  element : @dependency.DependencyObject,
  event : @events.RoutedEvent[A],
  label? : String,
  handled_events_too? : Bool,
  then~ : (@events.RoutedEventArgs[A]) -> Unit raise = _ => (),
) -> @dependency.HandlerToken raise {
  @events.add_handler(element, event, handled_events_too?, (sender, args) => {
    assert_true(sender == element)
    let name = self.name(sender)
    self.log.push(
      match label {
        Some(label) => "\{label} \{name}"
        None => name
      },
    )
    then(args)
  })
}

///|
/// Add such a handler to the window, the panel and the button.
fn[A] Tree::listen_to_all(
  self : Tree,
  event : @events.RoutedEvent[A],
) -> Unit raise {
  for element in [self.window, self.panel, self.button] {
    ignore(self.listen(element, event))
  }
}

///|
/// Raise `Click` on the button with new arguments, and give these.
fn Tree::click(self : Tree) -> @events.RoutedEventArgs[Unit] raise {
  let args = @events.RoutedEventArgs::new((), event=self.ui.click)
  @events.raise_event(self.button, args)
  args
}

///|
/// What the handlers have recorded since the last call.
fn Tree::take_log(self : Tree) -> Array[String] {
  let taken = self.log.copy()
  self.log.clear()
  taken
}

///|
/// An error that a handler of a test raises.
priv suberror Failed {
  Failed(String)
}

///|
/// Whether `f` fails with `Failed(reason)`.
fn[T] fails_with(reason : String, f : () -> T raise) -> Bool raise {
  try f() catch {
    Failed(actual) => actual == reason
    error => raise error
  } noraise {
    _ => false
  }
}
