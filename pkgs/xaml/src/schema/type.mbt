///|
/// Creates a new object of a XAML type.
pub type ObjectFactory = () -> @nodes.XamlObject raise

///|
/// Adds an item to a collection object.
pub type ItemAdder = (@nodes.XamlObject, @nodes.XamlValue) -> Unit raise

///|
/// Adds a keyed entry to a dictionary object.
pub type EntryAdder = (@nodes.XamlObject, @nodes.XamlValue, @nodes.XamlValue) -> Unit raise

///|
/// What a markup extension can ask of the writer that evaluates it.
pub struct MarkupContext {
  /// Resolve a qualified type name such as `local:Button` with the namespace declarations in scope.
  resolve_type : (String) -> @nodes.XamlTypeName?
}

///|
/// Evaluates a markup extension object to the value that it stands for.
pub type ValueProvider = (@nodes.XamlObject, MarkupContext) -> @nodes.XamlValue raise

///|
/// A registered XAML type. Its member table includes the members that it inherits.
///
/// A generic type as registered is open: its name carries `type_parameter` references as type
/// arguments, as do the types of its members. `SchemaContext::resolve_type` gives the closed type for
/// type arguments, with the arguments substituted into its name, base type and member types.
pub struct XamlType {
  /// The identity of the type: its name in its preferred namespace (design D11).
  name : @nodes.XamlTypeName
  /// Every namespace URI that names the type, the preferred one first: its XAML namespace URIs in
  /// System.Xaml's preference order, then its CLR-style namespace URI, if any.
  namespaces : ReadOnlyArray[String]
  /// The CLR-style namespace name `N` that the type registers, if any.
  clr_namespace : String?
  /// The scope of the CLR-style namespace, the analogue of an assembly.
  scope : String?
  /// The names of the type parameters of a generic type, in order; empty for other types.
  type_parameters : ReadOnlyArray[String]
  base_type : @nodes.XamlTypeName?
  /// The member that takes element content, declared or inherited.
  content_property : String?
  /// The members that fill positional markup extension parameters, in order.
  positional_parameters : ReadOnlyArray[String]
  priv members : Map[String, XamlMember]
  priv member_order : ReadOnlyArray[String]
  priv attached : Map[String, XamlMember]
  priv factory : ObjectFactory?
  priv converter : ValueConverter?
  priv add_item : ItemAdder?
  priv add_entry : EntryAdder?
  priv provide_value : ValueProvider?
}

///|
/// A declared or inherited member, not an attached member.
pub fn XamlType::find_member(self : XamlType, name : String) -> XamlMember? {
  self.members.get(name)
}

///|
/// The declared and inherited members, base type members first.
pub fn XamlType::members(self : XamlType) -> Iter[XamlMember] {
  self.member_order.iter().filter_map(name => self.members.get(name))
}

///|
/// An attached member that this type defines.
pub fn XamlType::attached_member(self : XamlType, name : String) -> XamlMember? {
  self.attached.get(name)
}

///|
pub fn XamlType::content_member(self : XamlType) -> XamlMember? {
  match self.content_property {
    Some(name) => self.members.get(name)
    None => None
  }
}

///|
pub fn XamlType::factory(self : XamlType) -> ObjectFactory? {
  self.factory
}

///|
pub fn XamlType::converter(self : XamlType) -> ValueConverter? {
  self.converter
}

///|
pub fn XamlType::item_adder(self : XamlType) -> ItemAdder? {
  self.add_item
}

///|
pub fn XamlType::entry_adder(self : XamlType) -> EntryAdder? {
  self.add_entry
}

///|
pub fn XamlType::value_provider(self : XamlType) -> ValueProvider? {
  self.provide_value
}

///|
pub fn XamlType::is_collection(self : XamlType) -> Bool {
  self.add_item is Some(_)
}

///|
pub fn XamlType::is_dictionary(self : XamlType) -> Bool {
  self.add_entry is Some(_)
}

///|
pub fn XamlType::is_markup_extension(self : XamlType) -> Bool {
  self.provide_value is Some(_)
}

///|
priv struct MemberDefinition {
  name : String
  kind : XamlMemberKind
  value_type : @nodes.XamlTypeName?
  setter : MemberSetter?
  getter : MemberGetter?
  converter : ValueConverter?
}

///|
/// A type registration that a `SchemaContextBuilder` turns into a `XamlType`.
///
/// The methods add to the definition and return it, so registrations chain.
pub struct XamlTypeDefinition {
  priv name : @nodes.XamlTypeName
  /// The XAML namespace URIs, in registration order; `name` uses the first.
  priv namespaces : Array[String]
  /// The scope and CLR-style namespace name.
  priv mut clr : (String, String)?
  priv type_parameters : ReadOnlyArray[String]
  priv mut base_type : @nodes.XamlTypeName?
  priv mut content_property : String?
  priv mut positional_parameters : Array[String]
  priv members : Array[MemberDefinition]
  priv factory : ObjectFactory?
  priv converter : ValueConverter?
  priv mut add_item : ItemAdder?
  priv mut add_entry : EntryAdder?
  priv mut provide_value : ValueProvider?
}

///|
/// A type registration. `type_parameters` names the type parameters of a generic type, in order;
/// member and base types refer to them with `type_parameter`. Types are keyed by namespace, name and
/// the number of type parameters, so `Tuple` with one and with two parameters are different types.
pub fn XamlTypeDefinition::new(
  namespace_uri : String,
  name : String,
  type_parameters~ : Array[String] = [],
  base_type? : @nodes.XamlTypeName,
  content_property? : String,
  factory? : ObjectFactory,
  converter? : ValueConverter,
) -> XamlTypeDefinition {
  {
    name: @nodes.XamlTypeName::new(
      namespace_uri,
      name,
      type_arguments=type_parameters.map(type_parameter),
    ),
    namespaces: [namespace_uri],
    clr: None,
    type_parameters: ReadOnlyArray::from_array(type_parameters),
    base_type,
    content_property,
    positional_parameters: [],
    members: [],
    factory,
    converter,
    add_item: None,
    add_entry: None,
    provide_value: None,
  }
}

///|
/// A type registered only under the CLR-style namespace clr_namespace of scope, whose URI
/// clr-namespace:N;assembly=S is then its preferred namespace (design D11, 2F27).
pub fn XamlTypeDefinition::new_clr(
  scope : String,
  clr_namespace : String,
  name : String,
  type_parameters~ : Array[String] = [],
  base_type? : @nodes.XamlTypeName,
  content_property? : String,
  factory? : ObjectFactory,
  converter? : ValueConverter,
) -> XamlTypeDefinition {
  let definition = XamlTypeDefinition::new(
    clr_namespace_uri(clr_namespace, scope),
    name,
    type_parameters~,
    base_type?,
    content_property?,
    factory?,
    converter?,
  )
  definition.namespaces.clear()
  definition.clr = Some((scope, clr_namespace))
  definition
}

///|
/// Register the type under another XAML namespace URI as well, as several .NET
/// XmlnsDefinitionAttributes map URIs to one CLR namespace. The type keeps one identity.
pub fn XamlTypeDefinition::add_namespace(
  self : XamlTypeDefinition,
  namespace_uri : String,
) -> XamlTypeDefinition {
  self.namespaces.push(namespace_uri)
  self
}

///|
/// Register the CLR-style namespace name clr_namespace in scope for the type. Its URI
/// clr-namespace:N;assembly=S is the type's last secondary namespace.
pub fn XamlTypeDefinition::clr_namespace(
  self : XamlTypeDefinition,
  scope : String,
  clr_namespace : String,
) -> XamlTypeDefinition {
  self.clr = Some((scope, clr_namespace))
  self
}

///|
pub fn XamlTypeDefinition::type_name(
  self : XamlTypeDefinition,
) -> @nodes.XamlTypeName {
  self.name
}

///|
/// Add a member that the type declares.
pub fn XamlTypeDefinition::add_member(
  self : XamlTypeDefinition,
  name : String,
  value_type? : @nodes.XamlTypeName,
  setter? : MemberSetter,
  getter? : MemberGetter,
  converter? : ValueConverter,
) -> XamlTypeDefinition {
  self.members.push({
    name,
    kind: Property,
    value_type,
    setter,
    getter,
    converter,
  })
  self
}

///|
/// Add an attached member that the type defines for other objects, such as `Grid.Row`.
pub fn XamlTypeDefinition::add_attached_member(
  self : XamlTypeDefinition,
  name : String,
  value_type? : @nodes.XamlTypeName,
  setter? : MemberSetter,
  getter? : MemberGetter,
  converter? : ValueConverter,
) -> XamlTypeDefinition {
  self.members.push({
    name,
    kind: Attached,
    value_type,
    setter,
    getter,
    converter,
  })
  self
}

///|
pub fn XamlTypeDefinition::base_type(
  self : XamlTypeDefinition,
  base_type : @nodes.XamlTypeName,
) -> XamlTypeDefinition {
  self.base_type = Some(base_type)
  self
}

///|
pub fn XamlTypeDefinition::content_property(
  self : XamlTypeDefinition,
  name : String,
) -> XamlTypeDefinition {
  self.content_property = Some(name)
  self
}

///|
/// Make the type a collection whose items `add` adds.
pub fn XamlTypeDefinition::collection(
  self : XamlTypeDefinition,
  add : ItemAdder,
) -> XamlTypeDefinition {
  self.add_item = Some(add)
  self
}

///|
/// Make the type a dictionary whose keyed entries `add` adds.
pub fn XamlTypeDefinition::dictionary(
  self : XamlTypeDefinition,
  add : EntryAdder,
) -> XamlTypeDefinition {
  self.add_entry = Some(add)
  self
}

///|
/// Make the type a markup extension. `positional` names the members that positional parameters
/// fill, in order.
pub fn XamlTypeDefinition::markup_extension(
  self : XamlTypeDefinition,
  provide_value : ValueProvider,
  positional~ : Array[String] = [],
) -> XamlTypeDefinition {
  self.provide_value = Some(provide_value)
  self.positional_parameters = positional
  self
}

///|
pub fn MarkupContext::new(
  resolve_type~ : (String) -> @nodes.XamlTypeName?,
) -> MarkupContext {
  { resolve_type, }
}
