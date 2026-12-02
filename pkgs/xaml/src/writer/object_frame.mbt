// What the object writer knows about an open object, and the types and names that it looks up.

///|
/// A node of the stream, which a load error is about.
priv struct Site {
  node : @nodes.XamlNode
  index : Int32
  span : @nodes.SourceSpan?
}

///|
/// Every error of the object writer itself, with the span of the node or, without one, its index.
fn Site::error(self : Site, message : String) -> @nodes.XamlWriteError {
  InvalidNode(node=self.node, index=self.index, message~, span=self.span)
}

///|
/// The namespace URIs of the prefixes in scope. The map is immutable, so every object keeps its own.
type Namespaces = @sorted_map.SortedMap[String, String]

///|
let initial_namespaces : Namespaces = @sorted_map.SortedMap([
  ("xml", @schema.xml_namespace),
])

///|
priv struct ObjectFrame {
  /// The type that the stream names. It decides what members and values mean.
  type_ : @schema.XamlType
  start : Site
  namespaces : Namespaces
  /// The object, once it is created. It is never `Null`.
  mut instance : @nodes.XamlValue?
  /// The type of the instance, which can derive from `type_`. Its operations take the instance.
  mut runtime : @schema.XamlType
  mut open_member : MemberFrame?
}

///|
fn ObjectFrame::new(
  type_ : @schema.XamlType,
  start : Site,
  namespaces : Namespaces,
) -> ObjectFrame {
  {
    type_,
    start,
    namespaces,
    instance: None,
    runtime: type_,
    open_member: None,
  }
}

///|
priv struct MemberFrame {
  definition : @schema.XamlMember
  site : Site
  /// The value node of the member. An object goes to the member at its own end.
  mut value : (@nodes.XamlValue, Site)?
}

///|
/// The types and members of a schema context. It keeps the closed generic types, because the schema
/// context closes a type again on each request, which takes time for every member of the type.
priv struct TypeLookup {
  context : @schema.SchemaContext
  closed : Map[@nodes.XamlTypeName, @schema.XamlType]
}

///|
fn TypeLookup::resolve_type(
  self : TypeLookup,
  name : @nodes.XamlTypeName,
) -> @schema.XamlType raise @schema.TypeResolutionError {
  if name.arity() == 0 {
    return self.context.resolve_type(name)
  }
  if self.closed.get(name) is Some(found) {
    return found
  }
  let found = self.context.resolve_type(name)
  self.closed[name] = found
  found
}

///|
fn TypeLookup::get_type(
  self : TypeLookup,
  name : @nodes.XamlTypeName,
) -> @schema.XamlType? {
  try self.resolve_type(name) catch {
    _ => None
  } noraise {
    found => Some(found)
  }
}

///|
/// `SchemaContext::resolve_member` with the closed types of this lookup.
fn TypeLookup::resolve_member(
  self : TypeLookup,
  name : @nodes.XamlMemberName,
) -> @schema.XamlMember? {
  match name {
    Member(owner~, name~) => self.get_type(owner).bind(t => t.find_member(name))
    Attached(owner~, name~) =>
      self.get_type(owner).bind(t => t.attached_member(name))
    Directive(_) | UnknownDirective(_) => self.context.resolve_member(name)
  }
}

///|
/// `SchemaContext::member_rule` with the closed types of this lookup.
fn TypeLookup::member_rule(
  self : TypeLookup,
  name : @nodes.XamlMemberName,
) -> @nodes.MemberRule {
  match self.resolve_member(name) {
    Some(found) =>
      { identity: found.member_name(), values: found.value_cardinality(), }
    None => { identity: name, values: Several, }
  }
}

///|
fn unknown_type(
  name : @nodes.XamlTypeName,
  error : @schema.TypeResolutionError,
) -> String {
  match error {
    UnknownType(unknown) if unknown == name => "unknown type \{name}"
    _ => "unknown type \{name}: \{error.message()}"
  }
}

///|
fn unknown_member(name : @nodes.XamlMemberName) -> String {
  match name {
    Member(owner~, name~) => "unknown member \{name} of \{owner}"
    Attached(owner~, name~) => "unknown attached member \{name} of \{owner}"
    Directive(_) | UnknownDirective(_) =>
      "unknown directive \{member_text(name)}"
  }
}

///|
/// A member for an error message.
fn member_text(name : @nodes.XamlMemberName) -> String {
  match name {
    Member(owner~, name~) | Attached(owner~, name~) => "\{owner}.\{name}"
    Directive(namespace_uri~, name~)
    | UnknownDirective(namespace_uri~, name~) => "{\{namespace_uri}}\{name}"
  }
}

///|
/// A value for an error message: text in quotes, and the type of every other value.
fn value_text(value : @nodes.XamlValue) -> String {
  match value {
    String(text) => @syntax.quoted(text)
    Null => "null"
    _ =>
      match @schema.value_type_name(value) {
        Some(name) => "a value of \{name}"
        None => "a list"
      }
  }
}
