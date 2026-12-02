## Purpose

Defines property paths in `moonrockz/dependency-object/path`: a model and the WPF PropertyPath
syntax for naming a value reached from a source through dependency properties, type-qualified
members, registered plain properties and indexers, with evaluation and change observation.

## ADDED Requirements

### Requirement: Property name segments

The parser SHALL read a path as segments separated by `.`, where a segment is a property name, a
type-qualified member or an indexer. White space between segments and around a name SHALL be
ignored. A single leading `.` SHALL be allowed. The empty path, a path of white space and `.` SHALL
name the source itself. An indexer SHALL follow a segment with or without a `.` before it.

#### Scenario: Dotted names
- **WHEN** `Child.Width` is parsed
- **THEN** the path has the property segments `Child` and `Width`

#### Scenario: White space and leading dot
- **WHEN** ` .Child . Width ` is parsed
- **THEN** the path is equal to the path parsed from `Child.Width`

#### Scenario: Source path
- **WHEN** `.` and the empty text are parsed
- **THEN** both give the source path, which has no segments

#### Scenario: Indexer with and without a dot
- **WHEN** `Items[0]` and `Items.[0]` are parsed
- **THEN** both give the property segment `Items` followed by an indexer segment with the argument `0`

### Requirement: Type-qualified segments

A segment in parentheses SHALL name a member by owner type, as `(Owner.Member)` or
`(prefix:Owner.Member)`, split at the last `.`. The parser SHALL resolve the owner, then the member
along the owner's base chain: a dependency property, attached or not, first, then a plain property of
an owner-type registration, nearest first. A parenthesized name without a `.` SHALL be the unqualified
name between the parentheses verbatim, even when empty or white space, as in WPF.

#### Scenario: Parenthesized simple name
- **WHEN** `(Width)` is parsed
- **THEN** the path is equal to the path parsed from `Width`

#### Scenario: Spaces inside parentheses are kept
- **WHEN** `( Width )` is parsed
- **THEN** the path has one property segment named ` Width `, with its spaces, and is not equal to the path parsed from `Width`

#### Scenario: Attached property with a prefix
- **WHEN** `(local:Grid.Row)` is parsed with a resolver that maps prefix `local` and name `Grid` to the owner type `Grid`, which registers the attached property `Row`
- **THEN** the path has one type-qualified segment for the dependency property `Row` of `Grid`

#### Scenario: Qualified segment after a dot
- **WHEN** `Background.(SolidColorBrush.Color)` is parsed and `SolidColorBrush` registers the dependency property `Color`
- **THEN** the path has the property segment `Background` and a type-qualified segment for `Color` of `SolidColorBrush`

#### Scenario: Qualified plain property
- **WHEN** `(Shape.Label)` is parsed, `Shape` has no dependency property `Label`, and the owner type `Shape` registers the plain property `Label`
- **THEN** the path has one type-qualified segment for the plain property `Label` declared by `Shape`

#### Scenario: Plain property of a base owner
- **WHEN** `(Ellipse.Label)` is parsed, the owner type `Ellipse` derives from `Shape`, and only `Shape` registers the plain property `Label`
- **THEN** the segment's member is the plain property `Label` declared by `Shape`, and the path equals the path parsed from `(Shape.Label)`

#### Scenario: Name added to another owner
- **WHEN** `(Control.FontSize)` is parsed and `FontSize` of `TextElement` was added to the owner type `Control` with `add_owner`
- **THEN** the segment's member is the dependency property `FontSize` whose declaring owner is `TextElement`, the same identity as in `(TextElement.FontSize)`

#### Scenario: Unresolved owner type
- **WHEN** `(Dock.Side)` is parsed and the resolver does not know `Dock`
- **THEN** parsing fails with a diagnostic that names `Dock` and covers the UTF-16 range of `Dock.Side`, and does not panic

#### Scenario: Unknown property of a resolved owner
- **WHEN** `(Grid.Span)` is parsed and neither `Grid` nor its base types have a dependency property or a registered plain property named `Span`
- **THEN** parsing fails with an unknown property diagnostic that names `Grid.Span` and covers its range

#### Scenario: Unknown prefix
- **WHEN** `(ui:Grid.Row)` is parsed and the resolver does not know the prefix `ui`
- **THEN** parsing fails with a diagnostic that names the prefix `ui` and covers `ui:Grid`

#### Scenario: Empty parenthesized name
- **WHEN** `()` and `( )` are parsed
- **THEN** the first path has one property segment with the empty name and the second one property segment named ` `, and neither is a diagnostic

### Requirement: Path identity and spelling

A path SHALL keep its registry id, each qualified segment's resolved member and each typed argument's
argument type and retained text apart from the prefixes and names as written. Equality SHALL compare
registry ids, names, members (with their declaring owners), argument-type identities and retained
texts, and SHALL ignore spellings and source ranges. An argument-type identity SHALL be its scope and
its name in that scope.

#### Scenario: Different prefixes for one owner
- **WHEN** `(local:Grid.Row)` and `(ui:Grid.Row)` are parsed with a resolver that maps both prefixes and `Grid` to the owner type `Grid`
- **THEN** the two paths are equal

#### Scenario: Different owners for one property
- **WHEN** `(Control.FontSize)` and `(TextElement.FontSize)` are parsed and `Control` was added as an owner of `FontSize`
- **THEN** the two paths are equal, as WPF's `NormalizePath` keeps only the resolved property

#### Scenario: Argument types from one scope
- **WHEN** `Items[(a:Int32)1]` and `Items[(b:Int32)1]` are parsed with resolvers that share one `ArgumentScope` and map both names to its `Int32`
- **THEN** the two paths are equal

#### Scenario: Argument-type identity collision
- **WHEN** `Items[(sys:Int32)1]` is parsed twice with two resolvers that each create their own `ArgumentScope` and name an argument type `Int32`
- **THEN** the two paths are not equal, and each path's indexer argument holds the value its own converter produced

### Requirement: Indexer segments

An indexer SHALL hold one or more `,`-separated arguments between `[` and `]`, any of which MAY be
empty. Leading unescaped white space of an argument SHALL be skipped; escaped white space SHALL be
kept. When an argument's last character is unescaped white space, its whole trailing white-space run,
escaped white space included, SHALL be trimmed. `[]` with nothing between the brackets SHALL be an
empty indexer diagnostic. Only `.`, `[`, white space or the end SHALL follow an indexer.

#### Scenario: Multiple arguments
- **WHEN** `ColorGrid[20, 30].Result` is parsed
- **THEN** the path has the property `ColorGrid`, an indexer with the arguments `20` and `30`, and the property `Result`

#### Scenario: Empty indexer
- **WHEN** `Items[]` is parsed
- **THEN** parsing fails with a diagnostic for an indexer without arguments that covers the brackets

#### Scenario: White space only between the brackets
- **WHEN** `Items[ ]` is parsed
- **THEN** the indexer has one empty argument, as in WPF

#### Scenario: Trailing white-space run
- **WHEN** `Lookup[key^  ]` is parsed
- **THEN** the indexer has one argument `key`, because the final unescaped space trims the escaped space before it

#### Scenario: Parenthesis inside an argument
- **WHEN** `Lookup[foo)]` is parsed
- **THEN** the indexer has one argument `foo)`

#### Scenario: Text after an indexer
- **WHEN** `Items[0]Name` is parsed
- **THEN** parsing fails with a path syntax diagnostic at `N`

### Requirement: Nested brackets in indexer arguments

As WPF `PathParser` does, an unescaped `[` at the indexer's own level SHALL open one nested pair. Up
to the `]` that closes that pair, every character other than the `^` escape and `]`, including `[`,
`,` and white space, SHALL be part of the argument, and further `[` characters SHALL not be counted.

#### Scenario: Nested pair
- **WHEN** `[a[1],b]` is parsed
- **THEN** the indexer has the arguments `a[1]` and `b`

#### Scenario: Comma inside a nested pair
- **WHEN** `Cells[f[1,2]]` is parsed
- **THEN** the indexer has one argument `f[1,2]`

#### Scenario: Second opening bracket is not counted
- **WHEN** `X[a[[1]],b]` is parsed
- **THEN** the indexer ends after the single argument `a[[1]`, and parsing fails with a path syntax diagnostic at the `,` that follows it

### Requirement: Indexer escapes

Inside an indexer, `^` SHALL escape the next character, so that `,`, `[`, `]`, `(`, `)`, `^` and
white space can be part of an argument. An escaped character SHALL never end an argument, start a
type or change the bracket level. Escaped white space SHALL be kept unless the trailing-run rule of
indexer segments or the two-sided trim of a typed value removes it.

#### Scenario: Escaped comma and bracket
- **WHEN** `Lookup[a^,b^]]` is parsed
- **THEN** the indexer has one argument `a,b]`

#### Scenario: Escaped white space
- **WHEN** `Lookup[^ key^ ]` is parsed
- **THEN** the indexer has one argument ` key ` with its spaces, because the last character is escaped

#### Scenario: Escape at the end
- **WHEN** `Lookup[key^` is parsed
- **THEN** parsing fails with the unclosed indexer diagnostic

### Requirement: Typed indexer arguments

Only an unescaped `(` starting an argument SHALL open a type, ended by the first unescaped `)`.
`(Type)value` with nonempty `value` SHALL be typed when `Type` resolves, `value` trimmed at both ends
(escaped white space included) and converted; else the text `(Type)value`. Resolver and conversion
failures SHALL be diagnostics. A nonnumeric `(Name)` alone stays literal. `()` SHALL stay in single
literal arguments Avalonia and MAUI both accept verbatim; otherwise the argument is WPF's value text.

#### Scenario: Typed argument
- **WHEN** `Items[(sys:Int32)42]` is parsed with a resolver that maps `sys:Int32` to an integer argument type
- **THEN** the indexer has one argument typed with that integer argument type, the text `42` and the integer value 42

#### Scenario: Typed and untyped arguments
- **WHEN** `[(sys:Int32)1, key]` is parsed
- **THEN** the first argument is typed with the value 1 and the second is the text `key`

#### Scenario: Typed value with escaped spaces
- **WHEN** `Lookup[(sys:String)^ key^ ]` is parsed with a resolver that maps `sys:String` to a string argument type
- **THEN** the argument is typed with the retained text `key`, and its converter receives `key`, because the value text is trimmed at both ends before conversion, as WPF trims it

#### Scenario: Type prefix ends at the first closing parenthesis
- **WHEN** `Lookup[(sys:String)a)b]` is parsed with a resolver that maps `sys:String` to a string argument type
- **THEN** the type prefix is `sys:String`, and the argument is typed with the retained text `a)b`

#### Scenario: Conversion failure
- **WHEN** `Items[(sys:Int32)forty]` is parsed
- **THEN** parsing fails with an argument conversion diagnostic that names `sys:Int32` and the text `forty` and covers the argument

#### Scenario: Argument type not found
- **WHEN** `Items[(Kind)x]` is parsed and the resolver reports `Kind` as not found
- **THEN** the indexer has one untyped argument with the text `(Kind)x`

#### Scenario: Resolver error
- **WHEN** `Items[(ui:Kind)x]` is parsed and the resolver reports an error for the prefix `ui`
- **THEN** parsing fails with the resolver's diagnostic code and message and a range that covers `ui:Kind`

#### Scenario: Parenthesized name without a value
- **WHEN** `Items[(key)]` is parsed
- **THEN** the indexer has one untyped argument with the text `(key)`, and the resolver is not asked for a type

#### Scenario: Empty parentheses
- **WHEN** `Items[()]` and `Items[()x]` are parsed
- **THEN** the first indexer has the untyped argument `()` and the second the untyped argument `()x`, as Avalonia and MAUI read them, and the resolver is not asked for a type

#### Scenario: Empty parentheses before white space
- **WHEN** `Items[() x]` is parsed
- **THEN** the indexer has the untyped argument ` x`, WPF's value text, because Avalonia rejects the argument and MAUI keeps `() x`, and the resolver is not asked for a type

#### Scenario: Empty typed value
- **WHEN** `Lookup[(sys:String)^ ]` is parsed with a resolver that maps `sys:String` to a string argument type
- **THEN** the argument is typed with the empty retained text, and its converter receives the empty text, because the escaped space makes the value text nonempty and the two-sided trim removes it

### Requirement: Syntax diagnostics

The parser SHALL report a malformed path as one diagnostic with a message and a UTF-16 range, and
SHALL never panic or raise anything else. Unclosed and unmatched brackets or parentheses, `]`
outside an indexer, empty segments and a trailing `.` SHALL be diagnostics.

#### Scenario: Unclosed indexer
- **WHEN** `Items[0` is parsed
- **THEN** parsing fails with a diagnostic that reports the unclosed indexer and the UTF-16 range from the `[` to the end of the text

#### Scenario: Unmatched parenthesis
- **WHEN** `(Grid.Row` is parsed
- **THEN** parsing fails with an unmatched parenthesis diagnostic that covers `(Grid.Row`

#### Scenario: Stray bracket
- **WHEN** `Items]` is parsed
- **THEN** parsing fails with a path syntax diagnostic at the `]`

#### Scenario: Empty segment
- **WHEN** `Child..Width` and `Child.` are parsed
- **THEN** each fails with an empty segment diagnostic at the position of the missing name

#### Scenario: Non-BMP text
- **WHEN** `😀[0` is parsed
- **THEN** the diagnostic range starts at UTF-16 offset 2

### Requirement: Unsupported WPF and Avalonia syntax

The parser SHALL reject syntax this package does not support with a diagnostic that names it: the
WPF current-item separator `/`, a segment that starts with `#`, path parameters `(n)` in a segment or
an indexer argument, and `(` or `)` in an owner or argument type name (generic types), checked
before the prefix is split off.

#### Scenario: Current item
- **WHEN** `Items/Name` is parsed
- **THEN** parsing fails with a diagnostic that names the unsupported `/` and covers it

#### Scenario: Path parameter
- **WHEN** `(0).Name` or `Items[(0)]` is parsed
- **THEN** parsing fails with a diagnostic that names unsupported path parameters

#### Scenario: Segment starting with a number sign
- **WHEN** `#view.Name` is parsed
- **THEN** parsing fails with a diagnostic that names the unsupported `#` at the start of a segment

#### Scenario: Generic owner type
- **WHEN** `(local:Box(x:Int32).Value)` is parsed
- **THEN** parsing fails with a diagnostic that names unsupported generic types, and the resolver is not asked for the owner

#### Scenario: Generic argument type
- **WHEN** `Items[(x:List(x:Int32))a]` is parsed
- **THEN** parsing fails with a diagnostic that names unsupported generic types, and the resolver is not asked for the argument type

### Requirement: Printing round trip

Printing SHALL give text that parses, with a resolver for the same names, to an equal path. `print`
SHALL keep spellings; `print_with` SHALL take owner and argument type texts from a namer. Printing
SHALL escape indexer characters the parser would interpret, edge white space included, print a sole
empty argument as `[ ]` and an empty typed value with one escaped space after the type prefix. A
plain segment SHALL be bare unless only parentheses keep it the same segment.

#### Scenario: Escaped argument printed
- **WHEN** the path parsed from `Lookup[a^,b]` is printed
- **THEN** the text is `Lookup[a^,b]` and parses to an equal path

#### Scenario: Escaped trailing space printed
- **WHEN** the path parsed from `Lookup[^ key^ ]` is printed
- **THEN** the text is `Lookup[^ key^ ]` and parses to an equal path

#### Scenario: Canonical form
- **WHEN** the paths parsed from ` .Child . Width ` and `(Child).Width` are printed
- **THEN** each text is `Child.Width`

#### Scenario: Parenthesized name with spaces printed
- **WHEN** the path parsed from `( Child ).Width` is printed
- **THEN** the text is `( Child ).Width`, and parsing it gives an equal path

#### Scenario: Parentheses inside a plain name
- **WHEN** the path parsed from `A(B.C)` is printed
- **THEN** the text is `A(B.C)`, not `(A(B.C))`, and parsing it gives one property name segment `A(B.C)`

#### Scenario: Empty arguments printed
- **WHEN** the paths parsed from `Items[ ]`, `Items[()]` and `Items[,]` are printed
- **THEN** the texts are `Items[ ]`, `Items[^(^)]` and `Items[,]`, and each parses to an equal path

#### Scenario: Empty typed value printed
- **WHEN** the path parsed from `Lookup[(sys:String)^ ]` is printed
- **THEN** the text is `Lookup[(sys:String)^ ]`, not `Lookup[(sys:String)]`, and parsing it gives an equal path with a typed argument

#### Scenario: Empty parenthesized names printed
- **WHEN** the paths parsed from `()` and `( ).Width` are printed
- **THEN** the texts are `()` and `( ).Width`, and each parses to an equal path

#### Scenario: Typed argument with escaped spaces printed
- **WHEN** the path parsed from `Lookup[(sys:String)^ key^ ]` is printed
- **THEN** the text is `Lookup[(sys:String)key]`, and parsing it gives an equal path

#### Scenario: Source path printed
- **WHEN** the source path is printed
- **THEN** the text is `.`

#### Scenario: Parenthesized name with brackets
- **WHEN** the path parsed from `(A[B])` is printed
- **THEN** the text is `(A[B])`, and parsing it gives one property name segment `A[B]`, not an indexer

#### Scenario: Printing with a namer
- **WHEN** the path parsed from `(local:Grid.Row)` is printed with a namer that gives `ui:Grid` for the owner type `Grid`
- **THEN** the text is `(ui:Grid.Row)`

#### Scenario: Printing an added owner with a namer
- **WHEN** the path parsed from `(Control.FontSize)` is printed with `print` and with a namer that gives `TextElement` for the owner type `TextElement`
- **THEN** `print` gives `(Control.FontSize)` and `print_with` gives `(TextElement.FontSize)`, and both parse to an equal path

### Requirement: Registry of a path

`parse` SHALL use the registry passed to it, the default unless one is passed, record its id in the
path, and fail when the resolver returns an owner type from another registry. `get`, `set` and
`observe` SHALL fail when the registry passed to them, or a dependency object they reach, belongs to
another registry than the path's.

#### Scenario: Owner from another registry
- **WHEN** two registries each register an owner type `Grid` with an attached property `Row`, and `(Grid.Row)` is parsed with the first registry and a resolver that returns the second registry's `Grid`
- **THEN** parsing fails with an owner-from-another-registry diagnostic that names `Grid` and covers `Grid.Row`

#### Scenario: Evaluation with another registry
- **WHEN** `Child.Width` is parsed with a test registry and evaluated with the default registry
- **THEN** the result is a failure that names the registry mismatch, and no getter runs

### Requirement: Registered value types

A MoonBit type SHALL be steppable only when registered by its `ValueKey[T]` in a `PropertyRegistry`,
the default registry unless one is passed. A registration SHALL declare instance plain properties
with their equality and at most one default indexer, each with a getter, an optional setter and an
optional change source. It MAY name the dependency object a value embeds and which values are
absent. A duplicate name or second indexer SHALL fail.

#### Scenario: Registration in a test registry
- **WHEN** `Point` with the plain property `X` is registered in a test `PropertyRegistry`, and `Origin.X` is parsed and evaluated with the default registry
- **THEN** the result is a failure that names the segment `X`, and parsing and evaluating with the test registry returns the value of `X`

#### Scenario: Embedded dependency object
- **WHEN** a `Button` type embeds a dependency object, its registration names that object, and `Content.Width` is evaluated where `Content` holds a `Button` value
- **THEN** `Width` is read from the `Button`'s dependency object

#### Scenario: Plain property of a value type
- **WHEN** a value type `Point` registers the plain property `X`, a `Shape` dependency object has `Origin` holding a `Point` with `X` = 3, and `Origin.X` is evaluated on the shape
- **THEN** the result is 3

#### Scenario: Duplicate registration
- **WHEN** `Point` registers the plain property `X` twice
- **THEN** the second registration fails with an error that names `Point.X`

#### Scenario: Second indexer
- **WHEN** `Row` registers a second indexer
- **THEN** the registration fails with an error that names `Row`, because a type has one default indexer

### Requirement: Owner-type registrations

An owner-type registration SHALL be keyed by `OwnerType` and SHALL supply the receiver its plain
members run on: the `DependencyObject`, or a projection from it to a receiver type, typically through
`host()`. A derived owner type with its own receiver type SHALL supply a base view to the receiver
type of each base owner type that registers plain members.

#### Scenario: Accessor through the host
- **WHEN** the owner type `Shape` registers the plain property `Label` with a projection that unwraps `host()` as a `Shape` value, and `Label` is evaluated on a `Shape` object whose `Label` is "s"
- **THEN** the result is "s"

#### Scenario: Derived receiver through a base view
- **WHEN** the owner type `Ellipse` derives from `Shape`, hosts `Ellipse` values, and registers a base view from `Ellipse` to `Shape`, and `Label` is evaluated on an `Ellipse` object whose `Label` is "e"
- **THEN** the result is "e", read by `Shape`'s getter through the base view

#### Scenario: Missing base view
- **WHEN** `Ellipse` hosts `Ellipse` values and registers no base view to `Shape`, and `Label` is evaluated on an `Ellipse` object
- **THEN** the result is a failure that names `Ellipse`, `Shape` and the member `Label`

#### Scenario: Released host
- **WHEN** `Label` is evaluated on a `Shape` object after `release_host`
- **THEN** the result is a failure that names the segment `Label` and the missing host

### Requirement: Registered indexers

A default indexer SHALL register one `ValueKey[V]` shared by its getter result, its equality and its
setter input, its parameter count, the argument types each parameter accepts, and how text arguments
convert. A different argument count, an argument type the parameter does not accept, or a failed text
conversion SHALL be a failure that names the argument, before the indexer's getter or setter runs.

#### Scenario: Indexer of a value type
- **WHEN** a value type `Row` registers a one-parameter indexer that converts its text argument to a column index, and `Cells[2]` is evaluated on an object whose `Cells` holds a `Row`
- **THEN** the result is the value that the indexer getter returns for the column index 2

#### Scenario: Wrong argument count
- **WHEN** `Cells[2, 3]` is evaluated with that one-parameter indexer
- **THEN** the result is a failure that names the indexer and the argument count, and the getter does not run

#### Scenario: Argument type not accepted
- **WHEN** `Cells[(sys:String)2]` is evaluated and the indexer's parameter does not accept the string argument type
- **THEN** the result is a failure that names the argument, and the getter does not run

### Requirement: Indexer resolution order

When both a wrapper and its owner type register a default indexer, the receiver's own type's indexer
SHALL win (nearest first): an indexer segment SHALL use the indexer of the value-type registration of
the value it is applied to, else the indexer of the nearest owner-type registration along the
embedded dependency object's owner chain.

#### Scenario: Wrapper indexer before owner indexer
- **WHEN** a `Button` value type that embeds a dependency object registers a default indexer, the owner type of that object also registers one, and `Content[0]` is evaluated where `Content` holds a `Button`
- **THEN** the result comes from the `Button` value type's indexer, and the owner type's indexer getter does not run

#### Scenario: Nearest owner indexer
- **WHEN** the owner types `Shape` and `Ellipse`, which derives from `Shape`, both register a default indexer, and `[0]` is evaluated on an `Ellipse` object with no value-type indexer
- **THEN** the result comes from `Ellipse`'s indexer

### Requirement: Segment resolution

A property name segment SHALL resolve against the value it is applied to: on a dependency object,
first a dependency property found by name on its owner type and base types, then a plain property of
the value's type registration, then a plain property of an owner-type registration along the owner
chain, nearest first; on another registered type, its plain property. A value with no embedded
dependency object SHALL keep its plain properties.

#### Scenario: Dependency property chain
- **WHEN** `Child.Width` is evaluated on a `Border` whose `Child` is a `Panel` with `Width` = 10
- **THEN** the result is 10

#### Scenario: Dependency property before plain property
- **WHEN** an owner type has a dependency property `Tag` and also registers a plain property `Tag`, and `Tag` is evaluated
- **THEN** the result is the dependency property's value

#### Scenario: Plain property of a base owner type
- **WHEN** `Label` is evaluated on an `Ellipse` object, `Ellipse` derives from `Shape`, and only `Shape` registers the plain property `Label`
- **THEN** the result is the `Ellipse`'s `Label`, read through `Shape`'s registration

#### Scenario: Plain property without an embedded object
- **WHEN** a `Label` value whose registration gives no embedded dependency object for it has the plain property `Text` = "a", and `Caption.Text` is evaluated where `Caption` holds that value
- **THEN** the result is "a"

### Requirement: Qualified segment resolution

A qualified dependency segment SHALL read its property from any dependency object of the path's
registry. A qualified plain segment SHALL apply only to a receiver whose owner type is the member's
declaring owner or derives from it, reached through the declaring owner's accessor and base views.
Another receiver, another registry, a missing base view or an unset host SHALL be a segment failure.

#### Scenario: Attached property
- **WHEN** `(Grid.Row)` is evaluated on a `Button` that has `Grid.Row` = 2
- **THEN** the result is 2

#### Scenario: Non-attached property of an unrelated type
- **WHEN** `(Panel.Width)` is evaluated on a `Button`, which does not derive from `Panel` and has no local `Width`
- **THEN** the result is the default value of `Panel.Width`

#### Scenario: Qualified plain property on a compatible receiver
- **WHEN** `(Shape.Label)` is evaluated on an `Ellipse` whose owner type derives from `Shape`, which registers a base view to `Shape`, and whose `Label` is "e"
- **THEN** the result is "e"

#### Scenario: Qualified plain property on an incompatible receiver
- **WHEN** `(Shape.Label)` is evaluated on a `Button`, which does not derive from `Shape`
- **THEN** the result is a failure that names the segment `(Shape.Label)` and the type `Button`

#### Scenario: Property from another registry
- **WHEN** two registries each register an owner type `Grid` with an attached property `Row`, the path `(Grid.Row)` is parsed with the first registry, and it is evaluated with the first registry on a `Button` of the second registry
- **THEN** the result is a failure that names the registry mismatch, and no value is read

### Requirement: Evaluation without raising

Evaluating a path on a source SHALL return the value at the end of the path, `Absent`, or a failure,
and SHALL not raise. A failure SHALL name the first segment that did not resolve, its index and range
in the path, and the reason: no such member on the named type, a value that cannot be stepped into,
an absent value, a registry mismatch, or a getter or indexer that raised.

#### Scenario: Unresolved segment
- **WHEN** `Child.Height` is evaluated on a `Border` whose `Child` is a `Panel` that has no `Height` property
- **THEN** the result is a failure that names the segment `Height`, its index 1 and the type `Panel`

#### Scenario: Unregistered value type
- **WHEN** `Origin.X` is evaluated and the type of `Origin`'s value is not registered
- **THEN** the result is a failure that names the segment `X` and a value that cannot be stepped into

#### Scenario: Source path
- **WHEN** `.` is evaluated on a source
- **THEN** the result is the source itself

### Requirement: Absent values

A source, or a dependency property, plain property or indexer read, whose value its type's
registration declares absent SHALL give `Absent` when nothing follows it. Traversing past an absent
value SHALL be a failure that names the next segment and an absent value. A segment that needs a
dependency object on a value without one SHALL be a failure that names that segment.

#### Scenario: Absent last value
- **WHEN** `Child` is evaluated on a `Border` whose `Child` holds a value that its type's registration declares absent
- **THEN** the result is `Absent`

#### Scenario: Traversing past an absent value
- **WHEN** `Child.Width` is evaluated on that `Border`
- **THEN** the result is a failure that names the segment `Width`, its index 1 and an absent value

#### Scenario: Absent source
- **WHEN** `.` and `Width` are evaluated on a source value that its type's registration declares absent
- **THEN** `.` gives `Absent`, and `Width` gives a failure at segment 0 that names an absent value, checked before segment 0 is read

#### Scenario: Value without a dependency object
- **WHEN** `Caption.Width` is evaluated where `Caption` holds a `Label` value with no embedded dependency object and no plain property `Width`
- **THEN** the result is a failure that names the segment `Width` and an absent dependency object

### Requirement: Setting through a path

Setting a value through a path SHALL evaluate every segment but the last and write the last segment:
a dependency property with the local value, a plain property or the indexer with its setter.
Setting the source path SHALL fail.

#### Scenario: Set through a path
- **WHEN** `Child.Width` is set to 20 on a `Border` whose `Child` is a `Panel`
- **THEN** `get_value(Width)` on the `Panel` returns 20

#### Scenario: Set the source path
- **WHEN** `.` is set on a source
- **THEN** setting fails with an error that the source path has no segment to set

### Requirement: Failed sets

Before it calls the last segment's getter or setter, `set` SHALL resolve the receiver and check the
registry, writability, the value's key (the indexer's `ValueKey[V]` for an indexer) and indexer
arguments. These failures and validation failures SHALL raise an error that names the segment and
change nothing; registered setters SHALL raise before they mutate. A change-notification failure
SHALL propagate after the commit, keeping the new value.

#### Scenario: Unresolved receiver
- **WHEN** `Child.Width` is set on a `Border` whose `Child` holds an absent value
- **THEN** setting fails with an error that names the segment `Width`, and no value changes

#### Scenario: Rejected value
- **WHEN** `Child.Width` is set to -1 and `Width`'s validation callback rejects negative values
- **THEN** setting fails with an error that names the segment `Width`, and `Width` keeps its value

#### Scenario: Wrong value type
- **WHEN** `Child.Width` is set to a string value
- **THEN** setting fails with an error that names the segment `Width` and the expected value type, and no setter or `set_value` is called

#### Scenario: Wrong value type for an indexer
- **WHEN** `Cells[2]` is set to a string value and the indexer's value key is an integer key
- **THEN** setting fails with an error that names the indexer and the expected value type, and neither the indexer's getter nor its setter runs

#### Scenario: Notification failure after the commit
- **WHEN** `Child.Width` is set to 20 and a change handler on the `Panel`'s `Width` raises
- **THEN** setting raises the handler's error, and `Width` of the `Panel` is 20

### Requirement: Read-only segments

Setting SHALL fail with an error that names the segment when the last segment is a plain property or
indexer without a setter, or a dependency property registered with `register_read_only`. Setting
through a path with a `DependencyPropertyKey[T]` SHALL write the last segment when it is that key's
property, and SHALL fail otherwise.

#### Scenario: Read-only dependency property without its key
- **WHEN** `Child.ActualWidth` is set and `ActualWidth` is registered with `register_read_only`
- **THEN** setting fails with an error that names the read-only segment `ActualWidth`

#### Scenario: Read-only dependency property with its key
- **WHEN** `Child.ActualWidth` is set to 5 with the `DependencyPropertyKey` that `register_read_only` returned
- **THEN** `ActualWidth` of the `Panel` is 5

#### Scenario: Key of another property
- **WHEN** `Child.ActualWidth` is set with the key of `ActualHeight`
- **THEN** setting fails with an error that names the segment `ActualWidth` and the key's property `ActualHeight`

#### Scenario: Plain property without a setter
- **WHEN** `Origin.X` is set and `X` of `Point` has no setter
- **THEN** setting fails with an error that names the read-only segment `X`

### Requirement: Change observation

Observing SHALL subscribe, up to and including the first resolved member whose read failed or was
absent, to object change handlers filtered by the segment's `PropertyInfo` and to change sources,
which return an unsubscribe function. It SHALL commit before the initial delivery, run every delivery
inside `guard_nesting`, and dispose every subscription before an error from the initial callback
propagates.

#### Scenario: Initial result
- **WHEN** `Child.Width` is observed on a `Border` whose `Panel` has `Width` = 10
- **THEN** the callback receives 10 once during observation

#### Scenario: Leaf change
- **WHEN** the `Panel`'s `Width` then changes from 10 to 20
- **THEN** the observer notifies once with 20

#### Scenario: Unrelated property change
- **WHEN** the `Panel`'s `Height` changes
- **THEN** the observer does not notify

#### Scenario: Plain property change source
- **WHEN** `Origin.X` is observed, `X` of `Point` has a change source, and that source reports a change after `X` becomes 4
- **THEN** the observer notifies once with 4

#### Scenario: Change inside the initial callback
- **WHEN** `Child.Width` is observed with `Width` = 10 and the callback sets `Width` to 15 when it receives 10
- **THEN** the observer notifies once more with 15, and a fresh `get` gives 15

#### Scenario: Initial callback raises
- **WHEN** `Child.Width` is observed and the callback raises on the initial result
- **THEN** `observe` raises that error, and no subscription remains on the `Border`, the `Panel` or any change source

#### Scenario: Nesting limit
- **WHEN** the callback of an observed `Child.Width` sets `Width` to a new value on every delivery
- **THEN** the first change raises the nesting-limit error of `guard_nesting` once the shared depth passes `nesting_limit`, and the stack does not overflow

#### Scenario: Indexer recovers
- **WHEN** `Rows[3]` is observed while the `Rows` value holds three entries, so the indexer getter raises, and its change source reports a change after a fourth entry is added
- **THEN** the observer first delivers a failure at the indexer and then notifies once with the fourth entry

### Requirement: Re-targeting

On a notification for segment k, the observer SHALL re-read its receivers from the source before
delivering, compare them by receiver identity, and rebuild from the first changed receiver, else
from segment k, re-reading that member even after a failed read. A subscription SHALL be reused only
while it watches the same receiver identity; others SHALL be removed and their notifications
ignored. The callback result SHALL follow the Observed result matches evaluation requirement.

#### Scenario: Intermediate change
- **WHEN** `Child.Width` is observed, the `Border`'s `Child` is replaced by a `Panel` with `Width` = 30, and then the old `Panel`'s `Width` changes
- **THEN** the observer notifies once with 30 and does not notify for the old `Panel`

#### Scenario: Old child's leaf notifies first
- **WHEN** `Child.Width` is observed on a `Border` whose `Child` is panel A with `Width` = 10, and the change callback of `Child` sets A's `Width` to 50 while `Child` is replaced by panel B with `Width` = 30, so A's `Width` notification reaches the observer before the `Child` notification
- **THEN** the observer delivers 30 once and never 50, and at entry to each callback the delivered result equals a fresh `get`

#### Scenario: Path becomes unresolved
- **WHEN** `Child.Width` is observed and `Child` is set to a value its registration declares absent
- **THEN** the observer notifies once with a failure that names the segment `Width`, and keeps its subscription on the `Border`

#### Scenario: Path resolves again
- **WHEN** `Child` is then set to a `Panel` with `Width` = 7
- **THEN** the observer notifies once with 7

#### Scenario: Equal but distinct receivers
- **WHEN** `Origin.X` is observed on a `Shape` whose plain property `Origin`, with a change source and an equality that compares contents, holds the mutable `Point` p1 with `X` = 1; `Origin` is set to a distinct `Point` p2 with `X` = 1 and its source reports; and then p1's `X` and then p2's `X` change to 9 and their sources report
- **THEN** the observer delivers nothing for the replacement and for p1's change, notifies once with 9 for p2's change, and holds no subscription on p1

### Requirement: Equal results are not notified

The observer SHALL notify only when the new result is not equal to the last result it delivered.
Values with the same value key SHALL compare with the equality of the newly resolved terminal member:
the dependency property's equality, or the plain property's or indexer's registered equality. Values
with different value keys SHALL be unequal. `Absent` SHALL equal `Absent`; failures SHALL compare by
segment index and reason.

#### Scenario: Plain property equality
- **WHEN** `Origin.X` is observed, `X` is registered with an equality that ignores differences below 0.001, and `X` changes from 1.0 to 1.0001
- **THEN** the observer does not notify

#### Scenario: Tolerance does not accumulate
- **WHEN** `X` then changes from 1.0001 to 1.0007 and then to 1.0012
- **THEN** the observer does not notify for 1.0007 and notifies once with 1.0012, because each value is compared with the delivered 1.0

#### Scenario: Equal result
- **WHEN** `Child.Width` is observed and `Child` is replaced by another `Panel` whose `Width` equals the current result
- **THEN** the observer does not notify

#### Scenario: Same failure
- **WHEN** the result is a failure at segment `Width` and an intermediate change gives the same failure
- **THEN** the observer does not notify

### Requirement: Observed result matches evaluation

With stable reads, at entry to each callback the delivered result SHALL equal, by the observer's
equality rule, a fresh evaluation. For a path with no unwatched segment, once every path-affecting
change is reported, receiver replacement included, the last delivered result SHALL equal a fresh
evaluation. A silent replacement, or a notification skipped because a handler raised, can leave the
observer stale until another notification reaches it.

#### Scenario: Random changes
- **WHEN** random sequences of changes to intermediate values, leaf values and indexer collections are applied to an observed, fully watched path whose getters give stable reads, some of them from inside the callback or from change callbacks of intermediate properties, and every change that affects the path is reported
- **THEN** at entry to each callback, and after each reported change has finished, the last delivered result equals a fresh `get`, on wasm, wasm-gc, js and native

#### Scenario: Silent receiver replacement
- **WHEN** `Child.Width` is observed on a `Border` whose dependency property `Child`, with an equality that compares panels by `Width`, holds panel A with `Width` = 10; `Child` is set to the distinct panel B with `Width` = 10, which does not notify; B's `Width` then changes to 40; and A's `Width` then changes to 70
- **THEN** the replacement and B's change deliver nothing, and A's change makes the observer re-read `Child`, re-target to B and deliver 40

#### Scenario: Notification skipped by a raising handler
- **WHEN** `Child.Width` is observed with `Width` = 10, a change handler added to the `Panel` before the observer subscribed raises when `Width` becomes 20, and `Width` is set to 20 and then to 25
- **THEN** the first set raises the handler's error with `Width` = 20 committed and the observer not notified, and the second set notifies the observer once with 25

### Requirement: Unwatched segments

The observer SHALL list the segments it evaluated whose member has no change source, with each
segment's index and its member name, or the `[...]` text for an indexer, and SHALL update the list
when re-targeting. Unwatched segments SHALL still be re-evaluated when an earlier segment changes.

#### Scenario: Segment without a change source
- **WHEN** `Origin.X` is observed and the plain property `X` of `Point` has no change source
- **THEN** the observer lists `X` at index 1 as unwatched, and still notifies when `Origin` changes to a `Point` with a different `X`

#### Scenario: Unwatched qualified and indexer segments
- **WHEN** `(Shape.Label)[2, 3]` is observed on a `Shape` object and neither the plain property `Label` nor the indexer of its value has a change source
- **THEN** the observer lists `Label` at index 0 and `[2, 3]` at index 1 as unwatched

#### Scenario: Fully watched path
- **WHEN** `Child.Width` is observed over dependency properties
- **THEN** the unwatched list is empty

### Requirement: Disposing an observer

Disposing an observer SHALL remove every subscription it holds and stop all later notifications,
including those already queued for the current change. Disposing twice SHALL have no effect.

#### Scenario: Disposed observer
- **WHEN** the observer of `Child.Width` is disposed and `Width` changes
- **THEN** the observer does not notify and holds no subscription on the `Border` or the `Panel`

#### Scenario: Dispose inside the callback
- **WHEN** the callback disposes the observer while handling a change
- **THEN** no further notification is delivered and every subscription is removed

#### Scenario: Dispose twice
- **WHEN** an observer is disposed twice
- **THEN** the second dispose has no effect and does not raise

#### Scenario: Reclaimed after dispose
- **WHEN** an observer of `Child.Width` is disposed and the observer, the `Border` and the `Panel` are dropped, on native and linear wasm
- **THEN** all three are reclaimed

### Requirement: Deep paths

Parsing, printing, evaluation, setting and re-targeting SHALL use loops and explicit state, not
recursion over the number of segments, the nesting of parentheses or the length of an argument.

#### Scenario: Long path
- **WHEN** a path of 100 000 property segments is parsed, printed and evaluated on a chain of 100 000 objects
- **THEN** each operation completes without stack overflow on wasm, wasm-gc, js and native

#### Scenario: Deep parenthesis nesting
- **WHEN** a name wrapped in 100 000 nested parentheses is parsed
- **THEN** parsing completes with a result or a diagnostic and without stack overflow

#### Scenario: Long nested bracket argument
- **WHEN** `X[a[` followed by 100 000 `[` characters and `]]` is parsed
- **THEN** parsing completes and the indexer's one argument holds `a[`, the 100 000 `[` characters and `]`
