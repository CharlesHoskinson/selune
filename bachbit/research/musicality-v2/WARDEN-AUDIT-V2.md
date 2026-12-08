# Wave 4 Provenance & Isolation Audit — Selune Warden

- **Timestamp (UTC):** `2026-12-08T08:13:40Z` (epoch `1796717620`)
- **Target:** `/home/charl/code/walzer-moonbit-research/musicality-v2/`
- **Verdict:** `passed`
- **Sub-Verdicts:** Provenance=`passed` | BachBit Source Accuracy=`passed` | Isolation & Disk Hygiene=`passed`

---

## 1. Report Completeness & Source Provenance (`passed`)

- **Reports:** All 12 reports (`cell-01-euterpea-hsom.md` through `cell-12-musicality-metrics.md`) and 12 paired source manifests (`cell-01-sources.tsv` through `cell-12-sources.tsv`) exist under `cells/`.
- **Depth:** Non-trivial across every cell — `16,313–30,480` bytes (`135–307` lines, `2,068–3,990` words per report; `408 KiB` total directory size).
- **Master Corpus (`MASTER-SOURCES-V2.tsv`):**
  - SHA-256: `4104fc46807bbd907a064e1b3c10214f89c3cb3500b038c97999f0fc192a65e8` (`48,674` bytes)
  - Rows: `210` (`13–21` per cell), unique URLs: `196`, unique domains: `39` (`github.com` 77, `en.wikipedia.org` 33, `arxiv.org` 11, `ccrma.stanford.edu` 9, `viva.pressbooks.pub` 9, `doc.sccode.org` 7, `pmc.ncbi.nlm.nih.gov` 6, etc.).
  - Integrity: `0` malformed rows, `0` invalid or empty-payload SHA-256 hashes, `0` placeholder/local URLs.
  - Reconciliation: exact 1:1 set match with the union of all 12 `cell-XX-sources.tsv` files (`210 == 210` after stripping `cell-05-sources.tsv`'s single header row `cell\turl\tsha256\ttitle`).
- **Live-Fetch Consistency:** Of `10` URLs independently fetched by multiple cells, `9/10` yielded byte-for-byte identical SHA-256 hashes across cells (the `1/10` difference is `opusmodus.com/forums/documentation/omn-language-r2/`, expected for dynamic forum HTML). Three cross-URL identical digests correspond to mirrored `.lhs` files between `Euterpea/HSoM` and `aerohit/HSoM-modern`.
- **Report-to-TSV Alignment:** `210/210` TSV entries match corresponding repo/file/author/topic citations in their paired cell reports. (Advisory formatting note: raw `https://` URLs are kept in `cell-XX-sources.tsv` / `MASTER-SOURCES-V2.tsv` rather than inline in the `.md` prose, and `cell-05-sources.tsv` includes a header row whereas the other 11 per-cell TSVs are headerless.)

| Cell | Report | Bytes | Words | TSV Rows | Topic-Matched |
| --- | --- | ---: | ---: | ---: | ---: |
| cell-01 | `cell-01-euterpea-hsom.md` | 16,313 | 2,162 | 14 | 14/14 |
| cell-02 | `cell-02-kulitta-harmony.md` | 18,434 | 2,404 | 19 | 19/19 |
| cell-03 | `cell-03-macro-form.md` | 22,074 | 2,761 | 21 | 21/21 |
| cell-04 | `cell-04-timbral-evolution.md` | 16,363 | 2,068 | 16 | 16/16 |
| cell-05 | `cell-05-expressive-performance.md` | 22,278 | 2,857 | 21 | 21/21 |
| cell-06 | `cell-06-counterpoint-fugue.md` | 22,760 | 3,069 | 21 | 21/21 |
| cell-07 | `cell-07-orchestration-space.md` | 25,509 | 3,592 | 16 | 16/16 |
| cell-08 | `cell-08-livecoding-systems.md` | 30,480 | 3,990 | 18 | 18/18 |
| cell-09 | `cell-09-stochastic-fractal.md` | 21,410 | 2,732 | 16 | 16/16 |
| cell-10 | `cell-10-compositional-dsl.md` | 19,898 | 2,442 | 13 | 13/13 |
| cell-11 | `cell-11-sonic-realism.md` | 23,910 | 3,074 | 18 | 18/18 |
| cell-12 | `cell-12-musicality-metrics.md` | 21,375 | 2,811 | 17 | 17/17 |

---

## 2. `/home/charl/code/bachbit` Smoking-Gun Verification (`passed`)

- **Line-Citation Sweep:** `70/70` `file:line` references across all 12 reports resolve to existing files in `/home/charl/code/bachbit` with in-bounds line numbers (`0` missing files, `0` out-of-bounds ranges).
- **Direct Source Spot-Checks (Zero Fabrications Found):**
  - `src/dsl/moon.pkg:1` — 1-line `pkgtype(kind: "library")`; imports neither `time` nor `harmony` (Cell 08).
  - `src/dsl/eval.mbt:532-571` — `transform_every` handles only `"rev"`, `"fast2"|"fast"`, `"slow2"|"slow"` (Cell 08).
  - `src/dsl/eval.mbt:945-968` — rectangular `"during"` bar gating (`ev.bar_start >= s_bar && ev.bar_start < e_bar`) and scalar `"intensity"` range (Cell 08).
  - `src/engine/engine.mbt:148-178` — shared-orbit FX takes max of `room`, `delay`, `delayfb`, `duck` across tracks in an orbit (Cell 07).
  - `src/engine/engine.mbt:192-206` — calls only `@harm.parse_chord_symbol` and `@harm.voice_progression(..., min_midi=48, max_midi=76, voices=4)`; `tonnetz` and `score_progression_tension` have `0` references in `engine.mbt` (Cell 02).
  - `src/engine/engine.mbt:228-259` — full-slot duration `clamp_d(ev.bar_end - ev.bar_start, ...)` and hardcoded `(if is_downbeat { 0.94 } else { 0.80 }) + (vel_h - 0.5) * 0.14` clamped to `[0.55, 1.0]` (Cells 01, 03, 04, 05, 08, 10).
  - `src/engine/engine.mbt:324, 364` — discarded `let _ = @time.Rat::from_int(0)` and hardcoded `adaptive: @score.AdaptiveGraph::empty()` (Cells 01, 03).
  - `src/engine/engine.mbt:438-476` — `ActiveVoiceKind` omits `Wavetable`; `ActiveVoice` holds single `AdsrEnv` and immutable `freq_hz : Double` (Cell 04).
  - `src/engine/engine.mbt:570-641` — frozen `PolyBlepPulse(clamp_d(ev.pw, ...))`, static 2-op `TzfmSynth`, naked `WaveguideString` (`set_dispersion` calls=`0`), cold per-event `Kick808::new`/`Snare909::new`/`HiHatMetal::new`/`Clap909::new` (Cells 04, 05, 11).
  - `src/engine/engine.mbt:829, 965-975, 1070-1081` — constant-CPS frame quantization `base_frame + (ev.onset_cycles / score.cps * sr).round().to_int()`, immutable `v.freq_hz` to `osc.tick`/`ss.tick_stereo`/`fm.tick`, strict series orbit chain `ducker -> delay -> reverb -> imager` (Cells 04, 05, 07, 11).
  - `src/score/types.mbt:205-207, 379` — `mpe_bend`, `mpe_slide`, `automation : Array[AutoCurve]`, `MpeRouter`, `WavetableBank` each have `0` references in `src/engine/engine.mbt` (Cells 01, 04, 05, 10).
  - `src/physical/waveguide.mbt:90, 284-300`, `src/fx/reverb.mbt:135-155`, `src/fx/mastering.mbt:11-35`, `examples/bachbit-prelude.wzr:1-35` — `disp_coeff: 0.0`, uncoupled string `tick()`, FDN prime delays without early-reflection stage, symmetric ADAA1 `tanh`, 16-bar scalar `tempo 108` confirmed (Cells 01, 03, 11).

---

## 3. Repository Isolation & Disk Hygiene (`passed`)

- `/home/charl/code/selune`: HEAD=`dc89d0f`, `dirty=0`, worktrees=`2`.
- `/home/charl/code/bachbit`: HEAD=`500c6db`, `dirty=0`, worktrees=`1`.
- `/home/charl/code/selune-cells`: `dirty=0` (untouched).
- `/home/charl/code/selune-cells-music/hub.git`: bare=`true`, HEAD=`dc89d0f`.
- **Disk & Temp Hygiene:** `/`=`78%` (`215G` avail, `10%` inodes), disk-governor STOP=`absent` (`level=ok avail_gib=214 inode_pct=9`), `/tmp`=`56 KiB`, `musicality-v2/`=`408 KiB`, `0` lingering Wave 4 temp scrape files in `/tmp`, `~/.cache/ai-scratch`, or `musicality-v2/`.
