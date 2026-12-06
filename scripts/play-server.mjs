#!/usr/bin/env node
// Local SeluneCraft v3 play server with a default F9 bug-shot directory.
// Serves site/ on http://127.0.0.1:4173/play/ and saves POST /__selunecraft/bugshot
// directly into target/bugshots/ (plus latest.png and latest.json) with no Save-As dialog.

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "..");
const SITE_ROOT = path.resolve(process.env.SITE_ROOT || path.join(REPO_ROOT, "site"));
const BUGSHOT_DIR = path.resolve(process.env.BUGSHOT_DIR || path.join(REPO_ROOT, "target", "bugshots"));
const BUGSHOT_REL = path.relative(REPO_ROOT, BUGSHOT_DIR).replace(/\\/g, "/") || "target/bugshots";
const PORT = Number.parseInt(process.env.PORT || "4173", 10);
const HOST = process.env.HOST || "127.0.0.1";
const MAX_BODY_BYTES = 16 * 1024 * 1024;
const PNG_MAGIC = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".glb": "model/gltf-binary",
  ".mp3": "audio/mpeg",
  ".ogg": "audio/ogg",
  ".wav": "audio/wav",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
};

function sanitizeBase(raw) {
  const cleaned = String(raw || "")
    .replace(/[^A-Za-z0-9._-]/g, "_")
    .replace(/^\.+/, "")
    .slice(0, 120);
  if (cleaned.length > 0) return cleaned;
  const iso = new Date().toISOString().replace(/[-:]/g, "").replace(/\.\d+Z$/, "Z");
  return `selunecraft-debug-${iso}`;
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on("data", (chunk) => {
      total += chunk.length;
      if (total > MAX_BODY_BYTES) {
        reject(new Error("payload_too_large"));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString("utf8")));
      } catch {
        reject(new Error("invalid_json"));
      }
    });
    req.on("error", reject);
  });
}

async function handleSaveBugshot(req, res) {
  let body;
  try {
    body = await readJsonBody(req);
  } catch (err) {
    const status = err && err.message === "payload_too_large" ? 413 : 400;
    sendJson(res, status, { ok: false, error: err ? err.message : "bad_request" });
    return;
  }

  const base = sanitizeBase(body && body.base);
  const pngDataUrl = typeof body?.pngDataUrl === "string" ? body.pngDataUrl : "";
  const stateJson = typeof body?.stateJson === "string" ? body.stateJson : "{}";

  fs.mkdirSync(BUGSHOT_DIR, { recursive: true });

  let pngBytes = 0;
  let pngSaved = false;
  const pngFile = `${base}.png`;
  const jsonFile = `${base}.json`;
  const pngPath = path.join(BUGSHOT_DIR, pngFile);
  const jsonPath = path.join(BUGSHOT_DIR, jsonFile);

  if (pngDataUrl.startsWith("data:image/png;base64,")) {
    const b64 = pngDataUrl.slice("data:image/png;base64,".length);
    const buf = Buffer.from(b64, "base64");
    if (buf.length >= 8 && buf.subarray(0, 8).equals(PNG_MAGIC)) {
      fs.writeFileSync(pngPath, buf);
      fs.writeFileSync(path.join(BUGSHOT_DIR, "latest.png"), buf);
      pngBytes = buf.length;
      pngSaved = true;
    }
  }

  let formattedJson = stateJson;
  try {
    const parsed = JSON.parse(stateJson);
    parsed.savedLocation = {
      dir: BUGSHOT_REL,
      absDir: BUGSHOT_DIR,
      pngPath: pngSaved ? pngPath : null,
      jsonPath,
      latestPngPath: pngSaved ? path.join(BUGSHOT_DIR, "latest.png") : null,
      latestJsonPath: path.join(BUGSHOT_DIR, "latest.json"),
    };
    formattedJson = JSON.stringify(parsed, null, 2) + "\n";
  } catch {
    // Keep raw text if caller passed non-JSON text.
  }

  fs.writeFileSync(jsonPath, formattedJson, "utf8");
  fs.writeFileSync(path.join(BUGSHOT_DIR, "latest.json"), formattedJson, "utf8");

  console.log(
    `[bugshot] saved ${pngSaved ? `${pngPath} (${pngBytes} B) + ` : ""}${jsonPath}`
  );
  sendJson(res, 200, {
    ok: true,
    dir: BUGSHOT_REL,
    absDir: BUGSHOT_DIR,
    pngSaved,
    pngFile,
    jsonFile,
    pngPath: pngSaved ? pngPath : null,
    jsonPath,
    pngBytes,
  });
}

function handleListBugshots(res) {
  fs.mkdirSync(BUGSHOT_DIR, { recursive: true });
  const entries = fs
    .readdirSync(BUGSHOT_DIR)
    .filter((f) => f.endsWith(".png") || f.endsWith(".json"))
    .sort()
    .reverse();
  sendJson(res, 200, {
    ok: true,
    dir: BUGSHOT_REL,
    absDir: BUGSHOT_DIR,
    files: entries,
  });
}

const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);

  if (req.method === "POST" && urlPath === "/__selunecraft/bugshot") {
    handleSaveBugshot(req, res).catch((err) => {
      sendJson(res, 500, { ok: false, error: String(err && err.message ? err.message : err) });
    });
    return;
  }

  if (req.method === "GET" && urlPath === "/__selunecraft/bugshots") {
    handleListBugshots(res);
    return;
  }

  let rel = urlPath === "/" ? "/play/index.html" : urlPath;
  if (rel.endsWith("/")) rel += "index.html";
  const filePath = path.resolve(SITE_ROOT, rel.slice(1));
  if (!filePath.startsWith(SITE_ROOT) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Not found");
    return;
  }
  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, {
    "Content-Type": MIME[ext] || "application/octet-stream",
    "Cache-Control": "no-store",
  });
  fs.createReadStream(filePath).pipe(res);
});

server.listen(PORT, HOST, () => {
  fs.mkdirSync(BUGSHOT_DIR, { recursive: true });
  console.log(`SELUNECRAFT_LIVE_URL=http://localhost:${PORT}/play/`);
  console.log(`SELUNECRAFT_BUGSHOT_DIR=${BUGSHOT_DIR}`);
});
