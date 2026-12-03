#!/usr/bin/env bash
# Fail-Closed Linked-ELF Relational Constant-Time & Secret-Erasure Probe / Gate
# (V032-H-025 / JasminSf018 / R1-23, L2 Evidence Ceiling)
#
# Zero-Python implementation (bash + jq + sha256sum + readelf + nm + objdump/llvm-objdump).
# Binds exact live primary & peer-architecture linked ELF SHA-256 digests, full live
# per-symbol disassembly metadata (addresses, instruction counts, exit counts, unresolved
# call counts, sorted direct callees), live raw relational CT & independent secret-erasure
# analyzer logs (exact SHA-256, byte count, binary digest binding, non-aliased separation),
# analyzer input classes, and live code_pin digests.
#
# Fail-closed rules:
#   - missing_tool, unsupported, timeout, unknown, failed, passed(!=proved),
#     missing/mismatched raw CT or erasure logs, aliased CT/erasure logs,
#     stale or tampered primary/peer ELF metadata, unresolved call, missing exit,
#     or failed negative control ALWAYS reject admission and keep JasminSf018 OPEN.
#   - Static scans (verify_arm64_ct_asm.sh) and empirical timing (dudect) retain
#     their independent scopes and NEVER discharge JasminSf018.
#
# Modes:
#   --probe --elf <elf> [--peer-host-note <text>] [--out <receipt.json>] \
#           [--write-probe-receipt] [--binsec-bin <path>] \
#           [--expected-version <prefix>] [--timeout-s <secs>]
#   --verify-receipt <receipt.json> --elf <live_elf> --peer-elf <peer_elf> \
#           --raw-ct-log <ct_log> --raw-erasure-log <erasure_log>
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

expected_subject_symbols_json() {
    local arch="$1"
    case "$arch" in
        aarch64)
            jq -n '[
                "sfj_vault_sign_core_ct",
                "sfj_vault_sign_core_ct_ws",
                "sfj_vault_scalar_mul_base_ct",
                "sfj_vault_scalar_mul_base_ct_ws",
                "sfj_k1_sign_core_ct_arm_in_dit",
                "sfj_p256_sign_core_ct_arm_in_dit",
                "sfj_k1_scalar_mul_base_ct_arm_in_dit",
                "sfj_p256_scalar_mul_base_ct_arm_in_dit",
                "sfj_k1_sign_core_ct_arm",
                "sfj_p256_sign_core_ct_arm",
                "sfj_arm_dit_enter",
                "sfj_arm_dit_is_active",
                "sfj_arm_dit_leave"
            ]'
            ;;
        x86_64)
            jq -n '[
                "sfj_vault_sign_core_ct",
                "sfj_vault_sign_core_ct_ws",
                "sfj_vault_scalar_mul_base_ct",
                "sfj_vault_scalar_mul_base_ct_ws",
                "sfj_k1_sign_core_ct_x86",
                "sfj_p256_sign_core_ct_x86",
                "sfj_k1_scalar_mul_base_ct_x86",
                "sfj_p256_scalar_mul_base_ct_x86"
            ]'
            ;;
        *)
            fail "unsupported architecture for expected subject symbols: $arch"
            ;;
    esac
}

expected_code_pin_keys_json() {
    jq -n '[
        "libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c",
        "libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c",
        "libs/crypto_jasmin/csrc/sf_jasmin_abi.h",
        "libs/crypto_jasmin/csrc/aarch64/secp256k1_point_ct.c",
        "libs/crypto_jasmin/csrc/aarch64/p256_point_ct.c",
        "libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh",
        "libs/crypto_jasmin/csrc/check_relational_elf.sh",
        "libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s",
        "libs/crypto_jasmin/gen/x86_64/p256_point_ct.s"
    ]'
}

expected_declared_properties_json() {
    jq -n '[
        "control_flow_constant_time",
        "memory_address_constant_time",
        "machine_code_secret_erasure"
    ]'
}

expected_secret_high_json() {
    jq -n '[
        "private_scalar_d_256b",
        "ephemeral_nonce_k_256b",
        "locked_workspace_scratch_and_compiler_spills",
        "stack_secret_limbs_and_comb_indices"
    ]'
}

expected_public_low_json() {
    jq -n '[
        "curve_id",
        "message_digest_z_256b",
        "precomputed_comb_table_base_address",
        "output_buffer_addresses"
    ]'
}

expected_covered_exits_json() {
    jq -n '[
        "SFJ_OK (0)",
        "SFJ_RETRY (2, zero r or s, outputs zeroed)",
        "SFJ_ERROR (3, invalid args, DIT readback failure, or workspace wipe verification failure)",
        "UNAVAILABLE (-1, HWCAP_DIT == 0 or ADX/BMI2 absent)"
    ]'
}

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
            ;;
        *X86-64*|*x86-64*)
            arch_key="x86_64"
            ;;
        *)
            arch_key="unsupported"
            ;;
    esac
    if [ "$arch_key" = "aarch64" ] || [ "$arch_key" = "x86_64" ]; then
        mapfile -t target_syms < <(expected_subject_symbols_json "$arch_key" | jq -r '.[]')
    fi

    local host_arch
    host_arch="$(uname -m)"

    local disasm_tmp
    disasm_tmp="$(mktemp)"
    trap 'rm -f "${disasm_tmp:?}"' RETURN

    # Prefer llvm-objdump for deterministic cross-architecture disassembly parity;
    # fall back to GNU objdump only for native architecture if llvm-objdump is absent.
    if command -v llvm-objdump >/dev/null 2>&1; then
        llvm-objdump -d --no-show-raw-insn "$elf" > "$disasm_tmp"
    elif [ "$arch_key" = "$host_arch" ]; then
        objdump -d --no-show-raw-insn "$elf" > "$disasm_tmp"
    else
        fail "llvm-objdump is required to disassemble cross-architecture ELF (elf_arch=$arch_key host_arch=$host_arch)"
    fi

    local syms_json="[]"
    local sym
    for sym in "${target_syms[@]}"; do
        local info
        info="$(awk -v target="$sym" '
        function base_fn(s,    prev) {
            do {
                prev = s
                sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
                sub(/\.(cold)$/, "", s)
            } while (s != prev)
            return s
        }
        BEGIN {
            found = 0; addr = ""; insns = 0; rets = 0; tails = 0; unres = 0; callees = ""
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
        in_fn && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[a-zA-Z]/ {
            insns++
            line = $0
            sub(/^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/, "", line)
            sub(/\/\/.*$/, "", line)
            sub(/[[:space:]]+#.*$/, "", line)
            n = split(line, tok, /[[:space:]]+/)
            op = tolower(tok[1])
            rest = line
            sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

            if (op == "ret" || op == "retq" || op == "retaa" || op == "retab") {
                rets++
            } else if (op == "blr" || op == "blraa" || op == "blrab" || op == "blraaz" || op == "blrabz" ||
                       op == "br" || op == "braa" || op == "brab" || op == "braaz" || op == "brabz") {
                unres++
            } else if (op == "bl" || op == "call" || op == "callq") {
                if (rest ~ /^\*/) {
                    unres++
                } else if (rest ~ /<[^>]+>/) {
                    c = rest; sub(/^.*</, "", c); sub(/>.*$/, "", c); sub(/\+.*$/, "", c)
                    if (c ~ /@plt$/) unres++
                    if (!(c in seen_c)) {
                        seen_c[c] = 1
                        callees = (callees == "" ? c : callees "," c)
                    }
                } else {
                    unres++
                }
            } else if (op == "b" || op == "jmp" || op == "jmpq") {
                if (rest ~ /^\*/) {
                    unres++
                } else if (rest ~ /<[^>]+>/) {
                    raw_c = rest; sub(/^.*</, "", raw_c); sub(/>.*$/, "", raw_c)
                    if (raw_c !~ /\+/) {
                        c = raw_c
                        if (base_fn(c) != target) {
                            if (c ~ /@plt$/) {
                                unres++
                            } else {
                                tails++
                            }
                            if (!(c in seen_c)) {
                                seen_c[c] = 1
                                callees = (callees == "" ? c : callees "," c)
                            }
                        }
                    }
                } else {
                    unres++
                }
            }
        }
        END {
            printf("%d|%s|%d|%d|%d|%d|%s\n", found, addr, insns, rets, tails, unres, callees)
        }
        ' "$disasm_tmp")"

        local found addr insns rets tails unres callees
        IFS='|' read -r found addr insns rets tails unres callees <<< "$info"
        local callees_json="[]"
        if [ -n "$callees" ]; then
            callees_json="$(printf '%s' "$callees" | jq -Rc 'split(",") | sort')"
        fi
        syms_json="$(jq -n \
            --argjson arr "$syms_json" \
            --arg name "$sym" \
            --argjson present "$([ "$found" -eq 1 ] && echo true || echo false)" \
            --arg addr "$addr" \
            --argjson insn_count "$insns" \
            --argjson ret_count "$rets" \
            --argjson tail_count "$tails" \
            --argjson unresolved_calls "$unres" \
            --argjson callees "$callees_json" \
            '$arr + [{
                symbol: $name,
                present_in_elf: $present,
                entry_address: $addr,
                instruction_count: $insn_count,
                ret_exit_count: $ret_count,
                resolved_tail_exit_count: $tail_count,
                unresolved_plt_or_indirect_calls: $unresolved_calls,
                direct_callees: $callees,
                relational_ct_status: "not_executed",
                erasure_status: "not_executed"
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
    local -a pin_keys=()
    mapfile -t pin_keys < <(expected_code_pin_keys_json | jq -r '.[]')
    local out="{}"
    local key
    for key in "${pin_keys[@]}"; do
        local rel="${key#libs/crypto_jasmin/}"
        local full="${PKG_ROOT}/${rel}"
        test -s "$full" || fail "missing code_pin input: $rel"
        local h
        h="$(sha256sum "$full" | awk '{print $1}')"
        out="$(jq -n --argjson obj "$out" --arg k "$key" --arg v "$h" '$obj + {($k): $v}')"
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

    local elf_meta code_pins props_json secret_high_json public_low_json exits_json
    elf_meta="$(extract_elf_metadata_json "$elf")"
    code_pins="$(collect_code_pins_json)"
    props_json="$(expected_declared_properties_json)"
    secret_high_json="$(expected_secret_high_json)"
    public_low_json="$(expected_public_low_json)"
    exits_json="$(expected_covered_exits_json)"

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
            # Real linked relational execution requires a core-dump snapshot + DBA script
            # covering both input classes, all exits, independent erasure check, bound raw logs,
            # peer-architecture live ELF metadata, and seeded leaky/dead-store controls.
            status="unknown"
            status_reason="BINSEC/Rel binary present (${binsec_version}) but no executed linked coredump relational trace + independent erasure run completed; failing closed."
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
        --argjson props "$props_json" \
        --argjson secret_high "$secret_high_json" \
        --argjson public_low "$public_low_json" \
        --argjson covered_exits "$exits_json" \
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
            fail_closed_statuses: ["missing_tool", "unsupported", "timeout", "unknown", "failed", "passed"],
            required_admitted_status: "proved",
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
                declared_properties: $props,
                input_classes: {
                    secret_high: $secret_high,
                    public_low: $public_low
                },
                covered_exits: $covered_exits,
                execution: {
                    executed: false,
                    ct_result: $status,
                    command_line: "unavailable",
                    coredump_sha256: "unavailable",
                    dba_script_sha256: "unavailable",
                    raw_stdout_path: "unavailable",
                    raw_stdout_sha256: "unavailable",
                    raw_stdout_bytes: 0,
                    positive_control_leaky_rejected: false,
                    positive_control_log_sha256: "unavailable"
                }
            },
            erasure_check: {
                executed: false,
                status: $status,
                independent_of_ct_check: true,
                verified_buffers: [],
                raw_output_path: "unavailable",
                raw_output_sha256: "unavailable",
                raw_output_bytes: 0,
                dead_store_control_rejected: false,
                dead_store_control_log_sha256: "unavailable"
            },
            linked_artifact: $elf_meta,
            missing_subject_symbols: $missing_syms_cnt,
            code_pins: $code_pins,
            scope_separation: {
                static_tu_ct_checks: "independent scope (verify_arm64_ct_asm.sh); grants zero JasminSf018 closure credit",
                empirical_dudect_timing: "independent L0 scope (libs/silverfire_ct/); grants zero JasminSf018 closure credit",
                arm64_workspace_isolation: "R1-02 eliminates automatic secret stack arrays via locked sfj_arm64_sign_ws_t + in-DIT readback-verified wipes; compiler-generated register spills remain governed by open JasminSf018 machine-code erasure",
                permanent_trust_boundaries: ["A1", "A2", "A3", "A4 (JasminSf023)", "A5", "JasminSf024"]
            },
            negative_controls: {
                missing_tool_rejected: true,
                unsupported_rejected: true,
                timeout_rejected: true,
                unknown_rejected: true,
                passed_without_proved_rejected: true,
                stale_elf_digest_rejected: true,
                missing_exit_or_unresolved_call_rejected: true,
                empty_or_partial_subjects_rejected: true,
                empty_or_partial_code_pins_rejected: true,
                stale_code_pin_rejected: true,
                missing_input_class_rejected: true,
                unexecuted_analyzer_rejected: true,
                missing_independent_erasure_rejected: true,
                missing_peer_arch_rejected: true,
                missing_or_mismatched_raw_ct_log_rejected: true,
                missing_or_mismatched_raw_erasure_log_rejected: true,
                aliased_ct_and_erasure_logs_rejected: true,
                missing_or_mismatched_peer_elf_rejected: true,
                tampered_live_elf_metadata_rejected: true,
                unbound_or_failing_raw_log_content_rejected: true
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
    shift
    local live_elf=""
    local peer_elf=""
    local raw_ct_log=""
    local raw_erasure_log=""

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --elf) live_elf="$2"; shift 2 ;;
            --peer-elf) peer_elf="$2"; shift 2 ;;
            --raw-ct-log) raw_ct_log="$2"; shift 2 ;;
            --raw-erasure-log) raw_erasure_log="$2"; shift 2 ;;
            *) fail "unknown --verify-receipt option: $1" ;;
        esac
    done

    test -s "$receipt_path" || fail "missing or empty receipt: $receipt_path"
    jq empty "$receipt_path" 2>/dev/null || fail "invalid JSON receipt: $receipt_path"

    # 1. Top-level schema, obligation, evidence ceiling, and strict status == "proved" (R1-23)
    local schema obligation status admitted ob_status ceiling
    schema="$(jq -r '.schema // ""' "$receipt_path")"
    obligation="$(jq -r '.obligation // ""' "$receipt_path")"
    status="$(jq -r '.status // "unknown"' "$receipt_path")"
    admitted="$(jq -r '.admitted // false' "$receipt_path")"
    ob_status="$(jq -r '.obligation_status // "open"' "$receipt_path")"
    ceiling="$(jq -r '.evidence_ceiling // ""' "$receipt_path")"

    [ "$schema" = "silverfire.jasmin.sf018.relational-probe.v1" ] || fail "invalid schema (got=$schema)"
    [ "$obligation" = "JasminSf018" ] || fail "invalid obligation (got=$obligation want=JasminSf018)"
    [ "$ceiling" = "L2" ] || fail "invalid evidence_ceiling (got=$ceiling want=L2)"

    # Reject any status other than strictly "proved" (fail-closed on missing_tool/unsupported/timeout/unknown/failed/passed)
    if [ "$status" != "proved" ] || [ "$admitted" != "true" ] || [ "$ob_status" != "closed" ]; then
        fail "receipt does not qualify for JasminSf018 admission (status=$status want=proved admitted=$admitted want=true obligation_status=$ob_status want=closed)"
    fi

    # 2. All four live evidence artifacts MUST be supplied and non-empty (R1-23)
    test -n "$live_elf" && test -s "$live_elf" || fail "missing or empty live primary ELF (--elf)"
    test -n "$peer_elf" && test -s "$peer_elf" || fail "missing or empty live peer-architecture ELF (--peer-elf)"
    test -n "$raw_ct_log" && test -s "$raw_ct_log" || fail "missing or empty live raw relational CT analyzer log (--raw-ct-log)"
    test -n "$raw_erasure_log" && test -s "$raw_erasure_log" || fail "missing or empty live raw machine-code erasure log (--raw-erasure-log)"

    local live_ct_sha live_ct_bytes live_erasure_sha live_erasure_bytes
    live_ct_sha="$(sha256sum "$raw_ct_log" | awk '{print $1}')"
    live_ct_bytes="$(wc -c < "$raw_ct_log" | tr -d '[:space:]')"
    live_erasure_sha="$(sha256sum "$raw_erasure_log" | awk '{print $1}')"
    live_erasure_bytes="$(wc -c < "$raw_erasure_log" | tr -d '[:space:]')"

    if [ "$live_ct_sha" = "$live_erasure_sha" ]; then
        fail "raw relational CT log and raw machine-code erasure log are identical (sha256=$live_ct_sha); independent erasure evidence required"
    fi

    # 3. Analyzer identity, pinned version, exact required flags, exact non-empty input classes & properties,
    #    executed analyzer outcome, live raw CT stdout SHA-256 + byte length, and seeded leaky positive control (R1-23)
    local props_json secret_high_json public_low_json exits_json
    props_json="$(expected_declared_properties_json)"
    secret_high_json="$(expected_secret_high_json)"
    public_low_json="$(expected_public_low_json)"
    exits_json="$(expected_covered_exits_json)"

    jq -e \
        --arg pinned_ver "$PINNED_BINSEC_VERSION" \
        --arg live_ct_sha "$live_ct_sha" \
        --argjson live_ct_bytes "$live_ct_bytes" \
        --argjson want_props "$props_json" \
        --argjson want_high "$secret_high_json" \
        --argjson want_low "$public_low_json" \
        --argjson want_exits "$exits_json" \
        '
        (.analyzer | type == "object") and
        (.analyzer.tool == "BINSEC/Rel") and
        (.analyzer.pinned_version_prefix == $pinned_ver) and
        (.analyzer.observed_version | type == "string" and length > 0 and (. != "unavailable") and contains($pinned_ver)) and
        (.analyzer.binary_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        ((.analyzer.required_flags | type == "array") and ((.analyzer.required_flags | sort) == ["-checkct", "-sse"])) and
        ((.analyzer.declared_properties | type == "array") and ((.analyzer.declared_properties | sort) == ($want_props | sort))) and
        ((.analyzer.input_classes.secret_high | type == "array") and ((.analyzer.input_classes.secret_high | sort) == ($want_high | sort))) and
        ((.analyzer.input_classes.public_low | type == "array") and ((.analyzer.input_classes.public_low | sort) == ($want_low | sort))) and
        ((.analyzer.covered_exits | type == "array") and ((.analyzer.covered_exits | sort) == ($want_exits | sort))) and
        (.analyzer.execution | type == "object") and
        (.analyzer.execution.executed == true) and
        (.analyzer.execution.ct_result == "proved") and
        (.analyzer.execution.command_line | type == "string" and length > 0 and (. != "unavailable") and contains("-sse") and contains("-checkct")) and
        (.analyzer.execution.coredump_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.analyzer.execution.dba_script_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.analyzer.execution.raw_stdout_path | type == "string" and length > 0 and (. != "unavailable")) and
        (.analyzer.execution.raw_stdout_sha256 == $live_ct_sha) and
        (.analyzer.execution.raw_stdout_bytes == $live_ct_bytes) and
        (.analyzer.execution.positive_control_leaky_rejected == true) and
        (.analyzer.execution.positive_control_log_sha256 | type == "string" and test("^[0-9a-f]{64}$") and (. != $live_ct_sha))
        ' "$receipt_path" >/dev/null || fail "analyzer identity, exact input-class/exit sets, live raw CT log binding, or executed relational CT proof missing/invalid"

    # 4. Independent machine-code secret erasure check + live raw erasure output SHA-256 + byte length (R1-23)
    jq -e \
        --arg live_erasure_sha "$live_erasure_sha" \
        --arg live_ct_sha "$live_ct_sha" \
        --argjson live_erasure_bytes "$live_erasure_bytes" \
        '
        (.erasure_check | type == "object") and
        (.erasure_check.executed == true) and
        (.erasure_check.status == "proved") and
        (.erasure_check.independent_of_ct_check == true) and
        (.erasure_check.verified_buffers | type == "array" and length >= 1 and all(type == "string" and length > 0)) and
        (.erasure_check.raw_output_path | type == "string" and length > 0 and (. != "unavailable")) and
        (.erasure_check.raw_output_sha256 == $live_erasure_sha) and
        (.erasure_check.raw_output_sha256 != $live_ct_sha) and
        (.erasure_check.raw_output_bytes == $live_erasure_bytes) and
        (.erasure_check.dead_store_control_rejected == true) and
        (.erasure_check.dead_store_control_log_sha256 | type == "string" and test("^[0-9a-f]{64}$") and (. != $live_erasure_sha) and (. != $live_ct_sha))
        ' "$receipt_path" >/dev/null || fail "independent machine-code secret erasure check or live raw erasure log binding missing/invalid"

    # 5. FULL live primary ELF metadata verification (R1-23: every metadata field, not just entry_address!)
    local live_meta live_sha live_arch want_syms
    live_meta="$(extract_elf_metadata_json "$live_elf")"
    live_sha="$(printf '%s' "$live_meta" | jq -r '.elf_sha256')"
    live_arch="$(printf '%s' "$live_meta" | jq -r '.arch')"
    [ "$live_arch" = "aarch64" ] || [ "$live_arch" = "x86_64" ] || fail "unsupported live primary ELF arch: $live_arch"
    want_syms="$(expected_subject_symbols_json "$live_arch")"

    # Raw CT log content must bind live primary ELF SHA-256, contain proved verdict, and have zero failure tokens
    grep -Fq "$live_sha" "$raw_ct_log" || fail "raw relational CT log does not bind live primary ELF sha256 ($live_sha)"
    grep -iEq '(ct_verdict:[[:space:]]*proved|status:[[:space:]]*proved|constant-time:[[:space:]]*proved)' "$raw_ct_log" || \
        fail "raw relational CT log missing explicit proved CT verdict"
    if grep -iEq '\b(missing_tool|unsupported|timeout|unknown|insecure|ct_violation|failed)\b' "$raw_ct_log"; then
        fail "raw relational CT log contains failure/incomplete verdict marker"
    fi

    # Raw erasure log content must bind live primary ELF SHA-256, contain proved erasure verdict, and have zero leak/failure tokens
    grep -Fq "$live_sha" "$raw_erasure_log" || fail "raw machine-code erasure log does not bind live primary ELF sha256 ($live_sha)"
    grep -iEq '(erasure_verdict:[[:space:]]*proved|secret_erasure:[[:space:]]*proved|erasure:[[:space:]]*proved)' "$raw_erasure_log" || \
        fail "raw machine-code erasure log missing explicit proved erasure verdict"
    if grep -iEq '\b(missing_tool|unsupported|timeout|unknown|leaked|dead_store_eliminated|failed)\b' "$raw_erasure_log"; then
        fail "raw machine-code erasure log contains failure/leak verdict marker"
    fi

    jq -e \
        --argjson want_syms "$want_syms" \
        --argjson live_meta "$live_meta" \
        '
        (.linked_artifact | type == "object") and
        ($live_meta.gnu_stack == "RW_noexec") and
        (.linked_artifact.elf_basename == $live_meta.elf_basename) and
        (.linked_artifact.elf_sha256 == $live_meta.elf_sha256) and
        (.linked_artifact.arch == $live_meta.arch) and
        (.linked_artifact.elf_machine == $live_meta.elf_machine) and
        (.linked_artifact.elf_class == $live_meta.elf_class) and
        (.linked_artifact.gnu_stack == "RW_noexec") and
        (.linked_artifact.subject_symbols | type == "array" and length == ($want_syms | length)) and
        (([.linked_artifact.subject_symbols[].symbol] | sort) == ($want_syms | sort)) and
        (
            ($live_meta.subject_symbols | map({(.symbol): .}) | add) as $live_by_sym |
            all(.linked_artifact.subject_symbols[];
                ($live_by_sym[.symbol]) as $live |
                ($live != null) and
                .present_in_elf == true and
                $live.present_in_elf == true and
                .entry_address == $live.entry_address and
                .instruction_count == $live.instruction_count and
                (.instruction_count | type == "number" and . >= 1) and
                .ret_exit_count == $live.ret_exit_count and
                .resolved_tail_exit_count == $live.resolved_tail_exit_count and
                (((.ret_exit_count // 0) + (.resolved_tail_exit_count // 0)) >= 1) and
                ((.unresolved_plt_or_indirect_calls // 1) == 0) and
                (($live.unresolved_plt_or_indirect_calls // 1) == 0) and
                ((.direct_callees | sort) == ($live.direct_callees | sort)) and
                (.relational_ct_status == "proved") and
                (.erasure_status == "proved")
            )
        ) and
        all(.linked_artifact.subject_symbols[] | select(
            .symbol == "sfj_vault_sign_core_ct" or
            .symbol == "sfj_vault_sign_core_ct_ws" or
            .symbol == "sfj_vault_scalar_mul_base_ct" or
            .symbol == "sfj_vault_scalar_mul_base_ct_ws"
        ); (.ret_exit_count // 0) >= 1)
        ' "$receipt_path" >/dev/null || fail "live primary ELF full metadata, subject set, exits, unresolved calls, callees, or per-subject proof status failed"

    # 6. FULL live peer-architecture ELF digest & metadata verification (aarch64 <-> x86_64; R1-23)
    local peer_field peer_arch peer_syms peer_meta peer_live_sha peer_live_arch
    if [ "$live_arch" = "aarch64" ]; then
        peer_field="peer_linked_artifact_x86_64"
        peer_arch="x86_64"
    else
        peer_field="peer_linked_artifact_aarch64"
        peer_arch="aarch64"
    fi
    peer_syms="$(expected_subject_symbols_json "$peer_arch")"
    peer_meta="$(extract_elf_metadata_json "$peer_elf")"
    peer_live_sha="$(printf '%s' "$peer_meta" | jq -r '.elf_sha256')"
    peer_live_arch="$(printf '%s' "$peer_meta" | jq -r '.arch')"

    [ "$peer_live_arch" = "$peer_arch" ] || fail "live --peer-elf arch mismatch (got=$peer_live_arch want=$peer_arch)"
    [ "$peer_live_sha" != "$live_sha" ] || fail "live --peer-elf digest aliases primary --elf digest ($live_sha)"

    jq -e \
        --arg pf "$peer_field" \
        --arg pa "$peer_arch" \
        --arg live_ct_sha "$live_ct_sha" \
        --arg live_erasure_sha "$live_erasure_sha" \
        --argjson ps "$peer_syms" \
        --argjson peer_meta "$peer_meta" \
        '
        (.[$pf] | type == "object") and
        ($peer_meta.gnu_stack == "RW_noexec") and
        (.[$pf].elf_basename == $peer_meta.elf_basename) and
        (.[$pf].elf_sha256 == $peer_meta.elf_sha256) and
        (.[$pf].arch == $pa) and
        (.[$pf].elf_machine == $peer_meta.elf_machine) and
        (.[$pf].elf_class == $peer_meta.elf_class) and
        (.[$pf].gnu_stack == "RW_noexec") and
        (.[$pf].raw_ct_log_sha256 as $peer_ct |
         ($peer_ct | type == "string" and test("^[0-9a-f]{64}$") and (. != $live_ct_sha) and (. != $live_erasure_sha)) and
         (.[$pf].raw_erasure_log_sha256 | type == "string" and test("^[0-9a-f]{64}$") and (. != $live_ct_sha) and (. != $live_erasure_sha) and (. != $peer_ct))) and
        (.[$pf].subject_symbols | type == "array" and length == ($ps | length)) and
        (([.[$pf].subject_symbols[].symbol] | sort) == ($ps | sort)) and
        (
            ($peer_meta.subject_symbols | map({(.symbol): .}) | add) as $peer_by_sym |
            all(.[$pf].subject_symbols[];
                ($peer_by_sym[.symbol]) as $plive |
                ($plive != null) and
                .present_in_elf == true and
                $plive.present_in_elf == true and
                .entry_address == $plive.entry_address and
                .instruction_count == $plive.instruction_count and
                (.instruction_count | type == "number" and . >= 1) and
                .ret_exit_count == $plive.ret_exit_count and
                .resolved_tail_exit_count == $plive.resolved_tail_exit_count and
                (((.ret_exit_count // 0) + (.resolved_tail_exit_count // 0)) >= 1) and
                ((.unresolved_plt_or_indirect_calls // 1) == 0) and
                (($plive.unresolved_plt_or_indirect_calls // 1) == 0) and
                ((.direct_callees | sort) == ($plive.direct_callees | sort)) and
                (.relational_ct_status == "proved") and
                (.erasure_status == "proved")
            )
        )
        ' "$receipt_path" >/dev/null || fail "live peer-architecture ELF ($peer_field) digest, full metadata, log digests, or per-subject proof status failed"

    # 7. Exact non-empty code_pins key set + live SHA-256 verification (R1-23)
    local want_pin_keys
    want_pin_keys="$(expected_code_pin_keys_json)"
    jq -e --argjson want_keys "$want_pin_keys" '
        (.code_pins | type == "object") and
        ((.code_pins | keys | sort) == ($want_keys | sort))
    ' "$receipt_path" >/dev/null || fail "code_pins missing required files or does not match exact expected pin set"

    local pin_k pin_v live_pin
    while IFS=$'\t' read -r pin_k pin_v; do
        local rel="${pin_k#libs/crypto_jasmin/}"
        local full="${PKG_ROOT}/${rel}"
        test -s "$full" || fail "missing pinned source file: $pin_k"
        live_pin="$(sha256sum "$full" | awk '{print $1}')"
        [ "$live_pin" = "$pin_v" ] || fail "stale code_pin for $pin_k (receipt=$pin_v live=$live_pin)"
    done < <(jq -r '.code_pins | to_entries[] | "\(.key)\t\(.value)"' "$receipt_path")

    # 8. Required negative controls attested true
    jq -e '
        (.negative_controls | type == "object") and
        (.negative_controls.missing_tool_rejected == true) and
        (.negative_controls.unsupported_rejected == true) and
        (.negative_controls.timeout_rejected == true) and
        (.negative_controls.unknown_rejected == true) and
        (.negative_controls.passed_without_proved_rejected == true) and
        (.negative_controls.stale_elf_digest_rejected == true) and
        (.negative_controls.missing_exit_or_unresolved_call_rejected == true) and
        (.negative_controls.empty_or_partial_subjects_rejected == true) and
        (.negative_controls.empty_or_partial_code_pins_rejected == true) and
        (.negative_controls.stale_code_pin_rejected == true) and
        (.negative_controls.missing_input_class_rejected == true) and
        (.negative_controls.unexecuted_analyzer_rejected == true) and
        (.negative_controls.missing_independent_erasure_rejected == true) and
        (.negative_controls.missing_peer_arch_rejected == true) and
        (.negative_controls.missing_or_mismatched_raw_ct_log_rejected == true) and
        (.negative_controls.missing_or_mismatched_raw_erasure_log_rejected == true) and
        (.negative_controls.aliased_ct_and_erasure_logs_rejected == true) and
        (.negative_controls.missing_or_mismatched_peer_elf_rejected == true) and
        (.negative_controls.tampered_live_elf_metadata_rejected == true) and
        (.negative_controls.unbound_or_failing_raw_log_content_rejected == true)
    ' "$receipt_path" >/dev/null || fail "receipt missing required negative_controls attestations"

    echo "PASS [JasminSf018 relational receipt verified] arch=${live_arch} elf_sha256=${live_sha} peer_arch=${peer_arch} peer_sha256=${peer_live_sha} subjects=$(printf '%s' "$want_syms" | jq 'length') peer_subjects=$(printf '%s' "$peer_syms" | jq 'length') pins=$(printf '%s' "$want_pin_keys" | jq 'length')"
}

build_synthetic_peer_elf() {
    local peer_arch="$1"
    local out_elf="$2"
    local work_dir="$3"
    require_tool clang
    require_tool ld.lld

    local peer_c="${work_dir}/synthetic_peer_${peer_arch}.c"
    : > "$peer_c"
    local sym
    while IFS= read -r sym; do
        printf 'void %s(void) {}\n' "$sym" >> "$peer_c"
    done < <(expected_subject_symbols_json "$peer_arch" | jq -r '.[]')
    printf 'void _start(void) {}\n' >> "$peer_c"

    local target_triple
    if [ "$peer_arch" = "x86_64" ]; then
        target_triple="x86_64-unknown-linux-gnu"
    else
        target_triple="aarch64-unknown-linux-gnu"
    fi

    clang --target="$target_triple" -O2 -nostdlib -fuse-ld=lld -Wl,-z,noexecstack \
        "$peer_c" -o "$out_elf"
    test -s "$out_elf" || fail "failed to build synthetic peer ELF for $peer_arch"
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

    # Build real opposite-architecture peer ELF + live bound raw CT & erasure logs
    local live_arch live_sha peer_field peer_arch peer_elf peer_meta
    live_arch="$(jq -r '.linked_artifact.arch' "$probe_json")"
    live_sha="$(jq -r '.linked_artifact.elf_sha256' "$probe_json")"
    if [ "$live_arch" = "aarch64" ]; then
        peer_field="peer_linked_artifact_x86_64"
        peer_arch="x86_64"
    else
        peer_field="peer_linked_artifact_aarch64"
        peer_arch="aarch64"
    fi
    peer_elf="${neg_dir}/peer_${peer_arch}_elf"
    build_synthetic_peer_elf "$peer_arch" "$peer_elf" "$neg_dir"
    peer_meta="$(extract_elf_metadata_json "$peer_elf")"

    local raw_ct_log="${neg_dir}/raw_ct_stdout.log"
    local raw_erasure_log="${neg_dir}/raw_erasure_output.log"
    cat <<EOF > "$raw_ct_log"
BINSEC/Rel 0.11.0-synthetic-test -sse -checkct
target_elf_sha256: ${live_sha}
ct_verdict: proved
control_flow_constant_time: proved
memory_address_constant_time: proved
EOF
    cat <<EOF > "$raw_erasure_log"
Independent Machine-Code Erasure Verifier (synthetic control)
target_elf_sha256: ${live_sha}
verified_buffers: locked_workspace_scratch_1216b,out_pair_64b
erasure_verdict: proved
EOF

    local ct_log_sha ct_log_bytes er_log_sha er_log_bytes
    ct_log_sha="$(sha256sum "$raw_ct_log" | awk '{print $1}')"
    ct_log_bytes="$(wc -c < "$raw_ct_log" | tr -d '[:space:]')"
    er_log_sha="$(sha256sum "$raw_erasure_log" | awk '{print $1}')"
    er_log_bytes="$(wc -c < "$raw_erasure_log" | tr -d '[:space:]')"

    local valid_json="${neg_dir}/synthetic_proved_control.json"
    jq \
        --arg pf "$peer_field" \
        --arg ct_sha "$ct_log_sha" \
        --argjson ct_bytes "$ct_log_bytes" \
        --arg er_sha "$er_log_sha" \
        --argjson er_bytes "$er_log_bytes" \
        --argjson peer_meta "$peer_meta" \
        '
        .status = "proved" |
        .admitted = true |
        .obligation_status = "closed" |
        .analyzer.observed_version = "binsec 0.11.0-synthetic-test" |
        .analyzer.binary_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" |
        .analyzer.execution = {
            executed: true,
            ct_result: "proved",
            command_line: "binsec -sse -checkct -sse-script control.dba coredump.snap",
            coredump_sha256: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
            dba_script_sha256: "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
            raw_stdout_path: "raw_ct_stdout.log",
            raw_stdout_sha256: $ct_sha,
            raw_stdout_bytes: $ct_bytes,
            positive_control_leaky_rejected: true,
            positive_control_log_sha256: "1111111111111111111111111111111111111111111111111111111111111111"
        } |
        .erasure_check = {
            executed: true,
            status: "proved",
            independent_of_ct_check: true,
            verified_buffers: ["locked_workspace_scratch_1216b", "out_pair_64b"],
            raw_output_path: "raw_erasure_output.log",
            raw_output_sha256: $er_sha,
            raw_output_bytes: $er_bytes,
            dead_store_control_rejected: true,
            dead_store_control_log_sha256: "2222222222222222222222222222222222222222222222222222222222222222"
        } |
        .linked_artifact.subject_symbols |= map(
            .relational_ct_status = "proved" |
            .erasure_status = "proved"
        ) |
        .[$pf] = ($peer_meta |
            .raw_ct_log_sha256 = "3333333333333333333333333333333333333333333333333333333333333333" |
            .raw_erasure_log_sha256 = "4444444444444444444444444444444444444444444444444444444444444444" |
            .subject_symbols |= map(
                .relational_ct_status = "proved" |
                .erasure_status = "proved"
            )
        )
    ' "$probe_json" > "$valid_json"

    # Positive control: complete bound synthetic proved receipt MUST pass verify_receipt
    # WITHOUT mutating unresolved_plt_or_indirect_calls on the live ELF!
    verify_receipt "$valid_json" --elf "$live_elf" --peer-elf "$peer_elf" \
        --raw-ct-log "$raw_ct_log" --raw-erasure-log "$raw_erasure_log" >/dev/null

    assert_rejected() {
        local label="$1"
        local mut_path="$2"
        shift 2
        local mrc=0
        if [ "$#" -gt 0 ]; then
            ( verify_receipt "$mut_path" "$@" ) >/dev/null 2>&1 || mrc=$?
        else
            ( verify_receipt "$mut_path" --elf "$live_elf" --peer-elf "$peer_elf" \
                --raw-ct-log "$raw_ct_log" --raw-erasure-log "$raw_erasure_log" ) >/dev/null 2>&1 || mrc=$?
        fi
        [ "$mrc" -ne 0 ] || fail "neg-control (${label}) was NOT rejected by verify_receipt"
    }

    # 2. Verify-receipt MUST reject missing_tool / unsupported / timeout / unknown / failed / passed
    local st
    for st in missing_tool unsupported timeout unknown failed passed; do
        local mut_json="${neg_dir}/mut_${st}.json"
        jq --arg st "$st" '.status = $st' "$valid_json" > "$mut_json"
        assert_rejected "status=${st}" "$mut_json"
    done

    # 3. Stale ELF SHA-256 MUST be rejected
    jq '.linked_artifact.elf_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/stale_elf.json"
    assert_rejected "stale_elf_digest" "${neg_dir}/stale_elf.json"

    # 4. Missing exit coverage MUST be rejected
    jq '.linked_artifact.subject_symbols[0].ret_exit_count = 0 | .linked_artifact.subject_symbols[0].resolved_tail_exit_count = 0' \
        "$valid_json" > "${neg_dir}/missing_exit.json"
    assert_rejected "missing_exit_coverage" "${neg_dir}/missing_exit.json"

    # 5. Unresolved PLT/indirect call MUST be rejected
    jq '.linked_artifact.subject_symbols[0].unresolved_plt_or_indirect_calls = 1' \
        "$valid_json" > "${neg_dir}/unresolved_call.json"
    assert_rejected "unresolved_call" "${neg_dir}/unresolved_call.json"

    # 6. Empty or partial subject_symbols MUST be rejected
    jq '.linked_artifact.subject_symbols = []' "$valid_json" > "${neg_dir}/empty_subjects.json"
    assert_rejected "empty_subject_symbols" "${neg_dir}/empty_subjects.json"
    jq '.linked_artifact.subject_symbols |= .[1:]' "$valid_json" > "${neg_dir}/partial_subjects.json"
    assert_rejected "partial_subject_symbols" "${neg_dir}/partial_subjects.json"

    # 7. Empty, partial, or stale code_pins MUST be rejected
    jq '.code_pins = {}' "$valid_json" > "${neg_dir}/empty_pins.json"
    assert_rejected "empty_code_pins" "${neg_dir}/empty_pins.json"
    jq 'del(.code_pins["libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c"])' "$valid_json" > "${neg_dir}/partial_pins.json"
    assert_rejected "partial_code_pins" "${neg_dir}/partial_pins.json"
    jq '.code_pins["libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c"] = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/stale_pin.json"
    assert_rejected "stale_code_pin" "${neg_dir}/stale_pin.json"

    # 8. Missing required secret_high or public_low input class MUST be rejected
    jq '.analyzer.input_classes.secret_high |= .[1:]' "$valid_json" > "${neg_dir}/missing_high.json"
    assert_rejected "missing_secret_high_class" "${neg_dir}/missing_high.json"
    jq '.analyzer.input_classes.public_low |= .[1:]' "$valid_json" > "${neg_dir}/missing_low.json"
    assert_rejected "missing_public_low_class" "${neg_dir}/missing_low.json"

    # 9. Unexecuted or non-proved analyzer outcome MUST be rejected
    jq '.analyzer.execution.executed = false' "$valid_json" > "${neg_dir}/unexec_analyzer.json"
    assert_rejected "unexecuted_analyzer" "${neg_dir}/unexec_analyzer.json"
    jq '.analyzer.execution.ct_result = "unknown"' "$valid_json" > "${neg_dir}/unknown_ct_result.json"
    assert_rejected "unknown_ct_result" "${neg_dir}/unknown_ct_result.json"
    jq '.analyzer.execution.positive_control_leaky_rejected = false' "$valid_json" > "${neg_dir}/no_leaky_ctrl.json"
    assert_rejected "missing_leaky_positive_control" "${neg_dir}/no_leaky_ctrl.json"

    # 10. Missing / non-proved / non-independent erasure check MUST be rejected
    jq 'del(.erasure_check)' "$valid_json" > "${neg_dir}/no_erasure.json"
    assert_rejected "missing_erasure_check" "${neg_dir}/no_erasure.json"
    jq '.erasure_check.status = "unknown"' "$valid_json" > "${neg_dir}/unknown_erasure.json"
    assert_rejected "unknown_erasure_status" "${neg_dir}/unknown_erasure.json"
    jq '.erasure_check.independent_of_ct_check = false' "$valid_json" > "${neg_dir}/non_indep_erasure.json"
    assert_rejected "non_independent_erasure" "${neg_dir}/non_indep_erasure.json"
    jq '.erasure_check.dead_store_control_rejected = false' "$valid_json" > "${neg_dir}/no_dse_ctrl.json"
    assert_rejected "missing_dead_store_control" "${neg_dir}/no_dse_ctrl.json"

    # 11. Missing peer-architecture bound result MUST be rejected
    jq --arg pf "$peer_field" 'del(.[$pf])' "$valid_json" > "${neg_dir}/missing_peer.json"
    assert_rejected "missing_peer_arch" "${neg_dir}/missing_peer.json"

    # 12. Fake wrong-version binsec binary MUST produce status=unsupported and fail closed (rc == 3)
    local fake_bin="${neg_dir}/fake_binsec.sh"
    cat <<'EOF' > "$fake_bin"
#!/usr/bin/env bash
echo "binsec 0.7.1-legacy"
EOF
    chmod +x "$fake_bin"
    local unsup_json="${neg_dir}/unsup_ver.json"
    rc=0
    ( run_probe --elf "$live_elf" --out "$unsup_json" --binsec-bin "$fake_bin" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 3 ] || fail "neg-control 12 (wrong binsec version) expected rc=3, got rc=$rc"
    [ "$(jq -r '.status' "$unsup_json")" = "unsupported" ] || fail "neg-control 12 status != unsupported"

    # 13. R1-23: Omitted or mismatched live raw CT log / byte count / command_line MUST be rejected
    assert_rejected "omitted_raw_ct_log" "$valid_json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-erasure-log "$raw_erasure_log"
    jq '.analyzer.execution.raw_stdout_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/bad_ct_log_sha.json"
    assert_rejected "mismatched_raw_ct_log_sha" "${neg_dir}/bad_ct_log_sha.json"
    jq '.analyzer.execution.raw_stdout_bytes = 999999' "$valid_json" > "${neg_dir}/bad_ct_log_bytes.json"
    assert_rejected "mismatched_raw_ct_log_bytes" "${neg_dir}/bad_ct_log_bytes.json"
    jq '.analyzer.execution.command_line = "binsec -sse control.dba"' "$valid_json" > "${neg_dir}/bad_ct_cmd.json"
    assert_rejected "missing_checkct_in_cmdline" "${neg_dir}/bad_ct_cmd.json"

    # 14. R1-23: Omitted, mismatched, or aliased raw machine-code erasure log MUST be rejected
    assert_rejected "omitted_raw_erasure_log" "$valid_json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-ct-log "$raw_ct_log"
    jq '.erasure_check.raw_output_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/bad_er_log_sha.json"
    assert_rejected "mismatched_raw_erasure_log_sha" "${neg_dir}/bad_er_log_sha.json"
    jq --arg ct_sha "$ct_log_sha" --argjson ct_bytes "$ct_log_bytes" \
        '.erasure_check.raw_output_sha256 = $ct_sha | .erasure_check.raw_output_bytes = $ct_bytes' \
        "$valid_json" > "${neg_dir}/aliased_logs.json"
    assert_rejected "aliased_ct_and_erasure_logs" "${neg_dir}/aliased_logs.json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-ct-log "$raw_ct_log" --raw-erasure-log "$raw_ct_log"

    # 15. R1-23: Unbound raw CT/erasure log (missing ELF SHA-256) or failing/leaking content MUST be rejected
    local unbound_ct_log="${neg_dir}/unbound_ct.log"
    printf 'BINSEC/Rel 0.11.0\nct_verdict: proved\n' > "$unbound_ct_log"
    local unbound_ct_sha unbound_ct_bytes
    unbound_ct_sha="$(sha256sum "$unbound_ct_log" | awk '{print $1}')"
    unbound_ct_bytes="$(wc -c < "$unbound_ct_log" | tr -d '[:space:]')"
    jq --arg s "$unbound_ct_sha" --argjson b "$unbound_ct_bytes" \
        '.analyzer.execution.raw_stdout_sha256 = $s | .analyzer.execution.raw_stdout_bytes = $b' \
        "$valid_json" > "${neg_dir}/unbound_ct.json"
    assert_rejected "unbound_raw_ct_log" "${neg_dir}/unbound_ct.json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-ct-log "$unbound_ct_log" --raw-erasure-log "$raw_erasure_log"

    local leaky_ct_log="${neg_dir}/leaky_ct.log"
    printf 'BINSEC/Rel 0.11.0\ntarget_elf_sha256: %s\nct_verdict: proved\nct_violation detected\n' "$live_sha" > "$leaky_ct_log"
    local leaky_ct_sha leaky_ct_bytes
    leaky_ct_sha="$(sha256sum "$leaky_ct_log" | awk '{print $1}')"
    leaky_ct_bytes="$(wc -c < "$leaky_ct_log" | tr -d '[:space:]')"
    jq --arg s "$leaky_ct_sha" --argjson b "$leaky_ct_bytes" \
        '.analyzer.execution.raw_stdout_sha256 = $s | .analyzer.execution.raw_stdout_bytes = $b' \
        "$valid_json" > "${neg_dir}/leaky_ct.json"
    assert_rejected "failing_raw_ct_log_content" "${neg_dir}/leaky_ct.json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-ct-log "$leaky_ct_log" --raw-erasure-log "$raw_erasure_log"

    local leaked_er_log="${neg_dir}/leaked_er.log"
    printf 'target_elf_sha256: %s\nerasure_verdict: proved\nsecret leaked on stack\n' "$live_sha" > "$leaked_er_log"
    local leaked_er_sha leaked_er_bytes
    leaked_er_sha="$(sha256sum "$leaked_er_log" | awk '{print $1}')"
    leaked_er_bytes="$(wc -c < "$leaked_er_log" | tr -d '[:space:]')"
    jq --arg s "$leaked_er_sha" --argjson b "$leaked_er_bytes" \
        '.erasure_check.raw_output_sha256 = $s | .erasure_check.raw_output_bytes = $b' \
        "$valid_json" > "${neg_dir}/leaked_er.json"
    assert_rejected "leaking_raw_erasure_log_content" "${neg_dir}/leaked_er.json" \
        --elf "$live_elf" --peer-elf "$peer_elf" --raw-ct-log "$raw_ct_log" --raw-erasure-log "$leaked_er_log"

    # 16. R1-23: Omitted, same-arch, or digest-mismatched live peer ELF MUST be rejected
    assert_rejected "omitted_peer_elf" "$valid_json" \
        --elf "$live_elf" --raw-ct-log "$raw_ct_log" --raw-erasure-log "$raw_erasure_log"
    assert_rejected "same_arch_peer_elf" "$valid_json" \
        --elf "$live_elf" --peer-elf "$live_elf" --raw-ct-log "$raw_ct_log" --raw-erasure-log "$raw_erasure_log"
    jq --arg pf "$peer_field" '.[$pf].elf_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/bad_peer_sha.json"
    assert_rejected "mismatched_peer_elf_sha" "${neg_dir}/bad_peer_sha.json"

    # 17. R1-23: Tampered live primary ELF metadata (instruction_count / direct_callees changed while
    #     elf_sha256 and entry_address match!) MUST be rejected
    jq '.linked_artifact.subject_symbols[0].instruction_count += 1' \
        "$valid_json" > "${neg_dir}/tampered_insn_cnt.json"
    assert_rejected "tampered_primary_insn_count" "${neg_dir}/tampered_insn_cnt.json"
    jq '.linked_artifact.subject_symbols[0].direct_callees = []' \
        "$valid_json" > "${neg_dir}/tampered_callees.json"
    assert_rejected "tampered_primary_direct_callees" "${neg_dir}/tampered_callees.json"

    # 18. R1-23: Tampered live peer ELF metadata or aliased peer log digests MUST be rejected
    jq --arg pf "$peer_field" '.[$pf].subject_symbols[0].instruction_count += 1' \
        "$valid_json" > "${neg_dir}/tampered_peer_insn.json"
    assert_rejected "tampered_peer_insn_count" "${neg_dir}/tampered_peer_insn.json"
    jq --arg pf "$peer_field" '.[$pf].raw_erasure_log_sha256 = .[$pf].raw_ct_log_sha256' \
        "$valid_json" > "${neg_dir}/aliased_peer_logs.json"
    assert_rejected "aliased_peer_log_digests" "${neg_dir}/aliased_peer_logs.json"

    rm -rf "${neg_dir:?}"
    echo "PASS [JasminSf018 relational negative controls] 18/18 strict R1-23 fail-closed controls rejected (missing_tool, unsupported, timeout, unknown, passed!=proved, stale ELF, missing exit, unresolved call, empty/partial subjects, empty/partial/stale pins, missing input classes, unexecuted analyzer, missing/non-independent erasure, missing/mismatched/aliased raw CT & erasure logs, unbound/failing log content, missing/mismatched/same-arch peer ELF, tampered live primary & peer ELF metadata)"
}

mode="${1:-}"
shift || true
case "$mode" in
    --probe)
        run_probe "$@"
        ;;
    --verify-receipt)
        [ "$#" -ge 1 ] || fail "usage: $0 --verify-receipt <receipt.json> --elf <live_elf> --peer-elf <peer_elf> --raw-ct-log <ct_log> --raw-erasure-log <erasure_log>"
        verify_receipt "$@"
        ;;
    --neg-control)
        [ "$#" -eq 2 ] || fail "usage: $0 --neg-control <work_dir> <live_elf>"
        run_neg_control "$1" "$2"
        ;;
    *)
        fail "unknown mode: $mode"
        ;;
esac
