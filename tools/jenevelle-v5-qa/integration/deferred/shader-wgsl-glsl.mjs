// Deferred v5 module (NEVER eagerly imported in initial closure): WGSL / GLSL ES 3.00 Shader Payloads.
// Populated with full compiled variant IR outputs in Wave 2 (`N02-B`).

export const DEFERRED_KIND = "shader_payload";
export const PORTABLE_MAX_FRAGMENT_UNITS = 16;
export const RESERVED_UNITS = Object.freeze({
  irradiance: 11,
  pmrem: 12,
  brdfLut: 13,
  shadowArray: 14,
  opaqueSnapshot: 15,
});
