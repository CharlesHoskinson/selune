# Hearth UI stack order, interaction focus and directional navigation

## ADDED Requirements

### Requirement: HUI-198 Stack orders nodes by Z index

When the UI stack is rebuilt, the Hearth UI stack shall take the UI roots and the nodes with a global Z index as stack roots, order them by global Z index, then local Z index, then unchanged before new or changed, then previous order, walk each stack root depth first through its children without a global Z index sorted stably by Z index, record one partition per stack root, and set each computed stack index to its stack position.

#### Scenario: Acceptance

- **GIVEN** roots 0 with global Z 2, 1 with Z 1, 2 with no Z and 3 with global Z minus 2, where 1 has children 1-0, 1-1, 1-2 with global Z minus 1 and 1-3, 1-0 has children 1-0-0, 1-0-1 and 1-0-2 with Z minus 1, and 1-2 has child 1-2-1 with global Z minus 3
- **WHEN** the stack system runs
- **THEN** the order begins 1-2-1, 3, 1-2 and ends 1, 1-0, 1-0-2, 1-0-0, 1-0-1, 1-1, 1-3, 0, and the last partition holds only 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sorts roots by entity id
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-198 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/stack.rs:52`, `crates/bevy_ui/src/stack.rs:79`, `crates/bevy_ui/src/stack.rs:94`, `crates/bevy_ui/src/stack.rs:115`, `crates/bevy_ui/src/stack.rs:130`, `crates/bevy_ui/src/stack.rs:159`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-199 Stack root order stays stable

When stack roots with equal Z indices are rebuilt, the Hearth UI stack shall keep the previous relative order of unchanged roots and place a root whose global or local Z index was reinserted above the others.

#### Scenario: Acceptance

- **GIVEN** ten root nodes with global Z 0 stacked once
- **WHEN** the first root has global Z 0 reinserted and the stack runs
- **THEN** that root is last in the stack, and with no changes the stack order is identical to the previous frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reorders unchanged roots between frames
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-199 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/stack.rs:79`, `crates/bevy_ui/src/stack.rs:85`, `crates/bevy_ui/src/stack.rs:105`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-200 Interaction state follows pointer

When the focus system runs, the Hearth UI stack shall walk the hovered visible nodes of cameras that render to a window from top to bottom, set pressed on a left button or touch press and hovered on a none state, stop at the first node whose focus policy is block or absent, set the lower hovered nodes that are not pressed to none, reset pressed nodes to none on release, and set to none the hidden nodes and the unhovered nodes that are hovered or have no normalised cursor position.

#### Scenario: Acceptance

- **GIVEN** an upper node with focus policy pass over a lower node with no focus policy over a bottom node, all hovered and in state none
- **WHEN** the left button is pressed
- **THEN** the upper and lower nodes read pressed and the bottom node reads none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes the press through a blocking node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-200 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/focus.rs:167`, `crates/bevy_ui/src/focus.rs:191`, `crates/bevy_ui/src/focus.rs:206`, `crates/bevy_ui/src/focus.rs:265`, `crates/bevy_ui/src/focus.rs:310`, `crates/bevy_ui/src/focus.rs:325`, `crates/bevy_ui/src/focus.rs:343`, `crates/bevy_ui/src/focus.rs:349`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-201 Relative cursor position per node

When the focus system runs, the Hearth UI stack shall set the relative cursor position of each visible node to the cursor position mapped by the inverse node transform and divided by the node size, with no position for a node with a zero axis, and mark the cursor as over only inside the rounded node area and its clip.

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 node centred at 50, 50 with no clip
- **WHEN** the cursor is at 75, 25
- **THEN** the normalised position is 0.25, minus 0.25 and cursor over is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports positions relative to the top left corner
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-201 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/focus.rs:275`, `crates/bevy_ui/src/focus.rs:289`, `crates/bevy_ui/src/ui_node.rs:211`, `crates/bevy_ui/src/ui_node.rs:237`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-202 Auto directional navigation fallback

When directional navigation is requested, the Hearth UI stack shall use the manual edge from the focused entity, or else move focus to the highest scoring candidate in that direction among visible non-empty auto navigation nodes on the camera of the focused entity, return a no-neighbor error for a direction with no candidate, and return a no-focus error with no focused entity.

#### Scenario: Acceptance

- **GIVEN** three auto navigation nodes A, B and C in a row on one camera with focus on A and no manual edges
- **WHEN** navigation east is requested
- **THEN** focus moves to B with cause navigated

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus to C, skipping the nearest node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-202 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/auto_directional_navigation.rs:107`, `crates/bevy_ui/src/auto_directional_navigation.rs:119`, `crates/bevy_ui/src/auto_directional_navigation.rs:153`, `crates/bevy_ui/src/auto_directional_navigation.rs:161`, `crates/bevy_ui/src/auto_directional_navigation.rs:204`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
