// The codecs of structs (design F2 to F6 of add-xaml-codecs).

///|
/// The members of a XAML type, for the function that `XamlKey::object` or `XamlChoice::add_object` takes. Each method adds a member
/// and gives what reads its value from the `Members` of an object.
pub struct XamlObjectType[T] {
  priv type_name : @nodes.XamlTypeName
  /// What the members are read from when an object is written.
  priv value_of : (@nodes.XamlObject) -> T raise
  priv registry : Registry
  priv mut definition : @schema.XamlTypeDefinition
  /// The members that a document must give.
  priv required : Array[String]
  /// The functions that give the primitive and enumeration members, for the hash.
  priv leaves : Array[(T) -> @nodes.XamlValue raise]
  /// The list and map members, with the functions that make an empty one.
  priv containers : Array[(String, () -> @nodes.XamlValue)]
  priv mut name_member : String?
  priv mut content : String?
}

///|
/// A member of a described type, with values of type `V`.
pub struct Member[V] {
  priv read : (LoadingObject) -> V raise
}

///|
/// What a document gives for the members of an object.
pub struct Members {
  priv object : LoadingObject
}

///|
/// The value of `member_`, or its default when the document does not give it.
pub fn[V] Members::get(self : Members, member_ : Member[V]) -> V raise {
  (member_.read)(self.object)
}

///|
/// Describe a struct. `describe` adds the members and gives the function that creates a value from them. This function can raise
/// an error to reject the members, and reading then fails with its message.
pub fn[T] XamlKey::object(
  self : XamlKey[T],
  describe : (XamlObjectType[T]) -> (Members) -> T raise,
) -> XamlCodec[T] {
  self.part(it => Some(it), describe)
}

///|
/// Describe the values of `T` for which `unwrap` gives what their members are read from.
fn[T, P] XamlKey::part(
  self : XamlKey[T],
  unwrap : (T) -> P?,
  describe : (XamlObjectType[P]) -> (Members) -> T raise,
) -> XamlCodec[T] {
  let { type_name, objects, context, .. } = self
  {
    type_name,
    value_types: () => [type_name],
    nullable: false,
    missing: None,
    is_leaf: false,
    to_label: None,
    problem: None,
    register: registry => {
      self.register(registry, () => {
        self.object_definition(registry, unwrap, describe)
      })
    },
    to_xaml: value => Object(objects.wrap(type_name, value)),
    from_xaml: value => {
      guard loading_object(value) is Some({ created: Some(created), .. }) &&
        objects.unwrap(created) is Some(found) else {
        raise not_a(value, type_name)
      }
      found
    },
    check: value => {
      guard value is Object(handle) && handle.type_name == type_name else {
        raise not_a(value, type_name)
      }
    },
    context,
  }
}

///|
fn[T, P] XamlKey::object_definition(
  self : XamlKey[T],
  registry : Registry,
  unwrap : (T) -> P?,
  describe : (XamlObjectType[P]) -> (Members) -> T raise,
) -> @schema.XamlTypeDefinition {
  let { type_name, objects, .. } = self
  let described = {
    type_name,
    value_of: target => {
      guard objects.unwrap(target) is Some(value) &&
        unwrap(value) is Some(found) else {
        raise not_a(Object(target), type_name)
      }
      found
    },
    registry,
    definition: @schema.XamlTypeDefinition::new(
      type_name.namespace_uri,
      type_name.name,
    ),
    required: [],
    leaves: [],
    containers: [],
    name_member: None,
    content: None,
  }
  let create = describe(described)
  let { required, leaves, containers, name_member, .. } = described
  self.leaves.val = leaves.map(leaf => {
    value => {
      match unwrap(value) {
        Some(found) => leaf(found)
        None => Null
      }
    }
  })
  described.definition
  .object_key(loading_key)
  .add_constructor([], (_, _) => {
    let members = Map([])
    for container in containers {
      members[container.0] = (container.1)()
    }
    let object = {
      type_name,
      name_member,
      members,
      create: members => objects.wrap(type_name, create(members)),
      created: None,
    }
    Object(loading_key.wrap(type_name, object))
  })
  .initialization(begin=_ => (), end=target => {
    LoadingObject::of(target).end(required)
  })
}

///|
/// Report a problem of the member `name`.
fn[T] XamlObjectType::add_problem(
  self : XamlObjectType[T],
  name : String,
  problem : String,
) -> Unit {
  self.registry.add_problem(
    "the member \{name} of \{self.type_name}: \{problem}",
  )
}

///|
/// Register what the member `name` needs for values with `codec`.
fn[T, V] XamlObjectType::use_codec(
  self : XamlObjectType[T],
  name : String,
  codec : XamlCodec[V],
) -> Unit {
  (codec.register)(self.registry)
  if codec.problem is Some(problem) {
    self.add_problem(name, problem)
  }
}

///|
/// Make the member `name` the content if `content` is true.
fn[T] XamlObjectType::set_content(
  self : XamlObjectType[T],
  name : String,
  content : Bool,
) -> Unit {
  guard content else { return }
  if self.content is Some(other) {
    self.add_problem(name, "the content is already \{other}")
  }
  self.content = Some(name)
  self.definition = self.definition.content_property(name)
}

///|
/// Add the member `name`, which `get` reads from a value.
///
/// A document that does not give it has `default`, and a value that equals `default` is not written. Without a default the
/// member is required, or `None` if it is optional. With `content`, what stands in the element itself is this member.
pub fn[T, V : Xaml] XamlObjectType::add_member(
  self : XamlObjectType[T],
  name : String,
  get : (T) -> V,
  default? : V,
  content~ : Bool = false,
) -> Member[V] {
  // The functions of the definition do not hold `self`, which holds the definition. A circle is not freed on native and wasm.
  let { value_of, .. } = self
  let codec : XamlCodec[V] = Xaml::xaml_codec()
  self.use_codec(name, codec)
  let default = match default {
    Some(_) => default
    None => codec.missing
  }
  let default_value = match default {
    Some(value) =>
      Some((codec.to_xaml)(value)) catch {
        error => {
          self.add_problem(name, "the default: \{@schema.error_message(error)}")
          None
        }
      }
    None => {
      self.required.push(name)
      None
    }
  }
  if codec.is_leaf {
    self.leaves.push(value => (codec.to_xaml)(get(value)))
  }
  self.definition = self.definition.add_member(
    name,
    value_type=codec.type_name,
    nullable=codec.nullable,
    getter=target => (codec.to_xaml)(get(value_of(target))),
    setter=(target, value) => {
      (codec.check)(value)
      LoadingObject::of(target).members[name] = value
    },
    default_value?,
  )
  self.set_content(name, content)
  {
    read: object => {
      match (object.members.get(name), default) {
        (Some(value), _) => (codec.from_xaml)(value)
        (None, Some(value)) => value
        (None, None) => raise missing_member(name)
      }
    },
  }
}

///|
/// Add the member `name` with the name of the object, which is `""` when it has none. `x:Name` gives it too, and `x:Reference`
/// finds the object by it.
pub fn[T] XamlObjectType::add_name(
  self : XamlObjectType[T],
  name : String,
  get : (T) -> String,
) -> Member[String] {
  let added = self.add_member(name, get, default="")
  if self.name_member is Some(other) {
    self.add_problem(name, "the name is already \{other}")
  }
  self.name_member = Some(name)
  self.definition = self.definition.aliased_member(Name, name)
  added
}

///|
/// Add the list `name`. It is empty when the document does not give it, and an empty list is not written. With `content`, the
/// elements in the element itself are its items.
pub fn[T, V : Xaml] XamlObjectType::add_list(
  self : XamlObjectType[T],
  name : String,
  get : (T) -> Array[V],
  content~ : Bool = false,
) -> Member[Array[V]] {
  let item : XamlCodec[V] = Xaml::xaml_codec()
  self.use_codec(name, item)
  self.add_container(
    name,
    content,
    list_type_of(item),
    () => list_value(name, item, []),
    value => list_value(name, item, get(value).map(item.to_xaml)),
  )
  {
    read: object => {
      guard object.members.get(name) is Some(Object(handle)) else { return [] }
      list_of(handle).items.map(item.from_xaml)
    },
  }
}

///|
/// Add the map `name`, whose entries have their keys in `x:Key`. The keys are primitives, enumerations or types with a text. The
/// map is empty when the document does not give it, and an empty one is not written. With `content`, the elements in the element
/// itself are its entries.
pub fn[T, K : Xaml + Eq + Hash, V : Xaml] XamlObjectType::add_map(
  self : XamlObjectType[T],
  name : String,
  get : (T) -> Map[K, V],
  content~ : Bool = false,
) -> Member[Map[K, V]] {
  let key : XamlCodec[K] = Xaml::xaml_codec()
  let item : XamlCodec[V] = Xaml::xaml_codec()
  self.use_codec(name, key)
  self.use_codec(name, item)
  if key.nullable {
    self.add_problem(name, "a key cannot be optional")
  } else if key.to_label is None {
    self.add_problem(
      name,
      "a key needs a text, which values of the type \{key.type_name} do not have",
    )
  }
  self.add_container(
    name,
    content,
    map_type_of(key, item),
    () => map_value(name, key, item, []),
    value => {
      let entries = []
      for k, v in get(value) {
        entries.push(((key.to_xaml)(k), (item.to_xaml)(v)))
      }
      map_value(name, key, item, entries)
    },
  )
  {
    read: object => {
      let map = Map([])
      if object.members.get(name) is Some(Object(handle)) {
        for entry in map_of(handle).entries {
          map[(key.from_xaml)(entry.0)] = (item.from_xaml)(entry.1)
        }
      }
      map
    },
  }
}

///|
/// Add a member with a list or map, which a loading object has from the start. `write` gives that of a value.
fn[T] XamlObjectType::add_container(
  self : XamlObjectType[T],
  name : String,
  content : Bool,
  value_type : @nodes.XamlTypeName,
  empty : () -> @nodes.XamlValue,
  write : (T) -> @nodes.XamlValue raise,
) -> Unit {
  let { value_of, .. } = self
  self.containers.push((name, empty))
  self.definition = self.definition.add_member(name, value_type~, getter=target => {
    if loading_key.unwrap(target) is Some(object) {
      object.members.get_or_default(name, Null)
    } else {
      write(value_of(target))
    }
  })
  self.set_content(name, content)
}
