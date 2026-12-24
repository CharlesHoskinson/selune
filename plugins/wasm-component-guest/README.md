# MoonBit Wasm Component Model guest template (`wit-bindgen`)

Template for compiling Selûne (MoonBit 1.0 RC3, `28fdeb4c`) analyzers and plugins into standard WebAssembly Component Model binaries for browsers, edge sandboxes, and Wasmtime/JCO hosts (Architecture Sec 16). Check the pinned RC3 toolchain (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218` in `toolchain.lock`) via `./bin/selune doctor --strict-tier 1 --json` or [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Layout

- `wit/world.wit`: Component Model WIT definition (`moonbit:agentic@1.0.0`, world `agentic-guest`) that imports opaque-handle `keyed-crypto` and exports `analyzer`.
- `gen/interface/moonbit/agentic/analyzer/stub.mbt`: guest implementation stub aligned with `wit-bindgen moonbit` (checked against strict 10-value Sec 8 evidence statuses used by `mars1 1.1.0` / `./bin/selune mars`).

## Build and componentize workflow

Aligned with `bytecodealliance/wit-bindgen` MoonBit guest documentation:

```bash
# 1. Generate/refresh MoonBit WIT guest bindings (preserves stub.mbt via --ignore-stub)
wit-bindgen moonbit wit/ \
  --world agentic-guest \
  --out-dir . \
  --derive-debug \
  --derive-eq \
  --derive-error \
  --ignore-stub

# 2. Compile MoonBit guest to core WebAssembly
moon build --target wasm   # add --debug to retain DWARF/name symbols

# 3. Embed WIT metadata and wrap core Wasm into a Wasm Component
wasm-tools component embed wit target/wasm/release/build/gen/gen.wasm -o target/gen.wasm
wasm-tools component new target/gen.wasm -o target/gen.component.wasm
```

## MoonBit ABI compatibility note

Per upstream `bytecodealliance/wit-bindgen`:
- `wit-bindgen moonbit` emits inline Wasm helpers for strings, bytes, and arrays (`#export_name` annotations in the `gen` export package).
- MoonBit removed the legacy 8-byte data pointer offset for strings, bytes, and arrays. Always regenerate bindings with a `wit-bindgen` version that matches the pinned MoonBit 1.0 RC3 toolchain in `toolchain.lock`, so components never hit runtime string or byte corruption.
- Browser JavaScript hosts without WASI can pair this component (via `jco transpile`) with asynchronous WebCrypto for host `keyed-crypto` imports.
