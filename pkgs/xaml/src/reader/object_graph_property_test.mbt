// Random graphs: the graph that loads from the saved nodes and from their text has the shape of the saved one, or the
// reader reports a name that the document cannot have.

///|
/// A pseudo-random number below `limit`.
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 16) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// The settable containers of a panel with their types.
let graph_containers : Array[(String, String)] = [
  ("Items", "ItemList"),
  ("Scoped", "ScopeList"),
  ("Table", "Lookup"),
]

///|
/// The types of the random graphs. `Stack` and `Card` are like `Panel`, but a `Card` is a name scope and so is the
/// collection in `Children` of a `Stack`. A new object of them has the containers that its members can retrieve.
fn graph_context() -> @schema.SchemaContext raise {
  let object = @schema.object_type
  let panel = (name : String, children : String) => {
    let definition = kept_type(ui_type(name), [
      ("Name", @schema.string_type),
      ("Child", object),
      ("Next", object),
      ("Number", @schema.int32_type),
    ])
    for entry in graph_containers {
      ignore(
        definition.add_member(
          entry.0,
          value_type=ui_type(entry.1),
          getter=kept_getter(entry.0),
          setter=kept_setter(entry.0),
        ),
      )
    }
    definition
    .add_constructor([], (_, _) => {
      new_element(
        ui_type(name),
        values=graph_containers.map(entry => {
          (entry.0, new_element(ui_type(entry.1)))
        }),
      )
    })
    .aliased_member(Name, "Name")
    |> with_container("Children", ui_type(children))
    |> with_container("Resources", ui_type("Lookup"))
  }
  saved_context([
    panel("Panel", "ItemList"),
    panel("Stack", "ScopeList"),
    as_scope(panel("Card", "ItemList")),
    saved_type(ui_type("Plain"), [("Child", object), ("Next", object)]),
    saved_list(ui_type("ItemList")),
    as_scope(saved_list(ui_type("ScopeList"))),
    saved_dictionary(ui_type("Lookup")),
  ])
}

///|
/// A random graph. Every object can be in every place.
priv struct Graph {
  state : Ref[UInt32]
  objects : Array[@nodes.XamlValue]
  /// Whether arrays hold objects and keys are objects. Else every graph that is saved can be loaded.
  has_objects_within : Bool
  /// How many objects have a name, and how many different names there are.
  mut named : Int32
  names : Map[String, Unit]
}

///|
fn Graph::new(seed : UInt32) -> Graph raise {
  let state = Ref(seed)
  let graph = {
    state,
    objects: [],
    has_objects_within: seed % 2 == 0,
    named: 0,
    names: Map([]),
  }
  let count = 1 + random(state, 12)
  let types = [
    "Panel", "Stack", "Card", "Plain", "ItemList", "ScopeList", "Lookup",
  ]
  for _ in 0..<count {
    graph.objects.push(
      new_element(ui_type(types[random(state, types.length())])),
    )
  }
  let names = 1 + random(state, 12)
  for object in graph.objects {
    graph.fill(element(object), names)
  }
  graph
}

///|
fn Graph::chance(self : Graph, one_in : Int32) -> Bool {
  random(self.state, one_in) == 0
}

///|
/// Give `object` random members and contents. The names are the first `names` ones.
fn Graph::fill(self : Graph, object : Element, names : Int32) -> Unit raise {
  let { type_name, values, items, .. } = object
  let is_panel = type_name.name is ("Panel" | "Stack" | "Card")
  if is_panel && self.chance(3) {
    let name = if self.chance(6) { "" } else { "n\{random(self.state, names)}" }
    values["Name"] = String(name)
    if name != "" {
      self.named += 1
      self.names[name] = ()
    }
  }
  if is_panel || type_name.name == "Plain" {
    for name in ["Child", "Next"] {
      if self.chance(2) {
        values[name] = self.value(0)
      }
    }
  }
  if is_panel {
    if self.chance(4) {
      values["Number"] = Int(random(self.state, 100))
    }
    for
      entry in [
        ("Items", "ItemList"),
        ("Scoped", "ScopeList"),
        ("Table", "Lookup"),
      ] {
      let (name, type_) = entry
      let candidates = self.objects.filter(value => {
        value is Object(handle) && handle.type_name() == ui_type(type_)
      })
      if !candidates.is_empty() && self.chance(2) {
        values[name] = candidates[random(self.state, candidates.length())]
      }
    }
    let children = new_element(
      ui_type(if type_name.name == "Stack" { "ScopeList" } else { "ItemList" }),
    )
    let resources = new_element(ui_type("Lookup"))
    self.add_items(element(children).items, false)
    self.add_items(element(resources).items, true)
    values["Children"] = children
    values["Resources"] = resources
  }
  match type_name.name {
    "ItemList" | "ScopeList" => self.add_items(items, false)
    "Lookup" => self.add_items(items, true)
    _ => ()
  }
}

///|
fn Graph::add_items(
  self : Graph,
  items : Array[(@nodes.XamlValue, @nodes.XamlValue)],
  has_keys : Bool,
) -> Unit {
  for _ in 0..<random(self.state, 4) {
    items.push((if has_keys { self.value(1) } else { Null }, self.value(0)))
  }
}

///|
/// A random value, mostly an object. Keys have the depth 1, and the items of arrays a greater one than the array.
fn Graph::value(self : Graph, depth : Int32) -> @nodes.XamlValue {
  match random(self.state, 12) {
    0 => Null
    1 => Int(random(self.state, 10))
    2 => String("text \{random(self.state, 3)}")
    3 => @schema.type_value(ui_type("Panel"))
    4 if depth < 3 =>
      @nodes.XamlValue::list(
        Array::makei(random(self.state, 3), _ => self.value(depth + 1)),
      )
    _ if depth > 0 && !self.has_objects_within => Int(random(self.state, 10))
    _ => self.objects[random(self.state, self.objects.length())]
  }
}

///|
/// Check that `actual` is `expected` as it is loaded. An object of `actual` stands for one object of `expected`. The
/// other way round there can be several, one in each of `scopes` name scopes.
fn expect_unfolded(
  expected : @nodes.XamlValue,
  actual : @nodes.XamlValue,
  scopes : Int32,
  source : String,
) -> Unit raise {
  let pending = [(expected, actual, "the root")]
  let pairs : Array[(Element, Element)] = []
  let array_of = (value : @nodes.XamlValue) => {
    match value {
      List(items) => Some(items)
      _ => @schema.as_array(value).map(array => array.items)
    }
  }
  while pending.pop() is Some((left, right, path)) {
    let check = (same : Bool, what : String) => {
      if !same {
        fail("\{what} differs at \{path} in \{source}")
      }
    }
    if (array_of(left), array_of(right)) is (Some(left), Some(right)) {
      check(left.length() == right.length(), "the length")
      for i, item in left {
        pending.push((item, right[i], "\{path}[\{i}]"))
      }
      continue
    }
    guard left is Object(left_handle) &&
      right is Object(right_handle) &&
      element_key.unwrap(left_handle) is Some(left) &&
      element_key.unwrap(right_handle) is Some(right) else {
      check(left == right, "the value")
      continue
    }
    let images = pairs.filter(pair => physical_equal(pair.0, left))
    if images.iter().any(pair => physical_equal(pair.1, right)) {
      continue
    }
    check(
      !pairs.iter().any(pair => physical_equal(pair.1, right)),
      "the identity",
    )
    check(images.length() < scopes, "the number of copies")
    pairs.push((left, right))
    check(left.type_name == right.type_name, "the type")
    for name in [..left.values.keys(), ..right.values.keys()] {
      let path = "\{path}.\{name}"
      match (left.values.get(name), right.values.get(name)) {
        (Some(left), Some(right)) if name is ("Children" | "Resources") =>
          // The containers are not the same objects as in other places.
          for i, item in element(left).items {
            check(
              element(left).items.length() == element(right).items.length(),
              "the number in \{name}",
            )
            let other = element(right).items[i]
            pending.push((item.0, other.0, "the key of \{path}[\{i}]"))
            pending.push((item.1, other.1, "\{path}[\{i}]"))
          }
        (Some(left), None) if name is ("Children" | "Resources") =>
          check(element(left).items.is_empty(), name)
        (left, right) => {
          let left = match left {
            None | Some(String("")) => @nodes.XamlValue::Null
            Some(value) => value
          }
          let right = right.unwrap_or(Null)
          if name == "Name" && left is Null {
            check(
              right is Null ||
              (right is String(text) && text.has_prefix("__ReferenceID")),
              "the name",
            )
          } else {
            pending.push((left, right, path))
          }
        }
      }
    }
    check(left.items.length() == right.items.length(), "the number of items")
    for i, item in left.items {
      let other = right.items[i]
      pending.push((item.0, other.0, "the key of \{path}[\{i}]"))
      pending.push((item.1, other.1, "\{path}[\{i}]"))
    }
  }
}

///|
fn load_error(error : Error) -> String {
  match error {
    @nodes.XamlWriteError::InvalidNode(message~, ..) => message
    _ => @schema.error_message(error)
  }
}

///|
test "random graphs" {
  let context = graph_context()
  let mut loaded = 0
  for seed in 1U..<1500U {
    let graph = Graph::new(seed)
    let root = graph.objects[0]
    let reader = @reader.XamlObjectReader::new(root, context)
    if reader.diagnostics().iter().collect() is [diagnostic, ..] {
      // Only equal names make a graph that cannot be written.
      let message = diagnostic.message
      assert_true(
        message.contains("is already registered in this scope") ||
        message.contains("cannot stand for"),
      )
      // An object that is a key in one name scope and has a place in another is written twice, with its name.
      assert_true(
        graph.named > graph.names.length() || graph.has_objects_within,
      )
      continue
    }
    let nodes = @nodes.read_all(reader)
    let mut scopes = 1
    for node in nodes {
      if node is StartObject({ name: "Card" | "ScopeList" | "Stack", .. }) {
        scopes += 1
      }
    }
    let check = (value : @nodes.XamlValue, source : String) => {
      expect_unfolded(root, value, scopes, "seed \{seed}: \{source}")
    }
    let direct = loaded_from(context, @nodes.NodeListReader::new(nodes)) catch {
      error => {
        // An array or a key that comes back to its holder has no value in time, and a name scope is created after
        // its key. System.Xaml writes such graphs too, and loads them as little.
        let message = load_error(error)
        if !graph.has_objects_within ||
          !(message.contains("a cycle of references") ||
          message.contains("names cannot be used before the name scope")) {
          fail("seed \{seed}: \{message} in \{show(nodes)}")
        }
        continue
      }
    }
    loaded += 1
    check(direct, show(nodes))
    for mode in [@writer.WriterMode::RoundTrip, SystemXaml] {
      let text = saved_text(context, nodes, mode) catch {
        error => {
          // A collection whose first item could be the value of the member itself has no text (design D26).
          let message = load_error(error)
          if !message.contains("the reader would not give this as the value of") {
            fail("seed \{seed}: \{message} in \{show(nodes)}")
          }
          break
        }
      }
      let reader = @reader.XamlTextReader::new(text, context)
      let value = loaded_from(context, reader) catch {
        error => fail("seed \{seed}: \{load_error(error)} in \{text}")
      }
      check(value, text)
    }
  }
  // Most graphs can be saved and loaded.
  assert_true(loaded > 1000)
}
