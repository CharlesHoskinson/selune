# Wave 4 Research — Cell 02: Kulitta, Harmonic Grammars & Voice-Leading Geometry

## 1. Forensic Audit: Why BachBit v1 Sounds Simple, Repetitive & Mechanical

Inspecting `/home/charl/code/bachbit/src/engine/engine.mbt`, `/home/charl/code/bachbit/src/harmony/*.mbt`, and `/home/charl/code/bachbit/examples/*.wzr` exposes **five structural root causes** of musical monotony:

1. **Zero harmonic generation in the engine (`engine.mbt:192-206`, `examples/*.wzr`)**:
   - Every example hardcodes a flat 4-chord (or 4+4) static loop: `moonlight-drive.wzr:27-28` repeats `<Cm7 Abmaj7 Fm7 G7>` identically for 16 bars; `alpine-morning.wzr:28` repeats `<G Em7 Cmaj7 D>`; `velvet-fractals.wzr:23` repeats `<Dm7 Bbmaj7 Gm7 A7>`.
   - `engine.mbt` **only** invokes `@harm.parse_chord_symbol` and `@harm.voice_progression(..., min_midi=48, max_midi=76, voices=4)`. Our Wave 3 `tonnetz.mbt`, `score_progression_tension`, and `generate_constrained` are **completely unwired** from composition and DSL evaluation.
2. **High Tonal Focus, Near-Zero Tonal Connection (Xu, Hall & Rohrmeier 2026)**:
   - Xu, Hall & Rohrmeier (`arXiv:2603.27035`, >2,800 pieces) prove tonal coherence has two orthogonal dimensions on the Tonnetz: **Tonal Focus** (concentration within $\pm k$ fifths of tonic, Eq. 1) vs. **Tonal Connection** (Tonal Diffusion Model path-length $\lambda^*$ along fifth/third pathways back to tonic, Eq. 2–3).
   - BachBit's 4-chord loops max out Tonal Focus ($\approx 1.0$) while collapsing Tonal Connection ($\lambda^* \approx 0$): no secondary dominants (`V/V`, `V/vi`), no tonicizations, no deceptive cadences (`V -> vi` / `V -> bVI`), no chromatic mediants, and no harmonic-rhythm acceleration approaching cadences.
3. **Viterbi Fixed-Point Limit Cycle & Missing Counterpoint (`voice_leading.mbt:196-306`)**:
   - Over a repeating 4-chord cycle `A-B-C-D-A-B-C-D`, static local $L_1$ Viterbi DP with fixed `range_center_midi` snaps into an identical periodic voicing orbit: bars 5, 9, and 13 repeat the **exact same 4 MIDI pitches** with zero registral expansion toward climax.
   - `voice_leading_cost` checks only parallel 5ths/8ves and low-interval limits; it lacks **tendency-tone resolution** (leading tone $\hat{7} \to \hat{1}$, chordal 7th $\hat{4} \to \hat{3}$), **outer-voice hidden 5ths/8ves**, **soprano melodic contour targeting**, and **jazz/modern voicing idioms** (rootless Bill Evans A/B, quartal/So-What, upper-structure triads).
4. **Track-Isolated Block Chords with Zero Foreground Layer (`engine.mbt:192-306`)**:
   - `engine.mbt` emits all 4 voiced chord tones as simultaneous block-chord hits locked to `[48, 76]`. There is **no foreground realization layer** (passing tones, neighbor tones, suspensions/ties across barlines, anticipations, idiomatic comping rhythms), and bass/arp/lead tracks are hand-typed literals decoupled from the harmonic progression—so harmony cannot evolve without breaking every other track.
5. **1st-Order Markov Cannot Build Phrase Form (`generative.mbt:308-396`)**:
   - Even if wired in, a 1st-order Markov chain has exponentially decaying memory: it cannot generate nested tonic prolongations, balanced antecedent (half-cadence) / consequent (authentic-cadence) periods, key-return after modulation, or coherent motivic repetition (`A A' B A''`).

---

## 2. Primary Research Findings (Kulitta, Rohrmeier, Tymoczko, Tonnetz & Jazz)

### 2.1 Donya Quick's Kulitta & Euterpea (`donya/Kulitta`, `Euterpea/Euterpea2`)
- **Three-Stage Generative Architecture (`donyaquick.com/kulitta`, `ClassicalFG.lhs`, `JazzFG.lhs`)**:
  Kulitta strictly separates **what** happens musically into three orthogonal layers (layered over Euterpea's algebraic `Music a = Prim | :+: | :=: | Modify Control` in `Euterpea/Music.lhs`):
  1. **Abstract Harmonic Structure (`PTGG.lhs`, `MusicGrammars.lhs`)**: Generates a hierarchical tree of functional symbols (`Piece -> P -> TR/SR/DR -> T/S/D -> I..VII`) parameterized by **exact `Rational` temporal & tonal state** `MP { dur, mode, key, onset, sDur }`. Exact rationals let rules test `isLast p = (sDur p - onset p) == dur p` (protecting cadential arrivals), enforce `toRelDur2 (< minDur)` (preventing rhythmic clutter), and **recursively tonicize** scale degrees via `modMajMin` (`m2..m7`) so `V` or `vi` expands into its own nested `ii-V-I`!
  2. **Thematic Memory via `Let`/`Var` Graph Grammars (`PTGG.lhs:22-89`, `MusicGrammars.lhs:287-289`)**: Unlike a memoryless PCFG or a dumb loop, `Term a b = NT (a,b) | Let String (Sentence a b) (Sentence a b) | Var String` rewrites the bound sub-tree `a` **before** substituting `Var x`—producing nested recurring arches like `Let "x" [NT(ct, q p)] [Var "x", v (h p), Var "x"]` (A–V–A) where motifs develop hierarchically and return with harmonic purpose.
  3. **Quotient Chord Spaces & Multi-Space Foreground (`OPTIC.lhs`, `ModeSpace.lhs`, `JazzFG.lhs`, `ClassicalFG.lhs`)**:
     - Abstract Roman numerals map to **OPTIC equivalence classes** (`satbOP` with `satbRanges = [(40,60),(47,67),(52,76),(60,81)]`, `spaced (3,12)`, stochastic bass root `classBass 0.8`, or jazz `ModeSpace` templates `[[0,2,4,6], [0,1,2,4,6]]`).
     - **Foreground realization** turns chord skeletons into living lines: `ClassicalFG.lhs:61-157` inserts scale-shared passing tones (`pickPT`), neighbor tones (`pickNT`), anticipations (`anticip`), rhythmic splits (`splitP`), and cross-barline suspensions/ties (`stochTie`) with voice-stratified activity (Soprano 40% active -> Alto 30% -> Tenor 10% -> Bass 0%). `JazzFG.lhs:132-175` splits ONE harmonic tree across **three coordinated chord spaces** (`alg2TempsC` piano comping, `alg2TempsB` root-fifth bass, `alg2TempsL` melody guide tones)!
- **Critical Kulitta Limitation We Can Beat (`Search.lhs:371-398`)**: Quick explicitly notes that `greedyLet` breaks voice leading across `Let x = ... in x x` repeat seams, while exhaustive `findSoln` blows up exponentially and suffers Haskell thunk leaks. Our MoonBit **seam-aware circular/block Viterbi DP** solves `Let`-constrained voice leading in exact polynomial time!

### 2.2 Functional Harmonic Grammars (Rohrmeier 2011/2020/2026 & Flieder 2026)
- **Recursive Tonal Syntax (`MusicGrammars.lhs:30-36`, `arXiv:2605.04622`, `arXiv:2609.22975`)**:
  - Rohrmeier formalizes tonal harmony as a recursive tree: `Phrase -> T -> (T | PD) D T`, where **prolongation** (`X -> X X`, `T -> T PD T`) expands time while preserving structural function, **preparation** (`D -> PD D`, `PD -> PD/PD PD`) builds directional pull, and **modulation / tonicization** (`X -> I_local` in key of `X`) recursively spawns secondary dominants (`V/V`, `V/vi`, `ii-V/IV`) and applied chains.
  - Ren, Bowers, Guan & Rohrmeier (`arXiv:2605.04622`) encode Rohrmeier (2020) jazz grammar as **relational primitives** (`Descending5th`, `TritoneSub`, `BackdoorDominant bVII7 -> I`, `Prolongation`, mode-aware `VI-V`), showing human listeners chunk harmony into **left-branching goal-directed schemas** (e.g., "tonic missing its dominant on the left").
  - Flieder (`arXiv:2609.22975`) integrates **deformation families** (modal mixture, borrowed chords, Neapolitan `bII6`, augmented 6ths) directly into Rohrmeier's grammar hierarchy.
  - **Cadential asymmetry** is what kills "loop fatigue": antecedent phrases end on **Half Cadence (`D`)** or **Deceptive Cadence (`V -> vi` / `V -> bVI`)**, creating unresolved syntactic expectation that only the consequent **Authentic Cadence (`PD -> D -> T`)** closes!

### 2.3 OPTIC Symmetries & Voice-Leading Orbifolds (Callender, Quinn & Tymoczko 2008)
- Callender, Quinn & Tymoczko (*Science* 320:346–348, 2008) prove five fundamental symmetries—**O**ctave ($x \sim x + 12i$), **P**ermutation ($x \sim \sigma(x)$), **T**ransposition ($x \sim x + c\mathbf{1}$), **I**nversion ($x \sim -x$), **C**ardinality (note duplication)—generate $2^5 = 32$ chord equivalence classes, $3^5 = 243$ progression equivalences, and continuous quotient orbifolds:
  - **OP space** $\mathbb{T}^n / S_n$ (unordered chords, voice leading = line segments),
  - **OPT space** $\mathbb{T}^{n-1} / S_n$ (chord types on a cone whose vertex is the perfectly even chord `048` / `0369`; consonant triads `047`/`037` cluster tightly around the tip),
  - **OPTI space** $\mathbb{T}^{n-1} / (S_n \times \mathbb{Z}_2)$ (set classes).
- **Direct Composition Payoff**:
  1. **Uniform OP + Individual T (OPT voice-leading classes, Fig. 1D–F)**: Fifth-related `V7 -> I7` (`G7 -> C7`) and **tritone-related** `Db7 -> C7` share the **exact same minimal semitone voice-leading geometry** in OPT space (guide tones `B-F` invert cleanly to `F-Cb`, resolving by half-step into `E-C`!).
  2. **Scale-Chord Lattice Navigation**: *A Geometry of Music* couples chord orbifolds to **diatonic/acoustic/octatonic/whole-tone scale lattices**—moving one semitone in scale space (e.g. C Ionian -> C Mixolydian -> C Dorian -> C Aeolian) yields smooth modal color shifts without abrupt jumps!

### 2.4 Neo-Riemannian Tonnetz & Modern/Jazz Reharmonization
- **Non-Looping Cinematic/Romantic Journeys (`12-wiki-chromatic-mediant.md`, `tonnetz.mbt`)**:
  - Functional fifth cycles (`ii-V-I`) create strong gravity toward home; **Neo-Riemannian chains** (`PL`, `PR`, `LP`, `RL`, `H = LPL`, `S = LPR`) move along **third axes** of the Tonnetz, producing **chromatic mediants** (e.g. `C -> Eb -> Gb -> A -> C` octatonic `PR` cycle, or `C -> E -> Ab -> C` hexatonic `LP` cycle, or `C -> Abm` uncanny `H` pole) with 1–2 common tones and 1–2 semitone shifts. Film composers (Williams, Zimmer, Elfman) and Romantics (Schubert, Wagner) pair **functional framing** (opening/closing in tonic) with **Tonnetz bridges** in the B-section—generating awe and forward momentum that never feels like a stuck 4-bar loop!
- **Jazz & Modern Reharmonization (`11-wiki-tritone-sub.md`, `13-wiki-borrowed-chord.md`)**:
  - **Tritone Substitution (`V7 -> bII7`)**: Preserves the shared tritone guide tones (`3rd <-> 7th` inversion) while converting a 5th bass leap into a sleek chromatic bass descent (`Dm7 -> Db7(#11) -> Cmaj9`).
  - **Modal Interchange (Borrowed Chords)**: Injecting parallel-minor colors (`iv7`, `bVImaj7`, `bVII7` backdoor dominant, `bIIImaj7`) into major phrases (or Picardy `I` / Dorian `IV7` into minor) shifts brightness on demand.
  - **Upper-Structure Triads & Tension Scaling**: Scaling tension $u \in [0, 1]$ upgrades bare triads -> 7ths -> 9ths/13ths -> altered dominants (`7#9b13`, `7#11` via upper-structure major triad on `bVI`, `bII`, or `II` over a 3rd+7th tritone shell!).

---

## 3. Exact MoonBit 1.0 RC1 v2 Architecture (`src/harmony/`)

Three composable MoonBit 1.0 RC1 modules plug directly into BachBit's existing `src/harmony` and bind ALL tracks (bass, chords, arp, melody) to ONE unified evolving harmonic score:

### Module 1: `harmony/grammar` — PTGG + Rohrmeier Recursive Harmonic Generator
```moonbit
///|
#derive(Debug, Eq)
pub(all) enum HarmFunc {
  Phrase; Tonic; Predom; Dom; CadHalf; CadAuth; CadDeceptive; TonnetzBridge
}

///|
#derive(Debug, Eq)
pub(all) struct MusicParam {
  dur_num : Int64
  dur_den : Int64
  onset_num : Int64
  onset_den : Int64
  total_num : Int64
  total_den : Int64
  key_pc : Int32       // local tonic (0..11) for recursive tonicization!
  mode : ScaleMode     // Ionian, Dorian, Aeolian, Lydian, HarmonicMinor...
  tension : Double     // 0.0..1.0 target from macro tension arc
}

///|
#derive(Debug, Eq)
pub(all) enum PtggTerm {
  Nt(func~ : HarmFunc, degree~ : Int32, param~ : MusicParam)
  Let(id~ : Int32, binding~ : Array[PtggTerm], body~ : Array[PtggTerm])
  Var(id~ : Int32)
}

///|
#derive(Debug, Eq)
pub(all) struct HarmonicSpan {
  onset_num : Int64; onset_den : Int64
  dur_num : Int64; dur_den : Int64
  chord : ChordSymbol
  local_scale : ScaleDef
  func : HarmFunc
  tension : Double
  let_group : Int32?   // preserves Let/Var identity for seam-aware DP!
}
```
- **Algorithm (`generate_harmonic_tree(bars, key, mode, style, tension_arc, ctx) -> Array[HarmonicSpan]`)**:
  1. Seeds macro form as **Antecedent + Consequent** (or `A A' B A''` via `Let` bindings): Section A ends in `CadHalf` (`D`), Section A' resolves `CadAuth` (`PD -> D -> T`), Section B triggers `TonnetzBridge` (PLR/chromatic mediant excursion) or tonicizes `III`/`V`/`vi` before re-entering via `V/V -> V`.
  2. Recursively rewrites `PtggTerm` depth-first using stateless `EvalCtx` rational draws, respecting `min_dur` (preventing clutter) and accelerating harmonic rhythm into cadences (`is_phrase_final(param)` doubles chord rate in penultimate bar).
  3. **Reharmonization Pass (`reharmonize_spans`)**: Guided by `span.tension` and `style`:
     - On `Dom` with high tension: probabilistically applies **tritone sub** (`V7 -> bII7#11`), **backdoor dominant** (`bVII9 -> I`), or **secondary dominant insertion** (`V/X -> X`).
     - On `Predom`: applies **modal interchange** (`IV -> iv7` or `bVImaj7`) or **deceptive resolution** (`V -> bVI` before real `V -> I`).
     - Scales extensions smoothly with `span.tension`: `< 0.3` triad/add9, `0.3..0.65` 7th/9th, `> 0.65` 13th/`#11`/altered upper-structure tensions.

### Module 2: `harmony/optic_vl` — OPTIC Quotient Spaces & Seam-Aware Circular Viterbi DP
```moonbit
///|
#derive(Debug, Eq)
pub(all) enum VoicingIdiom {
  SatbChorale      // Kulitta satbRanges + doubled root/fifth + spacing (3..12)
  JazzRootlessA    // Bill Evans 3-5-7-9 + upper-structure triad above tension > 0.7
  JazzRootlessB    // Bill Evans 7-9-3-5
  QuartalSoWhat    // 4-4-4-3 modal stack (Miles Davis / Bill Evans)
  Drop2Open        // Wide orchestral/pad spacing
  UpperStructure   // 3+7 shell in LH + contrasting triad (bVI, II, bII) in RH
}

///|
#derive(Debug, Eq)
pub(all) struct ContrapuntalConfig {
  idiom : VoicingIdiom
  voice_ranges : FixedArray[(Int32, Int32)] // e.g. SATB or piano/pad
  soprano_arc : Array[Int32]                // target melodic register per span (breaks limit cycle!)
  tendency_resolution_bonus : Int32         // reward 7->1 and chordal-7th->3rd
  hidden_perfect_penalty : Int32            // penalize outer-voice similar motion into P5/P8
  max_voice_leap : Int32                    // Kulitta noCPL(7) threshold
}
```
- **Algorithms**:
  1. **`optic_normalize(chord, mask)`**: Exact MoonBit implementation of Callender-Quinn-Tymoczko **O, P, T, I, C** normalizations (`norm_op`, `norm_opc`, `norm_opt`, `norm_optic`) plus **OPT voice-leading distance** (including continuous microtonal cents distance via `TuningTable`).
  2. **Seam-Aware Block Viterbi DP (`voice_spans_with_lets`)** — **solves Kulitta's `Search.lhs:371` open bug**:
     - For unconstrained spans, runs $O(T \cdot K^2)$ Viterbi DP minimizing: Tymoczko $L_1$ + `|soprano - soprano_arc[t]|` (breaks periodic loop stagnation!) + parallel/hidden 5ths & 8ves + tendency-tone resolution (`leading_tone -> tonic`, `chord_7th -> down_step`) + low-interval limits.
     - For `Let`-linked repeating blocks `x ... x` (`let_group = Some(g)`), runs **circular boundary Viterbi** fixing start-candidate $k_0 \in 0..<K$ and minimizing internal cost + seam transition cost $c(v_{\text{end}}, v_{k_0})$ across all $k_0$ in $O(|x| \cdot K^3)$—guaranteeing **zero voice-leading jumps at repeat seams** and exact motivic recurrence!

### Module 3: `harmony/foreground` — Kulitta-Style Multi-Track Foreground Realizer
```moonbit
///|
#derive(Debug, Eq)
pub(all) struct ForegroundNote {
  onset_num : Int64; onset_den : Int64
  dur_num : Int64; dur_den : Int64
  midi : Int32
  role : VoiceRole   // Bass | InnerHarmony | Arpeggio | LeadMelody
  ornament : OrnamentKind // ChordTone | Passing | Neighbor | Suspension | Anticipation | Appoggiatura
  velocity : Double  // metric accent + phrase arch + dissonance weight
}

///|
pub(all) enum ForegroundStyle {
  BaroqueChorale   // SATB passing/neighbor tones + cross-bar suspensions (ClassicalFG)
  JazzBossaCombo   // 3-space split: walking/bossa bass + syncopated comping + guide-tone lead (JazzFG)
  CinematicPad     // Staggered voice entries + chromatic mediant swells + pedal bass
  ArpMotoPerpetuo  // Harmonic-aware broken chords + passing bridges between chord changes
}
```
- **Algorithm (`realize_foreground(spans, voicings, style, ctx) -> Array[ForegroundNote]`)**:
  - **Shared Harmonic Skeleton**: Drives Bass, Chords/Pad, Arpeggio, and Melody from the **exact same `HarmonicSpan` + `Voicing` timeline**—eliminating desynced hardcoded tracks forever.
  - **Voice-Stratified Embellishment (Kulitta `ClassicalFG.lhs` upgraded)**:
    - Computes `shared_scale_pitches(span_t, span_{t+1})` and inserts **passing tones** (bridging 3rd/4th leaps), **neighbor tones** (decorating repeated tones), **suspensions/ties** (holding a chord tone from `t` across barline into dissonance on `t+1` then resolving down by step, e.g. `4-3` / `9-8`!), and **anticipations** (pre-sounding next chord tone on weak beat).
    - Applies **harmonic-dissonance micro-dynamics**: suspensions/appoggiaturas get subtle dynamic lean (`velocity * 1.12`) resolving softer (`velocity * 0.88`), immediately erasing mechanical flat-velocity playback.

---

## 4. Concrete Audible Payoff (Before vs. After)

| Musical Dimension | BachBit v1 (Today) | BachBit v2 (PTGG + Rohrmeier + OPTIC + Foreground) | Audible Payoff |
|---|---|---|---|
| **Macro Form (Bars 1–16)** | Same 4 chords looped 4x (`Cm7 Abmaj7 Fm7 G7`) | Hierarchical PTGG `A(HC) -> A'(AC) -> B(Tonnetz/mod) -> A''(climax AC)` with `Let` memory | Genuine musical storytelling: questions (half cadence), surprise detours, emotional payoff |
| **Harmonic Color** | Static diatonic 7ths; Tonal Connection $\approx 0$ | Secondary dominants (`V/V`, `V/vi`), tritone subs (`Db7#11`), backdoor `bVII9`, chromatic mediants (`PL`/`H`), modal mixture | Rich harmonic gravity & cinematic lifts instead of predictable cycling |
| **Voice Leading** | Static 4-note Viterbi limit cycle in `[48, 76]` | Seam-aware OPTIC Viterbi with rising soprano climax arc, leading-tone & 7th resolution, rootless/quartal/upper-structure voicings | Voices sing independently, climb naturally toward bar 12 climax, never repeat identically |
| **Texture & Motion** | Simultaneous 4-note block-chord bricks; decoupled bass/arp/lead | Multi-role foreground realizing ONE harmonic tree with passing tones, cross-bar `4-3` suspensions, syncopated comping, walking bass | Breaths, forward rhythmic pull, suspensions that ache and resolve—sounds composed, not stepped |
