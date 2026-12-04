// What the code looks like (design G6 of add-xaml-generator). It is broken into lines as `moon fmt` does it for the usual lengths.

///|
/// A call on one line, or with one line for each argument when that is too long.
fn call(head : String, arguments : Array[String], indent : String) -> String {
  let line = "\{indent}\{head}(\{arguments.join(", ")})"
  if line.length() <= 80 {
    return "\{line}\n"
  }
  let lines = arguments.map(argument => "\{indent}  \{argument},\n").join("")
  "\{indent}\{head}(\n\{lines}\{indent})\n"
}

///|
/// The top-level `let` with the key `name` for values of `type_name`.
fn key_code(
  name : String,
  type_name : String,
  namespace_ : String,
  xaml_name : String,
) -> String {
  let head = "let \{name} : @xaml.XamlKey[\{type_name}] = @xaml.XamlKey::new("
  let arguments = "\{namespace_}, \"\{xaml_name}\""
  let line = "\{head}\{arguments})"
  let code = if line.length() <= 80 {
    line
  } else {
    "\{head}\n  \{arguments},\n)"
  }
  "///|\n\{code}\n"
}

///|
/// The implementation for a type, with the expression `codec`.
fn impl_code(decl : @syntax.TypeDecl, codec : String) -> String {
  let visibility = if decl.type_vis is Priv(_) { "" } else { "pub " }
  "///|\n\{visibility}impl @xaml.Xaml for \{decl.tycon} with fn xaml_codec() {\n\{codec}}\n"
}

///|
/// The statement that adds a member.
fn Member::code(self : Member, indent : String) -> String {
  let { value, name, kind, default, content, } = self
  let function = match kind {
    AddMember => "add_member"
    AddName => "add_name"
    AddList => "add_list"
    AddMap => "add_map"
  }
  let arguments = ["\"\{name}\"", "it => \{value.getter}"]
  if default is Some(default) {
    arguments.push("default=\{default}")
  }
  if content {
    arguments.push("content=true")
  }
  call("let \{value.variable} = object.\{function}", arguments, indent)
}

///|
/// What gives the value of a member when a struct or a case is created.
fn Member::argument(self : Member) -> String {
  "\{self.value.target}members.get(\{self.value.variable})"
}

///|
/// The codec of a struct.
fn struct_code(
  key : String,
  type_name : String,
  members : Array[Member],
) -> String {
  if members.is_empty() {
    return "  \{key}.object(_ => _ => \{type_name}::{})\n"
  }
  let added = members.map(m => m.code("    ")).join("")
  let fields = members.map(m => "      \{m.argument()},\n").join("")
  "  \{key}.object(object => {\n\{added}    members => \{type_name}::{\n\{fields}    }\n  })\n"
}

///|
/// The codec of an enum, from the statements that add the cases.
fn choice_code(cases : Array[String]) -> String {
  "  @xaml.XamlCodec::choice(cases => {\n\{cases.join("")}  })\n"
}

///|
/// The statement that adds an inline case. `constructor_` is its name with the one of its type.
fn inline_code(constructor_ : String) -> String {
  let unwrap = unwrap_code("\{constructor_}(x)", "x", "    ")
  "    cases.add_case(it => \{constructor_}(it), it => \{unwrap})\n"
}

///|
/// The statement that adds a case as an element with the key `key`.
fn case_code(
  key : String,
  constructor_ : String,
  case_ : Case,
  members : Array[Member],
) -> String {
  guard !members.is_empty() else {
    return call(
      "cases.add_constant",
      [key, constructor_, "it => it is \{constructor_}"],
      "    ",
    )
  }
  let labels = case_.values.filter_map(value => value.label)
  let is_labelled = labels.length() == case_.values.length()
  let patterns = []
  let names = []
  for i, value in case_.values {
    match value.label {
      Some({ name, .. }) if is_labelled => {
        patterns.push("\{name}~")
        names.push(name)
      }
      // A label could be the name of a value without one.
      label => {
        let name = if case_.values.length() == 1 { "x" } else { "x\{i + 1}" }
        patterns.push(
          match label {
            Some(label) => "\{label.name}=\{name}"
            None => name
          },
        )
        names.push(name)
      }
    }
  }
  let values = if names is [name] { name } else { "(\{names.join(", ")})" }
  let pattern = "\{constructor_}(\{patterns.join(", ")})"
  let line = "      it => if it is \{pattern} { Option::Some(\{values}) } else { Option::None },\n"
  let unwrap = if line.length() <= 81 {
    line
  } else {
    let pattern = call(constructor_, patterns, "          ").trim().to_owned()
    "      it => \{unwrap_code(pattern, values, "      ")},\n"
  }
  let added = members.map(member_ => member_.code("        ")).join("")
  let created = call(
    "members => \{constructor_}",
    members.map(member_ => member_.argument()),
    "        ",
  )
  "    cases.add_object(\n      \{key},\n\{unwrap}      object => {\n\{added}\{created}      },\n    )\n"
}

///|
/// The body of the function that gives the values of one case.
fn unwrap_code(pattern : String, values : String, indent : String) -> String {
  "{\n\{indent}  if it is \{pattern} {\n\{indent}    Option::Some(\{values})\n\{indent}  } else {\n\{indent}    Option::None\n\{indent}  }\n\{indent}}"
}
