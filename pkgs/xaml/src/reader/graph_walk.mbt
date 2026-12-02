// The walk through a graph that describes its objects for the object reader.

///|
type Step = () -> Unit raise SaveFailure

///|
/// What is left to do for a graph. An object is described completely before the next value of its parent, as
/// System.Xaml does by recursion, so that names and prefixes are given in the same order.
priv struct GraphWalk {
  types : TypeLookup
  settings : ObjectReaderSettings
  objects : Array[DescribedObject]
  declarations : RootDeclarations
  names : NameTable
  attempts : PositionalAttempts
  /// Whether a new object of the type has an empty container in the member.
  new_containers : Map[(@nodes.XamlTypeName, @nodes.XamlMemberName), Bool]
  /// What converters and value serializers receive.
  mut services : @schema.ServiceContext
  /// The last one is next.
  mut steps : Array[Step]
  /// The insides of the name scopes that come after `steps`, the first one first, each with its scope.
  mut later : Array[(Int32, Array[Step])]
  /// The built-in converters of `x:String` and `x:Object`.
  string_converter : @schema.TypeConverter?
  object_converter : @schema.TypeConverter?
}

///|
fn GraphWalk::new(
  context : @schema.SchemaContext,
  settings : ObjectReaderSettings,
  taken : Map[String, Unit],
) -> GraphWalk {
  let converter_of = (name : @nodes.XamlTypeName) => {
    context.get_type(name).bind(type_ => type_.type_converter())
  }
  {
    types: TypeLookup::new(context),
    settings,
    objects: [],
    declarations: RootDeclarations::new(context),
    names: NameTable::new(taken),
    attempts: { open: 0, elements: Map([]), },
    new_containers: Map([]),
    services: @schema.ServiceContext::new(context),
    steps: [],
    later: [],
    string_converter: converter_of(@schema.string_type),
    object_converter: converter_of(@schema.object_type),
  }
}

///|
/// The description of the graph of `root`. An object can have a name that was generated for an earlier one, which can be
/// in the text of a converter already. Then the walk starts again with the names that it knows now.
fn describe_graph(
  root : @nodes.XamlValue,
  context : @schema.SchemaContext,
  settings : ObjectReaderSettings,
) -> Description raise SaveFailure {
  let taken = Map([])
  for ;; {
    let walk = GraphWalk::new(context, settings, taken)
    if walk.describe(root) is Some(description) {
      return description
    }
  }
}

///|
/// The description of the graph of `root`, or `None` when an object has a name that was generated before.
fn GraphWalk::describe(
  self : GraphWalk,
  root : @nodes.XamlValue,
) -> Description? raise SaveFailure {
  defer self.forget_steps()
  self.services = self.save_services()
  self.steps.push(() => ignore(self.object_of(root)))
  self.take_steps()
  if self.names.has_clash {
    return None
  }
  self.write_names()
  let repeated = self.repeated_names()
  self.retrieve_containers()
  let objects = self.objects
  self.declarations.find_namespaces(objects)
  for object in objects.rev_iter() {
    object.find_attributable(objects)
  }
  for object in objects {
    object.sort_members(
      objects,
      self.types.context,
      construction_first=self.settings.construction_first,
    )
  }
  self.check_references(repeated)
  Some({ objects, declarations: self.declarations.sorted(), })
}

///|
/// Take the steps that are left, and those that they add. The inside of a name scope comes when there are no others.
fn GraphWalk::take_steps(self : GraphWalk) -> Unit raise SaveFailure {
  for next = 0 {
    while self.steps.pop() is Some(step) {
      step() catch {
        failure => raise self.names.failed_request.unwrap_or(failure)
      }
      if self.names.failed_request is Some(failure) {
        raise failure
      }
    }
    guard self.later.get(next) is Some((scope, steps)) else { break }
    self.names.scope = scope
    self.steps.append(steps)
    continue next + 1
  }
}

///|
/// Drop the functions that refer to the walk, which refers to them. An array keeps what was taken out of it, so the
/// arrays go too.
fn GraphWalk::forget_steps(self : GraphWalk) -> Unit {
  self.steps = []
  self.later = []
  self.services = @schema.ServiceContext::new(self.types.context)
}

///|
/// Add an object node. Whether a markup extension can be written in braces is found when its members are described.
fn GraphWalk::add_object(
  self : GraphWalk,
  type_ : @schema.XamlType,
  is_retrieved~ : Bool = false,
) -> Int32 {
  self.objects.push({
    type_,
    is_retrieved,
    members: [],
    is_attributable: false,
    scope: self.names.scope,
    inner_scope: self.names.scope,
    name: None,
    needs_name: false,
  })
  let index = self.objects.length() - 1
  if type_.is_markup_extension() {
    self.steps.push(() => {
      let object = self.objects[index]
      // The members of a name scope come later. Until then nothing is known.
      if object.inner_scope == object.scope {
        object.find_attributable(self.objects)
      }
    })
  }
  index
}

///|
/// Describe `value` as an object node and give its index. The steps that describe its members come next (System.Xaml
/// `ObjectMarkupInfo.ForObject`).
fn GraphWalk::object_of(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> Int32 raise SaveFailure {
  let mut value = value
  for ;; {
    if value is Null {
      return self.add_object(self.known_type(@schema.null_extension_type))
    }
    if value is List(items) {
      return self.list_of(items)
    }
    if @schema.as_array(value) is Some(array) {
      return self.array_of(array.item_type, array.items)
    }
    if @schema.as_type_name(value) is Some(name) {
      return self.type_extension_of(name)
    }
    if value is Object(handle) && self.names.find(handle) is Some(index) {
      return self.reference_to(index)
    }
    let type_ = self.type_of(value)
    let conversion = if self.has_object_content(type_) {
      no_conversion(type_)
    } else {
      self.conversion_of(type_)
    }
    let form = self.form_of(value, conversion, conversion.reads_text)
    if self.objects.is_empty() &&
      !(form is Extension(_)) &&
      type_.name.namespace_uri != @nodes.xaml_language_namespace {
      // The namespace of the root has the empty prefix, also when a converter asks for a prefix first.
      ignore(self.declarations.prefix_of(type_.name.namespace_uri))
    }
    match form {
      Extension(converter) =>
        value = self.extension_for(value, conversion, converter)
      Element =>
        match value {
          Object(handle) => return self.object_with_members(handle, type_)
          _ =>
            raise SaveFailure("\{type_.name} has no converter that writes text")
        }
      _ => {
        let text = self.text_of(value, conversion, form)
        let index = self.add_object(type_)
        self.objects[index].members.push(
          DescribedMember::directive(@syntax.initialization_directive, [
            Text(text),
          ]),
        )
        if value is Object(handle) {
          self.give_requested_name(handle, index)
          self.describe_attached_to_text({ index, handle, type_, })
        }
        return index
      }
    }
  }
}

///|
/// The registered type `name`.
fn GraphWalk::known_type(
  self : GraphWalk,
  name : @nodes.XamlTypeName,
) -> @schema.XamlType raise SaveFailure {
  self.types.resolve_type(name) catch {
    error =>
      raise SaveFailure("cannot write an object of \{name}: \{error.message()}")
  }
}

///|
/// The runtime type of a value that is not null and no list.
fn GraphWalk::type_of(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> @schema.XamlType raise SaveFailure {
  guard @schema.value_type_name(value) is Some(name) else {
    raise SaveFailure("\{value_text(value)} has no type")
  }
  self.known_type(name)
}

///|
/// `x:Type` with the text of the type as its positional parameter.
fn GraphWalk::type_extension_of(
  self : GraphWalk,
  name : @nodes.XamlTypeName,
) -> Int32 raise SaveFailure {
  let index = self.add_object(self.known_type(@schema.type_extension_type))
  self.objects[index].members.push(
    DescribedMember::directive(@syntax.positional_parameters_directive, [
      Text(self.declarations.type_text(name)),
    ]),
  )
  index
}

///|
/// An object whose members are being described.
priv struct Subject {
  index : Int32
  handle : @nodes.XamlObject
  type_ : @schema.XamlType
}

///|
/// An error that names `what` the walk was doing for a registered function that raised `error`.
fn save_failure(what : String, error : Error) -> SaveFailure {
  SaveFailure("\{what}: \{@schema.error_message(error)}")
}

///|
/// An object node with the construction and the members of `handle`.
fn GraphWalk::object_with_members(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  type_ : @schema.XamlType,
) -> Int32 raise SaveFailure {
  let index = self.add_object(type_)
  self.record(handle, type_, index)
  let subject = { index, handle, type_, }
  self.describe_inside(index, [() => self.describe_object(subject)])
  index
}

///|
/// Describe the attached members of an object that is written as text. It has no place that a reference can stand for,
/// so that it must not come again in them. System.Xaml ends in a stack overflow.
fn GraphWalk::describe_attached_to_text(
  self : GraphWalk,
  subject : Subject,
) -> Unit raise SaveFailure {
  let { handle, type_, .. } = subject
  let definitions = self.attached_members(Object(handle))
  if definitions.is_empty() {
    return
  }
  if self.names.identities.object_of(handle) is Some(known) {
    if known.is_open_text {
      raise SaveFailure(
        "an object of \{type_.name} is written as text and has itself in an attached member",
      )
    }
    known.is_open_text = true
    self.steps.push(() => known.is_open_text = false)
  }
  self.describe_members(subject, definitions, 0)
}

///|
/// Describe the members in the attached member store.
fn GraphWalk::describe_attached(
  self : GraphWalk,
  subject : Subject,
) -> Unit raise SaveFailure {
  let definitions = self.attached_members(Object(subject.handle))
  self.describe_members(subject, definitions, 0)
}

///|
/// Describe the members from the position `first`, each with the value in the attached member store, if it has one.
fn GraphWalk::describe_members(
  self : GraphWalk,
  subject : Subject,
  definitions : Array[(@schema.XamlMember, @nodes.XamlValue?)],
  first : Int32,
) -> Unit raise SaveFailure {
  for i in first..<definitions.length() {
    let (definition, stored) = definitions[i]
    if self.saved_member(subject.handle, definition, stored?) is Some(saved) {
      self.steps.push(() => self.describe_members(subject, definitions, i + 1))
      self.describe_member(subject, definition, saved)
      return
    }
  }
}

///|
/// Describe a member that is written: as the contents of the container that loading fills, and else as text or an
/// object. The text of the `xml:lang` alias is written as `xml:lang`. An empty name is left out.
fn GraphWalk::describe_member(
  self : GraphWalk,
  subject : Subject,
  definition : @schema.XamlMember,
  saved : SavedMember,
) -> Unit raise SaveFailure {
  let is_alias_of = (directive : @schema.AliasedDirective) => {
    subject.type_.aliased_member(directive) is Some(aliased) &&
    aliased.member_name() == definition.member_name()
  }
  let is_name = is_alias_of(Name)
  if is_name && saved is (Set(Null) | Set(String(""))) {
    return
  }
  let name = if saved is Set(String(_)) && is_alias_of(Lang) {
    @schema.AliasedDirective::Lang.member_name()
  } else {
    definition.member_name()
  }
  let children : Array[DescribedChild] = []
  self.objects[subject.index].members.push({
    name,
    definition: Some(definition),
    children,
    is_name,
  })
  children.push(
    match saved {
      Set(value) => self.child_of(value, self.member_conversion(definition))
      Filled(type_, contents) => {
        let index = self.add_object(type_, is_retrieved=true)
        self.describe_inside(index, [
          () => self.describe_contents(index, contents),
        ])
        Object(index)
      }
    },
  )
}

///|
/// `value` in a place that takes text: text when the conversion of the place gives it, and else an object (System.Xaml
/// `MemberMarkupInfo.GetPropertyValueInfoInternal`).
fn GraphWalk::child_of(
  self : GraphWalk,
  value : @nodes.XamlValue,
  conversion : Conversion,
) -> DescribedChild raise SaveFailure {
  match self.form_in_place(value, conversion) {
    Element => Object(self.object_of(value))
    Extension(converter) => {
      let extension = self.extension_for(value, conversion, converter)
      Object(self.object_of(extension))
    }
    form => {
      let text = self.text_of(value, conversion, form)
      self.check_nothing_attached(value, conversion.what)
      Text(text)
    }
  }
}

///|
/// A member for an error message.
fn member_label(definition : @schema.XamlMember) -> String {
  member_text(definition.member_name())
}
