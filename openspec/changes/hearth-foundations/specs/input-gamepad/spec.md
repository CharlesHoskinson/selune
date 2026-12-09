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

When a gamepad connection event is processed, the Hearth gamepad system shall insert the name and a gamepad state with vendor and product ids on the event entity, adding default settings to an entity without settings, remove only the gamepad state on disconnection so that the entity and its settings survive a reconnection, apply the events in order, and log a warning and skip an event for an entity that no longer exists.

#### Scenario: Acceptance

- **GIVEN** a connected gamepad entity whose default button settings are changed to press 0.7 and release 0.2
- **WHEN** it disconnects, the connection system runs, it reconnects on the same entity and the connection system runs again
- **THEN** the gamepad state is absent with the settings kept after the disconnection, and after the reconnection the gamepad state exists on the same entity with the settings still press 0.7 and release 0.2

#### Scenario: Same frame connection and disconnection

- **GIVEN** a new gamepad entity with a connection event and a disconnection event queued in the same frame
- **WHEN** the connection system runs once
- **THEN** no entity has a gamepad state and the entity still has its gamepad settings

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns the entity on disconnection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-148 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:160`, `crates/bevy_input/src/gamepad.rs:169`, `crates/bevy_input/src/gamepad.rs:177`, `crates/bevy_input/src/gamepad.rs:182`, `crates/bevy_input/src/gamepad.rs:375`, `crates/bevy_input/src/gamepad.rs:1511`, `crates/bevy_input/src/gamepad.rs:1523`, `crates/bevy_input/src/gamepad.rs:1545`, `crates/bevy_input/src/gamepad.rs:1567`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-149 Gamepad event processing

When raw gamepad events are processed, the Hearth gamepad system shall first clear just pressed and just released state, forward connection events, skip axis and button values for entities without a gamepad state, filter the others with the matching settings by comparing the settings-clamped new value with the stored value read through the clamping get, store the raw value and emit changed events carrying the rescaled value for accepted changes alone, and emit a button state changed event for each pressed state transition, testing release before press.

#### Scenario: Acceptance

- **GIVEN** a connected gamepad with default settings and all standard inputs at 0
- **WHEN** raw left stick y 0.5 and then raw left stick y 0.505 arrive in one frame and the event processing system runs
- **THEN** the gamepad reports left stick y 0.5 (the raw value), and exactly one axis changed event is emitted with value (0.5 - 0.05) / 0.95, which is 0.47368419 in f32

#### Scenario: Button hysteresis

- **GIVEN** a connected gamepad with default settings (press 0.75, release 0.65, button axis threshold 0.01)
- **WHEN** raw DPadDown values 0.75, 0.65, 0.65 - 0.0101, 0.65 - 0.015 and 0.65 - 0.0202 arrive in one frame and the event processing system runs
- **THEN** 2 button state changed events (pressed, then released) and 4 button changed events are emitted

#### Scenario: Clamped new value against stored value

- **GIVEN** a connected gamepad with default settings and all standard inputs at 0
- **WHEN** raw left stick y 0.5, 0.04 and 0.04 arrive in one frame and the event processing system runs
- **THEN** three axis changed events are emitted with values 0.47368419, 0 and 0, and the gamepad reports left stick y 0.04

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits an axis changed event for a change below the threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-149 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:47`, `crates/bevy_input/src/gamepad.rs:74`, `crates/bevy_input/src/gamepad.rs:95`, `crates/bevy_input/src/gamepad.rs:127`, `crates/bevy_input/src/gamepad.rs:199`, `crates/bevy_input/src/gamepad.rs:231`, `crates/bevy_input/src/gamepad.rs:266`, `crates/bevy_input/src/gamepad.rs:1589`, `crates/bevy_input/src/gamepad.rs:1598`, `crates/bevy_input/src/gamepad.rs:1617`, `crates/bevy_input/src/gamepad.rs:1623`, `crates/bevy_input/src/gamepad.rs:1647`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-150 Gamepad state queries

The Hearth gamepad state shall start with every standard input at 0, report the optional vendor and product ids, return clamped or unclamped analog values, build the stick vectors from the stick axes and the dpad vector as right minus left and up minus down analog values, answer pressed, just pressed and just released queries in single, any and all forms with iterators, and expose the digital and analog stores.

#### Scenario: Acceptance

- **GIVEN** a default gamepad with analog DPadUp 1, analog left stick (0.5, -0.5), analog right stick x 1.5 and DPadUp pressed in the digital store
- **WHEN** left_stick, dpad, get and get_unclamped for right stick x, and pressed for DPadUp are read
- **THEN** the results are (0.5, -0.5), (0, 1), 1, 1.5 and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the dpad y axis inverted
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-150 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:376`, `crates/bevy_input/src/gamepad.rs:392`, `crates/bevy_input/src/gamepad.rs:406`, `crates/bevy_input/src/gamepad.rs:413`, `crates/bevy_input/src/gamepad.rs:418`, `crates/bevy_input/src/gamepad.rs:434`, `crates/bevy_input/src/gamepad.rs:444`, `crates/bevy_input/src/gamepad.rs:461`, `crates/bevy_input/src/gamepad.rs:478`, `crates/bevy_input/src/gamepad.rs:501`, `crates/bevy_input/src/gamepad.rs:520`, `crates/bevy_input/src/gamepad.rs:525`, `crates/bevy_input/src/gamepad.rs:545`, `crates/bevy_input/src/axis.rs:55`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-151 Button press thresholds

The Hearth button settings shall default to press 0.75 and release 0.65, treat values at or above press as pressed and at or below release as released, validate a new pair in the order release in 0 to 1, press in 0 to 1, release not above press, and make the try setters reject a press value outside release to 1 or a release value outside 0 to press with the out of range error for a value outside the closed range 0 to 1 and the ordering error otherwise, the set forms keeping the old threshold and returning the current one.

#### Scenario: Acceptance

- **GIVEN** default button settings
- **WHEN** is_pressed(0.75), is_pressed(0.7), is_released(0.65), ButtonSettings new(0.5, 0.6), ButtonSettings new(1.1, 0.0) and set_release_threshold(0.8) are evaluated
- **THEN** the results are true, false, true, the release threshold greater than press threshold error, the press threshold out of range error, and 0.65 with the release threshold unchanged

#### Scenario: Release setter at 1

- **GIVEN** default button settings
- **WHEN** try_set_release_threshold(1.0) is called
- **THEN** the result is the release threshold greater than press threshold error for release 1.0 and press 0.75, and the release threshold stays 0.65

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a release threshold above the press threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-151 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:324`, `crates/bevy_input/src/gamepad.rs:833`, `crates/bevy_input/src/gamepad.rs:859`, `crates/bevy_input/src/gamepad.rs:889`, `crates/bevy_input/src/gamepad.rs:896`, `crates/bevy_input/src/gamepad.rs:912`, `crates/bevy_input/src/gamepad.rs:932`, `crates/bevy_input/src/gamepad.rs:949`, `crates/bevy_input/src/gamepad.rs:969`, `crates/bevy_input/src/gamepad.rs:326`, `crates/bevy_input/src/gamepad.rs:953`.

Deviation from Bevy v0.20.1: the release setter tests the out of range case on the closed range 0 to 1 like new, so a release of 1.0 above the press threshold gives the ordering error, because Bevy tests the half-open range and reports 1.0 as out of range although its error text gives the valid range as 0.0 to 1.0 inclusive, citing crates/bevy_input/src/gamepad.rs:953.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-152 Axis dead and live zones

The Hearth axis settings shall default to live zone minus 1 to 1, dead zone minus 0.05 to 0.05 and threshold 0.01, map the closed dead zone to 0, also for a live zone bound equal to its dead zone bound, and values at or beyond a live zone bound to plus or minus 1, rescale other values linearly between the dead and live zone bounds, reject a NaN raw value as no change, accept a first value or a change of the clamped new value of at least the threshold from the previous value, and reject lower bounds outside minus 1 to 0, upper bounds outside 0 to 1, crossed bounds or a threshold outside 0 to 2.

#### Scenario: Acceptance

- **GIVEN** AxisSettings new(-0.95, -0.05, 0.05, 0.95, 0.01) and no previous value
- **WHEN** raw values 0.43, 0.04, 0.96 and -0.84 are filtered
- **THEN** the rescaled results are 0.42222223, 0, 1 and -0.87777776

#### Scenario: Threshold against the previous raw value

- **GIVEN** the same settings
- **WHEN** raw 0.05 with previous 0.0 and raw 0.06 with previous 0.0 are filtered
- **THEN** the first change is rejected and the second is accepted as 0.0111111095

#### Scenario: Out of range setters

- **GIVEN** default axis settings
- **WHEN** try_set_livezone_lowerbound(-2.0) is called and clamp(0.5) is evaluated
- **THEN** the result is the live zone lower bound out of range error for -2.0, the bound is unchanged, and clamp returns 0.5 unscaled

#### Scenario: Degenerate zones and NaN

- **GIVEN** AxisSettings new(0.0, 0.0, 0.05, 1.0, 0.01), which is valid, and no previous value
- **WHEN** raw 0.02 and raw NaN are filtered
- **THEN** raw 0.02 gives 0 and raw NaN gives no change

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes dead zone values through unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-152 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:288`, `crates/bevy_input/src/gamepad.rs:1005`, `crates/bevy_input/src/gamepad.rs:1039`, `crates/bevy_input/src/gamepad.rs:1101`, `crates/bevy_input/src/gamepad.rs:1177`, `crates/bevy_input/src/gamepad.rs:1251`, `crates/bevy_input/src/gamepad.rs:1270`, `crates/bevy_input/src/gamepad.rs:1284`, `crates/bevy_input/src/gamepad.rs:1295`, `crates/bevy_input/src/gamepad.rs:1311`, `crates/bevy_input/src/gamepad.rs:1337`, `crates/bevy_input/src/gamepad.rs:981`.

Deviation from Bevy v0.20.1: a dead zone value always maps to 0 and a NaN raw value is rejected, because Bevy remaps the clamped 0 over a zero-width range to 0/0 = NaN when the lower live and dead bounds are both 0 or the upper ones are both 0, contradicting its doc that dead zone values round to 0.0 (gamepad.rs:981), and a NaN with no previous value reaches unreachable!() and terminates the process, citing crates/bevy_input/src/gamepad.rs:1331.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-153 Button axis settings and per gamepad overrides

The Hearth gamepad settings shall return the per input override or else the default settings, with button axis settings defaulting to high 0.95, low 0.05 and threshold 0.01, mapping values at or below low to 0 and at or above high to 1, rescaling values between them linearly onto 0 to 1, and accepting a first value or a change of the clamped new value of at least the threshold from the previous value.

#### Scenario: Acceptance

- **GIVEN** default button axis settings and no previous value
- **WHEN** raw values 0.43, 0.9499, 0.95 and 0.05 are filtered, and raw 0.43 is filtered with previous 0.44
- **THEN** the results are 0.42222223, 0.9998889, 1 and 0, and the change from 0.44 is rejected

#### Scenario: Per button override

- **GIVEN** gamepad settings with a button axis override for South only
- **WHEN** get_button_axis_settings is read for South and for East
- **THEN** South returns the override and East returns the default button axis settings

#### Scenario: Clamped low value against previous

- **GIVEN** default button axis settings
- **WHEN** raw 0.04 is filtered with previous 0.0
- **THEN** the change is rejected because the clamped value 0 equals the previous value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps at 0.9 instead of 0.95
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-153 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:744`, `crates/bevy_input/src/gamepad.rs:772`, `crates/bevy_input/src/gamepad.rs:790`, `crates/bevy_input/src/gamepad.rs:808`, `crates/bevy_input/src/gamepad.rs:1420`, `crates/bevy_input/src/gamepad.rs:1429`, `crates/bevy_input/src/gamepad.rs:1446`, `crates/bevy_input/src/gamepad.rs:1459`, `crates/bevy_input/src/gamepad.rs:1470`, `crates/bevy_input/src/gamepad.rs:1491`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-154 Rumble requests

The Hearth gamepad rumble model shall define an intensity with strong and weak motor strengths, the constants MAX with both at 1, WEAK MAX with weak 1 and strong 0 and STRONG MAX with strong 1 and weak 0, single motor constructors that store the given strength without clamping and set the other motor to 0, and requests that either add a rumble with a duration and an intensity or stop all rumbles for a gamepad entity, each reporting its gamepad entity.

#### Scenario: Acceptance

- **GIVEN** the intensities weak_motor(0.5) and strong_motor(1.5) and a stop request for gamepad entity e
- **WHEN** they are read and the request gamepad is queried
- **THEN** weak_motor(0.5) has weak 0.5 and strong 0, strong_motor(1.5) has strong 1.5 and weak 0, and the request reports e

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the strong motor in weak_motor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-154 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gamepad.rs:1696`, `crates/bevy_input/src/gamepad.rs:1715`, `crates/bevy_input/src/gamepad.rs:1721`, `crates/bevy_input/src/gamepad.rs:1727`, `crates/bevy_input/src/gamepad.rs:1735`, `crates/bevy_input/src/gamepad.rs:1745`, `crates/bevy_input/src/gamepad.rs:1784`, `crates/bevy_input/src/gamepad.rs:1812`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
