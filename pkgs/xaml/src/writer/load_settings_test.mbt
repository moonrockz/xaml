// The settings of a load.

///|
test "default settings" {
  let settings = @writer.LoadSettings::new()
  assert_true(settings.root_object is None)
  assert_eq(settings.local_scope, None)
  assert_eq(settings.max_depth, 512)
  assert_eq(settings.max_extension_depth, 128)
  assert_eq(settings.understood_namespaces.length(), 0)
  assert_true(settings.event_handlers is None)
  // The other tests load with these settings (`load`), which are those of a writer without settings.
  let text = "<Button Content=\"OK\" Tag=\"a\"/>"
  let nodes = read_text(document(text), simple_context([]))
  let without = []
  let writer = @writer.XamlObjectWriter::new(simple_context(without))
  @nodes.transfer(@nodes.NodeListReader::new(nodes), writer)
  let with_defaults = []
  ignore(load(simple_context(with_defaults), text))
  assert_eq(without, with_defaults)
  assert_true(writer.result() is Some(Object(_)))
}

///|
test "event handlers" {
  let handlers : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  let given = handlers.wrap(local_type("Handlers"), "handlers")
  let seen = []
  let context = context_of([
    recorded_type([], ui("Button")).add_event_member("Tapped", adder=(
      _,
      _,
      _,
      _,
      event_handlers,
    ) => seen.push(event_handlers.bind(handle => handlers.unwrap(handle)))),
  ])
  ignore(
    load(
      context,
      "<Button Tapped=\"OnTap\"/>",
      settings=@writer.LoadSettings::new(event_handlers=given),
    ),
  )
  assert_eq(seen, [Some("handlers")])
}

///|
test "local scope in the names of values" {
  let widget = @schema.XamlTypeDefinition::new_clr(
    "MyApp", "App.Models", "Widget",
  ).add_factory_method("Create", [], (_, _) => new_element(ui("Probe"), []))
  let trace = []
  let context = context_of([
    widget,
    recorded_type(trace, ui("Probe"), members=[("Tag", @schema.object_type)]),
  ])
  let declared = "xmlns:m=\"clr-namespace:App.Models\""
  let text = "<Probe \{declared} Tag=\"{x:Type m:Widget}\"/>"
  let settings = @writer.LoadSettings::new(local_scope="MyApp")
  ignore(load(context, text, settings~))
  assert_eq(trace, ["new Probe", "Probe.Tag = type Widget"])
  ignore(
    load(
      context,
      "<Probe \{declared} x:FactoryMethod=\"m:Widget.Create\"/>",
      settings~,
    ),
  )
  expect_load_error(context, text, ["m:Widget"], "m:Widget")
}

///|
test "raised nesting limits" {
  let context = context_of([
    recorded_list([], local_type("List")),
    recorded_type([], ui("Probe"), members=[("Tag", @schema.object_type)]),
    recorded_extension([], "EchoExtension", [("value", @schema.object_type)]),
  ])
  let lists = "<local:List>".repeat(600) + "</local:List>".repeat(600)
  let raised = @writer.LoadSettings::new(max_depth=600, max_extension_depth=200)
  ignore(load(context, lists, settings=raised))
  let echoes = "{local:Echo Text=".repeat(200) + "a" + "}".repeat(200)
  let result = load(context, "<Probe Tag=\"\{echoes}\"/>", settings=raised)
  assert_eq(loaded(result).values.get("Tag"), Some(String("a")))
  for text in [lists, "<Probe Tag=\"\{echoes}\"/>"] {
    let failed = try load(context, text) catch {
      @nodes.ReaderFailed(..) => true
      error => raise error
    } noraise {
      _ => false
    }
    assert_true(failed)
  }
}
