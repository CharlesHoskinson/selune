# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Wave 1 Baseline:** Commit `e9f1156` (tree `f1934346e5e9768d7a944e3d33258645cb231e7c`)
- **Wave 2 / RC1 Commit:** Commit `19204ca` (tree `a269bf5e32fc795844d4a662f274e587f07e2b7e`)
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` obligation rows plus `2` pinned `quint` blocks = `79` total MARS 1.0 rows in RC2)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Quint `0.35.0`, Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — Wave 1 builds, manifest checks, and spec gates `passed`, and Wave 2 / RC1 closed core library, bloom FBO, and formal defects. RC2 advances live v3 world switching, mastered SFX v3, the `59/59` Blender pack, and `23`-row browser verification toward GA.

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard

| Area | Scope and Metric | Status (`19204ca` / RC2 in progress) | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), and `72/72` UTF-8 paragraph-to-digest sync all exited `0`. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `72/72` exited `0` with non-zero test counts on `19204ca`. `SC3-A-002` passed across `64` pinned coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). RC2 strengthens remaining weak controls (`A-010`, `B-008/009/012`, `C-017/020`, `D-012/014`). |
| **MARS 1.0 Obligation Ledger** | `77` obligation rows (`5` `MUST model`, `72` `MUST implementation`) + `2` `quint` blocks (`79` total) | `open` (`L0`) | `mars check --fresh` (`rows=79 diagnostics=0 stale_sources=0`) and `mars audit` (`OK SeluneCraftV3`) exited `0` in RC2 with pinned Lean and Quint `0.35.0` IRs. Verbatim `mars status`: `check_ok=true`, `release_ready=false`, `5` model `open`, `72` impl `open`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + `--frozen` web bundle | `passed` | `19204ca` passed `617/617` per target (`native`, `js`, `wasm-gc`), `./build_web.sh` reproduced bundles byte for byte with `--frozen`, and `./bin/selune mbti-refresh --check` passed. RC2 adds `src/audio_kernel` v3 catalog tests (`33/33` per target) and live v3 wiring tests. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `webgl.js`, `main.js` | Partial (`RC1` hooks -> `RC2` live swap) | RC1 wired Twin Moonglows, full-precision lunar clock and `day_length_s`, real bloom FBO pass (`bloomActive` with fallback), and `EngineState` v3 structs/exports (`mc_v3_*`), while default playable terrain stayed on v2 `7x7` and the worker client stayed idle. RC2 completes live v3 mode (`mc_v3_enable_mode`, `PortalGraph`, pending guard, WebGL2 `chunkPackedProg`, OPFS round-trip) and prepares full v2-to-v3 world swap for GA. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/ir/*.ir.json`, `spec/SelunecraftV3Lemmas.lean` | `proved` standalone / `open` in MARS | Lean `4.35.0` `lake build SelunecraftV3Lemmas ProofAudit` proved `29` theorems (`29/29` `#print axioms` core-only, `0` `sorry`, registered in `lakefile.toml` and `ProofAudit.lean`). Quint `0.35.0` IRs match MARS SHA-256 pins. GA closes same-position conflict order alignment, real `splitmix64` noise fidelity, and MARS `--exercise --strict-mutants` Veil/Lean bindings. |
| **Browser Harness Verification** | `23` declared browser rows (`A-010..017,019..023`, `B-004,006..010,012`, `D-008,013,014`) | `16` `passed` / `0` `failed` / `7` `NEEDS-WIRING` | Headless WebGL2 Playwright harness verified `16` rows on RC2 bundles (`0` 404s, `0` page/console errors, live `chunkPackedProg` and OPFS round-trip). Seven rows (`SC3-A-010,013,014,015,021`, `SC3-B-009,010`) remain `NEEDS-WIRING` for GA closure. |
| **Blender 5.3 Asset Pack** | `59` concrete required shipping members (`24` concrete `SC3-DA-*` cards, `v3_required_inventory()`) | `59 / 59` `passed` (RC2 external pack) | Wave 1 shipped `8/59`; RC2 exported and independently audited all `59/59` members (`8,344 / 13,530` tris, `322/322` files SHA-256 exact, `78` rigid parts, `73` clips, `0` unapproved hexes, `0` z-fighting) in `release-inventory-v3-complete.json`. |
| **Mastered v3 SFX Library** | `206` cues, `554` `.mp3` variants (`13` categories, `12.235 MiB`) | `passed` (RC2) | All `554/554` MP3 SHA-256 digests verified on `games/selunecraft/web/audio/sfx_v3/` and `site/play/audio/sfx_v3/`, `audio.js` keeps v2 `26`-cue compatibility, and `src/audio_kernel` passed `33/33` across `3` targets. RC2 aligns per-cue mix/ducking metadata and live event wiring. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new CRITICAL/HIGH (`6` pre-existing) | Zero SelûneCraft v3 regressions (`WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001..003=0`, `640/640` MARS pins, `held_out_tests/` untouched). Six pre-existing `07b751f` findings keep repo-wide `gate_pass=false`: `4x WD-BENCH-001`, `1x WD-QUINT-001`, and `1x WD-KG-001`. |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Wave 2 / RC1 (`19204ca`): Audit Fix Closure and Subsystem Hooks

**Objective:** Close Wave-1 library, storage, rendering, and proof defects and land live v3 subsystem hooks without breaking v2 compatibility (`519` v2 tests and all `held_out_tests/`).

**Completed and Verified in `19204ca`:**
1. **Core libraries and formal proofs:**
   - Module `occlusion.mbt`: localized unknown-portal traversal so sealed known regions stay culled, promoted chunk offsets to `Int64`, and added combined sealed-plus-unknown tests.
   - Module `conduit.mbt`: removed rank collisions between distinct source strengths and verified observable divergence on same-position conflicts.
   - Core worldgen and meshing modules (`coords.mbt`, `chunk_digest.mbt`, `climate.mbt`, `palette.mbt`, `greedy.mbt`, `packed_vertex.mbt`, `vfx_v3.mbt`): added chunk-domain checks, folded toggles into `GenParams` digest, pinned cross-target climate digests, exported `PACKED_VERTEX_LAYOUT_VERSION = 1`, and stepped `SC3-D-014` across `200` frames without per-frame clears.
   - Formal files (`spec/SelunecraftV3Lemmas.lean`, `spec/selunecraft_lunar_conduit.qnt`, `spec/lakefile.toml`, `spec/ProofAudit.lean`): aligned Lean tier gating to MoonBit (`tier 0` bare hand, `WOOD=1`, `STONE=2`, `MOONSTEEL=3`, `SILVERFIRE=4`, `tool_tier >= required`), proved bit-packed `palette_roundtrip`, and aligned `bits_for` for `n <= 1`. Registered `29` audited theorems in `lakefile.toml` and `ProofAudit.lean`, and enabled same-position edits in `enqueueEdit`.
2. **Web adapters, storage, bloom FBO, and build determinism:**
   - Adapter `web/opfs_regions.js` and module `src/web/chunk_store.mbt`: hoisted per-region locks to a shared `WeakMap` registry and fixed paused-key lock leaks and retry queuing.
   - Worker modules (`src/web/gen_worker.mbt` and `web/gen_worker.js`): exported `#export_name("mc_gen_chunk")` calling `@world.generate_chunk` and converted off-thread counters to mutable fields.
   - Live wiring and build scripts (`src/web/save.mbt`, `src/web/bridge.mbt`, `web/webgl.js`, `web/main.js`, `games/selunecraft/build_web.sh`): saved `time_of_day` at full precision, persisted and validated `day_length_s`, bound `_bloomFbo` with truthful `bloomActive` fallback, added `EngineState` v3 fields and `mc_v3_*` hooks, and enforced `--frozen` in `./build_web.sh`.

**RC1 Independent Audit Scope Note:** RC1 did not replace the default v2 `7x7` playable terrain loop or wire the worker client into live gameplay. Those live engine cutovers and remaining RC1 audit findings (`ChunkStreamer` pending-load queue, `Petalhare`/`SilverWolf` inventory split, real `SC3-B-009` scratch tracking, `SC3-C-017`/`C-020` flags, and formal Quint/Lean refinements) move directly into RC2.

---

### Phase 2 — RC2: Full v2-to-v3 World Swap, Mastered SFX v3, `59/59` Asset Pack, and Formal/Browser Closure

**Objective:** Switch playable gameplay from v2 `7x7` terrain to the full v3 streamed packed-vertex world, integrate the mastered `554`-variant SFX v3 library, close all RC1 audit findings, land the `59/59` Blender pack, and drive browser and MARS formal verification toward GA.

**Work Packages:**
1. **Live v2-to-v3 full world swap and RC1 defect closure:**
   - Complete live v3 terrain mode in `bridge.mbt`, `webgl.js`, and `main.js` (`mc_v3_enable_mode`, `PortalGraph` visibility, `SC3-A-017` pending-move guard, WebGL2 `chunkPackedProg` `in uvec2 a_packed` rendering, live OPFS chunk persistence, and live worker generation dispatch).
   - Close RC1 findings in `chunk_streamer.mbt` (`pending_loads` drain queue), `asset_release.mbt` (distinct `SC3-DA-006` `Petalhare` vs `SilverWolf` across all `59/59` members with byte-level SHA-256 verification), `frame_alloc.mbt` (live steady-state scratch tracker), `moonglow.mbt` (real `damageable`/`collides` flags and non-overwriting `C-017` hook controls), and `webgl.js` (depth-tested orb bloom plus confirmed luminance threshold).
2. **Mastered SFX v3 integration (`206` cues, `554` `.mp3` variants):**
   - Ship `games/selunecraft/web/audio/sfx_v3/` and `site/play/audio/sfx_v3/` (`12.235 MiB`, `13` categories, `12` creature species) alongside `src/audio_kernel/sfx_v3_catalog.mbt` (`33/33` tests across `3` targets) and backwards-compatible `web/audio.js` (`26` v2 cues preserved).
   - Align per-cue mix metadata (`cooldown_ms`, `max_voices`, `priority`, `spatial`, `duck_eligible`, unflagged audition preference, `4`-voice priority budget, `30 ms` choke-fade) and connect all gameplay triggers to `web/audio.js` helpers.
3. **Complete `59/59` Blender 5.3 asset pack (`24` concrete `SC3-DA-*` cards):**
   - Integrate the independently audited `59/59` pack (`release-inventory-v3-complete.json`: `2` Moonglows, `11` creatures including `UmbraSlimeSmall`, `7` hero props, `6` architectural accents, `22` tools and gear, `1` viewmodel, `10` VFX families; `322/322` files SHA-256 verified) while keeping all Blender `.py` scripts outside `/home/charl/code/selune/`.
4. **Browser verification harness (`23` browser rows) and scripted playtest:**
   - Run the headless WebGL2 Playwright harness (`16` rows verified in RC2) and wire the remaining `7` GA rows (`SC3-A-010,013,014,015,021`, `SC3-B-009,010`) plus the automated exploration playtest bot with `HEAD^{tree}`-bound receipts.
5. **Formal MARS 1.0 closure and Warden baseline refresh:**
   - Keep `spec/ir/selunecraft_{chunk_pipeline,lunar_conduit}.ir.json` (`Quint 0.35.0`) and `spec/SelunecraftV3Lemmas.lean` (`29` theorems on Lean `4.35.0`) pinned in `openspec/changes/selunecraft-v3/obligations.mars`. Reconcile conduit conflict precedence between Quint and MoonBit, align `column_noise` with `splitmix64`, and stub Veil/Lean proofs so `mars check --exercise --strict-mutants` and `mars status --audit --json` promote the `5` `_model` rows to `model-proved` (`L3`).
   - Clear the `6` pre-existing `07b751f` Warden findings on the frozen GA code commit: refresh `receipts/v032-rc-bench-{muninn,huginn}.json` (`4x WD-BENCH-001`), refresh `receipts/quint-controls-v032.json` (`1x WD-QUINT-001`), run `graphify update .` and verify `docs/architecture/selune-ontology.json` (`1x WD-KG-001`), clean transient `/tmp` audit targets, and close the overdue SIM recheck.

**RC2 / Pre-GA Gate Commands and Exit Criteria:**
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
./bin/selune mars status openspec/changes/selunecraft-v3/obligations.mars --audit --json
(cd spec && lake build SelunecraftV3Lemmas ProofAudit && ./verify_lean.sh)
./bin/selune halmos-lint --strict docs/SELUNECRAFT-V3-RELEASE-PLAN.md
./bin/selune hygiene --full
./bin/selune warden gate --strict
```
- **RC2 / Pre-GA Exit Criteria:** All `3` MoonBit targets, `72/72` manifest checks, `554/554` SFX digests, `59/59` Blender assets, and `23/23` browser rows pass on the frozen tree. All `5/5` `_model` rows reach `model-proved` (`L3`) under `mars status --audit --json`, and `./bin/selune warden gate --strict` exits `0` (`0 CRITICAL`, `0 HIGH`, `0 MEDIUM`).

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off recorded in `openspec/changes/selunecraft-v3/design.md` (Section 3 table below) and synced to code constants, scenarios, and manifest digests.
2. Command `cmp libs/mars/lean/MarsAudit.lean mars-next/lean/MarsAudit.lean` exits `0`.
3. Spec and build gates exit `0` on the exact release tree: `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects and `0` warnings), `72/72` manifest checks under `SELUNE_REPO="$PWD"`, `3`-target `moon test --frozen --deny-warn`, `./build_web.sh`, and `./bin/selune mbti-refresh --check`. Formal, browser, and hygiene gates also exit `0`: `23/23` browser receipts, `mars check --fresh --exercise --strict-mutants`, `mars audit`, `./bin/selune hygiene --full`, and `./bin/selune warden gate --strict`.
4. Hygiene checks confirm `git diff --name-only -- held_out_tests/` is empty, `0` `.py` files exist in the repository, attribution findings stay at `0` (`WD-ATTR-001/002=0`), and every cited receipt `TREE` matches `git rev-parse 'HEAD^{tree}'`.
5. Cut annotated release tag `v3.0.0` on `master` (owner approval required before pushing to remote) and archive `games/selunecraft/web/` and `site/play/` bundle digests.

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
| **D6** | **Rendering Loads, Bloom Threshold, and Frame Sample** | `16` dynamic point lights, `600` warmed frames on `wasm-gc` (`0` app allocs), spec bloom luminance `0.85` (current `webgl.js` bright-pass threshold `0.35`) | **(A) Align `webgl.js` to `0.85` and approve defaults**<br>**(B) Confirm `0.35` bright-pass threshold** (update spec/fixtures) or adjust light/frame budgets | `SC3-B-007,008,009`, `SC3-D-008` |
| **D7** | **Conduit Source Strength (`SC3-C-004`)** | Source strength `8`, decay `-1` per block | **(A) Approve `8`** (matches current Quint model bounds)<br>**(B) Change to `15`** (requires re-checking Quint state-space bounds) | `SC3-C-004,005,013` |
| **D8** | **Moonglow Kinematics (`SC3-C-017..019`)** | Spawn radius `2` blocks, follow speed `<= 3.0 m/s` (vs `5.4 m/s` walk), trail `2.5` blocks, catch-up `24` blocks | **(A) Approve defaults**<br>**(B) Tune feel** after interactive playtest (updates constants, `SC3-C-018` sentence, and digest) | `SC3-C-017..019`, `SC3-D-013` |
| **D9** | **Allowed Day-Length Range (`SC3-C-010,016`)** | Default `1200 s` (`20 min`); allowed settings range `120..7200 s` | **(A) Approve `120..7200 s`**<br>**(B) Set narrower range** (e.g., `300..3600 s`) | `SC3-C-010,015,016` |
| **D10** | **Asset, Texel, and VFX Budgets (`59` Members)** | Texel density `16 +/- 1` texels/m; `512` live particles (weather capped at `100` during spells; worst-case `510`); overdraw `4` per effect / `8` combined; `59`-member budgets (`8,344 / 13,530` tris, `CitrineSolarOrb` `96`, `BluishWhiteLunarOrb` `104`) | **(A) Approve `59`-member budgets and `512` pool**<br>**(B) Adjust card budgets or `SC3-DA-006` naming** (`Petalhare` vs `SilverWolf`, both distinct in RC2) | `SC3-D-002,003,005,007,012,014` |

**Owner Sign-Off Record:** Record chosen options (`A`/`B` or custom bounds) with date and measurement fixtures in `openspec/changes/selunecraft-v3/design.md` before GA freeze.
