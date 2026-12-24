#!/usr/bin/env bash
set -euo pipefail

# SelûneCraft v3 Zero-JS Reproducible Web & Launcher Build Script (pure bash, zero Python)
#
# Builds:
#   0. libs/jenevelle/codegen/cli --abi-v3 -> selune_wasm_gc_bridge_v3.mjs (Brotli q11/w22 <= 16,384 B)
#   1. src/web                 --target js / wasm-gc      -> selunecraft_mbt.mjs, selunecraft_wasm_gc.wasm
#   2. src/web_v3/app          --target js / wasm-gc      -> selunecraft_app_mbt.mjs, selunecraft_app_wasm_gc.wasm
#   3. src/web_v3/worker_entry --target js / wasm-gc      -> selunecraft_worker_mbt.mjs, selunecraft_worker_wasm_gc.wasm
#   4. src/launcher            --target js                -> games/selunecraft/launcher_mbt.mjs & site/launcher_mbt.mjs
#   5. Dual HTML shells: index.html (JS CSP without wasm-unsafe-eval) + index_wasm_gc.html (Wasm-GC CSP with wasm-unsafe-eval)
#      + generated selunecraft_loader_v3.mjs (instantiates selunecraft_app_wasm_gc.wasm via selune_wasm_gc_bridge_v3.mjs)
# Mirrors web/ bundles, HTML shells, styles.css, audio/, & assets/models/ -> site/play/ byte-for-byte (SWB3-072).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
JENEVELLE_DIR="${REPO_ROOT}/libs/jenevelle"
WEB_DIR="${SCRIPT_DIR}/web"
SITE_DIR="${REPO_ROOT}/site"
SITE_PLAY_DIR="${SITE_DIR}/play"

if ! command -v moon >/dev/null 2>&1; then
  if [[ -x "${MOON_HOME:-$HOME/.moon}/bin/moon" ]]; then
    export PATH="${MOON_HOME:-$HOME/.moon}/bin:${PATH}"
  else
    echo "ERROR: 'moon' binary not found on PATH or in ${MOON_HOME:-$HOME/.moon}/bin" >&2
    exit 1
  fi
fi

for cmd in moon node sha256sum cmp od; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "ERROR: required tool '${cmd}' not found on PATH" >&2
    exit 1
  fi
done

echo "=== [1/5] Generating Jenevelle v3 ABI bridge & building MoonBit release artifacts ==="
(
  cd "${JENEVELLE_DIR}"
  moon run --frozen --deny-warn --target js codegen/cli -- --abi-v3
)
(
  cd "${SCRIPT_DIR}"
  moon build --frozen --target js --release --deny-warn src/web
  moon build --frozen --target wasm-gc --release --deny-warn src/web
  moon build --frozen --target js --release --deny-warn src/web_v3/app
  moon build --frozen --target wasm-gc --release --deny-warn src/web_v3/app
  moon build --frozen --target js --release --deny-warn src/web_v3/worker_entry
  moon build --frozen --target wasm-gc --release --deny-warn src/web_v3/worker_entry
  moon build --frozen --target js --release --deny-warn src/launcher
)

GENERATED_GLUE_V3="${JENEVELLE_DIR}/wasm_bridge/glue/selune_wasm_gc_bridge_v3.mjs"
if [[ -f "${SCRIPT_DIR}/moon.work" ]]; then
  BUILT_WEB_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/web/web.js"
  BUILT_WEB_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/hoskinson/selunecraft/src/web/web.wasm"
  BUILT_APP_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/web_v3/app/app.js"
  BUILT_APP_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/hoskinson/selunecraft/src/web_v3/app/app.wasm"
  BUILT_WORKER_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/web_v3/worker_entry/worker_entry.js"
  BUILT_WORKER_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/hoskinson/selunecraft/src/web_v3/worker_entry/worker_entry.wasm"
  BUILT_LAUNCHER_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/launcher/launcher.js"
else
  BUILT_WEB_JS="${SCRIPT_DIR}/_build/js/release/build/src/web/web.js"
  BUILT_WEB_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/src/web/web.wasm"
  BUILT_APP_JS="${SCRIPT_DIR}/_build/js/release/build/src/web_v3/app/app.js"
  BUILT_APP_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/src/web_v3/app/app.wasm"
  BUILT_WORKER_JS="${SCRIPT_DIR}/_build/js/release/build/src/web_v3/worker_entry/worker_entry.js"
  BUILT_WORKER_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/src/web_v3/worker_entry/worker_entry.wasm"
  BUILT_LAUNCHER_JS="${SCRIPT_DIR}/_build/js/release/build/src/launcher/launcher.js"
fi

for built in \
  "${GENERATED_GLUE_V3}" \
  "${BUILT_WEB_JS}" \
  "${BUILT_WEB_WASM}" \
  "${BUILT_APP_JS}" \
  "${BUILT_APP_WASM}" \
  "${BUILT_WORKER_JS}" \
  "${BUILT_WORKER_WASM}" \
  "${BUILT_LAUNCHER_JS}"; do
  if [[ ! -s "${built}" ]]; then
    echo "ERROR: expected build output missing or empty: ${built}" >&2
    exit 1
  fi
done

echo "=== [2/5] Staging & validating outputs before installing release tree ==="
mkdir -p "${WEB_DIR}" "${SITE_DIR}" "${SITE_PLAY_DIR}"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selunecraft-build-web.XXXXXX")"
trap 'rm -rf "${STAGE_DIR:?}"' EXIT

mkdir -p "${STAGE_DIR}/web" "${STAGE_DIR}/site/play"

cp -f "${BUILT_WEB_JS}" "${STAGE_DIR}/web/selunecraft_mbt.mjs"
cp -f "${BUILT_WEB_WASM}" "${STAGE_DIR}/web/selunecraft_wasm_gc.wasm"
cp -f "${BUILT_APP_JS}" "${STAGE_DIR}/web/selunecraft_app_mbt.mjs"
cp -f "${BUILT_APP_WASM}" "${STAGE_DIR}/web/selunecraft_app_wasm_gc.wasm"
cp -f "${BUILT_WORKER_JS}" "${STAGE_DIR}/web/selunecraft_worker_mbt.mjs"
cp -f "${BUILT_WORKER_WASM}" "${STAGE_DIR}/web/selunecraft_worker_wasm_gc.wasm"
cp -f "${GENERATED_GLUE_V3}" "${STAGE_DIR}/web/selune_wasm_gc_bridge_v3.mjs"
cp -f "${BUILT_LAUNCHER_JS}" "${STAGE_DIR}/launcher_mbt.mjs"

APP_V_TAG="$(sha256sum "${STAGE_DIR}/web/selunecraft_app_mbt.mjs" | cut -c1-8)"
CSS_V_TAG="$(sha256sum "${WEB_DIR}/styles.css" | cut -c1-8)"

# Deterministically emit the minimal Wasm-GC ABI v3 Handshake Preview loader via codegen/cli (zero heredoc JS)
(
  cd "${JENEVELLE_DIR}"
  moon run --frozen --deny-warn --target js codegen/cli -- \
    --abi-v3-loader \
    "${STAGE_DIR}/web/selunecraft_loader_v3.mjs" \
    "./selune_wasm_gc_bridge_v3.mjs?v=${APP_V_TAG}" \
    "./selunecraft_app_wasm_gc.wasm?v=${APP_V_TAG}" \
    "./selunecraft_app_mbt.mjs?v=${APP_V_TAG}" \
    "selune_app_wasm_gc_boot"
)

MIRROR_FILES=(
  selunecraft_mbt.mjs
  selunecraft_wasm_gc.wasm
  selunecraft_app_mbt.mjs
  selunecraft_app_wasm_gc.wasm
  selunecraft_worker_mbt.mjs
  selunecraft_worker_wasm_gc.wasm
  selune_wasm_gc_bridge_v3.mjs
  selunecraft_loader_v3.mjs
  styles.css
  index.html
  index_wasm_gc.html
)

for f in styles.css index.html; do
  if [[ ! -s "${WEB_DIR}/${f}" ]]; then
    echo "ERROR: missing required web asset: ${WEB_DIR}/${f}" >&2
    exit 1
  fi
  cp -f "${WEB_DIR}/${f}" "${STAGE_DIR}/web/${f}"
done

# Stamp fresh SHA-8 cache-bust query parameters into staged index.html so normal browser reloads never serve stale bundles
sed -i -E \
  -e "s|href=\"\./styles\.css(\?v=[^\"]*)?\"|href=\"./styles.css?v=${CSS_V_TAG}\"|g" \
  -e "s|src=\"\./selunecraft_app_mbt\.mjs(\?v=[^\"]*)?\"|src=\"./selunecraft_app_mbt.mjs?v=${APP_V_TAG}\"|g" \
  "${STAGE_DIR}/web/index.html"

# Deterministically derive index_wasm_gc.html from index.html (strict dual CSP, SWB3-005, honest Wasm-GC ABI v3 Handshake Preview label)
sed \
  -e "s|script-src 'self';|script-src 'self' 'wasm-unsafe-eval';|g" \
  -e 's|<title>SelûneCraft v3 — MoonBit 1.0 RC3 Survival &amp; Creative Voxel Engine</title>|<title>SelûneCraft v3 — Wasm-GC ABI v3 Handshake Preview</title>\n  <meta name="selunecraft-profile" content="wasm_gc_abi_preview" />|g' \
  -e "s|src=\"./selunecraft_app_mbt.mjs?v=${APP_V_TAG}\"|src=\"./selunecraft_loader_v3.mjs?v=${APP_V_TAG}\"|g" \
  "${STAGE_DIR}/web/index.html" > "${STAGE_DIR}/web/index_wasm_gc.html"

if ! grep -q 'href="../selunecraft.html">Back to SelûneCraft docs</a>' "${STAGE_DIR}/web/index.html"; then
  echo "ERROR: staged index.html is missing the published docs back-link" >&2
  exit 1
fi

RETIRED_JS_FILES=(
  atlas.js
  audio.js
  webgl.js
  ui.js
  main.js
  opfs_regions.js
  gen_worker.js
)
for retired in "${RETIRED_JS_FILES[@]}"; do
  if [[ -e "${WEB_DIR}/${retired}" || -e "${SITE_PLAY_DIR}/${retired}" ]]; then
    echo "ERROR: retired hand-written JS file still present (SWB3-071): ${retired}" >&2
    exit 1
  fi
done

if [[ ! -d "${WEB_DIR}/audio" ]]; then
  echo "ERROR: missing required audio directory: ${WEB_DIR}/audio" >&2
  exit 1
fi

echo "=== [3/5] Verifying staged JS syntax (node --check), Wasm headers & SWB3-006 Brotli glue cap ==="
STAGED_NODE_CHECK=(
  "${STAGE_DIR}/launcher_mbt.mjs"
  "${SCRIPT_DIR}/launcher.js"
  "${STAGE_DIR}/web/selunecraft_mbt.mjs"
  "${STAGE_DIR}/web/selunecraft_app_mbt.mjs"
  "${STAGE_DIR}/web/selunecraft_worker_mbt.mjs"
  "${STAGE_DIR}/web/selune_wasm_gc_bridge_v3.mjs"
  "${STAGE_DIR}/web/selunecraft_loader_v3.mjs"
)
for mod in "${STAGED_NODE_CHECK[@]}"; do
  node --check "${mod}"
done

for wasm_file in \
  "${STAGE_DIR}/web/selunecraft_wasm_gc.wasm" \
  "${STAGE_DIR}/web/selunecraft_app_wasm_gc.wasm" \
  "${STAGE_DIR}/web/selunecraft_worker_wasm_gc.wasm"; do
  staged_magic="$(head -c 4 "${wasm_file}" | od -An -tx1 | tr -d ' \n')"
  if [[ "${staged_magic}" != "0061736d" ]]; then
    echo "ERROR: invalid Wasm magic header (${staged_magic}) in ${wasm_file}" >&2
    exit 1
  fi
done

node -e '
const fs = require("node:fs");
const zlib = require("node:zlib");
let totalRaw = 0, totalBr = 0;
for (const p of process.argv.slice(1)) {
  const raw = fs.readFileSync(p);
  const br = zlib.brotliCompressSync(raw, {
    params: {
      [zlib.constants.BROTLI_PARAM_QUALITY]: 11,
      [zlib.constants.BROTLI_PARAM_LGWIN]: 22,
    },
  });
  totalRaw += raw.length;
  totalBr += br.length;
  console.log(`SWB3-006 glue ${p.split("/").pop()}: raw=${raw.length} B, brotli_q11_w22=${br.length} B`);
}
console.log(`SWB3-006 total generated glue: raw=${totalRaw} B, brotli_q11_w22=${totalBr} B (cap=16384 B)`);
if (totalBr > 16384) {
  console.error("ERROR: SWB3-006 glue budget exceeded");
  process.exit(1);
}
' "${STAGE_DIR}/web/selune_wasm_gc_bridge_v3.mjs" "${STAGE_DIR}/web/selunecraft_loader_v3.mjs"

echo "=== [4/5] Installing validated audio/models and atomic bundle updates into web/ and site/ ==="
if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete-after "${WEB_DIR}/audio/" "${SITE_PLAY_DIR}/audio/"
  if [[ -d "${WEB_DIR}/assets/models" ]]; then
    mkdir -p "${SITE_PLAY_DIR}/assets/models"
    rsync -a --delete-after "${WEB_DIR}/assets/models/" "${SITE_PLAY_DIR}/assets/models/"
  fi
else
  AUDIO_NEXT="${SITE_PLAY_DIR}/.audio.next.$$"
  AUDIO_OLD="${SITE_PLAY_DIR}/.audio.old.$$"
  rm -rf "${AUDIO_NEXT:?}" "${AUDIO_OLD:?}"
  cp -a "${WEB_DIR}/audio" "${AUDIO_NEXT}"
  if [[ -d "${SITE_PLAY_DIR}/audio" ]]; then
    mv "${SITE_PLAY_DIR}/audio" "${AUDIO_OLD}"
  fi
  mv "${AUDIO_NEXT}" "${SITE_PLAY_DIR}/audio"
  rm -rf "${AUDIO_OLD:?}"
  if [[ -d "${WEB_DIR}/assets/models" ]]; then
    mkdir -p "${SITE_PLAY_DIR}/assets"
    cp -a "${WEB_DIR}/assets/models" "${SITE_PLAY_DIR}/assets/"
  fi
fi

install_atomic() {
  local src="$1" dst="$2"
  local tmp="${dst}.tmp.$$"
  cp -f "${src}" "${tmp}"
  mv -f "${tmp}" "${dst}"
}

for f in \
  selunecraft_mbt.mjs \
  selunecraft_wasm_gc.wasm \
  selunecraft_app_mbt.mjs \
  selunecraft_app_wasm_gc.wasm \
  selunecraft_worker_mbt.mjs \
  selunecraft_worker_wasm_gc.wasm \
  selune_wasm_gc_bridge_v3.mjs \
  selunecraft_loader_v3.mjs \
  index.html \
  index_wasm_gc.html; do
  install_atomic "${STAGE_DIR}/web/${f}" "${WEB_DIR}/${f}"
done
install_atomic "${STAGE_DIR}/launcher_mbt.mjs" "${SCRIPT_DIR}/launcher_mbt.mjs"
install_atomic "${STAGE_DIR}/launcher_mbt.mjs" "${SITE_DIR}/launcher_mbt.mjs"

for f in "${MIRROR_FILES[@]}"; do
  install_atomic "${STAGE_DIR}/web/${f}" "${SITE_PLAY_DIR}/${f}"
done

cmp -s "${SCRIPT_DIR}/launcher_mbt.mjs" "${SITE_DIR}/launcher_mbt.mjs" || {
  echo "ERROR: launcher_mbt.mjs mismatch between games/selunecraft/ and site/" >&2
  exit 1
}
for f in "${MIRROR_FILES[@]}"; do
  cmp -s "${WEB_DIR}/${f}" "${SITE_PLAY_DIR}/${f}" || {
    echo "ERROR: mirrored file mismatch for ${f}" >&2
    exit 1
  }
done

echo "=== [5/5] Artifact sizes and SHA-256 digests ==="
REPORT_FILES=(
  "${WEB_DIR}/selunecraft_mbt.mjs"
  "${WEB_DIR}/selunecraft_wasm_gc.wasm"
  "${WEB_DIR}/selunecraft_app_mbt.mjs"
  "${WEB_DIR}/selunecraft_app_wasm_gc.wasm"
  "${WEB_DIR}/selunecraft_worker_mbt.mjs"
  "${WEB_DIR}/selunecraft_worker_wasm_gc.wasm"
  "${WEB_DIR}/selune_wasm_gc_bridge_v3.mjs"
  "${WEB_DIR}/selunecraft_loader_v3.mjs"
  "${WEB_DIR}/index.html"
  "${WEB_DIR}/index_wasm_gc.html"
  "${SCRIPT_DIR}/launcher_mbt.mjs"
  "${SITE_DIR}/launcher_mbt.mjs"
  "${SITE_PLAY_DIR}/selunecraft_app_mbt.mjs"
  "${SITE_PLAY_DIR}/selunecraft_loader_v3.mjs"
  "${SITE_PLAY_DIR}/index.html"
  "${SITE_PLAY_DIR}/index_wasm_gc.html"
)

printf "%-56s %12s  %s\n" "ARTIFACT" "BYTES" "SHA-256"
printf "%-56s %12s  %s\n" "--------------------------------------------------------" "------------" "----------------------------------------------------------------"
for artifact in "${REPORT_FILES[@]}"; do
  rel="${artifact#"${REPO_ROOT}/"}"
  bytes="$(wc -c < "${artifact}" | tr -d '[:space:]')"
  digest="$(sha256sum "${artifact}" | awk '{print $1}')"
  printf "%-56s %12s  %s\n" "${rel}" "${bytes}" "${digest}"
done

echo "BUILD_WEB_OK: all pure-MoonBit v3 JS/Wasm-GC/worker/glue/loader/dual-HTML bundles built, mirrored, and verified."
