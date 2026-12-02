// Which members of an object are written, and with which value (design D21).

///|
/// Whether a document can set the member: it has a getter, and a setter or a container that loading fills (System.Xaml
/// `ObjectMarkupInfo.CanPropertyXamlRoundtrip`).
fn GraphWalk::is_eligible(
  self : GraphWalk,
  definition : @schema.XamlMember,
) -> Bool {
  !definition.is_event() &&
  definition.getter() is Some(_) &&
  (definition.setter() is Some(_) || self.container_type(definition) is Some(_))
}

///|
/// What a member is written with.
priv enum SavedMember {
  /// The value that loading sets.
  Set(@nodes.XamlValue)
  /// The contents that loading adds to the container of the type, which the getter gives.
  Filled(@schema.XamlType, Contents)
}

///|
/// What the member `definition` of `handle` is written with, or `None` when it is not written (System.Xaml
/// `MemberMarkupInfo.ShouldWriteProperty`). `stored` is the value that the attached member store of `handle` has.
fn GraphWalk::saved_member(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  definition : @schema.XamlMember,
  stored? : @nodes.XamlValue,
) -> SavedMember? raise SaveFailure {
  if definition.visibility is Hidden || !self.is_eligible(definition) {
    return None
  }
  let is_settable = definition.setter() is Some(_)
  if is_settable && definition.default_value is Some(default) {
    let value = self.value_to_write(handle, definition, stored)
    // The default is for the getter and not for the store, unless a save reader comes before both.
    let compared = if stored is Some(_) && definition.save_reader() is None {
      Some(self.got_value(handle, definition))
    } else {
      value
    }
    return if compared == Some(default) {
      None
    } else {
      value.map(value => Set(value))
    }
  }
  match definition.should_serialize() {
    Some(check) => {
      let is_written = check(handle) catch {
        error =>
          raise save_failure(
            "the should-serialize check of \{label_on(definition, handle)} failed",
            error,
          )
      }
      if !is_written {
        return None
      }
    }
    None =>
      if !is_settable &&
        self.settings.require_explicit_content_visibility &&
        !(definition.visibility is Content) {
        return None
      }
  }
  if is_settable {
    return self
      .value_to_write(handle, definition, stored)
      .map(value => Set(value))
  }
  // The getter decides whether there is a container to fill, also with a save reader.
  if stored is None || definition.save_reader() is Some(_) {
    let filled = self.contents_in(
      definition,
      self.got_value(handle, definition),
    )
    if filled is None || definition.save_reader() is None {
      return filled
    }
  }
  match self.value_to_write(handle, definition, stored) {
    Some(value) => self.contents_in(definition, value)
    None => None
  }
}

///|
/// The contents of `value`, of the member `definition`, unless it is null or empty.
fn GraphWalk::contents_in(
  self : GraphWalk,
  definition : @schema.XamlMember,
  value : @nodes.XamlValue,
) -> SavedMember? raise SaveFailure {
  guard !(value is Null) && self.container_type(definition) is Some(type_) else {
    return None
  }
  let contents = self.contents_of(type_, value)
  if contents.is_empty() {
    None
  } else {
    Some(Filled(type_, contents))
  }
}

///|
/// The value that the save reader of the member gives, `None` when it is unset, or else `stored` or the getter.
fn GraphWalk::value_to_write(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  definition : @schema.XamlMember,
  stored : @nodes.XamlValue?,
) -> @nodes.XamlValue? raise SaveFailure {
  match definition.save_reader() {
    Some(read) =>
      read(handle) catch {
        error =>
          raise save_failure(
            "the save reader of \{label_on(definition, handle)} failed",
            error,
          )
      }
    None if stored is Some(_) => stored
    None => Some(self.got_value(handle, definition))
  }
}

///|
fn GraphWalk::got_value(
  _self : GraphWalk,
  handle : @nodes.XamlObject,
  definition : @schema.XamlMember,
) -> @nodes.XamlValue raise SaveFailure {
  guard definition.getter() is Some(get) else {
    raise SaveFailure("\{label_on(definition, handle)} has no getter")
  }
  get(handle) catch {
    error =>
      raise save_failure("cannot get \{label_on(definition, handle)}", error)
  }
}

///|
/// A member of an object for an error message, with the type of the object when the member is of another type.
fn label_on(
  definition : @schema.XamlMember,
  handle : @nodes.XamlObject,
) -> String {
  let label = member_label(definition)
  match definition.member_name() {
    Member(owner~, ..) if owner == handle.type_name() => label
    _ => "\{label} of \{handle.type_name()}"
  }
}

///|
/// The attached members in the store of `value` with their values (System.Xaml
/// `AttachablePropertyServices.CopyPropertiesTo`).
fn GraphWalk::stored_members(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> ReadOnlyArray[(@nodes.XamlMemberName, @nodes.XamlValue)] raise SaveFailure {
  guard value is Object(handle) else { return [] }
  let type_ = self.type_of(value)
  guard type_.attached_member_store() is Some(store) else { return [] }
  store(handle) catch {
    error =>
      raise save_failure(
        "cannot list the attached members of \{type_.name}",
        error,
      )
  }
}

///|
/// The registered members of the store of `value` (System.Xaml `ObjectMarkupInfo.AddAttachedProperties`).
fn GraphWalk::attached_members(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> Array[(@schema.XamlMember, @nodes.XamlValue?)] raise SaveFailure {
  let members = []
  for entry in self.stored_members(value) {
    let (name, stored) = entry
    guard name is Attached(_) &&
      self.types.resolve_member(name) is Some(definition) else {
      let type_ = self.type_of(value).name
      raise SaveFailure(
        "the store of \{type_} has \{member_text(name)}, but there is no attachable member of that name",
      )
    }
    members.push((definition, Some(stored)))
  }
  members
}

///|
/// Raise when the text of `value` in the place `what` would leave out an attached member (System.Xaml
/// `ThrowIfPropertiesAreAttached`).
fn GraphWalk::check_nothing_attached(
  self : GraphWalk,
  value : @nodes.XamlValue,
  what : String,
) -> Unit raise SaveFailure {
  if self.stored_members(value) is [first, ..] {
    raise SaveFailure(
      "cannot write \{what} as text, because its value has the attached member \{member_text(first.0)}",
    )
  }
}
