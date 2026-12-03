# moonrockz/dependency-object/path

Property paths with the syntax and the behavior of WPF's `PropertyPath`, such as `Customer.Orders[0].Total`. A path names a value that
you reach from an object through its properties.
`@path` in the examples is this package, and `@dependency` is `moonrockz/dependency-object`.

## The text of a path

| Text | What it is |
| --- | --- |
| `Child.Width` | the property `Width` of the value of the property `Child` |
| `Order[0]`, `Cells[1,2]` | the indexer, with one or more arguments |
| `[0]` | the indexer of the source |
| `(Grid.Row)`, `Child.(local:Grid.Row)` | a property of the type `Grid`, such as an attached property |
| `.`, or nothing | the source itself |

White space around a name means nothing.

`parse` reads the text, and raises a `PathParseError` with a code, a message and the place in the text:

```mbt check
///|
test "an error in a path" {
  let error = try @path.parse("Order[0") catch {
    error => error.to_string()
  } noraise {
    _ => fail("expected an error")
  }
  inspect(error, content="an indexer has no `]`, at [5, 7) of the path")
}
```

### Types in a path

A type such as `Grid` in `(Grid.Row)` is found by a `PathResolver`. It gets the prefix, if there is one, and the name. A path without
types needs no resolver.

```mbt check
///|
let grid_type : @dependency.OwnerType = try! @dependency.register_owner_type(
  "Grid",
)

///|
let row : @dependency.DependencyProperty[Int32] = try! @dependency.register_attached(
  "Row",
  grid_type,
  @dependency.int_key,
  default_value=0,
)

///|
let resolver : @path.PathResolver = @path.PathResolver::new(
  owner=(prefix, name) => {
    match (prefix, name) {
      (None, "Grid") => grid_type
      (None, _) => raise UnknownType
      _ => raise UnknownPrefix
    }
  },
  argument_type=(_, name) => {
    guard name is "String" else { raise UnknownType }
    Some(
      @path.ArgumentType::new("String", text => {
        @dependency.string_key.wrap(text)
      }),
    )
  },
)

///|
test "a type in a path" {
  let path = @path.parse("( Grid . Row )", resolver~)
  guard path.segments()[:] is [Qualified(Dependency(found), ..)] else {
    fail("not a property")
  }
  assert_eq(found, row.info())
  inspect(path, content="(Grid.Row)")
}
```

The property belongs to the type or to one from which it derives.

Parentheses without a dot only mark a name: `(Width)` is `Width`. In them a name can have all characters, also white space, so
`( Width )` is another name, and `()` is the empty one.

### Arguments

An argument is text, which the indexer converts. `^` makes the next character a part of the text, such as a `,` or a bracket, or white
space at the beginning. An argument can also have a type, which `argument_type` of the resolver finds:

```mbt check
///|
/// The arguments of the indexer in `text`.
fn arguments(text : String) -> Array[String] raise {
  guard @path.parse(text, resolver~).segments()[:] is [Indexer(arguments)] else {
    fail("not an indexer")
  }
  arguments
  .iter()
  .map(argument => {
    match argument {
      Text(text) => text
      Typed(type_name~, text~, ..) => "\{type_name}: \{text}"
    }
  })
  .collect()
}

///|
test "arguments" {
  assert_eq(arguments("[a, b]"), ["a", "b"])
  assert_eq(arguments("[a^,b]"), ["a,b"])
  assert_eq(arguments("[(String)a, b]"), ["String: a", "b"])
  // Brackets nest one level deep.
  assert_eq(arguments("[a[1,2]]"), ["a[1,2]"])
  // Escaped white space stays when it comes last, but not in a typed argument.
  assert_eq(arguments("[^ a^ ]"), [" a "])
  assert_eq(arguments("[^ a^  ]"), [" a"])
  assert_eq(arguments("[(String)^ a^ ]"), ["String: a"])
  // One empty argument.
  assert_eq(arguments("[ ]"), [""])
  // Text, because there is no value after it, or no type in it.
  assert_eq(arguments("[(a)]"), ["(a)"])
  assert_eq(arguments("[()]"), ["()"])
}
```

When `argument_type` gives `None`, the argument is the text as it was written, with the parentheses. It raises an error when the
type has to exist.

### Print and compare

`print` gives a text that `parse` reads as an equal path. `print_with` lets a `PathNamer` name the types, for a text that will have
other prefixes. Two paths are equal when their names, the properties of their types, and their arguments are, so the prefixes do not
matter.

## Registries

A path works with one registry, the one of the process unless you pass another one with `registry~` to `parse`. The types that the
resolver finds have to be of this registry.

## Differences from WPF

MoonBit forces these:

1. **Typed arguments are equal when their types and texts are.** An `AnyValue` has no equality.
2. **A path belongs to a registry.** WPF has one set of types for the process.

These follow Avalonia and MAUI, which agree with each other and not with WPF:

- `A..B`, `A.` and `A[]` are errors. WPF accepts them.
- `[()]` and `[()x]` are the texts `()` and `()x`. In WPF they are the empty text and `x`.

These parts of the syntax of WPF are missing, and are errors:

- `/`, the current item of a collection view. WPF also takes the current item when a path names a property that the collection does
  not have, and this package does not.
- Path parameters, such as `(0)` and `[(0)]`.
- Generic types and static properties in parentheses.
- A name that starts with `#`, which WPF reads as any other name. Avalonia uses it for the names of elements.
