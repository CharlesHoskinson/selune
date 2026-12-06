// Pure Node deterministic 960x540 PNG checkpoint renderer (zero native deps).
// Generates real raster PNG static keyframe previews for D1 no-JS, D4 static
// fallback, Read contact sheets, and Persuade showcase entry.

import zlib from "node:zlib";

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
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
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

function drawPixel(rgba, w, h, x, y, r, g, b) {
  const ix = Math.round(x);
  const iy = Math.round(y);
  if (ix < 0 || ix >= w || iy < 0 || iy >= h) return;
  const idx = (iy * w + ix) * 4;
  rgba[idx] = r;
  rgba[idx + 1] = g;
  rgba[idx + 2] = b;
  rgba[idx + 3] = 255;
}

function drawThickLine(rgba, w, h, x0, y0, x1, y1, thickness, col) {
  const dx = x1 - x0;
  const dy = y1 - y0;
  const steps = Math.max(Math.abs(dx), Math.abs(dy), 1);
  const half = Math.floor(thickness / 2);
  for (let s = 0; s <= steps; s += 1) {
    const px = x0 + (dx * s) / steps;
    const py = y0 + (dy * s) / steps;
    for (let ox = -half; ox <= half; ox += 1) {
      for (let oy = -half; oy <= half; oy += 1) {
        drawPixel(rgba, w, h, px + ox, py + oy, col[0], col[1], col[2]);
      }
    }
  }
}

function drawDisc(rgba, w, h, cx, cy, rad, col) {
  const r2 = rad * rad;
  for (let dy = -rad; dy <= rad; dy += 1) {
    for (let dx = -rad; dx <= rad; dx += 1) {
      if (dx * dx + dy * dy <= r2) {
        drawPixel(rgba, w, h, cx + dx, cy + dy, col[0], col[1], col[2]);
      }
    }
  }
}

const PNG_CACHE = new Map();

export function renderCheckpointPng(checkpointIndex) {
  const idx = Math.max(0, Math.min(4, Number(checkpointIndex) || 0));
  if (PNG_CACHE.has(idx)) {
    return PNG_CACHE.get(idx);
  }
  const w = 960;
  const h = 540;
  const rgba = Buffer.alloc(w * h * 4);

  // Astral Midnight deep viewport canvas (#050811 -> #0B1222 subtle vertical gradient)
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

  const phase = (idx / 4) * Math.PI * 2;
  const stride = Math.sin(phase) * 72;
  const oppStride = Math.sin(phase + Math.PI) * 72;
  const bob = Math.abs(Math.cos(phase)) * 16;

  const cx = w * 0.5;
  const cy = h * 0.52;
  const moonglow = [56, 232, 198];
  const silverfire = [56, 189, 248];
  const amethyst = [183, 156, 255];
  const gridCol = [42, 62, 99];
  const outlineCol = [116, 142, 181];

  // Ground perspective reference plane
  const groundY = h * 0.82;
  for (let i = -5; i <= 5; i += 1) {
    drawThickLine(
      rgba,
      w,
      h,
      cx + i * 48,
      groundY - 40,
      cx + i * 92,
      groundY + 55,
      1,
      gridCol,
    );
  }
  for (let j = 0; j <= 4; j += 1) {
    const gy = groundY - 40 + j * 23;
    drawThickLine(rgba, w, h, cx - 320, gy, cx + 320, gy, 1, gridCol);
  }

  // Dual astrolabe calibration rings
  const segs = 96;
  for (let i = 0; i < segs; i += 1) {
    const a0 = (i / segs) * Math.PI * 2 + phase * 0.25;
    const a1 = ((i + 1) / segs) * Math.PI * 2 + phase * 0.25;
    drawThickLine(
      rgba,
      w,
      h,
      cx + Math.cos(a0) * 290,
      cy + Math.sin(a0) * 110,
      cx + Math.cos(a1) * 290,
      cy + Math.sin(a1) * 110,
      2,
      silverfire,
    );
    drawThickLine(
      rgba,
      w,
      h,
      cx + Math.cos(a0) * 210,
      cy + Math.sin(a0) * 185,
      cx + Math.cos(a1) * 210,
      cy + Math.sin(a1) * 185,
      2,
      amethyst,
    );
  }

  // Articulated 3D-projected Astralis rig joints
  const pelvis = [cx, cy + 12 - bob];
  const spine1 = [cx, cy - 38 - bob];
  const spine2 = [cx, cy - 92 - bob];
  const head = [cx, cy - 142 - bob];
  const shL = [cx - 58, cy - 84 - bob];
  const shR = [cx + 58, cy - 84 - bob];
  const elL = [cx - 88, cy - 28 - bob + oppStride * 0.25];
  const elR = [cx + 88, cy - 28 - bob + stride * 0.25];
  const haL = [cx - 102, cy + 20 - bob + oppStride * 0.45];
  const haR = [cx + 102, cy + 20 - bob + stride * 0.45];
  const hipL = [cx - 34, cy + 20 - bob];
  const hipR = [cx + 34, cy + 20 - bob];
  const knL = [cx - 40 + stride * 0.3, cy + 92 - bob * 0.4];
  const knR = [cx + 40 + oppStride * 0.3, cy + 92 - bob * 0.4];
  const ftL = [cx - 44 + stride * 0.55, groundY - 4];
  const ftR = [cx + 44 + oppStride * 0.55, groundY - 4];

  const bones = [
    [pelvis, spine1, moonglow],
    [spine1, spine2, moonglow],
    [spine2, head, moonglow],
    [spine2, shL, silverfire],
    [spine2, shR, silverfire],
    [shL, elL, silverfire],
    [elL, haL, silverfire],
    [shR, elR, silverfire],
    [elR, haR, silverfire],
    [pelvis, hipL, silverfire],
    [pelvis, hipR, silverfire],
    [hipL, knL, moonglow],
    [knL, ftL, moonglow],
    [hipR, knR, moonglow],
    [knR, ftR, moonglow],
  ];
  for (const [a, b, col] of bones) {
    drawThickLine(rgba, w, h, a[0], a[1], b[0], b[1], 4, col);
  }

  // Highlight active selected bone (spine_02) and joint nodes
  const joints = [pelvis, spine1, spine2, head, shL, shR, elL, elR, haL, haR, hipL, hipR, knL, knR, ftL, ftR];
  for (const j of joints) {
    drawDisc(rgba, w, h, j[0], j[1], 6, outlineCol);
    drawDisc(rgba, w, h, j[0], j[1], 3, [240, 245, 252]);
  }
  drawDisc(rgba, w, h, spine2[0], spine2[1], 10, moonglow);
  drawDisc(rgba, w, h, spine2[0], spine2[1], 5, [4, 38, 31]);

  // 5 checkpoint timeline indicator dots along bottom frame margin (deterministic K0..K4 marker)
  for (let k = 0; k < 5; k += 1) {
    const kx = 48 + k * 28;
    const ky = h - 26;
    drawDisc(rgba, w, h, kx, ky, 6, k === idx ? moonglow : gridCol);
  }

  const png = encodeRgbaPng(w, h, rgba);
  PNG_CACHE.set(idx, png);
  return png;
}
