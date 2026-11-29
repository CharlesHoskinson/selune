---
title: Content-Addressed Identity
type: concept
tags: identity, hashing, sha256, moonbit, mars, reproducibility
sources: CONTRACTS.md; toolchain.lock; mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-28
---

## Definition

Content-Addressed Identity replaces fragile line numbers, file paths, and mutable labels with deterministic cryptographic digests derived from canonical normalized representations. Across Selune, code symbols, module interfaces, toolchain pins, MARS obligations, and verification evidence are addressed by content hash.

## Core Identifiers

- **Symbol and AST identity (`libs/identity`)**: Assigns each MoonBit declaration a `DefId`, an alpha-normalized `BodyHash` (invariant under consistent parameter renaming, including inside interpolated expressions per P1-07), and an interface-level `ApiHash`.
- **Toolchain identity (`toolchain.lock`)**: Binds compiler, solver, runtime, and vendor commits into a single `ToolchainDigest` (`tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`, measured).
- **MARS obligation identity (`mars-next/`)**: Every `.mars` import verifies a 64-hex SHA-256 digest before resolution, and every graph row carries the SHA-256 of canonical UTF-8 JSON (`kind`, `id`, `title`, `fields`, `the_form`), automatically marking reviews `STALE` on any change.
- **Evidence immutability (`CONTRACTS.md`)**: Validation receipts are hashed over their immutable subject and closure; landing and supersession are logged as separate events so historical evidence digests never mutate (P0-05).

## Why It Matters

- Enables sound cache lookup and [[ReadSetSemanticReplay]] without false cache hits.
- Prevents stale proof credit or silent drift between source trees, reviews, and receipts (see [[NonUpgradableEvidence]]).

## Related Pages

- Primary sources: [[contracts]], [[toolchain-lock]], [[mars-1-0-spec]].
- Consumers: [[SelunePlatform]], [[MarsObligationCompiler]], [[SpeculativeCommitQueue]].
