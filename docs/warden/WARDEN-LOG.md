# Selune Warden — Persistent Process Audit Log

Append-only meta-process audit log for the Selune v0.3.0 / Silverfire workflow covering hygiene, formal-verification integrity, ABI/wire alignment, host safety, stream liveness, and workflow leverage.

- **Scanner Refinements (effective Tick 1+):**
  - Classify non-ignored tracked/untracked `*.py` files separately from `.gitignore`d directories (`tools/vendor/`, `games/selunecraft/audit/`).
  - Use word-boundary matching for model-name hygiene, excluding historical mathematician names (e.g., `Chevalley` in `skills/halmos/corpus/biography-interviews-and-quotations.md`) and distinguishing verbatim third-party research papers under `docs/audit-governance/papers/` from active deliverables.

---

## 2026-12-01T06:50:00Z — Tick 0 (Baseline Audit Sweep; migrated from `docs/process-watcher/WATCH-LOG.md`)

- **Repo HEAD:** `d7f5d8f` (`master`), `120` dirty/untracked status entries, `1` worktree.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`38%`); `/tmp` `1.1G` (`2%`, over 1 GiB host cap); `/dev/shm` `135M`; `huginn` SSH master active (`/` 50%, `/tmp` 33%, no Selune temp bloat).
- **Active Streams:** `mbt-cells` (`0m`), `selune-crypto-audit` (`2m`), `selune-mc-prep` (`3m`), `selune-ecdsa-prep` (`5m`), `selune-halmos-prep` (`6m`), `selune-audit-research` (`23m`, active in `libs/silverfire_cat` `1m` ago). Brief lint: `19/19` recent briefs cite `tokenoptimizer` and have `0` bare `$VAR` `rm` calls.

### Findings

1. **[HIGH] Stale MARS `code_pin` SHA-256 hashes (33/109 stale across 2 ledgers)**
   - **Evidence:** `openspec/changes/selune-ecdsa/obligations.mars:311-889` has `29/50` stale pins (`0` missing files, `0` missing symbols) across `libs/crypto_field/{secp256k1,p256,params}.mbt`, `libs/crypto_curve/{secp256k1,p256}.mbt`, `libs/crypto_ecdsa/verify.mbt`, `libs/crypto_codec/hmac.mbt`, `libs/crypto_ffi/secret_arena.mbt`, and `libs/silverfire_cat/vocab_bridge.mbt`; `openspec/changes/selune-cardano-ledger/obligations.mars:940,958,959,997` has `4/52` stale pins on `libs/cardano_ledger/bbody_exec.mbt` (`expected=237fb5923763`, `actual=6b67f1240928`). (`selune-v030/obligations.mars` `5/5` and `verification/multicore/obligations.mars` `2/2` are clean.)
   - **Fix:** Re-sync all 33 `code_pin` SHA-256 digests and re-run `mars1 check --fresh` after active ECDSA/Cardano/Silverfire cells settle.

2. **[HIGH] Disallowed AI model/seat names leaked into active v0.3.0 deliverables (co-author trailers: 0 hits)**
   - **Evidence:** Uncommitted/new files contain model-name attribution tokens: `libs/silverfire_cat/{audit_r1_wbtest.mbt,audit_r2_wbtest.mbt,functor_assurance.mbt,reflow_svg.mbt,custom_smc.mbt,commutative.mbt,errors_evidence.mbt,string_diagram.mbt,vocab_bridge.mbt}` (`59` hits total), `libs/cardano_ledger/conway_multicore_wbtest.mbt:2,9` (`2` hits), `site/ecdsa-lab/data/lab-data.json:1215-1302+` (`17` hits), `site/ecdsa-lab/ecdsa-lab.js:1414` (`1` hit), `skills/halmos/{lint_mbt/linter.mbt:1139,lint_mbt/linter_wbtest.mbt:39,references/halmos-style-bible.md:56}` (`3` hits), `docs/audit-governance/audit-ontology.json` (`6` hits), `openspec/changes/selune-ecdsa/qa-3roles.md` (`6` hits). Tracked legacy leaks also remain in `site/play/{main.js,audio.js}`, `site/selunecraft-launcher.html:2401`, `libs/crypto_execution/execution_test.mbt:2688`, `docs/SELUNE-IMPROVEMENTS-LOG.md`, `docs/README-GAPS*.md`, and `docs/moonbit-upstream-prs/formal-models/12-*-formal-confirmation/`.
   - **Fix:** Scrub all model/seat names into neutral engineering role/finding IDs (`R1-01`, `R2-A1`, `Formal Methods Seat`, `Cryptographer Seat`) across uncommitted v0.3.0 files before commit, and plan a tracked-file hygiene pass.

3. **[HIGH] Zero-Python repository policy violated (`4` tracked non-ignored `.py` files; `11` `.gitignore`d `.py` files)**
   - **Evidence:** `4` git-tracked non-ignored files in `games/selunecraft/tests/live_harness/{analyze_pcm,preflight_host,self_test_analyzer,verdict}.py` (`0` untracked non-ignored `.py` files); `11` `.gitignore`d files (`1` in `games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py`, `9` in `tools/vendor/tree-sitter-moonbit/`, `1` in `tools/vendor/moonbit-agent-guide/moonbit-c-binding/scripts/run-asan.py`). `skills/halmos/references/twin-agent-rubric.md:220` also still references a `.py` linter command alongside `skills/halmos/lint_mbt`.
   - **Fix:** Port or remove the `4` tracked `games/selunecraft/tests/live_harness/*.py` scripts and remove the `.py` fallback from `skills/halmos/references/twin-agent-rubric.md:220` (keep `.gitignore`d vendor/audit trees separated in reporting).

4. **[HIGH] Formal-verification mirror drift (`proofs/crypto/` vs `libs/crypto_field/`) and missing MARS `drop` controls**
   - **Evidence:** `libs/crypto_field/{mont,p256,params,secp256k1}.mbt` were rewritten (`23:02-23:03`) to use Montgomery multiplication/reduction (`mont_mul_u256`, `mont_reduce_u512_total`, `FpP256.mont`, `FnP256.mont`), while `proofs/crypto/ecdsa_kernels.mbt` (`21:11`) contains `0` Montgomery kernels and has not been updated after Cell 06/07 edits. `libs/cardano_ledger/{bbody_exec,conway_multicore,codec,ratify_enact_epoch,utxo,ledger}.mbt` were also modified (`21:47-23:27`) after `proofs/cardano/conway_kernels.mbt` (`21:46`). Additionally, `openspec/changes/selune-v030/obligations.mars` (`141` open) and `openspec/changes/selune-v030/verification/multicore/obligations.mars` (`18` open) have `drop=0` negative controls.
   - **Fix:** Add `moonc-prove` / Lean 4 Montgomery reduction & carry-bound mirror kernels in `proofs/crypto/` for `libs/crypto_field/mont.mbt`, verify Conway kernel parity after `bbody_exec.mbt` edits, and add `drop` negative controls to both `selune-v030` MARS ledgers.

5. **[MEDIUM] Host `/tmp` exceeds 1 GiB RAM/GPU-memory limit (`1.1G`)**
   - **Evidence:** `df -h /tmp` shows `1.1G` used (host rule caps `/tmp` and `/dev/shm` at `<= 1 GB`); largest consumers are `/tmp/wrap9dbg` (`487M`) and `/tmp/drwatt-incremental-{4np586h5,2j96zei3}` (`224M`).
   - **Fix:** Reap stale debug/incremental directories from `/tmp` (using literal paths) so `/tmp` stays comfortably below `1 GiB`.

6. **[MEDIUM] Wire-header alignment clean; `silverfire_mt_web` op coverage, `ffi/` + `bindings/`, and `.mbti` freshness pending**
   - **Evidence:** `libs/silverfire_mt/types.mbt` and `libs/silverfire_mt_web/{types.mbt,host/sfmt_codec.mjs}` match 100% on 32-byte LE header layout, `SFMT_MAGIC=0x53464D54`, `SFMT_VERSION=1`, `SFMT_READY_PAYLOAD_BYTES=72`, `MAX_FRAME_BYTES=4MiB`, `MAX_WORKERS=32`, `MSG_*` (`1..5`), and `MtOpKind` (`1..6`). However, `libs/silverfire_mt_web/kernel.mbt:8-11` still uses `sfmt-v1/sha256-pure-mbt/tables-warmed` (Cell 07 ECDSA wiring in flight), `ffi/` and `bindings/` do not exist yet (Cells 04 & 10 briefed `3m` ago), and `libs/silverfire_cat/pkg.generated.mbti` (`23:07`) predates `11` edited `.mbt` files (`23:31-23:47`).
   - **Fix:** Run `moon info` on `libs/silverfire_cat` before closing Cell 14, and cross-check ABI constants against `libs/silverfire_mt/types.mbt` as soon as `ffi/c/include/silverfire.h` and `bindings/{cpp,rust,haskell,ts}` land.

7. **[MEDIUM] Early quietness watchpoints (`>15m` since brief, no report file yet)**
   - **Evidence:** `selune-crypto-audit/BRIEF-cell05-formal-other-half.md` (`16m` old, verify `docs/formal-methods/` output on next tick); `selune-audit-research/silverfire-cat-audit/BRIEF-cell14-round2-close.md` (`23m` old, actively writing `libs/silverfire_cat/audit_r2_wbtest.mbt` `1m` ago — not stalled).
   - **Fix:** Monitor `docs/formal-methods/` and `silverfire-cat-audit/` on Tick 1 (`+5m`) and escalate if Cell 05 remains silent past `25m`.

8. **[IMPROVEMENT] Workflow leverage & `llm-wiki/SIM.md` candidates**
   - **SIM-1 (Pre-commit Hygiene Gate):** Add a fast non-Python repo gate (`scripts/selune-hygiene-gate.sh` or native MoonBit subcommand) failing on non-ignored `*.py`, disallowed model-name strings in `libs/ ffi/ bindings/ site/ skills/ docs/`, stale `.mars` `code_pin`s, and stale `pkg.generated.mbti`.
   - **SIM-2 (Proof-Mirror Coupling on Optimization Cells):** Require optimization cells that edit `.mars`-pinned files (e.g., Montgomery rewrite in `libs/crypto_field/`) to declare mirror-impact status and trigger a `proofs/` + `code_pin` sync task automatically.
   - **SIM-3 (End-of-Wave Scratch & Cell Reaping):** `/mnt/ai-scratch/mbt-cells` retains `46` dirs (`1.7G`, many `r0..r4`/`rcpt-*` from 3–9h ago) and `/mnt/ai-scratch/tmp` holds `6.2G`; reap merged/closed wave scratch at wave end to preserve unified GPU memory headroom.
   - **SIM-4 (Single-Source Silverfire ABI Table):** Generate or parity-test `ffi/c/include/silverfire.h` and `bindings/{cpp,rust,haskell,ts}` constants from one canonical ABI manifest so 6 surfaces cannot drift.

---

## 2026-12-01T06:54:00Z — Tick 1 (Delta Audit; migrated to `docs/warden/WARDEN-LOG.md`)

- **Delta vs Tick 0:** `DIRTY=135` (`+15`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0` delta), `STALE_PINS=33/109` (`0` delta: `selune-ecdsa` `29/50`, `selune-cardano-ledger` `4/52`), `CO_AUTHORED_LEAKS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`39%`, `+1%`); `/tmp` `1.1G` (still over `1 GiB` cap); `huginn` unchanged (`/` 50%, `/tmp` 33%, no new Selune scratch).
- **Liveness:** All streams active (`mbt-cells` `0m`, `selune-v030-review` `1m`, `selune-crypto-audit` `7m`, `selune-mc-prep` `8m`, `selune-ecdsa-prep` `10m`, `selune-halmos-prep` `11m`). Cell 05 watchpoint **resolved**: `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` (`43 KB`) landed at `23:43`. `10/10` briefs in `selune-v030-review` pass `tokenoptimizer` and `bare_rm=0`.

### New & Updated Findings

1. **[HIGH] NEW model-name leak in freshly landed `skills/crypto-assurance/SKILL.md:89` (outside Cell 03 scrub scope)**
   - **Evidence:** `skills/crypto-assurance/SKILL.md:89` (written `23:50`) names three disallowed model/seat identifiers in the 3-family auditor checklist; `BRIEF-cell03-hygiene-scrub.md` only targets `skills/halmos/` and does not cover `skills/crypto-assurance/`. Newly landed `ffi/`, `bindings/ts/`, `libs/formal_bridge/`, `docs/formal-methods/`, and `libs/silverfire_mt_web/` are all clean (`0` hits).
   - **Fix:** Replace the three model names at `skills/crypto-assurance/SKILL.md:89` with neutral disjoint-family phrasing (`three strictly disjoint model-vendor families`) before commit.

2. **[MEDIUM] Newly landed `ffi/c/include/silverfire.h`, `bindings/ts/`, and `libs/silverfire_mt_web` ECDSA ops verified ABI-aligned; C++/Rust/Haskell still pending**
   - **Evidence:** `ffi/c/include/silverfire.h` (`SF_ABI_VERSION=0x00010000`, `SF_OK=0`..`SF_ERR_CANCELLED=-10`, `SF_VERIFY_*=0..2`, `SF_PROFILE_*=1..3`, `SF_CAP_*=1<<0..4`, `SF_MAX_WORKERS=32`, `SF_MAX_FRAME_BYTES=4194304`) matches `bindings/ts/{index.mjs,index.d.ts}` and `libs/silverfire_mt{,_web}` (`VERDICT_OK=0`, `VERDICT_INVALID_SIG=1`, `VERDICT_MALFORMED_CRYPTO=2`, `VERDICT_INVALID_ITEM=251`, `250`) 1:1. `libs/silverfire_mt_web/kernel.mbt` now wires `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, and `EcdsaP256Der` (`pkg.generated.mbti` freshly regenerated).
   - **Fix:** Re-run ABI parity check as `ffi/c/*.c` and `bindings/{cpp,rust,haskell}` land on subsequent ticks.

3. **[MEDIUM] Stale `pkg.generated.mbti` across 3 packages**
   - **Evidence:** `libs/silverfire_cat/pkg.generated.mbti` (`8` newer non-test `.mbt` files), `libs/evidence/pkg.generated.mbti` (`1`), and `libs/toolchain/pkg.generated.mbti` (`1`) trail recent `.mbt` edits.
   - **Fix:** Run `moon info` on `libs/silverfire_cat`, `libs/evidence`, and `libs/toolchain` before committing.

4. **[IMPROVEMENT] False-positive filter refinement applied**
   - **Evidence:** `skills/halmos/corpus/biography-interviews-and-quotations.md:306` contains a legitimate historical mathematician surname (`Chevalley`) and `docs/audit-governance/papers/` holds verbatim external papers; both are now separated/excluded from active deliverable leak counts.
   - **Fix:** Encode word-boundary + historical-name + external-paper exclusions into `SIM-1` pre-commit hygiene gates.

---

## 2026-12-01T06:57:00Z — Tick 2 (Delta Audit)

- **Delta vs Tick 1:** `DIRTY=136` (`+1`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=33/109` (`0`: `selune-ecdsa` `29/50`, `selune-cardano-ledger` `4/52`), `CO_AUTHORED_LEAKS=0`, `STALE_MBTI_PKGS=2` (`-1`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`39%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `163M`; `huginn` `/` `50%`, `/tmp` `33%`.
- **Liveness:** Active writes across `ffi/c/`, `bindings/{rust,haskell}/`, `libs/{formal_bridge,warden,silverfire_cat,silverfire_mt_web}/`, `skills/`, `openspec/changes/selune-ecdsa/receipts/` (`ecdsa-benchmarks-huginn.json`, `silverfire-mt-muninn-scaling.json`). `mbt-cells` `0m`, `selune-ecdsa-prep` `1m`, `selune-v030-review` `3m`, `selune-crypto-audit` `11m`, `selune-mc-prep` `12m`, `selune-halmos-prep` `15m`. Cell 14 brief age `31m` is NOT stalled (`libs/silverfire_cat/{silverfire_cat_test.mbt,pkg.generated.mbti}` updated `2m` ago).

### Closures & Updated Findings

1. **[CLOSED] Tick 1 model-name & hygiene fixes verified**
   - **Evidence:** `skills/crypto-assurance/SKILL.md` (`0` leaks), `docs/audit-governance/audit-ontology.json` (`0` leaks), `openspec/changes/selune-ecdsa/qa-3roles.md` (`0` leaks), `skills/halmos/references/twin-agent-rubric.md` (`0` `.py` refs), and `libs/silverfire_cat/pkg.generated.mbti` (regenerated `23:55`) all cleared.
   - **Remaining Carry-Over [HIGH]:** `libs/silverfire_cat` (`59`), `site/ecdsa-lab` (`18`), `skills/halmos` (`3`), `libs/cardano_ledger` (`2`); `33/109` stale MARS `code_pin`s; `4` tracked `.py` files; `proofs/crypto/` Montgomery mirror gap (Cell 05 in flight).

2. **[MEDIUM] C client & Rust FFI bindings verified 1:1 ABI-aligned; Haskell & C++ in flight**
   - **Evidence:** `ffi/c/src/silverfire_client.c` (`SFMT_MAGIC_U32=0x53464D54U`, `SFMT_HEADER_BYTES=32U`, `SFMT_READY_PAYLOAD_LEN=72U`, `SFMT_MSG_*=1..5`, `SFMT_OP_*=1..5`, `SFMT_VERDICT_*=0,1,2,251`) and `bindings/rust/silverfire-sys/src/lib.rs` (`SF_ABI_VERSION=0x00010000`, `SF_OK=0..-10`, `SF_VERIFY_*=0..2`, `SF_PROFILE_*=1..3`, `SF_CAP_*=1<<0..4`, `#[repr(C)]` + compile-time `assert!`s + `sf_abi_layout_local()`) match `ffi/c/include/silverfire.h`, `bindings/ts/`, and `libs/silverfire_mt{,_web}` with zero drift. `bindings/haskell/src/Silverfire/Cardano/Cip49.hs` just landed; `bindings/cpp/` not yet present.
   - **Fix:** Audit `bindings/haskell/` and `bindings/cpp/` constants and FFI structs on Tick 3.

3. **[MEDIUM] Huginn temp benchmark directory watchpoint & remaining stale `.mbti`s**
   - **Evidence:** On `huginn`, `/tmp/tmp.Uu8rnsNumn/bench-*.log` appeared within the last `30m` alongside landed `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json`; `libs/evidence/pkg.generated.mbti` (`1`) and `libs/toolchain/pkg.generated.mbti` (`1`) remain stale.
   - **Fix:** Verify on Tick 3 whether `/tmp/tmp.Uu8rnsNumn` on `huginn` is an active bench or leftover needing cleanup, and run `moon info` on `libs/evidence` and `libs/toolchain`.

---

## 2026-12-01T07:02:00Z — Tick 3 (Delta Audit)

- **Delta vs Tick 2:** `DIRTY=139` (`+3`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=33/109` (`0`: `selune-ecdsa` `29/50`, `selune-cardano-ledger` `4/52`), real co-author trailers `0` (`4` regex/test literals inside `libs/warden/{checks.mbt,wbtest.mbt}` only), `STALE_MBTI_PKGS=5` (`+3` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`, `-1%`); `/tmp` `1.1G` (still over `1 GiB` cap); `/dev/shm` `148M`; `huginn` clean (`/` `50%`, `/tmp` `33%`, `/tmp/tmp.Uu8rnsNumn` confirmed unrelated `2026-11-20` 816K dir; zero Selune temp bloat).
- **Liveness:** All active streams moving (`mbt-cells` `0m`, `selune-mc-prep` `0m`, `selune-audit-research` `2m`, `selune-v030-review` `3m`, `selune-ecdsa-prep` `6m`). `selune-crypto-audit` (`16m`) and `selune-halmos-prep` (`20m`) have completed deliverables with no open stalled brief.

### Closures & Updated Findings

1. **[CLOSED] `libs/silverfire_cat` model-name scrub & full 6-surface Silverfire ABI parity achieved**
   - **Evidence:** `libs/silverfire_cat/` dropped from `59` to `0` model-name hits across all `9` files (`23:59-00:00`). Newly landed `bindings/cpp/silverfire.hpp` (binds enums directly to `SF_*` macros + `check_abi_layout()`) and `bindings/haskell/src/Silverfire/Cardano/Cip49.hs` (`sfAbiVersion`, `sfOk..sfErrCancelled`, `sfVerify*`, `sfProfile*`, `sfCap*`, `c_sf_abi_layout_check`) match `ffi/c/include/silverfire.h`, `ffi/c/src/silverfire_client.c`, `bindings/rust/silverfire-sys/src/lib.rs`, `bindings/ts/{index.mjs,index.d.ts}`, and `libs/silverfire_mt{,_web}` 1:1 with zero constant drift.
   - **Remaining Carry-Over [HIGH]:** `site/ecdsa-lab` (`18`), `skills/halmos` (`3`), `libs/cardano_ledger` (`2`); `33/109` stale MARS `code_pin`s; `4` tracked `.py` files (`games/selunecraft/tests/live_harness/*.py`).

2. **[MEDIUM] Montgomery proof mirror in progress; 5 stale `pkg.generated.mbti` files (3 mid-edit)**
   - **Evidence:** `proofs/crypto/mont_fe9_kernels.mbt` landed (`00:01`) to close the Tick 0 Montgomery mirror gap; `proofs/crypto/pkg.generated.mbti` (`1`), `libs/formal_bridge/pkg.generated.mbti` (`3`), and `libs/warden/pkg.generated.mbti` (`3`) trail active edits, alongside carry-over `libs/evidence/pkg.generated.mbti` (`1`) and `libs/toolchain/pkg.generated.mbti` (`1`). Expanded `spec/` scan also notes `1` legacy tracked comment at `spec/cell_lifecycle.qnt:1006`.
   - **Fix:** Regenerate `pkg.generated.mbti` via `moon info` on `proofs/crypto`, `libs/formal_bridge`, `libs/warden`, `libs/evidence`, and `libs/toolchain` as active cells close, and re-verify `code_pin` sync once `mont_fe9_kernels.mbt` settles.

3. **[IMPROVEMENT] Self-exemption rule for native `libs/warden/` detector patterns**
   - **Evidence:** `libs/warden/checks.mbt:481,525,628` and `libs/warden/wbtest.mbt:81` contain literal detector strings that trip naive repo-wide co-author trailer scans.
   - **Fix:** Ensure `libs/warden/` self-scans exclude its own literal rule/test fixtures (or construct test tokens by concatenation) so `selune-warden` never false-positives on its own test suite.

---

## 2026-12-01T07:07:00Z — Tick 4 (Delta Audit)

- **Delta vs Tick 3:** `DIRTY=143` (`+4`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=33/109` (`0`: `selune-ecdsa` `29/50`, `selune-cardano-ledger` `4/52`), real co-author trailers `0`, `STALE_MBTI_PKGS=3` (`-2`: `libs/warden` and `libs/formal_bridge` regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`, `-1%`); `/tmp` `1.1G` (still over `1 GiB` cap); `/dev/shm` `139M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** All active streams moving (`mbt-cells` `1m` running Why3/moonc-prove, `selune-audit-research` `1m`, `selune-v030-review` `1m`, `selune-crypto-audit` `3m`, `selune-mc-prep` `5m`, `selune-ecdsa-prep` `11m`; `selune-halmos-prep` `25m` completed). All `3` newly added briefs (`BRIEF-cell13-formal-cli-receipt.md`, `BRIEF-cell06-p0-cag-hardening.md`, `BRIEF-round3-final-verify.md`) pass `tokenoptimizer` and `bare_rm=0`.

### Closures & Updated Findings

1. **[CLOSED / IN PROGRESS] Montgomery & `fe9` formal mirrors + Lean 4 `bv_decide` proofs landed (0 `sorry`, 0 custom axioms)**
   - **Evidence:** `proofs/crypto/mont_fe9_kernels.mbt`, `proofs/crypto/mont_fe9_kernels_wbtest.mbt` (`00:04`), and `spec/silverfire_field_bv_proofs.lean` (`00:06`; `0` `sorry`, `0` `admit`, `0` custom `axiom`) landed cleanly with `0` model-name leaks. `skills/warden/*`, `libs/warden/*`, `libs/formal_bridge/cmd/selune_formal/*`, and `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` also landed with `0` model-name leaks and fresh `pkg.generated.mbti`.
   - **Remaining Carry-Over [HIGH]:** `33/109` stale MARS `code_pin`s (will need re-sync AFTER active Cell 06 CAG hardening edits land), `site/ecdsa-lab` (`18`), `skills/halmos` (`3`), `libs/cardano_ledger` (`2`), `4` tracked `.py` files, and `8` pre-audit `CAG` HardBlocks (`F-01..F-08` from `cell06-preaudit-cag-report.md`, already dispatched to `BRIEF-cell06-p0-cag-hardening.md`).

2. **[MEDIUM] `3` stale `pkg.generated.mbti` files remain (`proofs/crypto`, `libs/evidence`, `libs/toolchain`)**
   - **Evidence:** `proofs/crypto/pkg.generated.mbti` trails `mont_fe9_kernels.mbt` (`00:04`, active cell in flight); `libs/evidence/pkg.generated.mbti` and `libs/toolchain/pkg.generated.mbti` remain carry-over stale.
   - **Fix:** Run `moon info` on `proofs/crypto` when Cell 05 finishes, and on `libs/evidence` + `libs/toolchain` before commit.

3. **[IMPROVEMENT] `SIM-5` — Static Warden rule banning `pub` raw-`FixedArray` / `.unsafe_get` crypto APIs**
   - **Evidence:** `cell06-preaudit-cag-report.md` (`F-01` / `CAG-02`) caught `35` `pub fn fe9_*` functions in `libs/crypto_field/fe9.mbt` exposing raw `FixedArray[UInt64]` with unchecked `.unsafe_get`/`.unsafe_set` only during pre-audit rather than immediately on edit.
   - **Fix:** Add a static `libs/warden` rule flagging any `pub fn` in `libs/crypto_*` accepting raw `FixedArray` or invoking `.unsafe_get`/`.unsafe_set` without an opaque validated wrapper type.

---

## 2026-12-01T07:12:00Z — Tick 5 (Delta Audit — ESCALATION)

- **Delta vs Tick 4:** `DIRTY=144` (`+1`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=51/109` (`+18`: `selune-cardano-ledger` `4→22/52`, `selune-ecdsa` `29/50`), real co-author trailers `0`, `STALE_MBTI_PKGS=5` (`+2` mid-edit; `proofs/crypto` regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (still over `1 GiB` cap); `/dev/shm` `139M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** All active streams moving (`selune-ecdsa-prep` `0m`, `selune-audit-research` `3m`, `selune-v030-review` `6m`, `mbt-cells` `6m`, `selune-crypto-audit` `8m`, `selune-mc-prep` `10m`; `selune-halmos-prep` `30m` completed). Zero stalled active cells.

### New & Escalated Findings

1. **[CRITICAL] `sf-cat-audit-01` Round 3 of 3 returned `Disposition: BLOCK` (`R2-02` unclosed receipt-binding defect)**
   - **Evidence:** Round-3 verification report under `/mnt/ai-scratch/selune-audit-research/silverfire-cat-audit/` (`00:09`) closes `11/12` merged Round-2 roots but flags `R2-02` (Class 1 unclosed prior finding, Critical): `libs/silverfire_cat/errors_evidence.mbt:813-820,956-975,1079-1113,1244-1293` and `libs/silverfire_cat/commutative.mbt:888-910` validate trusted receipts without binding the equality statement/paths or trusted revision, so a verified receipt still certifies a modified false equality claim.
   - **Fix:** Bind receipt verification to canonical equality statement/path digest and trusted revision in `libs/silverfire_cat/{errors_evidence,commutative}.mbt`, add a negative changed-claim regression test, and re-verify before release.

2. **[HIGH] Stale MARS `code_pin` count escalated from `33/109` to `51/109` (`+18` in `selune-cardano-ledger`)**
   - **Evidence:** `openspec/changes/selune-cardano-ledger/obligations.mars` rose from `4/52` to `22/52` stale pins after `proofs/cardano/conway_kernels.mbt` (`00:09`) was refactored into a zero-drift delegation wrapper over canonical `libs/cardano_ledger/kernels/conway_kernels.mbt` alongside `libs/cardano_ledger/{value,utxo}.mbt` (`00:11`). `openspec/changes/selune-ecdsa/obligations.mars` remains at `29/50` stale while Cell 06 CAG hardening edits `libs/crypto_field/{fe9,mont}.mbt`.
   - **Fix:** Re-sync all `51` `code_pin` SHA-256 digests across `selune-cardano-ledger` and `selune-ecdsa` (plus add pins for newly introduced `libs/cardano_ledger/kernels/conway_kernels.mbt` and `libs/crypto_field/{mont,fe9}.mbt`) and re-run `mars1 check --fresh` once Cell 06 finishes.

3. **[CLOSED / PROGRESS] Cell 06 `Fe9` opaque-wrapper hardening & Cardano zero-drift kernel delegation landed**
   - **Evidence:** `libs/crypto_field/fe9.mbt:60,67,213-715` (`00:12`) now encapsulates limbs behind opaque `Fe9` and `Fe9Table` structs with checked `fe9_*_from_raw_limbs(...) -> Fe9?` entrypoints (closing CAG `F-01` raw-`FixedArray` public exposure). `proofs/cardano/conway_kernels.mbt` now delegates 1:1 to `libs/cardano_ledger/kernels/conway_kernels.mbt`. `spec/silverfire_field_bv_proofs.lean` (`00:08`) remains at `0` `sorry`/`admit`/custom axioms. `proofs/crypto/pkg.generated.mbti` regenerated (`00:08`).
   - **Fix:** Run `moon info` on `libs/cardano_ledger`, `libs/crypto_field`, `libs/crypto_custody`, `libs/evidence`, and `libs/toolchain` after edits settle.

---

## 2026-12-01T07:17:00Z — Tick 6 (Delta Audit — Permanent CAG Gate Armed + 2-0 Unanimous R3 Block)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`); active crypto pre-audit packet `BRIEF-cell06-preaudit-cag.md` references it directly, and native `libs/warden/checks.mbt:1081-1145` now encodes `WD-CAG-001..WD-CAG-003`.
- **Delta vs Tick 5:** `DIRTY=144` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=60/109` (`+9`: `selune-cardano-ledger` `22→31/52`, `selune-ecdsa` `29/50`), real co-author trailers `0`, `STALE_MBTI_PKGS=6` (`+1`: `libs/crypto_curve` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `139M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-ecdsa-prep` `0m`, `mbt-cells` `1m` compiling `cell12-direct-proofs`, `selune-audit-research` `2m`, `selune-v030-review` `11m`, `selune-crypto-audit` `13m`, `selune-mc-prep` `15m`; `selune-halmos-prep` `35m` completed). Zero stalled active cells.

### New, Escalated & Closed Findings

1. **[CRITICAL — ESCALATED TO 2-0 UNANIMOUS] `sf-cat-audit-01` Round 3 of 3 is now a 2-0 unanimous `BLOCK` on `R2-02`**
   - **Evidence:** The second independent Round-3 report under `/mnt/ai-scratch/selune-audit-research/silverfire-cat-audit/` (`00:15`, lines `3-20`) independently confirmed `Disposition: BLOCK` solely on `R2-02` (`R3-B1`: receipt not bound to diagram equality claim; `11/12` other roots unanimously `CLOSED`, `0` regressions). Under `bounded-audit`, Round 3 is the hard cap (`X = 3`: no prose Round 4).
   - **Fix:** Apply one bounded deterministic patch binding receipt validation to canonical equality claim/path digest + trusted revision in `libs/silverfire_cat/{errors_evidence,commutative}.mbt` and verify via machine gate (or blinded arbitration) before release.

2. **[HIGH — ESCALATED] Stale MARS `code_pin`s climbed `51/109 → 60/109` (`selune-cardano-ledger` `31/52`, `selune-ecdsa` `29/50`)**
   - **Evidence:** `libs/cardano_ledger/{utxo,ratify_enact_epoch,bbody_exec}.mbt` (`00:12`) updated during Cell 12 direct-proof wiring, invalidating `9` more pins in `openspec/changes/selune-cardano-ledger/obligations.mars` (`31/52` stale; `0` missing files/symbols). `libs/crypto_curve/fast_secp256k1.mbt` (`00:16`) also edited by active Cell 06 CAG hardening.
   - **Fix:** Re-sync all `60` `code_pin` digests and regenerate `6` stale `pkg.generated.mbti` files (`cardano_ledger`, `crypto_curve`, `crypto_custody`, `crypto_field`, `evidence`, `toolchain`) once Cell 06 and Cell 12 finish.

3. **[CLOSED] `libs/cardano_ledger` model-name leaks cleared (`2 → 0`)**
   - **Evidence:** `libs/cardano_ledger/conway_multicore_wbtest.mbt` (`00:12`) now has `0` model-name hits; remaining uncommitted active leaks are `site/ecdsa-lab` (`18`) and `skills/halmos` (`3`).
   - **Fix:** Scrub remaining `site/ecdsa-lab` (`18`) and `skills/halmos` (`3`) hits before release commit.

---

## 2026-12-01T07:22:00Z — Tick 7 (Delta Audit)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet missing the checklist.
- **Delta vs Tick 6:** `DIRTY=144` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=62/109` (`+2`: `selune-ecdsa` `29→31/50` mid-Cell-06 CAG hardening, `selune-cardano-ledger` `31/52`), real co-author trailers `0`, `STALE_MBTI_PKGS=6` (`libs/evidence` and `libs/toolchain` closed; `libs/crypto_ecdsa` and `libs/silverfire_cat` added mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `139M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-ecdsa-prep` `0m`, `mbt-cells` `0m`, `selune-audit-research` `4m`, `selune-v030-review` `16m` with active Cell 06 edits in `libs/crypto_{field,curve,ecdsa}` `1-4m` ago; `selune-crypto-audit` `18m`, `selune-mc-prep` `20m`, `selune-halmos-prep` `40m` completed). All new briefs pass `tokenoptimizer` and `bare_rm=0`.

### Closures & Updated Findings

1. **[CLOSED] `skills/halmos` model-name leaks cleared (`3 → 0`) & `libs/{evidence,toolchain}` `.mbti` regenerated**
   - **Evidence:** `skills/halmos/{references/halmos-style-bible.md,lint_mbt/linter.mbt,lint_mbt/linter_wbtest.mbt}` (`00:21`) now have `0` model-name hits; `site/ecdsa-lab` (`18`) is the sole remaining uncommitted active deliverable with model-name leaks. `libs/evidence/pkg.generated.mbti` and `libs/toolchain/*/pkg.generated.mbti` regenerated at `00:21`.
   - **Fix:** Scrub remaining `site/ecdsa-lab` (`18`) leaks before commit.

2. **[IN PROGRESS] Deterministic `R2-02`/`R3-B1` closure and Cell 06 CAG P0 hardening actively writing**
   - **Evidence:** `BRIEF-cell14-r3-b1-deterministic-close.md` dispatched and `libs/silverfire_cat/errors_evidence.mbt` updated (`00:21`); Cell 06 updated `libs/crypto_field/{secp256k1,p256}.mbt`, `libs/crypto_curve/{fast_secp256k1,fast_p256,crypto_curve_wbtest}.mbt`, and `libs/crypto_ecdsa/rfc6979.mbt` (`00:18-00:21`).
   - **Fix:** Re-verify `R2-02` closure, re-sync all `62` stale MARS `code_pin`s, and run `moon info` on the `6` mid-edit packages (`cardano_ledger`, `crypto_curve`, `crypto_custody`, `crypto_ecdsa`, `crypto_field`, `silverfire_cat`) once active cells close.

3. **[MEDIUM] Upcoming `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` CAG traceability watchpoint**
   - **Evidence:** New v0.4.0 requirements brief under `/mnt/ai-scratch/selune-cardano-prep/` (`-clean` variant) omits `docs/crypto-assurance/crypto-hard-gate-checklist.json` from its read list.
   - **Fix:** Confirm `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` binds its cryptographic & protocol assurance requirements to `docs/crypto-assurance/crypto-hard-gate-checklist.json` (`CAG-01..CAG-36`) once it lands.

---

## 2026-12-01T07:27:00Z — Tick 8 (Delta Audit)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 7:** `DIRTY=144` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=66/109` (`+4`: `selune-ecdsa` `31→35/50` from active `sign.mbt` hardening, `selune-cardano-ledger` `31/52`), real co-author trailers `0`, `STALE_MBTI_PKGS=4` (`-2`: `cardano_ledger`, `proofs/cardano`, `crypto_custody` regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `145M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`mbt-cells` `0m` running `cell06-p0-hardening`, `selune-ecdsa-prep` `4m`, `selune-audit-research` `9m` with active `libs/silverfire_cat` edits `1m` ago, `selune-cardano-prep` `10m` with landed v0.4.0 spec `1m` ago). Zero stalled active cells.

### Closures & Updated Findings

1. **[CLOSED] `openspec/changes/selune-v030/obligations.mars` negative controls added (`drop=0 → 3`, `witness=6`) & 4 `.mbti` files regenerated**
   - **Evidence:** `openspec/changes/selune-v030/obligations.mars` (`00:23`) now has `witness=6`, `drop=3`, and pins live `lean_bv_decide` (`4/4` positive + `2/2` refuted negative controls) and `llvm_ct_smt` (`8/8` Z3/CVC5 relational CT + `4/4` refuted negative controls) receipts (`5/5` `code_pin`s clean). `libs/cardano_ledger/{,kernels/}pkg.generated.mbti`, `proofs/cardano/pkg.generated.mbti`, and `libs/crypto_custody/pkg.generated.mbti` all regenerated (`00:26-00:27`).
   - **Remaining Carry-Over [HIGH]:** `66/109` stale MARS `code_pin`s (`selune-ecdsa` `35/50`, `selune-cardano-ledger` `31/52`), `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files, and `verification/multicore/obligations.mars` (`drop=0`).

2. **[IN PROGRESS] `R2-02`/`R3-B1` fix across `libs/silverfire_cat/` and Cell 06 CAG hardening nearing completion**
   - **Evidence:** `libs/silverfire_cat/{errors_evidence,commutative,functor_assurance,layout_svg_json,presets,audit_r1_wbtest,silverfire_cat_wbtest}.mbt` (`00:22-00:26`, `0` model-name leaks) and `libs/crypto_ecdsa/{sign,crypto_ecdsa_wbtest}.mbt` + `libs/crypto_curve/crypto_curve_wbtest.mbt` (`00:25-00:27`) actively updating. `4` mid-edit packages need `moon info` upon completion (`crypto_curve`, `crypto_ecdsa`, `crypto_field`, `silverfire_cat`).
   - **Fix:** Regenerate the `4` `.mbti` files and re-sync all `66` stale MARS `code_pin`s immediately after Cells 06 and 14 close.

3. **[MEDIUM] `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` landed clean (`0` leaks, `203` lines) with `CL-REQ-046` CAG gate**
   - **Evidence:** `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md:94` (`00:26`) mandates `CAG-01..CAG-36` release-gate evidence (`CL-REQ-046`) but omits the literal file path `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
   - **Fix:** Append the literal path `docs/crypto-assurance/crypto-hard-gate-checklist.json` to `CL-REQ-046` so automated checklist-reference scanners resolve it deterministically.

---

## 2026-12-01T07:32:00Z — Tick 9 (Delta Audit)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 8:** `DIRTY=144` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=66/109` (`0`: `selune-ecdsa` `35/50`, `selune-cardano-ledger` `31/52`), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`-3`: all crypto packages regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `139M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-ecdsa-prep` `0m`, `mbt-cells` `1m` running `silverfire-cat-r3`, `libs/silverfire_cat` + `site/silverfire-cat` updated `1-2m` ago). Zero stalled active cells.

### Closures & Updated Findings

1. **[CLOSED] All crypto-stack `pkg.generated.mbti` files regenerated (`STALE_MBTI_PKGS: 4 → 1`)**
   - **Evidence:** `libs/crypto_{field,curve,ecdsa,custody,core,codec,types}/pkg.generated.mbti` and `libs/protocol_vocab/pkg.generated.mbti` all regenerated (`00:28`) as Cell 06 CAG hardening stabilized. Only `libs/silverfire_cat/pkg.generated.mbti` (`5` newer non-test `.mbt` files) remains stale while Cell 14 finishes `R2-02`/`R3-B1` (rebuilt `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` at `00:30` and updated `libs/silverfire_cat/silverfire_cat_test.mbt` at `00:31`, `0` model-name leaks).
   - **Fix:** Run `moon info` on `libs/silverfire_cat` at Cell 14 close, then run the batch MARS `code_pin` re-sync (`66/109` stale across `selune-ecdsa` and `selune-cardano-ledger`) and final `site/ecdsa-lab` (`18`) model-name scrub before release/3-family audit freeze.

---

## 2026-12-01T07:37:00Z — Tick 10 (Delta Audit — MARS Pins 118/118 Clean)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 9:** `DIRTY=144` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (**`-66`**, all 4 MARS ledgers clean!), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `140M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`mbt-cells` `0m` staging `huginn-mt-stage` with `bare_rm=0`, `libs/silverfire_cat/{presets,reflow_svg}.mbt` edited `0-2m` ago, `selune-ecdsa-prep` `4m`). Zero stalled active cells.

### Closures & Updated Findings

1. **[CLOSED] All `118/118` MARS `code_pin` SHA-256 digests synchronized (`66/109 stale → 0/118 stale`)**
   - **Evidence:** `openspec/changes/selune-cardano-ledger/obligations.mars` (`57/57` valid, `+5` new pins), `openspec/changes/selune-ecdsa/obligations.mars` (`54/54` valid, `+4` new pins), `openspec/changes/selune-v030/obligations.mars` (`5/5` valid), and `openspec/changes/selune-v030/verification/multicore/obligations.mars` (`2/2` valid) all report `stale=0`, `miss_file=0`, `miss_sym=0` (`00:33`).
   - **Remaining Carry-Over [HIGH]:** `site/ecdsa-lab` (`18` model-name leaks — sole remaining uncommitted active deliverable leak) and `4` tracked `.py` files (`games/selunecraft/tests/live_harness/*.py`).

2. **[MEDIUM] `site/silverfire-cat/` compiled bundles trail latest `libs/silverfire_cat/{presets,reflow_svg}.mbt` edits**
   - **Evidence:** `libs/silverfire_cat/presets.mbt` (`00:35`) and `libs/silverfire_cat/reflow_svg.mbt` (`00:37`, `0` model-name leaks) are newer than `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (`00:30`) and `libs/silverfire_cat/pkg.generated.mbti` (`00:00`).
   - **Fix:** Rebuild `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` and run `moon info` on `libs/silverfire_cat` before closing the `R2-02`/`R3-B1` verification gate.

---

## 2026-12-01T07:42:00Z — Tick 11 (Delta Audit)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 10:** `DIRTY=158` (`+14`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `242M` (`+102M`, well under `1 GiB` cap); `huginn` spotless (`/` `50%`, `/tmp` `33%`, zero leftover temp files after scaling run).
- **Liveness:** Active writes (`selune-ecdsa-prep` `0m`, `libs/silverfire_cat/{reflow_svg,layout_svg_json}.mbt` `0-2m` ago, `skills/halmos/SKILL.md` `1m` ago, `selune-mc-prep` `4m`, `mbt-cells` `5m`). Zero stalled active cells.

### Closures & Updated Findings

1. **[CLOSED] Saturated 16-worker `dudect` CT receipt & `huginn` x86_64 scaling receipt landed cleanly**
   - **Evidence:** `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json` (`00:37`), `/mnt/ai-scratch/selune-mc-prep/dudect-16w-saturated-REPORT.md`, and `openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json` (`00:41`, with zero temp artifacts left on `huginn`) all landed cleanly. `site/silverfire-cat/gallery.html` + `9` PNG exports under `site/silverfire-cat/exports/` (`00:38`) and updated `skills/halmos/SKILL.md` (`00:41`) have `0` model-name leaks.
   - **Remaining Carry-Over [HIGH]:** `site/ecdsa-lab` (`18` model-name leaks) and `4` tracked `.py` files (`games/selunecraft/tests/live_harness/*.py`).

2. **[MEDIUM] `libs/silverfire_cat` rebuild & `pkg.generated.mbti` still pending after `00:40-00:42` edits**
   - **Evidence:** `libs/silverfire_cat/{reflow_svg,layout_svg_json}.mbt` (`00:40-00:42`) post-date `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (`00:30`), `site/silverfire-cat/exports/*.png` (`00:38`), and `libs/silverfire_cat/pkg.generated.mbti` (`00:00`).
   - **Fix:** Rebuild `site/silverfire-cat/` JS/atlas/PNG exports and run `moon info` on `libs/silverfire_cat` once SVG layout edits conclude.

---

## 2026-12-01T07:47:00Z — Tick 12 (Delta Audit — `sf-crypto-mc-audit-01` R1 Launched)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). Newly launched `/mnt/ai-scratch/selune-crypto-audit/AUDIT-PACKET.md` (`00:46`) and primary seat brief `BRIEF-crypto-mc-audit-r1.md` explicitly reference `docs/crypto-assurance/crypto-hard-gate-checklist.json` (`TO_OK`, `bare_rm=0`).
- **Delta vs Tick 11:** `DIRTY=158` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `198M` (`-44M`); `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-crypto-audit` `0m` with Round-1 seat stdout live, `libs/silverfire_cat/reflow_svg.mbt` `0m`, `selune-ecdsa-prep` `0m`, `selune-mc-prep` `4m` with `huginn-mt-scaling.md` landed). Zero stalled active cells.

### Updated Findings & Notes

1. **[MEDIUM] Seat-variant Round-1 crypto audit brief references `CAG-01..CAG-36` via `AUDIT-PACKET.md` rather than literal JSON path**
   - **Evidence:** The secondary seat brief under `/mnt/ai-scratch/selune-crypto-audit/` (`00:46:10`, `TO_OK`, `bare_rm=0`) mandates reading `AUDIT-PACKET.md` (which cites `docs/crypto-assurance/crypto-hard-gate-checklist.json`) and explicitly cites `CAG-01..CAG-36`, but omits the literal `crypto-hard-gate-checklist.json` filename itself.
   - **Fix:** Include the literal path `docs/crypto-assurance/crypto-hard-gate-checklist.json` directly in every seat brief template (in addition to `AUDIT-PACKET.md`) so per-file checklist-reference checks pass unconditionally.

2. **[MEDIUM] Carry-over `libs/silverfire_cat` SVG/layout polish still in flight**
   - **Evidence:** `libs/silverfire_cat/{layout_svg_json,reflow_svg}.mbt` and `site/silverfire-cat/silverfire-cat.css` updated (`00:42-00:47`, `0` model-name leaks); `libs/silverfire_cat/pkg.generated.mbti` (`6` newer non-test `.mbt` files) and `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (`00:30`) remain due for rebuild when polish completes.
   - **Remaining Carry-Over [HIGH]:** `site/ecdsa-lab` (`18` model-name leaks) and `4` tracked `.py` files (`games/selunecraft/tests/live_harness/*.py`).

---

## 2026-12-01T07:53:00Z — Tick 13 (Delta Audit — NEW HIGH Receipt-Freshness Drift)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`).
- **Delta vs Tick 12:** `DIRTY=158` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `206M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-crypto-audit` `1m` with Round-1 domain verification live, `selune-ecdsa-prep` `0m`, `mbt-cells` `1m`, `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` freshly rebuilt at `00:50`). Zero stalled active cells.

### New & Updated Findings

1. **[HIGH] Stale pre-hardening verification receipts in `openspec/changes/selune-ecdsa/receipts/` & `AUDIT-PACKET.md` path/claim mismatch**
   - **Evidence:** Direct disk inspection confirms three archived receipts predate Cell 05/06 edits (`00:04-00:25`):
     - `openspec/changes/selune-ecdsa/receipts/proofs-crypto.{default,machine-int}.{proof-receipt,policy}.json` (`21:48`) predate `proofs/crypto/mont_fe9_kernels.mbt` (`00:04`), leaving no archived receipt for the `30/30` goals claimed at `AUDIT-PACKET.md:37`.
     - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` (`23:25`) and `ecdsa-benchmarks-huginn.json` (`23:53`) predate Cell 06 CAG hardening (`00:08-00:25`, including `libs/crypto_custody/sha256_internal.mbt:29` `& 63` fix vs `AUDIT-PACKET.md:43` `0 div/idiv` summary).
     - `AUDIT-PACKET.md:22` names non-existent `libs/crypto_ecdsa/der.mbt` (actual DER module is `libs/crypto_codec/ecdsa_sig.mbt`).
   - **Fix:** Do NOT mutate the working tree while Round-1 read-only seats run; queue post-R1 regeneration of `proofs-crypto.*`, `ecdsa-native-ct-receipt.json`, and `ecdsa-benchmarks-huginn.json` plus correcting `AUDIT-PACKET.md:22` (`libs/crypto_codec/ecdsa_sig.mbt`) for the Round-1 closure / Round-2 packet.

2. **[CLOSED / PROGRESS] `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` rebuilt (`00:50`)**
   - **Evidence:** Both compiled site bundles now match `libs/silverfire_cat/reflow_svg.mbt` (`00:50`, `0` model-name leaks); only `libs/silverfire_cat/pkg.generated.mbti` (`00:00`) remains stale (`STALE_MBTI_PKGS=1`).
   - **Fix:** Run `moon info` on `libs/silverfire_cat` when the SVG polish pass concludes.

3. **[IMPROVEMENT] `SIM-6` — Automated receipt-freshness check in `libs/warden`**
   - **Evidence:** All `118/118` MARS `code_pin`s were synchronized, yet `3` archived JSON receipts under `openspec/changes/selune-ecdsa/receipts/` remained stale (`21:48-23:53`) relative to `00:04-00:25` source edits without raising an automatic warning.
   - **Fix:** Add a `libs/warden` receipt-freshness check comparing mtimes/source-digests of `openspec/**/receipts/*.json` against pinned `libs/` and `proofs/` sources before launching any external audit packet.

---

## 2026-12-01T07:57:00Z — Tick 14 (Delta Audit)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`); all `4/4` Round-1 domain sub-briefs (`d1..d4`) under `/mnt/ai-scratch/selune-crypto-audit/` explicitly reference `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
- **Delta vs Tick 13:** `DIRTY=159` (`+1`: `docs/ALGEBRAIC-CRYPTO-SKELETON.md`, `57` lines, `0` leaks), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`40%`, `+3%` from active Round-1 scratch test copies); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `156M` (`-50M`); `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active streams moving (`selune-crypto-audit` `0m` running domain-2 checks, `libs/silverfire_cat/reflow_svg.mbt` `0m`, `selune-ecdsa-prep` `0m`, `mbt-cells` `6m`). Zero stalled active cells.

### Updated Findings & Carry-Over

1. **[MEDIUM] `libs/silverfire_cat` SVG/UI polish active (`00:53-00:57`, `0` leaks); bundle & `.mbti` rebuild pending**
   - **Evidence:** `libs/silverfire_cat/{layout_svg_json,presets,reflow_svg,silverfire_cat_test,silverfire_cat_wbtest,audit_r2_wbtest}.mbt` and `site/silverfire-cat/{index.html,silverfire-cat.css,silverfire-cat.js}` updated (`00:53-00:57`, `0` model-name leaks), post-dating `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (`00:50`) and `libs/silverfire_cat/pkg.generated.mbti` (`00:00`).
   - **Fix:** Rebuild `site/silverfire-cat/` compiled bundles/exports and run `moon info` on `libs/silverfire_cat` once polish completes.
   - **Carry-Over [HIGH] (tracked, awaiting post-R1 closure):** `3` pre-hardening receipts in `openspec/changes/selune-ecdsa/receipts/` (`proofs-crypto.*`, `ecdsa-native-ct-receipt.json`, `ecdsa-benchmarks-huginn.json`), `AUDIT-PACKET.md:22` `der.mbt` path note, `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files.

---

## 2026-12-01T08:03:00Z — Tick 15 (Delta Audit — `sf-crypto-mc-audit-01` R1 2-Seat BLOCK + Scope Freeze Warning)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`).
- **Delta vs Tick 14:** `DIRTY=159` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (**`-1`**, 100% fresh repo-wide!).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`40%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` with Seat A & Seat B Round-1 reports landed `01:00-01:01` and Seat C actively finishing domain-3/4, `selune-ecdsa-prep` `0m`, `mbt-cells` `0m`). Zero stalled active cells.

### New, Escalated & Closed Findings

1. **[CRITICAL] `sf-crypto-mc-audit-01` Round 1: 2 of 3 independent seats landed `Disposition: BLOCK` (`1` Critical + `11` High, 2-0 convergence on `formal_bridge` tautological verification)**
   - **Evidence:** Round-1 Seat A (`01:00`, `1` Critical + `9` High) and Seat B (`01:01`, `0` Critical + `2` High) reports under `/mnt/ai-scratch/selune-crypto-audit/` both returned `BLOCK`:
     - **Critical (`CAG-34/36`, 2-0 convergence with `CR-01`):** `libs/formal_bridge/{bundle.mbt:699,719, receipt.mbt:178, runner_native.mbt:275,1024}` passes a receipt's own digest as its expected digest (tautological verification) without independent release-manifest pins.
     - **High cluster (`CAG-02/04/13/14/15/17/19/23-26/28/32/34/36`):** `Fe9Table` `Int` wrap (`libs/crypto_field/fe9.mbt:73,85,106,127,156`), in-memory-only signer journal & post-use retry reservation (`libs/crypto_ecdsa/sign.mbt`), publicly self-mintable `PrehashedSignCap` (`CR-02`), managed secret copies outside guarded arena (`sign.mbt`, `rfc6979.mbt`, `mbcrypto.c`), `ffi/c/src/silverfire_client.c` open/close child-pool race, `libs/silverfire_mt_web/host/mt_pool.mjs` `close()` worker-exit race, `libs/silverfire_mt/cmd/sfmt_bench/main.mbt:446,455` hardcoded `nm`/host receipt constants, `libs/formal_bridge/llvm_ct.mbt` vacuous `assert false` & `L3` over-claim, `spec/silverfire_field_bv_proofs.lean` `7/25` `_native.bv_decide.ax_*` transitive axioms unchecked by bridge, and `libs/mars/` impl-lane comment-only emission + `spec/ProofAudit.lean` unstaged import.
   - **Fix:** Wait for Seat C to finish Round 1, then deduplicate all 3 seats' roots into one bounded Round-1 remediation plan (including regenerating the `3` stale receipts from Tick 13) before Round 2.

2. **[HIGH] Audit-scope freeze hazard: new `libs/crypto_ecdsa` write brief dispatched while Round-1 Seat C is still running**
   - **Evidence:** `/mnt/ai-scratch/selune-crypto-audit/BRIEF-cell06-algebraic-skeleton-vectors.md` (`TO_OK`, `bare_rm=0`) targets creating `libs/crypto_ecdsa/algebraic_skeleton_test.mbt` inside the audited `libs/crypto_ecdsa/` tree while Round-1 Seat C (`selune-crypto-audit/`, domain-3 probe active `0m` ago) has not yet written its final report/scope digest.
   - **Fix:** Hold writes inside `libs/crypto_*`, `libs/silverfire_mt*`, `libs/formal_bridge`, `ffi/`, and `bindings/` until Seat C finishes Round 1 (or note the non-production test addition in the scope-digest ledger) to keep Round-1 before/after digests identical.

3. **[CLOSED] All `pkg.generated.mbti` files fresh repo-wide (`STALE_MBTI_PKGS: 1 → 0`) & `site/silverfire-cat/` bundles rebuilt**
   - **Evidence:** `libs/silverfire_cat/pkg.generated.mbti` (`01:01`) and `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (`00:59`) are now synced with latest `libs/silverfire_cat/reflow_svg.mbt` (`00:58`, `0` leaks).
   - **Remaining Carry-Over [HIGH]:** `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files (`games/selunecraft/tests/live_harness/*.py`), `3` pre-hardening receipts in `openspec/changes/selune-ecdsa/receipts/`.

---

## 2026-12-01T08:07:00Z — Tick 16 (Delta Audit — Scope Freeze Held; Seat C Wrapping R1)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist (new `silverfire-cat-audit` classical diagram audit brief passes `tokenoptimizer` and `bare_rm=0`).
- **Delta vs Tick 15:** `DIRTY=159` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (100% fresh).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`, `-2%` after closed `mbt-cells` reaping); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` with Seat C domain findings `d2`/`d3`/`d4` landed at `01:01-01:07` and final merge approaching, `selune-audit-research` `1m`, `selune-ecdsa-prep` `4m`). Zero stalled active cells.

### Updated Findings & Notes

1. **[CLOSED] Tick 15 audit-scope freeze respected during Seat C Round-1 run**
   - **Evidence:** Zero file writes occurred inside audited `libs/crypto_*`, `libs/silverfire_mt*`, `libs/formal_bridge`, `ffi/`, or `bindings/` between Tick 15 and Tick 16 while Seat C completed domains `d2` (`18 KB`, `01:04`), `d3` (`22 KB`, `01:07`), and `d4` (`32 KB`, `01:01`). Only non-crypto `site/silverfire-cat/{adt-preview.html,exports/ecdsa-adt-universal-*.png}` landed (`01:03`, `0` model-name leaks).
   - **Carry-Over [HIGH] (awaiting Seat C Round-1 merge):** `sf-crypto-mc-audit-01` R1 blockers (`2` seats `BLOCK`, Seat C merging), `3` pre-hardening receipts in `openspec/changes/selune-ecdsa/receipts/`, `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files.

---

## 2026-12-01T08:12:00Z — Tick 17 (Delta Audit — Steady Frozen Snapshot; Seat C Active)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 16:** `DIRTY=159` (`0`; `0` repo writes in last `5m`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (100% fresh).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`39%`, `+1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `162M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** All active audit lanes live with zero stalls: Seat C domain sub-lanes active (`d1` `2m`, `d2` `5m` / `20 KB` report, `d3` `0m` running ASan / `22 KB` report, `d4` `5m` / `38 KB` report), classical-diagram audit active (`0m` rendering visual diffs), `selune-ecdsa-prep` `0m`.

### Status Summary

- **No new or escalated `CRITICAL`/`HIGH` defects.** Repository working tree remained strictly frozen across the 5-minute window while Seat C completes Round-1 `sf-crypto-mc-audit-01` synthesis.
- **Carry-Over [HIGH] (unchanged, queued for post-R1 remediation):** `sf-crypto-mc-audit-01` Round-1 blockers (`2` seats `BLOCK`, Seat C finalizing), `3` pre-hardening receipts in `openspec/changes/selune-ecdsa/receipts/`, `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files.

---

## 2026-12-01T08:17:00Z — Tick 18 (Delta Audit — `R2-02`/`R3-B1` Verified CLOSED; Freeze Held)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 17:** `DIRTY=159` (`0`; `0` repo writes in last `5m`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (100% fresh).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`, `-1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `1m` with Seat C `d3` updated to `26 KB`, `d1` quiet `7m` — watching next tick; `selune-audit-research` `1m` with classical-diagram audit report landed; `selune-ecdsa-prep` `0m`). Zero stalled streams (`>15m`).

### Closures & Updated Findings

1. **[CLOSED] `sf-cat-audit-01` Critical blocker `R2-02`/`R3-B1` and `D-2` independently verified `ACCEPT (CLOSED)`**
   - **Evidence:** Verification report under `/mnt/ai-scratch/selune-audit-research/silverfire-cat-audit/` (`01:16`, line `3`) confirms `R2-02`/`R3-B1` and `D-2` closed cleanly on the shipped artifacts.
   - **Remaining Carry-Over [HIGH]:** `sf-crypto-mc-audit-01` Round-1 blockers (`2` seats `BLOCK`, Seat C finalizing), `3` pre-hardening receipts in `openspec/changes/selune-ecdsa/receipts/`, `site/ecdsa-lab` (`18` model-name leaks), `4` tracked `.py` files.

2. **[MEDIUM] Flagship `ecdsa-adt-universal` diagram math/citation precision defects block PNG regeneration**
   - **Evidence:** Classical-diagram audit (`01:16`, lines `16-23`) flags `libs/silverfire_cat/presets.mbt:1637` citing non-existent `libs/ecdsa/*` paths (actual: `libs/crypto_ecdsa/*`), `site/silverfire-cat/silverfire-cat.js:244` displaying wrong companion MathML, and `presets.mbt:1670,1676,1773` + `reflow_svg.mbt:2616` β/η legend and equalizer affine-locus/premise precision gaps.
   - **Fix:** Correct the `ecdsa-adt-universal` citations, MathML, equalizer premise, and β/η legend in `libs/silverfire_cat/` and `site/silverfire-cat/silverfire-cat.js` before regenerating release PNG exports.

---

## 2026-12-01T08:23:00Z — Tick 19 (Delta Audit — Seat C Draft Escalates `formal_bridge` to 3-0 + New Conway Multicore Consensus Split)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist (2 new `silverfire-cat-audit` classical-diagram briefs pass `tokenoptimizer` and `bare_rm=0`).
- **Delta vs Tick 18:** `DIRTY=159` (`0`; audited crypto/mc/ffi/cardano tree strictly frozen — only `skills/halmos/{SKILL.md,references/*.md}` updated at `01:21-01:22`, `0` model-name leaks), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118`, real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` with Seat C draft grown `2 KB → 21.9 KB` at `01:19` and domain `d1` actively building `0m` ago; `selune-audit-research` `3m`; `selune-ecdsa-prep` `0m`). Zero stalled streams.

### New & Escalated Findings

1. **[CRITICAL — 3-0 UNANIMOUS] `libs/formal_bridge` receipt forgery & tautological verification now 3-0 unanimous across all 3 Round-1 seats**
   - **Evidence:** Seat C's Round-1 synthesis (`01:19`, `21.9 KB`, `d2`/`d3`/`d4` lead-verified; `d1` finalizing) independently confirmed `0/18` rows in `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` hash-match their named production files, `6/9` `target_path`s do not exist, forged-path and zeroed-hash bundles pass `VERIFIED positive=12/12`, SMT lanes are over-stamped `L3`, and `llm-wiki/SIM.md:47` rests on this receipt.
   - **Fix:** Bind `libs/formal_bridge` to real compiled production C/IR artifacts, verify actual `target_path` bytes on disk, cap SMT lanes at `L2`, require mutant negative controls of pinned sources, and add a `correction:` line to `llm-wiki/SIM.md:47`.

2. **[HIGH — NEW] Multicore Conway consensus split (`CAG-29`): multicore rejects valid blocks that serial ledger accepts**
   - **Evidence:** Seat C's Round-1 synthesis (`01:19`, `CR-01`, lead-verified live reproducer on `W=1` and `W=4`) found `libs/cardano_ledger/conway_multicore.mbt:247-283,751-783,1157-1168` evaluates every PlutusV3 CIP-49 `ref_script` on spend and reference inputs in Phase 1, whereas serial `libs/cardano_ledger/utxo.mbt:1077-1135` evaluates only needed scripts; an unneeded failing `ref_script` on a reference input causes multicore to abort a valid block.
   - **Fix:** Restrict Phase 1 hook collection in `libs/cardano_ledger/conway_multicore.mbt` to the exact serial needed-script set and promote the reproducer to a multi-worker (`W=1,4`) parity test.

3. **[MEDIUM] External `.py` fleet-wrapper mention in updated `skills/halmos/SKILL.md:3,114`**
   - **Evidence:** `skills/halmos/SKILL.md:3,114` (`01:21`) notes the external fleet wrapper (`~/workflowskills/skills/halmos/scripts/halmos_lint.py` outside MoonBit repos); `skills/halmos/references/twin-agent-rubric.md` remains `0` `.py` refs and repo has `0` new `.py` files.
   - **Fix:** Optional polish: omit external `.py` paths from in-repo `skills/halmos/SKILL.md` if strict zero-`.py`-mention hygiene is desired.

---

## 2026-12-01T08:27:00Z — Tick 20 (Delta Audit — Seat C `d1` Completed: Zero Arithmetic/Verify Bugs; Freeze Held)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 19:** `DIRTY=159` (`0`; audited crypto/mc/ffi/cardano tree strictly frozen — only `skills/crypto-assurance/{SKILL.md,references/hard-gates-summary.md}` updated at `01:23`, `0` model-name leaks), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118`, real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`, `-1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` — Seat C completed its 4th and final domain report `d1-findings.md`, `22.8 KB`, `01:26`, now merging into final Round-1 report; `selune-ecdsa-prep` `0m`; `selune-audit-research` `8m`). Zero stalled streams.

### Updated Findings & Notes

1. **[CONVERGENCE] Seat C Domain 1 (`crypto core`) complete: zero Critical / zero arithmetic or ECDSA verification defects**
   - **Evidence:** Seat C `d1-findings.md` (`01:26`, line `6,12,15`) reports `0` Critical and `0` field/curve/verify/RFC 6979/DER/SHA-256 arithmetic defects across independent reference checks, `1` High (`D1-F1`, `CAG-15` — 2-0 convergence with Seat B `CR-02` on public `PrehashedSignCap::issue` in `libs/crypto_ecdsa/sign.mbt:65-77,1239-1245`), and `6` Medium (including `D1-F4`, `CAG-23`: inherited `atexit` handler dereferencing `MADV_DONTFORK` pages in forked children at `libs/crypto_ffi/csrc/mbcrypto.c:920-1024`).
   - **Fix:** Once Seat C writes its final merged Round-1 disposition (removing its two draft placeholders), merge all 3 seats' roots into the Round-1 remediation wave and include `getpid()`/`pthread_atfork` guard in `mbcrypto.c`.

---

## 2026-12-01T08:32:00Z — Tick 21 (Delta Audit — 3/3 R1 Seats Finalized; R1 Remediation Wave Launched)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 20:** `DIRTY=159` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`+1`: `libs/silverfire_cat/presets.mbt` edited `01:30`, `0` leaks).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `1m` with Seat C final report + `4` Round-1 fix briefs launched, `selune-ecdsa-prep` `0m`, `libs/silverfire_cat/presets.mbt` `2m`). Zero stalled streams.

### Milestone & Watchpoints

1. **[MILESTONE] `sf-crypto-mc-audit-01` Round 1 complete (`3/3` seats final); R1 remediation wave active**
   - **Evidence:** Seat C finalized (`01:30:30`, `35.9 KB`, `0` placeholders): `BLOCK` (`0` Critical / `8` High / `19` Medium / `25` Low), confirming `3-0` unanimous zero arithmetic/ECDSA verification defects across all 3 independent families while pinning blockers in custody API (`2`), multicore Conway (`1`), C ABI (`1`), and formal-evidence/receipts (`4`). Four remediation briefs (`BRIEF-r1-fix-cell{01,04,06,08}-*.md`) launched (`4/4` pass `tokenoptimizer` and `bare_rm=0`).
   - **Fix:** Track ABI parity (`ffi/c/`, `bindings/{cpp,rust,haskell,ts}`), MARS `code_pin` re-sync, receipt regeneration (`proofs-crypto.*`, `ecdsa-native-ct-receipt.json`, `ecdsa-benchmarks-huginn.json`, `formal-bridge-impl-receipt.json`), and `llm-wiki/SIM.md:47` correction across the R1 remediation ticks before Round 2 freeze.

---

## 2026-12-01T08:37:00Z — Tick 22 (Delta Audit — Full 9-Cell R1 Remediation Fan-Out)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 21:** `DIRTY=159` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=0/118` (`0` stale across all 4 MARS ledgers), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat`, `3` newer non-test `.mbt` files).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `1m` with all `9` disjoint R1 remediation briefs launched, `libs/silverfire_cat/{presets,layout_svg_json,reflow_svg}.mbt` updated `1-5m` ago with `0` leaks, `selune-ecdsa-prep` `0m`). Zero stalled active cells.

### Watchpoints

1. **[IN PROGRESS] Full `9/9` Round-1 remediation wave dispatched (`9/9` `tokenoptimizer` + `bare_rm=0`)**
   - **Evidence:** `BRIEF-r1-fix-cell{01-mt-native,04-ffi,05-lean-quint-receipts,06-crypto,07-mt-web,08-mbcrypto,12-conway,13-formal-bridge,15-mars}.md` all passed brief hygiene (`9/9` `TO_OK`, `bare_rm=0`).
   - **Fix:** Monitor incoming edits across ticks `23+` for ABI parity (`ffi/c/` vs `bindings/{cpp,rust,haskell,ts}`), model-name leaks, `code_pin` re-sync, receipt regeneration, and `pkg.generated.mbti` freshness (including `libs/silverfire_cat` + `site/silverfire-cat/` rebuild after `01:32-01:36` classical-diagram polish).

---

## 2026-12-01T08:42:00Z — Tick 23 (Delta Audit — Active R1 Remediation Edits Verified Clean)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 22:** `DIRTY=159` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=3/118` (`+3` expected mid-remediation: `selune-ecdsa` `2/54`, `multicore` `1/2`), real co-author trailers `0`, `STALE_MBTI_PKGS=3` (`+2` mid-edit: `crypto_field`, `silverfire_mt_web`, `silverfire_cat`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `1m` building `r1-cell01`, `selune-ecdsa-prep` `0m`, live repo writes across `spec/`, `libs/crypto_{field,ffi,execution}/`, `libs/silverfire_{mt,mt_web,cat}/`, `site/silverfire-cat/` `0-3m` ago). Zero stalled active cells.

### Verification Notes

1. **[PROGRESS] Zero new leaks & zero wire/ABI drift across active R1-fix wave edits**
   - **Evidence:** `spec/silverfire_field_bv_proofs.lean` (`01:42`) updated to pure Lean 4.35.0 kernel proof (`0` `sorry`, `0` custom axioms, `0` native `bv_decide` axioms); `libs/silverfire_mt_web/types.mbt` (`01:39`) retains 1:1 SFMT v1 wire constants (`0x53464D54`, v1, 32B header, 72B READY, 4MiB max, 32 workers, 256 chunk); `libs/crypto_field/{fe9,mont}.mbt`, `libs/crypto_ffi/{csrc/mbcrypto.{c,h},mbcrypto_stub.c}`, `libs/silverfire_mt/csrc/sfmt_pool.c`, `libs/crypto_execution/mt_dispatch*.mbt`, and `libs/silverfire_cat/{presets,reflow_svg}.mbt` + `site/silverfire-cat/silverfire-cat.js` all have `0` new model-name leaks (`libs/mars: 2` are pre-existing tracked test comments at `libs/mars/cmd/proof_receipt_cli_wbtest.mbt:328,363`).
   - **Fix:** Re-sync MARS `code_pin`s (`3/118` currently moved mid-wave) and run `moon info` on `crypto_field`, `silverfire_mt_web`, and `silverfire_cat` at wave close.

---

## 2026-12-01T08:47:00Z — Tick 24 (Delta Audit — `30/30` Proof Receipts Regenerated; R1 Wave Surging)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 23:** `DIRTY=163` (`+4`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=18/118` (`+15` expected mid-R1-wave: `selune-cardano-ledger` `10/57`, `selune-ecdsa` `6/54`, `multicore` `2/2`), real co-author trailers `0`, `STALE_MBTI_PKGS=7` (`crypto_field` and `crypto_ffi` regenerated; `7` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`, `+1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `0m` compiling `r1-cell12`, `selune-ecdsa-prep` `5m`, live writes across all active R1-fix cells `0-4m` ago). Zero stalled active cells.

### Closures & Verification Notes

1. **[CLOSED] Stale `proofs-crypto` receipts replaced with fresh `30/30` receipts (incl. `mont_fe9`); Cardano & Lean receipts regenerated**
   - **Evidence:** `openspec/changes/selune-ecdsa/receipts/proofs-crypto.{default,machine-int}.{proof-receipt,policy}.json` (`01:45`, verified `goals=30` including `mont_fe9`), `openspec/changes/selune-cardano-ledger/receipts/{proofs-cardano,cardano-kernels}.{default,machine-int}.{proof-receipt,policy}.json` (`01:46`), and `spec/receipts/lean-build-receipt.json` (`01:44`) freshly landed.
   - **Remaining Tick-13 Stale Receipts:** `ecdsa-native-ct-receipt.json` (`23:25`), `ecdsa-benchmarks-huginn.json` (`23:53`), and `formal-bridge-impl-receipt.json` (Cell 13 actively updating `libs/formal_bridge/{receipt.mbt,lean_bv.mbt,fb_proc_stub.c,fixtures/silverfire_ct_kernels.c}`).

2. **[PROGRESS] Zero ABI drift & zero new leaks across active C/MoonBit/JS/Lean R1 fixes**
   - **Evidence:** Updated `ffi/c/src/silverfire_client.c` (`01:46`) retains exact SFMT v1 wire constants (`0x53464D54`, v1, 32B header, 72B READY); `libs/crypto_field/pkg.generated.mbti` (`01:44`) and `libs/crypto_ffi/pkg.generated.mbti` (`01:46`) regenerated; `0` new model-name leaks across all `01:43-01:46` edits.
   - **Fix:** Re-sync all `18` moved MARS `code_pin`s and regenerate remaining `7` mid-edit `.mbti` files (`cardano_ledger{,/kernels}`, `crypto_ecdsa`, `formal_bridge`, `silverfire_cat`, `silverfire_mt_web`, `proofs/cardano`) before Round 2 freeze.

---

## 2026-12-01T08:52:00Z — Tick 25 (Delta Audit — Full PNG Exports, `silverfire_mt_web` Dist, & R1 Fixes Landing Clean)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 24:** `DIRTY=165` (`+2`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=22/118` (`+4` expected mid-R1-wave from `sign.mbt`: `selune-cardano-ledger` `10/57`, `selune-ecdsa` `10/54`, `multicore` `2/2`), real co-author trailers `0`, `STALE_MBTI_PKGS=8` (`silverfire_cat` and `silverfire_mt_web` regenerated; `mars/{cmd,src}` and `silverfire_mt` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `0m`, `selune-audit-research` `0m` rendering v5 PNGs, `selune-ecdsa-prep` `4m`, live writes across all 9 R1-fix cells `0-3m` ago). Zero stalled streams.

### Closures & Verification Notes

1. **[CLOSED] Classical diagram PNG exports & `silverfire_mt_web` Wasm/JS dist bundles rebuilt; `silverfire_cat` + `silverfire_mt_web` `.mbti` fresh**
   - **Evidence:** `site/silverfire-cat/exports/{*-midnight.png,*-vellum.png,manifest.json}` (`01:51-01:52`), `libs/silverfire_cat/pkg.generated.mbti` (`01:49`), and `libs/silverfire_mt_web/{pkg.generated.mbti,dist/sfmt_kernel.{wasm,mjs}}` (`01:51-01:52`) all regenerated with `0` model-name leaks.
   - **ABI & Hygiene:** Updated `bindings/cpp/silverfire.hpp` (`01:51`) preserves 1:1 `SF_*` ABI bindings (`SF_OK..-10`, `SF_VERIFY_*`, `SF_PROFILE_*`, `SF_ABI_VERSION`); `libs/silverfire_mt/cmd/sfmt_bench/bench_audit_stub.c`, `libs/formal_bridge/bundle.mbt`, `libs/mars/*`, and `libs/crypto_ecdsa/sign.mbt` all landed with `0` new model-name leaks.
   - **Fix:** Complete remaining `8` `.mbti` regenerations (`cardano_ledger{,/kernels}`, `proofs/cardano`, `crypto_ecdsa`, `formal_bridge`, `mars/{cmd,src}`, `silverfire_mt`), re-sync all `22` moved MARS `code_pin`s, and regenerate remaining stale receipts (`ecdsa-native-ct-receipt.json`, `ecdsa-benchmarks-huginn.json`, `formal-bridge-impl-receipt.json`) before Round 2 freeze.

---

## 2026-12-01T08:57:00Z — Tick 26 (Delta Audit — Cell 04 FFI Closed; Algebraic Vectors Landed; `SF_MAX_BATCH_ITEMS` Parity Check)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist (classical-diagram Round-2 re-audit brief passes `tokenoptimizer` and `bare_rm=0`).
- **Delta vs Tick 25:** `DIRTY=165` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_PINS=22/118` (`0` delta: `selune-cardano-ledger` `10/57`, `selune-ecdsa` `10/54`, `multicore` `2/2`), real co-author trailers `0`, `STALE_MBTI_PKGS=6` (`-2`: `libs/mars/*` regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`39%`, `+1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` with `cell04-r1-ffi-REPORT.md` landed, `mbt-cells` `0m` running `r1-cell06`, `selune-audit-research` `0m` running classical-diagram Round-2 browser audit, `selune-ecdsa-prep` `4m`). Zero stalled streams.

### Closures & Updated Findings

1. **[CLOSED] Cell 04 FFI remediation landed (`cell04-r1-ffi-REPORT.md`), `algebraic_skeleton_test.mbt` landed cleanly, & `libs/mars/*` `.mbti` regenerated**
   - **Evidence:** `libs/crypto_ecdsa/algebraic_skeleton_test.mbt` (`01:56`, `0` model-name leaks) landed cleanly after Round 1 closed; `libs/mars/*/pkg.generated.mbti` (`01:55`) and `libs/silverfire_mt_web/pkg.generated.mbti` (`01:57`) regenerated; `ffi/c/include/silverfire.h:87` (`SF_MAX_BATCH_ITEMS=65536U`), `ffi/c/src/silverfire_client.c:1665,1681`, `bindings/rust/silverfire-sys/src/lib.rs:60`, `bindings/rust/silverfire/src/lib.rs:480,597`, and `bindings/haskell/src/Silverfire/Cardano/Cip49.hs:172` (`sfMaxBatchItems=65536`) all match 1:1 (C++ inherits via `silverfire.h`).

2. **[MEDIUM] `bindings/ts/` does not yet export new `SF_MAX_BATCH_ITEMS = 65536` ABI constant**
   - **Evidence:** `rg 'SF_MAX_BATCH_ITEMS' bindings/ts/` returns `0` hits while C, C++, Rust, and Haskell all expose `65536`.
   - **Fix:** Export `SF_MAX_BATCH_ITEMS = 65536` in `bindings/ts/{index.mjs,index.d.ts}` (and enforce the ceiling in batch verification) to keep all 5 language bindings 100% constant-aligned.

---

## 2026-12-01T09:03:00Z — Tick 27 (Delta Audit — `formal-bridge` Receipt Verified Live; NEW HIGH `8/12` Stale MARS Evidence File Pins)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 26:** `DIRTY=166` (`+1`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0` delta), **`STALE_EVIDENCE_PINS=8/12` (NEW check)**, real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`-5`: `cardano_ledger{,/kernels}`, `proofs/cardano`, `crypto_ecdsa`, `formal_bridge`, `silverfire_mt` regenerated).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `13G/32G` (`40%`, `+1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `157M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `0m` compiling `r1-cell06`, `selune-audit-research` `2m`, `selune-crypto-audit` `4m`, `selune-ecdsa-prep` `4m`). Zero stalled streams.

### New, Closed & Updated Findings

1. **[HIGH — NEW] `8/12` MARS `evidence file ... sha256` digests stale across `3` ledgers (must re-sync alongside `22/118` `code_pin`s before Round-2 freeze)**
   - **Evidence:** Expanded MARS verification found `8/12` stale `file "..." sha256 "..."` evidence pins:
     - `openspec/changes/selune-ecdsa/obligations.mars:953,1101,1110` (`3/3` stale: `ecdsa_custody.qnt`, `silverfire_field_bv_proofs.lean`, `formal-bridge-impl-receipt.json`);
     - `openspec/changes/selune-v030/obligations.mars:2050,2059` (`2/5` stale: `formal-bridge-impl-receipt.json`);
     - `openspec/changes/selune-v030/verification/multicore/obligations.mars:307,419,428` (`3/3` stale: `silverfire_multicore.qnt`, `formal-bridge-impl-receipt.json`).
   - **Fix:** Re-sync all `8` `evidence file sha256` digests AND all `22` `code_pin` digests across all 4 `.mars` ledgers (plus regenerate `libs/mars/cmd/pkg.generated.mbti`) and run `mars1 check --fresh` before launching Round 2.

2. **[CLOSED] Regenerated `formal-bridge-impl-receipt.json` verified 100% live-file SHA-256 matching & `STALE_MBTI_PKGS` dropped `6 → 1`**
   - **Evidence:** `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`01:59`) now matches `100%` of its referenced `libs/formal_bridge/fixtures/` paths and live SHA-256 digests on disk (`0` missing files, `0` mismatches). `STALE_MBTI_PKGS` dropped to `1` (`libs/mars/cmd/pkg.generated.mbti` only).

3. **[MEDIUM] Classical-diagram Round-2 sign-off returned `BLOCK` on UI reading-rail bug & 2 mathematical labels**
   - **Evidence:** Round-2 sign-off report under `/mnt/ai-scratch/selune-audit-research/silverfire-cat-audit/` (`02:00`) passes build/responsive/base PNG checks and flagship affine locus/citations, but blocks mathematical sign-off on `site/silverfire-cat/silverfire-cat.js:526` (reading rail drops all `38` outline entries due to nested-vs-root JSON path mismatch), `presets.mbt:521,536` (`Low-S` L2 domain/context), and `presets.mbt:881,908` (`Assurance` A2 wording).
   - **Fix:** Patch `site/silverfire-cat/silverfire-cat.js:526` and `libs/silverfire_cat/presets.mbt:521,536,881,908` and re-export before sign-off.

---

## 2026-12-01T09:07:00Z — Tick 28 (Delta Audit — Post-R1 `dudect` Launched; Cell 15 MARS Sync & Diagram Fixes Active)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist (`BRIEF-r1-post-cell08-dudect.md` passes `tokenoptimizer` and `bare_rm=0`).
- **Delta vs Tick 27:** `DIRTY=166` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0` delta), `STALE_EVIDENCE_PINS=8/13` (`+1` new fresh `ev` pin in `selune-ecdsa`), real co-author trailers `0`, `STALE_MBTI_PKGS=2` (`+1`: `libs/silverfire_cat` mid-edit alongside `libs/mars/cmd`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`, `-3%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` launching `BRIEF-r1-post-cell08-dudect.md`, `mbt-cells` `0m` compiling `r1-cell15`, `libs/silverfire_cat/*` + `site/silverfire-cat/{silverfire-cat.js,gallery.html}` `0-4m` ago, `selune-ecdsa-prep` `4m`). Zero stalled streams.

### Progress & Watchpoints

1. **[IN PROGRESS] Post-R1 `dudect` regeneration, Cell 15 MARS sync, and classical-diagram Round-2 closure edits moving cleanly**
   - **Evidence:** `openspec/changes/{selune-cardano-ledger,selune-ecdsa,selune-v030}/obligations.mars` (`02:02-02:04`) and `libs/mars/cmd/backends.mbt` (`02:06`) actively updating (`0` model-name leaks); `site/silverfire-cat/{silverfire-cat.js,gallery.html}` and `libs/silverfire_cat/{commutative,errors_evidence,presets,reflow_svg,audit_r2_wbtest}.mbt` (`02:03-02:07`, `0` leaks) addressing Round-2 diagram sign-off blockers.
   - **Fix:** Confirm all `22` `code_pin`s + `8` `evidence file sha256` pins reach `0` stale, rebuild `site/silverfire-cat/` compiled bundles/exports + `pkg.generated.mbti` (`libs/silverfire_cat`, `libs/mars/cmd`), and verify post-R1 `dudect` / `huginn` receipts land before Round-2 freeze.

---

## 2026-12-01T09:12:00Z — Tick 29 (Delta Audit — `huginn` Post-R1 Bench Launched; Diagram Bundle Rebuilt; `STALE_MBTI` Down to 1)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist (all `3` new post-R1/diagram-R3 briefs pass `tokenoptimizer` and `bare_rm=0`).
- **Delta vs Tick 28:** `DIRTY=167` (`+1`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0` delta), `STALE_EVIDENCE_PINS=8/13` (`0` delta), real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`-1`: `libs/silverfire_cat` regenerated; only `libs/mars/cmd` mid-edit).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`, `+1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-ecdsa-prep` `0m`, `selune-audit-research` `0m` launching classical-diagram R3 verification, `mbt-cells` `0m` testing `r1-cell15`, `selune-crypto-audit` `4m` launching `BRIEF-r1-post-cell09-huginn-disasm-mt.md`). Zero stalled streams.

### Progress & Watchpoints

1. **[CLOSED / IN PROGRESS] `site/silverfire-cat/` bundles & PNGs rebuilt (`02:10`), `libs/silverfire_cat` `.mbti` fresh, & post-R1 `huginn` disasm/MT bench dispatched**
   - **Evidence:** `libs/silverfire_cat/pkg.generated.mbti` (`02:09`) and full `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json,adt-preview.html,exports/*}` (`02:10`) regenerated cleanly (`0` leaks); `BRIEF-r1-post-cell09-huginn-disasm-mt.md` (`TO_OK`, `bare_rm=0`) launched alongside `BRIEF-r1-post-cell08-dudect.md` to replace the remaining pre-hardening CT & x86_64 receipts; `libs/mars/lean/MarsAudit.lean` updated (`02:10`).
   - **Fix:** Verify `huginn` cleanup after Cell 09 finishes, regenerate `libs/mars/cmd/pkg.generated.mbti`, and confirm all `22` `code_pin`s + `8` `evidence file sha256` pins reach `0` stale prior to Round-2 freeze.

---

## 2026-12-01T09:18:00Z — Tick 30 (Delta Audit — All Tick-13 Stale Receipts Closed; NEW HIGH `errors_evidence.mbt:1077` Pin Drift)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 29:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), real co-author trailers `0`, **`STALE_MBTI_PKGS=0` (`-1`, 100% fresh repo-wide!)**.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`38%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` spotless (`/` `50%`, `/tmp` `33%`, zero temp artifacts after bench run).
- **Liveness:** Active (`mbt-cells` `0m` running `r2-cell08-ct`, `selune-audit-research` `0m`, `selune-ecdsa-prep` `4m`, `selune-crypto-audit` `9m`). Zero stalled streams.

### New, Closed & Updated Findings

1. **[HIGH — NEW] `libs/silverfire_cat/errors_evidence.mbt:1077` `TrustedArtifactRegistry` NativeCT receipt SHA-256 now stale + classical-diagram R3 `BLOCK`**
   - **Evidence:** Direct hash check confirms `5/6` registry pins in `libs/silverfire_cat/errors_evidence.mbt` match disk, while line `1077` (`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`) is stale after the `02:17` receipt regeneration (`actual=206974bad70ddc16...`). Classical-diagram Round-3 sign-off (`02:17`, line `3`) passed Flagship (`38/38` reading rail) and Low-S (`L1/L2`) but returned `BLOCK` on this stale NativeCT pin plus the Ratify reading-rail overstatement.
   - **Fix:** Once `r2-cell08-ct` finishes, update the `ecdsa-native-ct-receipt.json` SHA-256 at `libs/silverfire_cat/errors_evidence.mbt:1077` (plus trim the Ratify reading-rail claim), rebuild `site/silverfire-cat/`, and sync all `22/118` MARS `code_pin`s + `8/13` MARS `evidence file sha256` pins before Round-2 freeze.

2. **[CLOSED] All Tick-13 stale pre-hardening receipts regenerated & `STALE_MBTI_PKGS` reached `0` repo-wide**
   - **Evidence:** `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json` (`02:17`) now proves `PASS_ZERO_DIV_IDIV_ALL_CRYPTO_SYMBOLS` (`0` `div`/`idiv` across `181/181` inspected x86_64 crypto symbols, `0` in `sign_prehashed`); `ecdsa-native-ct-receipt.json` (`02:17`) and `silverfire-mt-huginn-scaling.json` (`02:17`, zero temp files left on `huginn`) both regenerated; `libs/mars/*/pkg.generated.mbti` (`02:12`) regenerated (`STALE_MBTI_PKGS=0`).

---

## 2026-12-01T09:22:00Z — Tick 31 (Delta Audit — Post-R1 Idle CT Landed; Saturated `dudect` Running)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 30:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=1` (`0`), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (100% fresh).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`, `-1%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `0m` running `r2-cell08-mcw/sat_stats.json`, `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` updated `02:21`, `selune-ecdsa-prep` `0m`). Zero stalled streams.

### Status Summary

- **No new or escalated `CRITICAL`/`HIGH` issues.** Post-R1 idle `ecdsa-native-ct-receipt.json` updated (`02:21`) while saturated 16-worker `dudect` (`r2-cell08-mcw`) finishes.
- **Pre-Round-2 Freeze Queue (carry-over):** Once `r2-cell08-mcw` lands `ecdsa-native-ct-saturated-receipt.json`, run one final pin sync covering `22/118` MARS `code_pin`s, `8/13` MARS `evidence file sha256` pins, and `libs/silverfire_cat/errors_evidence.mbt:1077` (+ Ratify reading-rail trim + `site/silverfire-cat/` rebuild + `site/ecdsa-lab` `18`-hit scrub).

---

## 2026-12-01T09:27:00Z — Tick 32 (Delta Audit — Both Post-R1 CT Receipts Updated; `r2-cell08-ct` Wrapping)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`). No new crypto/protocol audit packet omitting the checklist.
- **Delta vs Tick 31:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=1` (`0`), real co-author trailers `0`, `STALE_MBTI_PKGS=0` (100% fresh).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `1m` running `r2-cell08-ct/dit_diag_3.json`, `selune-ecdsa-prep` `3m`, both `ecdsa-native-ct-receipt.json` and `ecdsa-native-ct-saturated-receipt.json` refreshed at `02:23`). Zero stalled streams.

### Status Summary

- **No new or escalated `CRITICAL`/`HIGH` issues.** Post-R1 idle and saturated CT receipts both updated (`02:23`) while `r2-cell08-ct` finishes DIT diagnostics (`1m` ago).
- **Pre-Round-2 Freeze Queue (carry-over):** Once `r2-cell08-ct` closes, re-sync `22/118` MARS `code_pin`s, `8/13` MARS `evidence file sha256` pins, `libs/silverfire_cat/errors_evidence.mbt:1077` (+ Ratify reading-rail trim + `site/silverfire-cat/` rebuild), and `site/ecdsa-lab` (`18` leaks).

---

## 2026-12-01T09:33:00Z — Tick 33 (Delta Audit — HIGH Pre-R2 Intercept: CAG Checklist Ref Omitted + Pre-Commit Pin Gate)

- **Permanent Invariant (`CAG-01..CAG-36`):** **FILE PASS / BRIEF REF FAIL (`HIGH`)** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq`, and contains exact `36/36` gates (`CAG-01..CAG-36`), **but both newly drafted Round-2 crypto/protocol audit briefs omit `docs/crypto-assurance/crypto-hard-gate-checklist.json`**.
- **Delta vs Tick 32:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=1` (`0`), real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-crypto-audit` `0m` drafting Round-2 briefs, `mbt-cells` `0m` running `r2-cell08-mcw/sat_stats.json`, `ecdsa-native-ct-{,saturated-}receipt.json` updated `02:31`, `selune-ecdsa-prep` `0m`). Zero stalled streams.

### New & Escalated Findings

1. **[HIGH — PERMANENT INVARIANT] Both Round-2 crypto/protocol audit briefs omit `docs/crypto-assurance/crypto-hard-gate-checklist.json`**
   - **Evidence:** Newly created `/mnt/ai-scratch/selune-crypto-audit/BRIEF-crypto-mc-audit-r2.md` (`02:31:37`, `TO_OK`, `bare_rm=0`) and its sibling Round-2 seat brief (`02:31:38`, `TO_OK`, `bare_rm=0`) cite `CAG-01..CAG-36` and `AUDIT-PACKET-R2.md` (not yet written) but neither references `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
   - **Fix:** Add explicit `docs/crypto-assurance/crypto-hard-gate-checklist.json` references to both Round-2 seat briefs and `/mnt/ai-scratch/selune-crypto-audit/AUDIT-PACKET-R2.md` before dispatching Round 2.

2. **[HIGH — PRE-COMMIT GATE] Do NOT cut the immutable Round-2 git commit yet: `4` active pre-freeze blockers remain on disk**
   - **Evidence:** (a) `mbt-cells/r2-cell08-mcw/sat_stats.json` is still actively writing (`0m` ago; CT receipts updated `02:31`); (b) `22/118` MARS `code_pin`s (`selune-cardano-ledger` `10/57`, `selune-ecdsa` `10/54`, `verification/multicore` `2/2`) and `8/13` MARS `evidence file sha256` pins (`selune-ecdsa` `3/4`, `selune-v030` `2/5`, `verification/multicore` `3/3`) are still stale (Round-2 briefs require `0` stale); (c) `libs/silverfire_cat/errors_evidence.mbt:1077` NativeCT pin is stale (`SILVERFIRE_CAT_REGISTRY_STALE=1`); (d) `site/ecdsa-lab` retains `18` uncommitted model-name leaks (`site/ecdsa-lab/{data/lab-data.json,ecdsa-lab.js:1414}`).
   - **Fix:** Wait for `r2-cell08-mcw` to finish, sync all `22` `code_pin`s + `8` `evidence file sha256` pins + `errors_evidence.mbt:1077`, scrub `site/ecdsa-lab` (`18` hits), and verify `mars1 check --fresh` before cutting the immutable Round-2 commit and `AUDIT-PACKET-R2.md`.

---

## 2026-12-01T09:37:00Z — Tick 34 (Delta Audit — Zero Uncommitted Model-Name Leaks; CAG & Registry Pins Closed)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and BOTH Round-2 crypto audit briefs now pass `TO_OK`, `bare_rm=0`, `CAG_OK` (`AUDIT-PACKET-R2.md` pending final commit).
- **Delta vs Tick 33:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), **`SILVERFIRE_CAT_REGISTRY_STALE=0` (`-1`, `6/6` live match)**, **`ACTIVE_LEAKS_ECDSA_LAB=0` (`-18` — zero uncommitted model-name leaks repo-wide!)**, real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/silverfire_cat` mid-Cell-14).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`mbt-cells` `0m` running `r3-cell14`, `site/silverfire-cat/silverfire_cat_mbt.mjs` rebuilt `02:37`, `selune-crypto-audit` `3m`, `selune-ecdsa-prep` `5m`). Zero stalled streams.

### Major Closures & Final Pre-Commit Checklist

1. **[CLOSED] Tick 33 CAG brief-ref gap, `site/ecdsa-lab` (`18 → 0`), `errors_evidence.mbt:1077` (`1 → 0`), and final CT/scaling receipts**
   - **Evidence:** Both Round-2 crypto audit briefs now reference `docs/crypto-assurance/crypto-hard-gate-checklist.json` (`CAG_OK`); `site/ecdsa-lab/{data/lab-data.json,ecdsa-lab.js}` (`02:35`) reached `0` model-name hits (bringing **all uncommitted v0.3.0 deliverables repo-wide to `0` model-name leaks**); `libs/silverfire_cat/errors_evidence.mbt` (`02:36`) matches `6/6` live artifact SHA-256s; `ecdsa-native-ct-{,saturated-}receipt.json` (`02:33`) and `silverfire-mt-muninn-scaling.json` (`02:36`) finalized.
   - **Final Pre-R2-Commit Items Remaining:** Run `moon info` on `libs/silverfire_cat` (`STALE_MBTI_PKGS=1`), sync all `22/118` MARS `code_pin`s + `8/13` MARS `evidence file sha256` pins to `0` stale, and confirm `AUDIT-PACKET-R2.md` references `docs/crypto-assurance/crypto-hard-gate-checklist.json`.

---

## 2026-12-01T09:42:00Z — Tick 35 (Delta Audit — Classical Diagrams `ACCEPT`; `STALE_MBTI=0`; Awaiting Final MARS Pin Sync)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK`.
- **Delta vs Tick 34:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6` live match), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, **`STALE_MBTI_PKGS=0` (`-1`, 100% fresh repo-wide!)**.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-audit-research` `1m` final sign-off `ACCEPT`, `selune-ecdsa-prep` `4m`, `mbt-cells` `5m`, `selune-crypto-audit` `8m`). Zero stalled streams.

### Closure & Sole Remaining Pre-Commit Gate

1. **[CLOSED] Classical diagrams final sign-off `ACCEPT` & `libs/silverfire_cat` `.mbti` + exports 100% synced**
   - **Evidence:** Final sign-off under `/mnt/ai-scratch/selune-audit-research/silverfire-cat-audit/` (`02:41`) returned **`ACCEPT`** across all `3` scoped closures (`6/6` live artifact SHA-256 matches, matching shipped ESM & atlas digests, `0` repo edits); `libs/silverfire_cat/pkg.generated.mbti` (`02:38`) regenerated (`STALE_MBTI_PKGS=0`).
   - **Sole Remaining Pre-R2-Commit Gate:** Re-sync `22/118` MARS `code_pin`s + `8/13` MARS `evidence file sha256` pins across `openspec/changes/{selune-cardano-ledger,selune-ecdsa,selune-v030,selune-v030/verification/multicore}/obligations.mars` to `0` stale before cutting the immutable Round-2 commit and `AUDIT-PACKET-R2.md`.

---

## 2026-12-01T09:47:00Z — Tick 36 (Delta Audit — Steady Pre-Commit Snapshot; Awaiting Final MARS Pin Sync)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK`.
- **Delta vs Tick 35:** `DIRTY=167` (`0`; `0` repo writes in last `5m`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-ecdsa-prep` `0m`, `selune-audit-research` `6m`, `mbt-cells` `10m`, `selune-crypto-audit` `13m`). Zero stalled streams.

### Status Summary

- **No new or escalated `CRITICAL`/`HIGH` issues.** All pre-commit hygiene gates (`0` uncommitted model leaks, `0` stale `.mbti`, `6/6` `errors_evidence.mbt` pins, `CAG-01..CAG-36` valid + referenced in R2 briefs) remain green.
- **Sole Remaining Pre-R2-Commit Gate:** Re-sync `22/118` MARS `code_pin`s + `8/13` MARS `evidence file sha256` pins before cutting the immutable Round-2 commit and `AUDIT-PACKET-R2.md`.

---

## 2026-12-01T09:52:00Z — Tick 37 (Delta Audit — `muninn` `sfmt_bench` Actively Running `W=8`; Zero Stalls)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK`.
- **Delta vs Tick 36:** `DIRTY=167` (`0`; `0` repo writes in last `5m`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=22/118` (`0`), `STALE_EVIDENCE_PINS=8/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Confirmed active via `ps` (`0` stalls): `sfmt_bench.exe --runs 10` (`pid=3876517`, elapsed `15:44`) is actively executing `W=8` (`8` `selune_mcw.exe` workers at `99-100%` CPU, `W=16` next) to produce the final post-R1 `silverfire-mt-muninn-scaling.json` receipt.

### Status Summary

- **No new or escalated `CRITICAL`/`HIGH` issues.** All hygiene gates (`0` uncommitted model leaks, `0` stale `.mbti`, `6/6` `errors_evidence.mbt` pins, `CAG-01..CAG-36` valid + referenced in R2 briefs) remain green while `sfmt_bench --runs 10` finishes on `muninn` prior to final MARS pin sync (`22/118` + `8/13`) and the immutable Round-2 commit.

---

## 2026-12-01T09:57:00Z — Tick 38 (Delta Audit — `muninn` Scaling Done; 2/4 MARS Ledgers Now 0-Stale)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK`.
- **Delta vs Tick 37:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), **`STALE_CODE_PINS=12/118` (`-10`)**, **`STALE_EVIDENCE_PINS=6/13` (`-2`)**, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`sfmt_bench --runs 10` finished cleanly and wrote `openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json` at `02:55`, `0` stray workers; MARS sync active at `02:55`; `libs/silverfire_mt/cmd/selune_mcw/moon.pkg` updated `02:57`).

### Closures & Final Remaining Sync

1. **[CLOSED] `muninn` scaling receipt finalized & `selune-cardano-ledger` + `selune-v030` MARS ledgers reached `0` stale**
   - **Evidence:** `openspec/changes/selune-cardano-ledger/obligations.mars` (`57/57` code, `1/1` ev) and `openspec/changes/selune-v030/obligations.mars` (`5/5` code, `5/5` ev) now report `stale=0`, `mf=0`, `sym=0` (`02:55`).
   - **Final Pre-R2-Commit Items:** Sync remaining `12` `code_pin`s + `6` `evidence file sha256` pins across `openspec/changes/selune-ecdsa/obligations.mars` (`10` code, `3` ev) and `openspec/changes/selune-v030/verification/multicore/obligations.mars` (`2` code, `3` ev), then cut immutable R2 `HEAD` and `AUDIT-PACKET-R2.md` (with `docs/crypto-assurance/crypto-hard-gate-checklist.json` reference).

---

## 2026-12-01T10:02:00Z — Tick 39 (Delta Audit — ALL 118/118 `code_pin`s & 13/13 Evidence Pins 100% CLEAN!)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK`.
- **Delta vs Tick 38:** `DIRTY=167` (`0`), `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), **`STALE_CODE_PINS=0/118` (`-12`)**, **`STALE_EVIDENCE_PINS=0/13` (`-6`)**, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/mars/cmd/backends.mbt` edited `03:01`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `meta_pct=65%`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (unchanged, over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`selune-ecdsa-prep` `0m`, `libs/mars/cmd/backends.mbt` `1m`, `mbt-cells` `4m`). Zero stalled streams.

### Major Closure

1. **[CLOSED] All `4/4` MARS ledgers 100% synchronized (`118/118` `code_pin`s + `13/13` `evidence file sha256` pins + `6/6` `errors_evidence.mbt` pins = `0` stale)**
   - **Evidence:** `openspec/changes/selune-cardano-ledger/obligations.mars` (`57` code, `1` ev), `openspec/changes/selune-ecdsa/obligations.mars` (`54` code, `4` ev), `openspec/changes/selune-v030/obligations.mars` (`5` code, `5` ev), and `openspec/changes/selune-v030/verification/multicore/obligations.mars` (`2` code, `3` ev) all verify `stale=0`, `mf=0`, `sym=0`.
   - **Final Pre-Commit Polish:** Run `moon info` on `libs/mars/cmd` after `03:01` `backends.mbt` edit, then cut the immutable Round-2 commit and `AUDIT-PACKET-R2.md` (with literal `docs/crypto-assurance/crypto-hard-gate-checklist.json` reference).

---

## 2026-12-01T10:07:12Z — Tick 40 (Delta Audit — Quiet; Post-Scaling Re-Sync Clean, Awaiting Immutable R2 Commit & Packet)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK` (`AUDIT-PACKET-R2.md` still pending cut).
- **Delta vs Tick 39:** `DIRTY=167` (`0`, `HEAD=d7f5d8f`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11` (`0`), `STALE_CODE_PINS=0/118` (`0`), `STALE_EVIDENCE_PINS=0/13` (`0`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `UNCOMMITTED_MODEL_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=1` (`libs/mars/cmd/pkg.generated.mbti` behind `03:01` `backends.mbt`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active (`openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json` refreshed `03:04` and immediately re-pinned in `openspec/changes/selune-ecdsa/obligations.mars` at `03:05`; `selune-ecdsa-prep` `4m`; closed R2 build dirs under `mbt-cells` reaped cleanly).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Carry-over pre-commit polish remains: run `moon info` on `libs/mars/cmd`, cut immutable R2 `HEAD` (verifying `Charles Hoskinson <charles.hoskinson@gmail.com>` identity and zero co-author trailers), and publish `AUDIT-PACKET-R2.md` citing `docs/crypto-assurance/crypto-hard-gate-checklist.json`.

---

## 2026-12-01T10:12:21Z — Tick 41 (Delta Audit — Active `mars1` Lean 4.35 Audit Run; All 118 `code_pin`s & 50 Import/Evidence Pins Clean)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK` (`AUDIT-PACKET-R2.md` still pending cut).
- **Delta vs Tick 40:** `DIRTY=167` (`0`, `HEAD=d7f5d8f`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=11+` (`0` new non-ignored), `STALE_CODE_PINS=0/118` (`0`), **`STALE_IMPORT_AND_EVIDENCE_PINS=0/50`** (expanded check now covers both `lean-import ... from` and `file ... sha256` across all 4 ledgers: `11` cardano, `16` ecdsa, `14` v030, `9` multicore), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `2` active-wave stale interfaces (`libs/mars/src/checker/pkg.generated.mbti` behind `03:11` `+163/-5` edit to `libs/mars/src/checker/checker.mbt`; `libs/mars/cmd/pkg.generated.mbti` behind `03:01` `backends.mbt`), plus `2` pre-existing `2026-11-29` `libs/mcp/cmd/{server,test_stateless}/pkg.generated.mbti`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active — live `lean -DwarningAsError=true --run libs/mars/lean/MarsAudit.lean` verification (`pid 3926277`, `110%` CPU) executing against `CardanoConwayProofs` + `ProofAudit` following `03:07`/`03:09` ledger refreshes and `03:11` `libs/mars/src/checker/checker.mbt` hardening; `selune-ecdsa-prep` deliverables log updated `0m` ago.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-commit polish item: run `moon info` on `libs/mars` (`src/checker` + `cmd`) once `mars1` verification finishes, prior to cutting the immutable Round-2 commit and `AUDIT-PACKET-R2.md`.
---

## 2026-12-01T10:16:49Z — Tick 42 (Delta Audit — Round-2 Freeze Window Engaged; `mars1` Lean Run Complete, Pre-Commit Green)

- **Freeze Routing:** **ACTIVE** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r2-ticks.md` (`docs/warden/WARDEN-LOG.md` untouched to preserve clean `git status --porcelain`).
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and both Round-2 crypto audit briefs pass `TO_OK`, `bare_rm=0`, `CAG_OK` (`AUDIT-PACKET-R2.md` pending immutable R2 commit).
- **Delta vs Tick 41:** `HEAD=d7f5d8f`, `DIRTY=167`, `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `2` active-wave (`libs/mars/src/checker/pkg.generated.mbti`, `libs/mars/cmd/pkg.generated.mbti`) + `2` pre-existing `2026-11-29` (`libs/mcp/cmd/{server,test_stateless}/pkg.generated.mbti`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness & Hygiene Notes:** Live `MarsAudit.lean` run exited cleanly (`0` runaway workers); `selune-ecdsa-prep` deliverables log updated `0m` ago. Minor housekeeping (`IMPROVEMENT`): idle local static server `pid 3618632` (`127.0.0.1:4173` serving `site/silverfire-cat/`, `2h42m` uptime) can be stopped at session wrap-up.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T10:21:54Z — Tick 43 (Freeze-Mode Delta Audit — Immutable R2 Commit `912a0b3` Clean & All 3/3 Round-2 Audit Seats Live)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r2-ticks.md`; `docs/warden/WARDEN-LOG.md` untouched (`0` repo writes in last 5m).
- **Immutable Round-2 Commit Verification:** **PASS** — `HEAD=912a0b3f59e7ed62a696607441fab615388633ad`, `DIRTY=0`, `WORKTREES=1`, author & committer both `Charles Hoskinson <charles.hoskinson@gmail.com>`, commit message hygiene `CLEAN` (`0` disallowed tokens, `0` co-author trailers).
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R2.md` (`03:18`, `15164B`) passes `CAG_OK`, `bare_rm=0`, and `PACKET_HEAD_MATCH=2` against `912a0b3f59e7ed62a696607441fab615388633ad`. Both Round-2 briefs remain `CAG_OK`, `TO_OK`, `bare_rm=0`.
- **Formal & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`. `STALE_MBTI_PKGS=4` unchanged (`2` `libs/mars/{src/checker,cmd}` + `2` pre-existing `libs/mcp/cmd`; note `HEAD=912a0b3` was cut with these 2 `libs/mars` `.mbti` files pending post-R2 `moon info`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`40%`, +1G from active read-only R2 `bwrap` test builds, healthy headroom); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Round-2 Seat Liveness:** **3/3 ACTIVE (`~3.5m` elapsed, strictly read-only, blinded):**
  - Seat A (herdr pane `w1:p1F`): actively executing 4-target (`native`/`wasm`/`wasm-gc`/`js`) test matrix across 9 packages in read-only `bwrap` (`node` test worker at `169%` CPU).
  - Seat B (headless capped `MemoryMax=10G` scope with `agent-env.sh`): active (`3m22s` elapsed, scratch dir active `03:20`).
  - Seat C (herdr pane `w1:p1T`): active (`3m20s` elapsed).
- **Secondary Brief Spot-Check:** New `v0.3.0` product-page/release-notes brief in `selune-ecdsa-prep` passes `TO_OK`, `bare_rm=0`, and enforces zero `.py`, zero external CDNs, and zero AI attribution (ready to run after freeze lift).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T10:26:56Z — Tick 44 (Freeze-Mode Delta Audit — All 3/3 Round-2 Seats Actively Executing Live Compilers & Lean; `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r2-ticks.md`; `HEAD=912a0b3`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R2.md` + both Round-2 briefs remain `CAG_OK`, `bare_rm=0`.
- **Formal & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=4` (unchanged).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); **`/mnt/ai-scratch` `16G/32G` (`50%`, `+3G` vs Tick 43 from 3 parallel R2 scratch trees — healthy below `80%`, monitor & reap post-R2 per `SIM-3`)**; `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Round-2 Seat Liveness:** **3/3 ACTIVE (`~8m` elapsed, zero verdicts written yet, zero stalls):**
  - Seat A (`w1:p1F`): executing live `formal_bridge` native whitebox tests + `lean silverfire_adc_u64.lean` (`161%` CPU) in read-only `bwrap` sandbox.
  - Seat B (headless `MemoryMax=10G`): executing `libs/mars` whitebox tests + `lean -DwarningAsError=true MarsAudit.lean` (`103%` CPU) in isolated scratch tree.
  - Seat C (`w1:p1T`): executing `selune_cardano_conway.whitebox_test.exe` (`99.9%` CPU) in `/mnt/ai-scratch/sf-audit-r2`.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Watch `/mnt/ai-scratch` growth (`50%`) on next tick; plan immediate reaping of all 3 R2 scratch trees once Round-2 verdicts land.

---

## 2026-12-01T10:31:53Z — Tick 45 (Freeze-Mode Delta Audit — [HIGH] Round-2 Seat C Returned `BLOCK` on `R2-01` C FFI Handshake Regression; Hold Freeze Until 3/3 Finish)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r2-ticks.md`; `HEAD=912a0b3`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R2.md` + both Round-2 briefs remain `CAG_OK`, `bare_rm=0`.
- **Formal & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=4` (unchanged).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `17G/32G` (`51%`, `+1G`, healthy below `80%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Round-2 Seat Progress (`1/3` landed, `2/3` actively executing at `~13m`, zero stalls):**
  - Seat C: **FINISHED (`03:30`) — `BLOCK`** (`0` Critical / `1` High regression `R2-01`; all prior Round-1 blockers `CR-01`, `CR-02`, `CR-09` closed as High).
  - Seat A (`w1:p1F`): actively testing `cpp-ffi` (`cpp-stock.log` `03:31`) and `lean-spec-build` (`13m25s`).
  - Seat B (headless `MemoryMax=10G`): actively running `mars1 audit --fresh` + `quint compile` (`234%` CPU) on `openspec/changes/selune-v030/obligations.mars` (`13m18s`).

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] `R2-01` (Class 2 `R1_REGRESSION`, `CAG-26`/`CAG-31`) — C FFI default handshake broken against shipped `selune_mcw` binary at `HEAD=912a0b3`**
   - **Evidence:** `libs/silverfire_mt/mt_native.mbt:141` and `libs/silverfire_mt/cmd/selune_mcw/main.mbt:73` switched `READY.build_digest` to live SHA-256 of `/proc/self/exe` and `READY.table_digest` to `warm_public_tables_and_digest` (`ops.mbt:126`), while `ffi/c/src/silverfire_client.c:697` (`sf_global_init`) still computes expected default digests from static tag strings; reproduced live on `912a0b3` (`ffi/c/tests/test_silverfire_c.c:303` fails `sf_context_open(&cfg, &ctx) == SF_OK` with `SF_ERR_HANDSHAKE_MISMATCH`).
   - **Action / Fix:** Hold Round-2 freeze strictly (`DIRTY=0`) until Seats A & B finish so all 3 blinded Round-2 verdicts land cleanly; then update `ffi/c/src/silverfire_client.c` to hash the configured worker binary before spawn and align table-digest pinning with `libs/silverfire_mt/mt_native.mbt`, re-run `ffi/c` (`make test` + ASan) and all downstream bindings against the release `selune_mcw` binary, and cut Round 3.

### Process-Improvement Candidate (`SIM-7`)

- **[IMPROVEMENT] `SIM-7` — Mandatory cross-surface handshake smoke gate whenever `READY` wire fields change**
  - **Evidence:** Editing `libs/silverfire_mt/mt_native.mbt` and `selune_mcw/main.mbt` without re-running `ffi/c/tests/test_silverfire_c` against the freshly built `selune_mcw` allowed a default-config handshake regression (`R2-01`) into immutable `HEAD=912a0b3`.
  - **Fix:** Require `SELUNE_MCW_BIN=<fresh release exe> make -C ffi/c test` (plus C++/Rust/Haskell/TS smoke tests) as a blocking pre-commit check whenever `libs/silverfire_mt` or `ffi/c` changes.

---

## 2026-12-01T10:36:55Z — Tick 46 (Freeze-Mode Delta Audit — [CRITICAL] Seat A Returned `BLOCK` (`2-0` Unanimous `BLOCK` + `R2-01` Confirmed) & [HIGH] Seat B Hit 10m Headless Subagent Ceiling)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r2-ticks.md`; `HEAD=912a0b3`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), `AUDIT-PACKET-R2.md` + both R2 audit briefs remain `CAG_OK`, and all `4/4` newly pre-drafted R2 remediation briefs (`cell04`, `cell07`, `cell13`, `cell15`) pass `TO_OK`, `bare_rm=0`, `CAG_REF`.
- **Formal & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=4` (unchanged).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`, `-1G`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Round-2 Seat Progress (`2/3` landed `BLOCK`, `1/3` finishing after subagent ceiling hit at `03:32`):**
  - Seat C: `BLOCK` (`03:30`, `0` Critical / `1` High `R2-01`).
  - Seat A: `BLOCK` (`03:33`, `1` Critical / `5` High / `1` Medium; independently confirmed `R2-01`).
  - Seat B: still running (`18m10s`, `4.1%` CPU, no final markdown written yet) after hitting the 10-minute headless background-subagent ceiling at `03:32`.

### New `CRITICAL` & `HIGH` Escalations (Parent Coordinator Alerted)

1. **[CRITICAL] Seat A returned `BLOCK` (`2-0` unanimous Round-2 `BLOCK`) with `1` Critical + `5` High open on `HEAD=912a0b3`**
   - **Evidence:**
     - **Critical (`#07`, `CAG-34/36`):** `libs/formal_bridge/bundle.mbt:656,678,779,795,810` & `runner_native.mbt:338` — receipt still supplies expected obligation/property/axiom verdict without independent symbol-bound manifest or proof replay.
     - **High (`R2-01`, `2-0` confirmed):** `ffi/c/src/silverfire_client.c:613–616,696–702,1127–1135` — stock C/ASan conformance fails at `ffi/c/tests/test_silverfire_c.c:303` (`SF_ERR_HANDSHAKE_MISMATCH`); C++/Rust/Haskell also pass zero defaults.
     - **High (`#02`, `CAG-13/14`):** `libs/crypto_ecdsa/sign.mbt:295,395,1327,1509,1909` — public in-memory constructor still sets `sink: None` and allows native signature release without durable recovery.
     - **High (`#03`, `CAG-23/24`):** `libs/crypto_ecdsa/sign.mbt:255,712,786,1060` & `rfc6979.mbt:127,142` — native custody still holds `SecretScalar` on managed heap and serializes private scalar to managed bytes in RFC 6979.
     - **High (`#05`, `CAG-28`):** `libs/silverfire_mt_web/host/mt_pool.mjs:283,340,658,729,899` — replacement-generation worker startup race during `close()`.
     - **High (`#10`, `CAG-34/36`):** `libs/mars/cmd/backends.mbt:3172–3284` — implementation lane skips missing witness/drop evidence, trusts JSON drop labels / defaults non-SMT evidence to L3, and Lean-file branch skips exact type/axiom/premise-drop verification.
     - **Medium (`MED-02`, `CAG-28`):** `ffi/c/src/silverfire_client.c:474–486,1220–1239,2044–2048` — reap errors discarded and `workers_alive` cleared.
   - **Gap Check on Pre-Drafted R2 Fix Briefs:** `4` briefs exist (`cell04`, `cell07`, `cell13`, `cell15`), covering `R2-01` + `MED-02`, `#05`, `#07`, and `#10`; remediation briefs for `#02` & `#03` (`libs/crypto_ecdsa/{sign,rfc6979}.mbt`) are not yet drafted (hold all repo edits until Seat B completes and freeze lifts).

2. **[HIGH] Seat B's 4 parallel audit subagents (`d1..d4`) were stopped mid-flight at `03:32` by the 10-minute headless print-mode background wait ceiling**
   - **Evidence:** Seat B stdout log (`03:32`) recorded all 4 subagents stopped 10m after last turn; scratch output under Seat B's directory has been quiet since `03:32` (`5m`), while parent process `pid 3934050` continues synthesizing at `18m10s` (`4.1%` CPU).
   - **Fix:** Check Seat B's final output once written for completeness across `d1..d4`, and unconditionally pass the unlimited background wait env setting on every headless multi-subagent audit seat in Round 3 (`SIM-8`).

### Process-Improvement Candidate (`SIM-8`)

- **[IMPROVEMENT] `SIM-8` — Mandatory unlimited background-wait env flag on headless multi-subagent audit seats**
  - **Evidence:** Headless Seat B lost all 4 subagents (`d1..d4`) at the 10-minute mark because the print-mode background wait ceiling defaulted to 10m.
  - **Fix:** Export the unlimited background wait setting (`=0`) in every headless audit launcher template alongside `. ~/.config/ai-scratch/agent-env.sh` and `systemd-run --user --scope`.

---

## 2026-12-01T10:41:54Z — Tick 47 (Delta Audit — Round-2 Freeze Lifted; 6-Cell Pre-Round-3 Remediation Wave Launching)

- **Freeze Transition:** **CLOSED CLEANLY** — buffered Ticks 42–46 merged into `docs/warden/WARDEN-LOG.md` (`0` leaks); direct append mode resumed (`R2_FREEZE_ACTIVE=0`).
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), `AUDIT-PACKET-R2.md` + both R2 audit briefs remain `CAG_OK`, and all `6/6` pre-Round-3 fix briefs (`cell04`, `cell06`, `cell07`, `cell08`, `cell13`, `cell15`) pass `TO_OK`, `bare_rm=0` (`5/6` cite `CAG` gates explicitly).
- **Delta vs Tick 46:** `HEAD=912a0b3`, `DIRTY=1` (`docs/warden/WARDEN-LOG.md` only), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`, `STALE_MBTI_PKGS=4` (unchanged).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active — `mbt-cells/r2-cell04-mcw/.moon_db` started `0m` ago; `selune-crypto-audit` `1m` (`cell06`/`cell08` briefs landed `03:40`); `selune-ecdsa-prep` `0m`.
- **Housekeeping (`IMPROVEMENT` / `SIM-3`):** Seat A's R2 sandbox was reaped cleanly, while Seat B's cancelled R2 scratch directory holds `3.6G` and `/mnt/ai-scratch/sf-audit-r2` holds `50M` — reap both after log harvest to reclaim `~3.65 GiB` of unified RAM disk before Round 3 launches.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T10:46:53Z — Tick 48 (Delta Audit — Active Pre-Round-3 Remediation Wave Landing Across `cell04`/`cell07`/`cell08`/`cell13`; Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active R2 audit packets/briefs remain `CAG_OK`.
- **Delta vs Tick 47:** `HEAD=912a0b3`, `DIRTY=18` (`+17` active remediation files), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=6/118` (`+6` expected transient drift: `4` `selune-ecdsa` + `2` `multicore` from active edits), `STALE_IMPORT_AND_EVIDENCE_PINS=0/50`, `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `7` (`5` active-wave: `libs/crypto_ffi`, `libs/crypto_ecdsa`, `libs/formal_bridge`, `libs/mars/src/checker`, `libs/mars/cmd` + `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`) — run `moon info` + MARS pin sync before cutting Round-3 `HEAD`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Highly active — `cell04` (`ffi/c/src/silverfire_client.c`, `tests/test_silverfire_c.c`, `tests/test_reap_fault.c`, `Makefile` `03:46`), `cell07` (`libs/silverfire_mt_web/host/mt_pool.mjs`, `tests/verify_mt_web.mjs` `03:43–03:44`), `cell08` (`libs/crypto_ffi/csrc/mbcrypto.{h,c}`, `mbcrypto_stub.c`, `secret_arena.mbt`, `libs/crypto_ecdsa/rfc6979.mbt` `03:43–03:46`, `mbt-cells/r2-cell08-c/kat_build` `0m`), and `cell13` (`libs/formal_bridge/{fixtures/release-manifest.json,bundle.mbt,runner_native.mbt,runner_nonnative.mbt,cmd/selune_formal/main.mbt}` `03:42–03:45`). `cell06` & `cell15` expected shortly (~5m elapsed).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze checklist reminder: (1) re-run `SELUNE_MCW_BIN=<release> make -C ffi/c test` + ASan + bindings (`SIM-7`), (2) regenerate `moon info` on the `5` active packages + sync `6`+ MARS pins + refresh `formal-bridge-impl-receipt.json`, and (3) reap `3.6G` cancelled Seat-B R2 scratch directory before launching Round 3 (`SIM-3`).

---

## 2026-12-01T10:51:52Z — Tick 49 (Delta Audit — `cell04` FFI Handshake & Reap Closure Verified Green; All 6/6 Remediation Cells Active, Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active audit packets/briefs remain `CAG_OK` (`R3` packet not yet drafted).
- **Delta vs Tick 48:** `HEAD=912a0b3`, `DIRTY=33` (`+15`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore` from active edits), `STALE_IMPORT_AND_EVIDENCE_PINS=5/50` (all `5` point to newly regenerated `03:47` `formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `6` (`-1`: `libs/crypto_ffi` and `libs/formal_bridge` already regenerated `.mbti` cleanly; remaining `4` active-wave: `libs/crypto_ecdsa`, `libs/mars/src/syntax`, `libs/mars/src/checker`, `libs/mars/cmd`, plus `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`); `bindings/rust/target` `17M` (`.gitignore`d; verified `muninn`-safe `cargo fmt`/`check`/`clippy -D warnings` only).
- **Liveness & Closures:** All `6/6` pre-Round-3 remediation cells active/closing cleanly with zero stalls:
  - **`cell04` (`R2-01` + `MED-02`) CLOSED (`03:48`):** Stock C11 (`7,312` asserts + `36` `test_reap_fault` asserts across normal, ASan/UBSan/LSan, TSan `7,313`/`7,349`), Stock C++20 (`6,262` static/shared/ASan), TS/ESM (`9/9` + `tsc`), Rust (`fmt`/`check`/`clippy -D warnings`), Haskell (`ABI_ALIGN_OK`) all verified green against release `selune_mcw.exe`.
  - **`cell13` (`#07`):** Regenerated `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`03:47`) + `libs/formal_bridge/pkg.generated.mbti` (`03:47`).
  - **`cell08` (`#03` C arena):** Updated `test_mbcrypto.c`, `secret_arena_test.mbt`, `libs/crypto_ffi/pkg.generated.mbti` (`03:48–03:49`).
  - **`cell06` (`#02`+`#03`):** Active edits across `libs/crypto_ecdsa/{sign.mbt,moon.pkg,*test.mbt}` (`03:47–03:51`).
  - **`cell15` (`#10`):** Active edits across `libs/mars/{src/syntax/parser.mbt,src/checker/checker.mbt,lean/MarsAudit.lean}` (`03:50`).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze checklist: run `moon info` on the `4` remaining active packages (`libs/crypto_ecdsa`, `libs/mars/{src/syntax,src/checker,cmd}`), sync the `10` MARS `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins, reap the `3.6G` cancelled Seat-B R2 scratch directory, and export the unlimited headless background-wait env flag (`=0`) in Round 3.

---

## 2026-12-01T10:56:59Z — Tick 50 (Delta Audit — `libs/mars` Interfaces Refreshed & `cell15` Testing; Only `1` Active `.mbti` Left, Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active audit packets/briefs remain `CAG_OK` (`R3` packet not yet drafted).
- **Delta vs Tick 49:** `HEAD=912a0b3`, `DIRTY=36` (`+3`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore`), `STALE_IMPORT_AND_EVIDENCE_PINS=5/50` (`formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** **`3` (`-3`)** — all `libs/mars` `.mbti` interfaces (`src/syntax`, `src`, `src/emit`, `src/checker`, `cmd`) refreshed at `03:57`; only `1` active-wave `.mbti` remains (`libs/crypto_ecdsa/pkg.generated.mbti` behind `03:56` `sign.mbt`), plus `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Highly active — `cell15` running `moon test --deny-warn --target native --target-dir /mnt/ai-scratch/mbt-cells/r2-cell15` (`125%` CPU) after updating `libs/mars/cmd/{backends.mbt,verify_native_wbtest.mbt}` (`03:55–03:56`); `cell06` updated `libs/crypto_ecdsa/{sign.mbt,sign_native_wbtest.mbt}` (`03:56`); `selune-ecdsa-prep` deliverables log `0m`.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze checklist narrows to: (1) final `moon info` on `libs/crypto_ecdsa`, (2) sync `10` MARS `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins + rebuild installed `mars1` if `bin/selune` invokes it, (3) reap `3.6G` cancelled Seat-B R2 scratch directory before Round 3, and (4) ensure `AUDIT-PACKET-R3.md` cites `docs/crypto-assurance/crypto-hard-gate-checklist.json` and the new immutable Round-3 `HEAD`.

---

## 2026-12-01T11:01:58Z — Tick 51 (Delta Audit — `0` Active Stale `.mbti` Interfaces; `cell15` Live Lean Audit Testing Active, Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active audit packets/briefs remain `CAG_OK` (`R3` packet not yet drafted).
- **Delta vs Tick 50:** `HEAD=912a0b3`, `DIRTY=36` (`0`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore`), `STALE_IMPORT_AND_EVIDENCE_PINS=5/50` (`formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** **`0` active-wave stale** (`-1`: `libs/crypto_ecdsa` and all `crypto_*` + `protocol_vocab` + `libs/mars` interfaces refreshed at `03:57`; only `2` pre-existing `2026-11-29` `libs/mcp/cmd/{server,test_stateless}` remain).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Active — `cell15` (`pid 4024140`, `4m59s`) executing live Lean 4.35 `MarsAudit.lean MarsQuintProof MarsQuintExpected` test (`pid 4036863`, `104%` CPU); `selune-ecdsa-prep` deliverables log `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze checklist narrows to: (1) sync `10` MARS `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins + rebuild installed `mars1` after `cell15` finishes, (2) reap `3.6G` cancelled Seat-B R2 scratch directory before Round 3, and (3) ensure `AUDIT-PACKET-R3.md` cites `docs/crypto-assurance/crypto-hard-gate-checklist.json` and the new immutable Round-3 `HEAD`.

---

## 2026-12-01T11:06:56Z — Tick 52 (Delta Audit — New `libs/crypto_ffi/ecdsa_vault` Guarded Signing Vault Landed & `cell15` MARS Updates Active; Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active audit packets/briefs remain `CAG_OK` (`R3` packet not yet drafted; new `BRIEF-cell01-sfmt-bench-vault.md` passes `TO_OK`, `bare_rm=0`).
- **Delta vs Tick 51:** `HEAD=912a0b3`, `DIRTY=39` (`+3`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore`), `STALE_IMPORT_AND_EVIDENCE_PINS=5/50` (`formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0` (`6/6`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `3` (`1` active-wave: `libs/mars/cmd/pkg.generated.mbti` behind `04:06` `backends.mbt`; `libs/crypto_ffi/ecdsa_vault/pkg.generated.mbti` and all `crypto_*` `.mbti` files fresh at `04:06`; `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `50%`, `/tmp` `33%`).
- **Liveness:** Highly active — new `libs/crypto_ffi/ecdsa_vault/{vault.mbt,moon.pkg,ecdsa_vault_test.mbt,pkg.generated.mbti}` landed cleanly at `04:05–04:06` (`cell08` guarded vault build `0m`); `cell15` updated `libs/mars/{lean/MarsAudit.lean,cmd/backends.mbt,cmd/verify_native_wbtest.mbt}` at `04:06`; `selune-ecdsa-prep` `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze checklist: (1) `moon info` on `libs/mars/cmd`, (2) sync `10` MARS `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins + rebuild installed `mars1`, (3) reap `3.6G` cancelled Seat-B R2 scratch directory before Round 3, and (4) verify `AUDIT-PACKET-R3.md` cites `docs/crypto-assurance/crypto-hard-gate-checklist.json` and the new immutable Round-3 `HEAD`.

---

## 2026-12-01T11:11:55Z — Tick 53 (Delta Audit — [HIGH] Regenerated `ecdsa-native-ct-receipt.json` Invalidated 5 Cross-Repo SHA-256 Pins in `silverfire_cat`, `site/silverfire-cat/`, and `selune-ecdsa/obligations.mars`)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active audit packets/briefs remain `CAG_OK` (`R3` packet not yet drafted).
- **Delta vs Tick 52:** `HEAD=912a0b3`, `DIRTY=45` (`+6`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore`), `STALE_IMPORT_AND_EVIDENCE_PINS=6/51` (`5` `formal-bridge-impl-receipt.json` + **`1` newly stale `x-receipt.sha256` on `ecdsa-native-ct-receipt.json`**), **`SILVERFIRE_CAT_REGISTRY_STALE=1/6` (`+1`, NEW HIGH)**, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** **`0` active-wave stale** (`-1`: all `5` `libs/mars` `.mbti` files refreshed at `04:07`; only `2` pre-existing `2026-11-29` `libs/mcp/cmd/{server,test_stateless}` remain).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`49%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `ecdsa-native-ct-receipt.json` and `ecdsa-native-ct-saturated-receipt.json` regenerated `04:10`; `cell15` (`r2-cell15`, `4m37s`) running live `quint compile ... token_escrow` (`166%` CPU); `mbt-cells` `1m`. Zero stalled streams.

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] Regenerated `ecdsa-native-ct-receipt.json` (`04:10`) broke `5` pinned SHA-256 references across `libs/silverfire_cat`, `site/silverfire-cat/`, and `openspec/changes/selune-ecdsa/obligations.mars`**
   - **Evidence:** Live SHA-256 of `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` changed from `43417ea71e7863689754302abe88c56e0a86b9e6661ce10d5307615ab6f0633e` to `db68627fd25ec1724bf8719e03b7f66288e8bcd6268ea3f397ccbc5c8dfaee04` (saturated receipt: `2f02ce564d46e3fcb3f25dc761dac084658fb84f6455a1f3986d473ffb99a2bd`), leaving stale old digest at:
     - `libs/silverfire_cat/errors_evidence.mbt:990` (`let sha_ecdsa_ct = ...`)
     - `libs/silverfire_cat/presets.mbt:817`
     - `openspec/changes/selune-ecdsa/obligations.mars:1128` (`x-receipt.sha256` for `trace "receipts/ecdsa-native-ct-receipt.json"`)
     - `site/silverfire-cat/silverfire_cat_mbt.mjs:2040,28042` & `site/silverfire-cat/atlas-presets.json:1`
   - **Fix:** Update the SHA-256 in `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` and `openspec/changes/selune-ecdsa/obligations.mars:1128`, then rebuild `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` alongside the final pre-Round-3 MARS pin sync (`10` `code_pin`s + `5` `formal-bridge-impl-receipt.json` pins).

---

## 2026-12-01T11:16:58Z — Tick 54 (Delta Audit — `silverfire_cat` CT Pin & `3.6G` Scratch Cleanup Closed; Active Final Pre-R3 Sync Underway)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active crypto audit packets/briefs remain `CAG_OK` (`BRIEF-cell11-wiki-kg-r3.md` wiki/KG brief passes `TO_OK`, `bare_rm=0`; `AUDIT-PACKET-R3.md` not yet cut).
- **Delta vs Tick 53:** `HEAD=912a0b3`, `DIRTY=47` (`+2`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=10/118` (`8` `selune-ecdsa` + `2` `multicore`), `STALE_IMPORT_AND_EVIDENCE_PINS=6/51` (`5` `formal-bridge-impl-receipt.json` + `1` `ecdsa-native-ct-receipt.json`), **`SILVERFIRE_CAT_REGISTRY_STALE=0/6` (`-1`, CLOSED)**, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `3` (`1` active-wave: `libs/silverfire_cat/pkg.generated.mbti` behind `04:16` `errors_evidence.mbt`/`presets.mbt`, currently rebuilding under `sync-ct-cell14`; `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); **`/mnt/ai-scratch` `12G/32G` (`37%`, `-4 GiB` reclaimed after cancelled Seat-B R2 scratch directory was reaped!)**; `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness & Closures:**
  - **[CLOSED]** `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` CT receipt pin synced (`04:16`), and `sync-ct-cell14` (`pid 4065757`, `104%` CPU) is actively testing & rebuilding `silverfire_cat` + `site/silverfire-cat/` bundles right now.
  - **[CLOSED]** Cancelled Seat-B R2 scratch directory (`3.6G`) reaped cleanly (`-12%` tmpfs usage).
  - Active: `BRIEF-cell11-wiki-kg-r3.md` (`0m`), `ecdsa-native-ct-saturated-receipt.json` (`04:14`). Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Remaining pre-Round-3 freeze items: finish `sync-ct-cell14` (`site/silverfire-cat/` bundle + `moon info` on `libs/silverfire_cat`), sync the `10` MARS `code_pin`s + `6` evidence pins (`formal-bridge-impl-receipt.json` + `ecdsa-native-ct-receipt.json`), and cut immutable Round-3 `HEAD` + `AUDIT-PACKET-R3.md` (with `docs/crypto-assurance/crypto-hard-gate-checklist.json` reference and unlimited headless background-wait env flag).

---

## 2026-12-01T11:21:55Z — Tick 55 (Delta Audit — ALL 118 `code_pin`s, 52 Import/Evidence Pins, 6 Registry Pins & `site/silverfire-cat/` Bundles 100% CLEAN; Pre-R3 Gate Green!)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and all active crypto audit packets/briefs remain `CAG_OK` (`AUDIT-PACKET-R3.md` pending immutable Round-3 `HEAD`).
- **Delta vs Tick 54:** `HEAD=912a0b3`, `DIRTY=59` (`+12`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, **`STALE_CODE_PINS=0/118` (`-10`, CLOSED)**, **`STALE_IMPORT_AND_EVIDENCE_PINS=0/52` (`-6`, CLOSED)**, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** **`0` active-wave stale** (`-1`: `libs/silverfire_cat/pkg.generated.mbti` refreshed `04:18`; only `2` pre-existing `2026-11-29` `libs/mcp/cmd/{server,test_stateless}` remain).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`37%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Major Closures & Liveness:**
  - **[CLOSED]** All `4/4` MARS ledgers reached `0` stale (`118/118` `code_pin`s, `52/52` import/evidence/x-receipt pins).
  - **[CLOSED]** `site/silverfire-cat/silverfire_cat_mbt.mjs` (`old=0, new=2`), `site/silverfire-cat/atlas-presets.json` (`old=0, new=1`), and rendered `ecdsa-assurance-lanes*.png` + `manifest.json` rebuilt cleanly at `04:18` against the regenerated CT receipt digest.
  - Active verification: installed `/home/hoskinson/.local/bin/mars1 audit openspec/changes/selune-v030/obligations.mars --fresh --format json` (`pid 4073379`) + `quint typecheck` (`200%` CPU) executing live right now; `mbt-cells` temporary cell build dirs reaped cleanly.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-Round-3 freeze gate is `100%` green for immutable commit cut + `AUDIT-PACKET-R3.md` (with `docs/crypto-assurance/crypto-hard-gate-checklist.json` reference and unlimited headless background-wait env flag).
---

## 2026-12-01T11:27:00Z — Tick 56 (Freeze-Mode Delta Audit — Immutable R3 Commit `681227b` & All 3 Round-3 Audit Artifacts Verified 100% Clean)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `docs/warden/WARDEN-LOG.md` untouched (`0` repo writes in last 5m).
- **Immutable Round-3 Commit Verification:** **PASS** — `HEAD=681227b9c0dc60651e0b6817152317904cc19773`, `DIRTY=0`, `WORKTREES=1`, author & committer both `Charles Hoskinson <charles.hoskinson@gmail.com>`, commit message hygiene `CLEAN` (`0` disallowed tokens, `0` co-author trailers).
- **Permanent Invariant (`CAG-01..CAG-36`) & Round-3 Packet/Brief Audit:** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact); `AUDIT-PACKET-R3.md` (`04:26`, `11K`) passes `CAG_OK`, `bare_rm=0`, `head_match=1`; both Round-3 seat briefs (`04:26`, `4.6K`/`4.7K`) pass `CAG_OK`, `TO_OK`, `bare_rm=0`, `head_match=3` against `681227b9c0dc60651e0b6817152317904cc19773`.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `2026-11-29` `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `12G/32G` (`37%`, clean pre-launch headroom); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Round-3 packet & briefs just finalized (`04:26`, `0m` ago); seats imminent. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T11:31:55Z — Tick 57 (Freeze-Mode Delta Audit — All 3/3 Round-3 Seats Actively Executing Live Lean & Tests; `SIM-8` Verified, `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `15G/32G` (`44%`, `+3G` from 3 active R3 sandboxes — healthy headroom below `80%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `157M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Liveness:** **3/3 ACTIVE (`~4.5m` elapsed, strictly read-only, blinded, zero stalls):**
  - Seat A (`w1:p1F`, `4m33s`): running `libs/mars` whitebox tests + Lean 4.35 (`101%` CPU) in read-only `bwrap` sandbox.
  - Seat B (headless `systemd-run` scope, `4m24s`): verified `SIM-8` unlimited background-wait env flag (`=0`) + `agent-env.sh` active; honest `IN PROGRESS` skeleton written (`04:29`), verifying in isolated R3 archive.
  - Seat C (`w1:p1T`, `4m22s`): running `./bin/selune mars audit --fresh openspec/changes/selune-ecdsa/obligations.mars` + Lean 4.35 (`327%` CPU) in isolated R3 archive.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T11:37:00Z — Tick 58 (Freeze-Mode Delta Audit — Round-3 Seat C Returned `ACCEPTED` (`0` Critical / `0` High); Seats A & B Active at `~9.5m`, `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`48%`, `+1G`, well below `80%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Progress (`1/3` `ACCEPTED`, `2/3` actively executing at `~9.5m`, zero stalls):**
  - **Seat C:** **FINISHED — `ACCEPTED` (`0` Critical / `0` High open)**; independently verified closure of all `8` Round-2 items (`R2-01`, `MED-02`, `D3-04`, `#02`, `#03`, `#05`, `#07`, `#10`), including live `test_silverfire_c` (`7,313` asserts + `36` `test_reap_fault` normal & ASan), `verify_mt_web.mjs` (`23/23`), `selune formal verify --manifest --replay` (`25/25`, tamper rejected), and `4/4` `mars audit --fresh`.
  - **Seat A (`w1:p1F`, `9m37s`):** active — running `libs/mars` whitebox tests + `quint typecheck` (`240%` CPU) in read-only `bwrap` sandbox.
  - **Seat B (headless `MemoryMax=10G`, `9m28s`, `SIM-8` active):** active — running `libs/mars` whitebox tests + `quint verify` (`123%` CPU) + `lake lean` (`100%` CPU) in isolated R3 archive.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T11:42:09Z — Tick 59 (Freeze-Mode Delta Audit — [CRITICAL] Round-3 Cap `X=3` Split: Seat A Returned `BLOCK` vs Seat C `ACCEPTED`; Seat B Active at `14m37s`, `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `14G/32G` (`41%`, `-2G` after Seat A self-reaped its R3 sandbox cleanly); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Progress (`2/3` landed with `1-1` split, `1/3` actively executing past `10m` thanks to `SIM-8`):**
  - **Seat C:** `ACCEPTED` (`0` Critical / `0` High).
  - **Seat A (`04:41`):** `BLOCK` (`EscalatedToOwner`) — **closed `R2-01`, `D3-04`, and `#05`**, leaving `1` Critical (`#07`) + `3` High (`#02`, `#03`, `#10`) + `1` Medium (`MED-02`) open as Class 1 `R2_UNCLOSED` on prior root digests.
  - **Seat B (`14m37s`, `SIM-8` active):** actively executing live `moon prove` (`moonc-prove` + `why3server`, `11.2%` CPU) + `libs/mars` whitebox tests — zero stall, zero 10m kill!

### New `CRITICAL` Escalation (Parent Coordinator Alerted)

1. **[CRITICAL] Round 3 (`Cap X=3`) split (`1-1` pending Seat B): Seat A returned `BLOCK` (`EscalatedToOwner`) on `1` Critical + `3` High + `1` Medium (`R2_UNCLOSED`)**
   - **Closed by Seat A:** `R2-01` (FFI default handshake), `D3-04` (slot 65,536 prefill), `#05` (web pool replacement-gen quiescence).
   - **Remaining Open per Seat A (`HEAD=681227b`):**
     - **Critical (`#07`, `CAG-34/36`):** `libs/formal_bridge/{fixtures/release-manifest.json:4–65,bundle.mbt:76–99,1528–1555,runner_native.mbt:406–452,cmd/selune_formal/main.mbt:188–224}` — manifest pins fixture paths rather than shipped-artifact hashes/refinement evidence, and CLI keeps a receipt-only fallback when manifest is absent.
     - **High (`#02`, `CAG-13`):** `libs/crypto_ecdsa/sign.mbt:345–359,539–568,2317,2567,2593` & `libs/crypto_custody/journal.mbt:109–169` — public sink-backed constructor still accepts `MemoryJournalSink` for production signing.
     - **High (`#03`, `CAG-23/24` + `CAG-20`):** `libs/crypto_ecdsa/sign.mbt:38–59,309–321,384–395,1033–1036,2116–2123` & `examples/oracles/ecdsa/ct/workloads.mbt:393–536` — public vault callback record permits arbitrary heap-backed callbacks to assert `0x1E`, and timing receipts do not measure native signing directly.
     - **High (`#10`, `CAG-34/36`):** `libs/mars/cmd/backends.mbt:3407–3490,3890–4059,4594–4608` & `openspec/changes/selune-ecdsa/obligations.mars:1153–1159` — JSON/Lean impl-lane checks omit exact theorem-type and semantic premise-drop enforcement, and stock ledger reuses primary proof ID as witness for L3 credit.
     - **Medium (`MED-02`, `CAG-28`):** `ffi/c/src/silverfire_client.c:1030–1048,1090–1124,1518–1522` — failed close detaches pool as `CLOSED` with unreaped PIDs, and startup rollback omits failed-handshake worker.
   - **Bounded-Audit Cap `X=3` Action:** Hold `HEAD=681227b` frozen (`DIRTY=0`) until Seat B completes; then follow `bounded-audit` hard-cap termination (blinded one-shot external arbiter from a disjoint family or explicit `EscalatedToOwner` — zero prose Round 4).

---

## 2026-12-01T11:46:56Z — Tick 60 (Freeze-Mode Delta Audit — Seat B Actively Auditing Cardano Ledger & Quint Mutants at `19m24s`; `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`48%`, steady below `80%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Liveness:** `2/3` finished (`1-1` split: Seat C `ACCEPTED`, Seat A `BLOCK`); Seat B (`19m24s`, `SIM-8` active) actively executing live `mars1 audit openspec/changes/selune-cardano-ledger/obligations.mars --fresh` + `quint typecheck` on Conway mutants (`197%` CPU) — zero stall.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T11:51:57Z — Tick 61 (Freeze-Mode Delta Audit — Seat B Actively Writing Fresh Lean Reproducer at `24m25s`; `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `16G/32G` (`48%`, steady below `80%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Liveness:** `2/3` finished (`1-1` split: Seat C `ACCEPTED`, Seat A `BLOCK`); Seat B (`24m25s`, `SIM-8` active) is actively executing (`out/weak.lean` written `04:51`, `0m` ago — zero stall; nearing final verdict synthesis).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T11:57:00Z — Tick 62 (Freeze-Mode Delta Audit — [HIGH] Seat B Returned `BLOCK` (`2-1` Convergent Round-3 `BLOCK` on `#07`/`#10` Gate Type-Check; `7/8` Closed); Ready for Cap `X=3` Blinded Arbitration)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists, validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 seat briefs remain `CAG_OK`, `bare_rm=0`, `HEAD`-matched.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); **`/mnt/ai-scratch` `13G/32G` (`39%`, `-3G` headroom improved)**; `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 Seat Outcome (`3/3` verdicts written — `2-1` `BLOCK` at Cap `X=3`; Seat B finishing standalone reproducer verification at `29m28s`):**
  - **Seat C:** `ACCEPTED` (`0` Critical / `0` High; `8/8` closed).
  - **Seat A:** `BLOCK` (`1` Critical `#07` + `3` High `#02`/`#03`/`#10` + `1` Medium `MED-02`; closed `R2-01`, `D3-04`, `#05`).
  - **Seat B (`04:53`):** `BLOCK` (`0` Critical / `1` High `R3-B-01`; **closed `7/8` Round-2 items** including `R2-01`, `D3-04`, `#05`, `#02`, `#03`, `MED-02`; explicitly confirms shipped Lean proofs at `HEAD=681227b` are genuine, isolating the gate type-binding gap on `#07`/`#10`; currently completing its standalone scratch reproducer script at `100%` CPU).

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] Convergent `2-1` Round-3 `BLOCK` (`Cap X=3`) on `#07`/`#10` Lean theorem-type gate binding (`CAG-34/36`) — triggers `bounded-audit` Step 5 blinded external arbitration**
   - **Evidence:** Both Seat A and Seat B independently flagged that `libs/formal_bridge/bundle.mbt:1548` checks only string `property_kind == required_property` and `libs/mars/cmd/backends.mbt:3308,3895` (`impl_verify_lean_l3_target`) checks theorem presence + standard axioms on the receipt-backed branch without comparing the theorem statement against the manifest property or row `SHALL PROVE` goal (reproduced in scratch by replacing a fixture body with `: True := trivial`). Meanwhile, `R2-01`, `D3-04`, and `#05` are `3-0` closed, and `#02`, `#03`, `MED-02` are `2-1` closed (`0` regressions, `0` new Class-3 roots across all 3 seats).
   - **Action:** Wait ~1m for Seat B's reproducer process (`pid 4078587`) to exit cleanly, keep `HEAD=681227b` frozen (`DIRTY=0`), and invoke `bounded-audit` Step 5 blinded one-shot external arbitration from a strictly disjoint model family (zero prose Round 4), then present the arbitrated disposition + optional post-freeze gate hardening patch to the owner.

---

## 2026-12-01T12:02:00Z — Tick 63 (Freeze-Mode Delta Audit — [HIGH] Blinded Arbiter Packet Omits Literal `crypto-hard-gate-checklist.json` Path; External Arbiter Live at `1m20s`, `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PARTIAL / [HIGH] ALERT** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists and validates via `jq` (`36/36` exact), and `AUDIT-PACKET-R3.md` + both R3 briefs remain `CAG_OK`; **however**, newly created `/mnt/ai-scratch/selune-crypto-audit/arbiter-input/BLINDED-PACKET.md` (`04:58`) cites `7` `CAG-*` IDs (`TO_OK`, `bare_rm=0`, `BLINDING_LEAKS=0`, `HEAD_MATCH=8`) but omits the literal `docs/crypto-assurance/crypto-hard-gate-checklist.json` path.
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`, `-1%` after Seat B completed); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Round-3 & Arbitration Liveness:** Seat B finalized (`04:58`, `16769B`) and exited cleanly; disjoint one-shot external arbiter (`grok-4.7 --reasoning-effort high`, capped `MemoryMax=8G`, `timeout 600`) launched at `05:00` (`1m20s` elapsed, `3.2%` CPU).

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] Permanent Owner Invariant (`CAG-01..CAG-36` path reference) missing in `/mnt/ai-scratch/selune-crypto-audit/arbiter-input/BLINDED-PACKET.md`**
   - **Evidence:** `BLINDED-PACKET.md` (`04:58`) passes blinding (`BLINDING_LEAKS=0`), `tokenoptimizer` (`TO=OK`), `bare_rm=0`, and `HEAD_MATCH=8`, and cites `7` `CAG-*` gate IDs, but has `0` matches for `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
   - **Fix:** Include the literal `docs/crypto-assurance/crypto-hard-gate-checklist.json` reference in the blinded-arbiter packet template and in the final arbitrated disposition record (and add it if the arbiter run is re-invoked).

---

## 2026-12-01T12:07:09Z — Tick 64 (Freeze-Mode Delta Audit — [CLOSED] Blinded Arbiter Packet Restored `CAG_OK`; External Arbiter Relaunched Cleanly, `DIRTY=0`)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **[CLOSED] PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` exists and validates via `jq` (`36/36` exact), and refreshed `/mnt/ai-scratch/selune-crypto-audit/arbiter-input/BLINDED-PACKET.md` (`05:05`, `12K`) now verifies **`CAG_OK`, `TO_OK`, `bare_rm=0`, `BLINDING_LEAKS=0`, `HEAD_MATCH=8`** (alongside `AUDIT-PACKET-R3.md` and both R3 seat briefs).
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Arbitration Liveness:** Disjoint one-shot external arbiter (`grok-4.7 --reasoning-effort high`, capped `MemoryMax=8G`, `pid 4168214`) relaunched cleanly at `05:06` (`1m07s` elapsed, `2.8%` CPU) against the updated `CAG_OK` `BLINDED-PACKET.md`. Zero stalls.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T12:12:08Z — Tick 65 (Freeze-Mode Delta Audit — [CRITICAL] Disjoint External Arbiter Returned `4/4` `UpholdFixRequired` Grounded Directly in `crypto-hard-gate-checklist.json`; Ready for Post-Freeze Bounded Closure)

- **Freeze Routing & Working-Tree Integrity:** **PASS (`DIRTY=0`)** — buffered to `/mnt/ai-scratch/selune-crypto-audit/warden-r3-ticks.md`; `HEAD=681227b`, `0` repo writes in last 5m, `docs/warden/WARDEN-LOG.md` untouched.
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS (HIGH-VALUE IMPACT VERIFIED)** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` (`36/36` exact) was inspected directly by the external arbiter (`grok-4.7`), which grounded its rulings in exact checklist line numbers (`:473`, `:782`, `:813`, `:1164`).
- **Formal, Interface & Hygiene Deltas:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Arbitration Completion:** Disjoint one-shot external arbiter (`grok-4.7 --reasoning-effort high`) exited cleanly at `05:11` (`9` turns, `$0.148`, `0` stray processes).

### New `CRITICAL` Escalation (Parent Coordinator Alerted)

1. **[CRITICAL] External Arbiter (`bounded-audit.verdict.v1`) ruled `4/4` `UpholdFixRequired` (`F-01..F-04`) on `HEAD=681227b` with deterministic closure gates**
   - **Evidence (`/mnt/ai-scratch/selune-crypto-audit/arbiter-output/grok-verdict.parsed.txt`):**
     - **`F-01` (`CAG-13` `:473`):** `with_journal_sink` & `recover_from_sink` (`libs/crypto_ecdsa/sign.mbt:345-359,539-570`) must reject `MemoryJournalSink` (`libs/crypto_custody/journal.mbt:25-169`) with `ForbiddenCapability` while keeping `FileJournalSink` crash/restart retention intact.
     - **`F-02` (`CAG-23/24` `:782,:813`):** Seal `GuardedSecretVault` (`libs/crypto_ecdsa/sign.mbt:38-59,539-547`) so caller-forged closures (`policy_flags`/`wipe`/`derive_k`) cannot construct a signing signer while keeping `libs/crypto_ffi/ecdsa_vault` live `0x1E` tests green.
     - **`F-03` (`CAG-36` `:1164`):** Pin expected artifact SHA-256 + theorem statement in `libs/formal_bridge/fixtures/release-manifest.json:4-65` and close omitted-`--manifest` receipt-only fallback so `formal verify --manifest --replay` exits non-zero on trivial-theorem reproducer `fd9293bd`.
     - **`F-04` (`CAG-34`):** Invoke exact-type + premise-drop check (`impl_verify_lean_artifact`, `libs/mars/cmd/backends.mbt:3376-3490`) inside `impl_verify_lean_l3_target` (`:3308-3366,:3895`) so `mars1 audit --fresh` exits non-zero on reproducer `fd9293bd`.
   - **Archival Hygiene Note:** Strip the 1-line prose preamble above the JSON payload in `grok-verdict.parsed.txt` and record the verified `BLINDED-PACKET.md` SHA-256 alongside `"packet_sha256": "placeholder-to-be-verified"` when persisting the canonical verdict record.
   - **Next Step:** Await `ROUND-3 FREEZE LIFTED` before merging `warden-r3-ticks.md` into `docs/warden/WARDEN-LOG.md` and launching the bounded 4-item closure pass (zero prose Round 4 — verify strictly against the 4 deterministic `closure_gate` commands).

---

## 2026-12-01T12:17:09Z — Tick 66 (Delta Audit — Round-3 Freeze Lifted; Clean `bounded-audit.verdict.v1` Archived & `FixThenGateRecheck` Wave Underway)

- **Freeze Transition:** **CLOSED CLEANLY** — buffered Ticks 56–65 merged into `docs/warden/WARDEN-LOG.md` (`0` leaks); direct append mode resumed (`R3_FREEZE_ACTIVE=0`).
- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact); `ARBITRATED-DISPOSITION-R3.md` (`05:13`) passes `CAG_OK` + `HEAD` match (`681227b9`); canonical `arbiter-output/grok-verdict.json` (`05:14`) validates cleanly via `jq` (`bounded-audit.verdict.v1`, `4` findings); all `3/3` `FixThenGateRecheck` briefs (`cell08` F-01/F-02, `cell13` F-03, `cell15` F-04) pass `TO_OK`, `bare_rm=0`, `CAG_REF`.
- **Delta vs Tick 65:** `HEAD=681227b`, `DIRTY=2` (`docs/warden/WARDEN-LOG.md` + `05:16` `libs/formal_bridge/fixtures/release-manifest.json`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`; Seat B's R3 archive already reaped cleanly; `295M` Seat-C R3 + `50M` R2 archive remain); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `cell13` updated `libs/formal_bridge/fixtures/release-manifest.json` (`05:16`), `selune-ecdsa-prep` `0m`, `cell08` & `cell15` starting `F-01`/`F-02`/`F-04`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Watch for expected transient MARS pin updates (`libs/crypto_ecdsa/sign.mbt`, `formal-bridge-impl-receipt.json`) and `moon info` + `mars1` rebuild before the final deterministic `FixThenGateRecheck` receipt commit.

---

## 2026-12-01T12:22:09Z — Tick 67 (Delta Audit — All 3/3 `FixThenGateRecheck` Cells Actively Landing `F-01..F-04` Fixes; Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `ARBITRATED-DISPOSITION-R3.md` + all active briefs remain `CAG_OK`.
- **Delta vs Tick 66:** `HEAD=681227b`, `DIRTY=21` (`+19`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=5/52` (`+5` expected transient drift: regenerated `05:19` `formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `3` (`1` active-wave: `libs/mars/cmd/pkg.generated.mbti` behind `05:21` `backends.mbt`; `libs/formal_bridge`, `libs/crypto_custody`, and `libs/crypto_types` already refreshed `.mbti` cleanly; `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `162M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** All `3/3` closure cells actively landing code with zero stalls:
  - **`cell13` (`F-03`):** Updated `libs/formal_bridge/{bundle.mbt,runner_native.mbt,runner_nonnative.mbt,cmd/selune_formal/main.mbt,*wbtest.mbt,pkg.generated.mbti}` and regenerated `formal-bridge-impl-receipt.json` (`05:17–05:19`).
  - **`cell08` (`F-01`+`F-02`):** Updated `libs/crypto_custody/{journal.mbt,file_sink_native.mbt,file_sink_nonnative.mbt,*test.mbt,pkg.generated.mbti}` (`05:18–05:20`) and `libs/crypto_ffi/{csrc/mbcrypto.h,moon.pkg}` (`05:21`, `f01f02-cell08-custody` `1m`).
  - **`cell15` (`F-04`):** Updated `libs/mars/{lean/MarsAudit.lean,cmd/backends.mbt}` (`05:19–05:21`).
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-gate-recheck sync items: run `moon info` on `libs/mars/cmd` (and `libs/crypto_ecdsa`/`libs/crypto_ffi` once `cell08` finishes), rebuild installed `mars1`, sync the `5` `formal-bridge-impl-receipt.json` evidence pins + any updated `code_pin`s, and run all 4 deterministic arbiter `closure_gate` checks.

---

## 2026-12-01T12:27:09Z — Tick 68 (Delta Audit — Sealed Native Vault `F-01`/`F-02` Landed & `cell15` `F-04` Live Lean Tests Executing; Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `ARBITRATED-DISPOSITION-R3.md` + all active briefs remain `CAG_OK`.
- **Delta vs Tick 67:** `HEAD=681227b`, `DIRTY=34` (`+13`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=4/118` (`+4` expected transient drift in `selune-ecdsa` from `05:23` `sign.mbt`), `STALE_IMPORT_AND_EVIDENCE_PINS=5/52` (`formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** `4` (`2` active-wave: `libs/crypto_ecdsa/pkg.generated.mbti` & `libs/crypto_ffi/ecdsa_vault/pkg.generated.mbti`; all `5` `libs/mars` `.mbti` files refreshed cleanly at `05:24`; `2` pre-existing `libs/mcp/cmd/{server,test_stateless}`).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`39%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `157M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Highly active — `cell08` landed sealed native/managed vault split (`libs/crypto_ecdsa/{vault_native.mbt,vault_managed.mbt,ecdsa_vault_stub.c,sign.mbt,*test.mbt}` + `libs/crypto_ffi/ecdsa_vault/*` `05:22–05:26`); `cell15` (`pid 4185431`, `2m39s`) executing live Lean 4.35 tests (`pid 4192663`, `107%` CPU) under `mbt-cells/f04-cell15`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-gate-recheck sync items: run `moon info` on `libs/crypto_ecdsa` & `libs/crypto_ffi/ecdsa_vault`, sync the `4` `selune-ecdsa` `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins, rebuild installed `mars1`, and run all 4 deterministic arbiter `closure_gate` checks (note: if `ecdsa-native-ct-receipt.json` is regenerated after `sign.mbt` changes, also sync `libs/silverfire_cat/{errors_evidence.mbt,presets.mbt}` + `site/silverfire-cat/` + `selune-ecdsa/obligations.mars:1128`).

---

## 2026-12-01T12:32:07Z — Tick 69 (Delta Audit — `0` Active Stale `.mbti`; `cell15` `F-04` Finished & `cell08` `F-01`/`F-02` Compiling Live, Zero Leaks)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `ARBITRATED-DISPOSITION-R3.md` + all active briefs remain `CAG_OK`.
- **Delta vs Tick 68:** `HEAD=681227b`, `DIRTY=37` (`+3`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=4/118` (`selune-ecdsa`), `STALE_IMPORT_AND_EVIDENCE_PINS=5/52` (`formal-bridge-impl-receipt.json`), `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Interface Freshness (`STALE_MBTI_PKGS`):** **`0` active-wave stale** (`-2`: `libs/crypto_ecdsa`, `libs/crypto_ffi/ecdsa_vault`, and all `crypto_*` + `protocol_vocab` `.mbti` interfaces refreshed at `05:29`; only `2` pre-existing `2026-11-29` `libs/mcp/cmd/{server,test_stateless}` remain).
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`41%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`); `libs/crypto_ffi/csrc/{mbcrypto.o,libmbcrypto.{a,so}}` verified `.gitignore`d.
- **Liveness:** Active — `cell15` (`f04-cell15`) exited cleanly; `cell08` (`f01f02-cell08-ffi`, `0m`) compiling & linking `crypto_ffi`/`crypto_ecdsa` tests across parallel `cc1`/`as`/`moonc` workers (`100%` CPU); `selune-ecdsa-prep` `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Ready for final MARS pin sync (`4` `code_pin`s + `5` `formal-bridge-impl-receipt.json` evidence pins), installed `mars1` rebuild, and the 4 deterministic `closure_gate` checks once `cell08` finishes.

---

## 2026-12-01T12:37:11Z — Tick 70 (Delta Audit — [HIGH] Post-Arbitration CT Receipt Regeneration Broke `silverfire_cat` & `site/silverfire-cat/` Pins — Omitted from Stage-2 Briefs!)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact); both newly written `05:36` stage-2 briefs (`BRIEF-cell15-post-arb-stage2.md`, `BRIEF-cell02-ramdisk-sealed-sink.md`) pass `TO_OK`, `bare_rm=0`.
- **Delta vs Tick 69:** `HEAD=681227b`, `DIRTY=39` (`+2`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=4/118` (`selune-ecdsa`), `STALE_IMPORT_AND_EVIDENCE_PINS=7/52` (`+2`: `5` `formal-bridge-impl-receipt.json` + `2` `ecdsa-native-ct-receipt.json`), **`SILVERFIRE_CAT_REGISTRY_STALE=2` (NEW HIGH: `errors_evidence.mbt:990` + `presets.mbt:817` + `site/silverfire-cat/` bundles)**, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`, `-3%` after `f01f02` build dirs reaped); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `161M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `ecdsa-native-ct-receipt.json` (`05:32`), `ecdsa-native-ct-saturated-receipt.json` (`05:34`), `libs/crypto_custody/file_sink_native_wbtest.mbt` (`05:35`), and stage-2 sync briefs (`05:36`, `0m` ago). Zero stalled streams.

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] Regenerated `ecdsa-native-ct-receipt.json` (`05:32`) invalidated `libs/silverfire_cat` & `site/silverfire-cat/` pins, and neither stage-2 brief covers them**
   - **Evidence:** Live SHA-256 of `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` changed from `db68627fd25ec1724bf8719e03b7f66288e8bcd6268ea3f397ccbc5c8dfaee04` to `934c1e99c664140ed37b696e2931ea5c4d995ac97b9f82e2e0192c18aa60bf81` (saturated receipt: `1a1fec5cfc37a6276ef23180c222e7868a71debbfd2f08c07fa09f38fe550c11`). Both `BRIEF-cell15-post-arb-stage2.md` and `BRIEF-cell02-ramdisk-sealed-sink.md` omit `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` and `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}`.
   - **Fix:** Update `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` to `934c1e99c664140ed37b696e2931ea5c4d995ac97b9f82e2e0192c18aa60bf81` and rebuild `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (+ `moon info` on `libs/silverfire_cat`) before cutting the final post-arbitration commit alongside the `4` MARS `code_pin`s + `7` evidence pins.

### Process-Improvement Candidate (`SIM-9` — 3rd Recurrence in Session: Ticks 30, 53, 70)

- **[IMPROVEMENT] `SIM-9` — Single-command CT-receipt pin propagator + `libs/warden` cross-repo digest check**
  - **Evidence:** Regenerating `ecdsa-native-ct-receipt.json` silently broke `libs/silverfire_cat/{errors_evidence.mbt,presets.mbt}` and `site/silverfire-cat/` three separate times in one session (Ticks 30, 53, 70).
  - **Fix:** Add a deterministic `sync-ct-receipt` MoonBit/shell target (and promote this exact cross-file SHA-256 check into `libs/warden/checks.mbt`) so regenerating a receipt automatically updates all downstream pinned registries and site bundles in one step.

---

## 2026-12-01T12:42:11Z — Tick 71 (Delta Audit — [HIGH] `05:40` Second CT Receipt Write Re-Staled `silverfire_cat` & `site/silverfire-cat/` Right After `05:38` Sync; All 4 MARS Ledgers Clean!)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and all active packets/briefs remain `CAG_OK`.
- **Delta vs Tick 70:** `HEAD=681227b`, `DIRTY=49` (`+10`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, **`STALE_CODE_PINS=0/118` (`-4`, CLOSED)**, **`STALE_IMPORT_AND_EVIDENCE_PINS=0/52` (`-7`, CLOSED)**, **`SILVERFIRE_CAT_REGISTRY_STALE=2` (NEW `05:40` RACE — ESCALATED HIGH)**, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`39%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — all `4/4` MARS ledgers reached `0` stale (`05:37–05:42`); `selune-ecdsa-prep` final product-page brief refreshed `0m` ago. Zero stalled streams.

### New `HIGH` Escalation (Parent Coordinator Alerted)

1. **[HIGH] Race condition at `05:40`: second regeneration of `ecdsa-native-ct-receipt.json` re-staled `libs/silverfire_cat` & `site/silverfire-cat/` two minutes after their `05:38` sync**
   - **Evidence:** At `05:37–05:38`, `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` and `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` were synced to `934c1e99c664140ed37b696e2931ea5c4d995ac97b9f82e2e0192c18aa60bf81`. At `05:40`, `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` was overwritten again to **`a3858b086e339bbbcbba4a704b26d6ed799b419440434ddf94dd919891623562`** (saturated: `f7ee3fe70bb7962a7a057d58c0315f46579bae4b59489e8eb07aad97ad131025`). `openspec/changes/selune-ecdsa/obligations.mars` (`05:42`) picked up `a3858b08...` (`118/118` code + `52/52` ev pins = `0` stale), leaving `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` and `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` stale on `934c1e99...`.
   - **Fix:** Update `libs/silverfire_cat/{errors_evidence.mbt:990,presets.mbt:817}` from `934c1e99...` to `a3858b086e339bbbcbba4a704b26d6ed799b419440434ddf94dd919891623562` and rebuild `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}` (+ `moon info` on `libs/silverfire_cat`) before cutting the final post-arbitration commit. (4th recurrence — strongly reinforces `SIM-9`.)

---

## 2026-12-01T12:47:10Z — Tick 72 (Delta Audit — [CLOSED] `silverfire_cat` & `site/silverfire-cat/` Synced to `a3858b08...`; Clean Commit `9054821` Cut & Deterministic Gate Recheck Running!)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and all active packets/briefs remain `CAG_OK`.
- **Clean Post-Arbitration Commit Verification:** **PASS** — `HEAD=9054821`, `DIRTY=0`, `WORKTREES=1`, author & committer both `Charles Hoskinson <charles.hoskinson@gmail.com>`, commit message hygiene `CLEAN` (`0` disallowed tokens, `0` co-author trailers).
- **Delta vs Tick 71:** `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, **`SILVERFIRE_CAT_REGISTRY_STALE=0/6` (`-2`, CLOSED)**, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Site Bundle Verification:** **[CLOSED]** `site/silverfire-cat/silverfire_cat_mbt.mjs` (`live_match=2`, `stale_934c=0`), `site/silverfire-cat/atlas-presets.json` (`live_match=1`, `stale_934c=0`), and rendered `ecdsa-assurance-lanes*.png` + `manifest.json` rebuilt cleanly at `05:42–05:43` against live CT receipt digest `a3858b086e339bbbcbba4a704b26d6ed799b419440434ddf94dd919891623562`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3389`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — deterministic `FixThenGateRecheck` executing live on `HEAD=9054821` (`mars1 audit openspec/changes/selune-v030/obligations.mars --fresh --format json` + `quint compile`, `200%` CPU). Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. All `4/4` MARS ledgers, `6/6` `silverfire_cat` registry pins, `site/silverfire-cat/` bundles, and active `.mbti` interfaces are `100%` synchronized on committed `HEAD=9054821`.

---

## 2026-12-01T12:52:22Z — Tick 73 (Delta Audit — [MILESTONE] `sf-crypto-mc-audit-01` Terminal `Accepted(deferred_ids)` Verified on `HEAD=9054821`; Final Site Verification Running)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `/mnt/ai-scratch/selune-crypto-audit/GATE-RECHECK-ACCEPTED.md` (`05:50`, `4390B`) passes `CAG_OK` (with checklist SHA-256 `9100ac5e...`) and `HEAD_MATCH=2` against `905482165103fa2e60cb9898dda784b5980d723c`.
- **Delta vs Tick 72:** `HEAD=9054821`, `DIRTY=1` (`docs/warden/WARDEN-LOG.md` only), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Terminal Audit Closure Verified (`GATE-RECHECK-ACCEPTED.md`, `05:50`):**
  - **`Accepted(deferred_ids)`** on `HEAD=9054821`: all `4/4` arbitrated closure gates (`F-01`, `F-02`, `F-03`, `F-04`) deterministically PASSED (`REPRO_FORMAL_RC=1`, `OMITTED_MANIFEST_RC=1`, `REPRO_MARS_RC=1`, `4/4` MARS `check`/`audit --fresh` `ok:true`, `silverfire_cat` `68/68×4` + `6/6` registry match, `wiki lint` & `sim lint` `0` failures).
- **Liveness:** Active — `site/verify_mbt` JS verification (`pid 40355`, `10.2%` CPU) executing live; monitoring final `v0.3.0` product-page / README / release-notes wave for zero model-name leaks and zero `.py`.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects. Pre-release housekeeping reminders (`IMPROVEMENT` / `SIM-3`): reap the 2 remaining R2/R3 audit scratch archives (`345M`), stop idle static HTTP servers (`pid 3618632`, `pid 1372476`), and trim `/tmp` back under `1 GiB` at session wrap-up.

---

## 2026-12-01T12:57:11Z — Tick 74 (Delta Audit — Quiet; Final `v0.3.0` Silverfire Brand Assets Landing, All Formal & Hygiene Gates Green)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 73:** `HEAD=9054821`, `DIRTY=6` (`+5`: `design/art/silverfire/silverfire-{icon,logo-hero}.png`, `site/assets/silverfire-{icon,logo-hero}.png`, `site/silverfire/assets/`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, external CDN hits `0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `site/verify_mbt` finished cleanly; Silverfire hero & icon brand assets placed (`05:52`), `selune-ecdsa-prep` deliverables log active (`0m`). Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T13:02:09Z — Tick 75 (Delta Audit — Quiet; New `site/silverfire/{index.html,silverfire.css}` Verified Zero Leaks & Zero External CDNs)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 74:** `HEAD=9054821`, `DIRTY=6` (new `site/silverfire/{index.html,silverfire.css}` added inside untracked `site/silverfire/`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, external `<script>`/`<link>`/`@import`/`url()` CDN hits `0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `site/silverfire/index.html` (`06:01`) and `site/silverfire/silverfire.css` (`06:02`) landed cleanly; `selune-ecdsa-prep` deliverables log `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T13:07:10Z — Tick 76 (Delta Audit — Quiet; Full `site/` Cross-Link Integration & `site/silverfire/silverfire.js` Verified Zero Leaks & Zero External CDNs)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 75:** `HEAD=9054821`, `DIRTY=18` (`+12` site integration edits across `site/{index,architecture,verification,mars,tools,selunecraft}.html`, `site/site-manifest.json`, `site/css/site.css`, `site/{ecdsa-lab,cardano-lab,silverfire-cat}/`, and `site/silverfire/silverfire.js`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, external CDN/asset hits `0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `site/` integration edits landed cleanly (`06:02–06:04`), `selune-ecdsa-prep` deliverables log `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T13:12:12Z — Tick 77 (Delta Audit — Quiet; `README.md`, `bin/selune`, `site/silverfire/`, and `RELEASE-NOTES-v0.3.0.md` Verified Zero Leaks & Zero CDNs)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 76:** `HEAD=9054821`, `DIRTY=20` (`+2`: `README.md`, `bin/selune`, plus `06:10` polish to `site/silverfire/index.html`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0` (`README.md`, `bin/selune`, `site/`), `UNTRACKED_ACTIVE_LEAKS=0`, external CDN/asset hits `0`, real co-author trailers `0`.
- **Release-Notes Spot-Check:** `/mnt/ai-scratch/selune-ecdsa-prep/RELEASE-NOTES-v0.3.0.md` (`06:11`, `1m` ago) verified `0` model-name / vendor-name / co-author leaks.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — final `v0.3.0` product-page, `README.md`, `bin/selune`, and release-notes polish wrapping up (`06:10–06:11`). Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T13:17:09Z — Tick 78 (Delta Audit — Quiet; Final `site/silverfire/index.html` Polish Clean, Awaiting Release Commit & `v0.3.0` Tag)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 77:** `HEAD=9054821` (latest tags `v0.2.1`, `v0.2.0`), `DIRTY=20` (`0`; `site/silverfire/index.html` polished `06:16`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, external CDN/asset hits `0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `160M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `site/silverfire/index.html` updated `06:16`, `selune-ecdsa-prep` deliverables log `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

---

## 2026-12-01T13:22:09Z — Tick 79 (Delta Audit — Quiet; Final `site/silverfire/silverfire.css` Visual Polish Clean, All Invariants Green)

- **Permanent Invariant (`CAG-01..CAG-36`):** **PASS** — `docs/crypto-assurance/crypto-hard-gate-checklist.json` validates via `jq` (`36/36` exact), and `GATE-RECHECK-ACCEPTED.md` + all active packets remain `CAG_OK`.
- **Delta vs Tick 78:** `HEAD=9054821` (latest tags `v0.2.1`, `v0.2.0`), `DIRTY=20` (`0`; `site/silverfire/silverfire.css` polished `06:21`), `WORKTREES=1`, `PY_TRACKED=4` / `PY_UNTRACKED_NONIGNORED=0` / `PY_GITIGNORED=46`, `STALE_CODE_PINS=0/118`, `STALE_IMPORT_AND_EVIDENCE_PINS=0/52`, `SILVERFIRE_CAT_REGISTRY_STALE=0/6`, `STALE_MBTI_ACTIVE=0` (`2` pre-existing `libs/mcp/cmd`), `DIFF_ADDED_MODEL_LEAKS=0`, `UNTRACKED_ACTIVE_LEAKS=0`, external CDN/asset hits `0`, real co-author trailers `0`.
- **Host / Disk / Scratch:** disk-governor `level=ok` (`STOP` absent, `free_gib=3390`, `unalloc_gib=3288`, `meta_pct=65%`, `reserve_used=0`); `/mnt/ai-scratch` `13G/32G` (`38%`); `/tmp` `1.1G` (carry-over over `1 GiB` cap); `/dev/shm` `156M`; `huginn` steady (`/` `51%`, `/tmp` `33%`).
- **Liveness:** Active — `site/silverfire/silverfire.css` updated `06:21`, live browser/node verification active (`pid 68404`, `5.7%` CPU), `selune-ecdsa-prep` deliverables log `0m`. Zero stalled streams.
- **Findings:** No new or escalated `CRITICAL`/`HIGH` defects.

## 2026-12-01T15:50:02Z — Tick 81 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`0`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1121 MiB`, `/dev/shm`=`182 MiB`
- **Counts:** critical=`0`, high=`9`, medium=`3`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 5 non-ignored .py file(s): games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py, games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 55 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** spec/SELUNE.mars: requirements=49, witnesses=4, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/ramdisk/obligations.mars: requirements=83, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
5. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations.mars: requirements=37, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
6. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations_v2.mars: requirements=35, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
7. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** games/selunecraft/obligations.mars: requirements=102, witnesses=6, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
8. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** examples/hello-selune/obligations.mars: requirements=3, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
9. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796114542) newer than proofs/crypto/ecdsa_kernels.mbt (mtime=1796098286)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1121 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/server/handlers.mbt (mtime=1795944824) newer than libs/mcp/cmd/server/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/test_stateless/main.mbt (mtime=1795945724) newer than libs/mcp/cmd/test_stateless/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T15:55:02Z — Tick 82 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1121 MiB`, `/dev/shm`=`182 MiB`
- **Counts:** critical=`0`, high=`9`, medium=`3`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 5 non-ignored .py file(s): games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py, games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 55 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** spec/SELUNE.mars: requirements=49, witnesses=4, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/ramdisk/obligations.mars: requirements=83, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
5. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations.mars: requirements=37, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
6. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations_v2.mars: requirements=35, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
7. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** games/selunecraft/obligations.mars: requirements=102, witnesses=6, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
8. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** examples/hello-selune/obligations.mars: requirements=3, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
9. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796114542) newer than proofs/crypto/ecdsa_kernels.mbt (mtime=1796098286)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1121 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/server/handlers.mbt (mtime=1795944824) newer than libs/mcp/cmd/server/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/test_stateless/main.mbt (mtime=1795945724) newer than libs/mcp/cmd/test_stateless/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:02:15Z — Tick 83 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`43`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1121 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`9`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 5 non-ignored .py file(s): games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py, games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 55 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** spec/SELUNE.mars: requirements=49, witnesses=4, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/ramdisk/obligations.mars: requirements=83, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
5. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations.mars: requirements=37, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
6. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations_v2.mars: requirements=35, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
7. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** games/selunecraft/obligations.mars: requirements=102, witnesses=6, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
8. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** examples/hello-selune/obligations.mars: requirements=3, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
9. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796114542) newer than proofs/crypto/ecdsa_kernels.mbt (mtime=1796098286)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1121 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/types.mbt (mtime=1796140891) newer than libs/warden/pkg.generated.mbti (mtime=1796109403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/server/handlers.mbt (mtime=1795944824) newer than libs/mcp/cmd/server/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/test_stateless/main.mbt (mtime=1795945724) newer than libs/mcp/cmd/test_stateless/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:07:24Z — Tick 84 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`74`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`9`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 5 non-ignored .py file(s): games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py, games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** games/selunecraft/obligations.mars: 21/72 stale; first=games/selunecraft/src/formal_kernels/nav_prove.mbt (line 1019, expected=bea2c5c83c30, actual=e3e1b069e687)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** spec/SELUNE.mars: requirements=49, witnesses=4, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
5. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/ramdisk/obligations.mars: requirements=83, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
6. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations.mars: requirements=37, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
7. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** libs/jenevelle/obligations_v2.mars: requirements=35, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
8. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** games/selunecraft/obligations.mars: requirements=102, witnesses=6, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
9. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** examples/hello-selune/obligations.mars: requirements=3, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/report.mbt (mtime=1796141145) newer than libs/warden/pkg.generated.mbti (mtime=1796109403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/server/handlers.mbt (mtime=1795944824) newer than libs/mcp/cmd/server/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/test_stateless/main.mbt (mtime=1795945724) newer than libs/mcp/cmd/test_stateless/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:12:29Z — Tick 85 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`108`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`182 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`8`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 5 non-ignored .py file(s): games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py, games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** games/selunecraft/obligations.mars: 21/72 stale; first=games/selunecraft/src/formal_kernels/nav_prove.mbt (line 1019, expected=bea2c5c83c30, actual=e55c8eb53143)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** games/selunecraft/obligations.mars: requirements=102, witnesses=6, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cells/commands.mbt (mtime=1796141372) newer than libs/cells/pkg.generated.mbti (mtime=1796101317)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796141409) newer than libs/warden/pkg.generated.mbti (mtime=1796109403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/validate/sandbox.mbt (mtime=1796141390) newer than libs/validate/pkg.generated.mbti (mtime=1795919704)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/ramdisk/hybrid_rag.mbt (mtime=1796141463) newer than libs/ramdisk/pkg.generated.mbti (mtime=1796096016)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/adapter/cmd/runner.mbt (mtime=1796141388) newer than libs/adapter/cmd/pkg.generated.mbti (mtime=1795937626)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/server/handlers.mbt (mtime=1795944824) newer than libs/mcp/cmd/server/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/mcp/cmd/test_stateless/main.mbt (mtime=1796141514) newer than libs/mcp/cmd/test_stateless/pkg.generated.mbti (mtime=1795939142)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:17:35Z — Tick 86 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`121`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`182 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-PY-001: Zero-Python repository policy violated**
   - **Evidence:** 4 non-ignored .py file(s): games/selunecraft/tests/live_harness/analyze_pcm.py, games/selunecraft/tests/live_harness/preflight_host.py, games/selunecraft/tests/live_harness/self_test_analyzer.py, games/selunecraft/tests/live_harness/verdict.py
   - **Fix:** Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.
2. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/ramdisk/anti_rot_broker_wbtest.mbt:68 (9 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** games/selunecraft/obligations.mars: 21/73 stale; first=games/selunecraft/src/formal_kernels/nav_prove.mbt (line 1119, expected=bea2c5c83c30, actual=e55c8eb53143)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cells/commands.mbt (mtime=1796141372) newer than libs/cells/pkg.generated.mbti (mtime=1796101317)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/ramdisk/hybrid_rag.mbt (mtime=1796141463) newer than libs/ramdisk/pkg.generated.mbti (mtime=1796096016)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/formal_bridge/runner_native.mbt (mtime=1796141812) newer than libs/formal_bridge/pkg.generated.mbti (mtime=1796127556)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:22:52Z — Tick 87 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`132`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`182 MiB`
- **Counts:** critical=`0`, high=`2`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/ramdisk/anti_rot_broker_wbtest.mbt:68 (9 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** games/selunecraft/obligations.mars: 21/73 stale; first=games/selunecraft/src/formal_kernels/nav_prove.mbt (line 1119, expected=bea2c5c83c30, actual=e55c8eb53143)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T16:27:21Z — Tick 88 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`135`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`1`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/ramdisk/anti_rot_broker_wbtest.mbt:68 (9 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T16:32:41Z — Tick 89 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`145`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 54 file(s); first=libs/ramdisk/anti_rot_broker_wbtest.mbt:68 (9 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 22/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=48679a9e48d3)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142575) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796142692) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/p256.mbt (mtime=1796142700) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/reflow_svg.mbt (mtime=1796142664) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796128994)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:37:35Z — Tick 90 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`147`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 90 file(s); first=libs/mars/src/proof_receipts.mbt:798 (1 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 22/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142964) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796143049) newer than libs/warden/pkg.generated.mbti (mtime=1796141737)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796142920) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/p256.mbt (mtime=1796143035) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/reflow_svg.mbt (mtime=1796142664) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796128994)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:37:35Z — Tick 91 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`147`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`2`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 55 file(s); first=libs/validate/cmd/test_escape.mbt:291 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 22/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796143049) newer than libs/warden/pkg.generated.mbti (mtime=1796141737)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796142920) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/p256.mbt (mtime=1796143035) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/reflow_svg.mbt (mtime=1796142664) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796128994)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:42:24Z — Tick 92 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`158`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 20 file(s): README.md:877 (1 hit(s)), CONTRIBUTING.md:41 (1 hit(s)), games/selunecraft/web/main.js:2137 (1 hit(s)), games/selunecraft/src/web/save.mbt:1764 (1 hit(s)), games/selunecraft/src/web/bridge.mbt:6195 (1 hit(s)), openspec/changes/selune-v030/GOALS.json:13 (5 hit(s)), games/selunecraft/src/web/bridge_wbtest.mbt:942 (1 hit(s)), games/selunecraft/src/web/browser_host.mbt:2578 (1 hit(s)), openspec/changes/selune-v030/audit-sol-r2.md:31 (1 hit(s)), openspec/changes/selune-v030/PLAN-15-CELLS.md:10 (3 hit(s)), openspec/changes/selune-v030/audit-fable-r3.md:5 (2 hit(s)), docs/audit-governance/graphify-out/graph.json:231 (2 hit(s)), openspec/changes/selune-v030/audit-fable-r1.md:258 (1 hit(s)), openspec/changes/selune-v030/obligations.mars:1951 (1 hit(s)), games/selunecraft/src/web/world_store_idb_wbtest.mbt:1834 (2 hit(s)), openspec/changes/selune-v030/selune-v030-kg-ontology.json:134 (16 hit(s)), openspec/changes/selune-v030/references/SOL-MULTITENANT-CA-DESIGN.md:5 (2 hit(s)), openspec/changes/selune-v030/references/FIELD-OBSERVATIONS-20261129.md:7 (5 hit(s)), openspec/changes/selune-v030/specs/dreamscape-certificate-authority/spec.md:137 (1 hit(s)), openspec/changes/selune-ramdisk-context/specs/k15-orchestration-and-context/spec.md:205 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 31/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142964) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796143060) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_p256.mbt (mtime=1796143341) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/presets.mbt (mtime=1796143190) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796128994)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:47:31Z — Tick 93 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`171`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 12 file(s): README.md:877 (1 hit(s)), openspec/changes/selune-v030/GOALS.json:13 (5 hit(s)), openspec/changes/selune-v030/audit-sol-r2.md:31 (1 hit(s)), openspec/changes/selune-v030/PLAN-15-CELLS.md:10 (3 hit(s)), openspec/changes/selune-v030/audit-fable-r3.md:5 (2 hit(s)), openspec/changes/selune-v030/audit-fable-r1.md:258 (1 hit(s)), openspec/changes/selune-v030/obligations.mars:1951 (1 hit(s)), openspec/changes/selune-v030/selune-v030-kg-ontology.json:134 (16 hit(s)), openspec/changes/selune-v030/references/SOL-MULTITENANT-CA-DESIGN.md:5 (2 hit(s)), openspec/changes/selune-v030/references/FIELD-OBSERVATIONS-20261129.md:7 (5 hit(s)), openspec/changes/selune-v030/specs/dreamscape-certificate-authority/spec.md:137 (1 hit(s)), openspec/changes/selune-ramdisk-context/specs/k15-orchestration-and-context/spec.md:205 (2 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** games/selunecraft/obligations.mars: 9/73 stale; first=games/selunecraft/src/web/bridge.mbt (line 1120, expected=5a1149607192, actual=321bfdfbdd25)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 31/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142964) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/presets.mbt (mtime=1796143190) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796128994)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T16:52:29Z — Tick 94 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`185`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 1 file(s): README.md:877 (1 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 31/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142964) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T16:58:25Z — Tick 95 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`185`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 1 file(s): README.md:877 (1 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 31/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796142964) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T17:03:26Z — Tick 96 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`186`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 1 file(s): README.md:877 (1 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 31/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=c1f341c05597)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796143820)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T17:08:25Z — Tick 97 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`205`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 34/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
3. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796144633) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/receipt.mbt (mtime=1796144740) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796102258)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/journal.mbt (mtime=1796144875) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796143820)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt_web/kernel.mbt (mtime=1796144700) newer than libs/silverfire_mt_web/pkg.generated.mbti (mtime=1796115588)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T17:13:29Z — Tick 98 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`224`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`5`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 34/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 1/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=92e4901f7302)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796144633) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796145169) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796143820)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_ledger/types.mbt (mtime=1796145020) newer than libs/cardano_ledger/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796145206) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt_web/kernel.mbt (mtime=1796144700) newer than libs/silverfire_mt_web/pkg.generated.mbti (mtime=1796115588)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T17:18:28Z — Tick 99 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`238`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`5`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 34/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 1/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=3cbb2af367ce)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796144633) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796145438) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796143820)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_ledger/types.mbt (mtime=1796145020) newer than libs/cardano_ledger/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796145232) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796142146)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt_web/kernel.mbt (mtime=1796144700) newer than libs/silverfire_mt_web/pkg.generated.mbti (mtime=1796115588)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T17:23:35Z — Tick 100 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`250`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 36/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=be5ae8b532f8)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796144633) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796145779) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796145027)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T17:28:33Z — Tick 101 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`254`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 36/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=be5ae8b532f8)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796144604) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796144633) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796141163)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T17:36:22Z — Tick 102 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`263`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 42/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=be5ae8b532f8)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T17:48:14Z — Tick 103 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`269`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 42/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=778bee7e9dff)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=be5ae8b532f8)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T17:56:28Z — Tick 104 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`273`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=9aff4db60826)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=e3867a53fa04)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/receipt.mbt (mtime=1796147695) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796145847)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T18:02:37Z — Tick 105 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`284`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=9aff4db60826)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/journal.mbt (mtime=1796148085) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796147681)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/vault_native.mbt (mtime=1796148151) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796147681)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt_web/kernel.mbt (mtime=1796147820) newer than libs/silverfire_mt_web/pkg.generated.mbti (mtime=1796145680)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T18:07:39Z — Tick 106 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`286`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=9aff4db60826)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:12:43Z — Tick 107 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`288`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-ATTR-002: Disallowed model/brand attribution tokens detected across repository files**
   - **Evidence:** 1 file(s): libs/crypto_ecdsa/sign_native_wbtest.mbt:2616 (1 hit(s))
   - **Fix:** Scrub model/brand seat tokens into neutral engineering role IDs before commit.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=9aff4db60826)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:22:43Z — Tick 108 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`288`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796149270) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796148801)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T18:29:45Z — Tick 109 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`293`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror older than implementation source**
   - **Evidence:** libs/crypto_field/fe9.mbt (mtime=1796147571) newer than proofs/crypto/mont_fe9_kernels.mbt (mtime=1796146910)
   - **Fix:** Update proof kernels in proofs/ to match modified implementation or import proved kernels directly.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:34:51Z — Tick 110 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`296`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:39:43Z — Tick 111 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`298`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`185 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:44:58Z — Tick 112 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`298`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:53:38Z — Tick 113 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`305`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 46/54 stale; first=libs/crypto_field/secp256k1.mbt (line 393, expected=1d52a07a7a23, actual=58a498c8ca52)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/57 stale; first=libs/cardano_ledger/types.mbt (line 825, expected=114a3e7bc754, actual=0acbd9360869)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale MARS code_pin SHA-256 digest**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/2 stale; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=d2625b7bdef1, actual=4b61d58818fc)
   - **Fix:** Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T18:58:31Z — Tick 114 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`310`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T19:03:34Z — Tick 115 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`313`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T19:08:29Z — Tick 116 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`313`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T19:14:12Z — Tick 117 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`220af05`, dirty=`313`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`186 MiB`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T19:25:56Z — Tick 118 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`0`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`191 MiB`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:01:02Z — Tick 119 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`137`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1124 MiB`, `/dev/shm`=`191 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=a0f041efcebf)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:05:53Z — Tick 120 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`144`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1124 MiB`, `/dev/shm`=`191 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-CAG-004: Unchecked raw FixedArray or .unsafe_get/.unsafe_set exposed in public crypto API**
   - **Evidence:** libs/crypto_ffi/vault_handle.mbt: 2 violation(s); first=line 400 (`VaultHandleSecp256k1::read_u64_le4`): pub fn accepts raw FixedArray limb parameter without length validation or opaque wrapper
   - **Fix:** Wrap fixed-size limb arrays in an opaque struct with priv fields (like Fe9/Fe9Table) and enforce bounds validation at every public entrypoint.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:10:57Z — Tick 121 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`165`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1124 MiB`, `/dev/shm`=`183 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:16:10Z — Tick 122 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`175`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1124 MiB`, `/dev/shm`=`187 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:21:24Z — Tick 123 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`191`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`187 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:26:11Z — Tick 124 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`191`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:31:09Z — Tick 125 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`191`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:36:16Z — Tick 126 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`191`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:41:11Z — Tick 127 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`465e952`, dirty=`191`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`313/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`4`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
5. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T20:46:10Z — Tick 128 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`6`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`304/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 9/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=c9bfc5a69b6d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T20:51:12Z — Tick 129 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`9`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`304/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`3`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 9/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=c9bfc5a69b6d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/ecrecover.mbt (mtime=1796158194) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796157748)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T20:56:23Z — Tick 130 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`26`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`304/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 9/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=c9bfc5a69b6d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/ecrecover.mbt (mtime=1796158194) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796157748)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_cek/parser_pretty.mbt (mtime=1796158561) newer than libs/cardano_cek/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/journal.mbt (mtime=1796158571) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796156465)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T21:00:46Z — Tick 131 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`38`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1124 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`304/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 49/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 9/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=c9bfc5a69b6d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1124 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_cek/builtins.mbt (mtime=1796158798) newer than libs/cardano_cek/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/ecrecover.mbt (mtime=1796158194) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796157748)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T21:05:40Z — Tick 132 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`50`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`295/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`6`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 55/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 12/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=c9bfc5a69b6d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796159130) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796157748)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_cek/machine.mbt (mtime=1796159014) newer than libs/cardano_cek/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_ledger/codec.mbt (mtime=1796159137) newer than libs/cardano_ledger/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_cek/cmd/conformance/main.mbt (mtime=1796159006) newer than libs/cardano_cek/cmd/conformance/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T21:12:13Z — Tick 133 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`61`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`295/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 55/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 12/80 stale/invalid; first=libs/cardano_ledger/utxo.mbt (line 487, expected=02436ea3d9bc, actual=4ca3f970c6a0)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_secp256k1.mbt (mtime=1796157827) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_ledger/conway_multicore.mbt (mtime=1796159314) newer than libs/cardano_ledger/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/cardano_cek/cmd/conformance/main.mbt (mtime=1796159006) newer than libs/cardano_cek/cmd/conformance/pkg.generated.mbti (mtime=1796157722)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T21:15:38Z — Tick 134 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`69`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`292/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 13/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 57/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T21:20:37Z — Tick 135 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`69`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`292/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 13/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 57/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T21:25:36Z — Tick 136 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`71`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`189 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`292/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 13/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 57/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796160106) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796159933)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T21:30:36Z — Tick 137 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`04d164a`, dirty=`71`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`189 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`292/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 13/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 57/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T21:36:05Z — Tick 138 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1e4ffd`, dirty=`0`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`189 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`292/373`, mirror SHA-256 parity=`2/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 13/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 57/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=3cb0bfa6b1fd)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 9/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 2/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=c6bdd5a535d8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/fe9.mbt actual=9181bdc7e37b != pinned=b8940c31833c (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=release-manifest.json)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T21:45:48Z — Tick 139 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1e4ffd`, dirty=`27`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`270/373`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 14/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 65/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=466310566b1f)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** spec/SELUNE.mars: 1/18 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json (line 688, expected=af960ff4b2a9, actual=0ed03c96c585)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 14/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 9/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=88491915a3f8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:07:07Z — Tick 140 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`2`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`189 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`268/373`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`5`, medium=`7`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 14/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=9c384e81133d, actual=2e0f96d44701)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 67/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=466310566b1f)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** spec/SELUNE.mars: 1/18 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json (line 688, expected=af960ff4b2a9, actual=0ed03c96c585)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 14/15 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 198, expected=4b61d58818fc, actual=f5b3a67c78e4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 9/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=255cc642130c, actual=88491915a3f8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_core/ct.mbt (mtime=1796162796) newer than libs/crypto_core/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796162798) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_codec/ecdsa_sig.mbt (mtime=1796162498) newer than libs/crypto_codec/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/secp256k1.mbt (mtime=1796162799) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/protocol_vocab/ecdsa_pipeline.mbt (mtime=1796162795) newer than libs/protocol_vocab/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796162497) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796160624)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-01T22:12:13Z — Tick 141 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`16`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`317/384`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`1`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 67/85 stale/invalid; first=spec/ecdsa_algebra_proofs.lean (line 4, expected=eb839169d296, actual=466310566b1f)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:17:08Z — Tick 142 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`189 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`338/390`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`1`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 52/91 stale/invalid; first=libs/crypto_field/secp256k1.mbt (line 702, expected=58a498c8ca52, actual=ca46e590cebf)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:22:27Z — Tick 143 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`422/423`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`1`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-001: Missing file referenced by MARS SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 1/124 missing; first=openspec/changes/selune-ecdsa/ file  (line 1195)
   - **Fix:** Restore the missing source or receipt file and re-run ./bin/selune mars check --fresh.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:27:23Z — Tick 144 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`24`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`25/25`, MARS 64-hex pins matched=`423/423`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:32:08Z — Tick 145 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`34`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1135 MiB`, `/dev/shm`=`190 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`423/423`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:40:02Z — Tick 146 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`34`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1147 MiB`, `/dev/shm`=`219 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1147 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:49:57Z — Tick 147 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`35`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1139 MiB`, `/dev/shm`=`203 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1139 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T22:55:09Z — Tick 148 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`35`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1140 MiB`, `/dev/shm`=`191 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1140 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:00:04Z — Tick 149 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`35`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:05:06Z — Tick 150 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`35`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:10:01Z — Tick 151 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:14:58Z — Tick 152 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:20:00Z — Tick 153 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`192 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:25:07Z — Tick 154 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:30:11Z — Tick 155 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:35:28Z — Tick 156 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:40:00Z — Tick 157 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bf3f949`, dirty=`39`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1184 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1184 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:45:01Z — Tick 158 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`3`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:50:06Z — Tick 159 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`14`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-01T23:55:02Z — Tick 160 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:00:04Z — Tick 161 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:05:06Z — Tick 162 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:10:08Z — Tick 163 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`181 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`424/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:15:04Z — Tick 164 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`22`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`181 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`419/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`2`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=2e0f96d44701, actual=df13bbee2681)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 4/125 stale/invalid; first=spec/SilverfireFieldBVStatements.lean (line 5, expected=9871a739a7b7, actual=1cf054bba2cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:20:02Z — Tick 165 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`25`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`181 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`418/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=2e0f96d44701, actual=df13bbee2681)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 5/125 stale/invalid; first=spec/SilverfireFieldBVStatements.lean (line 5, expected=9871a739a7b7, actual=1cf054bba2cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: requirements=51, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:25:05Z — Tick 166 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`25`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`418/424`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-cardano-ledger/obligations.mars: 1/80 stale/invalid; first=spec/ProofAudit.lean (line 5, expected=2e0f96d44701, actual=df13bbee2681)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 5/125 stale/invalid; first=spec/SilverfireFieldBVStatements.lean (line 5, expected=9871a739a7b7, actual=1cf054bba2cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: requirements=51, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:30:06Z — Tick 167 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`29`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`185 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`553/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`2`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 1/125 stale/invalid; first=spec/receipts/lean-build-receipt.json (line 1606, expected=fd31b0f33381, actual=565698bf3527)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 3/133 stale/invalid; first=spec/wasm_signing_algebra_proofs.lean (line 4, expected=6ce19154174a, actual=3fb7c98e721c)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:36:36Z — Tick 168 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`29`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`184 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:40:03Z — Tick 169 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`182 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:45:09Z — Tick 170 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:50:16Z — Tick 171 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`182 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T00:55:22Z — Tick 172 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T01:00:35Z — Tick 173 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T01:05:24Z — Tick 174 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`557/557`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T01:10:27Z — Tick 175 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`182 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`558/558`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T01:15:22Z — Tick 176 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`f0726b1`, dirty=`30`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`32%`, `/tmp`=`1136 MiB`, `/dev/shm`=`186 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`558/558`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1136 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T04:59:40Z — Tick 177 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9e25bf3`, dirty=`56`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`35%`, `/tmp`=`1135 MiB`, `/dev/shm`=`188 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`558/558`, mirror SHA-256 parity=`3/3`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1135 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

### Selûne Improvements Backlog (Overnight v0.3.1 Running Seed — initialized Tick 177)

- **IMP-01 (Build / MoonBit C-Header Incremental Tracking):** Incremental `moon` builds do not automatically invalidate `libs/crypto_ffi/csrc/mbcrypto.c` objects when `#include`d headers (`mbcrypto.h`, `mbcrypto_build_stamp.h`) change; enforce `-MMD`/header-stamp invalidation in `libs/crypto_ffi/csrc/Makefile` and `bin/selune`, and track an upstream `moon` C-dep tracking fix.
- **IMP-02 (CI / Ubuntu x86-64 Cold Runner Hardening):** Cold Ubuntu x86-64 CI runs surfaced five recurring gaps — Veil cold setup lock races, `GIT_NO_LAZY_FETCH` interference with Lake/Veil fetches, `bwrap` `/lib64` binds, GCC 15 wrapper flags, and 16 GiB runner OOM on unbounded Lean 4 builds; consolidate into a deterministic CI preflight + serialized Veil cache + bounded Lean parallelism.
- **IMP-03 (Tooling / `vault` ARM64 Keyring Syscalls):** Linux `aarch64` keyring syscall support in `vault` is needed so secret-backed verification lanes (e.g., cross-browser / cloud test providers) execute non-interactively under `vault run`.
- **IMP-04 (Cross-Browser / BrowserStack & Safari Wasm Signer Matrix):** Capture Safari/WebKit and BrowserStack quirks around OPFS WAL persistence, Worker isolation, COOP/COEP headers, WebAuthn PRF fallbacks, and Wasm linear-memory timing variance as repeatable conformance checks.
- **IMP-05 (Performance / Hillclimb & Verification Bottlenecks):** Profile wall-clock bottlenecks across CBMC + Bitwuzla, CT assembly/dudect checks, Tribble fuzzing, `quint` mutant campaigns (20k vs 2k sample budgets), Playwright E2E, and `mars check --fresh --exercise` to tighten overnight hillclimb turnaround without weakening gates.
- **IMP-06 (Workflow / Atomic Receipt-Regen + MARS Re-Pin Guard):** Regenerating JSON receipts (`quint_custody_receipt.json`, `playwright_e2e_receipt.json`, `scoped_timing_receipt.json`) after editing `obligations.mars` repeatedly caused 1-pin `WD-MARS-002` drift; add a single atomic `bin/selune` verify-and-pin target that updates receipts, refreshes pins, and runs `warden gate`.

## 2026-12-02T05:04:19Z — Tick 178 (Overnight Delta)

- **State:** `HEAD=9e25bf3`, `dirty=62` (+6: `examples/oracles/ecdsa/bench/*`), `WT=1`, `gate_pass=true` (`0C/0H/1M`, `558/558` MARS, `36/36` CAG, `31/31` receipts, `3/3` mirrors; only `[MEDIUM] WD-HOST-TMP` `/tmp 1135 MiB`). Active: `cbmc --sat-solver cadical` on `tools/cbmc/harness_mbcrypto_arena.c`; `selune-libsecp-bench`, `sf01-sol-audit`, `selune-browserstack`, `selune-cbmc` active in `/mnt/ai-scratch` (`39%`, `13G/32G`).
- **Backlog Delta (`IMP-07` — Multi-Round Tmpfs Scratch Retention Cap):** `/mnt/ai-scratch` rose `36% -> 39%` (`13G/32G`) across 9 concurrent scratch dirs (`selune-v031-*`, `selune-cbmc`, `selune-browserstack`, `sf01-*`, `selune-libsecp-bench`); add automated round-end scratch archival/pruning in `bin/selune` so overnight hillclimb runs stay well below the 80% tmpfs fallback threshold.

## 2026-12-02T05:14:25Z — Tick 179 (Overnight Delta)

- **State:** `HEAD=9e25bf3`, `dirty=62`, `WT=1`, `gate_pass=true` (`0C/0H/1M`, `558/558` MARS, `36/36` CAG, `31/31` receipts, `3/3` mirrors; ALL zero-tolerance `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1135 MiB`). Active edit: `libs/crypto_ffi/csrc/mbcrypto.h` (`22:14:23`, Cell 10 closing CT R1 findings). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.8 GiB`, `/mnt/ai-scratch 36%`).
- **Backlog Delta (CT R1 Hardening):**
  - **`IMP-08` (CT / Ban Secret-Dependent Post-Window Fallback Loops):** Enforce static + review gates forbidding secret-dependent fallback or retry loops after fixed-iteration constant-time windows across `libs/crypto_*` and `libs/crypto_ffi/csrc/`.
  - **`IMP-09` (CT / Require All 3 Compiler & IR Lowering Lanes):** Gate CT release sign-off on all three independent lowering lanes (LLVM-IR CT, native `objdump` audit, and Wasm/WAT CT) rather than accepting any single-lane pass.
  - **`IMP-10` (CT / Expand Disassembly Audit for `bc.*` & `loop*` Opcodes):** Extend `libs/silverfire_ct/objdump_audit.mbt` and `libs/crypto_ffi/csrc/check_ct_asm.sh` to flag ARM64 `bc.*` hinted conditional branches and x86-64 `loop`/`loope`/`loopne` branch instructions.

## 2026-12-02T05:24:27Z — Tick 180 (Overnight Delta)

- **State:** `HEAD=9e25bf3`, `dirty=63`, `WT=1`, `gate_pass=false` (`0C/3H/4M`, ALL transient mid-edit from Cell 10; ALL zero-tolerance `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`). Transient findings: `545/558` MARS (`WD-MARS-002`: `selune-ecdsa` 4/126, `selune-wasm-signing` 8/133, `multicore` 1/26), `WD-MBTI-001` (3 pkgs: `warden`, `crypto_field`, `silverfire_ct` pending `moon info`), `[MEDIUM] WD-HOST-TMP` (`/tmp 1135 MiB`). Active: Cell 10 rebuilding `sfmt_bench` saturated CT driver (`moon build --frozen --release --target native`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.3 GiB`, `/mnt/ai-scratch 36%`).
- **Backlog Delta (BrowserStack Safari/iOS WebKit):**
  - **`IMP-11` (Cross-Browser / Safari & iOS `window.originAgentCluster` Null/Undefined):** Safari/iOS WebKit returns `null`/`undefined` for `window.originAgentCluster`; guard origin-isolation diagnostics in `bindings/wasm-signer` so WebKit browsers degrade cleanly using `crossOriginIsolated` + Worker isolation checks without false-negative failures.
  - **`IMP-12` (Performance / Eliminate `Cache-Control: no-store` Worker Refetch Penalty):** Serving Worker JS/Wasm modules with `Cache-Control: no-store` incurs `180-460 ms` extra RTT on remote BrowserStack E2E runs; ship content-hashed immutable static code assets + transfer pre-compiled `WebAssembly.Module` handles to workers while keeping dynamic state/nonces uncached.

## 2026-12-02T05:34:25Z — Tick 181 (Overnight Delta — Escalation)

- **State:** `HEAD=9e25bf3`, `dirty=63`, `WT=1`, `gate_pass=false` (`0C/1H/5M`, ALL zero-tolerance `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`). MARS pins `557/558` (up from `545/558`).
- **Open Escalation (`[HIGH] WD-MARS-002`):** `openspec/changes/selune-wasm-signing/obligations.mars:1038` missed re-pin for `libs/crypto_wasm_signer/dist/compile_fail_receipt.json` (`expected=1ad04f51035d`, `actual=5e17cd86a1a4`); also `4x [MEDIUM] WD-MBTI-001` (`libs/{warden,crypto_field,silverfire_ct,silverfire_cat}`) need `moon info` + `[MEDIUM] WD-HOST-TMP` (`/tmp 1135 MiB`). Reinforces `IMP-06` (second single-receipt pin miss tonight). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T05:44:51Z — Tick 182 (Overnight Checkpoint `366efc5`)

- **State:** `HEAD=366efc5` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=0` (pre-log), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`558/558` MARS**, `36/36` CAG, `31/31` receipts, `3/3` mirrors; `WD-MARS-002` and `4x WD-MBTI-001` cleared; ALL zero-tolerance `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1138 MiB`). Active phase: Cell 11 Jasmin docs ingestion (`docs/jasmin-crypto/`), Cell 14 `llm-wiki/` seeding, Round-2 SF-01 verification audit. Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.3 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T05:53:25Z — Tick 183 (Overnight Delta)

- **State:** `HEAD=366efc5`, `dirty=6` (`WARDEN-LOG.md` + 5 Cell 14 `llm-wiki/wiki/*` files), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`558/558` MARS**, `36/36` CAG, `31/31` receipts, `3/3` mirrors; ALL zero-tolerance `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1138 MiB`). Milestones: Round-2 SF-01 verification audit returned `ACCEPT` on `366efc5`; Cell 14 `llm-wiki/` seed landed lint-clean; Cells 11-13 active on Jasmin docs/KG/install/profile. Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.6 GiB`, `/mnt/ai-scratch 38%`).

## 2026-12-02T06:03:20Z — Tick 184 (Overnight Delta)

- **State:** `HEAD=366efc5`, `dirty=7` (+`docs/jasmin-crypto/` at `23:00:12`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`558/558` MARS**, `36/36` CAG, `31/31` receipts, `3/3` mirrors; ALL zero-tolerance `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Cell 11 `docs/jasmin-crypto/` passed hygiene/zero-Python/attribution checks; Hillclimb cells R1/R2/R8 active (no repo drift yet). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T06:13:44Z — Tick 185 (Overnight Delta)

- **State:** `HEAD=366efc5`, `dirty=7` (updated `llm-wiki/wiki/{log.md,syntheses/v031-readme-and-silverfire-page-plan.md}` at `23:05`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`558/558` MARS**, `36/36` CAG, `31/31` receipts, `3/3` mirrors; ALL zero-tolerance `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Dual-seat Jasmin architecture drafting + Hillclimb R1/R2/R8 active (0 stalls). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T06:23:24Z — Tick 186 (Overnight Delta — Hillclimb Active)

- **State:** `HEAD=366efc5`, `dirty=23` (Hillclimb R1/R2/R8 actively editing `libs/crypto_{field,ffi,codec,custody}`), `WT=1`, `gate_pass=false` (`0C/3H/3M`, ALL transient mid-edit; ALL zero-tolerance `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MARS-001/003=0`).
- **Sync Heads-Up:** `542/558` MARS (`WD-MARS-002`: `selune-ecdsa` 15/126, `multicore` 1/26), **`WD-DRIFT-001`** on `libs/crypto_field/fe9.mbt` (`actual=7e7b1e2bb0dd != pinned=9181bdc7e37b`, mirror `proofs/crypto/mont_fe9_kernels.mbt` / `release-manifest.json`, `2/3` parity — remember to sync proof mirror + `moon prove` + manifest after Hillclimb), `2x WD-MBTI-001` (`crypto_field`, `crypto_custody`), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.1 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T06:33:32Z — Tick 187 (Overnight Delta — New `WD-MARS-003` Catch)

- **State:** `HEAD=366efc5`, `dirty=33` (Hillclimb R1-R4/R8 + Jasmin spec active), `WT=1`, `gate_pass=false` (`0C/4H/4M`; ALL zero-tolerance `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MARS-001=0`).
- **NEW Escalation (`[HIGH] WD-MARS-003`):** Newly staged `openspec/changes/selune-jasmin-silverfire/obligations.mars` has `requirements=35, witnesses=0, drop=0` — add explicit `witness` and `drop` non-vacuity/negative-control obligations before commit. Transient Hillclimb drift: `539/558` MARS (`ecdsa` 18/126, `multicore` 1/26), `WD-DRIFT-001` (`libs/crypto_field/fe9.mbt` `2/3` mirror parity), `3x WD-MBTI-001` (`crypto_field`/`crypto_custody`/`crypto_curve`), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 67.1 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T06:43:26Z — Tick 188 (Overnight Delta)

- **State:** `HEAD=366efc5`, `dirty=35` (+`libs/crypto_jasmin/` clean of hygiene/Python/attribution; R2/R3/R4 active; R4 running `cbmc --bitwuzla` on `libs/crypto_jasmin/csrc/cbmc_harness_p256_field.c`), `WT=1`, `gate_pass=false` (`0C/4H/4M`; ALL zero-tolerance `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MARS-001=0`).
- **Open/Transient:** `[HIGH] WD-MARS-003` still open on `openspec/changes/selune-jasmin-silverfire/obligations.mars` (`witnesses=0, drop=0`); transient Hillclimb drift: `537/558` MARS (`ecdsa` 20/126, `multicore` 1/26), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MBTI-001` (`crypto_{field,curve,custody}`), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`).
- **Backlog Delta (`IMP-13` — Memory-Capped CBMC/Bitwuzla Solver Wrapper):** Provide a `bin/selune` helper wrapping `cbmc --bitwuzla` / SMT solver invocations in `systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G` so worst-case bit-blasting queries cannot exhaust unified RAM/GPU memory. Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.6 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T06:53:33Z — Tick 189 (Overnight Delta — Wave H1 `80fd752`)

- **State:** `HEAD=80fd752` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=7` (`llm-wiki/`, `libs/crypto_jasmin/`, `WARDEN-LOG.md`), `WT=1`, `gate_pass=false` (`0C/4H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Closure List (carried across H1 -> H2 sync):** `WD-MARS-003` (`selune-jasmin-silverfire/obligations.mars`, `witnesses=0, drop=0`), `WD-DRIFT-001` (`libs/crypto_field/fe9.mbt` `2/3` mirrors -> sync `proofs/crypto/mont_fe9_kernels.mbt` + `release-manifest.json`), `2x WD-MARS-002` (`537/558` pins: `selune-ecdsa` 20/126, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.4 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:04:33Z — Tick 190 (Overnight Delta — Wave H2 Active)

- **State:** `HEAD=80fd752`, `dirty=8` (+`libs/crypto_wasm_signer/blinding.mbt` at `00:04:10`; R4 landed 14/14 Jasmin DOIT/SCT/safety + 1,936/1,936 CBMC; R3/R6/R7 active), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire`, `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`531/558` MARS: `ecdsa` 20/126, `wasm-signing` 6/133 transient, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:13:32Z — Tick 191 (Overnight Delta — Wave H2 R5/R6/R7)

- **State:** `HEAD=80fd752`, `dirty=20` (R3/R4 landed cleanly; R7 actively editing `bindings/wasm-signer/src/{signing_worker,signing_core,wasm_loader,types}.mjs` at `00:13`; `llm-wiki/` updated `00:11`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire`, `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`519/558`: `ecdsa` 20/126, `wasm-signing` 18/133 transient R3/R7, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:23:42Z — Tick 192 (Overnight Delta — R7 Landed)

- **State:** `HEAD=80fd752`, `dirty=26` (R7 landed `bindings/wasm-signer/{src,server,test,dist}` + refreshed E2E/timing receipts at `00:16`, `llm-wiki/` updated `00:20`; R5/R6 & BrowserStack 6-device rerun active), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire`, `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`508/558`: `ecdsa` 20/126, `wasm-signing` 29/133 R3/R7, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.1 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:33:33Z — Tick 193 (Overnight Heartbeat)

- **State:** `HEAD=80fd752`, `dirty=26` (steady vs Tick 192; BrowserStack Post-R7 matrix running `run_matrix_r7.mjs`, R5/R6 active), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:43:35Z — Tick 194 (Overnight Delta — BrowserStack Post-R7 Receipts Landed)

- **State:** `HEAD=80fd752`, `dirty=27` (+`openspec/changes/selune-wasm-signing/receipts/` at `00:37:43` from BrowserStack Post-R7 rerun, zero hygiene/attribution/Python/MBTI defects; R5/R6 active), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.0 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T07:53:33Z — Tick 195 (Overnight Delta — R7 Committed `c497828`)

- **State:** `HEAD=c497828` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=7` (`libs/crypto_jasmin/` active at `00:53:09`, `llm-wiki/` updated `00:45`; `jasmin-checksafety --arch=x86-64` running `02:09` on `jazz/x86_64/secp256k1_point_ct.jazz`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire` `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`508/558` MARS: `ecdsa` 20/126, `wasm-signing` 29/133, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:03:36Z — Tick 196 (Overnight Heartbeat)

- **State:** `HEAD=c497828`, `dirty=7` (steady vs Tick 195; `jasmin-checksafety` exited cleanly, R5/R6 finalizing in `libs/crypto_jasmin/`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:13:29Z — Tick 197 (Overnight Delta — Jasmin R5/R6 Compiling)

- **State:** `HEAD=c497828`, `dirty=7` (R5/R6 actively compiling inside `libs/crypto_jasmin/`: `p256_point_ct.s`, `sf_precomp_p256.h`, `p256_point_pub.jazz`, `secp256k1_point_pub.{jazz,s}` through `01:13:23`, zero stalls), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:24:05Z — Tick 198 (Overnight Delta — Jasmin R5/R6 Finalizing)

- **State:** `HEAD=c497828`, `dirty=7` (R5/R6 actively regenerating `libs/crypto_jasmin/gen/x86_64/{p256_point_ct.s,p256_point_pub.s,secp256k1_point_pub.s}` through `01:23:58`, zero stalls), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.6 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:33:26Z — Tick 199 (Overnight Heartbeat — Jasmin R5/R6 Active)

- **State:** `HEAD=c497828`, `dirty=7` (R5/R6 freshly compiled `secp256k1_point_pub.s` `01:33:04` & `p256_point_pub.s` `01:33:23`, zero stalls), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:43:32Z — Tick 200 (Overnight Delta — Jasmin R5/R6 C & CBMC Harnesses)

- **State:** `HEAD=c497828`, `dirty=7` (R5/R6 advanced to `secp256k1_point_{ct,pub}.s`, `test_p256_point.c`, and `cbmc_harness_p256_point.c` at `01:43:31`, zero stalls), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T08:54:00Z — Tick 201 (Overnight Delta — R6 Landed, R5 Running CBMC)

- **State:** `HEAD=c497828`, `dirty=7` (R6 landed cleanly beating OpenSSL 3.6.5 on both hosts; R5 running `cbmc --bitwuzla` on `libs/crypto_jasmin/csrc/cbmc_harness_k1_point.c`, `00:10`, zero stalls), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:03:34Z — Tick 202 (Overnight Delta — R3-R6 Committed `685755b`)

- **State:** `HEAD=685755b` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=6` (`llm-wiki/` + `WARDEN-LOG.md`; Wave H3-Wire ramping up on `libs/crypto_jasmin/` -> `libs/crypto_{curve,ffi}/`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:13:25Z — Tick 203 (Overnight Heartbeat)

- **State:** `HEAD=685755b`, `dirty=6` (steady vs Tick 202; Wave H3-Wire not yet touching local repo files), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `508/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:23:31Z — Tick 204 (Overnight Delta — Wave H3-Wire Active)

- **State:** `HEAD=685755b`, `dirty=39` (Wave H3-Wire actively writing `libs/crypto_ffi/{moon.pkg,mbcrypto_stub.c,sfj_ct_*,csrc/mbcrypto.{c,h}}` at `02:23:29`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire` `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`499/558` MARS: `ecdsa` 29/126 transient H3-Wire, `wasm-signing` 29/133, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:33:40Z — Tick 205 (Overnight Delta — Wave H3-Wire Integration)

- **State:** `HEAD=685755b`, `dirty=59` (Wave H3-Wire wired through `libs/crypto_ecdsa/{sign,verify,vault_native,ecdsa_vault_stub.c}` and `examples/oracles/ecdsa/bench/mbt/native_runner/*` at `02:33:13`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **Pre-Freeze Queue:** `WD-MARS-003` (`selune-jasmin-silverfire` `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`486/558` MARS: `ecdsa` 40/126, `wasm-signing` 31/133, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:43:30Z — Tick 206 (Overnight Delta — Wave H3-Wire Dual-Host Gates)

- **State:** `HEAD=685755b`, `dirty=61` (+`libs/crypto_jasmin/{Makefile,gen/JASMIN-MANIFEST.json}` `02:38`, `libs/crypto_ecdsa/ecdsa_sfj_ct_{k1,p256}_asm.S` `02:41:41`), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`; same pre-freeze queue: `WD-MARS-003` `selune-jasmin-silverfire`, `WD-DRIFT-001` `fe9.mbt` `2/3` mirrors, `3x WD-MARS-002` `486/558` MARS, `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T09:53:38Z — Tick 207 (Overnight Delta — Wave H3-Wire Committed `b4461e1`)

- **State:** `HEAD=b4461e1` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=6` (`llm-wiki/` + `WARDEN-LOG.md`; Hillclimb R9 & Wave H4-Proofs starting), `WT=1`, `gate_pass=false` (`0C/5H/1M`; ALL zero-tolerance + `WD-MBTI-001` `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-MARS-001=0`).
- **H4-Proofs Closure Target:** `WD-MARS-003` (`selune-jasmin-silverfire` `witnesses=0, drop=0`), `WD-DRIFT-001` (`fe9.mbt` `2/3` mirrors), `3x WD-MARS-002` (`486/558` MARS: `ecdsa` 40/126, `wasm-signing` 31/133, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:03:31Z — Tick 208 (Overnight Delta — `WD-DRIFT-001` Cleared `3/3`)

- **State:** `HEAD=b4461e1`, `dirty=14` (Wave H4-Proofs synced `proofs/crypto/mont_fe9_kernels.mbt` -> **`WD-DRIFT-001` CLEARED `3/3`** & added `spec/JasminSilverfireProofAudit.lean`; R9 wiring `sf_schnorr_batch_pub.c` + `libs/crypto_curve/sfj_pub_stub.c` at `03:02:59`), `WT=1`, `gate_pass=false` (`0C/4H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `0`).
- **Remaining H4 Queue:** `WD-MARS-003` (`selune-jasmin-silverfire` `witnesses=0, drop=0`), `3x WD-MARS-002` (`486/558` MARS: `ecdsa` 40/126, `wasm-signing` 31/133, `multicore` 1/26), `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:13:33Z — Tick 209 (Overnight Delta — `WD-MARS-003` Cleared, `604` Total MARS Pins)

- **State:** `HEAD=b4461e1`, `dirty=27` (Wave H4-Proofs closed **`WD-MARS-003`** on `openspec/changes/selune-jasmin-silverfire/obligations.mars` adding +46 verified pins -> **`604` total pins** across 14 ledgers, `532/604` verified; R9 updated `libs/silverfire_mt/` & `libs/crypto_curve/` cleanly), `WT=1`, `gate_pass=false` (`0C/3H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` + `WD-MARS-003` `0`).
- **Remaining Before `gate_pass=true`:** `3x WD-MARS-002` re-pin pass (`ecdsa` 40/126, `wasm-signing` 31/133, `multicore` 1/26 -> target `604/604`); `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 66.4 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:23:27Z — Tick 210 (Overnight Delta — Wave H4-Proofs Committed `e602045`)

- **State:** `HEAD=e602045` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=25` (R9 finalizing `libs/silverfire_mt/`, `libs/crypto_curve/sfj_pub_*`, `sf_schnorr_batch_pub.c` at `03:21:58`), `WT=1`, `gate_pass=false` (`0C/3H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `3/3` + `WD-MARS-003` `0`).
- **Remaining Before `gate_pass=true`:** `3x WD-MARS-002` (`532/604` MARS: `ecdsa` 40/126, `wasm-signing` 31/133, `multicore` 1/26 -> `604/604`); `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:33:30Z — Tick 211 (Overnight Delta — R9 Dual-Host Scaling Receipts Landed)

- **State:** `HEAD=e602045`, `dirty=27` (R9 landed `openspec/changes/selune-ecdsa/receipts/silverfire-mt-{muninn,huginn}-scaling.json` at `03:32`, `31/31` valid JSON receipts), `WT=1`, `gate_pass=false` (`0C/3H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `3/3` + `WD-MARS-003` `0`).
- **Remaining Before `gate_pass=true`:** `3x WD-MARS-002` (`524/604` MARS: `ecdsa` 44/126, `wasm-signing` 31/133, `multicore` 5/26 -> `604/604`); `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:43:27Z — Tick 212 (Overnight Delta — R9 Committed `8ab7537`, R10 Running on `huginn`)

- **State:** `HEAD=8ab7537` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=7`, `WT=1`, `gate_pass=false` (`0C/3H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `3/3` + `WD-MARS-003` `0`; R10 actively running `run_bench.sh` on `huginn`, `00:40`, muninn `CT_BUSY=0`).
- **Remaining Before `gate_pass=true`:** `3x WD-MARS-002` (`523/604` MARS: `ecdsa` 45/126, `wasm-signing` 31/133, `multicore` 5/26 -> `604/604` post-R10 receipts); `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.5 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T10:53:31Z — Tick 213 (Overnight Delta — R10 Dual-Host Bench + CT Receipts Landed)

- **State:** `HEAD=8ab7537`, `dirty=11` (R10 landed `ecdsa-benchmarks{,-huginn}.json` `03:41–45`, `libs/silverfire_ct/objdump_audit.mbt` `03:49`, and `ecdsa-native-ct{,-huginn}-receipt.json` `03:50`; `31/31` valid JSON receipts, `CT_BUSY=0`), `WT=1`, `gate_pass=false` (`0C/3H/1M`; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `3/3` + `WD-MARS-003` `0`).
- **Remaining Before `gate_pass=true`:** `3x WD-MARS-002` (`520/604` MARS: `ecdsa` 48/126, `wasm-signing` 31/133, `multicore` 5/26 -> re-pin to `604/604`); `[MEDIUM] WD-HOST-TMP` (`/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.6 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:03:39Z — Tick 214 (Overnight Milestone — ALL GATES GREEN `604/604`)

- **State:** `HEAD=8ab7537`, `dirty=26` (R10 refreshed `formal-bridge-impl-receipt.json`, `proofs-crypto.{default,machine-int}.{policy,proof-receipt}.json`, and re-pinned all MARS ledgers `03:57–04:01`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS** across 14 ledgers, `36/36` CAG, `31/31` valid JSON receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3385 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:13:34Z — Tick 215 (Overnight Checkpoint — R10 Committed `7dc3119`, ALL GATES GREEN)

- **State:** `HEAD=7dc3119` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=12` (`llm-wiki/SIM.md`, `llm-wiki/sim/*`, `llm-wiki/wiki/*`, `WARDEN-LOG.md`; Docs Cell active on `README.md` & `site/silverfire/`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS**, `36/36` CAG, `31/31` receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:24:13Z — Tick 216 (Overnight Checkpoint — Docs/Wiki Committed `d103c16`, ALL GATES GREEN)

- **State:** `HEAD=d103c16` (`Charles Hoskinson <charles.hoskinson@gmail.com>` verified), `dirty=0` (pre-log), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS** across 14 ledgers, `36/36` CAG, `31/31` valid JSON receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`: `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-MBTI-001=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:33:28Z — Tick 217 (Overnight Heartbeat — Final Audit Active on `d103c16`)

- **State:** `HEAD=d103c16`, `dirty=1` (only `WARDEN-LOG.md`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS**, `36/36` CAG, `31/31` receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Final bounded audit active in `/mnt/ai-scratch/selune-v031-audit`. Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.8 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:43:22Z — Tick 218 (Overnight Heartbeat — Final Audit on `d103c16`)

- **State:** `HEAD=d103c16`, `dirty=1` (only `WARDEN-LOG.md`), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS**, `36/36` CAG, `31/31` receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Final bounded audit: Seat 1 findings landed (`18K`), Seat 2 in progress (`~8m`). Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T11:53:50Z — Tick 219 (Overnight Heartbeat — T3 R1 Fix Cells Launching)

- **State:** `HEAD=d103c16`, `dirty=1` (only `WARDEN-LOG.md`; T3 R1 Fix Cells A-D ramping up), `WT=1`, **`gate_pass=true`** (`0C/0H/1M`, **`604/604` MARS**, `36/36` CAG, `31/31` receipts, **`3/3` mirrors**; ALL zero-tolerance + structural gates `0`; only `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.9 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T12:03:26Z — Tick 220 (Overnight Delta — T3 R1 Fix Cells A-D Active)

- **State:** `HEAD=d103c16`, `dirty=22` (Fix Cell C done; Cells A/B/D actively editing `libs/crypto_{ffi,jasmin}/` & `bindings/wasm-signer/` through `05:03:26`), `WT=1`, `gate_pass=false` (`0C/4H/1M`, ALL transient `WD-MARS-002` pin drift: `593/604` across `ecdsa` 2, `jasmin-silverfire` 2, `multicore` 1, `wasm-signing` 6; ALL zero-tolerance + `WD-MBTI-001` + `WD-DRIFT-001` `3/3` + `WD-MARS-001/003` `0`; `[MEDIUM] WD-HOST-TMP` `/tmp 1139 MiB`). Host PASS (`STOP=absent`, btrfs `3384 GiB` free, `MemAvail 65.7 GiB`, `/mnt/ai-scratch 36%`).

## 2026-12-02T12:13:18Z — Tick 221 (Read-Only Overnight Audit; Active T3 Round-1 Fix Cells A & B)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=31` (Fix Cells C & D complete; Cells A & B finishing local CBMC and remote `huginn` x86-64 verification).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, `gate_pass=false`, `counts={critical:0, high:4, medium:2, improvement:0, total:6}` (all transient mid-fix edits or pre-existing non-project `/tmp`).
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, MARS 64-hex pins `588/604` across 14 ledgers.
- **Zero-Tolerance & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`.
- **Findings (6 total — transient/pre-existing):**
  - `4x [HIGH] WD-MARS-002`: 16 stale pins across 4 ledgers pending post-fix re-pin (`selune-ecdsa` 6/126 & `selune-wasm-signing` 7/133 on `libs/crypto_ecdsa/sign.mbt`; `selune-jasmin-silverfire` 2/46 & `multicore` 1/26 on `libs/crypto_ffi/csrc/mbcrypto.c`).
  - `1x [MEDIUM] WD-MBTI-001`: `libs/crypto_ecdsa/sign.mbt` newer than `libs/crypto_ecdsa/pkg.generated.mbti` (pending `moon info`).
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp` used `1147 MiB` (limit `1024 MiB`, pre-existing non-project files).
- **Active Verification (0 stalls):** local `make -C libs/crypto_jasmin check-jasmin-x86 check-cbmc` (`cbmc --bitwuzla csrc/cbmc_harness_p256_point.c`) and remote `huginn` `check-repro check-jasmin-x86 test` + x86-64 negative-control mutation check on `p256_point_pub.s`.
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66%`, global reserve `0`), `MemAvailable=65.2 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=200 MiB`.

## 2026-12-02T12:23:38Z — Tick 222 (Read-Only Overnight Audit; Active Cell E Dual-Host Verification & Refresh)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=33` (Fix Cells A–D complete; Cell E running dual-host shipped-route constant-time, benchmark, MARS pin, and docs refresh).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, `gate_pass=false`, `counts={critical:0, high:4, medium:2, improvement:0, total:6}` (all transient mid-refresh edits or pre-existing non-project `/tmp`).
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, MARS 64-hex pins `587/604` across 14 ledgers.
- **Zero-Tolerance & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`.
- **Findings (6 total — transient/pre-existing):**
  - `4x [HIGH] WD-MARS-002`: 17 stale pins across 4 ledgers pending post-fix MARS re-pin (`587/604`, +1 vs Tick 221 during Cell E artifact updates).
  - `1x [MEDIUM] WD-MBTI-001`: generated `.mbti` older than MoonBit source (pending `moon info`).
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp` exceeds 1 GiB cap (`1.2 GiB`, pre-existing non-project files).
- **Concurrency Guards:** `MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0` at tick start (no local timing run disturbed).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.36%`, global reserve `0`), `MemAvailable=65.6 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=201 MiB`.

## 2026-12-02T12:33:47Z — Tick 223 (Read-Only Overnight Audit; Active Cell E Dual-Host Verification & Refresh)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=47` (Cell E actively updating dual-host shipped-route constant-time receipts, benchmarks, and docs prior to MARS re-pin and `moon info`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, `gate_pass=false`, `counts={critical:0, high:4, medium:2, improvement:0, total:6}` (all transient mid-refresh edits or pre-existing non-project `/tmp`).
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, MARS 64-hex pins `585/604` across 14 ledgers.
- **Zero-Tolerance & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`.
- **Findings (6 total — transient/pre-existing):**
  - `4x [HIGH] WD-MARS-002`: 19 stale pins across 4 ledgers pending post-refresh MARS re-pin (`585/604`, +2 vs Tick 222 as refreshed receipts land).
  - `1x [MEDIUM] WD-MBTI-001`: generated `.mbti` older than MoonBit source (pending `moon info`).
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp` exceeds 1 GiB cap (`1.2 GiB`, pre-existing non-project files).
- **Concurrency Guards:** `MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0` at tick start.
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.36%`, global reserve `0`), `MemAvailable=65.7 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=201 MiB`.

### 2026-12-02T12:43:29Z — Warden Tick Deferred (Active Local 16-Worker Multicore Benchmark)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=53`.
- **Concurrency Guard (`CT_BUSY=1`):** Deferred `./bin/selune warden tick --json` to avoid perturbing active local benchmark `sfmt_bench.exe --runs 10 --max-w 16` (elapsed `04:36`) running alongside remote `huginn` verification (elapsed `05:30`). Next read-only tick resumes once `CT_BUSY=0`.
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.5 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=201 MiB`, `/tmp=1.2 GiB`.

## 2026-12-02T12:53:18Z — Tick 224 (Read-Only Overnight Audit; Gate Restored Green Post-Refresh)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=60` (uncommitted post-fix refresh working tree; `MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, **`gate_pass=true`**, `counts={critical:0, high:0, medium:2, improvement:0, total:2}`.
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, **MARS 64-hex pins `604/604`** across 14 ledgers (all 19 transient stale pins from Tick 223 cleared).
- **Zero-Tolerance & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`.
- **Findings (2 MEDIUM):**
  - `1x [MEDIUM] WD-MBTI-001` (pre-commit action): `libs/crypto_ecdsa/sign.mbt` (mtime `1796213337`) newer than `libs/crypto_ecdsa/pkg.generated.mbti` (mtime `1796212598`); refresh with `moon info` before committing.
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp used=1139 MiB (limit=1024 MiB)` (pre-existing non-project files).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.3 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=201 MiB`.

## 2026-12-02T13:03:33Z — Tick 225 (Read-Only Overnight Audit; Zero Repo Findings — `WD-MBTI-001` Cleared)
- **Repo / Scope:** `HEAD=d103c16` (`master`), `worktrees=1`, `dirty_count=66` (uncommitted post-fix working tree undergoing final pre-commit CBMC sweep; `MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, **`gate_pass=true`**, `counts={critical:0, high:0, medium:1, improvement:0, total:1}` — **0 project findings**.
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, **MARS 64-hex pins `604/604`** across 14 ledgers.
- **Zero-Tolerance, Interface & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`, `WD-MBTI-001=0` (closed since Tick 224).
- **Remaining Finding (1 non-project MEDIUM):** `WD-HOST-TMP` (`/tmp used=1139 MiB`, limit `1024 MiB`, pre-existing non-project files).
- **Active Verification (0 stalls):** `tools/cbmc/run_cbmc.sh` (`cbmc --sat-solver cadical tools/cbmc/harness_mbcrypto_arena.c`, elapsed `00:09`).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.2 GiB`, PSI `0.00/0.07/0.06`, `/mnt/ai-scratch=36%`, `/dev/shm=201 MiB`.

## 2026-12-02T13:13:25Z — Tick 226 (Read-Only Overnight Audit; Clean Commit `f7922a5`, Round-2 FixVerification Active)
- **Repo / Scope:** `HEAD=f7922a5` (`master`, `security(silverfire): close T3 Round-1 audit findings across vault, Jasmin, custody, multicore & WASM`), `worktrees=1`, `dirty_count=0` before log append (`MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, **`gate_pass=true`**, `counts={critical:0, high:0, medium:1, improvement:0, total:1}` — **0 project findings**.
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, **MARS 64-hex pins `604/604`** across 14 ledgers.
- **Zero-Tolerance, Interface & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`, `WD-MBTI-001=0`.
- **Remaining Finding (1 non-project MEDIUM):** `WD-HOST-TMP` (`/tmp used=1139 MiB`, limit `1024 MiB`, pre-existing non-project files).
- **Active Audit Phase (0 stalls):** Round-2 blinded FixVerification review in flight against `f7922a5` (elapsed `04:17`, bounded timeout `720s`).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.3 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=202 MiB`.

## 2026-12-02T13:23:16Z — Tick 227 (Read-Only Overnight Audit; Active Post-Round-2 `mbcrypto.c` Edit)
- **Repo / Scope:** `HEAD=f7922a5` (`master`), `worktrees=1`, `dirty_count=4` (`MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, `gate_pass=false`, `counts={critical:0, high:3, medium:1, improvement:0, total:4}` (transient `WD-MARS-002` from uncommitted `libs/crypto_ffi/csrc/mbcrypto.c` edit `4ad6aa4fdcaf` -> `a7da8c9428b7`).
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, MARS 64-hex pins `599/604` across 14 ledgers.
- **Zero-Tolerance, Interface & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`, `WD-MBTI-001=0`.
- **Findings (4 total — transient/pre-existing):**
  - `3x [HIGH] WD-MARS-002` (5 stale pins on `libs/crypto_ffi/csrc/mbcrypto.c`, pending MARS re-pin): `selune-ecdsa` (`2/126`, line 1250), `selune-jasmin-silverfire` (`2/46`, line 201), `multicore` (`1/26`, line 211).
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp used=1139 MiB (limit=1024 MiB)` (pre-existing non-project files).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.0 GiB`, PSI `0.01/0.04/0.01`, `/mnt/ai-scratch=36%`, `/dev/shm=202 MiB`.

## 2026-12-02T13:33:26Z — Tick 228 (Read-Only Overnight Audit; Active Post-Round-2 Fixes on `mbcrypto.c` & `worker_controller.mjs`)
- **Repo / Scope:** `HEAD=f7922a5` (`master`), `worktrees=1`, `dirty_count=14` (`MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, `gate_pass=false`, `counts={critical:0, high:4, medium:1, improvement:0, total:5}` (all `HIGH` items are transient `WD-MARS-002` from live post-Round-2 fixes pending MARS re-pin).
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, MARS 64-hex pins `592/604` across 14 ledgers.
- **Zero-Tolerance, Interface & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/003=0`, `WD-MBTI-001=0`.
- **Findings (5 total — transient/pre-existing):**
  - `4x [HIGH] WD-MARS-002` (12 stale pins pending MARS re-pin): `selune-ecdsa` (`4/126`, first `libs/crypto_ffi/csrc/mbcrypto.c` `a7da8c9428b7`), `selune-jasmin-silverfire` (`2/46`), `multicore` (`1/26`), `selune-wasm-signing` (`5/133`, first `bindings/wasm-signer/src/worker_controller.mjs` `baba1f1fe717` -> `9635a9f560ed`).
  - `1x [MEDIUM] WD-HOST-TMP`: `/tmp used=1144 MiB (limit=1024 MiB)` (pre-existing non-project files).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.37%`, global reserve `0`), `MemAvailable=65.2 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=202 MiB`.

### 2026-12-02T13:43:30Z — Warden Tick Deferred (Active Local Constant-Time Harness)
- **Repo / Scope:** `HEAD=f7922a5` (`master`, 10 commits ahead of `origin/master`), `worktrees=1`, `dirty_count=17`.
- **Concurrency Guard (`CT_BUSY=1`):** Deferred `./bin/selune warden tick --json` to preserve timing isolation while `ecdsa_ct_harness.exe --samples 20000 --warmup 1000 --pin-cpu 2` (elapsed `00:59`, `r3-close` constant-time run) executes on `muninn`. Next read-only tick resumes once `CT_BUSY=0`.
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.38%`, global reserve `0`), `MemAvailable=65.1 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=202 MiB`, `/tmp=1.2 GiB`.

## 2026-12-02T13:53:37Z — Tick 229 (Read-Only Overnight Audit; Gate Restored Green — `606/606` MARS Pins, Zero Repo Findings)
- **Repo / Scope:** `HEAD=f7922a5` (`master`, 10 commits ahead of `origin/master`), `worktrees=1`, `dirty_count=25` (`MUT_BUSY=0`, `WARDEN_BUSY=0`, `CT_BUSY=0`).
- **Warden Gate (`./bin/selune warden tick --json`):** `rc=0`, **`gate_pass=true`**, `counts={critical:0, high:0, medium:1, improvement:0, total:1}` — **0 project findings**.
- **Metrics:** CAG IDs `36/36`, checklist JSON receipts `31/31`, mirror SHA-256 parity `3/3`, **MARS 64-hex pins `606/606`** across 14 ledgers (+2 new verified pins vs `604/604`; all 12 transient stale pins from Tick 228 cleared).
- **Zero-Tolerance, Interface & Non-Vacuity Checks:** `WD-CAG-004/005=0`, `WD-GIT-001=0`, `WD-PY-001=0`, `WD-ATTR-001/002=0`, `WD-DRIFT-001=0`, `WD-MARS-001/002/003=0`, `WD-MBTI-001=0`.
- **Remaining Finding (1 non-project MEDIUM):** `WD-HOST-TMP` (`/tmp used=1144 MiB`, limit `1024 MiB`, pre-existing non-project files).
- **Host Health (PASS):** `STOP=absent` (`level=ok`), btrfs `3,384 GiB` free (`3,288 GiB` unallocated, metadata `66.38%`, global reserve `0`), `MemAvailable=65.1 GiB`, PSI `0.00/0.00/0.00`, `/mnt/ai-scratch=36%`, `/dev/shm=206 MiB`.

## 2026-12-02T19:06:53Z — Tick 230 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`0`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`218 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`606/606`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:10:08Z — Tick 231 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`218 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`606/606`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:15:06Z — Tick 232 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`4`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`218 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`606/606`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`3`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** openspec/changes/selune-v032-hardening/obligations.mars: requirements=46, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
2. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** openspec/changes/selune-cardano-ledger-v040/obligations.mars: requirements=59, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
3. **[HIGH] WD-MARS-003: MARS ledger lacks drop negative-control vacuity checks (drop=0)**
   - **Evidence:** openspec/changes/selune-v040-crypto-factory/obligations.mars: requirements=32, witnesses=0, drop=0
   - **Fix:** Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.
4. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:20:07Z — Tick 233 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`8`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`218 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:25:07Z — Tick 234 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`8`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`218 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:30:05Z — Tick 235 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b9f1905`, dirty=`12`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`219 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:35:12Z — Tick 236 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`0`, worktrees=`6`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`219 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:40:13Z — Tick 237 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`219 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:45:07Z — Tick 238 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`217 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:50:10Z — Tick 239 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`217 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T19:55:06Z — Tick 240 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`215 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:00:15Z — Tick 241 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`215 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:05:07Z — Tick 242 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`33%`, `/tmp`=`1150 MiB`, `/dev/shm`=`215 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:10:07Z — Tick 243 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`34%`, `/tmp`=`1150 MiB`, `/dev/shm`=`215 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:15:12Z — Tick 244 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`34%`, `/tmp`=`1150 MiB`, `/dev/shm`=`215 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:20:07Z — Tick 245 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`34%`, `/tmp`=`1150 MiB`, `/dev/shm`=`216 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:25:07Z — Tick 246 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:30:09Z — Tick 247 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`37%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:35:06Z — Tick 248 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:40:09Z — Tick 249 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:45:07Z — Tick 250 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:50:11Z — Tick 251 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T20:55:06Z — Tick 252 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b68491b`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:00:13Z — Tick 253 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1f6e34`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`220 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`543/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`7`, medium=`15`, improvement=`0`

### Findings

1. **[HIGH] WD-CAG-006: Manifest CT source-hygiene violation (ecdsa-secp256k1-p256)**
   - **Evidence:** libs/crypto_field/secret_rfc6979.mbt: secret_derive_rfc6979_u256 contains forbidden post-window secret-dependent tail loop
   - **Fix:** Restore branchless fixed-window CT selection and strict curve-order allowlist validation in secret_derive_rfc6979_u256.
2. **[HIGH] WD-CAG-006: Manifest retry-ceiling guard bypassed (ecdsa-secp256k1-p256)**
   - **Evidence:** libs/crypto_field/secret_rfc6979.mbt: secret_derive_rfc6979_u256 omits retry-ceiling enforcement (SECRET_RFC6979_MAX_RETRIES)
   - **Fix:** Enforce explicit bounded retry_idx ceiling strictly before secret-domain DRBG execution.
3. **[HIGH] WD-CAG-006: RFC 6979 constant-time candidate selection or curve-order allowlist regression**
   - **Evidence:** libs/crypto_field/secret_rfc6979.mbt: 1 violation(s); secret_derive_rfc6979_u256 contains forbidden post-window secret-dependent tail loop (_step = fixed_steps)
   - **Fix:** Enforce branchless fixed-window RFC 6979 selection (mbcrypto_rfc6979_select_candidate_ct / FIXED_EXTRA_ROUNDS) and strict supported-curve order allowlist validation (secp256k1, P-256).
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 29/128 stale/invalid; first=libs/crypto_codec/ecdsa_sig.mbt (line 454, expected=ab8ae58c682f, actual=05641b613e0c)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 27/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=bc4fd50e4e09, actual=102bf0fd8ca4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=ec3888971d5b, actual=1456a365cb6e)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
7. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 8/46 stale/invalid; first=libs/crypto_jasmin/csrc/aarch64/p256_field_ct.c (line 104, expected=bd7210032a60, actual=a72c3a20084f)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
8. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit b1f6e343a8cb
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
9. **[MEDIUM] WD-DOC-001: Unresolved heading fragment in published documentation**
   - **Evidence:** docs/silverfire-manual/tools/09-silverfire-assurance-tools-accounting.md:574 -> ../manual/how-to-guides.md#4-validate-the-deployment-before-shipping (missing #4-validate-the-deployment-before-shipping)
   - **Fix:** Ensure every published manual chapter and link target is tracked in git (not .gitignored), resolves cleanly with valid #fragments, and maintains all four Diataxis quadrants.
10. **[MEDIUM] WD-DOC-001: Unresolved heading fragment in published documentation**
   - **Evidence:** docs/silverfire-manual/tools/09-silverfire-assurance-tools-accounting.md:306 -> ../manual/how-to-guides.md#1-build-verify-and-check-reproducibility-of-jasmin-and-arm64-ct-kernels (missing #1-build-verify-and-check-reproducibility-of-jasmin-and-arm64-ct-kernels)
   - **Fix:** Ensure every published manual chapter and link target is tracked in git (not .gitignored), resolves cleanly with valid #fragments, and maintains all four Diataxis quadrants.
11. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796245191) newer than libs/warden/pkg.generated.mbti (mtime=1796220937)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_core/u256.mbt (mtime=1796245167) newer than libs/crypto_core/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/schnorr.mbt (mtime=1796245178) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
15. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ffi/secret_arena.mbt (mtime=1796245178) newer than libs/crypto_ffi/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
16. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_curve/fast_p256.mbt (mtime=1796245167) newer than libs/crypto_curve/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
17. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/safegcd30.mbt (mtime=1796245167) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
18. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_codec/sec1_pubkey.mbt (mtime=1796245167) newer than libs/crypto_codec/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
19. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796245191) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796212598)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
20. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796245167) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796208555)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
21. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt (mtime=1796245191) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796189676)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
22. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796245191) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796221185)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-02T21:05:10Z — Tick 254 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1f6e34`, dirty=`15`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1152 MiB`, `/dev/shm`=`224 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit b1f6e343a8cb
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1152 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:10:07Z — Tick 255 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1f6e34`, dirty=`17`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1153 MiB`, `/dev/shm`=`224 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit b1f6e343a8cb
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1153 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:15:06Z — Tick 256 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b1f6e34`, dirty=`20`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1153 MiB`, `/dev/shm`=`224 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1153 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:20:08Z — Tick 257 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:25:07Z — Tick 258 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:30:07Z — Tick 259 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:35:06Z — Tick 260 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:40:08Z — Tick 261 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:45:07Z — Tick 262 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:50:07Z — Tick 263 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T21:55:06Z — Tick 264 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1167 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1167 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:00:11Z — Tick 265 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1167 MiB`, `/dev/shm`=`225 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1167 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:05:11Z — Tick 266 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1167 MiB`, `/dev/shm`=`226 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1167 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:07:09Z — Tick 267 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:12:20Z — Tick 268 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:17:10Z — Tick 269 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:22:08Z — Tick 270 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:27:09Z — Tick 271 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`226 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:32:09Z — Tick 272 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:37:09Z — Tick 273 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`226 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:42:09Z — Tick 274 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:47:12Z — Tick 275 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:52:09Z — Tick 276 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`36%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T22:57:08Z — Tick 277 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`37%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:02:10Z — Tick 278 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`37%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:07:11Z — Tick 279 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`37%`, `/tmp`=`1150 MiB`, `/dev/shm`=`236 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:12:10Z — Tick 280 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`229 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:17:21Z — Tick 281 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`38b5eb8`, dirty=`1`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`229 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 38b5eb848c78
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:22:18Z — Tick 282 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`2`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`229 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`576/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`8`, improvement=`0`

### Findings

1. **[HIGH] WD-API-001: Manifest secret-handle API escape detected (ecdsa-secp256k1-p256)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: line 215: secret handle API returns forbidden type (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Remove forbidden Bytes/String escape returns from guarded secret handle APIs.
2. **[HIGH] WD-API-001: Negative crypto API regression (secret Bytes escape, unredacted scalar Debug, or mutable AdditionChain)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: 4 violation(s); line 215: public secret handle API returns immutable Bytes (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError); line 231: public secret handle API returns immutable Bytes (pub fn VaultHandleP256::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 243: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 249: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Keep guarded secret handles free of `-> Bytes` escape APIs, implement redacted `Debug` on secp256k1/P-256 scalar types, and keep `AdditionChain.ops` private or read-only.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 16/128 stale/invalid; first=libs/crypto_ecdsa/verify.mbt (line 895, expected=91beed3f2cc1, actual=4303dfea52e3)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 2/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=102bf0fd8ca4, actual=42d058fbc005)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 13/46 stale/invalid; first=libs/crypto_ffi/secret_arena.mbt (line 183, expected=6bbd786769ef, actual=273930e7f2a9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=1456a365cb6e, actual=cfecd4d7dee8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796253665) newer than libs/warden/pkg.generated.mbti (mtime=1796245363)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/schnorr.mbt (mtime=1796253665) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/safegcd30.mbt (mtime=1796253664) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796253665) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796253664) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796253665) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-02T23:27:09Z — Tick 283 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`7`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`576/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`9`, improvement=`0`

### Findings

1. **[HIGH] WD-API-001: Manifest secret-handle API escape detected (ecdsa-secp256k1-p256)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: line 215: secret handle API returns forbidden type (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Remove forbidden Bytes/String escape returns from guarded secret handle APIs.
2. **[HIGH] WD-API-001: Negative crypto API regression (secret Bytes escape, unredacted scalar Debug, or mutable AdditionChain)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: 4 violation(s); line 215: public secret handle API returns immutable Bytes (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError); line 231: public secret handle API returns immutable Bytes (pub fn VaultHandleP256::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 243: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 249: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Keep guarded secret handles free of `-> Bytes` escape APIs, implement redacted `Debug` on secp256k1/P-256 scalar types, and keep `AdditionChain.ops` private or read-only.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 16/128 stale/invalid; first=libs/crypto_ecdsa/verify.mbt (line 895, expected=91beed3f2cc1, actual=4303dfea52e3)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 2/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=102bf0fd8ca4, actual=42d058fbc005)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 13/46 stale/invalid; first=libs/crypto_ffi/secret_arena.mbt (line 183, expected=6bbd786769ef, actual=4ed5e1da36c4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=1456a365cb6e, actual=cfecd4d7dee8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796253665) newer than libs/warden/pkg.generated.mbti (mtime=1796245363)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/schnorr.mbt (mtime=1796253665) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ffi/vault_handle.mbt (mtime=1796253918) newer than libs/crypto_ffi/pkg.generated.mbti (mtime=1796253676)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/safegcd30.mbt (mtime=1796253664) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796253665) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796253664) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
15. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796253665) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-02T23:32:09Z — Tick 284 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`7`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`576/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`9`, improvement=`0`

### Findings

1. **[HIGH] WD-API-001: Manifest secret-handle API escape detected (ecdsa-secp256k1-p256)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: line 215: secret handle API returns forbidden type (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Remove forbidden Bytes/String escape returns from guarded secret handle APIs.
2. **[HIGH] WD-API-001: Negative crypto API regression (secret Bytes escape, unredacted scalar Debug, or mutable AdditionChain)**
   - **Evidence:** libs/crypto_ffi/pkg.generated.mbti: 4 violation(s); line 215: public secret handle API returns immutable Bytes (pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError); line 231: public secret handle API returns immutable Bytes (pub fn VaultHandleP256::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 243: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::derive_pub_and_fp_ct(Self) -> (Bytes, Bytes) raise CryptoError); line 249: public secret handle API returns immutable Bytes (pub fn VaultHandleSecp256k1::sign_schnorr_bip340_ct(Self, Bytes, Bytes, Bytes) -> Bytes raise CryptoError)
   - **Fix:** Keep guarded secret handles free of `-> Bytes` escape APIs, implement redacted `Debug` on secp256k1/P-256 scalar types, and keep `AdditionChain.ops` private or read-only.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 16/128 stale/invalid; first=libs/crypto_ecdsa/verify.mbt (line 895, expected=91beed3f2cc1, actual=4303dfea52e3)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 2/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=102bf0fd8ca4, actual=42d058fbc005)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 13/46 stale/invalid; first=libs/crypto_ffi/secret_arena.mbt (line 183, expected=6bbd786769ef, actual=4ed5e1da36c4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
6. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=1456a365cb6e, actual=cfecd4d7dee8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/checks.mbt (mtime=1796253665) newer than libs/warden/pkg.generated.mbti (mtime=1796245363)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/schnorr.mbt (mtime=1796253665) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ffi/vault_handle.mbt (mtime=1796253918) newer than libs/crypto_ffi/pkg.generated.mbti (mtime=1796253676)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/safegcd30.mbt (mtime=1796253664) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796253665) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796253664) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
15. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796253665) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796245361)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-02T23:37:09Z — Tick 285 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`16`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`576/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 16/128 stale/invalid; first=libs/crypto_ecdsa/verify.mbt (line 895, expected=91beed3f2cc1, actual=4303dfea52e3)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 2/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=102bf0fd8ca4, actual=42d058fbc005)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 13/46 stale/invalid; first=libs/crypto_ffi/secret_arena.mbt (line 183, expected=6bbd786769ef, actual=4ed5e1da36c4)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 2/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=1456a365cb6e, actual=cfecd4d7dee8)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** receipts/quint-controls-v032.json: live=63e62960cab6 != locked=d25ed1a6a38e
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
7. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:42:08Z — Tick 286 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`27`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:47:15Z — Tick 287 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`110a039`, dirty=`35`, worktrees=`8`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`237 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 3a4101c30bd5
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:52:11Z — Tick 288 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`229 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-02T23:57:09Z — Tick 289 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:02:10Z — Tick 290 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:07:13Z — Tick 291 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:12:09Z — Tick 292 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:17:10Z — Tick 293 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:22:09Z — Tick 294 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:27:09Z — Tick 295 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:32:10Z — Tick 296 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:37:10Z — Tick 297 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:42:13Z — Tick 298 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:47:09Z — Tick 299 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:52:10Z — Tick 300 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`230 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T00:57:10Z — Tick 301 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:02:09Z — Tick 302 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`235 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:05:43Z — Tick 303 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`ded5267`, dirty=`1`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit ded526772e9d
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:10:41Z — Tick 304 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4d2f6dd`, dirty=`2`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`585/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`10`, medium=`8`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 6/128 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 930, expected=42d058fbc005, actual=e3ca646ec768)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 1/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=42d058fbc005, actual=e3ca646ec768)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 14/46 stale/invalid; first=libs/crypto_ffi/vault_handle.mbt (line 184, expected=5b1eefaa9e6a, actual=7346744381f2)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 3/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=cfecd4d7dee8, actual=8e3bc7eda9d6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-QUINT-001: Frozen range affected path omitted from Quint receipt checked_affected_paths**
   - **Evidence:** libs/crypto_ffi/moon.pkg: missing from receipts/quint-controls-v032.json checked_affected_paths[]
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
6. **[HIGH] WD-QUINT-001: Frozen range affected path omitted from Quint receipt checked_affected_paths**
   - **Evidence:** libs/silverfire_mt/wire.mbt: missing from receipts/quint-controls-v032.json checked_affected_paths[]
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[HIGH] WD-QUINT-001: Frozen range affected path omitted from Quint receipt checked_affected_paths**
   - **Evidence:** libs/crypto_ffi/secret_arena_wbtest.mbt: missing from receipts/quint-controls-v032.json checked_affected_paths[]
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
8. **[HIGH] WD-QUINT-001: Frozen range affected path omitted from Quint receipt checked_affected_paths**
   - **Evidence:** libs/crypto_custody/scripts/test_cc_wrapper.sh: missing from receipts/quint-controls-v032.json checked_affected_paths[]
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
9. **[HIGH] WD-QUINT-001: Frozen range affected path omitted from Quint receipt checked_affected_paths**
   - **Evidence:** libs/crypto_custody/csrc/test_custody_fs_stub.c: missing from receipts/quint-controls-v032.json checked_affected_paths[]
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
10. **[HIGH] WD-QUINT-001: Quint controls receipt stale: governed protocol/model/runner paths changed since receipt.git_head**
   - **Evidence:** receipt head=7c69f2473754 -> HEAD=4d2f6dd06577 changed 23 governed path(s) (first: libs/crypto_custody/csrc/test_custody_fs_stub.c)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
11. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 4d2f6dd06577
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
12. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_bench.mbt (mtime=1796260116) newer than libs/warden/pkg.generated.mbti (mtime=1796254585)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ecdsa/sign.mbt (mtime=1796260115) newer than libs/crypto_ecdsa/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
15. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_ffi/vault_handle.mbt (mtime=1796260115) newer than libs/crypto_ffi/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
16. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_mt/mt_native.mbt (mtime=1796260116) newer than libs/silverfire_mt/pkg.generated.mbti (mtime=1796254585)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
17. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796260115) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
18. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796260116) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796254583)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T01:15:39Z — Tick 305 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4d2f6dd`, dirty=`8`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`585/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 6/128 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 930, expected=42d058fbc005, actual=e3ca646ec768)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-wasm-signing/obligations.mars: 1/133 stale/invalid; first=libs/crypto_ecdsa/sign.mbt (line 135, expected=42d058fbc005, actual=e3ca646ec768)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-jasmin-silverfire/obligations.mars: 14/46 stale/invalid; first=libs/crypto_ffi/vault_handle.mbt (line 184, expected=5b1eefaa9e6a, actual=7346744381f2)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 3/26 stale/invalid; first=libs/crypto_ffi/csrc/mbcrypto.c (line 211, expected=cfecd4d7dee8, actual=8e3bc7eda9d6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** receipts/quint-controls-v032.json: live=725af7f81ace != locked=93895ebe2a7e
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 4d2f6dd06577
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
7. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:20:42Z — Tick 306 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4d2f6dd`, dirty=`18`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** receipts/quint-controls-v032.json: live=725af7f81ace != locked=93895ebe2a7e
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 4d2f6dd06577
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:25:41Z — Tick 307 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4d2f6dd`, dirty=`19`, worktrees=`7`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** receipts/quint-controls-v032.json: live=725af7f81ace != locked=93895ebe2a7e
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 4d2f6dd06577
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:30:42Z — Tick 308 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:35:43Z — Tick 309 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:40:41Z — Tick 310 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:45:43Z — Tick 311 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T01:50:42Z — Tick 312 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`3`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`3`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
3. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796262497) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796260402)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T01:55:41Z — Tick 313 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`7`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`231 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`4`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
3. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796262868) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796260403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796262497) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796260402)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:00:52Z — Tick 314 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`13`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`5`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
3. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_bench.mbt (mtime=1796263247) newer than libs/warden/pkg.generated.mbti (mtime=1796260403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796262868) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796260403)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_custody/file_sink_native.mbt (mtime=1796262497) newer than libs/crypto_custody/pkg.generated.mbti (mtime=1796260402)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:05:47Z — Tick 315 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`2a54c5c`, dirty=`16`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 32d231a2c156
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T02:10:42Z — Tick 316 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T02:15:44Z — Tick 317 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T02:20:50Z — Tick 318 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`5`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`3`, improvement=`0`

### Findings

1. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:25:43Z — Tick 319 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`8`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`4`, improvement=`0`

### Findings

1. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:30:43Z — Tick 320 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`12`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`1`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
2. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
3. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
4. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
5. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796265008) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
6. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:35:41Z — Tick 321 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`17`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`601/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`4`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=51c11033d6d9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 4/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=8c690094f0a6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=d1ba2faa9a75 != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
5. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
6. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
7. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
8. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796265008) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:40:42Z — Tick 322 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=51c11033d6d9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=8c690094f0a6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=bb0856d5ee0d != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=097cd4644fdf != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=d1ba2faa9a75 != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796265008) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:45:42Z — Tick 323 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=51c11033d6d9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=8c690094f0a6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=bb0856d5ee0d != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=097cd4644fdf != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=d1ba2faa9a75 != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796265008) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:50:43Z — Tick 324 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`18`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`232 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`3/4`
- **Counts:** critical=`0`, high=`8`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=51c11033d6d9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=8c690094f0a6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=bb0856d5ee0d != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=097cd4644fdf != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=d1ba2faa9a75 != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-DRIFT-001: Discovered file-level MIRROR_SOURCE_SHA256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/mont.mbt actual=b9561fc0f8d8 != pinned=8f2e0274a9e1 (mirror=proofs/crypto/mont_fe9_kernels.mbt)
   - **Fix:** Regenerate proof mirror proofs/crypto/mont_fe9_kernels.mbt, re-run formal verification, and update MIRROR_SOURCE_SHA256 for libs/crypto_field/mont.mbt.
7. **[HIGH] WD-DRIFT-001: Formal proof mirror SHA-256 content-digest drift detected**
   - **Evidence:** libs/crypto_field/mont.mbt actual=b9561fc0f8d8 != pinned=8f2e0274a9e1 (mirror=proofs/crypto/mont_fe9_kernels.mbt, origin=mirror-header)
   - **Fix:** Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.
8. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
9. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796266191) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T02:55:43Z — Tick 325 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=51c11033d6d9)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=8c690094f0a6)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=bb0856d5ee0d != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=097cd4644fdf != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=d1ba2faa9a75 != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796266255) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:00:42Z — Tick 326 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=91c3a2dc2e7c)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=5dbc44e506f0)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=bb0856d5ee0d != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=097cd4644fdf != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=5df77905d14b != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796266562) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:05:42Z — Tick 327 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=91c3a2dc2e7c)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=5dbc44e506f0)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=4ee42c1ecc1c != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=da7a4cff70c5 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=5df77905d14b != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796266562) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:10:42Z — Tick 328 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=d9beea02d11e)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=83d1bb0772cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=8b6a134b1235 != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=da7a4cff70c5 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=ccf4bceac01f != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796267169) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:15:42Z — Tick 329 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`19`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`598/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`6`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=d9beea02d11e)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 7/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=83d1bb0772cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=821f0c505365 != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=9a1ff69204c3 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=ccf4bceac01f != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
7. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
8. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
9. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
10. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796267169) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:20:44Z — Tick 330 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`21`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`595/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`9`, medium=`5`, improvement=`0`

### Findings

1. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/obligations.mars: 4/32 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json (line 1968, expected=e1bf89813e34, actual=d9beea02d11e)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
2. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-ecdsa/obligations.mars: 9/128 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json (line 1462, expected=83bd1da8e137, actual=83d1bb0772cb)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
3. **[HIGH] WD-MARS-002: Stale or malformed MARS 64-hex SHA-256 pin**
   - **Evidence:** openspec/changes/selune-v030/verification/multicore/obligations.mars: 1/26 stale/invalid; first=openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json (line 401, expected=06eaf8f6787d, actual=432e55e6f27d)
   - **Fix:** Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=36e2905251a1 != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=9a1ff69204c3 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json: live=432e55e6f27d != locked=06eaf8f6787d
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
7. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=ccf4bceac01f != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
8. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json: live=079a73727e78 != locked=7b58805c4a81
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
9. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
10. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
11. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796267169) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:25:43Z — Tick 331 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`7ea09aa`, dirty=`26`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`8`, medium=`6`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=36e2905251a1 != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
2. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=9a1ff69204c3 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json: live=432e55e6f27d != locked=06eaf8f6787d
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=ccf4bceac01f != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json: live=079a73727e78 != locked=7b58805c4a81
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-BENCH-001: Consumer receipt SHA-256 stale or missing against canonical lock**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt missing locked sha256 0d6489dd17c9 for openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
7. **[HIGH] WD-BENCH-001: Consumer receipt SHA-256 stale or missing against canonical lock**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt missing locked sha256 6f1c107ac3b1 for openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
8. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=7ea09aa6742b changed 15 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
9. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 7ea09aa6742b
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.
11. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/warden/v032_drift.mbt (mtime=1796264397) newer than libs/warden/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
12. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/crypto_field/mont.mbt (mtime=1796267169) newer than libs/crypto_field/pkg.generated.mbti (mtime=1796254584)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
13. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_ct/objdump_audit.mbt (mtime=1796264538) newer than libs/silverfire_ct/pkg.generated.mbti (mtime=1796263508)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.
14. **[MEDIUM] WD-MBTI-001: Generated .mbti interface older than MoonBit source**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt (mtime=1796268074) newer than libs/silverfire_cat/pkg.generated.mbti (mtime=1796245362)
   - **Fix:** Run moon info in the modified package to refresh pkg.generated.mbti.

## 2026-12-03T03:30:44Z — Tick 332 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`29dfe2d`, dirty=`2`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`40%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`8`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json: live=36e2905251a1 != locked=0d6489dd17c9
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
2. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json: live=9a1ff69204c3 != locked=0a2992560957
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
3. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json: live=432e55e6f27d != locked=06eaf8f6787d
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
4. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json: live=ccf4bceac01f != locked=6f1c107ac3b1
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
5. **[HIGH] WD-BENCH-001: Historical locked receipt SHA-256 drifted from metric lock**
   - **Evidence:** openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json: live=079a73727e78 != locked=7b58805c4a81
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
6. **[HIGH] WD-BENCH-001: Consumer receipt SHA-256 stale or missing against canonical lock**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt missing locked sha256 0d6489dd17c9 for openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
7. **[HIGH] WD-BENCH-001: Consumer receipt SHA-256 stale or missing against canonical lock**
   - **Evidence:** libs/silverfire_cat/errors_evidence.mbt missing locked sha256 6f1c107ac3b1 for openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
8. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=32d231a2c156 -> HEAD=29dfe2d3e11f changed 26 non-evidence path(s) (first: bin/selune)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
9. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 29dfe2d3e11f
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
10. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:35:43Z — Tick 333 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c9485ff`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`233 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 29dfe2d3e11f
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:40:40Z — Tick 334 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c9485ff`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

### Findings

1. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at b9f1905d != latest structural commit 29dfe2d3e11f
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
2. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:45:41Z — Tick 335 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c9485ff`, dirty=`4`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:50:41Z — Tick 336 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c9485ff`, dirty=`6`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:55:44Z — Tick 337 (Warden Automated Audit)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`63d7236`, dirty=`1`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`0`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB)
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

## 2026-12-03T03:59:30Z — Tick 338 (Warden Final Gate & Session Close — Selûne v0.3.2)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`63d7236` (tag `v0.3.2`, frozen code `29dfe2d`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%` (session peak `40%`), `/tmp`=`1150 MiB`, `/dev/shm`=`234 MiB`
- **Session Span:** Ticks `231`–`338` (`2026-12-02T19:10:08Z` to `2026-12-03T03:59:30Z`, baseline Tick `230` at `b9f1905`)
- **Final Gates:**
  - `./bin/selune warden gate` (`scope=all`): **PASS** (exit `0`; `0C/0H/1M/0I` — pre-existing host `WD-HOST-TMP`)
  - `./bin/selune warden gate --release-cut --scope crypto`: **PASS** (exit `0`; `0C/0H/0M/0I`)
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`609/609`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`0`, medium=`1`, improvement=`4`

### Findings

1. **[MEDIUM] WD-HOST-TMP: Host /tmp exceeds 1 GiB RAM/GPU-memory cap**
   - **Evidence:** /tmp used=1150 MiB (limit=1024 MiB) — pre-existing host condition across Ticks 230–338.
   - **Fix:** Remove stale temporary directories in /tmp using literal paths.

### Escalated & Remediated Defects (All Closed Pre-Tag)

1. **Tick 232 (`b9f1905`):** `3x WD-MARS-003` (`drop=0` vacuity gap on 3 new OpenSpec `obligations.mars` ledgers) — resolved Tick 233 (`MARS pins 606 -> 609`).
2. **Tick 253 (`b1f6e34`):** `3x WD-CAG-006` (`libs/crypto_field/secret_rfc6979.mbt` post-window tail loop & missing `SECRET_RFC6979_MAX_RETRIES` ceiling), `4x WD-MARS-002` (66 stale pins), `11x WD-MBTI-001`, `2x WD-DOC-001` — all resolved Tick 254.
3. **Tick 282 (`110a039`):** `2x WD-API-001` (`libs/crypto_ffi/pkg.generated.mbti` lines 215/231/243/249 secret-handle `-> Bytes` returns), `4x WD-MARS-002` (33 stale pins), `6x WD-MBTI-001`, plus Tick 285 `WD-BENCH-001` (`receipts/quint-controls-v032.json`) — all resolved Tick 286.
4. **Tick 304–305 (`4d2f6dd`):** `4x WD-MARS-002` (24 stale pins), `6x WD-QUINT-001` (`receipts/quint-controls-v032.json` stale + 5 omitted `checked_affected_paths`), `6x WD-MBTI-001`, and Tick 305 `WD-BENCH-001` — all resolved Tick 308 (`2a54c5c`).
5. **Tick 316–332 (`7ea09aa` -> `29dfe2d`):** `WD-DRIFT-001` (`libs/crypto_field/mont.mbt` vs `proofs/crypto/mont_fe9_kernels.mbt`, Tick 324 -> resolved Tick 325), `3x WD-MARS-002` (resolved Tick 331), `7x WD-BENCH-001` + `WD-QUINT-001` (resolved Tick 333 at `c9485ff`), and `WD-KG-001` (resolved Tick 335).

### Recurring Process-Improvement Candidates (for `llm-wiki/SIM.md`)

1. **[IMPROVEMENT] SIM-CANDIDATE-01 (Atomic Post-Merge Evidence Refresh):** Wave merges and receipt regenerations repeatedly cascaded `WD-MBTI-001` -> `WD-QUINT-001` -> `WD-MARS-002` -> `WD-BENCH-001` across Ticks 253, 282–285, 304–305, and 316–332 because receipt scripts do not atomically synchronize `docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json`, consumer SHA-256 references (`libs/silverfire_cat/errors_evidence.mbt`), `.mbti` interfaces, and MARS 64-hex `code_pin`s. Automate the ordered refresh pipeline before integration commits.
2. **[IMPROVEMENT] SIM-CANDIDATE-02 (Worktree Crypto Gate Before Merge):** Gate-blocking crypto hygiene regressions (`WD-CAG-006` at Tick 253, `WD-API-001` at Tick 282, `WD-DRIFT-001` at Tick 324) surfaced only after landing on the main tree. Require every crypto-touching worker cell to pass `./bin/selune warden gate --scope crypto` inside its worktree prior to merge handoff.
3. **[IMPROVEMENT] SIM-CANDIDATE-03 (Non-Vacuous MARS Ledger Template):** New OpenSpec `obligations.mars` files initially landed with `drop=0` (`WD-MARS-003`, Tick 232). Require template/scaffold generators to seed explicit `witness` and `drop` negative-control checks before committing new ledgers.
4. **[IMPROVEMENT] SIM-CANDIDATE-04 (Preflight `/tmp` Hygiene):** Pre-existing `/tmp` usage (`1150 MiB > 1024 MiB`) persisted across all 108 ticks (`WD-HOST-TMP`), keeping `warden gate` at `1M` instead of `0M`. Add an explicit owner/preflight `/tmp` check (removing stale directories by literal path) before session kickoff so strict gates evaluate cleanly.

## 2026-12-03T06:04:23Z — Tick 339 (Session-Start Baseline — Selûne v0.4.0 Silverfire Closure 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531` (Wave 0 baseline), dirty=`0`, worktrees=`11` (`master` + `v040-c01..v040-c10`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%` (df `39%`), `/tmp`=`1159 MiB`, `/dev/shm`=`296 MiB`
- **Scope:** `all` + read-only 10-worktree swarm audit (`/home/hoskinson/.selune-wt/v040-c01..v040-c10`)
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`634/634`, mirror SHA-256 parity=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 10/10 clean at `a989531`; `.py` files=`0`, attribution leaks=`0`, single-writer collisions=`0`, `SFC-021` permanent-row edits=`0`
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001 (x4, baseline post-v0.3.2 drift):** Candidate benchmark receipts stale after Wave 0 commit `a989531`
   - **Evidence:** `receipts/v032-rc-bench-huginn.json` and `receipts/v032-rc-bench-muninn.json` (`lock entry` + `provenance.tree_sha`): `29dfe2d3e11f -> a9895314d424` changed 15 non-evidence path(s) (first: `libs/formal_bridge/fixtures/release-manifest.json`).
   - **Fix:** Refresh candidate RC benchmark receipts and lock manifest for v0.4.0 release cut on frozen code commit.
2. **[HIGH] WD-QUINT-001 (x70, baseline post-v0.3.2 drift):** Quint controls receipt stale against post-v0.3.2 HEAD `a989531`
   - **Evidence:** `receipts/quint-controls-v032.json`: `base_sha=14a79220d36a != expected=63d723664c4a`, `head=29dfe2d3e11f -> a9895314d424`, plus 68 omitted paths in frozen range.
   - **Fix:** Regenerate Quint controls receipt via `./spec/run_quint_controls.sh --base 63d723664c4a --head <frozen_head>` before v0.4.0 freeze.
3. **[MEDIUM] WD-KG-001:** Knowledge graph stale against latest structural commit
   - **Evidence:** `graphify-out/GRAPH_REPORT.md` built at `29dfe2d3e11f != a9895314d424`.
   - **Fix:** Run `graphify update .` and refresh `docs/architecture/selune-ontology.json` before release cut.
4. **[MEDIUM] WD-HOST-TMP:** Host `/tmp` exceeds 1 GiB RAM/GPU-memory cap
   - **Evidence:** `/tmp used=1159 MiB (limit=1024 MiB)` — pre-existing host condition.
   - **Fix:** Remove stale temporary directories in `/tmp` using literal paths.

## 2026-12-03T06:08:01Z — Tick 340 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`263 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 10/10 clean at `a989531` (`ahead=0`, `touched=0`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 339:** No new findings (`4x WD-BENCH-001`, `70x WD-QUINT-001` baseline post-v0.3.2 drift; `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:12:51Z — Tick 341 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`254 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 5 active (`c03`: 9 files under `tools/binsec/stage0_fixtures/`, `c04`: 13 files under `tools/binsec/specs/`, `c05`: 2 files `bootstrap_bca.mjs` + `ablation_marker_guard.sh`, `c06`: 1 file `verify_raw_repro_v040.sh`, `c10`: 1 file `libs/crypto_field/safegcd30.mbt`), 5 clean (`c01`, `c02`, `c07`, `c08`, `c09`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04` `declassification_register.json:256-318` strictly enforces permanent non-upgradable blocklist)
- **Delta vs Tick 340:** No new findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:17:53Z — Tick 342 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9 active (`c01`: 2, `c02`: 1, `c03`: 10, `c04`: 14, `c05`: 3, `c06`: 5, `c07`: 2, `c08`: 3, `c10`: 2; 42 touched files total), 1 clean (`c09`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04`, `c07`, `c08` strictly preserve permanent non-upgradable rows)
- **Delta vs Tick 341:** +4 cells active (`c01`, `c02`, `c07`, `c08`); all paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:22:54Z — Tick 343 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1160 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 10/10 active (`c01`: 2, `c02`: 1, `c03`: 15 [1 commit `45ef284`, valid identity], `c04`: 15, `c05`: 6, `c06`: 5, `c07`: 3, `c08`: 4, `c09`: 2, `c10`: 2; 55 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04`, `c05`, `c07`, `c08` all enforce permanent-row non-closure blocklists)
- **Delta vs Tick 342:** `c09` now active (`sfmt_pool.{c,h}`); `c03` committed `45ef284`; all 55 files strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:27:54Z — Tick 344 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1160 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 10/10 active, 3 committed (`c03` `45ef284` [15 files], `c05` `647c572` [6 files], `c08` `69d6d18` [4 files] — all verified `Charles Hoskinson <charles.hoskinson@gmail.com>`), 7 in progress (`c01`: 4, `c02`: 3, `c04`: 16, `c06`: 5, `c07`: 4, `c09`: 11, `c10`: 3; 71 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04`, `c05`, `c07`, `c08` negative controls strictly enforce non-closure of permanent rows)
- **Delta vs Tick 343:** `c05` and `c08` committed cleanly; +16 files across `c01`/`c02`/`c04`/`c07`/`c09`/`c10`; all 71 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:32:54Z — Tick 345 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1160 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 10/10 active, 3 committed (`c03` `45ef284` [15], `c05` `647c572` [6], `c08` `69d6d18` [4]), 7 in progress (`c01`: 6, `c02`: 4 [incl. `bin/selune` shell script +117/-3], `c04`: 16, `c06`: 5, `c07`: 6, `c09`: 14, `c10`: 3; 81 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04`, `c05`, `c07`, `c08`, and `c09` `multicore/obligations.mars` clean on permanent boundaries)
- **Delta vs Tick 344:** +10 files across `c01`, `c02`, `c07`, `c09`; all 81 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:37:59Z — Tick 346 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 7/10 committed cleanly (`c02` `759c091` [5], `c03` `45ef284` [15], `c04` `d4ba419` [17], `c05` `647c572` [6], `c07` `873730c` [6], `c08` `69d6d18` [4], `c09` `88ad9c0` [14] — all verified `Charles Hoskinson <charles.hoskinson@gmail.com>`), 3 in progress (`c01`: 11, `c06`: 5, `c10`: 3; 86 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `c04` `sfc-rel-audit-v040.json:90` and `c06` `JASMIN-MANIFEST.json:691` preserve permanent boundaries)
- **Delta vs Tick 345:** 4 more cells committed (`c02`, `c04`, `c07`, `c09`); +5 files in `c01`; all 86 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:42:52Z — Tick 347 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1160 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 7/10 committed cleanly (`c02` `759c091`, `c03` `45ef284`, `c04` `d4ba419`, `c05` `647c572`, `c07` `873730c`, `c08` `69d6d18`, `c09` `88ad9c0`), 3 in progress (`c01`: 12 [+`test_arm64_jasmin_abi.c`], `c06`: 5, `c10`: 3; 87 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 346:** +1 file in `c01`; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:47:54Z — Tick 348 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1163 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 8/10 committed cleanly (`c02` `759c091`, `c03` `45ef284`, `c04` `d4ba419`, `c05` `647c572`, `c06` `adb5f75`, `c07` `873730c`, `c08` `69d6d18`, `c09` `88ad9c0`), 2 in progress (`c01`: 12 [mtime `06:42:26Z`], `c10`: 3 [mtime `06:27:03Z`]; 87 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 347:** `c06` committed `adb5f75` cleanly; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:52:53Z — Tick 349 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01` `226b0bd`, `c02` `759c091`, `c03` `45ef284`, `c04` `d4ba419`, `c05` `647c572`, `c06` `adb5f75`, `c07` `873730c`, `c08` `69d6d18`, `c09` `88ad9c0`), 1 remaining in progress (`c10`: 3 files [`safegcd30.mbt`, `safegcd30_wbtest.mbt`, `spec/SafeGcd30Proofs.lean`], `latest_mtime=06:27:03Z`, ~26 min since last write; watching 30-min liveness mark); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 348:** `c01` committed `226b0bd` cleanly; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T06:57:53Z — Tick 350 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`243 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` actively updated at `06:56:15Z`, 9147 B); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 349:** `c10` actively progressing on Lean proof (`06:27:03Z -> 06:56:15Z`); all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:02:54Z — Tick 351 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` grew `9147 B -> 170710 B` at `07:02:26Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 350:** `c10` rapid Lean proof progress; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:07:55Z — Tick 352 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 verifying (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` 170710 B with zero `sorry`/`admit`/`axiom` tokens, `mtime=07:02:26Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 351:** No structural delta (all 87 paths strictly disjoint; `c10` in Lean/MoonBit verification). No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:12:59Z — Tick 353 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `latest_mtime=07:12:36Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 352:** `c10` actively updating (`07:02:26Z -> 07:12:36Z`); all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:18:00Z — Tick 354 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` updated to `174677 B` at `07:17:35Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 353:** `c10` actively polishing `spec/SafeGcd30Proofs.lean`; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:23:17Z — Tick 355 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` updated to `174700 B` at `07:19:50Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 354:** `c10` minor polish on `spec/SafeGcd30Proofs.lean`; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:27:59Z — Tick 356 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` updated to `175095 B` at `07:27:54Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 355:** `c10` actively refining `spec/SafeGcd30Proofs.lean`; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:32:57Z — Tick 357 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** 9/10 committed cleanly (`c01`..`c09`), 1 active (`c10`: 3 files, `spec/SafeGcd30Proofs.lean` updated to `175127 B` at `07:28:30Z`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 356:** `c10` minor refinement on `spec/SafeGcd30Proofs.lean`; all 87 paths strictly disjoint. No new Warden findings (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:38:16Z — Tick 358 (Warden Automated Audit — v0.4.0 10-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`a989531`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`11`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`634/634`, mirrors=`4/4`
- **Worktrees (`v040-c01..v040-c10`):** **10/10 committed cleanly** (`c01` `226b0bd`, `c02` `759c091`, `c03` `45ef284`, `c04` `d4ba419`, `c05` `647c572`, `c06` `adb5f75`, `c07` `873730c`, `c08` `69d6d18`, `c09` `88ad9c0`, `c10` `f074a0c` — all `dirty=0`, verified `Charles Hoskinson <charles.hoskinson@gmail.com>`); 87 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, `c10` Lean `sorry`/`admit`/`axiom`=`0`
- **Delta vs Tick 357:** `c10` committed `f074a0c` cleanly (10/10 ready for integration); all 87 paths strictly disjoint. No new Warden findings on `master` (baseline `4x WD-BENCH-001`, `70x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`74`, medium=`2`, improvement=`0`

## 2026-12-03T07:42:54Z — Tick 359 (Warden Automated Audit — v0.4.0 Post-Merge Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`0f7c3bf` (all 10 cells `v040-sfc-c01..c10` merged cleanly), dirty=`12` (integration edits + 6 generated aarch64 `.s` + `WARDEN-LOG.md`), worktrees=`11` (all 10 cell branches merged, `ahead=0`, ready for cleanup)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`575/636` (**61 stale across 5 ledgers**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 358:** All 10 cells merged cleanly (`a989531 -> 0f7c3bf`); **NEW `5x HIGH WD-MARS-002`** (61/636 stale pins across 5 `obligations.mars` ledgers) + **NEW `1x MEDIUM WD-MBTI-001`** (`libs/crypto_field/pkg.generated.mbti`); `WD-QUINT-001` dropped `70 -> 12`; baseline `4x WD-BENCH-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`21`, medium=`3`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002:** `openspec/changes/selune-ecdsa/obligations.mars` — 2/128 stale pins (first: `libs/crypto_ffi/csrc/mbcrypto.c` line 1250, expected `8e3bc7eda9d6`, actual `f5ef31e41743`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
2. **[HIGH] WD-MARS-002:** `openspec/changes/selune-wasm-signing/obligations.mars` — 30/133 stale pins (first: `bindings/wasm-signer/src/envelope.mjs` line 201, expected `a1fdfb01398c`, actual `87ff94439c9d`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
3. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v030/verification/multicore/obligations.mars` — 1/28 stale pin (`libs/crypto_ffi/csrc/mbcrypto.c` line 213, expected `8e3bc7eda9d6`, actual `f5ef31e41743`). Fix: refresh 64-hex SHA-256 pin and verify with `./bin/selune mars check --fresh`.
4. **[HIGH] WD-MARS-002:** `openspec/changes/selune-jasmin-silverfire/obligations.mars` — 7/46 stale pins (first: `libs/crypto_jasmin/csrc/aarch64/secp256k1_field_ct.c` line 103, expected `c80930f5ebd3`, actual `69a926f02bae`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
5. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v040-silverfire-closure/obligations.mars` — 21/25 stale pins (first: `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c` line 109, expected `94344a96f984`, actual `ae698549fab5`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
6. **[MEDIUM] WD-MBTI-001:** `libs/crypto_field/pkg.generated.mbti` older than `libs/crypto_field/safegcd30.mbt` (after `c10` merge). Fix: run `moon info` in `libs/crypto_field`.

## 2026-12-03T07:47:50Z — Tick 360 (Warden Automated Audit — v0.4.0 Post-Merge Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`0f7c3bf`, dirty=`33` (active Wave 2 manifest/bundle/ARM64 Jasmin wiring + `WARDEN-LOG.md`), worktrees=`11` (all 10 cell branches merged, `ahead=0`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1161 MiB`, `/dev/shm`=`244 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`574/636` (62 stale across 5 already-escalated ledgers), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified dirty manifest diffs clean)
- **Delta vs Tick 359:** **CLOSED `WD-MBTI-001`** (`libs/crypto_field/pkg.generated.mbti` refreshed; medium `3 -> 2`); `selune-wasm-signing` stale pins `30 -> 31/133` during active `wasm_manifest.json` / `worker_bundle_pin.mjs` rebuild; no new finding categories. Escalation: none (5 `WD-MARS-002` ledgers already escalated at Tick 359).
- **Counts:** critical=`0`, high=`21`, medium=`2`, improvement=`0`

## 2026-12-03T07:52:51Z — Tick 361 (Warden Automated Audit — v0.4.0 Post-Merge Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`0f7c3bf`, dirty=`39` (Wave 2 integration + all 5 `obligations.mars` refreshed + `WARDEN-LOG.md`), worktrees=`11` (all 10 cell branches merged, `ahead=0`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637` (**100% matched**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified all 5 refreshed `obligations.mars` diffs preserve every permanent row unchanged), commit identities=`21/21` valid
- **Delta vs Tick 360:** **CLOSED ALL `5x HIGH WD-MARS-002`** (`574/636 -> 637/637`; `high` dropped `21 -> 16`); zero non-baseline findings remain (only pre-freeze `4x WD-BENCH-001`, `12x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`16`, medium=`2`, improvement=`0`

## 2026-12-03T07:57:57Z — Tick 362 (Warden Automated Audit — v0.4.0 Wave 1 Integration Committed)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4b62e12` (`integrate C01-C10 Wave 1 handoffs, ARMv8-A Jasmin kernels, SafeGcd30 Lean proofs, and ELF freeze baseline`), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1` (all 10 cell worktrees `v040-c01..c10` cleaned up)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`22/22` valid
- **Delta vs Tick 361:** Wave 1 integration committed at `4b62e12`; worktrees `11 -> 1`; zero non-baseline findings (pre-freeze v0.3.2 receipt staleness `4x WD-BENCH-001`, `18x WD-QUINT-001`, `1x WD-KG-001`, plus host `1x WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`22`, medium=`2`, improvement=`0`

## 2026-12-03T08:03:00Z — Tick 363 (Warden Automated Audit — v0.4.0 Wave 2 Remote Verification)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4b62e12`, dirty=`2` (`receipts/sfc015-huginn-clone3-v040.json` + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `receipts/sfc015-huginn-clone3-v040.json` valid JSON, clean)
- **Delta vs Tick 362:** New huginn clone3 verification receipt landed (`receipts/sfc015-huginn-clone3-v040.json`); zero non-baseline findings (`4x WD-BENCH-001`, `18x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`22`, medium=`2`, improvement=`0`

## 2026-12-03T08:07:56Z — Tick 364 (Warden Automated Audit — v0.4.0 Wave 2 Remote Verification)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4b62e12`, dirty=`2` (`receipts/sfc015-huginn-clone3-v040.json` + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 363:** No delta (`4x WD-BENCH-001`, `18x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`22`, medium=`2`, improvement=`0`

## 2026-12-03T08:12:45Z — Tick 365 (Warden Automated Audit — v0.4.0 Wave 2 Remote Verification)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4b62e12`, dirty=`2` (`receipts/sfc015-huginn-clone3-v040.json` + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 364:** No delta (`4x WD-BENCH-001`, `18x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`22`, medium=`2`, improvement=`0`

## 2026-12-03T08:17:44Z — Tick 366 (Warden Automated Audit — v0.4.0 Wave 2 Receipt Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4b62e12`, dirty=`4` (`receipts/quint-controls-v032.json`, `receipts/sfc-rel-audit-v040.json`, `receipts/sfc015-huginn-clone3-v040.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `receipts/sfc-rel-audit-v040.json` diff clean)
- **Delta vs Tick 365:** **CLOSED ALL `18x HIGH WD-QUINT-001`** (`receipts/quint-controls-v032.json` regenerated; `high` dropped `22 -> 5`), **NEW `1x HIGH WD-BENCH-001`** (`receipts/quint-controls-v032.json` SHA-256 drift vs `rc-metrics-lock-v032.json`: live `266855ccabcc` != locked `59a885064c62`). Baseline `4x WD-BENCH-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### New Finding (Escalated)

1. **[HIGH] WD-BENCH-001:** `docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json` — locked SHA-256 for `receipts/quint-controls-v032.json` drifted after regeneration (`live=266855ccabcc != locked=59a885064c62`). Fix: synchronize `rc-metrics-lock-v032.json` (and any consumer SHA-256 pins such as `libs/silverfire_cat/errors_evidence.mbt`) alongside the v0.4.0 RC benchmark receipt refresh.

## 2026-12-03T08:22:48Z — Tick 367 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1` (Wave 2A receipts committed, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 4/4 clean at `b5b81d1` (`ahead=0`, `dirty=0`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 366:** Wave 2A landed (`4b62e12 -> b5b81d1`); 4 new Wave 2B worktrees (`v040-r01..r04`) added to read-only watch (`wt=5 <= 20`). Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:27:54Z — Tick 368 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1163 MiB`, `/dev/shm`=`245 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 1 active (`v040-r02`: `tools/jasmin/{test_jasmin_repro_gate,verify_raw_repro_v040}.sh`), 3 clean (`v040-r01`, `v040-r03`, `v040-r04`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 367:** `v040-r02` active on 2 Jasmin repro scripts; findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:32:57Z — Tick 369 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1164 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3 active (`v040-r02`: 3 [`verify_sfc_latency_gate.mjs`, `test_jasmin_repro_gate.sh`, `verify_raw_repro_v040.sh`], `v040-r03`: 2 [`envelope.mjs`, `opfs_wal.mjs`], `v040-r04`: 2 [`sfmt_pool.{c,h}`]; 7 touched files total), 1 clean (`v040-r01`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `r02`/`r03` diffs clean)
- **Delta vs Tick 368:** `v040-r03` and `v040-r04` now active on disjoint paths; findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:37:57Z — Tick 370 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 4/4 active (`v040-r01`: 13 [`crypto_{ecdsa,ffi,jasmin}` ARM64 ws_stack], `v040-r02`: 4, `v040-r03`: 5, `v040-r04`: 3; 25 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `r02`/`r03` diffs clean)
- **Delta vs Tick 369:** `v040-r01` now active (4/4 Wave 2B cells active across 25 strictly disjoint paths); findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:42:53Z — Tick 371 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 4/4 active (`v040-r01`: 18, `v040-r02`: 4, `v040-r03`: 8, `v040-r04`: 4 [incl. `safegcd30.mbt`]; 34 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `r01` doc & `r03` tests strengthen `closesWasmSign048=false` / `narrowsWasmSign048=false` assertions)
- **Delta vs Tick 370:** +9 files across `r01`/`r03`/`r04`; all 34 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:47:54Z — Tick 372 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 1/4 committed cleanly (`v040-r03` `1f25b63` [14 files, valid identity]), 3 active (`v040-r01`: 24, `v040-r02`: 6, `v040-r04`: 7; 51 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 371:** `v040-r03` committed `1f25b63` cleanly; +17 files across `r01`/`r02`/`r03`/`r04`, all 51 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:52:54Z — Tick 373 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1165 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 1/4 committed (`v040-r03` `1f25b63` [14]), 3 active (`v040-r01`: 25 [incl. untracked `test_mbcrypto` test binary], `v040-r02`: 7, `v040-r04`: 8 [incl. `spec/SafeGcd30Proofs.lean`]; 54 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 372:** +3 files across `r01`/`r02`/`r04`; all 54 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T08:57:53Z — Tick 374 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1163 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 1/4 committed (`v040-r03` `1f25b63` [14]), 3 active (`v040-r01`: 24 [`test_mbcrypto` cleaned], `v040-r02`: 7, `v040-r04`: 8; 53 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 373:** `v040-r01` removed temp test binary; all 53 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:02:56Z — Tick 375 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`v040-r01` `268c676` [24], `v040-r02` `a15fd7d` [7], `v040-r03` `1f25b63` [14] — all `dirty=0`, valid identity), 1 active (`v040-r04`: 8 files); 53 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 374:** `v040-r01` and `v040-r02` committed cleanly; all 53 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:07:54Z — Tick 376 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`v040-r01` `268c676` [24], `v040-r02` `a15fd7d` [7], `v040-r03` `1f25b63` [14]), 1 active (`v040-r04`: 9 files [+`selune-v040-silverfire-closure/obligations.mars`]; verified zero `sorry`/`admit`/`axiom` in `spec/SafeGcd30Proofs.lean` and clean `SFC-021` + non-vacuous `witness`/`drop` controls); 54 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 375:** `v040-r04` updated `obligations.mars` with reachable-block `SafeGcdLimbBounds` proof & pins; all 54 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:12:53Z — Tick 377 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`r01` `268c676`, `r02` `a15fd7d`, `r03` `1f25b63`), 1 verifying (`r04`: 9 files); 54 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 376:** No delta (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:17:56Z — Tick 378 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`r01` `268c676`, `r02` `a15fd7d`, `r03` `1f25b63`), 1 active (`r04`: 9 files, `SafeGcd30Proofs.lean` 232314 B at `09:15:21Z` & `obligations.mars` at `09:16:05Z`); 54 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 377:** `r04` actively refining Lean proof & MARS ledger; all 54 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:22:54Z — Tick 379 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`r01` `268c676`, `r02` `a15fd7d`, `r03` `1f25b63`), 1 active (`r04`: 9 files, `SafeGcd30Proofs.lean` updated to 232956 B at `09:21:57Z`); 54 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 378:** `r04` actively updating `SafeGcd30Proofs.lean`; all 54 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:28:13Z — Tick 380 (Warden Automated Audit — v0.4.0 Wave 2B 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`b5b81d1`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r01..v040-r04`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r01..v040-r04`):** 3/4 committed cleanly (`r01` `268c676`, `r02` `a15fd7d`, `r03` `1f25b63`), 1 active (`r04`: 9 files, `SafeGcd30Proofs.lean` 232963 B at `09:28:17Z`, `obligations.mars` at `09:25:54Z`); 54 touched files total; `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 379:** `r04` actively polishing `SafeGcd30Proofs.lean` & `obligations.mars`; all 54 paths strictly disjoint. Findings unchanged (`5x HIGH WD-BENCH-001` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

## 2026-12-03T09:32:55Z — Tick 381 (Warden Automated Audit — v0.4.0 Round 1 Remediation Merge)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4186d99` (`Merge v0.4.0 Round 1 audit remediation cells (R1-R4)`), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`2` (dropped to `1` immediately after tick as `v040-r04` cleanup completed)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`247 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`576/637` (**61 stale across 5 ledgers**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, `spec/SafeGcd30Proofs.lean` `sorry`/`admit`/`axiom`=`0`, commit identities=`5/5` valid
- **Delta vs Tick 380:** All 4 Round 1 remediation cells (`R1-R4`) merged cleanly into `master` (`4186d99`); **NEW `5x HIGH WD-MARS-002`** (61/637 stale pins), **NEW `3x HIGH WD-QUINT-001`** (`receipts/quint-controls-v032.json` stale after `4186d99` + 2 omitted paths), **NEW `1x MEDIUM WD-MBTI-001`** (`libs/crypto_field/pkg.generated.mbti`), **NEW `1x MEDIUM WD-GIT-001`** (3 stale landed branches `v040-sfc-r01..r03`). Pre-existing `5x WD-BENCH-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`13`, medium=`4`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002:** `openspec/changes/selune-ecdsa/obligations.mars:400` — 12/128 stale (first: `libs/crypto_field/secp256k1.mbt`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
2. **[HIGH] WD-MARS-002:** `openspec/changes/selune-jasmin-silverfire/obligations.mars:201` — 5/46 stale (first: `libs/crypto_ffi/csrc/mbcrypto.c`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
3. **[HIGH] WD-MARS-002:** `openspec/changes/selune-wasm-signing/obligations.mars:201` — 28/133 stale (first: `bindings/wasm-signer/src/envelope.mjs`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
4. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v030/verification/multicore/obligations.mars:196` — 3/28 stale (first: `libs/silverfire_mt/csrc/sfmt_pool.c`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
5. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v040-silverfire-closure/obligations.mars:173` — 13/26 stale (first: `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
6. **[HIGH] WD-QUINT-001 (x3):** `receipts/quint-controls-v032.json` stale (`4b62e1207bf2 -> 4186d997a97c`, 52 non-evidence paths) + 2 omitted paths (`libs/crypto_custody/scripts/test_cc_wrapper.sh`, `libs/crypto_ffi/sfj_ct_deps/sfj_arm64_ws_stack_s.h`). Fix: regenerate via `./spec/run_quint_controls.sh` and sync `rc-metrics-lock-v032.json`.
7. **[MEDIUM] WD-MBTI-001:** `libs/crypto_field/pkg.generated.mbti` older than `libs/crypto_field/p256.mbt`. Fix: run `moon info` in `libs/crypto_field`.
8. **[MEDIUM] WD-GIT-001:** 3 landed stale local branches (`v040-sfc-r01`, `v040-sfc-r02`, `v040-sfc-r03`). Fix: delete with `git branch -d`.

## 2026-12-03T09:37:46Z — Tick 382 (Warden Automated Audit — v0.4.0 Post-R1 Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4186d99`, dirty=`6` (5 `tools/binsec/` spec/test edits + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1162 MiB`, `/dev/shm`=`246 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`576/637` (61 stale, already escalated), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified dirty `tools/binsec/` diffs clean)
- **Delta vs Tick 381:** **CLOSED `WD-MBTI-001`** and **CLOSED `WD-GIT-001`** (`medium` dropped `4 -> 2`, `wt=1`); remaining `13x HIGH` (`5x WD-MARS-002`, `5x WD-BENCH-001`, `3x WD-QUINT-001`) already escalated. Escalation: none.
- **Counts:** critical=`0`, high=`13`, medium=`2`, improvement=`0`

## 2026-12-03T09:42:44Z — Tick 383 (Warden Automated Audit — v0.4.0 Post-R1 Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4186d99`, dirty=`12` (all 5 `obligations.mars` refreshed + `release-manifest.json` + 5 `tools/binsec/` files + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`248 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637` (**100% matched**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified all 5 `obligations.mars` & `release-manifest.json` diffs preserve every permanent row)
- **Delta vs Tick 382:** **CLOSED ALL `5x HIGH WD-MARS-002`** (`576/637 -> 637/637`; `high` dropped `13 -> 8`); remaining `8x HIGH` (`5x WD-BENCH-001`, `3x WD-QUINT-001`) + `2x MEDIUM` (`WD-KG-001`, `WD-HOST-TMP`) already tracked/escalated. Escalation: none.
- **Counts:** critical=`0`, high=`8`, medium=`2`, improvement=`0`

## 2026-12-03T09:47:45Z — Tick 384 (Warden Automated Audit — v0.4.0 Post-R1 Integration)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4186d99`, dirty=`12` (5 `obligations.mars` + `release-manifest.json` + 5 `tools/binsec/` + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1167 MiB`, `/dev/shm`=`248 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 383:** No delta (`5x HIGH WD-BENCH-001`, `3x HIGH WD-QUINT-001`, `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`8`, medium=`2`, improvement=`0`

## 2026-12-03T09:52:45Z — Tick 385 (Warden Automated Audit — v0.4.0 Post-R1 Verification)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4186d99`, dirty=`12`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`248 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 384:** No delta (`5x HIGH WD-BENCH-001`, `3x HIGH WD-QUINT-001`, `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`8`, medium=`2`, improvement=`0`

## 2026-12-03T09:57:46Z — Tick 386 (Warden Automated Audit — v0.4.0 Frozen Code Cut `1d7cd3e`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`1d7cd3e` (`chore(release): freeze v0.4.0 Silverfire Closure post-remediation integration`, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`29/29` valid
- **Delta vs Tick 385:** Frozen code commit landed cleanly (`4186d99 -> 1d7cd3e`); working tree clean aside from `WARDEN-LOG.md`; remaining `8x HIGH` (`5x WD-BENCH-001`, `3x WD-QUINT-001`) + `2x MEDIUM` (`WD-KG-001`, `WD-HOST-TMP`) awaiting final frozen-tree evidence refresh. Escalation: none.
- **Counts:** critical=`0`, high=`8`, medium=`2`, improvement=`0`

## 2026-12-03T10:02:50Z — Tick 387 (Warden Automated Audit — v0.4.0 Frozen-Tree Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`1d7cd3e`, dirty=`3` (`ecdsa-native-ct-receipt.json`, `ecdsa-native-ct-saturated-receipt.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`633/637` (**4 stale**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 386:** Fresh CT receipts regenerated on frozen `1d7cd3e`, surfacing **NEW `2x HIGH WD-MARS-002`** + **NEW `2x HIGH WD-BENCH-001`** (`high` `8 -> 12`). Pre-existing `5x WD-BENCH-001`, `3x WD-QUINT-001`, `1x WD-KG-001`, `1x WD-HOST-TMP` unchanged. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`12`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002:** `openspec/changes/selune-ecdsa/obligations.mars:1544` — 3/128 stale (`ecdsa-native-ct-receipt.json` expected `36e2905251a1`, actual `f5f90d062bfc`). Fix: update 64-hex receipt pins and verify with `./bin/selune mars check --fresh`.
2. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v030/verification/multicore/obligations.mars:403` — 1/28 stale (`ecdsa-native-ct-saturated-receipt.json` expected `432e55e6f27d`, actual `61b934bfe55f`). Fix: update 64-hex receipt pin and verify with `./bin/selune mars check --fresh`.
3. **[HIGH] WD-BENCH-001 (x2):** `docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json` — SHA-256 drift on freshly regenerated `ecdsa-native-ct-receipt.json` (`f5f90d062bfc` != `36e2905251a1`) and `ecdsa-native-ct-saturated-receipt.json` (`61b934bfe55f` != `432e55e6f27d`). Fix: synchronize `rc-metrics-lock-v032.json` alongside the final v0.4.0 receipt bundle.

## 2026-12-03T10:07:49Z — Tick 388 (Warden Automated Audit — v0.4.0 Frozen-Tree Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`1d7cd3e`, dirty=`4` (`libs/silverfire_ct/objdump_audit.mbt`, `ecdsa-native-ct-receipt.json`, `ecdsa-native-ct-saturated-receipt.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`633/637` (4 stale, already escalated), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 387:** **NEW `1x MEDIUM WD-MBTI-001`** (`libs/silverfire_ct/pkg.generated.mbti` older than `libs/silverfire_ct/objdump_audit.mbt`; fix: run `moon info` in `libs/silverfire_ct`). All `12x HIGH` findings unchanged in category (already escalated). Escalation: none (`MEDIUM` only).
- **Counts:** critical=`0`, high=`12`, medium=`3`, improvement=`0`

## 2026-12-03T10:12:46Z — Tick 389 (Warden Automated Audit — v0.4.0 Dual-Host CT Evidence Sync)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`1d7cd3e`, dirty=`7` (all 4 muninn+huginn CT receipts + `libs/silverfire_ct/objdump_audit.mbt` + `libs/silverfire_cat/errors_evidence.mbt` + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`631/637` (6 stale mid-refresh), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 388:** Huginn CT receipts + `errors_evidence.mbt` actively syncing (`WD-BENCH-001` `7 -> 10` mid-sync before `rc-metrics-lock-v032.json` update; `WD-MBTI-001` `1 -> 2` adding `libs/silverfire_cat/pkg.generated.mbti`). Escalation: held while in-flight receipt sync completes (already escalated at Tick 387).
- **Counts:** critical=`0`, high=`15`, medium=`4`, improvement=`0`

## 2026-12-03T10:17:46Z — Tick 390 (Warden Automated Audit — v0.4.0 Frozen-Tree Receipt Closure)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`3ff761b` (`classify SafeGCD30 SFC-022 helpers, refresh 4/4 dual-host CT receipts, and pin frozen Wycheproof binaries`, valid identity), dirty=`3` (`formal-bridge-impl-receipt.json`, `receipts/quint-controls-v032.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`622/637` (**15 stale across 5 `.mars` ledgers**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`30/30` valid
- **Delta vs Tick 389:** **CLOSED ALL `3x HIGH WD-QUINT-001`** (`receipts/quint-controls-v032.json` regenerated on `3ff761b`) and closed prior 4 CT-receipt `WD-MARS-002` pins; **NEW `5x HIGH WD-MARS-002`** (15 stale pins referencing freshly regenerated `formal-bridge-impl-receipt.json` `c228a663765d -> d1df7c59a76d`); `10x HIGH WD-BENCH-001` + `2x MEDIUM WD-MBTI-001` (`libs/silverfire_ct`, `libs/silverfire_cat`) + `WD-KG-001` + `WD-HOST-TMP` remain. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`15`, medium=`4`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002 (x5, 15 pins):** Regenerated `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`c228a663765d -> d1df7c59a76d`) staled pins in:
   - `spec/SELUNE.mars:688` (1/18)
   - `openspec/changes/selune-v030/obligations.mars:2004` (5/32)
   - `openspec/changes/selune-ecdsa/obligations.mars:1580` (3/128)
   - `openspec/changes/selune-cardano-ledger/obligations.mars:452` (1/80)
   - `openspec/changes/selune-v030/verification/multicore/obligations.mars:424` (5/28)
   - **Fix:** Update 64-hex SHA-256 pins across all 5 `.mars` ledgers and verify with `./bin/selune mars check --fresh` (also run `moon info` in `libs/silverfire_ct` and `libs/silverfire_cat` for `2x MEDIUM WD-MBTI-001`, and sync `rc-metrics-lock-v032.json`).

## 2026-12-03T10:22:44Z — Tick 391 (Warden Automated Audit — v0.4.0 Frozen-Tree RC Benchmarks)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c269350` (`regenerate formal-bridge replay receipt and sync MARS pins`, valid identity), dirty=`6` (`quint-controls-v032.json`, `v032-rc-bench-{huginn,muninn}.json`, `sfc-latency-attribution{,-huginn}-v040.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637` (**100% matched**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`31/31` valid
- **Delta vs Tick 390:** **CLOSED ALL `5x HIGH WD-MARS-002`** (`622/637 -> 637/637`) and **CLOSED BOTH `2x MEDIUM WD-MBTI-001`** (`medium` `4 -> 2`); **NEW `HIGH WD-BENCH-001` provenance bug** (`receipts/v032-rc-bench-muninn.json` wrote commit SHA `c269350822a9...` into `provenance.tree_sha` instead of git tree SHA `01774d296aa7...`), **NEW `HIGH WD-BENCH-001` empty file** (`receipts/v032-rc-bench-huginn.json` 0 B + `sfc-latency-attribution-huginn-v040.json` 0 B since `03:18`), and **NEW `1x HIGH WD-QUINT-001`** (`receipts/quint-controls-v032.json` stale `3ff761b -> c269350` due to `multicore/obligations.mars`). **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`13`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-BENCH-001 (provenance tree_sha bug):** `receipts/v032-rc-bench-muninn.json` has `provenance.tree_sha = "c269350822a9ec9bedc52c5863b5ecea81eafa5e"` (the **commit** SHA of `c269350`) instead of `git rev-parse c269350^{tree}` (`01774d296aa7a246e725f961ae24663935022ed5`). Even after updating `rc-metrics-lock-v032.json`, Warden will fail `git_head/git_tree_sha pair does not match repo git object`. Fix: re-run/record with `HEAD^{tree}` (`01774d296aa7a246e725f961ae24663935022ed5`) on both muninn and huginn.
2. **[HIGH] WD-BENCH-001 (0-byte huginn receipts):** `receipts/v032-rc-bench-huginn.json` and `receipts/sfc-latency-attribution-huginn-v040.json` are both 0 bytes (mtime `03:18` MDT / `10:18Z`, SHA-256 `e3b0c44298fc`). Check whether huginn remote job is still streaming or failed silently.
3. **[HIGH] WD-QUINT-001:** `receipts/quint-controls-v032.json` (`head=3ff761b0a9ff`) is now stale against `HEAD=c269350822a9` (changed 2 non-evidence paths, first: `openspec/changes/selune-v030/verification/multicore/obligations.mars`). Fix: regenerate on `c269350` via `./spec/run_quint_controls.sh` and sync `rc-metrics-lock-v032.json`.

## 2026-12-03T10:27:50Z — Tick 392 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c269350`, dirty=`7` (`rc-metrics-lock-v032.json`, `quint-controls-v032.json`, `v032-rc-bench-{huginn,muninn}.json`, `sfc-latency-attribution{,-huginn}-v040.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, both dual-host `sfc-latency-attribution` receipts verified valid JSON (27904 B / 27936 B)
- **Delta vs Tick 391:** **ALL `13x HIGH` FINDINGS CLOSED (`high` `13 -> 0`)** — `12x WD-BENCH-001` (tree_sha fixed, huginn populated, `rc-metrics-lock-v032.json` synced) and `1x WD-QUINT-001` resolved! Only `2x MEDIUM` remain (`WD-KG-001`, pre-existing host `WD-HOST-TMP`). Standard Warden gate is GREEN (`0C/0H`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:32:53Z — Tick 393 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`c269350`, dirty=`7`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 392:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:38:09Z — Tick 394 (Warden Automated Audit — v0.4.0 Evidence Bundle Committed `e50f468`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468` (`capture frozen c269350 Wave 2B dual-host receipts`, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`32/32` valid
- **Delta vs Tick 393:** Evidence bundle committed cleanly (`c269350 -> e50f468`); gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:42:44Z — Tick 395 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 394:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:47:49Z — Tick 396 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`247 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 395:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:52:50Z — Tick 397 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1166 MiB`, `/dev/shm`=`249 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 4/4 clean at `e50f468` (`ahead=0`, `dirty=0`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 396:** 4 new Round 2 remediation worktrees (`v040-r2-1..4`) launched and added to read-only watch (`wt=5 <= 20`). Gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T10:57:58Z — Tick 398 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 4/4 clean at `e50f468` (`ahead=0`, `dirty=0`); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 397:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:02:52Z — Tick 399 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 4/4 active (`r2-1`: 3 [`opfs_wal.mjs`, `signing_core.mjs`, `signing_worker.mjs`], `r2-2`: 1 [`sfmt_pool.h`], `r2-3`: 2 [`run_huginn_full_wire_p256.sh`, `test_jasmin_repro_gate.sh`], `r2-4`: 6 [`crypto_curve/`, `crypto_field/`]; 12 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `r2-1` diffs clean)
- **Delta vs Tick 398:** All 4 Round 2 cells now active across 12 strictly disjoint paths; `master` gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:08:02Z — Tick 400 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1168 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 1/4 committed cleanly (`r2-1` `f537c41` [10 files, valid identity]), 3 active (`r2-2`: 3, `r2-3`: 2, `r2-4`: 10 [incl. `libs/crypto_field/pkg.generated.mbti`]; 25 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `r2-4` doc diff clean)
- **Delta vs Tick 399:** `r2-1` committed `f537c41` cleanly; +13 files across `r2-1..r2-4`, all 25 paths strictly disjoint; `master` gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:12:55Z — Tick 401 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1167 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 2/4 committed cleanly (`r2-1` `f537c41` [10], `r2-3` `0d384ae` [2] — valid identity), 2 active (`r2-2`: 5, `r2-4`: 14; 31 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 400:** `r2-3` committed `0d384ae` cleanly; +6 files across `r2-2`/`r2-4`, all 31 paths strictly disjoint; `master` gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:17:52Z — Tick 402 (Warden Automated Audit — v0.4.0 Round 2 Remediation 4-Cell Swarm)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`e50f468`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`5` (`master` + `v040-r2-1..v040-r2-4`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1166 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Worktrees (`v040-r2-1..v040-r2-4`):** 3/4 committed cleanly (`r2-1` `f537c41` [10], `r2-2` `f6e2037` [5], `r2-3` `0d384ae` [2] — valid identity), 1 active (`r2-4`: 15 [+`objdump_audit.mbt`]; 32 touched files total); `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 401:** `r2-2` committed `f6e2037` cleanly; all 32 paths strictly disjoint; `master` gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:23:02Z — Tick 403 (Warden Automated Audit — v0.4.0 Round 2 Remediation Merge `21124e1`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`21124e1` (`Merge v0.4.0 Round 2 audit remediation cells (R2-1..R2-4)`, valid identity), dirty=`5` (`wycheproof_native_wbtest.mbt`, `release-manifest.json`, `formal-bridge-impl-receipt.json`, `wycheproof-fast-reject-v032.json`, `WARDEN-LOG.md`), worktrees=`1` (all 4 `v040-r2-1..4` worktrees & branches cleaned up, `WD-GIT-001=0`, `WD-MBTI-001=0`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`564/637` (**73 stale across 8 `.mars` ledgers**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`37/37` valid
- **Delta vs Tick 402:** Round 2 cells merged cleanly (`e50f468 -> 21124e1`), surfacing **NEW `8x HIGH WD-MARS-002`** (73/637 stale pins), **NEW `4x HIGH WD-BENCH-001`** (`v032-rc-bench-{huginn,muninn}.json` stale `c269350 -> 21124e1`), and **NEW `1x HIGH WD-QUINT-001`** (`quint-controls-v032.json` stale `c269350 -> 21124e1`); `2x MEDIUM` (`WD-KG-001`, host `WD-HOST-TMP`) unchanged. **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`13`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002 (x8, 73 pins):** Stale 64-hex `code_pin`s across `openspec/changes/selune-ecdsa/obligations.mars:400` (24/128), `spec/SELUNE.mars:688` (1/18), `openspec/changes/selune-jasmin-silverfire/obligations.mars:201` (3/46), `openspec/changes/selune-wasm-signing/obligations.mars:288` (16/133), `openspec/changes/selune-v030/verification/multicore/obligations.mars:196` (8/28), `openspec/changes/selune-v040-silverfire-closure/obligations.mars:173` (15/26), `openspec/changes/selune-v030/obligations.mars:2004` (5/32), and `openspec/changes/selune-cardano-ledger/obligations.mars:452` (1/80). Fix: refresh 64-hex pins and verify with `./bin/selune mars check --fresh` BEFORE cutting the final frozen-code commit.
2. **[HIGH] WD-BENCH-001 (x4):** `receipts/v032-rc-bench-{huginn,muninn}.json` stale (`c269350822a9 -> 21124e130c56`, 31 non-evidence paths). Fix: re-run on the final frozen-code commit (using `HEAD^{tree}` for `provenance.tree_sha`) and sync `rc-metrics-lock-v032.json`.
3. **[HIGH] WD-QUINT-001 (x1):** `receipts/quint-controls-v032.json` stale (`c269350822a9 -> 21124e130c56`, 31 non-evidence paths). Fix: regenerate via `./spec/run_quint_controls.sh` on the final frozen-code commit and sync `rc-metrics-lock-v032.json`.

## 2026-12-03T11:27:50Z — Tick 404 (Warden Automated Audit — v0.4.0 Post-R2 Receipt Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`21124e1`, dirty=`6` (+`ecdsa-native-ct-receipt.json` freshly regenerated), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`562/637` (75 stale mid-refresh across 8 already-escalated ledgers), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 403:** Fresh `ecdsa-native-ct-receipt.json` regenerated (`88f323007df5 -> 8c469f096063`, `WD-BENCH-001` `4 -> 5`, `selune-ecdsa` stale pins `24 -> 26`); zero new finding categories. Escalation: held while in-flight receipt sync completes.
- **Counts:** critical=`0`, high=`14`, medium=`2`, improvement=`0`

## 2026-12-03T11:32:46Z — Tick 405 (Warden Automated Audit — v0.4.0 Frozen Code Cut `097e17d`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`097e17d` (`freeze v0.4.0 post-R2 code, dual-host CT receipts, and MARS pins`, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`250 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637` (**100% matched**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`38/38` valid
- **Delta vs Tick 404:** **CLOSED ALL `8x HIGH WD-MARS-002`** (`562/637 -> 637/637`) at clean frozen code commit `097e17d`; remaining `10x HIGH` (`9x WD-BENCH-001` [4 CT lock drifts + 1 consumer lock + 4 stale RC bench] + `1x WD-QUINT-001`) + `2x MEDIUM` (`WD-KG-001`, host `WD-HOST-TMP`) awaiting final `097e17d` evidence pass. Escalation: none.
- **Counts:** critical=`0`, high=`10`, medium=`2`, improvement=`0`

## 2026-12-03T11:37:46Z — Tick 406 (Warden Automated Audit — v0.4.0 Frozen-Tree `097e17d` Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`097e17d`, dirty=`4` (`quint-controls-v032.json`, `sfc-latency-attribution-v040.json`, `v032-rc-bench-muninn.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 405:** **CLOSED `WD-QUINT-001`** (`receipts/quint-controls-v032.json` regenerated on `097e17d`); **NEW recurring `HIGH WD-BENCH-001` provenance bug** (`receipts/v032-rc-bench-muninn.json` again wrote commit SHA `097e17d08d63...` into `provenance.tree_sha` instead of `097e17d^{tree}` `6d1138c7d472...`; candidate for SIM promotion on `run_bench.mjs`). **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`11`, medium=`2`, improvement=`0`

### New Finding (Escalated)

1. **[HIGH] WD-BENCH-001 (recurring `provenance.tree_sha` = commit SHA bug):** `receipts/v032-rc-bench-muninn.json` recorded `provenance.tree_sha = "097e17d08d6384f2210c8627cfa5e700134e1db4"` (commit SHA) instead of `git rev-parse 097e17d^{tree}` (`6d1138c7d472dae5bb1c4c7440f06bfc8f073c4b`). Fix: set `provenance.tree_sha` to `6d1138c7d472dae5bb1c4c7440f06bfc8f073c4b` for both muninn and huginn receipts (and record `run_bench.mjs` `HEAD` vs `HEAD^{tree}` fix as SIM candidate) before syncing `rc-metrics-lock-v032.json`.

## 2026-12-03T11:42:51Z — Tick 407 (Warden Automated Audit — v0.4.0 Post-R2 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`097e17d`, dirty=`7` (`rc-metrics-lock-v032.json`, `quint-controls-v032.json`, `v032-rc-bench-{huginn,muninn}.json`, `sfc-latency-attribution{,-huginn}-v040.json`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 406:** **ALL `11x HIGH WD-BENCH-001` CLOSED (`high` `11 -> 0`)** — dual-host `097e17d^{tree}` provenance fixed and `rc-metrics-lock-v032.json` synced. Standard Warden gate is GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:47:46Z — Tick 408 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`097e17d`, dirty=`9` (+`receipts/sfc-rel-audit-v040.json` and `tools/jasmin/run_huginn_full_wire_p256.sh` [+76/-8]), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1161 MiB`, `/dev/shm`=`252 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0` (verified `receipts/sfc-rel-audit-v040.json` diff clean)
- **Delta vs Tick 407:** Gate stays GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`); note `tools/jasmin/run_huginn_full_wire_p256.sh` is modified on top of frozen `097e17d` (non-evidence path: committing it will require refreshing `v032-rc-bench` + `quint-controls` if not excluded). Escalation: none (`0C/0H`).
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:52:54Z — Tick 409 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`097e17d`, dirty=`9`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1160 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 408:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T11:57:49Z — Tick 410 (Warden Automated Audit — v0.4.0 Frozen-Tree `bd0dc3a` Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bd0dc3a` (`validate exact all-pass calibration XOR chain in SFC-013 full-wire P-256 comparator`, valid identity), dirty=`8` (evidence bundle + `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`39/39` valid
- **Delta vs Tick 409:** `bd0dc3a` committed cleanly; `WD-QUINT-001=0`; **6x `HIGH WD-BENCH-001`** active mid-refresh (`receipts/v032-rc-bench-muninn.json` 3rd recurrence of `run_bench.mjs` writing commit SHA `bd0dc3a9cfcb...` into `provenance.tree_sha` instead of `bd0dc3a^{tree}` `28272c61d8a5...`, plus huginn bench & `rc-metrics-lock-v032.json` pending sync). **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`6`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-BENCH-001 (x6, `provenance.tree_sha` recurrence + lock sync):** `receipts/v032-rc-bench-muninn.json` recorded commit SHA `bd0dc3a9cfcb14e79aaf15ab5cf1180a5f491f5e` in `provenance.tree_sha` instead of `git rev-parse bd0dc3a^{tree}` (`28272c61d8a5dae79e551862be91df32f01132d8`). Fix: use `28272c61d8a5dae79e551862be91df32f01132d8` for both muninn & huginn receipts and sync `docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json`.

## 2026-12-03T12:02:47Z — Tick 411 (Warden Automated Audit — v0.4.0 Frozen-Tree `bd0dc3a` Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bd0dc3a`, dirty=`8`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 410:** No delta (`6x HIGH WD-BENCH-001` already escalated at Tick 410, awaiting huginn bench & lock sync; `2x MEDIUM` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`6`, medium=`2`, improvement=`0`

## 2026-12-03T12:07:54Z — Tick 412 (Warden Automated Audit — v0.4.0 Frozen-Tree `bd0dc3a` Evidence Refresh)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`bd0dc3a`, dirty=`9` (+`receipts/sfc013-huginn-full-wire-p256-v040.json` `verdict=PASS`, valid JSON, clean), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`255 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 411:** Fresh `sfc013-huginn-full-wire-p256-v040.json` landed (`PASS`); `6x HIGH WD-BENCH-001` (already escalated at Tick 410) + `2x MEDIUM` unchanged. Escalation: none.
- **Counts:** critical=`0`, high=`6`, medium=`2`, improvement=`0`

## 2026-12-03T12:12:45Z — Tick 413 (Warden Automated Audit — v0.4.0 Evidence Bundle Committed `9d91009`, Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9d91009` (`record v0.4.0 post-R2 dual-host receipts, live SFC-013, and RC metrics lock`, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`40/40` valid
- **Delta vs Tick 412:** **ALL `6x HIGH WD-BENCH-001` CLOSED (`high` `6 -> 0`)** and evidence bundle committed cleanly (`bd0dc3a -> 9d91009`); gate GREEN (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T12:17:45Z — Tick 414 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9d91009`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 413:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T12:22:47Z — Tick 415 (Warden Automated Audit — v0.4.0 Gate Green `0C/0H`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9d91009`, dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 414:** No delta (`0C/0H/2M`: `WD-KG-001`, host `WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`0`

## 2026-12-03T12:27:55Z — Tick 416 (Warden Automated Audit — v0.4.0 Round 3 Surgical Fixes)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9d91009`, dirty=`4` (`sfmt_pool.c`, `test_sfmt_clone3_isolation.c`, `run_huginn_full_wire_p256.sh`, `WARDEN-LOG.md`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`630/637` (**7 stale across 2 ledgers**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 415:** Round 3 edits to `sfmt_pool.c` + `test_sfmt_clone3_isolation.c` + `run_huginn_full_wire_p256.sh` surfaced **NEW `2x HIGH WD-MARS-002`** (`7/637` stale pins for `libs/silverfire_mt/csrc/sfmt_pool.c` `8bd87787cba7 -> d5764e018e9f`). **Escalated to coordinator.**
- **Counts:** critical=`0`, high=`2`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v040-silverfire-closure/obligations.mars:666` — 5/26 stale (`libs/silverfire_mt/csrc/sfmt_pool.c`, expected `8bd87787cba7`, actual `d5764e018e9f`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.
2. **[HIGH] WD-MARS-002:** `openspec/changes/selune-v030/verification/multicore/obligations.mars:196` — 2/28 stale (`libs/silverfire_mt/csrc/sfmt_pool.c`, expected `8bd87787cba7`, actual `d5764e018e9f`). Fix: refresh 64-hex SHA-256 pins and verify with `./bin/selune mars check --fresh`.

## 2026-12-03T12:32:48Z — Tick 417 (Warden Automated Audit — v0.4.0 Round 3 Verification)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`9d91009`, dirty=`5` (+`receipts/wycheproof-fast-reject-v032.json`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%`, `/tmp`=`1161 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`630/637` (7 stale, already escalated at Tick 416), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 416:** `receipts/wycheproof-fast-reject-v032.json` refreshed; findings unchanged (`2x HIGH WD-MARS-002` [already escalated], `1x MEDIUM WD-KG-001`, `1x MEDIUM WD-HOST-TMP`). Escalation: none.
- **Counts:** critical=`0`, high=`2`, medium=`2`, improvement=`0`

## 2026-12-03T12:37:47Z — Tick 418 (Warden Automated Audit — v0.4.0 Frozen Code Cut `3426110`)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`3426110` (`close R2-2 unidentified startup quarantine retention and R2-3 SFC-013 Git tree replay binding`, valid identity), dirty=`1` (`docs/warden/WARDEN-LOG.md`), worktrees=`2` (`master` + clean detached RAM worktree `/mnt/ai-scratch/selune-v040-rc-wt`)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637` (**100% matched**), mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`, commit identities=`41/41` valid
- **Delta vs Tick 417:** **CLOSED `2x HIGH WD-MARS-002`** (`630/637 -> 637/637`); `3426110` advanced 5 non-evidence paths past `bd0dc3a`, surfacing `4x HIGH WD-BENCH-001` + `1x HIGH WD-QUINT-001` (currently regenerating via `/mnt/ai-scratch/selune-v040-rc-wt`; `3426110^{tree}` = `5d88622b4d537aec21c1be95bc2619f6cb89bafa`). **Escalated with exact tree SHA.**
- **Counts:** critical=`0`, high=`5`, medium=`2`, improvement=`0`

### New Findings (Escalated)

1. **[HIGH] WD-BENCH-001 (x4) & WD-QUINT-001 (x1):** `receipts/v032-rc-bench-{huginn,muninn}.json` and `receipts/quint-controls-v032.json` stale (`bd0dc3a9cfcb -> 34261109124b`, 5 non-evidence paths). Fix: regenerate on `3426110` with `provenance.tree_sha = 5d88622b4d537aec21c1be95bc2619f6cb89bafa` (`3426110^{tree}`) and sync `rc-metrics-lock-v032.json` (+ remove `/mnt/ai-scratch/selune-v040-rc-wt` when done).

## 2026-12-03T12:42:45Z — Tick 419 (Warden Automated Audit — v0.4.0 Frozen-Tree `3426110` Evidence Sync)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`3426110`, dirty=`4` (`quint-controls-v032.json`, `v032-rc-bench-{huginn,muninn}.json`, `WARDEN-LOG.md`), worktrees=`1` (`/mnt/ai-scratch/selune-v040-rc-wt` cleaned up)
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1159 MiB`, `/dev/shm`=`251 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 418:** **CLOSED `WD-QUINT-001`** and removed temporary RC worktree (`wt` `2 -> 1`); both `v032-rc-bench-{huginn,muninn}.json` landed fresh awaiting `provenance.tree_sha` (`5d88622b4d53...`) fix + `rc-metrics-lock-v032.json` sync (`7x HIGH WD-BENCH-001`, already escalated at Tick 418). Escalation: held mid-sync.
- **Counts:** critical=`0`, high=`7`, medium=`2`, improvement=`0`

## 2026-12-03T12:47:54Z — Tick 420 (Warden Automated Audit — v0.4.0 Frozen-Tree `3426110` Evidence Sync)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`3426110`, dirty=`4`, worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`39%`, `/tmp`=`1159 MiB`, `/dev/shm`=`252 MiB`
- **Assurance Checks:** CAG=`36/36`, receipts=`31/31`, MARS pins=`637/637`, mirrors=`4/4`
- **Hygiene:** `.py`=`0`, attribution=`0`, collisions=`0`, `SFC-021`=`0`
- **Delta vs Tick 419:** No delta (`7x HIGH WD-BENCH-001` already escalated at Tick 418; `2x MEDIUM` unchanged). Escalation: none.
- **Counts:** critical=`0`, high=`7`, medium=`2`, improvement=`0`

## 2026-12-03T12:53:36Z — Tick 421 (Warden Final Gate & Session Close — Selûne v0.4.0 Silverfire Closure)

- **Repo:** `/home/hoskinson/moonbit-agentic-platform` HEAD=`4f45ccc` (evidence commit on frozen code `3426110`; 42/42 commits verified `Charles Hoskinson <charles.hoskinson@gmail.com>`), worktrees=`1`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`38%` (session peak `39%`), `/tmp`=`1159 MiB`, `/dev/shm`=`252 MiB`
- **Session Span:** Ticks `339`–`421` (`2026-12-03T06:04:23Z` to `2026-12-03T12:53:36Z`, ~6h49m; baseline Tick `339` at `a989531`, covering Wave 1 `C01..C10`, Wave 2B/Round 1 `R1..R4`, Round 2 `R2-1..R2-4`, and Round 3 closure)
- **Final Gates:**
  - `./bin/selune warden gate --release-cut --scope crypto --strict`: **PASS** (exit `0`; `0C/0H/0M/0I`)
  - `./bin/selune warden gate` (`scope=all`): **PASS** (exit `0`; `0C/0H/2M/0I` — `WD-KG-001` awaiting final graphify sync + pre-existing host `WD-HOST-TMP`)
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`637/637`, mirror SHA-256 parity=`4/4`
- **Swarm Governance Totals:** `.py` introduced=`0`, attribution leaks=`0`, single-writer file collisions=`0` across 18 parallel cells (Wave 1 `C01..C10` 87 files + R1 `R1..R4` 54 files + R2 `R2-1..R2-4` 32 files), `SFC-021` permanent-row violations=`0`, Lean `sorry`/`admit`/`axiom`=`0`
- **Counts:** critical=`0`, high=`0`, medium=`2`, improvement=`4`

### Findings

1. **[MEDIUM] WD-KG-001:** Knowledge graph stale against latest structural commit
   - **Evidence:** `graphify-out/GRAPH_REPORT.md` built at `29dfe2d3e11f != latest structural commit 34261109124b` — queued for immediate post-close graph/wiki sync.
   - **Fix:** Run `graphify update .` and refresh `docs/architecture/selune-ontology.json`.
2. **[MEDIUM] WD-HOST-TMP:** Host `/tmp` exceeds 1 GiB RAM/GPU-memory cap
   - **Evidence:** `/tmp used=1159 MiB (limit=1024 MiB)` — pre-existing host condition across Ticks 339–421.
   - **Fix:** Remove stale temporary directories in `/tmp` using literal paths.

### Escalated & Remediated Defects (All Closed Pre-Cut)

1. **Tick 359 (`0f7c3bf`):** Wave 1 integration `5x WD-MARS-002` (61/636 stale pins) + `WD-MBTI-001` (`libs/crypto_field`) — closed Ticks 360–361 (`637/637`).
2. **Tick 366 (`4b62e12`):** `18x WD-QUINT-001` closed + `WD-BENCH-001` lock drift on `receipts/quint-controls-v032.json` — tracked into frozen-tree refresh.
3. **Tick 381 (`4186d99`):** Round 1 merge `5x WD-MARS-002` (61/637 stale), `3x WD-QUINT-001`, `WD-MBTI-001`, `WD-GIT-001` (3 landed branches `v040-sfc-r01..r03`) — all closed Ticks 382–383 (`637/637`) and Tick 390 (`WD-QUINT-001=0`).
4. **Ticks 387–391 (`1d7cd3e -> c269350`):** Dual-host CT + formal-bridge `WD-MARS-002`, `2x WD-MBTI-001`, 0-byte huginn stream check, and `WD-BENCH-001` `provenance.tree_sha` commit-vs-tree bug — all closed Tick 392 (`0C/0H`).
5. **Ticks 403–406 (`21124e1 -> 097e17d`):** Round 2 merge `8x WD-MARS-002` (73/637 stale), `4x WD-BENCH-001`, `WD-QUINT-001`, and recurring `provenance.tree_sha` bug — all closed Tick 407 (`0C/0H`).
6. **Ticks 410–418 (`bd0dc3a -> 3426110 -> 4f45ccc`):** Round 3 `2x WD-MARS-002` (`sfmt_pool.c`) + final `provenance.tree_sha` (`3426110^{tree}` = `5d88622b4d53...`) & lock sync — all closed Tick 421 (`0C/0H/0M/0I` on `--release-cut --scope crypto --strict`).

### Recurring Process-Improvement Candidates (for `llm-wiki/SIM.md`)

1. **[IMPROVEMENT] SIM-CANDIDATE-01 (`run_bench.mjs` `provenance.tree_sha` Commit-vs-Tree Fix):** Four separate times (Ticks 391, 406, 410, 419), `examples/oracles/ecdsa/bench/run_bench.mjs` emitted `git rev-parse HEAD` (commit SHA) into `provenance.tree_sha` instead of `git rev-parse HEAD^{tree}`, triggering `WD-BENCH-001` (`git_head/git_tree_sha pair does not match repo git object`) and requiring manual fixups on both muninn and huginn receipts. Fix `run_bench.mjs` to emit `HEAD^{tree}` natively.
2. **[IMPROVEMENT] SIM-CANDIDATE-02 (Atomic Ordered Freeze-Cut Pipeline):** Across Wave 1, Round 1, Round 2, and Round 3 (Ticks 359, 366, 381, 387–390, 403–404, 416), partial receipt regeneration repeatedly cascaded `WD-MARS-002` -> `WD-QUINT-001` -> `WD-BENCH-001` -> `WD-MBTI-001`. Enforce a single ordered freeze-cut script: (1) commit code + `moon info` + `obligations.mars` pins, (2) cut frozen HEAD, (3) regenerate `quint-controls` & dual-host `rc-bench` + sync `rc-metrics-lock` atomically.
3. **[IMPROVEMENT] SIM-CANDIDATE-03 (Merge-Time Branch & Worktree GC):** Round 1 merge (`4186d99`) left 3 landed stale branches (`WD-GIT-001`, Tick 381) while Round 2 (`21124e1`) removed them cleanly. Bundle `git worktree remove` + `git branch -d` directly into the integration merge helper.
4. **[IMPROVEMENT] SIM-CANDIDATE-04 (Preflight `/tmp` Hygiene):** Pre-existing host `/tmp` usage (`1159–1168 MiB > 1024 MiB`) persisted across all 83 ticks (`WD-HOST-TMP`). Add a literal-path preflight `/tmp` cleanup before release sessions so `scope=all --strict` evaluates at `0M`.

## 2026-12-05T06:39:36Z — Tick 422 (Warden Automated Audit)

- **Repo:** `/home/charl/code/selune` HEAD=`d8ee102`, dirty=`0`, worktrees=`2`
- **Host:** disk-governor STOP=`absent`, `/mnt/ai-scratch`=`0%`, `/tmp`=`32 MiB`, `/dev/shm`=`0 MiB`
- **Scope:** `all`
- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`36/36`, checklist receipts valid JSON=`31/31`, MARS 64-hex pins matched=`634/634`, mirror SHA-256 parity=`4/4`
- **Counts:** critical=`0`, high=`5`, medium=`1`, improvement=`0`

### Findings

1. **[HIGH] WD-BENCH-001: Candidate benchmark receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipts/v032-rc-bench-huginn.json lock entry: commit=07b751f17623 -> HEAD changed 65 non-evidence path(s) (first: .agents/plugins/selune/skills/selune/SKILL.md)
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
2. **[HIGH] WD-BENCH-001: Candidate benchmark receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipts/v032-rc-bench-muninn.json lock entry: commit=07b751f17623 -> HEAD changed 65 non-evidence path(s) (first: .agents/plugins/selune/skills/selune/SKILL.md)
   - **Fix:** Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.
3. **[HIGH] WD-BENCH-001: Candidate benchmark receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipts/v032-rc-bench-huginn.json: provenance.tree_sha: commit=07b751f17623 -> HEAD changed 65 non-evidence path(s) (first: .agents/plugins/selune/skills/selune/SKILL.md)
   - **Fix:** Re-run examples/oracles/ecdsa/bench/run_bench.mjs --rc-cut on a clean frozen code commit (with schema_version >= 3 and full provenance probes) and commit ONLY allowlisted release-evidence files afterwards.
4. **[HIGH] WD-BENCH-001: Candidate benchmark receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipts/v032-rc-bench-muninn.json: provenance.tree_sha: commit=07b751f17623 -> HEAD changed 65 non-evidence path(s) (first: .agents/plugins/selune/skills/selune/SKILL.md)
   - **Fix:** Re-run examples/oracles/ecdsa/bench/run_bench.mjs --rc-cut on a clean frozen code commit (with schema_version >= 3 and full provenance probes) and commit ONLY allowlisted release-evidence files afterwards.
5. **[HIGH] WD-QUINT-001: Quint controls receipt stale: non-evidence paths changed since receipt.git_head**
   - **Evidence:** receipt head=07b751f17623 -> HEAD=d8ee10289c69 changed 65 non-evidence path(s) (first: .agents/plugins/selune/skills/selune/SKILL.md)
   - **Fix:** Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.
6. **[MEDIUM] WD-KG-001: Knowledge graph stale against latest structural commit**
   - **Evidence:** graphify-out/GRAPH_REPORT.md built at 07b751f17623 != latest structural commit 6633926aa35e
   - **Fix:** Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.
