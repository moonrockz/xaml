///|
/// A value that a converter, setter or markup extension of the built-in types cannot accept.
#derive(Eq, Debug)
pub(all) suberror ValueError {
  ValueError(String)
}

///|
fn xaml_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(@nodes.xaml_language_namespace, name)
}

///|
/// `x:Object`, the type of every value. Its converter passes values through.
pub let object_type : @nodes.XamlTypeName = xaml_type("Object")

///|
/// `x:String`, whose values are `String`.
pub let string_type : @nodes.XamlTypeName = xaml_type("String")

///|
/// `x:Int32`, whose values are `Int`.
pub let int32_type : @nodes.XamlTypeName = xaml_type("Int32")

///|
/// `x:Int64`, whose values are `Int64`.
pub let int64_type : @nodes.XamlTypeName = xaml_type("Int64")

///|
/// `x:Double`, whose values are `Double`.
pub let double_type : @nodes.XamlTypeName = xaml_type("Double")

///|
/// `x:Boolean`, whose values are `Bool`.
pub let boolean_type : @nodes.XamlTypeName = xaml_type("Boolean")

///|
/// `x:Type`, whose values `type_value` creates.
pub let type_type : @nodes.XamlTypeName = xaml_type("Type")

///|
/// The markup extension `{x:Null}`.
pub let null_extension_type : @nodes.XamlTypeName = xaml_type("NullExtension")

///|
/// The markup extension `{x:Type TypeName}`.
pub let type_extension_type : @nodes.XamlTypeName = xaml_type("TypeExtension")

///|
/// The directive names of the XAML language namespace. `_Items`, `_PositionalParameters` and
/// `_Initialization` carry collection items, positional markup extension parameters and the
/// initialization text of an object, as in System.Xaml.
pub let directive_key : String = "Key"

///|
pub let directive_name : String = "Name"

///|
pub let directive_uid : String = "Uid"

///|
pub let directive_items : String = "_Items"

///|
pub let directive_positional_parameters : String = "_PositionalParameters"

///|
pub let directive_initialization : String = "_Initialization"

///|
let type_key : @nodes.ObjectKey[@nodes.XamlTypeName] = @nodes.ObjectKey::new(equal=(
  a,
  b,
) => a == b)

///|
/// The value of `{x:Type Name}`: a handle of type `x:Type` that holds a type name.
pub fn type_value(name : @nodes.XamlTypeName) -> @nodes.XamlValue {
  Object(type_key.wrap(type_type, name))
}

///|
/// The type name in a value that `type_value` created.
pub fn as_type_name(value : @nodes.XamlValue) -> @nodes.XamlTypeName? {
  match value {
    Object(handle) => type_key.unwrap(handle)
    _ => None
  }
}

///|
/// The members of an `x:TypeExtension`: a supplied type value, or the text of a type name.
priv struct TypeExtensionState {
  mut type_name : String?
  mut type_value : @nodes.XamlTypeName?
}

///|
let type_extension_key : @nodes.ObjectKey[TypeExtensionState] = @nodes.ObjectKey::new()

///|
let null_extension_key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()

///|
fn new_type_extension(
  type_name : String?,
  type_value : @nodes.XamlTypeName?,
) -> @nodes.XamlValue {
  Object(
    type_extension_key.wrap(type_extension_type, { type_name, type_value, }),
  )
}

///|
fn builtin_types() -> Array[XamlTypeDefinition] {
  let ns = @nodes.xaml_language_namespace
  let types = [
    XamlTypeDefinition::new(ns, "Object"),
    XamlTypeDefinition::new(ns, "String"),
    XamlTypeDefinition::new(ns, "Int32"),
    XamlTypeDefinition::new(ns, "Int64"),
    XamlTypeDefinition::new(ns, "Double"),
    XamlTypeDefinition::new(ns, "Boolean"),
    XamlTypeDefinition::new(ns, "Type"),
    XamlTypeDefinition::new(ns, "Byte"),
    XamlTypeDefinition::new(ns, "Int16"),
    XamlTypeDefinition::new(ns, "Single"),
    XamlTypeDefinition::new(ns, "Char"),
    XamlTypeDefinition::new(ns, "Decimal"),
    XamlTypeDefinition::new(ns, "TimeSpan"),
    XamlTypeDefinition::new(ns, "Uri"),
    XamlTypeDefinition::new(ns, "NullExtension")
    .object_key(null_extension_key)
    .add_constructor([], (_, _) => {
      Object(null_extension_key.wrap(null_extension_type, ()))
    })
    .markup_extension((_, _) => Null),
    XamlTypeDefinition::new(ns, "TypeExtension")
    .object_key(type_extension_key)
    .add_member("TypeName", value_type=string_type, setter=(target, value) => {
      guard type_extension_key.unwrap(target) is Some(state) else {
        raise ValueError("not an x:Type extension")
      }
      guard value is String(text) else {
        raise ValueError("x:Type TypeName must be a string")
      }
      state.type_name = Some(text)
    })
    .add_member("Type", value_type=type_type, setter=(target, value) => {
      guard type_extension_key.unwrap(target) is Some(state) else {
        raise ValueError("not an x:Type extension")
      }
      guard as_type_name(value) is Some(name) else {
        raise ValueError("x:Type Type must be a type value")
      }
      state.type_value = Some(name)
    })
    .add_constructor([], (_, _) => new_type_extension(None, None))
    // As System.Xaml hard-codes `TypeExtension` to its `Type` constructor, the one-argument
    // positional signature takes a type value, and the string constructor is not positional.
    .add_non_positional_constructor(
      [XamlParameter::new("typeName", string_type)],
      (_, arguments) => {
        guard arguments[0] is String(text) else {
          raise ValueError("x:Type typeName must be a string")
        }
        new_type_extension(Some(text), None)
      },
    )
    .add_constructor([XamlParameter::new("type", type_type)], (_, arguments) => {
      guard as_type_name(arguments[0]) is Some(name) else {
        raise ValueError("x:Type type must be a type value")
      }
      new_type_extension(None, Some(name))
    })
    .markup_extension((target, context) => {
      guard type_extension_key.unwrap(target) is Some(state) else {
        raise ValueError("not an x:Type extension")
      }
      if state.type_value is Some(name) {
        return type_value(name)
      }
      guard state.type_name is Some(text) else {
        raise ValueError("x:Type needs Type or TypeName")
      }
      guard context.resolve_type is Some(resolve_type) else {
        raise ValueError("x:Type needs a type resolver to resolve \{text}")
      }
      guard resolve_type(text) is Some(name) else {
        raise ValueError("x:Type cannot resolve the type \{text}")
      }
      type_value(name)
    }),
  ]
  // The primitives' built-in converters, and the built-in value serializer of `x:String`.
  let converters = primitive_converters()
  types.map(definition => {
    guard converters.get(definition.name.name) is Some(converter) else {
      return definition
    }
    let typed = { ..definition, type_converter: Some(converter), }
    if definition.name == string_type {
      typed.exact_serializer = Some(string_serializer)
    }
    typed
  })
}

///|
fn builtin_directives() -> Array[XamlMember] {
  let ns = @nodes.xaml_language_namespace
  [
    XamlMember::directive(ns, directive_key),
    XamlMember::directive(ns, directive_name, value_type=string_type),
    XamlMember::directive(ns, directive_uid, value_type=string_type),
    XamlMember::directive(ns, directive_items),
    XamlMember::directive(ns, directive_positional_parameters),
    XamlMember::directive(ns, directive_initialization),
  ]
}

///|
/// The markup extension type that `name` names in attribute syntax. As in System.Xaml, the type
/// `nameExtension` comes first and then the type `name`; either must be a markup extension.
/// `{x:Null}` names `x:NullExtension`.
pub fn SchemaContext::lookup_markup_extension(
  self : SchemaContext,
  namespace_uri : String,
  name : String,
) -> XamlType? {
  match self.lookup_type(namespace_uri, name + "Extension") {
    Some(t) if t.is_markup_extension() => Some(t)
    _ =>
      match self.lookup_type(namespace_uri, name) {
        Some(t) if t.is_markup_extension() => Some(t)
        _ => None
      }
  }
}
