// The XAML language directives and types, the built-in markup extensions and type values (task 2.13).

///|
let xns : String = @nodes.xaml_language_namespace

///|
test "directive lookup" {
  let context = @schema.SchemaContextBuilder::new().build()
  guard context.directive(xns, "Key") is Some(key) else {
    fail("x:Key is missing")
  }
  assert_eq(key.member_name(), Directive(namespace_uri=xns, name="Key"))
  guard context.directive(@schema.xml_namespace, "space") is Some(space) else {
    fail("xml:space is missing")
  }
  assert_eq(
    space.member_name(),
    Directive(namespace_uri=@schema.xml_namespace, name="space"),
  )
  assert_eq(space.value_type, Some(@schema.string_type))
}

///|
test "complete directive set" {
  let context = @schema.SchemaContextBuilder::new().build()
  for
    name in [
      "Arguments", "AsyncRecords", "Class", "ClassAttributes", "ClassModifier", "Code",
      "ConnectionId", "FactoryMethod", "FieldModifier", "_Initialization", "_Items",
      "Key", "Members", "Name", "_PositionalParameters", "Shared", "Subclass", "SynchronousMode",
      "TypeArguments", "Uid", "_UnknownContent", "DataType", "CompileBindings",
    ] {
    guard context.directive(xns, name) is Some(directive) else {
      fail("x:\{name} is missing")
    }
    assert_true(directive.is_directive())
    assert_eq(directive.namespace_uri, xns)
  }
  for name in ["base", "lang", "space"] {
    assert_true(context.directive(@schema.xml_namespace, name) is Some(_))
  }
  assert_true(context.directive(xns, "space") is None)
  assert_true(context.directive(@schema.xml_namespace, "Key") is None)
}

///|
test "value type and locations" {
  let context = @schema.SchemaContextBuilder::new().build()
  let name = context.directive(xns, "Name").unwrap()
  assert_eq(name.value_type, Some(@schema.string_type))
  assert_eq(name.allowed_locations, { attribute: true, element: false, })
  let key = context.directive(xns, "Key").unwrap()
  assert_eq(key.value_type, Some(@schema.object_type))
  assert_eq(key.allowed_locations, { attribute: true, element: true, })
  let code = context.directive(xns, "Code").unwrap()
  assert_eq(code.allowed_locations, { attribute: true, element: true, })
  let compile_bindings = context.directive(xns, "CompileBindings").unwrap()
  assert_eq(compile_bindings.value_type, Some(@schema.boolean_type))
  assert_eq(compile_bindings.allowed_locations, {
    attribute: true,
    element: false,
  })
  let data_type = context.directive(xns, "DataType").unwrap()
  assert_eq(data_type.value_type, Some(@schema.string_type))
  assert_eq(data_type.allowed_locations, { attribute: true, element: false, })
  // System.Xaml's other declarations.
  let check = (
    name : String,
    value_type : @nodes.XamlTypeName?,
    attribute : Bool,
    element : Bool,
  ) => {
    let directive = context.directive(xns, name).unwrap()
    assert_eq(directive.value_type, value_type)
    assert_eq(directive.allowed_locations, { attribute, element, })
  }
  check("Arguments", None, true, true)
  check("_Items", None, true, true)
  check("_PositionalParameters", None, true, true)
  check("_Initialization", Some(@schema.object_type), true, true)
  check("_UnknownContent", Some(@schema.object_type), false, true)
  check("Members", None, false, true)
  check("ClassAttributes", None, false, true)
  check("ConnectionId", Some(@schema.int32_type), true, true)
  check("AsyncRecords", Some(@schema.int32_type), true, false)
  check("FactoryMethod", Some(@schema.string_type), true, true)
  check("Class", Some(@schema.string_type), true, false)
  check("TypeArguments", Some(@schema.string_type), true, false)
  check("Uid", Some(@schema.string_type), true, false)
  let lang = context.directive(@schema.xml_namespace, "lang").unwrap()
  assert_eq(lang.value_type, Some(@schema.string_type))
  assert_eq(lang.allowed_locations, { attribute: true, element: false, })
  // Other members are allowed in both forms.
  let context = ui_context()
  let padding = context
    .get_type(ui_type("Control"))
    .unwrap()
    .find_member("Padding")
    .unwrap()
  assert_eq(padding.allowed_locations, { attribute: true, element: true, })
}

///|
test "collection flag" {
  let context = @schema.SchemaContextBuilder::new().build()
  let arguments = context.directive(xns, "Arguments").unwrap()
  assert_true(arguments.is_collection_directive())
  assert_eq(arguments.item_type, Some(@schema.object_type))
  let members = context.directive(xns, "Members").unwrap()
  assert_true(members.is_collection_directive())
  assert_eq(members.item_type, Some(@schema.member_definition_type))
  for name in ["_Items", "_PositionalParameters", "ClassAttributes"] {
    let directive = context.directive(xns, name).unwrap()
    assert_true(directive.is_collection_directive())
    assert_eq(directive.item_type, Some(@schema.object_type))
  }
  let key = context.directive(xns, "Key").unwrap()
  assert_false(key.is_collection_directive())
  assert_eq(key.item_type, None)
  assert_false(
    context.directive(xns, "_Initialization").unwrap().is_collection_directive(),
  )
}

///|
test "custom directive" {
  let context = @schema.SchemaContextBuilder::new()
    .add_directive("urn:tools", "Ignore")
    .add_directive("urn:tools", "Notes", item_type=@schema.string_type, allowed_locations={
      attribute: false,
      element: true,
    })
    .build()
  guard context.directive("urn:tools", "Ignore") is Some(ignore) else {
    fail("Ignore is missing")
  }
  assert_eq(
    ignore.member_name(),
    Directive(namespace_uri="urn:tools", name="Ignore"),
  )
  assert_eq(ignore.allowed_locations, { attribute: true, element: true, })
  assert_false(ignore.is_collection_directive())
  let notes = context.directive("urn:tools", "Notes").unwrap()
  assert_true(notes.is_collection_directive())
  assert_eq(notes.allowed_locations, { attribute: false, element: true, })
}

///|
test "colliding directive" {
  assert_eq(
    conflicts(@schema.SchemaContextBuilder::new().add_directive(xns, "Key")),
    [DuplicateDirective(namespace_uri=xns, name="Key")],
  )
  // A new name in a XAML language or the XML namespace is rejected too.
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new()
      .add_directive(xns, "Extra")
      .add_directive(@schema.xaml_language_namespace_2009, "Other")
      .add_directive(@schema.xml_namespace, "id")
      .add_directive("urn:tools", "Ignore")
      .add_directive("urn:tools", "Ignore"),
    ),
    [
      DuplicateDirective(namespace_uri=xns, name="Extra"),
      DuplicateDirective(namespace_uri=xns, name="Other"),
      DuplicateDirective(namespace_uri=@schema.xml_namespace, name="id"),
      DuplicateDirective(namespace_uri="urn:tools", name="Ignore"),
    ],
  )
}

///|
test "language type lookup" {
  let context = @schema.SchemaContextBuilder::new().build()
  assert_eq(
    context.lookup_type(xns, "TimeSpan").unwrap().name,
    @schema.time_span_type,
  )
  assert_eq(context.lookup_type(xns, "Uri").unwrap().name, @schema.uri_type)
  for
    name in [
      "Boolean", "Byte", "Char", "Decimal", "Double", "Int16", "Int32", "Int64",
      "Object", "Single", "String", "TimeSpan", "Uri", "Member", "Property",
    ] {
    guard context.lookup_type(xns, name) is Some(t) else {
      fail("x:\{name} is missing")
    }
    assert_eq(t.name, @nodes.XamlTypeName::new(xns, name))
  }
  assert_true(context.lookup_type(xns, "XData") is None)
}

///|
test "property definition members" {
  let context = @schema.SchemaContextBuilder::new().build()
  let property = context.get_type(@schema.property_definition_type).unwrap()
  let definition = context.get_type(@schema.member_definition_type).unwrap()
  assert_eq(property.base_type, Some(@schema.member_definition_type))
  assert_true(definition.is_abstract())
  assert_false(property.is_abstract())
  assert_true(definition.default_constructor() is None)
  assert_eq(
    property.find_member("Name").unwrap().declaring_type,
    Some(@schema.property_definition_type),
  )
  assert_eq(
    property.find_member("Type").unwrap().value_type,
    Some(@schema.type_value_type),
  )
  assert_eq(
    property.find_member("Modifier").unwrap().value_type,
    Some(@schema.string_type),
  )
  assert_true(property.find_member("Attributes") is Some(_))
  assert_true(definition.find_member("Type") is None)
  assert_true(
    context.is_assignable(
      @schema.property_definition_type, @schema.member_definition_type,
    ),
  )
}

///|
test "short and suffixed names" {
  let context = @schema.SchemaContextBuilder::new().build()
  let pairs = [
    ("Type", @schema.type_extension_type),
    ("Array", @schema.array_extension_type),
    ("Null", @schema.null_extension_type),
    ("Static", @schema.static_extension_type),
  ]
  for pair in pairs {
    let (short, identity) = pair
    guard context.lookup_type(xns, short) is Some(by_short) else {
      fail("x:\{short} is missing")
    }
    guard context.lookup_type(xns, short + "Extension") is Some(by_suffix) else {
      fail("x:\{short}Extension is missing")
    }
    assert_eq(by_short.name, identity)
    assert_eq(by_suffix.name, identity)
    assert_eq(identity.name, short + "Extension")
    assert_true(by_short.is_markup_extension())
    assert_eq(
      context.lookup_type_in_braces(xns, short).map(t => t.name),
      Some(identity),
    )
    // Both spellings name one type, under either XAML language URI.
    assert_eq(
      context
      .get_type(
        @nodes.XamlTypeName::new(@schema.xaml_language_namespace_2009, short),
      )
      .map(t => t.name),
      Some(identity),
    )
    assert_true(
      context.is_assignable(@nodes.XamlTypeName::new(xns, short), identity),
    )
  }
  assert_eq(
    context.lookup_type(xns, "Reference").map(t => t.name),
    Some(@schema.reference_type),
  )
  assert_eq(
    context.lookup_type(xns, "ReferenceExtension").map(t => t.name),
    Some(@schema.reference_type),
  )
  assert_eq(@schema.reference_type.name, "Reference")
  // A type of another namespace is not renamed.
  assert_true(
    @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Type"))
    .build()
    .lookup_type(ui, "Type")
    .map(t => t.name) ==
    Some(ui_type("Type")),
  )
}

///|
test "extension members and constructors" {
  let context = @schema.SchemaContextBuilder::new().build()
  let type_extension = context.get_type(@schema.type_extension_type).unwrap()
  assert_eq(
    type_extension.find_member("Type").unwrap().constructor_argument,
    Some("type"),
  )
  assert_eq(
    type_extension.find_member("TypeName").unwrap().value_type,
    Some(@schema.string_type),
  )
  assert_eq(
    type_extension.positional_signature(1).unwrap().parameters[0].name,
    "type",
  )
  let static_extension = context
    .get_type(@schema.static_extension_type)
    .unwrap()
  assert_eq(
    static_extension.find_member("Member").unwrap().constructor_argument,
    Some("member"),
  )
  assert_eq(
    static_extension.find_member("MemberType").unwrap().value_type,
    Some(@schema.type_value_type),
  )
  assert_eq(
    static_extension.positional_signature(1).unwrap().parameters[0].name,
    "member",
  )
  assert_true(static_extension.default_constructor() is Some(_))
  let array_extension = context.get_type(@schema.array_extension_type).unwrap()
  assert_eq(array_extension.content_property, Some("Items"))
  assert_eq(
    array_extension.find_member("Type").unwrap().constructor_argument,
    Some("type"),
  )
  assert_eq(
    array_extension
    .positional_signature(1)
    .unwrap()
    .parameter_types()
    .iter()
    .collect(),
    [@schema.type_value_type],
  )
  let reference = context.get_type(@schema.reference_type).unwrap()
  assert_eq(reference.content_property, Some("Name"))
  assert_eq(
    reference.find_member("Name").unwrap().constructor_argument,
    Some("name"),
  )
  assert_eq(
    reference.positional_signature(1).unwrap().parameters[0].name,
    "name",
  )
  let null_extension = context.get_type(@schema.null_extension_type).unwrap()
  assert_eq(null_extension.members().count(), 0)
  assert_eq(null_extension.content_property, None)
}

///|
/// A load context that resolves `local:` to `urn:ui`.
fn local_load_context(
  context : @schema.SchemaContext,
  name_resolver? : @schema.NameResolver,
) -> @schema.ServiceContext {
  @schema.ServiceContext::for_load(
    context,
    resolve_prefix=prefix => {
      match prefix {
        "local" => Some(ui)
        "x" => Some(xns)
        _ => None
      }
    },
    prefixes=() => [],
    name_resolver?,
  )
}

///|
/// Evaluate a built-in extension built with its default constructor and the member `values`.
fn evaluate(
  context : @schema.SchemaContext,
  extension : @nodes.XamlTypeName,
  values : Array[(String, @nodes.XamlValue)],
  services : @schema.ServiceContext,
) -> @nodes.XamlValue raise {
  let t = context.get_type(extension).unwrap()
  let handle = construct(t)
  for entry in values {
    t.find_member(entry.0).unwrap().setter().unwrap()(handle, entry.1)
  }
  t.value_provider().unwrap()(handle, services)
}

///|
test "static extension values" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Colors").add_static_member(
        "Red",
        value=String("red"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Edges").enumeration(Int32, [
        ("Left", 1),
      ]),
    )
    .build()
  let services = local_load_context(context)
  let static_type = @schema.static_extension_type
  assert_eq(
    evaluate(
      context,
      static_type,
      [("Member", String("local:Colors.Red"))],
      services,
    ),
    String("red"),
  )
  assert_eq(
    evaluate(
      context,
      static_type,
      [
        ("Member", String("Red")),
        ("MemberType", @schema.type_value(ui_type("Colors"))),
      ],
      services,
    ),
    String("red"),
  )
  assert_eq(
    @schema.as_enum_value(
      evaluate(
        context,
        static_type,
        [("Member", String("local:Edges.Left"))],
        services,
      ),
    ),
    Some({ type_name: ui_type("Edges"), bits: 1, }),
  )
  let failure = (values : Array[(String, @nodes.XamlValue)]) => {
    try evaluate(context, static_type, values, services) catch {
      error => @schema.error_message(error)
    } noraise {
      _ => "no error"
    }
  }
  assert_true(
    failure([("Member", String("local:Colors.Teal"))]).contains(
      "local:Colors.Teal",
    ),
  )
  assert_true(
    failure([("Member", String("local:Missing.Red"))]).contains("local:Missing"),
  )
  assert_true(failure([("Member", String("Red"))]).contains("Red"))
  assert_true(failure([]).contains("Member"))
}

///|
test "array extension values" {
  let context = @schema.SchemaContextBuilder::new().build()
  let services = local_load_context(context)
  let t = context.get_type(@schema.array_extension_type).unwrap()
  let items = t.find_member("Items").unwrap()
  assert_eq(items.value_type, Some(@schema.object_list_type))
  assert_true(items.setter() is None)
  let handle = construct(t)
  t.find_member("Type").unwrap().setter().unwrap()(
    handle,
    @schema.type_value(@schema.string_type),
  )
  guard items.getter().unwrap()(handle) is Object(list) else {
    fail("Items is not an object")
  }
  let list_type = context.get_type(list.type_name()).unwrap()
  assert_eq(list_type.name, @schema.object_list_type)
  list_type.item_adder().unwrap()(list, String("a"))
  list_type.item_adder().unwrap()(list, String("b"))
  assert_eq(list_type.item_enumerator().unwrap()(list).iter().collect(), [
    String("a"),
    String("b"),
  ])
  let value = t.value_provider().unwrap()(handle, services)
  assert_eq(
    @schema.as_array(value),
    Some(
      @schema.XamlArray::new(@schema.string_type, [String("a"), String("b")]),
    ),
  )
  guard value is Object(array_handle) else { fail("not an object") }
  assert_eq(array_handle.type_name(), @schema.array_value_type)
  // An item that is not of the item type, and a missing type.
  list_type.item_adder().unwrap()(list, Int(1))
  let wrong = try t.value_provider().unwrap()(handle, services) catch {
    error => @schema.error_message(error)
  } noraise {
    _ => "no error"
  }
  assert_true(wrong.contains("x:Int32") || wrong.contains("Int32"))
  let untyped = construct(t)
  let missing = try t.value_provider().unwrap()(untyped, services) catch {
    error => @schema.error_message(error)
  } noraise {
    _ => "no error"
  }
  assert_true(missing.contains("Type"))
  // The positional signature takes the item type.
  guard t
    .positional_signature(1)
    .unwrap()
    .invoke([], [@schema.type_value(@schema.int32_type)])
    is Object(typed) else {
    fail("no object")
  }
  assert_eq(
    @schema.as_array(t.value_provider().unwrap()(typed, services)),
    Some(@schema.XamlArray::new(@schema.int32_type, [])),
  )
}

///|
test "reference extension values" {
  let target_key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  let ok = target_key.wrap(ui_type("Button"), "ok")
  let token = target_key.wrap(ui_type("Token"), "token")
  let requests : Array[(Array[String], Bool)] = []
  let resolver = @schema.NameResolver::new(
    resolve=name => {
      match name {
        "ok" => Some({ value: Object(ok), fully_initialized: true, })
        "busy" => Some({ value: Object(ok), fully_initialized: false, })
        _ => None
      }
    },
    fixup_token=(names, direct) => {
      requests.push((names.iter().collect(), direct))
      Some(token)
    },
  )
  let context = @schema.SchemaContextBuilder::new().build()
  let services = local_load_context(context, name_resolver=resolver)
  let reference = @schema.reference_type
  assert_eq(
    evaluate(context, reference, [("Name", String("ok"))], services),
    Object(ok),
  )
  assert_eq(
    evaluate(context, reference, [("Name", String("later"))], services),
    Object(token),
  )
  // A resolver gives an object that is not fully initialized only after the document ends.
  assert_eq(
    evaluate(context, reference, [("Name", String("busy"))], services),
    Object(ok),
  )
  assert_eq(requests, [(["later"], true)])
  let empty = try
    evaluate(context, reference, [("Name", String(""))], services)
  catch {
    error => @schema.error_message(error)
  } noraise {
    _ => "no error"
  }
  assert_true(empty.contains("x:Reference"))
}

///|
test "type value type identity" {
  let context = @schema.SchemaContextBuilder::new().build()
  assert_eq(@schema.type_value_type.namespace_uri, "urn:moonrockz:xaml")
  assert_eq(@schema.type_value_type.namespace_uri, @schema.moonrockz_namespace)
  assert_eq(@schema.type_value_type.name, "TypeValue")
  guard context.lookup_type(@schema.moonrockz_namespace, "TypeValue") is Some(t) else {
    fail("TypeValue is missing")
  }
  assert_eq(t.name, @schema.type_value_type)
  assert_true(t.name != @schema.type_extension_type)
  assert_true(
    context.lookup_type(xns, "Type").map(t => t.name) !=
    Some(@schema.type_value_type),
  )
  guard @schema.type_value(ui_type("Gauge")) is Object(handle) else {
    fail("a type value is an object")
  }
  assert_eq(handle.type_name(), @schema.type_value_type)
  assert_eq(
    @schema.value_type_name(@schema.type_value(ui_type("Gauge"))),
    Some(@schema.type_value_type),
  )
}

///|
test "member of the type-value type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Gauge"))
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Probe").add_member(
        "Kind",
        value_type=@schema.type_value_type,
      ),
    )
    .build()
  let kind = context
    .get_type(ui_type("Probe"))
    .unwrap()
    .find_member("Kind")
    .unwrap()
  let value = context.convert_member_value(
    kind,
    String("local:Gauge"),
    context=local_load_context(context),
  )
  assert_eq(value, @schema.type_value(ui_type("Gauge")))
}

///|
test "x:Object constructs a new object each time" {
  let context = @schema.SchemaContextBuilder::new().build()
  let object = context.get_type(@schema.object_type).unwrap()
  guard object.default_constructor() is Some(_) else {
    fail("x:Object has no zero-parameter constructor")
  }
  let create = () => {
    let found = context.select_constructor(object, [])
    let value = found.selected.invoke([], found.arguments)
    context.check_result(object, found.selected, value)
    value
  }
  let first = create()
  assert_true(first == first)
  assert_false(first == create())
  guard first is Object(handle) else { fail("expected an object") }
  assert_eq(handle.type_name(), @schema.object_type)
}
