#!/usr/bin/env node
/**
 * SeluneCraft v3 — 59-Model GLB Binary, Geometry, Grounding & Renderer Wiring Audit
 *
 * Pure Node ESM audit script (zero external dependencies) closing FINDINGS.md B.5:
 *   1. Verifies all 59 .glb models in site/play/assets/models/ (and mirror parity
 *      with games/selunecraft/web/assets/models/) against manifest.json & asset_release.mbt.
 *   2. Parses every GLB binary (glTF 2.0 magic/version/JSON+BIN chunks, meshes, primitives,
 *      accessors, node hierarchies) and validates:
 *        - non-zero primitives & triangles matching manifest and <= triangle_budget
 *        - all POSITION coordinates finite, zero degenerate triangles (area > 1e-6)
 *        - UNSIGNED_SHORT index compatibility with WebGL2 RendererV3
 *        - grounded Y-min pivot (min_y within +-0.02 of 0.0; flags floating or sunk feet)
 *        - floating geometric-center pivot (|center| <= 0.02 on X/Y/Z)
 *        - held-gear grip_pivot & viewmodel_hand item_socket bounds
 *        - node transform compatibility with RendererV3::draw_glb_asset_with_nodes
 *   3. Cross-checks every model ID against live self.glb_registry.get(...) draw mappings
 *      in games/selunecraft/src/web_v3/render/renderer.mbt — honestly distinguishing
 *      wired_live_draw vs loaded_unwired (never claiming 59/59 drawn when fewer are wired).
 *
 * Usage:
 *   node games/selunecraft/tests/glb_59_audit.mjs [options]
 *     --models-dir <dir>    Override models directory (default: site/play/assets/models)
 *     --out <path>          Write JSON audit receipt to <path>
 *     --json                Print JSON receipt to stdout instead of summary table
 *     --require-all-wired   Exit non-zero if any of the 59 models lacks a renderer draw mapping
 *     --strict-clean        Fail if git working tree is dirty before/after run
 *     --help, -h            Show usage
 */

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import zlib from "node:zlib";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");

const DEFAULT_MODELS_DIR = path.join(REPO_ROOT, "site", "play", "assets", "models");
const MIRROR_MODELS_DIR = path.join(REPO_ROOT, "games", "selunecraft", "web", "assets", "models");
const SITE_ASSETS_DIR = path.join(REPO_ROOT, "site", "assets");
const GAMES_ASSETS_DIR = path.join(REPO_ROOT, "games", "selunecraft", "assets");
const ASSET_RELEASE_MBT = path.join(REPO_ROOT, "games", "selunecraft", "src", "web", "asset_release.mbt");
const RENDERER_MBT = path.join(REPO_ROOT, "games", "selunecraft", "src", "web_v3", "render", "renderer.mbt");
const APP_V3_MBT = path.join(REPO_ROOT, "games", "selunecraft", "src", "web_v3", "app", "app_v3.mbt");
const ENTITIES_MBT = path.join(REPO_ROOT, "games", "selunecraft", "src", "entities", "entities.mbt");

const GLB_MAGIC = 0x46546c67; // "glTF"
const GLB_VERSION = 2;
const CHUNK_JSON = 0x4e4f534a; // "JSON"
const CHUNK_BIN = 0x004e4942;  // "BIN\0"

// Active runtime models that MUST be drawn in renderer.mbt + app_v3.mbt today:
// 2 Twin Moonglows + 4 active MobKinds (0=MoonWisp, 1=GlowSheep/MoonSheep, 2=UmbraSlime, 3=ShadowStalker/StarStalker)
// + 1 first-person viewmodel_hand + 18 held tools/gear (gear IDs 1..18 via render_held_glb_viewmodel)
const REQUIRED_ACTIVE_RENDERER_MODELS = [
  "CitrineSolarOrb",
  "BluishWhiteLunarOrb",
  "moonwisp",
  "MoonSheep",
  "UmbraSlime",
  "StarStalker",
  "viewmodel_hand",
  "wood_pickaxe",
  "wood_axe",
  "wood_shovel",
  "wood_sword",
  "stone_pickaxe",
  "stone_axe",
  "stone_shovel",
  "stone_sword",
  "moonsteel_pickaxe",
  "moonsteel_axe",
  "moonsteel_shovel",
  "moonsteel_sword",
  "silverfire_pickaxe",
  "silverfire_axe",
  "silverfire_shovel",
  "silverfire_sword",
  "torch",
  "moonberry",
];

// Origin classification per Spec D (02-BLENDER-ASSET-AND-VFX-SPECS.md) & asset_check.mbt
const FLOATING_IDS = new Set([
  "CitrineSolarOrb",
  "BluishWhiteLunarOrb",
  "moonwisp",
  "lanternfin",
  "shrine_moonstone",
  "moonglow_vfx",
  "shrine_beacon",
  "crystal_resonance",
  "lunar_spell_vfx",
  "solar_spell_vfx",
  "ambient_motes",
  "water_splash",
  "weather_rain",
  "weather_snow",
  "mining_hit_feedback",
]);

const VIEWMODEL_SOCKET_IDS = new Set(["viewmodel_hand"]);

function expectedOriginRule(entry) {
  const id = entry.member_id;
  if (VIEWMODEL_SOCKET_IDS.has(id)) return "item_socket";
  if (FLOATING_IDS.has(id) || entry.kind === "vfx" || entry.kind === "moonglow") return "geometric_center";
  if (entry.kind === "gear" || entry.card_id === "SC3-DA-023" || entry.card_id === "SC3-DA-024") return "grip_pivot";
  return "bottom_center";
}

function parseArgs(argv) {
  const opts = {
    modelsDir: DEFAULT_MODELS_DIR,
    outPath: null,
    jsonOnly: false,
    requireAllWired: false,
    strictClean: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--help" || a === "-h") opts.help = true;
    else if (a === "--json") opts.jsonOnly = true;
    else if (a === "--require-all-wired") opts.requireAllWired = true;
    else if (a === "--strict-clean") opts.strictClean = true;
    else if (a === "--models-dir" && i + 1 < argv.length) opts.modelsDir = path.resolve(argv[++i]);
    else if (a === "--out" && i + 1 < argv.length) opts.outPath = path.resolve(argv[++i]);
    else throw new Error(`Unknown option: ${a}`);
  }
  return opts;
}

function sha256Buf(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function gitStatusShort() {
  return execFileSync("git", ["-C", REPO_ROOT, "status", "--porcelain"], { encoding: "utf8" }).trim();
}

function gitRevParseSafe(ref) {
  try {
    return execFileSync("git", ["-C", REPO_ROOT, "rev-parse", ref], { encoding: "utf8" }).trim();
  } catch {
    return null;
  }
}

function verifyPngBuffer(buf) {
  if (buf.byteLength < 33) return { ok: false, width: 0, height: 0, reason: "TOO_SMALL" };
  const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  for (let i = 0; i < 8; i += 1) {
    if (buf[i] !== sig[i]) return { ok: false, width: 0, height: 0, reason: "BAD_PNG_SIGNATURE" };
  }
  const dv = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  let off = 8;
  let width = 0;
  let height = 0;
  let sawIhdr = false;
  let sawIend = false;
  while (off + 12 <= buf.byteLength) {
    const clen = dv.getUint32(off, false);
    if (off + 12 + clen > buf.byteLength) {
      return { ok: false, width, height, reason: "CHUNK_OVERFLOW" };
    }
    const typeAndData = buf.subarray(off + 4, off + 8 + clen);
    const crcGot = dv.getUint32(off + 8 + clen, false) >>> 0;
    const crcExp = zlib.crc32(typeAndData) >>> 0;
    if (crcGot !== crcExp) {
      return { ok: false, width, height, reason: "PNG_CRC_MISMATCH" };
    }
    const ctype = buf.subarray(off + 4, off + 8).toString("ascii");
    if (ctype === "IHDR") {
      width = dv.getUint32(off + 8, false);
      height = dv.getUint32(off + 12, false);
      sawIhdr = true;
    } else if (ctype === "IEND") {
      sawIend = true;
      break;
    }
    off += 12 + clen;
  }
  if (!sawIhdr || !sawIend || width <= 0 || height <= 0) {
    return { ok: false, width, height, reason: "MISSING_IHDR_OR_IEND" };
  }
  return { ok: true, width, height, reason: null };
}

function auditSiteAssets() {
  if (!fs.existsSync(SITE_ASSETS_DIR)) {
    return {
      ok: false,
      dir: path.relative(REPO_ROOT, SITE_ASSETS_DIR),
      tree_sha: null,
      file_count: 0,
      total_bytes: 0,
      aggregate_sha256: null,
      corrupt_pngs: [],
      mirror_drift: [],
      files: [],
      issues: ["MISSING_SITE_ASSETS_DIR"],
    };
  }
  const entries = [];
  const corruptPngs = [];
  const mirrorDrift = [];
  const issues = [];
  let totalBytes = 0;

  function walk(dir) {
    for (const ent of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const fp = path.join(dir, ent.name);
      if (ent.isDirectory()) walk(fp);
      else if (ent.isFile()) {
        const rel = path.relative(REPO_ROOT, fp).split(path.sep).join("/");
        const raw = fs.readFileSync(fp);
        const sha = sha256Buf(raw);
        totalBytes += raw.byteLength;
        const isPng = ent.name.toLowerCase().endsWith(".png");
        let pngMeta = null;
        if (isPng) {
          pngMeta = verifyPngBuffer(raw);
          if (!pngMeta.ok) {
            corruptPngs.push(`${rel}:${pngMeta.reason}`);
            issues.push(`CORRUPT_SITE_ASSET_PNG(${rel}:${pngMeta.reason})`);
          }
        }
        let gamesMirrorMatch = null;
        const mirrorPath = path.join(GAMES_ASSETS_DIR, ent.name);
        if (fs.existsSync(mirrorPath)) {
          const mSha = sha256Buf(fs.readFileSync(mirrorPath));
          gamesMirrorMatch = mSha === sha;
          if (!gamesMirrorMatch) {
            mirrorDrift.push(ent.name);
            issues.push(`SITE_ASSET_MIRROR_DRIFT(${ent.name})`);
          }
        }
        entries.push({
          path: rel,
          file: ent.name,
          size_bytes: raw.byteLength,
          sha256: sha,
          width: pngMeta ? pngMeta.width : null,
          height: pngMeta ? pngMeta.height : null,
          png_crc_ok: pngMeta ? pngMeta.ok : null,
          games_mirror_match: gamesMirrorMatch,
        });
      }
    }
  }
  walk(SITE_ASSETS_DIR);
  entries.sort((a, b) => a.path.localeCompare(b.path));
  const agg = crypto.createHash("sha256");
  for (const e of entries) {
    agg.update(`${e.path}\0${e.size_bytes}\0${e.sha256}\n`, "utf8");
  }
  if (entries.length === 0) issues.push("EMPTY_SITE_ASSETS_DIR");
  return {
    ok: issues.length === 0,
    dir: path.relative(REPO_ROOT, SITE_ASSETS_DIR),
    tree_sha: gitRevParseSafe("HEAD:site/assets"),
    file_count: entries.length,
    total_bytes: totalBytes,
    aggregate_sha256: agg.digest("hex"),
    corrupt_pngs: corruptPngs,
    mirror_drift: mirrorDrift,
    files: entries,
    issues,
  };
}

// 4x4 column-major matrix math for exact glTF node hierarchy transforms
function mat4Identity() {
  return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
}

function mat4Mul(a, b) {
  const out = new Array(16).fill(0);
  for (let col = 0; col < 4; col += 1) {
    for (let row = 0; row < 4; row += 1) {
      out[col * 4 + row] =
        a[0 * 4 + row] * b[col * 4 + 0] +
        a[1 * 4 + row] * b[col * 4 + 1] +
        a[2 * 4 + row] * b[col * 4 + 2] +
        a[3 * 4 + row] * b[col * 4 + 3];
    }
  }
  return out;
}

function mat4FromTRS(t, r, s) {
  const [tx, ty, tz] = t || [0, 0, 0];
  const [qx, qy, qz, qw] = r || [0, 0, 0, 1];
  const [sx, sy, sz] = s || [1, 1, 1];
  const x2 = qx + qx, y2 = qy + qy, z2 = qz + qz;
  const xx = qx * x2, xy = qx * y2, xz = qx * z2;
  const yy = qy * y2, yz = qy * z2, zz = qz * z2;
  const wx = qw * x2, wy = qw * y2, wz = qw * z2;
  return [
    (1 - (yy + zz)) * sx, (xy + wz) * sx, (xz - wy) * sx, 0,
    (xy - wz) * sy, (1 - (xx + zz)) * sy, (yz + wx) * sy, 0,
    (xz + wy) * sz, (yz - wx) * sz, (1 - (xx + yy)) * sz, 0,
    tx, ty, tz, 1,
  ];
}

function mat4TransformPoint(m, x, y, z) {
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12],
    m[1] * x + m[5] * y + m[9] * z + m[13],
    m[2] * x + m[6] * y + m[10] * z + m[14],
  ];
}

function nodeLocalMat4(node) {
  if (Array.isArray(node.matrix) && node.matrix.length === 16) return node.matrix.slice();
  return mat4FromTRS(node.translation, node.rotation, node.scale);
}

function hasNonIdentityRotOrScale(node) {
  if (Array.isArray(node.matrix) && node.matrix.length === 16) return true;
  if (Array.isArray(node.rotation)) {
    const [x, y, z, w] = node.rotation;
    if (Math.abs(x) > 1e-4 || Math.abs(y) > 1e-4 || Math.abs(z) > 1e-4 || Math.abs(Math.abs(w) - 1) > 1e-4) {
      return true;
    }
  }
  if (Array.isArray(node.scale)) {
    const [sx, sy, sz] = node.scale;
    if (Math.abs(sx - 1) > 1e-4 || Math.abs(sy - 1) > 1e-4 || Math.abs(sz - 1) > 1e-4) {
      return true;
    }
  }
  return false;
}

const COMP_BYTE_SIZE = {
  5120: 1, // BYTE
  5121: 1, // UNSIGNED_BYTE
  5122: 2, // SHORT
  5123: 2, // UNSIGNED_SHORT
  5125: 4, // UNSIGNED_INT
  5126: 4, // FLOAT
};

const TYPE_NUM_COMPS = {
  SCALAR: 1,
  VEC2: 2,
  VEC3: 3,
  VEC4: 4,
  MAT2: 4,
  MAT3: 9,
  MAT4: 16,
};

function readAccessor(gltf, binBuf, accessorIdx) {
  const acc = gltf.accessors?.[accessorIdx];
  if (!acc) throw new Error(`Missing accessor ${accessorIdx}`);
  if (acc.bufferView === undefined) throw new Error(`Accessor ${accessorIdx} missing bufferView`);
  const bv = gltf.bufferViews?.[acc.bufferView];
  if (!bv) throw new Error(`Missing bufferView ${acc.bufferView}`);
  const compSize = COMP_BYTE_SIZE[acc.componentType];
  const numComps = TYPE_NUM_COMPS[acc.type];
  if (!compSize || !numComps) {
    throw new Error(`Unsupported accessor format componentType=${acc.componentType} type=${acc.type}`);
  }
  const elemSize = compSize * numComps;
  const stride = bv.byteStride && bv.byteStride > 0 ? bv.byteStride : elemSize;
  const baseOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const endByte = baseOffset + (acc.count > 0 ? (acc.count - 1) * stride + elemSize : 0);
  if (baseOffset < 0 || endByte > binBuf.byteLength) {
    throw new Error(`Accessor ${accessorIdx} out of BIN bounds (${endByte} > ${binBuf.byteLength})`);
  }
  const out = new Array(acc.count * numComps);
  const dv = new DataView(binBuf.buffer, binBuf.byteOffset, binBuf.byteLength);
  for (let i = 0; i < acc.count; i += 1) {
    const off = baseOffset + i * stride;
    for (let c = 0; c < numComps; c += 1) {
      const p = off + c * compSize;
      let val;
      switch (acc.componentType) {
        case 5120: val = dv.getInt8(p); break;
        case 5121: val = dv.getUint8(p); break;
        case 5122: val = dv.getInt16(p, true); break;
        case 5123: val = dv.getUint16(p, true); break;
        case 5125: val = dv.getUint32(p, true); break;
        case 5126: val = dv.getFloat32(p, true); break;
        default: throw new Error(`Unhandled componentType ${acc.componentType}`);
      }
      out[i * numComps + c] = val;
    }
  }
  return { acc, data: out, numComps };
}

function parseAndAuditGlb(buf) {
  if (buf.byteLength < 20) throw new Error(`File too small (${buf.byteLength} bytes)`);
  const dv = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  const magic = dv.getUint32(0, true);
  const version = dv.getUint32(4, true);
  const declaredLen = dv.getUint32(8, true);
  if (magic !== GLB_MAGIC) throw new Error(`Bad GLB magic 0x${magic.toString(16)}`);
  if (version !== GLB_VERSION) throw new Error(`Unsupported glTF version ${version}`);
  if (declaredLen !== buf.byteLength) {
    throw new Error(`Declared GLB length ${declaredLen} != file size ${buf.byteLength}`);
  }

  let offset = 12;
  let gltf = null;
  let binBuf = null;
  while (offset + 8 <= buf.byteLength) {
    const chunkLen = dv.getUint32(offset, true);
    const chunkType = dv.getUint32(offset + 4, true);
    offset += 8;
    if (offset + chunkLen > buf.byteLength) {
      throw new Error(`Chunk overflows GLB (${offset + chunkLen} > ${buf.byteLength})`);
    }
    const slice = buf.subarray(offset, offset + chunkLen);
    if (chunkType === CHUNK_JSON && gltf === null) {
      gltf = JSON.parse(slice.toString("utf8"));
    } else if (chunkType === CHUNK_BIN && binBuf === null) {
      binBuf = slice;
    }
    offset += chunkLen;
  }
  if (!gltf) throw new Error("Missing JSON chunk");
  if (!binBuf) throw new Error("Missing BIN chunk");

  const meshes = gltf.meshes || [];
  const nodes = gltf.nodes || [];
  if (meshes.length === 0) throw new Error("GLB contains 0 meshes");

  // Compute parent pointers for node hierarchy
  const parentOf = new Array(nodes.length).fill(-1);
  for (let i = 0; i < nodes.length; i += 1) {
    for (const ch of nodes[i].children || []) {
      if (ch >= 0 && ch < nodes.length) parentOf[ch] = i;
    }
  }

  const worldMats = new Array(nodes.length);
  const rendererTrans = new Array(nodes.length);
  const nonIdentityTransformNodes = [];

  function computeNodeWorld(idx, depth = 0) {
    if (worldMats[idx]) return worldMats[idx];
    if (depth > 32) throw new Error(`Cycle in glTF node hierarchy at node ${idx}`);
    const local = nodeLocalMat4(nodes[idx]);
    const p = parentOf[idx];
    const w = p >= 0 ? mat4Mul(computeNodeWorld(p, depth + 1), local) : local;
    worldMats[idx] = w;
    return w;
  }

  function computeRendererTrans(idx, depth = 0) {
    if (rendererTrans[idx]) return rendererTrans[idx];
    if (depth > 32) throw new Error(`Cycle in glTF node hierarchy at node ${idx}`);
    const t = nodes[idx].translation || [0, 0, 0];
    const p = parentOf[idx];
    const pt = p >= 0 ? computeRendererTrans(p, depth + 1) : [0, 0, 0];
    rendererTrans[idx] = [pt[0] + t[0], pt[1] + t[1], pt[2] + t[2]];
    return rendererTrans[idx];
  }

  for (let i = 0; i < nodes.length; i += 1) {
    computeNodeWorld(i);
    computeRendererTrans(i);
    if (hasNonIdentityRotOrScale(nodes[i])) {
      nonIdentityTransformNodes.push(nodes[i].name || `node_${i}`);
    }
  }

  // Build list of (meshIdx, worldMat, rendererOffset) draw instances
  const meshNodes = [];
  for (let i = 0; i < nodes.length; i += 1) {
    if (typeof nodes[i].mesh === "number" && nodes[i].mesh >= 0 && nodes[i].mesh < meshes.length) {
      meshNodes.push({ nodeIdx: i, meshIdx: nodes[i].mesh, mat: worldMats[i], rOff: rendererTrans[i] });
    }
  }
  if (meshNodes.length === 0) {
    for (let mi = 0; mi < meshes.length; mi += 1) {
      meshNodes.push({ nodeIdx: -1, meshIdx: mi, mat: mat4Identity(), rOff: [0, 0, 0] });
    }
  }

  let primitiveCount = 0;
  let totalVertices = 0;
  let totalTriangles = 0;
  let nonFiniteCount = 0;
  let degenerateTriangles = 0;
  let color0Primitives = 0;
  let normalPrimitives = 0;
  let ushortCompatible = true;

  const worldMin = [Infinity, Infinity, Infinity];
  const worldMax = [-Infinity, -Infinity, -Infinity];
  const renderMin = [Infinity, Infinity, Infinity];
  const renderMax = [-Infinity, -Infinity, -Infinity];

  for (const inst of meshNodes) {
    const mesh = meshes[inst.meshIdx];
    const prims = mesh.primitives || [];
    for (const prim of prims) {
      primitiveCount += 1;
      const mode = prim.mode === undefined ? 4 : prim.mode;
      if (mode !== 4) throw new Error(`Unsupported primitive mode ${mode} (expected TRIANGLES=4)`);
      const posIdx = prim.attributes?.POSITION;
      if (posIdx === undefined) throw new Error(`Primitive missing POSITION attribute`);
      if (prim.attributes?.COLOR_0 !== undefined) color0Primitives += 1;
      if (prim.attributes?.NORMAL !== undefined) normalPrimitives += 1;

      const pos = readAccessor(gltf, binBuf, posIdx);
      if (pos.acc.componentType !== 5126 || pos.acc.type !== "VEC3") {
        throw new Error(`POSITION must be FLOAT VEC3`);
      }
      const vCount = pos.acc.count;
      totalVertices += vCount;
      if (vCount > 65535) ushortCompatible = false;

      const worldVerts = new Array(vCount);
      for (let vi = 0; vi < vCount; vi += 1) {
        const lx = pos.data[vi * 3 + 0];
        const ly = pos.data[vi * 3 + 1];
        const lz = pos.data[vi * 3 + 2];
        if (!Number.isFinite(lx) || !Number.isFinite(ly) || !Number.isFinite(lz)) {
          nonFiniteCount += 1;
          worldVerts[vi] = [0, 0, 0];
          continue;
        }
        const wp = mat4TransformPoint(inst.mat, lx, ly, lz);
        const rp = [lx + inst.rOff[0], ly + inst.rOff[1], lz + inst.rOff[2]];
        worldVerts[vi] = wp;
        for (let k = 0; k < 3; k += 1) {
          if (!Number.isFinite(wp[k])) nonFiniteCount += 1;
          if (wp[k] < worldMin[k]) worldMin[k] = wp[k];
          if (wp[k] > worldMax[k]) worldMax[k] = wp[k];
          if (rp[k] < renderMin[k]) renderMin[k] = rp[k];
          if (rp[k] > renderMax[k]) renderMax[k] = rp[k];
        }
      }

      let indices;
      if (prim.indices !== undefined) {
        const idxAcc = readAccessor(gltf, binBuf, prim.indices);
        if (idxAcc.acc.componentType === 5125) ushortCompatible = false;
        indices = idxAcc.data;
      } else {
        indices = new Array(vCount);
        for (let vi = 0; vi < vCount; vi += 1) indices[vi] = vi;
      }
      if (indices.length % 3 !== 0) {
        throw new Error(`Index count ${indices.length} not divisible by 3`);
      }
      const tris = indices.length / 3;
      totalTriangles += tris;

      for (let t = 0; t < tris; t += 1) {
        const i0 = indices[t * 3 + 0];
        const i1 = indices[t * 3 + 1];
        const i2 = indices[t * 3 + 2];
        if (i0 >= vCount || i1 >= vCount || i2 >= vCount) {
          throw new Error(`Index out of vertex range (${i0},${i1},${i2} >= ${vCount})`);
        }
        const a = worldVerts[i0];
        const b = worldVerts[i1];
        const c = worldVerts[i2];
        const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
        const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
        const cx = uy * vz - uz * vy;
        const cy = uz * vx - ux * vz;
        const cz = ux * vy - uy * vx;
        const area = 0.5 * Math.hypot(cx, cy, cz);
        if (!Number.isFinite(area) || area <= 1e-6) degenerateTriangles += 1;
      }
    }
  }

  return {
    mesh_count: meshes.length,
    node_count: nodes.length,
    mesh_node_count: meshNodes.length,
    primitive_count: primitiveCount,
    vertices: totalVertices,
    triangles: totalTriangles,
    non_finite_count: nonFiniteCount,
    degenerate_triangles: degenerateTriangles,
    color0_primitives: color0Primitives,
    normal_primitives: normalPrimitives,
    ushort_compatible: ushortCompatible,
    non_identity_transform_nodes: nonIdentityTransformNodes,
    world_bounds_min: worldMin.map((v) => Number(v.toFixed(6))),
    world_bounds_max: worldMax.map((v) => Number(v.toFixed(6))),
    renderer_bounds_min: renderMin.map((v) => Number(v.toFixed(6))),
    renderer_bounds_max: renderMax.map((v) => Number(v.toFixed(6))),
  };
}

function checkPivotBounds(originRule, bmin, bmax) {
  const issues = [];
  if (bmin.some((v) => !Number.isFinite(v)) || bmax.some((v) => !Number.isFinite(v))) {
    return { ok: false, issues: ["NON_FINITE_BOUNDS"] };
  }
  for (let k = 0; k < 3; k += 1) {
    if (bmin[k] > bmax[k]) issues.push(`INVERTED_AXIS_${k}`);
  }
  const cx = 0.5 * (bmin[0] + bmax[0]);
  const cy = 0.5 * (bmin[1] + bmax[1]);
  const cz = 0.5 * (bmin[2] + bmax[2]);
  const spanX = bmax[0] - bmin[0];
  const spanY = bmax[1] - bmin[1];
  const spanZ = bmax[2] - bmin[2];

  if (originRule === "bottom_center") {
    if (bmin[1] > 0.02) issues.push(`FLOATING_FEET(min_y=${bmin[1]})`);
    else if (bmin[1] < -0.02) issues.push(`SUNK_FEET(min_y=${bmin[1]})`);
    if (bmax[1] <= 0.0) issues.push(`NO_POSITIVE_HEIGHT(max_y=${bmax[1]})`);
    if (Math.abs(cx) > 0.15) issues.push(`X_ORIGIN_OFFSET(cx=${cx.toFixed(4)})`);
  } else if (originRule === "geometric_center") {
    if (Math.abs(cx) > 0.02 || Math.abs(cy) > 0.02 || Math.abs(cz) > 0.02) {
      issues.push(`FLOATING_CENTER_DRIFT(${cx.toFixed(4)},${cy.toFixed(4)},${cz.toFixed(4)})`);
    }
  } else if (originRule === "grip_pivot") {
    if (bmax[1] <= 0.05) issues.push(`PIVOT_AT_TIP(max_y=${bmax[1]})`);
    if (bmin[1] > 0.05) issues.push(`PIVOT_BELOW_MESH(min_y=${bmin[1]})`);
    if (bmax[1] <= -bmin[1]) issues.push(`PIVOT_OFFSET_TOWARD_TIP(${bmin[1]}..${bmax[1]})`);
    if (spanX > 0.70 || spanZ > 0.70 || spanY > 2.0) {
      issues.push(`VIEWMODEL_SPAN_EXCEEDED(${spanX.toFixed(3)}x${spanY.toFixed(3)}x${spanZ.toFixed(3)})`);
    }
  } else if (originRule === "item_socket") {
    if (bmax[1] <= 0.05 || bmin[1] >= 0.0) {
      issues.push(`ITEM_SOCKET_OUTSIDE_HAND(${bmin[1]}..${bmax[1]})`);
    }
    if (spanX > 0.40 || spanZ > 0.40 || spanY > 2.0) {
      issues.push(`HAND_SPAN_EXCEEDED(${spanX.toFixed(3)}x${spanY.toFixed(3)}x${spanZ.toFixed(3)})`);
    }
  }
  return { ok: issues.length === 0, issues };
}

function extractRequiredInventory() {
  const src = fs.readFileSync(ASSET_RELEASE_MBT, "utf8");
  const body = src.split("pub fn v3_required_inventory()")[1].split("}")[0];
  const pairs = [];
  const re = /\(\s*"(SC3-DA-\d+)"\s*,\s*"([^"]+)"\s*\)/g;
  let m;
  while ((m = re.exec(body)) !== null) {
    pairs.push({ card_id: m[1], member_id: m[2] });
  }
  return pairs;
}

function extractRendererMappings() {
  const src = fs.readFileSync(RENDERER_MBT, "utf8");
  const lines = src.split("\n");
  const referenced = new Map(); // id -> Array<{ file, line, pass }>
  const addRef = (id, file, line, pass) => {
    if (!referenced.has(id)) referenced.set(id, []);
    referenced.get(id).push({ file, line, pass });
  };

  // 1. Direct self.glb_registry.get("...") lookups in renderer.mbt
  const re = /glb_registry\.get\(\s*"([^"]+)"\s*\)/g;
  const heldFnIdx = lines.findIndex((l) => l.includes("fn RendererV3::render_held_glb_viewmodel("));
  for (let i = 0; i < lines.length; i += 1) {
    let m;
    while ((m = re.exec(lines[i])) !== null) {
      const id = m[1];
      const pass = heldFnIdx >= 0 && i >= heldFnIdx ? "held_viewmodel_pass" : "world_pass_direct";
      addRef(id, "renderer.mbt", i + 1, pass);
    }
  }

  // 2. Verify render_held_glb_viewmodel exists in renderer.mbt and draws via self.glb_registry.get(asset_key)
  let heldViewmodelFnLine = -1;
  let heldViewmodelActive = false;
  if (heldFnIdx >= 0) {
    heldViewmodelFnLine = heldFnIdx + 1;
    const heldSlice = lines.slice(heldFnIdx, Math.min(lines.length, heldFnIdx + 140)).join("\n");
    if (
      heldSlice.includes("self.glb_registry.get(asset_key)") &&
      heldSlice.includes("draw_glb_asset_with_nodes")
    ) {
      heldViewmodelActive = true;
    }
  }

  // 3. Trace live call sites & gear key mapper fed into render_held_glb_viewmodel in app_v3.mbt
  const heldCallLines = [];
  if (heldViewmodelActive && fs.existsSync(APP_V3_MBT)) {
    const appSrc = fs.readFileSync(APP_V3_MBT, "utf8");
    const appLines = appSrc.split("\n");
    let usesGearKeyMapper = false;
    for (let i = 0; i < appLines.length; i += 1) {
      if (appLines[i].includes("render_held_glb_viewmodel(")) {
        heldCallLines.push(i + 1);
        const callWindow = appLines.slice(Math.max(0, i - 3), Math.min(appLines.length, i + 8)).join("\n");
        if (callWindow.includes("gear_glb_key_for_id")) {
          usesGearKeyMapper = true;
        }
        const litRe = /render_held_glb_viewmodel\([^)]*"([^"]+)"/s;
        const lm = litRe.exec(callWindow);
        if (lm && lm[1]) {
          addRef(lm[1], "app_v3.mbt", i + 1, "held_viewmodel_pass");
        }
      }
    }
    if (usesGearKeyMapper) {
      const mapStart = appLines.findIndex((l) => l.includes("fn gear_glb_key_for_id("));
      if (mapStart >= 0) {
        let braceDepth = 0;
        let sawOpen = false;
        const armRe = /=>\s*"([^"]+)"/;
        for (let i = mapStart; i < appLines.length; i += 1) {
          const line = appLines[i];
          for (const ch of line) {
            if (ch === "{") {
              braceDepth += 1;
              sawOpen = true;
            } else if (ch === "}") {
              braceDepth -= 1;
            }
          }
          const am = armRe.exec(line);
          if (am && am[1].length > 0) {
            addRef(am[1], "app_v3.mbt", i + 1, "held_viewmodel_pass");
          }
          if (sawOpen && braceDepth <= 0) break;
        }
      }
    }
  }

  // Extract species dispatch mapping lines around mob_kind / EXTRA_KIND_ENTITY
  const entityDispatchMatches = [];
  const spRe = /sp\s*==\s*(\d+)/g;
  for (let i = 0; i < lines.length; i += 1) {
    let m;
    while ((m = spRe.exec(lines[i])) !== null) {
      entityDispatchMatches.push({ species: Number(m[1]), line: i + 1, text: lines[i].trim() });
    }
  }
  return { referenced, entityDispatchMatches, heldViewmodelFnLine, heldViewmodelActive, heldCallLines };
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    console.log(
      "Usage: node games/selunecraft/tests/glb_59_audit.mjs [--models-dir <dir>] [--out <path>] [--json] [--require-all-wired] [--strict-clean]"
    );
    process.exit(0);
  }

  let initialStatus = "";
  if (opts.strictClean) {
    initialStatus = gitStatusShort();
    if (initialStatus.length > 0) {
      console.error("FAIL: --strict-clean requested on dirty git working tree");
      process.exit(1);
    }
  }

  const manifestPath = path.join(opts.modelsDir, "manifest.json");
  if (!fs.existsSync(manifestPath)) {
    throw new Error(`Missing manifest.json at ${manifestPath}`);
  }
  const manifestRaw = fs.readFileSync(manifestPath);
  const manifestSha256 = sha256Buf(manifestRaw);
  const scriptSha256 = sha256Buf(fs.readFileSync(__filename));
  const manifest = JSON.parse(manifestRaw.toString("utf8"));
  const required = extractRequiredInventory();
  const requiredMap = new Map(required.map((r) => [r.member_id, r.card_id]));
  const {
    referenced: rendererMap,
    entityDispatchMatches,
    heldViewmodelFnLine,
    heldViewmodelActive,
    heldCallLines,
  } = extractRendererMappings();

  const diskGlbs = fs
    .readdirSync(opts.modelsDir)
    .filter((f) => f.endsWith(".glb"))
    .sort();

  const results = [];
  const failures = [];
  const warnings = [];
  const seenIds = new Set();
  const seenFiles = new Set();

  let totalBytes = 0;
  let totalTriangles = 0;
  let totalBudget = 0;
  let floatingFeetCount = 0;
  let mirrorDriftCount = 0;
  let wiredLiveCount = 0;
  let loadedUnwiredCount = 0;
  const wiredByKind = {};
  const wiredByPass = { world_pass_direct: [], held_viewmodel_pass: [] };
  const unwiredByKind = {};

  for (const entry of manifest.models || []) {
    const id = entry.member_id;
    const file = entry.file;
    const fullPath = path.join(opts.modelsDir, file);
    const originRule = expectedOriginRule(entry);
    seenIds.add(id);
    seenFiles.add(file);

    const refs = rendererMap.get(id) || [];
    const drawPasses = [...new Set(refs.map((r) => r.pass))];
    const rec = {
      member_id: id,
      card_id: entry.card_id,
      kind: entry.kind,
      package_type: entry.package_type,
      file,
      origin_rule: originRule,
      status: "passed",
      issues: [],
      renderer_status: refs.length > 0 ? "wired_live_draw" : "loaded_unwired",
      renderer_passes: drawPasses,
      renderer_refs: refs.map((r) => `${r.file}:${r.line}`),
    };

    if (!requiredMap.has(id)) {
      rec.issues.push(`UNEXPECTED_MEMBER_ID(${id})`);
    } else if (requiredMap.get(id) !== entry.card_id) {
      rec.issues.push(`CARD_ID_MISMATCH(expected=${requiredMap.get(id)},got=${entry.card_id})`);
    }

    if (!fs.existsSync(fullPath)) {
      rec.issues.push(`MISSING_GLB_FILE(${fullPath})`);
      rec.status = "failed";
      failures.push(`${id}: ${rec.issues.join(", ")}`);
      results.push(rec);
      continue;
    }

    const buf = fs.readFileSync(fullPath);
    const sha = sha256Buf(buf);
    totalBytes += buf.byteLength;
    rec.size_bytes = buf.byteLength;
    rec.sha256 = sha;

    if (buf.byteLength !== entry.size_bytes) {
      rec.issues.push(`SIZE_MISMATCH(manifest=${entry.size_bytes},disk=${buf.byteLength})`);
    }
    if (sha !== entry.sha256) {
      rec.issues.push(`SHA256_MISMATCH(manifest=${entry.sha256},disk=${sha})`);
    }

    // Check mirror parity against games/selunecraft/web/assets/models/ when auditing site/play/assets/models
    if (opts.modelsDir === DEFAULT_MODELS_DIR && fs.existsSync(MIRROR_MODELS_DIR)) {
      const mirrorPath = path.join(MIRROR_MODELS_DIR, file);
      if (!fs.existsSync(mirrorPath)) {
        mirrorDriftCount += 1;
        rec.issues.push(`MISSING_IN_WEB_MIRROR(${file})`);
      } else {
        const mSha = sha256Buf(fs.readFileSync(mirrorPath));
        if (mSha !== sha) {
          mirrorDriftCount += 1;
          rec.issues.push(`MIRROR_SHA256_DRIFT(${file})`);
        }
      }
    }

    try {
      const geo = parseAndAuditGlb(buf);
      Object.assign(rec, {
        meshes: geo.mesh_count,
        nodes: geo.node_count,
        primitives: geo.primitive_count,
        vertices: geo.vertices,
        triangles: geo.triangles,
        triangle_budget: entry.triangle_budget,
        color0_primitives: geo.color0_primitives,
        ushort_compatible: geo.ushort_compatible,
        world_bounds_min: geo.world_bounds_min,
        world_bounds_max: geo.world_bounds_max,
        renderer_bounds_min: geo.renderer_bounds_min,
        renderer_bounds_max: geo.renderer_bounds_max,
      });

      totalTriangles += geo.triangles;
      totalBudget += entry.triangle_budget;

      if (geo.primitive_count <= 0) rec.issues.push("ZERO_PRIMITIVES");
      if (geo.triangles <= 0) rec.issues.push("ZERO_TRIANGLES");
      if (geo.triangles !== entry.triangles) {
        rec.issues.push(`TRI_COUNT_MISMATCH(manifest=${entry.triangles},glb=${geo.triangles})`);
      }
      if (geo.triangles > entry.triangle_budget) {
        rec.issues.push(`OVER_BUDGET(${geo.triangles}>${entry.triangle_budget})`);
      }
      if (geo.non_finite_count > 0) rec.issues.push(`NON_FINITE_VERTS(${geo.non_finite_count})`);
      if (geo.degenerate_triangles > 0) rec.issues.push(`DEGENERATE_TRIS(${geo.degenerate_triangles})`);
      if (!geo.ushort_compatible) rec.issues.push("NOT_UNSIGNED_SHORT_COMPATIBLE");
      if (geo.color0_primitives !== geo.primitive_count) {
        rec.issues.push(`MISSING_COLOR_0(${geo.color0_primitives}/${geo.primitive_count})`);
      }

      const worldPivot = checkPivotBounds(originRule, geo.world_bounds_min, geo.world_bounds_max);
      if (!worldPivot.ok) {
        for (const iss of worldPivot.issues) {
          rec.issues.push(`WORLD_${iss}`);
          if (iss.startsWith("FLOATING_FEET") || iss.startsWith("SUNK_FEET")) floatingFeetCount += 1;
        }
      }
      const renderPivot = checkPivotBounds(originRule, geo.renderer_bounds_min, geo.renderer_bounds_max);
      if (!renderPivot.ok) {
        for (const iss of renderPivot.issues) {
          rec.issues.push(`RENDERER_${iss}`);
        }
      }
      if (geo.non_identity_transform_nodes.length > 0) {
        warnings.push(
          `${id}: non-identity node rotation/scale on [${geo.non_identity_transform_nodes.join(", ")}] (draw_glb_asset_with_nodes applies translation only)`
        );
      }
    } catch (err) {
      rec.issues.push(`GLB_PARSE_ERROR(${err.message})`);
    }

    if (rec.renderer_status === "wired_live_draw") {
      wiredLiveCount += 1;
      wiredByKind[entry.kind] = (wiredByKind[entry.kind] || 0) + 1;
      for (const dp of rec.renderer_passes) {
        if (!wiredByPass[dp]) wiredByPass[dp] = [];
        wiredByPass[dp].push(id);
      }
    } else {
      loadedUnwiredCount += 1;
      unwiredByKind[entry.kind] = (unwiredByKind[entry.kind] || 0) + 1;
    }

    if (rec.issues.length > 0) {
      rec.status = "failed";
      failures.push(`${id}: ${rec.issues.join(", ")}`);
    }
    results.push(rec);
  }

  // Missing required inventory members or unreferenced GLBs on disk
  for (const r of required) {
    if (!seenIds.has(r.member_id)) {
      failures.push(`MISSING_REQUIRED_MEMBER: ${r.member_id} (${r.card_id})`);
    }
  }
  for (const f of diskGlbs) {
    if (!seenFiles.has(f)) {
      failures.push(`ORPHAN_GLB_ON_DISK: ${f}`);
    }
  }
  if (manifest.model_count !== 59 || results.length !== 59 || diskGlbs.length !== 59) {
    failures.push(
      `MODEL_COUNT_MISMATCH(manifest=${manifest.model_count},entries=${results.length},disk=${diskGlbs.length},expected=59)`
    );
  }
  if (manifest.total_bytes !== totalBytes) {
    failures.push(`TOTAL_BYTES_MISMATCH(manifest=${manifest.total_bytes},disk=${totalBytes})`);
  }

  // Verify every active runtime model is wired in renderer.mbt
  const missingActiveWired = REQUIRED_ACTIVE_RENDERER_MODELS.filter((id) => !rendererMap.has(id));
  for (const id of missingActiveWired) {
    failures.push(`ACTIVE_RUNTIME_MODEL_NOT_WIRED_IN_RENDERER: ${id}`);
  }
  if (opts.requireAllWired && loadedUnwiredCount > 0) {
    failures.push(`REQUIRE_ALL_WIRED_FAILED: ${loadedUnwiredCount}/59 models are loaded_unwired in renderer.mbt`);
  }

  if (opts.strictClean) {
    const finalStatus = gitStatusShort();
    if (finalStatus !== initialStatus) {
      failures.push("STRICT_CLEAN_MUTATED_WORKING_TREE");
    }
  }

  const passedGeometry = results.filter((r) => r.status === "passed").length;
  const failedGeometry = results.length - passedGeometry;

  const modelsAgg = crypto.createHash("sha256");
  for (const r of [...results].sort((a, b) => a.file.localeCompare(b.file))) {
    modelsAgg.update(`${r.file}\0${r.size_bytes || 0}\0${r.sha256 || ""}\n`, "utf8");
  }
  const modelsAggregateSha256 = modelsAgg.digest("hex");

  const siteAssets = auditSiteAssets();
  if (opts.modelsDir === DEFAULT_MODELS_DIR && !siteAssets.ok) {
    for (const iss of siteAssets.issues) failures.push(iss);
  }

  const receipt = {
    schema: "selunecraft-glb-59-audit/1",
    script_sha256: scriptSha256,
    manifest_sha256: manifestSha256,
    models_aggregate_sha256: modelsAggregateSha256,
    git: {
      head: gitRevParseSafe("HEAD"),
      tree: gitRevParseSafe("HEAD^{tree}"),
      dirty: gitStatusShort().length > 0,
    },
    models_dir: opts.modelsDir,
    manifest_schema: manifest.schema,
    expected_count: 59,
    disk_glb_count: diskGlbs.length,
    audited_count: results.length,
    passed_count: passedGeometry,
    failed_count: failedGeometry,
    total_bytes: totalBytes,
    total_triangles: totalTriangles,
    total_triangle_budget: totalBudget,
    floating_or_sunk_feet_count: floatingFeetCount,
    mirror_drift_count: mirrorDriftCount,
    site_assets: siteAssets,
    renderer_wiring: {
      renderer_file: path.relative(REPO_ROOT, RENDERER_MBT),
      app_file: path.relative(REPO_ROOT, APP_V3_MBT),
      render_held_glb_viewmodel_active: heldViewmodelActive,
      render_held_glb_viewmodel_line: heldViewmodelFnLine,
      render_held_glb_viewmodel_call_lines: heldCallLines,
      required_active_models: REQUIRED_ACTIVE_RENDERER_MODELS,
      missing_active_models: missingActiveWired,
      wired_live_draw_count: wiredLiveCount,
      wired_live_draw_by_kind: wiredByKind,
      wired_live_draw_by_pass: wiredByPass,
      wired_live_draw_ids: results.filter((r) => r.renderer_status === "wired_live_draw").map((r) => r.member_id),
      loaded_unwired_count: loadedUnwiredCount,
      loaded_unwired_by_kind: unwiredByKind,
      loaded_unwired_ids: results.filter((r) => r.renderer_status === "loaded_unwired").map((r) => r.member_id),
      entity_species_dispatch_lines: entityDispatchMatches,
      note:
        "Honest B.5 accounting: all 59 GLBs are fetched & parsed into glb_registry at boot; wired_live_draw_ids cover world_pass_direct (Moonglows + active creatures) and held_viewmodel_pass (render_held_glb_viewmodel + gear_glb_key_for_id), while loaded_unwired_ids are validated on disk and awaiting draw wiring.",
    },
    warnings,
    failures,
    overall_status: failures.length === 0 ? "passed" : "failed",
    models: results,
  };

  if (opts.outPath) {
    fs.mkdirSync(path.dirname(opts.outPath), { recursive: true });
    fs.writeFileSync(opts.outPath, `${JSON.stringify(receipt, null, 2)}\n`, "utf8");
  }

  if (opts.jsonOnly) {
    console.log(JSON.stringify(receipt, null, 2));
  } else {
    console.log(
      `GLB_59_AUDIT status=${receipt.overall_status} geometry=${passedGeometry}/59 failed=${failedGeometry} bytes=${totalBytes} tris=${totalTriangles}/${totalBudget} floating_feet=${floatingFeetCount} mirror_drift=${mirrorDriftCount} models_sha=${modelsAggregateSha256.slice(0, 12)} site_assets=${siteAssets.file_count}/${siteAssets.ok ? "ok" : "fail"}(${(siteAssets.aggregate_sha256 || "").slice(0, 12)})`
    );
    console.log(
      `RENDERER_WIRING wired_live_draw=${wiredLiveCount}/59 (${JSON.stringify(wiredByKind)}; world=${wiredByPass.world_pass_direct.length}, held_viewmodel=${wiredByPass.held_viewmodel_pass.length}) loaded_unwired=${loadedUnwiredCount}/59 (${JSON.stringify(unwiredByKind)})`
    );
    if (warnings.length > 0) {
      console.log(`WARNINGS (${warnings.length}):`);
      for (const w of warnings) console.log(`  - ${w}`);
    }
    if (failures.length > 0) {
      console.error(`FAILURES (${failures.length}):`);
      for (const f of failures) console.error(`  - ${f}`);
    }
  }

  process.exit(failures.length === 0 ? 0 : 1);
}

main();
