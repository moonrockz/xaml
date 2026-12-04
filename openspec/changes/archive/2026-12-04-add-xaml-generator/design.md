# Design

## Context

See proposal.md for the reasons. The codecs (decisions F1 to F9 in the archived design of `add-xaml-codecs`) are made so that a generator
can write them: one key and one implementation for each type, and no names of the types of the fields.

Facts that shape the design. Each was tried with MoonBit 1.0.0-rc1 and the merged codecs, except where it names its source. The prototype
has about 450 lines, and its code passed tests on all four targets:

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
- The values of an enum case have no attributes in the syntax of MoonBit. The case itself can have several.
- The compiler warns about a `guard` that does not cover all cases, so getters of one case cannot be partial functions.
- A constructor of the package hides one of the core library: with a case `Some` in the package, `Some(x)` can mean that one.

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

`moonrockz/xaml-codegen` is a module beside `moonrockz/xaml`, because the parser is of no use to a program that only reads XAML. No module
imports it. Its root package is the program, so a rule names `moonrockz/xaml-codegen@<version>`. All modules of this repository share one
version, so the version of the rule is that of `moonrockz/xaml`. The owner chose the name on 2026-12-04.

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
| `#xaml.type` | A struct or an enum | `namespace`, and `name` if the type has a name in XAML |
| `#xaml.case` | A case of an enum | `name`, `inline` |
| `#xaml.member` | A field, or a case for one of its values | `name`, `default`, `content`, `is_name`, and on a case `of` with the label of the value |

The arguments have the names that the functions of `XamlObjectType` use. `is_name` stands for `add_name`, because `name` is the name of
the member. A type needs one attribute, and a field or case only what is unusual. The namespace is required, except for an enum in which
every case is inline.

There is one attribute for structs and enums, because the declaration says which of them it is.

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
// Generated by xaml-codegen from models.mbt. Do not edit.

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
- Constructors have the names of their types, also in patterns, such as `Option::Some` and `Shape::Circle`, so cases of the user hide none.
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
lists in lists, two members with one name, two contents, two elements with one name in one namespace, and two inline cases with the same
type. The codecs also refuse these when the program runs, so the generator does so before: an empty namespace, a `name` that is no
XAML name, an optional value of an optional one, and a default `Char` above U+FFFF. An argument that would have no effect is a mistake
too, such as `name` in `#xaml.type` of an enum with values, or `name` of an inline case. The program does not write to a file that is one of its
inputs. It cannot see whether a type has an implementation of `Xaml`. The compiler reports that at the generated line with the member.

It writes nothing after a problem, so the last good code stays for editors.

### G8: Generated files are committed (Call)

Moon does not run the rule for dependencies, so a published package needs its generated files. `--check` compares without writing, for
CI and for packages that run the program in another way than with `dev_build`. Those packages name the file in `formatter(ignore: ...)`
of `moon.pkg`. The generator breaks lines as `moon fmt` does it for usual lengths only, and `moon fmt` would change the others.

### G9: Tests in this repository (Call)

The rule of users cannot be used here, because the version that it names is not published yet. `mise run generate` builds the program from
source and runs it for the files of `moonrockz/xaml-codegen-probes`, and `mise run lint` does so with `--check`. This module has the
types of the specification of codecs with attributes, their generated code, and tests that read and write them on all four targets.

A test of the task scripts makes a small workspace with a `dev_build` rule that runs the built program with `moonrun`, as `moonx` does. It
tries the first build, a changed struct and a mistake.

The README of the module shows an annotated type and its code. Both are in files of the probes too, and `mise run generate -- --check`
fails when the README has other text.

### G10: A case of an enum is an element (Call)

XAML has objects of different classes in one list. The cases of an enum are what MoonBit has for this, so a case is an element with the name
of the case, and its values are its members. An enum in which no case has a value is an enumeration, because that is the XAML for it.

| Case | Document |
| --- | --- |
| `Rectangle(width~ : Double, height~ : Double)` | `<Rectangle Width="2" Height="3"/>` |
| `Label(String)` | `<Label>hi</Label>` |
| `Group(Array[Shape])` | `<Group><Empty/></Group>` |
| `Line(Double, Double)` | `<Line Item1="1" Item2="2"/>` |
| `Empty` | `<Empty/>` |
| `Picture(Image)` with `inline=true` | `<Image Source="logo.png"/>` |

Values without labels need names. F# has the same question for its union cases. It calls the only one `Item` and several ones `Item1`,
`Item2` and so on, so .NET programs know these names. The rule counts the values without a label, so in `Bar(String, width~ : Double)` the
text is `Item` and the content.

Alternatives:

- *Every case with one value is inline*, as `XamlChoice::add_case` has it. Then `Radius(Double)` and `Width(Double)` are both a
  number and cannot be told apart, and the generator does not know whether the value has an element.
- *An error for values without labels.* Enums such as `Line(Double, Double)` are usual in MoonBit, and the user may not own their labels.
- *Text for a case without values in an attribute*, as in `Shape="Empty"`. The member takes any object, so its text is an `x:String`.

### G11: Cases with members in the codecs (Call)

`XamlCodec::choice` can only have cases that hold a value of another described type. A hidden struct for each case would do for the
generator, but it would be a new object each time. One shape in two places would be written twice, and come back as two. So the enum value
itself is the XAML object:

```moonbit
@xaml.XamlCodec::choice(cases => {
  cases.add_object(circle_key, it => if it is Circle(radius~) { Some(radius) } else { None }, object => {
    let radius = object.add_member("Radius", it => it)
    members => Shape::Circle(radius=members.get(radius))
  })
  cases.add_constant(empty_key, Shape::Empty, it => it is Empty)
})
```

- `add_object(key, unwrap, describe)` describes the values that `unwrap` gives for its case, or `None` for another case. Several values
  are a tuple. The members read from them, and the key and the identity are those of the enum value. `describe` is the same function as for
  `XamlKey::object`, which is the case in which `unwrap` gives the value itself.
- `add_constant(key, value, is_case)` is for a case without values. Such values have no identity in MoonBit, so they are equal and
  never references, as values of a type with a text.
- Each case has a key of its own, in a top-level `let` as for other types.

In the prototype both needed about 90 lines. The tests of the codecs passed without a change, and 5 000 nested cases were written and read on
all four targets. The alternative is a function that says whether a value is of the case, and getters that take the whole enum. These are
partial functions, and the compiler warns about them.

### Deliberate differences from System.Xaml

| .NET | Here | Reason |
| --- | --- | --- |
| Members are the public properties | Members are all fields, also private ones | A value is created from all its fields |
| Names are those of the properties | `story_points` is `StoryPoints` | The documents look like those of .NET |
| `[DefaultValue]` only says what is not written | `default` is also what a document without the member gives | The codecs have it so, because the value is created at once |
| `[RuntimeNameProperty("Id")]` and `[ContentProperty("Tasks")]` are on the type | `is_name` and `content` are on the field | The documents are the same |
| An enumeration has the numbers of its declaration | It has the positions of the cases | The codecs have it so |
| Elements of one member have a common base class | They are the cases of one enum | MoonBit has no classes. The documents are the same |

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
- [An enum without values gets a case with a value, and `Shape="Empty"` is an element from then on] → The README says that this changes the
  documents, as a new required field of a struct does.
- [Several enums in one namespace have a case `Empty` or `Other`] → This is an error with both names. `#xaml.case(name=...)` gives one of them
  another name, and enums in different namespaces do not meet.
- [There are two ways to describe a type] → The README of `moonrockz/xaml` keeps the trait first, because the generated code is made of it,
  and links to the generator.

## Migration Plan

Only additions, also in `moonrockz/xaml`. `moonrockz/xaml-codegen` joins the modules that a release publishes. It depends on
no other one, so the order is free.
