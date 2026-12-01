# Design

## Context

The repository is a scaffold: `moonrockz/xaml` exposes only `version()`. System.Xaml separates the
XAML language from object construction with a node stream: readers produce nodes, writers consume
them, and `XamlServices` composes the two. WPF adds `DependencyObject` in a separate assembly
(WindowsBase); it does not depend on XAML parsing. [MS-XAML-2017] defines the language and its
object mapping.

MoonBit constraints that shape the design:

- No runtime reflection, no `Object` base type and no dynamic type tests across arbitrary types.
- Four backends (wasm, wasm-gc, js, native) with no shared I/O primitives in the core library.
- Closures, traits, enums and generics are available; trait objects need explicit traits.

Prior art on mooncakes.io: `KKKIIO/selene_xaml` (an MS-XAML-2017 object-mapping profile for the
Selene framework) and the XML parsers compared in D5.

## Goals / Non-Goals

**Goals:**

- A node stream that round trips: text reader then text writer preserves the node stream,
  including namespace declarations and member order.
- Diagnostics with source positions for malformed XML and for XAML errors; no panics.
- Object construction with no reflection: everything that XAML can name is registered.
- A dependency property system that is usable without XAML, with documented value precedence
  and change notification order.

**Non-Goals:**

- See "Out of scope" in proposal.md. In addition: byte-for-byte text preservation (whitespace
  and attribute quote style) is not a goal of the text writer.

## Decisions

### D1. One module, five packages (Call)

`moonrockz/xaml` holds `nodes`, `schema`, `reader`, `writer` and `dependency`. Dependency
properties do not import the XAML packages; the object writer reaches dependency objects through
member setters registered in the schema context. Alternative: a separate `moonrockz/dependency`
module, as WPF does with WindowsBase. Rejected for now because both share one version and one
release; the package boundary keeps a later split cheap.

### D2. Dynamic values are a closed enum with an extension case (Call)

Node values and dependency property values use one `XamlValue` enum: `Null`, `Bool`, `Int`,
`Int64`, `Double`, `String`, `List`, `Object`. `Object` carries a registered object handle
(type identity plus an opaque payload that the registering code created). Typed access goes through
`DependencyProperty[T]`, whose registration provides `to_value : (T) -> XamlValue` and
`from_value : (XamlValue) -> T?`. Alternative: generic storage per property with closures only.
Rejected because the object writer and readers need one value type to move values between members.

### D3. The schema context is an immutable value built by a builder (Call)

Registrations go into a `SchemaContextBuilder`; `build()` returns an immutable `SchemaContext`
and reports duplicate or conflicting registrations as errors. Lookups are by XAML namespace URI
plus local name. The XAML language namespace (`http://schemas.microsoft.com/winfx/2006/xaml`)
and its directives are built in. `clr-namespace:` mappings are not supported; a registration maps
a XAML namespace URI to a set of types instead.

### D4. Readers are pull readers (Call)

`XamlReader` is a trait with `read() -> Bool`, `node() -> XamlNode` and `diagnostics()`, the
System.Xaml shape. A pull reader lets the object writer and text writer stream without building
a tree and keeps the reader free of recursion over input nesting.

### D5. XML tokenization uses `Milky2018/xml@0.6.1` (Owner)

Decided by the owner on 2026-12-01: `reader` depends on `Milky2018/xml@0.6.1`, pinned. The source is
`moonbit-community/xml-mbt`. The XAML text reader consumes its `NamespaceReader` events and maps them
to XAML nodes. No XML tokenizer of our own is written.

Reasons:

- It meets what XAML needs from XML. It has XML 1.0 and Namespaces 1.0 with namespace-resolved names
  and declarations, and entity decoding with bounded expansion. Every event and attribute has a source
  span with line, column and a UTF-16 offset, and every parse failure is an `XmlError::At` with a span.
  These map directly to the reader's diagnostics.
- It is the most thoroughly tested parser on mooncakes.io. It is generated from the W3C XML
  Conformance Test Suite 20130923: 1,821 tests pass on wasm, wasm-gc, js and native, with one
  documented known failure. Its tests also include property tests and mutation fuzzing.
- It is the ecosystem's supported choice. `moonbitlang/ooxml` in `moonbitlang/office.mbt` uses it,
  and the repository is actively maintained against current MoonBit releases. It has benchmarks for
  native release builds.

Alternatives considered:

- A tokenizer of our own: full control of positions and diagnostics, but it would repeat work the
  conformance suite already validates.
- `moonbitstack/moonxml`: a tree, query and editing library for HTML, XML and SVG, far larger than a
  reader needs.
- `moonbit-community/XMLParser`: builds a tree with parser combinators, with no namespace-aware reader
  and no source spans.
- `marianoguerra/xml`: a minimal pull parser written for RSS and Atom feeds.

Consequences:

- The parser buffers the whole document, which fits the `String` load entry point.
- It stops at the first XML well-formedness error. The XAML reader reports that error as one
  diagnostic, and continues to collect XAML-level diagnostics only for well-formed input.
- It does not validate against a DTD and does not resolve external entities. The XAML reader reports
  a DOCTYPE as a diagnostic.
- `xml:space` is a XAML-level concern handled in `reader`, not in the parser.
- The text writer may use the parser's checked `Writer` for escaping and name validation. Task 4.1
  decides this.
- Task 3.5's 100 000-level nesting test runs through the parser. A failure is reported upstream and
  recorded here before task group 3 closes.
- Upgrades change the pin deliberately and rerun the reader tests on all four targets.

### D6. Dependency property value precedence (Call)

The first version has three layers, highest first: coerced value, local value, metadata default
value. Every set, clear or coercion that changes the effective value calls the property's change
callback once with old and new effective values, then the object's general change handlers.
Setting a value equal to the current effective value does not notify. Later layers (styles,
inheritance, animation) are out of scope but the resolution function takes an ordered layer list
so that they can be added without a breaking change.

### D7. Attached properties (Call)

An attached property is a dependency property registered with `register_attached` on an owner type.
Any dependency object can hold its value. In XAML, `Owner.Property` attribute and property element
syntax resolve to the attached member of the owner type.

## Risks / Trade-offs

- [The `XamlValue` enum forces conversions at boundaries] → Typed `DependencyProperty[T]` access
  hides conversions from callers; benchmarks decide whether hot paths need a typed fast path.
- [No reflection means a lot of registration code] → Accepted for the foundation; a later change
  can generate registrations from MoonBit declarations.
- [Markup extension semantics vary between frameworks] → The first version parses markup extension
  syntax into nodes and evaluates only the built-in `x:Null` and `x:Type` and the extensions that
  the schema context registers; an unknown extension is a diagnostic.
- [Divergence from System.Xaml] → Each deliberate difference is listed in the package README.
