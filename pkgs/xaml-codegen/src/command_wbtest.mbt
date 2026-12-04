///|
/// What `parse_command` gives for a command line without quotes, as a text.
fn parsed(line : String) -> String {
  let arguments = line
    .split(" ")
    .filter(part => !part.is_empty())
    .map(part => part.to_owned())
    .collect()
  match parse_command(arguments) {
    Ok(Help) => "help"
    Ok(Version) => "version"
    Ok(Generate(inputs~, output~, check~)) =>
      "\{if check { "check" } else { "write" }} \{output} from \{inputs.join(", ")}"
    Err(problem) => "error: \{problem}"
  }
}

///|
test "commands" {
  for
    entry in [
      ("a.mbt -o a.g.mbt", "write a.g.mbt from a.mbt"),
      ("-o a.g.mbt a.mbt", "write a.g.mbt from a.mbt"),
      ("a.mbt --check b.mbt -o a.g.mbt", "check a.g.mbt from a.mbt, b.mbt"),
      ("--version", "version"),
      ("a.mbt --help", "help"),
      ("", "error: there are no inputs"),
      ("-o a.g.mbt", "error: there are no inputs"),
      ("a.mbt", "error: the output is missing, as in -o models.g.mbt"),
      ("a.mbt -o", "error: -o needs a file"),
      ("a.mbt -o b -o c", "error: there are two -o"),
      ("a.mbt --force -o b", "error: there is no option --force"),
      ("a.mbt b.mbt -o b.mbt", "error: b.mbt is an input and the output"),
    ] {
    assert_eq(parsed(entry.0), entry.1)
  }
}
