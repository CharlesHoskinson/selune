# Hearth button and axis input (bevy_input)

## ADDED Requirements

### Requirement: HFD-134 Button press and release states

When a button is pressed or released, the Hearth button input shall update the pressed set, add a newly pressed button to the just pressed set, and add a released button that was pressed to the just released set.

#### Scenario: Acceptance

- **GIVEN** an empty button input
- **WHEN** A is pressed twice and B is pressed and released
- **THEN** A is pressed and just pressed once, and B is not pressed and is just released

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks a held button just pressed on every press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-134 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:125`, `crates/bevy_input/src/button_input.rs:149`, `crates/bevy_input/src/button_input.rs:157`, `crates/bevy_input/src/button_input.rs:172`, `crates/bevy_input/src/button_input.rs:188`, `crates/bevy_input/src/button_input.rs:207`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-135 Button set queries

The Hearth button input shall answer any and all pressed, any and all just pressed, and any and all just released for a set of buttons, and iterate the pressed, just pressed and just released buttons.

#### Scenario: Acceptance

- **GIVEN** a button input with A and B pressed this frame
- **WHEN** all_pressed of A and B, any_pressed of C and D and get_just_pressed are evaluated
- **THEN** the results are true, false and the set A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns true from all_pressed when one button is pressed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-135 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:162`, `crates/bevy_input/src/button_input.rs:167`, `crates/bevy_input/src/button_input.rs:193`, `crates/bevy_input/src/button_input.rs:212`, `crates/bevy_input/src/button_input.rs:217`, `crates/bevy_input/src/button_input.rs:222`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-136 Button clearing and reset

The Hearth button input shall clear the just pressed or just released state of one button, reset one or all buttons to unpressed with no just state, release all pressed buttons, and clear every just state at the start of each frame while keeping pressed buttons.

#### Scenario: Acceptance

- **GIVEN** a button input with A pressed this frame
- **WHEN** clear is called
- **THEN** A is still pressed and is no longer just pressed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that releases A in clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-136 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/button_input.rs:180`, `crates/bevy_input/src/button_input.rs:200`, `crates/bevy_input/src/button_input.rs:229`, `crates/bevy_input/src/button_input.rs:234`, `crates/bevy_input/src/button_input.rs:243`, `crates/bevy_input/src/button_input.rs:252`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-137 Analog axis store

The Hearth analog axis store shall set an axis value clamped to the range minus 1 to 1, return the clamped value from get and the raw value from get_unclamped, remove an axis, and iterate the stored axes and their values.

#### Scenario: Acceptance

- **GIVEN** an empty axis store
- **WHEN** the value 1.5 is set for axis X and read
- **THEN** get returns 1.0 and get_unclamped returns 1.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the value unclamped for get
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-137 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/axis.rs:17`, `crates/bevy_input/src/axis.rs:38`, `crates/bevy_input/src/axis.rs:41`, `crates/bevy_input/src/axis.rs:48`, `crates/bevy_input/src/axis.rs:55`, `crates/bevy_input/src/axis.rs:69`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-138 Input run conditions

The Hearth input run conditions shall report whether a given button is pressed, just pressed or just released, and provide a toggle condition that starts at a given state and flips in each frame the button is just pressed.

#### Scenario: Acceptance

- **GIVEN** the toggle condition starting at false for key M
- **WHEN** M is just pressed in frames 1 and 3
- **THEN** the condition is true in frames 1 and 2 and false from frame 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that flips the toggle on every frame the key is held
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-138 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/common_conditions.rs:51`, `crates/bevy_input/src/common_conditions.rs:66`, `crates/bevy_input/src/common_conditions.rs:88`, `crates/bevy_input/src/common_conditions.rs:96`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-139 Input plugin wiring

The Hearth input plugin shall register the keyboard, mouse, touch, gesture and gamepad messages and resources, and run the input systems in the input systems set in PreUpdate so that input state is current before Update, with the button state enum reporting pressed for the pressed state.

#### Scenario: Acceptance

- **GIVEN** an app with the input plugin
- **WHEN** a key press message is sent and one update runs
- **THEN** a system in Update sees the key as just pressed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the keyboard system after Update
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-139 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/lib.rs:102`, `crates/bevy_input/src/lib.rs:106`, `crates/bevy_input/src/lib.rs:181`, `crates/bevy_input/src/lib.rs:190`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
