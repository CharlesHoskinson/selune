# SelûneCraft v3 Release Plan

- **Repository:** `/home/charl/code/selune` (branch `fix/spec-audit-2026-12-04`)
- **Baseline Commit:** `e9f11569e148cc371615c395833a3f28d895f11d` (`e9f1156`)
- **Baseline Tree:** `f1934346e5e9768d7a944e3d33258645cb231e7c`
- **Specification Root:** `openspec/changes/selunecraft-v3/` (`72` EARS requirements, `77` MARS 1.0 rows)
- **Toolchain Baseline:** MoonBit `1.0.0-rc1` (`moon 0.1.20261126`), DrWatt `0.3.0` (`852be898`), Lean `4.35.0` (`eb6cafb7290e`), Blender `5.3.0`
- **Current Release Disposition:** `NOT-READY` for v3.0 GA — Wave 1 builds, manifest checks, and spec gates `passed`, while blinded two-family code review returned `failed` (`1` critical live-wiring gap plus verified library, test, and proof defects targeted in Wave 2 / RC1).

Result terms follow `skills/spec/SKILL.md`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`, and `NEEDS-RUN` when a tool has not run on the target tree.

---

## 1. Release Readiness Scorecard

| Area | Scope and Metric | Status at `e9f1156` | Evidence and Remaining Gaps |
|---|---|---|---|
| **EARS and OpenSpec Gates** | `72` requirements (`A:25`, `B:12`, `C:20`, `D:15`) | `passed` | `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects, `0` warnings), `drwatt specs snapshot` (`0` ambiguous headings), factory EARS strict linter (`72/72`), and `72/72` UTF-8 paragraph-to-digest sync all exited `0`. |
| **Manifest Acceptance Checks** | `72` `requirements.json` check commands (`SELUNE_REPO`) | `passed` | `72/72` exited `0` with non-zero test counts (`21.6 s`). `SC3-A-002` passed across `64` pinned coordinates, `3` targets, `2` orders, and `3` isolated negative controls (`m1`/`m2`/`m3`). Wave 2 hardens hollow controls (`A-012`, `B-009`, `C-017`/`C-020`, `D-012`, `D-014`). |
| **MARS 1.0 Obligation Ledger** | `77` rows (`5` `MUST model`, `72` `MUST implementation`) | `open` (`L0`) | `mars check --fresh` (`rows=77 diagnostics=0 stale_sources=0`) and `mars audit` (`OK SeluneCraftV3`) exited `0`. Verbatim `mars status --audit --json`: `check_ok=true`, `release_ready=false`, `ok=false`, `MUST model: 5 open / 0 proved`, `MUST implementation: 72 open / 0 proved`, `uncovered_sources=[]`, `stale_sources=[]`. |
| **MoonBit 3-Target Build and Tests** | `games/selunecraft` (`native`, `js`, `wasm-gc`) + web bundle | `passed` | `moon check --frozen --deny-warn` and `moon test --frozen --deny-warn`: `612/612` on `native`, `612/612` on `js`, `612/612` on `wasm-gc` (`1836/1836`). `./build_web.sh` exited `0` (`BUILD_WEB_OK`); `./bin/selune mbti-refresh --check` `169/169` fresh. |
| **Live Playable Engine Wiring** | `bridge.mbt`, `save.mbt`, `webgl.js`, `main.js` | `failed` (Wave 2 target) | Blinded two-family review confirmed only Twin Moonglows and the lunar phase clock are wired live; terrain, streaming, OPFS/worker, greedy packed meshing, portal culling, bloom FBO pass, Astral Forge, conduits, and `day_length_s` remain standalone libraries or partially wired. |
| **Quint and Lean Formal Artifacts** | `spec/selunecraft_{chunk_pipeline,lunar_conduit}.qnt`, `spec/SelunecraftV3Lemmas.lean` | `passed` standalone / `NEEDS-RUN` in MARS | `quint typecheck`, `quint run` (`inv_all`), `quint test`, and `7/7` mutants passed standalone; `lake env lean SelunecraftV3Lemmas.lean` (`4.35.0`) proved `20` theorems with `0` `sorry` and core axioms only. Wave 2 fixes tier-table alignment, real bit-packed `palette_roundtrip`, `bits_for` at `n <= 1`, column-noise purity lemma, `lakefile.toml`/`ProofAudit.lean` registration, and same-position conduit edits. MARS `--exercise --strict-mutants` and `proof veil`/`proof lean` bindings belong to RC2. |
| **Browser Harness Verification** | `23` declared browser rows (`A-010..017,019..023`, `B-004,006..010,012`, `D-008,013,014`) | `NEEDS-RUN` | No headless WebGL2/OPFS/Worker browser harness exists yet. Every browser row remains `NEEDS-RUN` until RC2 executes and records receipts on the target tree. |
| **Blender 5.3 Asset Pack** | `8 / 29` concrete shipping assets (`26` `SC3-DA-*` cards) | Partial (`8` `passed`, `21` pending) | Verified in external audit directory (`55/55` SHA-256 and byte sizes exact, zero z-fighting): `CitrineSolarOrb` (`96`), `BluishWhiteLunarOrb` (`104`), `MoonSheep` (`324`), `SilverWolf` (`372`), `UmbraSlime` (`140`), `UmbraSlimeSmall` (`140`), `StarStalker` (`372`), `AstralForge` (`280`). Remaining `21` wildlife, guardian, hero-prop, tool, and accent exports land in RC2. |
| **Warden Hygiene and Baseline** | `./bin/selune warden tick --json` and `warden gate` | `0` new regressions (`6` pre-existing) | Zero SelûneCraft v3 defects (`WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001..003=0`, `WD-HOST-*=0`, `held_out_tests/` untouched, `634/634` MARS pins). Six pre-existing baseline findings pinned to `07b751f` keep repo-wide `gate_pass=false`: `4x WD-BENCH-001` (`receipts/v032-rc-bench-{huginn,muninn}.json` and `rc-metrics-lock-v032.json`), `1x WD-QUINT-001` (`receipts/quint-controls-v032.json`), and `1x WD-KG-001` (`graphify-out/GRAPH_REPORT.md` plus `docs/architecture/selune-ontology.json`). |

---

## 2. Phased Release Roadmap

Every heavy build, test, or proof command runs inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ...`) with `LC_ALL=C TZ=UTC`, active Lean `4.35.0`, zero `.py` files in the repository, literal paths or `"${VAR:?}"` on every `rm`, and zero edits to `held_out_tests/`.

### Phase 1 — Wave 2 / RC1: Audit Fix Closure and Live Engine Wiring

**Objective:** Close every verified `CRITICAL`, `HIGH`, and `MEDIUM` defect from the blinded two-family review and wire v3 subsystems live into the playable engine loop while preserving all `519` v2 tests and all `held_out_tests/`.

**Work Packages:**
1. **Core libraries and formal fixes:**
   - Module `occlusion.mbt`: localize unknown-portal traversal so sealed known regions stay culled, promote chunk-to-block offsets to `Int64`, and add combined sealed-plus-unknown tests and negative controls.
   - Module `conduit.mbt`: remove tie-break rank collisions between distinct source strengths and make `SC3-C-005` verify observable strength divergence on same-position conflicts.
   - Core worldgen and meshing modules (`coords.mbt`, `chunk_digest.mbt`, `climate.mbt`, `palette.mbt`, `greedy.mbt`, `packed_vertex.mbt`): add explicit chunk-domain validation, fold feature toggles into the effective `GenParams` digest, pin cross-target climate digests, and export `PACKED_VERTEX_LAYOUT_VERSION = 1` while preserving shade and tiling.
   - Module `vfx_v3.mbt` and its test suite: step `SC3-D-014` across `10 s` without per-frame pool clears and add screen-space projected overdraw checks.
   - Formal files (`spec/SelunecraftV3Lemmas.lean`, `spec/selunecraft_lunar_conduit.qnt`, `spec/lakefile.toml`, `spec/ProofAudit.lean`): align Lean tiers (`HAND=0`..`SILVERFIRE=4`, `tool_tier >= required`), prove real bit-packed `palette_roundtrip`, align `bits_for` at `n <= 1`, add the column-noise purity lemma, print `#print axioms` on every theorem, register `SelunecraftV3Lemmas`, and permit same-position competing edits in `enqueueEdit`.
2. **Web adapters, storage, and asset-release hardening:**
   - Adapter `web/opfs_regions.js`: hoist per-region locks to a module-level `WeakMap` registry keyed by `(root, worldId, rx, rz)` and verify the two-handle paused-revision race in Node.
   - Module `src/web/chunk_store.mbt`: fix paused-key lock leaks and queue retries when `commit_staged` encounters a locked chunk.
   - Worker modules (`src/web/gen_worker.mbt` and `web/gen_worker.js`): export `#export_name("mc_gen_chunk")` calling `@world.generate_chunk` with seed and coordinates, and make main-thread generation counters mutable so `SC3-A-012` exercises production code.
   - Module `src/web/asset_release.mbt`: support both `"entries"` and `"members"` (`release-inventory.json`) schemas and recompute SHA-256 over actual file bytes.
   - Test modules (`src/web/sc3_moonglow_integration_wbtest.mbt` and `sc3_t4{a,c}_wbtest.mbt`): add the three hook-removal controls for `SC3-C-017`, multi-tick wall crossing for `SC3-C-020`, and non-tautological behavioral controls.
3. **Live engine wiring and build determinism:**
   - Modules `src/web/save.mbt` and `src/web/bridge.mbt`: serialize `time_of_day` at full precision (eliminating midnight-skip rounding), persist and validate `day_length_s` via `load_day_length` and `SkyState::set_day_length`, export `mc_set_day_length`, and wire live v3 chunk streaming, Astral Forge, conduits, spawning, bloom state, and instanced batching into `EngineState` and `mc_step`.
   - Frontend scripts (`web/webgl.js`, `web/main.js`, and `games/selunecraft/build_web.sh`): bind `_bloomFbo` in the active bloom pass (or report `bloomActive: false`), import `opfs_regions.js` and `gen_worker.js` with graceful fallback, pass `instancedBatches`, and add `--frozen` to all release `moon build` invocations.

**RC1 Gate Commands and Exit Criteria:**
```bash
# 1. Interface freshness and 3-target MoonBit + web bundle
./bin/selune mbti-refresh --check
(cd games/selunecraft && for t in native js wasm-gc; do
  moon check --frozen --deny-warn --target "$t" || exit 1
  moon test --frozen --deny-warn --target "$t" || exit 1
done && ./build_web.sh)

# 2. Spec, MARS, and all 72 manifest checks
drwatt --root openspec/changes/selunecraft-v3 validate
drwatt --root openspec/changes/selunecraft-v3 ears --strict
./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --fresh
./bin/selune mars check games/selunecraft/obligations.mars --fresh
SELUNE_REPO="$PWD" drwatt --root openspec/changes/selunecraft-v3 verify

# 3. Formal standalone checks (Lean 4.35.0)
quint typecheck spec/selunecraft_chunk_pipeline.qnt spec/selunecraft_lunar_conduit.qnt
(cd spec && lake build SelunecraftV3Lemmas && ./verify_lean.sh)

# 4. Warden and prose lint
./bin/selune halmos-lint --strict docs/SELUNECRAFT-V3-RELEASE-PLAN.md
./bin/selune warden tick --json
```
- **RC1 Exit Criteria:** Every MoonBit target passes with `0` failures, all `72/72` manifest checks pass with non-zero counts, and `./build_web.sh` prints `BUILD_WEB_OK` with `--frozen`. The live Node two-handle OPFS race test passes, `lake build SelunecraftV3Lemmas` proves with `0` `sorry` and core axioms only, Warden reports `0` new findings, `held_out_tests/` has `0` diffs, and the blinded two-family RC1 re-audit passes.

---

### Phase 2 — RC2: Browser Harness, Full 29-Asset Pack, and Formal MARS Bindings

**Objective:** Close all remaining `NEEDS-RUN` browser rows, complete the `29`-asset Blender 5.3 catalog, and promote the `5` `_model` MARS rows from `L0` (`open`) to audited `L3` (`model-proved`).

**Work Packages:**
1. **Browser verification harness (`23` browser rows):**
   - Build a deterministic headless WebGL2/OPFS/IndexedDB/Worker test harness outside product bundles (zero Python inside `/home/charl/code/selune`, Node/Playwright-driven) covering all `23` browser rows (`SC3-A-010..017,019..023`, `SC3-B-004,006..010,012`, `SC3-D-008,013,014`).
   - Capture per-row receipts recording command, viewport/camera fixture, frame allocation count (`600` warmed frames on `wasm-gc`), bloom fallback behavior, OPFS/IDB authority persistence, and `HEAD^{tree}`.
2. **Full `29`-asset Blender 5.3 pack (`21` remaining assets + `CitrineSolarOrb` tie-break fix):**
   - Export and visually verify the remaining wildlife (`MoonWisp`, `Petalhare`, `Pinehorn`, `Glintback Skink`, `Lanternfin`), guardians (`Nightvigil Owl`, `Astrolabe Custodian`), hero props (`Silverfire Lantern` hanging/post, `Waystone Obelisk`, conduit switches/actuators), tool/gear meshes, and architectural accents from external scripts.
   - Fix the minor `+Z` crease-face tie-break on `CitrineSolarOrb`, reconcile `SC3-DA-006` card naming (`Petalhare` vs `SilverWolf`), regenerate `release-inventory.json`, and run `check_release_with_files` across all `29` packages with byte-level SHA-256 verification.
3. **Formal MARS 1.0 bindings and Quint IR closure:**
   - Compile Quint IR (`quint compile --target json --flatten=false`) for `selunecraft_chunk_pipeline.qnt` and `selunecraft_lunar_conduit.qnt`, pin source/IR/proof SHA-256 digests, add `quint_module` Veil proofs (`#gen_steps`), and wire `quint` blocks, `proof veil`, and `proof lean` onto `SC3_A_008_model`, `SC3_A_009_model`, `SC3_C_004_model`, `SC3_C_005_model`, and `SC3_C_007_model` in `openspec/changes/selunecraft-v3/obligations.mars`.
   - Stub pure-kernel lemma model rows (`SC3-A-002`, `SC3-B-001`, `SC3-B-004`, `SC3-C-001`) with `constants`, `WHERE`, `witness`, and per-premise `drop` declarations.
4. **Repository-wide Warden baseline refresh:**
   - Refresh the `6` pre-existing `07b751f` artifacts on the frozen RC2 commit so `./bin/selune warden gate --strict` exits `0`:
     - Re-run `examples/oracles/ecdsa/bench/run_bench.mjs --rc-cut` (`4x WD-BENCH-001`) and separate historical v0.3.1 baseline locks from v0.3.2+ candidate receipts.
     - Re-run `./spec/run_quint_controls.sh --base <base> --head <head>` (`1x WD-QUINT-001`).
     - Run `graphify update .` and refresh `docs/architecture/selune-ontology.json` (`1x WD-KG-001`), plus close the overdue SIM recheck (`sim/mont-mul-jump-table-lowering.md A1`).

**RC2 Gate Commands and Exit Criteria:**
```bash
./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --fresh
./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --exercise --strict-mutants
./bin/selune mars audit openspec/changes/selunecraft-v3/obligations.mars
./bin/selune mars status openspec/changes/selunecraft-v3/obligations.mars --audit --json
./bin/selune hygiene --docs
./bin/selune warden gate --strict
```
- **RC2 Exit Criteria:** All `23/23` browser rows pass on the target tree, and all `29/29` Blender assets pass `SC3-D-001..015` plus byte-verified `SC3-D-012`. Under `mars status --audit --json`, all `5/5` `_model` rows report `model-proved` (`L3`) with exact mutant kill sets under `--strict-mutants`, and `./bin/selune warden gate --strict` reports `0` `CRITICAL`, `0` `HIGH`, and `0` `MEDIUM` findings.

---

### Phase 3 — v3.0 GA Release Cut, Tag Gate, and Rollback Plan

**Pre-Tag Checklist (on clean `git status`, recorded `HEAD` and `HEAD^{tree}`):**
1. Owner sign-off recorded in `openspec/changes/selunecraft-v3/design.md` (Section 3 table below) and synced to code constants, scenarios, and manifest digests.
2. Command `cmp libs/mars/lean/MarsAudit.lean mars-next/lean/MarsAudit.lean` exits `0`.
3. Spec and build gates exit `0` on the exact release tree: `drwatt validate` (`72`), `drwatt ears --strict` (`0` defects and `0` warnings), all `72/72` manifest checks under `SELUNE_REPO="$PWD"`, `3`-target `moon test --frozen --deny-warn`, `./build_web.sh`, and `./bin/selune mbti-refresh --check`. Formal, browser, and hygiene gates also exit `0`: `23/23` browser receipts, `mars check --fresh --exercise --strict-mutants`, `mars audit`, `./bin/selune hygiene --full`, and `./bin/selune warden gate --strict`.
4. Hygiene checks confirm `git diff --name-only -- held_out_tests/` is empty, `0` `.py` files exist in the repository, attribution findings stay at `0` (`WD-ATTR-001/002=0`), and every cited receipt `TREE` matches `git rev-parse 'HEAD^{tree}'`.
5. Cut annotated release tag (owner approval required before pushing to remote) and archive `games/selunecraft/web/` bundle digests (`selunecraft_mbt.mjs`, `selunecraft_wasm_gc.wasm`, `opfs_regions.js`, `gen_worker.js`).

**Rollback Plan:**
- **Runtime / Web Deployment Rollback:** Re-publish the pinned v2 static bundle (`d8ee102` web build artifacts) behind the release manifest pointer; v2 saves remain untouched because v3 migration (`SC3-A-018`) preserves the source v2 save until destination validation succeeds and never switches authoritative storage back ends (`SC3-A-021`).
- **Packed-Vertex / Bloom Feature Rollback:** `webgl.js` keeps the 11-float vertex path behind a single switch (`SC3-B-004`) and falls back to no-bloom on float render-target absence or allocation failure (`SC3-B-008`, `SC3-B-012`), enabling immediate runtime downgrade without data loss.
- **Git / Branch Rollback:** Keep `master` protected until the GA gate passes; if a post-cut defect emerges on `fix/spec-audit-2026-12-04`, revert only the release-cut commit (`git revert`), never rewrite published tags or mutate historical receipts.

---

## 3. One-Page Owner Sign-Off Decision Table

All items below come from `openspec/changes/selunecraft-v3/design.md:18-22`. Fixed targets already set by the owner (`1.0 m` block scale, `+Y` up, `16` texels/block, `16^3` subchunks, `8` lunar phases, `20 min` default day length, and the **Moonglows** name) are excluded from open sign-off. Changing any value below requires updating the constant, scenario, manifest digest, and MARS `covers` digest in one atomic change.

| # | Decision Item (`design.md`) | Working Default | Concrete Options | Spec Impact |
|---|---|---|---|---|
| **D1** | **v2 Save Migration Scope (`SC3-A-018`)** | Copy v2 terrain and edits into v3 chunks; keep source until validated; reopen prior rev if interrupted | **(A) Keep in v3.0 GA** (ship full v2-to-v3 migrator)<br>**(B) Defer to v3.1** (v3 opens new worlds only; keep v2 read-only) | `SC3-A-018` (`M2`) |
| **D2** | **Horizon LOD Milestone (`SC3-B-010`, M5)** | Deferred milestone (`32`-chunk horizon, reduced-detail band `9..32`) | **(A) Keep deferred to v3.1** (ship `8`-chunk full-detail in v3.0)<br>**(B) Pull into v3.0 GA** (adds browser horizon verification to RC2) | `SC3-B-010` (`M5`) |
| **D3** | **World Mob Cap (`SC3-C-020`, `SC3-B-006`)** | `64` (`MAX_MOBS`, unchanged from v2); Moonglows excluded; `200` synthetic sheep for instancing test | **(A) Keep `64`** (current v2 parity)<br>**(B) Raise to `128`** for unbounded streamed worlds (update `entities.mbt` and `SC3-C-020` scenario) | `SC3-C-020`, `SC3-B-006` |
| **D4** | **World Domain and Streaming Geometry** | Signed 32-bit chunk X/Z (`-2^31..2^31-1`), height `48`, streaming radius `8`, hysteresis `2` (evict `10`), `32x32` OPFS regions | **(A) Approve defaults**<br>**(B) Expand vertical height** (e.g., `64` or `128`; changes chunk size, mesher, and v2 migration) | `SC3-A-001,010,011,016,023` |
| **D5** | **Packed Vertex Layout (`SC3-B-004`)** | `8` bytes (`2` little-endian `UInt32` words; `IMPLEMENTATION-SPEC-PACKET.md` §3, layout v1) | **(A) Approve v1 8-byte layout** (unblocks Lean `SC3-B-004` lemma and WebGL2 switch)<br>**(B) Revise bit widths** (e.g., for taller subchunks or extra light bits) | `SC3-B-004` |
| **D6** | **Rendering Loads and Frame Sample** | `16` dynamic point lights, `600` warmed frames on `wasm-gc` (`0` app allocs), bloom luminance `0.85` | **(A) Approve defaults**<br>**(B) Tighten or relax** point-light count (`8`/`32`) or warmed sample window (`300`/`1200`) | `SC3-B-007,008,009`, `SC3-D-008` |
| **D7** | **Conduit Source Strength (`SC3-C-004`)** | Source strength `8`, decay `-1` per block | **(A) Approve `8`** (matches current Quint model bounds)<br>**(B) Change to `15`** (requires re-checking Quint state-space bounds) | `SC3-C-004,005,013` |
| **D8** | **Moonglow Kinematics (`SC3-C-017..019`)** | Spawn radius `2` blocks, follow speed `<= 3.0 m/s` (vs `5.4 m/s` walk), trail `2.5` blocks, catch-up `24` blocks | **(A) Approve defaults**<br>**(B) Tune feel** after interactive playtest (updates constants, `SC3-C-018` sentence, and digest) | `SC3-C-017..019`, `SC3-D-013` |
| **D9** | **Allowed Day-Length Range (`SC3-C-010,016`)** | Default `1200 s` (`20 min`); allowed settings range `120..7200 s` | **(A) Approve `120..7200 s`**<br>**(B) Set narrower range** (e.g., `300..3600 s`) | `SC3-C-010,015,016` |
| **D10** | **Asset, Texel, and VFX Budgets** | Texel density `16 +/- 1` texels/m; `512` live particles (weather capped at `100` during spells; worst-case `510`); overdraw `4` per effect / `8` combined; per-card triangle/part/clip budgets (`CitrineSolarOrb` `96`, `BluishWhiteLunarOrb` `104`) | **(A) Approve card budgets and `512` pool**<br>**(B) Adjust card budgets or settle `SC3-DA-006` (`Petalhare` vs `SilverWolf`)** before exporting the remaining `21` RC2 assets | `SC3-D-002,003,005,007,014` |

**Owner Sign-Off Record:** Record chosen options (`A`/`B` or custom bounds) with date and measurement fixtures in `openspec/changes/selunecraft-v3/design.md` before RC2 freeze.
