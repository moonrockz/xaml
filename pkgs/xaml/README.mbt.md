# moonrockz/xaml

XAML for MoonBit: readers, writers and dependency objects.

**Status:** scaffold. This module exposes only `version()`. The packages below are the
intended boundaries; each one arrives with its OpenSpec change and implementation.

| Package | Purpose |
| --- | --- |
| `moonrockz/xaml/nodes` | XAML node stream values: namespace declarations, objects, members and values |
| `moonrockz/xaml/schema` | XAML schema context: registered types, members, directives and namespace mappings |
| `moonrockz/xaml/reader` | XAML readers, starting with a XAML text reader with diagnostics |
| `moonrockz/xaml/writer` | XAML writers: a XAML text writer and an object writer that constructs objects |
| `moonrockz/xaml/dependency` | Dependency objects, dependency properties, metadata and value resolution |

See the `add-xaml-foundation` change in `openspec/changes/` for the proposed behavior.

