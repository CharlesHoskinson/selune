// Zero-external-network loopback (127.0.0.1) strict-CSP HTTP server for Jenevelle v4.
// Serves compiled MoonBit SSR HTML + CSS, compiled MoonBit JS bridge (`v4_gltf`/`v4_scene`/`v4_render`),
// compiled MoonBit WasmGC runtime (`v4_bench.wasm`), real Khronos-validated `asymmetric_rig.glb`,
// real binary `malformed_required_ext.glb`, deterministic real-GLB checkpoint PNGs,
// real contract-violating `/neg/*` negative-control routes, and `/opfs-idb-test`.

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  FONTS_DIR,
  QA_TOOL_DIR,
  REAL_GLB_PATH,
  REAL_META_PATH,
  buildMalformedRequiredExtGlb,
  ensureMoonBitBridgeJsPath,
  ensureWasmGcRuntimePath,
  loadMoonBitBridge,
} from "./common.mjs";
import { renderCheckpointPng } from "./png-render.mjs";

const ASSETS_DIR = path.join(QA_TOOL_DIR, "assets");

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
};

export async function startServer(port = 0, options = {}) {
  const bridge = await loadMoonBitBridge();
  const bridgeJsPath = ensureMoonBitBridgeJsPath();
  const wasmPath = ensureWasmGcRuntimePath();
  const cspHeader = bridge.get_strict_csp_policy();
  const tokensCss = bridge.get_tokens_css();
  const revisionSha256 = bridge.get_pinned_revision_sha256();
  const bridgeJsText = fs.readFileSync(bridgeJsPath, "utf8");
  const wasmBuf = fs.readFileSync(wasmPath);
  const runtimeJs = fs.readFileSync(path.join(ASSETS_DIR, "shell-runtime.mjs"), "utf8");
  const workerJs = fs.readFileSync(path.join(ASSETS_DIR, "decode-worker.mjs"), "utf8");
  const negEarlyJs = fs.readFileSync(path.join(ASSETS_DIR, "neg-early-boot.mjs"), "utf8");
  const realGlbBuf = fs.readFileSync(REAL_GLB_PATH);
  const realGlbSha256 = crypto.createHash("sha256").update(realGlbBuf).digest("hex");
  const realMetaText = fs.readFileSync(REAL_META_PATH, "utf8");
  const malformedGlbBuf = buildMalformedRequiredExtGlb(realGlbBuf);
  const customGlbPath = options.customGlbPath ? path.resolve(options.customGlbPath) : null;
  const customGlbBuf = customGlbPath && fs.existsSync(customGlbPath) ? fs.readFileSync(customGlbPath) : null;

  // Validate strict CSP on startup via compiled MoonBit validator
  const sampleHtml = bridge.render_route_html("/", "midnight", "");
  const cspCheck = bridge.validate_csp_js(sampleHtml, runtimeJs);
  if (cspCheck !== "ok") {
    throw new Error(`MoonBit CSP validator failed at server startup: ${cspCheck}`);
  }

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

    if (pathname === "/assets/selune-v4.css") {
      sendHeaders(200, CONTENT_TYPES[".css"]);
      res.end(tokensCss);
      return;
    }
    if (pathname === "/assets/v4_browser_bridge.mjs") {
      sendHeaders(200, CONTENT_TYPES[".mjs"]);
      res.end(bridgeJsText);
      return;
    }
    if (pathname === "/assets/v4_runtime.wasm") {
      sendHeaders(200, CONTENT_TYPES[".wasm"], { "Content-Length": String(wasmBuf.length) });
      res.end(wasmBuf);
      return;
    }
    if (pathname === "/assets/shell-runtime.mjs") {
      sendHeaders(200, CONTENT_TYPES[".mjs"]);
      res.end(runtimeJs);
      return;
    }
    if (pathname === "/assets/decode-worker.mjs") {
      sendHeaders(200, CONTENT_TYPES[".mjs"]);
      res.end(workerJs);
      return;
    }
    if (pathname === "/assets/neg-early-boot.mjs") {
      sendHeaders(200, CONTENT_TYPES[".mjs"]);
      res.end(negEarlyJs);
      return;
    }
    if (pathname === "/assets/neg-p2-overlap.css") {
      sendHeaders(200, CONTENT_TYPES[".css"]);
      res.end(
        ".neg-row { display: flex; gap: 2px; padding: 16px; }\n" +
        ".neg-small { width: 32px; height: 32px; padding: 0; border: 1px solid #748EB5; background: #101A30; color: #F0F5FC; }\n",
      );
      return;
    }
    if (pathname === "/assets/asymmetric_rig.glb") {
      sendHeaders(200, CONTENT_TYPES[".glb"], { "Content-Length": String(realGlbBuf.length) });
      res.end(realGlbBuf);
      return;
    }
    if (pathname === "/assets/custom.glb" && customGlbBuf) {
      sendHeaders(200, CONTENT_TYPES[".glb"], { "Content-Length": String(customGlbBuf.length) });
      res.end(customGlbBuf);
      return;
    }
    if (pathname === "/assets/malformed_required_ext.glb") {
      sendHeaders(200, CONTENT_TYPES[".glb"], { "Content-Length": String(malformedGlbBuf.length) });
      res.end(malformedGlbBuf);
      return;
    }
    if (pathname === "/assets/asymmetric_rig.manifest.json") {
      const manifest = JSON.stringify({
        schema: "jenevelle-v4-glb-manifest/1",
        filename: "asymmetric_rig.glb",
        glb_sha256: realGlbSha256,
        glb_bytes: realGlbBuf.length,
        meta: JSON.parse(realMetaText),
      });
      sendHeaders(200, CONTENT_TYPES[".json"]);
      res.end(manifest);
      return;
    }

    const cpMatch = /^\/assets\/checkpoint-(\d+)\.png$/.exec(pathname);
    if (cpMatch) {
      const png = await renderCheckpointPng(Number(cpMatch[1]));
      sendHeaders(200, CONTENT_TYPES[".png"], { "Content-Length": String(png.length) });
      res.end(png);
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
      sendHeaders(404, "text/plain; charset=utf-8");
      res.end("Font not found");
      return;
    }

    // Real contract-violating negative-control routes (R1-H04 & R1-M03)
    if (pathname === "/neg/client-only") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>Client-Only Negative Control</title></head><body><div id="app"></div></body></html>',
      );
      return;
    }
    if (pathname === "/neg/early-boot") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>Early Boot Negative Control</title><link rel="stylesheet" href="/assets/selune-v4.css"></head><body><h1>Early Boot Mutant</h1><script type="module" src="/assets/neg-early-boot.mjs"></script></body></html>',
      );
      return;
    }
    if (pathname === "/neg/p2-overlap") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>P2 Overlap Negative Control</title><link rel="stylesheet" href="/assets/selune-v4.css"><link rel="stylesheet" href="/assets/neg-p2-overlap.css"></head><body><main><div class="neg-row"><button id="neg-btn-a" type="button" class="neg-small">A</button><button id="neg-btn-b" type="button" class="neg-small">B</button></div></main></body></html>',
      );
      return;
    }
    if (pathname === "/opfs-idb-test") {
      sendHeaders(200, CONTENT_TYPES[".html"]);
      res.end(
        '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>Jenevelle v4 OPFS + IndexedDB Durability Harness</title></head><body><h1>OPFS + IndexedDB CAS Harness</h1><div id="status">ready</div></body></html>',
      );
      return;
    }

    if (pathname === "/favicon.ico") {
      res.writeHead(204);
      res.end();
      return;
    }

    // All document routes rendered directly by compiled MoonBit `v4_browser`
    const theme = url.searchParams.get("theme") || "midnight";
    const queryStr = url.search ? url.search.slice(1) : "";
    const html = bridge.render_route_html(pathname, theme, queryStr);
    if (html.startsWith("SSR_ERROR:")) {
      sendHeaders(500, "text/plain; charset=utf-8");
      res.end(html);
      return;
    }
    sendHeaders(200, CONTENT_TYPES[".html"]);
    res.end(html);
  });

  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, "127.0.0.1", () => resolve());
  });
  const addr = server.address();
  const baseUrl = `http://127.0.0.1:${addr.port}`;
  return {
    server,
    baseUrl,
    port: addr.port,
    revisionSha256,
    realGlbSha256,
    malformedGlbSha256: crypto.createHash("sha256").update(malformedGlbBuf).digest("hex"),
    wasmSha256: crypto.createHash("sha256").update(wasmBuf).digest("hex"),
    cspHeader,
    close: () => new Promise((resolve) => server.close(() => resolve())),
  };
}

// Standalone CLI execution (`node server.mjs [port]`)
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const reqPort = Number(process.argv[2] || 4174);
  const srv = await startServer(reqPort);
  console.log(JSON.stringify({ listening: srv.baseUrl, revisionSha256: srv.revisionSha256, realGlbSha256: srv.realGlbSha256 }));
}
