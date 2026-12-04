// The defaults of members (design G5 of add-xaml-generator).

///|
/// The type in `T?` or `Option[T]`.
fn optional_of(ty : @syntax.Type) -> @syntax.Type? {
  match ty {
    Option(ty~, ..) => Some(ty)
    Name(
      constr_id={ id: Ident(name="Option"), .. },
      tys=More(ty, tail=Empty),
      ..
    ) => Some(ty)
    _ => None
  }
}

///|
/// The name of a type of this package or the core library.
fn simple_name(ty : @syntax.Type) -> String {
  if ty is Name(constr_id={ id: Ident(name~), .. }, ..) {
    name
  } else {
    ""
  }
}

///|
/// The code for a default of the type `ty`, or what is wrong with it.
fn default_code(
  value : @attribute.Expr,
  ty : @syntax.Type,
) -> Result[String, String] {
  match (value, optional_of(ty)) {
    (Ident({ qual: None, name: "None", }), Some(_)) => Ok("Option::None")
    (Ident(id), _) => Ok(path(id))
    (
      Apply({ qual: None, name: "Some", }, More(Expr(value), tail=Empty)),
      Some(ty),
    ) => default_code(value, ty).map(code => "Option::Some(\{code})")
    (String(text), Some(_)) =>
      Err("the member is optional, so write Some(\"\{text}\")")
    (Bool(value), None) => Ok(value.to_string())
    (String(text), None) => text_code(text, simple_name(ty))
    (Bool(value), Some(_)) =>
      Err("the member is optional, so write Some(\{value})")
    _ =>
      Err(
        "it is a text, true, false, the name of a constant, a value or an enum case, or Some(...) with one of these for an optional member",
      )
  }
}

///|
/// The code for the default `text`, which is as in a literal of MoonBit, with its escapes.
fn text_code(text : String, type_name : String) -> Result[String, String] {
  match type_name {
    "String" => Ok("\"\{text}\"")
    "Char" => {
      let code = match text {
        "'" => "'\\''"
        "\\\"" => "'\"'"
        _ => "'\{text}'"
      }
      guard tokens_of(code) is [CHAR(_)] else {
        return Err("\"\{text}\" is not one character")
      }
      guard !is_above_ffff(text) else {
        return Err("\"\{text}\" is above U+FFFF, which an x:Char cannot hold")
      }
      Ok(code)
    }
    "Byte" => integer_code(text, type_name, 0L, 255L)
    "Int16" => integer_code(text, type_name, -32768L, 32767L)
    "Int" | "Int32" => integer_code(text, type_name, -2147483648L, 2147483647L)
    "Int64" => integer_code(text, type_name, @int64.MIN_VALUE, @int64.MAX_VALUE)
    "Double" => float_code(text, type_name, value => value)
    "Float" =>
      float_code(text, type_name, value => Float::from_double(value).to_double())
    _ =>
      Err(
        "only numbers, String and Char have a text as their default. For any other type, name a constant or a value",
      )
  }
}

///|
/// Whether the character `text`, which can be an escape, is above U+FFFF.
fn is_above_ffff(text : String) -> Bool {
  if text is [.. "\\u{", .. digits, '}'] {
    let code = @string.parse_int(digits, radix=16) catch { _ => 0 }
    code > 0xFFFF
  } else {
    text.get_char(0) is Some(c) && c.to_int() > 0xFFFF
  }
}

///|
/// The tokens of `code`, or none when it has a mistake.
fn tokens_of(code : String) -> Array[@tokens.Token] {
  let { tokens, errors, .. } = @lexer.tokens_from_string(code, comment=false)
  guard errors.is_empty() else { return [] }
  tokens.map(token => token.0).filter(token => !(token is (EOF | SEMI(false))))
}

///|
/// The digits of a number, without its sign.
fn number_tokens(text : String) -> (String, @tokens.Token)? {
  match tokens_of(text) {
    [MINUS, INT(_) | DOUBLE(_) as number] => Some(("-", number))
    [INT(_) | DOUBLE(_) as number] => Some(("", number))
    _ => None
  }
}

///|
fn integer_code(
  text : String,
  type_name : String,
  least : Int64,
  greatest : Int64,
) -> Result[String, String] {
  let problem = Err("\"\{text}\" is not a number of the type \{type_name}")
  guard number_tokens(text) is Some((sign, INT(digits))) else { return problem }
  let digits = match digits {
    [.. number, 'L'] if type_name == "Int64" => number.to_owned()
    [.., 'L' | 'U' | 'N'] => return problem
    _ => digits
  }
  let value = @string.parse_int64(sign + digits) catch {
    _ => return Err(outside(text, type_name))
  }
  guard value >= least && value <= greatest else {
    return Err(outside(text, type_name))
  }
  Ok(sign + digits)
}

///|
fn float_code(
  text : String,
  type_name : String,
  round : (Double) -> Double,
) -> Result[String, String] {
  guard number_tokens(text) is Some((sign, INT(digits) | DOUBLE(digits))) &&
    !digits
    .iter()
    .any(c => c is ('x' | 'X' | 'o' | 'O' | 'b' | 'B' | 'L' | 'U' | 'N')) else {
    return Err("\"\{text}\" is not a number of the type \{type_name}")
  }
  let value = @string.parse_double(digits) catch {
    _ => return Err(outside(text, type_name))
  }
  guard !round(value).is_inf() else { return Err(outside(text, type_name)) }
  Ok(sign + digits)
}

///|
fn outside(text : String, type_name : String) -> String {
  "\"\{text}\" does not fit in the type \{type_name}"
}
