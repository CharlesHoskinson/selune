// Zero-dependency 3D math, IEEE-754 binary16 packing, color conversion,
// canonical rational formatting, and FIPS 180-4 SHA-256 for JenevelleRuntime.
// Strict-CSP & offline file:// compatible (no eval, no fetch, no dynamic import).

export const SRGB_U8_TO_LINEAR = new Float32Array(256);
for (let i = 0; i < 256; i += 1) {
  const c = i / 255.0;
  SRGB_U8_TO_LINEAR[i] =
    c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

export function hexToLinearRgb(hex) {
  let r8 = 255;
  let g8 = 255;
  let b8 = 255;
  if (typeof hex === "number" && Number.isFinite(hex)) {
    const n = hex >>> 0;
    r8 = (n >> 16) & 0xff;
    g8 = (n >> 8) & 0xff;
    b8 = n & 0xff;
  } else if (typeof hex === "string") {
    let s = hex.trim();
    if (s.startsWith("#")) s = s.slice(1);
    if (s.startsWith("0x") || s.startsWith("0X")) s = s.slice(2);
    if (s.length === 3) {
      r8 = parseInt(s[0] + s[0], 16) & 0xff;
      g8 = parseInt(s[1] + s[1], 16) & 0xff;
      b8 = parseInt(s[2] + s[2], 16) & 0xff;
    } else if (s.length >= 6) {
      r8 = parseInt(s.slice(0, 2), 16) & 0xff;
      g8 = parseInt(s.slice(2, 4), 16) & 0xff;
      b8 = parseInt(s.slice(4, 6), 16) & 0xff;
    }
  }
  return [
    SRGB_U8_TO_LINEAR[r8],
    SRGB_U8_TO_LINEAR[g8],
    SRGB_U8_TO_LINEAR[b8],
  ];
}

export function mat4Identity(out) {
  const m = out || new Float32Array(16);
  m[0] = 1; m[1] = 0; m[2] = 0; m[3] = 0;
  m[4] = 0; m[5] = 1; m[6] = 0; m[7] = 0;
  m[8] = 0; m[9] = 0; m[10] = 1; m[11] = 0;
  m[12] = 0; m[13] = 0; m[14] = 0; m[15] = 1;
  return m;
}

export function mat4Multiply(a, b, out) {
  const m = out || new Float32Array(16);
  const a00 = a[0], a10 = a[1], a20 = a[2], a30 = a[3];
  const a01 = a[4], a11 = a[5], a21 = a[6], a31 = a[7];
  const a02 = a[8], a12 = a[9], a22 = a[10], a32 = a[11];
  const a03 = a[12], a13 = a[13], a23 = a[14], a33 = a[15];

  let b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
  m[0] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  m[1] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  m[2] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  m[3] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[4]; b1 = b[5]; b2 = b[6]; b3 = b[7];
  m[4] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  m[5] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  m[6] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  m[7] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[8]; b1 = b[9]; b2 = b[10]; b3 = b[11];
  m[8] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  m[9] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  m[10] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  m[11] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[12]; b1 = b[13]; b2 = b[14]; b3 = b[15];
  m[12] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  m[13] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  m[14] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  m[15] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;
  return m;
}

export function mat4Translate(x, y, z) {
  const m = mat4Identity();
  if (Array.isArray(x) || ArrayBuffer.isView(x)) {
    m[12] = x[0] || 0;
    m[13] = x[1] || 0;
    m[14] = x[2] || 0;
  } else {
    m[12] = x || 0;
    m[13] = y || 0;
    m[14] = z || 0;
  }
  return m;
}

export function mat4Scale(x, y, z) {
  const m = mat4Identity();
  if (Array.isArray(x) || ArrayBuffer.isView(x)) {
    m[0] = x[0] ?? 1;
    m[5] = x[1] ?? m[0];
    m[10] = x[2] ?? m[0];
  } else {
    const sx = x ?? 1;
    m[0] = sx;
    m[5] = y === undefined ? sx : y;
    m[10] = z === undefined ? sx : z;
  }
  return m;
}

export function mat4RotateX(rad) {
  const m = mat4Identity();
  const c = Math.cos(rad);
  const s = Math.sin(rad);
  m[5] = c; m[6] = s;
  m[9] = -s; m[10] = c;
  return m;
}

export function mat4RotateY(rad) {
  const m = mat4Identity();
  const c = Math.cos(rad);
  const s = Math.sin(rad);
  m[0] = c; m[2] = -s;
  m[8] = s; m[10] = c;
  return m;
}

export function mat4RotateZ(rad) {
  const m = mat4Identity();
  const c = Math.cos(rad);
  const s = Math.sin(rad);
  m[0] = c; m[1] = s;
  m[4] = -s; m[5] = c;
  return m;
}

export function mat4FromQuat(q, out) {
  const m = out || new Float32Array(16);
  let x = q[0] || 0;
  let y = q[1] || 0;
  let z = q[2] || 0;
  let w = q[3] === undefined ? 1 : q[3];
  const len = Math.hypot(x, y, z, w);
  if (len > 1e-12) {
    const inv = 1 / len;
    x *= inv; y *= inv; z *= inv; w *= inv;
  } else {
    x = 0; y = 0; z = 0; w = 1;
  }
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;

  m[0] = 1 - (yy + zz);
  m[1] = xy + wz;
  m[2] = xz - wy;
  m[3] = 0;

  m[4] = xy - wz;
  m[5] = 1 - (xx + zz);
  m[6] = yz + wx;
  m[7] = 0;

  m[8] = xz + wy;
  m[9] = yz - wx;
  m[10] = 1 - (xx + yy);
  m[11] = 0;

  m[12] = 0;
  m[13] = 0;
  m[14] = 0;
  m[15] = 1;
  return m;
}

export function mat4FromTRS(t, r, s, out) {
  const m = out || new Float32Array(16);
  const tx = t ? t[0] || 0 : 0;
  const ty = t ? t[1] || 0 : 0;
  const tz = t ? t[2] || 0 : 0;
  const sx = s ? (s[0] ?? 1) : 1;
  const sy = s ? (s[1] ?? sx) : 1;
  const sz = s ? (s[2] ?? sx) : 1;

  let qx = r ? r[0] || 0 : 0;
  let qy = r ? r[1] || 0 : 0;
  let qz = r ? r[2] || 0 : 0;
  let qw = r && r[3] !== undefined ? r[3] : 1;
  const len = Math.hypot(qx, qy, qz, qw);
  if (len > 1e-12) {
    const inv = 1 / len;
    qx *= inv; qy *= inv; qz *= inv; qw *= inv;
  } else {
    qx = 0; qy = 0; qz = 0; qw = 1;
  }

  const x2 = qx + qx, y2 = qy + qy, z2 = qz + qz;
  const xx = qx * x2, xy = qx * y2, xz = qx * z2;
  const yy = qy * y2, yz = qy * z2, zz = qz * z2;
  const wx = qw * x2, wy = qw * y2, wz = qw * z2;

  m[0] = (1 - (yy + zz)) * sx;
  m[1] = (xy + wz) * sx;
  m[2] = (xz - wy) * sx;
  m[3] = 0;

  m[4] = (xy - wz) * sy;
  m[5] = (1 - (xx + zz)) * sy;
  m[6] = (yz + wx) * sy;
  m[7] = 0;

  m[8] = (xz + wy) * sz;
  m[9] = (yz - wx) * sz;
  m[10] = (1 - (xx + yy)) * sz;
  m[11] = 0;

  m[12] = tx;
  m[13] = ty;
  m[14] = tz;
  m[15] = 1;
  return m;
}

export function mat4Perspective(fovYRad, aspect, near, far, out) {
  const m = out || new Float32Array(16);
  const f = 1.0 / Math.tan(fovYRad * 0.5);
  const a = aspect > 1e-6 ? aspect : 1.0;
  const nf = 1.0 / (near - far);
  m.fill(0);
  m[0] = f / a;
  m[5] = f;
  m[10] = (far + near) * nf;
  m[11] = -1.0;
  m[14] = 2.0 * far * near * nf;
  return m;
}

export function mat4Ortho(left, right, bottom, top, near, far, out) {
  const m = out || new Float32Array(16);
  const lr = 1.0 / (left - right);
  const bt = 1.0 / (bottom - top);
  const nf = 1.0 / (near - far);
  m.fill(0);
  m[0] = -2.0 * lr;
  m[5] = -2.0 * bt;
  m[10] = 2.0 * nf;
  m[12] = (left + right) * lr;
  m[13] = (top + bottom) * bt;
  m[14] = (far + near) * nf;
  m[15] = 1.0;
  return m;
}

export function mat4LookAt(eye, target, up = [0, 1, 0], out) {
  const m = out || new Float32Array(16);
  const ex = eye[0], ey = eye[1], ez = eye[2];
  const tx = target[0], ty = target[1], tz = target[2];

  let zx = ex - tx, zy = ey - ty, zz = ez - tz;
  let zLen = Math.hypot(zx, zy, zz);
  if (zLen < 1e-8) {
    zx = 0; zy = 0; zz = 1;
  } else {
    zx /= zLen; zy /= zLen; zz /= zLen;
  }

  let ux = up[0], uy = up[1], uz = up[2];
  let xx = uy * zz - uz * zy;
  let xy = uz * zx - ux * zz;
  let xz = ux * zy - uy * zx;
  let xLen = Math.hypot(xx, xy, xz);
  if (xLen < 1e-6) {
    // Fallback up axis if view direction is parallel to up.
    ux = Math.abs(zy) > 0.9 ? 0 : 0;
    uy = Math.abs(zy) > 0.9 ? 0 : 1;
    uz = Math.abs(zy) > 0.9 ? 1 : 0;
    xx = uy * zz - uz * zy;
    xy = uz * zx - ux * zz;
    xz = ux * zy - uy * zx;
    xLen = Math.hypot(xx, xy, xz) || 1;
  }
  xx /= xLen; xy /= xLen; xz /= xLen;

  const yx = zy * xz - zz * xy;
  const yy = zz * xx - zx * xz;
  const yz = zx * xy - zy * xx;

  m[0] = xx; m[1] = yx; m[2] = zx; m[3] = 0;
  m[4] = xy; m[5] = yy; m[6] = zy; m[7] = 0;
  m[8] = xz; m[9] = yz; m[10] = zz; m[11] = 0;
  m[12] = -(xx * ex + xy * ey + xz * ez);
  m[13] = -(yx * ex + yy * ey + yz * ez);
  m[14] = -(zx * ex + zy * ey + zz * ez);
  m[15] = 1;
  return m;
}

export function mat4Invert(a, out) {
  const m = out || new Float32Array(16);
  const a00 = a[0], a01 = a[1], a02 = a[2], a03 = a[3];
  const a10 = a[4], a11 = a[5], a12 = a[6], a13 = a[7];
  const a20 = a[8], a21 = a[9], a22 = a[10], a23 = a[11];
  const a30 = a[12], a31 = a[13], a32 = a[14], a33 = a[15];

  const b00 = a00 * a11 - a01 * a10;
  const b01 = a00 * a12 - a02 * a10;
  const b02 = a00 * a13 - a03 * a10;
  const b03 = a01 * a12 - a02 * a11;
  const b04 = a01 * a13 - a03 * a11;
  const b05 = a02 * a13 - a03 * a12;
  const b06 = a20 * a31 - a21 * a30;
  const b07 = a20 * a32 - a22 * a30;
  const b08 = a20 * a33 - a23 * a30;
  const b09 = a21 * a32 - a22 * a31;
  const b10 = a21 * a33 - a23 * a31;
  const b11 = a22 * a33 - a23 * a32;

  const det =
    b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (Math.abs(det) < 1e-12) return null;
  const invDet = 1.0 / det;

  m[0] = (a11 * b11 - a12 * b10 + a13 * b09) * invDet;
  m[1] = (a02 * b10 - a01 * b11 - a03 * b09) * invDet;
  m[2] = (a31 * b05 - a32 * b04 + a33 * b03) * invDet;
  m[3] = (a22 * b04 - a21 * b05 - a23 * b03) * invDet;
  m[4] = (a12 * b08 - a10 * b11 - a13 * b07) * invDet;
  m[5] = (a00 * b11 - a02 * b08 + a03 * b07) * invDet;
  m[6] = (a32 * b02 - a30 * b05 - a33 * b01) * invDet;
  m[7] = (a20 * b05 - a22 * b02 + a23 * b01) * invDet;
  m[8] = (a10 * b10 - a11 * b08 + a13 * b06) * invDet;
  m[9] = (a01 * b08 - a00 * b10 - a03 * b06) * invDet;
  m[10] = (a30 * b04 - a31 * b02 + a33 * b00) * invDet;
  m[11] = (a21 * b02 - a20 * b04 - a23 * b00) * invDet;
  m[12] = (a11 * b07 - a10 * b09 - a12 * b06) * invDet;
  m[13] = (a00 * b09 - a01 * b07 + a02 * b06) * invDet;
  m[14] = (a31 * b01 - a30 * b03 - a32 * b00) * invDet;
  m[15] = (a20 * b03 - a21 * b01 + a22 * b00) * invDet;
  return m;
}

export function normalMat3FromMat4(m, out) {
  const n = out || new Float32Array(9);
  const c0x = m[0], c0y = m[1], c0z = m[2];
  const c1x = m[4], c1y = m[5], c1z = m[6];
  const c2x = m[8], c2y = m[9], c2z = m[10];

  const b0x = c1y * c2z - c1z * c2y;
  const b0y = c1z * c2x - c1x * c2z;
  const b0z = c1x * c2y - c1y * c2x;

  const det = c0x * b0x + c0y * b0y + c0z * b0z;
  if (Math.abs(det) < 1e-12) {
    n[0] = c0x; n[1] = c0y; n[2] = c0z;
    n[3] = c1x; n[4] = c1y; n[5] = c1z;
    n[6] = c2x; n[7] = c2y; n[8] = c2z;
    return n;
  }
  const invDet = 1.0 / det;
  n[0] = b0x * invDet;
  n[1] = b0y * invDet;
  n[2] = b0z * invDet;

  n[3] = (c2y * c0z - c2z * c0y) * invDet;
  n[4] = (c2z * c0x - c2x * c0z) * invDet;
  n[5] = (c2x * c0y - c2y * c0x) * invDet;

  n[6] = (c0y * c1z - c0z * c1y) * invDet;
  n[7] = (c0z * c1x - c0x * c1z) * invDet;
  n[8] = (c0x * c1y - c0y * c1x) * invDet;
  return n;
}

export function projectPoint(p, mvp, width = 1, height = 1) {
  const px = p[0], py = p[1], pz = p[2];
  const cx = mvp[0] * px + mvp[4] * py + mvp[8] * pz + mvp[12];
  const cy = mvp[1] * px + mvp[5] * py + mvp[9] * pz + mvp[13];
  const cz = mvp[2] * px + mvp[6] * py + mvp[10] * pz + mvp[14];
  const cw = mvp[3] * px + mvp[7] * py + mvp[11] * pz + mvp[15];
  const invW = Math.abs(cw) > 1e-8 ? 1.0 / cw : 0.0;
  const ndcX = cx * invW;
  const ndcY = cy * invW;
  const ndcZ = cz * invW;
  const screenX = (ndcX * 0.5 + 0.5) * width;
  const screenY = (0.5 - ndcY * 0.5) * height;
  const visible =
    cw > 0 &&
    ndcX >= -1 && ndcX <= 1 &&
    ndcY >= -1 && ndcY <= 1 &&
    ndcZ >= -1 && ndcZ <= 1;
  return { x: cx, y: cy, z: cz, w: cw, ndcX, ndcY, ndcZ, screenX, screenY, visible };
}

export function projectLocalAabb(min, max, mvp, width = 1, height = 1) {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  let minZ = Infinity;
  let maxZ = -Infinity;
  let anyInFront = false;

  for (let ix = 0; ix < 2; ix += 1) {
    const x = ix === 0 ? min[0] : max[0];
    for (let iy = 0; iy < 2; iy += 1) {
      const y = iy === 0 ? min[1] : max[1];
      for (let iz = 0; iz < 2; iz += 1) {
        const z = iz === 0 ? min[2] : max[2];
        const pt = projectPoint([x, y, z], mvp, width, height);
        if (pt.w > 0) {
          anyInFront = true;
          if (pt.screenX < minX) minX = pt.screenX;
          if (pt.screenY < minY) minY = pt.screenY;
          if (pt.screenX > maxX) maxX = pt.screenX;
          if (pt.screenY > maxY) maxY = pt.screenY;
          if (pt.ndcZ < minZ) minZ = pt.ndcZ;
          if (pt.ndcZ > maxZ) maxZ = pt.ndcZ;
        }
      }
    }
  }
  if (!anyInFront) {
    return {
      minX: 0, minY: 0, maxX: 0, maxY: 0,
      width: 0, height: 0, minZ: 1, maxZ: 1, visible: false,
    };
  }
  const visible =
    maxX >= 0 && minX <= width &&
    maxY >= 0 && minY <= height &&
    maxZ >= -1 && minZ <= 1;
  return {
    minX,
    minY,
    maxX,
    maxY,
    width: Math.max(0, maxX - minX),
    height: Math.max(0, maxY - minY),
    minZ,
    maxZ,
    visible,
  };
}

const _f32Scratch = new Float32Array(1);
const _u32Scratch = new Uint32Array(_f32Scratch.buffer);

export function float32ToFloat16(val) {
  _f32Scratch[0] = val;
  const x = _u32Scratch[0];
  const sign = (x >>> 16) & 0x8000;
  const exp = (x >>> 23) & 0xff;
  const mant = x & 0x007fffff;

  if (exp === 0xff) {
    // NaN or Infinity
    if (mant !== 0) return sign | 0x7e00 | (mant >>> 13);
    return sign | 0x7c00;
  }

  const unbiased = exp - 127;
  if (unbiased > 15) {
    // Saturate finite overflow to max finite binary16 (65504) to prevent GPU NaN/Inf bleed.
    return sign | 0x7bff;
  }
  if (unbiased < -14) {
    if (unbiased < -24) return sign;
    const fullMant = mant | 0x00800000;
    const shift = -14 - unbiased;
    const halfMant = fullMant >>> (shift + 13);
    const remMask = (1 << (shift + 13)) - 1;
    const halfWay = 1 << (shift + 12);
    const rem = fullMant & remMask;
    const roundUp = rem > halfWay || (rem === halfWay && (halfMant & 1) !== 0);
    return sign | (halfMant + (roundUp ? 1 : 0));
  }

  const biasedHalf = unbiased + 15;
  const rounded = mant + 0x00000fff + ((mant >>> 13) & 1);
  if ((rounded & 0x00800000) !== 0) {
    const nextExp = biasedHalf + 1;
    if (nextExp >= 31) return sign | 0x7bff;
    return sign | (nextExp << 10);
  }
  return sign | (biasedHalf << 10) | (rounded >>> 13);
}

export function float32ToFloat16Array(src) {
  const len = src.length;
  const out = new Uint16Array(len);
  for (let i = 0; i < len; i += 1) {
    out[i] = float32ToFloat16(src[i]);
  }
  return out;
}

export function toRationalStr(value, decimals = 6) {
  if (!Number.isFinite(value) || Object.is(value, -0) || Math.abs(value) < 1e-12) {
    return "0";
  }
  const fixed = value.toFixed(decimals);
  if (!fixed.includes(".")) return fixed === "-0" ? "0" : fixed;
  const trimmed = fixed.replace(/\.?0+$/, "");
  return trimmed === "-0" || trimmed === "" ? "0" : trimmed;
}

// Pure-JS FIPS 180-4 SHA-256 (deterministic fallback when crypto.subtle is unavailable on file://).
const SHA256_K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

function toUtf8Bytes(input) {
  if (input instanceof Uint8Array) return input;
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (typeof TextEncoder !== "undefined") {
    return new TextEncoder().encode(String(input));
  }
  const str = String(input);
  const out = [];
  for (let i = 0; i < str.length; i += 1) {
    let cp = str.charCodeAt(i);
    if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < str.length) {
      const lo = str.charCodeAt(i + 1);
      if (lo >= 0xdc00 && lo <= 0xdfff) {
        cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00);
        i += 1;
      }
    }
    if (cp < 0x80) {
      out.push(cp);
    } else if (cp < 0x800) {
      out.push(0xc0 | (cp >> 6), 0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      out.push(0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
    } else {
      out.push(
        0xf0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3f),
        0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f),
      );
    }
  }
  return new Uint8Array(out);
}

export function sha256HexSync(data) {
  const msg = toUtf8Bytes(data);
  const msgLen = msg.length;
  const totalLen = ((msgLen + 9 + 63) >> 6) << 6;
  const padded = new Uint8Array(totalLen);
  padded.set(msg, 0);
  padded[msgLen] = 0x80;

  const bitLenHi = Math.floor((msgLen * 8) / 0x100000000) >>> 0;
  const bitLenLo = (msgLen * 8) >>> 0;
  const view = new DataView(padded.buffer);
  view.setUint32(totalLen - 8, bitLenHi, false);
  view.setUint32(totalLen - 4, bitLenLo, false);

  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const w = new Uint32Array(64);
  for (let off = 0; off < totalLen; off += 64) {
    for (let i = 0; i < 16; i += 1) {
      w[i] = view.getUint32(off + i * 4, false);
    }
    for (let i = 16; i < 64; i += 1) {
      const w15 = w[i - 15];
      const w2 = w[i - 2];
      const s0 = ((w15 >>> 7) | (w15 << 25)) ^ ((w15 >>> 18) | (w15 << 14)) ^ (w15 >>> 3);
      const s1 = ((w2 >>> 17) | (w2 << 15)) ^ ((w2 >>> 19) | (w2 << 13)) ^ (w2 >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }

    let a = h0, b = h1, c = h2, d = h3;
    let e = h4, f = h5, g = h6, h = h7;

    for (let i = 0; i < 64; i += 1) {
      const S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) >>> 0;
      const S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) >>> 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }

    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  const words = [h0, h1, h2, h3, h4, h5, h6, h7];
  let hex = "";
  for (let i = 0; i < 8; i += 1) {
    hex += words[i].toString(16).padStart(8, "0");
  }
  return hex;
}

export async function sha256Hex(data) {
  const bytes = toUtf8Bytes(data);
  if (
    typeof globalThis !== "undefined" &&
    globalThis.crypto &&
    globalThis.crypto.subtle &&
    typeof globalThis.crypto.subtle.digest === "function"
  ) {
    try {
      const digest = await globalThis.crypto.subtle.digest("SHA-256", bytes);
      const arr = new Uint8Array(digest);
      let hex = "";
      for (let i = 0; i < arr.length; i += 1) {
        hex += arr[i].toString(16).padStart(2, "0");
      }
      return hex;
    } catch (_) {
      // Fall through to pure-JS FIPS 180-4 SHA-256 on restricted contexts.
    }
  }
  return sha256HexSync(bytes);
}
