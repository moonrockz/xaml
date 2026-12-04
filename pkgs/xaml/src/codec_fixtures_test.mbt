// The described types of the specification of codecs, and what the tests of them share.

///|
#derive(Eq, Debug)
priv enum TaskPriority {
  Low
  High
  /// A value that the codec does not name.
  Unnamed
}

///|
let task_priority_key : @xaml.XamlKey[TaskPriority] = @xaml.XamlKey::new(
  "urn:tasks", "Priority",
)

///|
impl @xaml.Xaml for TaskPriority with fn xaml_codec() {
  task_priority_key.enumeration([("Low", Low), ("High", High)])
}

///|
#derive(Eq, Debug, Hash)
priv struct MapPoint {
  x : Int32
  y : Int32
}

///|
let map_point_key : @xaml.XamlKey[MapPoint] = @xaml.XamlKey::new(
  "urn:tasks", "Point",
)

///|
impl @xaml.Xaml for MapPoint with fn xaml_codec() {
  map_point_key.text(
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
priv struct WorkItem {
  id : String
  title : String
  done : Bool
  priority : TaskPriority
  at : MapPoint?
  after : WorkItem?
  tags : Array[String]
  owners : Map[String, Int32]
  tasks : Array[WorkItem]
}

///|
let work_item_key : @xaml.XamlKey[WorkItem] = @xaml.XamlKey::new(
  "urn:tasks", "Task",
)

///|
impl @xaml.Xaml for WorkItem with fn xaml_codec() {
  work_item_key.object(t => {
    let id = t.add_name("Id", it => it.id)
    let title = t.add_member("Title", it => it.title)
    let done = t.add_member("Done", it => it.done, default=false)
    let priority = t.add_member("Priority", it => it.priority, default=Low)
    let at = t.add_member("At", it => it.at)
    let after = t.add_member("After", it => it.after)
    let tags = t.add_list("Tags", it => it.tags)
    let owners = t.add_map("Owners", it => it.owners)
    let tasks = t.add_list("Tasks", it => it.tasks, content=true)
    m => {
      id: m.get(id),
      title: m.get(title),
      done: m.get(done),
      priority: m.get(priority),
      at: m.get(at),
      after: m.get(after),
      tags: m.get(tags),
      owners: m.get(owners),
      tasks: m.get(tasks),
    }
  })
}

///|
fn work_item(
  title : String,
  id~ : String = "",
  done~ : Bool = false,
  priority~ : TaskPriority = Low,
  at? : MapPoint,
  after? : WorkItem,
  tags~ : Array[String] = [],
  owners~ : Map[String, Int32] = Map([]),
  tasks~ : Array[WorkItem] = [],
) -> WorkItem {
  { id, title, done, priority, at, after, tags, owners, tasks, }
}

///|
#derive(Debug)
priv struct Circle {
  radius : Double
}

///|
let circle_key : @xaml.XamlKey[Circle] = @xaml.XamlKey::new(
  "urn:shapes", "Circle",
)

///|
impl @xaml.Xaml for Circle with fn xaml_codec() {
  circle_key.object(t => {
    let radius = t.add_member("Radius", it => it.radius)
    m => { radius: m.get(radius), }
  })
}

///|
priv struct Group {
  shapes : Array[Shape]
}

///|
let group_key : @xaml.XamlKey[Group] = @xaml.XamlKey::new("urn:shapes", "Group")

///|
impl @xaml.Xaml for Group with fn xaml_codec() {
  group_key.object(t => {
    let shapes = t.add_list("Shapes", it => it.shapes, content=true)
    m => { shapes: m.get(shapes), }
  })
}

///|
priv enum Shape {
  Circle(Circle)
  Group(Group)
  Label(String)
}

///|
impl @xaml.Xaml for Shape with fn xaml_codec() {
  @xaml.XamlCodec::choice(c => {
    c.add_case(it => Shape::Circle(it), it => {
      if it is Circle(x) {
        Some(x)
      } else {
        None
      }
    })
    c.add_case(it => Shape::Group(it), it => {
      if it is Group(x) {
        Some(x)
      } else {
        None
      }
    })
    c.add_case(it => Shape::Label(it), it => {
      if it is Label(x) {
        Some(x)
      } else {
        None
      }
    })
  })
}

///|
/// The namespaces of the documents, for the start tag of the root.
let namespaces : String = "xmlns=\"urn:tasks\" xmlns:s=\"urn:shapes\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\""

///|
/// The message of the error that `run` raises, and the part of `text` that it is about.
fn failure(text : String, run : () -> Unit raise) -> String {
  try run() catch {
    @xaml.CodecError::WrongDescription(_) as error =>
      "CodecError: \{error.message()}"
    @nodes.XamlWriteError::InvalidNode(message~, span=Some(span), ..) => {
      let place = text[span.start.offset:span.end.offset]
      "\{message}\n  at \{place}"
    }
    @nodes.XamlWriteError::InvalidNode(message~, ..) => message
    @nodes.XamlWriteError::ReaderFailed(diagnostics~) =>
      diagnostics
      .iter()
      .map(diagnostic => {
        let place = match diagnostic.span {
          Some({ start, .. }) => " at offset \{start.offset}"
          None => ""
        }
        "\{diagnostic.code}: \{diagnostic.message}\{place}"
      })
      .join("\n")
    error => "another error: \{error}"
  } noraise {
    _ => "no error"
  }
}

///|
/// What `failure` gives for reading `text` as a task.
fn read_failure(text : String) -> String {
  failure(text, () => {
    let _ : WorkItem = @xaml.from_text(text)
  })
}

///|
fn[T : @xaml.Xaml] write_failure(value : T) -> String {
  failure("", () => ignore(@xaml.to_text(value)))
}
