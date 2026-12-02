# moonrockz/dependency-object

Dependency objects for MoonBit: objects whose property values the library stores and resolves, with default values,
coercion, change notification and value inheritance, as `DependencyObject` in WPF, `BindableObject` in .NET MAUI and
`AvaloniaObject` in Avalonia.

**Status:** a scaffold. The module has only `version()`. The `add-dependency-object` change in `openspec/changes/` describes
what it will contain.

The module does not depend on `moonrockz/xaml`. You can use it without XAML.

The module targets wasm, wasm-gc, js and native.
