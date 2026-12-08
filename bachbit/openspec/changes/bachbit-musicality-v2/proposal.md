# Proposal: bachbit-musicality-v2 — 7-Layer Algorithmic Composition, Expressive Performance & Acoustic Realism Architecture

## Why

Wave 4 forensic code audits of `/home/charl/code/bachbit/` and 48 kHz acoustic measurements of all five rendered showcase WAVs in `artifacts/` (`210` SHA-256-verified primary sources across 12 research cells) expose ten concrete root causes explaining why BachBit v1 sounds simple, repetitive, and mechanical despite having clean low-level DSP blocks:

1. **Bypassed Pattern & Harmony Infrastructure:** `src/dsl/moon.pkg` imports neither `hoskinson/bachbit/time` nor `hoskinson/bachbit/harmony`; `eval.mbt` eagerly flattens mini-notation into static `Array[ParsedEvent]` with scalar-only `TrackParams` and a 3-string `every` switch (`rev`, `fast2`, `slow2`), leaving a dead `@time.Rat::from_int(0)` stub in `engine.mbt:324`.
2. **Dormant Core Engines Unwired in `engine.mbt`:** `ScoreV3::AutoCurve` emits and reads zero curves; `AdaptiveGraph` is hardcoded to `AdaptiveGraph::empty()`; `MpeRouter`/`MpeVoiceMod`, `WavetableBank`, `BbdChorus`, `StereoPhaser`, `PartitionedConvolver`, `tonnetz.mbt`, `score_spiral_tension`, and `generate_constrained` are never invoked during composition or rendering.
3. **Machine-Gun Drums, Naked Strings & Runtime Bypass:** `engine.mbt:616-641` calls `Kick808::new()`/`Snare909::new()`/`HiHatMetal::new()`/`Clap909::new()`/`ModalBank::new()` on every hit (destroying persistent resonator state); `WaveguideString` emits bare wire output with zero wooden body resonator, dispersion, coupled strings, or tactile exciters; `src/runtime/session.mbt:178-334` bypasses DSP completely to render naive un-antialiased waveforms.
4. **Wall-to-Wall Loudness Fatigue & Inverted Macro-Arcs:** `4/5` rendered WAVs (`bachbit-prelude`, `cathedral-sunrise`, `moonlight-drive`, `velvet-fractals`) have `0.0%` negative-space silence (`<-30 dB`); `bachbit-prelude` outro (`-14.3 dB`) is `+1.5 dB` louder than its climax (`-15.8 dB`); `cathedral-sunrise` spans only `3.4 dB` total; `3/5` tracks have climaxes quieter than their builds.
5. **Sub-Bass Reverb Pollution & Collapsed 3D Depth:** `engine.mbt:148-176` aggregates orbit FX via `max()`, soaking `organ_pedal` (`bachbit-prelude`) in `3.0 s` lute reverb and `bass_folk` (`alpine-morning`) in `2.4 s` harp reverb + dotted-eighth delay; all orbits run flat series inserts with identical `15 ms` pre-delay, zero Early Reflections, correlated mono voices, and symmetric tanh-only saturation.
6. **Static Loops, Contrapuntal Collisions & Robotic Grids:** Tracks repeat literal 1–4 bar loops inside rectangular `.during(a, b)` gates with constant scalar `cps`, crushed `[0.55, 1.0]` hash-jitter velocity, `100%` grid-slot note durations, Viterbi voicing limit cycles in `[48, 76]`, zero imitation/suspensions, and an unprepared `C` vs. `C#` cross-relation in `bachbit-prelude.wzr` bar 8 beat 3.
7. **Perceptually Blind Technical QA v1:** `src/verify_qa` verifies NaN/Inf, DC, 4x true peak, RMS, and scalar centroid only—passing both a 32x identical 1-bar C-major arpeggio loop and uniform random chromatic noise with `verdict = "passed"`.

`bachbit-musicality-v2` closes every gap with a unified, pure MoonBit 1.0 RC1 7-layer compositional, performance, realism, DSL, and quantitative musicality QA architecture.

## Scope (7-Layer Stack)

| Layer | Capability | EARS IDs | MoonBit Packages |
| --- | --- | --- | --- |
| 1 | `algebraic-media` | `BB2-001`..`BB2-003` | `src/time`, `src/music` |
| 2 | `harmonic-counterpoint` | `BB2-004`..`BB2-006` | `src/harmony`, `src/counterpoint` |
| 3 | `macro-form-generative` | `BB2-007`..`BB2-009` | `src/form`, `src/compose` |
| 4 | `expressive-performance` | `BB2-010`..`BB2-011` | `src/perf` |
| 5 | `living-timbre-stage` | `BB2-012`..`BB2-014` | `src/synth`, `src/physical`, `src/fx`, `src/engine`, `src/runtime` |
| 6 | `compositional-dsl-v2` | `BB2-015` | `src/dsl` |
| 7 | `musicality-qa-v2` | `BB2-016` | `src/verify_qa`, `src/verify_kernels` |

## Backwards Compatibility

- **100% `.wzr` v1 Superset:** Every existing file in `examples/*.wzr` (`8/8` compositions) MUST continue to parse, compile, and render with zero breaking syntax errors.
- **Additive Schema Extensions:** New fields on `ParsedEvent`, `ScoreV3`, and `EventV3` (`velocity`, `gate_ratio`, `micro_offset_cycles`, `curves`, `tempo_map`, `section_arcs`, `depth_plane`) carry backwards-compatible defaults so existing v1 tests and APIs remain valid.
- **Zero-Boilerplate Musical Defaults:** Minimal v1 patches automatically inherit tasteful, bounded organic modulation (`vintage`, `keytrack`, velocity-to-cutoff, `SubDry` bass isolation) while preserving a deterministic `LiteralPlayer` oracle mode.

## Non-Goals

- Introducing JavaScript `eval`, dynamic runtime code execution, or external non-MoonBit runtime dependencies.
- Copying AGPL live-coding runtime code or redistributing proprietary commercial sample libraries / soundfonts.
- Coupling core DSP or composition engines to OS audio daemon APIs (output remains pure deterministic planar stereo buffers + Score IR across `native`, `js`, `wasm`, `wasm-gc`).
- Breaking `walzer-mbt-v1` formal guarantees (`WM-001`..`WM-025`) or relaxing zero-alloc real-time audio-loop safety.

## Milestones

1. **M1 (Spec Freeze):** `drwatt validate` + `drwatt ears --strict` (`16/16`) + `selune mars check BACHBIT-V2.mars --fresh --exercise --strict-mutants` green on `openspec/changes/bachbit-musicality-v2/`.
2. **M2 (Phase A — Quick Wins):** `SubDry`/`DepthPlane` ITDG + `EarlyReflections`, persistent drum/modal pools, wired `AutoCurve`/`AdaptiveGraph`/`Wavetable`/`MPE`/`BbdChorus`/`Convolver`/`runtime`, `CtrRate` `ModMatrix` + `DriftLfo` + Chowning FM env, and Musicality QA v2 baseline passing positive and negative controls.
3. **M3 (Phase B — Core Compositional Engine):** `src/music`, extended `src/harmony`, `src/counterpoint`, `src/perf`, and `src/dsl` v2 compiling cleanly (`moon check --deny-warn`) with 100% v1 regression pass.
4. **M4 (Phase C — Full BachBit v2):** `src/form`, `src/compose`, `src/physical` body/exciter/coupled/sympathetic realism, `src/fx` `TapeColorStage`/`SpectralDucker`, dual-prelude `moon prove` green on `src/verify_kernels`, and all 5 showcase tracks upgraded to `64–128` bar (`2–4` min) `.wzr` v2 works passing Technical QA v1 + Musicality QA v2 (`LRA >= 7.0 LU`, score `>= 78/100`) with bit-exact cross-target determinism.
