# xaml-namespaces Specification

## Purpose
Defines how XAML namespace names map to registered types: types under several XAML namespace URIs
with preferred prefixes, the XAML language namespace, CLR-style namespace names, unprefixed names and
unknown namespaces. Markup compatibility, including ignorable namespaces and namespace subsumption, is
the `xaml-markup-compatibility` capability.

Every fixture binds each prefix it uses; `x` is the 2006 XAML language namespace unless a scenario
binds it otherwise.

## Requirements

### Requirement: Types in several XAML namespaces

A type SHALL be able to register under one or more XAML namespace URIs, as .NET
`XmlnsDefinitionAttribute` maps several URIs to one CLR namespace. A type SHALL have one identity under
every URI: the text reader SHALL name it in nodes by its preferred namespace, whichever registered URI
the document uses.

#### Scenario: Two URIs, one type
- **WHEN** `Button` is registered under `urn:ui` and `urn:ui-legacy`, and `<Button xmlns="urn:ui-legacy"/>` is read
- **THEN** the node stream contains start object `Button` in `urn:ui`, the same node as for `<Button xmlns="urn:ui"/>`

#### Scenario: Framework URIs as registrations
- **WHEN** a caller registers `Button` under `http://schemas.microsoft.com/winfx/2006/xaml/presentation` and `https://github.com/avaloniaui`
- **THEN** documents that use either URI as the default namespace resolve `<Button/>` to that one type

### Requirement: Preferred namespace

A type's preferred URI SHALL follow System.Xaml's `XmlNsInfo` order: a URI that transitively subsumes
the other; an unsubsumed URI before a subsumed one; more subsumed namespaces first; a URI with a
preferred prefix first; a shorter prefix (UTF-16 units) first; then UTF-16 ordinal order of the URIs
(`String::lexical_compare`).

#### Scenario: Subsuming URI preferred
- **WHEN** `Button` is registered under `urn:ui-2019` and `urn:ui`, and `urn:ui` subsumes `urn:ui-2019`
- **THEN** the preferred namespace of `Button` is `urn:ui`

#### Scenario: Shorter preferred prefix
- **WHEN** `Button` is registered under `urn:a` with the preferred prefix `ab` and under `urn:b` with the preferred prefix `c`, and neither subsumes the other
- **THEN** the preferred namespace of `Button` is `urn:b`

#### Scenario: Ordinal order last
- **WHEN** `Button` is registered under `urn:b` and `urn:a`, with no preferred prefixes and no subsumption
- **THEN** the preferred namespace of `Button` is `urn:a`

### Requirement: Preferred namespace consistency

For each registered type, its preferred URI after subsumption SHALL NOT resolve to another type, and
`build()` SHALL reject a registration that breaks this.

#### Scenario: Preferred URI resolving to another type
- **WHEN** one `Button` is registered only under `urn:ui-2019`, another `Button` under `urn:ui`, and `urn:ui` subsumes `urn:ui-2019`
- **THEN** `build()` fails with an error that names `Button`, `urn:ui-2019` and `urn:ui`

### Requirement: Preferred prefixes

A schema context SHALL be able to register a preferred prefix for a XAML namespace URI, as .NET
`XmlnsPrefixAttribute` does. When several preferred prefixes are registered for one URI, the shortest
in UTF-16 units SHALL be chosen, ties broken by UTF-16 ordinal order, as System.Xaml `XmlNsInfo` does;
this SHALL NOT be a build error. `build()` SHALL reject an empty URI and an empty, non-NCName, `xml` or
`xmlns` prefix. Both XAML language URIs SHALL have the built-in prefix `x`.

#### Scenario: Preferred prefix lookup
- **WHEN** the prefix `ui` is registered for `urn:ui`
- **THEN** the preferred prefix of `urn:ui` is `ui` and a URI without a registration has none

#### Scenario: Several preferred prefixes
- **WHEN** the prefixes `uix`, `ub` and `ua` are registered for `urn:ui`
- **THEN** `build()` succeeds and the preferred prefix of `urn:ui` is `ua`

#### Scenario: Invalid prefix
- **WHEN** the prefix `xmlns` is registered for `urn:ui`, or the prefix `1ui`, or any prefix for the empty URI
- **THEN** `build()` fails and each error names the prefix and the URI

#### Scenario: Language prefix
- **WHEN** a context is built with no registrations
- **THEN** the preferred prefix of both the 2006 and the 2009 XAML language URIs is `x`

### Requirement: XAML language namespace URIs

The XAML language namespace SHALL be reachable under `http://schemas.microsoft.com/winfx/2006/xaml`
and `http://schemas.microsoft.com/winfx/2009/xaml` with full equivalence: one identity for each type
and directive, 2006 preferred. This SHALL be a recorded MAUI-compatibility extension: System.Xaml knows
only the 2006 URI, and MAUI accepts some names under 2009 (Owner, 2026-12-01). A directive with both URIs
on one element SHALL be set twice; a second `x:TypeArguments` SHALL be a reader error.

#### Scenario: 2009 namespace
- **WHEN** `<Button xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2009/xaml" x:Name="ok" Tag="{x:Null}"><Button.Content><x:Int32>5</x:Int32></Button.Content></Button>` is read and `Button` is registered in `urn:ui` with `Tag` and `Content`
- **THEN** the node stream names the directive `Name`, the extension `x:NullExtension` and the type `x:Int32` of the XAML language namespace with the 2006 URI, as it does for the 2006 declaration

#### Scenario: Type arguments with both namespaces
- **WHEN** `<local:List x:TypeArguments="x:String" y:TypeArguments="x:Int32"/>` is read, and `y` is declared for the 2009 URI
- **THEN** the reader reports an error diagnostic that names both attributes and covers `y:TypeArguments="x:Int32"`, because the type name of the start object has the type arguments and can have them once

#### Scenario: Other directive with both namespaces
- **WHEN** `<Button x:Name="a" y:Name="b"/>` is read and loaded with the same declaration
- **THEN** the node stream holds two start members `x:Name` without a reader diagnostic, and loading fails with a duplicate-member error that covers `y:Name="b"`

#### Scenario: Round trip with only the 2009 namespace
- **WHEN** the same document, which declares only the 2009 URI, is read, written and read again
- **THEN** the second node stream equals the first, and the written `x:Name` uses the in-scope 2009 prefix

### Requirement: CLR-style namespace names

A type SHALL be able to register a CLR-style namespace name `N` with a non-empty scope `S`, the MoonBit
analogue of an assembly. `clr-namespace:N;assembly=S` SHALL resolve within scope `S`. `clr-namespace:`
SHALL accept only `N` or `N;assembly=A` with non-empty `N`, and `using:N` only a non-empty `N` without
clauses. A duplicate (scope, `N`, name, generic arity) SHALL fail `build()`. Nothing SHALL be resolved
by reflection.

#### Scenario: Two scopes with one CLR namespace
- **WHEN** scopes `MyApp` and `Vendor` both register `Gauge` in `MyApp.Controls`, and `<v:Gauge xmlns:v="clr-namespace:MyApp.Controls;assembly=Vendor"/>` is read
- **THEN** the start object is the `Gauge` of scope `Vendor`, not that of `MyApp`

#### Scenario: Unregistered assembly qualifier
- **WHEN** `<v:Gauge xmlns:v="clr-namespace:MyApp.Controls;assembly=Other"/>` is read and loaded, and no scope `Other` is registered
- **THEN** the reader gives start object `Gauge` in `clr-namespace:MyApp.Controls;assembly=Other` without a diagnostic, and loading fails with an unknown-type error that names `Gauge` and that URI and covers `v:Gauge`

#### Scenario: Malformed CLR namespace
- **WHEN** `<v:Gauge xmlns:v="clr-namespace:;assembly=MyApp"/>` or `<v:Gauge xmlns:v="using:MyApp.Controls;assembly=MyApp"/>` is read
- **THEN** the reader reports an error diagnostic that names the URI and covers `v:Gauge`

#### Scenario: Duplicate CLR-style registration
- **WHEN** scope `MyApp` registers two types `Gauge` with arity 0 in `MyApp.Controls`
- **THEN** `build()` fails with an error that names `MyApp`, `MyApp.Controls` and `Gauge`

### Requirement: Local scope

When reading with a configured local scope `A`, `clr-namespace:N` and `clr-namespace:N;assembly=` SHALL
map to `clr-namespace:N;assembly=A`, as System.Xaml `XamlXmlReader` maps a namespace without an
assembly to the local assembly. Without a configured local scope they SHALL keep the URI as written,
and their names SHALL be unknown types that loading reports.

#### Scenario: Three spellings of one namespace
- **WHEN** only `Gauge` registers `MyApp.Controls`, in scope `MyApp`, the local scope is `MyApp`, and `local:Gauge` is read with `xmlns:local` set to `clr-namespace:MyApp.Controls`, `clr-namespace:MyApp.Controls;assembly=MyApp` and `using:MyApp.Controls`
- **THEN** each read gives start object `Gauge` with its preferred namespace

#### Scenario: No local scope
- **WHEN** `<local:Gauge xmlns:local="clr-namespace:MyApp.Controls"/>` is read and loaded with no configured local scope
- **THEN** the reader gives start object `Gauge` in `clr-namespace:MyApp.Controls` without a diagnostic, and loading fails with an unknown-type error that names `Gauge` and `clr-namespace:MyApp.Controls` and covers `local:Gauge`

### Requirement: Using namespaces

`using:N` SHALL search every scope that registers `N` for the type name and arity: one match resolves;
several are an ambiguous-type error diagnostic naming the scopes; no match, whether or not a scope
registers `N`, is an unknown type that loading reports. The text writer SHALL reuse an
in-scope `using:N` declaration that resolves the type to the same identity.

#### Scenario: Types of one using namespace in two scopes
- **WHEN** scope `MyApp` registers `Gauge` and scope `Vendor` registers `Dial`, both in `MyApp.Controls`, and `<local:Gauge xmlns:local="using:MyApp.Controls"><local:Dial/></local:Gauge>` is read with a schema that gives `Gauge` a content property
- **THEN** the start objects are the `Gauge` of `MyApp` and the `Dial` of `Vendor`

#### Scenario: Ambiguous using namespace
- **WHEN** scopes `MyApp` and `Vendor` both register `Gauge` in `MyApp.Controls`, and `<local:Gauge xmlns:local="using:MyApp.Controls"/>` is read
- **THEN** the reader reports an ambiguous-type error diagnostic that names `Gauge`, `using:MyApp.Controls` and both scopes

#### Scenario: Unregistered CLR namespace
- **WHEN** `<local:Gauge xmlns:local="using:Other.Controls"/>` is read and loaded, and no type registers `Other.Controls`
- **THEN** the reader gives start object `Gauge` in `using:Other.Controls` without a diagnostic, and loading fails with an unknown-type error that names `Gauge` and `using:Other.Controls`

#### Scenario: Unknown type in a registered using namespace
- **WHEN** `<local:Slider xmlns:local="using:MyApp.Controls"/>` is read and loaded, and no scope registers `Slider` in `MyApp.Controls`
- **THEN** the reader gives start object `Slider` in `using:MyApp.Controls` without a diagnostic, and loading fails with an unknown-type error that names `Slider` and covers `local:Slider`

#### Scenario: Writer keeps a using declaration
- **WHEN** `<local:Gauge xmlns:local="using:MyApp.Controls"/>` is read and written with the text writer
- **THEN** the output declares only `xmlns:local="using:MyApp.Controls"` and writes `local:Gauge`

### Requirement: Preferred namespace of CLR-style types

The URI `clr-namespace:N;assembly=S` of a CLR-style registration SHALL be the type's preferred
namespace only when the type registers no XAML namespace URI; otherwise it SHALL be the last secondary
URI, as System.Xaml always writes the assembly in a CLR namespace URI.

#### Scenario: Preferred CLR namespace
- **WHEN** `Gauge` registers `MyApp.Controls` in scope `Vendor` and no URI
- **THEN** its preferred namespace is `clr-namespace:MyApp.Controls;assembly=Vendor`

#### Scenario: CLR namespace after XAML URIs
- **WHEN** `Gauge` registers `MyApp.Controls` in scope `Vendor` and the URI `urn:gauges`
- **THEN** its preferred namespace is `urn:gauges`, and `clr-namespace:MyApp.Controls;assembly=Vendor` is its last secondary URI

### Requirement: Unprefixed names

After markup compatibility processing, an unprefixed simple attribute SHALL name a member of the
enclosing element's type. Every other unprefixed name, also of a markup extension or in type arguments,
SHALL resolve in the default namespace. With none in scope, the reader SHALL use the empty namespace, which
gives unknown names and no reader diagnostic, as `XamlXmlReader` does. An unresolved prefix SHALL be
diagnosed at its name.

#### Scenario: Dotted attribute in the default namespace
- **WHEN** `<g:Panel xmlns="urn:ui" xmlns:g="urn:grid"><g:Cell Grid.Row="1"/></g:Panel>` is read and `Grid` is registered in `urn:ui`
- **THEN** the member is the attached member `Row` of `Grid` in `urn:ui`

#### Scenario: No default namespace
- **WHEN** `<u:Panel xmlns:u="urn:ui"><Button/></u:Panel>` is read and no default namespace is declared
- **THEN** the node stream holds start object `Button` in the empty namespace, and the reader reports no diagnostic

#### Scenario: Type argument without a default namespace
- **WHEN** `<u:List xmlns:u="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:TypeArguments="Button"/>` is read, where `Button` is registered in `urn:ui`
- **THEN** the node stream holds start object `List` with the type argument `Button` in the empty namespace, the reader reports no diagnostic, and loading fails with an error for the unknown type

#### Scenario: Markup extension without a default namespace
- **WHEN** `<u:Probe xmlns:u="urn:ui" Tag="{Binding a}"/>` is read, and then with `xmlns=""`
- **THEN** both times the `Tag` member holds start object `Binding` in the empty namespace with the positional parameter `"a"`, the reader reports no diagnostic, and loading fails with an unknown-type error that names `Binding`

#### Scenario: Unresolved prefix
- **WHEN** `<Button xmlns="urn:ui" q:Tag="1"/>` is read and `q` is not declared
- **THEN** the reader reports an error diagnostic that names the prefix `q` and covers `q:Tag`

### Requirement: Unknown namespaces

An element or attribute whose name resolves to nothing, in a namespace that markup compatibility does
not ignore (`xaml-markup-compatibility`), SHALL reach the node stream as an unknown type, member or
directive in that namespace, with no reader diagnostic, as System.Xaml's reader does (Owner,
2026-12-01). Loading SHALL report it with the namespace URI. A namespace declaration that nothing uses
SHALL NOT be reported.

#### Scenario: Attribute in an unknown namespace
- **WHEN** `<Button xmlns="urn:ui" xmlns:z="urn:zzz" z:Tag="1"/>` is read and loaded, and nothing is registered in `urn:zzz`
- **THEN** the node stream holds the member `Directive(urn:zzz, Tag)`, and loading fails with an unknown-member error that names `Tag` and `urn:zzz` and covers `z:Tag`

#### Scenario: Element in an unknown namespace
- **WHEN** `<Panel xmlns="urn:ui" xmlns:z="urn:zzz"><z:Widget/></Panel>` is read and loaded, and nothing is registered in `urn:zzz`
- **THEN** the node stream holds start object `Widget` in `urn:zzz`, and loading fails with an unknown-type error that names `Widget` and `urn:zzz` and covers `z:Widget`

#### Scenario: Unknown name in a registered namespace
- **WHEN** `<Panel xmlns="urn:ui"><Slider/></Panel>` is read and loaded, `Panel` is registered in `urn:ui` and `Slider` is not
- **THEN** the node stream holds start object `Slider` in `urn:ui`, and loading fails with an unknown-type error that names `Slider` and `urn:ui`

#### Scenario: Unused declaration
- **WHEN** `<Button xmlns="urn:ui" xmlns:z="urn:zzz"/>` is read
- **THEN** the reader reports no diagnostic and the node stream contains the namespace declaration for `z`
