<p align="center">
  <img src="docs/assets/xaml-badge.png" width="240" alt="The Moonrockz bunny with a tree of objects between two angle brackets">
</p>

# moonrockz/xaml

XAML for MoonBit. The [website](https://moonrockz.github.io/xaml/) has the documentation and the API.

This repository brings XAML to the MoonBit ecosystem:

- **XAML readers**: read a XAML document into a XAML node stream, with diagnostics for malformed input
  (in the style of System.Xaml `XamlReader` and `XamlXmlReader`).
- **XAML writers**: write a XAML node stream back to XAML text, or construct objects from it
  (in the style of `XamlWriter`, `XamlXmlWriter` and `XamlObjectWriter`).
- **Dependency objects**: dependency objects and dependency properties with metadata, default values,
  change notification, coercion and value inheritance in a logical tree (in the style of WPF `DependencyObject` and
  `DependencyProperty`).
- **Routed events**: events that go up or down the logical tree, with handlers for elements and for types (in the style of WPF
  `EventManager`).

MoonBit has no runtime reflection, so you describe your types in code. See [CONTEXT.md](CONTEXT.md) for the terms.

## Status

Version 0.x: a minor release can have breaking changes, which the [changelog](CHANGELOG.md) lists. You can use XAML as a serialization format: `from_text` creates a value of your type from a XAML document, and
`to_text` writes one. [The example](pkgs/xaml/src/README.mbt.md) describes a struct for both in a few lines, and
[`xaml-codegen`](pkgs/xaml-codegen/README.mbt.md) writes these lines from attributes in the declaration. The XAML
readers and writers below them are usable alone. [Markup compatibility](pkgs/xaml/src/reader/README.mbt.md#markup-compatibility)
(`mc:Ignorable`) leaves out the design-time attributes of Visual Studio and Blend.

[Types registered by hand](pkgs/xaml/src/schema/README.mbt.md#types-registered-by-hand) can do what a description cannot, such as
circles of references and objects that exist before the document is read. [`openspec/specs`](openspec/specs) has the specifications.

[Dependency objects](pkgs/dependency-object/src/README.mbt.md) have values with coercion and change
notification, a logical tree in which values are inherited,
[routed events](pkgs/dependency-object/src/events/README.mbt.md) and
[property paths](pkgs/dependency-object/src/path/README.mbt.md), which read, set and observe them. XAML
documents can [create them, set their properties and add handlers](pkgs/xaml/src/schema/README.mbt.md).

| Module | Path | Use it with |
| --- | --- | --- |
| [`moonrockz/xaml`](https://mooncakes.io/docs/moonrockz/xaml) | [`pkgs/xaml`](pkgs/xaml/README.mbt.md) | `moon add moonrockz/xaml` |
| [`moonrockz/xaml-codegen`](https://mooncakes.io/docs/moonrockz/xaml-codegen) | [`pkgs/xaml-codegen`](pkgs/xaml-codegen/README.mbt.md) | [A build rule](pkgs/xaml-codegen/README.mbt.md#set-it-up) |
| [`moonrockz/dependency-object`](https://mooncakes.io/docs/moonrockz/dependency-object) | [`pkgs/dependency-object`](pkgs/dependency-object/README.mbt.md) | `moon add moonrockz/dependency-object` |

The libraries target wasm, wasm-gc, js and native. `xaml-codegen` is a program for the build.

## Development

[mise](https://mise.jdx.dev) pins every tool, including the MoonBit toolchain and OpenSpec.

```sh
mise trust
mise install
mise run hooks:install
```

| Task | What it does |
| --- | --- |
| `mise run format` | Format MoonBit code |
| `mise run generate` | Write the code that `xaml-codegen` gives for types in this repository |
| `mise run lint` | Check YAML, MoonBit formatting, `moon check` and generated code |
| `mise run validate` | Check the workspace structure, versions and OpenSpec specs and changes |
| `mise run test` | Run the tests on wasm, wasm-gc, js and native (args: targets) |
| `mise run build` | Build all targets (args: targets, `--release`) |
| `mise run check` | Run lint, validate, test and build, as CI does |
| `mise run test:scripts` | Test the task scripts in `scripts/` |
| `mise run build:site` | Build the website in `_site/` and check its links |
| `mise run dev:site` | Build the website and serve it at <http://127.0.0.1:4173/xaml/> |
| `mise run openspec:validate` | Validate OpenSpec specs and changes in strict mode |
| `mise run openspec:sync` | Regenerate the OpenSpec agent skills after a CLI upgrade |

Requirements and designs are in [`openspec/`](openspec/) and use the default OpenSpec
`spec-driven` schema. Work is tracked with [Beads](https://github.com/steveyegge/beads).
See [AGENTS.md](AGENTS.md) for the repository conventions and the release process.

## License

[Apache-2.0](LICENSE)
