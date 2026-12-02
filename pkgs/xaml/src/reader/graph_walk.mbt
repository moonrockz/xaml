// The walk through a graph that describes its objects for the object reader.

///|
/// What is left to do for a graph. An object is described completely before the next value of its parent, as
/// System.Xaml does by recursion, so that names and prefixes are given in the same order.
priv struct GraphWalk {
  types : TypeLookup
  settings : ObjectReaderSettings
  objects : Array[DescribedObject]
  declarations : RootDeclarations
  /// What converters and value serializers receive.
  services : @schema.ServiceContext
  /// The last one is next.
  steps : Array[() -> Unit raise SaveFailure]
  /// The built-in converters of `x:String` and `x:Object`.
  string_converter : @schema.TypeConverter?
  object_converter : @schema.TypeConverter?
}

///|
fn GraphWalk::new(
  context : @schema.SchemaContext,
  settings : ObjectReaderSettings,
) -> GraphWalk {
  let converter_of = (name : @nodes.XamlTypeName) => {
    context.get_type(name).bind(type_ => type_.type_converter())
  }
  {
    types: TypeLookup::new(context),
    settings,
    objects: [],
    declarations: RootDeclarations::new(context),
    services: @schema.ServiceContext::new(context),
    steps: [],
    string_converter: converter_of(@schema.string_type),
    object_converter: converter_of(@schema.object_type),
  }
}

///|
/// The description of the graph of `root`.
fn GraphWalk::describe(
  self : GraphWalk,
  root : @nodes.XamlValue,
) -> Description raise SaveFailure {
  ignore(self.object_of(root))
  while self.steps.pop() is Some(step) {
    step()
  }
  self.retrieve_containers()
  let objects = self.objects
  self.declarations.find_namespaces(objects)
  for object in objects.rev_iter() {
    object.find_attributable(objects)
  }
  for object in objects {
    object.sort_members(objects, self.types.context)
  }
  { objects, declarations: self.declarations.sorted(), }
}

///|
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
  })
  self.objects.length() - 1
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
/// An object node with the members of `handle`.
fn GraphWalk::object_with_members(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  type_ : @schema.XamlType,
) -> Int32 {
  let index = self.add_object(type_)
  let subject = { index, handle, type_, }
  let definitions = type_.members().collect()
  self.steps.push(() => {
    if is_container(type_) {
      self.describe_contents(index, self.contents_of(type_, Object(handle)))
    }
  })
  self.steps.push(() => self.describe_members(subject, definitions, 0))
  index
}

///|
/// Describe the members from the position `first`.
fn GraphWalk::describe_members(
  self : GraphWalk,
  subject : Subject,
  definitions : Array[@schema.XamlMember],
  first : Int32,
) -> Unit raise SaveFailure {
  for i in first..<definitions.length() {
    let definition = definitions[i]
    if self.saved_member(subject.handle, definition) is Some(saved) {
      self.steps.push(() => self.describe_members(subject, definitions, i + 1))
      self.describe_member(subject, definition, saved)
      return
    }
  }
}

///|
/// Describe a member that is written: as the contents of the container that loading fills, and else as text or an
/// object. The text of the `xml:lang` alias is written as `xml:lang`.
fn GraphWalk::describe_member(
  self : GraphWalk,
  subject : Subject,
  definition : @schema.XamlMember,
  saved : SavedMember,
) -> Unit raise SaveFailure {
  let name = match (saved, subject.type_.aliased_member(Lang)) {
    (Set(String(_)), Some(lang)) if lang.member_name() ==
      definition.member_name() => @schema.AliasedDirective::Lang.member_name()
    _ => definition.member_name()
  }
  let children : Array[DescribedChild] = []
  self.objects[subject.index].members.push({
    name,
    definition: Some(definition),
    children,
  })
  children.push(
    match saved {
      Set(value) => self.child_of(value, self.member_conversion(definition))
      Filled(type_, contents) => {
        let index = self.add_object(type_, is_retrieved=true)
        self.describe_contents(index, contents)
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
  let reads_text = conversion.reads_text ||
    (conversion.serializer is Some(_) && self.type_reads_text(value))
  match self.form_of(value, conversion, reads_text) {
    Element => Object(self.object_of(value))
    Extension(converter) => {
      let extension = self.extension_for(value, conversion, converter)
      Object(self.object_of(extension))
    }
    form => Text(self.text_of(value, conversion, form))
  }
}

///|
/// A member for an error message.
fn member_label(definition : @schema.XamlMember) -> String {
  member_text(definition.member_name())
}
