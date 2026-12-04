# Spec Delta

## Purpose

Defines the attributes that describe MoonBit types for XAML, and the program that reads them and writes the implementations of `Xaml`,
so that a type is described in its declaration only.

Unless a scenario says otherwise, `Task` is a struct with `#xaml.type(namespace="urn:tasks")` and the field `title : String`, and the
program reads `models.mbt` and writes `models.g.mbt`. "Generating fails" means that the program exits with a code other than 0, names
the problem and its place as `file:line:column`, and leaves the output file as it was.

## ADDED Requirements

### Requirement: Implementations from attributes

The program SHALL write an implementation of `Xaml` for every type with `#xaml.type` or `#xaml.choice` in its inputs, and for no other
type. Every field of such a struct SHALL be a member, in the order of the fields. The implementation SHALL read and write the same
documents as one by hand with the same members.

#### Scenario: Struct without attributes on its fields
- **WHEN** the struct `Task` has the fields `title : String`, `done : Bool` and `after : Task?`
- **THEN** `from_text` reads `<Task xmlns="urn:tasks" Title="a" Done="True"/>` as a `Task`, and `Title` and `Done` are required

#### Scenario: Same documents as by hand
- **WHEN** the structs and enums of the specification of codecs are described with attributes
- **THEN** the documents of its scenarios give the same values, and the values the same documents, on wasm, wasm-gc, js and native

#### Scenario: Member that is described by hand
- **WHEN** a field has a type with an implementation of `Xaml` that the user wrote
- **THEN** the generated implementation uses it

#### Scenario: Type without attributes
- **WHEN** a file has another struct without `#xaml.type`
- **THEN** the output has nothing for it

### Requirement: Names in XAML

A type SHALL have its own name and the namespace of `#xaml.type`, which is a text or the name of a constant. A member SHALL have the
name of its field without underscores, with the first letter and each letter after an underscore in upper case. The argument `name`
SHALL replace either name.

#### Scenario: Name of a field
- **WHEN** fields are named `title`, `story_points` and `dueDate`
- **THEN** their members are `Title`, `StoryPoints` and `DueDate`

#### Scenario: Other names
- **WHEN** the struct `WorkItem` has `name="Task"` in `#xaml.type`, and its field `at` has `#xaml.member(name="Place")`
- **THEN** documents have the element `Task` and its member `Place`

#### Scenario: Namespace in a constant
- **WHEN** a file has `const TASKS : String = "urn:tasks"` and two types with `#xaml.type(namespace=TASKS)`
- **THEN** both types are in the namespace `urn:tasks`

#### Scenario: Two members with one name
- **WHEN** a struct has the fields `due_date` and `dueDate`
- **THEN** generating fails with the place of the second field and the name `DueDate`

### Requirement: Defaults

`#xaml.member(default=...)` SHALL give a member its default: `true`, `false`, the name of a constant, of a value or of an enum case, or a
text. The text SHALL be the value of a `String`, the one character of a `Char`, or a number. For an optional member the default SHALL be
`None`, one of these in `Some(...)`, or the name of a constant or value.

#### Scenario: Default of each kind
- **WHEN** fields have the defaults `false` for a `Bool`, `Low` for an enum, `"none"` for a `String`, `"-1.5"` for a `Double`, `Some("7")` for an `Int?` and `usual_limit` for an `Int64`
- **THEN** a document without these members gives these values, with the value of `usual_limit` for the last one

#### Scenario: Text for a type that has none
- **WHEN** a field of the struct type `Point` has `default="1,2"`
- **THEN** generating fails with the place of the field, and the message says to name a constant

#### Scenario: Text that is not a number
- **WHEN** a field of the type `Int` has `default="many"`
- **THEN** generating fails with the place of the field and the text `many`

#### Scenario: Number without quotes
- **WHEN** a field has `default=0`, which the syntax of MoonBit attributes does not have
- **THEN** generating fails with the place of the attribute, and the message says that a number needs quotes

### Requirement: Lists, maps, content and names

A field of the type `Array` SHALL be a list and one of the type `Map` a map. `#xaml.member(content=true)` SHALL make a member the content
of its type, and `#xaml.member(is_name=true)` SHALL make a `String` the name of the object. A struct SHALL have at most one of each.

#### Scenario: Content and name
- **WHEN** `Task` has `id : String` with `is_name=true` and `tasks : Array[Task]` with `content=true`
- **THEN** `<Task xmlns="urn:tasks" Title="a"><Task Id="b" Title="c"/></Task>` gives a task with the task `b` in `tasks`
- **AND** `x:Reference` finds that task by `b`

#### Scenario: Two contents
- **WHEN** two fields of a struct have `content=true`
- **THEN** generating fails with the place of the second one

#### Scenario: Name that is not a text
- **WHEN** a field of the type `Int` has `is_name=true`
- **THEN** generating fails with the place of the field

#### Scenario: List with a default
- **WHEN** a field of the type `Array[String]` has a default
- **THEN** generating fails with the place of the field, because a list that is not given is empty

### Requirement: Enums

An enum without values in its cases and with `#xaml.type` SHALL be an enumeration of the names of all its cases.
`#xaml.member(name=...)` on a case SHALL replace its name.

#### Scenario: Enumeration
- **WHEN** the enum `Priority` has `#xaml.type(namespace="urn:tasks")`, the case `Low`, and the case `Highest` with `#xaml.member(name="VeryHigh")`
- **THEN** `Priority="VeryHigh"` gives `Highest`, and writing it gives the same text

#### Scenario: Case with a value
- **WHEN** an enum with `#xaml.type` has the case `Other(String)`
- **THEN** generating fails with the place of the case, and the message names `#xaml.choice`

### Requirement: Choices

An enum with `#xaml.choice` SHALL be a choice between the types of its cases, each of which holds one value without a label.

#### Scenario: Choice
- **WHEN** the enum `Shape` has `#xaml.choice` and the cases `Circle(Circle)`, `Group(Group)` and `Label(String)`
- **THEN** a list of shapes takes the elements `Circle` and `Group` and texts, and writing it gives the same elements

#### Scenario: Case that holds nothing
- **WHEN** an enum with `#xaml.choice` has the case `Empty`
- **THEN** generating fails with the place of the case

#### Scenario: Namespace of a choice
- **WHEN** an enum has `#xaml.choice(namespace="urn:shapes")`
- **THEN** generating fails with the place of the attribute, because a choice has no name in XAML

### Requirement: Code that compiles

The generated code SHALL compile without warnings in the package of its types, whatever the names of the fields are, when that package
imports `moonrockz/xaml` as `@xaml`. Other packages SHALL be able to use the implementation, unless the type is private.

#### Scenario: Names that the generated code could use itself
- **WHEN** the fields of a struct are named `t`, `m`, `it`, `key`, `object` and `members`
- **THEN** the generated code compiles, and the members have the values of their own fields

#### Scenario: Type of another package
- **WHEN** a package has a `pub(all)` struct with generated code, and another package calls `from_text` for it
- **THEN** the call compiles

#### Scenario: Private struct and struct without fields
- **WHEN** one struct is `priv`, and another one has no fields
- **THEN** the generated code of both compiles without warnings

### Requirement: Mistakes in attributes

Every attribute that starts with `#xaml.` SHALL be one that the program knows, with arguments that it knows, on a declaration that it is
for. Anything else SHALL make generating fail. The program SHALL report the problems of all inputs in one run, in the order of their
places.

#### Scenario: Misspelled argument
- **WHEN** the attribute `#xaml.member(defualt=false)` stands at line 8, column 3 of `models.mbt`
- **THEN** generating fails with `models.mbt:8:3`, the word `defualt` and the arguments that there are

#### Scenario: Misspelled attribute
- **WHEN** a field has `#xaml.mebmer(default=false)`
- **THEN** generating fails with the place of the attribute

#### Scenario: Attribute in a type that is not described
- **WHEN** a field has `#xaml.member(name="Id")` and its struct has no `#xaml.type`
- **THEN** generating fails with the place of the attribute

#### Scenario: Several mistakes
- **WHEN** two attributes in one file and one in another file are wrong
- **THEN** the program names all three places

#### Scenario: Missing namespace
- **WHEN** a struct has `#xaml.type` without arguments
- **THEN** generating fails with the place of the attribute and the word `namespace`

### Requirement: Types that have no description

A declaration with `#xaml.type` that the attributes cannot describe SHALL make generating fail with its place and the reason.

#### Scenario: Generic struct
- **WHEN** `struct Page[T]` has `#xaml.type`
- **THEN** generating fails, because a type with parameters has no XAML name

#### Scenario: Tuple struct
- **WHEN** `struct Version(Int, Int)` has `#xaml.type`
- **THEN** generating fails, and the message names the description with a text

#### Scenario: List in a list
- **WHEN** a field has the type `Array[Array[Int]]` or `Array[Int]?`
- **THEN** generating fails with the place of the field

#### Scenario: Function
- **WHEN** a function has `#xaml.type`
- **THEN** generating fails with the place of the attribute

### Requirement: Inputs that cannot be read

An input that does not exist or has a syntax error SHALL make generating fail with the message of the error.

#### Scenario: Syntax error
- **WHEN** a field in `models.mbt` has no type
- **THEN** generating fails with the place of the error in `models.mbt`

#### Scenario: File that is not there
- **WHEN** an input does not exist
- **THEN** the program exits with a code other than 0 and names the path of the input

### Requirement: The command

The program SHALL take one or more input files and one output file after `-o`, and SHALL write the code for all inputs to it. The output
SHALL depend only on the texts and names of the inputs and on the version of the program, and SHALL have LF line breaks and a first line
that says which files it is from.

#### Scenario: Two inputs
- **WHEN** the inputs are `models.mbt` and `shapes.mbt`
- **THEN** the output has the implementations for the types of both, and its first line names both files

#### Scenario: Windows line breaks
- **WHEN** an input has CRLF line breaks
- **THEN** the output is the same as for LF

#### Scenario: Input without attributes
- **WHEN** no type in the inputs has an attribute
- **THEN** the output has only the first line, and the program exits with 0

#### Scenario: Wrong command line
- **WHEN** `-o` or the inputs are missing, or there is an unknown option
- **THEN** the program writes how to use it and exits with a code other than 0

### Requirement: Checking without writing

With `--check` the program SHALL write nothing, and SHALL fail when the output file is missing or has other code than it would write.
Line breaks SHALL not count as a difference.

#### Scenario: Field that was added
- **WHEN** a field is added to `Task` and the program runs with `--check`
- **THEN** it exits with a code other than 0 and names `models.g.mbt`

#### Scenario: Up to date
- **WHEN** the program wrote `models.g.mbt`, git changed its line breaks to CRLF, and the program runs with `--check`
- **THEN** it exits with 0

### Requirement: Build rules

The program SHALL work as the command of a `dev_build` rule of a package, with nothing installed but the MoonBit toolchain.

#### Scenario: First build
- **WHEN** `moon check` runs in a package with the rule and without the generated file
- **THEN** the file is written and the check passes

#### Scenario: Changed struct
- **WHEN** a field is added to a struct and `moon check` runs
- **THEN** the generated code has the new member

#### Scenario: Mistake
- **WHEN** an attribute has a misspelled argument and `moon check` runs
- **THEN** the check fails and shows the message of the program with its place
