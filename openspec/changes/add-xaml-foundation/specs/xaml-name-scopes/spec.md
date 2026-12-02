## Purpose

Defines XAML name scopes while loading: registering named objects with `x:Name` or a `Name` alias in
the nearest enclosing name scope, and resolving `x:Reference`, including forward references, in the
style of System.Xaml `INameScope`, `IXamlNameResolver` and `XamlObjectWriter`.

Unless a scenario says otherwise, the root element of each fixture declares `xmlns="urn:ui"`,
`xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"` and `xmlns:local="urn:local"`.

## ADDED Requirements

### Requirement: Named objects

The object writer SHALL register each object that has an `x:Name` directive in the nearest enclosing
name scope. The load result SHALL give access to the objects of the root name scope by name.

#### Scenario: Find a named object
- **WHEN** a document contains `<Button x:Name="ok"/>` inside a panel and is loaded
- **THEN** the load result returns that `Button` object for the name `ok`

#### Scenario: Unknown name
- **WHEN** the load result is asked for the name `cancel` and no object has it
- **THEN** it returns no object

### Requirement: Root name scope

A type MAY register access to its instance name scope (lookup and register operations) or name a
name-scope property (an instance or attached member). The root scope SHALL be the root instance's own
scope, else the scope in its name-scope property (a new default scope is assigned when it is empty),
else a scope the writer creates, as System.Xaml `ObjectWriterContext` selects it. The writer SHALL use
that scope's operations.

#### Scenario: Prepopulated scope
- **WHEN** `Page` registers lookup and register operations for its instance scope, a supplied root `Page` already holds `header` in that scope, and `<Page><Button x:Name="ok"/></Page>` is loaded
- **THEN** the writer registers `ok` through the `Page`'s register operation, and the scope returns both `header` and `ok`

#### Scenario: Idempotent registration through the scope
- **WHEN** `<Page><Button x:Name="ok"/></Page>` is loaded into that supplied root, and a name resolver then registers the same `Button` under `ok` again
- **THEN** the registration succeeds and the scope still holds one entry for `ok`

#### Scenario: Scope created by the writer
- **WHEN** `<Panel><Button x:Name="ok"/></Panel>` is loaded and `Panel` is not a name scope
- **THEN** the load result has a root name scope that returns the `Button` for `ok`

#### Scenario: Scope property of the root
- **WHEN** `Page` registers the name scope property `NameScope`, which is empty, and `<Page><Button x:Name="ok"/></Page>` is loaded
- **THEN** a new scope is stored in `NameScope` of the `Page`, and it returns the `Button` for `ok`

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
- **THEN** loading fails with an error that names `x:Reference` and covers the `Target` value

### Requirement: Nested name scopes

An object whose type is a name scope SHALL own the names of its descendants. The name of a name scope
object that is not the root SHALL be registered in the enclosing name scope, and the name of a root
name scope object in its own scope, as System.Xaml `XamlObjectWriter.RegisterName` does.

#### Scenario: Name inside a nested scope
- **WHEN** a root `Window` contains `<local:Card x:Name="card"><Button x:Name="ok"/></local:Card>` and `Card` is a name scope
- **THEN** the root name scope has `card` and not `ok`, and the name scope of the `Card` has `ok`

#### Scenario: Named root name scope
- **WHEN** `<local:Card x:Name="card"><Button x:Name="ok"/></local:Card>` is loaded as the document
- **THEN** the root name scope has both `card` and `ok`

#### Scenario: Scope object named like its child
- **WHEN** `Card` is a name scope, both `Card` and `Button` register a readable and writable `Name` alias for `x:Name`, and a root `Window` contains `<local:Card x:Name="a"><Button x:Name="a"/></local:Card>`
- **THEN** loading succeeds: `a` names the `Card` in the root scope and the `Button` in the scope of the `Card`, and saving and parsing the graph keeps both names

### Requirement: Duplicate names

Registering a name that the name scope already has for a different object SHALL be a load error that
names the name and the source range of the second registration, as WPF reports a duplicate name in one
scope. Registering the same object again under its name SHALL be idempotent.

#### Scenario: Two objects with one name
- **WHEN** a panel contains `<Button x:Name="ok"/>` and `<Label x:Name="ok"/>`
- **THEN** loading fails with an error that names `ok` and covers the second `x:Name`

#### Scenario: One name in two scopes
- **WHEN** two `Card` name scopes each contain `<Button x:Name="ok"/>`
- **THEN** loading succeeds

#### Scenario: Same object registered twice
- **WHEN** a name resolver registers the `Button` named `ok` again under `ok`
- **THEN** the registration succeeds and the scope still holds one entry for `ok`

### Requirement: Name alias

When a type registers a member as its `x:Name` alias, setting that member SHALL register the object as
`x:Name` does, and an `x:Name` directive SHALL also set that member. Setting both on one object SHALL be
a load error that names the object's type and the member.

#### Scenario: Name member registers
- **WHEN** `Button` has the `x:Name` alias `Name` and `<Button Name="ok"/>` is loaded
- **THEN** the root name scope returns the `Button` for `ok`

#### Scenario: x:Name sets the alias
- **WHEN** `<Button x:Name="ok"/>` is loaded
- **THEN** the `Name` setter of the `Button` receives `"ok"`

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

### Requirement: Unresolved references

Direct references whose names are not registered in their scope chain when the load ends SHALL fail
the load with one error that names each such name with the source span of its reference, or its node
index when there is no span, as System.Xaml reports `UnresolvedForwardReferences`, before
initialization completes.

#### Scenario: Missing name
- **WHEN** `<Label Target="{x:Reference nobody}"/>` is loaded and no object is named `nobody`
- **THEN** loading fails with an error that names `nobody` and covers the `Target` value

#### Scenario: Two missing names
- **WHEN** a panel contains `<Label Target="{x:Reference a}"/>` and `<Label Target="{x:Reference b}"/>` and neither name exists
- **THEN** loading fails with one error that names `a` and `b`, each with the range of its reference

### Requirement: Name resolver for extensions

The service context SHALL give extensions and converters a name resolver that returns the object for a
name, reports whether it is fully initialized, and returns a re-evaluation token, which waits for all
its names, for names not yet available. After direct fix-ups at end of load, remaining producers SHALL
rerun in their saved context with token creation disabled; lookup MAY then return objects that are not
fully initialized. A cycle among pending first evaluations SHALL be an error.

#### Scenario: Extension returns a fix-up token
- **WHEN** a registered extension asks the name resolver for `ok` before `ok` is registered and returns the fix-up token
- **THEN** the object writer evaluates the extension again after the object named `ok` is complete and assigns the value it then gives to the target member

#### Scenario: Token for several names
- **WHEN** a registered extension asks for `a` and `b`, neither registered yet, and returns one fix-up token for both, and `a` is registered before `b`
- **THEN** the object writer evaluates the extension again only after both `a` and `b` are complete

#### Scenario: Token request after the document ends
- **WHEN** the extension waits for `nobody`, which is never registered
- **THEN** the object writer evaluates it once more at the end of the load with token creation disabled, its token request returns nothing, and its result or error decides the load

#### Scenario: Blocking cycle
- **WHEN** extension `A` waits for the object named `b`, whose only member waits through extension `B` for the object named `a`, which holds `A`, and neither extension has completed a first evaluation
- **THEN** loading fails with an error that names `a` and `b` as a reference cycle

### Requirement: Forward references in directives

An unresolved token, or an unresolved argument subtree, inside a construction directive such as
`x:Arguments` or `x:FactoryMethod` SHALL fail the load with an error that names the unresolved names and
the directive, because the directive's value is used before the named object exists, as System.Xaml
reports `ForwardRefDirectives`.

#### Scenario: Forward reference in constructor arguments
- **WHEN** `<Panel><Wrapper><x:Arguments><x:Reference Name="later"/></x:Arguments></Wrapper><Label x:Name="later"/></Panel>` is loaded
- **THEN** loading fails with an error that names `later`, `x:Arguments` and the source range of the reference

#### Scenario: Transitive forward reference in constructor arguments
- **WHEN** `<Panel><Wrapper><x:Arguments><Box Item="{x:Reference later}"/></x:Arguments></Wrapper><Label x:Name="later"/></Panel>` is loaded
- **THEN** loading fails with an error that names `later` and `x:Arguments`

#### Scenario: Backward reference in constructor arguments
- **WHEN** `<Panel><Label x:Name="early"/><Wrapper><x:Arguments><x:Reference Name="early"/></x:Arguments></Wrapper></Panel>` is loaded
- **THEN** the constructor of `Wrapper` receives the `Label`

### Requirement: Release scope of name services

This release SHALL NOT supply external name scopes to a load, and the name resolver SHALL NOT offer
enumeration of all names or name-resolution completion events, as System.Xaml's
`IXamlNameResolver.GetAllNamesAndValuesInScope` and `OnNameScopeInitializationComplete` do; they are out
of scope.

#### Scenario: No enumeration
- **WHEN** an extension inspects its name resolver
- **THEN** the resolver offers lookup, the initialization state and fix-up tokens only
