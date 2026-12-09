# Hearth cubic and rational splines (bevy_curve)

## ADDED Requirements

### Requirement: HFD-075 Cubic Bezier splines

The Hearth spline library shall generate one cubic Bezier segment per set of four control points that passes through the first and last points, and return the Bezier error for an empty list of control point sets.

#### Scenario: Acceptance

- **GIVEN** the control points (0, 0), (1, 1), (2, 1) and (3, 0)
- **WHEN** the curve is generated and sampled at 0, 0.5 and 1
- **THEN** the positions are (0, 0), (1.5, 0.75) and (3, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses quadratic basis functions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-075 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:55`, `crates/bevy_curve/src/cubic_splines/mod.rs:63`, `crates/bevy_curve/src/cubic_splines/mod.rs:93`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-076 Hermite and cardinal splines

The Hearth spline library shall interpolate every control point of a Hermite spline with explicit tangents and of a cardinal spline with tangents derived from the tension, Catmull-Rom being tension 0.5, close the loop in the cyclic variants, and return the insufficient data error for fewer points than the spline needs.

#### Scenario: Acceptance

- **GIVEN** the Catmull-Rom spline through (0, 0), (1, 1), (2, 0) and (3, 1)
- **WHEN** the curve is generated
- **THEN** it passes through (1, 1) and (2, 0) at its segment boundaries

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses tension 1 for Catmull-Rom
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-076 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:146`, `crates/bevy_curve/src/cubic_splines/mod.rs:154`, `crates/bevy_curve/src/cubic_splines/mod.rs:275`, `crates/bevy_curve/src/cubic_splines/mod.rs:285`, `crates/bevy_curve/src/cubic_splines/mod.rs:293`, `crates/bevy_curve/src/cubic_splines/mod.rs:911`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-077 B-spline and linear splines

The Hearth spline library shall build uniform cubic B-splines that approximate the control points with C2 continuity and linear splines that connect consecutive points, with cyclic B-splines closing the loop.

#### Scenario: Acceptance

- **GIVEN** the B-spline over (0, 0), (1, 2), (2, 0), (3, 2)
- **WHEN** the curve is generated and sampled at the segment start
- **THEN** the position is (1, 1.3333334)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates the control points instead of approximating them
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-077 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:438`, `crates/bevy_curve/src/cubic_splines/mod.rs:445`, `crates/bevy_curve/src/cubic_splines/mod.rs:842`, `crates/bevy_curve/src/cubic_splines/mod.rs:850`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-078 NURBS splines

The Hearth spline library shall build NURBS rational segments from control points, weights and knots, supply uniform and open uniform knot vectors, and return the matching NURBS error for fewer than 4 control points, a weight count different from the point count, a knot count other than points plus 4, a descending knot pair or all knots equal.

#### Scenario: Acceptance

- **GIVEN** the 9 control points and weights of a circle quadrant arc and open uniform knots
- **WHEN** the NURBS curve is built and sampled
- **THEN** every sample lies at distance 1 from the center within 1e-5, and 3 control points return the not enough points error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-078 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:529`, `crates/bevy_curve/src/cubic_splines/mod.rs:616`, `crates/bevy_curve/src/cubic_splines/mod.rs:636`, `crates/bevy_curve/src/cubic_splines/mod.rs:718`, `crates/bevy_curve/src/cubic_splines/mod.rs:736`, `crates/bevy_curve/src/cubic_splines/mod.rs:1313`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-079 Cubic segment evaluation

The Hearth cubic segment shall evaluate position, velocity and acceleration from its polynomial coefficients, iterate samples, uniform parameters, positions, velocities and accelerations, and build a Bezier easing segment whose ease function solves for x and returns y.

#### Scenario: Acceptance

- **GIVEN** the Bezier easing segment with control points (0.25, 0.1) and (0.25, 1.0)
- **WHEN** ease is evaluated at 0, 0.5 and 1
- **THEN** the results are 0, a value within 1e-3 of the CSS ease value at 0.5, and 1, and overshooting controls exceed 1 as Bevy does

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns x instead of solving for y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-079 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:953`, `crates/bevy_curve/src/cubic_splines/mod.rs:961`, `crates/bevy_curve/src/cubic_splines/mod.rs:969`, `crates/bevy_curve/src/cubic_splines/mod.rs:977`, `crates/bevy_curve/src/cubic_splines/mod.rs:984`, `crates/bevy_curve/src/cubic_splines/mod.rs:1021`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-080 Cubic curve evaluation

The Hearth cubic curve shall map a parameter to the segment at its integer part, clamping to the first and last segment, evaluate position, velocity and acceleration there, iterate samples and positions, expose and append segments, and build from a segment list.

#### Scenario: Acceptance

- **GIVEN** a cubic curve of 2 segments
- **WHEN** position is evaluated at 1.5 and at 5
- **THEN** the first uses segment 1 at 0.5 and the second the end of segment 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that wraps parameter 5 around to segment 1 at 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-080 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:1175`, `crates/bevy_curve/src/cubic_splines/mod.rs:1184`, `crates/bevy_curve/src/cubic_splines/mod.rs:1197`, `crates/bevy_curve/src/cubic_splines/mod.rs:1207`, `crates/bevy_curve/src/cubic_splines/mod.rs:1217`, `crates/bevy_curve/src/cubic_splines/mod.rs:1231`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-081 Rational curve evaluation

The Hearth rational segment and curve shall evaluate weighted position, velocity and acceleration with the quotient rule, convert from cubic segments with unit weights, map a parameter to the segment by knot span length, and report the curve length in parameter units.

#### Scenario: Acceptance

- **GIVEN** a cubic curve converted to a rational curve
- **WHEN** both are evaluated at 0.3
- **THEN** positions and velocities agree within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the weight derivative in the velocity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-081 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:1336`, `crates/bevy_curve/src/cubic_splines/mod.rs:1348`, `crates/bevy_curve/src/cubic_splines/mod.rs:1360`, `crates/bevy_curve/src/cubic_splines/mod.rs:1385`, `crates/bevy_curve/src/cubic_splines/mod.rs:1476`, `crates/bevy_curve/src/cubic_splines/mod.rs:1485`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
