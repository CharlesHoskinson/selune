import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

export function canonicalizeValue(value) {
  if (value === null || value === undefined) return value;
  if (typeof value === "number") {
    if (Object.is(value, -0)) return 0;
    return value;
  }
  if (Array.isArray(value)) {
    return value.map(canonicalizeValue);
  }
  if (typeof value === "object") {
    const out = {};
    for (const key of Object.keys(value).sort()) {
      const v = value[key];
      if (v !== undefined) {
        out[key] = canonicalizeValue(v);
      }
    }
    return out;
  }
  return value;
}

export function canonicalJson(value) {
  return JSON.stringify(canonicalizeValue(value));
}

export function sha256Hex(data) {
  return crypto.createHash("sha256").update(data).digest("hex");
}

export function sha256File(filePath) {
  const buf = fs.readFileSync(filePath);
  return sha256Hex(buf);
}

export function computeSpecInputDigest(spec) {
  const clone = structuredClone(spec);
  delete clone.input_digest;
  return "sha256:" + sha256Hex(Buffer.from(canonicalJson(clone), "utf8"));
}

export function canonicalizeGlb(glbPath) {
  const buf = fs.readFileSync(glbPath);
  if (buf.length < 12) {
    throw new Error(`GLB too small (${buf.length} bytes): ${glbPath}`);
  }
  const magic = buf.readUInt32LE(0);
  const version = buf.readUInt32LE(4);
  const totalLength = buf.readUInt32LE(8);
  if (magic !== 0x46546c67) {
    throw new Error(`Invalid GLB magic 0x${magic.toString(16)} in ${glbPath}`);
  }
  if (version !== 2) {
    throw new Error(`Unsupported GLB version ${version} in ${glbPath}`);
  }
  if (totalLength !== buf.length) {
    throw new Error(`GLB header length ${totalLength} != file size ${buf.length}`);
  }

  let offset = 12;
  let jsonChunk = null;
  let binChunk = Buffer.alloc(0);

  while (offset < buf.length) {
    if (offset + 8 > buf.length) {
      throw new Error(`Truncated GLB chunk header at offset ${offset}`);
    }
    const chunkLen = buf.readUInt32LE(offset);
    const chunkType = buf.readUInt32LE(offset + 4);
    offset += 8;
    if (offset + chunkLen > buf.length) {
      throw new Error(`Truncated GLB chunk body at offset ${offset}`);
    }
    const chunkData = buf.subarray(offset, offset + chunkLen);
    offset += chunkLen;

    if (chunkType === 0x4e4f534a) {
      const jsonText = chunkData.toString("utf8").replace(/\0+$/g, "").trim();
      jsonChunk = JSON.parse(jsonText);
    } else if (chunkType === 0x004e4942) {
      binChunk = chunkData;
    }
  }

  if (jsonChunk === null) {
    throw new Error(`Missing JSON chunk in GLB: ${glbPath}`);
  }

  const normalizedJsonText = canonicalJson(jsonChunk);
  const jsonSha256 = sha256Hex(Buffer.from(normalizedJsonText, "utf8"));
  const binSha256 = sha256Hex(binChunk);
  const canonicalGlbSha256 = sha256Hex(
    Buffer.from(`${jsonSha256}:${binSha256}`, "utf8")
  );
  const rawGlbSha256 = sha256Hex(buf);

  return {
    byte_length: buf.length,
    raw_glb_sha256: rawGlbSha256,
    json_canonical_sha256: jsonSha256,
    bin_sha256: binSha256,
    canonical_glb_sha256: canonicalGlbSha256,
    summary: {
      generator: jsonChunk.asset?.generator ?? null,
      gltf_version: jsonChunk.asset?.version ?? null,
      node_count: Array.isArray(jsonChunk.nodes) ? jsonChunk.nodes.length : 0,
      mesh_count: Array.isArray(jsonChunk.meshes) ? jsonChunk.meshes.length : 0,
      skin_count: Array.isArray(jsonChunk.skins) ? jsonChunk.skins.length : 0,
      camera_count: Array.isArray(jsonChunk.cameras) ? jsonChunk.cameras.length : 0,
      animation_names: Array.isArray(jsonChunk.animations)
        ? jsonChunk.animations.map((a) => a.name ?? null)
        : [],
    },
  };
}

export function snapshotDirTree(dirPath) {
  if (!fs.existsSync(dirPath)) return [];
  const entries = [];
  function walk(curr) {
    const names = fs.readdirSync(curr).sort();
    for (const name of names) {
      const full = path.join(curr, name);
      const st = fs.lstatSync(full);
      const rel = path.relative(dirPath, full);
      if (st.isDirectory()) {
        walk(full);
      } else if (st.isFile()) {
        entries.push({
          rel_path: rel,
          size: st.size,
          sha256: sha256File(full),
        });
      }
    }
  }
  walk(dirPath);
  return entries;
}
