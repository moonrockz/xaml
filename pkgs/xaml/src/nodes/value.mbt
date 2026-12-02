///|
/// A dynamic value in a XAML node stream or in a dependency property (design D2).
///
/// `List` holds a read-only array, so a value can be shared without copying. `Object` holds a
/// handle to an object that registered code created.
#derive(Eq, Debug)
pub(all) enum XamlValue {
  Null
  Bool(Bool)
  Int(Int32)
  Int64(Int64)
  Double(Double)
  String(String)
  List(ReadOnlyArray[XamlValue])
  Object(XamlObject)
}

///|
/// A handle to an object that registered code created: the XAML type of the object and an opaque
/// payload.
///
/// MoonBit has no `Any` type and no downcasts. The payload is a closure that stores the object in
/// the slot of the `ObjectKey[T]` that wrapped it, so only code that holds that key can read the
/// object back as a `T`. Each handle records the key that made it, so another key never runs the
/// payload. Two handles are equal when they have the same type and key and their objects are equal
/// by the key's equality: by default the same object, or the `equal` function given to the key.
pub struct XamlObject {
  type_name : XamlTypeName
  priv key_id : Int32
  priv payload : () -> Unit
  priv same_as : (XamlObject) -> Bool
}

///|
pub impl Eq for XamlObject with fn equal(self, other) {
  self.type_name == other.type_name && (self.same_as)(other)
}

///|
pub impl Debug for XamlObject with fn to_repr(self) {
  @debug.Repr(XamlObjectRepr::{ type_name: self.type_name, })
}

///|
/// What a handle shows in debug output: the payload is opaque.
#derive(Debug)
priv struct XamlObjectRepr {
  type_name : XamlTypeName
}

///|
/// The type that a handle names.
pub fn XamlObject::type_name(self : XamlObject) -> XamlTypeName {
  self.type_name
}

///|
/// A key that wraps values of type `T` in `XamlObject` handles and reads them back.
///
/// Registration code creates one key for each MoonBit type that it exposes to XAML.
pub struct ObjectKey[T] {
  priv id : Int32
  priv slot : Ref[T?]
  priv equal : ((T, T) -> Bool)?
}

///|
/// The last key id handed out. Ids tell keys apart without running payloads.
let last_key_id : Ref[Int32] = Ref(0)

///|
/// A new key. `equal` decides when two wrapped objects are equal; without it, handles are equal
/// only when they wrap the same object.
pub fn[T] ObjectKey::new(equal? : (T, T) -> Bool) -> ObjectKey[T] {
  last_key_id.val += 1
  { id: last_key_id.val, slot: Ref(None), equal, }
}

///|
/// Wrap `value` as an object of the XAML type `type_name`.
pub fn[T] ObjectKey::wrap(
  self : ObjectKey[T],
  type_name : XamlTypeName,
  value : T,
) -> XamlObject {
  let slot = self.slot
  let same_as = other => {
    match self.unwrap(other) {
      Some(other_value) =>
        match self.equal {
          Some(equal) => equal(value, other_value)
          None => physical_equal(value, other_value)
        }
      None => false
    }
  }
  {
    type_name,
    key_id: self.id,
    payload: () => slot.val = Some(value),
    same_as,
  }
}

///|
/// The object in `handle` when this key wrapped it, else `None`.
pub fn[T] ObjectKey::unwrap(self : ObjectKey[T], handle : XamlObject) -> T? {
  if handle.key_id != self.id {
    return None
  }
  (handle.payload)()
  let value = self.slot.val
  self.slot.val = None
  value
}

///|
/// A list value with a copy of `items`.
pub fn XamlValue::list(items : ArrayView[XamlValue]) -> XamlValue {
  List(ReadOnlyArray::from_array(items))
}
