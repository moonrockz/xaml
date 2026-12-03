// The names of objects, by the rules of System.Xaml `NameValidationHelper`.

///|
test "object names" {
  for
    text in [
      "ok", "_", "_1", "a1", "Größe", "名前", "a\u{2B0}", "a\u{300}", "a\u{903}",
      "a\u{661}", "\u{2160}", "\u{1C5}", "\u{AA}",
    ] {
    if !@nodes.is_object_name(text) {
      fail("\{text} is a name")
    }
  }
  for
    text in [
      "", "1st", "a b", "a-b", "a.b", "a:b", " a", "a ", "\u{2B0}a", "\u{300}", "\u{661}",
      "a\u{B2}", "a\u{203F}", "a\u{20DD}", "a\u{0}", "\u{FFFF}", "\u{1D400}", "a\u{1D400}",
    ] {
    if @nodes.is_object_name(text) {
      fail("\{text} is no name")
    }
  }
}

///|
test "the units of object names agree with .NET" {
  // How many of the 65,536 values of `char` can start a name, and how many can only continue one, counted with
  // `char.GetUnicodeCategory` of .NET 10.
  let mut starts = 0
  let mut continues = 0
  for code in 0..<0x10000 {
    if code.to_char() is Some(unit) {
      if @nodes.is_object_name("\{unit}") {
        starts += 1
      } else if @nodes.is_object_name("a\{unit}") {
        continues += 1
      }
    }
  }
  assert_eq((starts, continues), (48803, 1932))
}

///|
test "handler names" {
  for
    text in [
      "OnOk", "_", "_1", "a1", "Größe", "名前", "\u{2B0}a", "a\u{2B0}", "a\u{300}",
    ] {
    if !@nodes.is_handler_name(text) {
      fail("\{text} is a name")
    }
  }
  for
    text in [
      "", "On Ok", " OnOk", "OnOk ", "1st", "a.b", "\u{300}", "\u{1D400}", "a\n",
    ] {
    if @nodes.is_handler_name(text) {
      fail("\{text} is no name")
    }
  }
}

///|
test "the units of handler names agree with .NET" {
  // Counted with the pattern of [MS-XAML-2017] 7.4.14 as a regular expression of .NET 10.
  let mut starts = 0
  let mut continues = 0
  for code in 0..<0x10000 {
    if code.to_char() is Some(unit) {
      if @nodes.is_handler_name("\{unit}") {
        starts += 1
      } else if @nodes.is_handler_name("a\{unit}") {
        continues += 1
      }
    }
  }
  assert_eq((starts, continues), (49039, 1696))
}
