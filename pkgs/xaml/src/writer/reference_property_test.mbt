// Random trees with names, references, and extensions and converters that wait for several names, checked against a
// model that knows only the static tree: which name is where, what each object holds, and what it needs before its end.

///|
/// What a document has in one place.
priv enum Model {
  Text(String)
  /// The object with this index.
  Node(Int32)
  /// The reference with this index.
  Reference(Int32)
  Array(Array[Model])
  /// What `ask_names` gives for the references with these indexes.
  Asked(Array[Int32])
}

///|
priv struct ModelNode {
  /// The part of the document where the object gets its name.
  mut named_at : Int32
  members : Array[(String, Model)]
  entries : Array[(Model, Model)]
}

///|
priv struct ModelScope {
  parent : Int32?
  names : Map[String, Int32]
}

///|
/// A name that is needed before the step `before` and looked up from the scope with the index `scope`. The document
/// has it in the part `part`.
priv struct ModelReference {
  before : Int32
  /// How many names the extension or converter asks for, or 0 for `x:Reference`.
  asked : Int32
  /// The step that comes before the extension asks for the first time.
  extension : Int32?
  scope : Int32
  part : Int32
  mut name : String
  /// The index of the object that it stands for.
  mut target : Int32?
}

///|
/// A random document and its model. The steps of a load are the ends of objects and collections and the values of
/// extensions.
priv struct Tree {
  state : Ref[UInt32]
  /// The text of the document.
  parts : Array[String]
  mut budget : Int32
  /// Whether extensions and converters ask for names. Each name is then in one scope only, because the model does not
  /// know when they run.
  has_asks : Bool
  mut asks : Int32
  nodes : Array[ModelNode]
  scopes : Array[ModelScope]
  /// The steps that come before each step.
  needs : Array[Array[Int32]]
  /// The part of the document where each step can come at the earliest.
  parts_before : Array[Int32]
  references : Array[ModelReference]
  /// The steps that are the end of each object.
  ends : Array[Int32]
  /// The steps that are the value of an extension.
  values : Array[Int32]
  mut has_duplicate : Bool
}

///|
let tree_names : Array[String] = ["a", "b", "c", "d", "e", "f", "g", "h"]

///|
fn Tree::new(state : Ref[UInt32]) -> Tree {
  let tree = {
    state,
    parts: [],
    budget: 1 + next_random(state, 16),
    has_asks: chance(state, 60),
    asks: 0,
    nodes: [],
    scopes: [{ parent: None, names: Map([]), }],
    needs: [],
    parts_before: [],
    references: [],
    ends: [],
    values: [],
    has_duplicate: false,
  }
  let root = tree.step()
  ignore(tree.node(root, 0, None))
  // A small share gives references to few objects, so that more of them wait for the same one.
  let share = 1 + next_random(state, 100)
  for reference in tree.references {
    let names = tree.names_from(reference.scope)
    reference.name = if names.is_empty() || chance(state, 2) {
      pick(state, tree_names)
    } else {
      names[next_random(state, 1 + (names.length() - 1) * share / 100)]
    }
    tree.parts[reference.part] = reference.name
  }
  for reference in tree.references {
    reference.target = tree.resolve(reference)
  }
  tree
}

///|
/// The names that exist for an object in the scope with the index `scope`.
fn Tree::names_from(self : Tree, scope : Int32) -> Array[String] {
  let found = []
  let mut next = Some(scope)
  while next is Some(scope) {
    let { parent, names, } = self.scopes[scope]
    found.append(names.keys().collect())
    next = parent
  }
  found
}

///|
fn Tree::write(self : Tree, text : String) -> Unit {
  self.parts.push(text)
}

///|
fn Tree::step(self : Tree) -> Int32 {
  self.needs.push([])
  self.parts_before.push(0)
  self.needs.length() - 1
}

///|
/// The text of `step` is written.
fn Tree::close(self : Tree, step : Int32) -> Unit {
  self.parts_before[step] = self.parts.length()
}

///|
/// Write `open`, a name that is chosen when all names are known, and `close`.
fn Tree::reference(
  self : Tree,
  before : Int32,
  scope : Int32,
  open : String,
  close : String,
) -> Model {
  self.write(open)
  let index = self.name(before, scope)
  self.write(close)
  Reference(index)
}

///|
/// Write the name for a reference, and give the index of the reference.
fn Tree::name(
  self : Tree,
  before : Int32,
  scope : Int32,
  asked~ : Int32 = 0,
  extension? : Int32,
) -> Int32 {
  self.references.push({
    before,
    asked,
    extension,
    scope,
    part: self.parts.length(),
    name: "",
    target: None,
  })
  self.write("")
  self.references.length() - 1
}

///|
/// Write a text for `ask_names`.
fn Tree::ask(
  self : Tree,
  before : Int32,
  scope : Int32,
  extension? : Int32,
) -> Model {
  let mode = pick(self.state, ["all", "rest", "each"])
  self.write("\{self.asks} \{mode}")
  self.asks += 1
  let count = 1 + next_random(self.state, 3)
  let names = []
  for _ in 0..<count {
    self.write(" ")
    names.push(self.name(before, scope, asked=count, extension?))
  }
  Asked(names)
}

///|
/// An extension whose value comes before `step`. The result is the step of its end.
fn Tree::extension(self : Tree, step : Int32) -> Int32 {
  let end = self.step()
  let value = self.step()
  self.values.push(value)
  self.needs[value].push(end)
  self.needs[step].push(value)
  end
}

///|
/// One value in element syntax that comes before `step`.
fn Tree::value(self : Tree, step : Int32, scope : Int32) -> Model {
  match next_random(self.state, 8) {
    0 if self.has_asks => {
      let end = self.extension(step)
      self.write("<local:AskExtension Text='")
      let asked = self.ask(step, scope, extension=end)
      self.write("'><local:AskExtension.Item>")
      ignore(self.value(end, scope))
      self.write("</local:AskExtension.Item></local:AskExtension>")
      self.close(end)
      asked
    }
    0 => {
      self.write("<x:String>text</x:String>")
      Text("text")
    }
    1 | 2 => self.reference(step, scope, "<x:Reference Name='", "'/>")
    3 => self.array(step, scope)
    4 => {
      let end = self.extension(step)
      self.write("<local:HoldExtension><local:HoldExtension.Item>")
      let item = self.value(end, scope)
      self.write("</local:HoldExtension.Item></local:HoldExtension>")
      self.close(end)
      item
    }
    _ =>
      if self.budget > 0 {
        self.node(step, scope, None)
      } else {
        self.write("<x:String>last</x:String>")
        Text("last")
      }
  }
}

///|
fn Tree::array(self : Tree, step : Int32, scope : Int32) -> Model {
  let end = self.extension(step)
  self.write("<x:Array Type='x:Object'>")
  let items = []
  for _ in 0..<next_random(self.state, 4) {
    items.push(self.value(end, scope))
  }
  self.write("</x:Array>")
  self.close(end)
  Array(items)
}

///|
/// An object whose end comes before `step`. `write_key` writes its attribute `x:Key`.
fn Tree::node(
  self : Tree,
  step : Int32,
  scope : Int32,
  write_key : (() -> Unit)?,
) -> Model {
  self.budget -= 1
  let index = self.nodes.length()
  let end = self.step()
  self.ends.push(end)
  self.needs[step].push(end)
  // The scope of a card does not exist yet when its key is read.
  let type_name = match next_random(self.state, 8) {
    0 | 1 if write_key is None => "Card"
    2 => "Early"
    _ => "Node"
  }
  let node = { named_at: 0, members: [], entries: [], }
  self.nodes.push(node)
  let own_scope = if type_name == "Card" && index > 0 {
    self.scopes.push({ parent: Some(scope), names: Map([]), })
    self.scopes.length() - 1
  } else {
    scope
  }
  let element = "local:\{type_name}"
  self.write("<\{element} Id='\{index}'")
  if write_key is Some(write_key) {
    write_key()
  }
  let mut late_name = ""
  let name = pick(self.state, tree_names)
  let names = self.scopes[scope].names
  let is_free = !self.has_asks ||
    self.scopes.iter().all(scope => !scope.names.contains(name))
  if chance(self.state, 70) &&
    (if names.contains(name) { chance(self.state, 5) } else { is_free }) {
    if names.contains(name) {
      self.has_duplicate = true
    }
    names[name] = index
    node.named_at = self.parts.length()
    match next_random(self.state, 4) {
      0 => self.write(" x:Name='\{name}'")
      1 => late_name = "<\{element}.Name>\{name}</\{element}.Name>"
      _ => self.write(" Name='\{name}'")
    }
  }
  match next_random(self.state, 6) {
    0 | 1 => {
      let target = self.reference(
        end, own_scope, " Target='{x:Reference ", "}'",
      )
      node.members.push(("Target", target))
    }
    2 => {
      let hold = self.extension(end)
      let target = self.reference(
        hold, own_scope, " Target='{local:Hold Item={x:Reference ", "}}'",
      )
      self.close(hold)
      node.members.push(("Target", target))
    }
    _ => ()
  }
  if self.has_asks && chance(self.state, 30) {
    self.write(" Ask='")
    node.members.push(("Ask", self.ask(end, own_scope)))
    self.write("'")
  }
  self.write(">")
  let members = ["Name", "Tag", "Tags", "Resources", "Children"]
  for i = members.length() - 1; i > 0; i = i - 1 {
    members.swap(i, next_random(self.state, i + 1))
  }
  for member_ in members {
    let tag = "\{element}.\{member_}"
    match member_ {
      "Name" =>
        if late_name != "" {
          node.named_at = self.parts.length()
          self.write(late_name)
        }
      "Tag" =>
        if chance(self.state, 25) {
          self.write("<\{tag}>")
          node.members.push((member_, self.value(end, own_scope)))
          self.write("</\{tag}>")
        }
      "Resources" =>
        if chance(self.state, 20) {
          let table = self.step()
          self.needs[end].push(table)
          self.write("<\{tag}>")
          for i in 0..<(1 + next_random(self.state, 3)) {
            node.entries.push(self.entry(table, own_scope, "k\{i}"))
          }
          self.write("</\{tag}>")
          self.close(table)
        }
      _ =>
        if self.budget > 0 && chance(self.state, 40) {
          let list = self.step()
          self.needs[end].push(list)
          self.write("<\{tag}>")
          let items = []
          for _ in 0..<(1 + next_random(self.state, 4)) {
            items.push(self.value(list, own_scope))
          }
          node.members.push((member_, Array(items)))
          self.write("</\{tag}>")
          self.close(list)
        }
    }
  }
  self.write("</\{element}>")
  self.close(end)
  Node(index)
}

///|
/// An entry of the dictionary that ends at `table`. Its key delays the dictionary, and only an object as a key delays
/// the item.
fn Tree::entry(
  self : Tree,
  table : Int32,
  scope : Int32,
  text : String,
) -> (Model, Model) {
  match next_random(self.state, 5) {
    0 => {
      let key = Ref(Text(""))
      let item = self.node(
        table,
        scope,
        Some(() => {
          if self.has_asks && chance(self.state, 50) {
            self.write(" x:Key='{local:Ask Text=")
            key.val = self.ask(table, scope)
            self.write("}'")
          } else {
            key.val = self.reference(
              table, scope, " x:Key='{x:Reference ", "}'",
            )
          }
        }),
      )
      (key.val, item)
    }
    1 => {
      let start = "<x:Reference x:Key='\{text}' Name='"
      (Text(text), self.reference(table, scope, start, "'/>"))
    }
    2 => {
      self.write("<x:String><x:Key>")
      let key = self.array(table, scope)
      self.write("</x:Key>text</x:String>")
      (key, Text("text"))
    }
    3 => {
      let item = self.step()
      self.needs[table].push(item)
      self.write("<local:Plain><x:Key>")
      let key = self.node(item, scope, None)
      self.write("</x:Key></local:Plain>")
      self.close(item)
      (key, Text("Plain"))
    }
    _ => {
      let write_key = () => self.write(" x:Key='\{text}'")
      (Text(text), self.node(table, scope, Some(write_key)))
    }
  }
}

///|
/// The object that `reference`, whose earlier references are resolved, stands for. It is the one that is already
/// complete, if the innermost scope that has the name so far has such a one, else the innermost one in the document.
fn Tree::resolve(self : Tree, reference : ModelReference) -> Int32? {
  let { name, part, .. } = reference
  let mut next = Some(reference.scope)
  let mut innermost = None
  let mut so_far = None
  while next is Some(scope) {
    let { parent, names, } = self.scopes[scope]
    if names.get(name) is Some(index) {
      if innermost is None {
        innermost = Some(index)
      }
      if so_far is None && self.nodes[index].named_at <= part {
        so_far = Some(index)
      }
    }
    next = parent
  }
  if so_far is Some(index) && self.is_complete(index, part) {
    so_far
  } else {
    innermost
  }
}

///|
/// Whether the object `index` is complete when the load comes to `part`.
fn Tree::is_complete(self : Tree, index : Int32, part : Int32) -> Bool {
  self.done(part)[self.ends[index]]
}

///|
/// The steps that are done when the load comes to `part`.
fn Tree::done(self : Tree, part : Int32) -> Array[Bool] {
  let needs = self.needs_with(_ => true)
  let done = Array::make(needs.length(), false)
  let mut count = -1
  while count != done.iter().filter(step => step).count() {
    count = done.iter().filter(step => step).count()
    for step, before in needs {
      done[step] = self.parts_before[step] <= part &&
        before.iter().all(need => done[need])
    }
  }
  done
}

///|
/// The steps before each step, with those that the resolved references add for which `is_needed` holds. A step that
/// waits for a name that is not known needs itself.
fn Tree::needs_with(
  self : Tree,
  is_needed : (ModelReference) -> Bool,
) -> Array[Array[Int32]] {
  let needs = self.needs.map(list => list.copy())
  for reference in self.references {
    if is_needed(reference) {
      let { before, target, .. } = reference
      needs[before].push(
        match target {
          Some(index) => self.ends[index]
          None => before
        },
      )
    }
  }
  needs
}

///|
/// Whether the value of an extension needs itself at the end of the load. What asks for names has run by then, and only an
/// object that it gave is needed. An extension that waits for its own members runs after that.
fn Tree::has_cycle(self : Tree) -> Bool {
  let done = self.done(self.parts.length() - 1)
  let needs = self.needs_with(reference => {
    match reference {
      { asked: 0, .. } => true
      { asked: 1, target: Some(_), extension, .. } =>
        extension.map(step => done[step]).unwrap_or(true)
      _ => false
    }
  })
  self.values
  .iter()
  .any(value => {
    let reached = Array::make(needs.length(), false)
    let pending = [value]
    while pending.pop() is Some(step) {
      for next in needs[step] {
        if !reached[next] {
          reached[next] = true
          pending.push(next)
        }
      }
    }
    reached[value]
  })
}

///|
fn id_of(value : @nodes.XamlValue) -> String {
  match value {
    Object(handle) =>
      match element_key.unwrap(handle) {
        Some({ values, type_name, .. }) =>
          match values.get("Id") {
            Some(String(id)) => id
            _ => type_name.name
          }
        None => shown(value)
      }
    String(text) => text
    _ => shown(value)
  }
}

///|
/// Check that `value` is what `model` says.
fn Tree::check(
  self : Tree,
  model : Model,
  value : @nodes.XamlValue,
) -> Unit raise {
  match model {
    Text(text) => assert_eq(id_of(value), text)
    Reference(index) =>
      assert_eq(
        Some(id_of(value)),
        self.references[index].target.map(index => "\{index}"),
      )
    Asked(names) => {
      let found = names.filter_map(index => self.references[index].target)
      assert_eq(
        id_of(value),
        if found.length() == names.length() {
          found.map(index => "\{index}").join(" ")
        } else {
          "none"
        },
      )
    }
    Array(items) => {
      let found = match value {
        Object(handle) if @schema.as_array(value) is Some(array) => {
          ignore(handle)
          array.items.iter().collect()
        }
        _ => loaded(value).values.values().collect()
      }
      assert_eq(found.length(), items.length())
      for i, item in items {
        self.check(item, found[i])
      }
    }
    Node(index) => {
      assert_eq(id_of(value), "\{index}")
      let { members, entries, .. } = self.nodes[index]
      for entry in members {
        self.check(entry.1, value_in(value, entry.0))
      }
      let found = items_of(value, "Resources")
      assert_eq(found.length(), entries.length() * 2)
      for i, entry in entries {
        self.check(entry.0, found[i * 2])
        self.check(entry.1, found[i * 2 + 1])
      }
    }
  }
}

///|
/// The types of the random documents, and one that derives from each type of an object. The record has each begin, each
/// change of an object or its collections, and each end, with the `Id` of the object.
fn tree_context(record : Array[String]) -> @schema.SchemaContext raise {
  let owner = "owner"
  let changed = (target : @nodes.XamlObject) => {
    let { values, .. } = element_of(target)
    record.push("set \{id_of(values.get(owner).unwrap_or(Object(target)))}")
  }
  let collection = (name : String) => {
    let get : @schema.MemberGetter = target => {
      let { values, .. } = element_of(target)
      let known = values.get(name)
      if known is Some(known) {
        return known
      }
      let made = new_element(local_type(name), [])
      values[name] = made
      values["owner of \{name}"] = Object(target)
      made
    }
    get
  }
  let asking = @schema.TypeConverter::from_text((context, text) => {
    guard context is Some(context) else { fail("no context") }
    ask_names(record, text, context)
  })
  let node = (name : String) => {
    let mut definition = @schema.XamlTypeDefinition::new("urn:local", name)
      .object_key(element_key)
      .aliased_member(Name, "Name")
      .add_constructor([], (_, _) => new_element(local_type(name), []))
      .initialization(begin=_ => record.push("begin"), end=target => {
        record.push("end \{id_of(Object(target))}")
      })
    for member_ in ["Id", "Name", "Target", "Tag", "Ask"] {
      definition = definition.add_member(
        member_,
        value_type=@schema.object_type,
        type_converter?=if member_ == "Ask" { Some(asking) } else { None },
        setter=(target, value) => {
          element_of(target).values[member_] = value
          changed(target)
        },
      )
    }
    for member_ in ["Tags", "Children", "Resources"] {
      definition = definition.add_member(
        member_,
        value_type=local_type(member_),
        getter=collection(member_),
      )
    }
    definition
  }
  let add = (target : @nodes.XamlObject, value : @nodes.XamlValue) => {
    let { values, .. } = element_of(target)
    values["\{values.length()}"] = value
    record.push("add \{id_of(value)}")
  }
  let list = (name : String) => {
    @schema.XamlTypeDefinition::new("urn:local", name)
    .object_key(element_key)
    .collection(add)
  }
  let derived = (name : String) => {
    @schema.XamlTypeDefinition::new(
      "urn:local",
      "My\{name}",
      base_type=local_type(name),
    ).object_key(element_key)
  }
  context_of([
    node("Node"),
    derived("Node"),
    with_scope(node("Card"), []),
    derived("Card"),
    node("Early").usable_during_initialization(true),
    derived("Early"),
    list("Tags"),
    list("Children"),
    @schema.XamlTypeDefinition::new("urn:local", "Resources")
    .object_key(element_key)
    .dictionary((target, key, value) => {
      add(target, key)
      add(target, value)
    }),
    recorded_type([], local_type("Plain")),
    recorded_type([], local_type("HoldExtension"), members=[
      ("Item", @schema.object_type),
    ]).markup_extension((target, _) => {
      let item = element_of(target).values.get("Item").unwrap_or(Null)
      record.push("provide \{id_of(item)}")
      item
    }),
    recorded_type([], local_type("AskExtension"), members=[
      ("Text", @schema.string_type),
      ("Item", @schema.object_type),
    ]).markup_extension((target, context) => {
      guard element_of(target).values.get("Text") is Some(String(text)) else {
        fail("no text")
      }
      ask_names(record, text, context)
    }),
  ])
}

///|
/// Look up the names in `text`, which come after a number and a mode, and wait for those that are missing: with `all` for
/// every name, with `rest` for those that are missing, and with `each` for the first of them. The value is the object of
/// one name, the identifiers of several objects, or `none`. The record has each run with what it finds.
fn ask_names(
  record : Array[String],
  text : String,
  context : @schema.ServiceContext,
) -> @nodes.XamlValue raise {
  guard context.name_resolver is Some(resolver) &&
    text.split(" ").map(word => word.to_owned()).collect()
    is [number, mode, .. names] else {
    fail("no names to resolve in \{text}")
  }
  let found = []
  let missing = []
  let mut are_complete = true
  for name in names {
    match resolver.resolve(name) {
      Some({ value, fully_initialized, }) => {
        found.push(value)
        if fully_initialized {
          record.push("found \{id_of(value)}")
        } else {
          are_complete = false
        }
      }
      None => missing.push(name)
    }
  }
  let state = if missing.is_empty() && are_complete {
    "complete"
  } else {
    "incomplete"
  }
  record.push("run \{number} \{mode} \{state}")
  if !missing.is_empty() {
    let needed = match mode {
      "all" => names
      "rest" => missing[:]
      _ => missing[:1]
    }
    return match resolver.fixup_token(needed) {
      Some(token) => Object(token)
      None => String("none")
    }
  }
  if found is [value] {
    value
  } else {
    String(found.map(id_of).join(" "))
  }
}

///|
/// Check that `record` has one begin and one end for each of `count` objects, no change of an object after its end, and
/// no extension that provides or finds an object as complete before its end. Nothing runs again at the end of the load
/// that could have run before, except what waits for a name that was already there.
fn check_record(record : Array[String], count : Int32) -> Unit raise {
  let ends : Map[String, Int32] = Map([])
  let mut begins = 0
  for i, entry in record {
    if entry == "begin" {
      begins += 1
    } else if entry.has_prefix("end ") {
      let id = entry[4:].to_owned()
      assert_false(ends.contains(id))
      ends[id] = i
    }
  }
  assert_eq(begins, count)
  assert_eq(ends.length(), count)
  for i, entry in record {
    // `Name` is set before `Id`, when the object has no identifier yet.
    if entry.has_prefix("set ") && ends.get(entry[4:].to_owned()) is Some(end) {
      assert_true(end > i)
    } else if entry.has_prefix("provide ") {
      assert_true(ends.get(entry[8:].to_owned()).unwrap_or(0) < i)
    } else if entry.has_prefix("found ") {
      // An object that waits only for the value of this producer counts as complete, and ends at once.
      let id = entry[6:].to_owned()
      for next = i + 1; next < ends[id]; next = next + 1 {
        let entry = record[next]
        assert_true(
          entry == "set \{id}" ||
          ["found ", "run ", "add "]
          .iter()
          .any(prefix => entry.has_prefix(prefix)),
        )
      }
    }
  }
  let runs : Map[String, Int32] = Map([])
  let mut is_ending = false
  for entry in record {
    if entry == "document end" {
      is_ending = true
    } else if entry.split(" ").map(word => word.to_owned()).collect()
      is ["run", number, mode, state] {
      let count = runs.get(number).unwrap_or(0)
      assert_true(count < 5)
      assert_false(
        is_ending && count > 0 && mode != "all" && state == "complete",
      )
      runs[number] = count + 1
    }
  }
}

///|
/// How a load ends: `ok`, or why it fails.
fn Tree::expected(self : Tree) -> (String, Array[String]) {
  if self.has_duplicate {
    return ("already", [])
  }
  let missing = self.references
    .iter()
    .filter(reference => reference.target is None && reference.asked == 0)
    .map(reference => reference.name)
    .collect()
  if !missing.is_empty() {
    ("unresolved names", missing)
  } else if self.has_cycle() {
    ("cycle", [])
  } else {
    ("ok", [])
  }
}

///|
/// The names that the message of an error lists, each before its position.
fn names_in(message : String) -> Array[String] {
  let names = []
  for part in message.split(" at ") {
    if part.split(" ").last() is Some(name) {
      names.push(name.to_owned())
    }
  }
  ignore(names.pop())
  names
}

///|
/// Load the document, with an entry in the record before its last node. With `prefix` it is loaded into an object of the
/// type with this text before the name of the root element.
fn Tree::load(
  self : Tree,
  record : Array[String],
  prefix? : String,
) -> @nodes.XamlValue raise {
  let context = tree_context(record)
  let nodes = read_text(document(self.parts.join("")), context)
  let settings = match prefix {
    Some(prefix) => {
      guard nodes.iter().find_first(node => node is StartObject(_))
        is Some(StartObject(type_name)) else {
        fail("no root")
      }
      into(new_element(local_type(prefix + type_name.name), []))
    }
    None => @writer.LoadSettings::new()
  }
  let writer = @writer.XamlObjectWriter::new(context, settings~)
  for i, node in nodes {
    if i == nodes.length() - 1 {
      record.push("document end")
    }
    writer.write_node(node)
  }
  writer.close()
  guard writer.result() is Some(Object(root)) else { fail("no result") }
  assert_true(
    settings.root_object is None || settings.root_object == Some(root),
  )
  Object(root)
}

///|
/// Load the document and compare with the model. The result is how the load ends.
fn Tree::run(
  self : Tree,
  record : Array[String],
  prefix? : String,
) -> String raise {
  let (expected, missing) = self.expected()
  let root = self.load(record, prefix?) catch {
    @nodes.XamlWriteError::InvalidNode(message~, ..) => {
      if !message.contains(expected) {
        fail("\{message}, expected \{expected}")
      }
      if !missing.is_empty() {
        assert_eq(names_in(message), missing)
      }
      return expected
    }
    error => raise error
  }
  assert_eq(expected, "ok")
  self.check(Node(0), root)
  check_record(record, self.nodes.length())
  expected
}

///|
test "references and producers that wait in random trees" {
  let state = Ref(20261202U)
  let counts : Map[String, Int32] = Map([])
  for _ in 0..<600 {
    let tree = Tree::new(state)
    let outcome = try {
      let record = []
      let outcome = tree.run(record)
      // A load into a given object of the same or a derived type makes the same calls.
      for prefix in ["", "My"] {
        let other = []
        ignore(tree.run(other, prefix~))
        // An object without its `Id` is there with the name of its type.
        assert_eq(other.map(entry => entry.replace(old=" My", new=" ")), record)
      }
      outcome
    } catch {
      error => fail("\{error} in " + tree.parts.join(""))
    }
    counts[outcome] = counts.get(outcome).unwrap_or(0) + 1
  }
  for outcome in ["ok", "already", "unresolved names", "cycle"] {
    let count = counts.get(outcome).unwrap_or(0)
    if count < 20 {
      fail("only \{count} documents with the outcome: \{outcome}")
    }
  }
}
