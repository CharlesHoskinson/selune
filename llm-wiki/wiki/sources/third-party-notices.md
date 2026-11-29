---
title: Third-Party Notices and Licensing Inventory
type: source
date: 2026-11-28
source_file: THIRD_PARTY_NOTICES.md
source_url: local
tags: licensing, apache-2.0, compliance, third-party, governance
sources: THIRD_PARTY_NOTICES.md
last_updated: 2026-11-28
---

## Summary

`THIRD_PARTY_NOTICES.md` records Selune's clean Apache-2.0 release licensing posture and enumerates all third-party schemas and external references after Iteration 2 audit remediation (P0-17 and P0-18).

## Key Claims

- **Canonical Apache-2.0 license (measured)**: Root `LICENSE` matches the verbatim canonical Apache-2.0 text (11,358 bytes, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc2523d30`), fixing P0-17 alterations.
- **Third-party study cleanup (measured)**: Removed 233 redistributed third-party files (approximately 4.0 MiB) from `docs/effect-concurrency-study/` and `docs/quint-veil-study/` to eliminate unlicensed redistribution risk (P0-18).
- **Retained attributed schemas**: Explicitly attributes `ogs-1.1.0.schema.json` under Apache-2.0 and documents vendor repository provenance fetched separately via `scripts/fetch-vendor.sh` against `toolchain.lock`.

## Key Quotes

- Vendor repositories are fetched on demand against pinned commits in `toolchain.lock` rather than copied ad hoc without license bundles.

## Connections

- Grounds release compliance in [[SelunePlatform]], [[toolchain-lock]], and [[WorkstreamStatus]].
- Reinforces provenance hygiene described in [[wiki-llm-workflow]].

## Contradictions

- Round-1 Astra audit (P0-17, P0-18) flagged altered Apache-2.0 clauses and 233 unbundled study files; both defects are resolved and recorded here.
