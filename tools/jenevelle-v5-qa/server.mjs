// Shared loopback (127.0.0.1) strict-CSP HTTP server for Jenevelle v5 QA (`N10-A`, Wave 1).
// Serves semantic SSR HTML, Astral Midnight / Celestial Vellum CSS, deterministic static
// checkpoint PNG, eager v5 flavor stubs (`app_fast`, `app_baseline`), SHA-256 content-addressed
// deferred manifests and deferred executable chunks, pinned Blender 5.3.0 GLB fixtures,
// and isolated `/neg/*` negative-control routes.

import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import zlib from "node:zlib";
import {
  FONTS_DIR,
  REAL_GLB_PATH,
  REAL_META_PATH,
  V5_INTEGRATION_DIR,
  V5_STRICT_CSP_POLICY,
  sha256Buf,
} from "./browser-harness.mjs";

const STUB_DIR = path.join(V5_INTEGRATION_DIR, "stub");
const DEFERRED_DIR = path.join(V5_INTEGRATION_DIR, "deferred");
const MANIFESTS_DIR = path.join(V5_INTEGRATION_DIR, "manifests");
const NEG_DIR = path.join(V5_INTEGRATION_DIR, "neg");

const CONTENT_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".png": "image/png",
  ".woff2": "font/woff2",
  ".json": "application/json; charset=utf-8",
  ".glb": "model/gltf-binary",
  ".wasm": "application/wasm",
  ".wgsl": "text/plain; charset=utf-8",
  ".glsl": "text/plain; charset=utf-8",
};

// Pure-Node deterministic valid RGBA PNG generator (zero external dependencies).
const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i += 1) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const t = Buffer.from(type, "ascii");
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([t, data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

export function buildStaticCheckpointPng(width = 320, height = 180) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = width * 4 + 1;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y += 1) {
    const row = y * stride;
    raw[row] = 0; // filter none
    for (let x = 0; x < width; x += 1) {
      const p = row + 1 + x * 4;
      const inRig = x >= 110 && x <= 210 && y >= 32 && y <= 148;
      raw[p] = inRig ? 78 : 16;
      raw[p + 1] = inRig ? 132 : 26;
      raw[p + 2] = inRig ? 214 : 48;
      raw[p + 3] = 255;
    }
  }
  const idat = zlib.deflateSync(raw, { level: 6 });
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", idat),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

export function loadVerifiedV5ManifestCatalog() {
  const manifestsByRootSha = new Map();
  const manifestsByFlavor = {};
  const deferredByUrlPath = new Map();

  for (const flavor of ["app_fast", "app_baseline"]) {
    const mPath = path.join(MANIFESTS_DIR, `manifest.${flavor}.json`);
    const rawBuf = fs.readFileSync(mPath);
    const rootSha = sha256Buf(rawBuf);
    const parsed = JSON.parse(rawBuf.toString("utf8"));
    if (parsed.schema !== "jenevelle-v5-deferred-manifest/1" || parsed.flavor !== flavor) {
      throw new Error(`Invalid v5 deferred manifest for ${flavor} at ${mPath}`);
    }
    for (const entry of parsed.entries) {
      const diskFile = path.join(DEFERRED_DIR, path.basename(entry.source_file));
      const chunkBuf = fs.readFileSync(diskFile);
      const actualSha = sha256Buf(chunkBuf);
      if (actualSha !== entry.sha256 || chunkBuf.byteLength !== entry.size_bytes) {
        throw new Error(
          `Deferred chunk digest/size drift on startup for ${entry.path}: expected ${entry.sha256} (${entry.size_bytes}B), actual ${actualSha} (${chunkBuf.byteLength}B)`,
        );
      }
      deferredByUrlPath.set(entry.path, {
        buf: chunkBuf,
        sha256: actualSha,
        size_bytes: chunkBuf.byteLength,
        kind: entry.kind,
        source_file: entry.source_file,
      });
    }
    const rec = {
      flavor,
      manifestPath: mPath,
      urlPath: `/assets/v5/manifest-${rootSha}.json`,
      rootSha256: rootSha,
      rawBuf,
      parsed,
    };
    manifestsByRootSha.set(rootSha, rec);
    manifestsByFlavor[flavor] = rec;
  }

  return { manifestsByRootSha, manifestsByFlavor, deferredByUrlPath };
}

export async function startServer(port = 0, options = {}) {
  const cspHeader = options.cspHeader || V5_STRICT_CSP_POLICY;
  const catalog = loadVerifiedV5ManifestCatalog();
  const checkpointPng = buildStaticCheckpointPng(320, 180);

  const staticAssets = {
    "/assets/v5/selune-v5.css": {
      type: CONTENT_TYPES[".css"],
      buf: fs.readFileSync(path.join(STUB_DIR, "selune-v5.css")),
    },
    "/assets/v5/v5-loader-app-fast.mjs": {
      type: CONTENT_TYPES[".mjs"],
      buf: fs.readFileSync(path.join(STUB_DIR, "v5-loader-app-fast.mjs")),
    },
    "/assets/v5/v5-loader-app-baseline.mjs": {
      type: CONTENT_TYPES[".mjs"],
      buf: fs.readFileSync(path.join(STUB_DIR, "v5-loader-app-baseline.mjs")),
    },
    "/assets/v5/v5-shell-core.mjs": {
      type: CONTENT_TYPES[".mjs"],
      buf: fs.readFileSync(path.join(STUB_DIR, "v5-shell-core.mjs")),
    },
    "/assets/v5/v5-decode-worker.mjs": {
      type: CONTENT_TYPES[".mjs"],
      buf: fs.readFileSync(path.join(STUB_DIR, "v5-decode-worker.mjs")),
    },
    "/assets/v5/checkpoint-0.png": {
      type: CONTENT_TYPES[".png"],
      buf: checkpointPng,
    },
    "/neg/assets/neg-early-shader-fetch.mjs": {
      type: CONTENT_TYPES[".mjs"],
      buf: fs.readFileSync(path.join(NEG_DIR, "neg-early-shader-fetch.mjs")),
    },
  };

  const fastHtml = fs.readFileSync(path.join(STUB_DIR, "index_app_fast.html"), "utf8");
  const baselineHtml = fs.readFileSync(path.join(STUB_DIR, "index_app_baseline.html"), "utf8");
  const glbBuf = fs.existsSync(REAL_GLB_PATH) ? fs.readFileSync(REAL_GLB_PATH) : null;
  const metaBuf = fs.existsSync(REAL_META_PATH) ? fs.readFileSync(REAL_META_PATH) : null;

  const renderHtmlTheme = (html, themeParam) => {
    const theme = themeParam === "vellum" ? "vellum" : "midnight";
    return html.replace('data-theme="midnight"', `data-theme="${theme}"`);
  };

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url || "/", "http://127.0.0.1");
    const pathname = url.pathname;

    const sendHeaders = (status, contentType, extra = {}) => {
      res.writeHead(status, {
        "Content-Type": contentType,
        "Content-Security-Policy": cspHeader,
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
        "Cache-Control": "no-store",
        ...extra,
      });
    };

    if (typeof options.extraRoutes === "function") {
      const handled = await options.extraRoutes(req, res, url, sendHeaders);
      if (handled) return;
    }

    if (Object.prototype.hasOwnProperty.call(staticAssets, pathname)) {
      const item = staticAssets[pathname];
      sendHeaders(200, item.type, { "Content-Length": String(item.buf.length) });
      res.end(item.buf);
      return;
    }

    // Content-addressed canonical deferred manifest endpoint: /assets/v5/manifest-<sha256>.json
    const manMatch = /^\/assets\/v5\/manifest-([0-9a-f]{64})\.json$/.exec(pathname);
    if (manMatch) {
      const rec = catalog.manifestsByRootSha.get(manMatch[1]);
      if (rec) {
        sendHeaders(200, CONTENT_TYPES[".json"], {
          "Content-Length": String(rec.rawBuf.length),
          "Cache-Control": "public, max-age=31536000, immutable",
        });
        res.end(rec.rawBuf);
        return;
      }
      sendHeaders(404, "application/json; charset=utf-8");
      res.end(JSON.stringify({ error: "manifest_not_found" }));
      return;
    }

    // Content-addressed deferred executable chunk endpoint: /assets/v5/deferred/<stem>.<sha256>.mjs
    if (catalog.deferredByUrlPath.has(pathname)) {
      const chunk = catalog.deferredByUrlPath.get(pathname);
      sendHeaders(200, CONTENT_TYPES[".mjs"], {
        "Content-Length": String(chunk.buf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(chunk.buf);
      return;
    }

    // Negative-control endpoint used strictly by `/neg/early-shader-fetch`
    if (pathname === "/assets/v5/deferred/early-unlisted-shader.mjs") {
      const body = Buffer.from("export const earlyUnlistedShader = true;\n", "utf8");
      sendHeaders(200, CONTENT_TYPES[".mjs"], { "Content-Length": String(body.length) });
      res.end(body);
      return;
    }

    // Pinned Blender 5.3.0 fixture assets (read-only passthrough)
    if (pathname === "/assets/v5/asymmetric_rig.glb" && glbBuf) {
      sendHeaders(200, CONTENT_TYPES[".glb"], { "Content-Length": String(glbBuf.length) });
      res.end(glbBuf);
      return;
    }
    if (pathname === "/assets/v5/asymmetric_rig_meta.json" && metaBuf) {
      sendHeaders(200, CONTENT_TYPES[".json"], { "Content-Length": String(metaBuf.length) });
      res.end(metaBuf);
      return;
    }

    if (pathname.startsWith("/fonts/")) {
      const fontName = path.basename(pathname);
      const fontPath = path.join(FONTS_DIR, fontName);
      if (fontName.endsWith(".woff2") && fs.existsSync(fontPath)) {
        const buf = fs.readFileSync(fontPath);
        sendHeaders(200, CONTENT_TYPES[".woff2"], { "Content-Length": String(buf.length) });
        res.end(buf);
        return;
      }
    }

    // Negative control routes (`SWB5-123`, `SWB5-124`, `SWB5-105`)
    if (pathname === "/neg/early-shader-fetch") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>Early Shader Fetch Negative Control</title><link rel="stylesheet" href="/assets/v5/selune-v5.css"></head><body><h1>Early Shader Fetch Mutant</h1><script type="module" src="/neg/assets/neg-early-shader-fetch.mjs"></script></body></html>',
      );
      return;
    }
    if (pathname === "/neg/client-only") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>Client-Only Negative Control</title></head><body><div id="app"></div></body></html>',
      );
      return;
    }
    if (pathname === "/neg/tampered-manifest") {
      const flavor = url.searchParams.get("flavor") === "app_baseline" ? "app_baseline" : "app_fast";
      const orig = catalog.manifestsByFlavor[flavor].parsed;
      const tampered = JSON.stringify({ ...orig, tampered_control: true }, null, 2) + "\n";
      sendHeaders(200, CONTENT_TYPES[".json"]);
      res.end(tampered);
      return;
    }
    if (pathname === "/neg/csp-inline-style") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>CSP Inline Style Negative Control</title><style>body{color:red;}</style></head><body><h1>CSP Inline Style Violation Control</h1></body></html>',
      );
      return;
    }

    if (pathname === "/favicon.ico") {
      res.writeHead(204);
      res.end();
      return;
    }

    if (pathname === "/" || pathname === "/app_fast") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(renderHtmlTheme(fastHtml, url.searchParams.get("theme")));
      return;
    }
    if (pathname === "/app_baseline") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(renderHtmlTheme(baselineHtml, url.searchParams.get("theme")));
      return;
    }

    sendHeaders(404, "text/plain; charset=utf-8");
    res.end("Not found");
  });

  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, "127.0.0.1", () => resolve());
  });
  const addr = server.address();
  return {
    server,
    port: addr.port,
    baseUrl: `http://127.0.0.1:${addr.port}`,
    cspHeader,
    manifestsByFlavor: {
      app_fast: {
        urlPath: catalog.manifestsByFlavor.app_fast.urlPath,
        rootSha256: catalog.manifestsByFlavor.app_fast.rootSha256,
      },
      app_baseline: {
        urlPath: catalog.manifestsByFlavor.app_baseline.urlPath,
        rootSha256: catalog.manifestsByFlavor.app_baseline.rootSha256,
      },
    },
    deferredCount: catalog.deferredByUrlPath.size,
    close: () => new Promise((resolve) => server.close(() => resolve())),
  };
}

// Standalone CLI execution (`node server.mjs [port]`)
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const reqPort = Number(process.argv[2] || 4175);
  const srv = await startServer(reqPort);
  console.log(
    JSON.stringify({
      listening: srv.baseUrl,
      manifests: srv.manifestsByFlavor,
      deferredCount: srv.deferredCount,
    }),
  );
}
