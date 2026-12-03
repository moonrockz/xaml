// Random trees of controls are the same after saving and parsing them.

///|
using @fixtures {random}

///|
/// A dependency property of some of the three types of controls, with the values that it gets.
priv struct RandomProperty {
  info : @dependency.PropertyInfo
  /// The types by their index.
  types : Array[Int32]
  values : Array[@dependency.AnyValue]
  key : @dependency.PropertyKeyInfo?
}

///|
/// `Grid` has children, `Card` has content, and `Label` has neither.
priv struct RandomControls {
  registry : @dependency.PropertyRegistry
  types : Array[@dependency.OwnerType]
  content : @dependency.DependencyProperty[@dependency.DependencyObject?]
  properties : Array[RandomProperty]
  context : @schema.SchemaContext
}

///|
/// What code does with a property of an element.
priv enum Edit {
  Set(Int32)
  SetCurrent(Int32)
  Clear
}

///|
let optional_string_key : @dependency.ValueKey[String?] = @dependency.ValueKey::new(
  "String?",
)

///|
fn RandomControls::new() -> RandomControls raise {
  let ui = Ui::new()
  let registry = ui.registry
  let new_type = (name : String) => {
    @dependency.register_owner_type(name, base=ui.element, registry~)
  }
  let card = new_type("Card")
  let label = new_type("Label")
  let text_element = @dependency.register_owner_type("TextElement", registry~)
  let control = @dependency.register_owner_type("Control", registry~)
  let font_size = @dependency.register_attached(
    "FontSize",
    text_element,
    @dependency.double_key,
    default_value=12,
    registry~,
    metadata=@dependency.PropertyMetadata::new(inherits=true),
  )
  ignore(font_size.add_owner(control, registry~))
  let is_checked = @dependency.register(
    "IsChecked",
    label,
    @dependency.bool_key,
    default_value=false,
    registry~,
  )
  let text = @dependency.register(
    "Text",
    label,
    optional_string_key,
    default_value=Some(""),
    registry~,
  )
  let limited = @dependency.register(
    "Limited",
    ui.grid,
    @dependency.double_key,
    default_value=0,
    registry~,
    metadata=@dependency.PropertyMetadata::new(coerce=(_, value) => value.min(5)),
  )
  let total = @dependency.register_read_only(
    "Total",
    ui.grid,
    @dependency.int_key,
    default_value=0,
    registry~,
  )
  let content = @dependency.register(
    "Content",
    card,
    nullable_object_key,
    default_value=None,
    registry~,
    metadata=@dependency.PropertyMetadata::new(logical_content=value => value),
  )
  let context = context_of([
    object_definition("Element", ui.element, registry).add_dependency_member(
      "Width",
      ui.width,
      @schema.double_conversion,
    ),
    ui_definition("Control")
    .dependency_owner(control)
    .add_attached_dependency_member(
      "FontSize", font_size, @schema.double_conversion,
    ),
    ui_definition("TextElement")
    .dependency_owner(text_element)
    .add_attached_dependency_member(
      "FontSize", font_size, @schema.double_conversion,
    ),
    ui
    .grid_definition()
    .base_type(ui_type("Element"))
    .add_dependency_member("Limited", limited, @schema.double_conversion)
    .add_dependency_member("Total", total.property(), @schema.int_conversion),
    object_definition("Card", card, registry, base="Element")
    .add_dependency_member(
      "Content",
      content,
      @schema.PropertyConversion::dependency_object(ui_type("Element")).optional(),
    )
    .content_property("Content"),
    object_definition("Label", label, registry, base="Element")
    .add_dependency_member("IsChecked", is_checked, @schema.bool_conversion)
    .add_dependency_member("Text", text, @schema.string_conversion.optional())
    .add_dependency_member("FontSize", font_size, @schema.double_conversion),
  ])
  let property = (
    info : @dependency.PropertyInfo,
    types : Array[Int32],
    values : Array[@dependency.AnyValue],
  ) => RandomProperty::{ info, types, values, key: None, }
  let doubles = [0.0, 12, 5, 10, -0.5, 0.1, 1.0e300].map(value => {
    @dependency.double_key.wrap(value)
  })
  let texts = [
    "", "a", " a  b ", "{x", "{x:Null}", "<&\">'", "a\nb\tc", "\u{E9}\u{1F600}",
  ]
  let texts = texts.map(value => optional_string_key.wrap(Some(value)))
  texts.push(optional_string_key.wrap(None))
  let integers = [0, 1, -7].map(value => @dependency.int_key.wrap(value))
  {
    registry,
    types: [ui.grid, card, label],
    content,
    properties: [
      property(ui.width.info(), [0, 1, 2], doubles),
      property(font_size.info(), [0, 1, 2], doubles),
      property(ui.row.info(), [0, 1, 2], integers),
      property(limited.info(), [0], doubles),
      property(is_checked.info(), [2], [
        @dependency.bool_key.wrap(false),
        @dependency.bool_key.wrap(true),
      ]),
      property(text.info(), [2], texts),
      {
        ..property(total.property().info(), [0], integers),
        key: Some(total.info()),
      },
    ],
    context,
  }
}

///|
/// A tree as the steps that make it.
priv struct TreePlan {
  /// The type of each element and its parent, which comes before it.
  elements : Array[(Int32, Int32?)]
  /// The elements, properties and edits. The elements are linked before the one at `linked_at`.
  edits : Array[(Int32, Int32, Edit)]
  linked_at : Int32
}

///|
fn TreePlan::random(seed : UInt32, controls : RandomControls) -> TreePlan {
  let state = Ref(seed)
  let elements : Array[(Int32, Int32?)] = [(random(state, 3), None)]
  for _ in 0..<random(state, 12) {
    // A card takes one element, a label none.
    let parents = Array::makei(elements.length(), i => i).filter(i => {
      match elements[i].0 {
        0 => true
        1 => !elements.iter().any(element => element.1 == Some(i))
        _ => false
      }
    })
    if parents.is_empty() {
      break
    }
    elements.push(
      (random(state, 3), Some(parents[random(state, parents.length())])),
    )
  }
  let edits = []
  for _ in 0..<random(state, 40) {
    let element = random(state, elements.length())
    let property = random(state, controls.properties.length())
    let { types, values, key, .. } = controls.properties[property]
    if types.contains(elements[element].0) {
      let value = random(state, values.length())
      let edit = match random(state, 5) {
        0 => Clear
        1 if key is None => SetCurrent(value)
        _ => Set(value)
      }
      edits.push((element, property, edit))
    }
  }
  { elements, edits, linked_at: random(state, edits.length() + 1), }
}

///|
/// The elements of the plan.
fn TreePlan::make(
  self : TreePlan,
  controls : RandomControls,
) -> Array[@dependency.DependencyObject] raise {
  let { registry, types, content, properties, context, } = controls
  let objects = self.elements.map(element => {
    if element.0 == 0 {
      loaded("<Grid/>", context)
    } else {
      @dependency.DependencyObject::new(types[element.0], registry~)
    }
  })
  let link = () => {
    for i, element in self.elements {
      if element.1 is Some(parent) {
        if self.elements[parent].0 == 0 {
          children_of(objects[parent]).add(objects[i])
        } else {
          objects[parent].set_value(content, Some(objects[i]))
        }
      }
    }
  }
  for i, step in self.edits {
    if i == self.linked_at {
      link()
    }
    let (element, property, edit) = step
    let object = objects[element]
    let { info, values, key, .. } = properties[property]
    match (edit, key) {
      (Clear, None) => info.clear_value(object)
      (Clear, Some(key)) => info.clear_with_key(object, key)
      (Set(value), None) => info.set_value(object, values[value])
      (Set(value), Some(key)) => info.set_with_key(object, key, values[value])
      (SetCurrent(value), _) => info.set_current_value(object, values[value])
    }
  }
  if self.linked_at == self.edits.length() {
    link()
  }
  objects
}

///|
test "random trees of controls" {
  let controls = RandomControls::new()
  let { properties, context, .. } = controls
  let same = (
    info : @dependency.PropertyInfo,
    a : @dependency.AnyValue?,
    b : @dependency.AnyValue?,
  ) => {
    match (a, b) {
      (Some(a), Some(b)) => info.equal_values(a, b)
      (None, None) => true
      _ => false
    }
  }
  let mut compared = 0
  for seed in 0U..<600U {
    let objects = TreePlan::random(seed, controls).make(controls)
    let root = objects[0]
    let again = loaded_again(root, context)
    let mut count = 0
    let pending = [(root, again)]
    while pending.pop() is Some((object, again)) {
      count += 1
      assert_eq(object.owner_type(), again.owner_type())
      for property in properties {
        let info = property.info
        let written = if property.key is None {
          info.read_local_value(object)
        } else {
          // A read-only property is not in the document.
          None
        }
        if !same(info, written, info.read_local_value(again)) {
          fail("seed \{seed}: the local value of \{info}")
        }
        // A current value is not coerced, and the local value that it becomes is.
        if property.key is None &&
          info.name() != "Limited" &&
          !info.equal_values(info.get_value(object), info.get_value(again)) {
          fail("seed \{seed}: the value of \{info}")
        }
        if written is Some(_) {
          compared += 1
        }
      }
      let children = object.logical_children()
      let children_again = again.logical_children()
      assert_eq(children.length(), children_again.length())
      for i, child in children {
        pending.push((child, children_again[i]))
      }
    }
    assert_eq(count, objects.length())
    assert_eq(saved(root, context), saved(again, context))
  }
  assert_true(compared > 2000)
}
