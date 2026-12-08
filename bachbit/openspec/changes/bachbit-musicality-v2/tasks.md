# Tasks — bachbit-musicality-v2

## Phase A — Quick Wins (Spatial/Drum Fixes, Dormant Wiring, Timbral Life & QA v2 Baseline)

- [ ] **BB2-014** (Parallel 3D DepthPlane ITDG Tape and Persistent Pools) — `src/fx`, `src/engine`, `src/runtime` (`specs/living-timbre-stage/spec.md#requirement-bb2-014-parallel-3d-depthplane-itdg-tape-and-persistent-pools`)
  - Ship `SubDry`/`Foreground`/`Midground`/`Background` parallel send buses with ITDG pre-delay inversion (`FG > MG > BG`), 8-tap `EarlyReflections`, persistent per-track drum/modal pools, wired `AutoCurve`/`AdaptiveGraph`/`BbdChorus`/`StereoPhaser`/`PartitionedConvolver`, and unified `src/runtime::RenderSession`.
- [ ] **BB2-012** (CtrRate ModMatrix 2D Wavetable and MPE Wiring) — `src/synth`, `src/engine`, `src/verify_kernels` (`specs/living-timbre-stage/spec.md#requirement-bb2-012-ctrrate-modmatrix-2d-wavetable-and-mpe-wiring`)
  - Ship zero-alloc 16-sample `CtrRate` `ModMatrix`, `DriftLfo` (OU), `LorenzChaos`, `VoiceAnalogSlop`, Chowning FM-index `MsegEnv`, 2D `WavetableSet`, and live `MpeVoiceMod` wiring with dual-prelude ramp bounds.
- [ ] **BB2-016** (Dual-Domain Musicality QA v2 and Negative Controls) — `src/verify_qa` (`specs/musicality-qa-v2/spec.md#requirement-bb2-016-dual-domain-musicality-qa-v2-and-negative-controls`)
  - Ship `idyom_lz.mbt`, `ssm_form.mbt`, `tonal_groove.mbt`, `acoustic_evo.mbt`, `musicality_gate.mbt` (`LRA >= 7.0 LU` showcase gate, `>= 3.0 LU` sketch floor), `< 5 ms` MorpheuS symbolic oracle, and 1 positive + 3 negative controls.

## Phase B — Core Compositional Engine (Algebraic Media, Harmony/Counterpoint, Performance & DSL v2)

- [ ] **BB2-001** (Euterpea PTM Algebra and Laws) — `src/music`, `src/verify_kernels` (`specs/algebraic-media/spec.md#requirement-bb2-001-euterpea-ptm-algebra-and-laws`)
  - Implement `Music[A]`, canonical `PhraseAttr`/`Control`, structural combinators, 6 PTM algebraic law property tests, and dual-prelude `moon prove` proof for gapless quadratic `stretch` (`x > -1/2`).
- [ ] **BB2-002** (Tidal Strudel Pat ControlMap and Continuous Signals) — `src/music`, `src/time` (`specs/algebraic-media/spec.md#requirement-bb2-002-tidal-strudel-pat-controlmap-and-continuous-signals`)
  - Implement per-event `ControlMap`, continuous signals (`sig_sine`, `sig_perlin2_loop`, `rangex`, `segment`), and higher-order combinators (`every`, `whenmod`, `jux_by`, `off`, `chunk`, `iter`, `ply_with`, `stut_with`, `swing_by`, `ribbon`, `ur`).
- [ ] **BB2-003** (SuperCollider Streams and OMN Phrasing) — `src/music` (`specs/algebraic-media/spec.md#requirement-bb2-003-supercollider-streams-and-omn-phrasing`)
  - Implement deterministic `Stream[A]` (`p_brown`, `p_xrand`, `p_heap`, `p_slide`, `p_accumulation`, `p_markov`, `p_step`, `p_seg`, `Spawner`, `p_mono_artic`), `OmnPhrase`, and circular `Ring[A]`.
- [ ] **BB2-004** (Kulitta PTGG Rohrmeier and Tonnetz Harmony) — `src/harmony` (`specs/harmonic-counterpoint/spec.md#requirement-bb2-004-kulitta-ptgg-rohrmeier-and-tonnetz-harmony`)
  - Implement `grammar.mbt` (PTGG `Let`/`Var`, recursive tonicization, cadential asymmetry `HC`/`Deceptive` vs. `PAC`, tension-scaled reharmonization, `TonnetzBridge`) and multi-role `foreground.mbt`.
- [ ] **BB2-005** (OPTIC Quotient and Seam-Aware Circular Viterbi) — `src/harmony` (`specs/harmonic-counterpoint/spec.md#requirement-bb2-005-optic-quotient-and-seam-aware-circular-viterbi`)
  - Implement `optic_vl.mbt` (O/P/T/I/C normalizations, 6 voicing idioms, rising `soprano_arc`, tendency-tone resolution, and `O(|x| * K^3)` circular block Viterbi solving `Let` repeat seams).
- [ ] **BB2-006** (Species Counterpoint Fugue and SPEAC Canon) — `src/counterpoint`, `src/verify_kernels` (`specs/harmonic-counterpoint/spec.md#requirement-bb2-006-species-counterpoint-fugue-and-speac-canon`)
  - Implement `SpeciesSolver` (1st–5th species, Schottstaedt/Ebcioğlu/Strasheela, invertible octave/10th/12th), 6-phase `FugueArchitect` (auto real/tonal answer), `CanonAndSpeacEngine`, `audit_polyscore`, and `moon prove` invertible arithmetic kernel.
- [ ] **BB2-010** (KTH Phrase Arch Final Ritardando and SyncOnMel) — `src/perf`, `src/verify_kernels` (`specs/expressive-performance/spec.md#requirement-bb2-010-kth-phrase-arch-final-ritardando-and-synconmel`)
  - Implement KTH `PhraseArch`, $q=3$ runner `FinalRitardando` (with `moon prove` monotonicity kernel), `MelodicCharge`/`HarmonicCharge`, `HighLoud`, `DurationContrast`, `Punctuation`/leap `dro`, delayed vibrato, and `SyncOnMel`.
- [ ] **BB2-011** (Non-Isochronous Groove Pink Humanizer and Ornaments) — `src/perf`, `src/time` (`specs/expressive-performance/spec.md#requirement-bb2-011-non-isochronous-groove-pink-humanizer-and-ornaments`)
  - Implement shared `@time.PinkVoss`, Jazz/Funk/Dilla/Samba/Afro-Cuban non-isochronous grooves, capped `1/f` `PinkHumanizer` (`[0.18, 1.0]` dynamic range, 4/8/16-bar fills), and `ExpressivePlayer` realizing all `KeySig`-aware `Orn` constructors.
- [ ] **BB2-015** (DSL v2 Lossless CST Signals and Fuel Safety) — `src/dsl` (`specs/compositional-dsl-v2/spec.md#requirement-bb2-015-dsl-v2-lossless-cst-signals-and-fuel-safety`)
  - Wire `src/dsl/moon.pkg` to T0–T2 packages; ship lossless `.wzr` v2 CST, acyclic resolver (`W0015..W0022`), `harmony`/`motif`/`fugue`/`section`/`arrange`/`tempo_map`, OMN+LilyPond inline marks, `SignalExpr -> AutoCurve`, `FuelMeter`, lenses, and 100% v1 backwards-compatibility gate.

## Phase C — Full BachBit v2 (Macro-Form, Fractal/Stochastic Generators, Acoustic Realism & Showcases)

- [ ] **BB2-007** (Narrative Form Wundt Novelty and Golden Climax) — `src/form` (`specs/macro-form-generative/spec.md#requirement-bb2-007-narrative-form-wundt-novelty-and-golden-climax`)
  - Implement `NarrativeFormPlanner` (Sonata/Rondo/Variations/Passacaglia/ThroughComposed, $\phi=0.618$ climax + pre-climax breath, Wundt ~38.2% novelty budgeter) and Caplin Sentence/Period `MotivicPhraseEngine`.
- [ ] **BB2-008** (Bark Orchestration and Eno Adaptive Director) — `src/form`, `src/score` (`specs/macro-form-generative/spec.md#requirement-bb2-008-bark-orchestration-and-eno-adaptive-director`)
  - Implement 6-Band Bark-band `Orchestrator` (texture state machine, `Klangfarbenmelodie`, antiphony, register wedges) and `EnoAdaptiveDirector` (coprime `silence_duty >= 0.4` loops, per-pass mutation, wired `AdaptiveGraph`/`Stinger`).
- [ ] **BB2-009** (Pink Fractal Lsystem Factor Oracle and Sieves) — `src/compose`, `src/verify_kernels` (`specs/macro-form-generative/spec.md#requirement-bb2-009-pink-fractal-lsystem-factor-oracle-and-sieves`)
  - Implement `voss_pink` fractal melodies, duration-conserving `lsystem`, `FactorOracle` (Somax2 `TabooMask` + beat-phase pruning), `SieveExpr`/Poisson-Cauchy clouds, `beam_search_tonnetz`, and `moon prove` duration-conservation/oracle/sieve kernels.
- [ ] **BB2-013** (Acoustic Body Exciter Coupled Strings and Sympathetic Bus) — `src/physical`, `src/fx`, `src/verify_kernels` (`specs/living-timbre-stage/spec.md#requirement-bb2-013-acoustic-body-exciter-coupled-strings-and-sympathetic-bus`)
  - Implement `AcousticBodyResonator` (12-mode odd/even stereo SVF), `ExciterBank` (`Plectrum`, `FeltHammer` + keybed thump, `BowStickSlip`, `BreathChiff`), `CoupledStringPair` (passive bridge `moon prove` bound, dispersion, curved bridge), `SympatheticBus`, `TapeColorStage`, `SpectralDucker`, and upgrade all 5 showcase `.wzr` compositions to 64–128 bar v2 concert pieces passing `BB2-016` (`LRA >= 7.0 LU`).
