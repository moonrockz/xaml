# Design

## Context

See proposal.md for motivation. The owner's direction (2026-12-01) is to be compliant with
`DependencyObject` and the XAML frameworks of .NET (WPF, MAUI, Avalonia) and not to invent behavior.
WPF is the reference unless Avalonia and MAUI agree against it. Differences follow MoonBit
constraints, explicit Owner decisions, or agreement between MAUI and Avalonia; they are listed under
"Deliberate differences" and "Owner differences from WPF".

This change replaces the dependency-property parts of `add-xaml-foundation` (its D6, D7, D9 and the
dependency halves of D1 and D2). Several of those decisions contradicted all three frameworks and are
corrected here: the check that rejected a property on an unrelated type, the rejection of late
overrides, the rule that only derived types may override, and the validation callback in metadata.

The consolidated review of 2026-12-01 is applied here. Its items are cited as "review D1" to "review
D19" so that they are not confused with the decisions D1 to D13 below; "Review items" at the end maps
each item to the decisions, requirements and tasks that apply it. The second-pass review of the same
day is cited as "2D1" to "2D24" and mapped in the same section. Framework sources quoted below are the
files downloaded for those reviews: WPF `DependencyObject.cs` (`src/wpf_DO.cs`), `DependencyProperty.cs`
(`src/wpf_DP.cs`), `FrameworkPropertyMetadata.cs` (`src/wpf_FPM.cs`), `UIElementCollection.cs`,
`ContentControl.cs`, `LogicalTreeHelper.cs` and `TreeWalkHelper.cs` (`dl-wpf/`), MAUI `Layout.cs`
(`dl-maui/`) and Avalonia `Panel.cs` (`dl-av/`). The verification pass of the same day is cited as
"3D1" to "3D3", "3D-OD1" to "3D-OD3" (Owner decisions) and "3X3"; its edits cite only lines re-read
for it, in `wpfsrc/DependencyObject.cs`, `dl-wpf/Gen_FrameworkElement.cs` (WPF's generated
`FrameworkElement` logical-tree members), `dl-wpf/PresentationFramework_System_Windows_TreeWalkHelper.cs`,
`dl-wpf/UIElementCollection.cs`, `dl-wpf/ContentControl.cs`, `dl-wpf/LogicalTreeHelper.cs`,
`src/wpf_DO.cs`, `src/wpf_DP.cs` and MAUI `SetterSpecificity.cs` (`src/maui_SS.cs`). The fourth
delta check of the same day is cited as "4D1" to "4D7", with Owner decisions "4D-OD2" (no
`detach: false` mode) and "4D-OD3" (guarded `clear`); its edits cite lines re-read for it in
`dl-wpf/ContentControl.cs`, `dl-wpf/Gen_FrameworkElement.cs`, `dl-wpf/LogicalTreeHelper.cs`,
`dl-wpf/UIElementCollection.cs`, `dl-wpf/PresentationFramework_System_Windows_TreeWalkHelper.cs` and
`wpfsrc/DependencyObject.cs`.

| Behavior | WPF | MAUI | Avalonia | This change |
| --- | --- | --- | --- | --- |
| Registration | `DependencyProperty.Register`, process-wide | `BindableProperty.Create`, static fields | `AvaloniaProperty.Register<TOwner, T>`, process-wide registry | `register`, default registry or an explicit one |
| Registration metadata | `Register`: owner type and subclasses; default metadata keeps only the default. `RegisterAttached`: property-wide | callbacks on the property, for every type | host type; default metadata keeps only the default (`GenerateTypeSafeMetadata`) | WPF (review D6) |
| Read-only | `RegisterReadOnly` returns `DependencyPropertyKey` | `CreateReadOnly` returns `BindablePropertyKey` | direct property without setter | `register_read_only` returns a key |
| Attached | `RegisterAttached` | `CreateAttached` | `RegisterAttached` | `register_attached` |
| Another owner | `AddOwner`; with metadata on a read-only property it throws `ReadOnlyOverrideNotAllowed` | none | `AddOwner` | `add_owner`, WPF rules |
| Metadata override | `OverrideMetadata`, once per type, any DependencyObject type | none | `OverrideMetadata` | `override_metadata`, once per type |
| Override after instances exist | not checked; documented as inconsistent | none | not checked; documented as undefined | not rejected; outside the compatibility contract (Owner, review D8) |
| Validation | `ValidateValueCallback` on the property | `validateValue` on the property | `validate` on the property | callback on the property |
| Coerced value revalidated | yes | no | no | no (Avalonia and MAUI) |
| Coercion rejects a value | `UnsetValue` keeps the old value | no | no | no (Avalonia and MAUI, 2D17) |
| Registration default | `default(T)` synthesized when metadata is omitted | optional `defaultValue`, `null` when omitted (`src/maui_BP.cs:334`) | `defaultValue = default` (`src/av_AP.cs:255`) | required `default_value` (forced, 2D4) |
| Current value | `SetCurrentValue` | none | `SetCurrentValue` | `set_current_value` |
| Precedence | coercion > animation > local > template/style > inherited > default | `SetterSpecificity`, with no general inherited layer (`src/maui_SS.cs:7-49`) | `BindingPriority` | WPF: coerced, local, inherited, default, with a current-value modifier (3D3) |
| Change equality | `Object.Equals` for values and strings (NaN equals NaN), the same reference for other objects (`src/wpf_DO.cs:3375-3385`) | `Equals` | `EqualityComparer<T>.Default` | the property's equality, NaN equal to NaN (2D13) |
| Logical tree | `AddLogicalChild`, `LogicalTreeHelper.GetParent` | `Element.Parent`, `AddLogicalChild` | `ILogical.LogicalParent`, `LogicalChildren` | `add_logical_child`, `logical_parent` |
| Collection add and insert | link and walk, then slot | slot, then link | slot, then link | slot, then link and walk (MAUI and Avalonia, 2D7) |
| Collection replace | unlink old, assign slot, link new | remove slot, unlink old, insert, link new | collection change, then logical update | WPF (2D7) |
| Collection clear | empty the slots, then unlink and walk each former element in index order; a walk guard fails at the first unlink (`dl-wpf/UIElementCollection.cs:244-273`, `dl-wpf/Gen_FrameworkElement.cs:232-248`) | not compared | not compared | WPF (Owner, 3D-OD2, 4D-OD3) |
| Content transfer | after the commit, in the change callback: unlink old; for ordinary logical content outside templates, WPF detaches incoming content from its current parent, then links it, each with its own checks (`dl-wpf/ContentControl.cs:246-293`; it returns early for `ContentIsNotLogical` and templated content, `:266-280`) | not compared | not compared | WPF, plus the registry check before the detach (Owner, 3D-OD3; 4D1) |
| Content set to a parented element | `ContentControl` clears its old logical link, with no option to keep it; the source `Panel.Children` keeps it | reparents with a warning | `SetParent` throws | clear the old link only, always, as WPF (Owner, review D12, 2D6, 4D-OD2) |
| Inheritance | `FrameworkPropertyMetadataOptions.Inherits` | `BindingContext` only | `inherits: true` | `inherits` metadata option |
| Tree loop | walks fail past `MAX_ELEMENTS_IN_ROUTE` = 4,096 | none | none | same as WPF |

MoonBit constraints: no runtime reflection, no struct inheritance, no `Any` type, no closure
equality, and reference counting instead of a tracing collector on some backends.

## Goals / Non-Goals

**Goals:**

- WPF semantics for registration, overrides, precedence, coercion, current values, notification,
  the logical tree and inheritance, testable on wasm, wasm-gc, js and native.
- Room for later layers (style, template, animation), metadata options, a visual tree, routed events
  and property paths without breaking changes.

**Non-Goals:**

- Thread affinity. MoonBit code on these targets is single-threaded; there is no dispatcher.
- Weak references and weak event patterns.
- Enumerating non-element logical content, tree-based resource lookup, routes that combine visual and
  logical ancestry, and WPF's `FlowDirection` re-coercion (review D17).
- WPF `GetValueSource`, `BaseValueSource` and `IsSet`-style value-source queries, `InvalidateProperty`,
  metadata `Seal` as a public operation, Avalonia direct properties, enumerating the registered
  properties of a type or registry, and MAUI's `ChildAdded`, `ChildRemoved`, `DescendantAdded` and
  `DescendantRemoved` notifications (2D17).

## Decisions

### D1. Module and package (Owner)

Owner, 2026-12-01: the published module `moonrockz/dependency-object` at `pkgs/dependency-object`
holds the property system, the logical tree and inheritance in its root package. It imports nothing
from `moonrockz/xaml` and no XML parser. `add-routed-events` adds the package
`moonrockz/dependency-object/events` and `add-property-paths` adds `moonrockz/dependency-object/path`.
Importers write `"moonrockz/dependency-object" @dependency`. The module shares the root `moon.mod`
version and is published before `moonrockz/xaml`.

### D2. Property registry with a global default (Owner, details Call)

Owner, 2026-12-01: a `PropertyRegistry` type with a process-wide default, `PropertyRegistry::default()`.
Every registration and lookup function takes an optional `registry?` that defaults to it, so code
reads like WPF's `DependencyProperty.Register` and Avalonia's `AvaloniaPropertyRegistry.Instance`,
while tests and isolated hosts create their own registry with `PropertyRegistry::new()`.

- Call: owner types (`OwnerType`) are registered with `register_owner_type` by a name that is unique in the registry, with an
  optional base type from the same registry, so base type cycles cannot occur. Each owner type has an
  id that the registry assigns.
- Call: the registry keeps extension tables keyed by `ValueKey[T]`: `extension(key) -> T?` and
  `set_extension(key, value)`. `add-routed-events` stores routed events and class handlers in them,
  and `add-property-paths` its value-type registrations, so one registry holds owner types,
  properties, routed events and path registrations as the owner decided, without this package knowing
  those packages. Alternative: fixed fields in the registry. Rejected because the root package would
  then define the events and path types.
- Nothing that a registry holds may hold the registry (source check of groups 2 to 4). Otherwise an isolated registry
  could not be reclaimed on native and linear wasm, which the spec requires; the static tables of WPF have no such case.
  An `OwnerType` has its base type and the `RegistryId`. A property has its metadata for each type, its owner type and
  the `RegistryId`. The tables of names are in the registry. So the functions that need them take `registry?`: those that
  register types and properties, `add_owner`, `lookup_property` and the creation of an object. With an owner type of an isolated
  registry and without the argument they fail and name the type. Only dependency objects hold their registry, and the
  registry holds no objects.
- Call: each registry has a `RegistryId` (`PropertyRegistry::id()`), a comparable value that does not
  hold the registry. `OwnerType`, `DependencyObject` and `PropertyInfo` report the id of their
  registry. A record that another package keeps in a registry's extension tables, such as a routed
  event, stores this id rather than the registry, so the table and its records form no reference cycle
  (review D9).
- Call, identity accessors for sibling packages (2D5, with `add-routed-events` 2R1). The sibling
  packages `/events` and `/path` and `moonrockz/xaml/schema` key tables by property, owner type and
  value key, and routed events need the registry of a sender, so these are public:
  - `RegistryId`: `Eq`, `Hash`, `Show`.
  - `DependencyObject::registry() -> PropertyRegistry` (the registry itself, not only its id),
    `DependencyObject::registry_id() -> RegistryId` and `DependencyObject::owner_type() -> OwnerType`.
    `DependencyObject` implements `Eq` and `Hash` by object identity. An object holding its registry
    adds no cycle of this package's making, because the registry stores no dependency objects.
  - `OwnerType`: `Eq` and `Hash` (registry id and the per-registry type id), `name()`,
    `registry_id()`, `base_type() -> OwnerType?`, `is_element() -> Bool` (the flag after inheritance
    from base types, D11) and `derives_from(other) -> Bool`, true when `other` is the type itself or
    one of its base types.
  - `ValueKey[T]`: `id() -> ValueKeyId`, `wrap(T) -> AnyValue` and `unwrap(AnyValue) -> T?`;
    `AnyValue::key_id() -> ValueKeyId`. `ValueKeyId` implements `Eq`, `Hash` and `Show` (the key's
    name).
  - `PropertyInfo`: `Eq` and `Hash` (registry id and property id), `name()`, `owner_type()`, the
    registering owner type, `registry_id()`, `value_key_id()`, `is_attached()`, `is_read_only()` and
    `equal_values(a, b)` (D3). `DependencyProperty::info() -> PropertyInfo` gives the erased handle of
    a typed property; the handle of one property is equal whichever way it was obtained.
  - `DependencyPropertyKey::info() -> PropertyKeyInfo`, the erased key of a read-only property, with
    `property() -> PropertyInfo`. `PropertyKeyInfo` implements `Eq` and `Hash` by the identity of
    its property (registry id and property id), so the erased key of one property is equal however
    it was obtained and differs from the key of any other property (3X3). Erased `set_with_key` and
    `clear_with_key` take it (D5).
  - `HandlerToken` (D10): `Eq`, `Hash` and `HandlerToken::new()`, which `/events` uses to mint the
    tokens of its handler lists (3X3).
  - `get_metadata(property, owner_type) -> MergedMetadata[T]` returns the merged metadata in force
    for objects of that type (WPF `DependencyProperty.GetMetadata(Type)`), with `default_value()`,
    `inherits()` and the other options readable. It fails for an owner type of another registry.
  - `lookup_property(owner_type, name, registry?) -> PropertyInfo?` is the lookup of D5.
- Call, registry isolation (review D13): owner ids are assigned per registry, so a value from one
  registry means nothing in another. A dependency object belongs to the registry of its owner type.
  Property operations and direct or collection links reject registry mismatches before mutation:
  a property used on an object (typed or erased), a base type, `add_owner`, `override_metadata`, and
  a logical link made by a direct call or an `ElementCollection`. Logical content checks the incoming
  element's registry after storing the value and unlinking outgoing content, before detaching or
  linking the incoming element, so a mismatch keeps the completed stages and leaves the incoming
  element's parent intact (D12, 3D-OD3, 4D1). The error names both values. `add-routed-events` applies the same rule to event identity,
  `add_owner` of events, class-handler registration, instance-handler attachment and raising (every
  route element validated before any handler runs), and `add-property-paths` to qualified path access.
  WPF and Avalonia have one process-wide registry, so this check has no counterpart there; it follows
  from deliberate difference 1.

### D3. Typed properties, `ValueKey[T]` and `AnyValue` (Owner)

Owner, 2026-12-01: `DependencyProperty[T]` stores `T` values and decides "changed" with the property's
equality, from `T : Eq` or an explicit `equal` function (WPF `Object.Equals`, Avalonia
`EqualityComparer<T>.Default`, MAUI `Equals`). Code that handles values of unknown type uses
`AnyValue`, read back only through the matching `ValueKey[T]`, with the key-id technique of
`XamlObject` in `moonrockz/xaml/nodes`. Each property has a value key, and its erased handle
(`PropertyInfo`, Call) gives name, owner type, value key and the attached and read-only flags for
lookup, property paths and XAML.

- Call: a value key has a name, which is the text of its `ValueKeyId`, and an optional function that gives the text of a value.
  Errors name a value with them, because a `T` has no text of its own. `DependencyError` is the one error type of the package,
  with a case for each kind of failure and the message as its text. Errors of callbacks are not wrapped.
- Call: `AnyValue` has no equality of its own, because equality belongs to the property.
  `PropertyInfo::equal_values(a, b)` compares two `AnyValue`s with the property's equality and returns
  false when either value has another key. `add-property-paths` uses it to suppress equal results.
- Equality and NaN (2D13). WPF compares values and strings with `Object.Equals`, under which `Double.NaN` equals
  `Double.NaN`, and other objects by reference. MAUI and Avalonia use the equality of the type for objects too, so
  the tie-break rule gives `Eq` here, and `ValueKey::by_identity` gives the rule of WPF. Avalonia's `EqualityComparer<T>.Default` and MAUI's `Equals` agree, while MoonBit's
  `Double ==` treats two NaNs as unequal. A property's equality is its `equal?` argument, else the
  comparator of its value key. `ValueKey::new` for `T : Eq` compares with `==`; the shared `Float` and
  `Double` keys use comparators that treat two NaNs as equal, so a NaN set over NaN does not notify.
  Values without a suitable `Eq`, such as reference-like values, use a key made with
  `ValueKey::by_identity`, which compares with `physical_equal`, or pass `equal?`. Notification,
  current values and `equal_values` all use this one comparator.
- Call: the root package exports one value key per MoonBit primitive type (`Bool`, `Byte`, `Int16`,
  `Int`, `Int64`, `Float`, `Double`, `Char`, `String`, `Unit`) and one for `DependencyObject`, because
  keys made separately for one `T` do not match. Registrations take a `ValueKey[T]`; the XAML
  primitive conversions of `add-xaml-dependency-integration`, routed events without data (`Unit`) and property
  paths use these shared keys.
- Call: erased reads and writes through `PropertyInfo` (`get_value`, `set_value`, `set_current_value`,
  `coerce_value`, `clear_value` and the key forms) apply exactly the rules of the typed functions, including the
  read-only authorization and the registry check (review D7).
- Read-only authorization through the erased API (2D1). Typed and erased `set_current_value` fail on
  read-only properties. The erased `set_with_key(info, obj, key, value)` and `clear_with_key(info,
  obj, key)` accept only the matching `PropertyKeyInfo`: another property's key, or any key used with
  a writable property, is an error that names the property, and the value is unchanged. This mirrors
  WPF, where `SetCurrentValue` has no keyed form and a key authorizes only its own property
  (`src/wpf_DO.cs` around 418-444: `SetValue(DependencyPropertyKey, ...)` writes `key.DependencyProperty`;
  `ReadOnlyOverrideKeyNotAuthorized` and `PropertyNotReadOnly` guard the keyed metadata paths in
  `src/wpf_DP.cs`).

### D4. Dependency objects by composition, with a host value (Call)

MoonBit has no struct inheritance, so a type such as `Button` embeds a `DependencyObject` created for
the `Button` owner type, instead of deriving from it as in all three frameworks. The object can carry
one host value (an `AnyValue`, set once with `set_host`, read with `host`) so that code holding only
the dependency object, such as a tree walk or a routed event handler, returns to the `Button`.
Alternative: a trait that every element type implements. Rejected because trait objects cannot be
compared or stored without boxing, and the tree must store one concrete type.

Releasable host association (Call, review D9): the host and its object reference each other, a cycle
that a reference-counted backend may never reclaim. `release_host` drops the object's reference to
its host; `host` then returns nothing, and `set_host` stays set-once, so it still fails. Before the
host API is frozen (before `add-routed-events` builds on it), tasks 2.4, 3.5 and 5.3 verify on native
and linear wasm, with probes kept in an unpublished test package (2D18, see Risks), that four shapes
are reclaimed once their release steps run: a hosted leaf
(`release_host`), a linked tree (detach its subtrees), a change handler that captures its object
(`remove_change_handler`), and an isolated registry whose extension records store its `RegistryId`
(no step needed). The results go to the README with the steps each backend needs. Alternative: a weak
host reference. Rejected because MoonBit has no weak references on every target.

Object extension slots (Call): a dependency object stores per-object data for other packages of the
module under a `ValueKey[T]`, with `extension(key) -> T?` and `set_extension(key, value)`, the
per-object counterpart of the registry extension tables (D2). `add-routed-events` keeps each
element's instance handler list there, as WPF keeps its `EventHandlersStore` in an uncommon field of
the object. Only code that holds the key reads or writes a slot. Alternative: a private read-only
attached property. Rejected because a property's value would notify and take part in precedence.

### D5. Registration (Owner research, API names Call)

- `register`, `register_attached`, `register_read_only` and `register_attached_read_only`, as WPF's
  `Register`, `RegisterAttached`, `RegisterReadOnly` and `RegisterAttachedReadOnly`. The read-only
  variants return `DependencyPropertyKey[T]` (WPF `DependencyPropertyKey`, MAUI
  `BindablePropertyKey`). On a read-only property, `set_value` and `clear_value` fail; the key forms
  `set_with_key(key, value)` and `clear_with_key(key)` (WPF `SetValue(DependencyPropertyKey, ...)`
  and `ClearValue(DependencyPropertyKey)`; MoonBit has no overloading, so they have their own names)
  write it, and `override_metadata` takes the key as `key?`, as WPF's `OverrideMetadata(Type,
  PropertyMetadata, DependencyPropertyKey)`. `set_current_value` always fails on a read-only property:
  WPF's `SetCurrentValue` calls `SetupPropertyChange(dp)`, which throws `ReadOnlyChangeNotAllowed`,
  and WPF has no key form of it (`DependencyObject.cs`).
- Registration metadata (review D6, conflict check C4): `register` and `register_read_only` install
  the supplied callbacks, coercion and options as metadata for the owner type and its subclasses. The
  property-wide default metadata holds only the default value. This is WPF `Register`, which builds
  `new PropertyMetadata(typeMetadata.DefaultValue)` and then calls `OverrideMetadata(ownerType,
  typeMetadata)` ("Apply type-specific metadata to owner type only"), and Avalonia, whose default
  metadata is `GenerateTypeSafeMetadata()` (default value only). `register_attached` and
  `register_attached_read_only` use the supplied metadata as the property-wide default, as WPF
  `RegisterAttached`. An ordinary property therefore inherits on its owner type and the types derived
  from it; an explicit `override_metadata` or `add_owner` metadata can enable it on another element
  type. Attached registration is the way to inherit across unrelated types (2D23).
- Registration defaults are required (2D4, forced). Every `register*` function takes
  `default_value : T`; metadata passed to an override or to `add_owner` keeps the default optional.
  WPF synthesizes `default(T)` when metadata is omitted (`AutoGeneratePropertyMetadata`), and
  Avalonia defaults the argument to `default`; MoonBit has no universal default for an unconstrained
  `T`. Deliberate difference 7.
- Call: the default value of a registration is only the argument. Metadata that also has one fails with an error, because
  one of the two would be ignored. In WPF there is only the one in the metadata.
- Registration without metadata leaves the registering type free for one `override_metadata`, as `Register` calls
  `OverrideMetadata(ownerType, ...)` only for metadata that it was given. `register_read_only` always uses it up, because
  `RegisterReadOnly` makes metadata when there is none (`src/wpf_DP.cs:59-78, 130-144`). The attached variants never do, because
  their metadata is the default metadata (`:164-190, 231-236`). The registration default is validated
  once, and a registration that fails registers nothing (Call). WPF validates the default again with the metadata of the owner
  type, and keeps the name when only the second validation fails.
- Callback signatures (2D2, Call). Validation is `(T) -> Bool`, coercion `(DependencyObject, T) -> T
  raise` and a metadata change callback `(DependencyObject, DependencyProperty[T], T, T) -> Unit
  raise`, receiving the object, the property, the old and the new effective value.
- A duplicate name on one owner type fails, as WPF's `PropertyAlreadyRegistered`. Names are per owner
  type and its added owners; a derived type may register a name that a base type has (WPF allows it).
- `add_owner(property, owner, metadata?)` as WPF and Avalonia `AddOwner`: same identity, the name
  becomes resolvable on the new owner, metadata applies as an override, and a name clash fails.
  `add_owner` without metadata is allowed on a read-only property. With metadata on a read-only
  property it fails before the name is added, because WPF's `AddOwner` checks the name and then calls
  the unkeyed `OverrideMetadata`, which throws `ReadOnlyOverrideNotAllowed`; the key holder adds the
  owner without metadata and applies metadata with `override_metadata(key~)` (review D7). An owner
  from another registry fails before anything changes (D2).
- Lookup by owner type and name (`lookup_property`) searches base types, as WPF
  `DependencyProperty.FromName`.
- Any property may be read and set on any dependency object of the same registry, as in all three
  frameworks. Owner types govern name lookup only. An object's type uses its own metadata, else the
  metadata of its nearest base type that has some, else the default metadata.

### D6. Metadata and overrides (Owner research, option representation Call)

- Metadata has a default value (required at registration, optional in an override, D5), a change
  callback, a coercion callback and extension options. MoonBit cannot subclass `PropertyMetadata`
  into `FrameworkPropertyMetadata`, so options are optional arguments of `PropertyMetadata::new` (Call):
  `inherits : Bool` and `logical_content : (T) -> DependencyObject?` now, and later options such as
  `AffectsMeasure` and `BindsTwoWayByDefault` as more arguments, which breaks no caller. The specifications
  write `inherits(true)` for the option. An earlier plan had a list of option values, which would be a second
  way to give what the default value and the callbacks give as arguments. `inherits` lives in metadata, as WPF
  places it, so a type can override it. Both options are stored and merged here, and have their effect with the
  logical tree (D12) and inheritance (D13).
- Call: `PropertyMetadata[T]` is what a caller gives, with every part optional. It does not change and can be used for
  many types and properties, unlike the metadata of WPF, which is sealed when it is used. `get_metadata` returns
  a `MergedMetadata[T]`, in which nothing is missing.
- `override_metadata(property, type, metadata)` follows WPF `PropertyMetadata.Merge` and Avalonia: an
  omitted default value or coercion callback comes from the nearest base type's metadata (or the
  default metadata); change callbacks chain base first; an omitted option keeps the base setting, and
  an explicit `inherits(false)` turns inheritance off for that type and the types that inherit its
  metadata (WPF `FrameworkPropertyMetadata.Merge`, review D15). One override per type; any registered
  type may override (WPF only requires a DependencyObject type).
- Validation and merge timing (2D16). Only an explicitly supplied override default is validated; an
  omitted one comes from base metadata that was already validated (WPF `SetupOverrideMetadata` checks
  `IsDefaultValueModified`, `src/wpf_DP.cs:463-470`). Omitted fields merge from the nearest base
  metadata available when the override is applied, and the result is sealed then; a later override of
  a base type leaves already merged descendant metadata unchanged (WPF `SetupOverrideMetadata` reads
  `GetMetadata(dType.BaseType)`, then `ProcessOverrideMetadata` calls `InvokeMerge` and `Seal`,
  `src/wpf_DP.cs:476, 572-575`). A type without its own override still resolves through its
  nearest base type at read time, so it sees a later base override.
- Each option states its merge rule (2D16). `inherits`: an omitted value keeps the base setting, an
  explicit value replaces it (WPF `FW_InheritsModifiedID`, `src/wpf_FPM.cs:599-601`).
  `logical_content`: the same rule, Call, because WPF puts content behaviour in `ContentControl`
  rather than in metadata. Future flags such as `AffectsMeasure` OR with the base, as WPF does
  (`src/wpf_FPM.cs:585-589`).
- Late overrides (Owner, 2026-12-01, review D8 option A): an override is not rejected because objects
  exist, matching the code of WPF (`SetupOverrideMetadata` checks only sealing, type, a second
  override, the key and the default) and Avalonia (`OverrideMetadata` rejects only a second override).
  Overrides belong before any instance of the affected type exists: WPF documents later overrides as
  inconsistent and Avalonia as undefined. Here a later override applies to later reads of values that
  are not stored; stored values, including stored coercion results, are not re-evaluated and nothing
  is notified. This behavior is outside the compatibility contract (see "Outside the compatibility
  contract"). Merged metadata is immutable once applied, as WPF freezes it (`Sealed`).

### D7. Validation and coercion (Owner)

- The validation callback `(T) -> Bool` belongs to the property, as WPF `ValidateValueCallback`, MAUI
  `validateValue` and Avalonia `validate`. It is not in metadata and cannot be overridden. It runs on
  the registration default, on the default of an override that supplies one (an override that omits
  the default makes no validator call, as WPF validates only `IsDefaultValueModified` metadata,
  `src/wpf_DP.cs:463-470`; 3D2), and on every `set_value` and `set_current_value` value. It does not
  run on inherited values; they were validated where they were set.
- Coercion is `(DependencyObject, T) -> T raise` in metadata (2D2). Owner, accepted 2026-12-01:
  coerced values are not validated again (Avalonia and MAUI agree against WPF).
- Coercion runs before the new entry is committed (2D2), as WPF `UpdateEffectiveValue` calls
  `ProcessCoerceValue` before `SetEffectiveValue` (`src/wpf_DO.cs:1380-1426`). A coercion error
  therefore leaves the outer operation uncommitted, while nested mutations that the callback
  completed before failing stay committed.
- Coercion of default values (Owner rule: WPF unless Avalonia and MAUI agree against it), checked
  against the sources on 2026-12-01:
  - WPF, `src/Microsoft.DotNet.Wpf/src/WindowsBase/System/Windows/DependencyObject.cs`:
    `GetValue` with no stored entry returns the metadata default without coercion.
    `UpdateEffectiveValue` runs the callback only `if (metadata.CoerceValueCallback != null &&
    !(isClearValue && newEntry.FullValueSource == (FullValueSource)BaseValueSourceInternal.Default))`,
    with the comment that the callback "coerces all property values but the default". So
    `ClearValue` back to the default skips coercion, while `CoerceValue` (an `IsCoerced`
    re-evaluation) and other invalidations that fall back to the default, such as an inheritance
    re-evaluation after a tree change, coerce the default and store the result.
  - Avalonia, `src/Avalonia.Base/PropertyStore/EffectiveValue`1.cs`: the constructor stores the
    default uncoerced, and `DisposeAndRaiseUnset` (clear) falls back to the uncoerced default.
    `ValueStore.cs` `CoerceValue` calls `CoerceDefaultValue` when no effective value exists, which
    coerces the default and stores it. Inherited-value removal raises the uncoerced default.
  - MAUI, `src/Controls/src/Core/BindableObject.cs`: `GetValue` returns `property.DefaultValue` when
    no context exists; `ClearValue` invokes `CoerceValue` for side effects only and discards its
    result; `CoerceValue` returns early when no context exists.
  - Result: on read and on `clear_value` all three leave the default uncoerced, so we do too. On an
    explicit `coerce_value`, WPF and Avalonia coerce the default and MAUI does nothing, so WPF
    stands. On a fallback after removal from a parent, WPF coerces, Avalonia does not and MAUI has no
    general inheritance, so WPF stands.
  - Clearing to an inherited base (2D14): WPF's exception covers only a clear whose new entry comes
    from the default (`ClearValueCommon` and the condition at `src/wpf_DO.cs:1404-1405`). An authorized
    clear removes the local and current modifiers and resolves the remaining base; an inherited base
    is coerced again, a plain default is used uncoerced. That holds also when only an inherited value was there, so
    such a clear notifies when the coercion gives another result now.

### D8. Value precedence and current values (Owner research, layer list Call)

Owner research: the precedence model follows WPF (3D3). MAUI's `SetterSpecificity` has no general
inherited-property layer: its specificities are the default, style, binding, dynamic resource,
manual, trigger, visual state, animation and handler (`src/maui_SS.cs:7-49`). This change has
three base layers (local, inherited, default), a current-value modifier
and coercion on top. An object stores one value for each property that has more than its default: the
base value with its source, and the modifier that replaces it (Call, as `EffectiveValueEntry` of WPF). One
function, `DependencyObject::update`, makes every operation, and the source of the base value is decided at one
place in it, where the inherited layer and later style, template and animation layers are inserted without
changing callers. A stored value keeps its base value, also one from the default, so a late override does not
change it.

`set_current_value` follows WPF (`DependencyObject.UpdateEffectiveValue` and `ProcessCoerceValue` in
`src/Microsoft.DotNet.Wpf/src/WindowsBase/System/Windows/DependencyObject.cs`, flag
`IsCoercedWithCurrentValue` in `EffectiveValueEntry.cs` of the same folder), checked against the
dotnet/wpf `main` source on 2026-12-01 (review D2):

- The base value comes from the local value, then the inherited value, then the default.
  `set_current_value` keeps that base and its source, and applies a modifier flagged as current when
  the value differs from the base. A current value equal to the base stores nothing
  (`ProcessCoerceValue` sets a coerced value only when it differs from the base value).
- `set_current_value` replaces any existing current or coerced modifier (2D3): WPF rebuilds the entry
  from the base (`newEntry = new EffectiveValueEntry(dp, FullValueSource.IsCoerced)`,
  `src/wpf_DO.cs:1283-1287`) without preserving the old modifier. A value equal to the base therefore
  clears a prior current value, re-coerces from the base and notifies if the effective value changed.
- Metadata coercion receives the modified value (`GetFlattenedEntry(RequestFlags.CoercionBaseValue)`
  returns the current value while the flag is set). If coercion changes it, an ordinary coercion
  result is stored and the flag is dropped (`EffectiveValueEntry.SetCoercedValue`); later coercion
  starts again from the base value.
- `read_local_value` returns the flagged current value if present, else the local value, else unset:
  `ReadLocalValueEntry` returns `entry.IsCoercedWithCurrentValue ? entry.ModifiedValue.CoercedValue :
  entry.LocalValue`. `local_values` uses the same rule, as `GetLocalValueEnumerator` calls
  `ReadLocalValueEntry`.
- Explicit `coerce_value` with a flagged current value reapplies it: `CoerceValue` calls `SetCurrentValue` with it
  (`src/wpf_DO.cs:1074-1083`), so the value is validated again, and then coercion runs on it.
- A new base value discards the current value (`preserveCurrentValue` is only set by trigger
  invalidations, which this change does not have). This includes a new inherited base: the inherited
  base is resolved even while a current value overlays it, and a change of it discards the current
  value. A local base keeps precedence over a new inherited value, so an inheritance walk leaves a
  current value over a local base in place (review D16).
- `clear_value` removes both the local and the current value; it never touches inherited or default
  values.
- Checked against WPF on .NET 10: 2,000 random sequences of 25 operations on a type and a derived type, with coercions and
  change callbacks that set, clear or coerce the property again or fail, gave the same results, coercion calls, notifications,
  effective values and local values in both. 1,000 random registrations with 7 overrides or added owners each gave the same
  errors, defaults, options and callbacks (D6). Coercions that give values which the validation rejects were left out, because
  WPF validates them (D7).

### D9. Change notification and nesting (Owner, limit value Call)

Owner, accepted 2026-12-01:

- The old value is read before coercion and compared with the new one after the commit (`UpdateEffectiveValue`,
  `src/wpf_DO.cs:1263, 1495`). When a coercion callback sets its own property, that change is notified first, and the
  outer one then has the old value from before both. A comparison function sees the new value on the object.
- An operation validates, coerces (D7), commits the new state, then runs the metadata change
  callbacks (base first, D6) with the old and new effective values, then the object change handlers
  in registration order, as WPF's `PropertyChangedCallback` followed by `DependencyPropertyChanged`
  listeners and Avalonia's `OnPropertyChanged` then `PropertyChanged`. Equal values do not notify.
- The object's handler list is taken after the metadata change callbacks have run and before the
  first object handler runs (2D15, reversing the copy before the first callback of review D1):
  Avalonia reads its event delegate after `OnPropertyChangedCore`, and WPF calls `OnPropertyChanged`
  before it snapshots dependents. A handler that a metadata callback adds or removes therefore takes
  effect in the same notification; one that a handler adds or removes takes effect from the next. A
  nested notification takes its own list.
- Changes made inside a coercion callback, change callback or handler run immediately, nested, as
  WPF and Avalonia.
- Call: a nesting limit of 128, exposed as the constant `nesting_limit`. One depth counter counts
  nested property mutations of this package and nested routed event raises of `add-routed-events`
  together, because a change handler that raises an event whose handler changes a value recurses
  through both. The root package exposes the counter as `guard_nesting(label, f)`, which runs `f` one
  level deeper and fails with a nesting-limit error naming `label` past the limit.
- Call (review D1, scope 2D12): a property mutation or routed raise enters the shared guard before
  any user code runs: the validation callback, a custom equality, a coercion callback, a change
  callback or a handler. A tree edit that can run inheritance callbacks enters it too, before its
  validation. A validator, comparator or coercion callback that mutates a property is therefore
  bounded. The depth is restored on every exit, normal or by error, so a later independent operation
  starts at the depth of its caller.
- Call: callbacks and handlers may raise. An error from validation or coercion leaves the operation
  uncommitted (D7). An error from a change callback or handler propagates out of the operation that
  triggered the notification, skips the remaining callbacks and handlers of that notification, keeps
  committed values and restores the depth. A WPF exception from a callback likewise leaves the value
  set.
- Mixed recursion fixture (review D19), shared with `add-routed-events`: each `Click` handler toggles
  `Width` between 0 and 1, and every effective change of `Width` raises `Click` synchronously. The
  shared guard fails at the configured depth, the error reaches the first caller, and a later
  independent raise succeeds. This change tests the fixture with `guard_nesting` standing in for the
  raise; `add-routed-events` runs it with real raises.
- Measurements for the limit (Call, task 3.4, toolchain 0.10.20 on Windows, the stack that `moon test` gives:
  `moonrun` for wasm and wasm-gc, Node for js, the process for native). The table has the levels that fit on the stack
  when the named function sets the property again. `mixed` is a handler that calls `guard_nesting` around the next set,
  and has two levels of the guard for each of these. `user` is a handler that makes ten more calls of closures before
  the next set. The measured step is 5 %.

  | Target | handler | `changed` | `coerce` | `validate` | `equal` | mixed | user |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | wasm, debug | 896 | 832 | 992 | 832 | 832 | 768 | 384 |
  | wasm, release | 928 | 832 | 1024 | 864 | 896 | 800 | 416 |
  | wasm-gc, debug | 800 | 736 | 896 | 800 | 736 | 672 | 384 |
  | wasm-gc, release | 832 | 768 | 960 | 832 | 768 | 672 | 384 |
  | js, debug | 640 | 608 | 736 | 640 | 624 | 544 | 272 |
  | js, release | 672 | 608 | 736 | 640 | 624 | 560 | 288 |
  | native, debug | 832 | 736 | 928 | 864 | 896 | 672 | 296 |
  | native, release | 1920 | 1600 | 2112 | 2048 | 2112 | 1664 | 800 |

  js in debug builds has room for the fewest levels. 128 need less than a quarter of it without user code, and less than
  half of it with ten more calls in each level. `add-routed-events` adds the frames of a raise to a level, and can lower
  the limit when they need more than those ten calls.
- The same measurement for edits of trees (tasks 6.1 and 6.2). In each level the handler of an element makes two new elements and
  gives the next change of an inherited value to one of them: by `add_logical_child`, the `add` or the `replace` of a collection,
  logical content, or a value set on the parent (`walk`). `user` is `add_logical_child` with ten more calls of closures.

  | Target | `add_logical_child` | `add` | `replace` | content | `walk` | user |
  | --- | --- | --- | --- | --- | --- | --- |
  | wasm, debug | 560 | 480 | 480 | 336 | 560 | 312 |
  | wasm, release | 608 | 512 | 496 | 352 | 592 | 336 |
  | wasm-gc, debug | 512 | 448 | 448 | 312 | 512 | 312 |
  | wasm-gc, release | 544 | 480 | 464 | 320 | 528 | 320 |
  | js, debug | 400 | 352 | 416 | 256 | 400 | 224 |
  | js, release | 416 | 352 | 416 | 264 | 416 | 240 |
  | native, debug | 480 | 400 | 400 | 280 | 448 | 240 |
  | native, release | 1280 | 1184 | 1024 | 928 | 1280 | 704 |

  A level of logical content is the largest, because a change of a value and an edit of the tree are in one level of the guard.
  128 of them need half of the stack on js. So the limit stays, and has less to spare than the table above shows.
- Object change handlers receive the object, the erased `PropertyInfo` and the old and new values as `AnyValue`.
  They are the change source that `add-property-paths` filters by property. They get the object, as the
  sender of WPF and Avalonia, because a handler that captures it makes a cycle (D4).
- Call: a new handler is added at the end of the list, behind what a notification that runs now goes over, and a removal makes a new
  list. So a notification keeps the handlers that it started with and copies nothing, and adding 32,000 handlers to one object takes
  1 to 6 ms instead of 4 to 7 s. Removing them one by one still copies the list each time, as `Delegate.Remove` of .NET does: 0.2 to
  0.3 s for 8,000. Removal in place was measured and is faster by a factor of 2.5 only, because the search and the move of the later handlers
  stay. A new list is also needed to free a handler: `Array::remove` of MoonBit leaves the removed element in the buffer. The stored values of an
  object are for the same reason in an array without spare room. The "Handler that captures its object" probe and one
  for an object that was its own value failed on native and linear wasm before that.

### D10. Handler removal by token (Call, forced)

WPF removes a handler by delegate equality. MoonBit closures have no equality, so
`add_change_handler(obj, handler)` returns a `HandlerToken`, and `remove_change_handler(obj, token)
-> Bool` removes exactly that handler from that object. It returns false, and changes nothing, for a
token already removed or added to another object.

Token minting (3X3, Call): `HandlerToken` is a public opaque type with `Eq` and `Hash`.
`HandlerToken::new()` mints a token that differs from every token minted before in the process, and
`add_change_handler` mints its tokens the same way. `add-routed-events` mints the tokens of its
instance handler lists with it, so `add_handler` and `remove_handler(element, token)` return and
take this type. `add-property-paths` uses the type only for dependency-property subscriptions, which
keep the object and the token and call `remove_change_handler(obj, token)`; its plain change sources
return unsubscribe functions instead and never see a token.

### D11. Logical element tree (Owner, details Call)

Owner, 2026-12-01: one logical tree now; the API leaves room for a visual tree.

- Owner types carry an `element` flag, inherited by derived types (like deriving from
  `FrameworkElement`). Only elements have a logical parent and children. A non-element child is
  ignored, as WPF's `FrameworkObject.ChangeLogicalParent` does nothing for a child that is neither a
  `FrameworkElement` nor a `FrameworkContentElement`. Call: a non-element parent is an error. In WPF
  the case cannot arise, because `AddLogicalChild` is a protected member of `FrameworkElement` and
  `FrameworkContentElement` only; a function that takes any dependency object must reject it.
- Scope (review D17): this capability exposes element-to-element links. Enumerating non-element
  logical content (WPF `LogicalTreeHelper.GetChildren` returns any object) and tree-based resource
  lookup are out of scope.
- API with MAUI names and WPF rules: `add_logical_child`, `insert_logical_child`,
  `remove_logical_child`, `logical_parent`, `logical_children`. The container links children; the XAML
  loader never does, as in WPF (`ContentControl.OnContentChanged`, `UIElementCollection`), Avalonia
  (`Panel` with `LogicalChildren`) and MAUI (`Layout` calls `AddLogicalChild`).
- A logical parent and child belong to the same registry. A cross-registry link fails before the link
  is made, whether made directly, through an `ElementCollection` or through logical content (D2,
  review D13); a direct call or collection edit then changes nothing, and a content transfer keeps
  the stored value and completed stages and checks the incoming element's registry before it
  detaches it from a current parent (D12, 3D-OD3, 4D1).
- Owner, 2026-12-01: tree cycles follow WPF exactly. `add_logical_child` and `insert_logical_child`
  make only WPF's two checks, in `FrameworkElement.ChangeLogicalParent`
  (`src/Microsoft.DotNet.Wpf/src/PresentationFramework/System/Windows/Generated/FrameworkElement.cs`):
  `HasLogicalParent` ("Specified element is already the logical child of another element. Disconnect
  it first.") when the child has a different parent, and `CannotBeSelfParent` ("Element cannot be its
  own parent."). There is no ancestor check, so a caller can link a loop.
- A loop, or a tree that is too deep, is detected only by a walk. Every walk (route building in
  `add-routed-events`, inheritance walks, ancestor walks) counts the elements it visits along one
  parent chain, that is depth, not the total visited, and fails with the tree-loop error once the count
  passes 4,096, as `UIElement.BuildRouteHelper` does with `MAX_ELEMENTS_IN_ROUTE` (`if (cElements++ >
  MAX_ELEMENTS_IN_ROUTE) throw new InvalidOperationException(SR.TreeLoop)`, with `cElements` starting
  at 0, so WPF throws on the 4,098th element, at depth 4,097 counting the start as depth 0; the spec
  states the limit that way). Tree walks use WPF's
  `LogicalTreeLoop` message ("Logical tree depth exceeded while traversing the tree. This could
  indicate a cycle in the tree."); routes use `TreeLoop` in `add-routed-events`. As in WPF, the parent
  link is set before the re-evaluation walk, so an add that closes a loop leaves the link in place and
  then fails.
- Recovery from a loop (review D11): after an add closes a loop and fails, removing the element that
  closed it breaks the link in both directions, even when resolving the old inherited values reaches
  the loop limit. The removal does not fail in that case: it unlinks, and inheritance then resolves
  through the repaired tree, comparing against the stored values (D13). Any ancestry scan made during
  recovery stops after 4,096 ancestors (2D20), so a loop cannot make it run forever.
- Ancestry for tree changes (2D11): a tree edit takes the inherited values of the new parent from
  that parent's stored (cached) state, as WPF's `TreeChangeInfo` seeds its walk from the parent's
  inheritance state, instead of walking to the root. Linking a long chain one element at a time
  therefore costs no ancestor walk, and only a traversal that reaches depth 4,097 is the tree-loop
  error.
- Attaching an element to the parent it already has is idempotent for child membership (review D14).
  WPF's `ChangeLogicalParent` throws only when `_parent != newParent`; the container owns the children
  list in WPF, and here the tree keeps the child once at its existing index.
- `remove_logical_child` clears the parent only when it is the caller, as WPF's `RemoveLogicalChild`
  (`if (fo.Parent == this) fo.ChangeLogicalParent(null)`); otherwise it does nothing (2D8). Called
  directly on an element that an `ElementCollection` of the caller holds, it unlinks the element and
  removes it from the caller's `logical_children`, but the collection keeps its slot, as WPF's
  `RemoveLogicalChild` leaves `Panel.Children` intact (`dl-wpf/LogicalTreeHelper.cs:384`). Rejected:
  removing it from the owning collection as well (2D-R2), which goes beyond WPF and is not forced.
- Changing the children of an element whose children a walk is iterating fails with WPF's
  `CannotModifyLogicalChildrenDuringTreeWalk` ("Cannot modify the logical children for this node at
  this time because a tree walk is in progress."), checked in `AddLogicalChild` and
  `RemoveLogicalChild`.
- The guard belongs to the element whose children are iterated, not to the whole tree. A callback of `A` can change the
  children of `A` during a walk over the children of its parent, because the walk enumerates the children of `A` after
  that callback (checked with .NET 10, source check of groups 5 and 6).
- Order of a tree edit (review D10): the shared nesting guard is entered (D9, 2D12), then validation in the
  order of `AddLogicalChild` and `ChangeLogicalParent` (`dl-wpf/Gen_FrameworkElement.cs:184-307`): the type of the parent, a walk
  in progress (also for a child that is no element and is then ignored, `:190-203`), an existing parent, self-parenting, and then
  the registry and the index, which WPF does not have here; a
  pre-edit validation failure leaves state unchanged. Then the link is
  committed so that both sides agree, and only then
  do the inheritance walks and their notifications run. Collection slots follow the order of D12.
  An edit made of several stages (a collection `replace` or `clear`, a content transfer) runs each
  stage's link change and walk before the next stage starts (D12). A collection `remove`, `remove_at` or `clear` and a content
  transfer make the walk-in-progress check in each unlink or link stage, as WPF's
  `RemoveLogicalChild` and `AddLogicalChild` do (`dl-wpf/Gen_FrameworkElement.cs:184-193, 232-241`),
  so that check can fail after earlier stages have committed (4D-OD3, which named `clear`; `RemoveInternal` and `RemoveAt` have
  the same order, `dl-wpf/UIElementCollection.cs:202-207, 296-313`).
- Failure semantics (2D9, completing review D10; 3D1): a walk or callback failure returns the first
  error, stops the remaining stages and walks of that edit and keeps the stages already committed, as
  WPF's staged edits do: a `UIElementCollection` replace whose old-element walk throws leaves the old
  element in its slot without a parent link, because `ClearLogicalParent(e)` runs before
  `vc[index] = value` (`dl-wpf/UIElementCollection.cs:119-127`). A walk resumed after a nested
  change (a callback that changes a source value or the tree mid-walk) resolves its pending
  descendants against the latest committed source before writing their stored inherited values, so
  it never writes a value captured before the nested change. That includes a coercion callback that changes the source: when the
  inherited base has changed while the coercion of an element ran, the nested walk has updated that element, and the operation
  starts again with the base of that moment, one level deeper in the guard. Nothing is notified twice then. WPF writes and
  notifies the old value here. Call: the same holds for a clear, a coercion and a current value, when the base that they found
  is out of date. Descendants that a failed walk did not
  reach keep their last stored values until a later walk reaches them or a tree edit re-evaluates
  them (Owner, 3D-OD1; difference O3 under "Owner differences from WPF").
- Call: the logical children are a list through the elements, each of which has its neighbors, and the parent has the first, the
  last, their number and the number of walks over them. So the cost to add, to insert before a known child and to remove does not
  depend on the number of children, and nothing is left in a buffer. `logical_children` gives a copy. A walk finds its way back
  through the parents, which cannot change while the walk goes over their children, so it needs no stack.
- `route_parent(element)` returns the logical parent, or nothing at the root (review D17).
  `add-routed-events` builds routes with it. Routes that combine visual and logical ancestry (WPF's
  visual parent, else logical parent) are out of scope; a later visual tree may extend `route_parent`.

### D12. Element collection and logical content (Owner research, defaults Owner and Call)

- `ElementCollection` (WPF `UIElementCollection`, Avalonia `Controls`) is owned by a parent element
  and links or unlinks on add, insert, remove, remove at, replace and clear, in the order of D11. It
  validates before it changes, so pre-edit validation failures leave state unchanged. `clear` checks
  the logical walk guard after emptying slots; if it fails at the first unlink, all logical links
  remain (4D-OD3), as WPF's `ClearInternal` calls `vc.Clear()` before `ClearLogicalParent(e)`
  (`dl-wpf/UIElementCollection.cs:259-268`) and `RemoveLogicalChild` throws before unlinking
  (`dl-wpf/Gen_FrameworkElement.cs:232-248`). The owner's `logical_children` list then still holds
  the former elements while the collection is empty; that list is deliberate difference 9, since
  WPF's `Panel` enumerates `this.Children` (`dl-wpfpanel/Panel.cs:143-155`, dotnet/wpf main). A walk or callback failure keeps the stages already committed (D11, 3D1): a failed
  `replace` can leave the old element in its slot without a parent link, and a failed `clear` leaves
  the collection empty and the elements after the failing one still linked.
- Call (review D14): the collection rejects adding, inserting or replacing with an element that is
  already in another slot of it, with an error naming the element and that index, and an element
  with any other logical parent link with the `HasLogicalParent` message, as `Panel.Children` rejects
  a parented element (WPF raises its visual-parent error there; this collection has no visual tree).
  Replacing a slot with its current element is a no-op. An element whose logical parent is the owner, but which has no slot (after a
  failed `clear` or a direct `add_logical_child`), can be added: `ChangeLogicalParent` accepts the same parent. `remove` of an
  element without a slot unlinks it when the owner is its parent, as `RemoveInternal` calls `ClearLogicalParent` for any element.
- Call: WPF's `Panel` enumerates its `Children`, so its logical children have the order of the slots. Here the list is stored (deliberate
  difference 9), and a linked element is put before the element of the nearest later slot that the owner parents, or at the end.
  The two orders are the same as long as only the collection changes the children.
- Call: an object that is no element cannot be in the collection, because `UIElementCollection` takes a `UIElement`. An element
  that has another parent and a slot gets the error of the parent, which `AddInternal` finds first
  (`dl-wpf/UIElementCollection.cs:174-184`). The collection has a set of its elements beside the slots, so the check for another
  slot does not depend on their number. `replace` makes its checks again after the walk over the old element, and fails when a
  callback has changed the slot, which WPF does not check: it writes to the index.
- Collection edit order (2D7, correcting the review D10 wording; conflict check K6). All edits
  validate first. `add` and `insert` store the slot, then link the element and walk its subtree:
  MAUI `Layout.Add`/`Insert` insert and then call `AddLogicalChild` (`dl-maui/Layout.cs:65-90,
  177-261`) and Avalonia updates logical children after the collection changed (`dl-av/Panel.cs:134-175`),
  agreeing against WPF, whose `AddInternal` links before it inserts. `remove` and `remove_at` remove
  the slot, then unlink and walk, as all three do. `replace` unlinks the old element and walks its
  subtree while the slot still holds it, then assigns the slot, then links the new element and walks
  its subtree: WPF's indexer order (`ClearLogicalParent(old)`, `vc[index] = value`,
  `SetLogicalParent(value)`, `dl-wpf/UIElementCollection.cs:120-126`), because MAUI and Avalonia differ
  from each other on the intermediate state. In WPF an occupied slot then fails with "Specified index is already in use", an error of
  its visual tree that leaves the old element without a parent (checked with .NET 10). This collection has no visual tree, and MAUI and Avalonia
  both replace an occupied slot, so the replacement succeeds here. `clear` empties the collection, then unlinks one former
  element and walks its subtree before it unlinks the next, in index order, and stops at the first
  error (Owner, 3D-OD2). This is WPF `ClearInternal`, which copies the children, calls `vc.Clear()`
  and then calls `ClearLogicalParent(e)` per element (`dl-wpf/UIElementCollection.cs:244-273`);
  `ClearLogicalParent` calls the parent's `RemoveLogicalChild` (`:497-500`), which unlinks through
  `ChangeLogicalParent(null)` (`dl-wpf/Gen_FrameworkElement.cs:232-248`). After a walk error the
  collection is empty, the elements already unlinked have no parent, and the later elements keep
  their parent link without a slot (2D9). During the first element's walk callbacks, the later
  elements still have their parent, as in WPF. A `clear` called while a walk iterates the owner's
  children follows WPF too (Owner, 4D-OD3): `ClearInternal` empties the slots before the first
  `ClearLogicalParent`, and `RemoveLogicalChild` throws `CannotModifyLogicalChildrenDuringTreeWalk`
  before it unlinks (`dl-wpf/UIElementCollection.cs:259-268`, `dl-wpf/Gen_FrameworkElement.cs:238-241`),
  so the call fails at the first unlink with the slots empty and every logical link in place.
- Unlinking by a collection follows 2D8: removing or replacing a slot unlinks its element only when
  the collection's owner is still its logical parent, so a slot left behind by a direct
  `remove_logical_child` or a content transfer (below) is removed without touching the element's
  current parent.
- The `logical_content` metadata option makes a property's element value a logical child, as
  `ContentControl.Content`. It takes a function from `T` to an optional dependency object (Call,
  because values are typed). When two unequal values have the same element, the tree does not change (Call; in WPF the element is
  the value).
- Owner, 2026-12-01 (review D12 option A, wording corrected by 2D6; 4D-OD2): logical content always
  detaches incoming content from its current logical parent, as WPF `ContentControl.OnContentChanged`
  (`dl-wpf/ContentControl.cs:259-293`), which tests `logicalParent != null` and removes the content
  through `LogicalTreeHelper.RemoveLogicalChild` (`dl-wpf/LogicalTreeHelper.cs:384-399`), clearing
  that parent link only. WPF has no option to keep the old link, so the option has no `detach`
  argument (Owner, 4D-OD2, removing the `detach: false` mode of review D12). A source
  `ElementCollection` keeps its slot, and a source content property keeps its value, as WPF leaves
  `Panel.Children` and the old `Content`. A content property can unlink only the child it holds, and
  only while it is that child's parent (2D8).
- Content transfer order (Owner, 3D-OD3, replacing the pre-commit checks and delayed walks of 2D10).
  WPF does the transfer in `ContentControl`'s change callback, registered with `Content`
  (`dl-wpf/ContentControl.cs:224-231, 246-252`), so it runs after the new value is committed and
  works on the change's `e.OldValue` and `e.NewValue`. Here the stages use the old and new effective
  values, so a coercion result is what gets linked. When the effective content changes, the value
  is committed, then three stages run in WPF's order (`:259-293`), each a complete tree edit with its
  own checks and walk:
  1. if there is old content, unlink it as `remove_logical_child` does: the walk-in-progress check
     on the receiver first, whether or not the receiver still parents the old content, then the
     unlink only if the receiver is still its parent, then its subtree walk
     (`dl-wpf/Gen_FrameworkElement.cs:232-248`: the guard at `:238-241` precedes the ownership test
     at `:245`; 4D5);
  2. if the incoming value is an element, check its registry against the receiver's (D2; 4D1), so
     that a mismatch fails before any detach and leaves its current parent intact; then, if it has
     any logical parent, including the receiver itself, remove it from that parent as
     `remove_logical_child` called on that parent does, with that parent's walk-in-progress check,
     then walk its subtree (`dl-wpf/ContentControl.cs:269-287` tests `logicalParent != null`; 4D5);
  3. link the incoming element as `add_logical_child` does, with its checks (a walk in progress over
     the receiver, `HasLogicalParent`, `CannotBeSelfParent`, the registry; a non-element is ignored),
     then walk its subtree (`dl-wpf/Gen_FrameworkElement.cs:184-207, 296-307`).
  Nothing is checked before the commit. A stage error returns the first error, skips the later
  stages and the rest of that notification, and keeps the value and the completed stages (2D9).
  When there was no old content, the receiver is checked only in stage 3, after the incoming element was detached. A handler that
  sets the content again during a stage does not stop the outer transfer, which then links its own element too, so the
  object has two children (WPF does the same, checked with .NET 10). The notifications are those of logical links: in WPF an element that is
  taken from a `Panel` can keep inheriting through its visual parent in between, and this module has no visual tree.
  WPF has no registry check (deliberate difference 1); placing it before the detach keeps the
  isolation rule of D2 that a cross-registry operation changes no link of the other registry. Call:
  the stages run first in the notification, before the property's metadata change callbacks and
  object change handlers, because in WPF they are the callback of the registering `ContentControl` metadata, which a derived
  override's callbacks follow (D6).

### D13. Property value inheritance (Owner research, algorithm Call)

- An element inherits a property when the metadata for its type sets `inherits(true)`. Because
  ordinary registration metadata applies to the owner type and its subclasses (D5), an ordinary
  property inherits on its owner type and derived types, and on another element type only through an
  explicit override or `add_owner` metadata; an attached property inherits on any element (2D23, as
  WPF reads the metadata resolved for the element's type). Inheritance of an ordinary property across
  a type on which it does not inherit is outside the compatibility contract (see that section),
  because WPF's documentation calls it undefined.
- Coercion of inherited values follows D7, including its exceptions for an untouched default and a
  clear that returns to the default (2D24).
- Resolution (review D3): an inheriting element uses the value that an ancestor entry supplies. An
  element supplies a value to its descendants when the property inherits on it and it holds an entry:
  a local value, a current value, a stored coercion result or an inherited value. The nearest
  supplying ancestor wins; elements on which the property does not inherit are passed through without
  taking or supplying a value (review D15). When no ancestor supplies an entry, the element uses its
  own metadata default, not the parent's. Coercion then applies. This is WPF's lookup through
  `InheritanceParent.LookupEntry` with `RequestFlags.SkipDefault` and Avalonia's
  `ValueStore.TryGetInheritedValue`.
- The same tree gives the same values, whatever the order in which it was made and the values were set (Owner, 2026-12-02,
  delegated to a reviewer). So an attach passes a value through elements on which the property does not inherit, as a change of
  the value does, and each element that gets another value notifies.
- Call: an element on which a property does not inherit stores what its parent supplies, beside its own value (`passed`), and
  supplies that. So each element needs only its parent for an attach, a detach, a clear and a change. The alternative is to
  search the ancestors. That needs a limit, because an element can be its own ancestor, it makes a chain of 4,000 such elements
  quadratic, and an attach would have to find out for each type whether some property does not inherit on it.
- Call: an attach first stores the default value of each property that will arrive, so that the array grows once. Such a value counts
  as nothing that is stored. So it does no harm when an error or a handler ends the evaluation before the inherited value replaces
  it: a late override (D6) still reaches the element.
- Inherited values are stored on each element (Call, review D11; kept by Owner decision 3D-OD1
  option B), so an element's old value is read without an ancestor walk, and a walk that is cut short
  by a loop leaves every element with a value it can compare against. WPF instead lets an element
  without its own entry read through an inheritance-parent pointer
  (`wpfsrc/DependencyObject.cs:234-249`), which `SynchronizeInheritanceParent` sets to the parent, if
  the parent is a self-inheritance parent, else to the parent's own inheritance parent (`:2957-2978`);
  a self-inheritance parent stores the inheritable values that its own type's metadata inherits
  (`MergeInheritableProperties`, `:2985-3017`). The Owner chose stored values because WPF's model
  makes reads depend on that cache state and changes some reads without notification, which the
  settled results of `add-property-paths` cannot observe. Every element whose stored value changes
  notifies. The four resulting differences are O1 to O4 under "Owner differences from WPF".
- Value change (review D4): an inheritance walk starts when the value an element supplies to its
  descendants changes, including when an entry starts or stops supplying it, even if the element's own
  effective value is unchanged (a local value equal to the default). Public change callbacks run only
  when an effective value changes. Descendants are walked depth-first in child order by the walk of D11, which has no
  recursion.
- Pruning of value-change walks (2D21). An ancestor's change passes through elements whose metadata
  disables inheritance: they neither take nor supply the value, and the walk continues to their
  children (WPF `OnInheritablePropertyChanged` returns true for a node that is not an inheritance node,
  `dl-wpf/PresentationFramework_System_Windows_TreeWalkHelper.cs:936-1095, 1117-1160`). At an eligible
  element, the walk stops below it when its effective value and its supplying status did not change,
  which covers local values, current values over a local base and coercion to an equal value. WPF's
  walker stops at a node whose value did not change
  (`dl-wpf/PresentationFramework_System_Windows_TreeWalkHelper.cs:1050-1064`). Owner, 3D-OD1 option
  B: an eligible element that starts or stops holding a supplying (stored) entry counts as changed
  even when its effective value is equal, because its descendants resolve through its stored value
  (D13 resolution), so the walk continues and every descendant whose stored value changes notifies;
  WPF stops there and its descendants read the new value without notification (difference O1). A
  change of source at the origin starts the walk even when the origin's value is equal, as WPF
  notifies an inherited property whose base value source changed
  (`wpfsrc/DependencyObject.cs:1519-1521`). An element that the walk reaches counts as changed in the same way when the source of
  its base changes.
- Tree change (review D5, 2D22): an attach concerns the properties that the new parent supplies, and a detach the inherited
  values of the subtree whose source is outside it.
  After the link is committed, affected nodes are processed depth-first in child order and each element
  whose effective value differs notifies (WPF `TreeChangeInfo` and `TreeWalkHelper.InvalidateOnTreeChange`,
  Avalonia `SetInheritanceParent`). A property passes an element whose metadata
  disables inheritance, an unchanged effective value and
  supplying status ends it on that branch, and a changed coerced value counts as a new source.
- Call: WPF keeps a list of the properties that are still invalidated for each level (`InheritablePropertiesStack`,
  `InvalidateTreeDependentProperties`, same file, 229-266). Here each element is compared with what it inherits now, with the same
  function for an attach and a detach. A property is evaluated when the stored value, or the one that passes, is not equal to
  what the parent supplies, also when only one of them is there. So the
  walk keeps no state, and a tree edit also repairs what an earlier failed walk did not reach. The properties that an element gets
  at once are stored with one new array.
  Avalonia propagates without the metadata check and MAUI has no general rule, so they do not agree
  against WPF, in which an element below one with inheritance disabled reads one value or the other (difference O2).
- The attach and detach traversal itself does not prune (2D20): it visits the whole subtree even where
  every property has been dropped or a local value blocks a property, as WPF's `OnAncestorChanged`
  visitor always continues. Call: the subtree walk runs on every add and insert, even when no
  inheritable value is set, so a loop that the add closes fails at once with the tree-loop error (WPF's
  `ChangeLogicalParent` also always calls `InvalidateOnTreeChange`). The new parent's inherited values
  come from its stored state (2D11, D11), so the walk never climbs to the root.
- As WPF documents, a property inherited across unrelated types should be registered attached; the
  README says so.
- Notifications during a walk may change values, which nest (D9). They may not change the children of an element whose
  children a walk is iterating (D11).
- Checked against WPF on .NET 10 (task 6.3): 3,000 random sequences of 40 operations on ten elements, with links, removals, moves by
  logical content, values, current values, coercions, types with other coercions and handlers that change a second inherited
  property. Effective values, local values, parents and notifications were equal after 119,815 of the steps that were
  compared, and 12 sequences stopped being equal. These have three causes:
  - WPF notified the same change of an element twice, when a handler changed the second property during a tree edit (3 sequences).
  - WPF kept an inherited entry with the default value after the source was cleared. That entry then counted as a source, and
    discarded the current value of an element that was added below it (6 sequences). Here such an entry goes away.
  - An attach gave an element a new base and the coercion gave the same effective value as before. WPF evaluates the elements
    below again, which shows only when one has a current value or a coercion that depends on something else (3 sequences). Here
    the property ends on that branch, as "Re-evaluation on reparenting" says.
- These were left out of that comparison. The elements are in the logical tree only, because a visual child uses its visual parent.
  Each has a local value of a third inherited property, so that WPF stores its inherited values (O4). All types have the same
  default, and no value is equal to it (O1). No type disables inheritance (O2, next item), and no callback fails (O3). A handler does not
  change the property whose walk is under way, because WPF then writes values from before that change (D11). The notifications
  of a step were compared for each property. WPF starts a walk of its own below an element that coerces an inherited value, so the
  order between two properties differs there from "all properties of one element first".
- The comparison gave the same numbers after an element got to store what passes. Then it ran with types that disable inheritance:
  - 3,000 random sequences of 40 links, removals, sets and clears on twelve elements, five of them of such a type, without
    coercions and current values. Here the values after all 120,000 steps were those that the tree and the local values give. WPF
    had the same after 117,662 of them. In the others, elements had a value that depends on the steps before: their own default
    although an ancestor had a value, or the value of a former ancestor.
  - `Root`, `Middle` with inheritance disabled and `Leaf`, for each order of the steps and with and without stored inherited values
    on `Middle` and on `Leaf`. Difference O2 has the results.
- WPF's `FlowDirection` re-coercion on a tree change is out of scope (review D17).

## Outside the compatibility contract

- Metadata overrides after instances of the affected type exist (Owner, review D8). WPF documents the
  result as inconsistent and Avalonia as undefined. This module defines it: later reads of values
  that are not stored use the new metadata, stored values and stored coercion results stay, and
  nothing is notified. Tests pin this behavior, but callers must not rely on it matching WPF or
  Avalonia.
- Inheritance of an ordinary (non-attached) property across an element type on which its metadata
  does not inherit (2D23). WPF's documentation calls cross-boundary inheritance of ordinary properties
  undefined. This module has the rule of D13 for it too: the value passes through such an element, with a change of the value and
  with a change of the tree. Callers who need inheritance
  across unrelated types register the property attached, or enable it with an override.

## Deliberate differences

Items 1 to 9 are forced by MoonBit; the module README repeats this list together with the two choices
that follow MAUI and Avalonia and the Owner differences O1 to O4 below.

1. **Registry type with a global default.** WPF and Avalonia keep registrations in hidden static
   tables. MoonBit has no static constructors per type, and tests need isolation, so the registry is a
   value with a process-wide default that every function uses unless given another. Because owner ids
   are per registry, operations that mix values of two registries fail (D2).
2. **Nesting limit.** WPF's `DependencyObject` has a nested-operation check with a maximum of 153,
   but it is compiled out (`// #define NESTED_OPERATIONS_CHECK`, `src/wpf_DO.cs:4, 1240-1248,
   3462`), so WPF nests without a limit until the stack runs out (3D3), and .NET then terminates the
   process by default: a `StackOverflowException` cannot be caught
   ([StackOverflowException remarks](https://learn.microsoft.com/dotnet/api/system.stackoverflowexception#remarks); 4D7).
   A stack overflow cannot be recovered from on wasm either, so nested property mutations (validators, comparators and coercion
   callbacks included), tree edits that run inheritance callbacks, and the routed event raises of
   `add-routed-events`, stop at `nesting_limit` (128) with an error.
3. **Typed properties and erased values.** WPF stores `object` values; MoonBit has no `Any` type, so
   properties are `DependencyProperty[T]`, values of unknown type are `AnyValue` read back through a
   `ValueKey[T]`, and, without overloading, the keyed setters have their own names `set_with_key` and
   `clear_with_key` (D3, D5, 2D17).
4. **Removal by token.** WPF removes handlers by delegate equality. MoonBit closures have no equality,
   so add functions return a `HandlerToken`.
5. **Composition instead of inheritance.** Types embed a dependency object and register a host value
   (D4), because MoonBit has no struct inheritance.
6. **Releasable host association.** The host value and the object reference each other, which
   reference-counted backends may not reclaim, so `release_host` breaks the cycle (D4). WPF's object
   is its host, so it has no such call.
7. **Required registration default.** WPF synthesizes `default(T)` and Avalonia defaults the argument;
   MoonBit has no universal default for an unconstrained `T`, so `register*` takes `default_value`
   (D5, 2D4).
8. **Runtime element flag.** WPF decides whether an object takes part in the logical tree by deriving
   from `FrameworkElement` or `FrameworkContentElement`. Without a class hierarchy, owner types carry an
   `element` flag that derived types inherit (D11, 2D17).
9. **Concrete child lists.** WPF asks each element for its `LogicalChildren` enumerator, which a panel
   computes from its `Children` collection. Composed MoonBit types have no virtual members the tree
   could call (D4 rejects a trait object), so the tree stores each element's logical children. After a
   direct `remove_logical_child` or a content transfer, an `ElementCollection` slot can therefore hold
   an element that its owner's `logical_children` no longer lists, where WPF would still enumerate it
   (D11, D12, 2D6, 2D8, 2D17). Conversely, after a `clear` whose walk guard fails at the first
   unlink, `logical_children` still lists the former elements of an empty collection, where WPF's
   `Panel.LogicalChildren` enumerates the empty `this.Children` (`dl-wpfpanel/Panel.cs:143-155`).

Two further choices are not forced by MoonBit; they follow MAUI and Avalonia, which agree against WPF
(2D17, 2D-R1):

- **Coerced values are not validated again** (Owner, D7). WPF revalidates.
- **Coercion without `UnsetValue`.** A WPF `CoerceValueCallback` may return
  `DependencyProperty.UnsetValue` to reject a value and keep the old one. Avalonia's
  `Func<AvaloniaObject, T, T>` (`src/av_SPM.cs:44`) and MAUI's `value = property.CoerceValue(this,
  value)` (`src/maui_BO.cs:720`) have no such result, so coercion returns a `T`; a callback that wants
  to keep the old value returns it.

### Owner differences from WPF

Owner decision 3D-OD1 (option B, 2026-12-01) keeps stored inherited values (D13) and notifies
wherever a stored value changes. It is not forced by MoonBit; it keeps every read deterministic and
notified, which `add-property-paths` observers rely on. It differs from WPF's inheritance-parent
model (`wpfsrc/DependencyObject.cs:234-249, 2957-3017`) in four observable ways. The README lists
them with the differences above.

- **O1. Notification below an element that starts supplying.** In "Eligible intermediate element at
  its default", `Root` sets a local value equal to the default. WPF starts the walk, because the
  base value source changed (`wpfsrc/DependencyObject.cs:1519-1521`), and stops at `Middle`, whose
  value did not change (`dl-wpf/PresentationFramework_System_Windows_TreeWalkHelper.cs:1050-1064`).
  The set can make `Root` a self-inheritance parent (`wpfsrc/DependencyObject.cs:3183-3190`), but
  the pruned walk leaves `Leaf`'s inheritance-parent pointer as the last tree change set it
  (`:2957-2978`). WPF sends no `Leaf` notification: `Leaf` reads 12 if its existing pointer reaches
  `Root`, or keeps its default 14 if it has no inheritance parent (`:234-249`) (4D6). Here `Middle`
  stores an inherited entry, the walk continues, and `Leaf` reads 12 and notifies one change from 14
  to 12.
- **O2. Values across an element with inheritance disabled** (Owner, 2026-12-02, delegated to a reviewer; before that an attach
  did not pass such an element). Here `Leaf` reads 20 and notifies, when `Middle` with `Leaf` is added below `Root`, when `Leaf` is
  added to `Middle`, and when `Root` gets its value later. In WPF this depends on whether `Middle` and `Leaf` are self-inheritance
  parents, which means that an inherited property was set on them. `Leaf` then reads its inheritance parent or the values that it
  merged (`wpfsrc/DependencyObject.cs:2957-2978, 2985-3017`). What `Leaf` reads on .NET 10:

  | Self-inheritance parents | attach below `Root` with 20 | `Root` gets 20 after the attach |
  | --- | --- | --- |
  | none | 20, not notified | 12, but notified as 20 |
  | `Middle` | 12 | 12, but notified as 20 |
  | `Leaf`, with or without `Middle` | 12 | 20, notified |

  Both attaches give the same. This change has the result of the first attach row for every order, which is the one without the
  flag, and notifies it as each stored value.
- **O3. Reads after a failed walk.** In "Sibling not reached after a failure", `B` keeps its stored
  20 until a later walk reaches it. In WPF an element without its own cached entry reads through
  its inheritance parent (`wpfsrc/DependencyObject.cs:234-249`), so such a sibling reads the new
  value at once. An element on which the property does not inherit keeps what passed it in the same way.
- **O4. Current value over an inherited value.** It stays until the base changes, and `read_local_value` gives it. WPF does so only
  when the element is a self-inheritance parent. Otherwise it notifies the current value and then removes the entry
  (`unsetValue`, `wpfsrc/DependencyObject.cs:1470-1502`), so that the element still reads the inherited value (checked with .NET 10).
  This change gives the deterministic one of WPF's two results.

## Risks / Trade-offs

- [Parent and child references form cycles: every parent-child link points both ways, and so do a
  host and its object and a handler that captures its object. The toolchain's `moonbit.h` and
  `runtime.c` show native using reference counting with cycle collection, and linear wasm has no
  finalizers, so a dropped structure may stay allocated on linear wasm] → Tasks 2.4, 3.5 and 5.3
  verify the four shapes of D4 before the host API is frozen. `release_host`,
  `remove_change_handler` and detaching subtrees (`remove_logical_child`, clearing the
  `ElementCollection`) break each cycle; the README states which steps each backend needs.
- Linked elements stay allocated on native and linear wasm when a program drops them, and also the children of an element that was
  unlinked itself (task 5.3, debug builds). So a program that drops a tree has to unlink every element of it, not only its root.
  After that everything is freed, and an element that was unlinked is freed while its former parent and its former collection are
  in use. `Array::remove` leaves the former last element in the buffer, so a collection overwrites it, and `clear` takes a new
  array. The probe on native fails without that.
- Packaging of the reclamation checks (2D18): `pkgs/dependency-object/src` stays pure MoonBit. The probes are in the
  unpublished module `pkgs/dependency-object-probes`, because a package outside `src` cannot belong to the module. On native an
  external object counts the markers of a fixture that still exist after it. On linear wasm a fixture runs 16,000 times with
  markers of 4 KiB, and the memory may grow by 16 pages, which is 65 bytes for each run. `wasm-gc` and `js` run the same
  fixtures as behavioural tests without GC assertions.
- Results on the pinned toolchain, in debug and release builds. Each fixture is freed on native and linear wasm after its step.
  Without `release_host` the hosted leaf stays allocated on both, on native also after `moonbit_collect_cycles_for_testing`,
  because the host value is in a closure, which the cycle collection does not follow. The same holds for a handler
  that captures its object and for an object that is its own value, until `remove_change_handler` and `clear_value`.
- Memory on linear wasm in release builds: an object with nothing stored needs 64 bytes, of which the links of the tree are 16. A
  local `Double` value needs 112 bytes more, because an `AnyValue` is a closure. An inherited value needs 48 bytes, and 20 of them
  need 752, because the elements share the `AnyValue`. A value that only passes needs the same. The first child of an element needs 32 bytes. (The bytes
  between two growths of the memory, divided by the number of objects. An earlier measurement gave more, with a cruder method.)
- [Global default registry is shared state across tests] → Tests that register types create their own
  registry; README examples use the default.
- [Inheritance walks on every tree change cost O(subtree × inheritable properties)] → Only the values that an element stores and
  those that its parent supplies are compared. Building a deep tree from the leaves up walks over each subtree again, as in WPF.
- Times in release builds on one machine, best of 7, in milliseconds. The properties are attached and have one metadata:

  | Operation | js | wasm-gc | wasm | native |
  | --- | --- | --- | --- | --- |
  | add 10,000 children to a collection, nothing inherited | 1.4 | 1.3 | 4.0 | 4.2 |
  | the same with 1 inherited property | 3.5 | 5.1 | 18 | 17 |
  | the same with 20 inherited properties | 42 | 44 | 222 | 211 |
  | build a tree of 10,000 from the root down, ten children each, 20 inherited | 44 | 43 | 205 | 221 |
  | set an inherited value above 10,000 children | 0.9 | 0.9 | 4.2 | 5.1 |
  | clear a collection of 10,000, nothing inherited | 0.2 | 0.2 | 1.9 | 2.1 |
  | the same with 20 inherited properties | 32 | 22 | 136 | 130 |
  | unlink a tree of 10,000 whose root has local values of the 20 properties | 10 | 13 | 81 | 80 |

  After an element got to store what passes (D13), the same programs were run before and after the change, one after the other.
  The times of this table were equal within the noise, for example 224 and 232 ms for 10,000 children with 20 properties on wasm,
  and 232 and 233 ms on native. The sizes above did not change. The new cases, in milliseconds:

  | Operation | js | wasm-gc | wasm | native |
  | --- | --- | --- | --- | --- |
  | chain of 4,000 from the root down, nothing inherited | 0.2 | 0.2 | 1.0 | 1.2 |
  | the same with 20 inherited properties | 14 | 18 | 92 | 96 |
  | the same on a type that overrides them with `inherits(false)` | 17 | 28 | 121 | 124 |
  | attach such a chain of 4,000 at once | 17 | 29 | 119 | 123 |
  | add 10,000 children of that type, 20 properties | 52 | 97 | 347 | 382 |
  | add 10,000 children below such a chain of 4,000, 1 property | 3.7 | 5.0 | 22 | 25 |
  | add 10,000 children, 1 inherited property and 5,000 others registered | 5.2 | 7.3 | 24 | 30 |

  So such elements cost as much as others, and their number above an element does not matter.

  One inherited property costs about 1 µs for each element on the targets that count references. The search for the metadata
  of a type took half of it, until a property without metadata for single types skipped that search.
- [An error raised from a callback leaves committed state with partial notification] → Matches WPF.
  Documented with the notification order.
- [Typed options need an argument per option kind] → New options are more optional arguments, not a breaking change.

## Migration Plan

No released code changes. The XAML member mapping is in `add-xaml-dependency-integration`.

Change dependencies: this change depends on no other change. `add-xaml-dependency-integration`
(dependency-property members), `add-routed-events` and `add-property-paths` depend on it;
`add-xaml-foundation` does not.

## Open Questions

- The nesting limit of 128 is measured for changes of properties (D9). The raise tasks of `add-routed-events` measure
  event-only and mixed recursion on all four targets (review D19). Changing `nesting_limit` changes no spec scenario.

## Review items

The consolidated review of 2026-12-01 for this change, and where each item is applied.

| Item | Decision | Requirements | Tasks |
| --- | --- | --- | --- |
| D1 guard before user code | D9 | Shared nesting guard; Errors from callbacks and handlers; Change notification | 3.4 |
| D2 current-value precedence | D8 | Value precedence; Current values; Local value enumeration | 3.1, 3.3 |
| D3 own default as fallback | D13 | Inheritable properties | 6.1 |
| D4 source-only transitions | D13 | Propagation of value changes | 6.1, 6.3 |
| D5 both ancestries | D13 | Re-evaluation on reparenting | 6.2 |
| D6 registration metadata | D5 | Registration metadata; Inheritance through elements of any type | 4.1, 6.1 |
| D7 read-only `add_owner`, erased setters | D3, D5 | Add an owner type; Erased property access | 3.1, 4.2 |
| D8 late overrides (Owner) | D6 | Override rules | 4.1 |
| D9 reference cycles | D2, D4 | Registry identity; Dependency objects; Releasing object cycles | 2.2, 2.4, 3.5, 5.3 |
| D10 edit order on failure | D11, D12 | Order of tree edits; Element collection edit order | 5.1, 5.2, 6.2 |
| D11 loop recovery | D11, D13 | Recovery from a tree loop | 6.2 |
| D12 content detach (Owner) | D12 | Logical content property | 5.2 |
| D13 registry isolation | D2, D11 | Registry identity; Registry isolation; Registry of linked elements | 2.1, 2.3, 3.1, 5.1 |
| D14 repeated attachment | D11, D12 | Single logical parent; Element collection | 5.1, 5.2 |
| D15 `inherits(false)` | D6, D13 | Inheritance turned off on a type | 4.1, 6.1 |
| D16 current over inherited | D8, D13 | Current value over an inherited value | 6.1 |
| D17 scope notes | D11, D13 | Element types; Route parent; Propagation of value changes | 5.1 |
| D18 task ordering | none | none | groups 2, 3, 5, 6 |
| D19 mixed recursion | D9 | Shared nesting guard (scenario "Mixed recursion") | 3.4 |

The second-pass review of 2026-12-01 for this change. 2D-R1 (coercion returning `Use(T)` or
`KeepPrevious`) and 2D-R2 (`remove_logical_child` also removing from the owning collection) are
rejected; 2D-R1 is applied as the relabelling in 2D17.

| Item | Decision | Requirements | Tasks |
| --- | --- | --- | --- |
| 2D1 read-only through the erased API | D3 | Erased property access; Read-only properties | 3.1, 3.3 |
| 2D2 callback signatures, commit order | D5, D7, D9 | Coercion; Errors from callbacks and handlers | 3.2, 3.4 |
| 2D3 current value equal to the base | D8 | Current values | 3.3 |
| 2D4 required registration default | D5, D6; difference 7 | Register a dependency property | 2.3 |
| 2D5 identity accessors | D2, D3, D5 | Identity accessors; Property identity is immutable; Erased property access; Merge of change callbacks and options | 2.1, 2.2, 2.3, 3.1, 4.1 |
| 2D6 content leaves the source slot | D12; difference 9 | Logical content property | 5.2, 5.4 |
| 2D7 collection edit order | D12 | Element collection edit order; Order of tree edits | 5.2, 6.2 |
| 2D8 link ownership | D11, D12 | Remove a logical child; Logical content property | 5.1, 5.4 |
| 2D9 failure semantics | D11 | Order of tree edits; Element collection edit order; Propagation of value changes | 6.2 |
| 2D10 content pre-commit checks (replaced by 3D-OD3) | D12 | Logical content transfer order | 5.2, 6.2 |
| 2D11 ancestry for tree changes | D11, D13 | Tree loops; Re-evaluation on reparenting | 5.1, 6.2, 6.3 |
| 2D12 nesting guard scope | D9, D11 | Shared nesting guard (including "Callback-driven tree edit") | 3.4, 6.2 |
| 2D13 NaN and equality | D3 | Value equality | 2.2, 2.3, 3.3, 3.4, 3.6 |
| 2D14 clear re-coerces an inherited base | D7 | Clear value | 3.1, 6.1 |
| 2D15 handlers snapshotted after metadata callbacks | D9 | Change notification; Change handler tokens | 3.4 |
| 2D16 override validation and merge timing | D6 | Metadata overrides; Override rules | 4.1 |
| 2D17 scope and differences | Non-goals; differences 3, 7-9 | none | 2.5, 3.7, 5.5 |
| 2D18 reclamation packaging | D4; Risks | Releasing object cycles | 2.4, 3.5, 5.3 |
| 2D19 release gate | none | none | 1.3 |
| 2D20 task order and notes | D11, D13 | none | 2.2, 2.3, 3.1, 3.3, 6.4 |
| 2D21 walks pass disabled elements | D13 | Propagation of value changes; Inheritance turned off on a type | 6.1 |
| 2D22 attach and detach invalidation | D13 | Re-evaluation on reparenting | 6.2 |
| 2D23 inheritance on owner types | D5, D13; outside the contract | Inheritance through elements of any type | 6.1 |
| 2D24 coercion wording | D13 | Inheritable properties | 6.1 |

The verification pass of 2026-12-01 for this change, with the Owner's answers of the same day.

| Item | Decision | Requirements | Tasks |
| --- | --- | --- | --- |
| 3D1 failure guarantees of collection edits | D11, D12 | Order of tree edits; Element collection edit order ("Walk error during replace") | 5.4, 6.2 |
| 3D2 override validation, inheritance qualifier | D7 | Validation ("Override without a default"); Inheritance through elements of any type | 4.1, 6.1 |
| 3D3 framework descriptions | D8; difference 2 | none | none |
| 3D-OD1 stored inherited values (Owner, B) | D11, D13; Owner differences O1 to O4 | Propagation of value changes; Re-evaluation on reparenting; Order of tree edits | 6.1, 6.2, 6.4 |
| 3D-OD2 `clear` one element at a time (Owner, A) | D12 | Element collection edit order ("Walk error during clear") | 6.2 |
| 3D-OD3 content transfer in WPF order (Owner, A) | D12 | Logical content property; Logical content transfer order; Registry of linked elements | 5.2, 6.2 |
| 3X3 identity APIs and handler tokens | D2, D10 | Identity accessors ("Erased keys as table keys"); Change handler tokens ("Minted tokens", "Token of another object") | 2.3, 3.4 |

The fourth delta check of 2026-12-01 for this change, with the Owner's decisions of the same day.
Findings 4D3 and 4D4 asked for Owner decisions, answered by 4D-OD2 and 4D-OD3.

| Item | Decision | Requirements | Tasks |
| --- | --- | --- | --- |
| 4D1 registry checked before the content detach | D2, D11, D12 | Registry of linked elements ("Content from a parent in another registry"); Logical content transfer order | 5.2 |
| 4D2 pruning needs value and supplying status unchanged | D13 | Equal inherited values do not notify; Re-evaluation on reparenting ("Equal intermediate element starts supplying on attach") | 6.1, 6.2 |
| 4D-OD2 no `detach: false` mode (Owner) | D6, D12 | Logical content property | 4.1, 5.2 |
| 4D-OD3 guarded `clear` follows WPF (Owner) | D11, D12 | Element collection edit order ("Failed clear during a walk") | 5.2, 6.2 |
| 4D5 detach from any parent, guard before ownership | D12 | Logical content transfer order ("Incoming element already linked to the receiver", "Guarded receiver without its old content") | 6.2 |
| 4D6 O1 WPF read of `Leaf` | Owner differences O1 | none | none |
| 4D7 context and difference 2 wording | Context; difference 2 | none | none |
