# Design

## Context

See proposal.md for the reasons. The packages `schema`, `reader` and `writer` can already load and save everything that a codec
needs: constructors, members with defaults, collections, dictionaries, enumerations, type converters, references and places of
errors. What is missing is a short way to describe a type.

Facts that shape the design. Each was tried with MoonBit 1.0.0-rc1, in a prototype on top of the public API of this repository:

- MoonBit derives only its own traits. A trait of a library gets no `#derive` (error E4077).
- A top-level value whose initializer can reach a reference to itself does not link ("cyclic initialization"), also when the
  reference is in a closure that runs later. `Task` has members of type `Task`, so a `let` cannot hold its whole codec. The
  type checker accepts it, and only the linker reports it.
- An object key (`ObjectKey[T]`) has its identity from the call that made it, so a function that makes one gives another key each
  time. The key has to be in a top-level `let`.
- Constructors of enums are not functions. A function that wraps a value is written `it => Circle(it)`.
- `it => it.title` gets its types from the annotation of the key, so descriptions need no other annotations.

## Goals / Non-Goals

**Goals:**

- One short description for both directions, in which the compiler checks the types and no name is written twice.
- Plain, immutable structs.
- The same documents, rules and messages as `parse` and `save`, by using them.
- A shape that a generator can write from a struct declaration.

**Non-Goals:**

- A second way to do everything that `XamlTypeDefinition` does.
- Speed beyond that of `parse` and `save`.

## Decisions

### F1: One trait with one method (Call)

```moonbit
pub(open) trait Xaml {
  fn xaml_codec() -> XamlCodec[Self]
}
```

`ToJson` and `FromJson` are two traits because each stands alone. Here both directions need the same names and types, and loading
needs the schema before it sees the first object. With two traits a type could write what it cannot read.

`XamlCodec[T]` is opaque. Users get one from a key (F2), from `XamlCodec::choice`, or from the implementation of another type.

The name is `XamlCodec` (Owner, 2026-12-03). It encodes and decodes, and "format" in this library means only the way to text, as in
`XamlEnumeration::format` and `TypeConverter::from_text`. The trait stays `Xaml`: it says that a type has a codec, and the codecs of
optional values and choices are made from those of other types.

Alternatives:

- *Four methods (type name, register, to, from)*, as in the first prototype: every implementation has to keep them consistent.
- *`ToJson` and `FromJson`*: JSON has no namespaces, references or conversion of text by type, and the arguments of the JSON derive
  are marked unstable.
- *`moonbit-community/serde`*: its data model has no namespaces and no identity of objects.

### F2: The key holds the identity, the method holds the description (Call)

`XamlKey[T]` has the namespace, the name, the object keys and the schema context that was built. It refers to nothing of `T`, so it
can be a top-level `let`. The method `xaml_codec` describes the type with it:

| Call | For |
| --- | --- |
| `key.object(t => ...)` | A struct |
| `key.text(parse=..., print=...)` | A type with a text form. It needs `Eq` |
| `key.enumeration([("Low", Low), ...])` | An enum without payloads. It needs `Eq` |
| `XamlCodec::choice(c => ...)` | An enum whose cases hold other types. It has no XAML name, so no key |

A description runs when a schema context is built and not at each call of `xaml_codec`. One codec can be in the contexts of several
roots, so a choice runs its description for each of them. Two keys with one name in one context are
an error, which also catches a key that a function makes again.

### F3: A description returns the function that creates the value (Call)

`t.add_member("Title", it => it.title)` declares a member and returns a `Member[String]`. The description ends with a function from
`Members` to `T`, which reads each member with `m.get(title)`. So a name, a type and a default are there once, and a wrong type is an
error of the compiler.

The alternative is `m.get("Title", default=...)`, as in the first prototype. It repeats names and defaults, and a misspelled name
is found only when it runs.

| Method of `XamlObjectType` | Member |
| --- | --- |
| `add_member(name, get, default?, content?)` | Any described type. Without a default it is required, or none when it is optional |
| `add_name(name, get)` | Text, with the default `""`, that is the `x:Name` alias |
| `add_list(name, get, content?)` | `Array[V]` |
| `add_map(name, get, content?)` | `Map[K, V]` |

That a member without a default is required, unless it is optional, is an Owner decision (2026-12-03).

`content` makes the member the content property, as `ContentPropertyAttribute` does. Lists and maps have methods of their own and
no implementation of `Xaml`, so a list of lists does not compile. XAML would need a named type for the inner list.

### F4: Loading collects members, and the end callback creates the value (Call)

The constructor of the XAML type gives a loading object with no members. Setters and adds fill it. The end callback of the type
(`ISupportInitialize.EndInit` in .NET) creates the value. The object writer calls it after the references of the object are assigned,
and its errors get the place of the object, so a missing member or a check that fails has a place.

The object writer ends an object after those that it needs, also when a reference goes to a later object, and does so with its own
stack. 100 000 siblings that each refer to the next one load on all four targets. Only in a circle it cannot, and it begins with one
of the objects in it (`finish_in_order` in `writer`). So a callback that finds a member without a value has found a circle, which is
an error with the place of the object (Owner, 2026-12-03). .NET has no counterpart, because its objects exist before their members.

The first plan was a loop after the document that creates the values which still wait. It had nothing to do except for circles, and
its errors had no place. A property test compares random documents with a search for circles of its own.

Loading objects of all types share one private object key, so the search for an object without a value needs no types. A finished one
holds its value under the key of its type, where `from_xaml` of the codec takes it out.

### F5: Saving wraps the values themselves (Call)

`to_text` wraps a struct with the identity key, so one struct in two places is one XAML object and is written once. Values with a
text form have a key with a value equality, and `save` never writes references to those.

Saving looks for each object among those before it. Without a hash this is quadratic. The key gets a hash from the members that are
primitives or enumerations. It reads no nested objects, so it neither recurses nor needs help from the user. The getters of a save
do not change the values, so the hash is stable while it is used.

### F6: Containers are hidden types (Call)

Members with a list or map have a getter and no setter, as `Children` of a WPF panel. Their two types, `List` and `Map`, are generic
registrations in a private namespace. Their names are never in a document, because the items stand in the property element or in
the content. They can appear in messages, so the implementation shows "the list `Tags`" in those that the codecs raise.

A map rejects a second entry with an equal key, as `Dictionary.Add` does.

No type of the schema has both numbers and null, as `Nullable<int>` does. So a list or map of optional values has items of the type
`x:Object`, and the codec checks each item when it is added. It does so for all items, so that an error has the place of the item.

### F7: Choices have the member type `x:Object` (Call)

.NET has a base class for elements of different types. MoonBit has an enum whose cases hold them. A member with a choice takes any
object of the schema, as WPF's `ContentControl.Content` does, and the codec picks the case by the XAML type of the object. Attribute
text is an `x:String`, so it needs a case with a text. A type can be in several choices, which a base type in the schema would not
allow.

The cases of a choice must have different XAML types, and a case cannot be optional. Both are errors of the description.

### F8: Errors (Call)

`from_text` and `to_text` raise what `parse` and `save` raise, with the same messages and places. Two errors are new:

- A wrong description raises `CodecError`, which has every problem of the description and those that `build()` of the schema
  context found. `SchemaError` cannot carry the new ones, because its conflicts are a fixed list in `schema`. `add_member` itself
  raises nothing, because it would force `raise` on every description.
- A root of another type is an `InvalidNode` that names both types and has the place of the root. `parse` gives no places with its
  result, so `from_text` reads the start of the document again for it.

A missing member, a circle and a check that fails are errors of the end callback, so they are an `InvalidNode` with the place of the
object's start tag.

### F9: In the root package (Owner, 2026-12-03)

`@xaml.from_text` and `@xaml.Xaml` are in `moonrockz/xaml`, beside `parse` and `save`, which they call. A user imports one package
for the usual case. A package of its own, `moonrockz/xaml/data`, would make every user import two.

### Deliberate differences from System.Xaml

| .NET | Here | Reason |
| --- | --- | --- |
| Members are found by reflection | They are described | MoonBit has no reflection |
| An object exists before its members are set, so circles load | Circles are an error | The value is created once. Types registered by hand can still do it |
| A member that is not given keeps what the constructor set | A member without a default is required | A MoonBit struct has no default constructor. This is `required` in C# |
| `[ContentProperty]` and collection types are separate | `content=true` on a list | The document is the same |
| An enumeration has numbers | It has the position in the list | `Enum.Parse` takes `1` and `Low, High` as numbers, and so does the enumeration of this library. A number without a name is an error here, because there is no such MoonBit value |

## Risks / Trade-offs

- [A document that `to_text` wrote may not load: values in a circle, or a chain of references that is written as nested elements
  deeper than `max_depth`] → This is so for `save` today. The README says it, and `max_depth` can be raised.
- [A value in several places gets a generated name such as `__ReferenceID0`, and a type with a name member has it as its name after
  reading] → `x:Name` sets the alias in System.Xaml too, so this is the rule of `parse`. The README says it. A type without a name
  member comes back equal.
- [Many objects whose primitive members are all equal take quadratic time to write] → About 10 000 took 1.5 s on js and 4 s on native
  in a debug build. The README says that a name or any different member avoids it.
- [A choice as the root has no key, so each call builds a schema context] → About 1 ms in a debug build. A document with a fixed root
  type avoids it.
- [`let key` and `impl` are two declarations for each type] → The linker rule leaves no shorter form. The generator of the next change
  writes both.
- [Names such as `XamlKey` near `ObjectKey` can confuse] → The README for users of the trait never mentions `ObjectKey`.
- [The first view of the package changes from the schema to the trait] → The example that registers `Task` by hand moves to the README
  of `schema`, where the members that a codec cannot have are described.

## Migration Plan

Only additions. Both modules are unpublished (0.0.0), and no existing function changes.
