// Two documents that use the whole language. .NET 10 loads `garden` as the graph `garden_outline` and calls the same
// functions in the same order (checked with `XamlXmlReader` and `XamlObjectWriter`). `extras` has what System.Xaml does not know.

///|
/// The document of a garden.
let garden : String =
  #|<?xml version="1.0" encoding="utf-8"?>
  #|<!-- The root is an object of Garden.HomePage that exists already. -->
  #|<Page xmlns="urn:ui"
  #|      xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  #|      xmlns:g="clr-namespace:Garden"
  #|      xmlns:lib="clr-namespace:Garden.Tools;assembly=Garden"
  #|      xmlns:t="urn:tools"
  #|      xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
  #|      xmlns:d="http://schemas.microsoft.com/expression/blend/2008"
  #|      xmlns:v2="urn:ui-v2"
  #|      mc:Ignorable="d v2" mc:ProcessContent="d:Group"
  #|      mc:PreserveElements="d:*" mc:PreserveAttributes="d:*"
  #|      d:DesignWidth="800"
  #|      x:Class="Garden.HomePage" x:ClassModifier="internal" x:Subclass="Garden.MyPage" x:Name="page" x:Uid="home"
  #|      x:SynchronousMode="Sync" x:AsyncRecords="10" x:ConnectionId="1"
  #|      xml:lang="en" xml:base="http://example.org/garden/"
  #|      Title="The &quot;old&quot; garden" Page.Width="640" Opened="OnOpened">
  #|  <x:Members><x:Property Name="Owner" Type="x:String"/></x:Members>
  #|  <x:Code><![CDATA[ void OnOpened() { } ]]></x:Code>
  #|
  #|  <!-- Dictionaries. The key is an attribute, an element, a markup extension or a member of the object. -->
  #|  <Page.Resources>
  #|    <x:String x:Key="greeting">Welcome</x:String>
  #|    <Plant x:Key="{x:Type Plant}" Title="Any plant"/>
  #|    <Plant x:Key="{x:Static Seasons.Summer}" x:Shared="False" Title="Sunflower"/>
  #|    <Plant Title="Fern">
  #|      <x:Key><Point>1,2</Point></x:Key>
  #|    </Plant>
  #|    <Species Code="rosa" Title="Rose"/>
  #|    <x:Null x:Key="nothing"/>
  #|  </Page.Resources>
  #|  <Page.Stock>
  #|    <x:String x:Key="7">seeds</x:String>
  #|    <x:String x:Key="12">pots</x:String>
  #|  </Page.Stock>
  #|
  #|  <!-- The types of the language, in an array. -->
  #|  <Page.Tag>
  #|    <x:Array Type="x:Object">
  #|      <x:Boolean>True</x:Boolean>
  #|      <x:Byte>255</x:Byte>
  #|      <x:Char>&amp;</x:Char>
  #|      <x:Decimal>1.50</x:Decimal>
  #|      <x:Double>-2.5</x:Double>
  #|      <x:Int16>-16</x:Int16>
  #|      <x:Int32>32</x:Int32>
  #|      <x:Int64>64000000000</x:Int64>
  #|      <x:Single>0.5</x:Single>
  #|      <x:String>a string</x:String>
  #|      <x:TimeSpan>1.02:03:04</x:TimeSpan>
  #|      <x:Uri>plants/rose.html</x:Uri>
  #|    </x:Array>
  #|  </Page.Tag>
  #|
  #|  <!-- A name scope, which is in its parent before its members are set. -->
  #|  <Bed x:Name="bed" Title="North">
  #|    <Plant x:Name="oak" Title="Small oak" Next="{x:Reference birch}"/>
  #|    <Plant Title="Ivy" Next="{x:Reference oak}"/>
  #|    <Plant x:Name="tulip" Title="Tulip"/>
  #|    <Bed.Paths>
  #|      <ItemList>
  #|        <Label>gravel</Label>
  #|      </ItemList>
  #|    </Bed.Paths>
  #|  </Bed>
  #|
  #|  <!-- Text of attributes is converted to the type of the member. -->
  #|  <Plant x:Name="oak" x:FieldModifier="public" Item.Title="Oak" Height="12.5" Count="3" Age="90" Seasons="Spring, Autumn"
  #|         Spot="3,4" Kind="g:HomePage" Grid.Row="1" Mouse.Pressed="OnPressed" Next="{x:Reference birch}">
  #|    <Grid.Extra><Point>5,6</Point></Grid.Extra>
  #|  </Plant>
  #|  <Plant Name="birch" Title="{x:Null}" Age="{x:Null}" Next="{x:Reference Name=oak}">
  #|    <Plant.Count>4</Plant.Count>
  #|  </Plant>
  #|  <x:Reference>oak</x:Reference>
  #|
  #|  <!-- Markup extensions. -->
  #|  <Label Text="{}{Title}"/>
  #|  <Label Text="{lib:Join a, 'b, c', Separator=' + ',}"/>
  #|  <Label Text="{lib:Join First={lib:Join 1, 2, Separator=' '}, Second='it\'s {x}', Separator=\,}"/>
  #|  <Label Text="{t:Join a, '{t:Join b, c, Separator=&amp;}', Separator='{}{}'}"/>
  #|  <Label Text="{x:Type TypeName=List(Plant)}"/>
  #|  <Label Text="{lib:Find Plants[oak, birch], From=Beds[1, 2]}"/>
  #|  <Label Text="{lib:Address plants.html}"/>
  #|  <Label Text="{lib:TitleOf tulip}"/>
  #|  <Label Text="{Plant Title=Violet, Spot='7,8'}"/>
  #|  <Plant x:Name="tulip" Title="Late tulip"/>
  #|  <Label>
  #|    <lib:Join Separator="-">
  #|      <x:Arguments>
  #|        <x:String>x</x:String>
  #|        <x:Static Member="Plant.Weed"/>
  #|      </x:Arguments>
  #|    </lib:Join>
  #|  </Label>
  #|
  #|  <!-- Constructors, factory methods and generic types. -->
  #|  <lib:Rake Title="With arguments">
  #|    <x:Arguments>
  #|      <x:String>iron</x:String>
  #|      <x:Int32>14</x:Int32>
  #|    </x:Arguments>
  #|  </lib:Rake>
  #|  <lib:Rake x:FactoryMethod="Wooden"/>
  #|  <lib:Rake x:FactoryMethod="lib:Shop.Order" x:Arguments="bronze"/>
  #|  <Pair x:TypeArguments="x:String, x:Object" First="a">
  #|    <Pair.Second>
  #|      <List x:TypeArguments="Plant">
  #|        <Plant Title="Moss"/>
  #|      </List>
  #|    </Pair.Second>
  #|  </Pair>
  #|
  #|  <!-- White space. -->
  #|  <Text>
  #|    Water   the <Bold>roses</Bold> every
  #|    day.<Break/>
  #|    Ca<!-- no word ends here -->re for &lt;<![CDATA[<all>]]>&gt; &#x2740;<?note no text?>
  #|  </Text>
  #|  <Label xml:space="preserve"><Text>  two  spaces <Bold> here</Bold></Text></Label>
  #|
  #|  <!-- Namespaces that other ones hide. -->
  #|  <g:Label xmlns:g="urn:ui" xmlns="http://schemas.microsoft.com/winfx/2006/xaml">
  #|    <Boolean>False</Boolean>
  #|  </g:Label>
  #|
  #|  <!-- Markup compatibility. -->
  #|  <d:Sketch><Unknown/></d:Sketch>
  #|  <d:Group><Label>from a wrapper</Label></d:Group>
  #|  <Label xmlns:old="urn:ui-2019" mc:MustUnderstand="old">
  #|    <mc:AlternateContent>
  #|      <mc:Choice Requires="v2"><v2:Map/></mc:Choice>
  #|      <mc:Choice Requires="old"><old:Plant d:Hint="a" Title="from a choice" Kind="old:Label"/></mc:Choice>
  #|      <mc:Fallback><Unknown/></mc:Fallback>
  #|    </mc:AlternateContent>
  #|  </Label>
  #|  <mc:AlternateContent>
  #|    <mc:Choice Requires="v2"><v2:Map/></mc:Choice>
  #|    <mc:Fallback><Label>from a fallback</Label></mc:Fallback>
  #|  </mc:AlternateContent>
  #|</Page>

///|
/// What System.Xaml does not have: the language namespace of 2009, `using:` namespaces, the directives of compiled
/// bindings and a parse function. It also fails for arguments of a dictionary (difference 30) and for `x:ClassAttributes`
/// with an object that is no attribute, which MoonBit does not have. The host understands the namespace `urn:ui-v2`.
let extras : String =
  #|<g:HomePage xmlns="urn:ui"
  #|      xmlns:g="using:Garden"
  #|      xmlns:x="http://schemas.microsoft.com/winfx/2009/xaml"
  #|      xmlns:tools="using:Garden.Tools"
  #|      xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
  #|      xmlns:v2="urn:ui-v2"
  #|      mc:Ignorable="v2" mc:MustUnderstand="v2"
  #|      x:DataType="Plant" x:CompileBindings="True">
  #|  <x:ClassAttributes><Plant/></x:ClassAttributes>
  #|  <Page.Tag>
  #|    <Shelf>
  #|      <x:Arguments><x:Int32>2</x:Int32></x:Arguments>
  #|      <tools:Rake x:Key="rake" x:FactoryMethod="Wooden" Title="{tools:Join a, b, Separator=-}"/>
  #|    </Shelf>
  #|  </Page.Tag>
  #|  <Paint Color="red"/>
  #|  <mc:AlternateContent>
  #|    <mc:Choice Requires="v2"><Label>The host knows v2</Label></mc:Choice>
  #|    <mc:Fallback><Label>The host does not know v2</Label></mc:Fallback>
  #|  </mc:AlternateContent>
  #|</g:HomePage>

///|
let tools : String = "clr-namespace:Garden.Tools;assembly=Garden"

///|
fn tool_type(name : String) -> @nodes.XamlTypeName {
  @nodes.XamlTypeName::new(tools, name)
}

///|
let home_page_type : @nodes.XamlTypeName = @nodes.XamlTypeName::new(
  "clr-namespace:Garden;assembly=Garden", "HomePage",
)

///|
/// Records `what` and the type of an object.
fn recorded_step(
  trace : Array[String],
  what : String,
) -> @schema.InitializationCallback {
  target => trace.push("\{what} \{target.type_name().name}")
}

///|
/// Records the handler of the event `name`.
fn recorded_event(trace : Array[String], name : String) -> @schema.EventAdder {
  (_, target, nodes, _, _) => {
    guard nodes.iter().collect() is [(Value(String(handler)), _)] else {
      raise @schema.ValueError("no handler")
    }
    trace.push("\{target.type_name().name}.\{name} += \{handler}")
  }
}

///|
/// A type that derives from `Item`.
fn garden_item(
  name : String,
  members : Array[(String, @nodes.XamlTypeName)],
  content? : String,
) -> @schema.XamlTypeDefinition {
  saved_type(ui_type(name), members, content?, base=ui_type("Item"))
}

///|
/// The types of the garden. `trace` gets the events, and what happens to the root and to beds.
fn garden_types(trace : Array[String]) -> Array[@schema.XamlTypeDefinition] {
  let object = @schema.object_type
  let string = @schema.string_type
  let record = (what : String) => recorded_step(trace, what)
  let item = kept_type(ui_type("Item"), [("Name", string), ("Next", object)])
    .add_member(
      "Title",
      value_type=string,
      getter=kept_getter("Title"),
      setter=(target, value) => {
        if target.type_name().name == "Bed" {
          record("title")(target)
        }
        kept_setter("Title")(target, value)
      },
      default_value=Null,
    )
    .aliased_member(Name, "Name")
    |> with_store
  let page = kept_type(
      ui_type("Page"),
      [
        ("Width", @schema.double_type),
        ("Tag", object),
        ("Language", string),
        ("Id", string),
      ],
      base=ui_type("Item"),
      content="Children",
    )
    .aliased_member(Lang, "Language")
    .aliased_member(Uid, "Id")
    .add_member(
      "Scope",
      value_type=@schema.name_scope_type,
      getter=target => @schema.name_scope_value(element_of(target).names),
      visibility=Hidden,
    )
    .name_scope_property("Scope")
    .initialization(begin=record("begin"), end=record("end"))
    .add_event_member("Opened", adder=recorded_event(trace, "Opened"))
    |> with_container("Children", ui_type("ItemList"))
    |> with_container("Resources", ui_type("Lookup"))
    |> with_container("Stock", ui_type("Numbered"))
  let home_page = @schema.XamlTypeDefinition::new_clr(
      "Garden",
      "Garden",
      "HomePage",
      base_type=ui_type("Page"),
    )
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(home_page_type))
  let item_list = saved_type(ui_type("ItemList"), [])
    .collection((target, value) => {
      if value is Object(child) && child.type_name().name == "Bed" {
        record("add")(child)
      }
      element_of(target).items.push((Null, value))
    })
    .item_enumerator(target => {
      ReadOnlyArray::from_array(element_of(target).items.map(entry => entry.1))
    })
  let bed = (as_scope(
      garden_item("Bed", [], content="Children").add_member(
        "Paths",
        value_type=ui_type("ItemList"),
        getter=@fixtures.own_container("Paths", ui_type("ItemList")),
        setter=kept_setter("Paths"),
      ),
    )
    |> with_container("Children", ui_type("ItemList")))
    .usable_during_initialization(true)
    .initialization(begin=record("begin"), end=record("end"))
  let plant = garden_item("Plant", [
      ("Height", @schema.double_type),
      ("Count", @schema.int32_type),
      ("Seasons", ui_type("Seasons")),
      ("Spot", point_type()),
      ("Kind", @schema.type_value_type),
    ])
    .add_member(
      "Age",
      value_type=@schema.int32_type,
      nullable=true,
      getter=kept_getter("Age"),
      setter=kept_setter("Age"),
      default_value=Null,
    )
    .add_static_member("Weed", value=String("nettle"))
  [
    item,
    page,
    home_page,
    item_list,
    bed,
    plant,
    garden_item("Species", [("Code", string)]).aliased_member(Key, "Code"),
    garden_item("Label", [("Text", object)], content="Text"),
    saved_dictionary(ui_type("Lookup")),
    saved_dictionary(ui_type("Numbered"), key=@schema.int32_type),
    @schema.XamlTypeDefinition::new(ui, "Seasons").enumeration(
      Int32,
      [("None", 0L), ("Spring", 1L), ("Summer", 2L), ("Autumn", 4L)],
      flags=true,
    ),
    saved_type(
      point_type(),
      [("X", @schema.double_type), ("Y", @schema.double_type)],
      type_converter=point_converter(separator=","),
    ),
    @schema.XamlTypeDefinition::new(ui, "Grid")
    .add_attached_member(
      "Row",
      value_type=@schema.int32_type,
      getter=stored_value("Row"),
      setter=store_value("Row"),
    )
    .add_attached_member(
      "Extra",
      value_type=object,
      getter=stored_value("Extra"),
      setter=store_value("Extra"),
    ),
    @schema.XamlTypeDefinition::new(ui, "Mouse").add_event_member(
      "Pressed",
      adder=recorded_event(trace, "Pressed"),
      attached=true,
    ),
    garden_item("Text", [], content="Inlines")
    |> with_container("Inlines", ui_type("InlineList")),
    saved_list(ui_type("InlineList")).whitespace_significant_collection(),
    garden_item("Bold", [("Text", string)], content="Text"),
    garden_item("Break", []).trim_surrounding_whitespace(),
    ..generic_types(),
    ..tool_types(),
  ]
}

///|
/// `Pair(T, U)` and `List(T)`.
fn generic_types() -> Array[@schema.XamlTypeDefinition] {
  let generic = (name : String, parameters : Array[String]) => {
    @schema.XamlTypeDefinition::new(ui, name, type_parameters=parameters)
    .object_key(element_key)
    .add_constructor([], (arguments, _) => {
      let type_arguments = arguments.iter().collect()
      new_element(@nodes.XamlTypeName::new(ui, name, type_arguments~))
    })
  }
  let pair = generic("Pair", ["T", "U"])
  for entry in [("First", "T"), ("Second", "U")] {
    ignore(
      pair.add_member(
        entry.0,
        value_type=@schema.type_parameter(entry.1),
        getter=kept_getter(entry.0),
        setter=kept_setter(entry.0),
      ),
    )
  }
  let list = generic("List", ["T"])
    .collection(
      (target, value) => element_of(target).items.push((Null, value)),
      item_type=@schema.type_parameter("T"),
    )
    .item_enumerator(target => {
      ReadOnlyArray::from_array(element_of(target).items.map(entry => entry.1))
    })
  [pair, list]
}

///|
/// The markup extension `TitleOf`, which waits for the object that it names.
fn title_of_extension() -> @schema.XamlTypeDefinition {
  let type_ = tool_type("TitleOfExtension")
  let members = [("Name", @schema.string_type)]
  garden_tool(type_.name)
  .object_key(element_key)
  .add_constructor([], (_, _) => new_element(type_))
  .add_constructor(parameters_of(members), element_maker(type_, members))
  .add_member(
    "Name",
    value_type=@schema.string_type,
    setter=kept_setter("Name"),
    constructor_argument="name",
  )
  .markup_extension((target, context) => {
    guard context.name_resolver is Some(resolver) else {
      raise @schema.ValueError("no names")
    }
    let name = text_in(element_of(target).values, "Name")
    match resolver.resolve(name) {
      Some({ value, .. }) => element(value).values["Title"]
      None =>
        match resolver.fixup_token([name]) {
          Some(token) => Object(token)
          None => raise @schema.ValueError("nothing is named \{name}")
        }
    }
  })
}

///|
fn garden_tool(name : String) -> @schema.XamlTypeDefinition {
  @schema.XamlTypeDefinition::new_clr("Garden", "Garden.Tools", name).add_namespace(
    "urn:tools",
  )
}

///|
/// A markup extension with a constructor for the members `parameters` and one without parameters. `provide` gets the
/// values of its members.
fn garden_extension(
  name : String,
  parameters : Array[String],
  provide : (Map[String, @nodes.XamlValue], @schema.ServiceContext) -> String raise,
  more~ : Array[String] = [],
  bracket_pairs~ : Array[(Char, Char)] = [],
) -> @schema.XamlTypeDefinition {
  let type_ = tool_type("\{name}Extension")
  let members = parameters.map(name => (name, @schema.object_type))
  let definition = garden_tool(type_.name)
    .object_key(element_key)
    .add_constructor([], (_, _) => new_element(type_))
    .add_constructor(parameters_of(members), element_maker(type_, members))
    .markup_extension((target, context) => {
      String(provide(element_of(target).values, context))
    })
  for name in parameters {
    ignore(
      definition.add_member(
        name,
        value_type=@schema.object_type,
        setter=kept_setter(name),
        constructor_argument=name.to_lower(),
        bracket_pairs~,
      ),
    )
  }
  for name in more {
    ignore(
      definition.add_member(
        name,
        value_type=@schema.string_type,
        setter=kept_setter(name),
        bracket_pairs~,
      ),
    )
  }
  definition
}

///|
/// The text that `values` has for `name`.
fn text_in(values : Map[String, @nodes.XamlValue], name : String) -> String {
  match values.get(name) {
    Some(String(text)) => text
    _ => "?"
  }
}

///|
/// `Rake`, which is constructed from its material and the number of its teeth, `Shop`, which makes one, and the markup
/// extensions, which all give a text.
fn tool_types() -> Array[@schema.XamlTypeDefinition] {
  let string = @schema.string_type
  let rake_type = tool_type("Rake")
  let parts = [("Material", string), ("Teeth", @schema.int32_type)]
  let new_rake = (material : @nodes.XamlValue, teeth : Int32) => {
    new_element(rake_type, values=[
      ("Material", material),
      ("Teeth", Int(teeth)),
    ])
  }
  let rake = garden_tool("Rake")
    .object_key(element_key)
    .add_constructor(parameters_of(parts), element_maker(rake_type, parts))
    .add_factory_method("Wooden", [], (_, _) => new_rake(String("wood"), 8))
    .add_member(
      "Title",
      value_type=string,
      getter=kept_getter("Title"),
      setter=kept_setter("Title"),
      default_value=Null,
    )
    |> with_arguments(parts)
  let shop = garden_tool("Shop").add_factory_method(
    "Order",
    [@schema.XamlParameter::new("material", string)],
    (_, arguments) => new_rake(arguments[0], 10),
  )
  [
    rake,
    shop,
    garden_extension("Join", ["First", "Second"], more=["Separator"], (
      values,
      _,
    ) => {
      ["First", "Separator", "Second"]
      .map(name => text_in(values, name))
      .join("")
    }),
    garden_extension(
      "Find",
      ["Path"],
      more=["From"],
      bracket_pairs=[('[', ']')],
      (values, _) => "\{text_in(values, "Path")} in \{text_in(values, "From")}",
    ),
    garden_extension("Address", ["Page"], (values, context) => {
      guard context.base_uri is Some(base) else {
        raise @schema.ValueError("no base URI")
      }
      base.text() + text_in(values, "Page")
    }),
    title_of_extension(),
  ]
}

///|
/// `Paint` with a `Color` that only its parse function reads, and the dictionary `Shelf` with an argument.
fn extra_types() -> Array[@schema.XamlTypeDefinition] {
  let color = ui_type("Color")
  let converter = @schema.TypeConverter::from_text(
    (_, text) => raise @schema.ValueError("no parse function for \{text}"),
    format=(_, value) => text_in(element(value).values, "Name"),
  )
  let size = [("Size", @schema.int32_type)]
  [
    saved_type(color, [("Name", @schema.string_type)], type_converter=converter).parse_function(text => {
        new_element(color, values=[("Name", String(text))])
      },
    ),
    garden_item("Paint", [("Color", color)]),
    @schema.XamlTypeDefinition::new(ui, "Shelf")
    .object_key(element_key)
    .dictionary((target, key, value) => {
      element_of(target).items.push((key, value))
    })
    .entry_enumerator(target => {
      ReadOnlyArray::from_array(element_of(target).items)
    })
    |> with_constructor("Shelf", size)
    |> with_arguments(size),
  ]
}

///|
fn garden_context(trace : Array[String]) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new().add_namespace_subsumption(
    newer=ui,
    older="urn:ui-2019",
  )
  for definition in [..garden_types(trace), ..extra_types()] {
    ignore(builder.add_type(definition))
  }
  builder.build()
}

///|
/// The name of a type with its arguments and without namespaces.
fn outline_name(type_ : @nodes.XamlTypeName) -> String {
  if type_.type_arguments.is_empty() {
    type_.name
  } else {
    let arguments = type_.type_arguments.iter().map(outline_name).collect()
    "\{type_.name}(\{arguments.join(", ")})"
  }
}

///|
/// What a line says about a value that is no element.
fn outline_value(
  context : @schema.SchemaContext,
  value : @nodes.XamlValue,
) -> String raise {
  if value is String(text) {
    return "\"\{text}\""
  }
  guard @schema.value_type_name(value) is Some(name) else { return "null" }
  if @schema.as_type_name(value) is Some(named) {
    return "Type \{outline_name(named)}"
  }
  guard context.resolve_type(name).type_converter() is Some(converter) &&
    converter.convert_to(@schema.ServiceContext::new(context), value, Text)
    is String(text) else {
    fail("no text for \{name.name}")
  }
  "\{name.name} \{text}"
}

///|
/// The graph of `root` as a text. Elements have numbers in the order in which they come, and another place with the
/// same element has only the number.
fn outline(
  context : @schema.SchemaContext,
  root : @nodes.XamlValue,
) -> String raise {
  let lines = []
  let known : Array[@fixtures.Element] = []
  let pending = [(root, "", "")]
  while pending.pop() is Some((value, indent, label)) {
    let children : Array[(String, @nodes.XamlValue)] = []
    if @schema.as_array(value) is Some({ item_type, items, }) {
      lines.push("\{indent}\{label}Array of \{outline_name(item_type)}")
      children.append(items.iter().map(child => ("- ", child)).collect())
    } else if value is Object(handle) &&
      element_key.unwrap(handle) is Some(found) {
      let number = known.search_by(other => physical_equal(other, found))
      if number is Some(number) {
        lines.push("\{indent}\{label}#\{number + 1}")
        continue
      }
      known.push(found)
      lines.push(
        "\{indent}\{label}#\{known.length()} \{outline_name(found.type_name)}",
      )
      let names = found.values.keys().collect()
      names.sort_by((left, right) => left.lexical_compare(right))
      for name in names {
        let child = found.values[name]
        let is_empty = child is Null ||
          (
            child is Object(handle) &&
            element_key.unwrap(handle) is Some({ values, items, .. }) &&
            values.is_empty() &&
            items.is_empty()
          )
        if !is_empty {
          children.push(("\{name}: ", child))
        }
      }
      for entry in found.attached {
        children.push(("Grid.\{entry.0.name()}: ", entry.1))
      }
      for entry in found.items {
        if entry.0 is Null {
          children.push(("- ", entry.1))
        } else {
          children.push(("key ", entry.0))
          children.push(("- ", entry.1))
        }
      }
    } else {
      lines.push("\{indent}\{label}\{outline_value(context, value)}")
    }
    for child in children.rev() {
      pending.push((child.1, indent + "  ", child.0))
    }
  }
  lines.join("\n")
}

///|
fn new_home_page() -> @nodes.XamlObject raise {
  guard new_element(home_page_type) is Object(page) else { fail("no page") }
  page
}

///|
/// The settings for a document of the garden, which is read into `root_object`.
fn garden_settings(root_object? : @nodes.XamlObject) -> @xaml.LoadSettings {
  @xaml.LoadSettings::new(root_object?, local_scope="Garden")
}

///|
/// The graph of `garden`, also in .NET.
let garden_outline : String =
  #|#1 HomePage
  #|  Children: #2 ItemList
  #|    - #3 Bed
  #|      Children: #4 ItemList
  #|        - #5 Plant
  #|          Name: "oak"
  #|          Next: #6 Plant
  #|            Count: Int32 4
  #|            Name: "birch"
  #|            Next: #7 Plant
  #|              Age: Int32 90
  #|              Count: Int32 3
  #|              Height: Double 12.5
  #|              Kind: Type HomePage
  #|              Name: "oak"
  #|              Next: #6
  #|              Seasons: Seasons Spring, Autumn
  #|              Spot: #8 Point
  #|                X: Double 3
  #|                Y: Double 4
  #|              Title: "Oak"
  #|              Grid.Row: Int32 1
  #|              Grid.Extra: #9 Point
  #|                X: Double 5
  #|                Y: Double 6
  #|          Title: "Small oak"
  #|        - #10 Plant
  #|          Next: #5
  #|          Title: "Ivy"
  #|        - #11 Plant
  #|          Name: "tulip"
  #|          Title: "Tulip"
  #|      Name: "bed"
  #|      Paths: #12 ItemList
  #|        - #13 Label
  #|          Text: "gravel"
  #|      Title: "North"
  #|    - #7
  #|    - #6
  #|    - #7
  #|    - #14 Label
  #|      Text: "{Title}"
  #|    - #15 Label
  #|      Text: "a + b, c"
  #|    - #16 Label
  #|      Text: "1 2,it's {x}"
  #|    - #17 Label
  #|      Text: "a{}b&c"
  #|    - #18 Label
  #|      Text: Type List(Plant)
  #|    - #19 Label
  #|      Text: "Plants[oak, birch] in Beds[1, 2]"
  #|    - #20 Label
  #|      Text: "http://example.org/garden/plants.html"
  #|    - #21 Label
  #|      Text: "Late tulip"
  #|    - #22 Label
  #|      Text: #23 Plant
  #|        Spot: #24 Point
  #|          X: Double 7
  #|          Y: Double 8
  #|        Title: "Violet"
  #|    - #25 Plant
  #|      Name: "tulip"
  #|      Title: "Late tulip"
  #|    - #26 Label
  #|      Text: "x-nettle"
  #|    - #27 Rake
  #|      Material: "iron"
  #|      Teeth: Int32 14
  #|      Title: "With arguments"
  #|    - #28 Rake
  #|      Material: "wood"
  #|      Teeth: Int32 8
  #|    - #29 Rake
  #|      Material: "bronze"
  #|      Teeth: Int32 10
  #|    - #30 Pair(String, Object)
  #|      First: "a"
  #|      Second: #31 List(Plant)
  #|        - #32 Plant
  #|          Title: "Moss"
  #|    - #33 Text
  #|      Inlines: #34 InlineList
  #|        - "Water the "
  #|        - #35 Bold
  #|          Text: "roses"
  #|        - " every day."
  #|        - #36 Break
  #|        - "Care for <<all>> ❀"
  #|    - #37 Label
  #|      Text: #38 Text
  #|        Inlines: #39 InlineList
  #|          - "  two  spaces "
  #|          - #40 Bold
  #|            Text: " here"
  #|    - #41 Label
  #|      Text: Boolean False
  #|    - #42 Label
  #|      Text: "from a wrapper"
  #|    - #43 Label
  #|      Text: #44 Plant
  #|        Kind: Type Label
  #|        Title: "from a choice"
  #|    - #45 Label
  #|      Text: "from a fallback"
  #|  Id: "home"
  #|  Language: "en"
  #|  Name: "page"
  #|  Resources: #46 Lookup
  #|    key "greeting"
  #|    - "Welcome"
  #|    key Type Plant
  #|    - #47 Plant
  #|      Title: "Any plant"
  #|    key Seasons Summer
  #|    - #48 Plant
  #|      Title: "Sunflower"
  #|    key #49 Point
  #|      X: Double 1
  #|      Y: Double 2
  #|    - #50 Plant
  #|      Title: "Fern"
  #|    key "rosa"
  #|    - #51 Species
  #|      Code: "rosa"
  #|      Title: "Rose"
  #|    key "nothing"
  #|    - null
  #|  Stock: #52 Numbered
  #|    key Int32 7
  #|    - "seeds"
  #|    key Int32 12
  #|    - "pots"
  #|  Tag: Array of Object
  #|    - Boolean True
  #|    - Byte 255
  #|    - Char &
  #|    - Decimal 1.50
  #|    - Double -2.5
  #|    - Int16 -16
  #|    - Int32 32
  #|    - Int64 64000000000
  #|    - Single 0.5
  #|    - "a string"
  #|    - TimeSpan 1.02:03:04
  #|    - Uri plants/rose.html
  #|  Title: "The "old" garden"
  #|  Width: Double 640

///|
test "load, save and load the garden" {
  let trace = []
  let context = garden_context(trace)
  let page = new_home_page()
  let { root, root_name_scope, } = @xaml.parse(
    garden,
    context,
    settings=garden_settings(root_object=page),
  )
  assert_true(root == Object(page))
  assert_eq(outline(context, root), garden_outline)
  // A page begins before its members, and a bed is in the page before its title is set.
  debug_inspect(
    trace,
    content=(
      #|[
      #|  "begin HomePage",
      #|  "HomePage.Opened += OnOpened",
      #|  "begin Bed",
      #|  "add Bed",
      #|  "title Bed",
      #|  "Plant.Pressed += OnPressed",
      #|  "end Bed",
      #|  "end HomePage",
      #|]
    ),
  )
  let found = ["page", "oak", "birch", "bed", "tulip"].map(name => {
    root_name_scope.find(name).map(found => element(found).type_name.name)
  })
  assert_eq(found, [
    Some("HomePage"),
    Some("Plant"),
    Some("Plant"),
    Some("Bed"),
    Some("Plant"),
  ])
  for mode in modes {
    let text = saved_and_parsed(context, root, mode, "the garden")
    let { root, .. } = @xaml.parse(text, context)
    assert_eq(outline(context, root), garden_outline)
  }
}

///|
test "load, save and load what System.Xaml does not have" {
  let context = garden_context([])
  let settings = @xaml.LoadSettings::new(understood_namespaces=["urn:ui-v2"])
  let { root, .. } = @xaml.parse(extras, context, settings~)
  inspect(
    outline(context, root),
    content=(
      #|#1 HomePage
      #|  Children: #2 ItemList
      #|    - #3 Paint
      #|      Color: #4 Color
      #|        Name: "red"
      #|    - #5 Label
      #|      Text: "The host knows v2"
      #|  Tag: #6 Shelf
      #|    Size: Int32 2
      #|    key "rake"
      #|    - #7 Rake
      #|      Material: "wood"
      #|      Teeth: Int32 8
      #|      Title: "a-b"
    ),
  )
  for mode in modes {
    ignore(saved_and_parsed(context, root, mode, "the extras"))
  }
}

///|
/// The nodes of `text`, for a host that understands `understood_namespaces`.
fn garden_nodes(
  text : String,
  context : @schema.SchemaContext,
  understood_namespaces : ReadOnlyArray[String],
) -> Array[@nodes.XamlNode] raise {
  @nodes.read_all(
    @reader.XamlTextReader::new(
      text,
      context,
      local_scope="Garden",
      understood_namespaces~,
    ),
  )
}

///|
/// `nodes` with the declarations of each object in the order of their prefixes.
fn with_sorted_declarations(
  nodes : Array[@nodes.XamlNode],
) -> Array[@nodes.XamlNode] {
  let sorted = []
  let declarations = []
  for node in nodes {
    if node is NamespaceDeclaration(prefix~, ..) {
      declarations.push((prefix, node))
      continue
    }
    declarations.sort_by((left, right) => left.0.lexical_compare(right.0))
    sorted.append(declarations.map(entry => entry.1))
    declarations.clear()
    sorted.push(node)
  }
  sorted
}

///|
/// The member that each positional parameter of the extensions in the garden is for.
let garden_parameters : Map[String, Array[String]] = {
  "JoinExtension": ["First", "Second"],
  "FindExtension": ["Path"],
  "AddressExtension": ["Page"],
  "TitleOfExtension": ["Name"],
  "TypeExtension": ["TypeName"],
  "StaticExtension": ["Member"],
  "Reference": ["Name"],
}

///|
/// `nodes` without what the mode `SystemXaml` changes: positional parameters, which are the members that they are for here, and
/// the directives `xml:space`.
fn without_spelling(
  nodes : Array[@nodes.XamlNode],
) -> Array[@nodes.XamlNode] raise {
  let found = []
  // The types of the open objects, and for each open member the members of its positional parameters.
  let types : Array[@nodes.XamlTypeName?] = []
  let members : Array[(Array[String], Ref[Int32])?] = []
  let start = () => {
    if members.last() is Some(Some((names, next))) {
      guard types.last() is Some(Some(owner)) else { fail("no extension") }
      found.push(
        @nodes.XamlNode::StartMember(Member(owner~, name=names[next.val])),
      )
      next.val += 1
    }
  }
  let end = () => {
    if members.last() is Some(Some(_)) {
      found.push(@nodes.XamlNode::EndMember)
    }
  }
  let mut skipped = false
  for node in nodes {
    match node {
      StartMember(Directive(name="space", ..)) => skipped = true
      EndMember if skipped => skipped = false
      _ if skipped => ()
      StartMember(Directive(name="_PositionalParameters", ..)) => {
        guard types.last() is Some(Some(type_)) else { fail("no extension") }
        members.push(Some((garden_parameters[type_.name], Ref(0))))
      }
      StartMember(_) => {
        members.push(None)
        found.push(node)
      }
      EndMember => if members.pop() is Some(None) { found.push(node) }
      StartObject(_) | GetObject => {
        start()
        types.push(if node is StartObject(type_) { Some(type_) } else { None })
        found.push(node)
      }
      EndObject => {
        ignore(types.pop())
        found.push(node)
        end()
      }
      Value(_) => {
        start()
        found.push(node)
        end()
      }
      NamespaceDeclaration(..) => found.push(node)
    }
  }
  found
}

///|
test "read, write and read the garden" {
  let context = garden_context([])
  let documents : Array[(String, ReadOnlyArray[String])] = [
    (garden, []),
    (extras, ["urn:ui-v2"]),
  ]
  for entry in documents {
    let (text, understood) = entry
    let nodes = with_sorted_declarations(
      garden_nodes(text, context, understood),
    )
    for mode in modes {
      let writer = @writer.XamlTextWriter::new(context, mode~, indent=true)
      @nodes.transfer(@nodes.NodeListReader::new(nodes), writer)
      guard writer.text() is Some(written) else { fail("no text") }
      let found = garden_nodes(written, context, understood)
      match mode {
        RoundTrip => assert_eq(found, nodes)
        SystemXaml =>
          assert_eq(without_spelling(found), without_spelling(nodes))
      }
    }
  }
}
