#!/usr/bin/env bash
set -euo pipefail

# Gap MB5 — Reproducible SelûneCraft Web & Launcher Build Script (pure bash, zero Python)
#
# Builds:
#   1. src/web      --target js --release      -> games/selunecraft/web/selunecraft_mbt.mjs
#   2. src/web      --target wasm-gc --release -> games/selunecraft/web/selunecraft_wasm_gc.wasm
#   3. src/launcher --target js --release      -> games/selunecraft/launcher_mbt.mjs & site/launcher_mbt.mjs
# Mirrors web/ bundles & assets -> site/play/ (preserving site/play/index.html docs link),
# runs `node --check` on every JS/MJS module, validates Wasm magic header & byte parity,
# and prints exact byte sizes and SHA-256 digests.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
WEB_DIR="${SCRIPT_DIR}/web"
SITE_DIR="${REPO_ROOT}/site"
SITE_PLAY_DIR="${SITE_DIR}/play"

if ! command -v moon >/dev/null 2>&1; then
  if [[ -x "${HOME}/.moon/bin/moon" ]]; then
    export PATH="${HOME}/.moon/bin:${PATH}"
  else
    echo "ERROR: 'moon' binary not found on PATH or in ${HOME}/.moon/bin" >&2
    exit 1
  fi
fi

for cmd in moon node sha256sum cmp sed od; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "ERROR: required tool '${cmd}' not found on PATH" >&2
    exit 1
  fi
done

echo "=== [1/5] Building MoonBit release artifacts in ${SCRIPT_DIR} ==="
(
  cd "${SCRIPT_DIR}"
  moon build --frozen --target js --release --deny-warn src/web
  moon build --frozen --target wasm-gc --release --deny-warn src/web
  moon build --frozen --target js --release --deny-warn src/launcher
)

if [[ -f "${SCRIPT_DIR}/moon.work" ]]; then
  BUILT_WEB_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/web/web.js"
  BUILT_WEB_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/hoskinson/selunecraft/src/web/web.wasm"
  BUILT_LAUNCHER_JS="${SCRIPT_DIR}/_build/js/release/build/hoskinson/selunecraft/src/launcher/launcher.js"
else
  BUILT_WEB_JS="${SCRIPT_DIR}/_build/js/release/build/src/web/web.js"
  BUILT_WEB_WASM="${SCRIPT_DIR}/_build/wasm-gc/release/build/src/web/web.wasm"
  BUILT_LAUNCHER_JS="${SCRIPT_DIR}/_build/js/release/build/src/launcher/launcher.js"
fi

for built in "${BUILT_WEB_JS}" "${BUILT_WEB_WASM}" "${BUILT_LAUNCHER_JS}"; do
  if [[ ! -s "${built}" ]]; then
    echo "ERROR: expected build output missing or empty: ${built}" >&2
    exit 1
  fi
done

echo "=== [2/5] Staging & validating outputs before installing release tree (Audit3 P2-2) ==="
mkdir -p "${WEB_DIR}" "${SITE_DIR}" "${SITE_PLAY_DIR}"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selunecraft-build-web.XXXXXX")"
trap 'rm -rf "${STAGE_DIR:?}"' EXIT

mkdir -p "${STAGE_DIR}/web" "${STAGE_DIR}/site/play"

cp -f "${BUILT_WEB_JS}" "${STAGE_DIR}/web/selunecraft_mbt.mjs"
cp -f "${BUILT_WEB_WASM}" "${STAGE_DIR}/web/selunecraft_wasm_gc.wasm"
cp -f "${BUILT_LAUNCHER_JS}" "${STAGE_DIR}/launcher_mbt.mjs"

MIRROR_FILES=(
  selunecraft_mbt.mjs
  selunecraft_wasm_gc.wasm
  atlas.js
  audio.js
  webgl.js
  ui.js
  main.js
  opfs_regions.js
  gen_worker.js
  styles.css
)

for f in atlas.js audio.js webgl.js ui.js main.js opfs_regions.js gen_worker.js styles.css; do
  if [[ ! -s "${WEB_DIR}/${f}" ]]; then
    echo "ERROR: missing required web asset: ${WEB_DIR}/${f}" >&2
    exit 1
  fi
  cp -f "${WEB_DIR}/${f}" "${STAGE_DIR}/web/${f}"
done

# Mirror web/index.html -> staged site/play/index.html while keeping the published-site docs back-link
# required by site/verify_mbt (`../selunecraft.html` / "Back to SelûneCraft docs").
sed \
  -e 's|href="\.\./index\.html">Back to SelûneCraft launcher</a>|href="../selunecraft.html">Back to SelûneCraft docs</a>|g' \
  "${WEB_DIR}/index.html" > "${STAGE_DIR}/site/play/index.html"

if ! grep -q 'href="../selunecraft.html">Back to SelûneCraft docs</a>' "${STAGE_DIR}/site/play/index.html"; then
  echo "ERROR: staged site/play/index.html is missing the published docs back-link" >&2
  exit 1
fi

if [[ ! -d "${WEB_DIR}/audio" ]]; then
  echo "ERROR: missing required audio directory: ${WEB_DIR}/audio" >&2
  exit 1
fi

# Validate ALL staged JS modules and Wasm magic header BEFORE mutating any release destination!
echo "=== [3/5] Verifying staged JS syntax (node --check) and Wasm header ==="
STAGED_NODE_CHECK=(
  "${STAGE_DIR}/launcher_mbt.mjs"
  "${SCRIPT_DIR}/launcher.js"
  "${STAGE_DIR}/web/selunecraft_mbt.mjs"
  "${STAGE_DIR}/web/atlas.js"
  "${STAGE_DIR}/web/audio.js"
  "${STAGE_DIR}/web/webgl.js"
  "${STAGE_DIR}/web/ui.js"
  "${STAGE_DIR}/web/main.js"
  "${STAGE_DIR}/web/opfs_regions.js"
  "${STAGE_DIR}/web/gen_worker.js"
)
for mod in "${STAGED_NODE_CHECK[@]}"; do
  node --check "${mod}"
done

staged_magic="$(head -c 4 "${STAGE_DIR}/web/selunecraft_wasm_gc.wasm" | od -An -tx1 | tr -d ' \n')"
if [[ "${staged_magic}" != "0061736d" ]]; then
  echo "ERROR: invalid Wasm magic header (${staged_magic}) in staged wasm" >&2
  exit 1
fi

echo "=== [4/5] Installing validated audio bank and atomic bundle updates into web/ and site/ ==="
# Mirror audio bank cleanly BEFORE replacing JS/Wasm/HTML bundles so any copy failure
# leaves the existing code bundles untouched (`Audit4 P2-1`).
if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete-after "${WEB_DIR}/audio/" "${SITE_PLAY_DIR}/audio/"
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
fi

install_atomic() {
  local src="$1" dst="$2"
  local tmp="${dst}.tmp.$$"
  cp -f "${src}" "${tmp}"
  mv -f "${tmp}" "${dst}"
}

install_atomic "${STAGE_DIR}/web/selunecraft_mbt.mjs" "${WEB_DIR}/selunecraft_mbt.mjs"
install_atomic "${STAGE_DIR}/web/selunecraft_wasm_gc.wasm" "${WEB_DIR}/selunecraft_wasm_gc.wasm"
install_atomic "${STAGE_DIR}/launcher_mbt.mjs" "${SCRIPT_DIR}/launcher_mbt.mjs"
install_atomic "${STAGE_DIR}/launcher_mbt.mjs" "${SITE_DIR}/launcher_mbt.mjs"

for f in "${MIRROR_FILES[@]}"; do
  install_atomic "${STAGE_DIR}/web/${f}" "${SITE_PLAY_DIR}/${f}"
done
install_atomic "${STAGE_DIR}/site/play/index.html" "${SITE_PLAY_DIR}/index.html"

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
  "${SCRIPT_DIR}/launcher_mbt.mjs"
  "${SITE_DIR}/launcher_mbt.mjs"
  "${SITE_PLAY_DIR}/selunecraft_mbt.mjs"
  "${SITE_PLAY_DIR}/selunecraft_wasm_gc.wasm"
  "${SITE_PLAY_DIR}/index.html"
)

printf "%-52s %12s  %s\n" "ARTIFACT" "BYTES" "SHA-256"
printf "%-52s %12s  %s\n" "----------------------------------------------------" "------------" "----------------------------------------------------------------"
for artifact in "${REPORT_FILES[@]}"; do
  rel="${artifact#"${REPO_ROOT}/"}"
  bytes="$(wc -c < "${artifact}" | tr -d '[:space:]')"
  digest="$(sha256sum "${artifact}" | awk '{print $1}')"
  printf "%-52s %12s  %s\n" "${rel}" "${bytes}" "${digest}"
done

echo "BUILD_WEB_OK: all JS/Wasm-GC/launcher bundles built, mirrored, and verified."
