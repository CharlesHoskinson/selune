#!/usr/bin/env bash
set -euo pipefail

# Negative-control self-test for the helpers in proofs/jasmin/lib.sh.
# Needs no Jasmin or EasyCrypt install. Usage: ./proofs/jasmin/selftest.sh

export LC_ALL=C
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=proofs/jasmin/lib.sh
source "$SCRIPT_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "PASS [selftest] $1"; }
bad() { echo "FAIL [selftest] $1" >&2; fails=$((fails + 1)); }
expect_rc() {
  local want="$1" label="$2" rc=0
  shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq "$want" ]]; then ok "$label"; else bad "$label (exit $rc, want $want)"; fi
}

# 1. Pinned toolchain: no floating nixpkgs references in the scripts.
if grep -n 'nixpkgs#' "$SCRIPT_DIR/check.sh" "$SCRIPT_DIR/extract.sh" >/dev/null; then
  bad "check.sh/extract.sh use a floating nixpkgs# reference"
else
  ok "no floating nixpkgs# reference in check.sh/extract.sh"
fi
if [[ "$JASMIN_NIXPKGS" =~ ^github:NixOS/nixpkgs/[0-9a-f]{40}\?narHash=sha256- ]]; then
  ok "JASMIN_NIXPKGS pins a rev and narHash"
else
  bad "JASMIN_NIXPKGS is not pinned: $JASMIN_NIXPKGS"
fi

# 2. Warning scan on a completed log: a warning followed by more than a
#    pipe buffer of output must still be found.
{ echo "[warning] something"; head -c 4000000 /dev/zero | tr '\0' 'x'; echo; } > "$T/warn.log"
{ head -c 4000000 /dev/zero | tr '\0' 'x'; echo; echo "done"; } > "$T/clean.log"
expect_rc 1 "early warning before 4 MB of output is detected" scan_ec_log "$T/warn.log"
expect_rc 0 "clean 4 MB log passes" scan_ec_log "$T/clean.log"
expect_rc 2 "unreadable log is an error" scan_ec_log "$T/missing.log"

# 3. Stdlib theory set: exact equality, no duplicates, digests checked.
mkdir -p "$T/eclib"
for f in AES JArray JMemory JWord; do echo "theory $f" > "$T/eclib/$f.ec"; done
mk_manifest() {
  { echo "SHA-256 checksums (Jasmin EasyCrypt stdlib *.ec):"
    (cd "$T/eclib" && sha256sum "$@")
    echo ""
  } > "$T/MANIFEST.txt"
}
mk_manifest AES.ec JArray.ec JMemory.ec JWord.ec
expect_rc 0 "matching stdlib set passes" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
mk_manifest AES.ec JArray.ec JWord.ec
expect_rc 1 "stdlib file missing from MANIFEST is rejected" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
mk_manifest AES.ec JArray.ec JMemory.ec JWord.ec JWord.ec
expect_rc 1 "duplicate stdlib row is rejected" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
mk_manifest AES.ec JArray.ec JMemory.ec JWord.ec
mv "$T/eclib/JMemory.ec" "$T/JMemory.ec.away"
expect_rc 1 "stdlib file missing from library is rejected" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
mv "$T/JMemory.ec.away" "$T/eclib/JMemory.ec"
echo "changed" >> "$T/eclib/JWord.ec"
expect_rc 1 "stdlib digest drift is rejected" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"

# 4. Tool versions against the MANIFEST block, with stub tools on PATH.
mkdir -p "$T/bin"
stub() { printf '#!/usr/bin/env bash\nprintf "%%s\\n" %q\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
stub jasminc "Jasmin Compiler 2026.09.0"
stub jasmin2ec "Jasmin Compiler 2026.09.0"
stub easycrypt "git-hash: 2026.10"
stub z3 "Z3 version 5.4.1 - 64 bit"
stub cvc5 "cvc5 1.4.2"
cat > "$T/TOOLS.txt" <<'EOF'
Tool versions:
  jasminc:   Jasmin Compiler 2026.09.0
  jasmin2ec: Jasmin Compiler 2026.09.0
  easycrypt: 2026.10
  z3:        Z3 version 5.4.1 - 64 bit
  cvc5:      cvc5 1.4.2

EOF
PATH="$T/bin:$PATH" expect_rc 0 "pinned tool versions pass" check_tool_versions "$T/TOOLS.txt"
stub z3 "Z3 version 5.3.3 - 64 bit"
PATH="$T/bin:$PATH" expect_rc 1 "drifted z3 version is rejected" check_tool_versions "$T/TOOLS.txt"
stub z3 "Z3 version 5.4.1 - 64 bit"
grep -v 'cvc5:' "$T/TOOLS.txt" > "$T/TOOLS2.txt"
PATH="$T/bin:$PATH" expect_rc 1 "missing MANIFEST version entry is rejected" check_tool_versions "$T/TOOLS2.txt"

# 5. Admit audit: admitted outside comments fails, inside comments passes.
printf 'lemma foo : true.\nproof. admitted.\n' > "$T/admitted.ec"
printf 'lemma foo : true.\nproof. (* admitted *) trivial. qed.\n' > "$T/commented.ec"
expect_rc 1 "admitted outside a comment is rejected" audit_proofs "foo" "$T/admitted.ec"
expect_rc 0 "admitted inside a comment is ignored" audit_proofs "foo" "$T/commented.ec"
expect_rc 1 "missing expected lemma is rejected" audit_proofs "foo bar" "$T/commented.ec"

# 6. Private why3 configuration: Z3 and CVC5 registered once each, at the
#    binaries on PATH (stubs from step 4).
mk_why3() {
  { echo "[main]"; echo "magic = 14"; echo ""
    while [[ $# -gt 0 ]]; do
      printf '[partial_prover]\nname = "%s"\npath = "%s"\nversion = ""\n\n' "$1" "$2"
      shift 2
    done
  } > "$T/why3.conf"
}
mk_why3 Z3 "$T/bin/z3" CVC5 "$T/bin/cvc5" Yices /usr/bin/yices
PATH="$T/bin:$PATH" expect_rc 0 "why3.conf with pinned Z3 and CVC5 passes" check_why3_conf "$T/why3.conf"
mk_why3 Z3 /usr/bin/z3 CVC5 "$T/bin/cvc5"
PATH="$T/bin:$PATH" expect_rc 1 "why3.conf with Z3 at an unpinned path is rejected" check_why3_conf "$T/why3.conf"
mk_why3 Z3 "$T/bin/z3"
PATH="$T/bin:$PATH" expect_rc 1 "why3.conf without CVC5 is rejected" check_why3_conf "$T/why3.conf"
mk_why3 Z3 "$T/bin/z3" Z3 /usr/bin/z3 CVC5 "$T/bin/cvc5"
PATH="$T/bin:$PATH" expect_rc 1 "why3.conf with Z3 registered twice is rejected" check_why3_conf "$T/why3.conf"
expect_rc 1 "missing why3.conf is rejected" check_why3_conf "$T/none.conf"

# 7. Stdlib digest pass reads the manifest once: a manifest whose rows are
#    present on the first read and gone on a later read must not pass.
echo "theory JWord" > "$T/eclib/JWord.ec"
mk_manifest AES.ec JArray.ec JMemory.ec JWord.ec
expect_rc 0 "restored stdlib set passes" check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
two_read_stdlib() (
  local calls="$T/rows_calls"
  : > "$calls"
  manifest_stdlib_rows() {
    echo x >> "$calls"
    if [[ "$(wc -l < "$calls")" -eq 1 ]]; then
      local f
      for f in AES.ec JArray.ec JMemory.ec JWord.ec; do
        printf '%s\t%s\n' 0000000000000000000000000000000000000000000000000000000000000000 "$f"
      done
    fi
  }
  check_stdlib_set "$T/MANIFEST.txt" "$T/eclib"
)
expect_rc 1 "wrong digests on first read and EOF on second read are rejected" two_read_stdlib

# 8. Warning scan: a log that cannot be read (here a directory) is an error,
#    not a clean log.
mkdir -p "$T/dirlog"
expect_rc 2 "unreadable log (directory) is an error" scan_ec_log "$T/dirlog"

# 9. extract.sh checks tool versions before its first compiler run.
ver_line="$(grep -n 'check_tool_versions' "$SCRIPT_DIR/extract.sh" | head -n 1 | cut -d: -f1 || true)"
cc_line="$(grep -nE '^[[:space:]]*(if ! )?(jasminc|jasmin2ec|easycrypt) ' "$SCRIPT_DIR/extract.sh" | head -n 1 | cut -d: -f1 || true)"
if [[ -n "$ver_line" && -n "$cc_line" && "$ver_line" -lt "$cc_line" ]]; then
  ok "extract.sh checks tool versions (line $ver_line) before the first compiler run (line $cc_line)"
else
  bad "extract.sh does not check tool versions before the first compiler run (check=${ver_line:-none}, compiler=${cc_line:-none})"
fi

if [[ "$fails" -ne 0 ]]; then
  echo "FAIL [selftest] $fails check(s) failed" >&2
  exit 1
fi
echo "PASS [selftest] all proofs/jasmin helper checks"
