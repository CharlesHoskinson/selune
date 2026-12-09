# Hearth button and axis input (bevy_input)

## ADDED Requirements

### Requirement: HFD-134 Button press and release states

When a button is pressed or released, the Hearth button input shall add a press of a button not already pressed to both the pressed and just pressed sets, ignore a press of an already pressed button, move a release of a pressed button from the pressed set to the just released set, ignore a release of a button that is not pressed, and report pressed, just pressed and just released per button.

#### Scenario: Acceptance

- **GIVEN** an empty button input
- **WHEN** A is pressed twice, B is pressed and then released, and C is released without being pressed
- **THEN** A is pressed and just pressed, B is just pressed and just released but not pressed, and C is neither pressed nor just released

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds a released button to the just released set even when it was not pressed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-134 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:125`, `crates/bevy_input/src/button_input.rs:149`, `crates/bevy_input/src/button_input.rs:157`, `crates/bevy_input/src/button_input.rs:172`, `crates/bevy_input/src/button_input.rs:188`, `crates/bevy_input/src/button_input.rs:207`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-135 Button set queries

The Hearth button input shall answer any pressed, all pressed, any just pressed, all just pressed, any just released and all just released for a sequence of buttons, with any false and all true for an empty sequence, and iterate the pressed, just pressed and just released buttons in unspecified order.

#### Scenario: Acceptance

- **GIVEN** a button input with A and B pressed this frame
- **WHEN** all_pressed of A and B, any_pressed of C and D, all_pressed of an empty sequence and get_just_pressed are evaluated
- **THEN** the results are true, false, true and the set A and B in any order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns true from all_pressed when only one of the buttons is pressed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-135 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:162`, `crates/bevy_input/src/button_input.rs:167`, `crates/bevy_input/src/button_input.rs:193`, `crates/bevy_input/src/button_input.rs:212`, `crates/bevy_input/src/button_input.rs:217`, `crates/bevy_input/src/button_input.rs:222`, `crates/bevy_input/src/button_input.rs:258`, `crates/bevy_input/src/button_input.rs:265`, `crates/bevy_input/src/button_input.rs:272`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-136 Button clearing and reset

The Hearth button input shall clear the just pressed or just released state of one button and return whether it was set, reset one button or all buttons to unpressed with no just state, release all pressed buttons by moving them into the just released set, and clear every just pressed and just released state while keeping pressed buttons, which the device input systems do at the start of each run.

#### Scenario: Acceptance

- **GIVEN** a button input with A pressed this frame and B pressed in an earlier frame
- **WHEN** clear is called, then release_all is called
- **THEN** after clear A and B are still pressed and A is no longer just pressed, and after release_all neither is pressed and both are just released

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that releases A in clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-136 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:180`, `crates/bevy_input/src/button_input.rs:200`, `crates/bevy_input/src/button_input.rs:229`, `crates/bevy_input/src/button_input.rs:234`, `crates/bevy_input/src/button_input.rs:243`, `crates/bevy_input/src/button_input.rs:252`, `crates/bevy_input/src/keyboard.rs:177`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-137 Analog axis store

The Hearth analog axis store shall store the raw value given to set and return the previous value of that axis or none, return the value clamped to the range minus 1 to 1 from get, with a stored NaN returned as NaN, and the raw value from get_unclamped, remove an axis returning its stored value, and iterate the stored axes and their raw values, returning none for an axis that was never set.

#### Scenario: Acceptance

- **GIVEN** an empty axis store
- **WHEN** the value 1.5 is set for axis X, X is read, and then 0.5 is set for X
- **THEN** get returns 1.0, get_unclamped returns 1.5, and the second set returns the previous value 1.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps the value in set so that get_unclamped returns 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-137 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/axis.rs:38`, `crates/bevy_input/src/axis.rs:41`, `crates/bevy_input/src/axis.rs:48`, `crates/bevy_input/src/axis.rs:55`, `crates/bevy_input/src/axis.rs:69`, `crates/bevy_input/src/axis.rs:74`, `crates/bevy_input/src/axis.rs:79`, `crates/bevy_input/src/axis.rs:84`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-138 Input run conditions

The Hearth input run conditions shall report whether a given button is pressed, just pressed or just released, and provide a toggle condition that starts at a given state and flips its state on each evaluation in which the button is just pressed.

#### Scenario: Acceptance

- **GIVEN** the toggle condition starting at false for key M, evaluated once per frame
- **WHEN** M is just pressed in frames 1 and 3 and held in frame 2
- **THEN** the condition is true in frames 1 and 2 and false from frame 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that flips the toggle on every frame the key is held
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-138 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/common_conditions.rs:51`, `crates/bevy_input/src/common_conditions.rs:66`, `crates/bevy_input/src/common_conditions.rs:88`, `crates/bevy_input/src/common_conditions.rs:96`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-139 Input plugin wiring

Where a device feature is enabled, the Hearth input plugin shall register the keyboard, mouse, gesture, gamepad and touch messages and resources of that feature and add their update systems to PreUpdate in the input systems set, with the gamepad event processing system after the gamepad connection system, and report the button state enum as pressed only for its pressed state.

#### Scenario: Acceptance

- **GIVEN** an app with the input plugin and the keyboard feature
- **WHEN** a key press message is sent and one update runs
- **THEN** a system in Update sees the key as just pressed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the keyboard system after Update
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-139 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/lib.rs:102`, `crates/bevy_input/src/lib.rs:106`, `crates/bevy_input/src/lib.rs:111`, `crates/bevy_input/src/lib.rs:190`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
