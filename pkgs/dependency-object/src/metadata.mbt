///|
/// How a property behaves on the objects of a type: how its values are coerced and what runs after a change.
pub struct PropertyMetadata[T] {
  priv changed : ((DependencyObject, DependencyProperty[T], T, T) -> Unit raise)?
  priv coerce : ((DependencyObject, T) -> T raise)?
}

///|
/// Metadata for the registration of a property.
///
/// - `changed` runs after each change of the effective value, with the object, the property, the old value and the new one.
/// - `coerce` computes the effective value from the value that is set. It can read and change other properties of the
///   object. Its result is not validated.
pub fn[T] PropertyMetadata::new(
  changed? : (DependencyObject, DependencyProperty[T], T, T) -> Unit raise,
  coerce? : (DependencyObject, T) -> T raise,
) -> PropertyMetadata[T] {
  { changed, coerce, }
}

///|
/// The metadata of a property for a type, merged and without the value type. The functions get the property as an argument
/// and do not hold it, because the property holds them.
priv struct Metadata {
  default_value : AnyValue
  changed : Array[
    (DependencyObject, PropertyInfo, AnyValue, AnyValue) -> Unit raise,
  ]
  coerce : ((DependencyObject, AnyValue) -> AnyValue raise)?
}

///|
/// This metadata over that of the base type. The callbacks of `base` run first, and what is missing here comes from `base`.
fn[T] PropertyMetadata::merge(
  self : PropertyMetadata[T],
  base : Metadata,
  key : ValueKey[T],
) -> Metadata {
  let changed = base.changed.copy()
  if self.changed is Some(callback) {
    changed.push((object, info, old, new) => {
      callback(object, { info, key, }, key.value_of(old), key.value_of(new))
    })
  }
  let coerce = match self.coerce {
    Some(coerce) =>
      Some((object, value) => key.wrap(coerce(object, key.value_of(value))))
    None => base.coerce
  }
  { default_value: base.default_value, changed, coerce, }
}

///|
/// The metadata for objects of the type `owner`: that of the type, or of the nearest base type that has some, or else the
/// default metadata.
fn PropertyInfo::metadata(self : PropertyInfo, owner : OwnerType) -> Metadata {
  owner
  .find_base(owner => self.overrides.get(owner))
  .unwrap_or(self.default_metadata)
}
