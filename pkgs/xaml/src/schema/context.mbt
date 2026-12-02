///|
/// A registration problem that `SchemaContextBuilder::build` reports.
#derive(Eq, Debug)
pub(all) enum SchemaConflict {
  /// Two types use the same namespace URI, name and generic arity.
  DuplicateType(namespace_uri~ : String, name~ : String, arity~ : Int32)
  /// A member or base type of a generic type refers to a type parameter that the type does not
  /// declare.
  UnknownTypeParameter(@nodes.XamlTypeName, String)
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
    DuplicateType(namespace_uri~, name~, arity~) =>
      "type {\{namespace_uri}}\{name} with \{arity} type parameter(s) is registered more than once"
    UnknownTypeParameter(t, parameter) =>
      "type \{qualified(t)} refers to the type parameter \{parameter}, which it does not declare"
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
/// `{namespace}Name`, with type arguments in the same form, as messages show type names.
fn qualified(name : @nodes.XamlTypeName) -> String {
  name.to_string()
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
  priv types : Map[TypeKey, XamlType]
  /// The generic arities registered for each namespace and name, for arity mismatch errors.
  priv arities : Map[(String, String), Array[Int32]]
  priv directives : Map[(String, String), XamlMember]
}

///|
/// One definition of a base chain, with the map from its type parameters to their arguments in
/// terms of the most derived type of the chain.
priv struct ChainLink {
  definition : XamlTypeDefinition
  arguments : Map[String, @nodes.XamlTypeName]
}

///|
/// Build the context, or raise `SchemaError` with every conflict in registration order.
pub fn SchemaContextBuilder::build(
  self : SchemaContextBuilder,
) -> SchemaContext raise SchemaError {
  let conflicts : Array[SchemaConflict] = []
  let definitions : Map[TypeKey, XamlTypeDefinition] = Map([])
  let order : Array[TypeKey] = []
  for definition in builtin_types() {
    definitions[definition_key(definition.name)] = definition
    order.push(definition_key(definition.name))
  }
  for definition in self.types {
    let key = definition_key(definition.name)
    if definitions.contains(key) {
      conflicts.push(
        DuplicateType(namespace_uri=key.0, name=key.1, arity=key.2),
      )
      continue
    }
    definitions[key] = definition
    order.push(key)
  }
  for key in order {
    let definition = definitions[key]
    let name = definition.name
    let seen : Map[String, Unit] = Map([])
    for entry in definition.members {
      if seen.contains(entry.name) {
        conflicts.push(DuplicateMember(name, entry.name))
      }
      seen[entry.name] = ()
    }
    let referenced = definition.base_type.iter().to_array()
    for entry in definition.members {
      if entry.value_type is Some(value_type) {
        referenced.push(value_type)
      }
    }
    let unknown : Array[String] = []
    for type_name in referenced {
      for parameter in unknown_parameters(type_name, definition.type_parameters) {
        if !unknown.contains(parameter) {
          unknown.push(parameter)
          conflicts.push(UnknownTypeParameter(name, parameter))
        }
      }
    }
  }
  // Each type with its base chain, most derived first. A type with a broken chain gets none.
  let chains : Map[TypeKey, Array[ChainLink]] = Map([])
  for key in order {
    let name = definitions[key].name
    let chain = [
      ChainLink::{ definition: definitions[key], arguments: Map([]), },
    ]
    let mut broken = false
    while chain.last() is Some(last) && last.definition.base_type is Some(base) {
      let base = substitute(base, last.arguments)
      let base_key = definition_key(base)
      if base_key == key ||
        chain
        .iter()
        .any(link => definition_key(link.definition.name) == base_key) {
        conflicts.push(BaseTypeCycle(name))
        broken = true
        break
      }
      guard definitions.get(base_key) is Some(base_definition) else {
        if chain.length() == 1 {
          conflicts.push(UnknownBaseType(name, base~))
        }
        broken = true
        break
      }
      chain.push({
        definition: base_definition,
        arguments: parameter_map(base_definition.type_parameters, base),
      })
    }
    if !broken {
      chains[key] = chain
    }
  }
  let types : Map[TypeKey, XamlType] = Map([])
  let arities : Map[(String, String), Array[Int32]] = Map([])
  for key in order {
    guard chains.get(key) is Some(chain) else { continue }
    let definition = chain[0].definition
    let name = definition.name
    match arities.get((key.0, key.1)) {
      Some(list) => list.push(key.2)
      None => arities[(key.0, key.1)] = [key.2]
    }
    let members : Map[String, XamlMember] = Map([])
    let member_order : Array[String] = []
    let attached : Map[String, XamlMember] = Map([])
    for i = chain.length() - 1; i >= 0; i = i - 1 {
      let declaring = chain[i].definition
      let arguments = chain[i].arguments
      for entry in declaring.members {
        let registered = XamlMember::{
          name: entry.name,
          kind: entry.kind,
          declaring_type: Some(substitute(declaring.name, arguments)),
          namespace_uri: declaring.name.namespace_uri,
          value_type: entry.value_type.map(t => substitute(t, arguments)),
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
      .filter_map(link => link.definition.content_property)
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
    let inherited = chain.map(link => link.definition)
    let extension = inherited
      .iter()
      .filter(d => d.provide_value is Some(_))
      .head()
    types[key] = {
      name,
      type_parameters: definition.type_parameters,
      base_type: definition.base_type,
      content_property,
      positional_parameters: ReadOnlyArray::from_array(
        extension.map(d => d.positional_parameters).unwrap_or([]),
      ),
      members,
      member_order: ReadOnlyArray::from_array(member_order),
      attached,
      factory: definition.factory,
      converter: inherited.iter().filter_map(d => d.converter).head(),
      add_item: inherited.iter().filter_map(d => d.add_item).head(),
      add_entry: inherited.iter().filter_map(d => d.add_entry).head(),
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
  { types, arities, directives, }
}

///|
/// The type that `name` names, closed over its type arguments, or `None` when `resolve_type` fails.
pub fn SchemaContext::get_type(
  self : SchemaContext,
  name : @nodes.XamlTypeName,
) -> XamlType? {
  if name.arity() == 0 {
    return self.types.get(definition_key(name))
  }
  try self.resolve_type(name) catch {
    _ => None
  } noraise {
    t => Some(t)
  }
}

///|
/// The type that `name` names. For a generic type every type argument, at any depth, must resolve
/// with its arity, and the result is the closed type with the arguments substituted into its base
/// and member types.
pub fn SchemaContext::resolve_type(
  self : SchemaContext,
  name : @nodes.XamlTypeName,
) -> XamlType raise TypeResolutionError {
  let pending = [name]
  while pending.pop() is Some(current) {
    if !self.types.contains(definition_key(current)) {
      match self.arities.get((current.namespace_uri, current.name)) {
        Some(expected) =>
          raise ArityMismatch(
            name=current,
            expected=ReadOnlyArray::from_array(expected),
            given=current.arity(),
          )
        None => raise UnknownType(current)
      }
    }
    for argument in current.type_arguments {
      pending.push(argument)
    }
  }
  guard self.types.get(definition_key(name)) is Some(t) else {
    raise UnknownType(name)
  }
  if name.arity() == 0 {
    t
  } else {
    t.close(name)
  }
}

///|
/// The type registered as `name` with `arity` type parameters in the XAML namespace
/// `namespace_uri`. A generic type is returned open, with its type parameters.
pub fn SchemaContext::lookup_type(
  self : SchemaContext,
  namespace_uri : String,
  name : String,
  arity~ : Int32 = 0,
) -> XamlType? {
  self.types.get((namespace_uri, name, arity))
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
  match self.get_type(owner) {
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
    current = match self.types.get(definition_key(name)) {
      Some(t) =>
        t.base_type.map(base => {
          substitute(base, parameter_map(t.type_parameters, name))
        })
      None => None
    }
  }
  false
}
