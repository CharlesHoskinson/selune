# Hearth curve abstraction and adaptors (bevy_curve)

## ADDED Requirements

### Requirement: HFD-058 Curve sampling contract

The Hearth curve abstraction shall expose a domain and sample_unchecked, make sample return the sample for parameters in the domain and none for others, clamp the parameter into the domain in sample_clamped, provide checked, unchecked and clamped sample iterators over parameter sequences, and be usable as a type-erased curve object.

#### Scenario: Acceptance

- **GIVEN** a function curve f(t) = 2t over [0, 1] and the same curve used as a type-erased curve object
- **WHEN** sample(0.5), sample(2) and sample_clamped(2) are evaluated on the object, and sample_iter and sample_iter_clamped are run over the parameters -0.5, 0.5 and 1.5
- **THEN** the results are some 1, none and 2, sample_iter yields none, some 1 and none, and sample_iter_clamped yields 0, 1 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a sample outside the domain from sample
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-058 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:359`, `crates/bevy_curve/src/lib.rs:376`, `crates/bevy_curve/src/lib.rs:385`, `crates/bevy_curve/src/lib.rs:391`, `crates/bevy_curve/src/lib.rs:423`, `crates/bevy_curve/src/lib.rs:441`, `crates/bevy_curve/src/lib.rs:454`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-059 Constant and function curves

The Hearth curve library shall build a constant curve that returns a clone of its value at every parameter and a function curve that returns the function of the parameter, each over the domain given at construction and with no clamping in sample_unchecked.

#### Scenario: Acceptance

- **GIVEN** a constant curve of 5 over [0, 1] and a function curve of t squared over [0, 2]
- **WHEN** both are sampled at 0.5 with sample, and the constant curve is sampled at 2 with sample_unchecked and with sample
- **THEN** the results are 5 and 0.25, then 5 and none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that evaluates the function curve at the clamped parameter 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-059 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/adaptors.rs:47`, `crates/bevy_curve/src/adaptors.rs:58`, `crates/bevy_curve/src/adaptors.rs:73`, `crates/bevy_curve/src/adaptors.rs:90`, `crates/bevy_curve/src/adaptors.rs:158`, `crates/bevy_curve/src/adaptors.rs:177`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-060 Map and reparametrize curves

The Hearth curve extension shall map samples through a function on the same domain, reparametrize onto a given domain by sampling the base at a function of the parameter, reparametrize linearly from a bounded new domain onto the bounded base domain or return the linear reparam error for the unbounded one with the base checked first, and reparametrize by a curve over that curve domain, applying chained maps in call order and the outermost reparametrization first.

#### Scenario: Acceptance

- **GIVEN** the curve t over [0, 10] and the curve t over [0, 1]
- **WHEN** the first is reparametrized onto [0, 5] by 2t and then onto [0, 4] by t plus 1 and sampled at 1, the second is mapped by x plus 1 then by 2x and sampled at 0.5, the second is linearly reparametrized onto [0, 10] and sampled at 5, and linear reparametrization onto [0, infinity] is requested
- **THEN** the samples are 4, 3 and 0.5, and the last request returns the target interval unbounded linear reparam error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies chained reparametrization functions in creation order (giving 3 instead of 4)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-060 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:416`, `crates/bevy_curve/src/lib.rs:465`, `crates/bevy_curve/src/lib.rs:507`, `crates/bevy_curve/src/lib.rs:526`, `crates/bevy_curve/src/lib.rs:551`, `crates/bevy_curve/src/adaptors.rs:274`, `crates/bevy_curve/src/adaptors.rs:370`, `crates/bevy_curve/src/adaptors.rs:404`, `crates/bevy_curve/src/adaptors.rs:439`, `crates/bevy_curve/src/lib.rs:978`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-061 Graph and zip curves

The Hearth curve extension shall build a graph curve over the base domain that returns each parameter paired with its sample, and a zip curve over the intersection of two domains that returns the pair of both samples, or the invalid interval error for an empty or single-point intersection.

#### Scenario: Acceptance

- **GIVEN** the curves t over [0, 2] and 3t over [1, 3], and the domains [0, 1] and [1, 2]
- **WHEN** the first two are zipped and sampled at 1.5, the first is graphed and sampled at 0.5, and two curves over [0, 1] and [1, 2] are zipped
- **THEN** the zipped domain is [1, 2] with sample (1.5, 4.5), the graph sample is (0.5, 0.5), and the last zip returns the invalid interval error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the union of the domains for zip
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-061 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:569`, `crates/bevy_curve/src/lib.rs:585`, `crates/bevy_curve/src/adaptors.rs:454`, `crates/bevy_curve/src/adaptors.rs:471`, `crates/bevy_curve/src/adaptors.rs:485`, `crates/bevy_curve/src/adaptors.rs:505`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-062 Chain and continuation curves

The Hearth curve extension shall chain two curves over the first start to the first end plus the second length by sampling the first up to its end and the second at t minus the first end plus the second start, add to the second part of chain_continue the first value at its end minus the second value at its own domain start, so the join has no jump, and return the chain error for a first curve with an infinite end or a second with an infinite start.

#### Scenario: Acceptance

- **GIVEN** the curves t over [0, 1] and t over [2, 3]
- **WHEN** they are chained and continued and both are sampled at 1 and at 1.5
- **THEN** the domain of both is [0, 2], the chain gives 1 and 2.5, and the continuation gives 1 and 1.5 since its offset is 1 minus the second curve at its start 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that samples the second curve at the unshifted parameter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-062 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:606`, `crates/bevy_curve/src/lib.rs:730`, `crates/bevy_curve/src/adaptors.rs:541`, `crates/bevy_curve/src/adaptors.rs:552`, `crates/bevy_curve/src/adaptors.rs:807`, `crates/bevy_curve/src/adaptors.rs:818`, `crates/bevy_curve/src/lib.rs:1022`.

Deviation from Bevy v0.20.1: chain_continue computes its offset from the second curve sampled at the first curve domain start, which contradicts its doc that the second curve is translated so its start sample coincides with the first curve end sample; Hearth samples the second curve at its own domain start, citing crates/bevy_curve/src/lib.rs:743.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-063 Reverse repeat and ping pong curves

The Hearth curve extension shall sample reverse at end minus (t minus start), repeat a bounded curve count more times and forever over the whole line by sampling at start plus the euclidean remainder of t minus start by the length with nonzero whole multiples at the end, mirror ping pong at the end over twice the length, and return the reverse or repeat error for an unbounded domain and the ping pong error for an infinite end.

#### Scenario: Acceptance

- **GIVEN** the curve t over [0, 1]
- **WHEN** reverse, repeat(1), forever and ping_pong are sampled at 0.25, 1.25, -0.75 and 1.25, repeat(1) at 2 and 2.5, and forever at -1
- **THEN** the samples are 0.75, 0.25, 0.25 and 0.75, then 1 and none, then 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps the ping pong parameter t past the end to t minus the length instead of mirroring it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-063 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:631`, `crates/bevy_curve/src/lib.rs:655`, `crates/bevy_curve/src/lib.rs:688`, `crates/bevy_curve/src/lib.rs:705`, `crates/bevy_curve/src/adaptors.rs:595`, `crates/bevy_curve/src/adaptors.rs:638`, `crates/bevy_curve/src/adaptors.rs:649`, `crates/bevy_curve/src/adaptors.rs:697`, `crates/bevy_curve/src/adaptors.rs:708`, `crates/bevy_curve/src/adaptors.rs:747`, `crates/bevy_curve/src/adaptors.rs:758`, `crates/bevy_curve/src/lib.rs:992`, `crates/bevy_curve/src/lib.rs:1002`, `crates/bevy_curve/src/lib.rs:1012`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-064 Curve resampling

The Hearth curve resample extension shall build an interpolating sample curve from segments plus 1 evenly spaced samples, or for uneven resampling from the sorted, deduplicated, finite in-domain times over the first to last time, and return the not enough samples error with the count for fewer than two samples or times, checked before boundedness, and the unbounded domain error for even resampling of an unbounded domain.

#### Scenario: Acceptance

- **GIVEN** the curve t squared over [0, 1]
- **WHEN** resample_auto(2), uneven resampling at 1, 0.5, 0, 0.5, 2 and NaN, resample_auto(0) and uneven resampling at 0.5, 0.5 and 2 are built, and the two successful curves are sampled at 0.25
- **THEN** both successful curves have domain [0, 1] and return 0.125 by linear interpolation of 0 and 0.25, and the other two return the not enough samples error with count 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts one sample and returns a constant curve
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-064 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/lib.rs:759`, `crates/bevy_curve/src/lib.rs:819`, `crates/bevy_curve/src/lib.rs:843`, `crates/bevy_curve/src/lib.rs:872`, `crates/bevy_curve/src/lib.rs:905`, `crates/bevy_curve/src/lib.rs:947`, `crates/bevy_curve/src/lib.rs:1036`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-065 Iterable curves

The Hearth iterable curve abstraction shall sample a curve of sequences as an iterator over the elements, return the iterator from sample_iter for parameters in the domain and none for others, clamp the parameter into the domain in sample_iter_clamped, and yield the sequence elements for a constant curve of a sequence.

#### Scenario: Acceptance

- **GIVEN** a constant curve of the sequence [1, 2, 3] over [0, 1] used as an iterable curve
- **WHEN** sample_iter(0.5), sample_iter(2) and sample_iter_clamped(2) are taken
- **THEN** the first yields 1, 2 and 3, the second is none, and the third yields 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns an iterator from sample_iter for a parameter outside the domain
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-065 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/iterable.rs:14`, `crates/bevy_curve/src/iterable.rs:29`, `crates/bevy_curve/src/iterable.rs:36`, `crates/bevy_curve/src/iterable.rs:54`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
