// What the names in a XAML document stand for: types, members and directives of a schema context, or
// unknown ones that keep their names (design D3, D17).

///|
/// A type that a document names. `definition` is `None` for an unknown type.
priv struct NamedType {
  name : @nodes.XamlTypeName
  definition : @schema.XamlType?
  /// The namespace that the document names it in.
  namespace_uri : String
}

///|
/// Whether the type trims the white space around its objects.
fn NamedType::trims(self : NamedType) -> Bool {
  self.definition is Some(definition) &&
  definition.trims_surrounding_whitespace()
}

///|
/// A member that a document names. `definition` is `None` for an unknown member.
priv struct NamedMember {
  name : @nodes.XamlMemberName
  definition : @schema.XamlMember?
}

///|
/// The member for a message: `Button.Content`, or the name of a directive.
fn NamedMember::label(self : NamedMember) -> String {
  match self.name {
    Member(owner~, name~) | Attached(owner~, name~) => "\{owner.name}.\{name}"
    Directive(name~, ..) | UnknownDirective(name~, ..) => name
  }
}

///|
/// The names of one document, in the scope of its last XML event.
priv struct Names {
  context : @schema.SchemaContext
  /// The scope of `clr-namespace:` URIs without an assembly.
  local_scope : String?
  xml : XmlSource
}

///|
/// The namespace that a declaration node gives for `namespace_uri`: CLR-style namespaces are in the
/// local scope, as `XamlXmlReader` maps them to the local assembly. A malformed one stays as written,
/// because only the names that use it are errors.
fn Names::declared_namespace(self : Names, namespace_uri : String) -> String {
  @schema.normalize_clr_namespace(namespace_uri, local_scope?=self.local_scope) catch {
    _ => namespace_uri
  }
}

///|
/// The namespace that a name written in `namespace_uri` belongs to: CLR-style namespaces are in the
/// local scope, and both XAML language URIs are the 2006 one, also for names that nothing is
/// registered as. `span` is the range of the name.
fn Names::normalized(
  self : Names,
  namespace_uri : String,
  span : @nodes.SourceSpan,
) -> String raise ReadError {
  if is_language_namespace(namespace_uri) {
    return @nodes.xaml_language_namespace
  }
  @schema.normalize_clr_namespace(namespace_uri, local_scope?=self.local_scope) catch {
    error => raise namespace_error(error, span)
  }
}

///|
fn is_language_namespace(namespace_uri : String) -> Bool {
  namespace_uri == @nodes.xaml_language_namespace ||
  namespace_uri == @schema.xaml_language_namespace_2009
}

///|
fn namespace_error(
  error : @schema.NamespaceError,
  span : @nodes.SourceSpan,
) -> ReadError {
  let code = match error {
    MalformedClrNamespace(..) => "malformed-namespace"
    AmbiguousType(..) => "ambiguous-type"
  }
  read_error(code, error.message(), span)
}

///|
/// The type `name` of the namespace `namespace_uri`, closed over `type_arguments`, which are named by
/// their identities. A name outside braces is the type `name`, else the type `nameExtension`, for an
/// element, the owner of a member and a type argument alike (System.Xaml `XamlNamespace.GetXamlType`).
/// `span` is the range of an error.
fn Names::type_of(
  self : Names,
  namespace_uri : String,
  name : String,
  type_arguments : Array[@nodes.XamlTypeName],
  span : @nodes.SourceSpan,
) -> NamedType raise ReadError {
  let namespace_uri = self.normalized(namespace_uri, span)
  let arity = type_arguments.length()
  let found = try {
    match self.context.lookup_type_in(namespace_uri, name, arity~) {
      None =>
        self.context.lookup_type_in(namespace_uri, name + "Extension", arity~)
      found => found
    }
  } catch {
    error => raise namespace_error(error, span)
  }
  self.closed(found, namespace_uri, name, type_arguments)
}

///|
/// The type that `text` names in braces: `NameExtension` first. `span` is the range of an error.
fn Names::type_in_braces(
  self : Names,
  text : String,
  span : @nodes.SourceSpan,
) -> NamedType raise ReadError {
  let name = @nodes.XamlTypeName::parse(text, prefix => {
    self.xml.namespace_of(prefix)
  }) catch {
    UnknownTypeNamePrefix(..) as error =>
      raise read_error("undeclared-prefix", error.message(), span)
    error =>
      raise read_error("malformed-markup-extension", error.message(), span)
  }
  let type_arguments = name.type_arguments
    .iter()
    .collect()
    .map(argument => self.identity(argument, span))
  let namespace_uri = self.normalized(name.namespace_uri, span)
  let found = self.context.lookup_type_in_braces(
    namespace_uri,
    name.name,
    arity=type_arguments.length(),
  ) catch {
    error => raise namespace_error(error, span)
  }
  self.closed(found, namespace_uri, name.name, type_arguments)
}

///|
/// The type that a document names as `name` in `namespace_uri` with `type_arguments`. `found` is its
/// registered type, open when it is generic.
fn Names::closed(
  self : Names,
  found : @schema.XamlType?,
  namespace_uri : String,
  name : String,
  type_arguments : Array[@nodes.XamlTypeName],
) -> NamedType {
  guard found is Some(type_) else {
    return {
      name: @nodes.XamlTypeName::new(namespace_uri, name, type_arguments~),
      definition: None,
      namespace_uri,
    }
  }
  if type_arguments.is_empty() {
    return { name: type_.name, definition: found, namespace_uri, }
  }
  let identity = type_.name
  let type_name = @nodes.XamlTypeName::new(
    identity.namespace_uri,
    identity.name,
    type_arguments~,
  )
  match self.context.get_type(type_name) {
    None =>
      // A generic type with an unknown type argument is unknown, so its name stays as written.
      {
        name: @nodes.XamlTypeName::new(
          identity.namespace_uri,
          name,
          type_arguments~,
        ),
        definition: None,
        namespace_uri,
      }
    definition => { name: type_name, definition, namespace_uri, }
  }
}

///|
/// Whether `name` is the directive `x:TypeArguments`.
fn is_type_arguments(name : XmlName) -> Bool {
  name.local_name == "TypeArguments" &&
  is_language_namespace(name.namespace_uri)
}

///|
/// The types that the value of the `x:TypeArguments` attribute `attribute` names, by their identities.
fn Names::type_arguments(
  self : Names,
  attribute : XmlAttribute,
) -> Array[@nodes.XamlTypeName] raise ReadError {
  let names = @nodes.XamlTypeName::parse_list(attribute.value, prefix => {
    self.xml.namespace_of(prefix)
  }) catch {
    error =>
      raise read_error(
        "malformed-type-arguments",
        "\{attribute.name.qualified()}: \{error.message()}",
        attribute.span,
      )
  }
  names.map(name => self.identity(name, attribute.span))
}

///|
/// A type name of which the first type arguments are resolved.
priv struct PartialName {
  name : @nodes.XamlTypeName
  type_arguments : Array[@nodes.XamlTypeName]
}

///|
/// `name` with each type name in it, at any depth, replaced by the identity of its type.
fn Names::identity(
  self : Names,
  name : @nodes.XamlTypeName,
  span : @nodes.SourceSpan,
) -> @nodes.XamlTypeName raise ReadError {
  let outer = []
  let mut current = { name, type_arguments: [], }
  for ;; {
    let name = current.name
    let resolved = current.type_arguments.length()
    if resolved < name.arity() {
      outer.push(current)
      current = { name: name.type_arguments[resolved], type_arguments: [], }
      continue
    }
    let found = self.type_of(
      name.namespace_uri,
      name.name,
      current.type_arguments,
      span,
    )
    guard outer.pop() is Some(parent) else { return found.name }
    parent.type_arguments.push(found.name)
    current = parent
  }
}

///|
/// The member that the attribute `name` sets on an object of type `target`.
fn Names::attribute(
  self : Names,
  target : NamedType,
  name : XmlName,
) -> NamedMember raise ReadError {
  if is_dotted(name) {
    // An unprefixed attribute has no XML namespace, but its owner is in the default namespace.
    let namespace_uri = if name.prefix == "" {
      self.xml.namespace_of("").unwrap_or("")
    } else {
      name.namespace_uri
    }
    return self.dotted_member(target, name, namespace_uri)
  }
  // An unprefixed attribute is a member of the element, never a directive.
  let namespace_uri = if name.prefix == "" {
    target.namespace_uri
  } else {
    self.normalized(name.namespace_uri, name.span)
  }
  self.simple_member(
    target,
    name,
    namespace_uri,
    own_namespace=namespace_uri == target.namespace_uri,
    unknown_is_member=namespace_uri == target.namespace_uri,
  )
}

///|
/// The member that the named argument `text` sets on the markup extension `target`. `span` is the range
/// of an error.
fn Names::named_argument(
  self : Names,
  target : NamedType,
  text : String,
  span : @nodes.SourceSpan,
) -> NamedMember raise ReadError {
  guard split_qname(text) is Some((prefix, local_name)) &&
    local_name.find(".") != Some(local_name.length() - 1) else {
    raise read_error(
      "malformed-markup-extension",
      "\{quoted(text)} is not the name of an argument",
      span,
    )
  }
  let namespace_uri = match self.xml.namespace_of(prefix) {
    Some(namespace_uri) => namespace_uri
    None if prefix == "" => ""
    None => raise undeclared_prefix(prefix, span)
  }
  let name = { prefix, local_name, namespace_uri, span, }
  if is_dotted(name) {
    return self.dotted_member(target, name, namespace_uri)
  }
  let namespace_uri = if prefix == "" {
    target.namespace_uri
  } else {
    self.normalized(namespace_uri, span)
  }
  // `XamlType.GetXamlNamespaces` gives all the namespaces that a known type is in.
  let own_namespace = namespace_uri == target.namespace_uri ||
    (
      target.definition is Some(definition) &&
      definition.namespaces.contains(namespace_uri)
    )
  // `MeScanner` passes no namespace for the extension, so `XamlContext.GetNoDotAttributeProperty` makes
  // an unknown name with a prefix a directive.
  self.simple_member(
    target,
    name,
    namespace_uri,
    own_namespace~,
    unknown_is_member=prefix == "",
  )
}

///|
/// The member that `name`, which has no dot and is in `namespace_uri`, names on an object of type
/// `target`. `own_namespace` tells whether that is a namespace of `target`, and `unknown_is_member`
/// whether a name that nothing is registered as is a member of `target` and not a directive.
fn Names::simple_member(
  self : Names,
  target : NamedType,
  name : XmlName,
  namespace_uri : String,
  own_namespace~ : Bool,
  unknown_is_member~ : Bool,
) -> NamedMember {
  let local_name = name.local_name
  if own_namespace && own_or_attachable(target, local_name) is Some(found) {
    return known_member(found)
  }
  let directive = if name.prefix == "" {
    None
  } else {
    self.context.directive(namespace_uri, local_name)
  }
  let unknown : @nodes.XamlMemberName = match directive {
    Some(found) if found.allowed_locations.attribute =>
      return known_member(found)
    Some(_) => UnknownDirective(namespace_uri~, name=local_name)
    None if unknown_is_member => Member(owner=target.name, name=local_name)
    None => Directive(namespace_uri~, name=local_name)
  }
  { name: unknown, definition: None, }
}

///|
/// The member that `name`, which is `Owner.Member` with the owner in `namespace_uri`, names on an
/// object of type `target`, as System.Xaml `XamlContext.GetDottedProperty` finds it (2F21).
fn Names::dotted_member(
  self : Names,
  target : NamedType,
  name : XmlName,
  namespace_uri : String,
) -> NamedMember raise ReadError {
  let dot = name.local_name.find(".").unwrap_or(0)
  let owner_name = name.local_name[:dot].to_owned()
  let member_name = name.local_name[dot + 1:].to_owned()
  if member_name == "" {
    raise read_error(
      "malformed-member-name",
      "\{quoted(name.local_name)} is not a member name: nothing follows the \".\"",
      name.span,
    )
  }
  // A dotted name cannot give type arguments, so on an object of a generic type the owner can be that
  // type, closed as the object is.
  let is_own_generic_type = target.definition is Some(_) &&
    target.name.arity() > 0 &&
    self.type_of(
      namespace_uri,
      owner_name,
      target.name.type_arguments.iter().collect(),
      name.span,
    ).name ==
    target.name
  if is_own_generic_type &&
    own_or_attachable(target, member_name) is Some(found) {
    return known_member(found)
  }
  let owner = self.type_of(namespace_uri, owner_name, [], name.span)
  // Every object is an `x:Object`, an object of an unknown type too.
  let is_owner = owner.name == @schema.object_type ||
    self.context.is_assignable(target.name, owner.name)
  let found = if is_owner {
    own_or_attachable(owner, member_name)
  } else {
    owner.definition.bind(t => t.attached_member(member_name))
  }
  match found {
    Some(found) => known_member(found)
    None if is_own_generic_type =>
      { name: Member(owner=target.name, name=member_name), definition: None, }
    None if is_owner =>
      { name: Member(owner=owner.name, name=member_name), definition: None, }
    None =>
      { name: Attached(owner=owner.name, name=member_name), definition: None, }
  }
}

///|
/// The instance member `name` of `target`, else its attachable member.
fn own_or_attachable(target : NamedType, name : String) -> @schema.XamlMember? {
  guard target.definition is Some(definition) else { return None }
  match definition.find_member(name) {
    Some(found) => Some(found)
    None => definition.attached_member(name)
  }
}

///|
fn known_member(definition : @schema.XamlMember) -> NamedMember {
  { name: definition.member_name(), definition: Some(definition), }
}

///|
/// Whether `name` has the form `Owner.Member`.
fn is_dotted(name : XmlName) -> Bool {
  name.local_name.contains(".")
}
