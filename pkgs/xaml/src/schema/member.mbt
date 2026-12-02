///|
#derive(Eq, Hash, Debug)
pub(all) enum XamlMemberKind {
  /// A member that a type declares, such as `Button.Content`.
  Property
  /// A member that a type defines for other objects, such as `Grid.Row`.
  Attached
  /// A member of the XAML language namespace or another namespace, such as `x:Name`.
  Directive
}

///|
/// Sets a member value on an object. It raises when the value is not acceptable.
pub type MemberSetter = (@nodes.XamlObject, @nodes.XamlValue) -> Unit raise

///|
/// Reads a member value from an object, as get object nodes need.
pub type MemberGetter = (@nodes.XamlObject) -> @nodes.XamlValue raise

///|
/// Converts attribute or element text to a value, in the style of a `TypeConverter`.
pub type ValueConverter = (String) -> @nodes.XamlValue raise

///|
/// A registered XAML member: a property, an attached property or a directive.
pub struct XamlMember {
  name : String
  kind : XamlMemberKind
  /// The type that declares the member, or `None` for a directive.
  declaring_type : @nodes.XamlTypeName?
  /// The XAML namespace of a directive. For other members it is the namespace of the declaring type.
  namespace_uri : String
  /// The type of the member value, when it is registered.
  value_type : @nodes.XamlTypeName?
  priv setter : MemberSetter?
  priv getter : MemberGetter?
  priv converter : ValueConverter?
}

///|
/// The member name that start member nodes carry for this member.
pub fn XamlMember::member_name(self : XamlMember) -> @nodes.XamlMemberName {
  match (self.kind, self.declaring_type) {
    (Property, Some(owner)) => Member(owner~, name=self.name)
    (Attached, Some(owner)) => Attached(owner~, name=self.name)
    _ => Directive(namespace_uri=self.namespace_uri, name=self.name)
  }
}

///|
pub fn XamlMember::setter(self : XamlMember) -> MemberSetter? {
  self.setter
}

///|
pub fn XamlMember::getter(self : XamlMember) -> MemberGetter? {
  self.getter
}

///|
/// The converter registered on the member itself. It takes precedence over the converter of the
/// value type.
pub fn XamlMember::converter(self : XamlMember) -> ValueConverter? {
  self.converter
}

///|
pub fn XamlMember::is_attached(self : XamlMember) -> Bool {
  self.kind is Attached
}

///|
pub fn XamlMember::is_directive(self : XamlMember) -> Bool {
  self.kind is Directive
}

///|
/// A directive member of a XAML namespace.
pub fn XamlMember::directive(
  namespace_uri : String,
  name : String,
  value_type? : @nodes.XamlTypeName,
) -> XamlMember {
  {
    name,
    kind: Directive,
    declaring_type: None,
    namespace_uri,
    value_type,
    setter: None,
    getter: None,
    converter: None,
  }
}
