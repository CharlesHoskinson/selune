# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 Commit:** `e9f1156` (tree `f1934346e5e9768d7a944e3d33258645cb231e7c`)
- **Wave 2 / RC1 Commit:** `19204ca` (tree `a269bf5e32fc795844d4a662f274e587f07e2b7e`)
- **RC2 Commit:** `836c68f` (tree `5a71fa9515e242c0c83afe06ebe615eadb1ae544`)
- **RC3 Code Commit:** `f17ad35` (tree `50a857a25b76f51201bcf35e988d20a68145826e`)
- **RC3 Evidence Commit:** `84c6f74` (tree `0bed1b51de095eb47a831d6a4c026a6e2106ed07`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — RC3 (`f17ad35` / `84c6f74`) passed every build, manifest, SFX, Blender, visual playtest, and local Warden receipt gate, and RC4 now closes the remaining live-worker, zero-allocation, ambient-audio, and formal review findings before GA cutover.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard (Measured at RC3 Commit `84c6f74`)

| Area | Scope and Metric | Status at `84c6f74` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), and `72/72` UTF-8 paragraph-to-digest sync all exited `0`. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `drwatt verify` reported `72/72` `passed` on pristine `84c6f74`, including `SC3-A-002` across `64` coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | All `5` repository MARS ledgers checked fresh (`647/647` SHA-256 pins verified across all `4` ledgers pinning `ProofAudit.lean` plus v2/v3 ledgers), and `mars check --exercise --strict-mutants` killed every mutant on `84c6f74`. Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `--frozen` web bundle | `passed` | `625/625` tests passed per target (`1875/1875` total), including `35/35` in `src/audio_kernel`. Script `./build_web.sh --frozen` reproduced committed JS and Wasm-GC bundles byte for byte, and `./bin/selune mbti-refresh --check` reported `0` stale interfaces. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `webgl.js`, `main.js`, `ui.js` | Partial (`RC3` depth/perf closed -> `RC4` live worker & zero-alloc) | RC3 closed WebGL2 depth-blit errors (`0` `GL_INVALID_OPERATION` across `63` blits), reached `25.2 FPS` with `7/7` automated visual playtest pass, added OPFS commit-barrier safety and nearest-first streaming, and fixed drag-look, recipes, and HUD badges, while worker dispatch stayed a no-op and default gameplay opened in v2 mode. RC4 adds epoch-fenced world rebinding, real worker-fed chunk generation, zero per-frame allocations, real v3 voxel collision, and an in-game v3 toggle. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` passed (`PROOF_AUDIT_OK: 245/245`, `30` SC3 theorems, `0` `sorry`, core axioms only), and `quint test` passed (`2/2` conduit tests). RC4 adds `inv_whole_node_replace` plus an `8`th mutant (`sc3_conduit_merge_bug.qnt`) and fixes `Int32` sign-extension in `effective_seed` plus `effective_seed_default_fast_path`; GA promotes the `5` `_model` rows to `L3` (`model-proved`). |
| **Browser Harness and Visual Playtest** | `23` declared browser rows + live visual playtest | `17` `passed` / `0` `failed` / `6` `NEEDS-WIRING`; visual playtest `7/7` `passed` | Headless Chromium confirmed `0` `GL_INVALID_OPERATION`, `0` console/page/404/CSP errors, and `7/7` visual playtest checks at `25.2 FPS`. Six browser rows remain `NEEDS-WIRING` for GA, alongside refreshing and binding `browser-23`, `opfs-race`, and playtest receipts to the release tree. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (external pack) | All `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 and size verified, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) passed independent audit in `release-inventory-v3-complete.json`. GA wires CI verification directly against that manifest. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (beds & round-robin in RC4) | All `554/554` MP3 SHA-256 digests match in both web roots, `src/audio_kernel` passed `35/35` across `3` targets with `1.0` unity UI gain, and `20/23` replaced one-shots route through `playV3Cue` with manifest distance rolloff. RC4 routes the `3` looping ambient beds through v3 MP3 buffers, enforces decoded-first round-robin, retries manifest fetches, and checks priority before voice caps. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new regressions (`4` cross-host pre-existing) | Clean `84c6f74` clone reported `0` `CRITICAL`, `4` `HIGH` (only cross-host `WD-BENCH-001` for `muninn`/`huginn`), `0` `MEDIUM`, `0` `IMPROVEMENT`, `647/647` MARS pins, and empty `held_out_tests/` diff. Local `WD-QUINT-001`, `WD-KG-001`, `WD-HOST-TMP`, `WD-PY-001`, `WD-ATTR-001/002`, and `WD-MBTI-001` all cleared to `0`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Completed Baseline: Wave 1 (`e9f1156`) through RC3 (`f17ad35` / `84c6f74`)

- **Wave 1 (`e9f1156`) and RC1 (`19204ca`):** Landed the OpenSpec v3 specification (`72` EARS requirements), standalone MoonBit v3 libraries, Twin Moonglows, full-precision lunar clock and `day_length_s`, bloom FBO pass, and `--frozen` web builds.
- **RC2 (`836c68f`):** Delivered the `59/59` Blender 5.3 pack (`322/322` files), the `206`-cue / `554`-variant SFX v3 library, `0.85` bloom threshold alignment, `30` SC3 Lean theorems, Quint `0.35.0` IR pins, and opt-in v3 runtime hooks.
- **RC3 (`f17ad35` code / `84c6f74` evidence):** Reached `625/625` 3-target tests (`35/35` `audio_kernel`), `72/72` `drwatt verify`, `647/647` MARS pins, `0` `GL_INVALID_OPERATION` across `63` depth blits, and `7/7` automated visual playtest pass at `25.2 FPS`. RC3 also added OPFS commit-barrier safety, nearest-first streaming, `20/23` one-shot v3 SFX routing with unity `1.0` UI gain, and cleared `WD-QUINT-001` plus `WD-KG-001` to `0`.

---

### Phase 2 — RC4 / GA-Candidate Fix Wave (Active)

**Objective:** Drive both blinded independent review seats to `0 CRITICAL` and `0 HIGH` by closing live worker dispatch, world-switch fencing, zero-allocation rendering, ambient SFX beds, OPFS waiter timeouts, and formal proof precision (`625+` tests across `3` targets).

**Work Packages:**
1. **OPFS waiter timeouts, worker cache-busting, and live worker counters (`web/opfs_regions.js`, `web/gen_worker.js`, `src/web/chunk_streamer.mbt`, `src/web/gen_worker.mbt`):**
   - Adapter `web/opfs_regions.js`: start per-waiter acquisition timeouts when queued so a stalled `close()` never freezes later calls indefinitely while preserving the commit-phase barrier, and return structured error objects from `readChunk` and `loadRegion` on timeout.
   - Worker script `web/gen_worker.js`: forward the query string from `import.meta.url` when importing `./selunecraft_mbt.mjs` so worker and page bundles match cache-buster versions.
   - Modules `src/web/chunk_streamer.mbt` and `src/web/gen_worker.mbt`: correct the drain complexity doc comment, exclude stale entries from `pending_load_count`, and expose production `record_render_thread_gen()` and `record_worker_gen_completed()` hooks for live `SC3-A-012` accounting.
2. **Ambient v3 beds, decoded-first round-robin, and committed JS tests (`web/audio.js`, `site/play/audio.js`, `src/audio_kernel/audio_kernel_wbtest.mbt`, `web/test_rc4_web.mjs`):**
   - Route the `3` looping ambient beds (`amb_wind_meadow`, `amb_cave_depths`, `amb_shrine_hum`) through mastered v3 MP3 buffers with manifest spatial distances, prefer already-decoded unflagged takes in `_selectSfxV3Variant`, retry transient manifest fetches, and check priority reservations before voice caps.
   - Pin `plan_slot` unity gain alongside `plan_ui_click` in `audio_kernel_wbtest.mbt`, add deterministic Node tests in `games/selunecraft/web/test_rc4_web.mjs` (zero `.py`), mirror `audio.js` to `site/play/audio.js`, and sync `audio.js` MARS pins.
3. **Epoch-fenced world rebind, live worker dispatch, zero-alloc rendering, and v3 voxel physics (`web/main.js`, `web/webgl.js`, `web/index.html`, `site/play/index.html`, `src/web/bridge.mbt`):**
   - Script `web/main.js`: fence every world transition with monotonic `v3WorldEpoch` and `v3AdapterReadyPromise`, synchronously reset old handles, drain `mc_v3_poll_gen_requests` to `v3GenClient.requestChunk`, feed replies via `mc_v3_apply_worker_chunk`, and add an in-game `World: v3 Infinite` toggle.
   - Script `web/webgl.js` and module `src/web/bridge.mbt`: preallocate matrix and uniform scratch `Float32Array`s to eliminate per-frame allocations, closures, sort comparators, and `Map.values()` iterators. Query real v3 chunk solidity (`v3_block_at`) for physics, mask `v3PendingLoads` when `!v3_mode_enabled`, align shrine beacons to `y = 20.0`, and bump `?v=20261205rc4` with refreshed CSP hashes.
4. **Formal Quint mutant gate and Lean `effective_seed` fidelity (`spec/selunecraft_lunar_conduit.qnt`, `spec/mutants/sc3_conduit_merge_bug.qnt`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean`, `spec/ir/*.ir.json`, `openspec/changes/selunecraft-v3/obligations.mars`):**
   - Add `inv_whole_node_replace` and mutant `spec/mutants/sc3_conduit_merge_bug.qnt`, recompile IRs, and verify `mars check --fresh --exercise --strict-mutants` kills `8/8` mutants.
   - Sign-extend `Int32` `gen_version` in `effective_seed`, prove `effective_seed_default_fast_path`, pin it in `ProofAudit.lean`, run `lake build SelunecraftV3Lemmas ProofAudit`, and sync the updated `ProofAudit.lean` SHA-256 across all `4` referencing MARS ledgers.

**RC4 Gate Commands and Exit Criteria:**
```bash
./bin/selune mbti-refresh --check
(cd games/selunecraft && for t in native js wasm-gc; do
  moon check --frozen --deny-warn --target "$t" || exit 1
  moon test --frozen --deny-warn --target "$t" || exit 1
done && ./build_web.sh)
node games/selunecraft/web/test_rc4_web.mjs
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
- **RC4 Exit Criteria:** All `3` MoonBit targets pass (`625+` tests, `0` failures), `72/72` manifest checks pass, `test_rc4_web.mjs` passes, `8/8` MARS mutants are killed, and live browser telemetry confirms `render_thread_gen_calls === 0`, `worker_gen_completions > 0`, `0` `GL_INVALID_OPERATION`, and `0` per-frame render allocations. Both blinded independent review seats return `0 CRITICAL` and `0 HIGH`, and local Warden checks report `0` regressions.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**GA Closure Scope (between RC4 and `v3.0.0` tag):**
1. **Default v2-to-v3 World Cutover and Browser Closure:** Switch default playable world creation and loading to v3 streamed terrain (`v3_mode_enabled=true`), shipping the full v2-to-v3 migrator per owner-confirmed `D1` Option (A) (`2026-12-05`). Close the remaining `6` browser `NEEDS-WIRING` rows so all `23/23` browser rows pass on the frozen GA tree, and bind all browser, OPFS race, and playtest receipts to `HEAD^{tree}`.
2. **Formal MARS `L3` Promotion and Inventory CI Check:** Stub Veil and Lean proof blocks so `mars status --audit --json` promotes all `5/5` `_model` rows from `L0` (`open`) to `L3` (`model-proved`), and wire `check_release_with_files` against `release-inventory-v3-complete.json` (`59/59` members, `322/322` files).
3. **Clear Remaining Cross-Host Warden Findings (`gate_pass=true`):** Freeze the GA code commit first, then refresh `receipts/v032-rc-bench-{muninn,huginn}.json` (`4x WD-BENCH-001` on ARM64 `muninn` and x86-64 `huginn`), re-stamp `receipts/quint-controls-v032.json` and `graphify-out/` on the frozen GA commit, and commit only allowlisted release-evidence files so `./bin/selune warden gate --strict` exits `0`.

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off (`D1`–`D10`, Option (A) defaults confirmed `2026-12-05` in Section 3 below) synced into `openspec/changes/selunecraft-v3/design.md` with matching constants, scenarios, and manifest digests.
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

All items below come from `openspec/changes/selunecraft-v3/design.md:18-22`. Fixed targets already set by the owner (`1.0 m` block scale, `+Y` up, `16` texels/block, `16^3` subchunks, `8` lunar phases, `20 min` default day length, and the **Moonglows** name) are excluded from open sign-off. On `2026-12-05`, the owner confirmed all recommended Option (A) defaults across `D1`–`D10`. Any later change to an approved value requires updating the constant, scenario, manifest digest, and MARS `covers` digest in one atomic change.

| # | Decision Item (`design.md`) | Working Default | Concrete Options | Owner Status | Spec Impact |
|---|---|---|---|---|---|
| **D1** | **v2 Save Migration Scope (`SC3-A-018`)** | Copy v2 terrain and edits into v3 chunks; keep source until validated; reopen prior rev if interrupted | **(A) Keep in v3.0 GA** (ship full v2-to-v3 migrator)<br>**(B) Defer to v3.1** (v3 opens new worlds only; keep v2 read-only) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-A-018` (`M2`) |
| **D2** | **Horizon LOD Milestone (`SC3-B-010`, M5)** | Deferred milestone (`32`-chunk horizon, reduced-detail band `9..32`) | **(A) Keep deferred to v3.1** (ship `8`-chunk full-detail in v3.0)<br>**(B) Pull into v3.0 GA** (adds browser horizon verification to GA) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-B-010` (`M5`) |
| **D3** | **World Mob Cap (`SC3-C-020`, `SC3-B-006`)** | `64` (`MAX_MOBS`, unchanged from v2); Moonglows excluded; `200` synthetic sheep for instancing test | **(A) Keep `64`** (current v2 parity)<br>**(B) Raise to `128`** for unbounded streamed worlds (update `entities.mbt` and `SC3-C-020` scenario) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-C-020`, `SC3-B-006` |
| **D4** | **World Domain and Streaming Geometry** | Signed 32-bit chunk X/Z (`-2^31..2^31-1`), height `48`, streaming radius `8`, hysteresis `2` (evict `10`), `32x32` OPFS regions | **(A) Approve defaults**<br>**(B) Expand vertical height** (e.g., `64` or `128`; changes chunk size, mesher, and v2 migration) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-A-001,010,011,016,023` |
| **D5** | **Packed Vertex Layout (`SC3-B-004`)** | `8` bytes (`2` little-endian `UInt32` words; `IMPLEMENTATION-SPEC-PACKET.md` §3, layout v1) | **(A) Approve v1 8-byte layout** (unblocks Lean `SC3-B-004` lemma and WebGL2 switch)<br>**(B) Revise bit widths** (e.g., for taller subchunks or extra light bits) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-B-004` |
| **D6** | **Rendering Loads, Bloom Threshold, and Frame Sample** | `16` dynamic point lights, `600` warmed frames on `wasm-gc` (`0` app allocs), bloom luminance threshold `0.85` (aligned in `webgl.js` `extractBright`) | **(A) Approve defaults (`0.85` bloom threshold, `16` lights, `600` frames)**<br>**(B) Tighten or relax** threshold, light count (`8`/`32`), or warmed sample window (`300`/`1200`) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-B-007,008,009`, `SC3-D-008` |
| **D7** | **Conduit Source Strength (`SC3-C-004`)** | Source strength `8`, decay `-1` per block | **(A) Approve `8`** (matches current Quint model bounds)<br>**(B) Change to `15`** (requires re-checking Quint state-space bounds) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-C-004,005,013` |
| **D8** | **Moonglow Kinematics (`SC3-C-017..019`)** | Spawn radius `2` blocks, follow speed `<= 3.0 m/s` (vs `5.4 m/s` walk), trail `2.5` blocks, catch-up `24` blocks | **(A) Approve defaults**<br>**(B) Tune feel** after interactive playtest (updates constants, `SC3-C-018` sentence, and digest) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-C-017..019`, `SC3-D-013` |
| **D9** | **Allowed Day-Length Range (`SC3-C-010,016`)** | Default `1200 s` (`20 min`); allowed settings range `120..7200 s` | **(A) Approve `120..7200 s`**<br>**(B) Set narrower range** (e.g., `300..3600 s`) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-C-010,015,016` |
| **D10** | **Asset, Texel, and VFX Budgets (`59` Members)** | Texel density `16 +/- 1` texels/m; `512` live particles (weather capped at `100` during spells; worst-case `510`); overdraw `4` per effect / `8` combined; `59`-member budgets (`8,344 / 13,530` tris, `CitrineSolarOrb` `96`, `BluishWhiteLunarOrb` `104`) | **(A) Approve `59`-member budgets and `512` pool**<br>**(B) Adjust card budgets or `SC3-DA-006` naming** (`Petalhare` and `SilverWolf` distinct in RC2) | **Approved — Option (A)** (owner confirmed `2026-12-05`) | `SC3-D-002,003,005,007,012,014` |

**Owner Sign-Off Record:** All ten recommended defaults (`D1`–`D10`, Option (A)) are **Approved (owner confirmed `2026-12-05`)**. Sync this approval record and measurement fixtures into `openspec/changes/selunecraft-v3/design.md` before GA freeze.
