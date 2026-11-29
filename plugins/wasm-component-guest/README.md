# MoonBit Wasm Component Model guest template (`wit-bindgen`)

Template for compiling MoonBit Agentic Platform analyzers and plugins into standard WebAssembly Component Model binaries for browsers, edge sandboxes, and Wasmtime/JCO hosts (Architecture Sec 16).

## Layout

- `wit/world.wit`: Component Model WIT definition (`moonbit:agentic@1.0.0`, world `agentic-guest`) that imports opaque-handle `keyed-crypto` and exports `analyzer`.
- `gen/interface/moonbit/agentic/analyzer/stub.mbt`: guest implementation stub aligned with `wit-bindgen moonbit`.

## Build and componentize workflow

Verified against `bytecodealliance/wit-bindgen` MoonBit guest documentation:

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
- MoonBit removed the legacy 8-byte data pointer offset for strings, bytes, and arrays. Always regenerate bindings with a `wit-bindgen` version that matches the pinned MoonBit toolchain in `toolchain.lock`, so components never hit runtime string or byte corruption.
- Browser JavaScript hosts without WASI can pair this component (via `jco transpile`) with asynchronous WebCrypto for host `keyed-crypto` imports.
