// Defaults in attributes.

///|
/// The default in the code for a field of the type `ty` with `default=...`, or the problem after its place.
fn default_of(ty : String, default : String) -> String raise {
  let text = "#xaml.type(namespace=\"u\")\nstruct A {\n  #xaml.member(default=\{default})\n  a : \{ty}\n}\n"
  match @generator.generate([("a.mbt", text)]) {
    Ok(code) => {
      let start = code.find("default=").unwrap()
      let rest = code[start + 8:]
      rest[:rest.find(")\n").unwrap()].to_owned()
    }
    Err([problem]) => {
      assert_true(problem.has_prefix("a.mbt:3:3: "), msg=problem)
      problem[11:].to_owned()
    }
    Err(problems) => fail(problems.join("\n"))
  }
}

///|
test "defaults of each kind" {
  let found = []
  for
    entry in [
      ("Bool", "false"),
      ("Priority", "Low"),
      ("Priority", "@tasks.Low"),
      ("String", "\"none\""),
      ("Double", "\"-1.5\""),
      ("Int?", "Some(\"7\")"),
      ("Option[Int]", "Some(\"7\")"),
      ("Bool?", "Some(true)"),
      ("Priority?", "Some(High)"),
      ("Int?", "None"),
      ("Int?", "usual_limit"),
      ("Int64", "usual_limit"),
      ("Int64", "@limits.usual"),
      ("@other.Point", "origin"),
    ] {
    found.push("\{entry.0}: \{default_of(entry.0, entry.1)}")
  }
  inspect(
    found.join("\n"),
    content=(
      #|Bool: false
      #|Priority: Low
      #|Priority: @tasks.Low
      #|String: "none"
      #|Double: -1.5
      #|Int?: Option::Some(7)
      #|Option[Int]: Option::Some(7)
      #|Bool?: Option::Some(true)
      #|Priority?: Option::Some(High)
      #|Int?: Option::None
      #|Int?: usual_limit
      #|Int64: usual_limit
      #|Int64: @limits.usual
      #|@other.Point: origin
    ),
  )
}

///|
test "wrong defaults" {
  let found = []
  for
    entry in [
      ("Point", "\"1,2\""),
      ("@other.Int", "\"1\""),
      ("(Int, Int)", "\"1\""),
      ("UInt", "\"1\""),
      ("Int", "\"many\""),
      ("Int", "Some(\"1\")"),
      ("Int?", "\"1\""),
      ("Int?", "Some(Some(\"1\"))"),
      ("Bool?", "true"),
      ("Int", "[]"),
      ("Int", "max(a, b)"),
      ("Int?", "Some(value=\"1\")"),
    ] {
    found.push("\{entry.0}: \{default_of(entry.0, entry.1)}")
  }
  inspect(
    found.join("\n"),
    content=(
      #|Point: a: the default: only numbers, String and Char have a text as their default. For any other type, name a constant or a value
      #|@other.Int: a: the default: only numbers, String and Char have a text as their default. For any other type, name a constant or a value
      #|(Int, Int): a: the default: only numbers, String and Char have a text as their default. For any other type, name a constant or a value
      #|UInt: a: the default: only numbers, String and Char have a text as their default. For any other type, name a constant or a value
      #|Int: a: the default: "many" is not a number of the type Int
      #|Int: a: the default: it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member
      #|Int?: a: the default: the member is optional, so write Some("1")
      #|Int?: a: the default: it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member
      #|Bool?: a: the default: the member is optional, so write Some(true)
      #|Int: a: the default: it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member
      #|Int: a: the default: it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member
      #|Int?: a: the default: it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member
    ),
  )
}

///|
test "numbers" {
  for
    entry in [
      ("Byte", "0", "255", ["-1", "256"]),
      ("Int16", "-32768", "32767", ["-32769", "32768"]),
      ("Int", "-2147483648", "2147483647", ["-2147483649", "2147483648"]),
      ("Int32", "-2147483648", "2147483647", ["-2147483649", "2147483648"]),
      (
        "Int64",
        "-9223372036854775808",
        "9223372036854775807",
        ["-9223372036854775809", "9223372036854775808"],
      ),
      ("Float", "-3.4e38", "3.4e38", ["-3.5e38", "3.5e38"]),
      ("Double", "-1.7e308", "1.7e308", ["-1.8e308", "1.8e308"]),
    ] {
    let (ty, least, greatest, outside) = entry
    for number in [least, greatest] {
      assert_eq(default_of(ty, "\"\{number}\""), number)
    }
    for number in outside {
      assert_eq(
        default_of(ty, "\"\{number}\""),
        "a: the default: \"\{number}\" does not fit in the type \{ty}",
      )
    }
    for text in ["", "-", "--1", "+1", "1 2", "1 + 1", "a", "0x", "NaN", "1;"] {
      assert_eq(
        default_of(ty, "\"\{text}\""),
        "a: the default: \"\{text}\" is not a number of the type \{ty}",
      )
    }
  }
  for number in ["0xFF", "0b11", "0o17", "1_000", "-0x10"] {
    assert_eq(default_of("Int", "\"\{number}\""), number)
  }
  for number in ["5", "1_000.5", "1.", "0.5e-3"] {
    assert_eq(default_of("Double", "\"\{number}\""), number)
    assert_eq(default_of("Float", "\"\{number}\""), number)
  }
  for text in ["1.5", "5L", "5U"] {
    assert_eq(
      default_of("Int", "\"\{text}\""),
      "a: the default: \"\{text}\" is not a number of the type Int",
    )
  }
  inspect(default_of("Int", "\"- 5\""), content="-5")
  inspect(default_of("Int64", "\"-5L\""), content="-5")
}

///|
test "texts" {
  for
    text in [
      "", "none", "a \\\"b\\\"", "\\\\", "\\n\\t\\u{e9}", "{Binding}", "{}", "'",
      "é😀", "//",
    ] {
    assert_eq(default_of("String", "\"\{text}\""), "\"\{text}\"")
  }
  for
    entry in [
      ("a", "'a'"),
      (" ", "' '"),
      ("é", "'é'"),
      ("\\n", "'\\n'"),
      ("\\\\", "'\\\\'"),
      ("\\u{e9}", "'\\u{e9}'"),
      ("'", "'\\''"),
      ("\\\"", "'\"'"),
      ("{", "'{'"),
      ("\\u{FFFD}", "'\\u{FFFD}'"),
    ] {
    assert_eq(default_of("Char", "\"\{entry.0}\""), entry.1)
  }
  for text in ["", "ab", "a'", "\\n\\n"] {
    assert_eq(
      default_of("Char", "\"\{text}\""),
      "a: the default: \"\{text}\" is not one character",
    )
  }
  for text in ["😀", "\\u{1F600}"] {
    assert_eq(
      default_of("Char", "\"\{text}\""),
      "a: the default: \"\{text}\" is above U+FFFF, which an x:Char cannot hold",
    )
  }
}
