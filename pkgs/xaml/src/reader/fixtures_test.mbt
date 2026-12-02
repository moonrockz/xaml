// The fixtures of the reader tests: the registered types, the standard root declarations and a
// readable form of a node stream.

///|
let ui : String = "urn:ui"

///|
let local_uri : String = "urn:local"

///|
fn ui_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, name)
}

///|
fn local_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(local_uri, name)
}

///|
/// A type that is constructed only from a number. With `converts` it has a converter from text.
/// Reading neither constructs nor converts, so both give dummy values.
fn argument_type(
  name : @nodes.XamlTypeName,
  content? : String,
  converts~ : Bool = false,
) -> @schema.XamlTypeDefinition {
  let type_converter = if converts {
    Some(@schema.TypeConverter::from_text((_, text) => String(text)))
  } else {
    None
  }
  @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    content_property?=content,
    type_converter?,
  ).add_constructor(
    [@schema.XamlParameter::new("value", @schema.double_type)],
    (_, _) => Null,
  )
}

///|
/// A type that also has a zero-parameter constructor.
fn plain_type(
  name : @nodes.XamlTypeName,
  content? : String,
  converts~ : Bool = false,
) -> @schema.XamlTypeDefinition {
  argument_type(name, content?, converts~).add_constructor([], (_, _) => Null)
}

///|
/// Add a settable property for each name and value type.
fn with_members(
  definition : @schema.XamlTypeDefinition,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  for entry in members {
    ignore(
      definition.add_member(entry.0, value_type=entry.1, setter=(_, _) => ()),
    )
  }
  definition
}

///|
/// The types of the `xaml-text-reader` fixtures.
fn fixture_types() -> Array[@schema.XamlTypeDefinition] {
  let object = @schema.object_type
  let string = @schema.string_type
  let double = @schema.double_type
  let collection = (
    name : String,
    item_type : @nodes.XamlTypeName,
    converts : Bool,
  ) => {
    plain_type(local_type(name), converts~).collection((_, _) => (), item_type~)
  }
  [
    with_members(plain_type(ui_type("Button"), content="Content"), [
      ("Content", object),
      ("Tag", object),
      ("Width", double),
      ("Name", string),
    ]).aliased_member(Name, "Name"),
    with_members(plain_type(ui_type("Label"), content="Content"), [
      ("Content", object),
    ]),
    with_members(plain_type(ui_type("Panel"), content="Children"), [
      ("Background", local_type("Brush")),
    ]).add_member("Children", value_type=local_type("ElementList"), getter=_ => {
      Null
    }),
    plain_type(ui_type("Grid"))
    .add_attached_member("Row", value_type=@schema.int32_type)
    .add_attached_member("Column", value_type=@schema.int32_type),
    with_members(argument_type(ui_type("Thickness"), converts=true), [
      ("Left", double),
    ]),
    with_members(argument_type(ui_type("Pen")), [
      ("Thickness", double),
      ("Brush", local_type("Brush")),
      ("Name", string),
    ]).aliased_member(Name, "Name"),
    plain_type(local_type("Brush")),
    with_members(plain_type(local_type("Box")), [
      ("Width", double),
      ("Height", double),
      ("Name", string),
    ]).aliased_member(Name, "Name"),
    collection("ElementList", object, false),
    collection("ButtonList", ui_type("Button"), false),
    collection("StringList", string, false),
    collection("PointList", local_type("Point"), false),
    collection("PointCollection", local_type("Point"), true),
    plain_type(local_type("Table")).dictionary((_, _, _) => ()),
    with_members(argument_type(local_type("Point"), converts=true), [
      ("X", double),
    ]),
    argument_type(local_type("Size")),
    // A content property that does not take text, on a type that converts from text.
    with_members(
      plain_type(local_type("Dot"), content="Value", converts=true),
      [("Value", ui_type("Thickness")), ("Width", double)],
    ),
    with_members(plain_type(local_type("Shape")), [
      ("Points", local_type("PointCollection")),
      ("Buttons", local_type("ButtonList")),
      ("Rows", local_type("Table")),
    ]),
    // A writable collection as the content property.
    with_members(plain_type(local_type("Menu"), content="Entries"), [
      ("Entries", local_type("ButtonList")),
    ]),
    // A markup extension, whose value can be of any type.
    plain_type(local_type("FindExtension")).markup_extension((_, _) => Null),
  ]
}

///|
/// A schema context of the fixture types and `more`.
fn fixture_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  for definition in fixture_types() + more {
    ignore(builder.add_type(definition))
  }
  builder.build()
}

///|
let standard_declarations : String = " xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" xmlns:local=\"urn:local\""

///|
/// `text` with the standard namespace declarations on its root element.
fn document(text : String) -> String {
  let end = ["/", ">", " "]
    .iter()
    .filter_map(mark => text.find(mark))
    .minimum()
    .unwrap_or(0)
  "\{text[:end]}\{standard_declarations}\{text[end:]}"
}

///|
/// The nodes of `reader` with their spans, and the diagnostics.
fn drain(
  reader : @reader.XamlTextReader,
) -> (
  Array[(@nodes.XamlNode, @nodes.SourceSpan?)],
  ReadOnlyArray[@nodes.Diagnostic],
) {
  let nodes = []
  while reader.read() {
    if reader.node() is Some(node) {
      nodes.push((node, reader.source_span()))
    }
  }
  (nodes, reader.diagnostics())
}

///|
fn show_type(name : @nodes.XamlTypeName) -> String {
  let prefix = match name.namespace_uri {
    "urn:ui" => ""
    "urn:local" => "local:"
    "http://schemas.microsoft.com/winfx/2006/xaml" => "x:"
    uri => "{\{uri}}"
  }
  let arguments = if name.arity() == 0 {
    ""
  } else {
    "(\{name.type_arguments.iter().map(show_type).collect().join(", ")})"
  }
  "\{prefix}\{name.name}\{arguments}"
}

///|
fn show_member(name : @nodes.XamlMemberName) -> String {
  let directive = (uri : String, name : String) => {
    show_type(@nodes.XamlTypeName::new(uri, name))
  }
  match name {
    Member(owner~, name~) => "\{show_type(owner)}.\{name}"
    Attached(owner~, name~) => "attached \{show_type(owner)}.\{name}"
    Directive(namespace_uri~, name~) =>
      "directive \{directive(namespace_uri, name)}"
    UnknownDirective(namespace_uri~, name~) =>
      "unknown directive \{directive(namespace_uri, name)}"
  }
}

///|
/// `nodes` as an indented tree, one start node or value on a line. End nodes show as the end of an
/// indentation, so it fails when they do not match their start nodes. The standard declarations are
/// left out.
fn show(nodes : Array[@nodes.XamlNode]) -> String raise {
  let open : Array[@nodes.XamlNodeKind] = []
  let lines = []
  let line = (text : String) => lines.push("  ".repeat(open.length()) + text)
  for node in nodes {
    match node {
      NamespaceDeclaration(prefix~, namespace_uri~) => {
        let name = if prefix == "" { "xmlns" } else { "xmlns:\{prefix}" }
        if !standard_declarations.contains(" \{name}=\"\{namespace_uri}\"") {
          line("\{name}=\{namespace_uri}")
        }
      }
      StartObject(name) => {
        line(show_type(name))
        open.push(EndObject)
      }
      GetObject => {
        line("get object")
        open.push(EndObject)
      }
      StartMember(name) => {
        line("\{show_member(name)}:")
        open.push(EndMember)
      }
      Value(String(text)) => line("\"\{text}\"")
      Value(_) => fail("a value that is not text")
      EndObject | EndMember => assert_eq(open.pop(), Some(node.kind()))
    }
  }
  assert_true(open.is_empty())
  lines.join("\n")
}

///|
/// The node tree of `text`, read without a diagnostic. The root element gets the standard
/// declarations.
fn tree(text : String, context? : @schema.SchemaContext) -> String raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(document(text), context),
  )
  assert_eq(diagnostics.iter().map(d => d.message).collect(), [])
  show(nodes.map(entry => entry.0))
}

///|
/// The source text that `span` covers.
fn covered(text : String, span : @nodes.SourceSpan) -> String {
  text[span.start.offset:span.end.offset].to_owned()
}

///|
/// Read `text` as it stands and check that it ends with one error that has `code`, covers `part` and
/// has every text of `names` in its message.
fn expect_error(
  text : String,
  code : String,
  part : String,
  names~ : Array[String] = [],
  context? : @schema.SchemaContext,
) -> Unit raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let (_, diagnostics) = drain(@reader.XamlTextReader::new(text, context))
  guard diagnostics.iter().collect() is [diagnostic] else {
    fail("\{diagnostics.length()} diagnostics in \{text}")
  }
  assert_true(diagnostic.is_error())
  assert_eq(diagnostic.code, code)
  guard diagnostic.span is Some(span) else { fail("no span") }
  assert_eq(covered(text, span), part)
  for name in names {
    if !diagnostic.message.contains(name) {
      fail("\{name} is not in \{diagnostic.message}")
    }
  }
}
