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
