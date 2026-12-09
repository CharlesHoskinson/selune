# Hearth UI computed node boxes, scrollbars, hit testing and clips

## ADDED Requirements

### Requirement: HUI-136 Computed node defaults and getters

The Hearth UI computed node shall default to zero size, content size, scrollbar size, scroll position, outline, border, padding and corner radii, an inverse scale factor of 1 and em and rem sizes of 20 px, and return its stored fields from its getters.

#### Scenario: Acceptance

- **GIVEN** a default computed node
- **WHEN** its size, inverse scale factor and em size are read
- **THEN** they are 0 0, 1 and 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the inverse scale factor to 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-136 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:36`, `crates/bevy_ui/src/ui_node.rs:376`, `crates/bevy_text/src/text.rs:868`, `crates/bevy_ui/src/ui_node.rs:78`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-137 Computed node emptiness

When the width or height of a computed node is 0 or less, the Hearth UI computed node shall report the node as empty.

#### Scenario: Acceptance

- **GIVEN** computed nodes of size 10 by 0, 0 by 10 and 10 by 10
- **WHEN** is_empty is called
- **THEN** it returns true, true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports empty only when both axes are 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-137 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:93`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-138 Outline size and radius

The Hearth UI computed node shall compute the outlined node size as the size plus twice the outline width plus offset on each axis, and each outline corner radius as the border radius plus outline width plus offset for corners with both radius axes above 0 and as 0 for other corners.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 with outline width 2, offset 3, top-left radius 10 10 and top-right radius 0 0
- **WHEN** the outlined size and outline radius are computed
- **THEN** the size is 110 by 60, the top-left radius is 15 15 and the top-right radius is 0 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds the outline to square corners
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-138 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:126`, `crates/bevy_ui/src/ui_node.rs:137`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-139 Inner corner radius clamp

The Hearth UI computed node shall compute each inner corner radius as the outer corner radius clamped per axis to half the size inside the border plus the border insets of that corner's own sides, left and top for top-left, right and top for top-right, right and bottom for bottom-right, and left and bottom for bottom-left.

Deviation from Bevy v0.20.1: Bevy clamps bottom-right with the left and bottom insets and bottom-left with the right and bottom insets, contradicting its doc that inner_radius returns the inner radius for each corner; Hearth uses each corner's own side insets, citing `crates/bevy_ui/src/ui_node.rs:180` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a node 100 by 100 with border left 10, top 10, right 30 and bottom 10, and corner radius 60 60 on every corner
- **WHEN** inner_radius is computed
- **THEN** top-left is 40 50, top-right is 60 50, bottom-right is 60 50 and bottom-left is 40 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy's swapped bottom insets, giving bottom-right 40 50 and bottom-left 60 50
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-139 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:171`, `crates/bevy_ui/src/ui_node.rs:175`, `crates/bevy_ui/src/ui_node.rs:178`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-140 Border padding and content boxes

The Hearth UI computed node shall return the border box as the node size centred at the origin, the padding box as the border box inset by the border, and the content box as the border box inset by border plus padding with the scrollbar size added to the max inset.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 60 with border min 5 3 and max 7 9, and a node 80 by 40 with padding min 4 2 and max 6 8
- **WHEN** the boxes are computed
- **THEN** the border box of the first is minus 50 minus 30 to 50 30, its padding box is minus 45 minus 27 to 43 21, and the content box of the second is minus 36 minus 18 to 34 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the scrollbar from the content inset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-140 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:195`, `crates/bevy_ui/src/ui_node.rs:281`, `crates/bevy_ui/src/ui_node.rs:288`, `crates/bevy_ui/src/ui_node.rs:298`, `crates/bevy_ui/src/ui_node.rs:3676`, `crates/bevy_ui/src/ui_node.rs:3688`, `crates/bevy_ui/src/ui_node.rs:3704`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-141 Scrollbar gutter and thumb

When a scrollbar is queried for a computed node, the Hearth UI computed node shall return None for a bar thickness of 0 or less, the horizontal bar using the scrollbar height and the vertical bar the width, and otherwise a gutter along the far edge inside the content inset with a thumb of gutter length squared over content length starting at the gutter start plus scroll position times gutter over content length, the thumb filling the gutter for content no longer than the gutter.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 100 with horizontal bar thickness 10, content 200 by 100 and scroll position 0
- **WHEN** the horizontal scrollbar is queried, then the scroll x is raised by 100
- **THEN** the gutter is minus 50 40 to 50 50, the thumb is minus 50 to 0 and then 0 to 50, and the vertical scrollbar is None

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that makes the thumb span the whole gutter for overflowing content
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-141 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:306`, `crates/bevy_ui/src/ui_node.rs:322`, `crates/bevy_ui/src/ui_node.rs:349`, `crates/bevy_ui/src/ui_node.rs:3578`, `crates/bevy_ui/src/ui_node.rs:3608`, `crates/bevy_ui/src/ui_node.rs:3642`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-142 Point containment with rounded corners

When a point is tested against a computed node with a global transform, the Hearth UI computed node shall map the point into node space, report false for a singular transform or a point outside the half-size rectangle, and report a point in a rounded corner region inside only within the corner ellipse.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 100 with every corner radius 20 20 and an identity transform
- **WHEN** points 0 0, 49 49, 45 0 and 60 0 are tested
- **THEN** the results are true, false, true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the corner radius
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-142 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:211`, `crates/bevy_ui/src/ui_node.rs:229`, `crates/bevy_ui/src/ui_node.rs:233`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-143 Point normalization

When a point is normalized against a computed node, the Hearth UI computed node shall return the node-space point divided by the node size, and None for a node with a non-positive axis or a singular transform.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 with an identity transform and a node 0 by 50
- **WHEN** point 25 25 is normalized against each
- **THEN** the first gives 0.25 0.5 and the second None

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that divides by the half size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-143 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:237`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-144 Clip rect from overflow settings

When a clip rect is resolved for a computed node, the Hearth UI computed node shall inflate the border box by the non-negative clip margin divided by the inverse scale factor, inset it by nothing, the border or the content inset for the border, padding or content visual box, and make it unbounded on each Visible overflow axis.

#### Scenario: Acceptance

- **GIVEN** a node of size 100 with border 3, padding 5 and clip margin 7 and overflow clip on both axes
- **WHEN** the clip rect is resolved for each visual box, and for a node with inverse scale factor 0.5 and margin 10
- **THEN** the border, padding and content results are the size-100 rect inflated by 7, 4 and minus 1, and the scaled result is inflated by 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the margin in physical pixels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-144 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:247`, `crates/bevy_ui/src/ui_node.rs:3724`, `crates/bevy_ui/src/ui_node.rs:3773`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-145 Calculated clip composition

When a rect with a transform is added to a calculated clip, the Hearth UI computed node shall append the rect with the inverse transform, or give FullyClipped for a fully clipped input or a singular transform, with the clip containing exactly the points inside every stored rect after its transform and no point for FullyClipped.

#### Scenario: Acceptance

- **GIVEN** an empty calculated clip and an identity transform
- **WHEN** rect minus 10 minus 10 to 10 10 is added and points 0 0 and 20 0 are tested, then a rect with a zero-scale transform is added
- **THEN** the points give true and false, and the second addition gives FullyClipped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the clip unchanged for a singular transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-145 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2757`, `crates/bevy_ui/src/ui_node.rs:2783`, `crates/bevy_ui/src/ui_node.rs:2790`, `crates/bevy_ui/src/ui_node.rs:2804`, `crates/bevy_ui/src/ui_node.rs:2819`, `crates/bevy_ui/src/ui_node.rs:2832`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
