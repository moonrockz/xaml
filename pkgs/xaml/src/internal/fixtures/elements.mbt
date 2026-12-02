// Types whose objects keep the values of their members, for the tests of the reader and of the root package.

///|
pub let ui : String = "urn:ui"

///|
pub let local_uri : String = "urn:local"

///|
pub fn ui_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, name)
}

///|
pub fn local_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(local_uri, name)
}

///|
/// An object of a kept type.
pub struct Element {
  /// The hash, another one for each element.
  id : Int32
  type_name : @nodes.XamlTypeName
  /// The values of the members by name.
  values : Map[String, @nodes.XamlValue]
  /// The items of a collection, with null keys, and the entries of a dictionary.
  items : Array[(@nodes.XamlValue, @nodes.XamlValue)]
  /// The attached members in the order in which they were set.
  attached : Array[(@nodes.XamlMemberName, @nodes.XamlValue)]
  /// The names of a name scope.
  names : @schema.NameScope
}

///|
pub let element_key : @nodes.ObjectKey[Element] = @nodes.ObjectKey::new(hash=element => {
  element.id
})

///|
let last_element : Ref[Int32] = Ref(0)

///|
pub fn element_of(target : @nodes.XamlObject) -> Element raise {
  guard element_key.unwrap(target) is Some(element) else {
    raise @schema.ValueError("not an element, but a \{target.type_name().name}")
  }
  element
}

///|
/// The element that `value` holds.
pub fn element(value : @nodes.XamlValue) -> Element raise {
  guard value is Object(handle) else { fail("not an object") }
  element_of(handle)
}

///|
pub fn new_element(
  type_name : @nodes.XamlTypeName,
  values~ : Array[(String, @nodes.XamlValue)] = [],
  items~ : Array[@nodes.XamlValue] = [],
  entries~ : Array[(@nodes.XamlValue, @nodes.XamlValue)] = [],
  attached~ : Array[(@nodes.XamlMemberName, @nodes.XamlValue)] = [],
) -> @nodes.XamlValue {
  let kept : Array[(@nodes.XamlValue, @nodes.XamlValue)] = entries.copy()
  for item in items {
    kept.push((Null, item))
  }
  last_element.val += 1
  Object(
    element_key.wrap(type_name, {
      id: last_element.val,
      type_name,
      values: Map(values),
      items: kept,
      attached: attached.copy(),
      names: @schema.NameScope::new(),
    }),
  )
}

///|
/// A new object of the type `name` of `urn:ui`.
pub fn ui_element(
  name : String,
  values : Array[(String, @nodes.XamlValue)],
) -> @nodes.XamlValue {
  new_element(ui_type(name), values~)
}

///|
pub fn kept_getter(name : String) -> @schema.MemberGetter {
  target => element_of(target).values.get(name).unwrap_or(Null)
}

///|
pub fn kept_setter(name : String) -> @schema.MemberSetter {
  (target, value) => element_of(target).values[name] = value
}

///|
/// Add a member with a getter and a setter for each name and value type. A null in it is not written.
fn with_kept(
  definition : @schema.XamlTypeDefinition,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  for entry in members {
    let (name, value_type) = entry
    ignore(
      definition.add_member(
        name,
        value_type~,
        setter=kept_setter(name),
        getter=kept_getter(name),
        default_value=Null,
      ),
    )
  }
  definition
}

///|
/// A type without constructors that keeps its members.
pub fn kept_type(
  name : @nodes.XamlTypeName,
  members : Array[(String, @nodes.XamlTypeName)],
  content? : String,
  base? : @nodes.XamlTypeName,
  type_converter? : @schema.TypeConverter,
) -> @schema.XamlTypeDefinition {
  let definition = @schema.XamlTypeDefinition::new(
    name.namespace_uri,
    name.name,
    content_property?=content,
    base_type?=base,
    type_converter?,
  ).object_key(element_key)
  with_kept(definition, members)
}

///|
/// `kept_type` with a zero-parameter constructor.
pub fn saved_type(
  name : @nodes.XamlTypeName,
  members : Array[(String, @nodes.XamlTypeName)],
  content? : String,
  base? : @nodes.XamlTypeName,
  type_converter? : @schema.TypeConverter,
) -> @schema.XamlTypeDefinition {
  kept_type(name, members, content?, base?, type_converter?).add_constructor(
    [],
    (_, _) => new_element(name),
  )
}

///|
/// A context in which `urn:local` has the preferred prefix `local`.
pub fn saved_context(
  definitions : Array[@schema.XamlTypeDefinition],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new().add_preferred_prefix(
    local_uri, "local",
  )
  for definition in definitions {
    ignore(builder.add_type(definition))
  }
  builder.build()
}

///|
/// Make the type a collection.
pub fn as_list(
  definition : @schema.XamlTypeDefinition,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  definition
  .collection(
    (target, value) => element_of(target).items.push((Null, value)),
    item_type?=item,
  )
  .item_enumerator(target => {
    ReadOnlyArray::from_array(element_of(target).items.map(item => item.1))
  })
}

///|
/// A collection type.
pub fn saved_list(
  name : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
  base? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  as_list(saved_type(name, [], base?), item?)
}

///|
/// A dictionary type.
pub fn saved_dictionary(
  name : @nodes.XamlTypeName,
  key? : @nodes.XamlTypeName,
  item? : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  saved_type(name, [])
  .dictionary(
    (target, key, value) => element_of(target).items.push((key, value)),
    key_type?=key,
    item_type?=item,
  )
  .entry_enumerator(target => {
    ReadOnlyArray::from_array(element_of(target).items)
  })
}

///|
/// A getter of a container of the type `type_` that each object makes for itself.
pub fn own_container(
  name : String,
  type_ : @nodes.XamlTypeName,
) -> @schema.MemberGetter {
  target => {
    element_of(target).values.get_or_init(name, () => new_element(type_))
  }
}

///|
/// Add the member `name` with a getter only, which gives a container of the type `type_`.
pub fn with_container(
  definition : @schema.XamlTypeDefinition,
  name : String,
  type_ : @nodes.XamlTypeName,
) -> @schema.XamlTypeDefinition {
  definition.add_member(
    name,
    value_type=type_,
    getter=own_container(name, type_),
  )
}

///|
/// A collection or dictionary of the type `name` of `urn:ui`.
pub fn ui_list(
  name : String,
  items : Array[@nodes.XamlValue],
) -> @nodes.XamlValue {
  new_element(ui_type(name), items~)
}

///|
pub fn ui_dictionary(
  name : String,
  entries : Array[(@nodes.XamlValue, @nodes.XamlValue)],
) -> @nodes.XamlValue {
  new_element(ui_type(name), entries~)
}

///|
/// Add the operations of a name scope, whose names the element has.
pub fn as_scope(
  definition : @schema.XamlTypeDefinition,
) -> @schema.XamlTypeDefinition {
  definition.name_scope(
    lookup=(target, name) => element_of(target).names.find(name),
    register=(target, name, value) => {
      element_of(target).names.register(name, value)
    },
  )
}

///|
pub fn attached_name(name : String) -> @nodes.XamlMemberName {
  Attached(owner=ui_type("Grid"), name~)
}

///|
/// The value that the store of `target` has for `Grid.<name>`.
pub fn stored_value(name : String) -> @schema.MemberGetter {
  target => {
    let stored = element_of(target).attached
      .iter()
      .find_first(entry => entry.0 == attached_name(name))
    match stored {
      Some((_, value)) => value
      None => Null
    }
  }
}

///|
pub fn store_value(name : String) -> @schema.MemberSetter {
  (target, value) => {
    element_of(target).attached.push((attached_name(name), value))
  }
}

///|
/// Add the store of the attached members that an element keeps.
pub fn with_store(
  definition : @schema.XamlTypeDefinition,
) -> @schema.XamlTypeDefinition {
  definition.attached_member_store(target => {
    ReadOnlyArray::from_array(element_of(target).attached)
  })
}

///|
/// An element of the type `type_` whose store has `attached`.
pub fn with_attached(
  type_ : String,
  attached : Array[(String, @nodes.XamlValue)],
  values~ : Array[(String, @nodes.XamlValue)] = [],
  items~ : Array[@nodes.XamlValue] = [],
) -> @nodes.XamlValue {
  new_element(
    ui_type(type_),
    values~,
    items~,
    attached=attached.map(entry => (attached_name(entry.0), entry.1)),
  )
}

///|
/// The constructor parameters `members`, each with the name of its member in lower case.
pub fn parameters_of(
  members : Array[(String, @nodes.XamlTypeName)],
) -> Array[@schema.XamlParameter] {
  members.map(entry => {
    @schema.XamlParameter::new(entry.0.to_lower(), entry.1, nullable=true)
  })
}

///|
/// Creates an element of `type_` with the arguments as the values of `members`.
pub fn element_maker(
  type_ : @nodes.XamlTypeName,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.ConstructorFunction {
  (_, arguments) => {
    let values = members.mapi((i, entry) => (entry.0, arguments[i]))
    new_element(type_, values~)
  }
}

///|
/// Add a constructor with a parameter for each member of `members`.
pub fn with_constructor(
  definition : @schema.XamlTypeDefinition,
  name : String,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  definition.add_constructor(
    parameters_of(members),
    element_maker(ui_type(name), members),
  )
}

///|
/// Add read-only members that name the parameters of a constructor.
pub fn with_arguments(
  definition : @schema.XamlTypeDefinition,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  for entry in members {
    let (name, value_type) = entry
    ignore(
      definition.add_member(
        name,
        value_type~,
        constructor_argument=name.to_lower(),
        getter=kept_getter(name),
      ),
    )
  }
  definition
}

///|
/// A type with read-only members that its only constructor takes.
pub fn immutable_type(
  name : String,
  members : Array[(String, @nodes.XamlTypeName)],
) -> @schema.XamlTypeDefinition {
  kept_type(ui_type(name), [])
  |> with_arguments(members)
  |> with_constructor(name, members)
}

///|
/// An instance descriptor that gives the values of `members` for a constructor.
pub fn described_by(
  members : Array[String],
  complete~ : Bool = true,
  factory_method? : (@nodes.XamlTypeName, String),
) -> @schema.InstanceDescriber {
  target => {
    let { values, .. } = element_of(target)
    let arguments = members.map(name => values.get(name).unwrap_or(Null))
    {
      factory_method,
      arguments: ReadOnlyArray::from_array(arguments),
      complete,
    }
  }
}

///|
/// Make the type a markup extension, which provides itself, so that a saved extension loads as an equal graph.
pub fn as_extension(
  definition : @schema.XamlTypeDefinition,
) -> @schema.XamlTypeDefinition {
  definition.markup_extension((target, _) => Object(target))
}

///|
pub fn point_type() -> @nodes.XamlTypeName {
  ui_type("Point")
}

///|
pub fn point(x : Double, y : Double) -> @nodes.XamlValue {
  new_element(point_type(), values=[("X", Double(x)), ("Y", Double(y))])
}

///|
pub fn point_text(value : @nodes.XamlValue, separator : String) -> String raise {
  let { values, .. } = element(value)
  guard (values.get("X"), values.get("Y")) is (Some(Double(x)), Some(Double(y))) else {
    raise @schema.ValueError("no point")
  }
  "\{x}\{separator}\{y}"
}

///|
/// A converter that reads the text of points and, with a separator, writes it.
pub fn point_converter(separator? : String) -> @schema.TypeConverter {
  let format : ((@schema.ServiceContext, @nodes.XamlValue) -> String raise)? = separator.map(separator => {
      (_, value) => point_text(value, separator)
    },
  )
  @schema.TypeConverter::from_text(
    (_, text) => {
      let separator = if text.contains(",") { "," } else { " " }
      guard text.split(separator).collect() is [x, y] else {
        raise @schema.ValueError("\{text} is no point")
      }
      let x = @string.parse_double(x)
      let y = @string.parse_double(y)
      point(x, y)
    },
    format?,
  )
}
