---
title: LedgerFlow Beta Application
type: entity
tags: ledgerflow, beta-app, accounting, moonbit, moon-prove, verification
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md; CONTRACTS.md; docs/MARS.md
last_updated: 2026-11-29
---

## Overview

LedgerFlow (`beta-app/ledgerflow/`) is Selune's 7-package MoonBit reference application implementing a double-entry ledger, authenticated API gateway, and rate limiter. It serves as the end-to-end stress test for Selune's semantic edits, context packing, `moon prove` verification, and held-out external acceptance testing.

## Architecture and Verification Status

- **7 MoonBit packages (measured)**: Includes `ledger` (with pure `kernel/kernel_spec.mbtp`), `auth`, `api`, `ratelimit`, CLI runner, and supporting packages (see [[architecture-infrastructure]]).
- **Baseline test suite (measured)**: Passes 15/15 root tests and 18/18 external workspace tests (including 3 held-out acceptance cases); CLI demo reports 2 balanced entries and 0 trial balance.
- **Audit-hardened invariants**: Round-1 remediation addressed four major correctness findings:
  1. Checked arithmetic through the public posting path rather than proving only an unbounded pure kernel (P0-16).
  2. Authenticated token verification against an explicit trusted clock rather than public digest tags (P1-12).
  3. Defensive copying of mutable posting arrays at the journal boundary to enforce immutability (P1-13).
  4. Exact fractional remainder accounting and overflow checks in the token-bucket rate limiter (P1-14).
- **Honest benchmark provenance**: Benchmark verification separates live measured operations from modeled fleet cost assumptions (P1-15 through P1-18).

## Related Pages

- Platform context: [[SelunePlatform]], [[architecture-infrastructure]], [[contracts]].
- Verification methods: [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[WorkstreamStatus]].
