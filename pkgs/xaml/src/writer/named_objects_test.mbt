// The fixtures of the tests of names and references: types that record in one trace when members are set and
// when initialization begins and ends, with the names of the objects.

///|
/// A value in a trace: the name of an object, else the name of its type, and the items of an array.
fn who(value : @nodes.XamlValue) -> String {
  match value {
    String(text) => text
    Object(handle) =>
      match (element_key.unwrap(handle), @schema.as_array(value)) {
        (Some({ values, type_name, .. }), _) =>
          match values.get("Name") {
            Some(String(name)) => name
            _ => type_name.name
          }
        (None, Some(array)) =>
          "[\{array.items.iter().map(who).collect().join(", ")}]"
        _ => shown(value)
      }
    _ => shown(value)
  }
}

///|
/// The value of the member `name` of `value`, null when nothing set it.
fn value_in(value : @nodes.XamlValue, name : String) -> @nodes.XamlValue raise {
  loaded(value).values.get(name).unwrap_or(Null)
}

///|
/// The items of the collection member `name` of `value`.
fn items_of(
  value : @nodes.XamlValue,
  name : String,
) -> Array[@nodes.XamlValue] raise {
  guard loaded(value).values.get(name) is Some(collection) else { return [] }
  loaded(collection).values.values().collect()
}

///|
/// A getter of a collection of type `type_` that each object makes for itself.
fn lazy_collection(
  name : String,
  type_ : @nodes.XamlTypeName,
) -> @schema.MemberGetter {
  target => {
    let element = element_of(target)
    match element.values.get(name) {
      Some(made) => made
      None => {
        let made = new_element(type_, element.trace)
        element.values[name] = made
        made
      }
    }
  }
}

///|
/// A type with `Name`, its `x:Name` alias, the members `Target`, `Tag` and `Content`, the collections `Children`,
/// its content, and `Tags`, the dictionary `Resources`, and initialization callbacks. Its constructor and
/// `Content` record nothing.
fn node_type(
  trace : Array[String],
  type_ : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  let mut definition = @schema.XamlTypeDefinition::new(
      type_.namespace_uri,
      type_.name,
      content_property="Children",
    )
    .object_key(element_key)
    .aliased_member(Name, "Name")
  for entry in [("Children", "Nodes"), ("Tags", "Tags"), ("Resources", "Table")] {
    let (name, list) = entry
    definition = definition.add_member(
      name,
      value_type=local_type(list),
      getter=lazy_collection(name, local_type(list)),
    )
  }
  for name in ["Name", "Target", "Tag", "Content"] {
    definition = definition.add_member(
      name,
      value_type=if name == "Name" {
        @schema.string_type
      } else {
        @schema.object_type
      },
      setter=(target, value) => {
        if name != "Content" {
          trace.push("set \{who(Object(target))}.\{name} = \{who(value)}")
        }
        element_of(target).values[name] = value
      },
      getter=recorded_getter(name),
    )
  }
  definition
  .add_constructor([], (_, _) => new_element(type_, trace))
  .initialization(begin=target => trace.push("begin \{who(Object(target))}"), end=target => {
    trace.push("end \{who(Object(target))}")
  })
}

///|
/// The name scope that `target` holds.
fn own_scope(target : @nodes.XamlObject) -> @schema.NameScope raise {
  let element = element_of(target)
  if element.values.get("scope") is Some(value) {
    guard @schema.as_name_scope(value) is Some(scope) else {
      fail("not a name scope")
    }
    return scope
  }
  let scope = @schema.NameScope::new()
  element.values["scope"] = @schema.name_scope_value(scope)
  scope
}

///|
/// Make `definition` a name scope that records each registration.
fn with_scope(
  definition : @schema.XamlTypeDefinition,
  trace : Array[String],
) -> @schema.XamlTypeDefinition {
  definition.name_scope(lookup=(target, name) => own_scope(target).find(name), register=(
    target,
    name,
    value,
  ) => {
    trace.push("register \{name} in \{who(Object(target))}")
    own_scope(target).register(name, value)
  })
}

///|
/// Give `definition` the name-scope property `NameScope`.
fn with_scope_property(
  definition : @schema.XamlTypeDefinition,
) -> @schema.XamlTypeDefinition {
  definition
  .add_member(
    "NameScope",
    value_type=@schema.object_type,
    getter=recorded_getter("NameScope"),
    setter=(target, value) => element_of(target).values["NameScope"] = value,
  )
  .name_scope_property("NameScope")
}

///|
/// `Panel`, `Label`, `Button` and `Window`, the name scope `local:Card` and the type `local:Part` with a
/// name-scope property, and what `more` adds.
fn names_context(
  trace : Array[String],
  more~ : Array[@schema.XamlTypeDefinition] = [],
) -> @schema.SchemaContext raise {
  let table = @schema.XamlTypeDefinition::new("urn:local", "Table")
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(local_type("Table"), trace))
    .dictionary((target, key, value) => {
      trace.push("add \{who(key)}: \{who(value)}")
      element_of(target).values[who(key)] = value
    })
  let list = (name : String) => {
    @schema.XamlTypeDefinition::new("urn:local", name)
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(local_type(name), trace))
    .collection((target, value) => {
      let element = element_of(target)
      if name == "Tags" {
        trace.push("add \{who(value)}")
      }
      element.values["\{element.values.length()}"] = value
    })
  }
  context_of(
    [
      node_type(trace, ui("Panel")),
      node_type(trace, ui("Label")),
      node_type(trace, ui("Button")),
      node_type(trace, ui("Window")),
      with_scope(node_type(trace, local_type("Card")), trace),
      with_scope_property(node_type(trace, local_type("Part"))),
      list("Nodes"),
      list("Tags"),
      table,
      ..more,
    ],
  )
}

///|
/// The value and the root name scope that loading `text`, with the standard declarations, gives.
fn load_names(
  context : @schema.SchemaContext,
  text : String,
  settings~ : @writer.LoadSettings = @writer.LoadSettings::new(),
) -> (@nodes.XamlValue, @writer.LoadedNameScope) raise {
  let reader = @reader.XamlTextReader::new(document(text), context)
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  @nodes.transfer(reader, writer)
  guard writer.result() is Some(result) &&
    writer.root_name_scope() is Some(scope) else {
    fail("no result")
  }
  (result, scope)
}
