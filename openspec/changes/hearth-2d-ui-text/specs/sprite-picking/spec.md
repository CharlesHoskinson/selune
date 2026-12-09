# Hearth sprite picking backend (bevy_sprite)

## ADDED Requirements

### Requirement: HUI-010 Sprite picking settings defaults

Where sprite picking is enabled, the Hearth sprite picking backend shall default to no camera marker requirement and an alpha threshold mode with cutoff 0.1.

#### Scenario: Acceptance

- **GIVEN** an app with the sprite picking plugin
- **WHEN** the settings resource is read
- **THEN** require markers is false and picking mode is alpha threshold 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the picking mode to bounding box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-010 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/picking_backend.rs:41`, `crates/bevy_sprite/src/picking_backend.rs:53`, `crates/bevy_sprite/src/picking_backend.rs:67`, `crates/bevy_sprite/src/picking_backend.rs:71`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-011 Sprite picking hit order and blocking

When a pointer ray from an active orthographic camera is tested, the Hearth sprite picking backend shall test visible sprites from highest to lowest z, report a hit only for pixels with alpha strictly above the cutoff or for sprites with no loaded image, and stop after the first hit on a sprite that blocks lower entities.

#### Scenario: Acceptance

- **GIVEN** two overlapping pickable sprites at z 1 and z 2 with opaque pixels, both blocking lower entities
- **WHEN** the pointer is over both
- **THEN** exactly one hit is reported, for the z 2 sprite

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports hits for sprites behind a blocking sprite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-011 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/picking_backend.rs:36`, `crates/bevy_sprite/src/picking_backend.rs:78`, `crates/bevy_sprite/src/picking_backend.rs:128`, `crates/bevy_sprite/src/picking_backend.rs:142`, `crates/bevy_sprite/src/picking_backend.rs:244`, `crates/bevy_sprite/src/picking_backend.rs:265`, `crates/bevy_sprite/src/picking_backend.rs:271`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
