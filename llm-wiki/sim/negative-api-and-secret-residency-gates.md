---
id: negative-api-and-secret-residency-gates
root_cause: Positive-only MARS code pins and memory-safety-only CBMC harnesses verify symbol existence and bounds while missing secret-escape public APIs, unredacted scalar Debug derives, mutable cached addition chains, silent wipe or bounds error discards, and C11 thread-stack secret copies outside the mlocked vault arena
opened: 2026-12-02
aliases: 
---
# negative-api-and-secret-residency-gates

Evidence: external round-2 static review and commit 4c109af (libs/crypto_ffi/secret_arena.mbt ScopedSecretBuffer::read_bytes and let _ = ffi_secret_wipe_free; libs/crypto_field/{params,secp256k1,p256}.mbt mutable AdditionChain and unredacted scalar Debug; libs/crypto_curve/fast_{secp256k1,p256}.mbt unchecked unsafe_set and discarded load_into; libs/crypto_ffi/csrc/mbcrypto.c thread-stack x/K/V/k_out and software SHA-256 w[64] moved into 768B mlocked sf_sign_workspace_t; bindings/ts/ecdsa_worker_verifier.mjs unguarded JSON.parse)

## A1 | date=2026-12-02 | audit=formalism-hardening-wave | lane=cell5-wiki-chronicler | model=selune-maintainer | state=proposed | recorded=2026-12-02T14:03:42.20762666Z | written_at=2026-12-02T14:03:42.20762666Z | commit=4c109af
- edit: Remove ScopedSecretBuffer::read_bytes, add wipe_byte_array FFI with fail-closed live preservation and WIPE_VERIFY_FAILED propagation, make AdditionChain immutable, redact scalar Debug/Show, bounds-check wNAF and fail-closed load_into, keep software SHA-256 sha_w[64] inside the 768B mlocked sf_sign_workspace_t (landed in 4c109af), wrap bindings/ts/ecdsa_worker_verifier.mjs JSON.parse in try/catch, and add permanent Warden gates WD-API-001, WD-ERR-001, and WD-ARENA-001
- why: Combining secret-arena API hardening with negative static Warden gates blocks GC Bytes secret escapes, unredacted scalar debug formatting, silent wipe or table-bounds discards, and stack-resident HMAC/SHA-256 schedules from regressing across future commits
- predict: negative_api_and_secret_residency_violations == 0
- observed: (pending)
- window: 24h
- owner: formalism-hardening-cells-1-3
- due: 2026-12-05T14:03:42.20762666Z
