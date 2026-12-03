///|
/// A pseudo-random number below `limit`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 16) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] pick(state : Ref[UInt32], items : Array[T]) -> T {
  items[random(state, items.length())]
}

///|
/// Pieces of which paths with and without errors are made.
let pieces : Array[String] = [
  ".",
  ".",
  "/",
  "[",
  "]",
  "[",
  "]",
  "(",
  ")",
  "(",
  ")",
  "^",
  ",",
  " ",
  "\u{A0}",
  "#",
  ":",
  "A",
  "b",
  "0",
  "1",
  "-",
  "😀",
  "Grid.Row",
  "(Grid.Row)",
  "(local:Grid.Row)",
  "(Control.FontSize)",
  "sys:Int32",
  "(sys:Int32)",
  "(sys:String)",
  "(Kind)",
  "(ui:Kind)",
  "()",
  "[0]",
  "^ ",
  // Halves of a surrogate pair.
  String::from_array([(0xD800).unsafe_to_char()]),
  String::from_array([(0xDC00).unsafe_to_char()]),
]

///|
test "any text is a path that prints and parses, or a diagnostic inside the text" {
  let ui = Ui::new()
  let mut accepted = 0
  for seed in 0U..<30000U {
    let state = Ref(seed)
    let out = StringBuilder()
    for _ in 0..<(random(state, 9) + 1) {
      out.write_string(pick(state, pieces))
    }
    let text = out.to_string()
    ignore(ui.round_trip(text)) catch {
      @path.PathParseError(start~, end~, ..) => {
        if start < 0 || start > end || end > text.length() {
          fail("\{@debug.to_string(text)} has an error at [\{start}, \{end})")
        }
        continue
      }
      error => raise error
    }
    accepted += 1
  }
  assert_true(accepted > 5000)
}

///|
/// Text in which the parser could find something.
fn random_text(state : Ref[UInt32]) -> String {
  let out = StringBuilder()
  for _ in 0..<random(state, 6) {
    out.write_string(
      pick(state, [
        "a", "Z", "0", " ", " ", "^", ",", "[", "]", "(", ")", ".", "/", "#", "é",
        "😀",
      ]),
    )
  }
  out.to_string()
}

///|
/// `text` with a `^` before each character that needs it, and before some others.
fn escape(state : Ref[UInt32], text : String) -> String {
  let out = StringBuilder()
  for character in text {
    if !(character is ('a' | 'Z' | '0' | '.' | 'é')) || random(state, 4) == 0 {
      out.write_char('^')
    }
    out.write_char(character)
  }
  out.to_string()
}

///|
/// The text of a path and what it has to be, as `describe` gives it.
fn random_path(state : Ref[UInt32]) -> (String, String) {
  let out = StringBuilder()
  let expected = []
  let space = () => if random(state, 4) == 0 { " " } else { "" }
  for i in 0..<(random(state, 5) + 1) {
    let kind = random(state, 6)
    if kind < 4 && (i > 0 || random(state, 4) == 0) {
      out.write_string("\{space()}.\{space()}")
    }
    match kind {
      0 | 1 => {
        let name = pick(state, ["Child", "Width", "a b", "A(B.C)", "x:y"])
        out.write_string(name)
        expected.push(@debug.to_string(name))
      }
      2 => {
        let name = pick(state, [
          "Child", "", " ", " a", "A[B]", "#v", "(x)", "a)(b",
        ])
        out.write_string("(\{name})")
        expected.push(@debug.to_string(name))
      }
      3 => {
        let (text, found) = pick(state, [
          ("Grid.Row", "<Grid.Row>"),
          ("local:Grid .Row", "<Grid.Row>"),
          ("Button.FontSize ", "<TextElement.FontSize>"),
        ])
        out.write_string("(\{text})")
        expected.push(found)
      }
      _ => {
        let texts = []
        let found = []
        for _ in 0..<(random(state, 3) + 1) {
          let value = random_text(state)
          match random(state, 4) {
            0 => {
              let trimmed = value.trim(chars=" ").to_owned()
              texts.push("(sys:String)^ \{escape(state, value)}")
              found.push(
                "String \{@debug.to_string(trimmed)} = \{@debug.to_string(trimmed)}",
              )
            }
            1 => {
              let number = random(state, 100)
              texts.push(
                "(\{pick(state, ["a", "b"])}:Int32)\{number}\{space()}",
              )
              found.push("Int32 \"\{number}\" = \{number}")
            }
            _ => {
              texts.push("\{space()}\{escape(state, value)}")
              found.push(@debug.to_string(value))
            }
          }
        }
        let text = texts.join(",")
        out.write_string("[\{if text.is_empty() { " " } else { text }}]")
        expected.push("[\{found.join(", ")}]")
      }
    }
  }
  (out.to_string(), expected.join(" "))
}

///|
test "generated paths have the segments of which they were made, also when they are printed" {
  let ui = Ui::new()
  for seed in 0U..<5000U {
    let (text, expected) = random_path(Ref(seed))
    let found = ui.read(text)
    if found != expected {
      fail("\{@debug.to_string(text)} gives \{found} instead of \{expected}")
    }
    ignore(ui.round_trip(text))
  }
}
