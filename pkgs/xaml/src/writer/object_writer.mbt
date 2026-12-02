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
  priv settings : LoadSettings
  priv validator : @nodes.NodeStreamValidator
  /// The open objects, the root first.
  priv objects : Array[ObjectFrame]
  /// The name scopes of the document, the root scope first.
  priv scopes : Array[Scope]
  /// How many objects are open in a member that the writer skips. They are not in `objects`.
  priv mut skipped : Int32
  /// The namespaces for the next object, once a declaration came before it.
  priv mut declared : Namespaces?
  priv mut span : @nodes.SourceSpan?
  priv mut error : @nodes.XamlWriteError?
  priv mut result : @nodes.XamlValue?
  priv mut closed : Bool
}

///|
/// A writer that creates objects with the types of `schema_context`. The reader needs the same
/// `local_scope`, and it applies the nesting limits.
pub fn XamlObjectWriter::new(
  schema_context : @schema.SchemaContext,
  settings~ : LoadSettings = LoadSettings::new(),
) -> XamlObjectWriter {
  let types = TypeLookup::{ context: schema_context, closed: Map([]), }
  {
    types,
    settings,
    validator: @nodes.NodeStreamValidator::new(member_rule=name => {
      types.member_rule(name)
    }),
    objects: [],
    scopes: [],
    skipped: 0,
    declared: None,
    span: None,
    error: None,
    result: None,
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
  if self.closed && self.error is None && self.scopes is [root, ..] {
    root.operations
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
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error => {
      self.error = Some(error)
      raise error
    }
  }
}

///|
/// Complete the open members and objects, innermost first, as System.Xaml `XamlObjectWriter.Dispose` does.
pub impl @nodes.XamlWriter for XamlObjectWriter with fn close(self) {
  for node in self.validator.closing_nodes() {
    @nodes.XamlWriter::write_node(self, node)
  }
  if self.error is Some(error) {
    raise error
  }
  self.validator.finish() catch {
    UnbalancedStream(..) | InvalidNode(..) | ReaderFailed(..) as error => {
      self.error = Some(error)
      raise error
    }
  }
  self.closed = true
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
      self.declared = Some(self.next_namespaces().add(prefix, namespace_uri))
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
          Ignored => ()
          _ => target.values.push(self.node_value(object, target, value, site))
        }
      }
    EndMember =>
      if self.objects.last()
        is Some({ open_member: Some(target), .. } as object) {
        self.end_member(object, target)
        object.open_member = None
      }
    EndObject => {
      if self.objects.last() is Some(object) {
        self.end_object(object)
        if self.objects.length() == 1 {
          ignore(self.scope_operations(0)) catch {
            error => raise object.start.error(@schema.error_message(error))
          }
        }
      }
      ignore(self.objects.pop())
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
  ignore(self.push_object(type_, site))
}

///|
/// Open an object of type `type_`, which the stream names.
fn XamlObjectWriter::push_object(
  self : XamlObjectWriter,
  type_ : @schema.XamlType,
  site : Site,
) -> ObjectFrame {
  let parent = self.objects.last().map(object => object.scope)
  let object = ObjectFrame::new(
    type_,
    site,
    self.next_namespaces(),
    self.scope_index(type_, parent),
  )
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
    Ignored => ()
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
  if object.instance is None {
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
  object.open_member = Some({
    role,
    site,
    naming: object.naming(name, target),
    values: [],
  })
}

///|
fn XamlObjectWriter::end_member(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> Unit raise @nodes.XamlWriteError {
  match target.role {
    Property(definition) =>
      if target.values is [{ value, site, is_raw, }] {
        let converted = if is_raw {
          self.convert(object, definition, value, site)
        } else {
          value
        }
        self.set_member(object, definition, target.site, converted, site)
        match target.naming {
          No => ()
          Text => self.register_name(object, value, site)
          Converted => self.register_name(object, converted, site)
        }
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
        object.key = Some(
          if is_raw && value is String(_) {
            self.convert_key(object, value, site)
          } else {
            value
          },
        )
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
    Items | Ignored => ()
  }
}

///|
/// Create the object when no member did, give it to the member that holds it and end its initialization. A
/// markup extension ends its initialization first, and the member gets its value.
fn XamlObjectWriter::end_object(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> Unit raise @nodes.XamlWriteError {
  if object.retrieved_from is Some(_) {
    return
  }
  if object.instance is None {
    self.create(object)
  }
  let end_init = object.runtime.end_init()
  match object.instance {
    Some(Object(extension)) if object.type_.is_markup_extension() => {
      object.initialize(end_init, "end")
      let value = self.provide_value(
        object,
        extension,
        object.runtime,
        object.start,
      )
      self.deliver(object, value)
    }
    Some(value) => {
      if !object.is_assigned {
        self.deliver(object, value)
      }
      object.initialize(end_init, "end")
    }
    None => ()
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
    None => self.result = Some(value)
    Some({ open_member: Some(target), .. } as parent) =>
      match target.role {
        Property(definition) => {
          self.set_member(parent, definition, target.site, value, site)
          if !(target.naming is No) {
            self.register_name(parent, value, site)
          }
        }
        Items => self.add_item(parent, Some(object), value, site)
        _ => target.values.push({ value, site, is_raw: false, })
      }
    // An object is always in a member.
    Some(_) => ()
  }
}

///|
/// The services of converters and markup extensions at `object`.
fn XamlObjectWriter::services(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> @schema.ServiceContext {
  let names = self.names(object)
  @schema.ServiceContext::for_load(
    self.types.context,
    resolve_prefix=names.namespace_of,
    prefixes=() => {
      ReadOnlyArray::from_array(
        object.namespaces
        .to_array()
        .map(entry => { prefix: entry.0, namespace_uri: entry.1, }),
      )
    },
    resolve_type=text => names.registered_type(text),
  )
}

///|
/// The names of the document where `object` is.
fn XamlObjectWriter::names(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> @syntax.Names {
  let namespaces = object.namespaces
  {
    context: self.types.context,
    local_scope: self.settings.local_scope,
    namespace_of: prefix => namespaces.get(prefix),
  }
}
