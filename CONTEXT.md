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
property and a factory.

**XAML member**:
A property, an attached property or a directive of a XAML type.

**Directive**:
A member of the XAML language namespace, such as `x:Key`, `x:Name` or `x:Class`.

**Markup extension**:
A value in attribute syntax between braces, such as `{Binding Path}`, that a writer evaluates to a value.

**Dependency object**:
An object whose property values are stored and resolved by the dependency property system instead of fields.

**Dependency property**:
An identity, registered once per owner type, for a property that a dependency object resolves.
It has a name, an owner type, a value type and metadata.

**Property metadata**:
The default value and the change and coercion callbacks of a dependency property for one owner type.

**Effective value**:
The value that a dependency object returns for a dependency property after value precedence,
coercion and the default value are applied.
