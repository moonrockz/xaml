///|
/// Owner types and properties in a registry of their own.
///
/// `Control` and `Panel` derive from `UIElement`, and `Button` from `Control`. `Ellipse` derives from `Shape`.
priv struct Ui {
  registry : @dependency.PropertyRegistry
  owners : Map[String, @dependency.OwnerType]
  /// The prefixes that stand for the owner types, besides none.
  prefixes : Array[String]
  /// What the resolver was asked for.
  asked : Array[String]
}

///|
fn Ui::new(prefixes~ : Array[String] = ["local"]) -> Ui raise {
  let registry = @dependency.PropertyRegistry::new()
  let ui = { registry, owners: Map([]), prefixes, asked: [], }
  ui.add("UIElement")
  ui.add("TextElement")
  ui.add("Control", base="UIElement")
  ui.add("Button", base="Control")
  ui.add("Panel", base="UIElement")
  ui.add("Grid", base="Panel")
  ui.add("SolidColorBrush")
  ui.add("Shape")
  ui.add("Ellipse", base="Shape")
  ignore(
    @dependency.register_attached(
      "Row",
      ui.owner("Grid"),
      @dependency.int_key,
      default_value=0,
      registry~,
    ),
  )
  let font_size = ui.int("FontSize", "TextElement", 12)
  ignore(font_size.add_owner(ui.owner("Control"), registry~))
  ignore(ui.int("Color", "SolidColorBrush", 0))
  ui
}

///|
fn Ui::add(self : Ui, name : String, base? : String) -> Unit raise {
  self.owners[name] = @dependency.register_owner_type(
    name,
    base?=base.map(base => self.owners[base]),
    registry=self.registry,
  )
}

///|
fn Ui::owner(self : Ui, name : String) -> @dependency.OwnerType {
  self.owners[name]
}

///|
/// A property with `Int` values.
fn Ui::int(
  self : Ui,
  name : String,
  owner : String,
  default_value : Int32,
) -> @dependency.DependencyProperty[Int32] raise {
  @dependency.register(
    name,
    self.owner(owner),
    @dependency.int_key,
    default_value~,
    registry=self.registry,
  )
}

///|
/// Finds the owner types, and as types of arguments `Int32` and `String` with the prefixes `sys`, `a` and `b`. `Kind` is no type of an
/// argument, and no error.
fn Ui::resolver(self : Ui) -> @path.PathResolver {
  let int_type = @path.ArgumentType::new("Int32", text => {
    @dependency.int_key.wrap(@string.parse_int(text, radix=10))
  })
  let string_type = @path.ArgumentType::new("String", text => {
    @dependency.string_key.wrap(text)
  })
  @path.PathResolver::new(
    owner=(prefix, name) => {
      self.asked.push("\{prefix.unwrap_or("")}:\{name}")
      if prefix is Some(prefix) && !self.prefixes.contains(prefix) {
        raise UnknownPrefix
      }
      guard self.owners.get(name) is Some(owner) else { raise UnknownType }
      owner
    },
    argument_type=(prefix, name) => {
      self.asked.push("\{prefix.unwrap_or("")}:\{name}")
      match (prefix, name) {
        (None, "Kind") => None
        (Some("sys" | "a" | "b"), "Int32") => Some(int_type)
        (Some("sys" | "a" | "b"), "String") => Some(string_type)
        (None | Some("sys" | "a" | "b"), _) => raise UnknownType
        _ => raise UnknownPrefix
      }
    },
  )
}

///|
fn Ui::parse(self : Ui, text : String) -> @path.PropertyPath raise {
  @path.parse(text, resolver=self.resolver(), registry=self.registry)
}

///|
/// The parts of a path, without the spelling of the types: names in quotes, `<Owner.Member>`, and arguments in brackets, such as
/// `"0"` and `Int32 "42" = 42`.
fn describe(path : @path.PropertyPath) -> String {
  path
  .segments()
  .iter()
  .map(segment => {
    match segment {
      Property(name) => @debug.to_string(name)
      Qualified(Dependency(property), ..) => "<\{property}>"
      Qualified(Registered(owner, name), ..) => "<\{owner}.\{name} registered>"
      Indexer(arguments) =>
        "[\{arguments.iter().map(describe_argument).collect().join(", ")}]"
    }
  })
  .collect()
  .join(" ")
}

///|
fn describe_argument(argument : @path.PathArgument) -> String {
  match argument {
    Text(text) => @debug.to_string(text)
    Typed(type_name~, text~, value~, ..) =>
      "\{type_name} \{@debug.to_string(text)} = \{show(value)}"
  }
}

///|
/// A value of the types that the tests use.
fn show(value : @dependency.AnyValue) -> String {
  if @dependency.int_key.unwrap(value) is Some(value) {
    "\{value}"
  } else if @dependency.string_key.unwrap(value) is Some(value) {
    @debug.to_string(value)
  } else {
    "a \{value.key_id()}"
  }
}

///|
/// The description of the path, or the code and range of the error, with its message.
fn Ui::read(self : Ui, text : String) -> String raise {
  let path = self.parse(text) catch {
    @path.PathParseError(code~, message~, start~, end~) =>
      return "\{@debug.to_string(code)} [\{start}, \{end}): \{message}"
    error => raise error
  }
  describe(path)
}

///|
/// The text of the error with which `f` fails.
fn[T] failure(f : () -> T raise) -> String raise {
  try f() catch {
    @dependency.DependencyError::_ as error => error.to_string()
    @path.PathSetError::_ as error => error.to_string()
    error => raise error
  } noraise {
    _ => fail("expected an error")
  }
}
