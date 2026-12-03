// Raises and changes of properties share one limit, on every target.

///|
fn nesting_message(label : String) -> String {
  "`\{label}` is more than \{@dependency.nesting_limit} levels deep in changes that cause each other"
}

///|
test "a handler that raises its event again" {
  let tree = Tree::new()
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => ignore(tree.click())),
  )
  assert_eq(failure(() => tree.click()), nesting_message("ButtonBase.Click"))
  assert_eq(tree.take_log().length(), @dependency.nesting_limit)
}

///|
test "a raise that a change of a property causes, and the reverse" {
  let tree = Tree::new()
  let width = @dependency.register(
    "Width",
    tree.ui.ui_element,
    @dependency.double_key,
    default_value=0,
    registry=tree.ui.registry,
  )
  // How many raises may follow.
  let raises = Ref(@dependency.nesting_limit)
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => {
      tree.button.set_value(width, 1.0 - tree.button.get_value(width))
    }),
  )
  ignore(
    tree.button.add_change_handler((_, _, _, _) => {
      raises.val -= 1
      if raises.val > 0 {
        ignore(tree.click())
      }
    }),
  )
  // A raise and a change are two levels, so the last level that fits is a change.
  assert_eq(failure(() => tree.click()), nesting_message("ButtonBase.Click"))
  assert_eq(tree.take_log().length(), @dependency.nesting_limit / 2)
  // Exactly as many levels as the limit.
  raises.val = @dependency.nesting_limit / 2
  ignore(tree.click())
  assert_eq(tree.take_log().length(), @dependency.nesting_limit / 2)
  assert_eq(raises.val, 0)
}

///|
test "the limit comes before the checks of a raise" {
  let tree = Tree::new()
  let args = @events.RoutedEventArgs::new(())
  let messages = []
  ignore(
    tree.listen(tree.button, tree.ui.click, then=_ => {
      try tree.click() catch {
        _ =>
          messages.push(failure(() => @events.raise_event(tree.button, args)))
      } noraise {
        _ => ()
      }
    }),
  )
  ignore(tree.click())
  assert_eq(messages, [nesting_message("raise_event")])
}
