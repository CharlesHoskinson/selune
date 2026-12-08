# Cell 07 Research Report: Algorithmic Orchestration, Macro-Dynamics, Transitions & 3D Soundstage Depth for BachBit v2

**Mission:** Diagnose why BachBit's 5 showcase tracks sound flatly layered, repetitive, and mechanical, and synthesize primary orchestration theory, psychoacoustics, and mixing engineering into concrete MoonBit 1.0 RC1 architecture for BachBit v2.

---

## 1. Quantitative & Code Audit of BachBit's 5 Current Tracks

### 1.1 Measured Acoustic Failure Modes (48 kHz Rendered WAVs)
Direct analysis of the five 16-bar showcase renders in `/home/charl/code/bachbit/artifacts/` exposes why every piece feels fatiguing and two-dimensional despite clean synthesis and true-peak mastering:

| Track (BPM, 16 bars) | Intro (0–3) RMS | Build (4–7) RMS | Climax (8–13) RMS | Outro (14–15) RMS | Bar RMS Span | Side/Mid (Intro -> Climax) | Silence (`<-30 dB` 50ms) | Crest Factor |
|---|---|---|---|---|---|---|---|---|
| `alpine-morning` (102) | `-28.7 dB` | `-16.2 dB` | `-16.3 dB` | `-18.9 dB` | `15.1 dB` | `-7.4 -> -11.9 dB` (narrower!) | `8.5%` | `14.4 dB` |
| `bachbit-prelude` (108) | `-18.9 dB` | `-18.0 dB` | `-15.8 dB` | **`-14.3 dB`** | `8.5 dB` | `-13.0 -> -8.5 dB` | **`0.0%`** | `12.4 dB` |
| `cathedral-sunrise` (92) | `-16.0 dB` | `-14.8 dB` | `-14.4 dB` | `-15.2 dB` | **`3.4 dB`** | `-19.2 -> -12.3 dB` | **`0.0%`** | `12.4 dB` |
| `moonlight-drive` (118) | `-17.4 dB` | `-14.3 dB` | **`-14.4 dB`** | **`-14.4 dB`** | `6.1 dB` | `-12.4 -> -10.7 dB` | **`0.0%`** | `13.3 dB` |
| `velvet-fractals` (126) | `-14.8 dB` | `-13.9 dB` | **`-14.0 dB`** | `-19.5 dB` | `10.2 dB` | `-17.0 -> -14.2 dB` | **`0.0%`** | `13.5 dB` |

### 1.2 Seven Architectural Root Causes in `engine.mbt` & `.wzr` Scores
1. **Zero Macro-Dynamic Lift & Inverted Climax/Outro Arcs:** Four of five tracks (`bachbit-prelude`, `cathedral-sunrise`, `moonlight-drive`, `velvet-fractals`) have **0.0% negative-space windows** below `-30 dB`. In `cathedral-sunrise`, the entire 16-bar piece moves by only `3.4 dB`! In `moonlight-drive`, `velvet-fractals`, and `alpine-morning`, the "climax" (bars 8–13) is **0.1 dB quieter than the build** (bars 4–7) — the master glue compressor + brickwall limiter absorb extra stacked layers while no dynamic swell or drop-out contrast exists. In `bachbit-prelude`, the outro (`-14.3 dB`) is actually `+1.5 dB` *louder* than the climax because `chorale_picardy` + `pedal_final` + `lute_picardy` sustain simultaneously at full gain.
2. **Frozen Static Spatial FX Across All Bars (`engine.mbt:726-761, 1070-1081`):** Every orbit constructs ONE static `StereoDelay`, ONE static `HadamardFdnReverb` (`damping_hz = 5200.0`, default `pre_delay_sec = 0.015`, `stereo_width = 0.9`), and ONE static `MidSideImager(width=1.1, bass_mono_hz=120.0)`. None of these parameters ever automate across bars — intro and climax sit in the exact same room, width, and brightness.
3. **Orbit Reverb Pollution of Sub-Bass (`engine.mbt:148-176`):** `compile_to_score` takes `max()` of `room`, `rt60`, `delay`, `delayfb` across all tracks assigned to the same orbit. In `alpine-morning.wzr`, `bass_folk` shares `orbit(1)` with `harp_arp` (`room(0.38), rt60(2.4), delay(0.24)`), soaking the sine sub-bass in 2.4 s reverb and dotted-eighth echo! Identically, `bachbit-prelude.wzr` puts `organ_pedal` (`d2/g1/a1` saw bass) on `orbit(1)` alongside `lute_arps` (`room(0.42), rt60(3.0)`), muddying the entire low end.
4. **Collapsed 3D Depth Plane & Series Insert Topology (`engine.mbt:1073-1078`):** `orbit_buses[o]` runs `ducker -> delay -> reverb -> imager` strictly in **series** on the summed bus, with identical `15 ms` pre-delay and `5200 Hz` damping across orbits 1–3. There is no foreground/midground/background depth model, no parallel shared hall/room send buses, and `BbdChorus`, `StereoPhaser`, and `PartitionedConvolver` in `src/fx/` are never even wired into `engine.mbt`.
5. **Midrange Critical-Band Collisions (`C3–C5` Mud):** Every track piles 3–5 full-bandwidth harmonic instruments simultaneously into `200–2000 Hz` without high-pass clearing, register partitioning, or spectral ducking (e.g., `bachbit-prelude` bars 8–14 stack `lute_arps`, `fugue_vibes`, `counter_marimba`, 7-osc `chorale_organ`, and `tzfm_solo` continuously at once).
6. **Additive "Lego-Brick" Layering & Zero Texture Alternation:** Every track follows the identical 4-block recipe (`0-4`, `4-8`, `8-14`, `14-16`) gated by hard binary `.during(s, e)` boundaries. Layers only stack on top of each other; textures never drop back to solo monophony, never trade melodies antiphonally, and never shift timbral roles when a 4-bar chord loop repeats.
7. **Zero Musical Transitions:** No anacrusis pickups, no beat-4 / beat-1 negative-space breaths before drops, no risers/swells, no filter-cutoff trajectories, and no cadence turnarounds bridging section seams.

---

## 2. Pillar 1: Algorithmic Orchestration, Register Partitioning & Texture Variation

### 2.1 Classical Orchestration Laws Translated to Code
Nikolay Rimsky-Korsakov's *Principles of Orchestration* (Project Gutenberg #33900) and Samuel Adler's orchestration pedagogy encode exact acoustic laws that directly cure flat algorithmic arrangements:
- **Melodic/Harmonic Color Separation (Rimsky-Korsakov Ch. IV, p. 100):** *"The harmonic basis should differ from the melody not only in fullness and intensity of tone, but also in colour."* Never pair a bright supersaw lead over a bright supersaw pad in the same spectral centroid zone; enforce a minimum **spectral centroid separation** ($\Delta f_c \ge 0.7\text{ oct}$ or contrasting synthesis family: e.g., plucked/modal foreground over dark lowpassed triangle/formant bed).
- **Stationary vs. Moving Timbre Assignment (Rimsky-Korsakov Ch. III):** *"One tone quality should be devoted to the stationary and another to the moving parts."* Sustained harmonic beds and active rhythmic/melodic lines must occupy distinct timbral and spatial roles.
- **Chord Spacing & Voice-Crossing Discipline (`Overlaying / Crossing / Enclosure`, Ch. III):** Wide intervals belong in the bass/low-mid (`>= 5th` or octave below `C3`, matching the overtone series to prevent critical-band roughness); close voicings belong above `C4`. Never assign 4 unrelated timbres to a close-position chord; keep close harmonic beds timbrally homogeneous (`overlaying`) while reserving multi-timbral contrast for wide spacing or polyphonic lines.
- **Re-Orchestration on Recurrence (Ch. IV):** *"In many cases, one idea will be orchestrated in a different way every time it recurs."* Repeating a 4-bar motif identically sounds mechanical; repeating it with a new instrument doubling (octave above or below), altered accompaniment texture, or different spatial plane creates organic development.
- **Staged Spectral Crescendo & Reverse Diminuendo (Ch. IV, p. 112):** Prolonged crescendi add timbral families strictly in ascending spectral brightness (**warm pads/strings -> resonant plucks/woodwinds -> bright brass/TZFM + percussion**), paired with a **diverging register wedge** (upper voices ascend while bass descends, opening interior space for new doublings). Diminuendi peel off layers in the exact reverse order (**brass/leads -> winds -> strings -> solo *morendo***) while converging pitch ambitus.

### 2.2 Psychoacoustic Register Partitioning & Masking Avoidance
Albert Bregman's *Auditory Scene Analysis* (ASA, 1990) and Fletcher/Moore critical-band masking theory (`auditory-masking.md`, `bregman-asa.md`) provide the mathematical foundation for why unpartitioned arrangements turn muddy:
- **Critical Bandwidth & Upward Spread of Masking:** Sounds falling within the same cochlear critical band (`~1 Bark` / `ERB(f) = 24.7 * (4.37 * f/1000 + 1) Hz`) fuse or mask one another. Crucially, masking is strongly **asymmetric**: loud low- and low-mid energy (`150–600 Hz`) spreads masking steeply *upward* into higher frequencies, whereas high-frequency energy only masks narrowly (`auditory-masking.md`).
- **Simultaneous Fusion vs. Sequential Stream Segregation (Bregman ASA):** Synchronous onsets + overlapping spectra + shared panning cause the ear to fuse distinct instruments into a single muddy blur. Separating competing lines along **3 orthogonal axes** — (1) frequency register (non-overlapping bands), (2) onset timing (hocket/syncopation/call-and-response), and (3) spatial location — activates the **cocktail-party effect**, yielding up to **+15 dB effective signal-to-noise clarity** (`sound-localization.md`).
- **6-Band Orchestral Slot Allocator (Target for BachBit v2):**

| Band | Freq Range | Musical Role | Spatial & Filter Rule | Max Concurrent Active Voices |
|---|---|---|---|---|
| **B0 Sub** | `25–90 Hz` | Kick fundamental, sub-bass | Strictly mono (`width=0`), **0% reverb**, dry/tight | **1** (sidechain mutual exclusion!) |
| **B1 Bass** | `90–220 Hz` | Bass harmonics, cello/pedal | Center (`pan 0.45..0.55`), HPF all pads/plucks `>= 180 Hz` | **1–2** |
| **B2 Low-Mid** | `220–550 Hz` | Warmth, chord foundations | Danger zone for upward masking; carve `-3..-6 dB` when bass+pad collide | **1–2** (never 4!) |
| **B3 Core Mid** | `550–2000 Hz` | Primary melody / countermelody | **Spotlight invariant:** max 1 foreground lead + 1 receding support | **1 foreground + 1 recessed** |
| **B4 Presence** | `2–6 kHz` | Attack transients, lead bite, clarity | Foreground keeps bright; background damped via air absorption | **1–2** |
| **B5 Air/Shimmer** | `6–18 kHz` | Hats, bells, harp overtones, hall tail | Wide stereo (`width 1.15..1.4`), long RT60 shimmer | **2–3** (sparse events) |

### 2.3 Klangfarbenmelodie, Antiphony & Dynamic Texture State Machine
- **Klangfarbenmelodie & Timbral Function (Schoenberg 1911; Webern Op. 10/21; Matthew Zeller, *Music Theory Online* 2023):** Zeller formalizes **timbral function** directly analogous to harmonic function: *timbral progressions* (`Klangfarbenfolgen`), *timbral modulation* (gradually morphing a sustained chord's color across instruments like Schoenberg's *Farben*), *timbral cadence* (a directed timbral arrival closed by a breath pause), *timbral alienation* (foregrounding a solo voice through spectral + spatial disparity), and *hocketed Klangfarbenmelodie* (passing a single melodic line phrase-by-phrase or motif-by-motif across `pluck -> vibraphone -> tzfm`, creating perceived polyphonic richness while keeping simultaneous density sparse!).
- **Call-and-Response Antiphony (`antiphony.md`):** Splitting phrases into spatially opposed pairs (e.g., **Call** on `marimba` left-foreground bars `0..1` -> **Response** on `vibraphone` right-midground bars `1..2`) eliminates simultaneous masking completely while creating unmistakable human dialogue.
- **Four-Texture Progression (`omt-texture.md`):** Rather than stacking everything into permanent dense homophony, every BachBit arrangement should traverse a deliberate **Texture Arc**:
  1. **Monophony / Sparse Duo** (exposed solo voice or bass+motif — establishes intimate baseline).
  2. **Homophony: Melody + Accompaniment** (clear foreground melody over soft, darker harmonic bed).
  3. **Antiphony / Polyphony** (independent counter-subject or call-and-response trading registers).
  4. **Breakdown / Heterophony** (strip rhythm/chords; shadow melody with ornamented harp/bell echoes).
  5. **Homorhythmic / Tutti Climax** (brief, high-impact full orchestration with diverging register wedge).
  6. **Closing Rhetoric (`omt-pop-form-real.md`):** Thinning texture (`morendo`), harmonic closure, hall decay tail — **strictly quieter than climax** (`-10 to -16 dB` drop!).
- **Computer-Aided Spectral Balance (`cella-orchidea-arxiv.md`):** Following IRCAM's Orchidea target-based orchestration paradigm, BachBit v2 can evaluate each bar's active voice set against a target **Section Spectral & Density Envelope** (energy per Bark band + voice count + loudness target), automatically pruning or transposing colliding accompaniment voicings!

---

## 3. Pillar 2: Macro-Dynamics, Loudness Fatigue, Negative Space & Transitions

### 3.1 Why Constant Loudness Fatigues the Ear (Micro vs. Macro Dynamics)
The *Loudness War* literature (Bob Katz *Mastering Audio*, Deruty & Tardieu, Ian Shepherd, `loudness-war.md`) and **EBU Tech 3342 (Loudness Range, LRA)** establish two distinct dynamic axes:
- **Micro-Dynamics (Crest Factor / PLR):** Short-term peak-to-loudness punch (keeps drums snappy; BachBit's Wave 3 true-peak limiter already preserves `12.4–14.4 dB` crest).
- **Macro-Dynamics (EBU Tech 3342 LRA — 10th to 95th percentile of 3-second gated short-term LUFS):** Measures section-to-section contrast across the piece. Constant `-14..-16 dB` RMS (`LRA < 4 LU`, as in `cathedral-sunrise` and `moonlight-drive`) induces rapid neural adaptation and listener fatigue — the brain perceives loudness **contrastively**, not absolutely!
- **Target BachBit v2 Macro-Dynamic Arc (`LRA = 8–14 LU`):**
  - **Intimate Intro / Solo (`pp–mp`):** `-26 to -22 LUFS` (1–2 voices, narrow stage, dry/close).
  - **Verse / Exposition (`mp–mf`):** `-20 to -17 LUFS` (melody + light rhythmic bed, space for breaths).
  - **Pre-Chorus / Build (`mf -> f` crescendo):** `-17 -> -13.5 LUFS` over 2–4 bars (filter opening, rising register, staged instrument entry).
  - **Pre-Drop Breath / Negative Space (`ppp`):** **200–500 ms drop-out (`<-32 LUFS`)** on beat 4 or beat 1 before the drop!
  - **Climax / Tutti Drop (`ff`):** `-12.5 to -11.0 LUFS` (maximum register span, widest stereo image, full bass+lead contrast — `+10 to +14 dB` louder than intro!).
  - **Breakdown (`p`):** `-23 to -20 LUFS` (drums & bass exit; solo/reverb shimmer breathes).
  - **Outro / Coda (`p -> ppp morendo`):** `-22 -> -34 LUFS` (reverse-order instrument exit; pure hall decay).

### 3.2 Psychoacoustics of Silence, Temporal Masking & Transitions
- **Cochlear Reset via Negative Space (`auditory-masking.md`):** Forward (post-) masking persists for **~100 ms** after a loud sound ceases, while backward (pre-) masking spans **~20 ms**. When music plays continuously with zero rests (`0.0%` silence windows in 4/5 BachBit tracks), cochlear hair cells stay perpetually adapted and forward-masked. Inserting a deliberate **150–450 ms rest/drop-out** (a breath pause at phrase cadence, a beat-4 mute, or a beat-1 drop-out) clears forward masking completely so the ensuing downbeat hits with dramatic psychoacoustic impact!
- **Canonical Transition Toolkit (`omt-pop-form-real.md`, `anacrusis.md`):**
  1. **Anacrusis Pickups:** Begin phrases on the upbeat (`beat 4` or `4&`) leading into bar 1 rather than starting every melody robotically on `beat 1.0`.
  2. **Risers & Filter Swells:** Continuous per-block automation of `lpf` cutoff (`400 Hz -> 6000 Hz`), pitch/noise sweep, and reverb send (`0.2 -> 0.75`) over the final 1–2 bars of a build, then **instant reverb mute / cut** at the drop downbeat so the dry attack snaps forward!
  3. **Turnarounds & Drum Fills:** Non-tonic dominant `V7` turnaround chord + syncopated drum fill or pitched pickup in the last 2 beats of every 4- or 8-bar section (`omt-pop-form-real.md`).
  4. **Cadence Breath & Tail Release:** Shorten note durations slightly (`legato 0.85`) on phrase-final notes and leave 1–2 beats of exposed reverb tail before the next section enters.

---

## 4. Pillar 3: 3D Soundstage Depth, Air Absorption & Spectral Ducking

### 4.1 Five-Cue Physical Depth Plane Engine
Auditory distance perception (`sound-localization.md`, `precedence-effect.md`, `acoustic-attenuation.md`, `jos-spatial-reverb.md`) relies on five coordinated acoustic cues — **never** just turning a single reverb knob up and down:

| Depth Plane | Virtual Distance | Direct Gain | D/R Ratio (Dry/Wet) | **ITDG / Pre-Delay** | Air Absorption (HF LPF / Shelf) | Early Reflections (`5–30 ms`) | Stereo Width (`MidSide`) |
|---|---|---|---|---|---|---|---|
| **Foreground** (Lead, Kick, Solo) | `1–2 m` | `0 dB` | High (`+10..+16 dB`; send `0.05–0.15`) | **LONG (`30–55 ms`)** — separates dry transient from room! | Flat (`18 kHz`, crisp attack) | Sparse, `-14 dB`, keeps pinpoint focus | Focused (`0.4–0.85` solo; `0.0` bass) |
| **Midground** (Arps, Chords, Counter) | `4–8 m` | `-2 to -4 dB` | Balanced (`+2..+6 dB`; send `0.22–0.38`) | **MEDIUM (`12–24 ms`)** | Gentle rolloff (`7–10 kHz`, `-3 dB` shelf @ 5 kHz) | Decorrelated L/R (`10–25 ms`, `-8 dB`) -> Haas ASW width | Moderate (`0.9–1.2`) |
| **Background** (Choir Pads, Bells, Swells) | `15–30 m` | `-5 to -9 dB` | Low (`-6..0 dB`; send `0.50–0.85`) | **SHORT (`0–8 ms`)** — direct & wall paths equalize at distance! | Strong air damping (`3.2–5.5 kHz`, `-6..-9 dB` shelf @ 3 kHz) | Dense fused early cluster (`4–18 ms`, `-3 dB`) | Wide diffuse (`1.15–1.45`, bass mono `<120 Hz`) |

**Key Psychoacoustic Insight (ITDG Inversion):** Because direct path length approaches wall reflection path length as a source moves far away, **foreground instruments need LONGER pre-delay (`30–55 ms`) while background pads need SHORT/ZERO pre-delay (`0–8 ms`)** (`sound-localization.md`). BachBit v1 gave every orbit an identical `15 ms` pre-delay, flattening the Z-axis completely!

### 4.2 Stereo Width Automation & Dynamic Spectral Ducking
- **Section Stereo Width Arc (Contrastive Width):** Narrowing an intimate verse (`master/bus width = 0.55–0.75`) makes a chorus/drop opening to `width = 1.20–1.35` feel explosively panoramic — whereas keeping `width = 1.1` constantly from bar 0 (`engine.mbt:750`) wastes the effect before bar 8 arrives! Pair with `BbdChorus` on stereo pads/leads and `LR4 bass-mono <= 120 Hz` so wide choruses stay mono-compatible.
- **Dynamic Spectral Ducking (Frequency-Selective Sidechain):** Broadband sidechain ducking (`SidechainDucker` on whole orbits) is ideal for EDM kick-pumping, but clumsy for orchestral/baroque/ambient blends where a marimba or solo synth needs space inside a pad. A **2-band / 3-band dynamic EQ ducker** (sidechain bandpass envelope driving a proportional bell cut `-1 to -6 dB` centered on the spotlight voice's formant/fundamental band, e.g., `800–2500 Hz` on pads whenever `lead` plays, or `60–140 Hz` on bass whenever `kick` hits) eliminates critical-band masking transparently while preserving the pad's sub warmth and high air!

---

## 5. Track-by-Track Transformation Plan (Fixing the 5 Current Tracks)

| Track | Primary Current Defect | Concrete v2 Orchestration, Dynamics & Space Upgrade |
|---|---|---|
| **1. `alpine-morning`** | `bass_folk` soaked in `2.4 s` harp reverb (`orbit(1)`); build = climax RMS (`-16.2/-16.3 dB`); climax *narrower* than intro (`S/M -7.4 -> -11.9 dB`). | Move `bass_folk` to dry mono `Stage::Foreground` bass bus; start bars 0–2 intimate narrow solo harp (`-25 LUFS, width 0.55`); bars 2–6 antiphonal call-and-response between `marimba` (L-mid) and `vibes` (R-mid) instead of simultaneous stacking; beat-4 breath at bar 7.75; bars 8–13 climax opens `width -> 1.25` with warm pad receding to `Background` (`pre_delay 4ms, air 4kHz`) + spectral ducking under marimba; bars 14–16 reverse diminuendo back to solo harp *morendo*. |
| **2. `bachbit-prelude`** | `organ_pedal` drowned in `3.0 s` lute reverb; `0.0%` silence; outro (`-14.3 dB`) louder than climax (`-15.8 dB`); 5 midrange voices collide in bars 8–14. | Separate dry mono `organ_pedal` bus; bars 0–4 exposed baroque lute + quiet pedal (`-23 LUFS, width 0.6`); bars 4–8 Klangfarbenmelodie fugue handoff (`vibes` -> `marimba` antiphony, lute drops -4 dB to background); bar 7.5–8.0 cadence breath + swell into bars 8–13 cathedral tutti (`-12 LUFS, width 1.3`, `tzfm_solo` foreground `pre_delay 40ms` carving `1.5 kHz` out of `chorale_organ`); bar 14 Picardy resolution drops percussion + TZFM + marimba immediately, tapering organ & chimes into `-26 LUFS` cathedral hall decay. |
| **3. `cathedral-sunrise`** | Flattest track (`3.4 dB` total span across 16 bars! `0.0%` silence); choir + bass + harp + bells run wall-to-wall from bar 0 to 16. | Transform bars 0–4 into whisper-quiet `-26 LUFS` dawn (`choir_pad` deep background `air 3.5 kHz, width 0.65` + sparse bells); bars 4–7 rising filter/crescendo build (`lpf 600->2800 Hz`, snare roll + riser) culminating in a **full 2-beat silence + reverb cut at bar 7.5–8.0**; bar 8 widescreen drop hits `-11.5 LUFS, width 1.35` with `soaring_lead` foreground (`pre_delay 42ms`); bar 12–13 brief breakdown stripping drums; bar 14–16 serene thin resolution (`-24 LUFS`). |
| **4. `moonlight-drive`** | Build (`-14.3 dB`), drop climax (`-14.4 dB`), and outro (`-14.4 dB`) have **0.1 dB contrast**; `0.0%` silence; no drop release. | Intro (`-22 LUFS`, mono-ish `width 0.55`, filtered bass `lpf 240 Hz` + atmospheric pad); bars 4–7 progressive `lpf` sweep + TZFM arp crescendo; bar 7.75 **beat-4.5 vocal/synth breath + snare pickup + reverb tail cut**; bar 8 drop explodes to `-11.5 LUFS, width 1.30` with `BbdChorus` on wide JP-8000 chords, foreground `lead_hook` (`pre_delay 38ms`) spectrally ducking `chords_drop` at `2 kHz`; bars 14–16 strip drums & bass cleanly down to `-24 LUFS` fading delay echoes. |
| **5. `velvet-fractals`** | Climax (`-14.0 dB`) quieter than build (`-13.9 dB`); `0.0%` silence; bells + pluck + pad + TZFM bass all saturate midrange continuously. | Open bars 0–2 ultra-dry pointillistic micro-beats + sparse 19-EDO bells (`-24 LUFS, foreground`); trade phrases antiphonally between `bells_poly` (L-background `air 5kHz`) and `pluck_idm` (R-foreground `pre_delay 35ms`, dry crisp); add `StereoPhaser` subtle motion on `pad_19edo` (background); carve 1-beat glitch drop-outs at bars 3.75 and 7.75 before the full polymetric drop (`-12 LUFS, width 1.25`); fade out via converging register collapse bars 14–16. |

---

## 6. Concrete MoonBit 1.0 RC1 Upgrades for BachBit v2

### 6.1 Architecture Shift: Parallel Send-Bus 3D Stage + Automation Engine
Replace BachBit v1's flat 4-orbit series chain with **three modular MoonBit 1.0 RC1 subsystems**:

```moonbit
///| Physical 3D soundstage depth plane driving coordinated ITDG, D/R, air-absorption, and width
#derive(Debug, Eq)
pub(all) enum DepthPlane {
  Foreground  // pre_delay 38ms, air_lpf 18kHz, rev_send 0.10, direct_db  0.0
  Midground   // pre_delay 18ms, air_lpf  9kHz, rev_send 0.30, direct_db -2.5
  Background  // pre_delay  4ms, air_lpf  4kHz, rev_send 0.65, direct_db -6.0
  SubDry      // pre_delay  0ms, mono width=0,  rev_send 0.00 (never polluted!)
}

///| Smooth per-block parameter automation envelope (linear, exponential, or S-curve)
#derive(Debug, Eq)
pub(all) struct AutoPoint {
  bar : Double
  value : Double
  curve : AutoCurve // Step | Linear | Exp | SmoothStep
}

///| Macro-arrangement section recipe enforcing texture, dynamic target, and transition gestures
#derive(Debug, Eq)
pub(all) struct SectionArc {
  name : String
  start_bar : Double
  end_bar : Double
  texture : TextureKind          // Monophony | MelodyAccomp | Antiphony | Polyphony | Breakdown | Tutti | Morendo
  target_lufs : Double           // e.g., -25.0 (intro) -> -12.0 (climax) -> -26.0 (outro)
  stereo_width : Double          // e.g., 0.55 (verse) -> 1.30 (climax)
  breath_beats_before_end : Double // negative-space cutout (0.0..2.0 beats) before next section
  transition : TransitionKind    // None | Anacrusis | FilterRiser | DrumFill | ReverbWashCut
}

///| 2-band dynamic spectral ducker (in src/fx/spectral_duck.mbt) carving spotlight pocket
pub struct SpectralDucker {
  priv key_bp : Biquad           // bandpass detector centered on spotlight voice (e.g., 1.8 kHz)
  priv mut env : Double          // smooth attack/release envelope
  priv target_bell : DynamicBell // proportional cut (-0..-6 dB) on competing accompaniment bus
}
```

### 6.2 Top 3 High-Impact MoonBit v2 Upgrades
1. **Parallel 3D Depth-Staged Send Architecture (`src/engine` + `src/fx`):** Decouple dry buses from shared parallel spatial sends (`EarlyReflBus`, `ShortRoomBus`, `LongHallBus`, `TempoDelayBus`). Each track declares a `DepthPlane` (`SubDry`, `Foreground`, `Midground`, `Background`), automatically configuring per-track HPF clearance, air-absorption LPF, direct-to-reverb send ratio, and **ITDG pre-delay inversion** (long pre-delay for foreground, short for background) — permanently eliminating bass reverb pollution and activating `BbdChorus`, `StereoPhaser`, and `PartitionedConvolver`.
2. **Time-Automated Macro-Dynamics, Stereo Width & Transition Engine (`src/score` + `src/engine`):** Add block-rate `AutomationLane` evaluation in `engine.mbt` driving per-section `gain` swells (`-26 -> -12 LUFS`), `lpf` risers, `MidSideImager::set_width` (`0.55 -> 1.30`), send washes with drop-downbeat tail cuts, anacrusis pickups, and explicit negative-space `breath()` mute gates (`200–500 ms`) before drops and cadences.
3. **Algorithmic Orchestration & Klangfarben Combinators (`src/dsl` + `src/orchestrate`):** Add first-class DSL/IR combinators — `.stage(plane)`, `.klangfarben([v1, v2, v3], mode=Phrase|Motif)`, `.antiphony(answer, pan_pair=(0.25, 0.75))`, `.duck_band(key, hz, max_db)`, `.crescendo(bars)`, `.breath(beats)` — backed by a deterministic **Bark-Band Masking & Texture Linter** plus **Acoustic Musicality QA Gates** in `verify_qa` verifying:
   - `LRA >= 7.0 LU` (real macro-dynamic contrast),
   - `climax_rms > build_rms > intro_rms` AND `outro_rms < climax_rms - 3.0 dB`,
   - `negative_space_ratio >= 3%` (breaths/rests exist),
   - `climax_side_mid_db > intro_side_mid_db + 2.0 dB` (stereo stage actually widens at climax),
   - `sub_bass_wet_energy == 0` (clean mono low end).
