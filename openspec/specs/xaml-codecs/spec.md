# xaml-codecs Specification

## Purpose
Defines codecs: descriptions of MoonBit types, given by the trait `Xaml`, from which `from_text` creates values out of a XAML
document and `to_text` writes them as one, without a schema context that is built by hand.

Unless a scenario says otherwise, `Task` is an immutable struct in `urn:tasks` with the name member `Id`, the required text
`Title`, the `Bool` `Done` with the default false, the `Priority` `Low` or `High` with the default `Low`, the optional `Point`
`At` with a text form such as `1,2`, the optional `Task` `After`, the list of texts `Tags`, the map `Owners` from text to
`Int`, and the list of tasks `Tasks`, which is its content. `Shape` is an enum whose cases hold a `Circle`, a `Group` with the
content `Shapes`, a list of shapes, or a text. The prefix `x` is the XAML language namespace.

## Requirements

### Requirement: Values from text

`from_text` SHALL read a XAML document and return a value of the type that the caller asks for, or raise an error. It SHALL
take the schema from the codec of that type and of the types that it reaches, and SHALL accept the load settings of `parse`.

#### Scenario: Immutable struct
- **WHEN** `<Task xmlns="urn:tasks" Title="Release"><Task Title="Publish" Done="True"/></Task>` is read as a `Task`
- **THEN** the result is a `Task` with the title `"Release"` whose only task has the title `"Publish"` and is done

#### Scenario: Root of another type
- **WHEN** `<Point xmlns="urn:tasks">1,2</Point>` is read as a `Task`
- **THEN** reading fails with an error that names `Point` and `Task` and has the source range of the root

#### Scenario: Malformed XML
- **WHEN** `<Task xmlns="urn:tasks" Title="a"><Task Title="b"></Task>` is read
- **THEN** reading fails with the diagnostics that `parse` gives for it

#### Scenario: Depth limit
- **WHEN** tasks nest deeper than the `max_depth` of the settings
- **THEN** reading fails with the diagnostic that `parse` gives for it

### Requirement: Values to text

`to_text` SHALL write a value as the XAML document that `save` writes for the same objects, and SHALL accept the save settings
of `save`. Reading the document as the same type SHALL give an equal value, unless the value is in a circle, the document nests
deeper than the load settings allow, or a name that `save` generated becomes the name of an object that had none.

#### Scenario: Round trip
- **WHEN** a `Task` that uses every member is written and read again
- **THEN** the result has equal members, and writing it gives the same text

#### Scenario: Deep value
- **WHEN** 5 000 tasks, each inside the one before, are written and read again with a `max_depth` of 10 000 on wasm, wasm-gc, js and native
- **THEN** the result has them all and the stack does not overflow

#### Scenario: Value that XAML cannot hold
- **WHEN** a `Task` whose title has the character U+0001 is written
- **THEN** writing fails with the error that `save` gives for it

### Requirement: Members of an object

A codec of a struct SHALL name the members of its XAML type, each with the function that reads it from a value, and SHALL
create a value from all members together. Names of members and their types SHALL be given once. A document MAY give a member
as an attribute or as a property element, as for any XAML type.

#### Scenario: Property element
- **WHEN** `<Task xmlns="urn:tasks"><Task.Title>Release</Task.Title></Task>` is read
- **THEN** the title is `"Release"`

#### Scenario: Unknown member
- **WHEN** `<Task xmlns="urn:tasks" Titel="Release"/>` is read
- **THEN** reading fails with an error that names `Titel` and `Task` and has the source range of the attribute

#### Scenario: Text that does not convert
- **WHEN** `<Task xmlns="urn:tasks" Title="a" Done="maybe"/>` is read
- **THEN** reading fails with an error that names `Done` and has the source range of `maybe`

### Requirement: Required members and defaults

A member without a default SHALL be required: a document without it SHALL be an error with the source range of the object. A
member with a default SHALL get it when the document does not give the member, and SHALL be left out when a written value
equals it.

#### Scenario: Missing member
- **WHEN** `<Task xmlns="urn:tasks" Title="a"><Task Done="True"/></Task>` is read
- **THEN** reading fails with an error that names `Title` and `Task` and has the source range of the inner start tag

#### Scenario: Member without a default
- **WHEN** a `Task` with an empty title is written
- **THEN** the document has `Title=""`

#### Scenario: Default left out
- **WHEN** one `Task` is done and one is not
- **THEN** only the first has `Done`

### Requirement: Optional members

An optional value SHALL be null in XAML when it is none. An optional member without a default SHALL have the default none.

#### Scenario: Optional member left out
- **WHEN** `<Task xmlns="urn:tasks" Title="a"/>` is read and written
- **THEN** `After` is none and the document has no `After`

#### Scenario: None where the default is a value
- **WHEN** an optional `Int` member `Limit` has the default 5, and a value with none is written and read again
- **THEN** the document has `Limit="{x:Null}"` and the result has none

#### Scenario: Null for a member that is not optional
- **WHEN** `Done="{x:Null}"` is read
- **THEN** reading fails with an error that names `Done` and has the source range of the value

### Requirement: Lists

A list member SHALL hold the items of its property element, or of the element itself when it is the content of the type, in
document order. A list without items SHALL be empty when the document does not give it, and SHALL be left out when written.

#### Scenario: List of texts
- **WHEN** `<Task.Tags><x:String>a</x:String><x:String>b</x:String></Task.Tags>` is in a `Task`
- **THEN** its tags are `"a"` and `"b"`, and writing it gives the same property element

#### Scenario: List of optional values
- **WHEN** a list of optional `Int` values with 1 and none is written and read again
- **THEN** the document has `<x:Int32>1</x:Int32>` and `<x:Null/>`, and the result has an equal list

#### Scenario: Item of another type
- **WHEN** `<Task.Tags><Task Title="a"/></Task.Tags>` is in a `Task`
- **THEN** reading fails with an error that names the type `Task` and has the source range of the item

### Requirement: Maps

A map member SHALL hold the entries of its property element, each under its `x:Key`, in document order. The keys SHALL be of a
type that one text can hold: a primitive, an enumeration or a type with a text form.

#### Scenario: Map from text to numbers
- **WHEN** `<Task.Owners><x:Int32 x:Key="ann">3</x:Int32></Task.Owners>` is in a `Task`
- **THEN** its owners have 3 for `"ann"`, and writing it gives the same property element

#### Scenario: Entry without a key
- **WHEN** an entry of `Owners` has no `x:Key`
- **THEN** reading fails with an error that has the source range of the entry

#### Scenario: Key that is there twice
- **WHEN** two entries of `Owners` have the key `"ann"`
- **THEN** reading fails with an error that names `"ann"` and has the source range of the second entry

### Requirement: Primitive values

`Bool`, `Byte`, `Int16`, `Int32`, `Int64`, `Float`, `Double`, `Char`, `String`, `XamlDecimal`, `XamlTimeSpan` and `XamlUri` SHALL
have codecs with the XAML language type of the same meaning and its text.

#### Scenario: Each primitive
- **WHEN** a struct has one member of each of these types and is written and read again
- **THEN** the result has equal members, also for the largest and smallest numbers, NaN and the infinities

#### Scenario: Character beyond one code unit
- **WHEN** a struct with the `Char` U+1F600 is written
- **THEN** writing fails with an error that names the member, because an `x:Char` is one UTF-16 code unit

### Requirement: Enumerations

A codec SHALL be able to name the values of an enum without payloads. A document SHALL give a value by its name, with the text
rules of enumerations registered by hand, as `Enum.Parse` has them.

#### Scenario: Value by name
- **WHEN** `Priority="High"` is read and written
- **THEN** the value is `High`, and the document has `Priority="High"`

#### Scenario: Unknown name
- **WHEN** `Priority="Mid"` is read
- **THEN** reading fails with an error that names `Mid` and `Priority` and has the source range of the value

#### Scenario: Value without a name
- **WHEN** a value that the codec does not name is written
- **THEN** writing fails with an error that names the enumeration

### Requirement: Types with a text form

A codec SHALL be able to give one text for a whole value and to create the value from it. Such values SHALL compare by
equality, so equal ones are never written as references.

#### Scenario: Text in an attribute
- **WHEN** `At="1,2"` is read and written
- **THEN** the value is the point 1, 2, and the document has `At="1,2"`

#### Scenario: Text in a list
- **WHEN** a list of points is written
- **THEN** each item is an element such as `<Point>1,2</Point>`, and reading gives an equal list

#### Scenario: Text that the type does not take
- **WHEN** `At="1"` is read and the function of the codec raises an error
- **THEN** reading fails with an error that has the message of that error and the source range of the value

### Requirement: Choices

A codec SHALL be able to choose between described types by the XAML type of the object, so a member or list can hold different
elements. Each case SHALL have its own XAML types.

#### Scenario: List of different elements
- **WHEN** `<Group xmlns="urn:shapes"><Circle Radius="1.5"/><Group/></Group>` is read as a `Shape` and written
- **THEN** the value is the case of `Group` with a case of `Circle` and a case of `Group`, and the document has the same elements

#### Scenario: Text case
- **WHEN** a member of type `Shape` is given as the attribute text `hi`
- **THEN** the value is the text case with `"hi"`

#### Scenario: Object that no case takes
- **WHEN** a described type of no case stands where a `Shape` is expected
- **THEN** reading fails with an error that names the type

### Requirement: Names and references

A codec SHALL be able to declare a text member as the name of its objects. `x:Reference` SHALL give the value of the named
object, also when it comes later in the document. All places SHALL hold the same value, and a value that is in several places
SHALL be written once and referenced elsewhere, as `save` does.

#### Scenario: Reference to a later object
- **WHEN** a task has `After="{x:Reference docs}"` and the next task has the `Id` `"docs"`
- **THEN** `After` is physically equal to the next task

#### Scenario: Chain of references
- **WHEN** each of 100 000 sibling tasks has the next one in `After`, and the document is read on wasm, wasm-gc, js and native
- **THEN** reading gives them all and the stack does not overflow

#### Scenario: Shared value without a name
- **WHEN** one `Task` without an id is in two places of a written value
- **THEN** the document has it once with the `x:Name` `__ReferenceID0` and a reference in the other place
- **AND** reading it gives one `Task` in both places, whose id is `"__ReferenceID0"`

#### Scenario: Unknown name
- **WHEN** `After="{x:Reference nobody}"` is read and no object has that name
- **THEN** reading fails with an error that names `nobody` and has the source range of the reference

### Requirement: Circles of references

Reading a document in which a value needs itself SHALL be an error that names the type of an object in the circle and has the source
range of its start tag. Reading SHALL NOT loop or return a value with a part missing.

#### Scenario: Object that refers to itself
- **WHEN** a task with the `Id` `"a"` has `After="{x:Reference a}"`
- **THEN** reading fails with an error that names `Task` and says that it needs itself

#### Scenario: Two objects that refer to each other
- **WHEN** the tasks `a` and `b` have each other in `After`
- **THEN** reading fails with the same kind of error

### Requirement: Checks of a value

The function that creates a value SHALL be able to reject the members, and reading SHALL then fail with its error. The error
SHALL have the source range of the object's start tag, also when the object refers to a later one.

#### Scenario: Range that is the wrong way round
- **WHEN** the codec of `Range` raises the error "the end is before the start" and `<Range Start="2" End="1"/>` is read
- **THEN** reading fails with an error that has this message and the source range of the element's start tag

### Requirement: Wrong descriptions

A description that cannot work SHALL be an error of every `from_text` and `to_text` that uses it, also when the document has no
object of the type. The error SHALL name the type and the problem.

#### Scenario: Two members with one name
- **WHEN** the codec of a type declares the member `Title` twice
- **THEN** `from_text` fails with an error that names the type and `Title`

#### Scenario: Two types with one name
- **WHEN** a type reaches two types whose keys have the same namespace and name
- **THEN** `from_text` fails with an error that names the XAML type

#### Scenario: Optional of an optional
- **WHEN** a member has the type `Int??`
- **THEN** `from_text` fails with an error that names the member, because XAML has one null

#### Scenario: Map keys without a text
- **WHEN** a map member has keys of a struct type without a text form
- **THEN** `from_text` fails with an error that names the member

#### Scenario: Cases that cannot be told apart
- **WHEN** two cases of a choice have the same XAML type
- **THEN** `from_text` fails with an error that names the XAML type

### Requirement: Objects found again by their values

Writing SHALL find objects again by the values of their primitive and enumeration members, so that objects with different values
need no comparison with each other. Objects with equal values SHALL give the same document, in a longer time.

#### Scenario: Objects with different titles
- **WHEN** a `Task` with 100 000 tasks of different titles is written and read again on wasm, wasm-gc, js and native
- **THEN** the result has them all, and no title is compared with every other one

#### Scenario: Objects with equal members
- **WHEN** a `Task` has two different tasks with equal members
- **THEN** the document has both in full, without a reference

### Requirement: Cases with members

A choice SHALL be able to have a case that is an element of its own: the case has a XAML name, its values are members, and a function
creates it from them. Members of a case SHALL have the same rules as those of a struct. In the scenarios `Figure` is an enum in
`urn:figures` with the cases `Circle(radius~ : Double)`, `Group(Array[Figure])` with its list as content, and `Empty`.

#### Scenario: Case with a value
- **WHEN** `<Group xmlns="urn:figures"><Circle Radius="1.5"/></Group>` is read as a `Figure` and written
- **THEN** the value is `Group([Circle(radius=1.5)])`, and the document is the same

#### Scenario: Member that is missing
- **WHEN** `<Circle xmlns="urn:figures"/>` is read as a `Figure`
- **THEN** reading fails with an error that names `Radius` and `Circle` and has the source range of the element

#### Scenario: One case in two places
- **WHEN** one `Circle` value is twice in a written group
- **THEN** the document has it once with a reference in the other place, and reading gives one value in both places

#### Scenario: Case that nests deeply
- **WHEN** 5 000 groups, each inside the one before, are written and read again with a `max_depth` of 10 000 on wasm, wasm-gc, js and native
- **THEN** the result has them all and the stack does not overflow

#### Scenario: Case with the name of another type
- **WHEN** a case and a described struct have the same namespace and name in one document
- **THEN** `from_text` fails with an error that names the XAML type

### Requirement: Cases without values

A choice SHALL be able to have a case without values, which is an element without members. Such a case SHALL never be written as a
reference.

#### Scenario: Empty case in two places
- **WHEN** a group with two `Empty` is written and read again
- **THEN** the document has `<Empty/>` twice, and the result has both

#### Scenario: Empty case as a default
- **WHEN** a member of the type `Figure` has the default `Empty`, and a value with `Empty` is written
- **THEN** the document does not have the member, and reading it gives `Empty`

#### Scenario: Content in an empty case
- **WHEN** `<Empty xmlns="urn:figures">a</Empty>` is read as a `Figure`
- **THEN** reading fails with an error that names `Empty`
