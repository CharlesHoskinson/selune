/* Selûne ECDSA Lab — reference math (BigInt) and page controller. Apache-2.0.
 *
 * The math below is a variable-time JavaScript teaching path. It reproduces the
 * pinned corpus and toy-curve vectors so each step can be shown. Production
 * verification is the compiled MoonBit build, loaded through SELUNE_ECDSA_ENGINE.
 */

/* ======================================================================
   1. Modular arithmetic
   ====================================================================== */
const mod = (a, m) => {
  const r = a % m;
  return r < 0n ? r + m : r;
};

function powmod(b, e, m) {
  let r = 1n;
  b = mod(b, m);
  while (e > 0n) {
    if (e & 1n) r = (r * b) % m;
    b = (b * b) % m;
    e >>= 1n;
  }
  return r;
}

/* Fermat inversion x^(m-2) mod m; returns 0 on 0 (ECDSA-004). */
const inv = (x, m) => powmod(x, m - 2n, m);

const hexToBig = (h) => (h.length ? BigInt("0x" + h) : 0n);
const bigToHex = (x, bytes = 32) => x.toString(16).padStart(bytes * 2, "0");
const hexToBytes = (h) => {
  const out = new Uint8Array(h.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(h.substr(i * 2, 2), 16);
  return out;
};
const bytesToHex = (b) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
const asciiToBytes = (s) => new TextEncoder().encode(s);
const concatBytes = (...arrs) => {
  const out = new Uint8Array(arrs.reduce((a, x) => a + x.length, 0));
  let o = 0;
  for (const a of arrs) {
    out.set(a, o);
    o += a.length;
  }
  return out;
};

/* ======================================================================
   2. SHA-256 and HMAC-SHA-256 (FIPS 180-4, RFC 2104)
   ====================================================================== */
const K256 = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

function sha256(msg) {
  const len = msg.length;
  const padLen = ((len + 9 + 63) >> 6) << 6;
  const buf = new Uint8Array(padLen);
  buf.set(msg);
  buf[len] = 0x80;
  const bitLen = BigInt(len) * 8n;
  for (let i = 0; i < 8; i++) buf[padLen - 1 - i] = Number((bitLen >> BigInt(8 * i)) & 0xffn);
  const H = new Uint32Array([0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]);
  const W = new Uint32Array(64);
  const rotr = (x, n) => (x >>> n) | (x << (32 - n));
  for (let off = 0; off < padLen; off += 64) {
    for (let i = 0; i < 16; i++) {
      const j = off + i * 4;
      W[i] = (buf[j] << 24) | (buf[j + 1] << 16) | (buf[j + 2] << 8) | buf[j + 3];
    }
    for (let i = 16; i < 64; i++) {
      const s0 = rotr(W[i - 15], 7) ^ rotr(W[i - 15], 18) ^ (W[i - 15] >>> 3);
      const s1 = rotr(W[i - 2], 17) ^ rotr(W[i - 2], 19) ^ (W[i - 2] >>> 10);
      W[i] = (W[i - 16] + s0 + W[i - 7] + s1) >>> 0;
    }
    let [a, b, c, d, e, f, g, h] = H;
    for (let i = 0; i < 64; i++) {
      const S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch = (e & f) ^ (~e & g);
      const t1 = (h + S1 + ch + K256[i] + W[i]) >>> 0;
      const S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const t2 = (S0 + maj) >>> 0;
      h = g; g = f; f = e; e = (d + t1) >>> 0;
      d = c; c = b; b = a; a = (t1 + t2) >>> 0;
    }
    H[0] += a; H[1] += b; H[2] += c; H[3] += d; H[4] += e; H[5] += f; H[6] += g; H[7] += h;
  }
  const out = new Uint8Array(32);
  for (let i = 0; i < 8; i++) {
    out[i * 4] = H[i] >>> 24;
    out[i * 4 + 1] = (H[i] >>> 16) & 0xff;
    out[i * 4 + 2] = (H[i] >>> 8) & 0xff;
    out[i * 4 + 3] = H[i] & 0xff;
  }
  return out;
}

function hmacSha256(key, msg) {
  let k = key.length > 64 ? sha256(key) : key;
  const kp = new Uint8Array(64);
  kp.set(k);
  const ipad = kp.map((x) => x ^ 0x36);
  const opad = kp.map((x) => x ^ 0x5c);
  return sha256(concatBytes(opad, sha256(concatBytes(ipad, msg))));
}

/* ======================================================================
   3. Curves
   ====================================================================== */
function makeCurve(id, c) {
  const isToy = id === "toy";
  const big = (k) => (isToy ? BigInt(c[k + "_dec"]) : hexToBig(c[k + "_hex"]));
  const p = big("p");
  const n = big("n");
  const a = isToy ? 0n : mod(hexToBig(c.a_hex), p);
  const b = big("b");
  return {
    id,
    p,
    n,
    a,
    b,
    b3: mod(3n * b, p),
    halfN: n >> 1n,
    G: { x: big("gx"), y: big("gy") },
    aIsZero: a === 0n,
    bytes: isToy ? 1 : 32,
  };
}

/* Affine chord-and-tangent. null is the point at infinity 𝒪. */
function affineAdd(C, P, Q, trace) {
  const { p } = C;
  if (P === null) {
    trace && trace.push({ step: "P = 𝒪", note: "return Q" });
    return Q;
  }
  if (Q === null) {
    trace && trace.push({ step: "Q = 𝒪", note: "return P" });
    return P;
  }
  if (P.x === Q.x && mod(P.y + Q.y, p) === 0n) {
    trace && trace.push({ step: "x₁ = x₂ and y₁ = −y₂", note: "vertical line: P + Q = 𝒪" });
    return null;
  }
  let lam;
  if (P.x === Q.x) {
    const num = mod(3n * P.x * P.x + C.a, p);
    const den = mod(2n * P.y, p);
    lam = mod(num * inv(den, p), p);
    trace && trace.push({ step: "λ = (3x₁² + a) / 2y₁", note: `${num} · ${den}⁻¹ = ${lam}` });
  } else {
    const num = mod(Q.y - P.y, p);
    const den = mod(Q.x - P.x, p);
    lam = mod(num * inv(den, p), p);
    trace && trace.push({ step: "λ = (y₂ − y₁) / (x₂ − x₁)", note: `${num} · ${den}⁻¹ = ${lam}` });
  }
  const x3 = mod(lam * lam - P.x - Q.x, p);
  const y3 = mod(lam * (P.x - x3) - P.y, p);
  trace && trace.push({ step: "x₃ = λ² − x₁ − x₂", note: String(x3) });
  trace && trace.push({ step: "y₃ = λ(x₁ − x₃) − y₁", note: String(y3) });
  return { x: x3, y: y3 };
}

/* Renes–Costello–Batina complete formulas as explicit step programs.
   Each op: [dst, op, src1, src2]; op ∈ {"*", "+", "-", "b3*"}. */
const RCB_ALG7 = [
  ["t0", "*", "X1", "X2"], ["t1", "*", "Y1", "Y2"], ["t2", "*", "Z1", "Z2"],
  ["t3", "+", "X1", "Y1"], ["t4", "+", "X2", "Y2"], ["t3", "*", "t3", "t4"],
  ["t4", "+", "t0", "t1"], ["t3", "-", "t3", "t4"], ["t4", "+", "Y1", "Z1"],
  ["X3", "+", "Y2", "Z2"], ["t4", "*", "t4", "X3"], ["X3", "+", "t1", "t2"],
  ["t4", "-", "t4", "X3"], ["X3", "+", "X1", "Z1"], ["Y3", "+", "X2", "Z2"],
  ["X3", "*", "X3", "Y3"], ["Y3", "+", "t0", "t2"], ["Y3", "-", "X3", "Y3"],
  ["X3", "+", "t0", "t0"], ["t0", "+", "X3", "t0"], ["t2", "b3*", "t2"],
  ["Z3", "+", "t1", "t2"], ["t1", "-", "t1", "t2"], ["Y3", "b3*", "Y3"],
  ["X3", "*", "t4", "Y3"], ["t2", "*", "t3", "t1"], ["X3", "-", "t2", "X3"],
  ["Y3", "*", "Y3", "t0"], ["t1", "*", "t1", "Z3"], ["Y3", "+", "t1", "Y3"],
  ["t0", "*", "t0", "t3"], ["Z3", "*", "Z3", "t4"], ["Z3", "+", "Z3", "t0"],
];
const RCB_ALG9 = [
  ["t0", "*", "Y", "Y"], ["Z3", "+", "t0", "t0"], ["Z3", "+", "Z3", "Z3"],
  ["Z3", "+", "Z3", "Z3"], ["t1", "*", "Y", "Z"], ["t2", "*", "Z", "Z"],
  ["t2", "b3*", "t2"], ["X3", "*", "t2", "Z3"], ["Y3", "+", "t0", "t2"],
  ["Z3", "*", "t1", "Z3"], ["t1", "+", "t2", "t2"], ["t2", "+", "t1", "t2"],
  ["t0", "-", "t0", "t2"], ["Y3", "*", "t0", "Y3"], ["Y3", "+", "X3", "Y3"],
  ["t1", "*", "X", "Y"], ["X3", "*", "t0", "t1"], ["X3", "+", "X3", "X3"],
];

function runProgram(C, prog, regs, trace) {
  const { p, b3 } = C;
  const r = { ...regs };
  for (const [dst, op, s1, s2] of prog) {
    let v;
    if (op === "*") v = (r[s1] * r[s2]) % p;
    else if (op === "+") v = (r[s1] + r[s2]) % p;
    else if (op === "-") v = mod(r[s1] - r[s2], p);
    else v = (b3 * r[s1]) % p;
    r[dst] = v;
    if (trace) {
      const expr = op === "b3*" ? `b3 · ${s1}` : `${s1} ${op === "*" ? "·" : op} ${s2}`;
      trace.push({ step: `${dst} = ${expr}`, note: String(v) });
    }
  }
  return r;
}

/* Projective point: {X, Y, Z}; identity (0 : 1 : 0). */
const toProj = (P) => (P === null ? { X: 0n, Y: 1n, Z: 0n } : { X: P.x, Y: P.y, Z: 1n });

function toAffine(C, P) {
  if (P.Z === 0n) return null; // Z ≠ 0 checked before any inverse (ALG-Q2)
  const zi = inv(P.Z, C.p);
  return { x: (P.X * zi) % C.p, y: (P.Y * zi) % C.p };
}

/* a = 0 complete addition (Alg 7) and doubling (Alg 9). */
function rcbAddA0(C, P, Q, trace) {
  const r = runProgram(C, RCB_ALG7, { X1: P.X, Y1: P.Y, Z1: P.Z, X2: Q.X, Y2: Q.Y, Z2: Q.Z }, trace);
  return { X: r.X3, Y: r.Y3, Z: r.Z3 };
}
function rcbDblA0(C, P, trace) {
  const r = runProgram(C, RCB_ALG9, { X: P.X, Y: P.Y, Z: P.Z }, trace);
  return { X: r.X3, Y: r.Y3, Z: r.Z3 };
}

/* a = -3 complete addition (Alg 4) and doubling (Alg 6), algebraic form. */
function rcbAddAm3(C, P, Q) {
  const { p, b } = C;
  const m = (x) => mod(x, p);
  const xx = m(P.X * Q.X), yy = m(P.Y * Q.Y), zz = m(P.Z * Q.Z);
  const xy = m((P.X + P.Y) * (Q.X + Q.Y) - (xx + yy));
  const yz = m((P.Y + P.Z) * (Q.Y + Q.Z) - (yy + zz));
  const xz = m((P.X + P.Z) * (Q.X + Q.Z) - (xx + zz));
  const bzz = m(xz - b * zz);
  const bzz3 = m(3n * bzz);
  const yyM = m(yy - bzz3), yyP = m(yy + bzz3);
  const zz3 = m(3n * zz);
  const bxz = m(b * xz - (zz3 + xx));
  const bxz3 = m(3n * bxz);
  const xx3mzz3 = m(3n * xx - zz3);
  return {
    X: m(yyP * xy - yz * bxz3),
    Y: m(yyP * yyM + xx3mzz3 * bxz3),
    Z: m(yyM * yz + xy * xx3mzz3),
  };
}
function rcbDblAm3(C, P) {
  const { p, b } = C;
  const m = (x) => mod(x, p);
  const xx = m(P.X * P.X), yy = m(P.Y * P.Y), zz = m(P.Z * P.Z);
  const xy2 = m(2n * P.X * P.Y), xz2 = m(2n * P.X * P.Z);
  const bzz = m(b * zz - xz2);
  const bzz3 = m(3n * bzz);
  const yyM = m(yy - bzz3), yyP = m(yy + bzz3);
  const yFrag = m(yyP * yyM), xFrag = m(yyM * xy2);
  const zz3 = m(3n * zz);
  const bxz2 = m(b * xz2 - (zz3 + xx));
  const bxz6 = m(3n * bxz2);
  const xx3mzz3 = m(3n * xx - zz3);
  const yz2 = m(2n * P.Y * P.Z);
  return { X: m(xFrag - bxz6 * yz2), Y: m(yFrag + xx3mzz3 * bxz6), Z: m(4n * yz2 * yy) };
}

const projAdd = (C, P, Q) => (C.aIsZero ? rcbAddA0(C, P, Q) : rcbAddAm3(C, P, Q));
const projDbl = (C, P) => (C.aIsZero ? rcbDblA0(C, P) : rcbDblAm3(C, P));

/* Variable-time double-and-add over complete formulas. Returns affine or null. */
function mul(C, k, P) {
  k = mod(k, C.n);
  let R = { X: 0n, Y: 1n, Z: 0n };
  const B = toProj(P);
  for (let i = BigInt(k.toString(2).length) - 1n; i >= 0n; i--) {
    R = projDbl(C, R);
    if ((k >> i) & 1n) R = projAdd(C, R, B);
  }
  return toAffine(C, R);
}
const add = (C, P, Q) => toAffine(C, projAdd(C, toProj(P), toProj(Q)));
const onCurve = (C, P) => P !== null && mod(P.y * P.y - (P.x * P.x * P.x + C.a * P.x + C.b), C.p) === 0n;
const neg = (C, P) => (P === null ? null : { x: P.x, y: mod(-P.y, C.p) });

/* ======================================================================
   4. RFC 6979 (qlen = 256, SHA-256) and ECDSA
   ====================================================================== */
function rfc6979(C, d, h1, trace) {
  const n = C.n;
  const x = hexToBytes(bigToHex(d));
  let z = hexToBig(bytesToHex(h1));
  const zr = z >= n ? z - n : z; // bits2octets: one conditional subtraction
  const h1o = hexToBytes(bigToHex(zr));
  let V = new Uint8Array(32).fill(1);
  let K = new Uint8Array(32).fill(0);
  K = hmacSha256(K, concatBytes(V, [0], x, h1o));
  V = hmacSha256(K, V);
  K = hmacSha256(K, concatBytes(V, [1], x, h1o));
  V = hmacSha256(K, V);
  trace && trace.push({ step: "K, V after seeding", note: `K = ${bytesToHex(K)}\nV = ${bytesToHex(V)}` });
  let rejected = 0;
  for (;;) {
    V = hmacSha256(K, V);
    const k = hexToBig(bytesToHex(V));
    if (k >= 1n && k < n) {
      trace && trace.push({ step: "candidate k = bits2int(V)", note: `accepted after ${rejected} rejections` });
      return k;
    }
    rejected++;
    K = hmacSha256(K, concatBytes(V, [0]));
    V = hmacSha256(K, V);
  }
}

function signRaw(C, d, h1) {
  const z = hexToBig(bytesToHex(h1));
  const k = rfc6979(C, d, h1);
  const R = mul(C, k, C.G);
  const r = mod(R.x, C.n);
  const s = mod(inv(k, C.n) * (z + r * d), C.n);
  return { k, R, r, s, z };
}

/* verify_core: r, s in [1, n-1], R = [u1]G + [u2]Q != O, x_R mod n == r. */
function verifyCore(C, Q, z, r, s, opts = {}) {
  const { n } = C;
  if (r < 1n || r >= n || s < 1n || s >= n) return { ok: false, why: "r or s outside [1, n−1]" };
  const w = inv(s, n);
  const u1 = mod(z * w, n);
  const u2 = mod(r * w, n);
  const R = add(C, mul(C, u1, C.G), mul(C, u2, Q));
  if (R === null) return { ok: false, why: "R = 𝒪", u1, u2, R };
  const xr = opts.naiveCompare ? R.x : mod(R.x, n);
  return { ok: xr === r, why: xr === r ? "x_R mod n = r" : "x_R mod n ≠ r", u1, u2, R, w };
}

/* ======================================================================
   5. Encodings: SEC 1 public keys, strict DER, P1363
   ====================================================================== */
function sqrtModP(C, a) {
  // p ≡ 3 (mod 4) on all three curves: a^((p+1)/4), then recheck y² = a.
  const y = powmod(a, (C.p + 1n) >> 2n, C.p);
  return (y * y) % C.p === mod(a, C.p) ? y : null;
}

function decodePubkey(C, bytes) {
  const L = C.bytes;
  if (bytes.length === 0) return { err: "empty key" };
  const pre = bytes[0];
  if (pre === 0x00) return { err: "point at infinity (0x00) rejected" };
  if (pre === 0x06 || pre === 0x07) return { err: `hybrid prefix 0x0${pre} rejected` };
  if (pre === 0x02 || pre === 0x03) {
    if (bytes.length !== 1 + L) return { err: "wrong compressed length" };
    const x = hexToBig(bytesToHex(bytes.slice(1)));
    if (x >= C.p) return { err: "x ≥ p" };
    const alpha = mod(x * x * x + C.a * x + C.b, C.p);
    const y = sqrtModP(C, alpha);
    if (y === null) return { err: "x³ + ax + b is not a square: twist point" };
    const yy = (y & 1n) === BigInt(pre & 1) ? y : mod(-y, C.p);
    return { Q: { x, y: yy } };
  }
  if (pre === 0x04) {
    if (bytes.length !== 1 + 2 * L) return { err: "wrong uncompressed length" };
    const x = hexToBig(bytesToHex(bytes.slice(1, 1 + L)));
    const y = hexToBig(bytesToHex(bytes.slice(1 + L)));
    if (x >= C.p || y >= C.p) return { err: "coordinate ≥ p" };
    const Q = { x, y };
    if (!onCurve(C, Q)) return { err: "point not on curve" };
    return { Q };
  }
  return { err: `unknown prefix 0x${pre.toString(16).padStart(2, "0")}` };
}

function encodeCompressed(C, Q) {
  return (Q.y & 1n ? "03" : "02") + bigToHex(Q.x, C.bytes);
}

/* BIP-66 strict DER. Returns {r, s} or {err, code}. code only where the matrix names one. */
function decodeDerStrict(bytes) {
  const fail = (err, code = null) => ({ err, code });
  if (bytes.length < 8 || bytes.length > 72) return fail("length outside 8..72", "InvalidEncoding");
  if (bytes[0] !== 0x30) return fail("missing 0x30 sequence tag", "InvalidEncoding");
  if (bytes[1] !== bytes.length - 2) {
    return bytes[1] < bytes.length - 2 ? fail("bytes after the sequence", "TrailingBytes") : fail("sequence length mismatch", "InvalidEncoding");
  }
  let i = 2;
  const readInt = (label) => {
    if (bytes[i] !== 0x02) return fail(`${label}: missing 0x02 integer tag`, "InvalidEncoding");
    const len = bytes[i + 1];
    if (len === 0) return fail(`${label}: zero-length integer`, "InvalidEncoding");
    if (i + 2 + len > bytes.length) return fail(`${label}: length runs past the end`, "InvalidEncoding");
    const v = bytes.slice(i + 2, i + 2 + len);
    if (v[0] & 0x80) return fail(`${label}: negative integer`, "InvalidEncoding");
    if (len > 1 && v[0] === 0x00 && !(v[1] & 0x80)) return fail(`${label}: unnecessary 0x00 padding`, null);
    i += 2 + len;
    return { v: hexToBig(bytesToHex(v)) };
  };
  const r = readInt("r");
  if (r.err) return r;
  const s = readInt("s");
  if (s.err) return s;
  if (i !== bytes.length) return fail("bytes after s", "TrailingBytes");
  return { r: r.v, s: s.v };
}

function encodeDer(r, s) {
  const int = (x) => {
    let h = x.toString(16);
    if (h.length % 2) h = "0" + h;
    if (parseInt(h.slice(0, 2), 16) & 0x80) h = "00" + h;
    return "02" + (h.length / 2).toString(16).padStart(2, "0") + h;
  };
  const body = int(r) + int(s);
  return "30" + (body.length / 2).toString(16).padStart(2, "0") + body;
}

/* ======================================================================
   6. Profile verification (JS reference adapter, profile-matrix.md)
   ====================================================================== */
const PROFILE_RULES = {
  Secp256k1Cip49: { curve: "secp256k1", enc: "P1363", lowS: true, framing: "Prehashed32", cip49: true, pubCompressedOnly: true },
  Secp256k1BitcoinDer: { curve: "secp256k1", enc: "DER", lowS: true, framing: "Sha256Message" },
  Secp256k1Der: { curve: "secp256k1", enc: "DER", lowS: false, framing: "Sha256Message" },
  Secp256k1P1363: { curve: "secp256k1", enc: "P1363", lowS: false, framing: "Sha256Message" },
  P256Der: { curve: "secp256r1", enc: "DER", lowS: false, framing: "Sha256Message" },
  P256P1363: { curve: "secp256r1", enc: "P1363", lowS: false, framing: "Sha256Message" },
  P256FipsCustody: { curve: "secp256r1", enc: "DER", lowS: false, framing: "Transcript" },
};

/* input: {pubHex, digestHex, sigHex}. Returns {accept, outcome, code, reason, detail}. */
function verifyProfile(curves, profileId, input, opts = {}) {
  const P = PROFILE_RULES[profileId];
  const C = curves[P.curve];
  const malformed = (reason, code = null) =>
    P.cip49
      ? { accept: false, outcome: "MalformedInputError", code, reason }
      : { accept: false, outcome: "Reject", code, reason };
  const pub = hexToBytes(input.pubHex);
  if (P.pubCompressedOnly && pub.length !== 33) return malformed("public key must be 33 bytes");
  const dk = decodePubkey(C, pub);
  if (dk.err) return malformed(dk.err);
  const digest = hexToBytes(input.digestHex);
  if (P.cip49 && digest.length !== 32) return malformed("message hash must be 32 bytes");
  const sig = hexToBytes(input.sigHex);
  let r, s;
  if (P.enc === "P1363") {
    if (sig.length !== 64) return malformed("signature must be 64 bytes", P.cip49 ? null : "InvalidEncoding");
    r = hexToBig(bytesToHex(sig.slice(0, 32)));
    s = hexToBig(bytesToHex(sig.slice(32)));
  } else {
    const d = decodeDerStrict(sig);
    if (d.err) return malformed(d.err, d.code);
    r = d.r;
    s = d.s;
  }
  if (r < 1n || r >= C.n || s < 1n || s >= C.n) return malformed("r or s outside [1, n−1]", P.cip49 ? null : "InvalidEncoding");
  if (P.lowS && s > C.halfN) {
    return P.cip49
      ? { accept: false, outcome: "InvalidSignature", code: "HighSRejected", reason: "s > ⌊n/2⌋" }
      : { accept: false, outcome: "Reject", code: "HighSRejected", reason: "s > ⌊n/2⌋" };
  }
  const z = hexToBig(input.digestHex);
  const v = verifyCore(C, dk.Q, z, r, s, opts);
  if (v.ok) return { accept: true, outcome: P.cip49 ? "Valid" : "Accept", code: null, reason: v.why, detail: v };
  return P.cip49
    ? { accept: false, outcome: "InvalidSignature", code: null, reason: v.why, detail: v }
    : { accept: false, outcome: "Reject", code: null, reason: v.why, detail: v };
}

/* ======================================================================
   7. Toy-curve helpers (E(F_79): y² = x³ + 7, n = 67, G = (1, 18))
   ====================================================================== */
function toyPoints(C) {
  const pts = [];
  for (let x = 0n; x < C.p; x++) for (let y = 0n; y < C.p; y++) if (onCurve(C, { x, y })) pts.push({ x, y });
  return pts;
}

/* Recover k and d from two signatures sharing r. withSign tries ±s₂. */
function nonceReuseRecover(C, r, z1, s1, z2, s2, withSign) {
  const n = C.n;
  const out = [];
  const signs = withSign ? [1n, -1n] : [1n];
  for (const sg of signs) {
    const s2x = mod(sg * s2, n);
    const den = mod(s1 - s2x, n);
    if (den === 0n) continue;
    const k = mod((z1 - z2) * inv(den, n), n);
    const d = mod((s1 * k - z1) * inv(r, n), n);
    out.push({ sign: sg, s2: s2x, k, d });
  }
  return out;
}

/* Existential forgery under Prehashed32: R = [a]G + [b]Q, r = x_R mod n, s = r·b⁻¹, z = a·s. */
function prehashForge(C, Q, a, b) {
  const n = C.n;
  a = mod(a, n);
  b = mod(b, n);
  if (b === 0n) return { err: "b must be non-zero" };
  const R = add(C, mul(C, a, C.G), mul(C, b, Q));
  if (R === null) return { err: "R = 𝒪; pick another (a, b)" };
  const r = mod(R.x, n);
  if (r === 0n) return { err: "r = 0; pick another (a, b)" };
  const s = mod(r * inv(b, n), n);
  const z = mod(a * s, n);
  return { R, r, s, z };
}

export const LabMath = {
  mod, powmod, inv, hexToBig, bigToHex, hexToBytes, bytesToHex, asciiToBytes, concatBytes,
  sha256, hmacSha256, makeCurve, affineAdd, rcbAddA0, rcbDblA0, rcbAddAm3, rcbDblAm3, toProj, toAffine,
  projAdd, projDbl, mul, add, neg, onCurve, rfc6979, signRaw, verifyCore, decodePubkey, encodeCompressed,
  decodeDerStrict, encodeDer, verifyProfile, PROFILE_RULES, toyPoints, nonceReuseRecover, prehashForge,
  RCB_ALG7, RCB_ALG9, runProgram,
};

/* ======================================================================
   8. Page controller (browser only)
   ====================================================================== */
const M = LabMath;
const esc = (s) =>
  String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const $ = (id) => document.getElementById(id);
const fmtInt = (x) => Number(x).toLocaleString("en-US");
const short = (h, n = 8) => (h.length > 2 * n ? `${h.slice(0, n)}…${h.slice(-4)}` : h);

/* LaTeX fragments in the spec sentences become plain Unicode and HTML. */
function texToHtml(t) {
  let s = t
    .replace(/\\lfloor\s*/g, "⌊").replace(/\s*\\rfloor/g, "⌋")
    .replace(/\\le\b/g, "≤").replace(/\\ge\b/g, "≥").replace(/\\ne\b/g, "≠")
    .replace(/\\in\b/g, "∈").replace(/\\equiv/g, "≡").replace(/\\pmod\s*(\w+)/g, "(mod $1)").replace(/\\bmod/g, "mod")
    .replace(/\\mathcal\{O\}/g, "𝒪").replace(/\\langle\s*/g, "⟨").replace(/\s*\\rangle/g, "⟩")
    .replace(/\s*-\s*/g, (m) => m.replace("-", "−"));
  s = s.replace(/\^\{([^}]*)\}/g, "<sup>$1</sup>").replace(/\^(\w)/g, "<sup>$1</sup>").replace(/_\{([^}]*)\}/g, "<sub>$1</sub>").replace(/_(\w)/g, "<sub>$1</sub>");
  return `<span class="math">${s}</span>`;
}

/* Small Markdown subset for pinned prose: code, bold, math, bullet and numbered lists. */
function inlineMd(s) {
  const parts = s.split(/(`[^`]*`)/g);
  return parts
    .map((p) => {
      if (p.startsWith("`") && p.endsWith("`") && p.length > 1) return `<code>${esc(p.slice(1, -1))}</code>`;
      let h = esc(p);
      h = h.replace(/\$([^$]+)\$/g, (_, t) => texToHtml(t));
      h = h.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
      h = h.replace(/\bx_R(′?)/g, "x<sub>R$1</sub>");
      return h;
    })
    .join("");
}
function blockMd(text) {
  if (!text) return "";
  const lines = text.split("\n");
  let html = "";
  let list = null;
  const close = () => {
    if (list) html += `</${list}>`;
    list = null;
  };
  for (const raw of lines) {
    const line = raw.trimEnd();
    const bullet = line.match(/^\s*-\s+(.*)$/);
    const num = line.match(/^\s*\d+\.\s+(.*)$/);
    if (bullet || num) {
      const tag = bullet ? "ul" : "ol";
      if (list !== tag) {
        close();
        html += `<${tag}>`;
        list = tag;
      }
      html += `<li>${inlineMd((bullet || num)[1])}</li>`;
    } else if (line.trim()) {
      close();
      html += `<p>${inlineMd(line.trim())}</p>`;
    }
  }
  close();
  return html;
}

const EV_CLASS = (v) => `badge ev-${v}`;
const verdictHtml = (v) => (v ? `<span class="${EV_CLASS(v)}">${esc(v)}</span>` : `<span class="muted">no receipt recorded</span>`);
const checkMark = (ok, what) =>
  `<span class="verdict ${ok ? "verdict-ok" : "verdict-bad"}"><span class="icon" data-icon="${ok ? "check" : "shield"}"></span>${ok ? "matches" : "differs from"} ${esc(what)}</span>`;

let D = null;
let curves = null;
let toyC = null;
let site = null;
const hydrate = (root) => site && site.hydrateIcons && site.hydrateIcons(root);

/* ---------- Engine adapter ---------- */
const ENGINE_STATE = { label: "Pending Wave 2 Bundle", live: false, detail: "" };
function fallbackEngine() {
  return {
    name: "JavaScript reference adapter",
    kind: "js-reference",
    verify: (profileId, input, opts) => M.verifyProfile(curves, profileId, input, opts),
  };
}
/* A compiled MoonBit bundle exports ecdsa_verify_profile (or verifyProfile) taking
   (profileId, pubHex, digestHex, sigHex) and returning { outcome, code, reason } or that
   object as a JSON string. The page imports it only when lab-data.json names it. */
async function loadEngine() {
  window.SELUNE_ECDSA_ENGINE = fallbackEngine();
  const path = D.engine && D.engine.bundle_path;
  if (!path) {
    ENGINE_STATE.detail = "lab-data.json names no compiled bundle, so the page verifies with its JavaScript reference adapter. That adapter teaches; it is not evidence for the MoonBit build.";
    return;
  }
  try {
    const mod = await import(new URL(path, import.meta.url).href);
    const fn = [mod.ecdsa_verify_profile, mod.verifyProfile, mod.default && mod.default.verifyProfile].find((f) => typeof f === "function");
    if (!fn) throw new Error("bundle exports neither ecdsa_verify_profile nor verifyProfile");
    window.SELUNE_ECDSA_ENGINE = {
      name: "Compiled MoonBit JS Engine",
      kind: "moonbit",
      verify: (profileId, input, opts) => {
        if (opts && opts.naiveCompare) return M.verifyProfile(curves, profileId, input, opts);
        const raw = fn(profileId, input.pubHex, input.digestHex, input.sigHex);
        const r = typeof raw === "string" ? JSON.parse(raw) : raw;
        const accept = r.outcome === "Valid" || r.outcome === "Accept";
        return { accept, outcome: r.outcome, code: r.code ?? null, reason: r.reason ?? "" };
      },
    };
    ENGINE_STATE.label = "Compiled MoonBit JS Engine";
    ENGINE_STATE.live = true;
    ENGINE_STATE.detail = `Loaded ${path}${D.engine.bundle_sha256 ? ` (SHA-256 ${short(D.engine.bundle_sha256, 12)})` : ""}. Every verdict in the table comes from the MoonBit build, except the naive-compare mutant, which runs on the JavaScript reference.`;
  } catch (e) {
    ENGINE_STATE.detail = `The bundle named in lab-data.json did not load (${esc(e.message)}). The page uses its JavaScript reference adapter.`;
  }
}

/* ---------- Tabs ---------- */
const VIEWS = ["workflow", "toy", "stepper", "attacks", "malleability", "split", "oracles", "ct"];
function showView(name, focus) {
  if (!VIEWS.includes(name)) name = "workflow";
  for (const v of VIEWS) {
    const tab = $(`tab-${v}`);
    const panel = $(`view-${v}`);
    const on = v === name;
    tab.setAttribute("aria-selected", on ? "true" : "false");
    tab.tabIndex = on ? 0 : -1;
    panel.hidden = !on;
  }
  if (focus) $(`tab-${name}`).focus();
  if (location.hash !== `#${name}`) history.replaceState(null, "", `#${name}`);
}
function initTabs() {
  const tabs = $("lab-tabs");
  tabs.addEventListener("click", (e) => {
    const b = e.target.closest("[role=tab]");
    if (b) showView(b.dataset.view);
  });
  tabs.addEventListener("keydown", (e) => {
    const i = VIEWS.indexOf(document.activeElement && document.activeElement.dataset.view);
    if (i < 0) return;
    let j = null;
    if (e.key === "ArrowRight" || e.key === "ArrowDown") j = (i + 1) % VIEWS.length;
    if (e.key === "ArrowLeft" || e.key === "ArrowUp") j = (i + VIEWS.length - 1) % VIEWS.length;
    if (e.key === "Home") j = 0;
    if (e.key === "End") j = VIEWS.length - 1;
    if (j !== null) {
      e.preventDefault();
      showView(VIEWS[j], true);
    }
  });
  window.addEventListener("hashchange", () => showView(location.hash.slice(1)));
  showView(location.hash.slice(1));
}

/* ---------- Hero ---------- */
function renderHero() {
  const o = D.oracles;
  $("hero-facts").innerHTML = [
    ["Frozen corpus", `SHA-256 <span class="mono">${esc(short(D.corpus.sha256, 8))}</span>`],
    ["Wycheproof v1", `commit <span class="mono">${esc(D.wycheproof.commit.slice(0, 8))}</span>`],
    ["Oracles", `${esc(o.openssl.split(" ").slice(0, 2).join(" "))} · libgcrypt ${esc(o.libgcrypt)} · Nettle ${o.nettle_major}.${o.nettle_minor}`],
    ["Toy curve", "E(F<sub>79</sub>), n = 67, G = (1, 18)"],
  ]
    .map(([k, v]) => `<div class="fact"><strong>${k}</strong><span>${v}</span></div>`)
    .join("");
}

/* ---------- 1. Workflow and clause tracer ---------- */
let activeLane = null;
let activeClause = "ECDSA-013";
function renderWorkflow() {
  const flow = $("gate-flow");
  flow.innerHTML = D.gates
    .map((g) => `<button type="button" class="gate-btn" data-gate="${g.id}" aria-pressed="false"><span class="gate-id">${g.id}</span><span class="gate-name">${esc(g.name)}</span></button>`)
    .join("");
  flow.addEventListener("click", (e) => {
    const b = e.target.closest(".gate-btn");
    if (b) selectGate(b.dataset.gate);
  });
  selectGate("G2");

  const lanes = ["all", ...D.lanes.map((l) => l.id)];
  const lf = $("lane-filter");
  lf.innerHTML = lanes.map((l) => `<button type="button" class="chip" data-lane="${l}" aria-pressed="${l === "all"}">${l === "all" ? "All lanes" : esc(l)}</button>`).join("");
  lf.addEventListener("click", (e) => {
    const b = e.target.closest("[data-lane]");
    if (!b) return;
    activeLane = b.dataset.lane === "all" ? null : b.dataset.lane;
    lf.querySelectorAll("[data-lane]").forEach((x) => x.setAttribute("aria-pressed", String(x === b)));
    renderClauseList();
  });
  renderClauseList();
  renderClause(activeClause);
  $("clause-list").addEventListener("click", (e) => {
    const b = e.target.closest(".clause-btn");
    if (b) renderClause(b.dataset.clause);
  });
}
function selectGate(id) {
  $("gate-flow").querySelectorAll(".gate-btn").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.gate === id)));
  const g = D.gates.find((x) => x.id === id);
  const pinned = {
    G0: `<dl class="kv"><dt>curve-params</dt><dd class="hex">${esc(D.generated_from.params.sha256)}</dd><dt>corpus</dt><dd class="hex">${esc(D.corpus.sha256)}</dd><dt>Wycheproof</dt><dd class="hex">${esc(D.wycheproof.commit)}</dd><dt>out of scope</dt><dd>${D.out_of_scope.map((o) => esc(o.id)).join(", ")}</dd></dl>`,
    G1: `<dl class="kv">${D.lean.map((l) => `<dt>${l.id}</dt><dd>${esc(l.text)}</dd>`).join("")}<dt>custody</dt><dd><code>${esc(D.custody.model_path)}</code></dd></dl>`,
    G2: `<p class="muted">Six lanes: ${D.lanes.map((l) => `<span class="lane-tag">${esc(l.id)}</span>`).join(" ")}</p>`,
    G3: `<p class="muted">Production code targets the resolutions locked in view 8.</p>`,
    G4: `<dl class="kv">${Object.entries(D.live_receipts).map(([k, v]) => `<dt>${esc(k.replace(/_/g, " "))}</dt><dd>${v ? `<span class="hex">${esc(v)}</span>` : '<span class="muted">no receipt recorded</span>'}</dd>`).join("")}</dl>`,
    G5: `<p class="muted">This lab is the interactive half of the release.</p>`,
  }[id];
  $("gate-detail").innerHTML = `<h3>${g.id} ${esc(g.name)}</h3><p>${esc(g.text)}</p>${pinned}`;
}
function renderClauseList() {
  const groups = new Map();
  for (const c of D.clauses) {
    if (!groups.has(c.section)) groups.set(c.section, []);
    groups.get(c.section).push(c);
  }
  $("clause-list").innerHTML = [...groups.entries()]
    .map(
      ([sec, cs]) =>
        `<div class="clause-group"><h3>${esc(sec)}</h3><div class="clause-btns">${cs
          .map(
            (c) =>
              `<button type="button" class="clause-btn${activeLane && c.lane !== activeLane ? " dim" : ""}" data-clause="${c.id}" aria-pressed="${c.id === activeClause}"><span class="cid">${c.id}</span><span class="ctitle">${inlineMd(c.title)}</span></button>`
          )
          .join("")}</div></div>`
    )
    .join("");
}
function renderClause(id) {
  activeClause = id;
  const c = D.clauses.find((x) => x.id === id);
  $("clause-list").querySelectorAll(".clause-btn").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.clause === id)));
  $("clause-detail").innerHTML = `
    <p class="lab-kicker">${esc(c.section)}</p>
    <h3>${c.id} ${inlineMd(c.title)}</h3>
    <div class="clause-text">${blockMd(c.text)}</div>
    <div class="equation">${inlineMd(c.equation)}</div>
    <dl class="kv">
      <dt>lane</dt><dd><span class="lane-tag">${esc(c.lane)}</span> <span class="muted">${c.lane_basis === "spec" ? "named in the clause" : "proposed by this lab under the one-lane rule (FM-Q2)"}</span></dd>
      <dt>falsifier</dt><dd>${inlineMd(c.falsifier)} <span class="muted">(${esc(c.falsifier_source)})</span></dd>
      <dt>verdict</dt><dd>${verdictHtml(c.verdict)}</dd>
    </dl>`;
}

/* ---------- 2. Toy curve ---------- */
const toy = { pts: [], kOf: new Map(), P: null, Q: null, pickQ: false };
const keyOf = (P) => (P === null ? "inf" : `${P.x},${P.y}`);
const ptLabel = (P) => (P === null ? "𝒪" : `[${toy.kOf.get(keyOf(P))}]G = (${P.x}, ${P.y})`);
function renderToy() {
  toyC = M.makeCurve("toy", D.toy);
  for (let k = 1n; k < 67n; k++) {
    const P = M.mul(toyC, k, toyC.G);
    toy.pts.push(P);
    toy.kOf.set(keyOf(P), Number(k));
  }
  const X = (x) => 9 + Number(x) * 1.1;
  const Y = (y) => 95 - Number(y) * 1.1;
  let svg = `<svg viewBox="0 0 100 100" role="group" aria-label="Points of E(F79): y squared equals x cubed plus 7">`;
  for (let t = 0; t <= 78; t += 10) {
    svg += `<line class="grid-line" x1="${X(t)}" y1="${Y(0)}" x2="${X(t)}" y2="${Y(78)}"/><line class="grid-line" x1="${X(0)}" y1="${Y(t)}" x2="${X(78)}" y2="${Y(t)}"/>`;
    svg += `<text class="axis-label" x="${X(t)}" y="98.6" text-anchor="middle">${t}</text><text class="axis-label" x="6.6" y="${Y(t) + 0.7}" text-anchor="end">${t}</text>`;
  }
  svg += `<line class="nline" x1="${X(67)}" y1="${Y(0)}" x2="${X(67)}" y2="${Y(78)}"/><text class="axis-label" x="${X(67) + 0.8}" y="${Y(78) + 2.5}">x = n = 67</text>`;
  svg += `<g class="inf-btn" data-k="inf" tabindex="0" role="button" aria-label="Point at infinity"><rect x="9" y="1" width="26" height="5.4" rx="1"/><text x="22" y="4.6" text-anchor="middle">𝒪 point at infinity</text></g>`;
  for (const P of toy.pts) {
    const k = toy.kOf.get(keyOf(P));
    if (P.x >= 67n) svg += `<circle class="pt-ring" cx="${X(P.x)}" cy="${Y(P.y)}" r="1.5"/>`;
    svg += `<circle class="pt${k === 1 ? " pt-gen" : ""}" data-k="${k}" cx="${X(P.x)}" cy="${Y(P.y)}" r="0.85" tabindex="0" role="button" aria-label="[${k}]G = (${P.x}, ${P.y})"><title>[${k}]G = (${P.x}, ${P.y})</title></circle>`;
  }
  svg += `<g id="toy-marks"></g></svg>`;
  $("toy-svg-wrap").innerHTML = svg;
  const pick = (el) => {
    const k = el.getAttribute("data-k");
    const P = k === "inf" ? null : toy.pts[Number(k) - 1];
    if (!toy.pickQ) toy.P = P;
    else toy.Q = P;
    toy.pickQ = !toy.pickQ;
    updateToy();
  };
  const wrap = $("toy-svg-wrap");
  wrap.addEventListener("click", (e) => {
    const el = e.target.closest("[data-k]");
    if (el) pick(el);
  });
  wrap.addEventListener("keydown", (e) => {
    if (e.key !== "Enter" && e.key !== " ") return;
    const el = e.target.closest("[data-k]");
    if (el) {
      e.preventDefault();
      pick(el);
    }
  });
  const opts = `<option value="inf">𝒪 (infinity)</option>` + toy.pts.map((P, i) => `<option value="${i + 1}">[${i + 1}]G = (${P.x}, ${P.y})</option>`).join("");
  $("toy-p").innerHTML = opts;
  $("toy-q").innerHTML = opts;
  const fromSel = (v) => (v === "inf" ? null : toy.pts[Number(v) - 1]);
  $("toy-p").addEventListener("change", (e) => {
    toy.P = fromSel(e.target.value);
    toy.pickQ = true;
    updateToy();
  });
  $("toy-q").addEventListener("change", (e) => {
    toy.Q = fromSel(e.target.value);
    toy.pickQ = false;
    updateToy();
  });
  $("toy-swap").addEventListener("click", () => {
    [toy.P, toy.Q] = [toy.Q, toy.P];
    updateToy();
  });
  const presets = [
    ["P = Q: G + G", 1, 1],
    ["P = −Q: [33]G + [34]G", 33, 34],
    ["P + 𝒪", 23, "inf"],
    ["[17]G: x = 75 ≥ n", 8, 9],
    ["[19]G: r = 1 = Gₓ", 9, 10],
  ];
  $("toy-presets").innerHTML = presets.map(([l], i) => `<button type="button" class="chip" data-preset="${i}">${esc(l)}</button>`).join("");
  $("toy-presets").addEventListener("click", (e) => {
    const b = e.target.closest("[data-preset]");
    if (!b) return;
    const [, a, c] = presets[Number(b.dataset.preset)];
    toy.P = fromSel(String(a));
    toy.Q = fromSel(String(c));
    toy.pickQ = false;
    updateToy();
  });
  toy.P = toy.pts[0];
  toy.Q = toy.pts[0];
  updateToy();
}
function traceTable(rows) {
  return `<div class="trace"><table><tbody>${rows.map((r) => `<tr><td>${esc(r.step)}</td><td>${esc(r.note)}</td></tr>`).join("")}</tbody></table></div>`;
}
function updateToy() {
  const { P, Q } = toy;
  $("toy-p").value = P === null ? "inf" : String(toy.kOf.get(keyOf(P)));
  $("toy-q").value = Q === null ? "inf" : String(toy.kOf.get(keyOf(Q)));
  const aTrace = [];
  const A = M.affineAdd(toyC, P, Q, aTrace);
  const rTrace = [];
  const PP = M.toProj(P);
  const QP = M.toProj(Q);
  const Rp = M.rcbAddA0(toyC, PP, QP, rTrace);
  const R = M.toAffine(toyC, Rp);
  const same = (A === null && R === null) || (A && R && A.x === R.x && A.y === R.y);
  const isDouble = keyOf(P) === keyOf(Q);
  let dblHtml = "";
  if (isDouble) {
    const dTrace = [];
    const Dp = M.rcbDblA0(toyC, PP, dTrace);
    const Dd = M.toAffine(toyC, Dp);
    dblHtml = `<h3>Algorithm 9 (doubling, a = 0)</h3>${traceTable(dTrace)}<p class="mono">(X : Y : Z) = (${Dp.X} : ${Dp.Y} : ${Dp.Z}) → ${Dd === null ? "𝒪" : `(${Dd.x}, ${Dd.y})`}</p>`;
  }
  $("toy-rcb-title").textContent = "Complete projective, Algorithm 7 (a = 0, b3 = 21)";
  $("toy-affine-trace").innerHTML = traceTable(aTrace) + `<p class="mono">P + Q = ${A === null ? "𝒪" : `(${A.x}, ${A.y})`}</p>`;
  $("toy-rcb-trace").innerHTML =
    `<p class="muted">Inputs: P = (${PP.X} : ${PP.Y} : ${PP.Z}), Q = (${QP.X} : ${QP.Y} : ${QP.Z}). The identity is (0 : 1 : 0).</p>` +
    traceTable(rTrace) +
    `<p class="mono">(X₃ : Y₃ : Z₃) = (${Rp.X} : ${Rp.Y} : ${Rp.Z})</p><p class="muted">${Rp.Z === 0n ? "Z₃ = 0, so the result is 𝒪. No inverse is taken." : `Z₃ ≠ 0, so the affine point is (X₃·Z₃⁻¹, Y₃·Z₃⁻¹) = (${R.x}, ${R.y}).`}</p>` +
    dblHtml;
  let extra = "";
  if (R !== null) {
    const r = R.x % 67n;
    extra = R.x >= 67n
      ? `<p>x<sub>R</sub> = ${R.x} ≥ n, so a signature with this R has r = ${R.x} mod 67 = <strong>${r}</strong>. A verifier that compares x<sub>R</sub> with r directly rejects it.${r === 1n ? " Here r = 1 is also the x-coordinate of G, so a verifier must consider both x = 1 and x = 68." : ""}</p>`
      : `<p>As an ECDSA nonce point, R gives r = x<sub>R</sub> mod 67 = ${r}.</p>`;
  }
  const kp = P === null ? 0 : toy.kOf.get(keyOf(P));
  const kq = Q === null ? 0 : toy.kOf.get(keyOf(Q));
  $("toy-result").innerHTML =
    `<p class="sum-line">${esc(ptLabel(P))} + ${esc(ptLabel(Q))}</p>` +
    `<p class="sum-line">= ${R === null ? "𝒪" : esc(ptLabel(R))}</p>` +
    `<p class="muted">Scalar check: ${kp} + ${kq} ≡ ${(kp + kq) % 67} (mod 67).</p>` +
    `<div class="result-line">${checkMark(same, "the affine result")}</div>` +
    extra;
  const X = (x) => 9 + Number(x) * 1.1;
  const Y = (y) => 95 - Number(y) * 1.1;
  const mark = (pt, cls, lbl) =>
    pt === null
      ? `<rect class="${cls}" x="8.3" y="0.3" width="27.4" height="6.8" rx="1.2"/>`
      : `<circle class="${cls}" cx="${X(pt.x)}" cy="${Y(pt.y)}" r="2"/><text class="sel-label" x="${X(pt.x) + 2.4}" y="${Y(pt.y) - 1.6}" fill="currentColor">${lbl}</text>`;
  document.getElementById("toy-marks").innerHTML = mark(P, "sel-p", "P") + mark(Q, "sel-q", "Q") + mark(R, "sel-r", "R");
  hydrate($("toy-result"));
}

/* ---------- 3. Sign and verify stepper ---------- */
const stepper = { idx: 0, steps: [] };
function allVectors() {
  return [...D.vectors.secp256k1.map((v) => ({ curve: "secp256k1", v })), ...D.vectors.secp256r1.map((v) => ({ curve: "secp256r1", v }))];
}
function renderStepperShell() {
  const vs = allVectors();
  $("vec-select").innerHTML = vs
    .map(({ curve, v }, i) => `<option value="${i}">${curve === "secp256k1" ? "secp256k1" : "P-256"} · ${esc(v.id)}${v.rfc6979_was_high_s ? " · high-S" : ""}</option>`)
    .join("");
  const def = vs.findIndex(({ v }) => v.id === "k1-cip49-tx");
  $("vec-select").value = String(def >= 0 ? def : 0);
  $("vec-select").addEventListener("change", () => buildSteps(true));
  $("step-next").addEventListener("click", () => {
    stepper.idx = Math.min(stepper.idx + 1, stepper.steps.length);
    paintSteps();
  });
  $("step-prev").addEventListener("click", () => {
    stepper.idx = Math.max(stepper.idx - 1, 1);
    paintSteps();
  });
  $("step-all").addEventListener("click", () => {
    stepper.idx = stepper.steps.length;
    paintSteps();
  });
  buildSteps(true);
}
function buildSteps(reset) {
  const { curve, v } = allVectors()[Number($("vec-select").value)];
  const C = curves[curve];
  const name = curve === "secp256k1" ? "secp256k1" : "P-256";
  const d = M.hexToBig(v.priv_hex);
  const Q = M.mul(C, d, C.G);
  const msg = M.asciiToBytes(v.msg_ascii);
  const h1 = M.sha256(msg);
  const h1hex = M.bytesToHex(h1);
  const z = M.hexToBig(h1hex);
  const zr = z >= C.n ? z - C.n : z;
  const tr = [];
  const k = M.rfc6979(C, d, h1, tr);
  const R = M.mul(C, k, C.G);
  const r = M.mod(R.x, C.n);
  const s = M.mod(M.inv(k, C.n) * (z + r * d), C.n);
  const high = s > C.halfN;
  const sLow = high ? C.n - s : s;
  const der = M.encodeDer(r, s);
  const ver = M.verifyCore(C, Q, z, r, sLow);
  const H = (x) => M.bigToHex(x);
  stepper.steps = [
    {
      t: "Frame the message",
      b: `<p>The corpus signs the ASCII message <code>${esc(JSON.stringify(v.msg_ascii))}</code> under <code>Sha256Message</code> framing: the digest is SHA-256 of the message bytes. Profiles that use <code>Transcript</code> framing hash a domain-separated <code>crypto_codec::Transcript</code> instead (ECDSA-018). Under <code>Prehashed32</code> the caller supplies the 32 bytes directly.</p><dl class="kv"><dt>bytes</dt><dd class="hex">${msg.length ? esc(M.bytesToHex(msg)) : "(empty)"}</dd></dl>`,
    },
    {
      t: "Hash with SHA-256",
      b: `<div class="equation">h₁ = SHA-256(message)</div><dl class="kv"><dt>h₁</dt><dd class="hex">${h1hex}</dd></dl><div class="result-line">${checkMark(h1hex === v.sha256_hex, "the pinned sha256_hex")}</div><p>With a 256-bit digest and a 256-bit order, bits2int(h₁) is h₁ itself. bits2octets(h₁) subtracts n once if h₁ ≥ n, which is exact because 2²⁵⁶ &lt; 2n. ${z >= C.n ? "Here h₁ ≥ n, so the subtraction fires." : "Here h₁ &lt; n, so the subtraction does not fire."}</p>`,
    },
    {
      t: "Derive the nonce with RFC 6979 (HMAC-SHA-256)",
      b: `<div class="equation">V = 0x01…01, K = 0x00…00<br>K = HMAC<sub>K</sub>(V ‖ 0x00 ‖ int2octets(d) ‖ bits2octets(h₁)); V = HMAC<sub>K</sub>(V)<br>K = HMAC<sub>K</sub>(V ‖ 0x01 ‖ int2octets(d) ‖ bits2octets(h₁)); V = HMAC<sub>K</sub>(V)<br>repeat: V = HMAC<sub>K</sub>(V); k = bits2int(V); accept if 1 ≤ k &lt; n</div><dl class="kv"><dt>d</dt><dd class="hex">${v.priv_hex}</dd><dt>bits2octets</dt><dd class="hex">${H(zr)}</dd>${tr.map((x) => `<dt>${esc(x.step)}</dt><dd class="hex">${esc(x.note).replace(/\n/g, "<br>")}</dd>`).join("")}<dt>k</dt><dd class="hex">${H(k)}</dd></dl><p class="muted">k is secret in production. It appears here only because d is a published test key.</p>`,
    },
    {
      t: "Compute R = [k]G",
      b: `<p>The lab multiplies with the complete ${C.aIsZero ? "a = 0 formulas (Algorithms 7 and 9)" : "a = −3 formulas (Algorithms 4 and 6)"} on ${name}. Production signing uses a constant-time fixed-window ladder instead (ECDSA-007).</p><dl class="kv"><dt>x<sub>R</sub></dt><dd class="hex">${H(R.x)}</dd><dt>y<sub>R</sub></dt><dd class="hex">${H(R.y)}</dd></dl>`,
    },
    {
      t: "Reduce: r = x_R mod n",
      b: `<dl class="kv"><dt>r</dt><dd class="hex">${H(r)}</dd></dl><div class="result-line">${checkMark(H(r) === v.r_hex, "the pinned r_hex")}</div><p>${R.x >= C.n ? "x_R ≥ n here, so the reduction changes the value." : "x<sub>R</sub> &lt; n here, so r = x<sub>R</sub>. The toy curve shows the case x<sub>R</sub> ≥ n."}</p>`,
    },
    {
      t: "Compute s = k⁻¹ (z + r·d) mod n",
      b: `<dl class="kv"><dt>s</dt><dd class="hex">${H(s)}</dd><dt>DER</dt><dd class="hex">${der}</dd></dl><div class="result-line">${checkMark(H(s) === v.s_rfc6979_hex, "the pinned s_rfc6979_hex")} ${checkMark(der === v.der_rfc6979_hex, "the pinned DER")}</div><p class="muted">OpenSSL 3.6.5 (nonce-type=1) and libgcrypt 1.12.4 (rfc6979) produce this exact (r, s): <code>openssl_gcrypt_exact_match = ${v.openssl_gcrypt_exact_match}</code>.</p>`,
    },
    {
      t: "Normalize to low-S",
      b: `<div class="equation">s ≤ ⌊n/2⌋ ? s : n − s</div><dl class="kv"><dt>⌊n/2⌋</dt><dd class="hex">${H(C.halfN)}</dd><dt>low-S</dt><dd class="hex">${H(sLow)}</dd></dl><div class="result-line">${checkMark(H(sLow) === v.s_low_hex, "the pinned s_low_hex")}</div><p>${high ? "RFC 6979 produced a high s for this vector. <code>StrictLowS</code> profiles release n − s; <code>Rfc6979RawTeaching</code> keeps the raw value so it matches the published answer bit for bit." : "RFC 6979 already produced a low s for this vector, so normalization changes nothing. Pick a vector marked high-S to see it fire."}</p>`,
    },
    {
      t: "Verify: R′ = [u₁]G + [u₂]Q",
      b: `<div class="equation">w = s⁻¹, u₁ = z·w, u₂ = r·w (mod n)<br>R′ = [u₁]G + [u₂]Q ≠ 𝒪, accept iff x<sub>R′</sub> mod n = r</div><dl class="kv"><dt>Q (SEC 1)</dt><dd class="hex">${M.encodeCompressed(C, Q)}</dd><dt>u₁</dt><dd class="hex">${H(ver.u1)}</dd><dt>u₂</dt><dd class="hex">${H(ver.u2)}</dd><dt>x<sub>R′</sub></dt><dd class="hex">${H(ver.R.x)}</dd></dl><div class="result-line">${checkMark(ver.ok, "r: the signature verifies")}</div><p>${high ? "With the low-S value, u₁ and u₂ both change sign, so R′ = −R. Its x-coordinate is the same, which is why both s and n − s verify." : "R′ equals R from step 4."}</p>`,
    },
  ];
  if (reset) stepper.idx = 1;
  paintSteps();
}
function paintSteps() {
  const list = $("step-list");
  list.innerHTML = stepper.steps
    .slice(0, stepper.idx)
    .map((s) => `<li><h3>${esc(s.t).replace("x_R", "x<sub>R</sub>")}</h3>${s.b}</li>`)
    .join("");
  $("step-next").disabled = stepper.idx >= stepper.steps.length;
  $("step-prev").disabled = stepper.idx <= 1;
  hydrate(list);
}

/* ---------- 4. Attacks ---------- */
const reuse = { sigs: null };
function renderAttacks() {
  const tv = D.toy.adversarial_vectors;
  const base = () => [
    { z: BigInt(tv.nonce_reuse_demo.z1), s: BigInt(tv.nonce_reuse_demo.s1), note: "first signature" },
    { z: BigInt(tv.nonce_reuse_demo.z2), s: BigInt(tv.nonce_reuse_demo.s2), note: "second signature" },
  ];
  const trap = () => [
    { z: BigInt(tv.nonce_reuse_demo.z2), s: BigInt(tv.nonce_reuse_demo.s2), note: "signature on z = 41" },
    { z: BigInt(tv.low_s_recovery_trap.z), s: BigInt(tv.low_s_recovery_trap.s_low), note: `signature on z = 6, s normalized ${tv.low_s_recovery_trap.s_raw} → ${tv.low_s_recovery_trap.s_low}` },
  ];
  reuse.sigs = base();
  const paint = () => {
    const r = BigInt(tv.nonce_reuse_demo.r);
    const [a, b] = reuse.sigs;
    $("reuse-inputs").innerHTML = reuse.sigs.map((x) => `<div class="sig-card"><span>${esc(x.note)}</span>(r, s) = (${r}, ${x.s}), z = ${x.z}</div>`).join("");
    const withPm = $("reuse-pm").checked;
    const outs = M.nonceReuseRecover(toyC, r, a.z, a.s, b.z, b.s, withPm);
    const Q = { x: BigInt(D.toy.adversarial_vectors.nonce_reuse_demo.q[0]), y: BigInt(D.toy.adversarial_vectors.nonce_reuse_demo.q[1]) };
    const rows = outs
      .map((o) => {
        const Rk = M.mul(toyC, o.k, toyC.G);
        const rk = Rk === null ? null : Rk.x % 67n;
        const Qd = M.mul(toyC, o.d, toyC.G);
        const good = rk === r && Qd && Qd.x === Q.x && Qd.y === Q.y;
        return `<div class="equation">${withPm ? `s₂ → ${o.sign > 0n ? "+" : "−"}s₂ = ${o.s2}<br>` : ""}k = (z₁ − z₂)·(s₁ − s₂)⁻¹ = (${a.z} − ${b.z})·(${a.s} − ${o.s2})⁻¹ mod 67 = <strong>${o.k}</strong><br>d = (s₁·k − z₁)·r⁻¹ = (${a.s}·${o.k} − ${a.z})·${r}⁻¹ mod 67 = <strong>${o.d}</strong></div><div class="result-line"><span class="verdict ${good ? "verdict-ok" : "verdict-bad"}">${good ? `[${o.d}]G = (35, 71) = Q: key recovered` : `[k]G gives r = ${rk}, not ${r}: wrong k`}</span></div>`;
      })
      .join("");
    $("reuse-out").innerHTML = rows;
  };
  $("reuse-trap").addEventListener("change", (e) => {
    reuse.sigs = e.target.checked ? trap() : base();
    $("reuse-pm").disabled = !e.target.checked;
    if (!e.target.checked) $("reuse-pm").checked = false;
    paint();
  });
  $("reuse-pm").addEventListener("change", paint);
  reuse.paint = paint;
  reuse.base = base;
  paint();

  // Custody replay with mutant M1
  const paintCustody = () => {
    const m1 = $("m1-toggle").checked;
    const fullKey = D.custody.reservation_key;
    const key = m1 ? fullKey.filter((f) => f !== "digest_mod_n") : fullKey;
    const nr = tv.nonce_reuse_demo;
    const log = [];
    log.push(`Request A: sign z = ${nr.z1}. reserve(${key.join(", ")}) creates reservation ρ₁ = (…, ${m1 ? "" : `${nr.z1}, `}0).`);
    log.push(`derive_k → k = ${nr.k}; sign_core → (r, s) = (${nr.r}, ${nr.s1}); self_verify passes; record; release.`);
    if (!m1) {
      log.push(`Request B: sign z = ${nr.z2}. reserve creates ρ₂ = (…, ${nr.z2}, 0), a different reservation, and derive_k runs for the new digest.`);
      log.push(`Invariant <code>invSingleDigestPerNonce</code> holds: each nonce is bound to one digest mod n.`);
    } else {
      log.push(`Request B: sign z = ${nr.z2}. reserve finds ρ₁, because its key no longer carries the digest, and hands back k = ${nr.k}.`);
      log.push(`sign_core → (r, s) = (${nr.r}, ${nr.s2}); self_verify passes, because the signature is valid; record; release.`);
      log.push(`<strong class="bad-text">Invariant <code>invSingleDigestPerNonce</code> fails:</strong> k = ${nr.k} is bound to z = ${nr.z1} and z = ${nr.z2}. Both signatures share r = ${nr.r}.`);
    }
    $("custody-out").innerHTML =
      `<ul class="custody-steps">${D.custody.pipeline.map((p) => `<li class="${m1 && p === "reserve" ? "hit" : ""}">${esc(p)}</li>`).join("")}</ul>` +
      `<p class="mono">key = (${key.join(", ")})</p>` +
      `<ol class="custody-log">${log.map((l) => `<li>${l}</li>`).join("")}</ol>` +
      (m1 ? `<button type="button" class="btn btn-secondary btn-sm" id="m1-to-reuse">Recover the key from these two signatures</button>` : "") +
      `<p class="muted">This is a replay of the invariant on the toy curve, written in JavaScript. The model itself is <code>${esc(D.custody.model_path)}</code> with mutants M1–M8. Model-check receipt: ${D.custody.model_receipt ? `<span class="hex">${esc(D.custody.model_receipt)}</span>` : "none recorded"}.</p>` +
      `<details><summary>All eight mutants</summary><ul>${D.custody.mutants.map((x) => `<li><strong>${x.id}</strong>: ${esc(x.breaks)} → breaks ${esc(x.invariant)}</li>`).join("")}</ul></details>`;
    const btn = $("m1-to-reuse");
    if (btn)
      btn.addEventListener("click", () => {
        $("reuse-trap").checked = false;
        $("reuse-pm").checked = false;
        $("reuse-pm").disabled = true;
        reuse.sigs = reuse.base();
        reuse.paint();
        $("reuse-panel").scrollIntoView({ behavior: "smooth", block: "start" });
      });
  };
  $("m1-toggle").addEventListener("change", paintCustody);
  paintCustody();

  // Prehashed forgery
  const randScalar = (n) => {
    const b = new Uint8Array(40);
    crypto.getRandomValues(b);
    return (M.hexToBig(M.bytesToHex(b)) % (n - 1n)) + 1n;
  };
  const setRandom = () => {
    const n = $("forge-curve").value === "toy" ? 67n : curves.secp256k1.n;
    $("forge-a").value = String(randScalar(n));
    $("forge-b").value = String(randScalar(n));
  };
  const forge = () => {
    const isToy = $("forge-curve").value === "toy";
    const C = isToy ? toyC : curves.secp256k1;
    const out = $("forge-out");
    let a, b;
    try {
      a = BigInt($("forge-a").value.trim());
      b = BigInt($("forge-b").value.trim());
    } catch (_) {
      out.innerHTML = `<p class="bad-text">a and b must be decimal integers.</p>`;
      return;
    }
    let Q, qLabel;
    if (isToy) {
      Q = { x: 35n, y: 71n };
      qLabel = "[23]G = (35, 71)";
    } else {
      const v = D.vectors.secp256k1.find((x) => x.id === "k1-cip49-tx");
      Q = M.decodePubkey(C, M.hexToBytes(v.pub_compressed_hex)).Q;
      qLabel = `${v.pub_compressed_hex} (corpus key k1-cip49-tx)`;
    }
    const f = M.prehashForge(C, Q, a, b);
    if (f.err) {
      out.innerHTML = `<p class="bad-text">${esc(f.err)}</p>`;
      return;
    }
    const H = (x) => (isToy ? String(x) : M.bigToHex(x));
    let verdict;
    let sOut = f.s;
    if (isToy) {
      const v = M.verifyCore(C, Q, f.z, f.r, f.s);
      verdict = `<span class="verdict ${v.ok ? "verdict-ok" : "verdict-bad"}">verify_core: ${v.ok ? "valid" : "invalid"}</span>`;
    } else {
      if (f.s > C.halfN) sOut = C.n - f.s;
      const res = window.SELUNE_ECDSA_ENGINE.verify("Secp256k1Cip49", { pubHex: M.encodeCompressed(C, Q), digestHex: M.bigToHex(f.z), sigHex: M.bigToHex(f.r) + M.bigToHex(sOut) });
      verdict = `<span class="verdict ${res.accept ? "verdict-ok" : "verdict-bad"}">Secp256k1Cip49: ${esc(res.outcome)}${res.code ? `(${esc(res.code)})` : ""}</span> <span class="muted">via ${esc(window.SELUNE_ECDSA_ENGINE.name)}</span>`;
    }
    out.innerHTML = `<dl class="kv"><dt>Q</dt><dd class="hex">${esc(qLabel)}</dd><dt>R</dt><dd class="hex">x = ${H(f.R.x)}</dd><dt>z (prehash)</dt><dd class="hex">${H(f.z)}</dd><dt>r</dt><dd class="hex">${H(f.r)}</dd><dt>s</dt><dd class="hex">${H(sOut)}${sOut !== f.s ? " (n − s, low-S)" : ""}</dd></dl><div class="result-line">${verdict}</div><p class="muted">u₁ = z·s⁻¹ = a and u₂ = r·s⁻¹ = b, so the verifier rebuilds exactly R = [a]G + [b]Q. ${sOut !== f.s ? "Replacing s by n − s negates both, giving −R with the same x-coordinate, so the low-S form verifies too." : ""}</p>`;
  };
  $("forge-curve").addEventListener("change", () => {
    setRandom();
    forge();
  });
  $("forge-random").addEventListener("click", () => {
    setRandom();
    forge();
  });
  $("forge-go").addEventListener("click", forge);
  $("forge-curve").value = "toy";
  $("forge-a").value = "5";
  $("forge-b").value = "7";
  forge();
}

/* ---------- 5. Malleability ---------- */
const MALL_PROFILES = ["Secp256k1Cip49", "Secp256k1BitcoinDer", "Secp256k1Der", "P256FipsCustody"];
const MUTATIONS = [
  ["none", "Original"],
  ["highS", "Flip s → n − s"],
  ["pad", "Prepend redundant 0x00"],
  ["twist", "Push key off curve / twist"],
  ["hybrid", "Hybrid 0x06 prefix"],
  ["largeX", "Load an x_R ≥ n vector"],
];
const mall = { mutation: "none", show: "Secp256k1Cip49" };
function baseInput(pid) {
  const rule = M.PROFILE_RULES[pid];
  const C = curves[rule.curve];
  const v = rule.curve === "secp256k1" ? D.vectors.secp256k1.find((x) => x.id === "k1-cip49-tx") : D.vectors.secp256r1.find((x) => x.id === "p256-fips-custody");
  const r = M.hexToBig(v.r_hex);
  const s = M.hexToBig(v.s_low_hex);
  const pubHex = rule.pubCompressedOnly ? v.pub_compressed_hex : v.pub_uncompressed_hex;
  const sigHex = rule.enc === "P1363" ? v.r_hex + v.s_low_hex : M.encodeDer(r, s);
  return { C, v, r, s, rule, input: { pubHex, digestHex: v.sha256_hex, sigHex }, label: v.id };
}
function encodeSig(rule, r, s, padR) {
  if (rule.enc === "P1363") return M.bigToHex(r) + M.bigToHex(s);
  if (!padR) return M.encodeDer(r, s);
  const der = M.encodeDer(r, s);
  // Insert one 0x00 at the start of r's integer body and fix both lengths.
  const rLen = parseInt(der.slice(6, 8), 16);
  const rBody = "00" + der.slice(8, 8 + rLen * 2);
  const rest = der.slice(8 + rLen * 2);
  const body = "02" + (rLen + 1).toString(16).padStart(2, "0") + rBody + rest;
  return "30" + (body.length / 2).toString(16).padStart(2, "0") + body;
}
function mutate(pid, mut) {
  const b = baseInput(pid);
  const { C, rule } = b;
  const inp = { ...b.input };
  let note = `Corpus vector ${b.label}, low-S, ${rule.enc}.`;
  if (mut === "highS") {
    inp.sigHex = encodeSig(rule, b.r, C.n - b.s);
    note = "s replaced by n − s. The equation still holds (Lean L2); only the admission policy differs.";
  } else if (mut === "pad") {
    if (rule.enc === "P1363") {
      inp.sigHex = "00" + inp.sigHex;
      note = "A P1363 signature has no integer framing, so the extra 0x00 makes it 65 bytes.";
    } else {
      inp.sigHex = encodeSig(rule, b.r, b.s, true);
      note = "r is DER-encoded with an unnecessary leading 0x00 byte (BIP-66 forbids it).";
    }
  } else if (mut === "twist") {
    const pub = M.hexToBytes(inp.pubHex);
    if (pub[0] === 0x04) {
      const y = M.hexToBig(inp.pubHex.slice(66));
      inp.pubHex = inp.pubHex.slice(0, 66) + M.bigToHex(M.mod(y + 1n, C.p));
      note = "y replaced by y + 1, so the point leaves the curve.";
    } else {
      let x = M.hexToBig(inp.pubHex.slice(2));
      for (;;) {
        x = M.mod(x + 1n, C.p);
        const alpha = M.mod(x * x * x + C.a * x + C.b, C.p);
        const y = M.powmod(alpha, (C.p + 1n) >> 2n, C.p);
        if ((y * y) % C.p !== alpha) break;
      }
      inp.pubHex = inp.pubHex.slice(0, 2) + M.bigToHex(x);
      note = "x moved to the next value whose x³ + 7 is not a square mod p: a point on the quadratic twist.";
    }
  } else if (mut === "hybrid") {
    const dk = M.decodePubkey(C, M.hexToBytes(inp.pubHex));
    const Q = dk.Q;
    inp.pubHex = (Q.y & 1n ? "07" : "06") + M.bigToHex(Q.x) + M.bigToHex(Q.y);
    note = "The key is re-encoded with the SEC 1 hybrid prefix (0x06 or 0x07 by parity).";
  } else if (mut === "largeX") {
    const want = rule.curve === "secp256r1" ? { curve: "secp256r1", enc: "DER" } : { curve: "secp256k1", enc: rule.enc };
    const w = D.wycheproof.large_x_vectors.find((x) => x.curve === want.curve && x.encoding === want.enc);
    const digest = M.bytesToHex(M.sha256(M.hexToBytes(w.msg_hex)));
    let pubHex = w.pub_uncompressed_hex;
    if (rule.pubCompressedOnly) pubHex = M.encodeCompressed(C, M.decodePubkey(C, M.hexToBytes(pubHex)).Q);
    inp.pubHex = pubHex;
    inp.digestHex = digest;
    inp.sigHex = w.sig_hex;
    note = `Wycheproof ${w.file} tcId ${w.tcId} (“${w.comment}”, ${w.result}). x_R ≥ n, so only the mod-n reduction makes it verify. Its s is n − 3, which is high.`;
  }
  return { input: inp, note };
}
function outcomeHtml(pid, res) {
  const rule = M.PROFILE_RULES[pid];
  let cls = res.accept ? "verdict-ok" : res.outcome === "MalformedInputError" ? "verdict-err" : "verdict-bad";
  let txt = res.outcome + (res.code && rule.cip49 ? `(${res.code})` : "");
  let plutus = "";
  if (rule.cip49) plutus = res.accept ? " · Plutus True" : res.outcome === "MalformedInputError" ? " · Plutus builtin error" : " · Plutus False";
  return `<span class="verdict ${cls}">${esc(txt)}</span><span class="muted">${plutus}</span>`;
}
function renderMalleability() {
  $("mutations").innerHTML = MUTATIONS.map(([id, l]) => `<button type="button" class="chip" data-mut="${id}" aria-pressed="${id === mall.mutation}">${esc(l).replace("x_R", "x<sub>R</sub>")}</button>`).join("");
  $("mutations").addEventListener("click", (e) => {
    const b = e.target.closest("[data-mut]");
    if (!b) return;
    mall.mutation = b.dataset.mut;
    $("mutations").querySelectorAll("[data-mut]").forEach((x) => x.setAttribute("aria-pressed", String(x === b)));
    paintMall();
  });
  $("naive-compare").addEventListener("change", paintMall);
  $("mall-table").addEventListener("click", (e) => {
    const b = e.target.closest("[data-show]");
    if (b) {
      mall.show = b.dataset.show;
      paintMall();
    }
  });
  paintEngine();
  paintMall();
}
function paintEngine() {
  $("engine-card").innerHTML = `<span class="engine-badge ${ENGINE_STATE.live ? "engine-live" : "engine-pending"}"><span class="icon" data-icon="${ENGINE_STATE.live ? "check" : "layers"}"></span>${esc(ENGINE_STATE.label)}</span><p>${ENGINE_STATE.detail}</p>`;
  hydrate($("engine-card"));
}
function paintMall() {
  const naive = $("naive-compare").checked;
  const eng = window.SELUNE_ECDSA_ENGINE;
  const rowsData = MALL_PROFILES.map((pid) => {
    const { input, note } = mutate(pid, mall.mutation);
    const res = eng.verify(pid, input, { naiveCompare: naive });
    return { pid, input, note, res };
  });
  const prof = (pid) => D.profiles.find((p) => p.Profile === "`" + pid + "`");
  $("mall-table").innerHTML =
    `<thead><tr><th>Profile</th><th>Encoding</th><th>Low-S policy</th><th>Outcome</th><th>Code</th><th>Reason</th></tr></thead><tbody>` +
    rowsData
      .map(({ pid, res }) => {
        const p = prof(pid);
        return `<tr><td><button type="button" class="chip" data-show="${pid}" aria-pressed="${pid === mall.show}"><code>${pid}</code></button></td><td>${inlineMd(p.Encoding)}</td><td>${inlineMd(p["Low-S Policy"])}</td><td>${outcomeHtml(pid, res)}</td><td>${res.code ? `<code>${esc(res.code)}</code>` : '<span class="muted">—</span>'}</td><td>${inlineMd(res.reason || "")}</td></tr>`;
      })
      .join("") +
    `</tbody>`;
  const sel = rowsData.find((x) => x.pid === mall.show);
  $("mall-bytes").innerHTML = `<h3>Bytes for <code>${sel.pid}</code></h3><p>${esc(sel.note).replace("x_R", "x<sub>R</sub>")}</p><dl class="kv"><dt>public key</dt><dd>${sel.input.pubHex}</dd><dt>digest</dt><dd>${sel.input.digestHex}</dd><dt>signature</dt><dd>${sel.input.sigHex}</dd></dl><p class="muted">${naive ? "The naive-compare mutant runs on the JavaScript reference adapter. " : ""}A dash in the Code column means profile-matrix.md names no stable sub-code for that rejection; the MoonBit engine assigns it.</p>`;
}

/* ---------- 6. Assurance split ---------- */
const EV_WORDS = ["proved", "passed", "failed", "disproved", "counterexample", "timeout", "unknown", "unsupported", "cancelled", "tool-error"];
function renderSplit() {
  $("assume-grid").innerHTML = D.assumptions
    .map((a) => `<article class="assume-card"><span class="aid">${a.id}</span><h4>${esc(a.name)}</h4><p>${inlineMd(a.text)}</p><span class="lane-tag">NonUpgradableEvidence</span></article>`)
    .join("");
  $("unsupported-grid").innerHTML =
    D.unsupported.map((u) => `<div class="unsupported-item"><span>${esc(u.claim)}</span><span>${verdictHtml(u.status)} <span class="src">${esc(u.source)}</span></span></div>`).join("") +
    D.out_of_scope.map((o) => `<div class="unsupported-item"><span>${inlineMd(o.text)}</span><span class="src">${esc(o.id)}</span></div>`).join("");
  $("ev-legend").innerHTML = EV_WORDS.map((w) => `<span class="${EV_CLASS(w)}">${w}</span>`).join("");

  const claims = [...D.clauses.map((c) => ({ id: c.id, title: c.title, lane: c.lane })), ...D.assumptions.map((a) => ({ id: a.id, title: a.name, lane: "NonUpgradableEvidence" }))];
  $("split-clause").innerHTML = claims.map((c, i) => `<option value="${i}">${esc(c.id)} · ${esc(c.title.replace(/`/g, ""))}</option>`).join("");
  const answers = new Array(D.lanes.length).fill(null);
  const paintQ = () => {
    const firstYes = answers.indexOf(true);
    $("split-questions").innerHTML = D.lanes
      .map(
        (l, i) =>
          `<li class="${firstYes === i ? "chosen" : firstYes >= 0 && i > firstYes ? "skipped" : ""}"><span>${esc(l.q)}</span><span class="yn"><button type="button" class="chip" data-q="${i}" data-a="1" aria-pressed="${answers[i] === true}">Yes</button><button type="button" class="chip" data-q="${i}" data-a="0" aria-pressed="${answers[i] === false}">No</button></span></li>`
      )
      .join("");
    const claim = claims[Number($("split-clause").value)];
    let html = `<p><strong>${esc(claim.id)}</strong> sits in the proposed split under <span class="lane-tag">${esc(claim.lane)}</span>.</p>`;
    if (firstYes >= 0) {
      const lane = D.lanes[firstYes].id;
      html += `<p>Your answers route it to <span class="lane-tag">${esc(lane)}</span>. ${lane === claim.lane ? '<span class="ok-text">Same lane.</span>' : '<span class="bad-text">A different lane. One claim closes in exactly one lane, so one of the two routings is wrong.</span>'}</p>`;
    } else {
      html += `<p class="muted">Answer from the top. The first yes decides the lane.</p>`;
    }
    html += `<button type="button" class="btn btn-secondary btn-sm" id="split-auto">Answer as the proposed split does</button>`;
    $("split-result").innerHTML = html;
    $("split-auto").addEventListener("click", () => {
      const li = D.lanes.findIndex((l) => l.id === claim.lane);
      answers.fill(null);
      for (let i = 0; i < li; i++) answers[i] = false;
      answers[li] = true;
      paintQ();
    });
  };
  $("split-questions").addEventListener("click", (e) => {
    const b = e.target.closest("[data-q]");
    if (!b) return;
    answers[Number(b.dataset.q)] = b.dataset.a === "1";
    paintQ();
  });
  $("split-clause").addEventListener("change", () => {
    answers.fill(null);
    paintQ();
  });
  paintQ();

  const unsupportedRows = D.unsupported.map((u) => `<tr><td>${esc(u.source)}</td><td>${esc(u.claim)}</td><td>—</td><td>${verdictHtml(u.status)}</td></tr>`).join("");
  $("ledger-table").innerHTML =
    `<thead><tr><th>Row</th><th>Claim</th><th>Primary lane</th><th>Verdict</th></tr></thead><tbody>` +
    D.assumptions.map((a) => `<tr><td><code>${a.id}</code></td><td>${esc(a.name)}</td><td><span class="lane-tag">NonUpgradableEvidence</span></td><td><span class="muted">never upgraded</span></td></tr>`).join("") +
    unsupportedRows +
    D.clauses.map((c) => `<tr><td><code>${c.id}</code></td><td>${inlineMd(c.title)}</td><td><span class="lane-tag">${esc(c.lane)}</span></td><td>${verdictHtml(c.verdict)}</td></tr>`).join("") +
    `</tbody>`;
}

/* ---------- 7. Oracles and targets ---------- */
function renderOracles() {
  const all = allVectors();
  const exact = all.filter(({ v }) => v.openssl_gcrypt_exact_match === true).length;
  const nettle = D.vectors.secp256r1.filter((v) => v.nettle_verify === true).length;
  $("oracle-cards").innerHTML = [
    ["OpenSSL", D.oracles.openssl, `Signs every corpus vector with deterministic nonces (nonce-type=1). Its (r, s) equals libgcrypt's on ${exact} of ${all.length} vectors.`],
    ["libgcrypt", D.oracles.libgcrypt, "Signs with the rfc6979 flag. It is the second independent signer for every secp256k1 vector, since RFC 6979 publishes no secp256k1 test vectors."],
    ["Nettle / Hogweed", `${D.oracles.nettle_major}.${D.oracles.nettle_minor}`, `Verifies the P-256 vectors. It accepts ${nettle} of ${D.vectors.secp256r1.length}.`],
  ]
    .map(([n, ver, t]) => `<article class="panel"><h3>${esc(n)}</h3><p class="mono">${esc(ver)}</p><p>${esc(t)}</p></article>`)
    .join("");
  const dv = (x) => (x < 0 ? '<span class="muted">not run</span>' : esc(String(x)));
  $("divergence-table").innerHTML =
    `<thead><tr><th>Curve</th><th>High-S vectors</th><th>OpenSSL accepts</th><th>Nettle accepts</th><th>Selûne under StrictLowS</th></tr></thead><tbody>` +
    [["secp256k1", D.divergence.secp256k1], ["P-256", D.divergence.secp256r1]]
      .map(([c, d]) => `<tr><td>${c}</td><td>${d.vectors_checked}</td><td>${dv(d.openssl_accepts_high_s)} of ${d.vectors_checked}</td><td>${d.nettle_accepts_high_s < 0 ? dv(-1) : `${dv(d.nettle_accepts_high_s)} of ${d.vectors_checked}`}</td><td>${d.selune_strict_low_s_rejects_high_s ? "rejects every one" : "accepts"}</td></tr>`)
      .join("") +
    `</tbody>`;
  const byFile = new Map(D.wycheproof.files.map((f) => [f.name, f]));
  $("wy-table").innerHTML =
    `<thead><tr><th>File</th><th>Tests</th><th>SHA-256</th><th>Profile</th><th>Expect accept when</th></tr></thead><tbody>` +
    D.wycheproof.adjudication
      .map((a) => {
        const f = byFile.get(a.file);
        return `<tr><td><code>${esc(a.file)}</code></td><td>${fmtInt(f.tests)}</td><td><span class="mono" title="${f.sha256}">${short(f.sha256, 8)}</span></td><td><code>${esc(a.profile)}</code></td><td><code>${esc(a.rule)}</code></td></tr>`;
      })
      .join("") +
    `<tr><td><strong>Total</strong></td><td><strong>${fmtInt(D.wycheproof.total_tests)}</strong></td><td colspan="3"><span class="mono">commit ${esc(D.wycheproof.commit)}</span>. Every test is <code>valid</code> or <code>invalid</code>; none is <code>acceptable</code>.</td></tr></tbody>`;
  const tg = ["native", "wasm", "wasm-gc", "js"];
  const sup = '<span class="badge badge-core">Supported</span>';
  $("target-table").innerHTML =
    `<thead><tr><th>Operation</th>${tg.map((t) => `<th>${t}</th>`).join("")}</tr></thead><tbody>` +
    `<tr><td>Verify (secp256k1, P-256)</td>${tg.map(() => `<td>${sup}</td>`).join("")}</tr>` +
    `<tr><td>Sign (secp256k1, P-256)</td><td>${sup} <span class="muted">gated by the CT receipt</span></td>${tg.slice(1).map(() => `<td>${verdictHtml("unsupported")}</td>`).join("")}</tr>` +
    `<tr><td>Four-target replay receipt</td><td colspan="4">${D.live_receipts.four_target_replay ? `<span class="hex">${esc(D.live_receipts.four_target_replay)}</span>` : '<span class="muted">no receipt recorded</span>'}</td></tr></tbody>`;
  $("corpus-table").innerHTML =
    `<thead><tr><th>Vector</th><th>Curve</th><th>Message</th><th>RFC 6979 s</th><th>OpenSSL = libgcrypt</th><th>Nettle verify</th></tr></thead><tbody>` +
    all
      .map(({ curve, v }) => `<tr><td><code>${esc(v.id)}</code></td><td>${curve === "secp256k1" ? "secp256k1" : "P-256"}</td><td><code>${esc(JSON.stringify(v.msg_ascii))}</code></td><td>${v.rfc6979_was_high_s ? "high" : "low"}</td><td>${v.openssl_gcrypt_exact_match ? "exact" : "differs"}</td><td>${v.nettle_verify === null ? '<span class="muted">not run</span>' : v.nettle_verify ? "accepts" : "rejects"}</td></tr>`)
      .join("") +
    `</tbody>`;
  const cap = document.createElement("p");
  cap.className = "muted";
  cap.innerHTML = `Corpus SHA-256 <span class="hex">${esc(D.corpus.sha256)}</span>`;
  $("corpus-table").parentElement.after(cap);
}

/* ---------- 8. CT and Q&A ---------- */
function renderCt() {
  const ct = D.ct_receipt;
  const tree = (rows) => `<ul>${rows.map((f) => `<li>${esc(f.field)} <span class="t">: ${esc(f.type)}</span></li>`).join("")}</ul>`;
  const sub = { tuple: ct.tuple, branch_trace: ct.branch_trace, operand_check: ct.operand_check, timing: ct.timing };
  const t = ct.gate_policy.max_allowed_abs_t_milli / 1000;
  $("ct-grid").innerHTML =
    `<article class="panel"><h3><code>ConstantTimeEvidenceReceipt</code></h3><ul class="ct-tree">${ct.receipt
      .map((f) => `<li>${esc(f.field)} <span class="t">: ${esc(f.type)}</span>${sub[f.field] ? tree(sub[f.field]) : ""}</li>`)
      .join("")}</ul><p class="muted">From <code>${esc(ct.source)}</code>. Timing statistics are fixed-point integers in milli-units, so the verdict is the same bytes on every target.</p></article>` +
    `<article class="panel"><h3>Gate policy</h3><dl class="kv"><dt>clean |t|</dt><dd>&lt; ${t.toFixed(3)}</dd><dt>leaky control |t|</dt><dd>≥ ${t.toFixed(3)}, or the receipt is refused</dd><dt>samples</dt><dd>≥ ${fmtInt(ct.gate_policy.min_samples)} fixed-vs-random</dd><dt>tiers</dt><dd>${ct.tiers.map((x) => `<code>${esc(x)}</code>`).join(" · ")}</dd><dt>host</dt><dd>${esc(ct.host)}</dd><dt>symbols</dt><dd>${ct.covered_symbols.map((x) => `<code>${esc(x)}</code>`).join(", ")}</dd><dt>ECDSA receipt</dt><dd>${ct.live_receipt ? `<span class="hex">${esc(ct.live_receipt)}</span>` : '<span class="muted">none recorded</span>'}</dd></dl><p>Branch-free source alone is <code>StaticSourceOnly</code> and never passes. Only <code>TargetVerified</code> does. Changing the source digest, build flags, toolchain, target or binary digest voids the receipt.</p><details><summary>Rejection reasons</summary><ul>${ct.rejection_reasons.map((x) => `<li><code>${esc(x)}</code></li>`).join("")}</ul></details></article>`;

  $("qa-preamble").innerHTML = blockMd(D.qa.preamble);
  const roles = [["all", "All roles"], ["Formal Methods", "Formal Methods"], ["Cryptographer", "Cryptographer"], ["Algebraist", "Algebraist"]];
  let role = "all";
  $("qa-roles").innerHTML = roles.map(([id, l]) => `<button type="button" class="chip" data-role="${id}" aria-pressed="${id === "all"}">${esc(l)}</button>`).join("");
  const paint = () => {
    const q = $("qa-search").value.trim().toLowerCase();
    const items = D.qa.items.filter((it) => (role === "all" || it.role === role) && (!q || JSON.stringify(it).toLowerCase().includes(q)));
    $("qa-list").innerHTML = items.length
      ? items
          .map(
            (it, i) =>
              `<details class="qa-item"${i === 0 ? " open" : ""}><summary><span class="qid">${esc(it.ids)}</span><span class="qtitle">${inlineMd(it.title)}</span><span class="badge">${esc(it.role)} · ${esc(it.seat)}</span></summary><div class="qa-body">${
                it.question ? `<h4>Question</h4>${blockMd(it.question)}` : ""
              }${it.why ? `<h4>Why it matters</h4>${blockMd(it.why)}` : ""}<h4>Resolution locked before G3</h4>${blockMd(it.resolution)}</div></details>`
          )
          .join("")
      : `<p class="muted">No question matches.</p>`;
  };
  $("qa-roles").addEventListener("click", (e) => {
    const b = e.target.closest("[data-role]");
    if (!b) return;
    role = b.dataset.role;
    $("qa-roles").querySelectorAll("[data-role]").forEach((x) => x.setAttribute("aria-pressed", String(x === b)));
    paint();
  });
  $("qa-search").addEventListener("input", paint);
  paint();
}

/* ---------- Boot ---------- */
async function boot() {
  try {
    site = await import("../js/site.js");
  } catch (_) {
    site = null;
  }
  try {
    const res = await fetch(new URL("data/lab-data.json", import.meta.url));
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    D = await res.json();
  } catch (e) {
    const el = $("lab-load-error");
    el.hidden = false;
    el.textContent = `The lab data did not load (${e.message}). Serve the site folder over HTTP and reload.`;
    return;
  }
  curves = { secp256k1: M.makeCurve("secp256k1", D.curves.secp256k1), secp256r1: M.makeCurve("secp256r1", D.curves.secp256r1) };
  await loadEngine();
  initTabs();
  renderHero();
  renderWorkflow();
  renderToy();
  renderStepperShell();
  renderAttacks();
  renderMalleability();
  renderSplit();
  renderOracles();
  renderCt();
  hydrate(document);
}

if (typeof document !== "undefined") {
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", boot);
  else boot();
}
