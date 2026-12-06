// Pure Node deterministic 960x540 PNG checkpoint renderer driven by REAL
// compiled MoonBit `v4_gltf` + `v4_scene` evaluation of `asymmetric_rig.glb`
// at rational frames 0/24, 6/24, 12/24, 18/24, 24/24.

import fs from "node:fs";
import zlib from "node:zlib";
import {
  AUTHORITATIVE_ASYMMETRIC_RIG_CLIP_MAP,
  REAL_GLB_PATH,
  loadMoonBitBridge,
  sha256File,
} from "./common.mjs";

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) {
      c = (c & 1) !== 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i += 1) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([typeBuf, data]);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([lenBuf, body, crcBuf]);
}

function encodeRgbaPng(width, height, rgba) {
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y += 1) {
    raw[y * (stride + 1)] = 0;
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const compressed = zlib.deflateSync(raw, { level: 6 });
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", compressed),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

// Perspective camera looking from (1.9, 1.5, 3.2) at (-0.15, 0.72, 0.0) in glTF Y-up space
function projectGltfPoint(x, y, z, w, h) {
  const eye = [1.9, 1.45, 3.15];
  const tgt = [-0.12, 0.72, -0.05];
  const fx = tgt[0] - eye[0];
  const fy = tgt[1] - eye[1];
  const fz = tgt[2] - eye[2];
  const fl = Math.hypot(fx, fy, fz);
  const f = [fx / fl, fy / fl, fz / fl];
  // right = normalize(cross(f, up(0,1,0)))
  const rx = -f[2];
  const ry = 0;
  const rz = f[0];
  const rl = Math.hypot(rx, ry, rz);
  const r = [rx / rl, ry / rl, rz / rl];
  // up = cross(r, f)
  const u = [
    r[1] * f[2] - r[2] * f[1],
    r[2] * f[0] - r[0] * f[2],
    r[0] * f[1] - r[1] * f[0],
  ];
  const dx = x - eye[0];
  const dy = y - eye[1];
  const dz = z - eye[2];
  const cx = dx * r[0] + dy * r[1] + dz * r[2];
  const cy = dx * u[0] + dy * u[1] + dz * u[2];
  const cz = dx * f[0] + dy * f[1] + dz * f[2];
  const fov = 1.0 / Math.tan((38 * Math.PI) / 360);
  const aspect = w / h;
  const ndcX = (cx * fov) / (aspect * Math.max(0.1, cz));
  const ndcY = (cy * fov) / Math.max(0.1, cz);
  return [(ndcX * 0.5 + 0.5) * w, (0.5 - ndcY * 0.5) * h, cz];
}

function fillTriangleZ(rgba, zbuf, w, h, p0, p1, p2, col) {
  const minX = Math.max(0, Math.floor(Math.min(p0[0], p1[0], p2[0])));
  const maxX = Math.min(w - 1, Math.ceil(Math.max(p0[0], p1[0], p2[0])));
  const minY = Math.max(0, Math.floor(Math.min(p0[1], p1[1], p2[1])));
  const maxY = Math.min(h - 1, Math.ceil(Math.max(p0[1], p1[1], p2[1])));
  const area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p2[0] - p0[0]) * (p1[1] - p0[1]);
  if (Math.abs(area) < 1e-4) return;
  for (let y = minY; y <= maxY; y += 1) {
    for (let x = minX; x <= maxX; x += 1) {
      const px = x + 0.5;
      const py = y + 0.5;
      const w0 = ((p1[0] - px) * (p2[1] - py) - (p2[0] - px) * (p1[1] - py)) / area;
      const w1 = ((p2[0] - px) * (p0[1] - py) - (p0[0] - px) * (p2[1] - py)) / area;
      const w2 = 1.0 - w0 - w1;
      if (w0 >= -1e-4 && w1 >= -1e-4 && w2 >= -1e-4) {
        const z = w0 * p0[2] + w1 * p1[2] + w2 * p2[2];
        const idx = y * w + x;
        if (z < zbuf[idx]) {
          zbuf[idx] = z;
          const o = idx * 4;
          rgba[o] = col[0];
          rgba[o + 1] = col[1];
          rgba[o + 2] = col[2];
          rgba[o + 3] = 255;
        }
      }
    }
  }
}

function drawDisc(rgba, w, h, cx, cy, rad, col) {
  const r2 = rad * rad;
  for (let dy = -rad; dy <= rad; dy += 1) {
    for (let dx = -rad; dx <= rad; dx += 1) {
      if (dx * dx + dy * dy <= r2) {
        const ix = Math.round(cx + dx);
        const iy = Math.round(cy + dy);
        if (ix >= 0 && ix < w && iy >= 0 && iy < h) {
          const o = (iy * w + ix) * 4;
          rgba[o] = col[0];
          rgba[o + 1] = col[1];
          rgba[o + 2] = col[2];
          rgba[o + 3] = 255;
        }
      }
    }
  }
}

function drawLine(rgba, w, h, x0, y0, x1, y1, col) {
  const dx = x1 - x0;
  const dy = y1 - y0;
  const steps = Math.max(Math.abs(dx), Math.abs(dy), 1);
  for (let s = 0; s <= steps; s += 1) {
    const ix = Math.round(x0 + (dx * s) / steps);
    const iy = Math.round(y0 + (dy * s) / steps);
    if (ix >= 0 && ix < w && iy >= 0 && iy < h) {
      const o = (iy * w + ix) * 4;
      rgba[o] = col[0];
      rgba[o + 1] = col[1];
      rgba[o + 2] = col[2];
      rgba[o + 3] = 255;
    }
  }
}

const PNG_CACHE = new Map();
let cachedGlbB64 = null;

export async function renderCheckpointPng(checkpointIndex) {
  const idx = Math.max(0, Math.min(4, Number(checkpointIndex) || 0));
  if (PNG_CACHE.has(idx)) return PNG_CACHE.get(idx);

  const bridge = await loadMoonBitBridge();
  if (!cachedGlbB64) {
    cachedGlbB64 = fs.readFileSync(REAL_GLB_PATH).toString("base64");
  }
  const expectedSha = sha256File(REAL_GLB_PATH);
  const manifestClipMapJson = JSON.stringify(AUTHORITATIVE_ASYMMETRIC_RIG_CLIP_MAP);
  const frameNum = idx * 6; // 0, 6, 12, 18, 24 at 24/1 fps
  const evalRes = JSON.parse(
    bridge.v4_glb_admit_and_evaluate(
      cachedGlbB64,
      expectedSha,
      "walk_cycle_01",
      frameNum,
      24,
      1,
      1,
      manifestClipMapJson,
    ),
  );

  const w = 960;
  const h = 540;
  const rgba = Buffer.alloc(w * h * 4);
  const zbuf = new Float32Array(w * h);
  zbuf.fill(1e9);

  // Astral Midnight deep viewport canvas (#050811 -> #0B1222)
  for (let y = 0; y < h; y += 1) {
    const t = y / h;
    const r = Math.round(5 + t * 6);
    const g = Math.round(8 + t * 10);
    const b = Math.round(17 + t * 17);
    for (let x = 0; x < w; x += 1) {
      const o = (y * w + x) * 4;
      rgba[o] = r;
      rgba[o + 1] = g;
      rgba[o + 2] = b;
      rgba[o + 3] = 255;
    }
  }

  // Subtle ground calibration plane at y=0
  const gridCol = [42, 62, 99];
  for (let g = -3; g <= 3; g += 1) {
    const a = projectGltfPoint(g * 0.5, 0, -1.5, w, h);
    const b = projectGltfPoint(g * 0.5, 0, 1.5, w, h);
    drawLine(rgba, w, h, a[0], a[1], b[0], b[1], gridCol);
    const c = projectGltfPoint(-1.5, 0, g * 0.5, w, h);
    const d = projectGltfPoint(1.5, 0, g * 0.5, w, h);
    drawLine(rgba, w, h, c[0], c[1], d[0], d[1], gridCol);
  }

  // Rasterize REAL MoonBit-skinned GLB triangles with directional lighting
  if (evalRes.ok && Array.isArray(evalRes.positions) && Array.isArray(evalRes.indices)) {
    const pos = evalRes.positions;
    const nrm = evalRes.normals;
    const col = evalRes.colors;
    const indices = evalRes.indices;
    const lx = 0.45;
    const ly = 0.78;
    const lz = 0.43;
    for (let t = 0; t + 2 < indices.length; t += 3) {
      const i0 = indices[t];
      const i1 = indices[t + 1];
      const i2 = indices[t + 2];
      const p0 = projectGltfPoint(pos[i0 * 3], pos[i0 * 3 + 1], pos[i0 * 3 + 2], w, h);
      const p1 = projectGltfPoint(pos[i1 * 3], pos[i1 * 3 + 1], pos[i1 * 3 + 2], w, h);
      const p2 = projectGltfPoint(pos[i2 * 3], pos[i2 * 3 + 1], pos[i2 * 3 + 2], w, h);
      const ndl = Math.max(0.28, Math.abs(nrm[i0 * 3] * lx + nrm[i0 * 3 + 1] * ly + nrm[i0 * 3 + 2] * lz));
      const shade = [
        Math.min(255, Math.round(col[i0 * 3] * 255 * ndl)),
        Math.min(255, Math.round(col[i0 * 3 + 1] * 255 * ndl)),
        Math.min(255, Math.round(col[i0 * 3 + 2] * 255 * ndl)),
      ];
      fillTriangleZ(rgba, zbuf, w, h, p0, p1, p2, shade);
    }

    // Draw real joint markers
    const moonglow = [56, 232, 198];
    for (const j of evalRes.joints || []) {
      const pj = projectGltfPoint(j.gltf_pos[0], j.gltf_pos[1], j.gltf_pos[2], w, h);
      drawDisc(rgba, w, h, pj[0], pj[1], 5, moonglow);
    }
  }

  // 5 checkpoint timeline dots at bottom margin
  const moonglow = [56, 232, 198];
  for (let k = 0; k < 5; k += 1) {
    drawDisc(rgba, w, h, 48 + k * 28, h - 24, 6, k === idx ? moonglow : gridCol);
  }

  const png = encodeRgbaPng(w, h, rgba);
  PNG_CACHE.set(idx, png);
  return png;
}
