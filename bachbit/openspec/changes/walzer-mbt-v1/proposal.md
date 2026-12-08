# Proposal: walzer-mbt-v1 — Next-Generation MoonBit 1.0 RC1 Audio & Algorithmic Music Platform

## Why

Upstream Walzer (`DominikScholz/walzer`) proves that an AI-first, MIT-licensed algorithmic music environment can compile cycle-based patterns into portable scores for browser and native playback, but its split TypeScript + Rust architecture introduces 102 documented gaps: JavaScript `eval` sandboxing overhead, IEEE-754 rational drift, 2-engine live-handover ringout limits, naive non-oversampled waveshaping, missing granular/physical/microtonal engines, fixed orbit topology instead of an arbitrary audio graph DAG, and zero formal proofs of real-time DSP safety.

`walzer-mbt` unifies the entire composition language, lossless CST live-coding DSL, microtonal harmony engine, adaptive Score v3 IR, real-time audio graph DAG, analog-modeled ZDF filters, Hadamard FDN reverb, physical/granular/TZFM/JP-8000 synthesis, pure-MoonBit codecs, and multi-target runtime (Native C ABI + CLI WAV + linear-memory WASM AudioWorklet + JS) into a single pure MoonBit 1.0 RC1 codebase backed by DrWatt EARS, OpenSpec, Quint, MARS 1.0, and dual-prelude `moon prove` contracts.

## Scope

| Capability | EARS IDs | MoonBit Package |
| --- | --- | --- |
| `rational-patterns` | WM-001..WM-002 | `src/time` |
| `harmony-microtonal` | WM-003..WM-004 | `src/harmony` |
| `score-adaptive` | WM-005..WM-006 | `src/score` |
| `synth-oscillators` | WM-007..WM-008 | `src/synth` |
| `physical-granular` | WM-009..WM-010 | `src/physical` |
| `zdf-filters` | WM-011..WM-012 | `src/filter` |
| `spatial-mastering` | WM-013..WM-014 | `src/fx` |
| `audio-graph-rt` | WM-015..WM-016 | `src/graph` |
| `multitarget-abi` | WM-017..WM-018 | `src/runtime` |
| `ai-dsl-editor` | WM-019..WM-020 | `src/dsl` |
| `samples-codecs` | WM-021..WM-022 | `src/samples` |
| `formal-audio-qa` | WM-023..WM-024 | `src/verify` |

## Non-Goals

- Copying AGPL Strudel runtime code or redistributing third-party proprietary soundfont binaries.
- Depending on OS-specific audio device daemons inside the core real-time audio engine (hosts pull planar stereo buffers via Native C ABI, CLI WAV renderer, or Web AudioWorklet).

## Milestones

1. **M1 (Spec Freeze):** `drwatt validate` + `drwatt ears --strict` (24/24) + `selune mars check WALZER.mars --fresh --exercise --strict-mutants` (3/3 Quint mutant kills) clean.
2. **M2 (Core Build):** All 12 MoonBit packages compiling cleanly with `moon check --deny-warn` and unit/golden tests green.
3. **M3 (Formal & Audio QA):** Dual-prelude `moon prove` green on `src/verify`, cross-target tests green, and showcase 48 kHz stereo WAV compositions verified by FFT spectral + BS.1770-4 LUFS QA.
