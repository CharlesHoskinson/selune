# Hearth easing functions and curves (bevy_curve)

## ADDED Requirements

### Requirement: HFD-071 Easing function endpoints and shapes

The Hearth easing functions shall provide linear, the quadratic, cubic, quartic and quintic, smoothstep and smootherstep, sine, circular, exponential, elastic, back and bounce families in in, out and in-out forms, each returning 0 at t 0 and 1 at t 1 and matching the Bevy formula at every tested point.

#### Scenario: Acceptance

- **GIVEN** every easing function
- **WHEN** each is evaluated at 0, 0.5 and 1 and at the deciles
- **THEN** each returns 0 and 1 at the ends, the in-out forms return 0.5 at the midpoint, and all deciles match Bevy within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the quartic formula for the quintic in form
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-071 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:473`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-072 Stepped and parametric elastic easing

The Hearth easing functions shall provide steps with n steps and a jump mode of start, end, none or both following the CSS steps rules, and an elastic easing with a caller supplied angular frequency.

#### Scenario: Acceptance

- **GIVEN** steps with 4 steps
- **WHEN** it is sampled at 0.3 for jump at end, start, none and both
- **THEN** the results are 0.25, 0.5, 0.33333334 and 0.4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the end jump for every mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-072 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:385`, `crates/bevy_curve/src/easing.rs:998`, `crates/bevy_curve/src/easing.rs:1004`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-073 Easing curves between values

The Hearth easing curve shall interpolate from a start value to an end value of an easeable type over the unit domain by the chosen easing function, with vector spaces interpolated linearly, rotations by slerp, isometries by their parts, and each unit easing curve type sampling the same values as the matching easing function.

#### Scenario: Acceptance

- **GIVEN** the easing curve from 0 to 10 with quadratic in
- **WHEN** it is sampled at 0.5
- **THEN** the result is 2.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the easing function and interpolates linearly
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-073 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:92`, `crates/bevy_curve/src/easing.rs:114`, `crates/bevy_curve/src/easing.rs:335`, `crates/bevy_curve/src/easing.rs:348`, `crates/bevy_curve/src/easing.rs:713`, `crates/bevy_curve/src/easing.rs:724`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
