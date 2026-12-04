# xaml-name-scopes Specification

## Purpose
Defines XAML name scopes while loading: registering named objects with `x:Name` or a `Name` alias in
the nearest enclosing name scope, and resolving `x:Reference`, including forward references, in the
style of System.Xaml `INameScope`, `IXamlNameResolver` and `XamlObjectWriter`.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`.

## Requirements

### Requirement: Named objects

The object writer SHALL register each object that has an `x:Name` directive in the nearest enclosing
name scope, also a value such as an `x:Int32`. The name of a markup extension SHALL name the extension
and not the value that it provides, as `XamlObjectWriter.WriteEndObject` does. The load result SHALL
give access to the objects of the root name scope by name.

#### Scenario: Find a named object
- **WHEN** a document contains `<Button x:Name="ok"/>` inside a panel and is loaded
- **THEN** the load result returns that `Button` object for the name `ok`

#### Scenario: Named value
- **WHEN** a panel holds `<x:Int32 x:Name="n">5</x:Int32>` in its `Tags` and then `<Label Target="{x:Reference n}"/>` as a child
- **THEN** the `Target` setter of the `Label` receives 5, and the root name scope returns 5 for `n`

#### Scenario: Named markup extension
- **WHEN** the `Tag` of a `Label` holds `<x:Array x:Name="items" Type="x:String"/>` and a later `Label` has `Tag="{x:Reference items}"`
- **THEN** the first `Tag` is the empty list and the second is the `x:Array` extension object

#### Scenario: Unknown name
- **WHEN** the load result is asked for the name `cancel` and no object has it
- **THEN** it returns no object

### Requirement: Root name scope

The root scope SHALL be the root instance's own scope when its runtime type registers lookup and register
operations, else the scope in the name-scope property of the root element's type, else a new one, as
System.Xaml `ObjectWriterContext.HuntAroundForARootNameScope` selects it. The writer SHALL use that
scope's operations, so a scope that holds names already keeps them.

#### Scenario: Prepopulated scope
- **WHEN** `Page` registers lookup and register operations for its instance scope, a supplied root `Page` already holds `header` in that scope, and `<Page><Button x:Name="ok"/></Page>` is loaded
- **THEN** the writer registers `ok` through the `Page`'s register operation, and the scope returns both `header` and `ok`

#### Scenario: Idempotent registration through the scope
- **WHEN** `<Page><Button x:Name="ok"/></Page>` is loaded into that supplied root, and the `Page`'s register operation is then called with the same `Button` and `ok` again
- **THEN** the registration succeeds and the scope still holds one entry for `ok`

#### Scenario: References to names that the scope held before
- **WHEN** `<Page><Label Target="{x:Reference header}"/><Label Target="{x:Reference later}"/><Button x:Name="later"/></Page>` is loaded into that supplied root
- **THEN** the first `Target` is the object that the scope held as `header`, and the second is the `Button`

#### Scenario: Name that the scope holds for another object
- **WHEN** `<Page><Button x:Name="header"/></Page>` is loaded into that supplied root
- **THEN** loading fails with a duplicate-name error that names `header`

#### Scenario: Scope created by the writer
- **WHEN** `<Panel><Button x:Name="ok"/></Panel>` is loaded and `Panel` is not a name scope
- **THEN** the load result has a root name scope that returns the `Button` for `ok`

### Requirement: Name-scope property

The name-scope property of a type SHALL be used at the root only; below it an object without scope
operations of its own uses the enclosing scope. An empty property SHALL receive a new default scope, an
object of the built-in type `NameScope` of `urn:moonrockz:xaml`, when the root scope is first needed and
at the latest at the end of the root. A value whose type has no scope operations SHALL be an error that
names the member and the value's type.

#### Scenario: Scope property of the root
- **WHEN** `Page` registers the name scope property `NameScope`, which is empty, and `<Page><Button x:Name="ok"/></Page>` is loaded
- **THEN** a new scope is stored in `NameScope` of the `Page`, and it returns the `Button` for `ok`

#### Scenario: Scope in the property
- **WHEN** the constructor of `Page` stores a `NameScope` that holds `header` in that property, and the same document is loaded
- **THEN** the property keeps its scope, which returns both `header` and `ok`

#### Scenario: Scope property of the derived type
- **WHEN** only `MainPage` registers a name-scope property, and `<Page><Button x:Name="ok"/></Page>` is loaded with a root object of `MainPage`
- **THEN** the property stays empty, and the load result has a root name scope that returns the `Button` for `ok`

#### Scenario: Scope property below the root
- **WHEN** `<Panel><local:Part x:Name="part"><Button x:Name="ok"/></local:Part></Panel>` is loaded and `Part` has an empty name-scope property
- **THEN** the root name scope has both `part` and `ok`, and the property of `Part` stays empty

#### Scenario: Value that is not a name scope
- **WHEN** the name-scope property of the root `Page` holds the text `"scope"`
- **THEN** loading fails with an error that names the property and `x:String`

### Requirement: Valid names

`x:Name` and its alias SHALL require a nonempty name that is valid under System.Xaml's
`NameValidationHelper` rules. A missing or empty `x:Reference` name SHALL be an error. Each error SHALL
name the value and its source span when available, else the node index.

#### Scenario: Invalid name
- **WHEN** `<Button x:Name="1st"/>` is loaded
- **THEN** loading fails with an error that names `"1st"` and covers the `x:Name` value

#### Scenario: Modifier letter in a name
- **WHEN** `<Button x:Name="aʰ"/>` is loaded, where `ʰ` is U+02B0, a modifier letter
- **THEN** loading succeeds and the root name scope returns the `Button` for `aʰ`

#### Scenario: Empty reference
- **WHEN** `<Label Target="{x:Reference}"/>` is loaded
- **THEN** loading fails with an error that names `Reference` and covers `{x:Reference`

### Requirement: Nested name scopes

An object whose type registers scope operations is a name scope and SHALL own the names of its
descendants. The name of a name scope object below the root SHALL be registered in the enclosing name
scope, as System.Xaml `XamlObjectWriter.RegisterName` does. The name of the root object SHALL be
registered in the root scope, also when the root is a name scope itself, as MAUI and Avalonia do.

#### Scenario: Name inside a nested scope
- **WHEN** a root `Window` contains `<local:Card x:Name="card"><Button x:Name="ok"/></local:Card>` and `Card` is a name scope
- **THEN** the root name scope has `card` and not `ok`, and the name scope of the `Card` has `ok`

#### Scenario: Named root name scope
- **WHEN** `<local:Card x:Name="card"><Button x:Name="ok"/></local:Card>` is loaded as the document
- **THEN** the root name scope has both `card` and `ok`

#### Scenario: Scope object named like its child
- **WHEN** `Card` is a name scope, both `Card` and `Button` register a readable and writable `Name` alias for `x:Name`, and a root `Window` contains `<local:Card x:Name="a"><Button x:Name="a"/></local:Card>`
- **THEN** loading succeeds: `a` names the `Card` in the root scope and the `Button` in the scope of the `Card`

### Requirement: Duplicate names

Registering a name that the name scope already has for a different object SHALL be a load error that
names the name and the source range of the second registration, as WPF reports a duplicate name in one
scope. A default scope SHALL accept the same object again under its name; two values are never the
same object, also when they are equal.

#### Scenario: Two objects with one name
- **WHEN** a panel contains `<Button x:Name="ok"/>` and `<Label x:Name="ok"/>`
- **THEN** loading fails with an error that names `ok` and covers the second `x:Name`

#### Scenario: One name in two scopes
- **WHEN** two `Card` name scopes each contain `<Button x:Name="ok"/>`
- **THEN** loading succeeds

#### Scenario: Same object registered twice
- **WHEN** the register operation of a default scope that holds the `Button` as `ok` is called with that `Button` and `ok` again
- **THEN** the registration succeeds and the scope still holds one entry for `ok`

#### Scenario: Equal values with one name
- **WHEN** one scope holds `<x:Int32 x:Name="n">5</x:Int32>` twice
- **THEN** loading fails with an error that names `n` and covers the second `x:Name`

### Requirement: Name alias

When a type registers a member as its `x:Name` alias, setting that member SHALL register the object as
`x:Name` does, and an `x:Name` directive SHALL also set that member. The member SHALL be set before the
name is registered. Setting both on one object, also to one name, SHALL be a load error that names the
object's type and the member.

#### Scenario: Name member registers
- **WHEN** `Button` has the `x:Name` alias `Name` and `<Button Name="ok"/>` is loaded
- **THEN** the root name scope returns the `Button` for `ok`

#### Scenario: x:Name sets the alias
- **WHEN** `<Button x:Name="ok"/>` is loaded
- **THEN** the `Name` setter of the `Button` receives `"ok"`, and then the `Button` is registered as `ok`

#### Scenario: Name that comes late
- **WHEN** the converter of the alias member returns a token for `ok`, which follows in the document, and gives `"b"` in its second run
- **THEN** the member is set to `"b"`, and then the object is registered as `b`

#### Scenario: Both set
- **WHEN** `<Button Name="a" x:Name="b"/>` is loaded
- **THEN** loading fails with an error that names `Button` and `Name`

### Requirement: References by name

While loading, `{x:Reference name}` and the element form with `Name` SHALL search outward from the
reference's scope and select the first scope that registers the name, as System.Xaml
`ObjectWriterContext.ResolveName` does. If that target is off the writer stack and its initialization
has completed, the reference SHALL resolve to it; otherwise the writer SHALL keep a fix-up for that
lookup in the reference's saved scope chain and SHALL NOT fall back to an outer scope.

#### Scenario: Backward reference
- **WHEN** a panel contains `<Button x:Name="ok"/>` and then `<Label Target="{x:Reference ok}"/>`
- **THEN** the `Target` setter of the `Label` receives the `Button`

#### Scenario: Fix-up in its own scope chain
- **WHEN** a `Card` name scope holds `<Label Target="{x:Reference ok}"/>`, and later a sibling `Card` scope holds `<Button x:Name="ok"/>`
- **THEN** the reference does not resolve to the `Button` in the sibling scope, and loading fails with the unresolved name `ok`

#### Scenario: Inner name shadows an initialized outer name
- **WHEN** `<Panel><Label x:Name="a"/><local:Card><Panel x:Name="a"><Button Tag="{x:Reference a}"/></Panel></local:Card></Panel>` is loaded, `Card` is a name scope, `Panel` registers initialization callbacks, and the outer `Label` is initialized when the reference is read while the inner `Panel` is still on the writer stack
- **THEN** the reference keeps a fix-up instead of taking the outer `Label`, and at the end of the load `Tag` receives the inner `Panel` before the inner `Panel`'s deferred end callback runs, because the end of the load assigns direct fix-ups before it runs pending end callbacks, as `XamlObjectWriter.CompleteNameReferences` does

### Requirement: Forward references

An `x:Reference` that keeps a fix-up SHALL use a direct token that names one name and is assigned
without evaluating the extension again, as System.Xaml's `canAssignDirectly` token. At end of load,
remaining direct fix-ups SHALL be assigned to registered targets in their saved scope chains. Pending
references are allowed in collection items and dictionary keys, with adds queued as
`xaml-object-construction` defines.

#### Scenario: Reference to an ancestor
- **WHEN** `<Panel x:Name="root"><Label Target="{x:Reference root}"/></Panel>` is loaded
- **THEN** the `Panel` is on the writer stack when the reference is read, so the reference keeps a fix-up, and at the end of the load the `Target` setter of the `Label` receives the `Panel`

#### Scenario: Reference to itself
- **WHEN** `<Panel><Label x:Name="me" Target="{x:Reference me}"/></Panel>` is loaded
- **THEN** the `Target` setter of the `Label` receives that `Label` at the end of the load

#### Scenario: Mutual sibling references
- **WHEN** a panel contains `<Label x:Name="a" Target="{x:Reference b}"/>` and then `<Label x:Name="b" Target="{x:Reference a}"/>`
- **THEN** loading succeeds, each `Target` receives the other `Label`, and no cycle error is reported

#### Scenario: Forward reference
- **WHEN** a panel contains `<Label Target="{x:Reference ok}"/>` and then `<Button x:Name="ok" Content="OK"/>`
- **THEN** the load succeeds and the `Target` setter of the `Label` receives the `Button` after its `Content` is set

#### Scenario: Forward reference as a collection item
- **WHEN** `<Panel><Panel.Tags><x:Reference Name="ok"/><x:String>b</x:String></Panel.Tags><Button x:Name="ok"/></Panel>` is loaded and `Tags` is a collection
- **THEN** the `Tags` items are the `Button` and then `"b"`, in document order

### Requirement: Time of fix-ups

A fix-up SHALL be assigned when its target leaves the writer stack with its initialization completed,
before the writer takes the next node. When that was the last fix-up that an object off the stack waits
for, the object SHALL run its queued adds and its end callback at once and then complete the fix-ups
that wait for it, as `XamlObjectWriter.TriggerNameResolution` does.

#### Scenario: Before the next sibling
- **WHEN** a panel contains `<Label x:Name="a" Target="{x:Reference b}"/>`, `<Label x:Name="b"/>` and `<Label x:Name="c"/>`, and `Label` records its callbacks and its setter
- **THEN** the record is `a` begin, `b` begin, `b` end, `Target` of `a` set to `b`, `a` end, `c` begin, `c` end

#### Scenario: Chain of references
- **WHEN** `b` in that panel has `Target="{x:Reference c}"`
- **THEN** the record is `a` begin, `b` begin, `c` begin, `c` end, `Target` of `b` set to `c`, `b` end, `Target` of `a` set to `b`, `a` end

### Requirement: Markup extensions that wait for references

A markup extension whose members or items hold unresolved references SHALL be evaluated when they are
resolved, after its end callback, as `XamlObjectWriter.Logic_DeferProvideValue` defers it. Extensions
that wait for objects which wait for the values of those extensions SHALL fail the load at its end with
an error that names the extension types and states the cycle, as `ThrowProvideValueCycle` does.

#### Scenario: Array with a forward reference
- **WHEN** the `Tag` of a `Label` holds `<x:Array Type="x:Object"><x:Reference Name="ok"/><x:String>s</x:String></x:Array>`, and `<Button x:Name="ok"/>` follows the `Label`
- **THEN** the `Tag` setter runs once, after the `Button` is complete, and receives a list of the `Button` and `"s"`

#### Scenario: Two arrays in a cycle
- **WHEN** the `Tag` of the `Label` named `a` holds an `x:Array` with a reference to `b`, and the `Tag` of the `Label` named `b` holds an `x:Array` with a reference to `a`
- **THEN** loading fails with an error that names `ArrayExtension`, the type of `x:Array`, and states the cycle, and no `Tag` is set

#### Scenario: Array that refers to an ancestor
- **WHEN** the `Tag` of a `Label` inside the root `Panel` named `root` holds an `x:Array` with a reference to `root`
- **THEN** loading fails with the cycle error, because the `Panel` is complete only after the value of the array is set

### Requirement: Unresolved references

Direct references whose names are not registered in their scope chain when the load ends SHALL fail
the load with one error that names each such name with the line and column of its reference, or its node
index when there is no span, as System.Xaml reports `UnresolvedForwardReferences`, before
initialization completes. The error SHALL cover the first of these references.

#### Scenario: Missing name
- **WHEN** `<Label Target="{x:Reference nobody}"/>` is loaded and no object is named `nobody`
- **THEN** loading fails with an error that names `nobody` and covers `{x:Reference`

#### Scenario: Two missing names
- **WHEN** a panel contains `<Label Target="{x:Reference a}"/>` and `<Label Target="{x:Reference b}"/>` and neither name exists
- **THEN** loading fails with one error that names `a` and `b`, each with the line and column of its reference, and covers `{x:Reference` of `a`

### Requirement: Name resolver for extensions

The service context SHALL give extensions and converters a name resolver that returns the object or
value for a name once it is fully initialized, and until then nothing, and a re-evaluation token, which
waits until each of its names completes after it. After direct fix-ups at end of load, remaining producers SHALL rerun in their
saved context with token creation disabled; lookup then also returns objects that are not fully
initialized and reports that, as `ObjectWriterContext.ResolveName` does.

#### Scenario: Extension returns a fix-up token
- **WHEN** a registered extension asks the name resolver for `ok` before `ok` is registered and returns the fix-up token
- **THEN** the object writer evaluates the extension again after the object named `ok` is complete and assigns the value it then gives to the target member

#### Scenario: Token for several names
- **WHEN** a registered extension asks for `a` and `b`, neither registered yet, and returns one fix-up token for both, and `a` is registered before `b`
- **THEN** the object writer evaluates the extension again only after both `a` and `b` are complete

#### Scenario: Token for a complete object
- **WHEN** an extension returns a token for `ok`, and the object named `ok` is complete already
- **THEN** the extension runs again only at the end of the load, because `ok` does not complete a second time

#### Scenario: Token request after the document ends
- **WHEN** the extension waits for `nobody`, which is never registered
- **THEN** the object writer evaluates it once more at the end of the load with token creation disabled, its token request returns nothing, and its result or error decides the load

#### Scenario: Blocking cycle
- **WHEN** a panel contains `<Label x:Name="a" Tag="{local:Hold Item={x:Reference b}}"/>` and `<Label x:Name="b" Tag="{local:Hold Item={x:Reference a}}"/>`, so that no `HoldExtension` can complete its first evaluation
- **THEN** both `Item` members are set, and then loading fails with an error that names `HoldExtension` and states the cycle

### Requirement: Repeated evaluation

A producer that returns a token SHALL run again with the target, parents, prefixes, root object, base URI
and name scope of its first run, and its error SHALL have the range of the first one. It MAY return another
token. The end callback of an extension and its arguments SHALL NOT run again. A converter of an
initialization text SHALL run again with the same text; the object that it then gives gets the name of its
element and no end callback, as in `XamlObjectWriter.ProcessNameFixup_Reparse`.

#### Scenario: Second token
- **WHEN** an extension asks for `a`, waits for it, then asks for `b` and returns a second token, and both names follow in the document
- **THEN** it runs three times, and its third result is assigned

#### Scenario: Converter that waits
- **WHEN** the converter of the member `Target` returns a token for `ok`, which follows in the document
- **THEN** the converter runs again with the same text, target object and target member, and its result is assigned

#### Scenario: Prefix that is declared near the extension
- **WHEN** the element that holds a waiting extension declares `q`, a later element declares `q` as another namespace, and the extension resolves `q` in its second run
- **THEN** it gets the namespace of its own element

#### Scenario: Initialization text that waits
- **WHEN** `<Panel><Panel.Tag><Point x:Name="p">at ok</Point></Panel.Tag><Button x:Name="ok"/></Panel>` is loaded, and the converter of `Point` returns a token for `ok`
- **THEN** `Tag` gets the `Point` of the second run, `p` names it, and the end callback of `Point` does not run

### Requirement: Tokens at the root and in keys

A token that an extension at the root or the converter of a root initialization text returns SHALL wait for
the end of the load, when the producer runs again; a token SHALL NOT be a load result. A token that the
converter of an `x:Key` text returns SHALL delay the entry as one from an extension does (deliberate
difference 36).

#### Scenario: Extension at the root
- **WHEN** an extension at the root returns a token for `nobody`, and gives `"none"` when no token is available
- **THEN** the load result is `"none"`

#### Scenario: Key converter
- **WHEN** the converter of the key type returns a token for `ok`, which follows the dictionary in the document
- **THEN** the dictionary gets the entry with the key of the second run

### Requirement: Forward references in directives

An unresolved token, or a value that holds one, in positional parameters or in a directive whose value
the writer uses, other than `x:Key` and the items of a collection, SHALL fail the load with an error that
names the unresolved names and the directive, because the value is used before the named object
exists, as System.Xaml reports `ForwardRefDirectives` and `TransitiveForwardRefDirectives`.

#### Scenario: Forward reference in constructor arguments
- **WHEN** `<Panel><Wrapper><x:Arguments><x:Reference Name="later"/></x:Arguments></Wrapper><Label x:Name="later"/></Panel>` is loaded
- **THEN** loading fails with an error that names `later`, `x:Arguments` and the source range of the reference

#### Scenario: Transitive forward reference in constructor arguments
- **WHEN** `<Panel><Wrapper><x:Arguments><Box Item="{x:Reference later}"/></x:Arguments></Wrapper><Label x:Name="later"/></Panel>` is loaded
- **THEN** loading fails with an error that names `later` and `x:Arguments`

#### Scenario: Backward reference in constructor arguments
- **WHEN** `<Panel><Label x:Name="early"/><Wrapper><x:Arguments><x:Reference Name="early"/></x:Arguments></Wrapper></Panel>` is loaded
- **THEN** the constructor of `Wrapper` receives the `Label`

#### Scenario: Forward reference in a positional parameter
- **WHEN** a panel contains `<Label Tag="{local:Wrap {x:Reference later}}"/>` and then `<Label x:Name="later"/>`
- **THEN** loading fails with an error that names `later` and the positional parameters of `WrapExtension`

#### Scenario: Backward reference in a positional parameter
- **WHEN** a panel contains `<Label x:Name="early"/>` and then `<Label Tag="{local:Wrap {x:Reference early}}"/>`
- **THEN** the constructor of `WrapExtension` receives the first `Label`

### Requirement: Release scope of name services

This release SHALL NOT supply external name scopes to a load, and the name resolver SHALL NOT offer
enumeration of all names or name-resolution completion events, as System.Xaml's
`IXamlNameResolver.GetAllNamesAndValuesInScope` and `OnNameScopeInitializationComplete` do; they are out
of scope. A token request without a result SHALL be the sign that tokens are not available, instead of
`IsFixupTokenAvailable`.

#### Scenario: No enumeration
- **WHEN** an extension inspects its name resolver
- **THEN** the resolver offers lookup, the initialization state and fix-up tokens only
