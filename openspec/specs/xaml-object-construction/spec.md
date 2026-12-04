# xaml-object-construction Specification

## Purpose
Defines how an object writer constructs an object graph from a XAML node stream through the schema
context, in the style of System.Xaml `XamlObjectWriter`. The `parse` and `load` entry points that use
it are the `xaml-services` capability.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`.

## Requirements

### Requirement: Construct registered objects

The object writer SHALL create each object on its construction path, set each member with its
registered setter in node stream order, and return the root object when the stream ends.

#### Scenario: Load a simple object
- **WHEN** `<Button Content="OK"/>` is loaded with a schema context whose `Button` constructor and `Content` setter are registered
- **THEN** the result is a `Button` object whose `Content` is `"OK"`

#### Scenario: Type without a parameterless constructor
- **WHEN** `<Thickness/>` is loaded and `Thickness` has constructors of arity 1 and 4 only and no type converter
- **THEN** loading fails with an error that names `Thickness` and the source range of the element

### Requirement: Construction path

The object writer SHALL reuse a supplied root, retrieve a get object instance, convert
`x:_Initialization`, or call the selected constructor or factory (zero-parameter by default). It SHALL
create the object when a member starts that is not a construction directive (`x:Arguments`,
`x:FactoryMethod`, `x:TypeArguments`, `x:_Initialization`, `x:_PositionalParameters`, `xml:base`),
`x:Key`, or `x:Uid` on a type without a `Uid` alias, as System.Xaml does.

#### Scenario: Initialization text
- **WHEN** `<x:Int32>5</x:Int32>` is the value of a member of type `x:Object`
- **THEN** the object is created from `"5"` by the `x:Int32` converter and the member receives the Int32 5

#### Scenario: Converter-backed collection item
- **WHEN** `<local:PointList><local:Point>1 2</local:Point></local:PointList>` is loaded and `Point` has a type converter from text
- **THEN** the item added to the list is the `Point` that the converter gives for `"1 2"`

#### Scenario: Key before construction directives
- **WHEN** a node stream gives `Size` the members `x:Key`, then `x:Arguments`, and the stream is loaded with `load`
- **THEN** `x:Key` does not create the object, and the `Size` constructor receives the `x:Arguments` values

#### Scenario: Name creates the object
- **WHEN** a node stream gives `Size` the member `x:Name` and then `x:Arguments`, and the stream is loaded with `load`
- **THEN** `x:Name` creates the object with the zero-parameter constructor, and `x:Arguments` fails as a late construction directive at its range

### Requirement: Late construction directives

Once a frame has an instance, including a supplied root, `x:Arguments`, `x:FactoryMethod`,
`x:TypeArguments` and `x:_PositionalParameters` SHALL be errors at their range, as System.Xaml reports
`LateConstructionDirective`; late `x:_Initialization` SHALL replace the instance. `xml:space` SHALL be
ignored and SHALL NOT create the object, as WPF's loader withholds it. After `x:_Initialization`, only
directives and attached members SHALL be accepted.

#### Scenario: Late construction directive
- **WHEN** a node stream gives `Thickness` the member `Left` and then `x:Arguments`
- **THEN** loading fails with an error that names `x:Arguments` and its source range

#### Scenario: Construction directive on a supplied root
- **WHEN** a node stream gives the root `Page` the member `x:Arguments` and is loaded with a supplied root object
- **THEN** loading fails with an error that names `x:Arguments` and its source range

#### Scenario: Late initialization text
- **WHEN** a node stream gives `Point`, which has a zero-parameter constructor and a type converter, the member `X` and then `x:_Initialization` with `"1 2"`
- **THEN** loading reports no error and the result is the `Point` that the converter gives, as `XamlObjectWriter.Logic_CreateFromInitializationValue` replaces the instance

#### Scenario: White-space directive before arguments
- **WHEN** a node stream gives `Size` the members `xml:space`, then `x:Arguments`, and is loaded with `load`
- **THEN** `xml:space` does not create the object, and the `Size` constructor receives the `x:Arguments` values

#### Scenario: Member after initialization text
- **WHEN** a node stream gives `Point` the member `x:_Initialization` with `"1 2"` and then the member `Tag`, and is loaded with `load`
- **THEN** loading fails with an error that names `Tag` and its source range, and an attached member in the same place is accepted

### Requirement: Constructor arguments

For an object with an `x:Arguments` directive, the object writer SHALL match the resolved values with
the CLR binder rules this release supports: exact type, then a more specific assignable type, primitive
widening, and `Null` for reference and nullable parameters; a tie SHALL be an ambiguity error. Parameter
arrays are out of scope. No match SHALL be an error that names the type and the count. This is separate
from positional markup-extension text.

#### Scenario: Arguments by arity
- **WHEN** `<Thickness><x:Arguments><x:Double>1</x:Double><x:Double>2</x:Double><x:Double>3</x:Double><x:Double>4</x:Double></x:Arguments></Thickness>` is loaded
- **THEN** the constructor of arity 4 receives 1, 2, 3 and 4

#### Scenario: No constructor for the count
- **WHEN** `x:Arguments` of a `Thickness` holds two values
- **THEN** loading fails with an error that names `Thickness`, the count 2 and the source range of the `x:Arguments` member

#### Scenario: String argument against numeric overloads
- **WHEN** `Gap` has constructors of arity 1 taking `x:Int32` and `x:Double` only, and `<Gap><x:Arguments><x:String>4</x:String></x:Arguments></Gap>` is loaded
- **THEN** loading fails with an error that names `Gap` and the count 1, because no parameter accepts an `x:String`

#### Scenario: More specific parameter wins
- **WHEN** `Holder` has constructors of arity 1 taking `x:Object` and `Button`, and `x:Arguments` holds a `Button`
- **THEN** the constructor taking `Button` receives it

#### Scenario: Ambiguous arguments
- **WHEN** `Pair` has constructors of arity 1 taking `Button` and `Label`, both reference types, and `x:Arguments` holds `{x:Null}`
- **THEN** loading fails with an ambiguity error that names `Pair` and the source range of the `x:Arguments` member

### Requirement: Factory methods

For an object with an `x:FactoryMethod` directive, the object writer SHALL call the factory method of
that name registered on the element's type, or on the type that a `Type.Method` value names, selected
with the `x:Arguments` values as constructors are. A factory method SHALL receive the type arguments of
the type that registers it. A result that is null or not assignable to the element's type SHALL be an error.

#### Scenario: Named factory method
- **WHEN** `<Color x:FactoryMethod="FromRgb"><x:Arguments><x:Byte>255</x:Byte><x:Byte>0</x:Byte><x:Byte>0</x:Byte></x:Arguments></Color>` is loaded
- **THEN** the `FromRgb` factory method of arity 3 of `Color` receives 255, 0 and 0, and its result is the object

#### Scenario: Unknown factory method
- **WHEN** `<Color x:FactoryMethod="FromHsv"/>` is loaded and `Color` registers no `FromHsv`
- **THEN** loading fails with an error that names `Color`, `FromHsv` and the source range of the directive

#### Scenario: Factory method of another type
- **WHEN** `<Color x:FactoryMethod="local:Palette.Accent"/>` is loaded and `Palette` registers the factory method `Accent`, which returns a `Color`
- **THEN** that `Color` is the object

#### Scenario: Factory result of null
- **WHEN** the factory method `Parse` of `Color` returns null
- **THEN** loading fails with an error that names `Color` and `Parse`

#### Scenario: Factory result of another type
- **WHEN** the factory method `Parse` of `Color` returns a `Brush`
- **THEN** loading fails with an error that names `Color`, `Parse` and `Brush`

### Requirement: Generic objects

The object writer SHALL pass the type arguments of a start object to the constructor of a generic type.

#### Scenario: Generic list
- **WHEN** `<local:List x:TypeArguments="x:String"/>` is loaded
- **THEN** the constructor of `List` receives the type argument `x:String`

### Requirement: Value conversion

For a raw value node, the object writer SHALL consider conversion for strings and for non-null values
that are not directly assignable, using the selected converter (`xaml-type-converters`) if it accepts
the source type, with the service context. It SHALL check assignability before setting, and report an
error that names the member, the value and its source range otherwise.

#### Scenario: Converted value
- **WHEN** `<Panel Width="12.5"/>` is loaded and `Width` has the value type `x:Double`
- **THEN** the `Width` setter receives the double 12.5

#### Scenario: Conversion failure
- **WHEN** `<Panel Width="wide"/>` is loaded
- **THEN** loading fails with an error that names the `Width` member, the value `"wide"` and its source range

#### Scenario: Member converter on an object member
- **WHEN** the member `Tag` of type `x:Object` registers a converter that reads `"one"` as the Int32 1, and `<Probe Tag="one"/>` is loaded
- **THEN** the `Tag` setter receives the Int32 1

#### Scenario: Converter that declines the value
- **WHEN** the member `Tag` of type `x:Object` registers a converter that does not convert from text, and `<Probe Tag="one"/>` is loaded
- **THEN** the `Tag` setter receives the string `"one"`, as `ClrObjectRuntime` passes the value through

#### Scenario: Declined value that does not fit
- **WHEN** the member `Size` of type `Point` registers a converter that does not convert from text, and `<Probe Size="one"/>` is loaded
- **THEN** loading fails with an error that names `Size`, `"one"` and its source range, and the setter is not called

### Requirement: Members of derived objects

The object writer SHALL call the operations of an inherited member as the type of the object at hand
holds them, through its base views (`xaml-schema-context`), also when a factory method or a supplied
root gives a type derived from the element's. The identity of the member SHALL stay that of its
declaring type.

#### Scenario: Inherited setter
- **WHEN** `Control` registers `Tag` with its key, `Button` derives from it with its own key and a base view, and `<Button Tag="a"/>` is loaded
- **THEN** the setter of `Control` receives the base view of the `Button`

#### Scenario: Inherited collection getter
- **WHEN** `Panel` registers the getter of `Children` with its key, `Grid` derives from it with its own key and a base view, and `<Grid><Button/></Grid>` is loaded
- **THEN** the `Button` is added to the collection that the getter gives for the base view of the `Grid`

#### Scenario: Derived object from a factory method
- **WHEN** the factory method `Create` of `Control` returns a `Button`, and `<Control x:FactoryMethod="Create" Tag="a"/>` is loaded
- **THEN** the setter of `Control` receives the base view of that `Button`

### Requirement: Values that are not converted

Completed object elements and ordinary markup extension results SHALL be assigned without member
conversion, as System.Xaml does.

#### Scenario: Object element assigned as is
- **WHEN** `<Panel><Panel.Tag><local:Point>1 2</local:Point></Panel.Tag></Panel>` is loaded and `Tag` registers a converter from `Point`
- **THEN** the `Tag` setter receives the `Point` object, not the converter's result

### Requirement: Members without setters

Assigning a property or attached property member that has no setter, outside of adding items to a
collection it gets, SHALL be a load error that names the type, the member and the source range. The
rule SHALL apply to property assignments only: `Event` and `AttachedEvent` members SHALL be dispatched
to their `EventAdder` in node-stream order with the target's `XamlType`, the object, the member's value
nodes, its span and `LoadSettings.event_handlers`; `add-routed-events` supplies the adders.

#### Scenario: Read-only member
- **WHEN** `<Panel Count="3"/>` is loaded and `Count` registers a getter and no setter
- **THEN** loading fails with an error that names `Panel`, `Count` and the source range of the attribute

#### Scenario: Member dispatched to an adder
- **WHEN** a test registers an `Event` member `Tapped` on `Button` with a recording adder and no setter, and `<Button Tapped="OnTap" Content="OK"/>` is loaded
- **THEN** loading calls the adder with the `Button` type, the object, the value node `"OnTap"`, the attribute's span and the `event_handlers` handle of the load settings (`None` by default) before `Content` is set, and reports no missing-setter error

#### Scenario: Attached event dispatched to an adder
- **WHEN** a test registers an `AttachedEvent` member `Hovered` on `UIElement` with a recording adder, and `<Button UIElement.Hovered="OnHover"/>` is loaded
- **THEN** loading calls that adder with the `Button` object and the value node `"OnHover"`

### Requirement: Event values

The object writer SHALL pass an event member's nodes unchanged to its `EventAdder` and SHALL NOT
convert, trim, construct or evaluate them (Owner, 2026-12-01): at the end member it calls the adder
once with the top-level nodes in order, each with its own span, a nested object as its `StartObject`
or `GetObject` node with its subtree skipped, and no node for an empty member. Event members are
exempt from the value cardinality check. Handler-name rules belong to `add-routed-events`.

#### Scenario: Value node passed unchanged
- **WHEN** a test registers an `Event` member `Tapped` on `Button` with a recording adder, and `<Button Tapped=" On Tap "/>` is loaded
- **THEN** the adder receives the one value node `" On Tap "`, untrimmed, with the span of the attribute value, and the foundation reports no error

#### Scenario: Markup extension in an event member
- **WHEN** the same `Button` is loaded from `<Button Tapped="{local:Echo hi}"/>` and `EchoExtension` records each call of its constructor and provide-value callback
- **THEN** the adder receives the one `StartObject` node of `EchoExtension` with the span of that start node, and neither the constructor nor the provide-value callback runs

#### Scenario: Two value nodes in an event member
- **WHEN** a node stream with spans sets the `Tapped` member of a `Button` to the values `"A"` and `"B"` and is passed to `load`
- **THEN** the writer reports no cardinality error and calls the adder once with both value nodes, each paired with its own span, and the start member's span

### Requirement: Collections

A get object SHALL read the member through its getter, and a missing getter or a null result SHALL be
diagnosed. The object writer SHALL add items through the collection type's registered add operation.
A rejected add SHALL be diagnosed, and later adds SHALL queue behind a pending add to the same
collection.

#### Scenario: Items of a read-only collection
- **WHEN** `<Panel><Button/><Button/></Panel>` is loaded and `Children` has a getter and no setter
- **THEN** the two `Button` objects are added to the collection that the `Children` getter returns

#### Scenario: Getter returns null
- **WHEN** the same document is loaded and the `Children` getter returns null
- **THEN** loading fails with an error that names `Panel`, `Children` and the source range of the content

#### Scenario: Rejected add
- **WHEN** the add operation of the `Children` collection raises for the second `Button`
- **THEN** loading fails with an error that names the collection type, the add's message and the source range of the second `Button`

### Requirement: Dictionary keys

Raw `x:Key` text SHALL convert with the dictionary's key type. Completed objects, provided values and
implicit alias keys SHALL pass to the add operation unchanged. An item without `x:Key` SHALL use the
value of its type's `x:Key` alias member, as `DictionaryKeyPropertyAttribute` does. An explicit null key
SHALL be distinct from an absent key. A missing key and a failed key conversion SHALL be diagnosed.

#### Scenario: Implicit key
- **WHEN** `Button` is registered in `urn:local`, a dictionary contains `<Style TargetType="{x:Type local:Button}"/>` without `x:Key`, and `Style` has the `x:Key` alias `TargetType`
- **THEN** the style is added under the `TypeValue` of `local:Button`, unchanged

#### Scenario: Typed key text
- **WHEN** a dictionary whose key type is `x:Int32` holds an item with `x:Key="7"`, and the loaded dictionary is saved and loaded again
- **THEN** the item is added under the Int32 7 both times

#### Scenario: Explicit null key
- **WHEN** a dictionary item has `<x:Key><x:Null/></x:Key>` and its type has an `x:Key` alias whose value is `"a"`
- **THEN** the item is added under the null key, not under `"a"`

#### Scenario: Dictionary item without a key
- **WHEN** an item of a dictionary member has no `x:Key` and its type has no `x:Key` alias
- **THEN** loading fails with an error that names the item, the dictionary member and the item's source range

#### Scenario: Key that does not convert
- **WHEN** a dictionary whose key type is `x:Int32` holds an item with `x:Key="first"`
- **THEN** loading fails with an error that names `x:Key`, `"first"` and the source range of the key

### Requirement: Assignment order

Ordinary objects SHALL be assigned to their parent member at `EndObject`, except that an object whose
type is usable during initialization SHALL be assigned right after it is created, as System.Xaml
`UsableDuringInitializationAttribute` does. Dictionary entries and markup extensions SHALL never be
assigned early. Objects created from initialization text SHALL skip early assignment.

#### Scenario: Bottom-up by default
- **WHEN** `<Panel><Button Content="OK"/></Panel>` is loaded and every setter and adder records its call in one trace
- **THEN** the record shows `Content` set on the `Button` before the `Button` is added to the `Panel`

#### Scenario: Top-down for usable during initialization
- **WHEN** the same document is loaded and `Button` is usable during initialization
- **THEN** the record shows the `Button` added to the `Panel` before `Content` is set

#### Scenario: Dictionary items stay bottom-up
- **WHEN** a `Style` that is usable during initialization is an item of a dictionary member
- **THEN** the record shows the `Style` added to the dictionary after its members are set, because its key may come later, as `XamlObjectWriter` defeats top-down assignment in dictionaries

#### Scenario: Markup extension never early
- **WHEN** `{local:Echo hi, Count=2}` is the value of `Tag`
- **THEN** `Tag` is set only with the provided value, after `Count` is set on the extension

#### Scenario: Factory result that is a markup extension
- **WHEN** `<Probe><Probe.Tag><Base x:FactoryMethod="Create" Name="a"/></Probe.Tag></Probe>` is loaded, `Base` is usable during initialization, and `Create` returns an `EchoExtension`, which derives from `Base` and is not
- **THEN** `Tag` is set to the `EchoExtension` itself, after `Name` is set, as `XamlObjectWriter` tests the instance for early assignment and the element type for evaluation

### Requirement: Pending adds

An add SHALL wait while its item, its key or their descendants hold unresolved references, and later
adds to the same collection SHALL queue behind it in document order, also when another member gives that
collection. A child MAY finish initialization before its parent replays a queued add.

#### Scenario: Implicit key waiting for a forward reference
- **WHEN** a dictionary holds `<local:Tagged Ref="{x:Reference later}"/>` whose `x:Key` alias `Ref` gives its key, then `<x:String x:Key="b">b</x:String>`, and `<Button x:Name="later"/>` follows the dictionary
- **THEN** both entries are added after `later` resolves, the `Tagged` entry first and under the `Button`

#### Scenario: Explicit key waiting for a forward reference
- **WHEN** a dictionary holds `<local:Tagged x:Key="{x:Reference later}"/>`, then `<x:String x:Key="b">b</x:String>`, and `<Button x:Name="later"/>` follows the dictionary
- **THEN** both entries are added after `later` resolves, the `Tagged` entry first and under the `Button`

#### Scenario: Dictionary value waiting for a forward reference
- **WHEN** a dictionary holds `<x:Reference x:Key="a" Name="later"/>`, then `<x:String x:Key="b">b</x:String>`, and `<Button x:Name="later"/>` follows the dictionary
- **THEN** both entries are added after `later` resolves, first the `Button` under `"a"`

#### Scenario: One collection of two members
- **WHEN** the members `First` and `Second` of a root return the same collection, `First` holds `<x:Reference Name="later"/>`, `Second` holds `<x:String>b</x:String>`, and `<Button x:Name="later"/>` follows
- **THEN** the items are the `Button` and then `"b"`

### Requirement: Initialization callbacks

A type SHALL be able to register begin and end initialization callbacks, inherited by derived types, as
.NET `ISupportInitialize`. Begin SHALL run after constructor or factory creation and when a supplied
root is taken, before any early assignment; objects created from initialization text SHALL skip begin.
End SHALL run after assignment to the parent, pending adds and successful fix-ups, as `XamlObjectWriter`
calls `BeginInit` and `EndInit`.

#### Scenario: Order for a child object
- **WHEN** `<Panel><Button Content="OK"/></Panel>` is loaded, both types register callbacks, and every callback, setter and adder records its call in one trace
- **THEN** the record is `Panel` begin, `Button` begin, `Content` set, `Button` added to `Panel`, `Button` end, `Panel` end

#### Scenario: Object from initialization text
- **WHEN** `<local:Point>1 2</local:Point>` is an item of `Panel.Tags` and `Point` registers callbacks
- **THEN** the record has no `Point` begin, and the `Point` is added at its end object

#### Scenario: Usable during initialization
- **WHEN** the same document is loaded and `Button` is usable during initialization
- **THEN** the record is `Panel` begin, `Button` begin, `Button` added to `Panel`, `Content` set, `Button` end, `Panel` end

#### Scenario: Root instance
- **WHEN** `<Page Title="Home"/>` is loaded with a root object of `MainPage` and `Page` registers callbacks
- **THEN** begin is called on the given root before `Title` is set, and end after it

#### Scenario: Retrieved collection
- **WHEN** items are added to the collection that the `Children` getter returns and its type registers callbacks
- **THEN** neither callback is called on that collection, because the object writer did not create it

### Requirement: End of initialization after forward references

The end callback of an object whose members, or whose descendants' members, wait for forward
references SHALL be delayed until those references are assigned, as `XamlObjectWriter` delays `EndInit`
(`CompleteDeferredInitialization`). Unresolved references SHALL be reported before initialization
completes. A markup extension's end callback SHALL run before its value is provided.

#### Scenario: Delayed end
- **WHEN** `<Panel><Label Target="{x:Reference ok}"/><Button x:Name="ok"/></Panel>` is loaded and `Label` and `Button` register callbacks
- **THEN** the record shows `Label` end after `Target` is set to the `Button`, and the `Button` end before `Target` is set

#### Scenario: Unresolved reference before end
- **WHEN** `<Panel><Label Target="{x:Reference nobody}"/></Panel>` is loaded and `Label` registers callbacks
- **THEN** loading fails with the unresolved-reference error, and the record has no `Label` end

#### Scenario: Markup extension end before its value
- **WHEN** `<Probe Tag="{local:Echo hi}"/>` is loaded, `EchoExtension` has a constructor of arity 1 and registers callbacks
- **THEN** the record shows the extension's end callback before its value is provided and before `Tag` is set

### Requirement: Root instance

`parse`, `load` and the object writer SHALL accept `LoadSettings` with an optional caller-supplied root object,
which the object writer populates instead of creating the root, as
`XamlObjectWriterSettings.RootObjectInstance`, MAUI `LoadFromXaml(this)` and
`AvaloniaXamlLoader.Load(this)` do. Its type SHALL be the root element's type or derive from it.

#### Scenario: Populate a given root
- **WHEN** `<Page Title="Home"/>` is loaded with a root object of `MainPage`, which derives from `Page`
- **THEN** the result is that object and its `Title` is `"Home"`

#### Scenario: Root of an unrelated type
- **WHEN** `<Page/>` is loaded with a root object of `Button`
- **THEN** loading fails with an error that names `Page` and `Button`

### Requirement: Types of a supplied root

The type of a supplied root SHALL be checked at the root's start object, before its begin callback. Members
SHALL be those of the root element's type; callbacks and name scope operations SHALL be those of the
runtime type. A supplied markup extension SHALL give its value as the result. A load that fails SHALL
leave on the root what it has set, without an end callback, as System.Xaml does.

#### Scenario: Member of the derived type
- **WHEN** `MainPage` has a member `Extra` that `Page` does not have, and `<Page Extra="1"/>` is loaded with a root object of `MainPage`
- **THEN** loading fails with an error that names `Extra` as unknown

#### Scenario: Object element
- **WHEN** `<x:Object/>` is loaded with a root object of `MainPage`
- **THEN** the result is that object

#### Scenario: Other type arguments
- **WHEN** `<Box x:TypeArguments="x:Int32"/>` is loaded with a root object of `Box` of `x:String`
- **THEN** loading fails with an error that names both types, and no callback runs

#### Scenario: Supplied markup extension
- **WHEN** `<local:Where/>` is loaded with a `WhereExtension` as root object
- **THEN** the result is what that extension provides after its end callback

#### Scenario: Second load into a collection
- **WHEN** a document with the item `new` is loaded twice with one root object that is a list and holds `old`
- **THEN** the list is `old`, `new`, `new`

#### Scenario: Load that fails
- **WHEN** `<Page Title="Home" Broken="1"/>` is loaded with a root object, and the setter of `Broken` raises
- **THEN** loading fails, the `Title` of the root object is `"Home"`, and its end callback has not run

### Requirement: Initialization text of a supplied root

Initialization text SHALL replace a supplied root by the object that the converter gives, as
`Logic_CreateFromInitializationValue` does: the supplied object gets its begin callback only, the new
object gets the end callback and is the result. After that, services SHALL give the new object as the
root (deliberate difference 37).

#### Scenario: Replaced root
- **WHEN** `<Point>1 2</Point>` is parsed with a `Point` as root object, and `Point` registers callbacks
- **THEN** the converter runs with the supplied `Point` as the root, the result is the `Point` that it gives, begin was called on the supplied one and end on the result

### Requirement: Class directive

`x:Class` SHALL be a string on the root. Like other members it creates the root; at its end it SHALL equal
exactly the registered full name of the root's runtime type, supplied or created, or of the root
element's type when the instance is null, as System.Xaml `Logic_ValidateXClass` checks. Misplacement, a
second `x:Class`, a value that is no string, a mismatch and a type without a full name SHALL be errors at
the directive's range. No member kind requires `x:Class`.

#### Scenario: Class before the factory
- **WHEN** a node stream gives the root `Page` the member `x:Class` with `"MyApp.Page"` and then `x:FactoryMethod`
- **THEN** loading fails with an error that names `x:FactoryMethod`, because `x:Class` has created the `Page`

#### Scenario: Exact text
- **WHEN** `<Page x:Class=" MyApp.Page "/>` and `<Page x:Class=""/>` are loaded
- **THEN** each load fails with an error that names `MyApp.Page`

#### Scenario: Value that is no string
- **WHEN** a node stream gives `x:Class` of the root an object, also a markup extension that provides the right name, or the value 1
- **THEN** loading fails with an error that states that `x:Class` takes a string

#### Scenario: Type without a full name
- **WHEN** `<Plain x:Class="MyApp.Plain"/>` is loaded and `Plain` registers no CLR-style namespace, and then `<Box x:TypeArguments="x:Int32" x:Class="MyApp.Box"/>`, where `Box` is generic and registers one
- **THEN** each load fails with an error that states that the type has no full name

#### Scenario: Class after a token
- **WHEN** a node stream gives the root `Point` the member `x:_Initialization`, whose converter returns a fix-up token, and then `x:Class`
- **THEN** loading fails with an error that names `x:Class` and the name that the token waits for

#### Scenario: Factory returns the class type
- **WHEN** `<Page x:Class="MyApp.MainPage" x:FactoryMethod="Create"/>` is loaded, `Create` of `Page` returns a `MainPage`, and `MainPage` derives from `Page` with the full name `MyApp.MainPage`
- **THEN** loading succeeds and the root is that `MainPage`

#### Scenario: Mismatched class
- **WHEN** `<Page x:Class="MyApp.OtherPage"/>` is loaded with a root object of `MyApp.MainPage`
- **THEN** loading fails with an error that names `MyApp.OtherPage`, `MyApp.MainPage` and the source range of `x:Class`

#### Scenario: Class without a root instance
- **WHEN** `<Page x:Class="MyApp.OtherPage"/>` is loaded without a root instance and `Page` has the full name `MyApp.Page`
- **THEN** loading fails with an error that names `MyApp.OtherPage` and `MyApp.Page`

#### Scenario: Class away from the root
- **WHEN** `<Panel><Button x:Class="MyApp.Button"/></Panel>` is loaded
- **THEN** loading fails with an error that states `x:Class` is allowed only on the root and covers the directive

### Requirement: Inert directives

The object writer SHALL set nothing for `x:ClassAttributes`, `x:ClassModifier`, `x:Code`, `x:FieldModifier`,
`x:Members`, `x:Subclass`, `x:Shared`, `x:SynchronousMode`, `x:AsyncRecords`, `x:ConnectionId` (no
wiring), `x:DataType`, `x:CompileBindings`, `xml:space`, custom directives, and `x:Uid` and `xml:lang` on a
type without an alias for them. Compiling `x:Subclass` and `x:Code` is out of scope.

#### Scenario: Compile-time directives
- **WHEN** `<Page x:ClassModifier="internal" x:DataType="local:ViewModel" x:CompileBindings="True"/>` is loaded
- **THEN** loading succeeds and no setter is called for these directives

### Requirement: Values of inert directives

The value of an inert directive SHALL be made as that of a member and then dropped, as in System.Xaml: text is
converted with the value type of the directive, markup extensions are evaluated and objects are constructed,
with their names. An object or extension result of another type SHALL be accepted, except as an item of a
collection directive. A reference that is the value itself SHALL be an error.

#### Scenario: Text that does not convert
- **WHEN** `<Page x:ConnectionId="none"/>`, `<Page x:AsyncRecords="ten"/>` and `<Page x:CompileBindings="maybe"/>` are loaded
- **THEN** each load fails with an error that names the directive and the text and covers the text

#### Scenario: Object in an inert directive
- **WHEN** `<Page><x:Code><Label x:Name="inner"/></x:Code><Page.Tag><x:Reference>inner</x:Reference></Page.Tag></Page>` is loaded
- **THEN** one `Label` is constructed, and `Tag` is that label

#### Scenario: Reference in an inert directive
- **WHEN** `<Panel><x:Code><x:Reference>later</x:Reference></x:Code><Label x:Name="later"/></Panel>` is loaded
- **THEN** loading fails with an error that names `x:Code` and `later`

#### Scenario: Members of a class
- **WHEN** `x:Members` has `<x:Property Name="Owner" Type="x:String"/>`, and in another document `<Label/>`
- **THEN** the first document loads without a setter call, and the second fails with an error that names `x:Members`, `x:Member` and `Label`

### Requirement: Aliased directives

On a type with a `Uid` or `Lang` alias, the object writer SHALL convert the value of `x:Uid` or
`xml:lang` for the alias member and set it, as System.Xaml `Logic_ApplyPropertyValue` does. The directive
and the alias member on one object SHALL be a duplicate-member error in either order.

#### Scenario: Uid alias
- **WHEN** `Label` has the `x:Uid` alias `Id` of type `x:Int32`, and `<Label x:Uid="7"/>` is loaded
- **THEN** the `Id` setter receives the Int32 7

#### Scenario: Language alias
- **WHEN** `Label` has the `xml:lang` alias `Language`, and `<Label xml:lang="de"/>` is loaded
- **THEN** the `Language` setter receives `"de"`

#### Scenario: Directive and alias member
- **WHEN** node streams give that `Label` the members `x:Uid` and `Id` in this order and in the other one
- **THEN** loading either fails with a duplicate-member error that names `Id` and covers the second member

### Requirement: Code directive

The reader SHALL read `x:Code` as an attribute or an element, and the object writer SHALL accept both
forms as an inert directive, as System.Xaml's runtime skips every directive value (Owner, 2026-12-01).

#### Scenario: Code directive as an element
- **WHEN** `<Page><x:Code>void Run() {}</x:Code><Page.Title>Home</Page.Title></Page>` is loaded
- **THEN** reading reports no diagnostic, loading succeeds, `Title` is `"Home"` and no setter is called for `x:Code`

#### Scenario: Code directive as an attribute
- **WHEN** `<Page x:Code="void Run() {}"/>` is loaded
- **THEN** reading reports no diagnostic, loading succeeds and no setter is called for `x:Code`

### Requirement: Base URI directive

`xml:base` SHALL be accepted once, on the root, as an absolute URI, and exposed in the service context,
as System.Xaml `Logic_CheckBaseUri` allows. `xml:base` on any other element, or a value that is not an
absolute URI, SHALL be an error at the directive's range.

#### Scenario: Base URI on the root
- **WHEN** `<Page xml:base="https://example.org/app/"/>` is loaded
- **THEN** loading succeeds and the service context gives the base URI `https://example.org/app/`

#### Scenario: Base URI below the root
- **WHEN** `<Panel><Button xml:base="https://example.org/"/></Panel>` is loaded
- **THEN** loading fails with an error that names `xml:base` and its source range

#### Scenario: Relative base URI
- **WHEN** `<Page xml:base="app/"/>` is loaded
- **THEN** loading fails with an error that names `xml:base`, `"app/"` and its source range

### Requirement: Unknown names at load

The object writer SHALL report what the reader emits without a diagnostic, as System.Xaml
`XamlObjectWriter` does (Owner, 2026-12-01): an unknown type at its start object, an unknown member or
directive, every `UnknownDirective` and `x:_UnknownContent` at their start member, and a second assignment of one member as a
duplicate. Each error SHALL name the type or member with its namespace URI, and carry the node's
source span when one exists.

#### Scenario: Unknown member
- **WHEN** `<Button Colour="Red"/>` is loaded and `Button` has no `Colour` member
- **THEN** loading fails with an error that names `Colour` as an unknown member of `Button` and covers the `Colour` attribute

#### Scenario: Unknown type
- **WHEN** `<Panel><Slider/></Panel>` is loaded and `Slider` is not registered in `urn:ui`
- **THEN** loading fails with an error that names `Slider` and `urn:ui` as an unknown type and covers the `Slider` start tag

#### Scenario: Type in an unregistered namespace
- **WHEN** `<Panel xmlns:z="urn:zzz"><z:Widget/></Panel>` is loaded and nothing is registered in `urn:zzz`
- **THEN** loading fails with an unknown-type error that names `Widget` and `urn:zzz` and covers `z:Widget`

#### Scenario: Content without a target
- **WHEN** `<local:Box>hello</local:Box>` is loaded and `Box` has no content property, is not a collection and has no type converter
- **THEN** loading fails with an error that names `Box`, states that it has no content property and covers the text `hello`

#### Scenario: Two spellings of one member
- **WHEN** `<Button Content="A" Button.Content="B"/>` is loaded
- **THEN** loading fails with a duplicate-member error that names `Content` and covers `Button.Content`

#### Scenario: Attribute and property element
- **WHEN** `<Button Content="A"><Button.Content>B</Button.Content></Button>` is loaded
- **THEN** loading fails with a duplicate-member error that names `Content` and covers the property element

#### Scenario: Two spellings of one event
- **WHEN** `<Button Click="A" Button.Click="B"/>` is loaded and `Button` has a member `Click` of kind `Event` with a recording adder
- **THEN** loading fails with a duplicate-member error at `Button.Click`, and the adder runs at most once

### Requirement: Diagnostic locations

Every load error SHALL include the source span of the node that caused it when the reader supplied one,
and otherwise the node's index in the stream.

#### Scenario: Error from a node list
- **WHEN** a node list without spans gives `Panel` the member `Width` with the value `"wide"` and is loaded with `load`
- **THEN** loading fails with an error that names `Width`, `"wide"` and the index of the value node
