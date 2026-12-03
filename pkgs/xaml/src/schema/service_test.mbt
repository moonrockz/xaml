///|
fn ui_prefixes(prefix : String) -> String? {
  match prefix {
    "local" => Some(ui)
    "x" => Some(@nodes.xaml_language_namespace)
    _ => None
  }
}

///|
fn load_context(context : @schema.SchemaContext) -> @schema.ServiceContext {
  @schema.ServiceContext::for_load(context, resolve_prefix=ui_prefixes, prefixes=() => {
    [
      { prefix: "local", namespace_uri: ui, },
      { prefix: "x", namespace_uri: @nodes.xaml_language_namespace, },
    ]
  })
}

///|
test "x:Type resolves its type name through the service context" {
  let context = ui_context()
  let ns = @nodes.xaml_language_namespace
  let services = load_context(context)
  guard context.lookup_type_in_braces(ns, "Type") is Some(type_extension) else {
    fail("x:Type is missing")
  }
  let type_object = construct(type_extension)
  let type_name = type_extension.find_member("TypeName").unwrap()
  type_name.setter().unwrap()(type_object, String("local:Button"))
  let value = type_extension.value_provider().unwrap()(type_object, services)
  assert_eq(@schema.as_type_name(value), Some(ui_type("Button")))
  // An unregistered type and an unbound prefix do not resolve.
  for text in ["local:Slider", "other:Button"] {
    type_name.setter().unwrap()(type_object, String(text))
    let result = Ok(
      type_extension.value_provider().unwrap()(type_object, services),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(_))
  }
}

///|
test "a load context resolves types, prefixes and targets" {
  let context = ui_context()
  let services = load_context(context)
  guard services.resolve_type is Some(resolve_type) else {
    fail("resolve_type is missing")
  }
  assert_eq(resolve_type("local:Button"), Some(ui_type("Button")))
  assert_eq(resolve_type("x:Int32"), Some(@schema.int32_type))
  assert_eq(resolve_type("local:Slider"), None)
  assert_eq(resolve_type("local:"), None)
  guard services.resolve_prefix is Some(resolve_prefix) else {
    fail("resolve_prefix is missing")
  }
  assert_eq(resolve_prefix("local"), Some(ui))
  guard services.prefixes is Some(prefixes) else { fail("prefixes is missing") }
  assert_eq(prefixes().map(d => d.prefix).iter().collect(), ["local", "x"])
  // Without a destination the target fields are absent, and save services are absent on load.
  assert_true(services.target_object is None)
  assert_true(services.target_member is None)
  assert_true(services.root_object is None)
  assert_true(services.base_uri is None)
  assert_eq(services.parents.length(), 0)
  assert_true(services.lookup_prefix is None)
  assert_true(services.name_provider is None)
  assert_true(physical_equal(services.schema_context, context))
}

///|
test "a load context carries its target, root, parents and base URI" {
  let context = ui_context()
  let key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  let root = key.wrap(ui_type("Control"), "panel")
  let probe = key.wrap(ui_type("Button"), "probe")
  let padding = context
    .get_type(ui_type("Button"))
    .unwrap()
    .find_member("Padding")
    .unwrap()
  let base_uri = @schema.XamlUri::parse("https://example.org/app/")
  let services = @schema.ServiceContext::for_load(
    context,
    resolve_prefix=ui_prefixes,
    prefixes=() => [],
    target_object=probe,
    target_member=padding,
    root_object=root,
    parents=@list.List([probe, root]),
    base_uri~,
  )
  assert_eq(services.target_object, Some(probe))
  assert_eq(services.target_member.map(m => m.name), Some("Padding"))
  assert_eq(services.root_object, Some(root))
  assert_eq(services.parents.to_array(), [probe, root])
  assert_eq(services.base_uri, Some(base_uri))
}

///|
test "the name resolver gives objects, their state and fix-up tokens" {
  let key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  let ok = key.wrap(ui_type("Button"), "ok")
  let token = key.wrap(ui_type("Button"), "token")
  let requests : Array[(Array[String], Bool)] = []
  let resolver = @schema.NameResolver::new(
    resolve=name => {
      if name == "ok" {
        Some({ value: Object(ok), fully_initialized: false, })
      } else {
        None
      }
    },
    fixup_token=(names, direct) => {
      requests.push((names.iter().collect(), direct))
      Some(token)
    },
  )
  assert_eq(
    resolver.resolve("ok"),
    Some({ value: Object(ok), fully_initialized: false, }),
  )
  assert_eq(resolver.resolve("nobody"), None)
  assert_eq(resolver.fixup_token(["a", "b"]), Some(token))
  assert_eq(resolver.fixup_token(["a"], can_assign_directly=true), Some(token))
  assert_eq(requests, [(["a", "b"], false), (["a"], true)])
  let services = @schema.ServiceContext::for_load(
    ui_context(),
    resolve_prefix=ui_prefixes,
    prefixes=() => [],
    name_resolver=resolver,
  )
  assert_true(services.name_resolver is Some(_))
}

///|
test "a save context carries the schema context and the save services" {
  let context = ui_context()
  let key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()
  let label = key.wrap(ui_type("Control"), "label")
  let services = @schema.ServiceContext::for_save(
    context,
    lookup_prefix=namespace_uri => if namespace_uri == ui { "p" } else { "p1" },
    name_provider=_ => "__ReferenceID0",
  )
  assert_true(physical_equal(services.schema_context, context))
  guard services.lookup_prefix is Some(lookup_prefix) else {
    fail("lookup_prefix is missing")
  }
  assert_eq(lookup_prefix(ui), "p")
  guard services.name_provider is Some(name_provider) else {
    fail("name_provider is missing")
  }
  assert_eq(name_provider(label), "__ReferenceID0")
  // Load services are absent when saving.
  assert_true(services.resolve_type is None)
  assert_true(services.resolve_prefix is None)
  assert_true(services.prefixes is None)
  assert_true(services.name_resolver is None)
  assert_true(services.target_object is None)
  assert_true(services.target_member is None)
  // A schema-only context has no other service.
  let schema_only = @schema.ServiceContext::new(context)
  assert_true(physical_equal(schema_only.schema_context, context))
  assert_true(schema_only.resolve_type is None)
  assert_true(schema_only.lookup_prefix is None)
}
