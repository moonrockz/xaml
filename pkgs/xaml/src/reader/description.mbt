// The description of a graph that the object reader gives as nodes, and the order of its members.
//
// The objects are in one array and refer to each other by index, so that dropping a deep description does not
// recurse. An object comes after the object that holds it.

///|
priv struct Description {
  objects : Array[DescribedObject]
  declarations : Array[@schema.NamespaceDeclaration]
}

///|
priv struct DescribedObject {
  /// The type of the object, or of the member that gives an object that is retrieved.
  type_ : @schema.XamlType
  /// Whether the object is a get object, which the loaded parent already has.
  mut is_retrieved : Bool
  members : Array[DescribedMember]
  /// Whether the object is a markup extension that can be written in braces, once its members are known.
  mut is_attributable : Bool
  /// The name scope that the object is in, which has its name.
  scope : Int32
  /// The name scope of its members, another one when the object is a name scope.
  mut inner_scope : Int32
  /// The value of its `x:Name` alias, or the name that it got.
  mut name : String?
  /// Whether something refers to the name.
  mut needs_name : Bool
}

///|
/// Whether a member gives the object its name.
fn DescribedObject::has_own_name(self : DescribedObject) -> Bool {
  self.members.iter().any(member_ => member_.is_name)
}

///|
priv struct DescribedMember {
  name : @nodes.XamlMemberName
  /// The registered member, also when a directive such as `xml:lang` stands for it. The directives that the
  /// reader adds have none.
  definition : @schema.XamlMember?
  children : Array[DescribedChild]
  /// Whether the value is the name of the object: the member is the `x:Name` alias or `x:Name`.
  is_name : Bool
}

///|
priv enum DescribedChild {
  Text(String)
  /// The index of an object.
  Object(Int32)
}

///|
/// A member with the directive `name`.
fn DescribedMember::directive(
  name : @nodes.XamlMemberName,
  children : Array[DescribedChild],
) -> DescribedMember {
  let is_name = name == @schema.AliasedDirective::Name.member_name()
  { name, definition: None, children, is_name, }
}

///|
/// Whether the only value of the member is text.
fn DescribedMember::is_text(self : DescribedMember) -> Bool {
  self.children is [Text(_)]
}

///|
fn DescribedChild::is_attributable(
  self : DescribedChild,
  objects : Array[DescribedObject],
) -> Bool {
  match self {
    Text(_) => true
    Object(index) => objects[index].is_attributable
  }
}

///|
/// Whether the member can be an argument of a markup extension in braces (System.Xaml
/// `MemberMarkupInfo.IsAttributable`).
fn DescribedMember::is_attributable(
  self : DescribedMember,
  objects : Array[DescribedObject],
) -> Bool {
  (
    self.children.length() <= 1 ||
    self.name == @syntax.positional_parameters_directive
  ) &&
  self.children.iter().all(child => child.is_attributable(objects))
}

///|
/// Whether the only value of the member is a markup extension that can be written in braces.
fn DescribedMember::is_extension(
  self : DescribedMember,
  objects : Array[DescribedObject],
) -> Bool {
  self.children is [Object(index)] && objects[index].is_attributable
}

///|
/// Whether the member can be an attribute of its object.
fn DescribedMember::can_be_attribute(
  self : DescribedMember,
  objects : Array[DescribedObject],
) -> Bool {
  self.is_text() || self.is_extension(objects)
}

///|
/// Find out whether the object can be written in braces. The objects of its members come first.
fn DescribedObject::find_attributable(
  self : DescribedObject,
  objects : Array[DescribedObject],
) -> Unit {
  self.is_attributable = !self.is_retrieved &&
    self.type_.is_markup_extension() &&
    self.members.iter().all(member_ => member_.is_attributable(objects))
}

///|
/// Whether `definition` is the content member and is written as content: text is only when the member takes
/// strings (System.Xaml `ObjectMarkupInfo.IsPropertyContent`).
fn DescribedObject::is_content(
  self : DescribedObject,
  member_ : DescribedMember,
  context : @schema.SchemaContext,
) -> Bool {
  guard self.type_.content_member() is Some(content) &&
    member_.name == content.member_name() else {
    return false
  }
  !member_.is_text() ||
  (match content.value_type {
    Some(type_) =>
      type_ == @schema.object_type ||
      context.is_assignable(@schema.string_type, type_)
    None => true
  })
}

///|
let arguments_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_arguments,
)

///|
let factory_method_directive : @nodes.XamlMemberName = language_directive(
  "FactoryMethod",
)

///|
fn language_directive(name : String) -> @nodes.XamlMemberName {
  Directive(namespace_uri=@nodes.xaml_language_namespace, name~)
}

///|
/// Sort the members of the object as System.Xaml `PropertySorterForXmlSyntax` or, for a markup extension that can
/// be written in braces, `PropertySorterForCurlySyntax`, and then put the members with dependencies behind the
/// members that they depend on.
fn DescribedObject::sort_members(
  self : DescribedObject,
  objects : Array[DescribedObject],
  context : @schema.SchemaContext,
  construction_first~ : Bool,
) -> Unit {
  if self.members.length() < 2 {
    return
  }
  let is_content = (member_ : DescribedMember) => {
    self.is_content(member_, context) &&
    !(construction_first && member_.children is [Text("")])
  }
  let ranked = self.members.map(member_ => {
    let rank = if self.is_attributable {
      member_.rank_in_braces(objects)
    } else {
      member_.rank(objects, is_content(member_))
    }
    (rank, member_)
  })
  ranked.sort_by((left, right) => {
    match left.0.compare(right.0) {
      0 => left.1.name.name().lexical_compare(right.1.name.name())
      order => order
    }
  })
  self.members.clear()
  for entry in ranked {
    self.members.push(entry.1)
  }
  self.put_dependents_back(objects)
  if construction_first {
    self.put_construction_first(objects)
  }
}

///|
fn DescribedMember::rank(
  self : DescribedMember,
  objects : Array[DescribedObject],
  is_content : Bool,
) -> Int32 {
  let is_directive = self.name is Directive(_)
  if self.name == factory_method_directive {
    return 0
  }
  let group = if self.is_extension(objects) {
    1
  } else if self.is_text() {
    if self.name == @syntax.initialization_directive {
      3
    } else {
      2
    }
  } else if self.name == arguments_directive {
    4
  } else {
    5
  }
  let is_last = is_content || self.name == @syntax.items_directive
  (if is_last { 20 } else { 0 }) +
  2 * group +
  (if is_directive { 0 } else { 1 })
}

///|
fn DescribedMember::rank_in_braces(
  self : DescribedMember,
  objects : Array[DescribedObject],
) -> Int32 {
  if self.name == @syntax.positional_parameters_directive {
    return 0
  }
  if self.name == factory_method_directive {
    return 1
  }
  let group = if self.is_extension(objects) {
    1
  } else if self.is_text() {
    2
  } else {
    3
  }
  2 * group + (if self.name is Directive(_) { 0 } else { 1 })
}

///|
/// The names of the members that `member_` depends on.
fn DescribedMember::prerequisites(
  self : DescribedMember,
) -> ReadOnlyArray[String] {
  match self.definition {
    Some(definition) => definition.depends_on
    None => []
  }
}

///|
/// The name of the instance member that is written. An attached member of that name is another member, which
/// System.Xaml, with its names only, takes for the same one.
fn DescribedMember::instance_name(self : DescribedMember) -> String? {
  match self.definition {
    Some(definition) if !definition.is_attached() => Some(definition.name)
    _ => None
  }
}

///|
/// Take out the members with dependencies, order them with their prerequisites first, and put each one behind the
/// leading members that can be attributes, when it can be one and depends on those members only, and else at the
/// end (System.Xaml `ObjectMarkupInfo.ReorderPropertiesWithDO`).
fn DescribedObject::put_dependents_back(
  self : DescribedObject,
  objects : Array[DescribedObject],
) -> Unit {
  let dependents = self.members.filter(m => !m.prerequisites().is_empty())
  if dependents.is_empty() {
    return
  }
  let others = self.members.filter(m => m.prerequisites().is_empty())
  let can_be_attribute = (member_ : DescribedMember) => {
    member_.can_be_attribute(objects)
  }
  let attributes = others.iter().take_while(can_be_attribute).collect()
  let rest = others[attributes.length():].to_owned()
  let names = attributes.filter_map(m => m.instance_name())
  for dependent in ordered_dependents(dependents) {
    if can_be_attribute(dependent) &&
      dependent.prerequisites().iter().all(name => names.contains(name)) {
      attributes.push(dependent)
      if dependent.instance_name() is Some(name) {
        names.push(name)
      }
    } else {
      rest.push(dependent)
    }
  }
  self.members.clear()
  self.members.append(attributes)
  self.members.append(rest)
}

///|
/// Put the directives that construct the object before its other members, and the directives and the name that can be
/// attributes before the rest, as the text reader gives them. The order is as it was otherwise.
fn DescribedObject::put_construction_first(
  self : DescribedObject,
  objects : Array[DescribedObject],
) -> Unit {
  let has_key = self.members.iter().any(m => m.name == @syntax.key_directive)
  // An object with a key is an entry, which is not in braces.
  let is_in_braces = self.is_attributable && !has_key
  let groups = Array::makei(5, _ => [])
  for member_ in self.members {
    let is_free = !is_in_braces &&
      member_.can_be_attribute(objects) &&
      member_.prerequisites().is_empty()
    let group = match member_.name {
      name if @syntax.is_construction_directive(name) =>
        if name == factory_method_directive {
          0
        } else {
          1
        }
      name if name == @syntax.key_directive && is_free => 0
      Directive(_) if is_free => 2
      _ if member_.is_name && is_free => 3
      _ => 4
    }
    groups[group].push(member_)
  }
  self.members.clear()
  for group in groups {
    self.members.append(group)
  }
}

///|
/// A member with dependencies, or the place of a prerequisite that has none or is not written.
priv struct DependencyNode {
  mut member_ : DescribedMember?
  prerequisites : Array[Int32]
  mut is_visited : Bool
}

///|
/// `dependents` with prerequisites first: the postorder of a walk from each member to its prerequisites, which
/// turns back at a member that it has seen, so a cycle is cut there (System.Xaml `PartiallyOrderedList`).
fn ordered_dependents(
  dependents : Array[DescribedMember],
) -> Array[DescribedMember] {
  let graph : Array[DependencyNode] = []
  let indices : Map[String, Int32] = Map([])
  let index_of = (name : String) => {
    indices.get_or_init(name, () => {
      graph.push({ member_: None, prerequisites: [], is_visited: false, })
      graph.length() - 1
    })
  }
  for dependent in dependents {
    // Only instance members have dependencies.
    guard dependent.instance_name() is Some(name) else { continue }
    let node = graph[index_of(name)]
    node.member_ = Some(dependent)
    for name in dependent.prerequisites() {
      node.prerequisites.push(index_of(name))
    }
  }
  let ordered = []
  for start in graph {
    // Each open node with the position of its next prerequisite.
    let open = [(start, 0)]
    while open.pop() is Some((node, next)) {
      if next == 0 {
        if node.is_visited {
          continue
        }
        node.is_visited = true
      }
      if node.prerequisites.get(next) is Some(index) {
        open.push((node, next + 1))
        open.push((graph[index], 0))
      } else if node.member_ is Some(member_) {
        ordered.push(member_)
      }
    }
  }
  ordered
}

///|
/// What a walk through a description comes to. Objects are given by index.
priv enum DescriptionEvent {
  StartObject(Int32)
  StartMember(DescribedMember)
  Text(String)
  EndMember(Int32, DescribedMember)
  EndObject(Int32)
}

///|
/// A walk through the objects of a description in document order.
priv struct DescriptionWalk {
  objects : Array[DescribedObject]
  /// The open objects, the innermost last.
  open : Array[OpenObject]
  mut is_started : Bool
}

///|
/// An open object, and its open member when there is one. Each has the position of the next member or value.
priv struct OpenObject {
  index : Int32
  mut next_member : Int32
  mut next_child : Int32
  mut is_in_member : Bool
}

///|
fn DescriptionWalk::new(objects : Array[DescribedObject]) -> DescriptionWalk {
  { objects, open: [], is_started: false, }
}

///|
fn DescriptionWalk::next(self : DescriptionWalk) -> DescriptionEvent? {
  guard self.open.last() is Some(object) else {
    if self.is_started || self.objects.is_empty() {
      return None
    }
    self.is_started = true
    return Some(self.start(0))
  }
  let { members, .. } = self.objects[object.index]
  if !object.is_in_member {
    if members.get(object.next_member) is Some(next) {
      object.is_in_member = true
      object.next_child = 0
      return Some(StartMember(next))
    }
    ignore(self.open.pop())
    return Some(EndObject(object.index))
  }
  let member_ = members[object.next_member]
  if member_.children.get(object.next_child) is Some(child) {
    object.next_child += 1
    return match child {
      Text(text) => Some(Text(text))
      Object(index) => Some(self.start(index))
    }
  }
  object.is_in_member = false
  object.next_member += 1
  Some(EndMember(object.index, member_))
}

///|
fn DescriptionWalk::start(
  self : DescriptionWalk,
  index : Int32,
) -> DescriptionEvent {
  self.open.push({ index, next_member: 0, next_child: 0, is_in_member: false, })
  StartObject(index)
}
