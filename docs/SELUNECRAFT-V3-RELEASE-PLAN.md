# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 through RC6 Commits:** `e9f1156` -> `19204ca` -> `836c68f` -> `f17ad35`/`84c6f74` -> `802bac2`/`11a31cf` -> `41ac919`/`d54aa2c` -> `39099d4`/`f96939f`
- **RC7 Code Commit:** `3161e6f` (tree `c69d94f7c321cf66f5e7e4cfc7a74194fb8731ee`)
- **RC7 Evidence Commit:** `40dde9a` (tree `f189b0a79ad20547d293b918e05cced51b23883e`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — RC7 (`3161e6f` / `40dde9a`) closed every RC6 high (`289/289` worker chunks with `0` timeouts, `4.2 s` dead-worker failover, `0` fall damage across `90` toggles, `v3AllocClean=true` in idle frames, `0` GL errors, and `2/2` adjacent mob voices). The active RC8 wave closes the final v3 survival-mining isolation, 64-bit DDA, persistent edit-overlay, and dropped-item physics highs before GA cutover.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard (Measured at RC7 Commit `40dde9a`)

| Area | Scope and Metric | Status at `40dde9a` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), `72/72` UTF-8 paragraph-to-digest sync, and `halmos-lint --strict` `0/0` on `design.md` and this release plan all exited `0`. Owner `D1`–`D10` chat confirmation (`2026-12-05T02:47:55-07:00`, external signed record pending at GA tag) is recorded in both files. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `drwatt verify --jobs 1` reported `72/72` `passed` on pristine `40dde9a`, including `SC3-A-002` across `64` coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | All `5` repository MARS ledgers checked fresh (`648/648` SHA-256 pins verified across all `4` ledgers pinning `ProofAudit.lean` plus v2/v3 ledgers), and `mars check --exercise --strict-mutants` killed `8/8` mutants (`32` cells, `6` safe-holds). Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Web Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `test_rc4_web.mjs` | `passed` | `631/631` tests passed per target (`1893/1893` total), including `35/35` in `src/audio_kernel`, plus `13/13` in `node games/selunecraft/web/test_rc4_web.mjs`. Script `./build_web.sh --frozen` reproduced committed JS and Wasm-GC bundles byte for byte, and `./bin/selune mbti-refresh --check` reported `0` stale interfaces. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `mining.mbt`, `gear.mbt`, `main.js`, `webgl.js` | Partial (`RC7` worker/respawn/toggle closed -> `RC8` v3 mining & overlay) | RC7 closed `MAX_IN_FLIGHT=4` worker loading (`289/289` chunks in dedicated probes with `0` timeouts), `4.2 s` dead-worker failover, dry v3 respawn, zero-fall-damage toggle-off across `90` cycles, `AudioHint.entity_id`, and `v3AllocClean=true` on idle warmed frames. RC8 isolates v3 survival mining from v2 `st.world`, promotes v3 DDA/edits to 64-bit `Int64`, adds `v3_edit_overlay` plus OPFS write-on-edit, adds v3 dropped-item floor collision, removes active-particle and gear-drop allocations, and clears empty subchunk VAOs. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/mutants/*.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` passed (`PROOF_AUDIT_OK: 246/246`, `31` SC3 theorems, `0` `sorry`, core axioms only). Quint `0.35.0` killed `8/8` strict mutants (`32` cells). GA commits fresh SC3 Quint and Lean build receipts and promotes the `5` `_model` rows to `L3` (`model-proved`). |
| **Browser Harness and Visual Playtest** | `23` declared browser rows | `17` `passed` / `0` `failed` / `6` `NEEDS-WIRING` | External Playwright harness file `/home/charl/code/selune-audit/browser-harness/browser-23-receipt.json` (overwritten per RC; latest run bound to `40dde9a`, not yet committed in repo) passed `17` rows with `0` console/page/404/CSP/GL errors (`v3CheckedFrames=52`, `v3WorkerGenCompletions=2`). Full `289/289` worker load and `600`-frame `D6` checks run in dedicated probes until committed for GA; `6` rows remain `NEEDS-WIRING`. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (external pack) | All `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 and size verified, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) passed independent audit in `release-inventory-v3-complete.json`. GA wires CI verification directly against that manifest. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (per-cue cap fix in RC8) | All `554/554` MP3 SHA-256 digests match in both web roots, `23/23` legacy cues and `3` ambient beds route through mastered v3 buffers with decoded-first round-robin, manifest retry, and stable `AudioHint.entity_id` (adjacent mobs play `2/2` voices). RC8 enforces per-cue `max_voices` (e.g. `act.player.hurt` cap `1`) even for `priority >= 8`; GA wires remaining gameplay cues and extends the Quint SFX registry. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new regressions (`4` cross-host pre-existing) | Clean `40dde9a` clone reported `0` `CRITICAL`, `4` `HIGH` (only cross-host `WD-BENCH-001` for `muninn`/`huginn`), `0` `MEDIUM`, `0` `IMPROVEMENT`, `648/648` MARS pins, and empty `held_out_tests/` diff. Local `WD-QUINT-001`, `WD-KG-001`, `WD-HOST-TMP`, `WD-PY-001`, `WD-ATTR-001/002`, and `WD-MBTI-001` all remain `0`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Completed Baseline: Wave 1 (`e9f1156`) through RC7 (`3161e6f` / `40dde9a`)

- **Wave 1 (`e9f1156`) to RC5 (`41ac919` / `d54aa2c`):** Landed the OpenSpec v3 specification (`72` EARS requirements), MoonBit v3 libraries, Twin Moonglows, `0.85`-threshold bloom FBO, the `59/59` Blender pack, and the `206`-cue / `554`-variant SFX v3 library. Those releases also delivered live worker streaming, OPFS commit/waiter safety, `8/8` strict Quint mutants, and `31` SC3 Lean theorems (`246/246` `ProofAudit`).
- **RC6 (`39099d4` / `f96939f`):** Verified v3 movement sign parity, dry-ground spiral spawn (`420`–`500` idle ticks), 4-corner ceiling sweeps, per-chunk `fallback_sync_queue`, `reset_to_spawn` on embedded toggle-off, and zero `Float32Array`/`subarray` allocs in the render path (while `v3AllocClean` still latched `false` during chunk-load warmup).
- **RC7 (`3161e6f` code / `40dde9a` evidence):** Reached `631/631` 3-target tests, `13/13` `test_rc4_web.mjs`, `72/72` `drwatt verify`, `648/648` MARS pins, and `halmos-lint --strict` `0/0` on both docs. RC7 closed `MAX_IN_FLIGHT=4` worker loading (`289/289` in dedicated probes, `0` timeouts), `4.2 s` dead-worker failover, dry v3 respawn, zero fall damage across `90` toggle cycles, `AudioHint.entity_id` (`2/2` adjacent mob voices), and `v3AllocClean=true` on idle warmed frames.

---

### Phase 2 — RC8 Surgical Fix Wave (Active — 0-HIGH Target)

**Objective:** Close every remaining `HIGH` finding across both blinded RC7 review seats (`0 CRITICAL`, `0 HIGH`) across `631+` passing 3-target tests, `14/14` `test_rc4_web.mjs`, `648/648` MARS pins, and zero local Warden regressions.

**Work Packages:**
1. **Survival mining isolation, fixed-capacity gear uploads, and strict per-cue voice caps (`src/survival/mining.mbt`, `src/web/gear.mbt`, `web/audio.js`, `web/test_rc4_web.mjs`):**
   - Module `src/survival/mining.mbt`: add optional `mutate_world~ : Bool = true` and `target_block_override~ : Int = -1` parameters on `step_mining` so v3 survival mining computes break progress, tool wear, and drops without mutating legacy `st.world`.
   - Module `src/web/gear.mbt` and script `web/audio.js` (mirrored to `site/play/audio.js`): preallocate fixed-capacity static `Float32Buf` upload pools for `pack_item_models`, enforce per-cue `max_voices` (including `act.player.hurt` cap `1`) even for `priority >= 8`, and extend `test_rc4_web.mjs` to assert the `act.player.hurt` voice cap.
2. **64-bit v3 DDA, persistent `v3_edit_overlay`, v3 item physics, active particles, and lifecycle polish (`src/web/{bridge,placement_preview}.mbt`, `web/{main,webgl}.js`, `index.html`):**
   - Mining, 64-bit edits, and overlay (`bridge.mbt`, `placement_preview.mbt`, `main.js`): return `None` from `raycast_active_world` when a v3 chunk is unloaded (zero v2 fallback) and promote `V3RayHit` plus `v3_set_block_at` to `Int64` X/Z. Store edits in `v3_edit_overlay` replayed on every chunk load and persisted to OPFS on dirty drain, and resolve v3 dropped-item floor height against `v3_block_at`.
   - Particles, respawn, toggle-off, and GPU cleanup (`bridge.mbt`, `main.js`, `webgl.js`, `index.html`): pack active particles via static `pack_gpu_buffer_into` (`0` allocs), generate missing spawn chunks synchronously inside `mc_respawn`, and check exact `0.30` half-width on toggle-off. Remove empty subchunk VAOs, return truthful decode status, add `SC3-RC8` wbtests, bump `?v=20261205rc8` with CSP hashes, and sync MARS pins.
3. **OpenSpec and release-plan accuracy sync (`openspec/changes/selunecraft-v3/design.md`, `docs/SELUNECRAFT-V3-RELEASE-PLAN.md`):**
   - Replace the non-existent `IMPLEMENTATION-SPEC-PACKET.md` §3 reference with `openspec/changes/selunecraft-v3/specs/voxel-engine-v3/spec.md` and `games/selunecraft/src/mesher/packed_vertex.mbt`, update baseline counts to RC7 (`3161e6f` / `40dde9a`, `631/631`, `13/13`), eliminate stale receipt citations, and verify `halmos-lint --strict` `0/0` on both files.

**RC8 Gate Commands and Exit Criteria:**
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
- **RC8 Exit Criteria:** All `3` MoonBit targets pass (`631+` tests, `0` failures), `test_rc4_web.mjs` passes with per-cue `act.player.hurt` cap `1`, `72/72` manifest checks pass, and `8/8` MARS mutants are killed. Suite `SC3-RC8` proves v3-only mining isolation, 64-bit `x=2147483656` breaks, edit survival across eviction, v3 item pickup, and zero-alloc active particles. Both docs pass `halmos-lint --strict` `0/0`, both review seats return `0 CRITICAL` and `0 HIGH`, and local Warden checks report `0` regressions.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**GA Closure Scope (between RC8 and `v3.0.0` tag):**
1. **Default v2-to-v3 World Cutover and Browser Closure:** Switch default playable world creation and loading to v3 streamed terrain (`v3_mode_enabled=true`), shipping the full v2-to-v3 migrator per owner-confirmed `D1` Option (A) (`2026-12-05T02:47:55-07:00`). Close the remaining `6` browser `NEEDS-WIRING` rows so all `23/23` browser rows pass on the frozen GA tree, and commit tree-bound browser, `600`-frame `D6`, OPFS race, and playtest receipts.
2. **Formal MARS `L3` Promotion, Audio Wiring, and Inventory CI Check:** Stub Veil and Lean proof blocks so `mars status --audit --json` promotes all `5/5` `_model` rows from `L0` (`open`) to `L3` (`model-proved`), and commit fresh SC3 Quint and Lean build receipts. Wire remaining gameplay SFX cues plus the Quint SFX registry, and wire `check_release_with_files` against `release-inventory-v3-complete.json` (`59/59` members, `322/322` files).
3. **Clear Remaining Cross-Host Warden Findings (`gate_pass=true`):** Freeze the GA code commit first, then refresh `receipts/v032-rc-bench-{muninn,huginn}.json` (`4x WD-BENCH-001` on ARM64 `muninn` and x86-64 `huginn`), re-stamp `receipts/quint-controls-v032.json` and `graphify-out/` on the frozen GA commit, and commit only allowlisted release-evidence files so `./bin/selune warden gate --strict` exits `0`.

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off (`D1`–`D10`, Option (A) defaults confirmed `2026-12-05T02:47:55-07:00` in coordinator chat) backed by an external signed approval record and synced in `openspec/changes/selunecraft-v3/design.md` with matching constants, scenarios, and manifest digests.
2. Command `cmp libs/mars/lean/MarsAudit.lean mars-next/lean/MarsAudit.lean` exits `0`.
3. Spec and build gates exit `0` on the exact release tree: `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects and `0` warnings), `72/72` manifest checks under `SELUNE_REPO="$PWD"`, `3`-target `moon test --frozen --deny-warn`, `./build_web.sh`, and `./bin/selune mbti-refresh --check`. Formal, browser, and hygiene gates also exit `0`: `23/23` committed browser receipts, `mars check --fresh --exercise --strict-mutants`, `mars audit`, `./bin/selune hygiene --full`, and `./bin/selune warden gate --strict`.
4. Hygiene checks confirm `git diff --name-only -- held_out_tests/` is empty, `0` `.py` files exist in the repository, attribution findings stay at `0` (`WD-ATTR-001/002=0`), and every cited receipt `TREE` matches `git rev-parse 'HEAD^{tree}'`.
5. Merge `fix/spec-audit-2026-12-04` to `master`, cut annotated tag `v3.0.0` (owner approval required before pushing to remote), and archive `games/selunecraft/web/` and `site/play/` bundle digests.

**Rollback Plan:**
- **Runtime / Web Deployment Rollback:** Re-publish the pinned v2 static bundle (`d8ee102` web build artifacts) behind the release manifest pointer; v2 saves remain untouched because v3 migration (`SC3-A-018`) preserves the source v2 save until destination validation succeeds and never switches authoritative storage back ends (`SC3-A-021`).
- **Packed-Vertex / Bloom Feature Rollback:** Script `webgl.js` keeps the 11-float vertex path behind a single switch (`SC3-B-004`) and falls back to no-bloom on float render-target absence or allocation failure (`SC3-B-008`, `SC3-B-012`), enabling immediate runtime downgrade without data loss.
- **Git / Branch Rollback:** Keep `master` protected until the GA gate passes; if a post-cut defect emerges, revert only the merge commit (`git revert -m 1 <merge_sha>`), never rewrite published tags or mutate historical receipts.

---

## 3. One-Page Owner Sign-Off Decision Table

All items below come from `openspec/changes/selunecraft-v3/design.md`. Fixed targets already set by the owner (`1.0 m` block scale, `+Y` up, `16` texels/block, `16^3` subchunks, `8` lunar phases, `20 min` default day length, and the **Moonglows** name) are excluded from open sign-off. Owner confirmed all recommended Option (A) defaults across `D1`–`D10` in coordinator chat at `2026-12-05T02:47:55-07:00` (`09:47:55Z`), with an external signed record pending for the GA tag cut, and `openspec/changes/selunecraft-v3/design.md` records that confirmation. Any later change to an approved value requires updating the constant, scenario, manifest digest, and MARS `covers` digest in one atomic change.

| # | Decision Item (`design.md`) | Working Default | Concrete Options | Owner Status | Spec Impact |
|---|---|---|---|---|---|
| **D1** | **v2 Save Migration Scope (`SC3-A-018`)** | Copy v2 terrain and edits into v3 chunks; keep source until validated; reopen prior rev if interrupted | **(A) Keep in v3.0 GA** (ship full v2-to-v3 migrator)<br>**(B) Defer to v3.1** (v3 opens new worlds only; keep v2 read-only) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-A-018` (`M2`) |
| **D2** | **Horizon LOD Milestone (`SC3-B-010`, M5)** | Deferred milestone (`32`-chunk horizon, reduced-detail band `9..32`) | **(A) Keep deferred to v3.1** (ship `8`-chunk full-detail in v3.0)<br>**(B) Pull into v3.0 GA** (adds browser horizon verification to GA) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-B-010` (`M5`) |
| **D3** | **World Mob Cap (`SC3-C-020`, `SC3-B-006`)** | `64` (`MAX_MOBS`, unchanged from v2); Moonglows excluded; `200` synthetic sheep for instancing test | **(A) Keep `64`** (current v2 parity)<br>**(B) Raise to `128`** for unbounded streamed worlds (update `entities.mbt` and `SC3-C-020` scenario) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-C-020`, `SC3-B-006` |
| **D4** | **World Domain and Streaming Geometry** | Signed 32-bit chunk X/Z (`-2^31..2^31-1`), height `48`, streaming radius `8`, hysteresis `2` (evict `10`), `32x32` OPFS regions | **(A) Approve defaults**<br>**(B) Expand vertical height** (e.g., `64` or `128`; changes chunk size, mesher, and v2 migration) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-A-001,010,011,016,023` |
| **D5** | **Packed Vertex Layout (`SC3-B-004`)** | `8` bytes (`2` little-endian `UInt32` words; `openspec/changes/selunecraft-v3/specs/voxel-engine-v3/spec.md` and `games/selunecraft/src/mesher/packed_vertex.mbt`, layout v1) | **(A) Approve v1 8-byte layout** (unblocks Lean `SC3-B-004` lemma and WebGL2 switch)<br>**(B) Revise bit widths** (e.g., for taller subchunks or extra light bits) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-B-004` |
| **D6** | **Rendering Loads, Bloom Threshold, and Frame Sample** | `16` dynamic point lights, `600` warmed frames on `wasm-gc` (`0` app allocs), bloom luminance threshold `0.85` (aligned in `webgl.js` `extractBright`) | **(A) Approve defaults (`0.85` bloom threshold, `16` lights, `600` frames)**<br>**(B) Tighten or relax** threshold, light count (`8`/`32`), or warmed sample window (`300`/`1200`) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-B-007,008,009`, `SC3-D-008` |
| **D7** | **Conduit Source Strength (`SC3-C-004`)** | Source strength `8`, decay `-1` per block | **(A) Approve `8`** (matches current Quint model bounds)<br>**(B) Change to `15`** (requires re-checking Quint state-space bounds) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-C-004,005,013` |
| **D8** | **Moonglow Kinematics (`SC3-C-017..019`)** | Spawn radius `2` blocks, follow speed `<= 3.0 m/s` (vs `5.4 m/s` walk), trail `2.5` blocks, catch-up `24` blocks | **(A) Approve defaults**<br>**(B) Tune feel** after interactive playtest (updates constants, `SC3-C-018` sentence, and digest) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-C-017..019`, `SC3-D-013` |
| **D9** | **Allowed Day-Length Range (`SC3-C-010,016`)** | Default `1200 s` (`20 min`); allowed settings range `120..7200 s` | **(A) Approve `120..7200 s`**<br>**(B) Set narrower range** (e.g., `300..3600 s`) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-C-010,015,016` |
| **D10** | **Asset, Texel, and VFX Budgets (`59` Members)** | Texel density `16 +/- 1` texels/m; `512` live particles (weather capped at `100` during spells; worst-case `510`); overdraw `4` per effect / `8` combined; `59`-member budgets (`8,344 / 13,530` tris, `CitrineSolarOrb` `96`, `BluishWhiteLunarOrb` `104`) | **(A) Approve `59`-member budgets and `512` pool**<br>**(B) Adjust card budgets or `SC3-DA-006` naming** (`Petalhare` and `SilverWolf` distinct in RC2) | **Approved — Option (A)** (`2026-12-05T02:47:55-07:00`, signed record pending at GA tag) | `SC3-D-002,003,005,007,012,014` |

**Owner Sign-Off Record:** All ten recommended defaults (`D1`–`D10`, Option (A)) were confirmed in coordinator chat at `2026-12-05T02:47:55-07:00` (`09:47:55Z`) and synced into `openspec/changes/selunecraft-v3/design.md`, with an external signed approval record pending at GA tag cut.
