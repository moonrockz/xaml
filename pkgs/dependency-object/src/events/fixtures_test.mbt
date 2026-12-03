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
