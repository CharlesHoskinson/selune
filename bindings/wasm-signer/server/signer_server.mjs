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

export const WORKER_BUNDLE_PIN_ASSET = "dist/worker_bundle_pin.mjs";

const WORKER_CLOSURE_SET = new Set(WORKER_CLOSURE_ASSETS);
const WORKER_SERVED_CLOSURE_SET = new Set([
  ...WORKER_CLOSURE_ASSETS,
  WORKER_BUNDLE_PIN_ASSET,
]);

// Lexical ES-module tokenizer + dependency parser (`R1-12`):
// Strips comments/regexes/templates cleanly and extracts ALL static `import ... from`,
// bare `import "..."`, `export { ... } from`, `export * from`, `export * as ns from`,
// plus flags forbidden dynamic `import(...)` and `importScripts(...)` edges.
const REGEX_PREV_KEYWORDS = new Set([
  "return",
  "case",
  "throw",
  "in",
  "of",
  "typeof",
  "void",
  "delete",
  "new",
  "else",
  "do",
  "yield",
  "await",
]);

function tokenizeEsModule(src) {
  const tokens = [];
  const n = src.length;
  let i = 0;

  const prevCanPrecedeRegex = () => {
    if (tokens.length === 0) return true;
    const prev = tokens[tokens.length - 1];
    if (prev.type === "punct") {
      return !["}", ")", "]"].includes(prev.value);
    }
    if (prev.type === "ident") {
      return REGEX_PREV_KEYWORDS.has(prev.value);
    }
    return false;
  };

  while (i < n) {
    const ch = src[i];
    if (ch === " " || ch === "\t" || ch === "\r" || ch === "\n" || ch === "\f" || ch === "\v") {
      i += 1;
      continue;
    }
    // Line comment
    if (ch === "/" && src[i + 1] === "/") {
      i += 2;
      while (i < n && src[i] !== "\n") i += 1;
      continue;
    }
    // Block comment
    if (ch === "/" && src[i + 1] === "*") {
      i += 2;
      while (i < n && !(src[i] === "*" && src[i + 1] === "/")) i += 1;
      i += 2;
      continue;
    }
    // String literal
    if (ch === '"' || ch === "'") {
      const quote = ch;
      i += 1;
      let val = "";
      while (i < n && src[i] !== quote) {
        if (src[i] === "\\") {
          i += 1;
          if (i < n) {
            val += src[i];
            i += 1;
          }
        } else {
          val += src[i];
          i += 1;
        }
      }
      if (i < n) i += 1;
      tokens.push({ type: "string", value: val });
      continue;
    }
    // Template literal (consume raw chunks, still scan inside ${...} for dynamic import!)
    if (ch === "`") {
      i += 1;
      let depth = 0;
      let inner = "";
      while (i < n) {
        if (src[i] === "\\") {
          i += 2;
          continue;
        }
        if (src[i] === "`" && depth === 0) {
          i += 1;
          break;
        }
        if (src[i] === "$" && src[i + 1] === "{") {
          depth += 1;
          i += 2;
          continue;
        }
        if (depth > 0) {
          if (src[i] === "{") depth += 1;
          else if (src[i] === "}") {
            depth -= 1;
            if (depth === 0) {
              for (const subTok of tokenizeEsModule(inner)) tokens.push(subTok);
              inner = "";
              i += 1;
              continue;
            }
          }
          inner += src[i];
        }
        i += 1;
      }
      tokens.push({ type: "template", value: "" });
      continue;
    }
    // Regex literal
    if (ch === "/" && prevCanPrecedeRegex()) {
      i += 1;
      let inClass = false;
      while (i < n) {
        if (src[i] === "\\") {
          i += 2;
          continue;
        }
        if (src[i] === "[") inClass = true;
        else if (src[i] === "]") inClass = false;
        else if (src[i] === "/" && !inClass) {
          i += 1;
          while (i < n && /[a-z]/i.test(src[i])) i += 1;
          break;
        }
        i += 1;
      }
      tokens.push({ type: "regex", value: "" });
      continue;
    }
    // Identifier / keyword
    if (/[A-Za-z_$]/.test(ch)) {
      const start = i;
      i += 1;
      while (i < n && /[A-Za-z0-9_$]/.test(src[i])) i += 1;
      tokens.push({ type: "ident", value: src.slice(start, i) });
      continue;
    }
    // Number
    if (/[0-9]/.test(ch)) {
      const start = i;
      i += 1;
      while (i < n && /[0-9a-fA-FxXoObBn._]/.test(src[i])) i += 1;
      tokens.push({ type: "number", value: src.slice(start, i) });
      continue;
    }
    // Punctuation
    tokens.push({ type: "punct", value: ch });
    i += 1;
  }
  return tokens;
}

export function parseEsModuleDependencies(src) {
  const tokens = tokenizeEsModule(src);
  const staticSpecifiers = [];
  const forbiddenEdges = [];
  let braceDepth = 0;

  for (let i = 0; i < tokens.length; i += 1) {
    const tok = tokens[i];
    if (tok.type === "punct") {
      if (tok.value === "{") braceDepth += 1;
      else if (tok.value === "}") braceDepth = Math.max(0, braceDepth - 1);
      continue;
    }
    if (tok.type !== "ident") continue;

    // Ignore property accesses like `obj.import` or `obj.importScripts`
    const prev = i > 0 ? tokens[i - 1] : null;
    if (prev && prev.type === "punct" && prev.value === ".") continue;

    if (tok.value === "importScripts") {
      const next = tokens[i + 1];
      if (next && next.type === "punct" && next.value === "(") {
        forbiddenEdges.push({ kind: "importScripts", specifier: "<importScripts>", reason: "import_scripts_forbidden" });
      }
      continue;
    }

    if (tok.value === "import") {
      const next = tokens[i + 1];
      if (!next) continue;
      // Ignore `import.meta`
      if (next.type === "punct" && next.value === ".") continue;
      // Dynamic `import(...)` is strictly forbidden inside the pinned worker closure!
      if (next.type === "punct" && next.value === "(") {
        const arg = tokens[i + 2];
        forbiddenEdges.push({
          kind: "dynamic_import",
          specifier: arg?.type === "string" ? arg.value : "<dynamic>",
          reason: "dynamic_import_forbidden",
        });
        continue;
      }
      // Static `import "spec"` (side-effect import)
      if (braceDepth === 0 && next.type === "string") {
        staticSpecifiers.push({ kind: "import_bare", specifier: next.value });
        i += 1;
        continue;
      }
      // Static `import <clause> from "spec"` (multiline safe)
      if (braceDepth === 0) {
        let j = i + 1;
        let localDepth = 0;
        while (j < tokens.length) {
          const t = tokens[j];
          if (t.type === "punct" && t.value === "{") localDepth += 1;
          else if (t.type === "punct" && t.value === "}") localDepth = Math.max(0, localDepth - 1);
          else if (localDepth === 0 && t.type === "ident" && t.value === "from") {
            const specTok = tokens[j + 1];
            if (specTok && specTok.type === "string") {
              staticSpecifiers.push({ kind: "import", specifier: specTok.value });
              i = j + 1;
            }
            break;
          } else if (localDepth === 0 && t.type === "punct" && t.value === ";") {
            break;
          }
          j += 1;
        }
      }
      continue;
    }

    if (tok.value === "export" && braceDepth === 0) {
      const next = tokens[i + 1];
      if (!next) continue;
      // `export * from "spec"` or `export * as ns from "spec"`
      if (next.type === "punct" && next.value === "*") {
        let j = i + 2;
        if (tokens[j]?.type === "ident" && tokens[j].value === "as") {
          j += 2; // skip `as <ident>`
        }
        if (tokens[j]?.type === "ident" && tokens[j].value === "from" && tokens[j + 1]?.type === "string") {
          staticSpecifiers.push({ kind: "export_star", specifier: tokens[j + 1].value });
          i = j + 1;
        }
        continue;
      }
      // `export { ... } from "spec"` (multiline safe)
      if (next.type === "punct" && next.value === "{") {
        let j = i + 2;
        let localDepth = 1;
        while (j < tokens.length && localDepth > 0) {
          if (tokens[j].type === "punct" && tokens[j].value === "{") localDepth += 1;
          else if (tokens[j].type === "punct" && tokens[j].value === "}") localDepth -= 1;
          j += 1;
        }
        if (tokens[j]?.type === "ident" && tokens[j].value === "from" && tokens[j + 1]?.type === "string") {
          staticSpecifiers.push({ kind: "export_from", specifier: tokens[j + 1].value });
          i = j + 1;
        }
      }
    }
  }

  return { staticSpecifiers, forbiddenEdges };
}

export function verifyWorkerClosureCompleteness(
  closureAssets = WORKER_CLOSURE_ASSETS,
  rootDir = PKG_ROOT,
  { allowBundlePinAsset = true } = {}
) {
  const allowed = new Set(closureAssets);
  if (allowBundlePinAsset) {
    allowed.add(WORKER_BUNDLE_PIN_ASSET);
  }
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
    const parsed = parseEsModuleDependencies(src);
    for (const forbidden of parsed.forbiddenEdges) {
      missingImports.push({ from: rel, ...forbidden });
    }
    for (const dep of parsed.staticSpecifiers) {
      const spec = dep.specifier;
      if (!spec.startsWith(".")) {
        missingImports.push({ from: rel, kind: dep.kind, specifier: spec, reason: "non_relative_worker_import" });
        continue;
      }
      const resolvedFull = path.resolve(path.dirname(full), spec);
      const resolved = path.relative(rootDir, resolvedFull).replace(/\\/g, "/");
      checkedEdges.push({ from: rel, to: resolved, kind: dep.kind });
      if (!fs.existsSync(resolvedFull) || !fs.statSync(resolvedFull).isFile()) {
        missingImports.push({ from: rel, kind: dep.kind, specifier: spec, resolved, reason: "unresolved_target_file" });
        continue;
      }
      if (!allowed.has(resolved)) {
        missingImports.push({ from: rel, kind: dep.kind, specifier: spec, resolved, reason: "outside_pinned_closure" });
      }
    }
  }

  // Also verify the generated bundle pin file (if present in closure graph) has ZERO outgoing imports
  if (allowBundlePinAsset) {
    const pinFull = path.join(rootDir, WORKER_BUNDLE_PIN_ASSET);
    if (fs.existsSync(pinFull)) {
      const pinParsed = parseEsModuleDependencies(fs.readFileSync(pinFull, "utf8"));
      if (pinParsed.staticSpecifiers.length > 0 || pinParsed.forbiddenEdges.length > 0) {
        missingImports.push({
          from: WORKER_BUNDLE_PIN_ASSET,
          specifier: "<bundle_pin_imports>",
          reason: "bundle_pin_must_be_leaf",
        });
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
// Require full 256-bit (64-hex) digest on BOTH versioned routes and ?v= query pins (`R1-12`, `B-10`).
const HASHED_PATH_RE = /^\/v\/([0-9a-f]{64})\/((?:src|dist)\/.+)$/;
const HASH_PARAM_RE = /^[0-9a-f]{64}$/;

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

    // Content-hashed immutable static asset path: /v/<64-hex-sha256>/(src|dist)/*.{mjs,wasm}
    // Strictly requires EXACT WORKER_CLOSURE_ASSETS membership (`R1-12`), exact 256-bit bundle
    // SHA-256 equality, and rejects unlisted/HTML/stale routes fail-closed (404 no-store).
    const hashedPathMatch = urlPath.match(HASHED_PATH_RE);
    if (hashedPathMatch) {
      const requestedHash = hashedPathMatch[1];
      const relAssetPath = hashedPathMatch[2];
      if (!WORKER_SERVED_CLOSURE_SET.has(relAssetPath)) {
        res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
        res.end("Asset outside pinned worker closure");
        return;
      }
      const file = safeResolvePkgFile(`/${relAssetPath}`);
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
      if (requestedHash !== bundleSha256) {
        res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
        res.end("Content hash mismatch");
        return;
      }
      if (relAssetPath === WORKER_BUNDLE_PIN_ASSET) {
        const pinSrc = fs.readFileSync(file, "utf8");
        if (!pinSrc.includes(bundleSha256)) {
          res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
          res.end("Stale worker bundle pin");
          return;
        }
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
    const relPath = path.relative(PKG_ROOT, file).replace(/\\/g, "/");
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
      if (qIdx >= 0 && WORKER_SERVED_CLOSURE_SET.has(relPath)) {
        const vParam = new URLSearchParams(rawReqUrl.slice(qIdx + 1)).get("v");
        if (vParam && HASH_PARAM_RE.test(vParam)) {
          const fileSha256 = getStaticAssetSha256(file);
          const bundleSha256 = computeWorkerAssetBundleSha256();
          if (vParam === fileSha256 || vParam === bundleSha256) {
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
