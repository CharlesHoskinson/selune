---
title: Toolchain Lock Manifest
type: source
date: 2026-11-28
source_file: toolchain.lock
source_url: local
tags: toolchain, reproducibility, pins, solvers, vendor
sources: toolchain.lock
last_updated: 2026-11-28
---

## Summary

`toolchain.lock` pins the exact versions, commits, and solver stack for Selune's reproducible build and verification environment on Linux `aarch64`, producing the canonical `ToolchainDigest` (`tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`). It is the sole source of truth consumed by `scripts/fetch-vendor.sh`, `scripts/doctor.sh`, and validation receipts.

## Key Claims

- **MoonBit 1.0 RC1 core stack (measured)**: `moon 0.1.20261126 (ccd306a)`, `moonc v1.0.0-rc1+3c0520448`, `core 1.0.0-rc1+3c0520448`, and `moonbitlang/x@0.5.9`.
- **Formal verification toolchain (measured)**: `quint = "0.35.0"`, `lean = "4.35.0"`, `veil = "2.0"` (commit prefix `57447722`), and SMT solvers `["z3 5.3.3", "cvc5 1.4.2"]`.
- **Host runtimes (measured)**: `node = "26.13.1"` and `python = "3.14.8"`.
- **Vendor repository pins (measured)**: Pins exact commits for `moonbitlang/tree-sitter-moonbit`, `moonbitlang/parser`, and `moonbitlang/moonbit-agent-guide`, verified by `scripts/fetch-vendor.sh --verify-only` (3/3 OK).
- **ToolchainDigest integrity**: Recomputing the SHA-256 of `toolchain.lock` binds every validation receipt and proof audit to one immutable environment snapshot.

## Key Quotes

- `ToolchainDigest`: `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (measured after Iteration 2 P1-20 pin alignment).

## Connections

- Verified empirically in [[toolchain-facts]] and checked automatically by [[devex-onboarding]].
- Grounded in [[ContentAddressedIdentity]] and [[ThreeLevelAssurance]] across [[SelunePlatform]].
- Tracks drift remediation recorded in [[SelfImprovementMemory]].

## Contradictions

- Early M0 lock listed `quint = "0.34.0"` with no SMT solvers; Iteration 2 audit P1-20 updated `toolchain.lock` to match the live host (`quint 0.35.0`, `z3 5.3.3`, `cvc5 1.4.2`, `lean 4.35.0`, `node 26.13.1`) and refreshed `ToolchainDigest`.
