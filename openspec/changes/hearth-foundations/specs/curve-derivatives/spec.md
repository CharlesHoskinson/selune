# Hearth curve derivatives (bevy_curve)

## ADDED Requirements

### Requirement: HFD-074 Curves with derivatives

The Hearth curve library shall sample first or first and second derivatives with each value in checked, unchecked and clamped forms, wrap such a curve as a curve of values with derivatives, and propagate derivatives as zero for constant curves, from the sampled part for chain, continuation, repeat and forever, with the first derivative negated for reverse and the mirrored ping pong part, as pairs for zip, as the pairs of 1 with the derivative and 0 with the second derivative for graph, and by the chain rule for linear and curve reparametrization.

#### Scenario: Acceptance

- **GIVEN** the curve t squared over [0, 1] with derivative 2t and second derivative 2
- **WHEN** it is reversed and sampled with two derivatives at 0.25, and it is linearly reparametrized onto [0, 2] and sampled with two derivatives at 1
- **THEN** the reverse gives value 0.5625, derivative -1.5 and second derivative 2, and the reparametrization gives value 0.25, derivative 0.5 and second derivative 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the derivative sign unchanged when reversing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-074 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/derivatives/mod.rs:38`, `crates/bevy_curve/src/derivatives/mod.rs:52`, `crates/bevy_curve/src/derivatives/mod.rs:69`, `crates/bevy_curve/src/derivatives/mod.rs:83`, `crates/bevy_curve/src/derivatives/mod.rs:116`, `crates/bevy_curve/src/derivatives/mod.rs:130`, `crates/bevy_curve/src/derivatives/mod.rs:153`, `crates/bevy_curve/src/derivatives/mod.rs:164`, `crates/bevy_curve/src/derivatives/mod.rs:186`, `crates/bevy_curve/src/derivatives/mod.rs:197`, `crates/bevy_curve/src/derivatives/mod.rs:215`, `crates/bevy_curve/src/derivatives/mod.rs:225`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:20`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:49`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:87`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:128`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:152`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:176`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:220`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:261`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:293`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:311`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:337`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:366`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:403`, `crates/bevy_curve/src/derivatives/adaptor_impls.rs:431`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
