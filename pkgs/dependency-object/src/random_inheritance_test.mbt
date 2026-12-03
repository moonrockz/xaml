///|
/// What a test knows of a property that inherits: the local value of each element, and the value that it read or that was
/// notified last.
priv struct Tracked {
  property : @dependency.DependencyProperty[Double]
  locals : Array[Double?]
  last : Array[Double]
}

///|
/// Fail unless each element has the value that its type gives to what it or its ancestors have. This depends on the tree and not
/// on the operations that made it. Parents come before their children in `order`.
fn Tracked::check(
  self : Tracked,
  elements : Array[@dependency.DependencyObject],
  order : Array[Int32],
  default_of : (Int32) -> Double,
  coerce : (Int32, Double) -> Double,
  inherits : (Int32) -> Bool,
) -> Unit raise {
  // What each element supplies to its children.
  let supplied : Array[Double?] = Array::make(elements.length(), None)
  for i in order {
    let element = elements[i]
    let value = element.get_value(self.property)
    let local_value = element.read_local_value(self.property)
    let above = if element.logical_parent() is Some(parent) {
      supplied[elements.search(parent).unwrap()]
    } else {
      None
    }
    let inherited = if inherits(i) { above } else { None }
    let default_value = default_of(i)
    let expected = match (self.locals[i], local_value, inherited) {
      (Some(base), Some(current), _) if current != base => current
      (None, Some(current), _) => current
      (Some(base), Some(_), _) | (None, None, Some(base)) => coerce(i, base)
      // The default value is coerced by `coerce_value` only, and not when nothing was done with it.
      (None, None, None) if value == default_value => value
      (None, None, None) => coerce(i, default_value)
      (Some(_), None, _) => fail("the local value of \{i} is lost")
    }
    if value != expected || value != self.last[i] {
      fail(
        "\{self.property.info()} of \{i} is \{value}, expected \{expected}, last \{self.last[i]}",
      )
    }
    if !inherits(i) {
      supplied[i] = above
    } else if local_value is Some(_) ||
      inherited is Some(_) ||
      value != default_value {
      supplied[i] = Some(value)
    }
  }
}

///|
test "random operations leave the values that the tree gives" {
  let mut changes = 0
  for seed in 0U..<600U {
    let state = Ref(seed)
    let fonts = Fonts::new()
    let { kit, size, .. } = fonts
    let weight = @dependency.register_attached(
      "Weight",
      size.info().owner_type(),
      @dependency.double_key,
      default_value=0.0,
      metadata=@dependency.PropertyMetadata::new(inherits=true),
      registry=kit.registry,
    )
    let capped = fonts.register_capped()
    let label = fonts.register_label()
    let raised = fonts.register_type(
      "Raised",
      @dependency.PropertyMetadata::new(coerce=(_, size) => size.max(14.0)),
    )
    let border = fonts.register_border()
    let raised_border = fonts.register_type(
      "RaisedBorder",
      @dependency.PropertyMetadata::new(inherits=false, coerce=(_, size) => {
        size.max(14.0)
      }),
    )
    weight.override_metadata(
      capped,
      @dependency.PropertyMetadata::new(inherits=false),
    )
    let (control, content) = kit.register_content()
    let types = [
      kit.panel,
      capped,
      label,
      raised,
      control,
      kit.panel,
      control,
      label,
      kit.panel,
      border,
      raised_border,
      border,
    ]
    let count = types.length()
    let elements = types.map(owner => kit.new_object(owner))
    let track = property => {
      property,
      locals: Array::make(count, None),
      last: elements.map(element => element.get_value(property)),
    }
    let sizes = track(size)
    let weights = track(weight)
    let size_default = i => if types[i] == label { 14.0 } else { 12.0 }
    let coerce_size = (i : Int32, size : Double) => {
      if types[i] == capped {
        size.min(16.0)
      } else if types[i] == raised || types[i] == raised_border {
        size.max(14.0)
      } else {
        size
      }
    }
    let set = (tracked : Tracked, i : Int32, value : Double) => {
      tracked.locals[i] = Some(value)
      elements[i].set_value(tracked.property, value)
    }
    for i, element in elements {
      ignore(
        element.add_change_handler((element, property, old, new) => {
          let tracked = if property == size.info() {
            sizes
          } else if property == weight.info() {
            weights
          } else {
            return
          }
          guard! @dependency.double_key.unwrap(old) is Some(old) &&
            @dependency.double_key.unwrap(new) is Some(new)
          assert_eq(old, tracked.last[i])
          assert_not_eq(old, new)
          assert_eq(element.get_value(tracked.property), new)
          tracked.last[i] = new
          changes += 1
          // A change in the walk of another property.
          if seed % 2 == 0 && i % 3 == 0 && property == size.info() {
            if new > 20.0 {
              set(weights, i, new)
            } else {
              weights.locals[i] = None
              element.clear_value(weight)
            }
          }
        }),
      )
    }
    let steps = []
    let is_below = (i : Int32, ancestor : Int32) => {
      for next = Some(elements[i]); next is Some(element); {
        if element == elements[ancestor] {
          return true
        }
        continue element.logical_parent()
      }
      false
    }
    for _ in 0..<50 {
      let i = random(state, count)
      let element = elements[i]
      let tracked = if random(state, 3) == 0 { weights } else { sizes }
      let kind = random(state, 12)
      match kind {
        0 | 1 | 2 | 3 | 4 | 5 => {
          let parent = random(state, count)
          if types[parent] == control && !is_below(parent, i) {
            steps.push("content of \{parent} = \{i}")
            elements[parent].set_value(content, Element(element))
          } else if element.logical_parent() is Some(old) {
            steps.push("unlink \{i}")
            if types[elements.search(old).unwrap()] == control && kind < 3 {
              old.clear_value(content)
            } else {
              old.remove_logical_child(element)
            }
          } else if !is_below(parent, i) {
            let index = random(
              state,
              elements[parent].logical_children().length() + 1,
            )
            steps.push("link \{i} at \{index} of \{parent}")
            elements[parent].insert_logical_child(index, element)
          }
        }
        6 | 7 | 8 => {
          let value = (12 + 3 * random(state, 5)).to_double()
          steps.push("\{tracked.property.info()} of \{i} = \{value}")
          set(tracked, i, value)
        }
        9 => {
          steps.push("clear \{tracked.property.info()} of \{i}")
          tracked.locals[i] = None
          element.clear_value(tracked.property)
        }
        10 => {
          // The coercions do not change these.
          let value = (14 + random(state, 3)).to_double()
          steps.push("current \{tracked.property.info()} of \{i} = \{value}")
          element.set_current_value(tracked.property, value)
        }
        _ => {
          steps.push("coerce \{tracked.property.info()} of \{i}")
          element.coerce_value(tracked.property)
        }
      }
      let order = []
      for i in 0..<count {
        if elements[i].logical_parent() is None {
          order.push(i)
        }
      }
      for next = 0; next < order.length(); next = next + 1 {
        for child in elements[order[next]].logical_children() {
          order.push(elements.search(child).unwrap())
        }
      }
      assert_eq(order.length(), count)
      sizes.check(elements, order, size_default, coerce_size, i => {
        types[i] != border && types[i] != raised_border
      }) catch {
        error => fail("\{error} after \{steps.join(", ")}")
      }
      weights.check(elements, order, _ => 0.0, (_, weight) => weight, i => {
        types[i] != capped
      }) catch {
        error => fail("\{error} after \{steps.join(", ")}")
      }
    }
  }
  assert_true(changes > 10000)
}
