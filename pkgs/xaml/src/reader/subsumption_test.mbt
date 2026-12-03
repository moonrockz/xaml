// Namespaces that are read as newer ones. The fixtures are whole documents.

///|
/// `Button`, the generic `Box` and `Probe` of `urn:ui`, which subsumes `urn:ui-2019`, which registers `Gauge` and
/// subsumes `urn:ui-2015`.
fn aged_builder() -> @schema.SchemaContextBuilder {
  @schema.SchemaContextBuilder::new()
  .add_type(
    plain_type(ui_type("Button"))
    |> with_members([("Tag", @schema.object_type)]),
  )
  .add_type(plain_type(@nodes.XamlTypeName::new("urn:ui-2019", "Gauge")))
  .add_type(
    @schema.XamlTypeDefinition::new("urn:ui", "Box", type_parameters=["T"])
    |> with_members([
      ("Tag", @schema.object_type),
      ("Note", @schema.string_type),
    ]),
  )
  .add_type(plain_type(local_type("FindExtension")))
  .add_namespace_subsumption(newer="urn:ui", older="urn:ui-2019")
  .add_namespace_subsumption(newer="urn:ui-2019", older="urn:ui-2015")
}

///|
/// The nodes of the document `text`, read without a diagnostic.
fn document_nodes(
  text : String,
  context : @schema.SchemaContext,
  understood_namespaces? : ReadOnlyArray[String],
) -> Array[@nodes.XamlNode] raise {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(text, context, understood_namespaces?),
  )
  assert_eq(diagnostics.iter().map(d => d.message).collect(), [])
  nodes.map(entry => entry.0)
}

///|
test "old namespace read as the new one" {
  let context = aged_builder().build()
  // The chain to `urn:ui` has two steps from `urn:ui-2015`.
  for uri in ["urn:ui-2019", "urn:ui-2015"] {
    let text = "<Button xmlns=\"\{uri}\"/>"
    let nodes : Array[@nodes.XamlNode] = [
      NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
      StartObject(ui_type("Button")),
      EndObject,
    ]
    assert_eq(document_nodes(text, context), nodes)
  }
}

///|
test "names of attributes in an old namespace" {
  let context = aged_builder().build()
  let text = "<Button xmlns=\"urn:ui\" xmlns:a=\"urn:ui-2019\" xmlns:b=\"urn:ui-2015\" a:Tag=\"1\" b:Tag=\"2\" Button.Tag=\"3\" a:Button.Tag=\"4\"/>"
  // XML compares the names of attributes as they are declared, so one member can be set several times.
  inspect(
    show(document_nodes(text, context)),
    content=(
      #|xmlns:a=urn:ui
      #|xmlns:b=urn:ui
      #|Button
      #|  Button.Tag:
      #|    "1"
      #|  Button.Tag:
      #|    "2"
      #|  Button.Tag:
      #|    "3"
      #|  Button.Tag:
      #|    "4"
    ),
  )
}

///|
test "replacement that does not resolve" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(plain_type(ui_type("Button")))
    .add_namespace_subsumption(newer="urn:ui-next", older="urn:ui")
    .build()
  inspect(
    show(document_nodes("<Button xmlns=\"urn:ui\"/>", context)),
    content="Button",
  )
}

///|
test "later replacement that does not resolve" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(plain_type(@nodes.XamlTypeName::new("urn:ui-2019", "Gauge")))
    .add_namespace_subsumption(newer="urn:ui-2019", older="urn:ui-2015")
    .add_namespace_subsumption(newer="urn:ui-next", older="urn:ui-2019")
    .build()
  for uri in ["urn:ui-2015", "urn:ui-2019"] {
    inspect(
      show(document_nodes("<Gauge xmlns=\"\{uri}\"/>", context)),
      content=(
        #|xmlns=urn:ui-2019
        #|{urn:ui-2019}Gauge
      ),
    )
  }
}

///|
test "listed namespace in a chain of subsumptions" {
  let context = aged_builder().build()
  for uri in ["urn:ui-2015", "urn:ui-2019"] {
    inspect(
      show(
        document_nodes("<Gauge xmlns=\"\{uri}\"/>", context, understood_namespaces=[
          "urn:ui-2019",
        ]),
      ),
      content=(
        #|xmlns=urn:ui-2019
        #|{urn:ui-2019}Gauge
      ),
    )
  }
}

///|
test "prefixes in text with an old namespace" {
  let context = aged_builder().build()
  let text = "<Box xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" xmlns:local=\"urn:local\" xmlns:old=\"urn:ui-2019\" x:TypeArguments=\"old:Button\" Tag=\"{local:Find old:Button.Tag={old:Button}}\" Note=\"(old:Button.Tag)\"/>"
  inspect(
    show(document_nodes(text, context)),
    content=(
      #|xmlns:old=urn:ui
      #|Box(Button)
      #|  Box(Button).Tag:
      #|    local:FindExtension
      #|      attached Button.Tag:
      #|        Button
      #|  Box(Button).Note:
      #|    "(old:Button.Tag)"
    ),
  )
}
