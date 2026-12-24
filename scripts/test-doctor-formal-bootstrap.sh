#!/usr/bin/env bash
# Regression suite for the doctor's formal-tier checks and the spec-build bootstrap receipt
# (council fixes F1 and F8, 2026-12-10). Zero Python; runs against stub lake/lean/quint/z3/cvc5
# in a throwaway fixture, so it never builds spec/ and needs no network.
#
# Usage: scripts/test-doctor-formal-bootstrap.sh
#   DOCTOR_SRC / SELUNE_SRC override the scripts under test (used to record the
#   before-fix result of each case).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DOCTOR_SRC="${DOCTOR_SRC:-$REPO_ROOT/scripts/doctor.sh}"
SELUNE_SRC="${SELUNE_SRC:-$REPO_ROOT/bin/selune}"
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not found" >&2; exit 0; }

T="$(mktemp -d "${TMPDIR:-/tmp}/selune-doctor-formal.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT

FIX="$T/repo"
mkdir -p "$FIX/scripts" "$FIX/bin" "$FIX/spec" "$T/home" "$T/xdg"
# Exercise the bootstrap sequence offline, including the two pre-build steps.
mkdir -p "$FIX/spec/patches"
printf '#!/bin/sh\n[ "$1" = spec ]\n' >"$FIX/scripts/fetch-lean-deps.sh"
printf '#!/bin/sh\ntest -f lean-toolchain\n' >"$FIX/spec/patches/apply-quint-lean-lean436.sh"
chmod +x "$FIX/scripts/fetch-lean-deps.sh" "$FIX/spec/patches/apply-quint-lean-lean436.sh"
cp "$DOCTOR_SRC" "$FIX/scripts/doctor.sh"
cp "$SELUNE_SRC" "$FIX/bin/selune"
chmod +x "$FIX/scripts/doctor.sh" "$FIX/bin/selune"
cp "$REPO_ROOT/toolchain.lock" "$FIX/toolchain.lock"
mkdir -p "$FIX/bindings/wasm-signer" "$FIX/libs/toolchain" "$FIX/.github/workflows"
[ -f "$REPO_ROOT/bindings/wasm-signer/chromium-runtime-lock.json" ] && cp "$REPO_ROOT/bindings/wasm-signer/chromium-runtime-lock.json" "$FIX/bindings/wasm-signer/chromium-runtime-lock.json"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
cat >"$FIX/.github/workflows/ci.yml" <<'WFEOF'
jobs:
  build:
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
      - uses: actions/cache@v4
      - uses: actions/upload-artifact@v4
      - uses: actions/upload-pages-artifact@v3
      - uses: actions/configure-pages@v5
      - uses: actions/deploy-pages@v4
WFEOF
printf 'leanprover/lean4:v4.36.0\n' >"$FIX/spec/lean-toolchain"
printf '{"version": "1.1.0", "packages": []}\n' >"$FIX/spec/lake-manifest.json"
printf 'name = "fixture-spec"\n' >"$FIX/spec/lakefile.toml"

mk_stub() { # dir name body
  mkdir -p "$T/stub/$1"
  printf '#!/usr/bin/env bash\n%s\n' "$3" >"$T/stub/$1/$2"
  chmod +x "$T/stub/$1/$2"
}
mk_stub gitold git 'echo "git version 2.47.3"'
mk_stub z3ok z3 'echo "Z3 version 5.5.0 - 64 bit"'
mk_stub z3old z3 'echo "Z3 version 5.2.0 - 64 bit"'
mk_stub cvc5ok cvc5 'echo "This is cvc5 version 1.5.0 [git 282d5e0]"'
mk_stub quint quint 'case "$1" in --version) echo 0.35.0 ;; veil) echo "ready $HOME/fake-veil-ws" ;; *) exit 1 ;; esac'
mk_stub cbmcok cbmc 'echo "6.11.0 (cbmc-6.11.0)"'
mk_stub bitwuzlaok bitwuzla 'echo "0.11.1"'
mk_stub clangok clang 'echo "clang version 23.1.3"'
# lean: like elan, the version depends on whether the cwd carries a lean-toolchain file.
mk_stub lean lean 'if [ "${1:-}" = "--version" ]; then
  if [ -n "${STUB_LEAN_GARBAGE:-}" ]; then echo "lean: toolchain not installed"; exit 0; fi
  if [ -f lean-toolchain ]; then v="${STUB_SPEC_LEAN:-4.36.0}"; else v="${STUB_PATH_LEAN:-4.36.0}"; fi
  echo "Lean (version $v, x86_64-unknown-linux-gnu, commit deadbeef, Release)"; exit 0
fi
if [ -n "${STUB_VEIL_FAIL:-}" ]; then echo "error: unknown module prefix Veil" >&2; exit 1; fi
echo SELUNE_VEIL_IMPORT_OK'
mk_stub lake lake 'echo "lake $*" >>"$STUB_LAKE_LOG"
case "$1" in
  build)
    [ -f .lake/selune-formal-bootstrap.json ] && echo "receipt-present-during-build" >>"$STUB_LAKE_LOG"
    [ -n "${STUB_BUILD_FAIL:-}" ] && exit 1
    mkdir -p .lake
    if [ "${*: -1}" = "Veil" ]; then
      mkdir -p .lake/packages/veil/.lake/build/lib/lean
      echo olean >.lake/packages/veil/.lake/build/lib/lean/Veil.olean
      [ -n "${STUB_LOCK_LAKE:-}" ] && chmod a-w .lake
      [ -n "${STUB_VEIL_SORRY:-}" ] && printf "warning: declaration uses \\047sorry\\047\\n"
    fi
    [ -n "${STUB_SORRY:-}" ] && printf "warning: declaration uses \\047sorry\\047\\n"
    echo "Build completed successfully (1 jobs)."; exit 0 ;;
  env) shift; exec "$@" ;;
esac
exit 1'
cp "$T/stub/lean/lean" "$T/stub/lake/lean"

export HOME="$T/home"
export STUB_LAKE_LOG="$T/lake.log"
BASE_PATH="/usr/bin:/bin"
FAILS=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then
    echo "PASS $1"
  else
    echo "FAIL $1: expected '$2', got '$3'"
    FAILS=$((FAILS + 1))
  fi
}
doctor_json() { # PATH-dirs... -- args
  local p="$BASE_PATH" d
  while [ "$1" != "--" ]; do p="$T/stub/$1:$p"; shift; done
  shift
  PATH="$p" XDG_RUNTIME_DIR="$T/xdg" bash "$FIX/scripts/doctor.sh" --json "$@" || true
}
doctor_rc() { # stub-dirs... -- args ; prints rc
  local p="$BASE_PATH" d
  while [ "$1" != "--" ]; do p="$T/stub/$1:$p"; shift; done
  shift
  PATH="$p" XDG_RUNTIME_DIR="$T/xdg" bash "$FIX/scripts/doctor.sh" --json "$@" >/dev/null 2>&1
  echo $?
}
st() { jq -r --arg n "$2" '[.tiers.tier2.checks[] | select(.name == $n) | .status][0] // "absent"' <<<"$1"; }
GOOD=(z3ok cvc5ok quint lean cbmcok bitwuzlaok)
TC_SHA="$(sha256sum "$FIX/spec/lean-toolchain" | awk '{print $1}')"
MF_SHA="$(sha256sum "$FIX/spec/lake-manifest.json" | awk '{print $1}')"
OLEAN="$FIX/spec/.lake/packages/veil/.lake/build/lib/lean/Veil.olean"
write_receipt() { # lean veil manifest_sha [toolchain_sha]
  mkdir -p "$(dirname "$OLEAN")"
  echo olean >"$OLEAN"
  cat >"$FIX/spec/.lake/selune-formal-bootstrap.json" <<EOF
{
  "schema": "selune-formal-bootstrap/1",
  "lean_version": "$1",
  "lean_toolchain_sha256": "${4:-$TC_SHA}",
  "lake_manifest_sha256": "$3",
  "veil_import": "$2",
  "built_at_utc": "2026-12-10T00:00:00Z"
}
EOF
}

# F1a: quint veil status alone is not enough; spec/.lake and a matching receipt are.
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing without spec/.lake" missing "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed "$MF_SHA"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil ok with matching receipt" ok "$(st "$J" quint-veil)"
write_receipt 4.36.0 failed "$MF_SHA"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when receipt veil_import=failed" missing "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed 0000
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when lake-manifest changed" missing "$(st "$J" quint-veil)"
write_receipt 4.34.0 passed "$MF_SHA"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when receipt Lean differs" missing "$(st "$J" quint-veil)"
# Finding 11: one JSON object, real digests, the Veil artifact still present.
write_receipt 4.36.0 passed "$MF_SHA"
printf '{"veil_import":"failed"}\n' >>"$FIX/spec/.lake/selune-formal-bootstrap.json"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when receipt is two JSON objects" missing "$(st "$J" quint-veil)"
mv "$FIX/spec/lean-toolchain" "$T/lean-toolchain.bak"
write_receipt 4.36.0 passed "$MF_SHA" missing
J="$(STUB_SPEC_LEAN=4.36.0 doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when toolchain digests are both 'missing'" missing "$(st "$J" quint-veil)"
mv "$T/lean-toolchain.bak" "$FIX/spec/lean-toolchain"
write_receipt 4.36.0 passed "$MF_SHA"
rm -f "$OLEAN"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when Veil artifact is gone" missing "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed "$MF_SHA"
sed -i 's#selune-formal-bootstrap/1#selune-formal-bootstrap/2#; s#"veil_import"#"veil_olean": ".lake/packages/veil/.lake/build/lib/lean/Veil.olean", "veil_olean_sha256": "'"$(printf '0%.0s' $(seq 64))"'", "veil_import"#' "$FIX/spec/.lake/selune-formal-bootstrap.json"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when /2 artifact digest differs" missing "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed "$MF_SHA"

# Round 2 finding 11: the artifact must be exactly the smoke's Veil.olean inside spec/.lake.
as_v2() { # rel_path sha
  sed -i 's#selune-formal-bootstrap/1#selune-formal-bootstrap/2#; s#"veil_import"#"veil_olean": "'"$1"'", "veil_olean_sha256": "'"$2"'", "veil_import"#' "$FIX/spec/.lake/selune-formal-bootstrap.json"
}
write_receipt 4.36.0 passed "$MF_SHA"
as_v2 ".lake/packages/veil/.lake/build/lib/lean/Veil.olean" "$(sha256sum "$OLEAN" | awk '{print $1}')"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil ok with a /2 receipt naming the real artifact" ok "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed "$MF_SHA"
as_v2 "lake-manifest.json" "$MF_SHA"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when veil_olean names another file" missing "$(st "$J" quint-veil)"
write_receipt 4.36.0 passed "$MF_SHA"
mkdir -p "$T/outside/lib/lean"; echo olean >"$T/outside/lib/lean/Veil.olean"
rm -rf "$FIX/spec/.lake/packages/veil/.lake/build"
ln -s "$T/outside" "$FIX/spec/.lake/packages/veil/.lake/build"
as_v2 ".lake/packages/veil/.lake/build/lib/lean/Veil.olean" "$(sha256sum "$T/outside/lib/lean/Veil.olean" | awk '{print $1}')"
J="$(doctor_json "${GOOD[@]}" --)"
check "quint-veil missing when the artifact resolves outside spec/.lake" missing "$(st "$J" quint-veil)"
rm -f "$FIX/spec/.lake/packages/veil/.lake/build"
write_receipt 4.36.0 passed "$MF_SHA"

# F1b: an unparsable Lean version is not ok; a PATH Lean off the pin is reported.
J="$(STUB_LEAN_GARBAGE=1 doctor_json "${GOOD[@]}" --)"
check "lean warn on unparsable version" warn "$(st "$J" lean)"
J="$(STUB_LEAN_GARBAGE=1 doctor_json "${GOOD[@]}" -- --strict-tier 2)"
check "lean fail on unparsable version under --strict-tier 2" fail "$(st "$J" lean)"
J="$(STUB_PATH_LEAN=4.35.0 doctor_json "${GOOD[@]}" --)"
check "lean ok when spec/ resolves the pin" ok "$(st "$J" lean)"
check "lean-on-path warn when PATH Lean differs from pin" warn "$(st "$J" lean-on-path)"

# F1d: solver pins as moon prove enforces them.
J="$(doctor_json z3old cvc5ok quint lean --)"
check "smt-solvers warn when z3 differs from pin" warn "$(st "$J" smt-solvers)"
J="$(doctor_json cvc5ok quint lean --)"
check "smt-solvers warn when pinned z3 missing (cvc5 present)" warn "$(st "$J" smt-solvers)"
J="$(doctor_json "${GOOD[@]}" --)"
check "smt-solvers ok when pins match" ok "$(st "$J" smt-solvers)"

# R1: lock arch, coverage, and pinned-binary checks.
st1r() { jq -r --arg n "$2" '[.tiers.tier1.checks[] | select(.name == $n) | .status][0] // "absent"' <<<"$1"; }
J="$(doctor_json "${GOOD[@]}" --)"
check "lock-arch ok on listed host arch" ok "$(st1r "$J" lock-arch)"
check "lock-coverage ok when every gate tool is locked" ok "$(st "$J" lock-coverage)"
cp "$FIX/toolchain.lock" "$T/lock.bak"
sed -i '/^chromium_version/d' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "lock-coverage fail when a gate tool lacks a lock entry" fail "$(st "$J" lock-coverage)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
sed -i 's#arches = .*#arches = ["linux-aarch64"]#' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "lock-arch fail when host arch is not listed" fail "$(st1r "$J" lock-arch)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "cbmc stub is warn on sha mismatch in fixture" warn "$(st "$J" cbmc)"
check "bitwuzla stub is warn on sha mismatch in fixture" warn "$(st "$J" bitwuzla)"
check "z3 stub is warn on sha mismatch in fixture" warn "$(st "$J" z3)"
check "cvc5 stub is warn on sha mismatch in fixture" warn "$(st "$J" cvc5)"
check "chromium warn on unmeasured x86_64 sha in fixture" warn "$(st "$J" chromium)"
check "ci-actions warn on tag-only workflow refs in fixture" warn "$(st "$J" ci-actions)"
check "toolchain-digest ok against real fixture lock bytes" ok "$(st "$J" toolchain-digest)"
sed -i 's#^chromium_version = .*#chromium_version = "0.0.0"#' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "chromium fail when lock version drifts from runtime lock" fail "$(st "$J" chromium)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
sed -i '/^actions_cache/d' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions fail when one action pin is removed" fail "$(st "$J" ci-actions)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
sed -i 's#^actions_checkout = .*#actions_checkout = "not-a-sha"#' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions fail when one action pin is not a commit sha" fail "$(st "$J" ci-actions)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
# NAMED FIX R1-01 (Round 2): exact per-action SHA comparison for full refs.
cp "$FIX/.github/workflows/ci.yml" "$T/ci.yml.bak"
lock_sha_of() { awk -v k="$1" '$0 ~ "^"k" =" {gsub(/"/,"",$3); print $3}' "$FIX/toolchain.lock"; }
write_full_workflow() { # $1 = checkout ref override or "" for lock value
  local co="${1:-$(lock_sha_of actions_checkout)}"
  cat >"$FIX/.github/workflows/ci.yml" <<WFEOF
jobs:
  build:
    steps:
      - uses: actions/checkout@$co
      - uses: actions/setup-node@$(lock_sha_of actions_setup_node)
      - uses: actions/cache@$(lock_sha_of actions_cache)
      - uses: actions/upload-artifact@$(lock_sha_of actions_upload_artifact)
      - uses: actions/upload-pages-artifact@$(lock_sha_of actions_upload_pages_artifact)
      - uses: actions/configure-pages@$(lock_sha_of actions_configure_pages)
      - uses: actions/deploy-pages@$(lock_sha_of actions_deploy_pages)
WFEOF
}
write_full_workflow ""
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions ok when workflow full SHAs match lock exactly" ok "$(st "$J" ci-actions)"
write_full_workflow "1111111111111111111111111111111111111111"
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions fail when workflow checkout is all-ones SHA differing from lock" fail "$(st "$J" ci-actions)"
check "doctor exits nonzero on all-ones workflow checkout" 1 "$([ "$(doctor_rc "${GOOD[@]}" --)" != "0" ] && echo 1 || echo 0)"
write_full_workflow ""
sed -i 's#^actions_checkout = .*#actions_checkout = "1111111111111111111111111111111111111111"#' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions fail when lock checkout is all-ones differing from workflow SHA" fail "$(st "$J" ci-actions)"
check "doctor exits nonzero on all-ones lock checkout" 1 "$([ "$(doctor_rc "${GOOD[@]}" --)" != "0" ] && echo 1 || echo 0)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
cp "$T/ci.yml.bak" "$FIX/.github/workflows/ci.yml"
# Auditor control (R1-01, 17:27): shipped workflows unchanged, lock-only all-ones checkout must fail nonzero.
cp "$REPO_ROOT/.github/workflows/"*.yml "$FIX/.github/workflows/"
sed -i 's#^actions_checkout = .*#actions_checkout = "1111111111111111111111111111111111111111"#' "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "ci-actions fail when shipped workflows unchanged and lock checkout is all-ones" fail "$(st "$J" ci-actions)"
check "doctor exits nonzero on shipped-workflow all-ones lock checkout" 1 "$([ "$(doctor_rc "${GOOD[@]}" --)" != "0" ] && echo 1 || echo 0)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
rm -f "${FIX:?}/.github/workflows/mutation-campaign.yml" "${FIX:?}/.github/workflows/pages.yml"
cp "$T/ci.yml.bak" "$FIX/.github/workflows/ci.yml"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
# Clang (R10 [clang] entry): version/sha checked, drift fails nonzero.
CLANG_STUB_SHA="$(sha256sum "$T/stub/clangok/clang" | awk '{print $1}')"
awk -v sha="$CLANG_STUB_SHA" 'BEGIN{in_clang=0} /^\[clang\]/{in_clang=1} /^\[/{if($0!="[clang]") in_clang=0} in_clang && /^binary_sha256_linux_x86_64 =/{sub(/"[^"]*"/, "\"" sha "\"")} {print}' "$FIX/toolchain.lock" >"$T/lock.clangok" && mv "$T/lock.clangok" "$FIX/toolchain.lock"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
J="$(doctor_json clangok "${GOOD[@]}" --)"
check "clang ok when stub version and sha match lock" ok "$(st "$J" clang)"
check "a version-only compiler cannot satisfy the libc link probe" missing "$(jq -r '.tiers.tier1.checks[] | select(.name=="c-compiler") | .status' <<<"$J")"
# F1c: use the same matching Clang and lock for the JSON and text views.
# Tier 2 checks pass, but Tier 0 has no MoonBit in this fixture.
check "tier2 own checks pass" 0 "$(jq -r '.tiers.tier2.missing_required' <<<"$J")"
check "tier2 state BLOCKED (Tier 1)" "BLOCKED (Tier 1)" "$(jq -r '.tiers.tier2.state // "absent"' <<<"$J")"
check "tier2 ready stays cumulative" false "$(jq -r '.tiers.tier2.ready' <<<"$J")"
H="$(PATH="$T/stub/clangok:$T/stub/z3ok:$T/stub/cvc5ok:$T/stub/quint:$T/stub/lean:$T/stub/cbmcok:$T/stub/bitwuzlaok:$BASE_PATH" XDG_RUNTIME_DIR="$T/xdg" bash "$FIX/scripts/doctor.sh" || true)"
check "summary uses header words" 1 "$(grep -c 'Tier 2=BLOCKED (Tier 1)' <<<"$H" || true)"
check "header shows BLOCKED (Tier 1)" 1 "$(grep -c 'DrWatt) — BLOCKED (Tier 1)' <<<"$H" || true)"
awk 'BEGIN{in_clang=0} /^\[clang\]/{in_clang=1} /^\[/{if($0!="[clang]") in_clang=0} in_clang && /^binary_sha256_linux_x86_64 =/{sub(/"[^"]*"/, "\"0000000000000000000000000000000000000000000000000000000000000000\"")} {print}' "$FIX/toolchain.lock" >"$T/lock.clangsha" && mv "$T/lock.clangsha" "$FIX/toolchain.lock"
J="$(doctor_json clangok "${GOOD[@]}" --)"
check "clang fail when lock binary sha differs from binary" fail "$(st "$J" clang)"
check "doctor exits nonzero on clang binary sha drift" 1 "$([ "$(doctor_rc clangok "${GOOD[@]}" --)" != "0" ] && echo 1 || echo 0)"
awk -v sha="$CLANG_STUB_SHA" 'BEGIN{in_clang=0} /^\[clang\]/{in_clang=1} /^\[/{if($0!="[clang]") in_clang=0} in_clang && /^binary_sha256_linux_x86_64 =/{sub(/"[^"]*"/, "\"" sha "\"")} {print}' "$FIX/toolchain.lock" >"$T/lock.clangok2" && mv "$T/lock.clangok2" "$FIX/toolchain.lock"
awk 'BEGIN{in_clang=0} /^\[clang\]/{in_clang=1} /^\[/{if($0!="[clang]") in_clang=0} in_clang && /^version =/{sub(/"[^"]*"/, "\"99.0.0\"")} {print}' "$FIX/toolchain.lock" >"$T/lock.clangbad" && mv "$T/lock.clangbad" "$FIX/toolchain.lock"
J="$(doctor_json clangok "${GOOD[@]}" --)"
check "clang fail when lock version drifts from platform/binary" fail "$(st "$J" clang)"
check "doctor exits nonzero on clang lock drift" 1 "$([ "$(doctor_rc clangok "${GOOD[@]}" --)" != "0" ] && echo 1 || echo 0)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
sed -i '/^binary_sha256_linux_x86_64 = "913453af/d' "$FIX/toolchain.lock"
J="$(doctor_json clangok "${GOOD[@]}" --)"
check "lock-coverage fail when clang binary sha entry removed" fail "$(st "$J" lock-coverage)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:0000000000000000000000000000000000000000000000000000000000000000"\n' >"$FIX/libs/toolchain/types.mbt"
J="$(doctor_json "${GOOD[@]}" --)"
check "toolchain-digest fail when pinned digest drifts" fail "$(st "$J" toolchain-digest)"
printf 'pub let pinned_toolchain_digest : String = "tc:sha256:%s"\n' "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')" >"$FIX/libs/toolchain/types.mbt"
printf '# drift\n' >>"$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "toolchain-digest fail when real lock bytes drift" fail "$(st "$J" toolchain-digest)"
cp "$T/lock.bak" "$FIX/toolchain.lock"
J="$(doctor_json "${GOOD[@]}" --)"
check "toolchain-digest ok after lock restore" ok "$(st "$J" toolchain-digest)"

rm -rf "${FIX:?}/spec/.lake"
J="$(doctor_json "${GOOD[@]}" --)"
check "tier2 state NEEDS SETUP when its own check fails" "NEEDS SETUP" "$(jq -r '.tiers.tier2.state // "absent"' <<<"$J")"

# PR #19: Git 2.38-2.50 breaks cells gc (prune_now); a warning by default, a failure when strict.
st1() { jq -r --arg n "$2" '[.tiers.tier1.checks[] | select(.name == $n) | .status][0] // "absent"' <<<"$1"; }
J="$(doctor_json gitold "${GOOD[@]}" --)"
check "git warn when older than 2.51" warn "$(st1 "$J" git)"
J="$(doctor_json gitold "${GOOD[@]}" -- --strict-tier 1)"
check "git fail when older than 2.51 under --strict-tier 1" fail "$(st1 "$J" git)"
J="$(doctor_json gitold "${GOOD[@]}" -- --strict-tier 2)"
check "git fail when older than 2.51 under --strict-tier 2" fail "$(st1 "$J" git)"

# F8: spec-build refuses under STOP, writes the bootstrap receipt, fails closed.
sb() { PATH="$T/stub/lake:$BASE_PATH" SELUNE_NO_SCOPE=1 XDG_RUNTIME_DIR="$T/xdg" TMPDIR="$T" \
  "$FIX/bin/selune" spec-build --receipt "$T/spec-receipt.json" >"$T/sb.out" 2>&1; }
mkdir -p "$T/xdg/disk-governor"; : >"$T/xdg/disk-governor/STOP"; : >"$STUB_LAKE_LOG"
rc=0; sb || rc=$?
check "spec-build refuses under STOP" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "spec-build never ran lake under STOP" 0 "$(wc -l <"$STUB_LAKE_LOG" | tr -d ' ')"
rm -f "$T/xdg/disk-governor/STOP"
BR="$FIX/spec/.lake/selune-formal-bootstrap.json"
rc=0; sb || rc=$?
check "spec-build passes with Veil import" 0 "$rc"
check "bootstrap receipt veil_import=passed" passed "$(jq -r '.veil_import // "absent"' "$BR" 2>/dev/null || echo absent)"
check "bootstrap receipt lean_version from spec/" 4.36.0 "$(jq -r '.lean_version // "absent"' "$BR" 2>/dev/null || echo absent)"
check "bootstrap receipt manifest sha" "$MF_SHA" "$(jq -r '.lake_manifest_sha256 // "absent"' "$BR" 2>/dev/null || echo absent)"
check "spec receipt memory_max default 12G" 12G "$(jq -r '.memory_max' "$T/spec-receipt.json" 2>/dev/null || echo absent)"
J="$(doctor_json "${GOOD[@]}" --)"
check "doctor accepts receipt written by spec-build" ok "$(st "$J" quint-veil)"
rc=0; STUB_VEIL_FAIL=1 sb || rc=$?
check "spec-build fails when Veil import fails" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "bootstrap receipt veil_import=failed" failed "$(jq -r '.veil_import // "absent"' "$BR" 2>/dev/null || echo absent)"
write_receipt 4.36.0 passed "$MF_SHA"
rc=0; STUB_BUILD_FAIL=1 sb || rc=$?
check "failed build removes stale bootstrap receipt" absent "$([ -f "$BR" ] && echo present || echo absent)"

# Finding 7: prior receipt invalidated before the build, sorry and write failures fail.
write_receipt 4.36.0 passed "$MF_SHA"; : >"$STUB_LAKE_LOG"
rc=0; sb || rc=$?
check "prior bootstrap receipt removed before lake build" 0 "$(grep -c receipt-present-during-build "$STUB_LAKE_LOG" || true)"
check "bootstrap receipt records the Veil artifact digest" "$(sha256sum "$OLEAN" | awk '{print $1}')" "$(jq -r '.veil_olean_sha256 // "absent"' "$BR" 2>/dev/null || echo absent)"
rc=0; STUB_SORRY=1 sb || rc=$?
check "spec-build fails on sorry warnings" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "no bootstrap receipt after sorry warnings" absent "$([ -f "$BR" ] && echo present || echo absent)"
rc=0; STUB_LOCK_LAKE=1 sb || rc=$?
chmod u+w "$FIX/spec/.lake"
check "spec-build fails when the receipt cannot be written" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "no bootstrap receipt after a write failure" absent "$([ -f "$BR" ] && echo present || echo absent)"

# Round 2 finding 7: a sorry in the Veil build/smoke fails; overlapping runs are refused.
rc=0; STUB_VEIL_SORRY=1 sb || rc=$?
check "spec-build fails on a sorry in the Veil build" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "no passing receipt after a Veil sorry" failed "$(jq -r '.veil_import // "absent"' "$BR" 2>/dev/null || echo absent)"
mkdir -p "$FIX/spec/.lake"
flock "$FIX/spec/.lake/selune-spec-build.lock" sleep 4 &
LOCK_PID=$!
sleep 1
: >"$STUB_LAKE_LOG"
rc=0; sb || rc=$?
check "spec-build refuses while another run holds the lock" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "locked-out spec-build never ran lake" 0 "$(grep -c '^lake' "$STUB_LAKE_LOG" || true)"
wait "$LOCK_PID" || true
rc=0; sb || rc=$?
check "spec-build runs once the lock is free" 0 "$rc"

# Finding 10: lean-on-path through ./bin/selune doctor sees the caller's PATH, not the wrapper's.
mkdir -p "$HOME/.elan/bin"
cp "$T/stub/lean/lean" "$HOME/.elan/bin/lean"
mk_stub lean435 lean 'echo "Lean (version 4.35.0, x86_64-unknown-linux-gnu, commit deadbeef, Release)"'
J="$(PATH="$T/stub/z3ok:$T/stub/cvc5ok:$T/stub/quint:$T/stub/lean435:$BASE_PATH" XDG_RUNTIME_DIR="$T/xdg" "$FIX/bin/selune" doctor --json || true)"
check "lean-on-path via ./bin/selune doctor reports the caller's Lean" warn "$(st "$J" lean-on-path)"
rm -rf "${HOME:?}/.elan"

echo "doctor/spec-build formal suite: $FAILS failure(s)"
[ "$FAILS" -eq 0 ]
