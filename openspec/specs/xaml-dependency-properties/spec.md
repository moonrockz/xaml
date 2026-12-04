# xaml-dependency-properties Specification

## Purpose
Defines how the XAML schema context of `moonrockz/xaml` connects to `moonrockz/dependency-object`:
XAML types linked to dependency owner types, XAML values converted to `AnyValue`, XAML members mapped
to dependency properties when loading, and dependency objects written when saving.

## Requirements

### Requirement: Link to dependency owner types

A XAML type definition SHALL be able to name its dependency owner type, to give the function that
returns the dependency object inside an object of the type, and to register a conversion from
`XamlValue` to `AnyValue`. A type without one of the three SHALL inherit it from the nearest base type
that has it, a converter only below `x:Object`. Inherited functions SHALL run on the derived object
through the foundation's base view. A type with an object function, own or inherited, is linked.

#### Scenario: Dependency object behind a XAML object
- **WHEN** `Button` links to the owner type `Button` and `<Button/>` is loaded
- **THEN** `dependency_object` of the `Button` XAML type returns the loaded object's dependency object, whose owner type is `Button`

#### Scenario: Link inherited by a derived type
- **WHEN** `ButtonBase` links to the owner type `ButtonBase`, the XAML type `Button` derives from `ButtonBase` and registers no link, and `<Button/>` is loaded
- **THEN** `dependency_owner` of `Button` is `ButtonBase`, `declared_dependency_owner` of `Button` is absent, and `dependency_object` of `Button` returns the loaded object's dependency object

#### Scenario: Own owner type with the function of a base
- **WHEN** `ButtonBase` declares the owner type `ButtonBase` with an object function, the XAML type `Button` derives from it and declares only the owner type `Button`, and `<Button/>` is loaded
- **THEN** `dependency_owner` of `Button` is `Button`, and `dependency_object` of `Button` returns the loaded object's dependency object

#### Scenario: Owner type without objects
- **WHEN** `TextOptions` declares the owner type `TextOptions` without an object function and has no base type with one
- **THEN** `dependency_owner` of `TextOptions` is `TextOptions`, `TextOptions` is not linked, and `xaml_type_for_owner(TextOptions)` returns `TextOptions`

#### Scenario: Link and converter from different bases
- **WHEN** `Control` links to the owner type `Control`, `ButtonBase` derives from `Control` and registers only an `AnyValue` converter, and `Button` derives from `ButtonBase` and registers neither
- **THEN** `dependency_owner` of `Button` is `Control` and `any_value_converter` of `Button` is the one of `ButtonBase`

#### Scenario: No converter inherited from x:Object
- **WHEN** `Probe` derives only from `x:Object` and registers no `AnyValue` converter
- **THEN** `any_value_converter` of `Probe` is absent, not the `x:Object` dispatcher

#### Scenario: Derived type with its own object key
- **WHEN** `Button` wraps its objects with its own object key and registers a base view to `ButtonBase`, which links to the owner type `ButtonBase`, and `<Button/>` is loaded
- **THEN** `dependency_object` of `Button` returns the dependency object of that same `Button` object

#### Scenario: Missing base view for an inherited link
- **WHEN** `Button` wraps its objects with its own object key, registers no base view, and inherits its link from `ButtonBase`, which uses another key
- **THEN** `build()` fails with an error that names `Button`, `ButtonBase` and the inherited dependency link

#### Scenario: Missing base view for an inherited converter
- **WHEN** `SolidBrush` wraps its objects with its own object key, registers no base view, and inherits its `AnyValue` converter from `Brush`, which uses another key
- **THEN** `build()` fails with an error that names `SolidBrush`, `Brush` and the inherited converter

### Requirement: Declared dependency links

A XAML type definition SHALL declare its owner type with `XamlTypeDefinition::dependency_owner(owner,
object?)`, at most once; a second declaration on one definition SHALL fail `build()` with an error
that names the type. No link SHALL be created implicitly. `XamlType::declared_dependency_owner()`
SHALL return only an owner type that the type itself declares, and `XamlType::dependency_owner()` the
own or inherited one.

#### Scenario: Declared and inherited links
- **WHEN** `ButtonBase` declares a link to the owner type `ButtonBase` and `Button` derives from it without declaring one
- **THEN** `declared_dependency_owner` of `ButtonBase` is `ButtonBase`, `declared_dependency_owner` of `Button` is absent, and `dependency_owner` of both is `ButtonBase`

#### Scenario: Two links on one definition
- **WHEN** the definition of `Button` declares a link to `ButtonBase` and then a link to `Control`
- **THEN** `build()` fails with an error that names `Button`

### Requirement: XAML objects that are dependency objects

`XamlTypeDefinition::dependency_objects(owner, create?)` SHALL link a type whose objects are dependency
objects of `owner`, with a default constructor that calls `create`. `SchemaContext::xaml_object(object)`
SHALL give the XAML object of such a dependency object, with the XAML type that stands for its owner type,
and fail, naming the owner type, when there is none. All XAML objects of one dependency object SHALL be equal.

#### Scenario: From a document to the dependency object and back
- **WHEN** `Button` registers `dependency_objects` with the owner type `Button`, and `<Button/>` is loaded
- **THEN** `as_dependency_object` gives the dependency object of the root, whose owner type is `Button`, and `xaml_object` of that gives an object of the XAML type `Button` that equals the root

#### Scenario: Object without a XAML type
- **WHEN** no XAML type names the owner type of a dependency object, or the one that does has objects of its own with another key
- **THEN** `xaml_object` of it fails with an error that names the owner type

### Requirement: Canonical XAML type of an owner type

`SchemaContext::xaml_type_for_owner(owner)` SHALL return the canonical XAML type of an owner type,
chosen among the types whose `declared_dependency_owner()` equals `owner` by `OwnerType` equality
(registry and type identity). Types that only inherit the link SHALL NOT be returned, and the lookup
SHALL NOT search base or derived owner types. An owner with no declaring type SHALL give none.

#### Scenario: Owner type with no declaring type
- **WHEN** no XAML type declares a link to the owner type `TextOptions`
- **THEN** `xaml_type_for_owner(TextOptions)` returns no type

#### Scenario: Owner reached only through inheritance
- **WHEN** the owner type `Button` derives from the owner type `ButtonBase`, the XAML type `ButtonBase` declares a link to `ButtonBase`, and no XAML type declares a link to `Button`
- **THEN** `xaml_type_for_owner(Button)` returns no type

#### Scenario: Same name in another registry
- **WHEN** the XAML type `Grid` declares a link to the owner type `Grid` of the default registry, and an isolated registry also registers an owner type named `Grid`
- **THEN** `xaml_type_for_owner` of the isolated registry's `Grid` returns no type

### Requirement: Several XAML types for one owner type

Several XAML types MAY declare a link to one owner type, and `build()` SHALL accept them. Each SHALL
still link forward to the owner. The canonical registration SHALL be the first declaring type in
registration order, the order in which type definitions were added to the `SchemaContextBuilder`,
and `xaml_type_for_owner` SHALL return only that type.

#### Scenario: First declaring type
- **WHEN** `ButtonBase` and then `ButtonBaseAlias` declare links to the owner type `ButtonBase`, and `Button` inherits the link from `ButtonBase`
- **THEN** `build()` succeeds, `xaml_type_for_owner(ButtonBase)` returns `ButtonBase`, and `dependency_owner` of `ButtonBaseAlias` is `ButtonBase`

#### Scenario: Registration order decides
- **WHEN** `ButtonBaseAlias` is added to the builder before `ButtonBase`, and both declare links to the owner type `ButtonBase`
- **THEN** `xaml_type_for_owner(ButtonBase)` returns `ButtonBaseAlias`

#### Scenario: Inheriting type registered first
- **WHEN** `Button`, which derives from `ButtonBase` and declares no link, is added to the builder before `ButtonBase`, which declares a link to the owner type `ButtonBase`
- **THEN** `xaml_type_for_owner(ButtonBase)` returns `ButtonBase`, not `Button`

### Requirement: Primitive conversions to AnyValue

The `any_value_converter` of each XAML language primitive SHALL accept only that primitive's
`XamlValue` case and SHALL wrap it with the shared value key: `x:Boolean` Bool, `x:Byte` Byte,
`x:Int16` Int16, `x:Int32` Int, `x:Int64` Int64, `x:Single` Float, `x:Double` Double, `x:Char` Char
and `x:String` String. An `x:Char` code unit that is a lone surrogate SHALL fail. Any other value
SHALL fail with an error that names the XAML type and the value.

#### Scenario: Primitive as an erased value
- **WHEN** the `XamlValue` `Int(42)` is converted with the `any_value_converter` of `x:Int32`
- **THEN** the result unwraps to 42 with the shared `Int` value key

#### Scenario: Value of the wrong case
- **WHEN** the `XamlValue` String `"42"` is converted with the `any_value_converter` of `x:Int32`
- **THEN** the conversion fails with an error that names `x:Int32` and the value

#### Scenario: Lone surrogate
- **WHEN** the `x:Char` value of the code unit U+D83D is converted with the `any_value_converter` of `x:Char`
- **THEN** the conversion fails with an error that names `x:Char` and the code unit

### Requirement: Object conversions to AnyValue

`x:Decimal`, `x:TimeSpan` and `x:Uri` SHALL accept only their handles, under their `schema` keys,
and fail otherwise naming the type and value. `x:Object` SHALL convert a primitive with its
conversion; a handle with its runtime type's converter unless that is the dispatcher, else to its
dependency object under the shared `DependencyObject` key when linked (failing, naming the type, if
the link gives none), else under the `XamlObject` key. Null SHALL use the null key. Lists SHALL fail.

#### Scenario: Decimal as an erased value
- **WHEN** the `x:Decimal` handle of 1.50 is converted with the `any_value_converter` of `x:Decimal`
- **THEN** the result unwraps with the `XamlDecimal` key of `schema` to a value equal to 1.5

#### Scenario: TimeSpan and Uri as erased values
- **WHEN** the `x:TimeSpan` handle of 00:01:30 is converted with the `any_value_converter` of `x:TimeSpan`, and the `x:Uri` handle of `http://example.com/a` with that of `x:Uri`
- **THEN** the results unwrap with the `XamlTimeSpan` and `XamlUri` keys of `schema` to values equal to the originals

#### Scenario: Handle of the wrong type
- **WHEN** a `XamlUri` handle is converted with the `any_value_converter` of `x:Decimal`, a `XamlDecimal` handle with that of `x:TimeSpan`, and a `XamlTimeSpan` handle with that of `x:Uri`
- **THEN** each conversion fails with an error that names the target XAML type and the value

#### Scenario: List rejected
- **WHEN** a list value holding one `Int(1)` is converted with the `any_value_converter` of `x:Object`
- **THEN** the conversion fails with an error that names `x:Object` and the value

#### Scenario: Inherited dispatch
- **WHEN** `Brush` registers an `AnyValue` converter, `SolidBrush` derives from it and registers none, and a `SolidBrush` handle is converted with the `any_value_converter` of `x:Object`
- **THEN** the result is the one that the converter of `Brush` gives for that handle

#### Scenario: Object of a linked type
- **WHEN** a loaded `Button` handle, whose type has a dependency link and no converter, is converted with the `any_value_converter` of `x:Object`
- **THEN** the result unwraps with the shared `DependencyObject` key to the `Button`'s dependency object

#### Scenario: Linked object whose link returns nothing
- **WHEN** the link of `Button` returns no dependency object for a `Button` handle, `Button` has no converter, and the handle is converted with the `any_value_converter` of `x:Object`
- **THEN** the conversion fails with an error that names `Button`

#### Scenario: Unlinked object
- **WHEN** a `Probe` handle, whose type has neither a converter nor a dependency link, is converted with the `any_value_converter` of `x:Object`
- **THEN** the result unwraps with the `XamlObject` key of `schema` to a handle equal to the original

#### Scenario: Self dispatch
- **WHEN** a handle whose runtime XAML type is `x:Object` itself is converted with the `any_value_converter` of `x:Object`
- **THEN** the dispatcher does not call itself and the result unwraps with the `XamlObject` key of `schema` to that handle

#### Scenario: Null distinct from an absent value
- **WHEN** `x:Null` is converted with the `any_value_converter` of `x:Object`
- **THEN** the result is an `AnyValue` under the null key of `schema`, which no other key unwraps, and not an absent value

### Requirement: Dependency properties as members

A schema registration SHALL be able to map a XAML instance member to a dependency property with a
`PropertyConversion` (the XAML type of the values, and the conversions between `XamlValue` and the
property's value type) and the foundation's member options, so that loading sets the value through the
property system and saving reads it there. Building SHALL fail when the declaring type is not linked, or when the
property's registry differs from the owner type's.

#### Scenario: Instance dependency property from XAML
- **WHEN** `<Button Width="10"/>` is loaded and the `Width` member of `Button` maps to the dependency property `Width`
- **THEN** `read_local_value(Width)` on the `Button` dependency object returns 10

#### Scenario: Member on a type without a dependency link
- **WHEN** `Probe` has no object function, own or inherited, and its member `Width` maps to a dependency property
- **THEN** `build()` fails with an error that names `Probe` and `Width`

#### Scenario: Property from another registry than the owner type
- **WHEN** `Button` links to an owner type of the default registry and its member `Width` maps to a dependency property of an isolated registry
- **THEN** `build()` fails with an error that names `Button`, `Width` and both registries

### Requirement: Values that come late or early

A dependency-property member SHALL take every value that the foundation gives a member: the result of a
markup extension, a reference that is resolved later, an object before or after its members are set, as
`usable_during_initialization` says, and values for a supplied root. Children that a collection or a
content property links SHALL inherit values of the parent that are set before and after them.

#### Scenario: Extension and forward reference
- **WHEN** `Width` is given by a markup extension that provides 10, and `Target`, which maps to a dependency property of the value type `x:Object`, by an `x:Reference` to a `Button` later in the document
- **THEN** `read_local_value(Width)` is 10 and `read_local_value(Target)` is that `Button`

#### Scenario: Supplied root
- **WHEN** `<Panel Opacity="0.5"/>` is loaded with a root object of `Panel` whose `Opacity` is set locally to 1
- **THEN** `read_local_value(Opacity)` of that object is 0.5

#### Scenario: Parent value before and after the children
- **WHEN** the content property of `Panel` is an `ElementCollection`, `FontSize` inherits, and a `Panel` is loaded with a `Button` child once with `FontSize="20"` as an attribute and once with `<Panel.FontSize>` after the child
- **THEN** in both cases the `Button` has the `Panel` as its logical parent, `get_value(FontSize)` on it returns 20, and `read_local_value(FontSize)` on it is unset

#### Scenario: Logical content from XAML
- **WHEN** the content property of `Card` maps to a dependency property with `logical_content`, and `<Card><Button/></Card>` is loaded, saved and parsed
- **THEN** the `Button` is the only logical child of the `Card` each time

### Requirement: Elements in collections and properties

`urn:moonrockz:xaml` SHALL have the collection type `ElementCollection` for an `ElementCollection` of
dependency objects, and `schema` a conversion for a property of dependency objects. Both SHALL take the
objects whose XAML type stands for the owner type of their dependency object, and fail for any other, as
only the dependency object is kept and saving would change the type.

#### Scenario: Children and content saved
- **WHEN** a `Grid` whose content property is an `ElementCollection` gets a `Card` with a `Button` in code, and is saved and parsed
- **THEN** the parsed `Grid` has the same types and local values, and each element is the logical child of its parent

#### Scenario: Type that stands for no owner type
- **WHEN** `SpecialButton` derives from `Button`, makes its objects with the owner type of `Button`, and is an item of an `ElementCollection`
- **THEN** loading fails with an error that names `SpecialButton`, `Button` and the owner type

#### Scenario: Item that is no element
- **WHEN** an item of an `ElementCollection` is text or an object of a type that is not linked
- **THEN** loading fails with an error that names the item and its source range

### Requirement: Linked object without a dependency object

When the link of an object's runtime XAML type returns no dependency object, loading a
dependency-property member on that object SHALL fail with an error that names the runtime type, the
member, the value and its source range, and saving the object SHALL fail, also when it has only
attached dependency properties. Save errors for dependency objects SHALL name the runtime type and, where
there is one, the member, and the value and its source range when available.

#### Scenario: Load through a link that returns nothing
- **WHEN** the link of `Button` returns no dependency object for a `Button` and `<Button Width="10"/>` is loaded
- **THEN** loading fails with an error that names `Button`, `Width`, the value 10 and its source range

#### Scenario: Save through a link that returns nothing
- **WHEN** `Width` is the only dependency-property member of `Button`, the link of `Button` returns no dependency object for a `Button`, and that `Button` is saved
- **THEN** saving fails with an error that names `Button` and `Width`

#### Scenario: Save of attached values through a link that returns nothing
- **WHEN** `Label` has no dependency-property instance member and a dependency link that returns no dependency object for a `Label`, and that `Label` is saved
- **THEN** saving fails, when the attached member store walks the local values, with an error that names `Label`

### Requirement: Attached dependency-property members

A registration SHALL be able to map a XAML attached member to an attached dependency property, with a
`PropertyConversion` as for an instance member. The declaring type SHALL NOT need to be linked.
Loading SHALL set the property on the dependency object of a receiving object of any linked type, as
WPF does. A receiver that is not linked and a property from another registry SHALL be load errors
naming the receiver's type, the member, the value and its source range.

#### Scenario: Attached dependency property from XAML
- **WHEN** `<Grid><Button Grid.Row="1"/></Grid>` is loaded and `Grid.Row` maps to the attached dependency property `Row` of `Grid`
- **THEN** reading `Row` from the `Button` dependency object returns 1

#### Scenario: Owner with no instance link
- **WHEN** the static owner `TextOptions` declares its owner type without an object function, `TextOptions.TextFormattingMode` maps to an attached dependency property, and `<Button TextOptions.TextFormattingMode="Display"/>` is loaded
- **THEN** reading `TextFormattingMode` from the `Button` dependency object returns `Display`

#### Scenario: Derived target with a distinct key
- **WHEN** `Button` wraps its objects with its own object key and inherits its link from `ButtonBase` through a base view, and `<Grid><Button Grid.Row="2"/></Grid>` is loaded
- **THEN** reading `Row` from that `Button`'s dependency object returns 2

#### Scenario: Receiver of any type
- **WHEN** `<Plain Grid.Row="1"/>` is loaded, where `Plain` is linked to an owner type that derives from no other, is no element, and has no parent
- **THEN** reading `Row` from the `Plain` dependency object returns 1, as WPF sets it through the property system and not through `Grid.SetRow(UIElement, int)`

#### Scenario: Unlinked receiver
- **WHEN** `<Grid><Label Grid.Row="1"/></Grid>` is loaded, where `Label` has no object function
- **THEN** loading fails with an error that names `Label`, `Grid.Row`, the value 1 and its source range

#### Scenario: Property from another registry
- **WHEN** `Grid.Row` maps to an attached property of an isolated registry and the `Button` dependency object belongs to the default registry
- **THEN** loading `<Grid><Button Grid.Row="1"/></Grid>` fails with an error that names `Button`, `Grid.Row`, the value 1 and its source range

### Requirement: Canonical attached member

The declaring type of an attached mapping SHALL declare its owner type itself, in the registry of the
property; otherwise `build()` SHALL fail, naming the type and the member. The canonical attached member
of a property SHALL be the first registered mapping whose declared owner equals
`PropertyInfo::owner_type()`; a property without one SHALL be omitted from save as unmapped, with no
alias fallback.

#### Scenario: Original owner registered after its alias
- **WHEN** the property `TextFormattingMode` of the owner type `TextOptions` is added to the owner type `Typography` with `add_owner`, the attached member `Typography.TextFormattingMode` is registered first, `TextOptions.TextFormattingMode` is registered second, each on a type that declares its owner type without an object function, and a `Button` has a local value for the property
- **THEN** the saved `Button` has `TextOptions.TextFormattingMode` and no `Typography.TextFormattingMode`

#### Scenario: Attached mapping across registries
- **WHEN** `Grid` declares an owner type of the default registry and `Grid.Row` maps to a property of an isolated registry
- **THEN** `build()` fails with an error that names `Grid`, `Grid.Row` and both registries

#### Scenario: Declaring type without an owner type
- **WHEN** `TextOptions` declares no owner type and has the attached mapping `TextOptions.TextFormattingMode`
- **THEN** `build()` fails with an error that names `TextOptions` and `TextOptions.TextFormattingMode`

#### Scenario: No recorded owner matches
- **WHEN** the property `TextFormattingMode` of `TextOptions` is added to `Typography` with `add_owner`, only `Typography.TextFormattingMode` is mapped, and a `Button` with a local value for the property is saved
- **THEN** saving succeeds and the saved `Button` has neither `Typography.TextFormattingMode` nor `TextOptions.TextFormattingMode`

### Requirement: Values rejected by a dependency property

When a member's conversion from `XamlValue` fails, or the property system rejects the value that the
object writer sets through a dependency-property member, loading SHALL fail with an error that names
the member, the input value, its source range and the reason.

#### Scenario: Value rejected by validation
- **WHEN** `<Panel Opacity="2"/>` is loaded and the `Opacity` dependency property's validation accepts 0 to 1
- **THEN** loading fails with an error that names `Opacity`, the value 2, its source range and the property system's message

#### Scenario: Boundary failure after a text conversion
- **WHEN** `Level` has the value type `x:Int32` and maps to a dependency property of type `Byte`, and `<Meter Level="300"/>` is loaded
- **THEN** the text converts to the Int32 300, and loading fails with an error that names `Level`, the value 300, its source range and the failed conversion to the property type

### Requirement: Read-only dependency properties on load

A member mapped to a read-only scalar dependency property SHALL have no setter. A member mapped to a
read-only collection or dictionary SHALL read the existing per-instance instance through its getter,
the effective value (`get_value`), and loading SHALL append to it through the foundation's
get-object rules. Assigning a value to either SHALL fail with an error that names the target type,
the member and the source range.

#### Scenario: Read-only scalar property
- **WHEN** `<Panel ActualWidth="5"/>` is loaded and `ActualWidth` maps to a read-only dependency property
- **THEN** loading fails with an error that names `Panel`, `ActualWidth` and the source range of the attribute

#### Scenario: Items appended to a constructor-supplied collection
- **WHEN** `Items`, which is not the content property, maps to a read-only collection dependency property that the `Panel` constructor sets through its key to a new collection holding one `Item`, and `<Panel><Panel.Items><Item/></Panel.Items></Panel>` is loaded
- **THEN** `get_value(Items)` is the collection the constructor set, now holding two `Item` objects

#### Scenario: Entries added to a constructor-supplied dictionary
- **WHEN** `Resources` maps to a read-only dictionary dependency property that the `Panel` constructor sets through its key to a new empty dictionary, and `<Panel><Panel.Resources><Item x:Key="a"/></Panel.Resources></Panel>` is loaded
- **THEN** `get_value(Resources)` is the dictionary the constructor set, holding one `Item` under the key `"a"`

#### Scenario: Items appended to the coerced effective collection
- **WHEN** the `Panel` constructor sets `Items` through its key to a collection holding `Item` `a`, coercion makes the effective value another collection holding `b`, and `<Panel><Panel.Items><Item/></Panel.Items></Panel>` is loaded
- **THEN** the loaded `Item` is appended to the effective collection, which holds `b` and the new `Item`, and the local collection from `read_local_value(Items)` still holds only `a`

#### Scenario: Replacing a read-only collection
- **WHEN** `<Panel Items="{x:Null}"/>` is loaded and `Items` maps to a read-only collection dependency property
- **THEN** loading fails with an error that names `Panel`, `Items` and the source range of the attribute

### Requirement: Dependency-property members on save

A dependency-property mapping SHALL register no foundation default. Its member SHALL be written exactly
when `read_local_value` (local or current value, explicit null included) is present and the registered
should-serialize check, if any, agrees, so a local value equal to the default is written. The value
written SHALL be `read_local_value`: an instance mapping's save reader returns it, and the attached
member store lists it. Every mapping's getter SHALL return `get_value`.

#### Scenario: Only local values
- **WHEN** a `Button` has `Width` set locally to 10, `Height` at its default and `FontSize` inherited from its parent, and is saved
- **THEN** the `Button` element has `Width="10"` and no `Height` or `FontSize`

#### Scenario: Local value equal to the metadata default
- **WHEN** `Height` has the metadata default 0 and is set locally to 0
- **THEN** the saved `Button` has `Height="0"`

#### Scenario: Current value only
- **WHEN** `IsChecked` has no local value and `set_current_value(IsChecked, true)` is called before saving
- **THEN** the saved element has `IsChecked="True"`

#### Scenario: Explicit null
- **WHEN** `Tag` has the value type `x:Object` and is set locally to null before saving
- **THEN** the saved `Button` writes `Tag` as `x:Null`

#### Scenario: Cleared value
- **WHEN** `Width` is set to 10 and then cleared before saving
- **THEN** the saved `Button` has no `Width`

#### Scenario: Should-serialize check excludes a local value
- **WHEN** `Width` is set locally to 10 and its member registers a should-serialize check that returns false
- **THEN** the saved `Button` has no `Width`

#### Scenario: Getter of an inherited value
- **WHEN** `FontSize` has no local value on a `Button` and inherits 20 from its parent
- **THEN** the getter of the `FontSize` member returns 20, and the saved `Button` has no `FontSize`

#### Scenario: Coerced value saved as the local value
- **WHEN** `Width` is set locally to 10 and its coercion makes the effective value 5, and the `Button` is saved
- **THEN** the getter of the `Width` member returns 5, and the saved `Button` has `Width="10"`

### Requirement: Attached dependency properties on save

The attached member store of a linked type SHALL list the mapped attached properties with a local value,
from `local_values`, once each under the canonical attached member, and the entries of a registered
store whose member maps to no dependency property. A direct mapping SHALL suppress the attached member of
its property, even when it is omitted itself. Unmapped and read-only scalar properties SHALL NOT be listed.

#### Scenario: Attached property written
- **WHEN** a `Button` inside a `Grid` has `Grid.Row` set locally to 1 and `Grid.Column` at its default, and the `Grid` is saved
- **THEN** the `Button` element has `Grid.Row="1"` and no `Grid.Column`

#### Scenario: Unmapped attached property
- **WHEN** the `Button` also has a local value for an attached dependency property that no XAML type maps
- **THEN** the saved `Button` has no member for it and saving succeeds

#### Scenario: Store holding both kinds
- **WHEN** `Button` already registers an attached member store that lists `Tool.Tip="Hi"`, and its `Grid.Row` dependency property is set locally to 1
- **THEN** the saved `Button` has both `Tool.Tip="Hi"` and `Grid.Row="1"`, once each

#### Scenario: Collision with the registered store
- **WHEN** `Button`'s registered attached member store lists `Grid.Row` with 3 and its `Grid.Row` dependency property is set locally to 1
- **THEN** the saved `Button` has `Grid.Row="1"` once

#### Scenario: Store-only entry for a mapped attached property
- **WHEN** `Button`'s registered attached member store lists the mapped attached property `Grid.Row` with 3, and the `Button` has no local or current value of the `Grid.Row` dependency property
- **THEN** the saved `Button` has no `Grid.Row`, because only the property system has values of a dependency property

#### Scenario: Store entry under another name of the property
- **WHEN** `Control.FontSize` and `TextElement.FontSize` are attached members for one property of `TextElement`, `Span`'s registered store lists `Control.FontSize` with 14, and the `Span` has a local value of 12
- **THEN** the saved `Span` has `TextElement.FontSize="12"` and no `Control.FontSize`

#### Scenario: Added owner written once
- **WHEN** `Control.FontSize` is added as an owner of the attached property `TextElement.FontSize`, both are mapped to XAML attached members, and a `Span` has a local value for it
- **THEN** the saved `Span` has `TextElement.FontSize` once and no `Control.FontSize`

#### Scenario: Direct member preferred
- **WHEN** `Button` maps its instance member `FontSize` to the same property as `TextElement.FontSize` and has a local value of 12
- **THEN** the saved `Button` has `FontSize="12"` and no `TextElement.FontSize`

#### Scenario: Omitted direct member still suppresses the alias
- **WHEN** `Button` maps `FontSize` directly to the property of `TextElement.FontSize`, its should-serialize check returns false, and it has a local value of 12
- **THEN** the saved `Button` has neither `FontSize` nor `TextElement.FontSize`

#### Scenario: Registered store entry for a suppressed alias
- **WHEN** `Button` maps `FontSize` directly to the property of `TextElement.FontSize`, its should-serialize check returns false, it has a local value of 12, and its registered attached member store lists `TextElement.FontSize` with 14
- **THEN** the saved `Button` has neither `FontSize` nor `TextElement.FontSize`

#### Scenario: Read-only attached property skipped
- **WHEN** a `Button` has a value for the read-only attached property `Validation.HasError`, set through its key and mapped to a XAML attached member
- **THEN** the saved `Button` has no `Validation.HasError`

#### Scenario: Receiver of any type written
- **WHEN** code calls `set_value(Grid.Row, 1)` on a linked `Plain` whose type has nothing to do with `Grid`
- **THEN** saving the `Plain` writes `Grid.Row="1"`, and parsing the text gives a `Plain` with the local value 1

### Requirement: Read-only dependency properties on save

A member mapped to a read-only scalar dependency property SHALL NOT be written, even with a local
value set through its key. A read-only collection or dictionary SHALL have content visibility unless
registered otherwise. It SHALL be skipped when its effective value (`get_value`) has no items, when it
has no local value, or when the registered check disagrees. Otherwise the items of the local value
(`read_local_value`) SHALL be saved, as WPF `ElementMarkupObject` writes `ReadLocalValue`.

#### Scenario: Keyed read-only scalar left out
- **WHEN** a `Panel` whose read-only `ActualWidth` was set to 5 through its key is saved
- **THEN** the saved `Panel` has no `ActualWidth`

#### Scenario: Collection set through the key
- **WHEN** a `Panel` whose constructor set `Items` through its key to a collection now holding one `Item` is saved
- **THEN** the saved `Panel` writes the `Item` inside `Panel.Items` as items of the existing collection

#### Scenario: Dictionary set through the key
- **WHEN** a `Panel` whose constructor set `Resources` through its key to a dictionary now holding one `Item` under the key `"a"` is saved
- **THEN** the saved `Panel` writes the `Item` with `x:Key="a"` inside `Panel.Resources`

#### Scenario: Empty read-only collection
- **WHEN** a `Panel` whose `Items` collection, set through its key, is empty is saved
- **THEN** the saved `Panel` has no `Panel.Items`

#### Scenario: Collection without a local value
- **WHEN** `Items` has no local value and `get_value(Items)` returns a nonempty collection from the metadata default
- **THEN** the saved `Panel` has no `Panel.Items`

#### Scenario: Coerced collection differs from the local one
- **WHEN** the constructor of a `Panel` sets `Items` through its key to a collection holding `Item` `a`, and coercion makes the effective value another collection holding `a` and `b`
- **THEN** the saved `Panel` writes only `a` inside `Panel.Items`

#### Scenario: Empty effective collection
- **WHEN** the local `Items` collection of a `Panel` holds `Item` `a` and coercion makes the effective value an empty collection
- **THEN** the saved `Panel` has no `Panel.Items`

### Requirement: Round trip of dependency objects

For a graph whose saved form the object writer can reconstruct, with the same schema and conversions
that preserve each property's equality, each written dependency-property assignment SHALL reload to
an equal `read_local_value` when constructors, setters and callbacks keep the serialized assignments
until loading ends. A saved current value SHALL be applied with `set_value`. Omitted properties come
from construction and loading.

#### Scenario: Local values survive a round trip
- **WHEN** a `Grid` holding a `Button` with `Width` 10 and `Grid.Row` 1 is saved and parsed
- **THEN** the parsed `Button` has the local values `Width` 10 and `Grid.Row` 1, and `read_local_value(Height)` is unset

#### Scenario: Current value reloads as a local value
- **WHEN** a `CheckBox` with only the current value `IsChecked` true is saved and parsed
- **THEN** the parsed `CheckBox` has the local value `IsChecked` true

#### Scenario: Keyed read-only scalar after a round trip
- **WHEN** a `Panel` whose read-only `ActualWidth` was set to 5 through its key is saved and parsed
- **THEN** the saved text has no `ActualWidth` and the parsed `Panel` has `read_local_value(ActualWidth)` unset

#### Scenario: Order-sensitive callback outside the guarantee
- **WHEN** the synthetic test type `RangeProbe` gives `Minimum` the metadata default 0 and a changed callback that clears the local `Maximum`, code sets `Minimum` to 2 and then `Maximum` to 10 so that both local values are present, and the `RangeProbe` is saved and parsed
- **THEN** the saved element has `Maximum="10"` before `Minimum="2"` (ordinal order of text members), and the parsed `RangeProbe` has `read_local_value(Minimum)` 2 and `read_local_value(Maximum)` unset, because changing `Minimum` from 0 to 2 undid the earlier serialized assignment, so graph equality does not hold
