///|
/// The change source of a plain object, with the number of its subscriptions.
priv struct Signal {
  handlers : Map[Int32, () -> Unit raise]
  mut added : Int32
}

///|
fn Signal::new() -> Signal {
  { handlers: Map([]), added: 0, }
}

///|
fn Signal::subscribe(self : Signal, handler : () -> Unit raise) -> () -> Unit {
  let number = self.added
  self.added += 1
  self.handlers[number] = handler
  () => self.handlers.remove(number)
}

///|
fn Signal::raise_change(self : Signal) -> Unit raise {
  for handler in self.handlers.values().to_array() {
    handler()
  }
}

///|
/// A plain object. A negative `X` cannot be read.
priv struct Point {
  mut x : Int32
  changed : Signal
}

///|
let point_key : @dependency.ValueKey[Point] = @dependency.ValueKey::by_identity(
  "Point",
)

///|
fn Point::new(x : Int32) -> Point {
  { x, changed: Signal::new(), }
}

///|
fn Point::move_to(self : Point, x : Int32) -> Unit raise {
  self.x = x
  self.changed.raise_change()
}

///|
/// A list that can be read, written and observed.
priv struct Row {
  cells : Array[Int32]
  changed : Signal
  /// What was read and written.
  log : Array[String]
}

///|
let row_key : @dependency.ValueKey[Row] = @dependency.ValueKey::by_identity(
  "Row",
)

///|
fn Row::new(cells : Array[Int32]) -> Row {
  { cells, changed: Signal::new(), log: [], }
}

///|
/// A control that is not a dependency object, but has one.
priv struct Button {
  object : @dependency.DependencyObject
  label : String
}

///|
let button_key : @dependency.ValueKey[Button] = @dependency.ValueKey::by_identity(
  "Button",
)

///|
/// An optional value as WPF has null.
let child_key : @dependency.ValueKey[@dependency.DependencyObject?] = @dependency.ValueKey::new(
  "DependencyObject?",
)

///|
/// `border` has the property `Child`, which is null or a `Panel`, with `panel` in it. The panel has the properties `Width`, which is
/// not negative, and `Margin`, and the read-only `ActualWidth`. The other properties of `border` hold plain values.
priv struct Scene {
  ui : Ui
  border : @dependency.DependencyObject
  panel : @dependency.DependencyObject
  child : @dependency.DependencyProperty[@dependency.DependencyObject?]
  width : @dependency.DependencyProperty[Int32]
  margin : @dependency.DependencyProperty[Int32]
  origin : @dependency.DependencyProperty[Point]
  cells : @dependency.DependencyProperty[Row]
  content : @dependency.DependencyProperty[Button]
  point : @path.PathType[Point]
}

///|
fn Scene::new(
  child_metadata? : @dependency.PropertyMetadata[@dependency.DependencyObject?],
) -> Scene raise {
  let ui = Ui::new()
  ui.add("Border", base="UIElement")
  let registry = ui.registry
  let border_type = ui.owner("Border")
  let button = {
    object: @dependency.DependencyObject::new(ui.owner("Button"), registry~),
    label: "OK",
  }
  let child = @dependency.register(
    "Child",
    border_type,
    child_key,
    default_value=None,
    metadata?=child_metadata,
    registry~,
  )
  let width = @dependency.register(
    "Width",
    ui.owner("Panel"),
    @dependency.int_key,
    default_value=0,
    validate=width => width >= 0,
    registry~,
  )
  ignore(
    @dependency.register_read_only(
      "ActualWidth",
      ui.owner("Panel"),
      @dependency.int_key,
      default_value=7,
      registry~,
    ),
  )
  let scene = {
    ui,
    border: @dependency.DependencyObject::new(border_type, registry~),
    panel: @dependency.DependencyObject::new(ui.owner("Panel"), registry~),
    child,
    width,
    margin: ui.int("Margin", "Panel", 0),
    origin: @dependency.register(
      "Origin",
      border_type,
      point_key,
      default_value=Point::new(3),
      registry~,
    ),
    cells: @dependency.register(
      "Cells",
      border_type,
      row_key,
      default_value=Row::new([10, 11, 12]),
      registry~,
    ),
    content: @dependency.register(
      "Content",
      border_type,
      button_key,
      default_value=button,
      registry~,
    ),
    point: @path.register_value_type(point_key, registry~),
  }
  ignore(
    @dependency.register(
      "Caption",
      border_type,
      @dependency.string_key,
      default_value="text",
      registry~,
    ),
  )
  @path.register_optional(child_key, @dependency.object_key, registry~)
  scene.point.add_property(
    "X",
    @dependency.int_key,
    get=point => {
      if point.x < 0 {
        raise Failed("no X")
      }
      point.x
    },
    set=(point, x) => point.move_to(x),
    subscribe=(point, changed) => point.changed.subscribe(changed),
  )
  scene.point.add_property("Fixed", @dependency.int_key, get=point => point.x)
  let row = @path.register_value_type(row_key, registry~)
  row.add_indexer(
    @path.int_parameter,
    @dependency.int_key,
    get=(row, i) => {
      row.log.push("get \{i}")
      guard row.cells.get(i) is Some(cell) else { raise Failed("no cell \{i}") }
      cell
    },
    set=(row, i, cell) => {
      row.log.push("set \{i} \{cell}")
      row.cells[i] = cell
      row.changed.raise_change()
    },
    subscribe=(row, changed) => row.changed.subscribe(changed),
  )
  let button = @path.register_value_type(
    button_key,
    inner=button => Some(@dependency.object_key.wrap(button.object)),
    registry~,
  )
  button.add_property("Label", @dependency.string_key, get=button => {
    button.label
  })
  scene.border.set_value(child, Some(scene.panel))
  scene.panel.set_value(width, 10)
  scene
}

///|
/// Another panel with this width.
fn Scene::new_panel(
  self : Scene,
  width : Int32,
) -> @dependency.DependencyObject raise {
  let panel = @dependency.DependencyObject::new(
    self.ui.owner("Panel"),
    registry=self.ui.registry,
  )
  panel.set_value(self.width, width)
  panel
}

///|
/// Observe `path` from `border`. The log gets what it delivers.
fn Scene::observe(
  self : Scene,
  path : String,
) -> (@path.PathObserver, Array[String]) raise {
  let log = []
  let observer = self.ui
    .parse(path)
    .observe(@dependency.object_key.wrap(self.border), result => {
      log.push(result_text(result))
    })
  (observer, log)
}

///|
/// What `path` gives for `border`.
fn Scene::get(self : Scene, path : String) -> String raise {
  get_text(self.ui.parse(path), self.border)
}

///|
/// The value, or the message of the failure.
fn get_text(
  path : @path.PropertyPath,
  object : @dependency.DependencyObject,
) -> String {
  result_text(path.get(@dependency.object_key.wrap(object)))
}

///|
fn result_text(result : @path.PathResult) -> String {
  match result {
    Value(value) => show(value)
    Failure(failure) => failure.to_string()
  }
}

///|
/// An error of a getter or a callback of a test.
priv suberror Failed {
  Failed(String)
}

///|
/// Whether `f` fails with `Failed(reason)`.
fn[T] fails_with(reason : String, f : () -> T raise) -> Bool raise {
  try f() catch {
    Failed(actual) => actual == reason
    error => raise error
  } noraise {
    _ => false
  }
}

///|
impl Show for Failed with fn output(self, logger) {
  let Failed(reason) = self
  logger.write_string(reason)
}
