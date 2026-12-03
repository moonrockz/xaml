///|
#derive(Eq, Hash, Debug)
pub(all) enum XamlMemberKind {
  /// A member that a type declares, such as `Button.Content`.
  Property
  /// A member that a type defines for other objects, such as `Grid.Row`.
  Attached
  /// A member of the XAML language namespace or another namespace, such as `x:Name`.
  Directive
  /// An event that a type declares, such as `Button.Click`, set through its event adder.
  Event
  /// An event that a type defines for other objects, such as `Mouse.Down`, set through its event
  /// adder.
  AttachedEvent
}

///|
/// Where a member may be written in XAML text, as System.Xaml `AllowedMemberLocations`: as an
/// attribute, as a property element, both or neither. Directives declare their locations; every
/// other member allows both.
#derive(Eq, Hash, Debug)
pub(all) struct AllowedLocations {
  attribute : Bool
  element : Bool
}

///|
/// Sets a member value on an object. It raises when the value is not acceptable.
pub type MemberSetter = (@nodes.XamlObject, @nodes.XamlValue) -> Unit raise

///|
/// Reads a member value from an object, as get object nodes need.
pub type MemberGetter = (@nodes.XamlObject) -> @nodes.XamlValue raise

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
  /// Whether the value type is nullable: null is a value of the member, and text converts with the
  /// value type's converter, as System.Xaml uses the converter of `T` for `Nullable<T>`.
  nullable : Bool
  priv setter : MemberSetter?
  priv getter : MemberGetter?
  /// The bracket pairs of markup extension text for the member, declared or inherited with it.
  bracket_pairs : ReadOnlyArray[(Char, Char)]
  /// The value that saving leaves out, converted to the value type at `build()`.
  default_value : @nodes.XamlValue?
  visibility : SerializationVisibility
  /// The members of the type that saving writes before this one; names that are not members of
  /// the type are left out, as System.Xaml `XamlMember.LookupDependsOn` ignores them.
  depends_on : ReadOnlyArray[String]
  /// The constructor parameter that receives the member's value.
  constructor_argument : String?
  /// The dependency property that the member is, when `add_dependency_member` or `add_attached_dependency_member` registered it.
  dependency_property : @dependency.PropertyInfo?
  /// The routed event that the member is, when `add_routed_event_member` registered it.
  routed_event : @events.RoutedEventInfo?
  /// Where the member may be written: as `XamlLanguage` declares it for a directive, as an
  /// attribute and as an element for every other member.
  allowed_locations : AllowedLocations
  /// The item type of a collection directive, which holds several items, such as `x:Object` for
  /// `x:Arguments`; `None` for every other member.
  item_type : @nodes.XamlTypeName?
  priv type_converter : TypeConverter?
  priv value_serializer : ValueSerializer?
  priv save_reader : SaveReader?
  priv should_serialize : ShouldSerialize?
  priv event_adder : EventAdder?
  /// Whether `add_paired_event_member` registered the member.
  priv paired_registration : Bool
  /// Whether the type that has the member has the other one of the pair too. They do not refer to each other,
  /// because native and wasm do not free a cycle.
  priv is_paired : Bool
}

///|
/// The member name that start member nodes carry for this member: `Member` for properties and
/// events, `Attached` for attached properties and attached events, and `Directive` only for
/// directives (design D3).
pub fn XamlMember::member_name(self : XamlMember) -> @nodes.XamlMemberName {
  // Every member other than a directive is registered on a type, so it has a declaring type.
  let owner = () => {
    self.declaring_type.unwrap_or(
      @nodes.XamlTypeName::new(self.namespace_uri, ""),
    )
  }
  match self.kind {
    Property | Event => Member(owner=owner(), name=self.name)
    Attached | AttachedEvent => Attached(owner=owner(), name=self.name)
    Directive => Directive(namespace_uri=self.namespace_uri, name=self.name)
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
/// The type converter registered on the member itself. It takes precedence over the converter of
/// the value type (`SchemaContext::member_type_converter`).
pub fn XamlMember::type_converter(self : XamlMember) -> TypeConverter? {
  self.type_converter
}

///|
/// The value serializer registered on the member itself. It takes precedence over the value
/// serializer of the value type (`SchemaContext::member_value_serializer`).
pub fn XamlMember::value_serializer(self : XamlMember) -> ValueSerializer? {
  self.value_serializer
}

///|
/// Whether the member is an attached property or an attached event.
pub fn XamlMember::is_attached(self : XamlMember) -> Bool {
  self.kind is (Attached | AttachedEvent)
}

///|
/// Whether the member is an event or an attached event, which an event adder sets.
pub fn XamlMember::is_event(self : XamlMember) -> Bool {
  self.kind is (Event | AttachedEvent)
}

///|
/// The event adder of an event member, declared or inherited.
pub fn XamlMember::event_adder(self : XamlMember) -> EventAdder? {
  self.event_adder
}

///|
/// The other member of a pair that `add_paired_event_member` registered: the attached event for the
/// event and the event for the attached event, as the type that the member was found on has them.
/// `None` for every other member, and for one whose partner a derived type replaced.
pub fn XamlMember::paired_event(self : XamlMember) -> XamlMember? {
  // The two are registered together and differ only in their kind.
  if !self.is_paired {
    None
  } else if self.kind is Event {
    Some({ ..self, kind: AttachedEvent, })
  } else {
    Some({ ..self, kind: Event, })
  }
}

///|
/// How many values, start objects and get objects the member holds in a node stream (design D8):
/// several for collection directives, for `x:_UnknownContent` and for event members, whose adder
/// receives every value, and at most one for every other member.
pub fn XamlMember::value_cardinality(
  self : XamlMember,
) -> @nodes.ValueCardinality {
  if self.is_collection_directive() ||
    self.is_event() ||
    (self.is_directive() && self.name == directive_unknown_content) {
    Several
  } else {
    AtMostOne
  }
}

///|
pub fn XamlMember::is_directive(self : XamlMember) -> Bool {
  self.kind is Directive
}

///|
/// Whether the member is a collection directive, such as `x:Arguments` or `x:_Items`, which holds
/// several items of its `item_type`.
pub fn XamlMember::is_collection_directive(self : XamlMember) -> Bool {
  self.kind is Directive && self.item_type is Some(_)
}

///|
/// Allowed as an attribute and as an element.
let anywhere : AllowedLocations = { attribute: true, element: true, }

///|
/// A directive member of a XAML namespace: a collection directive when `item_type` is given, and
/// allowed as an attribute and as an element unless `allowed_locations` says otherwise.
pub fn XamlMember::directive(
  namespace_uri : String,
  name : String,
  value_type? : @nodes.XamlTypeName,
  item_type? : @nodes.XamlTypeName,
  allowed_locations~ : AllowedLocations = anywhere,
) -> XamlMember {
  {
    name,
    kind: Directive,
    declaring_type: None,
    namespace_uri,
    value_type,
    allowed_locations,
    item_type,
    nullable: false,
    bracket_pairs: [],
    default_value: None,
    visibility: Visible,
    depends_on: [],
    constructor_argument: None,
    dependency_property: None,
    routed_event: None,
    setter: None,
    getter: None,
    type_converter: None,
    value_serializer: None,
    save_reader: None,
    should_serialize: None,
    event_adder: None,
    paired_registration: false,
    is_paired: false,
  }
}
