// Names that the generated code could use itself, and what else it has to compile with.

///|
#xaml.type(namespace="urn:names")
#derive(Debug)
pub(all) struct Names {
  t : Int32
  m : Int32
  it : Int32
  key : Int32
  object : Int32
  members : Int32
  m_t : Int32
  default : Int32
  content : Int32
  name : String
  xaml : Int32
  story_points : Int32
  dueDate : Int32
  _a__b1 : Int32
  self : Int32
}

///|
#xaml.type(namespace="urn:names", name="Other")
#derive(Debug)
pub struct Key {
  mut field : Int32
  priv secret : String
}

///|
#xaml.type(namespace="urn:names")
priv struct Private {
  #xaml.member(name="Place")
  at : Int32
}

///|
#xaml.type(namespace="urn:names")
pub(all) struct Empty {}

///|
#xaml.type(namespace="urn:names")
struct Abstract {
  some : Int32?
}

///|
pub fn Key::increase(self : Key) -> Unit {
  self.field += 1
}

///|
/// The number after writing and reading it as a private type.
pub fn private_again(at : Int32) -> Int32 raise {
  let value : Private = @xaml.from_text(@xaml.to_text(Private::{ at, }))
  value.at
}

///|
/// Cases with the names of other constructors.
#xaml.type(namespace="urn:names")
#derive(Debug)
pub(all) enum Maybe {
  Some(Int32)
  None
  Ok(Maybe)
  Err(String?)
}

///|
#xaml.type(namespace="urn:names")
#derive(Debug)
pub(all) enum Labels {
  Labels(
    t~ : Int32,
    m~ : Int32,
    it~ : Int32,
    key~ : Int32,
    object~ : Int32,
    members~ : Int32,
    cases~ : Int32,
    x~ : Int32,
    x1~ : Int32,
    item1~ : Int32,
  )
  Two(Int32, Int32, x1~ : Int32, x2~ : Int32)
  One(Int32, x~ : Int32)
}

///|
/// Has one case, so there is no other one to look for.
#xaml.type(namespace="urn:names")
pub(all) enum Counter {
  Counter(mut count~ : Int32)
}

///|
#xaml.type(namespace="urn:names")
priv enum Hidden {
  Number(Int32)
  Nothing
}

///|
/// Uses the private enum, because the compiler warns about what nobody uses.
pub fn hidden_again(number : Int32) -> Int32 raise {
  let hidden = if number == 0 { Nothing } else { Hidden::Number(number) }
  match (@xaml.from_text(@xaml.to_text(hidden)) : Hidden) {
    Number(number) => number
    Nothing => 0
  }
}
