// Zero-dependency glTF 2.0 (.glb / .gltf) MoonBit-admitted parser & WebGL2 uploader for JenevelleRuntime.
// Works identically under strict CSP (`img-src 'self'`) and offline `file://` (no fetch, no eval).
// Routes all binary GLB and text glTF admission through the compiled MoonBit v4_gltf unified decoder
// BEFORE any GPU allocation, texture upload, or scene mutation.

import {
  mat4FromTRS,
  mat4Identity,
  mat4Multiply,
  mat4RotateX,
  mat4RotateY,
  mat4RotateZ,
} from "./math.mjs";
import { admitGlbAsset, admitGltfAsset } from "./moonbit-bridge.mjs";

const GLB_MAGIC = 0x46546c67; // "glTF"
const CHUNK_JSON = 0x4e4f534a; // "JSON"
const CHUNK_BIN = 0x004e4942; // "BIN\0"

const COMP_BYTE = 5120;
const COMP_UBYTE = 5121;
const COMP_SHORT = 5122;
const COMP_USHORT = 5123;
const COMP_UINT = 5125;
const COMP_FLOAT = 5126;

const TYPE_COMPONENTS = {
  SCALAR: 1,
  VEC2: 2,
  VEC3: 3,
  VEC4: 4,
  MAT2: 4,
  MAT3: 9,
  MAT4: 16,
};

const COMP_BYTE_SIZE = {
  [COMP_BYTE]: 1,
  [COMP_UBYTE]: 1,
  [COMP_SHORT]: 2,
  [COMP_USHORT]: 2,
  [COMP_UINT]: 4,
  [COMP_FLOAT]: 4,
};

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
            (res && (res.error || res.reason)) ||
            "MoonBit unified glTF admission refused payload",
          offendingSubject: fileName,
          recoveryAction: "Retain active scene without issuing GPU calls",
        };
  const code =
    refusal.requirementId ||
    refusal.code ||
    (res && res.code) ||
    "GLB_ADMISSION_REFUSED";
  const detail = refusal.reason || refusal.error || code;
  throw new GlbAdmissionError(`glTF admission refused (${fileName}): ${detail}`, {
    code,
    refusal,
    fileName,
  });
}

function readComponent(dv, offset, componentType, normalized) {
  switch (componentType) {
    case COMP_FLOAT:
      return dv.getFloat32(offset, true);
    case COMP_UBYTE: {
      const v = dv.getUint8(offset);
      return normalized ? v / 255.0 : v;
    }
    case COMP_BYTE: {
      const v = dv.getInt8(offset);
      return normalized ? Math.max(v / 127.0, -1.0) : v;
    }
    case COMP_USHORT: {
      const v = dv.getUint16(offset, true);
      return normalized ? v / 65535.0 : v;
    }
    case COMP_SHORT: {
      const v = dv.getInt16(offset, true);
      return normalized ? Math.max(v / 32767.0, -1.0) : v;
    }
    case COMP_UINT:
      return dv.getUint32(offset, true);
    default:
      throw new Error(`Unsupported glTF componentType: ${componentType}`);
  }
}

function resolveBufferViewSlice(gltf, binBytes, bvIndex) {
  const bv = gltf.bufferViews && gltf.bufferViews[bvIndex];
  if (!bv) return { bytes: null, byteOffset: 0, byteLength: 0, meshoptFallbackOmitted: false };
  const off = bv.byteOffset || 0;
  const len = bv.byteLength || 0;
  if (binBytes && off + len <= binBytes.byteLength) {
    return { bytes: binBytes, byteOffset: off, byteLength: len, meshoptFallbackOmitted: false };
  }
  const meshoptExt = bv.extensions && bv.extensions.EXT_meshopt_compression;
  if (meshoptExt) {
    const syntheticLen = Math.max(len, (meshoptExt.count || 0) * (meshoptExt.byteStride || 1));
    return {
      bytes: new Uint8Array(syntheticLen),
      byteOffset: 0,
      byteLength: syntheticLen,
      meshoptFallbackOmitted: true,
    };
  }
  throw new GlbAdmissionError(
    `BufferView ${bvIndex} out of bounds (${off}+${len} > ${binBytes ? binBytes.byteLength : 0})`,
    {
      code: "SWB6-073",
      refusal: {
        requirementId: "SWB6-073",
        verdict: "failed",
        reason: `BufferView ${bvIndex} exceeds available binary buffer length`,
        offendingSubject: `bufferViews[${bvIndex}]`,
      },
    },
  );
}

function readAccessorFloat32(gltf, binBytes, accessorIndex, forceNormalized = false) {
  const acc = gltf.accessors && gltf.accessors[accessorIndex];
  if (!acc) throw new Error(`Missing glTF accessor ${accessorIndex}`);
  const numComp = TYPE_COMPONENTS[acc.type];
  if (!numComp) throw new Error(`Unsupported glTF accessor type: ${acc.type}`);
  const count = acc.count || 0;
  const out = new Float32Array(count * numComp);
  const compSize = COMP_BYTE_SIZE[acc.componentType];
  const normalized = Boolean(acc.normalized) || forceNormalized;

  if (acc.bufferView !== undefined) {
    const bv = gltf.bufferViews[acc.bufferView];
    const sliceInfo = resolveBufferViewSlice(gltf, binBytes, acc.bufferView);
    const srcBytes = sliceInfo.bytes;
    const baseOffset = sliceInfo.byteOffset + (acc.byteOffset || 0);
    const elemBytes = compSize * numComp;
    const stride = bv.byteStride || elemBytes;
    const dv = new DataView(srcBytes.buffer, srcBytes.byteOffset, srcBytes.byteLength);

    if (acc.componentType === COMP_FLOAT && stride === elemBytes) {
      if ((srcBytes.byteOffset + baseOffset) % 4 === 0) {
        out.set(
          new Float32Array(
            srcBytes.buffer,
            srcBytes.byteOffset + baseOffset,
            count * numComp,
          ),
        );
      } else {
        for (let i = 0; i < count * numComp; i += 1) {
          out[i] = dv.getFloat32(baseOffset + i * 4, true);
        }
      }
    } else {
      for (let i = 0; i < count; i += 1) {
        const rowOff = baseOffset + i * stride;
        const dst = i * numComp;
        for (let c = 0; c < numComp; c += 1) {
          out[dst + c] = readComponent(
            dv,
            rowOff + c * compSize,
            acc.componentType,
            normalized,
          );
        }
      }
    }
  }

  // Apply glTF sparse accessor overrides when present.
  if (acc.sparse) {
    const sp = acc.sparse;
    const spCount = sp.count || 0;
    const idxSlice = resolveBufferViewSlice(gltf, binBytes, sp.indices.bufferView);
    const idxOff = idxSlice.byteOffset + (sp.indices.byteOffset || 0);
    const idxCompSize = COMP_BYTE_SIZE[sp.indices.componentType];
    const valSlice = resolveBufferViewSlice(gltf, binBytes, sp.values.bufferView);
    const valOff = valSlice.byteOffset + (sp.values.byteOffset || 0);
    const idxDv = new DataView(
      idxSlice.bytes.buffer,
      idxSlice.bytes.byteOffset,
      idxSlice.bytes.byteLength,
    );
    const valDv = new DataView(
      valSlice.bytes.buffer,
      valSlice.bytes.byteOffset,
      valSlice.bytes.byteLength,
    );
    for (let i = 0; i < spCount; i += 1) {
      const idx = readComponent(
        idxDv,
        idxOff + i * idxCompSize,
        sp.indices.componentType,
        false,
      );
      const dst = idx * numComp;
      const srcOff = valOff + i * numComp * compSize;
      for (let c = 0; c < numComp; c += 1) {
        out[dst + c] = readComponent(
          valDv,
          srcOff + c * compSize,
          acc.componentType,
          normalized,
        );
      }
    }
  }

  return { data: out, count, numComp, accessor: acc };
}

function readIndices(gltf, binBytes, accessorIndex) {
  const acc = gltf.accessors && gltf.accessors[accessorIndex];
  if (!acc) throw new Error(`Missing index accessor ${accessorIndex}`);
  const count = acc.count || 0;
  const bv = gltf.bufferViews[acc.bufferView];
  const sliceInfo = resolveBufferViewSlice(gltf, binBytes, acc.bufferView);
  const srcBytes = sliceInfo.bytes;
  const baseOffset = sliceInfo.byteOffset + (acc.byteOffset || 0);
  const dv = new DataView(srcBytes.buffer, srcBytes.byteOffset, srcBytes.byteLength);

  if (acc.componentType === COMP_UINT) {
    const out = new Uint32Array(count);
    const stride = bv.byteStride || 4;
    for (let i = 0; i < count; i += 1) {
      out[i] = dv.getUint32(baseOffset + i * stride, true);
    }
    return { data: out, glType: 5125, count }; // gl.UNSIGNED_INT
  }
  const out = new Uint16Array(count);
  if (acc.componentType === COMP_USHORT) {
    const stride = bv.byteStride || 2;
    for (let i = 0; i < count; i += 1) {
      out[i] = dv.getUint16(baseOffset + i * stride, true);
    }
  } else if (acc.componentType === COMP_UBYTE) {
    const stride = bv.byteStride || 1;
    for (let i = 0; i < count; i += 1) {
      out[i] = dv.getUint8(baseOffset + i * stride);
    }
  } else {
    throw new Error(`Unsupported glTF index componentType: ${acc.componentType}`);
  }
  return { data: out, glType: 5123, count }; // gl.UNSIGNED_SHORT
}

function computeNormals(positions, indices) {
  const vertCount = (positions.length / 3) | 0;
  const normals = new Float32Array(positions.length);
  const triCount = indices ? (indices.length / 3) | 0 : (vertCount / 3) | 0;

  for (let t = 0; t < triCount; t += 1) {
    const i0 = indices ? indices[t * 3] : t * 3;
    const i1 = indices ? indices[t * 3 + 1] : t * 3 + 1;
    const i2 = indices ? indices[t * 3 + 2] : t * 3 + 2;

    const p0x = positions[i0 * 3],
      p0y = positions[i0 * 3 + 1],
      p0z = positions[i0 * 3 + 2];
    const p1x = positions[i1 * 3],
      p1y = positions[i1 * 3 + 1],
      p1z = positions[i1 * 3 + 2];
    const p2x = positions[i2 * 3],
      p2y = positions[i2 * 3 + 1],
      p2z = positions[i2 * 3 + 2];

    const e1x = p1x - p0x,
      e1y = p1y - p0y,
      e1z = p1z - p0z;
    const e2x = p2x - p0x,
      e2y = p2y - p0y,
      e2z = p2z - p0z;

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

function decodeBase64DataUri(uri) {
  const comma = uri.indexOf(",");
  if (comma < 0) return null;
  const header = uri.slice(5, comma);
  const mime = header.split(";")[0] || "image/png";
  const b64 = uri.slice(comma + 1);
  let bytes;
  if (typeof atob === "function") {
    const binStr = atob(b64);
    bytes = new Uint8Array(binStr.length);
    for (let i = 0; i < binStr.length; i += 1) {
      bytes[i] = binStr.charCodeAt(i);
    }
  } else if (typeof Buffer !== "undefined") {
    const buf = Buffer.from(b64, "base64");
    bytes = new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
  } else {
    return null;
  }
  return { bytes, mime };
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
 * Resolve WebP / AVIF / BasisU extension source vs fallback raster source for a glTF texture.
 * @param {object} gltf
 * @param {object} gltfTex
 * @param {{ supportedImageFormats?: { webp?: boolean, avif?: boolean, basisu?: boolean } }} opts
 */
export function selectTextureImageSource(gltf, gltfTex, opts = {}) {
  if (!gltfTex) {
    return {
      sourceIndex: -1,
      fallbackSourceIndex: -1,
      format: "unknown",
      mimeType: "",
      usedExtension: null,
    };
  }
  const exts = gltfTex.extensions || {};
  const supported = opts.supportedImageFormats || {};
  const allowAvif = supported.avif === true;
  const allowWebp = supported.webp !== false;
  const allowBasisu = supported.basisu === true;

  const avifSrc =
    exts.EXT_texture_avif && exts.EXT_texture_avif.source !== undefined
      ? exts.EXT_texture_avif.source
      : undefined;
  const webpSrc =
    exts.EXT_texture_webp && exts.EXT_texture_webp.source !== undefined
      ? exts.EXT_texture_webp.source
      : undefined;
  const basisuSrc =
    exts.KHR_texture_basisu && exts.KHR_texture_basisu.source !== undefined
      ? exts.KHR_texture_basisu.source
      : undefined;
  const fallbackSourceIndex = gltfTex.source !== undefined ? gltfTex.source : -1;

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

  const img =
    sourceIndex >= 0 && gltf.images && gltf.images[sourceIndex]
      ? gltf.images[sourceIndex]
      : null;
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

function extractTextureTransform(texInfo) {
  const baseTexCoord = texInfo && texInfo.texCoord !== undefined ? texInfo.texCoord | 0 : 0;
  const ext = texInfo && texInfo.extensions && texInfo.extensions.KHR_texture_transform;
  if (!ext) {
    const t = { offset: [0, 0], scale: [1, 1], rotation: 0, texCoord: baseTexCoord };
    t.matrix = computeUvTransformMatrix3(t);
    return t;
  }
  const effectiveTexCoord = ext.texCoord !== undefined ? ext.texCoord | 0 : baseTexCoord;
  const t = {
    offset: ext.offset ? [ext.offset[0] || 0, ext.offset[1] || 0] : [0, 0],
    scale: ext.scale ? [ext.scale[0] ?? 1, ext.scale[1] ?? 1] : [1, 1],
    rotation: ext.rotation || 0,
    texCoord: effectiveTexCoord,
  };
  t.matrix = computeUvTransformMatrix3(t);
  return t;
}

function extractImageDescriptor(gltf, binBytes, img, idx) {
  let slice = null;
  let mime = (img && img.mimeType) || "";
  let byteOffset = 0;
  let byteLength = 0;

  if (img && img.bufferView !== undefined) {
    const bv = gltf.bufferViews && gltf.bufferViews[img.bufferView];
    if (bv && binBytes && (bv.byteOffset || 0) + (bv.byteLength || 0) <= binBytes.byteLength) {
      byteOffset = bv.byteOffset || 0;
      byteLength = bv.byteLength || 0;
      slice = binBytes.subarray(byteOffset, byteOffset + byteLength);
      if (!mime) mime = inferImageMime(slice);
    }
  } else if (img && typeof img.uri === "string" && img.uri.startsWith("data:")) {
    const decoded = decodeBase64DataUri(img.uri);
    if (decoded) {
      slice = decoded.bytes;
      byteLength = slice.byteLength;
      mime = mime || decoded.mime || inferImageMime(slice);
    }
  }

  return {
    index: idx,
    name: (img && img.name) || `image_${idx}`,
    mimeType: mime || "image/png",
    format: formatFromMime(mime || "image/png"),
    bufferView: img && img.bufferView !== undefined ? img.bufferView : -1,
    byteOffset,
    byteLength,
    uri: img && typeof img.uri === "string" ? img.uri : null,
    data: slice,
  };
}

async function decodeEmbeddedImageBitmapFromDescriptor(imgDesc) {
  if (!imgDesc || !imgDesc.data) return null;
  if (imgDesc.format === "basisu") {
    // Compressed KTX2/BasisU images require transcoding rather than createImageBitmap.
    return null;
  }
  const blob = new Blob([imgDesc.data], { type: imgDesc.mimeType || "image/png" });
  if (typeof createImageBitmap !== "function") {
    throw new Error("createImageBitmap is required for strict-CSP embedded glTF texture decode");
  }
  // Preserve exact channel values (no premultiply or color-space mutation before GPU upload).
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

  const wrapS = (sampler && sampler.wrapS) || gl.REPEAT;
  const wrapT = (sampler && sampler.wrapT) || gl.REPEAT;
  const magFilter = (sampler && sampler.magFilter) || gl.LINEAR;
  const minFilter = (sampler && sampler.minFilter) || gl.LINEAR_MIPMAP_LINEAR;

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

function computeLocalNodeMatrix(node) {
  if (Array.isArray(node.matrix) && node.matrix.length === 16) {
    return new Float32Array(node.matrix);
  }
  return mat4FromTRS(
    node.translation || [0, 0, 0],
    node.rotation || [0, 0, 0, 1],
    node.scale || [1, 1, 1],
  );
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

function buildMaterialRecord(mat, idx, admittedMat, resolveSlotFn) {
  const pbr = mat.pbrMetallicRoughness || {};
  const exts = mat.extensions || {};
  const emissiveExt = exts.KHR_materials_emissive_strength || null;
  const clearcoatExt = exts.KHR_materials_clearcoat || null;
  const transmissionExt = exts.KHR_materials_transmission || null;
  const volumeExt = exts.KHR_materials_volume || null;
  const iorExt = exts.KHR_materials_ior || null;
  const sheenExt = exts.KHR_materials_sheen || null;
  const specularExt = exts.KHR_materials_specular || null;
  const unlit = Boolean((admittedMat && admittedMat.unlit) || exts.KHR_materials_unlit);

  const uvSetCollector = new Set();
  function resolveTracked(texInfo, isSrgb) {
    const slot = resolveSlotFn(texInfo, isSrgb);
    if (slot) uvSetCollector.add(slot.uvSet);
    return slot;
  }

  const baseColorFactor = pbr.baseColorFactor
    ? [
        pbr.baseColorFactor[0] ?? 1,
        pbr.baseColorFactor[1] ?? 1,
        pbr.baseColorFactor[2] ?? 1,
        pbr.baseColorFactor[3] ?? 1,
      ]
    : [1, 1, 1, 1];
  const emissiveFactor = mat.emissiveFactor
    ? [
        mat.emissiveFactor[0] || 0,
        mat.emissiveFactor[1] || 0,
        mat.emissiveFactor[2] || 0,
      ]
    : [0, 0, 0];

  const baseColorTexture = resolveTracked(pbr.baseColorTexture, true);
  const metallicRoughnessTexture = resolveTracked(pbr.metallicRoughnessTexture, false);
  const normalTexture = resolveTracked(mat.normalTexture, false);
  const occlusionTexture = resolveTracked(mat.occlusionTexture, false);
  const emissiveTexture = resolveTracked(mat.emissiveTexture, true);

  const sheenColorFactor =
    sheenExt && Array.isArray(sheenExt.sheenColorFactor)
      ? [
          sheenExt.sheenColorFactor[0] ?? 0,
          sheenExt.sheenColorFactor[1] ?? 0,
          sheenExt.sheenColorFactor[2] ?? 0,
        ]
      : [0, 0, 0];
  const sheenRoughnessFactor =
    sheenExt && sheenExt.sheenRoughnessFactor !== undefined
      ? sheenExt.sheenRoughnessFactor
      : 0.0;
  const sheenColorTexture = sheenExt ? resolveTracked(sheenExt.sheenColorTexture, true) : null;
  const sheenRoughnessTexture = sheenExt
    ? resolveTracked(sheenExt.sheenRoughnessTexture, false)
    : null;
  const sheen =
    sheenExt || (admittedMat && admittedMat.hasSheen)
      ? {
          sheenColorFactor,
          sheenRoughnessFactor,
          sheenColorTexture,
          sheenRoughnessTexture,
        }
      : null;

  const specularFactor =
    specularExt && specularExt.specularFactor !== undefined
      ? specularExt.specularFactor
      : 1.0;
  const specularColorFactor =
    specularExt && Array.isArray(specularExt.specularColorFactor)
      ? [
          specularExt.specularColorFactor[0] ?? 1,
          specularExt.specularColorFactor[1] ?? 1,
          specularExt.specularColorFactor[2] ?? 1,
        ]
      : [1.0, 1.0, 1.0];
  const specularTexture = specularExt ? resolveTracked(specularExt.specularTexture, false) : null;
  const specularColorTexture = specularExt
    ? resolveTracked(specularExt.specularColorTexture, true)
    : null;
  const specular =
    specularExt || (admittedMat && admittedMat.hasSpecular)
      ? {
          specularFactor,
          specularColorFactor,
          specularTexture,
          specularColorTexture,
        }
      : null;

  const clearcoatFactor =
    clearcoatExt && clearcoatExt.clearcoatFactor !== undefined
      ? clearcoatExt.clearcoatFactor
      : 0.0;
  const clearcoatRoughnessFactor =
    clearcoatExt && clearcoatExt.clearcoatRoughnessFactor !== undefined
      ? clearcoatExt.clearcoatRoughnessFactor
      : 0.0;
  const clearcoatTexture = clearcoatExt
    ? resolveTracked(clearcoatExt.clearcoatTexture, false)
    : null;
  const clearcoatRoughnessTexture = clearcoatExt
    ? resolveTracked(clearcoatExt.clearcoatRoughnessTexture, false)
    : null;
  const clearcoatNormalTexture = clearcoatExt
    ? resolveTracked(clearcoatExt.clearcoatNormalTexture, false)
    : null;
  const clearcoatNormalScale =
    clearcoatExt &&
    clearcoatExt.clearcoatNormalTexture &&
    clearcoatExt.clearcoatNormalTexture.scale !== undefined
      ? clearcoatExt.clearcoatNormalTexture.scale
      : 1.0;
  const clearcoat =
    clearcoatExt || (admittedMat && admittedMat.hasClearcoat)
      ? {
          factor: clearcoatFactor,
          roughness: clearcoatRoughnessFactor,
          texture: clearcoatTexture,
          roughnessTexture: clearcoatRoughnessTexture,
          normalTexture: clearcoatNormalTexture,
          normalScale: clearcoatNormalScale,
        }
      : null;

  const transmissionFactor =
    transmissionExt && transmissionExt.transmissionFactor !== undefined
      ? transmissionExt.transmissionFactor
      : 0.0;
  const transmissionTexture = transmissionExt
    ? resolveTracked(transmissionExt.transmissionTexture, false)
    : null;
  const transmission =
    transmissionExt || (admittedMat && admittedMat.hasTransmission)
      ? {
          factor: transmissionFactor,
          texture: transmissionTexture,
        }
      : null;

  const thicknessFactor =
    volumeExt && volumeExt.thicknessFactor !== undefined ? volumeExt.thicknessFactor : 0.0;
  const thicknessTexture = volumeExt ? resolveTracked(volumeExt.thicknessTexture, false) : null;
  const attenuationDistance =
    volumeExt &&
    volumeExt.attenuationDistance !== undefined &&
    Number.isFinite(volumeExt.attenuationDistance) &&
    volumeExt.attenuationDistance > 0
      ? volumeExt.attenuationDistance
      : 1e6;
  const attenuationColor =
    volumeExt && Array.isArray(volumeExt.attenuationColor)
      ? [
          volumeExt.attenuationColor[0] ?? 1.0,
          volumeExt.attenuationColor[1] ?? 1.0,
          volumeExt.attenuationColor[2] ?? 1.0,
        ]
      : [1.0, 1.0, 1.0];
  const volume =
    volumeExt || (admittedMat && admittedMat.hasVolume)
      ? {
          thicknessFactor,
          thicknessTexture,
          attenuationDistance,
          attenuationColor,
        }
      : null;

  return {
    index: idx,
    name: mat.name || `material_${idx}`,
    baseColorFactor,
    metallicFactor: pbr.metallicFactor !== undefined ? pbr.metallicFactor : 1.0,
    roughnessFactor: pbr.roughnessFactor !== undefined ? pbr.roughnessFactor : 1.0,
    baseColorTexture,
    metallicRoughnessTexture,
    normalTexture,
    normalScale:
      mat.normalTexture && mat.normalTexture.scale !== undefined
        ? mat.normalTexture.scale
        : 1.0,
    occlusionTexture,
    occlusionStrength:
      mat.occlusionTexture && mat.occlusionTexture.strength !== undefined
        ? mat.occlusionTexture.strength
        : 1.0,
    emissiveFactor,
    emissiveTexture,
    emissiveStrength:
      emissiveExt && emissiveExt.emissiveStrength !== undefined
        ? emissiveExt.emissiveStrength
        : 1.0,
    unlit,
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
    ior: iorExt && iorExt.ior !== undefined ? iorExt.ior : 1.5,
    alphaMode: mat.alphaMode || "OPAQUE",
    alphaCutoff: mat.alphaCutoff !== undefined ? mat.alphaCutoff : 0.5,
    doubleSided: Boolean(mat.doubleSided),
    uvSetsUsed: Array.from(uvSetCollector).sort((a, b) => a - b),
  };
}

function parseSkins(gltf, binChunk) {
  return (gltf.skins || []).map((skin, idx) => {
    let inverseBindMatrices = null;
    if (skin.inverseBindMatrices !== undefined) {
      inverseBindMatrices = readAccessorFloat32(
        gltf,
        binChunk,
        skin.inverseBindMatrices,
        false,
      ).data;
    }
    return {
      index: idx,
      name: skin.name || `skin_${idx}`,
      joints: Array.isArray(skin.joints) ? skin.joints.slice() : [],
      skeleton: skin.skeleton !== undefined ? skin.skeleton : -1,
      inverseBindMatrices,
    };
  });
}

function parseAnimations(gltf, binChunk, admittedAnims = []) {
  return (gltf.animations || []).map((anim, idx) => {
    const admitted = admittedAnims[idx] || null;
    const samplers = (anim.samplers || []).map((smp, sIdx) => {
      const inputAcc =
        smp.input !== undefined ? readAccessorFloat32(gltf, binChunk, smp.input, false) : null;
      const outputAcc =
        smp.output !== undefined ? readAccessorFloat32(gltf, binChunk, smp.output, false) : null;
      return {
        index: sIdx,
        interpolation: smp.interpolation || "LINEAR",
        input: inputAcc ? inputAcc.data : new Float32Array(0),
        output: outputAcc ? outputAcc.data : new Float32Array(0),
        outputComponents: outputAcc ? outputAcc.numComp : 0,
      };
    });
    const channels = (anim.channels || []).map((ch) => ({
      sampler: ch.sampler,
      targetNode: ch.target && ch.target.node !== undefined ? ch.target.node : -1,
      targetPath: (ch.target && ch.target.path) || "",
    }));
    let durationSec = admitted && Number.isFinite(admitted.durationSec) ? admitted.durationSec : 0;
    if (durationSec === 0) {
      for (const s of samplers) {
        if (s.input.length > 0) {
          const last = s.input[s.input.length - 1];
          if (last > durationSec) durationSec = last;
        }
      }
    }
    return {
      index: idx,
      name: anim.name || (admitted && admitted.clipId) || `animation_${idx}`,
      durationSec,
      channels,
      samplers,
    };
  });
}

function parsePunctualLights(gltf, admissionLights = []) {
  const khrLights =
    (gltf.extensions &&
      gltf.extensions.KHR_lights_punctual &&
      gltf.extensions.KHR_lights_punctual.lights) ||
    [];
  const nodeBindings = new Map();
  (gltf.nodes || []).forEach((n, nodeIdx) => {
    const lIdx = n.extensions && n.extensions.KHR_lights_punctual && n.extensions.KHR_lights_punctual.light;
    if (lIdx !== undefined) {
      const list = nodeBindings.get(lIdx) || [];
      list.push(nodeIdx);
      nodeBindings.set(lIdx, list);
    }
  });
  const count = Math.max(khrLights.length, admissionLights.length);
  const out = [];
  for (let i = 0; i < count; i += 1) {
    const raw = khrLights[i] || {};
    const adm = admissionLights[i] || {};
    const spot = raw.spot || {};
    out.push({
      index: i,
      name: raw.name || adm.name || `light_${i}`,
      type: raw.type || adm.type || "point",
      color: raw.color
        ? [raw.color[0] ?? 1, raw.color[1] ?? 1, raw.color[2] ?? 1]
        : adm.color || [1, 1, 1],
      intensity: raw.intensity !== undefined ? raw.intensity : adm.intensity ?? 1.0,
      range: raw.range !== undefined ? raw.range : adm.range ?? null,
      innerConeAngle:
        spot.innerConeAngle !== undefined ? spot.innerConeAngle : adm.innerConeAngle ?? 0.0,
      outerConeAngle:
        spot.outerConeAngle !== undefined
          ? spot.outerConeAngle
          : adm.outerConeAngle ?? Math.PI * 0.25,
      nodeIndices: nodeBindings.get(i) || [],
    });
  }
  return out;
}

function parseNodeInstancing(gltf, binChunk, node, nodeIndex) {
  const ext = node.extensions && node.extensions.EXT_mesh_gpu_instancing;
  if (!ext || !ext.attributes) return null;
  const attrs = ext.attributes;
  const translations =
    attrs.TRANSLATION !== undefined
      ? readAccessorFloat32(gltf, binChunk, attrs.TRANSLATION, false)
      : null;
  const rotations =
    attrs.ROTATION !== undefined
      ? readAccessorFloat32(gltf, binChunk, attrs.ROTATION, false)
      : null;
  const scales =
    attrs.SCALE !== undefined
      ? readAccessorFloat32(gltf, binChunk, attrs.SCALE, false)
      : null;
  const count =
    (translations && translations.count) ||
    (rotations && rotations.count) ||
    (scales && scales.count) ||
    0;
  return {
    nodeIndex,
    meshIndex: node.mesh !== undefined ? node.mesh : -1,
    instanceCount: count,
    translations: translations ? translations.data : null,
    rotations: rotations ? rotations.data : null,
    scales: scales ? scales.data : null,
    attributeNames: Object.keys(attrs),
  };
}

function unpackGlbChunks(bytes, fileName) {
  if (bytes.byteLength < 20) {
    throw new GlbAdmissionError(
      `Invalid GLB (${fileName}): buffer shorter than 20-byte header`,
      { code: "GLB_TRUNCATED_HEADER", fileName },
    );
  }
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = dv.getUint32(0, true);
  const version = dv.getUint32(4, true);
  const declaredLen = dv.getUint32(8, true);
  if (magic !== GLB_MAGIC) {
    throw new GlbAdmissionError(
      `Invalid GLB (${fileName}): bad magic 0x${magic.toString(16)}`,
      { code: "GLB_BAD_MAGIC", fileName },
    );
  }
  if (version !== 2) {
    throw new GlbAdmissionError(
      `Unsupported GLB version (${fileName}): ${version}`,
      { code: "GLB_UNSUPPORTED_VERSION", fileName },
    );
  }
  const totalLen = Math.min(declaredLen, bytes.byteLength);
  let jsonChunk = null;
  let binChunk = new Uint8Array(0);
  let offset = 12;
  while (offset + 8 <= totalLen) {
    const chunkLen = dv.getUint32(offset, true);
    const chunkType = dv.getUint32(offset + 4, true);
    const dataStart = offset + 8;
    const dataEnd = Math.min(dataStart + chunkLen, totalLen);
    if (chunkType === CHUNK_JSON && !jsonChunk) {
      const jsonSlice = bytes.subarray(dataStart, dataEnd);
      jsonChunk = JSON.parse(new TextDecoder("utf-8").decode(jsonSlice));
    } else if (chunkType === CHUNK_BIN && binChunk.byteLength === 0) {
      binChunk = bytes.subarray(dataStart, dataEnd);
    }
    offset = dataStart + chunkLen;
  }
  if (!jsonChunk) {
    throw new GlbAdmissionError(`Invalid GLB (${fileName}): missing JSON chunk`, {
      code: "GLB_MISSING_JSON_CHUNK",
      fileName,
    });
  }
  return { gltf: jsonChunk, binChunk };
}

function parseAdmittedGltfCore(gltf, binChunk, admission, opts = {}) {
  const fileName = opts.fileName || "model.glb";
  const images = (gltf.images || []).map((img, idx) =>
    extractImageDescriptor(gltf, binChunk, img, idx),
  );
  const textures = (gltf.textures || []).map((tex, idx) => {
    const sel = selectTextureImageSource(gltf, tex, opts);
    const imgDesc = sel.sourceIndex >= 0 ? images[sel.sourceIndex] || null : null;
    const mimeType = (imgDesc && imgDesc.mimeType) || sel.mimeType;
    return {
      index: idx,
      name: tex.name || `texture_${idx}`,
      sampler: tex.sampler !== undefined ? tex.sampler : -1,
      source: tex.source !== undefined ? tex.source : -1,
      selectedSource: sel.sourceIndex,
      fallbackSource: sel.fallbackSourceIndex,
      format: imgDesc ? imgDesc.format : sel.format,
      mimeType,
      usedExtension: sel.usedExtension,
    };
  });

  function resolveCpuTextureSlot(texInfo, isSrgb) {
    if (!texInfo || texInfo.index === undefined) return null;
    const transform = extractTextureTransform(texInfo);
    const texDesc = textures[texInfo.index] || null;
    return {
      index: texInfo.index,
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

  const admittedMaterials = Array.isArray(admission.materials) ? admission.materials : [];
  const materials = (gltf.materials || []).map((mat, idx) =>
    buildMaterialRecord(mat, idx, admittedMaterials[idx] || null, resolveCpuTextureSlot),
  );
  const defaultMaterial = buildDefaultMaterial();

  const extUsed = Array.isArray(gltf.extensionsUsed) ? gltf.extensionsUsed : [];
  const extReq = Array.isArray(gltf.extensionsRequired) ? gltf.extensionsRequired : [];
  let quantized =
    extUsed.includes("KHR_mesh_quantization") || extReq.includes("KHR_mesh_quantization");
  const meshoptBufferViews = [];
  (gltf.bufferViews || []).forEach((bv, bvIdx) => {
    if (bv && bv.extensions && bv.extensions.EXT_meshopt_compression) {
      const m = bv.extensions.EXT_meshopt_compression;
      meshoptBufferViews.push({
        bufferViewIndex: bvIdx,
        mode: m.mode || "ATTRIBUTES",
        filter: m.filter || "NONE",
        count: m.count || 0,
        byteStride: m.byteStride || 0,
      });
    }
  });
  const meshoptDecoded = Boolean(
    admission.ok &&
      (extUsed.includes("EXT_meshopt_compression") ||
        extReq.includes("EXT_meshopt_compression") ||
        meshoptBufferViews.length > 0),
  );

  const morphTargets = [];
  const meshes = (gltf.meshes || []).map((mesh, meshIdx) => {
    const meshAabb = emptyAabb();
    const defaultWeights = Array.isArray(mesh.weights) ? mesh.weights.slice() : [];
    const primitives = (mesh.primitives || []).map((prim, primIdx) => {
      const attrs = prim.attributes || {};
      if (attrs.POSITION === undefined) {
        throw new Error(`glTF mesh ${meshIdx} primitive missing POSITION attribute`);
      }

      const posMeta = gltf.accessors[attrs.POSITION];
      if (posMeta && posMeta.componentType !== COMP_FLOAT) {
        quantized = true;
      }
      const posAcc = readAccessorFloat32(gltf, binChunk, attrs.POSITION, false);
      const positions = posAcc.data;
      const vertCount = posAcc.count;

      const primAabb = emptyAabb();
      for (let i = 0; i < vertCount; i += 1) {
        expandAabbByPoint(
          primAabb,
          positions[i * 3],
          positions[i * 3 + 1],
          positions[i * 3 + 2],
        );
      }
      expandAabbByPoint(meshAabb, primAabb.min[0], primAabb.min[1], primAabb.min[2]);
      expandAabbByPoint(meshAabb, primAabb.max[0], primAabb.max[1], primAabb.max[2]);

      let indexInfo = null;
      if (prim.indices !== undefined) {
        indexInfo = readIndices(gltf, binChunk, prim.indices);
      }

      const normals =
        attrs.NORMAL !== undefined
          ? readAccessorFloat32(gltf, binChunk, attrs.NORMAL, false).data
          : computeNormals(positions, indexInfo ? indexInfo.data : null);

      const hasTangent = attrs.TANGENT !== undefined;
      const tangents = hasTangent
        ? readAccessorFloat32(gltf, binChunk, attrs.TANGENT, false).data
        : null;

      const hasTexCoord = attrs.TEXCOORD_0 !== undefined;
      const texCoords = hasTexCoord
        ? readAccessorFloat32(gltf, binChunk, attrs.TEXCOORD_0, false).data
        : null;

      const hasTexCoord1 = attrs.TEXCOORD_1 !== undefined;
      const texCoords1 = hasTexCoord1
        ? readAccessorFloat32(gltf, binChunk, attrs.TEXCOORD_1, false).data
        : null;

      const hasJoints = attrs.JOINTS_0 !== undefined;
      const joints = hasJoints
        ? readAccessorFloat32(gltf, binChunk, attrs.JOINTS_0, false).data
        : null;
      const hasWeights = attrs.WEIGHTS_0 !== undefined;
      const weights = hasWeights
        ? readAccessorFloat32(gltf, binChunk, attrs.WEIGHTS_0, false).data
        : null;

      const hasColor = attrs.COLOR_0 !== undefined;
      let colors = null;
      if (hasColor) {
        const colAcc = gltf.accessors[attrs.COLOR_0];
        const forceNorm =
          colAcc.componentType === COMP_UBYTE || colAcc.componentType === COMP_USHORT;
        const rawCol = readAccessorFloat32(gltf, binChunk, attrs.COLOR_0, forceNorm);
        if (rawCol.numComp === 4) {
          colors = rawCol.data;
        } else {
          colors = new Float32Array(vertCount * 4);
          for (let i = 0; i < vertCount; i += 1) {
            colors[i * 4] = rawCol.data[i * 3];
            colors[i * 4 + 1] = rawCol.data[i * 3 + 1];
            colors[i * 4 + 2] = rawCol.data[i * 3 + 2];
            colors[i * 4 + 3] = 1.0;
          }
        }
      }

      const primTargets = (prim.targets || []).map((tgt, tIdx) => ({
        index: tIdx,
        position:
          tgt.POSITION !== undefined
            ? readAccessorFloat32(gltf, binChunk, tgt.POSITION, false).data
            : null,
        normal:
          tgt.NORMAL !== undefined
            ? readAccessorFloat32(gltf, binChunk, tgt.NORMAL, false).data
            : null,
        tangent:
          tgt.TANGENT !== undefined
            ? readAccessorFloat32(gltf, binChunk, tgt.TANGENT, false).data
            : null,
      }));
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

      const material =
        prim.material !== undefined && materials[prim.material]
          ? materials[prim.material]
          : defaultMaterial;

      const mode = prim.mode !== undefined ? prim.mode : 4; // TRIANGLES
      const count = indexInfo ? indexInfo.count : vertCount;
      const triangleCount = mode === 4 ? (count / 3) | 0 : 0;

      return {
        mode,
        indexed: Boolean(indexInfo),
        count,
        indexType: indexInfo ? indexInfo.glType : 0,
        indices: indexInfo ? indexInfo.data : null,
        positions,
        normals,
        tangents,
        texCoords,
        texCoords1,
        colors,
        joints,
        weights,
        vertexCount: vertCount,
        triangleCount,
        hasTangent,
        hasTexCoord,
        hasTexCoord1,
        hasColor,
        hasSkinning: hasJoints && hasWeights,
        morphTargets: primTargets,
        materialIndex: prim.material !== undefined ? prim.material : -1,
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
      name: mesh.name || `mesh_${meshIdx}`,
      weights: defaultWeights,
      primitives,
      aabb: meshAabb,
      bounds: finalizeBoundsFromAabb(meshAabb),
    };
  });

  const meshInstancing = [];
  const nodes = (gltf.nodes || []).map((n, idx) => {
    const meshObj = n.mesh !== undefined ? meshes[n.mesh] : null;
    const inst = parseNodeInstancing(gltf, binChunk, n, idx);
    if (inst) meshInstancing.push(inst);
    const lightIndex =
      n.extensions &&
      n.extensions.KHR_lights_punctual &&
      n.extensions.KHR_lights_punctual.light !== undefined
        ? n.extensions.KHR_lights_punctual.light
        : -1;
    return {
      index: idx,
      name: n.name || `node_${idx}`,
      meshIndex: n.mesh !== undefined ? n.mesh : -1,
      skinIndex: n.skin !== undefined ? n.skin : -1,
      weights: Array.isArray(n.weights) ? n.weights.slice() : null,
      lightIndex,
      meshInstancing: inst,
      children: Array.isArray(n.children) ? n.children.slice() : [],
      translation: n.translation
        ? [n.translation[0], n.translation[1], n.translation[2]]
        : [0, 0, 0],
      rotation: n.rotation
        ? [n.rotation[0], n.rotation[1], n.rotation[2], n.rotation[3]]
        : [0, 0, 0, 1],
      scale: n.scale ? [n.scale[0], n.scale[1], n.scale[2]] : [1, 1, 1],
      localMatrix: computeLocalNodeMatrix(n),
      worldMatrix: mat4Identity(),
      localAabb: meshObj
        ? { min: meshObj.aabb.min.slice(), max: meshObj.aabb.max.slice() }
        : { min: [0, 0, 0], max: [0, 0, 0] },
    };
  });

  const sceneIdx = gltf.scene !== undefined ? gltf.scene : 0;
  const scene = gltf.scenes && gltf.scenes[sceneIdx];
  let rootNodes = scene && Array.isArray(scene.nodes) ? scene.nodes.slice() : [];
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

  const skins = parseSkins(gltf, binChunk);
  const animations = parseAnimations(gltf, binChunk, admission.animations || []);
  const punctualLights = parsePunctualLights(gltf, admission.lights || []);

  const parsed = {
    name: fileName,
    canonicalDigest: admission.canonicalDigest,
    artifactDigest: admission.artifactDigest || "",
    admission,
    gltf,
    binChunk,
    meshes,
    materials,
    defaultMaterial,
    nodes,
    rootNodes,
    nodeByName: new Map(nodes.map((n) => [n.name, n])),
    images,
    textures,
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
 * Admit a binary `.glb` payload through MoonBit `admitGlbAsset` FIRST, then parse all geometry,
 * materials, UV transforms, skins, animations, morph targets, punctual lights, instancing, and
 * WebP/AVIF/BasisU texture source selections. Throws `GlbAdmissionError` (with `gpuCallsIssued = 0`)
 * on any MoonBit refusal before any GPU upload or scene mutation.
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

  const admission = admitGlbAsset({ glbBytes: bytes });
  if (!admission || !admission.ok) {
    throwAdmissionRefusal(admission, fileName);
  }

  const { gltf, binChunk } = unpackGlbChunks(bytes, fileName);
  return parseAdmittedGltfCore(gltf, binChunk, admission, { ...opts, fileName });
}

/**
 * Admit a text `.gltf` JSON payload (+ optional external `.bin` bytes) through MoonBit `admitGltfAsset`
 * FIRST, producing the exact same `canonicalDigest` and parsed model structure as `admitAndParseGlb`.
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
    throw new GlbAdmissionError(`Invalid glTF (${fileName}): binBytes must be Uint8Array or ArrayBuffer`, {
      code: "INVALID_OPTIONS_RECORD",
      refusal: {
        requirementId: "SWB6-073",
        verdict: "failed",
        reason: "binBytes must be a Uint8Array or ArrayBuffer",
        offendingSubject: fileName,
      },
      fileName,
    });
  }

  const admission = admitGltfAsset({ gltfJson: jsonText, binBytes: binChunk });
  if (!admission || !admission.ok) {
    throwAdmissionRefusal(admission, fileName);
  }

  const gltfObj = typeof gltfJson === "string" ? JSON.parse(jsonText) : gltfJson;
  return parseAdmittedGltfCore(gltfObj, binChunk, admission, { ...opts, fileName });
}

/**
 * Route `parseGlb(bytes, opts)` directly through MoonBit unified admission first.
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

  // Fallback for orphan nodes not reachable from default scene.
  for (let i = 0; i < count; i += 1) {
    if (!worldMatrices[i]) {
      worldMatrices[i] = mat4Multiply(baseRoot, model.nodes[i].localMatrix);
    }
  }

  return { worldMatrices, visibility };
}

/**
 * Upload an already MoonBit-admitted and parsed glTF model to WebGL2.
 */
export async function uploadAdmittedGltfModel(gl, parsed, fileName = "model.glb", opts = {}) {
  const gltf = parsed.gltf;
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
  const textureCache = new Map(); // `${texIdx}:${isSrgb ? "srgb" : "lin"}` -> WebGLTexture

  function resolveGpuTexture(texInfo, isSrgb) {
    if (!texInfo || texInfo.index === undefined) return null;
    const key = `${texInfo.index}:${isSrgb ? "srgb" : "lin"}`;
    const texDesc = parsed.textures[texInfo.index] || null;
    let glTex = textureCache.get(key) || null;
    if (!glTex) {
      const gltfTex = gltf.textures && gltf.textures[texInfo.index];
      if (!gltfTex) return null;
      const sel = selectTextureImageSource(gltf, gltfTex, opts);
      let bmp = sel.sourceIndex >= 0 ? decodedBitmaps.get(sel.sourceIndex) : null;
      if (!bmp && sel.fallbackSourceIndex >= 0 && sel.fallbackSourceIndex !== sel.sourceIndex) {
        bmp = decodedBitmaps.get(sel.fallbackSourceIndex);
      }
      if (!bmp) return null;
      const sampler =
        gltfTex.sampler !== undefined && gltf.samplers ? gltf.samplers[gltfTex.sampler] : null;
      glTex = uploadTextureFromBitmap(gl, bmp, sampler, isSrgb, anisoExt, maxAniso);
      textureCache.set(key, glTex);
      ownedTextures.push(glTex);
    }
    const transform = extractTextureTransform(texInfo);
    return {
      index: texInfo.index,
      texture: glTex,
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

  const admittedMaterials = Array.isArray(parsed.admission.materials)
    ? parsed.admission.materials
    : [];
  const materials = (gltf.materials || []).map((mat, idx) =>
    buildMaterialRecord(mat, idx, admittedMaterials[idx] || null, resolveGpuTexture),
  );

  // Free ImageBitmaps immediately after GPU upload.
  for (const bmp of decodedBitmaps.values()) {
    if (typeof bmp.close === "function") bmp.close();
  }
  decodedBitmaps.clear();

  const defaultMaterial = buildDefaultMaterial();

  // Upload mesh primitives to VAOs.
  // Attribute layout matches JenevelleRuntime PBR shader:
  //   0: POSITION (vec3)
  //   1: NORMAL   (vec3)
  //   2: TANGENT  (vec4)
  //   3: TEXCOORD_0 (vec2)
  //   4: COLOR_0  (vec4)
  //   5: TEXCOORD_1 (vec2, optional secondary UV set)
  const ownedVaos = [];
  const ownedBuffers = [];
  const meshes = parsed.meshes.map((mesh) => {
    const primitives = mesh.primitives.map((prim) => {
      const vao = gl.createVertexArray();
      ownedVaos.push(vao);
      gl.bindVertexArray(vao);

      function uploadAttr(loc, data, size) {
        const vbo = gl.createBuffer();
        ownedBuffers.push(vbo);
        gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
        gl.enableVertexAttribArray(loc);
        gl.vertexAttribPointer(loc, size, gl.FLOAT, false, 0, 0);
      }

      uploadAttr(0, prim.positions, 3);
      uploadAttr(1, prim.normals, 3);

      if (prim.hasTangent && prim.tangents) {
        uploadAttr(2, prim.tangents, 4);
      } else {
        gl.disableVertexAttribArray(2);
        gl.vertexAttrib4f(2, 1, 0, 0, 1);
      }

      if (prim.hasTexCoord && prim.texCoords) {
        uploadAttr(3, prim.texCoords, 2);
      } else {
        gl.disableVertexAttribArray(3);
        gl.vertexAttrib2f(3, 0, 0);
      }

      if (prim.hasColor && prim.colors) {
        uploadAttr(4, prim.colors, 4);
      } else {
        gl.disableVertexAttribArray(4);
        gl.vertexAttrib4f(4, 1, 1, 1, 1);
      }

      if (prim.hasTexCoord1 && prim.texCoords1) {
        uploadAttr(5, prim.texCoords1, 2);
      }

      if (prim.indexed && prim.indices) {
        const ebo = gl.createBuffer();
        ownedBuffers.push(ebo);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ebo);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, prim.indices, gl.STATIC_DRAW);
      }

      gl.bindVertexArray(null);
      gl.bindBuffer(gl.ARRAY_BUFFER, null);

      const material =
        prim.materialIndex >= 0 && materials[prim.materialIndex]
          ? materials[prim.materialIndex]
          : defaultMaterial;

      return {
        vao,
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
    meshes,
    materials,
    defaultMaterial,
    nodes: parsed.nodes,
    rootNodes: parsed.rootNodes,
    nodeByName: parsed.nodeByName,
    images: parsed.images,
    textures: parsed.textures,
    skins: parsed.skins,
    animations: parsed.animations,
    morphTargets: parsed.morphTargets,
    punctualLights: parsed.punctualLights,
    meshInstancing: parsed.meshInstancing,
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
 * Admit, parse, and upload a binary `.glb` payload to WebGL2.
 * Runs MoonBit unified admission (`admitAndParseGlb`) BEFORE touching `gl`, guaranteeing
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
