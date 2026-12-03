// Random documents and some written by hand: the graph of a document is the same after it is saved and parsed again.

///|
/// The names that references in a name scope can have.
priv struct DraftScope {
  depth : Int32
  names : Array[String]
  outer : DraftScope?
}

///|
fn DraftScope::all(self : DraftScope) -> Array[String] {
  let names = []
  for next = Some(self) {
    guard next is Some(scope) else { break names }
    names.append(scope.names)
    continue scope.outer
  }
}

///|
/// A random document while it is written.
priv struct Draft {
  state : Ref[UInt32]
  mode : @xaml.WriterMode
  /// How many objects can still be written.
  mut budget : Int32
  parts : Array[Ref[String]]
  /// The parts that get a name of their scope in the end, which can come later in the document.
  open : Array[(DraftScope, Ref[String])]
}

///|
fn Draft::chance(self : Draft, one_in : Int32) -> Bool {
  random(self.state, one_in) == 0
}

///|
fn[T] Draft::pick(self : Draft, choices : ArrayView[T]) -> T {
  choices[random(self.state, choices.length())]
}

///|
fn Draft::write(self : Draft, text : String) -> Unit {
  self.parts.push(Ref(text))
}

///|
/// A name of `scope` or of a scope around it.
fn Draft::write_name(self : Draft, scope : DraftScope) -> Unit {
  let name = Ref("")
  self.parts.push(name)
  self.open.push((scope, name))
}

///|
/// A text as it is in an attribute or in an element. A plain one has no white space, which the mode `SystemXaml` keeps
/// only in attributes.
fn Draft::text(
  self : Draft,
  is_attribute~ : Bool,
  is_plain~ : Bool = self.mode is SystemXaml && !is_attribute,
) -> String {
  let parts = if is_plain {
    ["a", "é", "&amp;", "&#x41;", "&lt;", "]", "="]
  } else {
    [
      "a", "b", " ", "  ", "\n", "&#x9;", "&#xD;", "&#xA;", "&amp;", "&lt;", "&quot;",
      "é", "{", "}", "=", ",", "&#x1F600;",
    ]
  }
  let count = 1 + random(self.state, 4)
  let text = Array::makei(count, _ => self.pick(parts)).join("")
  if is_attribute {
    if text.has_prefix("{") {
      "{}\{text}"
    } else {
      text
    }
  } else if self.chance(4) {
    "<![CDATA[<\{self.pick(["a", "&", "b\tc"])}>]]>"
  } else {
    text
  }
}

///|
/// Something between two elements that is no content.
fn Draft::write_gap(self : Draft) -> Unit {
  self.write(self.pick(["", "", "\n  ", "<!-- a < b -->", "\t<?note?> "]))
}

///|
/// The value of an attribute that takes every object.
fn Draft::write_attribute(
  self : Draft,
  name : String,
  scope : DraftScope?,
  is_plain~ : Bool,
) -> Unit {
  let quote = self.pick(["\"", "'"])
  self.write(" \{name}=\{quote}")
  match (scope, random(self.state, 6)) {
    (Some(scope), 0 | 1) => {
      self.write(
        self.pick(["{x:Reference ", "{x:Reference Name=", "{ y:Reference "]),
      )
      self.write_name(scope)
      self.write("}")
    }
    (_, 2) => self.write("{x:Null}")
    (_, 3) =>
      self.write(
        self.pick([
          "{x:Type Panel}", "{x:Type TypeName=y:String}", "{x:Static Shade.Dark}",
          "{x:Static Member=Dark, MemberType=Shade}", "{x:Array Type=x:String}",
          "{x:Type d:Dial}", "{x:Type Box(x:Int32)}",
        ]),
      )
    _ => self.write(self.text(is_attribute=true, is_plain~))
  }
  self.write(quote)
}

///|
/// The contents of a place that takes every object, as one element or a text.
fn Draft::write_value(self : Draft, scope : DraftScope?, depth : Int32) -> Unit {
  self.write_gap()
  self.write_object(scope, depth, None)
  self.write_gap()
}

///|
/// An object element, with the key `key` if there is one. Without a scope it has no names and no references.
fn Draft::write_object(
  self : Draft,
  scope : DraftScope?,
  depth : Int32,
  key : String?,
) -> Unit {
  let key_text = match key {
    Some(key) => " \{self.pick(["x", "y"])}:Key=\"\{key}\""
    None => ""
  }
  let is_small = self.budget <= 0 || depth > 6
  self.budget -= 1
  match random(self.state, if is_small { 9 } else { 24 }) {
    0 => self.write("<x:Null\{key_text}/>")
    1 =>
      self.write(
        "<x:String\{key_text}>\{self.text(is_attribute=false)}x</x:String>",
      )
    2 =>
      self.write(
        self.pick([
          "<x:Int32\{key_text}> 12 </x:Int32>",
          "<x:Double\{key_text}>1.50</x:Double>",
          "<y:Boolean\{key_text}>true</y:Boolean>",
          "<x:Char\{key_text}>&amp;</x:Char>",
          "<x:TimeSpan\{key_text}>1:02:03.5</x:TimeSpan>",
          "<x:Decimal\{key_text}>1.50</x:Decimal>",
          "<x:Uri\{key_text}>a b</x:Uri>",
          "<Level\{key_text}>High</Level>",
        ]),
      )
    3 =>
      self.write(
        self.pick([
          "<Point\{key_text} Grid.Row='1'>1 2</Point>",
          "<Point Y='2' X='1'\{key_text}/>",
          "<Point\{key_text}>1,2<Grid.Extra><x:Null/></Grid.Extra></Point>",
        ]),
      )
    4 =>
      self.write(
        self.pick([
          "<x:Type\{key_text} TypeName='Panel'/>",
          "<x:Type\{key_text} Type='d:Dial'/>",
          "<x:Static\{key_text} Member='Shade.Dark'/>",
          "<x:Array\{key_text} Type='x:Int32'><x:Int32>1</x:Int32><x:Int32/></x:Array>",
        ]),
      )
    5 | 6 | 7 =>
      match scope {
        Some(scope) =>
          if self.chance(2) {
            self.write("<x:Reference\{key_text}>")
            self.write_name(scope)
            self.write("</x:Reference>")
          } else {
            self.write("<y:Reference\{key_text} Name='")
            self.write_name(scope)
            self.write("'/>")
          }
        None => self.write("<Plain\{key_text}/>")
      }
    8 => self.write("<Slider\{key_text} Current='5' Maximum='7'/>")
    9 | 10 | 11 => self.write_element("Panel", scope, depth, key_text)
    12 | 13 => self.write_element("Stack", scope, depth, key_text)
    14 | 15 => self.write_element("Card", scope, depth, key_text)
    16 | 17 => self.write_element("Plain", scope, depth, key_text)
    18 => self.write_element("d:Dial", scope, depth, key_text)
    19 => self.write_element("Frame", scope, depth, key_text)
    20 => self.write_element("MadePen", scope, depth, key_text)
    21 => self.write_list("ItemList", scope, depth, key_text)
    22 => self.write_table("Lookup", scope, depth, key_text)
    _ => self.write_table("Worded", scope, depth, key_text)
  }
}

///|
/// The name of an object of `scope`, as an attribute.
fn Draft::write_own_name(
  self : Draft,
  scope : DraftScope?,
  attribute : String,
) -> Unit {
  if scope is Some(scope) && self.chance(3) {
    let name = "n\{scope.depth}_\{scope.names.length()}"
    scope.names.push(name)
    self.write(" \{attribute}=\"\{name}\"")
  }
}

///|
fn inner_scope(scope : DraftScope?) -> DraftScope? {
  scope.map(scope => { depth: scope.depth + 1, names: [], outer: Some(scope), })
}

///|
/// The items of a list between the tags that are open.
fn Draft::write_items(self : Draft, scope : DraftScope?, depth : Int32) -> Unit {
  let mut is_after_text = false
  for _ in 0..<random(self.state, 4) {
    if !is_after_text && self.chance(6) {
      self.write("a")
      is_after_text = true
    } else {
      self.write_object(scope, depth + 1, None)
      self.write_gap()
      is_after_text = false
    }
  }
}

///|
fn Draft::write_list(
  self : Draft,
  type_ : String,
  scope : DraftScope?,
  depth : Int32,
  key_text : String,
) -> Unit {
  self.write("<\{type_}\{key_text}")
  self.write_own_name(scope, "x:Name")
  self.write(">")
  self.write_items(scope, depth)
  self.write("</\{type_}>")
}

///|
/// The entries of a dictionary between the tags that are open.
fn Draft::write_entries(
  self : Draft,
  scope : DraftScope?,
  depth : Int32,
) -> Unit {
  for i in 0..<random(self.state, 4) {
    self.write_gap()
    match random(self.state, 5) {
      0 => {
        self.write("<Entry Id=\"k\{i}\">")
        self.write("<Entry.Next>")
        self.write_value(scope, depth + 1)
        self.write("</Entry.Next></Entry>")
      }
      1 => {
        self.write("<Plain>")
        self.write("<x:Key><x:String>k\{i}</x:String></x:Key>")
        self.write_value(scope, depth + 1)
        self.write("</Plain>")
      }
      _ => self.write_object(scope, depth + 1, Some("k\{i}"))
    }
  }
  self.write_gap()
}

///|
fn Draft::write_table(
  self : Draft,
  type_ : String,
  scope : DraftScope?,
  depth : Int32,
  key_text : String,
) -> Unit {
  self.write("<\{type_}\{key_text}")
  self.write_own_name(scope, "x:Name")
  self.write(">")
  self.write_entries(scope, depth)
  self.write("</\{type_}>")
}

///|
/// An element of an object type with members, as attributes and as elements.
fn Draft::write_element(
  self : Draft,
  type_ : String,
  scope : DraftScope?,
  depth : Int32,
  key_text : String,
) -> Unit {
  // A prefix that only this element has.
  let is_renamed = !type_.contains(":") && self.chance(4)
  let tag = if is_renamed { "q:\{type_}" } else { type_ }
  self.write("<\{tag}")
  if is_renamed {
    self.write(" xmlns:q='urn:ui'")
  }
  self.write(key_text)
  let is_panel = type_ is ("Panel" | "Stack" | "Card")
  let is_made = type_ is ("Frame" | "MadePen")
  if !is_made || self.mode is RoundTrip {
    let attribute = if is_panel && self.chance(2) { "Name" } else { "y:Name" }
    self.write_own_name(scope, attribute)
  }
  let inside = if type_ == "Card" { inner_scope(scope) } else { scope }
  // In the mode `SystemXaml` the members behind construction arguments are elements.
  let is_plain = is_made && self.mode is SystemXaml
  // The members that are elements.
  let elements : Array[() -> Unit] = []
  let with_object = (name : String) => {
    match random(self.state, 4) {
      0 => {
        let name = name.replace(old="\{type_}.", new="")
        self.write_attribute(name, inside, is_plain~)
      }
      1 =>
        elements.push(() => {
          let tag = if is_renamed && name.has_prefix(type_) {
            "q:\{name}"
          } else {
            name
          }
          self.write("<\{tag}>")
          self.write_value(inside, depth + 1)
          self.write("</\{tag}>")
        })
      _ => ()
    }
  }
  if is_panel {
    with_object("\{type_}.Child")
  }
  with_object("\{type_}.Next")
  if self.chance(3) {
    self.write(" Text=\"\{self.text(is_attribute=true, is_plain~)}\"")
  }
  if is_panel {
    with_object("Grid.Extra")
    if self.chance(4) {
      self.write(" Number=' -7 ' Grid.Row='3'")
    }
    if self.chance(4) {
      elements.push(() => {
        self.write("<\{type_}.Items>")
        if self.chance(2) {
          self.write_list("ItemList", inside, depth + 1, "")
        } else {
          // A text or a markup extension would be the value of the member.
          self.write("<Plain/>")
          self.write_items(inside, depth)
        }
        self.write("</\{type_}.Items>")
      })
    }
    if self.chance(4) {
      elements.push(() => {
        self.write("<\{type_}.Resources>")
        self.write_entries(inside, depth)
        self.write("</\{type_}.Resources>")
      })
    }
  }
  if type_ == "MadePen" {
    self.write(" x:FactoryMethod='Make'")
  }
  self.write(">")
  self.write_gap()
  if is_made {
    self.write("<x:Arguments>")
    if type_ == "Frame" {
      self.write("<x:String>title</x:String>")
    }
    self.write_value(None, depth + 1)
    self.write("</x:Arguments>")
  }
  // The contents can be before, between and behind the elements.
  let content = if is_panel {
    random(self.state, elements.length() + 1)
  } else {
    elements.length() + 1
  }
  for i in 0..<(elements.length() + 1) {
    if i == content {
      let items = if type_ == "Stack" { inner_scope(inside) } else { inside }
      self.write_items(items, depth)
    }
    if elements.get(i) is Some(write) {
      write()
      self.write_gap()
    }
  }
  self.write("</\{tag}>")
}

///|
/// A random document whose graph each document of `mode` can hold.
fn random_document(seed : UInt32, mode : @xaml.WriterMode) -> String {
  let state = Ref(seed)
  let draft = { state, mode, budget: random(state, 25), parts: [], open: [], }
  let scope = { depth: 0, names: ["root"], outer: None, }
  draft.write(
    "<Plain xmlns='urn:ui' xmlns:d='clr-namespace:Company;assembly=lib' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' xmlns:y='http://schemas.microsoft.com/winfx/2006/xaml' x:Name='root'>",
  )
  draft.write_value(Some(scope), 0)
  draft.write("</Plain>")
  for entry in draft.open {
    let (scope, name) = entry
    name.val = draft.pick(scope.all())
  }
  draft.parts.map(part => part.val).join("")
}

///|
/// Check that the graph of `document` is the same after it is saved and parsed.
fn expect_kept(
  context : @schema.SchemaContext,
  document : String,
  mode : @xaml.WriterMode,
) -> Unit raise {
  let { root, .. } = @xaml.parse(document, context) catch {
    error => fail("cannot parse \{document}: \{message_of(error)}")
  }
  ignore(saved_and_parsed(context, root, mode, document))
}

///|
test "random documents" {
  let context = saved_context(trip_types())
  for mode in modes {
    for seed in 1U..<=trips {
      expect_kept(context, random_document(seed, mode), mode)
    }
  }
}

///|
test "documents" {
  let context = saved_context(trip_types())
  let language = "http://schemas.microsoft.com/winfx/2006/xaml"
  let documents = [
    "<?xml version='1.0' encoding='utf-8'?>\n<!-- a --><Panel xmlns='urn:ui'/><!-- b -->",
    // Another default namespace and prefixes for the same one.
    "<a:Panel xmlns:a='urn:ui' xmlns='\{language}'><String>b</String><Null/><a:Plain xmlns='urn:ui'><Panel/></a:Plain></a:Panel>",
    // A prefix that stands for two namespaces.
    "<p:Panel xmlns:p='urn:ui'><p:Boolean xmlns:p='\{language}'>True</p:Boolean><p:Note>c</p:Note></p:Panel>",
    // An object that each name is for in another scope, and one that comes later.
    "<Panel xmlns='urn:ui' xmlns:x='\{language}'><Card><Plain x:Name='a' Next='{x:Reference a}'/></Card><Card><Plain x:Name='a' Next='{x:Reference b}'/></Card><Note x:Name='b'>d</Note></Panel>",
    // Containers that are filled, that are set and that are empty.
    "<Panel xmlns='urn:ui' xmlns:x='\{language}'><Panel.Items><Plain/><Plain/></Panel.Items><Panel.Table><Lookup><Plain x:Key='{x:Type Panel}'/></Lookup></Panel.Table><Panel.Resources><Entry Id='e'/><Entry Id='f' x:Key='g'/></Panel.Resources></Panel>",
    "<Panel xmlns='urn:ui' xmlns:x='\{language}' Items='{x:Null}'><Panel.Table><Lookup/></Panel.Table></Panel>",
    // Keys of each kind.
    "<Lookup xmlns='urn:ui' xmlns:x='\{language}'><x:Int32 x:Key=''>1</x:Int32><x:Int32><x:Key><Point>1 2</Point></x:Key>2</x:Int32><x:Int32>3<x:Key><x:Null/></x:Key></x:Int32><x:Null x:Key='{x:Static Shade.Dark}'/></Lookup>",
    "<Numbered xmlns='urn:ui' xmlns:x='\{language}'><Panel x:Key=' 7 '/><Panel><x:Key>-8</x:Key></Panel></Numbered>",
    // Text with references, white space and sections.
    "<Words xmlns='urn:ui' xmlns:x='\{language}' xml:space='preserve'><x:String> a&#xA;b </x:String><x:String><![CDATA[<c>]]>&amp;d</x:String></Words>",
    "<Note xmlns='urn:ui' xml:lang='de-AT'>\n  several   words\n  on two lines\n</Note>",
    "<Plain xmlns='urn:ui' Text='{}{braces}' Child='a  b'/>",
    // Construction, with members as attributes and as elements.
    "<Frame xmlns='urn:ui' xmlns:x='\{language}' Text='a'><x:Arguments><x:String>b</x:String><Pen><x:Arguments><x:Null/></x:Arguments></Pen></x:Arguments><Frame.Next><Tint x:FactoryMethod='Palette.Mix' Grid.Title='c'><x:Arguments><x:String>d</x:String><x:Int32/></x:Arguments></Tint></Frame.Next></Frame>",
    "<Box xmlns='urn:ui' xmlns:x='\{language}' x:TypeArguments='Box(x:Int32)'><Box.Value><Box x:TypeArguments='x:Int32' Value='5'/></Box.Value></Box>",
    // A member that needs another one before it.
    "<Slider xmlns='urn:ui' Maximum='60' Current='50'/>",
    "<x:Array xmlns='urn:ui' xmlns:x='\{language}' Type='{x:Type Point}'><Point>1 2</Point><Point X='3' Y='4' Grid.Row='5'/></x:Array>",
    "<x:String xmlns:x='\{language}'>e</x:String>",
    "<x:Null xmlns:x='\{language}'/>",
  ]
  for document in documents {
    for mode in modes {
      expect_kept(context, document, mode)
    }
  }
}
