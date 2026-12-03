// Types, members and values that the readers and writers look up and describe.

///|
/// The types and members of a schema context. It keeps the closed generic types, because the schema
/// context closes a type again on each request, which takes time for every member of the type.
pub struct TypeLookup {
  context : @schema.SchemaContext
  priv closed : Map[@nodes.XamlTypeName, @schema.XamlType]
}

///|
pub fn TypeLookup::new(context : @schema.SchemaContext) -> TypeLookup {
  { context, closed: Map([]), }
}

///|
pub fn TypeLookup::resolve_type(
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
pub fn TypeLookup::get_type(
  self : TypeLookup,
  name : @nodes.XamlTypeName,
) -> @schema.XamlType? {
  if name.arity() == 0 {
    return self.context.get_type(name)
  }
  try self.resolve_type(name) catch {
    _ => None
  } noraise {
    found => Some(found)
  }
}

///|
/// `SchemaContext::resolve_member` with the closed types of this lookup.
pub fn TypeLookup::resolve_member(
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
pub fn TypeLookup::member_rule(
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
/// A member for an error message.
pub fn member_text(name : @nodes.XamlMemberName) -> String {
  match name {
    Member(owner~, name~) | Attached(owner~, name~) => "\{owner}.\{name}"
    Directive(namespace_uri~, name~)
    | UnknownDirective(namespace_uri~, name~) => "{\{namespace_uri}}\{name}"
  }
}

///|
/// A value for an error message: text in quotes, a primitive such as `Double(10)`, and the type of an object.
pub fn value_text(value : @nodes.XamlValue) -> String {
  match value {
    String(text) => quoted(text)
    Null => "null"
    Object(handle) => "a value of \{handle.type_name()}"
    List(_) => "a list"
    _ => @debug.to_string(value)
  }
}
