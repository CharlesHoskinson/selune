#!/usr/bin/env node
/**
 * Local strict-CSP HTTP fixture server for SelûneCraft Tier 3 live testing.
 *
 * Features:
 * - Serves `site/` or `games/selunecraft/` on ephemeral `127.0.0.1:0` (or custom host/port).
 * - Full RFC 7233 byte-range support (`Accept-Ranges: bytes`, `206 Partial Content`,
 *   `Content-Range`, `416 Range Not Satisfiable`) for HTMLMediaElement streaming decks.
 * - Production-matching strict CSP (no `'unsafe-inline'`, no `'unsafe-eval'`), computing
 *   exact SHA-256 hashes for inline `<script type="importmap">` and launcher blocks.
 * - `Cache-Control: no-store` for HTML/JS/MJS/CSS/JSON/WASM and `public, max-age=3600`
 *   for MP3/media assets.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const MIME_TYPES = Object.freeze({
  ".html": "text/html; charset=utf-8",
  ".htm": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".mp3": "audio/mpeg",
  ".wav": "audio/wav",
  ".ogg": "audio/ogg",
  ".m4a": "audio/mp4",
  ".flac": "audio/flac",
  ".webm": "audio/webm",
  ".mp4": "video/mp4",
  ".txt": "text/plain; charset=utf-8",
  ".md": "text/plain; charset=utf-8",
  ".woff2": "font/woff2",
});

const NO_STORE_EXTS = new Set([".html", ".htm", ".js", ".mjs", ".css", ".json", ".wasm"]);
const MEDIA_CACHE_EXTS = new Set([
  ".mp3", ".wav", ".ogg", ".m4a", ".flac", ".webm", ".mp4",
  ".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".ico", ".woff2",
]);

function sha256Base64(text) {
  return crypto.createHash("sha256").update(text, "utf8").digest("base64");
}

function extractInlineHashes(html, tagName) {
  const hashes = [];
  const re = new RegExp(`<${tagName}(\\s[^>]*)?>([\\s\\S]*?)<\\/${tagName}>`, "gi");
  let m;
  while ((m = re.exec(html)) !== null) {
    const attrs = m[1] || "";
    const body = m[2] || "";
    if (tagName === "script" && /\bsrc\s*=/i.test(attrs)) continue;
    if (!body) continue;
    hashes.push(`'sha256-${sha256Base64(body)}'`);
  }
  return hashes;
}

/**
 * Build a strict Content-Security-Policy matching SelûneCraft production rules.
 * Never emits `'unsafe-inline'` or `'unsafe-eval'`.
 */
export function buildStrictCsp(htmlContent, { isLauncher = false } = {}) {
  const html = typeof htmlContent === "string" ? htmlContent : "";
  const scriptHashes = extractInlineHashes(html, "script");
  const styleHashes = extractInlineHashes(html, "style");
  const hasIframe = isLauncher || /<iframe\b/i.test(html);

  const directives = [
    "default-src 'self'",
    `script-src 'self'${scriptHashes.length ? " " + scriptHashes.join(" ") : ""}`,
    `style-src 'self'${styleHashes.length ? " " + styleHashes.join(" ") : ""}`,
    "img-src 'self' data:",
    "media-src 'self' blob:",
    "connect-src 'self'",
  ];
  if (hasIframe) {
    directives.push("frame-src 'self'");
  }
  directives.push("object-src 'none'");
  directives.push("base-uri 'self'");
  return directives.join("; ");
}

/**
 * Parse a single HTTP byte Range header against `totalSize`.
 * Returns `{ ok: true, start, end }` or `{ ok: false, satisfiable: false }`.
 */
export function parseByteRange(rangeHeader, totalSize) {
  if (typeof rangeHeader !== "string" || totalSize <= 0) {
    return { ok: false, satisfiable: false };
  }
  const m = /^bytes=(\d*)-(\d*)$/i.exec(rangeHeader.trim());
  if (!m) {
    // Multi-range or unsupported unit: ignore or treat first range if comma-separated
    const first = rangeHeader.trim().replace(/^bytes=/i, "").split(",")[0]?.trim();
    const m2 = /^(\d*)-(\d*)$/.exec(first || "");
    if (!m2) return { ok: false, satisfiable: false };
    return resolveRangePair(m2[1], m2[2], totalSize);
  }
  return resolveRangePair(m[1], m[2], totalSize);
}

function resolveRangePair(startStr, endStr, totalSize) {
  if (startStr === "" && endStr === "") {
    return { ok: false, satisfiable: false };
  }
  let start;
  let end;
  if (startStr === "") {
    const suffixLen = Number.parseInt(endStr, 10);
    if (!Number.isFinite(suffixLen) || suffixLen <= 0) {
      return { ok: false, satisfiable: false };
    }
    start = Math.max(0, totalSize - suffixLen);
    end = totalSize - 1;
  } else {
    start = Number.parseInt(startStr, 10);
    end = endStr === "" ? totalSize - 1 : Number.parseInt(endStr, 10);
    if (!Number.isFinite(start) || !Number.isFinite(end)) {
      return { ok: false, satisfiable: false };
    }
    if (start < 0 || start >= totalSize) {
      return { ok: false, satisfiable: false };
    }
    end = Math.min(end, totalSize - 1);
    if (end < start) {
      return { ok: false, satisfiable: false };
    }
  }
  return { ok: true, satisfiable: true, start, end };
}

function cacheControlForExt(ext) {
  if (NO_STORE_EXTS.has(ext)) return "no-store";
  if (MEDIA_CACHE_EXTS.has(ext)) return "public, max-age=3600";
  return "no-store";
}

function detectEntryPoints(resolvedRoot, baseUrl) {
  const hasPlayIndex = fs.existsSync(path.join(resolvedRoot, "play", "index.html"));
  const hasSiteLauncher = fs.existsSync(path.join(resolvedRoot, "selunecraft-launcher.html"));
  const hasWebIndex = fs.existsSync(path.join(resolvedRoot, "web", "index.html"));
  const hasRootIndex = fs.existsSync(path.join(resolvedRoot, "index.html"));

  if (hasPlayIndex) {
    return {
      layout: "site",
      gamePath: "/play/index.html",
      launcherPath: hasSiteLauncher ? "/selunecraft-launcher.html" : "/index.html",
      gameUrl: `${baseUrl}/play/index.html`,
      launcherUrl: `${baseUrl}${hasSiteLauncher ? "/selunecraft-launcher.html" : "/index.html"}`,
    };
  }
  if (hasWebIndex) {
    return {
      layout: "games_selunecraft",
      gamePath: "/web/index.html",
      launcherPath: hasRootIndex ? "/index.html" : "/web/index.html",
      gameUrl: `${baseUrl}/web/index.html`,
      launcherUrl: `${baseUrl}${hasRootIndex ? "/index.html" : "/web/index.html"}`,
    };
  }
  return {
    layout: "direct",
    gamePath: "/index.html",
    launcherPath: "/index.html",
    gameUrl: `${baseUrl}/index.html`,
    launcherUrl: `${baseUrl}/index.html`,
  };
}

/**
 * Start a local HTTP fixture server serving `rootDir` (typically `site/` or `games/selunecraft/`).
 */
export async function startFixtureServer({
  rootDir,
  host = "127.0.0.1",
  port = 0,
  extraRoutes = null,
} = {}) {
  if (!rootDir) {
    throw new Error("startFixtureServer requires { rootDir }");
  }
  const resolvedRoot = path.resolve(rootDir);
  if (!fs.existsSync(resolvedRoot) || !fs.statSync(resolvedRoot).isDirectory()) {
    throw new Error(`Fixture server rootDir does not exist or is not a directory: ${resolvedRoot}`);
  }

  const cspCache = new Map();
  const getCspForFile = (absPath, relPosix, mtimeMs) => {
    const cached = cspCache.get(absPath);
    if (cached && cached.mtimeMs === mtimeMs) return cached.csp;
    const html = fs.readFileSync(absPath, "utf8");
    const isLauncher =
      relPosix === "index.html" ||
      relPosix === "selunecraft-launcher.html" ||
      relPosix.endsWith("/selunecraft-launcher.html");
    const csp = buildStrictCsp(html, { isLauncher });
    cspCache.set(absPath, { mtimeMs, csp });
    return csp;
  };

  const requestLog = [];

  const server = http.createServer((req, res) => {
    const method = (req.method || "GET").toUpperCase();
    if (method !== "GET" && method !== "HEAD") {
      res.writeHead(405, { Allow: "GET, HEAD", "Cache-Control": "no-store" });
      res.end("Method Not Allowed");
      return;
    }

    let pathname;
    try {
      const parsed = new URL(req.url || "/", "http://127.0.0.1");
      pathname = decodeURIComponent(parsed.pathname);
    } catch {
      res.writeHead(400, { "Cache-Control": "no-store" });
      res.end("Bad Request");
      return;
    }

    if (typeof extraRoutes === "function") {
      const handled = extraRoutes(req, res, pathname);
      if (handled) return;
    }

    const relClean = pathname.replace(/^\/+/, "") || "index.html";
    let abs = path.resolve(resolvedRoot, relClean);
    if (abs !== resolvedRoot && !abs.startsWith(resolvedRoot + path.sep)) {
      res.writeHead(403, { "Cache-Control": "no-store" });
      res.end("Forbidden");
      return;
    }

    let stat;
    try {
      stat = fs.statSync(abs);
      if (stat.isDirectory()) {
        abs = path.join(abs, "index.html");
        stat = fs.statSync(abs);
      }
    } catch {
      res.writeHead(404, { "Cache-Control": "no-store", "Content-Type": "text/plain; charset=utf-8" });
      res.end("Not Found");
      return;
    }

    const ext = path.extname(abs).toLowerCase();
    const contentType = MIME_TYPES[ext] || "application/octet-stream";
    const totalSize = stat.size;
    const relPosix = path.relative(resolvedRoot, abs).split(path.sep).join("/");

    const headers = {
      "Content-Type": contentType,
      "Accept-Ranges": "bytes",
      "Cache-Control": cacheControlForExt(ext),
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "same-origin",
    };

    if (ext === ".html" || ext === ".htm") {
      headers["Content-Security-Policy"] = getCspForFile(abs, relPosix, stat.mtimeMs);
    }

    const rangeHeader = req.headers.range;
    if (rangeHeader) {
      const parsedRange = parseByteRange(rangeHeader, totalSize);
      if (!parsedRange.ok) {
        res.writeHead(416, {
          ...headers,
          "Content-Range": `bytes */${totalSize}`,
          "Content-Length": 0,
        });
        res.end();
        return;
      }
      const { start, end } = parsedRange;
      const chunkLen = end - start + 1;
      headers["Content-Range"] = `bytes ${start}-${end}/${totalSize}`;
      headers["Content-Length"] = chunkLen;
      requestLog.push({ method, pathname, status: 206, range: `${start}-${end}/${totalSize}` });
      res.writeHead(206, headers);
      if (method === "HEAD") {
        res.end();
        return;
      }
      const stream = fs.createReadStream(abs, { start, end });
      stream.on("error", () => {
        if (!res.headersSent) res.writeHead(500);
        res.end();
      });
      stream.pipe(res);
      return;
    }

    headers["Content-Length"] = totalSize;
    requestLog.push({ method, pathname, status: 200, bytes: totalSize });
    res.writeHead(200, headers);
    if (method === "HEAD") {
      res.end();
      return;
    }
    const stream = fs.createReadStream(abs);
    stream.on("error", () => {
      if (!res.headersSent) res.writeHead(500);
      res.end();
    });
    stream.pipe(res);
  });

  await new Promise((resolve, reject) => {
    const onError = (err) => {
      server.off("listening", onListening);
      reject(err);
    };
    const onListening = () => {
      server.off("error", onError);
      resolve();
    };
    server.once("error", onError);
    server.once("listening", onListening);
    server.listen(port, host);
  });

  const addr = server.address();
  const actualPort = typeof addr === "object" && addr ? addr.port : port;
  const actualHost = typeof addr === "object" && addr && addr.address ? addr.address : host;
  const baseUrl = `http://${actualHost}:${actualPort}`;
  const entry = detectEntryPoints(resolvedRoot, baseUrl);

  let closed = false;
  const close = () => {
    if (closed) return Promise.resolve();
    closed = true;
    return new Promise((resolve) => {
      server.close(() => resolve());
      if (typeof server.closeAllConnections === "function") {
        server.closeAllConnections();
      }
    });
  };

  return {
    server,
    host: actualHost,
    port: actualPort,
    url: baseUrl,
    baseUrl,
    rootDir: resolvedRoot,
    layout: entry.layout,
    gamePath: entry.gamePath,
    launcherPath: entry.launcherPath,
    gameUrl: entry.gameUrl,
    launcherUrl: entry.launcherUrl,
    requestLog,
    buildStrictCsp,
    close,
  };
}

// Optional standalone CLI invocation for manual inspection
const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const args = process.argv.slice(2);
  let rootDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../..");
  let port = 0;
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--root" || args[i] === "--root-dir") rootDir = path.resolve(args[++i]);
    else if (args[i] === "--port") port = Number.parseInt(args[++i], 10) || 0;
  }
  const srv = await startFixtureServer({ rootDir, port });
  console.log(JSON.stringify({
    url: srv.url,
    port: srv.port,
    layout: srv.layout,
    gameUrl: srv.gameUrl,
    launcherUrl: srv.launcherUrl,
    rootDir: srv.rootDir,
  }));
  const shutdown = async () => {
    await srv.close();
    process.exit(0);
  };
  process.once("SIGINT", shutdown);
  process.once("SIGTERM", shutdown);
}
