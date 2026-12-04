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
  let { label, name, kind, default, content, } = self
  let function = match kind {
    AddMember => "add_member"
    AddName => "add_name"
    AddList => "add_list"
    AddMap => "add_map"
  }
  let arguments = ["\"\{name}\"", "it => it.\{label}"]
  if default is Some(default) {
    arguments.push("default=\{default}")
  }
  if content {
    arguments.push("content=true")
  }
  call("let m_\{label} = object.\{function}", arguments, indent)
}

///|
/// The codec of a struct.
fn struct_code(type_name : String, members : Array[Member]) -> String {
  if members.is_empty() {
    return "  xaml_key_\{type_name}.object(_ => _ => \{type_name}::{})\n"
  }
  let added = members.map(m => m.code("    ")).join("")
  let fields = members
    .map(m => "      \{m.label}: members.get(m_\{m.label}),\n")
    .join("")
  "  xaml_key_\{type_name}.object(object => {\n\{added}    members => \{type_name}::{\n\{fields}    }\n  })\n"
}
