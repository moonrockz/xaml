///|
/// A registration problem that `SchemaContextBuilder::build` reports.
#derive(Eq, Debug)
pub(all) enum SchemaConflict {
  /// Two types use the same namespace URI and name.
  DuplicateType(@nodes.XamlTypeName)
  /// A type registers two members, or a member and an attached member, with the same name.
  DuplicateMember(@nodes.XamlTypeName, String)
  /// Two directives use the same namespace URI and name.
  DuplicateDirective(namespace_uri~ : String, name~ : String)
  /// A base type that is not registered.
  UnknownBaseType(@nodes.XamlTypeName, base~ : @nodes.XamlTypeName)
  /// A base type chain that returns to the type.
  BaseTypeCycle(@nodes.XamlTypeName)
  /// A content property or positional parameter that names no member of the type.
  UnknownMember(@nodes.XamlTypeName, String)
}

///|
pub fn SchemaConflict::message(self : SchemaConflict) -> String {
  match self {
    DuplicateType(t) => "type \{qualified(t)} is registered more than once"
    DuplicateMember(t, m) =>
      "type \{qualified(t)} registers member \{m} more than once"
    DuplicateDirective(namespace_uri~, name~) =>
      "directive {\{namespace_uri}}\{name} is registered more than once"
    UnknownBaseType(t, base~) =>
      "type \{qualified(t)} names base type \{qualified(base)}, which is not registered"
    BaseTypeCycle(t) => "the base types of \{qualified(t)} form a cycle"
    UnknownMember(t, m) =>
      "type \{qualified(t)} names member \{m}, which it does not declare or inherit"
  }
}

///|
/// `{namespace}Name`, the form that messages use.
fn qualified(name : @nodes.XamlTypeName) -> String {
  "{\{name.namespace_uri}}\{name.name}"
}

///|
/// The registrations do not form a valid schema context.
#derive(Eq, Debug)
pub(all) suberror SchemaError {
  Conflicts(ReadOnlyArray[SchemaConflict])
}

///|
pub fn SchemaError::message(self : SchemaError) -> String {
  let Conflicts(conflicts) = self
  let parts = conflicts.iter().map(c => c.message()).collect()
  "invalid schema registrations: \{parts.join("; ")}"
}

///|
/// Collects type and directive registrations and builds an immutable `SchemaContext` (design D3).
pub struct SchemaContextBuilder {
  priv types : Array[XamlTypeDefinition]
  priv directives : Array[XamlMember]
}

///|
pub fn SchemaContextBuilder::new() -> SchemaContextBuilder {
  { types: [], directives: [], }
}

///|
pub fn SchemaContextBuilder::add_type(
  self : SchemaContextBuilder,
  definition : XamlTypeDefinition,
) -> SchemaContextBuilder {
  self.types.push(definition)
  self
}

///|
/// Add a directive of a XAML namespace other than the built-in XAML language namespace.
pub fn SchemaContextBuilder::add_directive(
  self : SchemaContextBuilder,
  namespace_uri : String,
  name : String,
  value_type? : @nodes.XamlTypeName,
) -> SchemaContextBuilder {
  self.directives.push(XamlMember::directive(namespace_uri, name, value_type?))
  self
}

///|
/// An immutable set of registered XAML types and directives.
///
/// Every context contains the XAML language namespace with its built-in types and directives.
pub struct SchemaContext {
  priv types : Map[@nodes.XamlTypeName, XamlType]
  priv directives : Map[(String, String), XamlMember]
}

///|
/// Build the context, or raise `SchemaError` with every conflict in registration order.
pub fn SchemaContextBuilder::build(
  self : SchemaContextBuilder,
) -> SchemaContext raise SchemaError {
  let conflicts : Array[SchemaConflict] = []
  let definitions : Map[@nodes.XamlTypeName, XamlTypeDefinition] = Map([])
  let order : Array[@nodes.XamlTypeName] = []
  for definition in builtin_types() {
    definitions[definition.name] = definition
    order.push(definition.name)
  }
  for definition in self.types {
    if definitions.contains(definition.name) {
      conflicts.push(DuplicateType(definition.name))
      continue
    }
    definitions[definition.name] = definition
    order.push(definition.name)
  }
  for name in order {
    let definition = definitions[name]
    let seen : Map[String, Unit] = Map([])
    for entry in definition.members {
      if seen.contains(entry.name) {
        conflicts.push(DuplicateMember(name, entry.name))
      }
      seen[entry.name] = ()
    }
  }
  // Each type with its base chain, most derived first. A type with a broken chain gets none.
  let chains : Map[@nodes.XamlTypeName, Array[XamlTypeDefinition]] = Map([])
  for name in order {
    let chain = [definitions[name]]
    let mut broken = false
    while chain.last().unwrap().base_type is Some(base) {
      if base == name || chain.iter().any(d => d.name == base) {
        conflicts.push(BaseTypeCycle(name))
        broken = true
        break
      }
      guard definitions.get(base) is Some(base_definition) else {
        if chain.length() == 1 {
          conflicts.push(UnknownBaseType(name, base~))
        }
        broken = true
        break
      }
      chain.push(base_definition)
    }
    if !broken {
      chains[name] = chain
    }
  }
  let types : Map[@nodes.XamlTypeName, XamlType] = Map([])
  for name in order {
    guard chains.get(name) is Some(chain) else { continue }
    let definition = chain[0]
    let members : Map[String, XamlMember] = Map([])
    let member_order : Array[String] = []
    let attached : Map[String, XamlMember] = Map([])
    for i = chain.length() - 1; i >= 0; i = i - 1 {
      let declaring = chain[i]
      for entry in declaring.members {
        let registered = XamlMember::{
          name: entry.name,
          kind: entry.kind,
          declaring_type: Some(declaring.name),
          namespace_uri: declaring.name.namespace_uri,
          value_type: entry.value_type,
          setter: entry.setter,
          getter: entry.getter,
          converter: entry.converter,
        }
        match entry.kind {
          Attached => if i == 0 { attached[entry.name] = registered }
          _ => {
            if !members.contains(entry.name) {
              member_order.push(entry.name)
            }
            members[entry.name] = registered
          }
        }
      }
    }
    let content_property = chain
      .iter()
      .filter_map(d => d.content_property)
      .head()
    // Report a bad content property only on the type that declares it, not on each derived type.
    if definition.content_property is Some(content) &&
      !members.contains(content) {
      conflicts.push(UnknownMember(name, content))
    }
    for parameter in definition.positional_parameters {
      if !members.contains(parameter) {
        conflicts.push(UnknownMember(name, parameter))
      }
    }
    // Converters, collection and dictionary adders and markup extension behavior are inherited from
    // the nearest base type that registers them. Factories are not: each type creates its own objects.
    let extension = chain.iter().filter(d => d.provide_value is Some(_)).head()
    types[name] = {
      name,
      base_type: definition.base_type,
      content_property,
      positional_parameters: ReadOnlyArray::from_array(
        extension.map(d => d.positional_parameters).unwrap_or([]),
      ),
      members,
      member_order: ReadOnlyArray::from_array(member_order),
      attached,
      factory: definition.factory,
      converter: chain.iter().filter_map(d => d.converter).head(),
      add_item: chain.iter().filter_map(d => d.add_item).head(),
      add_entry: chain.iter().filter_map(d => d.add_entry).head(),
      provide_value: extension.bind(d => d.provide_value),
    }
  }
  let directives : Map[(String, String), XamlMember] = Map([])
  for directive in builtin_directives() {
    directives[(directive.namespace_uri, directive.name)] = directive
  }
  for directive in self.directives {
    let key = (directive.namespace_uri, directive.name)
    if directives.contains(key) {
      conflicts.push(
        DuplicateDirective(
          namespace_uri=directive.namespace_uri,
          name=directive.name,
        ),
      )
      continue
    }
    directives[key] = directive
  }
  if !conflicts.is_empty() {
    raise Conflicts(ReadOnlyArray::from_array(conflicts))
  }
  { types, directives, }
}

///|
pub fn SchemaContext::get_type(
  self : SchemaContext,
  name : @nodes.XamlTypeName,
) -> XamlType? {
  self.types.get(name)
}

///|
/// The type registered as `name` in the XAML namespace `namespace_uri`.
pub fn SchemaContext::lookup_type(
  self : SchemaContext,
  namespace_uri : String,
  name : String,
) -> XamlType? {
  self.types.get(@nodes.XamlTypeName::new(namespace_uri, name))
}

///|
/// The types registered in the XAML namespace `namespace_uri`, in registration order.
pub fn SchemaContext::types_in(
  self : SchemaContext,
  namespace_uri : String,
) -> Array[XamlType] {
  self.types
  .values()
  .filter(t => t.name.namespace_uri == namespace_uri)
  .collect()
}

///|
/// The directive `name` of the XAML namespace `namespace_uri`.
pub fn SchemaContext::directive(
  self : SchemaContext,
  namespace_uri : String,
  name : String,
) -> XamlMember? {
  self.directives.get((namespace_uri, name))
}

///|
/// The attached member `name` that the type `owner` defines.
pub fn SchemaContext::attached_member(
  self : SchemaContext,
  owner : @nodes.XamlTypeName,
  name : String,
) -> XamlMember? {
  match self.types.get(owner) {
    Some(t) => t.attached_member(name)
    None => None
  }
}

///|
/// Resolve a dotted name such as `Grid.Row`, written in the XAML namespace `namespace_uri`, to the
/// attached member `Row` of the type `Grid` of that namespace.
pub fn SchemaContext::resolve_attached_member(
  self : SchemaContext,
  namespace_uri : String,
  dotted_name : String,
) -> XamlMember? {
  guard dotted_name.rev_find(".") is Some(dot) else { return None }
  let owner = dotted_name[:dot].to_owned()
  let local_name = dotted_name[dot + 1:].to_owned()
  if owner.is_empty() || local_name.is_empty() {
    return None
  }
  self.attached_member(
    @nodes.XamlTypeName::new(namespace_uri, owner),
    local_name,
  )
}

///|
/// Whether a value of type `type_name` can be used where `target` is expected: the types are equal
/// or `target` is a base type of `type_name`.
pub fn SchemaContext::is_assignable(
  self : SchemaContext,
  type_name : @nodes.XamlTypeName,
  target : @nodes.XamlTypeName,
) -> Bool {
  let mut current = Some(type_name)
  // A built context has no base type cycles, so the walk ends.
  while current is Some(name) {
    if name == target {
      return true
    }
    current = match self.types.get(name) {
      Some(t) => t.base_type
      None => None
    }
  }
  false
}
