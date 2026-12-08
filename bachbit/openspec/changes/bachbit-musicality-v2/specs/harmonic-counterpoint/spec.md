# Harmonic Grammars and Polyphonic Counterpoint

## ADDED Requirements

### Requirement: BB2-004 Kulitta PTGG Rohrmeier and Tonnetz Harmony

When the harmonic grammar engine generates a multi-section progression from a target tension curve and style, the harmonic grammar engine shall emit a shared HarmonicSpan timeline containing asymmetric antecedent-consequent cadences, Let-bound thematic memory, recursive tonicization or Tonnetz bridges, and multi-role foreground realizations derived from that single harmonic spine.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a 16-bar or 32-bar harmonic grammar request in `D minor` with antecedent-consequent period structure, `Let`/`Var` thematic bindings, `TonnetzBridge` enabled for the B-section, and `BaroqueChorale` or `JazzBossaCombo` foreground realization
- **WHEN** `generate_harmonic_tree`, `reharmonize_spans`, and `realize_foreground` execute with a deterministic seed
- **THEN** the antecedent ends on `CadHalf` or `CadDeceptive`, the consequent closes on `CadAuth`, non-zero secondary dominants or `P/L/R/H` chromatic mediant spans raise tonal connection above static 4-chord loops, and Bass/InnerHarmony/Arpeggio/LeadMelody notes share the exact `HarmonicSpan` boundaries with voice-stratified passing/neighbor tones and cross-bar suspensions

#### Scenario: Negative control

- **GIVEN** a static 4-chord repeating loop (`Cm7 Abmaj7 Fm7 G7` x4) with zero secondary dominants, zero cadential contrast, and decoupled literal bass/lead tracks
- **WHEN** the harmonic grammar and tonal-connection auditor inspects the progression
- **THEN** the auditor flags zero cadential asymmetry and static loop repetition (`failed`)

### Requirement: BB2-005 OPTIC Quotient and Seam-Aware Circular Viterbi

When the voice-leading solver voices a sequence of HarmonicSpans containing Let-bound repeating blocks and a target soprano arc, the voice-leading solver shall select the lowest-cost OPTIC voice-leading path while resolving tendency tones, avoiding parallel perfect fifths and octaves, breaking fixed-point loop limit cycles, and enforcing seam-continuous boundary transitions across repeating Let blocks.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a progression with a `Let`-bound 4-bar block repeated across rising `soprano_arc` targets under `SatbChorale`, `JazzRootlessA`, or `QuartalSoWhat` idioms
- **WHEN** `optic_normalize` and `voice_spans_with_lets` run circular boundary Viterbi DP (`O(|x| * K^3)`)
- **THEN** the boundary transition `v_end -> v_k0` at every `Let` repeat seam has zero unpermitted voice-leading leaps (`<= max_voice_leap`), leading tones resolve `7 -> 1`, chordal sevenths step downward, parallel fifths/octaves stay at zero, and consecutive passes follow `soprano_arc` rather than collapsing into an identical fixed-point MIDI orbit

#### Scenario: Negative control

- **GIVEN** a greedy per-block voice-leading solver that ignores `Let` repeat seams or locks `range_center_midi` statically on a repeating 4-chord cycle
- **WHEN** the voice-leading test harness compares greedy/static output against circular seam-aware Viterbi
- **THEN** the greedy/static baseline exhibits seam-jump violations or identical periodic pitch orbits and fails the seam-continuity and arc-tracking assertions

### Requirement: BB2-006 Species Counterpoint Fugue and SPEAC Canon

When the counterpoint engine solves 1st-to-5th species polyphony, composes a baroque fugue, or constructs canons over diatonic SpelledPitch voices, the counterpoint engine shall eliminate illegal parallel perfect intervals and unprepared cross-relations, derive tonal answers for dominant-opening subjects, enforce invertible interval projections at the octave tenth or twelfth, and align phrase tension with Chew Spiral Array SPEAC roles within a strict fuel budget.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** a `D minor` fugue subject opening on scale degree `5` (`A4 -> D5`, mirroring BWV 861) solved with `Species::Fifth`, `InvertibleAt::Octave`, `voices = 3`, and SPEAC target `S P E A C`
- **WHEN** `compose_fugue`, `solve_species`, and `audit_polyscore` run with deterministic `EvalCtx` and bounded `FuelMeter`
- **THEN** `derive_answer` produces a tonal answer mutating `5 -> 1` in the head before continuing in the dominant, `audit_polyscore` reports `0` parallel/antiparallel P5/P8, `0` illegal false relations, `100%` prepared and step-resolved suspensions, passing dual-orientation invertible checks (`(N + 1) - d`), pairwise onset Jaccard overlap `< 0.65`, and completion within fuel bounds

#### Scenario: Negative control

- **GIVEN** the BachBit v1 `bachbit-prelude.wzr` bar 8 voice slice containing simultaneous `C` natural (`fugue_vibes`) against `C#` (`tzfm_solo`) and homorhythmic 8th-note lockstep, or a countersubject containing an unprepared vertical perfect fifth under `InvertibleAt::Octave`
- **WHEN** `audit_polyscore` validates the polyphonic slices
- **THEN** the auditor rejects both inputs (`failed`), reporting illegal cross-relation, rhythmic lockstep violation, and invertible-octave fifth-to-fourth dissonance defects
