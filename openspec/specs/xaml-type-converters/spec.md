# xaml-type-converters Specification

## Purpose
Defines registered type converters and value serializers, in the style of
System.ComponentModel `TypeConverter` and System.Xaml `ValueSerializer`: how they are found for a
member or type, the built-in converters, the conversion context and culture, and when loading and
saving use them.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`.

## Requirements

### Requirement: Type converter registration

A member, an attached member or a type SHALL be able to register a type converter with capability
checks and conversions in both directions: from a source type, and to a destination (text or a
markup extension). Loading and saving SHALL pass the service context to each operation and saving
SHALL use the output operations. `convert_from` and the capability checks SHALL accept an absent
context, as WPF's `PropertyPath` passes none for typed indexer arguments (`add-property-paths`).

#### Scenario: Conversion without a context
- **WHEN** `x:Int32`'s built-in converter is called with `convert_from` and no context on the text `"7"`, and a registered converter that needs `resolve_prefix` and raises when its context is absent is called the same way
- **THEN** the first gives the Int32 value 7, and the second fails with a conversion error that names its type and carries the converter's message

#### Scenario: Converter in both directions
- **WHEN** `Thickness` registers a converter that converts from text `"1,2,3,4"` and to text, and a `Thickness` value of 1, 2, 3 and 4 is converted to text
- **THEN** the result is `"1,2,3,4"`, and converting that text back gives an equal `Thickness`

#### Scenario: Converter that cannot convert to text
- **WHEN** `Brush` registers a converter that converts from text only
- **THEN** asking it whether it converts to text answers false

### Requirement: Invariant culture

Every conversion that loading and saving perform SHALL use the invariant culture, as System.Xaml passes
`CultureInfo.InvariantCulture` (`TypeConverterHelper.InvariantEnglishUS`) to `ConvertFrom` and
`ConvertTo`. Conversions SHALL NOT depend on a host culture.

#### Scenario: Decimal separator
- **WHEN** `"12.5"` is converted as `x:Double` on a host whose culture uses a comma as the decimal separator
- **THEN** the result is the double 12.5

### Requirement: Type converter lookup

The type converter of a member SHALL be the converter registered on that member, attached members
included, else the converter of its value type. The converter of a type SHALL be its own, else its
nearest base type's other than `x:Object`, else the enumeration converter for an enumeration, else a
built-in converter, as System.Xaml `XamlMember` and `XamlType.LookupTypeConverter` do.

#### Scenario: Member converter overrides the type converter
- **WHEN** the member `Margin` of `Panel` registers a converter that reads `"wide"` as 10, and its value type `x:Double` has the built-in converter
- **THEN** `<Panel Margin="wide"/>` sets `Margin` to the double 10

#### Scenario: Attached member converter
- **WHEN** the attached member `Grid.Span` registers a converter that reads `"all"` as -1
- **THEN** `<Button Grid.Span="all"/>` sets the attached member to -1

#### Scenario: Converter inherited from a base type
- **WHEN** `Brush` registers a converter and `SolidBrush` derives from it without one
- **THEN** the converter of `SolidBrush` is the converter of `Brush`

### Requirement: Value serializer registration and lookup

A member, an attached member or a type SHALL be able to register a value serializer that answers
whether a value converts to text and converts it, with the service context. Lookup SHALL be the
member's, else the type's, else its base types' nearest first, else the built-in one for the exact
type, else, for a nullable value, the underlying type's serializer, as System.Xaml
`LookupValueSerializer` does.

#### Scenario: Member value serializer
- **WHEN** the member `Tag` registers a value serializer that writes a `Point` as `"1 2"`, and `Tag` registers a converter that reads `"1 2"` back as a `Point`
- **THEN** saving an object whose `Tag` holds that point writes `Tag="1 2"`, and parsing the text gives the point back

#### Scenario: Nullable value serializer
- **WHEN** `Point` registers a value serializer that writes `"1 2"` and a converter that reads it back, and the member `Spot` of nullable `Point` with no serializer of its own holds that point when saved
- **THEN** `Spot` is written as `"1 2"` by the serializer of `Point`

### Requirement: Built-in primitive converters

Each XAML language primitive type SHALL have a built-in converter that converts from text with the
invariant-culture rules of the matching .NET converter (surrounding white space and a sign for
numbers, `Infinity`, `-Infinity` and `NaN`, case-insensitive `True` and `False`) and back to text.
`x:Char` SHALL keep a single UTF-16 code unit, trim longer text, read empty text as U+0000 and write
U+0000 as empty text, as .NET `CharConverter` does.

#### Scenario: Valid primitives
- **WHEN** `" 42 "` is converted as `x:Int16` and `"true"` as `x:Boolean`
- **THEN** the results are the Int16 42 and the Boolean true

#### Scenario: Primitives to text
- **WHEN** the Double 0.1 and the Boolean true are converted to text
- **THEN** the results are `"0.1"` and `"True"`

#### Scenario: Out of range
- **WHEN** `"300"` is converted as `x:Byte`
- **THEN** conversion fails with an error that names `x:Byte` and `"300"`

#### Scenario: Character conversion
- **WHEN** `"ab"` is converted as `x:Char`
- **THEN** conversion fails with an error that names `x:Char` and `"ab"`

#### Scenario: Characters and code units
- **WHEN** `"é"` and `"😀"` are converted as `x:Char`
- **THEN** the first gives the code unit U+00E9, and the second fails with an error that names `x:Char`, because it is two UTF-16 code units

#### Scenario: Character trimming and empty text
- **WHEN** `" a "` and `""` are converted as `x:Char`, and U+0000 is converted to text
- **THEN** the results are the code unit `a`, the code unit U+0000 and the empty text

#### Scenario: NaN round trip
- **WHEN** a `Double` member holding NaN is saved and parsed on wasm, wasm-gc, js and native
- **THEN** the text is `NaN` and the parsed value equals the saved one under XAML value equality

### Requirement: URI text

`x:Uri` SHALL accept relative or absolute text as .NET `new Uri(text, UriKind.RelativeOrAbsolute)` does,
keep the original string, and save it unchanged; input that constructor rejects SHALL be a conversion
error (Owner, 2026-12-01). The acceptance set SHALL be specified by a test corpus run against .NET; any
input class not reproduced SHALL be listed as a deliberate difference.

#### Scenario: Unescaped space in a relative path
- **WHEN** `<Probe Link="images/my photo.png"/>` is loaded with `Link` of type `x:Uri`, and the `Probe` is saved
- **THEN** loading succeeds, the `x:Uri` value keeps `"images/my photo.png"`, and saving writes `Link="images/my photo.png"`

#### Scenario: Invalid URI
- **WHEN** `"http://[bad"` is converted as `x:Uri`
- **THEN** conversion fails with an error that names `x:Uri` and `"http://[bad"`

#### Scenario: Corpus agreement
- **WHEN** each entry of the `x:Uri` test corpus, recorded with its .NET `RelativeOrAbsolute` result, is converted on wasm, wasm-gc, js and native
- **THEN** each entry is accepted or rejected as .NET recorded it, except the input classes listed as deliberate differences

### Requirement: Time span text

`x:TimeSpan` SHALL be read with invariant `TimeSpan.Parse` semantics, including day-only input and
checked tick bounds, and written in the invariant `c` format (`[-][d.]hh:mm:ss[.fffffff]`).

#### Scenario: Time span forms
- **WHEN** `"1.02:03:04"` and `"2"` are converted as `x:TimeSpan`
- **THEN** the results are 1 day, 2 hours, 3 minutes and 4 seconds, and 2 days

#### Scenario: Time span to text
- **WHEN** a time span of 90 minutes is converted to text
- **THEN** the result is `"01:30:00"`

#### Scenario: Tick overflow
- **WHEN** `"10675200.00:00:00"` is converted as `x:TimeSpan`
- **THEN** conversion fails with an error that names `x:TimeSpan` and the text, because it exceeds the tick range

### Requirement: String and object pass through

The built-in `String` and `Object` converters SHALL pass values through unchanged, as System.Xaml's
do. A member converter registered on an `x:String` or `x:Object` member SHALL still apply.

#### Scenario: Object member keeps text
- **WHEN** `<Probe Tag="42"/>` is loaded and `Tag` has the value type `x:Object` and no member converter
- **THEN** the `Tag` setter receives the string `"42"`

### Requirement: Enumeration converter

A type SHALL be able to register as an enumeration with its backing width and signedness, named values
and a flags marker. Its converter SHALL accept one in-range decimal integer, or a comma-separated list
of case-sensitive names (Owner, 2026-12-01), trimmed and combined with bitwise OR. A numeric entry
inside a list SHALL be an error, as MAUI and Avalonia agree against WPF. Name lists SHALL be accepted on
non-flags enumerations, as WPF and MAUI do.

#### Scenario: Flags list
- **WHEN** `Edges` is a flags enumeration with `Left` 1 and `Top` 2, and `"Left, Top"` is converted
- **THEN** the result is the value 3, and converting 3 to text gives `"Left, Top"`

#### Scenario: Number
- **WHEN** `"2"` is converted as `Edges`
- **THEN** the result is the value `Top`

#### Scenario: Numeric entry in a list
- **WHEN** `"Left, 2"` is converted as `Edges`
- **THEN** conversion fails with an error that names `Edges` and `"Left, 2"`

#### Scenario: Name list on a non-flags enumeration
- **WHEN** `Anchor` is a non-flags enumeration with `Left` 1 and `Center` 2, and `"Left, Center"` is converted
- **THEN** the result is the value 3

#### Scenario: Overflow
- **WHEN** `Edges` has an unsigned 8-bit backing type and `"256"` is converted
- **THEN** conversion fails with an error that names `Edges` and `"256"`

#### Scenario: Unsigned 64-bit limit
- **WHEN** `Wide` has an unsigned 64-bit backing type and `"18446744073709551615"` and `"18446744073709551616"` are converted on wasm, wasm-gc, js and native
- **THEN** the first gives the value 2^64 - 1 and the second fails with an error that names `Wide` and the text

#### Scenario: Unknown name
- **WHEN** `"Bottom"` is converted as `Edges`
- **THEN** conversion fails with an error that names `Edges` and `"Bottom"`

#### Scenario: Case of names
- **WHEN** `"left"` is converted as `Edges`
- **THEN** conversion fails with an error that names `Edges` and `"left"`, because names match case-sensitively

### Requirement: Enumeration text on save

On save, an enumeration value SHALL be written as .NET `Enum.Format` does: a defined value as its name,
a flags combination as `"A, B"`, and an unnamed flags value as its number. An unnamed value of a
non-flags enumeration SHALL be rejected with an error that names the type and the value.

#### Scenario: Unnamed value of a non-flags enumeration
- **WHEN** `Align` is a non-flags enumeration with `Left` 0 and `Right` 1 and a member holding the value 7 is saved
- **THEN** saving fails with an error that names `Align` and 7

### Requirement: Nullable values

A member SHALL be able to register its value type as nullable. Text SHALL then convert with the
converter of the underlying type, as System.Xaml uses the converter of `T` for `Nullable<T>`, and
`{x:Null}` SHALL set the null value.

#### Scenario: Nullable number
- **WHEN** `Limit` has the nullable value type `x:Int32` and `<Probe Limit="5"/>` and `<Probe Limit="{x:Null}"/>` are loaded
- **THEN** the setter receives the Int32 5 and then the null value

### Requirement: Type names as values

Resolved type values SHALL have the built-in type `TypeValue` in `urn:moonrockz:xaml`, outside the XAML
language namespace. Its converter SHALL convert `prefix:Name` text, with type arguments, through the
service context's type resolution when loading. A member declared with `TypeValue` SHALL be saved as
that text; a type value in an `x:Object` position SHALL be written as `x:Type`. Both SHALL keep generic
arguments and use the document's prefixes.

#### Scenario: Type member from text
- **WHEN** `<Probe xmlns:local="urn:ui" Kind="local:Gauge"/>` is loaded and `Kind` has the value type `TypeValue`
- **THEN** the `Kind` setter receives the type value for `Gauge` in `urn:ui`

#### Scenario: Type member saved as text
- **WHEN** a `Probe` whose `Kind` of type `TypeValue` holds the type value of `List(x:String)` in `urn:local` is saved
- **THEN** `Kind` is written as the attribute text `local:List(x:String)` with the document's `local` prefix, not as `{x:Type}`

#### Scenario: Unknown type name
- **WHEN** `<Probe Kind="local:Missing"/>` is loaded
- **THEN** loading fails with an error that names `Kind`, `"local:Missing"` and the source range of the value

#### Scenario: Type value in an object member
- **WHEN** a `Probe` whose `Tag` of type `x:Object` holds the type value of `List(x:String)` in `urn:local` is saved
- **THEN** `Tag` is written as `{x:Type local:List(x:String)}` with the document's `local` prefix

### Requirement: Registered parse functions

A type SHALL be able to register a parse function from text, as Avalonia converts with a static
`Parse(string)` method. For text input a member converter SHALL win; otherwise the parse function, then
the type converter, as XamlX orders its conversions. The type converter SHALL remain available for
output and other source types. The save round-trip check SHALL use the same selection.

#### Scenario: Parse function
- **WHEN** `Color` registers a parse function that reads `"#FF0000"` and `<Probe Fill="#FF0000"/>` is loaded with `Fill` of type `Color`
- **THEN** the `Fill` setter receives the color red

#### Scenario: Parse then save
- **WHEN** `Color` registers a parse function and a type converter that writes `"#FF0000"` for red, and the loaded `Probe` is saved
- **THEN** the converter writes `Fill="#FF0000"`, and parsing that text uses the parse function

### Requirement: Conversion when loading

For a raw value node the object writer SHALL convert strings and non-null values that are not directly
assignable, with the selected converter if it accepts the source type, and check assignability before
setting. It SHALL convert member values, `x:_Initialization` text, positional arguments given as text,
`x:Key` values with the dictionary's key type and aliased directives, and SHALL NOT convert completed
object elements or markup extension results.

#### Scenario: Text content of an element
- **WHEN** `<x:Int32>5</x:Int32>` is the value of a member of type `x:Object`
- **THEN** the member receives the Int32 5

#### Scenario: Markup extension result is not converted
- **WHEN** `<Panel Width="{local:Half}"/>` is loaded and `HalfExtension` gives the string `"0.5"`
- **THEN** loading fails with an error that names `Width` and states that the value of type `x:String` cannot be assigned to `x:Double`

#### Scenario: Element content without a target
- **WHEN** `<local:Shape>circle</local:Shape>` is read and then loaded, and `Shape` has no content property, is not a collection and has no type converter from text
- **THEN** reading emits start member `x:_UnknownContent` with the value `"circle"` and no diagnostic, and loading fails with an error that names `Shape` and covers the text `circle`

### Requirement: Conversion failures

A conversion that fails while loading SHALL fail the load with an error that names the member, or the
type for element text, the input text and the converter's error, with the source span when one exists
and otherwise the node index, as System.Xaml reports `TypeConverterFailed` with line information.

#### Scenario: Failure names member, value and range
- **WHEN** `<Panel Width="wide"/>` is loaded and `Width` has the value type `x:Double`
- **THEN** loading fails with an error that names `Width`, the value `"wide"`, the source range of the value and the message of the `x:Double` converter

### Requirement: Text of an object

An object that is not written as text of its member SHALL be written with the text of its own type's
value serializer or converter as `x:_Initialization` in an element of that type, as the result of the
converter's markup extension, or as an object element with its members. A type whose content member uses
the built-in converter of `x:String` or `x:Object` SHALL skip the first two, as `XamlObjectReader.ForObject`
does.

#### Scenario: Converter of a type with object content
- **WHEN** `Button` has the content property `Content`, of type `x:Object`, and a type converter that converts both ways, and an `x:Object` member `Tag` holds a `Button`
- **THEN** `Tag` holds start object `Button` with its members and no `x:_Initialization`

### Requirement: Text when saving

Member strings SHALL be written directly, and null SHALL take the `x:Null` path. For other values a
member SHALL try its value serializer, when its converter or that of the value's type reads text back;
then its converter's markup extension; then round-trippable text of its converter. Otherwise the same
steps SHALL run with the serializer and converter of the value's own type, as "Text of an object" says.

#### Scenario: Value serializer first
- **WHEN** `Point` has a value serializer that writes `"1 2"`, a converter from text, and a converter to text that writes `"1,2"`
- **THEN** a `Point` member is written as `"1 2"`

#### Scenario: Value serializer without a way back
- **WHEN** `Point` has a value serializer and no type converter from text
- **THEN** the value serializer is not used and the point is written by its type converter or as an element

#### Scenario: Value type converter in an object member
- **WHEN** an `x:Object` member `Tag` holds a `Thickness` whose type converter converts both ways
- **THEN** `Tag` holds a `Thickness` object whose `x:_Initialization` is the text that the `Thickness` converter gives, so parsing gives a `Thickness` back and not a string

#### Scenario: Serializer of a member with the converter of the value
- **WHEN** the member `Origin`, of type `x:Object`, registers a value serializer and no converter, and holds a `Point` whose type converter reads text back
- **THEN** `Origin` is written as the text of that value serializer

#### Scenario: Object element when no text form exists
- **WHEN** a `Gradient` value has no value serializer and no type converter to text
- **THEN** the member is written as a property element that holds a `Gradient` object element
