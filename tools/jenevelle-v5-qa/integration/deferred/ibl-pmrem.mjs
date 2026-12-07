// Deferred v5 module (NEVER eagerly imported in initial closure): IBL / RGBE / PMREM.
// Populated with compiled `v5_ibl` environment preflight and bake outputs in Wave 2 (`N04-B`).

export const DEFERRED_KIND = "ibl_pmrem";
export const HALF_FLOAT_CLAMP_LIMIT = 65504;
export const ANALYTIC_HEMISPHERE_FALLBACK = Object.freeze({
  skyRgb: [0.32, 0.44, 0.68],
  groundRgb: [0.14, 0.13, 0.12],
});
