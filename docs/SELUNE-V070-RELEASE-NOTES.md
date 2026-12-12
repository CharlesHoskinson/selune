# Selûne v0.7.0 — Release Notes (in preparation, not tagged)

*PLACEHOLDER — commit id for the lead to fill at tag time: `<COMMIT-ID-PLACEHOLDER>`*
*PLACEHOLDER — git tree id for the lead to fill at tag time: `<TREE-ID-PLACEHOLDER>`*

This release is not tagged yet. The latest tagged release is v0.6.0. Every number in these notes was recomputed by a command in the v0.7.0 release run on 2026-12-11; no number comes from memory or from an older document. The command and its exit code are named next to each number in the lane report that produced these notes.

## What is new

### MARS 1.1 production bindings and differential conformance (merged)

- The tree now carries MARS 1.1. The version command `./bin/selune mars --version` (exit 0) reports `mars1 1.1.0 (native MoonBit MARS 1.0/1.1 CLI; impl-proof lanes: lean_bv_decide, llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw)`. The compiler accepts both `mars 1.0` and `mars 1.1` modules. Its `--help` header still says `MARS 1.0 CLI`; that is a help-text lag.
- MARS 1.1 adds production proof bindings and Diffo differential imports. A 1.1 module earns implementation proof credit only through the stricter audit path in `mars-next/spec/MARS-1.1.md`. A discrepancy or an unknown Diffo result cannot back a positive requirement.
- Tracked ledgers: 30 `.mars` files in total, 26 with a `mars 1.0` header and 4 with a `mars 1.1` header, for 1,655 obligation rows in total. On the rework run of 2026-12-11, 29 ledgers passed `./bin/selune mars check <ledger> --fresh` with 0 diagnostics and 0 stale sources (1,542 rows), and `openspec/changes/jenevelle-v5/obligations_v5.mars` (113 rows) failed with `MARS-E057` errors. Its live `moon prove` results were `failed` and `timeout`, and a repeat under `timeout 30` exited 124. No all-green ledger total is claimed.

### Lean ECDSA reference and cross-checks

- A Lean reference for ECDSA now proves the native Jacobian and field arithmetic against the algebraic profile and relates the Lean verifier verdicts to that profile. The general-signature verifier acceptance proof and the joint scalar verification refinement are part of it.
- Lean and MoonBit ECDSA core verification are cross-checked on one workload, and the native Lean and MoonBit verifiers are benchmarked together.

### EasyCrypt proofs for the Jasmin kernels

- EasyCrypt typing and lowering proofs now cover the x86-64 field, scalar and point kernels, including `secp256k1_point_ct`, `p256_point_ct`, `secp256k1_point_pub` and `p256_point_pub`. All 35 x86-64 field and point proofs are wired into `extract.sh`, `check.sh` and `MANIFEST.txt`.
- The Jasmin proof scripts now pin their toolchain, use a private checked Why3 configuration, close two false passes, and check tool versions before they run.

### Update program: read-only scan (spec and scan shipped)

- The folder `openspec/changes/selune-update-program/` carries the accepted update-program spec (UPD-001 to UPD-010).
- The scan command `./bin/selune update scan` is shipped in `bin/selune help` (exit 0). It prints a read-only lag table that compares each pinned version with the installed version and the upstream latest.

### Bootstrap skill

- The folder `skills/bootstrap/` is a new skill. It takes a fresh session to a ready multi-cell environment. It asks only for the cell count and the task, then runs preflight, arms the Warden, prepares cells and prints a ready report.

### macOS container workflow

- Cells, `bwrap` and Tier 2 proofs can now run in an Apple container VM. The wrapper labels the VMs it creates, owns them by their `/src` mount and image digest, keeps `spec/.lake` across syncs, and pins the installed Veil revision.

### Documentation that matches the tree

- The README, the MARS guide, the `mars-next` README, `CLAUDE.md`, `AGENTS.md` and the skill index now state what the compiler in the tree does. They quote its version and help text, they name the shipped commands, and they mark work that lands with another lane as pending.

## What changed

- Commits since v0.6.0: 91 in total (`git log --oneline v0.6.0..HEAD` up to the base commit of this release wave, exit 0). That count covers the merged MARS 1.1 work, the Lean ECDSA reference, the Jasmin EasyCrypt proofs, the macOS container workflow, the update scan, the bootstrap skill and the integrity-gate and guard fixes below.
- The held-out guard and the MARS integrity gate were hardened. The guard now protects every MARS ledger, and not only files named `obligations.mars`. It checks every path of a move or a rename, and it works without `jq`. The integrity gate compares MARS ledgers through the MARS parser and compares proof fields structurally.
- The `mars` build now defines `_DARWIN_C_SOURCE`, so `proc_stub.c` builds on macOS. The doctor warns when Git is older than 2.51, and the strict doctor fails in that case.
- Library count: 50 directories under `libs/` (`ls -d libs/*/ | grep -v _build | wc -l`, exit 0; the `_build` output folder is not a library). Tracked README files: 66 in total, 45 outside `vendor/` and 21 inside it. Skills with a `SKILL.md` entry file under `skills/`: 10 (`ls skills/*/SKILL.md`, exit 0).
- Dual-prelude `moon prove` for `proofs/crypto`: 48 goals proved under the default prelude and 118 goals proved under the machine-integer prelude. Both commands exited 0 in this run, with the pinned solvers (`z3 5.5.0`, `cvc5 1.5.0`) on `PATH` from their side-by-side candidate directories. The older `48/48 dual-prelude` wording is therefore no longer exact, and the guides now say so.
- The version command `./bin/selune --version` (exit 0) still reports `selune 0.4.0`. The command-line tool version and the product release version do not move together in this tree. The lead decides whether to change the tool version string for v0.7.0.

## What is held, and why

| Item | State in this tree | Why it is held |
| --- | --- | --- |
| MoonBit 1.0 RC2 | Held. `toolchain.lock` still pins MoonBit `1.0.0-rc1+3c0520448`. | The RC2 candidate sits side by side under the candidate cache and was not promoted. Lane R2 recorded a live hold in `toolchain.holds.json` (evidence L04, recheck date 2027-01-11); lane R1 owns any lock change. |
| Lean 4.36 | Held. `toolchain.lock` and `spec/lean-toolchain` still pin Lean 4.35.0 and Veil 2.0. | The 4.36 candidate was not promoted to the pin. The release gates still run on the pinned Lean. Lane R2 recorded a live hold (evidence L05, recheck date 2027-01-11). |
| Rust DrWatt | Held as a pin change. The lock still names DrWatt `0.3.0` at its pinned commit. | Lane R2 recorded a live hold in `toolchain.holds.json` (evidence W2A, recheck date 2027-01-11): the Rust `dw 0.1.0` candidate rejects all 24 Selûne requirements manifests, so the Python prototype `0.3.0` stays the gated tool. Lane R4 owns the gate-calling check. Until the lead commits that result, no document here claims a Rust DrWatt pin. |
| MARS 1.1 statement-status additions | Present in the uncommitted working tree and awaiting the lead's commit. The working-tree `./bin/selune mars --help` lists `migrate`. | These additions land with lane R3: source statuses `open`, `claimed` and `assumed` only, computed `proved` and `refuted`, an explicit proof-binding direction, the `mars migrate --to 1.1` codemod, and the grammar test over every tracked ledger. Re-check the MARS guides when the lead signals that R3 is committed. |
| Update verbs beyond `scan` | Implemented by lane R2 in the uncommitted working tree and awaiting the lead's commit. The working-tree `./bin/selune help` and `./bin/selune update --help` list all verbs. | Lane R2 implemented `candidate`, `vet`, `pin`, `hold`, `freshness` and `validate-receipt`, with a fixture suite and the freshness gate wired into `hygiene`. The lead commits that work after its audit, so these notes do not list the verbs as shipped in the tagged tree yet. |
| Full pin-parity recount | NEEDS-RUN. No total is claimed. | A recount needs `./bin/selune mars audit <ledger> --fresh` on every ledger, which did not finish inside the short evidence window in the earlier audit. The `606/606` total belongs to the v0.3.1 era. |

## Known limits

- The help command `./bin/selune mars --help` still calls the compiler `MARS 1.0 CLI`, while `--version` reports `mars1 1.1.0`. Only the help header is wrong.
- Most library directories under `libs/` have no package README. The root README and the MARS guide are their only prose documentation.
- The Silverfire manual is a v0.3.1 baseline document. Apart from the dual-prelude recheck above, its ratios and timings are NEEDS-RUN for v0.7.0. Each such ratio names its command in the lane report, and the generic `./bin/selune hygiene --full` is not a substitute for that command.
- The lint command `./bin/selune wiki lint` passed (exit 0) with stale-source warnings for 14 pinned sources. The wiki summaries for those sources lag the tree until a wiki update run refreshes them.
- The folder `graphify-out/` stays a v0.6.0-era artifact for v0.7.0 (lead answer, 2026-12-11). Its node, edge and community counts are not v0.7.0 numbers and it is not regenerated in this release.
- One tracked ledger does not pass on the current tree. The ledger `openspec/changes/jenevelle-v5/obligations_v5.mars` fails `mars check --fresh` with `MARS-E057`, because its live `moon prove` results are `failed` and `timeout`. The other 29 ledgers pass.
- Two libraries ship as not tested on this host. The libraries `silverfire_mt` and `crypto_ecdsa` ship marked 'not tested on this host (needs Linux 7.2 or later)'. They need `CLONE_AUTOREAP`, which this host does not provide, so their tests stay `unsupported` on this host and no fallback bit is defined by hand. Evidence from lane R10: `apt-cache policy linux-libc-dev` (exit 0) shows `Installed: 7.0.0-48.48` and `Candidate: 7.0.0-48.48`, so the installed headers are already the newest candidate, and `uname -r` (exit 0) shows `6.18.33.2-microsoft-standard-WSL2`, so the WSL kernel is 6.18.
- Release gates on the clean base, the full test suite, and the full proof suite under both preludes are lane R6 work. These notes do not claim their results.

## Quick verification

Run these from the repository root on the tagged tree. Fill in the two placeholders at the top of this file first.

```bash
git fetch --tags
git checkout v0.7.0
./bin/selune mars --version
./bin/selune mars check spec/SELUNE.mars --fresh
./bin/selune wiki lint
```
