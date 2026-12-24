#!/usr/bin/env bash
set -euo pipefail

export LC_ALL=C TZ=UTC
export PATH="$HOME/.local/bin:${MOON_HOME:-$HOME/.moon}/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"

ACCEPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CHANGE_DIR="$(cd -- "${ACCEPT_DIR}/../.." && pwd)"
REPO_ROOT="$(cd -- "${CHANGE_DIR}/../../.." && pwd)"
BUILD_BASE="${PARALLAX_TARGET_DIR:-${TMPDIR:-$HOME/.cache/ai-scratch}/parallax-accept-build}"
mkdir -p "${BUILD_BASE}"

run_mbt_test_3targets() {
  local pkg="$1"
  local filter="$2"
  local tgt out
  for tgt in native js wasm-gc; do
    out="$(cd "${REPO_ROOT}/libs/jenevelle" && \
      moon test --frozen --deny-warn --target "${tgt}" \
        --target-dir "${BUILD_BASE}/mbt-${tgt}" \
        --filter "*${filter}*" "${pkg}" 2>&1)"
    if ! printf '%s\n' "${out}" | grep -Eq 'Total tests: [1-9][0-9]*, passed: [1-9][0-9]*, failed: 0\.'; then
      printf 'FAIL: non-vacuous test guard failed for %s (%s, filter=*%s*):\n%s\n' "${pkg}" "${tgt}" "${filter}" "${out}" >&2
      return 1
    fi
  done
}

run_chromium_parallax() {
  local receipt_out="${BUILD_BASE}/chromium-receipt.json"
  local pw_path
  pw_path="$(find "$HOME/.local/share/uv/tools" "$HOME/code" \
    -path "*playwright/driver/package/index.mjs" -o -path "*playwright-core/index.mjs" 2>/dev/null | head -n 1 || true)"
  if [[ -z "${pw_path}" ]]; then
    echo "TOOL_ERROR: playwright driver not found" >&2
    return 70
  fi
  local pw_scratch="${BUILD_BASE}/ms-playwright"
  mkdir -p "${pw_scratch}"
  local d base alt
  for d in "$HOME"/.cache/ms-playwright/chromium*; do
    [[ -e "$d" ]] || continue
    base="$(basename "$d")"
    ln -sfn "$d" "${pw_scratch}/${base}"
    alt="${base/1248/1255}"
    if [[ "${alt}" != "${base}" ]]; then
      ln -sfn "$d" "${pw_scratch}/${alt}"
    fi
  done
  (cd "${REPO_ROOT}" && unshare -Urn bash -c '
    ip link set lo up
    PLAYWRIGHT_CORE_PATH="'"${pw_path}"'" \
    PLAYWRIGHT_BROWSERS_PATH="'"${pw_scratch}"'" \
    node tools/jenevelle-v5-qa/parallax/run_parallax_chromium.mjs \
      --receipt "'"${receipt_out}"'" >/dev/null
  ')
  printf '%s' "${receipt_out}"
}
