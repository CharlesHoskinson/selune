// Shared helpers for Jenevelle v4 Browser QA:
// - Loads real compiled MoonBit `v4_browser/bridge/bridge.js` (auto-rebuilding on staleness)
// - Ensures real compiled MoonBit WasmGC `v4_bench.wasm` artifact is fresh
// - Loads Playwright without downloading redundant multi-GB browsers
// - Launches Brave 158.1.100.62, Chromium, Firefox, WebKit
// - Computes WCAG 2.1 contrast ratios and EXACT >=48.0px / >=8.0px hit-target bounds
// - Builds real binary malformed-extension GLB fixture from Khronos-validated asymmetric_rig.glb

import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
export const QA_TOOL_DIR = path.dirname(__filename);
export const INTEGRATION_ROOT = path.resolve(QA_TOOL_DIR, "../..");
export const JENEVELLE_LIB_DIR = path.join(INTEGRATION_ROOT, "libs/jenevelle");
export const VISUAL_QA_DIR = path.join(INTEGRATION_ROOT, "target/visual-qa");
export const FONTS_DIR = path.join(INTEGRATION_ROOT, "mars-site/vendor/fonts");
export const REAL_GLB_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.glb",
);
export const REAL_META_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig_meta.json",
);
export const DEFAULT_BUILD_DIR =
  process.env.V4_BROWSER_TARGET_DIR ||
  "/home/charl/.cache/ai-scratch/v4-build-worker-10";
export const BRAVE_EXECUTABLE = "/usr/bin/brave-browser";

const PLAYWRIGHT_CANDIDATES = [
  path.join(QA_TOOL_DIR, "node_modules/playwright-core/index.mjs"),
  path.join(QA_TOOL_DIR, "node_modules/playwright/index.mjs"),
  "/home/charl/.local/share/uv/tools/pixelrag/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
  "/home/charl/.local/share/uv/tools/scrapling/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
];

let cachedPlaywright = null;
export async function loadPlaywright() {
  if (cachedPlaywright) return cachedPlaywright;
  for (const candidate of PLAYWRIGHT_CANDIDATES) {
    if (fs.existsSync(candidate)) {
      const mod = await import(pathToFileURL(candidate).href);
      cachedPlaywright = mod.default ?? mod;
      return cachedPlaywright;
    }
  }
  const mod = await import("playwright-core");
  cachedPlaywright = mod.default ?? mod;
  return cachedPlaywright;
}

function getMoonBin() {
  const candidate = path.join(process.env.HOME || "/home/charl", ".moon/bin/moon");
  return fs.existsSync(candidate) ? candidate : "moon";
}

function newestSourceMtimeMs(dirs) {
  let maxMtime = 0;
  const walk = (dir) => {
    if (!fs.existsSync(dir)) return;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, ent.name);
      if (ent.isDirectory()) {
        walk(full);
      } else if (ent.name.endsWith(".mbt") || ent.name === "moon.pkg") {
        const mt = fs.statSync(full).mtimeMs;
        if (mt > maxMtime) maxMtime = mt;
      }
    }
  };
  for (const d of dirs) walk(d);
  return maxMtime;
}

export function ensureMoonBitBridgeJsPath() {
  const srcDirs = [
    path.join(JENEVELLE_LIB_DIR, "v4_browser"),
    path.join(JENEVELLE_LIB_DIR, "v4_gltf"),
    path.join(JENEVELLE_LIB_DIR, "v4_scene"),
    path.join(JENEVELLE_LIB_DIR, "v4_render"),
  ];
  const newestSource = newestSourceMtimeMs(srcDirs);
  const bridgeJs = path.join(
    DEFAULT_BUILD_DIR,
    "js/release/build/v4_browser/bridge/bridge.js",
  );
  const needsBuild =
    !fs.existsSync(bridgeJs) || fs.statSync(bridgeJs).mtimeMs < newestSource;
  if (needsBuild) {
    execFileSync(
      getMoonBin(),
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "--release",
        "--target-dir",
        DEFAULT_BUILD_DIR,
        "v4_browser/bridge",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: "pipe" },
    );
  }
  return bridgeJs;
}

let cachedBridge = null;
let cachedBridgeMtime = 0;
export async function loadMoonBitBridge() {
  const bridgeJs = ensureMoonBitBridgeJsPath();
  const currentBridgeMtime = fs.statSync(bridgeJs).mtimeMs;
  if (cachedBridge && cachedBridgeMtime === currentBridgeMtime) {
    return cachedBridge;
  }
  cachedBridge = await import(`${pathToFileURL(bridgeJs).href}?mtime=${currentBridgeMtime}`);
  cachedBridgeMtime = currentBridgeMtime;
  return cachedBridge;
}

export function ensurePublishBridgeJsPath() {
  const srcDirs = [
    path.join(JENEVELLE_LIB_DIR, "v4_publish"),
    path.join(JENEVELLE_LIB_DIR, "v4_gltf"),
  ];
  const newestSource = newestSourceMtimeMs(srcDirs);
  const pubBridgeJs = path.join(
    DEFAULT_BUILD_DIR,
    "js/release/build/v4_publish/bridge/bridge.js",
  );
  const needsBuild =
    !fs.existsSync(pubBridgeJs) || fs.statSync(pubBridgeJs).mtimeMs < newestSource;
  if (needsBuild) {
    execFileSync(
      getMoonBin(),
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "--release",
        "--target-dir",
        DEFAULT_BUILD_DIR,
        "v4_publish/bridge",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: "pipe" },
    );
  }
  return pubBridgeJs;
}

export function ensureWasmGcRuntimePath() {
  const newestSource = newestSourceMtimeMs([path.join(JENEVELLE_LIB_DIR, "v4_bench")]);
  const wasmPath = path.join(
    DEFAULT_BUILD_DIR,
    "wasm-gc/release/build/v4_bench/v4_bench.wasm",
  );
  const needsBuild =
    !fs.existsSync(wasmPath) || fs.statSync(wasmPath).mtimeMs < newestSource;
  if (needsBuild) {
    execFileSync(
      getMoonBin(),
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "wasm-gc",
        "--release",
        "--target-dir",
        DEFAULT_BUILD_DIR,
        "v4_bench",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: "pipe" },
    );
  }
  return wasmPath;
}

// Authoritative verified manifest clip_map for `asymmetric_rig.glb` (`R2-H02`).
// Frame indices 0..24 inclusive (frame_count=25) at rational 24/1 fps.
export const AUTHORITATIVE_ASYMMETRIC_RIG_CLIP_MAP = {
  walk_cycle_01: { animation_index: 0, frame_count: 25, rate_num: 24, rate_den: 1 },
  walk_cycle_01_slow: { animation_index: 0, frame_count: 25, rate_num: 24, rate_den: 1 },
  walk_cycle_01_step: { animation_index: 0, frame_count: 25, rate_num: 24, rate_den: 1 },
};

// Constructs a real binary GLB 2.0 derived from `asymmetric_rig.glb` whose JSON chunk
// declares an unsupported required extension (`KHR_invalid_v4`) with valid chunk alignment.
export function buildMalformedRequiredExtGlb(sourceGlbBuf) {
  const jsonLen = sourceGlbBuf.readUInt32LE(12);
  const gltf = JSON.parse(sourceGlbBuf.subarray(20, 20 + jsonLen).toString("utf8"));
  gltf.extensionsUsed = ["KHR_invalid_v4"];
  gltf.extensionsRequired = ["KHR_invalid_v4"];
  let jsonBuf = Buffer.from(JSON.stringify(gltf), "utf8");
  const pad = (4 - (jsonBuf.length % 4)) % 4;
  if (pad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(pad, 0x20)]);
  const binPart = sourceGlbBuf.subarray(20 + jsonLen);
  const hdr = Buffer.alloc(20);
  hdr.writeUInt32LE(0x46546c67, 0);
  hdr.writeUInt32LE(2, 4);
  hdr.writeUInt32LE(20 + jsonBuf.length + binPart.length, 8);
  hdr.writeUInt32LE(jsonBuf.length, 12);
  hdr.writeUInt32LE(0x4e4f534a, 16);
  return Buffer.concat([hdr, jsonBuf, binPart]);
}

// Constructs a real valid binary 2-animation GLB 2.0 derived from `asymmetric_rig.glb`
// adding an independently animated clip `Act_AlternatePose02` at animation_index=1
// so `R2-H02` exercises two distinct animations through the exact compiled worker bridge.
export function buildDualClipAsymmetricGlb(sourceGlbBuf) {
  const jsonLen = sourceGlbBuf.readUInt32LE(12);
  const gltf = JSON.parse(sourceGlbBuf.subarray(20, 20 + jsonLen).toString("utf8"));
  const binChunkOffset = 20 + jsonLen;
  const origBinLen = sourceGlbBuf.readUInt32LE(binChunkOffset);
  const origBinData = sourceGlbBuf.subarray(binChunkOffset + 8, binChunkOffset + 8 + origBinLen);

  // Align appended animation tracks on 4-byte boundary
  const prePad = (4 - (origBinData.length % 4)) % 4;
  const tsOffset = origBinData.length + prePad;
  const tsBuf = Buffer.alloc(8);
  tsBuf.writeFloatLE(0.0, 0);
  tsBuf.writeFloatLE(1.0, 4);

  const trOffset = tsOffset + 8;
  const trBuf = Buffer.alloc(24);
  // Keyframe 0 (t=0.0s): root shifted +0.35m Y (glTF up), +0.10m X
  trBuf.writeFloatLE(0.1, 0);
  trBuf.writeFloatLE(0.35, 4);
  trBuf.writeFloatLE(0.0, 8);
  // Keyframe 1 (t=1.0s): root shifted +0.75m Y, +0.50m X, -0.25m Z
  trBuf.writeFloatLE(0.5, 12);
  trBuf.writeFloatLE(0.75, 16);
  trBuf.writeFloatLE(-0.25, 20);

  const newBinData = Buffer.concat([
    origBinData,
    Buffer.alloc(prePad, 0),
    tsBuf,
    trBuf,
  ]);
  const binPad = (4 - (newBinData.length % 4)) % 4;
  const paddedBinData = binPad > 0 ? Buffer.concat([newBinData, Buffer.alloc(binPad, 0)]) : newBinData;

  gltf.buffers[0].byteLength = paddedBinData.length;
  const tsBvIdx = gltf.bufferViews.length;
  gltf.bufferViews.push({ buffer: 0, byteOffset: tsOffset, byteLength: 8 });
  const trBvIdx = gltf.bufferViews.length;
  gltf.bufferViews.push({ buffer: 0, byteOffset: trOffset, byteLength: 24 });

  const tsAccIdx = gltf.accessors.length;
  gltf.accessors.push({
    bufferView: tsBvIdx,
    componentType: 5126,
    count: 2,
    type: "SCALAR",
    min: [0.0],
    max: [1.0],
  });
  const trAccIdx = gltf.accessors.length;
  gltf.accessors.push({
    bufferView: trBvIdx,
    componentType: 5126,
    count: 2,
    type: "VEC3",
    min: [0.1, 0.35, -0.25],
    max: [0.5, 0.75, 0.0],
  });

  gltf.animations.push({
    name: "Act_AlternatePose02",
    channels: [{ sampler: 0, target: { node: 3, path: "translation" } }],
    samplers: [{ input: tsAccIdx, interpolation: "LINEAR", output: trAccIdx }],
  });

  let jsonBuf = Buffer.from(JSON.stringify(gltf), "utf8");
  const jsonPad = (4 - (jsonBuf.length % 4)) % 4;
  if (jsonPad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jsonPad, 0x20)]);

  const binHdr = Buffer.alloc(8);
  binHdr.writeUInt32LE(paddedBinData.length, 0);
  binHdr.writeUInt32LE(0x004e4942, 4);

  const hdr = Buffer.alloc(20);
  hdr.writeUInt32LE(0x46546c67, 0);
  hdr.writeUInt32LE(2, 4);
  hdr.writeUInt32LE(20 + jsonBuf.length + 8 + paddedBinData.length, 8);
  hdr.writeUInt32LE(jsonBuf.length, 12);
  hdr.writeUInt32LE(0x4e4f534a, 16);

  return Buffer.concat([hdr, jsonBuf, binHdr, paddedBinData]);
}

// Verifies an on-disk receipt against the ACTUAL running tree on disk (`R2-M01`).
// Returns `{ verified: true, receiptSha, checkedCount, data }` ONLY if every file digest
// listed in `files_written` or `artifacts` matches the live file SHA-256 right now.
function verifyDiskReceipt(relReceiptPath, baseDirForArtifacts = INTEGRATION_ROOT) {
  const fullPath = path.join(INTEGRATION_ROOT, relReceiptPath);
  if (!fs.existsSync(fullPath)) {
    return { verified: false, reason: "receipt_missing", relPath: relReceiptPath };
  }
  let data;
  try {
    data = JSON.parse(fs.readFileSync(fullPath, "utf8"));
  } catch {
    return { verified: false, reason: "receipt_invalid_json", relPath: relReceiptPath };
  }
  const receiptSha = sha256File(fullPath);
  let checkedCount = 0;

  if (Array.isArray(data.files_written)) {
    for (const entry of data.files_written) {
      if (!entry || typeof entry.path !== "string" || typeof entry.sha256 !== "string") continue;
      const target = path.isAbsolute(entry.path)
        ? entry.path
        : path.join(INTEGRATION_ROOT, entry.path);
      if (!fs.existsSync(target) || sha256File(target) !== entry.sha256) {
        return {
          verified: false,
          reason: `digest_mismatch:${entry.path}`,
          relPath: relReceiptPath,
          receiptSha,
        };
      }
      checkedCount += 1;
    }
  } else if (data.artifacts && typeof data.artifacts === "object") {
    for (const [artRel, artSha] of Object.entries(data.artifacts)) {
      if (typeof artSha !== "string" || artSha.length !== 64) continue;
      const candidateA = path.join(baseDirForArtifacts, artRel);
      const candidateB = path.join(INTEGRATION_ROOT, artRel);
      const target = fs.existsSync(candidateA) ? candidateA : candidateB;
      if (!fs.existsSync(target) || sha256File(target) !== artSha) {
        return {
          verified: false,
          reason: `artifact_digest_mismatch:${artRel}`,
          relPath: relReceiptPath,
          receiptSha,
        };
      }
      checkedCount += 1;
    }
  } else if (data.files_sha256 && typeof data.files_sha256 === "object") {
    for (const [fRel, fSha] of Object.entries(data.files_sha256)) {
      if (typeof fSha !== "string" || fSha.length !== 64) continue;
      const target = path.join(INTEGRATION_ROOT, fRel);
      if (!fs.existsSync(target) || sha256File(target) !== fSha) {
        return {
          verified: false,
          reason: `file_digest_mismatch:${fRel}`,
          relPath: relReceiptPath,
          receiptSha,
        };
      }
      checkedCount += 1;
    }
  }

  return {
    verified: checkedCount > 0,
    reason: checkedCount > 0 ? "tree_verified" : "no_file_digests_in_receipt",
    relPath: relReceiptPath,
    receiptSha,
    checkedCount,
    data,
  };
}

// Resolves Live Candidate Evidence strictly from digest-verified on-disk receipts keyed to
// the running tree (`R2-M01`, `R3-M01`). Any missing, unverified, or digest-mismatched
// receipt or artifact yields `unknown` / `Created` (NEVER `passed` from file existence alone).
export function resolveVerifiedCandidateEvidence(expectedGlbSha256 = "", overrides = null) {
  const formal = verifyDiskReceipt("spec/jenevelle_v4/receipt.json", path.join(INTEGRATION_ROOT, "spec/jenevelle_v4"));
  const bench = verifyDiskReceipt("libs/jenevelle/v4_bench/receipt.json");
  const gltf = verifyDiskReceipt("libs/jenevelle/v4_gltf/receipt.json");
  const pub = verifyDiskReceipt("libs/jenevelle/v4_publish/receipt.json");
  const blender = verifyDiskReceipt("tools/jenevelle-v4-blender/export/receipt.json");
  const browserPkg = verifyDiskReceipt("libs/jenevelle/v4_browser/receipt.json");

  const glbExists = fs.existsSync(REAL_GLB_PATH);
  const actualGlbSha = glbExists ? sha256File(REAL_GLB_PATH) : "";
  const metaExists = fs.existsSync(REAL_META_PATH);
  const actualMetaSha = metaExists ? sha256File(REAL_META_PATH) : "";

  const wasmPath = path.join(DEFAULT_BUILD_DIR, "wasm-gc/release/build/v4_bench/v4_bench.wasm");
  const wasmExists = fs.existsSync(wasmPath);
  const actualWasmSha = wasmExists ? sha256File(wasmPath) : "";

  const bridgePath = path.join(DEFAULT_BUILD_DIR, "js/release/build/v4_browser/bridge/bridge.js");
  const bridgeExists = fs.existsSync(bridgePath);
  const actualBridgeSha = bridgeExists ? sha256File(bridgePath) : "";

  const mismatchSet = new Set(Array.isArray(overrides?.forceMismatchArtifacts) ? overrides.forceMismatchArtifacts : []);
  const mismatchHex = "000000000000000000000000000000000000000000000000000000000000beef";

  const receiptVerifiedPassed = (r) => Boolean(r && r.verified && r.data?.verdict === "passed");
  const verifyArtifactByReceipt = (artifactKey, exists, actualSha, primaryReceipt, primarySha, fallbackReceipt = null, fallbackSha = "") => {
    if (!exists || actualSha.length !== 64) return false;
    let sourceReceipt = null;
    let expectedSha = "";
    if (receiptVerifiedPassed(primaryReceipt) && typeof primarySha === "string" && primarySha.length === 64) {
      sourceReceipt = primaryReceipt;
      expectedSha = primarySha;
    } else if (receiptVerifiedPassed(fallbackReceipt) && typeof fallbackSha === "string" && fallbackSha.length === 64) {
      sourceReceipt = fallbackReceipt;
      expectedSha = fallbackSha;
    }
    if (!sourceReceipt || expectedSha.length !== 64) return false;
    if (mismatchSet.has(artifactKey)) expectedSha = mismatchHex;
    return actualSha === expectedSha;
  };

  const glbMatched =
    verifyArtifactByReceipt(
      "asymmetric_rig.glb",
      glbExists,
      actualGlbSha,
      blender,
      blender.data?.asymmetric_rig_sha256 || "",
      browserPkg,
      browserPkg.data?.asymmetric_rig_sha256 || browserPkg.data?.pinned_revision_sha256 || "",
    ) && (!expectedGlbSha256 || actualGlbSha === expectedGlbSha256);

  const metaMatched = verifyArtifactByReceipt(
    "asymmetric_rig_meta.json",
    metaExists,
    actualMetaSha,
    blender,
    blender.data?.asymmetric_rig_meta_sha256 || "",
    browserPkg,
    browserPkg.data?.asymmetric_rig_meta_sha256 || "",
  );

  const wasmMatched = verifyArtifactByReceipt(
    "v4_runtime.wasm",
    wasmExists,
    actualWasmSha,
    browserPkg,
    browserPkg.data?.v4_runtime_wasm_sha256 ||
      browserPkg.data?.moonbit_verification?.release_artifacts?.wasm_gc_runtime?.sha256 ||
      "",
  );

  const bridgeMatched = verifyArtifactByReceipt(
    "v4_browser_bridge.mjs",
    bridgeExists,
    actualBridgeSha,
    browserPkg,
    browserPkg.data?.v4_browser_bridge_sha256 ||
      browserPkg.data?.moonbit_verification?.release_artifacts?.browser_bridge_js?.sha256 ||
      "",
  );

  const formalVerdict =
    formal.verified && formal.data?.evidence_levels?.L3_lean4_veil2?.verdict === "proved"
      ? "proved"
      : "unknown";
  const formalScope = formal.verified
    ? `L3 Lean4/Veil2 model+kernel · spec/jenevelle_v4/receipt.json (${formal.receiptSha.slice(0, 12)}, ${formal.checkedCount} files verified)`
    : `unverified (${formal.reason})`;

  const rowFromReceipt = (id, reqId, r, label) => {
    const v = r.verified && typeof r.data?.verdict === "string" ? r.data.verdict : "unknown";
    const scope = r.verified
      ? `${r.data?.evidence_tier || "L0"} · ${r.relPath} (${r.receiptSha.slice(0, 12)}, ${r.checkedCount} files verified · ${label})`
      : `unknown · ${r.relPath} (${r.reason})`;
    return { id, requirement_id: reqId, verdict: v, scope };
  };

  const evidence = [
    {
      id: "EV-01",
      requirement_id: "SWB4-001",
      verdict: formalVerdict,
      scope: formalScope,
    },
    {
      id: "EV-02",
      requirement_id: "SWB4-022",
      verdict: "unknown",
      scope: "L0/L3 open · implementation refinement tracked separately from model proof",
    },
    rowFromReceipt("EV-03", "SWB4-029", browserPkg, "browser SSR shell"),
    rowFromReceipt("EV-04", "SWB4-041", gltf, "GLB admission & meshopt"),
    rowFromReceipt("EV-05", "SWB4-062", bench, "Phase 0 WasmGC benchmark"),
    rowFromReceipt("EV-06", "SWB4-242", blender, "Blender 5.3.0 export & round-trip"),
    rowFromReceipt("EV-07", "SWB4-245", pub, "publish store & rollback"),
    {
      id: "EV-08",
      requirement_id: "SWB4-025",
      verdict: "unknown",
      scope: "native_webgpu_device_evidence=unknown · headless Linux host lacks native Vulkan WebGPU adapter",
    },
  ];

  const assets = [
    {
      id: "asset-1",
      label: `asymmetric_rig.glb (${actualGlbSha.slice(0, 10)})`,
      kind: "skinned-glb",
      cell_state: glbMatched ? "Sealed" : "Created",
      verdict: glbMatched ? "passed" : "unknown",
    },
    {
      id: "asset-2",
      label: `asymmetric_rig_meta.json (${actualMetaSha.slice(0, 10)})`,
      kind: "blender-meta",
      cell_state: metaMatched ? "Sealed" : "Created",
      verdict: metaMatched ? "passed" : "unknown",
    },
    {
      id: "asset-3",
      label: `v4_runtime.wasm (${actualWasmSha.slice(0, 10)})`,
      kind: "wasm-gc-module",
      cell_state: wasmMatched ? "Sealed" : "Created",
      verdict: wasmMatched ? "passed" : "unknown",
    },
    {
      id: "asset-4",
      label: `v4_browser_bridge.mjs (${actualBridgeSha.slice(0, 10)})`,
      kind: "moonbit-bridge",
      cell_state: bridgeMatched ? "Sealed" : "Created",
      verdict: bridgeMatched ? "passed" : "unknown",
    },
    {
      id: "asset-5",
      label: "spec/jenevelle_v4/receipt.json",
      kind: "formal-receipt",
      cell_state: formal.verified ? "Submitted" : "Created",
      verdict: formalVerdict,
    },
    {
      id: "asset-6",
      label: "libs/jenevelle/v4_bench/receipt.json",
      kind: "bench-receipt",
      cell_state: bench.verified ? "Sealed" : "Created",
      verdict: bench.verified ? (bench.data?.verdict || "unknown") : "unknown",
    },
    {
      id: "asset-7",
      label: "libs/jenevelle/v4_gltf/receipt.json",
      kind: "gltf-receipt",
      cell_state: gltf.verified ? "Sealed" : "Created",
      verdict: gltf.verified ? (gltf.data?.verdict || "unknown") : "unknown",
    },
    {
      id: "asset-8",
      label: "libs/jenevelle/v4_publish/receipt.json",
      kind: "publish-receipt",
      cell_state: pub.verified ? "Sealed" : "Created",
      verdict: pub.verified ? (pub.data?.verdict || "unknown") : "unknown",
    },
    {
      id: "asset-9",
      label: "tools/jenevelle-v4-blender/export/receipt.json",
      kind: "blender-receipt",
      cell_state: blender.verified ? "Sealed" : "Created",
      verdict: blender.verified ? (blender.data?.verdict || "unknown") : "unknown",
    },
    {
      id: "asset-10",
      label: "webgpu_native_device_evidence",
      kind: "gpu-probe",
      cell_state: "Created",
      verdict: "unknown",
    },
  ];

  return {
    verified_at: new Date().toISOString(),
    glb_sha256: actualGlbSha,
    evidence,
    assets,
  };
}

export async function launchBrowser(browserName) {
  const pw = await loadPlaywright();
  const name = String(browserName || "brave").toLowerCase();
  if (name === "brave") {
    if (!fs.existsSync(BRAVE_EXECUTABLE)) {
      throw new Error(`Brave browser executable not found at ${BRAVE_EXECUTABLE}`);
    }
    const browser = await pw.chromium.launch({
      executablePath: BRAVE_EXECUTABLE,
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-dev-shm-usage",
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "brave",
      version: `Brave 158.1.100.62 (Chromium ${browser.version()})`,
      supportsIsMobile: true,
      supportsCdp: true,
    };
  }
  if (name === "chromium") {
    const browser = await pw.chromium.launch({
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-dev-shm-usage",
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "chromium",
      version: `Chromium ${browser.version()}`,
      supportsIsMobile: true,
      supportsCdp: true,
    };
  }
  if (name === "firefox") {
    const browser = await pw.firefox.launch({ headless: true });
    return {
      browser,
      engine: "firefox",
      name: "firefox",
      version: `Firefox ${browser.version()}`,
      supportsIsMobile: false,
      supportsCdp: false,
    };
  }
  if (name === "webkit") {
    const browser = await pw.webkit.launch({ headless: true });
    return {
      browser,
      engine: "webkit",
      name: "webkit",
      version: `WebKit ${browser.version()}`,
      supportsIsMobile: true,
      supportsCdp: false,
    };
  }
  throw new Error(`Unsupported browser: ${browserName}`);
}

export function sha256File(filePath) {
  const hash = crypto.createHash("sha256");
  hash.update(fs.readFileSync(filePath));
  return hash.digest("hex");
}

export function sha256Text(text) {
  return crypto.createHash("sha256").update(text).digest("hex");
}

export function percentile(values, p) {
  if (!values || values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(
    sorted.length - 1,
    Math.max(0, Math.ceil((p / 100) * sorted.length) - 1),
  );
  return Number(sorted[idx].toFixed(3));
}

export function summarizeDistribution(values) {
  if (!values || values.length === 0) {
    return { count: 0, min: 0, p50: 0, p95: 0, p99: 0, max: 0, mean: 0 };
  }
  const sorted = [...values].sort((a, b) => a - b);
  const sum = sorted.reduce((a, b) => a + b, 0);
  return {
    count: sorted.length,
    min: Number(sorted[0].toFixed(3)),
    p50: percentile(sorted, 50),
    p95: percentile(sorted, 95),
    p99: percentile(sorted, 99),
    max: Number(sorted[sorted.length - 1].toFixed(3)),
    mean: Number((sum / sorted.length).toFixed(3)),
  };
}

export function parseViewport(spec, fallback = { width: 1280, height: 720 }) {
  if (!spec) return fallback;
  const m = /^(\d+)x(\d+)$/i.exec(String(spec).trim());
  if (!m) return fallback;
  return { width: Number(m[1]), height: Number(m[2]) };
}

// Browser-side DOM contrast, overflow, and EXACT >=48.0px / >=8.0px touch target audit (R1-M03).
export function domContrastAndLayoutAudit() {
  const parseCssColor = (str) => {
    const m = /rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/.exec(str || "");
    if (!m) return null;
    return { r: Number(m[1]), g: Number(m[2]), b: Number(m[3]), a: m[4] === undefined ? 1 : Number(m[4]) };
  };
  const lum = ({ r, g, b }) => {
    const chan = (c) => {
      const s = c / 255;
      return s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * chan(r) + 0.7152 * chan(g) + 0.0722 * chan(b);
  };
  const contrast = (c1, c2) => {
    const l1 = lum(c1);
    const l2 = lum(c2);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
  };
  const effectiveBg = (el) => {
    let cur = el;
    while (cur && cur.nodeType === 1) {
      const c = parseCssColor(getComputedStyle(cur).backgroundColor);
      if (c && c.a > 0.05) return c;
      cur = cur.parentElement;
    }
    return parseCssColor(getComputedStyle(document.documentElement).backgroundColor) || { r: 7, g: 11, b: 22, a: 1 };
  };
  const isVisible = (el) => {
    if (!el || el.hidden) return false;
    const cs = getComputedStyle(el);
    if (cs.display === "none" || cs.visibility === "hidden" || Number(cs.opacity) === 0) return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };

  const overflowPx = Math.max(0, document.documentElement.scrollWidth - window.innerWidth);

  const textChecks = [];
  const candidates = document.querySelectorAll("h1, h2, h3, p, a, button, label, dt, dd, output, th, td, figcaption, [role='status']");
  for (const el of candidates) {
    if (!isVisible(el)) continue;
    if (el.classList.contains("jv-sr-only")) continue;
    const txt = (el.textContent || "").trim();
    if (!txt) continue;
    const cs = getComputedStyle(el);
    const fg = parseCssColor(cs.color);
    const bg = effectiveBg(el);
    if (!fg || !bg) continue;
    const ratio = contrast(fg, bg);
    const disabled = el.hasAttribute("disabled") || el.getAttribute("aria-disabled") === "true";
    const floor = disabled ? 3.0 : 4.5;
    if (ratio < floor) {
      textChecks.push({
        tag: el.tagName.toLowerCase(),
        id: el.id || "",
        cls: el.className || "",
        text: txt.slice(0, 40),
        ratio: Number(ratio.toFixed(2)),
        floor,
      });
    }
  }

  const uiChecks = [];
  for (const el of document.querySelectorAll("button, [role='tab'], input[type='text']")) {
    if (!isVisible(el)) continue;
    const cs = getComputedStyle(el);
    const bw = parseFloat(cs.borderTopWidth || "0");
    if (bw >= 1) {
      const bc = parseCssColor(cs.borderTopColor);
      const bg = effectiveBg(el.parentElement || el);
      if (bc && bc.a > 0.1 && bg) {
        const ratio = contrast(bc, bg);
        if (ratio < 3.0) {
          uiChecks.push({
            id: el.id || el.textContent.trim().slice(0, 24),
            ratio: Number(ratio.toFixed(2)),
          });
        }
      }
    }
  }

  // Include ALL visible interactive controls including input[type='text'] & open modal controls
  const interactive = Array.from(
    document.querySelectorAll("button, a[href], input[type='range'], input[type='text'], [role='tab'], [role='menuitem']"),
  ).filter((el) => isVisible(el) && !el.classList.contains("jv-skip-link"));

  const boxes = interactive.map((el) => {
    const r = el.getBoundingClientRect();
    return {
      id: el.id || el.getAttribute("data-clip-id") || el.getAttribute("data-checkpoint-index") || el.getAttribute("data-bone") || el.getAttribute("data-surface-link") || el.textContent.trim().slice(0, 24),
      tag: el.tagName.toLowerCase(),
      type: el.getAttribute("type") || "",
      x: r.left,
      y: r.top,
      width: r.width,
      height: r.height,
    };
  });

  // EXACT 48.0 CSS px floor (no 47.5px fudge!)
  const smallTargets = boxes.filter((b) => b.width < 48.0 || b.height < 48.0);
  // EXACT 8.0 CSS px minimum separation (no 7.5px fudge!)
  const gapViolations = [];
  for (let i = 0; i < boxes.length; i += 1) {
    for (let j = i + 1; j < boxes.length; j += 1) {
      const a = boxes[i];
      const b = boxes[j];
      const dx = a.x + a.width <= b.x ? b.x - (a.x + a.width) : b.x + b.width <= a.x ? a.x - (b.x + b.width) : -1;
      const dy = a.y + a.height <= b.y ? b.y - (a.y + a.height) : b.y + b.height <= a.y ? a.y - (b.y + b.height) : -1;
      if (dx < 0 && dy < 0) {
        gapViolations.push({ a: a.id, b: b.id, gap: -1, kind: "overlap" });
      } else {
        const gap = dx >= 0 && dy >= 0 ? Math.max(dx, dy) : dx >= 0 ? dx : dy;
        if (gap < 8.0) {
          gapViolations.push({ a: a.id, b: b.id, gap: Number(gap.toFixed(2)), kind: "tight" });
        }
      }
    }
  }

  // Check CSS thumb dimensions from stylesheet rules (verify >= 48x48 effective thumb)
  let sliderThumbWidthPx = 0;
  let sliderThumbHeightPx = 0;
  for (const sheet of Array.from(document.styleSheets || [])) {
    let rules = [];
    try {
      rules = Array.from(sheet.cssRules || []);
    } catch {
      continue;
    }
    for (const rule of rules) {
      const sel = String(rule.selectorText || "");
      if (sel.includes("-webkit-slider-thumb") || sel.includes("-moz-range-thumb")) {
        const w = parseFloat(rule.style?.width || "0");
        const h = parseFloat(rule.style?.height || "0");
        if (w > sliderThumbWidthPx) sliderThumbWidthPx = w;
        if (h > sliderThumbHeightPx) sliderThumbHeightPx = h;
      }
    }
  }

  return {
    overflowPx,
    interactiveCount: boxes.length,
    smallTargets,
    gapViolations,
    sliderThumbCssPx: { width: sliderThumbWidthPx, height: sliderThumbHeightPx },
    textContrastFailures: textChecks,
    uiContrastFailures: uiChecks,
  };
}
