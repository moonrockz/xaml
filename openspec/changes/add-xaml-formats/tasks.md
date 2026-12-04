# Tasks

The Beads issues of the groups are created when the proposal is accepted. Each group ends with `mise run format`, `mise run lint`,
`mise run validate` and `mise run test`, which runs the tests on wasm, wasm-gc, js and native.

## 1. Structs with primitive members

Bead: not created yet

- [ ] 1.1 Add `Xaml`, `XamlFormat`, `XamlKey` and `XamlKey::object` with `add_member`, `Member` and `Members`, the loading object and the end callback, and `from_text` and `to_text` with a context that is built once per key (design F1 to F5, F9); verify with the scenarios of "Values from text", "Values to text", "Members of an object" and "Checks of a value", except "Depth limit" and "Deep value", which need lists
- [ ] 1.2 Add the formats of the primitives from the existing property conversions, and of optional values with the default none (design F8); verify with the scenarios of "Primitive values" and "Optional members", and a property test that writes and reads structs of random primitives
- [ ] 1.3 Add required members and defaults; verify with the scenarios of "Required members and defaults", including the places of the errors
- [ ] 1.4 Collect the problems of a description and raise them, with the conflicts of the schema context, as `FormatError` (design F8); verify with the scenarios "Two members with one name", "Two types with one name" and "Optional of an optional", and a test that a key made by a function gives the error of two types with one name
- [ ] 1.5 Document keys, members and errors with `mbt check` examples in `pkgs/xaml/src/README.mbt.md`, and add format, key and loading object to `CONTEXT.md`; verify with `mise run test`

## 2. Containers, names and references

Bead: not created yet

- [ ] 2.1 Add `add_list` and `add_map` with their hidden types and `content` (design F3, F6); verify with the scenarios of "Lists", "Maps", "Map keys without a text", "Depth limit" and "Deep value"
- [ ] 2.2 Add `add_name` and the loop that creates the values that wait for later objects (design F4); verify with the scenarios of "Names and references" and "Circles of references", and a test with the chain of 100 000 tasks in both directions on all four targets
- [ ] 2.3 Add the hash of the primitive and enumeration members (design F5); verify with the scenarios of "Objects found again by their values", and record the times for 10 000 and 100 000 objects per target in the README of the package
- [ ] 2.4 Add a property test that writes and reads random graphs of tasks with shared values and without circles, and compares members and physical equality; verify that it passes on all four targets and finds a broken hash
- [ ] 2.5 Document lists, maps, names, references and what does not come back; verify with `mise run test`

## 3. Enumerations, text types and choices

Bead: not created yet

- [ ] 3.1 Add `XamlKey::enumeration` with the registered enumerations of `schema`; verify with the scenarios of "Enumerations", and tests for `1`, `Low, High` and a number without a name
- [ ] 3.2 Add `XamlKey::text` with a type converter and a value equality; verify with the scenarios of "Types with a text form"
- [ ] 3.3 Add `XamlFormat::choice` (design F7); verify with the scenarios of "Choices" and "Cases that cannot be told apart", a test of an optional case, and a test of a type that is in two choices
- [ ] 3.4 Document them with one example of each; verify with `mise run test`

## 4. Documentation as a whole

Bead: not created yet

- [ ] 4.1 Start the README of `moonrockz/xaml` with the `Task` example of the trait, and move the example that registers `Task` by hand to the README of `schema` with a list of what only it can do: circles, filling an object, dependency objects, events, attached members and markup extensions; verify that every example is in an `mbt check` fence and `mise run test` passes
- [ ] 4.2 Change the code and the text of the website's home page, the root `README.md` and the README of the module to the trait; verify with `mise run build:site` and screenshots of the home page in both themes
- [ ] 4.3 Check the API diff in `pkg.generated.mbti` against the names in the design, and run `mise run check` on the last commit
