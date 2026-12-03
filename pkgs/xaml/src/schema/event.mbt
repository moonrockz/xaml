// Event members, attached events and paired event members (design D3, 2F4).

///|
/// Adds the handlers of an event member to an object: the target's XAML type and handle as a pair,
/// never adapted to a base key, the member's top-level value nodes unchanged in document order, each
/// with its own span (a nested object as its start object or get object node), the start member's
/// span, and the erased `event_handlers` handle of the load settings, passed unchanged (design D3).
/// It receives every value of the member in one call and diagnoses extra values itself.
///
/// The object writer keeps the message and the span of an `InvalidNode` error, such as one at a value. To the message of any other
/// error it adds the member and its span.
pub type EventAdder = (
  XamlType,
  @nodes.XamlObject,
  ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)],
  @nodes.SourceSpan?,
  @nodes.XamlObject?,
) -> Unit raise

///|
fn event_definition(
  name : String,
  kind : XamlMemberKind,
  adder : EventAdder,
  paired : Bool,
  routed_event : @events.RoutedEventInfo?,
) -> MemberDefinition {
  {
    name,
    kind,
    value_type: None,
    nullable: false,
    setter: None,
    getter: None,
    save_reader: None,
    type_converter: None,
    value_serializer: None,
    bracket_pairs: [],
    default_value: None,
    should_serialize: None,
    visibility: Visible,
    depends_on: [],
    constructor_argument: None,
    event_adder: Some(adder),
    paired,
    routed_event,
    dependency: None,
  }
}

///|
/// Add an event member that `adder` sets: an `Event` of the type, or with `attached` an
/// `AttachedEvent` that the type defines for other objects. An event shares the instance name space
/// of the type and an attached event the attachable one. Two calls never form a pair, even with one
/// adder.
pub fn XamlTypeDefinition::add_event_member(
  self : XamlTypeDefinition,
  name : String,
  adder~ : EventAdder,
  attached~ : Bool = false,
) -> XamlTypeDefinition {
  let kind : XamlMemberKind = if attached { AttachedEvent } else { Event }
  self.members.push(event_definition(name, kind, adder, false, None))
  self
}

///|
/// Add an `Event` and an `AttachedEvent` member of one name with one adder, recorded as a pair that
/// `XamlMember::paired_event` gives, as a routed event is both. Each member takes its own name space.
pub fn XamlTypeDefinition::add_paired_event_member(
  self : XamlTypeDefinition,
  name : String,
  adder~ : EventAdder,
) -> XamlTypeDefinition {
  self.add_event_pair(name, adder, None)
}

///|
fn XamlTypeDefinition::add_event_pair(
  self : XamlTypeDefinition,
  name : String,
  adder : EventAdder,
  routed_event : @events.RoutedEventInfo?,
) -> XamlTypeDefinition {
  for kind in [Event, AttachedEvent] {
    self.members.push(event_definition(name, kind, adder, true, routed_event))
  }
  self
}

///|
/// Link the members of each pair that a type has: the event among `members` and the attached event
/// among `attached_events` of one name, both registered together by one declaring type. The linked
/// copies replace the members in the maps.
fn link_pairs(
  members : Map[String, XamlMember],
  attached_events : Map[String, XamlMember],
) -> Unit {
  let pairs : Array[(XamlMember, XamlMember)] = []
  for name, event in members {
    guard event.kind is Event && event.paired_registration else { continue }
    guard attached_events.get(name) is Some(attached) &&
      attached.paired_registration &&
      attached.declaring_type == event.declaring_type else {
      continue
    }
    pairs.push((event, attached))
  }
  for pair in pairs {
    let event = { ..pair.0, paired: Ref(None), }
    let attached = { ..pair.1, paired: Ref(None), }
    event.paired.val = Some(attached)
    attached.paired.val = Some(event)
    members[event.name] = event
    attached_events[attached.name] = attached
  }
}

///|
/// The rule that a schema-backed writer applies to a start member (design D8, 2F17): the resolved
/// member's name as its identity, so one member named through two owners is one member, with the
/// member's value cardinality; a name that resolves to nothing is its own identity and holds several
/// values, because a document can have them there. An `UnknownDirective` never resolves.
pub fn SchemaContext::member_rule(
  self : SchemaContext,
  name : @nodes.XamlMemberName,
) -> @nodes.MemberRule {
  match self.resolve_member(name) {
    Some(m) => { identity: m.member_name(), values: m.value_cardinality(), }
    None => { identity: name, values: Several, }
  }
}

///|
/// The member that `name` names, or `None` when it resolves to nothing.
pub fn SchemaContext::resolve_member(
  self : SchemaContext,
  name : @nodes.XamlMemberName,
) -> XamlMember? {
  match name {
    Member(owner~, name~) => self.get_type(owner).bind(t => t.find_member(name))
    Attached(owner~, name~) => self.attached_member(owner, name)
    Directive(namespace_uri~, name~) => self.directive(namespace_uri, name)
    UnknownDirective(..) => None
  }
}
