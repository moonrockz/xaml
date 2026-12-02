# Design

## Context

See proposal.md for motivation. This change takes over the property path parts of
`add-xaml-foundation` (its D10, its `property-paths` spec and its "Property path values"
requirement) and corrects them against WPF, Avalonia and MAUI as the owner directed on 2026-12-01.
The first review of 2026-12-01 (findings P1 to P10, and the path part of D13) is folded in, and so is
the second review (items 2P1 to 2P13), the verification round (items 3P1 to 3P8, 3P-OD1 and the
path part of 3X4) and the round-4 delta check (items 4P1 to 4P7), all listed under "Review items" at
the end.

It builds on three changes that are being drafted at the same time:

- `add-dependency-object`: `PropertyRegistry` with a global default (`PropertyRegistry::default()`),
  its `RegistryId` (`PropertyRegistry::id()`) and extension tables keyed by `ValueKey[T]`
  (`extension`, `set_extension`, its D2), `OwnerType` with `base_type`, `add_owner` of a property, typed
  `DependencyProperty[T]` with the property's equality, the erased handle `PropertyInfo` with
  `owner_type` (the registering owner) and `equal_values` (its D3), `register_read_only` returning
  `DependencyPropertyKey[T]` and `set_with_key` (its D5), `ValueKey[T]` with the shared primitive and
  `DependencyObject` keys and `AnyValue` (with `key_id`), dependency objects by composition with a
  host value (`host()`, `release_host`, its D4), `DependencyObject::registry()`, and
  `add_change_handler`, whose handlers receive the `PropertyInfo` and the old and new values as
  `AnyValue` and which returns a `HandlerToken` (its D9, D10). An operation commits its new state
  before it runs change callbacks, and an error from a callback leaves the committed state in place.
  Nested mutations and raises share the depth counter of `guard_nesting(label, f)` (its D9). A
  dependency object belongs to the registry of its owner type, and links, events and qualified path
  access do not cross registries (its registry-isolation rule).
- `add-xaml-foundation`: registered type converters (`TypeConverter`, both directions, in the style of
  System.ComponentModel `TypeConverter` as System.Xaml uses it, whose `convert_from` allows an absent
  context, its D19) that receive the `ServiceContext` (its D14: `resolve_prefix`, `resolve_type`, `schema_context`, target object and member, root object; on
  save `schema_context`, `lookup_prefix` and `name_provider`), the text-input lookup of a XAML type
  (its parse function or its type converter), the registration of a type's `ObjectKey` with base
  views for separately keyed derived types (its review item 2F3), the object writer and the object
  reader. It depends on no other change.
- `add-xaml-dependency-integration`: the `@dependency` import of `moonrockz/xaml/schema`, the link
  from a XAML type to its dependency owner type (`XamlType::dependency_owner`, inherited by derived
  XAML types, its D3), the reverse lookup `SchemaContext::xaml_type_for_owner(owner) -> XamlType?`,
  which returns an owner type's canonical XAML type, the first in registration order whose
  `XamlType::declared_dependency_owner()` is that owner (its D3), and the conversion of XAML values
  to `AnyValue` (`XamlType::any_value_converter`, which the XAML language primitives have, its D4).

MoonBit constraints that shape the design: no runtime reflection, no `Any` type or downcast (values
of unknown type are `AnyValue`), no closure equality, no method overloading, no weak references, and
reference counting on some backends.

### How the three frameworks parse and evaluate paths

| Aspect | WPF `PropertyPath` | Avalonia binding path | MAUI binding path |
| --- | --- | --- | --- |
| Parser | `MS.Internal.Data.PathParser` state machine | `BindingExpressionGrammar` state machine | `BindingExpression.ParsePath`, split at `.` |
| Names | any text except `. / [ ]` outside parentheses, trimmed (`PathParser.cs:167-207`, `:368-371`) | identifiers | any text between dots, trimmed (`BindingExpression.cs:241-245`) |
| Leading `.`, `.` alone | allowed; `.` and empty name the source | `.` alone names the source; `.Name` is an error ("Expected end of expression.", `BindingExpressionGrammar.cs:96-99`, `:138-142`, `:163-184`) | allowed (`BindingExpression.cs:228-239`) |
| Empty segment, trailing `.` | not rejected | error ("Unexpected end of expression." for `A.`, "Expected end of expression." for `A..B`, `BindingExpressionGrammar.cs:96-104`, `:186-212`) | error ("Path contains an empty part", `BindingExpression.cs:241-245`) |
| Type-qualified `(Owner.Prop)` | yes, dependency or CLR property, any position; last `.` splits owner; `(Name)` is a plain name, parentheses stripped without trimming (`PropertyPath.cs:564-583`) | `(ns:Owner.Prop)` attached only, also after `.` | not supported |
| Indexer arguments | `,`-separated, one nested `[]` level counted (`PathParser.cs:209-360`) | `,`-separated, no white space inside (`ArgumentListParser.cs:8-51`) | one argument, the untrimmed text between `[` and the final `]` (`BindingExpression.cs:249-261`) |
| Empty indexer `[]`, `[ ]` | both one empty argument (`PathParser.cs:249-271`, `:315-334`) | both an error ("Expected indexer argument.", `ArgumentListParser.cs:16-22`) | `[]` an error ("Indexer did not contain arguments"); `[ ]` one argument, a space (`BindingExpression.cs:256-261`) |
| Typed arguments | `(Type)value` at the start of an argument; the value is trimmed and converted with the type's converter, the invariant culture and no context (`PropertyPath.cs:740-783`) | no | no |
| Indexer selection | default or named indexer, overloads by argument count and type | the `Item` indexer, else the first indexed property, on the type and then each base type (`ReflectionIndexerNode.cs:126-160`) | overloads of the default indexer (`GetIndexer`); an integer-looking argument prefers an `int` parameter (`BindingExpression.cs:282-292`) |
| Escape | `^` inside indexers | none (`^` is the stream operator) | none |
| Extra syntax | `/` current item (`PathParser.cs:113-146`), `(0)` parameters | `$parent`, `#name`, `!`, `^`, `?.`, casts `(Type)` and `((Type)Property)` | none |
| Member lookup | reflection; a dependency property first | reflection and `AvaloniaProperty` registry | reflection |
| Change tracking | dependency-property invalidation, `INotifyPropertyChanged` (`PropertyChangedEventManager`) or `ValueChangedEventManager` (`PropertyPathWorker.cs:849-881`) | property accessor plugins with weak subscriptions | `INotifyPropertyChanged` handlers on each object in the path |
| Errors | binding path errors are traced, not thrown; construction-time errors throw | `ExpressionParseException` with a position | `FormatException` |

Sources: dotnet/wpf `PathParser.cs` and `PropertyPath.cs` (`ResolvePropertyName`,
`ResolveIndexerParams`, `GetTypedParamValue`, `GetPropertyHelper`, `GetTypeFromName`,
`NormalizePath`), `PropertyPathConverter.cs` (`ConvertTo`) and `PropertyPathWorker.cs`
(`IsPathCurrent`); the WPF "PropertyPath XAML Syntax" page; AvaloniaUI/Avalonia
`BindingExpressionGrammar.cs`, `ArgumentListParser.cs` and `ReflectionIndexerNode.cs`; dotnet/maui
`BindingExpression.cs` (`GetIndexer`) and the MAUI "Binding path" page. `NormalizePath`,
`GetTypedParamValue`, `GetPropertyHelper` (`PropertyPath.cs`) and `ConvertTo`
(`PropertyPathConverter.cs`) were read for the second review. Every line range in this design was
read for the verification round: dotnet/wpf `PathParser.cs`, `PropertyPathWorker.cs` and
`Storyboard.cs` (main), `PropertyPath.cs`; AvaloniaUI/Avalonia `BindingExpressionGrammar.cs`,
`ArgumentListParser.cs` and `ReflectionIndexerNode.cs` (master); dotnet/maui `BindingExpression.cs`
(main). For the round-4 delta check, dotnet/wpf `DependencyObject.cs`, `PropertyPathConverter.cs` and
`BindingExpression.cs` (PresentationFramework `System/Windows/Data`, main) and AvaloniaUI/Avalonia
`AvaloniaPropertyRegistry.cs` (master) were read at the ranges cited. Citations without a line range
come from the first review.

## Goals / Non-Goals

**Goals:**

- The WPF PropertyPath grammar for binding source paths, minus the forms the owner put out of scope,
  with the same segment meanings and escapes.
- One path model for later binding and storyboard work.
- Evaluation and observation that never raise for an unresolved path and never recurse.

**Non-Goals:**

- The proposal's out-of-scope list. In addition: storyboard-specific checks (WPF's `Storyboard`
  requires an animatable dependency property on a dependency object at the end of the path,
  `Storyboard.cs:735-762`) belong to a later animation change; this change only provides the path.

## Decisions

### P1. Package placement and imports (Owner)

Owner decisions 1 and 2 (2026-12-01): paths are the package `moonrockz/dependency-object/path`
(`pkgs/dependency-object/src/path`), which imports the root package as
`"moonrockz/dependency-object" @dependency` and nothing from `moonrockz/xaml` and no XML parser. The
XAML converter lives in `moonrockz/xaml/schema`, the only `moonrockz/xaml` package that imports
`"moonrockz/dependency-object/path" @path`.

### P2. Scope of the grammar (Owner)

Owner decision 7 (2026-12-01): parse, evaluate (get and set) and observe (re-targeting, dispose);
segments for dependency properties, type-qualified members `(Owner.Member)` (dependency properties,
attached or not, and registered instance properties, allowed after a dot), indexers (typed
arguments, `^` escape, several arguments) and registered plain properties with optional change
sources. The parser takes a resolver for prefixes and owner types. WPF `/` current-item syntax and
`(0)` path parameters are out of scope, and so are generic owner and argument types (P5).

### P3. The parser follows WPF `PathParser` (Call)

The parser is a loop over UTF-16 code units with WPF's states (start, drill-in, property, indexer)
and the same character rules: names stop at `.`, `/`, `[` and `]` outside parentheses; parentheses
nest by level counting; white space between segments is skipped and names are trimmed; after a
segment only `.`, `[`, white space or the end may follow (WPF's drill-in state reports anything else
as a path syntax error). `(Name)` without a dot is an unqualified name: WPF trims the whole segment
text and then strips the parentheses without trimming again (`PathParser.cs:198`,
`PropertyPath.cs:564-583`), so `(Width)` is `Width` and `( Width )` is the name ` Width ` with its
spaces, which no registered member matches. Owner decision 8 (2026-12-01): `()` and `( )` keep the
inner name verbatim, the empty name and the name ` `, and are not diagnostics. WPF's `PathParser`
makes the nonempty text `()` a property segment (`PathParser.cs:198-202`) and `ResolvePropertyName`
assigns the stripped text as the name (`PropertyPath.cs:579-583`); MAUI keeps the trimmed whole
segment as the name (`BindingExpression.cs:241-245`, `:265-268`). No registered member matches either
name, so evaluation reports an unknown member.

Indexer arguments are read in three stages (`PathParser.cs:209-360`, `PropertyPath.cs:696-768`):

1. Tokenizing, with WPF's four sub-states (begin, type, value, done) and `^` escaping the next
   character. Leading unescaped white space is skipped. Only an unescaped `(` at the start of an
   argument opens a type prefix, and the first unescaped `)` ends it; escaped characters inside the
   prefix are kept. A parenthesis anywhere else is literal text, so `[foo)]` has the argument
   `foo)`. Escaped characters, escaped white space included, are kept in the value text. When the
   last character of the value text is unescaped white space, the whole trailing white-space run is
   trimmed, escaped white space included, so `Lookup[key^  ]` has the argument `key`; when the last
   character is escaped, nothing is trimmed, so `Lookup[^ key^ ]` has ` key `.
2. Selection. Without a prefix, the argument is the value text as it is. Preserve `()` in single
   literal arguments that both Avalonia and MAUI accept verbatim, such as `[()]` and `[()x]`
   (owner rule, below). Otherwise use WPF's value text: `[() x]` is the argument ` x`, because
   WPF keeps white space after the prefix (`PathParser.cs:291-314`) and an empty prefix selects the
   value text (`PropertyPath.cs:701-705`). With a nonempty prefix and an empty value text, the argument
   is a path parameter or the literal text `(Name)` (P6). With both nonempty, typed conversion
   applies when the type resolves; otherwise the argument is the text `(Type)value`.
3. Conversion. The value text is trimmed at both ends, escaped white space included, and then
   converted, so `[(sys:String)^ key^ ]` yields `key` (`PropertyPath.cs:746`). The trimmed text is the
   typed argument's retained text. It may be empty: in `[(sys:String)^ ]` the value text is one
   escaped space, so it is nonempty and selects typed conversion, and the trim leaves the empty text,
   which WPF's string branch returns as the value (`PropertyPath.cs:740-746`, `:773-774`).

An argument may be empty: `[ ]` and each argument of `[,]` are empty arguments, as in WPF.

Bracket nesting inside an argument follows `PathParser` exactly: an unescaped `[` at the indexer's
own level opens one nested pair; inside that pair every character, including `[`, `,` and white
space, is part of the argument; only the `^` escape and `]`, which closes the pair, are
significant. WPF does not count a second `[` inside the nested pair, so `X[a[[1]],b]` gives the single
argument `a[[1]`, closes the indexer at the next `]`, and then fails with a path syntax diagnostic at
the `,`. An earlier draft balanced brackets to any depth; that would accept paths WPF reads
differently, so it was dropped.

Four inputs follow Avalonia and MAUI, which agree against WPF (owner rule): an empty segment
(`A..B`), a trailing `.` (`A.`) and an indexer with nothing between its brackets (`A[]`) are
diagnostics. WPF accepts the first two (the leading dots of a name are kept for XLinq,
`PathParser.cs:172-174`) and passes `[]` as one empty argument. An empty type prefix stays in the
argument text only in a single literal argument that both accept verbatim: Avalonia reads an
argument up to a `,`, `]` or white space (`ArgumentListParser.cs:18`) and MAUI passes the text
between the brackets (`BindingExpression.cs:249-261`), so both read `[()]` as `()` and `[()x]` as
`()x`, where WPF's empty prefix leaves only the value text (`PropertyPath.cs:701-705`). They do not
agree on `[() x]`: Avalonia stops the argument at the space and then requires `,` or `]`
(`ArgumentListParser.cs:16-43`), while MAUI slices `() x` verbatim (`BindingExpression.cs:249-261`),
so it follows WPF and is the argument ` x`. `A[ ]` follows WPF and is one empty
argument: Avalonia rejects it (`ArgumentListParser.cs:16-22`), but MAUI passes the space as the
argument (`BindingExpression.cs:256-261`), so the two do not agree against WPF.

Alternative: a recursive-descent parser. Rejected; AGENTS.md requires loops over input-controlled
nesting, and WPF's state machine already has that shape.

### P4. The path model (Call)

A `PropertyPath` is an immutable array of segments and the `RegistryId` of the registry it was parsed
with (P10). Each segment keeps its resolved identities apart from its spelling, the prefix and names
as written:

- `Property(name)`, resolved against the value it is applied to when evaluated (WPF, MAUI and
  Avalonia all resolve plain names late).
- `Qualified(spelling, member)`, where `member` is `Dependency(PropertyInfo)` or `Plain(property)`,
  a registered plain property (P9), both resolved at parse time. Each member has a declaring owner:
  `PropertyInfo::owner_type` for a dependency property and the registering owner type for a plain
  property.
- `Indexer(arguments)`, where an argument is `Text(text)` or `Typed(spelling, type, text, value :
  AnyValue)`, `type` is the resolved `ArgumentType` (P5) and `text` is the trimmed value text that was
  converted (P3).

Each segment keeps its UTF-16 range in the parsed text for failures; ranges do not take part in
equality. Two paths are equal when their registry ids are equal and their segments are equal: names
by text, qualified segments by member identity, typed arguments by argument-type identity and
retained text. Spellings do not take part in equality, so `(local:Grid.Row)` and `(Grid.Row)` that
resolve to the same owner are equal paths, and `(Control.FontSize)`, where `FontSize` of
`TextElement` was added to `Control` with `add_owner`, equals `(TextElement.FontSize)`. This matches
WPF: `NormalizePath` replaces each type-qualified segment by a parameter that holds the resolved
accessor (`PropertyPath.cs`), and `PropertyPathConverter.ConvertTo` writes `dp.OwnerType` for a
dependency property and `pi.DeclaringType` for a CLR property (`PropertyPathConverter.cs`). Typed
arguments compare by retained text because erased values have no general equality (deliberate
difference 7).

Printing writes `.` for the source path, joins segments with `.` (indexers attach without one), and
escapes `^`, `,`, `[`, `]`, `(`, `)` and every leading and trailing white-space character inside
arguments with `^`, so the last character of a printed nonempty argument is never unescaped white
space. An indexer whose only argument is empty prints as `[ ]`, because `[]` is a diagnostic (P3); the
text argument `()` prints as `^(^)`. A typed argument prints its type and its retained text; an empty
retained text prints as one escaped space, `(sys:String)^ `, because `(sys:String)` alone would reparse
as the literal text `(sys:String)` (P6). The printer emits a plain name bare whenever the
bare form reparses as the same plain segment, and parenthesizes it only when needed. `PathParser`
counts parenthesis levels and does not stop at `.`, `/`, `[` or `]` inside them
(`PathParser.cs:167-198`), and `ResolvePropertyName` splits only a segment that starts with `(` and
ends with `)` (`PropertyPath.cs:564-583`, `:892-895`). So `A(B.C)` prints bare as `A(B.C)`, because
`(A(B.C))` would be read as a type-qualified segment; `(A[B])` prints as `(A[B])`, not `A[B]`;
`(Width)` prints as `Width`; `( Width )` prints as `( Width )`, because the bare form is trimmed;
and the names of `()` and `( )` print as `()` and `( )`, because their bare forms are empty. `print()` writes qualified segments and typed arguments with their written spellings, for diagnostics; `print_with(namer)` asks a `PathNamer` for the text of each
declaring owner type and argument type, which the XAML converter uses on save (P18). Parse after
print is the identity on paths for every accepted input.

### P5. The resolver (Call)

`PathResolver` has two functions, both given the prefix (or none) and the name as written:

- `resolve_owner` returns found with the owner type, unknown prefix or unknown name, so diagnostics
  can name the prefix (WPF `GetTypeFromName` fails on an unknown prefix through
  `IXamlTypeResolver`).
- `resolve_argument_type` returns found with an `ArgumentType`, not found, or an error with a
  diagnostic code and message. An `ArgumentType` has an identity, a display name and a converter
  `(String) -> AnyValue raise`. The identity is an `ArgumentScope` (created with
  `ArgumentScope::new()` and compared by identity) and a name unique within that scope. Resolvers
  that name the same registered type share its scope and return equal identities; two resolvers with
  different scopes never do, even for equal names. Not found keeps the argument as text (P6); an
  error stops parsing.

The parser diagnoses `(` or `)` in an owner or argument type name as unsupported syntax (generic
types) before it splits off the prefix. Generic owner and argument types are out of scope; WPF's
`PathParser` accepts them through level counting.

The member of a qualified segment is looked up in the `PropertyRegistry` passed to `parse` (the
global default unless one is passed). An owner type from another registry is a diagnostic. The
lookup walks the owner type and its base types (`OwnerType::base_type`): first a dependency
property, then a registered plain property of an owner-type registration along the same chain,
nearest first (P9). Names added with `add_owner` resolve to the same property identity, whose
declaring owner is the registering owner type. WPF resolves the owner in `ResolvePropertyName` with
the last `.` as separator; so does this parser.

### P6. Typed indexer arguments follow `ResolveIndexerParams` (Call)

As WPF does when it builds a path for XAML, a typed argument's type is resolved and its trimmed value
text converted when the path is parsed (the stages of P3, `PropertyPath.cs:696-768`):

- An empty prefix stays in a single literal argument that both Avalonia and MAUI accept verbatim, so
  `[()]` is the text `()`; otherwise the argument is WPF's value text (`:701-705`), so `[() x]` is
  ` x`. The resolver is not asked (P3).
- `(Name)` with a nonnumeric name and an empty suffix is the literal text `(Name)`, as WPF does "to
  preserve compatibility" (`:732-738`). `(n)` with an integer `n` is a path parameter and is
  rejected (P7).
- With a nonempty suffix, the argument is converted when its type resolves. A resolver that returns
  not found keeps the whole argument as the text `(Type)value`, with the value text before the
  two-sided trim, as WPF falls back when `GetTypeFromName` returns null (`:758-764`). A resolver
  error (the XAML resolver's undeclared prefix or unknown type, P18) is a diagnostic.
- A conversion failure is an argument-conversion diagnostic (WPF `PropertyPathIndexWrongType`,
  `:751-756`). Owner decision 3P-OD1 (2026-12-01, option A): the converter receives no conversion
  context, as WPF's `GetTypedParamValue` calls `ConvertFromString(null,
  CultureInfo.InvariantCulture, param)` (`:770-783`); the type name in the prefix still resolves
  with the resolver and its namespaces.

The type does not select among indexers: a type has one default indexer (P19). At evaluation, the
indexer checks its arguments against its declared parameters (P9) before its getter or setter runs.

### P7. Unsupported syntax is rejected, not reinterpreted (Call)

`/` (current item), a segment starting with `#`, `(n)` path parameters and generic type names (P5)
produce a diagnostic that names the unsupported form. Parsing them as names would give a path that
later means something different when the forms are added. The `#` exclusion is the Owner's: WPF's
`PathParser` gives `#` no meaning (`PathParser.cs:368-371`), and Avalonia starts element names with
it (`BindingExpressionGrammar.cs:117-120`).

### P8. Diagnostics (Call)

`parse(text, resolver, registry?)` raises `PathParseError` with one diagnostic: a code (unclosed
indexer, unmatched parenthesis, path syntax, empty segment, empty indexer, unknown prefix,
unresolved owner, owner from another registry, unknown property, unknown argument type, argument
conversion, unsupported syntax), a message and a UTF-16 range `[start, end)` in the text. The parser
stops at the first error, as WPF's `PathParser` (one error string) and Avalonia's grammar (one
exception with a position) do. It never panics; tests feed it arbitrary strings.

### P9. Value-type and owner-type registration in the `PropertyRegistry` (Owner, details Call)

Owner decision 4 (2026-12-01): one `PropertyRegistry` type with a global default holds owner types,
dependency properties and routed events; path registrations go into the same registry, the default
one unless one is passed. They use the registry extension tables of `add-dependency-object` (its D2):
the path package stores one table under its own `ValueKey[PathTypeTable]` in each registry, as
`add-routed-events` does for routed events. There is no separate path registry.

Call: there are two kinds of registration, both with `registry?`:

- A value-type registration (`register_path_type`) is keyed by `ValueKey[T]` for a MoonBit type. It
  may name the dependency object that a value embeds, `(T) -> DependencyObject?`, for types that
  compose one (`add-dependency-object` D4); `None` means this value has no dependency object, not
  that the value is absent.
- An owner-type registration (`register_owner_path_type`) is keyed by `OwnerType`. It supplies the
  accessor its plain properties and indexer run on: either the `DependencyObject` itself, or a
  projection `(DependencyObject) -> T?` to its receiver type, which typically reads `host()` and
  unwraps it with `ValueKey[T]`. A derived owner type whose receiver type differs registers a base
  view `(TDerived) -> TBase` to the receiver type of each base owner type that registers plain
  members. This path base view is the counterpart, for owner types and `ValueKey[T]`, of the base
  view that `add-xaml-foundation` requires from a separately keyed derived XAML type to its base
  type's `ObjectKey` (its D8, 2F3); the two are registered separately, one with
  `register_owner_path_type`, the other on the XAML type definition. `AnyValue` unwraps only with its
  exact `ValueKey[T]` (`ValueKey::unwrap`), so without the view a base owner's
  getter cannot run on a derived receiver. WPF invokes the resolved CLR accessor on the receiver
  (`GetPropertyHelper` in `PropertyPath.cs` finds it through the base classes).

Each registration declares:

- optionally, which values are absent, `absent : (T) -> Bool` (for example `None` of an optional
  element type); for an owner-type registration it applies to the receiver;
- instance plain properties: name, value key of the property type, the property's equality (`V :
  Eq` or an explicit `equal`, as `DependencyProperty[T]`), getter `(T) -> V`, optional setter
  `(T, V) -> Unit raise`, optional change source;
- at most one default indexer (P19): a `ValueKey[V]` that its getter result, its equality and its
  setter input share; its parameter count; for each parameter, which argument types an explicit
  `(Type)` argument may have (`(ArgumentType) -> Bool`) and how untyped text converts
  (`(String) -> AnyValue raise`); the getter `(T, Array[IndexerArgument]) -> V raise`, where each
  argument carries its text and converted value; the result equality; an optional setter
  `(T, Array[IndexerArgument], V) -> Unit raise`; an optional change source.

A change source is `(T, () -> Unit raise) -> (() -> Unit)`: it calls the callback when the member
may have changed and returns a function that unsubscribes. An unsubscribe function called twice does
nothing. Returning a function keeps the path package independent of how `add-dependency-object`
creates `HandlerToken`s. A duplicate name or a second indexer fails with an error that names
`Type.Name`. A registered setter must raise before it mutates; the README states this contract, and
P12 relies on it.

### P10. Segment resolution and absent values (Call)

`get`, `set` and `observe` take `registry?` (the default unless one is passed) for the registrations.
A registry whose id is not the path's registry id gives a failure before segment 0, and so does a
source that is a dependency object of another registry (`DependencyObject::registry()`). A value is a
dependency object when its key is the `DependencyObject` key of `add-dependency-object`, or when its
type's registration gives the dependency object it embeds. Before segment 0, the source is checked
with its type's `absent` test: an absent source gives `Absent` for the source path and a failure at
segment 0 with the reason "absent value" otherwise.

- A property name on a dependency object resolves first to a dependency property found by the
  `PropertyRegistry` lookup on the object's owner type and base types (a `PropertyInfo`), then to a
  plain property of the value-type registration of the value's type (when the value embeds the
  object), then to a plain property of an owner-type registration along the object's owner chain,
  nearest first. WPF's `ResolvePropertyName` prefers "1. DependencyProperty on the given type".
- On another registered type, a name resolves to its plain property. A registered value whose
  embedded projection returns `None` keeps its plain properties; only a segment that needs the
  dependency object (a dependency property name or a qualified segment) reports that the object is
  absent there.
- A qualified dependency segment reads its `PropertyInfo` from any dependency object of the
  property's registry. This follows WPF's dependency-property model, where
  `DependencyObject.GetValue` takes any dependency property (`DependencyObject.cs:156-171`); Avalonia
  differs for direct properties, which must be registered on the receiver type
  (`AvaloniaPropertyRegistry.cs:263-267`). A dependency object from another registry is a segment
  failure (registry isolation, `add-dependency-object`).
- A qualified plain segment, and an unqualified name that resolved to an owner-type plain property,
  applies only to a receiver in the same registry whose owner type is the declaring owner or derives
  from it; another receiver is a segment failure, as a CLR `PropertyInfo` from WPF's
  `ResolvePropertyName` fails on an object of an unrelated type. The receiver comes from the
  declaring owner's accessor, through a base view when the receiver's owner type registered its own
  receiver type (P9). A missing base view is a segment failure that names the receiver's owner type,
  the declaring owner and the member. An unset or released host (`host()` returns nothing) is a
  segment failure.
- An indexer segment resolves to the indexer of the value's type registration, else of the nearest
  owner-type registration along the object's owner chain (P19). It checks its arguments before its
  getter runs: a different argument count, a
  typed argument whose type the parameter does not accept, or a text conversion that raises is a
  segment failure that names the argument.

Absent values: a member read (dependency property, plain property or indexer) whose value the
registration of its value key declares absent gives the explicit result `Absent`. A path whose last
segment reads an absent value evaluates to `Absent`. Traversing past an absent value is a failure
that names the next segment with the reason "absent value". An unregistered value type is a failure
at the next segment with the reason "cannot step into".

### P11. `get` never raises (Call)

`get(path, source, registry?) -> PathResult`, where `PathResult` is `Value(AnyValue)`, `Absent` or
`Failure(segment index, segment range, reason)`. WPF traces a binding path error and uses the
fallback value, Avalonia reports a binding error notification and MAUI ignores the binding; none
throws to the caller. A getter that raises becomes a failure with that error's message.

### P12. `set` writes the last segment; what a failure leaves (Call)

`set(path, source, value : AnyValue, registry?)` evaluates up to the last segment, then writes a
dependency property with `set_value` through its `PropertyInfo` (WPF's `PropertyPathWorker.SetValue`
calls `DependencyObject.SetValue`), a plain property or the indexer with its setter. It raises
`PathSetError` naming the segment when the registry or the receiver does not match or resolve, the
segment is read-only, the value's key is not the member's value key (the `PropertyInfo` check of
`add-dependency-object`, or the indexer's `ValueKey[V]`), the indexer's arguments do not match its
parameters, or validation rejects the value.

Failure semantics: the path package resolves the receiver and checks writability, the value's key
and indexer arguments before it calls the last segment's getter or setter, so resolution,
writability, type and argument failures change nothing. Dependency-property validation rejects
before the value is stored, and registered setters reject before they mutate (P9), so validation
failures change nothing either. A failure raised by a dependency-property change notification comes
after the commit: it propagates from `set` unchanged, and the new value stays, as
`add-dependency-object` commits before it notifies and WPF leaves a value set when a change callback
throws.

A read-only dependency property (`register_read_only`) fails with an error that names the read-only
segment, as a WPF two-way binding to a read-only property fails. `set_with_key[T](path, source, key
: DependencyPropertyKey[T], value : T, registry?)` writes a read-only property with its key through
the `set_with_key` of `add-dependency-object`, as WPF's `SetValue(DependencyPropertyKey, value)`; it
fails when the last segment is not the key's property. The typed key needs no erased form.

### P13. Observation and re-targeting (Call)

`observe(path, source, callback, registry?) -> PathObserver raise` evaluates the path and keeps, for
each segment, the receiver it reads from and its subscription:

- a dependency property segment adds an object change handler on that object and ignores calls
  whose `PropertyInfo` is not the segment's property (WPF listens per dependency property;
  Avalonia's property accessor subscribes to the object's property changes); the handler's
  `HandlerToken` is the subscription;
- a plain property or indexer segment subscribes its change source, if any, and keeps the
  unsubscribe function.

Subscriptions are kept for every segment up to and including the first member that resolved but
whose read failed or gave `Absent`, so the producer of a failure can recover: an indexer that raised
because its collection was too short is still watched and re-read when the collection grows. WPF's
`PropertyPathWorker.UpdateSourceValueState` likewise keeps listening at the level that failed.

The observer installs these subscriptions and commits its state before it delivers the initial
result (Avalonia binding observables publish the current value on subscription; WPF transfers the
value when a binding activates), so a change made inside the initial callback is handled as a
nested change. If the initial callback raises, the observer disposes every subscription before the
error propagates from `observe`. A later callback error propagates out of the change that triggered
it, as handler errors do in `add-dependency-object`, and the observer stays subscribed.

Every delivery runs inside `guard_nesting` of `add-dependency-object`, so a callback that changes the
path's values counts against the shared nesting limit.

On a notification from segment k, evaluation reads the current receivers before delivering a
result: in a loop from the source, the observer re-reads each receiver and compares it with the
cached one by receiver identity, never by a member's equality. A dependency object compares by
object identity; another value compares with `physical_equal` on the value its registration's
`ValueKey[T]` unwraps. A subscription is reused only while it watches the same receiver identity,
so two distinct receivers that a member's equality calls equal, which hold different
subscriptions, are told apart. The observer rebuilds from the first receiver that changed, or from
segment k when none did, re-reading that segment's member on its receiver, including a leaf or an
indexer whose read failed before. Rebuilding disposes the subscriptions on the old downstream values
and subscribes the new ones, up to the first failing or absent producer. The validation matters
because notifications can arrive out of order: when a change callback of `Border.Child` changes the
old child's `Width`, the observer hears the old child's leaf before it hears `Child`, and without
validation it would deliver the old child's value. WPF's `PropertyPathWorker.IsPathCurrent` walks the
path the same way and compares each cached item, to deduce such "event leapfrogging"
(`PropertyPathWorker.cs:959-996`). WPF runs that check to detect a stale receiver before it writes to
the source, and only for selector properties and `ComboBox.Text` (`BindingExpression.ShouldIgnoreUpdate`,
`BindingExpression.cs:2205-2268`); this observer runs it before every delivery.

Each subscription carries a generation number; a notification from an older generation is ignored,
because `add-dependency-object` calls handlers over a copy of the handler list and a removed handler
can still run once. The observer commits its new state before it calls the callback, so a change
made inside the callback is handled immediately as a nested change, matching the dependency-object
notification order.

Invariants: fresh-read equivalence assumes stable reads, that is, getters that return the same value
when read twice without a change in between (WPF exempts XLinq properties that it knows to be
"non-idempotent" from its check, `PropertyPathWorker.cs:998-1009`). Under that assumption, at entry
to each callback, the delivered result equals, under P14, a fresh `get`. For a path with no unwatched
segment (P15), the settled guarantee applies after every path-affecting change is reported,
including receiver replacement: the last delivered result then equals a fresh `get`. A silent
replacement can leave the observer stale until another notification reaches it. `add-dependency-object`
commits a new value and does not notify when the property's equality calls the old and new values
equal (its D9), so replacing `Child` by a panel that a custom equality of `Child` calls equal to the
old one leaves the observer subscribed to the old panel; a later change of the new panel's `Width` is
not heard, and the next notification that reaches the observer re-reads the receivers and re-targets.
A notification skipped because an earlier handler or callback raised (`add-dependency-object` skips
the rest of that notification, its D9) is likewise outside the guarantee: the committed value can
differ from the last delivered result until a later notification reaches the observer.

Reclamation: an observer and its sources reference each other through handlers until disposed.
Tests verify on native and linear wasm that a disposed observer and its former sources are
reclaimed, as `add-dependency-object` verifies its own cycle shapes.

### P14. Equal results are suppressed (Call)

The observer compares each new result with the last result it delivered, not with the last one it
computed, so a tolerant equality cannot accumulate drift. `AnyValue` has no equality of its own in
`add-dependency-object`; equality belongs to the member. When both results are values with the same
value key, they compare with the equality of the newly resolved terminal member: the dependency
property's equality through `PropertyInfo::equal_values`, or the equality registered with the plain
property or indexer (P9). Values with different value keys are unequal. `Absent` equals `Absent`.
Failures compare by segment index and reason. The source path has no segment to notify, so it
delivers only its initial result and needs no comparison.

### P15. Unwatched segments are listed (Call)

MAUI's documentation states that changes on objects without `INotifyPropertyChanged` are ignored;
WPF and Avalonia do the same silently. The observer still evaluates such segments and lists them
(`unwatched() -> Array[(Int, String)]`) so callers can detect a path that cannot update. The string
is the member name for a property or qualified segment and the `[...]` text for an indexer.

### P16. Dispose (Call)

`PathObserver::dispose` disposes every subscription, marks the observer disposed and drops the
callback; later or queued notifications are ignored; a second call does nothing.

### P17. No recursion (Call)

Parsing, printing, evaluation, setting and re-targeting are loops over segment arrays and explicit
level counters. Stress tests use 100 000 segments, 100 000 nested parentheses and an indexer
argument with 100 000 `[` characters inside one nested pair, on all four targets.

### P18. XAML property path converter (Owner location, Call design)

Owner decision 1 places the converter in `moonrockz/xaml/schema`. WPF puts
`[TypeConverter(typeof(PropertyPathConverter))]` on the `PropertyPath` type, so:

- The schema package provides `property_path_type(namespace, name, registry? :
  @dependency.PropertyRegistry)`, a XAML type definition whose type-level `TypeConverter`
  (registered as `add-xaml-foundation` registers converters) converts text to a path (`ConvertFrom`)
  and a path back to text (`ConvertTo` the string type). It registers `ObjectKey[PropertyPath]`,
  which reads the value back and compares values with path equality (P4). The converter passes the
  registry to `@path.parse`, so an owner type from another registry is a load error. The host
  registers the type under its own namespace, as WPF's type lives in the presentation namespace,
  which this module does not own. All path converters share the resolved argument registration's
  identity, including across namespace aliases: the schema package keeps one `ArgumentScope` per
  schema context, created on first use and held by that schema context, and every property path type
  definition converting in that context uses it.
- Loading: the converter builds a `PathResolver` from the `ServiceContext` of `add-xaml-foundation`
  (its D14). An owner prefix goes through `resolve_prefix` (System.Xaml `IXamlNamespaceResolver`); an
  unknown-prefix error is reported only when a prefix is written, and an unprefixed name with no
  default namespace in scope is an unresolved type. `prefix:Name` goes through `resolve_type`
  (System.Xaml `IXamlTypeResolver`, which WPF's `GetTypeFromName` uses) and `schema_context` to the
  `XamlType`, and the owner type through `XamlType::dependency_owner`
  (`add-xaml-dependency-integration`).
- Typed arguments during load: argument types resolve with the namespace scope of the value. An
  undeclared prefix or an unknown type is a resolver error, as System.Xaml's `XamlContext` and
  `ObjectWriterContext` throw for both. The argument type's identity is the shared `ArgumentScope` of
  the load's schema context and the resolved `XamlType`'s identity, which does not depend on the
  prefix, the namespace alias the document used (`add-xaml-foundation` D11, D17) or the property path
  type definition. Equal identities mean the same schema context and the same `XamlType`, that is,
  the same text-to-value registration. The path holds that name, not a type value:
  where WPF resolves a `System.Type`, the foundation's type values (`TypeValue` in
  `urn:moonrockz:xaml`, `type_value_type`, its D8) are not used, because the argument needs the
  type's text-input conversion, not a value of the type-value type. The trimmed text converts
  through the type's text-input lookup (its parse function or its type converter) with invariant
  rules and no conversion context (Owner decision 3P-OD1, option A, as WPF's `GetTypedParamValue`
  passes a null context and the invariant culture, `PropertyPath.cs:770-783`). The type prefix
  resolves with the value's (outer) namespace scope. Invoke the argument converter with absent context: a type
  converter's `convert_from` receives no `ServiceContext` (`add-xaml-foundation` D19 allows an absent
  context for this use), and a parse function receives only the text. The result then goes through
  `XamlType::any_value_converter`. A missing conversion or a failure in either step is an
  argument-conversion error.
- A parse failure becomes a load error that carries the path diagnostic. It names the member when
  there is one, otherwise the initialized type (a root or object element `<PropertyPath>` whose text
  initializes it), with the value and its source range. The outer range locates the value in the XML
  source; the inner half-open UTF-16 range indexes the decoded string that the converter receives,
  after entity and character references are expanded.
- Saving (`add-xaml-foundation` D19, D22, and the save-side `ServiceContext` with `schema_context`
  and `lookup_prefix`): `ConvertTo` text prints with `print_with` and a namer built from the save
  context. Each qualified segment is written under its declaring owner (P4), as WPF's
  `PropertyPathConverter.ConvertTo` writes `dp.OwnerType` or `pi.DeclaringType`, so
  `(Control.FontSize)` saves as `(TextElement.FontSize)`. The owner's XAML type is
  `SchemaContext::xaml_type_for_owner(owner)` of `add-xaml-dependency-integration` on the save
  schema: the first XAML type in registration order whose `declared_dependency_owner()` is that owner
  (types that only inherit the link are not candidates). A typed argument saves under its own XAML type
  identity with its retained text, an empty retained text as one escaped space (P4). It is printed
  only when the save schema resolves the same text-to-value registration, compared by registration
  identity, not by type name: its identity's scope must be the shared scope of the save schema
  context, so the save schema is the schema the argument was converted in, whichever property path
  type definition converted it, and its name must name a XAML type there. The prefix comes from `lookup_prefix` for the type's namespace, which declares the
  namespace in the saved document when it is not declared yet, so a namespace that appears only
  inside path text is declared. WPF's `PropertyPathConverter.ConvertTo` does the same for the
  parameters that `NormalizePath` made from type-qualified segments, through
  `INamespacePrefixLookup`.
- Saving fails with an error naming both registry ids when the path's registry differs from the
  converter's, because path identity includes the registry (P4) and the reloaded path would be
  parsed with the converter's registry.
- A segment or argument that cannot round-trip is a save error naming the member and the owner or
  argument: an owner for which `xaml_type_for_owner` returns none, a generic XAML type (P5), or an
  argument type whose scope is not the shared scope of the save schema context or whose name names
  no XAML type there.
- Re-escaping on save comes from the Owner's round-trip requirement (P4), not from WPF: WPF's
  `PropertyPathConverter.ConvertTo` appends names and parameter strings as they are
  (`PropertyPathConverter.cs:246-277`).

### P19. One default indexer per type (Owner)

Owner decision P8 (2026-12-01): a registered type has at most one indexer, its default indexer, with
one parameter list, in this release. WPF's `PropertyPathWorker` also resolves named indexed members
and chooses among indexer overloads by argument count and type; MAUI chooses among overloads of the
default indexer (`BindingExpression.GetIndexer`, preferring an `int` parameter for an integer-looking
argument); Avalonia's `ReflectionIndexerNode` takes the `Item` indexer, else the first indexed
property, checking the type before each base type (`ReflectionIndexerNode.cs:126-160`). Named
indexers and overload selection are deferred and listed as out of scope in the proposal.

When both a wrapper and its owner type register a default indexer, the receiver's own type's indexer
wins (nearest first): an indexer segment uses the indexer of the value-type registration of the value
it is applied to, else the indexer of the nearest owner-type registration along the embedded
object's owner chain, the order P10 gives plain properties. The registered indexer declares
its parameter count, the argument types each parameter accepts and how text converts (P9), so a
mismatch fails before its getter or setter runs. A later change can add indexer registrations with
a name or default status and further parameter lists without changing the path model, because an
indexer segment already keeps each argument's text and typed value.

## Deliberate differences

Each is forced by MoonBit or by an owner decision and is listed in the module README.

1. **Registered plain properties instead of reflection.** WPF, Avalonia and MAUI find CLR properties
   and indexers by reflection. MoonBit has none, so plain members and the indexer are registered
   per type (P9), with base views where a derived owner type has its own receiver type.
2. **One default indexer per type.** WPF resolves named indexers and chooses among indexer
   overloads, and MAUI chooses among overloads of the default indexer; this release registers one
   default indexer with one parameter list per type (Owner, P19).
3. **Change sources instead of `INotifyPropertyChanged` and `INotifyCollectionChanged`.** MoonBit
   has no interface that arbitrary types implement for change events; each registered member
   supplies a change source (P9).
4. **Unsubscribe functions and subscription tokens.** .NET removes handlers by delegate equality;
   MoonBit closures have no equality, so change sources return an unsubscribe function and object
   change handlers return `HandlerToken`s, which the observer disposes.
5. **Strong references.** WPF and Avalonia hold path sources weakly. MoonBit has no weak references,
   so an observer keeps every object on its path alive until `dispose` (P16).
6. **`AnyValue` results and declared absence.** .NET returns `object` and uses `null` for a missing
   value; MoonBit has no `Any` type and no universal null, so results are `AnyValue` read back
   through `ValueKey[T]`, and a registration declares which values are absent (P9, P10).
7. **Typed arguments compare and print by retained text.** WPF keeps the converted parameter value.
   Erased `AnyValue`s have no general equality, so a typed argument compares by its argument-type
   identity and the text it was converted from, and prints and saves that text (P4, P18).
8. **Registry isolation.** WPF has one process-wide set of types and properties. Here a path records
   its registry, `parse` rejects an owner type from another registry, and `get`, `set` and `observe`
   reject a registry or dependency object that does not match (P10), following deliberate difference
   1 of `add-dependency-object`.

Behavior that follows Avalonia and MAUI over WPF (P3: empty segments, trailing `.` and `[]` are
diagnostics, and an empty type prefix stays in single literal arguments both accept verbatim, such as
`[()]`) is not a difference under the owner rule but is documented next to the list; `[ ]` and
`[() x]` follow WPF. Out of scope, not differences: generic owner and argument types (P5), and the casts `(Type)`
and `((Type)Property)` of Avalonia binding paths.

## Risks / Trade-offs

- [Observers keep sources alive] → `dispose` removes every subscription; the README states the
  ownership rule; tests check that a disposed observer holds no subscription, and on native and
  linear wasm that it is reclaimed (P13).
- [Re-entrant changes during notification] → generation numbers, receiver validation and committed
  state before every delivery, the initial one included, and the shared nesting guard (P13); tests
  change the path from inside the initial and later callbacks.
- [Reference cycles on reference-counted backends] → an observer and its sources reference each
  other through handlers until disposed; the leak is documented with the dependency-object
  tree-cycle risk.
- [WPF compatibility quirks in typed arguments, trimming and bracket nesting (P3, P6)] → follows WPF
  except where Avalonia and MAUI agree against it (P3); the README shows that a standalone
  resolver's not-found leaves the text untouched, that `Lookup[key^  ]` trims the escaped space,
  that `[(sys:String)^ key^ ]` yields `key`, that `[()]` is the text `()`, that `( Width )` keeps its
  spaces, that `()` is the empty name, and that `X[a[[1]],b]` is a syntax error.
- [Registered setters that mutate before raising] → the contract is documented (P9); the path
  package cannot enforce it, and its own checks run before any setter.
- [Concurrent drafts of `add-dependency-object`, `add-xaml-foundation` and
  `add-xaml-dependency-integration`] → this design uses the names those drafts define
  (`DependencyObject::registry()`, `PropertyInfo::owner_type`, `OwnerType::base_type`, `host()`,
  `guard_nesting`, base views, `SchemaContext::xaml_type_for_owner`); task group 4 adapts to any
  later renames.

## Migration Plan

None; nothing is published. The revised `add-xaml-foundation` drops its property path parts (D10,
`specs/property-paths`, the "Property path values" requirement, task group 5), so one change owns
the `property-paths` capability.

## Change dependencies

Groups 1 to 3 depend on `add-dependency-object`, including its registry-isolation rule,
`DependencyObject::registry()`, `PropertyInfo::owner_type`, `OwnerType::base_type`, `host()` and
`guard_nesting`; group 3 (observation) also needs its task 3.4 (change notification,
`add_change_handler` and `remove_change_handler` with `HandlerToken`, `guard_nesting`). Group 4 also
depends on `add-xaml-foundation` (`TypeConverter` registration with a `convert_from` that allows an absent
context, its D19, the text-input lookup, `ObjectKey`
registration, `ServiceContext` on load and on save with `schema_context` and `lookup_prefix`, object
writer and object reader, and the root `load` and `save` of its task group 9, which group 4's tests
use) and on
`add-xaml-dependency-integration` (`XamlType::dependency_owner`,
`SchemaContext::xaml_type_for_owner`, `XamlType::any_value_converter` and the `@dependency` import
of `schema`). Independent of
`add-routed-events`. No change depends on this one. Paths inside markup extension arguments, such as
`{Binding Items[0,1]}`, rely on the registered bracket pairs of `add-xaml-foundation` (its D13,
System.Xaml `MarkupExtensionBracketCharactersAttribute`).

## Open Questions

None.

## Review items

The second review of 2026-12-01 for this change, and where each item is applied.

| Item | Decisions | Requirements | Tasks |
| --- | --- | --- | --- |
| 2P1 owner-type plain properties on derived receivers | P5, P9, P10 | Registered value types; Segment resolution; Qualified segment resolution | 2.1, 2.2 |
| 2P2 declaring owner of a qualified segment | P4, P18 | Type-qualified segments; Path identity and spelling; Property paths on save | 1.2, 4.4 |
| 2P3 registry for path values | P4, P5, P10, P18 | Registry of a path; Property path type | 1.3, 2.2, 4.2 |
| 2P4 parse-print-parse and trimming | P3, P4, P6 | Indexer segments; Indexer escapes; Typed indexer arguments; Printing round trip | 1.3, 1.5 |
| 2P5 delivered values match a fresh `get` | P13 | Re-targeting; Observed result matches evaluation | 3.2, 3.4 |
| 2P6 guards, initial callback, change sources | P9, P13 | Change observation | 3.1, 3.3 |
| 2P7 registered indexer | P9, P10, P12, P19 | Registered indexers; Failed sets | 2.1, 2.4 |
| 2P8 argument-type identity | P5, P18 | Path identity and spelling; Paths that cannot be saved | 1.2, 4.4 |
| 2P9 generic types | P5, P7, P18 | Unsupported WPF and Avalonia syntax; Paths that cannot be saved | 1.4, 4.4 |
| 2P10 path values in the schema | P18 | Property path type; Namespace resolution in paths; Typed indexer arguments in XAML | 4.2, 4.3 |
| 2P11 observation details | P10, P14, P15 | Absent values; Unwatched segments | 2.2, 3.2 |
| 2P12 converter context and errors | P18 | Typed indexer arguments in XAML; Property path conversion errors | 4.3 |
| 2P13 differences and comparison table | Context, differences 7 and 8 | none | 2.6 |

The verification round of 2026-12-01 for this change:

| Item | Decisions | Requirements | Tasks |
| --- | --- | --- | --- |
| 3P1 observer staleness and receiver identity | P13 | Re-targeting; Observed result matches evaluation | 3.2, 3.3, 3.4 |
| 3P2 saving across registries and argument registrations | P18 | Paths that cannot be saved | 4.4 |
| 3P3 indexer argument stages | P3, P4, P6 | Type-qualified segments; Indexer segments; Typed indexer arguments; Printing round trip | 1.3, 1.5 |
| 3P4 printing `A(B.C)` | P4 | Printing round trip | 1.5 |
| 3P5 comparison table, `[ ]`, indexer order | Context, P3, P10, P19 | Indexer segments; Indexer resolution order | 1.3, 2.2 |
| 3P6 setter validation in tests | P12 | none | 2.4 |
| 3P7 `#` attribution, WPF descriptions | Non-goals, Context, P7 | Unsupported WPF and Avalonia syntax | 1.4 |
| 3P8 four-target coverage | none | none | all scenario tasks |
| 3P-OD1 no context for argument conversion (Owner, A) | P6, P18 | Typed indexer arguments in XAML | 4.3 |
| 3X4 task dependency gates | Change dependencies | none | prerequisites |

The round-4 delta check of 2026-12-01 for this change:

| Item | Decisions | Requirements | Tasks |
| --- | --- | --- | --- |
| 4P1 argument converter invoked with absent context | P18, Change dependencies | Typed indexer arguments in XAML | 4.3 |
| 4P2 empty typed values print with one escaped space | P3, P4, P18 | Typed indexer arguments; Printing round trip; Property paths on save | 1.3, 1.5, 4.4 |
| 4P3 silent receiver replacement and stable reads | P13 | Observed result matches evaluation | 3.2, 3.4 |
| 4P4 `()` and `( )` keep the inner name (Owner decision 8) | P3, P4 | Type-qualified segments; Printing round trip | 1.3, 1.4, 1.5 |
| 4P5 empty type prefix inside indexers follows Avalonia and MAUI | P3, P4, P6 | Typed indexer arguments; Printing round trip | 1.3, 1.5, 1.7 |
| 4P6 one argument scope per schema context, shared by all path types | P18 | Typed indexer arguments in XAML; Property paths on save | 4.2, 4.4 |
| 4P7 attributions for P10, P13 and save re-escaping | Context, P10, P13, P18 | Property paths on save | none |
