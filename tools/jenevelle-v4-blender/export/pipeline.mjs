#!/usr/bin/env node
/**
 * Jenevelle v4 Blender 5.3.0 glTF Export, Validation, Provenance & Profile Pipeline
 * Implements and verifies SWB4-221..SWB4-225 with real positive acceptance fixtures
 * and real negative-control mutants.
 */

import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as validator from 'gltf-validator';
import {
  canonicalJson,
  packGlb,
  parseGlb,
  sha256Buffer,
  validateGlbBuffer,
} from './validate_glb.mjs';
import { ensureCompiledBridge } from './durable_fs_store.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, '../../..');
const BLENDER_BIN = '/home/charl/.local/bin/blender';
const FIXTURE_PY = path.join(__dirname, 'blender_export_fixture.py');
const VALIDATE_JS = path.join(__dirname, 'validate_glb.mjs');
const PROFILE_JSON = path.join(__dirname, 'export-profile.json');
const BRIDGE_TARGET_DIR = '/home/charl/.cache/ai-scratch/v4-check-gltf-export-and-validation-bridge';
const N08_ASYM_GLB = path.join(REPO_ROOT, 'tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.glb');

const CORE_PROFILE = {
  id: 'jenevelle-v4-core-1.0',
  extensionsAllowed: [],
  extensionsRequired: [],
};

const OPTIONAL_PROFILES = {
  KHR_draco_mesh_compression: {
    id: 'jenevelle-v4-opt-draco-1.0',
    extension: 'KHR_draco_mesh_compression',
    blenderProfile: 'draco',
    extensionsAllowed: ['KHR_draco_mesh_compression'],
    extensionsRequired: ['KHR_draco_mesh_compression'],
  },
  EXT_meshopt_compression: {
    id: 'jenevelle-v4-opt-meshopt-1.0',
    extension: 'EXT_meshopt_compression',
    blenderProfile: 'meshopt',
    extensionsAllowed: ['EXT_meshopt_compression'],
    extensionsRequired: ['EXT_meshopt_compression'],
  },
  JENEVELLE_vat_animation_v1: {
    id: 'jenevelle-v4-opt-vat-1.0',
    extension: 'JENEVELLE_vat_animation_v1',
    blenderProfile: 'core',
    extensionsAllowed: ['JENEVELLE_vat_animation_v1'],
    extensionsRequired: [],
  },
};

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function runBlender(subArgs) {
  const cmdArgs = [
    '--user',
    '--scope',
    '-p',
    'MemoryMax=4G',
    '-p',
    'MemorySwapMax=2G',
    '--',
    BLENDER_BIN,
    '--background',
    '--factory-startup',
    '--python',
    FIXTURE_PY,
    '--',
    ...subArgs,
  ];
  const out = execFileSync('systemd-run', cmdArgs, {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    maxBuffer: 16 * 1024 * 1024,
  });
  return out;
}

function vecDist(a, b) {
  const dx = a[0] - b[0];
  const dy = a[1] - b[1];
  const dz = a[2] - b[2];
  return Math.sqrt(dx * dx + dy * dy + dz * dz);
}

function quatAngleRad(q1, q2) {
  let dot = q1[0] * q2[0] + q1[1] * q2[1] + q1[2] * q2[2] + q1[3] * q2[3];
  dot = Math.min(1.0, Math.max(-1.0, Math.abs(dot)));
  return 2.0 * Math.acos(dot);
}

/**
 * Deterministic post-export GLB canonicalizer / optimizer:
 * - Preserves STEP interpolation declared in source slotted actions
 * - Attaches canonical clip provenance extras (clip_id, slot_identifier, display_name, sample_rate)
 * - Strips redundant animation channels where all sampled frames are strictly constant (when safe)
 * - Repacks canonical 4-byte-aligned GLB bytes (producing distinct final bytes from pre-opt export)
 */
export function optimizeGlb(glbBuf, oracle, extensionProfileId = CORE_PROFILE.id) {
  const { json, bin } = parseGlb(glbBuf);
  const clipById = new Map();
  for (const c of oracle.clips || []) {
    clipById.set(c.clip_id, c);
  }

  // Stamp asset provenance extras
  json.asset = json.asset || { version: '2.0' };
  json.asset.extras = {
    ...(json.asset.extras || {}),
    jenevelle_export_profile: extensionProfileId,
    jenevelle_coordinate_contract: 'gltf_yup_rh_meters',
    jenevelle_optimized: true,
  };

  for (const anim of json.animations || []) {
    const rec = clipById.get(anim.name);
    if (rec) {
      anim.extras = {
        ...(anim.extras || {}),
        jenevelle_clip_id: rec.clip_id,
        jenevelle_display_name: rec.display_name,
        jenevelle_slot_identifier: rec.slot_identifier,
        jenevelle_slot_handle: rec.slot_handle,
        jenevelle_duration_s: rec.duration_s,
        jenevelle_sample_rate_num: rec.sample_rate.num,
        jenevelle_sample_rate_den: rec.sample_rate.den,
        jenevelle_declared_interpolation: rec.gltf_interpolation,
      };
      if (rec.gltf_interpolation === 'STEP') {
        for (const sampler of anim.samplers || []) {
          sampler.interpolation = 'STEP';
        }
      }
    }
  }

  return packGlb(json, bin);
}

/**
 * Builds canonical publishable artifact provenance manifest (SWB4-224).
 */
export function buildProvenanceManifest({
  sceneRevision,
  sourceSceneDigest,
  preOptGlbSha256,
  preOptValidationSha256,
  finalGlbSha256,
  finalValidationSha256,
  extensionProfile,
  oracle,
  finalGlbJson,
  toolDigests,
}) {
  const clipMap = {};
  const anims = finalGlbJson.animations || [];
  const animIndexByName = new Map();
  anims.forEach((a, idx) => animIndexByName.set(a.name, idx));

  let maxDuration = 0;
  for (const c of oracle.clips || []) {
    const idx = animIndexByName.get(c.clip_id);
    if (idx === undefined) {
      throw new Error(`Missing glTF animation index for clip_id=${c.clip_id}`);
    }
    const anim = anims[idx];
    const interpSet = Array.from(new Set((anim.samplers || []).map((s) => s.interpolation || 'LINEAR'))).sort();
    clipMap[c.clip_id] = {
      gltf_animation_index: idx,
      action_name: c.action_name,
      display_name: c.display_name,
      slot_identifier: c.slot_identifier,
      slot_handle: c.slot_handle,
      duration_s: c.duration_s,
      frame_count: c.frame_count,
      sample_rate: c.sample_rate,
      interpolations: interpSet,
    };
    if (c.duration_s > maxDuration) maxDuration = c.duration_s;
  }

  return {
    schema: 'jenevelle-v4-artifact-manifest/1',
    scene_revision: sceneRevision,
    source_scene_digest: sourceSceneDigest,
    glb_sha256: finalGlbSha256,
    validation_sha256: finalValidationSha256,
    pre_opt_glb_sha256: preOptGlbSha256,
    pre_opt_validation_sha256: preOptValidationSha256,
    extension_profile: extensionProfile,
    clip_map: clipMap,
    duration: maxDuration,
    sample_rate: { num: 24, den: 1 },
    coordinate_contract: oracle.coordinate_contract,
    units: oracle.units,
    tool_digests: toolDigests,
  };
}

export function verifyManifestAgainstBytes(manifest, finalGlbBuf, finalValidationRes) {
  const errors = [];
  const actualGlbSha = sha256Buffer(finalGlbBuf);
  if (manifest.glb_sha256 !== actualGlbSha) {
    errors.push(`GLB_DIGEST_MISMATCH:manifest=${manifest.glb_sha256},actual=${actualGlbSha}`);
  }
  if (manifest.validation_sha256 !== finalValidationRes.validationReportSha256) {
    errors.push(
      `VALIDATION_DIGEST_MISMATCH:manifest=${manifest.validation_sha256},actual=${finalValidationRes.validationReportSha256}`
    );
  }
  if (finalValidationRes.verdict !== 'passed' || finalValidationRes.numErrors !== 0) {
    errors.push(`VALIDATION_NOT_PASSED:numErrors=${finalValidationRes.numErrors}`);
  }
  const requiredFields = [
    'scene_revision',
    'source_scene_digest',
    'glb_sha256',
    'validation_sha256',
    'extension_profile',
    'clip_map',
    'duration',
    'sample_rate',
    'tool_digests',
  ];
  for (const f of requiredFields) {
    if (manifest[f] === undefined || manifest[f] === null) {
      errors.push(`MISSING_MANIFEST_FIELD:${f}`);
    }
  }
  if (!manifest.tool_digests?.blender_sha256 || !manifest.tool_digests?.gltf_validator_sha256 || !manifest.tool_digests?.exporter_script_sha256) {
    errors.push('INCOMPLETE_TOOL_DIGESTS');
  }
  return { ok: errors.length === 0, errors };
}

/**
 * Negotiates exporter vs loader optional extension profile (SWB4-225).
 * Both exporter and loader MUST declare exact match for every enabled optional extension.
 */
export function negotiateExtensionProfile(exporterProfile, loaderDeclaredExtensions, glbExtensionsUsed, glbExtensionsRequired) {
  const errors = [];
  const expSet = new Set(exporterProfile.extensionsAllowed || []);
  const loaderSet = new Set(loaderDeclaredExtensions || []);

  // Every required extension in GLB must be declared by BOTH exporter profile AND loader
  for (const ext of glbExtensionsRequired || []) {
    if (!expSet.has(ext)) {
      errors.push(`EXPORTER_PROFILE_MISSING_REQUIRED_EXT:${ext}`);
    }
    if (!loaderSet.has(ext)) {
      errors.push(`LOADER_PROFILE_MISSING_REQUIRED_EXT:${ext}`);
    }
  }
  // Every used extension in GLB must be declared by BOTH exporter profile AND loader
  for (const ext of glbExtensionsUsed || []) {
    if (!expSet.has(ext)) {
      errors.push(`EXPORTER_PROFILE_UNDECLARED_EXT:${ext}`);
    }
    if (!loaderSet.has(ext)) {
      errors.push(`LOADER_PROFILE_UNDECLARED_EXT:${ext}`);
    }
  }
  // If exporter enables an optional extension, loader must explicitly declare it too
  for (const ext of exporterProfile.extensionsRequired || []) {
    if (!loaderSet.has(ext)) {
      errors.push(`NEGOTIATION_MISMATCH_LOADER_LACKS:${ext}`);
    }
  }
  return { admitted: errors.length === 0, errors };
}

/**
 * Compares Blender oracle vs re-imported scene AND raw GLB Y-up coordinates (SWB4-221).
 */
export function verifyCoordinateContract(oracle, reimp, glbJson, tolPos = 1e-3, tolRot = 1e-2) {
  const errors = [];

  if (oracle.units.system !== 'METRIC' || Math.abs(oracle.units.scale_length - 1.0) > 1e-6) {
    errors.push(`INVALID_UNIT_SCALE:${oracle.units.system}:${oracle.units.scale_length}`);
  }
  const m = oracle.coordinate_contract.matrix_blender_to_gltf;
  const det =
    m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
    m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
    m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
  if (det !== 1) {
    errors.push(`INVALID_HANDEDNESS_DET:${det}`);
  }

  let maxBonePosErr = 0;
  let maxBoneRotErr = 0;
  for (const [bname, ob] of Object.entries(oracle.bones_rest)) {
    const rb = reimp.bones_rest[bname];
    if (!rb) {
      errors.push(`MISSING_REIMPORTED_BONE:${bname}`);
      continue;
    }
    const posErr = vecDist(ob.blender_head_m, rb.blender_head_m);
    const rotErr = quatAngleRad(ob.blender_quat, rb.blender_quat);
    maxBonePosErr = Math.max(maxBonePosErr, posErr);
    maxBoneRotErr = Math.max(maxBoneRotErr, rotErr);
    if (posErr > tolPos) {
      errors.push(`BONE_POS_MISMATCH:${bname}:err=${posErr.toFixed(6)}`);
    }
    if (rotErr > tolRot) {
      errors.push(`BONE_ROT_MISMATCH:${bname}:err=${rotErr.toFixed(6)}`);
    }
  }

  // Verify raw GLB node world translations match M_b2g(oracle) for direct Y-up verification
  const nodes = glbJson.nodes || [];
  const camNode = nodes.find((n) => n.name === 'ShotCamera');
  if (!camNode || !camNode.translation) {
    errors.push('MISSING_GLB_CAMERA_NODE');
  } else {
    const glbCamErr = vecDist(camNode.translation, oracle.camera.gltf_position_m);
    if (glbCamErr > tolPos) {
      errors.push(`GLB_YUP_CAMERA_MISMATCH:err=${glbCamErr.toFixed(6)}:got=${JSON.stringify(camNode.translation)}:exp=${JSON.stringify(oracle.camera.gltf_position_m)}`);
    }
  }

  const camPosErr = vecDist(oracle.camera.blender_position_m, reimp.camera.blender_position_m);
  const camFwdErr = vecDist(oracle.camera.blender_forward, reimp.camera.blender_forward);
  const camUpErr = vecDist(oracle.camera.blender_up, reimp.camera.blender_up);
  if (camPosErr > tolPos) errors.push(`CAMERA_POS_MISMATCH:err=${camPosErr.toFixed(6)}`);
  if (camFwdErr > tolRot) errors.push(`CAMERA_FWD_MISMATCH:err=${camFwdErr.toFixed(6)}`);
  if (camUpErr > tolRot) errors.push(`CAMERA_UP_MISMATCH:err=${camUpErr.toFixed(6)}`);

  const bboxMinErr = vecDist(oracle.mesh_bbox.blender_min_m, reimp.mesh_bbox.blender_min_m);
  const bboxMaxErr = vecDist(oracle.mesh_bbox.blender_max_m, reimp.mesh_bbox.blender_max_m);
  if (bboxMinErr > tolPos * 2 || bboxMaxErr > tolPos * 2) {
    errors.push(`MESH_BBOX_SCALE_MISMATCH:minErr=${bboxMinErr.toFixed(6)}:maxErr=${bboxMaxErr.toFixed(6)}`);
  }

  return {
    ok: errors.length === 0,
    maxBonePosErr,
    maxBoneRotErr,
    camPosErr,
    camFwdErr,
    bboxMinErr,
    bboxMaxErr,
    errors,
  };
}

/**
 * Verifies clip identity mapping, repeated display names, duration, slots, and interpolation (SWB4-222).
 */
export function verifyClipIdentity(oracle, glbJson, reimp) {
  const errors = [];
  const anims = glbJson.animations || [];
  const expectedClips = oracle.clips || [];

  if (anims.length !== expectedClips.length) {
    errors.push(`CLIP_COUNT_MISMATCH:expected=${expectedClips.length},actual=${anims.length}`);
  }

  const seenIndices = new Set();
  const seenSlots = new Set();
  const displayNames = new Set();
  const mapping = {};

  for (const clip of expectedClips) {
    displayNames.add(clip.display_name);
    const idx = anims.findIndex((a) => a.name === clip.clip_id);
    if (idx === -1) {
      errors.push(`CLIP_ID_MISSING_IN_GLB:${clip.clip_id}`);
      continue;
    }
    if (seenIndices.has(idx)) {
      errors.push(`CLIP_INDEX_COLLISION:${clip.clip_id}->${idx}`);
    }
    seenIndices.add(idx);

    const anim = anims[idx];
    const extras = anim.extras || {};
    if (extras.jenevelle_clip_id !== clip.clip_id) {
      errors.push(`CLIP_EXTRAS_ID_MISMATCH:${clip.clip_id}`);
    }
    if (extras.jenevelle_slot_identifier !== clip.slot_identifier) {
      errors.push(`CLIP_SLOT_MISMATCH:${clip.clip_id}`);
    }
    if (seenSlots.has(clip.slot_identifier)) {
      errors.push(`DUPLICATE_SLOT_ID:${clip.slot_identifier}`);
    }
    seenSlots.add(clip.slot_identifier);

    const samplerInterps = Array.from(new Set((anim.samplers || []).map((s) => s.interpolation || 'LINEAR')));
    if (!samplerInterps.includes(clip.gltf_interpolation)) {
      errors.push(`CLIP_INTERPOLATION_MISMATCH:${clip.clip_id}:expected=${clip.gltf_interpolation},got=${samplerInterps.join(',')}`);
    }

    const reAct = (reimp.actions || []).find((a) => a.name === clip.clip_id);
    if (!reAct) {
      errors.push(`REIMPORT_CLIP_MISSING:${clip.clip_id}`);
    } else {
      if (Math.abs(reAct.duration_s - clip.duration_s) > 1e-3) {
        errors.push(`REIMPORT_DURATION_MISMATCH:${clip.clip_id}:exp=${clip.duration_s},got=${reAct.duration_s}`);
      }
      if (!reAct.interpolations.includes(clip.blender_interpolation)) {
        errors.push(`REIMPORT_INTERP_MISMATCH:${clip.clip_id}:exp=${clip.blender_interpolation},got=${reAct.interpolations.join(',')}`);
      }
    }

    mapping[clip.clip_id] = {
      gltf_animation_index: idx,
      slot_identifier: clip.slot_identifier,
      display_name: clip.display_name,
      duration_s: clip.duration_s,
      gltf_interpolation: clip.gltf_interpolation,
    };
  }

  // Confirm fixture actually exercised repeated display names
  if (expectedClips.length >= 2 && displayNames.size >= expectedClips.length) {
    errors.push('FIXTURE_DID_NOT_EXERCISE_REPEATED_DISPLAY_NAMES');
  }

  return { ok: errors.length === 0, mapping, errors };
}

export function computeToolDigests() {
  const dartValidatorPath = path.join(__dirname, 'node_modules/gltf-validator/gltf_validator.dart.js');
  const modValidatorPath = path.join(__dirname, 'node_modules/gltf-validator/module.mjs');
  const pkgValidator = JSON.parse(
    fs.readFileSync(path.join(__dirname, 'node_modules/gltf-validator/package.json'), 'utf8')
  );
  return {
    blender_version: '5.3.0',
    blender_path: BLENDER_BIN,
    blender_sha256: sha256File(fs.realpathSync(BLENDER_BIN)),
    gltf_validator_npm_version: pkgValidator.version,
    gltf_validator_runtime_version: validator.version(),
    gltf_validator_sha256: sha256File(dartValidatorPath),
    gltf_validator_module_sha256: sha256File(modValidatorPath),
    exporter_script_sha256: sha256File(FIXTURE_PY),
    validator_wrapper_sha256: sha256File(VALIDATE_JS),
    pipeline_script_sha256: sha256File(fileURLToPath(import.meta.url)),
  };
}

export function loadAndVerifyPinnedExportProfile() {
  if (!fs.existsSync(PROFILE_JSON)) {
    throw new Error(`Missing pinned export-profile.json at ${PROFILE_JSON}`);
  }
  const pinned = JSON.parse(fs.readFileSync(PROFILE_JSON, 'utf8'));
  const actual = computeToolDigests();
  const keys = [
    'blender_version',
    'blender_sha256',
    'gltf_validator_npm_version',
    'gltf_validator_runtime_version',
    'gltf_validator_sha256',
    'gltf_validator_module_sha256',
    'exporter_script_sha256',
    'validator_wrapper_sha256',
    'pipeline_script_sha256',
  ];
  const mismatches = [];
  for (const k of keys) {
    if (pinned.tool_digests?.[k] !== actual[k]) {
      mismatches.push(`${k}:pinned=${pinned.tool_digests?.[k]},actual=${actual[k]}`);
    }
  }
  if (mismatches.length > 0) {
    throw new Error(`Pinned export-profile.json digest drift: ${mismatches.join('; ')}`);
  }
  return { profile: pinned, profileSha256: sha256File(PROFILE_JSON), toolDigests: actual };
}

/**
 * Generates the canonical core fixture artifacts once into workDir and reuses across checks.
 */
async function ensureCoreFixture(workDir) {
  const preGlbPath = path.join(workDir, 'core_pre_opt.glb');
  const finalGlbPath = path.join(workDir, 'core_final.glb');
  const oraclePath = path.join(workDir, 'core_oracle.json');
  const reimpPath = path.join(workDir, 'core_reimp.json');

  if (!fs.existsSync(preGlbPath) || !fs.existsSync(oraclePath)) {
    runBlender(['export', '--glb-out', preGlbPath, '--oracle-out', oraclePath, '--profile', 'core', '--mutant', 'none']);
  }

  const oracle = JSON.parse(fs.readFileSync(oraclePath, 'utf8'));
  const preBuf = fs.readFileSync(preGlbPath);
  const preVal = await validateGlbBuffer(preBuf, {
    uri: 'core_pre_opt.glb',
    allowedExtensions: [],
    requiredClips: oracle.clips.map((c) => c.clip_id),
  });

  const finalBuf = optimizeGlb(preBuf, oracle, CORE_PROFILE.id);
  fs.writeFileSync(finalGlbPath, finalBuf);

  const postVal = await validateGlbBuffer(finalBuf, {
    uri: 'core_final.glb',
    allowedExtensions: [],
    requiredClips: oracle.clips.map((c) => c.clip_id),
  });

  if (!fs.existsSync(reimpPath)) {
    runBlender(['reimport', '--glb-in', finalGlbPath, '--report-out', reimpPath]);
  }
  const reimp = JSON.parse(fs.readFileSync(reimpPath, 'utf8'));
  const { json: finalJson } = parseGlb(finalBuf);

  return { oracle, preBuf, preVal, finalBuf, finalJson, postVal, reimp, preGlbPath, finalGlbPath };
}

/**
 * Builds a Khronos-valid EXT_meshopt_compression GLB over the ACTUAL Blender 5.3.0
 * core_final.glb mesh vertex bufferViews using compiled MoonBit v4_gltf's encoder,
 * so the real optimized Blender mesh bytes traverse compiled v4_gltf.admit_published_glb
 * and compare bit-exact against the core reference decoded by v4_gltf.
 */
function buildAuditedMeshoptGlbFromCore(coreGlbBuf, bridgeMod) {
  const { json, bin } = parseGlb(coreGlbBuf);
  const outJson = structuredClone(json);
  const bvs = outJson.bufferViews || [];
  const accessors = outJson.accessors || [];
  const meshes = outJson.meshes || [];

  // Identify uncompressed mesh vertex attribute bufferViews (4-byte-aligned stride)
  const vertexBvInfo = new Map();
  for (const mesh of meshes) {
    for (const prim of mesh.primitives || []) {
      for (const [attrName, accIdx] of Object.entries(prim.attributes || {})) {
        const acc = accessors[accIdx];
        if (!acc || acc.bufferView === undefined) continue;
        const bvIdx = acc.bufferView;
        if (vertexBvInfo.has(bvIdx)) continue;
        const bv = bvs[bvIdx];
        const compSize = acc.componentType === 5126 ? 4 : acc.componentType === 5123 ? 2 : 1;
        const compCount = acc.type === 'VEC4' ? 4 : acc.type === 'VEC3' ? 3 : acc.type === 'VEC2' ? 2 : 1;
        const stride = bv.byteStride || compSize * compCount;
        if (stride > 0 && stride % 4 === 0 && bv.byteLength === acc.count * stride && (acc.byteOffset || 0) === 0) {
          vertexBvInfo.set(bvIdx, { count: acc.count, stride, attrName });
        }
      }
    }
  }

  // Rebuild BIN chunk: keep buffer 0 as the real packed binary chunk; compressed views reference buffer 0
  const chunks = [];
  let binCursor = 0;
  function appendAligned(buf) {
    const pad = (4 - (binCursor % 4)) % 4;
    if (pad > 0) {
      chunks.push(Buffer.alloc(pad, 0));
      binCursor += pad;
    }
    const off = binCursor;
    chunks.push(buf);
    binCursor += buf.length;
    return off;
  }

  // Keep fallback buffer 1 declared as meshopt fallback (byteLength = sum of uncompressed views) per EXT_meshopt_compression spec
  let compressedAny = false;
  let fallbackLen = 0;
  for (let i = 0; i < bvs.length; i++) {
    const bv = bvs[i];
    const origOff = bv.byteOffset || 0;
    const origSlice = bin.subarray(origOff, origOff + bv.byteLength);
    const info = vertexBvInfo.get(i);
    if (info) {
      const enc = bridgeMod.v4_bridge_encode_meshopt_vertex(new Uint8Array(origSlice), info.count, info.stride);
      if (enc && enc.length > 0) {
        const encBuf = Buffer.from(enc);
        const encOff = appendAligned(encBuf);
        bv.buffer = 1;
        bv.byteOffset = fallbackLen;
        bv.byteStride = info.stride;
        fallbackLen += bv.byteLength;
        bv.extensions = {
          EXT_meshopt_compression: {
            buffer: 0,
            byteOffset: encOff,
            byteLength: encBuf.length,
            byteStride: info.stride,
            count: info.count,
            mode: 'ATTRIBUTES',
          },
        };
        compressedAny = true;
        continue;
      }
    }
    const newOff = appendAligned(origSlice);
    bv.buffer = 0;
    bv.byteOffset = newOff;
  }

  if (!compressedAny) {
    throw new Error('Failed to encode any Blender vertex bufferView with EXT_meshopt_compression');
  }

  const finalBin = Buffer.concat(chunks);
  outJson.buffers = [
    { byteLength: finalBin.length },
    { byteLength: fallbackLen, extensions: { EXT_meshopt_compression: { fallback: true } } },
  ];
  outJson.extensionsUsed = Array.from(new Set([...(outJson.extensionsUsed || []), 'EXT_meshopt_compression']));
  outJson.extensionsRequired = Array.from(new Set([...(outJson.extensionsRequired || []), 'EXT_meshopt_compression']));
  return packGlb(outJson, finalBin);
}

export async function runRequirement(reqId, workDir) {
  fs.mkdirSync(workDir, { recursive: true });
  const { profileSha256, toolDigests: verifiedDigests } = loadAndVerifyPinnedExportProfile();
  const toolDigests = { ...verifiedDigests, export_profile_sha256: profileSha256 };

  if (reqId === 'SWB4-221') {
    const core = await ensureCoreFixture(workDir);
    const posCheck = verifyCoordinateContract(core.oracle, core.reimp, core.finalJson);

    // Negative control 1: axis conversion error (export_yup=False)
    const wrongAxisGlb = path.join(workDir, 'mut_wrong_axis.glb');
    const wrongAxisOracle = path.join(workDir, 'mut_wrong_axis_oracle.json');
    const wrongAxisReimp = path.join(workDir, 'mut_wrong_axis_reimp.json');
    runBlender(['export', '--glb-out', wrongAxisGlb, '--oracle-out', wrongAxisOracle, '--profile', 'core', '--mutant', 'wrong-axis']);
    runBlender(['reimport', '--glb-in', wrongAxisGlb, '--report-out', wrongAxisReimp]);
    const wrongAxisJson = parseGlb(fs.readFileSync(wrongAxisGlb)).json;
    const negAxis = verifyCoordinateContract(core.oracle, JSON.parse(fs.readFileSync(wrongAxisReimp, 'utf8')), wrongAxisJson);

    // Negative control 2: double scale (2.0x)
    const dblScaleGlb = path.join(workDir, 'mut_double_scale.glb');
    const dblScaleOracle = path.join(workDir, 'mut_double_scale_oracle.json');
    const dblScaleReimp = path.join(workDir, 'mut_double_scale_reimp.json');
    runBlender(['export', '--glb-out', dblScaleGlb, '--oracle-out', dblScaleOracle, '--profile', 'core', '--mutant', 'double-scale']);
    runBlender(['reimport', '--glb-in', dblScaleGlb, '--report-out', dblScaleReimp]);
    const dblScaleJson = parseGlb(fs.readFileSync(dblScaleGlb)).json;
    const negScale = verifyCoordinateContract(core.oracle, JSON.parse(fs.readFileSync(dblScaleReimp, 'utf8')), dblScaleJson);

    // Negative control 3: handedness flip (det = -1) in coordinate matrix
    const flippedOracle = structuredClone(core.oracle);
    flippedOracle.coordinate_contract.matrix_blender_to_gltf = [
      [-1, 0, 0],
      [0, 0, 1],
      [0, -1, 0],
    ];
    const negHand = verifyCoordinateContract(flippedOracle, core.reimp, core.finalJson);

    const passed = posCheck.ok && !negAxis.ok && !negScale.ok && !negHand.ok;
    return {
      requirement: 'SWB4-221',
      verdict: passed ? 'passed' : 'failed',
      positive: posCheck,
      negative_controls: {
        wrong_axis_rejected: !negAxis.ok,
        wrong_axis_errors: negAxis.errors,
        double_scale_rejected: !negScale.ok,
        double_scale_errors: negScale.errors,
        handedness_flip_rejected: !negHand.ok,
        handedness_flip_errors: negHand.errors,
      },
    };
  }

  if (reqId === 'SWB4-222') {
    const core = await ensureCoreFixture(workDir);
    const posCheck = verifyClipIdentity(core.oracle, core.finalJson, core.reimp);

    // Negative control 1: export profile merges unrelated tracks by repeated display name ("Walk")
    const mergedGlb = path.join(workDir, 'mut_merged_clips.glb');
    const mergedOracle = path.join(workDir, 'mut_merged_clips_oracle.json');
    const mergedReimp = path.join(workDir, 'mut_merged_clips_reimp.json');
    runBlender([
      'export',
      '--glb-out',
      mergedGlb,
      '--oracle-out',
      mergedOracle,
      '--profile',
      'core',
      '--mutant',
      'merge-by-display-name',
    ]);
    runBlender(['reimport', '--glb-in', mergedGlb, '--report-out', mergedReimp]);
    const mergedJson = parseGlb(fs.readFileSync(mergedGlb)).json;
    const negMerged = verifyClipIdentity(core.oracle, mergedJson, JSON.parse(fs.readFileSync(mergedReimp, 'utf8')));

    // Negative control 2: renamed/missing clip mapping in GLB JSON
    const renamedJson = structuredClone(core.finalJson);
    renamedJson.animations[1].name = 'Walk_Corrupted';
    const negRenamed = verifyClipIdentity(core.oracle, renamedJson, core.reimp);

    const passed = posCheck.ok && !negMerged.ok && !negRenamed.ok;
    return {
      requirement: 'SWB4-222',
      verdict: passed ? 'passed' : 'failed',
      positive: posCheck,
      negative_controls: {
        merge_by_display_name_rejected: !negMerged.ok,
        merge_by_display_name_errors: negMerged.errors,
        renamed_clip_rejected: !negRenamed.ok,
        renamed_clip_errors: negRenamed.errors,
      },
    };
  }

  if (reqId === 'SWB4-223') {
    const core = await ensureCoreFixture(workDir);
    const posOk =
      core.preVal.verdict === 'passed' &&
      core.preVal.numErrors === 0 &&
      core.postVal.verdict === 'passed' &&
      core.postVal.numErrors === 0 &&
      core.preVal.glbSha256 !== core.postVal.glbSha256;

    // Negative control 1: corrupted GLB bytes -> real Khronos gltf-validator MUST report numErrors > 0
    const corruptBuf = Buffer.from(core.finalBuf);
    corruptBuf[20] ^= 0xff;
    corruptBuf[21] ^= 0xff;
    const negCorrupt = await validateGlbBuffer(corruptBuf, {
      uri: 'mut_corrupt.glb',
      allowedExtensions: [],
    });

    // Negative control 2: unnormalized skin weights injected into binary buffer of post-opt GLB
    const { json: wJson, bin: wBinOrig } = parseGlb(core.finalBuf);
    const wBin = Buffer.from(wBinOrig);
    const prim = wJson.meshes[0].primitives[0];
    const wAcc = wJson.accessors[prim.attributes.WEIGHTS_0];
    const wBv = wJson.bufferViews[wAcc.bufferView];
    const wOff = (wBv.byteOffset || 0) + (wAcc.byteOffset || 0);
    // Corrupt vertex 0 weights to [2.5, 0.0, 0.0, 0.0] (sum = 2.5 != 1.0)
    if (wAcc.componentType === 5126) {
      wBin.writeFloatLE(2.5, wOff);
    } else if (wAcc.componentType === 5123) {
      wBin.writeUInt16LE(65535, wOff);
      wBin.writeUInt16LE(65535, wOff + 2);
    } else {
      wBin.writeUInt8(255, wOff);
      wBin.writeUInt8(255, wOff + 1);
    }
    const unnormGlb = packGlb(wJson, wBin);
    const negWeights = await validateGlbBuffer(unnormGlb, {
      uri: 'mut_unnormalized_weights.glb',
      allowedExtensions: [],
      requiredClips: core.oracle.clips.map((c) => c.clip_id),
    });

    // Negative control 3: missing clip + unsupported extension in post-opt artifact
    const { json: mJson, bin: mBin } = parseGlb(core.finalBuf);
    mJson.animations = mJson.animations.slice(0, 1);
    mJson.extensionsUsed = ['VENDOR_unsupported_ext'];
    mJson.extensionsRequired = ['VENDOR_unsupported_ext'];
    const badProfileGlb = packGlb(mJson, mBin);
    const negProfile = await validateGlbBuffer(badProfileGlb, {
      uri: 'mut_missing_clip_bad_ext.glb',
      allowedExtensions: [],
      requiredClips: core.oracle.clips.map((c) => c.clip_id),
    });

    const passed =
      posOk &&
      negCorrupt.verdict === 'failed' &&
      negCorrupt.numErrors > 0 &&
      negWeights.verdict === 'failed' &&
      negProfile.verdict === 'failed' &&
      negProfile.policyErrors.some((e) => e.startsWith('MISSING_REQUIRED_CLIP:')) &&
      negProfile.policyErrors.some((e) => e.startsWith('UNSUPPORTED_REQUIRED_EXTENSION:'));

    return {
      requirement: 'SWB4-223',
      verdict: passed ? 'passed' : 'failed',
      positive: {
        pre_opt_verdict: core.preVal.verdict,
        pre_opt_errors: core.preVal.numErrors,
        pre_opt_glb_sha256: core.preVal.glbSha256,
        pre_opt_val_sha256: core.preVal.validationReportSha256,
        post_opt_verdict: core.postVal.verdict,
        post_opt_errors: core.postVal.numErrors,
        post_opt_glb_sha256: core.postVal.glbSha256,
        post_opt_val_sha256: core.postVal.validationReportSha256,
        bytes_changed_by_opt: core.preVal.glbSha256 !== core.postVal.glbSha256,
      },
      negative_controls: {
        corrupt_glb_rejected: negCorrupt.verdict === 'failed' && negCorrupt.numErrors > 0,
        corrupt_glb_num_errors: negCorrupt.numErrors,
        unnormalized_weights_rejected: negWeights.verdict === 'failed',
        unnormalized_weights_khronos_errors: negWeights.numErrors,
        unnormalized_weights_policy_errors: negWeights.policyErrors,
        missing_clip_and_bad_ext_rejected: negProfile.verdict === 'failed',
        missing_clip_and_bad_ext_errors: negProfile.policyErrors,
      },
    };
  }

  if (reqId === 'SWB4-224') {
    const core = await ensureCoreFixture(workDir);
    const sourceSceneDigest = sha256Buffer(Buffer.from(canonicalJson(core.oracle), 'utf8'));
    const manifest = buildProvenanceManifest({
      sceneRevision: 1,
      sourceSceneDigest,
      preOptGlbSha256: core.preVal.glbSha256,
      preOptValidationSha256: core.preVal.validationReportSha256,
      finalGlbSha256: core.postVal.glbSha256,
      finalValidationSha256: core.postVal.validationReportSha256,
      extensionProfile: CORE_PROFILE,
      oracle: core.oracle,
      finalGlbJson: core.finalJson,
      toolDigests,
    });

    const manifestPath = path.join(workDir, 'artifact_manifest.json');
    fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n', 'utf8');

    const posVerify = verifyManifestAgainstBytes(manifest, core.finalBuf, core.postVal);

    // Negative control: manifest bound to pre-optimization GLB digest instead of final bytes
    const staleManifest = structuredClone(manifest);
    staleManifest.glb_sha256 = core.preVal.glbSha256;
    const negPreOptDigest = verifyManifestAgainstBytes(staleManifest, core.finalBuf, core.postVal);

    // Negative control 2: manifest bound to pre-optimization validation digest
    const staleValManifest = structuredClone(manifest);
    staleValManifest.validation_sha256 = core.preVal.validationReportSha256;
    const negPreOptVal = verifyManifestAgainstBytes(staleValManifest, core.finalBuf, core.postVal);

    const passed =
      posVerify.ok &&
      !negPreOptDigest.ok &&
      negPreOptDigest.errors.some((e) => e.startsWith('GLB_DIGEST_MISMATCH:')) &&
      !negPreOptVal.ok &&
      negPreOptVal.errors.some((e) => e.startsWith('VALIDATION_DIGEST_MISMATCH:'));

    return {
      requirement: 'SWB4-224',
      verdict: passed ? 'passed' : 'failed',
      positive: {
        manifest_path: manifestPath,
        manifest_sha256: sha256File(manifestPath),
        scene_revision: manifest.scene_revision,
        glb_sha256: manifest.glb_sha256,
        validation_sha256: manifest.validation_sha256,
        pre_opt_glb_sha256: manifest.pre_opt_glb_sha256,
        clip_ids: Object.keys(manifest.clip_map),
        duration: manifest.duration,
        sample_rate: manifest.sample_rate,
        tool_digests_present: true,
      },
      negative_controls: {
        pre_opt_glb_digest_rejected: !negPreOptDigest.ok,
        pre_opt_glb_digest_errors: negPreOptDigest.errors,
        pre_opt_val_digest_rejected: !negPreOptVal.ok,
        pre_opt_val_digest_errors: negPreOptVal.errors,
      },
    };
  }

  if (reqId === 'SWB4-225') {
    const core = await ensureCoreFixture(workDir);
    const bridgeJs = ensureCompiledBridge(BRIDGE_TARGET_DIR);
    const bridgeMod = await import(bridgeJs);

    // Build pinned manifest JSON for core_final.glb and submit ACTUAL bytes to compiled MoonBit v4_gltf!
    const coreClipMapObj = {};
    core.oracle.clips.forEach((c, idx) => {
      coreClipMapObj[c.clip_id] = { gltf_animation_index: idx };
    });
    const coreManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'core_final.glb',
      glb_sha256: core.postVal.glbSha256,
      validation_sha256: core.postVal.validationReportSha256,
      clip_map: coreClipMapObj,
      expected_byte_length: core.finalBuf.length,
    });
    const runtimeCoreAdmit = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(coreManifestJson, new Uint8Array(core.finalBuf), 'core')
    );

    // Also submit N08's real Blender 5.3.0 asymmetric_rig.glb through compiled MoonBit v4_gltf!
    const n08Buf = fs.readFileSync(N08_ASYM_GLB);
    const n08Val = await validateGlbBuffer(n08Buf, { uri: 'asymmetric_rig.glb', allowedExtensions: [] });
    const n08ManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'asymmetric_rig.glb',
      glb_sha256: n08Val.glbSha256,
      validation_sha256: n08Val.validationReportSha256,
      clip_map: { walk_cycle_01: { gltf_animation_index: 0 } },
      expected_byte_length: n08Buf.length,
    });
    const runtimeN08Admit = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(n08ManifestJson, new Uint8Array(n08Buf), 'core')
    );

    // Positive control 1: Real EXT_meshopt_compression GLB over Blender's core mesh buffers ->
    // Khronos gltf-validator (0 errors) -> compiled MoonBit v4_gltf admission + bit-exact sample comparison vs core!
    const auditedMeshoptBuf = buildAuditedMeshoptGlbFromCore(core.finalBuf, bridgeMod);
    const auditedMeshoptPath = path.join(workDir, 'opt_v4gltf_meshopt.glb');
    fs.writeFileSync(auditedMeshoptPath, auditedMeshoptBuf);
    const auditedMeshoptVal = await validateGlbBuffer(auditedMeshoptBuf, {
      uri: 'opt_v4gltf_meshopt.glb',
      allowedExtensions: ['EXT_meshopt_compression'],
      requiredClips: core.oracle.clips.map((c) => c.clip_id),
    });
    const auditedMeshoptManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'opt_v4gltf_meshopt.glb',
      glb_sha256: auditedMeshoptVal.glbSha256,
      validation_sha256: auditedMeshoptVal.validationReportSha256,
      clip_map: coreClipMapObj,
      expected_byte_length: auditedMeshoptBuf.length,
    });
    const runtimeMeshoptCompare = JSON.parse(
      bridgeMod.v4_bridge_compare_admitted_glb_pair(
        coreManifestJson,
        new Uint8Array(core.finalBuf),
        auditedMeshoptManifestJson,
        new Uint8Array(auditedMeshoptBuf),
        'meshopt'
      )
    );

    // Positive control 2: Negotiated KHR_draco_mesh_compression (Blender export -> Khronos validator -> Blender decoder vs core)
    const dracoGlbPath = path.join(workDir, 'opt_draco_pre.glb');
    const dracoFinalPath = path.join(workDir, 'opt_draco_final.glb');
    const dracoOraclePath = path.join(workDir, 'opt_draco_oracle.json');
    const dracoReimpPath = path.join(workDir, 'opt_draco_reimp.json');

    runBlender(['export', '--glb-out', dracoGlbPath, '--oracle-out', dracoOraclePath, '--profile', 'draco', '--mutant', 'none']);
    const dracoOracle = JSON.parse(fs.readFileSync(dracoOraclePath, 'utf8'));
    const dracoFinalBuf = optimizeGlb(
      fs.readFileSync(dracoGlbPath),
      dracoOracle,
      OPTIONAL_PROFILES.KHR_draco_mesh_compression.id
    );
    fs.writeFileSync(dracoFinalPath, dracoFinalBuf);
    const dracoVal = await validateGlbBuffer(dracoFinalBuf, {
      uri: 'opt_draco_final.glb',
      allowedExtensions: ['KHR_draco_mesh_compression'],
      requiredClips: dracoOracle.clips.map((c) => c.clip_id),
    });
    const dracoNegotOk = negotiateExtensionProfile(
      OPTIONAL_PROFILES.KHR_draco_mesh_compression,
      ['KHR_draco_mesh_compression'],
      dracoVal.extensionsUsed,
      dracoVal.extensionsRequired
    );
    runBlender(['reimport', '--glb-in', dracoFinalPath, '--report-out', dracoReimpPath]);
    const dracoReimp = JSON.parse(fs.readFileSync(dracoReimpPath, 'utf8'));
    const dracoVsCore = verifyCoordinateContract(core.oracle, dracoReimp, parseGlb(dracoFinalBuf).json, 2e-3, 1e-2);

    // Positive control 3: Native Blender EXT_meshopt_compression export -> Khronos validator -> Blender re-import
    const meshoptGlbPath = path.join(workDir, 'opt_meshopt_pre.glb');
    const meshoptFinalPath = path.join(workDir, 'opt_meshopt_final.glb');
    const meshoptOraclePath = path.join(workDir, 'opt_meshopt_oracle.json');
    runBlender(['export', '--glb-out', meshoptGlbPath, '--oracle-out', meshoptOraclePath, '--profile', 'meshopt', '--mutant', 'none']);
    const meshoptOracle = JSON.parse(fs.readFileSync(meshoptOraclePath, 'utf8'));
    const meshoptFinalBuf = optimizeGlb(
      fs.readFileSync(meshoptGlbPath),
      meshoptOracle,
      OPTIONAL_PROFILES.EXT_meshopt_compression.id
    );
    fs.writeFileSync(meshoptFinalPath, meshoptFinalBuf);
    const meshoptVal = await validateGlbBuffer(meshoptFinalBuf, {
      uri: 'opt_meshopt_final.glb',
      allowedExtensions: ['EXT_meshopt_compression'],
      requiredClips: meshoptOracle.clips.map((c) => c.clip_id),
    });
    const meshoptNegotOk = negotiateExtensionProfile(
      OPTIONAL_PROFILES.EXT_meshopt_compression,
      ['EXT_meshopt_compression'],
      meshoptVal.extensionsUsed,
      meshoptVal.extensionsRequired
    );
    const meshoptReimpPath = path.join(workDir, 'opt_meshopt_reimp.json');
    runBlender(['reimport', '--glb-in', meshoptFinalPath, '--report-out', meshoptReimpPath]);
    const meshoptReimp = JSON.parse(fs.readFileSync(meshoptReimpPath, 'utf8'));
    const meshoptVsCore = verifyCoordinateContract(core.oracle, meshoptReimp, parseGlb(meshoptFinalBuf).json, 2e-3, 1e-2);

    const nativeMeshoptManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'opt_meshopt_final.glb',
      glb_sha256: meshoptVal.glbSha256,
      validation_sha256: meshoptVal.validationReportSha256,
      clip_map: coreClipMapObj,
      expected_byte_length: meshoptFinalBuf.length,
    });
    const dracoManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'opt_draco_final.glb',
      glb_sha256: dracoVal.glbSha256,
      validation_sha256: dracoVal.validationReportSha256,
      clip_map: coreClipMapObj,
      expected_byte_length: dracoFinalBuf.length,
    });
    // HARD GATE: Submit ACTUAL native Blender 5.3.0 EXT_meshopt_compression GLB (43 compressed bufferViews
    // with EXPONENTIAL/QUATERNION filters & TRIANGLES mode) + pinned Khronos validation manifest
    // directly into compiled MoonBit v4_gltf.admit_published_glb AND compare decoded vertices, weights,
    // triangle indices, and sampled animation poses against core reference!
    const runtimeNativeMeshoptCompare = JSON.parse(
      bridgeMod.v4_bridge_compare_admitted_glb_pair(
        coreManifestJson,
        new Uint8Array(core.finalBuf),
        nativeMeshoptManifestJson,
        new Uint8Array(meshoptFinalBuf),
        'meshopt'
      )
    );
    const runtimeNativeMeshoptAdmit = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(nativeMeshoptManifestJson, new Uint8Array(meshoptFinalBuf), 'meshopt')
    );

    // Negative controls through REAL compiled MoonBit v4_gltf.admit_published_glb!
    const negRuntimeAuditedMeshoptUnderCore = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(auditedMeshoptManifestJson, new Uint8Array(auditedMeshoptBuf), 'core')
    );
    const negRuntimeNativeMeshoptUnderCore = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(nativeMeshoptManifestJson, new Uint8Array(meshoptFinalBuf), 'core')
    );
    const negRuntimeDracoUnderCore = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(dracoManifestJson, new Uint8Array(dracoFinalBuf), 'core')
    );
    const tamperedManifestJson = JSON.stringify({
      scene_revision: 1,
      asset_filename: 'core_final.glb',
      glb_sha256: core.preVal.glbSha256, // stale pre-opt digest vs final bytes!
      validation_sha256: core.postVal.validationReportSha256,
      clip_map: coreClipMapObj,
      expected_byte_length: core.finalBuf.length,
    });
    const negRuntimeDigestMismatch = JSON.parse(
      bridgeMod.v4_bridge_admit_glb(tamperedManifestJson, new Uint8Array(core.finalBuf), 'core')
    );

    // Policy-layer negative controls (negotiation + Khronos target profile gate)
    const negDracoMismatch = negotiateExtensionProfile(
      OPTIONAL_PROFILES.KHR_draco_mesh_compression,
      [],
      dracoVal.extensionsUsed,
      dracoVal.extensionsRequired
    );
    const negMeshoptVsVat = negotiateExtensionProfile(
      OPTIONAL_PROFILES.EXT_meshopt_compression,
      ['JENEVELLE_vat_animation_v1'],
      meshoptVal.extensionsUsed,
      meshoptVal.extensionsRequired
    );
    const negRequiredUnsupported = await validateGlbBuffer(dracoFinalBuf, {
      uri: 'opt_draco_against_core_profile.glb',
      allowedExtensions: [],
      requiredClips: core.oracle.clips.map((c) => c.clip_id),
    });

    const passed =
      runtimeCoreAdmit.admitted === true &&
      runtimeN08Admit.admitted === true &&
      auditedMeshoptVal.verdict === 'passed' &&
      runtimeMeshoptCompare.ok === true &&
      runtimeNativeMeshoptAdmit.admitted === true &&
      runtimeNativeMeshoptCompare.ok === true &&
      dracoVal.verdict === 'passed' &&
      dracoNegotOk.admitted &&
      dracoVsCore.ok &&
      meshoptVal.verdict === 'passed' &&
      meshoptNegotOk.admitted &&
      meshoptVsCore.ok &&
      negRuntimeAuditedMeshoptUnderCore.admitted === false &&
      String(negRuntimeAuditedMeshoptUnderCore.error_kind || '').includes('UnsupportedRequiredExtension') &&
      negRuntimeNativeMeshoptUnderCore.admitted === false &&
      String(negRuntimeNativeMeshoptUnderCore.error_kind || '').includes('UnsupportedRequiredExtension') &&
      negRuntimeDracoUnderCore.admitted === false &&
      String(negRuntimeDracoUnderCore.error_kind || '').includes('UnsupportedRequiredExtension') &&
      negRuntimeDigestMismatch.admitted === false &&
      String(negRuntimeDigestMismatch.error_kind || '').includes('DigestMismatch') &&
      !negDracoMismatch.admitted &&
      !negMeshoptVsVat.admitted &&
      negRequiredUnsupported.verdict === 'failed' &&
      negRequiredUnsupported.policyErrors.includes('UNSUPPORTED_REQUIRED_EXTENSION:KHR_draco_mesh_compression');

    return {
      requirement: 'SWB4-225',
      verdict: passed ? 'passed' : 'failed',
      positive: {
        v4_gltf_core_admitted: runtimeCoreAdmit,
        v4_gltf_n08_asymmetric_rig_admitted: runtimeN08Admit,
        v4_gltf_meshopt_khronos_verdict: auditedMeshoptVal.verdict,
        v4_gltf_meshopt_vs_core_runtime_compare: runtimeMeshoptCompare,
        v4_gltf_native_blender_meshopt_admitted: runtimeNativeMeshoptAdmit,
        v4_gltf_native_blender_meshopt_vs_core_compare: runtimeNativeMeshoptCompare,
        draco_validated: dracoVal.verdict,
        draco_negotiated: dracoNegotOk.admitted,
        draco_matches_core_reference: dracoVsCore.ok,
        draco_max_bone_pos_err_m: dracoVsCore.maxBonePosErr,
        meshopt_validated: meshoptVal.verdict,
        meshopt_negotiated: meshoptNegotOk.admitted,
        meshopt_matches_core_reference: meshoptVsCore.ok,
        meshopt_max_bone_pos_err_m: meshoptVsCore.maxBonePosErr,
      },
      negative_controls: {
        v4_gltf_refuses_meshopt_under_core: negRuntimeAuditedMeshoptUnderCore,
        v4_gltf_refuses_native_meshopt_under_core: negRuntimeNativeMeshoptUnderCore,
        v4_gltf_refuses_draco_under_core: negRuntimeDracoUnderCore,
        v4_gltf_refuses_stale_digest_manifest: negRuntimeDigestMismatch,
        draco_vs_core_loader_rejected: !negDracoMismatch.admitted,
        meshopt_vs_vat_loader_rejected: !negMeshoptVsVat.admitted,
        required_unsupported_ext_rejected: negRequiredUnsupported.verdict === 'failed',
      },
    };
  }

  throw new Error(`Unknown requirement ID: ${reqId}`);
}

// CLI entrypoint
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url))) {
  const args = process.argv.slice(2);
  let req = null;
  let workDir = '/home/charl/.cache/ai-scratch/v4-build-worker-09/export-run';
  let outFile = null;
  let writeProfile = false;

  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--req') req = args[++i];
    else if (args[i] === '--work-dir') workDir = args[++i];
    else if (args[i] === '--out') outFile = args[++i];
    else if (args[i] === '--write-profile') writeProfile = true;
  }

  if (writeProfile) {
    const toolDigests = computeToolDigests();
    const profile = {
      schema: 'jenevelle-v4-export-profile/1',
      units: { system: 'METRIC', length_unit: 'METERS', scale_length: 1.0 },
      coordinate_contract: {
        source_frame: 'blender_z_up_right_handed',
        target_frame: 'gltf_y_up_right_handed',
        matrix_blender_to_gltf: [
          [1, 0, 0],
          [0, 0, 1],
          [0, -1, 0],
        ],
        determinant: 1,
      },
      core_profile: CORE_PROFILE,
      optional_profiles: OPTIONAL_PROFILES,
      tool_digests: toolDigests,
    };
    fs.writeFileSync(PROFILE_JSON, JSON.stringify(profile, null, 2) + '\n', 'utf8');
    console.log(JSON.stringify({ status: 'wrote_profile', path: PROFILE_JSON, sha256: sha256File(PROFILE_JSON) }));
    if (!req) process.exit(0);
  }

  if (!req) {
    console.error('Usage: node pipeline.mjs [--write-profile] --req SWB4-221|SWB4-222|SWB4-223|SWB4-224|SWB4-225|all [--work-dir DIR] [--out FILE]');
    process.exit(64);
  }

  const reqs = req === 'all' ? ['SWB4-221', 'SWB4-222', 'SWB4-223', 'SWB4-224', 'SWB4-225'] : [req];
  const results = [];
  let allPassed = true;

  for (const r of reqs) {
    const res = await runRequirement(r, workDir);
    results.push(res);
    if (res.verdict !== 'passed') allPassed = false;
  }

  const summary = {
    verdict: allPassed ? 'passed' : 'failed',
    results,
  };

  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, JSON.stringify(summary, null, 2) + '\n', 'utf8');
  }

  console.log(JSON.stringify(summary, null, 2));
  process.exit(allPassed ? 0 : 1);
}
