# Hearth host gamepad backend (bevy_gilrs)

## ADDED Requirements

### Requirement: HFD-155 Host gamepad backend events

When the host gamepad backend reports a connection, disconnection, button change or axis change, the Hearth gamepad backend shall map the host id to a gamepad entity spawned on first connection and reused later, emit a connection event at startup per connected pad, write each change as a raw gamepad event and as its specific event, mapping known buttons and axes to their variants, unknown ones to Other with the host code, and dpad axes that the host dpad filter left as axes to no event, and log a warning and skip a disconnection or change for a host id with no gamepad entity.

#### Scenario: Acceptance

- **GIVEN** a host gamepad with id 0 connected before startup and a south button value of 1
- **WHEN** the startup and event systems run
- **THEN** one connection event and one raw button changed event for South with value 1 are emitted on the same entity, and the button change is also written as one raw gamepad event

#### Scenario: Unknown and dpad inputs

- **GIVEN** a connected host gamepad that reports an unknown button with host code 300 and a dpad X axis change that the host dpad filter left as an axis
- **WHEN** the event system runs
- **THEN** one raw button changed event for Other 300 is emitted and no axis event is emitted

#### Scenario: Backend start failure

- **GIVEN** a host gamepad backend that fails to start
- **WHEN** the gamepad plugin is built
- **THEN** an error is logged and no gamepad backend resource or system is added

#### Scenario: Unmapped host id

- **GIVEN** a host backend that reports a button change for host id 7 that has no gamepad entity
- **WHEN** the event system runs
- **THEN** one warning is logged, no gamepad event is written and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps the South button to East
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-155 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/converter.rs:3`, `crates/bevy_gilrs/src/converter.rs:28`, `crates/bevy_gilrs/src/gilrs_system.rs:14`, `crates/bevy_gilrs/src/gilrs_system.rs:38`, `crates/bevy_gilrs/src/lib.rs:53`, `crates/bevy_gilrs/src/lib.rs:72`, `crates/bevy_gilrs/src/lib.rs:77`, `crates/bevy_gilrs/src/lib.rs:91`, `crates/bevy_gilrs/src/lib.rs:113`.

Deviation from Bevy v0.20.1: a disconnection, button or axis change for a host id with no entity is skipped with a warning, because Bevy calls expect on the id to entity mapping and terminates the process, citing crates/bevy_gilrs/src/gilrs_system.rs:88.

Bridge ops: none in ABI v3: navigator.getGamepads polling is a bridge gap (design.md); native uses a host extern.

### Requirement: HFD-156 Host gamepad state ownership

The Hearth gamepad backend shall reach the host gamepad context only through the accessor of its backend resource, which holds the context inside the resource on native and in one per-thread slot shared by every app on that thread and replaced by each later backend start on wasm-gc, so that a world holding the backend can still be moved out of its app and dropped.

#### Scenario: Acceptance

- **GIVEN** an app with the gamepad backend and one host pad connected
- **WHEN** the startup system runs and the world is then taken out of the app and dropped
- **THEN** the startup system reaches the host context through the accessor and sees the pad, and the drop completes without error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that makes the accessor create a fresh empty host context instead of reaching the stored one
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-156 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/lib.rs:42`, `crates/bevy_gilrs/src/lib.rs:46`, `crates/bevy_gilrs/src/lib.rs:53`, `crates/bevy_gilrs/src/lib.rs:98`, `crates/bevy_gilrs/src/lib.rs:124`.

Bridge ops: none in ABI v3: the host gamepad context depends on the same polling bridge gap as HFD-155 (design.md); native keeps it in a world resource, wasm-gc in a thread-local slot.

### Requirement: HFD-157 Rumble playback

When the rumble system runs in PostUpdate, the Hearth gamepad backend shall first drop effects whose real-time deadline has passed, then for each rumble request convert each motor strength from 0 to 1 to the host 0 to 65535 range by saturating truncation with NaN as 0, build a base effect only for each motor above 0, the strong one scheduled to play for the requested duration and the weak one with the default schedule, repeat the effect for the duration with a deadline of the current real time plus the duration, drop all running effects of the gamepad on a stop request, and log a warning for an unknown gamepad or another host error and a debug message for a pad without force feedback.

#### Scenario: Acceptance

- **GIVEN** the strengths 1.0, 0.0, 2.0, -0.1 and 0.5
- **WHEN** they are converted
- **THEN** the results are 65535, 0, 65535, 0 and 32767, and a strong only request builds one strong base effect

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that wraps 2.0 to a small value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-157 fails

Source: Bevy v0.20.1 `crates/bevy_gilrs/src/lib.rs:88`, `crates/bevy_gilrs/src/lib.rs:111`, `crates/bevy_gilrs/src/rumble.rs:47`, `crates/bevy_gilrs/src/rumble.rs:51`, `crates/bevy_gilrs/src/rumble.rs:82`, `crates/bevy_gilrs/src/rumble.rs:131`, `crates/bevy_gilrs/src/rumble.rs:141`, `crates/bevy_gilrs/src/rumble.rs:154`.

Known Bevy quirk: only the strong base effect sets its play_for schedule to the requested duration, the weak base effect keeps the default schedule, crates/bevy_gilrs/src/rumble.rs:71.

Bridge ops: none in ABI v3: Gamepad vibrationActuator is a bridge gap (design.md).
