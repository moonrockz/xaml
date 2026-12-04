// The attributes `#xaml.type`, `#xaml.case` and `#xaml.member` (design G3 of add-xaml-generator).

///|
/// The attributes that there are, with their arguments and what they are for.
let known_attributes : Map[String, (Array[String], String)] = {
  "type": (["namespace", "name"], "a struct or an enum"),
  "case": (["name", "inline"], "a case of an enum with #xaml.type"),
  "member": (
    ["name", "default", "content", "is_name"],
    "a field of a struct or a case of an enum with #xaml.type",
  ),
}

///|
/// The arguments of `#xaml.member` on a case, which needs the label of the value.
let case_member_arguments : Array[String] = [
  "of", "name", "default", "content", "is_name",
]

///|
priv struct Attribute {
  loc : @basic.Location
  name : String
  arguments : Map[String, @attribute.Expr]
}

///|
/// `a, b and c`.
fn enumerate(words : Array[String]) -> String {
  guard words is [.. rest, last] && !rest.is_empty() else {
    return words.join("")
  }
  "\{rest.to_owned().join(", ")} and \{last}"
}

///|
/// The name of an attribute that starts with `#xaml.`.
fn attribute_name(attribute : @attribute.Attribute) -> String? {
  guard attribute.raw is [.. "#xaml.", .. rest] else { return None }
  let end = rest
    .iter()
    .take_while(c => c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_')
    .count()
  Some(rest[:end].to_owned())
}

///|
/// The `#xaml` attribute `name` in the attributes of one declaration. Any other one in them stays for `Generator::refuse_others`.
fn Generator::attribute(
  self : Generator,
  attributes : @list.List[@attribute.Attribute],
  name : String,
) -> Attribute? {
  let (known, _) = known_attributes.get_or_default(name, ([], ""))
  let found = self.attributes(attributes, name, known)
  for i in 1..<found.length() {
    self.problems.add(found[i].loc, "a second #xaml.\{name}")
  }
  found.get(0)
}

///|
/// All attributes `#xaml.name` of one declaration, with the arguments `known`.
fn Generator::attributes(
  self : Generator,
  attributes : @list.List[@attribute.Attribute],
  name : String,
  known : Array[String],
) -> Array[Attribute] {
  let found = []
  for attribute in attributes {
    guard attribute_name(attribute) == Some(name) else { continue }
    self.used.insert(attribute.loc.start.cnum)
    found.push(self.read_attribute(attribute, name, known))
  }
  found
}

///|
fn Generator::read_attribute(
  self : Generator,
  attribute : @attribute.Attribute,
  name : String,
  known : Array[String],
) -> Attribute {
  let { loc, .. } = attribute
  let arguments = Map([])
  let problem = message => self.problems.add(loc, "#xaml.\{name}: \{message}")
  match attribute.parsed {
    _ if has_more(attribute.raw) => problem("there is more after the arguments")
    Some(Ident(_)) => ()
    Some(Apply(_, properties)) =>
      for property in properties {
        match property {
          Labeled(key, value) =>
            if !known.contains(key) {
              problem("there is no argument \{key}, only \{enumerate(known)}")
            } else if arguments.contains(key) {
              problem("a second \{key}")
            } else {
              arguments[key] = value
            }
          Expr(_) => problem("an argument has a name, such as \{known[0]}=...")
        }
      }
    _ =>
      problem(
        "the arguments cannot be read. A value is a text, true, false, or a name. A number needs quotes, such as \"5\"",
      )
  }
  { loc, name, arguments, }
}

///|
/// Whether the line has something after the arguments, which the parser leaves out.
fn has_more(line : String) -> Bool {
  let tokens = tokens_of(line[1:].to_owned())
  let mut depth = 0
  for i, token in tokens {
    match token {
      LPAREN => depth += 1
      RPAREN => {
        depth -= 1
        if depth == 0 {
          return i < tokens.length() - 1
        }
      }
      _ => ()
    }
  }
  false
}

///|
/// Report the `#xaml` attributes of an input that no description has used, wherever they are.
fn Generator::refuse_others(
  self : Generator,
  name : String,
  text : String,
) -> Unit {
  let { tokens, .. } = @lexer.tokens_from_string(text, name~, comment=false)
  for token in tokens {
    guard token is (ATTRIBUTE(("xaml", Some(name), _)), start, end) &&
      !self.used.contains(start.cnum) else {
      continue
    }
    let message = match known_attributes.get(name) {
      Some((_, place)) => "#xaml.\{name} is for \{place}"
      None => {
        let names = known_attributes.keys().map(name => "#xaml.\{name}")
        "there is no #xaml.\{name}, only \{enumerate(names.collect())}"
      }
    }
    self.problems.add({ start, end, }, message)
  }
}

///|
fn Generator::argument_problem(
  self : Generator,
  attribute : Attribute,
  argument : String,
  message : String,
) -> Unit {
  self.problems.add(
    attribute.loc,
    "#xaml.\{attribute.name}: \{argument} \{message}",
  )
}

///|
/// Whether the argument is `true`. It is `false` when it is not there.
fn Generator::flag(
  self : Generator,
  attribute : Attribute?,
  argument : String,
) -> Bool {
  guard attribute is Some(attribute) &&
    attribute.arguments.get(argument) is Some(value) else {
    return false
  }
  guard value is Bool(value) else {
    self.argument_problem(attribute, argument, "is true or false")
    return false
  }
  value
}

///|
/// The argument `name` of the attribute `#xaml.kind`, or `usual` when it is not there. It is the name of what is at `loc`.
fn Generator::xaml_name(
  self : Generator,
  attribute : Attribute?,
  kind : String,
  usual : String,
  loc : @basic.Location,
) -> String {
  if attribute is Some(attribute) &&
    attribute.arguments.get("name") is Some(value) {
    match value {
      String(name) if is_xaml_name(name) => return name
      String(name) =>
        self.argument_problem(
          attribute,
          "name",
          "\"\{name}\" is not a XAML name, which has letters, digits and underscores",
        )
      _ => self.argument_problem(attribute, "name", "is a text")
    }
  } else if !is_xaml_name(usual) {
    self.problems.add(
      loc,
      "\"\{usual}\" is not a XAML name. Give it another one with #xaml.\{kind}(name=...)",
    )
  }
  usual
}

///|
/// Whether `name` is a name of a XAML type or member: letters, digits and underscores, without a digit at the start. MoonBit checks
/// most letters other than these of ASCII, because the usual names are from its identifiers.
fn is_xaml_name(name : String) -> Bool {
  guard name.get_char(0) is Some(first) && !first.is_ascii_digit() else {
    return false
  }
  name
  .iter()
  .all(c => {
    c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_' || c > '\u{BF}'
  })
}

///|
/// The name of a constant or a value, as code.
fn path(id : @attribute.Id) -> String {
  match id.qual {
    Some(package_) => "@\{package_}.\{id.name}"
    None => id.name
  }
}
