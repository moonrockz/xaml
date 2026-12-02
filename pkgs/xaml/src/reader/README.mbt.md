# moonrockz/xaml/reader

`XamlTextReader` reads a XAML document in a `String` into a XAML node stream, in the style of
System.Xaml `XamlXmlReader`. It resolves names with a `SchemaContext` from `moonrockz/xaml/schema` and
implements the `XamlReader` trait of `moonrockz/xaml/nodes`.

```mbt check
///|
test "read a document" {
  let button = @nodes.XamlTypeName::new("urn:ui", "Button")
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(
        "urn:ui",
        "Button",
        content_property="Content",
      ).add_member("Content", value_type=@schema.object_type),
    )
    .build()
  let reader = @reader.XamlTextReader::new(
    "<Button xmlns=\"urn:ui\">OK</Button>", context,
  )
  let nodes = []
  while reader.read() {
    if reader.node() is Some(node) {
      nodes.push(node)
    }
  }
  assert_eq(nodes, [
    NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
    StartObject(button),
    StartMember(Member(owner=button, name="Content")),
    Value(String("OK")),
    EndMember,
    EndObject,
  ])
  assert_eq(reader.diagnostics().length(), 0)
}
```

`@nodes.transfer` copies the nodes and their spans to a writer.

## Settings

| Argument of `XamlTextReader::new` | Meaning |
| --- | --- |
| `text` | The XAML document |
| `schema_context` | The registered types, members, directives and namespaces |
| `local_scope?` | The scope of `clr-namespace:N` and `clr-namespace:N;assembly=`, which resolve to nothing without it |
| `max_depth?` | How many object elements can be nested, 512 by default |
| `max_extension_depth?` | How many markup extensions can be nested in one attribute value, 128 by default |

The reader reads the document as `read` asks for nodes and does not recurse, so higher limits do not
risk a stack overflow.

## Markup extensions

An attribute value in braces, such as `{local:Echo 'a, b', Count=2, Next={x:Null}}`, gives the nodes of
an object. Positional arguments are the values of `x:_PositionalParameters`, named arguments are members.
A `\` escapes the next character, and `{}` at the start of a value or argument makes the rest text.

A name in braces stands for the type `NameExtension`, else for `Name`. An element name stands for `Name`,
else for `NameExtension`. The type does not have to be a markup extension.

## White space

White space is space, tab, LF and CR. White space alone is content only in a collection that is
registered as white-space significant, in an unknown member, and in a few places under
`xml:space="preserve"`. In other text each run of white space becomes one space, and the spaces at the
start and the end of the content and beside an element that trims its surroundings are dropped.

Under `xml:space="preserve"` content stays as it is. An element inherits `xml:space`, and the reader gives
it as a directive too.

## Diagnostics

At the first XML or XAML error `read` returns false, and `diagnostics` holds that one error with its
range in the document. `read` may have given nodes before it. The reader never raises.

```mbt check
///|
test "report an error" {
  let context = @schema.SchemaContextBuilder::new().build()
  let reader = @reader.XamlTextReader::new("<Button q:Tag=\"1\"/>", context)
  while reader.read() {

  }
  guard reader.diagnostics().iter().collect() is [diagnostic] else {
    fail("expected one diagnostic")
  }
  assert_eq(diagnostic.code, "undeclared-prefix")
  assert_eq(diagnostic.message, "the namespace prefix \"q\" is not declared")
  assert_eq(diagnostic.span.map(span => span.start.column), Some(9))
}
```

| Code | Error |
| --- | --- |
| `xml-malformed` | The document is not well-formed XML |
| `xml-doctype` | The document has a document type declaration |
| `xml-namespace` | A name or a declaration breaks Namespaces in XML 1.0 |
| `undeclared-prefix` | A name has a prefix that is not declared |
| `malformed-namespace` | A name is in a malformed `clr-namespace:` or `using:` namespace |
| `ambiguous-type` | Several scopes register the type of a `using:` namespace |
| `malformed-type-arguments` | The value of `x:TypeArguments` is not a list of type names |
| `malformed-member-name` | Nothing follows the `.` of a dotted name |
| `misplaced-attribute` | A property element or directive element has an attribute |
| `misplaced-property-element` | A property element or directive element is not directly in an object element |
| `misplaced-directive` | A directive that is allowed only as an attribute is an element |
| `unsupported-xdata` | The document has an `x:XData` element |
| `depth-limit` | An object element is nested more deeply than `max_depth` |
| `malformed-markup-extension` | An attribute value in braces breaks the syntax of markup extensions |
| `extension-depth-limit` | A markup extension is nested more deeply than `max_extension_depth` |

Unknown types, members and directives are not errors, and neither is a member that is set twice. The
reader gives nodes that keep their names, as System.Xaml does, and loading reports them.

## Deliberate differences from System.Xaml

- White space between East Asian characters becomes a space, as it does everywhere. System.Xaml drops a
  line feed with one more white-space character there.
- Decoded carriage returns, such as `&#13;`, stay in attribute values and in preserved text.
- Comments, processing instructions and CDATA sections do not split text, so they do not change which
  white space is content.
- Text beside an element that trims its surroundings is trimmed also when the element declares
  namespaces.
- A named argument without a value, as in `{local:Echo a, Count=}`, is an error.
- A named argument with a prefix that is not declared is an error.
- The bracket pairs of an argument apply to that argument only, not to the extensions in it.

## Not implemented yet

Markup compatibility, such as `mc:Ignorable`. The `add-xaml-foundation` change in `openspec/changes/`
adds it.
