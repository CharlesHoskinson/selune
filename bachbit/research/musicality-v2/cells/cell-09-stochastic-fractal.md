# Cell 09 Research Report: Mathematical, Fractal & Stochastic Composition for Musicality in BachBit v2

## 1. Diagnosis: Why BachBit v1 Sounds Simple, Repetitive, and Mechanical

Inspecting BachBit's existing examples (`examples/velvet-fractals.wzr`, `examples/bachbit-prelude.wzr`) and harmony engine (`src/harmony/generative.mbt`, `src/harmony/tonnetz.mbt`, `src/time/pkg.generated.mbti`) reveals four structural causes behind the mechanical feel:

1. **Verbatim 4-Bar Loop Fatigue:** Tracks such as `velvet-fractals.wzr:20,23,26,27` repeat literal 4-bar note/chord strings (`<Dm7 Bbmaj7 Gm7 A7>`) identically across 16 bars with zero thematic variation, embellishment, or cadential evolution.
2. **Flat Grid & Dead Micro-Dynamics:** Onsets land strictly on quantized 8th/16th subdivisions with constant velocity and timbre; even Euclidean patterns (`bd(3,8)`, `hh(11,16)`) are strictly single-modulus periodic loops with identical accentuation every cycle.
3. **1st-Order Memory Ceiling:** `src/harmony/generative.mbt:393` implements exact 1st-order constrained Markov DP (`generate_constrained`), which guarantees local constraint satisfaction but cannot remember 3–8 note motifs, rhythmic phrasing, or thematic callbacks — and is not wired to melodic, rhythmic, or formal structure.
4. **Unused Geometric Harmony Power:** `src/harmony/tonnetz.mbt` (P/L/R/N/S/H) and `src/harmony/generative.mbt` (Chew's Spiral Array `score_spiral_tension`) exist as standalone utilities rather than driving phrase-level tension arches and voice-led harmonic narratives.

### The Mathematical Ridge of Musicality (Predictability vs. Surprise)
Listeners perceive music as compelling when local expectations are rewarded while medium- and long-range trajectories remain non-repeating:
- **White noise ($S(f) \propto 1/f^0$):** Zero temporal correlation — sounds like chaotic random bleeps.
- **Literal loops / periodic grids:** Infinite local autocorrelation — sounds mechanical and lifeless after 2–4 bars.
- **Brownian walk ($S(f) \propto 1/f^2$):** Over-correlated random walk — drifts aimlessly out of register without returning to a tonal home.
- **The Musical Ridge ($1/f^1$ fractal scaling + hierarchical L-systems + variable-order Factor Oracle + harmonic/sieve constraints):** Balances **scale-free correlation** across beats, bars, and sections with **tonal/metrical gravity** and **motif memory**.

---

## 2. Pillar 1: Voss & Clarke (1975/1978) `1/f` Pink Noise & Scale-Constrained Fractal Generation

### 2.1 Empirical & Spectral Foundations
- **Voss & Clarke (1975 *Nature*; 1978 *JASA*)** analyzed audio power (loudness) and instantaneous pitch fluctuations across Bach's Brandenburg Concertos, Mozart, Beethoven, Scott Joplin rags, jazz, and rock, finding power spectral density $S(f) \propto 1/f^\alpha$ with $\alpha \approx 1.0$ (pink noise: equal energy per octave, $-3.01\text{ dB/octave}$ roll-off; `14-wiki-pink-noise-voss-clarke.md`, `03-jos-ccrma-1f-noise.md`).
- **Why $1/f$ feels human across timescales:** Unlike white noise (where Allan variance drops as $\sigma^2(\tau) \propto \tau^{-1}$), $1/f$ noise has **scale-invariant Allan variance** ($\sigma^2(\tau) \approx \text{const}$ across window $\tau$; `14-wiki-pink-noise-voss-clarke.md:349`). Moreover, Gilden et al. (1995) demonstrated that **human timing/rhythm interval production itself exhibits $1/f$ scaling** (`14-wiki-pink-noise-voss-clarke.md:364`), explaining why white-noise "jitter" sounds sloppy while $1/f$ agogic micro-timing and dynamic swells sound like a breathing performer.

### 2.2 Voss-McCartney Algorithm vs. Filtering (Deterministic & Bounded-Step)
- **Original Voss algorithm** (`01-whittle-voss-mccartney-pink-noise.md:549-608`, Gardner 1978) sums $K$ uniform white generators updated on powers of two via `diff = last_key ^ key`. Flaw: when `key` crosses $2^{K-1}$, all $K$ dice re-roll simultaneously, causing artificial melodic/dynamic cliffs.
- **James McCartney's 1999 tree optimization (Voss-McCartney)** (`01-whittle-voss-mccartney-pink-noise.md:661-815`) staggers updates into a binary tree so **at most ONE octave row updates per step**, selected in $O(1)$ via the **count-trailing-zeros (`ctz`)** of an incrementing step counter `step += 1` (plus 1 per-step white term to eliminate Nyquist `sin(x)/x` nulls). Maintaining a `running_sum` yields:
  - **$O(1)$ time per note/frame** (subtract old row value, draw one `SplitMix64` value, add new row value),
  - **Strictly bounded step-to-step excursion** (prevents sudden unmusical leaps),
  - **Generalized fractional exponent $\alpha \in [0, 2]$:** weighting row $k \in \{0,\dots,K-1\}$ by $w_k = 2^{k(\alpha - 1)/2}$ smoothly morphs a single `alpha` knob from jittery/energetic ($\alpha \approx 0.6$) to classical balance ($\alpha \approx 1.0$) to contemplative ambient drift ($\alpha \approx 1.5$).
- For continuous audio-rate pink control modulation (e.g., analog filter drift, bow pressure), Julius O. Smith's 3rd-order CCRMA IIR pinking filter (`03-jos-ccrma-1f-noise.md`: `B = [0.049922035, -0.095993537, 0.050612699, -0.004408786]`, `A = [1, -2.494956002, 2.017265875, -0.522189400]`) gives perceptually exact $-3\text{ dB/oct}$ roll-off in 6 multiplies/sample.

### 2.3 Making `1/f` Truly Musical: Three Mandatory Constraints
Raw $1/f$ mapped to chromatic pitches still sounds aimless. Pair Voss-McCartney with:
1. **Metric-Weighted Chord-Tone Gravity:** Map normalized pink output $p_t \in [-1, 1]$ onto a continuous scale-degree contour $d_t = d_{\text{center}}(t) + R \cdot p_t$ (where $d_{\text{center}}(t)$ follows a phrase arch!). On metrically strong beats (downbeat/beat 3), snap $d_t$ to the nearest tone in the **active chord** (from `src/harmony`); on weak subdivisions, snap to the active scale/sieve (passing & neighbor tones), and reflect softly at vocal/instrument register bounds.
2. **Contour-Coupled Rhythm & Rest Breathing:** Use a second slow Voss-McCartney stream ($\alpha = 1.2$) to modulate note density and rest probability, automatically creating breathing phrase gaps instead of relentless wall-to-wall 16th notes.
3. **Multi-Stream $1/f$ Humanization:** Drive velocity ($\pm 14\%$), micro-timing rubato ($\pm 6\text{--}16\text{ ms}$ with zero cumulative drift around the beat grid), and filter brightness/articulation from independent seeded `SplitMix64` Voss-McCartney lanes.

---

## 3. Pillar 2: L-Systems & Self-Similar Melodic Trees (Prusinkiewicz 1986 & Euterpea/HSoM)

### 3.1 Core Formalisms from Primary Literature
- **Prusinkiewicz (ICMC 1986, "Score Generation with L-Systems")** (`11-prusinkiewicz-1986-lsystem-music.pdf`): Parallel rewriting $G = \langle V, \omega, P \rangle$ achieves **database amplification** — rich, globally legible musical structure from tiny production tables. Prusinkiewicz maps D0L turtle curves (e.g., Hilbert curve `X -> -YF+XFX+FY-`, `Y -> +XF-YFY-FX+`) onto pitch ($y$-coordinate via a scale lookup table) and duration (segment length), noting that **bracketed L-systems (`[...]`) naturally generate polyphonic branches/counterpoint** (`11-prusinkiewicz:p.4`).
- **Euterpea / *Haskell School of Music* (`LSystems.lhs` & `SelfSimilar.lhs`)** (`16-hsom-lsystems.lhs.txt`, `17-hsom-selfsimilar.lhs.txt`):
  - **Operator-Rewriting Stochastic L-Systems (`LSystems.lhs:28-139`):** Rather than rewriting literal pitches, Hudak & Quick rewrite an algebra of musical transformations (`LSys a = N a | LSys a :+ LSys a | LSys a :. LSys a | Id`) using stochastic weighted productions (`Sto [(Rule a, Prob)]` validated to sum to $1.0 \pm \varepsilon$) interpreted via `IR a b = [(a, Music b -> Music b)]` (`transpose`, `retro`, `invert`, `diminish`).
  - **Recursive Self-Similar Motif Trees (`SelfSimilar.lhs:6-77`):** A seed motif `pat : [(Dur, AbsPitch)]` expands recursively via `addMult (d0, p0) (d1, p1) = (d0 * d1, p0 + p1)` into an infinite tree `Cluster SNote [Cluster]`; taking `fringe n` produces fractal melodic ornamentation while `fringe' n` renders every depth simultaneously as a **self-similar polyphonic mensuration canon** (`tm0 :=: transpose 12 (retro tm0)`).

### 3.2 Solving the Classic Musical L-System Failure Modes
Naive turtle L-systems drift off the barline and produce arbitrary chromatic jumps. BachBit v2 fixes both via **Duration-Conserving Parametric Stochastic L-Systems**:
1. **Exact Rational Duration Conservation (Metrical Closure):** Every symbol carries `(dur: Rat, deg: Int, vel: Double, depth: Int)`. Every subdivision rule `Motif(d, g, v) -> [A(d * r, g + dg1, v * w1), B(d * (1 - r), g + dg2, v * w2)]` satisfies $\sum r_i = 1$ in exact `@time.Rat` arithmetic! Thus 3–5 recursive generations fit **exact bar boundaries** (e.g., 4, 8, or 16 bars) with zero drift.
2. **Scale-Degree + Harmonic-Context Interpretation:** Rewrite *relative scale-degree intervals* (`+1`, `-2`, `+4`, `0`) rather than semitones, resolving each leaf against the chord active at its exact rational onset `t`.
3. **Cadential Phrase-End Guards:** Parametric predicates (`when is_phrase_end && depth == 0`) force terminal leaves onto tonic/fifth or chord-tone resolutions with longer durations (half/whole notes), creating natural antecedent–consequent phrasing.
4. **Bracketed Counterpoint (`Branch`):** `[...]` spawns a secondary voice (e.g., rhythmic augmentation $\times 2$, inversion, or lower-third accompaniment) anchored at the parent onset.

---

## 4. Pillar 3: Factor Oracle (OMax/Somax2/VMO), Xenakis Sieves & Constrained Tonnetz Walks

### 4.1 Variable-Order Markov & Factor Oracle (Assayag & Dubnov 2004; Wang & Dubnov VMO; IRCAM Somax2)
- **Why 1st-Order Markov Fails:** A 1st-order transition matrix $P(x_t \mid x_{t-1})$ forgets motivic identity after a single note, producing "aimless diatonic soup." High-order $k$-gram tables explode exponentially ($|V|^k$) and collapse into verbatim copying on short corpora.
- **Factor Oracle (Allauzen, Crochemore & Raffinot 1999; Assayag & Dubnov 2004)** (`04-wiki-factor-oracle.md`, `23-wangsix-vmo-oracle.py.txt:421-474`):
  - Constructs a compact DAG over a musical sequence $s_1 \dots s_N$ **online in $O(N)$ time and space**, storing:
    - Forward transitions `trn[i]` (including linear continuation `i -> i + 1`),
    - Suffix links `sfx[i]` pointing to the earliest state sharing the longest repeated suffix with $i$,
    - Reverse suffix links `rsfx[k]` (all states sharing suffix context with $k$),
    - Exact **Longest Repeated Suffix length `lrs[i]`**.
  - **Musical Recombination (`24-wangsix-vmo-generate.py.txt:25-72`, `19-somax2-memory-spaces.py.txt`, `20-somax2-taboo-mask.py.txt`):**
    1. **Continuity vs. Surprise (`p_cont`):** Follow linear continuation `i -> i + 1` with probability $p_{\text{cont}} \in [0.6, 0.88]$ (preserving idioms and multi-bar phrasing); otherwise jump via `sfx[i]` / `rsfx[i]` (and latent equivalence classes) to a state $j$ with **`lrs[j] >= min_lrs`** (guaranteeing smooth motivic continuation!).
    2. **Metrical Beat-Phase Pruning (`vmo/generate.py:37`):** Restrict jumps to candidates matching the current bar subdivision (`j % steps_per_bar == i % steps_per_bar`) so recombination NEVER breaks groove or syncopation phase.
    3. **Somax2 Anti-Looping `TabooMask` (`20-somax2-taboo-mask.py.txt`):** Maintain a sliding taboo window marking the last $W$ visited state indices forbidden for jumps, preventing the classic Factor Oracle failure mode of getting stuck in a 2-bar loop!
    4. **Somax2 Harmonic Influence Scoring (`19-somax2-memory-spaces.py.txt`):** Weight jump targets by chord/chroma compatibility with the active harmonic progression, allowing a single 8-bar seed motif or Bach invention phrase to unfold organically into an endless, harmonically coherent improvisation!

### 4.2 Iannis Xenakis's Sieve Theory & Stochastic Clouds
- **Xenakis Sieve Algebra** (`08-music21-xenakis-sieve.py.txt`, `13-wiki-iannis-xenakis.md`):
  - Elementary residue class $M@I = \{ n \in \mathbb{Z} \mid n \equiv I \pmod M \}$ combined via full Boolean algebra: **Union (`|`), Intersection (`&`), Complement (`!`), and Symmetric Difference (`^`)**, with exact structural period $P = \operatorname{lcm}(M_1, \dots, M_k)$.
  - **Dual Power (Pitch AND Rhythm in One Algebra):**
    - *Pitch Sieves:* Generate both classical modes (e.g., Messiaen Mode 3, octatonic `3@0|3@1`) and **non-octaving transpositional scales** (Xenakis's *Nomos Alpha*, `13@3|13@6|13@9` from `08-music21-xenakis-sieve.py.txt:46`) that dissolve predictable octave repetition and shine on BachBit's 19-EDO / 31-EDO / Bohlen-Pierce tunings!
    - *Rhythm Sieves:* Generalize Euclidean rhythms `(k, n)` to **long-period polymetric onset & accent grids** — e.g. `(3@0 & !4@0) | 7@2` has period $\operatorname{lcm}(3,4,7) = 84$ steps, creating shifting, hypnotic grooves that take 5+ bars to cycle instead of 1 bar!
- **Xenakis Stochastic Clouds (*Achorripsis*, *Pithoprakta*)** (`13-wiki-iannis-xenakis.md`, `18-hsom-randommusic.lhs.txt:41-83`):
  - **Poisson Point Process** inter-onset intervals $\Delta t = -\ln(1 - u) / \lambda(t)$ where density $\lambda(t)$ swells and recedes across a phrase;
  - **Cauchy / Gaussian pitch dispersion** around a moving modal center (tight $\sigma$ for shimmering consonance, wide $\sigma$ for climactic clouds), quantized to the active pitch sieve or chord!

### 4.3 Constrained Tonnetz Walks & Spiral-Array Tension Beam Search
- Directly leverages BachBit's existing `src/harmony/tonnetz.mbt` (`apply_p/l/r/n/s/h`) and `src/harmony/generative.mbt` (`score_spiral_tension`, `06-wiki-neo-riemannian-tonnetz.md`):
  - **Why naive Tonnetz walks fail:** Unconstrained P/L/R walks meander smoothly between remote keys (e.g., C -> E -> Ab -> C hexatonic loops) with zero cadential gravity or phrase arc.
  - **Constrained Beam Search ($K = 16\text{--}32$) over Tension Arches:** Given a target bar-by-bar tension curve $T^* = [T_0, \dots, T_{B-1}]$ (e.g., `[0.15, 0.35, 0.55, 0.45, 0.70, 0.85, 0.95, 0.05]`), expand candidate progressions over `{P, L, R, N, S, H, Dom7, DiatonicStep}` minimizing:
    $$J(\text{path}) = w_T \sum_b |T_{\text{spiral}}(c_b, \text{key}) - T^*_b| + w_V \sum_b d_{\text{VL}}(c_{b-1}, c_b) + w_{\text{rep}} \cdot \text{TabooPenalty}(c_b) + w_{\text{cad}} \cdot \mathbb{I}[c_{B-1} \ne \text{Tonic}]$$
  - Result: **parsimonious voice-led harmonic narratives** that build genuine dramatic tension, modulate expressively via L/P/R/N/S pivots, avoid stale repeats, and cadence cleanly home on bar $B$!

---

## 5. Concrete MoonBit 1.0 RC1 Generative Architecture for BachBit v2

All modules belong in a new pure, zero-external-dep package `hoskinson/bachbit/compose` (importing only `hoskinson/bachbit/harmony` and `hoskinson/bachbit/time`), strictly deterministic via `@harmony.splitmix64` (zero ambient randomness; bit-identical across `native`, `js`, `wasm`, `wasm-gc`).

### 5.1 Package Layout & Core Types (MoonBit 1.0 RC1 Syntax)

```moonbit
// src/compose/voss_pink.mbt
///|
#derive(Debug, Eq)
pub(all) struct PinkVoss {
  octaves : Int // typically 6..12
  alpha : Double // 0.0=white, 1.0=pink (1/f), 2.0=brown
  mut step : UInt64
  mut rng : UInt64
  rows : FixedArray[Double]
  weights : FixedArray[Double]
  mut weight_norm : Double
}

///|
/// O(1) generalized Voss-McCartney update using trailing zeros of `step`.
/// Returns deterministic value normalized to [-1.0, 1.0].
pub fn PinkVoss::next(self : PinkVoss) -> Double

///|
#derive(Debug, Eq)
pub(all) struct FractalMelodyConfig {
  seed : UInt64
  alpha : Double // default 1.0
  steps : Int
  center_degree : Int
  degree_span : Int
  chord_gravity_strong : Double // 0.0..1.0 pull toward active chord tones on strong beats
  rest_threshold : Double // driven by secondary slow 1/f stream
}

///|
/// Generates scale/chord-constrained melodic notes + 1/f humanized velocity & micro-timing.
pub fn generate_fractal_melody(
  cfg : FractalMelodyConfig,
  scale_pcs : Array[Int],
  bar_chords : Array[Array[Int]],
) -> Array[NoteEvent]
```

```moonbit
// src/compose/lsystem.mbt
///|
#derive(Debug, Eq)
pub(all) enum LOp {
  Leaf(deg_delta~ : Int, vel_scale~ : Double, accent~ : Bool)
  Subdiv(id~ : Int, dur_num~ : Int, dur_den~ : Int, deg_delta~ : Int, vel_scale~ : Double)
  Branch(ops~ : Array[LOp]) // Prusinkiewicz [...] polyphonic counterpoint voice
  Rest(dur_num~ : Int, dur_den~ : Int)
}

///|
#derive(Debug, Eq)
pub(all) struct StochasticRule {
  lhs_id : Int
  weight : Double
  min_depth : Int
  cadence_only : Bool // guards phrase-final resolution
  rhs : Array[LOp] // invariant: sum(dur_num/dur_den) == 1 across sequential rhs
}

///|
/// Expands parametric stochastic L-system conserving exact total rational duration.
pub fn expand_lsystem(
  axiom : Array[LOp],
  rules : Array[StochasticRule],
  generations : Int,
  seed : UInt64,
) -> Array[NoteEvent]
```

```moonbit
// src/compose/factor_oracle.mbt
///|
#derive(Debug, Eq)
pub(all) struct OracleSymbol {
  degree_interval : Int // scale-degree step (transposition-invariant)
  dur_ticks : Int // quantized metrical duration
  beat_phase : Int // position within bar (0..steps_per_bar-1)
  chord_func : Int // harmonic compatibility tag
}

///|
pub struct FactorOracle {
  priv symbols : Array[OracleSymbol]
  priv trn : Array[Array[Int]] // forward links
  priv sfx : Array[Int] // suffix links (-1 for state 0)
  priv rsfx : Array[Array[Int]] // reverse suffix links
  priv lrs : Array[Int] // longest repeated suffix at each state
}

///|
/// Linear-time incremental Factor Oracle construction (Allauzen et al. 1999; Assayag & Dubnov 2004).
pub fn FactorOracle::build(seed_motif : Array[OracleSymbol]) -> FactorOracle

///|
/// Somax2/VMO-inspired constrained improvisation with continuity, min LRS, beat-phase
/// pruning, sliding TabooMask anti-looping, and harmonic compatibility scoring.
pub fn FactorOracle::improvise(
  self : FactorOracle,
  length : Int,
  p_continuity : Double,
  min_lrs : Int,
  taboo_window : Int,
  steps_per_bar : Int,
  bar_chords : Array[Array[Int]],
  seed : UInt64,
) -> Array[OracleSymbol]
```

```moonbit
// src/compose/sieve_cloud.mbt
///|
#derive(Debug, Eq)
pub(all) enum SieveExpr {
  Residue(modulus~ : Int, shift~ : Int) // M@I
  Union(SieveExpr, SieveExpr) // |
  Inter(SieveExpr, SieveExpr) // &
  Compl(SieveExpr) // !
  SymDiff(SieveExpr, SieveExpr) // ^
}

///|
pub fn sieve_contains(expr : SieveExpr, n : Int) -> Bool
pub fn sieve_period(expr : SieveExpr) -> Int // exact lcm over moduli
pub fn sieve_pitch_set(expr : SieveExpr, lo_midi : Int, hi_midi : Int) -> Array[Int]
pub fn sieve_rhythm_onsets(expr : SieveExpr, steps : Int) -> Array[Bool]

///|
/// Xenakis Poisson/Cauchy stochastic cloud constrained to a pitch sieve or chord.
pub fn generate_stochastic_cloud(
  density_lambda : Double,
  center_degree : Double,
  cauchy_gamma : Double,
  pitch_pool : Array[Int],
  total_beats : Double,
  seed : UInt64,
) -> Array[NoteEvent]
```

```moonbit
// src/compose/tonnetz_beam.mbt
///|
/// Constrained Tonnetz beam search optimizing a target Spiral-Array tension arch,
/// parsimonious voice-leading distance, anti-backtracking taboo, and final cadence.
pub fn beam_search_tonnetz(
  start : @harmony.Triad,
  key_tonic_k : Int,
  is_minor : Bool,
  target_tension_arch : Array[Double],
  beam_width : Int, // e.g. 24
  seed : UInt64,
) -> Array[@harmony.Triad]
```

### 5.2 Declarative `.wzr` v2 DSL Ergonomics (Zero-Boilerplate Composition)
Expose these generators as composable, seeded pattern combinators so users write expressive multi-bar pieces in 6 lines instead of hand-typing 64 literal notes:
- `chords: tonnetz_arch("Dm", arch=[0.15, 0.35, 0.6, 0.45, 0.75, 0.9, 0.95, 0.05], bars=8, seed=42).voicing()`
- `lead: pink_melody(alpha=1.0, range="d4..a5", gravity=0.75, bars=16, seed=7).over(chords).humanize_1f(vel=0.14, time_ms=10)`
- `motif_var: lsys("A", rules="A->A(1/2) B(1/2) | B->C(1/4,+2) A(3/4,-1)", depth=3, seed=11).over(chords)`
- `improv: oracle(seed_phrase="d4 f4 a4 g4 f4 e4 d4 c4", cont=0.75, min_lrs=2, taboo=6, bars=16, seed=19).over(chords)`
- `perc: sieve("(3@0 & !4@0) | 7@2", steps=64).map("bd", "cp", "hh").humanize_1f(vel=0.18, time_ms=8)`

### 5.3 Quantitative Musicality & Formal Assurance Gates
1. **Spectral Fractal Gate (`1/f` Verifier):** Compute log-log periodogram slope $\hat{\alpha}$ of generated pitch and velocity series; assert $\hat{\alpha} \in [0.70, 1.35]$ for `alpha=1.0` (while negative control white noise yields $\hat{\alpha} \approx 0.0$ and Brownian yields $\hat{\alpha} \approx 2.0$).
2. **Anti-Stagnation & Motif-Unity Gate:** Measure Lempel-Ziv complexity (`LZ76`) and Factor Oracle `avg_lrs` on generated 16-bar phrases: reject both verbatim loops (`LZ76` too low) and incoherent noise (`avg_lrs == 0`), targeting the verified human-music mid-band!
3. **Exact Rational Conservation (`moon prove` L2 Candidate):** Prove in `verify_kernels` that `expand_lsystem` preserves exact duration sums across generations, `sieve_period` is positive and divides `lcm`, `FactorOracle::build` bounds `0 <= sfx[i] < i` and `0 <= lrs[i] <= i`, and `SplitMix64` replay is 100% bit-identical across `native`, `js`, `wasm`, and `wasm-gc`.

---

## 6. Verified Primary Sources Index
All 16 primary sources fetched via `scrapling`, `gh`, and `curl` are cataloged with exact URLs and SHA-256 checksums in [cell-09-sources.tsv](file:///home/charl/code/walzer-moonbit-research/musicality-v2/cells/cell-09-sources.tsv).
