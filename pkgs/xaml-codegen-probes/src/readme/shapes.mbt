// shapes.mbt

///|
#xaml.type(namespace="urn:shapes")
pub(all) struct Image {
  source : String
}

///|
#xaml.type(namespace="urn:shapes")
pub(all) enum Shape {
  Circle(radius~ : Double)
  #xaml.member(of=height, default="1")
  Rectangle(width~ : Double, height~ : Double)
  Line(Double, Double)
  #xaml.case(name="Text")
  Label(String)
  Group(Array[Shape])
  #xaml.case(inline=true)
  Picture(Image)
  Empty
}
