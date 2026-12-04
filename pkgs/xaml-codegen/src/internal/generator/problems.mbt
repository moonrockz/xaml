// The mistakes in the inputs (design G7 of add-xaml-generator).

///|
priv struct Problem {
  /// The position of the input in the command.
  input : Int32
  start : @basic.Position
  message : String
}

///|
/// What is wrong in all inputs.
priv struct Problems {
  found : Array[Problem]
  /// The position of the input that is being read.
  mut input : Int32
}

///|
fn Problems::add(
  self : Problems,
  loc : @basic.Location,
  message : String,
) -> Unit {
  self.found.push({ input: self.input, start: loc.start, message, })
}

///|
/// One line for each problem, in the order of their places.
fn Problems::lines(self : Problems) -> Array[String] {
  // Two problems of one place stay in the order in which they were found.
  let places = self.found.mapi((i, it) => (it.input, it.start.cnum, i))
  places.sort()
  places.map(place => {
    let { start, message, .. } = self.found[place.2]
    "\{start.fname}:\{start.lnum}:\{start.cnum - start.bol + 1}: \{message}"
  })
}
