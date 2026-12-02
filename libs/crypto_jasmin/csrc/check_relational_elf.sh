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

expected_subject_symbols_json() {
    local arch="$1"
    case "$arch" in
        aarch64)
            jq -n '[
                "sfj_vault_sign_core_ct",
                "sfj_vault_scalar_mul_base_ct",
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
                "sfj_vault_scalar_mul_base_ct",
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
        "SFJ_ERROR (3, invalid args or DIT readback failure)",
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
            } else if (line ~ /[[:space:]](b|jmp|jmpq)[[:space:]]+/) {
                if (line ~ /<[^>]+>/) {
                    raw_c = line; sub(/^.*</, "", raw_c); sub(/>.*$/, "", raw_c)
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
            callees_json="$(printf '%s' "$callees" | jq -Rc 'split(",")')"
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
            # covering both input classes, all exits, independent erasure check, and seeded leaky control.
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
                    coredump_sha256: "unavailable",
                    dba_script_sha256: "unavailable",
                    positive_control_leaky_rejected: false
                }
            },
            erasure_check: {
                executed: false,
                status: $status,
                independent_of_ct_check: true,
                verified_buffers: [],
                dead_store_control_rejected: false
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
                passed_without_proved_rejected: true,
                stale_elf_digest_rejected: true,
                missing_exit_or_unresolved_call_rejected: true,
                empty_or_partial_subjects_rejected: true,
                empty_or_partial_code_pins_rejected: true,
                stale_code_pin_rejected: true,
                missing_input_class_rejected: true,
                unexecuted_analyzer_rejected: true,
                missing_independent_erasure_rejected: true,
                missing_peer_arch_rejected: true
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

    # 2. Analyzer identity, pinned version, exact required flags, exact non-empty input classes & properties,
    #    and executed analyzer outcome with seeded leaky positive control (R1-23)
    local props_json secret_high_json public_low_json exits_json
    props_json="$(expected_declared_properties_json)"
    secret_high_json="$(expected_secret_high_json)"
    public_low_json="$(expected_public_low_json)"
    exits_json="$(expected_covered_exits_json)"

    jq -e \
        --arg pinned_ver "$PINNED_BINSEC_VERSION" \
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
        (.analyzer.execution.coredump_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.analyzer.execution.dba_script_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.analyzer.execution.positive_control_leaky_rejected == true)
        ' "$receipt_path" >/dev/null || fail "analyzer identity, exact input-class/exit sets, or executed relational CT proof missing/invalid"

    # 3. Independent machine-code secret erasure check (R1-23)
    jq -e '
        (.erasure_check | type == "object") and
        (.erasure_check.executed == true) and
        (.erasure_check.status == "proved") and
        (.erasure_check.independent_of_ct_check == true) and
        (.erasure_check.verified_buffers | type == "array" and length >= 1 and all(type == "string" and length > 0)) and
        (.erasure_check.dead_store_control_rejected == true)
    ' "$receipt_path" >/dev/null || fail "independent machine-code secret erasure check missing or not proved"

    # 4. Live ELF SHA-256 binding & exact non-empty expected subject set for live architecture (R1-23)
    local live_meta live_sha live_arch want_syms
    live_meta="$(extract_elf_metadata_json "$live_elf")"
    live_sha="$(printf '%s' "$live_meta" | jq -r '.elf_sha256')"
    live_arch="$(printf '%s' "$live_meta" | jq -r '.arch')"
    [ "$live_arch" = "aarch64" ] || [ "$live_arch" = "x86_64" ] || fail "unsupported live ELF arch: $live_arch"
    want_syms="$(expected_subject_symbols_json "$live_arch")"

    jq -e \
        --arg live_sha "$live_sha" \
        --arg live_arch "$live_arch" \
        --argjson want_syms "$want_syms" \
        --argjson live_meta "$live_meta" \
        '
        (.linked_artifact | type == "object") and
        (.linked_artifact.elf_sha256 == $live_sha) and
        (.linked_artifact.arch == $live_arch) and
        (.linked_artifact.gnu_stack == "RW_noexec") and
        (.linked_artifact.subject_symbols | type == "array" and length == ($want_syms | length)) and
        (([.linked_artifact.subject_symbols[].symbol] | sort) == ($want_syms | sort)) and
        all(.linked_artifact.subject_symbols[];
            .present_in_elf == true and
            (.instruction_count | type == "number" and . >= 1) and
            (((.ret_exit_count // 0) + (.resolved_tail_exit_count // 0)) >= 1) and
            ((.unresolved_plt_or_indirect_calls // 1) == 0) and
            (.relational_ct_status == "proved") and
            (.erasure_status == "proved")
        ) and
        # Outer vault bridge entrypoints must have explicit ret_exit_count >= 1
        all(.linked_artifact.subject_symbols[] | select(.symbol == "sfj_vault_sign_core_ct" or .symbol == "sfj_vault_scalar_mul_base_ct");
            (.ret_exit_count // 0) >= 1
        ) and
        # Every subject entry_address must match the live linked ELF
        (
            ($live_meta.subject_symbols | map({(.symbol): .entry_address}) | add) as $live_addrs |
            all(.linked_artifact.subject_symbols[]; .entry_address == $live_addrs[.symbol])
        )
        ' "$receipt_path" >/dev/null || fail "live ELF digest, exact subject symbol set, entry addresses, exits, unresolved calls, or per-subject proof status failed"

    # 5. Peer-architecture bound relational artifact completeness (aarch64 <-> x86_64; R1-23)
    local peer_field peer_arch peer_syms
    if [ "$live_arch" = "aarch64" ]; then
        peer_field="peer_linked_artifact_x86_64"
        peer_arch="x86_64"
    else
        peer_field="peer_linked_artifact_aarch64"
        peer_arch="aarch64"
    fi
    peer_syms="$(expected_subject_symbols_json "$peer_arch")"

    jq -e \
        --arg pf "$peer_field" \
        --arg pa "$peer_arch" \
        --argjson ps "$peer_syms" \
        '
        (.[$pf] | type == "object") and
        (.[$pf].arch == $pa) and
        (.[$pf].elf_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.[$pf].gnu_stack == "RW_noexec") and
        (.[$pf].subject_symbols | type == "array" and length == ($ps | length)) and
        (([.[$pf].subject_symbols[].symbol] | sort) == ($ps | sort)) and
        all(.[$pf].subject_symbols[];
            .present_in_elf == true and
            (.instruction_count | type == "number" and . >= 1) and
            (((.ret_exit_count // 0) + (.resolved_tail_exit_count // 0)) >= 1) and
            ((.unresolved_plt_or_indirect_calls // 1) == 0) and
            (.relational_ct_status == "proved") and
            (.erasure_status == "proved")
        )
        ' "$receipt_path" >/dev/null || fail "peer-architecture bound relational proof ($peer_field) missing or incomplete"

    # 6. Exact non-empty code_pins key set + live SHA-256 verification (R1-23)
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

    # 7. Required negative controls attested true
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
        (.negative_controls.missing_peer_arch_rejected == true)
    ' "$receipt_path" >/dev/null || fail "receipt missing required negative_controls attestations"

    echo "PASS [JasminSf018 relational receipt verified] arch=${live_arch} elf_sha256=${live_sha} subjects=$(printf '%s' "$want_syms" | jq 'length') pins=$(printf '%s' "$want_pin_keys" | jq 'length')"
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

    # Build a synthetic COMPLETE "proved" fixture bound to the live ELF to verify
    # positive acceptance first, then mutate one invariant at a time for strict negative controls.
    local live_arch peer_field peer_arch peer_syms_json valid_json
    live_arch="$(jq -r '.linked_artifact.arch' "$probe_json")"
    if [ "$live_arch" = "aarch64" ]; then
        peer_field="peer_linked_artifact_x86_64"
        peer_arch="x86_64"
    else
        peer_field="peer_linked_artifact_aarch64"
        peer_arch="aarch64"
    fi
    peer_syms_json="$(expected_subject_symbols_json "$peer_arch" | jq '[.[] | {
        symbol: .,
        present_in_elf: true,
        entry_address: "0x0000000000001000",
        instruction_count: 64,
        ret_exit_count: 1,
        resolved_tail_exit_count: 0,
        unresolved_plt_or_indirect_calls: 0,
        direct_callees: [],
        relational_ct_status: "proved",
        erasure_status: "proved"
    }]')"
    valid_json="${neg_dir}/synthetic_proved_control.json"
    jq --arg pf "$peer_field" --arg pa "$peer_arch" --argjson ps "$peer_syms_json" '
        .status = "proved" |
        .admitted = true |
        .obligation_status = "closed" |
        .analyzer.observed_version = "binsec 0.11.0-synthetic-test" |
        .analyzer.binary_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" |
        .analyzer.execution = {
            executed: true,
            ct_result: "proved",
            coredump_sha256: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
            dba_script_sha256: "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
            positive_control_leaky_rejected: true
        } |
        .erasure_check = {
            executed: true,
            status: "proved",
            independent_of_ct_check: true,
            verified_buffers: ["vault_stack_frame", "out_rs_scratch"],
            dead_store_control_rejected: true
        } |
        .linked_artifact.subject_symbols |= map(
            .unresolved_plt_or_indirect_calls = 0 |
            .relational_ct_status = "proved" |
            .erasure_status = "proved"
        ) |
        .[$pf] = {
            elf_basename: "peer_test_elf",
            elf_sha256: "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd",
            arch: $pa,
            elf_machine: $pa,
            elf_class: "ELF64",
            gnu_stack: "RW_noexec",
            subject_symbols: $ps
        }
    ' "$probe_json" > "$valid_json"

    # Positive control: complete bound synthetic proved receipt MUST pass verify_receipt
    verify_receipt "$valid_json" "$live_elf" >/dev/null

    assert_rejected() {
        local label="$1"
        local mut_path="$2"
        local mrc=0
        ( verify_receipt "$mut_path" "$live_elf" ) >/dev/null 2>&1 || mrc=$?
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

    # 4. Missing exit coverage (ret_exit_count == 0 and resolved_tail_exit_count == 0) MUST be rejected
    jq '.linked_artifact.subject_symbols[0].ret_exit_count = 0 | .linked_artifact.subject_symbols[0].resolved_tail_exit_count = 0' \
        "$valid_json" > "${neg_dir}/missing_exit.json"
    assert_rejected "missing_exit_coverage" "${neg_dir}/missing_exit.json"

    # 5. Unresolved PLT/indirect call MUST be rejected
    jq '.linked_artifact.subject_symbols[0].unresolved_plt_or_indirect_calls = 1' \
        "$valid_json" > "${neg_dir}/unresolved_call.json"
    assert_rejected "unresolved_call" "${neg_dir}/unresolved_call.json"

    # 6. Empty or partial subject_symbols MUST be rejected (R1-23)
    jq '.linked_artifact.subject_symbols = []' "$valid_json" > "${neg_dir}/empty_subjects.json"
    assert_rejected "empty_subject_symbols" "${neg_dir}/empty_subjects.json"
    jq '.linked_artifact.subject_symbols |= .[1:]' "$valid_json" > "${neg_dir}/partial_subjects.json"
    assert_rejected "partial_subject_symbols" "${neg_dir}/partial_subjects.json"

    # 7. Empty, partial, or stale code_pins MUST be rejected (R1-23)
    jq '.code_pins = {}' "$valid_json" > "${neg_dir}/empty_pins.json"
    assert_rejected "empty_code_pins" "${neg_dir}/empty_pins.json"
    jq 'del(.code_pins["libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c"])' "$valid_json" > "${neg_dir}/partial_pins.json"
    assert_rejected "partial_code_pins" "${neg_dir}/partial_pins.json"
    jq '.code_pins["libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c"] = "0000000000000000000000000000000000000000000000000000000000000000"' \
        "$valid_json" > "${neg_dir}/stale_pin.json"
    assert_rejected "stale_code_pin" "${neg_dir}/stale_pin.json"

    # 8. Missing required secret_high or public_low input class MUST be rejected (R1-23)
    jq '.analyzer.input_classes.secret_high |= .[1:]' "$valid_json" > "${neg_dir}/missing_high.json"
    assert_rejected "missing_secret_high_class" "${neg_dir}/missing_high.json"
    jq '.analyzer.input_classes.public_low |= .[1:]' "$valid_json" > "${neg_dir}/missing_low.json"
    assert_rejected "missing_public_low_class" "${neg_dir}/missing_low.json"

    # 9. Unexecuted or non-proved analyzer outcome MUST be rejected (R1-23)
    jq '.analyzer.execution.executed = false' "$valid_json" > "${neg_dir}/unexec_analyzer.json"
    assert_rejected "unexecuted_analyzer" "${neg_dir}/unexec_analyzer.json"
    jq '.analyzer.execution.ct_result = "unknown"' "$valid_json" > "${neg_dir}/unknown_ct_result.json"
    assert_rejected "unknown_ct_result" "${neg_dir}/unknown_ct_result.json"
    jq '.analyzer.execution.positive_control_leaky_rejected = false' "$valid_json" > "${neg_dir}/no_leaky_ctrl.json"
    assert_rejected "missing_leaky_positive_control" "${neg_dir}/no_leaky_ctrl.json"

    # 10. Missing / non-proved / non-independent erasure check MUST be rejected (R1-23)
    jq 'del(.erasure_check)' "$valid_json" > "${neg_dir}/no_erasure.json"
    assert_rejected "missing_erasure_check" "${neg_dir}/no_erasure.json"
    jq '.erasure_check.status = "unknown"' "$valid_json" > "${neg_dir}/unknown_erasure.json"
    assert_rejected "unknown_erasure_status" "${neg_dir}/unknown_erasure.json"
    jq '.erasure_check.independent_of_ct_check = false' "$valid_json" > "${neg_dir}/non_indep_erasure.json"
    assert_rejected "non_independent_erasure" "${neg_dir}/non_indep_erasure.json"
    jq '.erasure_check.dead_store_control_rejected = false' "$valid_json" > "${neg_dir}/no_dse_ctrl.json"
    assert_rejected "missing_dead_store_control" "${neg_dir}/no_dse_ctrl.json"

    # 11. Missing peer-architecture bound result MUST be rejected (R1-23)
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

    rm -rf "${neg_dir:?}"
    echo "PASS [JasminSf018 relational negative controls] 12/12 strict R1-23 fail-closed controls rejected (missing_tool, unsupported, timeout, unknown, passed!=proved, stale ELF, missing exit, unresolved call, empty/partial subjects, empty/partial/stale pins, missing input classes, unexecuted analyzer, missing/non-independent erasure, missing peer arch)"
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
