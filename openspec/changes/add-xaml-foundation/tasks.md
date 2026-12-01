# Tasks

## 1. Node stream and schema context

Bead: `xaml-nm4.1` (epic `xaml-nm4`)

- [ ] 1.1 Add `moonrockz/xaml/nodes` with the node kinds, `XamlValue`, the reader and writer traits and the transfer operation
- [ ] 1.2 Add `moonrockz/xaml/schema` with the schema context builder, the built-in XAML language namespace and attached member lookup
- [ ] 1.3 Add tests for balanced-stream errors, duplicate registrations and lookups on wasm, wasm-gc, js and native
- [ ] 1.4 Run `mise run format`, `mise run lint` and `mise run validate`

## 2. Dependency properties

Bead: `xaml-nm4.2` (epic `xaml-nm4`)

- [ ] 2.1 Add `moonrockz/xaml/dependency` with registration, typed `DependencyProperty[T]`, metadata and validation
- [ ] 2.2 Add effective value resolution, `set_value`, `clear_value`, `read_local_value` and `coerce_value`
- [ ] 2.3 Add change notification, attached properties and metadata overrides for derived owner types
- [ ] 2.4 Add tests for every scenario of the `dependency-properties` spec, and property tests for notification order on all four targets
- [ ] 2.5 Run `mise run format`, `mise run lint` and `mise run validate`

## 3. XAML text reader

Bead: `xaml-nm4.3` (epic `xaml-nm4`)

- [ ] 3.1 Add the pinned `Milky2018/xml@0.6.1` dependency to `pkgs/xaml/moon.mod` and import it only in `moonrockz/xaml/reader` (design D5)
- [ ] 3.2 Add `moonrockz/xaml/reader` with object elements, attribute and property element syntax, content properties and collections
- [ ] 3.3 Add attached member syntax and markup extension syntax
- [ ] 3.4 Add diagnostics with line, column and UTF-16 ranges for malformed XML and for unknown types and members
- [ ] 3.5 Add the 100 000-level nesting stress test and malformed-input property tests on all four targets
- [ ] 3.6 Run `mise run format`, `mise run lint` and `mise run validate`

## 4. XAML writers and loading

Bead: `xaml-nm4.4` (epic `xaml-nm4`)

- [ ] 4.1 Add the XAML text writer in `moonrockz/xaml/writer` with escaping, namespace declarations and attribute syntax selection
- [ ] 4.2 Add round-trip property tests: read, write and read again gives an equal node stream
- [ ] 4.3 Add the object writer with factories, setters, value converters, collections, dictionaries and `x:Name`
- [ ] 4.4 Map XAML members to dependency properties and add the attached-property load scenario
- [ ] 4.5 Add the load entry point that reads a `String` and constructs the root object
- [ ] 4.6 Document the packages and each deliberate difference from System.Xaml and WPF in the package READMEs
- [ ] 4.7 Run `mise run check` and `mise run test:scripts`
