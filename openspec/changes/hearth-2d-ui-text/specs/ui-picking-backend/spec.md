# Hearth UI picking backend

## ADDED Requirements

### Requirement: HUI-203 UI picking reports hits per pointer

Where UI picking is enabled, the Hearth UI picking backend shall report for each pointer and camera the visible non-empty nodes under the pointer from top to bottom, using the text section entity under the pointer as the target of a text node, with depth starting at 0 and growing by 0.00001, stop at the first node without a pickable component or that blocks lower nodes, and use the camera order plus 0.5 as the hit order.

#### Scenario: Acceptance

- **GIVEN** two overlapping nodes under one pointer on a camera with order 0, the upper one without a pickable component
- **WHEN** the picking backend runs
- **THEN** one pointer hits message lists only the upper node at depth 0 with order 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the lower node through a blocking node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-203 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/picking_backend.rs:87`, `crates/bevy_ui/src/picking_backend.rs:102`, `crates/bevy_ui/src/picking_backend.rs:183`, `crates/bevy_ui/src/picking_backend.rs:209`, `crates/bevy_ui/src/picking_backend.rs:243`, `crates/bevy_ui/src/picking_backend.rs:265`, `crates/bevy_ui/src/picking_backend.rs:268`, `crates/bevy_ui/src/picking_backend.rs:278`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-204 UI picking marker filter

Where UI picking is enabled, the Hearth UI picking backend shall default require markers to false and, with require markers set to true, consider only cameras with the UI picking camera marker and entities with a pickable component.

#### Scenario: Acceptance

- **GIVEN** an app with the UI picking plugin, require markers set to true, an unmarked camera and a pickable node under a pointer
- **WHEN** the picking backend runs
- **THEN** no pointer hits message is written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that picks through unmarked cameras
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-204 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/picking_backend.rs:42`, `crates/bevy_ui/src/picking_backend.rs:47`, `crates/bevy_ui/src/picking_backend.rs:64`, `crates/bevy_ui/src/picking_backend.rs:76`, `crates/bevy_ui/src/picking_backend.rs:126`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-205 Viewport nodes forward pointer input

Where UI picking is enabled, the Hearth UI picking backend shall forward pointer inputs over a hovered or dragged viewport node whose camera renders to an image to its viewport pointer with the position mapped from the node rectangle to the logical camera viewport, lift the viewport pointer of viewport nodes not in use, and set the viewport camera to none for a camera entity without a camera component.

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 logical viewport node at the top left whose camera viewport is 200 by 200
- **WHEN** a pointer press at 50, 50 is hovered over the node
- **THEN** the viewport pointer receives a press at 100, 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that forwards the unscaled position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-205 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/viewport.rs:69`, `crates/bevy_ui/src/widget/viewport.rs:118`, `crates/bevy_ui/src/widget/viewport.rs:125`, `crates/bevy_ui/src/widget/viewport.rs:147`, `crates/bevy_ui/src/lib.rs:192`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
