# Selûne v0.7.0 — Release Notes

The gates named in these notes ran on commit `223994cf` and the commits before it on the release branch; the tag sits on the documentation-only commit that follows it. The tag message and the GitHub release carry the tagged commit id and tree id.

The previous tagged release is v0.6.0. v0.7.0 was cut under an owner time ruling on 2026-12-12: several gates were not run or are not green, and they are listed under "Known issues" below.

## What is new

### MARS 1.1 production bindings and differential conformance (merged)

- The tree now carries MARS 1.1. The version command `./bin/selune mars --version` (exit 0) reports `mars1 1.1.0 (native MoonBit MARS 1.0/1.1 CLI; impl-proof lanes: lean_bv_decide, llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw)`. The compiler accepts both `mars 1.0` and `mars 1.1` modules. Its `--help` header still says `MARS 1.0 CLI`; that is a help-text lag.
- MARS 1.1 adds production proof bindings and Diffo differential imports. A 1.1 module earns implementation proof credit only through the stricter audit path in `mars-next/spec/MARS-1.1.md`. A discrepancy or an unknown Diffo result cannot back a positive requirement.
- Tracked ledgers: 30 `.mars` files. All 30 passed `./bin/selune mars check --fresh` and `./bin/selune mars audit` on the pinned Lean 4.36.0 and MoonBit rc2 toolchain (release run, 2026-12-12).
- MARS 1.1 statement status: a hand-written `status proved` or `status refuted` is rejected and verdicts are computed. A proof binding that fails audit is reported as failed with its row id. An optional Lean import-closure declaration is checked against the modules Lean loads. `./bin/selune mars migrate` rewrites existing ledgers mechanically.
- Proof receipts record the complete leaf set of each verification condition inside the receipt digest, and the verifier recomputes the counts, so receipt verification is deterministic.

### Lean ECDSA reference and cross-checks

- A Lean reference for ECDSA now proves the native Jacobian and field arithmetic against the algebraic profile and relates the Lean verifier verdicts to that profile. The general-signature verifier acceptance proof and the joint scalar verification refinement are part of it.
- Lean and MoonBit ECDSA core verification are cross-checked on one workload, and the native Lean and MoonBit verifiers are benchmarked together.

### EasyCrypt proofs for the Jasmin kernels

- EasyCrypt typing and lowering proofs now cover the x86-64 field, scalar and point kernels, including `secp256k1_point_ct`, `p256_point_ct`, `secp256k1_point_pub` and `p256_point_pub`. All 35 x86-64 field and point proofs are wired into `extract.sh`, `check.sh` and `MANIFEST.txt`.
- The Jasmin proof scripts now pin their toolchain, use a private checked Why3 configuration, close two false passes, and check tool versions before they run.

### Update program

- `./bin/selune update` implements `scan`, `candidate`, `vet`, `pin` and `hold` (UPD-001 to UPD-010) with a freshness gate in `./bin/selune hygiene`: a pin that lags upstream past the limit fails unless a dated hold with evidence covers it.
- `./bin/selune doctor` fails on any `toolchain.lock` entry that differs from the installed tool, including workflow action pins.

### Bootstrap skill

- The folder `skills/bootstrap/` is a new skill. It takes a fresh session to a ready multi-cell environment. It asks only for the cell count and the task, then runs preflight, arms the Warden, prepares cells and prints a ready report.

### macOS container workflow

- Cells, `bwrap` and Tier 2 proofs can now run in an Apple container VM. The wrapper labels the VMs it creates, owns them by their `/src` mount and image digest, keeps `spec/.lake` across syncs, and pins the installed Veil revision.

### Documentation that matches the tree

- The README, the MARS guide, the `mars-next` README, `CLAUDE.md`, `AGENTS.md` and the skill index now state what the compiler in the tree does. They quote its version and help text, they name the shipped commands, and they mark work that lands with another lane as pending.

## What changed

- Commits since v0.6.0: more than 100 (`git rev-list --count v0.6.0..v0.7.0`). That count covers the merged MARS 1.1 work, the Lean ECDSA reference, the Jasmin EasyCrypt proofs, the macOS container workflow, the update scan, the bootstrap skill and the integrity-gate and guard fixes below.
- The held-out guard and the MARS integrity gate were hardened. The guard now protects every MARS ledger, and not only files named `obligations.mars`. It checks every path of a move or a rename, and it works without `jq`. The integrity gate compares MARS ledgers through the MARS parser and compares proof fields structurally.
- The `mars` build now defines `_DARWIN_C_SOURCE`, so `proc_stub.c` builds on macOS. The doctor warns when Git is older than 2.51, and the strict doctor fails in that case.
- Library count: 50 directories under `libs/` (`ls -d libs/*/ | grep -v _build | wc -l`, exit 0; the `_build` output folder is not a library). Tracked README files: 66 in total, 45 outside `vendor/` and 21 inside it. Skills with a `SKILL.md` entry file under `skills/`: 10 (`ls skills/*/SKILL.md`, exit 0).
- Dual-prelude `moon prove` for `proofs/crypto`: 48 goals proved under the default prelude and 118 goals proved under the machine-integer prelude. Both commands exited 0 in this run, with the pinned solvers (`z3 5.5.0`, `cvc5 1.5.0`) on `PATH` from their side-by-side candidate directories. The older `48/48 dual-prelude` wording is therefore no longer exact, and the guides now say so.
- The version command `./bin/selune --version` reports `selune 0.7.0`. Earlier releases shipped with a stale `selune 0.4.0` string; from v0.7.0 the command reports the release version.

## Toolchain

| Tool | Pin in v0.7.0 | Note |
| --- | --- | --- |
| MoonBit | `moonc v1.0.0-rc2+ca74ebe6d`, `moon 0.1.20261207` | Moved from rc1 through the update program (vet with an executed-binary gate and a negative control). rc1 printed the `returns` clause of 12 functions to the prover without the source parentheses; proof evidence for this release is from rc2 runs. |
| Lean | 4.36.0 | Moved from 4.35.0. `ProofAudit` 255 of 255 and `EcdsaProofAudit` 145 of 145 with the standard axioms only. The Quint Lean embedding carries a nine-line patch, pinned by digest and applied by `spec/patches/apply-quint-lean-lean436.sh`. Dependencies are fetched as full clones by `scripts/fetch-lean-deps.sh`. |
| Solvers | z3 5.5.0, cvc5 1.5.0, bitwuzla 0.11.1 | Pinned after a vet. |
| DrWatt | 0.3.0 (held) | The Rust DrWatt candidate is recorded as a dated hold in `toolchain.holds.json` (recheck 2027-01-11). |

The MARS audit collector treats the constructor-index code generation of Lean 4.36 (`T.ctorIdx`, its generated `_impl`) as compiler implementation of a kernel-unchanged definition. The exemption is verified from the generated declaration, and ten permanent fixtures in `./bin/selune mars self-test` guard it.

## Known issues (for v0.7.1)

- **Strict Warden gate not green.** `./bin/selune warden gate --strict` was not taken green on the tagged tree. `./bin/selune hygiene` fails on the non-strict Warden gate with two HIGH findings, WD-SCQA-001 and WD-BENCH-001 (the metric lock still holds the old digest of `receipts/quint-controls-v032.json`); the strict gate was not run on the final tree.
- **SelûneCraft browser QA not run.** `games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean` did not run on the release host (headless Chromium), so its receipt is not refreshed (WD-SCQA-001).
- **No v0.7.0 benchmark receipt.** The v0.3.2 candidate benchmark receipts are retired and no new candidate is admitted (WD-BENCH-001). The benchmark runner writes the commit id into `provenance.tree_sha` and no `git_head`; the fix is queued.
- **Tests.** The last full library run on the pinned toolchain (commit `86f538c6` plus the MoonBit pin) passed 45 of 49 libraries: `crypto_ecdsa` and `silverfire_mt` are unsupported on the release host, `ramdisk` passed 402 of 403 (the timing benchmark `kg_live_hot_benchmark_under_1ms_p95` failed), and `toolchain` failed one digest test that passes 15 of 15 on the tagged tree. The final run on the gate commit was cut short by the time ruling after `crypto_ecdsa` (failed, as above); `proofs/jasmin/check.sh`, the `scripts/test-*.sh` suite and `mars self-test` were not rerun on the gate commit. `./bin/selune prove` passed 20 of 20 targets under both preludes, and its negative control fails as required.
- **Two libraries not tested on the release host.** `silverfire_mt` and `crypto_ecdsa` need `CLONE_AUTOREAP` (Linux 7.2 or later); the release host runs Linux 6.18.
- **Native panic tests.** MoonBit rc2 reports the 10 `test "panic ..."` tests of `crypto_codec` (7) and `crypto_field` (3) as unsupported on the native target. `./bin/selune test`, hygiene and CI run them on `wasm-gc` and check the executed counts; native panic handling is not covered by those runs.
- **Lean 4.36 runtime catalog.** Only `LeanRuntime-v4.35.0.mars` exists. Downstream ledgers on Lean 4.36 need a reviewed 4.36 catalog.
- **`scripts/fetch-lean-deps.sh`** declares a clone complete at a matching HEAD without verifying that all objects are present.
- **Upstream.** The Quint Lean library's own test `Tests.TemporalProofs` fails on Lean 4.36; Selûne does not import it.
- **WD-MARS-003** fires on ledgers that have only `open` rows, while `skills/spec/SKILL.md` requires drop controls only for `WHERE` premises on `stubbed` rows.
- **`mars` diagnostics** clip failing tool output at 5,000 characters.
- **MoonBit release age.** The freshness gate measured the rc2 release age from the `moonc` build date (2026-12-04, 8 days); `moon 0.1.20261207` is 5 days old against the 7-day minimum. The upgrade was ordered by the owner on 2026-12-11.
- The help text of `./bin/selune mars --help` still says `MARS 1.0 CLI`, while `--version` reports `mars1 1.1.0`.
- Most library directories under `libs/` have no package README. The Silverfire manual is a v0.3.1 baseline document; its ratios and timings were not re-measured for v0.7.0.
- `./bin/selune wiki lint` passes with stale-source warnings for 14 pinned sources.

## Quick verification

Run these from the repository root on the tagged tree.

```bash
git fetch --tags
git checkout v0.7.0
./bin/selune mars --version
./bin/selune mars check spec/SELUNE.mars --fresh
./bin/selune wiki lint
```


