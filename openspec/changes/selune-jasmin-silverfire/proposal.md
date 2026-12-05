# OpenSpec proposal for Silverfire native acceleration in Selûne v0.3.1

## Why

Native ECDSA spends time in field arithmetic, point multiplication and scalar inversion. The current performance profile also includes journal I/O in a signing measurement. Separate those costs before changing the hot paths. Compare like workloads with `libsecp256k1 v0.8.0` and OpenSSL `ecp_nistz256`.

## What changes

- Pin Jasmin `v2026.09.0`. Add native secp256k1 and P-256 acceleration behind internal, coarse-grained C entry points.
- Preserve the SF-01 nonce schedule, stored-public-key self-verification, durable custody and the verify-only worker boundary.
- Improve the portable field and curve paths, the browser signing worker and the multicore public verifier in the ten hillclimb rounds.
- Extend the release receipts and MARS bindings for the exact artifacts that the release links and executes.

| Target | Candidate path | Fallback or existing path |
| --- | --- | --- |
| Linux x86-64 | Jasmin 4×64 field and point kernels with ADX and BMI2 | Baseline vault and portable verification |
| Linux ARMv8-A | Stock Jasmin addition and table selection with C11 4×64 wide arithmetic | Baseline vault and portable verification |
| `wasm`, `wasm-gc`, `js` | Pure MoonBit arithmetic with the existing target-specific entry points | Dedicated linear-memory signer on `wasm` and the existing non-extractable P-256 browser path |

## Scope

The release preserves ECDSA on both curves and scopes BIP-340 Schnorr to secp256k1. Public formats, custody policy and supported targets retain their existing contracts.

## Non-goals

This change excludes an ARM compiler fork, new signing schemes and changes to the public custody API. It makes no performance claim before matched release measurements.

Measured performance and differential tests are L0. Bounded formal evidence is L1. Deductive checks can support L2 for their exact statements, assumptions and artifacts. The Jasmin candidate has an L2 ceiling until a kernel-checked functional proof binds the shipped implementation. Hardware DOIT/DIT and unlinked Coq constant-time preservation remain permanently open trust boundaries in this package.

## Impact

The change affects `libs/crypto_jasmin/`, native crypto routing, portable crypto, native custody, the browser signer and `silverfire_mt`. The release gate covers `CAG-01..36` and `WD-CAG-001..006`. An unqualified native variant cannot replace its existing baseline. The release reports the active backend and assurance scope by target.
