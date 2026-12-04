// Random values of described types: each of them is the same after writing and reading.

///|
/// One member for each type of the XAML language that has a codec.
#derive(Debug)
priv struct Primitives {
  bool : Bool
  byte : Byte
  int16 : Int16
  int32 : Int32
  int64 : Int64
  float : Float
  double : Double
  char : Char
  string : String
  decimal : @schema.XamlDecimal
  time_span : @schema.XamlTimeSpan
  uri : @schema.XamlUri
  optional : String?
  doubles : Array[Double]
  priorities : Array[TaskPriority?]
  decimals : Map[@schema.XamlDecimal, Int64?]
  chars : Map[Char, @schema.XamlTimeSpan]
}

///|
let primitives_key : @xaml.XamlKey[Primitives] = @xaml.XamlKey::new(
  "urn:tasks", "Primitives",
)

///|
impl @xaml.Xaml for Primitives with fn xaml_codec() {
  primitives_key.object(t => {
    let bool = t.add_member("Bool", it => it.bool)
    let byte = t.add_member("Byte", it => it.byte, default=b'\x05')
    let int16 = t.add_member("Int16", it => it.int16)
    let int32 = t.add_member("Int32", it => it.int32, default=-1)
    let int64 = t.add_member("Int64", it => it.int64)
    let float = t.add_member("Float", it => it.float)
    let double = t.add_member(
      "Double",
      it => it.double,
      default=@double.not_a_number,
    )
    let char = t.add_member("Char", it => it.char)
    let string = t.add_member(
      "String",
      it => it.string,
      default="text",
      content=true,
    )
    let decimal = t.add_member("Decimal", it => it.decimal)
    let time_span = t.add_member("TimeSpan", it => it.time_span)
    let uri = t.add_member("Uri", it => it.uri)
    let optional = t.add_member("Optional", it => it.optional)
    let doubles = t.add_list("Doubles", it => it.doubles)
    let priorities = t.add_list("Priorities", it => it.priorities)
    let decimals = t.add_map("Decimals", it => it.decimals)
    let chars = t.add_map("Chars", it => it.chars)
    m => {
      bool: m.get(bool),
      byte: m.get(byte),
      int16: m.get(int16),
      int32: m.get(int32),
      int64: m.get(int64),
      float: m.get(float),
      double: m.get(double),
      char: m.get(char),
      string: m.get(string),
      decimal: m.get(decimal),
      time_span: m.get(time_span),
      uri: m.get(uri),
      optional: m.get(optional),
      doubles: m.get(doubles),
      priorities: m.get(priorities),
      decimals: m.get(decimals),
      chars: m.get(chars),
    }
  })
}

///|
fn[T] pick(state : Ref[UInt32], values : Array[T]) -> T {
  values[@fixtures.random(state, values.length())]
}

///|
fn random_int64(state : Ref[UInt32]) -> Int64 {
  let high = @fixtures.random(state, 0x7FFFFFFF).to_int64()
  let low = @fixtures.random(state, 0x7FFFFFFF).to_int64()
  let number = (high << 33) ^ low
  pick(state, [
    number,
    number >> 40,
    -1L,
    0L,
    @int64.MAX_VALUE,
    @int64.MIN_VALUE,
  ])
}

///|
fn random_double(state : Ref[UInt32]) -> Double {
  pick(state, [
    random_int64(state).reinterpret_as_double(),
    random_int64(state).to_double() / 1024.0,
    @double.not_a_number,
    @double.infinity,
    @double.neg_infinity,
    @double.max_value,
    @double.min_positive,
    0.0,
  ])
}

///|
fn random_char(state : Ref[UInt32]) -> Char {
  pick(state, [
    'a', ' ', '\n', '\t', '<', '&', '"', '\'', '{', '}', ',', 'é', '\u{FFFD}', '\u{E000}',
  ])
}

///|
fn random_text(state : Ref[UInt32]) -> String {
  let builder = StringBuilder()
  for _ in 0..<@fixtures.random(state, 6) {
    builder.write_char(
      if @fixtures.random(state, 8) == 0 {
        '😀'
      } else {
        random_char(state)
      },
    )
  }
  builder.to_string()
}

///|
fn random_decimal(state : Ref[UInt32]) -> @schema.XamlDecimal raise {
  @schema.XamlDecimal::new(
    @bigint.BigInt::from_int64(random_int64(state)),
    @fixtures.random(state, 29),
  )
}

///|
fn random_time_span(state : Ref[UInt32]) -> @schema.XamlTimeSpan {
  @schema.XamlTimeSpan::new(random_int64(state))
}

///|
fn random_primitives(state : Ref[UInt32]) -> Primitives raise {
  let doubles = []
  for _ in 0..<@fixtures.random(state, 4) {
    doubles.push(random_double(state))
  }
  let priorities = []
  for _ in 0..<@fixtures.random(state, 4) {
    priorities.push(pick(state, [None, Some(TaskPriority::Low), Some(High)]))
  }
  let decimals = Map([])
  for _ in 0..<@fixtures.random(state, 4) {
    decimals[random_decimal(state)] = pick(state, [
      None,
      Some(random_int64(state)),
    ])
  }
  let chars = Map([])
  for _ in 0..<@fixtures.random(state, 4) {
    chars[random_char(state)] = random_time_span(state)
  }
  {
    bool: pick(state, [true, false]),
    byte: @fixtures.random(state, 256).to_byte(),
    int16: Int16::from_int64(random_int64(state)),
    int32: random_int64(state).to_int(),
    int64: random_int64(state),
    float: pick(state, [
      Float::reinterpret_from_int(random_int64(state).to_int()),
      Float::from_double(random_double(state)),
    ]),
    double: random_double(state),
    char: random_char(state),
    string: random_text(state),
    decimal: random_decimal(state),
    time_span: random_time_span(state),
    uri: @schema.XamlUri::parse(
      pick(state, ["http://example.org/a?b=c&d", "a/b.xaml", "/", ""]),
    ),
    optional: pick(state, [None, Some(""), Some(random_text(state))]),
    doubles,
    priorities,
    decimals,
    chars,
  }
}

///|
test "random primitives" {
  for seed in 1U..<400 {
    let value = random_primitives(Ref(seed))
    let text = @xaml.to_text(value)
    let again : Primitives = @xaml.from_text(text)
    // NaN does not equal itself, but its text does.
    assert_eq(
      @debug.to_string(again),
      @debug.to_string(value),
      msg="seed \{seed}: \{text}",
    )
  }
}

///|
/// The same task at two places is one object. The graph has no circle, because each task has only earlier ones.
fn random_tasks(state : Ref[UInt32]) -> WorkItem {
  let made = []
  let count = 1 + @fixtures.random(state, 12)
  for i in 0..<count {
    let earlier = () => pick(state, made)
    let after = if i > 0 && @fixtures.random(state, 2) == 0 {
      Some(earlier())
    } else {
      None
    }
    let tasks = []
    if i > 0 {
      for _ in 0..<@fixtures.random(state, 4) {
        tasks.push(earlier())
      }
    }
    made.push(
      work_item(
        // Few titles, so that different tasks have equal members.
        pick(state, ["a", "b"]),
        id=if @fixtures.random(state, 3) == 0 { "n\{i}" } else { "" },
        done=pick(state, [true, false]),
        after?,
        tasks~,
      ),
    )
  }
  made[count - 1]
}

///|
/// Raise an error unless the two graphs have equal tasks, and one task wherever the other has one. A task without a name can
/// have a generated one in `actual`.
fn expect_same_tasks(
  actual : WorkItem,
  expected : WorkItem,
  message : String,
) -> Unit raise {
  let pairs = [(actual, expected)]
  let seen : Array[(WorkItem, WorkItem)] = []
  while pairs.pop() is Some((a, b)) {
    let known = seen
      .iter()
      .filter(pair => physical_equal(pair.0, a) || physical_equal(pair.1, b))
      .head()
    if known is Some((c, d)) {
      assert_true(physical_equal(a, c) && physical_equal(b, d), msg=message)
      continue
    }
    seen.push((a, b))
    assert_true(
      a.id == b.id || (b.id == "" && a.id.has_prefix("__ReferenceID")),
      msg=message,
    )
    assert_eq(a.title, b.title, msg=message)
    assert_eq(a.done, b.done, msg=message)
    assert_eq(a.tasks.length(), b.tasks.length(), msg=message)
    for i, task in a.tasks {
      pairs.push((task, b.tasks[i]))
    }
    match (a.after, b.after) {
      (Some(a), Some(b)) => pairs.push((a, b))
      (None, None) => ()
      _ => fail(message)
    }
  }
}

///|
test "random tasks" {
  let mut with_references = 0
  for seed in 1U..<400 {
    let value = random_tasks(Ref(seed))
    let text = @xaml.to_text(value)
    if text.contains("x:Reference") {
      with_references += 1
    }
    let again : WorkItem = @xaml.from_text(text)
    expect_same_tasks(again, value, "seed \{seed}: \{text}")
  }
  assert_true(with_references > 100)
}

///|
/// Figures of all cases, with the same value at several places as in `random_tasks`.
fn random_figures(state : Ref[UInt32]) -> Drawing {
  let made = []
  let count = 1 + @fixtures.random(state, 12)
  for i in 0..<count {
    let circle = Circle::{ radius: pick(state, [1.0, 2.0]), }
    // The first figures have no others in them.
    let kinds = if i < 3 { 5 } else { 8 }
    made.push(
      match @fixtures.random(state, kinds) {
        0 => Drawing::Empty
        1 => Circle(radius=circle.radius)
        2 => Line(circle.radius, pick(state, [0.0, 1.0]))
        3 => Text(random_text(state))
        4 => Round(circle)
        5 =>
          Named(
            id=if @fixtures.random(state, 2) == 0 { "n\{i}" } else { "" },
            next=if @fixtures.random(state, 4) == 0 {
              None
            } else {
              Some(pick(state, made))
            },
          )
        _ =>
          Group(
            Array::makei(@fixtures.random(state, 5), _ => pick(state, made)),
          )
      },
    )
  }
  Group(made)
}

///|
/// Raise an error unless the two graphs have equal figures, and one figure wherever the other has one.
fn expect_same_figures(
  actual : Drawing,
  expected : Drawing,
  message : String,
) -> Unit raise {
  let pairs = [(actual, expected)]
  let seen : Array[(Drawing, Drawing)] = []
  let circles : Array[(Circle, Circle)] = []
  while pairs.pop() is Some((a, b)) {
    match (a, b) {
      (Empty, Empty) => continue
      (Text(a), Text(b)) => {
        assert_eq(a, b, msg=message)
        continue
      }
      (Round(a), Round(b)) => {
        assert_eq(a.radius, b.radius, msg=message)
        for pair in circles {
          assert_eq(
            physical_equal(pair.0, a),
            physical_equal(pair.1, b),
            msg=message,
          )
        }
        circles.push((a, b))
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
    if known {
      continue
    }
    seen.push((a, b))
    match (a, b) {
      (Circle(radius=a), Circle(radius=b)) => assert_eq(a, b, msg=message)
      (Line(a, c), Line(b, d)) => assert_eq((a, c), (b, d), msg=message)
      (Named(id=a, next=c), Named(id=b, next=d)) => {
        assert_true(
          a == b || (b == "" && a.has_prefix("__ReferenceID")),
          msg=message,
        )
        match (c, d) {
          (Some(c), Some(d)) => pairs.push((c, d))
          (None, None) => ()
          _ => fail(message)
        }
      }
      (Group(a), Group(b)) => {
        assert_eq(a.length(), b.length(), msg=message)
        for i, figure in a {
          pairs.push((figure, b[i]))
        }
      }
      _ => fail(message)
    }
  }
}

///|
test "random figures" {
  let mut with_references = 0
  for seed in 1U..<800 {
    let value = random_figures(Ref(seed))
    let text = @xaml.to_text(value)
    if text.contains("x:Reference") {
      with_references += 1
    }
    let again : Drawing = @xaml.from_text(text)
    expect_same_figures(again, value, "seed \{seed}: \{text}")
  }
  assert_true(with_references > 100)
}

///|
/// A document with the tasks `0` to `count - 1`, in which the task 0 is the root and each one is in an earlier one. The result has
/// the tasks that each one needs: those in it, in document order, and the one in `After`.
fn random_task_document(
  state : Ref[UInt32],
  count : Int32,
) -> (String, Array[Array[Int32]]) {
  let children : Array[Array[(Int32, Bool)]] = Array::makei(count, _ => [])
  for i in 1..<count {
    children[@fixtures.random(state, i)].push((i, false))
  }
  for _ in 0..<@fixtures.random(state, 3) {
    children[@fixtures.random(state, count)].push(
      (@fixtures.random(state, count), true),
    )
  }
  let needs = children.map(items => items.map(item => item.0))
  let after = Array::makei(count, i => {
    if i > 0 && @fixtures.random(state, 3) == 0 {
      let other = @fixtures.random(state, count)
      needs[i].push(other)
      Some(other)
    } else {
      None
    }
  })
  let builder = StringBuilder()
  // The start tag of a task, or a text.
  let work : Array[Result[Int32, String]] = [Ok(0)]
  while work.pop() is Some(next) {
    match next {
      Err(text) => builder.write_string(text)
      Ok(i) => {
        let names = if i == 0 { " \{namespaces}" } else { "" }
        let reference = match after[i] {
          Some(other) => " After='{x:Reference t\{other}}'"
          None => ""
        }
        builder.write_string("<Task\{names} Id='t\{i}' Title='t'\{reference}>")
        work.push(Err("</Task>"))
        for item in children[i].rev() {
          work.push(
            if item.1 {
              Err("<x:Reference>t\{item.0}</x:Reference>")
            } else {
              Ok(item.0)
            },
          )
        }
      }
    }
  }
  (builder.to_string(), needs)
}

///|
/// Whether a task needs itself, by removing the tasks that need no others until none is left or nothing changes.
fn has_circle(needs : Array[Array[Int32]]) -> Bool {
  let done = Array::make(needs.length(), false)
  let mut changed = true
  while changed {
    changed = false
    for i, others in needs {
      if !done[i] && others.iter().all(other => done[other]) {
        done[i] = true
        changed = true
      }
    }
  }
  done.contains(false)
}

///|
test "random references" {
  let mut circles = 0
  let mut forward = 0
  for seed in 1U..<1500 {
    let state = Ref(seed)
    let (text, needs) = random_task_document(
      state,
      2 + @fixtures.random(state, 7),
    )
    if has_circle(needs) {
      circles += 1
      assert_true(
        read_failure(text).contains("in a circle of references\n  at <Task"),
        msg="seed \{seed}: \{text}",
      )
      continue
    }
    let root : WorkItem = @xaml.from_text(text)
    let found : Array[WorkItem?] = Array::make(needs.length(), None)
    let work = [(0, root)]
    while work.pop() is Some((i, task)) {
      if found[i] is Some(known) {
        assert_true(physical_equal(known, task), msg="seed \{seed}: \{text}")
        continue
      }
      found[i] = Some(task)
      assert_eq(task.id, "t\{i}")
      let others = task.tasks.copy()
      if task.after is Some(after) {
        others.push(after)
      }
      assert_eq(others.length(), needs[i].length(), msg="seed \{seed}: \{text}")
      for k, other in others {
        if needs[i][k] > i + 1 {
          forward += 1
        }
        work.push((needs[i][k], other))
      }
    }
  }
  assert_true(circles > 200)
  assert_true(forward > 1000)
}
