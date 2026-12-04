///|
test "names that the code could use itself" {
  let text = "<Names xmlns=\"urn:names\" AB1=\"14\" Content=\"9\" Default=\"8\" DueDate=\"13\" It=\"3\" Key=\"4\" M=\"2\" MT=\"7\" Members=\"6\" Name=\"10\" Object=\"5\" Self=\"15\" StoryPoints=\"12\" T=\"1\" Xaml=\"11\"/>"
  let names : Names = @xaml.from_text(text)
  assert_true(
    names
    is {
      t: 1,
      m: 2,
      it: 3,
      key: 4,
      object: 5,
      members: 6,
      m_t: 7,
      default: 8,
      content: 9,
      name: "10",
      xaml: 11,
      story_points: 12,
      dueDate: 13,
      _a__b1: 14,
      self: 15,
    },
  )
  assert_eq(@xaml.to_text(names), text)
}

///|
test "types of every visibility" {
  let key = { field: 1, secret: "s", }
  key.increase()
  let text = @xaml.to_text(key)
  inspect(text, content="<Other xmlns=\"urn:names\" Field=\"2\" Secret=\"s\"/>")
  let key : Key = @xaml.from_text(text)
  assert_true(key is { field: 2, secret: "s", })
  let text = @xaml.to_text({ at: 1, })
  inspect(text, content="<Private xmlns=\"urn:names\" Place=\"1\"/>")
  let value : Private = @xaml.from_text(text)
  assert_eq(value.at, 1)
  assert_eq(private_again(2), 2)
  let text = @xaml.to_text(Empty::{ })
  inspect(text, content="<Empty xmlns=\"urn:names\"/>")
  let _ : Empty = @xaml.from_text(text)
  let value : Abstract = @xaml.from_text("<Abstract xmlns='urn:names'/>")
  assert_true(value.some is None)
}

///|
test "cases with the names of other constructors" {
  let text =
    #|<Ok xmlns="urn:names">
    #|  <Some Item="1"/>
    #|</Ok>
  let value : Maybe = @xaml.from_text(text)
  assert_true(value is Ok(Some(1)))
  assert_eq(@xaml.to_text(value), text)
  let value : Maybe = @xaml.from_text("<None xmlns='urn:names'/>")
  assert_true(value is Maybe::None)
  let value : Maybe = @xaml.from_text("<Err xmlns='urn:names'>x</Err>")
  assert_true(value is Err(Option::Some("x")))
  inspect(
    @xaml.to_text(Maybe::Err(Option::None)),
    content=(
      #|<Err xmlns="urn:names"/>
    ),
  )
}

///|
test "labels that the code could use itself" {
  let text =
    #|<Labels xmlns="urn:names" Cases="7" It="3" Item1="10" Key="4" M="2" Members="6" Object="5" T="1" X="8" X1="9"/>
  let value : Labels = @xaml.from_text(text)
  assert_true(
    value
    is Labels(
      t=1,
      m=2,
      it=3,
      key=4,
      object=5,
      members=6,
      cases=7,
      x=8,
      x1=9,
      item1=10,
    ),
  )
  assert_eq(@xaml.to_text(value), text)
  let text = "<Two xmlns=\"urn:names\" Item1=\"1\" Item2=\"2\" X1=\"3\" X2=\"4\"/>"
  let value : Labels = @xaml.from_text(text)
  assert_true(value is Two(1, 2, x1=3, x2=4))
  assert_eq(@xaml.to_text(value), text)
  let text = "<One xmlns=\"urn:names\" Item=\"1\" X=\"2\"/>"
  let value : Labels = @xaml.from_text(text)
  assert_true(value is One(1, x=2))
  assert_eq(@xaml.to_text(value), text)
}

///|
test "enums of other forms" {
  let text = "<Counter xmlns=\"urn:names\" Count=\"1\"/>"
  let value : Counter = @xaml.from_text(text)
  let Counter(count~) = value
  assert_eq(count, 1)
  assert_eq(@xaml.to_text(value), text)
  assert_eq(hidden_again(3), 3)
  assert_eq(hidden_again(0), 0)
}
