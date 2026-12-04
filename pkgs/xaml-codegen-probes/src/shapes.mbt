// Enums with cases of each kind.

///|
pub const SHAPES : String = "urn:shapes"

///|
/// Has an element of its own, and is in two enums.
#xaml.type(namespace=SHAPES)
#derive(Debug)
pub(all) struct Image {
  source : String
}

///|
/// Has the enum in a list that holds it.
#xaml.type(namespace=SHAPES)
#derive(Debug)
pub(all) struct Canvas {
  #xaml.member(content=true)
  shapes : Array[Shape]
}

///|
#xaml.type(namespace=SHAPES)
#derive(Debug)
pub(all) enum Shape {
  Rectangle(width~ : Double, height~ : Double)
  Circle(radius~ : Double)
  Bar(String, width~ : Double)
  Label(String)
  Group(Array[Shape])
  Line(Double, Double)
  Empty
  #xaml.member(of=id, is_name=true)
  #xaml.member(of=gap, default="4")
  #xaml.member(of=children, content=true)
  Panel(id~ : String, gap~ : Int32, children~ : Array[Shape])
  #xaml.case(name="Mark")
  Link(Shape?)
  Scores(Map[String, Int32], x1~ : Priority)
  #xaml.case(inline=true)
  Picture(Image)
  #xaml.case(inline=true)
  Nested(Canvas)
  #xaml.case(inline=true)
  Text(String)
}

///|
#xaml.type(namespace=SHAPES, name="Board")
#derive(Debug)
pub(all) struct ShapeBoard {
  #xaml.member(default=Empty)
  shape : Shape
  frame : Shape?
  level : Level?
}

///|
#xaml.type(namespace=SHAPES)
#derive(Eq, Debug)
pub(all) enum Level {
  Low
  #xaml.case(name="VeryHigh")
  Highest
}

///|
/// Needs no namespace.
#xaml.type
#derive(Debug)
pub(all) enum Media {
  #xaml.case(inline=true)
  Still(Image)
  #xaml.case(inline=true)
  Caption(String)
}

///|
#xaml.type(namespace="urn:texts")
#derive(Debug)
pub(all) struct Paragraph {
  #xaml.member(content=true)
  parts : Array[Part]
  media : Media?
}

///|
#xaml.type(namespace="urn:texts")
#derive(Debug)
pub(all) enum Part {
  #xaml.case(inline=true)
  Text(String)
  Bold(Array[Part])
}

///|
#xaml.type(namespace="urn:figures")
#derive(Debug)
pub(all) struct Round {
  radius : Double
}

///|
#xaml.type(namespace="urn:figures")
#derive(Debug)
pub(all) struct Set {
  #xaml.member(content=true)
  shapes : Array[Figure]
}

///|
/// The enum of the specification of codecs, whose cases hold described types.
#xaml.type
#derive(Debug)
pub(all) enum Figure {
  #xaml.case(inline=true)
  Round(Round)
  #xaml.case(inline=true)
  Set(Set)
  #xaml.case(inline=true)
  Text(String)
}
