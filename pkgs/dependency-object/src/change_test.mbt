///|
/// A `Panel` object and its `Width`, which has the change callback `changed`.
fn panel_width(
  changed? : (
    @dependency.DependencyObject,
    @dependency.DependencyProperty[Double],
    Double,
    Double,
  ) -> Unit raise,
) -> (@dependency.DependencyObject, @dependency.DependencyProperty[Double]) raise {
  let registry = @dependency.PropertyRegistry::new()
  let panel = @dependency.register_owner_type("Panel", registry~)
  let width = double(
    "Width",
    panel,
    registry,
    metadata=@dependency.PropertyMetadata::new(changed?),
  )
  (@dependency.DependencyObject::new(panel, registry~), width)
}

///|
test "callbacks run before handlers" {
  let calls = []
  let (object, width) = panel_width(changed=(object, property, old, new) => {
    let value = object.get_value(property)
    calls.push("\{property.info()} \{old} -> \{new}, is \{value}")
  })
  for name in ["first", "second"] {
    ignore(
      object.add_change_handler((object, property, old, new) => {
        let value = text(property.get_value(object))
        calls.push("\{name}: \{text(old)} -> \{text(new)}, is \{value}")
      }),
    )
  }
  object.set_value(width, 10.0)
  debug_inspect(
    calls,
    content=(
      #|[
      #|  "Panel.Width 0 -> 10, is 10",
      #|  "first: 0 -> 10, is 10",
      #|  "second: 0 -> 10, is 10",
      #|]
    ),
  )
}

///|
test "a callback removes a handler" {
  let token : Ref[@dependency.HandlerToken?] = Ref(None)
  let (object, width) = panel_width(changed=(object, _, _, _) => {
    if token.val is Some(token) {
      ignore(object.remove_change_handler(token))
    }
  })
  let calls = Ref(0)
  token.val = Some(object.add_change_handler((_, _, _, _) => calls.val += 1))
  object.set_value(width, 1.0)
  object.set_value(width, 2.0)
  assert_eq(calls.val, 0)
}

///|
test "a callback adds a handler" {
  let added = Ref(false)
  let calls = Ref(0)
  let (object, width) = panel_width(changed=(object, _, _, _) => {
    if !added.val {
      added.val = true
      ignore(object.add_change_handler((_, _, _, _) => calls.val += 1))
    }
  })
  object.set_value(width, 1.0)
  assert_eq(calls.val, 1)
}

///|
test "a handler removes and adds handlers" {
  let (object, width) = panel_width()
  let second : Ref[@dependency.HandlerToken?] = Ref(None)
  let calls = []
  ignore(
    object.add_change_handler((object, _, _, _) => {
      calls.push("first")
      if second.val is Some(token) && object.remove_change_handler(token) {
        ignore(object.add_change_handler((_, _, _, _) => calls.push("third")))
      }
    }),
  )
  second.val = Some(
    object.add_change_handler((_, _, _, _) => calls.push("second")),
  )
  object.set_value(width, 1.0)
  object.set_value(width, 2.0)
  debug_inspect(
    calls,
    content=(
      #|["first", "second", "first", "third"]
    ),
  )
}

///|
test "handlers that a handler adds run from the next change on" {
  let (object, width) = panel_width()
  let calls = []
  ignore(
    object.add_change_handler((object, _, _, new) => {
      calls.push("first \{text(new)}")
      if calls.length() == 1 {
        for name in ["second", "third"] {
          ignore(
            object.add_change_handler((_, _, _, new) => {
              calls.push("\{name} \{text(new)}")
            }),
          )
        }
        object.set_value(width, 2.0)
      }
    }),
  )
  object.set_value(width, 1.0)
  object.set_value(width, 3.0)
  debug_inspect(
    calls,
    content=(
      #|[
      #|  "first 1",
      #|  "first 2",
      #|  "second 2",
      #|  "third 2",
      #|  "first 3",
      #|  "second 3",
      #|  "third 3",
      #|]
    ),
  )
}

///|
test "a token of another object" {
  let (a, width) = panel_width()
  let b = @dependency.DependencyObject::new(
    a.owner_type(),
    registry=a.registry(),
  )
  let calls = Ref(0)
  let token = a.add_change_handler((_, _, _, _) => calls.val += 1)
  assert_false(b.remove_change_handler(token))
  a.set_value(width, 1.0)
  assert_eq(calls.val, 1)
  assert_true(a.remove_change_handler(token))
  assert_false(a.remove_change_handler(token))
  a.set_value(width, 2.0)
  assert_eq(calls.val, 1)
}

///|
test "each token is unequal to every other" {
  let (object, _) = panel_width()
  let tokens = [
    @dependency.HandlerToken::new(),
    @dependency.HandlerToken::new(),
    object.add_change_handler((_, _, _, _) => ()),
  ]
  let table = Map([])
  for i, token in tokens {
    table[token] = i
  }
  for i, token in tokens {
    assert_eq(table.get(token), Some(i))
    for j, other in tokens {
      assert_eq(token == other, i == j)
    }
  }
}

///|
test "an error of a handler" {
  let (object, width) = panel_width()
  let calls = []
  ignore(
    object.add_change_handler((_, _, _, _) => {
      calls.push("first")
      if calls.length() == 1 {
        raise Failed("first")
      }
    }),
  )
  ignore(object.add_change_handler((_, _, _, _) => calls.push("second")))
  assert_true(fails_with("first", () => object.set_value(width, 10.0)))
  assert_eq(object.get_value(width), 10.0)
  object.set_value(width, 11.0)
  debug_inspect(
    calls,
    content=(
      #|["first", "first", "second"]
    ),
  )
}
