# Cell 08 Research Report: Live-Coding & Algorithmic Composition Systems -> BachBit Musicality v2

> **Mission:** Diagnose why BachBit's generated music currently sounds simple, repetitive, and mechanical, extract the exact higher-order compositional mechanisms that make TidalCycles, Strudel, SuperCollider, Opusmodus, Common Music/Nyquist, Extempore, and Sonic Pi tracks captivating and non-repeating, and specify the concrete MoonBit 1.0 RC1 combinator libraries for BachBit v2.

---

## Executive Diagnosis: Why Captivating Algorithmic Music Never Sounds Mechanical

Across all seven traditions surveyed (18 verified primary sources in `cell-08-sources.tsv`), captivating algorithmic music shares **five structural properties** that separate living, evolving works from static repeating loops:

1. **Orthogonal Period Interference (Polymetric & Coprime Evolution):** Pitch, rhythm, harmony, velocity, filter cutoff, stereo placement, and variation triggers run on *independent, coprime periods* (e.g., a 5-note melody ring against a 7-step articulation ring, a 3-cycle `chunk`, an 8-bar `whenmod`, and a slow 11-bar Perlin filter drift). Even a 4-line piece has a least-common-multiple macro-period of hundreds of bars and never repeats verbatim.
2. **Per-Event Parameter Patterning & Continuous Signals:** Every musical parameter (`lpf`, `hpf`, `resonance`, `pan`, `gain`, `fm`, `attack`, `release`, `room`, `delay`, `legato`) is itself a first-class pattern or continuous time signal (`sine`, `perlin`, `perlin2With`, `Pseg`, `cosr`) sampled at event onsets or interpolated across phrases — never a frozen scalar constant per track.
3. **True Higher-Order Pattern Transformations (`(Pat[A]) -> Pat[A]`):** Combinators take *arbitrary composed functions* (`every`, `whenmod`, `sometimesBy`, `jux`, `off`, `superimpose`, `chunk`, `inside`/`outside`, `plyWith`, `ur`) so micro-phrases, canons, stereo counter-melodies, ratchets, and bar-end fills emerge compositionally rather than from hand-typed note arrays.
4. **Constrained Stochastic & Stateful Processes:** Controlled memoryful randomness (`Pbrown` Brownian walks, `Pxrand` no-immediate-repeat, `heap` permutation-without-replacement, n-th order `markov` harmonic progressions, `accumulation` additive processes, `Pslide`/`window` motivic cells) creates directed tension, voice-led surprise, and organic drift instead of either rigid loops or unlistenable uniform white noise.
5. **Multi-Level Phrasing, Articulation & Dynamic Form:** Concert-grade systems decouple `(length, pitch, velocity, articulation)` (Opusmodus OMN), model continuous slurs vs. re-articulations (`PmonoArtic`), decouple harmonic rhythm from surface note density (`Pstep`), sculpt multi-minute tension arcs (`Pseg` / `Env` as streams), and orchestrate entrances/breakdowns procedurally (`ur`, `Pspawner`, Extempore temporal recursion).

**Smoking-Gun Finding in Current BachBit (`/home/charl/code/bachbit/`):**
BachBit already has a clean rational-time `Pat[A]` engine in `src/time/` (`Rat`, `Span`, `Hap[A]` with `whole : Span?`, `combine_with`), **yet `src/dsl/moon.pkg` does not even import `hoskinson/bachbit/time`!** Instead, `src/dsl/eval.mbt` eagerly flattens mini-notation into a static `Array[ParsedEvent]` with **zero per-event parameter map**, **`TrackParams` frozen as single track-wide `Double` scalars** (`eval.mbt:840-945`), and **`transform_every` hardcoded to a 3-string switch (`rev`, `fast2`, `slow2`)** (`eval.mbt:532-571`). Every note in a track therefore hits the exact same static filter cutoff, FM index, pan, and ADSR on a literal repeating loop.

---

## 1. TidalCycles & Strudel: Higher-Order Combinators, Continuous Signals & Meta-Form

Grounded in `Sound.Tidal.UI` (`tidal-ui.hs`), TidalCycles docs (`composition`, `time`, `conditions`), and Strudel docs (`signals`, `time-modifiers`, `conditional-modifiers`).

### 1.1 Why Tidal/Strudel Patterns Never Repeat Identically
A Tidal/Strudel `Pattern a` is a pure function `Arc -> [Event a]` over rational cycle time where `Event` carries `whole : Option<Arc>` (onset structure) and `part : Arc` (active slice). Structure and values are combined orthogonally (`#` / `|>` keeps left structure, `<|` keeps right structure, `<|>` intersects both). Because transformations operate on continuous rational cycle domains *before* querying, stacking 3–4 combinators creates rich non-repeating phrase architecture:

| Category | Combinator | Exact Semantics (from `tidal-ui.hs` & Strudel Docs) | Musical Effect |
|---|---|---|---|
| **Conditional / Form** | `every n f p` / `firstOf` / `lastOf` | Apply arbitrary `f : Pat -> Pat` every `n`-th cycle (`cycle % n == 0` or `n-1`) | Phrase-end turnarounds, bar-4/bar-8 fills, call-and-response |
| **Conditional / Form** | `whenmod a b f p` | `whenT (\t -> (t mod' a) >= b) f p` (`tidal-ui.hs:718-722`) | 8-bar tension builds (e.g. `whenmod 8 6 (fast 2)` energizes bars 7–8) |
| **Conditional / Form** | `when binPat f p` | Apply `f` only during cycles/spans where `binPat` is truthy (`"<0 0 1 1>/2"`) | Arbitrary boolean macro-form gating of FX/transposition |
| **Stochastic** | `sometimesBy prob f p` | Deterministic time-hashed Bernoulli gate per event (`often=0.75`, `sometimes=0.5`, `rarely=0.25`, `almostNever=0.1`; `someCyclesBy` gates whole cycles) | Human micro-variation, ghost notes, spontaneous ornaments |
| **Stochastic** | `degradeBy prob p` | Drops events probabilistically (`fadeOut dur` drives `degradeBy` with `envL`, `tidal-ui.hs:577`) | Organic textural thinning, pointillist breakdowns, generative fadeouts |
| **Stereo / Counterpoint** | `jux f p` / `juxBy w f p` | `stack [p # pan (0.5 - w/2), f p # pan (0.5 + w/2)]` (`tidal-ui.hs:2284-2355`) | Instant wide stereo counterpoint (`jux (rev . off (1/8) (+7))`) |
| **Stereo / Counterpoint** | `off dt f p` | `superimpose (f . rotR dt) p` (`tidal-ui.hs:2468-2472`) | Rhythmic canons, hockets, harmonized echoes (`off (1/8) (add 7)`) |
| **Stereo / Counterpoint** | `superimpose f p` / `layer fs` | `stack [p, f p]` (`tidal-ui.hs:740`); `layer` stacks a list of transforms | Instant octave/fifth doubling, harmonic counter-subjects, unison layering |
| **Stereo / Counterpoint** | `stut n gain dt` / `stutWith n dt f` | Overlays `n` delayed copies spaced by `dt`, each compounding gain or arbitrary `f` | Cascading rhythmic dub echoes that pitch-shift or darken on every tap |
| **Sub-Cycle Phasing** | `chunk n f p` / `chunkBack n f p` | Splits cycle into `n` equal arcs, applies `f` to arc `i = cycle mod n` (`tidal-ui.hs:1591-1600`) | Rotating spotlight across a phrase (e.g. `chunk 4 (add 7)` creates 4-bar evolving contour) |
| **Sub-Cycle Phasing** | `iter n p` / `iter' n p` | `slowcat [rotL (i/n) p | i <- 0..n-1]` (`tidal-ui.hs:537-558`) | Steve Reich-style rotational phasing; shifts downbeat anchor every bar |
| **Sub-Cycle Phasing** | `palindrome p` | `slowAppend p (rev p)` (`tidal-ui.hs:572`) | Arch-form A–A' melodic symmetry over 2 cycles |
| **Sub-Cycle Phasing** | `ply n p` / `plyWith n f p` | `squeezeJoin (fast n . pure <$> p)`; `plyWith` compounds `f` per sub-hit (`tidal-ui.hs:2126-2142`) | Expressive IDM/baroque ratchets, accelerating rolls, rising pitch trills |
| **Groove / Time-Scale** | `press p`, `swingBy x n p` | `press` shifts hits halfway into their slot (`[~ a]`); `swingBy x n = inside n (withinArc (0.5, 1) (rotR x))` (`tidal-ui.hs:1741-1747`) | Instant syncopation and adjustable musical swing/shuffle feel |
| **Groove / Time-Scale** | `inside n f p` / `outside n f p` | `inside n f = fast n . f . slow n`; `outside n f = slow n . f . fast n` (`tidal-ui.hs:1625-1660`) | Apply `rev`/`iter`/`euclid` to *half-bars* (`inside 2 rev`) or *multi-bar phrases* (`outside 4 rev`)! |
| **Slicing / Reordering** | `linger`, `zoom`, `ribbon`, `bite`, `scramble`, `shuffle` | `ribbon offset cycles` locks a deterministic slice of a random pattern into a repeatable motif; `bite` re-indexes `n` slices via a pattern | Turns chaotic stochastic streams into memorable recurring hooks and breakbeat chops |
| **Meta-Form** | `ur dur outerPat pats fx` | `slow dur $ unwrap $ adjust <$> ...` (`tidal-ui.hs:1891-1906`): mini-notation over named patterns AND named FX (`"a b:reverb [c,d]:faster"`) | Full ABA / verse-chorus-bridge / fugue episode-stretto macro-architecture |

### 1.2 Continuous Signals (`whole = None`) Piped into DSP Controls
In Strudel (`strudel-signals.md`) and Tidal (`tidal-ui.hs:194-215`), continuous signals (`sine`, `cosine`, `tri`, `saw`, `square`, `rand`, `irand`, `brandBy`, `perlin`, `time`) have `whole = None` and evaluate smoothly at any rational query time:
- **Structure-preserving modulation:** `note("c3 eb3 g3 bb3").lpf(perlin.slow(4).rangex(300, 4800)).pan(sine.slow(3).range(0.2, 0.8))` preserves the note pattern's onset `whole`s while sampling the continuous signal at every note (or at sub-beat resolution via `.segment(16)` for smooth continuous automation!).
- **Perceptual exponential mapping (`rangex`):** Filter cutoff and pitch intervals are logarithmic; mapping `[0, 1]` with `lo * (hi / lo)^x` (`rangex`) avoids spending 80% of a sweep in the bright upper octaves.
- **Seamless Cyclic 2D Perlin (`perlin2With`):** From `tidal-ui.hs:198-212`, traversing a circle in 2D Perlin noise — `perlin2With (cosine * r) (sine * r)` — produces organic, smooth random modulation that **loops seamlessly across cycle boundaries with zero jump discontinuities**.

---

## 2. SuperCollider Pattern Library: Stateful Streams, Envelopes & Dynamic Form

Grounded in SuperCollider Official Pattern Guide (`PG_02_Basic_Vocabulary`, `PG_03_What_Is_Pbind`, `PG_06b_Time_Based_Patterns`, `PmonoArtic`, `Pspawner`).

### 2.1 Compositional Power of Orthogonal Event Streams (`Pbind`, `Pchain`, `Pkey`)
SuperCollider separates *pattern templates* (immutable blueprints) from *streams* (stateful cursors). `Pbind` pulls independent value streams for `\degree`, `\scale`, `\mtranspose`, `\dur`, `\legato`, `\db`, `\cutoff`, `\pan` and composes layered transforms via `Pchain` (`<>`) and cross-key dependencies via `Pkey` (e.g., `\amp, Pkey(\degree).linlin(0, 14, 0.65, 0.92)` for natural high-note phrasing brilliance, or modal chord expansion via `Pbind(\mtranspose, Pkey(\mtranspose) + ...)` in `sc-pspawner.md:137-146`).

### 2.2 Constrained Stochastic Vocabulary (Beyond Uniform Random)
From `sc-pg02-vocab.md:56-145`, SuperCollider prevents both mechanical loops and chaotic random walks through shaped distributions and stateful list walks:
- **Deterministic & Bounded List Streams:** `Pseq` (full cycles), `Pser` (count-capped — creates asymmetric phrase lengths!), `Pslide(list, repeats, len, step)` (overlapping sliding motivic cells, e.g. `[0,1,2], [1,2,3], [2,3,4]`), `Pwalk(list, stepPat, dirPat)` (directed scale-step walks with turnarounds at register bounds), `Ppatlace` (interlacing independent melody streams into compound baroque lines!).
- **Memoryful & Weighted Stochastic Streams:** `Pxrand` (never repeats the same value twice in a row), `Pwrand(list, weights)` (weighted musical grammar), `Pshuf` (locks a shuffled permutation for `repeats` bars so a motif becomes recognizable!), `Pbrown` / `Pgbrown` (bounded additive/multiplicative Brownian walks — organic step-wise melodies and gradual cutoff drift), `Pgauss` (natural human micro-timing/velocity bell curves), `Pbeta` (tunable U-shaped or edge-biased distributions).

### 2.3 Time-Based Continuous Envelopes (`Pstep`, `Pseg`, `Env` as Stream)
From `sc-pg06b-time.md:41-110`, two patterns solve the two biggest structural flaws in loop engines:
- **`Pstep(levels, durs, repeats)` — Decoupled Harmonic Rhythm:** Holds each value for an exact beat duration independent of the melody's rhythm. A 16th-note arpeggio, a triplet counter-melody, and a syncopated bassline can all query one shared `Pstep` chord/root progression (`[Dm, Bb, Gm, A7]` over `[4, 4, 2, 2]` beats) and stay harmonically locked without duplicating chord logic!
- **`Pseg(levels, durs, curves, repeats)` — Multi-Minute Parametric Envelopes:** Interpolates across time using linear, exponential, sine, or arbitrary curvature (`Env` curves) across 16–128 bars. Feeding `Pseg` into filter cutoff, reverb send, note density, harmonic transposition, or velocity builds unmistakable long-form crescendos, climaxes, and decrescendos.

### 2.4 Articulated Monophony (`PmonoArtic`) & Dynamic Macro-Form (`Pspawner`)
- **`PmonoArtic` (`sc-pmonoartic.md:35-76`):** Maintains one persistent synth voice; when `~legato >= 1.0`, the next event updates frequency/filter continuously (slurred portamento via `Lag.kr(freq, freqlag)`), whereas `~legato < 1.0` releases the envelope before the next onset for crisp staccato re-articulation. Mixing `Pwrand([0.5, 1.05], [0.25, 0.75])` immediately transforms robotic synth lines into expressive phrasing.
- **`Pspawner` (`sc-pspawner.md:49-198`):** Coroutine-driven form controller supporting `sp.par(pat)` (launch parallel layer), `sp.seq(pat)` (run phrase to completion), `sp.wait(beats)`, `sp.suspend(stream)` (gracefully exit one layer), and `sp.suspendAll`. Composers build overlapping canons (`10.do { sp.par(phrase); sp.wait(0.4) }`), staggered entrances, harmonic-series builds (`dur: 1/i`), and staggered wind-downs programmatically.

---

## 3. Opusmodus (OMN), Common Music / Nyquist Xmusic, Extempore & Sonic Pi

### 3.1 Opusmodus & OMN (`opusmodus-algo.md`, `opusmodus-omn-doc.md`)
Opusmodus bridges algorithmic generation and concert-score expressiveness through **OMN (Opusmodus Notation)** — a unified four-parameter event algebra `(length, pitch, velocity, articulation)` (`omn-language-r2:40-62,179-195`):
- **Independent Parametric Decomposition (`disassemble-omn` / `make-omn`):** A phrase can be split into `:length`, `:pitch`, `:velocity`, and `:articulation` lists, transformed independently (e.g., invert/transpose pitch while preserving rhythmic contour, apply dynamic hairpins `pp < f > mp` across a phrase, or map articulations onto specific note lengths via `length-map`), and recombined cleanly.
- **12-Level Dynamic Scale + Continuous Hairpins (`ppppp`..`fffff`, `cresc`, `dim`) & Expressive Articulations (`leg`, `stacc`, `marc`, `ten`, `pizz`, `trem`, `mordent`, `trill`, `appoggiatura`):** Expressive phrasing and Baroque/modern ornaments are first-class score elements rather than afterthoughts.
- **Concert Compositional Operators (`opusmodus-algo.md:90-118`):** Continuous contour vectors mapped onto harmonic scales/fields (`vector-to-pitch`, tendency masks), Xenakis-style number-theoretic sieves, L-system recursive expansions, Tonnetz voice-leading, pitch-class set transformations, and constraint-guided counterpoint.

### 3.2 Common Music / Nyquist Xmusic (`nyquist-xmusic.md`)
Roger Dannenberg's Xmusic port of Rick Taube's Common Music pattern hierarchy (`part15.html:214-546`) codifies six uniquely musical stateful generators absent from pure cycle engines:
- **`heap` (`:max 1`):** Permutes a pitch/rhythm set randomly *without replacement* (every element sounds before any repeats), with `:max 1` guaranteeing the first element of period `k+1` never duplicates the last element of period `k`.
- **`accumulation`:** Generates expanding prefixes `(A, A B, A B C, ...)` — the exact engine of Steve Reich / Philip Glass additive minimalism.
- **`window(pat, len_pat, skip_pat)`:** Sliding motivic window whose width and step size are *themselves patterns*, turning a single 8-note scale or row into evolving melodic cells.
- **`copier(pat, repeat, merge)`:** Repeats (or skips, if negative!) whole sub-periods according to a meta-pattern.
- **`markov(rules, past)`:** Arbitrary `n`-th order weighted Markov chains over symbols *or nested sub-patterns* (allowing macro-phrases to transition probabilistically!).
- **Functional Score Transforms (`score-gen`, `score-apply-envelope`, `score-stretch`):** Post-generation score passes applying dynamic/tempo rubato envelopes, thinning, and registral shaping over complete phrases.

### 3.3 Extempore (`extempore-time.md`, `extempore-note-level-music.md`, `extempore-pattern-language.md`)
- **Temporal Recursion (`callback`):** A function schedules its next invocation at `(+ time dur)` while passing updated musical state (chord degree, phrase counter, intensity, rhythmic cell), allowing live-redefined generative grammars with zero clock drift.
- **Markov Roman-Numeral Harmonic Progression (`note-level-music.md:640-730`):** A 7-state functional-harmony Markov table (`i -> {iv, v, iii, vi}`, `ii -> {v, vii}`, `iii -> {vi}`, `iv -> {v, ii, vii, i}`, `v -> {i, vi}`, `vi -> {ii}`, `vii -> {v, i}`) paired with `pc:diatonic` and bounded chord-voicing (`pc:make-chord 48 77 5 ...`), variable harmonic durations (I and IV twice as long), and probabilistic mordent ornaments produces endlessly fresh tonal progressions.
- **Beat-Rational LFO Macros (`cosr` / `sinr` / `trir` / `rampr`, `pattern-language.md:819-851`):** `(+ center (* amp (cos (* TWOPI beat rate))))` provides effortless zero-boilerplate continuous modulation of velocity, filter cutoff, and stereo pan locked to rational beat phase.

### 3.4 Sonic Pi (`sonic-pi-rings.md`, `sonic-pi-live-loops.md`)
- **Immutable Circular `ring` + Independent `.tick(key)` / `.look(key)` Cursors:** Any list, scale, chord, or Euclidean `spread(k, n)` becomes an infinite circular ring (`ring(60, 63, 67, 70, 72)`) with chainable pure transforms (`.reflect`, `.mirror`, `.shuffle`, `.drop`, `.take`, `.knit`). Running independent `.tick(:mel)`, `.tick(:vel)`, `.tick(:cut)` cursors across rings of coprime lengths (`5`, `7`, `4`) inside synchronized `live_loop`s (`cue`/`sync`, deterministic `use_random_seed`) yields rich polymetric phrasing with 3 lines of code.

---

## 4. Surgical Audit of Current BachBit (`/home/charl/code/bachbit/`)

Auditing `src/time/pkg.generated.mbti`, `src/dsl/moon.pkg`, `src/dsl/pkg.generated.mbti`, `src/dsl/eval.mbt`, `src/engine/engine.mbt`, and `examples/bachbit-prelude.wzr` reveals **8 concrete architectural gaps** directly causing the mechanical, repetitive sound:

| # | Gap in Current BachBit | Exact Evidence in `/home/charl/code/bachbit/` | Musical Symptom |
|---|---|---|---|
| **B1** | **`src/dsl` bypasses `src/time::Pat[A]` completely** | `src/dsl/moon.pkg` imports neither `time` nor `harmony`; `eval.mbt` flattens strings eagerly to `Array[ParsedEvent]` | All rational-time composition (`SlowCat`, `Stack`, `Degrade`, `Early`/`Late`, `combine_with`) is inaccessible from `.wzr` songs! |
| **B2** | **Scalar-only `TrackParams` (zero per-event or continuous control modulation)** | `src/dsl/pkg.generated.mbti:270-278,342-370`, `eval.mbt:840-945`, `engine.mbt:185-271` | Every note in a track gets one frozen `lpf`, `pan`, `gain`, `fm`, `attack`, `release`, `room`, `delay`; zero filter sweeps, zero stereo movement, zero dynamic phrasing |
| **B3** | **Hardcoded 3-op `every` & missing higher-order combinators** | `eval.mbt:532-571` (`op == "rev" | "fast2" | "slow2"` only); `time/pkg.generated.mbti:64-106` | Missing `whenmod`, `sometimesBy`, `jux`/`juxBy`, `off`, `superimpose`, `chunk`, `iter`, `palindrome`, `ply`, `stut`, `press`, `swingBy`, `inside`/`outside`, `ur`, `ribbon`, `bite`, `scramble`/`shuffle` |
| **B4** | **Zero continuous signals despite `Hap.whole : Span?` existing** | `src/time/pkg.generated.mbti:46,64-106` (`Hap::is_discrete` exists, 0 continuous constructors!) | No `sine`, `cosine`, `tri`, `saw`, `rand`, `perlin`, `perlin2_loop`, `range`, `rangex`, `segment`, or `cosr` beat-LFOs |
| **B5** | **Zero stateful/stochastic compositional streams** | Absent from `src/time`, `src/dsl`, `src/score` | No `Pbrown`, `Pxrand`, `Pwrand`, `Pshuf`, `Pslide`/`window`, `heap`, `accumulation`, `markov` harmonic/melodic chains, or deterministic seeded variation |
| **B6** | **Zero multi-bar continuous form envelopes or dynamic spawners** | Only static `.during(start, end)` (`eval.mbt:945`) and scalar `intensity` (`eval.mbt:960`) | No `Pseg` tension/cutoff/dynamic curves across 16–64 bars, no `Pstep` decoupled harmonic rhythm, no `ur` meta-patterns or `Pspawner` form choreography |
| **B7** | **No expressive articulation, slur/legato, or dynamic hairpin layer** | `ParsedEvent` lacks `velocity`, `legato`, `articulation`, `ornament`; `engine.mbt:247` only adds tiny fixed downbeat accent | Notes sound machine-gun identical; no `PmonoArtic` slurs/portamento, no OMN `stacc`/`leg`/`marc`/`ghost`/`mordent`/`trill` or `cresc`/`dim` hairpins |
| **B8** | **Example songs are 100% static looped note lists** | `examples/bachbit-prelude.wzr:16-35` | Every bar repeats verbatim inside `.during(a, b)` with fixed parameters, zero fills, zero stereo counterpoint, zero dynamic swells |

---

## 5. MoonBit 1.0 RC1 Blueprint: Top 3 Combinator Libraries for BachBit v2

To make BachBit v2 generate genuinely captivating, non-repeating, concert-grade and club-grade algorithmic music while remaining 100% deterministic, fuel-bounded, and multi-target (`native` + `js` + `wasm`), we architect **three layered, zero-external-dep MoonBit 1.0 RC1 packages** wired directly into `src/dsl` and `src/engine`:

### Library 1: `hoskinson/bachbit/pat_ops` — Higher-Order Tidal/Strudel Combinators & Continuous Signals
Builds directly on `hoskinson/bachbit/time` (`Rat`, `Span`, `Hap[A]`, `Pat[A]`, `combine_with`) and promotes `Pat[ControlMap]` as the universal IR emitted by `src/dsl`:

```moonbit
///|
/// Per-event expressive & DSP parameter map (replaces static TrackParams-only rendering).
#derive(Debug, Eq)
pub(all) struct ControlMap {
  note : Double?
  sound : String?
  velocity : Double?
  gain : Double?
  pan : Double?
  lpf : Double?
  hpf : Double?
  resonance : Double?
  fm : Double?
  fmh : Double?
  legato : Double?        // >= 1.0 slurs (PmonoArtic), < 1.0 re-articulates
  room : Double?
  delay : Double?
  delayfb : Double?
  orbit : Int32?
  cut : Int32?
  articulation : Articulation?
}

///|
/// Continuous signals (Hap.whole = None) evaluated at exact rational cycle time.
pub fn sig_sine() -> @time.Pat[Double]
pub fn sig_cosine() -> @time.Pat[Double]
pub fn sig_tri() -> @time.Pat[Double]
pub fn sig_saw() -> @time.Pat[Double]
pub fn sig_rand(seed~ : UInt64) -> @time.Pat[Double]
pub fn sig_perlin(seed~ : UInt64) -> @time.Pat[Double]
/// Seamless cyclic 2D circular Perlin noise (zero boundary jump across loops).
pub fn sig_perlin2_loop(radius~ : Double, seed~ : UInt64) -> @time.Pat[Double]
pub fn range(sig : @time.Pat[Double], lo : Double, hi : Double) -> @time.Pat[Double]
/// Exponential perceptual mapping for filter cutoff Hz / FM ratios: lo * (hi/lo)^x.
pub fn rangex(sig : @time.Pat[Double], lo : Double, hi : Double) -> @time.Pat[Double]
pub fn[A] segment(n : @time.Rat, pat : @time.Pat[A]) -> @time.Pat[A]

///|
/// Essential Higher-Order Combinators (arbitrary closures `(Pat[A]) -> Pat[A]`).
pub fn[A] whenmod(a : Int32, b : Int32, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] sometimes_by(prob : Double, seed~ : UInt64, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] some_cycles_by(prob : Double, seed~ : UInt64, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] superimpose(f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] off(dt : @time.Rat, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn jux_by(width : Double, f : (@time.Pat[ControlMap]) -> @time.Pat[ControlMap], p : @time.Pat[ControlMap]) -> @time.Pat[ControlMap]
pub fn[A] chunk(n : Int32, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] iter(n : Int32, p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] palindrome(p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] ply_with(n : Int32, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn stut_with(n : Int32, dt : @time.Rat, f : (@time.Pat[ControlMap]) -> @time.Pat[ControlMap], p : @time.Pat[ControlMap]) -> @time.Pat[ControlMap]
pub fn[A] inside(n : @time.Rat, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] outside(n : @time.Rat, f : (@time.Pat[A]) -> @time.Pat[A], p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] swing_by(amount : @time.Rat, subdiv : @time.Rat, p : @time.Pat[A]) -> @time.Pat[A]
pub fn[A] ribbon(offset : @time.Rat, cycles : @time.Rat, p : @time.Pat[A]) -> @time.Pat[A]
/// Meta-pattern macro-form engine (`ur 16 "intro [main,arp]:swell break:rev" pats fx`).
pub fn[A] ur(dur : @time.Rat, form : @time.Pat[String], pats : Map[String, @time.Pat[A]], fx : Map[String, (@time.Pat[A]) -> @time.Pat[A]]) -> @time.Pat[A]
```
- **Control Piping Law:** Every `.lpf(x)`, `.pan(x)`, `.gain(x)`, `.fm(x)` in the DSL accepts *either* a scalar literal `Num` *or* any `Pat[Double]` expression and merges via `@time.combine_with(KeepLeft, base, ctrl, merge_control)`.

### Library 2: `hoskinson/bachbit/stream` — SuperCollider / Common Music / Extempore Stateful Streams & Dynamic Form
Provides deterministic seeded pull-streams (`Stream[A]`) that compile cleanly down to `Pat[ControlMap]` over any target cycle range `[0, bars)`:

```moonbit
///|
#derive(Debug, Eq)
pub(all) enum EnvCurve {
  Linear
  Exp
  Sine
  Welch
  Step
  Power(Double)
}

///|
/// Stateful deterministic value stream (`next(beat) -> A?`).
pub struct Stream[A] {
  priv step_fn : (Double) -> A?
}

///|
/// Core SC + Common Music + Extempore value & stochastic generators.
pub fn[A] p_seq(items : Array[A], repeats? : Int32 = -1) -> Stream[A]
pub fn[A] p_ser(items : Array[A], count : Int32) -> Stream[A]
pub fn[A] p_xrand(items : Array[A], seed~ : UInt64) -> Stream[A]
pub fn[A] p_wrand(items : Array[(A, Double)], seed~ : UInt64) -> Stream[A]
/// Non-repeating permutation bag; `no_seam_repeat=true` prevents cross-period duplicates.
pub fn[A] p_heap(items : Array[A], seed~ : UInt64, no_seam_repeat? : Bool = true) -> Stream[A]
/// Bounded Brownian walk for organic melodic & timbral drift.
pub fn p_brown(lo : Double, hi : Double, max_step : Double, seed~ : UInt64) -> Stream[Double]
pub fn p_gauss(mean : Double, stddev : Double, seed~ : UInt64) -> Stream[Double]
/// Motivic overlapping sliding window & Reich/Glass additive accumulation.
pub fn[A] p_slide(items : Array[A], win_len : Int32, step : Int32) -> Stream[A]
pub fn[A] p_accumulation(items : Array[A]) -> Stream[A]
/// Weighted n-th order Markov chain (Roman-numeral harmony & melodic grammar).
pub fn[A : Eq + Hash] p_markov(rules : Map[Array[A], Array[(A, Double)]], init : Array[A], seed~ : UInt64) -> Stream[A]
/// Time-locked harmonic rhythm (`Pstep`) & multi-minute continuous curves (`Pseg`).
pub fn[A] p_step(levels : Array[A], durs_beats : Array[Double]) -> Stream[A]
pub fn p_seg(levels : Array[Double], durs_beats : Array[Double], curves : Array[EnvCurve]) -> Stream[Double]
/// Dynamic macro-form composer (`Pspawner` / temporal recursion lowered to deterministic event timeline).
pub struct Spawner { ... }
pub fn Spawner::par(self : Spawner, pat : @time.Pat[ControlMap], start_bar~ : Double, end_bar~ : Double) -> Unit
pub fn Spawner::seq(self : Spawner, pat : @time.Pat[ControlMap], dur_bars~ : Double) -> Unit
pub fn Spawner::wait(self : Spawner, bars : Double) -> Unit
/// Monophonic articulation pass: emits portamento glide hints where `legato >= 1.0`, re-triggers where `< 1.0`.
pub fn p_mono_artic(pat : @time.Pat[ControlMap], glide_sec? : Double = 0.045) -> @time.Pat[ControlMap]
```

### Library 3: `hoskinson/bachbit/phrase` — Opusmodus OMN Parametric Phrasing, Polymetric Rings & Ornaments
Decouples musical expression from note timing so melodies breathe like human performances:

```moonbit
///|
#derive(Debug, Eq)
pub(all) enum Articulation {
  Normal
  Legato
  Staccato
  Tenuto
  Marcato
  Ghost
  Mordent
  Trill(semitones~ : Int32)
  Grace(semitones~ : Int32)
}

///|
#derive(Debug, Eq)
pub(all) struct OmnPhrase {
  lengths : Array[@time.Rat]
  pitches : Array[Int32?]
  velocities : Array[Double]
  articulations : Array[Articulation]
}

///|
/// Parametric OMN decomposition, hairpin dynamics, contour projection & ornament realization.
pub fn OmnPhrase::apply_hairpin(self : OmnPhrase, start_vel : Double, peak_vel : Double, end_vel : Double, peak_pos? : Double = 0.65) -> OmnPhrase
pub fn OmnPhrase::apply_length_articulation(self : OmnPhrase, short_thresh : @time.Rat, short_art : Articulation, long_art : Articulation) -> OmnPhrase
pub fn vector_to_scale_pitches(vec : Array[Double], scale_midi : Array[Int32]) -> Array[Int32]
pub fn expand_ornaments(pat : @time.Pat[ControlMap], seed~ : UInt64) -> @time.Pat[ControlMap]

///|
/// Sonic Pi-style immutable circular Ring[A] with independent named polymetric tick cursors.
pub struct Ring[A] { priv items : FixedArray[A] }
pub fn[A] Ring::of(items : Array[A]) -> Ring[A]
pub fn[A] Ring::at(self : Ring[A], idx : Int32) -> A
pub fn[A] Ring::reflect(self : Ring[A]) -> Ring[A]
pub fn[A] Ring::mirror(self : Ring[A]) -> Ring[A]
pub fn[A] Ring::knit(pairs : Array[(A, Int32)]) -> Ring[A]
pub fn ring_spread(pulses : Int32, steps : Int32, rot? : Int32 = 0) -> Ring[Bool]
```

### 5.1 Before vs. After in BachBit v2 DSL (12 Lines -> Non-Repeating 32-Bar Evolution)
- **Current BachBit v1 (`bachbit-prelude.wzr`):** Static hand-typed 8-bar note string, fixed `.lpf(340)`, fixed `.pan(0.36)`, fixed `.gain(0.84)`, abrupt `.during(0, 15)`.
- **BachBit v2 (with `pat_ops` + `stream` + `phrase`):**
```wzr
// Continuous evolving harmonic rhythm + stereo counterpoint + multi-bar tension arc
harmony: pstep("Dm7 Bbmaj7 Gm7 A7 Dm7 C Bbmaj7 A7", "4 4 4 4 4 4 2 2")
lute: note("0 2 4 7 9 7 4 2").scale(harmony)
  .chunk(4, x => x.add(2))
  .off(1/8, x => x.add(7).gain(0.55).pan(0.72))
  .every(4, x => x.ply(2).degradeBy(0.35))
  .whenmod(8, 6, x => x.iter(4))
  .lpf(perlin2(0.8).slow(7).rangex(520, 5600))
  .velocity(pseg("0.45 0.88 0.62 0.95 0.50", "8 8 4 8 4", "sine"))
  .swing(1/16, 4)
  .s("pluck").room(0.42).orbit(1)
solo: pmonoArtic(pbrown(0, 12, 2).scale(harmony).struct("x ~ x x ~ x*2 ~ x"))
  .legato(pwrand("0.55 1.05", "0.3 0.7"))
  .juxBy(0.6, x => x.off(1/4, y => y.add(-5).gain(0.5)))
  .lpf(sine.slow(5).rangex(700, 4400)).s("tzfm").orbit(3)
```
Every bar breathes: the 4-bar `chunk`, 8-bar `whenmod` `iter`, 7-bar circular Perlin filter sweep, 5-bar sine FM resonance, 32-bar `pseg` dynamic arc, Brownian `pmonoArtic` slurs, and stereo `juxBy` canon produce an LCM period exceeding **1,120 bars** with zero mechanical repetition.
