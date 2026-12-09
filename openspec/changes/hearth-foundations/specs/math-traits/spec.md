# Hearth vector space and interpolation abstractions (bevy_math)

## ADDED Requirements

### Requirement: HFD-023 Vector space and normed space operations

The Hearth vector space abstraction shall provide a zero element, addition, subtraction, negation and multiplication and division by a scalar for the f32 and f64 scalars, the f32 vectors Vec2, Vec3, Vec3A and Vec4, the f64 vectors DVec2, DVec3 and DVec4, and the componentwise formal sum of two vector spaces over the same scalar, lerp(a, b, t) as a times (1 minus t) plus b times t with t not clamped, and for the scalars and vectors a norm (vector length, or absolute value for a scalar), a squared norm, distance as the norm of b minus a and squared distance as the squared norm of b minus a.

#### Scenario: Acceptance

- **GIVEN** the vectors (1, 2) and (3, 6), the scalar -2.5, and the formal sums Sum((1, 2), 3) and Sum((1, 1), 1)
- **WHEN** lerp at 0.5 and at 2.0, distance, distance_squared and the norm of the scalar are computed, and the two sums are added and scaled by 2
- **THEN** lerp gives (2, 4) at 0.5 and (5, 10) at 2.0, distance gives 4.472136, distance_squared gives 20, the scalar norm is 2.5, the sum of the formal sums is Sum((2, 3), 4) and the scaled first sum is Sum((2, 4), 6)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes lerp as a times t plus b
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-023 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:31`, `crates/bevy_math/src/common_traits.rs:55`, `crates/bevy_math/src/common_traits.rs:96`, `crates/bevy_math/src/common_traits.rs:118`, `crates/bevy_math/src/common_traits.rs:160`, `crates/bevy_math/src/common_traits.rs:168`, `crates/bevy_math/src/common_traits.rs:227`, `crates/bevy_math/src/common_traits.rs:246`, `crates/bevy_math/src/common_traits.rs:253`, `crates/bevy_math/src/common_traits.rs:259`, `crates/bevy_math/src/common_traits.rs:266`, `crates/bevy_math/src/common_traits.rs:271`, `crates/bevy_math/src/common_traits.rs:319`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-024 Stable interpolation

The Hearth stable interpolation abstraction shall interpolate f32 normed vector spaces by lerp and Rot2, Quat, Dir2, Dir3 and Dir3A by slerp so that t 0 and t 1 recover values equivalent to the start and end, interpolate tuples of 1 to 11 elements and fixed-length arrays elementwise, implement smooth_nudge and try_smooth_nudge as interpolation toward the target at t equal to 1 minus exp(minus decay_rate times delta), make the fallible form infallible for every stably interpolable type, and, for dynamic arrays (the alloc feature in Bevy), return the mismatched length error for different lengths, wrap an element error as the inner error and keep the array unchanged in the failing in-place form.

#### Scenario: Acceptance

- **GIVEN** the arrays [0, 1] and [1, 0], a dynamic array [0, 1] interpolated in place toward [1, 0], a dynamic array of length 2 against one of length 3, and nested dynamic arrays whose second inner arrays have lengths 2 and 3
- **WHEN** interpolate_stable at 0.25, try_interpolate_stable_assign at 0.25, then 0.5, then 0.75, and try_interpolate_stable at 0.5 on the mismatched and nested pairs are evaluated
- **THEN** the first result is [0.25, 0.75], the in-place array becomes [0.25, 0.75], then [0.625, 0.375], then [0.90625, 0.09375], the mismatched pair returns the mismatched length error and the nested pair returns the inner error wrapping the mismatched length error

#### Scenario: Failed in-place interpolation leaves the array unchanged

- **GIVEN** the nested dynamic arrays [[0, 1], [1, 0]] and [[1, 0], [0, 1, 0]]
- **WHEN** try_interpolate_stable_assign at 0.5 is called on the first toward the second
- **THEN** it returns the inner error wrapping the mismatched length error and the first array is still [[0, 1], [1, 0]]

#### Scenario: Smooth nudge decay

- **GIVEN** the f32 value 0.0 and the target 10.0
- **WHEN** smooth_nudge is applied once with decay rate 0 and once with decay rate ln(10) and delta 1
- **THEN** the decay rate 0 leaves the value at 0.0 and the decay rate ln(10) moves it to 9.0 within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that truncates the longer dynamic array
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-024 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:426`, `crates/bevy_math/src/common_traits.rs:469`, `crates/bevy_math/src/common_traits.rs:482`, `crates/bevy_math/src/common_traits.rs:489`, `crates/bevy_math/src/common_traits.rs:496`, `crates/bevy_math/src/common_traits.rs:526`, `crates/bevy_math/src/common_traits.rs:546`, `crates/bevy_math/src/common_traits.rs:554`, `crates/bevy_math/src/common_traits.rs:585`, `crates/bevy_math/src/common_traits.rs:605`, `crates/bevy_math/src/common_traits.rs:618`, `crates/bevy_math/src/common_traits.rs:631`, `crates/bevy_math/src/common_traits.rs:643`, `crates/bevy_math/src/common_traits.rs:654`.

Deviation from Bevy v0.20.1: try_interpolate_stable_assign on a dynamic array leaves it unchanged on failure, as the trait doc promises, while the Bevy override has already interpolated the elements before the failing one, citing `crates/bevy_math/src/common_traits.rs:594`, `crates/bevy_math/src/common_traits.rs:654`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-025 Values paired with derivatives

The Hearth math library shall pair a value with its first derivative, or with its first and second derivatives, where the tangent type of a vector space is that vector space itself and the tangent type of a pair of values is the formal sum of their tangent types, so that curve samples can carry velocity and acceleration.

#### Scenario: Acceptance

- **GIVEN** a 2D position (1, 2) with velocity (3, 4) and acceleration (5, 6), and a pair of a 2D position and an f32 value
- **WHEN** a value with derivative and a value with two derivatives are built and read, and the tangent of the pair is formed
- **THEN** the value is (1, 2), the derivative is (3, 4), the second derivative is (5, 6), and the tangent of the pair is a formal sum of a 2D vector and an f32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the second derivative in the two-derivative pair
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-025 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/common_traits.rs:669`, `crates/bevy_math/src/common_traits.rs:678`, `crates/bevy_math/src/common_traits.rs:693`, `crates/bevy_math/src/common_traits.rs:707`, `crates/bevy_math/src/common_traits.rs:711`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
