# Proposal

## Why

MoonBit has no library that reads, writes or materializes XAML, and no dependency property system.
UI toolkits, design tools and configuration formats in the moonrockz ecosystem need both. This
change defines the foundation that later work (bindings, styles, templates, code generation) builds on.

## What Changes

- Add a XAML node stream: immutable node values and the reader and writer contracts that produce
  and consume them, in the style of System.Xaml `XamlReader` and `XamlWriter`.
- Add a XAML schema context built from explicit registrations of XAML types, members, namespace
  mappings, factories, setters and value converters. MoonBit has no runtime reflection.
- Add a XAML text reader that reads a XAML document into a node stream with source positions and
  diagnostics, in the style of `XamlXmlReader`.
- Add a XAML text writer that writes a node stream as a XAML document, in the style of `XamlXmlWriter`.
- Add an object writer that constructs an object graph from a node stream through the schema
  context, in the style of `XamlObjectWriter`, and a load entry point in the style of `XamlServices.Parse`.
- Add dependency objects and dependency properties: registration, attached properties, metadata
  with default values, change callbacks and coercion, local values and effective value resolution,
  in the style of WPF `DependencyObject` and `DependencyProperty`.

### Out of scope

- Data binding, styles, triggers, templates, resources and resource lookup.
- Property value inheritance through an element tree and animation value layers.
- An object reader (`XamlObjectReader`) that serializes an existing object graph.
- BAML, compiled XAML, `x:Class` code generation and XAML-to-MoonBit code generation.
- Any UI framework or rendering.
- File and stream I/O. The library takes and returns `String` values.

## Capabilities

### New Capabilities

- `xaml-node-stream`: XAML node values, node kinds, and the reader and writer contracts.
- `xaml-schema-context`: registered XAML types, members, directives, namespace mappings and value converters.
- `xaml-text-reader`: reading a XAML document into a node stream, with diagnostics.
- `xaml-text-writer`: writing a node stream as a XAML document.
- `xaml-object-construction`: constructing objects from a node stream through the schema context.
- `dependency-properties`: dependency objects, dependency properties, metadata and value resolution.

### Modified Capabilities

None.

## Impact

- Published module `moonrockz/xaml` (`pkgs/xaml`) gains the packages `moonrockz/xaml/nodes`,
  `moonrockz/xaml/schema`, `moonrockz/xaml/reader`, `moonrockz/xaml/writer` and
  `moonrockz/xaml/dependency`. The root package keeps `version()`.
- New third-party dependency: `Milky2018/xml@0.6.1`, pinned, used by `moonrockz/xaml/reader` for
  XML parsing (design D5).
- No existing public API changes. The module is unpublished (0.0.0) until the first release.
