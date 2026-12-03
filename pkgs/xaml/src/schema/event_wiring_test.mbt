// The handlers of documents: errors, saving and random documents.

///|
/// The error of loading `<Button` with `text` behind it into a button, to which no handler is added.
fn EventUi::button_error(
  self : EventUi,
  text : String,
  event_handlers~ : @nodes.XamlObject? = Some(self.handlers.to_handle()),
) -> (String, String) raise {
  let button = self.loaded("<Button/>")
  let settings = @xaml.LoadSettings::new(
    root_object=self.context.xaml_object(button),
    event_handlers?,
  )
  let error = load_error("<Button\{text}", self.context, settings~)
  assert_eq(self.click_on(button), "")
  error
}

///|
test "values that are no handler names" {
  let trace = []
  let ui = EventUi::new(["OnOk"], more=_ => {
    let new_element = name => {
      trace.push("new \{name}")
      @fixtures.new_element(ui_type(name))
    }
    [
      ui_definition("Tag").add_constructor([], (_, _) => new_element("Tag")),
      ui_definition("NameExtension")
      .add_constructor(
        [@schema.XamlParameter::new("name", @schema.string_type)],
        (_, _) => new_element("NameExtension"),
      )
      .markup_extension((_, _) => {
        trace.push("value of NameExtension")
        String("OnOk")
      }),
    ]
  })
  let cases = [
    (" Click='On Ok'/>", "value String(\"On Ok\")", "On Ok"),
    (" Click='  OnOk  '/>", "value String(\"  OnOk  \")", "  OnOk  "),
    (
      " Click='{x:Null}'/>", "start object {http://schemas.microsoft.com/winfx/2006/xaml}NullExtension",
      "{x:Null",
    ),
    (" Click='{Name OnOk}'/>", "start object {urn:ui}NameExtension", "{Name"),
    (
      "><Button.Click><Tag/></Button.Click></Button>", "start object {urn:ui}Tag",
      "<Tag/>",
    ),
  ]
  for case in cases {
    let (text, value, place) = case
    let expected = (
      "the value of {urn:ui}ButtonBase.Click must be a handler name, not \{value}",
      place,
    )
    assert_eq(ui.button_error(text), expected)
    // Without a table too, because the value comes first.
    assert_eq(ui.button_error(text, event_handlers=None), expected)
  }
  assert_eq(trace, [])
  assert_eq(
    ui.button_error("><Button.Click></Button.Click></Button>"),
    (
      "cannot add {urn:ui}ButtonBase.Click of {urn:ui}Button: the value must be a handler name, and there is none",
      "<Button.Click>",
    ),
  )
}

///|
test "nodes that are no handler names" {
  let ui = EventUi::new(["OnOk"])
  let error = (values : Array[@nodes.XamlNode]) => {
    let nodes = [
      @nodes.XamlNode::StartObject(ui_type("Button")),
      StartMember(click_of_base),
    ]
    nodes.append(values)
    nodes.append([EndMember, EndObject])
    try ui.loaded_nodes(nodes) catch {
      @nodes.XamlWriteError::InvalidNode(message~, index=1, span=None, ..) =>
        message
      error => raise error
    } noraise {
      _ => fail("loaded")
    }
  }
  let must_be = "the value of {urn:ui}ButtonBase.Click must be a handler name, not "
  assert_eq(error([Value(Int(1))]), "\{must_be}value Int(1)")
  assert_eq(error([GetObject, EndObject]), "\{must_be}get object")
  assert_eq(
    error([Value(String("OnOk")), Value(String("OnOk"))]),
    "{urn:ui}ButtonBase.Click must have one handler name, and has value String(\"OnOk\") too",
  )
  assert_eq(
    error([]),
    "cannot add {urn:ui}ButtonBase.Click of {urn:ui}Button: the value must be a handler name, and there is none",
  )
}

///|
test "handlers that are not found" {
  let ui = EventUi::new(["OnOk"])
  ui.handlers.add("OnKey", key_info_key, ui.recorder("OnKey"))
  let check = (
    handler : String,
    event_handlers : @nodes.XamlObject?,
    message : String,
  ) => {
    let member_text = "Click='\{handler}'"
    assert_eq(
      ui.button_error(" \{member_text}/>", event_handlers~),
      (
        "cannot add {urn:ui}ButtonBase.Click of {urn:ui}Button: \{message}",
        member_text,
      ),
    )
  }
  let table = Some(ui.handlers.to_handle())
  check("OnCancel", table, "the handler table has no handler `OnCancel`")
  check("onok", table, "the handler table has no handler `onok`")
  check(
    "OnKey", table, "the type of the handler `OnKey` does not match the event: it takes `KeyInfo` data, and `ButtonBase.Click` has `Unit` data",
  )
  check(
    "OnOk",
    None,
    "event wiring requires a handler table, and the load has none for the handler `OnOk`",
  )
  check(
    "OnOk",
    Some(ui.context.xaml_object(ui.loaded("<Button/>"))),
    "`event_handlers` does not hold a handler table, which the handler `OnOk` needs",
  )
  // A document without events needs no table.
  ignore(loaded("<Button/>", ui.context))
}

///|
test "objects that cannot have the handler" {
  let other = @dependency.PropertyRegistry::new()
  let ui = EventUi::new(["OnOk"], more=ui => {
    [
      object_definition(
        "Brush",
        @dependency.register_owner_type("Brush", registry=ui.registry),
        ui.registry,
      ),
      ui_definition("Tag").add_constructor([], (_, _) => {
        @fixtures.new_element(ui_type("Tag"))
      }),
      object_definition(
        "OtherButton",
        @dependency.register_owner_type(
          "OtherButton",
          element=true,
          registry=other,
        ),
        other,
      ),
    ]
  })
  let check = (type_ : String, message : String) => {
    assert_eq(
      load_error(
        "<\{type_} Button.Click='OnOk'/>",
        ui.context,
        settings=ui.settings(),
      ),
      (
        "cannot add {urn:ui}ButtonBase.Click of {urn:ui}\{type_}: the handler `OnOk` \{message}",
        "Button.Click='OnOk'",
      ),
    )
  }
  check(
    "Brush", "cannot be added: `ButtonBase.Click` cannot be used on a `Brush` object, because `Brush` is not an element type",
  )
  check("Tag", "needs an element, and the object has no dependency object")
  check(
    "OtherButton",
    "cannot be added: `ButtonBase.Click` of \{ui.ui.registry.id()} cannot be used on a `OtherButton` object of \{other.id()}",
  )
}

///|
test "an event of a base type with another object key" {
  let ui = EventUi::new(["OnOk"], more=ui => {
    let owner = @dependency.register_owner_type(
      "Special",
      base=ui.element,
      registry=ui.registry,
    )
    [
      ui_definition("KeyedBase")
      .object_key(holder_key)
      .add_routed_event_member(
        "Special",
        @events.register_routed_event(
          "Special",
          Bubble,
          owner,
          @dependency.unit_key,
          registry=ui.registry,
        ).info(),
      ),
      ui_definition("KeyedButton", base="KeyedBase")
      .object_key(derived_key)
      .base_view(derived_key, holder_key, derived => derived.holder)
      .dependency_owner(owner, object=handle => {
        derived_key.unwrap(handle).bind(derived => derived.holder.object)
      })
      .add_constructor([], (_, _) => {
        let object = @dependency.DependencyObject::new(
          owner,
          registry=ui.registry,
        )
        Object(
          derived_key.wrap(ui_type("KeyedButton"), {
            holder: { object: Some(object), },
          }),
        )
      }),
    ]
  })
  let { root, .. } = @xaml.parse(
    ui_document("<KeyedButton Special='OnOk'/>"),
    ui.context,
    settings=ui.settings(),
  )
  guard root is Object(handle) &&
    derived_key.unwrap(handle) is Some({ holder: { object: Some(object), }, }) else {
    fail("no KeyedButton")
  }
  let event = @events.lookup_routed_event(
    object.owner_type(),
    "Special",
    registry=ui.ui.registry,
  )
  assert_eq(
    ui.raise_on(object, event.unwrap().typed(@dependency.unit_key), ()),
    "OnOk on Special",
  )
}

///|
test "events and x:Class" {
  let ui = EventUi::new(["OnOk"], more=ui => {
    [
      object_definition(
        "MainButton",
        @dependency.register_owner_type(
          "MainButton",
          base=ui.element,
          registry=ui.registry,
        ),
        ui.registry,
        base="Button",
      ).clr_namespace("MyApp", "MyApp"),
    ]
  })
  let root = ui.loaded("<MainButton/>")
  let settings = ui.settings(root_object=ui.context.xaml_object(root))
  let (message, place) = load_error(
    "<Button x:Class='MyApp.OtherButton' Click='OnOk'/>",
    ui.context,
    settings~,
  )
  assert_true(
    message.contains("MyApp.OtherButton") &&
    message.contains("MyApp.MainButton"),
  )
  assert_eq(place, "x:Class='MyApp.OtherButton'")
  // The handlers go to the object that the application has made.
  let text = "<Button x:Class='MyApp.MainButton' Click='OnOk'/>"
  assert_true(loaded(text, ui.context, settings~) == root)
  assert_eq(ui.click_on(root), "OnOk on MainButton")
}

///|
test "handlers are not saved" {
  let ui = EventUi::new(["OnOk"], more=ui => {
    let owner = @dependency.register_owner_type(
      "StoredButton",
      base=ui.element,
      registry=ui.registry,
    )
    [
      ui.grid_definition(),
      object_definition("StoredButton", owner, ui.registry, base="ButtonBase").attached_member_store(_ => {
          [(attached_click_of_base, String("OnOk"))]
        },
      ),
    ]
  })
  inspect(
    saved(ui.loaded("<Button Click='OnOk' Content='OK'/>"), ui.context),
    content="<Button Content=\"OK\"/>",
  )
  inspect(
    saved(ui.loaded("<StoredButton Grid.Row='1' Click='OnOk'/>"), ui.context),
    content="<StoredButton Grid.Row=\"1\"/>",
  )
}

///|
/// A document of panels and buttons with random handlers. `on_click` gets the names of the handlers of each element, parents
/// first.
fn random_wiring(
  state : Ref[UInt32],
  depth : Int32,
  on_click : Array[Array[String]],
) -> String {
  let handlers = []
  let attributes = StringBuilder()
  let elements = StringBuilder()
  let is_panel = depth > 0 && random(state, 3) > 0
  let name = if is_panel {
    "StackPanel"
  } else if random(state, 2) == 0 {
    "Button"
  } else {
    "SpecialButton"
  }
  // An element has the event and the attached event, each as an attribute or as a property element.
  let spellings = if is_panel {
    [["Button.Click", "ButtonBase.Click", "SpecialButton.Click"]]
  } else if name == "Button" {
    [["Click", "Button.Click", "ButtonBase.Click"], ["SpecialButton.Click"]]
  } else {
    [["Click", "SpecialButton.Click", "ButtonBase.Click"]]
  }
  let mut in_elements = false
  for spelling in spellings {
    if random(state, 2) == 0 {
      continue
    }
    let event = spelling[random(state, spelling.length())]
    let handler = "On\{random(state, 4)}"
    handlers.push(handler)
    in_elements = in_elements || random(state, 3) == 0
    if in_elements {
      let event = if event == "Click" { "\{name}.Click" } else { event }
      elements.write_string("<\{event}> \{handler}\n</\{event}>")
    } else {
      attributes.write_string(" \{event}='\{handler}'")
    }
  }
  on_click.push(handlers)
  if is_panel {
    for _ in 0..<random(state, 4) {
      elements.write_string(random_wiring(state, depth - 1, on_click))
    }
  }
  "<\{name}\{attributes}>\{elements}</\{name}>"
}

///|
test "random documents with handlers" {
  let ui = EventUi::new(["On0", "On1", "On2", "On3"])
  let mut runs = 0
  for seed in 0U..<200U {
    let on_click = []
    let text = random_wiring(Ref(seed), 4, on_click)
    let pending = [(ui.loaded(text), [])]
    let mut index = 0
    while pending.pop() is Some((element, of_parents)) {
      let own = on_click[index]
      index += 1
      let expected = [..own, ..of_parents]
      let actual = ui
        .click_on(element)
        .split(", ")
        .map(run => run.split(" ").next().unwrap().to_owned())
        .filter(name => !name.is_empty())
        .collect()
      if actual != expected {
        fail(
          "seed \{seed}: \{actual.join(" ")} and not \{expected.join(" ")} on \{index - 1} of \{text}",
        )
      }
      runs += expected.length()
      for child in element.logical_children().rev() {
        pending.push((child, expected))
      }
    }
    assert_eq(index, on_click.length())
  }
  assert_true(runs > 1000)
}

///|
test "handlers of a document nest to the limit" {
  let ui = EventUi::new([])
  let mut left = 0
  ui.handlers.add("OnClick", @dependency.unit_key, (sender, _) => {
    if left > 0 {
      left -= 1
      @events.raise_event(
        sender,
        @events.RoutedEventArgs::new((), event=ui.click),
      )
    }
  })
  let button = ui.loaded("<Button Click='OnClick'/>")
  left = @dependency.nesting_limit - 1
  assert_eq(ui.click_on(button), "")
  assert_eq(left, 0)
  left = @dependency.nesting_limit
  let message = try ui.click_on(button) catch {
    @dependency.DependencyError::_ as error => error.to_string()
    error => raise error
  } noraise {
    _ => fail("no limit")
  }
  assert_true(message.contains("ButtonBase.Click"))
}
