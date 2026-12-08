# BachBit v2 Musicality Master Design Blueprint

- **Scope:** Unified architectural synthesis of 12 Wave 4 research & forensic-audit cells (`cell-01`..`cell-12`) backed by `210` SHA-256-verified primary sources (`196` unique URLs, `0` hash mismatches in [`MASTER-SOURCES-V2.tsv`](file:///home/charl/code/walzer-moonbit-research/musicality-v2/MASTER-SOURCES-V2.tsv)).
- **Target Module:** `hoskinson/bachbit` (`/home/charl/code/bachbit`, MoonBit 1.0 RC1, `source = "src"`, zero external runtime deps, bit-exact deterministic across `native`, `js`, `wasm`, `wasm-gc`).
- **Design Goal:** Transform BachBit from a technically clean 16-bar loop synthesizer into an expressive, formally verified **2–5 minute algorithmic composition & studio-grade acoustic rendering platform**.

---

## 1. Honest Post-Mortem of BachBit v1 (Measured & Code-Verified Smoking Guns)

Forensic code audits of `/home/charl/code/bachbit/src/` + `examples/*.wzr` and acoustic measurements of all five 48 kHz rendered WAVs in `/home/charl/code/bachbit/artifacts/` expose why BachBit v1 sounds simple, repetitive, and mechanical despite containing strong low-level DSP primitives.

### 1.1 Measured Acoustic Failure Modes (48 kHz Showcase WAVs)

| Track (BPM, 16 bars) | Intro (0–3) RMS | Build (4–7) RMS | Climax (8–13) RMS | Outro (14–15) RMS | Bar RMS Span | Side/Mid (Intro -> Climax) | Silence (`<-30 dB`, 50 ms) | Crest |
|---|---|---|---|---|---|---|---|---|
| `alpine-morning` (102) | `-28.7 dB` | `-16.2 dB` | **`-16.3 dB`** | `-18.9 dB` | `15.1 dB` | `-7.4 -> -11.9 dB` (narrower) | `8.5%` | `14.4 dB` |
| `bachbit-prelude` (108) | `-18.9 dB` | `-18.0 dB` | `-15.8 dB` | **`-14.3 dB`** | `8.5 dB` | `-13.0 -> -8.5 dB` | **`0.0%`** | `12.4 dB` |
| `cathedral-sunrise` (92) | `-16.0 dB` | `-14.8 dB` | `-14.4 dB` | `-15.2 dB` | **`3.4 dB`** | `-19.2 -> -12.3 dB` | **`0.0%`** | `12.4 dB` |
| `moonlight-drive` (118) | `-17.4 dB` | `-14.3 dB` | **`-14.4 dB`** | **`-14.4 dB`** | `6.1 dB` | `-12.4 -> -10.7 dB` | **`0.0%`** | `13.3 dB` |
| `velvet-fractals` (126) | `-14.8 dB` | `-13.9 dB` | **`-14.0 dB`** | `-19.5 dB` | `10.2 dB` | `-17.0 -> -14.2 dB` | **`0.0%`** | `13.5 dB` |

### 1.2 Ten Code-Verified Architectural Smoking Guns

1. **`src/dsl` Never Imports `src/time::Pat[A]` or `src/harmony` (`src/dsl/moon.pkg`, `src/dsl/eval.mbt:532-571,840-945`, `src/engine/engine.mbt:324`):**
   - `src/dsl/moon.pkg` contains only `pkgtype(kind: "library")` (zero internal imports); `engine.mbt:324` leaves a dead `let _ = @time.Rat::from_int(0)` stub.
   - `eval.mbt` eagerly flattens mini-notation strings into static `Array[ParsedEvent]` with scalar-only `TrackParams` (no per-event parameter map), hardcoded 3-string `every` (`"rev"`, `"fast2"`, `"slow2"`), and zero continuous signals despite `Hap.whole : Span?` already existing in `src/time`.
2. **Rich Core Machinery Built in `src/` Is Completely Unwired in `engine.mbt`:**
   - `ScoreV3::AutoCurve` (`MAX_CURVES_PER_EVENT=16`, `MAX_BREAKPOINTS=1024`) -> `engine.mbt:241-293` emits `automation: []` on every note; `render_score` (`engine.mbt:955-1066`) never evaluates a curve.
   - `AdaptiveGraph`, `TransitionRule`, `Stinger` -> `engine.mbt:364` hardcodes `adaptive: @score.AdaptiveGraph::empty()`.
   - `MpeRouter` / `MpeVoiceMod` -> never instantiated; `engine.mbt:966-971` passes immutable scalar `v.freq_hz` forever.
   - `WavetableBank` -> omitted from `ActiveVoiceKind` (`engine.mbt:438-451`); only 1D mipmaps exist (no 2D Z-morph).
   - `BbdChorus`, `StereoPhaser`, `PartitionedConvolver` in `src/fx/` -> never wired into `OrbitBus` or voice chains.
   - `tonnetz.mbt`, `score_spiral_tension`, `generate_constrained` in `src/harmony/` -> never invoked by composition or DSL.
3. **Cold-Instantiated Drums & Modal Voices Destroy Persistent Resonators (`src/engine/engine.mbt:616-641`):**
   - `spawn_voice()` calls `Kick808::new()`, `Snare909::new()`, `HiHatMetal::new()`, `Clap909::new()`, and `ModalBank::new()` on every single hit with hardcoded `hardness=0.7`, `pluck_pos=0.28`, resetting resonator state to zero and causing sterile "machine-gun" hits.
4. **Naked Strings, Generic Exciters & Live Runtime Bypass (`src/physical/waveguide.mbt:203-324`, `src/runtime/session.mbt:178-334`):**
   - `WaveguideString::tick()` outputs raw string displacement with no wooden body resonator, zero stiffness dispersion (`set_dispersion` never called), no coupled strings, no sympathetic halo, and a 1-pole white-noise pluck burst.
   - `src/runtime/session.mbt:178-334` (`RenderSession::render_block`) bypasses `src/synth`, `src/physical`, and `src/fx` completely, evaluating naive un-antialiased saw/square/triangle/sine waves with trapezoidal envelopes.
5. **Wall-to-Wall Loudness Fatigue, `0.0%` Silence & Inverted Dynamic Arcs (`artifacts/*.wav`, `engine.mbt:211-235`):**
   - `4/5` rendered WAVs have **`0.0%`** negative-space windows (`<-30 dB`), preventing cochlear forward-masking reset (~100 ms).
   - `bachbit-prelude` outro (`-14.3 dB`) is **`+1.5 dB` louder than its climax** (`-15.8 dB`); `cathedral-sunrise` spans only `3.4 dB` total; `moonlight-drive`, `velvet-fractals`, and `alpine-morning` have climaxes `0.1 dB` quieter than their builds; `alpine-morning` narrows its stereo width at climax (`-7.4 -> -11.9 dB`).
6. **Sub-Bass Polluted by Orbit Reverb & Collapsed 3D Soundstage (`engine.mbt:148-176, 726-761, 1070-1081`, `src/fx/reverb.mbt:135-177`):**
   - `compile_to_score` aggregates `room`/`rt60`/`delay` via `max()` across tracks sharing an orbit: `bachbit-prelude.wzr` drowns `organ_pedal` in `3.0 s` lute reverb on `orbit(1)`; `alpine-morning.wzr` drowns `bass_folk` in `2.4 s` harp reverb + dotted-eighth delay on `orbit(1)`.
   - All orbits run `ducker -> delay -> reverb -> imager` strictly in series with identical `15 ms` pre-delay, `5200 Hz` damping, static `width=1.1`, zero Early Reflections (`4–38 ms`), mono correlated voices `(x, x)`, and symmetric odd-only `AdaaTanh` saturation.
7. **Static 1–4 Bar Loops, Contrapuntal Collisions & Zero Tonal Connection (`examples/*.wzr`, `voice_leading.mbt:196-306`, `hotswap.mbt:190-217`):**
   - Pieces are 16-bar additive `.during(a, b)` stacks repeating literal 1–4 bar loops (`hotswap.mbt:190` replays Pass 1 bit-identically on Pass 2; `velvet-fractals` contains zero fractals/L-systems).
   - `bachbit-prelude.wzr` stacks 4 straight 8th-note loops with zero imitation/answers, zero 4th-species suspensions, and an unprepared **false relation (`C` natural vs. `C#`)** in bar 8 beat 3 (`fugue_vibes` vs. `tzfm_solo`).
   - Static 4-chord loops saturate Tonal Focus (~1.0) while collapsing Tonal Connection ($\lambda^* \approx 0$); static Viterbi over repeating chords traps voicings in a fixed-point MIDI limit cycle inside `[48, 76]`.
8. **Metronomic Grid, Crushed Velocity & Zero Articulation/Ornaments (`engine.mbt:228-259, 704`, `dsl/types.mbt:127-137`):**
   - Single global constant `cps` (zero rubato, phrase arch, swing, pocket offset, or cadential ritardando).
   - Velocity crushed to `[0.55, 1.0]` (~5.2 dB) via fixed downbeat/offbeat hash jitter (`0.94`/`0.80 ± 0.07`) repeated identically each pass; `100%` grid-slot note durations (`bar_end - bar_start`); zero staccato/legato/slurs/ornaments.
9. **Frozen Static Timbre & Zero Multi-Timescale Modulation (`engine.mbt:460-476, 571-595, 1026`):**
   - `ActiveVoice` holds one `AdsrEnv` only; zero LFOs, zero MSEGs, zero `1/f`/OU thermal drift, zero Lorenz chaos, zero analog component tolerance ("vintage slop"), constant 2-op FM index, frozen pulse width, zero keyboard tracking, and amplitude-only velocity.
10. **Technical QA v1 Passes Both Boring Loops and Random Noise (`src/verify_qa`):**
    - `evaluate_stereo_qa` checks only NaN/Inf, DC, 4x true peak, RMS, and scalar centroid: both a 32x identical 1-bar C-major arpeggio and uniformly random chromatic pitches receive `verdict = "passed"`.

---

## 2. The Unified BachBit v2 Compositional Architecture (7-Layer Stack)

To eliminate duplicate structs across the 12 cell proposals and prevent MoonBit package cycles, BachBit v2 unifies all capabilities into one strict, acyclic **7-Layer Stack** over `hoskinson/bachbit`.

```
Layer 7: Quantitative Musicality QA v2     [src/verify_qa]  (ScoreV3 + Stereo PCM + MorpheuS oracle)
Layer 6: BachBit DSL v2 (.wzr v2)          [src/dsl]        (Lossless CST, FuelMeter, Signal->AutoCurve)
Layer 5: Living Timbre, Realism & 3D Stage [src/synth, src/physical, src/fx, src/engine, src/runtime]
Layer 4: Expressive Performance & Groove   [src/perf]       (KTH rules, SyncOnMel, Groove, 1/f, Player)
Layer 3: Macro-Form & Generative Engines   [src/form, src/compose] (ITPRA/Wundt/phi, Caplin, 1/f, L-sys, FO, Sieves, Eno)
Layer 2: Harmonic Grammars & Counterpoint  [src/harmony, src/counterpoint] (PTGG, Rohrmeier, OPTIC, Fux/Fugue/SPEAC)
Layer 1: Algebraic Media & Combinators     [src/time, src/music] (Music[A] PTM, Pat[ControlMap], Signals, Stream[A], OMN)
```

---

### Layer 1: Algebraic Media & Higher-Order Combinators (`src/time` + `src/music`)

Replaces `src/dsl`'s flat `Array[ParsedEvent]` with a unified rational-time algebraic IR bridging HSoM/Euterpea, TidalCycles/Strudel, SuperCollider, Opusmodus OMN, and Sonic Pi.

- **Shared Deterministic Foundations (`src/time`):** Existing exact `Rat`, `Span`, `Hap[A]` (`whole : Span?`), `Pat[A]`, plus shared `SplitMix64` and O(1) trailing-zeros generalized **Voss-McCartney `PinkVoss`** ($\alpha \in [0, 2]$, row weights $w_k = 2^{k(\alpha - 1)/2}$, strictly bounded single-row updates).
- **HSoM / Euterpea `Music[A]` PTM Algebra (`src/music/ptm.mbt`):**
  - Core ADT: `Music[A] = Note(Rat, A) | Rest(Rat) | Seq(Music[A], Music[A]) | Par(Music[A], Music[A]) | Modify(Control, Music[A])`.
  - Canonical expressive vocabulary (single source of truth reused by Layers 4 & 6):
    - `Dynamic`: `Accent(Rat) | Crescendo(Rat) | Diminuendo(Rat) | Loudness(Double) | Swell(peak~ : Rat, boost~ : Rat)`
    - `TempoCurve`: `Ritardando(Rat) | Accelerando(Rat)` (guarded $x > -1/2$ to prevent Euterpea's negative-duration bug!)
    - `Articulation`: `Normal | Staccato(Rat) | Legato(Rat) | Slurred(Rat) | Tenuto | Marcato(Rat) | Ghost`
    - `Ornament`: `Trill(step~, sub_dur~) | Mordent(step~, frac~) | Turn(frac~) | Appoggiatura(step~, frac~) | Acciaccatura(step~, frac~) | Arpeggio(up~, spread~)`
    - `PhraseAttr = Dyn(Dynamic) | Tmp(TempoCurve) | Art(Articulation) | Orn(Ornament)`
    - `Control = Tempo(Rat) | Transpose(Int32) | DiatonicTranspose(Int32) | Instrument(String) | KeySig(root~, mode~) | Phrase(Array[PhraseAttr]) | PlayerName(String)`
  - Combinators: `dur`, `line`, `chord`, `offset`, `times`, `retro` (right-aligned padding `Rest(|d1-d2|)`), `invert_chromatic`, `invert_diatonic`, `cut` (zero-dur -> `Rest(0)`), `remove`, `remove_zeros`, `par_trunc` (`/=:` ), `rep(f, g, n, m)` (generalized canon/cascade), `m_map`, `m_fold`, plus bidirectional `pat_to_music` / `music_to_pat`.
  - **6 Verified PTM Laws:** Tempo/Transpose homomorphisms & distribution, `(Seq, Rest 0)` monoid, `(Par, Rest 0)` commutative monoid, duration-matched interchange, `retro`/`invert` involutions, and gapless quadratic `stretch` continuity ($t'_i + d'_i = t'_{i+1}$, $d'_i > 0$ for $x > -1/2$).
- **Tidal / Strudel `Pat[ControlMap]` & Continuous Signals (`src/music/pat_ops.mbt`):**
  - Per-event `ControlMap` (`note`, `sound`, `velocity`, `gain`, `pan`, `lpf`, `hpf`, `resonance`, `fm`, `fmh`, `legato`, `room`, `delay`, `delayfb`, `orbit`, `cut`, `articulation`), merged structure-preservingly via `@time.combine_with(KeepLeft, ...)`.
  - Continuous signals (`Hap.whole = None`): `sig_sine`, `sig_cosine`, `sig_tri`, `sig_saw`, `sig_rand`, `sig_perlin`, **`sig_perlin2_loop`** (seamless cyclic 2D circular Perlin with zero boundary jump), `range`, **`rangex`** (`lo * (hi/lo)^x` log-perceptual Hz scaling), `segment`.
  - True higher-order combinators accepting `(Pat[A]) -> Pat[A]`: `every`, `whenmod`, `when`, `sometimes_by`, `some_cycles_by`, `degrade_by`, `jux_by`, `off`, `superimpose`, `chunk`, `iter`, `palindrome`, `ply_with`, `stut_with`, `inside`, `outside`, `swing_by`, `ribbon`, `bite`, `ur` (meta-pattern macro-form).
- **SuperCollider / Common Music `Stream[A]` & Opusmodus OMN / Sonic Pi Rings (`src/music/stream.mbt`, `src/music/omn.mbt`):**
  - Deterministic seeded pull-streams: `p_seq`, `p_ser`, `p_xrand`, `p_wrand`, `p_heap(no_seam_repeat=true)`, `p_brown`, `p_gauss`, `p_slide`, `p_accumulation`, `p_markov`, **`p_step`** (decoupled shared harmonic rhythm), **`p_seg`** (multi-bar parametric envelopes with `Linear|Exp|Sine|Welch|Step|Power`), `Spawner` (`par`/`seq`/`wait`), and **`p_mono_artic`** (`legato >= 1.0` portamento slur vs. `< 1.0` re-articulation).
  - `OmnPhrase` orthogonal `(lengths, pitches, velocities, articulations)` factoring (`apply_hairpin`, `apply_length_articulation`, `vector_to_scale_pitches`) + immutable circular `Ring[A]` (`at`, `reflect`, `mirror`, `knit`, `ring_spread`) for coprime polymetric cursors.

---

### Layer 2: Harmonic Grammars & Counterpoint Solvers (`src/harmony` + `src/counterpoint`)

Replaces hardcoded 4-chord loops and homophonic block slabs with ONE shared evolving harmonic spine plus genuine multi-voice baroque/modern counterpoint.

#### Layer 2a: Harmonic Grammars & Voice-Leading Geometry (`src/harmony/`)
- **Kulitta PTGG + Rohrmeier Recursive Syntax (`src/harmony/grammar.mbt`):**
  - `PtggTerm = Nt(func~, degree~, param~) | Let(id~, binding~, body~) | Var(id~)` where `MusicParam` carries exact rational `(dur, onset, total)`, local `(key_pc, mode)` for **recursive tonicization** (`V/V`, `V/vi`, `ii-V/IV`), and macro `tension`.
  - Enforces **cadential asymmetry** (antecedent `CadHalf` / `CadDeceptive V->vi/bVI` vs. consequent `CadAuth PD->D->T`), `is_phrase_final` harmonic-rhythm acceleration, and `Let`/`Var` thematic recurrence (`A(HC) -> A'(AC) -> B(TonnetzBridge) -> A''(climax AC)`).
  - Tension-scaled reharmonization (`reharmonize_spans`): tritone substitution (`V7 -> bII7#11`), backdoor dominant (`bVII9 -> I`), Flieder modal mixture (`iv7`, `bVImaj7`), and upper-structure extensions (`<0.3` triad/add9 -> `0.3..0.65` 7th/9th -> `>0.65` 13th/`#11`/altered).
  - Directly raises Xu-Hall-Rohrmeier **Tonal Connection** ($\lambda^* > 0$) without losing Tonal Focus.
- **OPTIC Quotient Spaces & Seam-Aware Circular Viterbi DP (`src/harmony/optic_vl.mbt`):**
  - Exact Callender-Quinn-Tymoczko **O, P, T, I, C** normalizations (`norm_op`, `norm_opc`, `norm_opt`, `norm_optic`) and voicing idioms (`SatbChorale`, `JazzRootlessA/B`, `QuartalSoWhat`, `Drop2Open`, `UpperStructure`).
  - **Solves Kulitta `Search.lhs:371`'s repeat-seam bug:** Standard Viterbi runs $O(T \cdot K^2)$ minimizing Tymoczko $L_1$ + `|soprano - soprano_arc[t]|` (breaking the v1 periodic limit cycle!) + parallel/hidden P5/P8 + **tendency-tone resolution** ($\hat{7} \to \hat{1}$, chordal 7th $\to$ down step) + low-interval limits. For `Let`-bound repeating blocks (`let_group = Some(g)`), **circular boundary Viterbi** fixes $k_0 \in 0..<K$ and minimizes internal + seam cost $c(v_{\text{end}}, v_{k_0})$ in exact $O(|x| \cdot K^3)$ polynomial time.
- **Kulitta Multi-Track Foreground Realizer (`src/harmony/foreground.mbt`):**
  - Drives Bass, InnerHarmony, Arpeggio, and LeadMelody from the **exact same `Array[HarmonicSpan]` + `Voicing` timeline**.
  - Inserts `shared_scale_pitches` passing tones, neighbor tones, anticipations, and cross-bar `4-3`/`7-6`/`9-8` suspensions with voice-stratified activity (Soprano 40% -> Alto 30% -> Tenor 10% -> Bass 0%) and dissonance micro-dynamics (`1.12x` lean -> `0.88x` resolution).
- **Neo-Riemannian Tonnetz Bridges (`src/harmony/tonnetz.mbt` wired):** Combines functional fifth gravity at phrase boundaries with `P/L/R/N/S/H` chromatic mediant cycles (`PL`, `PR`, `LP`, `H`) in B-sections.

#### Layer 2b: Species Counterpoint, Fugue Architect & Canons (`src/counterpoint/`)
All solvers operate on diatonic `SpelledPitch` (`step`, `midi`, `fifths_k`) so intervals (m3 vs. aug2, cross-relations, raised harmonic-minor $\hat{7}$) are exact.
- **Solver 1 — `SpeciesSolver` (`src/counterpoint/species.mbt`):**
  - Fux 1st–5th species combining **Bill Schottstaedt STAN-M-19** (asynchronous event-driven time-slice B&B, hard `INF` pruning, Fibonacci soft weights `1, 2, 3, 5, 8, 13, 21, 34`, 11 5th-species rhythmic cells `RhyPat[0..10]`), **Kemal Ebcioğlu CHORAL** (6 synchronized views: chord skeleton, 8th-note fill-in, vertical time-slice, melodic & merged melodic strings banning 3-note 7ths/9ths and non-Bach false relations, dependency-directed backjumping), and **Strasheela** (`<= 1:2` adjacent duration ratios, **Schoenberg unique phrase peak & valley**, hard `FuelMeter` `< 5 ms` native / `< 15 ms` Wasm).
  - Enforces **Invertible Projection** at construction: `Octave` ($d' = 9 - d$: bans unprepared 5ths), `Tenth` ($d' = 11 - d$: bans parallel 3rds/6ths), `Twelfth` ($d' = 13 - d$: treats 6ths as prepared suspensions).
- **Solver 2 — `FugueArchitect` (`src/counterpoint/fugue.mbt`):**
  - 6-phase deterministic composer: (1) Subject analysis & **Real vs. Tonal Answer** mutation (opening $\hat{5}$, $\hat{1}\leftrightarrow\hat{5}$ head leap, or modulating tail mutates $\hat{5}\to\hat{1}$ / $\hat{1}\to\hat{5}$ before pivot), (2) Invertible `CS1`/`CS2` with complementary rhythm (`complement_rhythm(subject)`), (3) Staggered Exposition + optional modulating Codetta, (4) Motivic **descending circle-of-fifths Episodes** with `7-6`/`4-3` suspension chains, (5) Permuted Middle Entries in closely related keys (`III`, `iv`/`v` or `vi`, `IV`, `ii`) + collision-free **Stretto** lag finder ($\Delta t \in \{2, 4, 6, 8\}$ ticks), (6) Dominant $\hat{5}$ Pedal -> Tonic $\hat{1}$ + Picardy third cadence.
- **Solver 3 — `CanonAndSpeacEngine` (`src/counterpoint/canon_speac.mbt`):**
  - Algebraic canon transforms (`retro`, `invert_diatonic`, `augment`, `canon_cascade` for strict, crab, mirror, mensuration, spiral *per tonos*, and perpetual canons) backed by Strasheela-style `solve_canon` self-consistency checking.
  - **Cope SPEAC Planner (`Statement | Preparation | Extension | Antecedent | Consequent`)** driven directly by BachBit's existing **`@harm.score_spiral_tension`**, forbidding monotonous plateaus (`> 2` consecutive `E` bars) and inserting idiomatic Bach cadential signatures at `A -> C` arrivals.

---

### Layer 3: Macro-Form & Generative Engines (`src/form` + `src/compose`)

Turns 16-bar flat stacks into **2–5 minute (64–160 bar) expectation-managed narratives** calibrated to music cognition and fractal mathematics.

#### Layer 3a: Cognitive Macro-Form & Orchestration (`src/form/`)
- **Cognitive Laws Enforced:**
  - **Huron ITPRA & Cheung 2D $(H, I)$ Surface:** Oscillate deliberately across the two high-pleasure off-diagonal quadrants — establish low-$H$ familiarity -> inject calibrated high-$I$ twists (deceptive cadence, modal shift, pre-climax breath) -> build high-$H$ development -> deliver low-$I$ structural relief.
  - **Berlyne Inverted-U Wundt Curve / Pragmatic Information:** Target interior novelty optimum **$N^* = 1 - \phi^{-1} \approx 0.382$** (~62% recognizable confirmation, ~38% structured novelty; rolling Wundt budget band `[0.25, 0.50]`).
  - **Golden-Ratio Climax ($\phi \approx 0.618$):** Place primary registral/dynamic/harmonic peak in `[0.55, 0.72]` of total duration, preceded by a `0.5–2` beat **pre-climax breath/drop** (contrastive valence) and followed by a reverse-diminuendo denouement (`outro <= climax - 3 dB`).
- **`NarrativeFormPlanner` (`src/form/planner.mbt`):** Compiles `Sonata`, `Rondo(episodes)`, `ThemeVariations(count)`, `Passacaglia(passes)`, and `ThroughComposed(total_bars)` into a GTTM `ProlongNode` tree (`key_offset_semis`, `mode_shift`, `target_tension`, `target_novelty`, `cadence`, `pre_arrival_breath_beats`, `rubato_end_ratio`), emitting continuous section-level `AutoCurve`s and piecewise `TempoMap`s.
- **`MotivicPhraseEngine` (`src/form/phrase.mbt`):** Compiles **Caplin Sentences** (`Presentation b.i.+b.i.' -> Continuation: Fragment + Sequence + 2x harmonic rhythm + Liquidate -> Cadence`) and **Periods / Compound Periods** (`Antecedent HC -> Consequent PAC/Deceptive`) using algebraic `MotivicOp`s (`DiatonicTranspose`, `Sequence`, `Fragment`, `Liquidate`, `RhythmicScale`, `Invert`, `Retrograde`, `IntervalExpand`) and GTTM multiplicative hypermetric weighting (`bar 1 > 3 > 2,4`).
- **6-Band Bark-Band Algorithmic Orchestrator (`src/form/orchestrate.mbt`):** Enforces Rimsky-Korsakov/Bregman ASA laws across `B0 Sub (25–90 Hz, max 1 mono dry)`, `B1 Bass (90–220 Hz, HPF pads >= 180 Hz)`, `B2 Low-Mid (220–550 Hz, max 1–2)`, `B3 Core Mid (550–2000 Hz, 1 foreground + 1 recessed)`, `B4 Presence (2–6 kHz)`, `B5 Air (6–18 kHz)`. Drives a 6-state **Texture Arc** (`Monophony -> MelodyAccomp -> Antiphony/Polyphony -> Breakdown -> Tutti Climax -> Morendo`) with `Klangfarbenmelodie` phrase handoffs and diverging register wedges on crescendos.
- **`EnoAdaptiveDirector` (`src/form/director.mbt`):** Pairs pairwise near-coprime ambient `CoprimeVoiceLoop`s (`17.7, 19.7, 21.3` beats with enforced `silence_duty in [0.35, 0.85]`) with per-pass Passacaglia mutations (fixing `hotswap.mbt`'s verbatim loop repeat) and wires `@score.AdaptiveGraph` (`select_transition` + `schedule_stinger_quantized`) for beat-quantized section pickups.

#### Layer 3b: Fractal, Grammar & Stochastic Generators (`src/compose/`)
- **`1/f` Voss-McCartney Scale-Constrained Melody (`src/compose/voss_pink.mbt`):** Maps generalized `PinkVoss` ($\alpha \in [0, 2]$) onto phrase-arched scale degrees with strong-beat chord-tone gravity, weak-beat scale/sieve passing tones, and a slow secondary `1/f` density/rest stream.
- **Duration-Conserving Parametric Stochastic L-Systems (`src/compose/lsystem.mbt`):** Exact `@time.Rat` duration conservation ($\sum r_i = 1$ per rule) prevents barline drift; supports Prusinkiewicz `Branch([...])` polyphonic voices, Hudak transformation-composing rules (`:+` / `:.`), relative scale-degree rewrites, and `cadence_only` terminal resolution guards.
- **IRCAM Factor Oracle / Somax2 Improviser (`src/compose/factor_oracle.mbt`):** $O(N)$ incremental DAG construction (`trn`, `sfx`, `rsfx`, `lrs`) over transposition-invariant `OracleSymbol(degree_interval, dur_ticks, beat_phase, chord_func)`; recombination balances continuity ($p_{\text{cont}} \in [0.6, 0.88]$) against suffix jumps (`lrs >= min_lrs`) with **metrical beat-phase pruning**, Somax2 sliding **`TabooMask`** anti-looping, and chord compatibility scoring.
- **Xenakis Boolean Sieves & Stochastic Clouds (`src/compose/sieve_cloud.mbt`):** Full algebra `Residue(M@I) | Union | Inter | Compl | SymDiff` with exact `lcm` period generating non-octaving microtonal pitch scales (19-EDO / 31-EDO / Bohlen-Pierce) and long-period polymetric rhythm grids, plus Poisson/Cauchy density clouds constrained to active sieves.
- **Constrained Tonnetz Beam Search (`src/compose/tonnetz_beam.mbt`):** Beam search ($K = 16\text{--}32$) over `{P, L, R, N, S, H, Dom7, DiatonicStep}` minimizing Spiral-Array tension-arch error + voice-leading distance + taboo penalty + final tonic cadence.

---

### Layer 4: Expressive Performance & Groove (`src/perf`)

Inserted as a pure, deterministic **Performance Compilation Pass** between symbolic composition / DSL lowering and `render_score()`, replacing flat quantized grid placement and white-noise hash jitter.

- **KTH Director Musices Rule Pipeline (`src/perf/kth_rules.mbt`):**
  - **Phrase Arch (Levels 4–7):** Quadratic power-law accelerando into `turn_frac` (`+0.5 k dB`) and ritardando out (`+0.2 k * nextboundscale`, `-1.0 k dB`).
  - **Runner-Deceleration Final Ritardando (Friberg & Sundberg 1999):** Span $L = 1300|k|$ ms, final tempo $v_{\text{end}} = 1/(1 + 3k)$, kinematic exponent $q = 3$, $\kappa = v_{\text{end}}^q - 1$:
    $$t(x) = \frac{q}{(q-1)\kappa}\left[(1 + \kappa x)^{(q-1)/q} - 1\right]$$
  - **Melodic Charge ($C_M \in [0, 6.5]$) & Harmonic Charge ($C_H \in [0, 7.5]$):** Lengthens tonally remarkable scale degrees by $(1 + \frac{2}{300} C_M k)$, ramps loudness smoothly toward tense chords (`hsl`), and couples vibrato extent/rate to tension.
  - **Micro-Differentiation & Articulation:** Compressed `HighLoud` ($\pm 0.60 k \sqrt{|\Delta f_0|}$ dB), `DurationContrast` (sharpens short/long contrast), `Punctuation` & melodic-leap `dro` breathing micropauses ($2 < |\Delta f_0| \le 9$ semitones), and **delayed violin/lead vibrato** (inactive on IOI $\le 350$ ms; onset delay ramping `0..600 ms` across `350..1500 ms` IOI).
  - **`SyncOnMel` Polyphonic Synchronization:** Extracts the virtual sync-track (shortest IOI, ties broken by highest $C_M$), runs all timing warps once, and snaps/interpolates companion voices within `±0.5 ms` so rubato locks across counterpoint.
- **Non-Isochronous Groove, `1/f` Humanizer & Turnaround Fills (`src/perf/groove.mbt`):**
  - Empirically grounded non-isochronous grids (Datseris 2019 & Senn 2016 prove consistent grids + tight microtiming beat white-noise jitter):
    - **Jazz Swing (Friberg & Sundström 2002):** Tempo-proportional LS ratios $R_{\text{drums}} = \text{clamp}(4.9396 - 0.0124\cdot\text{BPM}, 1.0, 3.6)$ and $R_{\text{solo}} = \text{clamp}(2.0483 - 0.0031\cdot\text{BPM}, 1.0, 2.2)$, soloist downbeat lag $95.68 - 0.2718\cdot\text{BPM}$ ms, bass lag $31.24 - 0.057\cdot\text{BPM}$ ms.
    - **Funk Pocket:** `52–56%` 16th feel, ghost notes (`vel 0.18–0.34`), laid-back snare (`+12..25 ms`), 2-bar hi-hat amplitude/openness wave (Räsänen 2015).
    - **J Dilla ("Drunk"):** Straight/pushed hats (`-10..0 ms`) vs. dragging snare (`+18..38 ms`) & shifted kick (`-15..+25 ms`).
    - **Brazilian Samba (`MSML`):** Anticipated 3rd/4th 16ths (`-15..-30 ms`) with 4-step accent contour.
    - **Afro-Cuban Ternary (`SFL`):** Non-isochronous `28:33:39%` ratio over steady clave (`±3 ms`).
  - **`PinkHumanizer` (shared `@time.PinkVoss`):** Replaces white-noise hash jitter with correlated `1/f` microtiming (strictly capped $\sigma \le 6\text{--}10\text{ ms}$) and dynamic contour expanding velocity from `[0.55, 1.0]` to **`[0.18, 1.0]` (~15 dB)** with metric hierarchy (`1 > 3 > 2,4 > 8ths > ghosts`) and automatic **4/8/16-bar turnaround fills** + pre-downbeat breath cutouts.
- **Euterpea `ExpressivePlayer` & Ornament Realizer (`src/perf/player.mbt`):**
  - `LiteralPlayer` (exact oracle) vs. `ExpressivePlayer` (Baroque / Jazz / Orchestral presets).
  - Expands all `KeySig`-aware `Orn` constructors (`Trill`, `Mordent`, `Turn`, `Appoggiatura`, `Acciaccatura`, `Arpeggio`) — surpassing stock Euterpea2 — and emits `EventV3.automation` `AutoCurve`s for `Swell`, `Crescendo`, delayed vibrato (`mpe_bend`), and velocity-coupled brightness.

---

### Layer 5: Living Timbre, Sonic Realism & 3D Staging (`src/synth`, `src/physical`, `src/fx`, `src/engine`, `src/runtime`)

Unifies multi-timescale organic synthesis, physical body/exciter realism, and studio-record spatial craft with **zero heap allocations** inside the audio render loop.

#### Layer 5a: Two-Tier `CtrRate` Modulation & Living Synthesis (`src/synth/`)
- **Zero-Alloc Control Sub-Block Architecture:** Evaluate all modulators once per **16-sample control sub-block** (~3 kHz @ 48 kHz) and linearly interpolate targets across the 16 samples (`FixedArray[Double]`, `< 4%` CPU overhead).
- **Unified 16-Slot `ModMatrix` (`src/synth/mod_matrix.mbt`, `mod_lfo.mbt`, `mseg.mbt`):**
  - Sources: `EnvAmp`, `EnvFilter`, **`EnvFm`** (Chowning 4-stage DX7-style `MsegEnv` with Carson anti-alias cap `(sr/2 - fc)/fm`), `EnvPitch`, `Lfo(0..3)` (delay + fade-in + polyrhythmic bar ratios `3/2, 5/4, 7/4` + Perlin), **`Drift`** (Surge SST Ornstein-Uhlenbeck walk `out = lastval / sqrt(alpha)` unit-RMS invariant, ±3–8 cents), **`ChaosL/R`** (Vital stereo 3-ODE Lorenz attractor), `Velocity`, `KeyTrack`, `MpePitch/Slide/Pressure`, `VoiceRandom` (**`VoiceAnalogSlop` `vintage` knob**: ±4–10 cents pitch, ±4–8% cutoff, ±6% env timing), and `Macro(0..7)` (driven by `ScoreV3::AutoCurve`).
  - Targets: `PitchCents`, `CutoffOctaves` (musical `2^oct` 1V/oct), `Resonance`, `PulseWidth`, `WavetablePos`, `FmIndex`, `SupersawDetune`, `Drive`, `Pan`, `GainDb`, smoothed via Faust-style **`AsymSlew(up_tau, down_tau)`** and optional `via_source` depth control.
  - **2D Morphing `WavetableSet` (`src/synth/wavetable.mbt`):** Stacks `4..16` octave-mipmapped spectral frames scanned smoothly along `morph_pos in [0, 1]`.
  - **Tasteful Zero-Boilerplate Defaults:** Automatic subtle `vintage(0.25)`, `keytrack(0.45)`, `vel_to_lpf(+0.8..1.5 oct)`, `vel_to_fm` decay, gentle thermal drift on pads, and 350–450 ms delayed vibrato on sustained leads.

#### Layer 5b: Acoustic Body Resonators, Tactile Exciters & Coupled Strings (`src/physical/`)
- **`AcousticBodyResonator` (`src/physical/body.mbt`):** 12 parallel zero-alloc `ZdfSvf` bandpass modes with Mutable Instruments *Rings*-style **odd/even stereo spatial split (`odd -> L`, `even -> R`)** and presets (`FeltUprightPiano`, `ConcertGrandBoard`, `ClassicalGuitar` $A_0/T_1$, `CelloBody`, `IntimateWoodBox`).
- **`ExciterBank` (`src/physical/exciter.mbt`):** Captures the critical `15–40 ms` realism window:
  - `Plectrum`: *Elements*-style negative pre-displacement + temporary string damping before release snap.
  - `FeltHammer`: Hertzian velocity-scaled contact time ($T_c \propto v^{-0.2}$) + lowpassed `70–180 Hz` mechanical keybed/felt thump routed directly into `AcousticBodyResonator`.
  - `BowStickSlip` (two-port hysteresis friction + rosin roughness) & `BreathChiff` (STK `jetRatio=0.32`, 15% breath turbulence + 5.9 Hz vibrato).
- **`CoupledStringPair` & `SympatheticBus` (`src/physical/coupled.mbt`):**
  - Dual-polarization/unison `WaveguideString` pair detuned `0.4–2.5 cents` coupled via passive bridge scattering $v_{\text{bridge}} = \gamma(y_1 + y_2)$ ($\gamma \in [0.002, 0.025]$) -> genuine **two-stage acoustic decay**, velocity/register-scaled stiffness dispersion (`set_dispersion`), and curved-bridge attack pitch flare (`+3..12 cents`).
  - Shared `SympatheticBus` (6 chord-tuned waveguides fed `-26 dB`, modulated by prime LFOs `0.17–0.53 Hz`).

#### Layer 5c: Parallel 3D Soundstage, Early Reflections, Spectral Ducking & Tape Craft (`src/fx/`, `src/engine/`, `src/runtime/`)
- **Parallel 3D `DepthPlane` Send Topology (replaces flat series orbits):**
  - Decouples dry tracks from shared parallel sends (`EarlyReflectionsBus`, `ShortRoomBus`, `LongHallBus`, `TempoDelayBus`, `SympatheticBus`) and enforces **ITDG Pre-Delay Inversion**:
    - **`SubDry`:** `0 ms` pre-delay, mono (`width=0`), **`0%` reverb/delay send** (permanently cures sub-bass mud!).
    - **`Foreground` (1–2 m):** **LONG pre-delay `30–55 ms`**, flat `18 kHz` air LPF, `0.05–0.15` hall send, focused `0.4–0.85` width + fractional `0–0.45 ms` ITD stereo mic panner.
    - **`Midground` (4–8 m):** `12–24 ms` pre-delay, `7–10 kHz` air rolloff, `0.22–0.38` send, `0.9–1.2` width.
    - **`Background` (15–30 m):** **SHORT pre-delay `0–8 ms`**, `3.2–5.5 kHz` air damping, `0.50–0.85` send, wide `1.15–1.45` width (LR4 bass-mono `< 120 Hz`).
- **`EarlyReflections` (`src/fx/early_reflections.mbt`):** 8-tap stereo image-source matrix (`4.7..37.5 ms` alternating L/R polarity, `StudioBooth` / `LivingRoomWood` / `ConcertHall`) feeding `HadamardFdnReverb`.
- **`SpectralDucker` (`src/fx/spectral_duck.mbt`):** 2/3-band dynamic bell EQ (`-1..-6 dB`) driven by spotlight voice bandpass sidechain (`800–2500 Hz` lead carving pads; `60–140 Hz` kick carving bass) without broadband pumping.
- **`TapeColorStage` (`src/fx/studio_tape.mbt`):** ChowTape-inspired physical cohesion — `65–110 Hz` head-bump peaking biquad, spacing/gap HF rolloff (`8.5–15.5 kHz`), DC-blocked **asymmetric ADAA1 saturation** (warm 2nd + odd harmonics), stochastic wow (`0.3–1.2 Hz`) + 3-harmonic flutter (`5–10 Hz`), and bounded shaped room/tape air floor (`-72..-58 dBFS`, optional).
- **Engine & Runtime Wiring (`src/engine/`, `src/runtime/`):**
  - Allocate persistent per-track `(Kick808, Snare909, HiHatMetal, Clap909, ModalBank)` pools with `±1.5%` seeded micro-variation.
  - Wire `ScoreV3::AutoCurve`, `TempoMap`, `AdaptiveGraph`/`Stinger`, `WavetableSet`, `MpeVoiceMod`, `BbdChorus`, `StereoPhaser`, and `PartitionedConvolver` (body/room IRs).
  - Unify `src/runtime/session.mbt` (`RenderSession::render_block`) with the real `@synth`/`@phys`/`@fx` voice path.

---

### Layer 6: BachBit DSL v2 (`src/dsl`)

A **100% backwards-compatible, zero-eval, fuel-bounded superset** of `.wzr` v1 unifying Euterpea, Opusmodus OMN, LilyPond, Nyquist, and Strudel ergonomics while cutting authoring boilerplate ~45%.

- **Top-Level Constructs:** `tempo_map { 0: 108, 12: 112 (smooth), 14: 108 -> 82 (exp) }`, `harmony name { prog, cadence, voicing, grammar }`, `motif name = ...`, `let name = ...`, `fugue name { subject, voices, answer: "auto", invertible, species, form, speac }`, `canon name = ...`, `section name(bars) { ... }`, `arrange [intro, develop, climax, coda]` (lowering transitions/stingers directly to `ScoreV3.AdaptiveGraph`).
- **Algebraic & Generative Chains:** `+` (sequential `Seq`), `|` (parallel `Par`), `.transpose`, `.diatonic`, `.invert`, `.retro`, `.augment`/`.diminish`, `.canon`, `.counterpoint(over:, species:, voice:)`, `.nro`, `.negative`, `.chunk`, `.off`, `.juxBy`, `.whenmod`, `.every`, `.iter`, `.ply`, `.pink_melody`, `.lsys`, `.oracle`, `.sieve`, `.tonnetz_arch`.
- **OMN + LilyPond Inline Expression:** Sticky dynamics (`:ppp..:fff`, `:sfz`), postfix articulations (`.` staccato, `-` tenuto, `^` accent, `!` marcato, `~` tie, `tr`, `mord`, `grace(p)`, compound `+`), `( ... )` Euterpea slurs, `<{ ... }>` / `>{ ... }<` hairpins, orthogonal `.vel(...)`/`.art(...)` streams, `.groove(...)`/`.swing(...)`/`.humanize_1f(...)`/`.rit(...)`, and `.stage("fg"|"mid"|"bg"|"sub")` / `.klangfarben(...)` / `.duck_band(...)` / `.breath(...)`.
- **Continuous Signal Expressions -> `ScoreV3.AutoCurve`:** Any control (`.lpf`, `.pan`, `.gain`, `.fm`, `.wt`, `.room`, `.width`) accepts scalars OR `sine`/`tri`/`saw`/`cosine`/`perlin`/`perlin2`/`ramp`/`env` with `.slow`/`.fast`/`.range`/`.rangex`, compiled deterministically into validated `AutoCurve` breakpoints (`<= 64`/event, `<= 1024`/curve).
- **Compiler Safety & Tooling:** Lossless CST roundtrip (`cst_print(parse_cst(s).root) == s`), acyclic topological resolver with structured diagnostics `W0015..W0022` (`CyclicReference`, `UnknownMotif`, `UnknownHarmony`, `UnknownSection`, `InvalidDynamicMark`, `InvalidSignalRange`, `OrnamentFuelExceeded`, `CounterpointConstraintFailed`), strict `FuelMeter` (`<= 100_000` defeating exponential DAG/trill bombs), and extended bidirectional lenses (`src/dsl/lens.mbt`).

---

### Layer 7: Quantitative Musicality QA v2 (`src/verify_qa`)

Upgrades `src/verify_qa` (importing `@score`) into a dual-domain (**Symbolic `ScoreV3` + Stereo PCM**) perceptual gate AND fast (`< 5 ms`) MorpheuS-style generative fitness oracle.

| Pillar | Pure-MoonBit Module | Metric & Formula | Mechanical Loop Fail | Noise Fail | Musicality QA v2 Pass Band |
|---|---|---|---|---|---|
| **1. Information Dynamics** | `idyom_lz.mbt` | Mini-IDyOM PPM\* (order-4 LTM+STM trie): `mean_ic_bits`, `ic_std_bits`, `mean_entropy_bits`, IC×H contrast | `IC < 1.1` or `IC_std < 0.45` | `IC > 4.6` or `H > 3.6` | `IC in [1.3, 4.2]`, `IC_std >= 0.55` |
| **2. Form & Anti-Loop** | `ssm_form.mbt` | 16D bar feature cosine SSM (`12` chroma + density + register + centroid + RMS), short lag `max_{P in 1,2,4} R(P)`, Foote Gaussian checkerboard peaks | `max_lag > 0.90` or `peaks < 2` | `mean_off_SSM < 0.18` | `max_lag <= 0.88`, `peaks >= 2` ($\ge 16$ bars) |
| **3. Complexity & Variation** | `idyom_lz.mbt` | Normalized `LZ76`, adjacent 4-bar `NCD_LZ`, normalized `H_pc`, `H_ioi`, Wundt rolling novelty `N` | `LZ < 0.25` or `NCD < 0.15` | `LZ > 0.82` or `NCD > 0.88` | `LZ in [0.28, 0.75]`, `NCD in [0.20, 0.78]`, `N in [0.22, 0.55]` |
| **4. Tonal Arc & Counterpoint** | `tonal_groove.mbt` | Chew Spiral Array (`r=1, h=0.4`): Tensile Strain range `T_range`, Cloud Momentum `M_mean`, release `T_end/T_max`, climax pos; Lerdahl TPS; P5/P8 rate & contrary ratio | `T_range < 0.25` or `M < 0.12` | `T_end/T_max > 0.85` | `T_range >= 0.30`, `M >= 0.15`, `T_end/T_max <= 0.70`, `contrary >= 0.35`, `p5p8 <= 0.05`* |
| **5. Groove & Expressivity** | `tonal_groove.mbt` | Longuet-Higgins & Lee `syncopation_index`, `velocity_std`, `dur_ratio_std`, `1/f` periodogram slope $\hat{\alpha}$ | `sync == 0` or `vel_std < 0.03` | `sync > 0.78` | `sync in [0.12, 0.65]` (groove) / `[0.04, 0.45]` (classical), `vel_std >= 0.04` |
| **6. Acoustic Evolution & Space** | `acoustic_evo.mbt` | ITU-R BS.1770-5 K-weighted **EBU R128 LRA** (`P95 - P10`), FMP log-compressed spectral flux & bar centroid `CoV`, Crest Factor, PLR, negative-space %, stereo width lift, sub-bass wet | `LRA < 2.0 LU` or `CoV < 0.06` or `silence == 0%` | `Crest > 25 dB` | **`LRA >= 7.0 LU` showcase/concert** (`>= 3.0 LU` 16-bar sketch floor), `CoV >= 0.10`, `Crest in [8, 22] dB`, `PLR >= 7 LU`, `silence >= 3%`, `outro <= climax - 3 dB`, `sub_wet == 0` |

*\*`p5p8 <= 0.05` hard gate in `ClassicalContrapuntal`, advisory in `ElectronicGroove`/`AmbientEvolving`. Overall `verdict = "passed"` iff `technical_qa.verdict == "passed"`, 0 hard defects, and `musicality_score >= 70.0 / 100.0`. Mandatory controls: 1 positive (16–64 bar multi-section contrapuntal work -> `passed`, score `>= 78`) + 3 negative controls (1-bar loop trap, uniform chromatic noise, parallel-5th static planing -> all `failed` with exact defect tags).*

---

## 3. Prioritized Build Roadmap & Formal Specification Plan

### 3.1 Exact MoonBit 1.0 RC1 Package Layout & Acyclic Dependency Order

All packages live under `/home/charl/code/bachbit/src/` (`hoskinson/bachbit/*`), strictly acyclic:

| Build Tier | Package (`hoskinson/bachbit/...`) | Status | Direct Internal Imports | Core Responsibility |
|---|---|---|---|---|
| **T0** | `verify_kernels` (`proof_enabled=true`) | Extend | *(none)* | Dual-prelude `moon prove` mathematical & safety kernels |
| **T0** | `time` | Extend | *(none)* | `Rat`, `Span`, `Hap[A]`, `Pat[A]`, `SplitMix64`, `PinkVoss` |
| **T0** | `score` | Extend | *(none)* | `ScoreV3`, `EventV3`, `AutoCurve`, `TempoMap`, `SectionArc`, `DepthPlane`, `AdaptiveGraph` |
| **T0** | `filter`, `graph`, `samples` | Keep | *(none)* | ZDF filters, RT audio graph, codecs |
| **T1** | `music` | **New** | `time` | `Music[A]` PTM, `PhraseAttr`, `ControlMap`, Tidal/Strudel `Pat` ops & signals, `Stream[A]`, `OmnPhrase`, `Ring[A]` |
| **T1** | `harmony` | Extend | `time` | Existing `SpelledPitch`/Tonnetz/Spiral + `grammar.mbt` (PTGG/Rohrmeier), `optic_vl.mbt`, `foreground.mbt` |
| **T1** | `synth` | Extend | *(none)* | 16-sample `CtrRate` `ModMatrix`, `Lfo`, `DriftLfo`, `LorenzChaos`, `VoiceAnalogSlop`, `MsegEnv`, 2D `WavetableSet`, wired `MpeVoiceMod` |
| **T1** | `physical` | Extend | *(none)* | `AcousticBodyResonator`, `ExciterBank`, `CoupledStringPair`, `SympatheticBus` |
| **T1** | `fx` | Extend | *(none)* | `EarlyReflections`, `TapeColorStage`, `SpectralDucker`, wired `BbdChorus`/`StereoPhaser`/`PartitionedConvolver` |
| **T2** | `counterpoint` | **New** | `time`, `harmony` | `SpeciesSolver`, `FugueArchitect`, `CanonAndSpeacEngine` |
| **T2** | `compose` | **New** | `time`, `harmony`, `music` | `voss_pink` fractal melodies, `lsystem`, `FactorOracle` (`TabooMask`), `SieveExpr`/clouds, `beam_search_tonnetz` |
| **T2** | `form` | **New** | `time`, `harmony`, `score`, `music` | `NarrativeFormPlanner`, `MotivicPhraseEngine`, 6-Band `Orchestrator`, `EnoAdaptiveDirector` |
| **T2** | `perf` | **New** | `time`, `harmony`, `score`, `music` | KTH `kth_rules` + `SyncOnMel`, `groove` + `PinkHumanizer` + fills, `ExpressivePlayer` + ornaments |
| **T3** | `dsl` | Upgrade | `time`, `harmony`, `score`, `music`, `counterpoint`, `compose`, `form`, `perf` | Lossless `.wzr` v2 CST, topological resolver, OMN/LilyPond inline marks, `SignalExpr -> AutoCurve`, `FuelMeter`, lenses |
| **T3** | `verify_qa` | Extend | `score` | Technical QA v1 + Dual-Domain Musicality QA v2 (`idyom_lz`, `ssm_form`, `tonal_groove`, `acoustic_evo`, `musicality_gate`) |
| **T4** | `engine`, `runtime` | Upgrade | All T0–T3 packages | Parallel 3D `DepthPlane` buses, persistent drum/modal pools, `AutoCurve`/`TempoMap`/`AdaptiveGraph` playback, unified `RenderSession` |

### 3.2 Phased Execution Plan (Quick Wins -> Core Compositional Engine -> Full BachBit v2)

#### Phase A — Quick Wins (Immediate Audible Transformation, Highest ROI First)
1. **Fix Spatial & Low-End Bugs (`src/fx`, `src/engine`):** Introduce `DepthPlane` (`SubDry`, `Foreground`, `Midground`, `Background`) with ITDG pre-delay inversion (`FG 38 ms` vs `BG 4 ms`), parallel send buses, and 8-tap `EarlyReflections` -> immediately eliminates sub-bass reverb mud and 2D flatness.
2. **Kill Machine-Gun Drums & Wire Dormant DSP (`src/engine`, `src/synth`, `src/runtime`):** Switch `spawn_voice` to persistent per-track drum/modal pools; wire `ScoreV3::AutoCurve`, `AdaptiveGraph`/`Stinger`, `WavetableBank`, `MpeVoiceMod`, `BbdChorus`, `StereoPhaser`, and `PartitionedConvolver`; unify `src/runtime::RenderSession` with the real engine voices.
3. **Add Instant Timbral Life (`src/synth`):** Ship 16-sample `CtrRate` `ModMatrix`, `DriftLfo` (OU walk), `VoiceAnalogSlop`, Chowning FM-index decay `MsegEnv`, delayed vibrato, `keytrack`, and velocity-to-timbre defaults.
4. **Ship Musicality QA v2 Baseline (`src/verify_qa`):** Land `idyom_lz.mbt`, `ssm_form.mbt`, `tonal_groove.mbt`, `acoustic_evo.mbt`, and `musicality_gate.mbt` with all 3 negative controls so every subsequent phase is objectively gated.

#### Phase B — Core Compositional Engine (True Functional & Expressive Music)
1. **Layer 1 Algebraic Media (`src/time`, `src/music`):** Land shared `PinkVoss`, `Music[A]` PTM + 6 property-tested laws, `Pat[ControlMap]` Tidal/Strudel combinators & continuous signals (`perlin2_loop`, `rangex`), `Stream[A]` (`p_step`, `p_seg`, `p_mono_artic`, `Spawner`), `OmnPhrase`, and `Ring[A]`.
2. **Layer 2 Harmony & Counterpoint (`src/harmony`, `src/counterpoint`):** Land Kulitta PTGG + Rohrmeier grammar, OPTIC + seam-aware circular Viterbi DP, shared-spine `Foreground`, plus `SpeciesSolver`, `FugueArchitect`, and `CanonAndSpeacEngine` (SPEAC + Spiral Array).
3. **Layer 4 Expressive Performance (`src/perf`):** Land KTH rules (`PhraseArch`, $q=3$ `FinalRitardando`, `MelodicCharge`/`HarmonicCharge`, `SyncOnMel`), non-isochronous Groove grids + `1/f` `PinkHumanizer` + turnaround fills, and `ExpressivePlayer` realizing all `KeySig`-aware ornaments.
4. **Layer 6 BachBit DSL v2 (`src/dsl`):** Wire `src/dsl/moon.pkg` to `time`/`harmony`/`music`/`counterpoint`/`perf`; land `.wzr` v2 CST, `harmony`/`motif`/`fugue`/`section`/`arrange`/`tempo_map`, OMN+LilyPond inline marks, `SignalExpr -> AutoCurve`, and `W0015..W0022` diagnostics with `100%` v1 backwards compatibility.

#### Phase C — Full BachBit v2 (2–5 Min Narrative Form, Fractal/Stochastic & Studio Realism)
1. **Layer 3 Macro-Form & Generative Engines (`src/form`, `src/compose`):** Land `NarrativeFormPlanner` (Sonata/Rondo/Variations/Passacaglia/$\phi=0.618$ climax/Wundt budgeter), Caplin `MotivicPhraseEngine`, 6-Band Bark-band `Orchestrator`, `EnoAdaptiveDirector`, `voss_pink` fractal melody, exact-`Rat` L-systems, IRCAM `FactorOracle` (`TabooMask`), Xenakis Sieves/clouds, and Constrained Tonnetz Beam Search.
2. **Layer 5 Studio Acoustic Realism (`src/physical`, `src/fx`):** Land `AcousticBodyResonator` (12-mode odd/even stereo SVF), tactile `ExciterBank` (`Plectrum`, `FeltHammer` + keybed thump, `BowStickSlip`, `BreathChiff`), `CoupledStringPair` (two-stage decay + dispersion + curved bridge), `SympatheticBus`, `SpectralDucker`, ITD mic panner, and `TapeColorStage`.
3. **Showcase Transformation & MorpheuS Loop:** Re-author all 5 showcase tracks (`bachbit-prelude`, `alpine-morning`, `cathedral-sunrise`, `moonlight-drive`, `velvet-fractals`) as `64–128` bar (`2–4` min) `.wzr` v2 works passing every Technical QA v1 + Musicality QA v2 (`LRA >= 7.0 LU`, score `>= 78/100`) and cross-target determinism gate.

### 3.3 Next Step: Formal Specification Package (`spec` Skill — `openspec/changes/bachbit-musicality-v2/`)

Before Phase A code edits begin, instantiate the formal requirement chain under `/home/charl/code/bachbit/openspec/changes/bachbit-musicality-v2/` mirroring `walzer-mbt-v1/`:

1. **DrWatt EARS Ledger (`requirements.json`):** Typed EARS requirements with mandatory positive AND negative controls across all 7 layers (covering v1 regression compatibility, every Musicality QA v2 bound, zero-alloc RT constraints, and adversarial DSL fuel/cycle rejection).
2. **OpenSpec Change Folder (`proposal.md`, `design.md`, `tasks.md`, `specs/<cap>/spec.md`):** Seven capability specs (`algebraic-media`, `harmonic-counterpoint`, `macro-form-generative`, `expressive-performance`, `living-timbre-stage`, `compositional-dsl-v2`, `musicality-qa-v2`).
3. **Quint State-Machine Models & Strict Mutants (`spec/*.qnt` + `spec/mutants/`):**
   - `musicality_form.qnt`: Proves Wundt novelty governance, $\phi$-climax band placement, non-zero negative-space cadence breaths, and quantized `AdaptiveGraph` stinger alignment (with single-fault loop-trap and inverted-outro mutants).
   - `counterpoint_viterbi.qnt`: Proves zero parallel P5/P8, `Let`-seam continuity across circular Viterbi blocks, invertible `(N+1)-d` preservation, and `FuelMeter` termination.
   - `stage_rt_safety.qnt`: Proves `SubDry` zero-wet-send isolation, ITDG ordering (`FG > MG > BG`), control-block ramp monotonicity, and passive `CoupledStringPair` energy conservation.
4. **Dual-Prelude `moon prove` (`src/verify_kernels`) & MARS Ledger (`BACHBIT-V2.mars`):**
   - Bind obligations `MUS_001`..`MUS_016` across L0–L3 (`./bin/selune prove verify_kernels`, `./bin/selune mars check ... --fresh --exercise --strict-mutants`):
     - `MUS_001`: Quadratic rubato `stretch` positivity & gaplessness ($x > -1/2 \land d > 0 \implies d' > 0 \land t'_i + d'_i = t'_{i+1}$).
     - `MUS_002`: Runner-deceleration `FinalRitardando` ($q=3, k \ge 0$) strict monotonicity & positive duration floor.
     - `MUS_003`: Parametric L-system exact `@time.Rat` duration conservation ($\sum r_i = 1$).
     - `MUS_004`: Factor Oracle structural invariants ($0 \le \text{sfx}[i] < i$, $0 \le \text{lrs}[i] \le i$).
     - `MUS_005`: Invertible counterpoint interval involution `((N+1) - ((N+1) - d)) == d` for $N \in \{8, 10, 12\}$.
     - `MUS_006`: Xenakis `sieve_period` positivity and exact `lcm` divisibility.
     - `MUS_007`: Passive bridge coupling stability ($\gamma \in [0, 0.5)$ energy-preserving) & finite IEEE-754 bounds on `ModMatrix`/`AutoCurve` ramps.
     - `MUS_008`: Cross-target bit-exact determinism (`native == js` SHA-256) and zero heap allocations in the 16-sample render loop.
