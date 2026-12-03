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

A `PropertyPath` is an immutable array of segments and the registry it was parsed with, so evaluation needs
no registry argument (P10). Each segment keeps its resolved identities apart from its spelling, the prefix and names
as written:

- `Property(name)`, resolved against the value it is applied to when evaluated (WPF, MAUI and
  Avalonia all resolve plain names late).
- `Qualified(member, written)`, where `member` is `Dependency(PropertyInfo)` or
  `Registered(OwnerType, name)`, a registered plain property (P9), both resolved at parse time. Each member has a declaring owner:
  `PropertyInfo::owner_type` for a dependency property and the registering owner type for a plain
  property.
- `Indexer(arguments)`, where an argument is `Text(text)` or `Typed(written, type_name, text, value :
  AnyValue)`, `type_name` is the name of the resolved `ArgumentType` (P5) and `text` is the trimmed value
  text that was converted (P3).

Each segment keeps its UTF-16 range in the parsed text for failures; ranges do not take part in
equality. Two paths are equal when the ids of their registries are equal and their segments are equal: names
by text, qualified segments by member identity, typed arguments by the name of their type and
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

`PathResolver` has two functions, both given the prefix (or none) and the name as written. They raise
`PathResolveError`, which is `UnknownPrefix` or `UnknownType`, and the parser makes the diagnostic
with its range from it (WPF `GetTypeFromName` fails on an unknown prefix through
`IXamlTypeResolver`). Without a resolver, `parse` knows no owner type and keeps each argument as text.

- `owner` returns the owner type. The name comes without the white space around it.
- `argument_type` returns an `ArgumentType`, or none when it is not found. The name comes as written, as in
  WPF, which trims the owner and not the type of an argument. An `ArgumentType` has a name, which is its identity, and a converter
  `(String) -> AnyValue raise`. The resolver chooses names that differ for different types: the XAML
  resolver uses the namespace and name of the resolved XAML type (P18), so two prefixes for one type give
  one name. None keeps the argument as text (P6); an error stops parsing.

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
  ` x`. The resolver is not asked (P3). Both accept an argument verbatim when the whole text between the
  brackets has no white space, `,` or `[`. An argument with a `^` follows WPF too, because only WPF has escapes.
- `(Name)` with a nonnumeric name and an empty suffix is the literal text `(Name)`, as WPF does "to
  preserve compatibility" (`:732-738`). `(n)` with an integer `n` is a path parameter and is
  rejected (P7).
- With a nonempty suffix, the argument is converted when its type resolves. A resolver that returns
  none keeps the whole argument as the text `(Type)value`, with the value text before the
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

`parse(text, resolver?, registry?)` raises `PathParseError` with one diagnostic: a code (unclosed
indexer, unmatched parenthesis, path syntax, empty segment, empty indexer, unknown prefix,
unresolved owner, owner from another registry, unknown property, unknown argument type, argument
conversion, unsupported syntax), a message and a UTF-16 range `[start, end)` in the text. The parser
stops at the first error, as WPF's `PathParser` (one error string) and Avalonia's grammar (one
exception with a position) do. It resolves each segment when it has read it, so it can report an unknown owner
before an unclosed bracket after it, where WPF reads the whole text first. It never panics; tests feed it arbitrary strings.

### P9. Value-type and owner-type registration in the `PropertyRegistry` (Owner, details Call)

Owner decision 4 (2026-12-01): one `PropertyRegistry` type with a global default holds owner types,
dependency properties and routed events; path registrations go into the same registry, the default
one unless one is passed. They use the registry extension tables of `add-dependency-object` (its D2):
the path package stores one table under its own `ValueKey[PathTypeTable]` in each registry, as
`add-routed-events` does for routed events. There is no separate path registry.

Corrected on 2026-12-02 after a source check, to the smallest registration that gives what WPF finds by
reflection. There are two kinds, both with `registry?`:

- For a MoonBit type, keyed by `ValueKey[T]`. Its members run on the `T`. It may also name an inner value,
  `(T) -> AnyValue?`: the dependency object that the value embeds, or the value of an optional one. `None`
  means that the value is null there. An inner value that contains itself makes a resolution that never ends, as a getter that loops
  does. There is no limit, and the README says so.
- For an `OwnerType`. Its members run on the `DependencyObject`. A getter that needs the host value reads
  `host()` itself, as any code of the control does, so the path package knows nothing of host types and
  needs no views between them.

`register_value_type(key, inner?)` and `register_object_type(owner)` return a `PathType[T]`, where `T` is the
`DependencyObject` for an owner type, and `add_property` and `add_indexer` add the members. Two calls for one
type give the same table, so that two packages can add members to it, and a second inner value fails. The members of
both are the same:

- plain properties: name, value key, getter `(T) -> V raise`, optional setter `(T, V) -> Unit raise`,
  optional change source;
- at most one default indexer (P19): the same, where getter and setter also take the arguments as a `P`, whose
  `Parameters[P]` is one parameter (`int_parameter`, `string_parameter` or `Parameters::new`) or several
  of them, joined as pairs with `then`. Each parameter has a value key and a conversion from text. An argument
  with a type fits when its converted value has the key of the parameter.

A change source is `(T, () -> Unit raise) -> (() -> Unit)`: it calls the callback when the member
may have changed and returns a function that unsubscribes. Neither function calls the callback itself.
A duplicate name or a second indexer fails with an error that names `Type.Name`.

### P10. Segment resolution and null values (Call)

A path evaluates with the registry it was parsed with. A dependency object of another registry, as the
source or as a value on the way, is a segment failure (registry isolation, `add-dependency-object`).

- A value is stepped into together with its inner value, and that one's inner value, as far as there are
  any. A name resolves first to a dependency property of the dependency object among them, found on its
  owner type and base types (WPF's `ResolvePropertyName` prefers "1. DependencyProperty on the given
  type"), then to a registered plain property: of the value, then of its inner value, where those of a
  dependency object are those of its owner type and base types, nearest first. An indexer resolves in the
  order of the plain properties (P19).
- A qualified dependency segment reads its `PropertyInfo` from any dependency object. This follows WPF's
  dependency-property model, where `DependencyObject.GetValue` takes any dependency property
  (`DependencyObject.cs:156-171`); Avalonia differs for direct properties, which must be registered on the
  receiver type (`AvaloniaPropertyRegistry.cs:263-267`).
- A qualified plain segment applies only to a dependency object whose owner type is the declaring owner or
  derives from it; another receiver is a segment failure, as a CLR `PropertyInfo` from WPF's
  `ResolvePropertyName` fails on an object of an unrelated type.
- An indexer checks its arguments before its getter runs: a different argument count, a typed argument
  that does not fit the parameter, or a text conversion that raises is a segment failure that names the
  argument.

Null values: MoonBit has no universal null, and a nullable property has an optional value type. A last
segment that reads `None` gives this value, as WPF gives null. A step past a value whose inner value is
`None`, for a member that the value itself does not have, is a failure with the reason "null value". A value
of a type that is not registered is a failure with the reason "cannot step into". The package has a ready
registration function for optional values of a registered key, so `Child : Panel?` needs one line.

### P11. `get` never raises (Call)

`path.get(source) -> PathResult`, where `PathResult` is `Value(AnyValue)` or `Failure(PathFailure)`, with
the index and the range of the segment, a `FailureReason` and a message. `PathResult::read(key)` gives the
value as a `T?`. WPF traces a binding path error and uses the
fallback value, Avalonia reports a binding error notification and MAUI ignores the binding; none
throws to the caller. A getter that raises becomes a failure with that error and its message.

### P12. `set` writes the last segment (Call)

`path.set(source, value : AnyValue)` evaluates up to the last segment, then writes a dependency property
with `set_value` through its `PropertyInfo` (WPF's `PropertyPathWorker.SetValue` calls
`DependencyObject.SetValue`), or a plain property or the indexer with its setter. It raises `PathSetError`,
which is `SourcePath` for the path without segments and else `CannotSet` with the `PathFailure`, when that segment is not reached or not resolved, when a plain property or indexer has no
setter, when the value has another key than the member, or when the indexer's arguments do not fit. Nothing
is changed then.

An error of the write itself reaches the caller unchanged: that of `set_value` (a read-only property, a value
of another key, a rejected value, which all name the property, and an error of a change callback, after
which the new value stays, as in WPF) and that of a setter. The path package cannot tell a rejected value from an
error of a callback, because a callback can set another property and get the same error, and nobody needs
it to.

A read-only dependency property cannot be set through a path, as in WPF. Code that has its key sets it on the
object.

### P13. Observation and re-targeting (Call)

`path.observe(source, callback) -> PathObserver raise` evaluates the path and keeps, for each segment, the
receiver it reads from and its subscription:

- a dependency property segment adds an object change handler on that object and ignores calls
  whose `PropertyInfo` is not the segment's property (WPF listens per dependency property;
  Avalonia's property accessor subscribes to the object's property changes); the handler's
  `HandlerToken` is the subscription;
- a plain property or indexer segment subscribes its change source, if any, and keeps the
  unsubscribe function.

Subscriptions are kept for every segment up to and including the first member that resolved but
whose read failed or which the next segment cannot step into, so the producer of a failure can recover: an
indexer that raised because its collection was too short is still watched and re-read when the collection
grows. WPF's `PropertyPathWorker.UpdateSourceValueState` likewise keeps listening at the level that failed.

On a notification from segment k the observer reads the member of segment k again on the receiver that it
has for k, removes its subscriptions after k, evaluates and subscribes the rest, and delivers the result. WPF does
this (`UpdateSourceValueState(k, ...)` replaces the items after k from the raw value of k and then transfers the
value, `PropertyPathWorker.cs:570-641`). Corrected on 2026-12-02: the earlier plan compared all receivers from the source by
identity before each delivery and left out results that equal the last one. WPF does neither.

- When the change callback of `Border.Child` changes the old child's `Width`, the observer hears the old
  child first and delivers its value, and then that of the new child. A run on .NET 10 gave
  `10 -> 50 -> 30` for a binding. `IsPathCurrent` runs only before WPF writes to the source, and only for
  selectors and `ComboBox.Text` (`BindingExpression.cs:2205-2268`). MAUI evaluates from the source each
  time, and Avalonia does as WPF, so they do not agree against it.
- A result that equals the last one is delivered too. A binding sets it on its target property, whose own
  equality decides whether something changed.

The observer installs the subscriptions before it delivers the initial result (Avalonia binding observables
publish the current value on subscription; WPF transfers the value when a binding activates), so a change made
inside the callback is handled as a nested change. If the initial callback raises, the observer disposes
every subscription before the error propagates from `observe`. A later callback error propagates out of
the change that triggered it, as handler errors do in `add-dependency-object`, and the observer stays
subscribed. The evaluation and the delivery run inside `guard_nesting`, so a callback, a getter or a change source that
changes the path's values counts against the shared nesting limit.

A segment is subscribed before it is read, so a getter or a change source that changes the path while the observer evaluates it
is a notification of a segment that is watched already, and the observer handles it at once, to the end of the path. A
counter tells the evaluation that it interrupted that another one has overtaken it. It then stops: it calls no more getters, also
when the change was made in a subscription or its end, and delivers nothing, also no error that came out of the interrupting one through a getter.
`dispose` counts as such an evaluation.

A removed subscription is marked, and its notifications are ignored, because `add-dependency-object`
calls handlers over a copy of the handler list, so a removed handler can still run once.

What this gives: when all members on the path report their changes, getters give the same value when read
twice without a change, and no handler raised, the last delivered result equals a fresh `get` after each change
has finished. A dependency property whose equality calls two objects equal does not report the replacement, as in
WPF, and a handler that raises keeps the handlers after it from running.

Reclamation: an observer and its sources reference each other through handlers until disposed.
Tests verify on native and linear wasm that a disposed observer and its former sources are
reclaimed, as `add-dependency-object` verifies its own cycle shapes.

Registered functions have no release step: they live as long as their registry, as the callbacks of property metadata do. One that
holds an object or a path of an isolated registry makes a cycle with it, which the README says.

### P16. Dispose (Call)

`PathObserver::dispose` disposes every subscription and drops the callback and the path, which holds the registry and the values of
typed arguments; an evaluation that runs at that moment stops (P15); later or queued notifications are ignored; a second call does nothing.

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
  and a path back to text (`ConvertTo` the string type). Its values have the public key `property_path_key`,
  an `ObjectKey[PropertyPath]`, which reads the value back and compares values with path equality (P4). A host
  needs it for a member whose value is a path. The converter passes the
  registry to `@path.parse`, so an owner type from another registry is a load error. The host
  registers the type under its own namespace, as WPF's type lives in the presentation namespace,
  which this module does not own. All path types share one `ObjectKey[PropertyPath]`, so a member of one of
  them takes the path of another.
- Loading: the converter builds a `PathResolver` from the `ServiceContext` of `add-xaml-foundation`
  (its D14). An owner prefix goes through `resolve_prefix` (System.Xaml `IXamlNamespaceResolver`); an
  unknown-prefix error is reported only when a prefix is written, and an unprefixed name with no
  default namespace in scope is an unresolved type. `prefix:Name` goes through `resolve_type`
  (System.Xaml `IXamlTypeResolver`, which WPF's `GetTypeFromName` uses) and `schema_context` to the
  `XamlType`, and the owner type through `XamlType::dependency_owner`
  (`add-xaml-dependency-integration`).
- Typed arguments during load: argument types resolve with the namespace scope of the value. An
  undeclared prefix or an unknown type is a resolver error, as System.Xaml's `XamlContext` and
  `ObjectWriterContext` throw for both. The argument type's name (P5) is the namespace and name of the resolved
  `XamlType`, which does not depend on the prefix or on the namespace alias that the document used
  (`add-xaml-foundation` D11, D17). The path holds that name, not a type value:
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
  (types that only inherit the link are not candidates). A typed argument saves under the name of its type with its
  retained text, an empty retained text as one escaped space (P4). The save schema must have a XAML type of that name.
  The prefix comes from `lookup_prefix` for the type's namespace, which declares the
  namespace in the saved document when it is not declared yet, so a namespace that appears only
  inside path text is declared. WPF's `PropertyPathConverter.ConvertTo` does the same for the
  parameters that `NormalizePath` made from type-qualified segments, through
  `INamespacePrefixLookup`.
- Saving fails with an error naming both registry ids when the path's registry differs from the
  converter's, because path identity includes the registry (P4) and the reloaded path would be
  parsed with the converter's registry.
- A segment or argument that cannot round-trip is a save error naming the member and the owner or
  argument: an owner for which `xaml_type_for_owner` returns none, or an argument type whose name is no
  XAML type of the save schema. `xaml_type_for_owner` gives no generic type, so an owner that only a generic
  type stands for (P5) is the first case. Only a name without type arguments is looked up for an argument.
- Re-escaping on save comes from the Owner's round-trip requirement (P4), not from WPF: WPF's
  `PropertyPathConverter.ConvertTo` appends names and parameter strings as they are
  (`PropertyPathConverter.cs:246-277`), also white space and parentheses that mean nothing. In a comparison
  with `XamlReader.Parse` and `XamlWriter.Save` on 25,000 generated texts, WPF could not read 2,400 of the 11,601
  paths that it saved as the same path. It read each text that this converter saved as the same path, but for
  one with the `()` of P6.

### P19. One default indexer per type (Owner)

Owner decision P8 (2026-12-01): a registered type has at most one indexer, its default indexer, with
one parameter list, in this release. WPF's `PropertyPathWorker` also resolves named indexed members
and chooses among indexer overloads by argument count and type; MAUI chooses among overloads of the
default indexer (`BindingExpression.GetIndexer`, preferring an `int` parameter for an integer-looking
argument); Avalonia's `ReflectionIndexerNode` takes the `Item` indexer, else the first indexed
property, checking the type before each base type (`ReflectionIndexerNode.cs:126-160`). Named
indexers and overload selection are deferred and listed as out of scope in the proposal, and so is the step
into the current item of a collection view, which WPF takes for the first name of a path without `/`.

When both a value and the dependency object inside it have a default indexer, that of the value is used, the
order P10 gives plain properties. The registered indexer declares
its parameters, what they accept and how text converts (P9), so a
mismatch fails before its getter or setter runs. A later change can add indexer registrations with
a name or default status and further parameter lists without changing the path model, because an
indexer segment already keeps each argument's text and typed value.

## Deliberate differences

Each is forced by MoonBit or by an owner decision and is listed in the module README.

1. **Registered plain properties instead of reflection.** WPF, Avalonia and MAUI find CLR properties
   and indexers by reflection. MoonBit has none, so plain members and the indexer are registered
   per type (P9). A qualified plain segment names an owner type, because a MoonBit value has no type
   name: `(sys:String.Length)` on text, which WPF allows, is written `Length` here.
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
6. **`AnyValue` results.** .NET returns `object` and uses `null` for a missing value; MoonBit has no `Any`
   type and no universal null, so results are `AnyValue` read back through `ValueKey[T]`, a null is the `None`
   of an optional value type, and a registration says how to step into an optional value (P9, P10).
7. **Typed arguments compare and print by retained text.** WPF keeps the converted parameter value.
   Erased `AnyValue`s have no general equality, so a typed argument compares by its argument-type
   name and the text it was converted from, and prints and saves that text (P4, P18).
8. **Registry isolation.** WPF has one process-wide set of types and properties. Here a path belongs to
   its registry, `parse` rejects an owner type from another registry, and evaluation rejects a dependency
   object of another registry (P10), following deliberate difference 1 of `add-dependency-object`.

Behavior that follows Avalonia and MAUI over WPF (P3: empty segments, trailing `.` and `[]` are
diagnostics, and an empty type prefix stays in single literal arguments both accept verbatim, such as
`[()]`) is not a difference under the owner rule but is documented next to the list; `[ ]` and
`[() x]` follow WPF. Out of scope, not differences: generic owner and argument types (P5), and the casts `(Type)`
and `((Type)Property)` of Avalonia binding paths.

## Risks / Trade-offs

- [Observers keep sources alive] → `dispose` removes every subscription; the README states the
  ownership rule; tests check that a disposed observer holds no subscription, and on native and
  linear wasm that it is reclaimed (P13).
- [Re-entrant changes during notification] → marked subscriptions, state that is complete before every
  delivery, the initial one included, and the shared nesting guard (P13); tests change the path from inside
  the initial and later callbacks.
- [Reference cycles on reference-counted backends] → an observer and its sources reference each
  other through handlers until disposed; the leak is documented with the dependency-object
  tree-cycle risk.
- [WPF compatibility quirks in typed arguments, trimming and bracket nesting (P3, P6)] → follows WPF
  except where Avalonia and MAUI agree against it (P3); the README shows that a standalone
  resolver's not-found leaves the text untouched, that `Lookup[key^  ]` trims the escaped space,
  that `[(sys:String)^ key^ ]` yields `key`, that `[()]` is the text `()`, that `( Width )` keeps its
  spaces, that `()` is the empty name, and that `X[a[[1]],b]` is a syntax error.
- [Concurrent drafts of `add-dependency-object`, `add-xaml-foundation` and
  `add-xaml-dependency-integration`] → this design uses the names those drafts define
  (`DependencyObject::registry()`, `PropertyInfo::owner_type`, `OwnerType::base_type`, `host()`,
  `guard_nesting`, `SchemaContext::xaml_type_for_owner`); task group 4 adapts to any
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

Item numbers in this document and in the tasks (2P1 to 4P7) are those of the review rounds of 2026-12-01. The source
check of 2026-12-02 before the implementation replaced items 2P5, 2P11, 3P1 and 4P3 (receiver validation, equal
results, unwatched segments, absent results), the base views of 2P1 and the argument scopes of 2P8, 3P2 and 4P6.
