// Random handlers, trees and raises: the handlers that run, and what they see, are those of a simple model of the rules of WPF.
// Types, elements, events and arguments are numbers.

///|
fn random(state : Ref[UInt32], limit : Int32) -> Int32 {
  state.val = state.val * 1664525 + 1013904223
  ((state.val >> 16) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// What a handler does after it has recorded its run.
priv enum Action {
  SetHandled(Bool)
  /// `None` clears the source.
  SetSource(Int32?)
  SetEvent(Int32)
  Add(Int32, Order)
  /// Remove one of the handlers that the element has, by its position.
  Remove(Int32, Int32)
  Register(Int32, Order)
  Move(Int32, Int32?)
  /// Raise the same arguments on an element. An error ends there when the flag is set.
  RaiseAgain(Int32, Bool)
  Fail
}

///|
/// A handler that is to be added.
priv struct Order {
  event : Int32
  handled_events_too : Bool
  /// Which list of actions it does.
  behavior : Int32
}

///|
/// A handler that a world runs with the element and the arguments.
priv struct Listener {
  event : Int32
  handled_events_too : Bool
  run : (Int32, Int32) -> Unit raise
}

///|
/// A tree with types, events, handlers and arguments: the model or the real one.
priv trait World {
  fn add(Self, Int32, Listener) -> Unit raise
  fn remove(Self, Int32, Int32) -> Unit raise
  fn register(Self, Int32, Listener) -> Unit raise
  fn move_to(Self, Int32, Int32?) -> Unit raise
  fn new_args(Self, Int32, Int32?) -> Int32 raise
  fn set_handled(Self, Int32, Bool) -> Unit raise
  fn set_source(Self, Int32, Int32?) -> Unit raise
  fn set_event(Self, Int32, Int32) -> Unit raise
  fn raise_on(Self, Int32, Int32) -> Unit raise
  fn text(Self, Int32) -> String
}

///|
/// The handlers of a random case, as they run in one world.
priv struct Player[W] {
  world : W
  behaviors : Array[Array[Action]]
  log : Array[String]
  mut handlers : Int32
  mut nested : Int32
  /// How many handlers still act. Without an end, handlers that add handlers would make too many.
  mut budget : Int32
}

///|
/// The handler that `order` asks for. Its label is the number of those before it.
fn[W : World] Player::listener(self : Player[W], order : Order) -> Listener {
  let label = self.handlers
  self.handlers += 1
  let { event, handled_events_too, behavior, } = order
  let run = (element, args) => {
    self.log.push("\{label} on \{element}: \{self.world.text(args)}")
    guard self.budget > 0 else { return }
    self.budget -= 1
    for action in self.behaviors[behavior] {
      self.act(action, args)
    }
  }
  { event, handled_events_too, run, }
}

///|
fn[W : World] Player::act(
  self : Player[W],
  action : Action,
  args : Int32,
) -> Unit raise {
  let world = self.world
  match action {
    SetHandled(handled) => world.set_handled(args, handled)
    SetSource(source) => world.set_source(args, source)
    SetEvent(event) => world.set_event(args, event)
    Add(element, order) => world.add(element, self.listener(order))
    Remove(element, index) => world.remove(element, index)
    Register(owner, order) => world.register(owner, self.listener(order))
    Move(element, parent) => world.move_to(element, parent)
    RaiseAgain(element, catches) => {
      guard self.nested < 3 else { return }
      self.nested += 1
      defer {
        self.nested -= 1
      }
      world.raise_on(element, args) catch {
        Failed(_) if catches => self.log.push("caught")
        error => raise error
      }
      self.log.push("back: \{world.text(args)}")
    }
    Fail => raise Failed("handler")
  }
}

///|
/// Raise arguments from outside of a handler, and record how it ends.
fn[W : World] Player::raise_on(
  self : Player[W],
  element : Int32,
  args : Int32,
) -> Unit raise {
  self.log.push("raise on \{element}")
  self.budget = 40
  self.world.raise_on(element, args) catch {
    Failed(_) => self.log.push("failed")
    error => raise error
  }
  self.log.push("end: \{self.world.text(args)}")
}

///|
/// The types, the elements and the events of a random case.
priv struct Cast {
  /// The base of each type but the first, which is the base of all.
  bases : Array[Int32]
  types : Array[Int32]
  strategies : Array[@events.RoutingStrategy]
}

///|
/// A handler in a list of the model.
priv struct ModelArgs {
  mut event : Int32
  mut handled : Bool
  mut source : Int32?
  mut original_source : Int32?
}

///|
/// Lists and loops for what WPF documents.
priv struct Model {
  cast : Cast
  parents : Array[Int32?]
  listeners : Array[Array[Listener]]
  class_listeners : Array[Array[Listener]]
  args : Array[ModelArgs]
}

///|
fn Model::new(cast : Cast) -> Model {
  {
    cast,
    parents: cast.types.map(_ => None),
    listeners: cast.types.map(_ => []),
    class_listeners: cast.bases.map(_ => []),
    args: [],
  }
}

///|
/// Whether `element` is `ancestor` or below it.
fn Model::is_below(self : Model, element : Int32, ancestor : Int32) -> Bool {
  for next = Some(element); next is Some(element); next = self.parents[element] {
    if element == ancestor {
      return true
    }
  }
  false
}

///|
impl World for Model with fn add(self, element, listener) {
  self.listeners[element].push(listener)
}

///|
impl World for Model with fn remove(self, element, index) {
  if index < self.listeners[element].length() {
    ignore(self.listeners[element].remove(index))
  }
}

///|
impl World for Model with fn register(self, owner, listener) {
  self.class_listeners[owner].push(listener)
}

///|
impl World for Model with fn move_to(self, element, parent) {
  self.parents[element] = None
  if parent is Some(parent) && !self.is_below(parent, element) {
    self.parents[element] = Some(parent)
  }
}

///|
impl World for Model with fn new_args(self, event, source) {
  self.args.push({ event, handled: false, source, original_source: source, })
  self.args.length() - 1
}

///|
impl World for Model with fn set_handled(self, args, handled) {
  self.args[args].handled = handled
}

///|
impl World for Model with fn set_source(self, args, source) {
  let args = self.args[args]
  if args.source is None && args.original_source is None {
    args.original_source = source
  }
  args.source = source
}

///|
impl World for Model with fn set_event(self, args, event) {
  self.args[args].event = event
}

///|
impl World for Model with fn raise_on(self, element, args) {
  let event = self.args[args].event
  let strategy = self.cast.strategies[event]
  World::set_source(self, args, Some(element))
  let mut route = [element]
  if !(strategy is Direct) {
    while self.parents[route[route.length() - 1]] is Some(parent) {
      route.push(parent)
    }
  }
  if strategy is Tunnel {
    route = route.rev()
  }
  let calls = []
  for element in route {
    for owner = self.cast.types[element] {
      for listener in self.class_listeners[owner] {
        calls.push((element, listener))
      }
      if owner == 0 {
        break
      }
      continue self.cast.bases[owner]
    }
    for listener in self.listeners[element] {
      calls.push((element, listener))
    }
  }
  for call in calls.filter(call => call.1.event == event) {
    let (element, listener) = call
    if !self.args[args].handled || listener.handled_events_too {
      (listener.run)(element, args)
    }
  }
  self.args[args].source = self.args[args].original_source
}

///|
/// `event E, handled B, source/original source`.
fn args_text(
  event : Int32,
  handled : Bool,
  source : Int32?,
  original_source : Int32?,
) -> String {
  let name = (source : Int32?) => {
    match source {
      Some(element) => "\{element}"
      None => "-"
    }
  }
  "event \{event}, handled \{handled}, \{name(source)}/\{name(original_source)}"
}

///|
impl World for Model with fn text(self, args) {
  let { event, handled, source, original_source, } = self.args[args]
  args_text(event, handled, source, original_source)
}

///|
/// The same with the types, elements and events of this module. The data of arguments is their number.
priv struct Real {
  registry : @dependency.PropertyRegistry
  owners : Array[@dependency.OwnerType]
  elements : Array[@dependency.DependencyObject]
  events : Array[@events.RoutedEvent[Int32]]
  tokens : Array[Array[@dependency.HandlerToken]]
  args : Array[@events.RoutedEventArgs[Int32]]
}

///|
fn Real::new(cast : Cast) -> Real raise {
  let registry = @dependency.PropertyRegistry::new()
  let owners : Array[@dependency.OwnerType] = []
  for i, base in cast.bases {
    owners.push(
      if i == 0 {
        @dependency.register_owner_type("T0", element=true, registry~)
      } else {
        @dependency.register_owner_type("T\{i}", base=owners[base], registry~)
      },
    )
  }
  {
    registry,
    owners,
    elements: cast.types.map(type_ => {
      @dependency.DependencyObject::new(owners[type_], registry~)
    }),
    events: cast.strategies.mapi((i, strategy) => {
      @events.register_routed_event(
        "E\{i}",
        strategy,
        owners[i % owners.length()],
        @dependency.int_key,
        registry~,
      )
    }),
    tokens: cast.types.map(_ => []),
    args: [],
  }
}

///|
fn Real::index(self : Real, element : @dependency.DependencyObject) -> Int32 {
  self.elements.search(element).unwrap()
}

///|
impl World for Real with fn add(self, element, listener) {
  let { event, handled_events_too, run, } = listener
  let event = self.events[event]
  let element_object = self.elements[element]
  // Both kinds of handlers are in one list.
  let token = if self.tokens[element].length() % 2 == 0 {
    @events.add_handler(
      element_object,
      event,
      (sender, args) => run(self.index(sender), args.data),
      handled_events_too~,
    )
  } else {
    @events.add_routing_handler(
      element_object,
      event.info(),
      (sender, args) => {
        guard self.args.search_by(other => physical_equal(other.routing(), args))
          is Some(args) else {
          fail("unknown arguments")
        }
        run(self.index(sender), args)
      },
      handled_events_too~,
    )
  }
  self.tokens[element].push(token)
}

///|
impl World for Real with fn remove(self, element, index) {
  if index < self.tokens[element].length() {
    let token = self.tokens[element].remove(index)
    assert_true(@events.remove_handler(self.elements[element], token))
  }
}

///|
impl World for Real with fn register(self, owner, listener) {
  let { event, handled_events_too, run, } = listener
  @events.register_class_handler(
    self.owners[owner],
    self.events[event],
    (sender, args) => run(self.index(sender), args.data),
    handled_events_too~,
    registry=self.registry,
  )
}

///|
impl World for Real with fn move_to(self, element, parent) {
  let element = self.elements[element]
  if element.logical_parent() is Some(parent) {
    parent.remove_logical_child(element)
  }
  guard parent is Some(parent) else { return }
  let parent = self.elements[parent]
  for next = Some(parent); next is Some(other); next = other.logical_parent() {
    if other == element {
      return
    }
  }
  parent.add_logical_child(element)
}

///|
impl World for Real with fn new_args(self, event, source) {
  let args = self.args.length()
  let source = source.map(element => {
    @events.EventSource::Object(self.elements[element])
  })
  self.args.push(
    @events.RoutedEventArgs::new(args, event=self.events[event], source?),
  )
  args
}

///|
impl World for Real with fn set_handled(self, args, handled) {
  self.args[args].set_handled(handled)
}

///|
impl World for Real with fn set_source(self, args, source) {
  self.args[args].set_source(
    source.map(element => Object(self.elements[element])),
  )
}

///|
impl World for Real with fn set_event(self, args, event) {
  self.args[args].set_event(self.events[event])
}

///|
impl World for Real with fn raise_on(self, element, args) {
  @events.raise_event(self.elements[element], self.args[args])
}

///|
impl World for Real with fn text(self, args) {
  let args = self.args[args]
  let element = (source : @events.EventSource?) => {
    match source {
      Some(Object(object)) => Some(self.index(object))
      Some(Value(_)) => abort("a value as source")
      None => None
    }
  }
  let event = self.events
    .search_by(event => Some(event.info()) == args.event())
    .unwrap()
  args_text(
    event,
    args.handled(),
    element(args.source()),
    element(args.original_source()),
  )
}

///|
/// The random parts of a case.
priv struct Dice {
  state : Ref[UInt32]
  types : Int32
  elements : Int32
  events : Int32
  behaviors : Int32
}

///|
fn Dice::roll(self : Dice, limit : Int32) -> Int32 {
  random(self.state, limit)
}

///|
fn Dice::optional_element(self : Dice) -> Int32? {
  let element = self.roll(self.elements + 1)
  if element == self.elements {
    None
  } else {
    Some(element)
  }
}

///|
fn Dice::order(self : Dice) -> Order {
  let event = self.roll(self.events)
  let handled_events_too = self.roll(3) == 0
  let behavior = self.roll(self.behaviors)
  { event, handled_events_too, behavior, }
}

///|
fn Dice::action(self : Dice) -> Action {
  match self.roll(13) {
    0 | 1 => SetHandled(true)
    2 => SetHandled(false)
    3 | 4 => SetSource(self.optional_element())
    5 => SetEvent(self.roll(self.events))
    6 => {
      let element = self.roll(self.elements)
      Add(element, self.order())
    }
    7 => {
      let element = self.roll(self.elements)
      Remove(element, self.roll(3))
    }
    8 => {
      let owner = self.roll(self.types)
      Register(owner, self.order())
    }
    9 => {
      let element = self.roll(self.elements)
      Move(element, self.optional_element())
    }
    10 | 11 => {
      let element = self.roll(self.elements)
      RaiseAgain(element, self.roll(2) == 0)
    }
    _ => Fail
  }
}

///|
fn Dice::cast(self : Dice) -> Cast {
  let bases = Array::makei(self.types, i => {
    if i == 0 {
      0
    } else {
      self.roll(i)
    }
  })
  let types = Array::makei(self.elements, _ => self.roll(self.types))
  let strategies : Array[@events.RoutingStrategy] = Array::makei(self.events, _ => {
    match self.roll(5) {
      0 | 1 => Bubble
      2 | 3 => Tunnel
      _ => Direct
    }
  })
  { bases, types, strategies, }
}

///|
/// Half of the handlers only record that they ran.
fn Dice::behaviors(self : Dice) -> Array[Array[Action]] {
  Array::makei(self.behaviors, _ => {
    let count = (self.roll(6) - 2).max(0)
    Array::makei(count, _ => self.action())
  })
}

///|
/// Make a step from outside of a raise: an edit of the handlers or the tree, or a raise.
fn[W : World] Player::step(self : Player[W], dice : Dice) -> Unit raise {
  match dice.roll(12) {
    0 | 1 | 2 | 3 => {
      let element = dice.roll(dice.elements)
      self.world.add(element, self.listener(dice.order()))
    }
    4 => {
      let owner = dice.roll(dice.types)
      self.world.register(owner, self.listener(dice.order()))
    }
    5 => {
      let element = dice.roll(dice.elements)
      self.world.remove(element, dice.roll(3))
    }
    6 => {
      let element = dice.roll(dice.elements)
      self.world.move_to(element, dice.optional_element())
    }
    _ => {
      let element = dice.roll(dice.elements)
      let event = dice.roll(dice.events)
      let source = if dice.roll(3) == 0 {
        dice.optional_element()
      } else {
        None
      }
      let args = self.world.new_args(event, source)
      self.raise_on(element, args)
      if dice.roll(4) == 0 {
        self.raise_on(dice.roll(dice.elements), args)
      }
    }
  }
}

///|
/// The log of a random case in the world that `new_world` makes.
fn[W : World] play(
  seed : UInt32,
  new_world : (Cast) -> W raise,
) -> Array[String] raise {
  let dice = {
    state: Ref(seed),
    types: 5,
    elements: 7,
    events: 3,
    behaviors: 10,
  }
  let cast = dice.cast()
  let player = {
    world: new_world(cast),
    behaviors: dice.behaviors(),
    log: [],
    handlers: 0,
    nested: 0,
    budget: 0,
  }
  for i in 1..<dice.elements {
    player.world.move_to(i, Some(dice.roll(i)))
  }
  for _ in 0..<40 {
    player.step(dice)
  }
  player.log
}

///|
test "random raises run the handlers of WPF" {
  let mut runs = 0
  let mut nested = 0
  for seed in 0U..<300U {
    let expected = play(seed, cast => Model::new(cast))
    let actual = play(seed, cast => Real::new(cast))
    if actual != expected {
      let step = expected
        .mapi((i, line) => actual.get(i) == Some(line))
        .search(false)
        .unwrap_or(expected.length())
      fail(
        "seed \{seed}, after \{expected[:step].iter().join("; ")}: \{@debug.to_string(actual.get(step))} and not \{@debug.to_string(expected.get(step))}",
      )
    }
    runs += expected.iter().filter(line => line.contains(" on ")).count()
    nested += expected.iter().filter(line => line.has_prefix("back")).count()
  }
  assert_true(runs > 5000)
  assert_true(nested > 300)
}
