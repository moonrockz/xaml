## Purpose

Defines the object reader, which reads a graph of registered objects into a XAML node stream in the
style of System.Xaml `XamlObjectReader`: which members it writes and in what order, collections and
dictionaries, default values, construction of immutable objects, shared references and cycles, and
its errors.

Scenarios use the default namespace `urn:ui` with the preferred prefix `ui`, the XAML language
namespace with the prefix `x`, and registered types whose members have getters and setters unless a
scenario says otherwise. `Button`'s content property is `Content`, of type `x:Object`; `Tag`, of type
`x:Object`, is not a content property.

## ADDED Requirements

### Requirement: Read an object graph

The object reader SHALL read a root value and the objects reachable from it through registered
getters and enumerators into a balanced node stream: the namespace declarations, then the root
object with its members. It SHALL follow the graph with an explicit work stack, not recursion.

#### Scenario: Simple object
- **WHEN** a `Button` whose `Content` is `"OK"` is read
- **THEN** the node stream is namespace declaration (`""`, `urn:ui`), start object `Button`, start member `Content`, value `"OK"`, end member, end object

#### Scenario: Primitive root
- **WHEN** the Int32 value 5 is read as the root
- **THEN** the node stream is namespace declaration (`x`, the XAML language namespace), start object `x:Int32`, start member `x:_Initialization`, value `"5"`, end member, end object

#### Scenario: Deep graph
- **WHEN** a chain of 100 000 `Border` objects, each the `Child` of the previous one, is read on wasm, wasm-gc, js and native
- **THEN** the reader returns the balanced node stream without stack overflow

### Requirement: Namespace declarations on save

The object reader SHALL declare every namespace the stream uses before the root, in ascending ordinal
prefix order (`XamlObjectReader`: invariant culture; difference 22): `x` for the XAML language
namespace; `""` for the first other one, the root type's if it is one; the preferred prefix; for a
CLR-style namespace without a scope `local`, with one its segments' lowercased initials, `p` if
that is `x` or `xml`, `local` if empty; else `p`. Taken prefixes get a number.

#### Scenario: Prefixes for used namespaces
- **WHEN** a `Panel` in `urn:ui` holds a `Gauge` in `urn:gauges`, which has no preferred prefix, and a `Tag` of `{x:Null}`
- **THEN** the stream declares `""` for `urn:ui`, `p` for `urn:gauges` and `x` for the XAML language namespace, in that order, before start object `Panel`, and declares nothing later

#### Scenario: Root in the XAML language namespace
- **WHEN** an array whose items are a `Button` of `urn:ui` is read as the root
- **THEN** the stream declares `""` for `urn:ui` and `x` for the XAML language namespace, as `XamlObjectReader` does

#### Scenario: Prefix for a CLR-style namespace
- **WHEN** a `Panel` holds a `Dial` registered in `clr-namespace:Company.Controls;assembly=lib` and a `Knob` registered in `clr-namespace:Company.Common;assembly=lib`, neither with a preferred prefix
- **THEN** the stream declares `cc` for the `Company.Controls` URI and `cc1` for the `Company.Common` URI, in ascending prefix order with the other declarations

#### Scenario: Mixed-case prefixes
- **WHEN** a `Panel` in `urn:ui` holds a `Gauge` in `urn:gauges` with the preferred prefix `a` and a `Dial` in `urn:dials` with the preferred prefix `B`
- **THEN** the stream declares `""`, `B` and `a` in that order, the ascending ordinal order

### Requirement: Members written

A member SHALL be eligible for writing when it has a getter and a setter, or a getter and a collection
or dictionary value type. Members without a getter, read-only members of other types, members of the
kinds `Event` and `AttachedEvent`, hidden members and members already given as constructor arguments
SHALL NOT be eligible. "Default values" decides which eligible members are written.

#### Scenario: Read-only and write-only members
- **WHEN** `Panel` has `Count` with a getter only, `Secret` with a setter only and `Width` with both
- **THEN** the node stream of a `Panel` has the member `Width` and neither `Count` nor `Secret`

#### Scenario: Hidden member
- **WHEN** `Panel` registers `Cache` with a getter, a setter and hidden serialization visibility
- **THEN** the node stream has no member `Cache`

### Requirement: Member order

The object reader SHALL order members as System.Xaml `XamlObjectReader` does: `x:FactoryMethod`; members
whose value is a markup extension writable in attribute form; members with text values;
`x:_Initialization`; `x:Arguments`; then the rest; directives, `x:Key` included, first within each
group, then by ordinal name; the content member or `x:_Items` last. For attributable markup extensions,
positional parameters SHALL come first.

#### Scenario: Order of a mixed object
- **WHEN** a `Button` has `Width` 3, `Height` 5, `Tag` null, `Child` holding a `Label` and `Content` (the content property) `"OK"`, and has the name `a` by `x:Name`
- **THEN** the members follow in the order `Tag`, `x:Name`, `Height`, `Width`, `Child`, `Content`

### Requirement: Construction first

The object reader SHALL have the setting `construction_first`, false by default. When it is true, members
SHALL come as the text reader gives attributes and the elements behind them: `x:FactoryMethod`, an `x:Key`
that can be an attribute, the other construction directives, other directives and then the `x:Name` alias
that can be attributes, and the rest in the order of "Member order" and "Member dependencies". An empty text
of the content member SHALL be sorted as any other text.

#### Scenario: Arguments before text
- **WHEN** the `Pen` of "Incomplete descriptor", with the name `a` by `x:Name`, is read with `construction_first`
- **THEN** its members are `x:Arguments`, `x:Name` and `Thickness`

#### Scenario: Text before an attached member
- **WHEN** the `Point` of "Attached member on an object with text" is read with `construction_first`
- **THEN** its members are `x:_Initialization` and then `Grid.Row`

#### Scenario: Key before the construction
- **WHEN** a dictionary with `x:String` keys and the entries `"a"` with the value `" "` and `""` with a `Pen` is read with `construction_first`
- **THEN** the members of the string are `x:Key` and `x:_Initialization`, and those of the `Pen` are `x:Key` and `x:Arguments`

#### Scenario: Empty content with the construction first
- **WHEN** a `Note` whose content property `Text` is `""` and whose `Next` holds a `Label` is read with `construction_first`
- **THEN** its members are `Text` and then `Next`, because only an attribute gives an empty text

### Requirement: Text as implicit content

Atomic text SHALL count as the content member's implicit content, sorted last, only when `x:String` is
assignable to the content member's type, as System.Xaml `XamlObjectReader.IsPropertyContent` does.

#### Scenario: Text in a content member that does not accept strings
- **WHEN** `Gauge`'s content property `Value` has the type `x:Double`, and a `Gauge` with `Value` 2 and `Width` 3 is read
- **THEN** `Value` is sorted with the text-valued members, as `Value`, `Width`, not last as content

### Requirement: Member dependencies

A member SHALL be able to register the members it depends on, as .NET `DependsOnAttribute` does. The
object reader SHALL take the members with dependencies out of the sorted order and put each back after
its prerequisites: behind the leading members that can be attributes when it can be one and all its
prerequisites are among them, else at the end, as `ReorderPropertiesWithDO` does. A cycle SHALL be cut
where the walk returns to a member, without an error.

#### Scenario: Dependent member written later
- **WHEN** `Slider` has `Value` with text value 5 and `Maximum` with text value 10, and `Value` depends on `Maximum`
- **THEN** `Maximum` is written before `Value`

#### Scenario: Dependency cycle
- **WHEN** `Slider` has the text values `Maximum` and `Value`, which depend on each other
- **THEN** reading succeeds with `Value` before `Maximum`, because the walk starts at `Maximum` and comes to `Value` first

#### Scenario: Dependent member after other attributes
- **WHEN** `Order` has the text values `A`, `B`, `C` and `D`, the object value `E`, and `A` depends on `B`
- **THEN** the members follow in the order `B`, `C`, `D`, `A`, `E`

#### Scenario: Prerequisite that is not an attribute
- **WHEN** `A` of that `Order` depends on `E`
- **THEN** the members follow in the order `B`, `C`, `D`, `E`, `A`

#### Scenario: Prerequisite that is not written
- **WHEN** `A` of that `Order` depends on `B`, and `B` is left out because it has its default value
- **THEN** the members follow in the order `C`, `D`, `E`, `A`, because `B` is not among the attributes

### Requirement: Collections and dictionaries

The object reader SHALL write the items of a collection, and the entries of a dictionary, through the
registered enumerator, in enumeration order, under `x:_Items`. A getter-only member SHALL write the
contents of its existing container as a get object, and be left out when it has no items; the
container's identity is outside the round-trip guarantee, and its items take part in reference
tracking. Content wrappers are out of scope for this release.

#### Scenario: Items of a read-only collection
- **WHEN** a `Panel` whose read-only `Children` holds two `Button` objects is read
- **THEN** the stream has start member `Children`, get object, start member `x:_Items`, the two `Button` objects, end member, end object, end member

#### Scenario: Empty read-only collection
- **WHEN** the `Children` of a `Panel` is empty
- **THEN** the stream has no member `Children`

#### Scenario: Container reachable through a getter-only member and another member
- **WHEN** a `Panel`'s getter-only `Children` returns a `ButtonList` holding one `Button`, the `Panel`'s `Tag`, which is registered before `Children`, holds the same `ButtonList`, and the stream has `Children` first
- **THEN** `Tag` holds the `ButtonList` in full with the named `Button`, because it is read first, and `Children` holds a get object with an `x:Reference` to the `Button` and no name for the container

#### Scenario: Collection without an enumerator
- **WHEN** the type of `Children` registers an add operation and no item enumerator
- **THEN** reading fails with an error that names the collection type and states that its items cannot be enumerated

### Requirement: Container elision

The `StartObject` of a writable collection or dictionary member's value SHALL be elided to a get
object, as System.Xaml does, only when the value's runtime type equals the member type, its only member
is a nonempty `x:_Items`, the first item is neither a markup extension nor assignable to the member type,
no name is needed, and the object, created with its zero-parameter constructor, starts with an empty
container of that type (difference 33). Otherwise the start object SHALL be written.

#### Scenario: Writable collection elided
- **WHEN** a `Panel`, whose constructor makes an empty `ButtonList` for the writable `Items`, has in `Items` a `ButtonList` holding two `Button` objects and without a name
- **THEN** the stream has start member `Items`, get object, start member `x:_Items`, the two `Button` objects, end member, end object, end member

#### Scenario: Writable collection that a new object does not have
- **WHEN** the writable `Items` of a new `Panel` is null, or a `ButtonList` that has a `Button`, and the `Items` of a `Panel` is a `ButtonList` holding another `Button`
- **THEN** the stream has start object `ButtonList` under `Items`, and a load gives `Items` with that one `Button`, where the output of `XamlObjectReader` fails to load for null and loads with both otherwise

#### Scenario: Writable collection of an object with arguments
- **WHEN** a `Frame` without a zero-parameter constructor, written with `x:Arguments`, has the same `ButtonList` in the writable `Items`
- **THEN** the stream has start object `ButtonList` under `Items`

#### Scenario: Named collection kept
- **WHEN** a `Panel` has one `ButtonList` in the writable `Items` and in `Tag`, which is registered before `Items`, and the stream has `Items` first
- **THEN** the stream has start member `Items` with an `x:Reference`, not a get object, and `Tag` with a start object `ButtonList` that has the `x:Name` and the items, because it is read first

#### Scenario: Derived runtime type kept
- **WHEN** the value of `Items` is a `SortedButtonList`, which derives from `ButtonList`
- **THEN** the stream has start member `Items` and start object `SortedButtonList`, not a get object

#### Scenario: Markup extension as the first item
- **WHEN** the first item of `Items` is null, written as `x:Null`
- **THEN** the stream has start object `ButtonList` under `Items`, not a get object

#### Scenario: Container as the first item
- **WHEN** the first item of `Items` is a `SortedButtonList`, which derives from `ButtonList`
- **THEN** the stream has start object `ButtonList` under `Items`, because text with a get object is read as `Items` holding the `SortedButtonList` itself (System.Xaml elides it and loses the outer collection, deliberate difference 33)

### Requirement: Dictionary keys on save

Each dictionary item SHALL have the member `x:Key`, sorted as a directive. An explicit non-null key
whose runtime type differs from the dictionary's key type SHALL be an object node; otherwise the key
type's text rules SHALL apply, as System.Xaml `XamlObjectReader` does. The key SHALL be left out only
when its item has an eligible `x:Key` alias whose saved value equals the key and is written or the default
(difference 33). `Resources` in the scenarios has the key type `x:String`.

#### Scenario: Explicit key
- **WHEN** a `Resources` dictionary maps `"accent"` to a `Brush`
- **THEN** the `Brush` item starts with the member `x:Key` holding the text `"accent"`

#### Scenario: Key of another runtime type than the key type
- **WHEN** a dictionary `Lookup` with the key type `x:Object` maps the Int32 5 to a `Brush`
- **THEN** the `Brush` item's `x:Key` holds start object `x:Int32` with `x:_Initialization` `"5"`, not a value node

#### Scenario: Implicit key left out
- **WHEN** the dictionary maps the type value of `Button` to a `Style` whose `x:Key` alias `TargetType` holds that type value
- **THEN** the `Style` item has no `x:Key` member

#### Scenario: Key unequal to the alias value
- **WHEN** the dictionary maps the string `"Button"` to a `Style` whose `TargetType` holds the type value of `Button`
- **THEN** the `Style` item keeps its `x:Key` member with the text `"Button"`

#### Scenario: Alias whose save reader gives another value
- **WHEN** the dictionary maps `"a"` to an `Entry` whose `x:Key` alias `Id` has the getter value `"a"` and a save reader that gives `"b"` or `None`
- **THEN** the `Entry` item keeps its `x:Key` member with the text `"a"`, because a load would not get it from `Id`

#### Scenario: Alias that is not written
- **WHEN** the dictionary maps `"a"` to an `Entry` whose `x:Key` alias `Id` is `"a"` and is hidden or has a should-serialize check that answers false
- **THEN** the `Entry` item has no `Id` and keeps its `x:Key` member with the text `"a"`, and the key is `"a"` after a load, where `XamlObjectReader` writes neither and the key is lost

#### Scenario: Alias with its default value
- **WHEN** the dictionary maps `"a"` to an `Entry` whose `x:Key` alias `Id` has the default `"a"` and that value
- **THEN** the `Entry` item has neither `Id` nor `x:Key`, because the `Id` of a new `Entry` is the key

### Requirement: Lists as arrays

An array value loaded from `x:Array` SHALL be written with its declared item type, even when empty or
holding derived items. A plain list value SHALL use the nearest common base type of its non-null
items when every item fits it, else `x:Object`, as for a null among `x:Int32` items. Save SHALL emit
`Type` as QName text and nonempty items as `Items`, get object, `x:_Items`, as System.Xaml
`XamlObjectReader` does.

#### Scenario: List of strings
- **WHEN** the member `Tag` holds the plain list `"a"`, `"b"`
- **THEN** `Tag` holds start object `x:ArrayExtension` with `Type` holding the text `"x:String"`, and `Items` holding a get object whose `x:_Items` are `x:String` `"a"` and `x:String` `"b"`

#### Scenario: Null among numbers
- **WHEN** the member `Tag` holds the plain list of the Int32 1 and null
- **THEN** the array has the `Type` `"x:Object"`, because an array of `x:Int32` takes no null

#### Scenario: Empty array keeps its type
- **WHEN** the member `Tag` holds an empty array loaded from `<x:Array Type="local:Gauge"/>`
- **THEN** `Tag` holds start object `x:ArrayExtension` with `Type` `"local:Gauge"` and no `Items` member

### Requirement: Null and type values

A written null SHALL be an `x:Null` markup extension. A type value in a member declared with the
built-in type-value type `TypeValue` of `urn:moonrockz:xaml` SHALL be written as `prefix:Name` text,
with type arguments; in an `x:Object` position it SHALL be an `x:Type` markup extension with that text
as its positional parameter, as System.Xaml writes `Type` values.

#### Scenario: Null and type in an object position
- **WHEN** a `Probe` has `Tag` null and `Other`, of type `x:Object`, holding the type value of `Gauge` in `urn:ui`
- **THEN** `Tag` holds start object `x:NullExtension` and `Other` holds start object `x:TypeExtension` with the positional parameter `"Gauge"`

#### Scenario: Type value in a type-value member
- **WHEN** a `Probe` has `Kind`, of type `TypeValue`, holding the type value of `List` in `urn:gauges` with the type argument `x:String`, and `urn:gauges` gets the prefix `p`
- **THEN** `Kind` holds the value `"p:List(x:String)"`, not a start object

### Requirement: Objects as text

A member value SHALL be written as text through the selection of "Text when saving" of
`xaml-type-converters`. An object that gets text by that selection, in a position that needs an object
such as a collection item or the root, or a member value with no text through the member, SHALL be
written as a start object of its runtime type with the text under `x:_Initialization`.

#### Scenario: Converted collection item
- **WHEN** a `Polyline` has the read-only collection `Points` holding a `Point` whose value serializer writes `"1 2"` and whose converter reads it back
- **THEN** the item is start object `Point`, start member `x:_Initialization`, value `"1 2"`, end member, end object

### Requirement: Objects as text with attached members

If writing a member value or dictionary key as text would discard attached members set on the value,
saving SHALL fail with an error that names the member or key and the attached member, as System.Xaml
`ThrowIfPropertiesAreAttached` does. An object that is written as text, which no reference can stand for,
and that its own attached members have again SHALL be an error that names its type.

#### Scenario: Attached member on a converted value
- **WHEN** the member `Origin` of a `Probe`, of type `Point`, holds a `Point` that converts to text and whose attached member store lists `Grid.Row` 1
- **THEN** reading fails with an error that names `Origin` and `Grid.Row`

#### Scenario: Attached member on an object with text
- **WHEN** the `Tag` of a `Probe`, of type `x:Object`, holds the same `Point`
- **THEN** `Tag` holds start object `Point` with the members `Grid.Row` with `"1"` and then `x:_Initialization`

#### Scenario: Object with text in its own attached member
- **WHEN** the `Tag` of a `Probe` holds a `Point` that converts to text and whose attached member `Grid.Extra` holds the `Point` itself, or another such `Point` that has the first one
- **THEN** reading fails with an error that names `Point` and states that it has itself in an attached member

### Requirement: Default values

The object reader SHALL decide member inclusion as System.Xaml `ShouldWriteProperty` does. After
eligibility filtering: a writable member with a registered default is written exactly when its value
differs from the default; otherwise a should-serialize check decides when registered; otherwise a
writable member is written and a read-only one is written unless explicit content visibility is
required and absent. Empty getter-only containers are omitted; written nulls are `x:Null`.

#### Scenario: Default left out
- **WHEN** `Button` registers `IsEnabled` with the default true, and one button has `IsEnabled` true and another false
- **THEN** the first button has no member `IsEnabled` and the second has `IsEnabled` with `"False"`

#### Scenario: Read-only collection whose default and check disagree
- **WHEN** the read-only collection `Children` of `Panel` registers a default equal to its value and a should-serialize check that answers true, and it holds one `Button`
- **THEN** the member `Children` is written, because the default check does not apply to read-only members

#### Scenario: Default decides before the check
- **WHEN** the writable member `Background` of `Panel` registers the default null and a should-serialize check that answers false, and a `Panel` has a `Brush` in `Background`
- **THEN** the member `Background` is written, because its value differs from the default

#### Scenario: Null written without a default
- **WHEN** the writable member `Tag` registers no default and no check, and holds null
- **THEN** `Tag` is written holding start object `x:NullExtension`

### Requirement: Should-serialize checks

When "Default values" gives the decision to a registered should-serialize check, false SHALL leave the
member out and true SHALL write it. A failing check SHALL be an error that names the type and the
member.

#### Scenario: Check decides
- **WHEN** `Panel` registers for `Background` no default and a check that is true only when a background was set
- **THEN** a panel with no background set has no member `Background`

#### Scenario: Check fails
- **WHEN** the should-serialize check of `Background` raises
- **THEN** reading fails with an error that names `Panel` and `Background` and states that the check failed

### Requirement: Save readers

A registered save reader SHALL supply the value compared with the default and written; `None` SHALL
leave the member out. The getter SHALL stay the source for get objects when loading and for the
emptiness test of getter-only containers. Without a save reader, an instance member SHALL read the
getter, and an attached-store entry SHALL write the store's value and compare the getter's value
with the default. A raising save reader SHALL be an error naming the type and the member.

#### Scenario: Save reader value written
- **WHEN** `Slider` registers `Value` with a getter that returns `"5"` and a save reader that returns `"7"`, and a `Slider` is read
- **THEN** the `Slider` object has the member `Value` with the text `"7"`

#### Scenario: Unset save reader value
- **WHEN** the save reader of `Value` returns `None` and the getter returns `"5"`
- **THEN** the `Slider` object has no member `Value`

#### Scenario: Container emptiness from the getter
- **WHEN** the read-only collection `Items` of `List` registers a getter that returns a collection holding one `Label` and a save reader that returns another collection holding one `Button`
- **THEN** the member `Items` is written as a get object holding the `Button`, because the getter's collection is not empty

#### Scenario: Getter used for loading
- **WHEN** a document holding `<List><Label/></List>` is loaded with the same registration
- **THEN** the `Label` is added to the collection that the getter returns, and the save reader is not called

#### Scenario: Save reader fails
- **WHEN** the save reader of `Value` raises
- **THEN** reading fails with an error that names `Slider` and `Value`

#### Scenario: Attached store value and getter differ
- **WHEN** `Grid.Row` registers the default 0, a getter and a setter and no save reader, the store of one `Button` lists `Grid.Row` 1 while the getter returns 2 for it, and the store of another `Button` lists `Grid.Row` 1 while the getter returns 0 for it
- **THEN** the first `Button` has the member `Grid.Row` with the text `"1"`, the store's value, and the second has no member `Grid.Row`, because the getter's value equals the default

### Requirement: Explicit content visibility

After eligibility, the default value and the should-serialize check decide as in "Default values".
Only when neither decides SHALL a read-only collection or dictionary be written: with the save setting
that requires explicit content visibility, when it registers content visibility, as
`XamlObjectReaderSettings.RequireExplicitContentVisibility` does; without it, whenever it has items.

#### Scenario: Setting leaves a collection out
- **WHEN** a `Panel` with items in the read-only `Children` is read with the setting, and `Children` registers no content visibility and no should-serialize check
- **THEN** the stream has no member `Children`

#### Scenario: Setting off
- **WHEN** the same `Panel` is read without the setting
- **THEN** the stream has the member `Children` with its items

#### Scenario: Should-serialize veto with either setting
- **WHEN** `Children` registers content visibility and a should-serialize check that answers false, holds items, and the `Panel` is read once with the setting and once without
- **THEN** neither stream has the member `Children`, because the check decides before content visibility

#### Scenario: Should-serialize check overrides the setting
- **WHEN** `Children` registers no content visibility and a should-serialize check that answers true, holds items, and the `Panel` is read with the setting
- **THEN** the stream has the member `Children`

### Requirement: Markup extension construction on save

A markup extension with an instance descriptor SHALL be written with positional parameters, then by
zero-arity construction, then with object arguments. Without a descriptor an extension SHALL try
zero-argument construction, then positional syntax, then `x:Arguments`. The descriptor's target, arity
and argument assignability SHALL be validated, as System.Xaml `XamlObjectReader` does.

#### Scenario: Descriptor with text arguments
- **WHEN** the descriptor of `PadExtension` gives its constructor of arity 2 with the doubles 4 and 8, which convert to text
- **THEN** the object has `x:_PositionalParameters` with `"4"` and `"8"` and no `x:Arguments`

#### Scenario: Descriptor with the wrong target
- **WHEN** the descriptor of `PadExtension` names the factory method `Make` of `Other`, which registers none of that name
- **THEN** reading fails with an error that names `PadExtension` and states that the descriptor gave no valid constructor or method

#### Scenario: Extension without a descriptor
- **WHEN** `MarginExtension` has no descriptor and no zero-argument constructor, and its members `Left` and `Right` name the parameters of its two-parameter constructor as constructor arguments, with the doubles 1 and 2
- **THEN** the object has `x:_PositionalParameters` with `"1"` and `"2"` and no `x:Arguments`

#### Scenario: Extension argument that needs an element
- **WHEN** `WrapExtension` has no zero-argument constructor and its descriptor gives an `InnerExtension` whose `Tag` holds a `Label` without a name
- **THEN** the object has `x:Arguments` with the `InnerExtension` and its `Label`, and no `x:Reference`, where `XamlObjectReader` refers to an extension that it left out

#### Scenario: Factory method of an extension
- **WHEN** `MadeExtension` has no zero-argument constructor and its descriptor gives the factory method `Create` with the Int32 5
- **THEN** the object has `x:FactoryMethod` with `"Create"` and `x:Arguments` with an `x:Int32` object, because positional parameters are for a constructor

### Requirement: Construction with arguments

An object whose type has no constructor of arity zero SHALL be written with `x:Arguments` from its
instance descriptor, else from its constructor-argument members matched by parameter name and type to
a constructor with that many parameters, as System.Xaml uses `ConstructorArgumentAttribute`. Each
argument SHALL be an object.

#### Scenario: Immutable type by constructor-argument members
- **WHEN** `Size` has only a constructor of arity 2 with parameters `width` and `height`, and its members `Width` and `Height` name them as constructor arguments, and a `Size` of 3 and 4 is read
- **THEN** the `Size` object has the member `x:Arguments` holding `x:Double` objects with the text `3` and `4` in parameter order, and no member `Width` or `Height`

#### Scenario: No constructor for the arguments
- **WHEN** `Size` has the constructor-argument members `Width` and `Height` but only a constructor of arity 3
- **THEN** reading fails with an error that names `Size` and states that no constructor matches its constructor arguments

#### Scenario: No way to construct
- **WHEN** `Size` has no constructor of arity zero, no instance descriptor and no constructor-argument members
- **THEN** reading fails with an error that names `Size` and states that it has no default constructor or instance descriptor

#### Scenario: Name that a constructor takes
- **WHEN** `Tag` and `Child` hold one `Named` object, whose `x:Name` alias `Title` is `"a"` and the argument of its only constructor
- **THEN** the object has `x:Name` with `"a"` beside `x:Arguments`, and the other place holds `x:Reference` with `"a"`

### Requirement: Instance descriptors

A type SHALL be able to register an instance descriptor that gives, for an object, a constructor or a
named factory method of its own or another type, its arguments and whether they describe the object
completely. A factory method SHALL be written as `x:FactoryMethod`, prefixed with its type when declared
on another type. One of another generic type SHALL be an error, because `XamlObjectWriter` does not read
the type arguments that `XamlObjectReader` writes there (difference 33).

#### Scenario: Factory method
- **WHEN** the instance descriptor of `Color` gives the factory method `FromRgb` of `Color` with the bytes 255, 0 and 0 and marks it complete
- **THEN** the `Color` object has the members `x:FactoryMethod` with `"FromRgb"` and `x:Arguments` with three `x:Byte` objects, and no other member

#### Scenario: Factory method of another type
- **WHEN** the descriptor of `Color` gives the factory method `Mix` of `Palette` in `urn:gauges`, which gets the prefix `p`
- **THEN** the `Color` object has `x:FactoryMethod` with `"p:Palette.Mix"`

#### Scenario: Factory method of the same generic type
- **WHEN** the descriptor of `Vial(x:String)` gives the factory method `Make` of `Vial(x:String)` without arguments
- **THEN** the object has `x:FactoryMethod` with `"Make"`, and loads

#### Scenario: Factory method of another generic type
- **WHEN** the descriptor of `Color` gives the factory method `Make` of `Palette(x:String)`
- **THEN** reading fails with an error that names `Color`, `Make` and `Palette(x:String)`, where `XamlObjectReader` writes `"Palette(x:String).Make"`, which `XamlObjectWriter` rejects

#### Scenario: Incomplete descriptor
- **WHEN** the descriptor of `Pen` gives a constructor of arity 1 with its brush and is not complete, and the pen's `Thickness` is 2
- **THEN** the `Pen` object has the member `Thickness` with `"2"` and then `x:Arguments` with the brush, because members with text come before `x:Arguments`

### Requirement: Arguments of instance descriptors

The target of a descriptor, the number of its arguments and the type of each SHALL be checked, without
widening numbers, and each failure SHALL have its own error, as `AddFactoryMethodAndValidateArguments`
does.

#### Scenario: Wrong number of arguments
- **WHEN** an instance descriptor gives the factory method `FromRgb` of arity 3 with two arguments
- **THEN** reading fails with an error that names `Color` and states that the descriptor gave the wrong number of arguments

#### Scenario: Argument that only widening would accept
- **WHEN** the descriptor of `Pen` gives the Int32 2 for a parameter of the type `x:Double`
- **THEN** reading fails with an error that names `Pen`, `x:Int32` and `x:Double`

### Requirement: Shared references

An object reachable more than once SHALL be written in full once and as `x:Reference` elsewhere, with
the name of the written object as the positional parameter. Markup extension objects are objects too.
Objects whose key compares by value, lists, and objects written as text, also as `x:_Initialization`,
SHALL NOT be shared, as `ForTypeConverted` and `ForArray` record no reference.

#### Scenario: One object in two places
- **WHEN** a `Panel` has `Tag` and `Child` both holding one `Label` object, and the `Label` has no name
- **THEN** `Child` holds the `Label` with the member `x:Name` `"__ReferenceID0"` and `Tag` holds start object `x:Reference` with the positional parameter `"__ReferenceID0"`

#### Scenario: Equal values are not shared
- **WHEN** `Tag` and `Child` hold two equal `Thickness` values whose key compares by value
- **THEN** both are written in full and no `x:Name` or `x:Reference` appears

#### Scenario: Object with text in two places
- **WHEN** `Tag` and `Child` hold one `Gauge` object, whose key compares by identity and whose converter writes `"8"` and reads it back
- **THEN** both hold start object `Gauge` with `x:_Initialization` `"8"`, and no `x:Name` or `x:Reference` appears

#### Scenario: Markup extension in two places
- **WHEN** `Tag` and `Child` hold one `MarginExtension` object
- **THEN** one place holds the extension with an `x:Name` and the other `x:Reference` to that name

### Requirement: Cycles

An object that is reachable from itself SHALL be written once, and each path back to it SHALL be an
`x:Reference` to its name, so reading never loops, as System.Xaml records an object before reading
its members.

#### Scenario: Parent reference
- **WHEN** a `Node` has `Next` holding a second `Node` whose `Next` holds the first `Node`
- **THEN** the root `Node` has `x:Name` `"__ReferenceID0"`, and the inner `Next` holds `x:Reference` with `"__ReferenceID0"`

### Requirement: Names of referenced objects

A referenced object SHALL reuse a nonempty `x:Name` alias value whose serialized form is one string. Null
and empty aliases SHALL count as absent, and the object SHALL get the generated name `__ReferenceID` and a
counter from 0, as an `x:Name` directive, never beside an alias value. The counter SHALL skip the names
that objects of the graph have. Names SHALL be generated for reference targets and for name requests made
through the save context; other objects get none, the root included.

#### Scenario: Existing name reused
- **WHEN** the shared `Label` has `Name` `"caption"` and `Name` is its `x:Name` alias
- **THEN** the `Label` is written with its `Name` member `"caption"` and no `x:Name`, and the other place holds `x:Reference` with `"caption"`

#### Scenario: Named scope object in two places
- **WHEN** `Tag` and `Child` of a `Panel` hold one `Card` name scope with the `Name` `"card"`
- **THEN** the `Card` is written with its `Name` member `"card"` and no `x:Name`, and the other place holds `x:Reference` with `"card"`, where `XamlObjectReader` writes both names, which no reader accepts

#### Scenario: Name that looks like a generated one
- **WHEN** a `Panel` holds one unnamed `Label` twice and then, in the same or another name scope, a `Label` with the `Name` `"__ReferenceID0"`, as a document with generated names gives it
- **THEN** the shared `Label` gets the `x:Name` `"__ReferenceID1"`, also in the text of a converter that asked for its name, and a load gives an equal graph, where `XamlObjectReader` fails with a duplicate name in one scope

#### Scenario: Empty name treated as absent
- **WHEN** the shared `Label` has `Name` `""` and `Name` is its `x:Name` alias
- **THEN** the `Label` gets the `x:Name` `"__ReferenceID0"` and the other place references that name

#### Scenario: Non-text name
- **WHEN** the `x:Name` alias member `Name` of a shared object holds an Int32
- **THEN** reading fails with an error that names the member `Name` and its type and states that a name must be a string

### Requirement: Name scopes on save

Each name scope SHALL have its own reference table chained to the enclosing one. A second encounter
SHALL become `x:Reference` only when the first definition is in the current table or an enclosing one;
otherwise the object SHALL be written again in that sibling scope. Duplicate checks SHALL follow the
object writer's registration scopes, where a non-root scope object's own name registers in the
enclosing scope.

#### Scenario: Duplicate name in one scope
- **WHEN** two `Label` objects in one `Panel` both have the `Name` `"a"`
- **THEN** reading fails with an error that names `a` and states that it is already registered in this scope

#### Scenario: One name in two scopes
- **WHEN** two `Card` name scopes each hold a `Label` with the `Name` `"a"`
- **THEN** reading succeeds

#### Scenario: Object shared by sibling scopes
- **WHEN** one `Label` is held by a member of each of two sibling `Card` name scopes under a `Panel`
- **THEN** the `Label` is written in full in each `Card` and no `x:Reference` crosses from one `Card` to the other, as System.Xaml `ReferenceTable` searches only the current scope and its parents

#### Scenario: Shared object visible from a nested scope
- **WHEN** a `Label` is held by the root `Panel` and by a member inside a `Card` name scope written after it
- **THEN** the member inside the `Card` holds `x:Reference` to the `Label`'s name

#### Scenario: Scope object's name in the enclosing scope
- **WHEN** a `Panel` holds a `Card` name scope named `a` and, inside that `Card`, a `Label` named `a`
- **THEN** reading succeeds, because the `Card`'s name registers in the `Panel`'s scope and the `Label`'s in the `Card`'s

### Requirement: Representable references

Saving SHALL check that each written `x:Reference` resolves to the intended object at the reference
site, following the object writer's scopes, and SHALL fail on shadowing (Owner, 2026-12-01;
deliberate difference 19). The error SHALL name the reference (its name and the path of its member),
the intended object's path and the shadowing name scope (its owner's type and path); a path is the
member names and zero-based item indexes from the root.

#### Scenario: Shadowed name
- **WHEN** the root `Panel` holds in `Children` a `Label` named `a` by its `Name` alias and then a `Card` name scope whose `Content` holds another `Label` named `a` and whose `Target` holds the first `Label`
- **THEN** reading fails with an error that names the reference `a` at `Children[1].Target`, the intended object at `Children[0]` and the shadowing scope of the `Card` at `Children[1]`, because `{x:Reference a}` there would resolve to the inner `Label`

#### Scenario: Name that an enclosing scope has before
- **WHEN** the root `Panel` holds in `Children` a `Label` named `a` and then a `Card` name scope whose `Content` and `Target` hold another `Label` named `a`
- **THEN** reading fails with an error that names the reference `a` at `Children[1].Target`, the intended object at `Children[1].Content` and the scope of the `Panel`, because `Target` comes first in the document and `{x:Reference a}` there would find the complete outer `Label` at once

### Requirement: Identity table

The object reader SHALL keep visited objects in an identity table indexed by object key and, when the
key registers a hash, by hash, falling back to a linear search per key without one (Owner,
2026-12-01). Both paths SHALL give the same output.

#### Scenario: Large graph through the hash
- **WHEN** a collection of 100 000 distinct `Label` objects under one key with a hash is read on wasm, wasm-gc, js and native
- **THEN** each `Label` is written once, the lookups use the hash index, and task 8.6 records the time of the hash and the linear path

### Requirement: Attached members on save

A type SHALL be able to register an attached member store listing the attached members set on an
object with their values, as .NET `IAttachedPropertyStore` does. For each entry that resolves to a
registered attached member, the object reader SHALL apply the eligibility rule of "Members written"
first, as `XamlObjectReader` applies `CanPropertyXamlRoundtrip`, then skip hidden members, then apply
the default value and should-serialize rules.

#### Scenario: Attached member written
- **WHEN** a `Button` in a `Grid` has `Grid.Row` 1 in its store
- **THEN** the `Button` object has the member `Grid.Row` with the text `"1"`

#### Scenario: Attached event in the store
- **WHEN** the store of a `Button` lists `Grid.Row` 1 and `Gestures.Tap`, a registered `AttachedEvent`, with a handler value
- **THEN** the `Button` object has the member `Grid.Row` and no member `Gestures.Tap`, and reading succeeds

#### Scenario: Attached values that the rules leave out
- **WHEN** the store of a `Button` lists `Grid.Row` 0, where `Grid.Row` registers the default 0, `Grid.Column` 2, whose should-serialize check answers false, and `Grid.Cache` 1, which has a getter and no setter
- **THEN** the `Button` object has none of `Grid.Row`, `Grid.Column` and `Grid.Cache`, and reading succeeds

#### Scenario: Unknown attached member
- **WHEN** the store of a `Button` lists `Grid.Span` and `Grid` registers no attached member `Span`
- **THEN** reading fails with an error that names `Grid` and `Span` and states that no attachable member has that name

### Requirement: Reader failures

The object reader SHALL report each error with the type and, where there is one, the member, and SHALL
produce no node stream for a failed read.

#### Scenario: Failure below the root
- **WHEN** the `Size` with no way to construct is the `Child` of the root `Border`
- **THEN** reading fails with an error that names `Size`, and no node is produced

#### Scenario: Load-only type
- **WHEN** a `Size` that a document built through `x:Arguments` is saved and `Size` has no constructor-argument members or instance descriptor
- **THEN** reading fails with an error that names `Size`, because parsing a type does not give it save registrations