# Cell 01 Research Report: The Haskell School of Music (HSoM) & Euterpea -> BachBit v2 Musicality

## 1. Forensic Audit: Why Current BachBit Sounds Simple, Repetitive & Mechanical

Inspecting `/home/charl/code/bachbit/` (`src/time/`, `src/dsl/`, `src/score/types.mbt`, `src/engine/engine.mbt`, `examples/*.wzr`) reveals **six concrete structural causes** of mechanical playback:

1. **Cycle-Loop Straitjacket & Bypassed Algebra (`src/dsl/types.mbt:178-262`, `src/engine/engine.mbt:324`)**: Every track in `examples/bachbit-prelude.wzr`, `velvet-fractals.wzr`, and `alpine-morning.wzr` is a hardcoded 4-to-8 bar `<[bar1] [bar2] ...>` mini-notation string looped verbatim with binary `.during(a, b)` on/off gates. `src/dsl` bypasses `src/time`'s `Pat[A]` IR completely (`engine.mbt:324` has a dead `let _ = @time.Rat::from_int(0)` placeholder). Tracks cannot compose asymmetric unequal-length phrases (`3 + 2 + 4 + 5` bars), canons, inversions, retrogrades, or developmental B-sections algebraically.
2. **Flat Robotic Dynamics (`examples/*.wzr`, `src/engine/engine.mbt:248-259`)**: Every track sets one static scalar `gain(...)`. The engine's only velocity variation is a hardcoded 12-line hash jitter (`if is_downbeat { 0.94 } else { 0.80 } + (vel_h - 0.5) * 0.14`, clamped to `[0.55, 1.0]`). There are no crescendos, diminuendos, phrase arches, metric accents, or dynamic levels (`ppp..fff`).
3. **Metronomic Tempo Rigidity (`src/dsl/types.mbt:127-137`)**: `SongHeader` holds a single global scalar `tempo`. Even `bachbit-prelude.wzr`'s closing Picardy cadence (bars 14–16) snaps at rigid 108.000 BPM with zero cadential ritardando, rubato, or accelerando.
4. **Zero Articulation or Ornamentation (`src/engine/engine.mbt:260-344`)**: Every event emits full grid-slot duration (`dur_cycles = ev.bar_end - ev.bar_start`). There is no staccato/legato/slurred/tenuto/marcato shaping and zero melodic ornamentation (trills, mordents, turns, grace notes, appoggiaturas, rolled arpeggios)—even on a "Baroque Prelude".
5. **Unused Per-Event Automation Infrastructure (`src/score/types.mbt:176-208`)**: `EventV3` already supports `mpe_bend`, `mpe_slide`, and up to 16 `AutoCurve` breakpoint envelopes per event, yet `engine.mbt:260-344` leaves `automation: []` on every single emitted note!
6. **Zero Generative Development (`examples/velvet-fractals.wzr`)**: Despite its title, `velvet-fractals.wzr` contains zero self-similar/fractal recursion, zero L-system transformation grammars, and zero Markov melodic variation—just fixed Euclidean drum hits over a repeating 4-bar chord loop.

---

## 2. Primary Findings from Paul Hudak & Donya Quick's *HSoM* & Euterpea 2

### 2.1 Core `Music a` Algebra & Expressive Phrase Controls (`Euterpea/Music.lhs`)
- **Minimal 4-Constructor ADT (`Music.lhs:18-36`)**:
  `Music a = Prim (Note Dur a | Rest Dur) | Music a :+: Music a | Music a :=: Music a | Modify Control (Music a)` with exact `Dur = Rational`, `Pitch = (PitchClass, Octave)` (35 enharmonic pitch classes `Cff..Bss`, `(C, 4) = 60`), and `Control = Tempo Rational | Transpose AbsPitch | Instrument InstrumentName | Phrase [PhraseAttribute] | KeySig PitchClass Mode | Custom String`.
- **Rich Expressive `PhraseAttribute` Vocabulary (`Music.lhs:90-118`)**:
  - `Dyn`: `Accent r`, `Crescendo r`, `Diminuendo r`, `StdLoudness (PPP..FFF)`, `Loudness r`.
  - `Tmp`: `Ritardando r`, `Accelerando r`.
  - `Art`: `Staccato r`, `Legato r`, `Slurred r`, `Tenuto`, `Marcato`, `Fermata`, `Breath`, `Swell`.
  - `Orn`: `Trill`, `Mordent`, `InvMordent`, `DoubleMordent`, `Turn`, `TrilledTurn`, `ShortTrill`, `Arpeggio`, `ArpeggioUp`, `ArpeggioDown`, `DiatonicTrans Int`.
- **Structural Combinators & Catamorphism (`Music.lhs:273-480`)**: `line`/`chord`, `offset d m = rest d :+: m`, `times n m`, `forever m`, `retro` (right-aligning unequal parallel voices via `rest (d1 - d2)`!), `invert` / `invertAt` (reflection around first/reference pitch), `retroInvert` / `invertRetro`, `cut d` & `remove d` (converting zero-duration notes to `Rest 0` to protect synths, `Music.lhs:341-370`), `removeZeros`, `(/=:)` parallel truncation to shorter voice (`cutL (durL m2) m1 :=: cutL (durL m1) m2`), `mMap` (Functor), and `mFold` (universal fold over `Music a`).

### 2.2 Expressive Performance Separation: `Player`, `PMap`, `Context` & `fancyInterpPhrase` (`HSoM/Performance.lhs`, `MEvent.lhs`)
- **Score vs. Interpretation Split (`Performance.lhs:28-76`)**: Abstract `Music a` compiles via `perf :: PMap a -> Context a -> Music a -> (Performance, DurT)` where `Context` carries `{ cTime, cPlayer, cInst, cDur, cPch, cVol, cKey }` and `Player a = { pName, playNote, interpPhrase }`. Swapping `defPlayer` for `fancyPlayer` (or a Baroque/Jazz player) re-interprets the exact same score with radically different expressivity.
- **Exact Gapless Quadratic Rubato (`Performance.lhs:146-152`)**: For `Ritardando x` / `Accelerando (-x)` over a phrase of duration `dur` starting at `t0`, setting `r = x / dur` maps each event `(t, d)` with `dt = t - t0` to:
  $$t' = t_0 + (1 + dt \cdot r)\,dt, \qquad d' = (1 + (2\,dt + d)\,r)\,d, \qquad D' = (1 + x)\,D.$$
  Because this is the exact integral of a linear tempo slope $\alpha(\tau) = 1 + 2r\tau$, adjacent notes stay **100% gapless** ($t'_i + d'_i = t'_{i+1}$).
- **Continuous Phrase Dynamics & Slurring (`Performance.lhs:153-178`)**: `Crescendo x` / `Diminuendo (-x)` applies `v' = round((1 + (t - t0) * (x / dur)) * v)` across every event in the phrase; `Slurred x` scales durations of all notes strictly before `lastStartTime`, leaving the phrase ending clean.
- **Four Concrete Euterpea 2 Gaps BachBit v2 Should Surpass**:
  1. `MEvent.lhs:68,118-119` & `Performance.lhs:179-180` leave `KeySig`, `Art` (`Tenuto`, `Marcato`, `Breath`, `Swell`), and all `Orn` (`Trill`, `Mordent`, `Turn`, `Arpeggio`) unimplemented (`-- not supported`).
  2. `stretch x` calls partial `head pf` (crashes on rest-only phrases) and fails to guard `x <= -1/2` (where $1 + 2x \le 0$ produces negative durations $d' \le 0$!).
  3. `invert` (`Music.lhs:297-309`) is chromatic-only (`2*pRef - p`), breaking tonal key stability; BachBit v2 should provide `KeySig`-aware **diatonic** inversion and transposition.
  4. Euterpea's MIDI `MEvent` cannot attach intra-note continuous curves; BachBit's `EventV3.automation` lets `Swell`/`Crescendo`/`Mordent` drive per-sample filter cutoff, gain, and pitch bend directly.

### 2.3 Compositional Generators: Canons, Ornaments, Self-Similar Fractals, L-Systems, Markov & Clocked Arrows
- **Recursive Canons & Ornaments (`HSoM/Examples/MoreMusic.lhs:28-103`)**:
  - `trill i sDur m`, `trilln i nTimes m`, `roll dur m` commute cleanly with `Tempo r`.
  - `grace n r (Note d p)` steals `r*d` from the note itself (Baroque on-beat appoggiatura), while `grace2 n r m1 m2` steals `r*d2` from the *preceding* note `m1` (Classical pre-beat acciaccatura).
  - `rep f g n m = m :=: g (rep f g (n-1) (f m))` constructs multi-voice canons and quartal cascades (`run`, `cascade`, `final = cascades :+: retro cascades`) in 3 lines.
  - Through-composed asymmetric phrasing (`MusicToSignal.lhs:73-101`, Chick Corea's *Children's Song No. 6*): `times 3 b1 :+: times 2 b2 :+: times 4 b3 :+: times 5 b1` paired with cross-bar tied durations (`dhn+dhn`, `hn+en`) and grace notes.
- **Self-Similar / Fractal Music (`HSoM/Examples/SelfSimilar.lhs:6-77`)**: `Cluster = Cluster SNote [Cluster]` with `addMult (d0, p0) (d1, p1) = (d0 * d1, p0 + p1)`. `fringe n` generates hierarchical melodic fractals where macro phrase contours mirror micro note motifs; `fringe' n` renders each top-level branch as a simultaneous polyphonic voice (`chord . map line`); `tm :=: transpose 12 (retro tm)` yields instant fractal retrograde counterpoint.
- **Transformation-Composing L-Systems (`HSoM/Examples/LSystems.lhs:24-139`)**: Unlike flat note-string L-systems, Hudak's `LSys a = N a | LSys a :+ LSys a | LSys a :. LSys a | Id` combines sequential concatenation (`:+` -> `:+:`) with **functional composition** (`:.` -> `f . g`) of `Music b -> Music b` transformations (`transpose 1`, `transpose (-1)`, `retro`, `invert`, `tempo`), driven by deterministic or normalized stochastic (`Sto [(Rule a, Prob)]`) grammars.
- **Stochastic & Higher-Order Markov Music (`HSoM/Examples/RandomMusic.lhs:32-119`)**: Bounded-interval random walks (`scanl (+) start` over `linear`, `exponential`, `gaussian` distributions) avoid erratic white-noise leaps, while $k$-th order Markov chains (`M.run n training_melody`) synthesize idiomatic phrasing from small motif corpora.
- **Clocked Signal Functions (`Control/SF/SF.lhs`, `ArrowP.lhs`, `Audio/Types.hs`)**: `SF a b = a -> (b, SF a b)` lifted by phantom clock rate `ArrowP SF AudRate` (44.1 kHz) vs `CtrRate` (4.41 kHz) and channel-polymorphic `AudioSample` bridges note-level `Music` cleanly into continuous control/audio synthesis (`renderSF`).

### 2.4 Polymorphic Temporal Media (PTM) Algebraic Laws (Hudak 2004/2008; HSoM Ch. 11)
Equivalence $m_1 \equiv m_2$ holds observationally across all `(PMap, Context)`:
1. **Tempo**: `tempo r1 (tempo r2 m) === tempo (r1 * r2) m`; `tempo 1 m === m`; distributes over `:+:` and `:=:`.
2. **Transpose**: `transpose p1 (transpose p2 m) === transpose (p1 + p2) m`; `transpose 0 m === m`; distributes over `:+:` and `:=:`.
3. **Monoids**: `(Music, :+:, rest 0)` is an associative monoid; `(Music, :=:, rest 0)` is a commutative associative monoid.
4. **Duration-Matched Interchange**: `dur m1 == dur m3` implies `(m1 :+: m2) :=: (m3 :+: m4) === (m1 :=: m3) :+: (m2 :=: m4)`.
5. **Involutions & Slicing**: `retro (retro m) === m`; `invertAt p (invertAt p m) === m`; `dur (cut d m) == min d (dur m)` ($d \ge 0$); `cut d1 (cut d2 m) === cut (min d1 d2) m`.
6. **Rubato Continuity (`stretch`)**: For non-empty gapless phrase of duration $D$ and $x > -1/2$, $t'_i + d'_i = t'_{i+1}$ and $d'_i > 0$ for every event, with total duration $(1 + x)D$.

---

## 3. Exact MoonBit 1.0 RC1 Algebraic Types, Combinators & Laws for BachBit v2

Introduce a composable `hoskinson/bachbit/music` layer bridging `src/time` (`Rat`, `Pat[A]`) and `src/score` (`EventV3`, `AutoCurve`):

```moonbit
///|
#derive(Debug, Eq)
pub(all) enum Dynamic {
  Accent(Rat)
  Crescendo(Rat)   // relative delta over phrase, e.g. +0.4
  Diminuendo(Rat)  // relative delta over phrase, e.g. +0.4 (negated internally)
  Loudness(Double) // normalized [0.0, 1.0]
  Swell(Rat, Rat)  // peak position in (0,1) + peak boost -> emits EventV3 AutoCurve
}

///|
#derive(Debug, Eq)
pub(all) enum TempoCurve {
  Ritardando(Rat)   // x >= 0: slows smoothly via quadratic stretch
  Accelerando(Rat)  // 0 <= x < 1/2: speeds smoothly; clamped < 1/2 to guarantee d' > 0
}

///|
#derive(Debug, Eq)
pub(all) enum Articulation {
  Staccato(Rat) // gate scale e.g. 1/2
  Legato(Rat)   // gate scale e.g. 11/10
  Slurred(Rat)  // scale all notes except final onset in phrase
  Tenuto
  Marcato(Rat)  // accent + slight crisp release
}

///|
#derive(Debug, Eq)
pub(all) enum Ornament {
  Trill(step~ : Int32, sub_dur~ : Rat)
  Mordent(step~ : Int32, frac~ : Rat)       // upper/lower diatonic neighbor
  Turn(frac~ : Rat)                         // upper -> main -> lower -> main
  Appoggiatura(step~ : Int32, frac~ : Rat)  // steals from self (Baroque on-beat)
  Acciaccatura(step~ : Int32, frac~ : Rat)  // steals from predecessor (pre-beat)
  Arpeggio(up~ : Bool, spread~ : Rat)       // rolls simultaneous chord onsets
}

///|
#derive(Debug, Eq)
pub(all) enum PhraseAttr {
  Dyn(Dynamic)
  Tmp(TempoCurve)
  Art(Articulation)
  Orn(Ornament)
}

///|
#derive(Debug, Eq)
pub(all) enum KeyMode { Major; Minor; Dorian; Phrygian; Lydian; Mixolydian }

///|
#derive(Debug, Eq)
pub(all) enum Control {
  Tempo(Rat)
  Transpose(Int32)            // chromatic semitones
  DiatonicTranspose(Int32)    // scale degrees under ambient KeySig
  Instrument(String)
  KeySig(root~ : Int32, mode~ : KeyMode)
  Phrase(Array[PhraseAttr])
  PlayerName(String)
}

///|
#derive(Debug, Eq)
pub(all) enum Music[A] {
  Note(Rat, A)
  Rest(Rat)
  Seq(Music[A], Music[A])     // :+: exact unequal-duration concatenation
  Par(Music[A], Music[A])     // :=: parallel polyphony (dur = max)
  Modify(Control, Music[A])
}

///|
/// Context passed top-down by `perform`, enabling KeySig-aware ornaments & players.
pub(all) struct PerfContext {
  time : Rat
  tempo_scale : Rat
  transpose : Int32
  vol : Double
  inst : String
  key_root : Int32
  key_mode : KeyMode
  player : String
}

///|
/// Pluggable expressive interpreter mapping `Music` phrases to timed `EventV3` + `AutoCurve`.
pub(open) trait Player {
  fn play_note(Self, PerfContext, Rat, Int32) -> Array[PerfEvent]
  fn interp_phrase(
    Self,
    PerfContext,
    Array[PhraseAttr],
    Music[Int32],
    (PerfContext, Music[Int32]) -> (Array[PerfEvent], Rat),
  ) -> (Array[PerfEvent], Rat)
}
```

### Core Combinators & Generative Engines to Add to BachBit v2
1. **PTM Combinators (`src/music/algebra.mbt`)**: `dur`, `line`, `chord`, `offset`, `times`, `retro` (right-aligned parallel), `invert_chromatic`, `invert_diatonic(key, axis, m)`, `cut`, `remove`, `remove_zeros`, `par_trunc` (`/=:` trimming longer voice to shorter), `rep(f, g, n, m)` (generalized canons & cascades), `m_map`, `m_fold`, plus bidirectional bridge `pat_to_music(pat, span)` and `music_to_pat(m)` (tiling a finite `Music` phrase into cyclic `Pat`).
2. **Expressive `Player` Engine (`src/music/perform.mbt`)**:
   - `LiteralPlayer` (exact mechanical baseline / golden oracle) vs `ExpressivePlayer` (safe bounded quadratic `stretch` with guard `x > -1/2` and non-empty check; continuous `inflate` dynamics; `Slurred`/`Staccato`/`Legato`/`Marcato`; **realized `KeySig`-aware `Trill`/`Mordent`/`Turn`/`Appoggiatura`/`Arpeggio`**; emits `EventV3.automation` `AutoCurve` envelopes for `Swell`, `Crescendo`, and filter brightness coupled to velocity!).
3. **Structured Algorithmic Generators (`src/music/gen.mbt`)**:
   - `self_sim(motif : Array[(Rat, Int32)], depth : Int32, polyphonic? : Bool = false) -> Music[Int32]` (bounded fuel-safe `Cluster` fractal with `add_mult` + diatonic pitch snapping so fractals stay harmonically coherent!).
   - `lsys_compose(axiom, rules, interp, depth, seed) -> (Music[Int32]) -> Music[Int32]` (Hudak's `:+` / `:.` transformation-composing L-system with fuel cap).
   - `markov_melody(order, corpus, len, seed)` & `walk_melody(dist, start, bounds, len, seed)` (deterministic SplitMix64 higher-order Markov + bounded Gaussian/exponential melodic walks).
4. **Verified Formal Laws (`src/verify_kernels` + `src/music/*_test.mbt`)**:
   - `moon prove` dual-prelude guard on `stretch_bounds(x, dt, d, dur)`: proves $x > -1/2 \land d > 0 \implies d' > 0$ and $t'_i + d'_i = t'_{i+1}$ (zero negative durations, zero gaps!).
   - QuickCheck / property tests verifying all 6 PTM algebraic laws (`tempo`, `transpose`, monoid, duration-matched interchange, `retro`/`invert` involutions, `cut`/`remove` duration bounds) and `remove_zeros` idempotence.

---

## 4. Audible Listener Payoff

1. **Human Breathing & Phrasing**: Cadential `Ritardando(0.25)` + `Diminuendo(0.35)` + `Swell` transforms `bachbit-prelude.wzr`'s ending from an abrupt metronome cutoff into a natural, breathing baroque cadence; `Slurred(1.02)` vs `Staccato(0.45)` separates lyrical cantabile melodies from crisp harpsichord/marimba articulations.
2. **Baroque & Classical Idiom in 1 Line**: `orn(Mordent)` / `orn(Trill)` / `orn(Appoggiatura)` / `orn(Arpeggio(up=true, spread=1/64))` immediately replaces blocky 8th-note grids with lively harpsichord rolls, sparkling upper-neighbor trills in the active key signature, and vocal grace notes.
3. **True Macro-Form & Organic Variation**: Replacing 4-bar copy-paste loops with `:+:` unequal-length A/B/C sections, `rep` canons, `retro`/`invert_diatonic` countersubjects, diatonic `self_sim` fractal arpeggios, and transformation-composing L-systems creates music that **develops, surprises, and resolves** over 32–64 bars instead of stalling on bar 5.
4. **Coupled Timbre-Dynamics Expressivity**: Routing `ExpressivePlayer`'s phrase velocity and `Swell` arcs directly into `EventV3.automation` (filter cutoff brightness + FM index + gain) makes louder notes bloom harmonically and quiet passages turn warm and intimate—just like acoustic instruments.
