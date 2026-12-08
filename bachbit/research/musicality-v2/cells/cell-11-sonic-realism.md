# Cell 11 Research: Sonic Realism — Physical Body Resonators, Transients & Studio Record Craft

## 1. Executive Diagnosis: Why BachBit Currently Sounds "Plastic" and Mechanical

Auditing `/home/charl/code/bachbit` across `src/physical/`, `src/synth/`, `src/fx/`, `src/engine/engine.mbt`, and `src/runtime/session.mbt` reveals a striking paradox: BachBit already contains strong low-level DSP building blocks (`WaveguideString`, `ModalBank`, `Kick808`/`Snare909`, `Supersaw`, `TzfmSynth`, `AdaaTanh`, `HadamardFdnReverb`, `PartitionedConvolver`, `BbdChorus`, `MpeRouter`), yet its rendered audio sounds synthetic, flat, and toy-like for **nine concrete architectural and DSP reasons**:

| # | BachBit Evidence | Acoustic Defect | Psychoacoustic Consequence |
|---|---|---|---|
| **D1** | `src/physical/waveguide.mbt:284-324`; `src/engine/engine.mbt:597-603` | **Naked string without body resonator:** `WaveguideString::tick()` outputs raw string displacement `self.ap_y1` directly; `PartitionedConvolver` (`src/fx/convolver.mbt`) is never wired into `engine.mbt`. | Strings sound like a piezo pickup or stretched rubber band—missing the wooden air cavity ($A_0$), top-plate dipole ($T_1$), and bridge hill (2–3 kHz) that define guitar, cello, and piano warmth. |
| **D2** | `src/physical/waveguide.mbt:203-262`; `src/physical/modal.mbt:206-248` | **Generic, non-tactile exciters:** Pluck uses a single 1-pole lowpassed white-noise burst; `ModalBank::strike()` uses a fixed hardness (`0.7` in `engine.mbt:613`) raised cosine; zero bowed friction, breath chiff, plectrum pre-damp click, or felt hammer mechanical thump. | Every attack lacks physical articulation cues—our auditory cortex classifies instrument realism within the first **15–40 ms** transient window. |
| **D3** | `src/engine/engine.mbt:598-601`; `src/physical/waveguide.mbt:90` | **Zero dispersion, zero coupled strings, zero sympathetic resonance:** `engine.mbt` never calls `wg.set_dispersion(...)`, hardcodes `brightness=0.75, damping=0.996` independent of velocity/pitch, uses a single string per voice, and has no shared sympathetic string bus. | Perfectly harmonic single-stage exponential decay sounds electronic; acoustic pianos/strings have inharmonic stiffness stretch, coupled two-stage "attack + beating aftersound" decay, and sympathetic halo when chords overlap. |
| **D4** | `src/engine/engine.mbt:616-641` | **Per-event drum re-instantiation destroys persistent resonators:** `drums.mbt` carefully preserves resonator state across hits (`Kick808::trigger`, `Snare909::trigger`), yet `spawn_voice()` calls `Kick808::new()`/`Snare909::new()` on every hit! | Every drum hit starts from zeroed state with identical phase—causing the sterile "machine-gun" effect and throwing away analog self-FM continuity. |
| **D5** | `src/engine/engine.mbt:561-596, 965-1039`; `src/synth/osc.mbt:116-187` | **Clinically locked pitch & static timbre:** `Oscillator` and `TzfmSynth` hold mathematically frozen `freq_hz` and static FM index (`engine.mbt:591-594`, no FM-index decay envelope); no micro-pitch drift, no delayed vibrato, no portamento, and `MpeRouter`/`WavetableOsc`/`BbdChorus` are completely unused in `engine.mbt`. | Fixed-index FM sounds buzzy throughout sustain; dead-flat oscillators lack analog VCO drift and vocal/string expressiveness; velocity only scales volume and linear cutoff (`0.65 + 0.95 * env_amp`), not timbral density or attack slope. |
| **D6** | `src/engine/engine.mbt:666-667, 965-997`; `src/physical/modal.mbt:250-262` | **Correlated mono voices + flat pan-pot:** Every voice except `Supersaw` emits identical mono `(x, x)` placed with a gain-only pan pot; `ModalBank` sums all 16 modes to mono instead of odd/even spatial stereo. | Flat 2D "cardboard cutout" soundstage; real acoustic instruments radiate different modes and early reflections to left vs. right ears (ITD + frequency-dependent decorrelation). |
| **D7** | `src/fx/reverb.mbt:135-177`; `src/engine/engine.mbt:741-749` | **No Early Reflections (ER) stage before FDN tail:** `HadamardFdnReverb` jumps directly from a single pre-delay + 4 allpass diffusers into 22.6–67.7 ms prime tank delays. | Instruments sound either "bone-dry in a vacuum" or "drowned in distant wash"—missing the 4–35 ms stereo room cues that convey studio proximity and physical size. |
| **D8** | `src/fx/mastering.mbt:11-94`; `src/engine/engine.mbt:805-815` | **Memoryless symmetric saturation & sterile digital silence:** `AdaaSaturator` uses pure symmetric `tanh` (odd harmonics only), with zero low-end head bump, zero HF tape loss, zero wow/flutter drift, and zero tactile room/tape air floor. | Mixes lack analog glue, 2nd-harmonic warmth, HF transient rounding, and the subtle living noise floor that binds acoustic and electronic layers into a studio record. |
| **D9** | `src/runtime/session.mbt:178-334` | **Bypassed DSP in live WZR3 runtime:** `RenderSession::render_block()` evaluates naive un-antialiased saw/square/triangle/sine waves (`eval_waveform`, L178-202) with linear trapezoidal envelopes, zero filters, and zero FX! | Any caller rendering via `src/runtime` hears raw 1980s chiptune beeps regardless of `src/physical`, `src/synth`, or `src/fx`. |

---

## 2. Physical Modeling & Acoustic Realism — Synthesis of SOTA Research

### 2.1 Excitation Transients: The First 30 Milliseconds Sell Realism
Perceptual studies and production physical-modeling engines agree that **excitation microstructure** distinguishes living acoustic instruments from sterile synths:
- **Plectrum Pre-Damping & Release Click (Mutable Instruments *Elements*):** In Émilie Gillet's `elements/dsp/exciter.cc:180-207`, `ProcessPlectrum` does *not* fire an instant noise burst. On note-on it injects a small negative pre-displacement (`-amp * (0.05 + 0.2 * signature)`) while **ramping string damping upward** during a short `plectrum_delay_` (64–4160 samples, modeling the pick pressing and flexing the string before slipping off), then fires the positive release impulse as damping drops. *Elements* also includes `ProcessParticles` (stochastic bouncing grain clusters, L209-252) and `ProcessFlow` (turbulent air/bow stick-slip noise, L254-270) passed through a velocity/timbre-controlled SVF (`L67-82`).
- **Nonlinear Piano Hammer & Mechanical Action (Smith CCRMA & Modartt Pianoteq):** Julius O. Smith (`Piano_Hammer_Modeling.html`) models a felt hammer striking a string as a mass $m$ in parallel with a damped spring $(\mu + k/s)$, yielding a 2nd-order scattering impedance $R_h(s) = (\mu s^2 + k s)/(s^2 + (\mu/m)s + k/m)$ with nonlinear felt compression force $F \propto \Delta y^p$ ($p \approx 2.2\text{–}3.5$). Harder strikes compress felt faster, shortening contact time $T_c \propto v^{-1/5}$ and dramatically boosting high partials, while pianissimo strikes act like a lowpass filter. Modartt *Pianoteq* (`pianoteq_features`) pairs continuous hammer hardness and felt-mute (*Celeste* pedal) modeling with subtle mechanical **keybed thump, hammer-shank impact, and damper-lift/key-release noise**—critical cues in intimate felt piano records.
- **Bow Rosin Stick-Slip & Breath Chiff (Smith CCRMA & Perry Cook STK):** In `Digital_Waveguide_Bowed_String.html`, bow-string interaction is a nonlinear two-port scattering junction governed by differential velocity $\Delta v = v_{\text{bow}} - v_{\text{string}}$ and a hysteresis friction curve $\rho(\Delta v)$ plus rosin micro-roughness noise. In Cook & Scavone's STK `Flute.cpp:47-53,89-90`, realistic wind articulation emerges from a coupled jet delay (`jetRatio_ = 0.32`), cubic jet nonlinearity, breath pressure attack envelope, and **15% broadband breath turbulence (`noiseGain_ = 0.15`)** plus gentle 5.9 Hz breath vibrato—producing the unmistakable onset "chiff" before stable bore oscillation locks in.

### 2.2 Body Resonators & Commuted Synthesis: Turning Wire into Wood
A bare vibrating string radiates negligible acoustic power; the wooden body is both an impedance transformer and a complex resonant filter (`Commuted_Synthesis.html`, `Piano_Synthesis.html`):
- **Commuted Synthesis (Smith & Karjalainen; Cook STK `Mandolin.cpp`):** Because string and body are approximately LTI, commuting the body impulse response *ahead* of the string lets a single short minimum-phase exponentially windowed body IR (`mand1..12.raw` in STK `Mandolin.cpp:42-53`, scaled via playback rate for `BodySize`, L97-103) serve as the string's excitation table at near-zero CPU cost.
- **Parallel Modal Body Filter + Odd/Even Stereo Split (Mutable Instruments *Rings*):** When continuous excitation (bowing, blowing, sympathetic coupling, or live synth input) passes through a body, commuted tables cannot be pre-baked—instead, a shared **post-string modal body resonator** models the instrument's dominant wood/cavity resonances (e.g., 8–16 parallel 2-pole SVFs for guitar/cello/piano soundboard: Helmholtz air resonance $A_0$, main top-plate monopole $T_1$, back-plate dipole, and 2–3 kHz bridge hill). In `rings/dsp/resonator.cc:101-119`, Gillet splits **odd and even modes into separate stereo outputs (`odd -> L`, `even -> R`)** weighted by a spatial `CosineOscillator(position)`, instantly transforming a mono resonator into a lush, physically coherent 3D wooden object!

### 2.3 Coupled Strings, Stiffness Inharmonicity & Sympathetic Resonance
Three string-physics phenomena separate living acoustic instruments from synthetic Karplus-Strong:
1. **Two-Stage Decay via Coupled Unison Strings / Dual Polarizations (`Coupled_Strings.html`, STK `Mandolin.cpp:56,115-116`):** Summing two detuned strings gives beating, but **coupling them through a finite bridge impedance** (vertical + horizontal polarizations, or 2–3 slightly mistuned unison strings per piano key) transfers energy between fast-decaying in-phase (vertical) motion and slow-decaying out-of-phase (horizontal) motion, creating the iconic acoustic **strong initial attack followed by a long singing aftersound** (Weinreich 1977).
2. **Stiffness Dispersion & Curved-Bridge Nonlinearity (`Stiff_Piano_Strings.html`, `rings/dsp/string.cc:145-189`):** Real steel/wound strings stretch overtones as $f_n = n f_0 \sqrt{1 + B n^2}$, requiring 35–60 cents of octave stretch across a grand piano compass (35 cents Kurzweil PC88, 45 cents Steinway M, 60 cents Steinway D). In `rings/dsp/string.cc:150-187`, Gillet combines an allpass stretch filter (`ap_gain = -0.618 * d / (0.15 + |d|)`) with an **asymmetric curved-bridge nonlinearity** (`curved_bridge_` modulating delay length on loud peaks -> subtle sitar/acoustic-pluck pitch flare on attack!) and filtered dispersion noise.
3. **Sympathetic String Halo (`rings/dsp/part.cc:83-99`, `pianoteq_features:58`):** When sustain pedal is pressed or chords ring on acoustic harp/piano/cello, undamped neighboring strings absorb bridge energy at shared overtones. *Rings* implements a 7-string sympathetic chord bank with slow mutually prime LFOs (`0.5, 0.4, 0.35, 0.23, 0.211, 0.2, 0.171 Hz`) gently breathing pitch/phase; *Pianoteq* models both full-compass sympathetic resonance and treble rear duplex scale shimmer. Even a lightweight 6–8 string shared **Orbit Sympathetic Bus** fed by `-24 dB` of dry tonal tracks glues harmony into an acoustic living body.

### 2.4 Studio Record Craft: Why Frahm, Arnalds, Hopkins, Richter, Aphex Twin & Autechre Sound Captivating
Combining Ólafur Arnalds' studio breakdown (`sos-olafur-arnalds.md`), Modartt's acoustic staging (`pianoteq_features`), and Jatin Chowdhury's physical tape DSP (`ChowTapeModel`) reveals **five studio-record craft pillars** missing from raw DSP engines:
1. **Contrast of Intimate Close-Miking vs. Wide Ambient Space (`sos-olafur-arnalds.md:132,157,170`):** Arnalds places Coles 4038 ribbons / Neumann KM84s *almost touching the Bechstein piano hammers* (capturing felt thump, key noise, and warm proximity effect) mixed dry and centered, framed against triple-tracked strings in Harpa hall that act as a wide distant blanket. **Depth comes from contrast between dry tactile foreground (with short 6–20 ms early reflections) and lush diffused background—never washing every track in the same generic FDN reverb!**
2. **Physical Tape Cohesion (`chowtape-loss.cpp`, `wow.cpp`, `flutter.cpp`, `hysteresis.cpp`):** Analog tape imparts four synergistic imperfections that cure digital sterility:
   - *Head Bump & Magnetic Loss (`LossFilter.cpp:63-86`):* Low-end resonant peak around 60–110 Hz (`bumpFreq = speed * 0.0254 / (gap * 500)`) paired with physical spacing ($e^{-k d}$), thickness ($(1-e^{-k\delta})/(k\delta)$), and gap ($\text{sinc}(k g / 2)$) high-frequency roll-off that softens brittle 8–16 kHz harmonics.
   - *Stochastic Wow & 3-Harmonic Flutter (`WowProcess.cpp:32`, `FlutterProcess.cpp:17-33`):* Slow stochastic capstan drift (0.3–1.2 Hz randomized by `pow(rand, 1.25)`) + subtle 3-harmonic flutter (`f, 2f, 3f` around 5–10 Hz) keeps sustained pads/pianos perpetually breathing so consecutive notes never phase-lock identically.
   - *Asymmetric Hysteresis Warmth (`HysteresisProcessing.cpp:25-33`):* State-dependent magnetic hysteresis generates gentle even-order (2nd harmonic) and odd-order saturation that glues transients dynamically rather than flatly clipping peaks.
3. **Re-Amped & Dirtied Electronic Percussion (`sos-olafur-arnalds.md:187-193`):** Arnalds tracks Roland Juno-60s with filters rolled low through an RE-201 Space Echo and passes sterile electronic drums through parallel distortion (`Decapitator`), spring/room reverb, or sidechain-filtered buses *"til they come alive and don't sound like techno."* Jon Hopkins and Nils Frahm similarly layer tactile micro-foley (felt clicks, room tone, subtle tape hiss at -62 dBFS) beneath clean synths so silences feel like a real room rather than digital zero.
4. **Expressive Velocity-Coupled Timbre & Micro-Performance:** Wendy Carlos (*Switched-On Bach*), Max Richter, and Aphex Twin (*Drukqs*) never let two identical MIDI pitches sound identical: subtle velocity-to-brightness & velocity-to-attack-slope coupling, pitch-keytracked filter cutoff, 1/f micro-pitch drift ($\pm 2\text{–}6$ cents per voice), delayed vibrato (ramping in after 250–450 ms on sustained leads/strings), and legato pitch glides make electronic voices breathe like acoustic players.
5. **Natural 3D Stereo Imaging (ITD + Mic-Pair Modeling):** Instead of flat mono pan-pots, real studio mixes combine gentle interaural time difference (ITD $0\text{–}0.45\text{ ms}$), frequency-dependent panning (bass mono below 120 Hz, upper partials wider), and dual-mic stereo body extraction (close ribbon + stereo ORTF/AB room pair, mirroring Pianoteq's virtual mic mixer).

---

## 3. Highest-Leverage DSP Upgrades for BachBit (`src/physical`, `src/synth`, `src/fx`, `src/engine`)

### 3.1 Priority Matrix (Acoustic Impact vs. Complexity)
| Rank | Target Package | Upgrade | Solves | Est. LOC / CPU |
|---|---|---|---|---|
| **1** | `src/physical` | **`AcousticBodyResonator` (12-mode odd/even stereo wood/soundboard bank) + `ExciterBank` (Plectrum pre-damp, FeltHammer nonlinear spring, BowFriction, BreathChiff) + `CoupledStringPair` / `SympatheticBus`** | D1, D2, D3, D6 | ~450 LOC; ~28 MACs/sample |
| **2** | `src/synth` + `src/engine` | **`OrganicVoiceMod` (1/f VCO pitch drift, delayed vibrato, portamento, FM-index decay env, velocity->timbre/hardness/dispersion curves) + Persistent Per-Track Drum Pool + ITD/Stereo Mic Panner** | D4, D5, D6 | ~320 LOC; ~12 MACs/voice |
| **3** | `src/fx` | **`EarlyReflections` (8-tap stereo studio/chamber/hall ER matrix 4–38 ms ahead of `HadamardFdnReverb`) + `TapeColorStage` (head-bump biquad, spacing/gap HF shelf, asymmetric ADAA1 even+odd warmth, stochastic wow/flutter, -64 dBFS tactile air floor)** | D7, D8 | ~380 LOC; ~24 MACs/frame |
| **4** | `src/engine` | **Wire existing unused DSP gems:** expose `PartitionedConvolver` (real guitar/piano/room IRs), `BbdChorus` (Juno-style warm pads), `WavetableOsc`, and `GranularCloud` in `spawn_voice()` / `OrbitBus`. | D1, D5 | ~150 LOC |
| **5** | `src/runtime` | **Unify `RenderSession` with `src/engine` voice pipeline** (replace naive `eval_waveform` in `runtime/session.mbt:178-202` with real `@synth`/`@phys`/`@fx` voices or a feature-flagged HQ path). | D9 | ~200 LOC |

### 3.2 Concrete MoonBit 1.0 RC1 Blueprints for the Top 3 Upgrades

#### Upgrade 1 (`src/physical`): `AcousticBodyResonator` + `ExciterBank` + `CoupledStringPair` / `SympatheticBus`
```moonbit
///| src/physical/body.mbt — Stereo odd/even modal acoustic body resonator (Rings + Smith)
#derive(Debug, Eq)
pub(all) enum BodyPreset {
  FeltUprightPiano   // Warm 95 Hz cabinet + 210 Hz soundboard + muted 2.4 kHz felt roll-off
  ConcertGrandBoard  // Deep 72 Hz rim + 140/280/540 Hz spruce modes + 2.8 kHz bridge brilliance
  ClassicalGuitar    // A0 Helmholtz 98 Hz + T1 top 198 Hz + back 245 Hz + cross-dipole 410 Hz
  CelloBody          // A0 64 Hz + B1- 128 Hz + B1+ 175 Hz + 1.8 kHz bridge hill
  IntimateWoodBox    // Compact tactile resonator for percussion / lo-fi re-amping
}

///|
pub struct AcousticBodyResonator {
  priv modes : FixedArray[ZdfSvf]    // 12 parallel bandpass ZdfSvf modes (zero alloc)
  priv gains_l : FixedArray[Double]  // Odd/even + mic-position stereo weights
  priv gains_r : FixedArray[Double]
  priv direct_mix : Double           // Close-mic direct bridge bleed
  priv body_mix : Double             // Radiated wooden body level
}

///|
pub fn AcousticBodyResonator::tick_stereo(
  self : AcousticBodyResonator,
  bridge_in : Double,
) -> (Double, Double)
```
- **Paired `ExciterBank` (`src/physical/exciter.mbt`):**
  - `ExciterKind::{ Plectrum(stiffness~, pre_damp_ms~), FeltHammer(hardness~, felt_thump~), BowStickSlip(pressure~, rosin_noise~), BreathChiff(jet_ratio~, air_noise~) }`.
  - `FeltHammer` injects both a velocity-scaled Hertzian contact pulse ($T_c \propto v^{-0.2}$) into the string AND a lowpassed 70–180 Hz mechanical felt/keybed thump directly into `AcousticBodyResonator` (creating Arnalds/Frahm close-miked tactility!).
  - `Plectrum` implements *Elements*-style pre-displacement + temporary string damping before release snap.
- **Paired `CoupledStringPair` & `SympatheticBus` (`src/physical/coupled.mbt`):**
  - Two `WaveguideString` polarizations/unisons detuned by `0.4–2.5 cents` coupled via passive bridge scattering $v_{\text{bridge}} = \gamma (y_1 + y_2)$ ($\gamma \in [0.002, 0.025]$, strictly passive energy-preserving!) -> genuine **two-stage acoustic decay** + natural beating.
  - Enable velocity/pitch-scaled stiffness dispersion (`set_dispersion(0.08 + 0.35 * register_norm)`) and *Rings*-style curved-bridge transient pitch lift (`+3 to +12 cents` decaying over 30 ms on hard plucks).
  - Shared `SympatheticBus` (6 short waveguides tuned to the active chord's pitch classes, fed `-26 dB` from tonal orbits, slowly modulated by prime LFOs `0.17–0.53 Hz` and damped when sustain pedal releases).

#### Upgrade 2 (`src/synth` + `src/engine`): `OrganicVoiceMod`, Velocity-Timbre Mapping & Persistent Drum Pool
```moonbit
///| src/synth/organic.mbt — Zero-alloc per-voice analog/acoustic micro-life
#derive(Debug, Eq)
pub(all) struct OrganicModConfig {
  drift_cents : Double        // Ornstein-Uhlenbeck 1/f pitch drift (2.0..6.0 cents)
  drift_rate_hz : Double      // Slow wandering bandwidth (0.15..0.6 Hz)
  vibrato_delay_sec : Double  // Expressive onset delay (0.25..0.55 s)
  vibrato_rate_hz : Double    // Natural vibrato rate (4.8..6.2 Hz)
  vibrato_depth_cents : Double
  glide_sec : Double          // Legato pitch portamento time
  fm_index_decay_sec : Double // Dynamic FM brightness decay (keys/bell attack -> warm tail)
}

///|
pub struct OrganicVoiceMod {
  priv mut drift_state : Double
  priv mut vib_phase : Double
  priv mut age_sec : Double
  priv mut current_freq : Double
  priv rng : Rng
  priv cfg : OrganicModConfig
}

///|
/// Returns (modulated_freq_hz, fm_index_scale, cutoff_vel_scale) per sample.
pub fn OrganicVoiceMod::tick(
  self : OrganicVoiceMod,
  target_freq : Double,
  velocity : Double,
  sr : Double,
) -> (Double, Double, Double)
```
- **Velocity-to-Timbre Physics:** Map `velocity` nonlinearly to filter cutoff ($f_c \cdot 2^{2.5(v - 0.5)}$), attack slope (softer notes open slightly slower like real bowed/felt instruments), FM modulation index (exponential decay from $v^{1.4} \cdot I_0$ down to $0.18 \cdot I_0$ over `0.15–0.45 s`), and waveguide brightness/hardness.
- **Persistent Drum Voice Pool (`src/engine/engine.mbt`):** Allocate one persistent `(Kick808, Snare909, HiHatMetal, Clap909)` per drum orbit at `render_score` init instead of calling `::new()` inside `spawn_voice()`, plus add $\pm 1.5\%$ per-hit micro-pitch/tone jitter (`seed_counter`) so consecutive hits breathe organically without phase resets.
- **ITD + Frequency-Split Stereo Mic Placement:** Replace flat mono `(x, x) * (cos, sin)` pan with a 32-sample fractional ITD delay ($0\text{–}0.45\text{ ms}$ on the contralateral ear) + optional close-vs-ambient stereo split.

#### Upgrade 3 (`src/fx`): `EarlyReflections` + Physical `TapeColorStage`
```moonbit
///| src/fx/studio_tape.mbt — Early Reflections + Physical Analog Tape Coloration
#derive(Debug, Eq)
pub(all) struct TapeConfig {
  speed_ips : Double          // 7.5, 15.0, or 30.0 ips (controls head bump & HF roll-off)
  drive : Double              // Hysteresis / asymmetric even+odd saturation drive
  asymmetry : Double          // DC-blocked bias offset (0.04..0.15) generating warm 2nd harmonic
  wow_depth_ms : Double       // Slow stochastic pitch wander (0.05..0.6 ms)
  flutter_depth_ms : Double   // 3-harmonic flutter (0.01..0.12 ms)
  head_bump_db : Double       // Low-end magnetic head bump (+0.5..+2.5 dB @ 65..110 Hz)
  hf_loss_hz : Double         // Spacing/gap roll-off (8.5..15.5 kHz)
  air_floor_dbfs : Double     // Tactile shaped room/tape noise (-72..-58 dBFS, -inf = off)
}

///|
pub struct TapeColorStage {
  // Asymmetric ADAA1 saturator + DC blocker, head-bump peaking biquad, HF shelving loss,
  // Hermite4 wow/flutter stereo delay lines (slightly decorrelated L/R), pink air generator
}
```
- **Early Reflections Matrix (`src/fx/early_reflections.mbt`):** Precede `HadamardFdnReverb` with an 8-tap stereo image-source ER matrix (prime delays `4.7, 8.3, 12.1, 16.9, 21.4, 26.8, 31.2, 37.5 ms` with alternating L/R polarity, distance air absorption LPFs, and selectable `StudioBooth` / `LivingRoomWood` / `ConcertHall` geometries). Pair dry close-miked foreground tracks (`er_mix = 0.25, fdn_mix = 0.12`) against distant orchestral/pad orbits (`er_mix = 0.15, fdn_mix = 0.48`) to reproduce Arnalds/Frahm front-to-back studio depth.

### 3.3 Measurable Acoustic Realism Verification Gates (for Wave 5 QA)
1. **Transient-to-Sustain Spectral Flux Gate:** Acoustic/plucked/piano voices must exhibit higher spectral centroid in `[0, 35 ms]` than `[150, 400 ms]` ($\Delta C \ge +400\text{ Hz}$ at `vel = 0.9` vs `< +150 Hz` at `vel = 0.25`), proving real velocity-coupled excitation transients.
2. **Two-Stage Decay & Modal Body Formant Gate:** `CoupledStringPair + AcousticBodyResonator` must show measurable body formant peaks (e.g., `+6 to +12 dB` around $A_0$/$T_1$) and dual-slope decay (faster initial 15 dB drop than late 15 dB tail) vs. single-slope bare waveguide.
3. **Stereo Decorrelation & Zero-Machine-Gun Gate:** Inter-channel correlation $|\rho_{LR}|$ for acoustic/pad voices must lie in `[0.25, 0.85]` (never flat `1.000` mono), and consecutive identical-velocity drum hits must have non-zero waveform RMS difference (`> -36 dB`) proving persistent resonator continuity and micro-variation.
4. **Tape Even-Harmonic & Bounded-Floor Gate:** `TapeColorStage` on a 1 kHz sine must produce measurable 2nd-harmonic warmth (`H2 > -55 dBc` when `asymmetry > 0`) while keeping idle noise floor strictly bounded (`<= air_floor_dbfs + 1 dB`) and aliasing suppressed.
