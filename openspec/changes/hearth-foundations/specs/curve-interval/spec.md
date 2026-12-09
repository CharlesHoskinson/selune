# Hearth curve intervals (bevy_curve)

## ADDED Requirements

### Requirement: HFD-055 Interval construction and queries

The Hearth interval shall store a closed range with finite or infinite endpoints, reject with the invalid interval error any start not strictly less than end or any NaN endpoint in new and its interval alias, provide UNIT as [0, 1] and EVERYWHERE as the whole line, and report start, end, length as end minus start, boundedness as a finite length, and finite start and end.

#### Scenario: Acceptance

- **GIVEN** the pairs (0, 1), (2, 1), (-0.0, 0.0), (minus infinity, 0) and (-1, NaN)
- **WHEN** Interval new is called for each and length, is_bounded, has_finite_start and has_finite_end are read
- **THEN** the first has length 1 and is bounded, the second, third and fifth return the invalid interval error, and the fourth has infinite length, is not bounded, has no finite start and has a finite end

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts start greater than end and swaps the endpoints
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-055 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:30`, `crates/bevy_curve/src/interval.rs:38`, `crates/bevy_curve/src/interval.rs:64`, `crates/bevy_curve/src/interval.rs:73`, `crates/bevy_curve/src/interval.rs:79`, `crates/bevy_curve/src/interval.rs:86`, `crates/bevy_curve/src/interval.rs:92`, `crates/bevy_curve/src/interval.rs:106`, `crates/bevy_curve/src/interval.rs:114`, `crates/bevy_curve/src/interval.rs:120`, `crates/bevy_curve/src/interval.rs:126`, `crates/bevy_curve/src/interval.rs:202`.

Known Bevy quirk: is_bounded tests for a finite length, so an interval with finite endpoints whose difference overflows f32, such as [-3e38, 3e38], reports unbounded although the doc also says both endpoints are finite, crates/bevy_curve/src/interval.rs:114.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-056 Interval containment intersection and clamping

The Hearth interval shall test containment of a value including both endpoints and excluding NaN, test non-strict containment of another interval, clamp a value into the interval, and intersect two intervals as the larger start to the smaller end, returning the invalid interval error for an empty or single-point intersection.

#### Scenario: Acceptance

- **GIVEN** the intervals [0, 2], [1, 3], [5, 6] and [2, 4]
- **WHEN** contains(2), contains(NaN), contains_interval of [0, 2] in itself, clamp(-1), and the intersections of the first with the second, third and fourth are evaluated
- **THEN** the results are true, false, true, 0, [1, 2], the invalid interval error and the invalid interval error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the end point from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-056 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:98`, `crates/bevy_curve/src/interval.rs:132`, `crates/bevy_curve/src/interval.rs:140`, `crates/bevy_curve/src/interval.rs:146`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-057 Spaced points and linear maps

The Hearth interval shall yield n evenly spaced points start plus i times a step equal to the length over n minus 1, computed once, so the last point is start plus (n minus 1) times that step and not necessarily exactly end, for n of at least 2, the start alone for n of 1 and nothing for n of 0, return the spaced points error for an unbounded interval, and build the linear map (x minus start) times the length ratio plus the other start from a bounded interval onto another bounded interval, returning the source unbounded error for an unbounded source before checking the target and the target unbounded error for an unbounded target.

#### Scenario: Acceptance

- **GIVEN** the intervals [0, 1], [-3, 5] and [-1, infinity]
- **WHEN** spaced_points(5), spaced_points(1) and spaced_points(0) are taken on [0, 1], [-3, 5] is linearly mapped onto [0, 1] at -3, 1 and 5, and spaced_points(25) is taken on [-1, infinity]
- **THEN** the values are 0, 0.25, 0.5, 0.75, 1, then 0 alone, then nothing, the map gives 0, 0.5 and 1, and the last returns the spaced points error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns n minus 1 points
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-057 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:43`, `crates/bevy_curve/src/interval.rs:49`, `crates/bevy_curve/src/interval.rs:154`, `crates/bevy_curve/src/interval.rs:168`, `crates/bevy_curve/src/interval.rs:176`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
