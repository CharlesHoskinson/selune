# BachBit (`hoskinson/bachbit`)

**BachBit** is a formally verified, zero-dependency **MoonBit 1.0 RC1** algorithmic composition, expressive performance, and studio audio synthesis engine inside Selûne (`selune/bachbit`).

Built from an ontology and 407 SHA-256-verified primary sources across Walzer, *The Haskell School of Music* / Euterpea, Kulitta, KTH Director Musices, Schottstaedt/Ebcioğlu counterpoint, TidalCycles/Strudel, SuperCollider, Opusmodus OMN, Julius O. Smith physical modeling, and Pearce IDyOM/SSM perceptual QA, BachBit renders deterministic 48 kHz stereo audio across `native`, `js`, `wasm-gc`, and linear `wasm`.

---

## Architecture (7 Layers · 19 MoonBit Packages)

```text
src/
├── time/            Exact Rat, Span, Hap[A], Pat[A], O(log n) Euclid, SplitMix64, O(1) PinkVoss (1/f)
├── music/           HSoM/Euterpea Music[A] PTM & laws, Tidal/Strudel Pat[ControlMap] & circular Perlin2,
│                    SuperCollider pull-streams (p_step, p_seg, p_mono_artic, Spawner), OMN, Ring[A]
├── harmony/         Scala .scl/.kbm microtonality, Kulitta PTGG + Rohrmeier syntax, OPTIC circular
│                    seam-aware Viterbi, Neo-Riemannian Tonnetz, Chew Spiral Array, shared Foreground
├── counterpoint/    Fux/Schottstaedt/Ebcioğlu 1st–5th species solver, 3/4-voice FugueArchitect
│                    (tonal answers, invertible CS, circle-of-5ths episodes, stretto), Canon & SPEAC
├── compose/         1/f Voss-McCartney melodies, exact-Rat duration-conserving L-systems, IRCAM Factor
│                    Oracle / Somax2 (TabooMask), Xenakis Boolean Sieves & clouds, Tonnetz beam search
├── form/            Huron ITPRA / Berlyne Wundt (~38% novelty) / golden-ratio climax NarrativeFormPlanner,
│                    Caplin Sentence/Period phrase engine, 6-band Bark Orchestrator, EnoAdaptiveDirector
├── perf/            KTH Director Musices (Phrase Arch, q=3 Final Ritardando, Melodic/Harmonic Charge,
│                    SyncOnMel), tempo-scaled Jazz/Funk/Dilla/Samba/Afro-Cuban grooves, 1/f PinkHumanizer,
│                    Euterpea ExpressivePlayer + KeySig-aware ornaments (trill/mordent/turn/grace/arpeggio)
├── score/           Score IR v3, AutoCurve evaluator, TempoMap, DepthPlane, SectionArc, AdaptiveGraph, HotSwap
├── synth/           PolyBLEP/PolyBLAMP, 2D morphing WavetableSet, 4-op TZFM + Chowning MSEG, JP-8000
│                    supersaw, 16-slot CtrRate ModMatrix, Surge OU Drift, Lorenz chaos, VoiceAnalogSlop, MPE
├── physical/        Karplus-Strong waveguide, CoupledStringPair (two-stage decay, dispersion, bridge flare),
│                    12-mode stereo AcousticBodyResonator, tactile ExciterBank, 6-string SympatheticBus,
│                    ModalBank, GranularCloud, WSOLA, persistent 808/909 drum pool, ZzFX
├── filter/          ZDF TPT SVF, nonlinear 4-pole Moog ladder, Sallen-Key, MS-20, FormantBank, DC blocker
├── fx/              Parallel 3D DepthStage (ITDG pre-delay inversion & SubDry 0% wet mono), 8-tap
│                    EarlyReflections, ItdMicPanner, Hadamard FDN reverb, SpectralDucker, TapeColorStage,
│                    BBD chorus, StereoPhaser, partitioned FFT convolver, 4x oversampled TruePeakLimiter
├── graph/           Topological DAG audio scheduler & cycle-rejecting compiler
├── samples/         WAV/AIFF/SFZ/FLAC metadata & zone router, ITU-R BS.1770-5 LUFS loudness meter
├── dsl/             Lossless `.wzr` v1 & v2 CST, zero-eval compiler, `tempo_map`, `harmony`, `motif`,
│                    `fugue`, `canon`, `section`/`arrange`, OMN dynamics/hairpins/slurs, `SignalExpr -> AutoCurve`,
│                    FuelMeter safety, structured diagnostics `W0001..W0022`
├── runtime/         Multi-target C11 / Linear-Wasm ABI (`ffi/bachbit.h`), PolyBLEP+ZDF RenderSession, WAV/SMF/WZR3
├── verify_kernels/  `proof_enabled = true` dual-prelude `moon prove` verified kernels (`16/16` proved)
├── verify_qa/       Technical Audio QA v1 + Dual-Domain Musicality QA v2 (Mini-IDyOM PPM*, Bar SSM + Foote
│                    novelty, LZ76/NCD, Spiral Array tension, counterpoint hygiene, EBU R128 LRA, negative controls)
├── engine/          Full v1 & v2 multi-track renderer (`render_wzr_song`, `render_wzr_song_v2`, `render_v2_events`)
└── cmd/bachbit_render/  Native CLI batch renderer emitting 48 kHz PCM16 WAVs + full QA v1/v2 reports
```

---

## Quick Start

```bash
cd bachbit

# Check & test across targets (zero warnings)
moon check --deny-warn
moon test --deny-warn --target native
moon test --deny-warn --target js
moon test --deny-warn --target wasm src/runtime

# Formal kernel proofs (16/16 goals proved)
moon prove src/verify_kernels

# Render all 5 BachBit v2 compositions to artifacts/*.wav
moon build --target native --release src/cmd/bachbit_render
./_build/native/release/build/cmd/bachbit_render/bachbit_render.exe

# Launch the local 127.0.0.1 studio listening player (HTTP 206 Range streaming)
PORT=4175 node web/serve.mjs
# Open http://127.0.0.1:4175/ in Brave / Chrome / Firefox
```

---

## Formal Specifications & Research Provenance

- **BachBit v1 Spec Chain:** `openspec/changes/walzer-mbt-v1/` (`25/25` DrWatt EARS, Quint + `3/3` strict mutants, `WALZER.mars`).
- **BachBit v2 Musicality Spec Chain:** `openspec/changes/bachbit-musicality-v2/` (`16/16` DrWatt EARS with `0` defects/warnings, `bachbit_v2.qnt` `10,000/10,000` witness runs + `3/3` strict mutants killed, `BACHBIT-V2.mars`).
- **Research & Ontology Archive:** `research/` (`ontology/`, `design/`, `scrapling-corpus/`, and `musicality-v2/BACHBIT-V2-MUSICALITY-BLUEPRINT.md` backed by `210` SHA-256-verified primary sources audited in `WARDEN-AUDIT-V2.md`).
- **Web Player & Worklet Studio:** `web/player.html` (real-time FFT/oscilloscope, stereo VU, precomputed PCM waveform scrubber, section jumps, arrangement timeline, `.wzr` inspector), `web/serve.mjs`, and `web/index.html` + `web/worklet.js`.
