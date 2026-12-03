# moonrockz/xaml/schema

The registered types, members, directives and namespaces that give a XAML document its meaning. The
[README of the module](../../README.mbt.md#the-model) describes them, and [that of the root package](../README.mbt.md) has an
example. This one is about types with [dependency objects](../../../dependency-object/src/README.mbt.md).

In the examples `@dependency` is `moonrockz/dependency-object`, `@xaml` is `moonrockz/xaml`, and `@schema` and `@nodes` are its
packages `schema` and `nodes`.

## Types of dependency objects

`dependency_objects` says that the objects of a XAML type are dependency objects of an owner type, and how to make one:

```mbt check
///|
let badge_owner : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Badge",
)

///|
test "an object from a document" {
  let badge = @schema.XamlTypeDefinition::new("urn:badges", "Badge").dependency_objects(
    badge_owner,
    create=() => @dependency.DependencyObject::new(badge_owner),
  )
  let context = @schema.SchemaContextBuilder::new().add_type(badge).build()
  let { root, .. } = @xaml.parse("<Badge xmlns='urn:badges'/>", context)
  guard @schema.as_dependency_object(root) is Some(object) else {
    fail("no dependency object")
  }
  assert_eq(object.owner_type(), badge_owner)
  // `xaml_object` gives the XAML value of an object, also of one that no document made.
  assert_eq(root, Object(context.xaml_object(object)))
}
```

A document has no owner types, and a dependency object knows no XAML type. So give each XAML type an owner type of its own, as
each class of WPF has one.

| Function | What it gives |
| --- | --- |
| `as_dependency_object(value)` | the dependency object in the value of such a type |
| `SchemaContext::xaml_object(object)` | the XAML object of a dependency object |
| `SchemaContext::xaml_type_for_owner(owner)` | the XAML type that names `owner` itself. Of several it is the first one that was added |
| `XamlType::dependency_owner()` | the owner type of a XAML type, its own or that of its nearest base type with one |
| `XamlType::declared_dependency_owner()` | the owner type that the XAML type names itself |
| `XamlType::dependency_object(handle)` | the dependency object of an object of any type that has one |

Two more kinds of types use `dependency_owner` instead:

- A type that only gives its name to attached properties, such as the static class `TextOptions` of WPF: `dependency_owner(owner)`.
- A type whose objects contain a dependency object and have an object key of their own: `dependency_owner(owner, object=f)`, where
  `f` finds it. Derived types inherit the function, and one with another key needs a [base view](../../README.mbt.md#the-model).
  `xaml_object` does not work for these objects.

## Values of unknown type

`XamlType::any_value_converter` converts a value of a XAML type to an `AnyValue`, for code that has no property with a type. The
types of the XAML language have these:

| Type | Key of the result |
| --- | --- |
| `x:Boolean`, `x:Byte`, `x:Int16`, `x:Int32`, `x:Int64`, `x:Single`, `x:Double`, `x:String` | `bool_key`, `byte_key`, `int16_key`, `int_key`, `int64_key`, `float_key`, `double_key` and `string_key` of `moonrockz/dependency-object` |
| `x:Char` | `char_key` there. Half of a surrogate pair is an error |
| `x:Decimal`, `x:TimeSpan`, `x:Uri` | `decimal_value_key`, `time_span_value_key`, `uri_value_key` |
| `x:Object`, for a value with a type that has a converter | that of the converter |
| `x:Object`, for another object with a dependency object | `object_key` of `moonrockz/dependency-object` |
| `x:Object`, for every other object | `xaml_object_key` |
| `x:Object`, for null | `null_value_key` |

Every other value is an error that names the type and the value. Give a type of your own a conversion with the
`any_value_converter` of its definition. Derived types inherit it.

```mbt check
///|
test "a value of unknown type" {
  let context = @schema.SchemaContextBuilder::new().build()
  guard context.get_type(@schema.int32_type) is Some(int32) &&
    int32.any_value_converter() is Some(convert) else {
    fail("no converter")
  }
  assert_eq(@dependency.int_key.unwrap(convert(Int(42))), Some(42))
}
```
