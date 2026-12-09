# Hearth chromaticities and RGB primaries (bevy_color)

## ADDED Requirements

### Requirement: HFD-051 Chromaticity and RGB primaries

The Hearth color library shall convert a chromaticity to XYZ at luminance 1, provide the D65 and D60 white points and the BT709, BT2020, DISPLAY P3 and ACES CG primaries, and compute the 3 by 3 matrix that converts linear RGB between two sets of primaries so that white maps to white and a round trip is the identity.

#### Scenario: Acceptance

- **GIVEN** the BT709 and BT2020 primaries
- **WHEN** matrix_to is computed both ways and composed
- **THEN** the product is the identity within 1e-5 and the BT709 to BT2020 matrix matches ITU-R BT.2087 within 1e-4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that normalizes the matrix against the D60 white point for BT709
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-051 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/primaries.rs:25`, `crates/bevy_color/src/primaries.rs:34`, `crates/bevy_color/src/primaries.rs:40`, `crates/bevy_color/src/primaries.rs:44`, `crates/bevy_color/src/primaries.rs:49`, `crates/bevy_color/src/primaries.rs:87`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
