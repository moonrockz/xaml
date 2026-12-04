// Described values in large numbers, and deep ones.

///|
let many_tasks : Int32 = 100_000

///|
test "a chain of references" {
  for step in [1, -1] {
    let builder = StringBuilder()
    builder.write_string("<Task \{namespaces} Title='r'>")
    for i in 0..<many_tasks {
      let next = i + step
      let after = if next >= 0 && next < many_tasks {
        " After='{x:Reference t\{next}}'"
      } else {
        ""
      }
      builder.write_string("<Task Id='t\{i}' Title='t'\{after}/>")
    }
    builder.write_string("</Task>")
    let { tasks, .. } : WorkItem = @xaml.from_text(builder.to_string())
    assert_eq(tasks.length(), many_tasks)
    for i, task in tasks {
      match task.after {
        Some(after) => assert_true(physical_equal(after, tasks[i + step]))
        None => assert_true(i == 0 || i == many_tasks - 1)
      }
    }
  }
}

///|
test "many tasks" {
  let release = work_item(
    "r",
    tasks=Array::makei(many_tasks, i => work_item("t\{i}", tags=["a"])),
  )
  let again : WorkItem = @xaml.from_text(@xaml.to_text(release))
  assert_eq(again.tasks.length(), many_tasks)
  assert_eq(again.tasks[many_tasks - 1].title, "t\{many_tasks - 1}")
}

///|
test "a deep value" {
  let mut task = work_item("t0")
  for i in 1..<5000 {
    task = work_item("t\{i}", tasks=[task])
  }
  let text = @xaml.to_text(task)
  let again : WorkItem = @xaml.from_text(
    text,
    settings=@xaml.LoadSettings::new(max_depth=10_000),
  )
  let mut depth = 1
  let mut task = again
  while task.tasks is [inner] {
    depth += 1
    task = inner
  }
  assert_eq(depth, 5000)
  assert_eq(task.title, "t0")
  assert_true(read_failure(text).contains("512"))
}
