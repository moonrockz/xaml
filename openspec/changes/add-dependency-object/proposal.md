# Proposal

## Why

MoonBit has no dependency property system. The owner asked for one that behaves like WPF's
`DependencyObject` and agrees with MAUI's `BindableObject` and Avalonia's `AvaloniaObject`, with no
behavior of our own except where MoonBit forces it. The routed events, property paths and XAML
dependency-property members of later changes all need it first, together with a logical element tree
and property value inheritance.

## What Changes

- Add the published module `moonrockz/dependency-object` at `pkgs/dependency-object`. Its root package
  holds the property system, the logical element tree and property value inheritance. It imports
  nothing from `moonrockz/xaml` and no XML parser.
- A `PropertyRegistry` type with a process-wide default registry. Registration and lookup use the
  default registry unless the caller passes one, as `DependencyProperty.Register` is process-wide in
  WPF and Avalonia. The registry holds owner types (with an element flag), dependency properties and
  extension tables that the routed events and property path packages fill later. Each registry has a
  `RegistryId` that records can hold without holding the registry, and every operation that mixes
  values of two registries fails. Property operations and direct or collection links reject registry
  mismatches before mutation. Logical content checks the incoming element's registry after storing
  the value and unlinking outgoing content, before detaching or linking the incoming element.
- Typed `DependencyProperty[T]` with the property's equality (two NaNs equal, as WPF's
  `Object.Equals`), `ValueKey[T]` with shared keys for the primitive types, the erased `AnyValue`, and
  `PropertyInfo` with `equal_values`.
- Public identity accessors for the sibling packages and `moonrockz/xaml/schema`:
  `DependencyObject::registry()`, `owner_type()` and identity equality; `Eq` and `Hash` on
  `RegistryId`, `OwnerType`, `PropertyInfo` and value key ids (`ValueKey::id`, `AnyValue::key_id`);
  `OwnerType::base_type` and `is_element`; `DependencyProperty::info`; `PropertyKeyInfo` from
  `DependencyPropertyKey::info`, with `Eq` and `Hash`; `get_metadata(property, owner_type)`;
  `lookup_property`; and a public `HandlerToken` with `Eq`, `Hash` and `HandlerToken::new()`, so
  that `add-routed-events` mints its handler tokens from the same type.
- Registration in the WPF shape: `register`, `register_attached`, `register_read_only` and
  `register_attached_read_only`, each with a required default value (the read-only variants return a
  `DependencyPropertyKey[T]` used by `set_with_key` and `clear_with_key`), `add_owner`, metadata
  overrides with the WPF merge rules and timing, and a validation callback owned by the property. Ordinary registration metadata applies to the owner type
  and its subclasses, attached registration metadata to every type, as WPF. Overrides made after
  instances exist are not rejected; their effect is defined here and is outside the compatibility
  contract (Owner).
- Dependency objects by composition, with a host value that `release_host` can drop to break the
  host cycle on reference-counted backends, and object extension slots for per-object data of other
  packages (routed event handler lists).
- Property metadata with a default value, change and coercion callbacks and typed extension options.
  This change adds two options: `inherits(Bool)` and logical content, which always detaches an
  incoming element from its current parent by clearing that link only, as WPF `ContentControl`, so a
  source collection keeps its slot; there is no mode that keeps the old link, as WPF has none
  (Owner). The transfer runs after the value is stored, in WPF `ContentControl` order, each stage
  with its own checks (Owner).
- Value operations, typed and erased with the same rules: `get_value`, `set_value`,
  `set_current_value`, `clear_value`, `read_local_value`, `local_values` and `coerce_value`. The base
  value comes from the local, inherited and default layers, a current value applies over it as WPF's
  flagged modifier, and coercion applies last, resolved through an ordered layer list so that style
  and animation layers can be added later.
- Change notification: coercion before the commit, metadata change callbacks base first, then object
  change handlers in registration order over a copy taken after the metadata callbacks, removed by
  `HandlerToken`. Nested changes run immediately. The shared guard `guard_nesting` is entered before
  validation, custom equality, coercion, notification and tree edits that can run inheritance
  callbacks, is restored on every exit, and stops nesting at the constant `nesting_limit`, whose depth
  nested routed event raises share.
- A logical element tree with `add_logical_child`, `insert_logical_child`, `remove_logical_child`,
  `logical_parent`, `logical_children`, WPF's errors for a child that already has a parent and for
  self-parenting, a tree-loop error with recovery by removal, an `ElementCollection` helper whose
  edit orders follow MAUI and Avalonia for add and insert and WPF for replace and clear, and
  `route_parent`, which returns the logical parent. A failed walk keeps the stages already
  committed, as in WPF.
- Property value inheritance through the logical tree: an element takes the value its nearest
  supplying ancestor provides, else its own default. Values are re-evaluated when a supplied value
  changes and when a subtree is attached or detached, comparing what the former and the destination
  ancestry supply, with WPF's rules for elements whose metadata disables inheritance. Inherited
  values are stored per element and every stored change notifies (Owner); the three resulting
  differences from WPF's inheritance-parent model are recorded in the design and the README.
- Module setup: `moon.work` member, the shared root version and `validate:versions`, `README.mbt.md`,
  `scripts/publish.mbtx` (before `moonrockz/xaml`), `public_modules` in `scripts/release.mbtx` and the
  root README module table.

This change takes over the dependency-property content of `add-xaml-foundation` (its D6, D7, D9 and
the dependency part of D1 and D2) and corrects it to the WPF rules. `add-xaml-foundation` keeps only
the XAML pipeline; the mapping of XAML members to dependency properties is the change
`add-xaml-dependency-integration`.

### Out of scope

- Routed events and attached events (change `add-routed-events`, package
  `moonrockz/dependency-object/events`) and property paths (change `add-property-paths`, package
  `moonrockz/dependency-object/path`). Both depend on this change. This change leaves the hooks they
  need: registry extension tables, object extension slots, `route_parent`, `HandlerToken`, the shared
  nesting guard and object change handlers as change sources.
- The visual tree, routes that combine visual and logical ancestry, templates,
  `Loaded`/`Unloaded`/`Initialized`, `AttachedToLogicalTree`, `InheritanceBehavior` and inheritance
  context.
- Enumerating non-element logical content, tree-based resource lookup and WPF's `FlowDirection`
  re-coercion on tree changes.
- Any guarantee about metadata overrides made after instances of the affected type exist, which WPF
  documents as inconsistent and Avalonia as undefined.
- Style, trigger, template and animation value layers. The layer list leaves room for them.
- Data binding, binding modes, data validation, default value creators and `propertyChanging` (MAUI
  only), dispatcher affinity and `VerifyAccess`, `Freezable` and `INotifyPropertyChanged` (object
  change handlers stand in).
- Metadata options other than `inherits` and logical content, such as `AffectsMeasure` and
  `BindsTwoWayByDefault`. The option mechanism leaves room for them.
- WPF `GetValueSource`, `BaseValueSource` and `IsSet`-style queries, `InvalidateProperty`, a public
  metadata `Seal`, Avalonia direct properties, enumerating registered properties, and MAUI's
  `ChildAdded`, `ChildRemoved`, `DescendantAdded` and `DescendantRemoved` notifications.
- Any guarantee about inheriting an ordinary (non-attached) property across an element type on which
  its metadata does not inherit, which WPF documents as undefined.
- Any XAML behavior. `moonrockz/xaml` maps XAML members to dependency properties in
  `add-xaml-dependency-integration`.

## Capabilities

### New Capabilities

- `dependency-properties`: the property registry, owner types, dependency property registration,
  metadata and overrides, validation, coercion, value precedence, current values and change
  notification.
- `element-tree`: element types, the logical parent and children of an element, tree errors, the
  element collection and logical content helpers, and the route parent.
- `property-value-inheritance`: inheritable properties and the re-evaluation of inherited values when
  values or the tree change.

### Modified Capabilities

None. No specification exists in `openspec/specs/` yet.

## Impact

- New published module `moonrockz/dependency-object` (`pkgs/dependency-object`), root package
  `moonrockz/dependency-object`. Importers write `"moonrockz/dependency-object" @dependency`, because a
  hyphenated module name has no usable default alias.
- `moon.work`, `scripts/publish.mbtx`, `scripts/release.mbtx`, the `validate:versions` check and the
  root `README.md` list the new module. It shares the root `moon.mod` version and is published before
  `moonrockz/xaml`.
- Published module `moonrockz/xaml` is not changed here. `add-xaml-dependency-integration` adds its
  dependency on this module, imported only by `moonrockz/xaml/schema`.
- Change dependencies: this change depends on no other change. `add-xaml-dependency-integration`
  (dependency-property members), `add-routed-events` and `add-property-paths` depend on it;
  `add-xaml-foundation` does not.
- `CONTEXT.md` gains the terms element, logical tree, route parent, inherited value, current value
  and metadata option.
- `add-routed-events` and `add-property-paths` rely on `RegistryId`, `DependencyObject::registry()`
  and the identity accessors of design D2, the registry isolation rule, the shared nesting guard with
  its mixed-recursion fixture, and the release steps for reference cycles that this change defines.
  `add-xaml-dependency-integration` keys its tables by `PropertyInfo` and `OwnerType` and reads
  `local_values`.
- Reclamation probes live in an unpublished test package; `pkgs/dependency-object/src` stays pure
  MoonBit.
- No new third-party dependency. The module is unpublished (0.0.0) until the first release.
