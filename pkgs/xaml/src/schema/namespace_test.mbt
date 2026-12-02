///|
let x_2006 : String = @nodes.xaml_language_namespace

///|
let x_2009 : String = @schema.xaml_language_namespace_2009

///|
fn build_conflicts(builder : @schema.SchemaContextBuilder) -> Array[String] {
  conflicts(builder).map(c => c.message())
}

///|
test "two URIs, one type" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(ui, "Button").add_namespace(
        "urn:ui-legacy",
      ),
    )
    .build()
  let legacy = context.lookup_type("urn:ui-legacy", "Button").unwrap()
  let current = context.lookup_type(ui, "Button").unwrap()
  assert_eq(legacy.name, ui_type("Button"))
  assert_eq(current.name, ui_type("Button"))
  assert_eq(legacy.namespaces.iter().collect(), [ui, "urn:ui-legacy"])
  assert_true(
    context.get_type(@nodes.XamlTypeName::new("urn:ui-legacy", "Button"))
    is Some(_),
  )
  assert_true(
    context.is_assignable(
      @nodes.XamlTypeName::new("urn:ui-legacy", "Button"),
      ui_type("Button"),
    ),
  )
  assert_eq(context.types_in("urn:ui-legacy").map(t => t.name), [
    ui_type("Button"),
  ])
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
  let a = context.lookup_type(wpf, "Button").unwrap()
  let b = context.lookup_type(avalonia, "Button").unwrap()
  assert_eq(a.name, b.name)
}

///|
test "a subsuming URI is preferred" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:ui-2019", "Button").add_namespace(ui),
    )
    .add_namespace_subsumption(newer=ui, older="urn:ui-2019")
    .build()
  assert_eq(
    context.lookup_type("urn:ui-2019", "Button").unwrap().name,
    ui_type("Button"),
  )
}

///|
test "a shorter preferred prefix is preferred" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:a", "Button").add_namespace("urn:b"),
    )
    .add_preferred_prefix("urn:a", "ab")
    .add_preferred_prefix("urn:b", "c")
    .build()
  assert_eq(
    context.lookup_type("urn:a", "Button").unwrap().name.namespace_uri,
    "urn:b",
  )
}

///|
test "a URI with a preferred prefix comes before one without" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:a", "Button").add_namespace("urn:b"),
    )
    .add_preferred_prefix("urn:b", "long")
    .build()
  assert_eq(
    context.lookup_type("urn:a", "Button").unwrap().name.namespace_uri,
    "urn:b",
  )
}

///|
test "ordinal order comes last" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:b", "Button").add_namespace("urn:a"),
    )
    .build()
  assert_eq(
    context.lookup_type("urn:b", "Button").unwrap().name.namespace_uri,
    "urn:a",
  )
  // UTF-16 ordinal order puts `B` (U+0042) before `a` (U+0061).
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:a", "Button").add_namespace("urn:B"),
    )
    .build()
  assert_eq(
    context.lookup_type("urn:a", "Button").unwrap().name.namespace_uri,
    "urn:B",
  )
}

///|
test "an unsubsumed URI and a URI that subsumes more come first" {
  // `urn:old` is subsumed by `urn:other`, so `urn:z` comes first although it sorts later.
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:old", "Button").add_namespace(
        "urn:z",
      ),
    )
    .add_type(@schema.XamlTypeDefinition::new("urn:other", "Other"))
    .add_namespace_subsumption(newer="urn:other", older="urn:old")
    .build()
  assert_eq(
    context.lookup_type("urn:old", "Button").unwrap().name.namespace_uri,
    "urn:z",
  )
  // `urn:y` subsumes two namespaces and `urn:x` one.
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new("urn:x", "Button").add_namespace("urn:y"),
    )
    .add_namespace_subsumption(newer="urn:x", older="urn:x-1")
    .add_namespace_subsumption(newer="urn:y", older="urn:y-1")
    .add_namespace_subsumption(newer="urn:y", older="urn:y-2")
    .build()
  assert_eq(
    context.lookup_type("urn:x", "Button").unwrap().name.namespace_uri,
    "urn:y",
  )
}

///|
test "a preferred URI that resolves to another type" {
  let builder = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new("urn:ui-2019", "Button"))
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .add_namespace_subsumption(newer=ui, older="urn:ui-2019")
  let found = build_conflicts(builder)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("Button"))
  assert_true(found[0].contains("urn:ui-2019"))
  assert_true(found[0].contains("urn:ui}") || found[0].contains("\"urn:ui\""))
}

///|
test "preferred prefixes" {
  let context = @schema.SchemaContextBuilder::new()
    .add_preferred_prefix(ui, "ui")
    .add_preferred_prefix("urn:many", "uix")
    .add_preferred_prefix("urn:many", "ub")
    .add_preferred_prefix("urn:many", "ua")
    .build()
  assert_eq(context.preferred_prefix(ui), Some("ui"))
  assert_eq(context.preferred_prefix("urn:many"), Some("ua"))
  assert_eq(context.preferred_prefix("urn:none"), None)
}

///|
test "invalid prefixes" {
  for
    entry in [
      (ui, "xmlns"),
      (ui, "1ui"),
      ("", "ui"),
      (ui, ""),
      (ui, "xml"),
      (ui, "a:b"),
    ] {
    let (namespace_uri, prefix) = entry
    let found = build_conflicts(
      @schema.SchemaContextBuilder::new().add_preferred_prefix(
        namespace_uri, prefix,
      ),
    )
    assert_eq(found.length(), 1, msg="\{namespace_uri} \{prefix}")
    assert_true(found[0].contains("\"\{prefix}\""), msg=found[0])
    assert_true(found[0].contains("\"\{namespace_uri}\""), msg=found[0])
  }
}

///|
test "language prefix" {
  let context = @schema.SchemaContextBuilder::new().build()
  assert_eq(context.preferred_prefix(x_2006), Some("x"))
  assert_eq(context.preferred_prefix(x_2009), Some("x"))
}

///|
test "the 2009 XAML language URI is a full equivalent" {
  let context = @schema.SchemaContextBuilder::new().build()
  let name = context.directive(x_2009, "Name").unwrap()
  assert_eq(name.member_name(), Directive(namespace_uri=x_2006, name="Name"))
  assert_eq(
    context.lookup_type_in_braces(x_2009, "Null").unwrap().name,
    @schema.null_extension_type,
  )
  assert_eq(
    context.lookup_type(x_2009, "Int32").unwrap().name,
    @schema.int32_type,
  )
  assert_eq(
    context.get_type(@nodes.XamlTypeName::new(x_2009, "String")).unwrap().name,
    @schema.string_type,
  )
  assert_eq(
    context.lookup_type(x_2009, "Int32").unwrap().namespaces.iter().collect(),
    [x_2006, x_2009],
  )
  // A directive registered under the 2009 URI collides with the 2006 one.
  assert_eq(
    conflicts(@schema.SchemaContextBuilder::new().add_directive(x_2009, "Key")),
    [DuplicateDirective(namespace_uri=x_2006, name="Key")],
  )
}

///|
test "two scopes with one CLR namespace" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new_clr("Vendor", "MyApp.Controls", "Gauge"),
    )
    .build()
  let vendor = context
    .lookup_type_in("clr-namespace:MyApp.Controls;assembly=Vendor", "Gauge")
    .unwrap()
  assert_eq(
    vendor.name.namespace_uri,
    "clr-namespace:MyApp.Controls;assembly=Vendor",
  )
  assert_eq(vendor.scope, Some("Vendor"))
  assert_eq(vendor.clr_namespace, Some("MyApp.Controls"))
  let mine = context
    .lookup_type_in("clr-namespace:MyApp.Controls;assembly=MyApp", "Gauge")
    .unwrap()
  assert_eq(mine.scope, Some("MyApp"))
  assert_true(
    context.lookup_type_in(
      "clr-namespace:MyApp.Controls;assembly=Other", "Gauge",
    )
    is None,
  )
}

///|
test "malformed CLR namespaces" {
  let context = @schema.SchemaContextBuilder::new().build()
  for
    uri in [
      "clr-namespace:;assembly=MyApp", "using:MyApp.Controls;assembly=MyApp", "using:",
      "clr-namespace:", "clr-namespace:N;assembly=A;x=y", "clr-namespace:N;scope=A",
    ] {
    let message = try context.lookup_type_in(uri, "Gauge") |> ignore catch {
      e => e.message()
    } noraise {
      _ => fail("expected an error for \{uri}")
    }
    assert_true(message.contains(uri), msg=message)
  }
}

///|
test "duplicate CLR-style registration" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new("urn:gauges", "Gauge").clr_namespace(
        "MyApp", "MyApp.Controls",
      ),
    ),
  )
  assert_eq(found, [
    DuplicateClrType(
      scope="MyApp",
      clr_namespace="MyApp.Controls",
      name="Gauge",
      arity=0,
    ),
  ])
  let message = found[0].message()
  assert_true(message.contains("MyApp"))
  assert_true(message.contains("MyApp.Controls"))
  assert_true(message.contains("Gauge"))
  // Another arity is another type.
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new()
      .add_type(
        @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
      )
      .add_type(
        @schema.XamlTypeDefinition::new_clr(
          "MyApp",
          "MyApp.Controls",
          "Gauge",
          type_parameters=["T"],
        ),
      ),
    ),
    [],
  )
}

///|
test "an empty scope or CLR namespace is a conflict" {
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new().add_type(
        @schema.XamlTypeDefinition::new_clr("", "MyApp.Controls", "Gauge"),
      ),
    ),
    [
      InvalidClrNamespace(
        name="Gauge",
        scope="",
        clr_namespace="MyApp.Controls",
      ),
    ],
  )
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new().add_type(
        @schema.XamlTypeDefinition::new("", "Gauge"),
      ),
    ),
    [EmptyNamespaceUri(name="Gauge")],
  )
}

///|
test "three spellings of one namespace with a local scope" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .build()
  let preferred = "clr-namespace:MyApp.Controls;assembly=MyApp"
  for
    uri in [
      "clr-namespace:MyApp.Controls", "clr-namespace:MyApp.Controls;assembly=", preferred,
      "using:MyApp.Controls",
    ] {
    let found = context.lookup_type_in(uri, "Gauge", local_scope="MyApp")
    assert_eq(found.map(t => t.name.namespace_uri), Some(preferred), msg=uri)
  }
  assert_eq(
    @schema.normalize_clr_namespace(
      "clr-namespace:MyApp.Controls",
      local_scope="MyApp",
    ),
    preferred,
  )
}

///|
test "no local scope" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .build()
  assert_true(
    context.lookup_type_in("clr-namespace:MyApp.Controls", "Gauge") is None,
  )
  assert_eq(
    @schema.normalize_clr_namespace("clr-namespace:MyApp.Controls"),
    "clr-namespace:MyApp.Controls",
  )
  assert_eq(@schema.normalize_clr_namespace("urn:ui"), "urn:ui")
}

///|
test "types of one using namespace in two scopes" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new_clr("Vendor", "MyApp.Controls", "Dial"),
    )
    .build()
  let gauge = context.lookup_type_in("using:MyApp.Controls", "Gauge").unwrap()
  let dial = context.lookup_type_in("using:MyApp.Controls", "Dial").unwrap()
  assert_eq(gauge.scope, Some("MyApp"))
  assert_eq(dial.scope, Some("Vendor"))
  assert_true(context.lookup_type_in("using:MyApp.Controls", "Slider") is None)
  assert_true(context.lookup_type_in("using:Other.Controls", "Gauge") is None)
}

///|
test "ambiguous using namespace" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("MyApp", "MyApp.Controls", "Gauge"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new_clr("Vendor", "MyApp.Controls", "Gauge"),
    )
    .build()
  let error = try
    context.lookup_type_in("using:MyApp.Controls", "Gauge") |> ignore
  catch {
    e => e
  } noraise {
    _ => fail("expected an ambiguous type")
  }
  guard error is AmbiguousType(name~, namespace_uri~, scopes~) else {
    fail("expected an ambiguous type")
  }
  assert_eq(name, "Gauge")
  assert_eq(namespace_uri, "using:MyApp.Controls")
  assert_eq(scopes.iter().collect(), ["MyApp", "Vendor"])
  let message = error.message()
  for part in ["Gauge", "using:MyApp.Controls", "MyApp", "Vendor"] {
    assert_true(message.contains(part), msg=part)
  }
}

///|
test "preferred namespace of CLR-style types" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new_clr("Vendor", "MyApp.Controls", "Gauge"),
    )
    .add_type(
      @schema.XamlTypeDefinition::new("urn:gauges", "Dial")
      .clr_namespace("Vendor", "MyApp.Controls")
      .add_namespace("urn:dials"),
    )
    .build()
  let gauge = context.lookup_type_in("using:MyApp.Controls", "Gauge").unwrap()
  assert_eq(
    gauge.name.namespace_uri,
    "clr-namespace:MyApp.Controls;assembly=Vendor",
  )
  let dial = context.lookup_type_in("using:MyApp.Controls", "Dial").unwrap()
  assert_eq(dial.name.namespace_uri, "urn:dials")
  assert_eq(dial.namespaces.iter().collect(), [
    "urn:dials", "urn:gauges", "clr-namespace:MyApp.Controls;assembly=Vendor",
  ])
}

///|
test "namespace subsumption tables" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .add_type(@schema.XamlTypeDefinition::new("urn:ui-2019", "Gauge"))
    .add_namespace_subsumption(newer=ui, older="urn:ui-2019")
    .add_namespace_subsumption(newer="urn:ui-2019", older="urn:ui-2015")
    .add_namespace_subsumption(newer="urn:ui-next", older="urn:ui-x")
    .build()
  assert_eq(context.compatible_namespace("urn:ui-2019"), Some(ui))
  assert_eq(context.compatible_namespace("urn:ui-2015"), Some(ui))
  assert_eq(context.compatible_namespace(ui), Some(ui))
  assert_eq(context.compatible_namespace(x_2009), Some(x_2009))
  // The replacement of `urn:ui-x` does not resolve, so `urn:ui-x` is unsupported.
  assert_eq(context.compatible_namespace("urn:ui-x"), None)
  assert_eq(context.compatible_namespace("urn:unknown"), None)
  assert_true(context.is_known_namespace("urn:ui-2019"))
  assert_false(context.is_known_namespace("urn:ui-2015"))
  // A chain ends at a namespace that the caller understands, which does not have to resolve.
  let understood = (uri : String) => uri is ("urn:ui-2019" | "urn:unknown")
  let compatible = (uri : String) => {
    context.compatible_namespace(uri, is_understood=understood)
  }
  assert_eq(compatible("urn:ui-2015"), Some("urn:ui-2019"))
  assert_eq(compatible("urn:ui-2019"), Some("urn:ui-2019"))
  assert_eq(compatible("urn:unknown"), Some("urn:unknown"))
  assert_eq(compatible("urn:ui-x"), None)
}

///|
test "subsumption and the local scope" {
  let older = "clr-namespace:App.Old;assembly=A"
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new_clr("B", "App", "Button"))
    .add_namespace_subsumption(newer="clr-namespace:App;assembly=B", older~)
    .build()
  // Every CLR-style namespace in the local scope resolves.
  for
    case in [
      ("clr-namespace:Any", Some("clr-namespace:Any;assembly=A")),
      ("clr-namespace:Any;assembly=", Some("clr-namespace:Any;assembly=A")),
      ("clr-namespace:Any;assembly=A", Some("clr-namespace:Any;assembly=A")),
      ("clr-namespace:Any;assembly=B", None),
      ("clr-namespace:App.Old", Some("clr-namespace:App;assembly=B")),
      ("clr-namespace:", None),
      ("using:Any", None),
    ] {
    assert_eq(context.compatible_namespace(case.0, local_scope="A"), case.1)
  }
  assert_eq(context.compatible_namespace("clr-namespace:Any"), None)
}

///|
test "a replacement that does not resolve" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(ui, "Button"))
    .add_namespace_subsumption(newer="urn:ui-next", older=ui)
    .build()
  assert_eq(context.compatible_namespace(ui), None)
  // The type is still found under its own URI.
  assert_true(context.lookup_type(ui, "Button") is Some(_))
}

///|
test "two newer namespaces" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_namespace_subsumption(newer=ui, older="urn:ui-2019")
    .add_namespace_subsumption(newer="urn:ui-next", older="urn:ui-2019")
    .add_namespace_subsumption(newer=ui, older="urn:ui-2019"),
  )
  assert_eq(found, [
    DuplicateSubsumption(older="urn:ui-2019", newer=["urn:ui", "urn:ui-next"]),
  ])
  let message = found[0].message()
  for part in ["urn:ui-2019", "urn:ui", "urn:ui-next"] {
    assert_true(message.contains(part), msg=part)
  }
}

///|
test "subsumption cycle" {
  let found = conflicts(
    @schema.SchemaContextBuilder::new()
    .add_namespace_subsumption(newer="urn:a", older="urn:b")
    .add_namespace_subsumption(newer="urn:b", older="urn:a"),
  )
  assert_eq(found, [SubsumptionCycle(["urn:a", "urn:b"])])
  let message = found[0].message()
  assert_true(message.contains("urn:a"))
  assert_true(message.contains("urn:b"))
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new().add_namespace_subsumption(
        newer="urn:a",
        older="urn:a",
      ),
    ),
    [SubsumptionCycle(["urn:a"])],
  )
}

///|
test "empty subsumption URIs" {
  assert_eq(
    conflicts(
      @schema.SchemaContextBuilder::new().add_namespace_subsumption(
        newer="",
        older="urn:a",
      ),
    ),
    [InvalidSubsumption(newer="", older="urn:a")],
  )
}
