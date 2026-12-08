# Cell 03 Research Report: Macro-Form, Music Cognition & Long-Range Narrative Engines for BachBit v2

**Cell:** `cell-03` (`c-ec21994934c3`) · **Target:** `bachbit` (MoonBit 1.0 RC1) · **Scope:** 2–5 Minute Algorithmic Narrative Form

---

## 1. Why Repetition Bores vs. Delights: Cognitive Foundations

Algorithmic music fails when it treats composition as a flat loop of notes rather than an **expectation-management machine**. Four converging models from music cognition establish the exact mathematical rules separating hypnotic engagement from mechanical wallpaper:

### 1.1 David Huron's *Sweet Anticipation* & ITPRA Theory
Huron (2006) models musical emotion across **five sequential neural responses** surrounding every musical event (**ITPRA** — *Frontiers in Psychology* 2026 `PMC13574698`; *PLoS One* 2019 `PMC6855651`):
1. **Imagination (pre-outcome, long range):** Listeners simulate future trajectories (e.g., anticipating a structural climax or tonic return) and experience deferred gratification.
2. **Tension (pre-outcome, immediate):** Autonomic arousal rises just before an awaited event (cadential dominant, drum fill, upbeat anacrusis), priming attention.
3. **Prediction (post-outcome, immediate):** Accurate prediction yields a small intrinsic reward ("prediction pleasure" — why familiar refrains feel good).
4. **Reaction (post-outcome, fast/subcortical):** Unexpected harmonic, dynamic, or metric events trigger an involuntary defensive/vigilance jolt (startle/awe, linked to piloerection/chills).
5. **Appraisal (post-outcome, slow/cortical):** Conscious re-evaluation recognizes the surprise as aesthetically safe and coherent.

**Contrastive Valence & Delayed Resolution:** As reviewed in `PMC6855651`, **musical chills** arise when a brief negative/vigilance *Reaction* to an expectancy violation (deceptive cadence `V -> vi`, sudden harmonic shift, abrupt dynamic drop/swell) is rapidly followed by a safe, coherent *Appraisal* or delayed tonic resolution — the emotional contrast amplifies positive valence far beyond an unchallenged prediction. Verbatim 4-bar loops trigger *Prediction* over and over with **zero Tension, zero Reaction, and zero Contrastive Valence**, collapsing quickly into habituation.

### 1.2 Predictive Coding of Music & the 2D Uncertainty–Surprise Surface
In *Philosophical Transactions of the Royal Society B* (2024, `PMC10725761`, testing 1,000+ chords from 739 US Billboard songs), researchers proved that **cognitive expectations** (learned long-range structural priors) and **sensory expectations** (local acoustic continuity) act as **independent, non-overlapping contributors** to musical pleasure, with **cognitive expectations explaining over twice the variance in perceived surprise** compared to local acoustics.

Extending Cheung et al. (2019) under Predictive Coding (`PMC10725761`; `PMC11803012`), pleasure is a **2D interaction surface $P(I \mid H)$** of **context uncertainty** (Shannon entropy $H$) and **stimulus surprise** ($I = -\log p$):

| Context Uncertainty $H$ | Stimulus Surprise $I$ | Listener Experience | Musical Archetype |
|---|---|---|---|
| **Low $H$** (clear key/meter) | **Low $I$** (exact repeat) | **Boredom / Wallpaper** | BachBit's verbatim 4-bar `.during()` loop |
| **Low $H$** (clear key/meter) | **High $I$** (bold twist) | **Peak Pleasure / Chills** | Deceptive cadence (`V -> bVI`/`vi`), Picardy/modal shift, sudden silence |
| **High $H$** (chromatic dev.) | **Low $I$** (clear arrival) | **Peak Pleasure / Relief** | Dominant lock resolving into Recapitulation tonic `I` |
| **High $H$** (unstable) | **High $I$** (random jump) | **Displeasure / Noise** | Unconstrained stochastic note generation |

**Engineering Law:** A 2–5 minute piece MUST oscillate deliberately between the two high-pleasure off-diagonal quadrants: establish low-$H$ familiarity, inject calibrated high-$I$ twists, escalate into high-$H$ developmental instability, then deliver high-relief low-$I$ structural arrivals.

### 1.3 Berlyne's Inverted-U Wundt Curve & Pragmatic Information
Daniel Berlyne's aesthetic arousal model (`wiki-berlyne.md`) predicts an **inverted-U (Wundt curve)** relating hedonic pleasure to perceived complexity/novelty: too little novelty yields boredom; too much yields overload. Recent formalization in *Cognitive Neurodynamics* (2025, `PMC11803012`) models this via **Pragmatic Information** $S = f(\text{Novelty } N, \text{Confirmation } C)$:
- $S \to 0$ at pure **Confirmation/Banality** ($C = 1, N = 0$: identical loops).
- $S \to 0$ at pure **Novelty/Originality** ($N = 1, C = 0$: incomprehensible randomness).
- $S$ peaks at an interior optimum remarkably close to **$1 - \phi^{-1} \approx 0.382$** (~**62% recognizable confirmation, ~38% structured novelty**).

### 1.4 Lerdahl & Jackendoff's GTTM & MorpheuS Tension Optimization
*A Generative Theory of Tonal Music* (1983, `wiki-gttm.md`) shows listeners parse music through **four coupled recursive hierarchies**:
1. **Grouping Structure:** Motives $\subset$ subphrases $\subset$ phrases $\subset$ periods $\subset$ sections (governed by proximity/rests, register/timbre change, parallelism).
2. **Metrical Structure:** Multi-level alternating strong/weak beats extending upward into **hypermeter** (2-bar, 4-bar, 8-bar structural downbeats — NOT flat 1-bar ticks).
3. **Time-Span Reduction (TSR):** Tree selecting a structural *head* event for every metrical/grouping span.
4. **Prolongational Reduction (PR):** Tree modeling **psychological tension and relaxation** across spans via **right-branching** (tensing/departure from stability) vs. **left-branching** (relaxing/return to stability) across strong prolongation, weak prolongation, and progression.

Herremans & Chew's **MorpheuS** (*IEEE Trans. Affective Computing*, `arXiv:1812.04832`) validates this algorithmically: by combining an explicit **tonal tension curve** (cloud diameter, tensile strain, cloud momentum) with **hard-constrained repeated pattern templates** solved via Variable Neighborhood Search, an algorithm generates concert-performed polyphonic music with unmistakable long-range narrative coherence.

---

## 2. Classical & Modern Macro-Form Algorithms (2–5 Minute Blueprints)

### 2.1 Phrase-Level Archetypes (Caplin / Open Music Theory v2)
True phrases are asymmetrical tension-release arcs, NOT symmetric 4-bar grids (`omt-phrase-archetypes.md`, `omt-foundational-concepts.md`):
- **The Sentence (`1+1+2` or `2+2+4` bars — forward-driving energy):**
  1. *Presentation* (first half): `Basic Idea (b.i.)` over tonic prolongation + `Varied Repetition (b.i.')` (transposed to `V` or statement-response `I -> V`).
  2. *Continuation* (second half): Driven by **four formal accelerators**: (a) **Fragmentation** (halving unit length, e.g. 2-bar -> 1-bar -> 1/2-bar), (b) **Harmonic Rhythm Acceleration** (chord changes double in speed), (c) **Diatonic Sequence** (transposed steps), and (d) **Increased Rhythmic Activity** + **Liquidation** (stripping distinctive motivic quirks down to neutral cadential drive) culminating in a **Cadence** (`HC`, `IAC`, or `PAC`).
- **The Period (`4+4` or `8+8` bars — question/answer balance):**
  1. *Antecedent* (`b.i. + c.i.`): Ends on a **weaker cadence** (typically **Half Cadence `HC`** on `V`, creating open ITPRA tension).
  2. *Consequent* (`b.i.' + c.i.'`): Restates the basic idea (confirmation!) then modifies the contrasting idea to close on a **stronger cadence** (**Perfect Authentic Cadence `PAC`** on `I`, or modulates to `V`/`III`).
- **Compound Period (16 bars):** Two 8-bar *Sentences* paired as Antecedent (`HC`) + Consequent (`PAC`), immediately providing 16 bars of non-repeating hierarchical grammar.

### 2.2 Large-Scale Macro-Form Templates
To sustain 2–5 minutes (64–160 bars at 100–130 BPM), phrases nest inside macro-architectures (`omt-sonata-form.md`, `omt-rondo.md`, `wiki-variation-music.md`, `wiki-passacaglia.md`, `wiki-golden-ratio-music.md`):

| Macro-Form | Structural Graph & Key Plan | Cognitive Mechanism | Ideal Duration |
|---|---|---|---|
| **Sonata-Allegro** | `Expo [P(I) -> TR(mod) -> MC -> S(V/III) -> C] -> Dev [frag/seq/remote keys -> V-lock] -> Recap [P(I) -> S(I!) -> C] -> Coda` | Maximum long-range ITPRA: unresolved tonal duality (`S` in `V`) creates 2-minute narrative pull resolved only in Recapitulation (`S` in `I`). | 3–5 min (96–160 bars) |
| **Rondo (`ABACA` / `ABACABA`)** | Alternating tonic **Refrain `A`** (varied orchestration each return) and contrasting **Episodes `B` (`V`/`III`), `C` (`vi`/`iv`, developmental)** | Textbooks Berlyne's Wundt curve: `A` refreshes Confirmation while `B`/`C` reset Novelty before habituation sets in. | 2.5–4 min (80–128 bars) |
| **Theme & Variations** | `Theme(Period) -> Var1(rhythmic dim.) -> Var2(counterpoint) -> Var3(minore/maggiore) -> Var4(syncopated/dense) -> Var5(grand finale) -> Coda` | Holds macro-harmonic skeleton constant (low $H$) while mutating surface rhythm, texture, mode, and timbre (high $I$). | 2.5–4.5 min (80–144 bars) |
| **Passacaglia / Chaconne** | Repeating 4- or 8-bar ground bass / chord cycle where *every pass* escalates upper-voice counterpoint, register, rhythmic subdivision, and timbre | Turns looping from a liability into a hypnotic cumulative ascent (Baroque + electronic techno/minimalism synthesis). | 2–4 min (64–128 bars) |
| **Through-Composed + $\phi$ Climax** | Continuous motivic metamorphosis governed by a global tension curve with primary climax at **$\phi \approx 0.618$** (`wiki-golden-ratio-music.md`, Debussy *Reflets dans l'eau*, Bartók) | Places maximal register, density, harmonic distance, and loudness at 61.8% elapsed time, preceded by a brief pre-climax breath/drop (contrastive valence) and followed by a 38.2% denouement/coda. | 2–5 min (64–160 bars) |

### 2.3 Symbolic Motivic Development Operators
Motives guarantee unity across novel sections (`omt-foundational-concepts.md`, `wiki-motif-development.md`). An algorithmic composer needs **exact algebraic operators** on `Motif = Array[(scale_step_delta, dur_rat, accent)]`:
- `diatonic_transpose(steps)` — preserves contour & scale-degree cohesion while shifting harmonic function.
- `sequence(step, count)` — chains shifted copies to drive Sentence continuations and Sonata developments.
- `fragment(slice_mode, frac)` — truncates to head or tail cell to accelerate structural rhythm.
- `liquidate(target_uniformity)` — progressively smooths leaps and idiosyncratic rhythms into stepwise cadential drive.
- `augment(ratio)` / `diminish(ratio)` — doubles/halves rhythmic durations (e.g., bass chorale augmentation vs. climactic double-time diminution).
- `invert(axis)` / `retrograde()` / `interval_expand(factor)` — generates counter-subjects and climactic melodic widening while retaining rhythmic identity.

### 2.4 Generative Long-Form & Adaptive Middleware Architectures
- **Brian Eno's Asynchronous Incommensurate Loops (`eno-generative-music-1996.md`, `teropa-eno-systems-music.md`):** In *Music for Airports 2/1*, 7 deterministic single-note loops run at pairwise near-coprime durations (`17.7, 17.8, 18.4, 19.7, 20.0, 21.3, 22.1 s`, staggered offsets `3.1–14.1 s`). Because their LCM spans hours, harmonic voicings continually recombine without randomness—and **high silence ratios** prevent listener fatigue (*"the silences are just as important as the sounds"*, `teropa-eno-systems-music.md:802`). Eno's *Bloom*/*Scape* extend this to rule-based seed "gardening" reacting to tonal mood fields.
- **Wwise / FMOD Interactive Music (`fmod-authoring-events.md`, `wwise201-same-time-transition.md`, `wwise201-transition-segment-config.md`, `wwise201-stinger-sync.md`):** Combines **horizontal re-sequencing** (prioritized `(Source, Dest)` transition matrix, beat/bar quantization, bar-relative tempo-invariant phase offsets, bridge transition segments), **vertical remixing** (continuous multi-parameter RTPC curves modulating filter/reverb/stems), and **beat-quantized pickup stingers** (cymbal swells/drum fills whose pre-entry lands their apex on the next structural boundary).

---

## 3. Audit of Current BachBit (`src/score`, `src/dsl`, `src/engine`): Why It Sounds Like a Mechanical Loop

Inspecting `/home/charl/code/bachbit/` reveals **six exact architectural root causes** explaining why current pieces sound like simple layered loops rather than composed journeys:

1. **Additive Binary Bar-Gating (`.during(a, b)`) Over Tiny 16-Bar Loops:** In `examples/bachbit-prelude.wzr:9-35` and `src/engine/engine.mbt:211-235`, form is purely rectangular on/off gating (`during(0,15)`, `during(4,15)`, `during(8,14)`, `during(14,16)`). Total length is **16 bars (35.5 s at 108 BPM)**—a single "wedding-cake" stem stack where every track loops a static 1-, 4-, or 8-bar literal pattern verbatim (`fugue_vibes` repeats 4 bars identically across bars 4–15; `pulse_kick` repeats 1 bar identically 6 times).
2. **`AdaptiveGraph` & `AutoCurve` Are Dead Code in the Compiler:** Although `src/score` already defines `AdaptiveGraph`, `TransitionRule`, `Stinger`, and `AutoCurve::eval_at`, **`src/engine/engine.mbt:364` hardcodes `adaptive: @score.AdaptiveGraph::empty()`**, and **`engine.mbt:260-293` emits `automation: []` on every single event**. Zero filter sweeps, zero phrase crescendos, zero pickup stingers, and zero section transitions ever execute!
3. **Verbatim Multi-Pass Repetition With Zero Motivic Evolution:** `src/score/hotswap.mbt:190-217` wraps one flat `events: Array[EventV3]` array verbatim across loop passes (`pass_start_frame(pass, loop_frames)`). Pass 2 is bit-identical to Pass 1—trapping the listener in the **(Low $H$, Low $I$)** boredom quadrant of Cheung/Berlyne space.
4. **Flat 1-Bar Hash-Jitter Velocity Instead of Hierarchical Hypermeter:** `src/engine/engine.mbt:248-259` assigns every beat `is_downbeat ? 0.94 : 0.80` plus uniform hash noise `±0.07`. Bar 1 beat 1 gets the exact same accent as Bar 12 beat 1 (climax) and Bar 15 beat 1 (cadence), erasing GTTM grouping, hypermeter, and phrase breath.
5. **Static Key, Static Cadences, Static Tempo (`cps`):** `ScoreV3` (`src/score/types.mbt:273-286`) has a single global constant `cps` and zero harmonic plan. Pieces never modulate (`I -> V`/`III`/`vi`), never contrast Half Cadences (`HC`) against Perfect Authentic (`PAC`) or Deceptive (`V -> vi`) cadences, and never breathe with cadential *ritardando* or pre-climax *caesura*.
6. **Wall-to-Wall Texture Without Structural Silence or $\phi$ Climax:** Tracks pile up monotonically to bar 8 and stay flat through bar 14 with zero contrastive pre-climax drop, zero phrasing rests, and zero golden-ratio tension architecture.

---

## 4. Concrete MoonBit 1.0 RC1 v2 Form & Narrative Engines

To elevate BachBit from 16-bar loop stacks to **genuinely moving 2–5 minute algorithmic compositions**, add three pure, deterministic MoonBit 1.0 RC1 engines (`src/form/` feeding extended `ScoreV4` / `src/score/` + `src/engine/`):

### Engine 1: `NarrativeFormPlanner` (GTTM Prolongational Tree + $\phi$ Tension/Wundt Governor)
Compiles declarative macro-form blueprints (`Sonata`, `Rondo`, `ThemeVariations`, `Passacaglia`, `ThroughComposed`) into 64–160 bar (2–5 min) hierarchical `FormPlan`s governed by continuous **Tension**, **Novelty (Wundt)**, and **Tempo** curves:

```moonbit
///|
#derive(Debug, Eq)
pub(all) enum MacroFormKind {
  Sonata
  Rondo(episodes~ : Int)          // 2 => ABACA, 3 => ABACABA
  ThemeVariations(count~ : Int)
  Passacaglia(passes~ : Int)
  ThroughComposed(total_bars~ : Int)
}

///|
#derive(Debug, Eq)
pub(all) enum CadenceKind {
  None
  HalfCadence       // -> V (open tension)
  ImperfectAuth     // V -> I (weak closure)
  PerfectAuth       // V -> I root-to-tonic (full closure)
  Deceptive         // V -> vi / bVI (ITPRA contrastive-valence spike!)
  Plagal            // IV -> I (coda warmth)
}

///|
#derive(Debug, Eq)
pub(all) struct ProlongNode {
  section_id : String
  start_bar : Int
  bars : Int
  key_offset_semis : Int          // 0=I, 7=V, 3/4=III, 9=vi, 5=IV
  mode_shift : Int                // 0=home, 1=parallel major/minor
  target_tension : Double         // [0.0, 1.0]; climax peaks at bar ~0.618*N
  target_novelty : Double         // Wundt band [0.28, 0.48], optimum ~0.382
  cadence : CadenceKind
  pre_arrival_breath_beats : Double // contrastive silence/caesura before arrival
  rubato_end_ratio : Double       // e.g. 0.88 = 12% cadential ritardando
  children : Array[ProlongNode]   // GTTM right-branch (tensing) / left-branch (relaxing)
}
```
- **Algorithms:**
  1. **Golden-Ratio Tension Curve Synthesis:** Places the global tension peak at `climax_bar = (total_bars.to_double() * 0.618).round().to_int()`, inserts a 0.5–2 beat pre-climax breath/drop (ITPRA contrastive valence), and drives section-level `AutoCurve`s (`cutoff_hz`, `gain`, `reverb_mix`, register ceiling, harmonic rhythm) automatically into every compiled `EventV3`.
  2. **Wundt Novelty Budgeter:** Tracks rolling structural similarity $C \in [0, 1]$ across bars; whenever $N = 1 - C < 0.25$ (loop fatigue), forces a variation operator, key tonicization, or deceptive cadence; whenever $N > 0.50$ (overload), schedules a literal motif/refrain confirmation (`A` return).
  3. **Piecewise `TempoCurve`:** Maps rational beat time to frames with smooth cadential *ritardando* (`rubato_end_ratio`) at major `PAC`/`HC` boundaries and subtle phrase-peak push/pull.

### Engine 2: `MotivicPhraseEngine` (Caplin Sentence/Period Compiler + Symbolic Motivic Algebra)
Replaces literal repeated mini-notation bars with a **first-class `Motif` + Phrase Grammar Compiler**:

```moonbit
///|
#derive(Debug, Eq)
pub(all) struct MotifNote {
  degree_delta : Int   // diatonic steps from anchor (0 = tonic/chord-tone)
  dur_beats : Double
  accent : Double      // [0.0, 1.0]
  is_rest : Bool
}

///|
#derive(Debug, Eq)
pub(all) enum MotivicOp {
  Identity
  DiatonicTranspose(steps~ : Int)
  Sequence(step~ : Int, reps~ : Int)
  Fragment(take_tail~ : Bool, ratio~ : Double)
  Liquidate(stepwise_bias~ : Double)
  RhythmicScale(factor~ : Double)  // 2.0=augment, 0.5=diminish
  Invert(axis_degree~ : Int)
  Retrograde
  IntervalExpand(scale~ : Double)
}

///|
#derive(Debug, Eq)
pub(all) enum PhraseArchetype {
  Sentence(bi_bars~ : Int, cadence~ : CadenceKind)
  Period(ant_bars~ : Int, ant_cad~ : CadenceKind, cons_cad~ : CadenceKind)
  CompoundPeriod(half_bars~ : Int, final_cad~ : CadenceKind)
  PassacagliaPass(pass_idx~ : Int, density_tier~ : Int)
}
```
- **Algorithms:**
  1. **Sentence Realizer:** Emits `b.i.` -> `DiatonicTranspose`/`Statement-Response b.i.'` -> **Continuation** (`Fragment(ratio=0.5)` + `Sequence` + 2× harmonic rhythm + `Liquidate`) -> targeted `CadenceKind` (with delayed suspension/appoggiatura when `target_tension > 0.7`).
  2. **Period Realizer:** Emits `Antecedent` closing on `HalfCadence` (`V`) -> `Consequent` reusing `b.i.` (low-$H$ confirmation) then mutating `c.i.` into `PerfectAuth` (`I`) or `Deceptive` (`V -> vi`, triggering a 2-bar cadential extension!).
  3. **GTTM Hypermetrical Dynamics Engine:** Replaces `engine.mbt:248`'s flat 1-bar hash jitter with multiplicative hierarchical accenting: `vel = base * hypermeter_weight(bar_in_phrase) * phrase_arch(pos_in_phrase) * tension_curve(global_pos) + micro_humanize`.

### Engine 3: `EnoAdaptiveDirector` (Coprime Asynchronous Evolution + Wired Adaptive/Stinger Runtime)
Unifies generative ambient evolution with BachBit's already-verified `HotSwapScheduler` & `AdaptiveGraph`:

```moonbit
///|
#derive(Debug, Eq)
pub(all) struct CoprimeVoiceLoop {
  id : String
  period_beats : Double     // pairwise coprime / incommensurate (e.g. 17.7, 19.7, 21.3)
  phase_offset_beats : Double
  silence_duty : Double     // [0.35, 0.85] enforced breathing room
  pitch_pool : Array[Int]   // constrained to active ProlongNode harmonic field
  timbre_curve : @score.AutoCurve
}

///|
pub struct NarrativeDirector {
  priv form : Array[ProlongNode]
  priv coprime_layers : Array[CoprimeVoiceLoop]
  priv adaptive : @score.AdaptiveGraph
  priv mut pass_counter : Int
}
```
- **Algorithms:**
  1. **Per-Pass Passacaglia/Adaptive Mutation:** Instead of repeating `events` verbatim across passes (`hotswap.mbt:190`), each pass increments `pass_counter`, deterministically applying a progressive `MotivicOp` + orchestration/register shift + filter `AutoCurve` so loops evolve organically.
  2. **Incommensurate Coprime Layering:** Schedules ambient/pad/bell voices on pairwise coprime periods filtered through the current `ProlongNode`'s harmonic field with enforced `silence_duty >= 0.4` (preventing Eno's "crowding" failure mode).
  3. **Live Structural Stingers & Transition Wiring:** Activates `select_transition` + `schedule_stinger_quantized` inside `src/engine` so every section boundary fires a quantized pickup anacrusis (reverse swell, drum fill, or contrapuntal lead-in) whose apex lands sample-accurately on the new section's downbeat.

---

## 5. Quantitative Musicality Gates for Wave 5 Implementation

To verify that v2 pieces truly transcend static loops, enforce automated L0/L3 musicality assertions in `src/verify_qa`:
1. **Duration & Macro-Arc Gate:** Full showcase pieces span `>= 64` bars (`>= 120 s`), with peak energy/tension located in `[0.55, 0.72]` of total duration ($\phi \approx 0.618$ band).
2. **Wundt Novelty Gate:** Rolling 4-bar pitch-rhythm Jaccard novelty across the piece stays inside `[0.22, 0.55]` (rejecting both verbatim 4-bar clones `N < 0.05` and unstructured noise `N > 0.75`).
3. **Phrase Cadence Contrast Gate:** Every `Period` exhibits distinct antecedent (`HC`/`IAC`) vs. consequent (`PAC`/`Deceptive`) harmonic closure; every `Sentence` exhibits measurable continuation fragmentation or harmonic-rhythm acceleration (`>= 1.5x` vs. presentation).
4. **Dynamic Automation & Breathing Gate:** `>= 60%` of melodic/harmonic events carry non-empty monotonic `AutoCurve`s, velocity dynamic range spans `>= 0.35` across phrase/section arcs, and each 16-bar span contains `>= 5%` structural phrasing silence/breath.
