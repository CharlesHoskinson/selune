# OpenSpec Proposal: Selûne ECDSA (`secp256k1` + `P-256`) Pedagogical Dogfood & Reference Oracle Suite

## Why
Before cutting `Selûne v0.3.0`, we dogfood Selûne's cryptographic foundation (`crypto_core`, `crypto_codec`, `crypto_custody`, `protocol_vocab`, `proofs/crypto`, `libs/mars`, Quint, Lean 4, and Dreamscape) by modeling, proving, implementing, and testing real ECDSA end-to-end inside this repository following the 6-gate cryptographic workflow (`G0 Pin -> G1 Model -> G2 Split -> G3 Build -> G4 Evidence -> G5 Release & Interactive Demos`).

Dogfooding serves two purposes:
1. **Surface real core friction before `v0.3.0`:** e.g., missing HMAC-SHA-256 and strict DER codecs in `libs/crypto_codec`, aligning `--machine-int` `moon prove` VCs directly onto shipped shift-and-mask limb symbols (closing the `SCR-010` sibling-proof gap), and exercising `crypto_custody` + `protocol_vocab` + `ConstantTimeEvidenceReceipt` on a real asymmetric signature algorithm.
2. **Deliver production-grade ECDSA + pedagogical interactive demos:**
   - **Phase A (`secp256k1`):** directly unlocks Cardano Plutus CIP-49 (`verifyEcdsaSecp256k1Signature`) for Stage 3 (Cardano ledger dogfood), alongside BIP-66 strict DER, BIP-146 low-$S$, SEC 1 v2.0, and RFC 6979 deterministic signing.
   - **Phase B (`P-256` / `secp256r1`):** adds NIST P-256 (`a = -3` complete Renes–Costello–Batina formulas), FIPS 186-5 fail-closed custody profile, direct RFC 6979 Appendix A.2.5 signing verification, and a third independent C oracle (Nettle/Hogweed 4.0).

## Scope & Target Matrix
| Operation | `native` | `wasm` | `wasm-gc` | `js` | Notes |
| --- | --- | --- | --- | --- | --- |
| ECDSA Verification (`secp256k1`, `P-256`) | Supported | Supported | Supported | Supported | Pure deterministic algebra; byte-identical across all 4 targets (`SCR-008`); compiled JS/Wasm build powers `site/ecdsa-lab/`. |
| ECDSA Signing (`secp256k1`, `P-256`) | Supported (gated by CT receipt) | `unsupported` | `unsupported` | `unsupported` | Secret-bearing; requires native `crypto_custody` opaque key handle, one-use nonce reservation, mandatory `self_verify`, and a `TargetVerified` `crypto_core` CT receipt with leaky positive control. |

## Explicit Out-Of-Scope Ledger (G0)
- **OOS-01:** Public-key recovery (`ecrecover` / `v` recovery ID) — not required by SEC 1 v2.0, FIPS 186-5, or Cardano CIP-49.
- **OOS-02:** Threshold / MPC ECDSA (GG20/CGGMP/DKLs) — splitting `k*G` and `k^-1` across parties is a separate protocol; single-signer `sign_core` keeps both uses atomic.
- **OOS-03:** Constant-time signing claims on `wasm`, `wasm-gc`, or `js` — explicitly `unsupported` until target-specific CT evidence exists (`SCR-002`).
- **OOS-04:** Non-SHA-256 hash functions (SHA-384, SHA-512, Keccak-256) in the initial release.
- **OOS-05:** Variable-time signing or arbitrary-nonce signing APIs — raw caller-supplied nonces are forbidden outside explicit labeled pedagogical/attack demos (`site/ecdsa-lab/` nonce-reuse demonstration).

## Spec Precedence (When Standards Diverge)
1. **Field & Curve Mathematics:** SEC 1 v2.0 + SEC 2 v2.0 (`secp256k1` §2.4.1, `secp256r1` §2.4.2).
2. **Deterministic Nonce Generation:** RFC 6979 §3.2 (HMAC-SHA-256 DRBG) for both curves, with explicit typed `ZeroComponentPolicy`:
   - `Rfc6979Retry`: retry with next DRBG block on `r == 0` or `s == 0` with bounded monotonic `retry_idx` (default for `secp256k1` and RFC teaching profile).
   - `FipsFailClosed`: reject and abort the attempt on `r == 0` or `s == 0` per FIPS 186-5 §6.4.1 (default for `P-256` FIPS custody profile).
3. **Signature Encoding & Malleability:**
   - **Cardano CIP-49 (`Secp256k1Cip49`):** 64-byte raw `r || s` (IEEE P1363), 33-byte compressed pubkey, **strict low-$S$** ($1 \le s \le \lfloor n/2 \rfloor$), prehashed 32-byte message hash (CIP-49 semantics, explicitly typed as `Prehashed32`).
   - **Strict DER (`Secp256k1StrictDer`, `P256StrictDer`):** BIP-66 strict ASN.1 DER (minimal lengths, minimal positive integer sign padding, zero trailing bytes) + **strict low-$S$** on `Secp256k1StrictDer` (BIP-146); `P256StrictDer` / `P256FipsStrict` select low-$S$ or standard-compliant high-$S$ via explicit `MalleabilityPolicy` (`StrictLowS` vs `AllowHighS`).
   - **Signing output:** ALWAYS normalizes to low-$S$ ($s \le \lfloor n/2 \rfloor$) under `StrictLowS` profiles; RFC 6979 raw teaching profile preserves exact RFC 6979 Appendix A.2.5 `(r, s)` for direct KAT bit-equality!
4. **Oracle Divergence:** External C libraries (OpenSSL 3.6.5, `libgcrypt 1.12.4`, Nettle/Hogweed 4.0) are **reference oracles, not normative overrides**. Whenever an oracle is more lenient (e.g., accepting high-$S$ or non-strict BER/DER padding), the divergence is recorded explicitly in `examples/oracles/ecdsa/oracle-divergence.md` and Selûne's strict profile remains authoritative.

## Non-Upgradable Hardness & Idealization Assumptions (A1–A5)
Every assumption below is recorded as `NonUpgradableEvidence` in `obligations.mars` and can NEVER be upgraded by tests, Quint, `moon prove`, or Lean:
- **A1 (ECDLP):** Discrete logarithm hardness in the prime-order groups of `secp256k1` and `P-256`.
- **A2 (SHA-256 CR/RO):** Collision resistance and pseudorandomness of SHA-256.
- **A3 (HMAC-SHA-256 PRF):** Pseudorandom function security of HMAC-SHA-256 for RFC 6979 nonce indistinguishability.
- **A4 (Hardware Microarchitecture):** Absence of unmodeled speculative/power/EM side channels outside the measured branch/address/operand/dudect timing model on the exact attested native CPU.
- **A5 (Single-Fault Detection Scope):** Post-sign `self_verify` detects computational faults that alter the signature equation, not persistent key exfiltration or dual coordinated faults.
