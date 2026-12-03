# Design

## Context

See proposal.md for motivation. This change connects two changes that do not depend on each other:

- `add-xaml-foundation` (the first release): the schema context of `moonrockz/xaml/schema` with type
  and member registrations, each type's `ObjectKey` and base views, type converters, should-serialize
  checks and attached member stores; the object writer, the object reader, `parse`, `load` and `save`.
  It imports no other `moonrockz` module.
- `add-dependency-object`: `PropertyRegistry` with its global default, `OwnerType`,
  `DependencyProperty[T]` with read-only keys, `set_value`, `get_value`, `read_local_value` and
  `local_values` (WPF `GetLocalValueEnumerator`), `ValueKey[T]` with the shared primitive keys, and
  `AnyValue`. This change also uses its identity accessors (its D2): `RegistryId`,
  `DependencyObject::registry_id()` and `owner_type()`, `OwnerType::registry_id()` and `base_type()`,
  `DependencyProperty::info`, `PropertyInfo::registry_id()`, `owner_type()` and `is_read_only()`, and
  public `Eq` and `Hash` on `OwnerType` and `PropertyInfo`.

The content of this change was task group 8, the dependency halves of D1 and D2 and the "Link to
dependency owner types" and "Dependency properties as members" requirements of the earlier
`add-xaml-foundation` plan. The owner moved it here on 2026-12-01 so that the foundation depends on
no other change.

WPF has two serializers. System.Xaml `XamlServices.Save` (`XamlObjectReader`) is what the foundation
follows. WPF `System.Windows.Markup.XamlWriter.Save` is a separate engine
(`PresentationFramework/System/Windows/Markup/XamlWriter.cs`, `Primitives/MarkupWriter.cs`,
`Primitives/ElementMarkupObject.cs`, read from dotnet/wpf `main` on 2026-12-01) whose dependency-object
behavior this change adds to the foundation's object reader. On the System.Xaml path,
`ShouldWriteProperty` compares a writable member with its `[DefaultValue]` first
(`wpfsrc/XamlObjectReader.cs:918-951`). The dependency-property test follows only when the schema
supplies a `WpfXamlMember` (WPF's own schema context), whose invoker is `WpfMemberInvoker`
(`wpfsrc/WpfXamlMember.cs:240-243`); `XamlServices.Save(XmlWriter, object)` constructs a new
System.Xaml `XamlSchemaContext` (`wpfsrc/XamlServices.cs:176-183`). `WpfMemberInvoker.ShouldSerializeValue`
calls a `ShouldSerialize<Name>(DependencyObject)` method, which decides alone, and only without one
calls `DependencyObject.ShouldSerializeProperty` (`dl-wpf/WpfMemberInvoker.cs:64-117`). The legacy
`XamlWriter` has its own hook: `ElementMarkupObject.ShouldSerialize` returns the result of a
`ShouldSerialize<Name>` method before the descriptor fallback (`wpfsrc/ElementMarkupObject.cs:201-280`).
The `[DefaultValue]` comparison and these methods are out of scope here (D5). MAUI and Avalonia have
no XAML serializer.

| Behavior | WPF | MAUI | Avalonia | This change |
| --- | --- | --- | --- | --- |
| XAML member to dependency property | CLR wrapper or `Get`/`Set` accessors calling `SetValue`; `WpfMemberInvoker` | `BindableProperty` found by naming convention | `AvaloniaProperty` found by the compiler | Registered mapping with two conversions (D2) |
| Attached properties in XAML | Static `GetX`/`SetX`; target type from the accessor parameter; set on the receiving object | Static `GetX`/`SetX` on the receiving object | Registered attached property set on the receiving object | Registered attached member, set through the receiving object's link (D7) |
| Which values are saved | A `ShouldSerialize<Name>` method first (System.Xaml with WPF's schema context also compares with `[DefaultValue]` before it, `XamlWriter.Save` does not); otherwise `ShouldSerializeProperty` → `ContainsValue`: local or current value | No serializer | No serializer | `read_local_value` present and the registered check, if any, agrees; no foundation default (D5) |
| Saved value | `ReadLocalValue`; expressions as markup extensions or current value | — | — | Instance mappings: the save reader's `read_local_value`; attached mappings: the merged attached-store entry from `local_values`; no expressions yet (D5, D6) |
| Read-only collections | Loading appends to `GetValue`; saving needs content visibility, `ShouldSerialize` and a nonempty effective value, and writes `ReadLocalValue`, else the default (`ElementMarkupObject`) | — | — | Loading appends to `get_value`; saving needs a nonempty effective value, a local value and the registered check, and writes `read_local_value` (D5) |
| Attached values saved | `APCustomTypeDescriptor` with its default `Valid \| SetValues` filter: attached properties that can attach or that the object `ContainsValue`, kept by `ShouldSerializeValue`; named `OwnerType.Name` + `.` + `Name`, whatever the receiver's type | — | — | `local_values` restricted to mapped attached members whose registering owner has a mapping, merged into the attached member store, one entry per property, whatever the receiver's type (D6) |

## Goals / Non-Goals

**Goals:**

- Load XAML into dependency objects through the property system, with errors that name the member,
  the value and the source range.
- Save dependency objects as WPF does: the writable properties set locally and the nonempty contents
  of read-only collections that hold a local value, nothing else.
- No change to the foundation's node stream, writers or readers: everything goes through schema
  registrations.

**Non-Goals:**

- See "Out of scope" in proposal.md. In addition: no automatic registration of XAML members for every
  dependency property of an owner type; each member is registered.

## Decisions

### D1. Only `schema` imports `moonrockz/dependency-object` (Owner)

Owner, 2026-12-01 (decisions 1 and 2 of the re-plan): `moonrockz/xaml/schema` imports
`"moonrockz/dependency-object" @dependency`; no other `moonrockz/xaml` package does, and
`moonrockz/dependency-object` imports nothing from `moonrockz/xaml`. `add-property-paths` and
`add-routed-events` add `/path` `@path` and `/events` `@events` to `schema` in the same way. The object
writer and object reader reach dependency properties only through schema members, setters, getters
and should-serialize checks.

### D2. Conversions at the XAML boundary (Owner, Call shape)

Owner, 2026-12-01 (decision 3): `XamlValue` stays the XAML pipeline's value type and dependency
properties are typed `DependencyProperty[T]`. A dependency-property member registers one
`PropertyConversion[T]`, which holds the `value_type` (the member's XAML type), `(XamlValue) -> T raise`
and `(T) -> XamlValue raise`, so a member is a name, a property and a conversion, and
conversion happens at the boundary. It also takes the foundation's member options (a member type
converter, content visibility and a should-serialize check that can only veto, D5). It registers no
foundation default (D5). Text is converted to `XamlValue` first by the member's type converter
(`add-xaml-foundation` D19), as WPF converts text with the property's `TypeConverter` before
`SetValue`. A failure of `(T) -> XamlValue` is a save error that names the type and the member.

- `schema` has a conversion for each XAML language primitive with a shared value key (`int_conversion`,
  `double_conversion` and so on), and for `x:Decimal`, `x:TimeSpan` and `x:Uri` with the keys of D4.
  `PropertyConversion::object(type, key)` is for the objects of a type with its own key,
  `PropertyConversion::value(type)` for a property that keeps `XamlValue`s (`xaml_value_key`), and
  `optional()` makes null a value of any of them.
- An attached mapping (D7) has the same conversion. Its getter reads `get_value` through the receiving object's link (D5; saving
  reads `local_values`, D6).
- The should-serialize check of a mapping takes the dependency object and not the XAML object, so it needs no base view for a derived type.
- Text of a value in an error of the object writer or reader is now `Double(10)` for a primitive, where it was "a value of x:Double". The
  errors of this change have to name the value, and the other messages gain by it. The foundation's requirements do not change.

Alternative: dependency properties store `XamlValue`. Rejected because object handles compare by
identity unless each type supplies an equality, and because the dependency system must be usable
without XAML.

### D3. Link from XAML types to dependency owner types (Call)

This change defines the link and both directions of its lookup; `add-xaml-foundation` knows no
dependency owner types and leaves them here (its Open Questions).

- Registration: the host that registers a XAML type declares its link on the type definition with
  `XamlTypeDefinition::dependency_owner(owner : @dependency.OwnerType, object? : (@nodes.XamlObject)
  -> @dependency.DependencyObject?)`: the owner type it maps to and the function that reaches the
  dependency object inside a `XamlObject` of that type. A static owner such as `TextOptions` has no objects and gives no
  function, and a derived type can leave it to its base type (source check of 2026-12-02, instead of an owner argument of each attached
  mapping, with which property paths could not find such an owner). A type is linked when it has a function, own or inherited. A definition declares at most one owner type; a
  second call on one definition is a `build()` conflict that names the type. Nothing registers a
  link implicitly: an owner type registered in a `PropertyRegistry` has no XAML type until a
  definition declares one.
- A control whose XAML object is its dependency object needs no key, constructor function and link function of its own:
  `XamlTypeDefinition::dependency_objects(owner, create?)` registers all three, with the shared `dependency_object_key`. In a framework of
  controls this is the usual case, as in WPF, where each element is a `DependencyObject`. A control with more state gives itself to its
  dependency object as host value. `SchemaContext::xaml_object(object)` goes back, with the XAML type that stands for the owner type of the
  object (below), so each XAML type of such objects needs an owner type of its own. The key compares dependency objects, so all XAML objects
  of one dependency object are the same object for names, references and the object reader.
- Forward lookup: `XamlType::dependency_owner() -> @dependency.OwnerType?` and
  `XamlType::dependency_object(obj) -> @dependency.DependencyObject?` read the link back, own or
  inherited (below). `XamlType::declared_dependency_owner() -> @dependency.OwnerType?` returns only a
  link that the type's own definition declares, and `None` for a type that inherits its link or has
  none.
- Reverse lookup: `SchemaContext::xaml_type_for_owner(owner : @dependency.OwnerType) -> XamlType?`
  returns the canonical XAML type of `owner`. Candidates are the types whose
  `declared_dependency_owner()` equals `owner` by `OwnerType` `Eq` (registry id and per-registry type
  id, `add-dependency-object` D2), so an owner type of another registry with the same name is not
  found. Types that only inherit the link are never candidates, and the lookup does not search base
  or derived owner types: an owner with no declaring XAML type gives `None` even when a XAML type
  links to one of its base types.
- Several XAML types may declare a link to one owner type (aliases, or one owner type exposed under
  two XAML namespaces); `build()` accepts this. The canonical registration is the first candidate in
  registration order, the order in which type definitions were added to the `SchemaContextBuilder`.
  `xaml_type_for_owner` always returns it, and every other declaring type still links forward to the
  owner. Registration order is used because it is deterministic and visible to the host, as WPF
  names an attached property by its single `DependencyProperty.OwnerType`; a host that wants another
  canonical type registers it first.
- Users: `add-property-paths` uses `xaml_type_for_owner` to write a qualified segment's owner on
  save, and `XamlType::dependency_owner` to resolve owners on load; `add-routed-events` uses
  `XamlType::dependency_object` to reach an event member's target.

- Each registration is resolved separately: a type without its own owner type, object function or `AnyValue` converter (D4) inherits
  the nearest one of its base types, a converter
  stopping before `x:Object`, so no type inherits the `x:Object` dispatcher. A type can take its link
  from one base and its converter from a nearer one.
- An inherited link or converter runs on the original derived object. Following
  `add-xaml-foundation`, every type with instance operations registers its `ObjectKey`, and base views
  compose along the base chain. `build()` fails naming the derived type, the base type and the
  inherited link or converter when the base key cannot be reached. The handle keeps its identity, so
  `x:Reference` still finds the same object.
- An instance mapping (D2) on a declaring type that is not linked is a build error
  that names the type and the member, because its setter could not reach a dependency object.
  The declaring type of an attached mapping needs an owner type and no object function (D6, D7).
- `build()` rejects a mapping whose property comes from a registry other than that of the owner type of its
  declaring type. The error names the type, the member and both
  registries. Registries compare by `RegistryId` (`OwnerType::registry_id()` against
  `PropertyInfo::registry_id()`).
- A link can return an object of another owner type or registry than the one declared. No check is made, as any property can be set on any
  dependency object. An object of another registry fails in `set_value` or `get_value`, whose error is the reason of the load or save error.
- If `dependency_object` returns `None` for an object whose type is linked, loading fails naming the
  runtime type, the member, the value and its source range, and saving fails naming the runtime type
  and, where there is one, the member. An object with no direct dependency-property member still
  fails when its attached member store walks `local_values` through the link.
- Save errors of this change name the runtime type and, where there is one, the member, and the
  value and its source range when available, as the foundation's reader failures name the type and
  the member.

### D4. Conversion to `AnyValue` (Call)

A XAML type can register `any_value_converter : (XamlValue) -> @dependency.AnyValue raise`.
`add-property-paths` uses it for typed indexer arguments. The XAML language types have these
conversions. Each accepts only the listed `XamlValue` form, and any other value fails with an error
that names the XAML type and the value:

| XAML type | Accepted `XamlValue` | Value key |
| --- | --- | --- |
| `x:Boolean` | `Bool` | shared `Bool` |
| `x:Byte` | `Byte` | shared `Byte` |
| `x:Int16` | `Int16` | shared `Int16` |
| `x:Int32` | `Int` | shared `Int` |
| `x:Int64` | `Int64` | shared `Int64` |
| `x:Single` | `Single` | shared `Float` |
| `x:Double` | `Double` | shared `Double` |
| `x:Char` | the UTF-16 code unit value (`add-xaml-foundation` F24) | shared `Char`; a lone surrogate fails |
| `x:String` | `String` | shared `String` |
| `x:Decimal` | `XamlDecimal` handle | `decimal_value_key` of `schema` |
| `x:TimeSpan` | `XamlTimeSpan` handle | `time_span_value_key` of `schema` |
| `x:Uri` | `XamlUri` handle | `uri_value_key` of `schema` |
| `x:Object` | any primitive case, an object handle, or `Null` | see below |

`x:Object` is a dispatcher. A primitive case uses that primitive's conversion. An object handle uses
its runtime type's converter (own or inherited, D3) when that converter is not the `x:Object`
dispatcher; otherwise the dependency object when the runtime type is linked, under the shared
`DependencyObject` key, and a linked handle whose link returns `None` fails with an error that names
the runtime type; otherwise the original handle under `xaml_object_key` of `schema`. Explicit
`Null` converts to `null_value_key` of `schema`, a key distinct from every other key, so an `AnyValue`
holding null differs from an absent value. Lists fail. `x:Null` fails for every other type. `x:Char`
maps to the shared `Char` key, a Unicode scalar value, so a lone surrogate cannot convert
(deliberate difference 4).

The foundation's converter lookup stops before `x:Object` (`add-xaml-foundation` D19), and WPF, MAUI
and Avalonia accept `{x:Null}` for object-typed properties, so null is representable here as well.

### D5. Loading and saving dependency-property members (Owner)

- Loading: the member's setter converts with the member's conversion and calls `set_value`. A member
  mapped to a read-only scalar dependency property has no setter, as a WPF read-only property has no
  public CLR setter, so setting it is the foundation's "member without a setter" error, which names the
  target type, the member and the range; `set_with_key` is never used.
- Getters and save readers (Owner 2026-12-01, decision 4): every mapping's getter, writable or a
  read-only collection or dictionary, returns `get_value`. System.Xaml's object writer reads a get
  object's instance with `Runtime.GetValue` (`wpfsrc/XamlObjectWriter.cs:296-308`), WPF's schema
  members use `WpfMemberInvoker` (`wpfsrc/WpfXamlMember.cs:240-243`), and its `GetValue` reads
  `GetValue(dp)` (`dl-wpf/WpfMemberInvoker.cs:44-62`). Instance mappings use the foundation's
  `save_reader?` (its task 2.10) with a save reader that returns `read_local_value`; the object reader
  (its task 8.3) writes that value instead of the getter's, as `XamlWriter.Save` writes
  `ReadLocalValue` (`wpfsrc/ElementMarkupObject.cs:777-819`). The two differ only when coercion
  replaces the value. Attached mappings register no save reader: they save the merged attached-store
  entry (D6), whose value already comes from `local_values`, and the foundation writes an
  attached-store entry's value while its default comparison reads the getter, as System.Xaml does
  (`wpfsrc/XamlObjectReader.cs:927, 1893`; `add-xaml-foundation` "Save readers").
- Read-only collections and dictionaries (Owner 2026-12-01, decision 4, following WPF): loading
  appends items to the existing per-instance collection or dictionary that the getter returns, the
  effective value, through the foundation's get-object rules (`GetObject`, then `x:_Items`);
  assigning a replacement is the "member without a setter" error. When coercion makes the effective
  value another collection, the items go to that collection and the local one is unchanged.
  `add-dependency-object` has no per-instance default factory, so a type that owns such a collection
  sets it in its constructor through the read-only key; a metadata default would be one instance
  shared by every object.
- Diagnostics: a failed `(XamlValue) -> T` conversion and a `set_value` failure are load errors that
  name the member, the input value, its source range and the reason (the conversion error or the
  property system's message). The input value is the `XamlValue` after any text conversion, so a
  boundary failure that follows a successful text conversion reports the converted value.
- Saving, Owner 2026-12-01: WPF `XamlWriter.Save` behavior. `MarkupWriter` keeps a property when
  `PropertyDescriptor.ShouldSerializeValue` is true. For a dependency property,
  `DependencyObjectPropertyDescriptor.ShouldSerializeValue` requires
  `DependencyObject.ShouldSerializeProperty(dp)`, true when the object `ContainsValue(dp)` (a local
  value or a current value), and then a `ShouldSerializeX()` method if one exists. The value written
  is `ReadLocalValue(dp)`.
- Here a dependency-property mapping registers no foundation default, because the foundation's
  `ShouldWriteProperty` order lets a registered default decide before any should-serialize check
  (`wpfsrc/XamlObjectReader.cs:918-936`; `add-xaml-foundation` D21). The save reader gives `None` without a local
  or current value, and the foundation then does not write the member. So a mapping needs no should-serialize check of
  its own, and the registered one can only veto. A local value equal to the metadata default is written, as WPF
  writes it. Default, inherited and style values are not written. Null is written as `x:Null`.
- Read-only scalar dependency properties are not written, even with a value set through their key:
  `MarkupWriter` and `XamlObjectReader` skip read-only members that are not collections. (`MarkupWriter` writes one with
  `DesignerSerializationVisibility.Content`, and its own loader then rejects that text. No such visibility can be registered here.)
- WPF's `WpfMemberInvoker.GetValue` calls the CLR getter when the value of a content dependency property is null, so that a getter can
  create a collection on demand. There are no CLR getters here, and a constructor makes the collection.
- Mappings of read-only properties have content visibility unless the registration says otherwise, as `ElementMarkupObject`
  requires it for a read-only descriptor (`wpfsrc/ElementMarkupObject.cs:99-101`). The test that the effective value has
  items needs nothing here: the foundation reads the contents that the getter gives first, and writes those of the save reader only
  when there are any (`add-xaml-foundation` "Save readers"). `ElementMarkupObject` tests emptiness on `descriptor.GetValue`
  (`wpfsrc/ElementMarkupObject.cs:95-123`) and writes `ReadLocalValue`, falling back to the default
  when it is unset (`:777-819`); `WpfMemberInvoker.ShouldSerializeValue` returns false when
  `ShouldSerializeProperty` is false (`dl-wpf/WpfMemberInvoker.cs:103-114`). Here the saved container
  is the save reader's value, `read_local_value`, while the emptiness test reads the effective value;
  the default fallback is never reached, because the save reader gives `None` without a local value.
- Out of scope: the `[DefaultValue]` comparison and a `ShouldSerialize<Name>(DependencyObject)` method
  that decides alone, which WPF runs before the dependency-property test. Also deferred:
  `ElementMarkupObject.ShouldSerialize` calls `ShouldSerializeX` overloads that take the
  `XamlDesignerSerializationManager` or `XamlWriterMode` and decide alone, and a subclass can override
  the virtual `DependencyObject.ShouldSerializeProperty`. Neither the manager nor virtual methods
  exist here; the registered check stands in, as a veto only (deliberate difference 3).

### D6. Attached dependency properties on save (Call, following WPF; Owner 2026-12-01 for receivers of any type)

The legacy writer lists properties with `TypeDescriptor.GetProperties(_instance)` and no filter
attribute (`wpfsrc/ElementMarkupObject.cs:95`), so `APCustomTypeDescriptor.GetProperties` uses its
default filter `Valid | SetValues` (`wpfsrc/APCustomTypeDescriptor.cs:69`) and takes its general
path, not the `SetValues`-only shortcut over `GetLocalValueEnumerator` (`:102-119`): an attached
property is included when it can attach to the object or the object `ContainsValue` it (`:129-154`),
and a non-attached one when it is set and neither direct nor internal (`:156-162`). The writer keeps
a property only when `ShouldSerializeValue` agrees (`wpfsrc/ElementMarkupObject.cs:280`), which
requires `ShouldSerializeProperty` (`wpfsrc/DependencyObjectPropertyDescriptor.cs:139-142`, D5). D6
walks `local_values` restricted to mapped attached members: a property with no XAML attached member
has no name to write (deliberate difference 1). A linked XAML type gets the foundation's attached
member store (`IAttachedPropertyStore` counterpart), which walks `local_values` and lists the
remaining entries with the converted value.

- A direct instance mapping on the type of the object suppresses every attached alias of the same property,
  even when the direct member itself is omitted (for example by a should-serialize veto). The direct
  member writes it (D5). The suppression applies to the merged store (below), so an entry of the
  type's registered store cannot restore an alias that the direct member omitted.
- Each remaining property is listed once, under its canonical attached member: the first registered attached mapping of the
  property whose declaring type declares the owner type `PropertyInfo::owner_type()`. So the declaring type of each attached mapping
  has to declare an owner type, or `build()` fails naming the type and the member. WPF names an attached property
  `OwnerType.Name` + `.` + `Name` (`wpfsrc/DependencyObjectPropertyDescriptor.cs:51-56`), and an
  `add_owner` alias shares the property's identity, so without the declared owner the saver could
  not tell which declaring type registered it.
- Owner 2026-12-01 (decision 5): a property with no mapping on its registering owner has
  no canonical member and is omitted as unmapped, even when an `add_owner` alias is mapped; no alias
  stands in for the owner's name (deliberate difference 1).
- Read-only scalar attached properties are skipped, as on direct members (D5). `build()` leaves them out of the table of canonical members.
- Owner 2026-12-01 (3I-OD1 A, following WPF): a value is written whatever the type of the receiver is. Under the legacy writer's default
  filter, an attached property that cannot attach to the object is still included when the object
  `ContainsValue` it (`wpfsrc/APCustomTypeDescriptor.cs:143-154`). Loading takes it on any receiver too (D7).
- The type's registered attached member store, if any, gives the attached members that are no dependency properties. Its entries whose
  member maps to a dependency property are left out: with a local value the entry from `local_values` is there
  already, perhaps under another name of the same property, and without one WPF does not write the property
  (`ShouldSerializeProperty`, `wpfsrc/DependencyObjectPropertyDescriptor.cs:139-142`). So the two lists have no property in common. The
  foundation writes each entry that resolves to an eligible attached member, applying its
  should-serialize rules (`add-xaml-foundation` "Attached members on save").

### D7. Attached mappings resolve through the receiving object (Call, following all three)

WPF registers attached properties on static owners such as `TextOptions`, and MAUI and Avalonia set
`Grid.Row` on the receiving child. So the declaring type of an attached mapping needs no object function. Loading takes the receiving
object's runtime XAML type and reaches the dependency object through that type's link (D3, base view included). A receiver that is not linked,
and a property from a registry other than the dependency object's (`PropertyInfo::registry_id()` against
`DependencyObject::registry_id()`; `add-dependency-object` D2 and D13) are load errors that name the receiver's type, the member, the value
and its source range.

Instance mappings reach their dependency object in the same way, by the type name that the handle has, which base views keep. So a
mapping is the same for every derived type and no base view adapts it. `build()` gives each mapping the table of links, and not the
schema context, so that native and wasm can free the context.

There is no target type (source check of 2026-12-02, replacing the optional `target_type`). System.Xaml takes one from the parameter of the
accessor, but WPF's `WpfMemberInvoker.SetValue` calls `SetValue` for a member with a dependency property (`dl-wpf/WpfMemberInvoker.cs:20-29`)
and never the accessor: `XamlReader.Parse` sets `Grid.Row` on an object that is no `UIElement` (checked with .NET 10). MAUI's
`ApplyPropertiesVisitor` calls `bindable.SetValue` in the same way.

### D8. Round-trip guarantee (Call, following `add-xaml-foundation` F2)

The foundation guarantees `parse(save(graph))` only for graphs whose saved representation the object
writer can reconstruct. This change adds: with the same schema and member conversions that preserve
the property's equality, each dependency-property assignment that `save` writes reloads to an equal
`read_local_value`. Graph equality holds only when constructors, setters and property-changed
callbacks keep the serialized assignments until the end of loading; a callback that clears or
replaces another serialized property depends on member order and is outside the guarantee. Text
members are emitted by ordinal name (`add-xaml-foundation` "Member order"). The test fixture is a
synthetic type `RangeProbe` whose `Minimum` has the metadata default 0 and a changed callback that
clears the local `Maximum`: code sets `Minimum` to 2 and then `Maximum` to 10, so both are local
before saving; the saved text writes `Maximum` before `Minimum`, and on reload changing `Minimum`
from 0 to 2 undoes the earlier `Maximum` assignment. A saved current value is
applied with `set_value`, so it reloads as a local value. Coercion then applies to it, which it does not do to a current value.
Properties that `save` leaves out (read-only scalars set through their key, inherited and default
values) take their state from construction and loading, not from the saved graph.

### D9. Elements in collections and properties (Call)

A control author needs the children of a panel and the content of a control in almost each project, and both hold `DependencyObject`s, not
XAML objects. So `schema` has the type `ElementCollection` in `urn:moonrockz:xaml` over `@dependency.ElementCollection`, with
`element_collection_value` for the getter of a member, and `PropertyConversion::dependency_object(type)`. Both go back with `xaml_object`
(D3). An object of a XAML type that does not stand for the owner type of its dependency object would come back as another type, so it is an
error when it is added or set. WPF needs none of it, because an element is its own XAML object.

## Deliberate differences

Each is forced by MoonBit:

1. Registered mappings and conversions instead of CLR wrappers and reflection (D2, D3), including the
   restriction of saved attached properties to mapped members (D6). WPF writes
   attached properties with public accessors under their registering owner's CLR name (D6); here a property whose
   registering owner has no mapping has no name to write and is omitted, with no alias fallback
   (Owner 2026-12-01, decision 5).
2. `AnyValue` with value keys instead of `object` (D4).
3. A registered should-serialize check that can only veto stands in for the virtual
   `DependencyObject.ShouldSerializeProperty` and for the `ShouldSerializeX` overloads that take the
   serialization manager, because MoonBit has no virtual methods and the manager does not exist (D5).
4. `x:Char` converts to the shared `Char` key, a Unicode scalar value, so a lone surrogate, which
   `System.Char` can hold, fails (D4).

Expressions (bindings, resource references) are not saved because they do not exist yet; when a later
change adds them, WPF's `XamlWriterMode.Expression` rule (an expression converted to a markup
extension, else its current value) applies.

## Risks / Trade-offs

- [Two conversions per member] → Registered once per member; the XAML language primitives provide
  ready-made conversions with the shared keys (task 2.5).
- [`local_values` allocates a snapshot per saved object] → Accepted, as WPF's
  `LocalValueEnumerator` copies entries; saving is not a hot path.
- [Concurrent drafts of `add-xaml-foundation` and `add-dependency-object`] → This design uses the
  names those drafts define (`TypeConverter`, `ObjectKey`, attached member store, should-serialize
  check, base view, get-object rules, `save_reader?`, `SchemaContext`,
  `SchemaContextBuilder`, `get_value`,
  `read_local_value`, `local_values`, `RegistryId`, `DependencyObject::registry_id()`,
  `PropertyInfo`); its tasks adapt to later renames.
- [Inherited links depend on the foundation's object keys and base views] → Tasks 1.2 and 2.1 test a
  separately keyed derived type and cannot pass until the foundation's model update for type keys and
  base views lands.
- [Tests through `parse`, `load` and `save`] → Task groups 2 and 3 wait for foundation task group 9;
  the prerequisites are listed at the top of tasks.md.

## Migration Plan

None; nothing is published. The requirements and decisions here leave `add-xaml-foundation`, which no
longer contains them.

## Change dependencies

Depends on `add-xaml-foundation` and `add-dependency-object`. From `add-xaml-foundation` tasks 3.1
and 3.2 use the foundation's `save_reader?` (task 2.10) and object-reader support (task 8.3), so
instance mappings write `read_local_value` while the getter returns `get_value` (D5). `add-routed-events` and
`add-property-paths` depend on this change for their XAML parts.
