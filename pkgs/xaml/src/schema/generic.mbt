///|
/// The namespace of type parameter references. No type is registered in it.
pub let type_parameter_namespace : String = "urn:moonrockz:xaml:type-parameter"

///|
/// A reference to the type parameter `name` of the generic type being registered, for member and
/// base types, such as the `T` of a member `Value` of `Box(T)`.
pub fn type_parameter(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(type_parameter_namespace, name)
}

///|
/// Why a type name does not resolve to a registered type.
#derive(Eq, Debug)
pub(all) suberror TypeResolutionError {
  /// No type is registered with this namespace, name and arity, and the name is not registered
  /// with another arity either. `name` is the innermost name that fails, such as a type argument.
  UnknownType(@nodes.XamlTypeName)
  /// The name is registered only with other generic arities.
  ArityMismatch(
    name~ : @nodes.XamlTypeName,
    expected~ : ReadOnlyArray[Int32],
    given~ : Int32
  )
}

///|
pub fn TypeResolutionError::message(self : TypeResolutionError) -> String {
  match self {
    UnknownType(name) => "type \{name} is not registered"
    ArityMismatch(name~, expected~, given~) => {
      let counts = expected
        .iter()
        .map(n => n.to_string())
        .collect()
        .join(" or ")
      "type {\{name.namespace_uri}}\{name.name} takes \{counts} type argument(s), not \{given}"
    }
  }
}

///|
/// The key that type definitions are registered under: namespace, local name and generic arity.
type TypeKey = (String, String, Int32)

///|
fn definition_key(name : @nodes.XamlTypeName) -> TypeKey {
  (name.namespace_uri, name.name, name.arity())
}

///|
/// A post-order rebuild step of `rebuild`.
priv struct RebuildFrame {
  name : @nodes.XamlTypeName
  arguments : Array[@nodes.XamlTypeName]
}

///|
/// `name` rebuilt node by node: a node that `replace` maps is replaced whole, and every other node
/// keeps its arity, takes the namespace and name that `rename` gives and has its type arguments
/// rebuilt. It uses an explicit work stack, so nested names cannot overflow a target's stack.
fn rebuild(
  name : @nodes.XamlTypeName,
  replace : (@nodes.XamlTypeName) -> @nodes.XamlTypeName?,
  rename : (@nodes.XamlTypeName) -> (String, String),
) -> @nodes.XamlTypeName {
  if replace(name) is Some(replacement) {
    return replacement
  }
  let frames = [RebuildFrame::{ name, arguments: [], }]
  let mut result = name
  while frames.last() is Some(frame) {
    let next = frame.arguments.length()
    if next < frame.name.arity() {
      let argument = frame.name.type_arguments[next]
      match replace(argument) {
        Some(replacement) => frame.arguments.push(replacement)
        None => frames.push({ name: argument, arguments: [], })
      }
      continue
    }
    frames.pop() |> ignore
    let (namespace_uri, local_name) = rename(frame.name)
    let rebuilt = @nodes.XamlTypeName::new(
      namespace_uri,
      local_name,
      type_arguments=frame.arguments,
    )
    match frames.last() {
      Some(parent) => parent.arguments.push(rebuilt)
      None => result = rebuilt
    }
  }
  result
}

///|
/// `name` with each type parameter reference that `arguments` maps replaced by its argument.
fn substitute(
  name : @nodes.XamlTypeName,
  arguments : Map[String, @nodes.XamlTypeName],
) -> @nodes.XamlTypeName {
  if arguments.is_empty() {
    return name
  }
  rebuild(
    name,
    n => {
      if n.namespace_uri == type_parameter_namespace && n.arity() == 0 {
        arguments.get(n.name)
      } else {
        None
      }
    },
    n => (n.namespace_uri, n.name),
  )
}

///|
/// The map from the type parameters of `parameters` to the type arguments of `name`.
fn parameter_map(
  parameters : ReadOnlyArray[String],
  name : @nodes.XamlTypeName,
) -> Map[String, @nodes.XamlTypeName] {
  let map = Map([])
  for i, parameter in parameters {
    if name.type_arguments.get(i) is Some(argument) {
      map[parameter] = argument
    }
  }
  map
}

///|
/// The type parameter references in `name` that are not in `parameters`.
fn unknown_parameters(
  name : @nodes.XamlTypeName,
  parameters : ReadOnlyArray[String],
) -> Array[String] {
  let found = []
  let pending = [name]
  while pending.pop() is Some(n) {
    if n.namespace_uri == type_parameter_namespace &&
      !parameters.contains(n.name) &&
      !found.contains(n.name) {
      found.push(n.name)
    }
    for argument in n.type_arguments {
      pending.push(argument)
    }
  }
  found
}

///|
/// `member` of an open type, with `arguments` substituted into its declaring and value types.
fn XamlMember::substitute(
  self : XamlMember,
  arguments : Map[String, @nodes.XamlTypeName],
) -> XamlMember {
  {
    ..self,
    declaring_type: self.declaring_type.map(t => substitute(t, arguments)),
    value_type: self.value_type.map(t => substitute(t, arguments)),
  }
}

///|
/// The closed type of the open generic type `self` for the type arguments of `name`.
fn XamlType::close(self : XamlType, name : @nodes.XamlTypeName) -> XamlType {
  let arguments = parameter_map(self.type_parameters, name)
  let members = Map([])
  for member_name, entry in self.members {
    members[member_name] = entry.substitute(arguments)
  }
  let attached = Map([])
  for member_name, entry in self.attached {
    attached[member_name] = entry.substitute(arguments)
  }
  let attached_events = Map([])
  for member_name, entry in self.attached_events {
    attached_events[member_name] = entry.substitute(arguments)
  }
  link_pairs(members, attached_events)
  let hidden_members = self.hidden_members.map(m => m.substitute(arguments))
  let close_static = (fields : Map[String, XamlStaticMember]) => {
    let closed = Map([])
    for member_name, entry in fields {
      closed[member_name] = {
        ..entry,
        declaring_type: substitute(entry.declaring_type, arguments),
        value_type: entry.value_type.map(t => substitute(t, arguments)),
      }
    }
    closed
  }
  let constructors = self.constructors.map(c => {
    ..c,
    parameters: c.parameters.map(p => {
      ..p,
      type_name: substitute(p.type_name, arguments),
    }),
  })
  {
    ..self,
    name,
    base_type: self.base_type.map(t => substitute(t, arguments)),
    members,
    hidden_members,
    attached,
    attached_events,
    item_type: self.item_type.map(t => substitute(t, arguments)),
    key_type: self.key_type.map(t => substitute(t, arguments)),
    static_fields: close_static(self.static_fields),
    static_properties: close_static(self.static_properties),
    constructors,
  }
}
