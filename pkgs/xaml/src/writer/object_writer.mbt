// The object writer: it creates the objects that a node stream describes while the nodes arrive (design
// D16).

///|
/// A writer of a XAML node stream that creates the objects that the stream describes, in the style of
/// System.Xaml `XamlObjectWriter`.
///
/// It works while the nodes arrive: constructors, setters and converters run in the order of the stream,
/// and what they did stays when a later node fails. `result` gives the root object after a successful
/// `close`. Once the writer has reported an error, it has no result and every later call reports the same
/// error.
pub struct XamlObjectWriter {
  priv types : TypeLookup
  priv mut settings : LoadSettings
  priv validator : @nodes.NodeStreamValidator
  /// The open objects, the root first. The name table has them too.
  priv objects : Array[ObjectFrame]
  priv table : NameTable
  /// The references that had to wait, in document order.
  priv references : Array[Reference]
  /// The objects that had to wait at their end node.
  priv unfinished : Array[ObjectFrame]
  priv queues : Queues
  /// What objects that are complete now lead to. It is empty between nodes.
  priv work : Array[Work]
  /// The value of `xml:base` on the root.
  priv mut base_uri : @schema.XamlUri?
  /// Whether `close` writes the end nodes that are missing.
  priv mut is_closing : Bool
  /// How many objects are open in a member that the writer skips. They are not in `objects`.
  priv mut skipped : Int32
  /// The namespaces for the next object, once a declaration came before it.
  priv mut declared : Namespaces?
  priv mut span : @nodes.SourceSpan?
  priv mut error : @nodes.XamlWriteError?
  priv mut result : @nodes.XamlValue?
  priv mut root_names : LoadedNameScope?
  priv mut closed : Bool
}

///|
/// A writer that creates objects with the types of `schema_context`. The reader needs the same
/// `local_scope`, and it applies the nesting limits.
pub fn XamlObjectWriter::new(
  schema_context : @schema.SchemaContext,
  settings~ : LoadSettings = LoadSettings::new(),
) -> XamlObjectWriter {
  let types = TypeLookup::new(schema_context)
  let objects = []
  {
    types,
    settings,
    validator: @nodes.NodeStreamValidator::new(member_rule=name => {
      types.member_rule(name)
    }),
    objects,
    table: {
      types,
      objects,
      scopes: [],
      root: None,
      is_ending: false,
      found: [],
    },
    references: [],
    unfinished: [],
    queues: { hashed: Map([]), unhashed: [], },
    work: [],
    base_uri: None,
    is_closing: false,
    skipped: 0,
    declared: None,
    span: None,
    error: None,
    result: None,
    root_names: None,
    closed: false,
  }
}

///|
/// The root object once `close` has succeeded, else `None`. It is `Null` when the document stands for
/// null.
pub fn XamlObjectWriter::result(self : XamlObjectWriter) -> @nodes.XamlValue? {
  if self.closed && self.error is None {
    self.result
  } else {
    None
  }
}

///|
/// The name scope of the document once `close` has succeeded, else `None`, as System.Xaml
/// `XamlObjectWriter.RootNameScope`. It finds the named objects that no nested name scope has.
pub fn XamlObjectWriter::root_name_scope(
  self : XamlObjectWriter,
) -> LoadedNameScope? {
  if self.closed && self.error is None {
    self.root_names
  } else {
    None
  }
}

///|
pub impl @nodes.XamlWriter for XamlObjectWriter with fn set_source_span(
  self,
  span,
) {
  self.span = span
  self.validator.set_source_span(span)
}

///|
pub impl @nodes.XamlWriter for XamlObjectWriter with fn write_node(self, node) {
  if self.error is Some(error) {
    raise error
  }
  self.add(node) catch {
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error =>
      self.fail(error)
  }
}

///|
/// End the load with `error`, without a result.
fn XamlObjectWriter::fail(
  self : XamlObjectWriter,
  error : @nodes.XamlWriteError,
) -> Unit raise @nodes.XamlWriteError {
  self.error = Some(error)
  self.result = None
  self.root_names = None
  self.forget()
  raise error
}

///|
/// Let go of the objects of the load, which is over, and of those of the settings. What is left are the result and its
/// name scope.
fn XamlObjectWriter::forget(self : XamlObjectWriter) -> Unit {
  self.settings = LoadSettings::new()
  self.table.clear()
  empty(self.references)
  empty(self.unfinished)
  empty(self.work)
  self.queues.clear()
}

///|
/// Complete the open members and objects, innermost first, as System.Xaml `XamlObjectWriter.Dispose` does. That
/// does not set references that still wait, and reports no names that are missing.
pub impl @nodes.XamlWriter for XamlObjectWriter with fn close(self) {
  self.is_closing = true
  for node in self.validator.closing_nodes() {
    @nodes.XamlWriter::write_node(self, node)
  }
  if self.error is Some(error) {
    raise error
  }
  self.validator.finish() catch {
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error =>
      self.fail(error)
  }
  self.closed = true
}

///|
pub extend XamlObjectWriter with @nodes.XamlWriter::{
  write_node,
  close,
  set_source_span,
}

///|
/// The validator has checked the balance of the stream, so an end node finds its object or member.
fn XamlObjectWriter::add(
  self : XamlObjectWriter,
  node : @nodes.XamlNode,
) -> Unit raise @nodes.XamlWriteError {
  self.validator.check(node)
  if self.skipped > 0 {
    match node {
      StartObject(_) | GetObject => self.skipped += 1
      EndObject => self.skipped -= 1
      _ => ()
    }
    return
  }
  let site = { node, index: self.validator.count() - 1, span: self.span, }
  match node {
    NamespaceDeclaration(prefix~, namespace_uri~) =>
      self.declared = Some(self.next_namespaces().insert(prefix, namespace_uri))
    StartObject(name) => {
      self.start_object(name, site)
      self.declared = None
    }
    GetObject => {
      self.start_get_object(site)
      self.declared = None
    }
    StartMember(name) => self.start_member(name, site)
    Value(value) =>
      if self.objects.last()
        is Some({ open_member: Some(target), .. } as object) {
        match target.role {
          Event(_, nodes) => nodes.push((node, site.span))
          Items => self.add_item(object, None, value, site)
          _ => {
            let entry = self.node_value(object, target, value, site)
            self.check_is_complete(object, target, entry.value, site)
            target.values.push(entry)
          }
        }
      }
    EndMember =>
      if self.objects.last()
        is Some({ open_member: Some(target), .. } as object) {
        self.end_member(object, target)
        object.open_member = None
      }
    EndObject =>
      if self.objects.last() is Some(object) {
        self.end_object(object)
        if self.objects.length() == 1 && object.late is None {
          self.set_root_names()
        }
        ignore(self.objects.pop())
        self.leave_stack(object)
        if self.objects.is_empty() {
          if !self.is_closing {
            self.complete_references()
          }
          self.forget()
        }
      }
  }
}

///|
/// Keep the name scope of the document, which the root has now.
fn XamlObjectWriter::set_root_names(
  self : XamlObjectWriter,
) -> Unit raise @nodes.XamlWriteError {
  self.root_names = Some(self.table.operations(0)) catch {
    error =>
      match self.table.root {
        Some(root) => raise root.start.error(@schema.error_message(error))
        None => None
      }
  }
}

///|
/// The namespaces that the next object starts with.
fn XamlObjectWriter::next_namespaces(self : XamlObjectWriter) -> Namespaces {
  match (self.declared, self.objects.last()) {
    (Some(declared), _) => declared
    (None, Some(object)) => object.namespaces
    (None, None) => initial_namespaces
  }
}

///|
fn XamlObjectWriter::start_object(
  self : XamlObjectWriter,
  name : @nodes.XamlTypeName,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  if self.objects.last() is Some({ open_member: Some(target), type_, .. }) {
    if self.skips_object(target, site) {
      return
    }
    if target.role is Initialization {
      raise site.error(
        "x:_Initialization of \{type_.name} takes a value, not an object",
      )
    }
  }
  let type_ = self.types.resolve_type(name) catch {
    error => raise site.error(unknown_type(name, error))
  }
  let object = self.push_object(type_, site)
  if self.objects.length() == 1 && self.settings.root_object is Some(root) {
    self.take_root(object, root)
  }
}

///|
/// Open an object of type `type_`, which the stream names.
fn XamlObjectWriter::push_object(
  self : XamlObjectWriter,
  type_ : @schema.XamlType,
  site : Site,
) -> ObjectFrame {
  let parent = self.objects.last()
  let object = ObjectFrame::new(
    type_,
    site,
    self.next_namespaces(),
    self.table.scope_index(type_, parent.map(object => object.scope)),
    match parent {
      Some(parent) => parent.parents_inside()
      None => @list.List([])
    },
    self.references.length(),
  )
  if parent is None {
    self.table.root = Some(object)
  }
  self.objects.push(object)
  object
}

///|
/// Whether the object or get object of `site`, in the member `target`, is not constructed. The end of its
/// subtree resumes the load.
fn XamlObjectWriter::skips_object(
  self : XamlObjectWriter,
  target : MemberFrame,
  site : Site,
) -> Bool {
  match target.role {
    Class => ()
    Event(_, nodes) => nodes.push((site.node, site.span))
    _ => return false
  }
  self.skipped = 1
  true
}

///|
/// Start a member. It creates the object unless the member says how to create it, or is one of the few
/// directives that System.Xaml accepts before (`XamlObjectWriter.WriteStartMember`).
fn XamlObjectWriter::start_member(
  self : XamlObjectWriter,
  name : @nodes.XamlMemberName,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  guard self.objects.last() is Some(object) else { return }
  guard self.types.resolve_member(name) is Some(definition) else {
    raise site.error(unknown_member(name))
  }
  let name = definition.member_name()
  if name == @syntax.unknown_content_directive {
    raise site.error("\{object.type_.name} has no content property")
  }
  let target = object.start_aliased(definition, site)
  let role = member_role(target)
  if role is Items &&
    !object.type_.is_collection() &&
    !object.type_.is_dictionary() {
    raise site.error("\{object.type_.name} is no collection or dictionary")
  }
  if object.instance is None && object.late is None {
    if creates_object(name, object.type_) {
      self.create(object)
    }
  } else if selects_constructor(name) {
    raise site.error(
      "\{member_text(name)} comes after the object of \{object.type_.name} is created",
    )
  } else if object.is_from_text &&
    !definition.is_directive() &&
    !definition.is_attached() {
    raise site.error(
      "\{member_text(name)} cannot be set on an object of \{object.type_.name} that text creates",
    )
  }
  let opened = MemberFrame::{
    role,
    site,
    naming: object.naming(name, target),
    queue: match (role, object.instance) {
      (Items, Some(Object(instance))) => self.queues.find(instance)
      _ => None
    },
    values: [],
  }
  if object.late is Some(fixup) {
    match role {
      Name | Key | Base => ()
      Property(definition) if definition.is_directive() => ()
      _ => raise opened.incomplete(object, fixup.names[:], site)
    }
  }
  object.open_member = Some(opened)
}

///|
fn XamlObjectWriter::end_member(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> Unit raise @nodes.XamlWriteError {
  match target.role {
    Property(definition) =>
      // Only a directive can have several.
      for entry in target.values {
        let { value, site, is_raw, } = entry
        let converted = if is_raw {
          self.convert(object, definition, value, site)
        } else {
          value
        }
        self.set_property(
          object,
          target,
          definition,
          converted,
          site,
          text=value,
        )
      }
    Name =>
      if target.values is [{ value, site, .. }] {
        self.register_name(object, value, site)
      }
    Event(definition, nodes) =>
      object.add_event(
        definition,
        nodes,
        target.site,
        self.settings.event_handlers,
      )
    Key =>
      if target.values is [{ value, site, is_raw, }] {
        let key = if is_raw && value is String(_) {
          self.convert_key(object, value, site)
        } else {
          value
        }
        self.set_key(object, key, site)
      }
    Arguments =>
      object.arguments = Some(Bound(values_of(target.values), target.site))
    PositionalParameters =>
      object.arguments = Some(self.positional_arguments(object, target))
    FactoryMethod =>
      if target.values is [{ value, site, .. }] {
        guard value is String(text) else {
          raise site.error(
            "x:FactoryMethod takes a name, not \{value_text(value)}",
          )
        }
        object.factory_method = Some((text, target.site))
      }
    Initialization =>
      if target.values is [{ value, site, .. }] {
        self.create_from_value(object, value, site)
      }
    Items =>
      // An open queue belongs to a collection that this one is in. It cannot wait for its own content.
      if target.queue is Some(queue) && !queue.is_complete && !queue.is_open {
        object.wait_for(queue)
      }
    Base =>
      if target.values is [{ value, .. }] {
        self.set_base_uri(object, target, value)
      }
    Class => self.check_class(object, target)
  }
}

///|
/// Check that `x:Class`, the member `target` of `object`, is the full name of the type of the root (System.Xaml
/// `XamlObjectWriter.Logic_ValidateXClass`).
fn XamlObjectWriter::check_class(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> Unit raise @nodes.XamlWriteError {
  let { site, values, .. } = target
  let { runtime, .. } = object
  if self.objects.length() > 1 {
    raise site.error("x:Class is allowed only on the root")
  }
  guard values is [{ value: String(name), .. }] else {
    raise site.error("x:Class takes a string")
  }
  guard runtime.full_name() is Some(full_name) else {
    raise site.error(
      "x:Class is \{value_text(String(name))}, but \{runtime.name}, the type of the root, has no full name",
    )
  }
  if name != full_name {
    raise site.error(
      "x:Class is \{value_text(String(name))}, but the type of the root is \{value_text(String(full_name))}",
    )
  }
}

///|
/// Create the object when no member did, give it to the member that holds it and end its initialization. A
/// markup extension ends its initialization first, and the member gets its value. An object that waits ends
/// later, and the member gets the value of a markup extension only then.
fn XamlObjectWriter::end_object(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> Unit raise @nodes.XamlWriteError {
  if object.late is Some(fixup) {
    return self.end_late(object, fixup)
  }
  let is_own = object.retrieved_from is None
  if is_own && object.instance is None {
    self.create(object)
  }
  let waits = object.pending > 0
  let is_extension = is_own &&
    object.type_.is_markup_extension() &&
    object.instance is Some(Object(_))
  if is_extension && waits {
    object.place = Some((self.place_of(object), self.own_services(object)))
  } else if is_extension {
    self.finish(object)
    if object.instance is Some(Object(extension)) {
      let services = self.own_services(object)
      let value = produced(object.scope, () => {
        provide_value(extension, object.runtime, services, object.start)
      })
      self.deliver(object, value)
    }
  } else {
    if object.instance is Some(value) && is_own {
      if !object.is_assigned {
        self.deliver(object, value)
      } else if self.objects.get(self.objects.length() - 2)
        is Some({ open_member: Some(target), .. } as parent) {
        self.check_is_complete(parent, target, value, object.start, object~)
      }
    }
    if !waits {
      self.finish(object)
    }
  }
  if waits && self.holder_of_innermost(is_extension~) is Some(holder) {
    holder.wait_for(object)
  }
}

///|
/// Give `value`, which the innermost object `object` stands for, to the member that holds the object, or
/// make it the result.
fn XamlObjectWriter::deliver(
  self : XamlObjectWriter,
  object : ObjectFrame,
  value : @nodes.XamlValue,
) -> Unit raise @nodes.XamlWriteError {
  let site = object.start
  match self.objects.get(self.objects.length() - 2) {
    None => self.put(object, Result, value, site)
    Some({ open_member: Some(target), .. } as parent) =>
      match target.role {
        Property(definition) =>
          self.set_property(parent, target, definition, value, site, text=value)
        Items => self.add_item(parent, Some(object), value, site)
        _ => {
          self.check_is_complete(parent, target, value, site, object~)
          target.values.push({ value, site, is_raw: false, })
        }
      }
    // An object is always in a member.
    Some(_) => ()
  }
}

///|
/// Set the open member `target` of `object` to `value`, which the node of `site` gives, and register the name when
/// the member names the object. `text` is the value in the stream.
fn XamlObjectWriter::set_property(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
  definition : @schema.XamlMember,
  value : @nodes.XamlValue,
  site : Site,
  text~ : @nodes.XamlValue,
) -> Unit raise @nodes.XamlWriteError {
  self.check_is_complete(object, target, value, site)
  self.put(object, Member(definition, target.site, target.naming), value, site)
  if target.naming is Text {
    self.register_name(object, text, site)
  }
}
