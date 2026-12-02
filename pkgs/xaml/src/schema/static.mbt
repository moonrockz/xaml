///|
/// Whether a static member is a field or a property, which decides the order in which `x:Static`
/// searches them (2F12).
#derive(Eq, Hash, Debug)
pub(all) enum StaticMemberKind {
  Field
  Property
}

///|
/// A static member that `x:Static` reads: a field or a property of its declaring type, with a value
/// or a getter.
pub struct XamlStaticMember {
  name : String
  kind : StaticMemberKind
  declaring_type : @nodes.XamlTypeName
  value_type : @nodes.XamlTypeName?
  priv get : () -> @nodes.XamlValue raise
}

///|
/// The value of the member, from its getter or as registered.
pub fn XamlStaticMember::value(
  self : XamlStaticMember,
) -> @nodes.XamlValue raise {
  (self.get)()
}

///|
priv struct StaticDefinition {
  name : String
  kind : StaticMemberKind
  value_type : @nodes.XamlTypeName?
  get : (() -> @nodes.XamlValue raise)?
}

///|
/// Register the static member `name` for `x:Static`: a property by default, or a field, with the
/// fixed `value` or a `getter`, one of which must be given. Static members share the instance
/// member name space of the type, and derived types inherit them.
pub fn XamlTypeDefinition::add_static_member(
  self : XamlTypeDefinition,
  name : String,
  kind~ : StaticMemberKind = Property,
  value_type? : @nodes.XamlTypeName,
  value? : @nodes.XamlValue,
  getter? : () -> @nodes.XamlValue raise,
) -> XamlTypeDefinition {
  let get : (() -> @nodes.XamlValue raise)? = match (value, getter) {
    (Some(value), None) => Some(() => value)
    (None, Some(getter)) => Some(getter)
    _ => None
  }
  self.statics.push({ name, kind, value_type, get, })
  self
}

///|
/// The static member `name` of the type, as `x:Static` finds it (design D8, 2F12): fields of the
/// type and then of its bases, nearest first, then properties in the same order, so a base field
/// comes before a derived property. The values of an enumeration are its static fields.
pub fn XamlType::static_member(
  self : XamlType,
  name : String,
) -> XamlStaticMember? {
  match self.static_fields.get(name) {
    Some(field) => Some(field)
    None => self.static_properties.get(name)
  }
}
