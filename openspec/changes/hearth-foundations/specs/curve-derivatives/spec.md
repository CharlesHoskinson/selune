# Hearth curve derivatives (bevy_curve)

## ADDED Requirements

### Requirement: HFD-074 Curves with derivatives

The Hearth curve library shall let a curve report its first derivative, or first and second derivatives, alongside each sample, wrap a derivative-sampling curve as a curve of values with derivatives, and propagate derivatives through the constant, chain, continuation, repeat, forever, ping pong, zip, graph, reverse and reparametrized adaptors by the chain rule.

#### Scenario: Acceptance

- **GIVEN** the curve t squared over [0, 1] with derivative 2t
- **WHEN** it is reversed and sampled with derivative at 0.25
- **THEN** the value is 0.5625 and the derivative is -1.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the derivative sign unchanged when reversing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-074 fails

Source: Bevy v0.20.1 `crates/bevy_curve/src/derivatives/mod.rs:38`, `crates/bevy_curve/src/derivatives/mod.rs:52`, `crates/bevy_curve/src/derivatives/mod.rs:69`, `crates/bevy_curve/src/derivatives/mod.rs:116`, `crates/bevy_curve/src/derivatives/mod.rs:153`, `crates/bevy_curve/src/derivatives/mod.rs:186`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
