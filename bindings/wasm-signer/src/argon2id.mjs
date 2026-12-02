// RFC 9106 Argon2id (version 0x13) zero-dependency pure-ESM implementation
// with pinned Selune v0.3.1 parameters (64 MiB, 3 passes, 4 lanes, 128-bit salt, 256-bit output)
// and fail-closed parameter bounds validation (WASM-SIGN-008).

import { ErrorCode, SigningError, toUint8Array, zeroAndVerifyBuffer } from "./types.mjs";

export const PINNED_ARGON2ID_PARAMS = Object.freeze({
  memoryKiB: 65536, // 64 MiB
  passes: 3,
  lanes: 4,
  saltBytes: 16,
  keyBytes: 32,
  version: 0x13,
  type: 2, // Argon2id
});

export const MAX_ARGON2ID_MEMORY_KIB = 65536;
export const MAX_ARGON2ID_PASSES = 3;
export const MAX_ARGON2ID_LANES = 4;

export function validateArgon2idParams(params, options = {}) {
  const allowTestReduced = Boolean(options.allowTestReduced);
  if (!params || typeof params !== "object") {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Missing Argon2id parameters");
  }
  const { memoryKiB, passes, lanes, saltBytes = 16, keyBytes = 32 } = params;
  if (
    !Number.isSafeInteger(memoryKiB) ||
    !Number.isSafeInteger(passes) ||
    !Number.isSafeInteger(lanes) ||
    !Number.isSafeInteger(saltBytes) ||
    !Number.isSafeInteger(keyBytes)
  ) {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Non-integer Argon2id parameters");
  }
  if (saltBytes !== 16 || keyBytes !== 32) {
    throw new SigningError(
      ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
      `Argon2id requires 16-byte salt and 32-byte output, got salt=${saltBytes}, key=${keyBytes}`
    );
  }
  if (
    memoryKiB > MAX_ARGON2ID_MEMORY_KIB ||
    passes > MAX_ARGON2ID_PASSES ||
    lanes > MAX_ARGON2ID_LANES ||
    lanes < 1 ||
    passes < 1 ||
    memoryKiB < 8 * lanes
  ) {
    throw new SigningError(
      ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
      `Argon2id parameters out of admitted bounds: m=${memoryKiB} KiB, t=${passes}, p=${lanes}`
    );
  }
  if (!allowTestReduced) {
    if (
      memoryKiB !== PINNED_ARGON2ID_PARAMS.memoryKiB ||
      passes !== PINNED_ARGON2ID_PARAMS.passes ||
      lanes !== PINNED_ARGON2ID_PARAMS.lanes
    ) {
      throw new SigningError(
        ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
        `Production Argon2id requires pinned (65536 KiB, 3 passes, 4 lanes), got (${memoryKiB}, ${passes}, ${lanes})`
      );
    }
  }
  return Object.freeze({ memoryKiB, passes, lanes, saltBytes, keyBytes });
}

// ==================== BLAKE2b (RFC 7693) ====================

const B2B_IV = new Uint32Array([
  0xf3bcc908, 0x6a09e667, 0x84caa73b, 0xbb67ae85,
  0xfe94f82b, 0x3c6ef372, 0x5f1d36f1, 0xa54ff53a,
  0xade682d1, 0x510e527f, 0x2b3e6c1f, 0x9b05688c,
  0xfb41bd6b, 0x1f83d9ab, 0x137e2179, 0x5be0cd19,
]);

const B2B_SIGMA = new Uint8Array([
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
  14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3,
  11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4,
  7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8,
  9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13,
  2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9,
  12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11,
  13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10,
  6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5,
  10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0,
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
  14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3,
]);

function b2bG(v, m, a, b, c, d, ix, iy) {
  let al = v[a * 2], ah = v[a * 2 + 1];
  let bl = v[b * 2], bh = v[b * 2 + 1];
  let cl = v[c * 2], ch = v[c * 2 + 1];
  let dl = v[d * 2], dh = v[d * 2 + 1];
  const xl = m[ix * 2], xh = m[ix * 2 + 1];
  const yl = m[iy * 2], yh = m[iy * 2 + 1];

  // a = a + b + x
  let l = (al + bl) >>> 0;
  let carry = l < al ? 1 : 0;
  let h = (ah + bh + carry) >>> 0;
  al = (l + xl) >>> 0;
  carry = al < l ? 1 : 0;
  ah = (h + xh + carry) >>> 0;

  // d = rotr64(d ^ a, 32)
  let tl = dl ^ al;
  let th = dh ^ ah;
  dl = th;
  dh = tl;

  // c = c + d
  l = (cl + dl) >>> 0;
  carry = l < cl ? 1 : 0;
  cl = l;
  ch = (ch + dh + carry) >>> 0;

  // b = rotr64(b ^ c, 24)
  tl = bl ^ cl;
  th = bh ^ ch;
  bl = ((tl >>> 24) | (th << 8)) >>> 0;
  bh = ((th >>> 24) | (tl << 8)) >>> 0;

  // a = a + b + y
  l = (al + bl) >>> 0;
  carry = l < al ? 1 : 0;
  h = (ah + bh + carry) >>> 0;
  al = (l + yl) >>> 0;
  carry = al < l ? 1 : 0;
  ah = (h + yh + carry) >>> 0;

  // d = rotr64(d ^ a, 16)
  tl = dl ^ al;
  th = dh ^ ah;
  dl = ((tl >>> 16) | (th << 16)) >>> 0;
  dh = ((th >>> 16) | (tl << 16)) >>> 0;

  // c = c + d
  l = (cl + dl) >>> 0;
  carry = l < cl ? 1 : 0;
  cl = l;
  ch = (ch + dh + carry) >>> 0;

  // b = rotr64(b ^ c, 63) == rotl64(b ^ c, 1)
  tl = bl ^ cl;
  th = bh ^ ch;
  bl = ((tl << 1) | (th >>> 31)) >>> 0;
  bh = ((th << 1) | (tl >>> 31)) >>> 0;

  v[a * 2] = al; v[a * 2 + 1] = ah;
  v[b * 2] = bl; v[b * 2 + 1] = bh;
  v[c * 2] = cl; v[c * 2 + 1] = ch;
  v[d * 2] = dl; v[d * 2 + 1] = dh;
}

function blake2b(input, outLen = 64) {
  const h = new Uint32Array(16);
  h.set(B2B_IV);
  h[0] ^= 0x01010000 ^ outLen;

  const v = new Uint32Array(32);
  const m = new Uint32Array(32);
  const block = new Uint8Array(128);
  const blockView = new DataView(block.buffer);

  let tLo = 0;
  let tHi = 0;

  function compress(last) {
    for (let i = 0; i < 16; i += 1) {
      v[i] = h[i];
      v[i + 16] = B2B_IV[i];
    }
    v[24] ^= tLo;
    v[25] ^= tHi;
    if (last) {
      v[28] = (~v[28]) >>> 0;
      v[29] = (~v[29]) >>> 0;
    }
    for (let i = 0; i < 32; i += 1) {
      m[i] = blockView.getUint32(i * 4, true);
    }
    for (let r = 0; r < 12; r += 1) {
      const s = r * 16;
      b2bG(v, m, 0, 4, 8, 12, B2B_SIGMA[s + 0], B2B_SIGMA[s + 1]);
      b2bG(v, m, 1, 5, 9, 13, B2B_SIGMA[s + 2], B2B_SIGMA[s + 3]);
      b2bG(v, m, 2, 6, 10, 14, B2B_SIGMA[s + 4], B2B_SIGMA[s + 5]);
      b2bG(v, m, 3, 7, 11, 15, B2B_SIGMA[s + 6], B2B_SIGMA[s + 7]);
      b2bG(v, m, 0, 5, 10, 15, B2B_SIGMA[s + 8], B2B_SIGMA[s + 9]);
      b2bG(v, m, 1, 6, 11, 12, B2B_SIGMA[s + 10], B2B_SIGMA[s + 11]);
      b2bG(v, m, 2, 7, 8, 13, B2B_SIGMA[s + 12], B2B_SIGMA[s + 13]);
      b2bG(v, m, 3, 4, 9, 14, B2B_SIGMA[s + 14], B2B_SIGMA[s + 15]);
    }
    for (let i = 0; i < 16; i += 1) {
      h[i] ^= v[i] ^ v[i + 16];
    }
  }

  let offset = 0;
  const len = input.byteLength;
  while (len - offset > 128) {
    block.set(input.subarray(offset, offset + 128));
    const prev = tLo;
    tLo = (tLo + 128) >>> 0;
    if (tLo < prev) tHi = (tHi + 1) >>> 0;
    compress(false);
    offset += 128;
  }

  block.fill(0);
  const rem = len - offset;
  if (rem > 0) {
    block.set(input.subarray(offset, len));
  }
  const prev = tLo;
  tLo = (tLo + rem) >>> 0;
  if (tLo < prev) tHi = (tHi + 1) >>> 0;
  compress(true);

  const out = new Uint8Array(outLen);
  for (let i = 0; i < outLen; i += 1) {
    out[i] = (h[i >>> 2] >>> ((i & 3) * 8)) & 0xff;
  }
  h.fill(0);
  v.fill(0);
  m.fill(0);
  block.fill(0);
  return out;
}

function blake2bLong(input, outLen) {
  const buf = new Uint8Array(4 + input.byteLength);
  const dv = new DataView(buf.buffer);
  dv.setUint32(0, outLen, true);
  buf.set(input, 4);

  if (outLen <= 64) {
    const res = blake2b(buf, outLen);
    buf.fill(0);
    return res;
  }

  const out = new Uint8Array(outLen);
  let v = blake2b(buf, 64);
  buf.fill(0);
  out.set(v.subarray(0, 32), 0);
  let pos = 32;
  let remaining = outLen - 32;
  while (remaining > 64) {
    const next = blake2b(v, 64);
    v.fill(0);
    v = next;
    out.set(v.subarray(0, 32), pos);
    pos += 32;
    remaining -= 32;
  }
  const last = blake2b(v, remaining);
  v.fill(0);
  out.set(last, pos);
  last.fill(0);
  return out;
}

// ==================== Argon2 BlaMka & Permutation ====================

// fBlaMka(a, b) = a + b + 2 * lo32(a) * lo32(b) mod 2^64
function fBlaMka(buf, ia, ib) {
  const al = buf[ia], ah = buf[ia + 1];
  const bl = buf[ib], bh = buf[ib + 1];

  // Exact 64-bit product of unsigned 32-bit al * bl
  const a0 = al & 0xffff;
  const a1 = al >>> 16;
  const b0 = bl & 0xffff;
  const b1 = bl >>> 16;

  const p00 = a0 * b0;
  const p01 = a0 * b1;
  const p10 = a1 * b0;
  const p11 = a1 * b1;

  const mid = (p00 >>> 16) + (p01 & 0xffff) + (p10 & 0xffff);
  const prodLo = ((p00 & 0xffff) | ((mid & 0xffff) << 16)) >>> 0;
  const prodHi = (p11 + (p01 >>> 16) + (p10 >>> 16) + (mid >>> 16)) >>> 0;

  // 2 * prod
  const mul2Hi = ((prodHi << 1) | (prodLo >>> 31)) >>> 0;
  const mul2Lo = (prodLo << 1) >>> 0;

  // a + b
  const s1Lo = (al + bl) >>> 0;
  const c1 = s1Lo < al ? 1 : 0;
  const s1Hi = (ah + bh + c1) >>> 0;

  // (a + b) + 2*prod
  const rLo = (s1Lo + mul2Lo) >>> 0;
  const c2 = rLo < s1Lo ? 1 : 0;
  const rHi = (s1Hi + mul2Hi + c2) >>> 0;

  buf[ia] = rLo;
  buf[ia + 1] = rHi;
}

function gb(buf, a, b, c, d) {
  const ia = a * 2, ib = b * 2, ic = c * 2, id = d * 2;
  let tl, th;

  fBlaMka(buf, ia, ib);
  tl = buf[id] ^ buf[ia]; th = buf[id + 1] ^ buf[ia + 1];
  buf[id] = th; buf[id + 1] = tl; // rotr 32

  fBlaMka(buf, ic, id);
  tl = buf[ib] ^ buf[ic]; th = buf[ib + 1] ^ buf[ic + 1];
  buf[ib] = ((tl >>> 24) | (th << 8)) >>> 0;
  buf[ib + 1] = ((th >>> 24) | (tl << 8)) >>> 0; // rotr 24

  fBlaMka(buf, ia, ib);
  tl = buf[id] ^ buf[ia]; th = buf[id + 1] ^ buf[ia + 1];
  buf[id] = ((tl >>> 16) | (th << 16)) >>> 0;
  buf[id + 1] = ((th >>> 16) | (tl << 16)) >>> 0; // rotr 16

  fBlaMka(buf, ic, id);
  tl = buf[ib] ^ buf[ic]; th = buf[ib + 1] ^ buf[ic + 1];
  buf[ib] = ((tl << 1) | (th >>> 31)) >>> 0;
  buf[ib + 1] = ((th << 1) | (tl >>> 31)) >>> 0; // rotr 63
}

function permute16(buf, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10, i11, i12, i13, i14, i15) {
  gb(buf, i0, i4, i8, i12);
  gb(buf, i1, i5, i9, i13);
  gb(buf, i2, i6, i10, i14);
  gb(buf, i3, i7, i11, i15);
  gb(buf, i0, i5, i10, i15);
  gb(buf, i1, i6, i11, i12);
  gb(buf, i2, i7, i8, i13);
  gb(buf, i3, i4, i9, i14);
}

// Each block is 1024 bytes = 256 Uint32 words = 128 Uint64 words
function compressBlock(mem, dstOff, xOff, yOff, xorWithDst, scratchR, scratchZ) {
  for (let i = 0; i < 256; i += 1) {
    const r = mem[xOff + i] ^ mem[yOff + i];
    scratchR[i] = r;
    scratchZ[i] = r;
  }

  // Row-wise P (8 rows of 16 uint64s)
  for (let r = 0; r < 8; r += 1) {
    const b = r * 16;
    permute16(
      scratchZ,
      b + 0, b + 1, b + 2, b + 3, b + 4, b + 5, b + 6, b + 7,
      b + 8, b + 9, b + 10, b + 11, b + 12, b + 13, b + 14, b + 15
    );
  }

  // Column-wise P (8 columns of 2-uint64 groups across the 8 rows)
  for (let c = 0; c < 8; c += 1) {
    const b = c * 2;
    permute16(
      scratchZ,
      b + 0, b + 1, b + 16, b + 17, b + 32, b + 33, b + 48, b + 49,
      b + 64, b + 65, b + 80, b + 81, b + 96, b + 97, b + 112, b + 113
    );
  }

  if (xorWithDst) {
    for (let i = 0; i < 256; i += 1) {
      mem[dstOff + i] ^= scratchZ[i] ^ scratchR[i];
    }
  } else {
    for (let i = 0; i < 256; i += 1) {
      mem[dstOff + i] = scratchZ[i] ^ scratchR[i];
    }
  }
}

function compressZeroBlock(inputBlock, outBlock, scratchR, scratchZ) {
  for (let i = 0; i < 256; i += 1) {
    scratchR[i] = inputBlock[i];
    scratchZ[i] = inputBlock[i];
  }
  for (let r = 0; r < 8; r += 1) {
    const b = r * 16;
    permute16(
      scratchZ,
      b + 0, b + 1, b + 2, b + 3, b + 4, b + 5, b + 6, b + 7,
      b + 8, b + 9, b + 10, b + 11, b + 12, b + 13, b + 14, b + 15
    );
  }
  for (let c = 0; c < 8; c += 1) {
    const b = c * 2;
    permute16(
      scratchZ,
      b + 0, b + 1, b + 16, b + 17, b + 32, b + 33, b + 48, b + 49,
      b + 64, b + 65, b + 80, b + 81, b + 96, b + 97, b + 112, b + 113
    );
  }
  for (let i = 0; i < 256; i += 1) {
    outBlock[i] = scratchZ[i] ^ scratchR[i];
  }
}

function indexAlpha(pass, slice, index, laneLen, segLen, sameLane, j1) {
  let refAreaSize;
  if (pass === 0) {
    if (slice === 0) {
      refAreaSize = index - 1;
    } else if (sameLane) {
      refAreaSize = slice * segLen + index - 1;
    } else {
      refAreaSize = slice * segLen + (index === 0 ? -1 : 0);
    }
  } else if (sameLane) {
    refAreaSize = laneLen - segLen + index - 1;
  } else {
    refAreaSize = laneLen - segLen + (index === 0 ? -1 : 0);
  }

  // Exact RFC 9106 index mapping using BigInt for exact 64-bit floor products
  const j1Big = BigInt(j1 >>> 0);
  let relPos = (j1Big * j1Big) >> 32n;
  relPos = BigInt(refAreaSize) - 1n - ((BigInt(refAreaSize) * relPos) >> 32n);

  const startPos = pass !== 0 && slice !== 3 ? (slice + 1) * segLen : 0;
  return (startPos + Number(relPos)) % laneLen;
}

export function deriveArgon2idKey(passphraseBytes, saltBytes, params = PINNED_ARGON2ID_PARAMS, options = {}) {
  const validated = validateArgon2idParams(params, options);
  const pwd = toUint8Array(passphraseBytes, "passphraseBytes");
  const salt = toUint8Array(saltBytes, "saltBytes");
  if (salt.byteLength !== validated.saltBytes) {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, `Expected ${validated.saltBytes}-byte Argon2id salt`);
  }

  const p = validated.lanes;
  const T = validated.keyBytes;
  const m = validated.memoryKiB;
  const t = validated.passes;
  const version = PINNED_ARGON2ID_PARAMS.version;
  const type = PINNED_ARGON2ID_PARAMS.type;

  // Construct H0 preimage
  const h0In = new Uint8Array(40 + pwd.byteLength + salt.byteLength);
  const h0Dv = new DataView(h0In.buffer);
  let pos = 0;
  h0Dv.setUint32(pos, p, true); pos += 4;
  h0Dv.setUint32(pos, T, true); pos += 4;
  h0Dv.setUint32(pos, m, true); pos += 4;
  h0Dv.setUint32(pos, t, true); pos += 4;
  h0Dv.setUint32(pos, version, true); pos += 4;
  h0Dv.setUint32(pos, type, true); pos += 4;
  h0Dv.setUint32(pos, pwd.byteLength, true); pos += 4;
  h0In.set(pwd, pos); pos += pwd.byteLength;
  h0Dv.setUint32(pos, salt.byteLength, true); pos += 4;
  h0In.set(salt, pos); pos += salt.byteLength;
  h0Dv.setUint32(pos, 0, true); pos += 4; // secret len = 0
  h0Dv.setUint32(pos, 0, true); pos += 4; // associated data len = 0

  const h0 = blake2b(h0In, 64);
  h0In.fill(0);

  const mPrime = 4 * p * Math.floor(m / (4 * p));
  const laneLen = mPrime / p;
  const segLen = laneLen / 4;

  // Allocate working memory (mPrime blocks * 256 Uint32 words)
  const mem = new Uint32Array(mPrime * 256);
  const scratchR = new Uint32Array(256);
  const scratchZ = new Uint32Array(256);
  const addrInput = new Uint32Array(256);
  const addrMid = new Uint32Array(256);
  const addrBlock = new Uint32Array(256);
  const initSeed = new Uint8Array(72);
  const initSeedDv = new DataView(initSeed.buffer);

  try {
    initSeed.set(h0, 0);
    for (let lane = 0; lane < p; lane += 1) {
      initSeedDv.setUint32(64, 0, true);
      initSeedDv.setUint32(68, lane, true);
      const b0 = blake2bLong(initSeed, 1024);
      const b0Dv = new DataView(b0.buffer);
      const base0 = lane * laneLen * 256;
      for (let w = 0; w < 256; w += 1) {
        mem[base0 + w] = b0Dv.getUint32(w * 4, true);
      }
      b0.fill(0);

      initSeedDv.setUint32(64, 1, true);
      initSeedDv.setUint32(68, lane, true);
      const b1 = blake2bLong(initSeed, 1024);
      const b1Dv = new DataView(b1.buffer);
      const base1 = (lane * laneLen + 1) * 256;
      for (let w = 0; w < 256; w += 1) {
        mem[base1 + w] = b1Dv.getUint32(w * 4, true);
      }
      b1.fill(0);
    }

    for (let pass = 0; pass < t; pass += 1) {
      for (let slice = 0; slice < 4; slice += 1) {
        const dataIndependent = pass === 0 && slice < 2;
        for (let lane = 0; lane < p; lane += 1) {
          let addrCounter = 0;
          const startIdx = pass === 0 && slice === 0 ? 2 : 0;

          const nextAddresses = () => {
            addrCounter += 1;
            addrInput.fill(0);
            addrInput[0] = pass >>> 0;
            addrInput[2] = lane >>> 0;
            addrInput[4] = slice >>> 0;
            addrInput[6] = mPrime >>> 0;
            addrInput[8] = t >>> 0;
            addrInput[10] = type >>> 0;
            addrInput[12] = addrCounter >>> 0;
            compressZeroBlock(addrInput, addrMid, scratchR, scratchZ);
            compressZeroBlock(addrMid, addrBlock, scratchR, scratchZ);
          };

          if (dataIndependent && startIdx === 2) {
            // For slice 0 pass 0, indices 0 and 1 are skipped; first address block covers 0..127
            nextAddresses();
          }

          for (let index = startIdx; index < segLen; index += 1) {
            const curCol = slice * segLen + index;
            const prevCol = curCol === 0 ? laneLen - 1 : curCol - 1;
            const curOff = (lane * laneLen + curCol) * 256;
            const prevOff = (lane * laneLen + prevCol) * 256;

            let j1, j2;
            if (dataIndependent) {
              const slot = index & 127;
              if (slot === 0) {
                nextAddresses();
              }
              j1 = addrBlock[slot * 2];
              j2 = addrBlock[slot * 2 + 1];
            } else {
              j1 = mem[prevOff];
              j2 = mem[prevOff + 1];
            }

            let refLane = (j2 >>> 0) % p;
            if (pass === 0 && slice === 0) {
              refLane = lane;
            }
            const sameLane = refLane === lane;
            const refCol = indexAlpha(pass, slice, index, laneLen, segLen, sameLane, j1);
            const refOff = (refLane * laneLen + refCol) * 256;

            compressBlock(mem, curOff, prevOff, refOff, pass > 0, scratchR, scratchZ);
          }
        }
      }
    }

    // Finalize: XOR last block of every lane
    const finalWords = new Uint32Array(256);
    for (let lane = 0; lane < p; lane += 1) {
      const lastOff = (lane * laneLen + (laneLen - 1)) * 256;
      for (let w = 0; w < 256; w += 1) {
        finalWords[w] ^= mem[lastOff + w];
      }
    }
    const finalBytes = new Uint8Array(1024);
    const finalDv = new DataView(finalBytes.buffer);
    for (let w = 0; w < 256; w += 1) {
      finalDv.setUint32(w * 4, finalWords[w], true);
    }
    finalWords.fill(0);

    const derived = blake2bLong(finalBytes, T);
    finalBytes.fill(0);
    return derived;
  } finally {
    h0.fill(0);
    initSeed.fill(0);
    scratchR.fill(0);
    scratchZ.fill(0);
    addrInput.fill(0);
    addrMid.fill(0);
    addrBlock.fill(0);
    // Wipe entire Argon2 working memory and verify zeroed
    zeroAndVerifyBuffer(new Uint8Array(mem.buffer), "argon2id_working_memory");
  }
}
