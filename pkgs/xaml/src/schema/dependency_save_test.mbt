// Dependency properties when saving.

///|
/// `object` as a document, without the namespaces of the first element.
fn saved(
  object : @dependency.DependencyObject,
  context : @schema.SchemaContext,
) -> String raise {
  saved_handle(context.xaml_object(object), context)
}

///|
fn saved_handle(
  handle : @nodes.XamlObject,
  context : @schema.SchemaContext,
) -> String raise {
  @xaml.save(Object(handle), context)
  .replace(old=" xmlns=\"urn:ui\"", new="")
  .replace(
    old=" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\"",
    new="",
  )
}

///|
/// The message of the error of saving `handle`.
fn save_error(
  handle : @nodes.XamlObject,
  context : @schema.SchemaContext,
) -> String raise {
  try @xaml.save(Object(handle), context) catch {
    error => error.message()
  } noraise {
    text => fail("no error: \{text}")
  }
}

///|
fn Ui::new_button(self : Ui) -> @dependency.DependencyObject raise {
  @dependency.DependencyObject::new(self.button, registry=self.registry)
}

///|
test "members with local values" {
  let ui = Ui::new()
  let registry = ui.registry
  let height = @dependency.register(
    "Height",
    ui.button,
    @dependency.double_key,
    default_value=0,
    registry~,
  )
  let font_size = @dependency.register_attached(
    "FontSize",
    ui.element,
    @dependency.double_key,
    default_value=12,
    registry~,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
  )
  let is_checked = @dependency.register(
    "IsChecked",
    ui.button,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let tag = @dependency.register(
    "Tag",
    ui.button,
    @schema.xaml_value_key,
    default_value=Int(1),
    registry~,
  )
  let limited = @dependency.register(
    "Limited",
    ui.button,
    @dependency.double_key,
    default_value=0,
    registry~,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, value) => value.min(5)),
  )
  let hidden = @dependency.register(
    "Hidden",
    ui.button,
    @dependency.double_key,
    default_value=0,
    registry~,
  )
  let button_type = ui
    .button_definition()
    .add_dependency_member("Height", height, @schema.double_conversion)
    .add_dependency_member("FontSize", font_size, @schema.double_conversion)
    .add_dependency_member("IsChecked", is_checked, @schema.bool_conversion)
    .add_dependency_member(
      "Tag",
      tag,
      @schema.PropertyConversion::value(@schema.object_type),
    )
    .add_dependency_member("Limited", limited, @schema.double_conversion)
    .add_dependency_member("Hidden", hidden, @schema.double_conversion, should_serialize=object => {
      object.get_value(hidden) != 10
    })
  let context = context_of([button_type, ui.grid_definition()])
  let getter_of = (name : String, object) => {
    guard type_in(context, "Button").find_member(name) is Some(found) &&
      found.getter() is Some(get) else {
      fail("no getter")
    }
    get(context.xaml_object(object))
  }
  // Neither the default value nor the inherited one is written.
  let grid = loaded("<Grid/>", context)
  grid.set_value(font_size, 20)
  let button = ui.new_button()
  children_of(grid).add(button)
  button.set_value(ui.width, 10)
  assert_eq(getter_of("FontSize", button), Double(20))
  inspect(
    saved(button, context),
    content=(
      #|<Button Width="10"/>
    ),
  )
  // A local value is written when it equals the default value, and not after it is cleared.
  let button = ui.new_button()
  button.set_value(height, 0)
  button.set_value(ui.width, 10)
  button.clear_value(ui.width)
  inspect(
    saved(button, context),
    content=(
      #|<Button Height="0"/>
    ),
  )
  let button = ui.new_button()
  button.set_current_value(is_checked, true)
  button.set_value(tag, Null)
  inspect(
    saved(button, context),
    content=(
      #|<Button Tag="{x:Null}" IsChecked="True"/>
    ),
  )
  // The local value is written and not the effective one.
  let button = ui.new_button()
  button.set_value(limited, 10)
  assert_eq(getter_of("Limited", button), Double(5))
  inspect(
    saved(button, context),
    content=(
      #|<Button Limited="10"/>
    ),
  )
  // The should-serialize check has a say only for a local value.
  let button = ui.new_button()
  inspect(
    saved(button, context),
    content=(
      #|<Button/>
    ),
  )
  button.set_value(hidden, 10)
  inspect(
    saved(button, context),
    content=(
      #|<Button/>
    ),
  )
  button.set_value(hidden, 11)
  inspect(
    saved(button, context),
    content=(
      #|<Button Hidden="11"/>
    ),
  )
}

///|
test "objects without a dependency object when saving" {
  let ui = Ui::new()
  let link_only = name => {
    ui_definition(name)
    .object_key(holder_key)
    .dependency_owner(ui.button, object=held)
    .add_constructor([], (_, _) => Null)
  }
  let context = context_of([
    link_only("Button").add_dependency_member(
      "Width",
      ui.width,
      @schema.double_conversion,
    ),
    link_only("Label"),
  ])
  let handle = name => holder_key.wrap(ui_type(name), { object: None, })
  inspect(
    save_error(handle("Button"), context),
    content=(
      #|the reader reported 1 error(s): the save reader of {urn:ui}Button.Width failed: this object of {urn:ui}Button has no dependency object
    ),
  )
  inspect(
    save_error(handle("Label"), context),
    content=(
      #|the reader reported 1 error(s): cannot list the attached members of {urn:ui}Label: this object of {urn:ui}Label has no dependency object
    ),
  )
}

///|
test "values that a document cannot have" {
  let (property, context) = value_context(
    @dependency.char_key, 'a', @schema.char_conversion,
  )
  let object = loaded("<Probe/>", context)
  object.set_value(property, '\u{1F600}')
  inspect(
    save_error(context.xaml_object(object), context),
    content=(
      #|the reader reported 1 error(s): the save reader of {urn:ui}Probe.Value failed: {http://schemas.microsoft.com/winfx/2006/xaml}Char does not take "😀"
    ),
  )
  // The same with an attached member.
  let ui = Ui::new()
  let mark = @dependency.register_attached(
    "Mark",
    ui.grid,
    @dependency.char_key,
    default_value='a',
    registry=ui.registry,
  )
  let context = context_of([
    ui.button_definition(),
    ui
    .grid_definition()
    .add_attached_dependency_member("Mark", mark, @schema.char_conversion),
  ])
  let button = ui.new_button()
  button.set_value(mark, '\u{1F600}')
  inspect(
    save_error(context.xaml_object(button), context),
    content=(
      #|the reader reported 1 error(s): cannot list the attached members of {urn:ui}Button: Grid.Mark: {http://schemas.microsoft.com/winfx/2006/xaml}Char does not take "😀"
    ),
  )
}

///|
test "attached members" {
  let ui = Ui::new()
  let registry = ui.registry
  let column = @dependency.register_attached(
    "Column",
    ui.grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let validation = @dependency.register_owner_type("Validation", registry~)
  let has_error = @dependency.register_attached_read_only(
    "HasError",
    validation,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let errors = @dependency.register_attached_read_only(
    "Errors",
    validation,
    item_list_value_key,
    default_value={ values: [], },
    registry~,
  )
  let unmapped = @dependency.register_attached(
    "Unmapped",
    ui.grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let plain_owner = @dependency.register_owner_type("Plain", registry~)
  let context = context_of([
    item_definition(),
    item_list_definition(),
    ui.button_definition(),
    ui
    .grid_definition()
    .add_attached_dependency_member("Column", column, @schema.int_conversion),
    ui_definition("Validation")
    .dependency_owner(validation)
    .add_attached_dependency_member(
      "HasError",
      has_error.property(),
      @schema.bool_conversion,
    )
    .add_attached_dependency_member(
      "Errors",
      errors.property(),
      @schema.PropertyConversion::object(ui_type("ItemList"), item_list_key),
    ),
    object_definition("Plain", plain_owner, registry),
  ])
  let grid = loaded("<Grid><Button/></Grid>", context)
  guard children_of(grid).get(0) is Some(button) else { fail("no child") }
  button.set_value(ui.row, 1)
  button.set_value(unmapped, 2)
  guard context.attached_member(ui_type("Grid"), "Row") is Some(row) &&
    row.getter() is Some(get) else {
    fail("no getter")
  }
  assert_eq(get(context.xaml_object(button)), Int(1))
  assert_eq(get(context.xaml_object(grid)), Int(0))
  button.set_with_key(has_error, true)
  inspect(
    saved(grid, context),
    content=(
      #|<Grid>
      #|  <Button Grid.Row="1"/>
      #|</Grid>
    ),
  )
  // A read-only property is written when it has contents.
  button.set_with_key(errors, { values: [], })
  inspect(
    saved(grid, context),
    content=(
      #|<Grid>
      #|  <Button Grid.Row="1"/>
      #|</Grid>
    ),
  )
  button.set_with_key(errors, { values: [new_item()], })
  inspect(
    saved(grid, context),
    content=(
      #|<Grid>
      #|  <Button Grid.Row="1">
      #|    <Validation.Errors>
      #|      <Item/>
      #|    </Validation.Errors>
      #|  </Button>
      #|</Grid>
    ),
  )
  let plain = loaded("<Plain/>", context)
  plain.set_value(ui.row, 1)
  let text = saved(plain, context)
  inspect(
    text,
    content=(
      #|<Plain Grid.Row="1"/>
    ),
  )
  assert_eq(loaded(text, context).read_local_value(ui.row), Some(1))
}

///|
/// The properties `Grid.Row` and `TextElement.FontSize`, which is `Control.FontSize` too, and the attached member `Tool.Tip`
/// without a property. `Button` has a registered store with `entries`, and with `direct` a member `FontSize` with that check.
priv struct Stores {
  ui : Ui
  font_size : @dependency.DependencyProperty[Double]
  entries : Array[(@nodes.XamlMemberName, @nodes.XamlValue)]
  context : @schema.SchemaContext
}

///|
fn Stores::new(direct? : Bool) -> Stores raise {
  let ui = Ui::new()
  let registry = ui.registry
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let font_size = @dependency.register_attached(
    "FontSize",
    text_element,
    @dependency.double_key,
    default_value=12,
    registry~,
  )
  ignore(font_size.add_owner(control, registry~))
  let entries = []
  let button = ui
    .button_definition()
    .attached_member_store(_ => ReadOnlyArray::from_array(entries))
  if direct is Some(is_written) {
    ignore(
      button.add_dependency_member(
        "FontSize",
        font_size,
        @schema.double_conversion,
        should_serialize=_ => is_written,
      ),
    )
  }
  let context = context_of([
    button,
    ui.grid_definition(),
    ui_definition("Tool").add_attached_member(
      "Tip",
      value_type=@schema.string_type,
      getter=_ => Null,
      setter=(_, _) => (),
    ),
    ui_definition("Control")
    .dependency_owner(control)
    .add_attached_dependency_member(
      "FontSize", font_size, @schema.double_conversion,
    ),
    ui_definition("TextElement")
    .dependency_owner(text_element)
    .add_attached_dependency_member(
      "FontSize", font_size, @schema.double_conversion,
    ),
  ])
  { ui, font_size, entries, context, }
}

///|
test "the registered store of a type" {
  let { ui, font_size, entries, context, } = Stores::new()
  let attached = (owner, name) => {
    @nodes.XamlMemberName::Attached(owner=ui_type(owner), name~)
  }
  let button = ui.new_button()
  button.set_value(ui.row, 1)
  entries.push((attached("Tool", "Tip"), String("Hi")))
  inspect(
    saved(button, context),
    content=(
      #|<Button Grid.Row="1" Tool.Tip="Hi"/>
    ),
  )
  // Only the dependency object has the value of a dependency property.
  entries.push((attached("Grid", "Row"), Int(3)))
  inspect(
    saved(button, context),
    content=(
      #|<Button Grid.Row="1" Tool.Tip="Hi"/>
    ),
  )
  button.clear_value(ui.row)
  inspect(
    saved(button, context),
    content=(
      #|<Button Tool.Tip="Hi"/>
    ),
  )
  // Also when the store has it under another name of the property.
  entries.push((attached("Control", "FontSize"), Double(14)))
  inspect(
    saved(button, context),
    content=(
      #|<Button Tool.Tip="Hi"/>
    ),
  )
  button.set_value(font_size, 12)
  inspect(
    saved(button, context),
    content=(
      #|<Button TextElement.FontSize="12" Tool.Tip="Hi"/>
    ),
  )
}

///|
test "a member for the property of an attached member" {
  for is_written in [true, false] {
    let { ui, font_size, entries, context, } = Stores::new(direct=is_written)
    let button = ui.new_button()
    button.set_value(font_size, 12)
    let expected = if is_written {
      "<Button FontSize=\"12\"/>"
    } else {
      "<Button/>"
    }
    assert_eq(saved(button, context), expected)
    entries.push(
      (Attached(owner=ui_type("TextElement"), name="FontSize"), Double(14)),
    )
    assert_eq(saved(button, context), expected)
  }
}

///|
test "the attached member of a property with two owner types" {
  let ui = Ui::new()
  let registry = ui.registry
  let text_options = @dependency.register_owner_type("TextOptions", registry~)
  let typography = @dependency.register_owner_type("Typography", registry~)
  let mode = @dependency.register_attached(
    "TextFormattingMode",
    text_options,
    @dependency.string_key,
    default_value="Ideal",
    registry~,
  )
  ignore(mode.add_owner(typography, registry~))
  let owner_definition = (name, owner) => {
    ui_definition(name)
    .dependency_owner(owner)
    .add_attached_dependency_member(
      "TextFormattingMode", mode, @schema.string_conversion,
    )
  }
  let button = ui.new_button()
  button.set_value(mode, "Display")
  // The member of the original owner is written, also when it comes second, and no other in its place.
  let both = context_of([
    owner_definition("Typography", typography),
    owner_definition("TextOptions", text_options),
    ui.button_definition(),
  ])
  inspect(
    saved(button, both),
    content=(
      #|<Button TextOptions.TextFormattingMode="Display"/>
    ),
  )
  let alias_only = context_of([
    owner_definition("Typography", typography),
    ui.button_definition(),
  ])
  inspect(
    saved(button, alias_only),
    content=(
      #|<Button/>
    ),
  )
}

///|
/// A new `ReadOnlyPanel` object as a document, after `change`.
fn saved_panel(
  items : ItemList?,
  change? : (ReadOnlyPanel, @dependency.DependencyObject) -> Unit raise,
  coerced? : ItemList,
  default_items? : ItemList,
) -> String raise {
  let panel = ReadOnlyPanel::new(
    () => items,
    coerce=(_, value) => coerced.unwrap_or(value),
    default_items?,
  )
  let object = loaded("<Panel/>", panel.context)
  if change is Some(change) {
    change(panel, object)
  }
  saved(object, panel.context)
}

///|
test "read-only members" {
  let a = new_item()
  let b = new_item()
  // A scalar is not written, also when it has a value.
  inspect(
    saved_panel(Some({ values: [], }), change=(panel, object) => {
      object.set_with_key(panel.actual_width, 5)
    }),
    content=(
      #|<Panel/>
    ),
  )
  inspect(
    saved_panel(Some({ values: [a], }), change=(panel, object) => {
      object.get_value(panel.resources.property()).entries.push(
        (String("a"), b),
      )
    }),
    content=(
      #|<Panel>
      #|  <Panel.Items>
      #|    <Item/>
      #|  </Panel.Items>
      #|  <Panel.Resources>
      #|    <Item x:Key="a"/>
      #|  </Panel.Resources>
      #|</Panel>
    ),
  )
  // Without a local value.
  inspect(
    saved_panel(None, default_items={ values: [a], }),
    content=(
      #|<Panel/>
    ),
  )
  // The items are those of the local collection, when the effective one has any.
  inspect(
    saved_panel(Some({ values: [a], }), coerced={ values: [a, b], }),
    content=(
      #|<Panel>
      #|  <Panel.Items>
      #|    <Item/>
      #|  </Panel.Items>
      #|</Panel>
    ),
  )
  inspect(
    saved_panel(Some({ values: [a], }), coerced={ values: [], }),
    content=(
      #|<Panel/>
    ),
  )
}

///|
test "round trips" {
  let ui = Ui::new()
  let registry = ui.registry
  let height = @dependency.register(
    "Height",
    ui.button,
    @dependency.double_key,
    default_value=0,
    registry~,
  )
  let is_checked = @dependency.register(
    "IsChecked",
    ui.button,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let context = context_of([
    ui.grid_definition(),
    ui
    .button_definition()
    .add_dependency_member("Height", height, @schema.double_conversion)
    .add_dependency_member("IsChecked", is_checked, @schema.bool_conversion),
  ])
  let grid = loaded("<Grid/>", context)
  let button = ui.new_button()
  button.set_value(ui.width, 10)
  button.set_value(ui.row, 1)
  button.set_current_value(is_checked, true)
  children_of(grid).add(button)
  let again = loaded_again(grid, context)
  guard children_of(again).get(0) is Some(button) else { fail("no child") }
  assert_eq(button.read_local_value(ui.width), Some(10))
  assert_eq(button.read_local_value(ui.row), Some(1))
  assert_eq(button.read_local_value(height), None)
  assert_eq(button.read_local_value(is_checked), Some(true))
  // A read-only scalar is not in the document.
  let panel = ReadOnlyPanel::new(() => None)
  let object = loaded("<Panel/>", panel.context)
  object.set_with_key(panel.actual_width, 5)
  let again = loaded_again(object, panel.context)
  assert_eq(again.read_local_value(panel.actual_width.property()), None)
}

///|
/// `object` after saving and parsing it.
fn loaded_again(
  object : @dependency.DependencyObject,
  context : @schema.SchemaContext,
) -> @dependency.DependencyObject raise {
  let text = @xaml.save(Object(context.xaml_object(object)), context)
  guard @schema.as_dependency_object(@xaml.parse(text, context).root)
    is Some(again) else {
    fail("no dependency object")
  }
  again
}

///|
test "a callback that undoes an earlier member" {
  let registry = @dependency.PropertyRegistry::new()
  let owner = @dependency.register_owner_type("RangeProbe", registry~)
  let maximum = @dependency.register(
    "Maximum",
    owner,
    @dependency.double_key,
    default_value=0,
    registry~,
  )
  let minimum = @dependency.register(
    "Minimum",
    owner,
    @dependency.double_key,
    default_value=0,
    registry~,
    metadata=@dependency.PropertyMetadata::new(changed=(object, _, _, _) => {
      object.clear_value(maximum)
    }),
  )
  let context = context_of([
    object_definition("RangeProbe", owner, registry)
    .add_dependency_member("Minimum", minimum, @schema.double_conversion)
    .add_dependency_member("Maximum", maximum, @schema.double_conversion),
  ])
  let probe = loaded("<RangeProbe/>", context)
  probe.set_value(minimum, 2)
  probe.set_value(maximum, 10)
  assert_eq(probe.read_local_value(minimum), Some(2))
  assert_eq(probe.read_local_value(maximum), Some(10))
  inspect(
    saved(probe, context),
    content=(
      #|<RangeProbe Maximum="10" Minimum="2"/>
    ),
  )
  let again = loaded_again(probe, context)
  assert_eq(again.read_local_value(minimum), Some(2))
  assert_eq(again.read_local_value(maximum), None)
}
