# moonrockz/dependency-object

Dependency objects and dependency properties with the behavior of WPF. `@dependency` in the examples is this package:
write `"moonrockz/dependency-object" @dependency` in your `moon.pkg`, because the name has a hyphen.

This page grows with the package. Properties can be registered and found. Objects do not have values yet.

## Register types and properties

MoonBit has no reflection, so a program registers its types of objects, and each property with the key of its value type
and its default value.

```mbt check
///|
test "register and look up" {
  let control = @dependency.register_owner_type("Control", element=true)
  let slider = @dependency.register_owner_type("Slider", base=control)
  let padding = @dependency.register(
    "Padding",
    control,
    @dependency.double_key,
    default_value=0.0,
    validate=value => value >= 0.0,
  )
  guard @dependency.lookup_property(slider, "Padding") is Some(found) else {
    fail("no such property")
  }
  assert_eq(found, padding.info())
  inspect(found, content="Control.Padding")
}
```

| Function | What it registers |
| --- | --- |
| `register_owner_type` | a type of objects, with the type that it derives from |
| `register` | a property of a type |
| `register_attached` | a property that a type defines for objects of every type, such as `Grid.Row` |
| `register_read_only`, `register_attached_read_only` | a property that only code with the returned `DependencyPropertyKey` can change |
| `DependencyProperty::add_owner` | an existing property under its name on another type |

`default_value` is required, because MoonBit has no default value for every type. `validate` accepts or rejects values,
and the default value too. Two types can use one name for two properties, also when one derives from the other.
`lookup_property` finds the property of the nearest type. A failure is a `DependencyError`, whose text names the property
as `Owner.Name`.

## Value keys

A `ValueKey[T]` stands for the type `T` at run time. It wraps a value as `AnyValue`, and only the same key gives the value
back. Keys that were made separately for one type do not match, so there is one shared key for each primitive type
(`bool_key`, `byte_key`, `int16_key`, `int_key`, `int64_key`, `float_key`, `double_key`, `char_key`, `string_key` and
`unit_key`) and `object_key` for dependency objects. Make one key for each type of your own:

- `ValueKey::new` compares values with `==`.
- `ValueKey::by_identity` compares objects by identity, as WPF does with the values of reference types.

`DependencyProperty::info` gives the handle of a property without its value type, a `PropertyInfo`, for code that has
properties of many types. Its `equal_values` compares two `AnyValue`s with the equality of the property. Two NaNs are equal
for `double_key` and `float_key`.

## Registries

Types and properties are in the registry of the process, as in WPF, unless you pass another one with `registry~`. A test
can make its own with `PropertyRegistry::new()`. Nothing is shared between registries. A function that gets a type of
another registry, or values of two registries, fails.

Other packages can keep their own tables in a registry, with `extension` and `set_extension` and a key of their own.

## Identities

These are equal and have a hash by identity, so that they can be keys of tables: `RegistryId`, `OwnerType`, `PropertyInfo`,
`PropertyKeyInfo` (the key of a read-only property without its value type), `ValueKeyId` and `DependencyObject`. All but the
last have no reference to the registry, so a table in a registry can hold them.

## The host of an object

A MoonBit struct cannot derive from `DependencyObject`. It has one in a field instead, and gives itself to the object as
its host value, so that code with only the object finds the control.

```mbt check
///|
priv struct Label {
  object : @dependency.DependencyObject
  caption : String
}

///|
let label_key : @dependency.ValueKey[Label] = @dependency.ValueKey::by_identity(
  "Label",
)

///|
test "from the object to the control" {
  let label_type = @dependency.register_owner_type("Label")
  let object = @dependency.DependencyObject::new(label_type)
  object.set_host(label_key.wrap({ object, caption: "Name", }))
  guard object.host() is Some(host) && label_key.unwrap(host) is Some(label) else {
    fail("no label")
  }
  assert_eq(label.caption, "Name")
  label.object.release_host()
  assert_true(object.host() is None)
}
```

An object has at most one host value in its life. Other packages can keep data on an object, with `extension` and
`set_extension` and a key of their own.

## Memory

js and wasm-gc free everything that a program no longer uses. native and wasm count references, and never free objects that
refer to each other in a circle. A control and its object are such a circle, so call `release_host` before you drop the
control on these targets. A registry of your own needs no such call, as long as your default values, your callbacks and your
tables in it do not refer to it. A dependency object refers to its registry.

## Differences from WPF

MoonBit forces these:

1. **A registry is a value.** WPF has one hidden table for the process. Here that table is the default of an argument, and
   values of two registries cannot be used together.
2. **Values have types, and keys stand for them.** WPF stores `object`. Here a property is a `DependencyProperty[T]`, and a
   value of unknown type is an `AnyValue`.
3. **`release_host`.** In WPF, the control is the dependency object, and nothing has to be released.
4. **The default value is required.** WPF uses the default value of the .NET type when there is none.
