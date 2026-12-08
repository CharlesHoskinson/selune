# Formal Verification and Spectral Audio QA

## ADDED Requirements

### Requirement: WM-023 Dual Prelude Verified Kernel Safety

The formally verified audio math kernel shall satisfy its rational bounds, circular delay index safety, finite-clamp ceiling, and ADAA midpoint contracts under both mathematical-integer and machine-integer moon prove preludes.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** production math/index/ceiling/ADAA helper functions in src/verify with moon prove where contracts
- **WHEN** moon prove discharges all goals under both default and prelude_proof_machine_int preludes
- **THEN** every goal discharges under both preludes with zero sorry while negative controls fail

#### Scenario: Negative control

- **GIVEN** a negative-control contract removes the positive-capacity precondition on ring-buffer indexing
- **WHEN** moon prove runs on the broken contract
- **THEN** the solver rejects the unguarded contract with a counterexample

### Requirement: WM-024 Automated FFT Spectral and Showcase Audio QA

When the audio QA harness evaluates any rendered showcase WAV file, the audio QA harness shall verify zero NaN or infinite samples, peak amplitude at or below -0.5 dBFS, DC offset below 0.01, and non-silent musical energy.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** rendered 48 kHz stereo showcase WAV files exercising synths, physical models, ZDF filters, and FDN reverb
- **WHEN** the FFT and waveform QA harness computes sample peaks, 4x true peaks, DC mean, RMS, and spectral centroid
- **THEN** every showcase WAV reports 0 non-finite samples, true peak <= -0.5 dBFS, |DC| < 0.01, and RMS in [-30, -6] dBFS

#### Scenario: Negative control

- **GIVEN** a corrupted buffer injects a NaN sample or +3 dBFS hard-clipped DC bias
- **WHEN** the QA harness inspects the corrupted buffer
- **THEN** the QA harness returns verdict failed naming the exact defect

