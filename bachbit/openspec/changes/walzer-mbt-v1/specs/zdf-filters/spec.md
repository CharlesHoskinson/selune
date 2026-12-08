# Zero Delay Feedback Filters

## ADDED Requirements

### Requirement: WM-011 ZDF Filter Finite Input and Subnormal Flush

If a ZDF filter receives a non-finite input sample or cutoff modulation value, then the ZDF filter engine shall substitute a finite clamped value and flush integrator states below 1e-18 to exact 0.0 after each block.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** TPT/ZDF SVF, 4-pole nonlinear transistor ladder, Sallen-Key, and parallel formant filter banks
- **WHEN** the filter engine processes impulse, audio-rate cutoff sweep, and injected NaN/Inf inputs
- **THEN** outputs remain finite, integrator states below 1e-18 flush to exact 0.0, and unit-impulse audio-rate sweeps remain bounded

#### Scenario: Negative control

- **GIVEN** a filter skips NaN sanitization on an injected NaN input sample
- **WHEN** the poison-sample test propagates 16 subsequent zeros through the filter
- **THEN** the unsanitized state remains NaN and fails the finite-output gate

### Requirement: WM-012 DC Blocker Attenuation

The ZDF DC blocker shall attenuate 0 Hz steady-state input by at least 80 dB with magnitude gain at most 1.0 up to Nyquist.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a constant +1.0 DC input routed to the ZDF DC blocker at 48 kHz
- **WHEN** the DC blocker processes 48000 samples
- **THEN** tail amplitude drops below 1e-4 (-80 dB) and passband magnitude gain stays at most 1.0 up to Nyquist

#### Scenario: Negative control

- **GIVEN** a broken DC blocker with feedback pole set to 1.0
- **WHEN** the DC attenuation test evaluates steady-state DC rejection
- **THEN** DC passes unattenuated and fails the 80 dB threshold

### Requirement: WM-025 Nonlinear Ladder Self Oscillation

While the nonlinear 4-pole ladder filter operates at resonance 4.0 with zero external input after impulse excitation, the nonlinear 4-pole ladder filter shall sustain bounded self-oscillation with peak magnitude between 0.1 and 2.0.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a unit impulse into the nonlinear 4-pole transistor ladder at resonance k=4.0
- **WHEN** the ladder filter runs for 48000 frames at 48 kHz with zero further input
- **THEN** tail peak magnitude stays bounded inside [0.1, 2.0]

#### Scenario: Negative control

- **GIVEN** a linear ladder omitting saturating tanh feedback at k=4.2
- **WHEN** the self-oscillation test runs 48000 frames after an impulse
- **THEN** the unsaturated ladder exceeds 2.0 magnitude and trips the boundedness check
