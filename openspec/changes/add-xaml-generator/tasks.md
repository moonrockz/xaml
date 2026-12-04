# Tasks

The epic and one task for each group are created in Beads when the implementation starts. Each group ends with `mise run format`,
`mise run lint`, `mise run validate` and `mise run test`, which runs the tests on wasm, wasm-gc, js and native.

## 1. Cases with members in the codecs

- [x] 1.1 Add `XamlChoice::add_object` with the members of the values that `unwrap` gives, and describe `XamlKey::object` with the same code (design G11); verify with the scenarios of "Cases with members" and all existing tests of codecs without a change
- [x] 1.2 Add `XamlChoice::add_constant`; verify with the scenarios of "Cases without values"
- [x] 1.3 Add an enum with cases of each kind to the property test of random graphs; verify that it passes on all four targets and finds a case that loses its identity
- [x] 1.4 Document both in `pkgs/xaml/src/README.mbt.md` with an `mbt check` example of an enum with labelled values and an empty case; verify with `mise run test`

## 2. Structs

- [x] 2.1 Add the module `moonrockz/xaml-codegen` to `moon.work`, with the package `internal/generator`, which reads sources with `moonbitlang/parser` and collects problems with their places (design G1, G2, G7); verify with the scenarios "Syntax error" and "Type without attributes" on all four targets
- [x] 2.2 Generate the key and the implementation of a struct with `#xaml.type` and `#xaml.member(name=...)` (design G3, G4, G6); verify with snapshots of the code and the scenario "Two members with one name"
- [x] 2.3 Add lists, maps, `content` and `is_name`; verify with snapshots and the failing scenarios of "Lists, maps, content and names"
- [x] 2.4 Add defaults (design G5); verify with the failing scenarios of "Defaults", a test of each number type with its smallest, its largest and a too large value, and a test of texts with quotes, escapes and braces
- [x] 2.5 Refuse unknown attributes and arguments, attributes in other places, and declarations without a description; verify with the scenarios of "Mistakes in attributes" and "Types that have no description"
- [x] 2.6 Add a property test that generates random structs with attributes, and checks that the output has no syntax error, is the same for CRLF and has each field once, and another one that breaks random sources and checks that the generator gives code or problems; verify that both pass on all four targets

## 3. The program and the probes

- [x] 3.1 Add the root package with the command line, `--check`, `--help` and `--version`, for wasm and native, and its version to `version_files` in `scripts/versions.mbtx`; verify with the scenarios of "The command", "Checking without writing" and "File that is not there" in tests of `scripts/generate.mbtx`, which `mise run test:scripts` runs; they are not a feature file, because steps of moonspec cannot start a process
- [x] 3.2 Add `mise run generate` with `scripts/generate.mbtx`, which builds the program and runs it for the probes, and run it with `--check` in `mise run lint` (design G9); verify that `mise run lint` fails after a field is added to a probe
- [x] 3.3 Add the module `moonrockz/xaml-codegen-probes` with the structs of the specification of codecs and their generated code; verify with the scenarios of "Implementations from attributes", "Names in XAML" and "Code that compiles", the other scenarios of "Defaults" and "Lists, maps, content and names", and a package that uses types of another one
- [x] 3.4 Test the program as the command of a `dev_build` rule in a temporary workspace; verify with the scenarios of "Build rules" in `mise run test:scripts`

## 4. Enums

- [x] 4.1 Generate enumerations with the names of their cases (design G10); verify with the scenarios of "Enums without values" and a probe
- [x] 4.2 Generate cases with values and without (design G10, G11); verify with the scenarios of "Enums with values", "Two elements with one name" and "Cases with the names of other constructors", and a probe with a case of each kind that is written and read
- [x] 4.3 Add `#xaml.case`, and `#xaml.member` with `of`; verify with the scenarios of "Attributes of cases", "Inline cases" and "Attribute of a field on a case", and probes of an inline struct that has the enum in a list and of a struct that is in two enums
- [x] 4.4 Add enums to the property tests of 2.6, and the enums of the specification of codecs to the probes; add a property test that writes and reads random values of a generated enum with shared cases, and compares values and physical equality; verify that all pass on all four targets

## 5. Documentation and release

- [x] 5.1 Write the README of `moonrockz/xaml-codegen` with the rule, the attributes, an annotated type with its code, what is described by hand, and how to use the program from a checkout until the first release; verify with `mise run generate -- --check`, which compares the example with the probes
- [x] 5.2 Link to it from the READMEs of `moonrockz/xaml` and its root package, the root `README.md`, `docs/README.md` and the home page, and add the module to `site/site.json` and the terms to `CONTEXT.md`; verify with `mise run build:site` and screenshots of the changed pages in both themes
- [x] 5.3 Add the module to `scripts/publish.mbtx`, `public_modules` in `scripts/release.mbtx`, `AGENTS.md` and the release skill; verify with `moon package --list` in the module and `mise run validate`
- [x] 5.4 Run `mise run check`, `mise run test:scripts` and `mise run build:site` on the last commit

## Workflow follow-up

- Archive the change after it is merged.
- After the first release to mooncakes.io, try the documented `moonx` rule in a new project.
