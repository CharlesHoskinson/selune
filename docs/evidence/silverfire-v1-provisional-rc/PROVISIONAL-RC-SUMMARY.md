# Silverfire v1.0.0 — Provisional RC Integration Summary (`T17`)

- **Run ID:** `sf-v1-SF-20`
- **Task:** `T17-provisional-rc-integration` (single integration owner: `cell-platform`)
- **Host / Label:** `host=tyr provisional` (per `NIGHT-RUN.md`)
- **Release Credit Claimed:** **NO** (`release_credit_claimed: false`, `tag_created: false`, `git_push_performed: false`)
- **Base Integration Commit:** `791de5ac90db2492962c16553837a338ab83edc7`
- **Base Integration Tree:** `230ca4b7eb095789500afd18ac79fd62b7916045`
- **Evidence Scope:** `scoped_to_commit=791de5ac90db2492962c16553837a338ab83edc7`, `scoped_to_tree=230ca4b7eb095789500afd18ac79fd62b7916045`, `post_scope_commits_excluded=true`, `dirty_count=0`
- **Manifest:** `docs/coordinator/silverfire-v1-provisional-rc/provisional-rc-manifest.json` (`sha256: 0ecd967e1da3f723abb27b528ce4b5384b612a2a008dddda19e0fb8fac615e74`)
- **Gate Receipt:** `docs/evidence/silverfire-v1-provisional-rc/gate-verification-receipt.json`
- **Verifier:** `docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs` (pure Node ESM, zero Python, read-only against repo)

> **Important Scope Notice:** This bundle certifies the **provisional RC integration state** on `tyr` across merged Waves 1–4 (`T01`–`T16`). It does **not** claim v1.0.0 release credit, does **not** create a git tag or push, and keeps `T15b`, `T18`, and `T-OWN-01..05` explicitly blocked pending owner rulings.

---

## 1. Integrated Git Lineage & Frozen-Path Integrity

All five wave milestone refs and all Wave 4 implementation, round-2/round-3, and follow-up hardening commits (`T14`–`T17`, `W4-01`–`W4-12`) are verified ancestors of base commit `791de5ac`:

| Ref / Task | Commit SHA | Tree OID |
|---|---|---|
| `refs/sf-v1/spec-freeze` | `5fce11014e92d2cd8b20af2d8c8cbb4f295a335d` | `a0629f0cd8335558b0140281fa7801c6844c4f9b` |
| `refs/sf-v1/gameplan` | `1e8f52ada6deb7bbf4a7f06164ad087667e300b9` | `07bbb0030d41e43dcae7a2f43d95f4661256f7f4` |
| `refs/sf-v1/wave1` | `48f29a350e97422f970f8ea41545cc1a38c01d8a` | `b5f10ec886d15707169e7e2fdc0ae9d45add8738` |
| `refs/sf-v1/wave2` | `9486ca72db8a4d2e8effffd873fa29244abf9cb9` | `4e639a54b4ff0ceb3f0a316e52057269e1e41b6c` |
| `refs/sf-v1/wave3` | `900faab5b5a89560283ad8fdd0893909edf69d7f` | `d262eff5c7c8beb687c533f8ba081db5a001fcda` |
| Wave 4 `T14` (`T14-v1-scope-freeze-and-noncrypto`) | `c9b5ec4563a8b3d4ad301bb4b8a378b3840c654f` | `1dc9c6353834ff8391260dd5143230d7a512adb0` |
| Wave 4 `T15` (`T15-jasmin-rewrite-lane`) | `e414bff6e508972e476e01f5e5024541e0a4546e` | `fef22470a073f8e4ee5d454b403ee8151bc12727` |
| Wave 4 `T16` (`T16-formal-qa-suite`) | `32b472217c4877ab6aacdd52d00210159a528ae9` | `76f2882aeb0b9136c02d193a683ed79729dcb914` |
| Wave 4 Follow-Up 2 Base (`sf-v1/silverfire-v1` + `W4-02..W4-08` fu2 + Quint refresh) | `791de5ac90db2492962c16553837a338ab83edc7` | `230ca4b7eb095789500afd18ac79fd62b7916045` |

### Frozen Paths (Zero Diff Since `refs/sf-v1/spec-freeze`)

All 8 Lead-frozen paths have **zero** committed or working-tree diff since `5fce11014e92d2cd8b20af2d8c8cbb4f295a335d`:
`spec/SILVERFIRE.mars`, `requirements.json`, `spec/minimum-requirement-set.txt`, `openspec/changes/silverfire-v1-0-0/`, `held_out_tests/`, `toolchain.lock`, `bin/selune`, `.github/`.

### Pinned Artifacts (Live SHA-256)

| Artifact | SHA-256 | Frozen |
|---|---|---|
| `toolchain.lock` | `317cbbb43e5d34ff9a3a35728850e40c24af27d70f6a39c184926ec4921bac47` | Yes |
| `spec/minimum-requirement-set.txt` | `fbe51f99bec9f18df5ed910da30bd297090e8d738323c8ab89d327fe5d93c894` | Yes |
| `requirements.json` | `2774c4f522edff692111e97965b6b687aacba129788631fb17b903c57a776a5a` | Yes |
| `spec/SILVERFIRE.mars` | `bc80500f93d1253b70814b9bc4e8a01dd7bbb5d1c2cfe0b001de708a522bc8ed` | Yes |
| `spec/SELUNE.mars` | `78f1ed3e24180d8fbfeb54db279565fb1abedb5802454e8e4e5faf87fbbe92e8` | No |
| `coordinator/silverfire-v1/gameplan.json` | `9701df3189bba51cfe928526f9488aab3d337ce0a148652cc42f6e838a37d453` | No |
| `coordinator/silverfire-v1/tick0-receipt.json` | `9e6d821be446af1078983947575b983e6eb327d7a9b7ada1996f7c3800b7add6` | No |
| `coordinator/silverfire-v1/wd-sf-010-inventory.json` | `98d77ffd431a3c850aa958af7e292a3aa6982e884d304209c76eeb8614833dd7` | No |

---

## 2. Live Gate Measurements (`host=tyr provisional`)

All emitted `verdict` values in the manifest and gate receipt use exclusively the exact 10-word Silverfire outcome vocabulary (`PROGRAM.md:30`): `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`. Status `NEEDS-RUN` is permitted solely on unexecuted/uninstalled tool entries (`verdict: "unsupported"`, `release_credit: false`).

| Gate / Check | Exit Code | Verdict | Measured Summary |
|---|---|---|---|
| `mars check libs/coordinator/obligations.mars --fresh` | `0` | `passed` | `OK module=SeluneCoordinator rows=16 diagnostics=0 stale_sources=0` |
| `mars check spec/SELUNE.mars --fresh` | `0` | `passed` | `OK module=Selune rows=64 diagnostics=0 stale_sources=0` |
| `mars check examples/silverfire-noncrypto/obligations.mars --fresh` | `0` | `passed` | `OK module=SilverfireNonCrypto rows=5 diagnostics=0 stale_sources=0` |
| `mars check examples/silverfire-noncrypto/trust_catalog.mars --fresh` | `0` | `passed` | `OK module=NonCryptoTrustCatalog rows=1 diagnostics=0 stale_sources=0` |
| `mars check spec/SILVERFIRE.mars --fresh` | `1` | `failed` | Expected frozen failure: `MARS-E091` (Q14-19 missing versioned TrustCatalog import; tracked under `OWN-FROZEN-SPEC-01`) |
| `drwatt --root . validate` | `0` | `passed` | `Validated 333 requirements.` (`drwatt 0.3.0`) |
| `openspec validate silverfire-v1-0-0 --strict --no-interactive` | `0` | `passed` | `Change 'silverfire-v1-0-0' is valid` (`openspec 2.2.0`) |
| `SELUNE_WARDEN_SCRATCH_DIR=/dev/shm ./bin/selune warden gate` | `0` | `passed` | `critical=0 high=0 medium=9 improvement=0` (`cag_ids=36/36`, `cag_receipts=31/31`, `mars_pins=885/885`, `mirrors=4/4`; `LEAD-2026-12-19-01`) |

### Honest `./bin/selune hygiene` Subgate Breakdown

Repo-wide `./bin/selune hygiene` is recorded honestly as **`failed`** solely because of `mars_repo_sweep` (`13/34` passed):

- `warden_gate`: **`passed`** (`rc=0`, `critical=0, high=0, medium=2`; medium findings `WD-KG-001` stale `GRAPH_REPORT.md` and `WD-GIT-001` 5 stale local branches outside active worktrees)
- `panic_wasm_gc`: **`passed`** (`rc=0`, `crypto_codec` 44/44 incl. 7 panic tests; `crypto_field` 59/59 incl. 3 panic tests)
- `wiki_sim`: **`passed`** (`rc=0`, `wiki lint` 0 errors across 55 pages; `SIM lint` 28 entries, 0 failures)
- `b8_lint`: **`passed`** (`rc=0`, `control_checked=12 control_errors=0 citations_checked=57 citation_errors=0`)
- `toolchain_freshness_nonstrict`: **`unknown`** (`rc=0`, non-strict offline run)
- `mars_repo_sweep`: **`failed`** (`rc=1`, `13/34` passed, `21` failed = **`1`** frozen Silverfire ledger `spec/SILVERFIRE.mars` (`MARS-E091`, `OWN-FROZEN-SPEC-01`) + **`20`** pre-existing non-Silverfire Selune ledgers (`16 MARS-E090`, `3 source`, `1 MARS-E092`, `OWN-LEGACY-MARS-02`))

---

## 3. Tool Inventory Status

- **Installed Tools (10/10, `release_credit: false`, bound `silverfire-tool-result-record/1` records under `docs/evidence/silverfire-v1-provisional-rc/installed-tools/<tool>.result.json` with complete `input_files` and Q05 executable SHA-256 identity binding):**
  - **Binary SHA-256 matches frozen `toolchain.lock` (`lock_pin_status: "pinned_verified"`, `verified_pinned_execution: false`, `verdict: "unsupported"` pending Q03-03 `[reader_conformance.drwatt]` in frozen `toolchain.lock`, 5/10):** `drwatt` (`7b88abcc17e7...`), `z3` (`22c543de90fc...`), `cvc5` (`f8ddc08a292b...`), `bitwuzla` (`050b8eaa325a...`), `cbmc` (`a62af25d2742...`).
  - **Unpinned provisional observations (`lock_pin_status: "unpinned_provisional"`, `verified_pinned_execution: false`, `verdict: "unsupported"`, `release_credit: false`, 5/10 — NOT credited as verified pinned execution against frozen `toolchain.lock`):** `moon-prove` (`moon` `82b2248c851c...`), `quint` (`4e8e20625162...`), `lean4` (`elan` `e0f4b30b29c5...`), `mars` (content-bound `mars1` built by unpinned `moon`), `openspec` (`ca136f0e9fd4...`).
  - Generated live via `docs/coordinator/silverfire-v1-provisional-rc/generate_tool_records.mjs`. Live `--verify` against frozen `toolchain.lock` fails closed (`rc=1`, `T17_TOOL_BINARY_UNPINNED` + `T17_TOOLCHAIN_LOCK_Q05_REJECTED`); positive Q05 fixture verification passes 10/10 with a pinned scratch lock (`--lock <path>`).
- **Uninstalled / `NEEDS-RUN` Held Tools (7/7, zero credit):** `apalache`, `jasminc`, `jasmin-ct`, `jasmin2ec`, `easycrypt`, `binsec`, `why3` (`installed: false`, `status: "NEEDS-RUN"`, `release_credit: false`, `verdict: "unsupported"`). Under `T-OWN-02-jasmin-recheck-compute`: `jasminc`, `jasmin-ct`, `jasmin2ec`, `easycrypt`; under `T18-release-credit-gate`: `apalache`, `binsec`, `why3`.

---

## 4. Blocked Tasks, Owner Holds & Required Owner Items

### Blocked Tasks (Never Credited in Provisional RC)
- `T15b-q14-09-noncrypto-jasmin-exec` (`status: blocked`, `verdict: unknown`, gated on `T-OWN-02-jasmin-recheck-compute` and `jasminc`/`easycrypt`)
- `T18-release-credit-gate` (`status: blocked`, `verdict: unknown`, gated on `T15b` and `T-OWN-01..03, T-OWN-05`)

### Owner Holds (5/5)
1. `T-OWN-01-bench-hosts` (gameplan ID `T-OWN-01-benchmark-hosts`) — benchmark hosts of record for Stages 4b and 6
2. `T-OWN-02-jasmin-recheck-compute` — compute budget for 35 x86-64 EasyCrypt proofs on `jasminc 2026.09.1` and Q14-09 non-crypto kernel Stages 5–6
3. `T-OWN-03-mooncakes-publish` — Mooncakes publication timing before or after MoonBit 1.0
4. `T-OWN-04-rust-dw-fallback` — conditional validator fallback if Rust `dw` vetting fails
5. `T-OWN-05-r4-vet-hold` — public-safe R4 vet receipt artifact or `a14-hold` waiver

### Additional Owner Items Recorded (`owner_items_required`)
1. **`OWN-FROZEN-SPEC-01`:** Authorize thawing `spec/SILVERFIRE.mars` to add the Q14-19 versioned TrustCatalog `import ... sha256 "..."` required to clear `MARS-E091`.
2. **`OWN-LEGACY-MARS-02`:** Decide disposition of the 20 pre-existing non-Silverfire Selune `.mars` ledgers failing repo-wide `hygiene` under Wave 2–4 Q10-10/Q14-20 checker rules.
3. **`OWN-STALE-BRANCHES-03`:** Decide disposal of unmerged local Silverfire branches `sf-v1/cell-engine` (`af0e2d06f2582905226ee7e8cf59d07f1cd6748e`, 2 commits ahead) and `sf-v1/w3-t11-parked` (`1fd6a6f68b58271e028faa2079a887f4e19d0c90`, 1 commit ahead), which `git branch -d` refuses (`-D` forbidden).
4. **`OWN-FROZEN-LOCK-PINS-04`:** Authorize thawing frozen `toolchain.lock` to add active-architecture `linux-x86_64` binary SHA-256 pins for `moon` (`82b2248c851c1ed56862c022da0c73a6addd11b1c5738552574ad759baf12164`), `quint`, `elan`, and `openspec`, and to add the Q03-03 `[reader_conformance.drwatt]` conformance record required by `libs/toolchain` Q05 lock resolution. Until then, real-tree `--verify` fails closed with `T17_TOOL_BINARY_UNPINNED` and `T17_TOOLCHAIN_LOCK_Q05_REJECTED`, and unpinned tool observations receive zero verified execution credit.

---

## 5. Verification & Reproducibility

Run the fail-closed verifier (read-only, zero Python; `--verify` and `verifyProvisionalRc` require independent `--approved-base <40-hex>` and `--approved-run-id <run_id>` cross-checked against committed `coordinator/silverfire-v1/gameplan.json`, enforce per-tool checker-owned `approvedInputPath` pins, and unconditionally complete all 10/10 live installed-tool replays with zero CLI, env, or internal test-hook bypasses; `--live-tools` builds `mars1` and `selune_warden` with `moon build --frozen --deny-warn --target native --release` into an isolated temp slot bound to `(HEAD, HEAD^{tree}, sha256(bin))` with zero env-var overrides or `_build` mtime heuristics):

```bash
SELUNE_WARDEN_SCRATCH_DIR=/dev/shm \
node docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs \
  --verify \
  --approved-base 791de5ac90db2492962c16553837a338ab83edc7 \
  --approved-run-id sf-v1-SF-20 \
  --live-tools --selftest
```

To regenerate all 10 live `silverfire-tool-result-record/1` evidence files for an approved base commit and run ID:

```bash
SELUNE_WARDEN_SCRATCH_DIR=/dev/shm \
node docs/coordinator/silverfire-v1-provisional-rc/generate_tool_records.mjs \
  --base-commit 791de5ac90db2492962c16553837a338ab83edc7 \
  --run-id sf-v1-SF-20 \
  --out-dir docs/evidence/silverfire-v1-provisional-rc/installed-tools
```

To observe the raw fail-closed rejection on forged release credit (`rc=1`, `T17_OWNER_CREDIT_FORBIDDEN`):

```bash
node docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs \
  --neg-release-credit --neg-check-raw
```
