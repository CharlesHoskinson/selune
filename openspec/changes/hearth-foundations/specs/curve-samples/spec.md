# Hearth sample cores and sample curves (bevy_curve)

## ADDED Requirements

### Requirement: HFD-066 Interpolation datum

The Hearth interpolation datum shall describe a sample lookup as exact at one sample, off the left tail holding the first sample, off the right tail holding the last sample, or between two samples with an interpolation parameter, and support mapping a function over every held value while keeping the case and leaving the parameter unchanged.

#### Scenario: Acceptance

- **GIVEN** an even core over [0, 2] with samples 0, 10 and 20
- **WHEN** the datum at 1.5 is taken and mapped by doubling
- **THEN** the datum is between 10 and 20 at parameter 0.5, and the mapped datum is between 20 and 40 at parameter 0.5

#### Scenario: Tails and exact hits

- **GIVEN** an uneven core with times 0 and 1 and values 0 and 10
- **WHEN** the data at -1, 1 and 5 are taken and mapped by doubling
- **THEN** they are left tail 0, exact 20 and right tail 20 after mapping

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the parameter 1.5 instead of 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-066 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:26`, `crates/bevy_curve/src/cores.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-067 Even core sampling

The Hearth even core shall reject fewer than two samples (checked first) and an unbounded domain with the matching error, space the samples evenly over the domain with the outer samples at its ends, return the end sample for parameters at or beyond either domain end, and otherwise interpolate between the neighbouring samples with the supplied interpolation, reporting a between datum (never exact) and sample times in the timed lookup, and report a NaN query as between the first two samples with a NaN parameter.

#### Scenario: Acceptance

- **GIVEN** an even core over [0, 1] with samples 0, 10 and 20 sampled with linear interpolation, and a core built from one sample
- **WHEN** the core is sampled at 0.75, 2 and -1, sample_interp is taken at 0.5 and at NaN, and the second core is built
- **THEN** the samples are 15, 20 and 0, the datum at 0.5 is between 10 and 20 at parameter 0, the datum at NaN is between 0 and 10 with a NaN parameter, and the second build returns the not enough samples error with 1 sample

#### Scenario: Bevy even_sample_interp test

- **GIVEN** an even core over [0, 1] with the 11 samples 0 to 10
- **WHEN** sample_interp is taken at -1, 0, 1, 2, 0.05, 0.33 and 0.78
- **THEN** the data are left tail, left tail, right tail, right tail, between 0 and 1 at 0.5, between 3 and 4 at 0.3 and between 7 and 8 at 0.8, each parameter within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats the last sample as unreachable at the domain end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-067 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:123`, `crates/bevy_curve/src/cores.rs:141`, `crates/bevy_curve/src/cores.rs:161`, `crates/bevy_curve/src/cores.rs:180`, `crates/bevy_curve/src/cores.rs:191`, `crates/bevy_curve/src/cores.rs:212`, `crates/bevy_curve/src/cores.rs:220`, `crates/bevy_curve/src/cores.rs:239`.

Known Bevy quirk: a NaN query fails both tail tests and the float to index cast saturates to 0, so the datum is between the first two samples with a NaN parameter, crates/bevy_curve/src/cores.rs:252.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-068 Uneven core sampling

The Hearth uneven core shall drop non-finite sample times, sort by time, keep one sample per distinct time, return the not enough samples error with the remaining count below two, report the domain from the first to the last time, locate a query by binary search as exact, left tail, right tail or between with parameter (t - t0) / (t1 - t0) (with the timed lookup adding sample times), sample by interpolating between neighbours with the supplied function, report a NaN query as between the first two samples with a NaN parameter instead of failing, and re-sort and deduplicate the times mapped through a function.

#### Scenario: Acceptance

- **GIVEN** timed samples (2, 20), (0, 0), (1, 10) and (NaN, 99) sampled with linear interpolation
- **WHEN** the core is built, sampled at 1.5, and sample_interp is taken at 1
- **THEN** the domain is [0, 2], the sample is 15 and the datum is exact 10

#### Scenario: Errors and time mapping

- **GIVEN** timed samples (0, 1), (NaN, 2) and (infinity, 3), and the core of the acceptance scenario
- **WHEN** the first core is built, sample_interp is taken at NaN on the second, and the second has its times mapped by negation
- **THEN** the first build returns the not enough samples error with 1 sample, the NaN lookup is between 0 and 10 with a NaN parameter, and the mapped core has times -2, -1 and 0 with values 20, 10 and 0

#### Scenario: Bevy uneven_sample_interp test

- **GIVEN** the core with times 0, 1, 2, 4 and 8 and values 0, 3, 9, 10 and -5
- **WHEN** sample_interp is taken at -1, 0, 8, 9, 0.5, 2.5, 7, 2 and 4
- **THEN** the data are left tail, exact 0, exact -5, right tail, between 0 and 3 at 0.5, between 9 and 10 at 0.25, between 10 and -5 at 0.75, exact 9 and exact 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the samples in insertion order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-068 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:327`, `crates/bevy_curve/src/cores.rs:345`, `crates/bevy_curve/src/cores.rs:361`, `crates/bevy_curve/src/cores.rs:388`, `crates/bevy_curve/src/cores.rs:401`, `crates/bevy_curve/src/cores.rs:422`, `crates/bevy_curve/src/cores.rs:430`, `crates/bevy_curve/src/cores.rs:444`, `crates/bevy_curve/src/cores.rs:675`.

Deviation from Bevy v0.20.1: uneven_interp panics on a NaN query through partial_cmp unwrap, which terminates the process and contradicts its doc that names only NaN in times as a panic cause; Hearth returns a between datum of the first two samples with a NaN parameter, matching the even core NaN path at crates/bevy_curve/src/cores.rs:245, citing crates/bevy_curve/src/cores.rs:676.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-069 Chunked uneven core sampling

The Hearth chunked uneven core shall drop non-finite times, sort and deduplicate the rest, report the domain from the first to the last time and the width as values per time, keep the values in their given order without moving or dropping them with the times, return lookups (plain and timed) as an interpolation datum over the width-sized value chunks without interpolating them, report a NaN query as between the first two chunks with a NaN parameter, and fail with the zero width, not enough samples and mismatched lengths errors in that order, or with inferred width the not enough samples, non-divisible lengths and zero width (no values) errors in that order.

#### Scenario: Acceptance

- **GIVEN** times 0, 2 and 8, width 2 and values 0, 1, 2, 3, 4 and 5
- **WHEN** sample_interp is taken at -1, 0, 1, 2, 3, 10 and NaN, and a core with times 0 and 1, width 2 and 3 values is built
- **THEN** the data are left tail, exact [0, 1], between [0, 1] and [2, 3] at 0.5, exact [2, 3], between [2, 3] and [4, 5] at 1/6 within 1e-6, right tail and between [0, 1] and [2, 3] with a NaN parameter, and the second build returns the mismatched lengths error expecting 4 and given 3

#### Scenario: Width inference

- **GIVEN** times 0 and 1
- **WHEN** new_width_inferred is called with 6 values, with 3 values and with no values
- **THEN** the first core has width 3, the second returns the non-divisible lengths error and the third returns the zero width error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns only the first value of each chunk
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-069 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/cores.rs:468`, `crates/bevy_curve/src/cores.rs:486`, `crates/bevy_curve/src/cores.rs:530`, `crates/bevy_curve/src/cores.rs:577`, `crates/bevy_curve/src/cores.rs:611`, `crates/bevy_curve/src/cores.rs:619`, `crates/bevy_curve/src/cores.rs:630`, `crates/bevy_curve/src/cores.rs:638`, `crates/bevy_curve/src/cores.rs:675`.

Deviation from Bevy v0.20.1: lookups go through uneven_interp, which panics on a NaN query and so terminates the process, contrary to its doc; Hearth returns a between datum of the first two chunks with a NaN parameter, citing crates/bevy_curve/src/cores.rs:676.

Known Bevy quirk: the times are filtered, sorted and deduplicated without moving the values, so unsorted or duplicate input times pair chunks with the wrong times, crates/bevy_curve/src/cores.rs:542.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-070 Sample curves

The Hearth sample curves shall build evenly spaced curves over a domain and unevenly spaced curves from timed samples, each with an explicit interpolation function or with the stable interpolation of the sample type, return the matching core error on construction, take their domain from the core, sample through the core so that parameters outside the domain give the end samples, and for uneven curves map the sample times through a function with re-sorting.

#### Scenario: Acceptance

- **GIVEN** an uneven sample auto curve with times 0, 1 and 3 and values 0, 1 and 3
- **WHEN** it is sampled at 2 and its times are mapped by doubling
- **THEN** the sample is 2 and the mapped domain is [0, 6]

#### Scenario: Explicit interpolation and errors

- **GIVEN** an even sample curve over [0, 1] with samples 0, 1 and 2 and a linear interpolation function
- **WHEN** it is sampled clamped at 0.25 and at 5, and curves are built from one even sample and from one timed sample
- **THEN** the samples are 0.5 and 2, and the builds return the even and uneven not enough samples errors

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the first value instead of interpolating
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-070 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/sample_curves.rs:30`, `crates/bevy_curve/src/sample_curves.rs:99`, `crates/bevy_curve/src/sample_curves.rs:118`, `crates/bevy_curve/src/sample_curves.rs:140`, `crates/bevy_curve/src/sample_curves.rs:154`, `crates/bevy_curve/src/sample_curves.rs:170`, `crates/bevy_curve/src/sample_curves.rs:190`, `crates/bevy_curve/src/sample_curves.rs:259`, `crates/bevy_curve/src/sample_curves.rs:279`, `crates/bevy_curve/src/sample_curves.rs:300`, `crates/bevy_curve/src/sample_curves.rs:315`, `crates/bevy_curve/src/sample_curves.rs:329`, `crates/bevy_curve/src/sample_curves.rs:346`, `crates/bevy_curve/src/sample_curves.rs:360`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
