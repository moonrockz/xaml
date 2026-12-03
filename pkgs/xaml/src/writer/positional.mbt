///|
/// Replace the positional parameters of `object`, which an element cannot have, by the members that they
/// set (System.Xaml `XamlXmlWriter.ExpandPositionalParametersIntoProperties`).
fn expand_positional(object : ObjectNode) -> Unit raise Unwritable {
  guard object.members.search_by(is_positional) is Some(index) else { return }
  let positional = object.members[index]
  let name = object.type_.name.name
  let no_constructor = Unwritable(
    positional.start,
    "no constructor of \{name} matches the positional parameters",
  )
  guard object.type_.definition is Some(definition) else {
    raise no_constructor
  }
  if definition.default_constructor() is None {
    raise Unwritable(
      positional.start,
      "\{name} has no zero-argument constructor, so its positional parameters cannot be written as members",
    )
  }
  guard definition.positional_signature(positional.values.length())
    is Some(signature) else {
    raise no_constructor
  }
  let with_argument = definition
    .members()
    .filter(m => m.constructor_argument is Some(argument) && argument != "")
    .collect()
  if with_argument.length() != signature.arity() {
    raise no_constructor
  }
  let expanded = []
  for place, parameter in signature.parameters {
    guard with_argument
      .iter()
      .find_first(m => {
        m.constructor_argument == Some(parameter.name) &&
        m.value_type == Some(parameter.type_name)
      })
      is Some(target) else {
      raise no_constructor
    }
    if target.setter() is None {
      raise Unwritable(
        positional.start,
        "\{target.name} is read-only, so the positional parameters of \{name} cannot be written as members",
      )
    }
    let target = @syntax.known_member(target)
    if object.members.iter().find_first(m => m.target.name == target.name)
      is Some(other) {
      raise Unwritable(
        other.start,
        "\{other.target.label()} is also set by a positional parameter",
      )
    }
    expanded.push({
      start: positional.start,
      end: positional.end,
      target,
      values: [positional.values[place]],
    })
  }
  ignore(object.members.remove(index))
  for place, m in expanded {
    object.members.insert(index + place, m)
  }
}
