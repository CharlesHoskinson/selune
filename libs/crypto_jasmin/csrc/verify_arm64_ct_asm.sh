#!/usr/bin/env bash
# Deterministic 3-lane ARM64 Constant-Time Assembly & LLVM-IR Verifier
#
# Verifies GCC .s, Clang .s, and Clang LLVM-IR .ll for ARMv8-A constant-time
# field and point translation units without Python dependencies.
#
# Modes:
#   --field      <c_src> <gcc_s> <clang_s> <clang_ll>
#   --point      <c_src> <gcc_s> <clang_s> <clang_ll>
#   --point-c    <c_src>
#   --point-asm  <asm_file>
#   --point-ll   <ll_file>
set -euo pipefail

fail() {
    echo "FAIL [arm64-ct-verify]: $*" >&2
    exit 1
}

# Explicit grep negative-match check:
#   rc == 0 -> forbidden match found -> FAIL
#   rc == 1 -> no match -> PASS
#   rc >= 2 -> grep/IO error -> FAIL
grep_must_not_match() {
    local label="$1"
    local pattern="$2"
    local file="$3"
    test -s "$file" || fail "missing or empty file before grep ($label): $file"
    local out=""
    local rc=0
    out="$(grep -nE "$pattern" "$file" 2>&1)" || rc=$?
    if [ "$rc" -eq 0 ]; then
        echo "$out" | head -20 >&2
        fail "forbidden pattern ($label) found in $file"
    elif [ "$rc" -ne 1 ]; then
        fail "grep error (rc=$rc) checking ($label) in $file: $out"
    fi
}

# Explicit grep positive-match check:
#   rc == 0 -> match found -> PASS
#   rc == 1 -> missing required pattern -> FAIL
#   rc >= 2 -> grep/IO error -> FAIL
grep_must_match() {
    local label="$1"
    local pattern="$2"
    local file="$3"
    test -s "$file" || fail "missing or empty file before grep ($label): $file"
    local rc=0
    grep -qE "$pattern" "$file" || rc=$?
    if [ "$rc" -eq 1 ]; then
        fail "required pattern ($label) missing in $file"
    elif [ "$rc" -ne 0 ]; then
        fail "grep error (rc=$rc) checking ($label) in $file"
    fi
}

audit_field() {
    local c_src="$1" gcc_s="$2" clang_s="$3" clang_ll="$4"
    test -s "$c_src" || fail "missing or empty C source: $c_src"
    test -s "$gcc_s" || fail "missing or empty GCC asm: $gcc_s"
    test -s "$clang_s" || fail "missing or empty Clang asm: $clang_s"
    test -s "$clang_ll" || fail "missing or empty Clang LLVM-IR: $clang_ll"

    local asm
    for asm in "$gcc_s" "$clang_s"; do
        grep_must_match "mul instruction" '\bmul\b' "$asm"
        grep_must_match "umulh instruction" '\bumulh\b' "$asm"
        grep_must_not_match "conditional/indirect branch or division" \
            '^[[:space:]]+(cbz|cbnz|tbz|tbnz|b\.(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|b(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|bc\.[a-z]+|br|udiv|sdiv)[[:space:]]' \
            "$asm"
    done

    grep_must_not_match "LLVM-IR branch/switch/division" \
        '(^|[[:space:]])(br[[:space:]]+i1|condbr[[:space:]]+i1|switch[[:space:]]|indirectbr[[:space:]]|udiv[[:space:]]|sdiv[[:space:]]|urem[[:space:]]|srem[[:space:]])' \
        "$clang_ll"

    echo "PASS [3-lane ARM64 CT field: 0 branches, 0 div] $(basename "$c_src")"
}

audit_point_c() {
    local c_src="$1"
    test -s "$c_src" || fail "missing or empty C source: $c_src"

    awk '
    BEGIN { in_blk = 0; for_cnt = 0; err = 0 }
    {
        line = $0
        out = ""
        i = 1
        n = length(line)
        while (i <= n) {
            c2 = substr(line, i, 2)
            if (in_blk) {
                if (c2 == "*/") { in_blk = 0; i += 2 }
                else { i++ }
            } else {
                if (c2 == "/*") { in_blk = 1; i += 2 }
                else if (c2 == "//") { break }
                else { out = out substr(line, i, 1); i++ }
            }
        }
        # Skip preprocessor directives
        if (out ~ /^[[:space:]]*#/) next
        # Strip string literals
        gsub(/"([^"\\]|\\.)*"/, "\"\"", out)

        if (out ~ /(^|[^A-Za-z0-9_])if[[:space:]]*\(/) {
            printf("FAIL [c-src] %s:%d: forbidden if statement: %s\n", FILENAME, NR, out) > "/dev/stderr"
            err++
        }
        if (out ~ /(^|[^A-Za-z0-9_])switch[[:space:]]*\(/) {
            printf("FAIL [c-src] %s:%d: forbidden switch statement: %s\n", FILENAME, NR, out) > "/dev/stderr"
            err++
        }
        if (out ~ /(^|[^A-Za-z0-9_])goto[[:space:]]+/) {
            printf("FAIL [c-src] %s:%d: forbidden goto statement: %s\n", FILENAME, NR, out) > "/dev/stderr"
            err++
        }
        if (out ~ /(^|[^A-Za-z0-9_])while[[:space:]]*\(/) {
            if (out !~ /\}[[:space:]]*while[[:space:]]*\([[:space:]]*0[[:space:]]*\)/) {
                printf("FAIL [c-src] %s:%d: forbidden while loop: %s\n", FILENAME, NR, out) > "/dev/stderr"
                err++
            }
        }
        if (out ~ /(^|[^A-Za-z0-9_])for[[:space:]]*\(/) {
            for_cnt++
            # Every for-loop bound must be a compile-time constant or fixed scrub size n
            if (out !~ /for[[:space:]]*\([^;]*;[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*(<|<=|>|>=|!=)[[:space:]]*([0-9]+(U|UL|ULL|L|LL)?|n)[[:space:]]*;/) {
                printf("FAIL [c-src] %s:%d: non-constant for-loop bound: %s\n", FILENAME, NR, out) > "/dev/stderr"
                err++
            }
        }
    }
    END {
        if (err > 0) exit 1
        printf("c_public_for_loops=%d ", for_cnt)
    }
    ' "$c_src"
}

audit_point_asm() {
    local asm="$1"
    test -s "$asm" || fail "missing or empty asm: $asm"

    grep_must_match "mul instruction" '\bmul\b' "$asm"
    grep_must_match "umulh instruction" '\bumulh\b' "$asm"
    grep_must_not_match "division or indirect branch" \
        '^[[:space:]]+(udiv|sdiv|br)[[:space:]]' \
        "$asm"
    grep_must_not_match "cbz/cbnz/tbz/tbnz secret-register branch" \
        '^[[:space:]]+(cbz|cbnz|tbz|tbnz)[[:space:]]' \
        "$asm"

    awk '
    /^[.A-Za-z_][A-Za-z0-9_.$]*:/ {
        lbl = $1
        sub(/:.*/, "", lbl)
        lbl_line[lbl] = NR
    }
    {
        lines[NR] = $0
    }
    END {
        err = 0
        loop_cnt = 0
        chk_cnt = 0
        for (i = 1; i <= NR; i++) {
            ln = lines[i]
            if (ln !~ /^[[:space:]]+(b\.(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|b(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|bc\.[a-z]+)[[:space:]]/) {
                continue
            }
            # Extract opcode and target label
            clean = ln
            sub(/\/\/.*/, "", clean)
            sub(/^[[:space:]]+/, "", clean)
            sub(/[[:space:]]+$/, "", clean)
            n = split(clean, tok, /[[:space:]]+/)
            op = tok[1]
            tgt = tok[2]

            if (op != "bne" && op != "b.ne") {
                printf("FAIL [asm] %s:%d: forbidden conditional branch opcode %s (%s)\n", FILENAME, i, op, clean) > "/dev/stderr"
                err++
                continue
            }
            if (!(tgt in lbl_line)) {
                printf("FAIL [asm] %s:%d: unresolved branch target %s\n", FILENAME, i, tgt) > "/dev/stderr"
                err++
                continue
            }
            tline = lbl_line[tgt]

            if (tline > i) {
                # Forward branch: ONLY compiler stack-protector epilogue check is permitted.
                has_guard = 0
                has_cmp = 0
                start_scan = (i > 10 ? i - 10 : 1)
                for (k = i - 1; k >= start_scan; k--) {
                    if (lines[k] ~ /__stack_chk_guard/) has_guard = 1
                    if (lines[k] ~ /^[[:space:]]+(cmp|subs)[[:space:]]/) has_cmp = 1
                }
                # First real instruction at target must be bl __stack_chk_fail
                first_insn = ""
                for (k = tline + 1; k <= NR && k <= tline + 12; k++) {
                    s = lines[k]
                    sub(/\/\/.*/, "", s)
                    sub(/^[[:space:]]+/, "", s)
                    sub(/[[:space:]]+$/, "", s)
                    if (s == "" || s ~ /^\./ || s ~ /^[.A-Za-z_][A-Za-z0-9_.$]*:$/) continue
                    first_insn = s
                    break
                }
                if (!has_guard || !has_cmp || first_insn !~ /^bl[[:space:]]+__stack_chk_fail([[:space:]]|$)/) {
                    printf("FAIL [asm] %s:%d: forbidden forward conditional branch %s -> %s (first_insn=%s)\n",
                           FILENAME, i, clean, tgt, first_insn) > "/dev/stderr"
                    err++
                    continue
                }
                chk_cnt++
            } else {
                # Backward branch: must be a fixed-bound public loop backedge.
                # Locate the nearest flag-setting instruction inside [tline .. i-1].
                flag_line = 0
                flag_insn = ""
                for (k = i - 1; k > tline; k--) {
                    s = lines[k]
                    sub(/\/\/.*/, "", s)
                    sub(/^[[:space:]]+/, "", s)
                    if (s == "" || s ~ /^\./ || s ~ /^[.A-Za-z_][A-Za-z0-9_.$]*:$/) continue
                    if (s ~ /^(cmp|cmn|tst|subs|adds|ands|bics|ccmp|ccmn|sbcs|adcs|ngcs|negs|bl|blr)[[:space:]]/) {
                        flag_line = k
                        flag_insn = s
                        break
                    }
                }
                if (flag_line == 0) {
                    printf("FAIL [asm] %s:%d: backedge %s has no flag-setting induction check in loop body\n",
                           FILENAME, i, clean) > "/dev/stderr"
                    err++
                    continue
                }
                # Form 1: unit countdown subs r, r, #1
                if (flag_insn ~ /^subs[[:space:]]+([wx][0-9]+),[[:space:]]*([wx][0-9]+),[[:space:]]*#?1([[:space:]]|$)/) {
                    split(flag_insn, ft, /[[:space:],]+/)
                    if (ft[2] != ft[3]) {
                        printf("FAIL [asm] %s:%d: non-self countdown %s\n", FILENAME, i, flag_insn) > "/dev/stderr"
                        err++
                        continue
                    }
                    loop_cnt++
                }
                # Form 2: compare induction reg against compile-time integer immediate
                else if (flag_insn ~ /^cmp[[:space:]]+([wx][0-9]+),[[:space:]]*#?(0x[0-9a-fA-F]+|[0-9]+)([[:space:]]|$)/) {
                    loop_cnt++
                }
                # Form 3: pointer induction cmp r_end, r_ptr where r_ptr is stepped by a compile-time constant
                # inside [tline .. i-1] and r_end is loaded from a loop-invariant stack slot.
                else if (flag_insn ~ /^cmp[[:space:]]+(x[0-9]+),[[:space:]]*(x[0-9]+)([[:space:]]|$)/) {
                    split(flag_insn, ft, /[[:space:],]+/)
                    r1 = ft[2]; r2 = ft[3]
                    # Check if one reg is stepped by constant add r, r, #?imm in [tline..i-1]
                    # and the other is loaded from a stack slot [sp, offset] initialized before
                    # tline from a constant-offset pointer addition (add tmp, base, const_or_imm).
                    r1_slot = ""; r2_slot = ""
                    r1_stepped = 0; r2_stepped = 0
                    for (k = flag_line - 1; k > tline && k >= flag_line - 6; k--) {
                        if (lines[k] ~ ("^[[:space:]]+ldr[[:space:]]+" r1 ",[[:space:]]*\\[sp,[[:space:]]*#?[0-9]+\\]")) {
                            s = lines[k]; sub(/^.*\[sp,[[:space:]]*#?/, "", s); sub(/\].*$/, "", s); r1_slot = s
                        }
                        if (lines[k] ~ ("^[[:space:]]+ldr[[:space:]]+" r2 ",[[:space:]]*\\[sp,[[:space:]]*#?[0-9]+\\]")) {
                            s = lines[k]; sub(/^.*\[sp,[[:space:]]*#?/, "", s); sub(/\].*$/, "", s); r2_slot = s
                        }
                    }
                    for (k = tline + 1; k < i; k++) {
                        if (lines[k] ~ ("^[[:space:]]+add[[:space:]]+" r2 ",[[:space:]]*" r2 ",[[:space:]]*#?[0-9]+")) r2_stepped = 1
                        if (lines[k] ~ ("^[[:space:]]+add[[:space:]]+" r1 ",[[:space:]]*" r1 ",[[:space:]]*#?[0-9]+")) r1_stepped = 1
                    }
                    slot_const = 0
                    chk_slot = (r1_slot != "" && r2_stepped) ? r1_slot : ((r2_slot != "" && r1_stepped) ? r2_slot : "")
                    if (chk_slot != "") {
                        pre_start = (tline > 40 ? tline - 40 : 1)
                        for (k = tline - 1; k >= pre_start; k--) {
                            if (lines[k] ~ ("^[[:space:]]+(str|stp)[[:space:]]+.*\\[sp,[[:space:]]*#?" chk_slot "\\]")) {
                                # Confirm a constant-offset add/mov produced the stored bound right above
                                st_start = (k > 25 ? k - 25 : 1)
                                for (m = k - 1; m >= st_start; m--) {
                                    if (lines[m] ~ /^[[:space:]]+(add[[:space:]]+x[0-9]+,[[:space:]]*x[0-9]+,[[:space:]]*#?[0-9]+|mov[[:space:]]+x[0-9]+,[[:space:]]*#?[0-9]+)/) {
                                        slot_const = 1
                                        break
                                    }
                                }
                                break
                            }
                        }
                    }
                    if (slot_const && ((r1_slot != "" && r2_stepped) || (r2_slot != "" && r1_stepped))) {
                        loop_cnt++
                    } else {
                        printf("FAIL [asm] %s:%d: unverified register-compare backedge %s (flag_insn=%s)\n",
                               FILENAME, i, clean, flag_insn) > "/dev/stderr"
                        err++
                        continue
                    }
                } else {
                    printf("FAIL [asm] %s:%d: forbidden flag-setting op before backedge %s (flag_insn=%s)\n",
                           FILENAME, i, clean, flag_insn) > "/dev/stderr"
                    err++
                    continue
                }
            }
        }
        if (err > 0) exit 1
        printf("loop_backedges=%d stack_chk_guards=%d ", loop_cnt, chk_cnt)
    }
    ' "$asm"
}

audit_point_ll() {
    local ll="$1"
    test -s "$ll" || fail "missing or empty LLVM-IR: $ll"

    grep_must_not_match "LLVM-IR switch/indirectbr/condbr/division" \
        '(^|[[:space:]])(condbr[[:space:]]+i1|switch[[:space:]]|indirectbr[[:space:]]|udiv[[:space:]]|sdiv[[:space:]]|urem[[:space:]]|srem[[:space:]])' \
        "$ll"

    awk '
    function trim(s) {
        sub(/^[[:space:]]+/, "", s)
        sub(/[[:space:]]+$/, "", s)
        return s
    }
    function check_function(fn_name,    b, ln, cond, tlbl, flbl, cdef, op, ty, lhs, rhs,
                            iv_cand, bound_str, sdef, iv, step_var, pdef,
                            m1, m2, v1, b1, v2, b2, init_ok, step_ok, header_blk) {
        for (b = 1; b <= br_cnt; b++) {
            ln = br_line[b]
            br_str = br_text[b]
            cur = br_blk[b]

            # Parse: br i1 %cond, label %tlbl, label %flbl [, !llvm.loop ...]
            if (br_str !~ /^br[[:space:]]+i1[[:space:]]+%[A-Za-z0-9_.]+,[[:space:]]*label[[:space:]]+%[A-Za-z0-9_.]+,[[:space:]]*label[[:space:]]+%[A-Za-z0-9_.]+/) {
                printf("FAIL [llvm-ir] %s:%d (%s): unparseable br i1: %s\n", FILENAME, ln, fn_name, br_str) > "/dev/stderr"
                err++
                continue
            }
            if (br_str !~ /!llvm\.loop/) {
                printf("FAIL [llvm-ir] %s:%d (%s): non-loop br i1 (missing !llvm.loop): %s\n", FILENAME, ln, fn_name, br_str) > "/dev/stderr"
                err++
                continue
            }
            tmp = br_str
            sub(/^br[[:space:]]+i1[[:space:]]+/, "", tmp)
            split(tmp, parts, /,[[:space:]]*/)
            cond = trim(parts[1])
            tlbl = trim(parts[2]); sub(/^label[[:space:]]+%/, "", tlbl)
            flbl = trim(parts[3]); sub(/^label[[:space:]]+%/, "", flbl)
            sub(/[[:space:]].*$/, "", flbl)

            if (!(cond in def)) {
                printf("FAIL [llvm-ir] %s:%d (%s): br i1 condition %s is not a local SSA def (arg/secret?)\n",
                       FILENAME, ln, fn_name, cond) > "/dev/stderr"
                err++
                continue
            }
            cdef = def[cond]
            # Must be icmp (eq|ne|ult|ule|slt|sle) i(32|64) <lhs>, <rhs>
            if (cdef !~ /^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*icmp[[:space:]]+(eq|ne|ult|ule|slt|sle)[[:space:]]+i(32|64)[[:space:]]+/) {
                printf("FAIL [llvm-ir] %s:%d (%s): br i1 condition is not integer icmp: %s\n",
                       FILENAME, ln, fn_name, cdef) > "/dev/stderr"
                err++
                continue
            }
            rhs_part = cdef
            sub(/^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*icmp[[:space:]]+(eq|ne|ult|ule|slt|sle)[[:space:]]+i(32|64)[[:space:]]+/, "", rhs_part)
            split(rhs_part, cmp_ops, /,[[:space:]]*/)
            lhs = trim(cmp_ops[1])
            rhs = trim(cmp_ops[2]); sub(/[[:space:]].*$/, "", rhs)

            if (lhs ~ /^%/ && rhs ~ /^-?[0-9]+$/) {
                iv_cand = lhs; bound_str = rhs
            } else if (rhs ~ /^%/ && lhs ~ /^-?[0-9]+$/) {
                iv_cand = rhs; bound_str = lhs
            } else {
                printf("FAIL [llvm-ir] %s:%d (%s): icmp bound is not compile-time constant: %s\n",
                       FILENAME, ln, fn_name, cdef) > "/dev/stderr"
                err++
                continue
            }

            if (!(iv_cand in def)) {
                printf("FAIL [llvm-ir] %s:%d (%s): icmp operand %s not local SSA def\n",
                       FILENAME, ln, fn_name, iv_cand) > "/dev/stderr"
                err++
                continue
            }
            sdef = def[iv_cand]
            iv = ""
            step_var = ""
            if (sdef ~ /^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*(add|sub)[[:space:]]+(nuw[[:space:]]+)?(nsw[[:space:]]+)?i(32|64)[[:space:]]+%[A-Za-z0-9_.]+,[[:space:]]*-?[0-9]+/) {
                step_var = iv_cand
                t2 = sdef
                sub(/^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*(add|sub)[[:space:]]+(nuw[[:space:]]+)?(nsw[[:space:]]+)?i(32|64)[[:space:]]+/, "", t2)
                split(t2, so, /,[[:space:]]*/)
                iv = trim(so[1])
            } else if (sdef ~ /^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*phi[[:space:]]+i(32|64)[[:space:]]+/) {
                iv = iv_cand
            } else {
                printf("FAIL [llvm-ir] %s:%d (%s): icmp operand %s is not a constant-stepped loop induction var: %s\n",
                       FILENAME, ln, fn_name, iv_cand, sdef) > "/dev/stderr"
                err++
                continue
            }

            if (!(iv in def)) {
                printf("FAIL [llvm-ir] %s:%d (%s): induction var %s has no phi def\n",
                       FILENAME, ln, fn_name, iv) > "/dev/stderr"
                err++
                continue
            }
            pdef = def[iv]
            if (pdef !~ /^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*phi[[:space:]]+i(32|64)[[:space:]]+\[[^]]+\],[[:space:]]*\[[^]]+\]$/) {
                printf("FAIL [llvm-ir] %s:%d (%s): induction var %s is not a 2-incoming integer phi: %s\n",
                       FILENAME, ln, fn_name, iv, pdef) > "/dev/stderr"
                err++
                continue
            }
            # Extract the two [ val, %blk ] incoming edges of the phi
            t3 = pdef
            sub(/^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*phi[[:space:]]+i(32|64)[[:space:]]+\[/, "", t3)
            sub(/\]$/, "", t3)
            split(t3, edges, /\],[[:space:]]*\[/)
            split(edges[1], e1, /,[[:space:]]*/)
            split(edges[2], e2, /,[[:space:]]*/)
            v1 = trim(e1[1]); b1 = trim(e1[2]); sub(/^%/, "", b1)
            v2 = trim(e2[1]); b2 = trim(e2[2]); sub(/^%/, "", b2)

            init_ok = 0; step_ok = 0
            if (v1 ~ /^-?[0-9]+$/ && b2 == cur) {
                init_ok = 1
                if (step_var != "" && v2 == step_var) step_ok = 1
                else if (step_var == "" && (v2 in def) && def[v2] ~ ("^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*(add|sub)[[:space:]]+(nuw[[:space:]]+)?(nsw[[:space:]]+)?i(32|64)[[:space:]]+" iv ",[[:space:]]*-?[0-9]+")) step_ok = 1
            } else if (v2 ~ /^-?[0-9]+$/ && b1 == cur) {
                init_ok = 1
                if (step_var != "" && v1 == step_var) step_ok = 1
                else if (step_var == "" && (v1 in def) && def[v1] ~ ("^%[A-Za-z0-9_.]+[[:space:]]*=[[:space:]]*(add|sub)[[:space:]]+(nuw[[:space:]]+)?(nsw[[:space:]]+)?i(32|64)[[:space:]]+" iv ",[[:space:]]*-?[0-9]+")) step_ok = 1
            }

            header_blk = def_blk[iv]
            if (!init_ok || !step_ok || (tlbl != header_blk && flbl != header_blk)) {
                printf("FAIL [llvm-ir] %s:%d (%s): phi/backedge induction check failed (phi=%s, header=%%%s, targets=%%%s/%%%s, latch=%%%s)\n",
                       FILENAME, ln, fn_name, pdef, header_blk, tlbl, flbl, cur) > "/dev/stderr"
                err++
                continue
            }
            total_verified++
        }
    }
    BEGIN { in_fn = 0; err = 0; total_verified = 0 }
    /^define / {
        in_fn = 1
        fn_name = $0
        sub(/^define[^{]*@/, "@", fn_name)
        sub(/\(.*/, "", fn_name)
        delete def
        delete def_blk
        delete br_line
        delete br_text
        delete br_blk
        br_cnt = 0
        cur_blk = "entry"
        next
    }
    /^\}/ {
        if (in_fn) {
            check_function(fn_name)
            in_fn = 0
        }
        next
    }
    in_fn {
        s = trim($0)
        if (s ~ /^[A-Za-z0-9_.]+:/) {
            cur_blk = s
            sub(/:.*/, "", cur_blk)
            next
        }
        if (s ~ /^%[A-Za-z0-9_.]+[[:space:]]*=/) {
            v = s
            sub(/[[:space:]]*=.*/, "", v)
            def[v] = s
            def_blk[v] = cur_blk
        }
        if (s ~ /^br[[:space:]]+i1[[:space:]]/) {
            br_cnt++
            br_line[br_cnt] = NR
            br_text[br_cnt] = s
            br_blk[br_cnt] = cur_blk
        }
    }
    END {
        if (err > 0) exit 1
        printf("ll_verified_loop_br_i1=%d", total_verified)
    }
    ' "$ll"
}

audit_point() {
    local c_src="$1" gcc_s="$2" clang_s="$3" clang_ll="$4"
    local c_summary gcc_summary clang_summary ll_summary
    c_summary="$(audit_point_c "$c_src")"
    gcc_summary="$(audit_point_asm "$gcc_s")"
    clang_summary="$(audit_point_asm "$clang_s")"
    ll_summary="$(audit_point_ll "$clang_ll")"
    echo "PASS [3-lane ARM64 CT point: 0 secret branches, 0 div] $(basename "$c_src") (${c_summary}gcc:{${gcc_summary% }} clang:{${clang_summary% }} llvm_ir:{${ll_summary}})"
}

run_neg_control() {
    local work_dir="$1" gcc_bin="$2" clang_bin="$3" cflags="$4"
    test -n "$work_dir" && test "$work_dir" != "/" || fail "unsafe negative-control work_dir: $work_dir"
    local neg_dir="${work_dir}/ct-neg-ctrl"
    rm -rf "${neg_dir:?}"
    mkdir -p "$neg_dir"

    local neg_c="${neg_dir}/neg_secret_branch.c"
    local neg_gcc_s="${neg_dir}/neg_secret_branch_gcc.s"
    local neg_clang_s="${neg_dir}/neg_secret_branch_clang.s"
    local neg_clang_ll="${neg_dir}/neg_secret_branch_clang.ll"

    cat <<'EOF' > "$neg_c"
#include <stdint.h>
extern void sfj_neg_ctrl_sink(uint64_t x);
uint64_t sfj_neg_ctrl_secret_branch(const uint64_t k[4], uint64_t a, uint64_t b)
{
    unsigned __int128 prod = (unsigned __int128)a * (unsigned __int128)b;
    uint64_t lo = (uint64_t)prod;
    uint64_t hi = (uint64_t)(prod >> 64);
    if (k[0] & 1ULL) {
        sfj_neg_ctrl_sink(lo ^ hi);
    }
    return lo + hi;
}
EOF

    # shellcheck disable=SC2086
    "$gcc_bin" $cflags -S "$neg_c" -o "$neg_gcc_s"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags -S "$neg_c" -o "$neg_clang_s"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags -S -emit-llvm "$neg_c" -o "$neg_clang_ll"

    test -s "$neg_gcc_s" || fail "negative control failed to emit GCC asm"
    test -s "$neg_clang_s" || fail "negative control failed to emit Clang asm"
    test -s "$neg_clang_ll" || fail "negative control failed to emit Clang LLVM-IR"

    local rc=0
    ( audit_point_c "$neg_c" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 1 ] || fail "negative control C-source lane did not fail with exit 1 (got rc=$rc)"

    rc=0
    ( audit_point_asm "$neg_gcc_s" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 1 ] || fail "negative control GCC-asm lane did not fail with exit 1 (got rc=$rc)"

    rc=0
    ( audit_point_asm "$neg_clang_s" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 1 ] || fail "negative control Clang-asm lane did not fail with exit 1 (got rc=$rc)"

    rc=0
    ( audit_point_ll "$neg_clang_ll" ) >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 1 ] || fail "negative control Clang-LLVM-IR lane did not fail with exit 1 (got rc=$rc)"

    rm -rf "${neg_dir:?}"
    echo "PASS [3-lane ARM64 CT negative control] secret if (k[0] & 1) rejected (exit 1 on C, GCC .s, Clang .s, Clang .ll)"
}

mode="${1:-}"
case "$mode" in
    --field)
        [ "$#" -eq 5 ] || fail "usage: $0 --field <c_src> <gcc_s> <clang_s> <clang_ll>"
        audit_field "$2" "$3" "$4" "$5"
        ;;
    --point)
        [ "$#" -eq 5 ] || fail "usage: $0 --point <c_src> <gcc_s> <clang_s> <clang_ll>"
        audit_point "$2" "$3" "$4" "$5"
        ;;
    --point-c)
        [ "$#" -eq 2 ] || fail "usage: $0 --point-c <c_src>"
        audit_point_c "$2" >/dev/null
        ;;
    --point-asm)
        [ "$#" -eq 2 ] || fail "usage: $0 --point-asm <asm_file>"
        audit_point_asm "$2" >/dev/null
        ;;
    --point-ll)
        [ "$#" -eq 2 ] || fail "usage: $0 --point-ll <ll_file>"
        audit_point_ll "$2" >/dev/null
        ;;
    --neg-control)
        [ "$#" -eq 5 ] || fail "usage: $0 --neg-control <work_dir> <gcc> <clang> <cflags>"
        run_neg_control "$2" "$3" "$4" "$5"
        ;;
    *)
        fail "unknown mode: $mode"
        ;;
esac
