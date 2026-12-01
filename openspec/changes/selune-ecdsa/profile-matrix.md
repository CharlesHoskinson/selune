# Selûne ECDSA Gate G0–G2 Profile × Operation × Policy Matrix

This matrix settles `CRYPTO-Q1`, `CRYPTO-Q5`, and `FM-Q5` before production coding. Every cell defines the exact outcome, stable `ProtocolErrorCode` / sub-code, and governing clause.

## 1. Profile Matrix

| Profile | Curve | Encoding | Low-S Policy | Hash Framing | `r=0`/`s=0` Policy | Verify High-S | Verify Malformed Input | Signing Target Support |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `Secp256k1Cip49` | `secp256k1` | P1363 64B `r\|\|s` + 33B compressed pubkey | `StrictLowS` | `Prehashed32` (opaque 32B digest; Cardano CIP-49) | N/A (verify-primary; sign requires `PrehashedSignCap`) | **Reject** -> `Cip49VerifyOutcome::InvalidSignature(HighSRejected)` (`false` in Plutus builtin) | **Error** -> `Cip49VerifyOutcome::MalformedInputError(code)` (Plutus builtin eval error for wrong lengths / invalid pubkey) | Verify: 4 targets (`native`/`wasm`/`wasm-gc`/`js`); Sign: `native` only (gated by `PrehashedSignCap`) |
| `Secp256k1BitcoinDer` | `secp256k1` | BIP-66 strict DER + SEC 1 pubkey | `StrictLowS` (BIP-146 relay policy, explicitly NOT Bitcoin consensus!) | `Sha256Message` / `Transcript` | `Rfc6979Retry` (ceiling `MAX_RFC6979_RETRIES = 16`) | **Reject** (`HighSRejected`) | **Reject** (`InvalidEncoding` / `NonMinimalLength` / `TrailingBytes`) | Verify: 4 targets; Sign: `native` only |
| `Secp256k1Der` | `secp256k1` | Strict DER (SEC 1 / Wycheproof) | `AllowHighS` | `Sha256Message` | `Rfc6979Retry` | **Accept** if equation holds | **Reject** (`InvalidEncoding` / `NonMinimalLength` / `TrailingBytes`) | Verify: 4 targets; Sign: `native` only |
| `Secp256k1P1363` | `secp256k1` | P1363 64B `r\|\|s` (Wycheproof) | `AllowHighS` | `Sha256Message` | `Rfc6979Retry` | **Accept** if equation holds | **Reject** (`InvalidEncoding`) | Verify: 4 targets; Sign: `native` only |
| `P256Der` | `secp256r1` | Strict DER (SEC 1 / Wycheproof / FIPS ACVP) | `AllowHighS` | `Sha256Message` | `Rfc6979Retry` (RFC teaching) | **Accept** if equation holds | **Reject** (`InvalidEncoding` / `NonMinimalLength` / `TrailingBytes`) | Verify: 4 targets; Sign: `native` only |
| `P256P1363` | `secp256r1` | P1363 64B `r\|\|s` (Wycheproof) | `AllowHighS` | `Sha256Message` | `Rfc6979Retry` | **Accept** if equation holds | **Reject** (`InvalidEncoding`) | Verify: 4 targets; Sign: `native` only |
| `P256FipsCustody` | `secp256r1` | Strict DER (FIPS 186-5) | `AllowHighS` on verify (ACVP compliant); `StrictLowS` optional on sign | `Transcript` (SHA-256) | `FipsFailClosed` (FIPS 186-5 §6.4.1 — abort without release; deterministic digest permanently unsignable under that key/epoch) | **Accept** on verify | **Reject** (`InvalidEncoding`) | Verify: 4 targets; Sign: `native` only |
| `Rfc6979RawTeaching` | `secp256k1` or `secp256r1` | Raw `(r, s)` | `AllowHighS` (preserves exact RFC 6979 A.2.5 outputs incl. high-S `"sample"`) | `Sha256Message` | `Rfc6979Retry` | **Accept** if equation holds | **Reject** (`InvalidEncoding`) | Verify: 4 targets; Sign: `native` only |

## 2. Digest >= n & Prehashed Warning (`CRYPTO-Q1`, `CRYPTO-Q3`, `ALG-F3`)
- Under SHA-256 (256-bit digest) with 256-bit orders (`secp256k1`, `P-256`), RFC 6979 `bits2int(h1)` is the identity `U256::from_be_bytes(h1)` and `bits2octets(h1)` is a single conditional subtraction `if z >= n { z - n } else { z }` (exact because $2^{256} < 2n$ for both curves).
- Consequently, digests `h` and `h + n` map to the same scalar `z mod n`. Under `Transcript` signing this is harmless (finding two messages hashing to `h` and `h + n` breaks SHA-256, Assumption A2). Under `Prehashed32` verification (`Secp256k1Cip49`), an attacker who controls the raw 32-byte digest can forge `(z, r, s)` for ANY public key without the private key by picking random $a, b$, setting $R = [a]G + [b]Q$, $r = x_R \bmod n$, $s = r b^{-1} \bmod n$, $z = a s \bmod n$! Plutus scripts MUST pass `sha2_256(tx_payload)`, never an unhashed attacker-chosen 32-byte value. This existential forgery is demonstrated live in `site/ecdsa-lab/`.

## 3. Wycheproof v1 Adjudication Rule (`CRYPTO-Q5`)
At pinned commit `c0cfeee0654850a5f407628a00381e6e685227cd`, all 5 files (`1,938` total tests) contain strictly `valid` and `invalid` verdicts (`0` `acceptable`). Pure-MoonBit adjudication:
- `ecdsa_secp256k1_sha256_test.json` (476 tests) -> `Secp256k1Der`: expect `result == "valid"` (strict DER, high-S permitted).
- `ecdsa_secp256k1_sha256_bitcoin_test.json` (464 tests) -> `Secp256k1BitcoinDer`: expect `result == "valid"` (strict BIP-66 DER + BIP-146 low-S).
- `ecdsa_secp256k1_sha256_p1363_test.json` (252 tests) -> `Secp256k1P1363` expects `result == "valid"`; `Secp256k1Cip49` expects `result == "valid" && s <= floor(n/2)` (deterministically flipping high-S valid P1363 vectors to `InvalidSignature(HighSRejected)`!).
- `ecdsa_secp256r1_sha256_test.json` (484 tests) -> `P256Der`: expect `result == "valid"`.
- `ecdsa_secp256r1_sha256_p1363_test.json` (262 tests) -> `P256P1363`: expect `result == "valid"`.

## 4. Oracle Divergence Policy
- OpenSSL 3.6.5 accepts 10/10 high-S `secp256k1` signatures and 6/6 high-S `P-256` signatures; Nettle/Hogweed 4.0 accepts 6/6 high-S `P-256` signatures (measured in `examples/oracles/ecdsa/frozen-corpus.json`, SHA-256 `fa95f0a8...`).
- Selûne `Secp256k1Cip49` and `Secp256k1BitcoinDer` reject all of those high-S signatures by design (`StrictLowS`).
- Hybrid SEC 1 point prefixes (`0x06`, `0x07`) accepted by some lenient C libraries are unconditionally rejected by Selûne (`ECDSA-006`).
