#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-8765}"
HOST="${HOST:-127.0.0.1}"
DIRECT=0
NO_OPEN=0

usage() {
  cat <<'EOF'
Usage: play.sh [OPTIONS]

Serve the SelûneCraft HTML Website & Launcher locally on http://127.0.0.1:8765/.

Options:
  --port N     TCP port to listen on (default: 8765 or $PORT)
  --host H     Bind address (default: 127.0.0.1 or $HOST)
  --direct     Open /web/index.html directly instead of the launcher website
  --no-open    Do not attempt to open a browser automatically
  -h, --help   Show this help message and exit
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --port requires a numeric argument." >&2
        exit 2
      fi
      PORT="$2"
      shift 2
      ;;
    --port=*)
      PORT="${1#*=}"
      shift
      ;;
    --host)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --host requires an argument." >&2
        exit 2
      fi
      HOST="$2"
      shift 2
      ;;
    --host=*)
      HOST="${1#*=}"
      shift
      ;;
    --direct)
      DIRECT=1
      shift
      ;;
    --no-open)
      NO_OPEN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ ! "${PORT}" =~ ^[0-9]+$ ]]; then
  echo "ERROR: Invalid port '${PORT}'." >&2
  exit 2
fi

if [[ ! -f "${SCRIPT_DIR}/web/selunecraft_mbt.mjs" ]]; then
  echo "ERROR: ${SCRIPT_DIR}/web/selunecraft_mbt.mjs not found." >&2
  echo "Build the MoonBit bundle first: (cd \"${SCRIPT_DIR}\" && moon build --frozen --deny-warn --target js --release)" >&2
  exit 1
fi

TARGET_PATH="/"
if [[ "${DIRECT}" -eq 1 ]]; then
  TARGET_PATH="/web/index.html"
fi
URL="http://${HOST}:${PORT}${TARGET_PATH}"

echo "============================================================"
echo "  SelûneCraft — MoonBit 1.0 RC3 WebGL2 Voxel Sandbox"
echo "  Launcher: http://${HOST}:${PORT}/"
echo "  Direct:   http://${HOST}:${PORT}/web/index.html"
echo "  Opening:  ${URL}"
echo "  Press Ctrl+C to stop the local server."
echo "============================================================"

if [[ "${NO_OPEN}" -eq 0 ]]; then
  if command -v xdg-open >/dev/null 2>&1 && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    (sleep 0.4 && xdg-open "${URL}" >/dev/null 2>&1 || true) &
  elif command -v open >/dev/null 2>&1 && [[ "$(uname -s)" == "Darwin" ]]; then
    (sleep 0.4 && open "${URL}" >/dev/null 2>&1 || true) &
  fi
fi

if ! command -v node >/dev/null 2>&1; then
  echo "ERROR: 'node' not found on PATH. Install Node.js 22+ to serve SelûneCraft locally." >&2
  exit 1
fi

exec node -e '
const http = require("node:http");
const fs = require("node:fs");
const path = require("node:path");
const root = path.resolve(process.argv[1]);
const host = process.argv[2];
const port = Number(process.argv[3]);
const mime = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".mp3": "audio/mpeg",
  ".ico": "image/x-icon",
};
http.createServer((req, res) => {
  let urlPath;
  try {
    urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
  } catch {
    res.writeHead(400);
    return res.end("Bad Request");
  }
  if (urlPath.includes("\0")) {
    res.writeHead(400);
    return res.end("Bad Request");
  }
  let filePath = path.resolve(root, "." + urlPath);
  const rootPrefix = root.endsWith(path.sep) ? root : root + path.sep;
  if (filePath !== root && !filePath.startsWith(rootPrefix)) {
    res.writeHead(403);
    return res.end("Forbidden");
  }
  let realFile;
  try {
    let st = fs.statSync(filePath);
    if (st.isDirectory()) filePath = path.join(filePath, "index.html");
    realFile = fs.realpathSync(filePath);
    if (realFile !== root && !realFile.startsWith(rootPrefix)) {
      res.writeHead(403);
      return res.end("Forbidden");
    }
  } catch {
    res.writeHead(404);
    return res.end("Not found");
  }
  let stat;
  try {
    stat = fs.statSync(realFile);
  } catch {
    res.writeHead(404);
    return res.end("Not found");
  }
  if (!stat.isFile()) { res.writeHead(404); return res.end("Not found"); }
  const ext = path.extname(realFile).toLowerCase();
  const contentType = mime[ext] || "application/octet-stream";
  const pipeSafe = (opts) => {
    const s = fs.createReadStream(realFile, opts);
    s.on("error", () => {
      if (!res.headersSent) { res.writeHead(404); res.end("Not found"); }
      else res.destroy();
    });
    s.pipe(res);
  };
  const rangeHdr = req.headers.range;
  if (rangeHdr && typeof rangeHdr === "string") {
    const m = /^bytes=(\d*)-(\d*)$/.exec(rangeHdr.trim());
    if (!m || (!m[1] && !m[2])) {
      res.writeHead(416, { "Content-Range": `bytes */${stat.size}` });
      return res.end();
    }
    let start = m[1] ? Number(m[1]) : Math.max(0, stat.size - Number(m[2]));
    let end = m[2] ? (m[1] ? Number(m[2]) : stat.size - 1) : stat.size - 1;
    if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || start >= stat.size || end < start) {
      res.writeHead(416, { "Content-Range": `bytes */${stat.size}` });
      return res.end();
    }
    end = Math.min(end, stat.size - 1);
    const len = end - start + 1;
    res.writeHead(206, {
      "Content-Type": contentType,
      "Content-Range": `bytes ${start}-${end}/${stat.size}`,
      "Content-Length": len,
      "Accept-Ranges": "bytes",
      "Cache-Control": "no-cache",
    });
    if (req.method === "HEAD") return res.end();
    return pipeSafe({ start, end });
  }
  res.writeHead(200, {
    "Content-Type": contentType,
    "Content-Length": stat.size,
    "Accept-Ranges": "bytes",
    "Cache-Control": "no-cache",
  });
  if (req.method === "HEAD") return res.end();
  pipeSafe();
}).listen(port, host);
' "${SCRIPT_DIR}" "${HOST}" "${PORT}"
