# Anti Aliased Oscillators and Synthesis

## ADDED Requirements

### Requirement: WM-007 Band Limited PolyBLEP and JP8000 Supersaw

When the oscillator bank synthesizes sawtooth, pulse, triangle, or JP-8000 supersaw waveforms at any pitch up to 0.45 times the sample rate, the oscillator bank shall emit exclusively finite samples with PolyBLEP or PolyBLAMP discontinuity correction applied.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** sawtooth, pulse, triangle, TZFM, and 7-voice JP-8000 supersaw oscillators at 48 kHz
- **WHEN** the oscillator bank renders 4096 frames across low and high pitches including negative TZFM phase increments
- **THEN** every output sample is finite and high-frequency aliasing energy stays at least 20 dB below naive non-BLEP oscillators

#### Scenario: Negative control

- **GIVEN** a naive sawtooth oscillator omits PolyBLEP residual correction at 4 kHz
- **WHEN** the spectral comparison measures alias spur energy against the PolyBLEP oscillator
- **THEN** the naive oscillator fails the aliasing attenuation threshold

### Requirement: WM-008 ADAA Waveshaper Ill Conditioning Guard

If consecutive input samples to the ADAA waveshaper differ by less than 1e-6, then the ADAA waveshaper shall evaluate the analytical midpoint transfer function without dividing by the sample difference.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** constant DC segments, tiny-step ramps with |dx| < 1e-6, and full-scale sine sweeps
- **WHEN** the ADAA waveshaper processes each input sequence
- **THEN** every output sample stays finite, continuous, and bounded within [-1.0, 1.0] for tanh saturation

#### Scenario: Negative control

- **GIVEN** an unguarded ADAA implementation divides directly by (x_n - x_{n-1}) on repeated samples
- **WHEN** the constant-input test feeds identical consecutive samples
- **THEN** the unguarded formula yields NaN and fails finite-output verification

