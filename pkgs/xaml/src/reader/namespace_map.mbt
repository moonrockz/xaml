// Which namespace the names of a document are in: older namespaces are read as the namespace that subsumes them
// (design D17).

///|
/// The namespaces that a document uses, each looked up once, as WPF `XmlCompatibilityReader` maps them.
priv struct NamespaceMap {
  context : @schema.SchemaContext
  local_scope : String?
  /// The namespaces that are understood whatever the schema context registers.
  understood : Map[String, Unit]
  /// What each declared namespace is read as.
  found : Map[String, String]
}

///|
/// `understood_namespaces` are those that the host understands.
fn NamespaceMap::new(
  context : @schema.SchemaContext,
  local_scope : String?,
  understood_namespaces : ReadOnlyArray[String],
) -> NamespaceMap {
  let map = { context, local_scope, understood: Map([]), found: Map([]), }
  for uri in predefined_namespaces {
    map.understood.set(uri, ())
  }
  for uri in understood_namespaces {
    // The two spellings of a CLR-style namespace in the local scope are one namespace.
    map.understood.set(map.in_local_scope(uri), ())
  }
  map
}

///|
/// The namespace that the declared `namespace_uri` is read as: the newest one that subsumes it, or itself.
fn NamespaceMap::read_as(self : NamespaceMap, namespace_uri : String) -> String {
  self.found.get_or_init(namespace_uri, () => {
    self
    .supported(namespace_uri)
    .unwrap_or_else(() => self.in_local_scope(namespace_uri))
  })
}

///|
/// The namespace that `namespace_uri` is read as, or `None` when neither the host nor the schema context supports it.
fn NamespaceMap::supported(
  self : NamespaceMap,
  namespace_uri : String,
) -> String? {
  self.context.compatible_namespace(
    namespace_uri,
    local_scope?=self.local_scope,
    is_understood=uri => self.understood.contains(uri),
  )
}

///|
/// `namespace_uri` with the local scope when it is CLR-style and has no scope. A malformed one stays as written, because
/// only the names that use it are errors.
fn NamespaceMap::in_local_scope(
  self : NamespaceMap,
  namespace_uri : String,
) -> String {
  @schema.normalize_clr_namespace(namespace_uri, local_scope?=self.local_scope) catch {
    _ => namespace_uri
  }
}

///|
/// Whether `namespace_uri`, which is a namespace that `read_as` gives, is understood
/// (`XmlCompatibilityReader.IsNamespaceKnown`).
fn NamespaceMap::is_understood(
  self : NamespaceMap,
  namespace_uri : String,
) -> Bool {
  self.supported(namespace_uri) is Some(_)
}
