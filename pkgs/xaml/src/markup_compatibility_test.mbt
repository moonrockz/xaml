// Objects of documents with markup compatibility.

///|
/// The declarations of the documents here.
let compatibility_declarations : String = " xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:d=\"urn:design\" xmlns:v2=\"urn:v2\" xmlns:u=\"urn:ui\" xmlns:old=\"urn:ui-2019\""

///|
/// `Panel`, `Button`, `Probe` and the generic `Box` of `urn:ui`, which subsumes `urn:ui-2019`.
fn compatibility_context() -> @schema.SchemaContext raise {
  let object = @schema.object_type
  @schema.SchemaContextBuilder::new()
  .add_type(saved_list(ui_type("ElementList")))
  .add_type(
    saved_type(ui_type("Panel"), [("Tag", object)], content="Children")
    |> with_container("Children", ui_type("ElementList")),
  )
  .add_type(
    saved_type(
      ui_type("Button"),
      [("Content", object), ("Tag", object)],
      content="Content",
    ),
  )
  .add_type(saved_type(ui_type("Probe"), [("Kind", @schema.type_value_type)]))
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"])
    .object_key(element_key)
    .add_constructor([], (arguments, _) => {
      new_element(
        @nodes.XamlTypeName::new(ui, "Box", type_arguments=[arguments[0]]),
      )
    })
    .add_member("Tag", value_type=object, setter=kept_setter("Tag"))
    .add_member(
      "Note",
      value_type=@schema.string_type,
      setter=kept_setter("Note"),
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new_clr(
      "App",
      "App",
      "MainWindow",
      base_type=ui_type("Panel"),
    ).object_key(element_key),
  )
  .add_namespace_subsumption(newer="urn:ui", older="urn:ui-2019")
  .build()
}

///|
/// The root object of `text`, whose root element `<name` gets the declarations.
fn parse_compatible(
  text : String,
  settings? : @xaml.LoadSettings,
) -> @nodes.XamlValue raise {
  @xaml.parse(declared_root(text), compatibility_context(), settings?).root
}

///|
fn declared_root(text : String) -> String {
  let end = ["/", ">", " "]
    .iter()
    .filter_map(mark => text.find(mark))
    .minimum()
    .unwrap_or(0)
  "\{text[:end]}\{compatibility_declarations}\{text[end:]}"
}

///|
test "names in text with an old namespace" {
  let box = element(
    parse_compatible(
      "<Box x:TypeArguments=\"old:Button\" Tag=\"{x:Type old:Button}\" Note=\"(old:Button.Tag)\"/>",
    ),
  )
  assert_eq(box.values.get("Tag"), Some(@schema.type_value(ui_type("Button"))))
  assert_eq(box.values.get("Note"), Some(String("(old:Button.Tag)")))
}

///|
/// Check that loading `text` fails at `part` with a message that has every text of `texts`.
fn expect_load_failure(
  text : String,
  part : String,
  texts : Array[String],
  settings? : @xaml.LoadSettings,
) -> Unit raise {
  let context = compatibility_context()
  let document = declared_root(text)
  let error = write_error(() => @xaml.parse(document, context, settings?))
  expect_texts(error, texts)
  guard error
    is (InvalidNode(span=Some(span), ..)
    | UnbalancedStream(span=Some(span), ..)) else {
    fail("no place: \{message_of(error)}")
  }
  assert_eq(document[span.start.offset:span.end.offset].to_owned(), part)
}

///|
test "old and new namespace on one element" {
  expect_load_failure("<Button u:Tag=\"1\" old:Tag=\"2\"/>", "old:Tag=\"2\"", [
    "Tag",
  ])
}

///|
test "unknown names that stay" {
  let load = (text : String, part : String, names : Array[String]) => {
    expect_load_failure(text, part, names)
  }
  load("<Panel d:Width=\"5\"/>", "d:Width=\"5\"", ["Width", "urn:design"])
  // The scope of the list ends with the element that has it.
  load(
    "<Panel><Button mc:Ignorable=\"d\" d:Hint=\"a\"/><Button d:Hint=\"b\"/></Panel>",
    "d:Hint=\"b\"",
    ["Hint", "urn:design"],
  )
  let text = "<Panel mc:Ignorable=\"v2\" v2:Hint=\"x\"/>"
  assert_true(element(parse_compatible(text)).values.is_empty())
  expect_load_failure(
    text,
    "v2:Hint=\"x\"",
    ["Hint", "urn:v2"],
    settings=@xaml.LoadSettings::new(understood_namespaces=["urn:v2"]),
  )
}

///|
test "wrapper prefix in a member value" {
  // No node declares the prefix, so the object writer does not find it, as in System.Xaml.
  for value in ["w:Button", "{x:Type w:Button}"] {
    let part = if value is ['w', ..] { value } else { "w:Button" }
    expect_load_failure(
      "<Panel mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"><d:Group xmlns:w=\"urn:ui\"><Probe Kind=\"\{value}\"/></d:Group></Panel>",
      part,
      ["w:Button"],
    )
  }
}

///|
test "file of a visual designer" {
  let text =
    #|<Panel x:Class="App.MainWindow"
    #|       xmlns="urn:ui"
    #|       xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    #|       xmlns:d="http://schemas.microsoft.com/expression/blend/2008"
    #|       xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
    #|       xmlns:local="clr-namespace:App"
    #|       mc:Ignorable="d"
    #|       d:DesignHeight="450" d:DesignWidth="800"
    #|       d:DataContext="{d:DesignInstance Type=local:MainViewModel, IsDesignTimeCreatable=True}"
    #|       Tag="Main window">
    #|  <d:Panel.DataContext>
    #|    <local:MainViewModel/>
    #|  </d:Panel.DataContext>
    #|  <Button d:Content="In the designer" Content="OK"/>
    #|</Panel>
  let window = new_element(
    @nodes.XamlTypeName::new("clr-namespace:App;assembly=App", "MainWindow"),
  )
  guard window is Object(root_object) else { fail("not an object") }
  let root = @xaml.parse(
      text,
      compatibility_context(),
      settings=@xaml.LoadSettings::new(root_object~, local_scope="App"),
    ).root
  assert_true(root == window)
  assert_eq(element(root).values.get("Tag"), Some(String("Main window")))
  guard children(root) is [button] else { fail("not one item") }
  assert_eq(element(button).values.get("Content"), Some(String("OK")))
}
