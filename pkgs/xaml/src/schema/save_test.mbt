///|
let list_key : @nodes.ObjectKey[Array[@nodes.XamlValue]] = @nodes.ObjectKey::new()

///|
let list_adder : @schema.ItemAdder = (target, item) => {
  guard list_key.unwrap(target) is Some(items) else {
    raise @schema.ValueError("not a list")
  }
  items.push(item)
}

///|
let list_enumerator : @schema.ItemEnumerator = target => {
  guard list_key.unwrap(target) is Some(items) else {
    raise @schema.ValueError("not a list")
  }
  ReadOnlyArray::from_array(items)
}

///|
test "default item type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "ItemList").collection(list_adder),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Strings").collection(
        list_adder,
        item_type=@schema.string_type,
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "Plain"))
    .build()
  let item_list = context.get_type(local_type("ItemList")).unwrap()
  assert_eq(item_list.item_type, Some(@schema.object_type))
  assert_eq(item_list.key_type, None)
  assert_eq(
    context.get_type(local_type("Strings")).unwrap().item_type,
    Some(@schema.string_type),
  )
  let plain = context.get_type(local_type("Plain")).unwrap()
  assert_eq(plain.item_type, None)
  assert_eq(plain.key_type, None)
}

///|
test "generic dictionary key and item types" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Map", type_parameters=["K", "V"]).dictionary(
        (_, _, _) => (),
        key_type=@schema.type_parameter("K"),
        item_type=@schema.type_parameter("V"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Bag").dictionary((_, _, _) => ()),
    )
    .build()
  let closed = context.resolve_type(
    @nodes.XamlTypeName::new(lns, "Map", type_arguments=[
      @schema.string_type, @schema.int32_type,
    ]),
  )
  assert_eq(closed.key_type, Some(@schema.string_type))
  assert_eq(closed.item_type, Some(@schema.int32_type))
  let bag = context.get_type(local_type("Bag")).unwrap()
  assert_eq(bag.key_type, Some(@schema.object_type))
  assert_eq(bag.item_type, Some(@schema.object_type))
  // An undeclared type parameter in an item type is a conflict.
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Bad").collection(
      list_adder,
      item_type=@schema.type_parameter("T"),
    ),
  )
  assert_eq(conflicts(builder), [UnknownTypeParameter(local_type("Bad"), "T")])
}

///|
test "item and key types of a type with a generic base" {
  let map = (key, value) => {
    @nodes.XamlTypeName::new(lns, "Map", type_arguments=[key, value])
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "List", type_parameters=["T"])
      .object_key(list_key)
      .collection(list_adder, item_type=@schema.type_parameter("T"))
      .item_enumerator(list_enumerator),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Map", type_parameters=["K", "V"]).dictionary(
        (_, _, _) => (),
        key_type=@schema.type_parameter("K"),
        item_type=@schema.type_parameter("V"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Strings",
        base_type=@nodes.XamlTypeName::new(lns, "List", type_arguments=[
          @schema.string_type,
        ]),
      ).add_constructor([], (_, _) => {
        Object(list_key.wrap(local_type("Strings"), []))
      }),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Swapped",
        type_parameters=["T"],
        base_type=map(@schema.int32_type, @schema.type_parameter("T")),
      ),
    )
    .build()
  let strings = context.get_type(local_type("Strings")).unwrap()
  assert_eq(strings.item_type, Some(@schema.string_type))
  assert_eq(strings.key_type, None)
  let document =
    $|<Strings xmlns="\{lns}" xmlns:x="\{@nodes.xaml_language_namespace}">
    $|  <x:String>a</x:String>
    $|</Strings>
  assert_eq(@xaml.save(@xaml.parse(document, context).root, context), document)
  let swapped = context.resolve_type(
    @nodes.XamlTypeName::new(lns, "Swapped", type_arguments=[
      @schema.string_type,
    ]),
  )
  assert_eq(swapped.key_type, Some(@schema.int32_type))
  assert_eq(swapped.item_type, Some(@schema.string_type))
}

///|
test "enumerator inherited" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "UIElementCollection")
      .collection(list_adder, item_type=local_type("UIElement"))
      .item_enumerator(list_enumerator),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "UIElement"))
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "ChildCollection",
        base_type=local_type("UIElementCollection"),
      ),
    )
    .build()
  let children = context.get_type(local_type("ChildCollection")).unwrap()
  assert_true(
    physical_equal(children.item_enumerator().unwrap(), list_enumerator),
  )
  assert_eq(children.item_type, Some(local_type("UIElement")))
  let items : Array[@nodes.XamlValue] = []
  let handle = list_key.wrap(local_type("ChildCollection"), items)
  children.item_adder().unwrap()(handle, String("a"))
  assert_eq(children.item_enumerator().unwrap()(handle).iter().collect(), [
    String("a"),
  ])
}

///|
test "enumerator without an add operation" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Lonely").item_enumerator(
        list_enumerator,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Keys").entry_enumerator(_ => []),
    )
  let found = conflicts(builder)
  assert_eq(found, [
    EnumeratorWithoutAdd(local_type("Lonely")),
    EnumeratorWithoutAdd(local_type("Keys")),
  ])
  assert_true(found[0].message().contains("Lonely"))
}

///|
test "default value that does not convert" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Control").add_member(
      "IsEnabled",
      value_type=@schema.boolean_type,
      default_value=String("maybe"),
    ),
  )
  let found = conflicts(builder)
  guard found
    is [InvalidDefaultValue(owner, member_name, input~, ..) as conflict] else {
    fail("expected one invalid default value")
  }
  assert_eq(owner, local_type("Control"))
  assert_eq(member_name, "IsEnabled")
  assert_eq(input, "\"maybe\"")
  assert_true(conflict.message().contains("IsEnabled"))
  assert_true(conflict.message().contains("maybe"))
}

///|
test "default values pass through or convert" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Control")
      .add_member("Tag", value_type=@schema.object_type, default_value=Null)
      .add_member(
        "IsEnabled",
        value_type=@schema.boolean_type,
        default_value=String("True"),
      )
      .add_member(
        "Width",
        value_type=@schema.double_type,
        default_value=Double(1.5),
      )
      .add_member(
        "Name",
        value_type=@schema.string_type,
        default_value=String(""),
      )
      .add_member("Plain"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member(
        "Row",
        value_type=@schema.int32_type,
        default_value=String("0"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "SubGrid",
        base_type=local_type("Grid"),
      ),
    )
    .build()
  let control = context.get_type(local_type("Control")).unwrap()
  assert_eq(control.find_member("Tag").unwrap().default_value, Some(Null))
  assert_eq(
    control.find_member("IsEnabled").unwrap().default_value,
    Some(Bool(true)),
  )
  assert_eq(
    control.find_member("Width").unwrap().default_value,
    Some(Double(1.5)),
  )
  assert_eq(
    control.find_member("Name").unwrap().default_value,
    Some(String("")),
  )
  assert_eq(control.find_member("Plain").unwrap().default_value, None)
  // Inherited members carry the converted default.
  let button = context.get_type(local_type("Button")).unwrap()
  assert_eq(
    button.find_member("IsEnabled").unwrap().default_value,
    Some(Bool(true)),
  )
  assert_eq(
    context.attached_member(local_type("SubGrid"), "Row").unwrap().default_value,
    Some(Int(0)),
  )
}

///|
test "default values of a generic base" {
  let box_of = argument => {
    @nodes.XamlTypeName::new(lns, "Box", type_arguments=[argument])
  }
  let derived = (name, argument) => {
    @schema.XamlTypeDefinition::new(lns, name, base_type=box_of(argument))
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Box", type_parameters=["T"])
      .add_member(
        "Value",
        value_type=@schema.type_parameter("T"),
        default_value=String("42"),
      )
      .add_attached_member(
        "Other",
        value_type=@schema.type_parameter("T"),
        default_value=String("7"),
      ),
    )
    .add_type(derived("Ints", @schema.int32_type))
    .add_type(derived("Strings", @schema.string_type))
    .add_type(derived("Flags", @schema.boolean_type))
    .build()
  let defaults = name => {
    let found = context.get_type(local_type(name)).unwrap()
    (
      found.find_member("Value").unwrap().default_value.unwrap(),
      found.attached_member("Other").unwrap().default_value.unwrap(),
    )
  }
  assert_eq(defaults("Ints"), (Int(42), Int(7)))
  assert_eq(defaults("Strings"), (String("42"), String("7")))
  // The base says nothing about `x:Boolean`, so this is no conflict. No value equals the default.
  assert_eq(defaults("Flags"), (String("42"), String("7")))
}

///|
test "should-serialize checks and visibility" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Control")
      .add_member(
        "Tag",
        should_serialize=handle => handle.type_name().name == "Control",
        visibility=Hidden,
      )
      .add_member("Items", visibility=Content)
      .add_member("Other")
      .add_attached_member("Row", visibility=Hidden),
    )
    .build()
  let control = context.get_type(local_type("Control")).unwrap()
  let tag = control.find_member("Tag").unwrap()
  assert_eq(tag.visibility, Hidden)
  assert_eq(control.find_member("Items").unwrap().visibility, Content)
  assert_eq(control.find_member("Other").unwrap().visibility, Visible)
  assert_eq(control.attached_member("Row").unwrap().visibility, Hidden)
  assert_true(tag.should_serialize().unwrap()(handle_of("Control")))
  assert_false(tag.should_serialize().unwrap()(handle_of("Button")))
  assert_true(control.find_member("Other").unwrap().should_serialize() is None)
}

///|
test "member with a save reader" {
  let getter : @schema.MemberGetter = _ => Double(1.0)
  let reader : @schema.SaveReader = _ => None
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Slider")
      .add_member("Value", getter~, save_reader=reader)
      .add_member("Maximum", getter~),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Grid").add_attached_member(
        "Row",
        getter~,
        save_reader=reader,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "FancySlider",
        base_type=local_type("Slider"),
      ),
    )
    .build()
  let slider = context.get_type(local_type("Slider")).unwrap()
  let value = slider.find_member("Value").unwrap()
  assert_true(physical_equal(value.getter().unwrap(), getter))
  assert_true(physical_equal(value.save_reader().unwrap(), reader))
  assert_true(slider.find_member("Maximum").unwrap().save_reader() is None)
  assert_true(
    context.attached_member(local_type("Grid"), "Row").unwrap().save_reader()
    is Some(_),
  )
  // The save reader is inherited with its member.
  assert_true(
    context
    .get_type(local_type("FancySlider"))
    .unwrap()
    .find_member("Value")
    .unwrap()
    .save_reader()
    is Some(_),
  )
}

///|
test "save reader without a getter" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Slider").add_member(
      "Value",
      setter=(_, _) => (),
      save_reader=_ => None,
    ),
  )
  let found = conflicts(builder)
  assert_eq(found, [SaveReaderWithoutGetter(local_type("Slider"), "Value")])
  assert_true(found[0].message().contains("Slider"))
  assert_true(found[0].message().contains("Value"))
}

///|
test "dependency on a missing member" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Slider")
      .add_member("Value", depends_on=["Maximum"])
      .add_member("Minimum")
      .add_member("Step", depends_on=["Minimum", "Missing"]),
    )
    .build()
  let slider = context.get_type(local_type("Slider")).unwrap()
  assert_eq(slider.find_member("Value").unwrap().depends_on.length(), 0)
  assert_eq(slider.find_member("Step").unwrap().depends_on.iter().collect(), [
    "Minimum",
  ])
}

///|
test "constructor argument lookup" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Size")
      .add_member(
        "Width",
        value_type=@schema.double_type,
        constructor_argument="width",
      )
      .add_member("Height", value_type=@schema.double_type),
    )
    .build()
  let size = context.get_type(local_type("Size")).unwrap()
  assert_eq(
    size.find_member("Width").unwrap().constructor_argument,
    Some("width"),
  )
  assert_eq(size.find_member("Height").unwrap().constructor_argument, None)
}

///|
let color_descriptor : @schema.InstanceDescriber = _ => {
  factory_method: Some((local_type("Color"), "FromHsv")),
  arguments: [Double(0.0), Double(1.0), Double(1.0)],
  complete: true,
}

///|
test "instance descriptors and attached member stores" {
  let store : @schema.AttachedMemberStore = _ => {
    [(Attached(owner=local_type("Grid"), name="Row"), Int(1))]
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Color")
      .instance_descriptor(color_descriptor)
      .attached_member_store(store)
      .add_factory_method(
        "FromRgb",
        [
          param("r", @schema.double_type),
          param("g", @schema.double_type),
          param("b", @schema.double_type),
        ],
        (_, _) => String("rgb"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "NamedColor",
        base_type=local_type("Color"),
      ),
    )
    .build()
  let color = context.get_type(local_type("Color")).unwrap()
  let named = context.get_type(local_type("NamedColor")).unwrap()
  assert_true(
    physical_equal(named.instance_descriptor().unwrap(), color_descriptor),
  )
  assert_true(physical_equal(named.attached_member_store().unwrap(), store))
  assert_eq(
    named.attached_member_store().unwrap()(handle_of("Color")).length(),
    1,
  )
  // The descriptor names a factory method that Color does not have.
  let descriptor = color.instance_descriptor().unwrap()(handle_of("Color"))
  let error = try context.descriptor_constructor(color, descriptor) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard error is Some(InvalidDescriptor(type_name~, factory_method~) as e) else {
    fail("the descriptor was accepted")
  }
  assert_eq(type_name, local_type("Color"))
  assert_eq(factory_method, Some((local_type("Color"), "FromHsv")))
  assert_true(e.message().contains("Color"))
  assert_true(e.message().contains("no valid constructor or method"))
  // A descriptor that names a registered factory method selects it.
  let rgb = context.descriptor_constructor(color, {
    factory_method: Some((local_type("Color"), "FromRgb")),
    arguments: [Double(1.0), Double(0.5), Double(0.5)],
    complete: true,
  })
  assert_eq(rgb.factory_method, Some("FromRgb"))
}

///|
/// The error of the descriptor of `Pen`, or `None` when it selects a constructor.
fn pen_descriptor_error(
  factory_method : (@nodes.XamlTypeName, String)?,
  arguments : Array[@nodes.XamlValue],
) -> @schema.ArgumentsError? raise {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Pen")
      .add_constructor(
        [
          param("brush", @schema.string_type),
          param("width", @schema.double_type),
        ],
        (_, _) => Null,
      )
      .add_constructor([param("width", @schema.double_type)], (_, _) => Null)
      .add_constructor([param("any", @schema.object_type)], (_, _) => Null),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Pens").add_factory_method(
        "Dashed",
        [param("width", @schema.double_type)],
        (_, _) => Null,
      ),
    )
    .build()
  let pen = context.get_type(local_type("Pen")).unwrap()
  try
    context.descriptor_constructor(pen, {
      factory_method,
      arguments: ReadOnlyArray::from_array(arguments),
      complete: true,
    })
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "factory method of another type" {
  let pens = local_type("Pens")
  assert_eq(pen_descriptor_error(Some((pens, "Dashed")), [Double(1.0)]), None)
  let error = pen_descriptor_error(Some((local_type("Pen"), "Dashed")), [
    Double(1.0),
  ])
  assert_eq(
    error,
    Some(
      InvalidDescriptor(
        type_name=local_type("Pen"),
        factory_method=Some((local_type("Pen"), "Dashed")),
      ),
    ),
  )
  // A type that is not registered has no factory method.
  let missing = Some((local_type("Missing"), "Dashed"))
  assert_true(pen_descriptor_error(missing, []) is Some(InvalidDescriptor(..)))
}

///|
test "descriptor with the wrong number of arguments" {
  let error = pen_descriptor_error(Some((local_type("Pens"), "Dashed")), [])
  assert_eq(
    error,
    Some(
      WrongDescriptorArgumentCount(
        type_name=local_type("Pen"),
        factory_method=Some((local_type("Pens"), "Dashed")),
        count=0,
      ),
    ),
  )
  let message = error.unwrap().message()
  assert_true(message.contains("Pen"))
  assert_true(message.contains("the wrong number of arguments"))
  assert_true(
    pen_descriptor_error(None, [Null, Null, Null])
    is Some(WrongDescriptorArgumentCount(factory_method=None, count=3, ..)),
  )
}

///|
test "descriptor argument of the wrong type" {
  // The string fits, the Int32 would fit only by widening.
  let error = pen_descriptor_error(None, [String("red"), Int(2)])
  assert_eq(
    error,
    Some(
      WrongDescriptorArgumentType(
        type_name=local_type("Pen"),
        factory_method=None,
        argument_type=Some(@schema.int32_type),
        parameter_type=@schema.double_type,
      ),
    ),
  )
  let message = error.unwrap().message()
  assert_true(message.contains("Pen"))
  assert_true(message.contains("Int32"))
  assert_true(message.contains("Double"))
  // Null is no value of a value type.
  let error = pen_descriptor_error(None, [Null, Null])
  assert_true(
    error is Some(WrongDescriptorArgumentType(argument_type=None, ..)),
  )
  assert_true(error.unwrap().message().contains("null"))
}

///|
test "descriptor selects the most specific constructor" {
  // `x:Object` fits each argument too.
  assert_eq(pen_descriptor_error(None, [Double(1.0)]), None)
  assert_eq(pen_descriptor_error(None, [Int(1)]), None)
}

///|
test "duplicate full name" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new_clr("MyApp", "MyApp", "MainPage"))
    .add_type(
      @schema.XamlTypeDefinition::new("urn:app", "MainPage").clr_namespace(
        "MyApp", "MyApp",
      ),
    )
  let found = conflicts(builder)
  assert_eq(found.length(), 1)
  let message = found[0].message()
  assert_true(message.contains("MyApp.MainPage"))
  assert_true(message.contains("scope MyApp"))
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:app", "MainPage").clr_namespace(
        "MyApp", "MyApp.Pages",
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new("urn:app", "Other"))
    .build()
  assert_eq(
    context.lookup_type("urn:app", "MainPage").unwrap().full_name(),
    Some("MyApp.Pages.MainPage"),
  )
  assert_eq(context.lookup_type("urn:app", "Other").unwrap().full_name(), None)
}

///|
test "full names of generic types" {
  let box = (argument : @nodes.XamlTypeName) => {
    @nodes.XamlTypeName::new("urn:app", "Box", type_arguments=[argument])
  }
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:app", "Box", type_parameters=["T"]).clr_namespace(
        "MyApp", "MyApp",
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        "urn:app",
        "IntBox",
        base_type=box(@schema.int32_type),
      ).clr_namespace("MyApp", "MyApp"),
    )
    .build()
  let closed = context.get_type(box(@schema.int32_type)).unwrap()
  assert_eq(closed.full_name(), None)
  // A type that derives from one is not generic itself.
  assert_eq(
    context.lookup_type("urn:app", "IntBox").unwrap().full_name(),
    Some("MyApp.IntBox"),
  )
}

///|
fn handle_of(name : String) -> @nodes.XamlObject {
  object_key.wrap(local_type(name), name)
}
