// Random graphs that a document can hold by the way in which they are made: each of them is the same graph after saving
// and parsing.
//
// An object is made in the place that holds it, and every other place that has it gets it when all objects are there.
// Such a place takes only an object that a name can reach and that is there in time:
//
// - An object in a name scope has references from this scope and from the scopes in it.
// - Construction arguments, the items of an array and a key are needed before the object, the array or the entry is
//   there. What one of these has in it is shared only within it. The exception is an earlier item of the list that
//   holds the object, which the list already has.

///|
/// A name scope of the saved document.
priv struct TripScope {
  /// How many scopes are around it. Names have it, so that no name hides another one.
  depth : Int32
  mut named : Int32
}

///|
/// How the objects of a region are shared.
priv enum Sharing {
  /// Every place can have every object.
  Free
  /// No object has itself in it, as in construction arguments.
  Acyclic
  /// No object is shared, because nothing can have a name before the name scope is there.
  Nameless
}

///|
/// The part of a graph in which objects are shared.
priv struct Region {
  scope : TripScope
  objects : Array[@nodes.XamlValue]
  /// The region around a name scope, whose objects can be used in the scope.
  outer : Region?
  sharing : Sharing
}

///|
/// A region in the name scope of `self` that shares nothing with the places around it.
fn Region::closed(self : Region, sharing~ : Sharing = self.sharing) -> Region {
  { scope: self.scope, objects: [], outer: None, sharing, }
}

///|
/// The region of a name scope in `self`.
fn Region::inner_scope(self : Region) -> Region {
  let scope = { depth: self.scope.depth + 1, named: 0, }
  { scope, objects: [], outer: Some(self), sharing: self.sharing, }
}

///|
/// The objects of the region and of those around it.
fn Region::all(self : Region) -> Array[@nodes.XamlValue] {
  let objects = []
  for next = Some(self) {
    guard next is Some(region) else { break objects }
    objects.append(region.objects)
    continue region.outer
  }
}

///|
/// A random graph while it is made.
priv struct Trip {
  state : Ref[UInt32]
  mode : @xaml.WriterMode
  /// How many objects can still be made.
  mut budget : Int32
  /// The places that get an object of their region in the end.
  open : Array[(Region, (@nodes.XamlValue) -> Unit)]
  /// How many objects have a name that looks like a generated one.
  mut referenced : Int32
}

///|
fn Trip::chance(self : Trip, one_in : Int32) -> Bool {
  random(self.state, one_in) == 0
}

///|
fn[T] Trip::pick(self : Trip, choices : ArrayView[T]) -> T {
  choices[random(self.state, choices.length())]
}

///|
/// The type of a member `Value` whose type is the argument of its type.
fn box_type(argument : @nodes.XamlTypeName) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, "Box", type_arguments=[argument])
}

///|
let dial_type : @nodes.XamlTypeName = @nodes.XamlTypeName::new(
  "clr-namespace:Company;assembly=lib", "Dial",
)

///|
let workshop_type : @nodes.XamlTypeName = @nodes.XamlTypeName::new(
  "clr-namespace:Company;assembly=lib", "Workshop",
)

///|
/// A type that only a factory method of its own creates. Its members are those of `trip_arguments`.
fn vial_type(argument : @nodes.XamlTypeName) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(ui, "Vial", type_arguments=[argument])
}

///|
fn vial_definition() -> @schema.XamlTypeDefinition {
  let members = trip_arguments["Vial"]
  let definition = @schema.XamlTypeDefinition::new(ui, "Vial", type_parameters=[
      "T",
    ]).object_key(element_key)
    |> with_arguments(members)
    |> with_store
  definition
  .add_factory_method("Make", parameters_of(members), (types, arguments) => {
    let values = members.mapi((i, entry) => (entry.0, arguments[i]))
    new_element(vial_type(types[0]), values~)
  })
  .instance_descriptor(target => {
    let factory_method = (target.type_name(), "Make")
    described_by(members.map(entry => entry.0), factory_method~)(target)
  })
}

///|
/// The key that a `Badge` has in its hidden `x:Key` alias. Another `Badge` has another one.
fn badge_key(badge : @fixtures.Element) -> @nodes.XamlValue {
  String("badge \{badge.id}")
}

///|
/// The only object of the type `Shade`, which a converter writes as `{x:Static Shade.Dark}`.
let dark : @nodes.XamlValue = ui_element("Shade", [])

///|
let ring_members : Array[(String, @nodes.XamlTypeName)] = [
  ("Title", @schema.string_type),
  ("Width", @schema.double_type),
  ("Body", @schema.object_type),
]

///|
/// The type `Ring`, which a converter writes as the markup extension `MakeRingExtension`, and that extension. It gives a new
/// ring each time, so a ring is not shared.
fn ring_types() -> Array[@schema.XamlTypeDefinition] {
  let extension = ui_type("MakeRingExtension")
  let copy = (target : @nodes.XamlObject, type_ : @nodes.XamlTypeName) => {
    let { values, .. } = element_of(target)
    new_element(type_, values=values.iter().collect())
  }
  let converter = @schema.TypeConverter::new(
    can_convert_from=(_, _) => false,
    convert_from=(_, _) => raise @schema.ValueError("not used"),
    can_convert_to=(_, destination) => destination is MarkupExtension,
    convert_to=(_, value, _) => {
      guard value is Object(target) else { fail("no ring") }
      copy(target, extension)
    },
  )
  [
    kept_type(ui_type("Ring"), [], type_converter=converter),
    saved_type(extension, ring_members).markup_extension((target, _) => {
      copy(target, ui_type("Ring"))
    }),
  ]
}

///|
/// The members of `Sample`, one for each type of value.
let sample_members : Array[(String, @nodes.XamlTypeName)] = [
  ("Flag", @schema.boolean_type),
  ("Tiny", @schema.byte_type),
  ("Short", @schema.int16_type),
  ("Number", @schema.int32_type),
  ("Long", @schema.int64_type),
  ("Single", @schema.single_type),
  ("Double", @schema.double_type),
  ("Decimal", @schema.decimal_type),
  ("Letter", @schema.char_type),
  ("Text", @schema.string_type),
  ("Span", @schema.time_span_type),
  ("Link", @schema.uri_type),
  ("Kind", @schema.type_value_type),
  ("Level", ui_type("Level")),
  ("Spot", ui_type("Point")),
  ("Any", @schema.object_type),
]

///|
/// The arguments of the constructors and of the factory methods, by type.
let trip_arguments : Map[String, Array[(String, @nodes.XamlTypeName)]] = {
  "Frame": [("Title", @schema.string_type), ("Body", @schema.object_type)],
  "Sheet": [("Body", @schema.object_type), ("Number", @schema.int32_type)],
  "Pen": [("Brush", @schema.object_type)],
  "MadePen": [("Brush", @schema.object_type)],
  "Tint": [("Title", @schema.string_type), ("Body", @schema.object_type)],
  "Paint": [("Title", @schema.string_type), ("Body", @schema.object_type)],
  "Vial": [("Number", @schema.int32_type), ("Body", @schema.object_type)],
  "Tagged": [("Name", @schema.string_type), ("Body", @schema.object_type)],
}

///|
fn trip_types() -> Array[@schema.XamlTypeDefinition] {
  let object = @schema.object_type
  let string = @schema.string_type
  let containers = [("Items", "ItemList"), ("Table", "Lookup")]
  // Add settable containers. A new object has in them what `initial` gives for their types.
  let with_containers = (
    definition : @schema.XamlTypeDefinition,
    name : String,
    initial : (@nodes.XamlTypeName) -> @nodes.XamlValue,
  ) => {
    for entry in containers {
      ignore(
        definition.add_member(
          entry.0,
          value_type=ui_type(entry.1),
          getter=kept_getter(entry.0),
          setter=kept_setter(entry.0),
        ),
      )
    }
    definition.add_constructor([], (_, _) => {
      let values = containers.map(entry => (entry.0, initial(ui_type(entry.1))))
      new_element(ui_type(name), values~)
    })
  }
  let panel = (name : String, children : String) => {
    let definition = kept_type(
      ui_type(name),
      [
        ("Name", string),
        ("Child", object),
        ("Next", object),
        ("Text", string),
        ("Number", @schema.int32_type),
      ],
      content="Children",
    )
    with_containers(definition, name, type_ => new_element(type_)).aliased_member(
      Name,
      "Name",
    )
    |> with_container("Children", ui_type(children))
    |> with_container("Resources", ui_type("Lookup"))
    |> with_store
  }
  // `Frame` and the name scope `Sheet` have members that name their arguments, and the others have descriptors.
  let made = (name : String, members : Array[(String, @nodes.XamlTypeName)]) => {
    kept_type(ui_type(name), members)
    |> with_arguments(trip_arguments[name])
    |> with_store
  }
  let maker = (name : String) => {
    element_maker(ui_type(name), trip_arguments[name])
  }
  let more = [
    ("Next", object),
    ("Text", string),
    ("Items", ui_type("ItemList")),
  ]
  let frame = made("Frame", more)
    |> with_constructor("Frame", trip_arguments["Frame"])
  // The constructor takes the name, which saving and loading can also set.
  let tagged = (kept_type(ui_type("Tagged"), more)
    |> with_arguments([("Body", object)])
    |> with_constructor("Tagged", trip_arguments["Tagged"]))
    .add_member(
      "Name",
      value_type=string,
      constructor_argument="name",
      getter=kept_getter("Name"),
      setter=kept_setter("Name"),
    )
    .aliased_member(Name, "Name")
  let sheet = made("Sheet", more)
    |> with_constructor("Sheet", trip_arguments["Sheet"])
    |> as_scope
  let pen = with_constructor(made("Pen", more), "Pen", trip_arguments["Pen"]).instance_descriptor(
    described_by(["Brush"], complete=false),
  )
  let made_pen = made("MadePen", more)
    .add_factory_method(
      "Make",
      parameters_of(trip_arguments["MadePen"]),
      maker("MadePen"),
    )
    .instance_descriptor(
      described_by(
        ["Brush"],
        complete=false,
        factory_method=(ui_type("MadePen"), "Make"),
      ),
    )
  let tint = made("Tint", []).instance_descriptor(
    described_by(["Title", "Body"], factory_method=(ui_type("Palette"), "Mix")),
  )
  let palette = @schema.XamlTypeDefinition::new(ui, "Palette").add_factory_method(
    "Mix",
    parameters_of(trip_arguments["Tint"]),
    maker("Tint"),
  )
  let paint = made("Paint", []).instance_descriptor(
    described_by(["Title", "Body"], factory_method=(workshop_type, "Mix")),
  )
  let workshop = @schema.XamlTypeDefinition::new_clr(
    "lib", "Company", "Workshop",
  ).add_factory_method(
    "Mix",
    parameters_of(trip_arguments["Paint"]),
    maker("Paint"),
  )
  let badge = saved_type(ui_type("Badge"), [("Next", object)])
    .add_member(
      "Id",
      value_type=string,
      getter=target => badge_key(element_of(target)),
      setter=(_, _) => (),
      visibility=Hidden,
    )
    .aliased_member(Key, "Id")
  // The setter of `Current` takes no more than `Maximum`.
  let slider = saved_type(ui_type("Slider"), [("Maximum", @schema.double_type)]).add_member(
    "Current",
    value_type=@schema.double_type,
    depends_on=["Maximum"],
    getter=kept_getter("Current"),
    setter=(target, value) => {
      let { values, .. } = element_of(target)
      let maximum = values.get("Maximum").unwrap_or(Double(0.0))
      values["Current"] = match (value, maximum) {
        (Double(value), Double(maximum)) =>
          Double(if value > maximum { maximum } else { value })
        _ => raise @schema.ValueError("no numbers")
      }
    },
    default_value=Null,
  )
  let shade = kept_type(
    ui_type("Shade"),
    [],
    type_converter=@schema.TypeConverter::new(
      can_convert_from=(_, _) => false,
      convert_from=(_, _) => raise @schema.ValueError("not used"),
      can_convert_to=(_, destination) => destination is MarkupExtension,
      convert_to=(services, _, _) => {
        guard services.schema_context.get_type(@schema.static_extension_type)
          is Some(type_) &&
          type_.positional_signature(1) is Some(signature) else {
          raise @schema.ValueError("no x:Static")
        }
        let extension = signature.invoke([], [String("Dark")])
        guard extension is Object(target) &&
          type_.find_member("MemberType") is Some(member_) &&
          member_.setter() is Some(set) else {
          raise @schema.ValueError("no MemberType")
        }
        set(target, @schema.type_value(ui_type("Shade")))
        extension
      },
    ),
  ).add_static_member("Dark", value=dark)
  let box = @schema.XamlTypeDefinition::new(ui, "Box", type_parameters=["T"])
    .object_key(element_key)
    .add_constructor([], (arguments, _) => new_element(box_type(arguments[0])))
    .add_member(
      "Value",
      value_type=@schema.type_parameter("T"),
      getter=kept_getter("Value"),
      setter=kept_setter("Value"),
    )
  let grid = @schema.XamlTypeDefinition::new(ui, "Grid")
  for
    entry in [("Row", @schema.int32_type), ("Title", string), ("Extra", object)] {
    let (name, value_type) = entry
    ignore(
      grid.add_attached_member(
        name,
        value_type~,
        getter=stored_value(name),
        setter=store_value(name),
      ),
    )
  }
  [
    panel("Panel", "ItemList"),
    panel("Stack", "ScopeList"),
    as_scope(panel("Card", "ItemList")),
    // A new `Bin` has no containers, and those of a new `Kit` are not empty.
    with_containers(
      kept_type(ui_type("Bin"), [("Text", string)], content="Items"),
      "Bin",
      _ => Null,
    ),
    with_containers(kept_type(ui_type("Kit"), [("Text", string)]), "Kit", type_ => {
      new_element(type_, entries=[(Null, String("spare"))])
    }),
    saved_type(
      ui_type("Plain"),
      [("Child", object), ("Next", object), ("Text", string)],
      content="Child",
    ),
    saved_type(
      ui_type("Note"),
      [("Text", string), ("Lang", string), ("Next", object)],
      content="Text",
    ).aliased_member(Lang, "Lang"),
    saved_type(ui_type("Sample"), sample_members),
    saved_type(dial_type, [("Next", object), ("Text", string)]),
    @schema.XamlTypeDefinition::new(ui, "Level").enumeration(Int32, [
      ("Low", 0L),
      ("High", 5L),
    ]),
    saved_type(ui_type("Entry"), [("Id", object), ("Next", object)]).aliased_member(
      Key,
      "Id",
    ),
    box,
    slider,
    shade,
    frame,
    tagged,
    sheet,
    pen,
    made_pen,
    tint,
    palette,
    paint,
    workshop,
    vial_definition(),
    badge,
    grid,
    saved_type(
      point_type(),
      [("X", @schema.double_type), ("Y", @schema.double_type)],
      type_converter=point_converter(separator=" "),
    )
    |> with_store,
    saved_list(ui_type("ItemList")),
    as_scope(saved_list(ui_type("ScopeList"))),
    saved_list(ui_type("Words"), item=string),
    saved_dictionary(ui_type("Lookup")),
    saved_dictionary(ui_type("Numbered"), key=@schema.int32_type),
    saved_dictionary(ui_type("Worded"), key=string),
    // The extension gives itself, so it is like every other object.
    as_extension(
      saved_type(ui_type("MarkExtension"), [("Body", object), ("Text", string)]),
    ),
    ..ring_types(),
  ]
}

///|
/// A text of characters that XML, markup extensions or white space handling treat in their own way. The mode
/// `SystemXaml` can write most of them only as an attribute.
fn Trip::text(self : Trip, is_attribute~ : Bool = false) -> String {
  if self.mode is SystemXaml && !is_attribute {
    let parts = ["a", "{", "}", "'", "\"", "\\", "&", "<", "]]>", "é", "="]
    return Array::makei(1 + random(self.state, 4), _ => self.pick(parts)).join(
      "",
    )
  }
  let parts = [
    " ", " ", "\t", "\n", "\r", "\r\n", "{", "}", "{}", ",", "=", "'", "\"", "\\",
    "&", "<", ">", "]]>", "a", "b", "x:Null", "1", ".", "\u{A0}", "\u{85}", "\u{2028}",
    "é", "\u{1F600}", "\u{200B}", "&#10;", "<!--", "__ReferenceID0",
  ]
  Array::makei(random(self.state, 6), _ => self.pick(parts)).join("")
}

///|
fn Trip::type_name(self : Trip) -> @nodes.XamlTypeName {
  self.pick([
    ui_type("Panel"),
    ui_type("Level"),
    dial_type,
    @schema.string_type,
    @schema.object_type,
    box_type(@schema.int32_type),
    box_type(box_type(dial_type)),
  ])
}

///|
/// A random number of up to 64 bits.
fn Trip::wide(self : Trip) -> Int64 {
  let mut number = 0L
  for _ in 0..<(1 + random(self.state, 4)) {
    number = (number << 16) + random(self.state, 65536).to_int64()
  }
  if self.chance(2) {
    -number
  } else {
    number
  }
}

///|
/// A value of the type of a member of `Sample`. It is null for a member that takes every object.
fn Trip::value_of(
  self : Trip,
  type_ : @nodes.XamlTypeName,
  is_attribute~ : Bool = false,
) -> @nodes.XamlValue raise {
  match type_.name {
    "Boolean" => Bool(self.chance(2))
    "Byte" => Byte(random(self.state, 256).to_byte())
    "Int16" => Int16(Int16::from_int(random(self.state, 65536) - 32768))
    "Int32" => Int(self.wide().to_int())
    "Int64" => Int64(self.pick([self.wide(), @int64.MIN_VALUE]))
    "Single" => {
      let number = Float::from_double(self.wide().to_double() / 1024.0)
      Single(self.pick([number, 0.1, @float.infinity, -0.0]))
    }
    "Double" => {
      let number = self.wide().to_double() / 1024.0
      Double(
        self.pick([number, 0.1, 1.0e300, 5.0e-324, @double.neg_infinity, -0.0]),
      )
    }
    "Decimal" => {
      let coefficient = @bigint.BigInt::from_int64(self.wide())
      @schema.decimal_value(
        @schema.XamlDecimal::new(coefficient, random(self.state, 29)),
      )
    }
    "Char" => {
      let letters = if is_attribute || self.mode is RoundTrip {
        " \t\r\n{'\"<&aé\u{85}"
      } else {
        "{'\"<&aé"
      }
      Char(letters.unsafe_get(random(self.state, letters.length())))
    }
    "String" => String(self.text(is_attribute~))
    "TimeSpan" =>
      @schema.time_span_value(@schema.XamlTimeSpan::new(self.wide()))
    "Uri" => {
      let texts = [
        "http://example.org/a?b={c}&d=e#f", "a b/ü", "../up", "{x:Null}",
      ]
      if is_attribute {
        texts.push("")
      }
      let text = self.pick(texts)
      @schema.uri_value(@schema.XamlUri::parse(text))
    }
    "Level" =>
      @schema.enum_value({ type_name: type_, bits: self.pick([0UL, 5]), })
    "Point" => point(random(self.state, 9).to_double(), -0.5)
    _ =>
      if type_ == @schema.type_value_type {
        @schema.type_value(self.type_name())
      } else {
        Null
      }
  }
}

///|
/// A value that is no object of the graph.
fn Trip::simple_value(self : Trip) -> @nodes.XamlValue raise {
  if self.chance(4) {
    String(self.text())
  } else {
    self.value_of(self.pick(sample_members).1)
  }
}

///|
/// Give the place `set` of `region` a value: a new one, or an object of the region.
fn Trip::fill(
  self : Trip,
  region : Region,
  depth : Int32,
  set : (@nodes.XamlValue) -> Unit,
) -> Unit raise {
  let is_shared = self.chance(3)
  match region.sharing {
    Free if is_shared => self.open.push((region, set))
    Acyclic if is_shared && !region.all().is_empty() =>
      set(self.pick(region.all()))
    _ => set(self.value(region, depth))
  }
}

///|
/// A new value.
fn Trip::value(
  self : Trip,
  region : Region,
  depth : Int32,
) -> @nodes.XamlValue raise {
  match random(self.state, 13) {
    0 | 1 => self.simple_value()
    2 => dark
    3 => {
      let attached = [
        ("Row", self.value_of(@schema.int32_type)),
        ("Extra", self.simple_value()),
      ]
      with_attached("Point", attached[random(self.state, 3):].to_owned(), values=[
        ("X", Double(1.5)),
        ("Y", Double(-2.0)),
      ])
    }
    4 if depth < 6 => {
      let inner = region.closed()
      let items = []
      for _ in 0..<random(self.state, 4) {
        items.push(self.value(inner, depth + 1))
      }
      if self.chance(3) {
        @nodes.XamlValue::list(items)
      } else {
        @schema.array_value(@schema.XamlArray::new(@schema.object_type, items))
      }
    }
    5 => {
      let type_ = self.pick([
        @schema.string_type,
        @schema.int32_type,
        ui_type("Point"),
        ui_type("Level"),
      ])
      let items = []
      for _ in 0..<random(self.state, 4) {
        items.push(self.value_of(type_))
      }
      @schema.array_value(@schema.XamlArray::new(type_, items))
    }
    6 if depth < 6 =>
      ui_element("Ring", [
        ("Title", String("a\{self.text()}")),
        ("Width", self.value_of(@schema.double_type, is_attribute=true)),
        ("Body", self.argument(self.value(region.closed(), depth + 1))),
      ])
    _ if depth < 6 && self.budget > 0 => self.object(region, depth)
    _ => self.simple_value()
  }
}

///|
/// `value` for a member of a markup extension. The mode `SystemXaml` writes a text that starts with `{` as an extension in
/// the braces, as System.Xaml does.
fn Trip::argument(self : Trip, value : @nodes.XamlValue) -> @nodes.XamlValue {
  match value {
    String(text) if self.mode is SystemXaml && text.has_prefix("{") =>
      String("a\{text}")
    _ => value
  }
}

///|
/// The name of an object of `region`. Null and the empty text are no name.
fn Trip::name_in(self : Trip, region : Region) -> @nodes.XamlValue {
  let { scope, sharing, .. } = region
  if !(sharing is Nameless) && self.chance(3) {
    if self.chance(3) {
      // Loading a document with generated names gives such names.
      self.referenced += 1
      return String("__ReferenceID\{self.referenced - 1}")
    }
    scope.named += 1
    String("d\{scope.depth}_\{scope.named}")
  } else if self.chance(4) {
    String("")
  } else {
    Null
  }
}

///|
/// A new object of a random type in `region`.
fn Trip::object(
  self : Trip,
  region : Region,
  depth : Int32,
) -> @nodes.XamlValue raise {
  self.budget -= 1
  let type_ = self.pick([
    "Panel", "Panel", "Panel", "Stack", "Stack", "Card", "Card", "Plain", "Plain",
    "Note", "Sample", "Dial", "Entry", "Box", "Slider", "Frame", "Tagged", "Sheet",
    "Pen", "MadePen", "Tint", "ItemList", "ScopeList", "Words", "Lookup", "Numbered",
    "Worded", "MarkExtension", "Bin", "Kit", "Badge", "Paint", "Vial",
  ])
  let object = new_element(
    match type_ {
      "Dial" => dial_type
      "Box" => box_type(@schema.object_type)
      "Vial" => vial_type(self.type_name())
      _ => ui_type(type_)
    },
  )
  // In the mode `SystemXaml` the name of an object with arguments is in an element, which is not allowed.
  let is_shared = self.mode is RoundTrip || !trip_arguments.contains(type_)
  if region.sharing is Free && is_shared {
    region.objects.push(object)
  }
  let { values, attached, .. } = element(object)
  let is_scope = type_ is ("Card" | "Sheet" | "ScopeList")
  let inside = if is_scope { region.inner_scope() } else { region }
  let with_object = (name : String) => {
    if self.chance(2) {
      self.fill(inside, depth + 1, value => values[name] = value)
    }
  }
  let with_text = (name : String, is_attribute : Bool) => {
    if self.chance(2) {
      values[name] = String(self.text(is_attribute~))
    }
  }
  let container = (name : String, type_ : String, region : Region) => {
    let container = ui_element(type_, [])
    values[name] = container
    self.fill_container(element(container), region, depth)
    container
  }
  let with_settable = (name : String, type_ : String, one_in : Int32) => {
    if self.chance(one_in) {
      inside.objects.push(container(name, type_, inside))
    }
  }
  match type_ {
    "Panel" | "Stack" | "Card" => {
      values["Name"] = self.name_in(region)
      with_object("Child")
      with_object("Next")
      with_text("Text", true)
      with_settable("Items", "ItemList", 3)
      with_settable("Table", "Lookup", 3)
      if type_ == "Stack" {
        ignore(container("Children", "ScopeList", inside.inner_scope()))
      } else {
        ignore(container("Children", "ItemList", inside))
      }
      if self.chance(3) {
        ignore(container("Resources", "Lookup", inside))
      }
    }
    "Bin" | "Kit" => {
      with_text("Text", true)
      with_settable("Items", "ItemList", 2)
      with_settable("Table", "Lookup", 2)
    }
    "Badge" => with_object("Next")
    "Plain" => {
      with_object("Child")
      with_object("Next")
      with_text("Text", true)
    }
    "Note" => {
      with_text("Text", false)
      with_object("Next")
      if self.chance(2) {
        values["Lang"] = String("de")
      }
    }
    "Sample" =>
      for entry in sample_members {
        if self.chance(2) {
          values[entry.0] = self.value_of(entry.1, is_attribute=true)
        }
      }
    "Dial" => {
      with_object("Next")
      with_text("Text", true)
    }
    "Entry" => {
      values["Id"] = self.simple_value()
      with_object("Next")
    }
    "Box" => with_object("Value")
    // The value of an extension comes after all that is in it, so nothing in it can have the extension.
    "MarkExtension" => {
      values["Body"] = self.argument(self.value(region.closed(), depth + 1))
      if self.chance(2) {
        values["Text"] = self.argument(String(self.text()))
      }
    }
    "Slider" => {
      let maximum = random(self.state, 100)
      values["Maximum"] = Double(maximum.to_double())
      values["Current"] = Double(random(self.state, maximum + 1).to_double())
    }
    "Frame"
    | "Tagged"
    | "Sheet"
    | "Pen"
    | "MadePen"
    | "Tint"
    | "Paint"
    | "Vial" => {
      let closed = inside.closed(
        sharing=if is_scope { Nameless } else { arguments_sharing(region) },
      )
      for entry in trip_arguments[type_] {
        let (name, type_) = entry
        values[name] = if type_ == @schema.object_type {
          self.value(closed, depth + 1)
        } else if name == "Name" {
          self.name_in(region)
        } else {
          self.value_of(type_)
        }
      }
      if !(type_ is ("Tint" | "Paint" | "Vial")) {
        with_object("Next")
        with_text("Text", false)
        with_settable("Items", "ItemList", 4)
      }
    }
    _ => self.fill_container(element(object), inside, depth)
  }
  if type_ is ("Panel" | "Card" | "Frame" | "Pen" | "Tint") && self.chance(3) {
    attached.push((attached_name("Title"), String(self.text())))
    if self.chance(2) {
      attached.push((attached_name("Extra"), Null))
      self.fill(inside, depth + 1, value => {
        attached[1] = (attached_name("Extra"), value)
      })
    }
  }
  // An object that comes later does not have this one in it.
  if region.sharing is Acyclic && is_shared {
    region.objects.push(object)
  }
  object
}

///|
/// The sharing in the construction arguments of an object of `region`.
fn arguments_sharing(region : Region) -> Sharing {
  if region.sharing is Nameless {
    Nameless
  } else {
    Acyclic
  }
}

///|
/// Give a container its contents, which are in `region`.
fn Trip::fill_container(
  self : Trip,
  container : @fixtures.Element,
  region : Region,
  depth : Int32,
) -> Unit raise {
  let { type_name: { name: type_, .. }, items, .. } = container
  // The items that arguments of later items share.
  let pinned = []
  for i in 0..<random(self.state, 4) {
    items.push((Null, Null))
    let set = (value : @nodes.XamlValue) => items[i] = (items[i].0, value)
    match type_ {
      "ItemList" | "ScopeList" =>
        if self.budget > 0 && !(region.sharing is Nameless) && self.chance(5) {
          let closed = region.closed(sharing=Acyclic)
          set(self.object(closed, depth + 1))
          if closed.objects.contains(items[i].1) {
            pinned.push(items[i].1)
          }
        } else if !pinned.is_empty() && self.chance(2) {
          let type_ = self.pick(["Pen", "MadePen"])
          set(ui_element(type_, [("Brush", self.pick(pinned))]))
        } else {
          self.fill(region, depth + 1, set)
        }
      "Words" => set(String(self.text()))
      _ => {
        self.fill(region, depth + 1, set)
        // An empty text with a key in an element beside it is no text.
        if items[i].1 == String("") {
          set(Null)
        }
        let value = items[i].1
        let key = match type_ {
          "Lookup" | "Worded" if value is Object(handle) &&
            handle.type_name().name == "Badge" &&
            self.chance(2) => badge_key(element_of(handle))
          "Numbered" => self.value_of(@schema.int32_type)
          "Worded" => String(self.text())
          _ =>
            match value {
              Object(handle) if handle.type_name().name == "Entry" &&
                self.chance(2) => element_of(handle).values["Id"]
              // The names of a key belong to the name scope that the entry is.
              Object(handle) if self.chance(2) => {
                let is_scope = handle.type_name().name
                  is ("Card" | "Sheet" | "ScopeList")
                let sharing = if is_scope { Nameless } else { region.sharing }
                self.value(region.closed(sharing~), depth + 1)
              }
              _ => self.simple_value()
            }
        }
        items[i] = (key, value)
      }
    }
  }
}

///|
/// A random graph that each document of `mode` can hold.
fn random_graph(
  seed : UInt32,
  mode : @xaml.WriterMode,
) -> @nodes.XamlValue raise {
  let state = Ref(seed)
  let trip = {
    state,
    mode,
    budget: 1 + random(state, 25),
    open: [],
    referenced: 0,
  }
  let root = trip.object(
    { scope: { depth: 0, named: 0, }, objects: [], outer: None, sharing: Free, },
    0,
  )
  for place in trip.open {
    let (region, set) = place
    let objects = region.all()
    set(if objects.is_empty() { Null } else { trip.pick(objects) })
  }
  root
}

///|
/// How many graphs and documents each mode gets in the tests.
let trips : UInt32 = 700

///|
test "random graphs" {
  let context = saved_context(trip_types())
  for mode in modes {
    let mut with_references = 0U
    let mut with_extensions = 0U
    for seed in 1U..<=trips {
      let graph = random_graph(seed, mode)
      let text = saved_and_parsed(context, graph, mode, "seed \{seed}")
      if text.contains("x:Reference") {
        with_references += 1
      }
      if text.contains("MakeRing") {
        with_extensions += 1
      }
    }
    assert_true(with_references > trips / 3)
    assert_true(with_extensions > trips / 10)
  }
}
