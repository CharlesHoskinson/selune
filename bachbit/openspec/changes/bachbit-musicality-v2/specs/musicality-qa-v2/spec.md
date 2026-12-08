# Quantitative Musicality QA v2

## ADDED Requirements

### Requirement: BB2-016 Dual-Domain Musicality QA v2 and Negative Controls

When the dual-domain Musicality QA v2 gate evaluates a compiled ScoreV3 and its rendered 48 kHz stereo PCM buffers under a declared style profile, the dual-domain Musicality QA v2 gate shall combine Technical QA v1 safety checks with Mini-IDyOM information dynamics, bar self-similarity and Foote novelty segmentation, LZ76 and adjacent-phrase NCD, Chew Spiral Array tension arcs, counterpoint hygiene, syncopation, EBU R128 LRA, and spectral flux to pass evolving musical compositions and reject repetitive loop traps, random chromatic noise, and static parallel planing.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a 32-to-128 bar BachBit v2 showcase composition and its 48 kHz stereo render evaluated under `ClassicalContrapuntal`, `ElectronicGroove`, or `AmbientEvolving` via `evaluate_musicality_qa(score, left, right, profile)`
- **WHEN** `idyom_lz.mbt`, `ssm_form.mbt`, `tonal_groove.mbt`, `acoustic_evo.mbt`, and `musicality_gate.mbt` execute
- **THEN** `technical_qa.verdict == "passed"`, `mean_ic_bits in [1.3, 4.2]` with `ic_std_bits >= 0.55`, `max_short_loop_sim <= 0.88`, `foote_section_peaks >= 2`, `lz76_norm in [0.28, 0.75]`, `mean_phrase_ncd in [0.20, 0.78]`, `tensile_strain_range >= 0.30`, `cadential_release <= 0.70`, `contrary_motion_ratio >= 0.35`, `parallel_p5_p8_rate <= 0.05` (classical), `velocity_std >= 0.04`, `lra_lu >= 7.0` on full multi-section showcases (`>= 3.0` on 16-bar sketches), `centroid_bar_cov >= 0.10`, `crest_factor_db in [8.0, 22.0]`, `negative_space >= 3%`, `outro_rms <= climax_rms - 3.0 dB`, `musicality_score >= 78.0`, symbolic evaluation finishes in `< 5 ms`, and `verdict == "passed"`

#### Scenario: Negative control

- **GIVEN** three mandatory adversarial fixtures: (1) a 1-bar constant-velocity C-major arpeggio looped 16 times, (2) uniformly random chromatic pitches and durations at `-12 dBFS`, and (3) a static C-major block triad shifting in parallel fifths
- **WHEN** `evaluate_musicality_qa` grades all three fixtures
- **THEN** every negative control returns `verdict == "failed"`, with fixture (1) reporting `"loop_trap_detected"`, `"flat_information_contour"`, `"monotonous_lz_complexity"`, `"flat_midi_velocity"`, and `"flat_dynamic_lra"`, fixture (2) reporting `"chaotic_surprisal"` and `"incoherent_phrase_discontinuity"`, and fixture (3) reporting `"excessive_parallel_fifths"` and `"flat_tension_arc"`
