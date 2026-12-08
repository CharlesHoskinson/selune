// Shared hermetic runtime resolver, live Chromium WebGL2/Dawn harness,
// real dual-prelude `moon prove` runner, and Quint runner for SWB6-001..090.
// Works BOTH inside the full repository checkout AND inside DrWatt's isolated
// `/tmp/drwatt-{incremental,revision}-*/project/` snapshot (with zero `.git` dependency).

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const ACCEPT_DIR = path.dirname(__filename);
export const CHANGE_DIR = path.resolve(ACCEPT_DIR, "../..");
export const INPUTS_DIR = path.join(CHANGE_DIR, "checks/inputs");
const ANCESTOR_REPO = path.resolve(CHANGE_DIR, "../../..");

const HAS_LIVE_REPO = fs.existsSync(
  path.join(ANCESTOR_REPO, "libs/jenevelle/runtime/index.mjs"),
);

export const IS_DRWATT_ISOLATED_SNAPSHOT = !HAS_LIVE_REPO;
export const RUNTIME_DIR = HAS_LIVE_REPO
  ? path.join(ANCESTOR_REPO, "libs/jenevelle/runtime")
  : path.join(INPUTS_DIR, "runtime");
export const V6_PROOFS_DIR = HAS_LIVE_REPO
  ? path.join(ANCESTOR_REPO, "libs/jenevelle/v6_proofs")
  : path.join(INPUTS_DIR, "v6_proofs");
export const MOON_ROOT_DIR = HAS_LIVE_REPO
  ? path.join(ANCESTOR_REPO, "libs/jenevelle")
  : path.join(INPUTS_DIR, "v6_proofs");
export const MOON_PROVE_TARGET_PKG = HAS_LIVE_REPO ? "v6_proofs" : ".";
export const BUNDLER_PATH = HAS_LIVE_REPO &&
  fs.existsSync(path.join(os.homedir(), "workflowskills/skills/animation-demo/scripts/bundle_file_demo.mjs"))
  ? path.join(os.homedir(), "workflowskills/skills/animation-demo/scripts/bundle_file_demo.mjs")
  : path.join(INPUTS_DIR, "bundler/bundle_file_demo.mjs");
export const QUINT_DIR = path.join(CHANGE_DIR, "quint");

const MANIFEST_PATH = path.join(INPUTS_DIR, "MANIFEST.sha256");

export function sha256Bytes(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

export function verifyInputsIntegrity() {
  if (!fs.existsSync(MANIFEST_PATH)) {
    throw new Error(`Missing hermetic inputs manifest: ${MANIFEST_PATH}`);
  }
  const lines = fs
    .readFileSync(MANIFEST_PATH, "utf8")
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  for (const line of lines) {
    const m = /^([0-9a-f]{64})\s+(.+)$/.exec(line);
    if (!m) throw new Error(`Malformed MANIFEST.sha256 line: ${line}`);
    const [, expected, rel] = m;
    const snapFile = path.join(INPUTS_DIR, rel);
    if (!fs.existsSync(snapFile)) {
      throw new Error(`Missing mirrored snapshot file: ${rel}`);
    }
    const snapHash = sha256Bytes(fs.readFileSync(snapFile));
    if (snapHash !== expected) {
      throw new Error(`Snapshot integrity mismatch for ${rel}: expected ${expected}, got ${snapHash}`);
    }
  }
  return sha256Bytes(fs.readFileSync(MANIFEST_PATH));
}

export function resolveProvenanceTree() {
  if (HAS_LIVE_REPO) {
    try {
      return execFileSync("git", ["-C", ANCESTOR_REPO, "rev-parse", "HEAD^{tree}"], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    } catch (_) {
      // Fall through to deterministic manifest digest when .git is absent.
    }
  }
  return `snapshot-${verifyInputsIntegrity().slice(0, 40)}`;
}

export async function importRuntimeModule(relPath) {
  verifyInputsIntegrity();
  const full = path.join(RUNTIME_DIR, relPath);
  if (!fs.existsSync(full)) {
    throw new Error(`Runtime module not found: ${full}`);
  }
  return import(pathToFileURL(full).href);
}

// --- Real Playwright / Chromium Live Browser Runner ---

let cachedPlaywright = null;

export async function loadPlaywright() {
  if (cachedPlaywright) return cachedPlaywright;
  const candidates = [
    process.env.PLAYWRIGHT_CORE_PATH || "",
    "playwright",
    "playwright-core",
    path.join(os.homedir(), ".local/share/playwright/node_modules/playwright/index.js"),
    "/usr/lib/node_modules/playwright/index.js",
    "/usr/local/lib/node_modules/playwright/index.js",
  ].filter(Boolean);
  const uvToolsDir = path.join(os.homedir(), ".local/share/uv/tools");
  if (fs.existsSync(uvToolsDir)) {
    for (const tool of fs.readdirSync(uvToolsDir).sort()) {
      const libDir = path.join(uvToolsDir, tool, "lib");
      if (!fs.existsSync(libDir)) continue;
      for (const pyVer of fs.readdirSync(libDir).sort()) {
        const cand = path.join(libDir, pyVer, "site-packages/playwright/driver/package/index.mjs");
        if (fs.existsSync(cand)) candidates.push(cand);
      }
    }
  }
  for (const cand of candidates) {
    try {
      const spec = cand.startsWith("/") ? pathToFileURL(cand).href : cand;
      const mod = await import(spec);
      const pw = mod?.chromium ? mod : mod?.default?.chromium ? mod.default : null;
      if (pw) {
        cachedPlaywright = pw;
        return pw;
      }
    } catch (_) {
      // Next candidate
    }
  }
  throw new Error("Playwright Chromium driver not found");
}

export function resolveChromiumExecutable(pw) {
  try {
    const p = pw.chromium.executablePath();
    if (p && fs.existsSync(p)) return p;
  } catch (_) {}
  for (const base of [
    path.join(os.homedir(), ".cache/ms-playwright"),
    path.join(os.homedir(), ".cache/scrapling-browsers"),
  ]) {
    if (!fs.existsSync(base)) continue;
    for (const dir of fs.readdirSync(base).filter((d) => d.startsWith("chromium-")).sort().reverse()) {
      for (const rel of ["chrome-linux64/chrome", "chrome-linux/chrome"]) {
        const cand = path.join(base, dir, rel);
        if (fs.existsSync(cand)) return cand;
      }
    }
  }
  return undefined;
}

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".glb": "model/gltf-binary",
};

const STRICT_CSP =
  "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self' data: blob:";

let cachedLoopback = null;

function probeLoopbackHost() {
  if (cachedLoopback) return Promise.resolve(cachedLoopback);
  return new Promise((resolve) => {
    const tryHost = (host, urlHost, fallback) => {
      const testSrv = http.createServer((_, res) => res.end("ok"));
      testSrv.on("error", () => fallback());
      testSrv.listen(0, host, async () => {
        const port = testSrv.address().port;
        try {
          const r = await fetch(`http://${urlHost}:${port}/`, {
            signal: AbortSignal.timeout(350),
          });
          testSrv.close();
          if (r.ok) {
            cachedLoopback = { host, urlHost };
            resolve(cachedLoopback);
            return;
          }
        } catch (_) {
          testSrv.close();
        }
        fallback();
      });
    };
    tryHost("::1", "[::1]", () =>
      tryHost("127.0.0.1", "127.0.0.1", () => {
        cachedLoopback = { host: "::1", urlHost: "[::1]" };
        resolve(cachedLoopback);
      }),
    );
  });
}

export async function withChromiumRuntimePage(options, callback) {
  if (typeof options === "function") {
    callback = options;
    options = {};
  }
  verifyInputsIntegrity();
  const { host: loopbackHost, urlHost: loopbackUrlHost } = await probeLoopbackHost();
  const enableWebGPU = Boolean(options.enableWebGPU);
  const extraFiles = options.extraFiles || {};
  const html =
    options.html ||
    `<!doctype html><html><head><meta charset="utf-8"><title>Jenevelle Check</title></head><body><canvas id="c" width="${options.width || 128}" height="${options.height || 128}"></canvas></body></html>`;

  const server = http.createServer((req, res) => {
    const urlPath = (req.url || "/").split("?")[0];
    if (urlPath === "/" || urlPath === "/index.html") {
      res.writeHead(200, {
        "Content-Type": MIME_TYPES[".html"],
        "Content-Security-Policy": STRICT_CSP,
      });
      res.end(html);
      return;
    }
    if (Object.prototype.hasOwnProperty.call(extraFiles, urlPath)) {
      const ext = path.extname(urlPath);
      res.writeHead(200, {
        "Content-Type": MIME_TYPES[ext] || "application/octet-stream",
        "Content-Security-Policy": STRICT_CSP,
      });
      res.end(extraFiles[urlPath]);
      return;
    }
    if (urlPath.startsWith("/runtime/")) {
      const rel = urlPath.slice("/runtime/".length);
      if (rel.includes("..")) {
        res.writeHead(403);
        res.end("forbidden");
        return;
      }
      const fp = path.join(RUNTIME_DIR, rel);
      if (fs.existsSync(fp) && fs.statSync(fp).isFile()) {
        const ext = path.extname(fp);
        res.writeHead(200, {
          "Content-Type": MIME_TYPES[ext] || "application/octet-stream",
          "Content-Security-Policy": STRICT_CSP,
        });
        res.end(fs.readFileSync(fp));
        return;
      }
    }
    res.writeHead(404);
    res.end("not found");
  });

  await new Promise((resolve) => server.listen(0, loopbackHost, resolve));
  const port = server.address().port;
  const baseUrl = `http://${loopbackUrlHost}:${port}`;
  const pw = await loadPlaywright();
  const executablePath = resolveChromiumExecutable(pw);
  const args = [
    "--no-sandbox",
    "--disable-dev-shm-usage",
    "--ignore-gpu-blocklist",
    "--enable-webgl",
    "--use-gl=angle",
    "--use-angle=swiftshader",
  ];
  if (enableWebGPU) {
    args.push("--enable-unsafe-webgpu", "--enable-features=Vulkan", "--use-vulkan=swiftshader");
  }
  const browser = await pw.chromium.launch({
    ...(executablePath ? { executablePath } : {}),
    headless: true,
    args,
  });

  try {
    const page = await browser.newPage({ viewport: { width: options.width || 128, height: options.height || 128 } });
    const consoleErrors = [];
    const pageErrors = [];
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("pageerror", (err) => pageErrors.push(err.message));
    await page.goto(`${baseUrl}/`, { waitUntil: "load", timeout: 15000 });
    return await callback({ page, baseUrl, consoleErrors, pageErrors });
  } finally {
    await browser.close();
    server.close();
  }
}

// --- Real Dual-Prelude `moon prove` Execution (keyed by exact v6_proofs source SHA-256!) ---

function computeDirHash(dir) {
  const files = fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".mbt") || f.endsWith(".mbtp") || f === "moon.pkg")
    .sort();
  const h = crypto.createHash("sha256");
  for (const f of files) {
    h.update(f);
    h.update("\0");
    h.update(fs.readFileSync(path.join(dir, f)));
    h.update("\0");
  }
  return h.digest("hex");
}

export function runRealDualPreludeMoonProve(requiredKernelSym) {
  verifyInputsIntegrity();
  const kernelsSrc = fs.readFileSync(path.join(V6_PROOFS_DIR, "v6_kernels.mbt"), "utf8");
  if (!kernelsSrc.includes(`pub fn ${requiredKernelSym}`)) {
    throw new Error(`Missing proved kernel ${requiredKernelSym} in v6_proofs/v6_kernels.mbt`);
  }
  const sourceHash = computeDirHash(V6_PROOFS_DIR);
  const cacheDir = path.join(os.tmpdir(), "jenevelle-v6-moon-prove-cache");
  fs.mkdirSync(cacheDir, { recursive: true });
  const receiptFile = path.join(cacheDir, `${sourceHash}.json`);

  if (fs.existsSync(receiptFile)) {
    const cached = JSON.parse(fs.readFileSync(receiptFile, "utf8"));
    if (cached.ok === true && cached.sourceHash === sourceHash && cached.mathGoals >= 56 && cached.machineGoals >= 56) {
      return cached;
    }
  }

  const moonBin = fs.existsSync(path.join(os.homedir(), ".moon/bin/moon"))
    ? path.join(os.homedir(), ".moon/bin/moon")
    : "moon";
  const envBase = {
    ...process.env,
    PATH: `${path.join(os.homedir(), ".moon/bin")}:${path.join(os.homedir(), ".local/bin")}:${process.env.PATH || ""}`,
    LC_ALL: "C",
    TZ: "UTC",
  };
  const workTmp = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-prove-run-"));
  try {
    const argsCommon = HAS_LIVE_REPO
      ? ["prove", "--frozen", "--deny-warn", "--jobs", "2"]
      : ["prove", "--deny-warn", "--jobs", "2"];

    const mathOut = execFileSync(
      moonBin,
      [...argsCommon, "--target-dir", path.join(workTmp, "math"), MOON_PROVE_TARGET_PKG],
      { cwd: MOON_ROOT_DIR, env: envBase, encoding: "utf8", timeout: 120000 },
    );
    const machineOut = execFileSync(
      moonBin,
      [...argsCommon, "--target-dir", path.join(workTmp, "machine"), MOON_PROVE_TARGET_PKG],
      {
        cwd: MOON_ROOT_DIR,
        env: {
          ...envBase,
          MOON_PROVE_PRELUDE_OVERRIDE: path.join(os.homedir(), ".moon/lib/prelude_proof_machine_int"),
        },
        encoding: "utf8",
        timeout: 120000,
      },
    );

    const parseGoals = (txt) => {
      const m = /(\d+)\s+goals proved/.exec(txt);
      return m ? Number(m[1]) : 0;
    };
    const mathGoals = parseGoals(mathOut);
    const machineGoals = parseGoals(machineOut);
    if (mathGoals < 56 || machineGoals < 56) {
      throw new Error(`moon prove goal count below 56: math=${mathGoals}, machine=${machineGoals}`);
    }
    const receipt = {
      ok: true,
      sourceHash,
      mathGoals,
      machineGoals,
      preludeMath: "default",
      preludeMachine: "prelude_proof_machine_int",
    };
    fs.writeFileSync(receiptFile, JSON.stringify(receipt), "utf8");
    return receipt;
  } finally {
    fs.rmSync(workTmp, { recursive: true, force: true });
  }
}

// --- Real Quint L1 Single-Requirement Check ---

export function runRealQuintInvariant(mainFile, mainModule, invariantName, witnessInv, mutantFile, mutantModule) {
  const quintBin = fs.existsSync(path.join(os.homedir(), ".local/bin/quint"))
    ? path.join(os.homedir(), ".local/bin/quint")
    : "quint";
  const mainPath = path.join(QUINT_DIR, mainFile);
  const mutPath = path.join(QUINT_DIR, "mutants", mutantFile);
  const env = {
    ...process.env,
    PATH: `${path.join(os.homedir(), ".local/bin")}:${process.env.PATH || ""}`,
    LC_ALL: "C",
    TZ: "UTC",
  };
  const tmpOut = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-quint-chk-"));
  try {
    // 1. Positive safety invariant must PASS (exit 0)
    execFileSync(
      quintBin,
      ["run", mainPath, `--main=${mainModule}`, `--invariant=${invariantName}`, "--max-samples=400", "--max-steps=16", "--seed=0x21296517", `--out=${path.join(tmpOut, "inv.json")}`],
      { env, encoding: "utf8", timeout: 45000, stdio: ["ignore", "pipe", "pipe"] },
    );
    // 2. Witness must be REACHABLE (not(witness) exits non-zero with violation!)
    let witnessReached = false;
    try {
      execFileSync(
        quintBin,
        ["run", mainPath, `--main=${mainModule}`, `--invariant=${witnessInv}`, "--max-samples=400", "--max-steps=16", "--seed=0x21296517", `--out=${path.join(tmpOut, "wit.json")}`],
        { env, encoding: "utf8", timeout: 45000, stdio: ["ignore", "pipe", "pipe"] },
      );
    } catch (_) {
      witnessReached = true;
    }
    if (!witnessReached) throw new Error(`Quint witness ${witnessInv} was NOT reached`);
    // 3. Single-fault mutant must be KILLED (exits non-zero!)
    let mutantKilled = false;
    try {
      execFileSync(
        quintBin,
        ["run", mutPath, `--main=${mutantModule}`, `--invariant=${invariantName}`, "--max-samples=400", "--max-steps=16", "--seed=0x21296517", `--out=${path.join(tmpOut, "mut.json")}`],
        { env, encoding: "utf8", timeout: 45000, stdio: ["ignore", "pipe", "pipe"] },
      );
    } catch (_) {
      mutantKilled = true;
    }
    if (!mutantKilled) throw new Error(`Quint mutant ${mutantFile} survived invariant ${invariantName}`);
    return { ok: true, invariantName, witnessReached, mutantKilled };
  } finally {
    fs.rmSync(tmpOut, { recursive: true, force: true });
  }
}

// --- Real TypeScript Compiler Helper ---

export function resolveTscBin() {
  const candidates = [
    process.env.JENEVELLE_TSC_BIN || "",
    path.join(os.homedir(), ".local/bin/tsc"),
    path.join(os.homedir(), ".cache/moriarty-delivery-tools/node_modules/.bin/tsc"),
    path.join(os.homedir(), ".local/share/silverfire/testnet-wallets/node_modules/.bin/tsc"),
    "/usr/local/bin/tsc",
    "/usr/bin/tsc",
  ].filter(Boolean);
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  const npmCache = path.join(os.homedir(), ".npm/_npx");
  if (fs.existsSync(npmCache)) {
    for (const d of fs.readdirSync(npmCache)) {
      const c = path.join(npmCache, d, "node_modules/.bin/tsc");
      if (fs.existsSync(c)) return c;
    }
  }
  return null;
}

// --- Minimal Deterministic Valid GLB Fixture Builder for Live Browser Tests ---

export function buildMinimalIndexedTriangleGlb(opts = {}) {
  const baseColorFactor = opts.baseColorFactor || [0.95, 0.25, 0.2, 1.0];
  const translateX = opts.translateX || 0;
  const positions = new Float32Array([
    -0.8 + translateX, -0.7, 0.0,
     0.8 + translateX, -0.7, 0.0,
     0.0 + translateX,  0.8, 0.0,
  ]);
  const normals = new Float32Array([
    0, 0, 1,
    0, 0, 1,
    0, 0, 1,
  ]);
  const uvs = new Float32Array([
    0, 0,
    1, 0,
    0.5, 1,
  ]);
  const indices = new Uint16Array([0, 1, 2]);
  const posBytes = Buffer.from(positions.buffer);
  const normBytes = Buffer.from(normals.buffer);
  const uvBytes = Buffer.from(uvs.buffer);
  const idxBytes = Buffer.from(indices.buffer);
  const idxPad = (4 - (idxBytes.length % 4)) % 4;
  const binChunk = Buffer.concat([posBytes, normBytes, uvBytes, idxBytes, Buffer.alloc(idxPad)]);

  const material = {
    name: opts.materialName || "audit_mat",
    pbrMetallicRoughness: {
      baseColorFactor,
      metallicFactor: opts.metallicFactor ?? 0.1,
      roughnessFactor: opts.roughnessFactor ?? 0.4,
    },
    ...(opts.unlit ? { extensions: { KHR_materials_unlit: {} } } : {}),
    ...(opts.sheen ? { extensions: { KHR_materials_sheen: opts.sheen } } : {}),
    ...(opts.specular ? { extensions: { KHR_materials_specular: opts.specular } } : {}),
    ...(opts.clearcoat ? { extensions: { KHR_materials_clearcoat: opts.clearcoat } } : {}),
  };

  const gltf = {
    asset: { version: "2.0" },
    ...(opts.unlit ? { extensionsUsed: ["KHR_materials_unlit"] } : {}),
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ name: opts.nodeName || "tri", mesh: 0 }],
    meshes: [
      {
        name: "tri_mesh",
        primitives: [
          {
            attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 },
            indices: 3,
            material: 0,
          },
        ],
      },
    ],
    materials: [material],
    buffers: [{ byteLength: binChunk.length }],
    bufferViews: [
      { buffer: 0, byteOffset: 0, byteLength: posBytes.length, target: 34962 },
      { buffer: 0, byteOffset: posBytes.length, byteLength: normBytes.length, target: 34962 },
      { buffer: 0, byteOffset: posBytes.length + normBytes.length, byteLength: uvBytes.length, target: 34962 },
      { buffer: 0, byteOffset: posBytes.length + normBytes.length + uvBytes.length, byteLength: idxBytes.length, target: 34963 },
    ],
    accessors: [
      {
        bufferView: 0,
        componentType: 5126,
        count: 3,
        type: "VEC3",
        min: [-0.8 + translateX, -0.7, 0],
        max: [0.8 + translateX, 0.8, 0],
      },
      { bufferView: 1, componentType: 5126, count: 3, type: "VEC3" },
      { bufferView: 2, componentType: 5126, count: 3, type: "VEC2" },
      { bufferView: 3, componentType: 5123, count: 3, type: "SCALAR" },
    ],
  };

  let jsonBuf = Buffer.from(JSON.stringify(gltf), "utf8");
  const jsonPad = (4 - (jsonBuf.length % 4)) % 4;
  if (jsonPad) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jsonPad, 0x20)]);

  const totalLen = 12 + 8 + jsonBuf.length + 8 + binChunk.length;
  const out = Buffer.alloc(totalLen);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(totalLen, 8);
  out.writeUInt32LE(jsonBuf.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16);
  jsonBuf.copy(out, 20);
  const binOff = 20 + jsonBuf.length;
  out.writeUInt32LE(binChunk.length, binOff);
  out.writeUInt32LE(0x004e4942, binOff + 4);
  binChunk.copy(out, binOff + 8);
  return new Uint8Array(out);
}
