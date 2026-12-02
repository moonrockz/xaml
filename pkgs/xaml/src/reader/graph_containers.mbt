// Collections, dictionaries and arrays of a graph (design D20).

///|
/// What a collection or dictionary holds.
priv enum Contents {
  Items(ReadOnlyArray[@nodes.XamlValue])
  Entries(ReadOnlyArray[(@nodes.XamlValue, @nodes.XamlValue)])
}

///|
fn Contents::is_empty(self : Contents) -> Bool {
  match self {
    Items(items) => items.is_empty()
    Entries(entries) => entries.is_empty()
  }
}

///|
fn is_container(type_ : @schema.XamlType) -> Bool {
  type_.is_collection() || type_.is_dictionary()
}

///|
/// The value type of a member when it is a collection or dictionary.
fn GraphWalk::container_type(
  self : GraphWalk,
  definition : @schema.XamlMember,
) -> @schema.XamlType? {
  match self.value_type(definition) {
    Some(type_) if is_container(type_) => Some(type_)
    _ => None
  }
}

///|
/// The contents of `value`, a container of the type `type_`. The enumerator is that of the object, which takes its
/// handle.
fn GraphWalk::contents_of(
  self : GraphWalk,
  type_ : @schema.XamlType,
  value : @nodes.XamlValue,
) -> Contents raise SaveFailure {
  let runtime = self.type_of(value)
  let is_dictionary = type_.is_dictionary()
  guard value is Object(handle) &&
    (if is_dictionary {
      runtime.is_dictionary()
    } else {
      runtime.is_collection()
    }) else {
    raise SaveFailure("\{value_text(value)} is no \{type_.name}")
  }
  let what = if is_dictionary { "entries" } else { "items" }
  let failed = (error : Error) => {
    save_failure("cannot enumerate the \{what} of \{runtime.name}", error)
  }
  if is_dictionary {
    if runtime.entry_enumerator() is Some(enumerate) {
      return Entries(enumerate(handle)) catch { error => raise failed(error) }
    }
  } else if runtime.item_enumerator() is Some(enumerate) {
    return Items(enumerate(handle)) catch { error => raise failed(error) }
  }
  raise SaveFailure(
    "the \{what} of \{runtime.name} cannot be enumerated, because it registers no enumerator",
  )
}

///|
/// Add `x:_Items` to the object `index`, unless `contents` is empty.
fn GraphWalk::describe_contents(
  self : GraphWalk,
  index : Int32,
  contents : Contents,
) -> Unit {
  if contents.is_empty() {
    return
  }
  let children = []
  self.objects[index].members.push(
    DescribedMember::directive(@syntax.items_directive, children),
  )
  match contents {
    Items(items) => self.describe_items(items, children, 0)
    Entries(entries) => {
      let key_type = self.objects[index].type_.key_type.bind(name => {
        self.types.get_type(name)
      })
      self.describe_entries(entries, key_type, children, 0)
    }
  }
}

///|
/// Describe the items from the position `next`.
fn GraphWalk::describe_items(
  self : GraphWalk,
  items : ReadOnlyArray[@nodes.XamlValue],
  children : Array[DescribedChild],
  next : Int32,
) -> Unit {
  if next < items.length() {
    self.steps.push(() => {
      self.describe_items(items, children, next + 1)
      children.push(Object(self.object_of(items[next])))
    })
  }
}

///|
/// Describe the entries from the position `next`: the value and then its key.
fn GraphWalk::describe_entries(
  self : GraphWalk,
  entries : ReadOnlyArray[(@nodes.XamlValue, @nodes.XamlValue)],
  key_type : @schema.XamlType?,
  children : Array[DescribedChild],
  next : Int32,
) -> Unit {
  if next < entries.length() {
    self.steps.push(() => {
      let (key, value) = entries[next]
      self.describe_entries(entries, key_type, children, next + 1)
      let item = Ref(0)
      self.steps.push(() => {
        if !self.gives_key(value, key) {
          // The object writer reads the key inside the item, also when that is a name scope.
          let object = self.objects[item.val]
          let scope = self.names.scope
          self.names.scope = object.inner_scope
          self.steps.push(() => self.names.scope = scope)
          let child = self.key_child(key, key_type)
          object.members.insert(
            0,
            DescribedMember::directive(@syntax.key_directive, [child]),
          )
        }
      })
      item.val = self.object_of(value)
      children.push(Object(item.val))
    })
  }
}

///|
/// The value of `x:Key`: text of the key type, and an object for a key of another type (System.Xaml
/// `MemberMarkupInfo.ForDictionaryItems`).
fn GraphWalk::key_child(
  self : GraphWalk,
  key : @nodes.XamlValue,
  key_type : @schema.XamlType?,
) -> DescribedChild raise SaveFailure {
  guard key_type is Some(key_type) &&
    (match @schema.value_type_name(key) {
      Some(name) => self.known_type(name).name == key_type.name
      None => false
    }) else {
    return Object(self.object_of(key))
  }
  let conversion = self.conversion_of(key_type)
  self.child_of(key, { ..conversion, what: "an x:Key of \{conversion.what}", })
}

///|
/// Whether loading `value` without `x:Key` gives it the key `key`, because that is the value of its `x:Key` alias. The
/// document must have that value, unless it is the default, which System.Xaml `MemberMarkupInfo.ShouldOmitKey` does not
/// check. A save reader gives the value that the document has.
fn GraphWalk::gives_key(
  self : GraphWalk,
  value : @nodes.XamlValue,
  key : @nodes.XamlValue,
) -> Bool raise SaveFailure {
  guard value is Object(handle) &&
    self.type_of(value).aliased_member(Key) is Some(definition) &&
    self.is_eligible(definition) &&
    self.value_to_write(handle, definition, None) == Some(key) else {
    return false
  }
  definition.default_value == Some(key) ||
  self.saved_member(handle, definition) is Some(Set(_))
}

///|
/// A list without an item type, as an array of the nearest common base type of its items. A null needs an item type
/// that takes it, which `x:Object` does.
fn GraphWalk::list_of(
  self : GraphWalk,
  items : ReadOnlyArray[@nodes.XamlValue],
) -> Int32 raise SaveFailure {
  let context = self.types.context
  let mut common : @nodes.XamlTypeName? = None
  for item in items {
    if item is Null {
      continue
    }
    let item_type = match item {
      List(_) => @schema.array_value_type
      _ => self.type_of(item).name
    }
    common = match common {
      None => Some(item_type)
      Some(first) =>
        for base = first {
          if base == @schema.object_type ||
            context.is_assignable(item_type, base) {
            break Some(base)
          }
          continue self.known_type(base).base_type.unwrap_or(
              @schema.object_type,
            )
        }
    }
  }
  let common = common.unwrap_or(@schema.object_type)
  let item_type = if items.contains(Null) && !context.accepts(common, Null) {
    @schema.object_type
  } else {
    common
  }
  self.array_of(item_type, items)
}

///|
/// `x:Array` with the text of the item type and, when there are items, the contents of its `Items` (System.Xaml
/// `ObjectMarkupInfo.ForArray`). The text comes after the items, which can need prefixes first.
fn GraphWalk::array_of(
  self : GraphWalk,
  item_type : @nodes.XamlTypeName,
  items : ReadOnlyArray[@nodes.XamlValue],
) -> Int32 raise SaveFailure {
  let owner = @schema.array_extension_type
  let type_ = self.known_type(owner)
  let index = self.add_object(type_)
  let { members, .. } = self.objects[index]
  let member_ = (name : String, children : Array[DescribedChild]) => {
    members.push({
      name: Member(owner~, name~),
      definition: type_.find_member(name),
      children,
      is_name: false,
    })
  }
  let type_text = []
  member_("Type", type_text)
  self.steps.push(() => {
    type_text.push(Text(self.declarations.type_text(item_type)))
  })
  if !items.is_empty() {
    let contents = self.add_object(
      self.known_type(@schema.object_list_type),
      is_retrieved=true,
    )
    member_("Items", [Object(contents)])
    self.describe_contents(contents, Items(items))
  }
  index
}

///|
/// Write the container of a settable member as a get object where the loaded object has the same one: the container
/// has the type of the member and nothing but items, and the first item is no markup extension, which could stand for
/// the container (System.Xaml `MemberMarkupInfo.RemoveObjectNodesForCollectionOrDictionary`). A first item that the member
/// takes keeps the container too, because the text reader would give the item as the value of the member, and so does a
/// member that has no empty container before the load sets it.
fn GraphWalk::retrieve_containers(self : GraphWalk) -> Unit {
  for object in self.objects {
    for member_ in object.members {
      if member_.definition is Some(definition) &&
        definition.setter() is Some(_) &&
        !definition.is_attached() &&
        self.container_type(definition) is Some(type_) &&
        member_.children is [Object(index)] {
        let container = self.objects[index]
        if container.type_.name == type_.name &&
          !container.type_.is_name_scope() &&
          container.members is [{ name, children, .. }] &&
          name == @syntax.items_directive &&
          children is [Object(first), ..] &&
          !self.objects[first].type_.is_markup_extension() &&
          !self.types.context.is_assignable(
            self.objects[first].type_.name,
            type_.name,
          ) &&
          self.starts_empty(object, definition, type_) {
          container.is_retrieved = true
        }
      }
    }
  }
}

///|
/// Whether the object that loading creates for `object` has an empty container of the type `type_` in the member
/// `definition`. Only a new object can tell. One that needs arguments is not created for that.
fn GraphWalk::starts_empty(
  self : GraphWalk,
  object : DescribedObject,
  definition : @schema.XamlMember,
  type_ : @schema.XamlType,
) -> Bool {
  if object.members
    .iter()
    .any(member_ => @syntax.is_construction_directive(member_.name)) {
    return false
  }
  self.new_containers.get_or_init(
    (object.type_.name, definition.member_name()),
    () => {
      guard object.type_.default_constructor() is Some(selected) else {
        return false
      }
      let created = selected.invoke(object.type_.name.type_arguments, []) catch {
        _ => return false
      }
      try {
        guard created is Object(handle) &&
          self.type_of(created).name == object.type_.name else {
          return false
        }
        let value = self.got_value(handle, definition)
        !(value is Null) &&
        self.type_of(value).name == type_.name &&
        self.contents_of(type_, value).is_empty()
      } catch {
        _ => false
      }
    },
  )
}
