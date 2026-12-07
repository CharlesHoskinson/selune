// Deferred v5 module (NEVER eagerly imported in initial closure): Material & Lighting Evaluation.
// Populated with compiled `v5_material` and `v5_lighting` bindings (`N01-B`, `N03-B`).

export const DEFERRED_KIND = "material_lighting";
export const CANONICAL_MATERIAL_RECORD_BYTES = 256;
export const CANONICAL_LIGHT_RECORD_BYTES = 80;
export const MAX_UV_ENTRIES_PER_MATERIAL = 14;

export const DEFAULT_PBR_MATERIAL = Object.freeze({
  baseColor: [0.84, 0.78, 0.72],
  metallic: 0.28,
  roughness: 0.42,
});

export const DEFAULT_KEY_LIGHT = Object.freeze({
  direction: [0.62, 0.74, 0.56],
  color: [1.35, 1.28, 1.18],
});
