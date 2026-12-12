# Selune update program design

## Context

`toolchain.lock` is the canonical pin file. Its header defines `ToolchainDigest` as `tc:sha256:` plus the sha256 of the exact lock bytes, and receipts and prove stamps embed that digest, so every pin change makes earlier receipts historical (lag table, 2026-12-11). `scripts/doctor.sh` already probes pinned against installed tools and reports the lock digest. The update program builds on those two facts. It adds no second pin file of record: the overlay lock is a vet input, never the lock of record.

## The five verbs and the gate

| Verb | Writes | Lock it reads | Output |
| --- | --- | --- | --- |
| `scan` | nothing | `toolchain.lock` | lag report (JSON and human form) |
| `candidate` | `~/.cache/selune-candidates/<tool>-<version>/` | `toolchain.lock` | candidate path and candidate digest |
| `vet` | a vet receipt | an explicit overlay lock | vet receipt |
| `pin` | `toolchain.lock` only | a vet receipt | new ToolchainDigest and the historical receipt list |
| `hold` | the hold record file | `toolchain.lock` | the hold record |
| `freshness` | nothing | `toolchain.lock` and the hold records | pass or fail per tool |

### scan (UPD-001, UPD-002)

Scan reads `toolchain.lock`, the installed tool versions (the same probes as `scripts/doctor.sh --json`), and upstream release data (GitHub releases, npm, PyPI and the MoonBit version feed, as in the lag table). For each tool it reports pinned, installed and upstream version, the upstream release date, lag in days, and one state: behind, current, unpinned or unknown. A tool with no upstream answer is unknown, never current. Tools with no pin (cbmc, bitwuzla, Jasmin, EasyCrypt, binsec, drwatt at the lag-table date) and separate lockfiles (`spec/lake-manifest.json`, `formal/ecdsa_ref/lake-manifest.json`, `flake.lock`, `bindings/rust/Cargo.lock`, the two `package-lock.json` files and CI action pins) are reported as unpinned with their source path. Scan writes nothing; a digest check of `toolchain.lock` and of the PATH tools before and after is its negative control for read-only behaviour.

### candidate (UPD-003, UPD-004)

A candidate goes under `~/.cache/selune-candidates/<tool>-<version>/` and is used only by prefixing PATH for the vet commands. It never installs over a tool on PATH (common rule 3). Before vet or pin, the candidate must pass the minimum release age: the upstream release date must be at least 7 days before the check date (owner ruling 2026-12-11). A younger release is refused with its release date and age; no hold waives the age gate, because a hold records a decision to stay behind, not a decision to adopt early.

### vet (UPD-005, UPD-006)

Vet requires a clean tree. Before any gate runs, vet runs `git status --porcelain` and refuses to issue a passing receipt when the output is not empty, because `HEAD^{tree}` alone does not identify uncommitted inputs. Vet takes an explicit overlay lock: a copy of `toolchain.lock` with exactly the candidate substitution, named on the command line (for example `toolchain.candidate-z3-5.5.0.lock`). The overlay lock digest is computed on the same rule as ToolchainDigest. Vet runs with the candidate first on PATH and the overlay lock as the lock input. It runs, as applicable to the tool: `scripts/doctor.sh --json --lock <overlay>`, the repository build and test gates that consume that tool, and every in-scope negative control. A negative control is a defective fixture that its gate must reject (a wrong candidate digest, a stale receipt, a mutated candidate binary, an expired hold, a too-young release). A negative control that its gate accepts fails vet. Vet does not modify `toolchain.lock`.

The vet receipt (`selune-update-vet/1`) records: tool, from-version, candidate version, candidate digest (sha256 of the candidate tree or binary set), overlay lock digest, git tree (`git rev-parse 'HEAD^{tree}'`) with a clean-tree flag that is true only when `git status --porcelain` was empty at vet time, the pre-vet lock digest (the ToolchainDigest of `toolchain.lock` before vet), one result per gate and negative control using only the result words in the common rules, the upstream release date and its age in days, and the receipt date. Any gate result other than passed, and any negative control not rejected, makes the receipt a failed receipt that pin must refuse.

### pin (UPD-007, UPD-008)

Pin is the only verb that changes `toolchain.lock`, and it changes it only from a vet receipt. Before writing, pin re-reads the receipt and checks all of: the receipt clean-tree flag is true and the checkout is clean at pin time (`git status --porcelain` empty), the receipt git tree equals the current `HEAD^{tree}`, the receipt pre-vet lock digest equals the ToolchainDigest of `toolchain.lock` at pin time, the receipt overlay lock digest equals the digest of the overlay lock presented at pin time, the candidate digest equals the digest of the candidate on disk, the receipt result is passed, and the release-age gate passed. Pin refuses, with `toolchain.lock` unchanged, on each of three binding controls separately: a changed or dirty tree, a changed baseline lock, and a changed or missing overlay lock; a changed candidate digest is also refused. On success pin writes the new pin, computes the new ToolchainDigest, and lists every existing receipt that carries the previous ToolchainDigest: those receipts become historical at that moment, and the list is part of the pin output so no later report can present one as current.

### hold (UPD-009)

A hold is the only way to stay behind past the freshness budget. Holds live in `toolchain.holds.json` beside `toolchain.lock`, one record per tool: tool, pinned version, covered upstream version (the latest eligible upstream version at record time), reason, evidence reference (a repo-relative path), evidence digest (the sha256 of that evidence file at record time), record date, recheck date and author. A hold with no pinned version, no covered upstream version, no reason, no evidence reference or no recheck date is refused. A hold is live only while all of these hold: the current date is on or before its recheck date, the pinned version in `toolchain.lock` still equals its pinned version, the latest eligible upstream version still equals its covered upstream version, and the sha256 of its evidence file still equals its evidence digest. It lapses at once when the pin changes, when a newer eligible upstream release appears, or when its evidence digest differs; after the recheck date it is expired and counts for nothing. Renewing is a new record with new evidence, not an edit of the date.

### freshness gate (UPD-010)

The gate computes, per pinned tool, the lag in days from the upstream release date of the latest release that passes the minimum release age to the run date. The gate first decides hold liveness per tool by the four checks in the hold section (recheck date, pinned version, covered upstream version, evidence digest recomputed at gate time). If the lag exceeds the freshness budget of 30 days (owner ruling 2026-12-11) and the tool has no live hold, the gate fails and names the tool, release date and lag. A live hold suppresses only the lag failure for that tool; it does not mark the tool current, and scan still reports it behind with the hold and its recheck date. An unpinned tool and an unknown upstream are reported as such and are never a pass. Per lead answer 2026-12-11 14:33 (provisional, pending the owner), an unknown upstream date is reported as `unknown` and listed in hygiene output but does not fail hygiene (the non-strict freshness call); it fails only `update freshness --strict`, which the release audit runs. A lag failure over budget with no live hold fails in both modes. MoonBit and drwatt hold recheck date 2027-01-11 is confirmed.

## Decisions

- One lock of record. The overlay lock is an input to vet and is never promoted except through pin, which rewrites `toolchain.lock` itself.
- Receipt-bound pin. Pin trusts no flag or environment override. There is no equivalent of an unpinned-solver override for pin.
- Holds are dated records, not comments. A reason without evidence and a recheck date is not a hold.
- Freshness measures from the upstream release date, not from the day a scan first saw it, so a long-unnoticed release cannot gain time by being noticed late.
- Result words are the common-rule words only: proved, passed, failed, disproved, counterexample, timeout, unknown, unsupported, cancelled, tool-error. Timeout, unknown, unsupported, cancelled and tool-error are never a pass.

## Evidence ceiling

This change is a specification. Its checks are real argv for the proposed `./bin/selune update` command and stay NEEDS-RUN until an implementation change lands them. Scan and freshness can reach L0 (measured report on this tree) at implementation; vet with passing negative controls reaches L1 for the candidate; pin and hold are record operations whose evidence is the receipt and hold record themselves.

## Open questions

- The two values (30 days, 7 days) are confirmed by owner ruling 2026-12-11.
- Whether the freshness gate runs in CI or as a doctor tier is an implementation decision for the follow-on change.
