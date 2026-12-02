///|
let ui = "urn:ui"

///|
fn ui_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, name)
}

///|
fn conflicts(
  builder : @schema.SchemaContextBuilder,
) -> Array[@schema.SchemaConflict] {
  try builder.build() catch {
    Conflicts(list) => list.iter().collect()
  } noraise {
    _ => []
  }
}

///|
fn ui_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new()
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Control")
    .add_member("Padding", value_type=@schema.double_type)
    .add_member("Content")
    .content_property("Content"),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Button", base_type=ui_type("Control")).add_member(
      "IsDefault",
      value_type=@schema.boolean_type,
    ),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "Grid").add_attached_member(
      "Row",
      value_type=@schema.int32_type,
    ),
  )
  .build()
}

///|
test "look up a registered type" {
  let context = ui_context()
  guard context.lookup_type(ui, "Button") is Some(button) else {
    fail("Button is not registered")
  }
  assert_eq(button.name, ui_type("Button"))
  assert_eq(button.base_type, Some(ui_type("Control")))
  guard button.find_member("IsDefault") is Some(is_default) else {
    fail("IsDefault is missing")
  }
  assert_eq(is_default.kind, Property)
  assert_eq(is_default.value_type, Some(@schema.boolean_type))
  assert_eq(
    is_default.member_name(),
    Member(owner=ui_type("Button"), name="IsDefault"),
  )
}

///|
test "unknown type" {
  let context = ui_context()
  assert_true(context.lookup_type(ui, "Slider") is None)
  assert_true(context.lookup_type("urn:other", "Button") is None)
}

///|
test "inherited members and content property" {
  let context = ui_context()
  guard context.get_type(ui_type("Button")) is Some(button) else {
    fail("Button is not registered")
  }
  let names = button.members().map(m => m.name).collect()
  assert_eq(names, ["Padding", "Content", "IsDefault"])
  guard button.find_member("Padding") is Some(padding) else {
    fail("Padding is not inherited")
  }
  assert_eq(padding.declaring_type, Some(ui_type("Control")))
  assert_eq(button.content_property, Some("Content"))
  assert_eq(button.content_member().map(m => m.name), Some("Content"))
  assert_true(context.is_assignable(ui_type("Button"), ui_type("Control")))
  assert_false(context.is_assignable(ui_type("Control"), ui_type("Button")))
}

///|
test "duplicate type" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
  let found = conflicts(builder)
  assert_eq(found, [DuplicateType(namespace_uri=ui, name="Button", arity=0)])
  let message = found[0].message()
  assert_true(message.contains("urn:ui"))
  assert_true(message.contains("Button"))
}

///|
test "a type that conflicts with a built-in type" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(@nodes.xaml_language_namespace, "String"),
  )
  assert_eq(conflicts(builder), [
    DuplicateType(
      namespace_uri=@nodes.xaml_language_namespace,
      name="String",
      arity=0,
    ),
  ])
}

///|
test "duplicate members within each name space" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(ui, "Grid")
    .add_member("Width")
    .add_member("Width")
    .add_attached_member("Row")
    .add_member("Row")
    .add_attached_member("Row")
    .add_static_member("Width", value=Int(1)),
  )
  assert_eq(conflicts(builder), [
    DuplicateMember(ui_type("Grid"), "Width"),
    DuplicateMember(ui_type("Grid"), "Row"),
    DuplicateMember(ui_type("Grid"), "Width"),
  ])
}

///|
test "every conflict is reported" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "A", base_type=ui_type("B")))
    .add_type(@schema.XamlTypeDefinition::new(ui, "B", base_type=ui_type("A")))
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "C", base_type=ui_type("Missing")),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "D", content_property="Nothing"),
    )
    .add_directive(@nodes.xaml_language_namespace, "Key")
  let found = conflicts(builder)
  assert_eq(found, [
    BaseTypeCycle(ui_type("A")),
    BaseTypeCycle(ui_type("B")),
    UnknownBaseType(ui_type("C"), base=ui_type("Missing")),
    UnknownMember(ui_type("D"), "Nothing"),
    DuplicateDirective(namespace_uri=@nodes.xaml_language_namespace, name="Key"),
  ])
  let message = try builder.build() |> ignore catch {
    error => error.message()
  } noraise {
    _ => fail("expected an error")
  }
  for conflict in found {
    assert_true(message.contains(conflict.message()))
  }
}

///|
test "directive lookup" {
  let context = @schema.SchemaContextBuilder::new().build()
  guard context.directive(@nodes.xaml_language_namespace, "Key") is Some(key) else {
    fail("x:Key is missing")
  }
  assert_eq(key.kind, Directive)
  assert_eq(key.name, "Key")
  assert_eq(
    key.member_name(),
    Directive(namespace_uri=@nodes.xaml_language_namespace, name="Key"),
  )
  for
    name in [
      "Name", "Uid", "_Items", "_PositionalParameters", "_Initialization",
    ] {
    assert_true(
      context.directive(@nodes.xaml_language_namespace, name) is Some(_),
    )
  }
  assert_true(context.directive(ui, "Key") is None)
}

///|
test "registered directives of other namespaces" {
  let context = @schema.SchemaContextBuilder::new()
    .add_directive("urn:design", "Ignorable")
    .build()
  assert_true(context.directive("urn:design", "Ignorable") is Some(_))
}

///|
test "built-in markup extensions" {
  let context = @schema.SchemaContextBuilder::new().build()
  let ns = @nodes.xaml_language_namespace
  guard context.lookup_type_in_braces(ns, "Null") is Some(null_extension) else {
    fail("x:Null is missing")
  }
  assert_eq(null_extension.name, @schema.null_extension_type)
  guard context.lookup_type_in_braces(ns, "Type") is Some(type_extension) else {
    fail("x:Type is missing")
  }
  assert_eq(type_extension.name, @schema.type_extension_type)
  assert_true(type_extension.positional_signature(1) is Some(_))
}

///|
test "x:Null and x:Type provide values" {
  let context = @schema.SchemaContextBuilder::new().build()
  let ns = @nodes.xaml_language_namespace
  let markup = @schema.ServiceContext::for_load(
    context,
    resolve_prefix=_ => None,
    prefixes=() => [],
    resolve_type=name => {
      if name == "local:Button" {
        Some(ui_type("Button"))
      } else {
        None
      }
    },
  )
  guard context.lookup_type_in_braces(ns, "Null") is Some(null_extension) else {
    fail("x:Null is missing")
  }
  let null_object = construct(null_extension)
  assert_eq(null_extension.value_provider().unwrap()(null_object, markup), Null)
  guard context.lookup_type_in_braces(ns, "Type") is Some(type_extension) else {
    fail("x:Type is missing")
  }
  let type_object = construct(type_extension)
  let type_name = type_extension.find_member("TypeName").unwrap()
  type_name.setter().unwrap()(type_object, String("local:Button"))
  let value = type_extension.value_provider().unwrap()(type_object, markup)
  assert_eq(@schema.as_type_name(value), Some(ui_type("Button")))
  type_name.setter().unwrap()(type_object, String("local:Slider"))
  let unresolved = Ok(
    type_extension.value_provider().unwrap()(type_object, markup),
  ) catch {
    e => Err(e)
  }
  assert_true(unresolved is Err(_))
}

///|
test "the last of Type and TypeName decides an x:Type" {
  // `TypeExtension` clears the other property in each setter (`TypeExtension.cs:89-122`).
  let context = @schema.SchemaContextBuilder::new().build()
  let markup = @schema.ServiceContext::for_load(
    context,
    resolve_prefix=_ => None,
    prefixes=() => [],
    resolve_type=name => Some(ui_type(name)),
  )
  guard context.get_type(@schema.type_extension_type) is Some(type_extension) else {
    fail("x:Type is missing")
  }
  let set = (
    target : @nodes.XamlObject,
    name : String,
    value : @nodes.XamlValue,
  ) => {
    type_extension.find_member(name).unwrap().setter().unwrap()(target, value)
  }
  let provided = (target : @nodes.XamlObject) => {
    @schema.as_type_name(
      type_extension.value_provider().unwrap()(target, markup),
    )
  }
  let name_last = construct(type_extension)
  set(name_last, "Type", @schema.type_value(ui_type("Button")))
  set(name_last, "TypeName", String("Slider"))
  assert_eq(provided(name_last), Some(ui_type("Slider")))
  let type_last = construct(type_extension)
  set(type_last, "TypeName", String("Slider"))
  set(type_last, "Type", @schema.type_value(ui_type("Button")))
  assert_eq(provided(type_last), Some(ui_type("Button")))
}

///|
test "built-in value converters" {
  let context = @schema.SchemaContextBuilder::new().build()
  let convert = (type_name : @nodes.XamlTypeName, text : String) => {
    let converter = context
      .get_type(type_name)
      .unwrap()
      .type_converter()
      .unwrap()
    Some(converter.convert_from(String(text))) catch {
      _ => None
    }
  }
  assert_eq(convert(@schema.string_type, " a "), Some(String(" a ")))
  assert_eq(convert(@schema.int32_type, " 42 "), Some(Int(42)))
  assert_eq(convert(@schema.int32_type, "4x"), None)
  assert_eq(
    convert(@schema.int64_type, "-9000000000"),
    Some(Int64(-9000000000L)),
  )
  assert_eq(convert(@schema.double_type, "2.5"), Some(Double(2.5)))
  assert_eq(convert(@schema.boolean_type, "True"), Some(Bool(true)))
  assert_eq(convert(@schema.boolean_type, "false"), Some(Bool(false)))
  assert_eq(convert(@schema.boolean_type, "yes"), None)
}

///|
test "attached member lookup" {
  let context = ui_context()
  guard context.resolve_attached_member(ui, "Grid.Row") is Some(row) else {
    fail("Grid.Row is missing")
  }
  assert_eq(row.name, "Row")
  assert_eq(row.kind, Attached)
  assert_eq(row.declaring_type, Some(ui_type("Grid")))
  assert_eq(row.member_name(), Attached(owner=ui_type("Grid"), name="Row"))
  assert_true(context.attached_member(ui_type("Grid"), "Row") is Some(_))
  assert_true(context.resolve_attached_member(ui, "Grid.Column") is None)
  assert_true(context.resolve_attached_member(ui, "Panel.Row") is None)
  assert_true(context.resolve_attached_member("urn:other", "Grid.Row") is None)
  assert_true(context.resolve_attached_member(ui, "Row") is None)
  assert_true(context.resolve_attached_member(ui, "Grid.") is None)
  // An attached member is not a declared member of its owner.
  assert_true(
    context.get_type(ui_type("Grid")).unwrap().find_member("Row") is None,
  )
}

///|
test "types of a namespace" {
  let context = ui_context()
  let names = context.types_in(ui).map(t => t.name.name)
  assert_eq(names, ["Control", "Button", "Grid"])
}

///|
test "derived types inherit converters, collection behavior and markup extensions" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Brush",
        type_converter=@schema.TypeConverter::from_text((_, text) => {
          String(text)
        }),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "SolidBrush",
        base_type=ui_type("Brush"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Items").collection((_, _) => ()),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "MoreItems",
        base_type=ui_type("Items"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Lookup")
      .add_member("Key")
      .add_constructor(
        [@schema.XamlParameter::new("key", @schema.string_type)],
        (_, _) => Null,
      )
      .markup_extension((_, _) => Null),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "FastLookup",
        base_type=ui_type("Lookup"),
      ),
    )
  let context = builder.build()
  assert_true(
    context.get_type(ui_type("SolidBrush")).unwrap().type_converter() is Some(_),
  )
  assert_true(context.get_type(ui_type("MoreItems")).unwrap().is_collection())
  let fast = context.get_type(ui_type("FastLookup")).unwrap()
  assert_true(fast.is_markup_extension())
  // Constructors are not inherited.
  assert_eq(fast.constructors().length(), 0)
  assert_true(fast.positional_signature(1) is None)
  assert_true(fast.default_constructor() is None)
}

///|
test "a bad content property is reported once, on the declaring type" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Base", content_property="Nothing"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Derived", base_type=ui_type("Base")),
    )
  assert_eq(conflicts(builder), [UnknownMember(ui_type("Base"), "Nothing")])
}

///|
test "names in braces prefer the Extension suffix" {
  let extension = (name : String) => {
    @schema.XamlTypeDefinition::new(ui, name).markup_extension((_, _) => Null)
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(extension("Bind"))
    .add_type(extension("BindExtension"))
    .add_type(extension("Echo"))
    .build()
  let found = (name : String) => {
    context.lookup_type_in_braces(ui, name).map(t => t.name.name)
  }
  assert_eq(found("Bind"), Some("BindExtension"))
  assert_eq(found("BindExtension"), Some("BindExtension"))
  assert_eq(found("Echo"), Some("Echo"))
  assert_eq(found("EchoExtension"), None)
}

///|
test "names in braces are not filtered by kind" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Gauge"))
    .add_type(@schema.XamlTypeDefinition::new(ui, "EchoExtension"))
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Echo").markup_extension((_, _) => {
        Null
      }),
    )
    .build()
  let found = (name : String) => {
    context.lookup_type_in_braces(ui, name).map(t => t.name.name)
  }
  assert_eq(found("Gauge"), Some("Gauge"))
  assert_eq(found("Echo"), Some("EchoExtension"))
  assert_eq(
    context
    .lookup_type_in_braces(@nodes.xaml_language_namespace, "String")
    .map(t => t.name),
    Some(@schema.string_type),
  )
}

///|
test "names in braces have an arity and a scope" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Markup", "Pick"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new_clr(
        "MyApp",
        "MyApp.Markup",
        "PickExtension",
        type_parameters=["T"],
      ),
    )
    .build()
  let uri = "clr-namespace:MyApp.Markup"
  let found = (arity : Int32, local_scope : String?) => {
    context
    .lookup_type_in_braces(uri, "Pick", arity~, local_scope?)
    .map(t => t.name.name)
  }
  assert_eq(found(0, Some("MyApp")), Some("Pick"))
  assert_eq(found(1, Some("MyApp")), Some("PickExtension"))
  assert_eq(found(2, Some("MyApp")), None)
  assert_eq(found(0, None), None)
  let message = try
    context.lookup_type_in_braces("clr-namespace:", "Pick") |> ignore
  catch {
    e => e.message()
  } noraise {
    _ => ""
  }
  assert_true(message != "")
}

///|
test "x:Type values compare by type name" {
  assert_eq(
    @schema.type_value(ui_type("Button")),
    @schema.type_value(ui_type("Button")),
  )
  assert_true(
    @schema.type_value(ui_type("Button")) != @schema.type_value(ui_type("Grid")),
  )
}

///|
/// The member rule that a schema-backed writer applies: the resolved member's name as identity,
/// the name itself for a name that resolves to nothing.
fn resolved_rule(
  context : @schema.SchemaContext,
) -> (@nodes.XamlMemberName) -> @nodes.MemberRule {
  name => {
    let resolved = match name {
      Member(owner~, name~) =>
        context.get_type(owner).bind(t => t.find_member(name))
      Attached(owner~, name~) => context.attached_member(owner, name)
      Directive(namespace_uri~, name~) => context.directive(namespace_uri, name)
      UnknownDirective(..) => None
    }
    let identity = match resolved {
      Some(m) => m.member_name()
      None => name
    }
    { identity, values: AtMostOne, }
  }
}

///|
test "a member inherited through two owners is one member" {
  let context = ui_context()
  let validator = @nodes.NodeStreamValidator::new(
    member_rule=resolved_rule(context),
  )
  let second : @nodes.XamlNode = StartMember(
    Member(owner=ui_type("Control"), name="Content"),
  )
  let nodes : Array[@nodes.XamlNode] = [
    StartObject(ui_type("Button")),
    StartMember(Member(owner=ui_type("Button"), name="Content")),
    Value(String("a")),
    EndMember,
    second,
  ]
  let result = try {
    for node in nodes {
      validator.check(node)
    }
    None
  } catch {
    UnbalancedStream(reason~, index~, node~, ..) => Some((reason, index, node))
    _ => None
  }
  assert_eq(result, Some((DuplicateMember, 4, Some(second))))
}

///|
/// A new object of `t` from its default constructor.
fn construct(t : @schema.XamlType) -> @nodes.XamlObject raise {
  guard t.default_constructor() is Some(c) else {
    fail("\{t.name} has no default constructor")
  }
  guard c.invoke([], []) is Object(handle) else {
    fail("\{t.name} did not construct an object")
  }
  handle
}
