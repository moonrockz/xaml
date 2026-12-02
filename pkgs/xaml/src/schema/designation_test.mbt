// Aliased members, content property designations, type flags and name-scope access (task 2.12).

///|
fn ui_element_types() -> @schema.SchemaContextBuilder {
  @schema.SchemaContextBuilder::new()
  .add_type(
    @schema.XamlTypeDefinition::new(ui, "FrameworkElement")
    .add_member("Name", value_type=@schema.string_type)
    .add_member("Key")
    .add_member("Uid", value_type=@schema.string_type)
    .add_member("Language", value_type=@schema.string_type)
    .aliased_member(Name, "Name")
    .aliased_member(Key, "Key")
    .aliased_member(Uid, "Uid")
    .aliased_member(Lang, "Language"),
  )
  .add_type(
    @schema.XamlTypeDefinition::new(
      ui,
      "Button",
      base_type=ui_type("FrameworkElement"),
    ),
  )
}

///|
test "name alias lookup" {
  let context = ui_element_types().build()
  let button = context.get_type(ui_type("Button")).unwrap()
  guard button.aliased_member(Name) is Some(name) else {
    fail("Button has no x:Name alias")
  }
  assert_eq(name.name, "Name")
  assert_eq(name.declaring_type, Some(ui_type("FrameworkElement")))
  assert_eq(button.aliased_member(Key).map(m => m.name), Some("Key"))
  assert_eq(button.aliased_member(Uid).map(m => m.name), Some("Uid"))
  assert_eq(button.aliased_member(Lang).map(m => m.name), Some("Language"))
  // The aliased directives as start member nodes name them.
  assert_eq(
    @schema.AliasedDirective::Name.member_name(),
    Directive(namespace_uri=@nodes.xaml_language_namespace, name="Name"),
  )
  assert_eq(
    @schema.AliasedDirective::Lang.member_name(),
    Directive(namespace_uri=@schema.xml_namespace, name="lang"),
  )
  assert_eq(
    @schema.AliasedDirective::from_directive(
      @schema.xaml_language_namespace_2009, "Uid",
    ),
    Some(Uid),
  )
  assert_eq(
    @schema.AliasedDirective::from_directive(@schema.xml_namespace, "lang"),
    Some(Lang),
  )
  assert_eq(
    @schema.AliasedDirective::from_directive(
      @nodes.xaml_language_namespace, "Class",
    ),
    None,
  )
}

///|
test "cleared alias" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "FrameworkElement")
      .add_member("Name", value_type=@schema.string_type)
      .aliased_member(Name, "Name"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("FrameworkElement"),
      ).clear_alias(Name),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "RepeatButton",
        base_type=ui_type("Button"),
      ),
    )
    .build()
  let button = context.get_type(ui_type("Button")).unwrap()
  assert_true(button.aliased_member(Name) is None)
  assert_true(button.find_member("Name") is Some(_))
  // A type below the clearing one inherits the cleared designation.
  assert_true(
    context.get_type(ui_type("RepeatButton")).unwrap().aliased_member(Name)
    is None,
  )
  assert_true(
    context.get_type(ui_type("FrameworkElement")).unwrap().aliased_member(Name)
    is Some(_),
  )
}

///|
test "alias set again on a derived type" {
  let context = ui_element_types()
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Labelled",
        base_type=ui_type("Button"),
      )
      .add_member("Label", value_type=@schema.string_type)
      .aliased_member(Name, "Label"),
    )
    .build()
  let labelled = context.get_type(ui_type("Labelled")).unwrap()
  assert_eq(labelled.aliased_member(Name).map(m => m.name), Some("Label"))
  assert_eq(labelled.aliased_member(Uid).map(m => m.name), Some("Uid"))
}

///|
test "alias that names no member" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new().add_type(
      @schema.XamlTypeDefinition::new(ui, "Window").aliased_member(
        Key,
        "Missing",
      ),
    ),
  )
  assert_eq(found, [UnknownMember(ui_type("Window"), "Missing")])
}

///|
test "cleared content property" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ContentControl")
      .add_member("Content")
      .content_property("Content"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Frame",
        base_type=ui_type("ContentControl"),
      ).clear_content_property(),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Shell", base_type=ui_type("Frame")),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Button",
        base_type=ui_type("ContentControl"),
      ),
    )
    .build()
  let frame = context.get_type(ui_type("Frame")).unwrap()
  assert_eq(frame.content_property, None)
  assert_true(frame.content_member() is None)
  assert_true(frame.find_member("Content") is Some(_))
  assert_eq(context.get_type(ui_type("Shell")).unwrap().content_property, None)
  assert_eq(
    context.get_type(ui_type("Button")).unwrap().content_property,
    Some("Content"),
  )
}

///|
test "flag from a base type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "ItemsPanel")
      .collection((_, _) => ())
      .whitespace_significant_collection()
      .trim_surrounding_whitespace(),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "StackItems",
        base_type=ui_type("ItemsPanel"),
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .build()
  let stack = context.get_type(ui_type("StackItems")).unwrap()
  assert_true(stack.is_whitespace_significant_collection())
  assert_true(stack.trims_surrounding_whitespace())
  let button = context.get_type(ui_type("Button")).unwrap()
  assert_false(button.is_whitespace_significant_collection())
  assert_false(button.trims_surrounding_whitespace())
  assert_false(button.is_usable_during_initialization())
}

///|
test "usable during initialization cleared" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Panel").usable_during_initialization(
        true,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Grid", base_type=ui_type("Panel")).usable_during_initialization(
        false,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Canvas", base_type=ui_type("Panel")),
    )
    .build()
  assert_true(
    context
    .get_type(ui_type("Panel"))
    .unwrap()
    .is_usable_during_initialization(),
  )
  assert_false(
    context.get_type(ui_type("Grid")).unwrap().is_usable_during_initialization(),
  )
  assert_true(
    context
    .get_type(ui_type("Canvas"))
    .unwrap()
    .is_usable_during_initialization(),
  )
}

///|
test "usable during initialization on a markup extension" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Echo")
      .markup_extension((_, _) => Null)
      .usable_during_initialization(true),
    )
    // Reported once, on the type where the flag and the extension meet.
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "LoudEcho", base_type=ui_type("Echo")),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Quiet")
      .markup_extension((_, _) => Null)
      .usable_during_initialization(false),
    ),
  )
  assert_eq(found, [
    UsableDuringInitializationOnMarkupExtension(ui_type("Echo")),
  ])
  assert_true(found[0].message().contains("Echo"))
}

///|
/// A name scope: a map from names to objects.
priv struct ScopeState {
  names : Map[String, @nodes.XamlValue]
}

///|
let scope_key : @nodes.ObjectKey[ScopeState] = @nodes.ObjectKey::new()

///|
fn scope_of(target : @nodes.XamlObject) -> ScopeState raise {
  guard scope_key.unwrap(target) is Some(state) else {
    raise @schema.ValueError("not a name scope owner")
  }
  state
}

///|
test "name scope from a base type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "UserControl")
      .object_key(scope_key)
      .name_scope(lookup=(target, name) => scope_of(target).names.get(name), register=(
        target,
        name,
        value,
      ) => scope_of(target).names[name] = value),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Page",
        base_type=ui_type("UserControl"),
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .build()
  let page = context.get_type(ui_type("Page")).unwrap()
  assert_true(page.is_name_scope())
  guard page.name_scope() is Some(Operations(lookup~, register~)) else {
    fail("Page has no name-scope operations")
  }
  let state = { names: Map([]), }
  let handle = scope_key.wrap(ui_type("Page"), state)
  let button = @nodes.XamlValue::Object(
    scope_key.wrap(ui_type("Button"), { names: Map([]), }),
  )
  register(handle, "ok", button)
  register(handle, "count", Int(5))
  assert_eq(lookup(handle, "ok"), Some(button))
  assert_eq(lookup(handle, "count"), Some(Int(5)))
  assert_eq(lookup(handle, "cancel"), None)
  let plain = context.get_type(ui_type("Button")).unwrap()
  assert_false(plain.is_name_scope())
  assert_true(plain.name_scope() is None)
}

///|
test "name-scope operations need a base view" {
  let page_key : @nodes.ObjectKey[ScopeState] = @nodes.ObjectKey::new()
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "UserControl")
      .object_key(scope_key)
      .name_scope(lookup=(_, _) => None, register=(_, _, _) => ()),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        ui,
        "Page",
        base_type=ui_type("UserControl"),
      ).object_key(page_key),
    ),
  )
  assert_eq(found, [
    MissingBaseView(
      ui_type("Page"),
      base=ui_type("UserControl"),
      operation="name scope",
    ),
  ])
}

///|
test "name-scope property" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Window")
      .add_member("Scope")
      .name_scope_property("Scope"),
    )
    .add_type(
      // The text default checks that the property carries the default converted at `build()`.
      @schema.XamlTypeDefinition::new(ui, "NameScope").add_attached_member(
        "NameScope",
        value_type=@schema.int32_type,
        default_value=String("7"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Page").name_scope_property(
        "NameScope",
        attached_owner=ui_type("NameScope"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Dialog", base_type=ui_type("Window")),
    )
    .build()
  let window = context.get_type(ui_type("Window")).unwrap()
  assert_false(window.is_name_scope())
  guard window.name_scope() is Some(Property(scope)) else {
    fail("Window has no name-scope property")
  }
  assert_eq(scope.member_name(), Member(owner=ui_type("Window"), name="Scope"))
  guard context.get_type(ui_type("Dialog")).unwrap().name_scope()
    is Some(Property(inherited)) else {
    fail("Dialog does not inherit the name-scope property")
  }
  assert_eq(inherited.name, "Scope")
  guard context.get_type(ui_type("Page")).unwrap().name_scope()
    is Some(Property(attached)) else {
    fail("Page has no attached name-scope property")
  }
  assert_eq(
    attached.member_name(),
    Attached(owner=ui_type("NameScope"), name="NameScope"),
  )
  assert_eq(attached.default_value, Some(Int(7)))
}

///|
test "scope operations before a name-scope property" {
  let user_control = @schema.XamlTypeDefinition::new(ui, "UserControl").name_scope(
    lookup=(_, _) => None,
    register=(_, _, _) => (),
  )
  let names = @schema.XamlTypeDefinition::new(ui, "Names").add_attached_member(
    "Scope",
  )
  let derived = name => {
    @schema.XamlTypeDefinition::new(ui, name, base_type=ui_type("UserControl"))
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(user_control)
    .add_type(names)
    .add_type(derived("Page").add_member("Scope").name_scope_property("Scope"))
    .add_type(
      derived("Dialog").name_scope_property(
        "Scope",
        attached_owner=ui_type("Names"),
      ),
    )
    .build()
  for name in ["Page", "Dialog"] {
    let type_ = context.get_type(ui_type(name)).unwrap()
    assert_true(type_.is_name_scope())
    assert_true(type_.name_scope() is Some(Operations(..)))
  }
}

///|
test "the built-in name scope" {
  let context = @schema.SchemaContextBuilder::new().build()
  let type_ = context.get_type(@schema.name_scope_type).unwrap()
  guard type_.name_scope() is Some(Operations(lookup~, register~)) &&
    type_.default_constructor() is Some(create) &&
    create.invoke([], []) is Object(handle) &&
    @schema.as_name_scope(Object(handle)) is Some(scope) else {
    fail("NameScope is no name scope")
  }
  let button = scope_key.wrap(ui_type("Button"), { names: Map([]), })
  register(handle, "ok", Object(button))
  register(handle, "ok", Object(button))
  register(handle, "n", Int(5))
  assert_eq(lookup(handle, "ok"), Some(Object(button)))
  assert_eq(scope.find("n"), Some(Int(5)))
  assert_eq(scope.find("cancel"), None)
  let expect_failure = (name : String, value : @nodes.XamlValue) => {
    let message = try scope.register(name, value) catch {
      ValueError(message) => message
    } noraise {
      _ => fail("registered \{name}")
    }
    assert_true(message.contains("\"\{name}\""))
  }
  let other = scope_key.wrap(ui_type("Button"), { names: Map([]), })
  expect_failure("ok", Object(other))
  // Two values are never the same object, also when they are equal.
  expect_failure("n", Int(5))
  let type_value = @schema.type_value(@schema.string_type)
  scope.register("t", type_value)
  expect_failure("t", type_value)
  for name in ["", "1st"] {
    expect_failure(name, Object(button))
  }
}

///|
test "name-scope property that does not exist" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Window").name_scope_property("Scope"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Page").name_scope_property(
        "Missing",
        attached_owner=ui_type("Window"),
      ),
    ),
  )
  assert_eq(found, [
    UnknownMember(ui_type("Window"), "Scope"),
    UnknownAttachedMember(ui_type("Page"), owner=ui_type("Window"), "Missing"),
  ])
  assert_true(found[0].message().contains("Window"))
  assert_true(found[0].message().contains("Scope"))
}
