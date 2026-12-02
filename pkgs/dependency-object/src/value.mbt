///|
/// Where the base value of a property comes from.
priv enum Source {
  Default
  Local
}

///|
/// What replaces the base value as the effective value.
priv enum Modifier {
  Unmodified
  /// The value of `set_current_value`. It is read as a local value.
  Current(AnyValue)
  /// The result of a coercion that changed the value.
  Coerced(AnyValue)
}

///|
/// The value of a property on an object. An object stores it when it is more than the default value.
priv struct StoredValue {
  property : PropertyInfo
  source : Source
  base : AnyValue
  modifier : Modifier
}

///|
fn StoredValue::effective(self : StoredValue) -> AnyValue {
  match self.modifier {
    Unmodified => self.base
    Current(value) | Coerced(value) => value
  }
}

///|
/// The current value, or else the local value.
fn StoredValue::local_value(self : StoredValue) -> AnyValue? {
  match self {
    { modifier: Current(value), .. } => Some(value)
    { source: Local, base, .. } => Some(base)
    { source: Default, .. } => None
  }
}

///|
/// The position of the property in `values`, or the one at which to insert it.
fn DependencyObject::find(
  self : DependencyObject,
  property : PropertyInfo,
) -> Result[Int32, Int32] {
  self.values.binary_search_by(value => {
    value.property.index.compare(property.index)
  })
}

///|
fn DependencyObject::stored(
  self : DependencyObject,
  property : PropertyInfo,
) -> StoredValue? {
  match self.find(property) {
    Ok(i) => Some(self.values[i])
    Err(_) => None
  }
}

///|
/// Store `value`, or store nothing when it is just the default value.
fn DependencyObject::store(
  self : DependencyObject,
  value : StoredValue,
) -> Unit {
  let keep = !(value is { source: Default, modifier: Unmodified, .. })
  let values = self.values
  // Most objects have few values that are set rarely, so the array has no room for more. An array with room would also hold
  // on to a removed value, and native and wasm would then not free an object that was its own value.
  match self.find(value.property) {
    Ok(i) if keep => values[i] = value
    Ok(i) =>
      self.values = FixedArray::makei(values.length() - 1, j => {
        if j < i {
          values[j]
        } else {
          values[j + 1]
        }
      })
    Err(i) if keep =>
      self.values = FixedArray::makei(values.length() + 1, j => {
        if j < i {
          values[j]
        } else if j > i {
          values[j - 1]
        } else {
          value
        }
      })
    Err(_) => ()
  }
}

///|
/// An operation on the value of a property.
priv enum Change {
  Set(AnyValue)
  SetCurrent(AnyValue)
  Clear
  Coerce
}

///|
/// Make `change`. All operations do this after their checks of the registry and of the key.
///
/// The steps and their order are those of `UpdateEffectiveValue` in WPF. The new value is stored after the coercion and
/// before the comparison with the old value. An error of a callback keeps what is stored at that moment.
fn DependencyObject::update(
  self : DependencyObject,
  property : PropertyInfo,
  change : Change,
) -> Unit raise {
  enter(() => "\{property}")
  defer leave()
  let metadata = property.metadata(self.owner_type)
  // To coerce a current value is to set it again, as in WPF.
  let change = match (change, self.stored(property)) {
    (Coerce, Some({ modifier: Current(value), .. })) => SetCurrent(value)
    _ => change
  }
  if change is (Set(value) | SetCurrent(value)) {
    property.check_value(value)
  }
  let default_value = {
    property,
    source: Default,
    base: metadata.default_value,
    modifier: Unmodified,
  }
  let old = self.stored(property).unwrap_or(default_value)
  let new = match change {
    Set(value) => { ..old, source: Local, base: value, modifier: Unmodified, }
    SetCurrent(value) if !property.equal_values(value, old.base) =>
      { ..old, modifier: Current(value), }
    SetCurrent(_) | Coerce => { ..old, modifier: Unmodified, }
    Clear => default_value
  }
  let new = match metadata.coerce {
    Some(coerce) if !(change is Clear && new.source is Default) => {
      let value = new.effective()
      let coerced = coerce(self, value)
      if property.equal_values(coerced, value) {
        new
      } else {
        { ..new, modifier: Coerced(coerced), }
      }
    }
    _ => new
  }
  self.store(new)
  let old = old.effective()
  let new = new.effective()
  if !property.equal_values(old, new) {
    self.notify(property, metadata, old, new)
  }
}
