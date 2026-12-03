// Event members in the object writer: their nodes reach the adder unchanged.

///|
/// The text of `text`, a document with the standard declarations, that `span` covers.
fn covered(text : String, span : @nodes.SourceSpan?) -> String {
  match span {
    Some(span) => text[span.start.offset:span.end.offset].to_owned()
    None => "no span"
  }
}

///|
/// An adder that records the type that it gets, the nodes with the text that each covers in `text`, and the
/// text that the member covers.
fn recorded_adder(
  trace : Array[String],
  name : String,
  text~ : String = "",
) -> @schema.EventAdder {
  (type_, target, nodes, span, handlers) => {
    assert_true(element_of(target).type_name == type_.name)
    assert_true(handlers is None)
    let nodes = nodes
      .iter()
      .map(entry => "\{entry.0.describe()} at \{covered(text, entry.1)}")
      .collect()
    trace.push(
      "\{type_.name.name}.\{name} [\{nodes.join(", ")}] at \{covered(text, span)}",
    )
  }
}

///|
/// `Button` with the event `Tapped`, `UIElement` with the attached event `Hovered`, and `EchoExtension`,
/// which records its constructor and its value.
fn tapped_context(
  trace : Array[String],
  text : String,
) -> @schema.SchemaContext raise {
  let text = document(text)
  context_of([
    recorded_type(trace, ui("Button"), members=[
      ("Content", @schema.object_type),
    ]).add_event_member("Tapped", adder=recorded_adder(trace, "Tapped", text~)),
    @schema.XamlTypeDefinition::new("urn:ui", "UIElement").add_event_member(
      "Hovered",
      adder=recorded_adder(trace, "Hovered", text~),
      attached=true,
    ),
    recorded_type(trace, local_type("EchoExtension"))
    .add_constructor(
      [@schema.XamlParameter::new("value", @schema.object_type)],
      (_, _) => {
        trace.push("new EchoExtension with an argument")
        new_element(local_type("EchoExtension"), trace)
      },
    )
    .markup_extension((_, _) => {
      trace.push("EchoExtension gives its value")
      Null
    }),
    recorded_type(trace, local_type("Point"), type_converter=point_converter),
  ])
}

///|
/// What loading `text` records.
fn event_trace(text : String) -> Array[String] raise {
  let trace = []
  ignore(load(tapped_context(trace, text), text))
  trace
}

///|
test "member dispatched to an adder" {
  assert_eq(event_trace("<Button Tapped=\"OnTap\" Content=\"OK\"/>"), [
    "new Button", "Button.Tapped [value String(\"OnTap\") at OnTap] at Tapped=\"OnTap\"",
    "Button.Content = \"OK\"",
  ])
}

///|
test "attached event dispatched to an adder" {
  assert_eq(event_trace("<Button UIElement.Hovered=\"OnHover\"/>"), [
    "new Button", "Button.Hovered [value String(\"OnHover\") at OnHover] at UIElement.Hovered=\"OnHover\"",
  ])
}

///|
test "value node passed unchanged" {
  assert_eq(event_trace("<Button Tapped=\" On Tap \"/>"), [
    "new Button", "Button.Tapped [value String(\" On Tap \") at  On Tap ] at Tapped=\" On Tap \"",
  ])
}

///|
test "markup extension in an event member" {
  assert_eq(event_trace("<Button Tapped=\"{local:Echo hi}\"/>"), [
    "new Button", "Button.Tapped [start object {urn:local}EchoExtension at {local:Echo] at Tapped=\"{local:Echo hi}\"",
  ])
}

///|
test "objects in an event member" {
  // Nothing in the event member is constructed or resolved.
  let button = ui("Button")
  let trace = []
  let context = tapped_context(trace, "<Button/>")
  ignore(
    load_nodes(
      context,
      object(button, [
        prop(button, "Tapped", [
          [declare_ns("z", "urn:z")],
          object(ui("Missing"), [
            prop(button, "Nothing", [object(button, []), text("a")]),
          ]),
          got([object(button, [])]),
          text("b"),
        ]),
        prop(button, "Content", [text("OK")]),
      ]),
    ),
  )
  assert_eq(trace, [
    "new Button", "Button.Tapped [start object {urn:ui}Missing at no span, get object at no span, value String(\"b\") at no span] at no span",
    "Button.Content = \"OK\"",
  ])
}

///|
test "two value nodes in an event member" {
  let trace = []
  // The spans cover some characters of `<Button`.
  let span = (start : Int32, end : Int32) => {
    let at = (offset : Int32) => @nodes.SourcePosition::{
      line: 1,
      column: offset + 1,
      offset,
    }
    Some(@nodes.SourceSpan::{ start: at(start), end: at(end), })
  }
  let reader = @nodes.NodeListReader::with_spans([
    (StartObject(ui("Button")), span(0, 7)),
    (StartMember(Member(owner=ui("Button"), name="Tapped")), span(1, 3)),
    (Value(String("A")), span(3, 5)),
    (Value(String("B")), span(5, 7)),
    (EndMember, None),
    (EndObject, None),
  ])
  @nodes.transfer(
    reader,
    @writer.XamlObjectWriter::new(tapped_context(trace, "<Button/>")),
  )
  assert_eq(trace, [
    "new Button", "Button.Tapped [value String(\"A\") at tt, value String(\"B\") at on] at Bu",
  ])
}

///|
test "empty event member" {
  assert_eq(event_trace("<Button><Button.Tapped></Button.Tapped></Button>"), [
    "new Button", "Button.Tapped [] at <Button.Tapped>",
  ])
}

///|
test "two spellings of one event" {
  let text = "<Button Tapped=\"A\" Button.Tapped=\"B\"/>"
  let trace = []
  expect_load_error(
    tapped_context(trace, text),
    text,
    ["Tapped"],
    "Button.Tapped=\"B\"",
  )
  assert_eq(trace.length(), 2)
}

///|
test "an adder that fails" {
  let context = context_of([
    recorded_type([], ui("Button")).add_event_member("Tapped", adder=(
      _,
      _,
      _,
      _,
      _,
    ) => raise @schema.ValueError("no handler OnTap")),
  ])
  expect_load_error(
    context,
    "<Button Tapped=\"OnTap\"/>",
    ["{urn:ui}Button", "Tapped", "no handler OnTap"],
    "Tapped=\"OnTap\"",
  )
}

///|
test "events on an object from text" {
  let context = tapped_context([], "<local:Point/>")
  let point = (event : Array[@nodes.XamlNode]) => {
    object(local_type("Point"), [
      directive("_Initialization", [text("1 2")]),
      event,
    ])
  }
  ignore(
    load_nodes(
      context,
      point(attached(ui("UIElement"), "Hovered", [text("a")])),
    ),
  )
  expect_node_error(
    context,
    point(prop(ui("Button"), "Tapped", [text("a")])),
    4,
    ["Tapped"],
  )
}

///|
test "attached event on a value that is no object handle" {
  expect_load_error(
    tapped_context([], "<x:Int32/>"),
    "<x:Int32 UIElement.Hovered=\"a\"/>",
    ["Hovered", "Int32"],
    "UIElement.Hovered=\"a\"",
  )
}

///|
test "an inherited event adder without a base view" {
  // The adder gets the handle and the type of the `Button`, though `Button` has no view of its base.
  let trace = []
  let context = context_of([
    @schema.XamlTypeDefinition::new("urn:ui", "Control")
    .object_key(control_key)
    .add_event_member("Tapped", adder=(type_, target, _, _, _) => {
      assert_true(control_key.unwrap(target) is None)
      assert_true(push_button_key.unwrap(target) is Some(_))
      trace.push("\{type_.name} \{target.type_name()}")
    }),
    @schema.XamlTypeDefinition::new("urn:ui", "Button", base_type=ui("Control"))
    .object_key(push_button_key)
    .add_constructor([], (_, _) => {
      Object(push_button_key.wrap(ui("Button"), { control: { trace, }, }))
    }),
  ])
  ignore(load(context, "<Button Tapped=\"OnTap\"/>"))
  assert_eq(trace, ["{urn:ui}Button {urn:ui}Button"])
}

///|
test "an adder that fails at a value" {
  let fail_at = (with_span : Bool) => {
    context_of([
      recorded_type([], ui("Button")).add_event_member("Tapped", adder=(
        _,
        _,
        nodes,
        _,
        _,
      ) => {
        let (node, span) = nodes[0]
        let span = if with_span { span } else { None }
        raise @nodes.XamlWriteError::InvalidNode(
          node~,
          index=0,
          message="no handler here",
          span~,
        )
      }),
    ])
  }
  let text = "<Button Tapped=\"OnTap\"/>"
  expect_load_error(fail_at(true), text, ["no handler here"], "OnTap")
  // Without a place the member is the place.
  expect_load_error(
    fail_at(false),
    text,
    ["no handler here"],
    "Tapped=\"OnTap\"",
  )
}
