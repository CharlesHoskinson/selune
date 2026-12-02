// Header-capable local HTTP server for Selune browser signer routes & E2E verification
// (WASM-SIGN-022, 023, 035, 040).
// Serves:
//   1. Signer origin (default http://localhost:<signerPort>):
//      - /web/signer.html : StrictTopLevelSigner headers (COOP/COEP/CORP/OAC/CSP frame-ancestors 'none')
//      - /web/frame.html  : CrossOriginIsolatedFrame headers (COEP/CORP cross-origin/OAC/CSP exact frame-ancestors allowlist)
//      - /src/*.mjs, /dist/*.mjs, /web/*.mjs : COEP require-corp + CORP same-origin + strict CSP
//   2. dApp origin (default http://127.0.0.1:<dappPort>):
//      - Enforcing COOP/COEP parent hosting /web/dapp_harness.html and /nested_frame_wrapper.html
//   3. Unlisted attacker origin (default http://127.0.0.1:<unlistedPort>):
//      - Used to test CSP frame-ancestors blocking on unlisted outer and intermediate ancestors
//   4. Headerless static client origin (default http://localhost:<staticPort>):
//      - Serves /web/static_client.html WITHOUT isolation headers to verify StaticPublicClient downgrade & refusal

import crypto from "node:crypto";
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");

export const WORKER_CLOSURE_ASSETS = Object.freeze([
  "src/argon2id.mjs",
  "src/envelope.mjs",
  "src/framing.mjs",
  "src/opfs_wal.mjs",
  "src/p256_custody.mjs",
  "src/p256_enrollment_worker.mjs",
  "src/signing_core.mjs",
  "src/signing_worker.mjs",
  "src/types.mjs",
  "src/wasm_loader.mjs",
  "src/webauthn_prf.mjs",
  "dist/wasm_bytes.mjs",
  "dist/crypto_wasm_signer.wasm",
]);

const STATIC_IMPORT_RE = /(?:^|\n)\s*import\s+(?:[^'"]*?\s+from\s+)?["']([^"']+)["']/g;

export function verifyWorkerClosureCompleteness(closureAssets = WORKER_CLOSURE_ASSETS, rootDir = PKG_ROOT) {
  const allowed = new Set(closureAssets);
  const missingImports = [];
  const missingFiles = [];
  const checkedEdges = [];

  for (const rel of closureAssets) {
    const full = path.join(rootDir, rel);
    if (!fs.existsSync(full)) {
      missingFiles.push(rel);
      continue;
    }
    if (!rel.endsWith(".mjs")) continue;
    const src = fs.readFileSync(full, "utf8");
    for (const match of src.matchAll(STATIC_IMPORT_RE)) {
      const spec = match[1];
      if (!spec.startsWith(".")) {
        missingImports.push({ from: rel, specifier: spec, reason: "non_relative_worker_import" });
        continue;
      }
      const resolved = path.relative(rootDir, path.resolve(path.dirname(full), spec)).replace(/\\/g, "/");
      checkedEdges.push({ from: rel, to: resolved });
      if (!allowed.has(resolved)) {
        missingImports.push({ from: rel, specifier: spec, resolved, reason: "outside_pinned_closure" });
      }
    }
  }

  return {
    complete: missingFiles.length === 0 && missingImports.length === 0,
    assetCount: closureAssets.length,
    checkedEdgesCount: checkedEdges.length,
    missingFiles,
    missingImports,
  };
}

const fileHashCache = new Map();

export function getStaticAssetSha256(fullPath) {
  const st = fs.statSync(fullPath);
  const cached = fileHashCache.get(fullPath);
  if (cached && cached.mtimeMs === st.mtimeMs && cached.size === st.size) {
    return cached.sha256;
  }
  const sha256 = crypto.createHash("sha256").update(fs.readFileSync(fullPath)).digest("hex");
  fileHashCache.set(fullPath, { mtimeMs: st.mtimeMs, size: st.size, sha256 });
  return sha256;
}

export function computeWorkerAssetBundleSha256() {
  const h = crypto.createHash("sha256");
  for (const rel of WORKER_CLOSURE_ASSETS) {
    const full = path.join(PKG_ROOT, rel);
    const fsha = getStaticAssetSha256(full);
    h.update(`${rel}\0${fsha}\n`);
  }
  return h.digest("hex");
}

const IMMUTABLE_CACHE_CONTROL = "public, max-age=31536000, immutable";
const STATIC_HASHED_EXTS = new Set([".mjs", ".wasm"]);
const HASHED_PATH_RE = /^\/v\/([0-9a-f]{16,64})(\/(?:src|dist)\/.+)$/;
const HASH_PARAM_RE = /^[0-9a-f]{16,64}$/;

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".css": "text/css; charset=utf-8",
};

export function buildTopLevelSignerHeaders() {
  return {
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Embedder-Policy": "require-corp",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Origin-Agent-Cluster": "?1",
    "Content-Security-Policy":
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'",
    "Cache-Control": "no-store",
  };
}

export function buildFrameSignerHeaders(allowedFrameAncestors) {
  const allowlist =
    Array.isArray(allowedFrameAncestors) && allowedFrameAncestors.length > 0
      ? allowedFrameAncestors.join(" ")
      : "'none'";
  return {
    "Cross-Origin-Embedder-Policy": "require-corp",
    "Cross-Origin-Resource-Policy": "cross-origin",
    "Origin-Agent-Cluster": "?1",
    "Content-Security-Policy":
      `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; frame-ancestors ${allowlist}`,
    "Cache-Control": "no-store",
  };
}

export function buildWorkerAndAssetHeaders({ immutable = false } = {}) {
  return {
    "Cross-Origin-Embedder-Policy": "require-corp",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Content-Security-Policy":
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'",
    "Cache-Control": immutable ? IMMUTABLE_CACHE_CONTROL : "no-store",
  };
}

const SIGNER_HTML_FILE = path.resolve(PKG_ROOT, "web/signer.html");
const FRAME_HTML_FILE = path.resolve(PKG_ROOT, "web/frame.html");

export function isCanonicalUrlPath(rawUrlPath) {
  if (typeof rawUrlPath !== "string" || !rawUrlPath.startsWith("/")) return false;
  if (rawUrlPath.includes("\0") || rawUrlPath.includes("\\")) return false;
  // Reject double slashes, dot segments, and percent-encoded dots/slashes/backslashes/nulls
  if (/\/\/|%2e|%2f|%5c|%00/i.test(rawUrlPath)) return false;
  const segments = rawUrlPath.split("/");
  for (const seg of segments) {
    if (seg === "." || seg === "..") return false;
  }
  let decoded;
  try {
    decoded = decodeURIComponent(rawUrlPath);
  } catch {
    return false;
  }
  if (decoded !== rawUrlPath) return false;
  if (decoded.includes("\0") || decoded.includes("\\") || decoded.includes("..") || decoded.includes("//")) {
    return false;
  }
  return true;
}

function safeResolvePkgFile(urlPathname) {
  const rawPath = String(urlPathname ?? "").split("?")[0];
  if (!isCanonicalUrlPath(rawPath)) return null;
  const rel = rawPath === "/" ? "web/signer.html" : rawPath.slice(1);
  const full = path.resolve(PKG_ROOT, rel);
  if (!full.startsWith(PKG_ROOT + path.sep) && full !== PKG_ROOT) return null;
  if (!fs.existsSync(full) || !fs.statSync(full).isFile()) return null;
  return full;
}

function listenServer(server, host, port = 0) {
  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, host, () => {
      const addr = server.address();
      resolve(addr.port);
    });
  });
}

function closeServer(server) {
  return new Promise((resolve) => {
    if (!server) return resolve();
    server.close(() => resolve());
  });
}

export async function startSignerTestCluster(options = {}) {
  const signerHost = options.signerHost ?? "localhost";
  const dappHost = options.dappHost ?? "127.0.0.1";
  let allowedFrameAncestors = [];

  // 1. dApp origin server (127.0.0.1)
  const dappServer = http.createServer((req, res) => {
    const urlPath = (req.url ?? "/").split("?")[0];
    if (urlPath === "/nested_intermediate.html") {
      // Used to test intermediate ancestor checks under frame-ancestors
      const target = new URL(req.url, "http://127.0.0.1").searchParams.get("target") ?? "";
      res.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Cross-Origin-Embedder-Policy": "require-corp",
        "Cross-Origin-Resource-Policy": "cross-origin",
        "Cache-Control": "no-store",
      });
      res.end(`<!doctype html><html><body><iframe id="inner" src="${target.replace(/"/g, "&quot;")}" allow="cross-origin-isolated"></iframe></body></html>`);
      return;
    }

    const file = safeResolvePkgFile(urlPath === "/" ? "/web/dapp_harness.html" : urlPath);
    if (!file) {
      res.writeHead(404, { "Content-Type": "text/plain" });
      res.end("Not found");
      return;
    }
    const ext = path.extname(file);
    res.writeHead(200, {
      "Content-Type": MIME_TYPES[ext] ?? "application/octet-stream",
      "Cross-Origin-Opener-Policy": "same-origin",
      "Cross-Origin-Embedder-Policy": "require-corp",
      "Cross-Origin-Resource-Policy": "same-origin",
      "Cache-Control": "no-store",
    });
    fs.createReadStream(file).pipe(res);
  });

  // 2. Unlisted origin server (127.0.0.1 on distinct port) for frame-ancestors negative tests
  const unlistedServer = http.createServer((req, res) => {
    const u = new URL(req.url ?? "/", "http://127.0.0.1");
    const target = u.searchParams.get("target") ?? "";
    res.writeHead(200, {
      "Content-Type": "text/html; charset=utf-8",
      "Cross-Origin-Opener-Policy": "same-origin",
      "Cross-Origin-Embedder-Policy": "require-corp",
      "Cross-Origin-Resource-Policy": "cross-origin",
      "Cache-Control": "no-store",
    });
    res.end(`<!doctype html><html><body><h1>Unlisted Origin</h1><iframe id="blocked-frame" src="${target.replace(/"/g, "&quot;")}" allow="cross-origin-isolated"></iframe></body></html>`);
  });

  // 3. Headerless StaticPublicClient server (no COOP/COEP/CORP/OAC/CSP isolation headers)
  const staticServer = http.createServer((req, res) => {
    const urlPath = (req.url ?? "/").split("?")[0];
    const file = safeResolvePkgFile(urlPath === "/" ? "/web/static_client.html" : urlPath);
    if (!file) {
      res.writeHead(404, { "Content-Type": "text/plain" });
      res.end("Not found");
      return;
    }
    const ext = path.extname(file);
    res.writeHead(200, {
      "Content-Type": MIME_TYPES[ext] ?? "application/octet-stream",
      "Cache-Control": "no-store",
    });
    fs.createReadStream(file).pipe(res);
  });

  // 4. Signer origin server (localhost) with exact Top-Level vs Frame vs Worker headers
  const signerServer = http.createServer((req, res) => {
    const rawReqUrl = req.url ?? "/";
    const qIdx = rawReqUrl.indexOf("?");
    const urlPath = qIdx >= 0 ? rawReqUrl.slice(0, qIdx) : rawReqUrl;
    if (!isCanonicalUrlPath(urlPath)) {
      res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
      res.end("Not found");
      return;
    }
    // Serve runtime frame allowlist ES module synchronized with HTTP CSP frame-ancestors (always no-store)
    if (urlPath === "/web/frame_allowlist.mjs") {
      res.writeHead(200, {
        "Content-Type": MIME_TYPES[".mjs"],
        ...buildWorkerAndAssetHeaders({ immutable: false }),
      });
      res.end(`export const SERVED_ALLOWED_FRAME_ANCESTORS = Object.freeze(${JSON.stringify(allowedFrameAncestors)});\n`);
      return;
    }

    // Content-hashed immutable static asset path: /v/<sha256_prefix>/(src|dist)/*.{mjs,wasm}
    // Strictly excludes HTML documents and dynamic modules; stale/mismatched hash fails closed (404 no-store).
    const hashedPathMatch = urlPath.match(HASHED_PATH_RE);
    if (hashedPathMatch) {
      const requestedHash = hashedPathMatch[1];
      const innerPath = hashedPathMatch[2];
      const file = safeResolvePkgFile(innerPath);
      if (!file) {
        res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
        res.end("Not found");
        return;
      }
      const ext = path.extname(file);
      if (!STATIC_HASHED_EXTS.has(ext)) {
        res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
        res.end("Not found");
        return;
      }
      const fileSha256 = getStaticAssetSha256(file);
      const bundleSha256 = computeWorkerAssetBundleSha256();
      if (!bundleSha256.startsWith(requestedHash) && !fileSha256.startsWith(requestedHash)) {
        res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
        res.end("Content hash mismatch");
        return;
      }
      res.writeHead(200, {
        "Content-Type": MIME_TYPES[ext] ?? "application/octet-stream",
        ETag: `"${fileSha256}"`,
        ...buildWorkerAndAssetHeaders({ immutable: true }),
      });
      fs.createReadStream(file).pipe(res);
      return;
    }

    const file = safeResolvePkgFile(urlPath);
    if (!file) {
      res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
      res.end("Not found");
      return;
    }
    const ext = path.extname(file);
    // Select security headers strictly from the normalized resolved file path, NEVER raw urlPath
    let headers;
    if (file === SIGNER_HTML_FILE) {
      headers = buildTopLevelSignerHeaders();
    } else if (file === FRAME_HTML_FILE) {
      headers = buildFrameSignerHeaders(allowedFrameAncestors);
    } else if (STATIC_HASHED_EXTS.has(ext)) {
      let immutable = false;
      let etag = null;
      if (qIdx >= 0) {
        const vParam = new URLSearchParams(rawReqUrl.slice(qIdx + 1)).get("v");
        if (vParam && HASH_PARAM_RE.test(vParam)) {
          const fileSha256 = getStaticAssetSha256(file);
          const bundleSha256 = computeWorkerAssetBundleSha256();
          if (fileSha256.startsWith(vParam) || bundleSha256.startsWith(vParam)) {
            immutable = true;
            etag = `"${fileSha256}"`;
          }
        }
      }
      headers = etag
        ? { ETag: etag, ...buildWorkerAndAssetHeaders({ immutable }) }
        : buildWorkerAndAssetHeaders({ immutable });
    } else {
      headers = buildWorkerAndAssetHeaders({ immutable: false });
    }
    res.writeHead(200, {
      "Content-Type": MIME_TYPES[ext] ?? "application/octet-stream",
      ...headers,
    });
    fs.createReadStream(file).pipe(res);
  });

  const dappPort = await listenServer(dappServer, dappHost, options.dappPort ?? 0);
  const unlistedPort = await listenServer(unlistedServer, dappHost, options.unlistedPort ?? 0);
  const staticPort = await listenServer(staticServer, signerHost, options.staticPort ?? 0);

  const dappOrigin = `http://${dappHost}:${dappPort}`;
  const unlistedOrigin = `http://${dappHost}:${unlistedPort}`;
  const staticOrigin = `http://${signerHost}:${staticPort}`;
  allowedFrameAncestors = [dappOrigin];

  const signerPort = await listenServer(signerServer, signerHost, options.signerPort ?? 0);
  const signerOrigin = `http://${signerHost}:${signerPort}`;

  return {
    signerOrigin,
    dappOrigin,
    unlistedOrigin,
    staticOrigin,
    signerPort,
    dappPort,
    unlistedPort,
    staticPort,
    allowedFrameAncestors,
    async close() {
      await Promise.all([
        closeServer(signerServer),
        closeServer(dappServer),
        closeServer(unlistedServer),
        closeServer(staticServer),
      ]);
    },
  };
}

// Allow standalone CLI execution for interactive browser testing
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  startSignerTestCluster({
    signerPort: Number(process.env.SIGNER_PORT ?? 4173),
    dappPort: Number(process.env.DAPP_PORT ?? 4174),
    staticPort: Number(process.env.STATIC_PORT ?? 4175),
  }).then((cluster) => {
    console.log("Selune local signer cluster running:");
    console.log(`  Top-level signer : ${cluster.signerOrigin}/web/signer.html`);
    console.log(`  Delegated frame  : ${cluster.signerOrigin}/web/frame.html`);
    console.log(`  dApp harness     : ${cluster.dappOrigin}/web/dapp_harness.html`);
    console.log(`  Static client    : ${cluster.staticOrigin}/web/static_client.html`);
  });
}
