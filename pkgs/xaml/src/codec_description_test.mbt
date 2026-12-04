// Descriptions that cannot work, and two that only look like it.

///|
/// A type whose codec each test gives.
priv struct Described {
  number : Int32
}

///|
let described_codec : Ref[() -> @xaml.XamlCodec[Described]] = Ref(() => {
  abort("a test gives the codec")
})

///|
impl @xaml.Xaml for Described with fn xaml_codec() {
  (described_codec.val)()
}

///|
/// The error of reading and writing a `Described` with the members that `describe` adds. The document has none of them.
fn description_failure(
  describe : (@xaml.XamlObjectType[Described]) -> Unit,
) -> String raise {
  let key : @xaml.XamlKey[Described] = @xaml.XamlKey::new(
    "urn:tasks", "Described",
  )
  described_codec.val = () => {
    key.object(t => {
      describe(t)
      _ => { number: 0, }
    })
  }
  let reading = failure("", () => {
    let _ : Described = @xaml.from_text("<Described xmlns='urn:tasks'/>")
  })
  assert_eq(write_failure({ number: 1, }), reading)
  reading
}

///|
fn number_of(it : Described) -> Int32 {
  it.number
}

///|
test "two members with one name" {
  inspect(
    description_failure(t => {
      ignore(t.add_member("Title", number_of))
      ignore(t.add_member("Title", number_of))
    }),
    content=(
      #|CodecError: wrong descriptions of types: type {urn:tasks}Described registers member Title more than once
    ),
  )
}

///|
test "two contents and two names" {
  inspect(
    description_failure(t => {
      ignore(
        t.add_list(
          "First",
          (_ : Described) => ([] : Array[Int32]),
          content=true,
        ),
      )
      ignore(t.add_member("Second", number_of, content=true))
      ignore(t.add_name("Id", _ => ""))
      ignore(t.add_name("Name", _ => ""))
    }),
    content=(
      #|CodecError: wrong descriptions of types: the member Second of {urn:tasks}Described: the content is already First; the member Name of {urn:tasks}Described: the name is already Id
    ),
  )
}

///|
test "an optional of an optional" {
  inspect(
    description_failure(t => {
      ignore(t.add_member("Limit", (_ : Described) => (None : Int32??)))
      ignore(t.add_list("Limits", (_ : Described) => ([] : Array[Int32??])))
    }),
    content=(
      #|CodecError: wrong descriptions of types: the member Limit of {urn:tasks}Described: an optional value cannot be optional again, because XAML has one null; the member Limits of {urn:tasks}Described: an optional value cannot be optional again, because XAML has one null
    ),
  )
  inspect(
    failure("", () => {
      let _ : Int32?? = @xaml.from_text("<x:Null \{namespaces}/>")
    }),
    content=(
      #|CodecError: wrong descriptions of types: an optional value cannot be optional again, because XAML has one null
    ),
  )
}

///|
impl Eq for Circle with fn equal(self, other) {
  self.radius == other.radius
}

///|
impl Hash for Circle with fn hash_combine(self, hasher) {
  hasher.combine(self.radius)
}

///|
test "map keys without a text" {
  inspect(
    description_failure(t => {
      ignore(
        t.add_map("Names", (_ : Described) => (Map([]) : Map[Circle, String])),
      )
      ignore(
        t.add_map("Counts", (_ : Described) => (Map([]) : Map[Int32?, String])),
      )
    }),
    content=(
      #|CodecError: wrong descriptions of types: the member Names of {urn:tasks}Described: a key needs a text, which values of the type {urn:shapes}Circle do not have; the member Counts of {urn:tasks}Described: a key cannot be optional
    ),
  )
}

///|
test "a default that XAML cannot hold" {
  inspect(
    description_failure(t => {
      ignore(
        t.add_member(
          "Priority",
          (_ : Described) => TaskPriority::High,
          default=Unnamed,
        ),
      )
    }),
    content=(
      #|CodecError: wrong descriptions of types: the member Priority of {urn:tasks}Described: the default: the value has no name in {urn:tasks}Priority
    ),
  )
}

///|
/// Another type with the XAML name of `Circle`.
priv struct OtherCircle {
  radius : Double
}

///|
let other_circle_key : @xaml.XamlKey[OtherCircle] = @xaml.XamlKey::new(
  "urn:shapes", "Circle",
)

///|
impl @xaml.Xaml for OtherCircle with fn xaml_codec() {
  other_circle_key.object(t => {
    let radius = t.add_member("Radius", it => it.radius)
    m => { radius: m.get(radius), }
  })
}

///|
test "two types with one name" {
  inspect(
    description_failure(t => {
      ignore(t.add_member("First", (_ : Described) => (None : Circle?)))
      ignore(t.add_member("Second", (_ : Described) => (None : OtherCircle?)))
    }),
    content=(
      #|CodecError: wrong descriptions of types: {urn:shapes}Circle has two keys: each key needs a name of its own and a top-level `let`
    ),
  )
}

///|
test "a key that a function makes again" {
  described_codec.val = () => {
    let key : @xaml.XamlKey[Described] = @xaml.XamlKey::new(
      "urn:tasks", "Described",
    )
    key.object(t => {
      let number = t.add_member("Number", number_of)
      let inner = t.add_member("Inner", (_ : Described) => (None : Described?))
      m => {
        ignore(m.get(inner))
        { number: m.get(number), }
      }
    })
  }
  inspect(
    write_failure({ number: 1, }),
    content=(
      #|CodecError: wrong descriptions of types: {urn:tasks}Described has two keys: each key needs a name of its own and a top-level `let`
    ),
  )
}

///|
/// A choice whose cases each test gives.
priv enum Chosen {
  Chosen
}

///|
let chosen_cases : Ref[(@xaml.XamlChoice[Chosen]) -> Unit] = Ref(_ => ())

///|
impl @xaml.Xaml for Chosen with fn xaml_codec() {
  @xaml.XamlCodec::choice(c => (chosen_cases.val)(c))
}

///|
fn choice_failure(describe : (@xaml.XamlChoice[Chosen]) -> Unit) -> String {
  chosen_cases.val = describe
  failure("", () => {
    let _ : Chosen = @xaml.from_text("<x:String \{namespaces}/>")
  })
}

///|
test "cases that cannot be told apart" {
  inspect(
    choice_failure(c => {
      c.add_case((_ : String) => Chosen, _ => None)
      c.add_case((_ : String) => Chosen, _ => None)
      // The choice `Shape` takes texts too.
      c.add_case((_ : Shape) => Chosen, _ => None)
    }),
    content=(
      #|CodecError: wrong descriptions of types: two cases of a choice have the type {http://schemas.microsoft.com/winfx/2006/xaml}String, so an object cannot select one
    ),
  )
}

///|
test "an optional case" {
  inspect(
    choice_failure(c => c.add_case((_ : String?) => Chosen, _ => None)),
    content=(
      #|CodecError: wrong descriptions of types: a case of a choice cannot have optional values of the type {http://schemas.microsoft.com/winfx/2006/xaml}String
    ),
  )
}

///|
test "a choice that has itself as a case" {
  inspect(
    choice_failure(c => {
      c.add_case((_ : Chosen) => Chosen, _ => None)
      c.add_case((_ : Chosen) => Chosen, _ => None)
    }),
    content=(
      #|CodecError: wrong descriptions of types: a choice has itself as a case
    ),
  )
}

///|
/// An enum with one case for all shapes and one for numbers.
priv enum ShapeOrNumber {
  Shape(Shape)
  Number(Int32)
}

///|
impl @xaml.Xaml for ShapeOrNumber with fn xaml_codec() {
  @xaml.XamlCodec::choice(c => {
    c.add_case(it => ShapeOrNumber::Shape(it), it => {
      if it is Shape(x) {
        Some(x)
      } else {
        None
      }
    })
    c.add_case(it => ShapeOrNumber::Number(it), it => {
      if it is Number(x) {
        Some(x)
      } else {
        None
      }
    })
  })
}

///|
test "a choice as a case of another one" {
  let value = ShapeOrNumber::Shape(Circle({ radius: 2, }))
  let again : ShapeOrNumber = @xaml.from_text(@xaml.to_text(value))
  assert_true(again is Shape(Circle({ radius: 2, })))
  let again : ShapeOrNumber = @xaml.from_text(
    @xaml.to_text(ShapeOrNumber::Number(3)),
  )
  assert_true(again is Number(3))
}

///|
/// A choice whose codec is made once.
priv enum Mark {
  Circle(Circle)
  Text(String)
}

///|
let mark_codec : @xaml.XamlCodec[Mark] = @xaml.XamlCodec::choice(c => {
  c.add_case(it => Mark::Circle(it), it => {
    if it is Circle(x) {
      Some(x)
    } else {
      None
    }
  })
  c.add_case(it => Mark::Text(it), it => {
    if it is Text(x) {
      Some(x)
    } else {
      None
    }
  })
})

///|
impl @xaml.Xaml for Mark with fn xaml_codec() {
  mark_codec
}

///|
priv struct MarkHolder {
  marks : Array[Mark]
}

///|
/// The codec of a holder with the XAML name that a test gives, so each name is a root with a context of its own.
let holder_key : Ref[@xaml.XamlKey[MarkHolder]] = Ref(
  @xaml.XamlKey::new("urn:shapes", "Unused"),
)

///|
impl @xaml.Xaml for MarkHolder with fn xaml_codec() {
  holder_key.val.object(t => {
    let marks = t.add_list("Marks", it => it.marks, content=true)
    m => { marks: m.get(marks), }
  })
}

///|
test "one choice in the contexts of several roots" {
  for name in ["First", "Second"] {
    holder_key.val = @xaml.XamlKey::new("urn:shapes", name)
    let text = @xaml.to_text({
      marks: [Circle({ radius: 1, }), Mark::Text("a")],
    })
    let again : MarkHolder = @xaml.from_text(text)
    assert_true(again.marks is [Circle({ radius: 1, }), Text("a")])
  }
  let again : Mark = @xaml.from_text(
    @xaml.to_text(Mark::Circle({ radius: 2, })),
  )
  assert_true(again is Circle({ radius: 2, }))
}
