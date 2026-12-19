#!/usr/bin/env bash
# Silverfire T10 Q12-01..Q12-03 FFI Foreign-Contract Manifest & Artifact Verifier (W2-05)
# Zero Python: pure bash + jq + sha256sum + awk.
# Verifies every declared boundary in libs/crypto_jasmin/ffi_contracts.json
# against the ACTUAL extracted x86-64 Jasmin export parameter layout, ABI types,
# return type, and body memory-write footprint in libs/crypto_jasmin/jazz/x86_64/*.jazz,
# canonical contract_digest parity, provisional initial status, and optional mars1
# static manifest inspection (keeping real EasyCrypt proof credit NEEDS-RUN when
# EasyCrypt/jasminc 2026.09.1 tools are unpinned per GAMEPLAN.md:335).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CJ_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${CJ_ROOT}/../.." && pwd)"
MANIFEST="${CJ_ROOT}/ffi_contracts.json"
MARS1_BIN=""

while [ $# -gt 0 ]; do
    case "$1" in
        --manifest)
            MANIFEST="$2"
            shift 2
            ;;
        --mars1)
            MARS1_BIN="$2"
            shift 2
            ;;
        -h|--help)
            echo "Usage: verify_ffi_contracts.sh [--manifest <path>] [--mars1 <mars1-bin>]" >&2
            exit 0
            ;;
        *)
            echo "FAIL: unknown argument '$1'" >&2
            exit 2
            ;;
    esac
done

for cmd in jq sha256sum grep awk; do
    command -v "$cmd" >/dev/null 2>&1 || {
        echo "FAIL: required command '$cmd' not found" >&2
        exit 1
    }
done

test -s "$MANIFEST" || {
    echo "FAIL: missing FFI contracts manifest: $MANIFEST" >&2
    exit 1
}
jq empty "$MANIFEST" >/dev/null 2>&1 || {
    echo "FAIL: invalid JSON in $MANIFEST" >&2
    exit 1
}

schema="$(jq -r '.schema' "$MANIFEST")"
target_arch="$(jq -r '.target_arch' "$MANIFEST")"
jasminc_ver="$(jq -r '.required_jasminc_version' "$MANIFEST")"
count="$(jq -r '.boundaries | length' "$MANIFEST")"

test "$schema" = "silverfire-ffi-contracts/1" || {
    echo "FAIL: expected schema silverfire-ffi-contracts/1, got $schema" >&2
    exit 1
}
test "$target_arch" = "x86-64" || {
    echo "FAIL: expected target_arch x86-64, got $target_arch" >&2
    exit 1
}
test "$jasminc_ver" = "2026.09.1" || {
    echo "FAIL: expected required_jasminc_version 2026.09.1, got $jasminc_ver" >&2
    exit 1
}
test "$count" -ge 1 || {
    echo "FAIL: manifest has zero FFI boundaries (zero bindings rejected)" >&2
    exit 1
}

len_pref() {
    local s="$1"
    local n
    n="$(printf '%s' "$s" | wc -c | tr -d ' ')"
    printf '%s:%s\n' "$n" "$s"
}

# Extract actual Jasmin export parameter layout, ABI register types, return kind,
# and body memory-write parameter targets, then compare against manifest contract.
verify_jasmin_symbol_contract() {
    local cname="$1"
    local sym="$2"
    local jfile="$3"
    local abi="$4"
    local rep="$5"
    local mem="$6"
    local res="$7"

    awk -v cname="$cname" -v sym="$sym" -v abi="$abi" -v rep="$rep" -v mem="$mem" -v res="$res" '
    function trim(s) { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s); return s }
    BEGIN {
        found = 0; in_hdr = 0; in_body = 0; depth = 0; hdr = ""
        # Expected parameter names from representation_layout: "p1:...;p2:..."
        n_exp = split(rep, rep_parts, ";")
        exp_count = 0
        for (i = 1; i <= n_exp; i++) {
            p = trim(rep_parts[i])
            if (p == "") continue
            cpos = index(p, ":")
            if (cpos <= 1) { print "FAIL: " cname " malformed representation_layout entry: " p > "/dev/stderr"; exit 1 }
            exp_count++
            exp_names[exp_count] = trim(substr(p, 1, cpos - 1))
        }
        if (exp_count == 0) { print "FAIL: " cname " has zero contract params" > "/dev/stderr"; exit 1 }

        # Expected write params from memory_footprint: "...write:p1[...],p2[...];..."
        n_m = split(mem, mem_parts, ";")
        for (i = 1; i <= n_m; i++) {
            seg = trim(mem_parts[i])
            if (index(seg, "write:") == 1) {
                wbody = trim(substr(seg, 7))
                if (wbody != "" && wbody != "none") {
                    n_w = split(wbody, witems, ",")
                    for (j = 1; j <= n_w; j++) {
                        wi = trim(witems[j])
                        bpos = index(wi, "[")
                        if (bpos > 1) wi = trim(substr(wi, 1, bpos - 1))
                        if (wi != "" && wi != "none") allowed_write[wi] = 1
                    }
                }
            }
        }

        # Expected return kind from result_contract: "return:void" / "return:u64"
        exp_ret = ""
        rpos = index(res, "return:")
        if (rpos > 0) {
            rtail = trim(substr(res, rpos + 7))
            match(rtail, /^[A-Za-z0-9_]+/)
            if (RLENGTH > 0) exp_ret = tolower(substr(rtail, RSTART, RLENGTH))
        }
    }
    {
        line = $0
        sub(/\/\/.*/, "", line)
        if (!found && line ~ ("^export fn " sym "\\(")) {
            found = 1; in_hdr = 1; hdr = trim(line)
        } else if (in_hdr) {
            hdr = hdr " " trim(line)
        }
        if (in_hdr && index(line, "{") > 0) {
            in_hdr = 0; in_body = 1
        }
        if (in_body) {
            n_ch = length(line)
            for (ci = 1; ci <= n_ch; ci++) {
                ch = substr(line, ci, 1)
                if (ch == "{") depth++
                else if (ch == "}") depth--
            }
            # Inspect LHS memory writes `[param + ...] = ...`
            n_st = split(line, stmts, ";")
            for (si = 1; si <= n_st; si++) {
                st = trim(stmts[si])
                if (substr(st, 1, 1) == "[") {
                    cb = index(st, "]")
                    if (cb > 2) {
                        rhs = trim(substr(st, cb + 1))
                        if (substr(rhs, 1, 1) == "=" && substr(rhs, 1, 2) != "==") {
                            addr = trim(substr(st, 2, cb - 2))
                            match(addr, /^[A-Za-z0-9_]+/)
                            if (RLENGTH > 0) {
                                ident = substr(addr, RSTART, RLENGTH)
                                body_writes[ident] = 1
                            }
                        }
                    }
                }
            }
            if (depth <= 0) { in_body = 0 }
        }
    }
    END {
        if (!found) {
            print "FAIL: " cname " symbol " sym " not exported in " FILENAME > "/dev/stderr"
            exit 1
        }
        op = index(hdr, "("); cp = index(hdr, ")")
        if (op <= 0 || cp <= op) {
            print "FAIL: " cname " cannot parse Jasmin header: " hdr > "/dev/stderr"
            exit 1
        }
        pstr = trim(substr(hdr, op + 1, cp - op - 1))
        n_act = split(pstr, act_parts, ",")
        if (n_act != exp_count) {
            print "FAIL: " cname " param count mismatch (jazz=" n_act " contract=" exp_count ")" > "/dev/stderr"
            exit 1
        }
        if (tolower(abi) ~ /sysv/ && n_act > 6) {
            print "FAIL: " cname " exceeds 6 x86-64 SysV register args (" n_act ")" > "/dev/stderr"
            exit 1
        }
        for (i = 1; i <= n_act; i++) {
            pe = trim(act_parts[i])
            n_tok = split(pe, toks, /[ \t]+/)
            aname = toks[n_tok]
            atype = trim(substr(pe, 1, length(pe) - length(aname)))
            if (aname != exp_names[i]) {
                print "FAIL: " cname " param #" i " name mismatch (jazz=" aname " contract=" exp_names[i] ")" > "/dev/stderr"
                exit 1
            }
            if (index(atype, "u64") == 0) {
                print "FAIL: " cname " param " aname " non-u64 ABI type: " atype > "/dev/stderr"
                exit 1
            }
            act_param_set[aname] = 1
        }
        # Verify return type
        tail = substr(hdr, cp + 1)
        sub(/\{.*/, "", tail)
        act_ret = "void"
        apos = index(tail, "->")
        if (apos > 0) {
            rt = trim(substr(tail, apos + 2))
            if (index(rt, "u64") > 0) act_ret = "u64"
            else if (index(rt, "u32") > 0 || index(rt, "i32") > 0) act_ret = "i32"
            else act_ret = rt
        }
        if (exp_ret != "" && act_ret != exp_ret) {
            print "FAIL: " cname " return type mismatch (jazz=" act_ret " contract=" exp_ret ")" > "/dev/stderr"
            exit 1
        }
        # Verify memory writes stay strictly inside allowed write footprint
        for (w in body_writes) {
            if ((w in act_param_set) && !(w in allowed_write)) {
                print "FAIL: " cname " writes undeclared param " w " violating memory_footprint=" mem > "/dev/stderr"
                exit 1
            }
        }
    }
    ' "$jfile"
}

checked=0
while IFS=$'\t' read -r cname sym jsrc barch abi rep alias_d mem res cdig status is_rel; do
    test -n "$cname" && test -n "$sym" && test -n "$jsrc" || {
        echo "FAIL: empty contract metadata entry" >&2
        exit 1
    }
    test "$barch" = "x86-64" || {
        echo "FAIL: boundary $cname target_arch must be x86-64 (got $barch)" >&2
        exit 1
    }
    test "$status" = "provisional-given" || {
        echo "FAIL: static boundary $cname must start provisional-given (got $status)" >&2
        exit 1
    }
    test "$is_rel" = "false" || {
        echo "FAIL: static boundary $cname must have is_release_obligation=false before EasyCrypt discharge" >&2
        exit 1
    }
    test -n "$abi" && test -n "$rep" && test -n "$alias_d" && test -n "$mem" && test -n "$res" || {
        echo "FAIL: boundary $cname has empty contract field(s)" >&2
        exit 1
    }
    full_jsrc="${REPO_ROOT}/${jsrc}"
    test -s "$full_jsrc" || {
        echo "FAIL: boundary $cname references missing Jasmin source $jsrc" >&2
        exit 1
    }
    verify_jasmin_symbol_contract "$cname" "$sym" "$full_jsrc" "$abi" "$rep" "$mem" "$res"
    computed_dig="$({
        len_pref "silverfire-foreign-contract-v1"
        len_pref "$cname"
        len_pref "$sym"
        len_pref "$barch"
        len_pref "$abi"
        len_pref "$rep"
        len_pref "$alias_d"
        len_pref "$mem"
        len_pref "$res"
    } | sha256sum | awk '{print $1}')"
    if [ "$computed_dig" != "$cdig" ]; then
        echo "FAIL: boundary $cname contract_digest mismatch (got=${cdig} want=${computed_dig})" >&2
        exit 1
    fi
    checked=$((checked + 1))
done < <(jq -r '.boundaries[] | [
    .contract_name,
    .symbol_name,
    .jasmin_source,
    .target_arch,
    .contract.abi_calling_convention,
    .contract.representation_layout,
    .contract.alias_discipline,
    .contract.memory_footprint,
    .contract.result_contract,
    .contract_digest,
    .status,
    (.is_release_obligation | tostring)
] | @tsv' "$MANIFEST")

test "$checked" -gt 0 || {
    echo "FAIL: zero FFI boundaries checked (zero bindings rejected)" >&2
    exit 1
}

if [ -n "$MARS1_BIN" ]; then
    "$MARS1_BIN" inspect-ffi-manifest --manifest "$MANIFEST" --repo-root "$REPO_ROOT" --format json >/dev/null
fi

ec_credit="NEEDS-RUN"
if command -v easycrypt >/dev/null 2>&1 && command -v jasminc >/dev/null 2>&1; then
    ec_credit="NEEDS-RUN (unpinned host binaries; requires pinned toolchain.lock + stage-5 EasyCrypt receipt)"
fi

echo "PASS [crypto_jasmin Q12 FFI contracts] ${checked}/${count} real x86-64 Jasmin export boundaries verified (params/ABI/return/memory-write/digests match; status=provisional-given; easycrypt_proof_credit=${ec_credit})"
