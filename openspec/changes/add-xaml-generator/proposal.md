# Proposal

## Why

A struct with a codec is described twice: once by its declaration, and once by an implementation of `Xaml` that repeats every field
three times. A field that is added to the struct has to be added there too. MoonBit has no derives for traits of a library. Its way is
attributes that the compiler ignores, and a tool that reads them and writes code before the build.

## What Changes

- Add the module `moonrockz/xaml-gen`, a command-line program that reads MoonBit files and writes the `Xaml` implementations of the
  types with `#xaml` attributes.

  ```moonbit
  #xaml.type(namespace="urn:tasks")
  pub(all) struct Task {
    #xaml.member(is_name=true)
    id : String
    title : String
    #xaml.member(default=false)
    done : Bool
    after : Task?
    #xaml.member(content=true)
    tasks : Array[Task]
  }
  ```

  From this it writes the key and the implementation that the README of `moonrockz/xaml` shows today. A field without attributes is a
  member too, and `story_points` is the member `StoryPoints`.
- `#xaml.type` is for structs and for enums without values, and `#xaml.choice` for enums whose cases hold other types.
- A build rule runs it, so `moon check`, `moon build` and `moon test` write the code again after a change. `moonx` runs the program, so
  nobody has to install it:

  ```moonbit
  rule(name: "xaml", command: "moonx moonrockz/xaml-gen@<version> $input -o $output")
  dev_build(rule: "xaml", input: "models.mbt", output: "models.g.mbt")
  ```

- Mistakes in attributes, such as `defualt=false`, stop the build with the file, line and column. The compiler says nothing about them.
- `--check` fails when a generated file is not up to date, for CI.

### Out of scope

- Types with a text form such as `1,2`. Their description is the two functions that the user writes, so a generator adds nothing.
  Implementations written by hand work as members of generated ones, and the other way round.
- Checks of a whole value, fields that are not in the document, and anything else that the attributes do not cover. Such a type is
  described by hand.
- Generic types, tuple structs, lists of lists, and enum cases with several values. The codecs cannot describe most of them either.
- Registrations with `XamlTypeDefinition`, and dependency objects with their properties and events.
- Reading `moon.pkg` or writing the build rule into it. The README shows the two lines.
- Code from XAML files, such as `InitializeComponent` of WPF.

## Capabilities

### New Capabilities

- `xaml-codec-generator`: attributes on MoonBit types, and the program that writes their `Xaml` implementations.

### Modified Capabilities

None.

## Impact

- New published module `moonrockz/xaml-gen`. Its root package is the program, and the package `internal/generator` has the rest. It has
  no API for other modules.
- New module `moonrockz/xaml-gen-probes`, which is never published. It has annotated types with their generated code, and tests that
  read and write them.
- `moonrockz/xaml` and `moonrockz/dependency-object` do not change. A program that uses generated code depends on `moonrockz/xaml` only.
- New dependencies of `moonrockz/xaml-gen`: `moonbitlang/parser` and `moonbitlang/lexer` for MoonBit source, and `moonbitlang/async`
  for files. All three are from the MoonBit team.
- The lists of modules in `moon.work`, `scripts/publish.mbtx`, `scripts/release.mbtx`, `site/site.json` and the READMEs, and a new task
  `mise run generate`.
