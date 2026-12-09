# Hearth easing functions and curves (bevy_curve)

## ADDED Requirements

### Requirement: HFD-071 Easing function endpoints and shapes

The Hearth easing functions shall provide linear and the quadratic, cubic, quartic, quintic, smoothstep, smootherstep, sine, circular, exponential, elastic, back and bounce families in in, out and in-out forms with the Bevy formulas, each as a curve over the unit domain, with the quadratic through exponential families between 0 and 1e-6 at 0 and between 1 minus 1e-6 and 1 at 1, their in forms below 0.5 minus 1e-6 and out forms above 0.5 plus 1e-6 at 0.5, and their in-out forms within 1e-6 of 0.5 at the midpoint.

#### Scenario: Acceptance

- **GIVEN** every easing function of the quadratic through exponential families, and quintic in
- **WHEN** each is evaluated at 0, 0.5 and 1 and the in-out forms at 0.1, 0.2, 0.3, 0.4, 0.6, 0.7, 0.8 and 0.9, and quintic in is evaluated at 0.5
- **THEN** the end and midpoint bounds hold, each in-out value at x below 0.5 is less than x and within 1e-6 of in(2x)/2, each at x above 0.5 is greater than x and within 1e-6 of out(2x - 1)/2 + 0.5, and quintic in gives 0.03125

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the quartic formula for the quintic in form (giving 0.0625)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-071 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:473`, `crates/bevy_curve/src/easing.rs:1085`, `crates/bevy_curve/src/easing.rs:1341`, `crates/bevy_curve/src/easing.rs:1388`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-072 Stepped and parametric elastic easing

The Hearth easing functions shall provide steps with n steps and a jump mode of start, end (the default), none or both that returns floor(t times n) plus 1 for start and both or plus 0 otherwise, divided by the larger of 1 and n, n plus 1 for both or n minus 1 for none, clamped to [0, 1], and an elastic easing with angular frequency omega returning 1 minus (1 - t) squared times (2 sin(omega t) / omega plus cos(omega t)) with no special case for omega 0, which yields NaN, each also as a curve over the unit domain.

#### Scenario: Acceptance

- **GIVEN** steps with 4 steps and elastic with omega equal to pi
- **WHEN** steps is sampled at 0.3 for jump at end, start, none and both, at 1 for jump at none, and elastic is sampled at 0.5
- **THEN** the steps results are 0.25, 0.5, 0.33333334, 0.4 and 1, and the elastic result is 1 minus 0.5 over pi, about 0.840845

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the end jump for every mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-072 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:385`, `crates/bevy_curve/src/easing.rs:407`, `crates/bevy_curve/src/easing.rs:998`, `crates/bevy_curve/src/easing.rs:1004`, `crates/bevy_curve/src/easing.rs:1061`, `crates/bevy_curve/src/easing.rs:1073`, `crates/bevy_curve/src/easing.rs:1330`, `crates/bevy_curve/src/easing.rs:1335`.

Known Bevy quirk: Elastic(0) divides 0 by 0 and yields NaN at every t, crates/bevy_curve/src/easing.rs:1336.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-073 Easing curves between values

The Hearth easing curve shall have the unit domain and sample the unbounded interpolating curve from start to end at the easing function value of the parameter, interpolating vector spaces linearly, Rot2 and Dir2 by slerp, quaternions on the shortest arc, Dir3 and Dir3A by a rotation arc, isometries by parts and tuples component-wise, and match each unit easing curve type to its easing function sample for sample.

#### Scenario: Acceptance

- **GIVEN** the easing curve from 0 to 10 with quadratic in, the quaternion interpolating curve from identity to 90 degrees about Z, and the unit curve quadratic in
- **WHEN** the easing curve is sampled at 0.5, the quaternion curve at 0.25, and the unit curve and the easing function quadratic in at -1, 0.25 and 2
- **THEN** the results are 2.5, a rotation of 22.5 degrees about Z, and equal samples from the unit curve and the easing function (none at -1 and 2, 0.0625 at 0.25)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the easing function and interpolates linearly
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-073 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/easing.rs:92`, `crates/bevy_curve/src/easing.rs:114`, `crates/bevy_curve/src/easing.rs:128`, `crates/bevy_curve/src/easing.rs:134`, `crates/bevy_curve/src/easing.rs:140`, `crates/bevy_curve/src/easing.rs:152`, `crates/bevy_curve/src/easing.rs:158`, `crates/bevy_curve/src/easing.rs:173`, `crates/bevy_curve/src/easing.rs:191`, `crates/bevy_curve/src/easing.rs:209`, `crates/bevy_curve/src/easing.rs:335`, `crates/bevy_curve/src/easing.rs:348`, `crates/bevy_curve/src/easing.rs:367`, `crates/bevy_curve/src/easing.rs:1007`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
