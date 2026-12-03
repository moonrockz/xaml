# moonrockz/dependency-object

Dependency objects for MoonBit: objects whose property values the library stores and resolves, with default values,
coercion, change notification and value inheritance, as `DependencyObject` in WPF, `BindableObject` in .NET MAUI and
`AvaloniaObject` in Avalonia. Elements also have routed events, as in WPF.

**Status:** in development and unpublished. You can register types and properties, set, coerce and observe values, build
trees of elements, inherit values in them and raise events that go through them. The changes `add-dependency-object` and
`add-routed-events` in `openspec/changes/` have the specifications.

| Package | Purpose |
| --- | --- |
| `moonrockz/dependency-object` | [Types, properties, objects and their values](src/README.mbt.md), and `version()` |
| `moonrockz/dependency-object/events` | [Routed events](src/events/README.mbt.md) of these types |
| `moonrockz/dependency-object/path` | [Property paths](src/path/README.mbt.md), as WPF's `PropertyPath` |

The module does not depend on `moonrockz/xaml`. You can use it without XAML. It targets wasm, wasm-gc, js and native.
