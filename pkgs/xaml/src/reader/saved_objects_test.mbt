// The checks of the object reader tests, which compare the nodes of a graph and the graphs that the object writer
// builds from them.

///|
/// The fixtures that other packages use too.
using @fixtures {
  ui,
  local_uri,
  ui_type,
  local_type,
  type Element,
  element_key,
  element_of,
  element,
  new_element,
  ui_element,
  kept_getter,
  kept_setter,
  kept_type,
  saved_type,
  saved_context,
  as_list,
  saved_list,
  saved_dictionary,
  own_container,
  with_container,
  ui_list,
  ui_dictionary,
  as_scope,
  attached_name,
  stored_value,
  store_value,
  with_store,
  with_attached,
  parameters_of,
  element_maker,
  with_constructor,
  with_arguments,
  immutable_type,
  described_by,
  as_extension,
  point_type,
  point,
  point_text,
  point_converter,
  expect_same_graph,
  random,
}

///|
fn object_nodes(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  settings~ : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(),
) -> Array[@nodes.XamlNode] raise {
  @nodes.read_all(@reader.XamlObjectReader::new(value, context, settings~))
}

///|
/// The value that the object writer gives for the nodes of `reader`.
fn[R : @nodes.XamlReader] loaded_from(
  context : @schema.SchemaContext,
  reader : R,
) -> @nodes.XamlValue raise {
  let writer = @writer.XamlObjectWriter::new(context)
  @nodes.transfer(reader, writer)
  guard writer.result() is Some(result) else { fail("no result") }
  result
}

///|
fn saved_text(
  context : @schema.SchemaContext,
  nodes : Array[@nodes.XamlNode],
  mode : @writer.WriterMode,
) -> String raise {
  let writer = @writer.XamlTextWriter::new(context, mode~)
  @nodes.transfer(@nodes.NodeListReader::new(nodes), writer)
  guard writer.text() is Some(text) else { fail("no text") }
  text
}

///|
/// Check that `nodes`, the nodes of `value`, load as a graph that is equal to it: directly, and through the
/// text that each mode of `modes` gives.
fn expect_loads(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  nodes : Array[@nodes.XamlNode],
  modes~ : Array[@writer.WriterMode] = [RoundTrip, SystemXaml],
) -> Unit raise {
  let direct = loaded_from(context, @nodes.NodeListReader::new(nodes))
  expect_same_graph(value, direct, "the nodes")
  for mode in modes {
    let text = saved_text(context, nodes, mode)
    let reader = @reader.XamlTextReader::new(text, context, max_depth=1_000_000)
    expect_same_graph(value, loaded_from(context, reader), text)
  }
}

///|
/// Check that `value` is read as the node tree `expected`, as `show` gives it, and, unless `loads` is false,
/// that the nodes load as an equal graph, directly and through the text of each mode of `modes`. The mode `SystemXaml` has
/// no text for nodes with the construction first.
fn expect_saved(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  expected : String,
  loads~ : Bool = true,
  settings~ : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(),
  modes~ : Array[@writer.WriterMode] = if settings.construction_first {
    [RoundTrip]
  } else {
    [RoundTrip, SystemXaml]
  },
) -> Unit raise {
  let nodes = object_nodes(context, value, settings~)
  assert_eq(show(nodes), expected)
  if loads || settings.construction_first {
    expect_loads(context, value, nodes, modes~)
  }
}

///|
/// Check that `value` is read as the node tree `expected`, and that its text loads as an equal graph. The nodes do not,
/// because a member comes before what constructs its object, which the text reader gives first.
fn expect_saved_for_text(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  expected : String,
) -> Unit raise {
  let nodes = object_nodes(context, value)
  assert_eq(show(nodes), expected)
  let text = saved_text(context, nodes, SystemXaml)
  let loaded = loaded_from(context, @reader.XamlTextReader::new(text, context))
  expect_same_graph(value, loaded, text)
}

///|
/// Check that reading `value` gives no node and one error, without a span, with every text of `names`.
fn expect_unsaved(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  names : Array[String],
  settings~ : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(),
) -> Unit raise {
  let reader = @reader.XamlObjectReader::new(value, context, settings~)
  assert_false(reader.read())
  assert_true(reader.node() is None)
  guard reader.diagnostics().iter().collect() is [diagnostic] else {
    fail("\{reader.diagnostics().length()} diagnostics")
  }
  assert_true(diagnostic.is_error())
  assert_true(diagnostic.span is None)
  for name in names {
    if !diagnostic.message.contains(name) {
      fail("\{name} is not in \{diagnostic.message}")
    }
  }
}
