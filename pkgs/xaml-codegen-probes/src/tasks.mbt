// The structs of the specification of codecs, and a member of each kind.

///|
pub const TASKS : String = "urn:tasks"

///|
#derive(Eq, Debug)
pub(all) enum Priority {
  Low
  High
}

///|
let priority_key : @xaml.XamlKey[Priority] = @xaml.XamlKey::new(
  TASKS,
  "Priority",
)

///|
pub impl @xaml.Xaml for Priority with fn xaml_codec() {
  priority_key.enumeration([("Low", Low), ("High", High)])
}

///|
/// A type that is described by hand, because it has a text.
#derive(Eq, Debug, Hash)
pub(all) struct Point {
  x : Int32
  y : Int32
}

///|
let point_key : @xaml.XamlKey[Point] = @xaml.XamlKey::new(TASKS, "Point")

///|
pub impl @xaml.Xaml for Point with fn xaml_codec() {
  point_key.text(
    parse=text => {
      guard text.split(",").map(part => part.to_owned()).to_array() is [x, y] else {
        raise @schema.ValueError("a point is two numbers")
      }
      { x: @string.parse_int(x), y: @string.parse_int(y), }
    },
    print=point => "\{point.x},\{point.y}",
  )
}

///|
#xaml.type(namespace=TASKS, name="Task")
#derive(Debug)
pub(all) struct WorkItem {
  #xaml.member(is_name=true)
  id : String
  title : String
  #xaml.member(default=false)
  done : Bool
  #xaml.member(default=Low)
  priority : Priority
  at : Point?
  after : WorkItem?
  tags : Array[String]
  owners : Map[String, Int32]
  #xaml.member(content=true)
  tasks : Array[WorkItem]
}

///|
/// What a limit is when the document does not give it.
pub let usual_limit : Int64 = 5L

///|
/// Where things are when the document does not say it.
let origin : Point = { x: 0, y: 0, }

///|
/// A default of each kind.
#xaml.type(namespace=TASKS)
#derive(Debug)
pub(all) struct Settings {
  #xaml.member(default=true)
  bool : Bool
  #xaml.member(default=High)
  priority : Priority
  #xaml.member(default=Some(High))
  other_priority : Priority?
  #xaml.member(default="255")
  byte : Byte
  #xaml.member(default="-32768")
  int16 : Int16
  #xaml.member(default="-2147483648")
  int : Int32
  #xaml.member(default="-9223372036854775808")
  int64 : Int64
  #xaml.member(default="0x7FFF_FFFF_FFFF_FFFF")
  hexadecimal : Int64
  #xaml.member(default="1.5")
  float : Float
  #xaml.member(default="-1.5")
  double : Double
  #xaml.member(default="2")
  whole : Double
  #xaml.member(default="'")
  quote : Char
  #xaml.member(default="\"")
  double_quote : Char
  #xaml.member(default="\n")
  line_break : Char
  #xaml.member(default="none")
  text : String
  #xaml.member(default="a \"b\" \\ {c}\n\u{e9}", content=true)
  escaped : String
  #xaml.member(default=usual_limit)
  limit : Int64
  #xaml.member(default=origin)
  place : Point
  #xaml.member(default=Some("7"))
  maybe : Int32?
  #xaml.member(default=None)
  nothing : Int32?
}

///|
#xaml.type(namespace=TASKS)
#derive(Debug)
pub(all) struct Numbers {
  items : Array[Int32?]
  #xaml.member(content=true)
  by_point : Map[Point, Priority]
}
