// The scenarios of the specification of the generator about enums, and random shapes.

///|
fn shape(text : String) -> Shape raise {
  @xaml.from_text(text)
}

///|
test "cases as elements" {
  let text =
    #|<Group xmlns="urn:shapes" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
    #|  <Rectangle Height="3" Width="2"/>
    #|  <Label>hi</Label>
    #|  <Line Item1="1" Item2="2"/>
    #|  <Bar Width="2">hi</Bar>
    #|  <Empty/>
    #|  <Empty/>
    #|  <Panel Id="root">
    #|    <Empty/>
    #|  </Panel>
    #|  <Panel Gap="5"/>
    #|  <Mark>
    #|    <Circle Radius="1"/>
    #|  </Mark>
    #|  <Scores X1="High">
    #|    <x:Int32 x:Key="ann">3</x:Int32>
    #|  </Scores>
    #|  <Image Source="logo.png"/>
    #|  <Canvas>
    #|    <Image Source="other.png"/>
    #|  </Canvas>
    #|  <x:String>text</x:String>
    #|</Group>
  let value = shape(text)
  assert_true(
    value
    is Group(
      [
        Rectangle(width=2, height=3),
        Label("hi"),
        Line(1, 2),
        Bar("hi", width=2),
        Empty,
        Empty,
        Panel(id="root", gap=4, children=[Empty]),
        Panel(id="", gap=5, children=[]),
        Link(Some(Circle(radius=1))),
        Scores({ "ann": 3, .. }, x1=High),
        Picture({ source: "logo.png", }),
        Nested({ shapes: [Picture({ source: "other.png", })], }),
        Text("text"),
      ],
    ),
  )
  assert_eq(@xaml.to_text(value), text)
}

///|
test "enums in members" {
  let text =
    #|<Board xmlns="urn:shapes" Level="VeryHigh">
    #|  <Board.Frame>
    #|    <Circle Radius="1"/>
    #|  </Board.Frame>
    #|</Board>
  let board : ShapeBoard = @xaml.from_text(text)
  assert_true(
    board
    is { shape: Empty, frame: Some(Circle(radius=1)), level: Some(Highest), },
  )
  assert_eq(@xaml.to_text(board), text)
}

///|
test "problems of cases in documents" {
  let shape_failure = text => failure(text, () => ignore(shape(text)))
  inspect(
    shape_failure("<Rectangle xmlns='urn:shapes' Width='2'/>"),
    content=(
      #|cannot end the initialization of {urn:shapes}Rectangle: the member Height is required
      #|  at <Rectangle xmlns='urn:shapes' Width='2'/>
    ),
  )
  inspect(
    shape_failure("<Empty xmlns='urn:shapes'>a</Empty>"),
    content=(
      #|{urn:shapes}Empty has no content property
      #|  at a
    ),
  )
  inspect(
    shape_failure("<Level xmlns='urn:shapes'>Low</Level>"),
    content=(
      #|unknown type {urn:shapes}Level
      #|  at <Level xmlns='urn:shapes'>
    ),
  )
}

///|
test "a struct that is in two enums" {
  let text = "<Image xmlns=\"urn:shapes\" Source=\"a\"/>"
  let media : Media = @xaml.from_text(text)
  assert_true(media is Still({ source: "a", }))
  assert_eq(@xaml.to_text(media), text)
  assert_true(shape(text) is Picture({ source: "a", }))
}

///|
test "texts and elements" {
  let text =
    #|<Paragraph xmlns="urn:texts">a<Bold>b</Bold>c</Paragraph>
  let paragraph : Paragraph = @xaml.from_text(text)
  assert_true(paragraph.parts is [Text("a"), Bold([Text("b")]), Text("c")])
  let again : Paragraph = @xaml.from_text(@xaml.to_text(paragraph))
  assert_true(again.parts is [Text("a"), Bold([Text("b")]), Text("c")])
}

///|
/// The scenario "List of different elements" of the specification of codecs.
test "described types as cases" {
  let text =
    #|<Set xmlns="urn:figures" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
    #|  <Round Radius="1.5"/>
    #|  <Set/>
    #|  <x:String>hi</x:String>
    #|</Set>
  let figure : Figure = @xaml.from_text(text)
  assert_true(
    figure
    is Set(
      { shapes: [Round({ radius: 1.5, }), Set({ shapes: [], }), Text("hi")], },
    ),
  )
  assert_eq(@xaml.to_text(figure), text)
}

///|
/// The next number from 0 to `limit - 1`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 8) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] pick(state : Ref[UInt32], values : Array[T]) -> T {
  values[random(state, values.length())]
}

///|
/// Shapes of all cases, with the same value at several places.
fn random_shapes(state : Ref[UInt32]) -> Shape {
  let made = []
  let images : Array[Image] = [{ source: "a", }, { source: "a", }]
  let some_made = () => Array::makei(random(state, 4), _ => pick(state, made))
  for i in 0..<=random(state, 14) {
    // The first shapes have no others in them.
    let number = random(state, 4).to_double() / 2
    made.push(
      match random(state, if i < 3 { 7 } else { 12 }) {
        0 => Empty
        1 => Rectangle(width=number, height=1)
        2 => Circle(radius=number)
        3 => Label(pick(state, ["", "a", " b ", "{c}"]))
        4 => Line(number, 2)
        5 => Picture(pick(state, images))
        6 =>
          Scores(
            if random(state, 2) == 0 {
              Map([])
            } else {
              { "ann": i }
            },
            x1=pick(state, [Priority::Low, High]),
          )
        7 =>
          Link(
            if random(state, 3) == 0 {
              None
            } else {
              Some(pick(state, made))
            },
          )
        8 => Nested({ shapes: some_made(), })
        9 | 10 =>
          Panel(
            id=if random(state, 2) == 0 { "n\{i}" } else { "" },
            gap=pick(state, [4, 5]),
            children=some_made(),
          )
        _ => Group(some_made())
      },
    )
  }
  Group(made)
}

///|
/// Raise an error unless the two graphs have equal shapes, and one shape or image wherever the other has one.
fn expect_same_shapes(
  actual : Shape,
  expected : Shape,
  message : String,
) -> Unit raise {
  let pairs = [(actual, expected)]
  let seen : Array[(Shape, Shape)] = []
  let seen_images : Array[(Image, Image)] = []
  let seen_canvases : Array[(Canvas, Canvas)] = []
  let push_all = (a : Array[Shape], b : Array[Shape]) => {
    assert_eq(a.length(), b.length(), msg=message)
    for i, shape in a {
      pairs.push((shape, b[i]))
    }
  }
  while pairs.pop() is Some((a, b)) {
    match (a, b) {
      (Empty, Empty) => continue
      // The objects of inline cases are their values.
      (Picture(a), Picture(b)) => {
        assert_eq(a.source, b.source, msg=message)
        for pair in seen_images {
          assert_eq(
            physical_equal(pair.0, a),
            physical_equal(pair.1, b),
            msg=message,
          )
        }
        seen_images.push((a, b))
        continue
      }
      (Nested(a), Nested(b)) => {
        let mut known = false
        for pair in seen_canvases {
          let same = physical_equal(pair.0, a)
          assert_eq(same, physical_equal(pair.1, b), msg=message)
          known = known || same
        }
        if !known {
          seen_canvases.push((a, b))
          push_all(a.shapes, b.shapes)
        }
        continue
      }
      _ => ()
    }
    let mut known = false
    for pair in seen {
      let same = physical_equal(pair.0, a)
      assert_eq(same, physical_equal(pair.1, b), msg=message)
      known = known || same
    }
    guard !known else { continue }
    seen.push((a, b))
    match (a, b) {
      (Rectangle(width=a, height=c), Rectangle(width=b, height=d))
      | (Line(a, c), Line(b, d)) => assert_eq((a, c), (b, d), msg=message)
      (Circle(radius=a), Circle(radius=b)) => assert_eq(a, b, msg=message)
      (Label(a), Label(b)) => assert_eq(a, b, msg=message)
      (Scores(a, x1=c), Scores(b, x1=d)) => {
        assert_eq(a, b, msg=message)
        assert_eq(c, d, msg=message)
      }
      (Link(None), Link(None)) => ()
      (Link(Some(a)), Link(Some(b))) => pairs.push((a, b))
      (
        Panel(id=a, gap=gap_a, children=children_a),
        Panel(id=b, gap=gap_b, children=children_b),
      ) => {
        assert_true(
          a == b || (b == "" && a.has_prefix("__ReferenceID")),
          msg=message,
        )
        assert_eq(gap_a, gap_b, msg=message)
        push_all(children_a, children_b)
      }
      (Group(a), Group(b)) => push_all(a, b)
      _ => fail(message)
    }
  }
}

///|
test "random shapes" {
  let mut with_references = 0
  for seed in 1U..<500 {
    let value = random_shapes(Ref(seed))
    let text = @xaml.to_text(value)
    if text.contains("x:Reference") {
      with_references += 1
    }
    expect_same_shapes(shape(text), value, "seed \{seed}: \{text}")
  }
  assert_true(with_references > 100)
}
