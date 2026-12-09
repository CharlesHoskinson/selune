# Hearth picking backend hit data, ray map and window picking (bevy_picking backend, window)

## ADDED Requirements

### Requirement: HUI-415 Hit data equality and extra payload

The Hearth picking backend shall compare hit data by camera, depth, position and normal only, return the extra payload from a typed extra lookup only for the payload type it was built with, and share the extra payload with clones.

#### Scenario: Acceptance

- **GIVEN** hit data with depth 1, position 1, 2, 3, normal Y and extra triangle index 7, and a second hit data equal except extra triangle index 99
- **WHEN** typed lookups for the triangle type and another type run on the hit and its clone, and the two hits are compared
- **THEN** the triangle lookup returns index 7 on both the hit and its clone, the other type lookup returns none, and the two hits compare equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares the extra payload in hit data equality
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-415 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/backend.rs:78`, `crates/bevy_picking/src/backend.rs:158`, `crates/bevy_picking/src/backend.rs:170`, `crates/bevy_picking/src/backend.rs:181`, `crates/bevy_picking/src/backend.rs:195`, `crates/bevy_picking/src/backend.rs:214`, `crates/bevy_picking/src/backend.rs:362`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-416 Ray map rebuilt from active cameras

When the ray map repopulates, the Hearth picking backend shall clear the map and insert one world ray keyed by camera and pointer for each active camera and each pointer whose location lies inside that camera viewport and for which the camera viewport to world conversion succeeds.

#### Scenario: Acceptance

- **GIVEN** an active camera A, an inactive camera B, a mouse pointer inside both viewports and a touch pointer with no location
- **WHEN** the ray map repopulates
- **THEN** the map holds exactly one entry, keyed by A and the mouse

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps rays from the previous frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-416 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/backend.rs:300`, `crates/bevy_picking/src/backend.rs:306`, `crates/bevy_picking/src/backend.rs:309`, `crates/bevy_picking/src/backend.rs:313`, `crates/bevy_picking/src/backend.rs:337`, `crates/bevy_picking/src/backend.rs:341`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-417 Window picking backend hits

When window picking runs, the Hearth picking backend shall write, for each ray map entry whose pointer location targets a window, one pointer hits message holding the window entity with depth 0, position equal to the pointer position with z 0, no normal and order negative infinity.

#### Scenario: Acceptance

- **GIVEN** a ray map entry for camera C and the mouse, with the mouse located at 12, 34 on window W
- **WHEN** the window picking system runs
- **THEN** one pointer hits message for the mouse holds W with camera C, depth 0, position 12, 34, 0 and order negative infinity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives window hits an order above every camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-417 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/window.rs:28`, `crates/bevy_picking/src/window.rs:53`, `crates/bevy_picking/src/window.rs:57`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
