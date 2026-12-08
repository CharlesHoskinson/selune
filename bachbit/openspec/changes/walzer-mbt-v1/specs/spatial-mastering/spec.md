# Spatial FX FDN Reverb and Mastering

## ADDED Requirements

### Requirement: WM-013 Orthogonal FDN Reverb Decay and Delay Bounds

While the Hadamard FDN reverberator and orbit delay line process audio blocks with finite RT60 settings, the spatial FX engine shall keep every circular buffer index strictly below buffer capacity and decay tail energy asymptotically toward zero.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** an 8-line Hadamard FDN reverb with RT60 in [0.2, 8.0] seconds and tempo-synced stereo delay
- **WHEN** an impulse excites the FDN and delay lines for 96000 frames
- **THEN** all ring-buffer reads and writes stay in bounds, all samples remain finite, and late tail RMS decays monotonically

#### Scenario: Negative control

- **GIVEN** a feedback matrix with spectral radius > 1.0 replaces the normalized Hadamard matrix
- **WHEN** the decay check measures RMS across consecutive 0.5-second windows
- **THEN** growing tail energy fails the asymptotic decay assertion

### Requirement: WM-014 True Peak Lookahead Mastering Limiter Ceiling

While the mastering limiter operates in true-peak brickwall mode with a configured ceiling in dBFS, the mastering limiter shall keep every stereo output sample and 4x oversampled inter-sample peak at or below the configured linear ceiling.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** hot +6 dBFS multitone and transient signals routed into the mastering stage at ceiling -1.0 dBFS
- **WHEN** the lookahead limiter processes 8192 stereo frames and measures both sample peak and 4x oversampled peak
- **THEN** post-warmup sample peaks and 4x interpolated true peaks remain at or below the -1.0 dBFS linear ceiling (0.8913)

#### Scenario: Negative control

- **GIVEN** a bypassed or non-lookahead clipper receives a 45-degree-shifted Nyquist/4 sine wave
- **WHEN** the 4x true-peak detector evaluates inter-sample overshoot
- **THEN** the unguarded clipper exceeds the configured ceiling and fails the test

