# moonrockz/xaml/writer

`XamlTextWriter` writes a XAML node stream as a XAML document in a `String`, in the style of System.Xaml
`XamlXmlWriter`. It resolves names with a `SchemaContext` from `moonrockz/xaml/schema` and implements the
`XamlWriter` trait of `moonrockz/xaml/nodes`.

```mbt check
///|
fn button_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new()
  .add_type(
    @schema.XamlTypeDefinition::new(
      "urn:ui",
      "Button",
      content_property="Content",
    )
    .add_member("Content", value_type=@schema.object_type)
    .add_member("Tag", value_type=@schema.object_type),
  )
  .build()
}

///|
test "write a document" {
  let button = @nodes.XamlTypeName::new("urn:ui", "Button")
  let writer = @writer.XamlTextWriter::new(button_context())
  let nodes : Array[@nodes.XamlNode] = [
    NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
    StartObject(button),
    StartMember(Member(owner=button, name="Tag")),
    Value(String("{a}")),
    EndMember,
    StartMember(Member(owner=button, name="Content")),
    Value(String("OK")),
    EndMember,
    EndObject,
  ]
  for node in nodes {
    writer.write_node(node)
  }
  writer.close()
  assert_eq(
    writer.text(),
    Some("<Button xmlns=\"urn:ui\" Tag=\"{}{a}\">OK</Button>"),
  )
}
```

The form of a node can depend on the nodes after it, so the writer keeps the nodes and writes the document
when the root object ends. `close` completes open members and objects. `text` gives the document after a
successful `close`, and `None` before that or after an error.

`@nodes.transfer` copies the nodes and their spans from a reader and closes the writer.

```mbt check
///|
test "write what a reader gives" {
  let context = button_context()
  let reader = @reader.XamlTextReader::new(
    "<Button xmlns='urn:ui'><Button.Content><Button>  a</Button></Button.Content></Button>",
    context,
  )
  let writer = @writer.XamlTextWriter::new(context, indent=true)
  @nodes.transfer(reader, writer)
  inspect(
    writer.text().unwrap_or(""),
    content=(
      #|<Button xmlns="urn:ui">
      #|  <Button>a</Button>
      #|</Button>
    ),
  )
}
```

## Settings

| Argument of `XamlTextWriter::new` | Meaning |
| --- | --- |
| `schema_context` | The registered types, members, directives, namespaces and preferred prefixes |
| `mode?` | What to do where the output of System.Xaml would be read as other nodes, `RoundTrip` by default |
| `indent?` | Whether elements are on lines of their own, with two spaces for each level. Off by default |

Line breaks are LF. Indentation is left out where white space can be content: in white-space significant
collections, in the content of unknown types and members, under `xml:space="preserve"` and beside text.

The writer does not recurse, so deep streams do not risk a stack overflow. An indented document grows with
the square of its depth.

## Modes

| Mode | Result |
| --- | --- |
| `RoundTrip` | A form that the text reader gives back as the same nodes, or an error for the node that has none |
| `SystemXaml` | The forms and errors of `XamlXmlWriter`, also where the output is read as other nodes or not at all |

Both modes start from the same choice: a member with one text or one markup extension is an attribute as long
as the members before it are, objects and text of the content property are element content, and everything
else is a property element. The table shows where they differ.

| Case | `RoundTrip` | `SystemXaml` |
| --- | --- | --- |
| A text that needs `xml:space="preserve"` in a property element or a later item | The attribute is on the object element | Error |
| An empty text or an extension with positional parameters after element content | The members before it are attributes too | `<T.M></T.M>`, and the parameters are expanded |
| A member that the reader would give in another place, such as the `x:Name` alias | Property element | Attribute |
| A member without a value | Empty element | Error |
| `Extension` at the end of the name of a markup extension | Kept when the short name is another type | Always dropped |
| An argument in braces with a bracket, a tab or a `{` at its start | Quoted, with `{}` before a `{` | Quoted only for `'`, `"`, `,`, `=`, `{`, `}`, `\` and a space |
| A prefix that is missing or hidden by an inner declaration | Declared on the object element, unless an outer one is visible | Declared on the element of the name, so the member is no attribute |
| A directive when only the empty prefix has its namespace | Gets another prefix | Written without a prefix |

```mbt check
///|
test "the modes differ" {
  let button = @nodes.XamlTypeName::new("urn:ui", "Button")
  let write = (mode : @writer.WriterMode) => {
    let writer = @writer.XamlTextWriter::new(button_context(), mode~)
    let nodes : Array[@nodes.XamlNode] = [
      NamespaceDeclaration(prefix="", namespace_uri="urn:ui"),
      StartObject(button),
      StartMember(Member(owner=button, name="Content")),
      Value(String("OK")),
      EndMember,
      StartMember(Member(owner=button, name="Tag")),
      Value(String("")),
    ]
    for node in nodes {
      writer.write_node(node)
    }
    writer.close()
    writer.text().unwrap_or("")
  }
  assert_eq(
    write(RoundTrip),
    "<Button xmlns=\"urn:ui\" Content=\"OK\" Tag=\"\"/>",
  )
  assert_eq(
    write(SystemXaml),
    "<Button xmlns=\"urn:ui\">OK<Button.Tag></Button.Tag></Button>",
  )
}
```

## What a round trip keeps

When `RoundTrip` writes the stream of a text reader, reading the document again gives the same nodes, except
for these:

- an added `xml:space="preserve"`,
- added namespace declarations, and their order on one element,
- an attached event that is registered as a pair with an instance event, which is read as that event.

In other streams these change as well: a directive that is allowed only as an attribute can move, positional
parameters of an extension in element content become members, null becomes `x:Null`, an empty `x:String`
loses its empty text, and a get object without items in the content property disappears.

Unknown types, members and directives are written by name.

## Errors

An error names the node by its index, with its span in the source when there is one. The writer then has no
document and reports the same error from every later call. These are errors in both modes:

- values other than text and null, because the writer does not convert values,
- characters that XML does not allow, and surrogates without the other half of their pair,
- names that are not XML names,
- two namespace declarations on one element with the same prefix or the same URI, and declarations that break
  Namespaces in XML 1.0,
- a member that is set twice, a second value in a member that holds one, and two texts in a row,
- a get object in a member that is not a collection or dictionary,
- nodes that are not balanced.

In the mode `RoundTrip` it is also an error when no form gives the nodes back. Examples are a get object whose
first item the reader would assign to the member, an attached member with the name of an instance member of
the element, and an empty text behind an element that cannot be an attribute.

## Deliberate differences from System.Xaml

- The mode `RoundTrip` uses other forms than `XamlXmlWriter`, or fails, where its output would be read as
  other nodes. The design of `add-xaml-foundation` gives the reasons (D26).
- `close` writes a text that has no end member yet. `XamlXmlWriter` drops it.
- Namespace declarations are sorted by the ordinal order of their prefixes, and come before other attributes.
- A type with type arguments always has the attribute `x:TypeArguments`. `XamlXmlWriter` writes an element when
  a prefix is missing.
- In the mode `SystemXaml` a first item that starts with a space is written once. `XamlXmlWriter` writes it
  twice.

## Not implemented yet

The object writer, which constructs objects from a node stream. The `add-xaml-foundation` change in
`openspec/changes/` adds it.
