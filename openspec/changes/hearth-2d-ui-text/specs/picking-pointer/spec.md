# Hearth picking pointers, pointer input, plugins, settings and system set order (bevy_picking pointer, lib)

## ADDED Requirements

### Requirement: HUI-404 Pointer identifier kinds and defaults

The Hearth picking pointer shall default a pointer identifier to the mouse, classify each identifier as exactly one of mouse, touch or custom, return the touch number only for touch identifiers, and add a pointer location, a press state and an interaction record to every entity that receives a pointer identifier.

#### Scenario: Acceptance

- **GIVEN** pointer identifiers Mouse, Touch 7 and a custom identifier
- **WHEN** the classifiers and the touch number getter run, and an entity is spawned with Touch 7 alone
- **THEN** Mouse reports is_mouse true only, Touch 7 reports is_touch true and touch number 7, the custom identifier reports is_custom true and no touch number, and the spawned entity holds an empty pointer location, an all-false press state and an empty interaction record

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a touch number for the mouse identifier
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-404 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/pointer.rs:28`, `crates/bevy_picking/src/pointer.rs:33`, `crates/bevy_picking/src/pointer.rs:59`, `crates/bevy_picking/src/pointer.rs:71`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-405 Pointer map tracks pointer entities

When a pointer identifier is inserted on or removed from an entity, the Hearth picking pointer shall set the pointer map entry of that identifier to that entity on insertion, replacing any earlier entity, and delete the pointer map entry of that identifier on removal regardless of which entity the entry names.

#### Scenario: Acceptance

- **GIVEN** an app with the picking plugin
- **WHEN** an entity E is spawned with Touch 3, the map is read, E is despawned and the map is read again
- **THEN** the first lookup of Touch 3 returns E and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps a map entry after the pointer entity is despawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-405 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/pointer.rs:43`, `crates/bevy_picking/src/pointer.rs:52`, `crates/bevy_picking/src/pointer.rs:112`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-406 Press state follows pointer input

When the pointer input receiver reads a pointer input message, the Hearth picking pointer shall update only the entities whose identifier matches the message by setting the matching button flag to true for a press, clearing it for a release, storing the message location as the pointer location for a move, and leaving the press state and location unchanged for scroll and cancel messages.

#### Scenario: Acceptance

- **GIVEN** mouse pointer entity M and touch pointer entity T with all buttons released
- **WHEN** one press of the secondary button for the mouse, then one move of the mouse to 10, 20 are received
- **THEN** M reports secondary pressed true, any pressed true and location 10, 20, T reports any pressed false, and the button iteration order is primary, secondary, middle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies a press message to every pointer entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-406 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/pointer.rs:326`, `crates/bevy_picking/src/pointer.rs:332`, `crates/bevy_picking/src/pointer.rs:345`, `crates/bevy_picking/src/pointer.rs:358`, `crates/bevy_picking/src/pointer.rs:365`, `crates/bevy_picking/src/pointer.rs:147`, `crates/bevy_picking/src/pointer.rs:176`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-407 Pointer input button queries

The Hearth picking pointer shall report button just pressed for a pointer input message only for a press action of that button, and button just released only for a release action of that button.

#### Scenario: Acceptance

- **GIVEN** a pointer input message with action press primary
- **WHEN** button just pressed and button just released are queried for primary and secondary
- **THEN** only button just pressed for primary returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports a release action as just pressed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-407 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/pointer.rs:254`, `crates/bevy_picking/src/pointer.rs:297`, `crates/bevy_picking/src/pointer.rs:307`, `crates/bevy_picking/src/pointer.rs:317`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-408 Location viewport containment

The Hearth picking pointer shall report a location as inside a camera viewport only for a location whose render target equals the camera render target normalised against the single primary window and whose position lies in the camera logical viewport rectangle with its edges included, reporting false in a world without exactly one primary window and for a camera without a logical viewport.

#### Scenario: Acceptance

- **GIVEN** a camera rendering to the primary window with logical viewport 0, 0 to 800, 600
- **WHEN** locations on the primary window at 400, 300 and 900, 300, and a location on another window at 400, 300, are tested
- **THEN** only the first location reports true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a location on a different render target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-408 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/pointer.rs:228`, `crates/bevy_picking/src/pointer.rs:234`, `crates/bevy_picking/src/pointer.rs:245`, `crates/bevy_math/src/rects/rect.rs:249`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-409 Picking settings defaults and gates

The Hearth picking settings shall default enabled, input enabled, hover enabled and window picking enabled to true and the multi-click interval to 500 milliseconds, and make each run condition return true exactly for settings in which both the global enabled flag and its own flag are true.

#### Scenario: Acceptance

- **GIVEN** default picking settings
- **WHEN** enabled is set to false
- **THEN** input, hover and window picking run conditions all return false, and with enabled true they return true; the interval reads 500 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs input processing while the global enabled flag is false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-409 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/lib.rs:317`, `crates/bevy_picking/src/lib.rs:332`, `crates/bevy_picking/src/lib.rs:338`, `crates/bevy_picking/src/lib.rs:343`, `crates/bevy_picking/src/lib.rs:348`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-410 Picking plugins and system set order

When the picking plugins are added, the Hearth picking plugin shall run the PreUpdate sets in the order process input, backend, hover, post hover, last, run the First sets input then post input after the time and message update systems, and register the picking resources and messages.

#### Scenario: Acceptance

- **GIVEN** an app with the default picking plugins
- **WHEN** one system is placed in each PreUpdate picking set and the app updates
- **THEN** the systems run in the order process input, backend, hover, post hover, last, and the plugin group holds pointer input, picking and interaction plugins in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the hover set before the backend set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-410 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/lib.rs:259`, `crates/bevy_picking/src/lib.rs:289`, `crates/bevy_picking/src/lib.rs:369`, `crates/bevy_picking/src/lib.rs:394`, `crates/bevy_picking/src/lib.rs:401`, `crates/bevy_picking/src/lib.rs:419`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
