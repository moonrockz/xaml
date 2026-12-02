// Random documents with markup compatibility. A draft has each document twice: with the markup, and with the markup
// resolved by hand, which must give the same nodes.

///|
/// The declarations of a draft. The schema context registers nothing in the namespaces of `d` and `v2`, the host
/// understands that of `h`, and that of `old` is read as `urn:ui`, which the resolved document declares.
let draft_declarations : Spelling = {
  let common = " xmlns='urn:ui' xmlns:u='urn:ui' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' xmlns:local='urn:local' xmlns:mc='http://schemas.openxmlformats.org/markup-compatibility/2006' xmlns:d='urn:design' xmlns:v2='urn:v2' xmlns:h='urn:host'"
  ("\{common} xmlns:old='urn:old'", "\{common} xmlns:old='urn:ui'")
}

///|
priv struct MarkupDraft {
  state : Ref[UInt32]
  marked : StringBuilder
  resolved : StringBuilder
}

///|
/// What holds for the markup at one place of a draft.
priv struct MarkupScope {
  /// The prefixes whose namespaces are ignorable. The other prefixes with unknown namespaces are `d` and `v2`.
  ignored : Array[String]
  /// The wrappers of each of these prefixes.
  wrappers : Map[String, Array[String]]
  /// Whether a wrapper around it declares the prefix `w` for `urn:ui`.
  has_wrapper_prefix : Bool
}

///|
/// The branches of one alternate content so far.
priv struct Branches {
  mut has_choice : Bool
  mut is_decided : Bool
  mut has_fallback : Bool
}

///|
/// A name or an attribute, with and without the markup.
type Spelling = (String, String)

///|
fn MarkupDraft::chance(self : MarkupDraft, percent : Int32) -> Bool {
  next_random(self.state, 100) < percent
}

///|
fn[T] MarkupDraft::pick(self : MarkupDraft, values : Array[T]) -> T {
  values[next_random(self.state, values.length())]
}

///|
fn MarkupDraft::write(self : MarkupDraft, spelling : Spelling) -> Unit {
  self.marked.write_string(spelling.0)
  self.resolved.write_string(spelling.1)
}

///|
/// Write `text`, which markup compatibility removes. A tag parts the text around it as a comment does.
fn MarkupDraft::write_removed(self : MarkupDraft, text : String) -> Unit {
  self.write((text, if text.has_suffix(">") { "<!-- -->" } else { "" }))
}

///|
/// Random compatibility attributes, and the scope of an element in `outer` that has them.
fn MarkupDraft::lists(
  self : MarkupDraft,
  outer : MarkupScope,
) -> (MarkupScope, Array[Spelling]) {
  let attributes = []
  let mut scope = outer
  if self.chance(30) {
    let listed = ["d", "v2"].filter(_ => self.chance(60))
    let wrappers = outer.wrappers.copy()
    let entries = []
    for prefix in listed {
      if self.chance(60) {
        let names = self.pick([
          ["Group"],
          ["Box"],
          ["Group", "Box"],
          ["*"],
          ["Other"],
        ])
        wrappers.set(prefix, names)
        entries.append(names.map(name => "\{prefix}:\{name}"))
      }
    }
    let understood = self.pick([[], [], ["x"], ["h", "old"], ["mc", "xml"]])
    attributes.push(
      ("mc:Ignorable='\{self.list([..understood, ..listed])}'", ""),
    )
    if !entries.is_empty() || self.chance(10) {
      attributes.push(("mc:ProcessContent='\{self.list(entries)}'", ""))
    }
    if listed.get(0) is Some(prefix) && self.chance(20) {
      attributes.push(("mc:PreserveElements='\{prefix}:Note'", ""))
      attributes.push(("mc:PreserveAttributes='\{prefix}:*'", ""))
    }
    let ignored = outer.ignored +
      listed.filter(prefix => !outer.ignored.contains(prefix))
    scope = { ..outer, ignored, wrappers, }
  }
  if self.chance(8) {
    attributes.push(("mc:MustUnderstand='\{self.list(["x", "h", "u"])}'", ""))
  }
  (scope, attributes)
}

///|
/// `entries` as a list with some more spaces than it needs.
fn MarkupDraft::list(self : MarkupDraft, entries : Array[String]) -> String {
  let space = if self.chance(20) { " " } else { "" }
  space + entries.join(" " + space) + space
}

///|
/// Attributes of unknown namespaces on an element with `scope`.
fn MarkupDraft::unknown_attributes(
  self : MarkupDraft,
  scope : MarkupScope,
) -> Array[Spelling] {
  let attributes = []
  for prefix in ["d", "v2"] {
    if self.chance(20) {
      // Ignored text is not read as a markup extension.
      let is_ignored = scope.ignored.contains(prefix)
      let value = if is_ignored {
        self.pick(["1", "{", "{zz:Any}"])
      } else {
        "1"
      }
      let text = "\{prefix}:Hint='\{value}'"
      attributes.push((text, if is_ignored { "" } else { text }))
    }
  }
  attributes
}

///|
/// `attributes` in a random order.
fn MarkupDraft::write_attributes(
  self : MarkupDraft,
  attributes : Array[Spelling],
) -> Unit {
  let rest = attributes.copy()
  while !rest.is_empty() {
    let (marked, resolved) = rest.remove(next_random(self.state, rest.length()))
    self.write((" " + marked, if resolved == "" { "" } else { " " + resolved }))
  }
}

///|
/// Whether an element `name` with `scope` goes, and whether its content stays then.
fn MarkupScope::fate(self : MarkupScope, name : String) -> (Bool, Bool) {
  guard name.split(":").map(part => part.to_owned()).collect()
    is [prefix, local_name] &&
    self.ignored.contains(prefix) else {
    return (false, false)
  }
  let names = self.wrappers.get_or_default(prefix, [])
  (true, names.contains(local_name) || names.contains("*"))
}

///|
/// Write an element in the content of `owner`, if that is an element that can have members.
fn MarkupDraft::element(
  self : MarkupDraft,
  outer : MarkupScope,
  depth : Int32,
  owner : Spelling?,
) -> Unit {
  let (scope, lists) = self.lists(outer)
  let name = self.pick([
    "Panel", "Panel", "Button", "Button", "Label", "old:Panel", "local:Box", "local:StringList",
    "h:Thing", "d:Note", "d:Group", "d:Group", "d:Box", "v2:Group", "v2:Box",
  ])
  let attributes = lists + self.unknown_attributes(scope)
  match scope.fate(name) {
    (false, _) => self.kept_element(scope, name, attributes, ("", ""), depth)
    (true, true) => {
      let scope = self.removed_start(scope, name, attributes)
      self.content(scope, depth - 1, owner)
      self.write_removed("</\{name}>")
    }
    (true, false) => self.dropped_element(name, attributes)
  }
}

///|
/// Write the start tag of a wrapper. The result is the scope in it.
fn MarkupDraft::removed_start(
  self : MarkupDraft,
  scope : MarkupScope,
  name : String,
  attributes : Array[Spelling],
) -> MarkupScope {
  self.write_removed("<\{name}")
  let extra = ["Foo='1'", "x:Key='a'", "xml:space='preserve'"].filter(_ => {
    self.chance(10)
  })
  let has_wrapper_prefix = self.chance(30)
  if has_wrapper_prefix {
    extra.push("xmlns:w='urn:ui'")
  }
  self.write_attributes(
    attributes.map(a => (a.0, "")) + extra.map(text => (text, "")),
  )
  self.write_removed(">")
  {
    ..scope,
    has_wrapper_prefix: scope.has_wrapper_prefix || has_wrapper_prefix,
  }
}

///|
fn MarkupDraft::dropped_element(
  self : MarkupDraft,
  name : String,
  attributes : Array[Spelling],
) -> Unit {
  self.write_removed("<\{name}")
  self.write_attributes(attributes.map(a => (a.0, "")))
  if self.chance(30) {
    self.write_removed("/>")
  } else {
    self.write_removed(">")
    self.dropped_content()
    self.write_removed("</\{name}>")
  }
}

///|
/// Write content that nothing looks at, apart from XML.
fn MarkupDraft::dropped_content(self : MarkupDraft) -> Unit {
  while self.chance(50) {
    self.write_removed(
      self.pick([
        "text<!-- -->", "<a/>", "<mc:Bogus/>", "<mc:Choice/>", "<mc:Fallback>a</mc:Fallback>",
        "<mc:AlternateContent/>", "<Button mc:Ignorable='zz' mc:Bogus='1'/>", "<d:Group><Button/></d:Group>",
        "<Panel><Button.Nope.No a='1'/></Panel>",
      ]),
    )
  }
}

///|
/// Write an element that stays.
fn MarkupDraft::kept_element(
  self : MarkupDraft,
  scope : MarkupScope,
  name : String,
  attributes : Array[Spelling],
  declarations : Spelling,
  depth : Int32,
) -> Unit {
  let tag = if !name.contains(":") &&
    scope.has_wrapper_prefix &&
    self.chance(50) {
    ("w:\{name}", "u:\{name}")
  } else {
    (name, name)
  }
  self.write(("<\{tag.0}", "<\{tag.1}"))
  self.write(declarations)
  let own = [
    "Tag='a'", "Content='{x:Null}'", "Content='b'", "x:Key='k'", "x:Uid='{}{'", "xmlns:n='urn:n'",
    "xml:space='preserve'", "xml:space='default'",
  ]
  let named = []
  for text in own {
    let name = text.split("=").next()
    if self.chance(10) &&
      !named.iter().any((other : String) => other.split("=").next() == name) {
      named.push(text)
    }
  }
  self.write_attributes(attributes + named.map(text => (text, text)))
  if self.chance(25) {
    self.write(("/>", "/>"))
  } else {
    self.write((">", ">"))
    self.content(scope, depth - 1, Some(tag))
    self.write(("</\{tag.0}>", "</\{tag.1}>"))
  }
}

///|
/// Write content of the element `owner`, or of a property element.
fn MarkupDraft::content(
  self : MarkupDraft,
  scope : MarkupScope,
  depth : Int32,
  owner : Spelling?,
) -> Unit {
  while self.chance(60) {
    let choice = next_random(self.state, 10)
    if choice < 4 || depth <= 0 {
      self.text()
    } else if choice < 8 {
      self.element(scope, depth, owner)
    } else if choice == 8 {
      self.alternate_content(scope, depth, owner)
    } else if owner is Some(owner) {
      let property = self.pick(["Content", "Tag", "Children", "Nope"])
      let (inner, lists) = self.lists(scope)
      // A property element can go too. The elements that go are enough.
      guard inner.fate(owner.0) is (false, _) else { continue }
      let hints = self.unknown_attributes(inner).filter(a => a.1 == "")
      self.write(("<\{owner.0}.\{property}", "<\{owner.1}.\{property}"))
      self.write_attributes(lists + hints)
      self.write((">", ">"))
      self.content(inner, depth - 1, None)
      self.write(("</\{owner.0}.\{property}>", "</\{owner.1}.\{property}>"))
    }
  }
}

///|
fn MarkupDraft::text(self : MarkupDraft) -> Unit {
  let text = self.pick([
    " ", "\n  ", "a", " a ", "b  c", "&#13;", "<![CDATA[ d ]]>", "<!-- -->",
  ])
  self.write((text, text))
}

///|
fn MarkupDraft::alternate_content(
  self : MarkupDraft,
  outer : MarkupScope,
  depth : Int32,
  owner : Spelling?,
) -> Unit {
  let (scope, lists) = self.lists(outer)
  let scope = self.removed_start(
    scope,
    "mc:AlternateContent",
    lists + self.unknown_attributes(scope),
  )
  let branches = { has_choice: false, is_decided: false, has_fallback: false, }
  self.branches(scope, depth, owner, branches)
  if !branches.has_choice {
    self.choice(scope, depth, owner, branches)
  }
  self.write_removed("</mc:AlternateContent>")
}

///|
/// Write children of alternate content.
fn MarkupDraft::branches(
  self : MarkupDraft,
  scope : MarkupScope,
  depth : Int32,
  owner : Spelling?,
  branches : Branches,
) -> Unit {
  while self.chance(70) {
    match next_random(self.state, 6) {
      0 => self.text()
      1 => {
        let (inner, lists) = self.lists(scope)
        let name = self.pick(["d:Note", "d:Group", "v2:Box"])
        match inner.fate(name) {
          // It would be an error, or it would stay if it has lists.
          (false, _) => ()
          (true, true) => {
            let inner = self.removed_start(inner, name, lists)
            self.branches(inner, depth, owner, branches)
            self.write_removed("</\{name}>")
          }
          (true, false) => self.dropped_element(name, lists)
        }
      }
      2 if branches.has_choice && !branches.has_fallback => {
        branches.has_fallback = true
        self.branch(
          scope,
          depth,
          owner,
          "mc:Fallback",
          [],
          !branches.is_decided,
        )
      }
      _ if !branches.has_fallback => self.choice(scope, depth, owner, branches)
      _ => ()
    }
  }
}

///|
fn MarkupDraft::choice(
  self : MarkupDraft,
  scope : MarkupScope,
  depth : Int32,
  owner : Spelling?,
  branches : Branches,
) -> Unit {
  let understood = [["x"], ["h", "local"], ["old", "mc"]]
  let other = [["d"], ["x", "v2", "zz"], ["d", "h"]]
  if branches.is_decided {
    other.append([["zz"], [" "]])
  }
  let is_understood = self.chance(40)
  let requires = self.list(
    self.pick(if is_understood { understood } else { other }),
  )
  let is_selected = is_understood && !branches.is_decided
  branches.has_choice = true
  branches.is_decided = branches.is_decided || is_selected
  self.branch(
    scope,
    depth,
    owner,
    "mc:Choice",
    [("Requires='\{requires}'", "")],
    is_selected,
  )
}

///|
fn MarkupDraft::branch(
  self : MarkupDraft,
  outer : MarkupScope,
  depth : Int32,
  owner : Spelling?,
  name : String,
  attributes : Array[Spelling],
  is_selected : Bool,
) -> Unit {
  let (scope, lists) = self.lists(outer)
  let hints = self.unknown_attributes(scope).filter(a => a.1 == "")
  let attributes = attributes + lists + hints
  if !is_selected {
    self.dropped_element(name, attributes)
    return
  }
  self.write_removed("<\{name}")
  self.write_attributes(attributes)
  self.write_removed(">")
  self.content(scope, depth - 1, owner)
  self.write_removed("</\{name}>")
}

///|
/// A random document with markup compatibility, and the document with the markup resolved. The root element of the first
/// may be a wrapper.
fn draft_document(state : Ref[UInt32]) -> (String, String, Bool) {
  let draft = { state, marked: StringBuilder(), resolved: StringBuilder(), }
  let outer = { ignored: [], wrappers: Map([]), has_wrapper_prefix: false, }
  let declarations = draft_declarations
  let name = draft.pick(["Panel", "Panel", "Button", "Label", "h:Thing"])
  let is_wrapped = draft.chance(15)
  if is_wrapped {
    draft.write_removed(
      "<d:Group\{declarations.0} mc:Ignorable='d' mc:ProcessContent='d:Group'> ",
    )
    if draft.chance(30) {
      draft.write_removed("<d:Note>a</d:Note><d:Group/>\n")
    }
    let inner = { ..outer, ignored: ["d"], wrappers: { "d": ["Group"] }, }
    let (scope, lists) = draft.lists(inner)
    draft.kept_element(scope, name, lists, ("", declarations.1), 4)
    // Nothing looks at the content from the second object on.
    draft.write_removed("text<Label/>")
    draft.dropped_content()
    draft.write_removed("</d:Group>")
  } else {
    let (scope, lists) = draft.lists(outer)
    draft.kept_element(
      scope,
      name,
      lists + draft.unknown_attributes(scope),
      declarations,
      4,
    )
  }
  (draft.marked.to_string(), draft.resolved.to_string(), is_wrapped)
}

///|
/// The fixture types, with `urn:old` as an old name of `urn:ui`.
fn draft_context() -> @schema.SchemaContext raise {
  let builder = @schema.SchemaContextBuilder::new()
  for definition in fixture_types() {
    ignore(builder.add_type(definition))
  }
  builder.add_namespace_subsumption(newer="urn:ui", older="urn:old").build()
}

///|
test "markup that is resolved by hand" {
  let state = Ref(20261202U)
  let context = draft_context()
  for _ in 0..<3000 {
    let (marked, resolved, is_wrapped) = draft_document(state)
    let nodes = document_nodes(marked, context, understood_namespaces=[
      "urn:host",
    ])
    let expected = document_nodes(resolved, context)
    // The declarations of a root element that goes give no nodes.
    if is_wrapped {
      ignore(expected.drain(0, 9))
    }
    if nodes != expected {
      fail("\{marked}\nis not read as\n\{resolved}")
    }
  }
}

///|
/// Documents that use every form of markup compatibility.
let marked_samples : Array[String] = [
  marked(
    "<Panel mc:Ignorable=\"d v2\" mc:ProcessContent=\"d:Group v2:*\" mc:PreserveElements=\"d:Note\" mc:PreserveAttributes=\"d:*\" d:Width=\"1\">a <d:Note>b</d:Note> c<d:Group xmlns:w=\"urn:ui\"><w:Button/></d:Group></Panel>",
  ),
  marked(
    "<Panel mc:MustUnderstand=\"x u\"><mc:AlternateContent><mc:Choice Requires=\"v2 q\"><v2:Slider/></mc:Choice><mc:Choice Requires=\"u\">a</mc:Choice><mc:Fallback><Button/></mc:Fallback></mc:AlternateContent></Panel>",
  ),
  marked(
    "<d:Group mc:Ignorable=\"d\" mc:ProcessContent=\"d:Group\"> <d:Note/><Button>a<d:Group mc:Ignorable=\"v2\" v2:A=\"\"/></Button><a/></d:Group>",
  ),
]

///|
let marked_fragments : Array[String] = [
  "<", ">", "/", "\"", " ", ":", "*", "d", "q", "d:*", "d:Group ", "mc:", "text",
  " mc:Ignorable=\"d\"", " mc:Ignorable=\"\"", " mc:ProcessContent=\"d:*\"", " mc:MustUnderstand=\"v2\"",
  " Requires=\"u\"", " Requires=\"\"", " xmlns:mc=\"urn:mc\"", " xmlns:d=\"urn:ui\"",
  " xmlns:u=\"urn:u\"", "<d:Note/>", "<d:Group>", "</d:Group>", "<mc:AlternateContent>",
  "</mc:AlternateContent>", "<mc:Choice Requires=\"u\">", "</mc:Choice>", "<mc:Choice Requires=\"v2\"/>",
  "<mc:Fallback>", "</mc:Fallback>", "<mc:Fallback/>",
]

///|
test "mutated compatibility markup never gives a panic" {
  check_mutations(marked_samples, marked_fragments, fixture_context())
}
