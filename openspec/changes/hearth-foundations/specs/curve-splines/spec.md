# Hearth cubic and rational splines (bevy_curve)

## ADDED Requirements

### Requirement: HFD-075 Cubic Bezier splines

The Hearth spline library shall generate one cubic Bezier segment per set of four control points, using the Bernstein basis so that each segment passes through its first and last points at local parameters 0 and 1, and return the Bezier error for an empty list of control point sets.

#### Scenario: Acceptance

- **GIVEN** the control points (0, 0), (1, 1), (2, 1) and (3, 0)
- **WHEN** the curve is generated and sampled at 0, 0.5 and 1
- **THEN** the positions are (0, 0), (1.5, 0.75) and (3, 0)

#### Scenario: Bevy cubic test

- **GIVEN** the control points (-1, -20), (3, 2), (5, 3) and (9, 8)
- **WHEN** the curve is sampled at the 1001 parameters i / 1000
- **THEN** every position is within 1e-5 of the manual Bernstein evaluation

#### Scenario: Empty input

- **GIVEN** an empty list of control point sets
- **WHEN** the curve is generated
- **THEN** the Bezier error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses quadratic basis functions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-075 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:55`, `crates/bevy_curve/src/cubic_splines/mod.rs:63`, `crates/bevy_curve/src/cubic_splines/mod.rs:75`, `crates/bevy_curve/src/cubic_splines/mod.rs:93`, `crates/bevy_curve/src/cubic_splines/mod.rs:984`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-076 Hermite and cardinal splines

The Hearth spline library shall build Hermite splines from points zipped with explicit tangents and cardinal splines with tangents of tension times the neighbour difference (Catmull-Rom is tension 0.5, ends use mirrored points), passing through each control point at an integer parameter, add the closing segments in the cyclic variants, and return the insufficient data error for fewer than 2 points (cyclic Hermite: no points).

#### Scenario: Acceptance

- **GIVEN** the Catmull-Rom spline through (0, 0), (1, 1), (2, 0) and (3, 1)
- **WHEN** the curve is generated and evaluated at 1 and 2
- **THEN** it has 3 segments, the positions are (1, 1) and (2, 0), and the velocity at 1 is (1, 0)

#### Scenario: Bevy cardinal_control_pts test

- **GIVEN** the cardinal spline with tension 0.2 through (-1, -2), (0, 1), (1, 2) and (-2, 1)
- **WHEN** positions and velocities are evaluated at 0, 1, 2 and 3
- **THEN** the positions are the control points and the velocities are 2 times 0.2 times (p1 - p0), 0.2 times (p2 - p0), 0.2 times (p3 - p1) and 2 times 0.2 times (p3 - p2), all within 1e-5

#### Scenario: Errors and cycles

- **GIVEN** a cardinal spline with one point and a Hermite spline with 3 points and tangents
- **WHEN** the first is generated and the second is generated cyclically
- **THEN** the first returns the insufficient data error and the second has 3 segments, the last ending at the first point

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses tension 1 for Catmull-Rom
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-076 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:146`, `crates/bevy_curve/src/cubic_splines/mod.rs:154`, `crates/bevy_curve/src/cubic_splines/mod.rs:184`, `crates/bevy_curve/src/cubic_splines/mod.rs:209`, `crates/bevy_curve/src/cubic_splines/mod.rs:275`, `crates/bevy_curve/src/cubic_splines/mod.rs:285`, `crates/bevy_curve/src/cubic_splines/mod.rs:293`, `crates/bevy_curve/src/cubic_splines/mod.rs:321`, `crates/bevy_curve/src/cubic_splines/mod.rs:359`, `crates/bevy_curve/src/cubic_splines/mod.rs:911`, `crates/bevy_curve/src/cubic_splines/mod.rs:918`, `crates/bevy_curve/src/cubic_splines/mod.rs:930`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-077 B-spline and linear splines

The Hearth spline library shall build uniform cubic B-splines with one segment per window of four consecutive control points, approximating rather than interpolating them, with the cyclic variant adding wrap-around windows, and linear splines with one straight segment per pair of consecutive points, with the cyclic variant closing the loop, and return the insufficient data error for a B-spline with fewer than 4 points, a linear spline with fewer than 2 points, or a cyclic variant with no points.

#### Scenario: Acceptance

- **GIVEN** the B-spline over (0, 0), (1, 2), (2, 0), (3, 2)
- **WHEN** the curve is generated and sampled at the segment start
- **THEN** the position is (1, 1.3333334)

#### Scenario: Linear and errors

- **GIVEN** the linear spline through (0, 0), (1, 0) and (3, 0), and a B-spline with 3 points
- **WHEN** the first curve is sampled at 1.5 and the second is generated
- **THEN** the position is (2, 0) and the B-spline returns the insufficient data error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates the control points instead of approximating them
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-077 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:438`, `crates/bevy_curve/src/cubic_splines/mod.rs:445`, `crates/bevy_curve/src/cubic_splines/mod.rs:480`, `crates/bevy_curve/src/cubic_splines/mod.rs:503`, `crates/bevy_curve/src/cubic_splines/mod.rs:842`, `crates/bevy_curve/src/cubic_splines/mod.rs:850`, `crates/bevy_curve/src/cubic_splines/mod.rs:862`, `crates/bevy_curve/src/cubic_splines/mod.rs:887`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-078 NURBS splines

The Hearth spline library shall build NURBS curves from control points, optional weights (default 1) and optional knots (default open uniform), return the not enough points, knot count (points plus 4), descending knots, constant knots and weight count errors in that check order, rescale the knots to [0, points - 3], emit one rational segment per non-empty interior knot span from the weighted points and return the insufficient data error from to_curve for a curve with no such span, and give uniform and open uniform knots, absent below 4 points.

#### Scenario: Acceptance

- **GIVEN** the Bevy nurbs_circular_arc input: points (1, 0), (1, leg), (leg, 1), (0, 1) with leg = 2 sin(pi/4) / (1 + 2 cos(pi/4)), weights 1, w, w, 1 with w = (1 + 2 cos(pi/4)) / 3, and knots 0, 0, 0, 0, 1, 1, 1, 1
- **WHEN** the NURBS curve is built and its 11 positions from 10 subdivisions are taken
- **THEN** every position lies at distance 1 from the origin within 1e-7, the tolerance of the Bevy test

#### Scenario: Errors and knot vectors

- **GIVEN** NURBS inputs with 3 points, with 4 points and 3 weights, with 4 points and knots 1, 0, 0, 0, 0, 0, 0, 0, and with 4 points and knots 0, 0, 0, 1, 1, 1, 1, 1
- **WHEN** each is built, the last is converted with to_curve, and the knot vectors for 5 points are requested
- **THEN** the first three return the not enough control points, weights mismatch and descending knots errors, the last builds but its to_curve returns the insufficient data error, the uniform knots are 0 to 8 and the open uniform knots are 0, 0, 0, 0, 1, 2, 2, 2, 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-078 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:529`, `crates/bevy_curve/src/cubic_splines/mod.rs:616`, `crates/bevy_curve/src/cubic_splines/mod.rs:636`, `crates/bevy_curve/src/cubic_splines/mod.rs:718`, `crates/bevy_curve/src/cubic_splines/mod.rs:736`, `crates/bevy_curve/src/cubic_splines/mod.rs:791`, `crates/bevy_curve/src/cubic_splines/mod.rs:797`, `crates/bevy_curve/src/cubic_splines/mod.rs:808`, `crates/bevy_curve/src/cubic_splines/mod.rs:1313`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-079 Cubic segment evaluation

The Hearth cubic segment shall evaluate position, velocity and acceleration from its coefficients, iterate subdivisions plus 1 uniform parameters over [0, 1] (a single NaN parameter for 0 subdivisions) and the samples, positions, velocities and accelerations there, and build a Bezier easing segment from (0, 0) via two controls to (1, 1) whose ease clamps time to [0, 1] and returns the y of the last of at most 8 evaluated guesses, stopping once the x error is within 1e-5 and otherwise taking a Newton step on x, so at most 7 steps affect the result, allowing y outside [0, 1].

#### Scenario: Acceptance

- **GIVEN** the Bezier easing segment with control points (0.25, 0.1) and (0.25, 1.0)
- **WHEN** ease is evaluated at 0, 0.5, 1, -1 and 2
- **THEN** the results are 0, 0.8024 within 1e-4, 1, 0 and 1

#### Scenario: Bevy easing tests

- **GIVEN** the easing segments with controls (1, 0) and (0, 1), (0, 2) and (1, 2), and (0, -2) and (1, -2)
- **WHEN** ease is evaluated at 0, 0.2, 0.5, 0.8 and 1
- **THEN** the first gives 0, below 0.2, 0.5, above 0.8 and 1, the second gives 0, above 1.5 at 0.5 and 1, and the third gives 0, below -0.5 at 0.5 and 1

#### Scenario: Uniform iteration

- **GIVEN** a cubic segment
- **WHEN** iter_uniformly is taken with 4 subdivisions
- **THEN** it yields 0, 0.25, 0.5, 0.75 and 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns x instead of solving for y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-079 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:953`, `crates/bevy_curve/src/cubic_splines/mod.rs:961`, `crates/bevy_curve/src/cubic_splines/mod.rs:969`, `crates/bevy_curve/src/cubic_splines/mod.rs:977`, `crates/bevy_curve/src/cubic_splines/mod.rs:984`, `crates/bevy_curve/src/cubic_splines/mod.rs:1021`, `crates/bevy_curve/src/cubic_splines/mod.rs:1032`, `crates/bevy_curve/src/cubic_splines/mod.rs:1038`, `crates/bevy_curve/src/cubic_splines/mod.rs:1043`, `crates/bevy_curve/src/cubic_splines/mod.rs:1048`, `crates/bevy_curve/src/cubic_splines/mod.rs:1066`, `crates/bevy_curve/src/cubic_splines/mod.rs:1140`, `crates/bevy_curve/src/cubic_splines/mod.rs:1147`.

Known Bevy quirk: iter_uniformly with 0 subdivisions uses the step 1 over 0, so its single parameter is 0 times infinity, NaN, crates/bevy_curve/src/cubic_splines/mod.rs:1033.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-080 Cubic curve evaluation

The Hearth cubic curve shall evaluate position, velocity and acceleration of a one-segment curve at the parameter unchanged and of a longer curve on segment floor(t) clamped to the segment index range at t minus that index, unclamped so the end segments extrapolate, iterate samples, positions, velocities and accelerations at subdivisions plus 1 uniform parameters from 0 to the segment count (a single NaN parameter for 0 subdivisions), expose and append segments, and build from a segment list, returning none for an empty list.

#### Scenario: Acceptance

- **GIVEN** the cubic curve of the linear spline through (0, 0), (1, 0) and (3, 0)
- **WHEN** position is evaluated at 1.5, 5 and -1
- **THEN** the positions are (2, 0), (9, 0) and (-1, 0)

#### Scenario: Construction and iteration

- **GIVEN** an empty segment list and the curve of the acceptance scenario
- **WHEN** the curve is built from the empty list and its positions are iterated with 4 subdivisions
- **THEN** the build returns no curve and the positions are (0, 0), (0.5, 0), (1, 0), (2, 0) and (3, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps parameter 5 to the end of segment 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-080 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:1175`, `crates/bevy_curve/src/cubic_splines/mod.rs:1184`, `crates/bevy_curve/src/cubic_splines/mod.rs:1197`, `crates/bevy_curve/src/cubic_splines/mod.rs:1207`, `crates/bevy_curve/src/cubic_splines/mod.rs:1217`, `crates/bevy_curve/src/cubic_splines/mod.rs:1231`, `crates/bevy_curve/src/cubic_splines/mod.rs:1242`, `crates/bevy_curve/src/cubic_splines/mod.rs:1256`, `crates/bevy_curve/src/cubic_splines/mod.rs:1261`, `crates/bevy_curve/src/cubic_splines/mod.rs:1277`, `crates/bevy_curve/src/cubic_splines/mod.rs:1283`.

Known Bevy quirk: iter_uniformly with 0 subdivisions uses the step segments over 0, so its single parameter is 0 times infinity, NaN, crates/bevy_curve/src/cubic_splines/mod.rs:1244.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-081 Rational curve evaluation

The Hearth rational segment and curve shall evaluate segment position as the weighted point polynomial divided by the weight polynomial and segment velocity and acceleration by the quotient rule in the segment-local parameter, give curve velocity and acceleration with respect to the curve parameter by dividing the segment values by the knot span and by its square, convert cubic segments and curves with unit weights and span 1, map t at or below 0 to the first segment at 0, divide t by the span for one segment and cap the local parameter at 1, else walk the spans and map t at or past the end or NaN to the last segment at 1, iterate samples, positions, velocities and accelerations at uniform parameters from 0 to the length (a single NaN parameter for 0 subdivisions), expose and append segments, build from a non-empty segment list (none for an empty one), and report the sum of spans as length.

#### Scenario: Acceptance

- **GIVEN** the B-spline curve of the Bevy cubic_to_rational test and its rational conversion, and a rational segment with point coefficients (0, 0), (1, 0), 0, 0, weight coefficients 1, 1, 0, 0 and knot span 1
- **WHEN** both curves are iterated with 10 subdivisions and the segment is evaluated at 1
- **THEN** the curve positions, velocities and accelerations agree within 1e-5, and the segment position is (0.5, 0) and its velocity (0.25, 0)

#### Scenario: Knot span mapping

- **GIVEN** the rational conversion of the linear spline through (0, 0), (1, 0) and (3, 0), and a one-segment rational curve from the segment with point coefficients (0, 0), (1, 0), 0, 0, unit weight coefficients 1, 0, 0, 0 and knot span 2
- **WHEN** the first is evaluated at 5 and -1 and the second at parameters 1 and 5
- **THEN** the first gives (3, 0) and (0, 0) with length 2, the second gives position (0.5, 0) and velocity (0.5, 0) at 1 and position (1, 0) at 5, and a rational curve built from an empty segment list is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the weight derivative in the velocity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-081 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cubic_splines/mod.rs:1336`, `crates/bevy_curve/src/cubic_splines/mod.rs:1348`, `crates/bevy_curve/src/cubic_splines/mod.rs:1360`, `crates/bevy_curve/src/cubic_splines/mod.rs:1385`, `crates/bevy_curve/src/cubic_splines/mod.rs:1476`, `crates/bevy_curve/src/cubic_splines/mod.rs:1485`, `crates/bevy_curve/src/cubic_splines/mod.rs:1498`, `crates/bevy_curve/src/cubic_splines/mod.rs:1508`, `crates/bevy_curve/src/cubic_splines/mod.rs:1518`, `crates/bevy_curve/src/cubic_splines/mod.rs:1532`, `crates/bevy_curve/src/cubic_splines/mod.rs:1543`, `crates/bevy_curve/src/cubic_splines/mod.rs:1557`, `crates/bevy_curve/src/cubic_splines/mod.rs:1578`, `crates/bevy_curve/src/cubic_splines/mod.rs:1585`, `crates/bevy_curve/src/cubic_splines/mod.rs:1608`, `crates/bevy_curve/src/cubic_splines/mod.rs:1631`, `crates/bevy_curve/src/cubic_splines/mod.rs:1642`.

Deviation from Bevy v0.20.1: the one-segment branch divides t by the span without the clamp its doc promises (local t in [0, 1]), and curve velocity and acceleration are not divided by the knot span although their docs define them with respect to the curve parameter t from 0 to the length; Hearth caps the local parameter at 1 and divides by the span and its square, citing crates/bevy_curve/src/cubic_splines/mod.rs:1583, crates/bevy_curve/src/cubic_splines/mod.rs:1589, crates/bevy_curve/src/cubic_splines/mod.rs:1503.

Known Bevy quirk: iter_uniformly with 0 subdivisions uses the step length over 0, so its single parameter is 0 times infinity, NaN, crates/bevy_curve/src/cubic_splines/mod.rs:1545.

Bridge ops: none (host-free behaviour, native and wasm-gc).
