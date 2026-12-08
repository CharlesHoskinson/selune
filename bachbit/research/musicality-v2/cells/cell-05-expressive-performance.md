# Cell 05 Research Blueprint: Expressive Musical Performance — KTH Rules, Microtiming Groove & Articulation

> **Mission:** Diagnose why BachBit's current generated music sounds simple, repetitive, and mechanical, synthesize primary-source performance science (KTH Director Musices, empirical microtiming/groove psychophysics, and Euterpea `Player` semantics), and specify the MoonBit 1.0 RC1 **BachBit v2 Expressive Performance Engine**.
> **Sources:** 21 verified primary sources with SHA-256 digests in [`cell-05-sources.tsv`](cell-05-sources.tsv).

---

## 1. Forensic Audit: Why BachBit Currently Sounds Mechanical (`/home/charl/code/bachbit`)

Inspection of BachBit's DSL schema (`src/dsl/schema.mbt`), Score v3 IR (`src/score/types.mbt`), renderer (`src/engine/engine.mbt`), and example compositions (`examples/bachbit-prelude.wzr`, `examples/moonlight-drive.wzr`) reveals six concrete engineering causes of robotic playback:

| # | Mechanical Defect | Exact Code Evidence (`bachbit`) | Musical Consequence |
|---|---|---|---|
| **1** | **Rigid constant-CPS quantized grid** | `engine.mbt:228,829`: `f = base_frame + (ev.onset_cycles / score.cps * sr).round().to_int()`; `score/types.mbt:379` holds one scalar `cps : Double`. | Zero tempo map, zero phrase arch, zero final ritardando, zero swing, zero inter-instrument pocket offset; every subdivision lands on exact integer frame multiples forever. |
| **2** | **Crushed, white-noise hash velocity repeated identically every loop** | `engine.mbt:247-259`: `vel = clamp((is_downbeat ? 0.94 : 0.80) + (vel_h - 0.5)*0.14, 0.55, 1.0)` hashed only on `(ti, onset)`. | Dynamic range crushed to `[0.55, 1.0]` (~5.2 dB total). Zero ghost notes (`0.18-0.38`), zero hypermetric hierarchy (`bar 1 > 3 > 2,4`), zero phrase crescendo/decrescendo, zero melodic/harmonic charge emphasis, and identical loop-to-loop micro-velocities. |
| **3** | **Zero articulation, micropauses, or ornaments** | `engine.mbt:229,704`: `dur = ev.bar_end - ev.bar_start`; `off_frame = start_frame + dur_frames`. `dsl/schema.mbt:25-220` exposes only 32 controls (no `swing`, `nudge`, `velocity`, `legato`, `staccato`, `vibrato`, `glide`, `cresc`, `ritard`, `phrase`, `fill`). | Wall-to-wall 100% legato note durations without breathing gaps (`dro`), leap separation, duration contrast, slurs, trills, mordents, or grace notes. |
| **4** | **Cold-instantiated drum/modal voices on every trigger** | `engine.mbt:616-641`: `spawn_voice()` calls `Kick808::new()`, `Snare909::new()`, `HiHatMetal::new()`, `Clap909::new()`, `ModalBank::new()` per event with hardcoded `decay`, `tone`, `snappy`, `hardness=0.7`, `pluck_pos=0.28`. | Defeats the persistent-resonator anti-machine-gun design built into `src/physical`; every drum hit starts from zero state with identical timbre regardless of velocity or rapid repetition. |
| **5** | **Dead MPE/automation plumbing & static pitch** | `score/types.mbt:205-207` defines `mpe_bend`, `mpe_slide`, `automation : Array[AutoCurve]`, but `grep` confirms **zero reads** anywhere in `engine.mbt`. `engine.mbt:560` holds constant `freq_hz`. | Zero delayed vibrato onset, zero pitch scoop/portamento, zero velocity-to-cutoff / velocity-to-mallet-hardness / velocity-to-pluck-position expressive coupling. |
| **6** | **Static bar-loop repetition without phrase-boundary fills** | `examples/moonlight-drive.wzr:14-20` & `bachbit-prelude.wzr:16-35`: identical `bd ~ bd ~`, `hh*8`, and arpeggio cells repeat bar after bar with no automatic 4/8-bar turnaround fills or hi-hat openness arcs. | Listener perceives an unchanging sequencer loop rather than a musician navigating 4-, 8-, and 16-bar form. |

---

## 2. KTH Rule System for Musical Performance (Director Musices Reference)

Extracted directly from Anders Friberg's official Common Lisp implementation (`docfry/Director-Musices`, 10 files in `cell-05-sources.tsv`), the KTH system separates **nominal score** from **generative performance rules** parameterized by rule weights $k$ (canonical Baroque/Classical palette `dm-default.pal`: `HIGH-LOUD 1.0`, `MELODIC-CHARGE 1.0`, `HARMONIC-CHARGE 1.0`, `DURATION-CONTRAST 1.0`, `DOUBLE-DURATION 1.0`, `PUNCTUATION 1.1`, `PHRASE-ARCH 1.5` at levels 5 & 6, `FINAL-RITARD 1.0`, `MELODIC-SYNC`).

### 2.1 Macro-Structure: Phrase Arch & Final Ritardando
- **Phrase Arch (`dm-phrasearch.lsp:82-160, 289-327`):**
  - Operates hierarchically over marked phrase levels (`phlevel 7` = 3–5 note motive, `6` = subphrase, `5` = phrase, `4` = section).
  - Each phrase splits at turning point `turnpos` (fractional position e.g. `0.3`, note index `2`, or ms before end `-2500`).
  - **Accelerando half** ($u \in [0, 1]$ from start to peak): power-law curve $u^p$ (`power = 2` quadratic default) ramping IOI from $+0.1 k \cdot \text{acc}$ down to $0$ and loudness up by $+0.5 k \cdot \text{amp}$ dB.
  - **Ritardando half** ($u \in [0, 1]$ from peak to end): power-law lengthening up to $+0.2 k$ (multiplied by `nextboundscale = 1.3..1.5` when ending a higher-level phrase!) and decrescendo down by $-1.0 k \cdot \text{amp}$ dB.
- **Final Ritardando — Runner-Deceleration Model (`dm-FinalRitard.lsp:172-256`, Friberg & Sundberg 1999):**
  - Span length $L = 1300 |k|$ ms (default ~1.3 s at $k=1$); final normalized tempo $v_{\text{end}} = \frac{1}{1 + 3k}$ ($0.25$ at $k=1$).
  - Velocity follows human runner deceleration with kinematic exponent $q = 3$, $\kappa = v_{\text{end}}^q - 1$, $e = (q-1)/q = 2/3$. Over normalized score progress $x \in [0, 1]$:
    $$t(x) = \frac{q}{(q-1)\kappa}\left[(1 + \kappa x)^{(q-1)/q} - 1\right], \qquad \text{dr}_i \leftarrow \text{dr}_i \cdot \frac{N_{\text{tot}}\,(t(x_{\text{off},i}) - t(x_{\text{on},i}))}{\text{ndr}_i}$$
  - Last note enforces minimum broadening `dr_last >= prev_dr / 1.25` (or `>= 5 ms` clamp for negative $k$).

### 2.2 Tonal Tension: Melodic Charge & Harmonic Charge
- **Melodic Charge (`dm-frules1.lsp:89-166`):** Quantifies tonal remarkableness $C_M(\Delta \text{pc} \bmod 12)$ of each note relative to current chord root along the circle of fifths (subdominant side weighted slightly heavier):
  - `0 (I): 0.0`, `7 (P5): 1.0`, `2 (M2): 2.0`, `5 (P4): 2.5`, `9 (M6): 3.0`, `10 (m7): 3.5`, `4 (M3): 4.0`, `3 (m3): 4.5`, `11 (M7): 5.0`, `8 (m6): 5.5`, `6 (TT): 6.0`, `1 (m2): 6.5`.
  - **Duration lengthening:** $\text{dr} \leftarrow \text{dr} \cdot \left(1 + \frac{2}{300}\, C_M \, k\right)$ (up to $+4.3\%$ on a tritone/minor second at $k=1$).
  - **Loudness & vibrato coupling:** Emphasizes `sl` in proportion to $C_M$ and modulates vibrato extent `va = round(k * 0.15 * 16.8 * msl) + base_vib`.
- **Harmonic Charge (`dm-frules1.lsp:311-445`):** Quantifies chord tension $C_H$ relative to key tonic via $C_H = \max(0,\, C_{M,I} + \frac{2}{3} C_{M,III} + \frac{1}{3} C_{M,V} - 3)$ or empirical chord-quality table (`I maj=0`, `I min=0.3`, `V=1.5`, `vi=1.5`, `ii=2.5`, `IV=3.0`, `iii=3.0`, `bVII=3.5`, `dim=5.0`, `bII=7.0`, `#IV=7.5`).
  - Smoothly ramps loudness `hsl` **toward** upcoming chord changes (crescendo into harmonic tension, decrescendo into tonic resolution!), lengthens notes by $\sqrt{1 + 0.018 \cdot \text{hsl}}$, and scales vibrato rate $v_f = 5 + 0.81 k \cdot \text{hsl}$ Hz.

### 2.3 Micro-Differentiation, Articulation, Vibrato & Polyphonic Synchronization
- **High-Loud (`dm-frules2.lsp:33-92`):** Track-mean-centered pitch-to-loudness: $\Delta L = k (f_0 - \bar{f}_0)/4$ dB (`3 dB/octave`) or square-root compressed $\text{sign}(\Delta f_0)\cdot 0.60 k \sqrt{|\Delta f_0|}$ dB (prevents extreme register clipping).
- **Duration Contrast (`dm-frules2.lsp:147-234`) & Double Duration (`472-489`):** Short notes (`30..600 ms`) shorten by piecewise curve peaking at `-11 ms` at `200 ms` and soften dynamically, sharpening rhythmic contrast between long and short notes. **Faster Uphill (`631-646`)** trims ascending scalar runs by `-2k` ms.
- **Punctuation (`dm-Punctuation.lsp:19-45`) & Leap Articulation (`dm-frules2.lsp:655-671`):** Detects melodic group endings (leaps, rests, long-after-short, appoggiaturas) and inserts breathing micropauses (`dro`, duration-off). For melodic leaps $2 < |\Delta f_0| \le 9$ semitones on notes $>100$ ms:
  $$\text{dro} = 8 \cdot \min(|\Delta f_0|, 9) \cdot k \cdot \left(\frac{0.3}{600}(\text{dr} - 100) + 0.3\right)\;\text{ms}$$
- **Delayed Violin/Lead Vibrato (`dm-violinvibrato.lsp:13-165`):** Inactive on notes $\le 350$ ms; onset delay scales linearly from `0 ms` (at 350 ms IOI) to `600 ms` (at 1500 ms IOI), with `350 ms` attack, `300 ms` release, base extent `20 cents` modulated by loudness + `|mc| - 3.25`, and base rate `6 Hz` coupled to extent.
- **Polyphonic Ensemble Synchronization (`dm-SyncOnMel.lsp:5-47`):** Extracts a virtual `"sync-track"` picking at every simultaneous onset: (1) the voice with **shortest inter-onset duration**, breaking ties by (2) **highest Melodic Charge**. All timing rules run on this sync-track, then companion voices snap/interpolate onto it — keeping rubato, phrase arches, and final ritardandos tightly locked across multi-voice counterpoint!

---

## 3. Groove, Microtiming & Articulation Science

### 3.1 The Crucial Psychophysical Lesson: Systematic Grids & $1/f$ Correlated Flow Beat White-Noise Jitter
Empirical studies shatter the naive "add Gaussian random jitter to humanize" myth:
1. **Uncorrelated jitter destroys groove (Datseris et al. 2019, `arXiv:1904.03442`, $N=160$, 12 jazz standards):** Removing per-note timing noise around each piece's consistent swing grid (`m=0`) **increased** swing ratings (`OR=1.65, p=0.037`), while doubling fluctuations (`m=2`) **crushed** swing (`OR=0.23, p<0.001`). Crucially, the quantized performances retained the pianist's **consistent swing ratio, dynamics, articulation, voicing, and phrasing** — and human deviations showed strong consecutive correlation (Spearman $\rho \approx 0.5$).
2. **Tight non-zero systematic microtiming drives expert entrainment (Senn et al. 2016, `Front. Psychol. 7:1487`; Butterfield 2006 `MTO 12.4`; Benadon 2007 `MTO 13.1`):** Perceptual threshold for groove microtiming sits around **9–10 ms** (Benadon 2007: 3–5 ms backbeat delays are sub-threshold, whereas 15–35 ms laid-back funk snares/basses create palpable "in-the-pocket" anacrustic tension). Tight, intentional pocket offsets outperform both dead-grid monotony and sloppy timing.
3. **$1/f^\beta$ pink-noise correlations beat white noise (Hennig et al. 2011, `PLoS One 6(10):e26457`; Räsänen et al. 2015, `PLoS One 10(6):e0127902`):** Listeners significantly prefer **$1/f$ fractal-humanized** timing over white-noise humanization. Räsänen et al.'s analysis of Jeff Porcaro's iconic 16th-note hi-hat (*I Keep Forgettin'*) proves BOTH interbeat intervals AND hi-hat amplitudes obey long-range $1/f$ correlations plus short-range anticorrelations AND subtle **2-bar periodic** amplitude/timing contours!
4. **Moderate syncopation maximizes groove (Sioros et al. 2014, `Front. Psychol. 5:1036`):** Groove follows an **inverted-U** against syncopation: deadpan on-beat patterns rate lowest, moderate off-beat syncopation paired with a clear metric anchor rates highest, and chaotic over-syncopation drops off.

### 3.2 Genre-Specific Microtiming, Swing & Drum-Pocket Profiles

| Groove Profile | Subdivision / Timing Model | Inter-Instrument Pocket & Dynamics | Primary Evidence |
|---|---|---|---|
| **Jazz Ensemble Swing** | Tempo-proportional **LS** ratio (`dm-swing.lsp:845,883`): Ride $R_{\text{drums}} = 4.9396 - 0.0124\cdot\text{BPM}$ (~3.45:1 @120 BPM $\to$ ~1.22:1 @300 BPM); Soloist $R_{\text{solo}} = 2.0483 - 0.0031\cdot\text{BPM}$. | Soloist downbeat lags ride by $95.68 - 0.2718\cdot\text{BPM}$ ms (~63 ms @120 BPM), syncing on offbeat; bass lags $31.24 - 0.057\cdot\text{BPM}$ ms; beats 2 & 4 and offbeats get `+3 dB` accent. | Friberg & Sundström 2002 (`dm-swing.lsp`), Datseris 2019 |
| **Funk Pocket** | Tight 16th-note straight-to-light-swing (`52–56%`), strong syncopated ghost notes (`vel 0.18–0.34`) on weak 16ths (`e` and `a`). | Beat-2 backbeat snare laid back `+12..25 ms` (or pushed `-8..15 ms` for urgent funk); bass locks tight to kick (`±5 ms`) or trails `+10–20 ms` for heavy pocket; 2-bar hi-hat amplitude/openness wave. | Butterfield 2006, Benadon 2007, Räsänen 2015, Senn 2016 |
| **J Dilla / Unquantized Hip-Hop** | Asymmetric **un-swung vs swung** hybrid ("drunk" meter): straight/slightly-rushed hi-hats (`-10..0 ms`) layered against heavily swung/late snare (`+18..38 ms`) and anticipated or dragging kick (`-15..+25 ms`), creating deliberate P-center friction. | Ghost snare drags (`vel 0.20–0.35`) just before backbeat; kick velocity contour varies per bar (accented beat 1, softer double-kick pickup); zero strict 16th quantization across voices. | Polak 2010 (non-isochrony), Butterfield 2006, Senn 2016 |
| **Brazilian Samba (*Suinge Baiano*)** | Quaternary **MSML** non-isochronous 16th cycle (medium-short-medium-long): 1st 16th anchored on tactus; 3rd & 4th 16ths systematically **anticipated** (`-15..-30 ms`) pulling into the next beat. | Surdo anchors downbeat/beat-2 (`vel 0.95`, beat-1 muffled `0.55`); tamborim/shaker drive forward-leaning 16ths with cyclic 4-step accent contour (`1.0, 0.45, 0.72, 0.58`). | Polak 2010 (`MTO 16.4`, citing Gerischer 2003/2006) |
| **Afro-Cuban / West African Polymeter** | Non-isochronous ternary **SFL** (short-flexible-long, e.g. `28:33:39%`) and **LFF** subdivisions allowing simultaneous binary (2-against-3) and ternary metric nesting; 3-2 / 2-3 son/rumba clave anchors. | Clave stays rock-steady (`±3 ms`); conga/tumbao anticipates beat 4& (`+` bass anticipation into next bar's downbeat); bell/cascara carries sharp dynamic stratification (`0.35–0.95`). | Polak 2010 (`MTO 16.4`) |
| **Turnaround Fills & Hi-Hat Grammar** | Automatic structural variation every **4 / 8 / 16 bars** (last 1–2 beats of bar $4k$): snare ghost pickup, tom cascade, crash/open-hat swell on beat `4&`, or kick dropout ("breath bar") before phrase 1. | Hi-hat decay/openness scales smoothly with metric hierarchy (`beat 1: 0.05s`, `offbeat &: 0.09s`, `bar-4/8 lift: 0.32s open` choked cleanly on next bar's beat 1). | Räsänen 2015, Sioros 2014 |

### 3.3 Euterpea `Player` & `PhraseAttribute` Semantics (`Euterpea2` & `HSoM`)
From `Euterpea/Music.lhs`, `Euterpea/IO/MIDI/MEvent.lhs`, and `HSoM/Performance.lhs`:
- A composable **`Player`** (`MkPlayer { playNote, interpPhrase }`) decouples score structure from performance interpretation via `PhraseAttribute`:
  - **`Tmp` (`Ritardando x`, `Accelerando x`):** Exact quadratic time warp (`MEvent.lhs:86-92`): with $r = \pm x / D$ and $\Delta t = t - t_0$:
    $$t' = (1 + \Delta t \cdot r)\Delta t + t_0, \qquad d' = (1 + (2\Delta t + d)r)\,d, \qquad D' = (1 \pm x)D$$
  - **`Dyn` (`Crescendo x`, `Diminuendo x`, `Accent x`, `StdLoudness PPP..FFF`):** Linear gain ramp $v' = (1 \pm (t - t_0)\frac{x}{D}) v$ and standard dynamic ladder (`PPP=40` to `FFF=120`).
  - **`Art` (`Staccato x`, `Legato x`, `Slurred x`, `Tenuto`, `Marcato`, `Breath`):** Scales sounding note duration (`Staccato 0.5`, `Legato 1.05`, `Slurred` scales every note except the final onset in a phrase).
  - **`Orn` (`Trill`, `Mordent`, `InvMordent`, `Turn`, `GraceNote`, `ArpeggioUp/Down`):** Notably **unimplemented in stock Euterpea2** (`MEvent.lhs:119`: `Orn _ -> pfd`) — BachBit v2 should expand these directly into sub-beat expressive event micro-sequences (e.g., 30–50 ms acciaccatura grace note stealing onset from main note or preceding beat, 10–14 Hz diatonic trill, 3-note mordent, and 15–35 ms rolled chord arpeggios)!

---

## 4. BachBit v2 MoonBit 1.0 RC1 Performance Engine Architecture

To eliminate robotic playback without breaking BachBit's deterministic, zero-alloc audio-thread guarantees, insert a pure, deterministic **Performance Compilation Pass** between `compile_wzr_to_score()` and `render_score()` (plus persistent voice pools + MPE evaluation inside `src/engine`), organized into **three cohesive MoonBit 1.0 RC1 modules**:

### Module 1: `hoskinson/bachbit/perf_rules` — KTH Expressive Rule Pipeline & Polyphonic Sync
- **Responsibility:** Transforms nominal `ScoreV3` events into phrase-aware, tonally expressive events using the KTH rule system and `SyncOnMel` polyphonic synchronization.
- **Key Types & Functions (MoonBit 1.0 RC1):**
  ```moonbit
  ///|
  #derive(Debug, Eq)
  pub(all) struct KthRuleWeights {
    phrase_arch_k : Double        // default 1.2 (level 5 & 6)
    final_ritard_k : Double       // default 1.0 (q = 3 runner model)
    melodic_charge_k : Double     // default 0.8
    harmonic_charge_k : Double    // default 0.8
    high_loud_k : Double          // default 0.7 (compressed sqrt mode)
    duration_contrast_k : Double  // default 0.7
    punctuation_k : Double        // default 0.9
    leap_art_k : Double           // default 0.7
  }

  ///|
  #derive(Debug, Eq)
  pub(all) struct PhraseSpan {
    start_cycle : Double
    end_cycle : Double
    level : Int                   // 4=section, 5=phrase, 6=subphrase, 7=motive
    turn_frac : Double            // 0.3..0.65 arch peak
  }

  ///|
  pub fn melodic_charge(pc_from_chord_root : Int) -> Double
  pub fn harmonic_charge(chord_root_from_tonic : Int, is_minor : Bool, is_dim : Bool) -> Double
  pub fn runner_ritard_time(x_norm : Double, k : Double, q? : Double = 3.0) -> Double
  pub fn build_sync_melody(events : Array[EventV3]) -> Array[SyncAnchor]
  pub fn apply_kth_palette(score : ScoreV3, phrases : Array[PhraseSpan], weights : KthRuleWeights) -> ScoreV3
  ```
- **Invariants:** Total phrase duration normalized (`NORMALIZE-DR`) unless `final_ritard_k > 0`; all warped onset times remain monotonic per voice; `SyncOnMel` snaps simultaneous chord/counterpoint onsets within `±0.5 ms` (or intentional rolled-chord spread).

### Module 2: `hoskinson/bachbit/groove` — Non-Isochronous Groove Grid, $1/f^\beta$ Humanizer & Turnaround Fills
- **Responsibility:** Applies genre-authentic systematic timing grids, tempo-dependent ensemble swing, pink-noise ($1/f$) timing/velocity drift, metric accent hierarchies, ghost notes, and automatic 4/8-bar phrase turnaround fills across multi-loop playback (so loop 2 ≠ loop 1!).
- **Key Types & Functions (MoonBit 1.0 RC1):**
  ```moonbit
  ///|
  #derive(Debug, Eq)
  pub(all) enum GrooveStyle {
    Straight
    JazzSwing(ride_k~ : Double, solo_lag_k~ : Double)
    FunkPocket(snare_layback_ms~ : Double, ghost_prob~ : Double)
    DillaDrunk(hat_push_ms~ : Double, snare_drag_ms~ : Double, kick_shift_ms~ : Double)
    SambaBahia(anticipation_ms~ : Double)
    AfroCubanTernary(sfl_ratios~ : (Double, Double, Double))
  }

  ///|
  /// Deterministic Voss-McCartney 8-octave 1/f pink-noise generator (replaces white hash_rational)
  pub struct PinkHumanizer {
    priv octaves : FixedArray[Double]
    priv mut counter : UInt64
    priv mut seed : UInt64
  }

  ///|
  pub fn jazz_swing_ratio_drums(bpm : Double) -> Double // clamp(4.9396 - 0.0124 * bpm, 1.0, 3.6)
  pub fn jazz_swing_ratio_solo(bpm : Double) -> Double  // clamp(2.0483 - 0.0031 * bpm, 1.0, 2.2)
  pub fn PinkHumanizer::next_correlated(self : PinkHumanizer, sigma : Double) -> Double
  pub fn apply_groove_and_fills(score : ScoreV3, style : GrooveStyle, loops : Int, seed : UInt64) -> Array[EventV3]
  ```
- **Key Design Wins:**
  - Unrolls `n_loops` *before* micro-evolution so bars 4, 8, 12, 16 get distinct turnaround fills (ghost pickups, open-hat lifts, tom fills, beat-4 breath cutouts) and 2-bar hi-hat amplitude/openness waves (Räsänen 2015).
  - Expands velocity dynamic range from BachBit's crushed `[0.55, 1.0]` to expressive `[0.18, 1.0]` (~15 dB) with metric hierarchy (`1 > 3 > 2,4 > 8ths > ghost 16ths`).
  - Caps $1/f$ timing jitter conservatively (`σ <= 6–10 ms` tight pocket, respecting Datseris 2019 & Senn 2016!).

### Module 3: `hoskinson/bachbit/articulation` — Composable Euterpea `Player`, Ornaments & Continuous Voice Expression
- **Responsibility:** Evaluates `PhraseAttribute` modifiers (`Ritardando`, `Accelerando`, `Crescendo`, `Diminuendo`, `Legato`, `Staccato`, `Slurred`, `Marcato`, `Trill`, `Mordent`, `GraceNote`, `ArpeggioRoll`), generates delayed vibrato & pitch-glide `AutoCurve`s (`mpe_bend`, `cutoff_hz`), and wires persistent per-track drum/modal voices plus velocity-to-timbre mapping into `src/engine`.
- **Key Types & Functions (MoonBit 1.0 RC1):**
  ```moonbit
  ///|
  #derive(Debug, Eq)
  pub(all) enum PhraseAttr {
    Crescendo(Double)
    Diminuendo(Double)
    Ritardando(Double)
    Accelerando(Double)
    Legato(Double)
    Staccato(Double)
    Slurred(Double)
    Trill(semitones~ : Int, rate_hz~ : Double)
    Mordent(semitones~ : Int)
    GraceNote(semitones~ : Int, dur_ms~ : Double)
    ArpeggioRoll(spread_ms~ : Double, upward~ : Bool)
    Vibrato(delay_ms~ : Double, depth_cents~ : Double, rate_hz~ : Double)
    PitchGlide(from_semitones~ : Double, time_ms~ : Double)
  }

  ///|
  pub(open) trait ExpressivePlayer {
    fn interpret_phrase(Self, attrs : Array[PhraseAttr], events : Array[EventV3]) -> Array[EventV3]
    fn velocity_to_timbre(Self, ev : EventV3) -> EventV3
  }
  ```
- **Required Engine Coupling (`src/engine/engine.mbt` v2 upgrade):**
  1. **Persistent per-track drum & modal resonator pool** (re-triggering existing `Kick808`, `Snare909`, `HiHatMetal`, `Clap909`, `ModalBank` instances instead of cold `::new()` per hit) — instantly eliminates machine-gun drums!
  2. **Live evaluation of `EventV3.automation` & `mpe_bend`/`mpe_slide`** at control rate (every 16–32 samples) so delayed vibrato (`ioi > 350 ms`, `delay 0..600 ms`, `depth 15..28 cents`), pitch scoop/portamento, and within-note crescendo swells breathe organically!
  3. **Velocity-to-Timbre Mapping:** Map velocity continuously onto filter cutoff (`+1.5` octaves on accents), mallet `hardness` (`0.25..0.92`), waveguide `pluck_pos` (`0.12..0.42`) & `brightness`, FM modulation index, and snare `snappy`/kick `drive`!
  4. **DSL Surface Extensions (`src/dsl/schema.mbt`):** Add concise chain controls `.groove("jazz"|"funk"|"dilla"|"samba"|"afro")`, `.swing(r)`, `.nudge(ms)`, `.humanize(amount)`, `.velocity(pat)`, `.legato(r)`/`.staccato(r)`, `.vibrato(depth, delay)`, `.glide(ms)`, `.orn("trill"|"mordent"|"grace")`, `.phrase(k)`, `.ritard(k)`, `.fills(every_bars)`.
