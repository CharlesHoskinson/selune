// Zero-external-network loopback (127.0.0.1) strict-CSP HTTP server for Jenevelle v4.
// Serves HTML and CSS directly from compiled MoonBit `hoskinson/jenevelle/v4_browser/bridge`,
// plus strict-CSP external JS, decode worker, deterministic PNG checkpoints, and local fonts.

import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { FONTS_DIR, QA_TOOL_DIR, loadMoonBitBridge } from "./common.mjs";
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
};

export async function startServer(port = 0) {
  const bridge = await loadMoonBitBridge();
  const cspHeader = bridge.get_strict_csp_policy();
  const tokensCss = bridge.get_tokens_css();
  const revisionSha256 = bridge.get_pinned_revision_sha256();
  const runtimeJs = fs.readFileSync(path.join(ASSETS_DIR, "shell-runtime.mjs"), "utf8");
  const workerJs = fs.readFileSync(path.join(ASSETS_DIR, "decode-worker.mjs"), "utf8");

  // Validate strict CSP on startup via MoonBit validator
  const sampleHtml = bridge.render_route_html("/", "midnight", "");
  const cspCheck = bridge.validate_csp_js(sampleHtml, runtimeJs);
  if (cspCheck !== "ok") {
    throw new Error(`MoonBit CSP validator failed at server startup: ${cspCheck}`);
  }

  const server = http.createServer((req, res) => {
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
    const cpMatch = /^\/assets\/checkpoint-(\d+)\.png$/.exec(pathname);
    if (cpMatch) {
      const png = renderCheckpointPng(Number(cpMatch[1]));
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
    cspHeader,
    close: () => new Promise((resolve) => server.close(() => resolve())),
  };
}

// Standalone CLI execution (`node server.mjs [port]`)
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const reqPort = Number(process.argv[2] || 4174);
  const srv = await startServer(reqPort);
  console.log(JSON.stringify({ listening: srv.baseUrl, revisionSha256: srv.revisionSha256 }));
}
