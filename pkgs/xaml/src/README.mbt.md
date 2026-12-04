# Parse and save objects

The package `moonrockz/xaml`.

XAML as a serialization format: `parse` creates your objects from a XAML document, and `save` writes them as one.

MoonBit has no reflection, so you first register your types in a schema context: their names in XAML, and the
constructors, setters and getters to call. The example does it for a `Task`, which has an id, a title, a task that comes
before it, and smaller tasks. `@xaml`, `@schema` and `@nodes` are the packages `moonrockz/xaml`, `moonrockz/xaml/schema`
and `moonrockz/xaml/nodes`.

```mbt check
///|
priv struct Task {
  mut id : String
  mut title : String
  mut done : Bool
  mut after : @nodes.XamlValue
  tasks : Array[@nodes.XamlValue]
}

///|
let task_type : @nodes.XamlTypeName = @nodes.XamlTypeName::new(
  "urn:tasks", "Task",
)

///|
/// Puts a `Task` in a XAML value and takes it out again.
let task_key : @nodes.ObjectKey[Task] = @nodes.ObjectKey::new()

///|
fn task_of(target : @nodes.XamlObject) -> Task raise {
  guard task_key.unwrap(target) is Some(task) else {
    raise @schema.ValueError("not a Task")
  }
  task
}

///|
fn task_context() -> @schema.SchemaContext raise {
  let task = @schema.XamlTypeDefinition::new("urn:tasks", "Task")
    .object_key(task_key)
    .add_constructor([], (_, _) => {
      let task = { id: "", title: "", done: false, after: Null, tasks: [], }
      Object(task_key.wrap(task_type, task))
    })
    .add_member(
      "Id",
      value_type=@schema.string_type,
      getter=target => String(task_of(target).id),
      setter=(target, value) => {
        if value is String(id) {
          task_of(target).id = id
        }
      },
      default_value=String(""),
    )
    // `{x:Reference docs}` finds the task with the id `docs`.
    .aliased_member(Name, "Id")
    .add_member(
      "Title",
      value_type=@schema.string_type,
      getter=target => String(task_of(target).title),
      setter=(target, value) => {
        if value is String(title) {
          task_of(target).title = title
        }
      },
    )
    .add_member(
      "Done",
      value_type=@schema.boolean_type,
      getter=target => Bool(task_of(target).done),
      setter=(target, value) => {
        if value is Bool(done) {
          task_of(target).done = done
        }
      },
      default_value=Bool(false),
    )
    .add_member(
      "After",
      value_type=task_type,
      getter=target => task_of(target).after,
      setter=(target, value) => task_of(target).after = value,
      default_value=Null,
    )
    // The elements in a `Task` element are its smaller tasks.
    .collection(
      (target, item) => task_of(target).tasks.push(item),
      item_type=task_type,
    )
    .item_enumerator(target => ReadOnlyArray::from_array(task_of(target).tasks))
  @schema.SchemaContextBuilder::new().add_type(task).build()
}

///|
test "parse, change and save" {
  let context = task_context()
  let text =
    #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Release">
    #|  <Task Id="docs" Title="Write the docs" />
    #|  <Task Title="Publish" After="{x:Reference docs}" />
    #|</Task>
  let { root, .. } = @xaml.parse(text, context)
  guard root is Object(release) &&
    task_of(release).tasks is [docs, Object(publish)] else {
    fail("no tasks")
  }
  assert_eq(task_of(publish).title, "Publish")
  // `After` has the same object as the list.
  assert_true(task_of(publish).after == docs)
  task_of(publish).done = true
  inspect(
    @xaml.save(root, context),
    content=(
      #|<Task xmlns="urn:tasks" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Release">
      #|  <Task Id="docs" Title="Write the docs"/>
      #|  <Task After="{x:Reference docs}" Done="True" Title="Publish"/>
      #|</Task>
    ),
  )
}
```

`Done` and `After` have default values, so `save` writes them only when they differ. `After` has the object of another
element, so `save` writes a reference to it. An object that is in several places and has no name gets one, such as
`__ReferenceID0`.

## Functions

| Function | What it does |
| --- | --- |
| `parse(text, context, settings?)` | Creates the objects of a document. The result has the `root` and `root_name_scope`, which finds named objects |
| `load(reader, context, settings?)` | Does the same for the nodes of any reader |
| `save(value, context, settings?)` | Writes an object and everything that it reaches as an indented document with LF line breaks |

`parse` and `load` take [`LoadSettings`](writer/README.mbt.md#load-settings). `save` takes `SaveSettings`:

| Argument of `SaveSettings::new` | Meaning |
| --- | --- |
| `writer_mode?` | `RoundTrip`, the default, keeps every text, and gives an error where no document can. `SystemXaml` writes what System.Xaml writes, which can lose empty texts and white space |
| `require_explicit_content_visibility?` | Writes a collection without a setter only when its member says so. Off by default |

To copy objects without a text, load from an object reader:

```mbt check
///|
test "copy objects" {
  let context = task_context()
  let { root, .. } = @xaml.parse(
    "<Task xmlns='urn:tasks' Title='Release' />", context,
  )
  let settings = @reader.ObjectReaderSettings::new(construction_first=true)
  let reader = @reader.XamlObjectReader::new(root, context, settings~)
  let copy = @xaml.load(reader, context).root
  guard copy is Object(task) else { fail("no task") }
  assert_eq(task_of(task).title, "Release")
  assert_true(copy != root)
}
```

## Fill an object that exists

`parse` usually creates the root. With `root_object` in the settings it sets the members of your object, so a function that
makes an object can fill it from a document:

```mbt check
///|
/// A `Task` with the title and the smaller tasks of a release.
fn new_release(text : String) -> Task raise {
  let release = {
    id: "release",
    title: "",
    done: false,
    after: Null,
    tasks: [],
  }
  let root_object = task_key.wrap(task_type, release)
  let settings = @xaml.LoadSettings::new(root_object~)
  ignore(@xaml.parse(text, task_context(), settings~))
  release
}

///|
test "fill an object" {
  let release = new_release(
    (
      #|<Task xmlns="urn:tasks" Title="Release">
      #|  <Task Title="Write the docs" />
      #|</Task>
    ),
  )
  assert_eq(release.id, "release")
  assert_eq(release.title, "Release")
  assert_eq(release.tasks.length(), 1)
}
```

When the document has an error, `parse` raises it and the object keeps what was set before. So `new_release` gives no
object then. [The object writer](writer/README.mbt.md#a-root-object) says which types fit, what `x:Class` does, and why text
alone, as in `<Point>1,2</Point>`, gives another object.

## Errors

The functions raise an `XamlWriteError`. `ReaderFailed` has diagnostics: what is wrong in the document, or why an object
cannot be saved. `InvalidNode` is a value or a member that does not fit, with its place in the document if there is one.

```mbt check
///|
test "an error with its place" {
  let text = "<Task xmlns='urn:tasks' Done='maybe' />"
  let context = task_context()
  let place = try @xaml.parse(text, context) catch {
    InvalidNode(span=Some(span), ..) =>
      text[span.start.offset:span.end.offset].to_owned()
    error => raise error
  } noraise {
    _ => fail("no error")
  }
  assert_eq(place, "maybe")
}
```

There is no result after an error, but constructors and setters that ran before it keep their effects, also on an object in
`root_object`.

## What comes back

A saved graph of objects loads again as an equal one, with shared objects and circles. These do not:

- An object that its own constructor arguments need. The document is saved and does not load, as in System.Xaml.
- Objects that nest deeper than `max_depth` of `LoadSettings`, which is 512, unless you load with a higher limit.
- Values that are not in registered members, items or entries.
- An object in two name scopes, which is written for each of them and loads as two objects.

`save` knows the objects and not the document that they came from. It writes the value that a markup extension gave and not the
extension, and no event handlers, `xml:base` or `x:Class`.

On native and wasm, objects that refer to each other in a circle are not freed until you break the circle.
[Memory](../README.mbt.md#memory) says more.

## The packages behind it

`parse` is the [text reader](reader/README.mbt.md#the-text-reader) with the
[object writer](writer/README.mbt.md#the-object-writer), and `save` is the
[object reader](reader/README.mbt.md#the-object-reader) with the [text writer](writer/README.mbt.md#the-text-writer).
Their READMEs say how objects are created, which form each value gets, and what differs from System.Xaml.
