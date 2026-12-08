# Multi Target Runtime and C ABI

## ADDED Requirements

### Requirement: WM-017 ABI Version Handshake and Malformed Input Refusal

If a host calls the runtime handshake with an incompatible major ABI version or submits a truncated WAV or binary score payload, then the runtime boundary shall return a typed error code without mutating active engine state.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** valid ABI v1 handshakes, valid PCM16/float32 WAV encoders, and binary WZR3 score round-trips
- **WHEN** the runtime processes valid calls and then malformed major-version and truncated-buffer calls
- **THEN** valid round-trips preserve bit-exact headers and samples while invalid inputs return typed error codes leaving state untouched

#### Scenario: Negative control

- **GIVEN** a truncated 12-byte WAV header is passed to the decoder
- **WHEN** the decoder parses chunk lengths
- **THEN** the decoder returns a typed truncation error instead of panicking or reading past slice bounds

### Requirement: WM-018 Cross Target Native WASM and JS Determinism

When the CLI and library runtime render the same deterministic score across native, wasm-gc, and js targets, the runtime shall produce finite stereo WAV output matching within 1e-4 peak absolute difference.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a deterministic multi-track score rendered on native and js/wasm targets
- **WHEN** each target runs the test harness and compares rendered frame hashes and peak deltas
- **THEN** all targets compile with --deny-warn, pass every test, and match rendered PCM within 1e-4 peak error

#### Scenario: Negative control

- **GIVEN** a target uses non-deterministic unseeded randomness during audio rendering
- **WHEN** repeated renders compare frame-by-frame samples
- **THEN** divergent output trips the determinism assertion

