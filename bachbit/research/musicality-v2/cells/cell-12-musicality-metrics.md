# Cell 12 Research Report: Computational Musicology & Information-Theoretic Musicality QA v2 for BachBit

> **Mission:** Close the perceptual gap in BachBit's `src/verify_qa` — upgrade from technical audio hygiene alone (NaN/Inf, DC offset, 4x true peak, RMS, single scalar spectral centroid) to a dual-domain (**Symbolic `ScoreV3` + Stereo PCM**) **Musicality QA v2** engine that quantitatively distinguishes compelling, expressive, evolving music from simple, repetitive, mechanical loops or chaotic random notes.
> **Verified Sources:** 17 primary papers, textbook notebooks, and standards logged with SHA-256 checksums in [cell-12-sources.tsv](cell-12-sources.tsv).

---

## 1. Diagnosis: Why Technical Audio QA v1 Passes Boring, Mechanical Music

BachBit's current `hoskinson/bachbit/verify_qa` (`evaluate_stereo_qa`, `evaluate_showcase_qa`, `fft_magnitude_db`, `true_peak_4x`) guarantees **signal safety** (`non_finite_count == 0`, `true_peak_dbtp <= -0.5`, `max_dc_offset < 0.01`, `rms_dbfs in [-30, -6]`), but is completely blind to musical form, surprise, harmonic tension, voice-leading quality, groove, and acoustic evolution:

- A **1-bar C-major arpeggio looped 32 times** at constant velocity (`0.75`) and fixed filter cutoff (`1200 Hz`) passes every single v1 check with `verdict = "passed"`.
- A **uniformly random chromatic pitch sequence** at -12 dBFS also passes every single v1 check with `verdict = "passed"`.

Perceptual music psychology (Wundt 1874; Berlyne 1974; Pearce 2018; Gold et al. 2019; Witek et al. 2014) proves musical pleasure follows an **inverted-U Wundt curve** across predictability, rhythmic syncopation, and complexity — **too predictable = boring loop**, **too unpredictable = unintelligible noise**, and **compelling music oscillates dynamically between familiarity and surprise while tracing a macroscopic tension-and-release arc**.

---

## 2. Five Pillars of Quantitative Musicality Metrics

### Pillar 1: Information Dynamics of Music (IDyOM — Surprisal & Entropy Contour)
- **Primary Sources:** Pearce (`mtpearce/idyom` v1.8; Pearce 2018 *Ann. NY Acad. Sci.*); Gold, Pearce, Mas-Herrero, Dagher & Zatorre (2019, *J. Neurosci.*, `PMC6867811`); McBride, Pearce et al. (2025, `arXiv:2408.12635`); Bono Rosselló (2026, *GraphIDyOM*, `arXiv:2607.25787`).
- **Mechanism:** IDyOM models musical expectation via variable-order **PPM\*** (Prediction by Partial Match with escape smoothing and update exclusion) combining a **Long-Term Model (LTM)** (stylistic priors: diatonic scale degrees, stepwise proximity, common IOI ratios) and a **Short-Term Model (STM)** (online adaptive learning within the current piece) across linked viewpoints (`cpint` pitch interval, `scale_deg`, `ioi_ratio`, `metaccent`).
- **Event-Wise Quantities (in bits):**
  - **Information Content (Surprisal):** $h(e_i) = -\log_2 P(e_i \mid e_1 \dots e_{i-1})$
  - **Predictive Entropy (Uncertainty):** $H(e_i) = -\sum_{x \in \mathcal{A}} P(x \mid e_1 \dots e_{i-1}) \log_2 P(x \mid e_1 \dots e_{i-1})$
  - **Information Gain (Belief Update):** $D_{\text{KL}}(P_{\text{post}} \,\|\, P_{\text{pre}})$
- **Empirical Wundt Findings (Gold et al. 2019, `PMC6867811`):**
  - Mean duration-weighted IC (`mDW-IC`) exhibits a strong inverted-U Wundt curve explaining **26.3%** of liking variance (linear $\beta = -0.21$, quadratic $\beta = -0.09, p < 0.001$); `mDW-Ent` exhibits an independent quadratic Wundt effect ($\beta = -0.06, p = 0.003$).
  - **Crucial IC × Entropy Interaction:** Listeners rate music highest when **surprising events (high IC) occur inside low-entropy, predictable contexts** (earned twists!) and **predictable resolutions (low IC) follow high-entropy uncertainty** (cadential relief!).
  - Across 62 Folk + 39 Art corpora (McBride, Pearce et al. 2025, `arXiv:2408.12635`), Art music sustains longer phrases and higher regulated information rates than repetitive oral loops.
- **BachBit Pure-MoonBit Implementation (`Mini-IDyOM`):** Lightweight graph/trie PPM\* (order $k \le 4$, Escape Method C, geometric combination of static diatonic/stepwise LTM + online STM) operating directly on `ScoreV3.events` melody/bass skylines:
  - Track `mean_ic_bits`, `ic_std_bits` (oscillation amplitude!), `mean_entropy_bits`, and `ic_entropy_contrast` (correlation / alternation between low-H spikes and high-H resolutions).
  - Mechanical loop signature: STM learns the loop by bar 2, collapsing `mean_ic_bits < 1.0` and `ic_std_bits < 0.45`.
  - Random noise signature: `mean_ic_bits > 4.6` and `mean_entropy_bits > 3.6`.

### Pillar 2: Self-Similarity Matrix (SSM) & Foote's Checkerboard Novelty Curve
- **Primary Sources:** Meinard Müller (*Fundamentals of Music Processing*, FMP C4S2 `C4S2_SSM.html` & C4S4 `C4S4_NoveltySegmentation.html`); Jonathan Foote (2000, ICME).
- **Bar-Synchronous Feature Matrix:** Partition a piece into $B$ bars (or half-bar beats). For each bar $b \in [0, B)$, build an $L_2$-normalized 16-dimensional feature vector combining **12-bin pitch-class chroma**, **note onset density**, **mean register**, **normalized spectral centroid**, and **bar RMS energy**: $\hat{x}_b = x_b / \|x_b\|_2$.
- **Self-Similarity Matrix:** $\mathbf{S}(a, b) = \langle \hat{x}_a, \hat{x}_b \rangle \in [0, 1]$ ($B \times B$ matrix).
  - **Anti-Loop Lag Score:** Measure exact short-period stripe repetition along off-diagonals $P \in \{1, 2, 4\}$ bars:
    $$R_{\text{loop}}(P) = \frac{1}{B - P} \sum_{b=0}^{B-P-1} \mathbf{S}(b, b + P)$$
    If $\max_{P \in \{1, 2, 4\}} R_{\text{loop}}(P) > 0.90$, the piece is caught in a **short mechanical loop trap**!
  - **Macro-Form Diversity:** Mean off-diagonal similarity $\bar{S}_{\text{off}}$ should sit in $[0.25, 0.78]$ (neither 0.95 copy-paste monotony nor 0.05 incoherent collage).
- **Foote's Gaussian-Tapered Checkerboard Novelty Curve:**
  - Define centered checkerboard kernel for $k, \ell \in [-L, L]$ ($L = 4$ bars, $\varepsilon = 2 / L$):
    $$\mathbf{K}_G(k, \ell) = \mathrm{sgn}(k)\cdot\mathrm{sgn}(\ell)\cdot \exp\!\big(-\varepsilon^2 (k^2 + \ell^2)\big)$$
  - Correlate along the main diagonal of $\mathbf{S}$:
    $$\Delta_{\text{Nov}}(b) = \sum_{k=-L}^{L} \sum_{\ell=-L}^{L} \mathbf{K}_G(k, \ell)\, \mathbf{S}(b + k, b + \ell)$$
  - Normalize by positive kernel weight sum. Peaks exceeding $\mu_{\text{Nov}} + 1.0\,\sigma_{\text{Nov}}$ (and minimum height $\ge 0.12$) detect genuine **section boundaries** (A -> B -> A' -> Coda). A piece of $\ge 16$ bars must show **$\ge 2$ distinct structural boundaries** (or clear developmental novelty) rather than flat near-zero novelty.

### Pillar 3: Lempel-Ziv Complexity (LZ76), Normalized Compression Distance (NCD) & Pitch/Rhythm Entropy
- **Primary Sources:** Cilibrasi, Vitányi & de Wolf (2004, `arXiv:cs/0303025`, *Algorithmic Clustering of Music*); Lempel-Ziv 1976 (`wiki-lz76.md`); NCD (`wiki-ncd.md`).
- **Normalized LZ76 Complexity ($C_{\text{LZ}}$):** Encode the quantized melodic stream as joint tokens $s_i = (\text{clamp}(\Delta\text{midi}, -12, 12), \text{ioi\_bucket})$. Count exhaustive LZ76 new-phrase factors $c(n)$ and normalize by the asymptotic random sequence bound $b(n) = n / \log_{|\mathcal{A}|}(n)$:
  $$C_{\text{LZ}}(s) = \frac{c(n)}{n / \log_{|\mathcal{A}|}(n)}$$
  - Pure 1–2 bar periodic loop: $C_{\text{LZ}} \in [0.05, 0.22]$ (monotonous).
  - Unstructured random notes: $C_{\text{LZ}} \in [0.85, 1.05]$ (noise).
  - **Wundt Complexity Sweet Spot:** $C_{\text{LZ}} \in [0.28, 0.75]$.
- **Inter-Phrase Normalized Compression Distance ($\mathrm{NCD}_{\text{LZ}}$):** Partition the symbolic stream into consecutive 4-bar phrases $B_0, B_1, \dots, B_{m-1}$ and approximate compressed size $C(x)$ directly with pure-MoonBit LZ76 phrase bits ($c(x)\log_2|x|$, zero zlib dependency!):
  $$\mathrm{NCD}_{\text{LZ}}(B_i, B_{i+1}) = \frac{C(B_i B_{i+1}) - \min(C(B_i), C(B_{i+1}))}{\max(C(B_i), C(B_{i+1}))} \in [0, 1]$$
  - Adjacent phrase copy-paste: $\mathrm{NCD}_{\text{LZ}} < 0.12$ -> **FAIL (`repetitive_adjacent_phrases`)**.
  - Cohesive thematic variation / development: $\mathrm{NCD}_{\text{LZ}} \in [0.20, 0.78]$ -> **PASS**.
  - Unrelated random jump: $\mathrm{NCD}_{\text{LZ}} > 0.88$ -> **FAIL (`incoherent_phrase_discontinuity`)**.
- **Normalized Pitch-Class & IOI Shannon Entropy:** $H_{\text{pc}} / \log_2(12) \in [0.35, 0.85]$ (at least 4–5 active scale degrees, not chromatic soup) and $H_{\text{ioi}} / \log_2(K_{\text{ioi}}) \in [0.25, 0.85]$ (multiple rhythmic durations, not an isochronous 8th-note grid!).

### Pillar 4: Tonal Tension Arc, Voice-Leading Hygiene & Rhythmic Syncopation / Groove
- **Primary Sources:** Elaine Chew's Spiral Array (`wiki-spiral-array.md`); Herremans & Chew (2019, *MorpheuS*, `arXiv:1812.04832`); Guo, Herremans & Magnusson (2019, *Midi Miner*, `arXiv:1910.02049` & `tension_calculation.py`); Fred Lerdahl (*Tonal Pitch Space*, `wiki-lerdahl.md`); Witek et al. (2014, *PLOS ONE*, `PMC3989225`, Longuet-Higgins & Lee syncopation).
- **Spiral Array 3D Tonal Tension (Exact `midi-miner` Parameters):**
  - Map pitch-class index along the line of fifths ($C=0, G=1, D=2, F=-1, \dots$; MIDI mod 12 lookup `[0,-5,2,-3,4,-1,-6,1,-4,3,-2,5]`) to 3D helix point $P(k) = (r\sin(k\pi/2), r\cos(k\pi/2), k h)$ with **$r = 1.0, h = 0.4$**, triad/key centroid weights **$w = [0.536, 0.274, 0.190]$**, minor-key blending **$\alpha = \beta = 0.75$**.
  - For each beat/bar window $t$, compute the **Center of Effect (CE)** $c_t = \frac{1}{|W_t|}\sum_{p \in W_t} P(p)$ and extract Chew & Herremans's three tension ribbons:
    1. **Cloud Diameter ($D_t$):** $\max_{p, q \in W_t} \|P(p) - P(q)\|_2$ — vertical harmonic dissonance/color (triad vs seventh/altered/cluster).
    2. **Cloud Momentum ($M_t$):** $\|c_t - c_{t-1}\|_2$ — harmonic progression velocity (static chord drone yields $M_t \approx 0$).
    3. **Tensile Strain ($T_t$):** $\|c_t - T_{\text{key}}\|_2$ — distance from estimated tonal key center (tracks departure, climax, and cadential resolution).
  - **Macro Tension Arc Criteria:**
    - Harmonic movement: $\text{mean}(M_t) \ge 0.15$ (prevents 1-chord static vamps).
    - Dramatic range: $\max(T_t) - \min(T_t) \ge 0.30$ and climax peak located inside `[30%, 88%]` of the piece (rising build + resolution).
    - Cadential release: final bar tensile strain $T_{\text{end}} \le 0.70 \cdot \max(T_t)$ (resolves rather than hanging abruptly).
- **Lerdahl's Tonal Pitch Space (TPS) Chord Distance:** Supplement Spiral Array with discrete functional distance $\delta(x, y) = i + j + k$ (region circle-of-fifths distance $i$, chord-root fifth-steps $j$, non-common basic-space pitch classes $k$). Average bar-to-bar $\delta \in [2.5, 9.0]$ distinguishes rich progressions (I–vi–ii7–V7–I, modal mixture, secondary dominants) from static I–I or I–V ping-pong ($\bar{\delta} < 2.0$).
- **Counterpoint & Voice-Leading Hygiene (Polyphonic Tracks):**
  - Extract ordered simultaneous pitch voices $(v_0 < v_1 < \dots < v_{m-1})$ across consecutive harmonic slices:
    - **Parallel P5 / P8 Violation Rate:** fraction of voice-pair transitions moving in similar motion ($\Delta v_a \cdot \Delta v_b > 0$) from one perfect 5th (`7 mod 12`) or octave (`0 mod 12`) to another. Target: **`<= 0.05`** (for contrapuntal/classical styles; advisory warning in rock/power-chord genres).
    - **Contrary + Oblique Motion Ratio:** fraction of outer-voice (soprano vs bass) transitions with $\Delta v_{\text{top}} \cdot \Delta v_{\text{bass}} \le 0$ (and not both 0). Target: **`>= 0.35`** (eliminates mechanical parallel block-chord planing!).
    - **Inner-Voice Smoothness:** mean absolute semitone step in harmony voices $\le 4.5$ semitones (avoids disjoint root-position jumping).
- **Rhythmic Syncopation Index & Micro-Expressive Groove (Witek et al. 2014, `PMC3989225`):**
  - Longuet-Higgins & Lee (1984) 4/4 16th-note metric weight grid: $W_{16} = [0, -4, -3, -4, -2, -4, -3, -4, -1, -4, -3, -4, -2, -4, -3, -4]$.
  - A note attacking at metrically weak step $i$ followed by a rest/tie across stronger step $j$ ($W[j] > W[i]$) contributes $(W[j] - W[i]) + 1$ syncopation units. Normalize by total onsets to obtain `syncopation_index`.
  - Witek et al. (2014) showed an **inverted-U Wundt groove curve** ($F(1.62, 79.15) = 15.73, p < 0.001$; movement–pleasure $r = 0.964$): **medium syncopation** maximizes engagement (`syncopation_index in [0.12, 0.65]` for rhythmic/groove styles; `>= 0.04` even for classical phrasing).
  - **Expressive Velocity & Articulation Variance:** Mechanical MIDI has `velocity_std == 0.0`; BachBit QA v2 requires `velocity_std >= 0.04` (and `dur_ratio_std >= 0.05`) across melodic/percussive tracks!

### Pillar 5: Acoustic Evolution & Dynamic Contrast
- **Primary Sources:** EBU R128 v5.0 / Tech 3342 (`wiki-ebu-r128.md`); Meinard Müller FMP C6S1 (`fmp-spectral-flux.md`); Crest Factor (`wiki-crest-factor.md`).
- **EBU R128 Loudness Range (LRA):**
  - Cascade ITU-R BS.1770-5 K-weighting biquads (48 kHz pre-filter high-shelf + RLB high-pass).
  - Compute 3.0-second sliding short-term loudness windows $S_k$ (hop 100 ms / 10 Hz).
  - Apply dual gating: absolute threshold `-70.0 LUFS`, then relative threshold `integrated_short_term - 20.0 LU`.
  - Compute **`LRA = P95(S_gated) - P10(S_gated)`** (in LU).
  - Mechanical flat synth loops yield `LRA < 1.5 LU`; expressive dynamic pieces yield **`LRA >= 3.0 LU`** (ideal `3.5–14.0 LU`).
- **Log-Compressed Spectral Flux & Bar Timbral Variance (Müller FMP C6S1):**
  - STFT ($N = 2048$, hop $H = 512$, 4-term Blackman-Harris window), logarithmic compression $\mathcal{Y}(n, k) = \log(1 + 100\,|\mathcal{X}(n, k)|)$.
  - Half-wave rectified spectral flux: $\Delta_{\text{Spec}}(n) = \sum_{k=0}^{N/2} \max(0,\, \mathcal{Y}(n+1, k) - \mathcal{Y}(n, k))$.
  - Compute **Bar Spectral Centroid Coefficient of Variation** ($\mathrm{CoV}_c = \sigma_{\text{centroid}} / \mu_{\text{centroid}}$) and **Flux Dynamic Ratio** ($\text{P90}(\Delta_{\text{Spec}}) / \text{median}(\Delta_{\text{Spec}})$).
  - Static unmodulated synth oscillators yield $\mathrm{CoV}_c < 0.04$; evolving timbres (filter sweeps, orchestration changes, register shifts) achieve **`CoV_c >= 0.10`**!
- **Crest Factor & Peak-to-Loudness Ratio (PLR):**
  - `crest_factor_db = 20 * log10(sample_peak / rms)` and `plr_lu = true_peak_dbtp - integrated_lufs`.
  - Gate: `crest_factor_db in [8.0, 22.0] dB` and `plr_lu >= 7.0 LU` (rejects brickwalled/zero-attack organ-like flatness `< 6 dB` and degenerate click-only spikes `> 26 dB`).

---

## 3. BachBit Musicality QA v2 Design (`hoskinson/bachbit/verify_qa`)

### 3.1 Proposed MoonBit 1.0 RC1 Package Extension (Zero External Deps)
Add 4 pure MoonBit modules to `src/verify_qa/` importing `@score` (`ScoreV3`, `EventV3`) alongside existing `fft.mbt` and `qa_gate.mbt`:
- `src/verify_qa/idyom_lz.mbt` — Mini-IDyOM PPM\* (order-4 LTM+STM trie), LZ76 complexity, adjacent-phrase $\mathrm{NCD}_{\text{LZ}}$, pitch/IOI normalized Shannon entropy.
- `src/verify_qa/ssm_form.mbt` — Bar feature extraction, cosine SSM, short-period lag loop detector ($P \in \{1, 2, 4\}$), Foote Gaussian checkerboard novelty peak picker.
- `src/verify_qa/tonal_groove.mbt` — Chew Spiral Array (Cloud Diameter, Cloud Momentum, Tensile Strain + arc check), Lerdahl TPS distance, counterpoint parallel-5th/8th & contrary-motion auditor, Longuet-Higgins & Lee syncopation + velocity humanization check.
- `src/verify_qa/acoustic_evo.mbt` — ITU-R BS.1770-5 K-weighting biquads, Integrated LUFS, EBU R128 LRA (`P95 - P10`), FMP log-compressed spectral flux, bar centroid CoV, Crest Factor & PLR.
- `src/verify_qa/musicality_gate.mbt` — Composite `evaluate_musicality_qa(score, left, right, profile)` returning `MusicalityReport` with `verdict: "passed" | "failed"`, `musicality_score` (0–100), per-pillar sub-scores, and actionable defect codes!

```moonbit
///|
#derive(Debug, Eq)
pub(all) enum MusicalStyleProfile {
  ClassicalContrapuntal // strict parallel 5th/8th <= 5%, LRA >= 4.0 LU, syncopation >= 0.04
  ElectronicGroove      // medium syncopation [0.15, 0.65], LRA >= 3.0 LU, loop_lag <= 0.88
  AmbientEvolving       // higher timbral CoV >= 0.14, lower onset density, LRA >= 3.5 LU
}

///|
#derive(Debug, Eq)
pub(all) struct MusicalityReport {
  verdict : String              // exact 10-value vocabulary: "passed" or "failed"
  musicality_score : Double     // weighted composite [0.0, 100.0]
  technical_qa : AudioQaReport  // existing v1 NaN/TP/DC/RMS gate (must also pass!)
  mean_ic_bits : Double         // Mini-IDyOM mean surprisal
  ic_std_bits : Double          // Mini-IDyOM surprisal oscillation
  mean_entropy_bits : Double    // Mini-IDyOM predictive uncertainty
  lz76_norm : Double            // Normalized Lempel-Ziv complexity
  mean_phrase_ncd : Double      // Adjacent 4-bar phrase NCD_LZ
  max_short_loop_sim : Double   // max_{P in 1,2,4} SSM lag similarity
  foote_section_peaks : Int32   // Foote Gaussian checkerboard novelty peaks
  tensile_strain_range : Double // Spiral Array max(T) - min(T)
  mean_cloud_momentum : Double  // Spiral Array mean harmonic velocity
  cadential_release : Double    // T_end / max(T)
  parallel_p5_p8_rate : Double  // Counterpoint parallel 5th/8th violation rate
  contrary_motion_ratio : Double
  syncopation_index : Double    // Longuet-Higgins & Lee / Witek normalized index
  velocity_std : Double         // Expressive dynamics variation
  lra_lu : Double               // EBU R128 Loudness Range (P95 - P10)
  centroid_bar_cov : Double     // Timbral evolution across bars
  crest_factor_db : Double      // Peak-to-RMS dynamic punch
  defects : Array[String]
}
```

### 3.2 Exact BachBit Musicality QA v2 Gate Threshold Matrix (Pieces $\ge 16$ Bars)

| # | Metric (Pillar) | Mechanical Loop Failure | Chaotic Noise Failure | BachBit QA v2 Pass Band | Weight | Defect Tag |
|---|---|---|---|---|---|---|
| 1 | **IDyOM Mean IC & Oscillation** | `IC < 1.1` or `IC_std < 0.45` bits | `IC > 4.6` or `H > 3.6` bits | `IC in [1.3, 4.2]` & `IC_std >= 0.55` | 20% | `flat_information_contour` / `chaotic_surprisal` |
| 2 | **SSM Loop Lag & Foote Novelty** | `max_lag(1,2,4) > 0.90` or `peaks < 2` | `mean_off_SSM < 0.18` | `max_lag <= 0.88` & `peaks >= 2` | 20% | `loop_trap_detected` / `missing_macro_form` |
| 3 | **LZ76 & Adjacent-Phrase NCD** | `LZ < 0.25` or `NCD < 0.15` | `LZ > 0.82` or `NCD > 0.88` | `LZ in [0.28, 0.75]` & `NCD in [0.20, 0.78]` | 15% | `monotonous_lz_complexity` / `repetitive_adjacent_phrases` |
| 4 | **Spiral Array Tension Arc & Counterpoint** | `T_range < 0.25` or `M_mean < 0.12` | `T_end/T_max > 0.85` (unresolved) | `T_range >= 0.30`, `M >= 0.15`, `T_end/T_max <= 0.70`, `contrary >= 0.35`, `p5p8 <= 0.05`* | 20% | `flat_tension_arc` / `excessive_parallel_fifths` |
| 5 | **Syncopation & Velocity Humanization** | `sync == 0` or `vel_std < 0.03` | `sync > 0.78` (meter lost) | `sync in [0.12, 0.65]` (groove) / `[0.04, 0.45]` (classical) & `vel_std >= 0.04` | 10% | `robotic_zero_syncopation` / `flat_midi_velocity` |
| 6 | **Acoustic LRA, Timbral CoV & Crest** | `LRA < 2.0 LU` or `CoV < 0.06` or `Crest < 6 dB` | `Crest > 25 dB` | `LRA >= 3.0 LU`, `CoV >= 0.10`, `Crest in [8, 22] dB`, `PLR >= 7 LU` | 15% | `flat_dynamic_lra` / `static_timbral_centroid` |

*\*`parallel_p5_p8_rate <= 0.05` enforced as hard gate in `ClassicalContrapuntal` profile and advisory warning in `ElectronicGroove` / `AmbientEvolving`.*
**Overall Gate Rule:** `verdict = "passed"` iff `technical_qa.verdict == "passed"`, zero hard musicality defects, AND `musicality_score >= 70.0 / 100.0`!

### 3.3 Closing the Loop: Generative Optimization (MorpheuS Pattern)
Inspired by Herremans & Chew's *MorpheuS* (`arXiv:1812.04832`), BachBit should use `evaluate_musicality_qa` not merely as a post-hoc CI check, but as a **fast deterministic fitness oracle during composition generation**:
1. Generate candidate multi-section `ScoreV3` variations (varying B-section key/mode, motif inversions, syncopation density, voice-leading paths, filter/velocity automation curves).
2. Score candidates symbolically (`Mini-IDyOM + SSM + LZ76/NCD + Spiral Array + Counterpoint + Syncopation` runs in `< 5 ms` per 32-bar piece in native MoonBit!).
3. Reject any candidate with `loop_trap_detected` or `flat_tension_arc`, then verify the rendered stereo audio passes both **Technical QA v1** AND **Acoustic Evolution (LRA + Spectral Flux + Crest)**!

### 3.4 Mandatory Acceptance & Negative-Control Tests (for Wave 5 Build)
- **Positive Control:** 16-bar Bach-style two-part invention / A–B–A' chorale with velocity phrasing, filter sweep, and cadential resolution -> `verdict == "passed"`, `musicality_score >= 78.0`, `foote_section_peaks >= 2`, `max_short_loop_sim < 0.80`, `lra_lu >= 3.5`.
- **Negative Control 1 (Loop Trap):** 1-bar constant-velocity C-major arpeggio repeated 16× -> `verdict == "failed"`, defects include `"loop_trap_detected"`, `"flat_information_contour"`, `"monotonous_lz_complexity"`, `"flat_midi_velocity"`, `"flat_dynamic_lra"`.
- **Negative Control 2 (Random Chaos):** Uniformly random chromatic pitches and durations -> `verdict == "failed"`, defects include `"chaotic_surprisal"`, `"incoherent_phrase_discontinuity"`.
- **Negative Control 3 (Parallel Planing / Static Harmony):** Constant C-major block triad shifting in parallel fifths -> `verdict == "failed"`, defects include `"excessive_parallel_fifths"`, `"flat_tension_arc"`.
