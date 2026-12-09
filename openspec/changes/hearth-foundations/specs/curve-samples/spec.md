# Hearth sample cores and sample curves (bevy_curve)

## ADDED Requirements

### Requirement: HFD-066 Interpolation datum

The Hearth interpolation datum shall describe a sample lookup as exact at one sample, before the first sample, after the last sample, or between two samples with a parameter between 0 and 1, and map the stored values with a function while keeping the case.

#### Scenario: Acceptance

- **GIVEN** an even core over [0, 2] with samples 0, 10 and 20
- **WHEN** the datum at 1.5 is taken and mapped by doubling
- **THEN** the datum is between 10 and 20 at 0.5, mapped to between 20 and 40 at 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the parameter 1.5 instead of 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-066 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:26`, `crates/bevy_curve/src/cores.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-067 Even core sampling

The Hearth even core shall place its samples evenly over its domain, clamp parameters outside the domain, interpolate between the neighbouring samples with the supplied interpolation, and return the matching error for fewer than two samples or an unbounded domain.

#### Scenario: Acceptance

- **GIVEN** an even core over [0, 1] with samples 0, 10 and 20, and one built from one sample
- **WHEN** sample_interp is taken at 0.75 and 2 and the second core is built
- **THEN** the samples give 15 and 20, and the second build returns the not enough samples error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats the last sample as unreachable at the domain end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-067 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:123`, `crates/bevy_curve/src/cores.rs:141`, `crates/bevy_curve/src/cores.rs:161`, `crates/bevy_curve/src/cores.rs:180`, `crates/bevy_curve/src/cores.rs:191`, `crates/bevy_curve/src/cores.rs:212`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-068 Uneven core sampling

The Hearth uneven core shall sort its samples by time, drop samples with non-finite or duplicate times, interpolate by binary search, map sample times through a function, and return the not enough samples error for fewer than two finite sample times.

#### Scenario: Acceptance

- **GIVEN** samples at times 2, 0 and 1 with values 20, 0 and 10, and a NaN time
- **WHEN** the core is built and sampled at 1.5
- **THEN** the domain is [0, 2] and the sample is 15

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the samples in insertion order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-068 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:327`, `crates/bevy_curve/src/cores.rs:345`, `crates/bevy_curve/src/cores.rs:361`, `crates/bevy_curve/src/cores.rs:388`, `crates/bevy_curve/src/cores.rs:401`, `crates/bevy_curve/src/cores.rs:422`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-069 Chunked uneven core sampling

The Hearth chunked uneven core shall return the chunk of width values interpolated between the neighbouring times, and return the matching error for width 0, fewer than two times, a value count other than times times width, or a value length not divisible by the time count.

#### Scenario: Acceptance

- **GIVEN** times 0 and 1, width 2 and values [0, 0, 10, 20]
- **WHEN** sample_interp is taken at 0.5 and a core with 3 values is built
- **THEN** the interpolated chunk is [5, 10] and the second build returns the wrong value count error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates only the first value of each chunk
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-069 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:468`, `crates/bevy_curve/src/cores.rs:486`, `crates/bevy_curve/src/cores.rs:530`, `crates/bevy_curve/src/cores.rs:577`, `crates/bevy_curve/src/cores.rs:611`, `crates/bevy_curve/src/cores.rs:619`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-070 Sample curves

The Hearth sample curves shall build evenly and unevenly spaced curves from samples with an explicit interpolation function or with the automatic interpolation of the sample type, apply the matching core errors, sample through the core, and map the sample times of uneven curves.

#### Scenario: Acceptance

- **GIVEN** an uneven sample auto curve with times 0, 1, 3 and values 0, 1, 3
- **WHEN** it is sampled at 2 and its times are mapped by doubling
- **THEN** the sample is 2 and the mapped domain is [0, 6]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the first value instead of interpolating
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-070 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/sample_curves.rs:30`, `crates/bevy_curve/src/sample_curves.rs:118`, `crates/bevy_curve/src/sample_curves.rs:140`, `crates/bevy_curve/src/sample_curves.rs:170`, `crates/bevy_curve/src/sample_curves.rs:190`, `crates/bevy_curve/src/sample_curves.rs:279`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
