# Shared helpers for proofs/jasmin/check.sh, extract.sh and selftest.sh.
# Source this file; it defines variables and functions only.

# Pinned nixpkgs for the proof toolchain (jasmin-compiler 2026.09.0,
# easycrypt 2026.10, z3 5.4.1, cvc5 1.4.2). The rev and narHash make the
# package set immutable. Change it only together with MANIFEST.txt.
JASMIN_NIXPKGS='github:NixOS/nixpkgs/9215894a320ddc5c43b6bae70a5aee66b7fe061a?narHash=sha256-rBwpUr767wnbGsb/7X%2BEfDzkbY//HPduw1gSK2M5jGI%3D'

# Print the version string of one tool, in the form MANIFEST.txt records.
tool_version() {
  case "$1" in
    jasminc) jasminc -version ;;
    jasmin2ec) jasmin2ec --version ;;
    easycrypt) easycrypt config 2>&1 | sed -n 's/^git-hash: //p' || true ;;
    z3) z3 --version 2>&1 | head -n 1 || true ;;
    cvc5) cvc5 --version 2>&1 | head -n 1 || true ;;
    *) echo "ERROR: unknown tool $1" >&2; return 1 ;;
  esac
}

JASMIN_TOOLS=(jasminc jasmin2ec easycrypt z3 cvc5)

# Compare the active tool versions with the "Tool versions:" block of a
# manifest. Return 1 on a missing entry or a mismatch.
check_tool_versions() {
  local manifest="$1" tool want got bad=0
  for tool in "${JASMIN_TOOLS[@]}"; do
    want="$(awk -v t="$tool:" '
      /^Tool versions:/ { in_sec = 1; next }
      in_sec && /^$/ { in_sec = 0 }
      in_sec && $1 == t { sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, ""); print; exit }
    ' "$manifest")"
    got="$(tool_version "$tool")"
    if [[ -z "$want" ]]; then
      echo "ERROR: MANIFEST.txt has no version entry for $tool" >&2
      bad=1
    elif [[ "$got" != "$want" ]]; then
      echo "ERROR: $tool version mismatch (got '$got', MANIFEST.txt pins '$want')" >&2
      bad=1
    fi
  done
  return "$bad"
}

# Print "sha<TAB>name" rows of the Jasmin stdlib section of a manifest.
manifest_stdlib_rows() {
  awk '
    /^SHA-256 checksums [(]Jasmin EasyCrypt stdlib/ { in_sec = 1; next }
    in_sec && /^$/ { in_sec = 0; next }
    in_sec && NF == 2 { printf "%s\t%s\n", $1, $2 }
  ' "$1"
}

# Require that the stdlib rows of a manifest name exactly the *.ec files in
# the library directory, with no duplicate rows, and that each digest matches.
# Print the number of checked files on success; return 1 on any failure.
check_stdlib_set() {
  local manifest="$1" eclib="$2" rows want_names have_names dups want_sha ec_name got_sha n=0 n_rows
  # Read the manifest once; every later step uses these rows.
  rows="$(manifest_stdlib_rows "$manifest")" || {
    echo "ERROR: cannot read Jasmin stdlib rows from $manifest" >&2
    return 1
  }
  if [[ -z "$rows" ]]; then
    echo "ERROR: no Jasmin stdlib checksums in MANIFEST.txt" >&2
    return 1
  fi
  n_rows="$(printf '%s\n' "$rows" | wc -l)"
  want_names="$(printf '%s\n' "$rows" | cut -f2 | LC_ALL=C sort)"
  dups="$(printf '%s\n' "$want_names" | uniq -d)"
  if [[ -n "$dups" ]]; then
    echo "ERROR: duplicate Jasmin stdlib rows in MANIFEST.txt: $(echo $dups)" >&2
    return 1
  fi
  have_names="$(cd "$eclib" && for f in *.ec; do [[ -e "$f" ]] && printf '%s\n' "$f"; done | LC_ALL=C sort)"
  if [[ "$want_names" != "$have_names" ]]; then
    echo "ERROR: Jasmin stdlib file set in $eclib differs from MANIFEST.txt:" >&2
    diff <(printf '%s\n' "$want_names") <(printf '%s\n' "$have_names") >&2 || true
    return 1
  fi
  while IFS=$'\t' read -r want_sha ec_name; do
    got_sha="$(sha256sum < "$eclib/$ec_name")" || {
      echo "ERROR: cannot hash Jasmin stdlib file $eclib/$ec_name" >&2
      return 1
    }
    got_sha="${got_sha%% *}"
    if [[ "$got_sha" != "$want_sha" ]]; then
      echo "ERROR: Jasmin stdlib $ec_name sha256 mismatch ($got_sha != $want_sha)" >&2
      return 1
    fi
    n=$((n + 1))
  done <<< "$rows"
  if [[ "$n" -ne "$n_rows" ]]; then
    echo "ERROR: checked $n Jasmin stdlib digests, MANIFEST.txt lists $n_rows" >&2
    return 1
  fi
  printf '%s\n' "$n"
}

# Print "name<TAB>path" for each prover section of a why3.conf file.
why3_conf_provers() {
  awk '
    function flush() { if (sec && name != "") printf "%s\t%s\n", name, path }
    /^\[/ { flush(); sec = ($0 ~ /^\[(partial_)?prover\]/); name = ""; path = ""; next }
    sec && /^name[[:space:]]*=/ { v = $0; sub(/^[^=]*=[[:space:]]*"/, "", v); sub(/"[[:space:]]*$/, "", v); name = v }
    sec && /^path[[:space:]]*=/ { v = $0; sub(/^[^=]*=[[:space:]]*"/, "", v); sub(/"[[:space:]]*$/, "", v); path = v }
    END { flush() }
  ' "$1"
}

# Require that a why3.conf registers Z3 and CVC5 exactly once each, at the
# binaries that z3 and cvc5 on PATH resolve to (check_tool_versions has
# already matched those binaries against MANIFEST.txt). why3 does not know
# the version strings of Z3 5.4.1 and CVC5 1.4.2 (CVC5 is recorded with an
# empty version), so the registered binary path is the binding check.
check_why3_conf() {
  local conf="$1" prover bin want got n bad=0
  [[ -s "$conf" ]] || { echo "ERROR: why3 configuration $conf is missing or empty" >&2; return 1; }
  for prover in Z3 CVC5; do
    case "$prover" in Z3) bin=z3 ;; CVC5) bin=cvc5 ;; esac
    want="$(readlink -f "$(command -v "$bin")")"
    n="$(why3_conf_provers "$conf" | awk -F '\t' -v p="$prover" '$1 == p' | wc -l)"
    got="$(why3_conf_provers "$conf" | awk -F '\t' -v p="$prover" '$1 == p { print $2; exit }')"
    if [[ "$n" -ne 1 ]]; then
      echo "ERROR: why3 configuration registers $prover $n times (want 1)" >&2
      bad=1
    elif [[ -z "$got" || "$(readlink -f "$got")" != "$want" ]]; then
      echo "ERROR: why3 registers $prover at '$got', not the pinned $bin '$want'" >&2
      bad=1
    fi
  done
  return "$bad"
}

# Write a private why3 configuration under DIR (used as XDG_CONFIG_HOME for
# every EasyCrypt run) with the active, version-checked easycrypt, then
# check it. Never reads or writes the user's own configuration.
setup_why3_config() {
  local dir="$1"
  mkdir -p "$dir"
  if ! XDG_CONFIG_HOME="$dir" easycrypt why3config >"$dir/why3config.log" 2>&1; then
    cat "$dir/why3config.log" >&2
    echo "ERROR: easycrypt why3config failed" >&2
    return 1
  fi
  check_why3_conf "$dir/easycrypt/why3.conf"
}

# Scan a completed EasyCrypt log file for warnings.
# Return 0 when the log is clean, 1 when it holds a warning, 2 on a read error.
scan_ec_log() {
  local log="$1" rc=0
  [[ -f "$log" && -r "$log" ]] || { echo "ERROR: cannot read EasyCrypt log $log" >&2; return 2; }
  # grep reads the file itself (no pipe): exit 0 is a match, 1 is no match,
  # and anything else is a read error. A carriage return counts as
  # [[:space:]], so progress lines need no translation.
  grep -qiE '(^|[[:space:]]|\[)warning\b' "$log" || rc=$?
  case "$rc" in
    0) return 1 ;;
    1) return 0 ;;
    *) echo "ERROR: warning scan of $log failed (exit $rc)" >&2; return 2 ;;
  esac
}

# Audit proof files: fail on admit/admitted/axiom/abort/pragma outside
# comments, on unclosed comments, and on a missing expected lemma.
audit_proofs() {
  local expected="$1"
  shift
  awk -v expected_str="$expected" '
BEGIN {
  depth = 0
  hits = 0
  cur_file = ""
  n_exp = split(expected_str, exp_arr, /[[:space:]]+/)
}
FNR == 1 {
  if (cur_file != "" && depth != 0) {
    printf "FAIL [audit] %s: unclosed EasyCrypt comment (depth=%d)\n", cur_file, depth > "/dev/stderr"
    hits++
  }
  depth = 0
  cur_file = FILENAME
}
{
  line = $0
  n = length(line)
  cleaned = ""
  i = 1
  while (i <= n) {
    two = (i < n) ? substr(line, i, 2) : ""
    if (two == "(*") {
      depth++
      cleaned = cleaned " "
      i += 2
    } else if (depth > 0 && two == "*)") {
      depth--
      cleaned = cleaned " "
      i += 2
    } else if (depth > 0) {
      i += 1
    } else {
      cleaned = cleaned substr(line, i, 1)
      i += 1
    }
  }
  if (cleaned ~ /(^|[^A-Za-z0-9_])(admit|admitted|axiom|abort|pragma)([^A-Za-z0-9_]|$)/) {
    printf "FAIL [audit] %s:%d: %s\n", FILENAME, FNR, line > "/dev/stderr"
    hits++
  }
  if (cleaned ~ /^[[:space:]]*lemma[[:space:]]+[A-Za-z0-9_]+/) {
    tmp = cleaned
    sub(/^[[:space:]]*lemma[[:space:]]+/, "", tmp)
    sub(/[^A-Za-z0-9_].*$/, "", tmp)
    seen_lemma[tmp] = 1
  }
}
END {
  if (cur_file != "" && depth != 0) {
    printf "FAIL [audit] %s: unclosed EasyCrypt comment (depth=%d)\n", cur_file, depth > "/dev/stderr"
    hits++
  }
  for (k = 1; k <= n_exp; k++) {
    lname = exp_arr[k]
    if (lname != "" && !(lname in seen_lemma)) {
      printf "FAIL [audit] missing expected lemma: %s\n", lname > "/dev/stderr"
      hits++
    }
  }
  if (hits > 0) {
    exit 1
  }
}
' "$@"
}
