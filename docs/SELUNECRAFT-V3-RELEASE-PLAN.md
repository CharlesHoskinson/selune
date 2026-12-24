# SelûneCraft v3 Release Plan

> **Status note (2026-12-23, `28fdeb4c`):** This historical RC9/RC10 planning document is preserved verbatim below. Subsequent v3 engine and Jenevelle v3 browser work landed on `master` under MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`); see [`SELUNECRAFT-V3-RELEASE-NOTES.md`](SELUNECRAFT-V3-RELEASE-NOTES.md) and [`../games/selunecraft/README.md`](../games/selunecraft/README.md) for current release status and RC3 browser receipts.

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 through RC8 Commits:** `e9f1156` -> `19204ca` -> `836c68f` -> `f17ad35`/`84c6f74` -> `802bac2`/`11a31cf` -> `41ac919`/`d54aa2c` -> `39099d4`/`f96939f` -> `3161e6f`/`40dde9a` -> `24ba686`/`62765e8`
- **RC9 Code Commit:** `8f97337` (tree `d8f10c99f68ec6c56526f7c3a78bed1282434e88`)
- **RC9 Evidence Commit:** `064cee7` (tree `0da6ec1d3c3269fc2227bf36d6251c503c007c87`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — RC9 (`8f97337` / `064cee7`) delivered v3 chest and door isolation, 64-bit preview JSON, in-place `gear_inst_static` uploads, priority-10 telegraph voices, and `combat_swing` hit routing. The active RC10 wave closes OPFS `24,588`-byte canonical read-back, v3 container persistence, open-door passability, v3 furnaces and crafting tables, and swept drops while the parallel Jenevelle v3 (`selune-web-v3`) OpenSpec wave prepares web migration specs.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard (Measured at RC9 Commit `064cee7`)

| Area | Scope and Metric | Status at `064cee7` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), `72/72` UTF-8 paragraph-to-digest sync, `0` stale external-packet refs tree-wide, and `halmos-lint --strict` `0/0` on `design.md` and this release plan all exited `0`. Owner `D1`–`D10` chat confirmation (`2026-12-05T02:47:55-07:00`, external signed record pending at GA tag) is recorded in both files. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `drwatt verify --jobs 1` reported `72/72` `passed` on pristine `064cee7`, including `SC3-A-002` across `64` coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | All `5` repository MARS ledgers checked fresh (`648/648` SHA-256 pins verified across all `4` ledgers pinning `ProofAudit.lean` plus v2/v3 ledgers), and `mars check --exercise --strict-mutants` killed `8/8` mutants (`32` cells, `6` safe-holds). Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Web Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `test_rc4_web.mjs` | `passed` | `633/633` tests passed per target (`1899/1899` total), including `35/35` in `src/audio_kernel`, plus `14/14` in `node games/selunecraft/web/test_rc4_web.mjs`. Script `./build_web.sh --frozen` reproduced committed JS and Wasm-GC bundles byte for byte, and `./bin/selune mbti-refresh --check` reported `0` stale interfaces. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `entities.mbt`, `gear.mbt`, `main.js`, `webgl.js` | Partial (`RC9` chests/gear/64-bit closed -> `RC10` OPFS read-back & persistence) | RC9 isolated `v3_chests` and `v3_door_open`, serialized 64-bit preview/HUD JSON, wrote gear transforms directly in-place into preallocated static `gear_inst_static` (`gear_batch_scratch` deleted; only `gear_legacy_scratch` kept for legacy export), and enforced unloaded-origin no-hit. RC10 decodes `24,588`-byte canonical OPFS chunks in `mc_v3_apply_worker_chunk`, guards stale/conflict retries via `v3OpfsHydratedKeys`, persists `v3_chests` and `v3_mode` plus far v3 save coords, makes open v3 doors passable, isolates `v3_furnaces` and v3 3x3 crafting tables, and sweeps single-pass v3 drops. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/mutants/*.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean`, `spec/ProofAudit.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` passed (`PROOF_AUDIT_OK: 246/246`, `31` SC3 theorems, `93` `#print axioms` lines core-only, `0` `sorry`). Quint `0.35.0` passed `2/2` and `1/1` tests and killed `8/8` strict mutants (`32` cells). GA commits tree-bound SC3 Quint and Lean build receipts and promotes the `5` `_model` rows to `L3` (`model-proved`). |
| **Browser Harness and Visual Playtest** | `23` declared browser rows | `17` `passed` / `0` `failed` / `6` `NEEDS-WIRING` | Pristine `064cee7` Chromium checks passed `17` rows with `0` console/page/404/CSP/GL errors and `289/289` worker chunks (`0` render-thread gens across `3` runs); external harness files reside at `/home/charl/code/selune-audit/browser-harness/` (overwritten per RC, not yet committed in repo). Six rows remain `NEEDS-WIRING` for GA. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (external pack) | All `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 and size verified, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) passed independent audit in `release-inventory-v3-complete.json`. GA wires CI verification directly against that manifest. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (GA cue wiring remaining) | All `554/554` MP3 SHA-256 digests match in both web roots, `23/23` legacy cues and `3` ambient beds route through mastered v3 buffers, `act.player.hurt` caps at `1` voice, `priority >= 10` telegraphs retain up to `3` voices, and player swings emit `combat_swing` instead of `hurt_impact`. GA wires distinct hit-contact audio and remaining v3 cue families plus the Quint SFX registry. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new regressions (`4` cross-host pre-existing) | Clean `064cee7` clone reported `0` `CRITICAL`, `4` `HIGH` (only cross-host `WD-BENCH-001` for `muninn`/`huginn`), `0` `MEDIUM`, `0` `IMPROVEMENT`, `648/648` MARS pins, `31/31` CAG receipts, `4/4` mirrors, and empty `held_out_tests/` diff. Local `WD-QUINT-001`, `WD-KG-001`, `WD-HOST-TMP`, `WD-PY-001`, `WD-ATTR-001/002`, and `WD-MBTI-001` all remain `0`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Completed Baseline: Wave 1 (`e9f1156`) through RC9 (`8f97337` / `064cee7`)

- **Wave 1 (`e9f1156`) to RC7 (`3161e6f` / `40dde9a`):** Landed the OpenSpec v3 specification (`72` EARS requirements), MoonBit v3 libraries, Twin Moonglows, `0.85`-threshold bloom FBO, the `59/59` Blender pack, and the `206`-cue / `554`-variant SFX v3 library. Those releases also delivered `MAX_IN_FLIGHT=4` worker streaming, OPFS safety, dry v3 spawn and respawn, `8/8` strict Quint mutants, and `31` SC3 Lean theorems (`246/246` `ProofAudit`).
- **RC8 (`24ba686` / `62765e8`):** Closed survival v3 mining isolation, 64-bit DDA edits, in-session `v3_edit_overlay`, v3 drop pickup, uncached dry respawn, exact `0.30` toggle-off, empty-subchunk VAO free, `act.player.hurt` `max_voices=1`, and `0` render allocs with `24` active particles.
- **RC9 (`8f97337` code / `064cee7` evidence):** Reached `633/633` 3-target tests, `14/14` `test_rc4_web.mjs`, `72/72` `drwatt verify`, `648/648` MARS pins, `0` stale external-packet refs, and `halmos-lint --strict` `0/0` on both docs. RC9 isolated `v3_chests` and `v3_door_open`, serialized 64-bit preview/HUD JSON, wrote gear drops directly into static `gear_inst_static`, kept `3` priority-10 telegraph voices, and routed player hits to `combat_swing`.

---

### Phase 2 — RC10 Surgical Fix Wave (Active — 0-HIGH Target) and Jenevelle v3 (`selune-web-v3`) Spec Wave

**Objective:** Close all RC9 `HIGH` and `MEDIUM` findings into a `0 CRITICAL` / `0 HIGH` RC10 baseline (`633+` passing 3-target tests, `14/14+` `test_rc4_web.mjs`, `648/648` MARS pins, `0` local Warden regressions) while parallel blinded specification lanes author the Jenevelle v3 (`selune-web-v3`) MoonBit web migration OpenSpec/EARS/MARS packet.

**Work Packages:**
1. **V3 save coordinates, container persistence, and item-step isolation (`src/survival/save.mbt`, `src/entities/entities.mbt`):**
   - Module `src/survival/save.mbt`: widen `is_valid_save_coord` for finite v3 coordinates (`|x|, |z| <= 1e12` in v3 mode, rejecting NaN/Inf) and add optional backwards-compatible `v3_mode` and `v3_chests` (`bx`/`bz` `Int64`, `by`, `slots`) JSON fields to `SaveData`.
   - Module `src/entities/entities.mbt`: add optional `skip_items? : Bool = false` to entity stepping so legacy world physics and pickup never mutate dropped items before v3 item physics runs.
2. **Canonical `24,588`-byte OPFS read-back, hydrated retry safety, v3 doors/furnaces/tables, and swept drops (`src/web/bridge.mbt`, `web/main.js`, `index.html`):**
   - OPFS read-back and retry (`bridge.mbt`, `main.js`): accept both `24,604`-byte `SC3C` worker envelopes and `24,588`-byte canonical durable chunks in `mc_v3_apply_worker_chunk` (`ChunkData::from_canonical_bytes` verifying `(cx, cz)`). Track `v3OpfsHydratedKeys` so `rejected_stale` and `rejected_conflict` retry only on hydrated keys, schedule bounded retries on transient timeouts, and surface terminal write failures in HUD/toast.
   - Containers, doors, and swept drops (`bridge.mbt`, `index.html`): wire `v3_chests` and `v3_mode_enabled` through `mc_save`/`mc_load`, return `false` from `v3_is_solid_at` when `v3_door_open` is true, and isolate `v3_furnaces` plus v3 3x3 crafting tables via `v3_block_at`. Pass `skip_items=st.v3_mode_enabled` with swept Y drop collision, add `SC3-RC10` wbtests, bump `?v=20261205rc10` with CSP hashes, and sync MARS pins.
3. **Release-plan sync and incoming Jenevelle v3 (`selune-web-v3`) specification wave (`docs/SELUNECRAFT-V3-RELEASE-PLAN.md`):**
   - Update scorecard to RC9 (`8f97337` / `064cee7`, `633/633`, `14/14`), align `combat_swing` and `gear_inst_static` wording, verify `halmos-lint --strict` `0/0` on both docs, and track the incoming `selune-web-v3` Jenevelle v3 OpenSpec/EARS/MARS packet as the next web-platform milestone after RC10.

**RC10 Gate Commands and Exit Criteria:**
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
- **RC10 Exit Criteria:** All `3` MoonBit targets pass (`633+` tests, `0` failures), `test_rc4_web.mjs` passes (`14/14+`), `72/72` manifest checks pass, and `8/8` MARS mutants are killed. Suite `SC3-RC10` proves `24,588`-byte canonical OPFS apply, `v3_chests` and chunk `(100,100)` save/load, passable open v3 doors, v3 furnaces and 3x3 crafting tables, and swept `dt=0.1` item drops. Both docs pass `halmos-lint --strict` `0/0`, both review seats return `0 CRITICAL` and `0 HIGH`, and local Warden checks report `0` regressions.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**GA Closure Scope (between RC10 and `v3.0.0` tag):**
1. **Default v2-to-v3 World Cutover and Browser Closure:** Switch default playable world creation and loading to v3 streamed terrain (`v3_mode_enabled=true`), shipping the full v2-to-v3 migrator per owner-confirmed `D1` Option (A) (`2026-12-05T02:47:55-07:00`). Close the remaining `6` browser `NEEDS-WIRING` rows so all `23/23` browser rows pass on the frozen GA tree, and commit tree-bound browser, `600`-frame `D6`, OPFS reload, and playtest receipts.
2. **Formal MARS `L3` Promotion, Audio Wiring, and Inventory CI Check:** Stub Veil and Lean proof blocks so `mars status --audit --json` promotes all `5/5` `_model` rows from `L0` (`open`) to `L3` (`model-proved`), and commit fresh SC3 Quint and Lean build receipts covering `SelunecraftV3Lemmas` and `ProofAudit`. Wire distinct hit-contact audio, remaining gameplay SFX cues, and the Quint SFX registry, and wire `check_release_with_files` against `release-inventory-v3-complete.json` (`59/59` members, `322/322` files).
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
