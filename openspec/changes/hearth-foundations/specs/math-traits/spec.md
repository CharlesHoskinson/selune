# Hearth vector space and interpolation abstractions (bevy_math)

## ADDED Requirements

### Requirement: HFD-023 Vector space and normed space operations

The Hearth vector space abstraction shall provide zero, addition, subtraction, negation, scalar multiplication and division, lerp as a plus t times b minus a, norm, squared norm, distance and squared distance for every float vector type, and the vector space operations for quaternions.

#### Scenario: Acceptance

- **GIVEN** the vectors (1, 2) and (3, 6)
- **WHEN** lerp at 0.5 and distance are computed
- **THEN** lerp gives (2, 4) and distance gives 4.472136

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes lerp as a times t plus b
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-023 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:31`, `crates/bevy_math/src/common_traits.rs:118`, `crates/bevy_math/src/common_traits.rs:160`, `crates/bevy_math/src/common_traits.rs:246`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-024 Stable interpolation

The Hearth stable interpolation abstraction shall interpolate so that t 0 returns the start and t 1 returns the end exactly, provide smooth_nudge as exponential decay toward a target with a decay rate and delta time, apply elementwise to fixed and dynamic arrays, and return a mismatched length error for dynamic arrays of different lengths.

#### Scenario: Acceptance

- **GIVEN** the arrays [0, 10] and [10, 20], and the dynamic arrays of lengths 2 and 3
- **WHEN** interpolate_stable at 0.5 and try_interpolate_stable are evaluated
- **THEN** the first result is [5, 15] and the second returns the mismatched length error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that truncates the longer dynamic array
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-024 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:426`, `crates/bevy_math/src/common_traits.rs:554`, `crates/bevy_math/src/common_traits.rs:585`, `crates/bevy_math/src/common_traits.rs:631`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-025 Values paired with derivatives

The Hearth math library shall pair a value with its first derivative or with its first and second derivatives, using the tangent type of the value space, so that curve samples can carry velocity and acceleration.

#### Scenario: Acceptance

- **GIVEN** a 2D position (1, 2) with velocity (3, 4)
- **WHEN** a value with derivative is built and read
- **THEN** the value is (1, 2) and the derivative is (3, 4)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the second derivative in the two-derivative pair
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-025 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:669`, `crates/bevy_math/src/common_traits.rs:678`, `crates/bevy_math/src/common_traits.rs:693`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
