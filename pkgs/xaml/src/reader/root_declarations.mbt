// The namespaces that the object reader declares on the root.

///|
/// The prefixes of the namespaces that a saved document uses, each given when it is first asked for.
priv struct RootDeclarations {
  context : @schema.SchemaContext
  prefixes : Map[String, String]
  taken : Map[String, Unit]
}

///|
fn RootDeclarations::new(context : @schema.SchemaContext) -> RootDeclarations {
  { context, prefixes: Map([]), taken: Map([]), }
}

///|
/// The prefix of `namespace_uri`. The first namespace other than the XAML language namespace has the empty one,
/// which is the namespace of the root unless that is the XAML language namespace. Taken prefixes get a number
/// (System.Xaml `SerializerContext.FindPrefix`).
fn RootDeclarations::prefix_of(
  self : RootDeclarations,
  namespace_uri : String,
) -> String {
  if self.prefixes.get(namespace_uri) is Some(prefix) {
    return prefix
  }
  let base = self.context
    .preferred_prefix(namespace_uri)
    .unwrap_or_else(() => default_prefix(namespace_uri))
  let mut prefix = if base != "x" && !self.taken.contains("") {
    ""
  } else {
    base
  }
  let mut number = 0
  while self.taken.contains(prefix) {
    number += 1
    prefix = "\{base}\{number}"
  }
  self.prefixes[namespace_uri] = prefix
  self.taken[prefix] = ()
  prefix
}

///|
/// The prefix of a namespace without a preferred one: for a CLR-style namespace the first letters of its segments,
/// and `local` without a scope (System.Xaml `XamlSchemaContext.GetPrefixForClrNs`).
fn default_prefix(namespace_uri : String) -> String {
  guard namespace_uri.strip_prefix("clr-namespace:") is Some(clr) else {
    return "p"
  }
  let (segments, scope) = match clr.find(";assembly=") {
    Some(index) => (clr[:index], clr[index + ";assembly=".length():])
    None => (clr, "")
  }
  let initials = StringBuilder()
  for segment in segments.split(".") {
    if segment.iter().head() is Some(initial) {
      initials.write_char(initial)
    }
  }
  match initials.to_string().to_lower() {
    _ if scope.is_empty() => "local"
    "x" | "xml" => "p"
    "" => "local"
    initials => initials
  }
}

///|
/// The text of the type `name` with the prefixes of the document.
fn RootDeclarations::type_text(
  self : RootDeclarations,
  name : @nodes.XamlTypeName,
) -> String raise SaveFailure {
  name.to_text(uri => Some(self.prefix_of(uri))) catch {
    error =>
      raise SaveFailure("cannot write the type \{name}: \{error.message()}")
  }
}

///|
/// Give a prefix to every namespace that the nodes of the objects use, in document order but with the members of
/// each object unsorted (System.Xaml `MarkupInfo.FindNamespace`).
fn RootDeclarations::find_namespaces(
  self : RootDeclarations,
  objects : Array[DescribedObject],
) -> Unit {
  // Each open object with the positions of its next member and of the next value in it.
  let open = [(objects[0], 0, 0)]
  self.find_namespace_of_type(objects[0])
  while open.pop() is Some((object, next_member, next_child)) {
    guard object.members.get(next_member) is Some(member_) else { continue }
    if next_child == 0 {
      self.find_namespace_of_member(member_.name)
    }
    if member_.children.get(next_child) is Some(child) {
      open.push((object, next_member, next_child + 1))
      if child is Object(index) {
        self.find_namespace_of_type(objects[index])
        open.push((objects[index], 0, 0))
      }
    } else {
      open.push((object, next_member + 1, 0))
    }
  }
}

///|
fn RootDeclarations::find_namespace_of_type(
  self : RootDeclarations,
  object : DescribedObject,
) -> Unit {
  if object.is_retrieved {
    return
  }
  let pending = [object.type_.name]
  while pending.pop() is Some({ namespace_uri, type_arguments, .. }) {
    ignore(self.prefix_of(namespace_uri))
    if !type_arguments.is_empty() {
      // For `x:TypeArguments`.
      ignore(self.prefix_of(@nodes.xaml_language_namespace))
    }
    for argument in type_arguments.rev_iter() {
      pending.push(argument)
    }
  }
}

///|
fn RootDeclarations::find_namespace_of_member(
  self : RootDeclarations,
  name : @nodes.XamlMemberName,
) -> Unit {
  match name {
    Attached(owner~, ..) => ignore(self.prefix_of(owner.namespace_uri))
    Directive(namespace_uri~, ..) if namespace_uri != @schema.xml_namespace &&
      !is_implicit(name) => ignore(self.prefix_of(namespace_uri))
    _ => ()
  }
}

///|
/// Whether the text of a document shows the values of the directive and not its name (System.Xaml
/// `XamlXmlWriter.IsImplicit`).
fn is_implicit(name : @nodes.XamlMemberName) -> Bool {
  name == @syntax.items_directive ||
  name == @syntax.initialization_directive ||
  name == @syntax.positional_parameters_directive
}

///|
/// The declarations, sorted by prefix in code unit order.
fn RootDeclarations::sorted(
  self : RootDeclarations,
) -> Array[@schema.NamespaceDeclaration] {
  let declarations = self.prefixes
    .iter()
    .map(entry => @schema.NamespaceDeclaration::{
      prefix: entry.1,
      namespace_uri: entry.0,
    })
    .collect()
  declarations.sort_by((left, right) => {
    left.prefix.lexical_compare(right.prefix)
  })
  declarations
}
