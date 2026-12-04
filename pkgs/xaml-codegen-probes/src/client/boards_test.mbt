///|
test "types of another package" {
  let text =
    #|<Board xmlns="urn:tasks">
    #|  <Task Title="a"/>
    #|</Board>
  let board : @client.Board = @xaml.from_text(text)
  assert_eq(board.limit, 5)
  assert_true(board is { priority: High, tasks: [{ title: "a", .. }], .. })
  assert_eq(@xaml.to_text(board), text)
  let task : @probes.WorkItem = @xaml.from_text(
    "<Task xmlns='urn:tasks' Title='b'/>",
  )
  assert_eq(task.title, "b")
}
