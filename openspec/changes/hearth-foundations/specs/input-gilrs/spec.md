# Hearth host gamepad backend (bevy_gilrs)

## ADDED Requirements

### Requirement: HFD-155 Host gamepad backend events

When the host gamepad backend reports a connection, a button change or an axis change, the Hearth gamepad backend shall create or look up the gamepad entity for the host id, emit the connection event at startup for already connected pads, and emit raw button and axis events, mapping host buttons and axes one to one and dpad axes to none.

#### Scenario: Acceptance

- **GIVEN** a host gamepad with id 0 connected before startup and a south button value of 1
- **WHEN** the startup and event systems run
- **THEN** one connection event and one raw button changed event for South with value 1 are emitted on the same entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps the South button to East
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-155 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/converter.rs:3`, `crates/bevy_gilrs/src/converter.rs:28`, `crates/bevy_gilrs/src/gilrs_system.rs:14`, `crates/bevy_gilrs/src/gilrs_system.rs:38`, `crates/bevy_gilrs/src/lib.rs:53`, `crates/bevy_gilrs/src/lib.rs:72`.

Bridge ops: none in ABI v3: navigator.getGamepads polling is a bridge gap (design.md); native uses a host extern.

### Requirement: HFD-156 Host gamepad state ownership

The Hearth gamepad backend shall keep the host gamepad context in one place owned by the app, reachable only from the main schedule thread, so that the world holds no non transferable host state.

#### Scenario: Acceptance

- **GIVEN** an app with the gamepad backend
- **WHEN** the world is inspected
- **THEN** no resource of the world holds the host context and the backend reaches it through its accessor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the host context as a world resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-156 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/lib.rs:42`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-157 Rumble playback

When a rumble request arrives, the Hearth gamepad backend shall convert motor strengths from 0 to 1 into the host 0 to 65535 range with clamping, play strong and weak motors as separate effects for the duration, stop all effects on a stop request, and log an error for an unknown gamepad.

#### Scenario: Acceptance

- **GIVEN** the strengths 1.0, 0.0, 2.0 and -0.1
- **WHEN** they are converted
- **THEN** the results are 65535, 0, 65535 and 0, and a strong only request plays one effect

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that wraps 2.0 to a small value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-157 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/lib.rs:88`.

Bridge ops: none in ABI v3: Gamepad vibrationActuator is a bridge gap (design.md).
