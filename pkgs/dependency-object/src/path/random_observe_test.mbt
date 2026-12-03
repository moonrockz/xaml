///|
/// A list of nodes that reports its changes.
priv struct NodeList {
  items : Array[@dependency.DependencyObject?]
  changed : Signal
}

///|
let node_list_key : @dependency.ValueKey[NodeList] = @dependency.ValueKey::by_identity(
  "NodeList",
)

///|
/// Nodes that point to each other, also in circles, with the properties `Next`, `Value` and `Items`.
///
/// `step` makes a random change. While `depth` is below `limit`, the change callback of `Next` and the callback of the observer make
/// changes too. With `trouble`, so do the getter of the list and the functions that subscribe and unsubscribe, which can also dispose
/// the observer.
priv struct Nodes {
  registry : @dependency.PropertyRegistry
  nodes : Array[@dependency.DependencyObject]
  lists : Array[NodeList]
  next : @dependency.DependencyProperty[@dependency.DependencyObject?]
  value : @dependency.DependencyProperty[Int32]
  items : @dependency.DependencyProperty[NodeList]
  state : Ref[UInt32]
  mut limit : Int32
  mut depth : Int32
  trouble : Bool
  mut dispose : () -> Unit
  mut disposed : Bool
  /// How often a member was read after `dispose`.
  mut late_reads : Int32
}

///|
fn Nodes::new(seed : UInt32, trouble~ : Bool) -> Nodes raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Node", registry~)
  let lists = Array::makei(3, _ => { items: [], changed: Signal::new(), })
  let step : Ref[() -> Unit raise] = Ref(() => ())
  let nodes = {
    registry,
    lists,
    next: @dependency.register(
      "Next",
      owner,
      child_key,
      default_value=None,
      metadata=@dependency.PropertyMetadata::new(changed=(_, _, _, _) => {
        (step.val)()
      }),
      registry~,
    ),
    value: @dependency.register(
      "Value",
      owner,
      @dependency.int_key,
      default_value=0,
      registry~,
    ),
    items: @dependency.register(
      "Items",
      owner,
      node_list_key,
      default_value=lists[0],
      registry~,
    ),
    nodes: Array::makei(5, _ => {
      @dependency.DependencyObject::new(owner, registry~)
    }),
    state: Ref(seed),
    limit: 0,
    depth: 0,
    trouble,
    dispose: () => (),
    disposed: false,
    late_reads: 0,
  }
  step.val = () => nodes.nested_step()
  @path.register_optional(child_key, @dependency.object_key, registry~)
  let list = @path.register_value_type(node_list_key, registry~)
  list.add_property(
    "Count",
    @dependency.int_key,
    get=list => {
      nodes.count_read()
      list.items.length()
    },
    subscribe=(list, changed) => nodes.subscribe(list, changed),
  )
  list.add_indexer(
    @path.int_parameter,
    child_key,
    get=(list, i) => {
      nodes.count_read()
      nodes.make_trouble()
      guard list.items.get(i) is Some(item) else { raise Failed("no \{i}") }
      nodes.make_trouble()
      item
    },
    subscribe=(list, changed) => nodes.subscribe(list, changed),
  )
  for _ in 0..<12 {
    nodes.step()
  }
  nodes
}

///|
/// Count a read by the observer. The test itself reads while `limit` is 0.
fn Nodes::count_read(self : Nodes) -> Unit {
  if self.disposed && self.limit > 0 {
    self.late_reads += 1
  }
}

///|
fn Nodes::subscribe(
  self : Nodes,
  list : NodeList,
  changed : () -> Unit raise,
) -> () -> Unit {
  self.make_trouble()
  let end = list.changed.subscribe(changed)
  self.make_trouble()
  () => {
    self.make_trouble()
    end()
    self.make_trouble()
  }
}

///|
fn Nodes::random(self : Nodes, limit : Int32) -> Int32 {
  random(self.state, limit)
}

///|
fn Nodes::some_node(self : Nodes) -> @dependency.DependencyObject? {
  if self.random(5) == 0 {
    None
  } else {
    Some(pick(self.state, self.nodes))
  }
}

///|
/// Make a random change.
fn Nodes::step(self : Nodes) -> Unit raise {
  let node = pick(self.state, self.nodes)
  let list = pick(self.state, self.lists)
  match self.random(8) {
    0 | 1 => node.set_value(self.value, self.random(10))
    2 | 3 | 4 => node.set_value(self.next, self.some_node())
    5 => node.set_value(self.items, list)
    6 => {
      if list.items.length() > 3 {
        list.items.clear()
      }
      list.items.push(self.some_node())
      list.changed.raise_change()
    }
    _ =>
      if !list.items.is_empty() {
        list.items[self.random(list.items.length())] = self.some_node()
        list.changed.raise_change()
      }
  }
}

///|
/// Make a change during another one, sometimes.
fn Nodes::nested_step(self : Nodes) -> Unit raise {
  if self.depth < self.limit && self.random(3) == 0 {
    self.depth += 1
    defer {
      self.depth -= 1
    }
    self.step()
  }
}

///|
fn Nodes::make_trouble(self : Nodes) -> Unit {
  if self.trouble && self.limit > 0 {
    if self.random(400) == 0 {
      (self.dispose)()
    }
    self.nested_step() catch {
      _ => ()
    }
  }
}

///|
fn Nodes::subscriptions(self : Nodes) -> Int32 {
  self.lists
  .iter()
  .fold(init=0, (sum, list) => sum + list.changed.handlers.length())
}

///|
/// Observe a random path during random changes. Return the number of results.
fn observe_randomly(seed : UInt32, trouble~ : Bool) -> Int32 raise {
  let nodes = Nodes::new(seed, trouble~)
  let text = pick(nodes.state, [
    "Next.Value", "Next.Next.Next.Value", "Items[0].Value", "Items.Count", "Next.Items[1].Next.Value",
    "Items[0].Items[1].Items[0].(Node.Value)", "(Node.Next).(Node.Next)", "Next.Items[0].Next.Items.Count",
  ])
  let path = @path.parse(
    text,
    resolver=@path.PathResolver::new(owner=(_, _) => nodes.nodes[0].owner_type()),
    registry=nodes.registry,
  )
  let source = @dependency.object_key.wrap(nodes.nodes[0])
  let last = Ref("")
  let count = Ref(0)
  nodes.limit = 3
  let observer = path.observe(source, result => {
    if nodes.disposed {
      fail("\{text}, seed \{seed}: a result after `dispose`")
    }
    last.val = result_text(result)
    count.val += 1
    nodes.nested_step()
  })
  nodes.dispose = () => {
    nodes.disposed = true
    observer.dispose()
  }
  for i in 0..<40 {
    // Evaluate without more changes.
    nodes.limit = 0
    let result = path.get(source)
    if !nodes.disposed && last.val != result_text(result) {
      fail(
        "\{text}, seed \{seed}, step \{i}: the last result is \{last.val}, and the path gives \{result_text(result)}",
      )
    }
    let reached = match result {
      Value(_) => path.segments().length()
      Failure({ segment, reason: Raised(_), .. }) => segment + 1
      Failure({ segment, .. }) => segment
    }
    let mut expected = 0
    if !nodes.disposed {
      for segment in path.segments()[:reached] {
        if segment is (Indexer(_) | Property("Count")) {
          expected += 1
        }
      }
    }
    if nodes.subscriptions() != expected {
      fail(
        "\{text}, seed \{seed}, step \{i}: \{nodes.subscriptions()} subscriptions instead of \{expected}",
      )
    }
    nodes.limit = 3
    nodes.step()
  }
  nodes.limit = 0
  (nodes.dispose)()
  assert_eq(nodes.subscriptions(), 0)
  assert_eq(nodes.late_reads, 0)
  count.val
}

///|
test "the last result is what the path gives" {
  let mut count = 0
  for seed in 0U..<2000U {
    count += observe_randomly(seed, trouble=false)
  }
  assert_true(count > 10000)
}

///|
test "getters and change sources that change the path" {
  let mut count = 0
  for seed in 0U..<2000U {
    count += observe_randomly(seed, trouble=true)
  }
  assert_true(count > 10000)
}
