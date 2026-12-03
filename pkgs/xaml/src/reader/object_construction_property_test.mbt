// Random graphs of markup extensions and objects that are constructed with arguments: the nodes describe the graph,
// and every reference is to an object that the document has. Loading custom markup extensions is not needed.

///|
/// The types of the random graphs, each with the values `Value` and `Other`, which constructors take in this order.
/// The markup extensions are `Duo` without and `Both`, `Part` and `Cell` with a default constructor and members. `Part`
/// has no member `Other`, and `Cell` and `Card` are name scopes.
let constructed_types : Array[String] = [
  "Plain", "Pair", "Duo", "Both", "Part", "Card", "Cell",
]

///|
fn constructed_context() -> @schema.SchemaContext raise {
  let both = [("Value", @schema.object_type), ("Other", @schema.object_type)]
  let described = (definition : @schema.XamlTypeDefinition, name : String) => {
    with_constructor(definition, name, both).instance_descriptor(
      described_by(["Value", "Other"]),
    )
  }
  let extension = (name : String, members : Int32) => {
    let members = both[:members].to_owned()
    described(as_extension(saved_type(ui_type(name), members)), name)
  }
  saved_context([
    saved_type(ui_type("Plain"), both),
    described(kept_type(ui_type("Pair"), []), "Pair"),
    described(as_extension(kept_type(ui_type("Duo"), [])), "Duo"),
    extension("Both", 2),
    extension("Part", 1),
    as_scope(saved_type(ui_type("Card"), both)),
    as_scope(extension("Cell", 2)),
  ])
}

///|
/// The first one of `types` types in random graphs of up to nine objects.
fn constructed_graph(seed : UInt32, types : Int32) -> @nodes.XamlValue raise {
  let state = Ref(seed)
  let objects = Array::makei(1 + random(state, 9), _ => {
    new_element(ui_type(constructed_types[random(state, types)]))
  })
  for object in objects {
    for name in ["Value", "Other"] {
      element(object).values[name] = match random(state, 6) {
        0 => Null
        1 | 2 => String("text")
        _ => objects[random(state, objects.length())]
      }
    }
  }
  objects[0]
}

///|
/// An open object of the nodes.
priv struct OpenExpectation {
  value : @nodes.XamlValue
  is_reference : Bool
  /// The names of the values that the open member still has to give, the next one last.
  expected : Array[String]
  given : Array[String]
  mut is_name : Bool
}

///|
/// Check that `nodes` describe the graph of `root`. Without name scopes each object is written once.
fn expect_described(
  root : @nodes.XamlValue,
  nodes : Array[@nodes.XamlNode],
  has_scopes : Bool,
  source : String,
) -> Unit raise {
  let open : Array[OpenExpectation] = []
  let names : Map[String, Element] = Map([])
  let references = []
  let written : Array[Element] = []
  let check = (holds : Bool, what : String) => {
    if !holds {
      fail("\{what} in \{source}\n\{show(nodes)}")
    }
  }
  let next_value = () => {
    guard open.last() is Some(object) else { return root }
    match object.expected.pop() {
      Some(name) => {
        object.given.push(name)
        element(object.value).values.get(name).unwrap_or(Null)
      }
      // The text of a string object.
      None => object.value
    }
  }
  for node in nodes {
    match node {
      StartObject(type_) => {
        let value = next_value()
        let is_reference = type_ == @schema.reference_type
        if !is_reference {
          match value {
            Null => check(type_ == @schema.null_extension_type, "no null")
            String(_) => check(type_ == @schema.string_type, "no string")
            _ => {
              let object = element(value)
              check(type_ == object.type_name, "another type")
              check(
                has_scopes ||
                !written.any(other => physical_equal(other, object)),
                "an object twice",
              )
              written.push(object)
            }
          }
        }
        open.push({
          value,
          is_reference,
          expected: [],
          given: [],
          is_name: false,
        })
      }
      StartMember(name) => {
        guard open.last() is Some(object) else { fail("no object") }
        object.is_name = name.name() == "Name"
        match name {
          Member(name~, ..) => object.expected.push(name)
          _ if object.value is Object(_) &&
            !object.is_reference &&
            !object.is_name => object.expected.append(["Other", "Value"])
          _ => ()
        }
      }
      Value(text) => {
        guard open.last() is Some(object) && text is String(name) else {
          fail("no text")
        }
        if object.is_name {
          check(!names.contains(name), "a name twice")
          names[name] = element(object.value)
        } else if object.is_reference {
          references.push((name, element(object.value)))
        } else {
          check(next_value() == text, "another text")
        }
      }
      EndMember => {
        guard open.last() is Some(object) else { fail("no object") }
        check(object.expected.is_empty(), "a missing argument")
        object.is_name = false
      }
      EndObject => {
        guard open.pop() is Some(object) else { fail("no object") }
        if object.value is Object(_) && !object.is_reference {
          for name, value in element(object.value).values {
            let is_left_out = value is Null ||
              (
                element(object.value).type_name.name == "Part" &&
                name == "Other"
              )
            check(is_left_out || object.given.contains(name), "no \{name}")
          }
        }
      }
      _ => ()
    }
  }
  for reference in references {
    let (name, object) = reference
    check(
      names.get(name) is Some(named) && physical_equal(named, object),
      "a wrong reference \{name}",
    )
  }
}

///|
test "random graphs with arguments" {
  let context = constructed_context()
  for seed in 1U..<3000U {
    let has_scopes = seed % 2 == 0
    let types = constructed_types.length() - (if has_scopes { 0 } else { 2 })
    let root = constructed_graph(seed, types)
    let nodes = object_nodes(context, root)
    expect_described(root, nodes, has_scopes, "seed \{seed}")
  }
}
