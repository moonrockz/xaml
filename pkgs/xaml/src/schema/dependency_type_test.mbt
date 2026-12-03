///|
/// A control that has a dependency object, where most are one.
priv struct Holder {
  object : @dependency.DependencyObject?
}

///|
let holder_key : @nodes.ObjectKey[Holder] = @nodes.ObjectKey::new()

///|
/// A derived control with a key of its own.
priv struct DerivedHolder {
  holder : Holder
}

///|
let derived_key : @nodes.ObjectKey[DerivedHolder] = @nodes.ObjectKey::new()

///|
fn held(handle : @nodes.XamlObject) -> @dependency.DependencyObject? {
  holder_key.unwrap(handle).bind(holder => holder.object)
}

///|
/// A type `name` of `urn:ui`.
fn ui_definition(name : String, base? : String) -> @schema.XamlTypeDefinition {
  let definition = @schema.XamlTypeDefinition::new(ui, name)
  if base is Some(base) {
    ignore(definition.base_type(ui_type(base)))
  }
  definition
}

///|
fn context_of(
  types : Array[@schema.XamlTypeDefinition],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  for definition in types {
    ignore(builder.add_type(definition))
  }
  builder.build()
}

///|
fn conflicts_of(types : Array[@schema.XamlTypeDefinition]) -> Array[String] {
  let builder = @schema.SchemaContextBuilder::new()
  for definition in types {
    ignore(builder.add_type(definition))
  }
  conflicts(builder).map(conflict => conflict.message())
}

///|
/// The registered type `name` of `urn:ui`.
fn type_in(
  context : @schema.SchemaContext,
  name : String,
) -> @schema.XamlType raise {
  guard context.get_type(ui_type(name)) is Some(found) else {
    fail("\{name} is not registered")
  }
  found
}

///|
/// A converter whose results have `text`.
fn converter_to(text : String) -> @schema.AnyValueConverter {
  _ => @dependency.string_key.wrap(text)
}

///|
/// The result of the converter of the type `name` for `value`.
fn any_value(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  value : @nodes.XamlValue,
) -> @dependency.AnyValue raise {
  guard context.get_type(name) is Some(found) &&
    found.any_value_converter() is Some(convert) else {
    fail("\{name} has no converter")
  }
  convert(value)
}

///|
/// The message of the error of that converter for `value`.
fn any_value_error(
  context : @schema.SchemaContext,
  name : @nodes.XamlTypeName,
  value : @nodes.XamlValue,
) -> String raise {
  try any_value(context, name, value) catch {
    @schema.ValueError(message) => message
    error => raise error
  } noraise {
    _ => fail("\{name} took the value")
  }
}

///|
/// The root object of `text`.
fn parsed(
  text : String,
  context : @schema.SchemaContext,
) -> @nodes.XamlObject raise {
  guard @xaml.parse(text, context).root is Object(handle) else {
    fail("no object")
  }
  handle
}

///|
test "the dependency object of a loaded object" {
  let registry = @dependency.PropertyRegistry::new()
  let base_owner = @dependency.register_owner_type("ButtonBase", registry~)
  let owner = @dependency.register_owner_type(
    "Button",
    base=base_owner,
    registry~,
  )
  let context = context_of([
    ui_definition("ButtonBase").dependency_objects(base_owner, create=() => {
      @dependency.DependencyObject::new(base_owner, registry~)
    }),
    ui_definition("Button", base="ButtonBase").dependency_objects(owner, create=() => {
      @dependency.DependencyObject::new(owner, registry~)
    }),
  ])
  let button = parsed("<Button xmlns='urn:ui'/>", context)
  guard type_in(context, "Button").dependency_object(button) is Some(object) else {
    fail("no dependency object")
  }
  assert_eq(object.owner_type(), owner)
  assert_eq(@schema.as_dependency_object(Object(button)), Some(object))
}

///|
test "the dependency object of a loaded object of a derived type" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ButtonBase", registry~)
  let new_holder = () => {
    let object = @dependency.DependencyObject::new(owner, registry~)
    { object: Some(object), }
  }
  let base = ui_definition("ButtonBase")
    .object_key(holder_key)
    .dependency_owner(owner, object=held)
  // `Button` has the key of `ButtonBase`, and `Special` has its own.
  let context = context_of([
    base,
    ui_definition("Button", base="ButtonBase").add_constructor([], (_, _) => {
      Object(holder_key.wrap(ui_type("Button"), new_holder()))
    }),
    ui_definition("Special", base="ButtonBase")
    .object_key(derived_key)
    .base_view(derived_key, holder_key, special => special.holder)
    .add_constructor([], (_, _) => {
      Object(derived_key.wrap(ui_type("Special"), { holder: new_holder(), }))
    }),
  ])
  let button = parsed("<Button xmlns='urn:ui'/>", context)
  assert_true(held(button) is Some(_))
  assert_eq(type_in(context, "Button").dependency_object(button), held(button))
  let special = parsed("<Special xmlns='urn:ui'/>", context)
  guard derived_key.unwrap(special) is Some({ holder: { object, }, }) else {
    fail("no Special")
  }
  assert_true(object is Some(_))
  assert_eq(type_in(context, "Special").dependency_object(special), object)
}

///|
test "own owner type with the function of a base" {
  let registry = @dependency.PropertyRegistry::new()
  let base_owner = @dependency.register_owner_type("ButtonBase", registry~)
  let owner = @dependency.register_owner_type(
    "Button",
    base=base_owner,
    registry~,
  )
  let context = context_of([
    ui_definition("ButtonBase").dependency_objects(base_owner),
    ui_definition("Button", base="ButtonBase").dependency_owner(owner),
  ])
  let button = type_in(context, "Button")
  assert_eq(button.dependency_owner(), Some(owner))
  let object = @dependency.DependencyObject::new(owner, registry~)
  let handle = @schema.dependency_object_key.wrap(button.name, object)
  assert_eq(button.dependency_object(handle), Some(object))
}

///|
test "owner type without objects" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("TextOptions", registry~)
  let context = context_of([
    ui_definition("TextOptions").dependency_owner(owner),
  ])
  let options = type_in(context, "TextOptions")
  assert_eq(options.dependency_owner(), Some(owner))
  let object = @dependency.DependencyObject::new(owner, registry~)
  let handle = @schema.dependency_object_key.wrap(options.name, object)
  assert_eq(options.dependency_object(handle), None)
  guard context.xaml_type_for_owner(owner) is Some(found) else {
    fail("no type")
  }
  assert_eq(found.name, options.name)
}

///|
test "link and converter from different bases" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Control", registry~)
  let context = context_of([
    ui_definition("Control").dependency_objects(owner),
    ui_definition("ButtonBase", base="Control").any_value_converter(
      converter_to("ButtonBase"),
    ),
    ui_definition("Button", base="ButtonBase"),
  ])
  let button = type_in(context, "Button")
  assert_eq(button.dependency_owner(), Some(owner))
  let result = any_value(context, button.name, Null)
  assert_eq(@dependency.string_key.unwrap(result), Some("ButtonBase"))
}

///|
test "no converter inherited from x:Object" {
  let context = context_of([ui_definition("Probe")])
  assert_true(type_in(context, "Probe").any_value_converter() is None)
}

///|
test "derived type with its own object key" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ButtonBase", registry~)
  let converted = []
  let context = context_of([
    ui_definition("ButtonBase")
    .object_key(holder_key)
    .dependency_owner(owner, object=held)
    .any_value_converter(value => {
      guard value is Object(handle) && held(handle) is Some(object) else {
        raise @schema.ValueError("not a ButtonBase")
      }
      converted.push(object)
      @dependency.object_key.wrap(object)
    }),
    ui_definition("Button", base="ButtonBase")
    .object_key(derived_key)
    .base_view(derived_key, holder_key, button => button.holder),
  ])
  let button = type_in(context, "Button")
  let object = @dependency.DependencyObject::new(owner, registry~)
  let handle = derived_key.wrap(button.name, {
    holder: { object: Some(object), },
  })
  assert_eq(button.dependency_object(handle), Some(object))
  let result = any_value(context, button.name, Object(handle))
  assert_eq(@dependency.object_key.unwrap(result), Some(object))
  assert_eq(converted, [object])
}

///|
test "missing base view for an inherited link" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ButtonBase", registry~)
  debug_inspect(
    conflicts_of([
      ui_definition("ButtonBase")
      .object_key(holder_key)
      .dependency_owner(owner, object=held),
      ui_definition("Button", base="ButtonBase").object_key(derived_key),
    ]),
    content=(
      #|["type {urn:ui}Button has its own object key and inherits dependency link from {urn:ui}ButtonBase, whose key no base view of it reaches"]
    ),
  )
}

///|
test "missing base view for an inherited converter" {
  debug_inspect(
    conflicts_of([
      ui_definition("Brush")
      .object_key(holder_key)
      .any_value_converter(converter_to("Brush")),
      ui_definition("SolidBrush", base="Brush").object_key(derived_key),
    ]),
    content=(
      #|["type {urn:ui}SolidBrush has its own object key and inherits AnyValue converter from {urn:ui}Brush, whose key no base view of it reaches"]
    ),
  )
}

///|
test "declared and inherited links" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ButtonBase", registry~)
  let context = context_of([
    ui_definition("ButtonBase").dependency_objects(owner),
    ui_definition("Button", base="ButtonBase"),
  ])
  let base = type_in(context, "ButtonBase")
  let button = type_in(context, "Button")
  assert_eq(base.declared_dependency_owner(), Some(owner))
  assert_eq(base.dependency_owner(), Some(owner))
  assert_eq(button.declared_dependency_owner(), None)
  assert_eq(button.dependency_owner(), Some(owner))
}

///|
test "two links on one definition" {
  let registry = @dependency.PropertyRegistry::new()
  let control = @dependency.register_owner_type("Control", registry~)
  let base = @dependency.register_owner_type("ButtonBase", registry~)
  debug_inspect(
    conflicts_of([
      ui_definition("Button").dependency_owner(base).dependency_owner(control),
    ]),
    content=(
      #|["type {urn:ui}Button names more than one dependency owner type"]
    ),
  )
}

///|
test "owner types without a type of their own" {
  let registry = @dependency.PropertyRegistry::new()
  let text_options = @dependency.register_owner_type("TextOptions", registry~)
  let base = @dependency.register_owner_type("ButtonBase", registry~)
  let button = @dependency.register_owner_type("Button", base~, registry~)
  let context = context_of([
    ui_definition("ButtonBase").dependency_objects(base),
  ])
  assert_true(context.xaml_type_for_owner(text_options) is None)
  assert_true(context.xaml_type_for_owner(button) is None)
}

///|
test "owner types with one name in two registries" {
  let registry = @dependency.PropertyRegistry::new()
  let isolated = @dependency.PropertyRegistry::new()
  let grid = @dependency.register_owner_type("Grid", registry~)
  let other = @dependency.register_owner_type("Grid", registry=isolated)
  let context = context_of([ui_definition("Grid").dependency_objects(grid)])
  assert_true(context.xaml_type_for_owner(grid) is Some(_))
  assert_true(context.xaml_type_for_owner(other) is None)
}

///|
test "several types for one owner type" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("ButtonBase", registry~)
  let base = ui_definition("ButtonBase").dependency_objects(owner)
  let alternative = ui_definition("ButtonBaseAlias").dependency_objects(owner)
  let button = ui_definition("Button", base="ButtonBase")
  for
    case in [
      ([base, alternative, button], "ButtonBase"),
      ([alternative, base, button], "ButtonBaseAlias"),
      ([button, base], "ButtonBase"),
    ] {
    let (types, expected) = case
    let context = context_of(types)
    guard context.xaml_type_for_owner(owner) is Some(found) else {
      fail("no type")
    }
    assert_eq(found.name, ui_type(expected))
    for definition in types {
      let name = definition.type_name().name
      assert_eq(type_in(context, name).dependency_owner(), Some(owner))
    }
  }
}

///|
test "a type with a preferred namespace" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Widget", registry~)
  let widget = @schema.XamlTypeDefinition::new("urn:old", "Widget")
    .add_namespace("urn:new")
    .dependency_objects(owner, create=() => {
      @dependency.DependencyObject::new(owner, registry~)
    })
  let path_type = @schema.property_path_type("urn:old", "Path", registry~).add_namespace(
    "urn:new",
  )
  // The definitions serve both contexts.
  for uri in ["urn:old", "urn:new"] {
    let context = @schema.SchemaContextBuilder::new()
      .add_type(widget)
      .add_type(path_type)
      .add_preferred_prefix(uri, "p")
      .build()
    let name = @nodes.XamlTypeName::new(uri, "Widget")
    assert_eq(context.xaml_type_for_owner(owner).map(t => t.name), Some(name))
    let found = context.get_type(name).unwrap()
    guard found.default_constructor().unwrap().invoke([], []) is Object(handle) else {
      fail("no object")
    }
    assert_eq(handle.type_name(), name)
    guard found.dependency_object(handle) is Some(object) else {
      fail("no dependency object")
    }
    assert_eq(context.xaml_object(object), handle)
    let path_name = @nodes.XamlTypeName::new(uri, "Path")
    let path = convert_text(context, path_name, "Width")
    assert_eq(@schema.value_type_name(path), Some(path_name))
  }
}

///|
test "a dependency object as a XAML object" {
  let registry = @dependency.PropertyRegistry::new()
  let button = @dependency.register_owner_type("Button", registry~)
  let held_owner = @dependency.register_owner_type("Holder", registry~)
  let unnamed = @dependency.register_owner_type("Unnamed", registry~)
  let context = context_of([
    ui_definition("Button").dependency_objects(button),
    ui_definition("Holder")
    .object_key(holder_key)
    .dependency_owner(held_owner, object=held),
  ])
  let object = @dependency.DependencyObject::new(button, registry~)
  let handle = context.xaml_object(object)
  assert_eq(handle.type_name(), ui_type("Button"))
  assert_eq(@schema.as_dependency_object(Object(handle)), Some(object))
  // Each call gives the same object.
  assert_eq(context.xaml_object(object), handle)
  assert_true(handle.object_hash() is Some(_))
  let failure = owner => {
    let object = @dependency.DependencyObject::new(owner, registry~)
    try context.xaml_object(object) catch {
      ValueError(message) => message
    } noraise {
      _ => fail("no error")
    }
  }
  inspect(
    failure(unnamed),
    content="no XAML type stands for the owner type `Unnamed`",
  )
  inspect(
    failure(held_owner),
    content="a `Holder` object is no XAML object, because {urn:ui}Holder does not register `dependency_objects`",
  )
}

///|
test "conversions of the primitives to AnyValue" {
  let context = context_of([])
  let convert = (name, value) => any_value(context, name, value)
  assert_eq(
    @dependency.bool_key.unwrap(convert(@schema.boolean_type, Bool(true))),
    Some(true),
  )
  assert_eq(
    @dependency.byte_key.unwrap(convert(@schema.byte_type, Byte(b'\x07'))),
    Some(b'\x07'),
  )
  assert_eq(
    @dependency.int16_key.unwrap(convert(@schema.int16_type, Int16(-3))),
    Some(-3),
  )
  assert_eq(
    @dependency.int_key.unwrap(convert(@schema.int32_type, Int(42))),
    Some(42),
  )
  assert_eq(
    @dependency.int64_key.unwrap(convert(@schema.int64_type, Int64(1L << 40))),
    Some(1L << 40),
  )
  assert_eq(
    @dependency.float_key.unwrap(convert(@schema.single_type, Single(0.5))),
    Some(0.5),
  )
  assert_eq(
    @dependency.double_key.unwrap(convert(@schema.double_type, Double(2.5))),
    Some(2.5),
  )
  assert_eq(
    @dependency.char_key.unwrap(convert(@schema.char_type, Char(0x20AC))),
    Some('€'),
  )
  assert_eq(
    @dependency.string_key.unwrap(convert(@schema.string_type, String("a"))),
    Some("a"),
  )
}

///|
test "conversions of the other types of the language to AnyValue" {
  let context = context_of([])
  let decimal = @schema.XamlDecimal::new(150N, 2)
  let time_span = @schema.XamlTimeSpan::new(900_000_000L)
  let uri = @schema.XamlUri::parse("http://example.com/a")
  let values : Array[(@nodes.XamlTypeName, @nodes.XamlValue)] = [
    (@schema.decimal_type, @schema.decimal_value(decimal)),
    (@schema.time_span_type, @schema.time_span_value(time_span)),
    (@schema.uri_type, @schema.uri_value(uri)),
  ]
  let converted = values.map(entry => any_value(context, entry.0, entry.1))
  assert_eq(
    @schema.decimal_value_key.unwrap(converted[0]),
    Some(@schema.XamlDecimal::new(15N, 1)),
  )
  assert_eq(@schema.time_span_value_key.unwrap(converted[1]), Some(time_span))
  assert_eq(@schema.uri_value_key.unwrap(converted[2]), Some(uri))
  // Each type with the value of the next one.
  let wrong = values.mapi((i, entry) => {
    any_value_error(context, entry.0, values[(i + 2) % 3].1)
  })
  debug_inspect(
    wrong,
    content=(
      #|[
      #|  "{http://schemas.microsoft.com/winfx/2006/xaml}Decimal does not take Object({http://schemas.microsoft.com/winfx/2006/xaml}Uri)",
      #|  "{http://schemas.microsoft.com/winfx/2006/xaml}TimeSpan does not take Object({http://schemas.microsoft.com/winfx/2006/xaml}Decimal)",
      #|  "{http://schemas.microsoft.com/winfx/2006/xaml}Uri does not take Object({http://schemas.microsoft.com/winfx/2006/xaml}TimeSpan)",
      #|]
    ),
  )
}

///|
test "values that a primitive does not take" {
  let context = context_of([])
  inspect(
    any_value_error(context, @schema.int32_type, String("42")),
    content=(
      #|{http://schemas.microsoft.com/winfx/2006/xaml}Int32 does not take "42"
    ),
  )
  inspect(
    any_value_error(context, @schema.char_type, Char(0xD83D)),
    content="{http://schemas.microsoft.com/winfx/2006/xaml}Char does not take Char(U+D83D)",
  )
  for
    name in [
      @schema.boolean_type, @schema.byte_type, @schema.int16_type, @schema.int32_type,
      @schema.int64_type, @schema.single_type, @schema.double_type, @schema.char_type,
      @schema.string_type,
    ] {
    for value in [@nodes.XamlValue::Null, List([Int(1)])] {
      assert_true(
        any_value_error(context, name, value).has_prefix(
          "\{name} does not take",
        ),
      )
    }
  }
}

///|
test "conversions of x:Object to AnyValue" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Button", registry~)
  let context = context_of([
    ui_definition("Brush")
    .object_key(holder_key)
    .any_value_converter(value => {
      guard value is Object(handle) else {
        raise @schema.ValueError("not a Brush")
      }
      @dependency.string_key.wrap("a brush of \{handle.type_name().name}")
    }),
    ui_definition("SolidBrush", base="Brush"),
    ui_definition("Button")
    .object_key(holder_key)
    .dependency_owner(owner, object=held),
    ui_definition("Probe").object_key(holder_key),
  ])
  let convert = value => any_value(context, @schema.object_type, value)
  let handle = (name, object) => holder_key.wrap(ui_type(name), { object, })
  // A primitive and an object of the language.
  assert_eq(@dependency.int_key.unwrap(convert(Int(1))), Some(1))
  let uri = @schema.XamlUri::parse("a.html")
  assert_eq(
    @schema.uri_value_key.unwrap(convert(@schema.uri_value(uri))),
    Some(uri),
  )
  // An inherited converter.
  assert_eq(
    @dependency.string_key.unwrap(convert(Object(handle("SolidBrush", None)))),
    Some("a brush of SolidBrush"),
  )
  // An object of a linked type, and one that has no dependency object.
  let object = @dependency.DependencyObject::new(owner, registry~)
  assert_eq(
    @dependency.object_key.unwrap(
      convert(Object(handle("Button", Some(object)))),
    ),
    Some(object),
  )
  inspect(
    any_value_error(
      context,
      @schema.object_type,
      Object(handle("Button", None)),
    ),
    content="this object of {urn:ui}Button has no dependency object",
  )
  // Objects without a converter or a link, one of them of `x:Object`.
  for name in [ui_type("Probe"), @schema.object_type] {
    let probe = holder_key.wrap(name, { object: None, })
    assert_eq(
      @schema.xaml_object_key.unwrap(convert(Object(probe))),
      Some(probe),
    )
  }
  // Null has a key of its own.
  let null = convert(Null)
  assert_eq(@schema.null_value_key.unwrap(null), Some(()))
  assert_eq(@dependency.unit_key.unwrap(null), None)
  inspect(
    any_value_error(context, @schema.object_type, List([Int(1)])),
    content="{http://schemas.microsoft.com/winfx/2006/xaml}Object does not take List([Int(1)])",
  )
}
