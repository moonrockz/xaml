// What the names in a XAML document stand for: types, members and directives of a schema context, or
// unknown ones that keep their names (design D3, D17).

///|
/// A type that a document names. `definition` is `None` for an unknown type.
pub(all) struct NamedType {
  name : @nodes.XamlTypeName
  definition : @schema.XamlType?
  /// The namespace that the document names it in.
  namespace_uri : String
}

///|
/// Whether the type trims the white space around its objects.
pub fn NamedType::trims(self : NamedType) -> Bool {
  self.definition is Some(definition) &&
  definition.trims_surrounding_whitespace()
}

///|
/// A member that a document names. `definition` is `None` for an unknown member.
pub(all) struct NamedMember {
  name : @nodes.XamlMemberName
  definition : @schema.XamlMember?
}

///|
/// The member for a message: `Button.Content`, or the name of a directive.
pub fn NamedMember::label(self : NamedMember) -> String {
  match self.name {
    Member(owner~, name~) | Attached(owner~, name~) => "\{owner.name}.\{name}"
    Directive(name~, ..) | UnknownDirective(name~, ..) => name
  }
}

///|
/// The names of one document.
pub(all) struct Names {
  context : @schema.SchemaContext
  /// The scope of `clr-namespace:` URIs without an assembly.
  local_scope : String?
  /// The namespace of a prefix in the current scope, or `None` when it is not declared. The prefix `""`
  /// names the default namespace.
  namespace_of : (String) -> String?
}

///|
/// The namespace that a declaration node gives for `namespace_uri`: CLR-style namespaces are in the
/// local scope, as `XamlXmlReader` maps them to the local assembly. A malformed one stays as written,
/// because only the names that use it are errors.
pub fn Names::declared_namespace(
  self : Names,
  namespace_uri : String,
) -> String {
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
pub fn is_language_namespace(namespace_uri : String) -> Bool {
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
pub fn Names::type_of(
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
/// The identity of the registered type that `text`, such as `prefix:Name(x:String)`, names outside braces,
/// as System.Xaml `IXamlTypeResolver` gives it to converters and markup extensions.
pub fn Names::registered_type(
  self : Names,
  text : String,
) -> @nodes.XamlTypeName? {
  // The errors have no place in a document, and this tells only that there are some.
  let start : @nodes.SourcePosition = { line: 1, column: 1, offset: 0, }
  let name = @nodes.XamlTypeName::parse(text, self.namespace_of) catch {
    _ => return None
  }
  let identity = self.identity(name, { start, end: start, }) catch {
    _ => return None
  }
  self.context.get_type(identity).map(found => found.name)
}

///|
/// The type that `text` names in braces: `NameExtension` first. `span` is the range of an error.
pub fn Names::type_in_braces(
  self : Names,
  text : String,
  span : @nodes.SourceSpan,
) -> NamedType raise ReadError {
  let name = @nodes.XamlTypeName::parse(text, self.namespace_of) catch {
    UnknownTypeNamePrefix(..) as error =>
      raise read_error("undeclared-prefix", error.message(), span)
    error =>
      raise read_error("malformed-markup-extension", error.message(), span)
  }
  let type_arguments = name.type_arguments
    .iter()
    .collect()
    .map(argument => self.identity(argument, span))
  self.type_in_braces_of(name.namespace_uri, name.name, type_arguments, span)
}

///|
/// The type that `name` in the namespace `namespace_uri` names in braces, as `type_of` does elsewhere.
pub fn Names::type_in_braces_of(
  self : Names,
  namespace_uri : String,
  name : String,
  type_arguments : Array[@nodes.XamlTypeName],
  span : @nodes.SourceSpan,
) -> NamedType raise ReadError {
  let namespace_uri = self.normalized(namespace_uri, span)
  let found = self.context.lookup_type_in_braces(
    namespace_uri,
    name,
    arity=type_arguments.length(),
  ) catch {
    error => raise namespace_error(error, span)
  }
  self.closed(found, namespace_uri, name, type_arguments)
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
/// Whether the name is the directive `x:TypeArguments`.
pub fn XmlName::is_type_arguments(self : XmlName) -> Bool {
  self.local_name == "TypeArguments" &&
  is_language_namespace(self.namespace_uri)
}

///|
/// The types that `value`, the value of the `x:TypeArguments` attribute `attribute`, names, by their
/// identities. `span` is the range of the attribute.
pub fn Names::type_arguments(
  self : Names,
  attribute : XmlName,
  value : String,
  span : @nodes.SourceSpan,
) -> Array[@nodes.XamlTypeName] raise ReadError {
  let names = @nodes.XamlTypeName::parse_list(value, self.namespace_of) catch {
    error =>
      raise read_error(
        "malformed-type-arguments",
        "\{attribute.qualified()}: \{error.message()}",
        span,
      )
  }
  names.map(name => self.identity(name, span))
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
pub fn Names::attribute(
  self : Names,
  target : NamedType,
  name : XmlName,
) -> NamedMember raise ReadError {
  // An unprefixed attribute has no XML namespace, but its owner is in the default namespace.
  if name.is_dotted() && name.prefix == "" {
    let namespace_uri = (self.namespace_of)("").unwrap_or("")
    return self.dotted_member(target, { ..name, namespace_uri, })
  }
  self.attribute_of(target, name)
}

///|
/// The member that the attribute `name` sets on an object of type `target`. An unprefixed name with a
/// dot is in the default namespace here.
pub fn Names::attribute_of(
  self : Names,
  target : NamedType,
  name : XmlName,
) -> NamedMember raise ReadError {
  if name.is_dotted() {
    return self.dotted_member(target, name)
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
pub fn Names::named_argument(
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
  let namespace_uri = match (self.namespace_of)(prefix) {
    Some(namespace_uri) => namespace_uri
    None if prefix == "" => ""
    None => raise undeclared_prefix(prefix, span)
  }
  self.named_argument_of(target, { prefix, local_name, namespace_uri, span, })
}

///|
/// The member that the named argument `name` sets on the markup extension `target`. An unprefixed name
/// is in the default namespace here.
pub fn Names::named_argument_of(
  self : Names,
  target : NamedType,
  name : XmlName,
) -> NamedMember raise ReadError {
  if name.is_dotted() {
    return self.dotted_member(target, name)
  }
  let namespace_uri = if name.prefix == "" {
    target.namespace_uri
  } else {
    self.normalized(name.namespace_uri, name.span)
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
    unknown_is_member=name.prefix == "",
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
/// The member that `name`, which is `Owner.Member` with the owner in the namespace of the name, names on
/// an object of type `target`, as System.Xaml `XamlContext.GetDottedProperty` finds it (2F21).
pub fn Names::dotted_member(
  self : Names,
  target : NamedType,
  name : XmlName,
) -> NamedMember raise ReadError {
  let namespace_uri = name.namespace_uri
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
pub fn known_member(definition : @schema.XamlMember) -> NamedMember {
  { name: definition.member_name(), definition: Some(definition), }
}
