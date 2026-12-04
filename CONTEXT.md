# XAML for MoonBit

These terms name the parts of the XAML model. They follow [MS-XAML-2017] and System.Xaml where
those apply. A MoonBit difference is stated with the term.

## Language

**XAML document**:
XML text that describes a tree of objects, their members and their values.

**XAML node stream**:
A flat sequence of XAML nodes that describes the same object tree as a XAML document, without XML syntax.
Readers produce it and writers consume it.
_Avoid_: Token stream, event stream

**XAML node**:
One item of a node stream: namespace declaration, start object, get object, end object, start member,
end member or value.

**XAML reader**:
A source of a XAML node stream. A XAML text reader reads a XAML document; an object reader reads an
existing object graph.

**XAML writer**:
A sink for a XAML node stream. A XAML text writer writes a XAML document; an object writer constructs
an object graph.

**XAML schema context**:
The set of registered XAML types, members, directives and namespace mappings that a reader or writer
uses to give meaning to names. MoonBit has no runtime reflection, so every entry comes from an
explicit registration.
_Avoid_: Type system, reflection context

**XAML type**:
A registered type that XAML can name. It has a XAML namespace, a name, members, an optional content
property and its constructors.

**Preferred namespace**:
The one XAML namespace that gives a type its identity, chosen from the namespaces that name it.
Every other namespace of the type names the same type.

**XAML member**:
A property, an attached property, an event, an attached event or a directive. Events and attached
events take handlers through an event adder instead of a value through a setter.
_Avoid_: Field, attribute

**Directive**:
A member of the XAML language or XML namespace that no type declares, such as `x:Key`, `x:Name` or
`xml:lang`.

**Markup extension**:
A value in attribute syntax between braces, such as `{Binding Path}`, that a writer evaluates to a value.

**Service context**:
The services that a markup extension or type converter receives while a document is loaded or saved,
such as the schema context, the target object and member, type and prefix resolution and the name
resolver.
_Avoid_: Service provider, markup context

**Type converter**:
A registered conversion of a XAML type or member between text, or another value, and values of that
type, used when a document is loaded or saved.
_Avoid_: Value converter

**Value serializer**:
A registered conversion of values of a XAML type or member to and from text, used to decide whether
and how a value is saved as text.

**Codec**:
A description of a MoonBit type from which its values are read from XAML documents and written as them. The trait `Xaml` gives the
codec of a type. A type with one is a described type, in contrast to a type that is registered by hand.
_Avoid_: Format, serializer

**Codec key**:
The XAML name and the identity of a described type (`XamlKey`), which a program makes once.

**Codec generator**:
The program `moonrockz/xaml-codegen`, which reads the attributes of MoonBit types and writes their codecs.
_Avoid_: Derive, macro

**Case element**:
The XAML element that stands for one case of an enum, with the values of the case as its members.

**Inline case**:
A case of an enum that is written as the element or text of the one value that it holds.

**Loading object**:
What stands for a described value while its document is read. It collects the members, from which the value is created at the end of
the object.

**Name scope**:
The set of names of the objects in one part of an object tree, in which `x:Name` registers an object
and `x:Reference` finds it. The root has one; a type can give its objects their own.

**Markup compatibility**:
The rules for ignorable namespaces, alternate content and namespace subsumption that let a document
use namespaces a reader does not know.

**Dependency object**:
An object whose property values are stored and resolved by the dependency property system instead of fields.

**Dependency property**:
An identity, registered once per owner type, for a property that a dependency object resolves.
It has a name, an owner type, a value type and metadata.

**Property metadata**:
The default value, the change and coercion callbacks and the metadata options of a dependency property for one owner type.
Metadata for a derived type takes what it does not have from that of its base type.

**Metadata option**:
A part of the property metadata that says how a property takes part in the logical tree: `inherits`, whether elements inherit
its value, and `logical_content`, which element in its value is a logical child.

**Property registry**:
The set of owner types and dependency properties that can be used together. A process has a default one.

**Owner type**:
A registered type of dependency objects, which owns the names of its properties. It can derive from another one.

**Linked type**:
A XAML type whose objects have a dependency object. It names an owner type, or has that of its base type.
_Avoid_: Mapped type

**Property conversion**:
The XAML type of the values of a dependency property in documents, and how these values become those of the property and back.

**Element**:
A dependency object that can have a place in the logical tree, because its owner type is an element type.
_Avoid_: Node, control

**Logical tree**:
The elements with their logical parents and logical children, which the controls that contain them set.
_Avoid_: Visual tree, element hierarchy

**Routed event**:
An identity, registered once per owner type, for something that happens to an element and of which handlers on other elements
hear too. It has a name, an owner type, a routing strategy and the type of its data.

**Routing strategy**:
On which elements the handlers of a routed event run, and in which order: from the element that raises it to the root (bubble), from
the root to the element (tunnel), or only on the element (direct).

**Attached event**:
A routed event as a member of elements whose types have nothing to do with its owner type, such as `Button.Click` on a panel.

**Handler table**:
The handlers that the event members of a document can name, each with the type of data that it takes.
_Avoid_: Code-behind

**Route parent**:
The next element on the route of an event to the root, which is the logical parent.

**Property path**:
The names of the steps from a value to another one, such as `Child.Width` or `Items[0]`.
_Avoid_: Binding path

**Segment**:
One step of a property path: the name of a property, a member of an owner type or an indexer.

**Type-qualified segment**:
A segment such as `(Grid.Row)`, which names the owner type of its member.

**Declaring owner**:
The owner type on which the member of a type-qualified segment was registered, whichever type the path names.

**Indexer argument**:
A text between the brackets of an indexer, which can have a type, such as `(sys:Int32)42`.

**Value key**:
The run-time identity of a value type, which wraps a value as one of unknown type and reads it back.

**Local value**:
The value that code or a document set on one dependency object for a dependency property.

**Current value**:
A value that replaces the local, inherited or default value until the next one is set, cleared or inherited, without being a
new local value. A control uses it for changes of its own.

**Inherited value**:
The effective value of the nearest logical ancestor on which the property inherits. An element without a local value uses it.
An ancestor with only the default value gives none.
_Avoid_: Ambient value

**Effective value**:
The value that a dependency object returns for a dependency property after value precedence,
coercion and the default value are applied.
