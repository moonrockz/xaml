# moonrockz/xaml/schema

The registered types, members, directives and namespaces that give a XAML document its meaning. The
[README of the module](../../README.mbt.md#the-model) describes them, and [that of the root package](../README.mbt.md) has an
example. This one is about [dependency objects](../../../dependency-object/src/README.mbt.md): controls that a document creates and
that can be saved as one.

In the examples `@dependency` is `moonrockz/dependency-object`, `@xaml` is `moonrockz/xaml`, and `@schema` and `@nodes` are its
packages `schema` and `nodes`.

## Controls

The example has a panel, a card with one element in it, and a button. A `Width` is a dependency property of all three.

First come the owner types and properties, which have nothing to do with XAML:

```mbt check
///|
let element_owner : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Element",
  element=true,
)

///|
let button_owner : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Button",
  base=element_owner,
)

///|
let card_owner : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Card",
  base=element_owner,
)

///|
let stack_owner : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Stack",
  base=element_owner,
)

///|
let width : @dependency.DependencyProperty[Double] = try! @dependency.register(
  "Width",
  element_owner,
  @dependency.double_key,
  default_value=0,
)

///|
let element_key : @dependency.ValueKey[@dependency.DependencyObject?] = @dependency.ValueKey::new(
  "Element",
)

///|
let content : @dependency.DependencyProperty[@dependency.DependencyObject?] = try! @dependency.register(
  "Content",
  card_owner,
  element_key,
  default_value=None,
  metadata=@dependency.PropertyMetadata::new(logical_content=value => value),
)

///|
priv struct Stack {
  object : @dependency.DependencyObject
  children : @dependency.ElementCollection
}

///|
let stack_key : @dependency.ValueKey[Stack] = @dependency.ValueKey::by_identity(
  "Stack",
)

///|
fn Stack::new() -> Stack raise {
  let object = @dependency.DependencyObject::new(stack_owner)
  let stack = { object, children: @dependency.ElementCollection::new(object), }
  object.set_host(stack_key.wrap(stack))
  stack
}

///|
/// The `Stack` of its XAML object.
fn stack_of(value : @nodes.XamlValue) -> Stack raise {
  guard @schema.as_dependency_object(value) is Some(object) &&
    object.host() is Some(host) &&
    stack_key.unwrap(host) is Some(stack) else {
    raise @schema.ValueError("not a Stack")
  }
  stack
}
```

Then each control gets a XAML type. `dependency_objects` names its owner type and makes an object of it, and
`add_dependency_member` maps a member to a property. The last argument converts the values of the property.

```mbt check
///|
fn controls() -> @schema.SchemaContext raise {
  let type_name = name => @nodes.XamlTypeName::new("urn:controls", name)
  let control = (name, owner, create) => {
    @schema.XamlTypeDefinition::new(
      "urn:controls",
      name,
      base_type=type_name("Element"),
    ).dependency_objects(owner, create~)
  }
  let element = @schema.XamlTypeDefinition::new("urn:controls", "Element")
    .dependency_objects(element_owner)
    .add_dependency_member("Width", width, @schema.double_conversion)
  let button = control("Button", button_owner, () => {
    @dependency.DependencyObject::new(button_owner)
  })
  let card = control("Card", card_owner, () => {
      @dependency.DependencyObject::new(card_owner)
    })
    .add_dependency_member(
      "Content",
      content,
      @schema.PropertyConversion::dependency_object(type_name("Element")).optional(),
    )
    .content_property("Content")
  let stack = control("Stack", stack_owner, () => Stack::new().object)
    .add_member(
      "Children",
      value_type=@schema.element_collection_type,
      visibility=Content,
      getter=target => {
        @schema.element_collection_value(stack_of(Object(target)).children)
      },
    )
    .content_property("Children")
  @schema.SchemaContextBuilder::new()
  .add_type(element)
  .add_type(button)
  .add_type(card)
  .add_type(stack)
  .build()
}

///|
test "parse, change and save controls" {
  let context = controls()
  let text =
    #|<Stack xmlns="urn:controls" Width="200">
    #|  <Card>
    #|    <Button Width="50"/>
    #|  </Card>
    #|</Stack>
  let { root, .. } = @xaml.parse(text, context)
  let stack = stack_of(root)
  guard stack.object.logical_children() is [card] &&
    card.get_value(content) is Some(button) else {
    fail("no card with a button")
  }
  assert_eq(button.get_value(width), 50)
  button.set_value(width, 60)
  stack.children.add(@dependency.DependencyObject::new(button_owner))
  inspect(
    @xaml.save(root, context),
    content=(
      #|<Stack xmlns="urn:controls" Width="200">
      #|  <Card>
      #|    <Button Width="60"/>
      #|  </Card>
      #|  <Button/>
      #|</Stack>
    ),
  )
  // native and wasm do not free a tree by themselves.
  stack.children.clear()
  card.clear_value(content)
  stack.object.release_host()
}
```

[Memory](../../../dependency-object/src/README.mbt.md#memory) says what the last lines are for.

## Members

A `PropertyConversion[T]` has the XAML type of the values, and converts them to the type `T` of the property and back. Text in a
document first converts to the XAML type, as for every member.

| Conversion | Type of the property |
| --- | --- |
| `bool_conversion`, `byte_conversion`, `int16_conversion`, `int_conversion`, `int64_conversion`, `float_conversion`, `double_conversion`, `char_conversion`, `string_conversion` | `Bool`, `Byte`, `Int16`, `Int`, `Int64`, `Float`, `Double`, `Char` and `String` |
| `decimal_conversion`, `time_span_conversion`, `uri_conversion` | `XamlDecimal`, `XamlTimeSpan` and `XamlUri` |
| `PropertyConversion::dependency_object(type)` | `DependencyObject`, for types with `dependency_objects` |
| `PropertyConversion::object(type, key)` | the type of `key`, with which the objects of the XAML type are wrapped |
| `PropertyConversion::value(type)` | `XamlValue`, for values of several types and enumerations. `xaml_value_key` is the key for such a property |
| `PropertyConversion::new(type, from_xaml, to_xaml)` | any other |
| `conversion.optional()` | an option of the type of `conversion`. `None` is null in a document |

`add_attached_dependency_member` adds an attached member, such as `Grid.Row`. A document can set it on every object that has a
dependency object, also when the object has nothing to do with `Grid`. The type that has the member names the owner type of the
property itself, with `dependency_objects` or `dependency_owner`.

- Loading sets the property. An error of its validation or its callbacks is an error at the value in the document.
- A read-only property has no setter. When it has a collection or a dictionary, the document adds to the one that the object has,
  which is the effective value. Make it in `create`, because a default value is the same one for all objects.
- All options of `add_member` for the text of values and for saving are there too, but for a default value. See
  [Saving](#saving).

An `ElementCollection` is the children of a panel. Give it with `element_collection_value` from the getter of a member of the
type `element_collection_type`. Its items are elements of types with `dependency_objects`.

A child is in its parent when its end callback runs, and before its members are set when its type has
`usable_during_initialization`. Members of the parent that come later in the document are not set then.

## Saving

`save` writes the properties that have a local value, also one that equals the default value. It writes no default and no
inherited values. A value of `set_current_value` is written too, and is a local value when the document is read again.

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
