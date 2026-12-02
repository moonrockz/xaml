# moonrockz/dependency-object

Dependency objects for MoonBit: objects whose property values the library stores and resolves, with default values,
coercion, change notification and value inheritance, as `DependencyObject` in WPF, `BindableObject` in .NET MAUI and
`AvaloniaObject` in Avalonia.

**Status:** in development and unpublished. You can register types and properties, set, coerce and observe values, and
build trees of elements. Values are not inherited yet. The `add-dependency-object` change in `openspec/changes/` has the specifications.

| Package | Purpose |
| --- | --- |
| `moonrockz/dependency-object` | [Types, properties, objects and their values](src/README.mbt.md), and `version()` |

The module does not depend on `moonrockz/xaml`. You can use it without XAML. It targets wasm, wasm-gc, js and native.
