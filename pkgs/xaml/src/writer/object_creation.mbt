// How the object writer creates an object.

///|
/// Create the object of `object`, the innermost one, with its factory method or constructor, and begin its
/// initialization. An object that is usable during initialization goes to its parent now, except into a
/// dictionary, because its key can come later (System.Xaml `XamlObjectWriter.Logic_CheckAssignmentToParentStart`).
fn XamlObjectWriter::create(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> Unit raise @nodes.XamlWriteError {
  let instance = match object.factory_method {
    Some((name, site)) => self.call_factory_method(object, name, site)
    None => self.call_constructor(object)
  }
  self.begin(object, instance)
  if self.objects.length() > 1 &&
    object.type_.is_usable_during_initialization() &&
    !object.runtime.is_markup_extension() &&
    !self.is_dictionary_entry(self.objects.length() - 1) {
    self.deliver(object, instance)
    object.is_assigned = true
  }
}

///|
/// Take the root object of the settings as the instance of `object`, the root, before any member (System.Xaml
/// `XamlObjectWriter.WriteStartObject`).
fn XamlObjectWriter::take_root(
  self : XamlObjectWriter,
  object : ObjectFrame,
  root : @nodes.XamlObject,
) -> Unit raise @nodes.XamlWriteError {
  let { type_, start, .. } = object
  if !self.types.context.accepts(type_.name, Object(root)) {
    raise start.error(
      "the root object is of \{root.type_name()}, which is not \{type_.name} and does not derive from it",
    )
  }
  self.begin(object, Object(root))
}

///|
/// Use `instance`, which is new in the load, as the instance of `object`, and begin its initialization.
fn XamlObjectWriter::begin(
  self : XamlObjectWriter,
  object : ObjectFrame,
  instance : @nodes.XamlValue,
) -> Unit raise @nodes.XamlWriteError {
  self.set_instance(object, instance)
  object.initialize(object.runtime.begin_init(), "begin")
}

///|
/// Whether the open object `index` is an item of a dictionary.
fn XamlObjectWriter::is_dictionary_entry(
  self : XamlObjectWriter,
  index : Int32,
) -> Bool {
  self.objects.get(index - 1)
  is Some({ open_member: Some({ role: Items, .. }), type_, .. }) &&
  type_.is_dictionary()
}

///|
/// Call the initialization callback `callback`, if the type has one.
fn ObjectFrame::initialize(
  self : ObjectFrame,
  callback : @schema.InitializationCallback?,
  what : String,
) -> Unit raise @nodes.XamlWriteError {
  guard callback is Some(callback) && self.instance is Some(Object(instance)) else {
    return
  }
  callback(instance) catch {
    error =>
      raise self.start.error(
        "cannot \{what} the initialization of \{self.runtime.name}: \{@schema.error_message(error)}",
      )
  }
}

///|
fn XamlObjectWriter::call_constructor(
  self : XamlObjectWriter,
  object : ObjectFrame,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  let type_ = object.type_
  let site = object.start
  if type_.is_abstract() {
    raise site.error("\{type_.name} is abstract")
  }
  match object.arguments {
    None => {
      guard type_.default_constructor() is Some(selected) else {
        raise site.error("\{type_.name} has no constructor without parameters")
      }
      self.invoke(type_, type_, selected, [], site)
    }
    Some(Bound(values, arguments_site)) => {
      let found = self.types.context.select_constructor(type_, values) catch {
        error => raise arguments_site.error(error.message())
      }
      self.invoke(type_, type_, found.selected, found.arguments[:], site)
    }
    Some(Positional(selected, values, _)) =>
      self.invoke(type_, type_, selected, values, site)
  }
}

///|
/// Call the factory method that `text` names: `Method` of the type of `object`, or `prefix:Type.Method`.
fn XamlObjectWriter::call_factory_method(
  self : XamlObjectWriter,
  object : ObjectFrame,
  text : String,
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  guard @syntax.split_qname(text) is Some((prefix, local_name)) else {
    raise site.error(
      "x:FactoryMethod: \{@syntax.quoted(text)} is not the name of a factory method",
    )
  }
  let (owner, name) = match local_name.find(".") {
    None => (object.type_, local_name)
    Some(dot) => {
      let owner_name = match prefix {
        "" => local_name[:dot].to_owned()
        _ => "\{prefix}:\{local_name[:dot]}"
      }
      let found = self.names(object).registered_type(owner_name)
      guard found.bind(name => self.types.get_type(name)) is Some(owner) else {
        raise site.error(
          "x:FactoryMethod \{text}: \{owner_name} is not a known type",
        )
      }
      (owner, local_name[dot + 1:].to_owned())
    }
  }
  if owner.factory_methods(name).is_empty() {
    raise site.error("\{owner.name} has no factory method \{name}")
  }
  let (values, arguments_site) = match object.arguments {
    Some(Bound(values, site) | Positional(_, values, site)) => (values, site)
    None => ([], site)
  }
  let found = self.types.context.select_constructor(
    owner,
    values,
    factory_method=name,
  ) catch {
    error => raise arguments_site.error(error.message())
  }
  self.invoke(object.type_, owner, found.selected, found.arguments[:], site)
}

///|
/// The arguments that the member `target`, `x:_PositionalParameters`, gives. The constructor is the one
/// with their count, and text converts for its parameters (Owner, 2F-OD1).
fn XamlObjectWriter::positional_arguments(
  self : XamlObjectWriter,
  object : ObjectFrame,
  target : MemberFrame,
) -> ConstructorArguments raise @nodes.XamlWriteError {
  let type_ = object.type_
  if !type_.is_markup_extension() {
    raise target.site.error(
      "positional parameters need a markup extension, and \{type_.name} is none",
    )
  }
  let count = target.values.length()
  guard type_.positional_signature(count) is Some(selected) else {
    raise target.site.error(
      "\{type_.name} has no constructor that takes \{count} positional parameter(s)",
    )
  }
  let services = self.own_services(object)
  let arguments = []
  for i, entry in target.values {
    let parameter = selected.parameters[i]
    let what = "the parameter \{parameter.name} of \{type_.name}"
    let value = match self.types.get_type(parameter.type_name) {
      Some(parameter_type) if entry.is_raw =>
        convert_to(
          object.scope,
          parameter_type,
          entry.value,
          services,
          entry.site,
          what,
        )
      _ => entry.value
    }
    self.check_is_complete(object, target, value, entry.site)
    if !self.types.context.accepts(
        parameter.type_name,
        value,
        nullable=parameter.nullable,
      ) {
      raise entry.site.error(
        "\{what} takes a \{parameter.type_name}, not \{value_text(value)}",
      )
    }
    arguments.push(value)
  }
  Positional(selected, arguments, target.site)
}

///|
/// Create the object from the value of `x:_Initialization`. It replaces an object that a member created
/// before, and null is no object, as in System.Xaml `Logic_CreateFromInitializationValue`.
fn XamlObjectWriter::create_from_value(
  self : XamlObjectWriter,
  object : ObjectFrame,
  value : @nodes.XamlValue,
  site : Site,
) -> Unit raise @nodes.XamlWriteError {
  let type_ = object.type_
  if type_.type_converter() is None && type_.parse_function() is None {
    raise site.error(
      "\{type_.name} has no type converter that creates it from \{value_text(value)}",
    )
  }
  object.is_from_text = true
  let services = self.value_services(object)
  let value = convert_to(
    object.scope,
    type_,
    value,
    services,
    site,
    "x:_Initialization",
  )
  object.instance = None
  object.late = fixup_of(value)
  if object.late is None {
    self.set_instance(object, value)
  }
}

///|
/// Use `value` as the instance of `object`, unless it is null.
fn XamlObjectWriter::set_instance(
  self : XamlObjectWriter,
  object : ObjectFrame,
  value : @nodes.XamlValue,
) -> Unit {
  if !(value is Null) {
    object.instance = Some(value)
    object.runtime = self.runtime_type(value, object.type_)
    self.table.bind_scope(object)
  }
}

///|
/// Take `value`, which the initialization text of `object` gives after its end. Only now can it be named.
fn XamlObjectWriter::create_late(
  self : XamlObjectWriter,
  object : ObjectFrame,
  value : @nodes.XamlValue,
) -> Unit raise @nodes.XamlWriteError {
  object.late = None
  self.set_instance(object, value)
  if object.late_name is Some((name, site)) {
    self.register_name(object, name, site)
  }
}

///|
/// End the innermost object `object`, for which its initialization text gave a fix-up: give the fix-up to the member that
/// holds the object. The object that comes later has no end callback, as in System.Xaml.
fn XamlObjectWriter::end_late(
  self : XamlObjectWriter,
  object : ObjectFrame,
  fixup : Fixup,
) -> Unit raise @nodes.XamlWriteError {
  let { type_, start, .. } = object
  if type_.is_markup_extension() {
    raise start.error(
      "\{type_.name} gives no value: its text needs an object that is not complete: \{fixup.names.join(", ")}",
    )
  }
  if !object.is_assigned {
    self.deliver(object, { ..fixup, object: Some(object), }.value())
  }
}

///|
/// The object of type `type_` that `selected`, a constructor or a factory method of `owner`, gives.
fn XamlObjectWriter::invoke(
  self : XamlObjectWriter,
  type_ : @schema.XamlType,
  owner : @schema.XamlType,
  selected : @schema.XamlConstructor,
  arguments : ArrayView[@nodes.XamlValue],
  site : Site,
) -> @nodes.XamlValue raise @nodes.XamlWriteError {
  let instance = selected.invoke(owner.name.type_arguments, arguments) catch {
    error => {
      let called = match selected.factory_method {
        Some(name) => "the factory method \{name}"
        None => "a constructor"
      }
      raise site.error(
        "\{called} of \{owner.name} failed: \{@schema.error_message(error)}",
      )
    }
  }
  self.types.context.check_result(type_, selected, instance) catch {
    error => raise site.error(error.message())
  }
  instance
}

///|
/// The registered type of `value`, or `declared` when its type is not registered.
fn XamlObjectWriter::runtime_type(
  self : XamlObjectWriter,
  value : @nodes.XamlValue,
  declared : @schema.XamlType,
) -> @schema.XamlType {
  match @schema.value_type_name(value) {
    Some(name) if name != declared.name =>
      self.types.get_type(name).unwrap_or(declared)
    _ => declared
  }
}
