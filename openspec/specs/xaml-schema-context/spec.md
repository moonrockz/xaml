# xaml-schema-context Specification

## Purpose
Defines the XAML schema context: the explicit registrations of XAML types, members, constructors,
type flags, directives and save registrations that give meaning to names and let object graphs be
loaded and saved, in place of the reflection and .NET attributes that System.Xaml reads. Type
converters and value serializers are the `xaml-type-converters` capability.

## Requirements

### Requirement: Explicit type registration

A schema context builder SHALL register a XAML type with a name, its XAML namespaces, its members with
optional setters and getters, an optional base type, an optional content property and an optional type
converter and value serializer. `build()` SHALL return an immutable schema context in which each
registered type has one identity.

#### Scenario: Look up a registered type
- **WHEN** `Button` is registered in `urn:ui` and the context is built
- **THEN** looking up (`urn:ui`, `Button`) returns the `Button` type with its members

#### Scenario: Unknown type
- **WHEN** a lookup names (`urn:ui`, `Slider`) and `Slider` is not registered
- **THEN** the lookup returns no type

### Requirement: Lookups that find nothing

A type, member or directive lookup that finds nothing SHALL return none and SHALL NOT be an error of
the schema context. The text reader keeps such names in its nodes and the object writer reports them
at load, as System.Xaml's `XamlXmlReader` creates unknown types and members and its `XamlObjectWriter`
rejects them (Owner, 2026-12-01).

#### Scenario: Unknown member of a registered type
- **WHEN** the member `Colour` of the registered `Button` is looked up
- **THEN** the lookup returns no member, and reading `<Button Colour="Red"/>` with the context gives the node `Member(Button, Colour)` without a diagnostic

### Requirement: Default base type

Every type except `x:Object` whose registration omits `base_type` SHALL have `x:Object` as its base
type, as System.Xaml `XamlType.LookupBaseType` gives `Object`, so every type is assignable to
`x:Object`.

#### Scenario: Implicit base type
- **WHEN** `Button` is registered in `urn:ui` without a base type
- **THEN** the base type of `Button` is `x:Object`, `Button` is assignable to `x:Object`, and `x:Object` has no base type

### Requirement: Object keys of types with instance operations

A type that registers instance operations (a constructor or factory, setters, getters, adders,
enumerators or callbacks) SHALL register its `ObjectKey` with `XamlTypeDefinition::object_key`, or
inherit its base type's key, so `build()` can check that every inherited operation reaches the
instance.

#### Scenario: Key recorded on the type
- **WHEN** `Label` registers a factory and a setter of `Text` with the key of `Label`
- **THEN** the built type `Label` exposes that key, and a handle wrapped with it is a `Label` instance

### Requirement: Conflicting registrations

`build()` SHALL fail with an error that names each conflict: two types with the same name and generic
arity in one XAML namespace, a duplicate member in one of a type's member name spaces, a base type that
is not registered, a base type cycle, and a content property, alias or name-scope property that names a
member the type does not have.

#### Scenario: Duplicate type
- **WHEN** `Button` is registered twice in `urn:ui`
- **THEN** `build()` fails and the error names `urn:ui` and `Button`

#### Scenario: Content property that does not exist
- **WHEN** `Button` registers `Content` as its content property and has no `Content` member
- **THEN** `build()` fails and the error names `Button` and `Content`

#### Scenario: Name-scope property that does not exist
- **WHEN** `Window` names `Scope` as its name-scope property and has no member `Scope`
- **THEN** `build()` fails and the error names `Window` and `Scope`

### Requirement: Member name spaces

Instance, static and instance-event members of one type SHALL share one name space; attached
properties and attached events of the type SHALL share a separate attachable name space, as System.Xaml
`TypeReflector` keeps separate non-attachable and attachable member caches. A duplicate within either
space SHALL fail `build()`.

#### Scenario: Instance and attached member of one name
- **WHEN** `TextElement` registers the instance member `FontSize` and the attached member `FontSize`
- **THEN** `build()` succeeds, `FontSize` on a `TextElement` resolves the instance member, and the attachable lookup of `TextElement.FontSize` returns the attached member

#### Scenario: Duplicate attachable member
- **WHEN** `Grid` registers an attached property `Row` and an attached event `Row`
- **THEN** `build()` fails and the error names `Grid` and `Row`

### Requirement: Member kinds

A member SHALL have the kind `Property`, `Attached`, `Directive`, `Event` or `AttachedEvent`.
`is_attached` SHALL be true for `Attached` and `AttachedEvent`, and `is_event` for `Event` and
`AttachedEvent`. An event member SHALL carry an adder in place of a setter, as defined in "Event
member registration".

#### Scenario: Kind predicates and node names
- **WHEN** a schema extension registers an `Event` member `Click` on `Button` and an `AttachedEvent` member `Tap` on `Gestures`
- **THEN** both have `is_event` true, only `Tap` has `is_attached` true, neither has a setter, and their member names are `Member(Button, Click)` and `Attached(Gestures, Tap)`

### Requirement: Event member registration

`moonrockz/xaml/schema` SHALL define `EventAdder = (XamlType, @nodes.XamlObject,
ReadOnlyArray[(@nodes.XamlNode, @nodes.SourceSpan?)], @nodes.SourceSpan?, @nodes.XamlObject?) -> Unit
raise`: target type, target, the value nodes each with its span, the start member's span and the
erased `LoadSettings.event_handlers` handle. `add_event_member(name, adder~, attached? = false)`
SHALL register an `Event` member, or with `attached` an `AttachedEvent`; `event_adder()` SHALL
return the adder.

#### Scenario: Event member with an adder
- **WHEN** `Button` registers `add_event_member("Tapped", adder=a)` and `UIElement` registers `add_event_member("Hovered", adder=b, attached=true)`
- **THEN** `Tapped` has kind `Event` and `Hovered` kind `AttachedEvent`, each `event_adder()` returns its adder, and neither member has a setter or getter

### Requirement: Paired event members

`add_paired_event_member(name, adder~)` SHALL register, in one call, an `Event` and an
`AttachedEvent` member of that name on one owner with that one adder, and record them as a pair;
`XamlMember::paired_event()` SHALL return the other member of a pair and `None` for every other
member. Separate `add_event_member` calls SHALL never form a pair, even with one adder, because
functions have no identity to compare. Each member SHALL still occupy its own name space.

#### Scenario: Paired registration
- **WHEN** `ButtonBase` registers `add_paired_event_member("Click", adder=a)`
- **THEN** the instance member `Click` has kind `Event` and the attachable member `Click` kind `AttachedEvent`, both `event_adder()` return `a`, and each member's `paired_event()` returns the other

#### Scenario: Separate registrations are not paired
- **WHEN** `ButtonBase` registers `add_event_member("Click", adder=a)` and `add_event_member("Click", adder=a, attached=true)`
- **THEN** both members exist with the adder `a`, and `paired_event()` of each returns `None`

#### Scenario: Paired member beside an attached property
- **WHEN** `ButtonBase` registers the attached property `Click` and `add_paired_event_member("Click", adder=a)`
- **THEN** `build()` fails and the error names `ButtonBase` and `Click`

### Requirement: Inherited type behavior

A type SHALL inherit the members, content property, type converter, value serializer, collection and
dictionary behavior with item and key types, item and entry enumerators, markup extension behavior,
aliases, flags, name-scope access, initialization callbacks, instance descriptor and attached member
store of its base types, as .NET attributes are inherited. Constructors and factory methods SHALL NOT be
inherited. A member declared again SHALL replace the base member.

#### Scenario: Inherited content property
- **WHEN** `ContentControl` registers `Content` as its content property and `Button` derives from it
- **THEN** the content member of `Button` is `Content`

#### Scenario: Inherited instance descriptor
- **WHEN** `Brush` registers an instance descriptor and `SolidBrush` derives from it and registers none
- **THEN** the instance descriptor of `SolidBrush` is that of `Brush`

### Requirement: Inherit, set or clear designations

The content property and each alias registration SHALL support inherit, set and clear, as a derived
.NET type can clear an inherited `ContentPropertyAttribute`. Omitting the registration inherits it.
Clearing a designation SHALL leave the member available by name.

#### Scenario: Cleared content property
- **WHEN** `ContentControl` registers `Content` as its content property and `Frame` derives from it and clears the content property
- **THEN** `Frame` has no content member, and `Frame.Content` still resolves as a member

### Requirement: Base views for separately keyed types

A derived type with its own object key that inherits an operation registered with a base key
(setter, getter, save reader, add operation, enumerator, store or callback) SHALL register a base
view, an adapter from its handle to that key, or share the base key. Views SHALL compose along the
base chain, and inherited operations SHALL run on the original instance through them, keeping
identity. Inherited event adders SHALL need no view: they receive the runtime type and handle.

#### Scenario: Inherited setter on a separately keyed type
- **WHEN** `Control` registers the setter of `Tag` with its key, `Button` derives from it with its own key and a base view, and `Tag` is set on a `Button`
- **THEN** the `Control` setter runs on that `Button` instance, and reading `Tag` back through the `Button` gives the value

#### Scenario: Composed base views
- **WHEN** `Control`, `ButtonBase` and `Button` each have their own key, `ButtonBase` registers a view to `Control` and `Button` a view to `ButtonBase`, and `Tag` of `Control` is set on a `Button`
- **THEN** the `Control` setter runs on that `Button` instance through the two composed views

#### Scenario: Inherited event adder on a separately keyed type
- **WHEN** `UIElement` registers only the event member `Tapped` with a recording adder, and `Button` derives from it with its own key and no base view
- **THEN** `build()` succeeds, looking up `Tapped` on `Button` gives the inherited member with that adder, and loading `Tapped` on a `Button` (task 6.2) calls the adder with the `Button` XAML type and the `Button` handle wrapped with the key of `Button`, not a base-key handle

### Requirement: Missing base views

`build()` SHALL fail when an inherited member operation, collection or dictionary add operation or callback cannot
reach its declaring type's key from a derived type's key, and the error SHALL name the derived type, the
base type and the inherited member or callback. Event adders take the unadapted pair and need no view.

#### Scenario: Missing base view
- **WHEN** `Button` has its own key, derives from `Control`, which declares `Tag` with another key, and registers no base view
- **THEN** `build()` fails with an error that names `Button`, `Control` and `Tag`

### Requirement: Constructors and factory methods

Constructors and factory methods SHALL register ordered parameter names and types and a function that
takes the converted arguments. Default construction SHALL require a zero-parameter constructor; a
factory method MAY take zero arguments. Two constructors, or two factory methods of one name, with the
same ordered parameter types SHALL be a build conflict.

#### Scenario: Constructor by arity
- **WHEN** `Thickness` registers a constructor of arity 1 and a constructor of arity 4
- **THEN** looking up the constructors of arity 4 of `Thickness` returns the second one

#### Scenario: Same parameter types twice
- **WHEN** `Thickness` registers two constructors with one `x:Double` parameter each
- **THEN** `build()` fails and the error names `Thickness` and the parameter types

#### Scenario: Same arity, different parameter types
- **WHEN** `Brush`, which is not a markup extension, registers one constructor with an `x:String` parameter and one with a `Color` parameter
- **THEN** `build()` succeeds and both constructors are found for arity 1

### Requirement: Positional signatures of markup extensions

A markup extension's positional signatures SHALL be its constructors keyed by argument count only, as
System.Xaml `XamlType.LookupAllPositionalParameters` does (Owner, 2026-12-01). `build()` SHALL reject a
markup extension with two constructors of one count, as System.Xaml reports
`MarkupExtensionWithDuplicateArity`. The built-in `x:TypeExtension` SHALL be exempt: its one-argument
signature is the fixed type-value signature.

#### Scenario: Duplicate positional arity
- **WHEN** the markup extension `Pad` registers one constructor with an `x:String` parameter and one with an `x:Double` parameter
- **THEN** `build()` fails with an error that names `Pad` and the count 1

#### Scenario: Built-in type extension
- **WHEN** a context is built with no registrations
- **THEN** `x:TypeExtension` has the one-argument constructors taking `x:String` and the type-value type, `build()` succeeds, and its positional signature of count 1 is the one taking the type-value type

### Requirement: Constructor selection

`x:Arguments` SHALL select among the constructors or factory methods of its argument count by the CLR
binder rules this release supports, as System.Xaml passes resolved arguments to the CLR binder: an exact
type, a more specific assignable type, primitive widening, and null for reference and nullable
parameters. A tie SHALL be an ambiguity error and no match an error at the directive. Parameter arrays
are out of scope.

#### Scenario: Same-arity overloads
- **WHEN** `Brush` has constructors taking `x:String` and `Color`, and `x:Arguments` holds one `Color` object
- **THEN** the constructor taking `Color` is selected

#### Scenario: Primitive widening
- **WHEN** `Scale` has one constructor taking `x:Double`, and `x:Arguments` holds one `x:Int32` object
- **THEN** that constructor is selected and receives the widened `x:Double` value

#### Scenario: String argument against numeric overloads
- **WHEN** `Thickness` has constructors taking `x:Double` and `x:Int32`, and `x:Arguments` holds one `x:String` object
- **THEN** selection fails with an error that names `Thickness`, `x:Arguments` and the argument type `x:String`

#### Scenario: Ambiguous arguments
- **WHEN** `Pair` has constructors taking (`x:Object`, `x:String`) and (`x:String`, `x:Object`), and `x:Arguments` holds two `x:String` objects
- **THEN** selection fails with an error that names `Pair`, `x:Arguments` and both candidate parameter lists

### Requirement: Factory method results

Generic factory methods SHALL receive the resolved type arguments. A factory result that is null or not
assignable to the element's type SHALL be an error. Positional markup-extension text SHALL NOT use
these rules; it follows the positional signatures and `xaml-markup-extensions`.

#### Scenario: Factory result of another type
- **WHEN** the factory method `Create` of `Brush` returns a `Label`
- **THEN** loading fails with an error that names `Brush`, `Create` and `Label`

### Requirement: Generic types

Type definitions SHALL be keyed by namespace, local name and generic arity. A type SHALL be able to
register a number of type parameters, and its constructors SHALL receive the type arguments. Arguments
SHALL be resolved, validated and substituted into member, parameter, base, collection item, dictionary
key and dictionary item types. A name SHALL resolve to a generic type only with matching arity;
unresolved arguments are diagnosed.

#### Scenario: Wrong number of type arguments
- **WHEN** `Pair` registers two type parameters and the type name `Pair(x:String)` is resolved
- **THEN** resolution fails and names `Pair`, the expected count 2 and the given count 1

#### Scenario: Same name, different arity
- **WHEN** `Tuple` is registered in `urn:ui` with one and with two type parameters
- **THEN** `build()` succeeds, and `Tuple(x:String)` and `Tuple(x:String, x:Int32)` resolve to different types

#### Scenario: Substituted member type
- **WHEN** `Box` has one type parameter `T` and a member `Value` of type `T`, and `Box(x:Int32)` is resolved
- **THEN** the member `Value` of the closed type has the value type `x:Int32`

#### Scenario: Unresolved type argument
- **WHEN** `Box(local:Missing)` is resolved and `Missing` is not registered
- **THEN** resolution fails with an error that names `local:Missing`

### Requirement: Array-rank type names

CLR array-rank suffixes in type names (`T[]`, `T[,]`) SHALL be out of scope: resolving a type name that
has one SHALL be an error that names the type name, because MoonBit has no CLR array types and
`x:Array` covers the XAML use (Owner, 2026-12-01).

#### Scenario: Array-rank suffix
- **WHEN** the type name `x:String[]` is resolved
- **THEN** resolution fails with an error that names `x:String[]` and states that array types are not supported

### Requirement: Aliased members

A type SHALL be able to register one of its members as the alias of `x:Name`, `x:Key`, `x:Uid` or
`xml:lang`, as System.Xaml `RuntimeNamePropertyAttribute`, `DictionaryKeyPropertyAttribute`,
`UidPropertyAttribute` and `XmlLangPropertyAttribute` do. A schema lookup SHALL return the aliased
member of a type for each of these directives.

#### Scenario: Name alias lookup
- **WHEN** `FrameworkElement` registers `Name` as its `x:Name` alias and `Button` derives from it
- **THEN** the `x:Name` alias of `Button` is the member `Name`

#### Scenario: Cleared alias
- **WHEN** `Button` derives from `FrameworkElement` and clears its `x:Name` alias
- **THEN** `Button` has no `x:Name` alias, and its member `Name` still resolves

### Requirement: Type flags

A type SHALL be able to register the System.Xaml type flags white-space significant collection and
trim surrounding white space, each false unless the type or a base type registers it. The
`usable_during_initialization` flag SHALL support inherit, true and false, false at the root of the
chain. True on a markup extension SHALL be a build conflict, as System.Xaml reports
`UsableDuringInitializationOnME`.

#### Scenario: Flag from a base type
- **WHEN** `ItemsPanel` registers the white-space significant collection flag and `StackItems` derives from it
- **THEN** `StackItems` is a white-space significant collection and `Button`, which registers nothing, is not

#### Scenario: Usable during initialization cleared
- **WHEN** `Panel` sets `usable_during_initialization` to true and `Grid` derives from it and sets it to false
- **THEN** `Panel` is usable during initialization and `Grid` is not

#### Scenario: Usable during initialization on a markup extension
- **WHEN** the markup extension `Echo` sets `usable_during_initialization` to true
- **THEN** `build()` fails and the error names `Echo`

### Requirement: Name-scope access

A type MAY register access to its instance name scope, as lookup and register operations, and MAY name a
name-scope property, an instance or attached member that holds the scope of a root object. Derived types
inherit both. A type with scope operations is a name scope, as System.Xaml `XamlType.IsNameScope`; the
property alone does not make it one, and operations take precedence over a property. The operations
SHALL take and give any XAML value.

#### Scenario: Name scope from a base type
- **WHEN** `UserControl` registers lookup and register operations for its name scope and `Page` derives from it
- **THEN** `Page` is a name scope that uses those operations, and `Button`, which registers nothing, is not a name scope

#### Scenario: Name-scope property
- **WHEN** `Window` names its member `Scope` as its name-scope property
- **THEN** the name-scope property of `Window` is `Scope`, and `Window` is not a name scope

#### Scenario: Operations and a property
- **WHEN** `UserControl` registers scope operations and `Page`, which derives from it, names a name-scope property
- **THEN** `Page` is a name scope that uses the operations

### Requirement: Static members

A type SHALL be able to register named static members, each as a field or a property, with a value or
a getter, for `x:Static`. `x:Static` SHALL search fields from the named type through its bases, then
properties in the same order, as System.Xaml `StaticExtension` does. A static member and an instance
member of one type SHALL NOT share a name.

#### Scenario: Static member lookup
- **WHEN** `Colors` registers the static member `Red`
- **THEN** looking up the static member `Red` of `Colors` returns it and looking up `Blue` returns nothing

#### Scenario: Inherited static member
- **WHEN** `BaseOwner` registers the static member `Value` and `DerivedOwner` derives from it
- **THEN** looking up the static member `Value` of `DerivedOwner` returns the member of `BaseOwner`

#### Scenario: Base field before derived property
- **WHEN** `BaseOwner` registers the static field `Value` and `DerivedOwner`, which derives from it, registers the static property `Value`
- **THEN** looking up the static member `Value` of `DerivedOwner` returns the field of `BaseOwner`

### Requirement: Instance member lookup order

Looking up an instance member SHALL return the property found on the type or its base chain, nearest
first, and only when none exists the event found the same way, as System.Xaml `XamlType.LookupMember`
does: an event on a derived type never hides a property of a base type.

#### Scenario: Derived event and base property
- **WHEN** `Base` registers the property `Changed` and `Derived`, which derives from it, registers the event `Changed`
- **THEN** looking up the member `Changed` of `Derived` returns the property of `Base`

#### Scenario: Derived property and base event
- **WHEN** `Base` registers the event `Changed` and `Derived`, which derives from it, registers the property `Changed`
- **THEN** looking up the member `Changed` of `Derived` returns the property of `Derived`

### Requirement: Attached members

A schema context SHALL resolve `Owner.Member` names to the attached member `Member` of the registered
type `Owner`, searching `Owner` and then its base chain, as System.Xaml `TypeReflector` includes
inherited attachable members. An inherited attached member SHALL keep its declaring identity. Attached
members MAY register serialization visibility.

#### Scenario: Attached member lookup
- **WHEN** `Grid` registers the attached member `Row`
- **THEN** resolving `Grid.Row` in the namespace of `Grid` returns the attached member `Row` of `Grid`

#### Scenario: Inherited attached member
- **WHEN** `Grid` registers the attached member `Row` and `DerivedOwner` derives from `Grid`
- **THEN** resolving `DerivedOwner.Row` returns the attached member `Row` whose declaring type is `Grid`

### Requirement: Qualified lookup order

The context-free lookup of `Owner.Name`, with exactly one `.`, SHALL return an attached property found
on `Owner` or its base chain, nearest first, and only when none exists an attached event found the same
way. It SHALL NOT return an instance member. The text reader applies it when the element's type is not
assignable to `Owner`; otherwise it resolves the instance member first (`xaml-text-reader`).

#### Scenario: Base attached property and derived event
- **WHEN** `Grid` registers the attached property `Changed`, `DerivedOwner` derives from it, and an extension registers an attached event `Changed` on `DerivedOwner`
- **THEN** resolving `DerivedOwner.Changed` returns the attached property of `Grid`

#### Scenario: Instance event is not attachable
- **WHEN** `Button` registers only the `Event` member `Click`
- **THEN** the context-free lookup of `Button.Click` returns no member

#### Scenario: More than one dot
- **WHEN** the qualified name `Grid.Row.Extra` is looked up
- **THEN** the lookup returns no member and does not resolve `Row.Extra` on `Grid`

### Requirement: XAML language directives

Every schema context SHALL contain every directive of System.Xaml `XamlLanguage.AllDirectives`,
including `xml:base`, `xml:lang` and `xml:space`, plus `x:DataType` and `x:CompileBindings`. Each
directive SHALL expose its value type, collection flag and allowed locations as `XamlLanguage`
declares them, except `x:Code` (attribute and element, as System.Xaml reads it; Owner),
`x:DataType` (`x:String`, attribute) and `x:CompileBindings` (`x:Boolean`, attribute).

#### Scenario: Directive lookup
- **WHEN** a context is built with no registrations
- **THEN** looking up the directive `Key` in the XAML language namespace returns the `x:Key` directive, and looking up `space` in the XML namespace returns `xml:space`

#### Scenario: Complete directive set
- **WHEN** a context is built with no registrations
- **THEN** each of `x:Arguments`, `x:AsyncRecords`, `x:Class`, `x:ClassAttributes`, `x:ClassModifier`, `x:Code`, `x:ConnectionId`, `x:FactoryMethod`, `x:FieldModifier`, `x:_Initialization`, `x:_Items`, `x:Key`, `x:Members`, `x:Name`, `x:_PositionalParameters`, `x:Shared`, `x:Subclass`, `x:SynchronousMode`, `x:TypeArguments`, `x:Uid`, `x:_UnknownContent`, `x:DataType`, `x:CompileBindings`, `xml:base`, `xml:lang` and `xml:space` resolves to a directive

#### Scenario: Value type and locations
- **WHEN** the directives `x:Name`, `x:Key`, `x:Code` and `x:CompileBindings` are looked up
- **THEN** `x:Name` has the value type `x:String` and is allowed only as an attribute, `x:Key` has the value type `x:Object` and is allowed as an attribute and as an element, `x:Code` is allowed as an attribute and as an element, and `x:CompileBindings` has the value type `x:Boolean` and is allowed only as an attribute

#### Scenario: Directives with an Int32 converter
- **WHEN** the directives `x:AsyncRecords` and `x:ConnectionId` are looked up
- **THEN** both have the value type `x:Int32`, the first is allowed only as an attribute, and the second as an attribute and as an element

#### Scenario: Locations of the directives that readers emit
- **WHEN** the directives `x:_Items`, `x:_PositionalParameters`, `x:_Initialization` and `x:_UnknownContent` are looked up
- **THEN** the first three are allowed as attributes and as elements, and `x:_UnknownContent` only as an element

### Requirement: Collection directives

The directives `x:Arguments`, `x:_Items`, `x:_PositionalParameters` and `x:ClassAttributes`, whose
items are `x:Object`, and `x:Members`, whose items are `x:Member`, SHALL be collection directives that
may hold several items. Every other directive SHALL hold at most one value or object.

#### Scenario: Collection flag
- **WHEN** a context is built with no registrations
- **THEN** `x:Arguments` and `x:Members` are collection directives with the item types `x:Object` and `x:Member`, and `x:Key` is not a collection directive

### Requirement: Custom directives

A schema context builder MAY register a custom directive in a namespace other than the XAML language
namespaces and the XML namespace. A registration whose namespace and name collide with an existing
directive, or that uses one of those namespaces, SHALL fail `build()` with `DuplicateDirective`.

#### Scenario: Custom directive
- **WHEN** the directive `Ignore` is registered in `urn:tools`
- **THEN** looking up `Ignore` in `urn:tools` returns that directive

#### Scenario: Colliding directive
- **WHEN** the directive `Key` is registered in the 2006 XAML language namespace
- **THEN** `build()` fails with `DuplicateDirective` naming the namespace and `Key`

### Requirement: XAML language types

Every schema context SHALL contain the types of System.Xaml `XamlLanguage.AllTypes` except `x:XData`:
the primitives `x:Boolean`, `x:Byte`, `x:Char`, `x:Decimal`, `x:Double`, `x:Int16`, `x:Int32`,
`x:Int64`, `x:Object`, `x:Single`, `x:String`, `x:TimeSpan` and `x:Uri`; the abstract `x:Member` and
`x:Property`, which derives from it, with the members `Name`, `Type`, `Modifier` and `Attributes`; and the
extensions below.

#### Scenario: Language type lookup
- **WHEN** a context is built with no registrations
- **THEN** looking up `TimeSpan` and `Uri` in the XAML language namespace returns the `x:TimeSpan` and `x:Uri` types

#### Scenario: Constructing x:Object
- **WHEN** the zero-parameter constructor of `x:Object` is invoked twice
- **THEN** it gives two objects of the type `x:Object` that are not equal

#### Scenario: Property definition members
- **WHEN** a context is built with no registrations
- **THEN** `x:Property` derives from `x:Member`, `x:Member` is abstract, and `Name`, `Type`, `Modifier` and `Attributes` resolve as members of `x:Property`

#### Scenario: Constructing x:Property
- **WHEN** `<x:Property Name="Owner" Type="local:Unknown"/>` is loaded as the value of an `x:Object` member, and `local:Unknown` is not registered
- **THEN** the member is an object of the type `x:Property` whose `Type` is the type value of `local:Unknown`

### Requirement: Built-in markup extensions

`x:Type` and `x:TypeExtension`, `x:Array` and `x:ArrayExtension`, `x:Null` and `x:NullExtension`, and
`x:Static` and `x:StaticExtension` SHALL each resolve to one extension, as `XamlLanguage.LookupXamlType`
maps them, and `x:Reference` to `x:Reference`. Each SHALL have its System.Xaml members, content
property, constructors and constructor-argument mappings.

#### Scenario: Short and suffixed names
- **WHEN** `Type` and `TypeExtension` are looked up in the XAML language namespace, and likewise `Array`, `Null` and `Static` with their suffixed names
- **THEN** `Type` and `TypeExtension` both return `x:TypeExtension`, and the other pairs return `x:ArrayExtension`, `x:NullExtension` and `x:StaticExtension`, each with one identity

#### Scenario: Extension constructor arguments
- **WHEN** a context is built with no registrations
- **THEN** the member `Type` of `x:TypeExtension` and the member `Member` of `x:StaticExtension` are the constructor arguments of their one-argument constructors

### Requirement: Type values

A separate built-in type, `TypeValue` in the namespace `urn:moonrockz:xaml`, outside the XAML language
namespaces, SHALL hold resolved type values (`type_value_type`; `type_value(name)` makes a handle). A
member declared with it SHALL convert `prefix:Name` text, with type arguments, and save as that text. In
an `x:Object` position a type value SHALL be written as `x:Type`. MoonBit has no `System.Type`.

#### Scenario: Type value type identity
- **WHEN** a context is built with no registrations
- **THEN** looking up `TypeValue` in `urn:moonrockz:xaml` returns the type-value type, which is not `x:TypeExtension`, and `Type` in the XAML language namespace does not return it

#### Scenario: Member of the type-value type
- **WHEN** `Probe` declares `Kind` with the type-value type and `Kind="local:Gauge"` is converted with `local` bound to `urn:ui`
- **THEN** the value is the type value of `Gauge` in `urn:ui`

### Requirement: Collection and dictionary registration

A collection type SHALL register an add operation, an optional `item_type` (default `x:Object`) and an
optional item enumerator; a dictionary type SHALL register an add operation, optional `key_type` and
`item_type` (default `x:Object`) and an optional entry enumerator, as System.Xaml exposes `ItemType` and
`KeyType`. Closed generic types, and types that derive from them, SHALL substitute the type arguments
into both. Saving needs the enumerators; loading does not.

#### Scenario: Default item type
- **WHEN** `ItemList` registers an add operation and no item type
- **THEN** the item type of `ItemList` is `x:Object`

#### Scenario: Generic dictionary key and item types
- **WHEN** `Map` has type parameters `K` and `V`, registers `key_type` `K` and `item_type` `V`, and `Map(x:String, x:Int32)` is resolved
- **THEN** the closed type has the key type `x:String` and the item type `x:Int32`

#### Scenario: Item type of a generic base
- **WHEN** `List` has the type parameter `T` and the item type `T`, and `Strings` derives from `List(x:String)`
- **THEN** the item type of `Strings` is `x:String`

#### Scenario: Enumerator inherited
- **WHEN** `UIElementCollection` registers an add operation and an item enumerator, and `ChildCollection` derives from it
- **THEN** the item enumerator of `ChildCollection` is that of `UIElementCollection`

#### Scenario: Enumerator without an add operation
- **WHEN** a type registers an item enumerator and no add operation
- **THEN** `build()` fails with an error that names the type

### Requirement: Default values and should-serialize checks

A member, attached members included, SHALL be able to register a default value, as .NET
`DefaultValueAttribute` does, and a should-serialize check on the object, as a `ShouldSerialize`
method does. A default that is already assignable to the member's value type, or `Null`, SHALL pass
through; a text default SHALL be converted at `build()` with a schema-only service context. One of a
type parameter's type SHALL be converted in each derived type that closes it, if it converts.

#### Scenario: Default value that does not convert
- **WHEN** `IsEnabled` has the value type `x:Boolean` and registers the default value `"maybe"`
- **THEN** `build()` fails with an error that names `IsEnabled` and `"maybe"`

#### Scenario: Default value of a generic base
- **WHEN** `Box` registers `Value` with its type parameter `T` as value type and the default value `"42"`, and `Ints` derives from `Box(x:Int32)` and `Flags` from `Box(x:Boolean)`
- **THEN** the default of `Value` is the `x:Int32` 42 on `Ints`, and the text `"42"` on `Flags` without an error

#### Scenario: Null default
- **WHEN** `Tag` has the value type `x:Object` and registers the default value `Null`
- **THEN** `build()` succeeds and the default of `Tag` is `Null`

### Requirement: Save readers

`add_member` and `add_attached_member` SHALL accept `save_reader? : (@nodes.XamlObject) ->
@nodes.XamlValue? raise` beside `getter?`, and `XamlMember::save_reader()` SHALL return it, with `None`
from the function meaning unset. A save reader SHALL be inherited with its member. A member that
registers a save reader and no getter SHALL fail `build()`, because eligibility on save needs the
getter.

#### Scenario: Member with a save reader
- **WHEN** `Slider` registers `add_member("Value", getter=g, save_reader=r)`
- **THEN** `XamlMember::getter()` of `Value` returns `g` and `XamlMember::save_reader()` returns `r`, and a member registered without the option has no save reader

#### Scenario: Save reader without a getter
- **WHEN** `Slider` registers `add_member("Value", setter=s, save_reader=r)` without a getter
- **THEN** `build()` fails with an error that names `Slider` and `Value`

### Requirement: Serialization visibility and member dependencies

A member SHALL be able to register its serialization visibility, visible by default, hidden or content
(`DesignerSerializationVisibilityAttribute`), and the members it depends on (`DependsOnAttribute`). A
dependency name that is not a member of the type SHALL be ignored, as System.Xaml
`XamlMember.LookupDependsOn` does. A cycle of dependencies SHALL NOT be an error.

#### Scenario: Dependency on a missing member
- **WHEN** `Value` of `Slider` depends on `Maximum` and `Slider` has no `Maximum`
- **THEN** `build()` succeeds and `Value` has no dependencies

#### Scenario: Dependency cycle
- **WHEN** `Minimum` of `Slider` depends on `Maximum` and `Maximum` depends on `Minimum`
- **THEN** `build()` succeeds, and each has the other as its dependency

### Requirement: Constructor-argument members

A member SHALL be able to name the constructor parameter that its value is passed to, as .NET
`ConstructorArgumentAttribute` does. Naming a parameter that no constructor of the type has SHALL NOT
be a build conflict, because System.Xaml matches constructors only when saving.

#### Scenario: Constructor argument lookup
- **WHEN** `Size` registers `Width` as the constructor argument `width`
- **THEN** looking up the constructor argument of `Width` returns `width`

### Requirement: Instance descriptors and attached member stores

A type SHALL be able to register an instance descriptor, which gives for an object a constructor or a
factory method, by its type and name, with its arguments and a completeness flag, as .NET `InstanceDescriptor` does, and
an attached member store, which lists the attached members set on an object with their values.

#### Scenario: Descriptor names an unknown factory method
- **WHEN** the instance descriptor of `Color` gives the factory method `FromHsv` and `Color` registers none of that name
- **THEN** saving a `Color` fails with an error that names `Color` and states that the descriptor gave no valid constructor or method

### Requirement: Full names for x:Class

A type registration MAY carry a full CLR-style name, its CLR-style namespace and name in its scope,
which `x:Class` is compared with. Two types with one (scope, CLR-style namespace, name, generic arity)
SHALL fail `build()`. A generic type SHALL have no full name (deliberate difference 13).

#### Scenario: Generic type
- **WHEN** the generic type `Box` registers the CLR-style namespace `MyApp`, and the full name of `Box` with the type argument `x:Int32` is asked for
- **THEN** there is none

#### Scenario: Duplicate full name
- **WHEN** two types in scope `MyApp` both register the full name `MyApp.MainPage` with arity 0
- **THEN** `build()` fails with an error that names `MyApp` and `MyApp.MainPage`

### Requirement: Object identity

A reference handle SHALL carry its runtime XAML type and its object key. Two handles SHALL be the same
object only when they have the same type and key and the key's identity comparison, physical equality
by default, holds. A key that registers a value equality SHALL classify its handles as values, which
saving emits inline and never as `x:Reference`, as .NET value types are copied.

#### Scenario: Two handles of one object
- **WHEN** one MoonBit object is wrapped twice with the key of `Label`, which registers no equality
- **THEN** the two handles are the same object

#### Scenario: Value type key
- **WHEN** two equal `Thickness` values are wrapped with a key that registers a value equality
- **THEN** the handles are equal and are not treated as one shared object when saving

#### Scenario: Reference reached through base-typed and derived-typed members
- **WHEN** one `Button` is held by a member of type `Control` and by a member of type `Button`
- **THEN** both handles carry the runtime type `Button` and the same key, and saving writes the object once and references it once

### Requirement: Object key hashes

An object key SHALL be able to register a hash function consistent with its equality: objects that
the key's identity comparison or value equality treats as equal SHALL hash alike. Saving SHALL index
visited objects by key and hash when a hash exists, and SHALL fall back to a linear search per key
when it does not (Owner, 2026-12-01).

#### Scenario: Shared object found through the hash
- **WHEN** the key of `Label` registers a hash, and one `Label` is held in two places of a saved graph
- **THEN** saving writes the `Label` once and references it once

#### Scenario: Key without a hash
- **WHEN** the same graph is saved and the key of `Label` registers no hash
- **THEN** the saved text is the same as with the hash
