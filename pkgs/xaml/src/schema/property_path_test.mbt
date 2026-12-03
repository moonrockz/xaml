// Property paths as values of XAML types.

///|
let path_value_key : @dependency.ValueKey[@path.PropertyPath?] = @dependency.ValueKey::new(
  "PropertyPath?",
)

///|
/// `Probe` has the property `Target` with paths of the type `PropertyPath`, and `Other` with those of `Path` of `urn:other`.
priv struct PathUi {
  ui : Ui
  probe : @dependency.OwnerType
  target : @dependency.DependencyProperty[@path.PropertyPath?]
  other : @dependency.DependencyProperty[@path.PropertyPath?]
  context : @schema.SchemaContext
  owners : Map[String, @dependency.OwnerType]
  /// Whether the converter of `Key` got a context, for each call.
  contexts : Array[Bool]
}

///|
/// `Background` is a property of `ButtonBase`, and `Label` one that paths find on a `Shape`. `FontSize` of `TextElement` is one of
/// `Control` too. `GridAlias` names the owner type of `Grid` again. `Gauge` is in `urn:gauges`, and `Orphan` is no XAML type.
fn PathUi::new(registry? : @dependency.PropertyRegistry) -> PathUi raise {
  let ui = Ui::new()
  let path_registry = registry.unwrap_or(ui.registry)
  let registry = ui.registry
  let owners = Map([("Grid", ui.grid)])
  let owner = (name : String) => {
    let owner = @dependency.register_owner_type(name, registry~)
    owners[name] = owner
    owner
  }
  let int = (name : String, owner : @dependency.OwnerType) => {
    @dependency.register(
      name,
      owner,
      @dependency.int_key,
      default_value=0,
      registry~,
    )
  }
  let probe = @dependency.register_owner_type("Probe", element=true, registry~)
  let path = (name : String) => {
    @dependency.register(
      name,
      probe,
      path_value_key,
      default_value=None,
      registry~,
    )
  }
  let target = path("Target")
  let other = path("Other")
  let path_conversion = type_name => {
    @schema.PropertyConversion::object(type_name, @schema.property_path_key).optional()
  }
  let contexts = []
  let key = @schema.XamlTypeDefinition::new(
    "urn:ui",
    "Key",
    type_converter=@schema.TypeConverter::from_text((context, text) => {
      contexts.push(context is Some(_))
      String("key \{text}")
    }),
  ).any_value_converter(value => {
    guard value is String(text) else { fail("no text") }
    @dependency.string_key.wrap(text)
  })
  let button_base = owner("ButtonBase")
  ignore(int("Background", button_base))
  let brush = owner("SolidColorBrush")
  ignore(int("Color", brush))
  let gauge = owner("Gauge")
  ignore(int("Level", gauge))
  ignore(int("Level", owner("Orphan")))
  let boxed = owner("Box")
  ignore(int("Level", boxed))
  let options = owner("TextOptions")
  ignore(int("TextFormattingMode", options))
  let text_element = owner("TextElement")
  let control = owner("Control")
  ignore(int("FontSize", text_element).add_owner(control, registry~))
  let shape = owner("Shape")
  @path.register_object_type(shape, registry~).add_property(
    "Label",
    @dependency.string_key,
    get=_ => "s",
  )
  let context = context_of([
    ui.grid_definition(),
    ui_definition("GridAlias").dependency_owner(ui.grid),
    object_definition("Probe", probe, registry)
    .add_dependency_member(
      "Target",
      target,
      path_conversion(ui_type("PropertyPath")),
    )
    .add_dependency_member(
      "Other",
      other,
      path_conversion(@nodes.XamlTypeName::new("urn:other", "Path")),
    ),
    @schema.property_path_type("urn:ui", "PropertyPath", registry=path_registry),
    @schema.property_path_type("urn:other", "Path", registry=path_registry),
    key,
    ui_definition("Plain"),
    ui_definition("ButtonBase").dependency_objects(button_base),
    ui_definition("BaseButton", base="ButtonBase"),
    ui_definition("SolidColorBrush").dependency_owner(brush),
    ui_definition("TextOptions").dependency_owner(options),
    ui_definition("TextElement").dependency_owner(text_element),
    ui_definition("Control").dependency_owner(control),
    ui_definition("Shape").dependency_owner(shape),
    @schema.XamlTypeDefinition::new("urn:gauges", "Gauge").dependency_owner(
      gauge,
    ),
    @schema.XamlTypeDefinition::new("urn:ui", "Box", type_parameters=["T"]).dependency_owner(
      boxed,
    ),
  ])
  { ui, probe, target, other, context, owners, contexts, }
}

///|
/// The path that `<Probe Target="path"/>` gives. `text` is the path as it is in XML.
fn PathUi::load(self : PathUi, text : String) -> @path.PropertyPath raise {
  self.target_of(
    loaded("<Probe xmlns:local=\"urn:ui\" Target=\"\{text}\"/>", self.context),
  )
}

///|
fn PathUi::target_of(
  self : PathUi,
  probe : @dependency.DependencyObject,
) -> @path.PropertyPath raise {
  guard probe.get_value(self.target) is Some(path) else { fail("no path") }
  path
}

///|
/// A probe with `path` as a document.
fn PathUi::save(self : PathUi, path : @path.PropertyPath) -> String raise {
  saved(self.probe_of(path), self.context)
}

///|
fn PathUi::probe_of(
  self : PathUi,
  path : @path.PropertyPath,
) -> @dependency.DependencyObject raise {
  let probe = @dependency.DependencyObject::new(
    self.probe,
    registry=self.ui.registry,
  )
  probe.set_value(self.target, Some(path))
  probe
}

///|
/// The path of a program that finds the owner types of the registry by their names.
fn PathUi::parse(self : PathUi, text : String) -> @path.PropertyPath raise {
  @path.parse(
    text,
    registry=self.ui.registry,
    resolver=@path.PathResolver::new(
      owner=(_, name) => {
        guard self.owners.get(name) is Some(owner) else { raise UnknownType }
        owner
      },
      argument_type=(_, name) => {
        Some(
          @path.ArgumentType::new(name, text => {
            @dependency.string_key.wrap(text)
          }),
        )
      },
    ),
  )
}

///|
/// The segments of `path`, with each type as it was resolved.
fn path_text(path : @path.PropertyPath) -> String raise {
  path.print_with(
    @path.PathNamer::new(owner=owner => "\{owner}", argument_type=name => name),
  )
}

///|
test "a path as the value of a member" {
  let ui = PathUi::new()
  let path = ui.load("Child.Width")
  guard path.segments()[:] is [Property("Child"), Property("Width")] else {
    fail("other segments")
  }
  assert_eq(path.registry_id(), ui.ui.registry.id())
  let probe = loaded(
    "<Probe><Probe.Target>Items[0]</Probe.Target></Probe>",
    ui.context,
  )
  assert_eq(ui.target_of(probe), ui.parse("Items[0]"))
  let probe = loaded(
    "<Probe><Probe.Target><PropertyPath>Items[0]</PropertyPath></Probe.Target></Probe>",
    ui.context,
  )
  assert_eq(ui.target_of(probe), ui.parse("Items[0]"))
}

///|
test "values with equal paths are equal" {
  let ui = PathUi::new()
  let value = (text : String) => {
    @xaml.parse(
      "<PropertyPath xmlns='urn:ui' xmlns:local='urn:ui'>\{text}</PropertyPath>",
      ui.context,
    ).root
  }
  assert_eq(value("(local:Grid.Row)"), value("(Grid.Row)"))
  assert_true(value("(Grid.Row)") != value("Row"))
}

///|
test "the types in a path have the prefixes of the document" {
  let ui = PathUi::new()
  for
    case in [
      ("(local:Grid.Row)", "(Grid.Row)"),
      ("(Grid.Row)", "(Grid.Row)"),
      ("( local:Grid . Row )", "(Grid.Row)"),
      (
        "Background.(SolidColorBrush.Color)", "Background.(SolidColorBrush.Color)",
      ),
      ("(Shape.Label)", "(Shape.Label)"),
      ("(TextOptions.TextFormattingMode)", "(TextOptions.TextFormattingMode)"),
      ("(BaseButton.Background)", "(ButtonBase.Background)"),
      ("(Control.FontSize)", "(TextElement.FontSize)"),
      ("(GridAlias.Row)", "(Grid.Row)"),
    ] {
    let path = ui.load(case.0)
    assert_eq(path_text(path), case.1)
    // The type that stands for the owner type, as it is saved.
    let text = ui.save(path)
    assert_eq(text, "<Probe Target=\"\{case.1}\"/>")
    assert_eq(ui.target_of(loaded(text, ui.context)), path)
  }
}

///|
test "the namespaces of the element with the path" {
  let ui = PathUi::new()
  let root = @xaml.parse(
      (
        #|<Grid xmlns="urn:ui" xmlns:p="urn:ui">
        #|  <Probe Target="(p:Grid.Row)"/>
        #|  <Probe xmlns:p="urn:gauges" Target="(p:Gauge.Level)"/>
        #|  <Probe Target="(p:Grid.Row)"/>
        #|</Grid>
      ),
      ui.context,
    ).root
  guard @schema.as_dependency_object(root) is Some(grid) else {
    fail("no grid")
  }
  let children = children_of(grid)
  let texts = [0, 1, 2].map(i => {
    path_text(ui.target_of(children.get(i).unwrap()))
  })
  assert_eq(texts, ["(Grid.Row)", "(Gauge.Level)", "(Grid.Row)"])
}

///|
/// The arguments of the only segment of `path`: text, or `type "text" = value`.
fn path_arguments(path : @path.PropertyPath) -> Array[String] raise {
  guard path.segments()[:] is [.., Indexer(arguments)] else {
    fail("no indexer")
  }
  arguments
  .iter()
  .map(argument => {
    match argument {
      Text(text) => text
      Typed(type_name~, text~, value~, ..) => {
        let value = if @dependency.int_key.unwrap(value) is Some(value) {
          "\{value}"
        } else {
          @debug.to_string(@dependency.string_key.unwrap(value))
        }
        "\{type_name} \{@debug.to_string(text)} = \{value}"
      }
    }
  })
  .collect()
}

///|
test "arguments with types" {
  let ui = PathUi::new()
  let arguments = (text : String) => path_arguments(ui.load(text)).join("; ")
  inspect(
    arguments("Items[(x:Int32)42, (key), ( x:Int32 ) 1 ]"),
    content=(
      #|{http://schemas.microsoft.com/winfx/2006/xaml}Int32 "42" = 42; (key); {http://schemas.microsoft.com/winfx/2006/xaml}Int32 "1" = 1
    ),
  )
  inspect(
    arguments("Items[(x:String)^ ]"),
    content=(
      #|{http://schemas.microsoft.com/winfx/2006/xaml}String "" = Some("")
    ),
  )
  assert_true(ui.contexts.is_empty())
  inspect(
    arguments("Items[(local:Key) a]"),
    content=(
      #|{urn:ui}Key "a" = Some("key a")
    ),
  )
  assert_eq(ui.contexts, [false])
}

///|
test "arguments of two path types" {
  let ui = PathUi::new()
  let probe = loaded(
    "<Probe xmlns:u=\"urn:ui\" Target=\"Items[(u:Key)a]\" Other=\"Items[(Key)a]\"/>",
    ui.context,
  )
  let path = ui.target_of(probe)
  assert_eq(probe.get_value(ui.other), Some(path))
  probe.clear_value(ui.target)
  let text = saved(probe, ui.context)
  inspect(
    text,
    content=(
      #|<Probe Other="Items[(Key)a]"/>
    ),
  )
  assert_eq(loaded(text, ui.context).get_value(ui.other), Some(path))
}

///|
/// The message of the error of loading `<Probe Target="text"/>`, after what all have in common.
fn PathUi::load_error(self : PathUi, text : String) -> String raise {
  let (message, place) = load_error("<Probe Target=\"\{text}\"/>", self.context)
  assert_eq(place, text)
  let start = "cannot convert \{@debug.to_string(text)} for the member Target of {urn:ui}Probe: "
  guard message.strip_prefix(start) is Some(rest) else {
    fail("another message: \{message}")
  }
  rest.to_owned()
}

///|
test "errors in a path" {
  let ui = PathUi::new()
  for
    case in [
      ("Items[0", "an indexer has no `]`, at [5, 7) of the path"),
      (
        "Items/Name", "`/`, the current item, is not supported in a path, at [5, 6) of the path",
      ),
      (
        "(ui:Grid.Row)", "the prefix `ui` is not declared, at [1, 8) of the path",
      ),
      ("(Plain.Row)", "there is no owner type `Plain`, at [1, 10) of the path"),
      ("(Dock.Row)", "there is no owner type `Dock`, at [1, 9) of the path"),
      ("(Box.Level)", "there is no owner type `Box`, at [1, 10) of the path"),
      (
        "(Grid.Span)", "there is no property `Grid.Span`, at [1, 10) of the path",
      ),
      (
        "Items[(sys:Int32)1]", "the prefix `sys` is not declared, at [7, 16) of the path",
      ),
      (
        "Items[(Kind)x]", "there is no type `Kind` for an argument, at [7, 11) of the path",
      ),
      (
        "Items[(Plain)x]", "\"x\" is no `Plain` value: cannot convert \"x\" for the type {urn:ui}Plain: the type has no type converter, at [6, 14) of the path",
      ),
      (
        "Items[(PropertyPath)x]", "\"x\" is no `PropertyPath` value: {urn:ui}PropertyPath has no `any_value_converter`, at [6, 21) of the path",
      ),
    ] {
    assert_eq(ui.load_error(case.0), case.1)
  }
  let message = ui.load_error("Items[(x:Int32)forty]")
  assert_true(message.has_prefix("\"forty\" is no `x:Int32` value: "))
  assert_true(message.has_suffix(", at [6, 20) of the path"))
}

///|
test "the place of an error in the decoded text" {
  let ui = PathUi::new()
  let (message, place) = load_error(
    "<Probe Target=\"&#x1F600;Items[0\"/>",
    ui.context,
  )
  assert_true(
    message.has_suffix("an indexer has no `]`, at [7, 9) of the path"),
  )
  assert_eq(place, "&#x1F600;Items[0")
  let (message, place) = load_error(
    "<PropertyPath>Items[0</PropertyPath>",
    ui.context,
  )
  inspect(
    message,
    content=(
      #|x:_Initialization: cannot convert "Items[0" for the type {urn:ui}PropertyPath: an indexer has no `]`, at [5, 7) of the path
    ),
  )
  assert_eq(place, "Items[0")
}

///|
test "a type without a prefix and no default namespace" {
  let ui = PathUi::new()
  let error = try
    @xaml.parse("<u:Probe xmlns:u='urn:ui' Target='(Grid.Row)'/>", ui.context)
  catch {
    error => error.message()
  } noraise {
    _ => fail("no error")
  }
  assert_true(
    error.contains("there is no owner type `Grid`, at [1, 9) of the path"),
  )
}

///|
test "a path type of another registry than the owner types" {
  let registry = @dependency.PropertyRegistry::new()
  let ui = PathUi::new(registry~)
  let message = ui.load_error("(Grid.Row)")
  assert_true(message.contains("`Grid`") && message.contains("registry"))
  assert_eq(ui.load("Row").registry_id(), registry.id())
  // Only paths of the registry of the type are saved.
  let error = save_error(
    ui.context.xaml_object(ui.probe_of(ui.parse("Row"))),
    ui.context,
  )
  assert_true(error.contains("Target"))
  assert_true(error.contains("\{registry.id()}"))
  assert_true(error.contains("\{ui.ui.registry.id()}"))
}

///|
test "the prefixes of the saved document" {
  let ui = PathUi::new()
  let document = (path : String) => {
    @xaml.save(
      Object(ui.context.xaml_object(ui.probe_of(ui.load(path)))),
      ui.context,
    )
  }
  inspect(
    document("Items[(x:Int32)42]"),
    content=(
      #|<Probe xmlns="urn:ui" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Target="Items[(x:Int32)42]"/>
    ),
  )
  let loaded = @xaml.parse(
      (
        #|<p:Probe xmlns:p="urn:ui" xmlns:g="urn:gauges" Target="(g:Gauge.Level)"/>
      ),
      ui.context,
    ).root
  // No element is in `urn:gauges`.
  let text = @xaml.save(loaded, ui.context)
  inspect(
    text,
    content=(
      #|<Probe xmlns="urn:ui" xmlns:p="urn:gauges" Target="(p:Gauge.Level)"/>
    ),
  )
  guard @schema.as_dependency_object(@xaml.parse(text, ui.context).root)
    is Some(probe) else {
    fail("no probe")
  }
  assert_eq(path_text(ui.target_of(probe)), "(Gauge.Level)")
}

///|
test "prefixes that mean something else in the saved document" {
  let ui = PathUi::new()
  guard type_in(ui.context, "PropertyPath").type_converter() is Some(converter) else {
    fail("no converter")
  }
  let context = @schema.ServiceContext::for_save(
    ui.context,
    lookup_prefix=namespace_uri => {
      if namespace_uri == "urn:gauges" {
        "g"
      } else {
        "local"
      }
    },
    name_provider=_ => "",
  )
  let value = @xaml.parse(
      "<PropertyPath xmlns='urn:ui' xmlns:local='urn:gauges'>(local:Gauge.Level).(Grid.Row)</PropertyPath>",
      ui.context,
    ).root
  assert_eq(
    converter.convert_to(context, value, Text),
    String("(g:Gauge.Level).(local:Grid.Row)"),
  )
}

///|
test "paths that cannot be saved" {
  let ui = PathUi::new()
  let error = (path : String) => {
    save_error(ui.context.xaml_object(ui.probe_of(ui.parse(path))), ui.context)
  }
  inspect(
    error("(Orphan.Level)"),
    content=(
      #|the reader reported 1 error(s): cannot write {urn:ui}Probe.Target as text: no XAML type stands for the owner type `Orphan`
    ),
  )
  inspect(
    error("(Box.Level)"),
    content=(
      #|the reader reported 1 error(s): cannot write {urn:ui}Probe.Target as text: no XAML type stands for the owner type `Box`
    ),
  )
  inspect(
    error("Items[(Int32)1]"),
    content=(
      #|the reader reported 1 error(s): cannot write {urn:ui}Probe.Target as text: the type `Int32` of an argument is no XAML type
    ),
  )
}

///|
fn pick_text(state : Ref[UInt32], items : Array[String]) -> String {
  items[random(state, items.length())]
}

///|
/// The text of a path, as it is in an attribute.
fn random_path(state : Ref[UInt32]) -> String {
  let out = StringBuilder()
  for i in 0..<(random(state, 3) + 1) {
    if i > 0 {
      out.write_char('.')
    }
    out.write_string(
      pick_text(state, [
        "Child", "a b", "{a}", "&lt;&amp;&quot;&apos;", "( x)", "(&#10;&#9;)", "()",
        "(local:Grid.Row)", "(g:Gauge.Level)", "(Control.FontSize)", "(Shape.Label)",
        "(A[B])", "é😀",
      ]),
    )
    if random(state, 3) == 0 {
      let arguments = []
      for _ in 0..<(random(state, 2) + 1) {
        let types = ["", "", "(x:String)", "(local:Key)", "(x:Int32)^ 1,"]
        let parts = [
          "a", "^ ", "^,", "^]", "^^", "^(", "&lt;", "{", "&#10;^&#10;", "é",
        ]
        arguments.push(
          pick_text(state, types) +
          pick_text(state, parts) +
          pick_text(state, parts),
        )
      }
      out.write_string("[\{arguments.join(", ")}]")
    }
  }
  // `{}` says that the text is no markup extension.
  "{}\{out}"
}

///|
test "generated paths are equal after they are saved and loaded" {
  let ui = PathUi::new()
  for seed in 0U..<2000U {
    let text = random_path(Ref(seed))
    let probe = loaded(
      "<Probe xmlns:local=\"urn:ui\" xmlns:g=\"urn:gauges\" Target=\"\{text}\"/>",
      ui.context,
    )
    let path = ui.target_of(probe)
    let saved = @xaml.save(Object(ui.context.xaml_object(probe)), ui.context)
    guard @schema.as_dependency_object(@xaml.parse(saved, ui.context).root)
      is Some(again) else {
      fail("no probe")
    }
    if ui.target_of(again) != path {
      fail("\{text} is another path in \{saved}")
    }
  }
}

///|
test "a path in a markup extension" {
  // As WPF's `Binding`, whose path has brackets with commas.
  let ui = PathUi::new()
  let binding_key : @nodes.ObjectKey[Ref[@nodes.XamlValue]] = @nodes.ObjectKey::new()
  let binding = ui_type("BindingExtension")
  let path_type = ui_type("PropertyPath")
  let state = target => binding_key.unwrap(target).unwrap()
  let new_binding = value => {
    @nodes.XamlValue::Object(binding_key.wrap(binding, Ref(value)))
  }
  let context = context_of([
    @schema.property_path_type(
      "urn:ui",
      "PropertyPath",
      registry=ui.ui.registry,
    ),
    ui.ui.grid_definition(),
    object_definition("Probe", ui.probe, ui.ui.registry).add_dependency_member(
      "Target",
      ui.target,
      @schema.PropertyConversion::object(path_type, @schema.property_path_key).optional(),
    ),
    ui_definition("BindingExtension")
    .object_key(binding_key)
    .add_constructor([], (_, _) => new_binding(Null))
    .add_constructor([@schema.XamlParameter::new("path", path_type)], (
      _,
      arguments,
    ) => new_binding(arguments[0]))
    .add_member(
      "Path",
      value_type=path_type,
      setter=(target, value) => state(target).val = value,
      constructor_argument="path",
      bracket_pairs=[('[', ']'), ('(', ')')],
    )
    .markup_extension((target, _) => state(target).val),
  ])
  for
    text in [
      "{Binding Items[0,1].(Grid.Row)}", "{Binding Path=Items[0,1].(Grid.Row)}",
    ] {
    let probe = loaded("<Probe Target=\"\{text}\"/>", context)
    assert_eq(ui.target_of(probe), ui.parse("Items[0,1].(Grid.Row)"))
  }
}
