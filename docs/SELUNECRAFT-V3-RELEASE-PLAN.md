# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 through RC4 Commits:** `e9f1156` -> `19204ca` -> `836c68f` -> `f17ad35`/`84c6f74` -> `802bac2`/`11a31cf`
- **RC5 Code Commit:** `41ac919` (tree `aa2be53a53ee9836dc041bb24ea7c8350bbf5244`)
- **RC5 Evidence Commit:** `d54aa2c` (tree `e754064924a01d6c9803f01fd9e2668668cfebc4`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — RC5 (`41ac919` / `d54aa2c`) verified safe toggle-off relocation, swept falls (`y=24.000`), `v3->v2->v3` restore (`578` subchunks, `636` VAO deletes), real shrine pillars (`mask=15 -> 14`), post-read OPFS epoch fencing, and keyed gear pools. The active RC6 wave closes the final playable v3 movement, dry-spawn, fallback, and zero-alloc highs before GA cutover.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard (Measured at RC5 Commit `d54aa2c`)

| Area | Scope and Metric | Status at `d54aa2c` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), and `72/72` UTF-8 paragraph-to-digest sync all exited `0`. Owner `D1`–`D10` confirmation (`2026-12-05`) is recorded in `design.md`, and RC6 cleans `design.md` to `halmos-lint --strict` `0/0`. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `drwatt verify` reported `72/72` `passed`, including `SC3-A-002` across `64` coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | All `5` repository MARS ledgers checked fresh (`648/648` SHA-256 pins verified across all `4` ledgers pinning `ProofAudit.lean` plus v2/v3 ledgers), and `mars check --exercise --strict-mutants` killed `8/8` mutants (`32/32` matrix cells, `2/2` witnesses). Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Web Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `test_rc4_web.mjs` | `passed` | `628/628` tests passed per target (`1884/1884` total), including `35/35` in `src/audio_kernel`, plus `10/10` in `node games/selunecraft/web/test_rc4_web.mjs` (`useWebLocks: true` and per-emitter cooldowns). Script `./build_web.sh --frozen` reproduced bundles byte for byte, and `./bin/selune mbti-refresh --check` reported `0` stale interfaces. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `webgl.js`, `main.js`, `buf_js.mbt`, `gen_worker.js` | Partial (`RC5` toggle/shrine/OPFS closed -> `RC6` final highs) | RC5 verified safe toggle-off relocation, swept falls (`y=24.000`), `v3->v2->v3` restore (`578` subchunks, `636` VAO deletes), real shrine pillars (`mask=15 -> 14`), post-read OPFS epoch fencing, and `(gear_id, len)` gear pool keying. RC6 closes v3 movement sign parity, dry-ground spiral spawn and embedded toggle-off lift, 4-corner ceiling sweeps, per-chunk `fallback_sync_queue`, worker `onerror`/`4000 ms` timeout, zero-alloc matrix/sky exports with post-warmup `B-009`, and live `AudioEvent` `emitterId`. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/mutants/*.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` passed (`PROOF_AUDIT_OK: 246/246`, `31` SC3 theorems including sign-extended `Int32` `effective_seed` and `effective_seed_default_fast_path`, `0` `sorry`, core axioms only). Quint `0.35.0` killed `8/8` strict mutants including `sc3_conduit_merge_bug.qnt`. GA commits fresh SC3 receipts and promotes the `5` `_model` rows to `L3` (`model-proved`). |
| **Browser Harness and Visual Playtest** | `23` declared browser rows + live visual playtest | `17` `passed` / `0` `failed` / `6` `NEEDS-WIRING` | Commit-bound `d54aa2c` receipt (`tree e7540649`, `gitDirty=false`, all `11` SHA-256s pinned) passed `17` rows with `0` HTTP 404s, `0` console/page errors or warnings, `0` GL errors, `shrinePillarMask=15`, `v3AllocClean=true` over `72` warmed frames, and `v3->v2->v3` restore. Six rows remain `NEEDS-WIRING` for GA. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (external pack) | All `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 and size verified, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) passed independent audit in `release-inventory-v3-complete.json`. GA wires CI verification directly against that manifest. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (live `emitterId` in RC6) | All `554/554` MP3 SHA-256 digests match in both web roots, `23/23` legacy cues and `3` ambient beds route through mastered v3 buffers with decoded-first round-robin, manifest retry, priority-before-caps, and per-emitter cooldown keys. RC6 threads `emitter_id` from `bridge.mbt` `AudioEvent` through `consumeEvents` in `audio.js`; GA wires remaining gameplay cues and extends the Quint SFX registry. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new regressions (`4` cross-host pre-existing) | Clean `d54aa2c` state reported `0` `CRITICAL`, `4` `HIGH` (only cross-host `WD-BENCH-001` for `muninn`/`huginn`), `0` `MEDIUM`, `0` `IMPROVEMENT`, `648/648` MARS pins, and empty `held_out_tests/` diff. Local `WD-QUINT-001`, `WD-KG-001`, `WD-HOST-TMP`, `WD-PY-001`, `WD-ATTR-001/002`, and `WD-MBTI-001` remain `0`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Completed Baseline: Wave 1 (`e9f1156`) through RC5 (`41ac919` / `d54aa2c`)

- **Wave 1 (`e9f1156`) to RC3 (`f17ad35` / `84c6f74`):** Landed the OpenSpec v3 specification (`72` EARS requirements), standalone MoonBit v3 libraries, Twin Moonglows, and the `0.85`-threshold bloom FBO (`0` GL errors). These waves also shipped the `59/59` Blender pack (`322/322` files), the `206`-cue / `554`-variant SFX v3 library, OPFS commit-barrier safety, and cleared local `WD-QUINT-001` and `WD-KG-001` findings to `0`.
- **RC4 (`802bac2` / `11a31cf`):** Delivered live worker-fed chunk generation (`289` completions), epoch-fenced world switches, OPFS waiter timeouts, `3` ambient v3 beds, `8/8` strict Quint mutants (`32/32` cells), `31` SC3 Lean theorems (`246/246` `ProofAudit`), and an in-game v3 toggle.
- **RC5 (`41ac919` code / `d54aa2c` evidence):** Reached `628/628` 3-target tests, `10/10` `test_rc4_web.mjs`, `72/72` `drwatt verify`, `648/648` MARS pins, and an `11`-hash commit-bound browser receipt (`17/23` `passed`, `0` errors). RC5 closed safe toggle-off relocation, swept falls (`y=24.000`), `v3->v2->v3` restore (`578` subchunks, `636` VAO deletes), real shrine pillars (`mask=15 -> 14`), post-read OPFS epoch fencing, keyed gear pools, per-emitter SFX cooldowns, and `D1`–`D10` sync in `design.md`.

---

### Phase 2 — RC6 Surgical Fix Wave (Active)

**Objective:** Close the final playable v3 movement, dry-spawn, per-chunk worker fallback, ceiling-sweep, zero-alloc matrix/sky, and live `emitterId` findings across `628+` passing 3-target tests and zero local Warden regressions.

**Work Packages:**
1. **Per-chunk fallback queue, worker timeout/death handling, and event-counted buffer rings (`src/web/{chunk_streamer,buf_js,buf_other,frame_alloc}.mbt`, `web/gen_worker.js`):**
   - Module `src/web/chunk_streamer.mbt`: add `fallback_sync_queue`, move retry-exhausted keys into `fallback_sync_queue` (never dropping them), count it in `pending_load_count()`, and expose `drain_fallback_sync_loads(max_count)` plus `clear_in_flight_to_pending` so only exhausted keys use sync fallback.
   - Worker script `web/gen_worker.js`: set `this._workerDead = true` (`isAvailable` false) on `onerror` or load failure, rejecting current and future requests immediately, and enforce a configurable per-request `genTimeoutMs` (`4000 ms` default) timer that returns `{ ok: false, error: "timeout" }`.
   - Modules `src/web/buf_js.mbt` and `src/web/buf_other.mbt`: record `render_alloc_record(1)` per fresh allocation event and reuse preallocated `Float32Buf` rings for `float32_buf_from_fixed`.
2. **V3 movement parity, dry spawn, full-footprint ceiling sweep, zero-alloc exports, and live `emitterId` (`src/web/bridge.mbt`, `web/{main,webgl,audio}.js`, `index.html`):**
   - Movement and spawn safety (`src/web/bridge.mbt`): align v3 forward `(sin(yaw), cos(yaw))` and strafe `(-cos(yaw), sin(yaw))` with `physics.mbt`, scan a spiral for dry non-water v3 spawn with 2-block headroom (`v3_needs_safe_placement`), lift embedded players on toggle-off inside `1..111`, and sweep all `4` AABB corners on ceiling checks.
   - Fallback, zero-alloc rendering, and audio emitters (`bridge.mbt`, `main.js`, `webgl.js`, `audio.js`, `index.html`): drain `fallback_sync_queue` per chunk, requeue decode failures, and write matrix, sky, and Moonglow exports into preallocated rings with post-warmup `B-009` tracking (`frame >= 5`). Thread `emitter_id` from `AudioEvent` through `consumeEvents`, bump `?v=20261205rc6` with synced CSP hashes, and update MARS pins.
3. **OpenSpec prose lint and release-plan sync (`openspec/changes/selunecraft-v3/design.md`, `docs/SELUNECRAFT-V3-RELEASE-PLAN.md`):**
   - Split all `4` long sentences (`HLM-006`) and update stale browser-harness prose in `openspec/changes/selunecraft-v3/design.md` so `./bin/selune halmos-lint --strict` passes `0/0` on both `design.md` and `docs/SELUNECRAFT-V3-RELEASE-PLAN.md`, with baseline pinned to `41ac919` / `d54aa2c`.

**RC6 Gate Commands and Exit Criteria:**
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
./bin/selune halmos-lint --strict openspec/changes/selunecraft-v3/design.md docs/SELUNECRAFT-V3-RELEASE-PLAN.md
./bin/selune warden tick --json
```
- **RC6 Exit Criteria:** All `3` MoonBit targets pass (`628+` tests, `0` failures), `72/72` manifest checks pass, `test_rc4_web.mjs` passes, `8/8` MARS mutants are killed, and warmed browser frames record `v3AllocClean === true` and `v3MaxFrameAllocs === 0` after warmup frame `5`. Seed-42 idle survival stays at `hp == 20` and `oxygen == 10`, both `design.md` and this release plan pass `halmos-lint --strict` `0/0`, and local Warden checks report `0` regressions.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**GA Closure Scope (between RC6 and `v3.0.0` tag):**
1. **Default v2-to-v3 World Cutover and Browser Closure:** Switch default playable world creation and loading to v3 streamed terrain (`v3_mode_enabled=true`), shipping the full v2-to-v3 migrator per owner-confirmed `D1` Option (A) (`2026-12-05`). Close the remaining `6` browser `NEEDS-WIRING` rows so all `23/23` browser rows pass on the frozen GA tree, and bind all browser, OPFS race, and playtest receipts to `HEAD^{tree}`.
2. **Formal MARS `L3` Promotion, Audio Wiring, and Inventory CI Check:** Stub Veil and Lean proof blocks so `mars status --audit --json` promotes all `5/5` `_model` rows from `L0` (`open`) to `L3` (`model-proved`), and commit fresh SC3 Quint and Lean build receipts. Wire remaining gameplay SFX cues plus the Quint SFX registry, and wire `check_release_with_files` against `release-inventory-v3-complete.json` (`59/59` members, `322/322` files).
3. **Clear Remaining Cross-Host Warden Findings (`gate_pass=true`):** Freeze the GA code commit first, then refresh `receipts/v032-rc-bench-{muninn,huginn}.json` (`4x WD-BENCH-001` on ARM64 `muninn` and x86-64 `huginn`), re-stamp `receipts/quint-controls-v032.json` and `graphify-out/` on the frozen GA commit, and commit only allowlisted release-evidence files so `./bin/selune warden gate --strict` exits `0`.

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off (`D1`–`D10`, Option (A) defaults confirmed `2026-12-05`) verified synced in `openspec/changes/selunecraft-v3/design.md` with matching constants, scenarios, and manifest digests.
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

All items below come from `openspec/changes/selunecraft-v3/design.md`. Fixed targets already set by the owner (`1.0 m` block scale, `+Y` up, `16` texels/block, `16^3` subchunks, `8` lunar phases, `20 min` default day length, and the **Moonglows** name) are excluded from open sign-off. On `2026-12-05`, the owner confirmed all recommended Option (A) defaults across `D1`–`D10`, and `openspec/changes/selunecraft-v3/design.md` records that sign-off. Any later change to an approved value requires updating the constant, scenario, manifest digest, and MARS `covers` digest in one atomic change.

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

**Owner Sign-Off Record:** All ten recommended defaults (`D1`–`D10`, Option (A)) are **Approved (owner confirmed `2026-12-05`)** and synced into `openspec/changes/selunecraft-v3/design.md`.
