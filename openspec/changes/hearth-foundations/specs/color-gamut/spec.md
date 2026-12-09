# Hearth chromaticities and RGB primaries (bevy_color)

## ADDED Requirements

### Requirement: HFD-051 Chromaticity and RGB primaries

The Hearth color library shall provide the D65 and D60 white points, convert a chromaticity and luminance Y to XYZ as (xY/y, Y, (1 - x - y)Y/y) with alpha 1, provide the BT709, BT2020, DISPLAY P3 and ACES CG primaries with the Bevy chromaticities, and compute the linear RGB matrix between two primary sets as the inverse destination RGB to XYZ matrix times the source one, each scaled so (1, 1, 1) maps to its own white at Y 1, derived in f64 and rounded to f32, with no white point adaptation.

#### Scenario: Acceptance

- **GIVEN** the D65 chromaticity and the BT709, BT2020, DISPLAY P3 and ACES CG primaries
- **WHEN** D65 is converted to XYZ at luminance 1.0 and 2.0, BT709 matrix_to BT2020 is computed, and src matrix_to dst is composed with dst matrix_to src for every pair of the four sets
- **THEN** D65 at luminance 1.0 is (0.9504559, 1.0, 1.0890578, 1.0) within 1e-6 and its Y at luminance 2.0 is 2.0, the BT709 to BT2020 matrix matches the ITU-R BT.2087 columns (0.6274, 0.0691, 0.0164), (0.3293, 0.9195, 0.0880), (0.0433, 0.0114, 0.8956) within 1e-4, and every round trip is the identity within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that normalizes the BT709 RGB to XYZ matrix against the D60 white point instead of D65
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-051 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/primaries.rs:25`, `crates/bevy_color/src/primaries.rs:34`, `crates/bevy_color/src/primaries.rs:40`, `crates/bevy_color/src/primaries.rs:44`, `crates/bevy_color/src/primaries.rs:49`, `crates/bevy_color/src/primaries.rs:61`, `crates/bevy_color/src/primaries.rs:87`, `crates/bevy_color/src/primaries.rs:103`, `crates/bevy_color/src/primaries.rs:112`, `crates/bevy_color/src/primaries.rs:121`, `crates/bevy_color/src/primaries.rs:130`, `crates/bevy_color/src/primaries.rs:143`, `crates/bevy_color/src/primaries.rs:149`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
