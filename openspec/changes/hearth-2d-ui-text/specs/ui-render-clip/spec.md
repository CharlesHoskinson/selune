# Hearth UI polygon clipping

## ADDED Requirements

### Requirement: HUI-228 Polygon clipping against clip rectangles

When a UI polygon is clipped, the Hearth UI clipper shall return an empty list for fewer than 3 input vertices, the input unchanged for no clip, an empty list for a fully clipped node, and otherwise the Sutherland-Hodgman intersection with the finite edges of every clip rectangle in that rectangle local space, counting points on an edge as inside, with attributes interpolated at new vertices and an empty list for a result below 3 vertices.

#### Scenario: Acceptance

- **GIVEN** the quad from -1,-1 to 1,1 and one clip rectangle from 0,-0.5 to 0.5,0.5 with identity transform
- **WHEN** the quad is clipped
- **THEN** 4 vertices remain with every x in 0 to 0.5 and every y in -0.5 to 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the second of two nested clip rectangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-228 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/clipping.rs:16`, `crates/bevy_ui_render/src/clipping.rs:22`, `crates/bevy_ui_render/src/clipping.rs:26`, `crates/bevy_ui_render/src/clipping.rs:36`, `crates/bevy_ui_render/src/clipping.rs:61`, `crates/bevy_ui_render/src/clipping.rs:141`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
