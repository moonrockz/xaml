// The scenarios of the specification of codecs.

///|
test "an immutable struct" {
  let release : WorkItem = @xaml.from_text(
    "<Task xmlns='urn:tasks' Title='Release'><Task Title='Publish' Done='True'/></Task>",
  )
  assert_eq(release.title, "Release")
  assert_false(release.done)
  guard release.tasks is [publish] else { fail("one task") }
  assert_eq(publish.title, "Publish")
  assert_true(publish.done)
}

///|
test "a root of another type" {
  inspect(
    read_failure("<Point xmlns='urn:tasks'>1,2</Point>"),
    content=(
      #|the root: a value of the type {urn:tasks}Point is not of the type {urn:tasks}Task
      #|  at <Point xmlns='urn:tasks'>
    ),
  )
  inspect(
    read_failure("<x:Null \{namespaces}/>"),
    content=(
      #|the root: null is not of the type {urn:tasks}Task
      #|  at <x:Null xmlns="urn:tasks" xmlns:s="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"/>
    ),
  )
  let text = "<Task xmlns='urn:tasks' Title='a'/>"
  inspect(
    failure(text, () => {
      let _ : Shape = @xaml.from_text(text)
    }),
    content=(
      #|unknown type {urn:tasks}Task
      #|  at <Task xmlns='urn:tasks' Title='a'/>
    ),
  )
  inspect(
    failure(text, () => {
      let _ : MapPoint = @xaml.from_text(text)
    }),
    content=(
      #|unknown type {urn:tasks}Task
      #|  at <Task xmlns='urn:tasks' Title='a'/>
    ),
  )
}

///|
test "malformed XML" {
  let text = "<Task xmlns='urn:tasks' Title='a'><Task Title='b'></Task>"
  inspect(
    read_failure(text),
    content=(
      #|xml-malformed: unclosed element: <Task> at offset 0
    ),
  )
}

///|
test "the root can be any described value" {
  let n : Int32 = @xaml.from_text(@xaml.to_text(42))
  assert_eq(n, 42)
  let none : WorkItem? = @xaml.from_text(@xaml.to_text((None : WorkItem?)))
  assert_true(none is None)
  let some : WorkItem? = @xaml.from_text("<Task xmlns='urn:tasks' Title='a'/>")
  assert_true(some is Some({ title: "a", .. }))
  let point : MapPoint = @xaml.from_text("<Point xmlns='urn:tasks'>1,2</Point>")
  inspect(
    @xaml.to_text(point),
    content=(
      #|<Point xmlns="urn:tasks">1,2</Point>
    ),
  )
  let shape : Shape = @xaml.from_text(
    "<x:String xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>hi</x:String>",
  )
  assert_true(shape is Label("hi"))
}

///|
test "a round trip with every member" {
  let docs = work_item("Docs", id="docs")
  let release = work_item(
    "Release",
    id="r",
    done=true,
    priority=High,
    at={ x: 1, y: -2, },
    after=docs,
    tags=["a", "b"],
    owners={ "ann": 3, "bob": 4 },
    tasks=[docs, work_item("")],
  )
  let text = @xaml.to_text(release)
  inspect(
    text,
    content=(
      #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Id="r" At="1,-2" Done="True" Priority="High" Title="Release">
      #|  <Task.After>
      #|    <Task Id="docs" Title="Docs"/>
      #|  </Task.After>
      #|  <Task.Owners>
      #|    <x:Int32 x:Key="ann">3</x:Int32>
      #|    <x:Int32 x:Key="bob">4</x:Int32>
      #|  </Task.Owners>
      #|  <Task.Tags>
      #|    <x:String>a</x:String>
      #|    <x:String>b</x:String>
      #|  </Task.Tags>
      #|  <x:Reference>docs</x:Reference>
      #|  <Task Title=""/>
      #|</Task>
    ),
  )
  let again : WorkItem = @xaml.from_text(text)
  assert_eq(again.id, "r")
  assert_eq(again.title, "Release")
  assert_true(again.done)
  assert_eq(again.priority, High)
  assert_eq(again.at, Some({ x: 1, y: -2, }))
  assert_eq(again.tags, ["a", "b"])
  assert_eq(again.owners, { "ann": 3, "bob": 4 })
  guard (again.tasks, again.after) is ([first, second], Some(after)) else {
    fail("two tasks")
  }
  assert_true(physical_equal(first, after))
  assert_eq(second.title, "")
  assert_eq(@xaml.to_text(again), text)
}

///|
test "a value that XAML cannot hold" {
  inspect(
    write_failure(work_item("\u{1}")),
    content=(
      #|XML does not allow the character U+1
    ),
  )
}

///|
test "members" {
  let release : WorkItem = @xaml.from_text(
    "<Task xmlns='urn:tasks'><Task.Title>Release</Task.Title></Task>",
  )
  assert_eq(release.title, "Release")
  inspect(
    read_failure("<Task xmlns='urn:tasks' Titel='Release'/>"),
    content=(
      #|unknown member Titel of {urn:tasks}Task
      #|  at Titel='Release'
    ),
  )
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a' Done='maybe'/>"),
    content=(
      #|cannot convert "maybe" for the member Done of {urn:tasks}Task: "maybe" is not a valid x:Boolean
      #|  at maybe
    ),
  )
}

///|
test "required members and defaults" {
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a'><Task Done='True'/></Task>"),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: the member Title is required
      #|  at <Task Done='True'/>
    ),
  )
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a'><Task></Task></Task>"),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: the member Title is required
      #|  at <Task>
    ),
  )
  inspect(
    @xaml.to_text(
      work_item("", tasks=[work_item("a", done=true), work_item("b")]),
    ),
    content=(
      #|<Task xmlns="urn:tasks" Title="">
      #|  <Task Done="True" Title="a"/>
      #|  <Task Title="b"/>
      #|</Task>
    ),
  )
}

///|
priv struct Limits {
  limit : Int32?
  low : Int32
}

///|
let limits_key : @xaml.XamlKey[Limits] = @xaml.XamlKey::new(
  "urn:tasks", "Limits",
)

///|
impl @xaml.Xaml for Limits with fn xaml_codec() {
  limits_key.object(t => {
    let limit = t.add_member("Limit", it => it.limit, default=Some(5))
    let low = t.add_member("Low", it => it.low, default=0, content=true)
    m => {
      let limits = { limit: m.get(limit), low: m.get(low), }
      if limits.limit is Some(limit) && limit < limits.low {
        raise @schema.ValueError("the limit is below the low value")
      }
      limits
    }
  })
}

///|
test "optional members" {
  let text = "<Task xmlns=\"urn:tasks\" Title=\"a\"/>"
  let task : WorkItem = @xaml.from_text(text)
  assert_true(task.after is None)
  assert_eq(@xaml.to_text(task), text)
  let text = @xaml.to_text({ limit: None, low: 0, })
  inspect(
    text,
    content=(
      #|<Limits xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Limit="{x:Null}"/>
    ),
  )
  let limits : Limits = @xaml.from_text(text)
  assert_true(limits.limit is None)
  let limits : Limits = @xaml.from_text("<Limits xmlns='urn:tasks'/>")
  assert_true(limits.limit is Some(5))
  inspect(
    read_failure("<Task \{namespaces} Title='a' Done='{x:Null}'/>"),
    content=(
      #|{urn:tasks}Task.Done takes a {http://schemas.microsoft.com/winfx/2006/xaml}Boolean, not null
      #|  at {x:Null
    ),
  )
  // `x:String` is a reference type in XAML, so the codec has to reject null.
  inspect(
    read_failure("<Task \{namespaces} Title='{x:Null}'/>"),
    content=(
      #|cannot set {urn:tasks}Task.Title of {urn:tasks}Task to null: null is not of the type {http://schemas.microsoft.com/winfx/2006/xaml}String
      #|  at {x:Null
    ),
  )
}

///|
test "the content can be one value" {
  let limits : Limits = @xaml.from_text("<Limits xmlns='urn:tasks'>3</Limits>")
  assert_eq(limits.low, 3)
}

///|
test "a check of a value" {
  let text = "<Limits xmlns='urn:tasks' Limit='1' Low='2'></Limits>"
  inspect(
    failure(text, () => {
      let _ : Limits = @xaml.from_text(text)
    }),
    content=(
      #|cannot end the initialization of {urn:tasks}Limits: the limit is below the low value
      #|  at <Limits xmlns='urn:tasks' Limit='1' Low='2'>
    ),
  )
}

///|
test "lists" {
  let text =
    #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="t">
    #|  <Task.Tags>
    #|    <x:String>a</x:String>
    #|    <x:String>b</x:String>
    #|  </Task.Tags>
    #|</Task>
  let task : WorkItem = @xaml.from_text(text)
  assert_eq(task.tags, ["a", "b"])
  assert_eq(@xaml.to_text(task), text)
  inspect(
    read_failure(
      "<Task \{namespaces} Title='t'><Task.Tags><Task Title='a'/></Task.Tags></Task>",
    ),
    content=(
      #|{urn:moonrockz:xaml:containers}List({http://schemas.microsoft.com/winfx/2006/xaml}String) takes an item of {http://schemas.microsoft.com/winfx/2006/xaml}String, not a value of {urn:tasks}Task
      #|  at <Task Title='a'/>
    ),
  )
  inspect(
    read_failure(
      "<Task \{namespaces} Title='t'><Task.Tags><x:Null/></Task.Tags></Task>",
    ),
    content=(
      #|cannot add null to {urn:moonrockz:xaml:containers}List({http://schemas.microsoft.com/winfx/2006/xaml}String): the list Tags: null is not of the type {http://schemas.microsoft.com/winfx/2006/xaml}String
      #|  at <x:Null/>
    ),
  )
}

///|
test "maps" {
  let text =
    #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="t">
    #|  <Task.Owners>
    #|    <x:Int32 x:Key="ann">3</x:Int32>
    #|  </Task.Owners>
    #|</Task>
  let task : WorkItem = @xaml.from_text(text)
  assert_eq(task.owners, { "ann": 3 })
  assert_eq(@xaml.to_text(task), text)
  inspect(
    read_failure(
      "<Task \{namespaces} Title='t'><Task.Owners><x:Int32>3</x:Int32></Task.Owners></Task>",
    ),
    content=(
      #|Int(3) has no x:Key in {urn:tasks}Task.Owners
      #|  at <x:Int32>
    ),
  )
  inspect(
    read_failure(
      "<Task \{namespaces} Title='t'><Task.Owners><x:Int32 x:Key='ann'>3</x:Int32><x:Int32 x:Key='ann'>4</x:Int32></Task.Owners></Task>",
    ),
    content=(
      #|cannot add Int(4) to {urn:moonrockz:xaml:containers}Map({http://schemas.microsoft.com/winfx/2006/xaml}String, {http://schemas.microsoft.com/winfx/2006/xaml}Int32): the map Owners: the key "ann" is there already
      #|  at <x:Int32 x:Key='ann'>
    ),
  )
}

///|
test "enumerations" {
  let text = "<Task xmlns=\"urn:tasks\" Priority=\"High\" Title=\"a\"/>"
  let task : WorkItem = @xaml.from_text(text)
  assert_eq(task.priority, High)
  assert_eq(@xaml.to_text(task), text)
  for text in ["1", " High ", "Low, High"] {
    let task : WorkItem = @xaml.from_text(
      "<Task xmlns='urn:tasks' Title='a' Priority='\{text}'/>",
    )
    assert_eq(task.priority, High)
  }
  let failures = ["Mid", "2", "-1"].map(text => {
    read_failure("<Task xmlns='urn:tasks' Title='a' Priority='\{text}'/>")
  })
  inspect(
    failures.join("\n"),
    content=(
      #|cannot convert "Mid" for the member Priority of {urn:tasks}Task: "Mid" is not a value of {urn:tasks}Priority: "Mid" is not one of its names
      #|  at Mid
      #|cannot set {urn:tasks}Task.Priority of {urn:tasks}Task to a value of {urn:tasks}Priority: {urn:tasks}Priority has no value 2
      #|  at 2
      #|cannot set {urn:tasks}Task.Priority of {urn:tasks}Task to a value of {urn:tasks}Priority: {urn:tasks}Priority has no value -1
      #|  at -1
    ),
  )
  inspect(
    write_failure(work_item("a", priority=Unnamed)),
    content=(
      #|unsavable-object: cannot get {urn:tasks}Task.Priority: the value has no name in {urn:tasks}Priority
    ),
  )
}

///|
test "types with a text" {
  let text = "<Task xmlns=\"urn:tasks\" At=\"1,2\" Title=\"a\"/>"
  let task : WorkItem = @xaml.from_text(text)
  assert_eq(task.at, Some({ x: 1, y: 2, }))
  assert_eq(@xaml.to_text(task), text)
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a' At='1'/>"),
    content=(
      #|cannot convert "1" for the member At of {urn:tasks}Task: a point is two numbers
      #|  at 1
    ),
  )
}

///|
priv struct Route {
  points : Array[MapPoint?]
  labels : Map[MapPoint, Shape]
}

///|
let route_key : @xaml.XamlKey[Route] = @xaml.XamlKey::new("urn:tasks", "Route")

///|
impl @xaml.Xaml for Route with fn xaml_codec() {
  route_key.object(t => {
    let points = t.add_list("Points", it => it.points)
    let labels = t.add_map("Labels", it => it.labels, content=true)
    m => { points: m.get(points), labels: m.get(labels), }
  })
}

///|
test "texts and choices in lists and maps" {
  let same = { x: 1, y: 2, }
  let text = @xaml.to_text({
    points: [Some(same), Some(same), None],
    labels: Map([
      (same, Label("a")),
      ({ x: 0, y: 0, }, Circle({ radius: 0.5, })),
    ]),
  })
  inspect(
    text,
    content=(
      #|<Route xmlns="urn:tasks" xmlns:p="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
      #|  <Route.Points>
      #|    <Point>1,2</Point>
      #|    <Point>1,2</Point>
      #|    <x:Null/>
      #|  </Route.Points>
      #|  <x:String x:Key="1,2">a</x:String>
      #|  <p:Circle x:Key="0,0" Radius="0.5"/>
      #|</Route>
    ),
  )
  let route : Route = @xaml.from_text(text)
  assert_eq(route.points, [Some(same), Some(same), None])
  assert_true(
    route.labels.get(same) is Some(Label("a")) &&
    route.labels.get({ x: 0, y: 0, }) is Some(Circle({ radius: 0.5, })),
  )
  let text = "<Route \{namespaces}><x:String x:Key='1,2'>a</x:String><x:String x:Key='01,2'>b</x:String></Route>"
  inspect(
    failure(text, () => {
      let _ : Route = @xaml.from_text(text)
    }),
    content=(
      #|cannot add "b" to {urn:moonrockz:xaml:containers}Map({urn:tasks}Point, {http://schemas.microsoft.com/winfx/2006/xaml}Object): the map Labels: the key "1,2" is there already
      #|  at <x:String x:Key='01,2'>
    ),
  )
}

///|
test "choices" {
  let text =
    #|<Group xmlns="urn:shapes">
    #|  <Circle Radius="1.5"/>
    #|  <Group/>
    #|</Group>
  let shape : Shape = @xaml.from_text(text)
  assert_true(
    shape
    is Group({ shapes: [Circle({ radius: 1.5, }), Group({ shapes: [], })], }),
  )
  assert_eq(@xaml.to_text(shape), text)
}

///|
priv struct Frame {
  shape : Shape
  other : Shape?
}

///|
let frame_key : @xaml.XamlKey[Frame] = @xaml.XamlKey::new("urn:shapes", "Frame")

///|
impl @xaml.Xaml for Frame with fn xaml_codec() {
  frame_key.object(t => {
    let shape = t.add_member("Shape", it => it.shape)
    let other = t.add_member("Other", it => it.other)
    let point = t.add_member("Point", (_ : Frame) => (None : MapPoint?))
    m => {
      ignore(m.get(point))
      { shape: m.get(shape), other: m.get(other), }
    }
  })
}

///|
test "a choice in a member" {
  let text = "<Frame xmlns=\"urn:shapes\" Shape=\"hi\"/>"
  let frame : Frame = @xaml.from_text(text)
  assert_true(frame is { shape: Label("hi"), other: None, })
  assert_eq(@xaml.to_text(frame), text)
  let names = "xmlns='urn:shapes' xmlns:t='urn:tasks' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'"
  let failures = [
    "<Frame \{names}><Frame.Shape><t:Point>1,2</t:Point></Frame.Shape></Frame>",
    "<Frame \{names}><Frame.Shape><x:Null/></Frame.Shape></Frame>",
    "<Frame \{names}><Frame.Shape><Group><t:Point>1,2</t:Point></Group></Frame.Shape></Frame>",
    "<Frame \{names}/>",
  ].map(text => {
    failure(text, () => {
      let _ : Frame = @xaml.from_text(text)
    })
  })
  inspect(
    failures.join("\n"),
    content=(
      #|cannot set {urn:shapes}Frame.Shape of {urn:shapes}Frame to a value of {urn:tasks}Point: no case takes a value of the type {urn:tasks}Point
      #|  at <t:Point>
      #|cannot set {urn:shapes}Frame.Shape of {urn:shapes}Frame to null: no case takes null
      #|  at <x:Null/>
      #|cannot add a value of {urn:tasks}Point to {urn:moonrockz:xaml:containers}List({http://schemas.microsoft.com/winfx/2006/xaml}Object): the list Shapes: no case takes a value of the type {urn:tasks}Point
      #|  at <t:Point>
      #|cannot end the initialization of {urn:shapes}Frame: the member Shape is required
      #|  at <Frame xmlns='urn:shapes' xmlns:t='urn:tasks' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'/>
    ),
  )
}

///|
test "references" {
  let release : WorkItem = @xaml.from_text(
    "<Task \{namespaces} Title='r'><Task Title='a' After='{x:Reference docs}'/><Task Id='docs' Title='b'/></Task>",
  )
  guard release.tasks is [{ after: Some(after), .. }, docs] else {
    fail("two tasks")
  }
  assert_true(physical_equal(after, docs))
  inspect(
    read_failure("<Task \{namespaces} Title='a' After='{x:Reference nobody}'/>"),
    content=(
      #|unresolved names: nobody at line 1, column 118
      #|  at {x:Reference
    ),
  )
}

///|
test "a shared value without a name" {
  let shared = work_item("s")
  let text = @xaml.to_text(
    work_item("r", tasks=[shared, work_item("a", after=shared)]),
  )
  inspect(
    text,
    content=(
      #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="r">
      #|  <Task x:Name="__ReferenceID0" Title="s"/>
      #|  <Task After="{x:Reference __ReferenceID0}" Title="a"/>
      #|</Task>
    ),
  )
  let again : WorkItem = @xaml.from_text(text)
  guard again.tasks is [first, { after: Some(after), .. }] else {
    fail("two tasks")
  }
  assert_true(physical_equal(first, after))
  inspect(
    first.id,
    content=(
      #|__ReferenceID0
    ),
  )
}

///|
test "circles" {
  inspect(
    read_failure(
      "<Task \{namespaces} Id='a' Title='t' After='{x:Reference a}'/>",
    ),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: {urn:tasks}Task "a" needs itself: a described value cannot be in a circle of references
      #|  at <Task xmlns="urn:tasks" xmlns:s="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Id='a' Title='t' After='{x:Reference a}'/>
    ),
  )
  inspect(
    read_failure(
      "<Task \{namespaces} Title='t'><Task Id='a' Title='t' After='{x:Reference b}'/><Task Id='b' Title='t' After='{x:Reference a}'/></Task>",
    ),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: {urn:tasks}Task "b" needs {urn:tasks}Task "a", which needs it too: a described value cannot be in a circle of references
      #|  at <Task Id='b' Title='t' After='{x:Reference a}'/>
    ),
  )
  // The task is in the one that it comes after.
  inspect(
    read_failure(
      "<Task \{namespaces} Id='a' Title='t'><Task Title='t' After='{x:Reference a}'/></Task>",
    ),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: {urn:tasks}Task "a" needs {urn:tasks}Task, which needs it too: a described value cannot be in a circle of references
      #|  at <Task xmlns="urn:tasks" xmlns:s="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Id='a' Title='t'>
    ),
  )
}

///|
test "objects with equal members" {
  inspect(
    @xaml.to_text(work_item("r", tasks=[work_item("a"), work_item("a")])),
    content=(
      #|<Task xmlns="urn:tasks" Title="r">
      #|  <Task Title="a"/>
      #|  <Task Title="a"/>
      #|</Task>
    ),
  )
}

///|
test "an object that exists cannot be filled" {
  let text = "<Task xmlns='urn:tasks' Title='a'/>"
  let key : @nodes.ObjectKey[WorkItem] = @nodes.ObjectKey::new()
  let root_object = key.wrap(
    @nodes.XamlTypeName::new("urn:tasks", "Task"),
    work_item("a"),
  )
  inspect(
    failure(text, () => {
      let _ : WorkItem = @xaml.from_text(
        text,
        settings=@xaml.LoadSettings::new(root_object~),
      )
    }),
    content=(
      #|cannot set {urn:tasks}Task.Title of {urn:tasks}Task to "a": {urn:tasks}Task is described by a codec, which cannot fill an object that exists
      #|  at a
    ),
  )
}

///|
/// A shape with the shapes that it is linked to, and a check that needs the value of a link.
priv struct Linked {
  size : Int32
  link : Linked?
  all : Array[Figure]
  by_name : Map[String, Linked]
}

///|
priv enum Figure {
  Linked(Linked)
}

///|
impl @xaml.Xaml for Figure with fn xaml_codec() {
  @xaml.XamlCodec::choice(c => {
    c.add_case(it => Figure::Linked(it), it => {
      let Linked(x) = it
      Some(x)
    })
  })
}

///|
let linked_key : @xaml.XamlKey[Linked] = @xaml.XamlKey::new(
  "urn:shapes", "Linked",
)

///|
impl @xaml.Xaml for Linked with fn xaml_codec() {
  linked_key.object(t => {
    let size = t.add_member("Size", it => it.size, default=0)
    let link = t.add_member("Link", it => it.link)
    let all = t.add_list("All", it => it.all, content=true)
    let by_name = t.add_map("ByName", it => it.by_name)
    m => {
      let linked = {
        size: m.get(size),
        link: m.get(link),
        all: m.get(all),
        by_name: m.get(by_name),
      }
      if linked.link is Some(link) && link.size > linked.size {
        raise @schema.ValueError("the link is larger")
      }
      linked
    }
  })
}

///|
test "references to later objects in choices and maps" {
  let root : Linked = @xaml.from_text(
    (
      #|<Linked xmlns="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Size="3">
      #|  <Linked.ByName>
      #|    <x:Reference x:Key="b">b</x:Reference>
      #|    <Linked x:Key="a" Link="{x:Reference b}" Size="2"/>
      #|  </Linked.ByName>
      #|  <x:Reference>b</x:Reference>
      #|  <Linked x:Name="b" Size="1"/>
      #|</Linked>
    ),
  )
  guard root.all is [Linked(first), Linked(second)] &&
    root.by_name.get("a") is Some({ link: Some(link), size: 2, .. }) &&
    root.by_name.get("b") is Some(b) else {
    fail("the shapes")
  }
  assert_eq(b.size, 1)
  for other in [first, second, link] {
    assert_true(physical_equal(other, b))
  }
}

///|
test "a reference to an earlier object that waits" {
  let linked = (first_size : Int32, text : String) => {
    "<Linked xmlns='urn:shapes' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'><Linked x:Name='a' Size='\{first_size}' Link='{x:Reference c}'/><Linked Size='2' Link='{x:Reference a}'/>\{text}</Linked>"
  }
  let root : Linked = @xaml.from_text(
    linked(2, "<Linked x:Name='c' Size='1'/>"),
  )
  guard root.all is [Linked(a), Linked({ link: Some(to_a), .. }), Linked(c)] &&
    a.link is Some(to_c) else {
    fail("three shapes")
  }
  assert_true(physical_equal(to_a, a) && physical_equal(to_c, c))
  // The check of the second element has to wait for the third one.
  let text = linked(3, "<Linked x:Name='c' Size='1'/>")
  inspect(
    failure(text, () => {
      let _ : Linked = @xaml.from_text(text)
    }),
    content=(
      #|cannot end the initialization of {urn:shapes}Linked: the link is larger
      #|  at <Linked Size='2' Link='{x:Reference a}'/>
    ),
  )
}

///|
test "explicit content visibility" {
  let settings = @xaml.SaveSettings::new(
    require_explicit_content_visibility=true,
  )
  inspect(
    @xaml.to_text(work_item("a", tags=["b"], tasks=[work_item("c")]), settings~),
    content=(
      #|<Task xmlns="urn:tasks" Title="a"/>
    ),
  )
}
