///|
/// What a tree is after edits by the rules of WPF, with lists of numbers. The elements 0 to 2 have a collection, 3 and 4 have
/// content, and all can have logical children.
priv struct Model {
  parents : Array[Int32?]
  children : Array[Array[Int32]]
  slots : Array[Array[Int32]]
  content : Array[Int32?]
}

///|
/// Why an edit fails.
#derive(Eq, Debug)
priv enum Outcome {
  Done
  Index
  OtherParent
  Itself
  Slot
  Loop
}

///|
fn Model::new(count : Int32) -> Model {
  {
    parents: Array::make(count, None),
    children: Array::makei(count, _ => []),
    slots: Array::makei(3, _ => []),
    content: Array::make(2, None),
  }
}

///|
fn Model::check(self : Model, parent : Int32, child : Int32) -> Outcome {
  if self.parents[child] is Some(other) && other != parent {
    OtherParent
  } else if child == parent {
    Itself
  } else {
    Done
  }
}

///|
/// Put `child` before `before` or at the end. The walk after that does not end when `parent` is below `child`.
fn Model::link(
  self : Model,
  parent : Int32,
  child : Int32,
  before : Int32?,
) -> Outcome {
  if self.parents[child] is Some(_) {
    return Done
  }
  self.parents[child] = Some(parent)
  let children = self.children[parent]
  let index = match before {
    Some(before) => children.search(before).unwrap()
    None => children.length()
  }
  children.insert(index, child)
  for next = self.parents[parent], steps = 0
      next is Some(ancestor) && steps < self.parents.length()
      next = self.parents[ancestor], steps = steps + 1 {
    if ancestor == child {
      return Loop
    }
  }
  Done
}

///|
fn Model::unlink(self : Model, parent : Int32, child : Int32) -> Unit {
  if self.parents[child] == Some(parent) {
    self.parents[child] = None
    self.children[parent].retain(other => other != child)
  }
}

///|
/// The check of an element for a slot.
fn Model::check_slot(self : Model, owner : Int32, element : Int32) -> Outcome {
  match self.check(owner, element) {
    Done if self.slots[owner].contains(element) => Slot
    outcome => outcome
  }
}

///|
fn Model::link_slot(self : Model, owner : Int32, index : Int32) -> Outcome {
  let slots = self.slots[owner]
  let later = slots[index + 1:]
    .iter()
    .find_first(later => self.parents[later] == Some(owner))
  self.link(owner, slots[index], later)
}

///|
/// The elements of a model as objects.
priv struct Real {
  objects : Array[@dependency.DependencyObject]
  collections : Array[@dependency.ElementCollection]
  content : @dependency.DependencyProperty[Content]
}

///|
fn Real::new(count : Int32) -> Real raise {
  let kit = Toolkit::new()
  let (control, content) = kit.register_content()
  let objects = Array::makei(count, i => {
    kit.new_object(
      match i {
        0 | 1 | 2 => kit.panel
        3 | 4 => control
        _ => kit.button
      },
    )
  })
  let collections = Array::makei(3, i => {
    @dependency.ElementCollection::new(objects[i])
  })
  { objects, collections, content, }
}

///|
/// Make an edit, and tell why it failed.
fn outcome(edit : () -> Unit raise) -> Outcome raise {
  edit() catch {
    @dependency.DependencyError::TreeLoop(_) => return Loop
    @dependency.DependencyError::InvalidTreeEdit(message) =>
      return if message == has_parent {
        OtherParent
      } else if message == "Element cannot be its own parent." {
        Itself
      } else if message.contains("is in the collection already") {
        Slot
      } else if message.contains("possible ones") {
        Index
      } else {
        fail(message)
      }
    error => raise error
  }
  Done
}

///|
/// Make a random edit of both. Returns its text, what should happen and what happened.
fn step(
  model : Model,
  real : Real,
  state : Ref[UInt32],
  only_collections : Bool,
) -> (String, Outcome, Outcome) raise {
  let element = random(state, model.parents.length())
  let object = real.objects[element]
  let kind = if only_collections { random(state, 9) } else { random(state, 14) }
  if kind < 9 {
    let owner = random(state, 3)
    let slots = model.slots[owner]
    let items = real.collections[owner]
    let index = random(state, slots.length() + 2)
    match kind {
      0 | 1 | 2 => {
        let expected = match model.check_slot(owner, element) {
          Done => {
            slots.push(element)
            model.link_slot(owner, slots.length() - 1)
          }
          failed => failed
        }
        ("\{owner}.add(\{element})", expected, outcome(() => items.add(object)))
      }
      3 | 4 => {
        let expected = if index > slots.length() {
          Index
        } else {
          match model.check_slot(owner, element) {
            Done => {
              slots.insert(index, element)
              model.link_slot(owner, index)
            }
            failed => failed
          }
        }
        (
          "\{owner}.insert(\{index}, \{element})",
          expected,
          outcome(() => items.insert(index, object)),
        )
      }
      5 | 6 => {
        let expected = if index >= slots.length() {
          Index
        } else if slots[index] == element {
          Done
        } else {
          match model.check_slot(owner, element) {
            Done => {
              model.unlink(owner, slots[index])
              slots[index] = element
              model.link_slot(owner, index)
            }
            failed => failed
          }
        }
        (
          "\{owner}.replace(\{index}, \{element})",
          expected,
          outcome(() => items.replace(index, object)),
        )
      }
      7 => {
        slots.retain(other => other != element)
        model.unlink(owner, element)
        (
          "\{owner}.remove(\{element})",
          Done,
          outcome(() => items.remove(object)),
        )
      }
      _ if random(state, 6) == 0 => {
        let old = slots.copy()
        slots.clear()
        old.each(element => model.unlink(owner, element))
        ("\{owner}.clear()", Done, outcome(() => items.clear()))
      }
      _ => {
        let expected = if index < slots.length() {
          model.unlink(owner, slots.remove(index))
          Done
        } else {
          Index
        }
        (
          "\{owner}.remove_at(\{index})",
          expected,
          outcome(() => items.remove_at(index)),
        )
      }
    }
  } else if kind < 12 {
    let parent = random(state, model.parents.length())
    let parent_object = real.objects[parent]
    let children = model.children[parent]
    match kind {
      9 => {
        let expected = match model.check(parent, element) {
          Done => model.link(parent, element, None)
          failed => failed
        }
        (
          "add_logical_child(\{parent}, \{element})",
          expected,
          outcome(() => parent_object.add_logical_child(object)),
        )
      }
      10 => {
        let index = random(state, children.length() + 2)
        let expected = match model.check(parent, element) {
          Done if index > children.length() => Index
          Done => model.link(parent, element, children.get(index))
          failed => failed
        }
        (
          "insert_logical_child(\{parent}, \{index}, \{element})",
          expected,
          outcome(() => parent_object.insert_logical_child(index, object)),
        )
      }
      _ => {
        model.unlink(parent, element)
        (
          "remove_logical_child(\{parent}, \{element})",
          Done,
          outcome(() => parent_object.remove_logical_child(object)),
        )
      }
    }
  } else {
    let control = random(state, 2)
    let receiver = control + 3
    let receiver_object = real.objects[receiver]
    let old = model.content[control]
    if kind == 12 {
      model.content[control] = None
      if old is Some(old) {
        model.unlink(receiver, old)
      }
      (
        "clear content of \{receiver}",
        Done,
        outcome(() => receiver_object.clear_value(real.content)),
      )
    } else {
      let expected = if old == Some(element) {
        Done
      } else {
        model.content[control] = Some(element)
        if old is Some(old) {
          model.unlink(receiver, old)
        }
        if model.parents[element] is Some(parent) {
          model.unlink(parent, element)
        }
        match model.check(receiver, element) {
          Done => model.link(receiver, element, None)
          failed => failed
        }
      }
      (
        "content of \{receiver} = \{element}",
        expected,
        outcome(() => receiver_object.set_value(real.content, Element(object))),
      )
    }
  }
}

///|
test "random edits of trees have the results of WPF" {
  let outcomes : Map[String, Int32] = Map([])
  for seed in 0U..<400U {
    let state = Ref(seed)
    let count = 9
    let model = Model::new(count)
    let real = Real::new(count)
    let only_collections = seed % 2 == 0
    let steps = []
    for _ in 0..<40 {
      let (text, expected, actual) = step(model, real, state, only_collections)
      steps.push(text)
      let name = @debug.to_string(actual)
      outcomes[name] = outcomes.get_or_default(name, 0) + 1
      let fail_here = what => fail("\{what} after \{steps.join(", ")}")
      if actual != expected {
        fail_here("\{@debug.to_string(actual)}")
      }
      for i, object in real.objects {
        let parent = model.parents[i].map(parent => real.objects[parent])
        let children = model.children[i].map(child => real.objects[child])
        if object.logical_parent() != parent ||
          object.logical_children() != children {
          fail_here("another place of \{i}")
        }
      }
      for owner, items in real.collections {
        let slots = model.slots[owner].map(element => real.objects[element])
        if items.iter().to_array() != slots {
          fail_here("other slots of \{owner}")
        }
        for object in real.objects {
          assert_eq(items.contains(object), slots.contains(object))
        }
        if only_collections && slots != real.objects[owner].logical_children() {
          fail_here("slots that are not the children of \{owner}")
        }
      }
      for control, element in model.content {
        let value = match element {
          Some(element) => Element(real.objects[element])
          None => Nothing
        }
        assert_eq(real.objects[control + 3].get_value(real.content), value)
      }
    }
  }
  // Each kind of failure is frequent enough.
  for name in ["Done", "Index", "OtherParent", "Itself", "Slot", "Loop"] {
    assert_true(outcomes.get_or_default(name, 0) > 50)
  }
}
