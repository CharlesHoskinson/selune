# Selûne v0.3.2 implementation tasks

Freeze the baseline and capture approved public contracts before changing behavior. Carry the qualified guards into candidate builds before testing performance. Run release admission last.

## Bootstrap the compiled gate

- [ ] V032-H-042 Unified compiled CT checks. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-042-unified-compiled-ct-checks).

## CT disassembly and SafeGCD

Freeze artifact inventory and policies before enabling independent symbol and receipt gates.

- [ ] V032-H-001 Exact disassembly symbol identity. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-001-exact-disassembly-symbol-identity).
- [ ] V032-H-002 SafeGCD30 compiled coverage. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-002-safegcd30-compiled-coverage).
- [ ] V032-H-003 SafeGCD30 mathematical bounds. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-003-safegcd30-mathematical-bounds).
- [ ] V032-H-004 Mandatory symbol families. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-004-mandatory-symbol-families).
- [ ] V032-H-005 Retry schedule wiring. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-005-retry-schedule-wiring).
- [ ] V032-H-006 Receipt artifact I/O. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-006-receipt-artifact-io).
- [ ] V032-H-007 Field evidence and utility contracts. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-007-field-evidence-and-utility-contracts).
- [ ] V032-H-008 Codec utility contracts. Run the scenarios in the [capability spec](specs/ct-disassembly-and-safegcd/spec.md#requirement-v032-h-008-codec-utility-contracts).

## Wycheproof fast rejection

Freeze the precedence contract first. Review it before optimizing any rejection path.

- [ ] Approve and digest-pin receipts/verification-precedence-v032.json before optimizing verification.
- [ ] V032-H-009 Compound-invalid error precedence. Run the scenarios in the [capability spec](specs/wycheproof-fast-reject/spec.md#requirement-v032-h-009-compound-invalid-error-precedence).
- [ ] V032-H-010 Early parser and native terminal statuses. Run the scenarios in the [capability spec](specs/wycheproof-fast-reject/spec.md#requirement-v032-h-010-early-parser-and-native-terminal-statuses).
- [ ] V032-H-011 Shared DER framing kernel. Run the scenarios in the [capability spec](specs/wycheproof-fast-reject/spec.md#requirement-v032-h-011-shared-der-framing-kernel).
- [ ] V032-H-012 Public curve evidence and table errors. Run the scenarios in the [capability spec](specs/wycheproof-fast-reject/spec.md#requirement-v032-h-012-public-curve-evidence-and-table-errors).
- [ ] V032-H-013 Invalid-input benchmark. Run the scenarios in the [capability spec](specs/wycheproof-fast-reject/spec.md#requirement-v032-h-013-invalid-input-benchmark).

## Vault FFI and Schnorr custody

Qualify FFI surfaces, arena setup and cleanup before integrating guarded signers.

- [ ] V032-H-014 Native signing input and attempt binding. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-014-native-signing-input-and-attempt-binding).
- [ ] V032-H-015 Guarded Schnorr custody. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-015-guarded-schnorr-custody).
- [ ] V032-H-016 Wipe verification and quarantine. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-016-wipe-verification-and-quarantine).
- [ ] V032-H-017 Guarded fallback and import residency. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-017-guarded-fallback-and-import-residency).
- [ ] V032-H-018 Keyed HMAC workspace. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-018-keyed-hmac-workspace).
- [ ] V032-H-019 Arena setup and host geometry. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-019-arena-setup-and-host-geometry).
- [ ] V032-H-020 Curve facade and stored-key check. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-020-curve-facade-and-stored-key-check).
- [ ] V032-H-021 Vault evidence binding. Run the scenarios in the [capability spec](specs/vault-ffi-and-schnorr-custody/spec.md#requirement-v032-h-021-vault-evidence-binding).

## ARM64 DIT and Jasmin closure

Check candidate guards and link closure before collecting cross-host and relational evidence.

- [ ] V032-H-022 ARM64 DIT ownership. Run the scenarios in the [capability spec](specs/arm64-dit-and-jasmin-closure/spec.md#requirement-v032-h-022-arm64-dit-ownership).
- [ ] V032-H-023 Generated manifest and build flags. Run the scenarios in the [capability spec](specs/arm64-dit-and-jasmin-closure/spec.md#requirement-v032-h-023-generated-manifest-and-build-flags).
- [ ] V032-H-024 JasminSf002 cross-host reproducibility. Run the scenarios in the [capability spec](specs/arm64-dit-and-jasmin-closure/spec.md#requirement-v032-h-024-jasminsf002-cross-host-reproducibility).
- [ ] V032-H-025 JasminSf018 linked relational checks. Run the scenarios in the [capability spec](specs/arm64-dit-and-jasmin-closure/spec.md#requirement-v032-h-025-jasminsf018-linked-relational-checks).
- [ ] V032-H-026 ARM64 performance attribution. Run the scenarios in the [capability spec](specs/arm64-dit-and-jasmin-closure/spec.md#requirement-v032-h-026-arm64-performance-attribution).

## Custody, multicore and browser polish

Land custody evidence before qualifying durable use and verify worker/browser artifacts before admitting their runtime results.

- [ ] V032-H-027 Authenticated compaction recovery. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-027-authenticated-compaction-recovery).
- [ ] V032-H-028 Bounded custody hot path. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-028-bounded-custody-hot-path).
- [ ] V032-H-029 Provider WAL and directory identity. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-029-provider-wal-and-directory-identity).
- [ ] V032-H-030 Storage-specific custody measurements. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-030-storage-specific-custody-measurements).
- [ ] V032-H-031 JasminSf016 custody crash replay. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-031-jasminsf016-custody-crash-replay).
- [ ] V032-H-032 MT-001 worker lifetime and isolation. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-032-mt-001-worker-lifetime-and-isolation).
- [ ] V032-H-033 Multicore bounded and release-link checks. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-033-multicore-bounded-and-release-link-checks).
- [ ] V032-H-034 Multicore scheduling qualification. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-034-multicore-scheduling-qualification).
- [ ] V032-H-035 Pinned browser worker closure. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-035-pinned-browser-worker-closure).
- [ ] V032-H-036 Browser envelope and wipe scope. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-036-browser-envelope-and-wipe-scope).
- [ ] V032-H-037 WasmSign051 scoped timing validation. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-037-wasmsign051-scoped-timing-validation).
- [ ] V032-H-038 Reachability and physical authentication scope. Run the scenarios in the [capability spec](specs/custody-multicore-browser-polish/spec.md#requirement-v032-h-038-reachability-and-physical-authentication-scope).

## Formalism pipeline automation

Run bounded controls early. Integrate receipt and publication gates after producer fields stabilize.

- [ ] V032-H-039 Proof mirror auto-registration. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-039-proof-mirror-auto-registration).
- [ ] V032-H-040 Manifest-driven negative invariants. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-040-manifest-driven-negative-invariants).
- [ ] V032-H-041 Bounded protocol controls. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-041-bounded-protocol-controls).
- [ ] V032-H-043 Pre-cut benchmark provenance. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-043-pre-cut-benchmark-provenance).
- [ ] V032-H-044 Receipt-derived values and digests. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-044-receipt-derived-values-and-digests).
- [ ] V032-H-045 Release graph and documentation integrity. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-045-release-graph-and-documentation-integrity).
- [ ] V032-H-046 Evidence ceiling and permanent scope. Run the scenarios in the [capability spec](specs/formalism-pipeline-automation/spec.md#requirement-v032-h-046-evidence-ceiling-and-permanent-scope).

## Candidate admission

- [ ] Freeze exact source, code pins, link artifacts, toolchain and all accepted scoped receipts.
- [ ] Verify the five existing open-row release conditions in the design and update their owning ledgers only after review.
- [ ] Require enforcing H-039–046 checks, including WD-DRIFT-001, the per-primitive negative checks, selune ct-gate, WD-BENCH-001 and the boundary guard.
- [ ] Require H-041 before the cut. Keep H-003 open until an exact theorem is admissible. Publish no SafeGCD30 L3 claim in v0.3.2.
- [ ] Run MARS fresh checks and verify source coverage. Review evidence or audit proofs separately before assigning credit.
- [ ] Confirm the native L2 cap and permanent trust inventory against the baseline. Publish exact open items and evidence scopes.
