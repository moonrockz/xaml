// The services that markup extensions and type converters get. The records were compared with those of a .NET 10
// program, except for the parents, which System.Xaml does not have.

///|
/// What `context` says about the place of the value.
fn place_in(context : @schema.ServiceContext) -> String {
  let object = (found : @nodes.XamlObject?) => {
    match found {
      Some(found) => who(Object(found))
      None => "-"
    }
  }
  let target = match context.target_member {
    Some(found) => "\{object(context.target_object)} \{found.name}"
    None => object(context.target_object)
  }
  let parents = context.parents
    .iter()
    .map(found => object(Some(found)))
    .collect()
  let base_uri = match context.base_uri {
    Some(uri) => " base \{uri}"
    None => ""
  }
  "\{target}; root \{object(context.root_object)}; in [\{parents.join(", ")}]\{base_uri}"
}

///|
/// Record the place of the value `what`.
fn record_place(
  trace : Array[String],
  what : String,
  context : @schema.ServiceContext?,
) -> Unit raise {
  guard context is Some(context) else { fail("no context for \{what}") }
  trace.push("\{what}: \{place_in(context)}")
}

///|
/// The records of `record_place` in `trace`.
fn places(trace : Array[String]) -> Array[String] {
  trace.filter(entry => entry.contains("; in ["))
}

///|
/// An extension without arguments that records the place of its value and gives what `provide` gives.
fn where_extension(
  trace : Array[String],
  name : String,
  provide : () -> @nodes.XamlValue,
) -> @schema.XamlTypeDefinition {
  let name = local_type(name)
  @schema.XamlTypeDefinition::new("urn:local", name.name)
  .object_key(element_key)
  .add_member("Name", value_type=@schema.string_type, setter=(target, value) => {
    element_of(target).values["Name"] = value
  })
  .add_constructor([], (_, _) => new_element(name, trace))
  .markup_extension((target, context) => {
    record_place(trace, who(Object(target)), Some(context))
    provide()
  })
}

///|
/// A type with a converter that records the place of each text and gives an object.
fn recording_text_type(
  trace : Array[String],
  name : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    type_converter=recording_converter(trace, name),
  ).object_key(element_key)
}

///|
fn recording_converter(
  trace : Array[String],
  name : @nodes.XamlTypeName,
) -> @schema.TypeConverter {
  @schema.TypeConverter::from_text((context, text) => {
    record_place(trace, text, context)
    new_element(name, trace)
  })
}

///|
/// The types of `names_context` and `reference_context` with types that record the place of their values: the
/// extensions `Where`, `Give`, which gives another extension, and `Spot`, whose parameter a converter gives, the keys
/// of `local:Keyed`, `Point`, which text creates, and the member `Place` of `Probe`. `Grid.Row` is attached.
fn place_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let spot_type = local_type("SpotExtension")
  let where_type = local_type("WhereExtension")
  reference_context(trace, more=[
    node_type(trace, ui("Probe")).add_member(
      "Place",
      value_type=@schema.object_type,
      type_converter=recording_converter(trace, ui("Point")),
      setter=(_, _) => (),
    ),
    @schema.XamlTypeDefinition::new("urn:ui", "Grid").add_attached_member(
      "Row",
      value_type=@schema.object_type,
      setter=(_, _) => (),
    ),
    where_extension(trace, "WhereExtension", () => String("value")),
    where_extension(trace, "GiveExtension", () => new_element(where_type, trace)),
    @schema.XamlTypeDefinition::new("urn:local", spot_type.name)
    .object_key(element_key)
    .add_constructor([@schema.XamlParameter::new("spot", local_type("Spot"))], (
      _,
      _,
    ) => new_element(spot_type, trace))
    .markup_extension((_, _) => Null),
    recording_text_type(trace, local_type("Spot")),
    recording_text_type(trace, local_type("KeyText")),
    recording_text_type(trace, ui("Point")),
    recorded_dictionary(trace, local_type("Keyed"), key=local_type("KeyText")),
  ])
}

///|
/// Check the places that loading `text` records.
fn expect_places(text : String, expected : Array[String]) -> Unit raise {
  let trace = []
  ignore(load(place_context(trace), text))
  let found = places(trace)
  if found != expected {
    fail(
      "\{text}\n  gives \{found.join("\n  ")}\n  and not \{expected.join("\n  ")}",
    )
  }
}

///|
test "target and parents" {
  expect_places("<Panel><Probe Tag=\"{local:Where}\"/></Panel>", [
    "WhereExtension: Probe Tag; root Panel; in [Probe, Panel]",
  ])
  expect_places("<Panel><Probe Place=\"a\"/></Panel>", [
    "a: Probe Place; root Panel; in [Probe, Panel]",
  ])
  expect_places(
    "<Panel><Probe Grid.Row=\"{local:Where Name=row}\" Tag=\"{local:Hold Item={local:Where Name=inner}}\"/></Panel>",
    [
      "row: Probe Row; root Panel; in [Probe, Panel]", "inner: HoldExtension Item; root Panel; in [HoldExtension, Probe, Panel]",
    ],
  )
}

///|
test "the target of an item" {
  expect_places(
    "<Panel><Panel.Tags><local:Where/><Probe Tag=\"{local:Where Name=in}\"/></Panel.Tags></Panel>",
    [
      "WhereExtension: Tags; root Panel; in [Panel]", "in: Probe Tag; root Panel; in [Probe, Panel]",
    ],
  )
  expect_places(
    "<Panel><Panel.Tag><local:Tags><local:Where/></local:Tags></Panel.Tag></Panel>",
    ["WhereExtension: Tags; root Panel; in [Tags, Panel]"],
  )
  // A collection evaluates the extension that an extension gives, in the same place.
  expect_places("<Panel><Panel.Tags><local:Give/></Panel.Tags></Panel>", [
    "GiveExtension: Tags; root Panel; in [Panel]", "WhereExtension: Tags; root Panel; in [Panel]",
  ])
}

///|
test "the place of positional parameters" {
  expect_places("<Panel><Probe Tag=\"{local:Wrap {local:Where}}\"/></Panel>", [
    "WhereExtension: -; root Panel; in [Probe, Panel]",
  ])
  expect_places("<Panel><Probe Tag=\"{local:Spot here}\"/></Panel>", [
    "here: Probe Tag; root Panel; in [Probe, Panel]",
  ])
}

///|
test "values without a target" {
  expect_places(
    "<Panel><Panel.Tag><local:Keyed><Probe x:Key=\"text\"/><Probe><x:Key><local:KeyText>key</local:KeyText></x:Key></Probe></local:Keyed></Panel.Tag></Panel>",
    [
      "text: -; root Panel; in [Keyed, Panel]", "key: -; root Panel; in [Keyed, Panel]",
    ],
  )
  expect_places(
    "<Panel><Panel.Resources><Probe><x:Key><local:Where/></x:Key></Probe></Panel.Resources></Panel>",
    ["WhereExtension: -; root Panel; in [Panel]"],
  )
  expect_places(
    "<Panel><Point>text</Point><Wrapper><x:Arguments><local:Where/></x:Arguments></Wrapper></Panel>",
    [
      "text: -; root Panel; in [Panel]", "WhereExtension: -; root Panel; in [Panel]",
    ],
  )
}

///|
test "a directive of an object that exists" {
  let place = "WhereExtension: Probe; root Panel; in [Probe, Panel]"
  expect_places("<Panel><Probe x:Name=\"{local:Where}\"/></Panel>", [place])
  expect_places(
    "<Panel><Panel.Resources><Probe><Probe.Tag>a</Probe.Tag><x:Key><local:Where/></x:Key></Probe></Panel.Resources></Panel>",
    [place],
  )
}

///|
test "the place of root values" {
  expect_places("<local:Where/>", [
    "WhereExtension: -; root WhereExtension; in []",
  ])
  expect_places("<Point>root</Point>", ["root: -; root -; in []"])
  expect_places(
    "<Wrapper><x:Arguments><local:Where/></x:Arguments></Wrapper>",
    ["WhereExtension: -; root -; in []"],
  )
}

///|
test "extension values in a node stream" {
  let trace = []
  let context = place_context(trace)
  let extension = new_element(local_type("WhereExtension"), trace)
  let probe = ui("Probe")
  let value = [@nodes.XamlNode::Value(extension)]
  ignore(
    load_nodes(
      context,
      object(probe, [
        prop(probe, "Tag", [value]),
        prop(probe, "Tags", [got([value])]),
      ]),
    ),
  )
  assert_eq(places(trace), [
    "WhereExtension: Probe Tag; root Probe; in [Probe]", "WhereExtension: Tags; root Probe; in [Probe]",
  ])
}

///|
/// The member `xml:base` with `value`.
fn base_member(value : Array[@nodes.XamlNode]) -> Array[@nodes.XamlNode] {
  member_of(Directive(namespace_uri=@schema.xml_namespace, name="base"), [value])
}

///|
test "the base URI of the root" {
  expect_places(
    "<Panel xml:base=\"https://example.org/app/\"><Probe Tag=\"{local:Where}\"/></Panel>",
    [
      "WhereExtension: Probe Tag; root Panel; in [Probe, Panel] base https://example.org/app/",
    ],
  )
  // It can come after the object is created and as an object.
  let trace = []
  let probe = ui("Probe")
  ignore(
    load_nodes(
      place_context(trace),
      object(probe, [
        prop(probe, "Place", [text("before")]),
        base_member(
          object(@schema.string_type, [
            directive("_Initialization", [text("urn:a")]),
          ]),
        ),
        prop(probe, "Tag", [object(local_type("WhereExtension"), [])]),
      ]),
    ),
  )
  assert_eq(places(trace), [
    "before: Probe Place; root Probe; in [Probe]", "WhereExtension: Probe Tag; root Probe; in [Probe] base urn:a",
  ])
}

///|
test "base URIs that are not accepted" {
  let context = place_context([])
  for text in ["app/", "/app", "http://[bad", ""] {
    let attribute = "xml:base=\"\{text}\""
    expect_load_error(
      context,
      "<Panel \{attribute}/>",
      ["xml:base", "\"\{text}\"", "absolute"],
      attribute,
    )
  }
  for text in ["https://example.org/", "app/"] {
    let attribute = "xml:base=\"\{text}\""
    expect_load_error(
      context,
      "<Panel><Button \{attribute}/></Panel>",
      ["xml:base", "Button", "root"],
      attribute,
    )
  }
  let base = base_member(text("urn:a"))
  expect_node_error(context, object(ui("Panel"), [base, base]), 4, [
    "base", "set twice",
  ])
  expect_node_error(
    context,
    object(ui("Panel"), [base_member([Value(Int(1))])]),
    1,
    ["xml:base", "Int(1)"],
  )
}

///|
test "the namespaces of a value" {
  let seen = []
  let look = recorded_type([], local_type("LookExtension"), members=[
    ("Text", @schema.string_type),
  ]).markup_extension((target, context) => {
    guard context
      is {
        resolve_prefix: Some(resolve_prefix),
        prefixes: Some(prefixes),
        resolve_type: Some(resolve_type),
        ..
      } else {
      fail("no services")
    }
    let declared = prefixes()
      .iter()
      .filter(entry => entry.prefix == "q")
      .map(entry => entry.namespace_uri)
      .collect()
    seen.push(
      "\{who(element_of(target).values["Text"])}: \{resolve_prefix("q").unwrap_or("-")}, [\{declared.join(" ")}], \{resolve_type("q:Panel") is Some(_)}",
    )
    Null
  })
  ignore(
    load(
      names_context([], more=[look]),
      "<Panel Tag=\"{local:Look Text=before}\"><Label xmlns:q=\"urn:outer\" Tag=\"{local:Look Text=outer}\"><Label.Target><local:Look xmlns:q=\"urn:ui\" Text=\"inner\"/></Label.Target></Label></Panel>",
    ),
  )
  assert_eq(seen, [
    "before: -, [], false", "outer: urn:outer, [urn:outer], false", "inner: urn:ui, [urn:ui], true",
  ])
}

///|
test "a context that an extension keeps" {
  let kept : Array[@schema.ServiceContext] = []
  let context = names_context([], more=[
    recorded_type([], local_type("KeepExtension")).markup_extension((_, context) => {
      kept.push(context)
      Null
    }),
  ])
  let text = "<Panel x:Name=\"root\"><Label xmlns:q=\"urn:q\" Tag=\"{local:Keep}\"/><Label x:Name=\"later\"/></Panel>"
  let check = () => {
    guard kept is [context] &&
      context.name_resolver is Some(resolver) &&
      context.prefixes is Some(prefixes) else {
      fail("no context")
    }
    assert_eq(place_in(context), "Label Tag; root root; in [Label, root]")
    assert_true(prefixes().iter().any(entry => entry.namespace_uri == "urn:q"))
    // The names belong to the load, which is over.
    for name in ["root", "later"] {
      assert_true(resolver.resolve(name) is None)
      assert_true(resolver.fixup_token([name]) is None)
    }
    kept.clear()
  }
  let (_, scope) = load_names(context, text)
  check()
  assert_true(scope.find("later") is Some(_))
  expect_load_error(
    context,
    text.replace(old="\"later\"", new="\"later\" Missing=\"1\""),
    ["Missing"],
    "Missing=\"1\"",
  )
  check()
}

///|
test "services in a deep document" {
  let count = 100_000
  let mut seen = 0
  let mut depth = 0
  let converter = @schema.TypeConverter::from_text((context, _) => {
    seen += 1
    if seen == count && context is Some({ parents, .. }) {
      depth = parents.length()
    }
    Null
  })
  let context = context_of([
    recorded_type([], ui("Panel"), content="Child", members=[
      ("Child", @schema.object_type),
    ]).add_member(
      "Place",
      value_type=@schema.object_type,
      type_converter=converter,
      setter=(_, _) => (),
    ),
  ])
  let settings = @writer.LoadSettings::new(max_depth=1_000_000)
  let text = "<Panel Place=\"a\">".repeat(count) + "</Panel>".repeat(count)
  ignore(load(context, text, settings~))
  assert_eq((seen, depth), (count, count))
}
