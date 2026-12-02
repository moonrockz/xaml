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

The reader reads the document as `read` asks for nodes and does not recurse, so a higher `max_depth`
does not risk a stack overflow.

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

Unknown types, members and directives are not errors, and neither is a member that is set twice. The
reader gives nodes that keep their names, as System.Xaml does, and loading reports them.

## Not implemented yet

- Markup extensions in attributes: a value such as `{x:Null}` is read as text.
- White space: the reader keeps text as it stands, the white space between elements included.
- Markup compatibility, such as `mc:Ignorable`.

The `add-xaml-foundation` change in `openspec/changes/` adds them.
