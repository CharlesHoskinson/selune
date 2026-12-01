# `@silverfire/crypto` — TypeScript / Zero-Dependency ESM SDK

Public verification and safe multicore worker-pool binding for Silverfire v0.3.0.

## Highlights
- Zero external runtime dependencies, zero `SharedArrayBuffer` / COOP-COEP requirement.
- Static capability separation: exposes `SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL` only (`SF_CAP_CUSTODY_SIGN` and signing functions are statically omitted on Web/JS).
- Preserves the exact Cardano Plutus V3 CIP-49 3-way verification outcome (`Valid`, `InvalidSignature`, `MalformedInput`) matching `ffi/c/include/silverfire.h` 1:1.
- Multi-worker `openMtPool` wraps `libs/silverfire_mt_web` (`wasm-gc` or `js` kernel) across `W = 1..16` with W-invariant `canonicalDigest` and exact `firstErrorSlot`.

## Verification
```bash
node bindings/ts/test/conformance.mjs
tsc --noEmit --strict --module nodenext --moduleResolution nodenext --target es2022 bindings/ts/test/typecheck.ts
```
