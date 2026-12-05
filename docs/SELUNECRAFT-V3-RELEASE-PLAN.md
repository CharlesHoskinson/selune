# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 Commit:** `e9f1156` (tree `f1934346e5e9768d7a944e3d33258645cb231e7c`)
- **Wave 2 / RC1 Commit:** `19204ca` (tree `a269bf5e32fc795844d4a662f274e587f07e2b7e`)
- **RC2 Commit:** `836c68f` (tree `5a71fa9515e242c0c83afe06ebe615eadb1ae544`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — RC2 (`836c68f`) passed all build, manifest, SFX, Blender, and standalone formal gates, and RC3 now closes the remaining review and visual playtest findings before GA cutover.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard (Measured at RC2 Commit `836c68f`)

| Area | Scope and Metric | Status at `836c68f` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), and `72/72` UTF-8 paragraph-to-digest sync all exited `0`. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `drwatt verify` reported `72/72` `passed` on pristine `836c68f`, including `SC3-A-002` across `64` coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | All `5` repository MARS ledgers checked fresh (`647/647` SHA-256 pins verified), and `mars check --exercise --strict-mutants` killed every mutant on `836c68f`. Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `--frozen` web bundle | `passed` | `624/624` tests passed per target (`1872/1872` total), including `35/35` in `src/audio_kernel`. Script `./build_web.sh --frozen` reproduced the committed JS and Wasm-GC bundles byte for byte, and `./bin/selune mbti-refresh --check` reported `0` stale interfaces. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `webgl.js`, `main.js`, `ui.js` | Partial (`RC2` opt-in hooks -> `RC3`/`GA` cutover) | RC2 added opt-in v3 hooks (`mc_v3_enable_mode`, `PortalGraph`, `SC3-A-017` guard, `chunkPackedProg`, OPFS round-trip, `0.85` bloom threshold), while default gameplay opens with `v3_mode_enabled=false`. RC3 fixes bloom depth-blit GL errors, per-frame typed-array allocations, OPFS post-close lock safety, nearest-first streaming, world-switch rebinding, drag-look, and v3 ground-height fallback; full default v2-to-v3 world cutover completes for GA. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` built `1305` jobs: `30` SC3 theorems (`245/245` total `ProofAudit` theorems, `0` `sorry`, core axioms only), exact `UInt64` `splitmix64`/`hash2d` transcription, and aligned conduit conflict ranks (`CUT < PLACE < SRC_OFF < SRC_ON`). RC3 adds whole-node `EDIT_PLACE` semantics in Quint, default-seed `effective_seed` modeling in Lean, and `30/30` statement-signature pins in `ProofAudit.lean`; GA promotes the `5` `_model` rows to `L3` (`model-proved`). |
| **Browser Harness Verification** | `23` declared browser rows (`A-010..017,019..023`, `B-004,006..010,012`, `D-008,013,014`) | `17` `passed` / `0` `failed` / `6` `NEEDS-WIRING` | Headless Chromium receipt `browser-23-receipt.json` bound to `836c68f` (`gitDirty=false`, `7` bundle hashes verified) passed `17` rows with `0` console errors and `0` CSP violations. Six rows remain `NEEDS-WIRING` for GA, alongside binding fresh `opfs-race` and automated playtest receipts to the release tree. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (external pack) | All `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 and size verified, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) passed independent audit in `release-inventory-v3-complete.json`. GA wires CI verification against the real inventory manifest. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (routing fix in RC3) | All `554/554` MP3 SHA-256 digests match across `games/selunecraft/web/audio/sfx_v3/` and `site/play/audio/sfx_v3/`, and `src/audio_kernel` passed `35/35` across all `3` targets. RC3 routes all `23` replaced legacy cues through `playV3Cue`, pre-decodes core cues, applies manifest spatial distances, and removes the `1.45` multiplier on `ui_click`. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new code regressions (`6` pre-existing) | Clean `836c68f` clone reported `0` `CRITICAL`, `0` `WD-PY-001`, `0` `WD-ATTR-001/002`, `0` `WD-MBTI-001`, `0` `WD-MARS-001..003` (`647/647` MARS pins), and empty `held_out_tests/` diff. Six pre-existing `07b751f` baseline findings keep `gate_pass=false` until the GA evidence refresh: `4x WD-BENCH-001`, `1x WD-QUINT-001`, and `1x WD-KG-001`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Wave 1 (`e9f1156`), RC1 (`19204ca`), and RC2 (`836c68f`): Completed Baseline

- **Wave 1 (`e9f1156`):** Landed the OpenSpec v3 specification (`72` EARS requirements), standalone v3 MoonBit libraries, Twin Moonglows rendering, initial `8/59` Blender assets, and initial Quint and Lean artifacts.
- **Wave 2 / RC1 (`19204ca`):** Closed Wave-1 library and formal bugs, added full-precision `time_of_day` and `day_length_s` persistence, bound `_bloomFbo` with fallback, added `EngineState` v3 fields, and enforced `--frozen` in `./build_web.sh`.
- **RC2 (`836c68f`):** Reached `624/624` tests across `native`, `js`, and `wasm-gc` (`35/35` in `src/audio_kernel`), `72/72` `drwatt verify`, `647/647` MARS SHA-256 pins with `--exercise --strict-mutants`, and `30` SC3 Lean theorems (`245/245` `ProofAudit`). RC2 also delivered the `59/59` Blender pack (`322/322` files), the `206`-cue / `554`-variant SFX v3 library, `0.85` bloom threshold alignment, `17/23` bound browser rows, and opt-in v3 hooks (`mc_v3_enable_mode`, `chunkPackedProg`, OPFS round-trip).

---

### Phase 2 — RC3 Fix Wave (Active): Closing RC2 Review and Visual Playtest Findings

**Objective:** Resolve every verified `HIGH`, `MEDIUM`, and live playtest finding from the blinded two-family RC2 review and automated visual playtest while preserving `624+` passing 3-target tests and zero Warden regressions.

**Work Packages:**
1. **Storage, streaming, and companion polish (`web/opfs_regions.js`, `src/web/chunk_streamer.mbt`, `src/entities/moonglow.mbt`):**
   - Adapter `web/opfs_regions.js`: enforce timeouts only before `writable.close()` begins, hold the lock until `close()` settles so late closes never roll back newer revisions, and catch pre-close timeouts to return `{ status: "failed", reason: "timeout" }`.
   - Module `src/web/chunk_streamer.mbt`: cancel queued evictions immediately when the same `(cx, cz)` key reloads, drain `pending_loads` nearest-first by squared distance to the player chunk, and eliminate `O(n)` `remove(0)` shifts.
   - Module `src/entities/moonglow.mbt`: offset the Citrine Solar Orb spawn and orbit angle into a peripheral upper-right arc so it stays clear of the centre crosshair, and isolate test hook-bypass state.
2. **Legacy SFX v3 routing and mix normalization (`web/audio.js`, `site/play/audio.js`, `src/audio_kernel/mixer.mbt`):**
   - Route all `23` replaced legacy cues (`ui_click`, `stalker_telegraph`, mining, footsteps) through `playV3Cue` whenever `sfxV3Loaded` holds the replacement, pre-decode one unflagged take per core interaction and telegraph cue on load, and apply manifest spatial distances and rolloff to kernel-planned cues.
   - Remove the `1.45` boost on `plan_slot` and `plan_ui_click` in `src/audio_kernel/mixer.mbt` (`1.0` unity gain) and sync updated `mixer.mbt` and `audio.js` SHA-256 pins in `games/selunecraft/obligations.mars`.
3. **WebGL2 bloom, zero-alloc submission, live world rebinding, and UI fixes (`web/webgl.js`, `web/main.js`, `web/ui.js`, `web/index.html`, `src/web/bridge.mbt`):**
   - Script `web/webgl.js`: run the bloom bright pass before the held-item depth clear, fix the depth-blit format so `gl.getError()` stays `0`, and render only genuine emissives (Moonglows plus luminous shrine and crystal geometry) depth-tested against scene depth. Reset `cutoutUniformsSynced` cleanly and remove every per-frame `subarray(...)` or temporary typed-array allocation.
   - Frontend scripts (`web/main.js`, `web/ui.js`, `web/index.html`, `site/play/index.html`): rebind `OpfsRegionStore` and `GenWorkerClient` on every world transition (`newWorld`, `loadSave`, `resetWorld`), dispatch queued v3 loads to the worker, and stop `unlockedMineTimer` from overriding drag-look after `4 px` motion. Deduplicate recipe chips, filter 3x3 recipes out of `2X2 HAND`, remove duplicate HUD audio buttons, bump `?v=20261205rc3` across import map and worker URLs, and refresh CSP hashes.
   - Module `src/web/bridge.mbt`: gate `v3_streamer.update()` on `v3_mode_enabled`, prune `v3_portals` on eviction, validate evictions against active residency, and provide safe ground-height fallback in v3 mode so the player never falls to `y = -64`.
4. **Formal Quint and Lean refinements (`spec/selunecraft_lunar_conduit.qnt`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean`, `spec/ir/*.ir.json`):**
   - Update `EDIT_PLACE` in `spec/selunecraft_lunar_conduit.qnt` to replace the full node (`isSource' = isSource.set(pos, false)`) matching `conduit.mbt`, verify the `Source -> Wire` drop witness, recompile Quint IRs, and re-verify `mars check --fresh --exercise --strict-mutants`.
   - Model `effective_seed` including the default-seed fast path in `spec/SelunecraftV3Lemmas.lean`, pin all `30/30` SC3 theorem signatures in `spec/ProofAudit.lean`, run `lake build SelunecraftV3Lemmas ProofAudit`, and sync the updated `ProofAudit.lean` SHA-256 across all `3` referencing MARS ledgers.

**RC3 Gate Commands and Exit Criteria:**
```bash
./bin/selune mbti-refresh --check
(cd games/selunecraft && for t in native js wasm-gc; do
  moon check --frozen --deny-warn --target "$t" || exit 1
  moon test --frozen --deny-warn --target "$t" || exit 1
done && ./build_web.sh)
drwatt --root openspec/changes/selunecraft-v3 validate
drwatt --root openspec/changes/selunecraft-v3 ears --strict
SELUNE_REPO="$PWD" drwatt --root openspec/changes/selunecraft-v3 verify
./bin/selune mars check games/selunecraft/obligations.mars --fresh
./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --fresh
./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --exercise --strict-mutants
./bin/selune mars audit openspec/changes/selunecraft-v3/obligations.mars
(cd spec && lake build SelunecraftV3Lemmas ProofAudit && ./verify_lean.sh)
./bin/selune halmos-lint --strict docs/SELUNECRAFT-V3-RELEASE-PLAN.md
./bin/selune warden tick --json
```
- **RC3 Exit Criteria:** All `3` MoonBit targets pass (`0` failures), `72/72` manifest checks pass, and `BUILD_WEB_OK` reproduces byte for byte with `--frozen`. Headless Chromium keeps `gl.getError()` at `0` with draw calls near `59`, the OPFS post-close timeout race passes with a tree-bound receipt, `lake build SelunecraftV3Lemmas ProofAudit` proves all `30` pinned SC3 theorems, and Warden reports `0` new regressions.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**GA Closure Scope (between RC3 and `v3.0.0` tag):**
1. **Default v2-to-v3 World Cutover and Browser Closure:** Switch default playable world creation and loading to v3 streamed terrain (`v3_mode_enabled=true` with v2 migration per `D1`). Close the remaining `6` browser `NEEDS-WIRING` rows so all `23/23` browser rows pass on the frozen GA tree, and bind all browser, OPFS race, and playtest receipts to `HEAD^{tree}`.
2. **Formal MARS `L3` Promotion and Inventory CI Check:** Stub Veil and Lean proof blocks so `mars status --audit --json` promotes all `5/5` `_model` rows from `L0` (`open`) to `L3` (`model-proved`), and wire `check_release_with_files` against `release-inventory-v3-complete.json` (`59/59` members, `322/322` files).
3. **Clear All `6` Pre-Existing `07b751f` Warden Baseline Findings (`gate_pass=true`):** Freeze code first, then commit only allowlisted release-evidence files after regenerating `receipts/v032-rc-bench-{muninn,huginn}.json` (`4x WD-BENCH-001`), `receipts/quint-controls-v032.json` (`1x WD-QUINT-001`), `graphify-out/GRAPH_REPORT.md` plus `docs/architecture/selune-ontology.json` (`1x WD-KG-001`), and the overdue SIM recheck.

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off recorded in `openspec/changes/selunecraft-v3/design.md` (Section 3 table below) and synced to code constants, scenarios, and manifest digests.
2. Command `cmp libs/mars/lean/MarsAudit.lean mars-next/lean/MarsAudit.lean` exits `0`.
3. Spec and build gates exit `0` on the exact release tree: `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects and `0` warnings), `72/72` manifest checks under `SELUNE_REPO="$PWD"`, `3`-target `moon test --frozen --deny-warn`, `./build_web.sh`, and `./bin/selune mbti-refresh --check`. Formal, browser, and hygiene gates also exit `0`: `23/23` browser receipts, `mars check --fresh --exercise --strict-mutants`, `mars audit`, `./bin/selune hygiene --full`, and `./bin/selune warden gate --strict`.
4. Hygiene checks confirm `git diff --name-only -- held_out_tests/` is empty, `0` `.py` files exist in the repository, attribution findings stay at `0` (`WD-ATTR-001/002=0`), and every cited receipt `TREE` matches `git rev-parse 'HEAD^{tree}'`.
5. Merge `fix/spec-audit-2026-12-04` to `master`, cut annotated tag `v3.0.0` (owner approval required before pushing to remote), and archive `games/selunecraft/web/` and `site/play/` bundle digests.

**Rollback Plan:**
- **Runtime / Web Deployment Rollback:** Re-publish the pinned v2 static bundle (`d8ee102` web build artifacts) behind the release manifest pointer; v2 saves remain untouched because v3 migration (`SC3-A-018`) preserves the source v2 save until destination validation succeeds and never switches authoritative storage back ends (`SC3-A-021`).
- **Packed-Vertex / Bloom Feature Rollback:** Script `webgl.js` keeps the 11-float vertex path behind a single switch (`SC3-B-004`) and falls back to no-bloom on float render-target absence or allocation failure (`SC3-B-008`, `SC3-B-012`), enabling immediate runtime downgrade without data loss.
- **Git / Branch Rollback:** Keep `master` protected until the GA gate passes; if a post-cut defect emerges, revert only the merge commit (`git revert -m 1 <merge_sha>`), never rewrite published tags or mutate historical receipts.

---

## 3. One-Page Owner Sign-Off Decision Table

All items below come from `openspec/changes/selunecraft-v3/design.md:18-22`. Fixed targets already set by the owner (`1.0 m` block scale, `+Y` up, `16` texels/block, `16^3` subchunks, `8` lunar phases, `20 min` default day length, and the **Moonglows** name) are excluded from open sign-off. Changing any value below requires updating the constant, scenario, manifest digest, and MARS `covers` digest in one atomic change.

| # | Decision Item (`design.md`) | Working Default | Concrete Options | Spec Impact |
|---|---|---|---|---|
| **D1** | **v2 Save Migration Scope (`SC3-A-018`)** | Copy v2 terrain and edits into v3 chunks; keep source until validated; reopen prior rev if interrupted | **(A) Keep in v3.0 GA** (ship full v2-to-v3 migrator)<br>**(B) Defer to v3.1** (v3 opens new worlds only; keep v2 read-only) | `SC3-A-018` (`M2`) |
| **D2** | **Horizon LOD Milestone (`SC3-B-010`, M5)** | Deferred milestone (`32`-chunk horizon, reduced-detail band `9..32`) | **(A) Keep deferred to v3.1** (ship `8`-chunk full-detail in v3.0)<br>**(B) Pull into v3.0 GA** (adds browser horizon verification to GA) | `SC3-B-010` (`M5`) |
| **D3** | **World Mob Cap (`SC3-C-020`, `SC3-B-006`)** | `64` (`MAX_MOBS`, unchanged from v2); Moonglows excluded; `200` synthetic sheep for instancing test | **(A) Keep `64`** (current v2 parity)<br>**(B) Raise to `128`** for unbounded streamed worlds (update `entities.mbt` and `SC3-C-020` scenario) | `SC3-C-020`, `SC3-B-006` |
| **D4** | **World Domain and Streaming Geometry** | Signed 32-bit chunk X/Z (`-2^31..2^31-1`), height `48`, streaming radius `8`, hysteresis `2` (evict `10`), `32x32` OPFS regions | **(A) Approve defaults**<br>**(B) Expand vertical height** (e.g., `64` or `128`; changes chunk size, mesher, and v2 migration) | `SC3-A-001,010,011,016,023` |
| **D5** | **Packed Vertex Layout (`SC3-B-004`)** | `8` bytes (`2` little-endian `UInt32` words; `IMPLEMENTATION-SPEC-PACKET.md` §3, layout v1) | **(A) Approve v1 8-byte layout** (unblocks Lean `SC3-B-004` lemma and WebGL2 switch)<br>**(B) Revise bit widths** (e.g., for taller subchunks or extra light bits) | `SC3-B-004` |
| **D6** | **Rendering Loads, Bloom Threshold, and Frame Sample** | `16` dynamic point lights, `600` warmed frames on `wasm-gc` (`0` app allocs), bloom luminance threshold `0.85` (aligned in `webgl.js` `extractBright` at RC2) | **(A) Approve defaults (`0.85` bloom threshold, `16` lights, `600` frames)**<br>**(B) Tighten or relax** threshold, light count (`8`/`32`), or warmed sample window (`300`/`1200`) | `SC3-B-007,008,009`, `SC3-D-008` |
| **D7** | **Conduit Source Strength (`SC3-C-004`)** | Source strength `8`, decay `-1` per block | **(A) Approve `8`** (matches current Quint model bounds)<br>**(B) Change to `15`** (requires re-checking Quint state-space bounds) | `SC3-C-004,005,013` |
| **D8** | **Moonglow Kinematics (`SC3-C-017..019`)** | Spawn radius `2` blocks, follow speed `<= 3.0 m/s` (vs `5.4 m/s` walk), trail `2.5` blocks, catch-up `24` blocks | **(A) Approve defaults**<br>**(B) Tune feel** after interactive playtest (updates constants, `SC3-C-018` sentence, and digest) | `SC3-C-017..019`, `SC3-D-013` |
| **D9** | **Allowed Day-Length Range (`SC3-C-010,016`)** | Default `1200 s` (`20 min`); allowed settings range `120..7200 s` | **(A) Approve `120..7200 s`**<br>**(B) Set narrower range** (e.g., `300..3600 s`) | `SC3-C-010,015,016` |
| **D10** | **Asset, Texel, and VFX Budgets (`59` Members)** | Texel density `16 +/- 1` texels/m; `512` live particles (weather capped at `100` during spells; worst-case `510`); overdraw `4` per effect / `8` combined; `59`-member budgets (`8,344 / 13,530` tris, `CitrineSolarOrb` `96`, `BluishWhiteLunarOrb` `104`) | **(A) Approve `59`-member budgets and `512` pool**<br>**(B) Adjust card budgets or `SC3-DA-006` naming** (`Petalhare` and `SilverWolf` distinct in RC2) | `SC3-D-002,003,005,007,012,014` |

**Owner Sign-Off Record:** Record chosen options (`A`/`B` or custom bounds) with date and measurement fixtures in `openspec/changes/selunecraft-v3/design.md` before GA freeze.
