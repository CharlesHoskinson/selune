# Hearth scalar math, aspect ratios and sampling (bevy_math)

## ADDED Requirements

### Requirement: HFD-001 Deterministic transcendental float functions

The Hearth math ops shall compute powf, exp, exp2, ln, log2, log10, cbrt, hypot, sin, cos, tan, asin, acos, atan, atan2 (with y as the first argument), sin_cos (returning the sine then the cosine), exp_m1, ln_1p, sinh, cosh, tanh, asinh, acosh and atanh on 32-bit floats with one shared libm-style implementation, the deterministic mode that Bevy selects with its libm feature (by default Bevy delegates to Rust std with unspecified precision), so that MoonBit native and wasm-gc return bit-identical results for the same input.

#### Scenario: Acceptance

- **GIVEN** the inputs 0.5, 1.0, 2.0 and -0.25, and the argument pairs (1.0, -1.0) for atan2 and (2.0, 0.5) for powf
- **WHEN** each ops function is evaluated on MoonBit native and on wasm-gc
- **THEN** every result is within 1 ulp of the f32 result of the matching Rust libm function (for example atan2(1.0, -1.0) is 2.3561945, sin_cos(0.0) is (0.0, 1.0) and powf(2.0, 0.5) is 1.4142135), and the two targets give the same bits for every input

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the host Math object for sin on wasm-gc only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-001 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/ops.rs:33`, `crates/bevy_math/src/ops.rs:41`, `crates/bevy_math/src/ops.rs:90`, `crates/bevy_math/src/ops.rs:156`, `crates/bevy_math/src/ops.rs:165`, `crates/bevy_math/src/ops.rs:243`, `crates/bevy_math/src/ops.rs:251`, `crates/bevy_math/src/ops.rs:302`, `crates/bevy_math/src/ops.rs:371`, `crates/bevy_math/src/ops.rs:380`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-002 Exact float rounding helpers

The Hearth math ops shall compute rem_euclid(x, y) as Rust std does in the default std build of Bevy (the remainder x mod y, plus the absolute value of y for a negative remainder, so the result is never negative for either sign of y), abs, sqrt correctly rounded, copysign, round with halves away from zero, floor, ceil, fract as x minus its truncation toward zero (so fract keeps the sign of x), squared as one product x times x, and cubed as (x times x) times x with f32 rounding after each product.

#### Scenario: Acceptance

- **GIVEN** the inputs -1.25, 2.5, -2.5 and 3.0, and the pairs (-7, 3), (7, -3) and (-7, -3)
- **WHEN** fract(-1.25), round(2.5), round(-2.5), rem_euclid on each pair, squared(3.0) and cubed(3.0) are computed
- **THEN** the results are -0.25, 3.0, -3.0, then 2.0, 1.0 and 2.0, then 9.0 and 27.0

#### Scenario: Negative divisor follows std, not the no_std libm path

- **GIVEN** the pair (-7, -3)
- **WHEN** rem_euclid is computed
- **THEN** the result is 2.0 (the no_std libm path of Bevy, which adds y rather than its absolute value, would give -4.0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes fract as x minus floor(x)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-002 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/ops.rs:545`, `crates/bevy_math/src/ops.rs:553`, `crates/bevy_math/src/ops.rs:562`, `crates/bevy_math/src/ops.rs:572`, `crates/bevy_math/src/ops.rs:580`, `crates/bevy_math/src/ops.rs:588`, `crates/bevy_math/src/ops.rs:596`, `crates/bevy_math/src/ops.rs:604`, `crates/bevy_math/src/ops.rs:639`, `crates/bevy_math/src/ops.rs:643`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-003 Total order wrapper for floats

The Hearth float order wrapper shall treat NaN as equal to every NaN and less than every non-NaN value, agree with float comparison for every pair that float comparison orders (so 0.0 and -0.0 are equal), hash all NaN bit patterns alike and both zeroes alike, and negate the wrapped value.

#### Scenario: Acceptance

- **GIVEN** wrapped values NaN, -1.0, 0.0, -0.0 and 1.0, and two NaN values with different bit patterns
- **WHEN** they are compared, sorted and hashed
- **THEN** the order is NaN, -1.0, 0.0 (equal to -0.0), 1.0, NaN equals NaN, NaN is less than 0.0 and 0.0 is greater than NaN, 0.0 and -0.0 share one hash, the two NaN values share one hash, and negating the wrapped 1.0 gives the wrapped -1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders NaN above every number
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-003 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/float_ord.rs:29`, `crates/bevy_math/src/float_ord.rs:32`, `crates/bevy_math/src/float_ord.rs:42`, `crates/bevy_math/src/float_ord.rs:58`, `crates/bevy_math/src/float_ord.rs:70`, `crates/bevy_math/src/float_ord.rs:82`, `crates/bevy_math/src/float_ord.rs:98`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-004 Aspect ratio construction and queries

The Hearth aspect ratio shall compute width divided by height from a float width and height or from unsigned pixel counts converted to floats, reject a zero side with the Zero error, else an infinite side with the Infinite error, else a NaN side with the NaN error (checked in that order), offer the 16:9, 4:3 and 21:9 constants, return the ratio and its inverse as 1 divided by the ratio, and report landscape for a ratio above 1, portrait for a ratio below 1 and square only for a ratio of exactly 1.

#### Scenario: Acceptance

- **GIVEN** the sizes 1920 by 1080, 0 by 10, 0 by NaN, infinity by NaN and the pixel counts 1080 by 1080
- **WHEN** try_new or try_from_pixels is called for each and is_landscape and inverse are read on the first
- **THEN** the first ratio is 1.7777778, is_landscape is true, inverse is 0.5625, the second and third return the Zero error, the fourth returns the Infinite error, and the pixel square is_square with neither landscape nor portrait

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a zero height and returns an infinite ratio
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-004 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/aspect_ratio.rs:21`, `crates/bevy_math/src/aspect_ratio.rs:36`, `crates/bevy_math/src/aspect_ratio.rs:47`, `crates/bevy_math/src/aspect_ratio.rs:53`, `crates/bevy_math/src/aspect_ratio.rs:59`, `crates/bevy_math/src/aspect_ratio.rs:65`, `crates/bevy_math/src/aspect_ratio.rs:71`, `crates/bevy_math/src/aspect_ratio.rs:77`, `crates/bevy_math/src/aspect_ratio.rs:93`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-005 Affine transpose packing and reflection matrix

The Hearth math library shall convert a 3D affine transform to and from three 4-vectors holding the rows of its 3 by 3 part each extended by one translation component, return the inverse transpose of the 3 by 3 part (computed from the affine inverse, which Bevy delegates to glam) as its nine elements in column-major order, the first eight packed in two 4-vectors and the ninth (the zz element) returned as a separate float, and build the Householder reflection matrix I minus 2 N N transposed for a caller supplied plane normal N without normalising it.

#### Scenario: Acceptance

- **GIVEN** an affine transform with rotation, scale and translation (1, 2, 3), the pure scale transform diag(2, 4, 8), and the plane normal (0, 1, 0)
- **WHEN** to_transpose then from_transpose is applied, inverse_transpose_3x3 is taken of the scale, and reflection_matrix is built for the normal
- **THEN** the round trip returns the original transform, the packed inverse transpose is ((0.5, 0, 0, 0), (0.25, 0, 0, 0)) with the separate float 0.125, and the reflection maps (1, 2, 3) to (1, -2, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the translation column in to_transpose
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-005 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/affine3.rs:16`, `crates/bevy_math/src/affine3.rs:27`, `crates/bevy_math/src/affine3.rs:37`, `crates/bevy_math/src/mat3.rs:21`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-006 Uniform random construction

Where random sampling is enabled (the rand feature, on by default in Bevy), the Hearth math library shall construct values from a caller supplied random source, giving a 2D direction as (cos theta, sin theta) with theta uniform in the half-open range 0 to 2 pi, a 3D direction (also in its aligned form) as (sin a times c, cos a times c, z) with z uniform in -1 to 1, a uniform in -pi to pi and c the square root of 1 minus z squared, a 2D rotation with angle uniform in the half-open range 0 to 2 pi, and a uniformly random quaternion rotation, with the same seed yielding the same sequence on native and wasm-gc (a Hearth port property; Bevy relies on the rand crate generator).

#### Scenario: Acceptance

- **GIVEN** a seeded random source
- **WHEN** one thousand 2D directions, one thousand 3D directions and one thousand 2D rotations are drawn with from_rng
- **THEN** every direction has length 1 within 1e-5, the mean of the 2D directions and the mean of the 3D directions each have length below 0.1, every rotation is normalized and its as_radians lies in -pi to pi (the angle drawn in 0 to 2 pi is stored only as its sine and cosine, so angles above pi read back negative), and a second run with the same seed gives the same sequence on native and wasm-gc

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws the 2D direction angle from 0 to pi only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-006 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/sampling/standard.rs:42`, `crates/bevy_math/src/sampling/standard.rs:55`, `crates/bevy_math/src/sampling/standard.rs:65`, `crates/bevy_math/src/sampling/standard.rs:79`, `crates/bevy_math/src/sampling/standard.rs:89`, `crates/bevy_math/src/sampling/standard.rs:99`, `crates/bevy_math/src/sampling/standard.rs:107`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
