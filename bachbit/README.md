# BachBit

A unified, pure **MoonBit 1.0 RC1** algorithmic music language, adaptive Score IR v3, zero-eval live-coding DSL, and real-time DSP audio engine inspired by [DominikScholz/walzer](https://github.com/DominikScholz/walzer) — designed from a 3,573-node Graphify audit, a 162-concept domain ontology, 197 verified online DSP/music-theory sources, and formal DrWatt EARS + OpenSpec + Quint + MARS 1.0 + dual-prelude `moon prove` specifications.

## Key Improvements Over Upstream Walzer

| Area | Upstream Walzer (TS + Rust) | BachBit (Pure MoonBit 1.0 RC1) |
| --- | --- | --- |
| **Language & Targets** | Split TypeScript + Rust + JSON bridge | Single MoonBit codebase compiling to **Native (`x86_64` + C11 ABI)**, **WASM / WASM-GC**, and **JS** (`151/151` tests across all 3 targets) |
| **Sandboxing & DSL** | Sandboxed iframe + JS `eval` worker | Zero-eval fuel-bounded `.wzr` lossless CST compiler (`src/dsl`), structured diagnostics with Levenshtein fixes, bidirectional CST lenses, optimistic `doc_rev` live sessions retaining last valid score |
| **Rational Time & Patterns** | IEEE-754 float-bounded fractions | Overflow-proof exact `Rat` (`Int64` fast-path + `BigInt` promotion), exact Euclidean floor, `O(log n)` allocation-free Bjorklund Euclid, defunctionalized `Pat[A]` IR (`src/time`) |
| **Harmony & Tuning** | 12-EDO greedy voicings | Full Scala `.scl`/`.kbm` 512-entry microtonal `TuningTable` (`12-EDO`, `19-EDO`, `31-EDO`, `5-limit JI`, Bohlen-Pierce), Tymoczko Viterbi voice-leading optimizer, Neo-Riemannian `P/L/R/N/S/H` Tonnetz, stateless rational PRNG (`src/harmony`) |
| **Live Transitions & Score IR** | Score v2 + 2-engine ringout handover | Score IR v3 (`src/score`) with monotonic automation curves, adaptive state transitions, beat-quantized pickup stingers, and single-engine generation-pinned in-place hot-swap preserving unchanged orbit tails |
| **Oscillators & Synthesis** | Naive saturation, basic unison | Signed 4-pt PolyBLEP/PolyBLAMP, octave-mipmapped wavetables, 4-op linear TZFM, authentic Roland JP-8000 7-osc supersaw, ADAA1/ADAA2 waveshapers with midpoint guard, MPE per-note routing (`src/synth`) |
| **Physical, Granular & Drums** | No granular or physical modeling | Extended Karplus-Strong waveguide (Thiran allpass + `<1.0` damping), modal resonator banks (marimba/vibraphone/bell), preallocated 32-grain granular pool + WSOLA, procedural TR-808/909 drums, ZzFX, Bytebeat (`src/physical`) |
| **Filters & Spatial Mastering** | Basic filters, fixed orbits | Zavalishin TPT/ZDF SVF, self-oscillating nonlinear 4-pole Moog ladder, Sallen-Key, parallel TPT formant bank, 80 dB DC blocker, NaN/`<1e-18` flush (`src/filter`); 8x8 Hadamard modulated FDN reverb, partitioned FFT convolver, Mid-Side bass-mono, 4x ITU-R BS.1770 true-peak lookahead limiter (`src/fx`) |
| **Audio Graph & Samples** | Fixed orbit topology | Arbitrary Audio Graph DAG compiler with zero-delay cycle rejection + liveness buffer coloring + priority voice stealing + block-size-invariant slicing (`src/graph`); pure-MoonBit WAV/FLAC/SMF/WZR3 codecs, SF2/SFZ zones, loop-wrapped windowed-sinc resampler, class-aware procedural fallback, BS.1770-4 LUFS meter (`src/samples`, `src/runtime`) |
| **Formal Assurance** | Unit/audio tests only | `25/25` DrWatt 0.3.0 EARS requirements (`0 defects, 0 warnings`), OpenSpec Acceptance + Negative Control scenarios, Quint + `3/3` strict single-fault mutants (`WALZER.mars`), and `8/8` dual-prelude `moon prove` verified production kernels (`src/verify_kernels`) imported directly by `src/engine` |

## Package Layout

```text
src/
├── time/            Exact Rat, Span, Hap[A], Pat[A] IR, O(log n) Euclid, bounded mini-notation
├── harmony/         Scala .scl/.kbm TuningTable, Viterbi voice leading, Neo-Riemannian, Markov
├── score/           Score IR v3, validator, adaptive transitions, stingers, HotSwapScheduler
├── synth/           PolyBLEP/PolyBLAMP, mipmapped wavetables, 4-op TZFM, JP-8000 supersaw, ADAA
├── physical/        Karplus-Strong waveguide, ModalBank, GranularCloud, WSOLA, 808/909, ZzFX
├── filter/          ZDF SVF, nonlinear 4-pole Moog ladder, Sallen-Key, FormantBank, DC blocker
├── fx/              8x8 Hadamard FDN reverb, partitioned FFT convolver, BBD chorus, 4x limiter
├── graph/           Audio Graph DAG compiler, liveness coloring, VoicePool, BlockSlicer, SPSC
├── runtime/         ABI v1 handshake, WAV/SMF/WZR3 binary codecs, StereoBuffer, TPDF dither
├── dsl/             Zero-eval fuel-bounded .wzr lossless CST compiler, diagnostics, CST lenses
├── samples/         SF2/SFZ multi-axis zones, windowed-sinc loop resampler, fallback, BS.1770-4
├── verify_kernels/  Dual-prelude `moon prove` verified kernels imported directly by production
├── verify_qa/       4-term Blackman-Harris FFT spectral, THD/aliasing, DC, true-peak QA gate
├── engine/          Unified end-to-end engine wiring all 13 packages together
└── cmd/bachbit_render/ Native CLI rendering 48 kHz stereo WAV compositions with live QA metrics
ffi/                 C11 ABI (`bachbit.h`) and lock-free SPSC ring (`bachbit_spsc.h`)
web/                 Zero-eval browser AudioWorklet (`worklet.js`) & live editor (`index.html`)
examples/            Full-length `.wzr` compositions (`bachbit-prelude`, `moonlight-drive`, `alpine-morning`, `velvet-fractals`, `cathedral-sunrise`)
openspec/            DrWatt EARS `requirements.json`, OpenSpec `specs/`, Quint model, `WALZER.mars`
```

## Quick Start

```bash
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$HOME/.elan/bin:$PATH"

# 1. Typecheck & test across native, js, and wasm-gc
moon check --deny-warn
moon test --deny-warn --target native
moon test --deny-warn --target js
moon test --deny-warn --target wasm-gc

# 2. Dual-prelude formal verification (math-Int + 32-bit machine-Int)
moon prove --deny-warn --jobs 4 --target-dir _build/prove-math src/verify_kernels
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
  moon prove --deny-warn --jobs 4 --target-dir _build/prove-machine src/verify_kernels

# 3. Validate DrWatt EARS + MARS 1.0 + Quint strict mutants
drwatt --root openspec/changes/walzer-mbt-v1 validate
drwatt --root openspec/changes/walzer-mbt-v1 ears --strict
/home/charl/code/selune/bin/selune mars check \
  openspec/changes/walzer-mbt-v1/WALZER.mars --fresh --exercise --strict-mutants

# 4. Render 48 kHz stereo WAV compositions to artifacts/
mkdir -p artifacts
moon run --release --target native src/cmd/bachbit_render
```

## License

MIT
