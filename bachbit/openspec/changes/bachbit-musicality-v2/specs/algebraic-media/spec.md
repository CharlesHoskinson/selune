# Algebraic Media and Higher-Order Combinators

## ADDED Requirements

### Requirement: BB2-001 Euterpea PTM Algebra and Laws

When the algebraic music kernel evaluates Polymorphic Temporal Media combinators and quadratic rubato stretch with stretch parameter strictly greater than negative one half, the algebraic music kernel shall satisfy the six PTM algebraic laws and preserve positive gapless event durations across every transformed phrase.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** finite `Music[Int32]` phrases constructed with `Note`, `Rest`, `Seq`, `Par`, `Modify(Tempo|Transpose|DiatonicTranspose|KeySig|Phrase)`, `retro`, `invert_diatonic`, `cut`, and `Ritardando(0.25)` / `Accelerando(0.30)`
- **WHEN** the PTM kernel evaluates tempo/transpose distribution, monoid identity, duration-matched interchange, `retro`/`invert_at` involutions, and quadratic `stretch`
- **THEN** all six algebraic equivalences hold observationally, every stretched event satisfies `d' > 0` and `t'_i + d'_i == t'_{i+1}`, and total stretched duration equals `(1 + x) * D`

#### Scenario: Negative control

- **GIVEN** an adversarial rubato request supplies `stretch` with `x <= -0.5` or applies `stretch` to a rest-only empty phrase
- **WHEN** the PTM kernel guards rubato parameters before computing warped onsets and durations
- **THEN** the kernel clamps or refuses `x <= -0.5` without producing zero or negative durations and handles rest-only phrases without panicking

### Requirement: BB2-002 Tidal Strudel Pat ControlMap and Continuous Signals

When the pattern combinator library evaluates higher-order transforms and continuous signals over rational cycle spans, the pattern combinator library shall emit per-event ControlMap structures using structure-preserving left alignment and zero-discontinuity cyclic Perlin continuity without mutating track-wide scalars.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a discrete note `Pat[ControlMap]` combined with `sig_perlin2_loop(radius=0.8).slow(7).rangex(520.0, 5600.0)`, `chunk(4, ...)`, `off(1/8, ...)`, `jux_by(0.6, ...)`, `whenmod(8, 6, ...)`, and `ur` macro-form
- **WHEN** the pattern engine queries consecutive bars `0..16` across arbitrary split spans
- **THEN** distinct events within the same bar receive distinct `lpf`/`pan`/`gain` values inside `[520.0, 5600.0]`, circular 2D Perlin produces zero jump discontinuity across cycle wrap boundaries, and split span queries preserve exact event multisets

#### Scenario: Negative control

- **GIVEN** a legacy flat-scalar pattern path or a continuous signal with inverted `rangex` bounds (`lo <= 0.0` or `hi < lo`)
- **WHEN** the validation and signal-mapping harness evaluates the signal expression
- **THEN** invalid logarithmic `rangex` bounds are rejected with a typed diagnostic error rather than producing `NaN`, and the flat-scalar path fails the per-event spectral variation assertion

### Requirement: BB2-003 SuperCollider Streams and OMN Phrasing

When the stateful stream and OMN phrasing library compiles deterministic pull-streams, decoupled harmonic step streams, continuous segment envelopes, and circular rings across a cycle range, the stateful stream and OMN phrasing library shall produce reproducible articulated event sequences with zero cross-period seam duplication under heap mode.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a fixed `UInt64` seed driving `p_brown`, `p_xrand`, `p_heap(no_seam_repeat=true)`, `p_step` shared chord rhythm, `p_seg` multi-bar velocity curve, `p_mono_artic`, `OmnPhrase::apply_hairpin`, and coprime `Ring[A]` cursors
- **WHEN** the stream compiler evaluates the same specification twice across `native` and `js` targets
- **THEN** both runs produce bit-identical `ControlMap` timelines, `p_heap` never repeats the final item of period `k` as the first item of period `k + 1`, and `p_mono_artic` marks `legato >= 1.0` events for portamento slur while re-articulating `legato < 1.0` events

#### Scenario: Negative control

- **GIVEN** a `p_heap` call over a single-element array or an `OmnPhrase` with mismatched zero-length durations or negative `p_seg` segment durations
- **WHEN** the stream and OMN validators construct the generators
- **THEN** malformed negative durations fail validation cleanly with typed errors and single-element inputs terminate deterministically without entering an infinite anti-repeat retry loop
