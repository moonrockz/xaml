// Enums whose cases are elements of their own.

///|
/// An enum with cases of each kind.
#derive(Debug)
priv enum Drawing {
  Circle(radius~ : Double)
  Group(Array[Drawing])
  Line(Double, Double)
  Named(id~ : String, next~ : Drawing?)
  /// Written as the circle.
  Round(Circle)
  /// Written as the text.
  Text(String)
  Empty
}

///|
fn figure_key(name : String) -> @xaml.XamlKey[Drawing] {
  @xaml.XamlKey::new("urn:figures", name)
}

///|
let figure_circle_key : @xaml.XamlKey[Drawing] = figure_key("Circle")

///|
let figure_group_key : @xaml.XamlKey[Drawing] = figure_key("Group")

///|
let figure_line_key : @xaml.XamlKey[Drawing] = figure_key("Line")

///|
let figure_named_key : @xaml.XamlKey[Drawing] = figure_key("Named")

///|
let figure_empty_key : @xaml.XamlKey[Drawing] = figure_key("Empty")

///|
impl @xaml.Xaml for Drawing with fn xaml_codec() {
  @xaml.XamlCodec::choice(cases => {
    cases.add_object(
      figure_circle_key,
      it => if it is Circle(radius~) { Some(radius) } else { None },
      object => {
        let radius = object.add_member("Radius", it => it)
        members => Drawing::Circle(radius=members.get(radius))
      },
    )
    cases.add_object(
      figure_group_key,
      it => if it is Group(items) { Some(items) } else { None },
      object => {
        let items = object.add_list("Items", it => it, content=true)
        members => Drawing::Group(members.get(items))
      },
    )
    cases.add_object(
      figure_line_key,
      it => if it is Line(x, y) { Some((x, y)) } else { None },
      object => {
        let x = object.add_member("X", it => it.0)
        let y = object.add_member("Y", it => it.1, default=0.0)
        members => Drawing::Line(members.get(x), members.get(y))
      },
    )
    cases.add_object(
      figure_named_key,
      it => if it is Named(id~, next~) { Some((id, next)) } else { None },
      object => {
        let id = object.add_name("Id", it => it.0)
        let next = object.add_member("Next", it => it.1, content=true)
        members => Drawing::Named(id=members.get(id), next=members.get(next))
      },
    )
    cases.add_case(it => Drawing::Round(it), it => {
      if it is Round(circle) {
        Some(circle)
      } else {
        None
      }
    })
    cases.add_case(it => Drawing::Text(it), it => {
      if it is Text(text) {
        Some(text)
      } else {
        None
      }
    })
    cases.add_constant(figure_empty_key, Drawing::Empty, it => it is Empty)
  })
}

///|
priv struct Sheet {
  figure : Drawing
  frame : Drawing
  mark : Drawing?
}

///|
let sheet_key : @xaml.XamlKey[Sheet] = @xaml.XamlKey::new(
  "urn:figures", "Sheet",
)

///|
impl @xaml.Xaml for Sheet with fn xaml_codec() {
  sheet_key.object(t => {
    let figure = t.add_member("Figure", it => it.figure)
    let frame = t.add_member("Frame", it => it.frame, default=Drawing::Empty)
    let mark = t.add_member("Mark", it => it.mark)
    m => { figure: m.get(figure), frame: m.get(frame), mark: m.get(mark), }
  })
}

///|
fn figure_failure(text : String) -> String {
  failure(text, () => {
    let _ : Drawing = @xaml.from_text(text)
  })
}

///|
test "cases with members" {
  let text =
    #|<Group xmlns="urn:figures">
    #|  <Circle Radius="1.5"/>
    #|</Group>
  let value : Drawing = @xaml.from_text(text)
  guard value is Group([Circle(radius=1.5)]) else { fail("a circle") }
  assert_eq(@xaml.to_text(value), text)
}

///|
test "cases of every kind" {
  let value = Drawing::Group([
    Line(1.0, 2.0),
    Line(1.0, 0.0),
    Named(id="a", next=None),
    Named(id="", next=Some(Named(id="b", next=Some(Empty)))),
    Round({ radius: 2.0, }),
    Text("hi"),
    Text(""),
    Group([]),
    Group([Empty]),
  ])
  let text = @xaml.to_text(value)
  inspect(
    text,
    content=(
      #|<Group xmlns="urn:figures" xmlns:p="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
      #|  <Line X="1" Y="2"/>
      #|  <Line X="1"/>
      #|  <Named Id="a"/>
      #|  <Named>
      #|    <Named Id="b">
      #|      <Empty/>
      #|    </Named>
      #|  </Named>
      #|  <p:Circle Radius="2"/>
      #|  <x:String>hi</x:String>
      #|  <x:String></x:String>
      #|  <Group/>
      #|  <Group>
      #|    <Empty/>
      #|  </Group>
      #|</Group>
    ),
  )
  let again : Drawing = @xaml.from_text(text)
  assert_eq(@debug.to_string(again), @debug.to_string(value))
}

///|
test "a member of a case that is missing" {
  inspect(
    figure_failure("<Circle xmlns='urn:figures'/>"),
    content=(
      #|cannot end the initialization of {urn:figures}Circle: the member Radius is required
      #|  at <Circle xmlns='urn:figures'/>
    ),
  )
  inspect(
    figure_failure("<Circle xmlns='urn:figures' Radius='big'/>"),
    content=(
      #|cannot convert "big" for the member Radius of {urn:figures}Circle: "big" is not a valid x:Double
      #|  at big
    ),
  )
  inspect(
    figure_failure("<Circle xmlns='urn:figures' Radius='1' X='1'/>"),
    content=(
      #|unknown member X of {urn:figures}Circle
      #|  at X='1'
    ),
  )
}

///|
test "one case in two places" {
  let circle = Drawing::Circle(radius=1.0)
  let text = @xaml.to_text(Drawing::Group([circle, Group([circle])]))
  inspect(
    text,
    content=(
      #|<Group xmlns="urn:figures" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
      #|  <Circle x:Name="__ReferenceID0" Radius="1"/>
      #|  <Group>
      #|    <x:Reference>__ReferenceID0</x:Reference>
      #|  </Group>
      #|</Group>
    ),
  )
  let again : Drawing = @xaml.from_text(text)
  guard again is Group([first, Group([second])]) else { fail("two places") }
  assert_true(first is Circle(radius=1.0))
  assert_true(physical_equal(first, second))
  // Equal cases that are not one value stay two.
  inspect(
    @xaml.to_text(
      Drawing::Group([Circle(radius=1.0), Drawing::Circle(radius=1.0)]),
    ),
    content=(
      #|<Group xmlns="urn:figures">
      #|  <Circle Radius="1"/>
      #|  <Circle Radius="1"/>
      #|</Group>
    ),
  )
}

///|
test "references to cases" {
  let value : Drawing = @xaml.from_text(
    "<Group xmlns='urn:figures' \{xaml_namespace}><x:Reference>a</x:Reference><Named Id='a'><Circle x:Name='c' Radius='1'/></Named><x:Reference>c</x:Reference></Group>",
  )
  guard value is Group([a, Named(next=Some(b), ..) as c, d]) else {
    fail("three figures")
  }
  assert_true(physical_equal(a, c))
  assert_true(physical_equal(b, d))
  inspect(
    figure_failure(
      "<Named xmlns='urn:figures' \{xaml_namespace} Id='a'><x:Reference>a</x:Reference></Named>",
    ),
    content=(
      #|cannot end the initialization of {urn:figures}Named: {urn:figures}Named "a" needs itself: a described value cannot be in a circle of references
      #|  at <Named xmlns='urn:figures' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' Id='a'>
    ),
  )
}

///|
let xaml_namespace : String = "xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'"

///|
test "cases without values" {
  let value = Drawing::Group([Empty, Empty])
  let text = @xaml.to_text(value)
  inspect(
    text,
    content=(
      #|<Group xmlns="urn:figures">
      #|  <Empty/>
      #|  <Empty/>
      #|</Group>
    ),
  )
  let again : Drawing = @xaml.from_text(text)
  assert_true(again is Group([Empty, Empty]))
  let root : Drawing = @xaml.from_text(@xaml.to_text(Drawing::Empty))
  assert_true(root is Empty)
  // A document can name one, and refer to it.
  let named : Drawing = @xaml.from_text(
    "<Group xmlns='urn:figures' \{xaml_namespace}><Empty x:Name='e'/><x:Reference>e</x:Reference></Group>",
  )
  assert_true(named is Group([Empty, Empty]))
  inspect(
    figure_failure("<Empty xmlns='urn:figures'>a</Empty>"),
    content=(
      #|{urn:figures}Empty has no content property
      #|  at a
    ),
  )
  inspect(
    figure_failure("<Empty xmlns='urn:figures' X='1'/>"),
    content=(
      #|unknown member X of {urn:figures}Empty
      #|  at X='1'
    ),
  )
}

///|
test "cases in members" {
  let value = {
    figure: Empty,
    frame: Drawing::Empty,
    mark: Some(Drawing::Empty),
  }
  let text = @xaml.to_text(value)
  inspect(
    text,
    content=(
      #|<Sheet xmlns="urn:figures">
      #|  <Sheet.Figure>
      #|    <Empty/>
      #|  </Sheet.Figure>
      #|  <Sheet.Mark>
      #|    <Empty/>
      #|  </Sheet.Mark>
      #|</Sheet>
    ),
  )
  let again : Sheet = @xaml.from_text(text)
  assert_true(again is { figure: Empty, frame: Empty, mark: Some(Empty), })
  let text = @xaml.to_text({
    figure: Drawing::Line(1.0, 2.0),
    frame: Drawing::Circle(radius=1.0),
    mark: None,
  })
  let again : Sheet = @xaml.from_text(text)
  assert_true(
    again is { figure: Line(1.0, 2.0), frame: Circle(radius=1.0), mark: None, },
  )
}

///|
/// A struct with the XAML name of a case.
priv struct CircleList {
  figures : Array[Drawing]
}

///|
let circle_list_key : @xaml.XamlKey[CircleList] = @xaml.XamlKey::new(
  "urn:figures", "Circle",
)

///|
impl @xaml.Xaml for CircleList with fn xaml_codec() {
  circle_list_key.object(t => {
    let figures = t.add_list("Figures", it => it.figures)
    m => { figures: m.get(figures), }
  })
}

///|
test "a case with the name of another type" {
  inspect(
    failure("", () => {
      let _ : CircleList = @xaml.from_text("<Circle xmlns='urn:figures'/>")
    }),
    content=(
      #|CodecError: wrong descriptions of types: {urn:figures}Circle has two keys: each key needs a name of its own and a top-level `let`
    ),
  )
}

///|
test "two cases with one key" {
  inspect(
    choice_failure(cases => {
      cases.add_constant(chosen_key, Chosen, _ => true)
      cases.add_object(chosen_key, _ => Some(()), _ => _ => Chosen)
    }),
    content=(
      #|CodecError: wrong descriptions of types: two cases of a choice have the type {urn:figures}Chosen, so an object cannot select one
    ),
  )
}

///|
let chosen_key : @xaml.XamlKey[Chosen] = @xaml.XamlKey::new(
  "urn:figures", "Chosen",
)

///|
test "a deep case" {
  let mut figure = Drawing::Empty
  for _ in 0..<5000 {
    figure = Group([figure])
  }
  let again : Drawing = @xaml.from_text(
    @xaml.to_text(figure),
    settings=@xaml.LoadSettings::new(max_depth=10_000),
  )
  let mut depth = 0
  let mut figure = again
  while figure is Group([inner]) {
    depth += 1
    figure = inner
  }
  assert_eq(depth, 5000)
  assert_true(figure is Empty)
}
