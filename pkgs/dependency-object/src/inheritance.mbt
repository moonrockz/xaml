///|
/// The value that the object supplies to the elements below it, when the property inherits on it.
fn DependencyObject::supplied(
  self : DependencyObject,
  property : PropertyInfo,
) -> AnyValue? {
  match self.stored(property) {
    Some(value) if !value.is_default() => Some(value.effective())
    _ => None
  }
}

///|
/// What the nearest ancestor on which the property inherits supplies. The search goes past the others, and ends at some depth
/// because the element can be its own ancestor.
fn DependencyObject::inherited(
  self : DependencyObject,
  property : PropertyInfo,
) -> AnyValue? {
  for next = self.parent, depth = 0
      next is Some(element) && depth < max_depth
      next = element.parent, depth = depth + 1 {
    if property.metadata(element.owner_type).inherits {
      return element.supplied(property)
    }
  }
  None
}

///|
/// Whether two sources supply equal values, or both supply none.
fn PropertyInfo::same_supply(
  self : PropertyInfo,
  a : AnyValue?,
  b : AnyValue?,
) -> Bool {
  match (a, b) {
    (Some(a), Some(b)) => self.equal_values(a, b)
    (None, None) => true
    _ => false
  }
}

///|
/// Evaluate what the elements of this subtree inherit, after it got another place in the tree. The walk goes to all of them, so
/// it finds a loop also when nothing is inherited.
fn DependencyObject::inherit_subtree(self : DependencyObject) -> Unit raise {
  self.inherit_all()
  self.walk(element => {
    element.inherit_all()
    true
  })
}

///|
/// Take each value that the parent supplies and the element does not have, and replace each inherited value that is not the one
/// of the source any more.
///
/// The values of a parent on which a property does not inherit are not taken. So a new place does not bring a value to the
/// elements below such an element, but it does take away the one that they had.
fn DependencyObject::inherit_all(self : DependencyObject) -> Unit raise {
  self.make_room()
  for value in self.values {
    let property = value.property
    let is_new = match self.stored(property) {
      Some({ source: Inherited, base, .. }) =>
        !property.same_supply(Some(base), self.inherited(property))
      Some({ source: Default, .. }) =>
        self.parent is Some(parent) &&
        property.metadata(parent.owner_type).inherits &&
        parent.supplied(property) is Some(_)
      _ => false
    }
    if is_new {
      ignore(self.update(property, Inherit))
    }
  }
}

///|
/// Store the default value of each property that the parent supplies and for which nothing is stored. The inherited values then
/// replace them, without a new array for each.
fn DependencyObject::make_room(self : DependencyObject) -> Unit {
  guard self.parent is Some(parent) else { return }
  let added = []
  for value in parent.values {
    let property = value.property
    if !value.is_default() &&
      self.find(property) is Err(_) &&
      property.metadata(parent.owner_type).inherits {
      let metadata = property.metadata(self.owner_type)
      if metadata.inherits {
        added.push({
          property,
          source: Default,
          base: metadata.default_value,
          modifier: Unmodified,
        })
      }
    }
  }
  if !added.is_empty() {
    let values = [..self.values, ..added]
    values.sort_by((a, b) => a.property.index.compare(b.property.index))
    self.values = FixedArray::from_array(values)
  }
}
