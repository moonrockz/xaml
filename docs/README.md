# XAML for MoonBit

Two libraries, for wasm, wasm-gc, js and native. Both are in development and not published yet. You can already use them from a
checkout of the [repository](https://github.com/moonrockz/xaml).

- [`moonrockz/xaml`](../pkgs/xaml/README.mbt.md) creates values and objects from XAML documents and writes them as documents.
- [`moonrockz/dependency-object`](../pkgs/dependency-object/README.mbt.md) has dependency properties, a logical tree, routed
  events and property paths. It does not need XAML.

The behaviour is that of System.Xaml and WPF. MoonBit has no reflection, so you describe your types in code.

## Where to start

| You want to | Read |
| --- | --- |
| Read and write your structs and enums as XAML | [Read and write values](../pkgs/xaml/src/README.mbt.md) |
| Load objects that refer to each other, or fill an object that exists | [Types registered by hand](../pkgs/xaml/src/schema/README.mbt.md#types-registered-by-hand) |
| Write your own markup extension or type converter | [XAML writers](../pkgs/xaml/src/writer/README.mbt.md#markup-extensions-and-converters) |
| Work with XAML nodes or text without objects | [XAML readers](../pkgs/xaml/src/reader/README.mbt.md) and [XAML writers](../pkgs/xaml/src/writer/README.mbt.md) |
| Give objects properties with defaults, coercion, inheritance and change handlers | [Dependency objects](../pkgs/dependency-object/src/README.mbt.md) |
| Send events up and down a tree of elements | [Routed events](../pkgs/dependency-object/src/events/README.mbt.md) |
| Read, set or observe a value such as `Child.Width` | [Property paths](../pkgs/dependency-object/src/path/README.mbt.md) |
| Create a tree of controls from a document | [XAML schema](../pkgs/xaml/src/schema/README.mbt.md) |

The examples on these pages run as tests on every target. The
[specifications](https://github.com/moonrockz/xaml/tree/main/openspec/specs) list every requirement with its scenarios, and the
[README of `moonrockz/xaml`](../pkgs/xaml/README.mbt.md#deliberate-differences-from-systemxaml) lists the differences from System.Xaml.
