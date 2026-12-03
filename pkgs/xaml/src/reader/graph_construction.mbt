// How loading constructs an object again (design D23).

///|
/// What constructs an object, when that is not the default constructor.
priv struct Construction {
  parameters : ReadOnlyArray[@schema.XamlParameter]
  arguments : ReadOnlyArray[@nodes.XamlValue]
  /// The type and the name of the factory method, unless it is a constructor.
  factory_method : (@nodes.XamlTypeName, String)?
  /// Whether the members add nothing.
  is_complete : Bool
}

///|
/// Describe the construction of an object and then what it holds. The default constructor comes first, except for a
/// markup extension with an instance descriptor, which prefers positional parameters (System.Xaml
/// `AddRecordConstructionMembers`).
fn GraphWalk::describe_object(
  self : GraphWalk,
  subject : Subject,
) -> Unit raise SaveFailure {
  let { handle, type_, .. } = subject
  let describer = type_.instance_descriptor()
  let is_extension = type_.is_markup_extension()
  let has_default = !type_.is_abstract() &&
    type_.default_constructor() is Some(_)
  if has_default && !(is_extension && describer is Some(_)) {
    self.describe_state(subject, None)
    return
  }
  let construction = match describer {
    Some(describe) => self.described_construction(type_, handle, describe)
    None => self.construction_of_members(type_, handle)
  }
  if construction.factory_method is None && type_.is_abstract() {
    raise SaveFailure(
      "\{type_.name} is abstract, so that only a factory method can create its objects",
    )
  }
  if is_extension && construction.factory_method is None {
    self.start_positional(subject, construction, has_default)
  } else if has_default {
    self.describe_state(subject, None)
  } else {
    self.describe_arguments(subject, construction, [])
  }
}

///|
/// The construction that the instance descriptor gives.
fn GraphWalk::described_construction(
  self : GraphWalk,
  type_ : @schema.XamlType,
  handle : @nodes.XamlObject,
  describe : @schema.InstanceDescriber,
) -> Construction raise SaveFailure {
  let descriptor = describe(handle) catch {
    error =>
      raise save_failure(
        "the instance descriptor of \{type_.name} failed",
        error,
      )
  }
  let selected = self.types.context.descriptor_constructor(type_, descriptor) catch {
    error => raise SaveFailure(error.message())
  }
  if descriptor.factory_method is Some((owner, name)) &&
    owner.arity() > 0 &&
    owner != type_.name {
    raise SaveFailure(
      "the instance descriptor of \{type_.name} gives the factory method \{name} of \{owner}, but x:FactoryMethod cannot name a method of another generic type",
    )
  }
  {
    parameters: selected.parameters,
    arguments: descriptor.arguments,
    factory_method: descriptor.factory_method,
    is_complete: descriptor.complete,
  }
}

///|
/// The first constructor with a parameter for each constructor-argument member, read-only ones too, and the values of
/// these members (System.Xaml `GetConstructorInfo`). The other members are written as usual.
fn GraphWalk::construction_of_members(
  self : GraphWalk,
  type_ : @schema.XamlType,
  handle : @nodes.XamlObject,
) -> Construction raise SaveFailure {
  let members = type_
    .members()
    .filter(definition => {
      definition.constructor_argument is Some(_) &&
      definition.getter() is Some(_)
    })
    .collect()
  if members.is_empty() {
    raise SaveFailure(
      "\{type_.name} has no default constructor or instance descriptor",
    )
  }
  for candidate in type_.constructors_of_arity(members.length()) {
    let used = candidate.parameters
      .iter()
      .filter_map(parameter => {
        members.iter().find_first(m => self.is_argument_for(m, parameter))
      })
      .collect()
    if used.length() == members.length() {
      let arguments = []
      for definition in used {
        arguments.push(
          match self.value_to_write(handle, definition, None) {
            Some(value) => value
            // The constructor needs a value for a member that is not set.
            None => self.got_value(handle, definition)
          },
        )
      }
      return {
        parameters: candidate.parameters,
        arguments: ReadOnlyArray::from_array(arguments),
        factory_method: None,
        is_complete: false,
      }
    }
  }
  raise SaveFailure(
    "\{type_.name} has no default constructor, and no constructor matches its constructor arguments \{members.map(m => m.name).join(", ")}",
  )
}

///|
/// Whether the value of the member `definition` is the argument for `parameter`, by name and by type.
fn GraphWalk::is_argument_for(
  self : GraphWalk,
  definition : @schema.XamlMember,
  parameter : @schema.XamlParameter,
) -> Bool {
  let name_of = (name : @nodes.XamlTypeName) => {
    self.types.get_type(name).map(type_ => type_.name).unwrap_or(name)
  }
  definition.constructor_argument == Some(parameter.name) &&
  name_of(definition.value_type.unwrap_or(@schema.object_type)) ==
  name_of(parameter.type_name)
}

///|
/// Describe the arguments as objects in `x:Arguments`, then the name of the factory method, and then what the object
/// holds. `positional` has what is already described of the arguments.
fn GraphWalk::describe_arguments(
  self : GraphWalk,
  subject : Subject,
  construction : Construction,
  positional : Array[DescribedChild],
) -> Unit raise SaveFailure {
  self.steps.push(() => {
    if construction.factory_method is Some((owner, name)) {
      let text = if owner == subject.type_.name {
        name
      } else {
        "\{self.declarations.type_text(owner)}.\{name}"
      }
      self.objects[subject.index].members.push(
        DescribedMember::directive(factory_method_directive, [Text(text)]),
      )
    }
    self.describe_state(subject, Some(construction))
  })
  if !construction.arguments.is_empty() {
    let children = []
    self.objects[subject.index].members.push(
      DescribedMember::directive(arguments_directive, children),
    )
    self.describe_argument(construction.arguments, positional, children)
  }
}

///|
/// Describe the next argument that `children` does not have, and then those after it.
fn GraphWalk::describe_argument(
  self : GraphWalk,
  arguments : ReadOnlyArray[@nodes.XamlValue],
  positional : Array[DescribedChild],
  children : Array[DescribedChild],
) -> Unit raise SaveFailure {
  let next = children.length()
  if next == arguments.length() {
    return
  }
  self.steps.push(() => self.describe_argument(arguments, positional, children))
  let child = match positional.get(next) {
    Some(Object(index)) => Object(index)
    _ => Object(self.object_of(arguments[next]))
  }
  children.push(child)
}

///|
/// Describe what an object holds beside its construction: the members that the construction does not use, the items
/// and the attached members. A complete construction needs none of them, unless the type has a name or the object has
/// attached members (System.Xaml `AddRecordMembers`).
fn GraphWalk::describe_state(
  self : GraphWalk,
  subject : Subject,
  construction : Construction?,
) -> Unit raise SaveFailure {
  let { index, handle, type_, } = subject
  if construction is Some({ is_complete: true, .. }) &&
    type_.aliased_member(Name) is None &&
    self.stored_members(Object(handle)).is_empty() {
    return
  }
  let parameters = match construction {
    Some({ parameters, .. }) => parameters
    None => []
  }
  let definitions = type_
    .members()
    .filter(m => !parameters.iter().any(p => self.is_argument_for(m, p)))
    .map(definition => (definition, None))
    .collect()
  self.steps.append([
    () => self.describe_attached(subject),
    () => {
      if is_container(type_) {
        self.describe_contents(index, self.contents_of(type_, Object(handle)))
      }
    },
    () => self.describe_members(subject, definitions, 0),
  ])
}
