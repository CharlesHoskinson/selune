# `libs/mars` (`hoskinson/agentic_mars`): native MoonBit 1.0 RC1 MARS toolchain (`mars1 1.1.0`, accepts MARS 1.0 and 1.1)

The native compiler accepts MARS 1.0 and 1.1. See the [MARS 1.1 specification](../../mars-next/spec/MARS-1.1.md) for production proof bindings, Diffo imports and differential conformance.

This module is a project-agnostic, native MoonBit 1.0 RC1 implementation of the MARS obligation language. It accepts MARS 1.0 and 1.1 modules; `./bin/selune mars --version` reports `mars1 1.1.0`, although the `--help` header still says `MARS 1.0 CLI`. The MARS 1.1 statement-status additions land with lane R3 of the v0.7.0 release wave, are present in the uncommitted working tree, and await the lead's commit. It has a semantic checker, a Draft 2020-12 JSON and Lean 4 emitter, and a native executable CLI (`mars1`).

## Architecture

- `src/syntax/`: stateful lexer, recursive-descent parser (`mars 1.0`, `module` & `delta`, all 8 block kinds, multiline backtick terms, exact `file:line:col` spans), selector expansion (`A-001..A-010`, `IL-010{A,B}`), and canonical UTF-8 SHA-256 row hashing via `moonbitlang/x/crypto`.
- `src/checker/`: semantic validator that enforces singleton fields, typed `USES`/`subject` binding, `stubbed` non-vacuity (`witness`/`drop`/`trivial`), `closed-prop` rejection, `signature` typed conclusions, non-normative `note` over-claim linting, `@row`/`@ruling` resolution, Quint/Veil 3-level scope separation (`model` vs `implementation`), `measured` receipt enforcement, artifact `--fresh` SHA-256 verification, DrWatt EARS `sha256-ears-utf8-v1:` staleness detection, and OpenSpec-style `delta` (`apply_delta` / `diff_documents`).
- `src/emit/`: Draft 2020-12 JSON emitters and a built-in pure MoonBit structural schema validator (`schema_check.mbt`) that checks `mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`, and `mars-review.v1.schema.json` with zero Python dependency, release-gate closure status JSON, and strict `-DwarningAsError=true` Lean 4.36.0 obligation scaffolds with typed `OWED` entries.
- `cmd/` (`mars1`): native executable CLI. It hashes real files, enforces optional Level 3 `code_pin` / `x-code-pin` file+SHA-256+symbol pins, runs live `moon prove` checks on `x-moonprove` rows (`mars prove` / `check --fresh` / `audit`), joins the DrWatt manifest with its companion `identities.json`, recompiles Quint 0.35.0 IR with `--exercise` and ITF replay, runs live Lean 4.36.0 kernel audits with the bundled `libs/mars/lean/MarsAudit.lean`, and has native `self-test` and `verify-checklist` subcommands.
- `lean/MarsAudit.lean`: self-contained Lean 4.36.0 kernel fidelity and trust-budget auditor resolved automatically before falling back to `mars-next/lean/MarsAudit.lean` or `MARS_AUDIT`.

## Build and test

```bash
export PATH="$HOME/.moon/bin:$PATH"
export LC_ALL=C TZ=UTC
cd libs/mars

# Test pure library packages across wasm, native, and js
moon check --frozen --deny-warn
moon test src/syntax src/checker src/emit --frozen --deny-warn --target wasm
moon test src/syntax src/checker src/emit --frozen --deny-warn --target native
moon test src/syntax src/checker src/emit --frozen --deny-warn --target js

# Build native release executable (`_build/native/release/build/cmd/cmd.exe`)
moon build --frozen --target native --release --deny-warn cmd
```

## CLI usage (`mars1` / `./bin/selune mars`)

From the repository root, `./bin/selune mars` builds the native MoonBit release binary if needed and runs it:

```bash
./bin/selune mars check path/to/obligations.mars --fresh
./bin/selune mars check path/to/obligations.mars --fresh --format json
./bin/selune mars check path/to/obligations.mars --exercise --format json
./bin/selune mars coverage path/to/obligations.mars --json
./bin/selune mars audit path/to/obligations.mars
./bin/selune mars prove path/to/obligations.mars
./bin/selune mars status path/to/obligations.mars --audit --json
./bin/selune mars emit-graph path/to/obligations.mars --audit
./bin/selune mars emit-lean path/to/obligations.mars
./bin/selune mars diff base.mars revised.mars
./bin/selune mars apply base.mars delta.mars
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

Or invoke the built native release binary directly (`./libs/mars/_build/native/release/build/cmd/cmd.exe`).

## Native self-test and 10-step checklist

```bash
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

These commands run the native `mars1` binary, with no Python dependency, against `mars-next/examples/token_escrow/obligations.mars` and `mars-next/examples/selune_commit_queue/obligations.mars`. They check the pure MoonBit Draft 2020-12 structural schema validation (`mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`, `mars-review.v1.schema.json`), run live Quint 0.35.0 and Lean 4.36.0 kernel audits and the negative mutation regressions (`M1` to `M11`), and run all 10 steps of the project-agnostic checklist.
