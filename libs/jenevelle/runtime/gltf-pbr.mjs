// Zero-dependency glTF 2.0 (.glb / .gltf) single-decoder MoonBit handoff & WebGL2 uploader for JenevelleRuntime.
// Works identically under strict CSP (`img-src 'self'`) and offline `file://` (no fetch, no eval).
// Routes ALL binary GLB and text glTF admission and geometry/Meshopt/sparse/skin/morph/animation/image
// decoding exclusively through MoonBit `decodeGlbPayload` / `decodeGltfPayload` BEFORE any GPU allocation.

import {
  mat4FromTRS,
  mat4Identity,
  mat4Multiply,
  mat4RotateX,
  mat4RotateY,
  mat4RotateZ,
} from "./math.mjs";
import {
  admitGlbAsset,
  admitGltfAsset,
  decodeGlbPayload,
  decodeGltfPayload,
} from "./moonbit-bridge.mjs";

export { admitGlbAsset, admitGltfAsset };

const GL_UNSIGNED_INT = 5125;
const MAX_MORPH_TARGETS = 32;

export class GlbAdmissionError extends Error {
  constructor(
    message,
    { code = "GLB_ADMISSION_REFUSED", refusal = null, fileName = "model.glb" } = {},
  ) {
    super(message);
    this.name = "GlbAdmissionError";
    this.code = code;
    this.refusal = refusal;
    this.fileName = fileName;
    this.gpuCallsIssued = 0;
  }
}

function normalizeBytes(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  return null;
}

function throwAdmissionRefusal(res, fileName) {
  const refusal =
    res && res.refusal
      ? res.refusal
      : {
          requirementId: "SWB6-073",
          verdict: "failed",
          code: (res && res.code) || "GLB_ADMISSION_REFUSED",
          reason:
            (res && (res.error || res.reason || res.message)) ||
            "MoonBit unified glTF decoder refused payload",
          offendingSubject: fileName,
          recoveryAction: "Retain active scene without issuing GPU calls",
        };
  const code =
    refusal.requirementId ||
    refusal.code ||
    (res && res.code) ||
    "GLB_ADMISSION_REFUSED";
  const detail = refusal.reason || refusal.error || refusal.message || code;
  throw new GlbAdmissionError(`glTF admission refused (${fileName}): ${detail}`, {
    code,
    refusal,
    fileName,
  });
}

// Clean float32->float64 decimal representation noise on material scalar parameters
// without altering their exact IEEE-754 float32 uniform values.
function cleanMaterialScalar(v, fallback = 0.0) {
  if (typeof v !== "number" || !Number.isFinite(v)) return fallback;
  if (v === 0) return 0;
  return Number(v.toPrecision(7));
}

function cleanMaterialVec(arr, fallback) {
  if (!Array.isArray(arr) || arr.length < fallback.length) {
    return fallback.slice();
  }
  const out = new Array(fallback.length);
  for (let i = 0; i < fallback.length; i += 1) {
    out[i] = cleanMaterialScalar(arr[i], fallback[i]);
  }
  return out;
}

function computeNormals(positions, indices) {
  const vertCount = (positions.length / 3) | 0;
  const normals = new Float32Array(positions.length);
  const triCount = indices ? (indices.length / 3) | 0 : (vertCount / 3) | 0;

  for (let t = 0; t < triCount; t += 1) {
    const i0 = indices ? indices[t * 3] : t * 3;
    const i1 = indices ? indices[t * 3 + 1] : t * 3 + 1;
    const i2 = indices ? indices[t * 3 + 2] : t * 3 + 2;

    const p0x = positions[i0 * 3];
    const p0y = positions[i0 * 3 + 1];
    const p0z = positions[i0 * 3 + 2];
    const p1x = positions[i1 * 3];
    const p1y = positions[i1 * 3 + 1];
    const p1z = positions[i1 * 3 + 2];
    const p2x = positions[i2 * 3];
    const p2y = positions[i2 * 3 + 1];
    const p2z = positions[i2 * 3 + 2];

    const e1x = p1x - p0x;
    const e1y = p1y - p0y;
    const e1z = p1z - p0z;
    const e2x = p2x - p0x;
    const e2y = p2y - p0y;
    const e2z = p2z - p0z;

    const nx = e1y * e2z - e1z * e2y;
    const ny = e1z * e2x - e1x * e2z;
    const nz = e1x * e2y - e1y * e2x;

    normals[i0 * 3] += nx;
    normals[i0 * 3 + 1] += ny;
    normals[i0 * 3 + 2] += nz;
    normals[i1 * 3] += nx;
    normals[i1 * 3 + 1] += ny;
    normals[i1 * 3 + 2] += nz;
    normals[i2 * 3] += nx;
    normals[i2 * 3 + 1] += ny;
    normals[i2 * 3 + 2] += nz;
  }

  for (let i = 0; i < vertCount; i += 1) {
    const o = i * 3;
    const len = Math.hypot(normals[o], normals[o + 1], normals[o + 2]);
    if (len > 1e-8) {
      normals[o] /= len;
      normals[o + 1] /= len;
      normals[o + 2] /= len;
    } else {
      normals[o] = 0;
      normals[o + 1] = 1;
      normals[o + 2] = 0;
    }
  }
  return normals;
}

function isPlaceholderUpNormals(normals, positions) {
  const vertCount = (positions.length / 3) | 0;
  if (vertCount < 3 || normals.length !== vertCount * 3) return true;
  let minY = Infinity;
  let maxY = -Infinity;
  for (let i = 0; i < vertCount; i += 1) {
    const nx = normals[i * 3];
    const ny = normals[i * 3 + 1];
    const nz = normals[i * 3 + 2];
    if (Math.abs(nx) > 1e-6 || Math.abs(ny - 1.0) > 1e-6 || Math.abs(nz) > 1e-6) {
      return false;
    }
    const y = positions[i * 3 + 1];
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }
  // Only recompute when geometry actually spans vertical extent (non-horizontal faces).
  return maxY - minY > 1e-4;
}

// MikkTSpace-style smooth orthonormalized tangents with handedness sign in .w.
function computeTangents(positions, normals, uvs, indices) {
  const vertCount = (positions.length / 3) | 0;
  if (!uvs || uvs.length < vertCount * 2) return null;
  const tan1 = new Float32Array(vertCount * 3);
  const tan2 = new Float32Array(vertCount * 3);
  const triCount = indices ? (indices.length / 3) | 0 : (vertCount / 3) | 0;

  for (let t = 0; t < triCount; t += 1) {
    const i0 = indices ? indices[t * 3] : t * 3;
    const i1 = indices ? indices[t * 3 + 1] : t * 3 + 1;
    const i2 = indices ? indices[t * 3 + 2] : t * 3 + 2;

    const x1 = positions[i1 * 3] - positions[i0 * 3];
    const y1 = positions[i1 * 3 + 1] - positions[i0 * 3 + 1];
    const z1 = positions[i1 * 3 + 2] - positions[i0 * 3 + 2];
    const x2 = positions[i2 * 3] - positions[i0 * 3];
    const y2 = positions[i2 * 3 + 1] - positions[i0 * 3 + 1];
    const z2 = positions[i2 * 3 + 2] - positions[i0 * 3 + 2];

    const s1 = uvs[i1 * 2] - uvs[i0 * 2];
    const t1 = uvs[i1 * 2 + 1] - uvs[i0 * 2 + 1];
    const s2 = uvs[i2 * 2] - uvs[i0 * 2];
    const t2 = uvs[i2 * 2 + 1] - uvs[i0 * 2 + 1];

    const det = s1 * t2 - s2 * t1;
    if (Math.abs(det) < 1e-12) continue;
    const r = 1.0 / det;

    const sx = (t2 * x1 - t1 * x2) * r;
    const sy = (t2 * y1 - t1 * y2) * r;
    const sz = (t2 * z1 - t1 * z2) * r;

    const tx = (s1 * x2 - s2 * x1) * r;
    const ty = (s1 * y2 - s2 * y1) * r;
    const tz = (s1 * z2 - s2 * z1) * r;

    for (const idx of [i0, i1, i2]) {
      tan1[idx * 3] += sx;
      tan1[idx * 3 + 1] += sy;
      tan1[idx * 3 + 2] += sz;
      tan2[idx * 3] += tx;
      tan2[idx * 3 + 1] += ty;
      tan2[idx * 3 + 2] += tz;
    }
  }

  const out = new Float32Array(vertCount * 4);
  for (let i = 0; i < vertCount; i += 1) {
    const nx = normals[i * 3];
    const ny = normals[i * 3 + 1];
    const nz = normals[i * 3 + 2];
    const t1x = tan1[i * 3];
    const t1y = tan1[i * 3 + 1];
    const t1z = tan1[i * 3 + 2];

    // Gram-Schmidt orthogonalize
    const dot = nx * t1x + ny * t1y + nz * t1z;
    let ox = t1x - nx * dot;
    let oy = t1y - ny * dot;
    let oz = t1z - nz * dot;
    const len = Math.hypot(ox, oy, oz);
    if (len > 1e-8) {
      ox /= len;
      oy /= len;
      oz /= len;
    } else {
      // Fallback orthonormal basis perpendicular to normal
      const upX = Math.abs(ny) < 0.99 ? 0 : 1;
      const upY = Math.abs(ny) < 0.99 ? 1 : 0;
      const upZ = 0;
      ox = upY * nz - upZ * ny;
      oy = upZ * nx - upX * nz;
      oz = upX * ny - upY * nx;
      const fLen = Math.hypot(ox, oy, oz) || 1;
      ox /= fLen;
      oy /= fLen;
      oz /= fLen;
    }

    // Handedness
    const cx = ny * t1z - nz * t1y;
    const cy = nz * t1x - nx * t1z;
    const cz = nx * t1y - ny * t1x;
    const w = cx * tan2[i * 3] + cy * tan2[i * 3 + 1] + cz * tan2[i * 3 + 2] < 0.0 ? -1.0 : 1.0;

    out[i * 4] = ox;
    out[i * 4 + 1] = oy;
    out[i * 4 + 2] = oz;
    out[i * 4 + 3] = w;
  }
  return out;
}

function inferImageMime(bytes, fallback = "image/png") {
  if (bytes && bytes.length >= 4) {
    if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
      return "image/png";
    }
    if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
      return "image/jpeg";
    }
    if (
      bytes.length >= 12 &&
      bytes[0] === 0x52 &&
      bytes[1] === 0x49 &&
      bytes[2] === 0x46 &&
      bytes[3] === 0x46 &&
      bytes[8] === 0x57 &&
      bytes[9] === 0x45 &&
      bytes[10] === 0x42 &&
      bytes[11] === 0x50
    ) {
      return "image/webp";
    }
    if (
      bytes.length >= 12 &&
      bytes[4] === 0x66 &&
      bytes[5] === 0x74 &&
      bytes[6] === 0x79 &&
      bytes[7] === 0x70 &&
      bytes[8] === 0x61 &&
      bytes[9] === 0x76 &&
      bytes[10] === 0x69 &&
      (bytes[11] === 0x66 || bytes[11] === 0x73)
    ) {
      return "image/avif";
    }
    if (
      bytes.length >= 12 &&
      bytes[0] === 0xab &&
      bytes[1] === 0x4b &&
      bytes[2] === 0x54 &&
      bytes[3] === 0x58 &&
      bytes[4] === 0x20 &&
      bytes[5] === 0x32 &&
      bytes[6] === 0x30 &&
      bytes[7] === 0xbb
    ) {
      return "image/ktx2";
    }
  }
  return fallback;
}

function formatFromMime(mime) {
  switch (String(mime || "").toLowerCase()) {
    case "image/webp":
      return "webp";
    case "image/avif":
      return "avif";
    case "image/ktx2":
      return "basisu";
    case "image/jpeg":
    case "image/jpg":
      return "jpeg";
    case "image/png":
      return "png";
    default:
      return "unknown";
  }
}

/**
 * Resolve WebP / AVIF / BasisU extension source vs fallback raster source for either
 * a MoonBit `DecodedGltfTexture` or a raw glTF texture descriptor.
 */
export function selectTextureImageSource(container, tex, opts = {}) {
  if (!tex) {
    return {
      sourceIndex: -1,
      fallbackSourceIndex: -1,
      format: "unknown",
      mimeType: "",
      usedExtension: null,
    };
  }
  const supported = opts.supportedImageFormats || {};
  const allowAvif = supported.avif === true;
  const allowWebp = supported.webp !== false;
  const allowBasisu = supported.basisu === true;

  let avifSrc;
  let webpSrc;
  let basisuSrc;
  let fallbackSourceIndex;

  if (
    "baseSource" in tex ||
    "webpSource" in tex ||
    "avifSource" in tex ||
    "basisuSource" in tex
  ) {
    avifSrc = typeof tex.avifSource === "number" && tex.avifSource >= 0 ? tex.avifSource : undefined;
    webpSrc = typeof tex.webpSource === "number" && tex.webpSource >= 0 ? tex.webpSource : undefined;
    basisuSrc =
      typeof tex.basisuSource === "number" && tex.basisuSource >= 0 ? tex.basisuSource : undefined;
    fallbackSourceIndex =
      typeof tex.baseSource === "number" && tex.baseSource >= 0 ? tex.baseSource : -1;
  } else {
    const exts = tex.extensions || {};
    avifSrc =
      exts.EXT_texture_avif && exts.EXT_texture_avif.source !== undefined
        ? exts.EXT_texture_avif.source
        : undefined;
    webpSrc =
      exts.EXT_texture_webp && exts.EXT_texture_webp.source !== undefined
        ? exts.EXT_texture_webp.source
        : undefined;
    basisuSrc =
      exts.KHR_texture_basisu && exts.KHR_texture_basisu.source !== undefined
        ? exts.KHR_texture_basisu.source
        : undefined;
    fallbackSourceIndex = tex.source !== undefined ? tex.source : -1;
  }

  let sourceIndex = fallbackSourceIndex;
  let usedExtension = null;

  if (allowBasisu && basisuSrc !== undefined) {
    sourceIndex = basisuSrc;
    usedExtension = "KHR_texture_basisu";
  } else if (allowAvif && avifSrc !== undefined) {
    sourceIndex = avifSrc;
    usedExtension = "EXT_texture_avif";
  } else if (allowWebp && webpSrc !== undefined) {
    sourceIndex = webpSrc;
    usedExtension = "EXT_texture_webp";
  } else if (sourceIndex < 0) {
    if (webpSrc !== undefined) {
      sourceIndex = webpSrc;
      usedExtension = "EXT_texture_webp";
    } else if (avifSrc !== undefined) {
      sourceIndex = avifSrc;
      usedExtension = "EXT_texture_avif";
    } else if (basisuSrc !== undefined) {
      sourceIndex = basisuSrc;
      usedExtension = "KHR_texture_basisu";
    }
  }

  const images = container && Array.isArray(container.images) ? container.images : null;
  const img = sourceIndex >= 0 && images && images[sourceIndex] ? images[sourceIndex] : null;
  let mimeType = (img && img.mimeType) || "";
  if (!mimeType) {
    if (usedExtension === "EXT_texture_webp") mimeType = "image/webp";
    else if (usedExtension === "EXT_texture_avif") mimeType = "image/avif";
    else if (usedExtension === "KHR_texture_basisu") mimeType = "image/ktx2";
    else mimeType = "image/png";
  }

  return {
    sourceIndex,
    fallbackSourceIndex,
    format: formatFromMime(mimeType),
    mimeType,
    usedExtension,
  };
}

/**
 * Compute column-major 3x3 affine UV transform matrix for `KHR_texture_transform`:
 * M = T(offset) * R(rotation) * S(scale), matching the Khronos glTF 2.0 specification.
 */
export function computeUvTransformMatrix3(transform = null) {
  const offset = (transform && transform.offset) || [0, 0];
  const scale = (transform && transform.scale) || [1, 1];
  const rotation = (transform && transform.rotation) || 0;
  const c = Math.cos(rotation);
  const s = Math.sin(rotation);
  const sx = scale[0] ?? 1;
  const sy = scale[1] ?? 1;
  const ox = offset[0] || 0;
  const oy = offset[1] || 0;
  return new Float32Array([
    sx * c,
    -sx * s,
    0,
    sy * s,
    sy * c,
    0,
    ox,
    oy,
    1,
  ]);
}

function buildDecodedTextureTransform(texRef) {
  const effectiveTexCoord =
    texRef && texRef.texCoord !== undefined ? texRef.texCoord | 0 : 0;
  const tr = texRef && texRef.transform ? texRef.transform : null;
  if (!tr) {
    const t = { offset: [0, 0], scale: [1, 1], rotation: 0, texCoord: effectiveTexCoord };
    t.matrix = computeUvTransformMatrix3(t);
    return t;
  }
  const t = {
    offset: tr.offset
      ? [cleanMaterialScalar(tr.offset[0], 0), cleanMaterialScalar(tr.offset[1], 0)]
      : [0, 0],
    scale: tr.scale
      ? [cleanMaterialScalar(tr.scale[0], 1), cleanMaterialScalar(tr.scale[1], 1)]
      : [1, 1],
    rotation: cleanMaterialScalar(tr.rotation, 0),
    texCoord:
      tr.texCoordOverride !== null && tr.texCoordOverride !== undefined
        ? tr.texCoordOverride | 0
        : effectiveTexCoord,
  };
  t.matrix = computeUvTransformMatrix3(t);
  return t;
}

async function decodeEmbeddedImageBitmapFromDescriptor(imgDesc) {
  if (!imgDesc || !imgDesc.data || imgDesc.data.byteLength === 0) return null;
  if (imgDesc.format === "basisu") {
    return null;
  }
  const blob = new Blob([imgDesc.data], { type: imgDesc.mimeType || "image/png" });
  if (typeof createImageBitmap !== "function") {
    throw new Error("createImageBitmap is required for strict-CSP embedded glTF texture decode");
  }
  try {
    return await createImageBitmap(blob, {
      premultiplyAlpha: "none",
      colorSpaceConversion: "none",
    });
  } catch (_) {
    return await createImageBitmap(blob);
  }
}

function getAnisotropyExt(gl) {
  return (
    gl.getExtension("EXT_texture_filter_anisotropic") ||
    gl.getExtension("WEBKIT_EXT_texture_filter_anisotropic") ||
    gl.getExtension("MOZ_EXT_texture_filter_anisotropic") ||
    null
  );
}

function uploadTextureFromBitmap(gl, bitmap, sampler, isSrgb, anisoExt, maxAniso) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);

  const internalFormat = isSrgb ? gl.SRGB8_ALPHA8 : gl.RGBA8;
  gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, gl.RGBA, gl.UNSIGNED_BYTE, bitmap);

  const wrapS = sampler && sampler.wrapS > 0 ? sampler.wrapS : gl.REPEAT;
  const wrapT = sampler && sampler.wrapT > 0 ? sampler.wrapT : gl.REPEAT;
  const magFilter = sampler && sampler.magFilter > 0 ? sampler.magFilter : gl.LINEAR;
  const minFilter = sampler && sampler.minFilter > 0 ? sampler.minFilter : gl.LINEAR_MIPMAP_LINEAR;

  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrapS);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrapT);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, magFilter);

  const wantsMipmap =
    minFilter === gl.NEAREST_MIPMAP_NEAREST ||
    minFilter === gl.LINEAR_MIPMAP_NEAREST ||
    minFilter === gl.NEAREST_MIPMAP_LINEAR ||
    minFilter === gl.LINEAR_MIPMAP_LINEAR;

  if (wantsMipmap) {
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, minFilter);
  } else {
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, minFilter);
  }

  if (anisoExt && maxAniso > 1) {
    gl.texParameterf(gl.TEXTURE_2D, anisoExt.TEXTURE_MAX_ANISOTROPY_EXT, maxAniso);
  }
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

function emptyAabb() {
  return {
    min: [Infinity, Infinity, Infinity],
    max: [-Infinity, -Infinity, -Infinity],
  };
}

function expandAabbByPoint(aabb, x, y, z) {
  if (x < aabb.min[0]) aabb.min[0] = x;
  if (y < aabb.min[1]) aabb.min[1] = y;
  if (z < aabb.min[2]) aabb.min[2] = z;
  if (x > aabb.max[0]) aabb.max[0] = x;
  if (y > aabb.max[1]) aabb.max[1] = y;
  if (z > aabb.max[2]) aabb.max[2] = z;
}

function expandAabbByTransformedAabb(dst, src, mat) {
  if (!Number.isFinite(src.min[0])) return;
  for (let ix = 0; ix < 2; ix += 1) {
    const x = ix === 0 ? src.min[0] : src.max[0];
    for (let iy = 0; iy < 2; iy += 1) {
      const y = iy === 0 ? src.min[1] : src.max[1];
      for (let iz = 0; iz < 2; iz += 1) {
        const z = iz === 0 ? src.min[2] : src.max[2];
        const wx = mat[0] * x + mat[4] * y + mat[8] * z + mat[12];
        const wy = mat[1] * x + mat[5] * y + mat[9] * z + mat[13];
        const wz = mat[2] * x + mat[6] * y + mat[10] * z + mat[14];
        expandAabbByPoint(dst, wx, wy, wz);
      }
    }
  }
}

function finalizeBoundsFromAabb(aabb) {
  const min = Number.isFinite(aabb.min[0]) ? aabb.min.slice() : [0, 0, 0];
  const max = Number.isFinite(aabb.max[0]) ? aabb.max.slice() : [0, 0, 0];
  const center = [
    (min[0] + max[0]) * 0.5,
    (min[1] + max[1]) * 0.5,
    (min[2] + max[2]) * 0.5,
  ];
  const size = [max[0] - min[0], max[1] - min[1], max[2] - min[2]];
  const radius = Math.hypot(size[0], size[1], size[2]) * 0.5;
  return { min, max, center, size, radius };
}

function buildDefaultMaterial() {
  return {
    index: -1,
    name: "default_pbr",
    baseColorFactor: [0.82, 0.84, 0.88, 1.0],
    metallicFactor: 0.1,
    roughnessFactor: 0.55,
    baseColorTexture: null,
    metallicRoughnessTexture: null,
    normalTexture: null,
    normalScale: 1.0,
    occlusionTexture: null,
    occlusionStrength: 1.0,
    emissiveFactor: [0, 0, 0],
    emissiveTexture: null,
    emissiveStrength: 1.0,
    unlit: false,
    sheen: null,
    sheenColorFactor: [0, 0, 0],
    sheenRoughnessFactor: 0.0,
    sheenColorTexture: null,
    sheenRoughnessTexture: null,
    specular: null,
    specularFactor: 1.0,
    specularColorFactor: [1.0, 1.0, 1.0],
    specularTexture: null,
    specularColorTexture: null,
    clearcoat: null,
    clearcoatFactor: 0.0,
    clearcoatRoughnessFactor: 0.0,
    clearcoatTexture: null,
    clearcoatRoughnessTexture: null,
    clearcoatNormalTexture: null,
    clearcoatNormalScale: 1.0,
    transmission: null,
    transmissionFactor: 0.0,
    transmissionTexture: null,
    volume: null,
    thicknessFactor: 0.0,
    thicknessTexture: null,
    attenuationDistance: 1e6,
    attenuationColor: [1.0, 1.0, 1.0],
    ior: 1.5,
    alphaMode: "OPAQUE",
    alphaCutoff: 0.5,
    doubleSided: false,
    uvSetsUsed: [],
  };
}

function buildMaterialRecordFromDecoded(dMat, idx, resolveSlotFn) {
  const uvSetCollector = new Set();
  function resolveTracked(texRef, isSrgb) {
    const slot = resolveSlotFn(texRef, isSrgb);
    if (slot) uvSetCollector.add(slot.uvSet);
    return slot;
  }

  const baseColorFactor = cleanMaterialVec(dMat.baseColor, [1, 1, 1, 1]);
  const emissiveFactor = cleanMaterialVec(dMat.emissiveFactor, [0, 0, 0]);

  const baseColorTexture = resolveTracked(dMat.baseColorTexture, true);
  const metallicRoughnessTexture = resolveTracked(dMat.metallicRoughnessTexture, false);
  const normalTexture = resolveTracked(dMat.normalTexture, false);
  const occlusionTexture = resolveTracked(dMat.occlusionTexture, false);
  const emissiveTexture = resolveTracked(dMat.emissiveTexture, true);

  const dSheen = dMat.sheen || null;
  const sheenColorFactor = dSheen
    ? cleanMaterialVec(dSheen.colorFactor, [0, 0, 0])
    : [0, 0, 0];
  const sheenRoughnessFactor = dSheen ? cleanMaterialScalar(dSheen.roughnessFactor, 0.0) : 0.0;
  const sheenColorTexture = dSheen ? resolveTracked(dSheen.colorTexture, true) : null;
  const sheenRoughnessTexture = dSheen ? resolveTracked(dSheen.roughnessTexture, false) : null;
  const sheen =
    dMat.hasSheen || dSheen
      ? {
          sheenColorFactor,
          sheenRoughnessFactor,
          sheenColorTexture,
          sheenRoughnessTexture,
        }
      : null;

  const dSpec = dMat.specular || null;
  const specularFactor = dSpec ? cleanMaterialScalar(dSpec.factor, 1.0) : 1.0;
  const specularColorFactor = dSpec
    ? cleanMaterialVec(dSpec.colorFactor, [1.0, 1.0, 1.0])
    : [1.0, 1.0, 1.0];
  const specularTexture = dSpec ? resolveTracked(dSpec.texture, false) : null;
  const specularColorTexture = dSpec ? resolveTracked(dSpec.colorTexture, true) : null;
  const specular =
    dMat.hasSpecular || dSpec
      ? {
          specularFactor,
          specularColorFactor,
          specularTexture,
          specularColorTexture,
        }
      : null;

  const dCoat = dMat.clearcoat || null;
  const clearcoatFactor = dCoat ? cleanMaterialScalar(dCoat.factor, 0.0) : 0.0;
  const clearcoatRoughnessFactor = dCoat ? cleanMaterialScalar(dCoat.roughnessFactor, 0.0) : 0.0;
  const clearcoatTexture = dCoat ? resolveTracked(dCoat.texture, false) : null;
  const clearcoatRoughnessTexture = dCoat ? resolveTracked(dCoat.roughnessTexture, false) : null;
  const clearcoatNormalTexture = dCoat ? resolveTracked(dCoat.normalTexture, false) : null;
  const clearcoatNormalScale = dCoat ? cleanMaterialScalar(dCoat.normalScale, 1.0) : 1.0;
  const clearcoat =
    dMat.hasClearcoat || dCoat
      ? {
          factor: clearcoatFactor,
          roughness: clearcoatRoughnessFactor,
          texture: clearcoatTexture,
          roughnessTexture: clearcoatRoughnessTexture,
          normalTexture: clearcoatNormalTexture,
          normalScale: clearcoatNormalScale,
        }
      : null;

  const dTrans = dMat.transmission || null;
  const transmissionFactor = dTrans ? cleanMaterialScalar(dTrans.factor, 0.0) : 0.0;
  const transmissionTexture = dTrans ? resolveTracked(dTrans.texture, false) : null;
  const transmission =
    dMat.hasTransmission || dTrans
      ? {
          factor: transmissionFactor,
          texture: transmissionTexture,
        }
      : null;

  const dVol = dMat.volume || null;
  const thicknessFactor = dVol ? cleanMaterialScalar(dVol.thicknessFactor, 0.0) : 0.0;
  const thicknessTexture = dVol ? resolveTracked(dVol.thicknessTexture, false) : null;
  const rawAttenDist = dVol ? dVol.attenuationDistance : null;
  const attenuationDistance =
    typeof rawAttenDist === "number" && Number.isFinite(rawAttenDist) && rawAttenDist > 0
      ? cleanMaterialScalar(rawAttenDist, 1e6)
      : 1e6;
  const attenuationColor = dVol
    ? cleanMaterialVec(dVol.attenuationColor, [1.0, 1.0, 1.0])
    : [1.0, 1.0, 1.0];
  const volume =
    dMat.hasVolume || dVol
      ? {
          thicknessFactor,
          thicknessTexture,
          attenuationDistance,
          attenuationColor,
        }
      : null;

  return {
    index: dMat.index !== undefined ? dMat.index : idx,
    name: dMat.name || `material_${idx}`,
    baseColorFactor,
    metallicFactor: cleanMaterialScalar(dMat.metallicFactor, 1.0),
    roughnessFactor: cleanMaterialScalar(dMat.roughnessFactor, 1.0),
    baseColorTexture,
    metallicRoughnessTexture,
    normalTexture,
    normalScale: cleanMaterialScalar(dMat.normalScale, 1.0),
    occlusionTexture,
    occlusionStrength: cleanMaterialScalar(dMat.occlusionStrength, 1.0),
    emissiveFactor,
    emissiveTexture,
    emissiveStrength: cleanMaterialScalar(dMat.emissiveStrength, 1.0),
    unlit: Boolean(dMat.unlit),
    sheen,
    sheenColorFactor,
    sheenRoughnessFactor,
    sheenColorTexture,
    sheenRoughnessTexture,
    specular,
    specularFactor,
    specularColorFactor,
    specularTexture,
    specularColorTexture,
    clearcoat,
    clearcoatFactor,
    clearcoatRoughnessFactor,
    clearcoatTexture,
    clearcoatRoughnessTexture,
    clearcoatNormalTexture,
    clearcoatNormalScale,
    transmission,
    transmissionFactor,
    transmissionTexture,
    volume,
    thicknessFactor,
    thicknessTexture,
    attenuationDistance,
    attenuationColor,
    ior: cleanMaterialScalar(dMat.ior, 1.5),
    alphaMode: dMat.alphaMode || "OPAQUE",
    alphaCutoff: cleanMaterialScalar(dMat.alphaCutoff, 0.5),
    doubleSided: Boolean(dMat.doubleSided),
    uvSetsUsed: Array.from(uvSetCollector).sort((a, b) => a - b),
  };
}

function buildDecodedInstancingRecord(dNode) {
  const count = dNode.instanceCount || 0;
  if (count <= 0) return null;
  const transforms = Array.isArray(dNode.instanceTransforms) ? dNode.instanceTransforms : [];
  const translations = new Float32Array(count * 3);
  const rotations = new Float32Array(count * 4);
  const scales = new Float32Array(count * 3);
  for (let i = 0; i < count; i += 1) {
    const trs = transforms[i];
    if (trs) {
      translations[i * 3] = trs.translation ? trs.translation[0] : 0;
      translations[i * 3 + 1] = trs.translation ? trs.translation[1] : 0;
      translations[i * 3 + 2] = trs.translation ? trs.translation[2] : 0;
      rotations[i * 4] = trs.rotation ? trs.rotation[0] : 0;
      rotations[i * 4 + 1] = trs.rotation ? trs.rotation[1] : 0;
      rotations[i * 4 + 2] = trs.rotation ? trs.rotation[2] : 0;
      rotations[i * 4 + 3] = trs.rotation ? trs.rotation[3] : 1;
      scales[i * 3] = trs.scale ? trs.scale[0] : 1;
      scales[i * 3 + 1] = trs.scale ? trs.scale[1] : 1;
      scales[i * 3 + 2] = trs.scale ? trs.scale[2] : 1;
    } else {
      rotations[i * 4 + 3] = 1;
      scales[i * 3] = 1;
      scales[i * 3 + 1] = 1;
      scales[i * 3 + 2] = 1;
    }
  }
  const matrices =
    dNode.instanceMatrices && dNode.instanceMatrices.length === count * 16
      ? dNode.instanceMatrices
      : (() => {
          const mats = new Float32Array(count * 16);
          for (let i = 0; i < count; i += 1) {
            const m = mat4FromTRS(
              [translations[i * 3], translations[i * 3 + 1], translations[i * 3 + 2]],
              [rotations[i * 4], rotations[i * 4 + 1], rotations[i * 4 + 2], rotations[i * 4 + 3]],
              [scales[i * 3], scales[i * 3 + 1], scales[i * 3 + 2]],
            );
            mats.set(m, i * 16);
          }
          return mats;
        })();

  return {
    nodeIndex: dNode.index,
    meshIndex: dNode.mesh !== undefined ? dNode.mesh : -1,
    instanceCount: count,
    matrices,
    translations,
    rotations,
    scales,
    transforms,
    attributeNames: ["TRANSLATION", "ROTATION", "SCALE"],
  };
}

function buildModelFromMoonbitPayload(decoded, opts = {}) {
  const fileName = opts.fileName || "model.glb";

  const images = (decoded.images || []).map((img, idx) => {
    const rawData = img.data && img.data.byteLength > 0 ? img.data : null;
    const mime = img.mimeType || (rawData ? inferImageMime(rawData) : "image/png");
    return {
      index: img.index !== undefined ? img.index : idx,
      name: img.name || `image_${idx}`,
      mimeType: mime,
      format: formatFromMime(mime),
      bufferView: img.bufferView !== undefined ? img.bufferView : -1,
      byteLength: img.byteLength || (rawData ? rawData.byteLength : 0),
      uri: img.uri || null,
      data: rawData,
    };
  });

  const decodedImageContainer = { images };
  const textures = (decoded.textures || []).map((tex, idx) => {
    const sel = selectTextureImageSource(decodedImageContainer, tex, opts);
    const imgDesc = sel.sourceIndex >= 0 ? images[sel.sourceIndex] || null : null;
    const mimeType = (imgDesc && imgDesc.mimeType) || sel.mimeType;
    return {
      index: tex.index !== undefined ? tex.index : idx,
      name: tex.name || `texture_${idx}`,
      sampler: tex.sampler !== undefined ? tex.sampler : -1,
      source: tex.baseSource !== undefined ? tex.baseSource : -1,
      baseSource: tex.baseSource !== undefined ? tex.baseSource : -1,
      webpSource: tex.webpSource !== undefined ? tex.webpSource : -1,
      avifSource: tex.avifSource !== undefined ? tex.avifSource : -1,
      basisuSource: tex.basisuSource !== undefined ? tex.basisuSource : -1,
      selectedSource: sel.sourceIndex,
      fallbackSource: sel.fallbackSourceIndex,
      format: imgDesc ? imgDesc.format : sel.format,
      mimeType,
      usedExtension: sel.usedExtension,
    };
  });

  const samplers = (decoded.samplers || []).map((s, idx) => ({
    index: s.index !== undefined ? s.index : idx,
    magFilter: s.magFilter || 0,
    minFilter: s.minFilter || 0,
    wrapS: s.wrapS || 0,
    wrapT: s.wrapT || 0,
  }));

  function resolveCpuTextureSlot(texRef, isSrgb) {
    if (!texRef || texRef.textureIndex === undefined || texRef.textureIndex < 0) return null;
    const transform = buildDecodedTextureTransform(texRef);
    const texDesc = textures[texRef.textureIndex] || null;
    return {
      index: texRef.textureIndex,
      texture: null,
      isSrgb,
      uvSet: transform.texCoord,
      texCoord: transform.texCoord,
      transform,
      sourceSelection: texDesc
        ? {
            sourceIndex: texDesc.selectedSource,
            fallbackSourceIndex: texDesc.fallbackSource,
            format: texDesc.format,
            mimeType: texDesc.mimeType,
            usedExtension: texDesc.usedExtension,
          }
        : null,
    };
  }

  const materials = (decoded.materials || []).map((dMat, idx) =>
    buildMaterialRecordFromDecoded(dMat, idx, resolveCpuTextureSlot),
  );
  const defaultMaterial = buildDefaultMaterial();

  const extUsed = Array.isArray(decoded.extensionsUsed) ? decoded.extensionsUsed : [];
  const extReq = Array.isArray(decoded.extensionsRequired) ? decoded.extensionsRequired : [];
  const quantized =
    extUsed.includes("KHR_mesh_quantization") || extReq.includes("KHR_mesh_quantization");

  const meshoptBufferViews = (decoded.bufferViews || [])
    .filter((bv) => Boolean(bv && bv.wasMeshoptDecoded))
    .map((bv) => ({
      bufferViewIndex: bv.index,
      bufferIndex: bv.bufferIndex,
      byteLength: bv.byteLength,
      byteStride: bv.byteStride,
      wasMeshoptDecoded: true,
    }));
  const meshoptDecoded = Boolean(
    decoded.ok &&
      (meshoptBufferViews.length > 0 ||
        extUsed.includes("EXT_meshopt_compression") ||
        extReq.includes("EXT_meshopt_compression")),
  );

  const morphTargets = [];
  const meshes = (decoded.meshes || []).map((dMesh, meshIdx) => {
    const meshAabb = emptyAabb();
    const defaultWeights = Array.isArray(dMesh.defaultMorphWeights)
      ? dMesh.defaultMorphWeights.slice()
      : [];
    const primitives = (dMesh.primitives || []).map((dPrim, primIdx) => {
      const positions = dPrim.positions;
      const vertCount = dPrim.vertexCount | 0;
      const indexed = Boolean(dPrim.isIndexed && dPrim.indices && dPrim.indices.length > 0);
      const indices = indexed ? dPrim.indices : null;
      const mode = dPrim.mode !== undefined ? dPrim.mode : 4;

      const primAabb = emptyAabb();
      if (
        Array.isArray(dPrim.boundsMin) &&
        Array.isArray(dPrim.boundsMax) &&
        dPrim.boundsMin.length === 3 &&
        dPrim.boundsMax.length === 3 &&
        vertCount > 0
      ) {
        primAabb.min = [dPrim.boundsMin[0], dPrim.boundsMin[1], dPrim.boundsMin[2]];
        primAabb.max = [dPrim.boundsMax[0], dPrim.boundsMax[1], dPrim.boundsMax[2]];
      } else {
        for (let i = 0; i < vertCount; i += 1) {
          expandAabbByPoint(
            primAabb,
            positions[i * 3],
            positions[i * 3 + 1],
            positions[i * 3 + 2],
          );
        }
      }
      expandAabbByPoint(meshAabb, primAabb.min[0], primAabb.min[1], primAabb.min[2]);
      expandAabbByPoint(meshAabb, primAabb.max[0], primAabb.max[1], primAabb.max[2]);

      const rawNormals = dPrim.normals;
      const normals =
        rawNormals && rawNormals.length === vertCount * 3 && !isPlaceholderUpNormals(rawNormals, positions)
          ? rawNormals
          : computeNormals(positions, indices);

      const hasTexCoord = Boolean(dPrim.uv0 && dPrim.uv0.length === vertCount * 2 && vertCount > 0);
      const uv0 = hasTexCoord ? dPrim.uv0 : null;

      const hasTexCoord1 = Boolean(dPrim.uv1 && dPrim.uv1.length === vertCount * 2 && vertCount > 0);
      const uv1 = hasTexCoord1 ? dPrim.uv1 : null;

      const hasExplicitTangent = Boolean(
        dPrim.tangents && dPrim.tangents.length === vertCount * 4 && vertCount > 0,
      );
      const tangents = hasExplicitTangent
        ? dPrim.tangents
        : hasTexCoord && mode === 4
          ? computeTangents(positions, normals, uv0, indices)
          : null;
      const hasTangent = Boolean(tangents && tangents.length === vertCount * 4);

      const hasColor = Boolean(dPrim.color0 && dPrim.color0.length === vertCount * 4 && vertCount > 0);
      const color0 = hasColor ? dPrim.color0 : null;

      const hasJoints = Boolean(dPrim.joints0 && dPrim.joints0.length === vertCount * 4 && vertCount > 0);
      const joints0 = hasJoints ? dPrim.joints0 : null;

      const hasWeights = Boolean(
        dPrim.weights0 && dPrim.weights0.length === vertCount * 4 && vertCount > 0,
      );
      const weights0 = hasWeights ? dPrim.weights0 : null;

      const primTargets = (dPrim.morphTargets || []).map((mt, tIdx) => {
        const position =
          mt.positionDeltas && mt.positionDeltas.length === vertCount * 3
            ? mt.positionDeltas
            : null;
        const normal =
          mt.normalDeltas && mt.normalDeltas.length === vertCount * 3 ? mt.normalDeltas : null;
        const tangent =
          mt.tangentDeltas && mt.tangentDeltas.length === vertCount * 3 ? mt.tangentDeltas : null;
        return {
          index: tIdx,
          position,
          normal,
          tangent,
          positionDeltas: position,
          normalDeltas: normal,
          tangentDeltas: tangent,
        };
      });
      if (primTargets.length > 0) {
        morphTargets.push({
          meshIndex: meshIdx,
          primitiveIndex: primIdx,
          targetCount: primTargets.length,
          defaultWeights:
            defaultWeights.length === primTargets.length
              ? defaultWeights.slice()
              : new Array(primTargets.length).fill(0),
          targets: primTargets,
        });
      }

      const materialIndex = dPrim.materialIndex !== undefined ? dPrim.materialIndex : -1;
      const material =
        materialIndex >= 0 && materials[materialIndex] ? materials[materialIndex] : defaultMaterial;

      const count = indexed ? dPrim.indexCount | 0 : vertCount;
      const triangleCount =
        dPrim.triangleCount !== undefined ? dPrim.triangleCount | 0 : mode === 4 ? (count / 3) | 0 : 0;

      return {
        mode,
        indexed,
        count,
        indexType: indexed ? GL_UNSIGNED_INT : 0,
        indices,
        positions,
        normals,
        tangents,
        uv0,
        uv1,
        color0,
        joints0,
        weights0,
        texCoords: uv0,
        texCoords1: uv1,
        colors: color0,
        joints: joints0,
        weights: weights0,
        vertexCount: vertCount,
        triangleCount,
        hasTangent,
        hasTexCoord,
        hasTexCoord1,
        hasColor,
        hasSkinning: Boolean(dPrim.isSkinned || (hasJoints && hasWeights)),
        morphTargets: primTargets,
        materialIndex,
        material,
        aabb: primAabb,
        bounds: finalizeBoundsFromAabb(primAabb),
      };
    });

    if (!Number.isFinite(meshAabb.min[0])) {
      meshAabb.min = [0, 0, 0];
      meshAabb.max = [0, 0, 0];
    }
    return {
      index: meshIdx,
      name: dMesh.name || `mesh_${meshIdx}`,
      weights: defaultWeights,
      primitives,
      aabb: meshAabb,
      bounds: finalizeBoundsFromAabb(meshAabb),
    };
  });

  const meshInstancing = [];
  const lightNodeBindings = new Map();
  const nodes = (decoded.nodes || []).map((dNode, idx) => {
    const meshIndex = dNode.mesh !== undefined ? dNode.mesh : -1;
    const meshObj = meshIndex >= 0 ? meshes[meshIndex] || null : null;
    const inst = buildDecodedInstancingRecord(dNode);
    if (inst) meshInstancing.push(inst);
    const lightIndex = dNode.light !== undefined ? dNode.light : -1;
    if (lightIndex >= 0) {
      const list = lightNodeBindings.get(lightIndex) || [];
      list.push(dNode.index !== undefined ? dNode.index : idx);
      lightNodeBindings.set(lightIndex, list);
    }
    const trs = dNode.trs || {};
    const translation = trs.translation
      ? [trs.translation[0], trs.translation[1], trs.translation[2]]
      : [0, 0, 0];
    const rotation = trs.rotation
      ? [trs.rotation[0], trs.rotation[1], trs.rotation[2], trs.rotation[3]]
      : [0, 0, 0, 1];
    const scale = trs.scale ? [trs.scale[0], trs.scale[1], trs.scale[2]] : [1, 1, 1];
    const localMatrix =
      dNode.matrix && dNode.matrix.length === 16
        ? new Float32Array(dNode.matrix)
        : mat4FromTRS(translation, rotation, scale);

    return {
      index: dNode.index !== undefined ? dNode.index : idx,
      name: dNode.name || `node_${idx}`,
      meshIndex,
      skinIndex: dNode.skin !== undefined ? dNode.skin : -1,
      weights:
        Array.isArray(dNode.morphWeights) && dNode.morphWeights.length > 0
          ? dNode.morphWeights.slice()
          : null,
      lightIndex,
      meshInstancing: inst,
      instanceMatrices: inst ? inst.matrices : null,
      children: Array.isArray(dNode.children) ? dNode.children.slice() : [],
      translation,
      rotation,
      scale,
      localMatrix,
      worldMatrix: mat4Identity(),
      localAabb: meshObj
        ? { min: meshObj.aabb.min.slice(), max: meshObj.aabb.max.slice() }
        : { min: [0, 0, 0], max: [0, 0, 0] },
    };
  });

  let rootNodes = Array.isArray(decoded.rootNodes) ? decoded.rootNodes.slice() : [];
  if (rootNodes.length === 0 && nodes.length > 0) {
    const childSet = new Set();
    for (const n of nodes) {
      for (const c of n.children) childSet.add(c);
    }
    rootNodes = nodes.filter((n) => !childSet.has(n.index)).map((n) => n.index);
  }
  if (nodes.length === 0 && meshes.length > 0) {
    for (let i = 0; i < meshes.length; i += 1) {
      nodes.push({
        index: i,
        name: meshes[i].name,
        meshIndex: i,
        skinIndex: -1,
        weights: null,
        lightIndex: -1,
        meshInstancing: null,
        instanceMatrices: null,
        children: [],
        translation: [0, 0, 0],
        rotation: [0, 0, 0, 1],
        scale: [1, 1, 1],
        localMatrix: mat4Identity(),
        worldMatrix: mat4Identity(),
        localAabb: {
          min: meshes[i].aabb.min.slice(),
          max: meshes[i].aabb.max.slice(),
        },
      });
      rootNodes.push(i);
    }
  }

  const skins = (decoded.skins || []).map((s, idx) => ({
    index: idx,
    name: s.name || `skin_${idx}`,
    joints: Array.isArray(s.joints) ? s.joints.slice() : [],
    skeleton: s.skeleton !== undefined ? s.skeleton : -1,
    inverseBindMatrices:
      s.inverseBindMatrices && s.inverseBindMatrices.length > 0 ? s.inverseBindMatrices : null,
  }));

  const animations = (decoded.animations || []).map((anim, idx) => ({
    index: idx,
    name: anim.clipId || `animation_${idx}`,
    clipId: anim.clipId || `animation_${idx}`,
    durationSec: Number.isFinite(anim.durationSec) ? anim.durationSec : 0,
    samplers: (anim.samplers || []).map((smp, sIdx) => ({
      index: sIdx,
      interpolation: smp.interpolation || "LINEAR",
      input: smp.inputTimes || new Float32Array(0),
      output: smp.outputValues || new Float32Array(0),
      outputComponents: smp.strideFloats || 0,
    })),
    channels: (anim.channels || []).map((ch) => ({
      sampler: ch.samplerIndex,
      targetNode: ch.targetNode !== undefined ? ch.targetNode : -1,
      targetPath: ch.path || "",
    })),
  }));

  const punctualLights = (decoded.lights || []).map((l, idx) => ({
    index: l.index !== undefined ? l.index : idx,
    name: l.name || `light_${idx}`,
    type: l.type || "point",
    color: cleanMaterialVec(l.color, [1, 1, 1]),
    intensity: cleanMaterialScalar(l.intensity, 1.0),
    range: l.range !== null && l.range !== undefined ? cleanMaterialScalar(l.range, null) : null,
    innerConeAngle: cleanMaterialScalar(l.innerConeAngle, 0.0),
    outerConeAngle: cleanMaterialScalar(l.outerConeAngle, Math.PI * 0.25),
    nodeIndices: lightNodeBindings.get(l.index !== undefined ? l.index : idx) || [],
  }));

  const parsed = {
    name: fileName,
    canonicalDigest: decoded.canonicalDigest,
    artifactDigest: decoded.artifactDigest || "",
    admission: decoded,
    decoded,
    meshes,
    materials,
    defaultMaterial,
    nodes,
    rootNodes,
    nodeByName: new Map(nodes.map((n) => [n.name, n])),
    images,
    textures,
    samplers,
    skins,
    animations,
    morphTargets,
    punctualLights,
    meshInstancing,
    quantized,
    meshoptDecoded,
    meshoptBufferViews,
    aabb: emptyAabb(),
    bounds: null,
  };

  const rest = computeModelWorldMatrices(parsed, null, null);
  for (let i = 0; i < nodes.length; i += 1) {
    nodes[i].worldMatrix = rest.worldMatrices[i];
    if (nodes[i].meshIndex >= 0) {
      expandAabbByTransformedAabb(parsed.aabb, nodes[i].localAabb, nodes[i].worldMatrix);
    }
  }
  if (!Number.isFinite(parsed.aabb.min[0])) {
    parsed.aabb.min = [0, 0, 0];
    parsed.aabb.max = [0, 0, 0];
  }
  parsed.bounds = finalizeBoundsFromAabb(parsed.aabb);
  return parsed;
}

/**
 * Admit and decode a binary `.glb` payload SOLELY through MoonBit `decodeGlbPayload`.
 * Zero parallel JS JSON/buffer/accessor/Meshopt parsing; throws `GlbAdmissionError`
 * (with `gpuCallsIssued = 0`) immediately on any refusal before any GPU upload or scene mutation.
 */
export function admitAndParseGlb(inputBytes, opts = {}) {
  const fileName = opts.fileName || "model.glb";
  const bytes = normalizeBytes(inputBytes);
  if (!bytes) {
    throw new GlbAdmissionError(`Invalid GLB (${fileName}): expected Uint8Array or ArrayBuffer`, {
      code: "INVALID_OPTIONS_RECORD",
      refusal: {
        requirementId: "SWB6-073",
        verdict: "failed",
        reason: "glbBytes must be a Uint8Array or ArrayBuffer",
        offendingSubject: fileName,
      },
      fileName,
    });
  }

  const decoded = decodeGlbPayload({ bytes });
  if (!decoded || !decoded.ok) {
    throwAdmissionRefusal(decoded, fileName);
  }
  return buildModelFromMoonbitPayload(decoded, { ...opts, fileName });
}

/**
 * Admit and decode a text `.gltf` JSON payload (+ optional `.bin` bytes) SOLELY through
 * MoonBit `decodeGltfPayload`, producing the exact same `canonicalDigest` and decoded arrays
 * as `admitAndParseGlb`.
 */
export function admitAndParseGltf(gltfJson, binBytes = null, opts = {}) {
  const fileName = opts.fileName || "model.gltf";
  const jsonText =
    typeof gltfJson === "string"
      ? gltfJson
      : gltfJson && typeof gltfJson === "object"
        ? JSON.stringify(gltfJson)
        : null;
  if (typeof jsonText !== "string") {
    throw new GlbAdmissionError(`Invalid glTF (${fileName}): expected JSON string or object`, {
      code: "INVALID_OPTIONS_RECORD",
      refusal: {
        requirementId: "SWB6-073",
        verdict: "failed",
        reason: "gltfJson must be a JSON string or plain object",
        offendingSubject: fileName,
      },
      fileName,
    });
  }

  const binChunk = binBytes ? normalizeBytes(binBytes) : new Uint8Array(0);
  if (binBytes && !binChunk) {
    throw new GlbAdmissionError(
      `Invalid glTF (${fileName}): binBytes must be Uint8Array or ArrayBuffer`,
      {
        code: "INVALID_OPTIONS_RECORD",
        refusal: {
          requirementId: "SWB6-073",
          verdict: "failed",
          reason: "binBytes must be a Uint8Array or ArrayBuffer",
          offendingSubject: fileName,
        },
        fileName,
      },
    );
  }

  const decoded = decodeGltfPayload({ gltfJson: jsonText, binBytes: binChunk });
  if (!decoded || !decoded.ok) {
    throwAdmissionRefusal(decoded, fileName);
  }
  return buildModelFromMoonbitPayload(decoded, { ...opts, fileName });
}

/**
 * Route `parseGlb(bytes, opts)` directly through MoonBit canonical decoding.
 */
export function parseGlb(inputBytes, opts = {}) {
  return admitAndParseGlb(inputBytes, opts);
}

export function computeModelWorldMatrices(model, rootMatrix = null, nodeOverrides = null) {
  const count = model.nodes.length;
  const worldMatrices = new Array(count);
  const visibility = new Uint8Array(count);
  visibility.fill(1);

  const baseRoot = rootMatrix ? new Float32Array(rootMatrix) : mat4Identity();
  const overrides = nodeOverrides || null;

  function resolveOverride(node) {
    if (!overrides) return null;
    if (overrides instanceof Map) {
      return overrides.get(node.name) ?? overrides.get(node.index) ?? null;
    }
    return overrides[node.name] ?? overrides[node.index] ?? null;
  }

  function applyNodeLocal(node, ov) {
    if (!ov) return node.localMatrix;
    let local = null;
    if (ov.matrix) {
      local = new Float32Array(ov.matrix);
    } else if (ov.translation || ov.rotation || ov.scale) {
      local = mat4FromTRS(
        ov.translation || node.translation,
        ov.rotation || node.rotation,
        ov.scale || node.scale,
      );
    } else {
      local = new Float32Array(node.localMatrix);
    }

    if (ov.rotateEuler) {
      const [rx, ry, rz] = ov.rotateEuler;
      let rot = mat4Identity();
      if (ry) rot = mat4Multiply(rot, mat4RotateY(ry));
      if (rx) rot = mat4Multiply(rot, mat4RotateX(rx));
      if (rz) rot = mat4Multiply(rot, mat4RotateZ(rz));
      local = mat4Multiply(local, rot);
    }
    if (ov.preMultiply) {
      local = mat4Multiply(ov.preMultiply, local);
    }
    if (ov.postMultiply) {
      local = mat4Multiply(local, ov.postMultiply);
    }
    return local;
  }

  function visit(nodeIdx, parentWorld, parentVisible) {
    const node = model.nodes[nodeIdx];
    const ov = resolveOverride(node);
    const vis = parentVisible && (!ov || ov.visible !== false);
    visibility[nodeIdx] = vis ? 1 : 0;
    const local = applyNodeLocal(node, ov);
    const world = mat4Multiply(parentWorld, local);
    worldMatrices[nodeIdx] = world;
    for (let i = 0; i < node.children.length; i += 1) {
      visit(node.children[i], world, vis);
    }
  }

  for (let i = 0; i < model.rootNodes.length; i += 1) {
    visit(model.rootNodes[i], baseRoot, true);
  }

  for (let i = 0; i < count; i += 1) {
    if (!worldMatrices[i]) {
      worldMatrices[i] = mat4Multiply(baseRoot, model.nodes[i].localMatrix);
    }
  }

  return { worldMatrices, visibility };
}

function uploadMorphDeltaTexture(gl, prim, ownedTextures) {
  const targets = prim.morphTargets || [];
  const morphCount = Math.min(targets.length, MAX_MORPH_TARGETS);
  const vertexCount = prim.vertexCount | 0;
  if (morphCount <= 0 || vertexCount <= 0) {
    return { morphTex: null, morphCount: 0, morphTexWidth: 0, morphTexHeight: 0 };
  }

  // Matches MoonBit production VS (`u_morph_delta_tex`):
  //   width = vertexCount, height = morphCount * 3 (rows: pos, nrm, tan), RGBA32F
  const height = morphCount * 3;
  const texData = new Float32Array(vertexCount * height * 4);
  for (let mt = 0; mt < morphCount; mt += 1) {
    const t = targets[mt];
    const posD = t.position || t.positionDeltas;
    const nrmD = t.normal || t.normalDeltas;
    const tanD = t.tangent || t.tangentDeltas;

    const posRowBase = mt * 3 * vertexCount * 4;
    if (posD && posD.length >= vertexCount * 3) {
      for (let v = 0; v < vertexCount; v += 1) {
        const dst = posRowBase + v * 4;
        texData[dst] = posD[v * 3];
        texData[dst + 1] = posD[v * 3 + 1];
        texData[dst + 2] = posD[v * 3 + 2];
        texData[dst + 3] = 0.0;
      }
    }

    const nrmRowBase = (mt * 3 + 1) * vertexCount * 4;
    if (nrmD && nrmD.length >= vertexCount * 3) {
      for (let v = 0; v < vertexCount; v += 1) {
        const dst = nrmRowBase + v * 4;
        texData[dst] = nrmD[v * 3];
        texData[dst + 1] = nrmD[v * 3 + 1];
        texData[dst + 2] = nrmD[v * 3 + 2];
        texData[dst + 3] = 0.0;
      }
    }

    const tanRowBase = (mt * 3 + 2) * vertexCount * 4;
    if (tanD && tanD.length >= vertexCount * 3) {
      for (let v = 0; v < vertexCount; v += 1) {
        const dst = tanRowBase + v * 4;
        texData[dst] = tanD[v * 3];
        texData[dst + 1] = tanD[v * 3 + 1];
        texData[dst + 2] = tanD[v * 3 + 2];
        texData[dst + 3] = 0.0;
      }
    }
  }

  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT ?? 0x0cf5, 1);
  gl.texImage2D(
    gl.TEXTURE_2D,
    0,
    gl.RGBA32F ?? 0x8814,
    vertexCount,
    height,
    0,
    gl.RGBA,
    gl.FLOAT,
    texData,
  );
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST ?? 0x2600);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST ?? 0x2600);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE ?? 0x812f);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE ?? 0x812f);
  gl.bindTexture(gl.TEXTURE_2D, null);
  ownedTextures.push(tex);

  return { morphTex: tex, morphCount, morphTexWidth: vertexCount, morphTexHeight: height };
}

function bindInstancingAttributes(gl, instanceMatrixBuf, instanceColorBuf) {
  if (instanceMatrixBuf) {
    gl.bindBuffer(gl.ARRAY_BUFFER, instanceMatrixBuf);
    for (let col = 0; col < 4; col += 1) {
      const loc = 8 + col;
      gl.enableVertexAttribArray(loc);
      gl.vertexAttribPointer(loc, 4, gl.FLOAT, false, 64, col * 16);
      if (typeof gl.vertexAttribDivisor === "function") {
        gl.vertexAttribDivisor(loc, 1);
      }
    }
  } else {
    gl.disableVertexAttribArray(8);
    gl.disableVertexAttribArray(9);
    gl.disableVertexAttribArray(10);
    gl.disableVertexAttribArray(11);
    if (typeof gl.vertexAttrib4f === "function") {
      gl.vertexAttrib4f(8, 1, 0, 0, 0);
      gl.vertexAttrib4f(9, 0, 1, 0, 0);
      gl.vertexAttrib4f(10, 0, 0, 1, 0);
      gl.vertexAttrib4f(11, 0, 0, 0, 1);
    }
  }

  if (instanceColorBuf) {
    gl.bindBuffer(gl.ARRAY_BUFFER, instanceColorBuf);
    gl.enableVertexAttribArray(12);
    gl.vertexAttribPointer(12, 4, gl.FLOAT, false, 16, 0);
    if (typeof gl.vertexAttribDivisor === "function") {
      gl.vertexAttribDivisor(12, 1);
    }
  } else {
    gl.disableVertexAttribArray(12);
    if (typeof gl.vertexAttrib4f === "function") {
      gl.vertexAttrib4f(12, 1, 1, 1, 1);
    }
  }
}

function bindJointsAndWeights(gl, jointsBuf, weightsBuf) {
  if (jointsBuf) {
    gl.bindBuffer(gl.ARRAY_BUFFER, jointsBuf);
    gl.enableVertexAttribArray(6);
    if (typeof gl.vertexAttribIPointer === "function") {
      gl.vertexAttribIPointer(6, 4, gl.UNSIGNED_SHORT, 0, 0);
    } else {
      gl.vertexAttribPointer(6, 4, gl.UNSIGNED_SHORT, false, 0, 0);
    }
  } else {
    gl.disableVertexAttribArray(6);
    if (typeof gl.vertexAttribI4ui === "function") {
      gl.vertexAttribI4ui(6, 0, 0, 0, 0);
    } else if (typeof gl.vertexAttrib4f === "function") {
      gl.vertexAttrib4f(6, 0, 0, 0, 0);
    }
  }

  if (weightsBuf) {
    gl.bindBuffer(gl.ARRAY_BUFFER, weightsBuf);
    gl.enableVertexAttribArray(7);
    gl.vertexAttribPointer(7, 4, gl.FLOAT, false, 0, 0);
  } else {
    gl.disableVertexAttribArray(7);
    if (typeof gl.vertexAttrib4f === "function") {
      gl.vertexAttrib4f(7, 1, 0, 0, 0);
    }
  }
}

/**
 * Upload an already MoonBit-decoded glTF model to WebGL2.
 * Uploads POSITION, NORMAL, TANGENT, TEXCOORD_0, COLOR_0, TEXCOORD_1, JOINTS_0, WEIGHTS_0,
 * RGBA32F morph target delta texture, per-instance matrix + color VBOs, and all material
 * extension textures (baseColor, MR, normal, occlusion, emissive, clearcoat, sheen, specular,
 * transmission, volume + per-slot UV set and mat3 KHR_texture_transform).
 */
export async function uploadAdmittedGltfModel(gl, parsed, fileName = "model.glb", opts = {}) {
  const decoded = parsed.decoded || parsed.admission;
  const anisoExt = getAnisotropyExt(gl);
  const maxAniso = anisoExt
    ? Math.min(8, gl.getParameter(anisoExt.MAX_TEXTURE_MAX_ANISOTROPY_EXT) || 1)
    : 1;

  // Decode all referenced embedded raster images once via strict-CSP createImageBitmap(Blob).
  const decodedBitmaps = new Map();
  for (let i = 0; i < parsed.images.length; i += 1) {
    const bmp = await decodeEmbeddedImageBitmapFromDescriptor(parsed.images[i]);
    if (bmp) decodedBitmaps.set(i, bmp);
  }

  const ownedTextures = [];
  const textureCache = new Map();
  const decodedTextures = decoded && Array.isArray(decoded.textures) ? decoded.textures : [];
  const decodedSamplers = decoded && Array.isArray(decoded.samplers) ? decoded.samplers : [];
  const imageContainer = { images: parsed.images };

  function resolveGpuTexture(texRef, isSrgb) {
    if (!texRef || texRef.textureIndex === undefined || texRef.textureIndex < 0) return null;
    const texIdx = texRef.textureIndex;
    const key = `${texIdx}:${isSrgb ? "srgb" : "lin"}`;
    const texDesc = parsed.textures[texIdx] || null;
    let glTex = textureCache.get(key) || null;
    if (!glTex) {
      const dTex = decodedTextures[texIdx] || texDesc;
      if (!dTex) return null;
      const sel = selectTextureImageSource(imageContainer, dTex, opts);
      let bmp = sel.sourceIndex >= 0 ? decodedBitmaps.get(sel.sourceIndex) : null;
      if (!bmp && sel.fallbackSourceIndex >= 0 && sel.fallbackSourceIndex !== sel.sourceIndex) {
        bmp = decodedBitmaps.get(sel.fallbackSourceIndex);
      }
      if (!bmp) return null;
      const samplerIdx = dTex.sampler !== undefined ? dTex.sampler : -1;
      const sampler = samplerIdx >= 0 ? decodedSamplers[samplerIdx] || null : null;
      glTex = uploadTextureFromBitmap(gl, bmp, sampler, isSrgb, anisoExt, maxAniso);
      textureCache.set(key, glTex);
      ownedTextures.push(glTex);
    }
    const transform = buildDecodedTextureTransform(texRef);
    return {
      index: texIdx,
      texture: glTex,
      isSrgb,
      uvSet: transform.texCoord,
      texCoord: transform.texCoord,
      transform,
      sourceSelection: texDesc
        ? {
            sourceIndex: texDesc.selectedSource,
            fallbackSourceIndex: texDesc.fallbackSource,
            format: texDesc.format,
            mimeType: texDesc.mimeType,
            usedExtension: texDesc.usedExtension,
          }
        : null,
    };
  }

  const decodedMaterials = decoded && Array.isArray(decoded.materials) ? decoded.materials : [];
  const materials = decodedMaterials.map((dMat, idx) =>
    buildMaterialRecordFromDecoded(dMat, idx, resolveGpuTexture),
  );

  // Free ImageBitmaps immediately after GPU upload.
  for (const bmp of decodedBitmaps.values()) {
    if (typeof bmp.close === "function") bmp.close();
  }
  decodedBitmaps.clear();

  const defaultMaterial = buildDefaultMaterial();

  const ownedVaos = [];
  const ownedBuffers = [];

  // Upload per-instance matrix + color VBOs once per instanced node and index by meshIndex.
  const meshInstanceGpuMap = new Map();
  const uploadedMeshInstancing = (parsed.meshInstancing || []).map((inst) => {
    const count = inst.instanceCount | 0;
    const matBuf = gl.createBuffer();
    ownedBuffers.push(matBuf);
    gl.bindBuffer(gl.ARRAY_BUFFER, matBuf);
    gl.bufferData(gl.ARRAY_BUFFER, inst.matrices, gl.STATIC_DRAW);

    const colData =
      inst.colors && inst.colors.length === count * 4
        ? inst.colors
        : (() => {
            const c = new Float32Array(count * 4);
            c.fill(1.0);
            return c;
          })();
    const colBuf = gl.createBuffer();
    ownedBuffers.push(colBuf);
    gl.bindBuffer(gl.ARRAY_BUFFER, colBuf);
    gl.bufferData(gl.ARRAY_BUFFER, colData, gl.STATIC_DRAW);

    const rec = {
      ...inst,
      instanceMatrixBuf: matBuf,
      instanceColorBuf: colBuf,
    };
    if (inst.meshIndex >= 0 && !meshInstanceGpuMap.has(inst.meshIndex)) {
      meshInstanceGpuMap.set(inst.meshIndex, rec);
    }
    return rec;
  });

  const nodesWithGpuInstancing = parsed.nodes.map((n) => {
    if (!n.meshInstancing) return n;
    const match = uploadedMeshInstancing.find((r) => r.nodeIndex === n.index) || null;
    return match ? { ...n, meshInstancing: match } : n;
  });

  function createStaticVbo(data) {
    const vbo = gl.createBuffer();
    ownedBuffers.push(vbo);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
    return vbo;
  }

  function configureVao(vao, bufs, layoutMode) {
    // layoutMode === "legacy": 0:pos, 1:nrm, 2:tan, 3:uv0, 4:color, 5:uv1, 6:joints(uvec4), 7:weights, 8..11:instMat, 12:instColor
    // layoutMode === "v6":     0:pos, 1:nrm, 2:tan, 3:uv0, 4:uv1,   5:color, 6:joints(uvec4), 7:weights, 8..11:instMat, 12:instColor
    gl.bindVertexArray(vao);

    gl.bindBuffer(gl.ARRAY_BUFFER, bufs.posBuf);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);

    gl.bindBuffer(gl.ARRAY_BUFFER, bufs.normalBuf);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 0, 0);

    if (bufs.tangentBuf) {
      gl.bindBuffer(gl.ARRAY_BUFFER, bufs.tangentBuf);
      gl.enableVertexAttribArray(2);
      gl.vertexAttribPointer(2, 4, gl.FLOAT, false, 0, 0);
    } else {
      gl.disableVertexAttribArray(2);
      gl.vertexAttrib4f(2, 1, 0, 0, 1);
    }

    if (bufs.uv0Buf) {
      gl.bindBuffer(gl.ARRAY_BUFFER, bufs.uv0Buf);
      gl.enableVertexAttribArray(3);
      gl.vertexAttribPointer(3, 2, gl.FLOAT, false, 0, 0);
    } else {
      gl.disableVertexAttribArray(3);
      gl.vertexAttrib2f(3, 0, 0);
    }

    const colorLoc = layoutMode === "v6" ? 5 : 4;
    const uv1Loc = layoutMode === "v6" ? 4 : 5;

    if (bufs.colorBuf) {
      gl.bindBuffer(gl.ARRAY_BUFFER, bufs.colorBuf);
      gl.enableVertexAttribArray(colorLoc);
      gl.vertexAttribPointer(colorLoc, 4, gl.FLOAT, false, 0, 0);
    } else {
      gl.disableVertexAttribArray(colorLoc);
      gl.vertexAttrib4f(colorLoc, 1, 1, 1, 1);
    }

    if (bufs.uv1Buf) {
      gl.bindBuffer(gl.ARRAY_BUFFER, bufs.uv1Buf);
      gl.enableVertexAttribArray(uv1Loc);
      gl.vertexAttribPointer(uv1Loc, 2, gl.FLOAT, false, 0, 0);
    } else {
      gl.disableVertexAttribArray(uv1Loc);
      gl.vertexAttrib2f(uv1Loc, 0, 0);
    }

    bindJointsAndWeights(gl, bufs.jointsBuf, bufs.weightsBuf);
    bindInstancingAttributes(gl, bufs.instanceMatrixBuf, bufs.instanceColorBuf);

    if (bufs.indexBuf) {
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, bufs.indexBuf);
    }
  }

  const meshes = parsed.meshes.map((mesh) => {
    const instGpu = meshInstanceGpuMap.get(mesh.index) || null;
    const primitives = mesh.primitives.map((prim) => {
      const posBuf = createStaticVbo(prim.positions);
      const normalBuf = createStaticVbo(prim.normals);
      const tangentBuf = prim.hasTangent && prim.tangents ? createStaticVbo(prim.tangents) : null;
      const uv0Buf = prim.hasTexCoord && prim.texCoords ? createStaticVbo(prim.texCoords) : null;
      const colorBuf = prim.hasColor && prim.colors ? createStaticVbo(prim.colors) : null;
      const uv1Buf = prim.hasTexCoord1 && prim.texCoords1 ? createStaticVbo(prim.texCoords1) : null;
      const jointsBuf = prim.joints0 ? createStaticVbo(prim.joints0) : null;
      const weightsBuf = prim.weights0 ? createStaticVbo(prim.weights0) : null;

      let indexBuf = null;
      if (prim.indexed && prim.indices) {
        indexBuf = gl.createBuffer();
        ownedBuffers.push(indexBuf);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, indexBuf);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, prim.indices, gl.STATIC_DRAW);
      }

      const instanceCount = instGpu ? instGpu.instanceCount : 0;
      const instanceMatrixBuf = instGpu ? instGpu.instanceMatrixBuf : null;
      const instanceColorBuf = instGpu ? instGpu.instanceColorBuf : null;

      const bufs = {
        posBuf,
        normalBuf,
        tangentBuf,
        uv0Buf,
        uv1Buf,
        colorBuf,
        jointsBuf,
        weightsBuf,
        indexBuf,
        instanceMatrixBuf,
        instanceColorBuf,
      };

      const vao = gl.createVertexArray();
      ownedVaos.push(vao);
      configureVao(vao, bufs, "legacy");

      const v6Vao = gl.createVertexArray();
      ownedVaos.push(v6Vao);
      configureVao(v6Vao, bufs, "v6");

      gl.bindVertexArray(null);
      gl.bindBuffer(gl.ARRAY_BUFFER, null);

      const { morphTex, morphCount, morphTexWidth, morphTexHeight } = uploadMorphDeltaTexture(
        gl,
        prim,
        ownedTextures,
      );

      const material =
        prim.materialIndex >= 0 && materials[prim.materialIndex]
          ? materials[prim.materialIndex]
          : defaultMaterial;

      return {
        vao,
        v6Vao,
        posBuf,
        normalBuf,
        tangentBuf,
        uv0Buf,
        uv1Buf,
        colorBuf,
        jointsBuf,
        weightsBuf,
        indexBuf,
        morphTex,
        morphCount,
        morphTexWidth,
        morphTexHeight,
        instanceCount,
        instanceMatrixBuf,
        instanceColorBuf,
        mode: prim.mode,
        indexed: prim.indexed,
        count: prim.count,
        indexType: prim.indexType,
        vertexCount: prim.vertexCount,
        triangleCount: prim.triangleCount,
        hasTangent: prim.hasTangent,
        hasTexCoord: prim.hasTexCoord,
        hasTexCoord1: prim.hasTexCoord1,
        hasColor: prim.hasColor,
        hasSkinning: prim.hasSkinning,
        morphTargets: prim.morphTargets,
        materialIndex: prim.materialIndex,
        material,
        aabb: prim.aabb,
        bounds: prim.bounds,
      };
    });

    return {
      index: mesh.index,
      name: mesh.name,
      weights: mesh.weights,
      primitives,
      aabb: mesh.aabb,
      bounds: mesh.bounds,
    };
  });

  return {
    name: fileName,
    canonicalDigest: parsed.canonicalDigest,
    artifactDigest: parsed.artifactDigest,
    admission: parsed.admission,
    decoded: parsed.decoded,
    meshes,
    materials,
    defaultMaterial,
    nodes: nodesWithGpuInstancing,
    rootNodes: parsed.rootNodes,
    nodeByName: new Map(nodesWithGpuInstancing.map((n) => [n.name, n])),
    images: parsed.images,
    textures: parsed.textures,
    samplers: parsed.samplers,
    skins: parsed.skins,
    animations: parsed.animations,
    morphTargets: parsed.morphTargets,
    punctualLights: parsed.punctualLights,
    meshInstancing: uploadedMeshInstancing,
    quantized: parsed.quantized,
    meshoptDecoded: parsed.meshoptDecoded,
    meshoptBufferViews: parsed.meshoptBufferViews,
    aabb: parsed.aabb,
    bounds: parsed.bounds,
    textureCount: ownedTextures.length,
    _ownedVaos: ownedVaos,
    _ownedBuffers: ownedBuffers,
    _ownedTextures: ownedTextures,
  };
}

/**
 * Admit, decode (via MoonBit canonical decoder), and upload a binary `.glb` payload to WebGL2.
 * Runs MoonBit unified decoding (`admitAndParseGlb`) BEFORE touching `gl`, guaranteeing
 * zero GPU calls and zero scene mutations on any refusal (`GlbAdmissionError.gpuCallsIssued === 0`).
 */
export async function parseAndUploadGlb(gl, inputBytes, fileName = "model.glb", opts = {}) {
  const parsed = admitAndParseGlb(inputBytes, { ...opts, fileName });
  return uploadAdmittedGltfModel(gl, parsed, fileName, opts);
}

export function disposeGlbModel(gl, model) {
  if (!model) return;
  for (const vao of model._ownedVaos || []) gl.deleteVertexArray(vao);
  for (const buf of model._ownedBuffers || []) gl.deleteBuffer(buf);
  for (const tex of model._ownedTextures || []) gl.deleteTexture(tex);
  model._ownedVaos = [];
  model._ownedBuffers = [];
  model._ownedTextures = [];
}
