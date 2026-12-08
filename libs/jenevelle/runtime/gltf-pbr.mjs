// Zero-dependency glTF 2.0 (.glb) binary parser & WebGL2 uploader for JenevelleRuntime.
// Works identically under strict CSP (`img-src 'self'`) and offline `file://` (no fetch, no eval).

import {
  mat4FromTRS,
  mat4Identity,
  mat4Multiply,
  mat4RotateX,
  mat4RotateY,
  mat4RotateZ,
} from "./math.mjs";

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

function readAccessorFloat32(gltf, binBytes, accessorIndex, forceNormalized = false) {
  const acc = gltf.accessors[accessorIndex];
  if (!acc) throw new Error(`Missing glTF accessor ${accessorIndex}`);
  const numComp = TYPE_COMPONENTS[acc.type];
  if (!numComp) throw new Error(`Unsupported glTF accessor type: ${acc.type}`);
  const count = acc.count || 0;
  const out = new Float32Array(count * numComp);
  const compSize = COMP_BYTE_SIZE[acc.componentType];
  const normalized = Boolean(acc.normalized) || forceNormalized;

  if (acc.bufferView !== undefined) {
    const bv = gltf.bufferViews[acc.bufferView];
    const baseOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const elemBytes = compSize * numComp;
    const stride = bv.byteStride || elemBytes;
    const dv = new DataView(binBytes.buffer, binBytes.byteOffset, binBytes.byteLength);

    if (acc.componentType === COMP_FLOAT && stride === elemBytes) {
      if ((binBytes.byteOffset + baseOffset) % 4 === 0) {
        out.set(
          new Float32Array(
            binBytes.buffer,
            binBytes.byteOffset + baseOffset,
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
    const idxBv = gltf.bufferViews[sp.indices.bufferView];
    const idxOff = (idxBv.byteOffset || 0) + (sp.indices.byteOffset || 0);
    const idxCompSize = COMP_BYTE_SIZE[sp.indices.componentType];
    const valBv = gltf.bufferViews[sp.values.bufferView];
    const valOff = (valBv.byteOffset || 0) + (sp.values.byteOffset || 0);
    const dv = new DataView(binBytes.buffer, binBytes.byteOffset, binBytes.byteLength);
    for (let i = 0; i < spCount; i += 1) {
      const idx = readComponent(
        dv,
        idxOff + i * idxCompSize,
        sp.indices.componentType,
        false,
      );
      const dst = idx * numComp;
      const srcOff = valOff + i * numComp * compSize;
      for (let c = 0; c < numComp; c += 1) {
        out[dst + c] = readComponent(
          dv,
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
  const acc = gltf.accessors[accessorIndex];
  if (!acc) throw new Error(`Missing index accessor ${accessorIndex}`);
  const count = acc.count || 0;
  const bv = gltf.bufferViews[acc.bufferView];
  const baseOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const dv = new DataView(binBytes.buffer, binBytes.byteOffset, binBytes.byteLength);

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

    const p0x = positions[i0 * 3], p0y = positions[i0 * 3 + 1], p0z = positions[i0 * 3 + 2];
    const p1x = positions[i1 * 3], p1y = positions[i1 * 3 + 1], p1z = positions[i1 * 3 + 2];
    const p2x = positions[i2 * 3], p2y = positions[i2 * 3 + 1], p2z = positions[i2 * 3 + 2];

    const e1x = p1x - p0x, e1y = p1y - p0y, e1z = p1z - p0z;
    const e2x = p2x - p0x, e2y = p2y - p0y, e2z = p2z - p0z;

    const nx = e1y * e2z - e1z * e2y;
    const ny = e1z * e2x - e1x * e2z;
    const nz = e1x * e2y - e1y * e2x;

    normals[i0 * 3] += nx; normals[i0 * 3 + 1] += ny; normals[i0 * 3 + 2] += nz;
    normals[i1 * 3] += nx; normals[i1 * 3 + 1] += ny; normals[i1 * 3 + 2] += nz;
    normals[i2 * 3] += nx; normals[i2 * 3 + 1] += ny; normals[i2 * 3 + 2] += nz;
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
  const binStr = atob(b64);
  const bytes = new Uint8Array(binStr.length);
  for (let i = 0; i < binStr.length; i += 1) {
    bytes[i] = binStr.charCodeAt(i);
  }
  return { bytes, mime };
}

function inferImageMime(bytes, fallback = "image/png") {
  if (bytes.length >= 4) {
    if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
      return "image/png";
    }
    if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
      return "image/jpeg";
    }
    if (
      bytes.length >= 12 &&
      bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50
    ) {
      return "image/webp";
    }
  }
  return fallback;
}

async function decodeEmbeddedImageBitmap(gltf, binBytes, imageIndex) {
  const img = gltf.images && gltf.images[imageIndex];
  if (!img) return null;

  let slice = null;
  let mime = img.mimeType || "";

  if (img.bufferView !== undefined) {
    const bv = gltf.bufferViews[img.bufferView];
    if (!bv) return null;
    const off = bv.byteOffset || 0;
    const len = bv.byteLength || 0;
    slice = binBytes.subarray(off, off + len);
    if (!mime) mime = inferImageMime(slice);
  } else if (typeof img.uri === "string" && img.uri.startsWith("data:")) {
    const decoded = decodeBase64DataUri(img.uri);
    if (!decoded) return null;
    slice = decoded.bytes;
    mime = mime || decoded.mime;
  } else {
    return null;
  }

  const blob = new Blob([slice], { type: mime || "image/png" });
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

function extractTextureTransform(texInfo) {
  const ext = texInfo && texInfo.extensions && texInfo.extensions.KHR_texture_transform;
  if (!ext) {
    return { offset: [0, 0], scale: [1, 1], rotation: 0 };
  }
  return {
    offset: ext.offset ? [ext.offset[0] || 0, ext.offset[1] || 0] : [0, 0],
    scale: ext.scale ? [ext.scale[0] ?? 1, ext.scale[1] ?? 1] : [1, 1],
    rotation: ext.rotation || 0,
  };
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

export async function parseAndUploadGlb(gl, inputBytes, fileName = "model.glb") {
  const bytes =
    inputBytes instanceof Uint8Array
      ? inputBytes
      : new Uint8Array(inputBytes);
  if (bytes.byteLength < 20) {
    throw new Error(`Invalid GLB (${fileName}): buffer shorter than 20-byte header`);
  }
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = dv.getUint32(0, true);
  const version = dv.getUint32(4, true);
  const declaredLen = dv.getUint32(8, true);
  if (magic !== GLB_MAGIC) {
    throw new Error(`Invalid GLB (${fileName}): bad magic 0x${magic.toString(16)}`);
  }
  if (version !== 2) {
    throw new Error(`Unsupported GLB version (${fileName}): ${version}`);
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
    throw new Error(`Invalid GLB (${fileName}): missing JSON chunk`);
  }

  const gltf = jsonChunk;
  const anisoExt = getAnisotropyExt(gl);
  const maxAniso = anisoExt
    ? Math.min(8, gl.getParameter(anisoExt.MAX_TEXTURE_MAX_ANISOTROPY_EXT) || 1)
    : 1;

  // Decode all referenced images once via strict-CSP createImageBitmap(Blob).
  const decodedBitmaps = new Map();
  const gltfImages = gltf.images || [];
  for (let i = 0; i < gltfImages.length; i += 1) {
    const bmp = await decodeEmbeddedImageBitmap(gltf, binChunk, i);
    if (bmp) decodedBitmaps.set(i, bmp);
  }

  const ownedTextures = [];
  const textureCache = new Map(); // `${texIdx}:${isSrgb ? "srgb" : "lin"}` -> WebGLTexture

  function resolveTexture(texInfo, isSrgb) {
    if (!texInfo || texInfo.index === undefined) return null;
    const key = `${texInfo.index}:${isSrgb ? "srgb" : "lin"}`;
    let glTex = textureCache.get(key) || null;
    if (!glTex) {
      const gltfTex = gltf.textures && gltf.textures[texInfo.index];
      if (!gltfTex || gltfTex.source === undefined) return null;
      const bmp = decodedBitmaps.get(gltfTex.source);
      if (!bmp) return null;
      const sampler =
        gltfTex.sampler !== undefined && gltf.samplers
          ? gltf.samplers[gltfTex.sampler]
          : null;
      glTex = uploadTextureFromBitmap(gl, bmp, sampler, isSrgb, anisoExt, maxAniso);
      textureCache.set(key, glTex);
      ownedTextures.push(glTex);
    }
    return {
      texture: glTex,
      texCoord: texInfo.texCoord || 0,
      transform: extractTextureTransform(texInfo),
    };
  }

  // Extract materials with PBR + KHR extensions.
  const materials = (gltf.materials || []).map((mat, idx) => {
    const pbr = mat.pbrMetallicRoughness || {};
    const exts = mat.extensions || {};
    const emissiveExt = exts.KHR_materials_emissive_strength || null;
    const clearcoatExt = exts.KHR_materials_clearcoat || null;
    const transmissionExt = exts.KHR_materials_transmission || null;
    const volumeExt = exts.KHR_materials_volume || null;
    const iorExt = exts.KHR_materials_ior || null;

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

    return {
      index: idx,
      name: mat.name || `material_${idx}`,
      baseColorFactor,
      metallicFactor: pbr.metallicFactor !== undefined ? pbr.metallicFactor : 1.0,
      roughnessFactor: pbr.roughnessFactor !== undefined ? pbr.roughnessFactor : 1.0,
      baseColorTexture: resolveTexture(pbr.baseColorTexture, true),
      metallicRoughnessTexture: resolveTexture(pbr.metallicRoughnessTexture, false),
      normalTexture: resolveTexture(mat.normalTexture, false),
      normalScale:
        mat.normalTexture && mat.normalTexture.scale !== undefined
          ? mat.normalTexture.scale
          : 1.0,
      occlusionTexture: resolveTexture(mat.occlusionTexture, false),
      occlusionStrength:
        mat.occlusionTexture && mat.occlusionTexture.strength !== undefined
          ? mat.occlusionTexture.strength
          : 1.0,
      emissiveFactor,
      emissiveTexture: resolveTexture(mat.emissiveTexture, true),
      emissiveStrength:
        emissiveExt && emissiveExt.emissiveStrength !== undefined
          ? emissiveExt.emissiveStrength
          : 1.0,
      clearcoatFactor:
        clearcoatExt && clearcoatExt.clearcoatFactor !== undefined
          ? clearcoatExt.clearcoatFactor
          : 0.0,
      clearcoatRoughnessFactor:
        clearcoatExt && clearcoatExt.clearcoatRoughnessFactor !== undefined
          ? clearcoatExt.clearcoatRoughnessFactor
          : 0.0,
      clearcoatTexture: clearcoatExt
        ? resolveTexture(clearcoatExt.clearcoatTexture, false)
        : null,
      clearcoatRoughnessTexture: clearcoatExt
        ? resolveTexture(clearcoatExt.clearcoatRoughnessTexture, false)
        : null,
      transmissionFactor:
        transmissionExt && transmissionExt.transmissionFactor !== undefined
          ? transmissionExt.transmissionFactor
          : 0.0,
      transmissionTexture: transmissionExt
        ? resolveTexture(transmissionExt.transmissionTexture, false)
        : null,
      thicknessFactor:
        volumeExt && volumeExt.thicknessFactor !== undefined
          ? volumeExt.thicknessFactor
          : 0.0,
      thicknessTexture: volumeExt
        ? resolveTexture(volumeExt.thicknessTexture, false)
        : null,
      attenuationDistance:
        volumeExt &&
        volumeExt.attenuationDistance !== undefined &&
        Number.isFinite(volumeExt.attenuationDistance) &&
        volumeExt.attenuationDistance > 0
          ? volumeExt.attenuationDistance
          : 1e6,
      attenuationColor:
        volumeExt && Array.isArray(volumeExt.attenuationColor)
          ? [
              volumeExt.attenuationColor[0] ?? 1.0,
              volumeExt.attenuationColor[1] ?? 1.0,
              volumeExt.attenuationColor[2] ?? 1.0,
            ]
          : [1.0, 1.0, 1.0],
      ior: iorExt && iorExt.ior !== undefined ? iorExt.ior : 1.5,
      alphaMode: mat.alphaMode || "OPAQUE",
      alphaCutoff: mat.alphaCutoff !== undefined ? mat.alphaCutoff : 0.5,
      doubleSided: Boolean(mat.doubleSided),
    };
  });

  // Free ImageBitmaps immediately after GPU upload.
  for (const bmp of decodedBitmaps.values()) {
    if (typeof bmp.close === "function") bmp.close();
  }
  decodedBitmaps.clear();

  const defaultMaterial = {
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
    clearcoatFactor: 0.0,
    clearcoatRoughnessFactor: 0.0,
    clearcoatTexture: null,
    clearcoatRoughnessTexture: null,
    transmissionFactor: 0.0,
    transmissionTexture: null,
    thicknessFactor: 0.0,
    thicknessTexture: null,
    attenuationDistance: 1e6,
    attenuationColor: [1.0, 1.0, 1.0],
    ior: 1.5,
    alphaMode: "OPAQUE",
    alphaCutoff: 0.5,
    doubleSided: false,
  };

  // Upload mesh primitives to VAOs.
  // Attribute layout matches JenevelleRuntime PBR shader:
  //   0: POSITION (vec3)
  //   1: NORMAL   (vec3)
  //   2: TANGENT  (vec4)
  //   3: TEXCOORD_0 (vec2)
  //   4: COLOR_0  (vec4)
  const ownedVaos = [];
  const ownedBuffers = [];
  const meshes = (gltf.meshes || []).map((mesh, meshIdx) => {
    const meshAabb = emptyAabb();
    const primitives = (mesh.primitives || []).map((prim) => {
      const attrs = prim.attributes || {};
      if (attrs.POSITION === undefined) {
        throw new Error(`glTF mesh ${meshIdx} primitive missing POSITION attribute`);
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

      uploadAttr(0, positions, 3);
      uploadAttr(1, normals, 3);

      if (hasTangent && tangents) {
        uploadAttr(2, tangents, 4);
      } else {
        gl.disableVertexAttribArray(2);
        gl.vertexAttrib4f(2, 1, 0, 0, 1);
      }

      if (hasTexCoord && texCoords) {
        uploadAttr(3, texCoords, 2);
      } else {
        gl.disableVertexAttribArray(3);
        gl.vertexAttrib2f(3, 0, 0);
      }

      if (hasColor && colors) {
        uploadAttr(4, colors, 4);
      } else {
        gl.disableVertexAttribArray(4);
        gl.vertexAttrib4f(4, 1, 1, 1, 1);
      }

      if (indexInfo) {
        const ebo = gl.createBuffer();
        ownedBuffers.push(ebo);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ebo);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indexInfo.data, gl.STATIC_DRAW);
      }

      gl.bindVertexArray(null);
      gl.bindBuffer(gl.ARRAY_BUFFER, null);

      const material =
        prim.material !== undefined && materials[prim.material]
          ? materials[prim.material]
          : defaultMaterial;

      const mode = prim.mode !== undefined ? prim.mode : gl.TRIANGLES;
      const triangleCount =
        mode === gl.TRIANGLES
          ? ((indexInfo ? indexInfo.count : vertCount) / 3) | 0
          : 0;

      return {
        vao,
        mode,
        indexed: Boolean(indexInfo),
        count: indexInfo ? indexInfo.count : vertCount,
        indexType: indexInfo ? indexInfo.glType : 0,
        vertexCount: vertCount,
        triangleCount,
        hasTangent,
        hasTexCoord,
        hasColor,
        material,
        aabb: primAabb,
      };
    });

    if (!Number.isFinite(meshAabb.min[0])) {
      meshAabb.min = [0, 0, 0];
      meshAabb.max = [0, 0, 0];
    }
    return {
      index: meshIdx,
      name: mesh.name || `mesh_${meshIdx}`,
      primitives,
      aabb: meshAabb,
    };
  });

  // Build scene node hierarchy & rest-pose matrices.
  const nodes = (gltf.nodes || []).map((n, idx) => {
    const meshObj = n.mesh !== undefined ? meshes[n.mesh] : null;
    return {
      index: idx,
      name: n.name || `node_${idx}`,
      meshIndex: n.mesh !== undefined ? n.mesh : -1,
      children: Array.isArray(n.children) ? n.children.slice() : [],
      translation: n.translation ? [n.translation[0], n.translation[1], n.translation[2]] : [0, 0, 0],
      rotation: n.rotation ? [n.rotation[0], n.rotation[1], n.rotation[2], n.rotation[3]] : [0, 0, 0, 1],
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

  // If a GLB has meshes but no nodes, synthesize one root node per mesh.
  if (nodes.length === 0 && meshes.length > 0) {
    for (let i = 0; i < meshes.length; i += 1) {
      nodes.push({
        index: i,
        name: meshes[i].name,
        meshIndex: i,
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

  const model = {
    name: fileName,
    meshes,
    materials,
    nodes,
    rootNodes,
    nodeByName: new Map(nodes.map((n) => [n.name, n])),
    aabb: emptyAabb(),
    textureCount: ownedTextures.length,
    _ownedVaos: ownedVaos,
    _ownedBuffers: ownedBuffers,
    _ownedTextures: ownedTextures,
  };

  const rest = computeModelWorldMatrices(model, null, null);
  for (let i = 0; i < nodes.length; i += 1) {
    nodes[i].worldMatrix = rest.worldMatrices[i];
    if (nodes[i].meshIndex >= 0) {
      expandAabbByTransformedAabb(model.aabb, nodes[i].localAabb, nodes[i].worldMatrix);
    }
  }
  if (!Number.isFinite(model.aabb.min[0])) {
    model.aabb.min = [0, 0, 0];
    model.aabb.max = [0, 0, 0];
  }

  return model;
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
