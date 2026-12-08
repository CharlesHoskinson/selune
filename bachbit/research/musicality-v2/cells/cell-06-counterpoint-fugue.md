# Wave 4 Research — Cell 06: Algorithmic Counterpoint, Fugue, Canon & Bach Rules for BachBit v2

## 1. Forensic Audit: Why `bachbit-prelude.wzr` Sounds Like Stacked Loops, Not Bach

Inspecting `/home/charl/code/bachbit/examples/bachbit-prelude.wzr` (35 lines), `src/harmony/pkg.generated.mbti`, and `src/dsl/pkg.generated.mbti` reveals five concrete structural causes for the mechanical, loop-bound sound:

1. **Zero Imitation — Only Stacked Fixed-Bar Loops**:
   - `fugue_vibes` (`bachbit-prelude.wzr:24`) is a static 4-bar melody repeating verbatim across bars 4–15 (nearly three identical passes). No second voice ever enters with a **real or tonal answer** at the fifth (`A minor`), nor does Voice 1 transition to a **countersubject**.
   - `counter_marimba` (`L25`) is another static 4-bar arpeggio loop (`Dm, Bb, Gm, A`) stacked vertically on top of `fugue_vibes`, not an invertible countersubject.
   - `tzfm_solo` (`L32`) is a third static 4-bar 8th-note scalar loop dropped into bars 8–14 with zero cross-voice collision awareness.
2. **Concrete Contrapuntal Collisions & Cross-Relations**:
   - In bar 8 beat 3, `fugue_vibes` descends `d5 -> c5 -> bb4` while `tzfm_solo` runs `d5 -> cs5 -> d5`, producing an unprepared simultaneous **false relation (`C` natural vs. `C#`)** and harsh minor-second clash — violating Bach's exact cross-relation rule (Ebcioğlu AAAI-86, p. 786: cross-voice chromatic alteration is restricted to `dim7` or `V65` with sharpened 5th in bass or flattened 3rd in soprano).
   - In bar 9, `tzfm_solo` runs straight down `g5 f5 e5 d5 c5 bb4 a4 g4` against `Bb` harmony, colliding unprepared `c5`/`e5` against `bb3`/`d4`/`f4`.
3. **Homophonic Rhythmic Lockstep (Zero Species Independence)**:
   - On bar 8 beat 1, `lute_arps`, `organ_pedal`, `fugue_vibes`, `counter_marimba`, `tzfm_solo`, 4-voice `chorale_organ`, and `cathedral_chime` all strike simultaneously. All four melodic tracks share identical straight 8th-note grids (8 notes/bar) with **zero 4th-species suspensions (`7-6`, `4-3`, `9-8`, `2-3`)**, zero syncopated ties across barlines, and zero complementary rhythmic interlocking (when one voice moves fast, another should sustain).
4. **Static Harmonic Ostinato (Zero Fugal Tonal Architecture)**:
   - Bars 0–14 repeat one 8-bar ostinato (`Dm - Bb - Gm - A | Dm - C - Bb - A`) with zero modulation to the dominant (`Am`) or relative major (`F`), zero exposition -> episode (circle-of-fifths motivic sequence) -> middle-entry -> stretto trajectory, and only a bolted-on 2-bar `lute_picardy` + `chorale_picardy` static D-major slab (`L17, L29`).
5. **Architectural Gap in `src/harmony` and `src/dsl`**:
   - BachBit already provides strong primitives in `src/harmony/pkg.generated.mbti`: diatonic `SpelledPitch` (`step`, `midi`, `fifths_k`), `ScaleDef`, Viterbi block-chord `voice_progression` (`VoiceLeadConfig`), constrained Markov (`generate_constrained`), Chew Spiral Array tension (`score_spiral_tension`), Neo-Riemannian `tonnetz_shortest_path`, and deterministic `EvalCtx`.
   - However, `voice_progression` (`src/harmony/voice_leading.mbt:1-110`) only voices **vertical homophonic chord slabs** — there is **zero horizontal polyphonic solver**, zero species counterpoint engine, zero invertible counterpoint constraint, zero canon/fugue combinator in `src/dsl`, and zero phrase-level tension grammar (SPEAC).

---

## 2. Primary Literature Synthesis (21 Verified Sources in `cell-06-sources.tsv`)

### 2.1 Fux Species Counterpoint & Algorithmic Solvers (Schottstaedt, Ebcioğlu, Strasheela, PWGL)

| System / Source | Core Formalism | Key Algorithmic Mechanism | Critical Lesson for BachBit v2 |
|---|---|---|---|
| **Fux *Gradus ad Parnassum* / OMT 1st–5th Species** (`omt-species1/4/5.md`) | Rules for 1:1, 2:1, 4:1, syncopated 4th, and florid 5th species | Exact 3-stage suspension grammar (`Preparation` consonant weak beat -> `Suspension` tied dissonant strong beat `7-6`, `4-3`, `9-8` upper / `2-3` bass -> `Resolution` downward by step on weak beat; never double resolution above suspension). | **Suspensions + complementary rhythm** are the single strongest cure for mechanical stacked-loop sound. |
| **Bill Schottstaedt STAN-M-19 (`fux.c`, `Counterpoint.hpp`)** | Event-driven asynchronous multi-voice (up to 6 voices) branch-and-bound best-first search | Advances time via `NextTime = min_v Onset[VIndex(t, v)+1][v]` across heterogeneous rhythms (8th-note tick `Whole=8..Eighth=1`); separates hard rules (`infinity=1_000_000`: parallel 5th/8ve, dissonance, unresolved ligature, cross below bass, doubled leading tone) from **Fibonacci soft weights (`1, 2, 3, 5, 8, 13, 21, 34`)**; dynamically tightens `MaxPenalty *= PenaltyRatio` after `BrLim` branches; uses **11 idiomatic 5th-species rhythmic bar cells (`RhyPat[0..10]`)**. | Directly portable to pure MoonBit with `FixedArray` zero-GC hot loops and deterministic seeded tie-breaking via `EvalCtx`. |
| **Kemal Ebcioğlu CHORAL (`AAAI86-130.pdf`, `CHORAL.md`)** | 354-rule BSL expert system with **6 synchronized viewpoints** & dependency-directed backjumping | Runs 6 parallel views: (1) *Chord skeleton* (clock: key/degree/inversion/modulation/cadence), (2) *Fill-in* (4 lockstep voice automata producing suspensions, chained suspensions, passing/neighbor tones & bold passing-tone clashes), (3) *Time-slice* (8th-note vertical slice banning ornamental parallels), (4) *Melodic string* & (5) *Merged melodic string* (banning 7ths/9ths spanned in 3 notes), (6) *Schenkerian Urlinie/bass parser*. Stratifies rules into **Production rules** (generate), **Constraints** (hard early prune), and **Heuristics weighted by decreasing powers of 2** (strict lexicographic preference without magic numbers). Tags each variable with stack level to backjump straight to the failing cause. | Two-stage **Chord Skeleton -> 8th-Note Fill-In Automata** with multi-view validation produces genuine Bach voice-leading density without combinatorial explosion. |
| **Torsten Anders Strasheela & PWGL Cluster-Rules** (`strasheela-fux1/florid/realtime-cp.md`, `pwgl-counterpoint-rules.lisp`) | Joint pitch + duration Finite Domain CSP with left-to-right score distribution | Beats Score-PMC (which required fixed rhythms) by searching pitch and duration jointly; enforces **gradual duration ratios (`<= 1:2`)**, **Schoenberg unique phrase peak & valley** (single highest/lowest pitch per phrase, neither first nor last, distinct across adjacent phrases), formal **`IsCanon`** equality constraints, pairwise `:open` / `:open-and-hidden` parallel checks, and **bounded-time search with safe fallback** for real-time performance. | Adds macro-melodic contour (single climax prevents meandering), joint rhythmic variety, and strict real-time budget guarantees (`FuelMeter`). |

### 2.2 J.S. Bach Fugue, Invertible Counterpoint & Canon Mechanics

From `wiki-fugue.md`, `wiki-invertible.md`, `wiki-canon.md`, `wiki-musical-offering.md`, and `wiki-art-of-fugue.md`:

1. **Subject Design Criteria**: Concise (1.5–4 bars), distinct rhythmic head + contrasting tail (Head = memorable leap/arpeggio; Tail = stepwise/16th-note figure ideal for episode sequences), clear tonic/dominant polarity, single melodic climax, range within a 9th–10th.
2. **Real vs. Tonal Answer Mutation Algorithm**:
   - Default (**Real Answer**): exact diatonic transposition of Subject up a 5th (`+4` diatonic steps, `+7` semitones into dominant key `V`).
   - Trigger for **Tonal Answer**: (a) Subject begins on `5̂`, (b) Subject leaps `1̂ -> 5̂` or `5̂ -> 1̂` in the head, or (c) Subject modulates to `V` at its tail.
   - **Mutation rule**: Within the head up to the mutation pivot (usually immediately after the opening `1̂–5̂` gesture), map `5̂ -> 1̂` (up a 4th instead of 5th to `2̂`) and `1̂ -> 5̂` so tonicity is preserved (classic example: Bach WTC I Fugue in G minor BWV 861, opening `D -> G` answered by `G -> D`), then resume exact diatonic transposition in `V`.
3. **Invertible (Double & Triple) Counterpoint Interval Tables** (`wiki-invertible.md`):
   When two voices invert at interval `N`, original diatonic interval `d` maps to `d' = (N + 1) - d`:
   - **At the Octave (`N = 8`, sum = 9)**: `1↔8, 2↔7, 3↔6, 4↔5`. **Hard Rule**: Perfect 5ths become dissonant 4ths when inverted; therefore a regular countersubject (`CS1`) must **forbid unprepared/unresolved vertical 5ths** (relying on `3rds ↔ 6ths` and `8ves ↔ 1s`, with `7-6` suspensions inverting to `2-3` bass suspensions!).
   - **At the Tenth (`N = 10`, sum = 11)**: `1↔10, 2↔9, 3↔8, 4↔7, 5↔6`. **Hard Rule**: 3rds become 8ves and 6ths become 5ths; therefore **consecutive parallel 3rds and parallel 6ths are forbidden** (forcing contrary/oblique motion), while `5ths ↔ 6ths` remain consonant!
   - **At the Twelfth (`N = 12`, sum = 13)**: `1↔12, 2↔11, 3↔10, 4↔9, 5↔8, 6↔7`. **Hard Rule**: 6ths invert to dissonant 7ths (must be treated as prepared suspensions `6-5` -> `7-8` or avoided), while `3rds ↔ 10ths` and `5ths ↔ 8ves` stay consonant!
4. **Canonical 3- and 4-Voice Fugue Macro-Form**:
   - **Exposition**: Voice 1 (`S` in `I`) -> Voice 2 (`A` in `V`) + Voice 1 (`CS1`) -> optional **Codetta** (short 0.5–1 bar bridge modulating `V -> I`) -> Voice 3 (`S` in `I`) + `CS1` + `CS2` -> Voice 4 (`A` in `V`) + `CS1` + `CS2` + Free counterpoint.
   - **Episodes**: Non-thematic bridges (2–4 bars) built from **motivic sequences** (fragmented head or tail of `S`/`CS1`) driven around a **descending circle of fifths** (`i -> iv -> VII -> III -> VI -> ii° -> V -> i` in minor; `I -> IV -> vii° -> iii -> vi -> ii -> V -> I` in major) with interlocking `7-6` or `4-3` suspension chains, modulating cleanly between entries.
   - **Middle Entries**: Subject + permuted invertible countersubjects in closely related keys (minor fugue: `III` relative major, `v` dominant minor, `iv` subdominant minor; major fugue: `vi` relative minor, `IV`, `ii`).
   - **Stretto & Climax**: Imitative overlapping entries at compressed lag `Δt < dur(S)` (often combined with inversion or augmentation as in *The Art of Fugue* BWV 1080), followed by a **Dominant Pedal Point (`5̂`)** building harmonic tension into a **Tonic Pedal (`1̂`) + Picardy Third Cadence** (in minor keys).
5. **Canon Taxonomy (*The Musical Offering* BWV 1079 & Euterpea)**:
   - Strict canon at unison/5th/8ve, **Crab canon** (*canon cancrizans*: `m :=: retro m`), **Mirror canon** (*per motum contrarium*: `m :=: invert_diatonic axis m`), **Mensuration/Prolation canon** (*per augmentationem*: `m :=: tempo 0.5 m`), **Spiral/Modulating canon** (*per tonos*: rises a whole step each cycle), and **Perpetual canon** (*canon perpetuus*: seamless wrap-around boundary constraints).

### 2.3 David Cope's EMI & SPEAC Tension-Resolution Grammar (`cope-speac-analysis.lisp`, `wiki-emi-cope.md`)
- Cope's `speac-analysis.lisp` (`L433-489`) abstracts harmonic/contrapuntal weights into 5 recursive functional roles at beat, bar, and phrase hierarchies:
  - **S (Statement)**: stable, near-mean tension establishing tonal identity (tonic subject entry).
  - **P (Preparation)**: rising transitional tension leading toward Statement or Antecedent (codetta, pre-dominant episode).
  - **E (Extension)**: sustained local plateau (`|w_i - w_{i-1}| < 0.2`) prolonging the active function (sequential episode continuation).
  - **A (Antecedent)**: local tension maximum (`w_i ≈ largest`) demanding resolution (dominant arrival, stretto climax, dominant pedal, cadential `6/4 -> V7`).
  - **C (Consequent)**: sharp tension drop immediately following `A` (`prev == A && w_i ≈ smallest`) delivering closure (authentic or Picardy cadence).
- Combined with **Signatures** (idiomatic recurring Bach cadential/ornamental patterns, e.g. `4-3` suspension into raised `7̂ -> 1̂`, cambiata) and **Earmarks** (structural guideposts signaling impending modulation or cadence), SPEAC prevents flat, directionless loops by enforcing a macro-level tension curve (e.g. `S -> P -> E -> A -> C`).
- **Unique BachBit Synergy**: BachBit ALREADY computes Chew Spiral Array tension (`score_spiral_tension` in `src/harmony/pkg.generated.mbti:97`)! Feeding `TensionScore.total` straight into a MoonBit `classify_speac` function gives mathematically grounded SPEAC phrase planning with zero arbitrary lookup hacks.

### 2.4 Euterpea Algebraic Music Combinators (`euterpea-Music.lhs`, `euterpea-MoreMusic.lhs`)
- Euterpea proves that polyphonic structures compose cleanly as pure algebraic combinators over duration-bearing trees (`:+:` sequential, `:=:` parallel):
  - Exact duration-aligned retrograde (`retro (m1 :=: m2)` pads the shorter branch with leading `rest(|d1 - d2|)` so simultaneous vertical endings stay aligned when reversed — critical for true crab canons!).
  - Higher-order recursive canon/cascade generator: `rep f g n m = m :=: g (rep f g (n-1) (f m))` (`MoreMusic.lhs:87-90`) constructs arbitrary `n`-voice canons, strettos, and prolation cascades in 3 lines by parameterizing pitch transform `f` (e.g. diatonic transposition / inversion / augmentation) and time shift `g` (`offset Δt`).

---

## 3. BachBit v2 MoonBit 1.0 RC1 Polyphonic Architecture (`hoskinson/bachbit/counterpoint`)

We design a new zero-external-dependency package `src/counterpoint` (importing only `hoskinson/bachbit/harmony` and `hoskinson/bachbit/time`) exposing **3 complementary solvers** plus clean `.wzr` DSL primitives. Every solver operates on **diatonic `SpelledPitch`** (`step`, `midi`, `fifths_k`) so interval qualities (m3 vs. aug2, P5 vs. dim5, cross-relations, raised harmonic-minor leading tones) are exact, and every tie-breaker is 100% deterministic via `EvalCtx`.

### 3.1 Core Data Types (MoonBit 1.0 RC1 Syntax)
```moonbit
///|
#derive(Debug, Eq)
pub(all) enum Species {
  First    // 1:1 note-against-note
  Second   // 2:1 passing tones on weak half-bars
  Third    // 4:1 passing, neighbor, cambiata
  Fourth   // Syncopated suspensions (7-6, 4-3, 9-8, 2-3)
  Fifth    // Florid mix (Schottstaedt 11 rhythmic cells + tied suspensions)
}

///|
#derive(Debug, Eq)
pub(all) enum InvertibleAt {
  None
  Octave   // sum = 9: forbids unprepared 5ths (5 -> 4)
  Tenth    // sum = 11: forbids parallel 3rds/6ths (3->8, 6->5)
  Twelfth  // sum = 13: forbids unprepared 6ths (6 -> 7)
}

///|
#derive(Debug, Eq)
pub(all) enum SpeacRole { Statement; Preparation; Extension; Antecedent; Consequent }

///|
#derive(Debug, Eq)
pub(all) struct VoiceNote {
  onset_ticks : Int32         // 8 ticks = 1 whole note (Schottstaedt grid; 16 = 16th-note resolution)
  dur_ticks : Int32
  pitch : @harmony.SpelledPitch
  tied_from_prev : Bool       // Marks 4th/5th-species suspension preparation
  role : NoteRole             // ChordTone | Passing | Neighbor | Suspension | Cambiata | Pedal
}

///|
#derive(Debug, Eq)
pub(all) struct PolyScore {
  voices : Array[Array[VoiceNote]]  // 0 = Soprano .. N-1 = Bass
  key_root_pc : Int32
  is_minor : Bool
  total_ticks : Int32
  speac_arc : Array[SpeacRole]
}
```

### 3.2 Top 3 MoonBit v2 Counterpoint & Fugue Solvers

#### Solver 1: `SpeciesSolver` — Asynchronous Multi-Voice Fux/Schottstaedt + Ebcioğlu Fill-In Engine
- **Algorithm**:
  1. **Skeleton & Rhythm Planning**: Accepts a fixed `cantus_firmus : Array[VoiceNote]` (or a chord skeleton from `ScaleDef` + `SpeacPlan`) and assigns complementary 5th-species rhythmic cells (`RhyPat[0..10]` with Strasheela `<= 1:2` adjacent duration ratios and staggered inter-voice attack density so voices breathe rather than striking in lockstep).
  2. **Event-Driven Time-Slice Branch-and-Bound** (Schottstaedt `BestFitFirst` + Ebcioğlu multi-view constraints): Advances across merged onset ticks `t_0 < t_1 < ... < t_M`. At each tick `t_k`, evaluates candidate `SpelledPitch` assignments simultaneously against **4 views**:
     - *Vertical Time-Slice View*: Exact diatonic consonance/dissonance classification; hard `INF` pruning of parallel/antiparallel 5ths & 8ves, voice crossings below bass, doubled leading tones, unprepared/unresolved suspensions, and non-Bach cross-relations.
     - *Invertible Projection View*: When `invertible != None`, simultaneously verifies the inverted interval `(N + 1) - d` so countersubjects are guaranteed invertible by construction!
     - *Melodic & Merged-Melodic View*: Bans augmented/diminished leaps, 7ths/9ths spanned in 3 notes, uncompensated skips `>= 5th`; enforces **Schoenberg unique phrase peak/valley**; applies **Schottstaedt Fibonacci soft penalties** (`1, 2, 3, 5, 8, 13, 21, 34`) for contrary motion preference, imperfect consonance richness (`3rds`/`6ths`), and chained `7-6`/`4-3` suspensions.
     - *Bounded Fuel & Intelligent Backjump*: Carries decision-depth tags (Ebcioğlu) to backjump past irrelevant steps and enforces a hard `branch_budget` (`FuelMeter` / Strasheela real-time fallback) so compilation completes in `< 5 ms` on native and `< 15 ms` on Wasm/JS!
- **Public API**:
  `pub fn solve_species(cantus : Array[VoiceNote], cfg : SpeciesConfig, ctx : @harmony.EvalCtx) -> PolyScore raise CounterpointError`

#### Solver 2: `FugueArchitect` — Algorithmic Baroque Fugue & Invertible Countersubject Composer
- **Algorithm (6 deterministic phases)**:
  1. **Subject Analysis & Tonal/Real Answer Derivation (`derive_answer`)**: Scans the head of `subject` for opening `5̂` or prominent `1̂ <-> 5̂` leap (or tail modulation to `V`). If triggered, constructs a **Tonal Answer** mutating `5̂ -> 1̂` and `1̂ -> 5̂` prior to the mutation pivot, then transposes diatonically into the dominant key (`V`) with properly raised leading tone (`#7̂` of `V`).
  2. **Invertible Countersubject Synthesis (`solve_countersubject`)**: Invokes `SpeciesSolver` with `Species::Fifth`, `InvertibleAt::Octave` (or `Tenth`/`Twelfth`), and rhythmic complementarity (`complement_rhythm(subject)` — inserts suspensions and flowing 8th/16th motion wherever the subject holds long notes, and vice versa!). Optionally solves a second countersubject `CS2` for 3–4 voice triple counterpoint.
  3. **Exposition Builder**: Schedules staggered voice entries (`Alto -> Soprano -> Bass` or `Soprano -> Alto -> Tenor -> Bass`): `S(I)` solo -> `A(V)` + `CS1` -> optional 1-bar modulating `Codetta` -> `S(I)` + `CS1` + `CS2` -> `A(V)` + `CS1` + `CS2` + Free voice.
  4. **Motivic Episode Generator (`build_episode`)**: Extracts a 1-bar head or tail motif from `subject`/`CS1`, drives it through a **descending circle-of-fifths sequence** (`step = -4` diatonic degrees per bar, e.g. `Dm -> Gm -> C -> F` modulating `i -> III`!) while `SpeciesSolver` weaves a 2-voice `7-6` or `4-3` suspension chain in the upper voices above a walking sequential bass.
  5. **Middle Entries & Stretto Finder (`find_stretto`)**: Places middle entries in closely related keys (`III`, `iv`/`v` in minor; `vi`, `IV` in major) permuting voice order of `(S, CS1, CS2)` (exploiting guaranteed invertibility!). Then searches candidate overlap lags `Δt in {2, 4, 6, 8}` ticks where `S` overlaps `S` (or `invert_diatonic(S)`) with zero unresolved hard vertical collisions, emitting a tight climax **Stretto**.
  6. **Dominant Pedal + Picardy Cadence Coda**: Anchors bass on `5̂` pedal (`2` bars) while upper voices resolve dissonant suspensions (`4-3`, `7-6`) through `V7`, resolving onto `1̂` tonic pedal with raised major third (Picardy third in minor keys).
- **Public API**:
  `pub fn compose_fugue(subject : Array[VoiceNote], cfg : FugueConfig, ctx : @harmony.EvalCtx) -> PolyScore raise CounterpointError`

#### Solver 3: `CanonAndSpeacEngine` — Algebraic Canon Combinators + Cope SPEAC Tension-Arc Engine
- **Algorithm**:
  1. **Euterpea-Style Polyphonic Algebra**: Pure functions over `Array[VoiceNote]` / `PolyScore`:
     - `retro(voice)` (duration-preserving time reversal)
     - `invert_diatonic(voice, scale, axis_step)` (melodic mirror inversion in diatonic space!)
     - `augment(voice, factor_num, factor_den)` (e.g. `2/1` augmentation, `1/2` diminution)
     - `canon_cascade(theme, voices, lag_ticks, diatonic_shift, transform)` (generalizes Euterpea's `rep f g n m` for strict, mirror, crab, mensuration, spiral *per tonos*, and perpetual canons!)
  2. **CSP-Verified Self-Consistent Canon Generator (`solve_canon`)**: Following Strasheela's `IsCanon`, constrains voice `0` against its own delayed/transformed image (`retro`, `invert_diatonic`, or `+4` steps at the 5th) using `SpeciesSolver`, ensuring even crab and perpetual canons satisfy Fuxian consonance and suspension rules with zero accidental clashes!
  3. **Cope SPEAC + Chew Spiral Array Planner (`plan_speac_form`)**: Evaluates candidate phrase progressions with `score_spiral_tension` (`src/harmony`), labels each bar via Cope's `S/P/E/A/C` classifier (`cope-speac-analysis.lisp`), rejects flat/monotonous progressions (`> 2` consecutive identical `E` roles), and injects idiomatic Bach cadential **signatures** (e.g. `ii6 -> V(4-3) -> I`) at `A -> C` boundaries.

### 3.3 Proposed `.wzr` DSL Surface (How `bachbit-prelude.wzr` Transforms)
Instead of 35 lines of hand-typed clashing loops, a BachBit v2 composer writes:
```wzr
tempo 108
scale "D minor"
tuning "5limit"

subject s1 = note("a4 ~ f5 e5 d5 c5 bb4 a4 | d5 ~ bb4 c5 d5 ~ f5 e5")

fugue main_fugue {
  subject: s1,
  voices: 3,                  // Soprano (tzfm), Alto (vibraphone), Bass (organ ladder)
  answer: "auto",             // Detects opening A4 (5^) -> derives tonal answer on D4!
  invertible: "octave",       // Guarantees CS1 works cleanly above or below S/A
  species: 5,                 // Florid 5th species with 7-6 / 4-3 suspensions
  form: "expo -> ep(III) -> mid(III) -> ep(iv) -> stretto -> pedal(V) -> picardy",
  speac: "S P E A C"
}
```
And for canons:
```wzr
canon crab_offering = crab(s1).verify_counterpoint(species: 5)
canon spiral_5th    = canon(s1, voices: 3, lag: 1, shift: "+5th", mode: "per_tonos")
```

### 3.4 Verification & Musicality Quality Gates (L0–L2)
- **L0 Contrapuntal Auditor (`audit_polyscore`)**: Deterministic verifier asserting: (a) **0 parallel/antiparallel 5ths or 8ves** on strong/8th-note slices, (b) **100% prepared & step-resolved dissonances/suspensions**, (c) **0 illegal cross-relations**, (d) **Dual-orientation invertible check passes** when `InvertibleAt != None`, (e) **Rhythmic independence metric** (pairwise onset Jaccard overlap `< 0.65` in 5th species, guaranteeing non-lockstep voices!), (f) **Tonal answer head mutation check** on `5̂`-opening subjects (e.g. BWV 861 golden vector), and (g) **SPEAC non-monotonicity** (`A -> C` cadence present, `< 50%` consecutive identical bars).
- **L2 Formal Bounds (`src/verify_kernels`)**: Prove diatonic inversion arithmetic `(N + 1) - d`, onset-grid monotonicity (`onset_ticks + dur_ticks <= total_ticks`), and bounded branch-budget termination under dual-prelude `moon prove`.
