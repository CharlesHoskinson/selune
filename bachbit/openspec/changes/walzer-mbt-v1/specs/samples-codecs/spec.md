# Sample Engine Codecs and Loudness

## ADDED Requirements

### Requirement: WM-021 Multisample Zone Selection and Loop Wrapped Resampling

When a note event targets a multisample instrument or plays above base pitch across a sustain loop boundary, the sample engine shall select all matching key-velocity zones and wrap windowed-sinc resampler taps modulo the loop length.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a multi-zone instrument with overlapping key/velocity layers and a looping PCM sample played +12 semitones
- **WHEN** the sample engine maps zones and renders across the loop wrap boundary
- **THEN** matching zones return equal-power crossfade gains and loop-wrapped resampling introduces no index panic or splice discontinuity

#### Scenario: Negative control

- **GIVEN** a naive resampler clamps tap indices at loop_end instead of wrapping modulo loop_len
- **WHEN** the periodic sine loop test measures wrap-boundary discontinuity
- **THEN** clamped taps create a spike exceeding discontinuity tolerance and fail

### Requirement: WM-022 Zero Dependency Procedural Fallback and BS1770 Loudness

If a referenced sample asset is absent at render time, then the sample engine shall route the event to a class-matched procedural fallback synthesizer and report integrated BS.1770-4 loudness in LUFS alongside 4x true peak.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** drum, bass, piano, and pad events referencing unloaded asset IDs plus a -18 dBFS 1 kHz stereo reference tone
- **WHEN** the fallback router synthesizes the missing assets and the BS.1770-4 meter measures the reference tone
- **THEN** missing assets render non-silent class-appropriate audio and the 1 kHz stereo tone measures within 0.2 LU of -18.0 LUFS

#### Scenario: Negative control

- **GIVEN** an unloaded sample asset silently drops the event to all zeros
- **WHEN** the fallback test checks rendered RMS energy on missing assets
- **THEN** zero RMS energy fails the non-silent procedural fallback assertion

