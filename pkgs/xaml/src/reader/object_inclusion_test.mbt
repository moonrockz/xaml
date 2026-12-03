// The object reader: which members are written, and with which value.

///|
/// The names of the written members of an object of `definition`, with their text.
fn written_members(
  definition : @schema.XamlTypeDefinition,
  values : Array[(String, @nodes.XamlValue)],
  settings~ : @reader.ObjectReaderSettings = @reader.ObjectReaderSettings::new(),
) -> Array[String] raise {
  let context = saved_context([
    definition,
    saved_type(ui_type("Label"), []),
    saved_type(ui_type("Button"), []),
    saved_list(ui_type("ItemList")),
  ])
  let value = new_element(definition.type_name(), values~)
  let written = []
  for node in object_nodes(context, value, settings~) {
    match node {
      StartMember(Member(name~, ..)) => written.push(name)
      StartObject(name) if !written.is_empty() => written.push(name.name)
      Value(String(text)) => written.push(text)
      _ => ()
    }
  }
  written
}

///|
/// The type `Panel` with the settable member `name`.
fn panel_with(
  name : String,
  value_type~ : @nodes.XamlTypeName = @schema.object_type,
  default_value? : @nodes.XamlValue,
  should_serialize? : @schema.ShouldSerialize,
  save_reader? : @schema.SaveReader,
) -> @schema.XamlTypeDefinition {
  saved_type(ui_type("Panel"), []).add_member(
    name,
    value_type~,
    getter=kept_getter(name),
    setter=kept_setter(name),
    default_value?,
    should_serialize?,
    save_reader?,
  )
}

///|
/// The type `Panel` with the collection `Children`, which has a getter only.
fn panel_with_children(
  default_value? : @nodes.XamlValue,
  should_serialize? : @schema.ShouldSerialize,
  save_reader? : @schema.SaveReader,
  visibility~ : @schema.SerializationVisibility = Visible,
) -> @schema.XamlTypeDefinition {
  saved_type(ui_type("Panel"), []).add_member(
    "Children",
    value_type=ui_type("ItemList"),
    getter=own_container("Children", ui_type("ItemList")),
    default_value?,
    should_serialize?,
    save_reader?,
    visibility~,
  )
}

///|
test "default left out" {
  let panel = () => {
    panel_with(
      "IsEnabled",
      value_type=@schema.boolean_type,
      default_value=Bool(true),
    )
  }
  assert_eq(written_members(panel(), [("IsEnabled", Bool(true))]), [])
  assert_eq(written_members(panel(), [("IsEnabled", Bool(false))]), [
    "IsEnabled", "False",
  ])
}

///|
test "read-only collection whose default and check disagree" {
  let children = ui_list("ItemList", [button()])
  assert_eq(
    written_members(
      panel_with_children(default_value=children, should_serialize=_ => true),
      [("Children", children)],
    ),
    ["Children", "Button"],
  )
}

///|
test "default decides before the check" {
  let panel = panel_with("Background", default_value=Null, should_serialize=_ => {
    false
  })
  assert_eq(written_members(panel, [("Background", ui_element("Label", []))]), [
    "Background", "Label",
  ])
}

///|
test "null written without a default" {
  assert_eq(written_members(panel_with("Tag"), []), ["Tag", "NullExtension"])
}

///|
test "check decides" {
  let panel = () => {
    panel_with("Background", should_serialize=target => {
      element_of(target).values.contains("Background")
    })
  }
  assert_eq(written_members(panel(), []), [])
  assert_eq(written_members(panel(), [("Background", String("a"))]), [
    "Background", "a",
  ])
}

///|
test "check fails" {
  let panel = panel_with("Background", should_serialize=_ => {
    raise @schema.ValueError("no check")
  })
  expect_unsaved(saved_context([panel]), ui_element("Panel", []), [
    "Panel", "Background", "check", "failed", "no check",
  ])
}

///|
test "save reader value" {
  let panel = (saved : @schema.SaveReader) => {
    panel_with("Value", value_type=@schema.string_type, save_reader=saved)
  }
  let values : Array[(String, @nodes.XamlValue)] = [("Value", String("5"))]
  assert_eq(written_members(panel(_ => Some(String("7"))), values), [
    "Value", "7",
  ])
  assert_eq(written_members(panel(_ => None), values), [])
  // It is what the default is compared with.
  let defaulted = (saved : @schema.SaveReader) => {
    panel_with(
      "Value",
      value_type=@schema.string_type,
      default_value=String("5"),
      save_reader=saved,
    )
  }
  assert_eq(written_members(defaulted(_ => Some(String("7"))), values), [
    "Value", "7",
  ])
  assert_eq(
    written_members(defaulted(_ => Some(String("5"))), [("Value", String("7"))]),
    [],
  )
  assert_eq(written_members(defaulted(_ => None), values), [])
}

///|
test "save reader fails" {
  let panel = panel_with("Value", save_reader=_ => {
    raise @schema.ValueError("no value")
  })
  expect_unsaved(saved_context([panel]), ui_element("Panel", []), [
    "Panel", "Value", "no value",
  ])
}

///|
test "container emptiness from the getter" {
  let saved = ui_list("ItemList", [button()])
  let got : Array[(String, @nodes.XamlValue)] = [
    ("Children", ui_list("ItemList", [ui_element("Label", [])])),
  ]
  let panel = () => panel_with_children(save_reader=_ => Some(saved))
  assert_eq(written_members(panel(), got), ["Children", "Button"])
  // The getter gives an empty container.
  assert_eq(written_members(panel(), []), [])
  assert_eq(written_members(panel_with_children(save_reader=_ => None), got), [])
  assert_eq(
    written_members(
      panel_with_children(save_reader=_ => Some(ui_list("ItemList", []))),
      got,
    ),
    [],
  )
}

///|
test "getter used for loading" {
  let panel = panel_with_children(save_reader=_ => {
    raise @schema.ValueError("the save reader is called")
  })
  let context = saved_context([
    panel.content_property("Children"),
    saved_type(ui_type("Label"), []),
    saved_list(ui_type("ItemList")),
  ])
  let loaded = loaded_from(
    context,
    @reader.XamlTextReader::new(document("<Panel><Label/></Panel>"), context),
  )
  guard element(loaded).values.get("Children") is Some(children) else {
    fail("no children")
  }
  assert_eq(element(children).items.length(), 1)
}

///|
test "explicit content visibility" {
  let explicit = @reader.ObjectReaderSettings::new(
    require_explicit_content_visibility=true,
  )
  let plain = @reader.ObjectReaderSettings::new()
  let children : Array[(String, @nodes.XamlValue)] = [
    ("Children", ui_list("ItemList", [button()])),
  ]
  let written = ["Children", "Button"]
  let written_with = (
    panel : @schema.XamlTypeDefinition,
    settings : @reader.ObjectReaderSettings,
  ) => written_members(panel, children, settings~)
  assert_eq(written_with(panel_with_children(), explicit), [])
  assert_eq(written_with(panel_with_children(), plain), written)
  assert_eq(
    written_with(panel_with_children(visibility=Content), explicit),
    written,
  )
  // A should-serialize check comes first.
  for settings in [explicit, plain] {
    let vetoed = panel_with_children(visibility=Content, should_serialize=_ => {
      false
    })
    assert_eq(written_with(vetoed, settings), [])
    let wanted = panel_with_children(should_serialize=_ => true)
    assert_eq(written_with(wanted, settings), written)
  }
  // A settable member needs no visibility.
  assert_eq(
    written_members(
      panel_with("Tag"),
      [("Tag", String("a"))],
      settings=explicit,
    ),
    ["Tag", "a"],
  )
}

///|
test "language alias" {
  let label = saved_type(ui_type("Label"), [
    ("Language", @schema.string_type),
    ("Width", @schema.double_type),
  ]).aliased_member(Lang, "Language")
  let context = saved_context([label])
  let value = ui_element("Label", [
    ("Language", String("en")),
    ("Width", Double(1.0)),
  ])
  expect_saved(
    context,
    value,
    (
      #|Label
      #|  directive {http://www.w3.org/XML/1998/namespace}lang:
      #|    "en"
      #|  Label.Width:
      #|    "1"
    ),
  )
  assert_eq(declared(context, value), [("", ui)])
}
