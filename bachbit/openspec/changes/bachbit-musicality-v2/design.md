# Design: bachbit-musicality-v2 — Acyclic Package Graph, MoonBit 1.0 RC1 API Contracts & Evidence Ceilings

## 1. Acyclic Package Dependency Graph (T0–T4)

Module `hoskinson/bachbit` (`moon.mod`, `source = "src"`) organizes all packages into five strictly acyclic build tiers so zero circular imports occur across `native`, `js`, `wasm`, and `wasm-gc`:

| Tier | Package (`hoskinson/bachbit/...`) | Action | Internal Imports | Responsibility |
| --- | --- | --- | --- | --- |
| **T0** | `verify_kernels` (`proof_enabled=true`) | Extend | *(none)* | Dual-prelude `moon prove` mathematical & safety invariants |
| **T0** | `time` | Extend | *(none)* | Exact `Rat`, `Span`, `Hap[A]`, `Pat[A]`, `SplitMix64`, generalized `PinkVoss` |
| **T0** | `score` | Extend | *(none)* | `ScoreV3`, `EventV3`, `AutoCurve`, `TempoMap`, `SectionArc`, `DepthPlane`, `AdaptiveGraph`, `Stinger` |
| **T0** | `filter`, `graph`, `samples` | Keep | *(none)* | ZDF filters, acyclic RT audio graph, sample/codec layer |
| **T1** | `music` | **New** | `time` | `Music[A]` PTM, `PhraseAttr`, `ControlMap`, Tidal/Strudel `Pat` ops & signals, `Stream[A]`, `OmnPhrase`, `Ring[A]` |
| **T1** | `harmony` | Extend | `time` | `SpelledPitch`, `Tonnetz`, `SpiralArray` + `grammar.mbt` (PTGG/Rohrmeier), `optic_vl.mbt`, `foreground.mbt` |
| **T1** | `synth` | Extend | *(none)* | 16-sample `CtrRate` `ModMatrix`, `Lfo`, `DriftLfo`, `LorenzChaos`, `VoiceAnalogSlop`, `MsegEnv`, 2D `WavetableSet`, `MpeVoiceMod` |
| **T1** | `physical` | Extend | *(none)* | `AcousticBodyResonator`, `ExciterBank`, `CoupledStringPair`, `SympatheticBus` |
| **T1** | `fx` | Extend | *(none)* | `EarlyReflections`, `TapeColorStage`, `SpectralDucker`, wired `BbdChorus`/`StereoPhaser`/`PartitionedConvolver` |
| **T2** | `counterpoint` | **New** | `time`, `harmony` | `SpeciesSolver` (Fux/Schottstaedt/Ebcioğlu/Strasheela), `FugueArchitect`, `CanonAndSpeacEngine` |
| **T2** | `compose` | **New** | `time`, `harmony`, `music` | `voss_pink` fractal melodies, exact-`Rat` `lsystem`, `FactorOracle` (`TabooMask`), `SieveExpr`/clouds, `beam_search_tonnetz` |
| **T2** | `form` | **New** | `time`, `harmony`, `score`, `music` | `NarrativeFormPlanner`, `MotivicPhraseEngine`, 6-Band Bark `Orchestrator`, `EnoAdaptiveDirector` |
| **T2** | `perf` | **New** | `time`, `harmony`, `score`, `music` | KTH `kth_rules` + `SyncOnMel`, `groove` + `PinkHumanizer` + turnaround fills, `ExpressivePlayer` + ornaments |
| **T3** | `dsl` | Upgrade | `time`, `harmony`, `score`, `music`, `counterpoint`, `compose`, `form`, `perf` | Lossless `.wzr` v2 CST, topological resolver (`W0015..W0022`), OMN/LilyPond marks, `SignalExpr -> AutoCurve`, `FuelMeter`, lenses |
| **T3** | `verify_qa` | Extend | `score` | Technical QA v1 + Dual-Domain Musicality QA v2 (`idyom_lz`, `ssm_form`, `tonal_groove`, `acoustic_evo`, `musicality_gate`) |
| **T4** | `engine`, `runtime` | Upgrade | T0–T3 packages | Parallel 3D `DepthPlane` buses, persistent drum/modal pools, `AutoCurve`/`TempoMap`/`AdaptiveGraph` playback, unified `RenderSession` |

---

## 2. Canonical MoonBit 1.0 RC1 Package API Contracts

### 2.1 `src/time` & `src/music` (Layer 1 — Algebraic Media & Higher-Order Combinators)
- **`src/time/pink_voss.mbt`:** `PinkVoss { octaves : Int, alpha : Double, ... }` with O(1) `ctz` single-row update `PinkVoss::next(self) -> Double` in `[-1.0, 1.0]`, strictly deterministic via `SplitMix64`.
- **`src/music/ptm.mbt`:**
  - `Music[A] = Note(@time.Rat, A) | Rest(@time.Rat) | Seq(Music[A], Music[A]) | Par(Music[A], Music[A]) | Modify(Control, Music[A])`
  - Single canonical `PhraseAttr = Dyn(Dynamic) | Tmp(TempoCurve) | Art(Articulation) | Orn(Ornament)` where `Dynamic = Accent|Crescendo|Diminuendo|Loudness|Swell`, `TempoCurve = Ritardando|Accelerando` (guarded `x > -1/2`), `Articulation = Normal|Staccato|Legato|Slurred|Tenuto|Marcato|Ghost`, `Ornament = Trill|Mordent|Turn|Appoggiatura|Acciaccatura|Arpeggio`.
  - Combinators: `dur`, `line`, `chord`, `offset`, `times`, `retro` (right-aligned `Rest(|d1-d2|)`), `invert_chromatic`, `invert_diatonic`, `cut`, `remove`, `remove_zeros`, `par_trunc`, `rep`, `m_map`, `m_fold`, `pat_to_music`, `music_to_pat`.
- **`src/music/pat_ops.mbt`:**
  - Per-event `ControlMap { note, sound, velocity, gain, pan, lpf, hpf, resonance, fm, fmh, legato, room, delay, delayfb, orbit, cut, articulation }`.
  - Continuous signals (`Hap.whole = None`): `sig_sine`, `sig_cosine`, `sig_tri`, `sig_saw`, `sig_rand`, `sig_perlin`, `sig_perlin2_loop`, `range`, `rangex`, `segment`.
  - Higher-order combinators taking `(@time.Pat[A]) -> @time.Pat[A]`: `every`, `whenmod`, `when`, `sometimes_by`, `some_cycles_by`, `degrade_by`, `jux_by`, `off`, `superimpose`, `chunk`, `iter`, `palindrome`, `ply_with`, `stut_with`, `inside`, `outside`, `swing_by`, `ribbon`, `bite`, `ur`.
- **`src/music/stream.mbt` & `src/music/omn.mbt`:**
  - `Stream[A]` pull generators (`p_seq`, `p_ser`, `p_xrand`, `p_wrand`, `p_heap`, `p_brown`, `p_gauss`, `p_slide`, `p_accumulation`, `p_markov`, `p_step`, `p_seg`, `Spawner::{par, seq, wait}`, `p_mono_artic`).
  - `OmnPhrase { lengths, pitches, velocities, articulations }` (`apply_hairpin`, `apply_length_articulation`, `vector_to_scale_pitches`) and circular `Ring[A]` (`of`, `at`, `reflect`, `mirror`, `knit`, `ring_spread`).

### 2.2 `src/harmony` & `src/counterpoint` (Layer 2 — Harmonic Grammars & Counterpoint Solvers)
- **`src/harmony/grammar.mbt`:** `PtggTerm = Nt(func~, degree~, param~) | Let(id~, binding~, body~) | Var(id~)`, `MusicParam` (exact rational onset/dur/total + `key_pc`/`mode`/`tension`), `generate_harmonic_tree(...) -> Array[HarmonicSpan]`, `reharmonize_spans(...)` (tritone sub, backdoor dominant, modal mixture, upper-structure tensions, `TonnetzBridge`).
- **`src/harmony/optic_vl.mbt`:** `VoicingIdiom = SatbChorale | JazzRootlessA | JazzRootlessB | QuartalSoWhat | Drop2Open | UpperStructure`, `optic_normalize(chord, mask)`, `voice_spans_with_lets(spans, cfg)` (seam-aware circular block Viterbi DP in `O(|x| * K^3)` with rising `soprano_arc`, parallel/hidden P5/P8 penalties, and tendency-tone resolution).
- **`src/harmony/foreground.mbt`:** `realize_foreground(spans, voicings, style, ctx) -> Array[ForegroundNote]` driving Bass, InnerHarmony, Arpeggio, and LeadMelody from one harmonic spine with passing/neighbor tones, anticipations, and cross-bar `4-3`/`7-6`/`9-8` suspensions.
- **`src/counterpoint/{species,fugue,canon_speac}.mbt`:**
  - `Species = First | Second | Third | Fourth | Fifth`, `InvertibleAt = None | Octave | Tenth | Twelfth`, `SpeacRole = Statement | Preparation | Extension | Antecedent | Consequent`, `PolyScore` over diatonic `@harmony.SpelledPitch`.
  - `solve_species(cantus, cfg, ctx) -> PolyScore raise CounterpointError` (Schottstaedt event-driven B&B + Fibonacci weights + 11 rhythmic cells + Ebcioğlu 6-view/backjump + Strasheela unique phrase peak + `FuelMeter`).
  - `compose_fugue(subject, cfg, ctx) -> PolyScore raise CounterpointError` (6 phases: auto real/tonal answer, invertible CS1/CS2, exposition, circle-of-5ths episodes, middle entries + stretto finder, V-pedal + Picardy cadence).
  - `canon_cascade`, `solve_canon`, `plan_speac_form` (backed by `@harmony.score_spiral_tension`), `audit_polyscore`.

### 2.3 `src/form` & `src/compose` (Layer 3 — Macro-Form & Generative Engines)
- **`src/form/{planner,phrase,orchestrate,director}.mbt`:**
  - `MacroFormKind = Sonata | Rondo(episodes~) | ThemeVariations(count~) | Passacaglia(passes~) | ThroughComposed(total_bars~)`, `CadenceKind = None | HalfCadence | ImperfectAuth | PerfectAuth | Deceptive | Plagal`, `ProlongNode` (GTTM tree, `phi=0.618` climax target, Wundt novelty band `[0.25, 0.50]` centered near `0.382`, pre-climax breath).
  - `MotivicOp` & `PhraseArchetype = Sentence | Period | CompoundPeriod | PassacagliaPass` + GTTM hypermetric accenting.
  - 6-Band Bark-band `Orchestrator` (`B0..B5`), `TextureKind` state machine, `Klangfarbenmelodie` handoffs, and `EnoAdaptiveDirector` (`CoprimeVoiceLoop` with `silence_duty >= 0.4` + per-pass mutation + wired `@score.AdaptiveGraph`/`Stinger`).
- **`src/compose/{voss_pink,lsystem,factor_oracle,sieve_cloud,tonnetz_beam}.mbt`:**
  - `generate_fractal_melody(cfg, scale_pcs, bar_chords)` (metric strong-beat chord gravity + secondary `1/f` rest stream).
  - `expand_lsystem(axiom, rules, generations, seed)` (exact `@time.Rat` duration conservation, `Branch` counterpoint, `cadence_only` guards).
  - `FactorOracle::build(seed_motif)` & `FactorOracle::improvise(..., p_continuity, min_lrs, taboo_window, steps_per_bar, bar_chords, seed)` (O(N) build, beat-phase pruning, Somax2 `TabooMask`, harmonic scoring).
  - `SieveExpr = Residue | Union | Inter | Compl | SymDiff` (`sieve_contains`, `sieve_period`, `sieve_pitch_set`, `sieve_rhythm_onsets`), `generate_stochastic_cloud`, and `beam_search_tonnetz`.

### 2.4 `src/perf` (Layer 4 — Expressive Performance & Groove)
- **`src/perf/kth_rules.mbt`:** `KthRuleWeights`, `PhraseSpan`, `melodic_charge`, `harmonic_charge`, `runner_ritard_time(x_norm, k, q?=3.0)`, `build_sync_melody`, `apply_kth_palette` (Phrase Arch, Final Ritardando, Melodic/Harmonic Charge, High-Loud, Duration Contrast, Punctuation/Leap `dro`, delayed vibrato, `SyncOnMel`).
- **`src/perf/groove.mbt`:** `GrooveStyle = Straight | JazzSwing | FunkPocket | DillaDrunk | SambaBahia | AfroCubanTernary`, `jazz_swing_ratio_drums`, `jazz_swing_ratio_solo`, `PinkHumanizer` (backed by `@time.PinkVoss`, timing jitter capped `sigma <= 10 ms`, velocity range `[0.18, 1.0]`), `apply_groove_and_fills` (4/8/16-bar fills + 2-bar hi-hat wave).
- **`src/perf/player.mbt`:** `pub(open) trait ExpressivePlayer`, `LiteralPlayer`, `BaroquePlayer`/`JazzPlayer`/`OrchestralPlayer`, `KeySig`-aware `Orn` expander (`Trill`, `Mordent`, `Turn`, `Appoggiatura`, `Acciaccatura`, `Arpeggio`), `AutoCurve` emission for `Swell`/`Crescendo`/vibrato/portamento.

### 2.5 `src/synth`, `src/physical`, `src/fx`, `src/engine`, `src/runtime` (Layer 5 — Living Timbre, Realism & 3D Stage)
- **`src/synth/{mod_lfo,mseg,mod_matrix,wavetable}.mbt`:** Zero-alloc 16-sample `CtrRate` `ModMatrix` (16 `ModSlot`s, `AsymSlew`), `Lfo` (delay+fade+polyrhythmic sync+Perlin), `DriftLfo` (variance-normalized OU `1/sqrt(alpha)`), `LorenzChaos` (stereo 3-ODE), `VoiceAnalogSlop` (`vintage`), `MsegEnv` (up to 16 nodes, loop/release, Chowning FM-index env with Carson anti-alias cap), 2D morphing `WavetableSet`, wired `MpeVoiceMod`.
- **`src/physical/{body,exciter,coupled}.mbt`:** `AcousticBodyResonator` (12-mode odd/even stereo `ZdfSvf`, 5 presets), `ExciterBank` (`Plectrum`, `FeltHammer` + keybed thump, `BowStickSlip`, `BreathChiff`), `CoupledStringPair` (passive bridge coupling `gamma in [0.002, 0.025]`, dispersion, curved-bridge flare), `SympatheticBus` (6 chord-tuned waveguides with prime LFOs).
- **`src/fx/{early_reflections,studio_tape,spectral_duck}.mbt`:** `EarlyReflections` (8-tap stereo `4.7..37.5 ms`), `TapeColorStage` (head bump, HF spacing/gap loss, DC-blocked asymmetric ADAA1 even+odd warmth, stochastic wow + 3-harmonic flutter, bounded air floor), `SpectralDucker` (2/3-band dynamic EQ), wired `BbdChorus`/`StereoPhaser`/`PartitionedConvolver`.
- **`src/engine` & `src/runtime`:** Parallel `DepthPlane` sends (`SubDry` 0% wet mono, `Foreground` 30–55 ms pre-delay, `Midground` 12–24 ms, `Background` 0–8 ms), persistent per-track drum/modal voice pools, fractional ITD mic panner, active `AutoCurve`/`TempoMap`/`AdaptiveGraph`/`Stinger` evaluation, and unified `RenderSession::render_block` using real `@synth`/`@phys`/`@fx` voices.

### 2.6 `src/dsl` (Layer 6 — BachBit DSL v2)
- Extends `src/dsl/cst.mbt`, `resolve.mbt`, `signal.mbt`, `mini.mbt`, `eval.mbt`, `lens.mbt`: lossless CST (`cst_print(parse_cst(s).root) == s`), acyclic topological resolver (`W0015..W0022`), `harmony`/`motif`/`let`/`fugue`/`canon`/`section`/`arrange`/`tempo_map`, `+`/`|` operators, OMN sticky dynamics + LilyPond postfixes/slurs/hairpins, `SignalExpr` -> `ScoreV3::AutoCurve`, strict `FuelMeter <= 100_000`.

### 2.7 `src/verify_qa` (Layer 7 — Quantitative Musicality QA v2)
- `src/verify_qa/{idyom_lz,ssm_form,tonal_groove,acoustic_evo,musicality_gate}.mbt`: `evaluate_musicality_qa(score, left, right, profile) -> MusicalityReport` with `MusicalStyleProfile = ClassicalContrapuntal | ElectronicGroove | AmbientEvolving`, exact 10-value verdict (`"passed"` | `"failed"`), composite `0..100` score, symbolic `< 5 ms` MorpheuS fitness entrypoint, and 1 positive + 3 negative controls.

---

## 3. Requirement Evidence Ceiling Matrix

| ID | Package(s) | Ceiling | MARS Row | Verb |
| --- | --- | --- | --- | --- |
| `BB2-001` | `src/music`, `src/verify_kernels` | L2 | `PtmStretchBounds` | `PROVE` |
| `BB2-002` | `src/music`, `src/time` | L0 | `PatControlMapSignals` | `PROVE` |
| `BB2-003` | `src/music` | L0 | `StreamOmnDeterminism` | `PROVE` |
| `BB2-004` | `src/harmony` | L0 | `PtggRohrmeierTonnetz` | `PROVE` |
| `BB2-005` | `src/harmony`, `spec/` | L1 | `OpticSeamViterbi` | `PROVE` |
| `BB2-006` | `src/counterpoint`, `src/verify_kernels` | L2 | `CounterpointInvertibleFugue` | `PROVE` |
| `BB2-007` | `src/form`, `spec/` | L1 | `NarrativeWundtPhiForm` | `PROVE` |
| `BB2-008` | `src/form`, `src/score` | L1 | `BarkOrchestrationDirector` | `PROVE` |
| `BB2-009` | `src/compose`, `src/verify_kernels` | L2 | `LsysOracleSieveInvariants` | `PROVE` |
| `BB2-010` | `src/perf`, `src/verify_kernels` | L2 | `KthRitardSyncOnMel` | `PROVE` |
| `BB2-011` | `src/perf`, `src/time` | L0 | `GroovePinkOrnaments` | `PROVE` |
| `BB2-012` | `src/synth`, `src/verify_kernels` | L2 | `CtrRateModMatrixSafety` | `PROVE` |
| `BB2-013` | `src/physical`, `src/verify_kernels` | L2 | `BodyCoupledPassiveStability` | `PROVE` |
| `BB2-014` | `src/fx`, `src/engine`, `src/runtime`, `spec/` | L1 | `DepthPlaneSubDryPersistent` | `PROVE` |
| `BB2-015` | `src/dsl` | L0 | `DslV2CstCycleFuelRefusal` | `REFUSE` |
| `BB2-016` | `src/verify_qa` | L0 | `MusicalityQaV2Controls` | `PROVE` |
