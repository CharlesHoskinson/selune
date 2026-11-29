/**
 * SelûneCraft Procedural Pixel-Art Texture Atlas (128×128 RGBA, 4×4 grid of padded 32×32 cells)
 *
 * Each 16×16 tile sits centered inside a 32×32 cell with an 8-texel edge-clamped
 * gutter on every side. This enables crisp WebGL2 mipmaps (`NEAREST_MIPMAP_LINEAR`)
 * with zero cross-tile bleeding and eliminates mid-distance leaf speckle.
 *
 * Tile ID mapping (GAME-CONTRACT.md):
 *  0 = GRASS_TOP       1 = GRASS_SIDE     2 = DIRT           3 = STONE
 *  4 = SAND            5 = WATER          6 = WOOD_SIDE      7 = WOOD_TOP
 *  8 = LEAVES          9 = MARBLE        10 = GLASS         11 = LANTERN (Silverfire)
 * 12 = TEARS_CRYSTAL  13 = BEDROCK       14 = MARBLE_RUNE   15 = RESERVED
 */

export const TILE_SIZE = 16;
export const TILE_PAD = 8;
export const TILE_CELL = TILE_SIZE + TILE_PAD * 2; // 32
export const TILES_PER_ROW = 4;
export const ATLAS_SIZE = TILE_CELL * TILES_PER_ROW; // 128 (power-of-2 for clean mipmaps)

export const HOTBAR_ITEMS = [
  { slot: 0, blockId: 1, tileId: 1, name: "Grass" },
  { slot: 1, blockId: 2, tileId: 2, name: "Dirt" },
  { slot: 2, blockId: 3, tileId: 3, name: "Stone" },
  { slot: 3, blockId: 8, tileId: 9, name: "Moon Marble" },
  { slot: 4, blockId: 6, tileId: 6, name: "Timber" },
  { slot: 5, blockId: 7, tileId: 8, name: "Leaves" },
  { slot: 6, blockId: 9, tileId: 10, name: "Starlight Glass" },
  { slot: 7, blockId: 10, tileId: 11, name: "Silverfire Lantern" },
  { slot: 8, blockId: 11, tileId: 12, name: "Tears Crystal" },
];

/**
 * Per-block palette RGB (0..1) for 3D block-break particle bursts.
 */
export const BLOCK_PARTICLE_COLORS = {
  1: [0.36, 0.62, 0.28], // Grass
  2: [0.49, 0.35, 0.23], // Dirt
  3: [0.50, 0.52, 0.56], // Stone
  4: [0.85, 0.78, 0.58], // Sand
  5: [0.16, 0.56, 0.78], // Water
  6: [0.44, 0.31, 0.19], // Timber
  7: [0.22, 0.52, 0.25], // Leaves
  8: [0.90, 0.93, 0.97], // Moon Marble
  9: [0.64, 0.85, 0.96], // Starlight Glass
  10: [0.36, 0.82, 0.98], // Silverfire Lantern
  11: [0.28, 0.92, 0.82], // Tears Crystal
  12: [0.20, 0.22, 0.26], // Bedrock
};

/**
 * Per-block top/side/bottom tile IDs + material flags for the held-block viewmodel.
 */
export const BLOCK_FACE_TILES = {
  1: { top: 0, side: 1, bottom: 2, emissive: 0.0, translucent: false },
  2: { top: 2, side: 2, bottom: 2, emissive: 0.0, translucent: false },
  3: { top: 3, side: 3, bottom: 3, emissive: 0.0, translucent: false },
  4: { top: 4, side: 4, bottom: 4, emissive: 0.0, translucent: false },
  5: { top: 5, side: 5, bottom: 5, emissive: 0.0, translucent: true },
  6: { top: 7, side: 6, bottom: 7, emissive: 0.0, translucent: false },
  7: { top: 8, side: 8, bottom: 8, emissive: 0.0, translucent: false },
  8: { top: 9, side: 14, bottom: 9, emissive: 0.0, translucent: false },
  9: { top: 10, side: 10, bottom: 10, emissive: 0.0, translucent: true },
  10: { top: 11, side: 11, bottom: 11, emissive: 1.0, translucent: false },
  11: { top: 12, side: 12, bottom: 12, emissive: 1.0, translucent: false },
  12: { top: 13, side: 13, bottom: 13, emissive: 0.0, translucent: false },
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
  const idx = tilePixelIndex(tileId, x, y);
  data[idx] = clampByte(r);
  data[idx + 1] = clampByte(g);
  data[idx + 2] = clampByte(b);
  data[idx + 3] = clampByte(a);
}

function paintGrassTop(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 101);
      const blade = hash2d(x, y, 202);
      let r = 82 + (n - 0.5) * 26;
      let g = 148 + (n - 0.5) * 34;
      let b = 68 + (n - 0.5) * 20;
      if (blade > 0.84) {
        r += 16;
        g += 24;
        b += 10;
      } else if (blade < 0.14) {
        r -= 14;
        g -= 18;
        b -= 10;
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
        r = 148;
        g = 136;
        b = 122;
      } else if (peb < 0.1) {
        r -= 24;
        g -= 18;
        b -= 12;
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
      setPx(
        data,
        1,
        x,
        y,
        78 + (n - 0.5) * 22 + shade,
        144 + (n - 0.5) * 28 + shade,
        66 + (n - 0.5) * 18 + shade,
        255
      );
    }
    if (overhang < 16) {
      const idx = tilePixelIndex(1, x, overhang);
      data[idx] = clampByte(data[idx] - 20);
      data[idx + 1] = clampByte(data[idx + 1] - 16);
      data[idx + 2] = clampByte(data[idx + 2] - 12);
    }
  }
}

function paintStone(data) {
  for (let y = 0; y < 16; y++) {
    const band = ((y >> 2) % 2) * 6;
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 707);
      const crack = hash2d(x >> 1, y, 808);
      const mottling = (hash2d(x >> 2, y >> 2, 819) - 0.5) * 18;
      let v = 122 + band + mottling + (n - 0.5) * 26;
      if ((y % 4 === 0 && crack > 0.45) || (x % 7 === (y >> 2) * 3 % 7 && crack > 0.65)) {
        v -= 28;
      } else if (n > 0.88) {
        v += 18;
      }
      setPx(data, 3, x, y, v - 3, v, v + 7, 255);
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
      if (speck > 0.91) {
        r += 18;
        g += 15;
        b += 12;
      } else if (speck < 0.09) {
        r -= 24;
        g -= 20;
        b -= 15;
      }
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
      setPx(
        data,
        5,
        x,
        y,
        24 + foam + (n - 0.5) * 10,
        126 + foam + ripple * 16 + (n - 0.5) * 14,
        192 + foam * 0.6 + ripple * 14 + (n - 0.5) * 14,
        196
      );
    }
  }
}

function paintWoodSide(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const stripe = hash2d(x, 0, 1101);
      const grain = hash2d(x, y, 1102);
      let r = 104 + (stripe - 0.5) * 32 + (grain - 0.5) * 16;
      let g = 74 + (stripe - 0.5) * 24 + (grain - 0.5) * 12;
      let b = 46 + (stripe - 0.5) * 16 + (grain - 0.5) * 8;
      if (x % 4 === 0 && grain > 0.35) {
        r -= 24;
        g -= 18;
        b -= 12;
      }
      setPx(data, 6, x, y, r, g, b, 255);
    }
  }
}

function paintWoodTop(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const border = x === 0 || x === 15 || y === 0 || y === 15;
      const n = hash2d(x, y, 1201);
      if (border) {
        setPx(data, 7, x, y, 84 + (n - 0.5) * 14, 58 + (n - 0.5) * 10, 36, 255);
      } else {
        const dx = x - 7.5;
        const dy = y - 7.5;
        const dist = Math.sqrt(dx * dx + dy * dy);
        const ring = Math.sin(dist * 2.2) > 0.25 ? -18 : 10;
        setPx(
          data,
          7,
          x,
          y,
          176 + ring + (n - 0.5) * 16,
          140 + ring * 0.8 + (n - 0.5) * 14,
          92 + ring * 0.6 + (n - 0.5) * 10,
          255
        );
      }
    }
  }
}

function paintLeaves(data) {
  // Keep RGB on transparent pores matching rich foliage green so mipmaps stay lush
  // and eliminate white sky speckle at mid/far distances (P1-6).
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const n = hash2d(x, y, 1301);
      const hole = hash2d(x, y, 1302);
      if (hole < 0.13) {
        setPx(data, 8, x, y, 42, 102, 48, 0);
        continue;
      }
      const hi = hole > 0.78 ? 22 : hole < 0.34 ? -20 : 0;
      setPx(
        data,
        8,
        x,
        y,
        46 + hi + (n - 0.5) * 18,
        118 + hi + (n - 0.5) * 28,
        56 + hi * 0.5 + (n - 0.5) * 16,
        255
      );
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
      if (vein < 0.14) {
        r -= 24;
        g -= 16;
        b -= 10;
      }
      if (border) {
        const bevel = x === 0 || y === 0 ? 10 : -24;
        r += bevel;
        g += bevel;
        b += bevel * 0.8;
      }
      setPx(data, tileId, x, y, r, g, b, 255);
    }
  }
}

function paintGlass(data) {
  // Translucent Starlight Glass: crisp silver-blue frame + diagonal specular glint + clear interior (alpha 56/255)
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const rim = x === 0 || x === 15 || y === 0 || y === 15;
      const innerRim = x === 1 || x === 14 || y === 1 || y === 14;
      const glint =
        (x + y === 6 && x >= 2 && x <= 4) ||
        (x + y === 7 && x >= 3 && x <= 5) ||
        (x + y === 22 && x >= 11 && x <= 12);
      if (rim) {
        setPx(data, 10, x, y, 198, 224, 248, 236);
      } else if (glint) {
        setPx(data, 10, x, y, 244, 250, 255, 206);
      } else if (innerRim) {
        setPx(data, 10, x, y, 134, 194, 230, 108);
      } else {
        setPx(data, 10, x, y, 148, 212, 242, 56);
      }
    }
  }
}

function paintLantern(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const frame =
        x === 0 ||
        x === 15 ||
        y === 0 ||
        y === 15 ||
        x === 1 ||
        x === 14 ||
        y === 1 ||
        y === 14 ||
        ((x === 2 || x === 13) && (y === 2 || y === 13));
      const rib = (x === 7 || x === 8) && (y === 2 || y === 13);
      if (frame || rib) {
        const edge = x === 1 || x === 14 || y === 1 || y === 14;
        setPx(data, 11, x, y, edge ? 62 : 24, edge ? 90 : 38, edge ? 132 : 66, 255);
      } else {
        const dx = (x - 7.5) / 6.0;
        const dy = (y - 7.5) / 6.0;
        const d = Math.min(1, Math.sqrt(dx * dx + dy * dy));
        const r = 244 * (1 - d * 0.78) + 56 * (d * 0.78);
        const g = 250 * (1 - d * 0.25) + 189 * (d * 0.25);
        const b = 255;
        setPx(data, 11, x, y, r, g, b, 255);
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
      if (diamond < 3.6) {
        r = 210;
        g = 255;
        b = 248;
      } else if (diamond > 10.5) {
        r = 72 + facet * 50;
        g = 110 + facet * 30;
        b = 186 + facet * 40;
      } else if ((x === y || x + y === 15) && diamond < 9.5) {
        r += 70;
        g += 38;
        b += 44;
      }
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
    [5, 3], [6, 3], [7, 3], [8, 3],
    [4, 4], [5, 4],
    [3, 5], [4, 5],
    [3, 6], [4, 6],
    [3, 7], [4, 7],
    [3, 8], [4, 8],
    [3, 9], [4, 9],
    [4, 10], [5, 10],
    [5, 11], [6, 11], [7, 11], [8, 11],
    [10, 6], [10, 7], [10, 8], [9, 7], [11, 7],
  ];
  for (const [rx, ry] of runeCoords) {
    setPx(data, 14, rx, ry, 56, 232, 198, 255);
  }
}

function paintReserved(data) {
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const chk = ((x >> 2) + (y >> 2)) % 2 === 0;
      setPx(data, 15, x, y, chk ? 20 : 48, chk ? 34 : 74, chk ? 61 : 116, 255);
    }
  }
}

/**
 * Fill each tile's 8-texel surrounding gutter by clamping/wrapping edge texels so
 * WebGL2 mipmaps never bleed across neighboring tiles.
 */
function extrudeTileGutters(data) {
  for (let tileId = 0; tileId < TILES_PER_ROW * TILES_PER_ROW; tileId++) {
    const cellX = (tileId % TILES_PER_ROW) * TILE_CELL;
    const cellY = Math.floor(tileId / TILES_PER_ROW) * TILE_CELL;
    // Water wraps horizontally for smooth scroll; framed tiles clamp cleanly.
    const wrapTile = tileId === 5;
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
 * Generates the raw 128×128 RGBA padded pixel buffer for WebGL2 mipmapped texture upload.
 */
export function buildAtlasPixels() {
  const data = new Uint8Array(ATLAS_SIZE * ATLAS_SIZE * 4);
  paintGrassTop(data);
  paintGrassSide(data);
  paintDirt(data, 2);
  paintStone(data);
  paintSand(data);
  paintWater(data);
  paintWoodSide(data);
  paintWoodTop(data);
  paintLeaves(data);
  paintMarble(data, 9);
  paintGlass(data);
  paintLantern(data);
  paintTearsCrystal(data);
  paintBedrock(data);
  paintMarbleRune(data);
  paintReserved(data);
  extrudeTileGutters(data);
  return data;
}

/**
 * Renders a single 16×16 tile (from inside its padded 32×32 cell) onto an offscreen canvas
 * and returns a crisp data URL for use in the hotbar HUD icons.
 */
export function renderTileIconDataUrl(atlasPixels, tileId) {
  if (typeof document === "undefined") return "";
  const canvas = document.createElement("canvas");
  canvas.width = TILE_SIZE;
  canvas.height = TILE_SIZE;
  const ctx = canvas.getContext("2d");
  const img = ctx.createImageData(TILE_SIZE, TILE_SIZE);
  const tx = (tileId % TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  const ty = Math.floor(tileId / TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  for (let y = 0; y < TILE_SIZE; y++) {
    for (let x = 0; x < TILE_SIZE; x++) {
      const src = ((ty + y) * ATLAS_SIZE + (tx + x)) * 4;
      const dst = (y * TILE_SIZE + x) * 4;
      img.data[dst] = atlasPixels[src];
      img.data[dst + 1] = atlasPixels[src + 1];
      img.data[dst + 2] = atlasPixels[src + 2];
      img.data[dst + 3] = tileId === 10 ? Math.max(atlasPixels[src + 3], 130) : atlasPixels[src + 3];
    }
  }
  ctx.putImageData(img, 0, 0);
  return canvas.toDataURL();
}
