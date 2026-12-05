# Silverfire closure execution plan

## Single-writer ownership

| Cell | Sole write scope and deliverable |
| --- | --- |
| C1 | ARM64 kernel sources, `sf_jasmin_abi.h`, kernel ABI vectors and source-level Jasmin checks. Hand build-rule changes to C6. |
| C2 | `mbcrypto.c`, native bridge and dispatch, C helper hardening, signal masking and FEAT_DIT. Hand shared release flags to C6. |
| C3 | Per-host tool and dependency locks plus stage-zero analyzer fixtures. Publish tool digests to C4 and C6. |
| C4 | Linked analyzer scripts, relational gate and authenticated dual-host evidence. Consume frozen ELF and tool identities. |
| C5 | Signing benchmark instrumentation, CFP-020 isolation controls, dudect and latency receipts. Use the frozen ELF for production measurement. |
| C6 | Jasmin `Makefile`, generated assembly and `JASMIN-MANIFEST.json`, raw reproducibility and huginn full-wire receipts. Freeze build-rule edits before Wave 2. |
| C7 | Browser envelope, PRF, signing core, OPFS WAL, browser custody model and associated browser tests. |
| C8 | Chromium runtime lock, timing worker, timing admission checks and calibrated controls. |
| C9 | Multicore launcher, worker lifecycle model and MT-001 owner contract. Submit CAG-26 wording to Coordinator. |
| C10 | SafeGCD30 model, proof and runtime guard sources with scoped controls. |
| Warden | Read-only release checks and Warden log. Check proof controls, immutable rows and file ownership. |
| Coordinator | Central SFC docs and ledgers, CAG changes, owner decision record, dependency sequencing and freeze declaration. |

One writer per file. C6 may prepare mandatory build-rule and manifest inputs before freeze. Final C6 qualification runs in Wave 2. C5 delivers proposed production optimization changes to C1 or C2 before freeze. C4 and C6 depend on C3. C4 and C5 require the frozen outputs of C1 and C2. C6 qualifies the frozen output from C1. C7 and C8 use distinct write sets.

## Wave 0 — Foundation and spec land

- [x] Reconcile both reviews, regenerate source bindings and run live draft structure and coverage checks.
- [x] Record owner decisions and the v0.4.0 freeze date. `due unset` remains explicit until that date exists.
- [x] C10 supplies a kernel-checked witness and one drop for a real load-bearing premise. Bind the actual Lean declarations in the first integration commit.
- [x] Warden confirms `drop_count > 0` and WD-MARS-003 before the package enters `openspec/changes/`. Run `mars1 audit` on the typed proof with the policy controls.
- [x] Convert the scratch-view paths to repository-relative paths from the landed module. Check fresh input digests.
- [x] Coordinator lands the approved OpenSpec, EARS and MARS foundation after the proof control gate.

## Wave 1 — Parallel implementation and qualification setup

- [ ] C1 lands ARM64 kernels, guarded frames and mandatory Jasmin gates for SFC-001.
- [ ] C2 covers both C helpers, spill exclusions, signal policy and DIT admission for SFC-023, 025 and 026.
- [ ] C3 qualifies both analyzer toolchains and planted controls for SFC-024.
- [ ] C7 implements SFC-008–010, 027–029 and 037 including crash recovery and logical retirement.
- [ ] C8 pins and calibrates Chromium under SFC-011 and SFC-030.
- [ ] C9 receives owner approval for MT-001 and CAG-26. Prove or check the declared finite worker model and run SFC-014–016, 031 and 038 fixtures.
- [ ] C10 checks SFC-017–020 and SFC-032. Land and qualify the SFC-022 runtime guard. Keep missing P3 evidence owed.
- [ ] Coordinator collects C6 build-rule integration and fixes any SFC-021 gate finding.

## ELF Freeze

- [ ] Record source tree, both ELF sets, full build inputs, control fixtures and corpus digests.
- [ ] Reject foreign or benchmark-only artifact IDs. Run the hard gates on the frozen release scope.
- [ ] Confirm immutable row hashes and scope, Wave 1 evidence and ownership handoffs.

## Wave 2 — Parallel frozen-artifact checks

- [ ] C4 runs SFC-002–005 and 033–035 across both frozen ELF sets. Include SFC-022 guard scope. Authenticate separate raw logs and finish conjunctive owner-ledger admission.
- [ ] C5 runs SFC-006, 007 and 036, all four native timing cells, and the independent candidate/reference measurement. Publish misses as owed.
- [ ] C6 checks raw parity and the unconditional full-wire huginn benchmark for SFC-012 and SFC-013.
- [ ] Warden checks permanent boundaries, exact pins and applicable no-escape proof policy.
- [ ] Coordinator records the independent release audit and applies accepted evidence in the owner ledgers. Refreeze and rerun affected checks after any artifact change.
