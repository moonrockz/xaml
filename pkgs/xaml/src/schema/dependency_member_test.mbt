// Dependency properties as members, when loading.

///|
let nullable_object_key : @dependency.ValueKey[@dependency.DependencyObject?] = @dependency.ValueKey::new(
  "DependencyObject?",
)

///|
/// A list of XAML values that a property has, as the items of an items control.
priv struct ItemList {
  values : Array[@nodes.XamlValue]
}

///|
let item_list_key : @nodes.ObjectKey[ItemList] = @nodes.ObjectKey::new()

///|
let item_list_value_key : @dependency.ValueKey[ItemList] = @dependency.ValueKey::by_identity(
  "ItemList",
)

///|
/// A dictionary that a property has.
priv struct Resources {
  entries : Array[(@nodes.XamlValue, @nodes.XamlValue)]
}

///|
let resources_key : @nodes.ObjectKey[Resources] = @nodes.ObjectKey::new()

///|
let resources_value_key : @dependency.ValueKey[Resources] = @dependency.ValueKey::by_identity(
  "Resources",
)

///|
let item_key : @nodes.ObjectKey[Ref[Unit]] = @nodes.ObjectKey::new()

///|
fn new_item() -> @nodes.XamlValue {
  Object(item_key.wrap(ui_type("Item"), Ref(())))
}

///|
fn[T] state(key : @nodes.ObjectKey[T], target : @nodes.XamlObject) -> T raise {
  guard key.unwrap(target) is Some(found) else {
    raise @schema.ValueError("not the object")
  }
  found
}

///|
fn item_list_definition() -> @schema.XamlTypeDefinition {
  ui_definition("ItemList")
  .object_key(item_list_key)
  .collection((target, item) => state(item_list_key, target).values.push(item))
  .item_enumerator(target => {
    ReadOnlyArray::from_array(state(item_list_key, target).values)
  })
}

///|
fn resources_definition() -> @schema.XamlTypeDefinition {
  ui_definition("Resources")
  .object_key(resources_key)
  .dictionary(
    (target, key, item) => {
      state(resources_key, target).entries.push((key, item))
    },
    key_type=@schema.string_type,
  )
  .entry_enumerator(target => {
    ReadOnlyArray::from_array(state(resources_key, target).entries)
  })
}

///|
fn item_definition() -> @schema.XamlTypeDefinition {
  ui_definition("Item")
  .object_key(item_key)
  .add_constructor([], (_, _) => new_item())
}

///|
/// The type `name` of `urn:ui`, whose objects are dependency objects of `owner`.
fn object_definition(
  name : String,
  owner : @dependency.OwnerType,
  registry : @dependency.PropertyRegistry,
  base? : String,
) -> @schema.XamlTypeDefinition {
  ui_definition(name, base?).dependency_objects(owner, create=() => {
    @dependency.DependencyObject::new(owner, registry~)
  })
}

///|
/// `text` with the namespaces `urn:ui` and that of the language on its first element.
fn ui_document(text : String) -> String {
  let end = text
    .iter()
    .take_while(c => c != ' ' && c != '/' && c != '>')
    .count()
  "\{text[:end].to_owned()} xmlns=\"urn:ui\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\"\{text[end:].to_owned()}"
}

///|
/// The dependency object of the root of `text`.
fn loaded(
  text : String,
  context : @schema.SchemaContext,
  settings? : @xaml.LoadSettings,
) -> @dependency.DependencyObject raise {
  guard @schema.as_dependency_object(
      @xaml.parse(ui_document(text), context, settings?).root,
    )
    is Some(object) else {
    fail("no dependency object")
  }
  object
}

///|
/// The message of the error of loading `text`, and the part of the text that it covers.
fn load_error(
  text : String,
  context : @schema.SchemaContext,
  settings? : @xaml.LoadSettings,
) -> (String, String) raise {
  let text = ui_document(text)
  let error : @nodes.XamlWriteError = try
    @xaml.parse(text, context, settings?)
  catch {
    error => error
  } noraise {
    _ => fail("no error")
  }
  let (message, span) = match error {
    InvalidNode(message~, span=Some(span), ..) => (message, span)
    UnbalancedStream(span=Some(span), ..) => (error.message(), span)
    _ => fail("no place: \{error.message()}")
  }
  (message, text[span.start.offset:span.end.offset].to_owned())
}

///|
/// A registry with the types and properties that most tests use.
priv struct Ui {
  registry : @dependency.PropertyRegistry
  element : @dependency.OwnerType
  button : @dependency.OwnerType
  grid : @dependency.OwnerType
  width : @dependency.DependencyProperty[Double]
  row : @dependency.DependencyProperty[Int32]
}

///|
fn Ui::new() -> Ui raise {
  let registry = @dependency.PropertyRegistry::new()
  let element = @dependency.register_owner_type(
    "Element",
    element=true,
    registry~,
  )
  let button = @dependency.register_owner_type(
    "Button",
    base=element,
    registry~,
  )
  let grid = @dependency.register_owner_type("Grid", base=element, registry~)
  {
    registry,
    element,
    button,
    grid,
    width: @dependency.register(
      "Width",
      element,
      @dependency.double_key,
      default_value=0,
      registry~,
    ),
    row: @dependency.register_attached(
      "Row",
      grid,
      @dependency.int_key,
      default_value=0,
      registry~,
    ),
  }
}

///|
/// `Button` with `Width`.
fn Ui::button_definition(self : Ui) -> @schema.XamlTypeDefinition {
  object_definition("Button", self.button, self.registry).add_dependency_member(
    "Width",
    self.width,
    @schema.double_conversion,
  )
}

///|
/// `Grid` with the attached member `Row` and children.
fn Ui::grid_definition(self : Ui) -> @schema.XamlTypeDefinition {
  panel_definition("Grid", self.grid, self.registry).add_attached_dependency_member(
    "Row",
    self.row,
    @schema.int_conversion,
  )
}

///|
priv struct Panel {
  children : @dependency.ElementCollection
}

///|
let panel_key : @dependency.ValueKey[Panel] = @dependency.ValueKey::by_identity(
  "Panel",
)

///|
/// The children of a panel of `panel_definition`.
fn children_of(
  object : @dependency.DependencyObject,
) -> @dependency.ElementCollection raise {
  guard object.host() is Some(host) && panel_key.unwrap(host) is Some(panel) else {
    fail("no panel")
  }
  panel.children
}

///|
/// A panel type whose content is an `ElementCollection`.
fn panel_definition(
  name : String,
  owner : @dependency.OwnerType,
  registry : @dependency.PropertyRegistry,
) -> @schema.XamlTypeDefinition {
  ui_definition(name)
  .dependency_objects(owner, create=() => {
    let object = @dependency.DependencyObject::new(owner, registry~)
    let children = @dependency.ElementCollection::new(object)
    object.set_host(panel_key.wrap({ children, }))
    object
  })
  .add_member(
    "Children",
    value_type=@schema.element_collection_type,
    visibility=Content,
    getter=handle => {
      guard @schema.as_dependency_object(Object(handle)) is Some(object) else {
        fail("no panel")
      }
      @schema.element_collection_value(children_of(object))
    },
  )
  .content_property("Children")
}

///|
test "a dependency property as a member" {
  let ui = Ui::new()
  let holder_owner = @dependency.register_owner_type(
    "Holder",
    base=ui.element,
    registry=ui.registry,
  )
  let new_holder = () => {
    let object = @dependency.DependencyObject::new(
      holder_owner,
      registry=ui.registry,
    )
    { object: Some(object), }
  }
  let context = context_of([
    ui.button_definition(),
    ui_definition("Holder")
    .object_key(holder_key)
    .dependency_owner(holder_owner, object=held)
    .add_dependency_member("Width", ui.width, @schema.double_conversion),
    ui_definition("Special", base="Holder")
    .object_key(derived_key)
    .base_view(derived_key, holder_key, special => special.holder)
    .add_constructor([], (_, _) => {
      Object(derived_key.wrap(ui_type("Special"), { holder: new_holder(), }))
    }),
  ])
  let button = loaded("<Button Width='10'/>", context)
  assert_eq(button.read_local_value(ui.width), Some(10))
  guard type_in(context, "Button").find_member("Width") is Some(width) else {
    fail("no Width")
  }
  assert_eq(width.dependency_property, Some(ui.width.info()))
  // `Special` inherits the member and has a key of its own.
  let special = parsed("<Special xmlns='urn:ui' Width='20'/>", context)
  guard derived_key.unwrap(special)
    is Some({ holder: { object: Some(object), }, }) else {
    fail("no Special")
  }
  assert_eq(object.read_local_value(ui.width), Some(20))
}

///|
test "members that no object or owner type fits" {
  let ui = Ui::new()
  let other = @dependency.PropertyRegistry::new()
  let other_owner = @dependency.register_owner_type("Other", registry=other)
  let other_width = @dependency.register(
    "Width",
    other_owner,
    @dependency.double_key,
    default_value=0,
    registry=other,
  )
  let messages = conflicts_of([
    ui_definition("Probe").add_dependency_member(
      "Width",
      ui.width,
      @schema.double_conversion,
    ),
    object_definition("Button", ui.button, ui.registry).add_dependency_member(
      "Width", other_width, @schema.double_conversion,
    ),
    ui_definition("Grid")
    .dependency_owner(ui.grid)
    .add_attached_dependency_member(
      "Size", other_width, @schema.double_conversion,
    ),
    // It has the owner type of `Grid` only from its base type.
    ui_definition("TextOptions", base="Grid").add_attached_dependency_member(
      "Row",
      ui.row,
      @schema.int_conversion,
    ),
  ])
  let shown = messages.map(message => {
    message
    .replace(old=ui.registry.id().to_string(), new="REGISTRY")
    .replace(old=other.id().to_string(), new="OTHER")
  })
  debug_inspect(
    shown,
    content=(
      #|[
      #|  "member Width of type {urn:ui}Probe is a dependency property, and objects of the type have no dependency object",
      #|  "member Width of type {urn:ui}Button is a dependency property of OTHER, and the owner type of the type is in REGISTRY",
      #|  "member Size of type {urn:ui}Grid is a dependency property of OTHER, and the owner type of the type is in REGISTRY",
      #|  "attached member TextOptions.Row of type {urn:ui}TextOptions is a dependency property, and the type names no dependency owner type",
      #|]
    ),
  )
}

///|
test "a link that gives no dependency object" {
  let ui = Ui::new()
  let context = context_of([
    ui_definition("Button")
    .object_key(holder_key)
    .dependency_owner(ui.button, object=held)
    .add_constructor([], (_, _) => {
      Object(holder_key.wrap(ui_type("Button"), { object: None, }))
    })
    .add_dependency_member("Width", ui.width, @schema.double_conversion),
  ])
  debug_inspect(
    load_error("<Button Width='10'/>", context),
    content=(
      #|(
      #|  "cannot set {urn:ui}Button.Width of {urn:ui}Button to Double(10): this object of {urn:ui}Button has no dependency object",
      #|  "10",
      #|)
    ),
  )
}

///|
test "attached dependency properties" {
  let ui = Ui::new()
  let registry = ui.registry
  let text_options = @dependency.register_owner_type("TextOptions", registry~)
  let mode = @dependency.register_attached(
    "TextFormattingMode",
    text_options,
    @schema.xaml_value_key,
    default_value=Null,
    registry~,
  )
  let plain_owner = @dependency.register_owner_type("Plain", registry~)
  let context = context_of([
    ui.button_definition(),
    ui.grid_definition(),
    ui_definition("TextFormattingMode").enumeration(Int32, [
      ("Ideal", 0L),
      ("Display", 1L),
    ]),
    ui_definition("TextOptions")
    .dependency_owner(text_options)
    .add_attached_dependency_member(
      "TextFormattingMode",
      mode,
      @schema.PropertyConversion::value(ui_type("TextFormattingMode")),
    ),
    object_definition("Plain", plain_owner, registry),
    ui_definition("Holder")
    .object_key(holder_key)
    .dependency_owner(ui.button, object=held),
    ui_definition("Special", base="Holder")
    .object_key(derived_key)
    .base_view(derived_key, holder_key, special => special.holder)
    .add_constructor([], (_, _) => {
      let object = @dependency.DependencyObject::new(ui.button, registry~)
      Object(
        derived_key.wrap(ui_type("Special"), {
          holder: { object: Some(object), },
        }),
      )
    }),
  ])
  let grid = loaded("<Grid><Button Grid.Row='1'/></Grid>", context)
  assert_eq(children_of(grid).get(0).unwrap().read_local_value(ui.row), Some(1))
  let button = loaded(
    "<Button TextOptions.TextFormattingMode='Display'/>", context,
  )
  guard @schema.as_enum_value(button.get_value(mode)) is Some(value) else {
    fail("no enumeration value")
  }
  assert_eq(value.bits, 1UL)
  // A type that has nothing to do with `Grid` or with elements.
  assert_eq(
    loaded("<Plain Grid.Row='1'/>", context).read_local_value(ui.row),
    Some(1),
  )
  let special = parsed("<Special xmlns='urn:ui' Grid.Row='2'/>", context)
  guard type_in(context, "Special").dependency_object(special) is Some(object) else {
    fail("no dependency object")
  }
  assert_eq(object.read_local_value(ui.row), Some(2))
}

///|
test "receivers that an attached dependency property does not take" {
  let ui = Ui::new()
  let other = @dependency.PropertyRegistry::new()
  let other_grid = @dependency.register_owner_type("OtherGrid", registry=other)
  let other_row = @dependency.register_attached(
    "Row",
    other_grid,
    @dependency.int_key,
    default_value=0,
    registry=other,
  )
  let context = context_of([
    ui.button_definition(),
    ui.grid_definition(),
    ui_definition("Label")
    .object_key(item_key)
    .add_constructor([], (_, _) => {
      Object(item_key.wrap(ui_type("Label"), Ref(())))
    }),
    ui_definition("OtherGrid")
    .dependency_owner(other_grid)
    .add_attached_dependency_member("Row", other_row, @schema.int_conversion),
  ])
  debug_inspect(
    load_error("<Grid><Label Grid.Row='1'/></Grid>", context),
    content=(
      #|(
      #|  "cannot set {urn:ui}Grid.Row of {urn:ui}Label to Int(1): objects of {urn:ui}Label have no dependency object",
      #|  "1",
      #|)
    ),
  )
  debug_inspect(
    load_error("<Grid><Button OtherGrid.Row='1'/></Grid>", context),
    content=(
      #|(
      #|  "cannot set {urn:ui}OtherGrid.Row of {urn:ui}Button to Int(1): `OtherGrid.Row` belongs to another registry than the `Button` object",
      #|  "1",
      #|)
    ),
  )
}

///|
test "values that a dependency property does not take" {
  let ui = Ui::new()
  let registry = ui.registry
  let panel = @dependency.register_owner_type("Panel", registry~)
  let opacity = @dependency.register(
    "Opacity",
    panel,
    @dependency.double_key,
    default_value=1,
    validate=value => value >= 0 && value <= 1,
    registry~,
  )
  let level = @dependency.register(
    "Level",
    panel,
    @dependency.byte_key,
    default_value=0,
    registry~,
  )
  let context = context_of([
    object_definition("Panel", panel, registry)
    .add_dependency_member("Opacity", opacity, @schema.double_conversion)
    .add_dependency_member(
      "Level",
      level,
      @schema.PropertyConversion::new(
        @schema.int32_type,
        value => {
          guard value is Int(n) && n is (0..<=255) else {
            raise @schema.ValueError("a level is from 0 to 255")
          }
          n.to_byte()
        },
        level => Int(level.to_int()),
      ),
    ),
  ])
  debug_inspect(
    load_error("<Panel Opacity='2'/>", context),
    content=(
      #|(
      #|  "cannot set {urn:ui}Panel.Opacity of {urn:ui}Panel to Double(2): 2 is not a valid value of `Panel.Opacity`",
      #|  "2",
      #|)
    ),
  )
  debug_inspect(
    load_error("<Panel Level='300'/>", context),
    content=(
      #|(
      #|  "cannot set {urn:ui}Panel.Level of {urn:ui}Panel to Int(300): a level is from 0 to 255",
      #|  "300",
      #|)
    ),
  )
  assert_eq(
    loaded("<Panel Level='30'/>", context).read_local_value(level),
    Some(b'\x1E'),
  )
}

///|
/// A `Panel` with the read-only properties `ActualWidth`, `Items` and `Resources`. Its constructor sets `Items` to the list that
/// `items` gives and `Resources` to an empty dictionary. `coerce` gives the effective list.
priv struct ReadOnlyPanel {
  actual_width : @dependency.DependencyPropertyKey[Double]
  items : @dependency.DependencyPropertyKey[ItemList]
  resources : @dependency.DependencyPropertyKey[Resources]
  context : @schema.SchemaContext
}

///|
fn ReadOnlyPanel::new(
  items : () -> ItemList?,
  coerce? : (@dependency.DependencyObject, ItemList) -> ItemList raise,
  default_items~ : ItemList = { values: [], },
) -> ReadOnlyPanel raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Panel", registry~)
  let actual_width = @dependency.register_read_only(
    "ActualWidth",
    owner,
    @dependency.double_key,
    default_value=0,
    registry~,
  )
  let items_property = @dependency.register_read_only(
    "Items",
    owner,
    item_list_value_key,
    default_value=default_items,
    registry~,
    metadata=@dependency.PropertyMetadata::new(coerce?),
  )
  let resources = @dependency.register_read_only(
    "Resources",
    owner,
    resources_value_key,
    default_value={ entries: [], },
    registry~,
  )
  let context = context_of([
    item_definition(),
    item_list_definition(),
    resources_definition(),
    ui_definition("Panel")
    .dependency_objects(owner, create=() => {
      let object = @dependency.DependencyObject::new(owner, registry~)
      if items() is Some(list) {
        object.set_with_key(items_property, list)
      }
      object.set_with_key(resources, { entries: [], })
      object
    })
    .add_dependency_member(
      "ActualWidth",
      actual_width.property(),
      @schema.double_conversion,
    )
    .add_dependency_member(
      "Items",
      items_property.property(),
      @schema.PropertyConversion::object(ui_type("ItemList"), item_list_key),
    )
    .add_dependency_member(
      "Resources",
      resources.property(),
      @schema.PropertyConversion::object(ui_type("Resources"), resources_key),
    ),
  ])
  { actual_width, items: items_property, resources, context, }
}

///|
test "read-only dependency properties" {
  let panel = ReadOnlyPanel::new(() => Some({ values: [new_item()], }))
  debug_inspect(
    load_error("<Panel ActualWidth='5'/>", panel.context),
    content=(
      #|(
      #|  "{urn:ui}Panel.ActualWidth of {urn:ui}Panel has no setter",
      #|  "ActualWidth='5'",
      #|)
    ),
  )
  debug_inspect(
    load_error("<Panel Items='{x:Null}'/>", panel.context),
    content=(
      #|(
      #|  "{urn:ui}Panel.Items of {urn:ui}Panel has no setter",
      #|  "Items='{x:Null}'",
      #|)
    ),
  )
  let empty = loaded("<Panel/>", panel.context)
  empty.set_with_key(panel.actual_width, 5)
  guard type_in(panel.context, "Panel").find_member("ActualWidth")
    is Some(actual_width) &&
    actual_width.getter() is Some(get) else {
    fail("no getter")
  }
  assert_eq(get(panel.context.xaml_object(empty)), Double(5))
  let object = loaded(
    "<Panel><Panel.Items><Item/></Panel.Items><Panel.Resources><Item x:Key='a'/></Panel.Resources></Panel>",
    panel.context,
  )
  let items = object.get_value(panel.items.property())
  assert_eq(items.values.length(), 2)
  assert_true(
    object.read_local_value(panel.items.property()) is Some(own) &&
    physical_equal(own, items),
  )
  guard object.get_value(panel.resources.property()).entries
    is [(key, Object(item))] else {
    fail("no entry")
  }
  assert_eq(key, String("a"))
  assert_eq(item.type_name(), ui_type("Item"))
}

///|
test "items of a coerced collection" {
  let a = new_item()
  let b = new_item()
  let effective : ItemList = { values: [b], }
  let coerce : (@dependency.DependencyObject, ItemList) -> ItemList raise = (
    _,
    _,
  ) => effective
  let panel = ReadOnlyPanel::new(() => Some({ values: [a], }), coerce~)
  let object = loaded(
    "<Panel><Panel.Items><Item/></Panel.Items></Panel>",
    panel.context,
  )
  assert_true(
    physical_equal(object.get_value(panel.items.property()), effective),
  )
  guard effective.values is [first, second] else { fail("no second item") }
  assert_eq(first, b)
  assert_true(second != a && second != b)
  guard object.read_local_value(panel.items.property()) is Some(own) else {
    fail("no local value")
  }
  assert_eq(own.values, [a])
}

///|
/// A type `Probe` with the one member `Value`, of a dependency property with `conversion`.
fn[T] value_context(
  key : @dependency.ValueKey[T],
  default_value : T,
  conversion : @schema.PropertyConversion[T],
) -> (@dependency.DependencyProperty[T], @schema.SchemaContext) raise {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("Probe", registry~)
  let property = @dependency.register(
    "Value",
    owner,
    key,
    default_value~,
    registry~,
  )
  let context = context_of([
    object_definition("Probe", owner, registry).add_dependency_member(
      "Value", property, conversion,
    ),
  ])
  (property, context)
}

///|
/// Check that `conversion` converts `xaml` to `value` and back and not `wrong`, and that the attribute value `text` gives `value` and
/// is written for it.
fn[T : Eq + Debug] check_conversion(
  key : @dependency.ValueKey[T],
  default_value : T,
  conversion : @schema.PropertyConversion[T],
  value : T,
  xaml : @nodes.XamlValue,
  text : String,
  wrong : @nodes.XamlValue,
) -> Unit raise {
  let (property, context) = value_context(key, default_value, conversion)
  guard type_in(context, "Probe").find_member("Value") is Some(found) &&
    found.setter() is Some(set) &&
    found.getter() is Some(get) else {
    fail("no setter or getter")
  }
  assert_eq(found.value_type, Some(conversion.value_type))
  let handle = parsed(ui_document("<Probe/>"), context)
  set(handle, xaml)
  assert_eq(get(handle), xaml)
  guard @schema.as_dependency_object(Object(handle)) is Some(object) else {
    fail("no dependency object")
  }
  assert_eq(object.read_local_value(property), Some(value))
  let message = try set(handle, wrong) catch {
    @schema.ValueError(message) => message
    error => raise error
  } noraise {
    _ => fail("\{conversion.value_type} took a wrong value")
  }
  assert_true(message.contains("\{conversion.value_type} does not take"))
  assert_eq(object.read_local_value(property), Some(value))
  let object = loaded("<Probe Value='\{text}'/>", context)
  assert_eq(object.read_local_value(property), Some(value))
  assert_eq(saved(object, context), "<Probe Value=\"\{text}\"/>")
  assert_eq(
    loaded_again(object, context).read_local_value(property),
    Some(value),
  )
}

///|
test "conversions of the types of the language" {
  check_conversion(
    @dependency.bool_key,
    false,
    @schema.bool_conversion,
    true,
    Bool(true),
    "True",
    Int(1),
  )
  check_conversion(
    @dependency.byte_key,
    0,
    @schema.byte_conversion,
    7,
    Byte(7),
    "7",
    Int(7),
  )
  check_conversion(
    @dependency.int16_key,
    0,
    @schema.int16_conversion,
    -7,
    Int16(-7),
    "-7",
    Int(7),
  )
  check_conversion(
    @dependency.int_key,
    0,
    @schema.int_conversion,
    42,
    Int(42),
    "42",
    String("42"),
  )
  check_conversion(
    @dependency.int64_key,
    0L,
    @schema.int64_conversion,
    5000000000L,
    Int64(5000000000L),
    "5000000000",
    Int(5),
  )
  check_conversion(
    @dependency.float_key,
    0,
    @schema.float_conversion,
    1.5,
    Single(1.5),
    "1.5",
    Double(1.5),
  )
  check_conversion(
    @dependency.double_key,
    0,
    @schema.double_conversion,
    2.5,
    Double(2.5),
    "2.5",
    Int(2),
  )
  check_conversion(
    @dependency.char_key,
    'a',
    @schema.char_conversion,
    'é',
    Char(0xE9),
    "é",
    Char(0xD83D),
  )
  check_conversion(
    @dependency.string_key,
    "",
    @schema.string_conversion,
    "text",
    String("text"),
    "text",
    Null,
  )
  check_conversion(
    @schema.decimal_value_key,
    @schema.XamlDecimal::new(0N, 0),
    @schema.decimal_conversion,
    @schema.XamlDecimal::new(150N, 2),
    @schema.decimal_value(@schema.XamlDecimal::new(150N, 2)),
    "1.50",
    Int(1),
  )
  check_conversion(
    @schema.time_span_value_key,
    @schema.XamlTimeSpan::new(0),
    @schema.time_span_conversion,
    @schema.XamlTimeSpan::new(900000000L),
    @schema.time_span_value(@schema.XamlTimeSpan::new(900000000L)),
    "00:01:30",
    Int(1),
  )
  let uri = @schema.XamlUri::parse("http://example.com/a")
  check_conversion(
    @schema.uri_value_key,
    @schema.XamlUri::parse("a"),
    @schema.uri_conversion,
    uri,
    @schema.uri_value(uri),
    "http://example.com/a",
    String("a"),
  )
}

///|
test "characters that are no x:Char or no Char" {
  let (property, context) = value_context(
    @dependency.char_key, 'a', @schema.char_conversion,
  )
  debug_inspect(
    load_error("<Probe Value='\u{1F600}'/>", context),
    content=(
      #|(
      #|  "cannot convert \"😀\" for the member Value of {urn:ui}Probe: \"😀\" is not a valid x:Char: it must be exactly one UTF-16 code unit",
      #|  "😀",
      #|)
    ),
  )
  let handle = parsed(ui_document("<Probe/>"), context)
  guard type_in(context, "Probe").find_member("Value") is Some(found) &&
    found.getter() is Some(get) &&
    @schema.as_dependency_object(Object(handle)) is Some(object) else {
    fail("no getter")
  }
  object.set_value(property, '\u{1F600}')
  let message = try get(handle) catch {
    @schema.ValueError(message) => message
    error => raise error
  } noraise {
    _ => fail("no error")
  }
  inspect(
    message,
    content=(
      #|{http://schemas.microsoft.com/winfx/2006/xaml}Char does not take "😀"
    ),
  )
}

///|
test "null as a value" {
  let key : @dependency.ValueKey[Int32?] = @dependency.ValueKey::new("Int?")
  let (property, context) = value_context(
    key,
    Some(1),
    @schema.int_conversion.optional(),
  )
  assert_eq(
    loaded("<Probe Value='{x:Null}'/>", context).read_local_value(property),
    Some(None),
  )
  assert_eq(
    loaded("<Probe Value='2'/>", context).read_local_value(property),
    Some(Some(2)),
  )
}

///|
/// A markup extension `{Number}` that gives 10.
fn number_definition() -> @schema.XamlTypeDefinition {
  ui_definition("Number")
  .object_key(item_key)
  .add_constructor([], (_, _) => {
    Object(item_key.wrap(ui_type("Number"), Ref(())))
  })
  .markup_extension((_, _) => Double(10))
}

///|
test "values of extensions and of forward references" {
  let ui = Ui::new()
  let target = @dependency.register(
    "Target",
    ui.button,
    nullable_object_key,
    default_value=None,
    registry=ui.registry,
  )
  let tag = @dependency.register(
    "Tag",
    ui.button,
    @schema.xaml_value_key,
    default_value=Null,
    registry=ui.registry,
  )
  let context = context_of([
    number_definition(),
    ui.grid_definition(),
    ui
    .button_definition()
    .add_dependency_member(
      "Target",
      target,
      @schema.PropertyConversion::dependency_object(ui_type("Button")).optional(),
    )
    .add_dependency_member(
      "Tag",
      tag,
      @schema.PropertyConversion::value(@schema.object_type),
    ),
  ])
  let grid = loaded(
    "<Grid><Button Width='{Number}' Target='{x:Reference b}' Tag='{x:Reference b}'/><Button x:Name='b' Target='{x:Null}'/></Grid>",
    context,
  )
  let children = children_of(grid)
  guard (children.get(0), children.get(1)) is (Some(first), Some(second)) else {
    fail("no children")
  }
  assert_eq(first.read_local_value(ui.width), Some(10))
  assert_eq(first.read_local_value(target), Some(Some(second)))
  assert_eq(
    first.read_local_value(tag),
    Some(Object(context.xaml_object(second))),
  )
  assert_eq(second.read_local_value(target), Some(None))
}

///|
test "values for an object that exists" {
  let ui = Ui::new()
  let context = context_of([ui.button_definition()])
  let button = @dependency.DependencyObject::new(
    ui.button,
    registry=ui.registry,
  )
  button.set_value(ui.width, 1)
  let result = @xaml.parse(
    "<Button xmlns='urn:ui' Width='0.5'/>",
    context,
    settings=@xaml.LoadSettings::new(root_object=context.xaml_object(button)),
  )
  assert_eq(@schema.as_dependency_object(result.root), Some(button))
  assert_eq(button.read_local_value(ui.width), Some(0.5))
}

///|
test "children before and after the members of their parent" {
  let ui = Ui::new()
  let registry = ui.registry
  let font_size = @dependency.register_attached(
    "FontSize",
    ui.element,
    @dependency.double_key,
    default_value=12,
    registry~,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
  )
  let log : Array[String] = []
  let height = @dependency.register(
    "Height",
    ui.button,
    @dependency.double_key,
    default_value=0,
    registry~,
    metadata=@dependency.PropertyMetadata::new(changed=(object, _, _, _) => {
      let place = if object.logical_parent() is Some(_) {
        "in its parent"
      } else {
        "alone"
      }
      log.push("Height \{place}")
    }),
  )
  let load_both = (usable : Bool) => {
    log.clear()
    let context = context_of([
      ui
      .grid_definition()
      .add_dependency_member("FontSize", font_size, @schema.double_conversion),
      ui
      .button_definition()
      .add_dependency_member("Height", height, @schema.double_conversion)
      .usable_during_initialization(usable)
      .initialization(begin=_ => log.push("begin"), end=handle => {
        guard @schema.as_dependency_object(Object(handle)) is Some(object) else {
          fail("no dependency object")
        }
        log.push("end with \{object.get_value(font_size)}")
      }),
    ])
    for
      text in [
        "<Grid FontSize='20'><Button Height='1'/></Grid>", "<Grid><Button Height='1'/><Grid.FontSize>20</Grid.FontSize></Grid>",
      ] {
      let grid = loaded(text, context)
      guard children_of(grid).get(0) is Some(button) else { fail("no child") }
      assert_eq(button.logical_parent(), Some(grid))
      assert_eq(button.get_value(font_size), 20)
      assert_eq(button.read_local_value(font_size), None)
    }
  }
  load_both(false)
  debug_inspect(
    log,
    content=(
      #|[
      #|  "begin",
      #|  "Height alone",
      #|  "end with 20",
      #|  "begin",
      #|  "Height alone",
      #|  "end with 12",
      #|]
    ),
  )
  load_both(true)
  debug_inspect(
    log,
    content=(
      #|[
      #|  "begin",
      #|  "Height in its parent",
      #|  "end with 20",
      #|  "begin",
      #|  "Height in its parent",
      #|  "end with 12",
      #|]
    ),
  )
}

///|
test "logical content" {
  let ui = Ui::new()
  let card = @dependency.register_owner_type(
    "Card",
    base=ui.element,
    registry=ui.registry,
  )
  let content = @dependency.register(
    "Content",
    card,
    nullable_object_key,
    default_value=None,
    registry=ui.registry,
    metadata=@dependency.PropertyMetadata::new(logical_content=value => value),
  )
  let context = context_of([
    ui.grid_definition(),
    ui.button_definition(),
    object_definition("Card", card, ui.registry)
    .add_dependency_member(
      "Content",
      content,
      @schema.PropertyConversion::dependency_object(@schema.object_type).optional(),
    )
    .content_property("Content"),
  ])
  let first = @xaml.parse(
      ui_document("<Card><Button Width='3'/></Card>"),
      context,
    ).root
  let text = @xaml.save(first, context)
  let second = @xaml.parse(text, context).root
  for root in [first, second] {
    guard @schema.as_dependency_object(root) is Some(card) &&
      card.logical_children() is [button] else {
      fail("not one child")
    }
    assert_eq(button.owner_type(), ui.button)
    assert_eq(button.read_local_value(ui.width), Some(3))
    assert_eq(card.get_value(content), Some(button))
  }
  // Elements that code made.
  let grid = loaded("<Grid/>", context)
  let new_card = @dependency.DependencyObject::new(card, registry=ui.registry)
  let button = @dependency.DependencyObject::new(
    ui.button,
    registry=ui.registry,
  )
  button.set_value(ui.width, 4)
  new_card.set_value(content, Some(button))
  children_of(grid).add(new_card)
  let text = @xaml.save(Object(context.xaml_object(grid)), context)
  guard @schema.as_dependency_object(@xaml.parse(text, context).root)
    is Some(parsed) &&
    parsed.logical_children() is [parsed_card] &&
    parsed_card.logical_children() is [parsed_button] else {
    fail("no tree")
  }
  assert_eq(parsed_card.owner_type(), card)
  assert_eq(parsed_button.owner_type(), ui.button)
  assert_eq(parsed_button.read_local_value(ui.width), Some(4))
}

///|
test "objects that an element collection does not take" {
  let ui = Ui::new()
  let context = context_of([
    ui.grid_definition(),
    item_definition(),
    ui.button_definition(),
    ui_definition("SpecialButton", base="Button").add_constructor([], (_, _) => {
      let object = @dependency.DependencyObject::new(
        ui.button,
        registry=ui.registry,
      )
      Object(
        @schema.dependency_object_key.wrap(ui_type("SpecialButton"), object),
      )
    }),
  ])
  debug_inspect(
    load_error("<Grid>text</Grid>", context),
    content=(
      #|(
      #|  "cannot add \"text\" to {urn:moonrockz:xaml}ElementCollection: \"text\" is no dependency object",
      #|  "text",
      #|)
    ),
  )
  debug_inspect(
    load_error("<Grid><Item/></Grid>", context),
    content=(
      #|(
      #|  "cannot add a value of {urn:ui}Item to {urn:moonrockz:xaml}ElementCollection: objects of {urn:ui}Item have no dependency object",
      #|  "<Item/>",
      #|)
    ),
  )
  // It has no owner type of its own, and the collection would forget its type.
  debug_inspect(
    load_error("<Grid><SpecialButton/></Grid>", context),
    content=(
      #|(
      #|  "cannot add a value of {urn:ui}SpecialButton to {urn:moonrockz:xaml}ElementCollection: this object of {urn:ui}SpecialButton would become one of {urn:ui}Button, which stands for its owner type `Button`",
      #|  "<SpecialButton/>",
      #|)
    ),
  )
}
