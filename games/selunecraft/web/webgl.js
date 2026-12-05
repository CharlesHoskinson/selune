/**
 * SelûneCraft v2 — Thin 9-Pass WebGL2 Renderer Shim (`web/webgl.js`)
 * Delegates all 12 GLSL ES 3.00 shaders, camera/projection/frustum/viewmodel
 * matrices, static GPU meshes, entity instance packing, sky/fog/lunar uniforms,
 * and particle simulation to compiled pure MoonBit (`./selunecraft_mbt.mjs`).
 */

import * as selunecraftMbt from "./selunecraft_mbt.mjs";
import {
  mc_shader_source,
  mc_sky_uniforms,
  mc_lunar_phase_name,
  mc_view_proj_mat4,
  mc_model_mvp_mat4,
  mc_viewmodel_mvp_mat4,
  mc_chunk_visible,
  mc_particles_spawn_break,
  mc_particles_step,
  mc_particles_pack,
  mc_particles_clear,
  mc_static_mesh,
  mc_pack_entities,
  mc_entity_buf,
  mc_held_gear_id,
  mc_gear_mesh,
  mc_gear_mvp_mat4,
  mc_gear_instances,
  mc_gear_model_count,
  mc_gear_glove_id,
  mc_gear_shader,
} from "./selunecraft_mbt.mjs";
import {
  buildAtlasPixels, ATLAS_SIZE, TILE_CELL, TILE_PAD, TILE_SIZE,
  TILES_PER_ROW, TILE_CRACK_BASE, BLOCK_FACE_TILES,
} from "./atlas.js";

export const FLOATS_PER_VERTEX = 11;
const STRIDE_BYTES = FLOATS_PER_VERTEX * 4;
export const PACKED_VERTEX_BYTES = 8;
export const PACKED_VERTEX_U32S = 2;
const MOB_INST_FLOATS = 11;
const ITEM_INST_FLOATS = 6;
const GEAR_INST_FLOATS = 5;
export const MOONGLOW_INST_FLOATS = 5;
const EMPTY_F32 = new Float32Array(0);
const GEAR_MODEL_COUNT = mc_gear_model_count();
const GEAR_GLOVE_ID = mc_gear_glove_id();
const GEAR_ACTIONS = ["idle", "attack", "mine", "use"];
export const LUNAR_PHASE_NAMES = Array.from({ length: 8 }, (_, i) => mc_lunar_phase_name(i));

export function getMoonglowMeshData(id) {
  if (typeof selunecraftMbt.mc_moonglow_mesh === "function") {
    const data = selunecraftMbt.mc_moonglow_mesh(id);
    if (data && data.length > 0) return data;
  }
  return EMPTY_F32;
}

export function batchKey(mesh, material, pass) {
  return ((pass & 0xff) << 20) | ((material & 0x3ff) << 10) | (mesh & 0x3ff);
}

export function groupInstancesByBatch(instances) {
  const groups = new Map();
  if (!instances) return groups;
  for (let i = 0; i < instances.length; i++) {
    const inst = instances[i];
    const key = batchKey(inst.mesh | 0, inst.material | 0, inst.pass | 0);
    let bucket = groups.get(key);
    if (!bucket) {
      bucket = [];
      groups.set(key, bucket);
    }
    bucket.push(inst);
  }
  return groups;
}

export function bloomSupported(floatRt) {
  return Boolean(floatRt);
}

export function checkFloatRenderTargetSupport(gl) {
  if (!gl || typeof gl.getExtension !== "function") return false;
  return Boolean(
    gl.getExtension("EXT_color_buffer_float") ||
    gl.getExtension("EXT_color_buffer_half_float"),
  );
}

export function createPackedChunkVao(gl, packedData) {
  if (!packedData || packedData.byteLength === 0) {
    return { vao: null, vbo: null, vertCount: 0, strideBytes: PACKED_VERTEX_BYTES, packed: true };
  }
  const bytes = packedData instanceof ArrayBuffer
    ? new Uint32Array(packedData)
    : ArrayBuffer.isView(packedData)
      ? (packedData instanceof Uint32Array
          ? packedData
          : new Uint32Array(packedData.buffer, packedData.byteOffset, Math.floor(packedData.byteLength / 4)))
      : new Uint32Array(packedData);
  if (bytes.byteLength % PACKED_VERTEX_BYTES !== 0) {
    throw new RangeError(`Packed chunk vertex buffer byteLength (${bytes.byteLength}) must be a multiple of ${PACKED_VERTEX_BYTES}.`);
  }
  const vao = gl.createVertexArray();
  const vbo = gl.createBuffer();
  gl.bindVertexArray(vao);
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.bufferData(gl.ARRAY_BUFFER, bytes, gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.vertexAttribIPointer(0, 2, gl.UNSIGNED_INT, PACKED_VERTEX_BYTES, 0);
  gl.bindVertexArray(null);
  return { vao, vbo, vertCount: bytes.byteLength / PACKED_VERTEX_BYTES, strideBytes: PACKED_VERTEX_BYTES, packed: true };
}

export function unpackChunkVertex(w0, w1) {
  const u0 = w0 >>> 0;
  const u1 = w1 >>> 0;
  return {
    x: u0 & 0x1f,
    y: (u0 >>> 5) & 0x1f,
    z: (u0 >>> 10) & 0x1f,
    normal: (u0 >>> 15) & 0x7,
    ao: (u0 >>> 18) & 0x3,
    u: (u0 >>> 20) & 0x1f,
    v: (u0 >>> 25) & 0x1f,
    emissive: (u0 >>> 30) & 0x1,
    tile: u1 & 0xfff,
    blockLight: (u1 >>> 12) & 0xf,
    skyLight: (u1 >>> 16) & 0xf,
    pass: (u1 >>> 20) & 0x3,
  };
}

function linkProgramSources(gl, vsSrc, fsSrc, label = "program") {
  const compile = (type, src) => {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
      const info = gl.getShaderInfoLog(sh);
      gl.deleteShader(sh);
      throw new Error(`WebGL2 shader compile error (${label}): ${info}`);
    }
    return sh;
  };
  const vs = compile(gl.VERTEX_SHADER, vsSrc);
  const fs = compile(gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const info = gl.getProgramInfoLog(prog);
    gl.deleteProgram(prog);
    throw new Error(`WebGL2 program link error (${label}): ${info}`);
  }
  return prog;
}

function linkProgram(gl, vsName, fsName, shaderSource = mc_shader_source) {
  return linkProgramSources(gl, shaderSource(vsName), shaderSource(fsName), `${vsName}/${fsName}`);
}

/**
 * Derive the opaque solid-chunk fragment shader from MoonBit's `chunk_fs`.
 * Eliminates every `discard` statement and fixes `u_passMode = 0.0` so GPUs
 * keep Hardware Early-Z enabled across all 49 opaque terrain chunks while
 * preserving exact lighting, emissive, and fog visual parity.
 */
export function buildOpaqueChunkFragmentShader(chunkFsSource = mc_shader_source("chunk_fs")) {
  let src = String(chunkFsSource || "");
  // Remove only conditional blocks that contain `discard;` (crack decal pass & cutout/leaf alpha-test pass)
  src = src.replace(/(?:[ \t]*\/\/[^\n]*\n)?[ \t]*if\s*\([^\n]*\)\s*\{[^}]*\bdiscard\s*;[^}]*\}\n?/g, "");
  // Defensive sweep for any remaining standalone discard statement
  src = src.replace(/^[^\n]*\bdiscard\s*;[^\n]*\n?/gm, "");
  // Constant-fold u_passMode to 0.0 (opaque solid pass) so water/glass/viewmodel branches compile away
  src = src.replace(/uniform\s+float\s+u_passMode\s*;[^\n]*/, "const float u_passMode = 0.0;");
  // Ensure opaque fragment output alpha is 1.0 in solid pass
  src = src.replace(/fragColor\s*=\s*vec4\(\s*litColor\s*,\s*alpha\s*\)\s*;/, "fragColor = vec4(litColor, 1.0);");
  if (/\bdiscard\b/.test(src)) {
    throw new Error("Opaque chunk fragment shader must not contain any discard statement.");
  }
  return src;
}

const getLocs = (gl, prog, names) => Object.fromEntries(names.map((n) => [n, gl.getUniformLocation(prog, "u_" + n)]));

function setAttribs(gl, stride, spec, divisor = 0) {
  for (const [loc, sz, off] of spec) {
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, sz, gl.FLOAT, false, stride, off);
    if (divisor) gl.vertexAttribDivisor(loc, divisor);
  }
}

function makeInstVao(gl, geo, geoSpec, instBytes, instSpec) {
  const vao = gl.createVertexArray(), geoVbo = gl.createBuffer(), instVbo = gl.createBuffer();
  gl.bindVertexArray(vao);
  gl.bindBuffer(gl.ARRAY_BUFFER, geoVbo);
  gl.bufferData(gl.ARRAY_BUFFER, geo, gl.STATIC_DRAW);
  setAttribs(gl, 24, geoSpec);
  gl.bindBuffer(gl.ARRAY_BUFFER, instVbo);
  gl.bufferData(gl.ARRAY_BUFFER, instBytes, gl.DYNAMIC_DRAW);
  setAttribs(gl, instSpec.stride, instSpec.attrs, 1);
  gl.bindVertexArray(null);
  return { vao, instVbo, vertCount: geo.length / 6 };
}

export function normalizeVertexStride11(rawArray, strideHint = 0) {
  if (!rawArray || rawArray.length === 0) return new Float32Array(0);
  const len = rawArray.length;
  let stride = strideHint;
  if (stride !== 10 && stride !== 11) stride = len % 10 === 0 && len % 11 !== 0 ? 10 : 11;
  if (stride === 11) return rawArray instanceof Float32Array ? rawArray : new Float32Array(rawArray);
  const verts = Math.floor(len / 10);
  const out = new Float32Array(verts * 11);
  for (let i = 0; i < verts; i++) {
    const s = i * 10, d = i * 11;
    for (let k = 0; k < 9; k++) out[d + k] = rawArray[s + k];
    const bl = rawArray[s + 9];
    out[d + 9] = bl <= 1.01 ? bl * 15.0 : bl;
    out[d + 10] = 15.0;
  }
  return out;
}

function _cmpDistDesc(a, b) { return b.distSq - a.distSq; }

export class VoxelRenderer {
  constructor(canvas, onContextRestored = null) {
    this.canvas = canvas;
    this.onContextRestored = onContextRestored;
    this.contextLost = false;
    const gl = canvas.getContext("webgl2", { antialias: false, alpha: false, depth: true, stencil: true, powerPreference: "high-performance" });
    if (!gl) throw new Error("WebGL2 context unavailable on this browser/GPU.");
    this.gl = gl;
    this.chunks = new Map();
    this.totalQuads = this.totalGlassQuads = this.totalCutoutQuads = this.totalSolidBlocks = this.activeParticles = 0;
    this.viewmodelBlockId = -1;
    this.viewmodelBuf = null;
    this.renderDistance = 96;
    this.atlasPixels = buildAtlasPixels();
    this.usePackedVertices = false;
    this.packedSubchunks = new Map();
    this.chunkPackedProg = null;
    this.chunkPackedLoc = null;
    this.testMode = false;
    this.submittedBatches = [];
    this.submittedMoonglowPoses = [];
    this.moonglowMeshes = new Map();
    this.moonglowInst = new Float32Array(MOONGLOW_INST_FLOATS);
    this.bloomSupported = false;
    this.bloomEnabled = false;
    this.bloomFallback = false;
    this.bloomFallbackReason = null;
    this.additiveGlowActive = true;
    this._bloomFbo = null;
    this._bloomTex = null;
    this._bloomDepthRbo = null;
    this._bloomProg = null;
    this._bloomVao = null;
    this._bloomLoc = null;
    this._bloomBoundLastFrame = false;
    this._bloomWidth = 0;
    this._bloomHeight = 0;
    this._bloomDepthBlitMode = "d24s8";
    this._bloomDepthBlitChecked = false;
    this._forceBloomAllocFailure = false;
    this._visibleSolidChunks = [];
    this._cutoutChunks = [];
    this._glassChunks = [];
    this._glassPool = [];
    this._waterChunks = [];
    this._waterPool = [];
    this._chunkList = [];
    this._packedList = [];
    this._cutoutUniformsSynced = false;
    this._warmFrameCount = 0;
    this._v3SettleResetDone = false;
    this._lastV3Mode = false;
    this._viewProj = new Float32Array(16);
    this._invViewProj = new Float32Array(16);
    this._eye = new Float32Array(3);
    this._sunDir = new Float32Array(3);
    this._heldGearIds = [0, GEAR_GLOVE_ID];
    this._emptySkyInfo = Object.freeze({});
    this._shrineBloomInst = new Float32Array([
      53.5, 20.0, 64.5, 0.55, 0.0,
      59.5, 20.0, 64.5, 0.55, 0.0,
      53.5, 20.0, 70.5, 0.55, 0.0,
      59.5, 20.0, 70.5, 0.55, 0.0,
    ]);
    this._shrineBloomActiveInst = new Float32Array(20);
    this._renderStats = {
      drawCalls: 0,
      loadedChunks: 0,
      renderedQuads: 0,
      renderedTris: 0,
      glassQuads: 0,
      cutoutQuads: 0,
      solidBlocks: 0,
      activeParticles: 0,
      renderedMobs: 0,
      renderedItems: 0,
      renderedGearDrops: 0,
      renderedMoonglows: 0,
      heldGearId: 0,
      gearAction: "idle",
      lunarPhase: 1,
      passCount: 9,
      bloomEnabled: false,
      bloomActive: false,
      bloomFallback: false,
      additiveGlowActive: true,
      usePackedVertices: false,
      packedSubchunkCount: 0,
      packedDrawCalls: 0,
    };
    this._displayWidth = 0;
    this._displayHeight = 0;
    this._viewportWidth = 0;
    this._viewportHeight = 0;
    this._dpr = 1;
    this._sizeDirty = true;
    this._hasMeasuredSize = false;
    this._resizeObserver = null;
    this._onWindowResize = () => { this._measureCanvasDisplaySize(); };

    this._measureCanvasDisplaySize();
    this._initResizeTracking();
    this._initGpuResources();
    canvas.addEventListener("webglcontextlost", (e) => { e.preventDefault(); this.contextLost = true; });
    canvas.addEventListener("webglcontextrestored", () => {
      this.chunks.clear();
      this._chunkList.length = 0;
      this.packedSubchunks.clear();
      this._packedList.length = 0;
      this.totalQuads = this.totalGlassQuads = this.totalCutoutQuads = this.totalSolidBlocks = 0;
      this.viewmodelBlockId = -1;
      this.viewmodelBuf = null;
      this._initGpuResources();
      this.resize(true);
      this.contextLost = false;
      this.onContextRestored?.();
    });
  }

  _initGpuResources() {
    const gl = this.gl;
    this.atlasTex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, ATLAS_SIZE, ATLAS_SIZE, 0, gl.RGBA, gl.UNSIGNED_BYTE, this.atlasPixels);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 3);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

    this.skyProg = linkProgram(gl, "sky_vs", "sky_fs");
    this.skyVao = gl.createVertexArray();
    this.skyLoc = getLocs(gl, this.skyProg, ["invViewProj", "sunDir", "dayFactor", "lunarPhase", "nightBrightness", "timeSec", "inWater"]);

    const chunkVsSrc = mc_shader_source("chunk_vs");
    const chunkCutoutFsSrc = mc_shader_source("chunk_fs");
    this.chunkOpaqueFsSource = buildOpaqueChunkFragmentShader(chunkCutoutFsSrc);
    this.chunkOpaqueProg = linkProgramSources(gl, chunkVsSrc, this.chunkOpaqueFsSource, "chunk_vs/chunk_opaque_fs");
    this.chunkOpaqueLoc = getLocs(gl, this.chunkOpaqueProg, ["viewProj", "camPos", "atlas", "dayFactor", "daylight", "sunDir", "fogColor", "fogRange", "inWater", "timeSec", "atlasParams"]);

    this.chunkCutoutProg = linkProgramSources(gl, chunkVsSrc, chunkCutoutFsSrc, "chunk_vs/chunk_fs");
    this.chunkCutoutLoc = getLocs(gl, this.chunkCutoutProg, ["viewProj", "camPos", "atlas", "dayFactor", "daylight", "sunDir", "fogColor", "fogRange", "inWater", "timeSec", "passMode", "atlasParams"]);
    this.chunkProg = this.chunkCutoutProg;
    this.chunkLoc = this.chunkCutoutLoc;

    const packedVs = `#version 300 es
precision highp float;
layout(location = 0) in uvec2 a_packed;
uniform mat4 u_viewProj;
uniform vec3 u_subchunkOrigin;
out vec3 v_color;
out vec3 v_worldPos;
out float v_light;
out float v_emissive;
out float v_isGrassSide;
vec3 blockBaseColor(uint tile, uint nIdx) {
  if (tile == 1u) return (nIdx == 2u) ? vec3(0.32, 0.67, 0.29) : vec3(0.50, 0.36, 0.23);
  if (tile == 2u) return vec3(0.50, 0.35, 0.22);
  if (tile == 3u) return vec3(0.52, 0.54, 0.58);
  if (tile == 4u) return vec3(0.84, 0.78, 0.56);
  if (tile == 5u) return vec3(0.18, 0.50, 0.80);
  if (tile == 6u) return (nIdx == 2u || nIdx == 3u) ? vec3(0.58, 0.44, 0.28) : vec3(0.41, 0.28, 0.16);
  if (tile == 7u) return vec3(0.21, 0.53, 0.23);
  if (tile == 8u) return vec3(0.86, 0.89, 0.94);
  if (tile == 9u) return vec3(0.76, 0.88, 0.94);
  if (tile == 10u) return vec3(0.98, 0.86, 0.48);
  if (tile == 11u) return vec3(0.52, 0.86, 0.98);
  if (tile == 12u) return vec3(0.22, 0.23, 0.26);
  if (tile == 13u) return vec3(0.47, 0.48, 0.51);
  if (tile == 14u) return vec3(0.66, 0.50, 0.31);
  if (tile == 15u) return vec3(0.34, 0.36, 0.39);
  if (tile == 16u) return vec3(0.64, 0.56, 0.49);
  if (tile == 17u) return vec3(0.56, 0.68, 0.82);
  if (tile == 18u) return vec3(0.62, 0.43, 0.26);
  if (tile == 19u) return vec3(0.45, 0.46, 0.50);
  if (tile == 20u) return vec3(0.65, 0.47, 0.24);
  if (tile == 21u) return vec3(1.00, 0.82, 0.36);
  if (tile == 22u) return vec3(0.56, 0.38, 0.21);
  if (tile == 23u) return vec3(0.91, 0.94, 0.97);
  if (tile == 24u) return vec3(0.48, 0.46, 0.49);
  if (tile == 25u) return vec3(0.28, 0.50, 0.44);
  if (tile == 26u) return vec3(0.78, 0.52, 0.36);
  if (tile == 27u) return vec3(0.84, 0.84, 0.76);
  if (tile == 28u) return vec3(0.24, 0.64, 0.38);
  if (tile == 29u) return vec3(0.82, 0.88, 0.98);
  if (tile == 30u) return vec3(0.56, 0.88, 0.72);
  if (tile == 31u) return vec3(0.88, 0.94, 0.98);
  return vec3(0.58, 0.60, 0.64);
}
void main() {
  uint w0 = a_packed.x;
  uint w1 = a_packed.y;
  vec3 localPos = vec3(float(w0 & 31u), float((w0 >> 5u) & 31u), float((w0 >> 10u) & 31u));
  uint nIdx = (w0 >> 15u) & 7u;
  uint ao = (w0 >> 18u) & 3u;
  uint tile = w1 & 4095u;
  uint bLight = (w1 >> 12u) & 15u;
  uint sLight = (w1 >> 16u) & 15u;
  float shade = (nIdx == 2u) ? 1.0 : (nIdx == 3u) ? 0.55 : (nIdx <= 1u) ? 0.82 : 0.74;
  float aoF = 1.0 - float(ao) * 0.16;
  v_light = max(float(bLight), float(sLight)) / 15.0 * shade * aoF;
  v_emissive = (tile == 10u || tile == 11u || tile == 21u || tile == 28u || tile == 31u) ? 1.0 : 0.0;
  v_isGrassSide = (tile == 1u && nIdx != 2u && nIdx != 3u) ? 1.0 : 0.0;
  v_color = blockBaseColor(tile, nIdx);
  vec3 worldPos = u_subchunkOrigin + localPos;
  v_worldPos = worldPos;
  gl_Position = u_viewProj * vec4(worldPos, 1.0);
}`;
    const packedFs = `#version 300 es
precision highp float;
in vec3 v_color;
in vec3 v_worldPos;
in float v_light;
in float v_emissive;
in float v_isGrassSide;
uniform float u_daylight;
uniform vec3 u_camPos;
uniform vec3 u_fogColor;
uniform vec2 u_fogRange;
out vec4 fragColor;
void main() {
  vec3 cell = fract(v_worldPos + 1e-4);
  vec3 px = floor(cell * 8.0);
  float grain = fract(sin(dot(px + floor(v_worldPos), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
  vec3 baseCol = v_color;
  if (v_isGrassSide > 0.5 && cell.y > 0.78) {
    baseCol = vec3(0.32, 0.67, 0.29);
  }
  float bevel = (min(min(cell.x, 1.0 - cell.x), min(cell.z, 1.0 - cell.z)) < 0.035 || min(cell.y, 1.0 - cell.y) < 0.035) ? 0.92 : 1.0;
  baseCol *= (0.91 + 0.16 * grain) * bevel;
  float ambient = mix(0.24, 0.34, clamp(u_daylight, 0.0, 1.0));
  float direct = v_light * mix(0.32, 1.0, clamp(u_daylight, 0.0, 1.0));
  vec3 nightTint = mix(vec3(0.76, 0.84, 1.0), vec3(1.0), clamp(u_daylight, 0.0, 1.0));
  vec3 lit = baseCol * max(ambient, direct) * nightTint;
  if (v_emissive > 0.5) {
    lit = max(lit, baseCol * 0.95);
  }
  float dist = length(v_worldPos - u_camPos);
  float fogF = clamp((dist - u_fogRange.x) / max(1.0, u_fogRange.y - u_fogRange.x), 0.0, 1.0);
  fragColor = vec4(mix(lit, u_fogColor, fogF), 1.0);
}`;
    this.chunkPackedProg = linkProgramSources(gl, packedVs, packedFs, "chunk_packed_vs/chunk_packed_fs");
    this.chunkPackedLoc = getLocs(gl, this.chunkPackedProg, ["viewProj", "subchunkOrigin", "daylight", "camPos", "fogColor", "fogRange"]);
    if (!this.chunkPackedLoc.viewProj || !this.chunkPackedLoc.subchunkOrigin) {
      throw new Error("chunkPackedProg missing required uniform locations");
    }

    const unitCubeNorm = mc_static_mesh(0, 0);

    this.mobProg = linkProgram(gl, "mob_vs", "mob_fs");
    this.mobLoc = getLocs(gl, this.mobProg, ["viewProj", "camPos", "daylight", "fogColor", "fogRange", "inWater"]);
    this.mobMesh = makeInstVao(gl, unitCubeNorm, [[0, 3, 0], [1, 3, 12]], 256 * MOB_INST_FLOATS * 4, { stride: MOB_INST_FLOATS * 4, attrs: [[2, 3, 0], [3, 3, 12], [4, 1, 24], [5, 4, 28]] });

    this.itemProg = linkProgram(gl, "item_vs", "item_fs");
    this.itemLoc = getLocs(gl, this.itemProg, ["viewProj", "camPos", "atlas", "atlasParams", "daylight", "fogColor", "fogRange", "inWater"]);
    this.itemMesh = makeInstVao(gl, mc_static_mesh(1, 0), [[0, 3, 0], [1, 2, 12], [2, 1, 20]], 384 * ITEM_INST_FLOATS * 4, { stride: ITEM_INST_FLOATS * 4, attrs: [[3, 3, 0], [4, 1, 12], [5, 1, 16], [6, 1, 20]] });

    this.gearProg = linkProgram(gl, "gear_vs", "gear_fs", mc_gear_shader);
    this.gearLoc = getLocs(gl, this.gearProg, ["viewProj", "camPos", "held", "daylight", "fogColor", "fogRange"]);
    this.gearMeshes = new Map();
    this.moonglowMeshes = new Map();

    this.selProg = linkProgram(gl, "wireframe_vs", "wireframe_fs");
    this.selLoc = getLocs(gl, this.selProg, ["mvp", "color"]);
    this.selOuter = this._createPosBuf(mc_static_mesh(2, 0));
    this.selInner = this._createPosBuf(mc_static_mesh(3, 0));
    this.selFace = this._createPosBuf(mc_static_mesh(4, 0));
    this.crackStageBufs = [0, 1, 2, 3].map((s) => this._createMeshBuffer(mc_static_mesh(5, TILE_CRACK_BASE + s), 11));

    this.partProg = linkProgram(gl, "particle_vs", "particle_fs");
    this.partLoc = getLocs(gl, this.partProg, ["viewProj", "offset", "scale", "rot", "color"]);
    this.partVao = gl.createVertexArray();
    const partVbo = gl.createBuffer();
    gl.bindVertexArray(this.partVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, partVbo);
    gl.bufferData(gl.ARRAY_BUFFER, unitCubeNorm, gl.STATIC_DRAW);
    setAttribs(gl, 24, [[0, 3, 0], [1, 3, 12]]);
    gl.bindVertexArray(null);
    this.partVertCount = unitCubeNorm.length / 6;

    this._ensureViewmodelMesh(1);
    this._initBloom(this._viewportWidth || this.canvas?.width || 1, this._viewportHeight || this.canvas?.height || 1);
  }

  setRenderDistance(blocks) { this.renderDistance = Math.max(36, Math.min(128, Number(blocks) || 96)); }
  setUsePackedVertices(enabled) { this.usePackedVertices = Boolean(enabled); }
  uploadPackedSubchunk(cx, cy, cz, packedBytes) {
    const key = `${cx | 0},${cy | 0},${cz | 0}`;
    const prev = this.packedSubchunks.get(key);
    if (prev) {
      if (prev.vao) this.gl.deleteVertexArray(prev.vao);
      if (prev.vbo) this.gl.deleteBuffer(prev.vbo);
      this.packedSubchunks.delete(key);
      const pidx = this._packedList.indexOf(prev);
      if (pidx >= 0) {
        const last = this._packedList.pop();
        if (pidx < this._packedList.length) this._packedList[pidx] = last;
      }
    }
    if (!packedBytes || packedBytes.byteLength === 0) return 0;
    const buf = createPackedChunkVao(this.gl, packedBytes);
    if (buf.vertCount > 0) {
      const entry = { cx: cx | 0, cy: cy | 0, cz: cz | 0, ...buf };
      this.packedSubchunks.set(key, entry);
      this._packedList.push(entry);
    }
    return buf.vertCount;
  }
  removePackedSubchunk(cx, cz) {
    const icx = cx | 0, icz = cz | 0;
    let removed = 0;
    for (let sy = 0; sy < 8; sy++) {
      const key = `${icx},${sy},${icz}`;
      const prev = this.packedSubchunks.get(key);
      if (prev) {
        if (prev.vao) this.gl.deleteVertexArray(prev.vao);
        if (prev.vbo) this.gl.deleteBuffer(prev.vbo);
        this.packedSubchunks.delete(key);
        const pidx = this._packedList.indexOf(prev);
        if (pidx >= 0) {
          const last = this._packedList.pop();
          if (pidx < this._packedList.length) this._packedList[pidx] = last;
        }
        removed++;
      }
    }
    return removed;
  }
  clearPackedSubchunks() {
    for (let i = 0; i < this._packedList.length; i++) {
      const entry = this._packedList[i];
      if (entry.vao) this.gl.deleteVertexArray(entry.vao);
      if (entry.vbo) this.gl.deleteBuffer(entry.vbo);
    }
    this.packedSubchunks.clear();
    this._packedList.length = 0;
  }
  setTestMode(enabled) {
    this.testMode = Boolean(enabled);
    this.resetTestCapture();
  }
  resetTestCapture() {
    this.submittedBatches.length = 0;
    this.submittedMoonglowPoses.length = 0;
  }

  _disposeBloomResources() {
    const gl = this.gl;
    if (this._bloomFbo) { gl.deleteFramebuffer(this._bloomFbo); this._bloomFbo = null; }
    if (this._bloomTex) { gl.deleteTexture(this._bloomTex); this._bloomTex = null; }
    if (this._bloomDepthRbo) { gl.deleteRenderbuffer(this._bloomDepthRbo); this._bloomDepthRbo = null; }
    if (this._bloomVao) { gl.deleteVertexArray(this._bloomVao); this._bloomVao = null; }
    if (this._bloomProg) { gl.deleteProgram(this._bloomProg); this._bloomProg = null; }
    this._bloomLoc = null;
    this._bloomBoundLastFrame = false;
    this._bloomWidth = 0;
    this._bloomHeight = 0;
  }

  onBloomAllocFailure(reason = "alloc-failed") {
    const gl = this.gl;
    this._disposeBloomResources();
    if (gl && typeof gl.bindFramebuffer === "function") {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    }
    this.bloomEnabled = false;
    this.bloomFallback = true;
    this.bloomFallbackReason = reason || "alloc-failed";
    this.additiveGlowActive = true;
    return false;
  }

  _initBloom(width, height) {
    const gl = this.gl;
    this._disposeBloomResources();
    const hasFloatRt = checkFloatRenderTargetSupport(gl);
    this.bloomSupported = bloomSupported(hasFloatRt);
    if (!this.bloomSupported) {
      return this.onBloomAllocFailure("no-float-rt");
    }
    const w = Math.max(1, Math.floor(Number(width) || 1));
    const h = Math.max(1, Math.floor(Number(height) || 1));
    try {
      if (this._forceBloomAllocFailure) {
        return this.onBloomAllocFailure("alloc-failed");
      }
      if (typeof gl.getError === "function") {
        while (gl.getError() !== gl.NO_ERROR) { /* drain prior errors */ }
      }
      const tex = gl.createTexture();
      const fbo = gl.createFramebuffer();
      if (!tex || !fbo) {
        if (tex) gl.deleteTexture(tex);
        if (fbo) gl.deleteFramebuffer(fbo);
        return this.onBloomAllocFailure("alloc-failed");
      }
      this._bloomTex = tex;
      this._bloomFbo = fbo;
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
      const depthRbo = gl.createRenderbuffer();
      if (depthRbo) {
        this._bloomDepthRbo = depthRbo;
        gl.bindRenderbuffer(gl.RENDERBUFFER, depthRbo);
        gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH24_STENCIL8, w, h);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_STENCIL_ATTACHMENT, gl.RENDERBUFFER, depthRbo);
        gl.bindRenderbuffer(gl.RENDERBUFFER, null);
      }
      this._bloomDepthBlitMode = "d24s8";
      this._bloomDepthBlitChecked = false;
      const status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
      const err = typeof gl.getError === "function" ? gl.getError() : gl.NO_ERROR;
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.bindTexture(gl.TEXTURE_2D, null);
      if (status !== gl.FRAMEBUFFER_COMPLETE || err !== gl.NO_ERROR) {
        return this.onBloomAllocFailure("alloc-failed");
      }
      const bloomVs = `#version 300 es
precision highp float;
out vec2 v_uv;
void main() {
  vec2 pos = vec2((gl_VertexID == 1) ? 3.0 : -1.0, (gl_VertexID == 2) ? 3.0 : -1.0);
  v_uv = pos * 0.5 + 0.5;
  gl_Position = vec4(pos, 0.0, 1.0);
}`;
      const bloomFs = `#version 300 es
precision highp float;
in vec2 v_uv;
uniform sampler2D u_bloomTex;
uniform vec2 u_texelSize;
uniform float u_intensity;
out vec4 fragColor;
vec3 extractBright(vec2 uv) {
  vec3 s = texture(u_bloomTex, uv).rgb;
  float luma = dot(s, vec3(0.2126, 0.7152, 0.0722));
  float knee = smoothstep(0.80, 0.90, luma) * step(0.85, luma);
  return s * knee;
}
void main() {
  vec3 c = extractBright(v_uv) * 0.36;
  c += extractBright(v_uv + vec2(u_texelSize.x, 0.0)) * 0.16;
  c += extractBright(v_uv - vec2(u_texelSize.x, 0.0)) * 0.16;
  c += extractBright(v_uv + vec2(0.0, u_texelSize.y)) * 0.16;
  c += extractBright(v_uv - vec2(0.0, u_texelSize.y)) * 0.16;
  fragColor = vec4(c * u_intensity, 1.0);
}`;
      this._bloomProg = linkProgramSources(gl, bloomVs, bloomFs, "bloom_vs/bloom_fs");
      this._bloomLoc = getLocs(gl, this._bloomProg, ["u_bloomTex", "u_texelSize", "u_intensity"]);
      this._bloomVao = gl.createVertexArray();
      this._bloomWidth = w;
      this._bloomHeight = h;
      this.bloomEnabled = true;
      this.bloomFallback = false;
      this.bloomFallbackReason = null;
      this.additiveGlowActive = true;
      return true;
    } catch (_err) {
      return this.onBloomAllocFailure("alloc-failed");
    }
  }

  getBloomState() {
    return {
      supported: this.bloomSupported,
      enabled: this.bloomEnabled,
      fallback: this.bloomFallback,
      reason: this.bloomFallbackReason,
      additiveGlowActive: this.additiveGlowActive,
      fboBoundLastFrame: this._bloomBoundLastFrame,
    };
  }

  _recordBatch(key, mesh, material, pass, count, instanceIds = null) {
    if (!this.testMode) return;
    this.submittedBatches.push({
      key,
      mesh,
      material,
      pass,
      count,
      instanceIds: instanceIds ? Array.from(instanceIds) : null,
    });
  }

  _recordMoonglowPose(id, pose, timeSec) {
    if (!this.testMode) return;
    this.submittedMoonglowPoses.push({
      id,
      timeSec,
      x: pose[0],
      y: pose[1],
      z: pose[2],
      scale: pose[3],
      yaw: pose[4],
    });
  }

  _createPosBuf(f32) {
    const gl = this.gl, vao = gl.createVertexArray(), vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, f32, gl.STATIC_DRAW);
    setAttribs(gl, 12, [[0, 3, 0]]);
    gl.bindVertexArray(null);
    return { vao, vbo, vertCount: Math.floor(f32.length / 3) };
  }

  _ensureViewmodelMesh(blockId) {
    const id = blockId > 0 ? blockId : 1;
    if (this.viewmodelBlockId === id && this.viewmodelBuf) return;
    if (this.viewmodelBuf) {
      if (this.viewmodelBuf.vao) this.gl.deleteVertexArray(this.viewmodelBuf.vao);
      if (this.viewmodelBuf.vbo) this.gl.deleteBuffer(this.viewmodelBuf.vbo);
    }
    this.viewmodelBuf = this._createMeshBuffer(mc_static_mesh(6, id), 11);
    this.viewmodelBlockId = id;
  }

  _gearMesh(id) {
    let mesh = this.gearMeshes.get(id);
    if (!mesh) {
      const stride = GEAR_INST_FLOATS * 4;
      mesh = makeInstVao(this.gl, mc_gear_mesh(id), [[0, 3, 0], [1, 3, 12]], 256 * stride, {
        stride, attrs: [[2, 3, 0], [3, 1, 12], [4, 1, 16]],
      });
      this.gearMeshes.set(id, mesh);
    }
    return mesh;
  }

  _moonglowMesh(id) {
    let mesh = this.moonglowMeshes.get(id);
    if (!mesh) {
      const stride = MOONGLOW_INST_FLOATS * 4;
      const geo = getMoonglowMeshData(id);
      mesh = makeInstVao(this.gl, geo, [[0, 3, 0], [1, 3, 12]], 8 * stride, {
        stride, attrs: [[2, 3, 0], [3, 1, 12], [4, 1, 16]],
      });
      this.moonglowMeshes.set(id, mesh);
    }
    return mesh;
  }

  _moonmoteMesh(id) { return this._moonglowMesh(id); }

  _submitMoonglowOrb(id, pose, gearProgBound, viewProj, eye, daylight, fogR, fogG, fogB, fogStart, fogEnd, timeSec, recordTelemetry = true) {
    if (!pose) return 0;
    const gl = this.gl;
    const mesh = this._moonglowMesh(id);
    const inst = this.moonglowInst;
    inst[0] = pose[0];
    inst[1] = pose[1];
    inst[2] = pose[2];
    inst[3] = pose[3];
    inst[4] = pose[4];
    if (this.testMode && recordTelemetry) this._recordMoonglowPose(id, pose, timeSec);
    if (mesh.vertCount <= 0) return 0;
    if (!gearProgBound) {
      gl.useProgram(this.gearProg);
      gl.uniform1i(this.gearLoc.held, 0);
      gl.uniformMatrix4fv(this.gearLoc.viewProj, false, viewProj);
      gl.uniform3fv(this.gearLoc.camPos, eye);
      gl.uniform1f(this.gearLoc.daylight, daylight);
      gl.uniform3f(this.gearLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.gearLoc.fogRange, fogStart, fogEnd);
    }
    gl.bindVertexArray(mesh.vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.instVbo);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, inst);
    gl.drawArraysInstanced(gl.TRIANGLES, 0, mesh.vertCount, 1);
    if (this.testMode && recordTelemetry) this._recordBatch(batchKey(200 + id, 2, 5), 200 + id, 2, 5, 1, [id]);
    return 1;
  }

  _setDisplaySize(width, height) {
    const w = Math.max(0, Number(width) || 0);
    const h = Math.max(0, Number(height) || 0);
    if (w <= 0 || h <= 0) return;
    this._hasMeasuredSize = true;
    if (w !== this._displayWidth || h !== this._displayHeight) {
      this._displayWidth = w;
      this._displayHeight = h;
      this._sizeDirty = true;
    }
  }

  _measureCanvasDisplaySize() {
    const cw = this.canvas?.clientWidth || 0;
    const ch = this.canvas?.clientHeight || 0;
    if (cw > 0 && ch > 0) {
      this._setDisplaySize(cw, ch);
    } else if (!this._hasMeasuredSize) {
      const fbW = this.canvas?.width || (typeof window !== "undefined" ? window.innerWidth : 0) || 1;
      const fbH = this.canvas?.height || (typeof window !== "undefined" ? window.innerHeight : 0) || 1;
      this._displayWidth = Math.max(1, fbW);
      this._displayHeight = Math.max(1, fbH);
      this._sizeDirty = true;
    }
  }

  _initResizeTracking() {
    if (typeof ResizeObserver === "function" && this.canvas) {
      this._resizeObserver = new ResizeObserver((entries) => {
        for (const entry of entries) {
          const box = Array.isArray(entry.contentBoxSize) ? entry.contentBoxSize[0] : entry.contentBoxSize;
          const cw = box?.inlineSize ?? entry.contentRect?.width ?? 0;
          const ch = box?.blockSize ?? entry.contentRect?.height ?? 0;
          if (cw > 0 && ch > 0) this._setDisplaySize(cw, ch);
        }
      });
      this._resizeObserver.observe(this.canvas);
    }
    if (typeof window !== "undefined" && typeof window.addEventListener === "function") {
      window.addEventListener("resize", this._onWindowResize, { passive: true });
    }
  }

  dispose() {
    this._disposeBloomResources();
    if (this._resizeObserver) {
      this._resizeObserver.disconnect();
      this._resizeObserver = null;
    }
    if (typeof window !== "undefined" && typeof window.removeEventListener === "function") {
      window.removeEventListener("resize", this._onWindowResize);
    }
  }

  resize(forceMeasure = false) {
    if (forceMeasure) this._measureCanvasDisplaySize();
    const dpr = Math.min((typeof window !== "undefined" && window.devicePixelRatio) || 1, 2);
    const w = Math.max(1, Math.floor((this._displayWidth || 1) * dpr));
    const h = Math.max(1, Math.floor((this._displayHeight || 1) * dpr));
    if (
      forceMeasure ||
      this._sizeDirty ||
      dpr !== this._dpr ||
      this._viewportWidth !== w ||
      this._viewportHeight !== h ||
      this.canvas.width !== w ||
      this.canvas.height !== h
    ) {
      if (this.canvas.width !== w || this.canvas.height !== h) {
        this.canvas.width = w;
        this.canvas.height = h;
      }
      this.gl.viewport(0, 0, w, h);
      this._viewportWidth = w;
      this._viewportHeight = h;
      this._dpr = dpr;
      this._sizeDirty = false;
      if (this.bloomEnabled && (this._bloomWidth !== w || this._bloomHeight !== h)) {
        this._initBloom(w, h);
      }
    }
    return w / h;
  }

  _uploadChunkCommonUniforms(loc, viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec) {
    const gl = this.gl;
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    if (loc.atlas) gl.uniform1i(loc.atlas, 0);
    if (loc.viewProj) gl.uniformMatrix4fv(loc.viewProj, false, viewProj);
    if (loc.camPos) gl.uniform3fv(loc.camPos, eye);
    if (loc.dayFactor) gl.uniform1f(loc.dayFactor, dayFactor);
    if (loc.daylight) gl.uniform1f(loc.daylight, daylight);
    if (loc.sunDir) gl.uniform3fv(loc.sunDir, sunDir);
    if (loc.fogColor) gl.uniform3f(loc.fogColor, fogR, fogG, fogB);
    if (loc.fogRange) gl.uniform2f(loc.fogRange, fogStart, fogEnd);
    if (loc.inWater) gl.uniform1f(loc.inWater, inWater);
    if (loc.timeSec) gl.uniform1f(loc.timeSec, timeSec);
    if (loc.atlasParams) gl.uniform4f(loc.atlasParams, TILE_CELL / ATLAS_SIZE, TILE_PAD / ATLAS_SIZE, TILE_SIZE / ATLAS_SIZE, TILES_PER_ROW);
  }

  _createPackedMeshBuffer(packedData) {
    return createPackedChunkVao(this.gl, packedData);
  }

  _createMeshBuffer(floatArray, strideHint = 0) {
    if (!floatArray || floatArray.length === 0) return { vao: null, vbo: null, vertCount: 0 };
    if (this.usePackedVertices && (floatArray instanceof Uint32Array || strideHint === PACKED_VERTEX_BYTES)) {
      return this._createPackedMeshBuffer(floatArray);
    }
    const f32 = normalizeVertexStride11(floatArray, strideHint);
    if (f32.length === 0) return { vao: null, vbo: null, vertCount: 0 };
    const gl = this.gl, vao = gl.createVertexArray(), vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, f32, gl.STATIC_DRAW);
    setAttribs(gl, STRIDE_BYTES, [[0, 3, 0], [1, 2, 12], [2, 1, 20], [3, 1, 24], [4, 1, 28], [5, 1, 32], [6, 1, 36], [7, 1, 40]]);
    gl.bindVertexArray(null);
    return { vao, vbo, vertCount: Math.floor(f32.length / FLOATS_PER_VERTEX) };
  }

  _freeEntry(e) {
    for (const b of [e.solid, e.cutout, e.water, e.glass]) {
      if (b?.vao) this.gl.deleteVertexArray(b.vao);
      if (b?.vbo) this.gl.deleteBuffer(b.vbo);
    }
  }

  uploadChunkMesh(mesh) {
    if (this.contextLost) return;
    const prev = this.chunks.get(mesh.idx);
    if (prev) {
      this.totalQuads -= prev.quads; this.totalGlassQuads -= prev.glassQuads;
      this.totalCutoutQuads -= prev.cutoutQuads; this.totalSolidBlocks -= prev.solidBlocks;
      this._freeEntry(prev);
    }
    const sh = typeof mesh.stride === "number" ? mesh.stride : 0;
    const solid = this._createMeshBuffer(mesh.solid, sh);
    const cutout = this._createMeshBuffer(mesh.cutout, sh);
    const water = this._createMeshBuffer(mesh.water, sh);
    const glass = this._createMeshBuffer(mesh.glass, sh);
    const glassQuads = mesh.glass_quads ?? mesh.glassQuads ?? Math.floor(glass.vertCount / 6);
    const cutoutQuads = Math.floor(cutout.vertCount / 6);
    const quads = mesh.quads ?? Math.floor((solid.vertCount + cutout.vertCount + water.vertCount + glass.vertCount) / 6);
    const solidBlocks = mesh.solidBlocks || 0;
    const entry = { idx: mesh.idx, cx: mesh.cx, cz: mesh.cz, solid, cutout, water, glass, quads, glassQuads, cutoutQuads, solidBlocks };
    this.chunks.set(mesh.idx, entry);
    if (prev) {
      const cidx = this._chunkList.indexOf(prev);
      if (cidx >= 0) this._chunkList[cidx] = entry;
      else this._chunkList.push(entry);
    } else {
      this._chunkList.push(entry);
    }
    this.totalQuads += quads; this.totalGlassQuads += glassQuads;
    this.totalCutoutQuads += cutoutQuads; this.totalSolidBlocks += solidBlocks;
  }

  clearChunks() {
    for (let i = 0; i < this._chunkList.length; i++) this._freeEntry(this._chunkList[i]);
    this.chunks.clear();
    this._chunkList.length = 0;
    mc_particles_clear();
    this.totalQuads = this.totalGlassQuads = this.totalCutoutQuads = this.totalSolidBlocks = this.activeParticles = 0;
  }

  _ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec) {
    const gl = this.gl;
    gl.useProgram(this.chunkCutoutProg);
    if (!this._cutoutUniformsSynced) {
      this._uploadChunkCommonUniforms(this.chunkCutoutLoc, viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
      this._cutoutUniformsSynced = true;
    } else {
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    }
  }

  spawnBreakParticles(bx, by, bz, blockId) { mc_particles_spawn_break(bx, by, bz, blockId | 0, 12); }
  stepParticles(dtSec) { this.activeParticles = mc_particles_step(dtSec); }

  render(state, timeSec, opts = {}) {
    if (this.testMode) {
      this.submittedBatches.length = 0;
    }
    if (this.contextLost) {
      const s = this._renderStats;
      s.drawCalls = 0; s.loadedChunks = this.chunks.size; s.renderedQuads = 0; s.renderedTris = 0;
      s.glassQuads = this.totalGlassQuads; s.cutoutQuads = this.totalCutoutQuads; s.solidBlocks = this.totalSolidBlocks;
      s.activeParticles = this.activeParticles; s.renderedMobs = 0; s.renderedItems = 0; s.renderedGearDrops = 0;
      s.renderedMoonglows = 0; s.heldGearId = 0; s.gearAction = "idle"; s.lunarPhase = 1; s.passCount = 9;
      s.bloomEnabled = this.bloomEnabled; s.bloomActive = false; s.bloomFallback = this.bloomFallback;
      s.additiveGlowActive = this.additiveGlowActive; s.usePackedVertices = this.usePackedVertices;
      s.packedSubchunkCount = this.packedSubchunks.size; s.packedDrawCalls = 0;
      return s;
    }
    const gl = this.gl;
    const aspect = this.resize();
    const curV3 = Boolean(state.v3Mode);
    if (curV3 !== this._lastV3Mode) {
      this._lastV3Mode = curV3;
      this._v3SettleResetDone = false;
    }
    if (curV3 && !this._v3SettleResetDone && this._packedList.length > 0 && (state.v3PendingLoads | 0) === 0) {
      this._v3SettleResetDone = true;
      if (typeof selunecraftMbt.mc_v3_reset_render_alloc_stats === "function") {
        selunecraftMbt.mc_v3_reset_render_alloc_stats();
      }
    }
    if (this._warmFrameCount === 5 && typeof selunecraftMbt.mc_v3_reset_render_alloc_stats === "function") {
      selunecraftMbt.mc_v3_reset_render_alloc_stats();
    }
    const trackRenderAllocs = this._warmFrameCount >= 5 && typeof selunecraftMbt.mc_v3_begin_render_alloc_frame === "function";
    this._warmFrameCount++;
    if (trackRenderAllocs) selunecraftMbt.mc_v3_begin_render_alloc_frame();
    const camYaw = Number.isFinite(opts.yaw) ? opts.yaw : state.yaw;
    const camPitch = Number.isFinite(opts.pitch) ? opts.pitch : state.pitch;
    const mats = mc_view_proj_mat4(state.x, state.eyeY, state.z, camYaw, camPitch, opts.fovDeg || 72, aspect, opts.bobX || 0, (opts.bobY || 0) + (opts.landingDip || 0));
    const viewProj = this._viewProj, invViewProj = this._invViewProj, eye = this._eye;
    for (let i = 0; i < 16; i++) { viewProj[i] = mats[i]; invViewProj[i] = mats[16 + i]; }
    eye[0] = mats[32]; eye[1] = mats[33]; eye[2] = mats[34];

    const skyInfo = opts.sky || this._emptySkyInfo;
    const tod = skyInfo.tod ?? state.tod ?? 0.25;
    const lunarPhase = skyInfo.lunar_phase ?? state.lunarPhase ?? 1;
    const eyeInWater = Boolean(state.eye_in_water ?? state.eyeInWater);
    const u = mc_sky_uniforms(tod, lunarPhase | 0, skyInfo.night_brightness ?? -1.0, eyeInWater, this.renderDistance, timeSec);
    const sunDir = this._sunDir;
    sunDir[0] = u[0]; sunDir[1] = u[1]; sunDir[2] = u[2];
    const dayFactor = u[3], daylight = skyInfo.daylight ?? u[7];
    const fogR = u[8], fogG = u[9], fogB = u[10], fogStart = u[11], fogEnd = u[12], inWater = u[20];

    gl.clearColor(fogR, fogG, fogB, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.frontFace(gl.CCW);
    let drawCalls = 0, renderedVerts = 0;

    // Pass 1: Sky Dome + 8-Phase Selûne Moon + Stars + Clouds
    gl.disable(gl.DEPTH_TEST); gl.disable(gl.CULL_FACE); gl.depthMask(false);
    gl.useProgram(this.skyProg);
    gl.uniformMatrix4fv(this.skyLoc.invViewProj, false, invViewProj);
    gl.uniform3fv(this.skyLoc.sunDir, sunDir);
    gl.uniform1f(this.skyLoc.dayFactor, dayFactor);
    gl.uniform1f(this.skyLoc.lunarPhase, u[13]);
    gl.uniform1f(this.skyLoc.nightBrightness, u[14]);
    gl.uniform1f(this.skyLoc.timeSec, timeSec);
    gl.uniform1f(this.skyLoc.inWater, inWater);
    gl.bindVertexArray(this.skyVao);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    drawCalls++;

    // Passes 2 & 3: Solid (Early-Z opaque, zero discard) & Cutout Chunks (MoonBit frustum + render-distance culled)
    gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.depthMask(true); gl.disable(gl.BLEND);
    gl.useProgram(this.chunkOpaqueProg);
    this._uploadChunkCommonUniforms(this.chunkOpaqueLoc, viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);

    this._cutoutUniformsSynced = false;

    const maxDistSq = (Math.max(40, this.renderDistance) + 24) ** 2;
    const cutoutChunks = this._cutoutChunks;
    const glassChunks = this._glassChunks;
    const waterChunks = this._waterChunks;
    const solidChunks = this._visibleSolidChunks;
    cutoutChunks.length = 0;
    glassChunks.length = 0;
    waterChunks.length = 0;
    solidChunks.length = 0;
    let glassCount = 0, waterCount = 0;
    gl.enable(gl.CULL_FACE); gl.cullFace(gl.BACK);
    const skipLegacyV2Terrain = Boolean(state.v3Mode && this.usePackedVertices && this._packedList.length > 0);
    const chunkList = this._chunkList;
    if (!skipLegacyV2Terrain) {
      for (let ci = 0; ci < chunkList.length; ci++) {
        const c = chunkList[ci];
        const distSq = (c.cx * 16 + 8 - eye[0]) ** 2 + (c.cz * 16 + 8 - eye[2]) ** 2;
        if (distSq > maxDistSq || !mc_chunk_visible(c.cx, c.cz, 0, 48)) continue;
        if (c.solid.vertCount > 0) { gl.bindVertexArray(c.solid.vao); gl.drawArrays(gl.TRIANGLES, 0, c.solid.vertCount); renderedVerts += c.solid.vertCount; drawCalls++; solidChunks.push(c); }
        if (c.cutout.vertCount > 0) cutoutChunks.push(c);
        if (c.glass.vertCount > 0) {
          let slot = this._glassPool[glassCount];
          if (!slot) { slot = { chunk: c, distSq }; this._glassPool[glassCount] = slot; }
          else { slot.chunk = c; slot.distSq = distSq; }
          glassChunks.push(slot);
          glassCount++;
        }
        if (c.water.vertCount > 0) {
          let slot = this._waterPool[waterCount];
          if (!slot) { slot = { chunk: c, distSq }; this._waterPool[waterCount] = slot; }
          else { slot.chunk = c; slot.distSq = distSq; }
          waterChunks.push(slot);
          waterCount++;
        }
      }
    }
    gl.disable(gl.CULL_FACE);
    if (cutoutChunks.length > 0) {
      this._ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
      gl.uniform1f(this.chunkCutoutLoc.passMode, 4.0);
      for (let i = 0; i < cutoutChunks.length; i++) {
        const c = cutoutChunks[i];
        gl.bindVertexArray(c.cutout.vao); gl.drawArrays(gl.TRIANGLES, 0, c.cutout.vertCount); renderedVerts += c.cutout.vertCount; drawCalls++;
      }
    }

    // Passes 4 & 5: Instanced Mobs & Bobbing Items (packed in pure MoonBit, fixed-capacity zero-alloc upload)
    mc_pack_entities(timeSec);
    const useStaticEnt = typeof selunecraftMbt.mc_entity_buf_static === "function" && typeof selunecraftMbt.mc_entity_buf_len === "function";
    const mobBuf = useStaticEnt ? selunecraftMbt.mc_entity_buf_static(0) : mc_entity_buf(0);
    const itemBuf = useStaticEnt ? selunecraftMbt.mc_entity_buf_static(1) : mc_entity_buf(1);
    const mobLen = useStaticEnt ? selunecraftMbt.mc_entity_buf_len(0) : mobBuf.length;
    const itemLen = useStaticEnt ? selunecraftMbt.mc_entity_buf_len(1) : itemBuf.length;
    const mobBoxes = Math.floor(mobLen / MOB_INST_FLOATS);
    const itemCount = Math.floor(itemLen / ITEM_INST_FLOATS);
    if (mobBoxes > 0) {
      gl.useProgram(this.mobProg);
      gl.uniformMatrix4fv(this.mobLoc.viewProj, false, viewProj);
      gl.uniform3fv(this.mobLoc.camPos, eye);
      gl.uniform1f(this.mobLoc.daylight, daylight);
      gl.uniform3f(this.mobLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.mobLoc.fogRange, fogStart, fogEnd);
      gl.uniform1f(this.mobLoc.inWater, inWater);
      gl.bindVertexArray(this.mobMesh.vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.mobMesh.instVbo);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, mobBuf, 0, mobLen);
      gl.drawArraysInstanced(gl.TRIANGLES, 0, this.mobMesh.vertCount, mobBoxes);
      this._recordBatch(batchKey(0, 0, 4), 0, 0, 4, mobBoxes, opts.mobInstanceIds || null);
      drawCalls++;
    }
    if (itemCount > 0) {
      gl.useProgram(this.itemProg);
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
      gl.uniform1i(this.itemLoc.atlas, 0);
      gl.uniformMatrix4fv(this.itemLoc.viewProj, false, viewProj);
      gl.uniform3fv(this.itemLoc.camPos, eye);
      gl.uniform4f(this.itemLoc.atlasParams, TILE_CELL / ATLAS_SIZE, TILE_PAD / ATLAS_SIZE, TILE_SIZE / ATLAS_SIZE, TILES_PER_ROW);
      gl.uniform1f(this.itemLoc.daylight, daylight);
      gl.uniform3f(this.itemLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.itemLoc.fogRange, fogStart, fogEnd);
      gl.uniform1f(this.itemLoc.inWater, inWater);
      gl.bindVertexArray(this.itemMesh.vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.itemMesh.instVbo);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, itemBuf, 0, itemLen);
      gl.drawArraysInstanced(gl.TRIANGLES, 0, this.itemMesh.vertCount, itemCount);
      this._recordBatch(batchKey(1, 0, 5), 1, 0, 5, itemCount, opts.itemInstanceIds || null);
      drawCalls++;
    }

    let renderedGearDrops = 0;
    const useStaticGear = typeof selunecraftMbt.mc_gear_instances_static === "function" && typeof selunecraftMbt.mc_gear_instances_len === "function";
    for (let id = 1; id <= GEAR_MODEL_COUNT; id++) {
      const instances = useStaticGear ? selunecraftMbt.mc_gear_instances_static(id) : mc_gear_instances(id);
      const instLen = useStaticGear ? selunecraftMbt.mc_gear_instances_len(id) : instances.length;
      if (instLen === 0) continue;
      if (renderedGearDrops === 0) {
        gl.useProgram(this.gearProg);
        gl.uniform1i(this.gearLoc.held, 0);
        gl.uniformMatrix4fv(this.gearLoc.viewProj, false, viewProj);
        gl.uniform3fv(this.gearLoc.camPos, eye);
        gl.uniform1f(this.gearLoc.daylight, daylight);
        gl.uniform3f(this.gearLoc.fogColor, fogR, fogG, fogB);
        gl.uniform2f(this.gearLoc.fogRange, fogStart, fogEnd);
      }
      const mesh = this._gearMesh(id), count = Math.floor(instLen / GEAR_INST_FLOATS);
      gl.bindVertexArray(mesh.vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, mesh.instVbo);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, instances, 0, instLen);
      gl.drawArraysInstanced(gl.TRIANGLES, 0, mesh.vertCount, count);
      this._recordBatch(batchKey(100 + id, 1, 5), 100 + id, 1, 5, count, null);
      renderedGearDrops += count;
      drawCalls++;
    }

    let gearProgBound = renderedGearDrops > 0;
    let renderedMoonglows = 0;
    const solarPose = state.moonglowSolar || opts.moonglowSolar || null;
    if (solarPose) {
      const drawn = this._submitMoonglowOrb(1, solarPose, gearProgBound, viewProj, eye, daylight, fogR, fogG, fogB, fogStart, fogEnd, timeSec);
      if (drawn > 0) {
        gearProgBound = true;
        renderedMoonglows += drawn;
        drawCalls += drawn;
      }
    }
    const lunarPose = state.moonglowLunar || opts.moonglowLunar || null;
    if (lunarPose) {
      const drawn = this._submitMoonglowOrb(2, lunarPose, gearProgBound, viewProj, eye, daylight, fogR, fogG, fogB, fogStart, fogEnd, timeSec);
      if (drawn > 0) {
        gearProgBound = true;
        renderedMoonglows += drawn;
        drawCalls += drawn;
      }
    }

    if (Array.isArray(opts.instancedBatches) && opts.instancedBatches.length > 0) {
      for (let i = 0; i < opts.instancedBatches.length; i++) {
        const b = opts.instancedBatches[i];
        if (!b || !b.count || b.count <= 0) continue;
        const key = typeof b.key === "number" ? b.key : batchKey(b.mesh | 0, b.material | 0, b.pass | 0);
        if (b.vao && b.instVbo && b.data && b.vertCount > 0) {
          gl.bindVertexArray(b.vao);
          gl.bindBuffer(gl.ARRAY_BUFFER, b.instVbo);
          gl.bufferSubData(gl.ARRAY_BUFFER, 0, b.data);
          gl.drawArraysInstanced(gl.TRIANGLES, 0, b.vertCount, b.count);
          drawCalls++;
        }
        this._recordBatch(key, b.mesh | 0, b.material | 0, b.pass | 0, b.count, b.instanceIds || null);
      }
    }

    // Pass 6: Selection Cage + 4-Stage Crack Decal + MoonBit Break Particles
    if (state.hit) {
      const selMvp = mc_model_mvp_mat4(state.bx, state.by, state.bz);
      const mining = opts.mining || null;
      const crackStage = Math.max(0, Math.min(4, mining?.active && typeof mining.stage === "number" ? mining.stage : state.breakStage || 0));
      if (crackStage >= 1 && crackStage <= 4) {
        const [cx, cy, cz] = Array.isArray(mining?.pos) ? mining.pos : [state.bx, state.by, state.bz];
        gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(-2.0, -2.0);
        gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
        this._ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
        gl.uniformMatrix4fv(this.chunkCutoutLoc.viewProj, false, mc_model_mvp_mat4(cx, cy, cz));
        gl.uniform1f(this.chunkCutoutLoc.passMode, 5.0);
        const cb = this.crackStageBufs[crackStage - 1];
        gl.bindVertexArray(cb.vao); gl.drawArrays(gl.TRIANGLES, 0, cb.vertCount);
        drawCalls++;
        gl.depthMask(true); gl.disable(gl.POLYGON_OFFSET_FILL);
        gl.uniformMatrix4fv(this.chunkCutoutLoc.viewProj, false, viewProj);
      }
      gl.useProgram(this.selProg); gl.uniformMatrix4fv(this.selLoc.mvp, false, selMvp);
      gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.uniform4f(this.selLoc.color, 0.04, 0.07, 0.14, 0.94);
      gl.bindVertexArray(this.selOuter.vao); gl.drawArrays(gl.TRIANGLES, 0, this.selOuter.vertCount);
      gl.uniform4f(this.selLoc.color, 0.96, 0.98, 1.0, 0.95);
      gl.bindVertexArray(this.selInner.vao); gl.drawArrays(gl.TRIANGLES, 0, this.selInner.vertCount);
      drawCalls += 2;
      const faceIdx = state.nx === 1 ? 0 : state.nx === -1 ? 1 : state.ny === 1 ? 2 : state.ny === -1 ? 3 : state.nz === 1 ? 4 : state.nz === -1 ? 5 : -1;
      if (faceIdx >= 0) {
        gl.depthMask(false);
        gl.uniform4f(this.selLoc.color, 0.22, 0.91, 0.776, 0.14 + 0.04 * Math.sin(timeSec * 4.0));
        gl.bindVertexArray(this.selFace.vao); gl.drawArrays(gl.TRIANGLES, faceIdx * 6, 6);
        drawCalls++; gl.depthMask(true);
      }
      gl.disable(gl.BLEND);
    }

    const useStaticPart = typeof selunecraftMbt.mc_particles_pack_static === "function" && typeof selunecraftMbt.mc_particles_pack_len === "function";
    const pBuf = this.activeParticles > 0 ? (useStaticPart ? selunecraftMbt.mc_particles_pack_static() : mc_particles_pack()) : null;
    const pLen = pBuf ? (useStaticPart ? selunecraftMbt.mc_particles_pack_len() : pBuf.length) : 0;
    if (pBuf && pLen >= 8) {
      gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.useProgram(this.partProg); gl.uniformMatrix4fv(this.partLoc.viewProj, false, viewProj);
      gl.bindVertexArray(this.partVao);
      for (let i = 0; i < Math.floor(pLen / 8); i++) {
        const o = i * 8;
        gl.uniform3f(this.partLoc.offset, pBuf[o], pBuf[o + 1], pBuf[o + 2]);
        gl.uniform1f(this.partLoc.scale, pBuf[o + 3]);
        gl.uniform3f(this.partLoc.rot, timeSec * 4.2 + i * 1.1, timeSec * 3.1 + i * 0.7, 0.0);
        gl.uniform4f(this.partLoc.color, pBuf[o + 4], pBuf[o + 5], pBuf[o + 6], pBuf[o + 7]);
        gl.drawArrays(gl.TRIANGLES, 0, this.partVertCount);
        drawCalls++;
      }
      gl.disable(gl.BLEND);
    }

    // Passes 7 & 8: Back-to-Front Blended Glass & Water Chunks (zero per-frame array/closure allocations)
    if (glassChunks.length > 0) {
      glassChunks.sort(_cmpDistDesc);
      gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
      this._ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
      gl.uniformMatrix4fv(this.chunkCutoutLoc.viewProj, false, viewProj);
      gl.uniform1f(this.chunkCutoutLoc.passMode, 2.0);
      for (let i = 0; i < glassChunks.length; i++) {
        const buf = glassChunks[i].chunk.glass;
        gl.bindVertexArray(buf.vao); gl.drawArrays(gl.TRIANGLES, 0, buf.vertCount); renderedVerts += buf.vertCount; drawCalls++;
      }
      gl.depthMask(true); gl.disable(gl.BLEND);
    }
    if (waterChunks.length > 0) {
      waterChunks.sort(_cmpDistDesc);
      gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
      this._ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
      gl.uniformMatrix4fv(this.chunkCutoutLoc.viewProj, false, viewProj);
      gl.uniform1f(this.chunkCutoutLoc.passMode, 1.0);
      for (let i = 0; i < waterChunks.length; i++) {
        const buf = waterChunks[i].chunk.water;
        gl.bindVertexArray(buf.vao); gl.drawArrays(gl.TRIANGLES, 0, buf.vertCount); renderedVerts += buf.vertCount; drawCalls++;
      }
      gl.depthMask(true); gl.disable(gl.BLEND);
    }

    // Optional v3 Packed-Vertex Terrain Pass (`SC3-B-004`, before Pass 9 depth clear)
    let packedDrawCalls = 0;
    const packedList = this._packedList;
    if (this.usePackedVertices && packedList.length > 0 && this.chunkPackedProg) {
      gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.disable(gl.BLEND);
      gl.useProgram(this.chunkPackedProg);
      gl.uniformMatrix4fv(this.chunkPackedLoc.viewProj, false, viewProj);
      gl.uniform1f(this.chunkPackedLoc.daylight, daylight);
      gl.uniform3f(this.chunkPackedLoc.camPos, eye[0], eye[1], eye[2]);
      gl.uniform3f(this.chunkPackedLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.chunkPackedLoc.fogRange, fogStart, fogEnd);
      for (let pi = 0; pi < packedList.length; pi++) {
        const sub = packedList[pi];
        if (!sub.vao || sub.vertCount <= 0) continue;
        gl.uniform3f(this.chunkPackedLoc.subchunkOrigin, sub.cx * 16.0, sub.cy * 16.0, sub.cz * 16.0);
        gl.bindVertexArray(sub.vao);
        gl.drawArrays(gl.TRIANGLES, 0, sub.vertCount);
        renderedVerts += sub.vertCount;
        drawCalls++;
        packedDrawCalls++;
      }
    }

    // Real Bloom FBO Pass (`SC3-B-008`, `SC3-B-012`, `SC3-D-008`) — runs BEFORE Pass 9 depth clear
    // with matching DEPTH24_STENCIL8 blit (0 GL errors) and emissive-only emitters (Moonglows + Shrine Beacons).
    let bloomActive = false;
    if (this.bloomEnabled && this._bloomFbo && this._bloomTex && this._bloomProg && this._bloomVao) {
      try {
        let depthBlitted = false;
        if (this._bloomDepthRbo && this._bloomDepthBlitMode !== "none" && this._bloomWidth === this.canvas.width && this._bloomHeight === this.canvas.height) {
          if (!this._bloomDepthBlitChecked && typeof gl.getError === "function") {
            while (gl.getError() !== gl.NO_ERROR) { /* drain prior errors */ }
          }
          gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
          gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this._bloomFbo);
          gl.blitFramebuffer(
            0, 0, this.canvas.width, this.canvas.height,
            0, 0, this._bloomWidth, this._bloomHeight,
            gl.DEPTH_BUFFER_BIT, gl.NEAREST,
          );
          if (!this._bloomDepthBlitChecked) {
            this._bloomDepthBlitChecked = true;
            const blitErr = typeof gl.getError === "function" ? gl.getError() : gl.NO_ERROR;
            if (blitErr !== gl.NO_ERROR) {
              this._bloomDepthBlitMode = "none";
            } else {
              depthBlitted = true;
            }
          } else {
            depthBlitted = true;
          }
        }
        gl.bindFramebuffer(gl.FRAMEBUFFER, this._bloomFbo);
        gl.viewport(0, 0, this._bloomWidth, this._bloomHeight);
        gl.clearColor(0.0, 0.0, 0.0, 0.0);
        if (depthBlitted) {
          gl.clear(gl.COLOR_BUFFER_BIT);
          gl.enable(gl.DEPTH_TEST);
          gl.depthFunc(gl.LEQUAL);
        } else {
          gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
          gl.disable(gl.DEPTH_TEST);
        }
        gl.depthMask(false);
        gl.disable(gl.BLEND);
        let bloomProgBound = false;
        if (solarPose) {
          const d1 = this._submitMoonglowOrb(1, solarPose, bloomProgBound, viewProj, eye, daylight, fogR, fogG, fogB, fogStart, fogEnd, timeSec, false);
          if (d1 > 0) bloomProgBound = true;
          drawCalls += d1;
        }
        if (lunarPose) {
          const d2 = this._submitMoonglowOrb(2, lunarPose, bloomProgBound, viewProj, eye, daylight, fogR, fogG, fogB, fogStart, fogEnd, timeSec, false);
          if (d2 > 0) bloomProgBound = true;
          drawCalls += d2;
        }
        // 1 instanced draw call for intact Moonstone Shrine beacon emitters (actual (56±3, base+6.5, 67±3), hides mined pillars)
        const shrineMesh = this._moonglowMesh(2);
        const pillarMask = typeof state.shrinePillarMask === "number" ? (state.shrinePillarMask | 0) : 0xF;
        const beaconY = typeof state.shrineBeaconY === "number" && Number.isFinite(state.shrineBeaconY) ? state.shrineBeaconY : 20.0;
        let activePillars = 0;
        if (shrineMesh.vertCount > 0 && pillarMask !== 0) {
          const src = this._shrineBloomInst;
          const dst = this._shrineBloomActiveInst;
          for (let pi = 0; pi < 4; pi++) {
            if ((pillarMask & (1 << pi)) !== 0) {
              const so = pi * 5, d = activePillars * 5;
              dst[d] = src[so]; dst[d + 1] = beaconY; dst[d + 2] = src[so + 2];
              dst[d + 3] = src[so + 3]; dst[d + 4] = src[so + 4];
              activePillars++;
            }
          }
        }
        if (activePillars > 0) {
          if (!bloomProgBound) {
            gl.useProgram(this.gearProg);
            gl.uniform1i(this.gearLoc.held, 0);
            gl.uniformMatrix4fv(this.gearLoc.viewProj, false, viewProj);
            gl.uniform3fv(this.gearLoc.camPos, eye);
            gl.uniform1f(this.gearLoc.daylight, daylight);
            gl.uniform3f(this.gearLoc.fogColor, fogR, fogG, fogB);
            gl.uniform2f(this.gearLoc.fogRange, fogStart, fogEnd);
          }
          gl.bindVertexArray(shrineMesh.vao);
          gl.bindBuffer(gl.ARRAY_BUFFER, shrineMesh.instVbo);
          gl.bufferSubData(gl.ARRAY_BUFFER, 0, this._shrineBloomActiveInst, 0, activePillars * 5);
          gl.drawArraysInstanced(gl.TRIANGLES, 0, shrineMesh.vertCount, activePillars);
          drawCalls++;
        }
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.viewport(0, 0, this.canvas.width, this.canvas.height);
        gl.disable(gl.DEPTH_TEST);
        gl.enable(gl.BLEND);
        gl.blendFunc(gl.ONE, gl.ONE);
        gl.useProgram(this._bloomProg);
        gl.activeTexture(gl.TEXTURE1);
        gl.bindTexture(gl.TEXTURE_2D, this._bloomTex);
        gl.uniform1i(this._bloomLoc.u_bloomTex, 1);
        gl.uniform2f(this._bloomLoc.u_texelSize, 1.5 / Math.max(1, this._bloomWidth), 1.5 / Math.max(1, this._bloomHeight));
        gl.uniform1f(this._bloomLoc.u_intensity, 0.65);
        gl.bindVertexArray(this._bloomVao);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        drawCalls++;
        gl.activeTexture(gl.TEXTURE0);
        gl.disable(gl.BLEND);
        gl.enable(gl.DEPTH_TEST);
        gl.depthMask(true);
        bloomActive = true;
      } catch (_bloomErr) {
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.viewport(0, 0, this.canvas.width, this.canvas.height);
        gl.enable(gl.DEPTH_TEST);
        gl.depthMask(true);
        gl.disable(gl.BLEND);
        this.onBloomAllocFailure("runtime-failed");
      }
    }
    this._bloomBoundLastFrame = bloomActive;

    // Pass 9: First-person held equipment and blocks
    const heldGearId = mc_held_gear_id();
    const heldBlockId = opts.heldBlockId || 0;
    const progress = opts.swingProgress || 0;
    const action = progress > 0 ? Math.max(0, GEAR_ACTIONS.indexOf(opts.actionKind || "mine")) : 0;
    if (heldGearId > 0) {
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.disable(gl.BLEND);
      gl.useProgram(this.gearProg);
      gl.uniform1i(this.gearLoc.held, 1);
      gl.uniform1f(this.gearLoc.daylight, u[31]);
      gl.uniformMatrix4fv(this.gearLoc.viewProj, false, mc_gear_mvp_mat4(
        heldGearId, aspect, opts.bobX || 0, opts.bobY || 0, progress, opts.slotPop || 0, timeSec, action,
      ));
      this._heldGearIds[0] = heldGearId;
      for (let gi = 0; gi < 2; gi++) {
        const mesh = this._gearMesh(this._heldGearIds[gi]);
        gl.bindVertexArray(mesh.vao);
        gl.drawArrays(gl.TRIANGLES, 0, mesh.vertCount);
        drawCalls++;
      }
    } else if (heldBlockId > 0) {
      this._ensureViewmodelMesh(heldBlockId);
      if (this.viewmodelBuf?.vertCount > 0) {
        const vmSpec = BLOCK_FACE_TILES[heldBlockId] || BLOCK_FACE_TILES[1];
        gl.clear(gl.DEPTH_BUFFER_BIT); gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL);
        if (vmSpec.translucent) { gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); } else gl.disable(gl.BLEND);
        this._ensureCutoutProg(viewProj, eye, dayFactor, daylight, sunDir, fogR, fogG, fogB, fogStart, fogEnd, inWater, timeSec);
        this._cutoutUniformsSynced = false;
        gl.uniformMatrix4fv(this.chunkCutoutLoc.viewProj, false, mc_viewmodel_mvp_mat4(aspect, opts.bobX || 0, opts.bobY || 0, opts.swingProgress || 0, opts.slotPop || 0));
        gl.uniform3f(this.chunkCutoutLoc.camPos, 0, 0, 0);
        gl.uniform1f(this.chunkCutoutLoc.dayFactor, Math.max(0.35, dayFactor));
        gl.uniform1f(this.chunkCutoutLoc.daylight, u[31]);
        gl.uniform3f(this.chunkCutoutLoc.sunDir, 0.4, 0.8, 0.5);
        gl.uniform1f(this.chunkCutoutLoc.inWater, 0.0);
        gl.uniform1f(this.chunkCutoutLoc.passMode, 3.0);
        gl.bindVertexArray(this.viewmodelBuf.vao); gl.drawArrays(gl.TRIANGLES, 0, this.viewmodelBuf.vertCount);
        drawCalls++; gl.disable(gl.BLEND);
      }
    }

    gl.depthMask(true); gl.bindVertexArray(null);
    if (trackRenderAllocs && typeof selunecraftMbt.mc_v3_end_render_alloc_frame === "function") {
      selunecraftMbt.mc_v3_end_render_alloc_frame();
    }
    const s = this._renderStats;
    s.drawCalls = drawCalls; s.loadedChunks = this.chunks.size;
    s.renderedQuads = Math.floor(renderedVerts / 6); s.renderedTris = Math.floor(renderedVerts / 3);
    s.glassQuads = this.totalGlassQuads; s.cutoutQuads = this.totalCutoutQuads; s.solidBlocks = this.totalSolidBlocks;
    s.activeParticles = this.activeParticles; s.renderedMobs = mobBoxes;
    s.renderedItems = itemCount + renderedGearDrops; s.renderedGearDrops = renderedGearDrops;
    s.renderedMoonglows = renderedMoonglows; s.heldGearId = heldGearId;
    s.gearAction = GEAR_ACTIONS[action]; s.lunarPhase = lunarPhase; s.passCount = 9;
    s.bloomEnabled = this.bloomEnabled && bloomActive; s.bloomActive = bloomActive;
    s.bloomFallback = this.bloomFallback; s.additiveGlowActive = this.additiveGlowActive;
    s.usePackedVertices = this.usePackedVertices;
    s.packedSubchunkCount = this.packedSubchunks.size; s.packedDrawCalls = packedDrawCalls;
    return s;
  }
}
