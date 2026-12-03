#!/usr/bin/env bash
# ==============================================================================
# Selune v0.4.0 Linked-ELF Relational CT, Erasure & ARM64 DIT Driver
# Requirements: SFC-002, SFC-003, SFC-004, SFC-005, SFC-023, SFC-024, SFC-025,
#               SFC-033, SFC-034, SFC-035
# Closure Target: JasminSf018 / R1-23 / R1-19 (L2 Evidence Ceiling)
#
# Pure bash + jq + awk + sha256sum + readelf + nm + llvm-objdump/objdump + openssl.
# Zero Python dependencies.
#
# Modes:
#   run_linked_rel.sh --elf <elf> --out-dir <dir> [options]
#
# Options:
#   --elf <path>                Target linked native ELF binary (aarch64 or x86_64)
#   --helper-elf <path>         Optional ELF containing SFC-023 portable C helpers
#                               (mbcrypto_ct_mont_mul_mod_u256_ws, mbcrypto_sha256_compress_sw_ws)
#   --out-dir <dir>             Output directory for bundle JSON, logs, PC stubs
#   --out-bundle <path>         Explicit bundle JSON path (default: <out-dir>/host-bundle-<arch>.json)
#   --mode <run|disasm-audit>   Execution mode (default: run)
#   --binsec-bin <path>         Explicit BINSEC/Rel binary path
#   --stage0-receipt <path>     Optional SFC-024 stage-0 qualification receipt JSON
#   --sign-key <pem>            Optional Ed25519 private key PEM to sign bundle
#   --key-id <id>               Signer key ID in SilverfireReleaseEvidence registry
#   --rotation-epoch <epoch>    Key rotation epoch label (default: 2026-Q4)
#   --replay-id <id>            Explicit replay identifier (default: generated UTC+nonce)
#   --dit-stubs-out <path>      Optional path to write generated PC-bound ARM64 DIT stubs
#   --timeout-s <secs>          BINSEC per-check timeout in seconds (default: 300)
#   --sse-depth <N>             BINSEC SSE depth cap (default: 10000000)
#   --allow-probe-status        Exit 0 even when BINSEC is absent/unqualified (bundle still admitted=false)
# ==============================================================================
set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
SPECS_DIR="${SCRIPT_DIR}/specs"
REGISTER_JSON="${SPECS_DIR}/declassification_register.json"
DIT_VERIFIER="${REPO_ROOT}/libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh"

fail() {
    echo "FAIL [run-linked-rel]: $*" >&2
    exit 1
}

require_tool() {
    command -v "$1" >/dev/null 2>&1 || fail "required host tool missing: $1"
}

require_tool jq
require_tool awk
require_tool sha256sum
require_tool readelf
require_tool nm
require_tool openssl

test -s "$REGISTER_JSON" || fail "missing declassification register: $REGISTER_JSON"

# Defaults
ELF_PATH=""
HELPER_ELF_PATH=""
OUT_DIR=""
OUT_BUNDLE=""
MODE="run"
BINSEC_BIN=""
STAGE0_RECEIPT=""
SIGN_KEY=""
KEY_ID=""
ROTATION_EPOCH="2026-Q4"
REPLAY_ID=""
DIT_STUBS_OUT=""
TIMEOUT_S=300
SSE_DEPTH=10000000
ALLOW_PROBE_STATUS=0

usage() {
    sed -n '1,35p' "$0" >&2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --elf) ELF_PATH="$2"; shift 2 ;;
        --helper-elf) HELPER_ELF_PATH="$2"; shift 2 ;;
        --out-dir) OUT_DIR="$2"; shift 2 ;;
        --out-bundle) OUT_BUNDLE="$2"; shift 2 ;;
        --mode) MODE="$2"; shift 2 ;;
        --binsec-bin) BINSEC_BIN="$2"; shift 2 ;;
        --stage0-receipt) STAGE0_RECEIPT="$2"; shift 2 ;;
        --sign-key) SIGN_KEY="$2"; shift 2 ;;
        --key-id) KEY_ID="$2"; shift 2 ;;
        --rotation-epoch) ROTATION_EPOCH="$2"; shift 2 ;;
        --replay-id) REPLAY_ID="$2"; shift 2 ;;
        --dit-stubs-out) DIT_STUBS_OUT="$2"; shift 2 ;;
        --timeout-s) TIMEOUT_S="$2"; shift 2 ;;
        --sse-depth) SSE_DEPTH="$2"; shift 2 ;;
        --allow-probe-status) ALLOW_PROBE_STATUS=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) fail "unknown argument: $1" ;;
    esac
done

test -n "$ELF_PATH" && test -s "$ELF_PATH" || fail "missing or empty --elf binary"
if [ -n "$HELPER_ELF_PATH" ]; then
    test -s "$HELPER_ELF_PATH" || fail "missing or empty --helper-elf binary: $HELPER_ELF_PATH"
fi
[ "$MODE" = "run" ] || [ "$MODE" = "disasm-audit" ] || fail "invalid --mode: $MODE (want run|disasm-audit)"
if [ -z "$OUT_DIR" ] && [ -z "$OUT_BUNDLE" ]; then
    fail "must supply --out-dir or --out-bundle"
fi
if [ -z "$OUT_DIR" ]; then
    OUT_DIR="$(dirname "$OUT_BUNDLE")"
fi
mkdir -p "$OUT_DIR"

if [ -n "$SIGN_KEY" ]; then
    test -s "$SIGN_KEY" || fail "missing or empty --sign-key: $SIGN_KEY"
    test -n "$KEY_ID" || fail "--sign-key requires --key-id"
fi

# Disassembler selection: llvm-objdump supports both aarch64 and x86_64 cleanly
disassemble_elf() {
    local elf="$1"
    local elf_arch="$2"
    local out_file="$3"
    local host_arch
    host_arch="$(uname -m)"
    if command -v llvm-objdump >/dev/null 2>&1; then
        llvm-objdump -d "$elf" > "$out_file"
    elif [ "$elf_arch" = "$host_arch" ] && command -v objdump >/dev/null 2>&1; then
        objdump -d "$elf" > "$out_file"
    else
        fail "llvm-objdump is required to disassemble cross-architecture ELF (elf_arch=$elf_arch host_arch=$host_arch)"
    fi
}

detect_elf_info_json() {
    local elf="$1"
    local elf_sha elf_machine elf_class gnu_stack arch_key
    elf_sha="$(sha256sum "$elf" | awk '{print $1}')"
    elf_machine="$(readelf -h "$elf" | awk -F: '/Machine:/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')"
    elf_class="$(readelf -h "$elf" | awk -F: '/Class:/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')"
    if readelf -W -l "$elf" | grep -q 'GNU_STACK.*RW '; then
        gnu_stack="RW_noexec"
    else
        gnu_stack="non_compliant_or_exec"
    fi
    case "$elf_machine" in
        *AArch64*) arch_key="aarch64" ;;
        *X86-64*|*x86-64*) arch_key="x86_64" ;;
        *) fail "unsupported ELF machine: $elf_machine" ;;
    esac
    jq -n \
        --arg path_basename "$(basename "$elf")" \
        --arg sha256 "$elf_sha" \
        --arg arch "$arch_key" \
        --arg machine "$elf_machine" \
        --arg class "$elf_class" \
        --arg gnu_stack "$gnu_stack" \
        '{
            path_basename: $path_basename,
            sha256: $sha256,
            arch: $arch,
            machine: $machine,
            class: $class,
            gnu_stack: $gnu_stack
        }'
}

# Analyze one symbol from raw llvm-objdump/objdump -d output (with raw hex bytes)
analyze_symbol_disasm_json() {
    local disasm_file="$1"
    local arch="$2"
    local sym="$3"
    awk -v target="$sym" -v arch="$arch" '
    function base_fn(s,    prev) {
        do {
            prev = s
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
        } while (s != prev)
        return s
    }
    function is_arm64_callee_save(reg) {
        return (reg ~ /^x(19|20|21|22|23|24|25|26|27|28|29|30)$/ || reg == "fp" || reg == "lr")
    }
    function is_x86_callee_save(reg) {
        return (reg ~ /^%?r(bx|bp|12|13|14|15)$/)
    }
    BEGIN {
        found = 0; addr = ""; insns = 0; rets = 0; tails = 0; unres = 0
        divs = 0; sp_total = 0; sp_abi = 0; sp_non_abi = 0; simd = 0
        callees = ""
        in_fn = 0
    }
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        fn = $2
        sub(/^</, "", fn)
        sub(/>:$/, "", fn)
        in_fn = (base_fn(fn) == target)
        if (in_fn && !found) {
            found = 1
            addr = "0x" tolower($1)
        }
        next
    }
    in_fn && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/ {
        line = $0
        # Both llvm-objdump -d and GNU objdump -d separate raw instruction bytes
        # from the mnemonic with a literal tab; continuation hex lines lack a tab.
        if (index(line, "\t") == 0) next
        sub(/^[^\t]+\t/, "", line)
        sub(/\/\/.*$/, "", line)
        sub(/[[:space:]]+#.*$/, "", line)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        if (line == "" || line ~ /^\./) next

        insns++
        n = split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])
        rest = line
        sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

        # Variable-latency division instruction check (SFC-002)
        if (arch == "aarch64" && (op == "udiv" || op == "sdiv")) {
            divs++
        } else if (arch == "x86_64" && (op ~ /^i?div[bwlq]?$/)) {
            divs++
        }

        # Stack store vs ABI callee-save classification (SFC-001 / SFC-003 / SFC-023)
        if (arch == "aarch64") {
            if ((op ~ /^(str|stp|stur|strb|strh|strw)$/) && (rest ~ /\[sp([,\]])/)) {
                sp_total++
                # Check if operands before [sp are exclusively callee-saved x19..x30
                ops_pre = rest
                sub(/,?[[:space:]]*\[sp.*$/, "", ops_pre)
                gsub(/[[:space:]]/, "", ops_pre)
                rn = split(ops_pre, regs, /,/)
                all_cs = (rn > 0 ? 1 : 0)
                for (k = 1; k <= rn; k++) {
                    if (!is_arm64_callee_save(regs[k])) all_cs = 0
                }
                if (all_cs) sp_abi++; else sp_non_abi++
            }
            if (op ~ /^(fmov|fadd|fsub|fmul|ld1|st1|movi|eor|orr|add|sub|ldr|str|ldp|stp)$/ &&
                rest ~ /(^|[[:space:],\[])([vqdsh][0-9]+)(\.|,|$|\])/) {
                simd++
            }
        } else {
            if (op == "push" || op == "pushq") {
                sp_total++
                r1 = rest; gsub(/[[:space:]]/, "", r1)
                if (is_x86_callee_save(r1)) sp_abi++; else sp_non_abi++
            } else if ((op ~ /^mov[bwlq]?$/ || op ~ /^v?movdqu$/ || op ~ /^v?movaps$/ || op ~ /^v?movups$/) &&
                       (rest ~ /,[[:space:]]*(-?0x[0-9a-fA-F]+|-?[0-9]+)?\(%(rsp|rbp)\)/ || rest ~ /\[(rsp|rbp)/)) {
                sp_total++
                sp_non_abi++
            }
            if (rest ~ /(^|[^a-zA-Z0-9_])%?[xyz]mm[0-9]+/) {
                simd++
            }
        }

        # Exits, calls, and unresolved indirect/PLT transfers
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
            }
        }
    }
    END {
        printf "%d|%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s\n", \
            found, addr, insns, rets, tails, unres, divs, sp_total, sp_abi, sp_non_abi, simd, callees
    }' "$disasm_file" | {
        IFS='|' read -r found addr insns rets tails unres divs sp_total sp_abi sp_non_abi simd callees_csv
        local callees_json="[]"
        if [ -n "${callees_csv:-}" ]; then
            callees_json="$(printf '%s' "$callees_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        jq -n \
            --arg symbol "$sym" \
            --argjson present "$([ "${found:-0}" -eq 1 ] && echo true || echo false)" \
            --arg entry_address "${addr:-}" \
            --argjson instruction_count "${insns:-0}" \
            --argjson ret_exit_count "${rets:-0}" \
            --argjson resolved_tail_exit_count "${tails:-0}" \
            --argjson unresolved_calls "${unres:-0}" \
            --argjson variable_latency_div_count "${divs:-0}" \
            --argjson stack_store_total "${sp_total:-0}" \
            --argjson abi_callee_save_stores "${sp_abi:-0}" \
            --argjson non_prologue_stack_spills "${sp_non_abi:-0}" \
            --argjson simd_insn_count "${simd:-0}" \
            --argjson direct_callees "$callees_json" \
            '{
                symbol: $symbol,
                present: $present,
                entry_address: $entry_address,
                instruction_count: $instruction_count,
                ret_exit_count: $ret_exit_count,
                resolved_tail_exit_count: $resolved_tail_exit_count,
                unresolved_calls: $unresolved_calls,
                variable_latency_div_count: $variable_latency_div_count,
                stack_store_total: $stack_store_total,
                abi_callee_save_stores: $abi_callee_save_stores,
                non_prologue_stack_spills: $non_prologue_stack_spills,
                simd_insn_count: $simd_insn_count,
                direct_callees: $direct_callees
            }'
    }
}

# Extract exact PC-bound ARM64 DIT instructions and check for unapproved sysregs
extract_arm64_dit_audit_json() {
    local disasm_file="$1"
    local stub_cfg_out="$2"
    local elf="$3"

    local dit_lines_file
    dit_lines_file="$(mktemp "${TMPDIR:-/tmp}/c04-dit-scan.XXXXXX")"
    trap 'rm -f "${dit_lines_file:?}"' RETURN

    # Scan all subject functions in the ELF for mrs/msr/isb instructions
    awk '
    function base_fn(s,    prev) {
        do {
            prev = s
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
        } while (s != prev)
        return s
    }
    function is_dit_owner(fn) {
        return (fn == "sfj_arm_dit_enter" || fn == "sfj_arm_dit_is_active" || fn == "sfj_arm_dit_leave")
    }
    function is_subject_fn(fn) {
        return (fn ~ /^sfj_(vault_sign_core_ct|vault_sign_core_ct_ws|vault_scalar_mul_base_ct|vault_scalar_mul_base_ct_ws|sign_attempt_v1|k1_sign_core_ct_arm|p256_sign_core_ct_arm|k1_scalar_mul_base_ct_arm|p256_scalar_mul_base_ct_arm|arm_dit_)/)
    }
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        cur_fn = $2
        sub(/^</, "", cur_fn)
        sub(/>:$/, "", cur_fn)
        cur_fn = base_fn(cur_fn)
        in_subj = is_subject_fn(cur_fn)
        next
    }
    in_subj && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]{8}[[:space:]]+/ {
        pc = $1; sub(/:$/, "", pc); pc = "0x" tolower(pc)
        word_hex = tolower($2)
        word = strtonum("0x" word_hex)
        # Strip pc and word to get mnemonic/operands
        line = $0
        sub(/^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]{8}[[:space:]]+/, "", line)
        sub(/\/\/.*$/, "", line)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])

        if (op == "mrs" || op == "msr" || op == "isb") {
            owner_ok = is_dit_owner(cur_fn) ? 1 : 0
            kind = "unapproved_sysreg"
            reg = ""
            # Exact 32-bit ARM64 machine encoding classification:
            #   mrs x<Rt>, DIT   => (word & 0xffffffe0) == 0xd53b42a0
            #   msr DIT, x<Rt>   => (word & 0xffffffe0) == 0xd51b42a0
            #   msr DIT, #0x1    => word == 0xd503415f
            #   msr DIT, #0x0    => word == 0xd503405f
            #   isb              => word == 0xd5033fdf
            masked = and(word, 0xffffffe0)
            rt = and(word, 0x1f)
            if (masked == 0xd53b42a0) {
                kind = "mrs_dit"
                reg = (rt == 31 ? "xzr" : "x" rt)
            } else if (masked == 0xd51b42a0) {
                kind = "msr_dit_reg"
                reg = (rt == 31 ? "xzr" : "x" rt)
            } else if (word == 0xd503415f) {
                kind = "msr_dit_imm1"
            } else if (word == 0xd503405f) {
                kind = "msr_dit_imm0"
            } else if (word == 0xd5033fdf) {
                kind = "isb_sy"
            } else if (masked == 0xd53b4200) {
                kind = "mrs_nzcv_clang_carry"
                reg = (rt == 31 ? "xzr" : "x" rt)
            } else if (masked == 0xd51b4200) {
                kind = "msr_nzcv_clang_carry"
                reg = (rt == 31 ? "xzr" : "x" rt)
            }
            approved = (owner_ok == 1 && (kind == "mrs_dit" || kind == "msr_dit_reg" || kind == "msr_dit_imm1" || kind == "msr_dit_imm0" || kind == "isb_sy")) ? 1 : 0
            printf "%s|%s|0x%s|%s|%s|%d|%s\n", pc, cur_fn, word_hex, kind, reg, approved, line
        }
    }' "$disasm_file" > "$dit_lines_file"

    # Generate exact PC-bound BINSEC/Rel stub file (ONLY approved PCs, NEVER blanket opcodes)
    {
        echo "# Auto-generated PC-bound ARMv8.4-DIT architectural stub table (SFC-004 / SFC-024)"
        echo "# Bound ELF: $(basename "$elf") sha256=$(sha256sum "$elf" | awk '{print $1}')"
        echo "# Policy: EXACT ELF PC bindings only; zero wildcard opcodes; zero silent havoc."
        echo ""
        while IFS='|' read -r pc fn word kind reg approved mnem; do
            [ -n "$pc" ] || continue
            [ "$approved" -eq 1 ] || continue
            local pc_num next_pc
            pc_num=$((pc))
            next_pc="$(printf '0x%x' $((pc_num + 4)))"
            case "$kind" in
                mrs_dit)
                    echo "# ${fn} @ ${pc}: ${word} (${mnem})"
                    echo "replace ${pc} by"
                    if [ "$reg" != "xzr" ]; then
                        echo "  ${reg}<64> := pstate_dit & 0x0000000001000000<64>"
                    fi
                    echo "  jump at ${next_pc}"
                    echo "end"
                    echo ""
                    ;;
                msr_dit_reg)
                    echo "# ${fn} @ ${pc}: ${word} (${mnem})"
                    echo "replace ${pc} by"
                    if [ "$reg" = "xzr" ]; then
                        echo "  pstate_dit<64> := 0x0000000000000000<64>"
                    else
                        echo "  pstate_dit<64> := ${reg}<64> & 0x0000000001000000<64>"
                    fi
                    echo "  jump at ${next_pc}"
                    echo "end"
                    echo ""
                    ;;
                msr_dit_imm1)
                    echo "# ${fn} @ ${pc}: ${word} (${mnem})"
                    echo "replace ${pc} by"
                    echo "  pstate_dit<64> := 0x0000000001000000<64>"
                    echo "  jump at ${next_pc}"
                    echo "end"
                    echo ""
                    ;;
                msr_dit_imm0)
                    echo "# ${fn} @ ${pc}: ${word} (${mnem})"
                    echo "replace ${pc} by"
                    echo "  pstate_dit<64> := 0x0000000000000000<64>"
                    echo "  jump at ${next_pc}"
                    echo "end"
                    echo ""
                    ;;
                isb_sy)
                    echo "# ${fn} @ ${pc}: ${word} (${mnem})"
                    echo "replace ${pc} by"
                    echo "  jump at ${next_pc}"
                    echo "end"
                    echo ""
                    ;;
            esac
        done < "$dit_lines_file"
    } > "$stub_cfg_out"

    local stubs_sha
    stubs_sha="$(sha256sum "$stub_cfg_out" | awk '{print $1}')"

    local dit_linked_ok=false
    local dit_linked_note="verify_arm64_ct_asm.sh not present"
    if [ -x "$DIT_VERIFIER" ]; then
        local dit_out
        if dit_out="$("$DIT_VERIFIER" --dit-linked "$elf" 2>&1)"; then
            dit_linked_ok=true
            dit_linked_note="$(printf '%s' "$dit_out" | tr '\n' ' ' | sed 's/[[:space:]]\+/ /g; s/ $//')"
        else
            dit_linked_ok=false
            dit_linked_note="$(printf '%s' "$dit_out" | tail -n 3 | tr '\n' ' ' | sed 's/[[:space:]]\+/ /g; s/ $//')"
        fi
    fi

    local stubs_json="[]"
    local unapproved=0
    local nzcv_cnt=0
    local mrs_cnt=0
    local msr_cnt=0
    local isb_cnt=0
    while IFS='|' read -r pc fn word kind reg approved mnem; do
        [ -n "$pc" ] || continue
        if [ "$approved" -eq 1 ]; then
            case "$kind" in
                mrs_dit) mrs_cnt=$((mrs_cnt + 1)) ;;
                msr_dit_*) msr_cnt=$((msr_cnt + 1)) ;;
                isb_sy) isb_cnt=$((isb_cnt + 1)) ;;
            esac
            local entry
            entry="$(jq -n \
                --arg pc "$pc" \
                --arg symbol "$fn" \
                --arg word "$word" \
                --arg kind "$kind" \
                --arg reg "$reg" \
                --arg mnemonic "$mnem" \
                '{pc: $pc, symbol: $symbol, word: $word, kind: $kind, reg: $reg, mnemonic: $mnemonic, approved_owner: true}')"
            stubs_json="$(printf '%s' "$stubs_json" | jq --argjson e "$entry" '. + [$e]')"
        elif [ "$kind" = "mrs_nzcv_clang_carry" ] || [ "$kind" = "msr_nzcv_clang_carry" ]; then
            nzcv_cnt=$((nzcv_cnt + 1))
        else
            unapproved=$((unapproved + 1))
        fi
    done < "$dit_lines_file"

    jq -n \
        --argjson dit_linked_verifier_passed "$dit_linked_ok" \
        --arg dit_linked_verifier_summary "$dit_linked_note" \
        --argjson mrs_dit_count "$mrs_cnt" \
        --argjson msr_dit_count "$msr_cnt" \
        --argjson isb_count "$isb_cnt" \
        --argjson nzcv_clang_carry_sysreg_count "$nzcv_cnt" \
        --argjson unapproved_dit_or_sysreg_count "$unapproved" \
        --arg pc_bound_stubs_sha256 "$stubs_sha" \
        --arg pc_bound_stubs_path "$(basename "$stub_cfg_out")" \
        --argjson pc_bound_stubs "$stubs_json" \
        '{
            dit_linked_verifier_passed: $dit_linked_verifier_passed,
            dit_linked_verifier_summary: $dit_linked_verifier_summary,
            mrs_dit_count: $mrs_dit_count,
            msr_dit_count: $msr_dit_count,
            isb_count: $isb_count,
            nzcv_clang_carry_sysreg_count: $nzcv_clang_carry_sysreg_count,
            unapproved_dit_or_sysreg_count: $unapproved_dit_or_sysreg_count,
            pc_bound_stubs_path: $pc_bound_stubs_path,
            pc_bound_stubs_sha256: $pc_bound_stubs_sha256,
            pc_bound_stubs: $pc_bound_stubs
        }'
}

# Collect exact SHA-256 digests of all specification files under tools/binsec/specs/
collect_spec_digests_json() {
    local arch="$1"
    local files=(
        "declassification_register.json"
        "sfc002_trace_equiv_${arch}.cfg"
        "sfc003_stack_erasure_${arch}.cfg"
        "sfc034_register_erasure_${arch}.cfg"
        "sfc035_workspace_erasure_${arch}.cfg"
        "sfc023_portable_helpers_${arch}.cfg"
    )
    if [ "$arch" = "aarch64" ]; then
        files+=("sfc004_dit_restore_aarch64.cfg" "sfc004_dit_pc_stubs.template.cfg")
    fi
    local obj="{}"
    local f
    for f in "${files[@]}"; do
        local full="${SPECS_DIR}/${f}"
        test -s "$full" || fail "missing spec file: $full"
        local d
        d="$(sha256sum "$full" | awk '{print $1}')"
        obj="$(printf '%s' "$obj" | jq --arg k "tools/binsec/specs/${f}" --arg v "$d" '. + {($k): $v}')"
    done
    printf '%s' "$obj"
}

# Parse raw BINSEC/Rel 0.11.3 stdout+stderr strictly (SFC-024 fail-closed)
classify_binsec_log() {
    local log_file="$1"
    local rc="$2"
    local stubs_json="$3"
    local require_erasure="${4:-0}"

    if [ ! -s "$log_file" ]; then
        echo "tool-error|empty analyzer log"
        return 0
    fi
    if [ "$rc" -eq 124 ]; then
        echo "timeout|wall-clock timeout reached"
        return 0
    fi
    if grep -iEq '\[sse:fatal\]|Fatal error:|Parse error' "$log_file"; then
        echo "tool-error|BINSEC/Rel fatal/parse error (non-admissible even if checkct printed secure)"
        return 0
    fi
    if grep -iEq 'Program status is[[:space:]]*:[[:space:]]*insecure|\b(ct_violation|insecure|leaked|dead_store_eliminated|counterexample|disproved)\b' "$log_file"; then
        echo "disproved|analyzer reported security violation or leak"
        return 0
    fi
    if grep -iEq 'Assertion failed|failed assertions[[:space:]]+[1-9][0-9]*' "$log_file"; then
        echo "disproved|postcondition assertion failed"
        return 0
    fi
    if grep -iEq '\[sse:error\]|Cut path [0-9]|uninterpreted|cannot decode|decoding error|undecoded|unknown instruction|unhandled instruction|unmodeled|unsupported|havoc|skipped instruction' "$log_file"; then
        echo "unsupported|analyzer encountered unmodeled, uninterpreted, or unsupported instruction"
        return 0
    fi
    if grep -v '^command:' "$log_file" | grep -iEq 'Program status is[[:space:]]*:[[:space:]]*unknown|Exploration is incomplete|pending paths[[:space:]]+[1-9][0-9]*|discontinued paths[[:space:]]+[1-9][0-9]*|unknown[[:space:]]+[1-9][0-9]*|\b(timeout|timed out|max depth|cut by depth|incomplete|cancelled)\b'; then
        echo "unknown|analyzer reported incomplete, pending, discontinued, timeout, or unknown status"
        return 0
    fi
    # Check any stubbed PC lines are strictly within approved PC-bound DIT stubs
    local stub_pc
    while IFS= read -r stub_pc; do
        [ -n "$stub_pc" ] || continue
        local norm_pc
        norm_pc="$(printf '0x%x' "$((stub_pc))")"
        if ! printf '%s' "$stubs_json" | jq -e --arg pc "$norm_pc" 'any(.[]; .pc == $pc and .approved_owner == true)' >/dev/null 2>&1; then
            echo "unsupported|unapproved stubbed PC ${norm_pc} outside verified PC-bound DIT table"
            return 0
        fi
    done < <(grep -iEo 'stubbed[[:space:]]+pc[[:space:]]+0x[0-9a-fA-F]+' "$log_file" | awk '{print $NF}' || true)

    # Require non-vacuous execution (at least 1 visited path covering >= 1 instruction)
    if ! grep -iEq '\[checkct:info\][[:space:]]+[1-9][0-9]*[[:space:]]+visited path(s)? covering [1-9][0-9]* instruction' "$log_file"; then
        echo "incomplete|zero visited paths or zero visited instructions (vacuous run rejected)"
        return 0
    fi
    if [ "$require_erasure" -eq 1 ]; then
        local er_line er_pass er_tot
        er_line="$(grep -iE '\[checkct:info\][[:space:]]+[0-9]+[[:space:]]*/[[:space:]]*[0-9]+[[:space:]]+secret erasure checks pass' "$log_file" | tail -n 1 || true)"
        if [ -z "$er_line" ]; then
            echo "incomplete|missing secret erasure check summary line"
            return 0
        fi
        er_pass="$(printf '%s' "$er_line" | awk '{print $2}')"
        er_tot="$(printf '%s' "$er_line" | awk '{print $4}')"
        if [ "${er_tot:-0}" -lt 1 ] || [ "${er_pass:-0}" -ne "${er_tot:-0}" ]; then
            echo "disproved|secret erasure checks incomplete or failed (${er_pass:-0}/${er_tot:-0})"
            return 0
        fi
    fi

    if [ "$rc" -eq 0 ] && grep -iEq 'Program status is[[:space:]]*:[[:space:]]*secure' "$log_file"; then
        echo "proved|BINSEC/Rel exhaustive check proved secure"
        return 0
    fi
    echo "failed|analyzer exited rc=${rc} without explicit secure proof marker"
}

# ==============================================================================
# Main Execution Flow
# ==============================================================================

ELF_INFO_JSON="$(detect_elf_info_json "$ELF_PATH")"
ELF_ARCH="$(printf '%s' "$ELF_INFO_JSON" | jq -r '.arch')"
ELF_SHA="$(printf '%s' "$ELF_INFO_JSON" | jq -r '.sha256')"

if [ -z "$OUT_BUNDLE" ]; then
    OUT_BUNDLE="${OUT_DIR}/host-bundle-${ELF_ARCH}.json"
fi

TMP_WORK="$(mktemp -d "${TMPDIR:-/tmp}/c04-rel-driver.XXXXXX")"
cleanup() {
    rm -rf "${TMP_WORK:?}"
}
trap cleanup EXIT

DISASM_FILE="${TMP_WORK}/primary.disasm"
disassemble_elf "$ELF_PATH" "$ELF_ARCH" "$DISASM_FILE"

# Audit all expected subject symbols for this architecture
mapfile -t SUBJECT_SYMS < <(jq -r --arg a "$ELF_ARCH" '.subject_symbols[$a].signing_core[]' "$REGISTER_JSON")

SYMS_JSON="[]"
TOTAL_PRESENT=0
TOTAL_EXPECTED="${#SUBJECT_SYMS[@]}"
TOTAL_DIVS=0
TOTAL_UNRES=0
TOTAL_NON_ABI_SPILLS=0
MISSING_SYMS=0

for sym in "${SUBJECT_SYMS[@]}"; do
    sym_meta="$(analyze_symbol_disasm_json "$DISASM_FILE" "$ELF_ARCH" "$sym")"
    SYMS_JSON="$(printf '%s' "$SYMS_JSON" | jq --argjson s "$sym_meta" '. + [$s]')"
    if [ "$(printf '%s' "$sym_meta" | jq -r '.present')" = "true" ]; then
        TOTAL_PRESENT=$((TOTAL_PRESENT + 1))
    else
        MISSING_SYMS=$((MISSING_SYMS + 1))
    fi
    TOTAL_DIVS=$((TOTAL_DIVS + $(printf '%s' "$sym_meta" | jq -r '.variable_latency_div_count')))
    TOTAL_UNRES=$((TOTAL_UNRES + $(printf '%s' "$sym_meta" | jq -r '.unresolved_calls')))
    TOTAL_NON_ABI_SPILLS=$((TOTAL_NON_ABI_SPILLS + $(printf '%s' "$sym_meta" | jq -r '.non_prologue_stack_spills')))
done

# Optional SFC-023 portable C helpers audit
HELPER_AUDIT_JSON="null"
if [ -n "$HELPER_ELF_PATH" ]; then
    HELPER_INFO_JSON="$(detect_elf_info_json "$HELPER_ELF_PATH")"
    HELPER_ARCH="$(printf '%s' "$HELPER_INFO_JSON" | jq -r '.arch')"
    [ "$HELPER_ARCH" = "$ELF_ARCH" ] || fail "--helper-elf arch ($HELPER_ARCH) != --elf arch ($ELF_ARCH)"
    HELPER_DISASM="${TMP_WORK}/helper.disasm"
    disassemble_elf "$HELPER_ELF_PATH" "$HELPER_ARCH" "$HELPER_DISASM"
    mapfile -t HELPER_SYMS < <(jq -r --arg a "$ELF_ARCH" '.subject_symbols[$a].portable_helpers_sfc023[]' "$REGISTER_JSON")
    HELPER_SYMS_JSON="[]"
    for hsym in "${HELPER_SYMS[@]}"; do
        hmeta="$(analyze_symbol_disasm_json "$HELPER_DISASM" "$HELPER_ARCH" "$hsym")"
        HELPER_SYMS_JSON="$(printf '%s' "$HELPER_SYMS_JSON" | jq --argjson s "$hmeta" '. + [$s]')"
    done
    HELPER_AUDIT_JSON="$(jq -n \
        --argjson elf "$HELPER_INFO_JSON" \
        --argjson symbols "$HELPER_SYMS_JSON" \
        '{elf: $elf, symbols: $symbols}')"
fi

# ARM64 DIT disassembly audit & exact PC-bound stub generation (SFC-004 / SFC-025)
DIT_STUBS_FILE="${DIT_STUBS_OUT:-${OUT_DIR}/dit_pc_stubs_${ELF_ARCH}.cfg}"
if [ "$ELF_ARCH" = "aarch64" ]; then
    DIT_AUDIT_JSON="$(extract_arm64_dit_audit_json "$DISASM_FILE" "$DIT_STUBS_FILE" "$ELF_PATH")"
    DIT_PC_STUBS_JSON="$(printf '%s' "$DIT_AUDIT_JSON" | jq '.pc_bound_stubs')"
    DIT_PC_STUBS_SHA="$(printf '%s' "$DIT_AUDIT_JSON" | jq -r '.pc_bound_stubs_sha256')"
else
    DIT_AUDIT_JSON="$(jq -n '{
        applicable: false,
        x86_64_doitm_note: "x86-64 has no PSTATE.DIT; DOITM posture recorded under A4_HardwareMicroarch outside SFC-004 closure",
        unapproved_dit_or_sysreg_count: 0,
        pc_bound_stubs_sha256: "none",
        pc_bound_stubs: []
    }')"
    DIT_PC_STUBS_JSON="[]"
    DIT_PC_STUBS_SHA="none"
fi

SPECS_JSON="$(collect_spec_digests_json "$ELF_ARCH")"

# Detect BINSEC/Rel binary and version
RESOLVED_BINSEC=""
if [ -n "$BINSEC_BIN" ]; then
    if [ -x "$BINSEC_BIN" ]; then
        RESOLVED_BINSEC="$BINSEC_BIN"
    fi
elif command -v binsec >/dev/null 2>&1; then
    RESOLVED_BINSEC="$(command -v binsec)"
fi

BINSEC_PRESENT=0
BINSEC_VERSION="unavailable"
BINSEC_SHA="unavailable"
BINSEC_HAS_CHECKCT=0
if [ -n "$RESOLVED_BINSEC" ]; then
    BINSEC_PRESENT=1
    BINSEC_SHA="$(sha256sum "$RESOLVED_BINSEC" | awk '{print $1}')"
    BINSEC_VERSION="$("$RESOLVED_BINSEC" -version 2>&1 | head -n 1 | tr -d '\r' || echo unknown)"
    if "$RESOLVED_BINSEC" -help 2>&1 | grep -q 'checkct'; then
        BINSEC_HAS_CHECKCT=1
    fi
fi

STAGE0_QUALIFIED=false
STAGE0_SHA="unavailable"
if [ -n "$STAGE0_RECEIPT" ] && [ -s "$STAGE0_RECEIPT" ]; then
    STAGE0_SHA="$(sha256sum "$STAGE0_RECEIPT" | awk '{print $1}')"
    if jq -e '
        ((.schema == "silverfire.sfc024.stage0-tool-qual.v1") and
         (.stage0_summary.binsec_stage0_qualified_both_hosts == true) and
         ((.stage0_summary.total_failed // 1) == 0) and
         ((.stage0_summary.total_passed // 0) >= 1)) or
        ((.schema == "silverfire.binsec.stage0-run.v1") and
         (.stage0_qualified == true) and
         ((.fail_count // 1) == 0) and
         ((.pass_count // 0) >= 1)) or
        ((.admitted == true) and (.status == "proved"))
    ' "$STAGE0_RECEIPT" >/dev/null 2>&1; then
        STAGE0_QUALIFIED=true
    fi
fi

# Determine execution status (strictly fail-closed)
OVERALL_STATUS="missing_tool"
STATUS_REASON=""
ADMITTED=false

make_unexecuted_check() {
    local check_status="$1"
    local spec_rel="$2"
    local spec_sha
    spec_sha="$(printf '%s' "$SPECS_JSON" | jq -r --arg k "$spec_rel" '.[$k] // "unavailable"')"
    jq -n \
        --arg status "$check_status" \
        --arg spec_path "$spec_rel" \
        --arg spec_sha256 "$spec_sha" \
        '{
            status: $status,
            spec_path: $spec_path,
            spec_sha256: $spec_sha256,
            command_line: "unavailable",
            raw_log_path: "unavailable",
            raw_log_sha256: "unavailable",
            raw_log_bytes: 0,
            unmodeled_instructions: []
        }'
}

run_binsec_single_check() {
    local check_id="$1"
    local spec_template="$2"
    local entry_sym="$3"
    local curve_id="$4"
    local dit_entry_val="$5"
    local hwcap_val="$6"
    local log_out="$7"
    local stats_out="$8"

    local inst_cfg="${TMP_WORK}/${check_id}.cfg"
    # Extract exact ret/retq instruction PCs of entry_sym from live ELF disassembly
    # so erasure checks exclude ONLY caller-owned persistent read-only vault inputs (d, k)
    # while checking 100% of transient stack, registers, heap, and workspace memory.
    local ret_hooks_file="${TMP_WORK}/${check_id}_rethooks.cfg"
    awk -v target="$entry_sym" '
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        fn = $2; sub(/^</, "", fn); sub(/>:$/, "", fn)
        in_t = (fn == target)
        next
    }
    in_t && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/ {
        if (index($0, "\t") == 0) next
        pc = $1; sub(/:$/, "", pc)
        line = $0; sub(/^[^\t]+\t/, "", line)
        split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])
        if (op == "ret" || op == "retq" || op == "retaa" || op == "retab") {
            printf "hook 0x%s with\n  @[0x0000000020003000<64>, 32] := 0<256>\n  @[0x0000000020004000<64>, 32] := 0<256>\nend\n", tolower(pc)
        }
    }' "$DISASM_FILE" > "$ret_hooks_file"

    sed \
        -e "s|@ENTRY_SYMBOL@|${entry_sym}|g" \
        -e "s|@HELPER_SYMBOL@|${entry_sym}|g" \
        -e "s|@CURVE_ID@|${curve_id}|g" \
        -e "s|@DIT_ENTRY_VAL@|${dit_entry_val}|g" \
        -e "s|@HWCAP_DIT_ENABLED@|${hwcap_val}|g" \
        -e "s|@ADX_BMI2_ENABLED@|1|g" \
        -e "s|@SSE_DEPTH@|${SSE_DEPTH}|g" \
        -e "s|@SSE_TIMEOUT@|${TIMEOUT_S}|g" \
        "$spec_template" | awk -v hf="$ret_hooks_file" '
        /@VAULT_RET_EXCLUSION_HOOKS@/ {
            while ((getline hl < hf) > 0) print hl
            close(hf)
            next
        }
        { print }
    ' > "$inst_cfg"

    local script_arg="$inst_cfg"
    if [ "$ELF_ARCH" = "aarch64" ] && [ -s "$DIT_STUBS_FILE" ]; then
        script_arg="${inst_cfg},${DIT_STUBS_FILE}"
    fi
    local -a cmd=(
        "$RESOLVED_BINSEC" -sse -checkct
        -checkct-features control-flow,memory-access,dividend,divisor
        -smt-solver bitwuzla:smtlib
        -sse-script "$script_arg"
        -sse-missing-symbol error
        -sse-depth "$SSE_DEPTH"
        -sse-timeout "$TIMEOUT_S"
        -checkct-stats-file "$stats_out"
        "$ELF_PATH"
    )

    local req_erasure=0
    case "$check_id" in
        *erasure*) req_erasure=1 ;;
    esac

    local rc=0
    {
        echo "# selune-binsec-rel-log v1"
        echo "check_id: ${check_id}"
        echo "elf_basename: $(basename "$ELF_PATH")"
        echo "elf_sha256: ${ELF_SHA}"
        echo "arch: ${ELF_ARCH}"
        echo "entry_symbol: ${entry_sym}"
        echo "spec_sha256: $(sha256sum "$spec_template" | awk '{print $1}')"
        echo "command: ${cmd[*]}"
    } > "$log_out"

    timeout --kill-after=10 "${TIMEOUT_S}" "${cmd[@]}" >> "$log_out" 2>&1 || rc=$?
    local verdict_pair verdict detail
    verdict_pair="$(classify_binsec_log "$log_out" "$rc" "$DIT_PC_STUBS_JSON" "$req_erasure")"
    verdict="${verdict_pair%%|*}"
    detail="${verdict_pair#*|}"
    echo "verdict: ${verdict}" >> "$log_out"
    echo "verdict_detail: ${detail}" >> "$log_out"

    local log_sha log_bytes stats_sha
    log_sha="$(sha256sum "$log_out" | awk '{print $1}')"
    log_bytes="$(wc -c < "$log_out" | tr -d '[:space:]')"
    stats_sha="none"
    if [ -s "$stats_out" ]; then
        stats_sha="$(sha256sum "$stats_out" | awk '{print $1}')"
    fi

    jq -n \
        --arg status "$verdict" \
        --arg detail "$detail" \
        --arg spec_path "tools/binsec/specs/$(basename "$spec_template")" \
        --arg spec_sha256 "$(sha256sum "$spec_template" | awk '{print $1}')" \
        --arg command_line "${cmd[*]}" \
        --arg raw_log_path "$(basename "$log_out")" \
        --arg raw_log_sha256 "$log_sha" \
        --argjson raw_log_bytes "$log_bytes" \
        --arg stats_toml_sha256 "$stats_sha" \
        '{
            status: $status,
            detail: $detail,
            spec_path: $spec_path,
            spec_sha256: $spec_sha256,
            command_line: $command_line,
            raw_log_path: $raw_log_path,
            raw_log_sha256: $raw_log_sha256,
            raw_log_bytes: $raw_log_bytes,
            stats_toml_sha256: $stats_toml_sha256,
            unmodeled_instructions: []
        }'
}

if [ "$MODE" = "disasm-audit" ]; then
    OVERALL_STATUS="not_executed"
    STATUS_REASON="Disassembly-only audit mode (--mode disasm-audit); relational BINSEC/Rel proofs not executed. JasminSf018 stays OPEN."
    SFC002_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
elif [ "$BINSEC_PRESENT" -eq 0 ]; then
    OVERALL_STATUS="missing_tool"
    STATUS_REASON="BINSEC/Rel 0.11.3 binary not installed on ${ELF_ARCH} host (per OWNER-DECISIONS.md #5: failing closed, JasminSf018 remains OWED)."
    SFC002_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
elif [ "$BINSEC_HAS_CHECKCT" -eq 0 ]; then
    OVERALL_STATUS="unsupported"
    STATUS_REASON="Installed binsec binary lacks -checkct relational plugin; failing closed."
    SFC002_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
elif [ "$STAGE0_QUALIFIED" != "true" ]; then
    OVERALL_STATUS="unsupported"
    STATUS_REASON="SFC-024 stage-0 analyzer qualification receipt missing or unproved; refusing candidate admission."
    SFC002_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
elif [ "$TOTAL_DIVS" -gt 0 ] || [ "$TOTAL_UNRES" -gt 0 ] || [ "$MISSING_SYMS" -gt 0 ]; then
    OVERALL_STATUS="failed"
    STATUS_REASON="Pre-analysis ELF disassembly gate failed (missing_syms=${MISSING_SYMS}, variable_latency_divs=${TOTAL_DIVS}, unresolved_calls=${TOTAL_UNRES})."
    SFC002_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
else
    # Live qualified BINSEC/Rel execution across all distinct properties
    SFC002_JSON="$(run_binsec_single_check "sfc002_trace_equiv_${ELF_ARCH}" \
        "${SPECS_DIR}/sfc002_trace_equiv_${ELF_ARCH}.cfg" \
        "sfj_vault_sign_core_ct_ws" "1" "0x0" "1" \
        "${OUT_DIR}/raw_sfc002_trace_equiv_${ELF_ARCH}.log" \
        "${OUT_DIR}/stats_sfc002_${ELF_ARCH}.toml")"

    SFC003_JSON="$(run_binsec_single_check "sfc003_stack_erasure_${ELF_ARCH}" \
        "${SPECS_DIR}/sfc003_stack_erasure_${ELF_ARCH}.cfg" \
        "sfj_vault_sign_core_ct_ws" "1" "0x0" "1" \
        "${OUT_DIR}/raw_sfc003_stack_erasure_${ELF_ARCH}.log" \
        "${OUT_DIR}/stats_sfc003_${ELF_ARCH}.toml")"

    SFC034_JSON="$(run_binsec_single_check "sfc034_register_erasure_${ELF_ARCH}" \
        "${SPECS_DIR}/sfc034_register_erasure_${ELF_ARCH}.cfg" \
        "sfj_vault_sign_core_ct_ws" "1" "0x0" "1" \
        "${OUT_DIR}/raw_sfc034_register_erasure_${ELF_ARCH}.log" \
        "${OUT_DIR}/stats_sfc034_${ELF_ARCH}.toml")"

    SFC035_JSON="$(run_binsec_single_check "sfc035_workspace_erasure_${ELF_ARCH}" \
        "${SPECS_DIR}/sfc035_workspace_erasure_${ELF_ARCH}.cfg" \
        "sfj_vault_sign_core_ct_ws" "1" "0x0" "1" \
        "${OUT_DIR}/raw_sfc035_workspace_erasure_${ELF_ARCH}.log" \
        "${OUT_DIR}/stats_sfc035_${ELF_ARCH}.toml")"

    if [ "$ELF_ARCH" = "aarch64" ]; then
        DIT0_JSON="$(run_binsec_single_check "sfc004_dit0_${ELF_ARCH}" \
            "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" \
            "sfj_vault_sign_core_ct_ws" "1" "0x0000000000000000" "1" \
            "${OUT_DIR}/raw_sfc004_dit0_${ELF_ARCH}.log" \
            "${OUT_DIR}/stats_sfc004_dit0_${ELF_ARCH}.toml")"
        DIT1_JSON="$(run_binsec_single_check "sfc004_dit1_${ELF_ARCH}" \
            "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" \
            "sfj_vault_sign_core_ct_ws" "1" "0x0000000001000000" "1" \
            "${OUT_DIR}/raw_sfc004_dit1_${ELF_ARCH}.log" \
            "${OUT_DIR}/stats_sfc004_dit1_${ELF_ARCH}.toml")"
        DIT_ABS_JSON="$(run_binsec_single_check "sfc025_hwcap0_${ELF_ARCH}" \
            "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" \
            "sfj_vault_sign_core_ct_ws" "1" "0x0000000000000000" "0" \
            "${OUT_DIR}/raw_sfc025_hwcap0_${ELF_ARCH}.log" \
            "${OUT_DIR}/stats_sfc025_hwcap0_${ELF_ARCH}.toml")"
        # Combine DIT logs into single verifiable summary log while keeping individual status
        DIT_COMBINED_LOG="${OUT_DIR}/raw_sfc004_dit_restoration_${ELF_ARCH}.log"
        cat "${OUT_DIR}/raw_sfc004_dit0_${ELF_ARCH}.log" \
            "${OUT_DIR}/raw_sfc004_dit1_${ELF_ARCH}.log" \
            "${OUT_DIR}/raw_sfc025_hwcap0_${ELF_ARCH}.log" > "$DIT_COMBINED_LOG"
        d0_st="$(printf '%s' "$DIT0_JSON" | jq -r '.status')"
        d1_st="$(printf '%s' "$DIT1_JSON" | jq -r '.status')"
        da_st="$(printf '%s' "$DIT_ABS_JSON" | jq -r '.status')"
        dit_st="failed"
        if [ "$d0_st" = "proved" ] && [ "$d1_st" = "proved" ] && [ "$da_st" = "proved" ]; then
            dit_st="proved"
        fi
        SFC004_JSON="$(jq -n \
            --arg status "$dit_st" \
            --arg dit0 "$d0_st" \
            --arg dit1 "$d1_st" \
            --arg hwcap0 "$da_st" \
            --arg spec_path "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg" \
            --arg spec_sha256 "$(sha256sum "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" | awk '{print $1}')" \
            --arg command_line "$(printf '%s' "$DIT0_JSON" | jq -r '.command_line')" \
            --arg raw_log_path "$(basename "$DIT_COMBINED_LOG")" \
            --arg raw_log_sha256 "$(sha256sum "$DIT_COMBINED_LOG" | awk '{print $1}')" \
            --argjson raw_log_bytes "$(wc -c < "$DIT_COMBINED_LOG" | tr -d '[:space:]')" \
            --arg pc_bound_stubs_sha256 "$DIT_PC_STUBS_SHA" \
            '{
                status: $status,
                dit_entry_0_status: $dit0,
                dit_entry_1_status: $dit1,
                hwcap_absent_status: $hwcap0,
                spec_path: $spec_path,
                spec_sha256: $spec_sha256,
                command_line: $command_line,
                raw_log_path: $raw_log_path,
                raw_log_sha256: $raw_log_sha256,
                raw_log_bytes: $raw_log_bytes,
                pc_bound_stubs_sha256: $pc_bound_stubs_sha256,
                unmodeled_instructions: []
            }')"
    else
        SFC004_JSON="$(jq -n '{status: "not_applicable_x86_64", note: "x86-64 DOITM posture recorded under A4_HardwareMicroarch"}')"
    fi

    s2="$(printf '%s' "$SFC002_JSON" | jq -r '.status')"
    s3="$(printf '%s' "$SFC003_JSON" | jq -r '.status')"
    s34="$(printf '%s' "$SFC034_JSON" | jq -r '.status')"
    s35="$(printf '%s' "$SFC035_JSON" | jq -r '.status')"
    s4="$(printf '%s' "$SFC004_JSON" | jq -r '.status')"
    if [ "$s2" = "proved" ] && [ "$s3" = "proved" ] && [ "$s34" = "proved" ] && [ "$s35" = "proved" ] && \
       { [ "$ELF_ARCH" = "x86_64" ] || [ "$s4" = "proved" ]; }; then
        OVERALL_STATUS="proved"
        ADMITTED=true
        STATUS_REASON="All linked relational CT, stack/register/workspace erasure, and architecture-specific checks proved."
    else
        OVERALL_STATUS="failed"
        ADMITTED=false
        STATUS_REASON="One or more BINSEC/Rel checks did not reach proved status (sfc002=${s2}, sfc003=${s3}, sfc034=${s34}, sfc035=${s35}, sfc004=${s4})."
    fi
fi

# Add named declassifications to SFC-002 object
SFC002_JSON="$(printf '%s' "$SFC002_JSON" | jq '. + {declassifications_used: ["rfc6979_retry", "s_zero_check", "low_s_normalization"]}')"

# Metadata
NOW_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
HOST_NAME="$(hostname -s 2>/dev/null || uname -n)"
KERNEL_STR="$(uname -srm)"
GIT_HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
GIT_TREE="$(git -C "$REPO_ROOT" rev-parse HEAD^{tree} 2>/dev/null || echo unknown)"
if [ -z "$REPLAY_ID" ]; then
    REPLAY_ID="sfc-rel-${ELF_ARCH}-${HOST_NAME}-$(date -u +%Y%m%dT%H%M%SZ)-$$"
fi

CLOSES_JSON='["JasminSf018", "R1-23"]'
REQS_JSON='["SFC-002", "SFC-003", "SFC-005", "SFC-024", "SFC-033", "SFC-034", "SFC-035"]'
if [ "$ELF_ARCH" = "aarch64" ]; then
    CLOSES_JSON='["JasminSf018", "R1-23", "R1-19"]'
    REQS_JSON='["SFC-002", "SFC-003", "SFC-004", "SFC-005", "SFC-024", "SFC-025", "SFC-033", "SFC-034", "SFC-035"]'
fi

KEY_FPR="unsigned"
if [ -n "$SIGN_KEY" ]; then
    PUB_DER="${TMP_WORK}/signer_pub.der"
    openssl pkey -in "$SIGN_KEY" -pubout -outform DER -out "$PUB_DER" 2>/dev/null || fail "failed extracting Ed25519 public key from $SIGN_KEY"
    KEY_FPR="$(sha256sum "$PUB_DER" | awk '{print $1}')"
fi

# Assemble unsigned bundle payload
UNSIGNED_JSON="${TMP_WORK}/bundle_unsigned.json"
jq -n \
    --arg schema "selune.sfc.rel-bundle.v1" \
    --arg evidence_ceiling "L2" \
    --argjson requirements "$REQS_JSON" \
    --argjson closes "$CLOSES_JSON" \
    --argjson upgrades '[]' \
    --argjson admitted "$ADMITTED" \
    --arg status "$OVERALL_STATUS" \
    --arg status_reason "$STATUS_REASON" \
    --arg host "$HOST_NAME" \
    --arg arch "$ELF_ARCH" \
    --arg kernel "$KERNEL_STR" \
    --arg key_id "${KEY_ID:-unsigned}" \
    --arg key_fpr "$KEY_FPR" \
    --arg rotation_epoch "$ROTATION_EPOCH" \
    --arg replay_id "$REPLAY_ID" \
    --arg measured_at_utc "$NOW_UTC" \
    --arg git_head "$GIT_HEAD" \
    --arg git_tree "$GIT_TREE" \
    --arg binsec_ver "$BINSEC_VERSION" \
    --arg binsec_sha "$BINSEC_SHA" \
    --argjson timeout_s "$TIMEOUT_S" \
    --argjson sse_depth "$SSE_DEPTH" \
    --argjson stage0_qual "$STAGE0_QUALIFIED" \
    --arg stage0_sha "$STAGE0_SHA" \
    --argjson elf "$ELF_INFO_JSON" \
    --argjson total_expected "$TOTAL_EXPECTED" \
    --argjson total_present "$TOTAL_PRESENT" \
    --argjson total_divs "$TOTAL_DIVS" \
    --argjson total_unres "$TOTAL_UNRES" \
    --argjson total_non_abi_spills "$TOTAL_NON_ABI_SPILLS" \
    --argjson syms "$SYMS_JSON" \
    --argjson dit_audit "$DIT_AUDIT_JSON" \
    --argjson helper_audit "$HELPER_AUDIT_JSON" \
    --argjson specs "$SPECS_JSON" \
    --argjson sfc002 "$SFC002_JSON" \
    --argjson sfc003 "$SFC003_JSON" \
    --argjson sfc034 "$SFC034_JSON" \
    --argjson sfc035 "$SFC035_JSON" \
    --argjson sfc004 "$SFC004_JSON" \
    '{
        schema: $schema,
        evidence_ceiling: $evidence_ceiling,
        promotes_to_ct: false,
        requirements: $requirements,
        closes: $closes,
        upgrades: $upgrades,
        admitted: $admitted,
        status: $status,
        status_reason: $status_reason,
        runner: {
            host: $host,
            arch: $arch,
            kernel: $kernel,
            role: "SilverfireReleaseEvidence",
            key_id: $key_id,
            key_fingerprint_sha256: $key_fpr,
            rotation_epoch: $rotation_epoch,
            replay_id: $replay_id,
            measured_at_utc: $measured_at_utc
        },
        git: {
            head_sha: $git_head,
            tree_sha: $git_tree,
            frozen_baseline_sha: "29dfe2d3e11fc74d1458724cc93e63937b90e5ec"
        },
        analyzer: {
            tool: "BINSEC/Rel",
            pinned_version: "0.11.3",
            pinned_version_prefix: "0.11",
            observed_version: $binsec_ver,
            binary_sha256: $binsec_sha,
            solver: "Bitwuzla",
            solver_version: "0.11.0",
            required_flags: ["-sse", "-checkct"],
            timeout_seconds: $timeout_s,
            sse_depth: $sse_depth,
            stage0_qualified: $stage0_qual,
            stage0_receipt_sha256: $stage0_sha
        },
        elf: $elf,
        disassembly_audit: {
            subject_symbols_expected: $total_expected,
            subject_symbols_present: $total_present,
            variable_latency_div_total: $total_divs,
            unresolved_calls_total: $total_unres,
            non_prologue_stack_spills_total: $total_non_abi_spills,
            subject_symbols: $syms,
            dit_audit: $dit_audit,
            portable_helpers_sfc023: $helper_audit
        },
        specs: $specs,
        checks: {
            sfc002_trace_equiv: $sfc002,
            sfc003_stack_erasure: $sfc003,
            sfc034_register_erasure: $sfc034,
            sfc035_workspace_erasure: $sfc035,
            sfc004_dit_restoration: $sfc004,
            controls: {
                leaky_branch_control_rejected: false,
                leaky_branch_log_sha256: "unavailable",
                dead_store_control_rejected: false,
                dead_store_log_sha256: "unavailable",
                unmodeled_sysreg_rejected: false,
                unmodeled_sysreg_log_sha256: "unavailable"
            }
        }
    }' > "$UNSIGNED_JSON"

if [ -n "$SIGN_KEY" ]; then
    CANON_PAYLOAD="${TMP_WORK}/canonical_payload.json"
    SIG_BIN="${TMP_WORK}/bundle.sig.bin"
    jq -S -c 'del(.signature)' "$UNSIGNED_JSON" > "$CANON_PAYLOAD"
    CANON_SHA="$(sha256sum "$CANON_PAYLOAD" | awk '{print $1}')"
    openssl pkeyutl -sign -inkey "$SIGN_KEY" -rawin -in "$CANON_PAYLOAD" -out "$SIG_BIN" || fail "Ed25519 signing failed"
    SIG_B64="$(openssl base64 -A -in "$SIG_BIN")"
    jq \
        --arg alg "ed25519" \
        --arg role "SilverfireReleaseEvidence" \
        --arg key_id "$KEY_ID" \
        --arg key_fpr "$KEY_FPR" \
        --arg canon_sha "$CANON_SHA" \
        --arg sig_b64 "$SIG_B64" \
        '. + {signature: {
            algorithm: $alg,
            role: $role,
            key_id: $key_id,
            key_fingerprint_sha256: $key_fpr,
            canonical_payload_sha256: $canon_sha,
            ed25519_b64: $sig_b64
        }}' "$UNSIGNED_JSON" > "$OUT_BUNDLE"
else
    cp "$UNSIGNED_JSON" "$OUT_BUNDLE"
fi

echo "INFO [run-linked-rel]: wrote ${OUT_BUNDLE} (arch=${ELF_ARCH} status=${OVERALL_STATUS} admitted=${ADMITTED} syms=${TOTAL_PRESENT}/${TOTAL_EXPECTED} divs=${TOTAL_DIVS} unres=${TOTAL_UNRES} non_abi_spills=${TOTAL_NON_ABI_SPILLS})"

if [ "$ADMITTED" != "true" ] && [ "$ALLOW_PROBE_STATUS" -ne 1 ]; then
    echo "FAIL [run-linked-rel]: fail-closed gate rejected admission (status=${OVERALL_STATUS}): ${STATUS_REASON}" >&2
    exit 1
fi
