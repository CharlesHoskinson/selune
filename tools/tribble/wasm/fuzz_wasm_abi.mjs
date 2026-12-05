#!/usr/bin/env node
// Tribble — Selune Multi-Layer Continuous Fuzzing Stack
// Target 5 (`wasm_signer_abi`): Zero-npm-dependency Node 22+ ESM fuzzer loading
// the UNMODIFIED pinned `libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm`
// via `bindings/wasm-signer/src/wasm_loader.mjs` (`instantiateVerifiedWasmBytes`,
// preserving `EXACT_PRODUCTION_EXPORTS`).
//
// Fuzzes:
//  1. Stateful call sequences over all 13 `ws_*` exports + boundary/negative i32 args.
//  2. End-to-end cryptographic signing across P-256, secp256k1 ECDSA (P1363, strict
//     DER, CIP-49 digest), and BIP-340 Schnorr cross-verified with `verify_oracle.mjs`.
//  3. JS `envelope.mjs` and `framing.mjs` validators against fuzzed/malformed inputs.
//
// Oracles:
//  - Zero WebAssembly traps (`WebAssembly.RuntimeError`).
//  - Every `ws_*` return code is strictly in `{0, -10..-19}` (known ABI codes).
//  - Linear memory identity, size (4,194,304 B), ABI version (1), secret range
//    [4096..12288) never drift.
//  - Entropy region [ENTROPY_PTR..+256) is all-zero after ws_sign_once /
//    ws_derive_pubkey / ws_keygen_secp256k1.
//  - Declared secret arena [WS_SECRET_BASE..+WS_SECRET_LEN) is ALL-ZERO after
//    ws_clear() (even with planted non-zero sentinels).
//  - Valid signatures pass `verify_oracle.mjs` independent cryptographic verification.
//  - `--neg-control` skips `ws_clear()` before the post-clear wipe assertion, which
//    MUST fail closed deterministically.

import fs from "node:fs";
import path from "node:path";
import nodeCrypto from "node:crypto";
import { fileURLToPath } from "node:url";

import {
  EXACT_PRODUCTION_EXPORTS,
  PRODUCTION_ARTIFACT_KIND,
  instantiateVerifiedWasmBytes,
} from "../../../bindings/wasm-signer/src/wasm_loader.mjs";
import {
  ABI_CONSTANTS,
  KeyAlgorithm,
  ProfileId,
  SigningProfile,
  WasmAbiErrorCode,
  orReduceRange,
} from "../../../bindings/wasm-signer/src/types.mjs";
import {
  buildEnvelopeCanonicalAad,
  validateEnvelopeStructure,
  validatePbkdf2Params,
} from "../../../bindings/wasm-signer/src/envelope.mjs";
import {
  buildCanonicalTranscript,
  validateAndBindSigningRequest,
  validateId128,
  validateOrigin,
} from "../../../bindings/wasm-signer/src/framing.mjs";
import {
  deriveBip340PubkeyXOnly,
  deriveSecp256k1PubkeyCompressed,
  verifyBip340Schnorr,
  verifyP256LowSP1363,
  verifyP256StrictLowSDer,
  verifySecp256k1LowSP1363,
  verifySecp256k1StrictLowSDer,
} from "../../../bindings/wasm-signer/test/verify_oracle.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../..");
const WASM_PATH = path.join(REPO_ROOT, "libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm");
const MANIFEST_PATH = path.join(REPO_ROOT, "libs/crypto_wasm_signer/dist/artifact_manifest.json");

const VALID_ABI_CODES = new Set(Object.values(WasmAbiErrorCode));
const BOUNDARY_I32 = [
  -2147483648, -65536, -1, 0, 1, 2, 3, 4, 5, 6, 7, 31, 32, 33, 63, 64, 65,
  128, 255, 256, 257, 4096, 8192, 1048576, 1048577, 4194304, 2147483647,
];

class Rng {
  constructor(seed) {
    let s = BigInt(seed) & 0xffffffffffffffffn;
    if (s === 0n) s = 0x9e3779b97f4a7c15n;
    this.state = s;
  }
  nextU64() {
    let x = this.state;
    x ^= x >> 12n;
    x ^= (x << 25n) & 0xffffffffffffffffn;
    x ^= x >> 27n;
    this.state = x;
    return (x * 0x2545f4914f6cdd1dn) & 0xffffffffffffffffn;
  }
  nextInt(bound) {
    if (bound <= 1) return 0;
    return Number(this.nextU64() % BigInt(bound));
  }
  nextByte() {
    return Number(this.nextU64() & 0xffn);
  }
  fillBytes(buf) {
    for (let i = 0; i < buf.length; i += 1) {
      buf[i] = this.nextByte();
    }
    return buf;
  }
}

class ByteReader {
  constructor(bytes) {
    this.bytes = bytes;
    this.pos = 0;
  }
  rem() {
    return this.bytes.length - this.pos;
  }
  u8() {
    if (this.pos >= this.bytes.length) return 0;
    return this.bytes[this.pos++];
  }
  i32() {
    if (this.rem() < 4) {
      return BOUNDARY_I32[this.u8() % BOUNDARY_I32.length];
    }
    const b0 = this.bytes[this.pos++];
    const b1 = this.bytes[this.pos++];
    const b2 = this.bytes[this.pos++];
    const b3 = this.bytes[this.pos++];
    return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) | 0;
  }
  take(n) {
    const out = new Uint8Array(n);
    for (let i = 0; i < n; i += 1) {
      out[i] = this.pos < this.bytes.length ? this.bytes[this.pos++] : ((i * 37 + 13) & 0xff);
    }
    return out;
  }
}

function assertValidAbiCode(rc, label) {
  if (!Number.isInteger(rc) || !VALID_ABI_CODES.has(rc)) {
    throw new Error(`INVALID_ABI_RETURN_CODE: ${label} returned ${String(rc)}`);
  }
}

function assertEntropyZeroed(wasm, label) {
  const view = wasm.assertMemoryStable();
  const orVal = orReduceRange(view, ABI_CONSTANTS.ENTROPY_PTR, ABI_CONSTANTS.ENTROPY_LEN);
  if (orVal !== 0) {
    throw new Error(`ENTROPY_WIPE_VIOLATION after ${label}: orReduce=0x${orVal.toString(16)}`);
  }
}

function assertSecretArenaZeroed(wasm, label) {
  const view = wasm.assertMemoryStable();
  const orVal = orReduceRange(view, wasm.secretBase, wasm.secretLen);
  if (orVal !== 0) {
    throw new Error(`SECRET_ARENA_WIPE_VIOLATION after ${label}: orReduce=0x${orVal.toString(16)}`);
  }
}

function assertHeaderInvariants(wasm) {
  const exp = wasm.exports;
  if (exp.ws_abi_version() !== ABI_CONSTANTS.ABI_VERSION) {
    throw new Error(`ws_abi_version drifted: ${exp.ws_abi_version()}`);
  }
  if (exp.ws_expected_memory_bytes() !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new Error(`ws_expected_memory_bytes drifted: ${exp.ws_expected_memory_bytes()}`);
  }
  if (exp.ws_secret_base() !== ABI_CONSTANTS.SECRET_ARENA_PTR) {
    throw new Error(`ws_secret_base drifted: ${exp.ws_secret_base()}`);
  }
  if (exp.ws_secret_len() !== ABI_CONSTANTS.SECRET_ARENA_LEN) {
    throw new Error(`ws_secret_len drifted: ${exp.ws_secret_len()}`);
  }
  const st = exp.ws_state();
  if (st < 0 || st > 4) {
    throw new Error(`ws_state out of range: ${st}`);
  }
  wasm.assertMemoryStable();
}

function fillNonZero(buf, seedByte) {
  for (let i = 0; i < buf.length; i += 1) {
    buf[i] = ((seedByte + i * 29 + 7) & 0xff) | 0x01;
  }
}

function plantSecretSentinels(wasm, seedByte) {
  const view = wasm.assertMemoryStable();
  for (let i = 0; i < ABI_CONSTANTS.SENTINEL_LEN; i += 1) {
    view[ABI_CONSTANTS.SENTINEL_PTR + i] = ((seedByte + i * 17 + 3) & 0xff) | 0x01;
  }
}

// Fuzz JS envelope.mjs and framing.mjs validators against malformed structures
async function fuzzJsDecoders(cur, stats) {
  stats.js_checks += 1;
  const mode = cur.u8() % 6;
  const rawBytes = cur.take(48);
  const rawHex = Buffer.from(rawBytes.subarray(0, 32)).toString("hex");
  const rawStr = Buffer.from(rawBytes).toString("latin1");

  if (mode === 0) {
    // Fuzz validateEnvelopeStructure with mutated fields
    const mutated = {
      schemaVersion: cur.u8() & 3,
      vaultId: cur.u8() & 1 ? "vault-fuzz" : rawStr.slice(0, 12),
      keyId: cur.u8() & 1 ? "key-fuzz" : "",
      epoch: cur.i32(),
      algorithm: cur.u8() & 1 ? KeyAlgorithm.Secp256k1Ecdsa : "InvalidAlg",
      wrappingMethod: cur.u8() & 1 ? "Pbkdf2Sha256V1" : "BadWrap",
      publicKeyHex: cur.u8() & 1 ? "02" + rawHex : rawStr.slice(0, 10),
      saltHex: rawHex.slice(0, (cur.u8() % 33) * 2),
      ivHex: rawHex.slice(0, (cur.u8() % 17) * 2),
      ciphertextHex: rawHex,
      kdfParams: { iterations: cur.i32(), hash: cur.u8() & 1 ? "SHA-256" : "MD5" },
    };
    try {
      validateEnvelopeStructure(mutated);
      buildEnvelopeCanonicalAad(mutated);
    } catch {
      // Expected fail-closed rejection on malformed envelope
    }
  } else if (mode === 1) {
    try {
      validatePbkdf2Params({
        iterations: cur.i32(),
        hash: cur.u8() & 1 ? "SHA-256" : "SHA-1",
        keyLengthBits: cur.i32(),
      });
    } catch {
      // Expected fail-closed rejection
    }
  } else if (mode === 2) {
    try {
      validateOrigin(cur.u8() & 1 ? `https://example.org/${rawStr.slice(0, 6)}` : rawStr.slice(0, 24));
    } catch {
      // Expected fail-closed rejection
    }
  } else if (mode === 3) {
    try {
      validateId128(cur.u8() & 1 ? rawHex.slice(0, 32) : rawStr.slice(0, 20), "fuzz_id");
    } catch {
      // Expected fail-closed rejection
    }
  } else if (mode === 4) {
    try {
      buildCanonicalTranscript({
        algorithm: cur.u8() & 1 ? KeyAlgorithm.Secp256k1Ecdsa : "BadAlg",
        profile: cur.u8() & 1 ? SigningProfile.Secp256k1TranscriptP1363 : "BadProfile",
        relyingOrigin: cur.u8() & 1 ? "https://selune.example" : rawStr.slice(0, 16),
        purpose: cur.u8() & 1 ? "tx-sign" : "",
        payload: cur.take(cur.u8() % 64),
      });
    } catch {
      // Expected fail-closed rejection
    }
  } else {
    try {
      await validateAndBindSigningRequest({
        protocolVersion: cur.u8() & 3,
        requestId: rawHex.slice(0, 32),
        approvalId: rawHex.slice(32, 64),
        relyingOrigin: cur.u8() & 1 ? "https://selune.example" : "http://insecure.local",
        algorithm: KeyAlgorithm.Secp256k1Ecdsa,
        profile: SigningProfile.Secp256k1TranscriptP1363,
        purpose: "fuzz",
        payload: cur.take(16),
      });
    } catch {
      // Expected fail-closed rejection
    }
  }
}

// Execute a single fuzzed stateful WASM sequence (plus optional end-to-end oracle signing)
async function runOneCase({ wasmBytes, expectedSha256, inputBytes, negControl, stats }) {
  stats.total_execs += 1;
  const cur = new ByteReader(inputBytes);
  const modeByte = cur.u8();

  await fuzzJsDecoders(cur, stats);

  const wasm = await instantiateVerifiedWasmBytes({
    wasmBytes,
    expectedSha256,
    artifactKind: PRODUCTION_ARTIFACT_KIND,
    allowedExports: EXACT_PRODUCTION_EXPORTS,
  });
  const exp = wasm.exports;
  assertHeaderInvariants(wasm);

  // Mode A (modeByte % 3 === 0): End-to-end cryptographic signing + verify_oracle cross-check
  if (modeByte % 3 === 0) {
    const profileChoice = (cur.u8() % 6) + 1; // 1..6
    const view = wasm.assertMemoryStable();
    plantSecretSentinels(wasm, modeByte);

    if (profileChoice === ProfileId[SigningProfile.P256TranscriptP1363] ||
        profileChoice === ProfileId[SigningProfile.P256TranscriptStrictDer]) {
      // Generate ephemeral P-256 keypair in WebCrypto, sign transcript, hand raw P1363 to WASM
      const kp = await globalThis.crypto.subtle.generateKey(
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["sign", "verify"]
      );
      const rawPub = new Uint8Array(await globalThis.crypto.subtle.exportKey("raw", kp.publicKey));
      const msgLen = 1 + (cur.u8() % 96);
      const msg = cur.take(msgLen);
      const rawSig = new Uint8Array(
        await globalThis.crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, kp.privateKey, msg)
      );

      view.set(rawPub, ABI_CONSTANTS.PUBKEY_IN_PTR);
      view.set(rawSig, ABI_CONSTANTS.RAW_SIG_IN_PTR);
      view.set(msg, ABI_CONSTANTS.TRANSCRIPT_PTR);

      const bRc = exp.ws_begin(profileChoice, rawPub.length, msg.length, 0, 0);
      assertValidAbiCode(bRc, "ws_begin(p256)");
      if (bRc !== 0) throw new Error(`Expected ws_begin(p256) == 0, got ${bRc}`);

      const sRc = exp.ws_sign_once();
      assertValidAbiCode(sRc, "ws_sign_once(p256)");
      assertEntropyZeroed(wasm, "ws_sign_once(p256)");
      if (sRc !== 0) throw new Error(`Expected ws_sign_once(p256) == 0, got ${sRc}`);

      const sigLen = exp.ws_last_sig_len();
      const sigBytes = new Uint8Array(
        wasm.assertMemoryStable().subarray(ABI_CONSTANTS.SIG_OUT_PTR, ABI_CONSTANTS.SIG_OUT_PTR + sigLen)
      );

      const oracle = profileChoice === 1
        ? verifyP256LowSP1363(rawPub, msg, sigBytes)
        : verifyP256StrictLowSDer(rawPub, msg, sigBytes);
      if (!oracle.ok) {
        throw new Error(`VERIFY_ORACLE_FAILED(p256 profile=${profileChoice}): ${JSON.stringify(oracle)}`);
      }
      stats.oracle_verified += 1;

      // Single-attempt lockout check: second ws_sign_once MUST fail closed
      const sRc2 = exp.ws_sign_once();
      assertValidAbiCode(sRc2, "ws_sign_once(reentry)");
      if (sRc2 === 0) throw new Error("SINGLE_ATTEMPT_VIOLATION: second ws_sign_once succeeded");
    } else {
      // Profiles 3..6: secp256k1 (ECDSA P1363, ECDSA Strict DER, CIP-49 digest, BIP-340 Schnorr)
      const useKeygen = (modeByte & 8) !== 0;
      let pubKeyBytes;
      if (useKeygen) {
        const kgEnt = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
        fillNonZero(kgEnt, cur.u8() ^ 0x55);
        view.set(kgEnt, ABI_CONSTANTS.ENTROPY_PTR);
        const kgRc = exp.ws_keygen_secp256k1(profileChoice);
        assertValidAbiCode(kgRc, "ws_keygen_secp256k1");
        assertEntropyZeroed(wasm, "ws_keygen_secp256k1");
        if (kgRc !== 0) throw new Error(`Expected ws_keygen_secp256k1 == 0, got ${kgRc}`);
        const plen = exp.ws_last_pubkey_len();
        pubKeyBytes = new Uint8Array(
          wasm.assertMemoryStable().subarray(ABI_CONSTANTS.PUBKEY_OUT_PTR, ABI_CONSTANTS.PUBKEY_OUT_PTR + plen)
        );
      } else {
        // Load valid non-zero scalar < secp256k1_n (clear top byte to guarantee 1 <= d < n)
        const d = cur.take(32);
        d[0] &= 0x7f;
        d[31] |= 0x01;
        const ent = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
        fillNonZero(ent, cur.u8() ^ 0x33);
        view.set(d, ABI_CONSTANTS.SECRET_KEY_PTR);
        view.set(ent, ABI_CONSTANTS.ENTROPY_PTR);
        const dpRc = exp.ws_derive_pubkey(profileChoice);
        assertValidAbiCode(dpRc, "ws_derive_pubkey");
        assertEntropyZeroed(wasm, "ws_derive_pubkey");
        if (dpRc !== 0) throw new Error(`Expected ws_derive_pubkey == 0, got ${dpRc}`);
        const plen = exp.ws_last_pubkey_len();
        pubKeyBytes = new Uint8Array(
          wasm.assertMemoryStable().subarray(ABI_CONSTANTS.PUBKEY_OUT_PTR, ABI_CONSTANTS.PUBKEY_OUT_PTR + plen)
        );
        // Cross-check derived public key against verify_oracle.mjs
        const refPub = profileChoice === 6
          ? deriveBip340PubkeyXOnly(d)
          : deriveSecp256k1PubkeyCompressed(d);
        if (Buffer.compare(Buffer.from(pubKeyBytes), Buffer.from(refPub)) !== 0) {
          throw new Error(`PUBKEY_DERIVE_MISMATCH(profile=${profileChoice})`);
        }
      }

      const signEnt = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
      fillNonZero(signEnt, cur.u8() ^ 0xaa);
      view.set(signEnt, ABI_CONSTANTS.ENTROPY_PTR);
      view.set(pubKeyBytes, ABI_CONSTANTS.PUBKEY_IN_PTR);

      let inputBytes;
      let flags = 0;
      if (profileChoice === 5) {
        // CIP-49 digest-only profile: alternate between verifying missing capability
        // fails closed and performing authorized prehash signing + ws_verify_candidate.
        inputBytes = cur.take(32);
        view.set(inputBytes, ABI_CONSTANTS.DIGEST_IN_PTR);
        if ((modeByte & 16) === 0) {
          const unauthRc = exp.ws_begin(profileChoice, pubKeyBytes.length, 32, ABI_CONSTANTS.ENTROPY_LEN, 0);
          assertValidAbiCode(unauthRc, "ws_begin(unauth_prehash)");
          if (unauthRc !== WasmAbiErrorCode.ERR_UNAUTHORIZED_PREHASH) {
            throw new Error(`Expected ERR_UNAUTHORIZED_PREHASH (-15), got ${unauthRc}`);
          }
          if (!negControl) {
            const cRc = exp.ws_clear();
            assertValidAbiCode(cRc, "ws_clear(post_unauth)");
          }
          assertSecretArenaZeroed(wasm, negControl ? "neg_control_skipped_ws_clear" : "ws_clear(post_unauth)");
          return;
        }
        flags = ABI_CONSTANTS.ATTEMPT_FLAG_PREHASH_CAP;
      } else if (profileChoice === 6) {
        inputBytes = cur.take(32);
        view.set(inputBytes, ABI_CONSTANTS.DIGEST_IN_PTR);
      } else {
        inputBytes = cur.take(1 + (cur.u8() % 96));
        view.set(inputBytes, ABI_CONSTANTS.TRANSCRIPT_PTR);
      }

      const bRc = exp.ws_begin(
        profileChoice,
        pubKeyBytes.length,
        inputBytes.length,
        ABI_CONSTANTS.ENTROPY_LEN,
        flags
      );
      assertValidAbiCode(bRc, "ws_begin(secp)");
      if (bRc !== 0) throw new Error(`Expected ws_begin(secp=${profileChoice}) == 0, got ${bRc}`);

      const sRc = exp.ws_sign_once();
      assertValidAbiCode(sRc, "ws_sign_once(secp)");
      assertEntropyZeroed(wasm, "ws_sign_once(secp)");
      if (sRc !== 0) throw new Error(`Expected ws_sign_once(secp=${profileChoice}) == 0, got ${sRc}`);

      const sigLen = exp.ws_last_sig_len();
      const sigBytes = new Uint8Array(
        wasm.assertMemoryStable().subarray(ABI_CONSTANTS.SIG_OUT_PTR, ABI_CONSTANTS.SIG_OUT_PTR + sigLen)
      );

      let oracle;
      if (profileChoice === 3) {
        oracle = verifySecp256k1LowSP1363(pubKeyBytes, inputBytes, sigBytes);
      } else if (profileChoice === 4) {
        oracle = verifySecp256k1StrictLowSDer(pubKeyBytes, inputBytes, sigBytes);
      } else if (profileChoice === 5) {
        // CIP-49 signs a raw 32-byte digest directly; verify with ws_verify_candidate too
        const vRc = exp.ws_verify_candidate(profileChoice, pubKeyBytes.length, 32, sigLen);
        assertValidAbiCode(vRc, "ws_verify_candidate(cip49)");
        oracle = { ok: vRc === 0, reason: `ws_verify_candidate=${vRc}` };
      } else {
        oracle = verifyBip340Schnorr(pubKeyBytes, inputBytes, sigBytes);
      }
      if (!oracle.ok) {
        throw new Error(`VERIFY_ORACLE_FAILED(profile=${profileChoice}): ${JSON.stringify(oracle)}`);
      }
      stats.oracle_verified += 1;
    }

    // Mandatory post-attempt wipe check (in --neg-control, intentionally skip ws_clear!)
    if (!negControl) {
      const cRc = exp.ws_clear();
      assertValidAbiCode(cRc, "ws_clear");
    }
    assertSecretArenaZeroed(wasm, negControl ? "neg_control_skipped_ws_clear" : "ws_clear");
    assertHeaderInvariants(wasm);
    return;
  }

  // Mode B: Stateful adversarial fuzzing over all 13 ws_* exports + boundary/negative i32 args
  const steps = 4 + (cur.u8() % 16);
  const view = wasm.assertMemoryStable();
  plantSecretSentinels(wasm, modeByte);

  for (let s = 0; s < steps; s += 1) {
    const op = cur.u8() % 10;
    const pickI32 = () => (cur.u8() & 1 ? BOUNDARY_I32[cur.u8() % BOUNDARY_I32.length] : cur.i32());

    try {
      switch (op) {
        case 0: {
          // Mutate input regions safely inside linear memory
          const d = cur.take(32);
          view.set(d, ABI_CONSTANTS.SECRET_KEY_PTR);
          const ent = cur.take(64);
          view.set(ent, ABI_CONSTANTS.ENTROPY_PTR);
          const pk = cur.take(65);
          view.set(pk, ABI_CONSTANTS.PUBKEY_IN_PTR);
          const dig = cur.take(32);
          view.set(dig, ABI_CONSTANTS.DIGEST_IN_PTR);
          const rs = cur.take(64);
          view.set(rs, ABI_CONSTANTS.RAW_SIG_IN_PTR);
          const tr = cur.take(64);
          view.set(tr, ABI_CONSTANTS.TRANSCRIPT_PTR);
          break;
        }
        case 1: {
          const rc = exp.ws_begin(pickI32(), pickI32(), pickI32(), pickI32(), pickI32());
          assertValidAbiCode(rc, "ws_begin(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 2: {
          const rc = exp.ws_sign_once();
          assertValidAbiCode(rc, "ws_sign_once(fuzz)");
          assertEntropyZeroed(wasm, "ws_sign_once(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 3: {
          const rc = exp.ws_verify_candidate(pickI32(), pickI32(), pickI32(), pickI32());
          assertValidAbiCode(rc, "ws_verify_candidate(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 4: {
          const rc = exp.ws_derive_pubkey(pickI32());
          assertValidAbiCode(rc, "ws_derive_pubkey(fuzz)");
          assertEntropyZeroed(wasm, "ws_derive_pubkey(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 5: {
          const rc = exp.ws_keygen_secp256k1(pickI32());
          assertValidAbiCode(rc, "ws_keygen_secp256k1(fuzz)");
          assertEntropyZeroed(wasm, "ws_keygen_secp256k1(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 6: {
          plantSecretSentinels(wasm, s + 1);
          if (!negControl) {
            const rc = exp.ws_clear();
            assertValidAbiCode(rc, "ws_clear(fuzz)");
          }
          assertSecretArenaZeroed(wasm, negControl ? "neg_control_skipped_ws_clear" : "ws_clear(fuzz)");
          stats.abi_calls += 1;
          break;
        }
        case 7: {
          const sl = exp.ws_last_sig_len();
          const pl = exp.ws_last_pubkey_len();
          if (sl < 0 || sl > ABI_CONSTANTS.SIG_OUT_MAX_LEN) {
            throw new Error(`ws_last_sig_len out of bounds: ${sl}`);
          }
          if (pl < 0 || pl > ABI_CONSTANTS.PUBKEY_OUT_MAX_LEN) {
            throw new Error(`ws_last_pubkey_len out of bounds: ${pl}`);
          }
          stats.abi_calls += 2;
          break;
        }
        default: {
          assertHeaderInvariants(wasm);
          stats.abi_calls += 5;
          break;
        }
      }
    } catch (err) {
      if (err instanceof WebAssembly.RuntimeError) {
        throw new Error(`WASM_TRAP_DETECTED at step=${s} op=${op}: ${err.message}`);
      }
      throw err;
    }
  }

  // Final cleanup wipe assertion
  plantSecretSentinels(wasm, 0x7f);
  if (!negControl) {
    const finalRc = exp.ws_clear();
    assertValidAbiCode(finalRc, "ws_clear(final)");
  }
  assertSecretArenaZeroed(wasm, negControl ? "neg_control_skipped_ws_clear" : "ws_clear(final)");
  assertHeaderInvariants(wasm);
}

function mutateBytes(base, rng) {
  const arr = Array.from(base);
  if (arr.length === 0) arr.push(rng.nextByte());
  const rounds = 1 + rng.nextInt(4);
  for (let r = 0; r < rounds; r += 1) {
    const k = rng.nextInt(5);
    if (k === 0) {
      const idx = rng.nextInt(arr.length);
      arr[idx] ^= 1 << rng.nextInt(8);
    } else if (k === 1) {
      const idx = rng.nextInt(arr.length);
      arr[idx] = rng.nextByte();
    } else if (k === 2 && arr.length < 512) {
      arr.push(rng.nextByte());
    } else if (k === 3 && arr.length > 4) {
      arr.pop();
    } else {
      const idx = rng.nextInt(arr.length);
      arr[idx] = (arr[idx] + rng.nextInt(9) - 4) & 0xff;
    }
  }
  return Uint8Array.from(arr);
}

function parseArgs(argv) {
  const opts = {
    seed: 1,
    runs: 30,
    seconds: 0,
    corpusDirs: [],
    repro: "",
    minimize: "",
    out: "",
    artifactDir: "",
    negControl: false,
    json: false,
  };
  for (let i = 2; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--seed" && i + 1 < argv.length) opts.seed = Number(argv[++i]);
    else if (a === "--runs" && i + 1 < argv.length) opts.runs = Number(argv[++i]);
    else if (a === "--seconds" && i + 1 < argv.length) opts.seconds = Number(argv[++i]);
    else if (a === "--corpus-dir" && i + 1 < argv.length) opts.corpusDirs.push(argv[++i]);
    else if (a === "--repro" && i + 1 < argv.length) opts.repro = argv[++i];
    else if (a === "--minimize" && i + 1 < argv.length) opts.minimize = argv[++i];
    else if (a === "--out" && i + 1 < argv.length) opts.out = argv[++i];
    else if (a === "--artifact-dir" && i + 1 < argv.length) opts.artifactDir = argv[++i];
    else if (a === "--neg-control") opts.negControl = true;
    else if (a === "--json") opts.json = true;
    else {
      console.error(`Unknown argument: ${a}`);
      process.exit(2);
    }
  }
  return opts;
}

function saveCrash(artifactDir, bytes, seed, iter) {
  if (!artifactDir) return "";
  fs.mkdirSync(artifactDir, { recursive: true });
  const hash = nodeCrypto.createHash("sha256").update(bytes).digest("hex").slice(0, 12);
  const p = path.join(artifactDir, `crash-wasm-${seed}-${iter}-${hash}.bin`);
  fs.writeFileSync(p, bytes);
  return p;
}

async function main() {
  const opts = parseArgs(process.argv);
  const wasmBytes = new Uint8Array(fs.readFileSync(WASM_PATH));
  const manifest = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
  const expectedSha256 = manifest.artifacts.wasm.sha256;

  const stats = {
    total_execs: 0,
    corpus_replayed: 0,
    oracle_verified: 0,
    abi_calls: 0,
    js_checks: 0,
  };

  // Repro mode
  if (opts.repro) {
    const inputBytes = new Uint8Array(fs.readFileSync(opts.repro));
    try {
      await runOneCase({ wasmBytes, expectedSha256, inputBytes, negControl: opts.negControl, stats });
      console.log(`REPRO OK: ${opts.repro} (${inputBytes.length} bytes)`);
      process.exit(0);
    } catch (err) {
      console.error(`REPRO FAIL: ${opts.repro}: ${err.message}`);
      process.exit(1);
    }
  }

  // Minimize mode
  if (opts.minimize) {
    let best = new Uint8Array(fs.readFileSync(opts.minimize));
    let failed = false;
    try {
      await runOneCase({ wasmBytes, expectedSha256, inputBytes: best, negControl: opts.negControl, stats });
    } catch {
      failed = true;
    }
    if (!failed) {
      console.error("ERROR: input does not fail; nothing to minimize");
      process.exit(2);
    }
    let improved = true;
    while (improved && best.length > 2) {
      improved = false;
      for (let i = best.length - 1; i >= 1; i -= 1) {
        const cand = new Uint8Array(best.length - 1);
        cand.set(best.subarray(0, i), 0);
        cand.set(best.subarray(i + 1), i);
        let candFailed = false;
        try {
          await runOneCase({ wasmBytes, expectedSha256, inputBytes: cand, negControl: opts.negControl, stats });
        } catch {
          candFailed = true;
        }
        if (candFailed) {
          best = cand;
          improved = true;
          break;
        }
      }
    }
    if (opts.out) fs.writeFileSync(opts.out, best);
    console.log(`MINIMIZED: ${fs.statSync(opts.minimize).size} -> ${best.length} bytes (out=${opts.out})`);
    process.exit(0);
  }

  const t0 = Date.now();
  const corpus = [];
  for (const dir of opts.corpusDirs) {
    if (!fs.existsSync(dir)) continue;
    const entries = fs.readdirSync(dir).filter((f) => !f.startsWith(".")).sort();
    for (const f of entries) {
      const full = path.join(dir, f);
      if (!fs.statSync(full).isFile()) continue;
      const bytes = new Uint8Array(fs.readFileSync(full));
      corpus.push(bytes);
      stats.corpus_replayed += 1;
      try {
        await runOneCase({ wasmBytes, expectedSha256, inputBytes: bytes, negControl: opts.negControl, stats });
      } catch (err) {
        const saved = saveCrash(opts.artifactDir, bytes, opts.seed, 0);
        console.error(`CRASH_ON_CORPUS file=${full} saved=${saved} reason=${err.message}`);
        process.exit(1);
      }
    }
  }

  const rng = new Rng(opts.seed);
  const deadline = opts.seconds > 0 ? t0 + opts.seconds * 1000 : 0;
  let iter = 0;

  while (true) {
    if (opts.seconds > 0) {
      if (Date.now() >= deadline) break;
    } else if (iter >= opts.runs) {
      break;
    }

    let cand;
    if (corpus.length > 0 && rng.nextInt(2) === 0) {
      cand = mutateBytes(corpus[rng.nextInt(corpus.length)], rng);
    } else {
      cand = rng.fillBytes(new Uint8Array(16 + rng.nextInt(128)));
      // Ensure every 3rd iteration deterministically hits end-to-end oracle signing
      if (iter % 3 === 0) cand[0] = (cand[0] - (cand[0] % 3));
    }

    try {
      await runOneCase({ wasmBytes, expectedSha256, inputBytes: cand, negControl: opts.negControl, stats });
    } catch (err) {
      const saved = saveCrash(opts.artifactDir, cand, opts.seed, iter);
      console.error(`CRASH iter=${iter} seed=${opts.seed} saved=${saved} reason=${err.message}`);
      process.exit(1);
    }
    iter += 1;
  }

  const elapsedMs = Date.now() - t0;
  const summary = {
    target: "wasm_signer_abi",
    status: "pass",
    wasm_sha256: expectedSha256,
    seed: opts.seed,
    runs: iter,
    total_execs: stats.total_execs,
    corpus_replayed: stats.corpus_replayed,
    oracle_verified: stats.oracle_verified,
    abi_calls: stats.abi_calls,
    js_checks: stats.js_checks,
    elapsed_ms: elapsedMs,
  };
  if (opts.json) {
    console.log(JSON.stringify(summary));
  } else {
    console.log(
      `wasm_signer_abi: PASS runs=${iter} execs=${stats.total_execs} oracle_verified=${stats.oracle_verified} abi_calls=${stats.abi_calls} js_checks=${stats.js_checks} elapsed_ms=${elapsedMs}`
    );
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
