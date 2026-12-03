///|
/// What is in the log, which is empty then.
fn taken(log : Array[String]) -> Array[String] {
  let items = log.copy()
  log.clear()
  items
}

///|
test "an observer gets the first value and the changes of its property" {
  let scene = Scene::new()
  let (_, log) = scene.observe("Child.Width")
  assert_eq(taken(log), ["10"])
  scene.panel.set_value(scene.width, 20)
  assert_eq(taken(log), ["20"])
  scene.panel.set_value(scene.margin, 1)
  scene.panel.set_value(scene.width, 20)
  assert_true(log.is_empty())
  scene.panel.clear_value(scene.width)
  assert_eq(taken(log), ["0"])
}

///|
test "an observer of the source gets it once" {
  let scene = Scene::new()
  let (observer, log) = scene.observe(".")
  assert_eq(taken(log), ["a DependencyObject"])
  scene.border.clear_value(scene.child)
  assert_true(log.is_empty())
  observer.dispose()
}

///|
test "registered members report their changes" {
  let scene = Scene::new()
  let (x, log) = scene.observe("Origin.X")
  let origin = scene.border.get_value(scene.origin)
  origin.move_to(4)
  assert_eq(taken(log), ["3", "4"])
  // Another point.
  let next = Point::new(5)
  scene.border.set_value(scene.origin, next)
  assert_eq(taken(log), ["5"])
  assert_true(origin.changed.handlers.is_empty())
  origin.move_to(6)
  assert_true(log.is_empty())
  x.dispose()
  assert_true(next.changed.handlers.is_empty())
}

///|
test "a member without a change source" {
  let scene = Scene::new()
  let (_, log) = scene.observe("Origin.Fixed")
  scene.border.get_value(scene.origin).move_to(4)
  assert_eq(taken(log), ["3"])
  scene.border.set_value(scene.origin, Point::new(5))
  assert_eq(taken(log), ["5"])
}

///|
test "an intermediate change" {
  let scene = Scene::new()
  let (_, log) = scene.observe("Child.Width")
  let next = scene.new_panel(30)
  scene.border.set_value(scene.child, Some(next))
  assert_eq(taken(log), ["10", "30"])
  scene.panel.set_value(scene.width, 1)
  assert_true(log.is_empty())
  next.set_value(scene.width, 31)
  assert_eq(taken(log), ["31"])
  // An equal result is delivered too.
  scene.border.set_value(scene.child, Some(scene.new_panel(31)))
  assert_eq(taken(log), ["31"])
  scene.border.clear_value(scene.child)
  assert_eq(taken(log), ["at `Width`: the value before it is null"])
  next.set_value(scene.width, 1)
  assert_true(log.is_empty())
  scene.border.set_value(scene.child, Some(scene.new_panel(7)))
  assert_eq(taken(log), ["7"])
}

///|
test "the old child changes while it is replaced" {
  let width : Ref[(@dependency.DependencyObject) -> Unit raise] = Ref(_ => ())
  let scene = Scene::new(
    child_metadata=@dependency.PropertyMetadata::new(changed=(_, _, old, _) => {
      if old is Some(old) {
        (width.val)(old)
      }
    }),
  )
  let (_, log) = scene.observe("Child.Width")
  width.val = old => old.set_value(scene.width, 50)
  scene.border.set_value(scene.child, Some(scene.new_panel(30)))
  assert_eq(taken(log), ["10", "50", "30"])
}

///|
test "an indexer that fails is watched" {
  let scene = Scene::new()
  let (observer, log) = scene.observe("Cells[3]")
  assert_eq(taken(log), ["at `[3]`: it cannot be read: no cell 3"])
  let row = scene.border.get_value(scene.cells)
  row.cells.push(13)
  row.changed.raise_change()
  assert_eq(taken(log), ["13"])
  row.cells.clear()
  row.changed.raise_change()
  assert_eq(taken(log), ["at `[3]`: it cannot be read: no cell 3"])
  observer.dispose()
  assert_true(row.changed.handlers.is_empty())
}

///|
test "a value that cannot be stepped into is watched" {
  let scene = Scene::new()
  let (_, log) = scene.observe("Origin.X.Y")
  scene.border.get_value(scene.origin).move_to(4)
  let message = "at `Y`: a path cannot step into a `Int` value, because the type is not registered"
  assert_eq(taken(log), [message, message])
}

///|
test "a change in the first callback" {
  let scene = Scene::new()
  let log = []
  ignore(
    scene.ui
    .parse("Child.Width")
    .observe(@dependency.object_key.wrap(scene.border), result => {
      log.push(result_text(result))
      if result.read(@dependency.int_key) is Some(10) {
        scene.panel.set_value(scene.width, 15)
      }
    }),
  )
  assert_eq(log, ["10", "15"])
}

///|
test "an error of the first callback ends the observer" {
  let scene = Scene::new()
  let origin = scene.border.get_value(scene.origin)
  let calls = Ref(0)
  assert_true(
    fails_with("first", () => {
      scene.ui
      .parse("Origin.X")
      .observe(@dependency.object_key.wrap(scene.border), _ => {
        calls.val += 1
        raise Failed("first")
      })
    }),
  )
  assert_eq(origin.changed.added, 1)
  assert_true(origin.changed.handlers.is_empty())
  scene.border.set_value(scene.origin, Point::new(1))
  assert_eq(calls.val, 1)
}

///|
test "an error of a later callback reaches the change, and the observer goes on" {
  let scene = Scene::new()
  let log = []
  ignore(
    scene.ui
    .parse("Child.Width")
    .observe(@dependency.object_key.wrap(scene.border), result => {
      log.push(result_text(result))
      if result.read(@dependency.int_key) is Some(20) {
        raise Failed("later")
      }
    }),
  )
  assert_true(fails_with("later", () => scene.panel.set_value(scene.width, 20)))
  assert_eq(scene.panel.get_value(scene.width), 20)
  scene.panel.set_value(scene.width, 25)
  assert_eq(log, ["10", "20", "25"])
}

///|
test "a handler that fails before the observer" {
  let scene = Scene::new()
  ignore(
    scene.panel.add_change_handler((_, _, _, value) => {
      if @dependency.int_key.unwrap(value) is Some(20) {
        raise Failed("before")
      }
    }),
  )
  let (_, log) = scene.observe("Child.Width")
  assert_true(
    fails_with("before", () => scene.panel.set_value(scene.width, 20)),
  )
  assert_eq(scene.get("Child.Width"), "20")
  assert_eq(taken(log), ["10"])
  scene.panel.set_value(scene.width, 25)
  assert_eq(taken(log), ["25"])
}

///|
test "a callback that always changes the path reaches the nesting limit" {
  let scene = Scene::new()
  let active = Ref(false)
  let calls = Ref(0)
  ignore(
    scene.ui
    .parse("Child.Width")
    .observe(@dependency.object_key.wrap(scene.border), result => {
      if active.val && result.read(@dependency.int_key) is Some(width) {
        calls.val += 1
        scene.panel.set_value(scene.width, width + 1)
      }
    }),
  )
  active.val = true
  let message = failure(() => scene.panel.set_value(scene.width, 20))
  assert_true(message.contains("\{@dependency.nesting_limit}"))
  assert_true(calls.val > 1 && calls.val <= @dependency.nesting_limit)
  active.val = false
  scene.panel.set_value(scene.width, 0)
}

///|
test "dispose" {
  let scene = Scene::new()
  let (observer, log) = scene.observe("Child.Width")
  observer.dispose()
  observer.dispose()
  scene.panel.set_value(scene.width, 20)
  scene.border.clear_value(scene.child)
  assert_eq(taken(log), ["10"])
}

///|
test "dispose in the callback, and before the notification of a change" {
  let scene = Scene::new()
  let origin = scene.border.get_value(scene.origin)
  let observers : Array[@path.PathObserver] = []
  let log = []
  // Both observers have a handler for the change. The first one that runs disposes both.
  for _ in 0..<2 {
    observers.push(
      scene.ui
      .parse("Origin.X")
      .observe(@dependency.object_key.wrap(scene.border), result => {
        log.push(result_text(result))
        for observer in observers {
          if log.length() > 2 {
            observer.dispose()
          }
        }
      }),
    )
  }
  assert_eq(taken(log), ["3", "3"])
  log.push("")
  log.push("")
  origin.move_to(4)
  assert_eq(taken(log), ["", "", "4"])
  assert_true(origin.changed.handlers.is_empty())
  scene.border.set_value(scene.origin, Point::new(5))
  assert_true(log.is_empty())
}

///|
test "a getter that changes the path" {
  let scene = Scene::new()
  scene.point.add_property(
    "Once",
    @dependency.int_key,
    get=point => {
      if point.x == 3 {
        scene.border.set_value(scene.origin, Point::new(5))
      }
      point.x
    },
    subscribe=(point, changed) => point.changed.subscribe(changed),
  )
  let first = scene.border.get_value(scene.origin)
  let (observer, log) = scene.observe("Origin.Once")
  // The value 3 is out of date when it has been read.
  assert_eq(taken(log), ["5"])
  assert_true(first.changed.handlers.is_empty())
  let second = scene.border.get_value(scene.origin)
  second.move_to(6)
  assert_eq(taken(log), ["6"])
  second.move_to(3)
  assert_eq(taken(log), ["5"])
  observer.dispose()
  assert_true(second.changed.handlers.is_empty())
  assert_true(scene.border.get_value(scene.origin).changed.handlers.is_empty())
}

///|
/// Observe `Origin.Self.Y`, and run `trouble` when `Y` is subscribed or unsubscribed because `Self` has changed. Return the members
/// that this change reads.
fn reads_with_trouble(
  trouble : (Scene, @path.PathObserver) -> Unit raise,
  on_end~ : Bool,
) -> Array[String] raise {
  let scene = Scene::new()
  let log = []
  let next : Ref[() -> Unit] = Ref(() => ())
  let run = (now : Bool) => {
    if now {
      let current = next.val
      next.val = () => ()
      current()
    }
  }
  scene.point.add_property(
    "Self",
    point_key,
    get=point => {
      log.push("Self")
      point
    },
    subscribe=(point, changed) => point.changed.subscribe(changed),
  )
  scene.point.add_property(
    "Y",
    @dependency.int_key,
    get=point => {
      log.push("Y")
      point.x
    },
    subscribe=(_, _) => {
      run(!on_end)
      () => run(on_end)
    },
  )
  let (observer, _) = scene.observe("Origin.Self.Y")
  log.clear()
  next.val = () => {
    trouble(scene, observer) catch {
      error => log.push(error.to_string())
    }
  }
  scene.border.get_value(scene.origin).move_to(4)
  log
}

///|
test "nothing is read after `dispose` or a newer change in a subscription" {
  let dispose : (Scene, @path.PathObserver) -> Unit raise = (_, observer) => {
    observer.dispose()
  }
  let replace = (scene : Scene, _ : @path.PathObserver) => {
    scene.border.set_value(scene.origin, Point::new(5))
  }
  assert_eq(reads_with_trouble(dispose, on_end=true), [])
  assert_eq(reads_with_trouble(dispose, on_end=false), ["Self"])
  assert_eq(reads_with_trouble(replace, on_end=true), ["Self", "Y"])
  assert_eq(reads_with_trouble(replace, on_end=false), ["Self", "Self", "Y"])
}
