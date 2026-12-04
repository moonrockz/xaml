// Random sources: correct ones give code without syntax errors, and broken ones give code or problems.

///|
/// The next number from 0 to `limit - 1`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 8) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] pick(state : Ref[UInt32], values : Array[T]) -> T {
  values[random(state, values.length())]
}

///|
/// A type with the arguments that an attribute can have for it.
let random_types : Array[(String, Array[String])] = [
  ("Int", ["default=\"5\"", "default=limit", "content=true"]),
  ("Int64?", ["default=Some(\"-5\")", "default=None"]),
  ("Double", ["default=\"1.5\"", "default=\"2\""]),
  ("Char", ["default=\"'\"", "default=\"\\n\""]),
  ("String", ["default=\"a \\\"b\\\" {c}\"", "is_name=true", "content=true"]),
  ("Bool", ["default=true"]),
  ("Priority", ["default=Low", "default=@tasks.High"]),
  ("Task?", ["content=true", "default=Some(first)"]),
  ("@other.Point", ["default=@other.origin"]),
  ("Array[Task]", ["content=true"]),
  ("Map[String, Int?]", ["content=true"]),
]

///|
/// The names that fields get, with a number after most of them.
let random_labels : Array[String] = [
  "t", "m", "it", "key", "object", "members", "story_points", "dueDate", "_x", "xaml",
  "self", "a__b",
]

///|
/// The attribute and the type of a field or a value. `content` and `is_name` are still free in an element when they are true.
fn random_member(
  state : Ref[UInt32],
  free : Map[String, Bool],
) -> (Array[String], String) {
  let (ty, arguments) = pick(state, random_types)
  let chosen = []
  if random(state, 2) == 0 {
    let argument = pick(state, arguments)
    let once = argument.split("=").head().unwrap().to_owned()
    if once == "default" || free.get_or_default(once, true) {
      free[once] = false
      chosen.push(argument)
    }
  }
  (chosen, ty)
}

///|
/// A struct, and the labels of its fields.
fn random_struct(state : Ref[UInt32], index : Int32) -> (String, Array[String]) {
  let text = StringBuilder()
  let name = if random(state, 3) == 0 { ", name=\"N\{index}\"" } else { "" }
  let visibility = pick(state, ["", "pub ", "pub(all) ", "priv "])
  text.write_string(
    "/// A comment with #xaml.nothing.\n#xaml.type(namespace=\{pick(state, ["\"urn:tasks\"", "TASKS"])}\{name})\n\{visibility}struct T\{index} {\n",
  )
  let labels = []
  let free = Map([])
  for i in 0..<random(state, 8) {
    let label = "\{pick(state, random_labels)}_\{i}"
    labels.push(label)
    let (arguments, ty) = random_member(state, free)
    if random(state, 4) == 0 {
      arguments.push("name=\"Member\{i}\"")
    }
    if !arguments.is_empty() {
      text.write_string("  #xaml.member(\{arguments.join(", ")})\n")
    }
    text.write_string("  \{pick(state, ["", "mut "])}\{label} : \{ty}\n")
  }
  text.write_string("}\n\n")
  (text.to_string(), labels)
}

///|
/// An enum, and how often the code has each case: when it creates it and when it looks for it, or once in an enumeration.
fn random_enum(
  state : Ref[UInt32],
  index : Int32,
) -> (String, Array[(String, Int32)]) {
  let text = StringBuilder()
  text.write_string(
    "#xaml.type(namespace=TASKS)\n\{pick(state, ["", "pub(all) ", "priv "])}enum E\{index} {\n",
  )
  let has_values = random(state, 4) > 0
  let names = []
  for i in 0..<=random(state, 5) {
    let name = "C\{index}_\{i}"
    names.push("E\{index}::\{name}")
    // The first case decides what the enum is.
    let count = if has_values { random(state, 4) + (1 - i).max(0) } else { 0 }
    if count == 1 && random(state, 2) == 0 {
      text.write_string("  #xaml.case(inline=true)\n  \{name}(Inline\{i})\n")
      continue
    }
    if random(state, 4) == 0 {
      text.write_string("  #xaml.case(name=\"N\{index}_\{i}\")\n")
    }
    let labelled = Array::makei(count, _ => random(state, 2) == 0)
    let free = Map([])
    if labelled.iter().filter(is_labelled => !is_labelled).count() == 1 {
      free["content"] = false
    }
    let values = []
    for j, is_labelled in labelled {
      if is_labelled {
        let label = "\{pick(state, random_labels)}_\{j}"
        let (arguments, ty) = random_member(state, free)
        if !arguments.is_empty() {
          text.write_string(
            "  #xaml.member(of=\{label}, \{arguments.join(", ")})\n",
          )
        }
        values.push("\{label}~ : \{ty}")
      } else {
        values.push(pick(state, random_types).0)
      }
    }
    let values = if values.is_empty() { "" } else { "(\{values.join(", ")})" }
    text.write_string("  \{name}\{values}\n")
  }
  text.write_string("}\n\n")
  let times = if has_values { 2 } else { 1 }
  (text.to_string(), names.map(name => (name, times)))
}

///|
/// A file with a few declarations, and how often the code has the text for each member or case.
fn random_source(state : Ref[UInt32]) -> (String, Array[(String, Int32)]) {
  let text = StringBuilder()
  text.write_string("const TASKS : String = \"urn:tasks\"\n\n")
  let counts = Map([])
  for i in 0..<random(state, 5) {
    let (declaration, labels) = random_struct(state, i)
    text.write_string(declaration)
    for label in labels {
      let getter = "it => it.\{label}"
      counts[getter] = counts.get_or_default(getter, 0) + 1
    }
    if random(state, 2) == 0 {
      let (declaration, cases) = random_enum(state, i)
      text.write_string(declaration)
      for entry in cases {
        counts[entry.0] = entry.1
      }
    }
  }
  (text.to_string(), counts.to_array())
}

///|
/// How often `part` is in `text` with no letter, digit or underscore after it.
fn count_of(text : String, part : String) -> Int32 {
  let mut count = 0
  for rest in text.split(part).drop(1) {
    if !(rest.get_char(0) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '_')) {
      count += 1
    }
  }
  count
}

///|
test "random sources" {
  for seed in 1U..<200 {
    let (text, counts) = random_source(Ref(seed))
    let code = code_of(text)
    let (_, reports) = @parser.parse_string(code)
    assert_true(reports.is_empty(), msg="seed \{seed}: \{text}\{code}")
    for entry in counts {
      let (part, times) = entry
      assert_eq(
        count_of(code, part),
        times,
        msg="seed \{seed}: \{part} in \{code}",
      )
    }
    assert_eq(code_of(text.replace_all(old="\n", new="\r\n")), code)
  }
}

///|
test "random mistakes" {
  let pieces = [
    "\"", "(", ")", "[", "{", "}", "#xaml.", "#xaml.type", "#xaml.member(", "=",
    ",", "\n", "\\", "\\{", "'", ":", "?", "Array[", "Some(", "enum ", "struct ",
    "//", "😀", "\u{0}", "\r", "default=", "content=true", " ", "#xaml.case(inline=true)\n",
    "of=",
  ]
  let mut codes = 0
  let mut problems = 0
  for seed in 1U..<1000 {
    let state = Ref(seed)
    let (text, _) = random_source(state)
    let chars = text.iter().to_array()
    for _ in 0..<=random(state, 3) {
      let at = random(state, chars.length() + 1)
      if random(state, 2) == 0 {
        let end = @cmp.minimum(at + random(state, 8), chars.length())
        for _ in at..<end {
          ignore(chars.remove(at))
        }
      } else {
        for c in pick(state, pieces).iter().to_array().rev() {
          chars.insert(at, c)
        }
      }
    }
    let text = String::from_array(chars)
    match @generator.generate([("a.mbt", text)]) {
      Ok(code) => {
        codes += 1
        let (_, reports) = @parser.parse_string(code)
        assert_true(reports.is_empty(), msg="seed \{seed}: \{text}\{code}")
      }
      Err(found) => {
        problems += 1
        assert_true(!found.is_empty())
        assert_true(found.iter().all(line => line.has_prefix("a.mbt:")))
      }
    }
  }
  assert_true(codes > 100)
  assert_true(problems > 100)
}
