# Expressive Performance and Microtiming Groove

## ADDED Requirements

### Requirement: BB2-010 KTH Phrase Arch Final Ritardando and SyncOnMel

When the KTH expressive performance pipeline transforms nominal score events with phrase spans and rule weights, the KTH expressive performance pipeline shall apply monotonic runner-deceleration final ritardando, tonal melodic and harmonic charge shaping, leap breathing micropauses, and SyncOnMel polyphonic onset synchronization across all companion voices.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** a multi-voice polyphonic `ScoreV3` annotated with hierarchical `PhraseSpan` levels `5` and `6` and canonical `KthRuleWeights` (`phrase_arch_k=1.2`, `final_ritard_k=1.0`, `q=3.0`, `melodic_charge_k=0.8`, `harmonic_charge_k=0.8`, `punctuation_k=0.9`)
- **WHEN** `apply_kth_palette` runs `PhraseArch`, `runner_ritard_time`, `melodic_charge`, `harmonic_charge`, `HighLoud`, `DurationContrast`, leap `dro` articulation, and `build_sync_melody`
- **THEN** warped onsets remain strictly monotonic per voice with `dr_last >= prev_dr / 1.25`, `runner_ritard_time` matches the `q = 3` kinematic deceleration curve with positive durations, simultaneous polyphonic chord/counterpoint onsets align to the `SyncOnMel` track within `+/-0.5 ms`, and delayed vibrato remains inactive on notes `<= 350 ms` while ramping in smoothly on sustained notes `> 350 ms`

#### Scenario: Negative control

- **GIVEN** a negative-control test passing invalid kinematic exponent `q <= 1.0`, extreme negative `final_ritard_k` without duration clamping, or an unsynchronized per-voice rubato pass drifting companion voices by `> 20 ms`
- **WHEN** the `verify_kernels` guard and `SyncOnMel` alignment tests execute
- **THEN** invalid `q <= 1.0` is refused before time-warping, duration clamps prevent `<= 0` note lengths, and unsynchronized per-voice rubato fails the `+/-0.5 ms` ensemble sync assertion

### Requirement: BB2-011 Non-Isochronous Groove Pink Humanizer and Ornaments

When the groove engine and expressive player render rhythmic tracks and ornamented melodies across multiple loop passes, the groove engine and expressive player shall apply genre-calibrated non-isochronous grids, bounded 1/f pink-noise humanization, expanded dynamic range with multi-bar turnaround fills, and key-signature-aware ornament realizations emitting intra-note automation curves.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a 16-bar score rendered under `JazzSwing`, `FunkPocket`, `DillaDrunk`, `SambaBahia`, or `AfroCubanTernary` groove profiles with `PinkHumanizer`, `fills(every_bars=4)`, and `ExpressivePlayer` evaluating `Trill`, `Mordent`, `Turn`, `Appoggiatura`, `Acciaccatura`, `Arpeggio`, and `Swell`
- **WHEN** `apply_groove_and_fills` and `ExpressivePlayer::interpret_phrase` compile the performance
- **THEN** jazz swing ratios follow the tempo-dependent `LS` equations (`4.9396 - 0.0124 * bpm` drums; `2.0483 - 0.0031 * bpm` solo), `1/f` microtiming stays bounded within `sigma <= 10 ms`, velocity spans expressive `[0.18, 1.0]` with ghost notes and distinct bar-4/8/12/16 turnaround fills, all `Orn` attributes expand into key-consistent micro-events, and `Swell`/vibrato emit non-empty `EventV3.automation` `AutoCurve`s

#### Scenario: Negative control

- **GIVEN** BachBit v1 white-noise hash jitter repeated identically per loop inside `[0.55, 1.0]` or uncapped `sigma = 45 ms` random Gaussian timing noise destroying groove
- **WHEN** the groove-coherence and ornament-realization test suite evaluates both baselines
- **THEN** identical per-loop hash jitter fails the multi-bar variation and dynamic-range checks, and `sigma = 45 ms` fails the tight-pocket `sigma <= 10 ms` and consecutive-correlation assertions
