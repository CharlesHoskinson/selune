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
  echo "Build the MoonBit bundle first: (cd \"${SCRIPT_DIR}\" && moon build --target js --release)" >&2
  exit 1
fi

TARGET_PATH="/"
if [[ "${DIRECT}" -eq 1 ]]; then
  TARGET_PATH="/web/index.html"
fi
URL="http://${HOST}:${PORT}${TARGET_PATH}"

echo "============================================================"
echo "  SelûneCraft — MoonBit 1.0 RC1 WebGL2 Voxel Sandbox"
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
  const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
  let filePath = path.resolve(root, "." + urlPath);
  if (!filePath.startsWith(root)) { res.writeHead(403); return res.end("Forbidden"); }
  if (fs.existsSync(filePath) && fs.statSync(filePath).isDirectory()) filePath = path.join(filePath, "index.html");
  if (!fs.existsSync(filePath)) { res.writeHead(404); return res.end("Not found"); }
  const stat = fs.statSync(filePath);
  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, { "Content-Type": mime[ext] || "application/octet-stream", "Content-Length": stat.size, "Cache-Control": "no-cache" });
  if (req.method === "HEAD") return res.end();
  fs.createReadStream(filePath).pipe(res);
}).listen(port, host);
' "${SCRIPT_DIR}" "${HOST}" "${PORT}"
