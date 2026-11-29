# `libs/mars` (`hoskinson/agentic_mars`) — Native MoonBit 1.0 RC1 MARS 1.0 Toolchain

Project-agnostic, native **MoonBit 1.0 RC1** implementation of the **MARS 1.0** obligation language, semantic checker, Draft 2020-12 JSON/Lean 4 emitter, and native executable CLI (`mars1`).

## Architecture

- **`src/syntax/`** — Stateful lexer, recursive-descent parser (`mars 1.0`, `module` & `delta`, all 8 block kinds, multiline backtick terms, exact `file:line:col` spans), selector expansion (`A-001..A-010`, `IL-010{A,B}`), and canonical UTF-8 SHA-256 row hashing via `moonbitlang/x/crypto`.
- **`src/checker/`** — Semantic validator enforcing singleton fields, typed `USES`/`subject` binding, `stubbed` non-vacuity (`witness`/`drop`/`trivial`), `closed-prop` rejection, `signature` typed conclusions, non-normative `note` over-claim linting, `@row`/`@ruling` resolution, Quint/Veil 3-level scope separation (`model` vs `implementation`), `measured` receipt enforcement, artifact `--fresh` SHA-256 verification, DrWatt EARS `sha256-ears-utf8-v1:` staleness detection, and OpenSpec-style `delta` (`apply_delta` / `diff_documents`).
- **`src/emit/`** — Draft 2020-12 JSON emitters conforming to `mars-diagnostic.v1.schema.json` and `mars-graph.v1.schema.json`, release-gate closure status JSON, and strict `-DwarningAsError=true` Lean 4.35.0 obligation scaffolds with typed `OWED` entries.
- **`cmd/` (`mars1`)** — Native executable CLI wiring real filesystem hashing, DrWatt manifest + companion `identities.json` joining, and Quint IR JSON symbol loading into the checker and emitters.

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

## CLI Usage (`mars1`)

```bash
MARS1=./_build/native/release/build/cmd/cmd.exe

$MARS1 check path/to/obligations.mars --fresh
$MARS1 check path/to/obligations.mars --fresh --format json
$MARS1 coverage path/to/obligations.mars --json
$MARS1 status path/to/obligations.mars --json
$MARS1 emit-graph path/to/obligations.mars
$MARS1 emit-lean path/to/obligations.mars
$MARS1 diff base.mars revised.mars
$MARS1 apply base.mars delta.mars
```

## Cross-Validation Suite

```bash
uv run --offline --with jsonschema python3 libs/mars/cmd/verify_mars_mbt.py
```

Validates live native `mars1` execution against `mars-next/examples/token_escrow/obligations.mars`, `mars-next/examples/selune_commit_queue/obligations.mars`, Draft 2020-12 JSON schemas (`mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`), and live negative mutation cases (mutated EARS sentence, `closed-prop`, missing `receipt` on `measured`, unauthorized `THE` delta).
