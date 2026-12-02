// Whether the object writer finds the right object for each name of a description (design D24).

///|
/// The names of a document that two or more objects have, each in its own scope.
priv struct RepeatedNames {
  objects : Array[DescribedObject]
  scopes : Array[SavedScope]
  /// The index of the object by scope and name.
  by_scope : Map[(Int32, String), Int32]
}

///|
/// The index and the name of each object that is named in the document. An object is named in the scope that it is in,
/// also when it is a name scope itself.
fn GraphWalk::named_objects(self : GraphWalk) -> Array[(Int32, String)] {
  let named = []
  for i, object in self.objects {
    if object.name is Some(name) && (object.needs_name || object.has_own_name()) {
      named.push((i, name))
    }
  }
  named
}

///|
/// Raise when two objects of one scope have the same name (System.Xaml `EnsureNoDuplicateNames`), and give the names
/// that several scopes have.
fn GraphWalk::repeated_names(
  self : GraphWalk,
) -> RepeatedNames raise SaveFailure {
  let objects = self.objects
  let named = self.named_objects()
  let counts : Map[String, Int32] = Map([])
  for entry in named {
    counts[entry.1] = counts.get(entry.1).unwrap_or(0) + 1
  }
  let by_scope = Map([])
  for entry in named {
    let (index, name) = entry
    if counts.get(name) is Some(1) {
      continue
    }
    let key = (objects[index].scope, name)
    if by_scope.get(key) is Some(first) {
      raise SaveFailure(
        "the name \{name} of \{self.place_of(index)} is already registered in this scope for \{self.place_of(first)}",
      )
    }
    by_scope[key] = index
  }
  { objects, scopes: self.names.scopes, by_scope, }
}

///|
/// Raise when a reference would not get its object.
///
/// The object writer takes the first scope that has the name, from the reference outward. When the object there is
/// complete, the reference gets it at once, so that an enclosing scope can come before one that has its name later.
/// Every other reference waits until the names of its scope are known.
fn GraphWalk::check_references(
  self : GraphWalk,
  repeated : RepeatedNames,
) -> Unit raise SaveFailure {
  if repeated.by_scope.is_empty() {
    return
  }
  let targets : Map[Int32, Int32] = Map([])
  for entry in self.names.references {
    targets[entry.0] = entry.1
  }
  // The names that the writer has come to, with whether the object is complete.
  let known : Map[(Int32, String), (Int32, Bool)] = Map([])
  let walk = DescriptionWalk::new(self.objects)
  while walk.next() is Some(event) {
    match event {
      StartObject(index) =>
        if targets.get(index) is Some(target) {
          let name = self.name_of(target)
          if repeated.find(index, name, known) is Some((other, true)) &&
            other != target {
            raise self.shadowed(index, target, other)
          }
          if repeated.find(index, name, repeated.by_scope) is Some(other) &&
            other != target {
            raise self.shadowed(index, target, other)
          }
        }
      EndMember(index, member_) if member_.is_name =>
        if repeated.key_of(index) is Some(key) {
          known[key] = (index, false)
        }
      EndObject(index) =>
        if repeated.key_of(index) is Some(key) {
          known[key] = (index, true)
        }
      _ => ()
    }
  }
}

///|
/// The scope and the name of the object `index` when it has a repeated name.
fn RepeatedNames::key_of(
  self : RepeatedNames,
  index : Int32,
) -> (Int32, String)? {
  let { scope, name, .. } = self.objects[index]
  match name {
    Some(name) if self.by_scope.get((scope, name)) == Some(index) =>
      Some((scope, name))
    _ => None
  }
}

///|
/// What `table` has for `name` in the first scope that has it, from the object `index` outward.
fn[T] RepeatedNames::find(
  self : RepeatedNames,
  index : Int32,
  name : String,
  table : Map[(Int32, String), T],
) -> T? {
  for next = Some(self.objects[index].scope) {
    guard next is Some(scope) else { break None }
    if table.get((scope, name)) is Some(found) {
      break Some(found)
    }
    continue self.scopes[scope].parent
  }
}

///|
/// The error of `reference`, which stands for `target` and would get `other`.
fn GraphWalk::shadowed(
  self : GraphWalk,
  reference : Int32,
  target : Int32,
  other : Int32,
) -> SaveFailure {
  let { owner, .. } = self.names.scopes[self.objects[other].scope]
  SaveFailure(
    "the reference \{self.name_of(target)} at \{self.place_of(reference)} cannot stand for \{self.place_of(target)}, because \{self.place_of(other)} has that name in the scope of the \{self.objects[owner].type_.name} at \{self.place_of(owner)}",
  )
}

///|
/// The path of the object `index` for an error message: the names of members and the positions of items from the root.
fn GraphWalk::place_of(self : GraphWalk, index : Int32) -> String {
  // Each object with the one that holds it, and the positions of the member and of the value there.
  let holders : Map[Int32, (Int32, Int32, Int32)] = Map([])
  for holder, object in self.objects {
    for m, member_ in object.members {
      for i, child in member_.children {
        if child is Object(index) {
          holders[index] = (holder, m, i)
        }
      }
    }
  }
  let steps = []
  let mut index = index
  while holders.get(index) is Some((holder, m, i)) {
    let { name, children, .. } = self.objects[holder].members[m]
    let step = match name {
      Attached(owner~, name~) => ".\{owner.name}.\{name}"
      Directive(namespace_uri~, name~) if namespace_uri ==
        @nodes.xaml_language_namespace => ".x:\{name}"
      _ => ".\{name.name()}"
    }
    steps.push(
      if name == @syntax.items_directive {
        "[\{i}]"
      } else if children.length() > 1 {
        "\{step}[\{i}]"
      } else {
        step
      },
    )
    index = holder
  }
  let path = steps.rev().join("")
  if path.is_empty() {
    "the root"
  } else {
    path.strip_prefix(".").unwrap_or(path).to_owned()
  }
}
