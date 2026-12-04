# Proposal

## Why

To load one `Task` struct today, a user writes about 70 lines: an object key, an unwrap function, a mutable struct with
`XamlValue` fields, and a getter and a setter for each member. JSON needs `#derive(ToJson, FromJson)`. MoonBit cannot derive
traits that a library defines, but a trait can still reduce the work to a short description of each type, and that
description is what a later code generator would write.

## What Changes

- Add the trait `Xaml` to the package `moonrockz/xaml`. Its one method returns the format of a type: its XAML name, its
  members, and how a value is created from them.
- Add `from_text`, which gives a value of the type that the caller asks for, and `to_text`, which takes one. Neither needs a
  schema context: it comes from the format.

  ```moonbit
  let task_key : @xaml.XamlKey[Task] = @xaml.XamlKey::new("urn:tasks", "Task")

  impl @xaml.Xaml for Task with fn xaml_format() {
    task_key.object(t => {
      let id = t.add_name("Id", it => it.id)
      let title = t.add_member("Title", it => it.title)
      let done = t.add_member("Done", it => it.done, default=false)
      let after = t.add_member("After", it => it.after)
      let tasks = t.add_list("Tasks", it => it.tasks, content=true)
      m => {
        id: m.get(id),
        title: m.get(title),
        done: m.get(done),
        after: m.get(after),
        tasks: m.get(tasks),
      }
    })
  }

  let release : Task = @xaml.from_text(text)
  let saved = @xaml.to_text(release)
  ```

- Values are created once from all their members, so the structs need no `mut` fields and hold plain MoonBit types such as
  `Bool`, `Task?`, `Array[Task]` and `Map[String, Int]`.
- Formats exist for structs, for enums without payloads, for types with a text form such as `1,2`, and for enums whose cases
  hold other described types, which is how MoonBit expresses a list of different elements.
- `Bool`, `Byte`, `Int16`, `Int`, `Int64`, `Float`, `Double`, `Char`, `String`, `XamlDecimal`, `XamlTimeSpan`, `XamlUri` and
  optional values have formats already.
- References, names, shared objects, markup compatibility and places of errors work as with `parse` and `save`.
- The README of the package starts with the trait. Registering types by hand moves to the README of `schema`.

### Out of scope

- A generator that writes the implementation from attributes on a struct. It is the next change, in a module of its own.
- Objects that refer to each other in a circle, and filling an object that exists. A value that is created at once cannot
  do either. `XamlTypeDefinition` keeps covering both.
- Dependency objects, events, attached members, markup extensions and constructors with arguments in a format.
- Described types inside a schema context that is built by hand, and types registered by hand inside a format.
- Generic user types such as `Page[T]`, and lists of lists.
- Other text or data formats.

## Capabilities

### New Capabilities

- `xaml-formats`: describing how MoonBit values are loaded from XAML text and saved as XAML text, with the trait `Xaml`.

### Modified Capabilities

None.

## Impact

- Published module `moonrockz/xaml`, package `moonrockz/xaml`: new public types `Xaml`, `XamlFormat`, `XamlKey`,
  `XamlObjectType`, `XamlChoice`, `Member`, `Members` and `FormatError`, and the functions `from_text` and `to_text`. `parse`, `load` and
  `save` do not change.
- The packages `nodes`, `schema`, `reader` and `writer` do not change. The formats use only their public API.
- `moonrockz/dependency-object` does not change. There are no new dependencies.
- The READMEs of `moonrockz/xaml` and `moonrockz/xaml/schema`, the home page of the website, and `CONTEXT.md`.
