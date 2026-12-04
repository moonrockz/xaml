// Enums (design G10 and G11 of add-xaml-generator).

///|
/// A case with its attributes.
priv struct Case {
  name : String
  loc : @basic.Location
  values : Array[@syntax.ConstrParam]
  attribute : Attribute?
  is_inline : Bool
  /// The attributes `#xaml.member` by the labels of the values that they are for.
  members : Map[String, Attribute]
}

///|
/// Read the attributes of a case.
fn Generator::case_(self : Generator, decl : @syntax.ConstrDecl) -> Case {
  let values = match decl.args {
    Some(values) => values.to_array()
    None => []
  }
  let labels = values.filter_map(value => value.label.map(label => label.name))
  let members = Map([])
  for attribute in self.attributes(decl.attrs, "member", case_member_arguments) {
    match attribute.arguments.get("of") {
      Some(Ident({ qual: None, name: label, })) =>
        if !labels.contains(label) {
          self.argument_problem(
            attribute,
            "of",
            "is \{label}, but \{decl.name.name} has no value with this label",
          )
        } else if members.contains(label) {
          self.problems.add(attribute.loc, "a second #xaml.member for \{label}")
        } else {
          members[label] = attribute
        }
      Some(_) =>
        self.argument_problem(attribute, "of", "is the label of a value")
      None =>
        self.argument_problem(
          attribute, "of", "is missing. On a case it is the label of the value that the attribute is for",
        )
    }
  }
  let attribute = self.attribute(decl.attrs, "case")
  {
    name: decl.name.name,
    loc: decl.name.loc,
    values,
    attribute,
    is_inline: self.flag(attribute, "inline"),
    members,
  }
}

///|
fn Generator::describe_enum(
  self : Generator,
  decl : @syntax.TypeDecl,
  cases : Array[Case],
  attribute : Attribute,
) -> Unit {
  if cases.is_empty() {
    self.problems.add(
      decl.tycon_loc,
      "\{decl.tycon}: an enum without cases has no values",
    )
  } else if cases.iter().all(case_ => case_.values.is_empty()) {
    self.describe_enumeration(decl, cases, attribute)
  } else {
    self.describe_choice(decl, cases, attribute)
  }
}

///|
/// An enum in which no case has a value.
fn Generator::describe_enumeration(
  self : Generator,
  decl : @syntax.TypeDecl,
  cases : Array[Case],
  attribute : Attribute,
) -> Unit {
  let names = Map([])
  for case_ in cases {
    if case_.is_inline {
      self.inline_problem(case_)
    }
    let name = self.xaml_name(case_.attribute, "case", case_.name, case_.loc)
    if names.get(name) is Some(other) {
      self.problems.add(
        case_.loc,
        "\{case_.name} has the name \{name}, as \{other}. #xaml.case(name=...) gives it another one",
      )
    } else {
      names[name] = case_.name
    }
  }
  let key = self.type_key(decl, attribute)
  let values = names
    .to_array()
    .map(entry => "    (\"\{entry.0}\", \{decl.tycon}::\{entry.1}),\n")
    .join("")
  self.code.push(impl_code(decl, "  \{key}.enumeration([\n\{values}  ])\n"))
}

///|
/// An enum in which a case has a value.
fn Generator::describe_choice(
  self : Generator,
  decl : @syntax.TypeDecl,
  cases : Array[Case],
  attribute : Attribute,
) -> Unit {
  let type_name = decl.tycon
  if attribute.arguments.contains("name") {
    self.argument_problem(
      attribute, "name", "has no use here, because the elements have the names of the cases. #xaml.case(name=...) gives a case another one",
    )
  }
  let namespace_ = if attribute.arguments.contains("namespace") ||
    !cases.iter().all(case_ => case_.is_inline) {
    self.namespace_(attribute)
  } else {
    ""
  }
  let inline_types = []
  let described = []
  for case_ in cases {
    if case_.is_inline {
      if case_.values is [{ label: None, ty, .. }] {
        self.check_inline(case_, ty, inline_types)
      } else {
        self.inline_problem(case_)
      }
      described.push(inline_code("\{type_name}::\{case_.name}"))
      continue
    }
    let name = self.xaml_name(case_.attribute, "case", case_.name, case_.loc)
    self.add_element(
      namespace_,
      name,
      case_.loc,
      "the case \{type_name}::\{case_.name}",
      "#xaml.case(name=...)",
    )
    let key = "xaml_key_\{type_name}_\{case_.name}"
    self.code.push(key_code(key, type_name, namespace_, name))
    let members = self.case_members(case_)
    described.push(
      case_code(key, "\{type_name}::\{case_.name}", case_, members),
    )
  }
  self.code.push(impl_code(decl, choice_code(described)))
}

///|
fn Generator::inline_problem(self : Generator, case_ : Case) -> Unit {
  self.problems.add(
    case_.loc,
    "\{case_.name}: inline is for a case with one value without a label",
  )
}

///|
/// Look at an inline case with a value of the type `ty`. `types` are those of the inline cases before it.
fn Generator::check_inline(
  self : Generator,
  case_ : Case,
  ty : @syntax.Type,
  types : Array[String],
) -> Unit {
  let problem = message => {
    self.problems.add(case_.loc, "\{case_.name}: \{message}")
  }
  if case_.attribute is Some(attribute) && attribute.arguments.contains("name") {
    self.argument_problem(
      attribute, "name", "has no use with inline, because the element is the one of the value",
    )
  }
  if is_container(ty) || optional_of(ty) is Some(_) {
    problem(
      "an inline value cannot be a list, a map or optional, because it needs an element of its own",
    )
  }
  let name = simple_name(ty)
  if name != "" {
    if types.contains(name) {
      problem(
        "there is already an inline case with a \{name}, so reading cannot tell them apart",
      )
    }
    types.push(name)
  }
}

///|
/// The members of a case that is an element.
fn Generator::case_members(self : Generator, case_ : Case) -> Array[Member] {
  let { values, .. } = case_
  let members = Members::new()
  let unlabelled = values.iter().filter(value => value.label is None).count()
  let mut position = 0
  for i, value in values {
    let getter = if values.length() == 1 { "it" } else { "it.\{i}" }
    match value.label {
      Some({ name: label, .. }) => {
        let attribute = case_.members.get(label)
        self.add_member(
          members,
          {
            label,
            name: member_name(label),
            ty: value.ty,
            loc: attribute.map_or(case_.loc, attribute => attribute.loc),
            is_content: false,
            variable: "m_\{label}",
            getter,
            target: "\{label}=",
          },
          attribute,
        )
      }
      None => {
        position += 1
        let name = if unlabelled == 1 { "Item" } else { "Item\{position}" }
        self.add_member(
          members,
          {
            label: name,
            name,
            ty: value.ty,
            loc: case_.loc,
            is_content: unlabelled == 1,
            variable: "m_\{position}",
            getter,
            target: "",
          },
          None,
        )
      }
    }
  }
  members.found
}
