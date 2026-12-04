///|
/// The settings of an object reader, in the style of System.Xaml `XamlObjectReaderSettings`.
pub struct ObjectReaderSettings {
  /// Whether a collection or dictionary that only has a getter is written only when its member registers content
  /// visibility. A should-serialize check of the member comes before this setting.
  require_explicit_content_visibility : Bool
  /// Whether the directives that construct an object come before its other members, and directives and the name before
  /// the rest, as the text reader gives them. System.Xaml puts members with text before the construction, which the
  /// object writer does not accept.
  construction_first : Bool
}

///|
pub fn ObjectReaderSettings::new(
  require_explicit_content_visibility~ : Bool = false,
  construction_first~ : Bool = false,
) -> ObjectReaderSettings {
  { require_explicit_content_visibility, construction_first, }
}

///|
/// A pull reader of the nodes that write a graph of registered objects, in the style of System.Xaml
/// `XamlObjectReader`.
///
/// It reads the whole graph when it is created, because an object can need a name after its place. A graph that
/// cannot be written gives no node: `read` returns false at once and `diagnostics` holds the error.
pub struct XamlObjectReader {
  priv description : Description
  priv walk : DescriptionWalk
  priv mut next_declaration : Int32
  priv mut current : @nodes.XamlNode?
  priv diagnostics : ReadOnlyArray[@nodes.Diagnostic]
}

///|
/// A reader of `value` and the objects that it reaches through the getters and enumerators of `schema_context`.
pub fn XamlObjectReader::new(
  value : @nodes.XamlValue,
  schema_context : @schema.SchemaContext,
  settings~ : ObjectReaderSettings = ObjectReaderSettings::new(),
) -> XamlObjectReader {
  let (description, diagnostics) : (_, ReadOnlyArray[@nodes.Diagnostic]) = try
    describe_graph(value, schema_context, settings)
  catch {
    SaveFailure(message) =>
      (
        Description::{ objects: [], declarations: [], },
        [@nodes.Diagnostic::error("unsavable-object", message)],
      )
  } noraise {
    description => (description, [])
  }
  {
    description,
    walk: DescriptionWalk::new(description.objects),
    next_declaration: 0,
    current: None,
    diagnostics,
  }
}

///|
/// Why a graph cannot be written.
priv suberror SaveFailure {
  SaveFailure(String)
}

///|
pub impl @nodes.XamlReader for XamlObjectReader with fn read(self) {
  self.current = self.next_node()
  self.current is Some(_)
}

///|
pub impl @nodes.XamlReader for XamlObjectReader with fn node(self) {
  self.current
}

///|
pub impl @nodes.XamlReader for XamlObjectReader with fn diagnostics(self) {
  self.diagnostics
}

///|
pub extend XamlObjectReader with @nodes.XamlReader::{
  read,
  node,
  diagnostics,
  source_span,
}

///|
fn XamlObjectReader::next_node(self : XamlObjectReader) -> @nodes.XamlNode? {
  let { objects, declarations, } = self.description
  if self.next_declaration < declarations.length() {
    let { prefix, namespace_uri, } = declarations[self.next_declaration]
    self.next_declaration += 1
    return Some(NamespaceDeclaration(prefix~, namespace_uri~))
  }
  self.walk
  .next()
  .map(event => {
    match event {
      StartObject(index) =>
        if objects[index].is_retrieved {
          GetObject
        } else {
          StartObject(objects[index].type_.name)
        }
      StartMember(member_) => StartMember(member_.name)
      Text(text) => Value(String(text))
      EndMember(_) => EndMember
      EndObject(_) => EndObject
    }
  })
}
