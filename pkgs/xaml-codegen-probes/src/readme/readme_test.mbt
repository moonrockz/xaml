// The documents of the README of moonrockz/xaml-codegen.

///|
test "tasks" {
  let text =
    #|<Task xmlns="urn:tasks" Title="Release">
    #|  <Task Done="True" Title="Publish"/>
    #|</Task>
  let release : @readme.Task = @xaml.from_text(text)
  assert_true(
    release
    is { title: "Release", tasks: [{ title: "Publish", done: true, .. }], .. },
  )
  assert_eq(@xaml.to_text(release), text)
}

///|
test "shapes" {
  let text =
    #|<Group xmlns="urn:shapes">
    #|  <Circle Radius="1.5"/>
    #|  <Rectangle Width="2"/>
    #|  <Line Item1="3" Item2="4"/>
    #|  <Text>hi</Text>
    #|  <Image Source="logo.png"/>
    #|  <Empty/>
    #|</Group>
  let shape : @readme.Shape = @xaml.from_text(text)
  assert_true(
    shape
    is Group(
      [
        Circle(radius=1.5),
        Rectangle(width=2, height=1),
        Line(3, 4),
        Label("hi"),
        Picture({ source: "logo.png", }),
        Empty,
      ],
    ),
  )
  assert_eq(@xaml.to_text(shape), text)
}
