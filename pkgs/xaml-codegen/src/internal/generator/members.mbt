// The members of structs and cases (design G3 and G4 of add-xaml-generator).

///|
/// How the codecs add a member.
priv enum MemberKind {
  AddMember
  AddName
  AddList
  AddMap
}

///|
priv struct Member {
  value : Value
  name : String
  kind : MemberKind
  /// The code of the default.
  default : String?
  content : Bool
}

///|
/// What a member is made from: a field of a struct or a value of a case.
priv struct Value {
  /// What problems call it.
  label : String
  /// The name that the member has without an attribute.
  name : String
  ty : @syntax.Type
  loc : @basic.Location
  /// Whether the member is the content without an attribute.
  is_content : Bool
  /// The variable in the code that has the member.
  variable : String
  /// What reads the value from `it` in the code.
  getter : String
  /// What stands before the value in the code that creates the struct or the case.
  target : String
}

///|
/// The members of one element.
priv struct Members {
  found : Array[Member]
  names : Map[String, Unit]
  mut content : Value?
  mut name : Bool
}

///|
fn Members::new() -> Members {
  { found: [], names: Map([]), content: None, name: false, }
}

///|
/// `StoryPoints` for `story_points`.
fn member_name(label : String) -> String {
  let name = StringBuilder()
  let mut starts = true
  for c in label {
    if c == '_' {
      starts = true
    } else {
      name.write_char(if starts { c.to_ascii_uppercase() } else { c })
      starts = false
    }
  }
  name.to_string()
}

///|
/// Add the member for `value`.
fn Generator::add_member(
  self : Generator,
  members : Members,
  value : Value,
  attribute : Attribute?,
) -> Unit {
  let { label, ty, loc, .. } = value
  let problem = message => self.problems.add(loc, "\{label}: \{message}")
  if type_problem(ty) is Some(message) {
    problem(message)
  }
  let name = self.xaml_name(attribute, "member", value.name, loc)
  if members.names.contains(name) {
    problem(
      "there is already a member \{name}. The argument name of #xaml.member gives one of them another name",
    )
  }
  members.names[name] = ()
  let content = self.flag(attribute, "content") || value.is_content
  if content {
    match members.content {
      Some(other) => {
        let reason = if value.is_content || other.is_content {
          ". The only value without a label is always the content"
        } else {
          ""
        }
        problem("\{other.label} is already the content\{reason}")
      }
      None => members.content = Some(value)
    }
  }
  let is_name = self.flag(attribute, "is_name")
  let kind = if is_name {
    if members.name {
      problem("there is already a member with is_name=true")
    }
    if simple_name(ty) != "String" {
      problem("the name of an object is a String")
    }
    if content {
      problem("the name of an object cannot be its content")
    }
    members.name = true
    AddName
  } else {
    match simple_name(ty) {
      "Array" => AddList
      "Map" => AddMap
      _ => AddMember
    }
  }
  let default = match attribute {
    Some({ arguments: { "default": value, .. }, .. }) =>
      match kind {
        AddMember =>
          match default_code(value, ty) {
            Ok(code) => Some(code)
            Err(message) => {
              problem("the default: \{message}")
              None
            }
          }
        AddName => {
          problem("a name has no default, because it is \"\" without one")
          None
        }
        AddList | AddMap => {
          problem(
            "a list or map has no default, because it is empty when it is not given",
          )
          None
        }
      }
    _ => None
  }
  members.found.push({ value, name, kind, default, content, })
}

///|
fn is_container(ty : @syntax.Type) -> Bool {
  simple_name(ty) is ("Array" | "Map")
}

///|
/// Why a member cannot have the type `ty`, as far as the declaration shows it.
fn type_problem(ty : @syntax.Type) -> String? {
  let values = match ty {
    Name(tys~, ..) if is_container(ty) => tys
    _ => @list.List([ty])
  }
  for value in values {
    if is_container(value) {
      return Some(
        "a list or map cannot have others in it, because XAML needs a name for each of them. Describe a struct with the inner one",
      )
    }
    guard optional_of(value) is Some(inner) else { continue }
    if is_container(inner) {
      return Some(
        "a list or map cannot be optional, because it is empty when it is not given",
      )
    }
    if optional_of(inner) is Some(_) {
      return Some(
        "an optional value cannot be optional again, because XAML has one null",
      )
    }
  }
  None
}
