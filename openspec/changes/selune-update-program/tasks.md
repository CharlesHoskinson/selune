# Selune update program implementation checklist

All tasks are for the follow-on implementation change. This specification change implements none of them, so no box is ticked here.

## 1. Scan

- [ ] 1.1 Implement `./bin/selune update scan` per UPD-001 (specs/update-program/spec.md#requirement-upd-001-scan-read-only-lag-report)
- [ ] 1.2 Report unpinned tools and separate lockfiles per UPD-002 (specs/update-program/spec.md#requirement-upd-002-scan-unpinned-tools-and-separate-lockfiles)

## 2. Candidate

- [ ] 2.1 Implement side-by-side candidate install under the candidate cache per UPD-003 (specs/update-program/spec.md#requirement-upd-003-candidate-side-by-side-install)
- [ ] 2.2 Enforce the minimum release age of 7 days (owner ruling 2026-12-11) per UPD-004 (specs/update-program/spec.md#requirement-upd-004-minimum-release-age-gate)

## 3. Vet

- [ ] 3.1 Implement vet through an explicit overlay lock with all gates and negative controls per UPD-005 (specs/update-program/spec.md#requirement-upd-005-vet-through-explicit-overlay-lock)
- [ ] 3.2 Issue the bound vet receipt (`selune-update-vet/1`) per UPD-006 (specs/update-program/spec.md#requirement-upd-006-vet-receipt-binding)

## 4. Pin

- [ ] 4.1 Implement pin only from a receipt bound to the current clean tree, the current pre-vet lock digest, the overlay lock digest and the candidate digest, with refusal controls for changed tree, baseline lock and overlay lock, per UPD-007 (specs/update-program/spec.md#requirement-upd-007-pin-only-from-bound-vet-receipt)
- [ ] 4.2 List the receipts the new ToolchainDigest makes historical per UPD-008 (specs/update-program/spec.md#requirement-upd-008-pin-lists-historical-receipts)

## 5. Hold and freshness

- [ ] 5.1 Implement the dated, evidenced hold record in `toolchain.holds.json`, binding pinned version, covered upstream version and evidence digest with lapse on any change, per UPD-009 (specs/update-program/spec.md#requirement-upd-009-hold-dated-evidenced-record)
- [ ] 5.2 Implement the freshness gate with the 30-day budget (owner ruling 2026-12-11) per UPD-010 (specs/update-program/spec.md#requirement-upd-010-freshness-gate-without-live-hold)

## 6. Validation of this specification

- [ ] 6.1 Run `drwatt validate` on this change manifest and record the exact result
- [ ] 6.2 Run `openspec validate selune-update-program --strict` and record the exact result
- [ ] 6.3 Owner ruling received 2026-12-11 (30 days, 7 days); no implementation task starts from this specification change
