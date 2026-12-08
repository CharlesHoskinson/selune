# Living Timbre, Acoustic Realism and 3D Soundstage

## ADDED Requirements

### Requirement: BB2-012 CtrRate ModMatrix 2D Wavetable and MPE Wiring

When the synthesizer engine modulates active voices across control sub-blocks, the synthesizer engine shall evaluate a zero-allocation 16-sample CtrRate ModMatrix driving enveloped LFOs, variance-normalized Ornstein-Uhlenbeck drift, stereo Lorenz chaos, analog voice tolerances, Chowning FM-index MSEGs, 2D wavetable morphing, and live MPE expressions with strictly finite linearly ramped audio output.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** sustained `TZFM`, `Supersaw`, and 2D `WavetableSet` voices configured with `ModMatrix` (16 slots), `DriftLfo`, `LorenzChaos`, `VoiceAnalogSlop(vintage=0.3)`, `MsegEnv` FM-index decay (Carson anti-alias cap), `KeyTrack`, velocity-to-timbre, `MpeVoiceMod`, and track-level `ScoreV3::AutoCurve` macros
- **WHEN** `render_score` evaluates 16-sample `CtrRate` control blocks with linear `AudRate` interpolation across a 16-bar score on `native` and `js`
- **THEN** held notes exhibit intra-note spectral centroid flux `>= 150 Hz`, 4-note chords show bounded per-voice pitch/cutoff decorrelation (`+/-15 cents`, `+/-10%`), multi-bar centroid tracks target `AutoCurve` (`R^2 > 0.7`), zero heap allocations occur in the render loop, all samples stay finite IEEE-754, and `native`/`js` outputs match bit-for-bit

#### Scenario: Negative control

- **GIVEN** extreme modulation depths (`depth = 100.0`, `cutoff` driven past Nyquist or `<= 0 Hz`, or FM index exceeding `(sr/2 - fc) / fm`) or a frozen static voice with `AutoCurve` ignored
- **WHEN** the modulation safety harness and spectral-flux check evaluate both cases
- **THEN** extreme modulation is clamped smoothly via `AsymSlew` and Carson bounds with zero `NaN`/`Inf` or aliasing blow-up, while the static unmodulated voice fails the `>= 150 Hz` intra-note spectral flux gate

### Requirement: BB2-013 Acoustic Body Exciter Coupled Strings and Sympathetic Bus

When the physical modeling engine excites string and acoustic voices, the physical modeling engine shall couple tactile exciters with passive energy-preserving dual-string pairs, velocity-scaled stiffness dispersion, odd-even stereo modal body resonators, and a shared sympathetic string bus producing measurable transient spectral brightness and two-stage acoustic decay.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** a physical voice configured with `ExciterBank` (`Plectrum` pre-damp, Hertzian `FeltHammer` + keybed thump, `BowStickSlip`, or `BreathChiff`), `CoupledStringPair` (`gamma in [0.002, 0.025]`, dispersion enabled, curved-bridge flare), 12-mode `AcousticBodyResonator` (`ClassicalGuitar` / `FeltUprightPiano` / `CelloBody`), and shared `SympatheticBus`
- **WHEN** notes trigger at low velocity (`0.25`) and high velocity (`0.90`) at `48 kHz`
- **THEN** `[0, 35 ms]` attack spectral centroid exceeds `[150, 400 ms]` sustain centroid by `>= 400 Hz` at `vel = 0.90` (vs. `< 150 Hz` at `vel = 0.25`), the body resonator produces `+6..+12 dB` modal formants with stereo correlation `|rho_LR| in [0.25, 0.85]`, coupled strings exhibit dual-slope decay, and passive bridge coupling stays energy-bounded for all `gamma in [0.0, 0.5)`

#### Scenario: Negative control

- **GIVEN** a bare single-string waveguide with zero body resonator and mono `(x, x)` output, or a faulty coupled-bridge gain `gamma >= 0.5` violating passivity
- **WHEN** the physical stability kernel and acoustic realism tests evaluate both cases
- **THEN** `gamma >= 0.5` is rejected by the passivity guard (`failed` / `counterexample`), and the bare mono waveguide fails the body formant, dual-slope decay, and stereo decorrelation gates

### Requirement: BB2-014 Parallel 3D DepthPlane ITDG Tape and Persistent Pools

When the audio engine and live runtime render multi-track scores through spatial buses and percussion pools, the audio engine and live runtime shall route tracks across parallel DepthPlane sends enforcing zero sub-bass reverb and ITDG pre-delay inversion, precede FDN reverb with stereo Early Reflections, reuse persistent per-track drum and modal pools, apply physical tape coloration and spectral ducking, and execute real synthesis inside RenderSession.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a multi-track score assigning bass to `DepthPlane::SubDry`, lead/kick to `Foreground` (`pre_delay 30..55 ms`), arps to `Midground` (`12..24 ms`), and pads to `Background` (`0..8 ms`, air LPF `3.2..5.5 kHz`) alongside `EarlyReflections`, `SpectralDucker`, `TapeColorStage`, `BbdChorus`, `PartitionedConvolver`, persistent drum pools, and `src/runtime::RenderSession`
- **WHEN** `render_score` and `RenderSession::render_block` render repeated drum hits and stereo sections
- **THEN** `SubDry` tracks register `0.0` wet reverb/delay send energy, `pre_delay(Foreground) > pre_delay(Midground) > pre_delay(Background)`, consecutive equal-velocity drum hits show non-zero RMS difference `> -36 dB` proving persistent resonator continuity, `TapeColorStage` adds warm 2nd harmonic (`H2 > -55 dBc` with bounded air floor), and `RenderSession` matches engine DSP fidelity rather than naive un-antialiased waveforms

#### Scenario: Negative control

- **GIVEN** BachBit v1 series orbit `max()` aggregation putting bass on a `3.0 s` reverb orbit, per-event `Kick808::new()` cold re-instantiation, or inverted ITDG giving background pads longer pre-delay than foreground leads
- **WHEN** the stage Quint invariants and audio realism suite evaluate the configuration
- **THEN** sub-bass wet bleed, zero-difference machine-gun drum waveforms, and inverted ITDG ordering fail their respective invariants (`failed` / `counterexample`)
