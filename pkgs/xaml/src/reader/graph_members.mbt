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
/// `MemberMarkupInfo.ShouldWriteProperty`).
fn GraphWalk::saved_member(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  definition : @schema.XamlMember,
) -> SavedMember? raise SaveFailure {
  if definition.visibility is Hidden || !self.is_eligible(definition) {
    return None
  }
  let is_settable = definition.setter() is Some(_)
  if is_settable && definition.default_value is Some(default) {
    let value = self.value_to_write(handle, definition)
    return if value == Some(default) {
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
    return self.value_to_write(handle, definition).map(value => Set(value))
  }
  // The getter decides whether there is a container to fill, also with a save reader.
  let filled = self.contents_in(definition, self.got_value(handle, definition))
  if filled is None || definition.save_reader() is None {
    return filled
  }
  match self.value_to_write(handle, definition) {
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
/// The value that the save reader of the member gives, `None` when it is unset, or else the getter.
fn GraphWalk::value_to_write(
  self : GraphWalk,
  handle : @nodes.XamlObject,
  definition : @schema.XamlMember,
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
