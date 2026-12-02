// Queues of nodes that can be put behind one another in constant time.
//
// The reader holds back the instancing attributes of an element until it knows that no construction
// directive element comes before them. Elements can be held back inside held-back elements to any
// depth, so moving nodes one at a time would take quadratic time. The queues are lists of indices into
// one pool instead of linked objects, so that dropping a long one does not recurse.

///|
priv struct NodePool {
  nodes : Array[(@nodes.XamlNode, @nodes.SourceSpan)]
  /// The index of the node after each node, of its queue or of the free list. -1 ends both.
  next : Array[Int32]
  mut free : Int32
}

///|
priv struct NodeQueue {
  mut first : Int32
  mut last : Int32
}

///|
fn NodePool::new() -> NodePool {
  { nodes: [], next: [], free: -1, }
}

///|
fn NodeQueue::new() -> NodeQueue {
  { first: -1, last: -1, }
}

///|
fn NodeQueue::is_empty(self : NodeQueue) -> Bool {
  self.first < 0
}

///|
/// Put `node` at the end of `queue`.
fn NodePool::push(
  self : NodePool,
  queue : NodeQueue,
  node : (@nodes.XamlNode, @nodes.SourceSpan),
) -> Unit {
  let index = if self.free < 0 {
    self.nodes.push(node)
    self.next.push(-1)
    self.nodes.length() - 1
  } else {
    let index = self.free
    self.free = self.next[index]
    self.nodes[index] = node
    self.next[index] = -1
    index
  }
  self.link(queue, index, index)
}

///|
/// Take the first node of `queue`.
fn NodePool::pop(
  self : NodePool,
  queue : NodeQueue,
) -> (@nodes.XamlNode, @nodes.SourceSpan)? {
  guard !queue.is_empty() else { return None }
  let index = queue.first
  queue.first = self.next[index]
  if queue.is_empty() {
    queue.last = -1
  }
  self.next[index] = self.free
  self.free = index
  Some(self.nodes[index])
}

///|
/// Move all nodes of `source` to the end of `target`.
fn NodePool::append(
  self : NodePool,
  target : NodeQueue,
  source : NodeQueue,
) -> Unit {
  guard !source.is_empty() else { return }
  self.link(target, source.first, source.last)
  source.first = -1
  source.last = -1
}

///|
/// Put the linked nodes `first` to `last` at the end of `queue`.
fn NodePool::link(
  self : NodePool,
  queue : NodeQueue,
  first : Int32,
  last : Int32,
) -> Unit {
  if queue.is_empty() {
    queue.first = first
  } else {
    self.next[queue.last] = first
  }
  queue.last = last
}
