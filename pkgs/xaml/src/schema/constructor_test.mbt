///|
fn param(
  name : String,
  type_name : @nodes.XamlTypeName,
) -> @schema.XamlParameter {
  @schema.XamlParameter::new(name, type_name)
}

///|
/// A constructor function that returns its arguments as a list, so tests see what it received.
let echo : @schema.ConstructorFunction = (_, arguments) => List(arguments)

///|
test "constructor by arity" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Thickness")
      .add_constructor([param("uniform", @schema.double_type)], echo)
      .add_constructor(
        [
          param("left", @schema.double_type),
          param("top", @schema.double_type),
          param("right", @schema.double_type),
          param("bottom", @schema.double_type),
        ],
        (_, _) => String("four"),
      ),
    )
    .build()
  let thickness = context.get_type(local_type("Thickness")).unwrap()
  let four = thickness.constructors_of_arity(4)
  assert_eq(four.length(), 1)
  assert_eq(four[0].parameters.iter().map(p => p.name).collect(), [
    "left", "top", "right", "bottom",
  ])
  assert_eq(four[0].invoke([], [Null, Null, Null, Null]), String("four"))
  assert_eq(thickness.constructors_of_arity(1).length(), 1)
  assert_true(thickness.default_constructor() is None)
  assert_eq(thickness.longest_constructor().map(c => c.arity()), Some(4))
}

///|
test "same parameter types twice" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Thickness")
    .add_constructor([param("a", @schema.double_type)], echo)
    .add_constructor([param("b", @schema.double_type)], echo),
  )
  let found = conflicts(builder)
  assert_eq(found, [
    DuplicateConstructor(local_type("Thickness"), factory_method=None, parameter_types=[
      @schema.double_type,
    ]),
  ])
  let message = found[0].message()
  assert_true(message.contains("Thickness"))
  assert_true(message.contains("Double"))
}

///|
test "two factory methods of one name with the same parameter types" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Brush")
    .add_factory_method("Create", [param("a", @schema.string_type)], echo)
    .add_factory_method("Create", [param("b", @schema.string_type)], echo)
    .add_factory_method("Parse", [param("a", @schema.string_type)], echo)
    .add_constructor([param("a", @schema.string_type)], echo),
  )
  assert_eq(conflicts(builder), [
    DuplicateConstructor(local_type("Brush"), factory_method=Some("Create"), parameter_types=[
      @schema.string_type,
    ]),
  ])
}

///|
/// `Color`, and `Brush` with constructors taking `x:String` and `Color` and a factory method
/// `Create` with no parameters.
fn brush_context() -> @schema.SchemaContext raise {
  @schema.SchemaContextBuilder::new()
  .add_type(@schema.XamlTypeDefinition::new(lns, "Color"))
  .add_type(@schema.XamlTypeDefinition::new(lns, "Label"))
  .add_type(
    @schema.XamlTypeDefinition::new(lns, "Brush")
    .add_constructor([param("name", @schema.string_type)], (_, _) => {
      String("from a string")
    })
    .add_constructor([param("color", local_type("Color"))], (_, _) => {
      String("from a color")
    })
    .add_factory_method("Create", [], (_, _) => String("created")),
  )
  .build()
}

///|
let object_key : @nodes.ObjectKey[String] = @nodes.ObjectKey::new()

///|
fn object_of(name : String) -> @nodes.XamlValue {
  Object(object_key.wrap(local_type(name), name))
}

///|
test "same arity, different parameter types" {
  let context = brush_context()
  let brush = context.get_type(local_type("Brush")).unwrap()
  assert_eq(brush.constructors_of_arity(1).length(), 2)
  assert_eq(brush.factory_methods("Create").length(), 1)
  assert_eq(brush.factory_methods("Create")[0].factory_method, Some("Create"))
  assert_eq(brush.factory_methods("Create")[0].arity(), 0)
  // A factory method is not a constructor.
  assert_true(brush.default_constructor() is None)
}

///|
test "same-arity overloads" {
  let context = brush_context()
  let brush = context.get_type(local_type("Brush")).unwrap()
  let selected = context.select_constructor(brush, [object_of("Color")])
  assert_eq(
    selected.selected.invoke([], selected.arguments[:]),
    String("from a color"),
  )
  let by_string = context.select_constructor(brush, [String("red")])
  assert_eq(
    by_string.selected.invoke([], by_string.arguments[:]),
    String("from a string"),
  )
  // Null matches both reference parameters, and neither is more specific.
  let error = try context.select_constructor(brush, [Null]) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_true(error is Some(AmbiguousConstructor(_)))
  // A factory method with no arguments.
  let created = context.select_constructor(brush, [], factory_method="Create")
  assert_eq(created.selected.invoke([], []), String("created"))
}

///|
test "primitive widening" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Scale").add_constructor(
        [param("factor", @schema.double_type)],
        echo,
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Count").add_constructor(
        [param("n", @schema.int64_type)],
        echo,
      ),
    )
    .build()
  let scale = context.get_type(local_type("Scale")).unwrap()
  let selected = context.select_constructor(scale, [Int(2)])
  assert_eq(selected.arguments.iter().collect(), [Double(2.0)])
  assert_eq(
    selected.selected.invoke([], selected.arguments[:]),
    @nodes.XamlValue::list([Double(2.0)]),
  )
  let count = context.get_type(local_type("Count")).unwrap()
  assert_eq(
    context.select_constructor(count, [Byte(b'\x05')]).arguments
    .iter()
    .collect(),
    [Int64(5L)],
  )
  assert_eq(
    context.select_constructor(count, [Char('a')]).arguments.iter().collect(),
    [Int64(97L)],
  )
  // No narrowing, and no null for a value type.
  let rejected : Array[@nodes.XamlValue] = [Double(1.0), Null]
  for argument in rejected {
    let error = try context.select_constructor(count, [argument]) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    assert_true(error is Some(NoMatchingConstructor(_)))
  }
}

///|
test "the most specific of several matches" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(lns, "Control"))
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "Button",
        base_type=local_type("Control"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Holder")
      .add_constructor([param("o", @schema.object_type)], (_, _) => {
        String("object")
      })
      .add_constructor([param("c", local_type("Control"))], (_, _) => {
        String("control")
      })
      .add_constructor([param("d", @schema.double_type)], (_, _) => {
        String("double")
      })
      .add_constructor([param("s", @schema.single_type)], (_, _) => {
        String("single")
      }),
    )
    .build()
  let holder = context.get_type(local_type("Holder")).unwrap()
  let pick = (argument : @nodes.XamlValue) => {
    let selected = context.select_constructor(holder, [argument])
    selected.selected.invoke([], selected.arguments[:])
  }
  assert_eq(pick(object_of("Button")), String("control"))
  assert_eq(pick(object_of("Control")), String("control"))
  assert_eq(pick(String("a")), String("object"))
  // Int32 widens to Single and Double; Single is the more specific.
  assert_eq(pick(Int(1)), String("single"))
  assert_eq(pick(Double(1.0)), String("double"))
}

///|
test "string argument against numeric overloads" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Thickness")
      .add_constructor([param("d", @schema.double_type)], echo)
      .add_constructor([param("i", @schema.int32_type)], echo),
    )
    .build()
  let thickness = context.get_type(local_type("Thickness")).unwrap()
  let error = try context.select_constructor(thickness, [String("4")]) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard error
    is Some(NoMatchingConstructor(type_name~, argument_types~, ..) as e) else {
    fail("a string argument selected a constructor")
  }
  assert_eq(type_name, local_type("Thickness"))
  assert_eq(argument_types.iter().collect(), [Some(@schema.string_type)])
  let message = e.message()
  assert_true(message.contains("Thickness"))
  assert_true(message.contains("x:Arguments"))
  assert_true(message.contains("String"))
}

///|
test "the order of constructors that do not compare" {
  // `DefaultBinder` compares each constructor only with the best one before it, so the first order has a result.
  // This is what .NET 10 does with all six.
  let definition = (name : String, base : String?) => {
    @schema.XamlTypeDefinition::new(
      lns,
      name,
      base_type=base.map(local_type).unwrap_or(@schema.object_type),
    )
  }
  let candidates = [
    (local_type("B1"), local_type("B2")),
    (@schema.object_type, local_type("D2")),
    (local_type("D1"), local_type("B2")),
  ]
  let results = []
  for
    order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
    let host = definition("Host", None)
    for i in order {
      let (first, second) = candidates[i]
      ignore(
        host.add_constructor([param("a", first), param("b", second)], (_, _) => {
          Int(i)
        }),
      )
    }
    let context = @schema.SchemaContextBuilder::new()
      .add_type(definition("B1", None))
      .add_type(definition("D1", Some("B1")))
      .add_type(definition("B2", None))
      .add_type(definition("D2", Some("B2")))
      .add_type(host)
      .build()
    let arguments = [object_of("D1"), object_of("D2")]
    let found = context.select_constructor(
      context.get_type(local_type("Host")).unwrap(),
      arguments,
    ) catch {
      AmbiguousConstructor(_) => {
        results.push(None)
        continue
      }
      error => raise error
    }
    results.push(Some(found.selected.invoke([], arguments)))
  }
  assert_eq(results, [Some(Int(2)), None, None, None, None, None])
}

///|
test "an Int64 is rounded once to a Single" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Holder").add_constructor(
        [param("s", @schema.single_type)],
        echo,
      ),
    )
    .build()
  let holder = context.get_type(local_type("Holder")).unwrap()
  let single = (value : Int64) => {
    context.select_constructor(holder, [Int64(value)]).arguments[0]
  }
  // As a `Double` it is halfway between two `Single`s.
  let value = (1L << 62) + (1L << 39) + (1L << 38) - 1L
  let expected = Float::reinterpret_from_int(1585446913)
  assert_eq(single(value), Single(expected))
  assert_eq(single(-value), Single(-expected))
  assert_eq(single(16777217L), Single(16777216.0))
}

///|
test "ambiguous arguments" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Pair")
      .add_constructor(
        [param("a", @schema.object_type), param("b", @schema.string_type)],
        echo,
      )
      .add_constructor(
        [param("a", @schema.string_type), param("b", @schema.object_type)],
        echo,
      ),
    )
    .build()
  let pair = context.get_type(local_type("Pair")).unwrap()
  let error = try
    context.select_constructor(pair, [String("a"), String("b")])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard error is Some(AmbiguousConstructor(type_name~, candidates~, ..) as e) else {
    fail("the arguments were not ambiguous")
  }
  assert_eq(type_name, local_type("Pair"))
  assert_eq(candidates.iter().map(c => c.iter().collect()).collect(), [
    [@schema.object_type, @schema.string_type],
    [@schema.string_type, @schema.object_type],
  ])
  let message = e.message()
  assert_true(message.contains("Pair"))
  assert_true(message.contains("x:Arguments"))
  assert_true(message.contains("Object"))
}

///|
test "constructors of a generic type receive the type arguments" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Box", type_parameters=["T"])
      .add_constructor([param("value", @schema.type_parameter("T"))], (
        type_arguments,
        arguments,
      ) => List([@schema.type_value(type_arguments[0]), arguments[0]]))
      .add_factory_method("Of", [param("value", @schema.type_parameter("T"))], (
        type_arguments,
        _,
      ) => @schema.type_value(type_arguments[0])),
    )
    .build()
  let box_int = context.resolve_type(
    @nodes.XamlTypeName::new(lns, "Box", type_arguments=[@schema.int32_type]),
  )
  let constructor_parameters = box_int.constructors()[0].parameters
  assert_eq(constructor_parameters[0].type_name, @schema.int32_type)
  let selected = context.select_constructor(box_int, [Int(3)])
  assert_eq(
    selected.selected.invoke(
      box_int.name.type_arguments[:],
      selected.arguments[:],
    ),
    @nodes.XamlValue::list([@schema.type_value(@schema.int32_type), Int(3)]),
  )
  let error = try context.select_constructor(box_int, [String("3")]) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_true(error is Some(NoMatchingConstructor(_)))
  let factory = context.select_constructor(
    box_int,
    [Int(3)],
    factory_method="Of",
  )
  assert_eq(
    factory.selected.invoke(
      box_int.name.type_arguments[:],
      factory.arguments[:],
    ),
    @schema.type_value(@schema.int32_type),
  )
  // A parameter that names an undeclared type parameter is a conflict.
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "Bad").add_constructor(
      [param("value", @schema.type_parameter("U"))],
      echo,
    ),
  )
  assert_eq(conflicts(builder), [UnknownTypeParameter(local_type("Bad"), "U")])
}

///|
test "nullable parameters accept null" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Limit").add_constructor(
        [@schema.XamlParameter::new("max", @schema.int32_type, nullable=true)],
        echo,
      ),
    )
    .build()
  let limit = context.get_type(local_type("Limit")).unwrap()
  assert_eq(
    context.select_constructor(limit, [Null]).arguments.iter().collect(),
    [Null],
  )
}

///|
test "duplicate positional arity" {
  let builder = @schema.SchemaContextBuilder::new().add_type(
    @schema.XamlTypeDefinition::new(lns, "PadExtension")
    .add_constructor([param("text", @schema.string_type)], echo)
    .add_constructor([param("size", @schema.double_type)], echo)
    .markup_extension((_, _) => Null),
  )
  let found = conflicts(builder)
  assert_eq(found, [DuplicatePositionalArity(local_type("PadExtension"), 1)])
  assert_true(found[0].message().contains("PadExtension"))
  assert_true(found[0].message().contains("1"))
  // Constructors of different counts are fine.
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "PadExtension")
      .add_constructor([], echo)
      .add_constructor([param("size", @schema.double_type)], echo)
      .add_constructor(
        [param("x", @schema.double_type), param("y", @schema.double_type)],
        echo,
      )
      .markup_extension((_, _) => Null),
    )
    .build()
  let pad = context.get_type(local_type("PadExtension")).unwrap()
  assert_eq(
    pad.positional_signature(2).map(c => c.parameter_types().iter().collect()),
    Some([@schema.double_type, @schema.double_type]),
  )
  assert_true(pad.positional_signature(3) is None)
}

///|
test "built-in type extension" {
  let context = builtin_context()
  let type_extension = context.get_type(@schema.type_extension_type).unwrap()
  let one = type_extension.constructors_of_arity(1)
  assert_eq(one.map(c => c.parameter_types()[0]), [
    @schema.string_type, @schema.type_value_type,
  ])
  guard type_extension.positional_signature(1) is Some(signature) else {
    fail("x:TypeExtension has no positional signature of count 1")
  }
  assert_eq(signature.parameter_types().iter().collect(), [
    @schema.type_value_type,
  ])
  // `{x:Type local:Gauge}`: the text converts through the parameter's type, then the
  // constructor and the provided value give the type value.
  let services = @schema.ServiceContext::for_load(
    context,
    resolve_prefix=prefix => {
      if prefix == "x" {
        Some(@nodes.xaml_language_namespace)
      } else {
        None
      }
    },
    prefixes=() => [],
  )
  let argument = context
    .get_type(signature.parameters[0].type_name)
    .unwrap()
    .convert_from(String("x:Int32"), context=services)
  guard signature.invoke([], [argument]) is Object(extension) else {
    fail("x:TypeExtension did not construct an object")
  }
  assert_eq(
    type_extension.value_provider().unwrap()(extension, services),
    @schema.type_value(@schema.int32_type),
  )
  // The string constructor sets TypeName.
  guard one[0].invoke([], [String("x:Boolean")]) is Object(by_name) else {
    fail("x:TypeExtension did not construct an object")
  }
  assert_eq(
    type_extension.value_provider().unwrap()(by_name, services),
    @schema.type_value(@schema.boolean_type),
  )
  // Without Type or TypeName there is nothing to give.
  let empty = construct(type_extension)
  let error = try
    type_extension.value_provider().unwrap()(empty, services)
  catch {
    e => Some(@schema.error_message(e))
  } noraise {
    _ => None
  }
  assert_eq(error, Some("x:Type needs Type or TypeName"))
}

///|
test "bracket pairs that System.Xaml rejects" {
  let builder = (pairs : Array[(Char, Char)]) => {
    @schema.SchemaContextBuilder::new().add_type(
      @schema.XamlTypeDefinition::new(lns, "Bind").add_member(
        "Path",
        bracket_pairs=pairs,
      ),
    )
  }
  ignore(builder([('[', ']'), ('_', '-'), ('«', '»')]).build())
  for
    pair in [
      ('|', '|'),
      ('a', ']'),
      ('[', 'é'),
      ('1', ']'),
      ('[', ' '),
      ('=', ']'),
      ('[', ','),
      ('\'', ']'),
      ('[', '"'),
      ('{', '}'),
      ('\\', ']'),
      ('𐐀', '𐐁'),
    ] {
    let found = conflicts(builder([('[', ']'), pair]))
    let (opening, closing) = pair
    assert_eq(found, [
      InvalidBracketPair(local_type("Bind"), "Path", opening~, closing~),
    ])
    assert_true(found[0].message().contains("Path"))
    assert_true(found[0].message().contains("Bind"))
  }
}

///|
test "bracket pairs are registered on members and inherited" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "BindExtension")
      .add_member("Path", value_type=@schema.string_type, bracket_pairs=[
        ('[', ']'),
        ('(', ')'),
      ])
      .add_member("Mode", value_type=@schema.string_type)
      .add_constructor([], echo)
      .add_constructor([param("path", @schema.string_type)], echo)
      .markup_extension((_, _) => Null),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "FastBindExtension",
        base_type=local_type("BindExtension"),
      ),
    )
    .build()
  let bind = context.get_type(local_type("BindExtension")).unwrap()
  assert_eq(bind.find_member("Path").unwrap().bracket_pairs.iter().collect(), [
    ('[', ']'),
    ('(', ')'),
  ])
  assert_eq(bind.find_member("Mode").unwrap().bracket_pairs.length(), 0)
  let fast = context.get_type(local_type("FastBindExtension")).unwrap()
  assert_eq(fast.find_member("Path").unwrap().bracket_pairs.length(), 2)
  assert_eq(bind.longest_constructor().map(c => c.arity()), Some(1))
}

///|
test "factory result of another type" {
  let with_factory = @schema.SchemaContextBuilder::new()
    .add_type(@schema.XamlTypeDefinition::new(lns, "Label"))
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Brush").add_factory_method(
        "Create",
        [],
        (_, _) => object_of("Label"),
      ),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "SolidBrush",
        base_type=local_type("Brush"),
      ),
    )
    .build()
  let brush = with_factory.get_type(local_type("Brush")).unwrap()
  let create = brush.factory_methods("Create")[0]
  let result = create.invoke([], [])
  let error = try with_factory.check_result(brush, create, result) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  guard error is Some(InvalidResult(result_type~, ..) as e) else {
    fail("a Label was accepted as a Brush")
  }
  assert_eq(result_type, Some(local_type("Label")))
  let message = e.message()
  assert_true(message.contains("Brush"))
  assert_true(message.contains("Create"))
  assert_true(message.contains("Label"))
  // Null fails; a derived object passes.
  assert_true(
    try with_factory.check_result(brush, create, Null) catch {
      _ => true
    } noraise {
      _ => false
    },
  )
  with_factory.check_result(brush, create, object_of("SolidBrush"))
}

///|
test "values that a place of a type accepts" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Edges").enumeration(Int32, [
        ("Left", 1L),
      ]),
    )
    .add_type(@schema.XamlTypeDefinition::new(lns, "Brush"))
    .add_type(
      @schema.XamlTypeDefinition::new(
        lns,
        "SolidBrush",
        base_type=local_type("Brush"),
      ),
    )
    .build()
  let accepts = (name : @nodes.XamlTypeName, value : @nodes.XamlValue) => {
    context.accepts(name, value)
  }
  assert_true(accepts(local_type("Brush"), object_of("SolidBrush")))
  assert_false(accepts(local_type("SolidBrush"), object_of("Brush")))
  assert_true(accepts(@schema.object_type, List([])))
  assert_false(accepts(local_type("Brush"), List([])))
  // A value is accepted as it is: an Int32 is not a Double.
  assert_false(accepts(@schema.double_type, Int(1)))
  // Null is a value of every type but the value types.
  assert_true(accepts(local_type("Brush"), Null))
  assert_true(accepts(@schema.string_type, Null))
  assert_false(accepts(@schema.double_type, Null))
  assert_false(accepts(local_type("Edges"), Null))
  assert_true(context.accepts(@schema.double_type, Null, nullable=true))
}

///|
test "null does not select an enumeration parameter" {
  let context = @schema.SchemaContextBuilder::new()
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Edges").enumeration(Int32, [
        ("Left", 1L),
      ]),
    )
    .add_type(
      @schema.XamlTypeDefinition::new(lns, "Border").add_constructor(
        [param("edges", local_type("Edges"))],
        echo,
      ),
    )
    .build()
  let border = context.get_type(local_type("Border")).unwrap()
  let message = try context.select_constructor(border, [Null]) catch {
    error => error.message()
  } noraise {
    _ => fail("null selects the constructor")
  }
  assert_true(message.contains("no constructor of {urn:local}Border"))
  assert_true(message.contains("1 argument"))
}
