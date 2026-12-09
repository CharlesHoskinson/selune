# Hearth mouse and touch to pointer input conversion (bevy_picking input)

## ADDED Requirements

### Requirement: HUI-411 Mouse window events become pointer input

When the mouse input system reads cursor moved, mouse button or mouse wheel window events, the Hearth pointer input shall write mouse pointer input messages with a move delta equal to the new position minus the previous cursor position, map left, right and middle buttons to primary, secondary and middle, drop other buttons, and place button and wheel messages at the last cursor position.

#### Scenario: Acceptance

- **GIVEN** a primary window and a previous cursor position of 0, 0
- **WHEN** cursor moved to 5, 7, the back button is pressed, the left button is pressed and the wheel scrolls y 1 line
- **THEN** three messages are written in order: move with delta 5, 7 at 5, 7, press primary at 5, 7, and scroll line unit y 1 at 5, 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a pointer input for the back button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-411 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/input.rs:121`, `crates/bevy_picking/src/input.rs:147`, `crates/bevy_picking/src/input.rs:163`, `crates/bevy_picking/src/input.rs:175`.

Bridge ops: `canvas_add_pointer_listener`, `canvas_get_rect`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-412 Touch window events become pointer input

When the touch input system reads a touch window event, the Hearth pointer input shall spawn a touch pointer at the touch location and write press primary for a started touch, write a move with the delta from the cached touch for a moved touch that has a cached entry and differs from it in any field, write release primary for an ended touch and cancel for a canceled touch, and cache started and moved touches while removing ended and canceled ones from the cache.

#### Scenario: Acceptance

- **GIVEN** a primary window
- **WHEN** touch 4 starts at 10, 10, moves to 13, 14, repeats that identical moved event, and ends at 13, 14
- **THEN** the messages are press primary for Touch 4, one move with delta 3, 4, and release primary, and one entity with Touch 4 was spawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes a move message for an identical repeated touch event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-412 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/input.rs:204`, `crates/bevy_picking/src/input.rs:227`, `crates/bevy_picking/src/input.rs:239`, `crates/bevy_picking/src/input.rs:255`, `crates/bevy_picking/src/input.rs:263`.

Bridge ops: `canvas_add_pointer_listener`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-413 Ended touch pointers are despawned

While touch input is enabled in the pointer input settings, the Hearth pointer input shall despawn in the Last schedule every pointer entity whose touch number equals the id of a touch input message with phase ended or canceled, at most once per entity per run.

#### Scenario: Acceptance

- **GIVEN** a pointer entity with Touch 2 and a mouse pointer entity
- **WHEN** a touch input for touch 2 with phase ended is read
- **THEN** the Touch 2 entity is despawned and the mouse pointer entity remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves ended touch pointers alive
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-413 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/input.rs:108`, `crates/bevy_picking/src/input.rs:280`, `crates/bevy_picking/src/input.rs:287`, `crates/bevy_picking/src/input.rs:296`.

Bridge ops: `canvas_add_pointer_listener`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-414 Pointer input plugin defaults

When the pointer input plugin is added, the Hearth pointer input shall initialise touch and mouse input enabled to true only in an app that has no pointer input settings resource yet, spawn one mouse pointer at startup, run the mouse then touch systems in the First schedule input set, and skip each of those systems for a frame in which its enabled flag is false.

#### Scenario: Acceptance

- **GIVEN** an app with the pointer input plugin
- **WHEN** the app runs one update and the settings are read
- **THEN** mouse and touch enabled read true and exactly one entity holds the mouse identifier

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns no mouse pointer at startup
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-414 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/input.rs:58`, `crates/bevy_picking/src/input.rs:75`, `crates/bevy_picking/src/input.rs:96`, `crates/bevy_picking/src/input.rs:116`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
