///|
/// What .NET `new Uri(text, UriKind.RelativeOrAbsolute)` makes of a text.
#derive(Eq, Debug)
enum UriResult {
  Absolute
  Relative
  Rejected
}

///|
fn UriResult::name(self : UriResult) -> String {
  match self {
    Absolute => "absolute"
    Relative => "relative"
    Rejected => "rejected"
  }
}

///|
/// `text` with code units outside printable ASCII written as `\u{XXXX}`, cut to 80 units.
fn escaped(text : String) -> String {
  let buffer = StringBuilder()
  for i in 0..<text.length() {
    if i == 80 {
      buffer.write_string("...")
      break
    }
    let unit = text.at(i).to_int()
    if unit < 0x20 || unit >= 0x7F {
      buffer.write_string("\\u{" + unit.to_string(radix=16) + "}")
    } else {
      buffer.write_char(unit.unsafe_to_char())
    }
  }
  buffer.to_string()
}

///|
/// A string of UTF-16 code units, for inputs with lone surrogates.
fn units(codes : Array[Int32]) -> String {
  let buffer = StringBuilder()
  for code in codes {
    buffer.write_char(code.unsafe_to_char())
  }
  buffer.to_string()
}

///|
/// The corpus inputs that are read differently from .NET, each an instance of an input class that
/// deliberate difference 21 of the design records: a non-ASCII code unit that is not a letter, but
/// outside the blocks that the letter approximation excludes, in a host name checked as a UNC name.
fn known_uri_difference(text : String) -> Bool {
  text == "http://" + "\u{0660}".repeat(70) + "/"
}

///|
/// What `XamlUri::parse` makes of `text`.
fn uri_result(text : String) -> UriResult {
  try @schema.XamlUri::parse(text) catch {
    _ => Rejected
  } noraise {
    uri => if uri.is_absolute() { Absolute } else { Relative }
  }
}

///|
test "the x:Uri corpus agrees with .NET" {
  let disagreements = []
  for entry in uri_corpus() {
    let (text, expected) = entry
    let actual = uri_result(text)
    if known_uri_difference(text) {
      // The difference stays recorded only while it exists.
      assert_true(actual != expected, msg=escaped(text))
    } else if actual != expected {
      disagreements.push(
        "\{escaped(text)}: .NET \{expected.name()}, here \{actual.name()}",
      )
    }
  }
  assert_eq(disagreements, [])
}

///|
test "an unescaped space in a relative path" {
  let uri = @schema.XamlUri::parse("images/my photo.png")
  assert_eq(uri.text(), "images/my photo.png")
  assert_false(uri.is_absolute())
  assert_eq(uri.to_string(), "images/my photo.png")
}

///|
test "an invalid URI names x:Uri and the text" {
  let message = try @schema.XamlUri::parse("http://[bad") |> ignore catch {
    ValueError(message) => message
  } noraise {
    _ => fail("expected an error")
  }
  assert_true(message.contains("x:Uri"))
  assert_true(message.contains("\"http://[bad\""))
}

///|
test "x:Uri values keep their text and compare by it" {
  let a = @schema.uri_value(@schema.XamlUri::parse(" http://x "))
  let b = @schema.uri_value(@schema.XamlUri::parse(" http://x "))
  let c = @schema.uri_value(@schema.XamlUri::parse("http://x"))
  assert_true(a == b)
  assert_false(a == c)
  guard a is Object(handle) else { fail("expected a handle") }
  assert_eq(handle.type_name(), @schema.uri_type)
  assert_eq(@schema.as_uri(a).map(u => u.text()), Some(" http://x "))
  assert_eq(@schema.as_uri(String(" http://x ")), None)
}
