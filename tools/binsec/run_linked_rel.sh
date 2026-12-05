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
#                               (mbcrypto_ct_mont_mul_mod_u256_ws, mbcrypto_sha256_compress_sw_ws);
#                               if omitted, helpers are searched in --elf. Missing helpers
#                               force mode="diagnostic", admitted=false.
#   --out-dir <dir>             Output directory for bundle JSON, logs, PC stubs
#   --out-bundle <path>         Explicit bundle JSON path (default: <out-dir>/host-bundle-<arch>.json)
#   --mode <run|diagnostic|disasm-audit>  Execution mode (default: run -> full closure matrix)
#   --curves <1,2|1|2>          Curve IDs to analyze (default: 1,2; subset forces diagnostic)
#   --binsec-bin <path>         Explicit BINSEC/Rel binary path
#   --bitwuzla-bin <path>       Explicit Bitwuzla binary path
#   --tool-lock <path>          External BINSEC tool lock JSON (default: tools/toolchain-locks/binsec-tool-lock.json)
#   --stage0-receipt <path>     SFC-024 stage-0 qualification receipt JSON
#                               (default: receipts/sfc024-stage0-tool-qual-v040.json)
#   --sign-key <pem>            Optional Ed25519 private key PEM to sign bundle
#   --key-id <id>               Signer key ID in SilverfireReleaseEvidence registry
#   --rotation-epoch <epoch>    Key rotation epoch label (default: 2026-Q4)
#   --replay-id <id>            Explicit replay identifier (default: generated UTC+nonce)
#   --dit-stubs-out <path>      Optional path to write generated PC-bound ARM64 DIT stubs
#   --timeout-s <secs>          BINSEC per-check timeout in seconds (default: 300)
#   --sse-depth <N>             BINSEC SSE depth cap (default: 10000000)
#   --allow-probe-status        Exit 0 even when non-admitted/diagnostic (bundle still admitted=false)
# ==============================================================================
set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
SPECS_DIR="${SCRIPT_DIR}/specs"
REGISTER_JSON="${SPECS_DIR}/declassification_register.json"
DEFAULT_TOOL_LOCK="${REPO_ROOT}/tools/toolchain-locks/binsec-tool-lock.json"
DEFAULT_STAGE0_RECEIPT="${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json"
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
require_tool readlink

test -s "$REGISTER_JSON" || fail "missing declassification register: $REGISTER_JSON"

# Defaults
ELF_PATH=""
HELPER_ELF_PATH=""
OUT_DIR=""
OUT_BUNDLE=""
MODE="run"
CURVES_ARG="1,2"
BINSEC_BIN=""
BITWUZLA_BIN=""
TOOL_LOCK="$DEFAULT_TOOL_LOCK"
STAGE0_RECEIPT="$DEFAULT_STAGE0_RECEIPT"
SIGN_KEY=""
KEY_ID=""
ROTATION_EPOCH="2026-Q4"
REPLAY_ID=""
DIT_STUBS_OUT=""
TIMEOUT_S=300
SSE_DEPTH=10000000
ALLOW_PROBE_STATUS=0

usage() {
    sed -n '1,38p' "$0" >&2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --elf) ELF_PATH="$2"; shift 2 ;;
        --helper-elf) HELPER_ELF_PATH="$2"; shift 2 ;;
        --out-dir) OUT_DIR="$2"; shift 2 ;;
        --out-bundle) OUT_BUNDLE="$2"; shift 2 ;;
        --mode) MODE="$2"; shift 2 ;;
        --curves) CURVES_ARG="$2"; shift 2 ;;
        --binsec-bin) BINSEC_BIN="$2"; shift 2 ;;
        --bitwuzla-bin) BITWUZLA_BIN="$2"; shift 2 ;;
        --tool-lock) TOOL_LOCK="$2"; shift 2 ;;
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
[ "$MODE" = "run" ] || [ "$MODE" = "diagnostic" ] || [ "$MODE" = "disasm-audit" ] \
    || fail "invalid --mode: $MODE (want run|diagnostic|disasm-audit)"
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

# Parse curve list (1=secp256k1, 2=p256)
RUN_CURVE_1=0
RUN_CURVE_2=0
IFS=',' read -ra CURVE_LIST <<< "$CURVES_ARG"
for cid in "${CURVE_LIST[@]}"; do
    case "$cid" in
        1) RUN_CURVE_1=1 ;;
        2) RUN_CURVE_2=1 ;;
        *) fail "invalid curve id in --curves: '${cid}' (allowed: 1, 2)" ;;
    esac
done
if [ "$RUN_CURVE_1" -eq 0 ] && [ "$RUN_CURVE_2" -eq 0 ]; then
    fail "no valid curves selected in --curves"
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
    function parse_imm(tok,    v) {
        gsub(/^#|\$/, "", tok)
        gsub(/[,;].*$/, "", tok)
        if (tok ~ /^0x[0-9a-fA-F]+$/) return strtonum(tok)
        if (tok ~ /^-?0x[0-9a-fA-F]+$/) return (substr(tok,1,1)=="-" ? strtonum(substr(tok,2)) : strtonum(tok))
        if (tok ~ /^-?[0-9]+$/) return (tok + 0 < 0 ? -(tok + 0) : (tok + 0))
        return 0
    }
    BEGIN {
        found = 0; addr = ""; insns = 0; rets = 0; tails = 0; unres = 0; stk_chk = 0
        divs = 0; sp_total = 0; sp_abi = 0; sp_non_abi = 0; simd = 0
        frame_bytes = 0; push_bytes = 0
        callees = ""; ret_pcs = ""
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
        if (index(line, "\t") == 0) next
        pc_tok = $1; sub(/:$/, "", pc_tok)
        pc_hex = "0x" tolower(pc_tok)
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

        # Derive actual entry stack frame allocation size from disassembly
        if (arch == "aarch64") {
            if (op == "sub" && rest ~ /^sp,[[:space:]]*sp,[[:space:]]*#/) {
                imm = rest; sub(/^sp,[[:space:]]*sp,[[:space:]]*/, "", imm)
                fb = parse_imm(imm)
                if (fb > frame_bytes) frame_bytes = fb
            } else if ((op == "stp" || op == "str") && rest ~ /\[sp,[[:space:]]*#-([0-9]+|0x[0-9a-fA-F]+)\]!/) {
                match(rest, /#-(0x[0-9a-fA-F]+|[0-9]+)/)
                if (RSTART > 0) {
                    fb = parse_imm(substr(rest, RSTART + 2, RLENGTH - 2))
                    frame_bytes += fb
                }
            }
        } else {
            if (op == "push" || op == "pushq") {
                push_bytes += 8
            } else if ((op == "sub" || op == "subq") && rest ~ /,?[[:space:]]*%rsp$/) {
                imm = rest; sub(/,.*$/, "", imm)
                fb = parse_imm(imm)
                if (fb > frame_bytes) frame_bytes = fb
            }
        }

        # Stack store vs ABI callee-save classification (SFC-001 / SFC-003 / SFC-023)
        if (arch == "aarch64") {
            if ((op ~ /^(str|stp|stur|strb|strh|strw)$/) && (rest ~ /\[sp([,\]])/)) {
                sp_total++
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
            ret_pcs = (ret_pcs == "" ? pc_hex : ret_pcs "," pc_hex)
        } else if (op == "blr" || op == "blraa" || op == "blrab" || op == "blraaz" || op == "blrabz" ||
                   op == "br" || op == "braa" || op == "brab" || op == "braaz" || op == "brabz") {
            unres++
        } else if (op == "bl" || op == "call" || op == "callq") {
            if (rest ~ /^\*/) {
                unres++
            } else if (rest ~ /<[^>]+>/) {
                c = rest; sub(/^.*</, "", c); sub(/>.*$/, "", c); sub(/\+.*$/, "", c)
                if (c == "__stack_chk_fail@plt") {
                    stk_chk++
                } else if (c ~ /@plt$/) {
                    unres++
                }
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
                        if (c == "__stack_chk_fail@plt") {
                            stk_chk++
                        } else if (c ~ /@plt$/) {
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
        tot_frame = frame_bytes + push_bytes
        printf "%d|%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s\n", \
            found, addr, insns, rets, tails, unres, stk_chk, divs, sp_total, sp_abi, sp_non_abi, simd, tot_frame, callees, ret_pcs
    }' "$disasm_file" | {
        IFS='|' read -r found addr insns rets tails unres stk_chk divs sp_total sp_abi sp_non_abi simd tot_frame callees_csv ret_pcs_csv
        local callees_json="[]"
        local ret_pcs_json="[]"
        if [ -n "${callees_csv:-}" ]; then
            callees_json="$(printf '%s' "$callees_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        if [ -n "${ret_pcs_csv:-}" ]; then
            ret_pcs_json="$(printf '%s' "$ret_pcs_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        jq -n \
            --arg symbol "$sym" \
            --argjson present "$([ "${found:-0}" -eq 1 ] && echo true || echo false)" \
            --arg entry_address "${addr:-}" \
            --argjson instruction_count "${insns:-0}" \
            --argjson ret_exit_count "${rets:-0}" \
            --argjson resolved_tail_exit_count "${tails:-0}" \
            --argjson unresolved_calls "${unres:-0}" \
            --argjson stack_chk_fail_plt_calls "${stk_chk:-0}" \
            --argjson variable_latency_div_count "${divs:-0}" \
            --argjson stack_store_total "${sp_total:-0}" \
            --argjson abi_callee_save_stores "${sp_abi:-0}" \
            --argjson non_prologue_stack_spills "${sp_non_abi:-0}" \
            --argjson simd_insn_count "${simd:-0}" \
            --argjson entry_frame_bytes "${tot_frame:-0}" \
            --argjson direct_callees "$callees_json" \
            --argjson ret_exit_pcs "$ret_pcs_json" \
            '{
                symbol: $symbol,
                present: $present,
                entry_address: $entry_address,
                instruction_count: $instruction_count,
                ret_exit_count: $ret_exit_count,
                resolved_tail_exit_count: $resolved_tail_exit_count,
                unresolved_calls: $unresolved_calls,
                stack_chk_fail_plt_calls: $stack_chk_fail_plt_calls,
                variable_latency_div_count: $variable_latency_div_count,
                stack_store_total: $stack_store_total,
                abi_callee_save_stores: $abi_callee_save_stores,
                non_prologue_stack_spills: $non_prologue_stack_spills,
                simd_insn_count: $simd_insn_count,
                entry_frame_bytes: $entry_frame_bytes,
                direct_callees: $direct_callees,
                ret_exit_pcs: $ret_exit_pcs
            }'
    }
}

# Compute transitive linked call graph and derived stack-frame bound from an entry symbol
compute_entry_graph_json() {
    local disasm_file="$1"
    local arch="$2"
    local entry_sym="$3"
    local checked_window_bytes="$4"

    awk -v root="$entry_sym" -v arch="$arch" '
    function base_fn(s,    prev) {
        do {
            prev = s
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
        } while (s != prev)
        return s
    }
    function parse_imm(tok) {
        gsub(/^#|\$/, "", tok)
        gsub(/[,;].*$/, "", tok)
        if (tok ~ /^0x[0-9a-fA-F]+$/) return strtonum(tok)
        if (tok ~ /^-?[0-9]+$/) return (tok + 0 < 0 ? -(tok + 0) : (tok + 0))
        return 0
    }
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        fn = $2; sub(/^</, "", fn); sub(/>:$/, "", fn)
        cur = base_fn(fn)
        if (!(cur in fn_addr)) fn_addr[cur] = "0x" tolower($1)
        next
    }
    cur != "" && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/ {
        line = $0
        if (index(line, "\t") == 0) next
        pc_hex = "0x" tolower($1); sub(/:$/, "", pc_hex)
        sub(/^[^\t]+\t/, "", line)
        sub(/\/\/.*$/, "", line)
        sub(/[[:space:]]+#.*$/, "", line)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        if (line == "" || line ~ /^\./) next
        split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])
        rest = line; sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

        if (arch == "aarch64") {
            if (op == "sub" && rest ~ /^sp,[[:space:]]*sp,[[:space:]]*#/) {
                imm = rest; sub(/^sp,[[:space:]]*sp,[[:space:]]*/, "", imm)
                fb = parse_imm(imm)
                if (fb > fn_sub[cur]) fn_sub[cur] = fb
            } else if ((op == "stp" || op == "str") && rest ~ /\[sp,[[:space:]]*#-([0-9]+|0x[0-9a-fA-F]+)\]!/) {
                match(rest, /#-(0x[0-9a-fA-F]+|[0-9]+)/)
                if (RSTART > 0) fn_pre[cur] += parse_imm(substr(rest, RSTART + 2, RLENGTH - 2))
            }
        } else {
            if (op == "push" || op == "pushq") {
                fn_pre[cur] += 8
            } else if ((op == "sub" || op == "subq") && rest ~ /,?[[:space:]]*%rsp$/) {
                imm = rest; sub(/,.*$/, "", imm)
                fb = parse_imm(imm)
                if (fb > fn_sub[cur]) fn_sub[cur] = fb
            }
        }

        if (op == "ret" || op == "retq" || op == "retaa" || op == "retab") {
            fn_rets[cur] = (fn_rets[cur] == "" ? pc_hex : fn_rets[cur] "," pc_hex)
        } else if ((op == "bl" || op == "call" || op == "callq" || op == "b" || op == "jmp" || op == "jmpq") && rest ~ /<[^>]+>/) {
            raw_c = rest; sub(/^.*</, "", raw_c); sub(/>.*$/, "", raw_c)
            if (raw_c !~ /\+/) {
                c = base_fn(raw_c)
                if (c != cur && c !~ /@plt$/) {
                    key = cur SUBSEP c
                    if (!(key in edge_seen)) {
                        edge_seen[key] = 1
                        adj_cnt[cur]++
                        adj[cur, adj_cnt[cur]] = c
                    }
                }
            }
        }
    }
    END {
        if (!(root in fn_addr)) {
            printf "0||0|0||\n"
            exit 0
        }
        # BFS over linked direct call graph starting from root
        q_head = 1; q_tail = 1
        q[1] = root
        vis[root] = 1
        while (q_head <= q_tail) {
            u = q[q_head++]
            n = adj_cnt[u] + 0
            for (i = 1; i <= n; i++) {
                v = adj[u, i]
                if (!(v in vis)) {
                    vis[v] = 1
                    q[++q_tail] = v
                }
            }
        }
        root_fb = (fn_sub[root] + 0) + (fn_pre[root] + 0)
        max_callee_fb = 0
        reach_csv = ""
        for (i = 2; i <= q_tail; i++) {
            v = q[i]
            reach_csv = (reach_csv == "" ? v : reach_csv "," v)
            vfb = (fn_sub[v] + 0) + (fn_pre[v] + 0)
            if (vfb > max_callee_fb) max_callee_fb = vfb
        }
        # Account for 16B call return-address/frame alignment margin per call depth
        derived_bound = root_fb + max_callee_fb + (q_tail > 1 ? 32 : 16)
        printf "1|%s|%d|%d|%s|%s\n", fn_addr[root], root_fb, derived_bound, fn_rets[root], reach_csv
    }' "$disasm_file" | {
        IFS='|' read -r found addr root_fb derived_bound rets_csv reach_csv
        local rets_json="[]" reach_json="[]"
        if [ -n "${rets_csv:-}" ]; then
            rets_json="$(printf '%s' "$rets_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        if [ -n "${reach_csv:-}" ]; then
            reach_json="$(printf '%s' "$reach_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        local bound_ok=false
        if [ "${found:-0}" -eq 1 ] && [ "${derived_bound:-0}" -le "$checked_window_bytes" ]; then
            bound_ok=true
        fi
        jq -n \
            --arg symbol "$entry_sym" \
            --argjson present "$([ "${found:-0}" -eq 1 ] && echo true || echo false)" \
            --arg entry_address "${addr:-}" \
            --argjson entry_frame_bytes "${root_fb:-0}" \
            --argjson derived_stack_bound_bytes "${derived_bound:-0}" \
            --argjson checked_stack_window_bytes "$checked_window_bytes" \
            --argjson stack_bound_covered "$bound_ok" \
            --argjson ret_exit_pcs "$rets_json" \
            --argjson reachable_callees "$reach_json" \
            '{
                symbol: $symbol,
                present: $present,
                entry_address: $entry_address,
                entry_frame_bytes: $entry_frame_bytes,
                derived_stack_bound_bytes: $derived_stack_bound_bytes,
                checked_stack_window_bytes: $checked_stack_window_bytes,
                stack_bound_covered: $stack_bound_covered,
                ret_exit_pcs: $ret_exit_pcs,
                reachable_callees: $reachable_callees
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
    local unapproved=0 nzcv_cnt=0 mrs_cnt=0 msr_cnt=0 isb_cnt=0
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

# Frozen Stage-0 qualification schema + full fixture matrix + live tool-lock verification (R1-#3)
validate_tool_lock_and_stage0() {
    local tool_lock="$1"
    local stage0="$2"
    local host_arch="$3"
    local live_binsec_sha="$4"
    local live_bitwuzla_sha="$5"
    local live_unisim_ver="$6"
    local live_unisim_meta_sha="$7"

    local host_lock_key
    case "$host_arch" in
        aarch64) host_lock_key="muninn" ;;
        x86_64)  host_lock_key="huginn" ;;
        *)
            echo "unsupported_host_arch:${host_arch}"
            return 1
            ;;
    esac

    if [ ! -s "$tool_lock" ] || ! jq empty "$tool_lock" >/dev/null 2>&1; then
        echo "missing_or_invalid_tool_lock"
        return 1
    fi
    if [ ! -s "$stage0" ] || ! jq empty "$stage0" >/dev/null 2>&1; then
        echo "missing_or_invalid_stage0_receipt"
        return 1
    fi

    local lock_sha opam_rel opam_file opam_sha
    lock_sha="$(sha256sum "$tool_lock" | awk '{print $1}')"
    opam_rel="$(jq -r '.opam_switch.export_file // ""' "$tool_lock")"
    opam_file="${REPO_ROOT}/${opam_rel}"
    if [ -z "$opam_rel" ] || [ ! -s "$opam_file" ]; then
        echo "missing_opam_switch_export:${opam_rel}"
        return 1
    fi
    opam_sha="$(sha256sum "$opam_file" | awk '{print $1}')"

    # Verify opam switch export pins exact binsec.0.11.3 and unisim_archisec.0.0.14
    if ! grep -Fq '"binsec.0.11.3"' "$opam_file" || ! grep -Fq '"unisim_archisec.0.0.14"' "$opam_file"; then
        echo "opam_export_missing_pinned_binsec_or_unisim"
        return 1
    fi

    # Verify tool lock schema & live host binary hashes (binsec + bitwuzla + unisim_archisec)
    if ! jq -e \
        --arg hkey "$host_lock_key" \
        --arg harch "$host_arch" \
        --arg bsha "$live_binsec_sha" \
        --arg zsha "$live_bitwuzla_sha" \
        --arg uver "$live_unisim_ver" \
        --arg osha "$opam_sha" \
        '
        (.schema == "silverfire.toolchain.binsec-lock.v1") and
        (.requirement == "SFC-024") and
        (.evidence_ceiling == "L0") and
        (.promotes_to_ct == false) and
        (.opam_switch.export_sha256 == $osha) and
        (.pinned_sources.binsec.version == "0.11.3") and
        (.pinned_sources.binsec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.pinned_sources.unisim_archisec.version == "0.0.14") and
        (.pinned_sources.unisim_archisec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.decoder_semantics_notes.unisim_archisec_version == "0.0.14") and
        ($uver == "0.0.14") and
        (.pinned_sources.bitwuzla.version == "0.11.0") and
        (.hosts[$hkey].arch == $harch) and
        (.hosts[$hkey].binaries.binsec.sha256 == $bsha) and
        (.hosts[$hkey].binaries.bitwuzla.sha256 == $zsha) and
        (
            (.hosts[$hkey].binaries.unisim_archisec? == null) or
            (.hosts[$hkey].binaries.unisim_archisec.sha256 == $bsha) or
            (.hosts[$hkey].binaries.unisim_archisec.version == $uver)
        )
        ' "$tool_lock" >/dev/null 2>&1; then
        echo "live_tool_hash_or_unisim_mismatch_vs_binsec_tool_lock"
        return 1
    fi

    local lock_muninn_binsec lock_muninn_bitwuzla lock_huginn_binsec lock_huginn_bitwuzla
    lock_muninn_binsec="$(jq -r '.hosts.muninn.binaries.binsec.sha256' "$tool_lock")"
    lock_muninn_bitwuzla="$(jq -r '.hosts.muninn.binaries.bitwuzla.sha256' "$tool_lock")"
    lock_huginn_binsec="$(jq -r '.hosts.huginn.binaries.binsec.sha256' "$tool_lock")"
    lock_huginn_bitwuzla="$(jq -r '.hosts.huginn.binaries.bitwuzla.sha256' "$tool_lock")"

    # Strict Stage-0 schema + full 4-cell fixture matrix validation (NO generic admitted/proved shortcut!)
    if ! jq -e \
        --arg lsha "$lock_sha" \
        --arg osha "$opam_sha" \
        --arg m_bin "$lock_muninn_binsec" \
        --arg m_bit "$lock_muninn_bitwuzla" \
        --arg h_bin "$lock_huginn_binsec" \
        --arg h_bit "$lock_huginn_bitwuzla" \
        '
        def arm64_req_checks: [
            "s0_leak_secret_branch",
            "s0_leak_secret_load",
            "s0_leak_secret_div",
            "s0_leak_unwiped_spill",
            "s0_leak_callee_saved_reg",
            "s0_trap_forced_timeout",
            "s0_clean_control",
            "s0_arm64_raw_dit_unmodeled_fail_closed",
            "s0_arm64_leak_missing_dit_restore_pc_model",
            "s0_arm64_clean_dit_roundtrip_pc_model",
            "s0_arm64_trap_unknown_sysreg_s3_7_c15_c15_7"
        ];
        def x86_req_checks: [
            "s0_leak_secret_branch",
            "s0_leak_secret_load",
            "s0_leak_secret_div",
            "s0_leak_unwiped_spill",
            "s0_leak_callee_saved_reg",
            "s0_trap_forced_timeout",
            "s0_clean_control",
            "s0_x86_64_trap_unmodeled_sysreg_rdmsr"
        ];
        def cell_valid($c; $arch; $bsha; $zsha; $req):
            ($c | type == "object") and
            ($c.schema == "silverfire.binsec.stage0-run.v1") and
            ($c.arch == $arch) and
            ($c.status == "qualified") and
            ($c.stage0_qualified == true) and
            (($c.fail_count // 1) == 0) and
            (($c.pass_count // 0) >= ($req | length)) and
            ($c.analyzer.binsec_sha256 == $bsha) and
            ($c.analyzer.bitwuzla_sha256 == $zsha) and
            ($c.analyzer.smt_solver_flag == "bitwuzla:smtlib") and
            (($c.fixtures | type == "array") and (($c.fixtures | length) >= 8)) and
            (($c.checks | type == "array") and (all($c.checks[]; .passed == true and (.log_sha256 | type == "string" and test("^[0-9a-f]{64}$"))))) and
            (([$c.checks[] | select(.passed == true) | .check_id] | unique) as $got |
             all($req[]; . as $r | ($got | index($r)) != null));

        (.schema == "silverfire.sfc024.stage0-tool-qual.v1") and
        (.requirement == "SFC-024") and
        (.evidence_ceiling == "L0") and
        (.promotes_to_ct == false) and
        (.lock_artifacts.binsec_tool_lock.sha256 == $lsha) and
        (.lock_artifacts.opam_switch_export.sha256 == $osha) and
        (.decoder_qualification_findings.lifter == "unisim_archisec 0.0.14") and
        (.decoder_qualification_findings.arm64_silent_nop_or_havoc_detected == false) and
        (.decoder_qualification_findings.x86_64_silent_nop_or_havoc_detected == false) and
        (.decoder_qualification_findings.arm64_unknown_sysreg_s3_7_c15_c15_7_rejected_fail_closed == true) and
        (.decoder_qualification_findings.x86_64_rdmsr_rejected_fail_closed == true) and
        (.stage0_summary.binsec_stage0_qualified_both_hosts == true) and
        ((.stage0_summary.total_failed // 1) == 0) and
        ((.stage0_summary.total_checks // 0) >= 38) and
        (.stage0_summary.total_passed == .stage0_summary.total_checks) and
        cell_valid(.stage0_summary.cells.muninn_aarch64_clang; "aarch64"; $m_bin; $m_bit; arm64_req_checks) and
        cell_valid(.stage0_summary.cells.muninn_aarch64_gcc;   "aarch64"; $m_bin; $m_bit; arm64_req_checks) and
        cell_valid(.stage0_summary.cells.huginn_x86_64_clang;  "x86_64";  $h_bin; $h_bit; x86_req_checks) and
        cell_valid(.stage0_summary.cells.huginn_x86_64_gcc;    "x86_64";  $h_bin; $h_bit; x86_req_checks)
        ' "$stage0" >/dev/null 2>&1; then
        echo "stage0_receipt_schema_fixture_matrix_or_hash_invalid"
        return 1
    fi

    echo "ok"
    return 0
}

# Parse raw BINSEC/Rel 0.11.3 stdout+stderr strictly (SFC-024 fail-closed + entry/callee/exit probes)
classify_binsec_log() {
    local log_file="$1"
    local rc="$2"
    local stubs_json="$3"
    local require_erasure="${4:-0}"
    local expected_entry="${5:-}"
    local expected_callee="${6:-}"
    local expect_callee_hit="${7:-0}"
    local valid_exit_pcs_json="${8:-[]}"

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

    # Verify live BINSEC execution hit exact expected entry symbol, curve callee, and returning exit PCs
    if [ -n "$expected_entry" ]; then
        if ! grep -Fq "\"SELUNE_ENTRY_HIT ${expected_entry} " "$log_file"; then
            echo "incomplete|raw log missing live BINSEC entry probe for ${expected_entry}"
            return 0
        fi
    fi
    if [ -n "$expected_callee" ]; then
        if [ "$expect_callee_hit" -eq 1 ]; then
            if ! grep -Fq "\"SELUNE_CURVE_CALLEE_HIT ${expected_callee}\"" "$log_file"; then
                echo "incomplete|raw log never reached required curve kernel ${expected_callee}"
                return 0
            fi
        else
            if grep -Fq "\"SELUNE_CURVE_CALLEE_HIT ${expected_callee}\"" "$log_file"; then
                echo "disproved|secret curve kernel ${expected_callee} was reached on hwcap=0 path"
                return 0
            fi
        fi
    fi

    local hit_exit_pcs
    hit_exit_pcs="$(grep -Eo '"SELUNE_EXIT_PC_HIT 0x[0-9a-fA-F]+"' "$log_file" | awk '{gsub(/"/,"",$2); print tolower($2)}' | sort -u || true)"
    if [ -z "$hit_exit_pcs" ]; then
        echo "incomplete|raw log reached zero concrete returning exit PCs of ${expected_entry}"
        return 0
    fi
    local epc
    for epc in $hit_exit_pcs; do
        if ! printf '%s' "$valid_exit_pcs_json" | jq -e --arg pc "$epc" 'index($pc) != null' >/dev/null 2>&1; then
            echo "incomplete|observed exit PC ${epc} not in live ELF returning exit PCs of ${expected_entry}"
            return 0
        fi
    done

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

# SFC-023 portable C helpers audit: use --helper-elf if supplied, else search inside --elf
HELPER_TARGET_ELF="$ELF_PATH"
HELPER_TARGET_DISASM="$DISASM_FILE"
HELPER_INFO_JSON="$ELF_INFO_JSON"
if [ -n "$HELPER_ELF_PATH" ]; then
    HELPER_TARGET_ELF="$HELPER_ELF_PATH"
    HELPER_INFO_JSON="$(detect_elf_info_json "$HELPER_ELF_PATH")"
    HELPER_ARCH="$(printf '%s' "$HELPER_INFO_JSON" | jq -r '.arch')"
    [ "$HELPER_ARCH" = "$ELF_ARCH" ] || fail "--helper-elf arch ($HELPER_ARCH) != --elf arch ($ELF_ARCH)"
    HELPER_TARGET_DISASM="${TMP_WORK}/helper.disasm"
    disassemble_elf "$HELPER_ELF_PATH" "$HELPER_ARCH" "$HELPER_TARGET_DISASM"
fi

mapfile -t HELPER_SYMS < <(jq -r --arg a "$ELF_ARCH" '.subject_symbols[$a].portable_helpers_sfc023[]' "$REGISTER_JSON")
HELPER_SYMS_JSON="[]"
HELPERS_PRESENT=0
HELPERS_DIVS=0
HELPERS_UNRES=0
for hsym in "${HELPER_SYMS[@]}"; do
    hmeta="$(analyze_symbol_disasm_json "$HELPER_TARGET_DISASM" "$ELF_ARCH" "$hsym")"
    HELPER_SYMS_JSON="$(printf '%s' "$HELPER_SYMS_JSON" | jq --argjson s "$hmeta" '. + [$s]')"
    if [ "$(printf '%s' "$hmeta" | jq -r '.present')" = "true" ]; then
        HELPERS_PRESENT=$((HELPERS_PRESENT + 1))
    fi
    HELPERS_DIVS=$((HELPERS_DIVS + $(printf '%s' "$hmeta" | jq -r '.variable_latency_div_count')))
    HELPERS_UNRES=$((HELPERS_UNRES + $(printf '%s' "$hmeta" | jq -r '.unresolved_calls')))
done
HELPER_AUDIT_JSON="$(jq -n \
    --argjson elf "$HELPER_INFO_JSON" \
    --argjson symbols "$HELPER_SYMS_JSON" \
    --argjson present_count "$HELPERS_PRESENT" \
    --argjson expected_count "${#HELPER_SYMS[@]}" \
    '{elf: $elf, present_count: $present_count, expected_count: $expected_count, symbols: $symbols}')"

# Linked call graph & entry frame bounds for signing core and portable helpers
SIGN_GRAPH_JSON="$(compute_entry_graph_json "$DISASM_FILE" "$ELF_ARCH" "sfj_vault_sign_core_ct_ws" 512)"
MONT_GRAPH_JSON="$(compute_entry_graph_json "$HELPER_TARGET_DISASM" "$ELF_ARCH" "mbcrypto_ct_mont_mul_mod_u256_ws" 128)"
SHA_GRAPH_JSON="$(compute_entry_graph_json "$HELPER_TARGET_DISASM" "$ELF_ARCH" "mbcrypto_sha256_compress_sw_ws" 128)"

if [ "$ELF_ARCH" = "aarch64" ]; then
    K1_CALLEE="sfj_k1_sign_core_ct_arm_in_dit"
    P256_CALLEE="sfj_p256_sign_core_ct_arm_in_dit"
else
    K1_CALLEE="sfj_k1_sign_core_ct_x86"
    P256_CALLEE="sfj_p256_sign_core_ct_x86"
fi

REACHES_K1="$(printf '%s' "$SIGN_GRAPH_JSON" | jq --arg c "$K1_CALLEE" '(.reachable_callees | index($c)) != null')"
REACHES_P256="$(printf '%s' "$SIGN_GRAPH_JSON" | jq --arg c "$P256_CALLEE" '(.reachable_callees | index($c)) != null')"
if [ "$ELF_ARCH" = "aarch64" ]; then
    REACHES_DIT_WIPE="$(printf '%s' "$SIGN_GRAPH_JSON" | jq '
        (.reachable_callees | index("sfj_arm_dit_enter")) != null and
        (.reachable_callees | index("sfj_arm_dit_is_active")) != null and
        (.reachable_callees | index("sfj_arm_dit_leave")) != null and
        (.reachable_callees | index("sfj_arm64_ws_wipe_verify_all")) != null
    ')"
else
    REACHES_DIT_WIPE="true"
fi

LINKED_GRAPH_JSON="$(jq -n \
    --argjson sign "$SIGN_GRAPH_JSON" \
    --argjson mont "$MONT_GRAPH_JSON" \
    --argjson sha "$SHA_GRAPH_JSON" \
    --argjson reaches_k1 "$REACHES_K1" \
    --argjson reaches_p256 "$REACHES_P256" \
    --argjson reaches_dit_wipe "$REACHES_DIT_WIPE" \
    '{
        signing_core_reaches_k1: $reaches_k1,
        signing_core_reaches_p256: $reaches_p256,
        signing_core_reaches_dit_and_wipe: $reaches_dit_wipe,
        entry_frames: {
            sfj_vault_sign_core_ct_ws: $sign,
            mbcrypto_ct_mont_mul_mod_u256_ws: $mont,
            mbcrypto_sha256_compress_sw_ws: $sha
        }
    }')"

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

# Detect live BINSEC/Rel, Bitwuzla, and unisim_archisec
HOST_ARCH="$(uname -m)"
RESOLVED_BINSEC=""
if [ -n "$BINSEC_BIN" ]; then
    [ -x "$BINSEC_BIN" ] && RESOLVED_BINSEC="$(readlink -f "$BINSEC_BIN")"
elif command -v binsec >/dev/null 2>&1; then
    RESOLVED_BINSEC="$(readlink -f "$(command -v binsec)")"
fi

RESOLVED_BITWUZLA=""
if [ -n "$BITWUZLA_BIN" ]; then
    [ -x "$BITWUZLA_BIN" ] && RESOLVED_BITWUZLA="$(readlink -f "$BITWUZLA_BIN")"
elif command -v bitwuzla >/dev/null 2>&1; then
    RESOLVED_BITWUZLA="$(readlink -f "$(command -v bitwuzla)")"
fi

BINSEC_PRESENT=0
BINSEC_VERSION="unavailable"
BINSEC_SHA="unavailable"
BINSEC_HAS_CHECKCT=0
BITWUZLA_SHA="unavailable"
UNISIM_VER="unavailable"
UNISIM_META_SHA="unavailable"
UNISIM_SRC_SHA="unavailable"
OPAM_EXPORT_SHA="unavailable"
TOOL_LOCK_SHA="unavailable"
STAGE0_SHA="unavailable"

if [ -n "$RESOLVED_BINSEC" ] && [ -x "$RESOLVED_BINSEC" ]; then
    BINSEC_PRESENT=1
    BINSEC_SHA="$(sha256sum "$RESOLVED_BINSEC" | awk '{print $1}')"
    BINSEC_VERSION="$("$RESOLVED_BINSEC" -version 2>&1 | head -n 1 | tr -d '\r' || echo unknown)"
    if "$RESOLVED_BINSEC" -help 2>&1 | grep -q 'checkct'; then
        BINSEC_HAS_CHECKCT=1
    fi
    OPAM_SWITCH_DIR="$(dirname "$(dirname "$RESOLVED_BINSEC")")"
    UNISIM_META="${OPAM_SWITCH_DIR}/lib/unisim_archisec/META"
    if [ -s "$UNISIM_META" ]; then
        UNISIM_META_SHA="$(sha256sum "$UNISIM_META" | awk '{print $1}')"
        UNISIM_VER="$(awk -F'"' '/^version[[:space:]]*=/ {print $2; exit}' "$UNISIM_META" || echo unavailable)"
    fi
fi

if [ -n "$RESOLVED_BITWUZLA" ] && [ -x "$RESOLVED_BITWUZLA" ]; then
    BITWUZLA_SHA="$(sha256sum "$RESOLVED_BITWUZLA" | awk '{print $1}')"
fi

if [ -s "$TOOL_LOCK" ] && jq empty "$TOOL_LOCK" >/dev/null 2>&1; then
    TOOL_LOCK_SHA="$(sha256sum "$TOOL_LOCK" | awk '{print $1}')"
    UNISIM_SRC_SHA="$(jq -r '.pinned_sources.unisim_archisec.sha256 // "unavailable"' "$TOOL_LOCK")"
    OPAM_REL="$(jq -r '.opam_switch.export_file // ""' "$TOOL_LOCK")"
    if [ -n "$OPAM_REL" ] && [ -s "${REPO_ROOT}/${OPAM_REL}" ]; then
        OPAM_EXPORT_SHA="$(sha256sum "${REPO_ROOT}/${OPAM_REL}" | awk '{print $1}')"
    fi
fi
if [ -s "$STAGE0_RECEIPT" ]; then
    STAGE0_SHA="$(sha256sum "$STAGE0_RECEIPT" | awk '{print $1}')"
fi

TOOL_LOCK_VERIFIED=false
STAGE0_QUALIFIED=false
TOOL_QUAL_ERR=""
if [ "$BINSEC_PRESENT" -eq 1 ]; then
    if TOOL_QUAL_OUT="$(validate_tool_lock_and_stage0 "$TOOL_LOCK" "$STAGE0_RECEIPT" "$HOST_ARCH" "$BINSEC_SHA" "$BITWUZLA_SHA" "$UNISIM_VER" "$UNISIM_META_SHA")"; then
        TOOL_LOCK_VERIFIED=true
        STAGE0_QUALIFIED=true
    else
        TOOL_QUAL_ERR="$TOOL_QUAL_OUT"
    fi
fi

# Define frozen expected closure matrix cell IDs per architecture (R1-#2)
if [ "$ELF_ARCH" = "aarch64" ]; then
    EXPECTED_MATRIX_IDS_JSON='[
        "sfc002_trace_equiv__k1",
        "sfc002_trace_equiv__p256",
        "sfc003_stack_erasure__k1",
        "sfc003_stack_erasure__p256",
        "sfc034_register_erasure__k1",
        "sfc034_register_erasure__p256",
        "sfc035_workspace_erasure__k1",
        "sfc035_workspace_erasure__p256",
        "sfc004_dit0__k1",
        "sfc004_dit1__k1",
        "sfc025_hwcap0__k1",
        "sfc004_dit0__p256",
        "sfc004_dit1__p256",
        "sfc025_hwcap0__p256",
        "sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws",
        "sfc023_helper__mbcrypto_sha256_compress_sw_ws"
    ]'
else
    EXPECTED_MATRIX_IDS_JSON='[
        "sfc002_trace_equiv__k1",
        "sfc002_trace_equiv__p256",
        "sfc003_stack_erasure__k1",
        "sfc003_stack_erasure__p256",
        "sfc034_register_erasure__k1",
        "sfc034_register_erasure__p256",
        "sfc035_workspace_erasure__k1",
        "sfc035_workspace_erasure__p256",
        "sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws",
        "sfc023_helper__mbcrypto_sha256_compress_sw_ws"
    ]'
fi

# Determine bundle mode: closure vs diagnostic (partial/subset runs ALWAYS diagnostic!)
BUNDLE_MODE="closure"
DIAGNOSTIC_REASONS=()
if [ "$MODE" = "disasm-audit" ]; then
    BUNDLE_MODE="diagnostic"
    DIAGNOSTIC_REASONS+=("disasm_audit_mode")
elif [ "$MODE" = "diagnostic" ]; then
    BUNDLE_MODE="diagnostic"
    DIAGNOSTIC_REASONS+=("explicit_diagnostic_mode")
fi
if [ "$RUN_CURVE_1" -ne 1 ] || [ "$RUN_CURVE_2" -ne 1 ]; then
    BUNDLE_MODE="diagnostic"
    DIAGNOSTIC_REASONS+=("subset_curves:${CURVES_ARG}")
fi
if [ "$HELPERS_PRESENT" -lt "${#HELPER_SYMS[@]}" ]; then
    BUNDLE_MODE="diagnostic"
    DIAGNOSTIC_REASONS+=("missing_sfc023_portable_helpers:${HELPERS_PRESENT}/${#HELPER_SYMS[@]}")
fi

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

run_binsec_matrix_cell() {
    local cell_id="$1"
    local property="$2"
    local spec_template="$3"
    local target_elf="$4"
    local target_disasm="$5"
    local entry_sym="$6"
    local curve_id="$7"
    local curve_name="$8"
    local profile="$9"
    local dit_entry_val="${10}"
    local hwcap_val="${11}"
    local expected_callee="${12}"
    local log_out="${13}"
    local stats_out="${14}"

    local target_elf_sha
    target_elf_sha="$(sha256sum "$target_elf" | awk '{print $1}')"

    local entry_graph valid_exit_pcs_json entry_addr expected_exit_csv
    entry_graph="$(printf '%s' "$LINKED_GRAPH_JSON" | jq --arg s "$entry_sym" '.entry_frames[$s]')"
    valid_exit_pcs_json="$(printf '%s' "$entry_graph" | jq -c '.ret_exit_pcs // []')"
    entry_addr="$(printf '%s' "$entry_graph" | jq -r '.entry_address // ""')"
    expected_exit_csv="$(printf '%s' "$valid_exit_pcs_json" | jq -r 'join(",")')"

    local inst_cfg="${TMP_WORK}/${cell_id}.cfg"
    local ret_hooks_file="${TMP_WORK}/${cell_id}_rethooks.cfg"
    local probes_file="${TMP_WORK}/${cell_id}_probes.cfg"

    local is_helper=0
    if [ "$property" = "sfc023_portable_helper_ct_erasure" ]; then
        is_helper=1
    fi

    # Build exact returning-exit PC hooks for entry_sym from live ELF disassembly
    : > "$ret_hooks_file"
    local rpc
    while IFS= read -r rpc; do
        [ -n "$rpc" ] || continue
        if [ "$is_helper" -eq 1 ]; then
            cat >> "$ret_hooks_file" <<EOF
hook ${rpc} with
  print ascii "SELUNE_EXIT_PC_HIT ${rpc}"
  @[0x0000000020010000<64>, 32] := 0<256>
  @[0x0000000020011000<64>, 64] := 0<512>
  @[0x0000000020012000<64>, 32] := 0<256>
end
EOF
        else
            cat >> "$ret_hooks_file" <<EOF
hook ${rpc} with
  print ascii "SELUNE_EXIT_PC_HIT ${rpc}"
  @[0x0000000020003000<64>, 32] := 0<256>
  @[0x0000000020004000<64>, 32] := 0<256>
end
EOF
        fi
    done < <(printf '%s' "$valid_exit_pcs_json" | jq -r '.[]')

    # Build entry + curve callee execution probe hooks
    {
        echo "hook <${entry_sym}> with"
        echo "  print ascii \"SELUNE_ENTRY_HIT ${entry_sym} curve=${curve_id}\""
        echo "end"
        if [ -n "$expected_callee" ]; then
            echo "hook <${expected_callee}> with"
            echo "  print ascii \"SELUNE_CURVE_CALLEE_HIT ${expected_callee}\""
            echo "end"
        fi
    } > "$probes_file"

    local has_placeholder=0
    if grep -Fq '@VAULT_RET_EXCLUSION_HOOKS@' "$spec_template"; then
        has_placeholder=1
    fi

    sed \
        -e "s|@ENTRY_SYMBOL@|${entry_sym}|g" \
        -e "s|@HELPER_SYMBOL@|${entry_sym}|g" \
        -e "s|@CURVE_ID@|${curve_id}|g" \
        -e "s|@DIT_ENTRY_VAL@|${dit_entry_val}|g" \
        -e "s|@HWCAP_DIT_ENABLED@|${hwcap_val}|g" \
        -e "s|@ADX_BMI2_ENABLED@|1|g" \
        -e "s|@SSE_DEPTH@|${SSE_DEPTH}|g" \
        -e "s|@SSE_TIMEOUT@|${TIMEOUT_S}|g" \
        "$spec_template" | awk -v hf="$ret_hooks_file" -v pf="$probes_file" -v has_ph="$has_placeholder" '
        /@VAULT_RET_EXCLUSION_HOOKS@/ {
            while ((getline hl < hf) > 0) print hl
            close(hf)
            next
        }
        /^explore all/ {
            if (has_ph == 0) {
                while ((getline hl < hf) > 0) print hl
                close(hf)
            }
            while ((getline pl < pf) > 0) print pl
            close(pf)
            print
            next
        }
        { print }
    ' > "$inst_cfg"

    local script_arg="$inst_cfg"
    if [ "$ELF_ARCH" = "aarch64" ] && [ "$is_helper" -eq 0 ] && [ -s "$DIT_STUBS_FILE" ]; then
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
        "$target_elf"
    )

    local req_erasure=0
    case "$property" in
        *erasure*) req_erasure=1 ;;
    esac

    local expect_callee_hit=0
    if [ -n "$expected_callee" ] && [ "$hwcap_val" = "1" ]; then
        expect_callee_hit=1
    fi

    local rc=0
    {
        echo "# selune-binsec-rel-log v2"
        echo "matrix_cell_id: ${cell_id}"
        echo "property: ${property}"
        echo "arch: ${ELF_ARCH}"
        echo "curve_id: ${curve_id}"
        echo "curve: ${curve_name}"
        echo "profile: ${profile}"
        echo "entry_symbol: ${entry_sym}"
        echo "entry_address: ${entry_addr}"
        echo "expected_exit_pcs: ${expected_exit_csv}"
        echo "expected_callee: ${expected_callee:-none}"
        echo "elf_basename: $(basename "$target_elf")"
        echo "elf_sha256: ${target_elf_sha}"
        echo "spec_sha256: $(sha256sum "$spec_template" | awk '{print $1}')"
        echo "command: ${cmd[*]}"
    } > "$log_out"

    timeout --kill-after=10 "${TIMEOUT_S}" "${cmd[@]}" >> "$log_out" 2>&1 || rc=$?
    local verdict_pair verdict detail
    verdict_pair="$(classify_binsec_log "$log_out" "$rc" "$DIT_PC_STUBS_JSON" "$req_erasure" "$entry_sym" "$expected_callee" "$expect_callee_hit" "$valid_exit_pcs_json")"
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

    local entry_hit=false callee_hit=false analyzed_exits_json="[]"
    if grep -Fq "\"SELUNE_ENTRY_HIT ${entry_sym} " "$log_out"; then
        entry_hit=true
    fi
    if [ -n "$expected_callee" ] && grep -Fq "\"SELUNE_CURVE_CALLEE_HIT ${expected_callee}\"" "$log_out"; then
        callee_hit=true
    fi
    analyzed_exits_json="$(grep -Eo '"SELUNE_EXIT_PC_HIT 0x[0-9a-fA-F]+"' "$log_out" | awk '{gsub(/"/,"",$2); print tolower($2)}' | sort -u | jq -R -s 'split("\n") | map(select(length > 0))')"

    jq -n \
        --arg cell_id "$cell_id" \
        --arg arch "$ELF_ARCH" \
        --argjson curve_id "$curve_id" \
        --arg curve "$curve_name" \
        --arg entry_symbol "$entry_sym" \
        --arg profile "$profile" \
        --arg property "$property" \
        --arg target_elf_sha256 "$target_elf_sha" \
        --arg expected_callee "${expected_callee:-none}" \
        --arg status "$verdict" \
        --arg detail "$detail" \
        --arg spec_path "tools/binsec/specs/$(basename "$spec_template")" \
        --arg spec_sha256 "$(sha256sum "$spec_template" | awk '{print $1}')" \
        --arg command_line "${cmd[*]}" \
        --arg raw_log_path "$(basename "$log_out")" \
        --arg raw_log_sha256 "$log_sha" \
        --argjson raw_log_bytes "$log_bytes" \
        --arg stats_toml_sha256 "$stats_sha" \
        --argjson entry_hit "$entry_hit" \
        --argjson expected_callee_hit "$callee_hit" \
        --argjson analyzed_exit_pcs "$analyzed_exits_json" \
        '{
            cell_id: $cell_id,
            arch: $arch,
            curve_id: $curve_id,
            curve: $curve,
            entry_symbol: $entry_symbol,
            profile: $profile,
            property: $property,
            target_elf_sha256: $target_elf_sha256,
            expected_callee: $expected_callee,
            status: $status,
            detail: $detail,
            spec_path: $spec_path,
            spec_sha256: $spec_sha256,
            command_line: $command_line,
            raw_log_path: $raw_log_path,
            raw_log_sha256: $raw_log_sha256,
            raw_log_bytes: $raw_log_bytes,
            stats_toml_sha256: $stats_toml_sha256,
            entry_hit: $entry_hit,
            expected_callee_hit: $expected_callee_hit,
            analyzed_exit_pcs: $analyzed_exit_pcs,
            unmodeled_instructions: []
        }'
}

MATRIX_CELLS_JSON="{}"
EXECUTED_IDS_JSON="[]"
add_matrix_cell() {
    local cid="$1"
    local cjson="$2"
    MATRIX_CELLS_JSON="$(printf '%s' "$MATRIX_CELLS_JSON" | jq --arg k "$cid" --argjson v "$cjson" '. + {($k): $v}')"
    EXECUTED_IDS_JSON="$(printf '%s' "$EXECUTED_IDS_JSON" | jq --arg k "$cid" '. + [$k]')"
}

OVERALL_STATUS="missing_tool"
STATUS_REASON=""
ADMITTED=false

if [ "$MODE" = "disasm-audit" ]; then
    OVERALL_STATUS="not_executed"
    STATUS_REASON="Disassembly-only audit mode (--mode disasm-audit); relational BINSEC/Rel proofs not executed. JasminSf018 stays OPEN."
    SFC002_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
    SFC023_JSON="$(make_unexecuted_check "not_executed" "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg")"
elif [ "$BINSEC_PRESENT" -eq 0 ]; then
    OVERALL_STATUS="missing_tool"
    STATUS_REASON="BINSEC/Rel 0.11.3 binary not installed on ${HOST_ARCH} host (failing closed, JasminSf018 remains OWED)."
    SFC002_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
    SFC023_JSON="$(make_unexecuted_check "missing_tool" "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg")"
elif [ "$BINSEC_HAS_CHECKCT" -eq 0 ]; then
    OVERALL_STATUS="unsupported"
    STATUS_REASON="Installed binsec binary lacks -checkct relational plugin; failing closed."
    SFC002_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
    SFC023_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg")"
elif [ "$TOOL_LOCK_VERIFIED" != "true" ] || [ "$STAGE0_QUALIFIED" != "true" ]; then
    OVERALL_STATUS="tool_lock_mismatch"
    STATUS_REASON="SFC-024 live tool lock or stage-0 qualification schema/fixture matrix check failed (${TOOL_QUAL_ERR:-unqualified}); refusing candidate admission."
    SFC002_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
    SFC023_JSON="$(make_unexecuted_check "unsupported" "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg")"
elif [ "$TOTAL_DIVS" -gt 0 ] || [ "$TOTAL_UNRES" -gt 0 ] || [ "$MISSING_SYMS" -gt 0 ] || [ "$HELPERS_DIVS" -gt 0 ] || [ "$HELPERS_UNRES" -gt 0 ]; then
    OVERALL_STATUS="failed"
    STATUS_REASON="Pre-analysis ELF disassembly gate failed (missing_syms=${MISSING_SYMS}, variable_latency_divs=$((TOTAL_DIVS + HELPERS_DIVS)), unresolved_calls=$((TOTAL_UNRES + HELPERS_UNRES)))."
    SFC002_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"
    SFC004_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg")"
    SFC023_JSON="$(make_unexecuted_check "failed" "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg")"
else
    # Execute frozen dual-curve (k1 + p256) + portable-helper BINSEC/Rel matrix
    MAIN_PROFILE="adx_bmi2_1"
    [ "$ELF_ARCH" = "aarch64" ] && MAIN_PROFILE="dit_hwcap1"

    CURVE_PAIRS=()
    [ "$RUN_CURVE_1" -eq 1 ] && CURVE_PAIRS+=("1:k1:secp256k1:${K1_CALLEE}")
    [ "$RUN_CURVE_2" -eq 1 ] && CURVE_PAIRS+=("2:p256:p256:${P256_CALLEE}")

    for cp in "${CURVE_PAIRS[@]}"; do
        IFS=':' read -r cid ctag cname ccallee <<< "$cp"
        for prop_spec in \
            "sfc002_trace_equiv:sfc002_trace_equiv_${ELF_ARCH}.cfg" \
            "sfc003_stack_erasure:sfc003_stack_erasure_${ELF_ARCH}.cfg" \
            "sfc034_register_erasure:sfc034_register_erasure_${ELF_ARCH}.cfg" \
            "sfc035_workspace_erasure:sfc035_workspace_erasure_${ELF_ARCH}.cfg"; do
            prop="${prop_spec%%:*}"
            sfile="${prop_spec#*:}"
            m_id="${prop}__${ctag}"
            c_res="$(run_binsec_matrix_cell "$m_id" "$prop" \
                "${SPECS_DIR}/${sfile}" "$ELF_PATH" "$DISASM_FILE" \
                "sfj_vault_sign_core_ct_ws" "$cid" "$cname" "$MAIN_PROFILE" \
                "0x0" "1" "$ccallee" \
                "${OUT_DIR}/raw_${m_id}_${ELF_ARCH}.log" \
                "${OUT_DIR}/stats_${m_id}_${ELF_ARCH}.toml")"
            add_matrix_cell "$m_id" "$c_res"
        done

        if [ "$ELF_ARCH" = "aarch64" ]; then
            c_d0="$(run_binsec_matrix_cell "sfc004_dit0__${ctag}" "sfc004_dit_restoration" \
                "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" "$ELF_PATH" "$DISASM_FILE" \
                "sfj_vault_sign_core_ct_ws" "$cid" "$cname" "dit_entry_0_hwcap1" \
                "0x0000000000000000" "1" "$ccallee" \
                "${OUT_DIR}/raw_sfc004_dit0__${ctag}_${ELF_ARCH}.log" \
                "${OUT_DIR}/stats_sfc004_dit0__${ctag}_${ELF_ARCH}.toml")"
            add_matrix_cell "sfc004_dit0__${ctag}" "$c_d0"

            c_d1="$(run_binsec_matrix_cell "sfc004_dit1__${ctag}" "sfc004_dit_restoration" \
                "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" "$ELF_PATH" "$DISASM_FILE" \
                "sfj_vault_sign_core_ct_ws" "$cid" "$cname" "dit_entry_1_hwcap1" \
                "0x0000000001000000" "1" "$ccallee" \
                "${OUT_DIR}/raw_sfc004_dit1__${ctag}_${ELF_ARCH}.log" \
                "${OUT_DIR}/stats_sfc004_dit1__${ctag}_${ELF_ARCH}.toml")"
            add_matrix_cell "sfc004_dit1__${ctag}" "$c_d1"

            c_h0="$(run_binsec_matrix_cell "sfc025_hwcap0__${ctag}" "sfc004_dit_restoration" \
                "${SPECS_DIR}/sfc004_dit_restore_aarch64.cfg" "$ELF_PATH" "$DISASM_FILE" \
                "sfj_vault_sign_core_ct_ws" "$cid" "$cname" "hwcap_absent" \
                "0x0000000000000000" "0" "$ccallee" \
                "${OUT_DIR}/raw_sfc025_hwcap0__${ctag}_${ELF_ARCH}.log" \
                "${OUT_DIR}/stats_sfc025_hwcap0__${ctag}_${ELF_ARCH}.toml")"
            add_matrix_cell "sfc025_hwcap0__${ctag}" "$c_h0"
        fi
    done

    # Execute SFC-023 portable C helpers when present
    for hsym in "${HELPER_SYMS[@]}"; do
        h_pres="$(printf '%s' "$LINKED_GRAPH_JSON" | jq -r --arg s "$hsym" '.entry_frames[$s].present')"
        if [ "$h_pres" = "true" ]; then
            m_id="sfc023_helper__${hsym}"
            c_h="$(run_binsec_matrix_cell "$m_id" "sfc023_portable_helper_ct_erasure" \
                "${SPECS_DIR}/sfc023_portable_helpers_${ELF_ARCH}.cfg" "$HELPER_TARGET_ELF" "$HELPER_TARGET_DISASM" \
                "$hsym" "0" "portable_helper" "portable_helper" \
                "0x0" "1" "" \
                "${OUT_DIR}/raw_${m_id}_${ELF_ARCH}.log" \
                "${OUT_DIR}/stats_${m_id}_${ELF_ARCH}.toml")"
            add_matrix_cell "$m_id" "$c_h"
        fi
    done

    # Summarize property-level checks conjunctively over BOTH curves / helpers
    summarize_dual_curve_prop() {
        local prop="$1"
        local spec_rel="$2"
        local k1_id="${prop}__k1"
        local p256_id="${prop}__p256"
        printf '%s' "$MATRIX_CELLS_JSON" | jq \
            --arg k1 "$k1_id" --arg p256 "$p256_id" \
            --arg sp "$spec_rel" \
            --arg ssha "$(printf '%s' "$SPECS_JSON" | jq -r --arg k "$spec_rel" '.[$k]')" '
            (.[$k1] // null) as $c1 |
            (.[$p256] // null) as $c2 |
            {
                status: (if ($c1 != null and $c2 != null and $c1.status == "proved" and $c2.status == "proved") then "proved"
                         elif ($c1 == null or $c2 == null) then "incomplete"
                         else "failed" end),
                spec_path: $sp,
                spec_sha256: $ssha,
                curve_cell_ids: [$k1, $p256],
                k1_status: ($c1.status // "not_executed"),
                p256_status: ($c2.status // "not_executed"),
                unmodeled_instructions: (($c1.unmodeled_instructions // []) + ($c2.unmodeled_instructions // []))
            }'
    }

    SFC002_JSON="$(summarize_dual_curve_prop "sfc002_trace_equiv" "tools/binsec/specs/sfc002_trace_equiv_${ELF_ARCH}.cfg")"
    SFC003_JSON="$(summarize_dual_curve_prop "sfc003_stack_erasure" "tools/binsec/specs/sfc003_stack_erasure_${ELF_ARCH}.cfg")"
    SFC034_JSON="$(summarize_dual_curve_prop "sfc034_register_erasure" "tools/binsec/specs/sfc034_register_erasure_${ELF_ARCH}.cfg")"
    SFC035_JSON="$(summarize_dual_curve_prop "sfc035_workspace_erasure" "tools/binsec/specs/sfc035_workspace_erasure_${ELF_ARCH}.cfg")"

    SFC023_JSON="$(printf '%s' "$MATRIX_CELLS_JSON" | jq \
        --arg sp "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg" \
        --arg ssha "$(printf '%s' "$SPECS_JSON" | jq -r --arg k "tools/binsec/specs/sfc023_portable_helpers_${ELF_ARCH}.cfg" '.[$k]')" '
        (.sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws // null) as $m |
        (.sfc023_helper__mbcrypto_sha256_compress_sw_ws // null) as $s |
        {
            status: (if ($m != null and $s != null and $m.status == "proved" and $s.status == "proved") then "proved"
                     elif ($m == null or $s == null) then "incomplete"
                     else "failed" end),
            spec_path: $sp,
            spec_sha256: $ssha,
            helper_cell_ids: [
                "sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws",
                "sfc023_helper__mbcrypto_sha256_compress_sw_ws"
            ],
            mont_mul_status: ($m.status // "not_executed"),
            sha256_compress_status: ($s.status // "not_executed"),
            unmodeled_instructions: (($m.unmodeled_instructions // []) + ($s.unmodeled_instructions // []))
        }')"

    if [ "$ELF_ARCH" = "aarch64" ]; then
        SFC004_JSON="$(printf '%s' "$MATRIX_CELLS_JSON" | jq \
            --arg sp "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg" \
            --arg ssha "$(printf '%s' "$SPECS_JSON" | jq -r --arg k "tools/binsec/specs/sfc004_dit_restore_aarch64.cfg" '.[$k]')" \
            --arg stub_sha "$DIT_PC_STUBS_SHA" '
            def conj($a; $b):
                if ($a != null and $b != null and $a.status == "proved" and $b.status == "proved") then "proved"
                elif ($a == null or $b == null) then "incomplete"
                else "failed" end;
            conj(.sfc004_dit0__k1; .sfc004_dit0__p256) as $d0 |
            conj(.sfc004_dit1__k1; .sfc004_dit1__p256) as $d1 |
            conj(.sfc025_hwcap0__k1; .sfc025_hwcap0__p256) as $h0 |
            {
                status: (if ($d0 == "proved" and $d1 == "proved" and $h0 == "proved") then "proved"
                         elif ($d0 == "incomplete" or $d1 == "incomplete" or $h0 == "incomplete") then "incomplete"
                         else "failed" end),
                dit_entry_0_status: $d0,
                dit_entry_1_status: $d1,
                hwcap_absent_status: $h0,
                curve_cell_ids: [
                    "sfc004_dit0__k1", "sfc004_dit1__k1", "sfc025_hwcap0__k1",
                    "sfc004_dit0__p256", "sfc004_dit1__p256", "sfc025_hwcap0__p256"
                ],
                spec_path: $sp,
                spec_sha256: $ssha,
                pc_bound_stubs_sha256: $stub_sha,
                unmodeled_instructions: []
            }')"
    else
        SFC004_JSON="$(jq -n '{status: "not_applicable_x86_64", note: "x86-64 DOITM posture recorded under A4_HardwareMicroarch"}')"
    fi

    # Verify matrix completeness and all-proved status
    MATRIX_COMPLETE=false
    if jq -n --argjson want "$EXPECTED_MATRIX_IDS_JSON" --argjson got "$EXECUTED_IDS_JSON" '($got | sort) == ($want | sort)' | grep -qx 'true'; then
        MATRIX_COMPLETE=true
    else
        BUNDLE_MODE="diagnostic"
        DIAGNOSTIC_REASONS+=("incomplete_proof_matrix")
    fi

    ALL_CELLS_PROVED="$(printf '%s' "$MATRIX_CELLS_JSON" | jq 'length > 0 and all(.[]; .status == "proved")')"
    FRAMES_COVERED="$(printf '%s' "$LINKED_GRAPH_JSON" | jq '
        .signing_core_reaches_k1 == true and
        .signing_core_reaches_p256 == true and
        .signing_core_reaches_dit_and_wipe == true and
        .entry_frames.sfj_vault_sign_core_ct_ws.stack_bound_covered == true and
        .entry_frames.mbcrypto_ct_mont_mul_mod_u256_ws.stack_bound_covered == true and
        .entry_frames.mbcrypto_sha256_compress_sw_ws.stack_bound_covered == true
    ')"

    if [ "$BUNDLE_MODE" = "closure" ] && [ "$MATRIX_COMPLETE" = "true" ] && [ "$ALL_CELLS_PROVED" = "true" ] && [ "$FRAMES_COVERED" = "true" ]; then
        OVERALL_STATUS="proved"
        ADMITTED=true
        STATUS_REASON="All frozen dual-curve (secp256k1 + P-256), SFC-023 portable helper, stack/register/workspace erasure, and architecture-specific BINSEC/Rel checks proved with linked graph & exit ID verification."
    elif [ "$BUNDLE_MODE" = "diagnostic" ]; then
        OVERALL_STATUS="diagnostic_subset"
        ADMITTED=false
        STATUS_REASON="Diagnostic/subset run (${DIAGNOSTIC_REASONS[*]:-partial}); non-admissible for closure."
    else
        OVERALL_STATUS="failed"
        ADMITTED=false
        STATUS_REASON="One or more matrix cells or linked-graph/frame-bound checks failed (matrix_complete=${MATRIX_COMPLETE}, all_cells_proved=${ALL_CELLS_PROVED}, frames_covered=${FRAMES_COVERED})."
    fi
fi

# Add named declassifications to SFC-002 object
SFC002_JSON="$(printf '%s' "$SFC002_JSON" | jq '. + {declassifications_used: ["rfc6979_retry", "s_zero_check", "low_s_normalization"]}')"

MATRIX_COMPLETE_FINAL="$(jq -n --argjson want "$EXPECTED_MATRIX_IDS_JSON" --argjson got "$EXECUTED_IDS_JSON" '($got | sort) == ($want | sort)')"
PROOF_MATRIX_JSON="$(jq -n \
    --arg matrix_version "v0.4.0-frozen-dual-curve-helpers" \
    --argjson expected_cell_ids "$EXPECTED_MATRIX_IDS_JSON" \
    --argjson executed_cell_ids "$EXECUTED_IDS_JSON" \
    --argjson complete "$MATRIX_COMPLETE_FINAL" \
    --argjson cells "$MATRIX_CELLS_JSON" \
    '{
        matrix_version: $matrix_version,
        expected_cell_ids: $expected_cell_ids,
        executed_cell_ids: $executed_cell_ids,
        complete: $complete,
        cells: $cells
    }')"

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
REQS_JSON='["SFC-002", "SFC-003", "SFC-005", "SFC-023", "SFC-024", "SFC-033", "SFC-034", "SFC-035"]'
if [ "$ELF_ARCH" = "aarch64" ]; then
    CLOSES_JSON='["JasminSf018", "R1-23", "R1-19"]'
    REQS_JSON='["SFC-002", "SFC-003", "SFC-004", "SFC-005", "SFC-023", "SFC-024", "SFC-025", "SFC-033", "SFC-034", "SFC-035"]'
fi

KEY_FPR="unsigned"
if [ -n "$SIGN_KEY" ]; then
    PUB_DER="${TMP_WORK}/signer_pub.der"
    openssl pkey -in "$SIGN_KEY" -pubout -outform DER -out "$PUB_DER" 2>/dev/null || fail "failed extracting Ed25519 public key from $SIGN_KEY"
    KEY_FPR="$(sha256sum "$PUB_DER" | awk '{print $1}')"
fi

UNSIGNED_JSON="${TMP_WORK}/bundle_unsigned.json"
jq -n \
    --arg schema "selune.sfc.rel-bundle.v1" \
    --arg mode "$BUNDLE_MODE" \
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
    --arg host_arch "$HOST_ARCH" \
    --arg binsec_ver "$BINSEC_VERSION" \
    --arg binsec_sha "$BINSEC_SHA" \
    --arg bitwuzla_sha "$BITWUZLA_SHA" \
    --arg unisim_ver "$UNISIM_VER" \
    --arg unisim_src_sha "$UNISIM_SRC_SHA" \
    --arg unisim_meta_sha "$UNISIM_META_SHA" \
    --arg opam_export_sha "$OPAM_EXPORT_SHA" \
    --arg tool_lock_sha "$TOOL_LOCK_SHA" \
    --argjson tool_lock_verified "$TOOL_LOCK_VERIFIED" \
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
    --argjson linked_graph "$LINKED_GRAPH_JSON" \
    --argjson specs "$SPECS_JSON" \
    --argjson proof_matrix "$PROOF_MATRIX_JSON" \
    --argjson sfc002 "$SFC002_JSON" \
    --argjson sfc003 "$SFC003_JSON" \
    --argjson sfc034 "$SFC034_JSON" \
    --argjson sfc035 "$SFC035_JSON" \
    --argjson sfc004 "$SFC004_JSON" \
    --argjson sfc023 "$SFC023_JSON" \
    '{
        schema: $schema,
        mode: $mode,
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
            host_arch: $host_arch,
            binary_sha256: $binsec_sha,
            solver: "Bitwuzla",
            solver_version: "0.11.0",
            bitwuzla_sha256: $bitwuzla_sha,
            unisim_archisec_version: $unisim_ver,
            unisim_archisec_source_sha256: $unisim_src_sha,
            unisim_archisec_meta_sha256: $unisim_meta_sha,
            opam_export_sha256: $opam_export_sha,
            tool_lock_sha256: $tool_lock_sha,
            tool_lock_verified: $tool_lock_verified,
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
        linked_graph: $linked_graph,
        specs: $specs,
        proof_matrix: $proof_matrix,
        checks: {
            sfc002_trace_equiv: $sfc002,
            sfc003_stack_erasure: $sfc003,
            sfc034_register_erasure: $sfc034,
            sfc035_workspace_erasure: $sfc035,
            sfc004_dit_restoration: $sfc004,
            sfc023_portable_helpers: $sfc023,
            controls: {
                leaky_branch_control_rejected: false,
                leaky_branch_log_path: "unavailable",
                leaky_branch_log_sha256: "unavailable",
                dead_store_control_rejected: false,
                dead_store_log_path: "unavailable",
                dead_store_log_sha256: "unavailable",
                unmodeled_sysreg_rejected: false,
                unmodeled_sysreg_log_path: "unavailable",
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

echo "INFO [run-linked-rel]: wrote ${OUT_BUNDLE} (mode=${BUNDLE_MODE} arch=${ELF_ARCH} status=${OVERALL_STATUS} admitted=${ADMITTED} syms=${TOTAL_PRESENT}/${TOTAL_EXPECTED} helpers=${HELPERS_PRESENT}/${#HELPER_SYMS[@]} divs=${TOTAL_DIVS} unres=${TOTAL_UNRES} non_abi_spills=${TOTAL_NON_ABI_SPILLS})"

if [ "$ADMITTED" != "true" ] && [ "$ALLOW_PROBE_STATUS" -ne 1 ]; then
    echo "FAIL [run-linked-rel]: fail-closed gate rejected admission (mode=${BUNDLE_MODE} status=${OVERALL_STATUS}): ${STATUS_REASON}" >&2
    exit 1
fi
