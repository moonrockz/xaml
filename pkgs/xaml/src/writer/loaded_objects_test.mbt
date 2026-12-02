// The fixtures of the object writer tests: types that record in one trace what a load does with them, and
// loads that give the result or the failure.

///|
/// An object of a recorded type.
priv struct Element {
  type_name : @nodes.XamlTypeName
  trace : Array[String]
  values : Map[String, @nodes.XamlValue]
}

///|
let element_key : @nodes.ObjectKey[Element] = @nodes.ObjectKey::new()

///|
fn element_of(target : @nodes.XamlObject) -> Element raise {
  guard element_key.unwrap(target) is Some(element) else {
    raise @schema.ValueError("not an element, but a \{target.type_name().name}")
  }
  element
}

///|
/// The element that `value` holds.
fn loaded(value : @nodes.XamlValue) -> Element raise {
  guard value is Object(handle) else { fail("not an object: \{shown(value)}") }
  element_of(handle)
}

///|
/// A value in a trace: the name of the type of an object, and every other value with its type.
fn shown(value : @nodes.XamlValue) -> String {
  match value {
    Null => "null"
    Bool(b) => "Boolean \{b}"
    Byte(b) => "Byte \{b.to_int()}"
    Int16(i) => "Int16 \{i.to_int()}"
    Int(i) => "Int32 \{i}"
    Int64(i) => "Int64 \{i}"
    Single(f) => "Single \{f}"
    Double(d) => "Double \{d}"
    Char(u) => "Char \{u.to_int()}"
    String(s) => "\"\{s}\""
    List(items) => "[\{items.iter().map(shown).collect().join(", ")}]"
    Object(handle) =>
      match @schema.as_type_name(value) {
        Some(name) => "type \{name.name}"
        None => handle.type_name().name
      }
  }
}

///|
fn new_element(
  name : @nodes.XamlTypeName,
  trace : Array[String],
) -> @nodes.XamlValue {
  let element = { type_name: name, trace, values: Map([]), }
  Object(element_key.wrap(name, element))
}

///|
/// A setter that records the value.
fn recorded_setter(name : String) -> @schema.MemberSetter {
  (target, value) => {
    let element = element_of(target)
    element.trace.push("\{element.type_name.name}.\{name} = \{shown(value)}")
    element.values[name] = value
  }
}

///|
fn recorded_getter(name : String) -> @schema.MemberGetter {
  target => element_of(target).values.get(name).unwrap_or(Null)
}

///|
/// A type with a zero-parameter constructor and a settable member for each name and value type, which
/// record in `trace`.
fn recorded_type(
  trace : Array[String],
  name : @nodes.XamlTypeName,
  members~ : Array[(String, @nodes.XamlTypeName)] = [],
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
  for entry in members {
    let (name, value_type) = entry
    ignore(
      definition.add_member(
        name,
        value_type~,
        setter=recorded_setter(name),
        getter=recorded_getter(name),
      ),
    )
  }
  definition.add_constructor([], (_, _) => {
    trace.push("new \{name.name}")
    new_element(name, trace)
  })
}

///|
/// Record that `target` takes `what`, and keep `value` under its position.
fn record_add(
  target : @nodes.XamlObject,
  what : String,
  value : @nodes.XamlValue,
) -> Unit raise {
  let element = element_of(target)
  element.trace.push("\{element.type_name.name} adds \{what}")
  element.values["\{element.values.length()}"] = value
}

///|
/// A collection that records its constructor and each add.
fn recorded_list(
  trace : Array[String],
  name : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  recorded_type(trace, name).collection(
    (target, value) => record_add(target, shown(value), value),
    item_type?=item,
  )
}

///|
/// A dictionary that records its constructor and each add.
fn recorded_dictionary(
  trace : Array[String],
  name : @nodes.XamlTypeName,
  key? : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  recorded_type(trace, name).dictionary(
    (target, key, value) => {
      record_add(target, "\{shown(key)} => \{shown(value)}", value)
    },
    key_type?=key,
    item_type?=item,
  )
}

///|
/// A getter of a collection of type `name` that the object makes itself.
fn own_collection(
  trace : Array[String],
  name : @nodes.XamlTypeName,
) -> @schema.MemberGetter {
  let made = new_element(name, trace)
  _ => made
}

///|
fn context_of(
  definitions : Array[@schema.XamlTypeDefinition],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  for definition in definitions {
    ignore(builder.add_type(definition))
  }
  builder.build()
}

///|
/// The value that loading `text`, with the standard declarations, gives.
fn load(
  context : @schema.SchemaContext,
  text : String,
  settings~ : @writer.LoadSettings = @writer.LoadSettings::new(),
) -> @nodes.XamlValue raise {
  let reader = @reader.XamlTextReader::new(
    document(text),
    context,
    local_scope?=settings.local_scope,
    max_depth=settings.max_depth,
    max_extension_depth=settings.max_extension_depth,
  )
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  @nodes.transfer(reader, writer)
  guard writer.result() is Some(result) else { fail("no result") }
  result
}

///|
/// Check that loading `text`, with the standard declarations, fails for a reason with every text of
/// `names`, with an error that covers the text `covers`.
fn expect_load_error(
  context : @schema.SchemaContext,
  text : String,
  names : Array[String],
  covers : String,
  settings~ : @writer.LoadSettings = @writer.LoadSettings::new(),
) -> Unit raise {
  let text = document(text)
  let reader = @reader.XamlTextReader::new(text, context)
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  let error = try @nodes.transfer(reader, writer) catch {
    error => error
  } noraise {
    _ => fail("no error")
  }
  let (message, span) = match error {
    InvalidNode(message~, span~, ..) => (message, span)
    UnbalancedStream(span~, ..) => (error.message(), span)
    ReaderFailed(..) => fail("a reader error: \{error.message()}")
  }
  for name in names {
    if !message.contains(name) {
      fail("\{name} is not in \{message}")
    }
  }
  guard span is Some(span) else { fail("no span: \{message}") }
  let covered = text[span.start.offset:span.end.offset]
    .to_owned()
    .replace(old=standard_declarations, new="")
  if covered != covers {
    fail("\{message} covers \{covered} and not \{covers}")
  }
  assert_true(writer.result() is None)
}

///|
/// The value that the node stream `root`, after the standard declarations, gives.
fn load_nodes(
  context : @schema.SchemaContext,
  root : Array[@nodes.XamlNode],
  settings~ : @writer.LoadSettings = @writer.LoadSettings::new(),
) -> @nodes.XamlValue raise {
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  @nodes.transfer(@nodes.NodeListReader::new([..standard, ..root]), writer)
  guard writer.result() is Some(result) else { fail("no result") }
  result
}

///|
/// Check that loading `root`, after the standard declarations, fails at its node `index` for a reason
/// with every text of `names`.
fn expect_node_error(
  context : @schema.SchemaContext,
  root : Array[@nodes.XamlNode],
  index : Int32,
  names : Array[String],
  settings~ : @writer.LoadSettings = @writer.LoadSettings::new(),
) -> Unit raise {
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  check_failure(writer, [..standard, ..root], standard.length() + index, names)
  assert_true(writer.result() is None)
}
