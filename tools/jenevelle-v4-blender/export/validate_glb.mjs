#!/usr/bin/env node
/**
 * Pinned Khronos gltf-validator wrapper & GLB binary/profile inspector for Jenevelle v4.
 * Runs real Khronos gltf-validator (2.0.0-dev.3.10) + deterministic SHA-256 report hashing +
 * release-profile verification (normalized skin weights, clip map, declared extension policy).
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as validator from 'gltf-validator';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export function sha256Buffer(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex');
}

export function canonicalJson(obj) {
  if (obj === null || typeof obj !== 'object') {
    return JSON.stringify(obj);
  }
  if (Array.isArray(obj)) {
    return '[' + obj.map(canonicalJson).join(',') + ']';
  }
  const keys = Object.keys(obj).sort();
  return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonicalJson(obj[k])).join(',') + '}';
}

export function parseGlb(buf) {
  if (buf.length < 12) {
    throw new Error('GLB too short (<12 bytes)');
  }
  const magic = buf.readUInt32LE(0);
  const version = buf.readUInt32LE(4);
  const totalLength = buf.readUInt32LE(8);
  if (magic !== 0x46546c67) {
    throw new Error(`Invalid GLB magic: 0x${magic.toString(16)}`);
  }
  if (version !== 2) {
    throw new Error(`Unsupported GLB version: ${version}`);
  }
  if (totalLength !== buf.length) {
    throw new Error(`GLB length mismatch: header=${totalLength}, actual=${buf.length}`);
  }
  let offset = 12;
  let jsonChunk = null;
  let binChunk = null;
  while (offset < buf.length) {
    if (offset + 8 > buf.length) {
      throw new Error('Truncated GLB chunk header');
    }
    const chunkLen = buf.readUInt32LE(offset);
    const chunkType = buf.readUInt32LE(offset + 4);
    offset += 8;
    if (offset + chunkLen > buf.length) {
      throw new Error('Truncated GLB chunk body');
    }
    const chunkData = buf.subarray(offset, offset + chunkLen);
    offset += chunkLen;
    if (chunkType === 0x4e4f534a) {
      jsonChunk = JSON.parse(chunkData.toString('utf8'));
    } else if (chunkType === 0x004e4942) {
      binChunk = Buffer.from(chunkData);
    }
  }
  if (!jsonChunk) {
    throw new Error('Missing GLB JSON chunk');
  }
  return { json: jsonChunk, bin: binChunk || Buffer.alloc(0) };
}

export function packGlb(jsonObj, binBuf) {
  const jsonRaw = Buffer.from(JSON.stringify(jsonObj), 'utf8');
  const jsonPadLen = (4 - (jsonRaw.length % 4)) % 4;
  const jsonChunk = Buffer.concat([jsonRaw, Buffer.alloc(jsonPadLen, 0x20)]);

  const binPadLen = (4 - (binBuf.length % 4)) % 4;
  const binChunk = binBuf.length > 0 ? Buffer.concat([binBuf, Buffer.alloc(binPadLen, 0x00)]) : Buffer.alloc(0);

  const hasBin = binChunk.length > 0;
  const totalLen = 12 + 8 + jsonChunk.length + (hasBin ? 8 + binChunk.length : 0);
  const out = Buffer.alloc(totalLen);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(totalLen, 8);

  let pos = 12;
  out.writeUInt32LE(jsonChunk.length, pos);
  out.writeUInt32LE(0x4e4f534a, pos + 4);
  jsonChunk.copy(out, pos + 8);
  pos += 8 + jsonChunk.length;

  if (hasBin) {
    out.writeUInt32LE(binChunk.length, pos);
    out.writeUInt32LE(0x004e4942, pos + 4);
    binChunk.copy(out, pos + 8);
  }
  return out;
}

/**
 * Reads WEIGHTS_0 float/ubyte/ushort accessors directly from GLB binary chunk (when uncompressed)
 * and verifies every vertex skin weight sums to 1.0 within tolerance.
 */
export function checkSkinWeightsNormalized(gltfJson, binBuf, tol = 1e-3) {
  const violations = [];
  const meshes = gltfJson.meshes || [];
  const accessors = gltfJson.accessors || [];
  const bufferViews = gltfJson.bufferViews || [];

  for (let mi = 0; mi < meshes.length; mi++) {
    const prims = meshes[mi].primitives || [];
    for (let pi = 0; pi < prims.length; pi++) {
      const prim = prims[pi];
      if (!prim.attributes || prim.attributes.WEIGHTS_0 === undefined) continue;
      // Compressed Draco primitives store weights inside the Draco bitstream; skip raw bufferView check
      if (prim.extensions && prim.extensions.KHR_draco_mesh_compression) continue;
      const acc = accessors[prim.attributes.WEIGHTS_0];
      if (!acc || acc.bufferView === undefined) continue;
      const bv = bufferViews[acc.bufferView];
      if (!bv || (bv.extensions && bv.extensions.EXT_meshopt_compression)) continue;
      const compType = acc.componentType;
      const count = acc.count;
      const baseOff = (bv.byteOffset || 0) + (acc.byteOffset || 0);
      const elemSize = compType === 5126 ? 4 : compType === 5123 ? 2 : 1;
      const stride = bv.byteStride || 4 * elemSize;

      for (let v = 0; v < count; v++) {
        const off = baseOff + v * stride;
        let sum = 0;
        for (let c = 0; c < 4; c++) {
          const co = off + c * elemSize;
          let val = 0;
          if (compType === 5126) val = binBuf.readFloatLE(co);
          else if (compType === 5123) val = binBuf.readUInt16LE(co) / 65535.0;
          else if (compType === 5121) val = binBuf.readUInt8(co) / 255.0;
          if (val < -tol || Number.isNaN(val)) {
            violations.push({ mesh: mi, primitive: pi, vertex: v, reason: 'negative_or_nan_weight', val });
          }
          sum += val;
        }
        if (Math.abs(sum - 1.0) > tol) {
          violations.push({ mesh: mi, primitive: pi, vertex: v, reason: 'non_normalized_weight_sum', sum });
          if (violations.length >= 16) return violations;
        }
      }
    }
  }
  return violations;
}

export async function validateGlbBuffer(buf, options = {}) {
  const glbSha256 = sha256Buffer(buf);
  const report = await validator.validateBytes(new Uint8Array(buf), {
    uri: options.uri || 'artifact.glb',
    format: 'glb',
    writeTimestamp: false,
    maxIssues: 0,
  });

  const reportJsonStr = canonicalJson(report);
  const reportSha256 = sha256Buffer(Buffer.from(reportJsonStr, 'utf8'));

  const numErrors = report?.issues?.numErrors ?? 1;
  const numWarnings = report?.issues?.numWarnings ?? 0;

  let parsed = null;
  let parseError = null;
  let weightViolations = [];
  let extensionsUsed = [];
  let extensionsRequired = [];
  let animationNames = [];

  try {
    parsed = parseGlb(buf);
    extensionsUsed = parsed.json.extensionsUsed || [];
    extensionsRequired = parsed.json.extensionsRequired || [];
    animationNames = (parsed.json.animations || []).map((a, i) => a.name || `anim_${i}`);
    weightViolations = checkSkinWeightsNormalized(parsed.json, parsed.bin);
  } catch (err) {
    parseError = String(err.message || err);
  }

  // Profile policy check
  const allowedExtensions = new Set(options.allowedExtensions || []);
  const requiredClips = options.requiredClips || [];
  const policyErrors = [];

  for (const ext of extensionsRequired) {
    if (!allowedExtensions.has(ext)) {
      policyErrors.push(`UNSUPPORTED_REQUIRED_EXTENSION:${ext}`);
    }
  }
  for (const ext of extensionsUsed) {
    if (!allowedExtensions.has(ext)) {
      policyErrors.push(`UNDECLARED_USED_EXTENSION:${ext}`);
    }
  }
  for (const cid of requiredClips) {
    if (!animationNames.includes(cid)) {
      policyErrors.push(`MISSING_REQUIRED_CLIP:${cid}`);
    }
  }
  if (weightViolations.length > 0) {
    policyErrors.push(`UNNORMALIZED_SKIN_WEIGHTS:${weightViolations.length}`);
  }
  if (parseError) {
    policyErrors.push(`GLB_PARSE_ERROR:${parseError}`);
  }

  const passed = numErrors === 0 && policyErrors.length === 0;

  return {
    verdict: passed ? 'passed' : 'failed',
    validatorVersion: validator.version(),
    glbSha256,
    glbBytes: buf.length,
    validationReportSha256: reportSha256,
    numErrors,
    numWarnings,
    policyErrors,
    weightViolations,
    extensionsUsed,
    extensionsRequired,
    animationNames,
    report,
  };
}

// CLI entrypoint when invoked directly
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url))) {
  const args = process.argv.slice(2);
  let glbPath = null;
  let outPath = null;
  let allowedExtensions = [];
  let requiredClips = [];

  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--glb') glbPath = args[++i];
    else if (args[i] === '--out') outPath = args[++i];
    else if (args[i] === '--allow-ext') allowedExtensions.push(args[++i]);
    else if (args[i] === '--require-clip') requiredClips.push(args[++i]);
  }

  if (!glbPath) {
    console.error('Usage: node validate_glb.mjs --glb FILE [--out REPORT.json] [--allow-ext EXT] [--require-clip ID]');
    process.exit(64);
  }

  const buf = fs.readFileSync(glbPath);
  const res = await validateGlbBuffer(buf, {
    uri: path.basename(glbPath),
    allowedExtensions,
    requiredClips,
  });

  if (outPath) {
    fs.mkdirSync(path.dirname(path.resolve(outPath)), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(res, null, 2) + '\n', 'utf8');
  }

  console.log(
    JSON.stringify({
      verdict: res.verdict,
      validatorVersion: res.validatorVersion,
      glbSha256: res.glbSha256,
      validationReportSha256: res.validationReportSha256,
      numErrors: res.numErrors,
      numWarnings: res.numWarnings,
      policyErrors: res.policyErrors,
      extensionsUsed: res.extensionsUsed,
      extensionsRequired: res.extensionsRequired,
      animationNames: res.animationNames,
    })
  );

  process.exit(res.verdict === 'passed' ? 0 : 1);
}
