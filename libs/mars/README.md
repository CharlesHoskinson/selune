# `libs/mars` (`hoskinson/agentic_mars`) — Native MoonBit 1.0 RC1 MARS 1.0 Toolchain

Project-agnostic, native **MoonBit 1.0 RC1** implementation of the **MARS 1.0** obligation language, semantic checker, Draft 2020-12 JSON/Lean 4 emitter, and native executable CLI (`mars1`).

## Architecture

- **`src/syntax/`** — Stateful lexer, recursive-descent parser (`mars 1.0`, `module` & `delta`, all 8 block kinds, multiline backtick terms, exact `file:line:col` spans), selector expansion (`A-001..A-010`, `IL-010{A,B}`), and canonical UTF-8 SHA-256 row hashing via `moonbitlang/x/crypto`.
- **`src/checker/`** — Semantic validator enforcing singleton fields, typed `USES`/`subject` binding, `stubbed` non-vacuity (`witness`/`drop`/`trivial`), `closed-prop` rejection, `signature` typed conclusions, non-normative `note` over-claim linting, `@row`/`@ruling` resolution, Quint/Veil 3-level scope separation (`model` vs `implementation`), `measured` receipt enforcement, artifact `--fresh` SHA-256 verification, DrWatt EARS `sha256-ears-utf8-v1:` staleness detection, and OpenSpec-style `delta` (`apply_delta` / `diff_documents`).
- **`src/emit/`** — Draft 2020-12 JSON emitters and built-in pure MoonBit structural schema validator (`schema_check.mbt`) checking `mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`, and `mars-review.v1.schema.json` with zero Python dependency, release-gate closure status JSON, and strict `-DwarningAsError=true` Lean 4.35.0 obligation scaffolds with typed `OWED` entries.
- **`cmd/` (`mars1`)** — Native executable CLI wiring real filesystem hashing, DrWatt manifest + companion `identities.json` joining, Quint 0.35.0 IR recompilation & `--exercise` / ITF replay, live Lean 4.35.0 + `MarsAudit.lean` kernel auditing, and native `self-test` & `verify-checklist` subcommands.

## Building & Testing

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

## CLI Usage (`mars1` / `./bin/selune mars`)

From the repository root, `./bin/selune mars` automatically builds and runs the native MoonBit release binary:

```bash
./bin/selune mars check path/to/obligations.mars --fresh
./bin/selune mars check path/to/obligations.mars --fresh --format json
./bin/selune mars check path/to/obligations.mars --exercise --format json
./bin/selune mars coverage path/to/obligations.mars --json
./bin/selune mars audit path/to/obligations.mars
./bin/selune mars status path/to/obligations.mars --audit --json
./bin/selune mars emit-graph path/to/obligations.mars --audit
./bin/selune mars emit-lean path/to/obligations.mars
./bin/selune mars diff base.mars revised.mars
./bin/selune mars apply base.mars delta.mars
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

Or invoke the built native release binary directly (`./libs/mars/_build/native/release/build/cmd/cmd.exe`).

## Native Self-Test & 10-Step Checklist Suite

```bash
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

Validates live native `mars1` execution with zero Python dependency against `mars-next/examples/token_escrow/obligations.mars`, `mars-next/examples/selune_commit_queue/obligations.mars`, pure MoonBit Draft 2020-12 structural schema validation (`mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`, `mars-review.v1.schema.json`), live Quint 0.35.0 + Lean 4.35.0 kernel audits, negative mutation regressions (`M1`–`M11`), and all 10 steps of the project-agnostic checklist.
