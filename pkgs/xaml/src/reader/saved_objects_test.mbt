// The fixtures of the object reader tests: types whose objects keep the values of their members, and checks
// that compare the nodes of a graph and the graphs that the object writer builds from them.

///|
/// An object of a kept type.
priv struct Element {
  /// The hash, another one for each element.
  id : Int32
  type_name : @nodes.XamlTypeName
  /// The values of the members by name.
  values : Map[String, @nodes.XamlValue]
  /// The items of a collection, with null keys, and the entries of a dictionary.
  items : Array[(@nodes.XamlValue, @nodes.XamlValue)]
  /// The attached members in the order in which they were set.
  attached : Array[(@nodes.XamlMemberName, @nodes.XamlValue)]
  /// The names of a name scope.
  names : @schema.NameScope
}

///|
let element_key : @nodes.ObjectKey[Element] = @nodes.ObjectKey::new(hash=element => {
  element.id
})

///|
let last_element : Ref[Int32] = Ref(0)

///|
fn element_of(target : @nodes.XamlObject) -> Element raise {
  guard element_key.unwrap(target) is Some(element) else {
    raise @schema.ValueError("not an element, but a \{target.type_name().name}")
  }
  element
}

///|
/// The element that `value` holds.
fn element(value : @nodes.XamlValue) -> Element raise {
  guard value is Object(handle) else { fail("not an object") }
  element_of(handle)
}

///|
fn new_element(
  type_name : @nodes.XamlTypeName,
  values~ : Array[(String, @nodes.XamlValue)] = [],
  items~ : Array[@nodes.XamlValue] = [],
  entries~ : Array[(@nodes.XamlValue, @nodes.XamlValue)] = [],
  attached~ : Array[(@nodes.XamlMemberName, @nodes.XamlValue)] = [],
) -> @nodes.XamlValue {
  let kept : Array[(@nodes.XamlValue, @nodes.XamlValue)] = entries.copy()
  for item in items {
    kept.push((Null, item))
  }
  last_element.val += 1
  Object(
    element_key.wrap(type_name, {
      id: last_element.val,
      type_name,
      values: Map(values),
      items: kept,
      attached: attached.copy(),
      names: @schema.NameScope::new(),
    }),
  )
}

///|
/// A new object of the type `name` of `urn:ui`.
fn ui_element(
  name : String,
  values : Array[(String, @nodes.XamlValue)],
) -> @nodes.XamlValue {
  new_element(ui_type(name), values~)
}

///|
fn kept_getter(name : String) -> @schema.MemberGetter {
  target => element_of(target).values.get(name).unwrap_or(Null)
}

///|
fn kept_setter(name : String) -> @schema.MemberSetter {
  (target, value) => element_of(target).values[name] = value
}

///|
/// Add a member with a getter and a setter for each name and value type. A null in it is not written.
fn with_kept(
  definition : @schema.XamlTypeDefinition,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  for entry in members {
    let (name, value_type) = entry
    ignore(
      definition.add_member(
        name,
        value_type~,
        setter=kept_setter(name),
        getter=kept_getter(name),
        default_value=Null,
      ),
    )
  }
  definition
}

///|
/// A type without constructors that keeps its members.
fn kept_type(
  name : @nodes.XamlTypeName,
  members : Array[(String, @nodes.XamlTypeName)],
  content? : String,
  base? : @nodes.XamlTypeName,
  type_converter? : @schema.TypeConverter,
) -> @schema.XamlTypeDefinition {
  let definition = @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    content_property?=content,
    base_type?=base,
    type_converter?,
  ).object_key(element_key)
  with_kept(definition, members)
}

///|
/// `kept_type` with a zero-parameter constructor.
fn saved_type(
  name : @nodes.XamlTypeName,
  members : Array[(String, @nodes.XamlTypeName)],
  content? : String,
  base? : @nodes.XamlTypeName,
  type_converter? : @schema.TypeConverter,
) -> @schema.XamlTypeDefinition {
  kept_type(name, members, content?, base?, type_converter?).add_constructor(
    [],
    (_, _) => new_element(name),
  )
}

///|
/// A context in which `urn:local` has the preferred prefix `local`.
fn saved_context(
  definitions : Array[@schema.XamlTypeDefinition],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new().add_preferred_prefix(
    local_uri, "local",
  )
  for definition in definitions {
    ignore(builder.add_type(definition))
  }
  builder.build()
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
/// that the nodes load as an equal graph. The mode `SystemXaml` has no text for nodes with the construction first.
fn expect_saved(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
  expected : String,
  loads~ : Bool = true,
  settings~ : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(),
) -> Unit raise {
  let nodes = object_nodes(context, value, settings~)
  assert_eq(show(nodes), expected)
  if settings.construction_first {
    expect_loads(context, value, nodes, modes=[RoundTrip])
  } else if loads {
    expect_loads(context, value, nodes)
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

///|
/// Check that the graph of `actual` has the shape and the values of the graph of `expected`: equal objects in
/// the same places, shared in the same way. A member that is null and one that was never set are the same, and
/// so are a generated name and no name, and an empty container and one that no getter has made. `source` describes `actual`.
fn expect_same_graph(
  expected : @nodes.XamlValue,
  actual : @nodes.XamlValue,
  source : String,
) -> Unit raise {
  let pending = [(expected, actual, "the root")]
  // The elements of the two graphs that are in one place.
  let pairs : Array[(Element, Element)] = []
  while pending.pop() is Some((left, right, path)) {
    let check = (same : Bool, what : String) => {
      if !same {
        fail("\{what} differs at \{path} in \{source}")
      }
    }
    let items = match (left, @schema.as_array(left)) {
      (List(items), _) => Some(items)
      (_, Some(array)) => Some(array.items)
      _ => None
    }
    if items is Some(items) {
      guard @schema.as_array(right) is Some(array) else {
        fail("no array at \{path} in \{source}")
      }
      check(items.length() == array.items.length(), "the length")
      if @schema.as_array(left) is Some({ item_type, .. }) {
        check(item_type == array.item_type, "the item type")
      }
      for i, item in items {
        pending.push((item, array.items[i], "\{path}[\{i}]"))
      }
      continue
    }
    let left_element = if left is Object(handle) {
      element_key.unwrap(handle)
    } else {
      None
    }
    let right_element = if right is Object(handle) {
      element_key.unwrap(handle)
    } else {
      None
    }
    guard (left_element, right_element) is (Some(left), Some(right)) else {
      check(left == right, "the value")
      continue
    }
    check(left.type_name == right.type_name, "the type")
    let mut is_known = false
    for pair in pairs {
      let is_left = physical_equal(pair.0, left)
      check(is_left == physical_equal(pair.1, right), "the identity")
      is_known = is_known || is_left
    }
    if is_known {
      continue
    }
    pairs.push((left, right))
    for name in [..left.values.keys(), ..right.values.keys()] {
      let left_value = left.values.get(name).unwrap_or(Null)
      let right_value = right.values.get(name).unwrap_or(Null)
      let is_generated = left_value is (Null | String("")) &&
        right_value is String(text) &&
        text.has_prefix("__ReferenceID")
      // A getter makes its container when it is first asked for it.
      let is_untouched = match (left.values.get(name), right.values.get(name)) {
        (Some(own), None) | (None, Some(own)) =>
          own is Object(handle) &&
          element_key.unwrap(handle) is Some({ values, items, .. }) &&
          values.is_empty() &&
          items.is_empty()
        _ => false
      }
      if !is_generated && !is_untouched {
        pending.push((left_value, right_value, "\{path}.\{name}"))
      }
    }
    check(left.items.length() == right.items.length(), "the number of items")
    for i, item in left.items {
      let other = right.items[i]
      pending.push((item.0, other.0, "the key of \{path}[\{i}]"))
      pending.push((item.1, other.1, "\{path}[\{i}]"))
    }
    check(
      left.attached.length() == right.attached.length(),
      "the number of attached members",
    )
    for entry in left.attached {
      let (name, value) = entry
      guard right.attached.iter().find_first(other => other.0 == name)
        is Some((_, other)) else {
        fail("no \{name.name()} at \{path} in \{source}")
      }
      pending.push((value, other, "\{path}.(\{name.name()})"))
    }
  }
}
