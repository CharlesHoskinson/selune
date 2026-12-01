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

await check("Matt Corallo secp256k1: raw high-S rejected on CIP-49 & Bitcoin DER, accepted on SEC 1 DER", async () => {
  const highCip49 = sf.verifyEcdsaCip49(MATT_K1_PUB33, MATT_SHA256, MATT_K1_R + MATT_K1_S_HIGH);
  assert.equal(highCip49.outcome, "InvalidSignature");
  assert.equal(highCip49.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);
  assert.equal(highCip49.valid, false);

  const highBtcDer = sf.verifyEcdsaBitcoinDer(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_HIGH);
  assert.equal(highBtcDer.outcome, "InvalidSignature");
  assert.equal(highBtcDer.outcomeCode, sf.SfVerifyOutcome.INVALID_SIGNATURE);

  const highSec1Der = sf.verifyEcdsaSecp256k1Der(MATT_K1_PUB33, MATT_SHA256, MATT_K1_DER_HIGH);
  assert.equal(highSec1Der.outcome, "Valid");
  assert.equal(highSec1Der.outcomeCode, sf.SfVerifyOutcome.VALID);
  assert.equal(highSec1Der.valid, true);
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

await check("D3-06 canonical ffi/conformance/vectors.json corpus (5 SHA-256 + 37 ECDSA single-shot & batch)", async () => {
  const corpusUrl = new URL("../../../ffi/conformance/vectors.json", import.meta.url);
  const corpus = JSON.parse(await readFile(corpusUrl, "utf8"));
  assert.equal(corpus.sha256.length, 5);
  assert.equal(corpus.ecdsa.length, 37);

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

console.log(`\nALL ${passed} @silverfire/crypto TS/ESM CONFORMANCE TESTS PASSED (0 failures).`);
