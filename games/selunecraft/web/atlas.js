/**
 * SelûneCraft v2 Procedural Pixel-Art Texture Atlas (256×256 RGBA, 8×8 grid of padded 32×32 cells)
 *
 * Each 16×16 tile sits centered inside a 32×32 cell with an 8-texel edge-clamped
 * gutter on every side for crisp WebGL2 mipmaps (`NEAREST_MIPMAP_LINEAR`) with zero bleed.
 *
 * Synchronized 1:1 with `src/world/blocks.mbt` (32 Block IDs 0..31) & `src/mesher/mesher.mbt`:
 *   0..14  v1 tiles (Grass, Dirt, Stone, Sand, Water, Wood, Leaves, Marble, Glass, Lantern, Tears Crystal, Bedrock, Marble Rune)
 *   15..43 v2 block tiles (Cobblestone, Planks, Coal/Iron/Moonsteel Ore, Crafting Table, Furnace Idle/Lit/Side/Top,
 *          Chest Front/Side/Top, Torch, Door Lower/Upper, Snow, Silverpine Log/Leaves, Canyon Sandstone, Starlight Sand,
 *          Glow Cactus, Moonflower, Starroot, Glow Wool)
 *   44..59 Reserved / decorative astral tiles
 *   60..63 4-stage block break crack decals (25%, 50%, 75%, 100%)
 */

export const TILE_SIZE = 16;
export const TILE_PAD = 8;
export const TILE_CELL = TILE_SIZE + TILE_PAD * 2; // 32
export const TILES_PER_ROW = 8;
export const ATLAS_SIZE = TILE_CELL * TILES_PER_ROW; // 256 (power-of-2 for clean mipmaps)
export const TOTAL_TILES = TILES_PER_ROW * TILES_PER_ROW; // 64
export const TILE_CRACK_BASE = 60; // 60..63 for crack stages 1..4

export const BLOCK_NAMES = {
  0: "Air",
  1: "Grass",
  2: "Dirt",
  3: "Stone",
  4: "Sand",
  5: "Water",
  6: "Moonwood Log",
  7: "Leaves",
  8: "Moon Marble",
  9: "Starlight Glass",
  10: "Silverfire Lantern",
  11: "Tears Crystal",
  12: "Bedrock",
  13: "Cobblestone",
  14: "Moonwood Planks",
  15: "Coal Ore",
  16: "Iron Ore",
  17: "Moonsteel Ore",
  18: "Moonstone Crafting Table",
  19: "Silverfire Furnace",
  20: "Moonstone Chest",
  21: "Torch",
  22: "Moonwood Door",
  23: "Snow",
  24: "Silverpine Log",
  25: "Silverpine Leaves",
  26: "Canyon Sandstone",
  27: "Starlight Sand",
  28: "Glow Cactus",
  29: "Moonflower",
  30: "Starroot",
  31: "Glow Wool",
};

export const HOTBAR_ITEMS = [
  { slot: 0, blockId: 1, tileId: 1, name: "Grass" },
  { slot: 1, blockId: 2, tileId: 2, name: "Dirt" },
  { slot: 2, blockId: 3, tileId: 3, name: "Stone" },
  { slot: 3, blockId: 8, tileId: 9, name: "Moon Marble" },
  { slot: 4, blockId: 6, tileId: 6, name: "Moonwood Log" },
  { slot: 5, blockId: 7, tileId: 8, name: "Leaves" },
  { slot: 6, blockId: 9, tileId: 10, name: "Starlight Glass" },
  { slot: 7, blockId: 10, tileId: 11, name: "Silverfire Lantern" },
  { slot: 8, blockId: 11, tileId: 12, name: "Tears Crystal" },
];

export const BLOCK_PARTICLE_COLORS = {
  1: [0.36, 0.62, 0.28],
  2: [0.49, 0.35, 0.23],
  3: [0.50, 0.52, 0.56],
  4: [0.85, 0.78, 0.58],
  5: [0.16, 0.56, 0.78],
  6: [0.44, 0.31, 0.19],
  7: [0.22, 0.52, 0.25],
  8: [0.90, 0.93, 0.97],
  9: [0.64, 0.85, 0.96],
  10: [0.36, 0.82, 0.98],
  11: [0.28, 0.92, 0.82],
  12: [0.20, 0.22, 0.26],
  13: [0.46, 0.48, 0.52],
  14: [0.68, 0.53, 0.35],
  15: [0.26, 0.28, 0.32],
  16: [0.68, 0.56, 0.48],
  17: [0.66, 0.78, 0.95],
  18: [0.62, 0.48, 0.36],
  19: [0.44, 0.48, 0.56],
  20: [0.56, 0.44, 0.32],
  21: [0.96, 0.84, 0.42],
  22: [0.60, 0.44, 0.28],
  23: [0.92, 0.96, 1.0],
  24: [0.36, 0.40, 0.48],
  25: [0.26, 0.48, 0.54],
  26: [0.66, 0.34, 0.44],
  27: [0.76, 0.64, 0.84],
  28: [0.22, 0.74, 0.62],
  29: [0.46, 0.94, 0.88],
  30: [0.72, 0.54, 0.92],
  31: [0.80, 0.96, 0.92],
};

export const BLOCK_FACE_TILES = {
  1: { top: 0, side: 1, bottom: 2, emissive: 0.0, translucent: false, cutout: false },
  2: { top: 2, side: 2, bottom: 2, emissive: 0.0, translucent: false, cutout: false },
  3: { top: 3, side: 3, bottom: 3, emissive: 0.0, translucent: false, cutout: false },
  4: { top: 4, side: 4, bottom: 4, emissive: 0.0, translucent: false, cutout: false },
  5: { top: 5, side: 5, bottom: 5, emissive: 0.0, translucent: true, cutout: false },
  6: { top: 7, side: 6, bottom: 7, emissive: 0.0, translucent: false, cutout: false },
  7: { top: 8, side: 8, bottom: 8, emissive: 0.0, translucent: false, cutout: true },
  8: { top: 9, side: 14, bottom: 9, emissive: 0.0, translucent: false, cutout: false },
  9: { top: 10, side: 10, bottom: 10, emissive: 0.0, translucent: true, cutout: false },
  10: { top: 11, side: 11, bottom: 11, emissive: 1.0, translucent: false, cutout: false },
  11: { top: 12, side: 12, bottom: 12, emissive: 1.0, translucent: false, cutout: false },
  12: { top: 13, side: 13, bottom: 13, emissive: 0.0, translucent: false, cutout: false },
  13: { top: 15, side: 15, bottom: 15, emissive: 0.0, translucent: false, cutout: false },
  14: { top: 16, side: 16, bottom: 16, emissive: 0.0, translucent: false, cutout: false },
  15: { top: 17, side: 17, bottom: 17, emissive: 0.0, translucent: false, cutout: false },
  16: { top: 18, side: 18, bottom: 18, emissive: 0.0, translucent: false, cutout: false },
  17: { top: 19, side: 19, bottom: 19, emissive: 0.35, translucent: false, cutout: false },
  18: { top: 20, side: 21, bottom: 16, emissive: 0.0, translucent: false, cutout: false },
  19: { top: 25, side: 22, bottom: 25, emissive: 0.0, translucent: false, cutout: false },
  20: { top: 28, side: 26, bottom: 28, emissive: 0.0, translucent: false, cutout: false },
  21: { top: 29, side: 29, bottom: 29, emissive: 1.0, translucent: false, cutout: true },
  22: { top: 30, side: 31, bottom: 30, emissive: 0.0, translucent: false, cutout: true },
  23: { top: 32, side: 32, bottom: 32, emissive: 0.0, translucent: false, cutout: false },
  24: { top: 34, side: 33, bottom: 34, emissive: 0.0, translucent: false, cutout: false },
  25: { top: 35, side: 35, bottom: 35, emissive: 0.0, translucent: false, cutout: true },
  26: { top: 36, side: 37, bottom: 36, emissive: 0.0, translucent: false, cutout: false },
  27: { top: 38, side: 38, bottom: 38, emissive: 0.0, translucent: false, cutout: false },
  28: { top: 40, side: 39, bottom: 40, emissive: 0.3, translucent: false, cutout: false },
  29: { top: 41, side: 41, bottom: 41, emissive: 0.6, translucent: false, cutout: true },
  30: { top: 42, side: 42, bottom: 42, emissive: 0.25, translucent: false, cutout: true },
  31: { top: 43, side: 43, bottom: 43, emissive: 0.2, translucent: false, cutout: false },
};

function hash2d(x, y, seed) {
  let h = (x * 374761393 + y * 668265263 + seed * 1442695041) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  h = h ^ (h >>> 16);
  return (h >>> 0) / 4294967295;
}

function clampByte(v) {
  return v < 0 ? 0 : v > 255 ? 255 : v | 0;
}

function tilePixelIndex(tileId, x, y) {
  const tx = (tileId % TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  const ty = Math.floor(tileId / TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  return ((ty + y) * ATLAS_SIZE + (tx + x)) * 4;
}

function setPx(data, tileId, x, y, r, g, b, a = 255) {
  if (x < 0 || x >= 16 || y < 0 || y >= 16) return;
  const idx = tilePixelIndex(tileId, x, y);
  data[idx] = clampByte(r);
  data[idx + 1] = clampByte(g);
  data[idx + 2] = clampByte(b);
  data[idx + 3] = clampByte(a);
}

/* -------------------------------------------------------------------------- */
/* v1 Base Tiles (0..14)                                                      */
/* -------------------------------------------------------------------------- */

function paintGrassTop(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 101);
      const blade = hash2d(x, y, 202);
      let r = 82 + (n - 0.5) * 26;
      let g = 148 + (n - 0.5) * 34;
      let b = 68 + (n - 0.5) * 20;
      if (blade > 0.84) {
        r += 16; g += 24; b += 10;
      } else if (blade < 0.14) {
        r -= 14; g -= 18; b -= 10;
      }
      setPx(data, 0, x, y, r, g, b, 255);
    }
  }
}

function paintDirt(data, tileId = 2) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 303);
      const peb = hash2d(x, y, 404);
      let r = 122 + (n - 0.5) * 28;
      let g = 86 + (n - 0.5) * 22;
      let b = 56 + (n - 0.5) * 16;
      if (peb > 0.9) {
        r = 148; g = 136; b = 122;
      } else if (peb < 0.1) {
        r -= 24; g -= 18; b -= 12;
      }
      setPx(data, tileId, x, y, r, g, b, 255);
    }
  }
}

function paintGrassSide(data) {
  paintDirt(data, 1);
  for (let x = 0; x < 16; x++) {
    const overhang = 3 + Math.floor(hash2d(x, 0, 505) * 4);
    for (let y = 0; y < overhang; y++) {
      const n = hash2d(x, y, 606);
      const shade = y === overhang - 1 ? -14 : 0;
      setPx(data, 1, x, y, 78 + (n - 0.5) * 22 + shade, 144 + (n - 0.5) * 28 + shade, 66 + (n - 0.5) * 18 + shade, 255);
    }
    if (overhang < 16) {
      const idx = tilePixelIndex(1, x, overhang);
      data[idx] = clampByte(data[idx] - 20);
      data[idx + 1] = clampByte(data[idx + 1] - 16);
      data[idx + 2] = clampByte(data[idx + 2] - 12);
    }
  }
}

function paintStoneBase(data, tileId = 3, seedOffset = 0) {
  for (let y = 0; y < 16; y++) {
    const band = ((y >> 2) % 2) * 6;
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 707 + seedOffset);
      const crack = hash2d(x >> 1, y, 808 + seedOffset);
      const mottling = (hash2d(x >> 2, y >> 2, 819 + seedOffset) - 0.5) * 18;
      let v = 122 + band + mottling + (n - 0.5) * 26;
      if ((y % 4 === 0 && crack > 0.45) || (x % 7 === ((y >> 2) * 3) % 7 && crack > 0.65)) {
        v -= 28;
      } else if (n > 0.88) {
        v += 18;
      }
      setPx(data, tileId, x, y, v - 3, v, v + 7, 255);
    }
  }
}

function paintSand(data) {
  for (let y = 0; y < 16; y++) {
    const wave = Math.sin((y / 16) * Math.PI * 4) * 7;
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 909);
      const speck = hash2d(x, y, 910);
      const dune = (hash2d(x >> 2, y >> 1, 913) - 0.5) * 14;
      let r = 216 + wave + dune + (n - 0.5) * 18;
      let g = 198 + wave + dune * 0.9 + (n - 0.5) * 16;
      let b = 148 + wave * 0.6 + dune * 0.7 + (n - 0.5) * 14;
      if (speck > 0.91) { r += 18; g += 15; b += 12; }
      else if (speck < 0.09) { r -= 24; g -= 20; b -= 15; }
      setPx(data, 4, x, y, r, g, b, 255);
    }
  }
}

function paintWater(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 1001);
      const ripple = Math.sin(((x + y * 0.5) / 16) * Math.PI * 2);
      const foam = ripple > 0.72 && n > 0.45 ? 36 : 0;
      setPx(data, 5, x, y, 24 + foam + (n - 0.5) * 10, 126 + foam + ripple * 16 + (n - 0.5) * 14, 192 + foam * 0.6 + ripple * 14 + (n - 0.5) * 14, 196);
    }
  }
}

function paintWoodSide(data, tileId = 6, baseR = 104, baseG = 74, baseB = 46, seedOff = 0) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const stripe = hash2d(x, 0, 1101 + seedOff);
      const grain = hash2d(x, y, 1102 + seedOff);
      let r = baseR + (stripe - 0.5) * 32 + (grain - 0.5) * 16;
      let g = baseG + (stripe - 0.5) * 24 + (grain - 0.5) * 12;
      let b = baseB + (stripe - 0.5) * 16 + (grain - 0.5) * 8;
      if (x % 4 === 0 && grain > 0.35) { r -= 24; g -= 18; b -= 12; }
      setPx(data, tileId, x, y, r, g, b, 255);
    }
  }
}

function paintWoodTop(data, tileId = 7, barkRGB = [84, 58, 36], coreRGB = [176, 140, 92], seedOff = 0) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const border = x === 0 || x === 15 || y === 0 || y === 15;
      const n = hash2d(x, y, 1201 + seedOff);
      if (border) {
        setPx(data, tileId, x, y, barkRGB[0] + (n - 0.5) * 14, barkRGB[1] + (n - 0.5) * 10, barkRGB[2], 255);
      } else {
        const dx = x - 7.5;
        const dy = y - 7.5;
        const dist = Math.sqrt(dx * dx + dy * dy);
        const ring = Math.sin(dist * 2.2) > 0.25 ? -18 : 10;
        setPx(data, tileId, x, y, coreRGB[0] + ring + (n - 0.5) * 16, coreRGB[1] + ring * 0.8 + (n - 0.5) * 14, coreRGB[2] + ring * 0.6 + (n - 0.5) * 10, 255);
      }
    }
  }
}

function paintLeaves(data, tileId = 8, baseRGB = [46, 118, 56], poreRGB = [42, 102, 48], seedOff = 0) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 1301 + seedOff);
      const hole = hash2d(x, y, 1302 + seedOff);
      if (hole < 0.13) {
        setPx(data, tileId, x, y, poreRGB[0], poreRGB[1], poreRGB[2], 0);
        continue;
      }
      const hi = hole > 0.78 ? 22 : hole < 0.34 ? -20 : 0;
      setPx(data, tileId, x, y, baseRGB[0] + hi + (n - 0.5) * 18, baseRGB[1] + hi + (n - 0.5) * 28, baseRGB[2] + hi * 0.5 + (n - 0.5) * 16, 255);
    }
  }
}

function paintMarble(data, tileId = 9) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const border = x === 0 || x === 15 || y === 0 || y === 15;
      const n = hash2d(x, y, 1401);
      const vein = Math.abs(Math.sin(x * 0.42 + y * 0.31 + n * 0.6));
      let r = 232 + (n - 0.5) * 12;
      let g = 238 + (n - 0.5) * 10;
      let b = 248 + (n - 0.5) * 8;
      if (vein < 0.14) { r -= 24; g -= 16; b -= 10; }
      if (border) {
        const bevel = x === 0 || y === 0 ? 10 : -24;
        r += bevel; g += bevel; b += bevel * 0.8;
      }
      setPx(data, tileId, x, y, r, g, b, 255);
    }
  }
}

function paintGlass(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const rim = x === 0 || x === 15 || y === 0 || y === 15;
      const innerRim = x === 1 || x === 14 || y === 1 || y === 14;
      const glint = (x + y === 6 && x >= 2 && x <= 4) || (x + y === 7 && x >= 3 && x <= 5) || (x + y === 22 && x >= 11 && x <= 12);
      if (rim) setPx(data, 10, x, y, 198, 224, 248, 236);
      else if (glint) setPx(data, 10, x, y, 244, 250, 255, 206);
      else if (innerRim) setPx(data, 10, x, y, 134, 194, 230, 108);
      else setPx(data, 10, x, y, 148, 212, 242, 56);
    }
  }
}

function paintLantern(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const frame = x <= 1 || x >= 14 || y <= 1 || y >= 14 || ((x === 2 || x === 13) && (y === 2 || y === 13));
      const rib = (x === 7 || x === 8) && (y === 2 || y === 13);
      if (frame || rib) {
        const edge = x === 1 || x === 14 || y === 1 || y === 14;
        setPx(data, 11, x, y, edge ? 62 : 24, edge ? 90 : 38, edge ? 132 : 66, 255);
      } else {
        const dx = (x - 7.5) / 6.0;
        const dy = (y - 7.5) / 6.0;
        const d = Math.min(1, Math.sqrt(dx * dx + dy * dy));
        setPx(data, 11, x, y, 244 * (1 - d * 0.78) + 56 * (d * 0.78), 250 * (1 - d * 0.25) + 189 * (d * 0.25), 255, 255);
      }
    }
  }
}

function paintTearsCrystal(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const dx = Math.abs(x - 7.5);
      const dy = Math.abs(y - 7.5);
      const diamond = dx + dy;
      const facet = ((x * 3 + y * 5) % 7) / 7;
      const n = hash2d(x, y, 1601);
      let r = 46 + facet * 44;
      let g = 216 + (n - 0.5) * 32;
      let b = 194 + facet * 42;
      if (diamond < 3.6) { r = 210; g = 255; b = 248; }
      else if (diamond > 10.5) { r = 72 + facet * 50; g = 110 + facet * 30; b = 186 + facet * 40; }
      else if ((x === y || x + y === 15) && diamond < 9.5) { r += 70; g += 38; b += 44; }
      setPx(data, 12, x, y, r, g, b, 255);
    }
  }
}

function paintBedrock(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 1701);
      const patch = hash2d(x >> 1, y >> 1, 1702);
      const v = patch > 0.65 ? 58 + n * 24 : 18 + n * 22;
      setPx(data, 13, x, y, v, v + 2, v + 8, 255);
    }
  }
}

function paintMarbleRune(data) {
  paintMarble(data, 14);
  const runeCoords = [
    [5, 3], [6, 3], [7, 3], [8, 3], [4, 4], [5, 4], [3, 5], [4, 5],
    [3, 6], [4, 6], [3, 7], [4, 7], [3, 8], [4, 8], [3, 9], [4, 9],
    [4, 10], [5, 10], [5, 11], [6, 11], [7, 11], [8, 11],
    [10, 6], [10, 7], [10, 8], [9, 7], [11, 7],
  ];
  for (const [rx, ry] of runeCoords) setPx(data, 14, rx, ry, 56, 232, 198, 255);
}

/* -------------------------------------------------------------------------- */
/* v2 Block Tiles (15..43)                                                    */
/* -------------------------------------------------------------------------- */

function paintCobblestone(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const row = y >> 2;
      const off = (row % 2) * 3;
      const bx = (x + off) % 6;
      const by = y % 4;
      const mortar = bx === 0 || by === 0;
      const cellId = hash2d(((x + off) / 6) | 0, row, 2101);
      const n = hash2d(x, y, 2102);
      let v = mortar ? 68 + n * 16 : 108 + cellId * 38 + (n - 0.5) * 18;
      if (!mortar && (bx === 1 || by === 1)) v += 12;
      setPx(data, 15, x, y, v - 2, v, v + 6, 255);
    }
  }
}

function paintPlanks(data, tileId = 16) {
  for (let y = 0; y < 16; y++) {
    const seamY = y % 4 === 0;
    const plank = y >> 2;
    const tint = (hash2d(plank, 0, 2201) - 0.5) * 16;
    for (let x = 0; x < 16; x++) {
      const jointX = (x + plank * 5) % 8 === 0;
      const n = hash2d(x, y, 2202);
      let r = 172 + tint + (n - 0.5) * 16;
      let g = 136 + tint * 0.85 + (n - 0.5) * 14;
      let b = 88 + tint * 0.65 + (n - 0.5) * 10;
      if (seamY || jointX) { r -= 42; g -= 34; b -= 24; }
      else if (y % 4 === 1) { r += 10; g += 8; b += 6; }
      setPx(data, tileId, x, y, r, g, b, 255);
    }
  }
}

function paintOre(data, tileId, veinPixels, oreRGB, highlightRGB, seedOff) {
  paintStoneBase(data, tileId, seedOff);
  for (const [ox, oy, hi] of veinPixels) {
    const c = hi ? highlightRGB : oreRGB;
    setPx(data, tileId, ox, oy, c[0], c[1], c[2], 255);
  }
}

function paintCraftingTable(data) {
  // Tile 20: Crafting Table Top (3x3 lunar silver grid on dark walnut/moonwood)
  paintPlanks(data, 20);
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const rim = x === 0 || x === 15 || y === 0 || y === 15;
      const gridLine = x === 5 || x === 10 || y === 5 || y === 10;
      if (rim) setPx(data, 20, x, y, 88, 62, 42, 255);
      else if (gridLine) setPx(data, 20, x, y, 198, 220, 242, 255);
      else {
        const idx = tilePixelIndex(20, x, y);
        data[idx] = clampByte(data[idx] * 0.85);
        data[idx + 1] = clampByte(data[idx + 1] * 0.82);
        data[idx + 2] = clampByte(data[idx + 2] * 0.86);
      }
    }
  }
  // Corner moonstone studs
  for (const [cx, cy] of [[1, 1], [14, 1], [1, 14], [14, 14]]) {
    setPx(data, 20, cx, cy, 56, 232, 198, 255);
  }

  // Tile 21: Crafting Table Side (planks + framed moonstone band + tool icons)
  paintPlanks(data, 21);
  for (let x = 0; x < 16; x++) {
    setPx(data, 21, x, 0, 74, 52, 34, 255);
    setPx(data, 21, x, 1, 108, 78, 52, 255);
    setPx(data, 21, x, 2, 186, 214, 236, 255);
    setPx(data, 21, x, 15, 74, 52, 34, 255);
  }
  // Hanging hammer & saw silhouettes
  for (let y = 5; y <= 11; y++) {
    setPx(data, 21, 4, y, 78, 54, 34, 255);
    setPx(data, 21, 11, y, 182, 198, 216, 255);
  }
  for (let x = 3; x <= 6; x++) setPx(data, 21, x, 5, 196, 212, 228, 255);
  setPx(data, 21, 10, 6, 182, 198, 216, 255);
  setPx(data, 21, 10, 8, 182, 198, 216, 255);
  setPx(data, 21, 10, 10, 182, 198, 216, 255);
}

function paintFurnace(data) {
  // Tile 24: Furnace Side & Tile 25: Furnace Top (dressed moon-basalt masonry)
  for (const tid of [24, 25, 22, 23]) {
    for (let y = 0; y < 16; y++) {
      for (let x = 0; x < 16; x++) {
        const rim = x === 0 || x === 15 || y === 0 || y === 15;
        const seam = tid === 25 ? (x === 7 || y === 7) : (y === 5 || y === 11 || ((x + (y >> 2) * 4) % 8 === 0));
        const n = hash2d(x, y, 2500 + tid);
        let v = rim ? 76 : seam ? 82 : 114 + (n - 0.5) * 20;
        setPx(data, tid, x, y, v - 4, v, v + 10, 255);
      }
    }
  }

  // Tile 22: Furnace Idle front (upper grate + dark lower hearth)
  for (let y = 3; y <= 6; y++) {
    for (let x = 3; x <= 12; x++) {
      const bar = x === 6 || x === 9;
      setPx(data, 22, x, y, bar ? 78 : 26, bar ? 84 : 30, bar ? 96 : 42, 255);
    }
  }
  for (let y = 9; y <= 13; y++) {
    for (let x = 4; x <= 11; x++) {
      const arch = y === 9 && (x === 4 || x === 11);
      if (!arch) setPx(data, 22, x, y, 20, 24, 34, 255);
    }
  }

  // Tile 23: Furnace Lit front (burning silverfire cyan + gold embers!)
  for (let y = 3; y <= 6; y++) {
    for (let x = 3; x <= 12; x++) {
      const bar = x === 6 || x === 9;
      setPx(data, 23, x, y, bar ? 86 : 44, bar ? 96 : 126, bar ? 116 : 158, 255);
    }
  }
  for (let y = 9; y <= 13; y++) {
    for (let x = 4; x <= 11; x++) {
      const arch = y === 9 && (x === 4 || x === 11);
      if (arch) continue;
      const center = 1 - Math.abs(x - 7.5) / 4.2;
      if (y >= 12) setPx(data, 23, x, y, 252, 186 + center * 45, 72, 255);
      else if (y === 11) setPx(data, 23, x, y, 90 + center * 140, 230, 248, 255);
      else setPx(data, 23, x, y, 56, 214 + center * 35, 250, 255);
    }
  }
}

function paintChest(data) {
  // Tiles 26 (Front), 27 (Side), 28 (Top)
  for (const tid of [26, 27, 28]) {
    for (let y = 0; y < 16; y++) {
      for (let x = 0; x < 16; x++) {
        const rim = x <= 1 || x >= 14 || y <= 1 || y >= 14;
        const n = hash2d(x, y, 2700 + tid);
        if (rim) {
          // Silver-iron reinforcement band
          setPx(data, tid, x, y, 132 + (n - 0.5) * 18, 148 + (n - 0.5) * 18, 174 + (n - 0.5) * 18, 255);
        } else {
          const plankLine = tid === 28 ? (y % 4 === 0) : (y === 5 || y % 4 === 0);
          let r = 148 + (n - 0.5) * 16;
          let g = 104 + (n - 0.5) * 14;
          let b = 62 + (n - 0.5) * 10;
          if (plankLine) { r -= 34; g -= 24; b -= 16; }
          setPx(data, tid, x, y, r, g, b, 255);
        }
      }
    }
  }
  // Chest Front lid seam + glowing moonstone clasp
  for (let x = 1; x <= 14; x++) setPx(data, 26, x, 5, 42, 48, 66, 255);
  for (let y = 4; y <= 7; y++) {
    for (let x = 6; x <= 9; x++) {
      const inner = x >= 7 && x <= 8 && y >= 5 && y <= 6;
      setPx(data, 26, x, y, inner ? 56 : 210, inner ? 232 : 226, inner ? 198 : 244, 255);
    }
  }
}

function paintTorch(data) {
  // Tile 29: Cross-quad cutout Torch (alpha=0 background, wooden shaft + bright silverfire/amber flame)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      setPx(data, 29, x, y, 240, 220, 140, 0);
    }
  }
  // Wooden shaft (x=7..8, y=6..15)
  for (let y = 6; y < 16; y++) {
    setPx(data, 29, 7, y, 138, 96, 56, 255);
    setPx(data, 29, 8, y, 108, 74, 42, 255);
  }
  // Collar
  setPx(data, 29, 6, 6, 86, 102, 128, 255);
  setPx(data, 29, 9, 6, 86, 102, 128, 255);
  // Bright torch flame (y=2..5)
  setPx(data, 29, 7, 2, 232, 252, 255, 255);
  setPx(data, 29, 8, 2, 255, 248, 200, 255);
  setPx(data, 29, 6, 3, 255, 212, 92, 255);
  setPx(data, 29, 7, 3, 255, 252, 224, 255);
  setPx(data, 29, 8, 3, 180, 248, 255, 255);
  setPx(data, 29, 9, 3, 255, 202, 82, 255);
  setPx(data, 29, 6, 4, 252, 174, 62, 255);
  setPx(data, 29, 7, 4, 255, 238, 152, 255);
  setPx(data, 29, 8, 4, 255, 232, 134, 255);
  setPx(data, 29, 9, 4, 244, 156, 54, 255);
  setPx(data, 29, 7, 5, 228, 126, 44, 255);
  setPx(data, 29, 8, 5, 228, 126, 44, 255);
}

function paintDoors(data) {
  // Tile 30: Door Lower (solid moonwood panel + hinges + silver handle)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const frame = x <= 1 || x >= 14 || y === 0 || y >= 14;
      const n = hash2d(x, y, 3001);
      const vBar = x === 7 || x === 8;
      let r = frame ? 104 : vBar ? 116 : 154 + (n - 0.5) * 14;
      let g = frame ? 74 : vBar ? 82 : 114 + (n - 0.5) * 12;
      let b = frame ? 46 : vBar ? 52 : 70 + (n - 0.5) * 10;
      setPx(data, 30, x, y, r, g, b, 255);
    }
  }
  // Iron hinges + handle
  for (const hy of [3, 4, 11, 12]) {
    setPx(data, 30, 1, hy, 170, 186, 206, 255);
    setPx(data, 30, 2, hy, 140, 156, 176, 255);
  }
  setPx(data, 30, 12, 2, 56, 232, 198, 255);
  setPx(data, 30, 12, 3, 214, 232, 248, 255);

  // Tile 31: Door Upper (framed moonwood with cutout window apertures!)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const winLeft = x >= 3 && x <= 6 && y >= 3 && y <= 11;
      const winRight = x >= 9 && x <= 12 && y >= 3 && y <= 11;
      if ((winLeft || winRight) && y !== 7) {
        setPx(data, 31, x, y, 152, 206, 232, 0);
      } else {
        const frame = x <= 1 || x >= 14 || y <= 1 || y >= 14;
        const n = hash2d(x, y, 3101);
        const r = (frame ? 104 : 152) + (n - 0.5) * 14;
        const g = (frame ? 74 : 112) + (n - 0.5) * 12;
        const b = (frame ? 46 : 68) + (n - 0.5) * 10;
        setPx(data, 31, x, y, r, g, b, 255);
      }
    }
  }
}

function paintSnow(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 3201);
      const glint = hash2d(x, y, 3202) > 0.9 ? 14 : 0;
      setPx(data, 32, x, y, 226 + (n - 0.5) * 16 + glint, 236 + (n - 0.5) * 14 + glint, 250 + (n - 0.5) * 8, 255);
    }
  }
}

function paintSandstone(data) {
  // Tile 36: Sandstone Top, Tile 37: Sandstone Side (red-violet Starlight Canyon strata)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 3601);
      setPx(data, 36, x, y, 178 + (n - 0.5) * 20, 96 + (n - 0.5) * 16, 114 + (n - 0.5) * 18, 255);
    }
  }
  const strata = [
    [186, 102, 118],
    [156, 76, 104],
    [198, 122, 128],
    [134, 66, 98],
  ];
  for (let y = 0; y < 16; y++) {
    const col = strata[(y >> 2) % strata.length];
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 3701);
      const line = y % 4 === 0 ? -16 : 0;
      setPx(data, 37, x, y, col[0] + line + (n - 0.5) * 16, col[1] + line * 0.7 + (n - 0.5) * 14, col[2] + line * 0.7 + (n - 0.5) * 16, 255);
    }
  }
}

function paintStarlightSand(data) {
  for (let y = 0; y < 16; y++) {
    const wave = Math.sin((y / 16) * Math.PI * 4) * 6;
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 3801);
      const star = hash2d(x, y, 3802) > 0.92;
      if (star) setPx(data, 38, x, y, 224, 246, 255, 255);
      else setPx(data, 38, x, y, 192 + wave + (n - 0.5) * 20, 156 + wave + (n - 0.5) * 18, 210 + wave + (n - 0.5) * 20, 255);
    }
  }
}

function paintCactus(data) {
  // Tile 39: Cactus Side (glowing turquoise-emerald ridges with pale spines)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const rib = x % 4 === 0;
      const spine = (x % 4 === 2) && (y % 5 === 2);
      const n = hash2d(x, y, 3901);
      if (spine) setPx(data, 39, x, y, 212, 252, 242, 255);
      else if (rib) setPx(data, 39, x, y, 26, 118, 96, 255);
      else setPx(data, 39, x, y, 44 + (n - 0.5) * 14, 184 + (n - 0.5) * 24, 152 + (n - 0.5) * 18, 255);
    }
  }
  // Tile 40: Cactus Top
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const d = Math.hypot(x - 7.5, y - 7.5);
      const glow = d < 3.0;
      const n = hash2d(x, y, 4001);
      if (glow) setPx(data, 40, x, y, 116, 252, 224, 255);
      else setPx(data, 40, x, y, 38 + (n - 0.5) * 14, 168 + (n - 0.5) * 20, 138 + (n - 0.5) * 16, 255);
    }
  }
}

function paintMoonflower(data) {
  // Tile 41: Cutout Moonflower
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) setPx(data, 41, x, y, 56, 210, 190, 0);
  }
  for (let y = 8; y < 16; y++) {
    setPx(data, 41, 7, y, 52, 152, 86, 255);
    setPx(data, 41, 8, y, 42, 132, 74, 255);
  }
  setPx(data, 41, 6, 11, 62, 174, 98, 255);
  setPx(data, 41, 9, 12, 62, 174, 98, 255);
  const petals = [
    [7, 3], [8, 3], [6, 4], [9, 4], [5, 5], [10, 5],
    [5, 6], [10, 6], [6, 7], [9, 7], [7, 7], [8, 7],
  ];
  for (const [px, py] of petals) setPx(data, 41, px, py, 168, 246, 255, 255);
  for (const [cx, cy] of [[7, 5], [8, 5], [7, 6], [8, 6], [6, 5], [9, 5], [6, 6], [9, 6]]) {
    setPx(data, 41, cx, cy, 56, 232, 198, 255);
  }
  setPx(data, 41, 7, 5, 244, 254, 255, 255);
}

function paintStarroot(data) {
  // Tile 42: Cutout Starroot plant
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) setPx(data, 42, x, y, 160, 120, 220, 0);
  }
  // Bulbous purple-gold root + leafy fronds
  for (let y = 10; y <= 14; y++) {
    for (let x = 6; x <= 9; x++) {
      setPx(data, 42, x, y, 174, 114, 226, 255);
    }
  }
  setPx(data, 42, 7, 11, 252, 212, 112, 255);
  setPx(data, 42, 8, 12, 252, 212, 112, 255);
  for (const [fx, fy] of [
    [7, 9], [8, 9], [6, 8], [9, 8], [5, 7], [10, 7],
    [7, 7], [8, 7], [7, 6], [8, 6], [4, 6], [11, 6], [7, 5],
  ]) {
    setPx(data, 42, fx, fy, 74, 186, 134, 255);
  }
}

function paintGlowWool(data) {
  // Tile 43: Soft luminescent pale-aquamarine woven wool
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const weave = ((x >> 1) + (y >> 1)) % 2 === 0 ? 10 : -8;
      const n = hash2d(x, y, 4301);
      setPx(data, 43, x, y, 206 + weave + (n - 0.5) * 14, 240 + weave + (n - 0.5) * 12, 236 + weave + (n - 0.5) * 12, 255);
    }
  }
}

function paintFallbackReserved(data) {
  for (let tid = 44; tid < TILE_CRACK_BASE; tid++) {
    for (let y = 0; y < 16; y++) {
      for (let x = 0; x < 16; x++) {
        const chk = ((x >> 2) + (y >> 2)) % 2 === 0;
        setPx(data, tid, x, y, chk ? 24 : 48, chk ? 38 : 74, chk ? 68 : 118, 255);
      }
    }
  }
}

/* -------------------------------------------------------------------------- */
/* 4-Stage Break Crack Overlay Decals (Tiles 60..63)                          */
/* -------------------------------------------------------------------------- */

function paintCrackDecals(data) {
  const crackSegments = [
    // Stage 1 (25%)
    [[7, 7], [8, 7], [8, 8], [7, 8], [6, 6], [9, 8], [7, 9], [9, 9]],
    // Stage 2 (50%)
    [[5, 5], [6, 5], [10, 8], [11, 9], [6, 10], [5, 11], [8, 5], [9, 4], [4, 7], [11, 6]],
    // Stage 3 (75%)
    [[4, 4], [3, 3], [12, 10], [13, 11], [4, 12], [3, 13], [10, 3], [11, 2], [3, 7], [2, 8], [12, 5], [13, 5], [8, 11], [8, 12], [7, 3]],
    // Stage 4 (100%)
    [[2, 2], [1, 2], [14, 12], [14, 13], [2, 14], [12, 2], [13, 1], [1, 9], [14, 4], [9, 13], [10, 14], [6, 2], [5, 1], [1, 5], [14, 9], [7, 14]],
  ];

  for (let stage = 0; stage < 4; stage++) {
    const tid = TILE_CRACK_BASE + stage;
    for (let y = 0; y < 16; y++) {
      for (let x = 0; x < 16; x++) setPx(data, tid, x, y, 8, 12, 22, 0);
    }
    const activePts = [];
    for (let s = 0; s <= stage; s++) {
      for (const pt of crackSegments[s]) activePts.push(pt);
    }
    // Outer soft dark rim + deep obsidian crack core
    for (const [cx, cy] of activePts) {
      for (const [ox, oy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
        const nx = cx + ox;
        const ny = cy + oy;
        if (nx >= 0 && nx < 16 && ny >= 0 && ny < 16) {
          const idx = tilePixelIndex(tid, nx, ny);
          if (data[idx + 3] < 120) {
            setPx(data, tid, nx, ny, 14, 18, 30, 120 + stage * 22);
          }
        }
      }
    }
    for (const [cx, cy] of activePts) {
      setPx(data, tid, cx, cy, 5, 7, 14, 225 + stage * 8);
    }
  }
}

/**
 * Fill each tile's 8-texel surrounding gutter by clamping/wrapping edge texels so
 * WebGL2 mipmaps never bleed across neighboring tiles.
 */
function extrudeTileGutters(data) {
  for (let tileId = 0; tileId < TOTAL_TILES; tileId++) {
    const cellX = (tileId % TILES_PER_ROW) * TILE_CELL;
    const cellY = Math.floor(tileId / TILES_PER_ROW) * TILE_CELL;
    const wrapTile = tileId === 5; // Water wraps smoothly
    for (let cy = 0; cy < TILE_CELL; cy++) {
      const sy = wrapTile
        ? (((cy - TILE_PAD) % TILE_SIZE) + TILE_SIZE) % TILE_SIZE
        : Math.max(0, Math.min(TILE_SIZE - 1, cy - TILE_PAD));
      for (let cx = 0; cx < TILE_CELL; cx++) {
        if (cx >= TILE_PAD && cx < TILE_PAD + TILE_SIZE && cy >= TILE_PAD && cy < TILE_PAD + TILE_SIZE) {
          continue;
        }
        const sx = wrapTile
          ? (((cx - TILE_PAD) % TILE_SIZE) + TILE_SIZE) % TILE_SIZE
          : Math.max(0, Math.min(TILE_SIZE - 1, cx - TILE_PAD));
        const src = ((cellY + TILE_PAD + sy) * ATLAS_SIZE + (cellX + TILE_PAD + sx)) * 4;
        const dst = ((cellY + cy) * ATLAS_SIZE + (cellX + cx)) * 4;
        data[dst] = data[src];
        data[dst + 1] = data[src + 1];
        data[dst + 2] = data[src + 2];
        data[dst + 3] = data[src + 3];
      }
    }
  }
}

/**
 * Generates the raw 256×256 RGBA padded pixel buffer for WebGL2 mipmapped texture upload.
 */
export function buildAtlasPixels() {
  const data = new Uint8Array(ATLAS_SIZE * ATLAS_SIZE * 4);
  // v1 tiles 0..14
  paintGrassTop(data);
  paintGrassSide(data);
  paintDirt(data, 2);
  paintStoneBase(data, 3, 0);
  paintSand(data);
  paintWater(data);
  paintWoodSide(data, 6, 104, 74, 46, 0);
  paintWoodTop(data, 7, [84, 58, 36], [176, 140, 92], 0);
  paintLeaves(data, 8, [46, 118, 56], [42, 102, 48], 0);
  paintMarble(data, 9);
  paintGlass(data);
  paintLantern(data);
  paintTearsCrystal(data);
  paintBedrock(data);
  paintMarbleRune(data);

  // v2 block tiles 15..43
  paintCobblestone(data);
  paintPlanks(data, 16);
  paintOre(
    data,
    17,
    [[3, 3, 0], [4, 3, 1], [4, 4, 0], [5, 4, 0], [10, 5, 0], [11, 5, 1], [11, 6, 0], [6, 10, 0], [7, 10, 1], [7, 11, 0], [8, 11, 0], [12, 12, 0]],
    [28, 30, 36],
    [54, 58, 66],
    170
  );
  paintOre(
    data,
    18,
    [[3, 4, 0], [4, 4, 1], [5, 4, 0], [4, 5, 0], [10, 3, 0], [11, 4, 1], [10, 4, 0], [6, 9, 0], [7, 9, 1], [7, 10, 0], [11, 11, 1], [12, 11, 0]],
    [194, 142, 112],
    [232, 194, 158],
    180
  );
  paintOre(
    data,
    19,
    [[3, 3, 1], [4, 4, 0], [5, 4, 1], [10, 4, 1], [11, 5, 0], [10, 5, 0], [5, 10, 0], [6, 10, 1], [7, 11, 0], [11, 11, 1], [12, 12, 0]],
    [144, 178, 224],
    [220, 240, 255],
    190
  );
  paintCraftingTable(data);
  paintFurnace(data);
  paintChest(data);
  paintTorch(data);
  paintDoors(data);
  paintSnow(data);
  paintWoodSide(data, 33, 86, 94, 114, 330);
  paintWoodTop(data, 34, [66, 74, 92], [164, 172, 188], 340);
  paintLeaves(data, 35, [52, 104, 124], [42, 86, 104], 350);
  paintSandstone(data);
  paintStarlightSand(data);
  paintCactus(data);
  paintMoonflower(data);
  paintStarroot(data);
  paintGlowWool(data);
  paintFallbackReserved(data);
  paintCrackDecals(data);

  extrudeTileGutters(data);
  return data;
}

const tileUrlCache = new Map();
const itemUrlCache = new Map();

/**
 * Renders a single 16×16 tile (from inside its padded 32×32 cell) onto an offscreen canvas
 * and returns a crisp data URL for HUD & inventory icons.
 */
export function renderTileIconDataUrl(atlasPixels, tileId) {
  if (typeof document === "undefined") return "";
  const safeId = Math.max(0, Math.min(TOTAL_TILES - 1, tileId | 0));
  if (tileUrlCache.has(safeId)) return tileUrlCache.get(safeId);
  const canvas = document.createElement("canvas");
  canvas.width = TILE_SIZE;
  canvas.height = TILE_SIZE;
  const ctx = canvas.getContext("2d");
  const img = ctx.createImageData(TILE_SIZE, TILE_SIZE);
  const tx = (safeId % TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  const ty = Math.floor(safeId / TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  for (let y = 0; y < TILE_SIZE; y++) {
    for (let x = 0; x < TILE_SIZE; x++) {
      const src = ((ty + y) * ATLAS_SIZE + (tx + x)) * 4;
      const dst = (y * TILE_SIZE + x) * 4;
      img.data[dst] = atlasPixels[src];
      img.data[dst + 1] = atlasPixels[src + 1];
      img.data[dst + 2] = atlasPixels[src + 2];
      img.data[dst + 3] = safeId === 10 ? Math.max(atlasPixels[src + 3], 130) : atlasPixels[src + 3];
    }
  }
  ctx.putImageData(img, 0, 0);
  const url = canvas.toDataURL();
  tileUrlCache.set(safeId, url);
  return url;
}

const TIER_COLORS = {
  wood: ["#b88754", "#8a6036"],
  stone: ["#9aa3b2", "#677080"],
  moonsteel: ["#8cb8f2", "#dcecff"],
  silverfire: ["#38e8c6", "#9ef9ff"],
};

function drawCustomItemSprite(id) {
  if (typeof document === "undefined") return "";
  if (itemUrlCache.has(id)) return itemUrlCache.get(id);
  const canvas = document.createElement("canvas");
  canvas.width = 16;
  canvas.height = 16;
  const ctx = canvas.getContext("2d");
  const px = (x, y, col) => {
    ctx.fillStyle = col;
    ctx.fillRect(x, y, 1, 1);
  };

  const lower = String(id || "").toLowerCase();
  const tierKey = lower.includes("silverfire")
    ? "silverfire"
    : lower.includes("moonsteel")
    ? "moonsteel"
    : lower.includes("stone")
    ? "stone"
    : "wood";
  const [c1, c2] = TIER_COLORS[tierKey];

  if (lower.includes("pickaxe")) {
    for (let i = 0; i < 9; i++) px(3 + i, 12 - i, "#91643b");
    for (const [x, y] of [[5, 2], [6, 2], [7, 2], [8, 2], [9, 2], [10, 3], [11, 3], [12, 4], [12, 5], [13, 6], [13, 7], [13, 8]]) {
      px(x, y, c1);
    }
    for (const [x, y] of [[6, 3], [7, 3], [8, 3], [9, 3], [10, 4], [11, 4], [11, 5], [12, 6], [12, 7]]) {
      px(x, y, c2);
    }
  } else if (lower.includes("axe")) {
    for (let i = 0; i < 10; i++) px(3 + i, 12 - i, "#91643b");
    for (const [x, y] of [[8, 2], [9, 2], [10, 2], [7, 3], [8, 3], [9, 3], [10, 3], [11, 3], [8, 4], [9, 4], [10, 4], [11, 4], [11, 5], [12, 5], [12, 6]]) {
      px(x, y, (x + y) % 2 === 0 ? c1 : c2);
    }
  } else if (lower.includes("shovel")) {
    for (let i = 0; i < 9; i++) px(3 + i, 12 - i, "#91643b");
    for (let y = 2; y <= 5; y++) for (let x = 10; x <= 13; x++) px(x, y, (x === 10 || y === 2) ? c2 : c1);
  } else if (lower.includes("sword")) {
    for (let i = 0; i < 9; i++) {
      px(6 + i, 9 - i, c1);
      if (i < 8) px(6 + i, 8 - i, c2);
    }
    for (const [x, y] of [[4, 9], [5, 10], [6, 11], [7, 12]]) px(x, y, "#dce7f5");
    px(4, 11, "#91643b");
    px(3, 12, "#91643b");
    px(2, 13, c2);
  } else if (lower === "stick") {
    for (let i = 0; i < 10; i++) {
      px(3 + i, 12 - i, i % 2 === 0 ? "#a8794a" : "#7e5630");
    }
  } else if (lower.includes("ingot")) {
    const colA = lower.includes("silverfire") ? "#38e8c6" : lower.includes("moonsteel") ? "#9cc6ff" : "#d8dfe8";
    const colB = lower.includes("silverfire") ? "#9ef9ff" : lower.includes("moonsteel") ? "#dcecff" : "#9ba6b8";
    for (let y = 6; y <= 10; y++) {
      for (let x = 3; x <= 12; x++) {
        if ((y === 6 || y === 10) && (x === 3 || x === 12)) continue;
        px(x, y, y <= 7 ? colB : colA);
      }
    }
  } else if (lower.includes("coal")) {
    for (let y = 4; y <= 11; y++) {
      for (let x = 4; x <= 11; x++) {
        if (Math.hypot(x - 7.5, y - 7.5) < 4.2) px(x, y, (x + y) % 3 === 0 ? "#454c5c" : "#1f242e");
      }
    }
  } else if (lower.includes("raw_")) {
    const colA = lower.includes("moonsteel") ? "#90b8f0" : "#cf9a78";
    const colB = lower.includes("moonsteel") ? "#dbeeff" : "#f0c8a8";
    for (let y = 4; y <= 11; y++) {
      for (let x = 4; x <= 11; x++) {
        if (Math.hypot(x - 7.5, y - 7.5) < 4.3) px(x, y, (x * 3 + y) % 4 === 0 ? colB : colA);
      }
    }
  } else if (lower.includes("shard") || lower.includes("wisp")) {
    for (let y = 3; y <= 12; y++) {
      for (let x = 5; x <= 10; x++) {
        if (Math.abs(x - 7.5) + Math.abs(y - 7.5) < 4.8) px(x, y, y < 7 ? "#d6fff8" : "#38e8c6");
      }
    }
  } else if (lower.includes("mutton") || lower.includes("berry") || lower.includes("starroot")) {
    const foodCol = lower.includes("berry")
      ? ["#68e8d8", "#2fa4b8"]
      : lower.includes("starroot")
      ? ["#fbbf24", "#a78bfa"]
      : lower.includes("raw")
      ? ["#e87b92", "#ff9db0"]
      : ["#d48a46", "#f5be78"];
    for (let y = 4; y <= 11; y++) {
      for (let x = 4; x <= 11; x++) {
        if (Math.hypot(x - 7.5, y - 7.5) < 4.2) px(x, y, y < 7 ? foodCol[1] : foodCol[0]);
      }
    }
  } else if (lower.includes("gel")) {
    for (let y = 5; y <= 12; y++) {
      for (let x = 4; x <= 11; x++) {
        if (Math.hypot(x - 7.5, y - 8.5) < 4.2) px(x, y, y < 8 ? "#c4b5fd" : "#7c3aed");
      }
    }
  } else if (lower.includes("bone")) {
    for (let i = 0; i < 8; i++) px(4 + i, 11 - i, "#dbe6f4");
    for (const [x, y] of [[3, 10], [3, 12], [5, 12], [11, 3], [12, 4], [12, 5]]) px(x, y, "#f0f5fc");
  } else {
    // Generic luminous rune token
    for (let y = 4; y <= 11; y++) {
      for (let x = 4; x <= 11; x++) px(x, y, (x + y) % 2 === 0 ? "#38bdf8" : "#1e3254");
    }
  }

  const url = canvas.toDataURL();
  itemUrlCache.set(id, url);
  return url;
}

/**
 * Renders either a block atlas tile icon or a procedural 16×16 item/tool sprite.
 */
export function renderItemIconDataUrl(atlasPixels, slot) {
  if (!slot) return "";
  if (typeof slot.blockId === "number" && slot.blockId > 0) {
    const face = BLOCK_FACE_TILES[slot.blockId];
    const tile = typeof slot.tile === "number" && slot.tile >= 0 ? slot.tile : face ? face.side : 1;
    return renderTileIconDataUrl(atlasPixels, tile);
  }
  if (typeof slot.tile === "number" && slot.tile >= 0 && slot.tile < 44 && !slot.isTool && !slot.isFood) {
    return renderTileIconDataUrl(atlasPixels, slot.tile);
  }
  return drawCustomItemSprite(slot.id || slot.name || "item");
}
