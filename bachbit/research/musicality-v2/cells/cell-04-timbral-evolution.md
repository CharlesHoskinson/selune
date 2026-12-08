# Cell 04 Research Report: Living Timbral Evolution, Continuous Modulation & MPE

> **Mission:** Diagnose why BachBit's synthesized music currently sounds static, repetitive, and mechanical, and synthesize SOTA continuous modulation, organic drift, MPE, and macro-automation architectures into a concrete MoonBit 1.0 RC1 v2 upgrade blueprint for `hoskinson/bachbit/synth` and `hoskinson/bachbit/engine`.
> **Sources:** 16 verified primary sources archived in `cell-04-sources.tsv` (CCRMA Stanford FM, Euterpea2 HSoM Part II, Surge XT + SST Basic Blocks, Vital, SuperCollider, Faust, VCV Rack, MIDI 2.0).

---

## 1. Exact Audit of BachBit (`src/synth` + `src/engine` + `examples/*.wzr`)

Inspecting `/home/charl/code/bachbit/src/engine/engine.mbt`, `src/score/pkg.generated.mbti`, `src/synth/pkg.generated.mbti`, and `examples/{bachbit-prelude,moonlight-drive}.wzr` reveals **seven concrete mechanisms** causing BachBit's output to sound like static MIDI/chiptune presets:

| # | Root Cause of Mechanical Sound | Exact Codebase Evidence | Perceptual Symptom |
|---|---|---|---|
| **1** | **Dead `ScoreV3::AutoCurve` (Zero Multi-Bar Automation)** | `score/pkg.generated.mbti:105-116` defines `AutoCurve` + `AutoBreakpoint` (`eval_at`), yet `compile_wzr_to_score` (`engine.mbt:241-293`) emits zero curves and `render_score` (`engine.mbt:955-1066`) never evaluates one. | Every bar 1..16 has identical frozen `lpf`, `resonance`, `fm`, `detune`, `gain`, `pan`. Composers must fake sweeps by duplicating tracks (`moonlight-drive.wzr:27-28`: `pad_intro` `.lpf(1600)` hard-jumping to `chords_drop` `.lpf(3200)`). |
| **2** | **Frozen Constant Note Pitch (Dead `MpeRouter`/`MpeVoiceMod`)** | `engine.mbt:966,969,971` passes immutable `v.freq_hz` to `osc.tick`, `ss.tick_stereo`, `fm.tick`. `MpeRouter` and `MpeVoiceMod` in `src/synth` are never instantiated. | Laser-flat pitch from onset to release: zero delayed vibrato, zero pitch scoop/attack transient, zero portamento/glide, zero per-note pitch bend, CC74 slide, or aftertouch. |
| **3** | **Zero LFOs, Zero MSEGs, Zero 1/f/Perlin Drift** | `ActiveVoice` (`engine.mbt:460-476`) holds only one `AdsrEnv`. `PolyBlepPulse(ev.pw)` (`engine.mbt:571`) freezes duty cycle forever; filter cutoff is shackled to `v.base_cutoff * (0.65 + 0.95 * env_amp)` (`engine.mbt:1026`). | Held notes and pads turn into static buzzers after attack/decay; no PWM breathing, no polyrhythmic filter sweeps, no slow stereo pan/detune drift, less than 1.3 octaves of filter travel. |
| **4** | **Static 2-Op FM Index (No Dynamic Bessel Trajectory)** | `spawn_voice` (`engine.mbt:588-595`) wires only `op 1 -> op 0` at constant `amount=idx` with zero FM-index envelope or velocity scaling. | Sounds like a static OPL2/chiptune tone instead of acoustic brass, Rhodes, or bell evolution where high-order Bessel sidebands bloom on attack and decay into a warm fundamental. |
| **5** | **Dead `WavetableBank` & Zero Spectral Morphing** | `ActiveVoiceKind` (`engine.mbt:438-451`) omits `Wavetable` completely; `WavetableBank` in `src/synth` supports only 1D octave mipmaps with no multi-frame Z-axis morph scanning. | Loses the core modern timbral evolution axis (scanning wavetable frames across phrases/envelopes/LFOs). |
| **6** | **Amplitude-Only Velocity & Zero Keyboard Tracking** | Velocity is compressed to `[0.55, 1.0]` with `±0.07` hash jitter (`engine.mbt:255-259`) and feeds ONLY `env.note_on(velocity)` (`engine.mbt:660`). `base_cutoff` ignores `v.freq_hz`. | Louder notes never get brighter, punchier, or more saturated; high melodies sound muffled relative to bass notes because fixed Hz cutoffs choke upper harmonics. |
| **7** | **Zero Per-Voice Analog Component Tolerance ("Vintage Slop")** | Chord voices (`engine.mbt:304-319`) copy identical `cutoff_hz`, `resonance`, `attack`, `decay`, and `freq_hz` (exact mathematical lock). | Chords lack the subtle per-voice pitch/cutoff/envelope tolerance and slow thermal drift that give Prophet-5, OB-X, and acoustic ensembles warmth and width. |

---

## 2. How Living Synthesis Works: Four Coupled Temporal Timescales

Across psychoacoustics and top production synthesizers (CCRMA/Chowning, Surge XT, Vital, SuperCollider, Faust, Euterpea2, VCV Rack), organic "breathing" timbre arises from **simultaneous, non-locking modulation across four timescales**:

### 2.1 Micro & Transient Timescale (0.5–50 ms): Dynamic Spectral Attack
- **Chowning / CCRMA Dynamic FM Index (`ccrma-fm-guide.md`):** *"Most real sounds seem to change over the course of a note, and most of this change is spectral."* Driving FM modulation index with an independent envelope (`indf`, e.g., brass ramp `[0 -> 1.0 -> 0.6 -> 0.5 -> 0]` at `1:1` ratio; woodwind at `1:3`; bell exponential decay) sweeps Bessel sideband bandwidth continuously (`BW ≈ 2 * fm * (index + 1)` via Carson's Rule), capped at `(sr/2 - fc) / fm` to prevent aliasing.
- **Faust `en.dx7envelope(R1..R4, L1..L4, t)` (`faust-envelopes.md`):** Real FM operators need 4-rate/4-level breakpoint envelopes (distinct initial transient spike `L1`, body plateau `L2`, sustain `L3`, release floor `L4`) rather than a single ADSR shared with amplitude.
- **Velocity-to-Timbre & Keytracking (`surge-mod-source.h`):** Surge exposes `ms_velocity`, `ms_releasevelocity`, and `ms_keytrack` as first-class bipolar modulation sources so harder strikes simultaneously shorten attack time (`attack * (1 - 0.5*vel)`), open filter cutoff (+1–3 octaves), raise FM index, and increase ADAA drive, while `keytrack` scales filter cutoff proportionally to `freq_hz / C4` (e.g., 50%–100% tracking).

### 2.2 Note Timescale (50 ms–4 s): Delayed Vibrato, MSEGs, Chaos & Thermal Drift
- **Enveloped LFOs (`surge-lfo.cpp`, `vital-synth-lfo.cpp`):** Both Surge XT (`lfoeg_delay -> attack -> hold -> decay -> sustain -> release`) and Vital (`delay_time`, `fade_amplitude`, `stereo_phase ±0.5`, half-life smoothing) wrap every LFO in a delay + fade-in envelope. Human string/wind/vocal vibrato NEVER starts on sample 0—it blooms 250–600 ms after note onset at 4.8–6.2 Hz with slight rate/depth irregularity.
- **MSEG Breakpoint Envelopes (`surge-mseg.cpp`, `sc-env.md`):** SuperCollider `Env` (`levels`, `times`, per-segment `curves`: `lin`, `exp`, `sin`, `welch`, numeric curvature; `loopNode` + `releaseNode`) and Surge XT `MSEGModulationHelper` turn envelopes into arbitrary rhythmic/organic trajectories that loop smoothly while held and exit cleanly on `note_off`.
- **Variance-Normalized Analog Thermal Drift (`sst-drift-lfo.h`):** Surge Synth Team's `DriftLFO` implements an exact Ornstein-Uhlenbeck 1-pole leaky random walk:
  ```
  lastval = lastval * (1 - alpha) + uniform(-1, 1) * alpha
  out = lastval * (1 / sqrt(alpha))   // alpha = 1e-5, m = 316.2278 -> unit RMS invariant!
  ```
  Seeded per voice (`nonzero_init_drift`), applying ±3–8 cents of slow thermal pitch drift and ±2–5% cutoff/PW drift per voice breaks digital phase-lock immediately.
- **Perlin Noise & Stereo Lorenz Chaos (`vital-random-lfo.cpp`, `sc-lfnoise2.md`):** Vital's `RandomLfo` provides Perlin-interpolated drift, sine-interpolated drift, correlated S&H, and a **3-state Lorenz chaotic attractor** (`dx = a(y-x)dt`, `dy = (b-z)x - y dt`, `dz = (xy - cz)dt`) with an initial left-channel perturbation (`state1 -= 0.5*state1`) so L/R modulation trajectories diverge organically into non-repeating stereo shimmer. SuperCollider's `LFNoise2` similarly provides cheap quadratic smooth drift.
- **Per-Voice Analog Component Tolerance ("Vintage/Slop"):** At `note_on`, draw deterministic per-voice static offsets (Gaussian/triangular via 2x `xorshift32`): ±4–10 cents pitch tolerance, ±4–8% filter cutoff tolerance, ±6% envelope timing tolerance, and ±5% pan micro-spread.

### 2.3 Phrase Timescale (1–8 Bars): Polyrhythmic LFOs & Expressive MPE / MIDI 2.0
- **Non-Locking Polyrhythmic Free/Synced LFOs (`surge-lfo.cpp`, `vital-synth-lfo.cpp`):** Syncing LFOs to prime/irrational bar divisions (`3/2` bar, `5/4` bar, `7/4` bar, `11/8` bar) or free-running Hz with random initial phase (`phase_rand`) ensures that even a 4-bar chord loop never sounds identical on bars 5–8 or 9–12!
- **MPE & MIDI 2.0 Per-Note Expression (`midi2-spec.md`, `vcv-voltage-standards.md`):** Per-note continuous Pitch Bend (glissando/slides/micro-intonation), CC74 Timbre Y (wavetable morph / filter cutoff / FM index), and Pressure Z (vibrato depth / resonance / saturation drive) smoothed via Faust-style asymmetric slew limiting (`si.lag_ud(up_tau, down_tau)` in `faust-signals.md`) allow algorithmic phrase-contour curves to "perform" notes like a human soloist.
- **VCV Normalized CV & Audio-Rate Modulation (`vcv-voltage-standards.md`):** Treating all modulation sources on a uniform normalized scale (`[-1, 1]` bipolar LFOs/drift, `[0, 1]` unipolar envelopes/velocity/MPE Y/Z, octaves/semitones for 1V/oct pitch & filter cutoff) allows any modulator—including audio-rate oscillators—to patch cleanly into pitch, cutoff, resonance, PW, wavetable frame, unison detune, or pan.

### 2.4 Macro Timescale (8–64 Bars): Continuous Structural Arcs
- **SuperCollider `Pseg` (`sc-pseg.md`) & Euterpea2 Multi-Rate `SigFun` (`euterpea-types.hs`, `euterpea-basic-sigfuns.lhs`):**
  - Euterpea2 separates **`AudRate`** (`AudSF`, 44.1/48 kHz) from **`CtrRate`** (`CtrSF`, ~1/16 to 1/10 audio rate) with typed signal arrows (`envLineSeg`, `envExponSeg`, `osc_ >>> readFromTableiA`), eliminating redundant per-sample transcendental recalculations while keeping modulation click-free via linear ramp interpolation across control blocks.
  - SuperCollider's **`Pseg(levels, durs, curves)`** evaluates continuous breakpoint envelopes across *musical cycles/bars* orthogonally to note rhythms—driving 16-to-64-bar filter openings, wavetable journeys, unison bloom, FM index swells, reverb wet expansion, and dynamic crescendo/diminuendo without duplicating tracks!

---

## 3. Concrete MoonBit 1.0 RC1 (`bachbit` v2) Modulation & Automation Blueprint

### 3.1 Architecture: Two-Tier Zero-Allocation Modulation (`CtrRate` Block + `AudRate` Linear Ramp)
Following Euterpea2 (`AudSF`/`CtrSF`), Surge XT (`BLOCK_SIZE`), and Vital (`processControlRate` + linear ramp to audio rate), evaluate all modulation sources once per **16-sample control sub-block** (~3 kHz at 48 kHz) and linearly interpolate target parameters across the 16 samples. This keeps hot loops **100% heap-free (`FixedArray[Double]`)** and adds **< 4% CPU overhead**.

### 3.2 Core MoonBit 1.0 RC1 Primitives to Add in `src/synth/`
```moonbit
///|
#derive(Debug, Eq)
pub(all) enum ModSource {
  EnvAmp
  EnvFilter       // Dedicated independent filter / timbre ADSR or MSEG
  EnvFm           // Dedicated 4-stage DX7-style FM index envelope
  EnvPitch        // Attack pitch transient / scoop / glide envelope
  Lfo(Int)        // 0..3: per-voice or global tempo-synced / free LFO (with delay+fade)
  Drift           // Variance-normalized Ornstein-Uhlenbeck thermal walk
  ChaosL          // Vital-style stereo Lorenz attractor (L)
  ChaosR          // Vital-style stereo Lorenz attractor (R)
  Velocity        // [0, 1] per-note strike intensity
  KeyTrack        // (midi_note - 60.0) / 60.0 bipolar keyboard tracking
  MpePitch        // Per-note MPE pitch bend (semitones)
  MpeSlide        // Per-note CC74 Y-axis timbre [0, 1]
  MpePressure     // Per-note Z-axis aftertouch [0, 1]
  VoiceRandom     // Per-voice static analog component tolerance [-1, 1]
  Macro(Int)      // 0..7: bar-level ScoreV3::AutoCurve macro signals [0, 1]
}

///|
#derive(Debug, Eq)
pub(all) enum ModTarget {
  PitchCents      // Vibrato, pitch envelope, thermal drift, MPE bend
  CutoffOctaves   // Exponential octave shift on filter cutoff (musical 1V/oct!)
  Resonance       // Filter Q breathing
  PulseWidth      // Live PWM animation
  WavetablePos    // 2D wavetable frame scan [0, 1]
  FmIndex         // Dynamic Bessel sideband sweep (Chowning)
  SupersawDetune  // Unison shimmer breathing
  Drive           // Dynamic ADAA saturation warmth
  Pan             // Slow stereo motion / Lorenz spatial drift
  GainDb          // Tremolo & phrase crescendo
}

///|
pub(all) struct ModSlot {
  source : ModSource
  target : ModTarget
  depth : Double          // Bipolar modulation depth
  via_source : ModSource? // Optional depth modulator (e.g. MpePressure -> Vibrato depth!)
}
```

### 3.3 Five High-Leverage Modules to Implement in Wave 5
1. **`src/synth/mod_lfo.mbt` — Organic LFO, Perlin, Lorenz Chaos & Analog `DriftLfo`:**
   - `Lfo`: Sine, Triangle, Saw, Square, SmoothS&H, Perlin, with `delay_sec`, `fade_in_sec`, `phase_rand`, `tempo_sync_cycles` (supporting polyrhythmic `1.5`, `1.25`, `2.5`, `3.5` bar ratios!), and stereo phase offset.
   - `DriftLfo`: Surge SST Ornstein-Uhlenbeck walk (`alpha`, `1/sqrt(alpha)` normalization) + Vital `LorenzChaos` stereo 3-ODE attractor.
   - `VoiceAnalogSlop`: Deterministic per-voice tolerances (`pitch_cents`, `cutoff_mul`, `env_time_mul`, `pan_offset`) controlled by a single `vintage` knob (`0.0..1.0`).
2. **`src/synth/mseg.mbt` — Multi-Stage Breakpoint Envelope (`MsegEnv`):**
   - `FixedArray[MsegNode]` (up to 16 nodes: `time_sec`, `level`, `curve_tension`), optional `loop_start`/`loop_end`/`release_node` (SuperCollider `Env` / Faust `dx7envelope` parity), zero-alloc `tick(sr)`.
3. **`src/synth/mod_matrix.mbt` — Allocation-Free 16-Slot `ModMatrix` + `AsymSlew`:**
   - Fixed 16-slot routing array evaluating `source * depth * via_scale` every 16 frames with Faust-style asymmetric slew (`AsymSlew(up_tau, down_tau)`) and exponential `pow(2.0, octaves)` mapping for pitch and cutoff.
4. **`src/synth/wavetable.mbt` Extension — 2D Morphing `WavetableSet`:**
   - Stack `F` octave-mipmapped `WavetableBank` frames (`4..16` spectral frames, e.g., Warm Sine -> Hollow Formant -> Brass Saw -> Glassy Bell) with smooth `morph_pos in [0, 1]` driven by `EnvFilter` + `Lfo` + `Macro` + `MpeSlide`!
5. **`src/engine/engine.mbt` & DSL Integration — Wiring `ScoreV3::AutoCurve`, Musical Defaults & Expressive Voice Engine:**
   - **Wire `ScoreV3::AutoCurve` end-to-end:** Evaluate track-level and global `AutoCurve`s at exact `cycle_pos` every control block to drive `Macro(0..7)` and direct parameter curves (`lpf`, `resonance`, `fm`, `detune`, `wt_pos`, `gain`, `pan`, `room`).
   - **Wire `Wavetable` & `MpeVoiceMod` in `ActiveVoice`:** Add `ActiveVoiceKind::Wavetable`, per-voice `MpeVoiceMod` (synthesizing expressive per-note pitch slides, delayed vibrato, and phrase pressure swells), dedicated `env_filter` & `env_fm`, `DriftLfo`, and `VoiceAnalogSlop`.
   - **Musical Default Patches (Zero Boilerplate):** Even if a user only writes `.s("supersaw").lpf(1800)`, enable subtle tasteful musical defaults automatically (`vintage(0.25)`, `keytrack(0.45)`, `vel_to_lpf(0.8 oct)`, `vel_to_fm(0.6)`, `fm_env_decay` on TZFM, gentle 0.15 Hz thermal drift on pads, and 450 ms delayed vibrato on sustained leads!).
   - **Expressive DSL Sugar:** Support bar-spanning `Pseg`-style curves directly in `.wzr`:
     `.lpf(curve(400, 3800, 16, "exp"))`, `.wt(lfo(0.25, 0.0, 1.0))`, `.vibrato(rate=5.5, depth=22, delay=0.35)`, `.vintage(0.4)`, `.glide(0.06)`, `.keytrack(0.6)`, `.fm_env(0.005, 0.22, 0.15, 0.3)`.

---

## 4. Verification & Musicality Acceptance Metrics (For Wave 5 QA)

To guarantee objectively measurable "living timbre" rather than subjective hand-waving, pair the v2 implementation with deterministic DSP QA assertions in `src/verify_qa/`:
1. **Sustained Intra-Note Spectral Flux > 0:** Measure short-time spectral centroid shift across `[0.1s, 1.5s]` of a held TZFM/supersaw/wavetable note; require centroid modulation span >= 150 Hz (vs ~0 Hz today).
2. **Multi-Bar Macro Evolution Variance > 0:** Compare bar-averaged spectral centroid and RMS across bars 1..16 on songs using `AutoCurve`/polyrhythmic LFOs; require non-zero macro arc correlation (`R^2 > 0.7` with target `AutoCurve`).
3. **Per-Voice Chord Decorrelation:** On a 4-note chord with `vintage > 0`, verify inter-voice instantaneous frequency and cutoff variance are strictly positive yet bounded within `±15 cents` / `±10%`.
4. **Hard Real-Time Safety:** Zero heap allocations in the 16-sample control/audio render loop, strictly finite IEEE-754 output across extreme modulation depths, and bit-exact cross-target determinism (`native` == `js` SHA-256).
