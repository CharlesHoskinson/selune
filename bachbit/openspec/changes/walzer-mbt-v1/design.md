# Design: walzer-mbt-v1 Architecture and Evidence Ceilings

## Architectural Decisions

1. **Single-Language MoonBit 1.0 RC1 Core:** Eliminates TypeScript/Rust schema drift and JS `eval`; compiles to Native (`x86_64`), WASM (`wasm` / `wasm-gc`), and JS from one typed source tree.
2. **Overflow-Proof Exact Rational Time (`src/time`):** `Int64` fast-path + `BigInt` promotion with exact Euclidean floor, `O(log n)` Bjorklund bit query, defunctionalized `PatNode` IR, and fuel-bounded mini-notation parser.
3. **Microtonal & Generative Harmony (`src/harmony`):** Scala `.scl`/`.kbm` 512-entry `FixedArray[Double]` tuning table, Tymoczko Viterbi voice-leading solver, Neo-Riemannian PLR/NSH group, and stateless rational-time PRNG.
4. **Score IR v3 & In-Place Hot-Swap (`src/score`, `src/graph`):** Replaces Walzer's 2-engine ringout handover with generation-pinned boundary partitioning, continuous automation breakpoints, adaptive vertical/horizontal transitions, beat-quantized stingers, and acyclic Audio Graph DAG compilation with liveness buffer coloring.
5. **High-Fidelity Alias-Free DSP (`src/synth`, `src/physical`, `src/filter`, `src/fx`):** Signed 4-pt PolyBLEP/PolyBLAMP, octave-mipmapped wavetables, 4-op TZFM, JP-8000 7-osc supersaw, ADAA waveshaping, Karplus-Strong Thiran allpass waveguides, modal banks, preallocated granular + WSOLA pool, Zavalishin TPT/ZDF SVF & nonlinear 4-pole Moog ladder, 8x8 Hadamard FDN reverb, partitioned convolution, and 4x true-peak lookahead mastering limiter.
6. **Zero-Drift Formal Verification (`src/verify`, `spec/`):** Production math/ring/ceiling/ADAA kernels verified under both default and machine-integer `moon prove` preludes, paired with Quint bounded model checking + strict single-fault mutants for polyphony, hot-swap, and DAG acyclicity.

## Requirement Evidence Ceiling Matrix

| ID | Package | Ceiling | MARS Row | Verb |
| --- | --- | --- | --- | --- |
| WM-001 | `src/time` | L2 | `RatNorm` | `PROVE` |
| WM-002 | `src/time` | L2 | `MiniBounds` | `REFUSE` |
| WM-003 | `src/harmony` | L0 | `ScalaTuning` | `PROVE` |
| WM-004 | `src/harmony` | L0 | `HarmonyInvolution` | `PROVE` |
| WM-005 | `src/score` | L1 | `HotSwapPartition` | `PROVE` |
| WM-006 | `src/score` | L0 | `ScoreV3Validation` | `REFUSE` |
| WM-007 | `src/synth` | L0 | `SynthBandlimited` | `PROVE` |
| WM-008 | `src/synth` | L2 | `AdaaGuard` | `PROVE` |
| WM-009 | `src/physical` | L2 | `PhysicalStability` | `PROVE` |
| WM-010 | `src/physical` | L0 | `GranularPoolBound` | `PROVE` |
| WM-011 | `src/filter` | L2 | `ZdfFiniteFlush` | `PROVE` |
| WM-012 | `src/filter` | L0 | `ZdfDcAndLadder` | `PROVE` |
| WM-013 | `src/fx` | L2 | `FdnDecayAndBounds` | `PROVE` |
| WM-014 | `src/fx` | L2 | `MasterCeiling` | `PROVE` |
| WM-015 | `src/graph` | L1 | `GraphDagAcyclic` | `REFUSE` |
| WM-016 | `src/graph` | L1 | `PolyphonyAndBlockInv` | `PROVE` |
| WM-017 | `src/runtime` | L0 | `AbiHandshakeAndCodec` | `REFUSE` |
| WM-018 | `src/runtime` | L0 | `CrossTargetDeterminism` | `PROVE` |
| WM-019 | `src/dsl` | L0 | `DslFuelZeroEval` | `PROVE` |
| WM-020 | `src/dsl` | L0 | `DslDiagnosticsRetain` | `REFUSE` |
| WM-021 | `src/samples` | L0 | `SampleZoneResample` | `PROVE` |
| WM-022 | `src/samples` | L0 | `FallbackAndLufs` | `PROVE` |
| WM-023 | `src/verify` | L2 | `DualPreludeKernel` | `PROVE` |
| WM-024 | `src/verify` | L0 | `AudioQaGate` | `PROVE` |
| WM-025 | `src/filter` | L0 | `ZdfLadderSelfOsc` | `PROVE` |
