// Which member the content of an object element is in, as System.Xaml `XamlPullParser` decides it.

///|
/// The content of an object element, up to some tag or text.
pub(all) struct Content {
  type_ : NamedType
  mut open : OpenMember
  /// Whether a member is set that text cannot replace, so that the object needs its constructor.
  mut forced_constructor : Bool
  /// Whether `xml:space` is `preserve`, here or on the nearest ancestor that sets it.
  preserves_space : Bool
  /// Whether the last object in the open member trims the white space around it. `None` when no object
  /// came before.
  mut previous_trims : Bool?
}

///|
/// The member that is open in the content.
pub(all) enum OpenMember {
  Nothing
  /// `x:_Items`, which holds all content up to a property element or the end.
  Items
  /// `x:_UnknownContent`, which holds as much.
  UnknownContent
  /// The content property with one value.
  Content
  /// The content property with a get object and its `x:_Items`.
  ContentItems
  /// A property element.
  Explicit(NamedMember)
  /// A property element with a get object and its `x:_Items`.
  ExplicitItems(NamedMember)
}

///|
/// What a value in the content opens before itself.
pub(all) enum Opening {
  /// Nothing, because the open member holds the value.
  InOpenMember
  /// `x:_Items` of the object.
  OpensItems
  /// `x:_UnknownContent`.
  OpensUnknownContent
  /// The content property, for this value alone.
  OpensContent(@schema.XamlMember)
  /// The content property with a get object and its `x:_Items`.
  OpensContentItems(@schema.XamlMember)
  /// A get object and its `x:_Items` in the open property element.
  OpensItemsOfMember
  /// `x:_Initialization`, for this text alone.
  OpensInitialization
}

///|
/// What the choice between a get object and an assignment asks about a first value.
pub(all) struct FirstValue {
  type_name : @nodes.XamlTypeName
  is_markup_extension : Bool
  has_key : Bool
}

///|
/// The content of an element of type `type_` after its start tag. `forced_constructor` tells whether an
/// attribute forces the constructor.
pub fn Content::new(
  type_ : NamedType,
  forced_constructor~ : Bool,
  preserves_space~ : Bool,
) -> Content {
  {
    type_,
    open: Nothing,
    forced_constructor,
    preserves_space,
    previous_trims: None,
  }
}

///|
/// Open the property element or directive element of `target`.
pub fn Content::open_element(self : Content, target : NamedMember) -> Unit {
  // The text before the element did not need the constructor yet.
  if target.name is Member(..) {
    self.forced_constructor = true
  }
  self.open = Explicit(target)
}

///|
/// Forget the open member, which is at its end.
pub fn Content::close_member(self : Content) -> Unit {
  self.open = Nothing
  self.previous_trims = None
}

///|
/// Go past an object of which the type trims the white space around it when `trims`.
pub fn Content::end_object(self : Content, trims~ : Bool) -> Unit {
  if self.open is Content {
    self.close_member()
  } else {
    self.previous_trims = Some(trims)
  }
}

///|
/// Open the member that takes the object `value`, if none is open.
pub fn Content::open_for_object(
  self : Content,
  context : @schema.SchemaContext,
  value : FirstValue,
) -> Opening {
  match self.open {
    Nothing => self.open_content(context, value, false)
    Explicit(target) =>
      if needs_get_object(context, target, Some(value), false) {
        self.open = ExplicitItems(target)
        OpensItemsOfMember
      } else {
        InOpenMember
      }
    Items | UnknownContent | Content | ContentItems | ExplicitItems(_) =>
      InOpenMember
  }
}

///|
/// Open the member that takes text, if none is open. `next` is the tag after the text.
pub fn Content::open_for_text(
  self : Content,
  context : @schema.SchemaContext,
  next : NextTag,
) -> Opening {
  match self.open {
    Nothing => {
      let definition = self.type_.definition
      let content_member = definition.bind(t => t.content_member())
      let value = {
        type_name: @schema.string_type,
        is_markup_extension: false,
        has_key: false,
      }
      if content_member is Some(target) && context.member_accepts_string(target) {
        self.open_content_member(context, target, value, true)
      } else if !self.forced_constructor &&
        definition is Some(t) &&
        converts_from_text(t) {
        OpensInitialization
      } else {
        self.open_content(context, value, true)
      }
    }
    Explicit(target) =>
      // Text for the member's converter is its value. Otherwise System.Xaml has moved past the text
      // when it chooses, so the element that follows decides.
      if !member_converts_from_text(context, target) &&
        needs_get_object(
          context,
          target,
          next.visible_object().map(next => next.value),
          false,
        ) {
        self.open = ExplicitItems(target)
        OpensItemsOfMember
      } else {
        InOpenMember
      }
    Items | UnknownContent | Content | ContentItems | ExplicitItems(_) =>
      InOpenMember
  }
}

///|
/// Open the implicit member for `value`: the items of a collection or dictionary, else the content
/// property, else `x:_UnknownContent` (System.Xaml `XamlPullParser.P_ElementContent`).
fn Content::open_content(
  self : Content,
  context : @schema.SchemaContext,
  value : FirstValue,
  is_text : Bool,
) -> Opening {
  if self.type_.definition is Some(definition) {
    if definition.is_collection() || definition.is_dictionary() {
      self.open = Items
      return OpensItems
    }
    if definition.content_member() is Some(target) {
      return self.open_content_member(context, target, value, is_text)
    }
  }
  self.open = UnknownContent
  OpensUnknownContent
}

///|
fn Content::open_content_member(
  self : Content,
  context : @schema.SchemaContext,
  target : @schema.XamlMember,
  value : FirstValue,
  is_text : Bool,
) -> Opening {
  if needs_get_object(context, known_member(target), Some(value), is_text) {
    self.open = ContentItems
    OpensContentItems(target)
  } else {
    self.open = Content
    OpensContent(target)
  }
}

///|
/// Whether the content of the collection member `target` is added to the collection that the member
/// holds, instead of assigned (System.Xaml `LogicStream_CheckForStartGetCollectionFromMember`).
/// `value` is the first value, or `None` when its type is not known, and `is_text` whether it is text.
fn needs_get_object(
  context : @schema.SchemaContext,
  target : NamedMember,
  value : FirstValue?,
  is_text : Bool,
) -> Bool {
  guard target.definition is Some(definition) &&
    !definition.is_directive() &&
    definition.value_type is Some(value_type) &&
    context.get_type(value_type) is Some(collection) &&
    (collection.is_collection() || collection.is_dictionary()) else {
    return false
  }
  if definition.setter() is None {
    return true
  }
  if is_text && converts_from_text(collection) {
    return false
  }
  guard value is Some(value) else { return false }
  // A markup extension can give a collection, except `x:Array`, and an object with a key is an entry.
  !context.is_assignable(value.type_name, value_type) &&
  (
    !value.is_markup_extension ||
    value.has_key ||
    value.type_name == @schema.array_extension_type
  )
}

///|
/// Whether text is converted for the member `target` itself, not for its items.
fn member_converts_from_text(
  context : @schema.SchemaContext,
  target : NamedMember,
) -> Bool {
  guard target.definition is Some(definition) else { return false }
  context.member_type_converter(definition) is Some(_) ||
  (
    definition.value_type.bind(t => context.get_type(t)) is Some(t) &&
    converts_from_text(t)
  )
}

///|
/// Whether text can create a value of `definition`: with its type converter, which an enumeration has
/// too, or with its parse function.
pub fn converts_from_text(definition : @schema.XamlType) -> Bool {
  definition.type_converter() is Some(_) ||
  definition.parse_function() is Some(_)
}

///|
/// Whether an element of the type with a start tag, an end tag and no content holds the empty text,
/// because only text can create the object.
pub fn NamedType::needs_initialization(self : NamedType) -> Bool {
  self.definition is Some(definition) &&
  converts_from_text(definition) &&
  (definition.is_abstract() || definition.default_constructor() is None)
}

///|
/// The place of an attribute among the attributes of its element. The reader gives the groups in this
/// order, and the attributes of a group in the order of the document (System.Xaml
/// `XamlScanner.PostprocessAttributes`).
#derive(Eq, Compare)
pub(all) enum AttributeGroup {
  ConstructionDirective
  OtherDirective
  NameAlias
  OtherMember
}

///|
/// The group of the attribute that sets `target` on an object of the type.
pub fn NamedType::attribute_group(
  self : NamedType,
  target : NamedMember,
) -> AttributeGroup {
  if is_construction_directive(target.name) {
    ConstructionDirective
  } else if target.definition is Some(definition) && definition.is_directive() {
    OtherDirective
  } else if self.is_name_alias(target) {
    NameAlias
  } else {
    OtherMember
  }
}

///|
/// Whether `target` is the member of the type that stands for `x:Name`.
fn NamedType::is_name_alias(self : NamedType, target : NamedMember) -> Bool {
  self.definition is Some(definition) &&
  definition.aliased_member(Name) is Some(found) &&
  found.member_name() == target.name
}

///|
/// Whether an attribute that sets `target` on an object of the type keeps text from initializing the
/// object, as System.Xaml `XamlScanner` marks members that force the constructor.
pub fn NamedType::is_forced_by(self : NamedType, target : NamedMember) -> Bool {
  let forces = match target.definition {
    Some(definition) =>
      definition.is_event() ||
      !(definition.is_attached() || definition.is_directive())
    None => target.name is Member(..)
  }
  forces && !self.is_name_alias(target)
}

///|
fn language_directive(name : String) -> @nodes.XamlMemberName {
  Directive(namespace_uri=@nodes.xaml_language_namespace, name~)
}

///|
pub let items_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_items,
)

///|
pub let initialization_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_initialization,
)

///|
pub let unknown_content_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_unknown_content,
)

///|
pub let positional_parameters_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_positional_parameters,
)

///|
pub let key_directive : @nodes.XamlMemberName = language_directive(
  @schema.directive_key,
)

///|
/// Whether `name` is a directive that says how to construct its object.
pub fn is_construction_directive(name : @nodes.XamlMemberName) -> Bool {
  guard name is Directive(namespace_uri~, name~) else { return false }
  if namespace_uri == @nodes.xaml_language_namespace {
    name == @schema.directive_initialization ||
    name == @schema.directive_positional_parameters ||
    name == @schema.directive_arguments ||
    name == "FactoryMethod" ||
    name == "TypeArguments"
  } else {
    namespace_uri == @schema.xml_namespace && name == "base"
  }
}
