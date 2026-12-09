# Hearth feathers number input and units (bevy_feathers)

## ADDED Requirements

### Requirement: HUI-393 Number range clamp wrap and thumb

When a number input range clamps, wraps or positions a value of its own type, the Hearth number input shall clamp to the inclusive bounds, wrap to start plus the Euclidean remainder of value minus start over end minus start, return the thumb position as value minus start over end minus start without clamping or 0.5 for a range whose end is not above its start, and log an error and return the value unchanged for a clamp on a range whose start is above its end or that has a NaN bound and for an integer wrap on a zero span.

Deviation from Bevy v0.20.1: Bevy panics in `clamp` for a reversed range or a NaN float bound (Rust clamp assertion) and in integer `wrap` for a zero span (rem_euclid by zero), `crates/bevy_feathers/src/controls/number_input.rs:393`, `crates/bevy_feathers/src/controls/number_input.rs:424`; Hearth logs an error and returns the value unchanged and keeps running, because a malformed limit must not terminate the process (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** the f32 range 0 to 360
- **WHEN** the value 370 is wrapped and the value 90 is positioned, the f32 value 5 is clamped by the range 10 to 0, and the i32 value 7 is wrapped by the range 5 to 5
- **THEN** the wrapped value is 10, the thumb position is 0.25, the reversed clamp returns 5 with one error logged, the zero-span wrap returns 7 with one error logged, and the process keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that terminates on a reversed clamp range or a zero-span integer wrap, as Bevy does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-393 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:390`, `crates/bevy_feathers/src/controls/number_input.rs:412`, `crates/bevy_feathers/src/controls/number_input.rs:416`, `crates/bevy_feathers/src/controls/number_input.rs:439`, `crates/bevy_feathers/src/controls/number_input.rs:442`, `crates/bevy_feathers/src/controls/number_input.rs:445`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-394 Number range type mismatch

If a number input range and value have different numeric types, then the Hearth number input shall not change the value and report a thumb position of 0.5.

#### Scenario: Acceptance

- **GIVEN** an i32 range 0 to 10
- **WHEN** the f32 value 20 is clamped and positioned
- **THEN** the clamp returns f32 20 and the thumb position is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that converts the value into the range type
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-394 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:404`, `crates/bevy_feathers/src/controls/number_input.rs:430`, `crates/bevy_feathers/src/controls/number_input.rs:473`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-395 Number commit parses and limits

When a number input text field receives a focused Enter keyboard input of either press or release state or loses focus, the Hearth number input shall parse the trimmed text with its units, wrap it by the hard limit in wrap mode, clamp it by the hard limit otherwise, keep it unchanged without a hard limit, and trigger a final value change on the number input typed by the format of its current value.

Known Bevy quirk, copied (council rule Q5-rule): the Enter observer checks only the key code, so one Enter keystroke commits on press and again on release and triggers two final value changes, `crates/bevy_feathers/src/controls/number_input.rs:911`.

#### Scenario: Acceptance

- **GIVEN** an f32 number input with hard limit 0 to 100 and no wrap
- **WHEN** the text 150 is entered and Enter is pressed
- **THEN** one final value change of type f32 with value 100 is observed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits the unclamped value 150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-395 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:895`, `crates/bevy_feathers/src/controls/number_input.rs:911`, `crates/bevy_feathers/src/controls/number_input.rs:928`, `crates/bevy_feathers/src/controls/number_input.rs:949`, `crates/bevy_feathers/src/controls/number_input.rs:973`, `crates/bevy_feathers/src/controls/number_input.rs:1406`, `crates/bevy_feathers/src/controls/number_input.rs:1427`, `crates/bevy_feathers/src/controls/number_input.rs:1442`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-396 Number commit ignores bad text

If the committed number input text is empty or fails to parse, then the Hearth number input shall not trigger a value change.

#### Scenario: Acceptance

- **GIVEN** an f32 number input with value 5
- **WHEN** the text abc is entered and focus is lost
- **THEN** no value change is observed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a value change of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-396 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:1417`, `crates/bevy_feathers/src/controls/number_input.rs:1421`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-397 Soft limits hide step chevrons

When the hovered state of a number input text field is inserted, the Hearth number input shall display each step chevron only for a hovered field whose number input has no soft limit, hiding the decrement chevron for a value at or below the hard limit minimum and the increment chevron for a value at or above the hard limit maximum of the same numeric type.

#### Scenario: Acceptance

- **GIVEN** a hovered i32 number input at value 0 with hard limit 0 to 10 and no soft limit
- **WHEN** the hover state is inserted
- **THEN** the increment chevron is displayed and the decrement chevron is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the decrement chevron at the minimum
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-397 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:1555`, `crates/bevy_feathers/src/controls/number_input.rs:1582`, `crates/bevy_feathers/src/controls/number_input.rs:1584`, `crates/bevy_feathers/src/controls/number_input.rs:1592`, `crates/bevy_feathers/src/controls/number_input.rs:1603`, `crates/bevy_feathers/src/controls/number_input.rs:1614`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-398 Number input defaults

The Hearth number input shall default the value to f32 0, the precision to 2 decimal places, the step to 1, the wrap mode to no wrap and the sigil color to transparent so that no sigil strip shows.

Deviation from Bevy v0.20.1: Bevy defaults `sigil_color` to the text input label background token at `crates/bevy_feathers/src/controls/number_input.rs:115` although its doc at `crates/bevy_feathers/src/controls/number_input.rs:104` says the default is transparent (no sigil); Hearth follows the doc and defaults to transparent (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a number input spawned with default props
- **WHEN** its components are read
- **THEN** the value is f32 0, the precision is 2, the step is 1, the wrap mode is no wrap and the sigil color is fully transparent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the sigil color to the text input label background token, as Bevy does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-398 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:103`, `crates/bevy_feathers/src/controls/number_input.rs:115`, `crates/bevy_feathers/src/controls/number_input.rs:369`, `crates/bevy_feathers/src/controls/number_input.rs:554`, `crates/bevy_feathers/src/controls/number_input.rs:580`, `crates/bevy_feathers/src/controls/number_input.rs:592`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-399 Standard unit parsing

When text is parsed with a standard unit kind, the Hearth number input units shall split the leading number from the trimmed suffix, scale the magnitude by the matched suffix scale over the canonical scale with rounding to nearest for integer formats, use the display unit for text without a suffix, and reject an unknown suffix or an unparsable number.

#### Scenario: Acceptance

- **GIVEN** the length unit in meters, as in the Bevy tests
- **WHEN** the texts 1km, 1mm, -100 and -50.5cm are parsed as f64
- **THEN** the results are 1000, 0.001, -100 and -0.505

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats cm as meters
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-399 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:1754`, `crates/bevy_feathers/src/controls/number_input.rs:1765`, `crates/bevy_feathers/src/controls/number_input.rs:1792`, `crates/bevy_feathers/src/controls/number_input.rs:1798`, `crates/bevy_feathers/src/controls/number_input.rs:1810`, `crates/bevy_feathers/src/controls/number_input.rs:350`, `crates/bevy_feathers/src/controls/number_input.rs:1816`, `crates/bevy_feathers/src/controls/number_input.rs:2060`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-400 Standard unit formatting

When a value is formatted with a standard unit kind, the Hearth number input units shall convert it from the canonical unit to the editing unit in editing mode and to the display unit otherwise, then append the first suffix of that unit.

#### Scenario: Acceptance

- **GIVEN** the angle unit in degrees and the value pi over 4 radians
- **WHEN** it is formatted for display and for editing
- **THEN** the outputs are 45 with the degree sign and 45d

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows radians in the display form
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-400 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:1632`, `crates/bevy_feathers/src/controls/number_input.rs:1653`, `crates/bevy_feathers/src/controls/number_input.rs:1729`, `crates/bevy_feathers/src/controls/number_input.rs:1751`, `crates/bevy_feathers/src/controls/number_input.rs:1888`, `crates/bevy_feathers/src/controls/number_input.rs:1980`, `crates/bevy_feathers/src/controls/number_input.rs:2019`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-401 Angle unit parsing

When text is parsed with the angle degrees unit, the Hearth number input units shall read the suffixes d and deg and the degree sign as degrees and rad as radians and return radians.

#### Scenario: Acceptance

- **GIVEN** the angle unit in degrees
- **WHEN** the texts 45d, 1rad and 90deg are parsed as f64
- **THEN** the results are pi over 4, 1 and pi over 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns degrees instead of radians
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-401 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:1893`, `crates/bevy_feathers/src/controls/number_input.rs:1904`, `crates/bevy_feathers/src/controls/number_input.rs:2030`, `crates/bevy_feathers/src/controls/number_input.rs:2040`, `crates/bevy_feathers/src/controls/number_input.rs:2050`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-402 Units registry resolution

When a number input units id is resolved, the Hearth number input units registry shall return the registered format with that id, and the dimensionless format for a missing or unknown id, with the none, length meters, time seconds and angle degrees formats registered by the plugin.

#### Scenario: Acceptance

- **GIVEN** an app with the number input plugin
- **WHEN** the ids angle_degrees and furlongs are resolved
- **THEN** the first returns the angle degrees format and the second returns the dimensionless format with id none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that faults on an unknown units id
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-402 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:619`, `crates/bevy_feathers/src/controls/number_input.rs:624`, `crates/bevy_feathers/src/controls/number_input.rs:636`, `crates/bevy_feathers/src/controls/number_input.rs:1928`, `crates/bevy_feathers/src/controls/number_input.rs:1935`, `crates/bevy_feathers/src/controls/number_input.rs:1956`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-403 Disabled number input despawn

If a disabled number input is despawned, then the Hearth number input shall complete the despawn without a fault.

#### Scenario: Acceptance

- **GIVEN** a disabled number input with a text child, as in the Bevy test
- **WHEN** the number input is despawned and the world flushed
- **THEN** no fault occurs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that faults in the disabled removal observer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-403 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/number_input.rs:729`, `crates/bevy_feathers/src/controls/number_input.rs:767`, `crates/bevy_feathers/src/controls/number_input.rs:2076`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
