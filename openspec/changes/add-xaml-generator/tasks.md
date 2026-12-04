# Tasks

The epic and one task for each group are created in Beads when the implementation starts. Each group ends with `mise run format`,
`mise run lint`, `mise run validate` and `mise run test`, which runs the tests on wasm, wasm-gc, js and native.

## 1. Structs

- [ ] 1.1 Add the module `moonrockz/xaml-gen` to `moon.work`, with the package `internal/generator`, which reads sources with `moonbitlang/parser` and collects problems with their places (design G1, G2, G7); verify with the scenarios "Syntax error" and "Type without attributes" on all four targets
- [ ] 1.2 Generate the key and the implementation of a struct with `#xaml.type` and `#xaml.member(name=...)` (design G3, G4, G6); verify with snapshots of the code and the scenario "Two members with one name"
- [ ] 1.3 Add lists, maps, `content` and `is_name`; verify with snapshots and the failing scenarios of "Lists, maps, content and names"
- [ ] 1.4 Add defaults (design G5); verify with the failing scenarios of "Defaults", a test of each number type with its smallest, its largest and a too large value, and a test of texts with quotes, escapes and braces
- [ ] 1.5 Refuse unknown attributes and arguments, attributes in other places, and declarations without a description; verify with the scenarios of "Mistakes in attributes" and "Types that have no description"
- [ ] 1.6 Add a property test that generates random structs with attributes, and checks that the output has no syntax error, is the same for CRLF and has each field once, and another one that breaks random sources and checks that the generator gives code or problems; verify that both pass on all four targets

## 2. The program and the probes

- [ ] 2.1 Add the root package with the command line, `--check`, `--help` and `--version`, for wasm and native, and its version to `version_files` in `scripts/versions.mbtx`; verify with the scenarios of "The command", "Checking without writing" and "File that is not there" in a feature file that `mise run test:scripts` runs
- [ ] 2.2 Add `mise run generate` with `scripts/generate.mbtx`, which builds the program and runs it for the probes, and run it with `--check` in `mise run lint` (design G9); verify that `mise run lint` fails after a field is added to a probe
- [ ] 2.3 Add the module `moonrockz/xaml-gen-probes` with the structs of the specification of codecs and their generated code; verify with the scenarios of "Implementations from attributes", "Names in XAML" and "Code that compiles", the other scenarios of "Defaults" and "Lists, maps, content and names", and a package that uses types of another one
- [ ] 2.4 Test the program as the command of a `dev_build` rule in a temporary workspace; verify with the scenarios of "Build rules" in `mise run test:scripts`

## 3. Enums and choices

- [ ] 3.1 Generate enumerations with the names of their cases; verify with the scenarios of "Enums" and a probe
- [ ] 3.2 Generate choices from `#xaml.choice`; verify with the scenarios of "Choices", and probes of a choice that has itself in a list of one of its cases and of a type in two choices
- [ ] 3.3 Add enums to the property tests of 1.6, and the enums of the specification of codecs to the probes; verify that both pass on all four targets

## 4. Documentation and release

- [ ] 4.1 Write the README of `moonrockz/xaml-gen` with the rule, the attributes, an annotated type with its code, what is described by hand, and how to use the program from a checkout until the first release; verify with `mise run generate -- --check`, which compares the example with the probes
- [ ] 4.2 Link to it from the READMEs of `moonrockz/xaml` and its root package, the root `README.md`, `docs/README.md` and the home page, and add the module to `site/site.json` and the terms to `CONTEXT.md`; verify with `mise run build:site` and screenshots of the changed pages in both themes
- [ ] 4.3 Add the module to `scripts/publish.mbtx`, `public_modules` in `scripts/release.mbtx`, `AGENTS.md` and the release skill; verify with `moon package --list` in the module and `mise run validate`
- [ ] 4.4 Run `mise run check`, `mise run test:scripts` and `mise run build:site` on the last commit

## Workflow follow-up

- Archive the change after it is merged.
- After the first release to mooncakes.io, try the documented `moonx` rule in a new project.
