# Hearth scalar math, aspect ratios and sampling (bevy_math)

## ADDED Requirements

### Requirement: HFD-001 Deterministic transcendental float functions

The Hearth math ops shall compute powf, exp, exp2, ln, log2, log10, cbrt, hypot, sin, cos, tan, asin, acos, atan, atan2, sin_cos, exp_m1, ln_1p, sinh, cosh, tanh, asinh, acosh and atanh on 32-bit floats with one shared implementation, so that MoonBit native and wasm-gc return bit-identical results for the same input.

#### Scenario: Acceptance

- **GIVEN** the inputs 0.5, 1.0, 2.0 and -0.25
- **WHEN** each ops function is evaluated on MoonBit native and on wasm-gc
- **THEN** every result is within the libm error bound of the exact value and the two targets give the same bits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the host Math object for sin on wasm-gc only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-001 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/ops.rs:33`, `crates/bevy_math/src/ops.rs:41`, `crates/bevy_math/src/ops.rs:49`, `crates/bevy_math/src/ops.rs:57`, `crates/bevy_math/src/ops.rs:65`, `crates/bevy_math/src/ops.rs:73`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-002 Exact float rounding helpers

The Hearth math ops shall compute rem_euclid as the least nonnegative remainder, abs, sqrt, copysign, round with halves away from zero, floor, ceil, fract as x minus its truncation, and the squared and cubed extensions as plain products, each returning the correctly rounded IEEE 754 result.

#### Scenario: Acceptance

- **GIVEN** the inputs -1.25, 2.5 and the pair (-7, 3)
- **WHEN** fract(-1.25), round(2.5), rem_euclid(-7, 3) and squared(3) are computed
- **THEN** the results are -0.25, 3.0, 2.0 and 9.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes fract as x minus floor(x)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-002 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/ops.rs:462`, `crates/bevy_math/src/ops.rs:477`, `crates/bevy_math/src/ops.rs:485`, `crates/bevy_math/src/ops.rs:493`, `crates/bevy_math/src/ops.rs:501`, `crates/bevy_math/src/ops.rs:509`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-003 Total order wrapper for floats

The Hearth float order wrapper shall order NaN below every number and equal to every other NaN, agree with float comparison for every pair that float comparison orders, hash all NaN values alike and both zeroes alike, and negate the wrapped value.

#### Scenario: Acceptance

- **GIVEN** wrapped values NaN, -1.0, 0.0, -0.0 and 1.0
- **WHEN** they are sorted and hashed
- **THEN** the order is NaN, -1.0, 0.0 (equal to -0.0), 1.0, NaN equals NaN, and 0.0 and -0.0 share one hash

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders NaN above every number
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-003 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/float_ord.rs:29`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-004 Aspect ratio construction and queries

The Hearth aspect ratio shall compute width divided by height from a width and height, reject a zero, infinite or NaN side with the matching error, offer the 16:9, 4:3 and 21:9 constants, and report its inverse and whether it is landscape, portrait or square.

#### Scenario: Acceptance

- **GIVEN** the sizes 1920 by 1080 and 0 by 10
- **WHEN** try_new is called for each and is_landscape and inverse are read on the first
- **THEN** the first ratio is 1.7777778, is_landscape is true, inverse is 0.5625, and the second returns the zero error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a zero height and returns an infinite ratio
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-004 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/aspect_ratio.rs:17`, `crates/bevy_math/src/aspect_ratio.rs:21`, `crates/bevy_math/src/aspect_ratio.rs:23`, `crates/bevy_math/src/aspect_ratio.rs:25`, `crates/bevy_math/src/aspect_ratio.rs:36`, `crates/bevy_math/src/aspect_ratio.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-005 Affine transpose packing and reflection matrix

The Hearth math library shall convert a 3D affine transform to and from the transposed 3 by 4 layout used for GPU buffers, compute the inverse transpose of its 3 by 3 part with the determinant-derived scale, and build the Householder reflection matrix I minus 2 N N transposed for a plane normal N.

#### Scenario: Acceptance

- **GIVEN** an affine transform with rotation, scale and translation (1, 2, 3), and the plane normal (0, 1, 0)
- **WHEN** to_transpose then from_transpose is applied, and reflection_matrix is built for the normal
- **THEN** the round trip returns the original transform and the reflection maps (1, 2, 3) to (1, -2, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the translation column in to_transpose
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-005 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/affine3.rs:4`, `crates/bevy_math/src/mat3.rs:21`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-006 Uniform random construction

Where random sampling is enabled, the Hearth math library shall construct values uniformly at random from a caller supplied random source, giving directions uniformly distributed on the unit circle or sphere, rotations uniformly distributed over all angles, and a deterministic sequence for a seeded source.

#### Scenario: Acceptance

- **GIVEN** a seeded random source
- **WHEN** one thousand 2D directions are drawn with from_rng
- **THEN** every direction has length 1 within 1e-5, the mean of the angles is near zero for the uniform circle, and a second run with the same seed gives the same sequence

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws the angle from 0 to pi only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-006 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/sampling/standard.rs:42`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
