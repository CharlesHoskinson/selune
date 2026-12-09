# Hearth curve abstraction and adaptors (bevy_curve)

## ADDED Requirements

### Requirement: HFD-058 Curve sampling contract

The Hearth curve abstraction shall expose a domain interval and sample_unchecked, return a sample only for parameters inside the domain from sample, clamp the parameter into the domain in sample_clamped, and be usable as a type-erased curve object.

#### Scenario: Acceptance

- **GIVEN** a function curve f(t) = 2t over [0, 1]
- **WHEN** sample(0.5), sample(2) and sample_clamped(2) are evaluated
- **THEN** the results are some 1, none and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a sample outside the domain from sample
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-058 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:359`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-059 Constant and function curves

The Hearth curve library shall build a constant curve that returns one value over its domain and a function curve that returns the value of a function of the parameter over its domain.

#### Scenario: Acceptance

- **GIVEN** a constant curve of 5 over [0, 1] and a function curve of t squared over [0, 2]
- **WHEN** both are sampled at 0.5
- **THEN** the results are 5 and 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that evaluates the function curve at the clamped parameter 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-059 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:47`, `crates/bevy_curve/src/adaptors.rs:58`, `crates/bevy_curve/src/adaptors.rs:90`, `crates/bevy_curve/src/adaptors.rs:158`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-060 Map and reparametrize curves

The Hearth curve extension shall map sample values through a function, reparametrize by a function onto a new domain, reparametrize linearly onto a bounded target domain with the linear reparam error for an unbounded source or target domain, and reparametrize by another curve, composing in the stated order.

#### Scenario: Acceptance

- **GIVEN** the curve t over [0, 1]
- **WHEN** it is mapped by 2t plus 1 and linearly reparametrized onto [0, 10], then sampled at 5
- **THEN** the sample is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the map before the reparametrization when sampling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-060 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:192`, `crates/bevy_curve/src/adaptors.rs:289`, `crates/bevy_curve/src/adaptors.rs:384`, `crates/bevy_curve/src/adaptors.rs:420`, `crates/bevy_curve/src/lib.rs:416`, `crates/bevy_curve/src/lib.rs:978`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-061 Graph and zip curves

The Hearth curve extension shall build a graph curve that returns each parameter paired with its sample, and a zip curve over the intersection of two domains that returns the pair of both samples, with the invalid interval error for domains that do not overlap.

#### Scenario: Acceptance

- **GIVEN** the curves t over [0, 2] and 3t over [1, 3]
- **WHEN** they are zipped and sampled at 1.5
- **THEN** the zipped domain is [1, 2] and the sample is (1.5, 4.5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the union of the domains for zip
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-061 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:454`, `crates/bevy_curve/src/adaptors.rs:485`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-062 Chain and continuation curves

The Hearth curve extension shall chain two curves by playing the first and then the second shifted to start at the end of the first, offset the second curve in chain_continue so it starts at the last value of the first, and return the chain error for a first curve with an infinite end or a second curve with an infinite start.

#### Scenario: Acceptance

- **GIVEN** the curves t over [0, 1] and t over [0, 1]
- **WHEN** they are chained and continued and both are sampled at 1.5
- **THEN** the chain gives 0.5 and the continuation gives 1.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts the second curve at its own domain start without shifting
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-062 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:527`, `crates/bevy_curve/src/adaptors.rs:790`, `crates/bevy_curve/src/lib.rs:1022`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-063 Reverse repeat and ping pong curves

The Hearth curve extension shall sample backwards for reverse, play the curve n plus 1 times for repeat, repeat over the whole line for forever and play forward then backward for ping pong, and return the matching reverse, repeat or ping pong error for a domain that is unbounded at the needed end.

#### Scenario: Acceptance

- **GIVEN** the curve t over [0, 1]
- **WHEN** reverse, repeat(1), forever and ping_pong are sampled at 0.25, 1.25, -0.75 and 1.25
- **THEN** the samples are 0.75, 0.25, 0.25 and 0.75

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reverses the ping pong half without mirroring the parameter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-063 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:578`, `crates/bevy_curve/src/adaptors.rs:620`, `crates/bevy_curve/src/adaptors.rs:680`, `crates/bevy_curve/src/adaptors.rs:735`, `crates/bevy_curve/src/lib.rs:992`, `crates/bevy_curve/src/lib.rs:1002`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-064 Curve resampling

The Hearth curve resample extension shall sample a curve at evenly or explicitly given parameters and build a sample curve that interpolates those samples, and return the resampling error for fewer than two unique sample points or an unbounded domain.

#### Scenario: Acceptance

- **GIVEN** the curve t squared over [0, 1]
- **WHEN** resample_auto with 2 segments and uneven resampling at 0, 0.5 and 1 are built and sampled at 0.25
- **THEN** both resampled curves return 0.125 by linear interpolation of 0 and 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts one sample and returns a constant curve
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-064 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:819`, `crates/bevy_curve/src/lib.rs:1036`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-065 Iterable curves

The Hearth iterable curve abstraction shall sample a curve whose values are sequences, return an iterator over the interpolated elements at a parameter, and clamp the parameter into the domain for the clamped variant.

#### Scenario: Acceptance

- **GIVEN** an iterable curve built from two samples [0, 0] and [2, 4] over [0, 1]
- **WHEN** it is sampled at 0.5
- **THEN** the iterator yields 1 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields the elements of the first sample only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-065 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/iterable.rs:14`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
