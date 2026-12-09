# Hearth UI layout (taffy conversion, layout surface, geometry, clipping, ghost hierarchy)

## ADDED Requirements

### Requirement: HUI-161 Val units convert to physical lengths

When a UI node style is converted for layout, the Hearth UI layout shall convert Px, Em and Rem values to the value times the scale factor times one, the em size or the rem size, convert Vw, Vh, VMin and VMax values to that percent of the physical target width, height, shorter side or longer side, convert Percent values to fractions of one, and convert Auto padding and gap values to a zero length.

#### Scenario: Acceptance

- **GIVEN** a layout context with scale factor 2, physical size 800 by 600, em size 10 and rem size 20
- **WHEN** Px 1, Vw 1, Vh 1, VMin 2, VMax 2, Em 2, Rem 3, Percent 1 and Auto are converted to length-percentage values
- **THEN** the results are lengths 2, 8, 6, 12, 16, 40, 120, the fraction 0.01 and length 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the scale factor for Px values
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-161 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/convert.rs:13`, `crates/bevy_ui/src/layout/convert.rs:36`, `crates/bevy_ui/src/layout/convert.rs:77`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-162 Node style maps onto taffy style

When a UI node is converted for layout, the Hearth UI layout shall copy display, box sizing, overflow, position, direction, flex, alignment, inset, margin, padding, border, size, min and max size, aspect ratio, gap and grid fields into the taffy style, scale the scrollbar width by the scale factor, and set item-is-table to false and text align to auto.

#### Scenario: Acceptance

- **GIVEN** a node with flex grow 1, flex shrink 0, scrollbar width 7, grid row span 3 and grid column start line 4 span 1, converted with scale factor 1
- **WHEN** the node is converted to a taffy style
- **THEN** the style has flex grow 1, flex shrink 0, scrollbar width 7, grid row span 3 and grid column start line 4 with end span 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops grid placement fields
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-162 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/convert.rs:93`, `crates/bevy_ui/src/layout/convert.rs:103`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-163 Layout context default values

The Hearth UI layout shall define the default layout context as scale factor 1, physical size 0 by 0 and em and rem sizes of 20 pixels, and in test builds a test layout context equal to the default with physical size 1000 by 1000.

#### Scenario: Acceptance

- **GIVEN** no inputs
- **WHEN** the default layout context and the test layout context are read
- **THEN** the default has scale 1, size 0 by 0, em 20 and rem 20, and the test context has size 1000 by 1000 with the other fields equal to the default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a default rem size other than 20
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-163 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:40`, `crates/bevy_ui/src/layout/mod.rs:65`, `crates/bevy_ui/src/layout/mod.rs:71`, `crates/bevy_text/src/text.rs:868`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-164 Borders snap to whole physical pixels

When a border value converts to a positive physical length, the Hearth UI layout shall floor that length to a whole number of physical pixels with a lower bound of one pixel.

#### Scenario: Acceptance

- **GIVEN** a node with left border Px 0.3, right border Px 2.7 and zero top border at scale factor 1
- **WHEN** the node is converted to a taffy style
- **THEN** the left border is length 1, the right border is length 2 and the top border is length 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes a 0.3 pixel border through unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-164 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/convert.rs:63`, `crates/bevy_ui/src/layout/convert.rs:127`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-165 Layout surface tracks one node per entity

When a UI node entity is inserted, updated or removed in the layout surface, the Hearth UI layout shall keep exactly one taffy node for each present entity, add one implicit viewport node for a root, and hold no taffy node or viewport node for a removed entity.

#### Scenario: Acceptance

- **GIVEN** an empty layout surface and entity E with a default node
- **WHEN** E is upserted twice, given a viewport node, upserted again and then removed
- **THEN** the taffy node count reads 0, then 1, 1, 2, 2, and E is absent from the entity map after removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a second taffy node on repeated upsert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-165 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/ui_surface.rs:116`, `crates/bevy_ui/src/layout/ui_surface.rs:290`, `crates/bevy_ui/src/layout/ui_surface.rs:99`, `crates/bevy_ui/src/layout/mod.rs:204`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-166 Layout surface query results

The Hearth UI layout shall answer layout surface queries with the taffy child count, the total node count including viewport nodes, the root count, the mapped entity count, node membership, root membership, the layout node, the style and the parent node of an entity, and with a no-associated-taffy-node error for an entity without a node.

#### Scenario: Acceptance

- **GIVEN** a layout surface holding root R with one child C and a viewport node for R
- **WHEN** the queries are run for R, C and an unmapped entity U
- **THEN** child count of R is 1, total count is 3, root count is 1, R is a root, C is not a root, the parent of C is the node of R, and child count of U returns the no-associated-taffy-node error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports viewport nodes as mapped entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-166 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/ui_surface.rs:347`, `crates/bevy_ui/src/layout/ui_surface.rs:355`, `crates/bevy_ui/src/layout/ui_surface.rs:360`, `crates/bevy_ui/src/layout/ui_surface.rs:365`, `crates/bevy_ui/src/layout/ui_surface.rs:370`, `crates/bevy_ui/src/layout/ui_surface.rs:375`, `crates/bevy_ui/src/layout/ui_surface.rs:380`, `crates/bevy_ui/src/layout/ui_surface.rs:385`, `crates/bevy_ui/src/layout/ui_surface.rs:396`, `crates/bevy_ui/src/layout/ui_surface.rs:402`, `crates/bevy_ui/src/layout/ui_surface.rs:30`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-167 Children sync mirrors UI children

When the UI children of a node that has a taffy node change, that node is newly added, or one of its UI children gains a node or gains or loses the fixed node marker, the Hearth UI layout shall set the taffy children of that node to the taffy nodes of its non-fixed UI children in order, skipping children without a taffy node, and remove the viewport nodes of children that were roots.

#### Scenario: Acceptance

- **GIVEN** root P with a 50 by 30 child C
- **WHEN** C loses its Node component and the layout runs
- **THEN** P has zero taffy children and the computed size of P is 0 by 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the stale child attached to the parent
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-167 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:224`, `crates/bevy_ui/src/layout/mod.rs:233`, `crates/bevy_ui/src/layout/ui_surface.rs:158`, `crates/bevy_ui/src/layout/ui_surface.rs:290`, `crates/bevy_ui/src/layout/mod.rs:204`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-168 Each root lays out in its own viewport

When layout is computed for a UI root, the Hearth UI layout shall wrap the root in an implicit grid viewport node sized 100 percent by 100 percent with start alignment, and compute it with the physical target size of the root camera as the definite available space.

#### Scenario: Acceptance

- **GIVEN** a camera with a 1000 by 100 physical target and three root nodes of 150, 100 and 50 pixels, plus a root with 100 percent width and height
- **WHEN** the layout runs
- **THEN** the percent root measures 1000 by 100 and the three pixel roots all overlap at the top left

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lays roots out as siblings in one flex row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-168 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/ui_surface.rs:192`, `crates/bevy_ui/src/layout/ui_surface.rs:226`, `crates/bevy_ui/src/layout/mod.rs:215`, `crates/bevy_ui/src/layout/mod.rs:272`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-169 Fixed nodes lay out as roots

While a UI node has the fixed node marker, the Hearth UI layout shall lay it out as its own root with its own viewport node, exclude it from the taffy children of its parent, and compose its transform from the identity transform.

#### Scenario: Acceptance

- **GIVEN** root P with fixed child F
- **WHEN** the layout runs
- **THEN** F has its own viewport node as taffy parent, P has zero taffy children and the transform of F ignores the UI transform of P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that attaches the fixed node under its parent
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-169 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:107`, `crates/bevy_ui/src/layout/mod.rs:239`, `crates/bevy_ui/src/layout/mod.rs:244`, `crates/bevy_ui/src/layout/mod.rs:334`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-170 Ghost nodes are skipped in the UI tree

Where the ghost nodes feature is enabled, the Hearth UI layout shall list the UI children of a node depth first in child order with ghost nodes replaced by their own UI children, report the nearest non-ghost ancestor as the UI parent, and list as UI roots the parentless nodes and the node children of parentless ghost nodes.

#### Scenario: Acceptance

- **GIVEN** node n1 with children ghost n2, ghost n3, node n4 and ghost n6, where n2 holds n5, n6 holds ghost n7, a non-UI entity and ghost n9, n7 holds n8 and n9 holds n10
- **WHEN** the UI children of n1 are listed
- **THEN** the list is n5, n4, n8, n10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns ghost entities as UI children
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-170 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:44`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:89`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:102`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:109`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:126`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:134`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:181`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-171 UI tree without ghost nodes

Where the ghost nodes feature is disabled, the Hearth UI layout shall list the direct children of a node as its UI children, report the direct parent as its UI parent, report a child change only from the children of that node, and list parentless nodes as UI roots.

#### Scenario: Acceptance

- **GIVEN** node P with children A and B and no ghost nodes
- **WHEN** the UI children and UI parent of A are queried
- **THEN** the children of P are A then B and the UI parent of A is P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the first child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-171 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:40`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:142`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:154`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:159`, `crates/bevy_ui/src/experimental/ghost_hierarchy.rs:164`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-172 Ghost changes relink taffy children

Where the ghost nodes feature is enabled, when a ghost node is added, removed or loses its children, the Hearth UI layout shall recompute the taffy children of its nearest non-ghost ancestor so that taffy parents match the ghost-free UI hierarchy.

#### Scenario: Acceptance

- **GIVEN** root R, a plain entity M with child node C, and M a child of R
- **WHEN** M gains the ghost node marker and the layout runs
- **THEN** R has taffy children equal to C and the taffy parent of C is R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves C detached from R
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-172 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:180`, `crates/bevy_ui/src/layout/mod.rs:184`, `crates/bevy_ui/src/layout/mod.rs:230`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-173 Content size measures leaf nodes

When a UI node is laid out as a taffy leaf, the Hearth UI layout shall size its content box from the result of its content size measure, or 0 by 0 for a node with no measure or a cleared measure, and add its padding and border.

#### Scenario: Acceptance

- **GIVEN** a start-aligned node with a fixed content size 50 by 25, border 2, 6, 4, 8 and padding 3, 5, 7, 11 for left, right, top, bottom
- **WHEN** the layout runs
- **THEN** the layout size is 66 by 55, the padding box is 58 by 43 and the content box is 50 by 25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits padding and border from a measured node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-173 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/ui_surface.rs:249`, `crates/bevy_ui/src/layout/ui_surface.rs:281`, `crates/bevy_ui/src/layout/mod.rs:163`, `crates/bevy_ui/src/measurement.rs:127`, `crates/bevy_ui/src/measurement.rs:149`, `crates/bevy_ui/src/measurement.rs:154`, `crates/bevy_ui/src/measurement.rs:159`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-174 Measure axis resolution clamps sizes

When a measure resolves an axis, the Hearth UI layout shall take the known size, or else the preferred size or the min size clamped to the min and max sizes, as the effective size.

#### Scenario: Acceptance

- **GIVEN** measure arguments with no known width, style width 100 pixels and max width 80 pixels
- **WHEN** the width is resolved
- **THEN** the preferred width is 100, the max is 80 and the effective width is 80

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the preferred size without the max clamp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-174 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/measurement.rs:21`, `crates/bevy_ui/src/measurement.rs:40`, `crates/bevy_ui/src/measurement.rs:51`, `crates/bevy_ui/src/measurement.rs:73`, `crates/bevy_ui/src/measurement.rs:84`, `crates/bevy_ui/src/measurement.rs:97`, `crates/bevy_ui/src/measurement.rs:106`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-175 Layout values are pixel rounded

The Hearth UI layout shall store taffy rounded sizes and positions in the computed node of each node whose own layout config enables rounding or that has no layout config and inherits rounding from its parent, with rounding on for a root without a layout config, store unrounded values otherwise, and record the unrounded size in both cases.

#### Scenario: Acceptance

- **GIVEN** a node 10.5 by 10.5 pixels with layout config rounding disabled
- **WHEN** the layout runs, the config is removed and the layout runs, then the config is inserted and the layout runs
- **THEN** the computed size reads 10.5, then 11, then 10.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the unrounded size with rounding enabled
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-175 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:338`, `crates/bevy_ui/src/layout/ui_surface.rs:309`, `crates/bevy_ui/src/layout/mod.rs:2529`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-176 Node geometry is written back

When the layout is computed, the Hearth UI layout shall write each node size, unrounded size, inverse scale factor, content size, border, padding, scrollbar size, em size and rem size to its computed node and set its global transform to the parent transform times its UI transform translated to the node center relative to the parent center less the parent scroll position on axes the node does not ignore.

#### Scenario: Acceptance

- **GIVEN** a root node of 100 by 100 pixels at scale factor 1 with an absolutely positioned 20 by 20 child at left 10 and top 10
- **WHEN** the layout runs
- **THEN** the root global translation is 50, 50, the child global translation is 20, 20 and the child size is 20 by 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that translates each node to its center relative to the parent top left corner
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-176 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:357`, `crates/bevy_ui/src/layout/mod.rs:365`, `crates/bevy_ui/src/layout/mod.rs:400`, `crates/bevy_ui/src/layout/mod.rs:408`, `crates/bevy_ui/src/layout/mod.rs:272`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-177 Scroll offsets clamp and shift children

When a node has a scroll position, the Hearth UI layout shall scale it to physical pixels on axes whose overflow is scroll and use zero on other axes, clamp it between zero and the scrollable extent of the padding box, floor it, store it in the computed node and shift the children by it on axes not ignored by the child.

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 node with 10 pixel borders, horizontal scroll, a 200 pixel wide child and scroll position 1000, 0
- **WHEN** the layout runs
- **THEN** the computed scroll position is 120, 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps against the border box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-177 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:476`, `crates/bevy_ui/src/layout/mod.rs:480`, `crates/bevy_ui/src/layout/mod.rs:493`, `crates/bevy_ui/src/layout/mod.rs:498`, `crates/bevy_ui/src/layout/mod.rs:352`, `crates/bevy_ui/src/layout/mod.rs:2387`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-178 Outline and corner radius resolve per node

When the layout is computed, the Hearth UI layout shall resolve the border radius of each node, resolve an outline width clamped to zero or more and zero for display none, clamp the outline offset to no less than minus half the shorter side, and set both outline values to zero for a node without an outline.

#### Scenario: Acceptance

- **GIVEN** a node with an outline of width 10 pixels and offset 5 pixels
- **WHEN** the layout runs, the outline is removed and the layout runs, then an outline of width 20 and offset 10 is inserted and the layout runs
- **THEN** the outline width and offset read 10 and 5, then 0 and 0, then 20 and 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old outline width after the outline is removed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-178 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:416`, `crates/bevy_ui/src/layout/mod.rs:427`, `crates/bevy_ui/src/layout/mod.rs:461`, `crates/bevy_ui/src/layout/mod.rs:465`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-179 Em and rem sizes drive font relative units

When the text font or render target of a node with a text font changes, or the rem size changes, the Hearth UI layout shall set the em size of that node to its font size resolved in pixels and relayout the nodes whose em size, rem size or target changed with the new em and rem sizes.

#### Scenario: Acceptance

- **GIVEN** a root node 3 rem by 2 rem with UI scale 5 and the default rem size 20
- **WHEN** the layout runs, the rem size is set to 100 and the layout runs again
- **THEN** the computed size is 300 by 200 and then 1500 by 1000

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale rem size after a rem size change
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-179 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/mod.rs:81`, `crates/bevy_ui/src/layout/mod.rs:91`, `crates/bevy_ui/src/layout/mod.rs:145`, `crates/bevy_ui/src/layout/mod.rs:154`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-180 Clip rectangles propagate to descendants

When clipping is updated, the Hearth UI layout shall give each descendant of a node with non-visible overflow the inherited clip plus the resolved clip rectangle of that node, or a fully clipped value for a node whose transform is not invertible, give a display none node and all its descendants a fully clipped value, discard the inherited clip at nodes with the override clip or fixed node marker, and remove the clip component from nodes with no inherited clip.

#### Scenario: Acceptance

- **GIVEN** root R with clipped overflow, child C and grandchild G
- **WHEN** clipping runs, C gains the fixed node marker and clipping runs, then the marker is removed and clipping runs
- **THEN** G has one clip rectangle, then no clip component, then one clip rectangle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the parent clip on descendants of a fixed node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-180 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/clipping.rs:13`, `crates/bevy_ui/src/layout/clipping.rs:64`, `crates/bevy_ui/src/layout/clipping.rs:69`, `crates/bevy_ui/src/layout/clipping.rs:74`, `crates/bevy_ui/src/layout/clipping.rs:90`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-181 Roots propagate target camera and scale

When UI target cameras are propagated, the Hearth UI layout shall give each UI root and its descendants the root target camera or else the default UI camera, a scale factor equal to the camera target scaling factor, defaulting to 1, times the UI scale and the camera physical viewport size, defaulting to 0 by 0, use scale 1 with size 0 by 0 for a root without a camera, and remove the root propagation markers from entities that have a UI parent.

#### Scenario: Acceptance

- **GIVEN** a camera with target scale factor 10 and physical viewport size 1000 by 500, a UI scale of 2, and a UI root with a great grandchild node
- **WHEN** the propagation runs
- **THEN** the root and the great grandchild both have that camera as computed target camera and render target info scale 20 with size 1000 by 500

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the UI scale in the scale factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-181 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/update.rs:19`, `crates/bevy_ui/src/update.rs:37`, `crates/bevy_ui/src/update.rs:46`, `crates/bevy_ui/src/update.rs:57`, `crates/bevy_ui/src/lib.rs:173`, `crates/bevy_ui/src/lib.rs:180`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-182 UI plugin resources and system sets

When the UI plugin is added, the Hearth UI layout shall initialise the layout surface, a UI scale of 1 and an empty UI stack, run the focus system in the focus set of the pre update schedule after input, weakly chain the camera update, prepare, propagate, content, layout and post layout sets in the post update schedule with prepare after animation, and run the stack system in the stack set and clipping in the post layout set of the post update schedule.

#### Scenario: Acceptance

- **GIVEN** an app with the UI plugin
- **WHEN** the app runs one update
- **THEN** the UI scale reads 1, the layout surface exists and the prepare set ran ahead of the layout set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs layout ahead of the content set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-182 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/lib.rs:150`, `crates/bevy_ui/src/lib.rs:167`, `crates/bevy_ui/src/lib.rs:185`, `crates/bevy_ui/src/lib.rs:198`, `crates/bevy_ui/src/lib.rs:204`, `crates/bevy_ui/src/lib.rs:205`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-183 Layout tree debug print

When the layout tree print is requested, the Hearth UI layout shall log one info message per root entity with one line per taffy node from its viewport node down, giving the display kind NONE for display none, else LEAF for a node without children, else FLEX, GRID, BLOCK or FLOWROOT, then the x, y, width and height, the entity and a measured flag for nodes with a measure.

#### Scenario: Acceptance

- **GIVEN** a laid out root with one leaf child that has a fixed content size
- **WHEN** the layout tree print runs
- **THEN** the log has a GRID line for the viewport, a line for the root and a LEAF line for the child ending in measured

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the measured flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-183 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/layout/debug.rs:11`, `crates/bevy_ui/src/layout/debug.rs:49`, `crates/bevy_ui/src/layout/debug.rs:63`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
