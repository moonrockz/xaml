// The objects of a graph that are written once, and their names (design D24).

///|
/// An object of the graph, in contrast to a value.
priv struct KnownObject {
  handle : @nodes.XamlObject
  number : Int32
  /// Whether the object has a place in some name scope.
  mut is_placed : Bool
  /// Whether the attached members of the text that the object is written as are being described.
  mut is_open_text : Bool
}

///|
/// The objects of a save by key and by hash, if the key has one.
priv struct IdentityTable {
  buckets : Map[(Int32, Int32?), Array[KnownObject]]
  mut count : Int32
}

///|
/// The object that `handle` stands for, unless it stands for a value.
fn IdentityTable::object_of(
  self : IdentityTable,
  handle : @nodes.XamlObject,
) -> KnownObject? {
  if handle.is_value() {
    return None
  }
  let bucket = self.buckets.get_or_init(
    (handle.key_id(), handle.object_hash()),
    () => [],
  )
  for known in bucket {
    if known.handle == handle {
      return Some(known)
    }
  }
  let known = {
    handle,
    number: self.count,
    is_placed: false,
    is_open_text: false,
  }
  bucket.push(known)
  self.count += 1
  Some(known)
}

///|
/// A name scope of the saved document, as the object writer has it.
priv struct SavedScope {
  /// The enclosing scope. The root scope has none.
  parent : Int32?
  /// The index of the object that has the scope.
  owner : Int32
}

///|
/// A name that a converter or value serializer got for an object that had no place in the scope yet.
priv struct RequestedName {
  name : String
  /// The index of the object that has it.
  mut owner : Int32?
}

///|
/// The names and the places of the objects that are written once.
priv struct NameTable {
  identities : IdentityTable
  scopes : Array[SavedScope]
  /// The scope of what is described now.
  mut scope : Int32
  /// The index of each object by scope and number.
  definitions : Map[(Int32, Int32), Int32]
  /// The keys of `definitions` in the order in which they came.
  places : Array[(Int32, Int32)]
  requests : Map[(Int32, Int32), RequestedName]
  /// The indexes of each `x:Reference` object and of the object that it stands for.
  references : Array[(Int32, Int32)]
  mut next_name : Int32
  /// The names from `new_name`.
  generated : Map[String, Unit]
  /// The names of objects that look like generated ones.
  taken : Map[String, Unit]
  /// Whether an object came later whose own name is in `generated`.
  mut has_clash : Bool
  /// What went wrong in a name request, which cannot raise.
  mut failed_request : SaveFailure?
}

///|
fn NameTable::new(taken : Map[String, Unit]) -> NameTable {
  {
    identities: { buckets: Map([]), count: 0, },
    scopes: [{ parent: None, owner: 0, }],
    scope: 0,
    definitions: Map([]),
    places: [],
    requests: Map([]),
    references: [],
    next_name: 0,
    generated: Map([]),
    taken,
    has_clash: false,
    failed_request: None,
  }
}

///|
let generated_prefix : String = "__ReferenceID"

///|
/// A new name (System.Xaml `SerializerContext.AllocateIdentifier`), which no object is known to have.
fn NameTable::new_name(self : NameTable) -> String {
  for ;; {
    let name = "\{generated_prefix}\{self.next_name}"
    self.next_name += 1
    if !self.taken.contains(name) {
      self.generated[name] = ()
      return name
    }
  }
}

///|
/// Keep generated names away from `name`, which an object has. A document with generated names gives such names to the
/// `x:Name` aliases when it is loaded.
fn NameTable::take(self : NameTable, name : String) -> String {
  if name.has_prefix(generated_prefix) {
    self.taken[name] = ()
    self.has_clash = self.has_clash || self.generated.contains(name)
  }
  name
}

///|
/// The index of the object that `handle` stands for, in the current scope or the nearest enclosing one that has it
/// (System.Xaml `ReferenceTable.Find`).
fn NameTable::find(self : NameTable, handle : @nodes.XamlObject) -> Int32? {
  guard self.identities.object_of(handle)
    is Some({ number, is_placed: true, .. }) else {
    return None
  }
  for next = Some(self.scope) {
    guard next is Some(scope) else { break None }
    if self.definitions.get((scope, number)) is Some(index) {
      break Some(index)
    }
    continue self.scopes[scope].parent
  }
}

///|
/// The name of the object `index`, which the document needs.
fn GraphWalk::name_of(self : GraphWalk, index : Int32) -> String {
  let object = self.objects[index]
  object.needs_name = true
  if object.name is Some(name) {
    return name
  }
  let name = self.names.new_name()
  object.name = Some(name)
  name
}

///|
/// `x:Reference` to the object `index`.
fn GraphWalk::reference_to(
  self : GraphWalk,
  index : Int32,
) -> Int32 raise SaveFailure {
  let name = self.name_of(index)
  let reference = self.add_object(self.known_type(@schema.reference_type))
  self.objects[reference].members.push(
    DescribedMember::directive(@syntax.positional_parameters_directive, [
      Text(name),
    ]),
  )
  self.names.references.push((reference, index))
  reference
}

///|
/// Keep the place `index` of the object that `handle` stands for. This comes before its members, so that each way back
/// to it is a reference.
fn GraphWalk::record(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  type_ : @schema.XamlType,
  index : Int32,
) -> Unit raise SaveFailure {
  self.objects[index].name = self.own_name(handle, type_)
  if self.names.identities.object_of(handle) is Some(known) {
    known.is_placed = true
    let place = (self.names.scope, known.number)
    self.names.definitions[place] = index
    self.names.places.push(place)
  }
  self.give_requested_name(handle, index)
}

///|
/// Give the object `index` the name that a converter got for `handle` in this scope.
fn GraphWalk::give_requested_name(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  index : Int32,
) -> Unit {
  if !self.names.requests.is_empty() &&
    self.names.identities.object_of(handle) is Some({ number, .. }) &&
    self.names.requests.get((self.names.scope, number)) is Some(request) &&
    request.owner is None {
    request.owner = Some(index)
    self.objects[index].name = Some(request.name)
    self.objects[index].needs_name = true
  }
}

///|
/// The text that saving writes for the `x:Name` alias. Null and the empty text are no name.
fn GraphWalk::own_name(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  type_ : @schema.XamlType,
) -> String? raise SaveFailure {
  guard type_.aliased_member(Name) is Some(definition) &&
    self.saved_member(handle, definition) is Some(saved) else {
    return None
  }
  let found = match saved {
    Set(Null) | Set(String("")) => return None
    Set(String(name)) => return Some(self.names.take(name))
    Set(value) => {
      let conversion = self.member_conversion(definition)
      let form = self.form_in_place(value, conversion)
      if form is (Serialized(_) | Converted(_)) {
        let name = self.text_of(value, conversion, form)
        // A number is no name, which only the load would tell.
        if @nodes.is_object_name(name) {
          return Some(self.names.take(name))
        }
      }
      value_text(value)
    }
    Filled(type_, _) => "a value of \{type_.name}"
  }
  raise SaveFailure(
    "\{label_on(definition, handle)} is the name of its object, which must be a string and not \{found}",
  )
}

///|
/// The name of the object that `handle` stands for, for a converter or value serializer. An object without a place
/// keeps the name until it gets one in this scope (System.Xaml `SerializerContext.GetName`).
fn GraphWalk::requested_name(
  self : GraphWalk,
  handle : @nodes.XamlObject,
) -> String raise SaveFailure {
  let names = self.names
  if names.find(handle) is Some(index) {
    return self.name_of(index)
  }
  let key = names.identities
    .object_of(handle)
    .map(known => (names.scope, known.number))
  if key is Some(key) && names.requests.get(key) is Some(request) {
    return request.name
  }
  let name = match self.own_name(handle, self.type_of(Object(handle))) {
    Some(name) => name
    None => names.new_name()
  }
  if key is Some(key) {
    names.requests[key] = { name, owner: None, }
  }
  name
}

///|
/// The services of converters and value serializers.
fn GraphWalk::save_services(self : GraphWalk) -> @schema.ServiceContext {
  @schema.ServiceContext::for_save(
    self.types.context,
    lookup_prefix=uri => self.declarations.prefix_of(uri),
    name_provider=handle => {
      self.requested_name(handle) catch {
        failure => {
          if self.names.failed_request is None {
            self.names.failed_request = Some(failure)
          }
          ""
        }
      }
    },
  )
}

///|
/// Describe the inside of the object `index` with `steps`, the last one first. The inside of a name scope is a scope
/// of its own, unless it is the root, and comes after everything that is described now (System.Xaml
/// `PendingNameScopes`).
fn GraphWalk::describe_inside(
  self : GraphWalk,
  index : Int32,
  steps : Array[Step],
) -> Unit {
  let object = self.objects[index]
  if index == 0 || !object.type_.is_name_scope() {
    self.steps.append(steps)
    return
  }
  let scopes = self.names.scopes
  scopes.push({ parent: Some(object.scope), owner: index, })
  object.inner_scope = scopes.length() - 1
  self.later.push((object.inner_scope, steps))
}

///|
/// Write the names that the document needs and that no member gives as `x:Name`.
fn GraphWalk::write_names(self : GraphWalk) -> Unit {
  for object in self.objects {
    if object.needs_name && object.name is Some(name) && !object.has_own_name() {
      object.members.push(
        DescribedMember::directive(
          @schema.AliasedDirective::Name.member_name(),
          [Text(name)],
        ),
      )
    }
  }
}
