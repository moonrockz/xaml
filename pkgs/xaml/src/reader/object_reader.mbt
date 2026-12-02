///|
/// The settings of an object reader, in the style of System.Xaml `XamlObjectReaderSettings`.
pub struct ObjectReaderSettings {
  /// Whether a collection or dictionary that only has a getter is written only when its member registers content
  /// visibility. A should-serialize check of the member comes before this setting.
  require_explicit_content_visibility : Bool
}

///|
pub fn ObjectReaderSettings::new(
  require_explicit_content_visibility~ : Bool = false,
) -> ObjectReaderSettings {
  { require_explicit_content_visibility, }
}

///|
/// A pull reader of the nodes that write a graph of registered objects, in the style of System.Xaml
/// `XamlObjectReader`.
///
/// It reads the whole graph when it is created, because an object can need a name after its place. A graph that
/// cannot be written gives no node: `read` returns false at once and `diagnostics` holds the error.
pub struct XamlObjectReader {
  priv description : Description
  /// The objects and members whose start nodes are read and whose end nodes are not, the innermost last.
  priv open : Array[OpenNode]
  priv mut next_declaration : Int32
  priv mut current : @nodes.XamlNode?
  priv mut finished : Bool
  priv diagnostics : ReadOnlyArray[@nodes.Diagnostic]
}

///|
/// An open object, and its open member when there is one. Each has the position of the next member or value.
priv struct OpenNode {
  object : DescribedObject
  mut next_member : Int32
  mut next_child : Int32
  mut is_in_member : Bool
}

///|
/// A reader of `value` and the objects that it reaches through the getters and enumerators of `schema_context`.
pub fn XamlObjectReader::new(
  value : @nodes.XamlValue,
  schema_context : @schema.SchemaContext,
  settings~ : ObjectReaderSettings = ObjectReaderSettings::new(),
) -> XamlObjectReader {
  let walk = GraphWalk::new(schema_context, settings)
  let (description, diagnostics) : (_, ReadOnlyArray[@nodes.Diagnostic]) = try
    walk.describe(value)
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
    open: [],
    next_declaration: 0,
    current: None,
    finished: description.objects.is_empty(),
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
  self.current = if self.finished { None } else { self.next_node() }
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
fn XamlObjectReader::next_node(self : XamlObjectReader) -> @nodes.XamlNode? {
  let { objects, declarations, } = self.description
  if self.next_declaration < declarations.length() {
    let { prefix, namespace_uri, } = declarations[self.next_declaration]
    self.next_declaration += 1
    return Some(NamespaceDeclaration(prefix~, namespace_uri~))
  }
  guard self.open.last() is Some(node) else { return self.start(objects[0]) }
  if !node.is_in_member {
    if node.object.members.get(node.next_member) is Some(next) {
      node.is_in_member = true
      node.next_child = 0
      return Some(StartMember(next.name))
    }
    ignore(self.open.pop())
    self.finished = self.open.is_empty()
    return Some(EndObject)
  }
  match node.object.members[node.next_member].children.get(node.next_child) {
    Some(child) => {
      node.next_child += 1
      match child {
        Text(text) => Some(Value(String(text)))
        Object(index) => self.start(objects[index])
      }
    }
    None => {
      node.is_in_member = false
      node.next_member += 1
      Some(EndMember)
    }
  }
}

///|
fn XamlObjectReader::start(
  self : XamlObjectReader,
  object : DescribedObject,
) -> @nodes.XamlNode? {
  self.open.push({ object, next_member: 0, next_child: 0, is_in_member: false, })
  Some(
    if object.is_retrieved {
      GetObject
    } else {
      StartObject(object.type_.name)
    },
  )
}
