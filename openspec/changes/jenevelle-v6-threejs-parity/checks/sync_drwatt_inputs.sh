#!/usr/bin/env bash
set -euo pipefail

export LC_ALL=C TZ=UTC

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CHANGE_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd -- "${CHANGE_DIR}/../../.." && pwd)"
INPUTS_DIR="${SCRIPT_DIR}/inputs"
BUNDLER_SRC="/home/charl/workflowskills/skills/animation-demo/scripts/bundle_file_demo.mjs"

MODE="${1:-sync}"

sync_inputs() {
  rm -rf "${INPUTS_DIR:?}"
  mkdir -p "${INPUTS_DIR}/runtime/generated" "${INPUTS_DIR}/v6_proofs" "${INPUTS_DIR}/bundler"

  # 1. Exact mirror of libs/jenevelle/runtime/
  for f in "${REPO_ROOT}"/libs/jenevelle/runtime/*.mjs \
           "${REPO_ROOT}"/libs/jenevelle/runtime/*.d.ts \
           "${REPO_ROOT}"/libs/jenevelle/runtime/package.json; do
    cp -p "$f" "${INPUTS_DIR}/runtime/"
  done
  cp -p "${REPO_ROOT}/libs/jenevelle/runtime/generated/v6_bridge.mjs" "${INPUTS_DIR}/runtime/generated/"
  cp -p "${REPO_ROOT}/libs/jenevelle/runtime/generated/shader-digests.json" "${INPUTS_DIR}/runtime/generated/"

  # 2. Exact mirror of libs/jenevelle/v6_proofs/ with standalone moon.mod for hermetic moon prove
  for f in "${REPO_ROOT}"/libs/jenevelle/v6_proofs/*.mbt \
           "${REPO_ROOT}"/libs/jenevelle/v6_proofs/*.mbtp \
           "${REPO_ROOT}"/libs/jenevelle/v6_proofs/moon.pkg \
           "${REPO_ROOT}"/libs/jenevelle/v6_proofs/pkg.generated.mbti; do
    cp -p "$f" "${INPUTS_DIR}/v6_proofs/"
  done
  cat > "${INPUTS_DIR}/v6_proofs/moon.mod" <<'EOF'
name = "hoskinson/jenevelle_v6_proofs_snapshot"
version = "0.1.0"
license = "Apache-2.0"
preferred_target = "js"
description = "Hermetic snapshot module for dual-prelude moon prove inside DrWatt verification"
EOF

  # 3. Pinned offline file:// bundler copy
  if [[ ! -f "${BUNDLER_SRC}" ]]; then
    echo "ERROR: missing bundler source ${BUNDLER_SRC}" >&2
    exit 1
  fi
  cp -p "${BUNDLER_SRC}" "${INPUTS_DIR}/bundler/bundle_file_demo.mjs"

  # 4. Generate deterministic MANIFEST.sha256 over all mirrored inputs
  (
    cd "${INPUTS_DIR}"
    find runtime v6_proofs bundler -type f ! -name 'MANIFEST.sha256' | LC_ALL=C sort | xargs sha256sum
  ) > "${INPUTS_DIR}/MANIFEST.sha256"

  echo "SYNCED: $(wc -l < "${INPUTS_DIR}/MANIFEST.sha256") files into ${INPUTS_DIR}"
}

check_inputs() {
  if [[ ! -f "${INPUTS_DIR}/MANIFEST.sha256" ]]; then
    echo "FAIL: missing ${INPUTS_DIR}/MANIFEST.sha256" >&2
    exit 1
  fi
  (
    cd "${INPUTS_DIR}"
    sha256sum -c --quiet MANIFEST.sha256
  )
  # When live repo exists, verify byte-for-byte parity with live libs/jenevelle/
  if [[ -f "${REPO_ROOT}/libs/jenevelle/runtime/index.mjs" ]]; then
    local f rel live
    while read -r expected rel; do
      case "$rel" in
        runtime/*)
          live="${REPO_ROOT}/libs/jenevelle/${rel}"
          ;;
        v6_proofs/moon.mod)
          continue
          ;;
        v6_proofs/*)
          live="${REPO_ROOT}/libs/jenevelle/${rel}"
          ;;
        bundler/bundle_file_demo.mjs)
          live="${BUNDLER_SRC}"
          ;;
        *)
          continue
          ;;
      esac
      if [[ ! -f "$live" ]]; then
        echo "FAIL: live file missing for mirrored input ${rel}: ${live}" >&2
        exit 1
      fi
      actual="$(sha256sum "$live" | awk '{print $1}')"
      if [[ "$actual" != "$expected" ]]; then
        echo "FAIL: drift detected between live ${live} (${actual}) and snapshot ${rel} (${expected})" >&2
        exit 1
      fi
    done < "${INPUTS_DIR}/MANIFEST.sha256"
  fi
  echo "MANIFEST_OK: $(wc -l < "${INPUTS_DIR}/MANIFEST.sha256") files verified"
}

case "${MODE}" in
  sync) sync_inputs ;;
  --check|check) check_inputs ;;
  *)
    echo "Usage: $0 [sync|--check]" >&2
    exit 64
    ;;
esac
