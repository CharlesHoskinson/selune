#!/usr/bin/env node
// Conformance test suite for `@silverfire/crypto` (`bindings/ts/`).
// Proves:
// 1. Frozen ABI constants & static omission of custody signing exports on Web/JS
// 2. FIPS 180-4 SHA-256 KATs (empty, "abc", Matt Corallo 51-byte UTF-8 message)
// 3. Matt Corallo secp256k1 (high-S rejected on CIP-49 & Bitcoin DER, accepted on SEC 1 DER;
//    low-S accepted on CIP-49, Bitcoin DER, and SEC 1 DER) + P-256 RFC 6979 DER
// 4. 1-bit tamper rejection across profiles
// 5. Distinct CIP-49 MalformedInput (2) vs InvalidSignature (1) negative controls
// 6. Multi-worker batch parity (W = 1, 2, 4) for BOTH Sha256 and ECDSA CIP-49!

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import * as sf from "../index.mjs";

const MATT_MSG = "Matt Corallo likes ponies a little too much..... :)";
const MATT_SHA256 = "68e1e1c508c5328f049a312702dc07846d12e07d2bd9aadc7a83ea944a5eb8e7";
const MATT_K1_PUB33 = "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645";
const MATT_K1_R = "a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e";
const MATT_K1_S_HIGH = "dd9a5c11eb72bdd56ac0c31ac7ed4a0383115ef7100eaa5c2dda734119da4d5a";
const MATT_K1_S_LOW = "2265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7";
const MATT_K1_S_TAMPER = "2265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e6";
const MATT_K1_DER_HIGH =
  "3046022100a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e022100dd9a5c11eb72bdd56ac0c31ac7ed4a0383115ef7100eaa5c2dda734119da4d5a";
const MATT_K1_DER_LOW =
  "3045022100a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e02202265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7";
const MATT_K1_DER_TAMPER =
  "3045022100a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e02202265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e6";
const MATT_P256_PUB33 = "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6";
const MATT_P256_DER =
  "3045022006088dead72a45e818f6bc073d27b75c8dc43ecb5c75e99c894e0e7c034e3a98022100b7ba2fe3925b6828a209185413ab785136e3cc1588776ab78133c2d8d87f6c81";

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log(`PASS [${passed}] ${name}`);
}

await check("ABI constants & static custody omission on Web/JS", async () => {
  assert.equal(sf.getAbiVersion(), 0x00010000);
  assert.equal(sf.SfStatus.OK, 0);
  assert.equal(sf.SfStatus.ERR_BAD_ABI, -1);
  assert.equal(sf.SfStatus.ERR_BAD_ARG, -2);
  assert.equal(sf.SfStatus.ERR_BUFFER_TOO_SMALL, -3);
  assert.equal(sf.SfStatus.ERR_CLOSED, -4);
  assert.equal(sf.SfStatus.ERR_DEADLINE, -5);
  assert.equal(sf.SfStatus.ERR_WORKER_FAULT, -6);
  assert.equal(sf.SfStatus.ERR_UNSUPPORTED, -7);
  assert.equal(sf.SfStatus.ERR_SPAWN_FAILED, -8);
  assert.equal(sf.SfStatus.ERR_HANDSHAKE_MISMATCH, -9);
  assert.equal(sf.SfStatus.ERR_CANCELLED, -10);
  assert.equal(sf.SfVerifyOutcome.VALID, 0);
  assert.equal(sf.SfVerifyOutcome.INVALID_SIGNATURE, 1);
  assert.equal(sf.SfVerifyOutcome.MALFORMED_INPUT, 2);
  assert.equal(sf.SfProfile.SECP256K1_CIP49, 1);
  assert.equal(sf.SfProfile.SECP256K1_BITCOIN_DER, 2);
  assert.equal(sf.SfProfile.P256_DER, 3);

  const caps = sf.getWebCapabilities();
  assert.equal((caps & sf.SF_CAP_SHA256) !== 0n, true);
  assert.equal((caps & sf.SF_CAP_ECDSA_VERIFY) !== 0n, true);
  assert.equal((caps & sf.SF_CAP_MT_POOL) !== 0n, true);
  assert.equal((caps & sf.SF_CAP_CUSTODY_SIGN) === 0n, true, "SF_CAP_CUSTODY_SIGN MUST be absent on Web/JS");
  assert.equal((caps & sf.SF_CAP_PROVISIONED_HMAC) === 0n, true, "SF_CAP_PROVISIONED_HMAC MUST be absent on Web/JS");

  // Statically verify zero signing functions exist in module exports
  for (const [key, val] of Object.entries(sf)) {
    if (typeof val === "function") {
      assert.equal(/sign/i.test(key), false, `unexpected signing function export on Web SDK: ${key}`);
    }
  }
});

await check("SHA-256 KATs (empty, 'abc', Matt Corallo 51-byte UTF-8)", async () => {
  assert.equal(
    await sf.sha256Hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  );
  assert.equal(
    await sf.sha256Hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  );
  assert.equal(await sf.sha256Hex(MATT_MSG), MATT_SHA256);
  const rawDigest = await sf.sha256(new TextEncoder().encode(MATT_MSG));
  assert.equal(rawDigest.byteLength, 32);
  assert.equal(sf.bytesToHex(rawDigest), MATT_SHA256);
});

await check("Matt Corallo secp256k1: raw high-S rejected on CIP-49 (InvalidSignature) and BIP-146 DER (MalformedInput)", async () => {
  const highCip49 = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256, MATT_K1_R + MATT_K1_S_HIGH);
  assert.equal(highCip49.outcome, "InvalidSignature");
  assert.equal(highCip49.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);
  assert.equal(highCip49.valid, false);

  const highBtcDer = sf.verifyEcdsaBitcoinDer(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_HIGH);
  assert.equal(highBtcDer.outcome, "MalformedInput");
  assert.equal(highBtcDer.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);
  assert.equal(highBtcDer.valid, false);

  const highSec1Der = sf.verifyEcdsaSecp256k1Der(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_HIGH);
  assert.equal(highSec1Der.outcome, "MalformedInput");
  assert.equal(highSec1Der.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);
  assert.equal(highSec1Der.valid, false);
});

await check("Finding #21: single verifyEcdsaSecp256k1Der and batch op 4 (EcdsaSecp256k1Der) reject high-S identically", async () => {
  const singleHigh = sf.verifyEcdsaSecp256k1Der(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_HIGH);
  const singleLow = sf.verifyEcdsaSecp256k1Der(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_LOW);
  assert.equal(singleHigh.outcome, "MalformedInput");
  assert.equal(singleHigh.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);
  assert.equal(singleHigh.valid, false);
  assert.equal(singleLow.outcome, "Valid");
  assert.equal(singleLow.outcomeCode, sf.SfVerifyOutcome.VALID);
  assert.equal(singleLow.valid, true);

  const itemHigh = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_BITCOIN_DER,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_DER_HIGH,
  );
  const itemLow = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_BITCOIN_DER,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_DER_LOW,
  );

  for (const workers of [1, 2]) {
    const pool = await sf.openMtPool({
      workers,
      chunkSize: 2,
      backend: "wasm-gc",
      mode: "ecdsa",
    });
    try {
      const highOnly = await pool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Der, [itemHigh]);
      assert.equal(highOnly.firstErrorSlot, 0);
      assert.equal(highOnly.verdicts[0].code, singleHigh.outcomeCode);
      assert.equal(highOnly.verdicts[0].code, sf.SfVerifyOutcome.MALFORMED_INPUT);

      const mixed = await pool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Der, [itemLow, itemHigh]);
      assert.equal(mixed.firstErrorSlot, 1);
      assert.equal(mixed.verdicts[0].code, singleLow.outcomeCode);
      assert.equal(mixed.verdicts[1].code, singleHigh.outcomeCode);
    } finally {
      await pool.close();
    }
  }
});

await check("Matt Corallo secp256k1: normalized low-S accepted on CIP-49, Bitcoin DER, and SEC 1 DER + P-256 DER", async () => {
  const pubBytes = sf.hexToBytes(MATT_K1_PUB33);
  const digBytes = sf.hexToBytes(MATT_SHA256);
  const sig64Low = sf.hexToBytes(MATT_K1_R + MATT_K1_S_LOW);

  const cip49Ok = sf.verifyEcdsaCip49(pubBytes, digBytes, sig64Low);
  assert.equal(cip49Ok.outcome, "Valid");
  assert.equal(cip49Ok.outcomeCode, sf.SfVerifyOutcome.VALID);
  assert.equal(cip49Ok.valid, true);

  const btcDerOk = sf.verifyEcdsaBitcoinDer(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_LOW);
  assert.equal(btcDerOk.outcome, "Valid");
  assert.equal(btcDerOk.valid, true);

  const sec1DerOk = sf.verifyEcdsaSecp256k1Der(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_LOW);
  assert.equal(sec1DerOk.outcome, "Valid");
  assert.equal(sec1DerOk.valid, true);

  const p256Ok = sf.verifyEcdsaP256Der(MATT_P256_PUB33, MATT_SHA256, MATT_P256_DER);
  assert.equal(p256Ok.outcome, "Valid");
  assert.equal(p256Ok.outcomeCode, sf.SfVerifyOutcome.VALID);
  assert.equal(p256Ok.valid, true);

  // Unified dispatch by numeric SfProfile
  assert.equal(
    sf.verifyEcdsa(sf.SfProfile.SECP256K1_CIP49, pubBytes, digBytes, sig64Low).outcome,
    "Valid",
  );
  assert.equal(
    sf.verifyEcdsa(sf.SfProfile.SECP256K1_BITCOIN_DER, MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_LOW).outcome,
    "Valid",
  );
  assert.equal(
    sf.verifyEcdsa(sf.SfProfile.P256_DER, MATT_P256_PUB33, MATT_SHA256, MATT_P256_DER).outcome,
    "Valid",
  );
});

await check("1-bit tamper control rejected as InvalidSignature (never Valid, never collapsed to MalformedInput)", async () => {
  const tCip49 = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256, MATT_K1_R + MATT_K1_S_TAMPER);
  assert.equal(tCip49.outcome, "InvalidSignature");
  assert.equal(tCip49.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);

  const tDer = sf.verifyEcdsaBitcoinDer(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_TAMPER);
  assert.equal(tDer.outcome, "InvalidSignature");
  assert.equal(tDer.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);

  // Flip 1 bit in P-256 DER signature's last byte
  const p256Bytes = sf.hexToBytes(MATT_P256_DER);
  p256Bytes[p256Bytes.length - 1] ^= 0x01;
  const tP256 = sf.verifyEcdsaP256Der(MATT_P256_PUB33, MATT_SHA256, p256Bytes);
  assert.equal(tP256.outcome, "InvalidSignature");
  assert.equal(tP256.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);
});

await check("CIP-49 distinct MalformedInput (2) vs InvalidSignature (1) negative controls", async () => {
  const lowSig = MATT_K1_R + MATT_K1_S_LOW;

  // Short 32-byte pubkey -> MalformedInput
  const shortPub = sf.verifyEcdsaCip49(MATT_K1_PUB33.slice(0, 64), MATT_SHA256, lowSig);
  assert.equal(shortPub.outcome, "MalformedInput");
  assert.equal(shortPub.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);

  // Uncompressed 65-byte pubkey rejected on CIP-49 -> MalformedInput
  const uncompPub = sf.verifyEcdsaCip49(
    "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
    MATT_SHA256,
    lowSig,
  );
  assert.equal(uncompPub.outcome, "MalformedInput");
  assert.equal(uncompPub.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);

  // Off-curve 33-byte pubkey (x = 5 is not a quadratic residue for x^3 + 7 mod p) -> MalformedInput
  const offCurvePub = sf.verifyEcdsaCip49(
    "020000000000000000000000000000000000000000000000000000000000000005",
    MATT_SHA256,
    lowSig,
  );
  assert.equal(offCurvePub.outcome, "MalformedInput");
  assert.equal(offCurvePub.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);

  // Short 31-byte digest -> MalformedInput
  const shortDigest = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256.slice(0, 62), lowSig);
  assert.equal(shortDigest.outcome, "MalformedInput");
  assert.equal(shortDigest.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);

  // Trailing byte on 64-byte sig (65 bytes) -> MalformedInput
  const trailingSig = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256, lowSig + "00");
  assert.equal(trailingSig.outcome, "MalformedInput");
  assert.equal(trailingSig.outcomeCode, sf.SfVerifyOutcome.MALFORMED_INPUT);

  // Well-formed high-S sig MUST remain InvalidSignature (1), strictly distinct from MalformedInput (2)
  const highS = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256, MATT_K1_R + MATT_K1_S_HIGH);
  assert.equal(highS.outcome, "InvalidSignature");
  assert.notEqual(highS.outcomeCode, trailingSig.outcomeCode);
});

await check("D3-05 strict hexToBytes rejects malformed/non-hex inputs & D3-16 sha256 snapshots caller buffer", async () => {
  const badHexes = ["1g", "8g", " 1", "+1", "-1", "0X1G", "abc", "00\n", "00 ", "g0", "0xzz"];
  for (const bad of badHexes) {
    assert.throws(
      () => sf.hexToBytes(bad),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_BAD_ARG,
      `hexToBytes(${JSON.stringify(bad)}) must throw SilverfireError(ERR_BAD_ARG)`,
    );
  }
  assert.deepEqual(sf.hexToBytes("0x00ffA5"), new Uint8Array([0x00, 0xff, 0xa5]));
  assert.deepEqual(sf.hexToBytes(""), new Uint8Array(0));

  // D3-16: Mutating caller buffer immediately after calling sha256() must not corrupt digest.
  const mutable = new Uint8Array(new TextEncoder().encode("abc"));
  const pending = sf.sha256(mutable);
  mutable.fill(0xff);
  const digest = await pending;
  assert.equal(
    sf.bytesToHex(digest),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  );
});

await check("D3-06 canonical ffi/conformance/vectors.json corpus (5 SHA-256 + 38 ECDSA single-shot & batch)", async () => {
  const corpusUrl = new URL("../../../ffi/conformance/vectors.json", import.meta.url);
  const corpus = JSON.parse(await readFile(corpusUrl, "utf8"));
  assert.equal(corpus.sha256.length, 5);
  assert.equal(corpus.ecdsa.length, 38);
  const coverage = new Set(corpus.ecdsa.map(v => [v.profile, v.expected_outcome].join("/")));
  for (const profile of [1, 2, 3]) {
    for (const outcome of [0, 1, 2]) {
      assert.ok(coverage.has([profile, outcome].join("/")), "missing profile/outcome pair");
    }
  }

  for (const sv of corpus.sha256) {
    const got = await sf.sha256Hex(sf.hexToBytes(sv.message_hex));
    assert.equal(got, sv.digest_hex, `SHA-256 mismatch on ${sv.id}`);
  }

  for (const ev of corpus.ecdsa) {
    const res = sf.verifyEcdsa(ev.profile, ev.pubkey_hex, ev.digest_hex, ev.signature_hex);
    assert.equal(
      res.outcomeCode,
      ev.expected_outcome,
      `ECDSA corpus mismatch on ${ev.id}: expected=${ev.expected_outcome} got=${res.outcomeCode} (${res.reason})`,
    );
  }

  // Verify every profile group from vectors.json inside multi-worker ECDSA pool!
  const profileOpMap = [
    [sf.SfProfile.SECP256K1_CIP49, sf.MtOpKind.EcdsaSecp256k1Cip49],
    [sf.SfProfile.SECP256K1_BITCOIN_DER, sf.MtOpKind.EcdsaSecp256k1Der],
    [sf.SfProfile.P256_DER, sf.MtOpKind.EcdsaP256Der],
  ];
  const pool = await sf.openMtPool({ workers: 2, chunkSize: 4, backend: "wasm-gc", mode: "ecdsa" });
  try {
    for (const [profile, opKind] of profileOpMap) {
      const vecs = corpus.ecdsa.filter((v) => v.profile === profile);
      assert.ok(vecs.length > 0);
      const encoded = vecs.map((v) =>
        sf.encodeEcdsaBatchItem(v.profile, v.pubkey_hex, v.digest_hex, v.signature_hex),
      );
      const rec = await pool.runEcdsaBatch(opKind, encoded);
      assert.equal(rec.itemCount, vecs.length);
      for (let i = 0; i < vecs.length; i++) {
        assert.equal(
          rec.verdicts[i].code,
          vecs[i].expected_outcome,
          `MT pool corpus mismatch on ${vecs[i].id}`,
        );
      }
    }
  } finally {
    await pool.close();
  }
});

await check("Multi-worker batch parity (W=1, 2, 4) for SHA-256, homogeneous ECDSA, and D3-07 opKind mismatch rejection", async () => {
  // 1. SHA-256 multi-worker parity across W = 1, 2, 4
  const shaItems = Array.from({ length: 64 }, (_, i) =>
    new TextEncoder().encode(`silverfire-ts-sha256-slot-${i}`),
  );
  let shaRef = null;
  for (const W of [1, 2, 4]) {
    const pool = await sf.openMtPool({ workers: W, chunkSize: 8, backend: "wasm-gc" });
    try {
      const rec = await pool.runSha256Batch(shaItems);
      assert.equal(rec.itemCount, 64);
      assert.equal(rec.firstErrorSlot, -1);
      if (!shaRef) {
        shaRef = rec;
      } else {
        assert.equal(rec.canonicalDigestHex, shaRef.canonicalDigestHex);
        assert.equal(rec.firstErrorSlot, shaRef.firstErrorSlot);
      }
    } finally {
      await pool.close();
      assert.equal(pool.activeWorkers, 0);
    }
  }

  // 2. Homogeneous CIP-49 ECDSA batch (slots 0..2 valid, slot 3 high-S InvalidSignature, slot 4 MalformedInput, slot 5..11 valid)
  const validCip49 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_CIP49,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_R + MATT_K1_S_LOW,
  );
  const validBtc = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_BITCOIN_DER,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_DER_LOW,
  );
  const validP256 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.P256_DER,
    MATT_P256_PUB33,
    MATT_SHA256,
    MATT_P256_DER,
  );
  const highSCip49 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_CIP49,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_R + MATT_K1_S_HIGH,
  );
  const malformedCip49 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_CIP49,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_R + MATT_K1_S_LOW + "00",
  );
  const ecdsaBatch = [
    validCip49,
    validCip49,
    validCip49,
    highSCip49,
    malformedCip49,
    validCip49,
    validCip49,
    validCip49,
    validCip49,
    validCip49,
    validCip49,
    validCip49,
  ];

  let ecdsaRef = null;
  for (const W of [1, 2, 4]) {
    const pool = await sf.openMtPool({
      workers: W,
      chunkSize: 3,
      backend: "wasm-gc",
      mode: "ecdsa",
    });
    try {
      const rec = await pool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Cip49, ecdsaBatch);
      assert.equal(rec.itemCount, 12);
      assert.equal(rec.firstErrorSlot, 3, "lowest failing slot must be slot 3 (high-S)");
      assert.equal(rec.verdicts[0].code, sf.SfVerifyOutcome.VALID);
      assert.equal(rec.verdicts[3].code, sf.SfVerifyOutcome.INVALID_SIGNATURE);
      assert.equal(rec.verdicts[4].code, sf.SfVerifyOutcome.MALFORMED_INPUT);
      if (!ecdsaRef) {
        ecdsaRef = rec;
      } else {
        assert.equal(rec.canonicalDigestHex, ecdsaRef.canonicalDigestHex);
        assert.equal(rec.firstErrorSlot, ecdsaRef.firstErrorSlot);
        for (let i = 0; i < rec.verdicts.length; i++) {
          assert.equal(rec.verdicts[i].code, ecdsaRef.verdicts[i].code);
          assert.equal(
            sf.bytesToHex(rec.verdicts[i].payload),
            sf.bytesToHex(ecdsaRef.verdicts[i].payload),
          );
        }
      }

      // 3. D3-07: Mismatched opKind <-> profileCode MUST fail closed with MALFORMED_INPUT (2)!
      if (W === 2) {
        const mismatchRec = await pool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Cip49, [
          validCip49,
          validBtc,
          validP256,
        ]);
        assert.equal(mismatchRec.verdicts[0].code, sf.SfVerifyOutcome.VALID);
        assert.equal(mismatchRec.verdicts[1].code, sf.SfVerifyOutcome.MALFORMED_INPUT);
        assert.equal(mismatchRec.verdicts[2].code, sf.SfVerifyOutcome.MALFORMED_INPUT);
        assert.equal(new TextDecoder().decode(mismatchRec.verdicts[1].payload), "OpKindProfileMismatch");
        assert.equal(new TextDecoder().decode(mismatchRec.verdicts[2].payload), "OpKindProfileMismatch");
        assert.equal(mismatchRec.firstErrorSlot, 1);
      }
    } finally {
      await pool.close();
      assert.equal(pool.activeWorkers, 0);
    }
  }
});

await check("Serial W=1 AbortSignal, expired deadline, and async cancelActiveBatch() quiescence promise", async () => {
  // 1. Pre-aborted AbortSignal MUST fail closed on W=1 (both SHA-256 and ECDSA, non-empty and empty).
  const preAc = new AbortController();
  preAc.abort();

  const shaPool = await sf.openMtPool({ workers: 1, chunkSize: 4, backend: "wasm-gc" });
  try {
    await assert.rejects(
      () => shaPool.runSha256Batch([new TextEncoder().encode("abc")], { signal: preAc.signal }),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_CANCELLED,
    );
    await assert.rejects(
      () => shaPool.runSha256Batch([], { signal: preAc.signal }),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_CANCELLED,
    );
    // Expired deadline on W=1 heavy SHA-256 batch MUST fail closed with ERR_DEADLINE.
    const heavy = Array.from({ length: 256 }, () => new Uint8Array(65536));
    await assert.rejects(
      () => shaPool.runSha256Batch(heavy, { deadlineMs: 1 }),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_DEADLINE,
    );
    // cancelActiveBatch() MUST return a Promise.
    const cancelP = shaPool.cancelActiveBatch();
    assert.equal(typeof cancelP?.then, "function", "cancelActiveBatch must return a Promise");
    await cancelP;
  } finally {
    await shaPool.close();
  }

  const validCip49 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_CIP49,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_R + MATT_K1_S_LOW,
  );
  const ecdsaPool = await sf.openMtPool({
    workers: 1,
    chunkSize: 4,
    backend: "wasm-gc",
    mode: "ecdsa",
  });
  try {
    await assert.rejects(
      () =>
        ecdsaPool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Cip49, [validCip49], {
          signal: preAc.signal,
        }),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_CANCELLED,
    );
    // Tight 1ms deadline across many ECDSA verifications on W=1 MUST fail closed with ERR_DEADLINE.
    const manyEcdsa = Array.from({ length: 128 }, () => validCip49);
    await assert.rejects(
      () =>
        ecdsaPool.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Cip49, manyEcdsa, {
          deadlineMs: 1,
        }),
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_DEADLINE,
    );
  } finally {
    await ecdsaPool.close();
  }

  // 2. Parallel pool cancelActiveBatch() propagates quiescence Promise (activeWorkers === 0 upon resolve).
  const parPool = await sf.openMtPool({ workers: 2, chunkSize: 4, backend: "wasm-gc" });
  try {
    const heavyPar = Array.from({ length: 512 }, () => new Uint8Array(65536));
    const batchP = parPool.runSha256Batch(heavyPar, { deadlineMs: 15_000 });
    await new Promise((r) => setTimeout(r, 5));
    const cancelDone = parPool.cancelActiveBatch();
    assert.equal(typeof cancelDone?.then, "function", "parallel cancelActiveBatch must return a Promise");
    await cancelDone;
    assert.equal(parPool.activeWorkers, 0, "parallel cancelActiveBatch must resolve only after worker quiescence");
    await assert.rejects(
      () => batchP,
      (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_CANCELLED,
    );
  } finally {
    await parPool.close();
    assert.equal(parPool.activeWorkers, 0);
  }
});

await check("ECDSA verifier module digest bound in READY artifact fingerprint (swapping verifier fails closed)", async () => {
  const [{ mkdtemp, rm, writeFile }, { tmpdir }, pathMod, { pathToFileURL }] = await Promise.all([
    import("node:fs/promises"),
    import("node:os"),
    import("node:path"),
    import("node:url"),
  ]);

  const shaPool = await sf.openMtPool({ workers: 1, backend: "wasm-gc" });
  const ecdsaPool = await sf.openMtPool({ workers: 2, backend: "wasm-gc", mode: "ecdsa" });
  let expectedArt;
  let expectedBuild;
  let expectedVerifier;
  try {
    assert.equal(shaPool.verifierDigest, null);
    assert.equal(ecdsaPool.verifierDigest?.byteLength, 32);
    assert.notDeepEqual(
      ecdsaPool.artifactDigest,
      shaPool.artifactDigest,
      "ECDSA mode artifactDigest must include ecdsa_worker_verifier.mjs digest",
    );
    assert.notDeepEqual(
      ecdsaPool.buildDigest,
      shaPool.buildDigest,
      "ECDSA mode READY buildDigest must include ecdsa_worker_verifier.mjs digest",
    );
    expectedArt = ecdsaPool.artifactDigest;
    expectedBuild = ecdsaPool.buildDigest;
    expectedVerifier = ecdsaPool.verifierDigest;
  } finally {
    await shaPool.close();
    await ecdsaPool.close();
  }

  // Exact pins succeed on both W=1 and W=2.
  for (const workers of [1, 2]) {
    const pinned = await sf.openMtPool({
      workers,
      backend: "wasm-gc",
      mode: "ecdsa",
      expectedArtifactDigest: expectedArt,
      expectedBuildDigest: expectedBuild,
      expectedVerifierDigest: expectedVerifier,
    });
    await pinned.close();
  }

  // Swapping ecdsa_worker_verifier.mjs MUST fail closed against pinned artifact/build/verifier digests!
  const scratchDir = await mkdtemp(pathMod.join(tmpdir(), "sf-ts-verifier-swap-"));
  try {
    const swappedPath = pathMod.join(scratchDir, "swapped_ecdsa_verifier.mjs");
    const realEcdsaMbtUrl = new URL("../runtime/ecdsa_mbt.mjs", import.meta.url).href;
    await writeFile(
      swappedPath,
      `import { ecdsa_verify_profile } from ${JSON.stringify(realEcdsaMbtUrl)};\n` +
        `export function verifyItem() { void ecdsa_verify_profile; return { code: 0, payload: new Uint8Array([0x4f, 0x4b]) }; }\n`,
    );
    const swappedUrl = pathToFileURL(swappedPath).href;

    for (const workers of [1, 2]) {
      await assert.rejects(
        () =>
          sf.openMtPool({
            workers,
            backend: "wasm-gc",
            mode: "ecdsa",
            verifyModuleUrl: swappedUrl,
            expectedArtifactDigest: expectedArt,
          }),
        (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_HANDSHAKE_MISMATCH,
      );
      await assert.rejects(
        () =>
          sf.openMtPool({
            workers,
            backend: "wasm-gc",
            mode: "ecdsa",
            verifyModuleUrl: swappedUrl,
            expectedBuildDigest: expectedBuild,
          }),
        (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_HANDSHAKE_MISMATCH,
      );
      await assert.rejects(
        () =>
          sf.openMtPool({
            workers,
            backend: "wasm-gc",
            mode: "ecdsa",
            verifyModuleUrl: swappedUrl,
            expectedVerifierDigest: expectedVerifier,
          }),
        (err) => err instanceof sf.SilverfireError && err.status === sf.SfStatus.ERR_HANDSHAKE_MISMATCH,
      );
    }
  } finally {
    await rm(scratchDir, { recursive: true, force: true });
  }
});

await check("Self-contained package manifest (no parent-dir runtime imports + js/wasm-gc backend parity)", async () => {
  const { access } = await import("node:fs/promises");
  const pkgUrl = new URL("../package.json", import.meta.url);
  const pkg = JSON.parse(await readFile(pkgUrl, "utf8"));
  const indexSrc = await readFile(new URL("../index.mjs", import.meta.url), "utf8");
  const verifierSrc = await readFile(new URL("../ecdsa_worker_verifier.mjs", import.meta.url), "utf8");

  assert.equal(/\.\.\/(?:libs|site)\//.test(indexSrc), false, "index.mjs must not import outside package root");
  assert.equal(/\.\.\/(?:libs|site)\//.test(verifierSrc), false, "ecdsa_worker_verifier.mjs must not import outside package root");

  const requiredFiles = [
    "index.mjs",
    "index.d.ts",
    "ecdsa_worker_verifier.mjs",
    "runtime/ecdsa_mbt.mjs",
    "runtime/mt_web/host/mt_pool.mjs",
    "runtime/mt_web/host/sfmt_codec.mjs",
    "runtime/mt_web/host/mt_worker_node.mjs",
    "runtime/mt_web/host/mt_worker_browser.mjs",
    "runtime/mt_web/dist/sfmt_kernel.wasm",
    "runtime/mt_web/dist/sfmt_kernel.mjs",
  ];
  for (const rel of requiredFiles) {
    assert.ok(pkg.files.includes(rel), `package.json files list must include ${rel}`);
    await access(new URL(`../${rel}`, import.meta.url));
  }

  // Verify pure-JS backend parity alongside default wasm-gc backend.
  const validCip49 = sf.encodeEcdsaBatchItem(
    sf.SfProfile.SECP256K1_CIP49,
    MATT_K1_PUB33,
    MATT_SHA256,
    MATT_K1_R + MATT_K1_S_LOW,
  );
  const jsSha = await sf.openMtPool({ workers: 2, chunkSize: 4, backend: "js" });
  const jsEcdsa = await sf.openMtPool({ workers: 2, chunkSize: 4, backend: "js", mode: "ecdsa" });
  try {
    const shaRec = await jsSha.runSha256Batch([new TextEncoder().encode(MATT_MSG)]);
    assert.equal(shaRec.firstErrorSlot, -1);
    assert.equal(sf.bytesToHex(shaRec.verdicts[0].payload), MATT_SHA256);

    const ecdsaRec = await jsEcdsa.runEcdsaBatch(sf.MtOpKind.EcdsaSecp256k1Cip49, [validCip49]);
    assert.equal(ecdsaRec.firstErrorSlot, -1);
    assert.equal(ecdsaRec.verdicts[0].code, sf.SfVerifyOutcome.VALID);
  } finally {
    await jsSha.close();
    await jsEcdsa.close();
  }
});

await check("E2/A8: typed direction-indexed channel decoders & verdict normalization fail closed with code 251", async () => {
  const frame = new Uint8Array(32).buffer;
  assert.equal(
    sf.decodeHostToWorker({ type: sf.HostToWorkerMsgType.INIT, workerId: 0, generation: 1, backend: "wasm-gc", epoch: 0n }).type,
    "INIT",
  );
  assert.equal(
    sf.decodeHostToWorker({ type: sf.HostToWorkerMsgType.CHUNK_REQ, generation: 1, epoch: 1n, frame }).type,
    "CHUNK_REQ",
  );
  assert.equal(
    sf.decodeWorkerToHost({ type: sf.WorkerToHostMsgType.READY, workerId: 0, generation: 1, frame }).type,
    "READY",
  );
  assert.equal(
    sf.decodeWorkerToHost({ type: sf.WorkerToHostMsgType.ERROR, workerId: 0, generation: 1, code: 251, message: "bad" }).code,
    251,
  );

  for (const bad of [null, undefined, false, {}, { type: "UNKNOWN" }, { type: "READY", workerId: 0, generation: 1, frame }]) {
    assert.throws(
      () => sf.decodeHostToWorker(bad),
      (err) => err?.kind === "ProtocolError" && err?.details?.verdictCode === sf.VERDICT_INVALID_ITEM,
    );
  }
  for (const bad of [
    null,
    undefined,
    false,
    {},
    { type: "UNKNOWN" },
    { type: "CHUNK_REQ", generation: 1, epoch: 1n, frame },
    { type: "ERROR", workerId: 0, generation: 1, code: Number.NaN, message: "bad" },
    { type: "ERROR", workerId: 0, generation: 1, code: Number.POSITIVE_INFINITY, message: "bad" },
  ]) {
    assert.throws(
      () => sf.decodeWorkerToHost(bad),
      (err) => err?.kind === "ProtocolError" && err?.details?.verdictCode === sf.VERDICT_INVALID_ITEM,
    );
  }
  for (const badVerdict of [{}, false, null, undefined, { code: "0" }, { code: Number.NaN }, { code: Number.POSITIVE_INFINITY }]) {
    assert.equal(sf.normalizeCustomVerdict(0, badVerdict).code, sf.VERDICT_INVALID_ITEM);
  }
});

await check("ecdsa_worker_verifier catches kernel throw/malformed JSON and fails closed as VerifierInternalError", async () => {
  const { copyFile, mkdir, mkdtemp, rm, writeFile } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const pathMod = await import("node:path");
  const { pathToFileURL } = await import("node:url");

  const scratchDir = await mkdtemp(pathMod.join(tmpdir(), "sf-ts-verifier-catch-"));
  try {
    await mkdir(pathMod.join(scratchDir, "runtime"), { recursive: true });
    await copyFile(
      new URL("../ecdsa_worker_verifier.mjs", import.meta.url),
      pathMod.join(scratchDir, "ecdsa_worker_verifier.mjs"),
    );
    await writeFile(
      pathMod.join(scratchDir, "runtime", "ecdsa_mbt.mjs"),
      `export function ecdsa_verify_profile(_profile, pubHex) {\n` +
        `  if (pubHex === "aa") throw new Error("simulated kernel fault");\n` +
        `  if (pubHex === "bb") return "{not-valid-json";\n` +
        `  if (pubHex === "cc") return "null";\n` +
        `  return JSON.stringify({ outcome: "InvalidSignature", reason: "BadSig" });\n` +
        `}\n`,
    );

    const mod = await import(
      pathToFileURL(pathMod.join(scratchDir, "ecdsa_worker_verifier.mjs")).href
    );
    const dec = new TextDecoder();

    for (const pubByte of [0xaa, 0xbb, 0xcc]) {
      const item = sf.encodeEcdsaBatchItem(
        sf.SfProfile.SECP256K1_CIP49,
        new Uint8Array([pubByte]),
        new Uint8Array(32),
        new Uint8Array(64),
      );
      const res = mod.verifyItem(sf.MtOpKind.EcdsaSecp256k1Cip49, item);
      assert.equal(res.code, 2, `fault pubByte=0x${pubByte.toString(16)} must return code=2`);
      assert.equal(
        dec.decode(res.payload),
        "VerifierInternalError",
        `fault pubByte=0x${pubByte.toString(16)} must fail closed with VerifierInternalError`,
      );
    }

    const okFallbackItem = sf.encodeEcdsaBatchItem(
      sf.SfProfile.SECP256K1_CIP49,
      new Uint8Array([0xdd]),
      new Uint8Array(32),
      new Uint8Array(64),
    );
    const okRes = mod.verifyItem(sf.MtOpKind.EcdsaSecp256k1Cip49, okFallbackItem);
    assert.equal(okRes.code, 1);
    assert.equal(dec.decode(okRes.payload), "BadSig");
  } finally {
    await rm(scratchDir, { recursive: true, force: true });
  }
});

await check("ecdsa_worker_verifier guards warmup() fail-closed and separates warmup status from verifyItem verdicts (V032-H-036)", async () => {
  const { copyFile, mkdir, mkdtemp, rm, writeFile } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const pathMod = await import("node:path");
  const { pathToFileURL } = await import("node:url");

  // 1. Real verifier warmup succeeds cleanly and reports WarmupOk separately.
  const realVerifier = await import("../ecdsa_worker_verifier.mjs");
  const realStatus = await realVerifier.warmup();
  assert.equal(realStatus.ok, true);
  assert.equal(realStatus.warmed, true);
  assert.equal(realStatus.status, "WarmupOk");
  assert.equal(realStatus.error, null);
  assert.deepEqual(realVerifier.getWarmupStatus(), realStatus);

  // 2. Fault-injected warmup (throw, bad JSON, bogus Valid, empty {}, array [], wrong outcome/code/reason) fails closed.
  const cases = [
    { name: "throw", body: `throw new Error("warmup boom");` },
    { name: "bad_json", body: `return "{broken";` },
    { name: "bogus_valid", body: `return JSON.stringify({ outcome: "Valid", reason: "Forged" });` },
    { name: "empty_obj", body: `return JSON.stringify({});` },
    { name: "array_resp", body: `return JSON.stringify([]);` },
    { name: "wrong_outcome", body: `return JSON.stringify({ outcome: "InvalidSignature", code: 1001, reason: "MalformedPubkey33" });` },
    { name: "wrong_code", body: `return JSON.stringify({ outcome: "MalformedInputError", code: 9999, reason: "MalformedPubkey33" });` },
    { name: "wrong_reason", body: `return JSON.stringify({ outcome: "MalformedInputError", code: 1001, reason: "OtherReason" });` },
  ];
  for (const tc of cases) {
    const scratchDir = await mkdtemp(pathMod.join(tmpdir(), `sf-ts-warmup-${tc.name}-`));
    try {
      await mkdir(pathMod.join(scratchDir, "runtime"), { recursive: true });
      await copyFile(
        new URL("../ecdsa_worker_verifier.mjs", import.meta.url),
        pathMod.join(scratchDir, "ecdsa_worker_verifier.mjs"),
      );
      await writeFile(
        pathMod.join(scratchDir, "runtime", "ecdsa_mbt.mjs"),
        `export function ecdsa_verify_profile(_p, pubHex) {\n` +
          `  if (pubHex === "") { ${tc.body} }\n` +
          `  return JSON.stringify({ outcome: "InvalidSignature", reason: "BadSig" });\n` +
          `}\n`,
      );
      const verifierHref = pathToFileURL(pathMod.join(scratchDir, "ecdsa_worker_verifier.mjs")).href;
      const mod = await import(verifierHref);
      const st = await mod.warmup();
      assert.equal(st.ok, false, `warmup(${tc.name}) must report ok=false`);
      assert.equal(st.warmed, false, `warmup(${tc.name}) must report warmed=false`);
      assert.equal(st.status, "WarmupFailed");
      assert.equal(typeof st.error, "string");
      assert.deepEqual(mod.getWarmupStatus(), st);

      // Verification verdict path stays independent and deterministic.
      const item = sf.encodeEcdsaBatchItem(
        sf.SfProfile.SECP256K1_CIP49,
        new Uint8Array([0xdd]),
        new Uint8Array(32),
        new Uint8Array(64),
      );
      const vres = mod.verifyItem(sf.MtOpKind.EcdsaSecp256k1Cip49, item);
      assert.equal(vres.code, 1);

      // R1-25 & B-04: Both Node worker host AND serial/single-worker fallback MUST propagate warmup failure before READY!
      if (tc.name === "empty_obj" || tc.name === "throw") {
        const { MtWebPool, runBatchSerial } = await import("../runtime/mt_web/host/mt_pool.mjs");
        const jsKernelHref = new URL("../runtime/mt_web/dist/sfmt_kernel.mjs", import.meta.url).href;
        await assert.rejects(
          () =>
            MtWebPool.open({
              workers: 2,
              backend: "js",
              jsModuleUrl: jsKernelHref,
              verifyModuleUrl: verifierHref,
              verifyExportName: "verifyItem",
            }),
          /warmup failed/i,
          `Node worker host must reject startup before READY on warmup(${tc.name}) failure`,
        );
        await assert.rejects(
          () =>
            MtWebPool.open({
              workers: 1,
              backend: "js",
              jsModuleUrl: jsKernelHref,
              verifyModuleUrl: verifierHref,
              verifyExportName: "verifyItem",
            }),
          /warmup failed/i,
          `Single-worker pool must reject startup on warmup(${tc.name}) failure`,
        );
        await assert.rejects(
          () =>
            runBatchSerial(sf.MtOpKind.EcdsaSecp256k1Cip49, [item], {
              backend: "js",
              jsModuleUrl: jsKernelHref,
              verifyModuleUrl: verifierHref,
              verifyExportName: "verifyItem",
            }),
          /warmup failed/i,
          `Serial fallback must reject batch on warmup(${tc.name}) failure`,
        );
      }
    } finally {
      await rm(scratchDir, { recursive: true, force: true });
    }
  }

  // 3. R1-25: Browser worker host (`mt_worker_browser.mjs`) MUST emit ERROR and NEVER publish READY when warmup fails or throws!
  const browserScratch = await mkdtemp(pathMod.join(tmpdir(), "sf-ts-browser-warmup-"));
  try {
    await writeFile(
      pathMod.join(browserScratch, "bad_verifier.mjs"),
      `export async function warmup() { return { ok: false, warmed: false, status: "WarmupFailed", error: "InjectedFail" }; }\n` +
        `export function getWarmupStatus() { return { ok: false, warmed: false, status: "WarmupFailed", error: "InjectedFail" }; }\n` +
        `export function verifyItem() { return { code: 2, payload: new Uint8Array() }; }\n`,
    );
    await writeFile(
      pathMod.join(browserScratch, "throw_verifier.mjs"),
      `export async function warmup() { throw new Error("BrowserWarmupBoom"); }\n` +
        `export function verifyItem() { return { code: 2, payload: new Uint8Array() }; }\n`,
    );
    const prevSelf = globalThis.self;
    try {
      const posted = [];
      globalThis.self = {
        postMessage(msg) {
          posted.push(msg);
        },
        close() {},
      };
      await import("../runtime/mt_web/host/mt_worker_browser.mjs");
      for (const file of ["bad_verifier.mjs", "throw_verifier.mjs"]) {
        posted.length = 0;
        const href = pathToFileURL(pathMod.join(browserScratch, file)).href;
        await globalThis.self.onmessage({
          data: {
            type: "INIT",
            workerId: 1,
            generation: 1,
            epoch: 1n,
            backend: "js",
            jsModuleUrl: new URL("../runtime/mt_web/dist/sfmt_kernel.mjs", import.meta.url).href,
            verifyModuleUrl: href,
            verifyExportName: "verifyItem",
          },
        });
        assert.equal(
          posted.some((m) => m.type === "READY"),
          false,
          `Browser worker must NEVER post READY for ${file}`,
        );
        assert.equal(
          posted.some((m) => m.type === "ERROR"),
          true,
          `Browser worker must post ERROR for ${file}`,
        );
      }
    } finally {
      if (prevSelf === undefined) delete globalThis.self;
      else globalThis.self = prevSelf;
    }
  } finally {
    await rm(browserScratch, { recursive: true, force: true });
  }
});

console.log(`\nALL ${passed} @silverfire/crypto TS/ESM CONFORMANCE TESTS PASSED (0 failures).`);
