# Hearth gamepad input (bevy_input)

## ADDED Requirements

### Requirement: HFD-147 Gamepad button and axis identifiers

The Hearth gamepad model shall define the standard gamepad buttons, the standard axes and an other variant carrying a raw code for each, list all standard buttons and axes, and wrap a button or axis as a gamepad input.

#### Scenario: Acceptance

- **GIVEN** the button and axis lists
- **WHEN** GamepadButton all and GamepadAxis all are read
- **THEN** the lists have 19 buttons and 6 axes in Bevy order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the C and Z buttons
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-147 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:581`, `crates/bevy_input/src/gamepad.rs:633`, `crates/bevy_input/src/gamepad.rs:675`, `crates/bevy_input/src/gamepad.rs:698`, `crates/bevy_input/src/gamepad.rs:718`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-148 Gamepad connection lifecycle

When a gamepad connection or disconnection event arrives, the Hearth gamepad system shall insert the gamepad state with name, vendor and product id on the gamepad entity for a connection, remove the gamepad state but keep the entity and its settings for a disconnection, and reuse the same entity for a reconnection, including both events in one frame.

#### Scenario: Acceptance

- **GIVEN** a gamepad entity that connects, disconnects and reconnects
- **WHEN** the connection system runs after each event
- **THEN** the gamepad state exists, is removed, and exists again on the same entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns the entity on disconnection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-148 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:160`, `crates/bevy_input/src/gamepad.rs:169`, `crates/bevy_input/src/gamepad.rs:177`, `crates/bevy_input/src/gamepad.rs:182`, `crates/bevy_input/src/gamepad.rs:1511`, `crates/bevy_input/src/gamepad.rs:1567`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-149 Gamepad event processing

When raw gamepad button or axis events arrive, the Hearth gamepad system shall filter each through the gamepad settings, update the gamepad state with the scaled value, and emit processed button changed, button state changed and axis changed events only for changes the settings accept.

#### Scenario: Acceptance

- **GIVEN** a gamepad with default settings and a raw left stick x of 0.5
- **WHEN** the event processing system runs
- **THEN** the gamepad reports left stick x 0.5 and one axis changed event is emitted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits an axis changed event for a change below the threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-149 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:47`, `crates/bevy_input/src/gamepad.rs:74`, `crates/bevy_input/src/gamepad.rs:95`, `crates/bevy_input/src/gamepad.rs:106`, `crates/bevy_input/src/gamepad.rs:127`, `crates/bevy_input/src/gamepad.rs:138`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-150 Gamepad state queries

The Hearth gamepad state shall report vendor and product ids, clamped and unclamped axis values, left and right stick and dpad vectors, pressed, just pressed and just released queries with any and all forms and iterators, and the digital and analog stores.

#### Scenario: Acceptance

- **GIVEN** a gamepad with dpad up pressed and left stick (0.5, -0.5)
- **WHEN** left_stick, dpad and pressed for dpad up are read
- **THEN** the results are (0.5, -0.5), (0, 1) and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the dpad y axis inverted
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-150 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:376`, `crates/bevy_input/src/gamepad.rs:392`, `crates/bevy_input/src/gamepad.rs:399`, `crates/bevy_input/src/gamepad.rs:406`, `crates/bevy_input/src/gamepad.rs:413`, `crates/bevy_input/src/gamepad.rs:418`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-151 Button press thresholds

The Hearth button settings shall default to press 0.75 and release 0.65, report a value pressed at or above the press threshold and released at or below the release threshold, and return the matching error for a release threshold above the press threshold or a threshold outside 0 to 1.

#### Scenario: Acceptance

- **GIVEN** default button settings and the pair press 0.5, release 0.6
- **WHEN** is_pressed(0.75), is_released(0.65) and ButtonSettings new(0.5, 0.6) are evaluated
- **THEN** the results are true, true and the release threshold error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a release threshold above the press threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-151 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:324`, `crates/bevy_input/src/gamepad.rs:828`, `crates/bevy_input/src/gamepad.rs:859`, `crates/bevy_input/src/gamepad.rs:889`, `crates/bevy_input/src/gamepad.rs:896`, `crates/bevy_input/src/gamepad.rs:901`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-152 Axis dead and live zones

The Hearth axis settings shall default to live zone minus 1 to 1, dead zone minus 0.05 to 0.05 and threshold 0.01, map dead zone values to 0 and values beyond the live zone to plus or minus 1, rescale the rest linearly, ignore changes smaller than the threshold, and return the matching error for bounds out of order or outside minus 1 to 1 or a threshold outside 0 to 2.

#### Scenario: Acceptance

- **GIVEN** default axis settings
- **WHEN** raw values 0.03, 1.2 and 0.525 are filtered
- **THEN** the results are 0, 1 and 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes dead zone values through unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-152 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:288`, `crates/bevy_input/src/gamepad.rs:992`, `crates/bevy_input/src/gamepad.rs:1039`, `crates/bevy_input/src/gamepad.rs:1090`, `crates/bevy_input/src/gamepad.rs:1101`, `crates/bevy_input/src/gamepad.rs:1122`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-153 Button axis settings and per gamepad overrides

The Hearth gamepad settings shall default the button axis settings to high 0.95, low 0.05 and threshold 0.01, clamp analog button values to 0 at or below low and 1 at or above high, and return the per button and per axis override or the default settings.

#### Scenario: Acceptance

- **GIVEN** default button axis settings
- **WHEN** raw values 0.02, 0.97 and 0.5 are filtered
- **THEN** the results are 0, 1 and 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps at 0.9 instead of 0.95
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-153 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:744`, `crates/bevy_input/src/gamepad.rs:772`, `crates/bevy_input/src/gamepad.rs:790`, `crates/bevy_input/src/gamepad.rs:808`, `crates/bevy_input/src/gamepad.rs:1420`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-154 Rumble requests

The Hearth gamepad rumble model shall define intensity with strong and weak motor strengths from 0 to 1 and MAX, WEAK MAX and STRONG MAX constants, and requests to add a rumble for a duration with an intensity or stop all rumbles for a gamepad entity.

#### Scenario: Acceptance

- **GIVEN** the intensity weak_motor(0.5)
- **WHEN** it is read
- **THEN** weak is 0.5 and strong is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the strong motor in weak_motor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-154 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:1696`, `crates/bevy_input/src/gamepad.rs:1715`, `crates/bevy_input/src/gamepad.rs:1721`, `crates/bevy_input/src/gamepad.rs:1727`, `crates/bevy_input/src/gamepad.rs:1735`, `crates/bevy_input/src/gamepad.rs:1745`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
