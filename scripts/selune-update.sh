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
INCLUDE_UNPINNED=0

usage() {
  cat <<'EOF'
Usage: scripts/selune-update.sh <verb> [options]

Verbs:
  scan [--json] [--lock <path>] [--include-unpinned]
                                 Read-only lag table (UPD-001, UPD-002).
  candidate --tool T --version V [--source <path>|--url <url>]
            [--candidate-cache <dir>] [--check-release-age]
            [--minimum-release-age-days 7] [--upstream-file <json>] [--now <date>]
                                 Side-by-side install, never over PATH (UPD-003, UPD-004).
  vet --tool T --version V --overlay-lock <path> [--lock <path>]
      [--candidate-cache <dir>] [--receipt-out <path>] [--gate-cmd <cmd>]...
      [--negative-control-cmd <cmd>]... [--upstream-file <json>] [--now <date>]
                                 Gates + negative controls via overlay lock (UPD-005, UPD-006).
  pin --receipt <path> [--lock <path>] [--overlay-lock <path>]
      [--candidate-cache <dir>] [--receipts-dir <dir>] [--list-historical]
      [--upstream-file <json>] [--now <date>]
                                 Change toolchain.lock only from a bound receipt (UPD-007, UPD-008).
  hold --tool T --reason R --evidence <path> --recheck-date <date>
       [--pinned-version V] [--upstream-version V] [--holds-file <path>]
       [--lock <path>] [--upstream-file <json>] [--now <date>] [--author A]
                                 Record a dated, evidenced hold (UPD-009).
  freshness [--lock <path>] [--holds-file <path>] [--budget-days 30]
            [--upstream-file <json>] [--now <date>] [--json] [--strict]
                                 Freshness gate (UPD-010). Without --strict an
                                 unknown upstream is reported, not a failure;
                                 --strict fails on unknown (lead 2026-12-11 14:33).
  validate-receipt --receipt <path> [--lock <path>] [--overlay-lock <path>]
                                 Validate a vet receipt's bindings (UPD-006).

Common options:
  --json          Emit machine-readable JSON where the verb supports it.
  --lock <path>   Path to toolchain.lock (default: <repo>/toolchain.lock).
  --upstream-file Offline upstream registry JSON:
                  {"tools":{"<tool>":{"version":"x.y.z","release_date":"YYYY-MM-DD"}}}
                  (or SELUNE_UPDATE_UPSTREAM_FILE). Tests stub the network with it.
  --now <date>    Check date YYYY-MM-DD (or SELUNE_UPDATE_NOW; default today UTC).
  -h, --help      Show this help message.
EOF
}

if [ $# -lt 1 ]; then
  echo "[selune-update] ERROR: expected a subcommand" >&2
  usage >&2
  exit 2
fi
SUBCOMMAND="$1"
case "$SUBCOMMAND" in
  scan|candidate|vet|pin|hold|freshness|validate-receipt) shift ;;
  -h|--help) usage; exit 0 ;;
  *)
    echo "[selune-update] ERROR: unknown subcommand: $1" >&2
    usage >&2
    exit 2
    ;;
esac

# --- shared helpers for candidate/vet/pin/hold/freshness ---------------------
NOW_DATE="${SELUNE_UPDATE_NOW:-$(date -u +%F)}"
UPSTREAM_FILE="${SELUNE_UPDATE_UPSTREAM_FILE:-}"
CANDIDATE_CACHE="${SELUNE_CANDIDATE_CACHE:-$HOME/.cache/selune-candidates}"
HOLDS_FILE=""
RECEIPTS_DIR=""
GATE_TIMEOUT="${SELUNE_UPDATE_GATE_TIMEOUT:-60}"

err() { echo "[selune-update] ERROR: $*" >&2; }
die2() { err "$*"; exit 2; }

file_sha() { sha256sum "$1" | awk '{print $1}'; }
lock_digest_of() { printf 'tc:sha256:%s' "$(file_sha "$1")"; }

candidate_digest_of() { # path -> sha256:... of file or sorted tree
  local p="$1"
  if [ -f "$p" ]; then printf 'sha256:%s' "$(file_sha "$p")"; return 0; fi
  if [ -d "$p" ]; then
    local list; list="$(cd "$p" && find . -type f -print0 | LC_ALL=C sort -z | tr '\0' '\n')"
    if [ -z "$list" ]; then printf 'sha256:%s' "$(printf '' | sha256sum | awk '{print $1}')"; return 0; fi
    local h; h="$(cd "$p" && printf '%s\n' "$list" | while IFS= read -r f; do sha256sum "$f"; done | sha256sum | awk '{print $1}')"
    printf 'sha256:%s' "$h"; return 0
  fi
  printf ''
}

days_between() { # from to -> signed days
  local a b
  a="$(date -u -d "$1" +%s 2>/dev/null)" || { printf ''; return 0; }
  b="$(date -u -d "$2" +%s 2>/dev/null)" || { printf ''; return 0; }
  printf '%s' $(( (b - a) / 86400 ))
}

lock_key_for_tool() {
  case "$1" in
    moon) printf 'moon' ;; moonc) printf 'moonc' ;; lean) printf 'lean' ;;
    tree-sitter|tree_sitter) printf 'tree_sitter_cli' ;;
    z3|cvc5) printf '' ;;
    *) printf '%s' "$1" | tr '-' '_' ;;
  esac
}

pinned_for_tool() { # lock tool
  local lock="$1" tool="$2" key val
  case "$tool" in
    cbmc|bitwuzla|jasmin|easycrypt|binsec|drwatt)
      local sec_key="version"; [ "$tool" = "drwatt" ] && sec_key="version_string"
      local sec_val; sec_val="$(awk -v sec="[$tool]" -v target="$sec_key" '/^\[/ { in_sec = ($0 == sec); next } in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" { sub(/^[^=]*=[[:space:]]*/, "", $0); gsub(/^"|"[[:space:]]*$/, "", $0); print $0; exit }' "$lock")"
      if [ -n "$sec_val" ]; then printf '%s' "$sec_val"; return 0; fi
      [ "$tool" = "bitwuzla" ] || { printf ''; return 0; } ;;
  esac
  case "$tool" in
    z3|cvc5|bitwuzla)
      awk -v s="$tool" '
        /^[[:space:]]*solvers[[:space:]]*=/ {
          line=$0
          while (match(line, /"[A-Za-z0-9_-]+[[:space:]]+[0-9]+\.[0-9]+\.[0-9]+"/)) {
            tok=substr(line,RSTART+1,RLENGTH-2); split(tok,p,/[[:space:]]+/)
            if (tolower(p[1])==tolower(s)) { print p[2]; exit }
            line=substr(line,RSTART+RLENGTH)
          }
        }' "$lock"; return 0 ;;
  esac
  key="$(lock_key_for_tool "$tool")"
  [ -n "$key" ] || { printf ''; return 0; }
  awk -v target="$key" '
    $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
      sub(/^[^=]*=[[:space:]]*/, "", $0); gsub(/^"|"[[:space:]]*$/, "", $0); print $0; exit
    }' "$lock"
}

upstream_for_tool() { # tool -> "version<TAB>date" or empty; sets UP_F_VER/UP_F_DATE
  UP_F_VER=""; UP_F_DATE=""
  [ -n "$UPSTREAM_FILE" ] && [ -f "$UPSTREAM_FILE" ] || return 0
  UP_F_VER="$(jq -r --arg t "$1" '.tools[$t].version // empty' "$UPSTREAM_FILE" 2>/dev/null || true)"
  UP_F_DATE="$(jq -r --arg t "$1" '.tools[$t].release_date // empty' "$UPSTREAM_FILE" 2>/dev/null || true)"
}

git_tree_of() { git -C "$1" rev-parse 'HEAD^{tree}' 2>/dev/null || printf ''; }
git_clean_of() { # dir -> 1 if clean git tree else 0
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { printf '0'; return 0; }
  [ -z "$(git -C "$1" status --porcelain 2>/dev/null)" ] && printf '1' || printf '0'
}

resolve_evidence() { # ref lockdir -> path or empty
  case "$1" in /*) [ -f "$1" ] && printf '%s' "$1" || printf '' ;; *)
    if [ -f "$2/$1" ]; then printf '%s' "$2/$1"; elif [ -f "$ROOT/$1" ]; then printf '%s' "$ROOT/$1"; else printf ''; fi ;; esac
}

run_gate_cmd() { # cmd candidate_dir overlay_lock -> exit code; candidate first on PATH, overlay lock passed in env so gates consume it
  local cmd="$1" cdir="$2" overlay="${3:-}" bindir=""
  [ -d "$cdir/bin" ] && bindir="$cdir/bin"
  if [ -n "$bindir" ]; then
    SELUNE_CANDIDATE_DIR="$cdir" SELUNE_OVERLAY_LOCK="$overlay" SELUNE_VET_EXEC_LOG="${SELUNE_VET_EXEC_LOG:-}" PATH="$bindir:$PATH" timeout "$GATE_TIMEOUT" bash -c "$cmd"
  else
    SELUNE_CANDIDATE_DIR="$cdir" SELUNE_OVERLAY_LOCK="$overlay" SELUNE_VET_EXEC_LOG="${SELUNE_VET_EXEC_LOG:-}" timeout "$GATE_TIMEOUT" bash -c "$cmd"
  fi
}

first_token() { printf '%s' "$1" | awk '{print $1}'; }
sha_bare() { local s="$1"; s="${s#sha256:}"; s="${s#tc:sha256:}"; printf '%s' "$s"; }
host_sha_key() { # -> binary_sha256_<os>_<arch> used by toolchain.lock
  local os arch
  os="$(uname -s 2>/dev/null | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m 2>/dev/null)"
  case "$arch" in arm64) arch="aarch64" ;; esac
  printf 'binary_sha256_%s_%s' "$os" "$arch"
}
overlay_sha_for_tool() { # overlay tool -> bare sha256 declared in overlay, or empty
  local overlay="$1" tool="$2" raw="" key
  key="$(host_sha_key)"
  [ -f "$overlay" ] || { printf ''; return 0; }
  # Architecture-specific key in the [tool] section is authoritative (toolchain.lock format).
  if awk -v sec="[$tool]" -v target="$key" '/^\[/ { in_sec = ($0 == sec); next } in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" { found=1 } END { exit !found }' "$overlay" 2>/dev/null; then
    raw="$(awk -v sec="[$tool]" -v target="$key" '/^\[/ { in_sec = ($0 == sec); next } in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" { sub(/^[^=]*=[[:space:]]*/, "", $0); gsub(/^"|"[[:space:]]*$/, "", $0); print $0; exit }' "$overlay" 2>/dev/null || true)"
    printf '%s' "$(sha_bare "$raw" | tr '[:upper:]' '[:lower:]')"; return 0
  fi
  raw="$(grep -E -i "^[[:space:]]*${tool}[_.-]sha256[[:space:]]*=" "$overlay" 2>/dev/null | head -n 1 | sed -E 's/^[^=]*=[[:space:]]*//; s/^"//; s/"[[:space:]]*$//')"
  if [ -z "$raw" ]; then
    raw="$(grep -E -i '^[[:space:]]*(candidate_sha256|candidate_digest|overlay_sha256)[[:space:]]*=' "$overlay" 2>/dev/null | head -n 1 | sed -E 's/^[^=]*=[[:space:]]*//; s/^"//; s/"[[:space:]]*$//')"
  fi
  if [ -z "$raw" ]; then
    raw="$(awk -v sec="[$tool]" '/^\[/ { in_sec = ($0 == sec); next } in_sec && $0 ~ /^[[:space:]]*(sha256|candidate_sha256|digest)[[:space:]]*=/ { sub(/^[^=]*=[[:space:]]*/, "", $0); gsub(/^"|"[[:space:]]*$/, "", $0); print $0; exit }' "$overlay" 2>/dev/null || true)"
  fi
  printf '%s' "$(sha_bare "$raw" | tr '[:upper:]' '[:lower:]')"
}
overlay_sha_valid() { printf '%s' "$1" | grep -Eq '^[0-9a-f]{64}$'; }
version_token_of() { printf '%s' "$1" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+[0-9A-Za-z.+-]*' | head -n 1 || true; }
binary_version_of() { # binary -> reported version token or empty
  local p="$1" out="" tok=""
  [ -f "$p" ] || { printf ''; return 0; }
  out="$("$p" --version 2>&1 | head -n 5 || true)"; tok="$(version_token_of "$out")"
  if [ -z "$tok" ]; then out="$("$p" -v 2>&1 | head -n 5 || true)"; tok="$(version_token_of "$out")"; fi
  if [ -z "$tok" ]; then out="$("$p" version 2>&1 | head -n 5 || true)"; tok="$(version_token_of "$out")"; fi
  printf '%s' "$tok"
}
command_executable() { # cmd cdir overlay -> "path<TAB>sha<TAB>version" of first executable file token, or empty
  local cmd="$1" cdir="$2" overlay="${3:-}" expanded tok clean
  expanded="${cmd//\$\{SELUNE_CANDIDATE_DIR\}/$cdir}"; expanded="${expanded//\$SELUNE_CANDIDATE_DIR/$cdir}"
  expanded="${expanded//\$\{SELUNE_OVERLAY_LOCK\}/$overlay}"; expanded="${expanded//\$SELUNE_OVERLAY_LOCK/$overlay}"
  local IFS_SAVE="$IFS"; IFS=$' \t\n|&;()<>'
  # shellcheck disable=SC2206
  local toks=($expanded); IFS="$IFS_SAVE"
  for tok in ${toks[@]+"${toks[@]}"}; do
    clean="$(printf '%s' "$tok" | tr -d '"'"'"'' | sed -E 's/,$//')"
    case "$clean" in */*)
      if [ -f "$clean" ] && [ -x "$clean" ]; then
        printf '%s\t%s\t%s' "$(realpath "$clean" 2>/dev/null || printf '%s' "$clean")" "$(file_sha "$clean")" "$(binary_version_of "$clean")"; return 0
      fi ;;
    esac
  done
  printf ''
}
defect_executed() { # cmd cdir overlay candidate_path candidate_sha -> 0 if a non-candidate executable token was invoked
  local cmd="$1" cdir="$2" overlay="$3" candpath="$4" candsha="$5" expanded tok clean
  expanded="${cmd//\$\{SELUNE_CANDIDATE_DIR\}/$cdir}"; expanded="${expanded//\$SELUNE_CANDIDATE_DIR/$cdir}"
  expanded="${expanded//\$\{SELUNE_OVERLAY_LOCK\}/$overlay}"; expanded="${expanded//\$SELUNE_OVERLAY_LOCK/$overlay}"
  local IFS_SAVE="$IFS"; IFS=$' \t\n|&;()<>'
  # shellcheck disable=SC2206
  local toks=($expanded); IFS="$IFS_SAVE"
  for tok in ${toks[@]+"${toks[@]}"}; do
    clean="$(printf '%s' "$tok" | tr -d '"'"'"'' | sed -E 's/,$//')"
    case "$clean" in */*)
      if [ -f "$clean" ] && [ -x "$clean" ] && [ "$(realpath "$clean" 2>/dev/null || printf '%s' "$clean")" != "$candpath" ] && [ "$(file_sha "$clean")" != "$candsha" ]; then return 0; fi ;;
    esac
  done
  return 1
}
candidate_binary_path() { # candidate_dir tool -> resolved absolute path or empty
  local cdir="$1" tool="$2" p=""
  if [ -f "$cdir/bin/$tool" ]; then p="$cdir/bin/$tool";
  elif [ -f "$cdir/$tool" ]; then p="$cdir/$tool";
  else p="$(find "$cdir" -type f -name "$tool" 2>/dev/null | head -n 1)"; fi
  [ -n "$p" ] || { printf ''; return 0; }
  realpath "$p" 2>/dev/null || printf '%s' "$p"
}

result_for_rc() { # rc -> result word; timeout/unknown never pass
  if [ "$1" -eq 124 ]; then printf 'timeout'; elif [ "$1" -eq 0 ]; then printf 'passed'; else printf 'failed'; fi
}

# --- candidate (UPD-003, UPD-004) --------------------------------------------
do_candidate() {
  local tool="" version="" source="" url="" check_age=0 min_age=7
  while [ $# -gt 0 ]; do
    case "$1" in
      --tool) tool="$2"; shift 2 ;; --version) version="$2"; shift 2 ;;
      --source) source="$2"; shift 2 ;; --url) url="$2"; shift 2 ;;
      --candidate-cache) CANDIDATE_CACHE="$2"; shift 2 ;;
      --lock) LOCK_FILE="$2"; shift 2 ;;
      --upstream-file) UPSTREAM_FILE="$2"; shift 2 ;;
      --now) NOW_DATE="$2"; shift 2 ;;
      --check-release-age) check_age=1; shift ;;
      --minimum-release-age-days) min_age="$2"; shift 2 ;;
      --json) JSON_MODE=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die2 "candidate: unknown argument: $1" ;;
    esac
  done
  [ -n "$tool" ] || die2 "candidate: --tool is required"
  [ -n "$version" ] || die2 "candidate: --version is required"
  command -v jq >/dev/null 2>&1 || { err "jq not found on PATH"; exit 1; }
  upstream_for_tool "$tool"
  # An explicit version may be newer than the registry entry; age uses the
  # registry date only when it dates this exact version.
  local rel_date="" age=""
  if [ -n "$UP_F_VER" ] && [ "$UP_F_VER" = "$version" ]; then rel_date="$UP_F_DATE"; fi
  if [ "$check_age" -eq 1 ]; then
    if [ -z "$rel_date" ]; then err "candidate refused: release date for $tool $version is unknown; age is unknown and never passes"; exit 1; fi
    age="$(days_between "$rel_date" "$NOW_DATE")"
    if [ -n "$age" ] && [ "$age" -lt "$min_age" ]; then
      err "candidate refused: $tool $version released $rel_date is $age day(s) old, below the minimum release age of $min_age days (owner ruling 2026-12-11)"; exit 1
    fi
  fi
  local dest="$CANDIDATE_CACHE/${tool}-${version}"
  # Never install over a tool on PATH.
  local onpath=""; onpath="$(command -v "$tool" 2>/dev/null || true)"
  if [ -n "$onpath" ]; then
    local pathdir; pathdir="$(cd "$(dirname "$onpath")" && pwd)"
    local destdir; destdir="$(mkdir -p "$(dirname "$dest")" && cd "$(dirname "$dest")" && pwd)"
    if [ "$destdir/$(basename "$dest")" = "$pathdir" ] || [ "$dest" = "$onpath" ]; then
      err "candidate refused: $dest would install over the tool on PATH ($onpath)"; exit 1
    fi
  fi
  if [ -n "$onpath" ]; then
    local dest_resolved; dest_resolved="$(realpath -m "$dest")"
    case "$onpath" in
      "$dest_resolved"|"$dest_resolved"/*)
        err "candidate refused: candidate destination $dest would install over the tool on PATH ($onpath); PATH tool unchanged"; exit 1 ;;
    esac
  fi
  if [ -e "$dest" ]; then
    echo "[selune-update] candidate already present (not overwritten): $dest digest=$(candidate_digest_of "$dest")"
    return 0
  fi
  mkdir -p "$CANDIDATE_CACHE"
  if [ -n "$source" ]; then
    [ -e "$source" ] || { err "candidate source not found: $source"; exit 1; }
    mkdir -p "$dest"
    if [ -d "$source" ]; then cp -R "$source"/. "$dest"/; else cp "$source" "$dest/$(basename "$source")"; chmod +x "$dest/$(basename "$source")" 2>/dev/null || true; fi
  elif [ -n "$url" ]; then
    mkdir -p "$dest"
    curl -fsSL --max-time 120 -o "$dest/download" "$url" || { err "candidate download failed (tool-error): $url"; exit 1; }
  else
    err "candidate refused: no --source or --url given; refusing to fabricate a candidate for $tool $version (tool-error)"
    exit 1
  fi
  local after=""; after="$(command -v "$tool" 2>/dev/null || true)"
  printf 'candidate_path=%s\ncandidate_digest=%s\npath_tool_after=%s\n' "$dest" "$(candidate_digest_of "$dest")" "${after:--}"
}

# --- vet (UPD-005, UPD-006) ----------------------------------------------------
do_vet() {
  local tool="" version="" overlay="" receipt_out="" validate_only="" receipt_in=""
  local gates=() controls=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --tool) tool="$2"; shift 2 ;; --version) version="$2"; shift 2 ;;
      --overlay-lock) overlay="$2"; shift 2 ;;
      --lock) LOCK_FILE="$2"; shift 2 ;;
      --candidate-cache) CANDIDATE_CACHE="$2"; shift 2 ;;
      --receipt-out) receipt_out="$2"; shift 2 ;;
      --receipt) receipt_in="$2"; shift 2 ;;
      --validate-only) validate_only=1; shift ;;
      --gate-cmd) gates+=("$2"); shift 2 ;;
      --negative-control-cmd) controls+=("$2"); shift 2 ;;
      --gate-timeout) GATE_TIMEOUT="$2"; shift 2 ;;
      --upstream-file) UPSTREAM_FILE="$2"; shift 2 ;;
      --now) NOW_DATE="$2"; shift 2 ;;
      --json) JSON_MODE=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die2 "vet: unknown argument: $1" ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || { err "jq not found on PATH"; exit 1; }
  if [ -n "$validate_only" ]; then
    [ -n "$receipt_in" ] || die2 "vet --validate-only: --receipt is required"
    validate_receipt "$receipt_in" "$overlay"; return $?
  fi
  [ -n "$tool" ] || die2 "vet: --tool is required"
  [ -n "$version" ] || die2 "vet: --version is required"
  if [ -z "$overlay" ]; then err "vet refused: no overlay lock given; vet requires an explicit overlay lock (UPD-005)"; exit 2; fi
  [ -f "$overlay" ] || { err "vet refused: overlay lock not found: $overlay"; exit 2; }
  [ -f "$LOCK_FILE" ] || { err "vet refused: toolchain.lock not found: $LOCK_FILE"; exit 1; }
  local lockdir; lockdir="$(cd "$(dirname "$LOCK_FILE")" && pwd)"
  local cdir="$CANDIDATE_CACHE/${tool}-${version}"
  local from_ver; from_ver="$(pinned_for_tool "$LOCK_FILE" "$tool")"
  local base_digest; base_digest="$(lock_digest_of "$LOCK_FILE")"
  local overlay_digest; overlay_digest="$(lock_digest_of "$overlay")"
  local tree; tree="$(git_tree_of "$lockdir")"
  local clean; clean="$(git_clean_of "$lockdir")"
  upstream_for_tool "$tool"
  local rel_date="" age="unknown"
  if [ -n "$UP_F_VER" ] && [ "$UP_F_VER" = "$version" ] && [ -n "$UP_F_DATE" ]; then
    rel_date="$UP_F_DATE"; age="$(days_between "$rel_date" "$NOW_DATE")"
  fi
  local cand_digest=""; [ -e "$cdir" ] && cand_digest="$(candidate_digest_of "$cdir")"
  local overall="passed" reasons=()
  [ "$clean" = "1" ] || { overall="failed"; reasons+=("dirty-tree"); }
  [ -n "$tree" ] || { overall="failed"; reasons+=("no-git-tree"); }
  [ -e "$cdir" ] || { overall="failed"; reasons+=("candidate-missing"); }
  # Overlay must bind exactly this candidate (R2-01): version token equal,
  # declared sha256 (when present) equal to the candidate binary sha256, and
  # the binary the gates run is that candidate binary.
  local overlay_ver; overlay_ver="$(pinned_for_tool "$overlay" "$tool")"
  local overlay_first; overlay_first="$(first_token "$overlay_ver")"
  local cand_first; cand_first="$(first_token "$version")"
  [ "$overlay_first" = "$cand_first" ] && [ -n "$cand_first" ] || { overall="failed"; reasons+=("overlay-does-not-name-candidate"); }
  local gate_bin_path=""; gate_bin_path="$(candidate_binary_path "$cdir" "$tool")"
  local gate_bin_sha="" gate_bin_sha_full=""
  if [ -n "$gate_bin_path" ] && [ -f "$gate_bin_path" ]; then gate_bin_sha="$(file_sha "$gate_bin_path")"; gate_bin_sha_full="sha256:$gate_bin_sha"; fi
  local cdir_resolved=""; cdir_resolved="$(realpath "$cdir" 2>/dev/null || printf '%s' "$cdir")"
  case "$gate_bin_path" in "$cdir_resolved"/*) : ;; *) overall="failed"; reasons+=("gate-binary-not-candidate-binary") ;; esac
  [ -n "$gate_bin_sha" ] || { overall="failed"; reasons+=("candidate-binary-missing"); }
  local overlay_sha=""; overlay_sha="$(overlay_sha_for_tool "$overlay" "$tool")"
  if ! overlay_sha_valid "$overlay_sha"; then overall="failed"; reasons+=("overlay-sha256-missing"); elif [ "$overlay_sha" != "$gate_bin_sha" ]; then overall="failed"; reasons+=("overlay-sha256-mismatch"); fi
  # Candidate binary must report the candidate version when run directly.
  local cand_reported=""; [ -n "$gate_bin_path" ] && [ -f "$gate_bin_path" ] && cand_reported="$(binary_version_of "$gate_bin_path")"
  if [ -z "$cand_reported" ]; then overall="failed"; reasons+=("candidate-binary-version-unknown"); elif [ "$cand_reported" != "$cand_first" ]; then overall="failed"; reasons+=("candidate-binary-version-mismatch"); fi
  local cand_bin_path="$gate_bin_path" cand_bin_sha="$gate_bin_sha"
  local executed_path="" executed_sha="" executed_version=""
  if [ "$age" = "unknown" ]; then overall="failed"; reasons+=("release-age-unknown");
  elif [ "$age" -lt 7 ]; then overall="failed"; reasons+=("release-too-young"); fi
  # Applicable inventory: at least one gate and one negative control are required; an empty set never passes (UPD-005/006).
  [ "${#gates[@]}" -ge 1 ] || { overall="failed"; reasons+=("gate-inventory-incomplete"); }
  [ "${#controls[@]}" -ge 1 ] || { overall="failed"; reasons+=("negative-control-inventory-incomplete"); }
  local gates_json="[]" controls_json="[]"
  if [ "$overall" = "passed" ]; then
    local gi=0 gname grc gres
    gates_json="$(jq -n '[]')"
    # Built-in overlay-consumption gate: the overlay lock must name this candidate and be the lock gates receive.
    local ov_res="passed" ov_rc=0
    if [ "$overlay_first" != "$cand_first" ] || [ -z "$cand_first" ]; then ov_res="failed"; ov_rc=1; overall="failed"; reasons+=("overlay-lock-consumed-failed"); fi
    if [ -n "$overlay_sha" ] && [ "$overlay_sha" != "$gate_bin_sha" ]; then ov_res="failed"; ov_rc=1; overall="failed"; reasons+=("overlay-lock-consumed-sha256-mismatch"); fi
    [ -n "$overlay" ] && [ -f "$overlay" ] || { ov_res="tool-error"; ov_rc=127; overall="failed"; reasons+=("overlay-lock-consumed-tool-error"); }
    gates_json="$(jq --arg n "overlay-lock-consumed" --arg r "$ov_res" --argjson rc "$ov_rc" --arg ep "$cand_bin_path" --arg es "$cand_bin_sha" --arg ev "$cand_reported" '. + [{name:$n,result:$r,exit_code:$rc,executed_binary_path:$ep,executed_binary_sha256:$es,executed_version:$ev}]' <<<"$gates_json")"
    # Shim the candidate binary so each gate's actual execution is logged (path, sha, version).
    local exec_log_dir exec_log vet_backup=""
    exec_log_dir="$(mktemp -d "${TMPDIR:-/tmp}/selune-vet-exec.XXXXXX")"; exec_log="$exec_log_dir/exec.log"; : > "$exec_log"
    SELUNE_VET_EXEC_LOG="$exec_log"; export SELUNE_VET_EXEC_LOG
    vet_backup="${gate_bin_path}.vet-real"
    if [ -f "$gate_bin_path" ]; then
      mv "$gate_bin_path" "$vet_backup"
      { printf '#!/usr/bin/env bash\n'; printf 'real=%q\n' "$vet_backup"; printf 'orig=%q\n' "$gate_bin_path"
        cat <<'SHIM'
log="${SELUNE_VET_EXEC_LOG:-}"
if [ -n "$log" ]; then
  _sha="$(sha256sum "$real" 2>/dev/null | awk '{print $1}')"
  _ver="$("$real" --version 2>&1 | head -n 1 || true)"
  printf '%s\t%s\t%s\n' "$orig" "$_sha" "$_ver" >> "$log" 2>/dev/null || true
fi
exec "$real" "$@"
SHIM
      } > "$gate_bin_path"; chmod +x "$gate_bin_path"
    fi
    for g in ${gates[@]+"${gates[@]}"}; do
      gi=$((gi+1)); gname="gate-$gi"; grc=0
      : > "$exec_log"
      run_gate_cmd "$g" "$cdir" "$overlay" >/dev/null 2>&1 || grc=$?
      if [ "$grc" -eq 124 ]; then gres="timeout"; elif [ "$grc" -eq 127 ]; then gres="tool-error"; else gres="$(result_for_rc "$grc")"; fi
      # Receipt is built from what the gate actually executed.
      local g_exec_path="" g_exec_sha="" g_exec_ver="" elog_line=""
      if [ -s "$exec_log" ]; then
        elog_line="$(head -n 1 "$exec_log")"
        g_exec_path="$(printf '%s' "$elog_line" | cut -f1)"; g_exec_sha="$(printf '%s' "$elog_line" | cut -f2)"; g_exec_ver="$(version_token_of "$(printf '%s' "$elog_line" | cut -f3)")"
      else
        local cex=""; cex="$(command_executable "$g" "$cdir" "$overlay")"
        if [ -n "$cex" ]; then g_exec_path="$(printf '%s' "$cex" | cut -f1)"; g_exec_sha="$(printf '%s' "$cex" | cut -f2)"; g_exec_ver="$(printf '%s' "$cex" | cut -f3)"; fi
      fi
      if [ -n "$g_exec_path" ]; then executed_path="$g_exec_path"; executed_sha="$g_exec_sha"; executed_version="$g_exec_ver"; fi
      if [ "$gres" = "passed" ]; then
        if [ ! -s "$exec_log" ]; then gres="failed"; overall="failed"; reasons+=("$gname-did-not-run-candidate");
        elif [ "$g_exec_path" != "$cand_bin_path" ] || [ "$g_exec_sha" != "$cand_bin_sha" ] || [ "$g_exec_ver" != "$cand_first" ]; then gres="failed"; overall="failed"; reasons+=("$gname-executed-non-candidate"); fi
      fi
      [ "$gres" = "passed" ] || overall="failed"
      [ "$gres" = "passed" ] || { case " ${reasons[*]} " in *" $gname-$gres "*) : ;; *) reasons+=("$gname-$gres") ;; esac; }
      gates_json="$(jq --arg n "$gname" --arg r "$gres" --argjson rc "$grc" --arg ep "$g_exec_path" --arg es "$g_exec_sha" --arg ev "$g_exec_ver" '. + [{name:$n,result:$r,exit_code:$rc,executed_binary_path:$ep,executed_binary_sha256:$es,executed_version:$ev}]' <<<"$gates_json")"
    done
    local ci=0 cname crc cres rejected
    controls_json="$(jq -n '[]')"
    for c in ${controls[@]+"${controls[@]}"}; do
      ci=$((ci+1)); cname="negative-control-$ci"; crc=0
      : > "$exec_log"
      run_gate_cmd "$c" "$cdir" "$overlay" >/dev/null 2>&1 || crc=$?
      # A control passes only when its gate rejects the defect (non-zero, not timeout/tool-error).
      if [ "$crc" -eq 124 ]; then cres="timeout"; rejected="false"; overall="failed"; reasons+=("$cname-timeout");
      elif [ "$crc" -eq 127 ]; then cres="tool-error"; rejected="false"; overall="failed"; reasons+=("$cname-tool-error");
      elif [ "$crc" -ne 0 ]; then cres="passed"; rejected="true";
      else cres="failed"; rejected="false"; overall="failed"; reasons+=("$cname-accepted-defect"); fi
      local defect_ok=false
      if [ ! -s "$exec_log" ] && defect_executed "$c" "$cdir" "$overlay" "$cand_bin_path" "$cand_bin_sha"; then defect_ok=true; fi
      if [ "$cres" = "passed" ] && [ "$defect_ok" != "true" ]; then cres="failed"; rejected="false"; overall="failed"; reasons+=("$cname-did-not-run-defect"); fi
      controls_json="$(jq --arg n "$cname" --arg r "$cres" --argjson rc "$crc" --argjson rej "$rejected" --argjson defect "$defect_ok" '. + [{name:$n,result:$r,exit_code:$rc,rejected:$rej,defect_executed:$defect}]' <<<"$controls_json")"
    done
    # Restore the real candidate binary before any digest check.
    if [ -n "$vet_backup" ] && [ -f "$vet_backup" ]; then rm -f "${gate_bin_path:?}"; mv "$vet_backup" "$gate_bin_path"; fi
    rm -rf "${exec_log_dir:?}"
    unset SELUNE_VET_EXEC_LOG
  fi
  # The binary the gates ran must still be the candidate binary.
  if [ "$overall" = "passed" ] && [ -n "$gate_bin_path" ] && [ -f "$gate_bin_path" ]; then
    local gate_bin_sha_after=""; gate_bin_sha_after="$(file_sha "$gate_bin_path")"
    [ "$gate_bin_sha_after" = "$gate_bin_sha" ] || { overall="failed"; reasons+=("gate-binary-changed-during-vet"); gate_bin_sha="$gate_bin_sha_after"; gate_bin_sha_full="sha256:$gate_bin_sha"; }
  fi
  # Vet must not modify toolchain.lock.
  local after_digest; after_digest="$(lock_digest_of "$LOCK_FILE")"
  [ "$after_digest" = "$base_digest" ] || { overall="failed"; reasons+=("toolchain-lock-modified-by-vet"); }
  local receipt_json
  receipt_json="$(jq -n \
    --arg schema "selune-update-vet/1" --arg tool "$tool" --arg from "$from_ver" \
    --arg cand "$version" --arg cdigest "$cand_digest" --arg cpath "$cdir" \
    --arg overlay "$overlay" --arg odigest "$overlay_digest" \
    --arg baseline "$base_digest" --arg tree "$tree" --arg result "$overall" \
    --arg upstream "${UP_F_VER:-}" --arg rel_date "$rel_date" --arg receipt_date "$NOW_DATE" \
    --arg overlay_version "$overlay_ver" --arg overlay_sha "${overlay_sha:-}" \
    --arg gate_bin_path "$executed_path" --arg gate_bin_sha "${executed_sha:+sha256:$executed_sha}" \
    --arg cand_bin_path "$cand_bin_path" --arg cand_bin_sha "${cand_bin_sha:+sha256:$cand_bin_sha}" \
    --arg executed_version "$executed_version" --arg cand_reported "$cand_reported" \
    --argjson clean "$([ "$clean" = "1" ] && echo true || echo false)" \
    --arg age "$age" --argjson gates "$gates_json" --argjson controls "$controls_json" \
    --arg reasons "$(IFS=,; echo "${reasons[*]:-}")" \
    '{schema:$schema,tool:$tool,from_version:$from,candidate_version:$cand,
      candidate_digest:$cdigest,candidate_path:$cpath,overlay_lock:$overlay,
      overlay_version:$overlay_version,
      overlay_sha256:(if $overlay_sha=="" then "" else ("sha256:"+$overlay_sha) end),
      overlay_candidate_sha256:(if $overlay_sha=="" then "" else ("sha256:"+$overlay_sha) end),
      candidate_binary_path:$cand_bin_path,candidate_binary_sha256:$cand_bin_sha,
      candidate_reported_version:$cand_reported,
      gate_binary_path:$gate_bin_path,gate_binary_sha256:$gate_bin_sha,gate_binary_version:$executed_version,
      executed_binary_path:$gate_bin_path,executed_binary_sha256:$gate_bin_sha,executed_version:$executed_version,reported_version:$executed_version,
      resolved_binary_path:$gate_bin_path,resolved_binary_sha256:$gate_bin_sha,
      overlay_lock_digest:$odigest,baseline_lock_digest:$baseline,
      pre_vet_toolchain_digest:$baseline,git_tree:$tree,clean_tree:$clean,
      result:$result,upstream_version:$upstream,upstream_release_date:$rel_date,
      release_age_days:(if $age=="unknown" then "unknown" else ($age|tonumber) end),
      receipt_date:$receipt_date,gates:$gates,negative_controls:$controls,
      failure_reasons:$reasons}')"
  if [ -n "$receipt_out" ]; then
    mkdir -p "$(dirname "$receipt_out")"; printf '%s\n' "$receipt_json" > "$receipt_out"
    echo "[selune-update] vet receipt written: $receipt_out result=$overall" >&2
  fi
  printf '%s\n' "$receipt_json"
  [ "$overall" = "passed" ]
}

validate_receipt() { # receipt overlay(optional) -> 0 only when complete and passed
  local receipt="$1" overlay="${2:-}"
  [ -f "$receipt" ] || { err "receipt validation failed: receipt not found: $receipt"; return 1; }
  local r_tool r_result r_clean r_tree r_base r_overlay r_cand
  r_result="$(jq -r '.result // empty' "$receipt" 2>/dev/null || true)"
  r_clean="$(jq -r '.clean_tree // empty' "$receipt" 2>/dev/null || true)"
  r_tree="$(jq -r '.git_tree // empty' "$receipt" 2>/dev/null || true)"
  r_base="$(jq -r '.baseline_lock_digest // .pre_vet_toolchain_digest // empty' "$receipt" 2>/dev/null || true)"
  r_overlay="$(jq -r '.overlay_lock_digest // empty' "$receipt" 2>/dev/null || true)"
  r_cand="$(jq -r '.candidate_digest // empty' "$receipt" 2>/dev/null || true)"
  local ngates ncontrols badgate badcontrol
  ngates="$(jq -r '(.gates // []) | length' "$receipt" 2>/dev/null || echo 0)"
  ncontrols="$(jq -r '(.negative_controls // []) | length' "$receipt" 2>/dev/null || echo 0)"
  badgate="$(jq -r '[.gates[]? | select(.result != "passed")] | length' "$receipt" 2>/dev/null || echo 1)"
  badcontrol="$(jq -r '[.negative_controls[]? | select(.result != "passed" or .rejected != true)] | length' "$receipt" 2>/dev/null || echo 1)"
  local r_candver r_overlayver r_gatepath r_gatesha r_tool2 r_execver r_candpath r_candbinpath r_candbinsha r_overlaysha badgateexec badcontrolexec
  r_tool2="$(jq -r '.tool // empty' "$receipt" 2>/dev/null || true)"
  r_candver="$(jq -r '.candidate_version // empty' "$receipt" 2>/dev/null || true)"
  r_overlayver="$(jq -r '.overlay_version // empty' "$receipt" 2>/dev/null || true)"
  r_gatepath="$(jq -r '.gate_binary_path // .candidate_binary_path // .resolved_binary_path // empty' "$receipt" 2>/dev/null || true)"
  r_gatesha="$(jq -r '.gate_binary_sha256 // .candidate_binary_sha256 // .resolved_binary_sha256 // empty' "$receipt" 2>/dev/null || true)"
  r_execver="$(jq -r '.executed_version // .gate_binary_version // .reported_version // empty' "$receipt" 2>/dev/null || true)"
  r_candpath="$(jq -r '.candidate_path // empty' "$receipt" 2>/dev/null || true)"
  r_candbinpath="$(jq -r '.candidate_binary_path // empty' "$receipt" 2>/dev/null || true)"
  r_candbinsha="$(jq -r '.candidate_binary_sha256 // empty' "$receipt" 2>/dev/null || true)"
  r_overlaysha="$(jq -r '.overlay_sha256 // empty' "$receipt" 2>/dev/null || true)"
  badgateexec="$(jq -r '[.gates[]? | select(.name != "overlay-lock-consumed" and ((.executed_binary_path // "") == "" or (.executed_version // "") == ""))] | length' "$receipt" 2>/dev/null || echo 1)"
  badcontrolexec="$(jq -r '[.negative_controls[]? | select(.defect_executed != true)] | length' "$receipt" 2>/dev/null || echo 1)"
  if [ "$r_result" != "passed" ] || [ "$r_clean" != "true" ] || [ -z "$r_tree" ] || [ -z "$r_base" ] || [ -z "$r_overlay" ] || [ -z "$r_cand" ] || [ "$ngates" -lt 1 ] || [ "$ncontrols" -lt 1 ] || [ "$badgate" != "0" ] || [ "$badcontrol" != "0" ] || [ "$badgateexec" != "0" ] || [ "$badcontrolexec" != "0" ] || [ -z "$r_gatepath" ] || [ -z "$r_gatesha" ] || [ -z "$r_overlayver" ] || [ "$(first_token "$r_overlayver")" != "$(first_token "$r_candver")" ] || [ "$(first_token "$r_execver")" != "$(first_token "$r_candver")" ] || ! overlay_sha_valid "$(sha_bare "$r_overlaysha")" || [ "$(sha_bare "$r_overlaysha")" != "$(sha_bare "$r_gatesha")" ]; then
    err "receipt validation failed: receipt is incomplete, not clean, or not passed (result=$r_result clean_tree=$r_clean gates=$ngates controls=$ncontrols overlay_version=$r_overlayver candidate_version=$r_candver executed_version=$r_execver gate_binary_sha256=$r_gatesha overlay_sha256=$r_overlaysha)"
    return 1
  fi
  if [ -n "$r_gatepath" ]; then
    [ -f "$r_gatepath" ] || { err "receipt validation failed: gate binary not found: $r_gatepath"; return 1; }
    [ "sha256:$(file_sha "$r_gatepath")" = "$r_gatesha" ] || { err "receipt validation failed: gate binary sha256 differs from the receipt"; return 1; }
    local expected_bin=""; [ -n "$r_candpath" ] && expected_bin="$(candidate_binary_path "$r_candpath" "$r_tool2")"
    [ -n "$expected_bin" ] && [ "$r_gatepath" = "$expected_bin" ] && [ "$r_candbinpath" = "$expected_bin" ] && [ "$r_candbinsha" = "$r_gatesha" ] || { err "receipt validation failed: gate binary is not the candidate binary"; return 1; }
    [ "$(binary_version_of "$r_gatepath")" = "$(first_token "$r_candver")" ] || { err "receipt validation failed: gate binary reported version differs from candidate version"; return 1; }
  fi
  if [ -n "$overlay" ]; then
    [ -f "$overlay" ] || { err "receipt validation failed: overlay lock not found: $overlay"; return 1; }
    [ "$(lock_digest_of "$overlay")" = "$r_overlay" ] || { err "receipt validation failed: overlay lock digest differs from the receipt"; return 1; }
    local ov_ver ov_sha
    ov_ver="$(pinned_for_tool "$overlay" "$r_tool2")"
    [ "$(first_token "$ov_ver")" = "$(first_token "$r_candver")" ] && [ -n "$r_candver" ] || { err "receipt validation failed: overlay version differs from candidate version"; return 1; }
    ov_sha="$(overlay_sha_for_tool "$overlay" "$r_tool2")"
    if ! overlay_sha_valid "$ov_sha" || [ "$ov_sha" != "$(sha_bare "$r_gatesha")" ]; then err "receipt validation failed: overlay sha256 missing or differs from candidate binary sha256"; return 1; fi
  fi
  echo "[selune-update] receipt valid: $receipt"
  return 0
}

# --- pin (UPD-007, UPD-008) ----------------------------------------------------
do_pin() {
  local receipt="" overlay="" list_hist=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --receipt) receipt="$2"; shift 2 ;; --overlay-lock) overlay="$2"; shift 2 ;;
      --lock) LOCK_FILE="$2"; shift 2 ;;
      --candidate-cache) CANDIDATE_CACHE="$2"; shift 2 ;;
      --receipts-dir) RECEIPTS_DIR="$2"; shift 2 ;;
      --list-historical) list_hist=1; shift ;;
      --upstream-file) UPSTREAM_FILE="$2"; shift 2 ;;
      --now) NOW_DATE="$2"; shift 2 ;;
      --json) JSON_MODE=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die2 "pin: unknown argument: $1" ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || { err "jq not found on PATH"; exit 1; }
  [ -n "$receipt" ] || die2 "pin: --receipt is required"
  [ -f "$receipt" ] || { err "pin refused: receipt not found: $receipt"; exit 1; }
  [ -f "$LOCK_FILE" ] || { err "pin refused: toolchain.lock not found: $LOCK_FILE"; exit 1; }
  local lockdir; lockdir="$(cd "$(dirname "$LOCK_FILE")" && pwd)"
  overlay="${overlay:-$(jq -r '.overlay_lock // empty' "$receipt")}"
  validate_receipt "$receipt" "$overlay" || { err "pin refused: receipt does not validate; toolchain.lock unchanged"; exit 1; }
  # Changed or dirty tree.
  local clean; clean="$(git_clean_of "$lockdir")"
  [ "$clean" = "1" ] || { err "pin refused: checkout is dirty or not a clean git tree at pin time; toolchain.lock unchanged"; exit 1; }
  local tree; tree="$(git_tree_of "$lockdir")"
  [ "$tree" = "$(jq -r '.git_tree' "$receipt")" ] || { err "pin refused: git tree differs from the vet receipt; toolchain.lock unchanged"; exit 1; }
  # Changed baseline lock.
  local cur_base; cur_base="$(lock_digest_of "$LOCK_FILE")"
  [ "$cur_base" = "$(jq -r '.baseline_lock_digest // .pre_vet_toolchain_digest' "$receipt")" ] || { err "pin refused: baseline toolchain.lock digest differs from the vet receipt; toolchain.lock unchanged"; exit 1; }
  # Changed or missing overlay lock.
  if [ -z "$overlay" ] || [ ! -f "$overlay" ]; then err "pin refused: no overlay lock presented at pin time; toolchain.lock unchanged"; exit 1; fi
  [ "$(lock_digest_of "$overlay")" = "$(jq -r '.overlay_lock_digest' "$receipt")" ] || { err "pin refused: overlay lock digest differs from the vet receipt; toolchain.lock unchanged"; exit 1; }
  # Changed candidate.
  local tool version cpath cand_now
  tool="$(jq -r '.tool' "$receipt")"; version="$(jq -r '.candidate_version' "$receipt")"
  cpath="$(jq -r '.candidate_path // empty' "$receipt")"
  [ -e "$cpath" ] || cpath="$CANDIDATE_CACHE/${tool}-${version}"
  [ -e "$cpath" ] || { err "pin refused: candidate not found on disk: $cpath; toolchain.lock unchanged"; exit 1; }
  cand_now="$(candidate_digest_of "$cpath")"
  [ "$cand_now" = "$(jq -r '.candidate_digest' "$receipt")" ] || { err "pin refused: candidate digest differs from the vet receipt; toolchain.lock unchanged"; exit 1; }
  # Exact overlay binding at pin time (R2-01): version and sha256 must equal the candidate's.
  local pin_overlay_ver pin_overlay_sha pin_gate_path pin_gate_sha
  pin_overlay_ver="$(pinned_for_tool "$overlay" "$tool")"
  [ "$(first_token "$pin_overlay_ver")" = "$(first_token "$version")" ] && [ -n "$version" ] || { err "pin refused: overlay version differs from candidate version; toolchain.lock unchanged"; exit 1; }
  pin_gate_path="$(jq -r '.gate_binary_path // .candidate_binary_path // .resolved_binary_path // empty' "$receipt")"
  pin_gate_sha="$(jq -r '.gate_binary_sha256 // .candidate_binary_sha256 // .resolved_binary_sha256 // empty' "$receipt")"
  [ -n "$pin_gate_path" ] && [ -f "$pin_gate_path" ] || { err "pin refused: gate binary not found: $pin_gate_path; toolchain.lock unchanged"; exit 1; }
  [ "sha256:$(file_sha "$pin_gate_path")" = "$pin_gate_sha" ] || { err "pin refused: gate binary sha256 differs from the vet receipt; toolchain.lock unchanged"; exit 1; }
  local pin_bin_resolved; pin_bin_resolved="$(candidate_binary_path "$cpath" "$tool")"
  [ "$pin_bin_resolved" = "$(realpath "$pin_gate_path" 2>/dev/null || printf '%s' "$pin_gate_path")" ] || { err "pin refused: gate binary path differs from candidate binary; toolchain.lock unchanged"; exit 1; }
  pin_overlay_sha="$(overlay_sha_for_tool "$overlay" "$tool")"
  if ! overlay_sha_valid "$pin_overlay_sha" || [ "$pin_overlay_sha" != "$(sha_bare "$pin_gate_sha")" ]; then err "pin refused: overlay sha256 missing or differs from candidate binary sha256; toolchain.lock unchanged"; exit 1; fi
  [ "$(jq -r '.executed_version // .gate_binary_version // empty' "$receipt")" = "$version" ] || { err "pin refused: executed binary version differs from candidate version; toolchain.lock unchanged"; exit 1; }
  # Release age at pin time: unknown or too young never passes.
  local rel_date age
  rel_date="$(jq -r '.upstream_release_date // empty' "$receipt")"
  if [ -z "$rel_date" ]; then err "pin refused: release age is unknown in the receipt; toolchain.lock unchanged"; exit 1; fi
  age="$(days_between "$rel_date" "$NOW_DATE")"
  if [ -z "$age" ] || [ "$age" -lt 7 ]; then err "pin refused: release $rel_date is ${age:-unknown} day(s) old, below 7 days; toolchain.lock unchanged"; exit 1; fi
  local prev_digest="$cur_base"
  # Write only the vetted candidate version for this tool.
  local tmp; tmp="$(mktemp "${LOCK_FILE}.pin.XXXXXX")"
  if ! write_pinned_version "$LOCK_FILE" "$tool" "$version" > "$tmp"; then
    rm -f "${tmp:?}"; err "pin refused: cannot write the vetted version for $tool into toolchain.lock; unchanged"; exit 1
  fi
  cp "$tmp" "$LOCK_FILE"; rm -f "${tmp:?}"
  local new_digest; new_digest="$(lock_digest_of "$LOCK_FILE")"
  # Historical receipts: every receipt file carrying the previous digest.
  local search_dirs=() hist=()
  [ -n "$RECEIPTS_DIR" ] && search_dirs+=("$RECEIPTS_DIR")
  search_dirs+=("$(dirname "$receipt")")
  [ -d "$ROOT/receipts" ] && search_dirs+=("$ROOT/receipts")
  local d f
  for d in ${search_dirs[@]+"${search_dirs[@]}"}; do
    [ -d "$d" ] || continue
    for f in "$d"/*.json; do
      [ -f "$f" ] || continue
      [ "$f" = "$receipt" ] && continue
      if grep -qF "$prev_digest" "$f" 2>/dev/null; then hist+=("$f"); fi
    done
  done
  if [ "$JSON_MODE" -eq 1 ] || [ "$list_hist" -eq 1 ]; then
    jq -n --arg tool "$tool" --arg version "$version" --arg prev "$prev_digest" --arg new "$new_digest" \
      --argjson historical "$(printf '%s\n' ${hist[@]+"${hist[@]}"} | jq -R . | jq -s 'map(select(length>0))')" \
      '{tool:$tool,pinned_version:$version,previous_toolchain_digest:$prev,new_toolchain_digest:$new,historical_receipts:$historical}'
  else
    printf 'pinned %s %s\nnew_toolchain_digest=%s\nprevious_toolchain_digest=%s\n' "$tool" "$version" "$new_digest" "$prev_digest"
    local h; for h in ${hist[@]+"${hist[@]}"}; do printf 'historical_receipt=%s\n' "$h"; done
  fi
}

write_pinned_version() { # lock tool version -> stdout of new lock
  local lock="$1" tool="$2" version="$3" key
  case "$tool" in
    z3|cvc5)
      awk -v s="$tool" -v v="$version" '
        /^[[:space:]]*solvers[[:space:]]*=/ {
          pat="\"" s " [0-9]+\\.[0-9]+\\.[0-9]+\""
          if (match($0, pat)) { $0=substr($0,1,RSTART-1) "\"" s " " v "\"" substr($0,RSTART+RLENGTH) }
        }
        {print}' "$lock"; return 0 ;;
    bitwuzla)
      awk -v v="$version" '
        /^\[/ { in_sec = ($0 == "[bitwuzla]") }
        /^[[:space:]]*solvers[[:space:]]*=/ {
          pat="\"bitwuzla [0-9]+\\.[0-9]+\\.[0-9]+\""
          if (match($0, pat)) { $0=substr($0,1,RSTART-1) "\"bitwuzla " v "\"" substr($0,RSTART+RLENGTH) }
        }
        in_sec && /^[[:space:]]*version[[:space:]]*=/ {
          match($0, /"[^"]*"/); if (RSTART>0) { $0=substr($0,1,RSTART-1) "\"" v "\"" substr($0,RSTART+RLENGTH) }
        }
        {print}' "$lock"; return 0 ;;
    cbmc|jasmin|easycrypt|binsec|drwatt)
      local skey="version"; [ "$tool" = "drwatt" ] && skey="version_string"
      awk -v sec="[$tool]" -v target="$skey" -v v="$version" '
        /^\[/ { in_sec = ($0 == sec) }
        in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
          match($0, /"[^"]*"/); if (RSTART>0) { $0=substr($0,1,RSTART-1) "\"" v "\"" substr($0,RSTART+RLENGTH) }
        }
        {print}' "$lock"; return 0 ;;
  esac
  key="$(lock_key_for_tool "$tool")"
  awk -v target="$key" -v v="$version" '
    $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
      match($0, /"[^"]*"/)
      if (RSTART>0) { $0=substr($0,1,RSTART-1) "\"" v "\"" substr($0,RSTART+RLENGTH) }
    }
    {print}' "$lock"
}

# --- hold (UPD-009) --------------------------------------------------------------
do_hold() {
  local tool="" pinned="" upstream_v="" reason="" evidence="" recheck="" author="selune-update" list_only=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --tool) tool="$2"; shift 2 ;; --pinned-version) pinned="$2"; shift 2 ;;
      --upstream-version) upstream_v="$2"; shift 2 ;;
      --reason) reason="$2"; shift 2 ;; --evidence) evidence="$2"; shift 2 ;;
      --recheck-date) recheck="$2"; shift 2 ;; --author) author="$2"; shift 2 ;;
      --holds-file) HOLDS_FILE="$2"; shift 2 ;; --lock) LOCK_FILE="$2"; shift 2 ;;
      --upstream-file) UPSTREAM_FILE="$2"; shift 2 ;;
      --now) NOW_DATE="$2"; shift 2 ;; --list) list_only=1; shift ;;
      --json) JSON_MODE=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die2 "hold: unknown argument: $1" ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || { err "jq not found on PATH"; exit 1; }
  local lockdir; lockdir="$(cd "$(dirname "$LOCK_FILE")" && pwd)"
  [ -n "$HOLDS_FILE" ] || HOLDS_FILE="$lockdir/toolchain.holds.json"
  if [ "$list_only" -eq 1 ]; then [ -f "$HOLDS_FILE" ] && cat "$HOLDS_FILE" || echo '{"schema":"selune-update-holds/1","holds":[]}'; return 0; fi
  [ -n "$tool" ] || { err "hold refused: --tool is required"; exit 2; }
  [ -n "$pinned" ] || pinned="$(pinned_for_tool "$LOCK_FILE" "$tool" | awk '{print $1}')"
  if [ -z "$upstream_v" ]; then upstream_for_tool "$tool"; upstream_v="$UP_F_VER"; fi
  [ -n "$pinned" ] || { err "hold refused: no pinned version for $tool"; exit 1; }
  [ -n "$upstream_v" ] || { err "hold refused: no covered upstream version for $tool"; exit 1; }
  [ -n "$reason" ] || { err "hold refused: no reason given"; exit 1; }
  [ -n "$evidence" ] || { err "hold refused: no evidence reference given"; exit 1; }
  [ -n "$recheck" ] || { err "hold refused: no recheck date given"; exit 1; }
  local ev_path; ev_path="$(resolve_evidence "$evidence" "$lockdir")"
  [ -n "$ev_path" ] || { err "hold refused: evidence file not found: $evidence"; exit 1; }
  local ev_digest; ev_digest="sha256:$(file_sha "$ev_path")"
  [ -f "$HOLDS_FILE" ] || printf '{\n  "schema": "selune-update-holds/1",\n  "holds": []\n}\n' > "$HOLDS_FILE"
  local tmp; tmp="$(mktemp "${HOLDS_FILE}.tmp.XXXXXX")"
  jq --arg tool "$tool" --arg pinned "$pinned" --arg upstream "$upstream_v" --arg reason "$reason" \
     --arg ev "$evidence" --arg digest "$ev_digest" --arg record "$NOW_DATE" --arg recheck "$recheck" --arg author "$author" \
     '.schema="selune-update-holds/1" | .holds = ([.holds[]? | select(.tool != $tool)] + [{tool:$tool,pinned_version:$pinned,upstream_version:$upstream,covered_upstream_version:$upstream,reason:$reason,evidence_ref:$ev,evidence_digest:$digest,record_date:$record,recheck_date:$recheck,author:$author}])' \
     "$HOLDS_FILE" > "$tmp" && mv "$tmp" "$HOLDS_FILE"
  echo "[selune-update] hold recorded for $tool (pinned $pinned, covers upstream $upstream_v, recheck $recheck): $HOLDS_FILE"
  jq --arg t "$tool" '.holds[] | select(.tool==$t)' "$HOLDS_FILE"
}

# --- freshness (UPD-010) ---------------------------------------------------------
do_freshness() {
  local budget=30 strict_fresh=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --lock) LOCK_FILE="$2"; shift 2 ;; --holds-file) HOLDS_FILE="$2"; shift 2 ;;
      --budget-days) budget="$2"; shift 2 ;;
      --minimum-release-age-days) shift 2 ;;
      --upstream-file) UPSTREAM_FILE="$2"; shift 2 ;;
      --now) NOW_DATE="$2"; shift 2 ;; --json) JSON_MODE=1; shift ;;
      --strict) strict_fresh=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die2 "freshness: unknown argument: $1" ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || { err "jq not found on PATH"; exit 1; }
  [ -f "$LOCK_FILE" ] || { err "freshness: toolchain.lock not found: $LOCK_FILE"; exit 1; }
  local lockdir; lockdir="$(cd "$(dirname "$LOCK_FILE")" && pwd)"
  [ -n "$HOLDS_FILE" ] || HOLDS_FILE="$lockdir/toolchain.holds.json"
  local tools_json; tools_json="$(jq -n '[]')"
  local overall="passed"
  freshness_one() { # tool pinned
    local tool="$1" pinned="$2"
    upstream_for_tool "$tool"
    local verdict state lag="unknown" age="unknown" hold_live=false hold_recheck=""
    if [ -z "$pinned" ]; then state="unpinned"; verdict="unpinned";
    elif [ -z "$UP_F_VER" ] || [ "$UP_F_VER" = "-" ]; then state="unknown"; verdict="unknown";
    else
      if [ -n "$UP_F_DATE" ]; then age="$(days_between "$UP_F_DATE" "$NOW_DATE")"; lag="$age"; fi
      # Liveness: recheck, pinned, covered upstream, evidence digest.
      if [ -f "$HOLDS_FILE" ]; then
        local h; h="$(jq -c --arg t "$tool" '[.holds[]? | select(.tool==$t)][0] // empty' "$HOLDS_FILE" 2>/dev/null || true)"
        if [ -n "$h" ]; then
          hold_recheck="$(jq -r '.recheck_date // empty' <<<"$h")"
          local h_pinned h_up h_digest h_ev ev_path ev_now=""
          h_pinned="$(jq -r '.pinned_version // empty' <<<"$h")"
          h_up="$(jq -r '.covered_upstream_version // .upstream_version // empty' <<<"$h")"
          h_digest="$(jq -r '.evidence_digest // empty' <<<"$h")"
          h_ev="$(jq -r '.evidence_ref // empty' <<<"$h")"
          ev_path="$(resolve_evidence "$h_ev" "$lockdir")"
          [ -n "$ev_path" ] && ev_now="sha256:$(file_sha "$ev_path")"
          if [ -n "$hold_recheck" ] && [ "$(days_between "$NOW_DATE" "$hold_recheck")" != "" ] && [ "$(days_between "$NOW_DATE" "$hold_recheck")" -ge 0 ] \
             && [ "$h_pinned" = "$(printf '%s' "$pinned" | awk '{print $1}')" ] \
             && [ "$h_up" = "$UP_F_VER" ] && [ -n "$ev_now" ] && [ "$ev_now" = "$h_digest" ]; then
            hold_live=true
          fi
        fi
      fi
      if [ "$pinned" = "$UP_F_VER" ]; then state="current"; verdict="passed";
      elif [ "$age" != "unknown" ] && [ "$age" -lt 7 ]; then state="behind"; verdict="unknown";
      elif [ "$age" != "unknown" ] && [ "$age" -gt "$budget" ]; then
        state="behind"
        if [ "$hold_live" = "true" ]; then verdict="held"; else verdict="failed"; fi
      elif [ "$age" = "unknown" ]; then state="behind"; verdict="unknown";
      else state="behind"; verdict="passed"; fi
    fi
    # Unpinned tools are reported, never passed, but the 30-day budget binds
    # pinned tools only; an unknown upstream for a pinned tool is never a pass.
    case "$verdict" in failed) overall="failed" ;; unknown) [ "$overall" = "passed" ] && overall="unknown" ;; esac
    tools_json="$(jq --arg tool "$tool" --arg pinned "${pinned:--}" --arg upstream "${UP_F_VER:--}" \
      --arg date "${UP_F_DATE:--}" --arg lag "$lag" --arg age "$age" --arg state "$state" --arg verdict "$verdict" \
      --argjson hold_live "$hold_live" --arg recheck "$hold_recheck" --argjson budget "$budget" \
      '. + [{tool:$tool,pinned:$pinned,upstream:$upstream,upstream_release_date:$date,release_age_days:(if $age=="unknown" then "unknown" else ($age|tonumber) end),lag_days:(if $lag=="unknown" then "unknown" else ($lag|tonumber) end),budget_days:$budget,state:$state,hold_live:$hold_live,hold_recheck_date:(if $recheck=="" then null else $recheck end),verdict:$verdict}]' <<<"$tools_json")"
    if [ "$JSON_MODE" -ne 1 ]; then
      printf '%-14s pinned=%-24s upstream=%-24s date=%-10s lag=%-8s state=%-9s hold_live=%s verdict=%s\n' "$tool" "${pinned:--}" "${UP_F_VER:--}" "${UP_F_DATE:--}" "$lag" "$state" "$hold_live" "$verdict"
    fi
    if [ "$verdict" = "failed" ]; then
      echo "[selune-update] freshness FAIL: $tool lags upstream $UP_F_VER (released ${UP_F_DATE:-unknown}) by $lag day(s), budget $budget day(s), no live hold" >&2
    fi
  }
  freshness_one moon "$(pinned_for_tool "$LOCK_FILE" moon | awk '{print $1}')"
  freshness_one moonc "$(pinned_for_tool "$LOCK_FILE" moonc | awk '{print $1}')"
  freshness_one lean "$(pinned_for_tool "$LOCK_FILE" lean)"
  freshness_one z3 "$(pinned_for_tool "$LOCK_FILE" z3)"
  freshness_one cvc5 "$(pinned_for_tool "$LOCK_FILE" cvc5)"
  freshness_one tree-sitter "$(pinned_for_tool "$LOCK_FILE" tree-sitter)"
  freshness_one graphify "$(pinned_for_tool "$LOCK_FILE" graphify)"
  freshness_one quint "$(pinned_for_tool "$LOCK_FILE" quint)"
  freshness_one bubblewrap "$(pinned_for_tool "$LOCK_FILE" bubblewrap)"
  freshness_one node "$(pinned_for_tool "$LOCK_FILE" node)"
  freshness_one why3 "$(pinned_for_tool "$LOCK_FILE" why3)"
  freshness_one cbmc "$(pinned_for_tool "$LOCK_FILE" cbmc)"
  freshness_one bitwuzla "$(pinned_for_tool "$LOCK_FILE" bitwuzla)"
  freshness_one jasmin "$(pinned_for_tool "$LOCK_FILE" jasmin)"
  freshness_one easycrypt "$(pinned_for_tool "$LOCK_FILE" easycrypt)"
  freshness_one binsec "$(pinned_for_tool "$LOCK_FILE" binsec)"
  freshness_one drwatt "$(pinned_for_tool "$LOCK_FILE" drwatt)"
  if [ "$JSON_MODE" -eq 1 ]; then
    jq -n --arg schema "selune-update-freshness/1" --arg date "$NOW_DATE" --argjson budget "$budget" --arg result "$overall" --argjson tools "$tools_json" \
      '{schema:$schema,date:$date,budget_days:$budget,result:$result,tools:$tools}'
  fi
  # Lead 2026-12-11 14:33 (provisional, pending owner): unknown is reported
  # and listed by hygiene, but fails only under --strict (release audit).
  # A lag failure (failed) fails in both modes.
  if [ "$overall" = "failed" ]; then return 1; fi
  if [ "$overall" = "unknown" ] && [ "$strict_fresh" -eq 1 ]; then return 1; fi
  return 0
}

case "$SUBCOMMAND" in
  candidate) do_candidate "$@"; exit $? ;;
  vet) do_vet "$@"; exit $? ;;
  validate-receipt)
    receipt_arg=""; overlay_arg=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --receipt) receipt_arg="$2"; shift 2 ;; --overlay-lock) overlay_arg="$2"; shift 2 ;;
        --lock) LOCK_FILE="$2"; shift 2 ;; *) die2 "validate-receipt: unknown argument: $1" ;;
      esac
    done
    [ -n "$receipt_arg" ] || die2 "validate-receipt: --receipt is required"
    validate_receipt "$receipt_arg" "$overlay_arg"; exit $? ;;
  pin) do_pin "$@"; exit $? ;;
  hold) do_hold "$@"; exit $? ;;
  freshness) do_freshness "$@"; exit $? ;;
esac

# --- scan-only argument parsing (UPD-001, UPD-002) -----------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON_MODE=1; shift ;;
    --include-unpinned) INCLUDE_UNPINNED=1; shift ;;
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

# UPD-002: separate lockfiles are unpinned with their source path, never current.
if [ "$INCLUDE_UNPINNED" -eq 1 ]; then
  for lf in spec/lake-manifest.json formal/ecdsa_ref/lake-manifest.json formal/ecdsa_ref/flake.lock flake.lock bindings/rust/Cargo.lock package-lock.json site/package-lock.json tools/jenevelle-v5-qa/package-lock.json tools/jenevelle-v4-blender/export/package-lock.json .github/workflows; do
    if [ -e "$ROOT/$lf" ]; then
      ROWS_JSON+=("{\"tool\":\"lockfile:$(json_escape "$lf")\",\"pinned\":\"-\",\"installed\":\"-\",\"upstream\":\"-\",\"upstream_date\":\"-\",\"upstream_date_source\":\"-\",\"order\":\"not-applicable\",\"pin_enforced\":\"separate lockfile: $lf\",\"source\":\"$(json_escape "$lf")\",\"state\":\"unpinned\"}")
      ROWS_TEXT+=("$(printf '%-14s | %-34s | %-24s | %-24s | %-10s | %-52s | %s' "lockfile:$lf" "-" "-" "-" "-" "separate lockfile: $lf" "unpinned")")
    fi
  done
fi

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
