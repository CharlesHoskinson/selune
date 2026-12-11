// Deferred v5 module (NEVER eagerly imported in initial closure): Linear HDR Post-Processing Graph.
// Populated with compiled `v5_postfx` pass graph (`N05-B`).

export const DEFERRED_KIND = "post_pass";
export const POSTFX_EXPOSURE = 1.15;
export const CANONICAL_PASS_ORDER = Object.freeze([
  "skin_stage",
  "shadow_depth",
  "ssao_replay",
  "opaque_masked_msaa",
  "opaque_snapshot_resolve",
  "transmissive_transparent_msaa",
  "final_color_resolve",
  "bloom",
  "tone_mapping",
  "sdr_anti_aliasing",
  "srgb_present",
]);
