# xaml-markup-compatibility Specification

## Purpose
Defines markup compatibility in the XAML text reader as WPF's `XmlCompatibilityReader` implements it
for System.Xaml `XamlXmlReader`: understood and ignorable namespaces, processed and preserved content,
required namespaces, alternate content and namespace subsumption, with a diagnostic for each error.
Conformance to ECMA-376 Part 3 where WPF differs from it is out of scope.

Scenarios declare `xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"`, the
default namespace `urn:ui` with the registered types `Panel` (content property `Children`), `Button`
and `Label`, `xmlns:d="urn:design"` and `xmlns:v2="urn:v2"`, neither of which the schema context
registers, unless a scenario says otherwise.

## Requirements

### Requirement: WPF markup compatibility profile

The reader SHALL follow the WPF/System.Xaml markup compatibility profile of `XmlCompatibilityReader`.
Conformance to ECMA-376 fifth edition where it differs, and passthrough of application-defined
extensions, SHALL be out of scope: the reader produces a XAML node stream, not preserved markup.

#### Scenario: Preserved content is not passed through
- **WHEN** `<Panel mc:Ignorable="d" mc:PreserveElements="d:Note"><d:Note/></Panel>` is read
- **THEN** the node stream has no node for `d:Note`, as `XmlCompatibilityReader` validates preserve lists without preserving

### Requirement: Markup compatibility vocabulary

The reader SHALL recognize the namespace `http://schemas.openxmlformats.org/markup-compatibility/2006`
with the attributes `Ignorable`, `ProcessContent`, `PreserveElements`, `PreserveAttributes` and
`MustUnderstand` and the elements `AlternateContent`, `Choice` and `Fallback`. No markup
compatibility attribute or element SHALL appear as a node; namespace declarations SHALL stay nodes.

#### Scenario: Attributes and declarations
- **WHEN** `<Panel xmlns="urn:ui" xmlns:mc="…" xmlns:d="urn:design" mc:Ignorable="d"/>` is read
- **THEN** the node stream has namespace declaration nodes for the default namespace, `mc` and `d`, a start object `Panel` and no member for `mc:Ignorable`

#### Scenario: Unknown compatibility attribute
- **WHEN** `<Panel mc:Ignore="d"/>` is read
- **THEN** the reader reports an error diagnostic that names `mc:Ignore` as an unrecognized compatibility attribute and covers the attribute

#### Scenario: Unknown compatibility element
- **WHEN** `<Panel><mc:Alternative/></Panel>` is read
- **THEN** the reader reports an error diagnostic that names `mc:Alternative` as an unrecognized compatibility element and covers the element

### Requirement: Namespace declarations around skipped content

Namespace declaration nodes SHALL be emitted only from surviving start tags, as `XamlScanner` emits
them. Bindings on removed `ProcessContent` and `AlternateContent` wrappers SHALL stay in scope for name
resolution in their retained content and SHALL produce no namespace declaration node, as System.Xaml's
`XamlParserContext` does. A text value that needs a wrapper-only prefix after reading (a type name in a
member value) is not resolvable by the object writer, as in System.Xaml.

#### Scenario: Skipped final child
- **WHEN** `<Panel mc:Ignorable="d"><Button/><d:Note xmlns:q="urn:q"/></Panel>` is read
- **THEN** the node stream has no namespace declaration for `q`

#### Scenario: Wrapper prefix used by its child
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group"><d:Group xmlns:w="urn:ui"><w:Button/></d:Group></Panel>` is read
- **THEN** the start object `Button` resolves to `urn:ui`, the node stream has no namespace declaration for `w`, and nothing for `d:Group` appears

#### Scenario: Wrapper prefix in a member value
- **WHEN** the same wrapper holds `<Probe Kind="w:Button"/>`, where `Probe` is registered in `urn:ui` and `Kind` has the type-value type `TypeValue` in `urn:moonrockz:xaml`, and the document is loaded
- **THEN** reading succeeds, and loading fails with an error that names `w:Button` and covers the `Kind` value, because no namespace node binds `w`

### Requirement: Validation before skipping

The reader SHALL validate the compatibility attributes on each encountered start tag before deciding
to skip it, and SHALL NOT validate descendants of a discarded subtree, as `XmlCompatibilityReader`
does. It SHALL use an explicit scope stack, so 100 000 nested compatibility scopes read without stack
overflow on wasm, wasm-gc, js and native.

#### Scenario: Invalid attribute on a skipped element
- **WHEN** `<Panel mc:Ignorable="d"><d:Note mc:ProcessContent="Group"/></Panel>` is read
- **THEN** the reader reports the format error for `mc:ProcessContent`, although `d:Note` is skipped

#### Scenario: Descendant of a skipped element
- **WHEN** `<Panel mc:Ignorable="d"><d:Note><Label mc:ProcessContent="Group"/></d:Note></Panel>` is read
- **THEN** the reader reports no diagnostic

#### Scenario: Deep compatibility scopes
- **WHEN** 100 000 nested `Panel` elements each declare `mc:Ignorable="d"` and are read with `max_depth` 100 000 on each target
- **THEN** the reader returns a balanced node stream without stack overflow

### Requirement: Compatibility depth and failures

`max_depth` SHALL count surviving object elements only, as `XamlPullParser` checks depth after
compatibility filtering. XML well-formedness SHALL still apply inside discarded subtrees. At a
compatibility error the reader SHALL stop yielding nodes; earlier nodes MAY have been yielded.

#### Scenario: Deep processed wrappers
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group">` holds 600 nested `d:Group` wrappers around one `Button` and is read with the default `max_depth` 512
- **THEN** the reader reports no depth error and the `Button` is an item of `Children`

#### Scenario: Malformed XML in a discarded subtree
- **WHEN** `<Panel mc:Ignorable="d"><d:Note><a></b></d:Note></Panel>` is read
- **THEN** the reader reports an XML error diagnostic for the mismatched end tag `b`

#### Scenario: Nodes before a compatibility error
- **WHEN** `<Panel><Button/><mc:Fallback/></Panel>` is read
- **THEN** nodes up to the `Button` object may have been yielded, then `read()` returns false and the diagnostics hold the Fallback placement error

### Requirement: Understood namespaces

A namespace SHALL be understood when it is the XML, `xmlns`, XML Schema instance or markup
compatibility namespace, when the schema context resolves it, both XAML language URIs included, when a
registered namespace subsumes it, when the host lists it, or when it is CLR-style and in the local scope
of the reader (`XamlXmlReader.IsXmlNamespaceSupported`). Markup compatibility SHALL ignore only
namespaces that are not understood.

#### Scenario: Ignorable namespace that is registered
- **WHEN** `mc:Ignorable="u"` lists the prefix of `urn:ui` and `<u:Button/>` is read
- **THEN** the node stream contains start object `Button`, because `urn:ui` is understood

#### Scenario: Namespace in the local scope
- **WHEN** `<Panel xmlns:l="clr-namespace:App" mc:MustUnderstand="l"/>` is read with the local scope `MyApp` and without one, and nothing is registered in `App`
- **THEN** the first read reports no diagnostic and the second reports the must-understand error, and the same holds for `clr-namespace:App;assembly=MyApp`

#### Scenario: Unknown namespace that is not ignorable
- **WHEN** `<Panel d:Width="5"/>` is read and loaded, and `d` is not listed in an `mc:Ignorable` in scope
- **THEN** the node stream holds the member `Directive(urn:design, Width)` without a reader diagnostic, and loading fails with an unknown-member error that names `Width` and `urn:design` and covers `d:Width`

### Requirement: Host-understood namespaces

The text reader, and `parse` through `LoadSettings`, SHALL take a list of namespace URIs that the host
understands, as WPF `XmlCompatibilityReader` takes `knownNamespaces`. A listed URI SHALL be understood
and map to itself, installed before other mappings, even when the schema context registers nothing in
it: it satisfies `mc:MustUnderstand` and `mc:Choice` `Requires`, and it is not ignored when
`mc:Ignorable` lists it.

#### Scenario: Must-understand satisfied by the host
- **WHEN** `<Panel mc:MustUnderstand="v2"/>` is read with `urn:v2` in the host-understood list
- **THEN** the reader reports no diagnostic

#### Scenario: Choice selected by the host
- **WHEN** an `mc:AlternateContent` has `<mc:Choice Requires="v2"><Label/></mc:Choice><mc:Fallback><Button/></mc:Fallback>` and `urn:v2` is in the host-understood list
- **THEN** the content is the `Label`

#### Scenario: Listed namespace is not ignored
- **WHEN** `<Panel mc:Ignorable="v2" v2:Hint="x"/>` is read and loaded with `urn:v2` in the host-understood list and nothing registered in `urn:v2`
- **THEN** `v2:Hint` is not skipped: the node stream holds the member `Directive(urn:v2, Hint)` without a reader diagnostic, and loading fails with an unknown-member error that covers `v2:Hint`

#### Scenario: Listed namespace in a chain of subsumptions
- **WHEN** `urn:ui` subsumes `urn:ui-2019`, which registers `Gauge` and subsumes `urn:ui-2015`, the host lists `urn:ui-2019`, and `<Gauge xmlns="urn:ui-2015"/>` is read
- **THEN** the start object is `Gauge` in `urn:ui-2019`, because the listed namespace maps to itself

#### Scenario: Not listed
- **WHEN** the same documents are read with an empty list
- **THEN** the first reports the must-understand error for `urn:v2` and the second gives the `Button`

### Requirement: Ignorable namespaces

The namespaces that `mc:Ignorable` lists by prefix, separated by spaces, SHALL be ignorable on the
element that declares it and on its descendants. Elements of an ignorable namespace that is not
understood SHALL be skipped with their content, unchecked, and its attributes left out, without
diagnostics.

#### Scenario: Design-time attributes and elements
- **WHEN** `<Panel mc:Ignorable="d" d:DesignWidth="100"><d:Preview><mc:Bogus/></d:Preview><Button/></Panel>` is read
- **THEN** the node stream has the `Button` item and no node for `d:DesignWidth`, `d:Preview` or its content, and the reader reports no diagnostic

#### Scenario: The declaring element is ignorable itself
- **WHEN** `<Panel><d:Note mc:Ignorable="d"><Button/></d:Note></Panel>` is read
- **THEN** the `d:Note` element and its content are left out without diagnostics

#### Scenario: Scope ends with the element
- **WHEN** `<Panel><Label mc:Ignorable="d" d:Hint="a"/><Button d:Hint="b"/></Panel>` is read
- **THEN** `d:Hint` on the `Label` is left out, and the `Button` holds the member `Directive(urn:design, Hint)` without a reader diagnostic, which loading reports as an unknown member

### Requirement: Undeclared compatibility prefixes

A prefix in `mc:Ignorable`, `mc:ProcessContent`, `mc:PreserveElements`, `mc:PreserveAttributes` or
`mc:MustUnderstand`, or a `Requires` prefix that selection reaches, that no namespace declaration in
scope defines SHALL be an error diagnostic that names the prefix and covers the attribute, as WPF
reports `XCRUndefinedPrefix`.

#### Scenario: Undeclared ignorable prefix
- **WHEN** `<Panel mc:Ignorable="q"/>` is read
- **THEN** the reader reports an error diagnostic that names the prefix `q` and covers the `mc:Ignorable` attribute

### Requirement: Process content

`mc:ProcessContent` SHALL list `prefix:Name` and `prefix:*` entries, and the prefix's namespace SHALL be
ignorable on the same element. For a skipped element, the reader SHALL use the nearest in-scope
`ProcessContent` list for its namespace; when it matches, the reader SHALL leave out the wrapper and
its attributes and process its child elements and character data in its place.

#### Scenario: Wrapper whose content is kept
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group"><d:Group><Button/></d:Group></Panel>` is read
- **THEN** the node stream contains the `Button` as an item of `Children` and nothing for `d:Group`

#### Scenario: Wildcard
- **WHEN** `mc:ProcessContent="d:*"` is used instead and the wrapper is `<d:Box>`
- **THEN** the `Button` inside `d:Box` is an item of `Children`

#### Scenario: Character data of a wrapper
- **WHEN** `<Button mc:Ignorable="d" mc:ProcessContent="d:Span"><d:Span>OK</d:Span></Button>` is read and `Content` is the content property of `Button`
- **THEN** the `Content` member holds the value `"OK"`

#### Scenario: List declared on an ancestor
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group"><Panel><d:Group><Button/></d:Group></Panel></Panel>` is read, so the wrapper is inside an inner `Panel` that declares no list
- **THEN** the `Button` is an item of the inner `Panel`'s `Children`, because the outer list for `urn:design` is the nearest in scope

#### Scenario: Nearer list without the wrapper
- **WHEN** the inner `Panel` of the same document declares `mc:Ignorable="d" mc:ProcessContent="d:Box"`
- **THEN** its `d:Group` is dropped with the `Button`, because the nearest in-scope list names only `d:Box`

#### Scenario: Namespace not ignorable on the same element
- **WHEN** `<Panel mc:Ignorable="d"><Label mc:ProcessContent="d:Group"/></Panel>` is read
- **THEN** the reader reports an error diagnostic that names `urn:design`, states it must be declared ignorable first, and covers the `mc:ProcessContent` attribute

### Requirement: Text around removed markup

Character data SHALL keep its order when elements around or between it are removed, and SHALL form one
text: around a skipped element, in a processed wrapper, in `mc:AlternateContent` outside its branches and
in the selected branch. Removed tags SHALL part the pieces of the text as comments do. `xml:space` on a
removed wrapper SHALL have no effect, because it is not on a surviving element.

#### Scenario: Text around a skipped element
- **WHEN** `<Button mc:Ignorable="d">left <d:Note/> right</Button>` is read
- **THEN** the `Content` member holds the one value `"left right"`

#### Scenario: White space beside a skipped element
- **WHEN** `<Button mc:Ignorable="d">a<d:Note/> <d:Note/>b</Button>` is read
- **THEN** the `Content` member holds the one value `"ab"`, as for comments in the place of the elements

#### Scenario: Space attribute of a wrapper
- **WHEN** `<Button mc:Ignorable="d" mc:ProcessContent="d:Group">left <d:Group xml:space="preserve">  inner  </d:Group> right</Button>` is read
- **THEN** the `Content` member holds the one value `"left inner right"`

#### Scenario: Text beside the branches
- **WHEN** `<Button>left <mc:AlternateContent> before <mc:Choice Requires="u"> inside </mc:Choice> after </mc:AlternateContent> right</Button>` is read with `xmlns:u="urn:ui"`
- **THEN** the `Content` member holds the one value `"left before inside after right"`, and without a branch that is selected `"left before after right"`

### Requirement: Empty element tags

A start tag and end tag without content and an empty element tag SHALL mean the same, as in XML 1.0, for
the elements that markup compatibility removes (deliberate difference 35).

#### Scenario: Empty choice
- **WHEN** `<Panel><mc:AlternateContent><mc:Choice Requires="u"/><mc:Fallback><Button/></mc:Fallback></mc:AlternateContent></Panel>` is read with `xmlns:u="urn:ui"`
- **THEN** the `Panel` has no items and the reader reports no diagnostic, as for `<mc:Choice Requires="u"></mc:Choice>`

#### Scenario: Scope of an empty wrapper
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group"><d:Group mc:Ignorable="v2"/><v2:Note/></Panel>` is read
- **THEN** the node stream has an unknown object `v2:Note`, because the scope of the wrapper has ended

### Requirement: Compatibility list syntax

Lists SHALL be trimmed as .NET `String.Trim` does, and then only spaces SHALL separate entries. The prefixes
`xml` and `xmlns` are always declared. Entries of `mc:ProcessContent`, `mc:PreserveElements` and `mc:PreserveAttributes` SHALL have exactly
one colon with a prefix and a valid XML name or `*`. A malformed entry, an entry given twice, and a
specific entry together with a wildcard for one namespace SHALL each be an error diagnostic that
covers the attribute.

#### Scenario: Entry without a prefix
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="Group"/>` is read
- **THEN** the reader reports an error diagnostic that names the `mc:ProcessContent` format as not valid

#### Scenario: Duplicate entry
- **WHEN** `mc:ProcessContent="d:Group d:Group"` is read with `d` ignorable
- **THEN** the reader reports an error diagnostic for the duplicate declaration of `Group` in `urn:design`

#### Scenario: Specific entry and wildcard
- **WHEN** `mc:ProcessContent="d:Group d:*"` is read with `d` ignorable
- **THEN** the reader reports an error diagnostic that states `urn:design` cannot have both a specific and a wildcard declaration

### Requirement: Removed root element

When markup compatibility removes the root element and keeps its content, the first object that is left SHALL
be the root. Text after it SHALL be ignored, and from the next object on the document SHALL only be checked as
XML, as `XamlXmlReader` reads one object. It SHALL be an error when no object is left, or when text other than
white space comes before the first one.

#### Scenario: Wrapper as the root
- **WHEN** `<d:Group mc:Ignorable="d" mc:ProcessContent="d:Group"><Button/><Label/>text</d:Group>` is read
- **THEN** the node stream has the object `Button` only, and the reader reports no diagnostic

#### Scenario: No object left
- **WHEN** `<d:Note mc:Ignorable="d"/>` is read
- **THEN** the reader reports an error diagnostic that states every object is removed and covers the start tag

#### Scenario: Text before the root object
- **WHEN** `<d:Group mc:Ignorable="d" mc:ProcessContent="d:Group">text<Button/></d:Group>` is read
- **THEN** the reader reports an error diagnostic that covers `text`

### Requirement: Preserved elements and attributes

`mc:PreserveElements` and `mc:PreserveAttributes` SHALL be checked as `mc:ProcessContent` is, with
the namespace ignorable on the same element, and the items they name SHALL be left out as any
ignorable content, because WPF validates these attributes but does not preserve items for a reader.

#### Scenario: Preserved attribute is left out
- **WHEN** `<Panel mc:Ignorable="d" mc:PreserveAttributes="d:Hint" d:Hint="x"/>` is read
- **THEN** the node stream has no member for `d:Hint` and the reader reports no diagnostic

#### Scenario: Preserve without ignorable
- **WHEN** `<Panel mc:PreserveElements="d:Note"/>` is read and `d` is not ignorable on `Panel`
- **THEN** the reader reports an error diagnostic that names `urn:design`, states it must be declared ignorable first, and covers the attribute

### Requirement: Required namespaces

Each namespace that `mc:MustUnderstand` lists by prefix SHALL be understood, or the reader SHALL report
an error diagnostic that names the namespace and covers the attribute, as WPF reports
`XCRMustUnderstandFailed`. Being ignorable SHALL NOT satisfy the requirement, and the check SHALL also
apply on an element that is skipped.

#### Scenario: Understood namespace
- **WHEN** `<Panel xmlns:u="urn:ui" mc:MustUnderstand="u"/>` is read
- **THEN** the reader reports no diagnostic

#### Scenario: Namespace not understood
- **WHEN** `<Panel mc:Ignorable="v2" mc:MustUnderstand="v2"/>` is read
- **THEN** the reader reports an error diagnostic that names `urn:v2` as a must-understand namespace that is not understood

### Requirement: Alternate content selection

For `mc:AlternateContent`, the reader SHALL read the content of the first `mc:Choice` whose `Requires`
prefixes, separated by spaces, all name understood namespaces; with none, the content of
`mc:Fallback`; with neither, nothing. The wrappers SHALL NOT appear as nodes, and the content SHALL be
read where the `mc:AlternateContent` element stands.

#### Scenario: First understood choice
- **WHEN** `<Panel><mc:AlternateContent><mc:Choice Requires="v2"><v2:Slider/></mc:Choice><mc:Choice Requires="u"><Label/></mc:Choice><mc:Fallback><Button/></mc:Fallback></mc:AlternateContent></Panel>` is read with `xmlns:u="urn:ui"`
- **THEN** the `Children` items are the `Label` only, and the reader reports no diagnostic for `v2:Slider`

#### Scenario: Fallback
- **WHEN** the same document is read without the second `mc:Choice`
- **THEN** the `Children` items are the `Button` only

#### Scenario: Alternate content in a property element
- **WHEN** `<Button><Button.Content><mc:AlternateContent><mc:Choice Requires="v2"><v2:Icon/></mc:Choice><mc:Fallback>OK</mc:Fallback></mc:AlternateContent></Button.Content></Button>` is read
- **THEN** the `Content` member holds the value `"OK"`

### Requirement: Alternate content structure

`mc:Choice` and `mc:Fallback` SHALL appear only as children of `mc:AlternateContent`, which SHALL hold
one or more `mc:Choice` elements, then at most one `mc:Fallback`, and no other element that is not
ignorable, unless it has a compatibility list of its own. Placement and order SHALL apply to the
effective children after filtering and `ProcessContent` promotion. Each violation SHALL be an error
diagnostic that names it and covers the element.

#### Scenario: Choice promoted from a processed wrapper
- **WHEN** `<Panel mc:Ignorable="d" mc:ProcessContent="d:Group"><mc:AlternateContent><d:Note/><d:Group><mc:Choice Requires="u"><Label/></mc:Choice></d:Group></mc:AlternateContent></Panel>` is read with `xmlns:u="urn:ui"`
- **THEN** the ignored `d:Note` is not a child, the promoted `mc:Choice` is, and the `Children` items are the `Label` only

#### Scenario: Choice outside alternate content
- **WHEN** `<Panel><mc:Choice Requires="u"/></Panel>` is read
- **THEN** the reader reports an error diagnostic that states a Choice is valid only in AlternateContent

#### Scenario: Fallback outside alternate content
- **WHEN** `<Panel><mc:Fallback/></Panel>` is read
- **THEN** the reader reports an error diagnostic that states a Fallback is valid only in AlternateContent

#### Scenario: Choice after fallback
- **WHEN** an `mc:AlternateContent` holds `mc:Choice`, `mc:Fallback` and then `mc:Choice`
- **THEN** the reader reports an error diagnostic that states a Choice cannot follow a Fallback and covers the second `mc:Choice`

#### Scenario: Two fallbacks
- **WHEN** an `mc:AlternateContent` holds one `mc:Choice` and two `mc:Fallback` elements
- **THEN** the reader reports an error diagnostic that states only one Fallback is allowed and covers the second `mc:Fallback`

#### Scenario: No choice
- **WHEN** `<Panel><mc:AlternateContent><mc:Fallback><Button/></mc:Fallback></mc:AlternateContent></Panel>` is read
- **THEN** the reader reports an error diagnostic that states AlternateContent must contain one or more Choice elements

#### Scenario: Other child element
- **WHEN** an `mc:AlternateContent` holds `<Button/>` before its `mc:Choice`
- **THEN** the reader reports an error diagnostic that names `Button` as not a valid child of AlternateContent

#### Scenario: Child element with a list of its own
- **WHEN** `<Panel><mc:AlternateContent><Button mc:Ignorable="d"/><mc:Choice Requires="u"><Label/></mc:Choice></mc:AlternateContent></Panel>` is read with `xmlns:u="urn:ui"`
- **THEN** the `Children` items are the `Button` and the `Label`, as in WPF, where the scope of the `Button` hides that of the alternate content

#### Scenario: Nested alternate content
- **WHEN** an `mc:AlternateContent` holds another `mc:AlternateContent` directly
- **THEN** the reader reports an error diagnostic that names `mc:AlternateContent` as not a valid child of AlternateContent

### Requirement: Choice and fallback attributes

An `mc:Choice` SHALL have an unqualified, nonempty `Requires`. Extra visible attributes on `mc:Choice`
and `mc:Fallback`, a local `xmlns` and `xml:space` included, SHALL be rejected; those on
`mc:AlternateContent` have no effect. Each violation SHALL be an error diagnostic that covers the
attribute or element. These checks SHALL apply to every `mc:Choice` and `mc:Fallback`, including those
after the winning choice, but a `Requires` without a prefix only to a choice that can win.

#### Scenario: Missing Requires
- **WHEN** `<mc:AlternateContent><mc:Choice><Button/></mc:Choice></mc:AlternateContent>` is read inside a `Panel`
- **THEN** the reader reports an error diagnostic that states the Choice must contain a Requires attribute

#### Scenario: Empty Requires
- **WHEN** the first `mc:Choice` has `Requires=" "`, or a later one after the winner has `Requires=""`
- **THEN** the reader reports an error diagnostic that states Requires must contain a valid namespace prefix

#### Scenario: Requires of white space after the winner
- **WHEN** an `mc:AlternateContent` holds a choice that wins and then `<mc:Choice Requires=" "/>`
- **THEN** the reader reports no diagnostic

#### Scenario: Other attribute on a choice
- **WHEN** a `mc:Choice` has `Requires="u" Order="1"`
- **THEN** the reader reports an error diagnostic that names `Order` as not valid for the Choice element

#### Scenario: Qualified Requires
- **WHEN** a `mc:Choice` has `mc:Requires="u"` and no unqualified `Requires`
- **THEN** the reader reports an error diagnostic that states the Choice must contain a Requires attribute

#### Scenario: Local declaration on a fallback
- **WHEN** a `mc:Fallback` has `xmlns:q="urn:q"`
- **THEN** the reader reports an error diagnostic that names `xmlns:q` as not valid for the Fallback element

#### Scenario: Missing Requires after the winner
- **WHEN** an `mc:AlternateContent` holds `<mc:Choice Requires="u"><Label/></mc:Choice><mc:Choice><Button/></mc:Choice>` with `xmlns:u="urn:ui"`
- **THEN** the reader reports an error diagnostic that states the second Choice must contain a Requires attribute

### Requirement: Choice selection

Before a choice wins, its `Requires` prefixes SHALL resolve in order up to the first unsupported
namespace; an undeclared prefix SHALL be an error only when reached. After a choice wins, the prefix
lists and bodies of later `mc:Choice` and `mc:Fallback` elements SHALL be skipped, as
`XmlCompatibilityReader.HandleChoice` does.

#### Scenario: Unsupported prefix stops selection
- **WHEN** a `mc:Choice` has `Requires="v2 q"`, `urn:v2` is not understood and `q` is not declared
- **THEN** the choice is not selected and no undeclared-prefix diagnostic is reported for `q`, because resolution stops at `v2`

#### Scenario: Undeclared prefix reached
- **WHEN** the first `mc:Choice` of an `mc:AlternateContent` has `Requires="q"` and `q` is not declared
- **THEN** the reader reports an error diagnostic that names the prefix `q` and covers the `Requires` attribute

#### Scenario: Undeclared prefix after the winner
- **WHEN** an `mc:AlternateContent` holds `<mc:Choice Requires="u"><Label/></mc:Choice><mc:Choice Requires="q"><v2:Slider/></mc:Choice>` with `xmlns:u="urn:ui"` and `q` not declared
- **THEN** the `Children` items are the `Label` only and the reader reports no diagnostic

### Requirement: Namespace subsumption

A registration SHALL be able to declare that a XAML namespace subsumes an older one, as .NET
`XmlnsCompatibleWithAttribute` does; the reader reads the older one as the newer one, mapped URI in
its nodes. Each lookup SHALL check the declared replacement URI, as `XamlSchemaContext` does; if it does
not resolve, the namespace is unsupported and the original URI is not retried. An unresolved first hop
leaves the original URI on the nodes and does not satisfy `mc:MustUnderstand`.

#### Scenario: Old namespace read as the new one
- **WHEN** `urn:ui` subsumes `urn:ui-2019` and `<Button xmlns="urn:ui-2019"/>` is read
- **THEN** the node stream has namespace declaration (`""`, `urn:ui`) and start object `Button` in `urn:ui`

#### Scenario: Chain of subsumptions
- **WHEN** `urn:ui` subsumes `urn:ui-2019`, `urn:ui-2019` (which registers the type `Gauge`) subsumes `urn:ui-2015`, and `<Button xmlns="urn:ui-2015"/>` is read
- **THEN** the start object is `Button` in `urn:ui`

#### Scenario: Replacement that does not resolve
- **WHEN** `urn:ui-next` subsumes `urn:ui` and nothing is registered in `urn:ui-next`, and `<Button xmlns="urn:ui"/>` and `<Panel xmlns:u="urn:ui" mc:MustUnderstand="u"/>` are read
- **THEN** the first gives start object `Button` in `urn:ui`, and the second reports the must-understand error for `urn:ui`, because the unresolved replacement makes `urn:ui` unsupported

### Requirement: Chain with a replacement that does not resolve

A chain of subsumptions SHALL end at the last namespace that resolves when a later replacement does not
(deliberate difference 34). That namespace is unsupported, because its own replacement does not resolve, so
the older namespaces that end at it SHALL NOT be understood either.

#### Scenario: Later replacement that does not resolve
- **WHEN** `urn:ui-2019` (which registers `Gauge`) subsumes `urn:ui-2015`, `urn:ui-next`, in which nothing is registered, subsumes `urn:ui-2019`, and `<Gauge xmlns="urn:ui-2015"/>` is read
- **THEN** the start object is `Gauge` in `urn:ui-2019`, and `mc:MustUnderstand` for `urn:ui-2015` reports the must-understand error for `urn:ui-2019`

### Requirement: Attributes with one name after subsumption

Two attributes of one element whose names differ only by an old and a newer namespace URI SHALL NOT be an XML error,
because XML compares the declared URIs. Both SHALL reach the node stream, and loading SHALL report the second
assignment, as with .NET.

#### Scenario: Old and new namespace on one element
- **WHEN** `urn:ui` subsumes `urn:ui-2019`, and `<Button xmlns="urn:ui" xmlns:u="urn:ui" xmlns:old="urn:ui-2019" u:Tag="1" old:Tag="2"/>` is read and loaded
- **THEN** the node stream has the member `Button.Tag` twice without a reader diagnostic, and loading fails with a duplicate-member error that covers `old:Tag`

### Requirement: Mapped prefixes in text

Prefixes that the reader resolves in text, in `x:TypeArguments` and in names of markup extensions, SHALL
give the mapped namespace, as `XmlCompatibilityReader.LookupNamespace` does. Other text SHALL keep its
spelling.

#### Scenario: Type arguments with an old namespace
- **WHEN** `urn:ui` subsumes `urn:ui-2019`, and `<Box xmlns:old="urn:ui-2019" x:TypeArguments="old:Button" Tag="{x:Type old:Button}" Note="(old:Button.Tag)"/>` is read and loaded, where `Box` is generic
- **THEN** the start object has the type argument `Button` in `urn:ui`, `Tag` gets the type value of `Button` in `urn:ui`, and `Note` is `"(old:Button.Tag)"`

### Requirement: Subsumption conflicts

`build()` SHALL fail with an error that names the namespaces when one older namespace is subsumed by
two different newer namespaces, or when subsumptions form a cycle, as System.Xaml reports
`DuplicateXmlnsCompat` and `XmlnsCompatCycle`.

#### Scenario: Two newer namespaces
- **WHEN** `urn:ui` and `urn:ui-next` both subsume `urn:ui-2019`
- **THEN** `build()` fails with an error that names `urn:ui-2019`, `urn:ui` and `urn:ui-next`

#### Scenario: Cycle
- **WHEN** `urn:a` subsumes `urn:b` and `urn:b` subsumes `urn:a`
- **THEN** `build()` fails with an error that names the cycle through `urn:a` and `urn:b`

### Requirement: Markup compatibility on round trip

Markup compatibility SHALL be resolved by the reader alone. The text writer SHALL write the node stream
it is given, so ignored content, unchosen alternatives and markup compatibility attributes are not
written back, as System.Xaml `XamlXmlWriter` has no markup compatibility support.

#### Scenario: Round trip after processing
- **WHEN** a document with `mc:Ignorable`, a `d:` attribute and an `mc:AlternateContent`, with one prefix for each namespace, is read, written and read again
- **THEN** the second node stream equals the first as the text writer's "Round trip" requirement compares them, and the written text contains no `mc:Ignorable`, `d:` attribute, `mc:AlternateContent`, `mc:Choice` or `mc:Fallback`
