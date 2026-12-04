# Design

## Context

See proposal.md for the reasons. The codecs (decisions F1 to F9 in the archived design of `add-xaml-codecs`) are made so that a generator
can write them: one key and one implementation for each type, and no names of the types of the fields.

Facts that shape the design. Each was tried with MoonBit 1.0.0-rc1 and the merged codecs, except where it names its source. The prototype
has about 340 lines, and its code passed tests on all four targets:

- The compiler accepts attributes with a prefix, such as `#xaml.type(...)`, and does not look at them. Misspelled ones have no effect.
- Arguments of attributes are texts, `true`, `false`, names, calls and lists. There are no numbers. The parser keeps an attribute outside
  of this syntax as a text.
- The parser gives a text argument as it stands in the source, with its escapes. So it can be copied into a literal.
- `dev_build` writes its output before the compiler looks for files, also when the output does not exist yet. `moon fmt` skips these
  outputs. When the command fails, `moon check` shows what it printed and fails.
- Moon does not run `dev_build` for packages that are dependencies (documentation of `moon.pkg`).
- `moonx` runs programs for linear-memory Wasm from mooncakes.io, at a pinned version and without an installation (documentation of
  `moonx`).
- The file access of `moonbitlang/async` did not build for js and wasm-gc. The parser works on all four targets.
- The program takes 0.2 s for a file with the types of the specification of codecs.

## Goals / Non-Goals

**Goals:**

- The declaration of a type is its whole description in the usual case.
- The generated code is what a person would write, so a reader of the README of `moonrockz/xaml` understands it and can take it over.
- A mistake in an attribute is never silent.

**Non-Goals:**

- A general tool for derives in MoonBit.
- All that a description by hand can do.
- Types in the generator. It knows names such as `Array` and `Int` from the source text, and the compiler checks the rest.

## Decisions

### G1: A program in a module of its own (Owner, 2026-12-03)

`moonrockz/xaml-gen` is a module beside `moonrockz/xaml`, because the parser is of no use to a program that only reads XAML. No module
imports it. Its root package is the program, so a rule names `moonrockz/xaml-gen@<version>`. All modules of this repository share one
version, so the version of the rule is that of `moonrockz/xaml`.

The package `internal/generator` is a function from names and texts of files to the code or a list of problems. It is tested on all four
targets. The root package reads and writes files, and is for wasm and native.

### G2: The official parser, and code as text (Call)

The generator reads MoonBit with `moonbitlang/parser`, as `moonspec` does, and writes the code as text in the layout of the README.

Alternatives:

- *[`moonast`](https://github.com/moonbitstack/moonast)*, which reads attributes and fills templates. An earlier prototype used it and was
  shorter. But the generator runs on the machine of everyone who builds with it, and moonast is a young third-party package on top of
  the same parser. It also gives types as text, and the generator has to tell `Array[Array[Int]]` from `Array[Int]`.
- *The formatter in `moonbitlang/parser`*: it did not break long lines as `moon fmt` does, so it gives no more than text does.
- *A search in the text*, without a parser: comments and strings would count, and places and syntax errors would be lost.

### G3: Three attributes (Call)

| Attribute | On | Arguments |
| --- | --- | --- |
| `#xaml.type` | A struct, or an enum without values | `namespace` (required), `name` |
| `#xaml.choice` | An enum whose cases hold other types | None |
| `#xaml.member` | A field, or a case of an enum with `#xaml.type` | Field: `name`, `default`, `content`, `is_name`. Case: `name` |

The arguments have the names that the functions of `XamlObjectType` use. `is_name` stands for `add_name`, because `name` is the name of
the member. A struct needs one attribute, and a field only what is unusual.

A choice has an attribute of its own because it has no name and no namespace in XAML. With `#xaml.type` for both, the namespace would be
required or forbidden by what the cases hold.

Content is on the field, as `[Content]` of Avalonia, and not on the type with the name of the property, as `[ContentProperty]` of WPF and
MAUI. On the field it needs no name that can be wrong.

The namespace can be the name of a constant, so a file states it once. An option of the command would state it far from the types, and
types of two namespaces could not share a file. `[XmlnsDefinition]` of .NET maps whole assemblies, which MoonBit has no place for.

### G4: Names of members (Call)

`story_points` is `StoryPoints`: the first letter and each one after an underscore become upper case, and the underscores go. Other
letters stay, so `dueDate` is `DueDate`. XAML names of .NET are in this form. Names of types and of enum cases are in it already, so they
stay.

### G5: Defaults are values of MoonBit, with texts for what attributes cannot hold (Call)

`default=false`, `default=Low` and `default=usual_limit` are written into the code as they are, and the compiler checks their types.
Numbers have no syntax in attributes, so they are texts: `default="5"`. The generator decides by the type in the declaration:

| Type of the field | `default="..."` is |
| --- | --- |
| `String` | The text |
| `Char` | The character |
| `Byte`, `Int16`, `Int`, `Int32`, `Int64`, `Float`, `Double` | The number, which has to be a literal of MoonBit |
| Any other one | An error that says to name a constant |

An optional field has `Some("5")`, so that `default=limit` can be a value that is optional itself.

The alternative is the text of XAML for every type, as `[DefaultValue(typeof(Point), "1,2")]` of .NET has it. It would be converted when
the program runs, so a mistake in it would be found late.

### G6: What the code looks like (Call)

```moonbit
// Generated by xaml-gen from models.mbt. Do not edit.

///|
let xaml_key_Task : @xaml.XamlKey[Task] = @xaml.XamlKey::new(
  "urn:tasks", "Task",
)

///|
pub impl @xaml.Xaml for Task with fn xaml_codec() {
  xaml_key_Task.object(object => {
    let m_title = object.add_member("Title", it => it.title)
    let m_done = object.add_member("Done", it => it.done, default=false)
    members => Task::{
      title: members.get(m_title),
      done: members.get(m_done),
    }
  })
}
```

- The key has the name of the type as it is, so two types never share one.
- The variables have the prefix `m_`, so no field hides `object` or `members`, or a constant that a default names. In the first
  prototype a field `t` did.
- `pub impl` is for every type that is not `priv`. Without `pub`, other packages cannot call `from_text` for the type.
- The struct is created with a record literal. A constructor function of the struct does not run, so a type with checks in it has to be
  described by hand. The README says so.
- `@xaml` is the name that `moonrockz/xaml` has without an alias. The generator does not read `moon.pkg`, so a package with another alias
  cannot use it.

### G7: Mistakes (Call)

The generator looks at every attribute that starts with `#xaml.`, also on functions and on fields of types that it does not describe, and
refuses what it does not know. It collects the problems of all inputs, sorts them by file and place, and prints one line for each, such as
`models.mbt:8:3: ...`, which terminals and editors make a link. An attribute has one place for all its arguments.

It refuses what it can see in the declaration and what would be an error in generated code or at run time: generic types, tuple structs,
lists in lists, two members with one name, two contents. It cannot see whether a type has an implementation of `Xaml`. The compiler
reports that at the generated line with the member.

It writes nothing after a problem, so the last good code stays for editors.

### G8: Generated files are committed (Call)

Moon does not run the rule for dependencies, so a published package needs its generated files. `--check` compares without writing, for
CI and for packages that run the program in another way than with `dev_build`.

### G9: Tests in this repository (Call)

The rule of users cannot be used here, because the version that it names is not published yet. `mise run generate` builds the program from
source and runs it for the files of `moonrockz/xaml-gen-probes`, and `mise run lint` does so with `--check`. This module has the types of
the specification of codecs with attributes, their generated code, and tests that read and write them on all four targets.

A test of the task scripts makes a small workspace with a `dev_build` rule that runs the built program with `moonrun`, as `moonx` does. It
tries the first build, a changed struct and a mistake.

The README of the module shows an annotated type and its code. Both are in files of the probes too, and `mise run generate -- --check`
fails when the README has other text.

### Deliberate differences from System.Xaml

| .NET | Here | Reason |
| --- | --- | --- |
| Members are the public properties | Members are all fields, also private ones | A value is created from all its fields |
| Names are those of the properties | `story_points` is `StoryPoints` | The documents look like those of .NET |
| `[DefaultValue]` only says what is not written | `default` is also what a document without the member gives | The codecs have it so, because the value is created at once |
| `[RuntimeNameProperty("Id")]` and `[ContentProperty("Tasks")]` are on the type | `is_name` and `content` are on the field | The documents are the same |
| An enumeration has the numbers of its declaration | It has the positions of the cases | The codecs have it so |

## Risks / Trade-offs

- [The syntax of MoonBit changes, and a file that uses new syntax fails] → The rule names one version of the program, and each release
  takes the newest parser that works with its toolchain. The README says to raise both together.
- [`moonx` with this program from mooncakes.io cannot be tried before the first release] → `moonspec` is run this way. The test of the rule
  uses the same Wasm file and the same runner. After the first release the documented rule is tried in a new project.
- [The program runs on every machine that builds the package, with access to files] → It reads its inputs and writes its output, and its
  dependencies are from the MoonBit team. The version is pinned.
- [An alias such as `type Count = Int` hides a number, and a user type can be named `Array`] → The first gives an error that says to name a
  constant, and the second one an error of the compiler in the generated code.
- [The parser is recursive, so a type that nests thousands of levels deep overflows the stack] → The input is the code of the user, which
  the compiler reads too. The rule of this repository about nesting is for documents.
- [There are two ways to describe a type] → The README of `moonrockz/xaml` keeps the trait first, because the generated code is made of it,
  and links to the generator.

## Migration Plan

Only additions. `moonrockz/xaml-gen` joins the modules that a release publishes. It depends on no other one, so the order is free.
