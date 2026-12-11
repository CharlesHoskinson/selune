#!/usr/bin/env bash
set -uo pipefail

# Selûne update scan (read-only): reproduce the toolchain lag table.
# Prints, for each tool: pinned id, installed id, upstream latest with its
# release date, where the pin is enforced, and one state word
# (current, behind, unpinned, unknown). Upstream values come only from live
# queries (gh api, the npm registry, the PyPI JSON API, the MoonBit version
# feed); a failed query yields "unknown", never a guess. The npm registry is
# queried with curl, not the npm CLI, because `npm view` writes cache, log
# and notifier state to disk; this scan writes nothing. A GitHub
# authentication failure (HTTP 401, bad credentials, not logged in) is
# fatal even when another public query succeeds. If every upstream query
# fails (offline or unauthenticated), it also exits non-zero.
# Ordering: equal versions are current, a pinned version older than
# upstream is behind, and a pinned version newer than upstream or not
# orderable against it (for example a commit rev against a version tag)
# is unknown, never behind. A stable version orders after its own
# prereleases; versions that differ only in a build identifier are
# unknown, never current. Dates are taken only from the field that
# dates that exact version; an undated version prints "-".
#
# Usage:
#   scripts/selune-update.sh scan [--json] [--lock <path>]

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK_FILE="$ROOT/toolchain.lock"
JSON_MODE=0

usage() {
  cat <<'EOF'
Usage: scripts/selune-update.sh scan [--json] [--lock <path>]

Subcommands:
  scan [--json] [--lock <path>]  Read-only lag table: pinned vs installed vs
                                 upstream latest, one state word per tool.

Options:
  --json          Emit machine-readable JSON report to stdout.
  --lock <path>   Path to toolchain.lock (default: <repo>/toolchain.lock).
  -h, --help      Show this help message.
EOF
}

if [ $# -lt 1 ]; then
  echo "[selune-update] ERROR: expected subcommand 'scan'" >&2
  usage >&2
  exit 2
fi
case "$1" in
  scan) shift ;;
  -h|--help) usage; exit 0 ;;
  *)
    echo "[selune-update] ERROR: unknown subcommand: $1 (only 'scan' is supported)" >&2
    usage >&2
    exit 2
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON_MODE=1; shift ;;
    --lock)
      if [ $# -lt 2 ]; then
        echo "[selune-update] ERROR: --lock requires a path argument" >&2
        exit 2
      fi
      LOCK_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "[selune-update] ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2 ;;
  esac
done

if ! command -v jq >/dev/null 2>&1; then
  echo "[selune-update] ERROR: jq not found on PATH; cannot parse upstream responses (offline or unauthenticated queries cannot be distinguished). Install jq and retry." >&2
  exit 1
fi

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

read_lock_val() {
  local section="$1" key="$2"
  [ -f "$LOCK_FILE" ] || return 0
  awk -v sec="[$section]" -v target="$key" '
    /^\[/ { in_sec = ($0 == sec); next }
    in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
      sub(/^[^=]*=[[:space:]]*/, "", $0)
      gsub(/^"|"[[:space:]]*$/, "", $0)
      print $0
      exit
    }
  ' "$LOCK_FILE"
}

read_solver_pin() {
  local solver_name="$1"
  [ -f "$LOCK_FILE" ] || return 0
  awk -v s="$solver_name" '
    /^[[:space:]]*solvers[[:space:]]*=/ {
      line = $0
      while (match(line, /"[a-zA-Z0-9_-]+[[:space:]]+[0-9]+\.[0-9]+\.[0-9]+"/)) {
        tok = substr(line, RSTART + 1, RLENGTH - 2)
        split(tok, parts, /[[:space:]]+/)
        if (tolower(parts[1]) == tolower(s)) { print parts[2]; exit }
        line = substr(line, RSTART + RLENGTH)
      }
    }
  ' "$LOCK_FILE"
}

read_manifest_rev() {
  local pkg_name="$1" manifest="$ROOT/spec/lake-manifest.json" rev=""
  [ -f "$manifest" ] || { printf ''; return 0; }
  rev="$(jq -r --arg n "$pkg_name" '[.packages[] | select(.name == $n or .name == ("«" + $n + "»")) | .rev][0] // empty' "$manifest" 2>/dev/null || true)"
  printf '%s' "$rev"
}

# --- installed probes (missing tool -> "-") ---------------------------------
installed_moon() {
  command -v moon >/dev/null 2>&1 || { printf '-'; return 0; }
  local v; v="$(moon version 2>/dev/null | head -n 1 || true)"
  v="${v#moon }"; printf '%s' "${v:--}"
}
installed_moonc() {
  command -v moonc >/dev/null 2>&1 || { printf '-'; return 0; }
  local v; v="$(moonc -v 2>/dev/null | head -n 1 || true)"; printf '%s' "${v:--}"
}
installed_semver() { # binary, args..., version is first x.y.z in output
  local bin="$1"; shift
  command -v "$bin" >/dev/null 2>&1 || { printf '-'; return 0; }
  local out v
  out="$("$bin" "$@" 2>/dev/null | head -n 2 || true)"
  v="$(printf '%s' "$out" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+[^[:space:],]*' | head -n 1 || true)"
  printf '%s' "${v:--}"
}
installed_raw() { # binary, args... -> first line, trimmed
  local bin="$1"; shift
  command -v "$bin" >/dev/null 2>&1 || { printf '-'; return 0; }
  local v; v="$("$bin" "$@" 2>/dev/null | head -n 1 || true)"
  v="$(printf '%s' "$v" | sed -E 's/^[[:space:]]*//; s/[[:space:]]*$//; s/^v([0-9])/\1/')"
  printf '%s' "${v:--}"
}

# --- upstream queries --------------------------------------------------------
# Each sets UP_VER / UP_DATE / UP_DATE_SOURCE and returns 0, or returns 1 on
# any failure. UP_DATE_SOURCE names the exact field that dates UP_VER.
QUERIES=0
FAILURES=0
AUTH_FAILED=0
GH_AUTH_PROBED=0
UP_VER="-"
UP_DATE="-"
UP_DATE_SOURCE="-"
GH_OUT=""

mark_auth() { # text: flag AUTH_FAILED on an authentication-specific signal
  case "$1" in
    *"Bad credentials"*|*"HTTP 401"*|*" 401 "*|*"Requires authentication"*|*Unauthorized*|*"not logged in"*|*"gh auth login"*|*"authentication failed"*|*"Authentication failed"*)
      AUTH_FAILED=1 ;;
  esac
}

probe_gh_auth() { # run at most once after a gh failure
  [ "$GH_AUTH_PROBED" -eq 0 ] || return 0
  GH_AUTH_PROBED=1
  command -v gh >/dev/null 2>&1 || { AUTH_FAILED=1; return 0; }
  local out
  out="$(gh auth status 2>&1)" && return 0
  mark_auth "$out"
  case "$out" in *"not logged in"*|*"no hosts"*|*401*|*"Bad credentials"*) AUTH_FAILED=1 ;; esac
}

gh_api() { # path -> GH_OUT, returns gh exit status; auth failures are fatal later
  GH_OUT=""
  if ! command -v gh >/dev/null 2>&1; then
    AUTH_FAILED=1
    return 1
  fi
  local out rc=0
  out="$(gh api "$1" 2>&1)" || rc=$?
  if [ "$rc" -ne 0 ]; then
    mark_auth "$out"
    probe_gh_auth
    return 1
  fi
  GH_OUT="$out"
}

set_date() { # date source-when-dated
  if [ -n "$1" ]; then UP_DATE="$1"; UP_DATE_SOURCE="$2"; else UP_DATE="-"; UP_DATE_SOURCE="-"; fi
}

q_gh_release() { # owner/repo
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  gh_api "repos/$1/releases/latest" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$GH_OUT" | jq -r '.tag_name // empty' 2>/dev/null || true)"
  local d; d="$(printf '%s' "$GH_OUT" | jq -r '(.published_at // "")[0:10]' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"; return 1; }
  set_date "$d" "github-release:published_at"
}

q_gh_stable() { # owner/repo: newest non-prerelease, non-draft release
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  gh_api "repos/$1/releases?per_page=30" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$GH_OUT" | jq -r '[.[] | select(.prerelease == false and .draft == false and (.tag_name | test("alpha|beta|-rc|pre"; "i") | not))][0].tag_name // empty' 2>/dev/null || true)"
  local d; d="$(printf '%s' "$GH_OUT" | jq -r '[.[] | select(.prerelease == false and .draft == false and (.tag_name | test("alpha|beta|-rc|pre"; "i") | not))][0].published_at // "" | .[0:10]' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"; return 1; }
  set_date "$d" "github-release:published_at"
}

q_gh_tag() { # owner/repo: newest tag; its date is the tagged commit date
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  gh_api "repos/$1/tags?per_page=1" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$GH_OUT" | jq -r '.[0].name // empty' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; return 1; }
  # The tags API carries no date, so date the tag from its commit. A failed
  # or dateless commit query leaves the version resolved but undated.
  if gh_api "repos/$1/commits/$UP_VER"; then
    local d; d="$(printf '%s' "$GH_OUT" | jq -r '(.commit.committer.date // "")[0:10]' 2>/dev/null || true)"
    set_date "$d" "github-tag-commit:commit.committer.date"
  fi
}

q_gh_main() { # owner/repo: default-branch head commit
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  gh_api "repos/$1/commits/main" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$GH_OUT" | jq -r '(.sha // "")[0:8]' 2>/dev/null || true)"
  local d; d="$(printf '%s' "$GH_OUT" | jq -r '(.commit.committer.date // "")[0:10]' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"; return 1; }
  set_date "$d" "github-main:commit.committer.date"
}

q_npm() { # package: live npm registry via curl (the npm CLI writes to disk)
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  local enc out
  enc="$(printf '%s' "$1" | sed -e 's/@/%40/g' -e 's|/|%2F|g')"
  out="$(curl -fsSL --max-time 30 "https://registry.npmjs.org/$enc" 2>/dev/null)" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$out" | jq -r '.["dist-tags"].latest // empty' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; return 1; }
  # Only time[<this version>] dates this version; time.modified does not.
  local d; d="$(printf '%s' "$out" | jq -r --arg v "$UP_VER" '(.time[$v] // "")[0:10]' 2>/dev/null || true)"
  set_date "$d" "npm-registry:time[version]"
}

q_pypi() { # package
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  local out
  out="$(curl -fsSL --max-time 30 "https://pypi.org/pypi/$1/json" 2>/dev/null)" || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$out" | jq -r '.info.version // empty' 2>/dev/null || true)"
  local d; d="$(printf '%s' "$out" | jq -r '.info.version as $v | ((.releases[$v][0].upload_time // "")[0:10])' 2>/dev/null || true)"
  [ -n "$UP_VER" ] || { FAILURES=$((FAILURES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"; return 1; }
  set_date "$d" "pypi:releases[version].upload_time"
}

q_moonbit() { # item name in the MoonBit version feed: moon | moonc
  QUERIES=$((QUERIES + 1)); UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  local out raw
  out="$(curl -fsSL --max-time 30 "https://cli.moonbitlang.com/version.json" 2>/dev/null)" || { FAILURES=$((FAILURES + 1)); return 1; }
  raw="$(printf '%s' "$out" | jq -r --arg n "$1" '[.items[] | select(.name == $n) | .version][0] // empty' 2>/dev/null || true)"
  [ -n "$raw" ] || { FAILURES=$((FAILURES + 1)); return 1; }
  UP_VER="$(printf '%s' "$raw" | awk '{print $1}')"
  local d; d="$(printf '%s' "$raw" | grep -Eo '[0-9]{4}-[0-9]{2}-[0-9]{2}' | tail -n 1 || true)"
  set_date "$d" "moonbit-feed:version-date"
}

q_none() { # no upstream source among the allowed live queries
  UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  return 1
}

normalize_ver() {
  printf '%s' "$1" | awk '{print $1}' | sed -E 's/^[A-Za-z][A-Za-z0-9]*-//; s/^v//; s/\)$//'
}

VER_CMP=""
VER_BUILD_DIFF=0
compare_versions() { # a b; sets VER_CMP (-1, 0, 1, or empty if incomparable) and VER_BUILD_DIFF
  local a="$1" b="$2"
  VER_CMP=""; VER_BUILD_DIFF=0
  local a_base="$a" b_base="$b" a_build="" b_build="" a_has_build=0 b_has_build=0
  case "$a" in *+*) a_has_build=1; a_base="${a%%+*}"; a_build="${a#*+}" ;; esac
  case "$b" in *+*) b_has_build=1; b_base="${b%%+*}"; b_build="${b#*+}" ;; esac
  if [ "$a_has_build" -ne "$b_has_build" ] || [ "$a_build" != "$b_build" ]; then VER_BUILD_DIFF=1; fi
  if [ "$a_has_build" -eq 1 ] && ! printf '%s' "$a_build" | grep -Eq '^[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*$'; then return 0; fi
  if [ "$b_has_build" -eq 1 ] && ! printf '%s' "$b_build" | grep -Eq '^[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*$'; then return 0; fi
  local a_core="${a_base%%-*}" b_core="${b_base%%-*}"
  local a_pre="" b_pre=""
  case "$a_base" in *-*) a_pre="${a_base#*-}" ;; esac
  case "$b_base" in *-*) b_pre="${b_base#*-}" ;; esac
  printf '%s' "$a_core" | grep -Eq '^[0-9]+(\.[0-9]+)*$' || return 0
  printf '%s' "$b_core" | grep -Eq '^[0-9]+(\.[0-9]+)*$' || return 0
  if [ -n "$a_pre" ] && ! printf '%s' "$a_pre" | grep -Eq '^[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*$'; then return 0; fi
  if [ -n "$b_pre" ] && ! printf '%s' "$b_pre" | grep -Eq '^[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*$'; then return 0; fi
  local -a ac bc
  IFS='.' read -r -a ac <<< "$a_core"
  IFS='.' read -r -a bc <<< "$b_core"
  local i n=${#ac[@]} av bv
  [ "${#bc[@]}" -gt "$n" ] && n=${#bc[@]}
  for ((i = 0; i < n; i++)); do
    av=$((10#${ac[i]:-0})); bv=$((10#${bc[i]:-0}))
    if [ "$av" -lt "$bv" ]; then VER_CMP=-1; return 0; fi
    if [ "$av" -gt "$bv" ]; then VER_CMP=1; return 0; fi
  done
  # A stable version orders after the same version with a prerelease.
  if [ -z "$a_pre" ] && [ -n "$b_pre" ]; then VER_CMP=1; return 0; fi
  if [ -n "$a_pre" ] && [ -z "$b_pre" ]; then VER_CMP=-1; return 0; fi
  if [ -z "$a_pre" ] && [ -z "$b_pre" ]; then VER_CMP=0; return 0; fi
  local -a ap bp
  IFS='.' read -r -a ap <<< "$a_pre"
  IFS='.' read -r -a bp <<< "$b_pre"
  n=${#ap[@]}; [ "${#bp[@]}" -gt "$n" ] && n=${#bp[@]}
  for ((i = 0; i < n; i++)); do
    if [ "$i" -ge "${#ap[@]}" ]; then VER_CMP=-1; return 0; fi
    if [ "$i" -ge "${#bp[@]}" ]; then VER_CMP=1; return 0; fi
    local ai="${ap[i]}" bi="${bp[i]}"
    if [ "$ai" = "$bi" ]; then continue; fi
    local a_num=0 b_num=0
    printf '%s' "$ai" | grep -Eq '^[0-9]+$' && a_num=1
    printf '%s' "$bi" | grep -Eq '^[0-9]+$' && b_num=1
    if [ "$a_num" -eq 1 ] && [ "$b_num" -eq 1 ]; then
      av=$((10#$ai)); bv=$((10#$bi))
      if [ "$av" -lt "$bv" ]; then VER_CMP=-1; return 0; fi
      VER_CMP=1; return 0
    fi
    if [ "$a_num" -eq 1 ]; then VER_CMP=-1; return 0; fi
    if [ "$b_num" -eq 1 ]; then VER_CMP=1; return 0; fi
    if [[ "$ai" < "$bi" ]]; then VER_CMP=-1; return 0; fi
    VER_CMP=1; return 0
  done
  VER_CMP=0
}

STATE="unknown"
ORDER="not-applicable"
compute_state() { # pinned upstream query_ok(0/1) kind; sets STATE and ORDER
  local pinned="$1" up="$2" ok="$3" kind="$4"
  STATE="unknown"; ORDER="not-applicable"
  if [ -z "$pinned" ] || [ "$pinned" = "-" ]; then
    STATE="unpinned"; return 0
  fi
  if [ "$ok" -ne 0 ] || [ "$up" = "-" ]; then
    STATE="unknown"; ORDER="query-failed"; return 0
  fi
  local pn un
  pn="$(normalize_ver "$pinned")"
  un="$(normalize_ver "$up")"
  if [ -n "$pn" ] && [ "$pn" = "$un" ]; then
    STATE="current"; ORDER="equal"; return 0
  fi
  # Commit pins against a branch head: equal only on a prefix match, and
  # any other head value means the pin is not at the upstream head.
  local pl ul
  pl="$(printf '%s' "$pinned" | awk '{print $1}')"
  ul="$(printf '%s' "$up" | awk '{print $1}')"
  if printf '%s' "$pl" | grep -Eq '^[0-9a-f]{7,40}$' && printf '%s' "$ul" | grep -Eq '^[0-9a-f]{7,40}$'; then
    case "$pl" in "$ul"*) STATE="current"; ORDER="equal"; return 0 ;; esac
    case "$ul" in "$pl"*) STATE="current"; ORDER="equal"; return 0 ;; esac
    if [ "$kind" = "gh-main" ]; then
      STATE="behind"; ORDER="pin-not-at-upstream-head"; return 0
    fi
    STATE="unknown"; ORDER="incomparable"; return 0
  fi
  # Dotted numeric versions order by core, then prerelease (a stable
  # version orders after its own prereleases). Anything else (a commit
  # rev against a version tag, a calendar tag against a semver) cannot
  # be ordered from these two strings and is unknown, never behind.
  # Versions that differ only in a build identifier are unknown, never
  # current, because build metadata does not prove the same build.
  compare_versions "$pn" "$un"
  if [ -z "$VER_CMP" ]; then
    STATE="unknown"; ORDER="incomparable"; return 0
  fi
  if [ "$VER_CMP" -eq 0 ]; then
    if [ "$VER_BUILD_DIFF" -eq 1 ]; then
      STATE="unknown"; ORDER="incomparable"
    else
      STATE="current"; ORDER="equal"
    fi
    return 0
  fi
  if [ "$VER_CMP" -lt 0 ]; then
    STATE="behind"; ORDER="pinned-older"
  else
    STATE="unknown"; ORDER="pinned-newer"
  fi
  return 0
}

ROWS_JSON=()
ROWS_TEXT=()

emit() { # tool pinned pin_enforced installed upstream_kind upstream_arg
  local tool="$1" pinned="$2" enforced="$3" installed="$4" kind="$5" arg="$6"
  UP_VER="-"; UP_DATE="-"; UP_DATE_SOURCE="-"
  local ok=0
  case "$kind" in
    gh-release) q_gh_release "$arg" || ok=1 ;;
    gh-stable) q_gh_stable "$arg" || ok=1 ;;
    gh-tag) q_gh_tag "$arg" || ok=1 ;;
    gh-main) q_gh_main "$arg" || ok=1 ;;
    npm) q_npm "$arg" || ok=1 ;;
    pypi) q_pypi "$arg" || ok=1 ;;
    moonbit) q_moonbit "$arg" || ok=1 ;;
    none) q_none || ok=1 ;;
    *) ok=1 ;;
  esac
  [ -n "$pinned" ] || pinned="-"
  compute_state "$pinned" "$UP_VER" "$ok" "$kind"
  ROWS_JSON+=("{\"tool\":\"$(json_escape "$tool")\",\"pinned\":\"$(json_escape "$pinned")\",\"installed\":\"$(json_escape "$installed")\",\"upstream\":\"$(json_escape "$UP_VER")\",\"upstream_date\":\"$(json_escape "$UP_DATE")\",\"upstream_date_source\":\"$(json_escape "$UP_DATE_SOURCE")\",\"order\":\"$(json_escape "$ORDER")\",\"pin_enforced\":\"$(json_escape "$enforced")\",\"state\":\"$(json_escape "$STATE")\"}")
  ROWS_TEXT+=("$(printf '%-14s | %-34s | %-24s | %-24s | %-10s | %-52s | %s' "$tool" "$pinned" "$installed" "$UP_VER" "$UP_DATE" "$enforced" "$STATE")")
}

PIN_MOON="$(read_lock_val moonbit moon)"
PIN_MOONC="$(read_lock_val moonbit moonc)"
PIN_LEAN="$(read_lock_val verification lean)"
PIN_VEIL_REV="$(read_lock_val verification veil_rev)"
PIN_WHY3="$(read_lock_val verification why3)"
PIN_Z3="$(read_solver_pin z3)"
PIN_CVC5="$(read_solver_pin cvc5)"
PIN_TS_CLI="$(read_lock_val syntax tree_sitter_cli)"
PIN_GRAPHIFY="$(read_lock_val platform graphify)"
PIN_QUINT="$(read_lock_val platform quint)"
PIN_BWRAP="$(read_lock_val platform bubblewrap)"
PIN_NODE="$(read_lock_val platform node)"
PIN_QUINT_LEAN="$(read_manifest_rev quint-lean)"

emit "moon" "$PIN_MOON" "doctor Tier 0 gate (scripts/doctor.sh --strict-tier)" "$(installed_moon)" moonbit moon
emit "moonc" "$PIN_MOONC" "doctor Tier 0 gate (scripts/doctor.sh --strict-tier)" "$(installed_moonc)" moonbit moonc
emit "lean" "$PIN_LEAN" "doctor Tier 2 gate (scripts/doctor.sh --strict-tier 2); spec/lean-toolchain" "$(installed_semver lean --version)" gh-release leanprover/lean4
emit "veil" "$PIN_VEIL_REV" "none (toolchain.lock veil_rev only; lake build uses spec/lake-manifest.json, no gate checks veil_rev)" "-" gh-tag verse-lab/veil
emit "quint-lean" "$PIN_QUINT_LEAN" "spec/lake-manifest.json (lake build in spec/)" "-" gh-main quint-co/quint
emit "z3" "$PIN_Z3" "moon prove gate (scripts/doctor.sh Tier 2 solver refusal)" "$(installed_semver z3 --version)" gh-release Z3Prover/z3
emit "cvc5" "$PIN_CVC5" "moon prove gate (scripts/doctor.sh Tier 2 solver refusal)" "$(installed_semver cvc5 --version)" gh-release cvc5/cvc5
emit "tree-sitter" "$PIN_TS_CLI" "none (doctor Tier 1 optional check only; no gate enforces it)" "$(installed_semver tree-sitter --version)" gh-release tree-sitter/tree-sitter
emit "graphify" "$PIN_GRAPHIFY" "none (doctor Tier 2 optional check only; no gate enforces it)" "$(installed_semver graphify --version)" pypi graphifyy
emit "quint" "$PIN_QUINT" "doctor Tier 2 gate (scripts/doctor.sh --strict-tier 2)" "$(installed_raw quint --version)" npm @informalsystems/quint
emit "bubblewrap" "$PIN_BWRAP" "doctor Tier 1 gate (scripts/doctor.sh --strict-tier 1)" "$(installed_semver bwrap --version)" gh-release containers/bubblewrap
emit "node" "$PIN_NODE" "doctor Tier 1 gate (scripts/doctor.sh --strict-tier 1)" "$(installed_raw node --version)" gh-stable nodejs/node
emit "why3" "$PIN_WHY3" "none (toolchain.lock only; no gate enforces it)" "$(installed_semver why3 --version)" none ""
emit "cbmc" "" "none (no pin; no gate enforces it)" "$(installed_semver cbmc --version)" gh-release diffblue/cbmc
emit "bitwuzla" "" "none (no pin; no gate enforces it)" "$(installed_semver bitwuzla --version)" gh-release bitwuzla/bitwuzla
emit "jasmin" "" "none (no pin; no gate enforces it)" "$(installed_semver jasminc --version)" gh-tag jasmin-lang/jasmin
emit "easycrypt" "" "none (no pin; no gate enforces it)" "$(installed_semver easycrypt --version)" gh-tag EasyCrypt/easycrypt
emit "binsec" "" "none (no pin; no gate enforces it)" "$(installed_semver binsec --version)" gh-release binsec/binsec
emit "drwatt" "" "none (no pin; no gate enforces it)" "$(installed_raw drwatt version)" none ""

if [ "$AUTH_FAILED" -ne 0 ]; then
  echo "[selune-update] ERROR: GitHub authentication failed (unauthenticated). Run 'gh auth login' or check your token, then retry. No lag table was produced." >&2
  exit 1
fi
if [ "$QUERIES" -gt 0 ] && [ "$FAILURES" -eq "$QUERIES" ]; then
  echo "[selune-update] ERROR: all $QUERIES upstream queries failed (offline or unauthenticated). Check network access and gh authentication, then retry. No lag table was produced." >&2
  exit 1
fi
if [ "$FAILURES" -gt 0 ]; then
  echo "[selune-update] WARN: $FAILURES of $QUERIES upstream queries failed; affected tools are reported as unknown, never guessed." >&2
fi

if [ "$JSON_MODE" -eq 1 ]; then
  printf '{\n  "schema": "selune-update-scan/1",\n  "lock": "%s",\n  "tools": [\n' "$(json_escape "$LOCK_FILE")"
  total=${#ROWS_JSON[@]}
  i=0
  for row in "${ROWS_JSON[@]}"; do
    i=$((i + 1))
    if [ "$i" -lt "$total" ]; then printf '    %s,\n' "$row"; else printf '    %s\n' "$row"; fi
  done
  printf '  ]\n}\n'
else
  printf '%-14s | %-34s | %-24s | %-24s | %-10s | %-52s | %s\n' "tool" "pinned" "installed" "upstream" "date" "pin_enforced" "state"
  for row in "${ROWS_TEXT[@]}"; do
    printf '%s\n' "$row"
  done
fi
