---
title: Verified MoonBit 1.0 RC1 Toolchain Facts
type: source
date: 2026-11-28
source_file: docs/TOOLCHAIN-FACTS.md
source_url: local
tags: moonbit, toolchain, dsl, moon-ide, moon-prove
sources: docs/TOOLCHAIN-FACTS.md
last_updated: 2026-11-28
---

## Summary

`docs/TOOLCHAIN-FACTS.md` records live experimental verification of MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`) on `linux-aarch64`, resolving Section 23 open assumptions from the architecture specification. It documents the mandatory `.mod`/`.pkg` DSL syntax, workspace path dependencies, `moon ide` subcommands, `moon prove` solver behavior, and M0 reproducibility runs.

## Key Claims

- **Manifest DSL migration (measured)**: MoonBit 1.0 RC1 rejects legacy `moon.mod.json` and `moon.pkg.json`; modules require `moon.mod` (`import { ... }`) and `moon.pkg` DSL files, and local path dependencies are configured via per-module `moon.work` files.
- **Strict warning hygiene (measured)**: Under `--deny-warn`, legacy trailing `derive(...)`, `.trim_space()`, `StringView::to_string()`, `{}`, and `.as_string()` fail; code uses `#derive(...)`, `.trim()`, `.to_owned()`, `Map([])`, and explicit `Json` pattern matching.
- **`moon ide` semantic surface (measured)**: Live golden tests verified `peek-def`, `find-references`, `rename`, `hover`, `outline`, `analyze`, `doc`, `workspace-symbols`, and `codelens` output parsing in `libs/toolchain`.
- **`moon prove` live behavior (measured)**: Tested across 16/16 live runner checks, distinguishing solver-less `missing_solver`, live `z3 5.3.3` `proved` verdicts, and explicit rejection of false contracts.
- **M0 deterministic reproducibility (measured)**: Three consecutive runs with `LC_ALL=C TZ=UTC` produced byte-identical `moon check` output and `.mbti` interface files.

## Key Quotes

- MoonBit 1.0 RC1 requires `moon.mod` and `moon.pkg` DSL syntax; inline path dependencies inside `moon.mod` are rejected in favor of `moon.work`.

## Connections

- Complements [[toolchain-lock]] and explains rules enforced in [[SelunePlatform]] and [[devex-onboarding]].
- Documents the root cause tracked in [[SelfImprovementMemory]] (`moon-mod-manifest-syntax`).

## Contradictions

- Older architecture notes referenced `moon.mod.json` and `deps = [...]`; `docs/TOOLCHAIN-FACTS.md` supersedes those pre-RC1 assumptions with measured RC1 behavior.
