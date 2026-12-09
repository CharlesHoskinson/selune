# Hearth curve intervals (bevy_curve)

## ADDED Requirements

### Requirement: HFD-055 Interval construction and queries

The Hearth interval shall store a closed range with finite or infinite endpoints, return the invalid interval error for start greater than end or a NaN endpoint, provide UNIT and EVERYWHERE, and report start, end, length, boundedness and finite start and end.

#### Scenario: Acceptance

- **GIVEN** the pairs (0, 1), (2, 1) and (minus infinity, 0)
- **WHEN** Interval new is called for each and length and is_bounded are read
- **THEN** the first has length 1 and is bounded, the second returns the invalid interval error, and the third has infinite length and is not bounded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts start greater than end and swaps the endpoints
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-055 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:30`, `crates/bevy_curve/src/interval.rs:38`, `crates/bevy_curve/src/interval.rs:64`, `crates/bevy_curve/src/interval.rs:73`, `crates/bevy_curve/src/interval.rs:79`, `crates/bevy_curve/src/interval.rs:86`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-056 Interval containment intersection and clamping

The Hearth interval shall test containment of a value and of another interval including the endpoints, clamp a value into the interval, and intersect two intervals, with the invalid interval error for intervals that do not overlap.

#### Scenario: Acceptance

- **GIVEN** the intervals [0, 2] and [1, 3] and [5, 6]
- **WHEN** contains(2), clamp(-1), intersect of the first two and intersect of the first and third are evaluated
- **THEN** the results are true, 0, [1, 2] and the invalid interval error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the end point from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-056 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:98`, `crates/bevy_curve/src/interval.rs:132`, `crates/bevy_curve/src/interval.rs:140`, `crates/bevy_curve/src/interval.rs:146`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-057 Spaced points and linear maps

The Hearth interval shall yield n evenly spaced values from start to end inclusive for n at least 2, the start alone for n equal to 1 and nothing for n equal to 0, and return the spaced points error for an unbounded interval.

#### Scenario: Acceptance

- **GIVEN** the interval [0, 1]
- **WHEN** spaced_points(5), spaced_points(1) and spaced_points(0) are taken
- **THEN** the values are 0, 0.25, 0.5, 0.75, 1, then 0 alone, then nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns n minus 1 points
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-057 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/interval.rs:43`, `crates/bevy_curve/src/interval.rs:154`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
