// Namespaces: type identity, the XAML language URIs, CLR-style names and unknown namespaces. The
// fixtures here are whole documents.

///|
/// The node tree of the document `text`, read without a diagnostic.
fn document_tree(
  text : String,
  context : @schema.SchemaContext,
  local_scope? : String,
) -> String raise {
  let (nodes, diagnostics) = drain(
    @reader.XamlTextReader::new(text, context, local_scope?),
  )
  assert_eq(diagnostics.iter().map(d => d.message).collect(), [])
  show(nodes.map(entry => entry.0))
}

///|
/// `Gauge` and `Dial` of `MyApp.Controls` in the scopes that `gauges` and `dials` name.
fn controls_context(
  gauges~ : Array[String],
  dials~ : Array[String] = [],
) -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  for scope in gauges {
    ignore(
      builder.add_type(
        @schema.XamlTypeDefinition::new_clr(
          scope,
          "MyApp.Controls",
          "Gauge",
          content_property="Content",
        )
        |> with_members([("Content", @schema.object_type)]),
      ),
    )
  }
  for scope in dials {
    ignore(
      builder.add_type(
        @schema.XamlTypeDefinition::new_clr(scope, "MyApp.Controls", "Dial"),
      ),
    )
  }
  builder.build()
}

///|
test "two URIs, one type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      plain_type(ui_type("Button")).add_namespace("urn:ui-legacy")
      |> with_members([("Content", @schema.object_type)]),
    )
    .add_namespace_subsumption(newer="urn:ui", older="urn:ui-legacy")
    .build()
  assert_eq(
    document_tree(
      "<Button xmlns=\"urn:ui-legacy\" Content=\"a\" Button.Content=\"b\"/>", context,
    ),
    (
      #|xmlns=urn:ui-legacy
      #|Button
      #|  Button.Content:
      #|    "a"
      #|  Button.Content:
      #|    "b"
    ),
  )
}

///|
test "framework URIs as registrations" {
  let wpf = "http://schemas.microsoft.com/winfx/2006/xaml/presentation"
  let avalonia = "https://github.com/avaloniaui"
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(wpf, "Button").add_namespace(avalonia),
    )
    .build()
  let identity = context.lookup_type(avalonia, "Button").unwrap().name
  for uri in [wpf, avalonia] {
    let (nodes, _) = drain(
      @reader.XamlTextReader::new("<Button xmlns=\"\{uri}\"/>", context),
    )
    assert_eq(nodes[1].0, StartObject(identity))
  }
}

///|
test "2009 namespace" {
  let context = fixture_context()
  let read = (uri : String) => {
    let text = "<Button xmlns=\"urn:ui\" xmlns:x=\"\{uri}\" x:Name=\"ok\"><Button.Tag><x:Null/></Button.Tag><Button.Content><x:Int32>5</x:Int32></Button.Content></Button>"
    document_tree(text, context)
  }
  let expected =
    #|Button
    #|  directive x:Name:
    #|    "ok"
    #|  Button.Tag:
    #|    x:NullExtension
    #|  Button.Content:
    #|    x:Int32
    #|      directive x:_Initialization:
    #|        "5"
  assert_eq(read(@nodes.xaml_language_namespace), expected)
  // The declaration keeps the URI that the document declares.
  assert_eq(
    read(@schema.xaml_language_namespace_2009),
    "xmlns:x=\{@schema.xaml_language_namespace_2009}\n\{expected}",
  )
}

///|
test "unregistered names of the 2009 namespace" {
  assert_eq(
    document_tree(
      "<x:Slider xmlns:x=\"http://schemas.microsoft.com/winfx/2009/xaml\" x:Value=\"1\" x:Members=\"2\"><x:Key>3</x:Key></x:Slider>",
      fixture_context(),
    ),
    (
      #|xmlns:x=http://schemas.microsoft.com/winfx/2009/xaml
      #|x:Slider
      #|  x:Slider.Value:
      #|    "1"
      #|  unknown directive x:Members:
      #|    "2"
      #|  directive x:Key:
      #|    "3"
    ),
  )
}

///|
test "two scopes with one CLR namespace" {
  let context = controls_context(gauges=["MyApp", "Vendor"])
  assert_eq(
    document_tree(
      "<v:Gauge xmlns:v=\"clr-namespace:MyApp.Controls;assembly=Vendor\"/>", context,
    ),
    (
      #|xmlns:v=clr-namespace:MyApp.Controls;assembly=Vendor
      #|{clr-namespace:MyApp.Controls;assembly=Vendor}Gauge
    ),
  )
}

///|
test "unregistered assembly qualifier" {
  let context = controls_context(gauges=["MyApp", "Vendor"])
  assert_eq(
    document_tree(
      "<v:Gauge xmlns:v=\"clr-namespace:MyApp.Controls;assembly=Other\"/>",
      context,
      local_scope="MyApp",
    ),
    (
      #|xmlns:v=clr-namespace:MyApp.Controls;assembly=Other
      #|{clr-namespace:MyApp.Controls;assembly=Other}Gauge
    ),
  )
}

///|
test "malformed CLR namespace" {
  let context = controls_context(gauges=["MyApp"])
  for
    uri in [
      "clr-namespace:;assembly=MyApp", "using:MyApp.Controls;assembly=MyApp", "clr-namespace:MyApp.Controls;MyApp",
      "using:",
    ] {
    expect_error(
      "<v:Gauge xmlns:v=\"\{uri}\"/>",
      "malformed-namespace",
      "v:Gauge",
      names=[uri],
      context~,
    )
  }
  // An unused declaration is not an error, whatever it declares.
  assert_eq(
    document_tree("<Gauge xmlns:v=\"using:\"/>", context),
    "xmlns:v=using:\n{}Gauge",
  )
  expect_error(
    "<Gauge xmlns:v=\"using:\" v:Panel.Row=\"1\"/>",
    "malformed-namespace",
    "v:Panel.Row",
    context~,
  )
  expect_error(
    "<Gauge xmlns:v=\"using:\" v:Row=\"1\"/>",
    "malformed-namespace",
    "v:Row",
    context~,
  )
}

///|
test "three spellings of one namespace" {
  let context = controls_context(gauges=["MyApp"])
  let identity = "{clr-namespace:MyApp.Controls;assembly=MyApp}Gauge"
  for
    case in [
      (
        "clr-namespace:MyApp.Controls", "clr-namespace:MyApp.Controls;assembly=MyApp",
      ),
      (
        "clr-namespace:MyApp.Controls;assembly=", "clr-namespace:MyApp.Controls;assembly=MyApp",
      ),
      (
        "clr-namespace:MyApp.Controls;assembly=MyApp", "clr-namespace:MyApp.Controls;assembly=MyApp",
      ),
      ("using:MyApp.Controls", "using:MyApp.Controls"),
    ] {
    // As in System.Xaml, the declaration node carries the URI with the local scope.
    assert_eq(
      document_tree(
        "<local:Gauge xmlns:local=\"\{case.0}\" local:Content=\"a\"/>",
        context,
        local_scope="MyApp",
      ),
      "xmlns:local=\{case.1}\n\{identity}\n  \{identity}.Content:\n    \"a\"",
    )
  }
}

///|
test "no local scope" {
  assert_eq(
    document_tree(
      "<local:Gauge xmlns:local=\"clr-namespace:MyApp.Controls\"/>",
      controls_context(gauges=["MyApp"]),
    ),
    (
      #|xmlns:local=clr-namespace:MyApp.Controls
      #|{clr-namespace:MyApp.Controls}Gauge
    ),
  )
}

///|
test "types of one using namespace in two scopes" {
  assert_eq(
    document_tree(
      "<local:Gauge xmlns:local=\"using:MyApp.Controls\"><local:Dial/></local:Gauge>",
      controls_context(gauges=["MyApp"], dials=["Vendor"]),
    ),
    (
      #|xmlns:local=using:MyApp.Controls
      #|{clr-namespace:MyApp.Controls;assembly=MyApp}Gauge
      #|  {clr-namespace:MyApp.Controls;assembly=MyApp}Gauge.Content:
      #|    {clr-namespace:MyApp.Controls;assembly=Vendor}Dial
    ),
  )
}

///|
test "ambiguous using namespace" {
  let context = controls_context(gauges=["MyApp", "Vendor"])
  let names = ["Gauge", "using:MyApp.Controls", "MyApp", "Vendor"]
  expect_error(
    "<local:Gauge xmlns:local=\"using:MyApp.Controls\"/>",
    "ambiguous-type",
    "local:Gauge",
    names~,
    context~,
  )
  expect_error(
    "<Panel xmlns:local=\"using:MyApp.Controls\" local:Gauge.Row=\"1\"/>",
    "ambiguous-type",
    "local:Gauge.Row",
    names~,
    context~,
  )
  expect_error(
    "<Panel xmlns:local=\"using:MyApp.Controls\" xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" x:TypeArguments=\"local:Gauge\"/>",
    "ambiguous-type",
    "x:TypeArguments=\"local:Gauge\"",
    names~,
    context~,
  )
}

///|
test "unknown types of using namespaces" {
  let context = controls_context(gauges=["MyApp"])
  assert_eq(
    document_tree(
      "<local:Gauge xmlns:local=\"using:Other.Controls\"/>", context,
    ),
    (
      #|xmlns:local=using:Other.Controls
      #|{using:Other.Controls}Gauge
    ),
  )
  assert_eq(
    document_tree(
      "<local:Slider xmlns:local=\"using:MyApp.Controls\"/>", context,
    ),
    (
      #|xmlns:local=using:MyApp.Controls
      #|{using:MyApp.Controls}Slider
    ),
  )
}

///|
test "dotted attribute in the default namespace" {
  let grid = plain_type(ui_type("Grid")).add_attached_member(
    "Row",
    value_type=@schema.int32_type,
  )
  let other_grid = plain_type(@nodes.XamlTypeName::new("urn:grid", "Grid")).add_attached_member(
    "Row",
    value_type=@schema.int32_type,
  )
  let context = @schema.SchemaContextBuilder::new()
    .add_type(grid)
    .add_type(other_grid)
    .build()
  assert_eq(
    document_tree(
      "<g:Cell xmlns=\"urn:ui\" xmlns:g=\"urn:grid\" Grid.Row=\"1\" g:Grid.Row=\"2\"/>",
      context,
    ),
    (
      #|xmlns:g=urn:grid
      #|{urn:grid}Cell
      #|  attached Grid.Row:
      #|    "1"
      #|  attached {urn:grid}Grid.Row:
      #|    "2"
    ),
  )
}

///|
test "no default namespace" {
  let context = fixture_context()
  assert_eq(
    document_tree(
      "<u:Panel xmlns:u=\"urn:ui\"><Button Grid.Row=\"1\" Width=\"2\"/></u:Panel>",
      context,
    ),
    (
      #|xmlns:u=urn:ui
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        {}Button
      #|          attached {}Grid.Row:
      #|            "1"
      #|          {}Button.Width:
      #|            "2"
    ),
  )
  // Also when it is declared away.
  assert_eq(
    document_tree(
      "<Panel xmlns=\"urn:ui\" Background=\"a\"><Button xmlns=\"\"/></Panel>", context,
    ),
    (
      #|Panel
      #|  Panel.Background:
      #|    "a"
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        xmlns=
      #|        {}Button
    ),
  )
}

///|
test "unresolved prefix" {
  expect_error(
    "<Button xmlns=\"urn:ui\" q:Tag=\"1\"/>",
    "undeclared-prefix",
    "q:Tag",
    names=["\"q\""],
  )
}

///|
test "attribute and element in an unknown namespace" {
  let context = fixture_context()
  assert_eq(
    document_tree(
      "<Panel xmlns=\"urn:ui\" xmlns:z=\"urn:zzz\" z:Tag=\"1\"><z:Widget/></Panel>",
      context,
    ),
    (
      #|xmlns:z=urn:zzz
      #|Panel
      #|  directive {urn:zzz}Tag:
      #|    "1"
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        {urn:zzz}Widget
    ),
  )
}

///|
test "unknown name in a registered namespace" {
  assert_eq(
    document_tree(
      "<Panel xmlns=\"urn:ui\"><Slider/></Panel>",
      fixture_context(),
    ),
    (
      #|Panel
      #|  Panel.Children:
      #|    get object
      #|      directive x:_Items:
      #|        Slider
    ),
  )
}

///|
test "unused declaration" {
  assert_eq(
    document_tree(
      "<Button xmlns=\"urn:ui\" xmlns:z=\"urn:zzz\"/>",
      fixture_context(),
    ),
    (
      #|xmlns:z=urn:zzz
      #|Button
    ),
  )
}
