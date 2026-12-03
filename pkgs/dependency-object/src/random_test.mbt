///|
/// A pseudo-random number below `limit`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 16) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// An object with a property `Value` that is coerced to a maximum and takes only values of 0 and more, and `NaN`.
priv struct Subject {
  object : @dependency.DependencyObject
  maximum : Ref[Double]
  value : @dependency.DependencyProperty[Double]
}

///|
fn Subject::new() -> Subject raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeBase", registry~)
  let maximum = Ref(10.0)
  let value = double(
    "Value",
    owner,
    registry,
    default_value=3.0,
    validate=value => value.is_nan() || value >= 0.0,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, value) => {
      if value > maximum.val {
        maximum.val
      } else {
        value
      }
    }),
  )
  let object = @dependency.DependencyObject::new(owner, registry~)
  { object, maximum, value, }
}

///|
/// Values that are equal often, so that operations that change nothing are frequent.
fn random_value(state : Ref[UInt32]) -> Double {
  match random(state, 7) {
    0 => 0.0 / 0.0
    1 => -1.0
    n => n.to_double()
  }
}

///|
/// Make a random operation on `subject` and return its text.
fn Subject::step(self : Subject, state : Ref[UInt32]) -> String raise {
  let { object, maximum, value, } = self
  let next = random_value(state)
  let (text, f) : (String, () -> Unit raise) = match random(state, 8) {
    0 | 1 => ("set \{next}", () => object.set_value(value, next))
    2 | 3 =>
      ("set current \{next}", () => object.set_current_value(value, next))
    4 => ("clear", () => object.clear_value(value))
    5 | 6 => ("coerce", () => object.coerce_value(value))
    _ => {
      let next = random(state, 8).to_double()
      ("maximum \{next}", () => maximum.val = next)
    }
  }
  f() catch {
    @dependency.DependencyError::InvalidValue(_) => return "\{text} (invalid)"
    error => raise error
  }
  text
}

///|
test "what is notified is what get_value gives before and after each operation" {
  let equal = (a : Double, b : Double) => a == b || (a.is_nan() && b.is_nan())
  for seed in 0U..<300U {
    let state = Ref(seed)
    let subject = Subject::new()
    let { object, value, .. } = subject
    let changes : Array[(Double, Double)] = []
    ignore(
      object.add_change_handler((_, property, old, new) => {
        assert_eq(property, value.info())
        guard @dependency.double_key.unwrap(old) is Some(old) &&
          @dependency.double_key.unwrap(new) is Some(new) else {
          fail("not a Double")
        }
        changes.push((old, new))
      }),
    )
    let steps = []
    for _ in 0..<30 {
      let before = object.get_value(value)
      changes.clear()
      steps.push(subject.step(state))
      let after = object.get_value(value)
      let expected = match changes {
        [] => equal(before, after)
        [(old, new)] =>
          equal(old, before) && equal(new, after) && !equal(old, new)
        _ => false
      }
      if !expected {
        fail("\{before} -> \{after} after \{steps.join(", ")}")
      }
    }
  }
}

///|
/// What an override of the property test has. The functions are known by their number, which they log.
priv struct Override {
  owner : Int32
  default_value : Double?
  changed : Bool
  coerce : Bool
  inherits : Bool?
}

///|
/// What metadata is made of, as `[default, coerce, inherits] changed...`.
priv struct Expected {
  default_value : Double
  coerce : Int32?
  inherits : Bool
  changed : Array[Int32]
}

///|
/// The metadata of `owner` after the first `count` overrides, by the rules of WPF: the nearest type that is overridden
/// has it, with what was missing then from the metadata that its base type had at that time.
fn expected_metadata(
  bases : Array[Int32?],
  overrides : Array[Override],
  owner : Int32?,
  count : Int32,
  registered : Expected,
) -> Expected {
  guard owner is Some(owner) else { registered }
  for i in 0..<count {
    let item = overrides[i]
    if item.owner == owner {
      let base = expected_metadata(
        bases,
        overrides,
        bases[owner],
        i,
        registered,
      )
      return {
        default_value: item.default_value.unwrap_or(base.default_value),
        coerce: if item.coerce {
          Some(i)
        } else {
          base.coerce
        },
        inherits: item.inherits.unwrap_or(base.inherits),
        changed: if item.changed {
          [..base.changed, i]
        } else {
          base.changed
        },
      }
    }
  }
  expected_metadata(bases, overrides, bases[owner], count, registered)
}

///|
test "random overrides of random types are merged as in WPF" {
  for seed in 0U..<300U {
    let state = Ref(seed)
    let registry = @dependency.PropertyRegistry::new()
    let types : Array[@dependency.OwnerType] = []
    let bases : Array[Int32?] = []
    for i in 0..<6 {
      let base = if i > 0 && random(state, 4) > 0 {
        Some(random(state, i))
      } else {
        None
      }
      bases.push(base)
      types.push(
        @dependency.register_owner_type(
          "T\{i}",
          base?=base.map(base => types[base]),
          registry~,
        ),
      )
    }
    let calls = []
    let coercions = []
    let optional = (value : Double) => {
      if random(state, 2) == 0 {
        None
      } else {
        Some(value)
      }
    }
    let property = double("P", types[0], registry, default_value=-1.0)
    let registered : Expected = {
      default_value: -1.0,
      coerce: None,
      inherits: false,
      changed: [],
    }
    let overrides : Array[Override] = []
    for _ in 0..<8 {
      let i = overrides.length()
      let item : Override = {
        owner: random(state, 6),
        default_value: optional(i.to_double()),
        changed: random(state, 2) == 0,
        coerce: random(state, 2) == 0,
        inherits: match random(state, 3) {
          0 => None
          n => Some(n == 1)
        },
      }
      let metadata : @dependency.PropertyMetadata[Double] = @dependency.PropertyMetadata::new(
        default_value?=item.default_value,
        changed?=if item.changed {
          Some((_, _, _, _) => calls.push(i))
        } else {
          None
        },
        coerce?=if item.coerce {
          Some((_, value) => {
            coercions.push(i)
            value
          })
        } else {
          None
        },
        inherits?=item.inherits,
      )
      let apply : () -> Unit raise = () => {
        property.override_metadata(types[item.owner], metadata)
      }
      if overrides.any(other => other.owner == item.owner) {
        assert_eq(
          failure(apply),
          "`T0.P` has metadata for `T\{item.owner}` already",
        )
      } else {
        apply()
        overrides.push(item)
      }
      for owner, owner_type in types {
        let expected = expected_metadata(
          bases,
          overrides,
          Some(owner),
          overrides.length(),
          registered,
        )
        let metadata = property.get_metadata(owner_type)
        assert_eq(metadata.default_value(), expected.default_value)
        assert_eq(metadata.inherits(), expected.inherits)
        let object = @dependency.DependencyObject::new(owner_type, registry~)
        assert_eq(object.get_value(property), expected.default_value)
        calls.clear()
        coercions.clear()
        object.set_value(property, 100.0)
        assert_eq(calls, expected.changed)
        assert_eq(
          coercions,
          match expected.coerce {
            Some(i) => [i]
            None => []
          },
        )
      }
    }
  }
}
