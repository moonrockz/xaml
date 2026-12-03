// The fixtures of the writer tests: the registered types, node streams and the comparison of streams.

///|
let language : String = @nodes.xaml_language_namespace

///|
fn ui(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new("urn:ui", name)
}

///|
fn local_type(
  name : String,
  type_arguments~ : Array[@nodes.XamlTypeName] = [],
) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new("urn:local", name, type_arguments~)
}

///|
/// A type with a zero-parameter constructor. Writing constructs nothing, so it gives a dummy value.
fn plain_type(
  name : @nodes.XamlTypeName,
  content? : String,
  base? : @nodes.XamlTypeName,
  parameters~ : Array[String] = [],
) -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    content_property?=content,
    base_type?=base,
    type_parameters=parameters,
  ).add_constructor([], (_, _) => Null)
}

///|
/// A type that has no zero-parameter constructor and that text creates.
fn text_type(
  name : @nodes.XamlTypeName,
  content? : String,
) -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    content_property?=content,
    type_converter=@schema.TypeConverter::from_text((_, text) => String(text)),
  )
}

///|
/// A constructor with a parameter for each name and type.
fn with_constructor(
  definition : @schema.XamlTypeDefinition,
  parameters : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  definition.add_constructor(
    parameters.map(entry => @schema.XamlParameter::new(entry.0, entry.1)),
    (_, _) => Null,
  )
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
fn extension_type(
  name : String,
  content? : String,
  parameters~ : Array[String] = [],
) -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(
    "urn:local",
    name,
    content_property?=content,
    type_parameters=parameters,
  ).markup_extension((_, _) => Null)
}

///|
/// The types of the scenarios. `EchoExtension` has a constructor with one parameter and none without one.
fn fixture_types() -> Array[@schema.XamlTypeDefinition] {
  let object = @schema.object_type
  let string = @schema.string_type
  let double = @schema.double_type
  [
    with_members(plain_type(ui("Control")), [("Tag", object), ("Width", double)]),
    with_members(
      plain_type(ui("Button"), content="Content", base=ui("Control")),
      [("Content", object)],
    ),
    with_members(plain_type(ui("Label"), content="Content"), [
      ("Content", object),
    ]),
    with_members(plain_type(ui("Panel"), content="Children"), [
      ("Child", object),
      ("Tag", object),
      ("Width", double),
    ]).add_member("Children", value_type=local_type("ElementList"), getter=_ => {
      Null
    }),
    with_members(plain_type(ui("Border"), content="Child"), [("Child", object)]),
    with_members(plain_type(ui("Box")), [
      ("Tag", object),
      ("Width", double),
      ("Name", string),
    ]).aliased_member(Name, "Name"),
    with_members(plain_type(ui("Pen")), [("Tag", object)]),
    plain_type(ui("Dock"))
    .add_attached_member("Side", value_type=string)
    .add_attached_member("Size", value_type=double),
    with_members(plain_type(ui("Grid")), [("Row", string)]).add_attached_member(
      "Row",
      value_type=string,
    ),
    with_members(plain_type(ui("Paragraph"), content="Inlines"), [
      ("Tag", object),
    ]).add_member("Inlines", value_type=local_type("InlineList"), getter=_ => {
      Null
    }),
    with_members(plain_type(ui("Run"), content="Text"), [("Text", string)]),
    plain_type(ui("LineBreak")).trim_surrounding_whitespace(),
    plain_type(local_type("ElementList")).collection((_, _) => ()),
    plain_type(local_type("StringList")).collection(
      (_, _) => (),
      item_type=string,
    ),
    plain_type(local_type("InlineList"))
    .collection((_, _) => ())
    .whitespace_significant_collection(),
    plain_type(local_type("TagList")).collection((_, _) => ()),
    plain_type(local_type("Table")).dictionary((_, _, _) => ()),
    with_members(plain_type(local_type("Holder")), [
      ("Tags", local_type("TagList")),
      ("Table", local_type("Table")),
    ]),
    with_members(plain_type(local_type("Map"), content="Entries"), [
      ("Entries", local_type("Table")),
    ]),
    with_constructor(extension_type("MakeExtension"), [("value", object)]),
    with_members(text_type(local_type("Point")), [("X", double)]),
    with_members(plain_type(local_type("Pair"), parameters=["T", "U"]), [
      ("First", object),
    ]),
    plain_type(local_type("Gauge")),
    with_constructor(
      with_members(extension_type("EchoExtension"), [
        ("Count", object),
        ("Next", object),
      ]),
      [("value", object)],
    ),
    with_constructor(extension_type("WrapExtension", parameters=["T"]), [
      ("value", object),
    ]).add_constructor([], (_, _) => Null),
  ]
}

///|
/// A schema context of the fixture types and `more`, which replace fixture types of the same name.
fn fixture_context(
  more~ : Array[@schema.XamlTypeDefinition] = [],
  prefixes~ : Array[(String, String)] = [],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  let names = more.map(definition => definition.type_name())
  for definition in fixture_types() {
    if !names.contains(definition.type_name()) {
      ignore(builder.add_type(definition))
    }
  }
  for definition in more {
    ignore(builder.add_type(definition))
  }
  for entry in prefixes {
    ignore(builder.add_preferred_prefix(entry.0, entry.1))
  }
  builder.build()
}

///|
let standard_declarations : String = " xmlns=\"urn:ui\" xmlns:local=\"urn:local\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\""

///|
/// `text` with the standard declarations on its root element.
fn document(text : String) -> String {
  let end = ["/", ">", " "]
    .iter()
    .filter_map(mark => text.find(mark))
    .minimum()
    .unwrap_or(0)
  "\{text[:end]}\{standard_declarations}\{text[end:]}"
}

///|
/// The declarations that a stream of a scenario starts with.
let standard : Array[@nodes.XamlNode] = [
  NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
  NamespaceDeclaration(prefix="x", namespace_uri=language),
  NamespaceDeclaration(prefix="local", namespace_uri="urn:local"),
]

///|
fn declare_ns(prefix : String, namespace_uri : String) -> @nodes.XamlNode {
  NamespaceDeclaration(prefix~, namespace_uri~)
}

///|
/// The nodes of an object with the members `members`.
fn object(
  name : @nodes.XamlTypeName,
  members : Array[Array[@nodes.XamlNode]],
) -> Array[@nodes.XamlNode] {
  [StartObject(name), ..members.flatten(), EndObject]
}

///|
/// The nodes of a get object with `items`.
fn got(items : Array[Array[@nodes.XamlNode]]) -> Array[@nodes.XamlNode] {
  [GetObject, ..directive("_Items", items), EndObject]
}

///|
fn text(value : String) -> Array[@nodes.XamlNode] {
  [Value(String(value))]
}

///|
fn member_of(
  name : @nodes.XamlMemberName,
  values : Array[Array[@nodes.XamlNode]],
) -> Array[@nodes.XamlNode] {
  [StartMember(name), ..values.flatten(), EndMember]
}

///|
fn prop(
  owner : @nodes.XamlTypeName,
  name : String,
  values : Array[Array[@nodes.XamlNode]],
) -> Array[@nodes.XamlNode] {
  member_of(Member(owner~, name~), values)
}

///|
fn attached(
  owner : @nodes.XamlTypeName,
  name : String,
  values : Array[Array[@nodes.XamlNode]],
) -> Array[@nodes.XamlNode] {
  member_of(Attached(owner~, name~), values)
}

///|
/// A directive of the XAML language namespace.
fn directive(
  name : String,
  values : Array[Array[@nodes.XamlNode]],
) -> Array[@nodes.XamlNode] {
  member_of(Directive(namespace_uri=language, name~), values)
}

///|
/// The document that a writer gives for `nodes`, which need not close every object.
fn write_all(
  nodes : Array[@nodes.XamlNode],
  context? : @schema.SchemaContext,
  mode~ : @writer.WriterMode = RoundTrip,
  indent~ : Bool = false,
) -> String raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let writer = @writer.XamlTextWriter::new(context, mode~, indent~)
  for node in nodes {
    writer.write_node(node)
  }
  assert_eq(writer.text(), None)
  writer.close()
  guard writer.text() is Some(text) else { fail("no document") }
  text
}

///|
/// The document for `root` after the standard declarations, shown without them.
fn written(
  root : Array[@nodes.XamlNode],
  context? : @schema.SchemaContext,
  mode~ : @writer.WriterMode = RoundTrip,
  indent~ : Bool = false,
) -> String raise {
  let text = write_all([..standard, ..root], context?, mode~, indent~)
  text.replace(old=standard_declarations, new="")
}

///|
/// Check that writing `nodes` fails at the node `index` for a reason with every text of `names`.
fn expect_failure(
  nodes : Array[@nodes.XamlNode],
  index : Int32,
  names : Array[String],
  context? : @schema.SchemaContext,
  mode~ : @writer.WriterMode = RoundTrip,
) -> Unit raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let writer = @writer.XamlTextWriter::new(context, mode~)
  check_failure(writer, nodes, index, names)
  assert_eq(writer.text(), None)
}

///|
/// Check that `writer` fails at the node `index` of `nodes` for a reason with every text of `names`.
fn[W : @nodes.XamlWriter] check_failure(
  writer : W,
  nodes : Array[@nodes.XamlNode],
  index : Int32,
  names : Array[String],
) -> Unit raise {
  let span = (offset : Int32) => {
    let start : @nodes.SourcePosition = { line: 1, column: offset + 1, offset, }
    @nodes.SourceSpan::{
      start,
      end: { ..start, column: offset + 2, offset: offset + 1, },
    }
  }
  let error = try {
    for position, node in nodes {
      writer.set_source_span(Some(span(position)))
      writer.write_node(node)
    }
    writer.close()
  } catch {
    (error : @nodes.XamlWriteError) => error
  } noraise {
    _ => fail("no error")
  }
  let (found, found_span) = match error {
    InvalidNode(index~, span~, ..) | UnbalancedStream(index~, span~, ..) =>
      (index, span)
    ReaderFailed(..) => fail("a reader error")
  }
  let message = error.message()
  for name in names {
    if !message.contains(name) {
      fail("\{name} is not in \{message}")
    }
  }
  if found != index {
    fail("node \{found} and not \{index}: \{message}")
  }
  assert_eq(found_span, Some(span(index)))
}

///|
/// The nodes of `text`, which has no errors.
fn read_text(
  text : String,
  context : @schema.SchemaContext,
  max_depth~ : Int32 = 512,
) -> Array[@nodes.XamlNode] raise {
  @nodes.read_all(@reader.XamlTextReader::new(text, context, max_depth~)) catch {
    error => fail("\{error.message()} in \{text}")
  }
}

///|
/// `nodes` without declarations and attributes `xml:space`, with each member named by its identity.
fn comparable(
  nodes : Array[@nodes.XamlNode],
  context : @schema.SchemaContext,
) -> Array[@nodes.XamlNode] {
  let kept : Array[@nodes.XamlNode] = []
  let mut skipped = 0
  for node in nodes {
    if skipped > 0 {
      skipped -= 1
      continue
    }
    match node {
      NamespaceDeclaration(..) => ()
      StartMember(Directive(namespace_uri~, name="space")) if namespace_uri ==
        "http://www.w3.org/XML/1998/namespace" => skipped = 2
      StartMember(name) =>
        kept.push(
          @nodes.XamlNode::StartMember(context.member_rule(name).identity),
        )
      _ => kept.push(node)
    }
  }
  kept
}

///|
/// The declarations of each object of `nodes`, by the number of the object.
fn declarations(nodes : Array[@nodes.XamlNode]) -> Array[(Int32, String)] {
  let found = []
  let mut object = 0
  for node in nodes {
    match node {
      NamespaceDeclaration(prefix~, namespace_uri~) =>
        found.push((object, "\{prefix}=\{namespace_uri}"))
      StartObject(_) => object += 1
      _ => ()
    }
  }
  found
}

///|
/// Check that reading `text` gives `nodes`, except for declarations and `xml:space` that the writer added.
fn expect_same_nodes(
  text : String,
  nodes : Array[@nodes.XamlNode],
  context : @schema.SchemaContext,
) -> Unit raise {
  let found = read_text(text, context)
  if comparable(found, context) != comparable(nodes, context) {
    fail("other nodes in \{text}:\n\{show(found)}\nfor\n\{show(nodes)}")
  }
  let kept = declarations(found)
  for declaration in declarations(nodes) {
    if !kept.contains(declaration) {
      fail("no declaration \{declaration.1} in \{text}")
    }
  }
}

///|
/// Check that the stream of `text`, with the standard declarations on its root, is written as `output`,
/// and that reading the output gives the same nodes.
fn expect_round_trip(
  text : String,
  output : String,
  context? : @schema.SchemaContext,
) -> Unit raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let nodes = read_text(document(text), context)
  let written = write_all(nodes, context~)
  assert_eq(written.replace(old=standard_declarations, new=""), output)
  expect_same_nodes(written, nodes, context)
}

///|
/// Check that `root`, after the standard declarations, is written as `output`, and that reading the output
/// gives the same nodes.
fn expect_written(
  root : Array[@nodes.XamlNode],
  output : String,
  context? : @schema.SchemaContext,
) -> Unit raise {
  let context = match context {
    Some(context) => context
    None => fixture_context()
  }
  let nodes = [..standard, ..root]
  let written = write_all(nodes, context~)
  assert_eq(written.replace(old=standard_declarations, new=""), output)
  expect_same_nodes(written, nodes, context)
}

///|
/// `nodes` as an indented tree.
fn show(nodes : Array[@nodes.XamlNode]) -> String {
  let lines = []
  let mut depth = 0
  for node in nodes {
    match node {
      EndObject | EndMember => depth -= 1
      _ => {
        lines.push("  ".repeat(depth) + node.describe())
        if node is (StartObject(_) | GetObject | StartMember(_)) {
          depth += 1
        }
      }
    }
  }
  lines.join("\n")
}
