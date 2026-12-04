# element-tree Specification

## Purpose
Defines the logical element tree of `moonrockz/dependency-object`: which dependency objects are
elements, how containers link and unlink logical children, WPF's tree errors, and the route parent
that routed events and inheritance walk.

## Requirements

### Requirement: Element types

An owner type SHALL be registrable as an element type. A type derived from an element type SHALL be
an element type. Only dependency objects of element types SHALL have a logical parent and logical
children. This capability SHALL expose element-to-element links only; enumerating non-element logical
content and tree-based resource lookup are out of scope.

#### Scenario: Element flag is inherited
- **WHEN** `FrameworkElement` is registered as an element type and `Button` derives from it without the flag
- **THEN** a `Button` object is an element

#### Scenario: Non-element parent
- **WHEN** `add_logical_child` is called with a parent whose type is not an element type
- **THEN** the call fails with an error that names the parent's type and nothing changes

#### Scenario: Non-element child is ignored
- **WHEN** a `Panel` element adds a `Brush` object whose type is not an element type as a logical child
- **THEN** the call succeeds, the `Brush` has no logical parent and `logical_children` of the `Panel` does not contain it

### Requirement: Add and insert logical children

`add_logical_child` SHALL append an element to the parent's logical children and set the parent as
its logical parent. `insert_logical_child` SHALL do the same at an index from 0 to the child count.
The XAML loader SHALL NOT link children itself; containers call these functions.

#### Scenario: Children in order
- **WHEN** a `Panel` adds `A`, adds `B`, then inserts `C` at index 1
- **THEN** `logical_children` of the `Panel` is `A`, `C`, `B` and `logical_parent` of each is the `Panel`

#### Scenario: Index out of range
- **WHEN** a `Panel` with two children inserts a child at index 3, or there a `Brush` object, which is no element
- **THEN** the call fails with an error that names the index and nothing changes

### Requirement: Registry of linked elements

A logical parent and its child SHALL belong to the same registry; a cross-registry link SHALL fail
with an error naming both elements' types. Direct and collection links SHALL reject the mismatch
before mutation. Logical content SHALL check the incoming element's registry after storing the value
and unlinking outgoing content, before detaching or linking the incoming element, so the element
keeps its current parent.

#### Scenario: Direct link across registries
- **WHEN** registries `R1` and `R2` each register an element type `Panel` and `Button`, and an `R1` `Panel` adds an `R2` `Button`
- **THEN** the call fails with an error that names `Panel` and `Button`, the `Button` has no logical parent and the `Panel` has no children

#### Scenario: Collection and content across registries
- **WHEN** an `R2` `Button` with no parent is added to the `ElementCollection` of an `R1` `Panel`, and set as the logical content of an `R1` `ContentControl` whose `Content` holds nothing
- **THEN** both calls fail with that error, the collection is unchanged, the `Content` value is the `Button`, stored before the link stage, and the `Button` has no logical parent

#### Scenario: Content from a parent in another registry
- **WHEN** an `R2` `Button` is a logical child of an `R2` `Panel`, and an `R1` `ContentControl` whose `Content` holds the `R1` element `A` has its `Content` set to the `Button`
- **THEN** the set fails with the registry error, the `Content` value is the `Button`, `A` has no logical parent, the `Button`'s logical parent is still the `R2` `Panel`, and the `R2` `Panel`'s logical children still contain the `Button`

### Requirement: Single logical parent

Adding an element that already has a different logical parent SHALL fail with the error "Specified
element is already the logical child of another element. Disconnect it first." and SHALL change
nothing. Adding or inserting an element that is already a child of the same parent SHALL succeed and
change nothing, as WPF's `ChangeLogicalParent` accepts the same parent.

#### Scenario: Child already has a parent
- **WHEN** `A` is a logical child of `Panel1` and `Panel2` adds `A`
- **THEN** the call fails with the message "Specified element is already the logical child of another element. Disconnect it first.", and `A` stays a child of `Panel1` only

#### Scenario: Child added twice to the same parent
- **WHEN** `Panel1` has children `A` and `B` and adds `A` again, then inserts `A` at index 2
- **THEN** both calls succeed, `logical_children` of `Panel1` is still `A`, `B`, and nothing is notified

### Requirement: No self-parenting

An element SHALL NOT be added as its own logical child. The call SHALL fail with the error "Element
cannot be its own parent." and change nothing.

#### Scenario: Self parent
- **WHEN** `Panel1` adds `Panel1` as a logical child
- **THEN** the call fails with the message "Element cannot be its own parent." and `Panel1` has no logical parent

#### Scenario: Self parent that has a parent
- **WHEN** `Panel1` is a logical child of `Root` and adds itself
- **THEN** the call fails with the "already the logical child of another element" message, which WPF checks first

### Requirement: Order of tree edits

A tree edit SHALL validate first, changing nothing on failure; collection removals and content transfers
check each stage as it runs. A committed link SHALL make both sides agree before its walk. A walk,
callback or stage failure SHALL return the first error, stop later stages and walks, and keep
committed stages. A resumed walk SHALL resolve pending descendants against the latest committed
source; descendants a failed walk did not reach SHALL keep their stored values until a later walk.

#### Scenario: Callbacks see a consistent tree
- **WHEN** `TextElement.FontSize` is an inheritable attached property, `Panel` has `FontSize` 20, and `A`'s change handler for `FontSize` reads the tree while `Panel` adds `A`
- **THEN** the handler sees `Panel` as `A`'s logical parent and `A` in `Panel`'s logical children

#### Scenario: Walk error keeps the edit
- **WHEN** `A`'s change handler for the inheritable `FontSize` fails while `Panel`, with `FontSize` 20, adds `A`
- **THEN** `add_logical_child` returns the handler's error, `A`'s logical parent is `Panel`, and `Panel`'s logical children contain `A`

#### Scenario: Sibling not reached after a failure
- **WHEN** `Root` has `FontSize` 20 and children `A` and `B`, `A`'s `FontSize` handler fails on its first call only, and `Root`'s `FontSize` is set to 30
- **THEN** `set_value` returns the handler's error, `Root` and `A` read 30, `B` still reads 20 and has not been notified, and a later change of `Root` to 40 notifies `B` from 20 to 40 (Owner difference O3: in WPF an uncached `B` reads 30 at once)

#### Scenario: Nested source change during a walk
- **WHEN** `Root` has `FontSize` 20 and children `A` and `B`, and `A`'s `FontSize` handler sets `Root`'s `FontSize` to 40 the first time it sees 30, while `Root`'s `FontSize` is set to 30
- **THEN** the call succeeds, `A` and `B` both end with 40, `B` is never written 30 after the nested change committed 40, and every notification on `B` reports a value that differs from its previous one

#### Scenario: Source change during a coercion in a walk
- **WHEN** `Root` has `FontSize` 20 and child `A`, the coercion of `A` returns what it gets and sets `Root`'s `FontSize` to 60 the first time it gets 50, and `Root`'s `FontSize` is set to 50
- **THEN** `A` and `Root` end with 60, and `A` notifies one change from 20 to 60

### Requirement: Tree loops

Adding a child SHALL NOT check for loops beyond self-parenting, and SHALL take inherited values from
the new parent's stored state rather than walking to the root. A walk of this module that reaches
depth 4,097 along one parent chain, with the start at depth 0, SHALL stop with a tree-loop error, as
WPF's `MAX_ELEMENTS_IN_ROUTE`. Changes committed before the error SHALL stay. Route building in
`add-routed-events` applies the same limit.

#### Scenario: Ancestor added as a child
- **WHEN** `Root` has child `A`, `A` has child `B`, and `B` adds `Root`, which has no parent
- **THEN** `Root`'s logical parent becomes `B`, the re-evaluation walk of `Root`'s subtree passes 4,096 elements, and the call fails with the error "Logical tree depth exceeded while traversing the tree. This could indicate a cycle in the tree."

#### Scenario: Chain deeper than the limit
- **WHEN** the inheritable `TextElement.FontSize` is registered, the first element has local `FontSize` 20, 5,000 elements are linked into one chain, each added to the previous one, and `FontSize` 30 is then set on the first
- **THEN** every add succeeds without walking to the root, the `set_value` commits 30 on the first element and then fails with the tree-loop error when the walk reaches depth 4,097, on every target, without overflowing the stack

#### Scenario: Chain at the limit
- **WHEN** the inheritable `FontSize` is registered and a chain of 4,097 elements (depths 0 to 4,096) gets `FontSize` 30 on its first element, and then a 4,098th element is added at depth 4,097 and the first element's `FontSize` is set to 40
- **THEN** the first `set_value` succeeds and the element at depth 4,096 reads 30, and the second fails with the tree-loop error

#### Scenario: Wide tree within the limit
- **WHEN** a root has 10,000 children and an inheritable value is set on it
- **THEN** the walk succeeds and each child notifies once

### Requirement: Recovery from a tree loop

After an add closes a loop and fails, removing the element that closed it SHALL break the link in both
directions and SHALL succeed, even when resolving the old inherited values reaches the loop limit.
Inheritance SHALL then resolve through the repaired tree.

#### Scenario: Remove the element that closed the loop
- **WHEN** `Root` has local `FontSize` 20 for the inheritable attached `TextElement.FontSize`, child `A` and grandchild `B`, `B` adds `Root` and the add fails with the tree-loop error, and `B` then removes `Root`
- **THEN** on every target the removal succeeds, `Root` has no logical parent, `B`'s children do not contain `Root`, `A` and `B` read 20, and a later `set_value(FontSize, 30)` on `Root` succeeds and notifies `A` and `B`

### Requirement: Remove a logical child

Removing a child SHALL unlink it only when the caller is its logical parent: `remove_logical_child`
SHALL then remove it from the caller's logical children and clear its parent. Removing an element
that is not a child of the caller SHALL succeed and change nothing. A direct `remove_logical_child`
of an element that an `ElementCollection` holds SHALL unlink it and leave the slot, as WPF's
`RemoveLogicalChild` leaves `Panel.Children`.

#### Scenario: Remove a child
- **WHEN** `Panel1` has children `A` and `B` and removes `A`
- **THEN** `logical_children` of `Panel1` is `B` and `A` has no logical parent

#### Scenario: Remove from the wrong parent
- **WHEN** `A` is a child of `Panel1` and `Panel2` removes `A`
- **THEN** the call succeeds and `A` stays a child of `Panel1`

#### Scenario: Direct removal of a collection item
- **WHEN** `Panel1`'s collection holds `A` and `B`, and `Panel1` calls `remove_logical_child(A)`, then the collection removes `A`
- **THEN** after the first call `A` has no logical parent, `Panel1`'s logical children are `B`, and the collection still holds `A`, `B`; the collection's removal then takes out the slot, changes no parent link and notifies nothing

### Requirement: No tree changes during an inheritance walk

Adding, inserting or removing a logical child of an element whose children an inheritance walk is
iterating SHALL fail with the error "Cannot modify the logical children for this node at this time
because a tree walk is in progress." (WPF `CannotModifyLogicalChildrenDuringTreeWalk`) and SHALL
change nothing.

#### Scenario: Change callback adds a child during a walk
- **WHEN** `FontSize` is inheritable, `Root` has children `A` and `B`, `A`'s `FontSize` change callback adds a logical child to `Root`, and `FontSize` changes on `Root`
- **THEN** the `add_logical_child` call fails with the message "Cannot modify the logical children for this node at this time because a tree walk is in progress." and `Root`'s children are unchanged

#### Scenario: Child added to the element that is notified
- **WHEN** `Root` has `FontSize` 20 and children `A` and `B`, `A`'s `FontSize` handler adds `X`, which has the default 12, to `A`, and `Root`'s `FontSize` is set to 30
- **THEN** the add succeeds, because the walk is not iterating the children of `A` yet, `X` notifies one change from 12 to 30, and `B` notifies after it

#### Scenario: Walk in progress is checked before the parent
- **WHEN** in a walk over the children of `Root` a callback adds `C`, a child of `Panel2`, to `Root`, and removes `C` from `Root`
- **THEN** both calls fail with the walk-in-progress message, as in WPF, although `C` has another parent

### Requirement: Element collection

An `ElementCollection` owned by a parent element SHALL link each element it gains and unlink each it
loses, on add, insert, remove, remove at an index, replace at an index and clear. Gaining an element
that is in another slot SHALL fail with an error naming that index, and one with another parent with the
"already the logical child" error. An element that the owner parents without a slot SHALL get the slot
and keep its link. Replacing a slot with its current element SHALL change nothing.

#### Scenario: Replace an item
- **WHEN** a `Panel`'s collection holds `A` and item 0 is replaced with `B`
- **THEN** the collection holds `B`, `B`'s logical parent is the `Panel` and `A` has no logical parent

#### Scenario: Item that has another parent
- **WHEN** `A` is a child of `Panel2` and is added to `Panel1`'s collection
- **THEN** the add fails with the message "Specified element is already the logical child of another element. Disconnect it first." and the collection is unchanged

#### Scenario: Item already in another slot
- **WHEN** `Panel1`'s collection holds `A` and `B`, and `A` is added again, inserted at index 2, and placed into slot 1 by replace
- **THEN** each call fails with an error that names `A` and index 0, and the collection still holds `A`, `B`

#### Scenario: Replace with the current element
- **WHEN** slot 0 of `Panel1`'s collection holds `A` and is replaced with `A`
- **THEN** the call succeeds, the collection still holds `A`, `B`, `A`'s parent is `Panel1`, and nothing is notified

#### Scenario: Element that the owner has without a slot
- **WHEN** `Panel1` has the logical child `A` from `add_logical_child`, and `A` is added to its collection
- **THEN** the collection holds `A`, `Panel1`'s logical children contain `A` once, and nothing is notified

#### Scenario: Remove an element without a slot
- **WHEN** `Panel1` has the logical child `A` from `add_logical_child`, and its collection, which does not hold `A`, removes `A` and then `B`, a child of `Panel2`
- **THEN** `A` has no logical parent, as WPF `UIElementCollection.Remove` clears the parent of any element that it is given, and `B` keeps its parent

### Requirement: Collection items among the logical children

An element that a collection links SHALL come in the owner's logical children directly before the
element of the nearest later slot that the owner parents, or else at the end.

#### Scenario: Insert between items
- **WHEN** `Panel1`'s collection holds `A`, `B` and `C`, `Panel1` removes `B` with `remove_logical_child`, and `D` is inserted at index 1
- **THEN** the collection holds `A`, `D`, `B`, `C`, and `Panel1`'s logical children are `A`, `D`, `C`

### Requirement: Element collection edit order

Pre-edit validation failures SHALL leave state unchanged; later failures keep committed stages.
`add`/`insert` SHALL store the slot, then link and walk. `remove`/`remove_at` SHALL remove the slot, then
check the walk guard, unlink and walk, and `clear` SHALL empty the slots and then do so for each element
in order; when the guard fails, the remaining links stay. `replace` SHALL unlink and walk the old element while the
slot holds it, assign the slot, then link and walk the new one.

#### Scenario: Add stores the slot before linking
- **WHEN** the inheritable `TextElement.FontSize` has default 12, `Panel1` has `FontSize` 20, and `A`'s `FontSize` handler records `Panel1`'s collection while `A` is added to it
- **THEN** the handler sees the collection holding `A` and `A`'s logical parent as `Panel1`

#### Scenario: Remove takes out the slot before unlinking
- **WHEN** `Panel1` has `FontSize` 20, its collection holds `A`, and `A`'s `FontSize` handler records the collection and `A`'s parent while `A` is removed
- **THEN** the handler sees a collection without `A` and `A` with no logical parent

#### Scenario: Replace notifies the old subtree first
- **WHEN** the inheritable attached `TextElement.FontSize` has default 12, `Panel1` has `FontSize` 20, its collection holds `A`, and slot 0 is replaced with `B`, which has no parent
- **THEN** `A` notifies a change from 20 to 12 and then `B` notifies a change from 12 to 20

#### Scenario: What callbacks see during a replace
- **WHEN** in that replacement `A`'s and `B`'s `FontSize` handlers record slot 0 and their own logical parent
- **THEN** `A`'s handler sees slot 0 still holding `A` and `A` with no parent, and `B`'s handler sees slot 0 holding `B` and `B`'s parent `Panel1`

#### Scenario: Walk error during replace
- **WHEN** `Panel1` has the inheritable `FontSize` 20, slot 0 of its collection holds `A`, `A`'s change handler for `FontSize` fails, and slot 0 is replaced with `B`, which has no parent
- **THEN** `replace` returns the handler's error, slot 0 still holds `A`, `A` has no logical parent, `B` has no logical parent, and `B` notifies nothing

#### Scenario: Remove during a walk
- **WHEN** `Panel1`'s collection holds `A` and `B`, and a change callback that runs during an inheritance walk over `Panel1`'s children removes `A` from that collection
- **THEN** the call fails with the walk-in-progress message, the collection holds `B`, and `A`'s logical parent is still `Panel1`, as in WPF, whose `RemoveInternal` removes the slot first

#### Scenario: Failed clear during a walk
- **WHEN** `Panel1`'s collection holds `A` and `B`, and a change callback that runs during an inheritance walk over `Panel1`'s children calls `clear` on that collection
- **THEN** the call fails at the first unlink with the message "Cannot modify the logical children for this node at this time because a tree walk is in progress.", the collection is empty, `A` and `B` keep `Panel1` as their logical parent, `Panel1`'s logical children still contain `A` and `B`, and neither notifies, as WPF's `ClearInternal` empties the slots before unlinking; the retained `logical_children` list is deliberate difference 9, since WPF's `Panel` enumerates its `Children`

#### Scenario: Walk error during clear
- **WHEN** `Panel1` has the inheritable `FontSize` 20, its collection holds `A` and `B`, `A`'s change handler for `FontSize` records `B`'s logical parent and fails, and the collection is cleared
- **THEN** `clear` returns the handler's error, the handler saw `B`'s parent `Panel1`, the collection is empty, `A` has no logical parent, `B`'s logical parent is still `Panel1` and `B` is in `Panel1`'s logical children, and `B` notifies nothing

#### Scenario: Clear walks one element at a time
- **WHEN** the inheritable `FontSize` has default 12, `Panel1` has `FontSize` 20, its collection holds `A` and `B`, both record each `FontSize` notification with their own and the other's logical parent, and the collection is cleared
- **THEN** `A` notifies 20 to 12 while `A` has no parent and `B`'s parent is `Panel1`, then `B` notifies 20 to 12 while neither has a parent

### Requirement: Logical content property

A logical content property SHALL make its element value a logical child of the object. When the
effective content changes, the value SHALL be committed, the old content unlinked if the object is
still its parent, incoming content with a logical parent always detached by clearing that link
only, so a source `ElementCollection` keeps its slot, and then linked. The option SHALL have no mode
that keeps the incoming element's old link, as WPF has none.

#### Scenario: Content replaced
- **WHEN** `Content` sets the logical content option, holds element `A`, and is set to element `B`
- **THEN** `A` has no logical parent and `B`'s logical parent is the object

#### Scenario: Content cleared
- **WHEN** `Content` holds element `A` and `clear_value(Content)` is called
- **THEN** `A` has no logical parent and the object has no logical children

#### Scenario: Content taken from a collection
- **WHEN** `B` is in `Panel2`'s `ElementCollection` and is set as `Content` with the default option
- **THEN** `B`'s logical parent is the object, `Panel2`'s logical children do not contain `B`, and `Panel2`'s collection still enumerates `B` in its slot, as WPF's `Panel.Children` keeps it

#### Scenario: Content taken from another content owner
- **WHEN** `B` is the `Content` of `C1` and is set as the `Content` of `C2`
- **THEN** `B`'s logical parent is `C2`, `C1`'s logical children do not contain `B`, and `C1`'s `Content` value is still `B`, as WPF leaves it

#### Scenario: Former owner unlinks only what it holds
- **WHEN** after that `C1`'s `Content` is set to `D`
- **THEN** `D`'s logical parent is `C1`, `B`'s logical parent is still `C2`, and `B` notifies nothing

### Requirement: Logical content transfer order

After the content is stored, three stages SHALL run in order, before change callbacks and
handlers: for old content, check the walk guard, then unlink and walk it if the object parents it;
check the incoming element's registry, then remove it from any logical parent, even the object, and
walk it; link and walk it. Each stage SHALL make its own checks; nothing SHALL be checked before the
value is stored. A stage error SHALL skip the later stages and keep the value and completed stages.

#### Scenario: Stages in order
- **WHEN** the inheritable `FontSize` has default 12, `C` has `FontSize` 30 and `Content` `A`, `B` is in `Panel2`'s collection and `Panel2` has `FontSize` 20, handlers on `A`, `B` and `C`'s `Content` record events with the parents of `A` and `B`, and `Content` is set to `B`
- **THEN** `A` notifies 30 to 12 with no parent, `B` notifies 20 to 12 with no parent, `B` notifies 12 to 30 with parent `C`, and only then does the `Content` handler run

#### Scenario: Coercion selects the linked element
- **WHEN** `Content`'s coercion callback replaces `B` with `D`, both children of `Panel2`, and `Content` of `C` is set to `B`
- **THEN** `get_value(Content)` is `D`, `read_local_value(Content)` is `B`, `D`'s logical parent is `C`, and `B`'s parent is still `Panel2`

#### Scenario: Guarded source parent
- **WHEN** a `FontSize` change callback that runs during an inheritance walk over `Panel2`'s children sets `Content` of `C`, which holds nothing, to `B`, a child of `Panel2`
- **THEN** the set fails with the message "Cannot modify the logical children for this node at this time because a tree walk is in progress.", `Content` of `C` is `B`, and `B`'s parent is still `Panel2`

#### Scenario: Guarded destination
- **WHEN** a `FontSize` change callback that runs during an inheritance walk over `C`'s children sets `Content` of `C` from `A` to `B`, which has no parent
- **THEN** the set fails with the same message in the first stage, `Content` of `C` is `B`, `A`'s parent is still `C`, and `B` has no parent

#### Scenario: Guarded receiver without its old content
- **WHEN** `C1` has a logical child `E` and `Content` `A`, `A` has since become the `Content` of `C2`, and `E`'s `FontSize` change callback, running during an inheritance walk over `C1`'s children, sets `C1`'s `Content` to `D`, which has no parent
- **THEN** the set fails in the first stage with the walk-in-progress message, although `C1` no longer parents `A`, `Content` of `C1` is `D`, `A`'s parent is still `C2`, and `D` has no parent

#### Scenario: Guarded receiver without content
- **WHEN** `C1` has a logical child `E` and no content, `B` is a child of `Panel2`, and `E`'s `FontSize` change callback, running during an inheritance walk over `C1`'s children, sets `C1`'s `Content` to `B`
- **THEN** the set fails in the link stage with the walk-in-progress message, `Content` of `C1` is `B`, and `B` has no logical parent, because the detach stage has run

#### Scenario: Content set again during the transfer
- **WHEN** `C` has `FontSize` 30 and `Content` `A`, `A`'s `FontSize` handler sets `C`'s `Content` to `D`, and `Content` is set to `B`, where `B` and `D` have no parent
- **THEN** `Content` of `C` is `D`, and `C` is the logical parent of `D` and of `B`, because the outer transfer goes on with its stages, as in WPF

#### Scenario: Incoming element already linked to the receiver
- **WHEN** the inheritable `FontSize` has default 12, `C` has `FontSize` 30 and no content, `B` was linked to `C` with `add_logical_child`, `B`'s handler records each `FontSize` change with `B`'s parent, and `Content` of `C` is set to `B`
- **THEN** `B` notifies 30 to 12 with no parent, then 12 to 30 with parent `C`, and `C`'s logical children contain `B` once

#### Scenario: Content that is its own receiver
- **WHEN** `C`, which has no parent and no content, has its `Content` set to `C`
- **THEN** the set fails in the link stage with the message "Element cannot be its own parent.", `Content` holds `C`, and `C` has no logical parent

### Requirement: Route parent

`route_parent` SHALL return an element's logical parent, or nothing at the root. Routes that combine
visual and logical ancestry are out of scope.

#### Scenario: Route parent is the logical parent
- **WHEN** `A` is a logical child of `Panel1`
- **THEN** the route parent of `A` is `Panel1` and the route parent of `Panel1`, which has no parent, is nothing
