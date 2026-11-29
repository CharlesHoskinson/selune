/**
 * SelûneCraft v2 — Thin Texture Atlas & Icon Shim (`web/atlas.js`)
 * Delegates 256×256 RGBA8 atlas synthesis, 16×16 tile extraction, procedural item
 * sprites, and block metadata to compiled pure MoonBit (`./selunecraft_mbt.mjs`).
 */

import {
  mc_atlas_rgba,
  mc_atlas_tile_rgba,
  mc_atlas_item_rgba,
  mc_atlas_meta,
  mc_block_name,
} from "./selunecraft_mbt.mjs";

export const TILE_SIZE = 16;
export const TILE_PAD = 8;
export const TILE_CELL = TILE_SIZE + TILE_PAD * 2; // 32
export const TILES_PER_ROW = 8;
export const ATLAS_SIZE = TILE_CELL * TILES_PER_ROW; // 256
export const TOTAL_TILES = TILES_PER_ROW * TILES_PER_ROW; // 64
export const TILE_CRACK_BASE = 60;

const meta = JSON.parse(mc_atlas_meta());

export const BLOCK_NAMES = meta.blockNames;
export const HOTBAR_ITEMS = meta.hotbarItems;
export const BLOCK_PARTICLE_COLORS = meta.particleColors;
export const BLOCK_FACE_TILES = meta.faceTiles;

export function getBlockName(blockId) {
  return mc_block_name(blockId | 0);
}

export function buildAtlasPixels() {
  return mc_atlas_rgba();
}

const tileUrlCache = new Map();
const itemUrlCache = new Map();

function rgba16ToDataUrl(rgba) {
  if (typeof document === "undefined" || !rgba || rgba.length < TILE_SIZE * TILE_SIZE * 4) return "";
  const canvas = document.createElement("canvas");
  canvas.width = TILE_SIZE;
  canvas.height = TILE_SIZE;
  const ctx = canvas.getContext("2d");
  const img = ctx.createImageData(TILE_SIZE, TILE_SIZE);
  img.data.set(rgba);
  ctx.putImageData(img, 0, 0);
  return canvas.toDataURL();
}

export function renderTileIconDataUrl(_atlasPixels, tileId) {
  if (typeof document === "undefined") return "";
  const safeId = Math.max(0, Math.min(TOTAL_TILES - 1, tileId | 0));
  if (tileUrlCache.has(safeId)) return tileUrlCache.get(safeId);
  const url = rgba16ToDataUrl(mc_atlas_tile_rgba(safeId));
  tileUrlCache.set(safeId, url);
  return url;
}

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
  if (typeof document === "undefined") return "";
  const key = String(slot.id || slot.name || "item");
  if (itemUrlCache.has(key)) return itemUrlCache.get(key);
  const url = rgba16ToDataUrl(mc_atlas_item_rgba(key));
  itemUrlCache.set(key, url);
  return url;
}
