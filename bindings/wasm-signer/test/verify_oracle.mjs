// Independent Node Cryptographic Cross-Verification Oracle for @selune/wasm-signer tests.
// Verifies P-256 ECDSA (P1363 + strict low-S DER), secp256k1 ECDSA (P1363 + strict low-S DER + CIP-49 digest),
// and BIP-340 Schnorr signatures completely independently of the MoonBit Wasm module.

import nodeCrypto from "node:crypto";

const SECP256K1_P = 0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2fn;
const SECP256K1_N = 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141n;
const SECP256K1_HALF_N = SECP256K1_N >> 1n;
const SECP256K1_GX = 0x79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798n;
const SECP256K1_GY = 0x483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8n;

const P256_N = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551n;
const P256_HALF_N = P256_N >> 1n;

function bytesToBigInt(bytes) {
  let v = 0n;
  for (let i = 0; i < bytes.length; i += 1) {
    v = (v << 8n) | BigInt(bytes[i]);
  }
  return v;
}

function bigIntToBytes32(n) {
  const out = new Uint8Array(32);
  let v = n;
  for (let i = 31; i >= 0; i -= 1) {
    out[i] = Number(v & 0xffn);
    v >>= 8n;
  }
  return out;
}

function mod(a, m) {
  const r = a % m;
  return r >= 0n ? r : r + m;
}

function modPow(base, exp, m) {
  let result = 1n;
  let b = mod(base, m);
  let e = exp;
  while (e > 0n) {
    if (e & 1n) result = (result * b) % m;
    b = (b * b) % m;
    e >>= 1n;
  }
  return result;
}

function secpAdd(P1, P2) {
  if (!P1) return P2;
  if (!P2) return P1;
  const [x1, y1] = P1;
  const [x2, y2] = P2;
  if (x1 === x2 && y1 !== y2) return null;
  let lam;
  if (x1 === x2 && y1 === y2) {
    if (y1 === 0n) return null;
    lam = mod(3n * x1 * x1 * modPow(2n * y1, SECP256K1_P - 2n, SECP256K1_P), SECP256K1_P);
  } else {
    lam = mod((y2 - y1) * modPow(mod(x2 - x1, SECP256K1_P), SECP256K1_P - 2n, SECP256K1_P), SECP256K1_P);
  }
  const x3 = mod(lam * lam - x1 - x2, SECP256K1_P);
  const y3 = mod(lam * (x1 - x3) - y1, SECP256K1_P);
  return [x3, y3];
}

function secpMul(k, P) {
  let R = null;
  let Q = P;
  let scalar = k;
  while (scalar > 0n) {
    if (scalar & 1n) R = secpAdd(R, Q);
    Q = secpAdd(Q, Q);
    scalar >>= 1n;
  }
  return R;
}

function liftX(x) {
  if (x >= SECP256K1_P) return null;
  const c = mod(x * x * x + 7n, SECP256K1_P);
  const y = modPow(c, (SECP256K1_P + 1n) / 4n, SECP256K1_P);
  if (mod(y * y, SECP256K1_P) !== c) return null;
  return [x, (y & 1n) === 0n ? y : SECP256K1_P - y];
}

function taggedSha256(tag, data) {
  const tagHash = nodeCrypto.createHash("sha256").update(tag, "utf8").digest();
  return nodeCrypto.createHash("sha256").update(tagHash).update(tagHash).update(data).digest();
}

export function parseStrictDerEcdsaSignature(derBytes) {
  const b = Uint8Array.from(derBytes);
  if (b.length < 8 || b.length > 72) return { ok: false, reason: "der_length_bounds" };
  if (b[0] !== 0x30) return { ok: false, reason: "not_sequence" };
  const seqLen = b[1];
  if (seqLen & 0x80 || seqLen + 2 !== b.length) return { ok: false, reason: "bad_seq_len" };
  let pos = 2;
  const parseIntField = () => {
    if (pos + 2 > b.length || b[pos] !== 0x02) return null;
    const len = b[pos + 1];
    pos += 2;
    if (len === 0 || len > 33 || pos + len > b.length) return null;
    const slice = b.subarray(pos, pos + len);
    pos += len;
    // Reject negative (high bit set) or non-minimal leading zero
    if ((slice[0] & 0x80) !== 0) return null;
    if (len > 1 && slice[0] === 0x00 && (slice[1] & 0x80) === 0) return null;
    return bytesToBigInt(slice);
  };
  const r = parseIntField();
  const s = parseIntField();
  if (r === null || s === null || pos !== b.length) return { ok: false, reason: "bad_int_or_trailing" };
  return { ok: true, r, s };
}

export function verifyP256LowSP1363(pub65, messageBytes, sig64) {
  const sig = Uint8Array.from(sig64);
  if (sig.length !== 64) return { ok: false, reason: "sig_len_not_64" };
  const r = bytesToBigInt(sig.subarray(0, 32));
  const s = bytesToBigInt(sig.subarray(32, 64));
  if (r < 1n || r >= P256_N || s < 1n || s > P256_HALF_N) {
    return { ok: false, reason: "r_or_low_s_out_of_range" };
  }
  const spki = Buffer.concat([
    Buffer.from("3059301306072a8648ce3d020106082a8648ce3d030107034200", "hex"),
    Buffer.from(pub65),
  ]);
  const key = nodeCrypto.createPublicKey({ key: spki, format: "der", type: "spki" });
  const ok = nodeCrypto.verify("sha256", Buffer.from(messageBytes), { key, dsaEncoding: "ieee-p1363" }, Buffer.from(sig));
  return { ok, lowS: true };
}

export function verifyP256StrictLowSDer(pub65, messageBytes, derSig) {
  const parsed = parseStrictDerEcdsaSignature(derSig);
  if (!parsed.ok) return parsed;
  if (parsed.r < 1n || parsed.r >= P256_N || parsed.s < 1n || parsed.s > P256_HALF_N) {
    return { ok: false, reason: "r_or_low_s_out_of_range" };
  }
  const spki = Buffer.concat([
    Buffer.from("3059301306072a8648ce3d020106082a8648ce3d030107034200", "hex"),
    Buffer.from(pub65),
  ]);
  const key = nodeCrypto.createPublicKey({ key: spki, format: "der", type: "spki" });
  const ok = nodeCrypto.verify("sha256", Buffer.from(messageBytes), { key, dsaEncoding: "der" }, Buffer.from(derSig));
  return { ok, strictDer: true, lowS: true };
}

function secp256k1CompressedToNodeKey(pub33) {
  const uncompressed = nodeCrypto.ECDH.convertKey(Buffer.from(pub33), "secp256k1", undefined, undefined, "uncompressed");
  const spki = Buffer.concat([Buffer.from("3056301006072a8648ce3d020106052b8104000a034200", "hex"), uncompressed]);
  return nodeCrypto.createPublicKey({ key: spki, format: "der", type: "spki" });
}

export function verifySecp256k1LowSP1363(pub33, messageBytes, sig64) {
  const sig = Uint8Array.from(sig64);
  if (sig.length !== 64) return { ok: false, reason: "sig_len_not_64" };
  const r = bytesToBigInt(sig.subarray(0, 32));
  const s = bytesToBigInt(sig.subarray(32, 64));
  if (r < 1n || r >= SECP256K1_N || s < 1n || s > SECP256K1_HALF_N) {
    return { ok: false, reason: "r_or_low_s_out_of_range" };
  }
  const key = secp256k1CompressedToNodeKey(pub33);
  const ok = nodeCrypto.verify("sha256", Buffer.from(messageBytes), { key, dsaEncoding: "ieee-p1363" }, Buffer.from(sig));
  return { ok, lowS: true };
}

export function verifySecp256k1StrictLowSDer(pub33, messageBytes, derSig) {
  const parsed = parseStrictDerEcdsaSignature(derSig);
  if (!parsed.ok) return parsed;
  if (parsed.r < 1n || parsed.r >= SECP256K1_N || parsed.s < 1n || parsed.s > SECP256K1_HALF_N) {
    return { ok: false, reason: "r_or_low_s_out_of_range" };
  }
  const key = secp256k1CompressedToNodeKey(pub33);
  const ok = nodeCrypto.verify("sha256", Buffer.from(messageBytes), { key, dsaEncoding: "der" }, Buffer.from(derSig));
  return { ok, strictDer: true, lowS: true };
}

// Pure independent BIP-340 Schnorr verification (no low-S transform!)
export function verifyBip340Schnorr(pubXOnly32, msg32, sig64) {
  const pk = Uint8Array.from(pubXOnly32);
  const msg = Uint8Array.from(msg32);
  const sig = Uint8Array.from(sig64);
  if (pk.length !== 32 || msg.length !== 32 || sig.length !== 64) {
    return { ok: false, reason: "length_mismatch" };
  }
  const P = liftX(bytesToBigInt(pk));
  if (!P) return { ok: false, reason: "invalid_pubkey_x" };
  const r = bytesToBigInt(sig.subarray(0, 32));
  const s = bytesToBigInt(sig.subarray(32, 64));
  if (r >= SECP256K1_P || s >= SECP256K1_N) {
    return { ok: false, reason: "r_or_s_out_of_range" };
  }
  const eInput = Buffer.concat([Buffer.from(sig.subarray(0, 32)), Buffer.from(pk), Buffer.from(msg)]);
  const e = mod(bytesToBigInt(taggedSha256("BIP0340/challenge", eInput)), SECP256K1_N);
  const sG = secpMul(s, [SECP256K1_GX, SECP256K1_GY]);
  const negE = mod(SECP256K1_N - e, SECP256K1_N);
  const negEP = secpMul(negE, P);
  const R = secpAdd(sG, negEP);
  if (!R) return { ok: false, reason: "R_is_infinity" };
  if ((R[1] & 1n) !== 0n) return { ok: false, reason: "R_y_not_even" };
  if (R[0] !== r) return { ok: false, reason: "R_x_mismatch" };
  return { ok: true };
}

export function deriveSecp256k1PubkeyCompressed(secret32) {
  const d = bytesToBigInt(secret32);
  const Q = secpMul(d, [SECP256K1_GX, SECP256K1_GY]);
  const out = new Uint8Array(33);
  out[0] = (Q[1] & 1n) === 0n ? 0x02 : 0x03;
  out.set(bigIntToBytes32(Q[0]), 1);
  return out;
}

export function deriveBip340PubkeyXOnly(secret32) {
  const d = bytesToBigInt(secret32);
  const Q = secpMul(d, [SECP256K1_GX, SECP256K1_GY]);
  return bigIntToBytes32(Q[0]);
}
