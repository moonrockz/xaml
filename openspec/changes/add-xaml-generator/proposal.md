# Proposal

## Why

A struct with a codec is described twice: once by its declaration, and once by an implementation of `Xaml` that repeats every field
three times. A field that is added to the struct has to be added there too. MoonBit has no derives for traits of a library. Its way is
attributes that the compiler ignores, and a tool that reads them and writes code before the build.

Enums are where descriptions by hand are longest, and where the codecs have a gap. A case can only hold one value of another described
type. Cases such as `Rectangle(width~ : Double, height~ : Double)` and `Empty` need a struct each, only for XAML.

## What Changes

- Add the module `moonrockz/xaml-codegen`, a command-line program that reads MoonBit files and writes the `Xaml` implementations of the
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
- `#xaml.type` is for enums too. An enum without values is an enumeration, such as `Priority="High"`. In any other enum, each case is an
  element with the values of the case as its members:

  ```moonbit
  #xaml.type(namespace="urn:shapes")
  pub(all) enum Shape {
    Circle(radius~ : Double)
    Rectangle(width~ : Double, height~ : Double)
    Label(String)
    Group(Array[Shape])
    #xaml.case(inline=true)
    Picture(Image)
    Empty
  }
  ```

  ```xml
  <Group xmlns="urn:shapes">
    <Circle Radius="1.5"/>
    <Rectangle Width="2" Height="3"/>
    <Label>hi</Label>
    <Image Source="logo.png"/>
    <Empty/>
  </Group>
  ```

  A case with `inline=true` is the element of the value that it holds, such as a struct with a codec of its own.
- Add to `moonrockz/xaml` what these cases need: `XamlChoice::add_object` for a case that is an element with members, and
  `XamlChoice::add_constant` for a case without values. They work in descriptions by hand too. Nothing that exists changes.
- A build rule runs it, so `moon check`, `moon build` and `moon test` write the code again after a change. `moonx` runs the program, so
  nobody has to install it:

  ```moonbit
  rule(name: "xaml", command: "moonx moonrockz/xaml-codegen@<version> $input -o $output")
  dev_build(rule: "xaml", input: "models.mbt", output: "models.g.mbt")
  ```

- Mistakes in attributes, such as `defualt=false`, stop the build with the file, line and column. The compiler says nothing about them.
- `--check` fails when a generated file is not up to date, for CI.

### Out of scope

- Types with a text form such as `1,2`. Their description is the two functions that the user writes, so a generator adds nothing.
  Implementations written by hand work as members of generated ones, and the other way round.
- Checks of a whole value, fields that are not in the document, and anything else that the attributes do not cover. Such a type is
  described by hand.
- Generic types, tuple structs and lists of lists. The codecs cannot describe most of them either.
- Enums that other packages can extend (`extenum`), and error types.
- Registrations with `XamlTypeDefinition`, and dependency objects with their properties and events.
- Reading `moon.pkg` or writing the build rule into it. The README shows the two lines.
- Code from XAML files, such as `InitializeComponent` of WPF.

## Capabilities

### New Capabilities

- `xaml-codec-generator`: attributes on MoonBit types, and the program that writes their `Xaml` implementations.

### Modified Capabilities

- `xaml-codecs`: cases of a choice that are elements of their own, with members or without values.

## Impact

- New published module `moonrockz/xaml-codegen`. Its root package is the program, and the package `internal/generator` has the rest. It has
  no API for other modules.
- New module `moonrockz/xaml-codegen-probes`, which is never published. It has annotated types with their generated code, and tests that
  read and write them.
- Published module `moonrockz/xaml`, package `moonrockz/xaml`: two new functions of `XamlChoice`. `moonrockz/dependency-object` does not
  change. A program that uses generated code depends on `moonrockz/xaml` only.
- New dependencies of `moonrockz/xaml-codegen`: `moonbitlang/parser` and `moonbitlang/lexer` for MoonBit source, and `moonbitlang/async`
  for files. All three are from the MoonBit team.
- The lists of modules in `moon.work`, `scripts/publish.mbtx`, `scripts/release.mbtx`, `site/site.json` and the READMEs, and a new task
  `mise run generate`.
