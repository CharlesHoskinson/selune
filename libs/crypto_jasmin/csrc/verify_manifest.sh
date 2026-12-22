#!/usr/bin/env bash
# Silverfire Jasmin Transitive Input Provenance, Link Closure & Safety-Flag Verifier
# (V032-H-023: zero Python; bash + jq + sha256sum)
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  verify_manifest.sh --verify [crypto_jasmin_root]
  verify_manifest.sh --neg-control <scratch_dir> [crypto_jasmin_root]
EOF
    exit 2
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "FAIL: required command '$1' not found" >&2
        exit 1
    }
}

file_sha256() {
    sha256sum "$1" | awk '{print $1}'
}

verify_root() {
    local root="$1"
    local manifest
    test -s "$root/Makefile" || { echo "FAIL: missing Makefile" >&2; return 1; }
    manifest=$(mktemp)
    if ! bash "$tools/build_manifest.sh" "$root" >"$manifest" ||
       ! jq -e -f "$tools/validate_targets.jq" "$manifest" >/dev/null; then
        echo "FAIL: invalid build inventory or target bindings" >&2
        rm -f "${manifest:?}"
        return 1
    fi
    local makefile="$root/Makefile"

    local pinned_list
    pinned_list="$(mktemp)"

    cleanup_pinned() {
        rm -f "${pinned_list:?}" "${manifest:?}"
    }

    # 1. Verify all Jasmin sources & generated assemblies in .artifacts[]
    local art_count
    art_count="$(jq -r '.artifacts | length' "$manifest")"
    if [ "$art_count" -lt 9 ]; then
        echo "FAIL: expected at least 9 Jasmin artifacts in manifest, found $art_count" >&2
        cleanup_pinned
        return 1
    fi

    while IFS=$'\t' read -r src src_sha asm asm_sha; do
        test -s "${root}/${src}" || { echo "FAIL: missing pinned Jasmin source ${src}" >&2; cleanup_pinned; return 1; }
        test -s "${root}/${asm}" || { echo "FAIL: missing pinned generated asm ${asm}" >&2; cleanup_pinned; return 1; }
        local got_src got_asm
        got_src="$(file_sha256 "${root}/${src}")"
        got_asm="$(file_sha256 "${root}/${asm}")"
        if [ "$got_src" != "$src_sha" ]; then
            echo "FAIL: SHA-256 mismatch for ${src} (got=${got_src} want=${src_sha})" >&2
            cleanup_pinned
            return 1
        fi
        if [ "$got_asm" != "$asm_sha" ]; then
            echo "FAIL: SHA-256 mismatch for committed ${asm} (got=${got_asm} want=${asm_sha})" >&2
            cleanup_pinned
            return 1
        fi
        printf '%s\n%s\n' "$src" "$asm" >> "$pinned_list"
    done < <(jq -r '.artifacts[] | [.source, .source_sha256, .generated_asm, (.generated_sha256_muninn // .committed_sha256)] | @tsv' "$manifest")

    # 2. Verify all transitive build, C11, script, and CBMC files in .c11_sources
    local c11_count=0
    while IFS=$'\t' read -r rel want_sha; do
        test -s "${root}/${rel}" || { echo "FAIL: missing pinned build input ${rel}" >&2; cleanup_pinned; return 1; }
        local got_sha
        got_sha="$(file_sha256 "${root}/${rel}")"
        if [ "$got_sha" != "$want_sha" ]; then
            echo "FAIL: SHA-256 mismatch for ${rel} (got=${got_sha} want=${want_sha})" >&2
            cleanup_pinned
            return 1
        fi
        printf '%s\n' "$rel" >> "$pinned_list"
        c11_count=$((c11_count + 1))
    done < <(jq -r '.c11_sources | to_entries[] | [.key, .value] | @tsv' "$manifest")

    if [ "$c11_count" -lt 30 ]; then
        echo "FAIL: unexpectedly low c11_sources count ($c11_count)" >&2
        cleanup_pinned
        return 1
    fi

    # 3. Pin all build inputs. The rewrite tool's local MoonBit caches
    # contain generated outputs and fetched packages, never native inputs.
    local unpinned=0
    while IFS= read -r rel; do
        case "$rel" in gen/JASMIN-MANIFEST.json|gen/JASMIN-BUILD.json) continue ;; esac
        if ! grep -Fqx "$rel" "$pinned_list"; then
            echo "FAIL: unpinned transitive build input detected: ${rel}" >&2
            unpinned=$((unpinned + 1))
        fi
    done < <(cd "$root" && find . \( -path ./rewrite_gate/_build -o -path ./rewrite_gate/.mooncakes \) -prune -o -type f ! -name '*.o' -print | sed 's|^\./||' | sort)

    if [ "$unpinned" -ne 0 ]; then
        echo "FAIL: ${unpinned} unpinned file(s) under ${root}" >&2
        cleanup_pinned
        return 1
    fi

    # 4. Verify Makefile carries complete ARM64 & x86-64 safety flags & targets (F-J04)
    local req_patterns=(
        '--bounds-check'
        '--pointer-check'
        '--pointer-overflow-check'
        '--signed-overflow-check'
        '--div-by-zero-check'
        '--undefined-shift-check'
        '--unwinding-assertions'
        '--bitwuzla'
        'csrc/cbmc_harness_k1_field.c'
        'csrc/cbmc_harness_p256_field.c'
        'csrc/cbmc_harness_k1_point.c'
        'csrc/cbmc_harness_p256_point.c'
        'cbmc/cbmc_harness_schnorr_batch.c'
        'rcb_dbl_ct'
        'rcb_madd_ct'
        'No Safety Violation'
        '--dit-ownership'
        '--dit-linked'
        '--dit-neg-control'
        'check_relational_elf.sh'
    )
    local pat
    for pat in "${req_patterns[@]}"; do
        if ! grep -Fq -- "$pat" "$makefile"; then
            echo "FAIL: Makefile missing required safety check or flag: ${pat}" >&2
            cleanup_pinned
            return 1
        fi
    done

    # Verify check-cbmc applies unified CBMC_SAFETY_FLAGS to every CBMC invocation
    local cbmc_block
    cbmc_block="$(awk '/^check-cbmc:/,/^field-check:/' "$makefile")"
    local cbmc_invocations cbmc_flagged
    cbmc_invocations="$(printf '%s\n' "$cbmc_block" | grep -c '\$(CBMC)' || true)"
    cbmc_flagged="$(printf '%s\n' "$cbmc_block" | grep -c '\$(CBMC_SAFETY_FLAGS)' || true)"
    if [ "$cbmc_invocations" -lt 5 ] || [ "$cbmc_flagged" -ne "$cbmc_invocations" ]; then
        echo "FAIL: check-cbmc must invoke CBMC_SAFETY_FLAGS uniformly across all 5 harnesses (invocations=${cbmc_invocations} flagged=${cbmc_flagged})" >&2
        cleanup_pinned
        return 1
    fi

    # 5. Verify manifest structural & scope invariants (F-J02, F-J05, F-J06, honesty)
    jq -e '
        (.assurance_gates.arm64_link_closure.sfj_arm_leaves_production_linked == false) and
        (.assurance_gates.arm64_link_closure.production_ct_kernels | length == 4) and
        (.assurance_gates.cbmc_population_separation.crypto_ffi_external_scope_separated == true) and
        (.assurance_gates.cbmc_population_separation.crypto_jasmin_harness_count == 5) and
        (.assurance_gates.cbmc_population_separation.crypto_jasmin_total_properties ==
          ([.assurance_gates.arm64_cbmc_bitwuzla[] | .properties_passed] | add)) and
        ([.assurance_gates.arm64_cbmc_bitwuzla[] | .properties_failed] | add == 0) and
        (.assurance_gates.public_secret_link_isolation.requirement | contains("JASMIN-SF-022")) and
        (.assurance_gates.reproducibility.obligation_status == "open") and
        (.assurance_gates.arm64_c11_three_lane_ct_asm.JasminSf018 | startswith("open"))
    ' "$manifest" >/dev/null || {
        echo "FAIL: manifest missing required link-closure, separated CBMC population, JASMIN-SF-022, or honest open-obligation metadata" >&2
        cleanup_pinned
        return 1
    }

    # 6. Verify sfj_ct_deps ARM64/x86_64 assembly & trampoline mirrors in sibling packages match pinned digests (H2)
    local dep_pkg
    for dep_pkg in crypto_ffi crypto_ecdsa; do
        local dep_dir="${root}/../${dep_pkg}/sfj_ct_deps"
        if [[ ! -d "$dep_dir" ]]; then
            if [[ -e "$root/../../.git" ]]; then
                echo "FAIL: missing mirror directory $dep_dir" >&2
                cleanup_pinned
                return 1
            fi
            continue
        fi
        local pair dep_file orig_file got_dep want_dep
        for pair in \
            "arm_k1_point_ct_s.h:gen/aarch64/secp256k1_point_ct.s" \
            "arm_p256_point_ct_s.h:gen/aarch64/p256_point_ct.s" \
            "x86_k1_point_ct_s.h:gen/x86_64/secp256k1_point_ct.s" \
            "x86_p256_point_ct_s.h:gen/x86_64/p256_point_ct.s" \
            "sfj_arm64_ws_stack_s.h:csrc/aarch64/sfj_arm64_ws_stack.S"; do
            dep_file="${dep_dir}/${pair%%:*}"
            orig_file="${root}/${pair#*:}"
            test -s "$dep_file" || { echo "FAIL: missing ${dep_pkg}/sfj_ct_deps/${pair%%:*}" >&2; cleanup_pinned; return 1; }
            got_dep="$(file_sha256 "$dep_file")"
            want_dep="$(file_sha256 "$orig_file")"
            if [ "$got_dep" != "$want_dep" ]; then
                echo "FAIL: ${dep_pkg}/sfj_ct_deps/${pair%%:*} digest mismatch vs ${pair#*:}" >&2
                cleanup_pinned
                return 1
            fi
        done
    done

    local total_pinned
    total_pinned="$(wc -l < "$pinned_list" | tr -d ' ')"
    cleanup_pinned
    echo "PASS [manifest provenance & safety] ${total_pinned} transitive inputs verified, 5/5 uniform CBMC harnesses, RCB safety & ARM64 link-closure verified"
    return 0
}

run_neg_controls() {
    local scratch="$1"
    local root="$2"
    test -n "$scratch" && test "$scratch" != "/" || { echo "FAIL: invalid scratch dir" >&2; exit 2; }
    local stage
    mkdir -p "$scratch"
    stage=$(mktemp -d "$scratch/manifest-neg.XXXXXXXX")

    clone_stage() {
        local dst="$1"
        rm -rf "${dst:?}"
        mkdir -p "$dst"
        (cd "$root" && tar -cf - --exclude='*.o' --exclude='./rewrite_gate/_build' --exclude='./rewrite_gate/.mooncakes' .) | (cd "$dst" && tar -xf -)
    }

    assert_fails() {
        local label="$1"
        local dir="$2"
        if verify_root "$dir" >/dev/null 2>&1; then
            echo "FAIL [manifest neg-control ${label}]: expected rejection but verify_root succeeded!" >&2
            rm -rf "${stage:?}"
            exit 1
        fi
        echo "PASS [manifest neg-control rejected] ${label}"
    }

    # Control 1: Stale Makefile digest
    clone_stage "${stage}/c1"
    printf '\n# mutated makefile\n' >> "${stage}/c1/Makefile"
    assert_fails "stale_makefile_digest" "${stage}/c1"

    # Control 2: Mutated transitive header (sf_jasmin_abi.h)
    clone_stage "${stage}/c2"
    printf '\n/* mutated transitive input */\n' >> "${stage}/c2/csrc/sf_jasmin_abi.h"
    assert_fails "mutated_transitive_header" "${stage}/c2"

    # Control 3: Unpinned transitive file added
    clone_stage "${stage}/c3"
    printf '/* unpinned */\n' > "${stage}/c3/csrc/rogue_unpinned.h"
    assert_fails "unpinned_transitive_file" "${stage}/c3"

    # Control 4: Missing CBMC safety flag (--pointer-overflow-check) even with re-pinned Makefile hash
    clone_stage "${stage}/c4"
    sed -i 's/--pointer-overflow-check//g' "${stage}/c4/Makefile"
    local c4_sha
    c4_sha="$(file_sha256 "${stage}/c4/Makefile")"
    jq --arg s "$c4_sha" '.inputs.Makefile = $s' "${stage}/c4/gen/JASMIN-BUILD.json" > "${stage}/c4/gen/JASMIN-BUILD.json.tmp"
    mv "${stage}/c4/gen/JASMIN-BUILD.json.tmp" "${stage}/c4/gen/JASMIN-BUILD.json"
    assert_fails "missing_cbmc_safety_flag" "${stage}/c4"

    # Control 5: Missing P-256 RCB safety check (rcb_madd_ct) even with re-pinned Makefile hash
    clone_stage "${stage}/c5"
    sed -i 's/rcb_madd_ct/omitted_slice/g' "${stage}/c5/Makefile"
    local c5_sha
    c5_sha="$(file_sha256 "${stage}/c5/Makefile")"
    jq --arg s "$c5_sha" '.inputs.Makefile = $s' "${stage}/c5/gen/JASMIN-BUILD.json" > "${stage}/c5/gen/JASMIN-BUILD.json.tmp"
    mv "${stage}/c5/gen/JASMIN-BUILD.json.tmp" "${stage}/c5/gen/JASMIN-BUILD.json"
    assert_fails "missing_rcb_safety_slice" "${stage}/c5"

    # Control 6: Missing ARM64 link-closure / CBMC separation metadata
    clone_stage "${stage}/c6"
    jq 'del(.assurance_gates.arm64_link_closure)' "${stage}/c6/gen/JASMIN-MANIFEST.json" > "${stage}/c6/gen/JASMIN-MANIFEST.json.tmp"
    mv "${stage}/c6/gen/JASMIN-MANIFEST.json.tmp" "${stage}/c6/gen/JASMIN-MANIFEST.json"
    local c6_sha
    c6_sha=$(file_sha256 "$stage/c6/gen/JASMIN-MANIFEST.json")
    jq --arg s "$c6_sha" '.release_sha256 = $s' "$stage/c6/gen/JASMIN-BUILD.json" > "$stage/c6/build.tmp"
    mv "$stage/c6/build.tmp" "$stage/c6/gen/JASMIN-BUILD.json"
    assert_fails "missing_arm64_link_closure_metadata" "${stage}/c6"

    rm -rf "${stage:?}"
    echo "PASS [manifest neg-control] all 6/6 drift, missing-flag & link-closure controls rejected"
}

require_cmd jq
require_cmd sha256sum
require_cmd awk
require_cmd tar

[ $# -ge 1 ] || usage
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tools="$script_dir/../../../tools/jasmin"
default_root="$(cd "${script_dir}/.." && pwd)"

case "$1" in
    --verify)
        verify_root "${2:-$default_root}"
        ;;
    --neg-control)
        [ $# -ge 2 ] || usage
        run_neg_controls "$2" "${3:-$default_root}"
        ;;
    *)
        usage
        ;;
esac
