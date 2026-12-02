// Markup compatibility (design D17): a layer between the XML events and the rules of XAML, as WPF `XmlCompatibilityReader`
// is. It leaves out what a document marks as ignorable and picks one branch of alternate content.

///|
const CompatibilityNamespace = "http://schemas.openxmlformats.org/markup-compatibility/2006"

///|
/// The namespaces that are always understood (`XmlCompatibilityReader._predefinedNamespaces`).
let predefined_namespaces : ReadOnlyArray[String] = [
  @syntax.XmlnsNamespace,
  @schema.xml_namespace,
  "http://www.w3.org/2001/XMLSchema-instance",
  CompatibilityNamespace,
]

///|
/// The names of one namespace in a list, with `*` for all names.
type ListedNames = Map[String, Unit]

///|
/// An open element that has lists in compatibility attributes, or that is alternate content or one of its branches.
priv struct CompatibilityScope {
  depth : Int32
  /// The namespaces that the element lists as ignorable.
  ignorable : Map[String, Unit]
  /// The namespaces for which the element lists wrappers.
  wrapping : Array[String]
  /// The alternate content that the children of the element are in, if any.
  mut alternate : AlternateContent?
}

///|
/// An open `mc:AlternateContent` element.
priv struct AlternateContent {
  depth : Int32
  span : @nodes.SourceSpan
  mut has_choice : Bool
  /// Whether a choice has won.
  mut is_decided : Bool
  mut has_fallback : Bool
}

///|
/// What becomes of an element.
priv enum Fate {
  Kept
  /// The element goes and its content stays in its place.
  Unwrapped
  Dropped
}

///|
/// The XML events of a document without those that markup compatibility removes.
///
/// The text around removed elements stays in order. Declarations on removed elements are in scope for the names in their
/// content.
priv struct CompatibleXml {
  source : XmlSource
  namespaces : NamespaceMap
  /// How many elements of the document are open.
  mut depth : Int32
  /// The open elements that have a scope, the innermost last.
  scopes : Array[CompatibilityScope]
  /// The depths of the open elements that are unwrapped.
  wrappers : Array[Int32]
  /// How many open elements list each namespace that is ignored. Namespaces that are understood are not ignored.
  ignored : Map[String, Int32]
  /// The wrappers that the open elements list for each namespace, the nearest list last.
  processed : Map[String, Array[ListedNames]]
  /// The start tag of the root element of the document.
  mut root : @nodes.SourceSpan?
  /// Whether an element was kept.
  mut has_root : Bool
}

///|
fn CompatibleXml::new(
  text : String,
  namespaces : NamespaceMap,
) -> CompatibleXml {
  {
    source: XmlSource::new(text, read_as=uri => namespaces.read_as(uri)),
    namespaces,
    depth: 0,
    scopes: [],
    wrappers: [],
    ignored: Map([]),
    processed: Map([]),
    root: None,
    has_root: false,
  }
}

///|
/// `XmlSource::namespace_of`.
fn CompatibleXml::namespace_of(
  self : CompatibleXml,
  prefix : String,
) -> String? {
  self.source.namespace_of(prefix)
}

///|
fn CompatibleXml::read(self : CompatibleXml) -> XmlEvent raise ReadError {
  for ;; {
    let is_outside = self.depth == self.wrappers.length()
    let (start, is_empty) = match self.source.read() {
      Start(start) => (start, false)
      Empty(start) => (start, true)
      End(span) => {
        if self.leave() {
          continue
        }
        return End(span)
      }
      Text(content, span) as event => {
        if !is_outside {
          return event
        }
        if !self.has_root && !@syntax.is_space(content) {
          raise read_error(
            "missing-root", "the root element is removed, so its text is not in an object",
            span,
          )
        }
        continue
      }
      Eof => {
        guard !self.has_root && self.root is Some(span) else { return Eof }
        raise read_error(
          "missing-root", "markup compatibility removes every object of the document",
          span,
        )
      }
    }
    if self.root is None {
      self.root = Some(start.span)
    }
    self.depth += 1
    match self.enter(start) {
      Kept => {
        if is_outside && self.has_root {
          // A removed root element can have more content. System.Xaml reads one object.
          while !(self.source.read() is Eof) {

          }
          return Eof
        }
        self.has_root = true
        if is_empty {
          ignore(self.leave())
          return Empty(start)
        }
        return Start(start)
      }
      Unwrapped => {
        self.wrappers.push(self.depth)
        if is_empty {
          ignore(self.leave())
        }
      }
      Dropped => {
        if !is_empty {
          self.skip_content()
        }
        ignore(self.leave())
      }
    }
  }
}

///|
/// Read to the end tag of the element that is open. Only the rules of XML apply in it.
fn CompatibleXml::skip_content(self : CompatibleXml) -> Unit raise ReadError {
  let mut depth = 1
  while depth > 0 {
    match self.source.read() {
      Start(_) => depth += 1
      End(_) => depth -= 1
      Eof => return
      Empty(_) | Text(_) => ()
    }
  }
}

///|
/// End the innermost element. The result tells whether it is unwrapped.
fn CompatibleXml::leave(self : CompatibleXml) -> Bool raise ReadError {
  let is_unwrapped = self.wrappers.last() == Some(self.depth)
  if is_unwrapped {
    ignore(self.wrappers.pop())
  }
  if self.own_scope() is Some(scope) {
    ignore(self.scopes.pop())
    for uri in scope.ignorable.keys() {
      self.ignored.update(uri, count => {
        guard count is Some(count) && count > 1 else { None }
        Some(count - 1)
      })
    }
    for uri in scope.wrapping {
      if self.processed.get(uri) is Some(lists) {
        ignore(lists.pop())
      }
    }
    if scope.alternate is Some(alternate) &&
      alternate.depth == self.depth &&
      !alternate.has_choice {
      raise missing_choice(alternate.span)
    }
  }
  self.depth -= 1
  is_unwrapped
}

///|
/// The scope of the innermost element, if it has one.
fn CompatibleXml::own_scope(self : CompatibleXml) -> CompatibilityScope? {
  self.scopes.last().filter(scope => scope.depth == self.depth)
}

///|
/// The scope of the innermost element, which gets one.
fn CompatibleXml::open_scope(self : CompatibleXml) -> CompatibilityScope {
  if self.own_scope() is Some(scope) {
    return scope
  }
  let scope = {
    depth: self.depth,
    ignorable: Map([]),
    wrapping: [],
    alternate: None,
  }
  self.scopes.push(scope)
  scope
}

///|
/// The alternate content that the next child is in, if any.
fn CompatibleXml::alternate(self : CompatibleXml) -> AlternateContent? {
  self.scopes.last().bind(scope => scope.alternate)
}

///|
/// Read the compatibility attributes of `start`, which is open, leave out its ignored attributes and tell what becomes of
/// it (`XmlCompatibilityReader.ReadStartElement`).
fn CompatibleXml::enter(
  self : CompatibleXml,
  start : XmlStart,
) -> Fate raise ReadError {
  let name = start.name
  if name.namespace_uri == CompatibilityNamespace {
    return match name.local_name {
      "AlternateContent" => self.enter_alternate_content(start)
      "Choice" => self.enter_choice(start)
      "Fallback" => self.enter_fallback(start)
      _ => raise unknown_name(name, "an element", start.span)
    }
  }
  let alternate = self.alternate()
  self.read_attributes(start)
  if self.ignored.contains(name.namespace_uri) {
    if !self.is_wrapper(name) {
      return Dropped
    }
    // The children of a wrapper take its place.
    if self.own_scope() is Some(scope) {
      scope.alternate = alternate
    }
    return Unwrapped
  }
  // As in WPF, an element that has lists of its own is not checked: its scope is not that of the alternate content.
  if self.alternate() is Some(_) {
    raise invalid_child(start)
  }
  Kept
}

///|
/// Whether the nearest list for the namespace of `name` has it as a wrapper.
fn CompatibleXml::is_wrapper(self : CompatibleXml, name : XmlName) -> Bool {
  self.processed.get(name.namespace_uri).bind(lists => lists.last())
  is Some(names) &&
  (names.contains(name.local_name) || names.contains("*"))
}

///|
/// Read the compatibility attributes of `start` and remove them and the ignored attributes
/// (`XmlCompatibilityReader.ScanForCompatibility`).
fn CompatibleXml::read_attributes(
  self : CompatibleXml,
  start : XmlStart,
) -> Unit raise ReadError {
  let lists : Array[(XmlAttribute, Map[String, ListedNames])] = []
  let mut is_marked = false
  for attribute in start.attributes {
    let { name, value, span, .. } = attribute
    guard name.namespace_uri == CompatibilityNamespace else { continue }
    is_marked = true
    match name.local_name {
      "Ignorable" => {
        let scope = self.open_scope()
        for prefix in list_entries(value) {
          let uri = self.listed_namespace(prefix, attribute)
          if !scope.ignorable.contains(uri) {
            scope.ignorable.set(uri, ())
            if !self.namespaces.is_understood(uri) {
              self.ignored.update_or_default(uri, 1, count => count + 1)
            }
          }
        }
      }
      "MustUnderstand" =>
        for prefix in list_entries(value) {
          let uri = self.listed_namespace(prefix, attribute)
          if !self.namespaces.is_understood(uri) {
            raise read_error(
              "not-understood",
              "\{name.qualified()}: the namespace \{quoted(uri)} must be understood, and it is not",
              span,
            )
          }
        }
      "ProcessContent" => {
        let scope = self.open_scope()
        let listed = self.listed_names(attribute)
        for uri, names in listed {
          scope.wrapping.push(uri)
          self.processed.get_or_init(uri, () => []).push(names)
        }
        lists.push((attribute, listed))
      }
      "PreserveElements" | "PreserveAttributes" => {
        // Nothing is preserved, as in WPF.
        ignore(self.open_scope())
        lists.push((attribute, self.listed_names(attribute)))
      }
      _ => raise unknown_name(name, "an attribute", span)
    }
  }
  for entry in lists {
    let (attribute, listed) = entry
    for uri in listed.keys() {
      guard self.own_scope() is Some(scope) && scope.ignorable.contains(uri) else {
        raise read_error(
          "not-ignorable",
          "\{attribute.name.qualified()}: the namespace \{quoted(uri)} must be declared ignorable first, with Ignorable on the same element",
          attribute.span,
        )
      }
    }
  }
  if is_marked || !self.ignored.is_empty() {
    start.attributes.retain(attribute => {
      let uri = attribute.name.namespace_uri
      uri != CompatibilityNamespace && !self.ignored.contains(uri)
    })
  }
}

///|
/// What `String.Trim` of .NET removes from a list, as far as XML allows it.
const ListSpace = "\t\n\r \u{85}\u{A0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}"

///|
/// The entries of a list. Only spaces separate them, as in WPF.
fn list_entries(value : String) -> Iter[String] {
  value
  .trim(chars=ListSpace)
  .split(" ")
  .filter(entry => !entry.is_empty())
  .map(entry => entry.to_owned())
}

///|
/// The namespace of `prefix` in the list that `attribute` holds.
fn CompatibleXml::listed_namespace(
  self : CompatibleXml,
  prefix : String,
  attribute : XmlAttribute,
) -> String raise ReadError {
  // `XmlReader.LookupNamespace` knows this prefix, which names cannot have.
  if prefix == "xmlns" {
    return @syntax.XmlnsNamespace
  }
  guard self.namespace_of(prefix) is Some(uri) else {
    raise read_error(
      "undeclared-prefix",
      "\{attribute.name.qualified()}: the namespace prefix \{quoted(prefix)} is not declared",
      attribute.span,
    )
  }
  uri
}

///|
/// The names `prefix:Name` and `prefix:*` in the list that `attribute` holds, by namespace
/// (`XmlCompatibilityReader.ParseContentToNamespaceElementPair`).
fn CompatibleXml::listed_names(
  self : CompatibleXml,
  attribute : XmlAttribute,
) -> Map[String, ListedNames] raise ReadError {
  let error = (problem : String) => {
    read_error(
      "malformed-compatibility-list",
      "\{attribute.name.qualified()}: \{problem}",
      attribute.span,
    )
  }
  let listed : Map[String, ListedNames] = Map([])
  for entry in list_entries(attribute.value) {
    guard entry.split(":").map(part => part.to_owned()).collect()
      is [prefix, name] &&
      prefix != "" &&
      name != "" else {
      raise error(
        "the format is not valid: \{quoted(entry)} is not prefix:Name or prefix:*",
      )
    }
    let uri = self.listed_namespace(prefix, attribute)
    if name != "*" && !@nodes.is_ncname(name) {
      raise error("\{quoted(name)} is not a valid XML name")
    }
    let names = listed.get_or_init(uri, () => Map([]))
    if names.contains(name) || names.contains("*") {
      raise error(
        "duplicate declaration of \{quoted(name)} in the namespace \{quoted(uri)}",
      )
    }
    if name == "*" && !names.is_empty() {
      raise error(
        "the namespace \{quoted(uri)} cannot have both a specific and a wildcard declaration",
      )
    }
    names.set(name, ())
  }
  listed
}

///|
/// Enter `mc:AlternateContent` (`XmlCompatibilityReader.HandleAlternateContent`). Its attributes have no effect, apart from
/// those of markup compatibility.
fn CompatibleXml::enter_alternate_content(
  self : CompatibleXml,
  start : XmlStart,
) -> Fate raise ReadError {
  if self.alternate() is Some(_) {
    raise invalid_child(start)
  }
  self.read_attributes(start)
  self.open_scope().alternate = Some({
    depth: self.depth,
    span: start.span,
    has_choice: false,
    is_decided: false,
    has_fallback: false,
  })
  Unwrapped
}

///|
/// Enter `mc:Choice` (`XmlCompatibilityReader.HandleChoice`).
fn CompatibleXml::enter_choice(
  self : CompatibleXml,
  start : XmlStart,
) -> Fate raise ReadError {
  let name = start.name.qualified()
  guard self.alternate() is Some(alternate) else {
    raise alternate_error(
      "\{name} is valid only in AlternateContent",
      start.span,
    )
  }
  if alternate.has_fallback {
    raise alternate_error("\{name} cannot follow a Fallback", start.span)
  }
  let is_requires = (attribute : XmlAttribute) => {
    attribute.name.prefix == "" && attribute.name.local_name == "Requires"
  }
  guard start.attributes.iter().find_first(is_requires) is Some(requires) else {
    raise alternate_error(
      "\{name} must contain a Requires attribute",
      start.span,
    )
  }
  let no_prefix = () => {
    alternate_error(
      "the Requires attribute of \{name} must contain a valid namespace prefix",
      requires.span,
    )
  }
  if requires.value == "" {
    raise no_prefix()
  }
  self.read_attributes(start)
  start.attributes.retain(attribute => !is_requires(attribute))
  reject_attributes(start)
  if alternate.is_decided {
    return Dropped
  }
  alternate.has_choice = true
  let prefixes = list_entries(requires.value).collect()
  if prefixes.is_empty() {
    raise no_prefix()
  }
  for prefix in prefixes {
    let uri = self.listed_namespace(prefix, requires)
    if !self.namespaces.is_understood(uri) {
      return Dropped
    }
  }
  alternate.is_decided = true
  self.enter_branch()
}

///|
/// Enter `mc:Fallback` (`XmlCompatibilityReader.HandleFallback`).
fn CompatibleXml::enter_fallback(
  self : CompatibleXml,
  start : XmlStart,
) -> Fate raise ReadError {
  let name = start.name.qualified()
  guard self.alternate() is Some(alternate) else {
    raise alternate_error(
      "\{name} is valid only in AlternateContent",
      start.span,
    )
  }
  if !alternate.has_choice {
    raise missing_choice(start.span)
  }
  if alternate.has_fallback {
    raise alternate_error(
      "AlternateContent must contain only one Fallback",
      start.span,
    )
  }
  alternate.has_fallback = true
  self.read_attributes(start)
  reject_attributes(start)
  if alternate.is_decided {
    Dropped
  } else {
    self.enter_branch()
  }
}

///|
/// Enter the branch whose content stays. Its children are not those of the alternate content, so it has a scope.
fn CompatibleXml::enter_branch(self : CompatibleXml) -> Fate {
  ignore(self.open_scope())
  Unwrapped
}

///|
/// Check that the branch `start` of alternate content has no attribute left.
fn reject_attributes(start : XmlStart) -> Unit raise ReadError {
  if start.first_attribute() is Some((attribute, span)) {
    raise alternate_error(
      "the attribute \{attribute} is not valid for \{start.name.qualified()}",
      span,
    )
  }
}

///|
fn alternate_error(message : String, span : @nodes.SourceSpan) -> ReadError {
  read_error("malformed-alternate-content", message, span)
}

///|
fn missing_choice(span : @nodes.SourceSpan) -> ReadError {
  alternate_error(
    "AlternateContent must contain one or more Choice elements", span,
  )
}

///|
fn invalid_child(start : XmlStart) -> ReadError {
  alternate_error(
    "\{start.name.qualified()} is not a valid child of AlternateContent, which has only Choice and Fallback elements",
    start.span,
  )
}

///|
/// The error for `name`, which markup compatibility does not have as `kind`.
fn unknown_name(
  name : XmlName,
  kind : String,
  span : @nodes.SourceSpan,
) -> ReadError {
  read_error(
    "unknown-compatibility-name",
    "\{name.qualified()} is not recognized as \{kind} of markup compatibility",
    span,
  )
}
