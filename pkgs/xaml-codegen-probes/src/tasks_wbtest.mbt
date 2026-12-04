// The documents of the specification of codecs, with generated implementations.

///|
/// The message and the place in `text` of the error that `run` raises.
fn failure(text : String, run : () -> Unit raise) -> String {
  try run() catch {
    @nodes.XamlWriteError::InvalidNode(message~, span=Some(span), ..) => {
      let place = text[span.start.offset:span.end.offset]
      "\{message}\n  at \{place}"
    }
    error => "another error: \{error}"
  } noraise {
    _ => "no error"
  }
}

///|
fn read_failure(text : String) -> String {
  failure(text, () => {
    let _ : WorkItem = @xaml.from_text(text)
  })
}

///|
test "a struct" {
  let release : WorkItem = @xaml.from_text(
    "<Task xmlns='urn:tasks' Title='Release'><Task Title='Publish' Done='True'/></Task>",
  )
  assert_eq(release.title, "Release")
  assert_false(release.done)
  assert_true(release.after is None)
  assert_true(release.tasks is [{ title: "Publish", done: true, .. }])
}

///|
test "every member" {
  let text =
    #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Id="r" At="1,2" Done="True" Priority="High" Title="Release">
    #|  <Task.Owners>
    #|    <x:Int32 x:Key="ann">3</x:Int32>
    #|  </Task.Owners>
    #|  <Task.Tags>
    #|    <x:String>a</x:String>
    #|    <x:String>b</x:String>
    #|  </Task.Tags>
    #|  <Task Id="docs" Title=""/>
    #|  <Task After="{x:Reference docs}" Title="Publish"/>
    #|</Task>
  let release : WorkItem = @xaml.from_text(text)
  guard release
    is {
      id: "r",
      done: true,
      priority: High,
      at: Some({ x: 1, y: 2, }),
      tags: ["a", "b"],
      owners: { "ann": 3, .. },
      tasks: [docs, { after: Some(after), .. }],
      ..
    } else {
    fail("other members")
  }
  assert_true(physical_equal(docs, after))
  assert_eq(@xaml.to_text(release), text)
}

///|
test "a shared value without a name" {
  let shared = {
    id: "",
    title: "s",
    done: false,
    priority: Low,
    at: None,
    after: None,
    tags: [],
    owners: Map([]),
    tasks: [],
  }
  inspect(
    @xaml.to_text({
      ..shared,
      title: "r",
      after: Some(shared),
      tasks: [shared, { ..shared, title: "s", }],
    }),
    content=(
      #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="r">
      #|  <Task.After>
      #|    <Task x:Name="__ReferenceID0" Title="s"/>
      #|  </Task.After>
      #|  <x:Reference>__ReferenceID0</x:Reference>
      #|  <Task Title="s"/>
      #|</Task>
    ),
  )
}

///|
test "problems of documents" {
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a'><Task Done='True'/></Task>"),
    content=(
      #|cannot end the initialization of {urn:tasks}Task: the member Title is required
      #|  at <Task Done='True'/>
    ),
  )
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
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a' Priority='Mid'/>"),
    content=(
      #|cannot convert "Mid" for the member Priority of {urn:tasks}Task: "Mid" is not a value of {urn:tasks}Priority: "Mid" is not one of its names
      #|  at Mid
    ),
  )
  inspect(
    read_failure("<Task xmlns='urn:tasks' Title='a' At='1'/>"),
    content=(
      #|cannot convert "1" for the member At of {urn:tasks}Task: a point is two numbers
      #|  at 1
    ),
  )
}

///|
test "defaults" {
  let settings : Settings = @xaml.from_text("<Settings xmlns='urn:tasks'/>")
  @debug.debug_inspect(
    settings,
    content=(
      #|{
      #|  bool: true,
      #|  priority: High,
      #|  other_priority: Some(High),
      #|  byte: 0xff,
      #|  int16: -32768,
      #|  int: -2147483648,
      #|  int64: -9223372036854775808,
      #|  hexadecimal: 9223372036854775807,
      #|  float: 1.5,
      #|  double: -1.5,
      #|  whole: 2,
      #|  quote: '\'',
      #|  double_quote: '"',
      #|  line_break: '\n',
      #|  text: "none",
      #|  escaped: "a \"b\" \\ {c}\né",
      #|  limit: 5,
      #|  place: { x: 0, y: 0 },
      #|  maybe: Some(7),
      #|  nothing: None,
      #|}
    ),
  )
  assert_eq(settings.escaped, "a \"b\" \\ {c}\né")
  inspect(@xaml.to_text(settings), content="<Settings xmlns=\"urn:tasks\"/>")
  inspect(
    @xaml.to_text({
      ..settings,
      int: 0,
      maybe: None,
      nothing: Some(1),
      other_priority: None,
      place: { x: 1, y: 2, },
      escaped: "x",
    }),
    content=(
      #|<Settings xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Maybe="{x:Null}" OtherPriority="{x:Null}" Int="0" Nothing="1" Place="1,2">x</Settings>
    ),
  )
}

///|
test "lists and maps" {
  let text =
    #|<Numbers xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
    #|  <Numbers.Items>
    #|    <x:Int32>1</x:Int32>
    #|    <x:Null/>
    #|  </Numbers.Items>
    #|  <Priority x:Key="1,2">High</Priority>
    #|</Numbers>
  let numbers : Numbers = @xaml.from_text(text)
  assert_eq(numbers.items, [Some(1), None])
  assert_eq(numbers.by_point.to_array(), [({ x: 1, y: 2, }, High)])
  assert_eq(@xaml.to_text(numbers), text)
}
