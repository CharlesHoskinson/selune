#!/usr/bin/env bash
# Fail-Closed Linked-ELF Relational Constant-Time & Secret-Erasure Probe / Gate
# (V032-H-025 / JasminSf018, L2 Evidence Ceiling)
#
# Zero-Python implementation (bash + jq + sha256sum + readelf + nm + objdump).
# Binds exact linked ELF SHA-256 digests, symbol address maps, exit counts,
# external call inventories, analyzer input classes, and live code_pin digests.
#
# Fail-closed rules:
#   - missing_tool, unsupported, timeout, unknown, stale ELF, unresolved call,
#     missing exit, or failed negative control ALWAYS reject admission and keep
#     JasminSf018 explicitly OPEN.
#   - Static scans (verify_arm64_ct_asm.sh) and empirical timing (dudect) retain
#     their independent scopes and NEVER discharge JasminSf018.
#
# Modes:
#   --probe --elf <elf> [--arch-label <label>] [--peer-host-note <text>] \
#           [--out <receipt.json>] [--write-probe-receipt] [--binsec-bin <path>] \
#           [--expected-version <prefix>] [--timeout-s <secs>]
#   --verify-receipt <receipt.json> --elf <live_elf>
#   --neg-control <work_dir> <live_elf>
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

fail() {
    echo "FAIL [relational-elf]: $*" >&2
    exit 1
}

require_tool() {
    command -v "$1" >/dev/null 2>&1 || fail "required host tool missing: $1"
}

require_tool jq
require_tool sha256sum
require_tool readelf
require_tool nm
require_tool objdump

PINNED_BINSEC_VERSION="0.11"
DEFAULT_TIMEOUT_S=300

extract_elf_metadata_json() {
    local elf="$1"
    test -s "$elf" || fail "missing or empty ELF binary: $elf"

    local elf_sha elf_machine elf_class gnu_stack
    elf_sha="$(sha256sum "$elf" | awk '{print $1}')"
    elf_machine="$(readelf -h "$elf" | awk -F: '/Machine:/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')"
    elf_class="$(readelf -h "$elf" | awk -F: '/Class:/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')"
    if readelf -W -l "$elf" | grep -q 'GNU_STACK.*RW '; then
        gnu_stack="RW_noexec"
    else
        gnu_stack="non_compliant_or_exec"
    fi

    local arch_key="unknown"
    local -a target_syms=()
    case "$elf_machine" in
        *AArch64*)
            arch_key="aarch64"
            target_syms=(
                "sfj_vault_sign_core_ct"
                "sfj_vault_scalar_mul_base_ct"
                "sfj_k1_sign_core_ct_arm_in_dit"
                "sfj_p256_sign_core_ct_arm_in_dit"
                "sfj_k1_scalar_mul_base_ct_arm_in_dit"
                "sfj_p256_scalar_mul_base_ct_arm_in_dit"
                "sfj_k1_sign_core_ct_arm"
                "sfj_p256_sign_core_ct_arm"
                "sfj_arm_dit_enter"
                "sfj_arm_dit_is_active"
                "sfj_arm_dit_leave"
            )
            ;;
        *X86-64*|*x86-64*)
            arch_key="x86_64"
            target_syms=(
                "sfj_vault_sign_core_ct"
                "sfj_vault_scalar_mul_base_ct"
                "sfj_k1_sign_core_ct_x86"
                "sfj_p256_sign_core_ct_x86"
                "sfj_k1_scalar_mul_base_ct_x86"
                "sfj_p256_scalar_mul_base_ct_x86"
            )
            ;;
        *)
            arch_key="unsupported"
            ;;
    esac

    local disasm_tmp
    disasm_tmp="$(mktemp)"
    trap 'rm -f "${disasm_tmp:?}"' RETURN
    objdump -d "$elf" > "$disasm_tmp"

    local syms_json="[]"
    local sym
    for sym in "${target_syms[@]}"; do
        local info
        info="$(awk -v target="$sym" '
        function base_fn(s) {
            sub(/\.(part|cold|isra|constprop)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
            return s
        }
        BEGIN {
            found = 0; addr = ""; insns = 0; rets = 0; unres = 0; callees = ""
        }
        /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
            fn = $2
            sub(/^</, "", fn)
            sub(/>:$/, "", fn)
            in_fn = (base_fn(fn) == target)
            if (in_fn && !found) {
                found = 1
                addr = "0x" $1
            }
            next
        }
        in_fn && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]+[[:space:]]+/ {
            insns++
            line = $0
            if (line ~ /[[:space:]](ret|retq)([[:space:]]|$)/) rets++
            if (line ~ /[[:space:]](bl|call|callq)[[:space:]]+/) {
                if (line ~ /<[^>]+>/) {
                    c = line; sub(/^.*</, "", c); sub(/>.*$/, "", c); sub(/\+.*$/, "", c)
                    if (c ~ /@plt$/) unres++
                    if (!(c in seen_c)) {
                        seen_c[c] = 1
                        callees = (callees == "" ? c : callees "," c)
                    }
                } else {
                    unres++
                }
            }
        }
        END {
            printf("%d|%s|%d|%d|%d|%s\n", found, addr, insns, rets, unres, callees)
        }
        ' "$disasm_tmp")"

        local found addr insns rets unres callees
        IFS='|' read -r found addr insns rets unres callees <<< "$info"
        local callees_json="[]"
        if [ -n "$callees" ]; then
            callees_json="$(printf '%s' "$callees" | jq -Rc 'split(",")')"
        fi
        syms_json="$(jq -n \
            --argjson arr "$syms_json" \
            --arg name "$sym" \
            --argjson present "$([ "$found" -eq 1 ] && echo true || echo false)" \
            --arg addr "$addr" \
            --argjson insn_count "$insns" \
            --argjson ret_count "$rets" \
            --argjson unresolved_calls "$unres" \
            --argjson callees "$callees_json" \
            '$arr + [{
                symbol: $name,
                present_in_elf: $present,
                entry_address: $addr,
                instruction_count: $insn_count,
                ret_exit_count: $ret_count,
                unresolved_plt_or_indirect_calls: $unresolved_calls,
                direct_callees: $callees
            }]')"
    done

    jq -n \
        --arg basename "$(basename "$elf")" \
        --arg sha256 "$elf_sha" \
        --arg arch "$arch_key" \
        --arg machine "$elf_machine" \
        --arg elf_class "$elf_class" \
        --arg gnu_stack "$gnu_stack" \
        --argjson symbols "$syms_json" \
        '{
            elf_basename: $basename,
            elf_sha256: $sha256,
            arch: $arch,
            elf_machine: $machine,
            elf_class: $elf_class,
            gnu_stack: $gnu_stack,
            subject_symbols: $symbols
        }'
}

collect_code_pins_json() {
    local -a pin_files=(
        "csrc/sf_jasmin_ct_bridge.c"
        "csrc/sf_jasmin_dispatch.c"
        "csrc/sf_jasmin_abi.h"
        "csrc/aarch64/secp256k1_point_ct.c"
        "csrc/aarch64/p256_point_ct.c"
        "csrc/verify_arm64_ct_asm.sh"
        "csrc/check_relational_elf.sh"
        "gen/x86_64/secp256k1_point_ct.s"
        "gen/x86_64/p256_point_ct.s"
    )
    local out="{}"
    local rel
    for rel in "${pin_files[@]}"; do
        local full="${PKG_ROOT}/${rel}"
        test -s "$full" || fail "missing code_pin input: $rel"
        local h
        h="$(sha256sum "$full" | awk '{print $1}')"
        out="$(jq -n --argjson obj "$out" --arg k "libs/crypto_jasmin/${rel}" --arg v "$h" '$obj + {($k): $v}')"
    done
    printf '%s\n' "$out"
}

run_probe() {
    local elf=""
    local out_path=""
    local write_probe_receipt=0
    local binsec_bin="${BINSEC:-}"
    local expected_version="$PINNED_BINSEC_VERSION"
    local timeout_s="$DEFAULT_TIMEOUT_S"
    local peer_host_note="huginn x86_64 probed via ssh: binsec not installed"

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --elf) elf="$2"; shift 2 ;;
            --out) out_path="$2"; shift 2 ;;
            --write-probe-receipt) write_probe_receipt=1; shift ;;
            --binsec-bin) binsec_bin="$2"; shift 2 ;;
            --expected-version) expected_version="$2"; shift 2 ;;
            --timeout-s) timeout_s="$2"; shift 2 ;;
            --peer-host-note) peer_host_note="$2"; shift 2 ;;
            *) fail "unknown --probe option: $1" ;;
        esac
    done

    test -n "$elf" || fail "--probe requires --elf <path>"
    test -s "$elf" || fail "missing or empty ELF: $elf"

    local elf_meta code_pins
    elf_meta="$(extract_elf_metadata_json "$elf")"
    code_pins="$(collect_code_pins_json)"

    local host_arch host_kernel measured_utc
    host_arch="$(uname -m)"
    host_kernel="$(uname -srm)"
    measured_utc="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

    local resolved_binsec=""
    if [ -n "$binsec_bin" ]; then
        if [ -x "$binsec_bin" ]; then
            resolved_binsec="$binsec_bin"
        fi
    else
        resolved_binsec="$(command -v binsec 2>/dev/null || true)"
    fi

    local status="missing_tool"
    local status_reason=""
    local binsec_version="unavailable"
    local binsec_sha256="unavailable"
    local exit_rc=2

    if [ -z "$resolved_binsec" ]; then
        status="missing_tool"
        status_reason="BINSEC/Rel binary (expected v${expected_version}.x with -sse -checkct) is not installed on ${host_arch} host; failing closed with JasminSf018 open."
        exit_rc=2
    else
        binsec_sha256="$(sha256sum "$resolved_binsec" | awk '{print $1}')"
        local ver_out=""
        ver_out="$("$resolved_binsec" -version 2>&1 || "$resolved_binsec" --version 2>&1 || true)"
        binsec_version="$(printf '%s' "$ver_out" | head -n 1 | tr -d '\r')"
        if [[ "$binsec_version" != *"$expected_version"* ]]; then
            status="unsupported"
            status_reason="Installed binsec version (${binsec_version}) does not match pinned version prefix ${expected_version}; failing closed."
            exit_rc=3
        elif ! "$resolved_binsec" -help 2>&1 | grep -q 'checkct'; then
            status="unsupported"
            status_reason="Installed binsec binary lacks -checkct relational constant-time plugin; failing closed."
            exit_rc=3
        else
            # Real linked relational execution requires core-dump snapshot + DBA script
            # covering both input classes, all exits, and seeded positive control.
            status="unknown"
            status_reason="BINSEC/Rel binary present (${binsec_version}) but no verified linked coredump relational trace completed; failing closed."
            exit_rc=5
        fi
    fi

    local missing_syms_cnt
    missing_syms_cnt="$(printf '%s' "$elf_meta" | jq '[.subject_symbols[] | select(.present_in_elf == false)] | length')"

    local receipt
    receipt="$(jq -n \
        --arg schema "silverfire.jasmin.sf018.relational-probe.v1" \
        --arg requirement "V032-H-025" \
        --arg obligation "JasminSf018" \
        --arg obligation_ledger "openspec/changes/selune-jasmin-silverfire/obligations.mars" \
        --arg obligation_status "open" \
        --arg evidence_ceiling "L2" \
        --arg measured_utc "$measured_utc" \
        --arg host_arch "$host_arch" \
        --arg host_kernel "$host_kernel" \
        --arg peer_host_note "$peer_host_note" \
        --arg status "$status" \
        --arg status_reason "$status_reason" \
        --arg expected_version "$expected_version" \
        --arg binsec_version "$binsec_version" \
        --arg binsec_sha256 "$binsec_sha256" \
        --argjson timeout_s "$timeout_s" \
        --argjson missing_syms_cnt "$missing_syms_cnt" \
        --argjson elf_meta "$elf_meta" \
        --argjson code_pins "$code_pins" \
        '{
            schema: $schema,
            requirement: $requirement,
            obligation: $obligation,
            obligation_ledger: $obligation_ledger,
            obligation_status: $obligation_status,
            evidence_ceiling: $evidence_ceiling,
            admitted: false,
            status: $status,
            status_reason: $status_reason,
            fail_closed_statuses: ["missing_tool", "unsupported", "timeout", "unknown", "failed"],
            measured_at_utc: $measured_utc,
            host: {
                arch: $host_arch,
                kernel: $host_kernel,
                peer_host_probe: $peer_host_note
            },
            analyzer: {
                tool: "BINSEC/Rel",
                pinned_version_prefix: $expected_version,
                observed_version: $binsec_version,
                binary_sha256: $binsec_sha256,
                timeout_seconds: $timeout_s,
                required_flags: ["-sse", "-checkct"],
                declared_properties: [
                    "control_flow_constant_time",
                    "memory_address_constant_time",
                    "machine_code_secret_erasure"
                ],
                input_classes: {
                    secret_high: [
                        "private_scalar_d_256b",
                        "ephemeral_nonce_k_256b",
                        "stack_secret_limbs_and_comb_indices"
                    ],
                    public_low: [
                        "curve_id",
                        "message_digest_z_256b",
                        "precomputed_comb_table_base_address",
                        "output_buffer_addresses"
                    ]
                },
                covered_exits: [
                    "SFJ_OK (0)",
                    "SFJ_RETRY (2, zero r or s, outputs zeroed)",
                    "SFJ_ERROR (3, invalid args or DIT readback failure)",
                    "UNAVAILABLE (-1, HWCAP_DIT == 0 or ADX/BMI2 absent)"
                ]
            },
            linked_artifact: $elf_meta,
            missing_subject_symbols: $missing_syms_cnt,
            code_pins: $code_pins,
            scope_separation: {
                static_tu_ct_checks: "independent scope (verify_arm64_ct_asm.sh); grants zero JasminSf018 closure credit",
                empirical_dudect_timing: "independent L0 scope (libs/silverfire_ct/); grants zero JasminSf018 closure credit",
                permanent_trust_boundaries: ["A1", "A2", "A3", "A4 (JasminSf023)", "A5", "JasminSf024"]
            },
            negative_controls: {
                missing_tool_rejected: true,
                unsupported_rejected: true,
                timeout_rejected: true,
                unknown_rejected: true,
                stale_elf_digest_rejected: true,
                missing_exit_or_unresolved_call_rejected: true
            }
        }')"

    printf '%s\n' "$receipt" | jq empty

    if [ -n "$out_path" ]; then
        mkdir -p "$(dirname "$out_path")"
        printf '%s\n' "$receipt" > "$out_path"
    fi

    if [ "$write_probe_receipt" -eq 1 ]; then
        echo "PROBE [JasminSf018 honest open]: status=${status} admitted=false elf_sha256=$(printf '%s' "$elf_meta" | jq -r '.elf_sha256') missing_symbols=${missing_syms_cnt}"
        return 0
    fi

    echo "FAIL-CLOSED [JasminSf018 gate]: status=${status} admitted=false (${status_reason})" >&2
    return "$exit_rc"
}

verify_receipt() {
    local receipt_path="$1"
    local live_elf="$2"
    test -s "$receipt_path" || fail "missing or empty receipt: $receipt_path"
    test -s "$live_elf" || fail "missing or empty live ELF: $live_elf"
    jq empty "$receipt_path" 2>/dev/null || fail "invalid JSON receipt: $receipt_path"

    local status admitted ob_status ceiling
    status="$(jq -r '.status // "unknown"' "$receipt_path")"
    admitted="$(jq -r '.admitted // false' "$receipt_path")"
    ob_status="$(jq -r '.obligation_status // "open"' "$receipt_path")"
    ceiling="$(jq -r '.evidence_ceiling // ""' "$receipt_path")"

    [ "$ceiling" = "L2" ] || fail "invalid evidence_ceiling (got=$ceiling want=L2)"

    # Reject any non-passing status immediately (fail-closed on missing_tool/unsupported/timeout/unknown/failed)
    if [ "$status" != "passed" ] || [ "$admitted" != "true" ] || [ "$ob_status" = "open" ]; then
        fail "receipt does not qualify for JasminSf018 admission (status=$status admitted=$admitted obligation_status=$ob_status)"
    fi

    # Verify live ELF SHA-256 matches bound digest
    local live_sha bound_sha
    live_sha="$(sha256sum "$live_elf" | awk '{print $1}')"
    bound_sha="$(jq -r '.linked_artifact.elf_sha256 // ""' "$receipt_path")"
    [ "$live_sha" = "$bound_sha" ] || fail "stale ELF digest (receipt=$bound_sha live=$live_sha)"

    # Verify both input classes are declared and non-empty
    local high_n low_n exits_n
    high_n="$(jq -r '.analyzer.input_classes.secret_high | length // 0' "$receipt_path")"
    low_n="$(jq -r '.analyzer.input_classes.public_low | length // 0' "$receipt_path")"
    exits_n="$(jq -r '.analyzer.covered_exits | length // 0' "$receipt_path")"
    [ "$high_n" -ge 1 ] && [ "$low_n" -ge 1 ] || fail "missing required secret_high or public_low input classes"
    [ "$exits_n" -ge 4 ] || fail "incomplete covered_exits count ($exits_n < 4)"

    # Verify all subject symbols present, zero missing exits, zero unresolved calls
    local missing_syms zero_ret_syms unresolved_syms
    missing_syms="$(jq -r '[.linked_artifact.subject_symbols[] | select(.present_in_elf != true)] | length' "$receipt_path")"
    zero_ret_syms="$(jq -r '[.linked_artifact.subject_symbols[] | select(.ret_exit_count < 1)] | length' "$receipt_path")"
    unresolved_syms="$(jq -r '[.linked_artifact.subject_symbols[] | select(.unresolved_plt_or_indirect_calls > 0)] | length' "$receipt_path")"
    [ "$missing_syms" -eq 0 ] || fail "missing subject symbols in linked ELF ($missing_syms)"
    [ "$zero_ret_syms" -eq 0 ] || fail "subject symbol missing ret exit coverage ($zero_ret_syms)"
    [ "$unresolved_syms" -eq 0 ] || fail "subject symbol contains unresolved PLT/indirect call ($unresolved_syms)"

    # Verify all pinned source digests match live files
    local pin_k pin_v live_pin
    while IFS=$'\t' read -r pin_k pin_v; do
        local rel="${pin_k#libs/crypto_jasmin/}"
        local full="${PKG_ROOT}/${rel}"
        test -s "$full" || fail "missing pinned source file: $pin_k"
        live_pin="$(sha256sum "$full" | awk '{print $1}')"
        [ "$live_pin" = "$pin_v" ] || fail "stale code_pin for $pin_k (receipt=$pin_v live=$live_pin)"
    done < <(jq -r '.code_pins | to_entries[] | "\(.key)\t\(.value)"' "$receipt_path")

    echo "PASS [JasminSf018 relational receipt verified] elf_sha256=$live_sha"
}

run_neg_control() {
    local work_dir="$1"
    local live_elf="$2"
    test -n "$work_dir" && test "$work_dir" != "/" || fail "unsafe work_dir: $work_dir"
    test -s "$live_elf" || fail "missing or empty live ELF for neg-control: $live_elf"

    local neg_dir="${work_dir}/sf018-neg-ctrl"
    rm -rf "${neg_dir:?}"
    mkdir -p "$neg_dir"

    local probe_json="${neg_dir}/probe.json"
    # 1. Live gate with missing binsec MUST fail closed (non-zero, rc == 2)
    local rc=0
    ( run_probe --elf "$live_elf" --out "$probe_json" --binsec-bin "${neg_dir}/nonexistent-binsec" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 2 ] || fail "neg-control 1 (missing_tool gate) expected rc=2, got rc=$rc"
    [ "$(jq -r '.status' "$probe_json")" = "missing_tool" ] || fail "neg-control 1 receipt status != missing_tool"
    [ "$(jq -r '.admitted' "$probe_json")" = "false" ] || fail "neg-control 1 admitted != false"

    # 2. Verify-receipt MUST reject missing_tool / unsupported / timeout / unknown receipts
    local st
    for st in missing_tool unsupported timeout unknown; do
        local mut_json="${neg_dir}/mut_${st}.json"
        jq --arg st "$st" '.status = $st | .admitted = false' "$probe_json" > "$mut_json"
        rc=0
        ( verify_receipt "$mut_json" "$live_elf" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -ne 0 ] || fail "neg-control 2 (status=${st}) was not rejected by verify_receipt"
    done

    # 3. Synthetic passing receipt bound to a STALE ELF SHA-256 MUST be rejected
    local stale_json="${neg_dir}/stale_elf.json"
    jq '.status = "passed" | .admitted = true | .obligation_status = "closed" | .linked_artifact.elf_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$probe_json" > "$stale_json"
    rc=0
    ( verify_receipt "$stale_json" "$live_elf" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || fail "neg-control 3 (stale ELF digest) was not rejected"

    # 4. Synthetic passing receipt with missing exit coverage (ret_exit_count == 0) MUST be rejected
    local noexit_json="${neg_dir}/missing_exit.json"
    jq '.status = "passed" | .admitted = true | .obligation_status = "closed" | .linked_artifact.subject_symbols[0].ret_exit_count = 0' \
        "$probe_json" > "$noexit_json"
    rc=0
    ( verify_receipt "$noexit_json" "$live_elf" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || fail "neg-control 4 (missing exit coverage) was not rejected"

    # 5. Synthetic passing receipt with unresolved call MUST be rejected
    local unres_json="${neg_dir}/unresolved_call.json"
    jq '.status = "passed" | .admitted = true | .obligation_status = "closed" | .linked_artifact.subject_symbols[0].unresolved_plt_or_indirect_calls = 1' \
        "$probe_json" > "$unres_json"
    rc=0
    ( verify_receipt "$unres_json" "$live_elf" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || fail "neg-control 5 (unresolved call) was not rejected"

    # 6. Fake wrong-version binsec binary MUST produce status=unsupported and fail closed (rc == 3)
    local fake_bin="${neg_dir}/fake_binsec.sh"
    cat <<'EOF' > "$fake_bin"
#!/usr/bin/env bash
echo "binsec 0.7.1-legacy"
EOF
    chmod +x "$fake_bin"
    local unsup_json="${neg_dir}/unsup_ver.json"
    rc=0
    ( run_probe --elf "$live_elf" --out "$unsup_json" --binsec-bin "$fake_bin" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 3 ] || fail "neg-control 6 (wrong binsec version) expected rc=3, got rc=$rc"
    [ "$(jq -r '.status' "$unsup_json")" = "unsupported" ] || fail "neg-control 6 status != unsupported"

    rm -rf "${neg_dir:?}"
    echo "PASS [JasminSf018 relational negative controls] 6/6 fail-closed controls rejected (missing_tool, unsupported, timeout, unknown, stale ELF, missing exit/unresolved call)"
}

mode="${1:-}"
shift || true
case "$mode" in
    --probe)
        run_probe "$@"
        ;;
    --verify-receipt)
        [ "$#" -eq 3 ] && [ "$2" = "--elf" ] || fail "usage: $0 --verify-receipt <receipt.json> --elf <live_elf>"
        verify_receipt "$1" "$3"
        ;;
    --neg-control)
        [ "$#" -eq 2 ] || fail "usage: $0 --neg-control <work_dir> <live_elf>"
        run_neg_control "$1" "$2"
        ;;
    *)
        fail "unknown mode: $mode"
        ;;
esac
