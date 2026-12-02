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
priv struct TypeExtensionState {
  mut type_name : String?
}

///|
let type_extension_key : @nodes.ObjectKey[TypeExtensionState] = @nodes.ObjectKey::new()

///|
let null_extension_key : @nodes.ObjectKey[Unit] = @nodes.ObjectKey::new()

///|
fn builtin_types() -> Array[XamlTypeDefinition] {
  let ns = @nodes.xaml_language_namespace
  [
    XamlTypeDefinition::new(ns, "String", converter=text => String(text)),
    XamlTypeDefinition::new(ns, "Int32", converter=text => {
      Int(
        @string.parse_int(text.trim(chars=" \t\r\n")) catch {
          _ => raise ValueError("\"\{text}\" is not an Int32")
        },
      )
    }),
    XamlTypeDefinition::new(ns, "Int64", converter=text => {
      Int64(
        @string.parse_int64(text.trim(chars=" \t\r\n")) catch {
          _ => raise ValueError("\"\{text}\" is not an Int64")
        },
      )
    }),
    XamlTypeDefinition::new(ns, "Double", converter=text => {
      Double(
        @string.parse_double(text.trim(chars=" \t\r\n")) catch {
          _ => raise ValueError("\"\{text}\" is not a Double")
        },
      )
    }),
    XamlTypeDefinition::new(ns, "Boolean", converter=text => {
      match text.trim(chars=" \t\r\n").to_lower() {
        "true" => Bool(true)
        "false" => Bool(false)
        _ => raise ValueError("\"\{text}\" is not a Boolean")
      }
    }),
    XamlTypeDefinition::new(ns, "Type"),
    XamlTypeDefinition::new(ns, "Byte"),
    XamlTypeDefinition::new(ns, "Int16"),
    XamlTypeDefinition::new(ns, "Single"),
    XamlTypeDefinition::new(ns, "Char"),
    XamlTypeDefinition::new(ns, "Decimal"),
    XamlTypeDefinition::new(ns, "TimeSpan"),
    XamlTypeDefinition::new(ns, "Uri"),
    XamlTypeDefinition::new(ns, "NullExtension", factory=() => {
      null_extension_key.wrap(null_extension_type, ())
    }).markup_extension((_, _) => Null),
    XamlTypeDefinition::new(ns, "TypeExtension", factory=() => {
      type_extension_key.wrap(type_extension_type, { type_name: None, })
    })
    .add_member("TypeName", value_type=string_type, setter=(target, value) => {
      guard type_extension_key.unwrap(target) is Some(state) else {
        raise ValueError("not an x:Type extension")
      }
      guard value is String(text) else {
        raise ValueError("x:Type TypeName must be a string")
      }
      state.type_name = Some(text)
    })
    .markup_extension(
      (target, context) => {
        guard type_extension_key.unwrap(target) is Some(state) else {
          raise ValueError("not an x:Type extension")
        }
        guard state.type_name is Some(text) else {
          raise ValueError("x:Type needs a type name")
        }
        guard context.resolve_type is Some(resolve_type) else {
          raise ValueError("x:Type needs a type resolver to resolve \{text}")
        }
        guard resolve_type(text) is Some(name) else {
          raise ValueError("x:Type cannot resolve the type \{text}")
        }
        type_value(name)
      },
      positional=["TypeName"],
    ),
  ]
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
