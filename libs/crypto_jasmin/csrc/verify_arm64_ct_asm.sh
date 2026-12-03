#!/usr/bin/env bash
# Deterministic 3-lane ARM64 Constant-Time Assembly & LLVM-IR Verifier
#
# Verifies GCC .s, Clang .s, and Clang LLVM-IR .ll for ARMv8-A constant-time
# field and point translation units without Python dependencies.
#
# Modes:
#   --field           <c_src> <gcc_s> <clang_s> <clang_ll>
#   --point           <c_src> <gcc_s> <clang_s> <clang_ll>
#   --point-c         <c_src>
#   --point-asm       <asm_file>
#   --point-ll        <ll_file>
#   --neg-control     <work_dir> <gcc> <clang> <cflags>
#   --dit-ownership   <dispatch_s> <bridge_s> <k1_point_s> <p256_point_s>
#   --dit-linked      <elf_binary>
#   --dit-neg-control <work_dir> <gcc> <clang> <cflags_common> <cflags_arm_ct>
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

# Pathwise Dataflow-Tracked CFG Verifier for ARM64 Single-Outer PSTATE.DIT Ownership
# (V032-H-022 / R1-02 / R1-19)
#
# Parses ARM64 assembly (.s from GCC/Clang) OR final linked ELF disassembly (`objdump -d`)
# into per-file, per-function control-flow graphs (stripping `.part`/`.cold`/`.isra`/
# `.constprop`/`.lto_priv`/`.llvm` suffixes and keying all address/symbol/label maps by
# `cur_file SUBSEP ...`) and runs abstract dataflow + path-correlated CFG reachability proving:
#   (a) DIT readback return value (`w0`/`x0` from `sfj_arm_dit_is_active` / `sfj_arm_dit_read_active`
#       or inline `mrs ... dit` bit 24) flows through exact register/flag operations into the
#       conditional guard branch (`cbz`/`cbnz`/`tbz`/`tbnz`/`b.eq`/`b.ne`) that strictly dominates
#       every `*_in_dit` secret kernel call on EVERY reachable entry path;
#   (b) The exact saved prior DIT token register from `sfj_arm_dit_enter` flows intact into `x0`
#       of `sfj_arm_dit_leave` on EVERY reachable acquired-guard exit (normal, retry, `!dit_before`,
#       `!dit_after`, and wipe-failure exits), and post-secret readback is consumed before leaving;
#   (c) `isb` instructions are counted along the EXACT SAME interprocedural linked paths
#       (`sfj_arm_dit_enter` outcome-correlated -> bridge -> `*_in_dit` -> `sfj_arm_dit_leave`
#       outcome-correlated), never merely adding per-callee static minimums;
#   (d) Every symbol containing `_in_dit` matches one of the 4 verified leaf symbols; inner
#       `*_in_dit` leaves have 0 DIT calls, 0 DIT MSRs, 0 ISBs, and wipe `ws->scratch` on every exit;
#       outer bridge paths wipe `ws` inside DIT before `sfj_arm_dit_leave`;
#   (e) Standalone `*_ct_arm` wrappers guard their `*_in_dit` target and pass exact saved token
#       into `sfj_arm_dit_leave` on every exit.
audit_dit_stream() {
    local label="$1"
    awk -v label="$label" '
    function trim(s) {
        sub(/^[[:space:]]+/, "", s)
        sub(/[[:space:]]+$/, "", s)
        return s
    }
    function norm_hex(h) {
        h = tolower(h)
        sub(/^0x/, "", h)
        sub(/^0+/, "", h)
        return (h == "" ? "0" : h)
    }
    function base_fn(name,    b) {
        b = name
        sub(/@.*$/, "", b)
        sub(/\+.*$/, "", b)
        while (b ~ /\.(part|cold|isra|constprop|lto_priv|llvm)(\.[^.]+)?$/) {
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)(\.[^.]+)?$/, "", b)
        }
        return b
    }
    function is_cond_branch_op(op) {
        return (op ~ /^b\.(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le|al|nv)$/ ||
                op ~ /^b(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)$/ ||
                op ~ /^bc\.[a-z]+$/ ||
                op == "cbz" || op == "cbnz" || op == "tbz" || op == "tbnz")
    }
    function norm_reg(tok,    t) {
        t = tolower(trim(tok))
        if (t ~ /^[wx]([0-9]|[12][0-9]|30)$/) {
            return "r" substr(t, 2)
        }
        return ""
    }
    function is_xreg(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^x([0-9]|[12][0-9]|30)$/)
    }
    function is_zero_reg(tok,    t) {
        t = tolower(trim(tok))
        return (t == "xzr" || t == "wzr")
    }
    function is_zero_imm(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^#?(0|0x0+)$/ || t == "xzr" || t == "wzr")
    }
    function is_one_imm(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^#?(1|0x0*1)$/)
    }
    function is_bit24_imm(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^#?(24|0x0*18)$/)
    }
    function is_bit24_mask(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^#?(16777216|0x0*1000000)$/)
    }
    function is_four_imm(tok,    t) {
        t = tolower(trim(tok))
        return (t ~ /^#?(4|0x0*4)$/)
    }
    function norm_mem_slot(tok,    t, base, off) {
        t = tolower(trim(tok))
        sub(/!$/, "", t)
        if (t !~ /^\[.*\]$/) return ""
        sub(/^\[/, "", t)
        sub(/\]$/, "", t)
        gsub(/[[:space:]]+/, "", t)
        if (t == "sp") return "sp+0"
        if (t == "x29") return "fp+0"
        if (t ~ /^(sp|x29);#?-?(0x[0-9a-f]+|[0-9]+)$/) {
            split(t, mp, ";")
            base = (mp[1] == "sp" ? "sp" : "fp")
            off = mp[2]
            sub(/^#/, "", off)
            if (off ~ /^0x/) off = sprintf("%d", strtonum(off))
            else if (off ~ /^-0x/) off = sprintf("%d", -strtonum(substr(off, 2)))
            return base "+" off
        }
        return ""
    }
    function parse_ops(rest, out_ops,    s, i, ch, depth, cur, n) {
        delete out_ops
        s = trim(rest)
        if (s == "") return 0
        # Strip objdump `<...>` annotations after target addresses
        sub(/[[:space:]]*<[^>]+>.*$/, "", s)
        depth = 0
        cur = ""
        n = 0
        for (i = 1; i <= length(s); i++) {
            ch = substr(s, i, 1)
            if (ch == "[") { depth++; cur = cur ch }
            else if (ch == "]") { if (depth > 0) depth--; cur = cur ch }
            else if (ch == "," && depth == 0) {
                n++
                out_ops[n] = trim(cur)
                cur = ""
            } else if (ch == "," && depth > 0) {
                cur = cur ";"
            } else {
                cur = cur ch
            }
        }
        if (trim(cur) != "") {
            n++
            out_ops[n] = trim(cur)
        }
        return n
    }
    function set_has(s, elem) {
        return (elem != "" && index(s, "," elem ",") > 0)
    }
    function set_add(s, elem,    n, arr, i, j, tmp, res) {
        if (elem == "" || set_has(s, elem)) return s
        if (s == "") return "," elem ","
        n = split(substr(s, 2, length(s) - 2), arr, ",")
        arr[++n] = elem
        for (i = 2; i <= n; i++) {
            tmp = arr[i]
            j = i - 1
            while (j >= 1 && arr[j] > tmp) {
                arr[j + 1] = arr[j]
                j--
            }
            arr[j + 1] = tmp
        }
        res = ","
        for (i = 1; i <= n; i++) res = res arr[i] ","
        return res
    }
    function set_del(s, elem,    pos) {
        if (elem == "" || !set_has(s, elem)) return s
        pos = index(s, "," elem ",")
        s = substr(s, 1, pos) substr(s, pos + length(elem) + 2)
        return (s == "," ? "" : s)
    }
    function set_kill_caller_saved(s,    n, arr, i, res, e, rnum) {
        if (s == "") return ""
        n = split(substr(s, 2, length(s) - 2), arr, ",")
        res = ""
        for (i = 1; i <= n; i++) {
            e = arr[i]
            if (e ~ /^r[0-9]+$/) {
                rnum = substr(e, 2) + 0
                if (rnum <= 18) continue
            }
            res = set_add(res, e)
        }
        return res
    }
    function flush_pending_labels(idx,    p) {
        for (p = 1; p <= pending_n; p++) {
            lbl_to_idx[cur_file SUBSEP pending_lbl[p]] = idx
        }
        pending_n = 0
    }
    function add_insn(is_obj, hex_addr, raw_insn,    low, k, fkey) {
        if (cur_sym == "") return
        total_insns++
        k = total_insns
        insn_sym[k] = cur_sym
        insn_base[k] = cur_base
        insn_file[k] = cur_file
        insn_obj[k] = is_obj
        insn_addr[k] = hex_addr
        insn_raw[k] = trim(raw_insn)
        fkey = cur_file SUBSEP cur_sym
        if (!(fkey in sym_first_idx)) {
            sym_first_idx[fkey] = k
        }
        sym_last_idx[fkey] = k
        if (cur_sym == cur_base && !(cur_base in fn_entry_idx)) {
            fn_entry_idx[cur_base] = k
            fn_entry_file[cur_base] = cur_file
        } else if (!(cur_base in fn_entry_idx)) {
            fn_entry_idx[cur_base] = k
            fn_entry_file[cur_base] = cur_file
        }
        if (is_obj && hex_addr != "") {
            addr_to_idx[cur_file SUBSEP hex_addr] = k
        }
        flush_pending_labels(k)

        low = tolower(insn_raw[k])
        if (low ~ /^mrs[[:space:]]+[^,]+,[[:space:]]*(s3_3_c4_c2_5|dit)([[:space:]]|$)/) {
            is_mrs_dit[k] = 1
            dit_mrs[cur_base]++
        }
        if (low ~ /^msr[[:space:]]+(s3_3_c4_c2_5|dit)[[:space:]]*,/) {
            is_msr_dit[k] = 1
            dit_msr[cur_base]++
        }
        if (low ~ /^isb([[:space:]]|$)/) {
            is_isb[k] = 1
            isb_cnt[cur_base]++
        }
        if (low ~ /#(24|0x18)\b|ubfx[[:space:]].*,[[:space:]]*#?(24|0x18)[[:space:]]*,|lsr[[:space:]].*,[[:space:]]*#?(24|0x18)\b|tb[n]?z[[:space:]].*,[[:space:]]*#?(24|0x18)[[:space:]]*,|tst[[:space:]].*#?(0x1000000|16777216)\b/) {
            bit24_chk[cur_base]++
        }
    }
    BEGIN {
        cur_file = 1
        cur_sym = ""
        cur_base = ""
        total_insns = 0
        pending_n = 0
    }
    /^#__SFJ_FILE_BOUNDARY__[[:space:]]+/ {
        cur_file++
        cur_sym = ""
        cur_base = ""
        pending_n = 0
        next
    }
    {
        line = $0
        # Objdump function header: `0000000000001234 <func_name>:`
        if (line ~ /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/) {
            fn = line
            sub(/^.*</, "", fn)
            sub(/>:.*$/, "", fn)
            cur_sym = fn
            cur_base = base_fn(fn)
            seen_base[cur_base] = 1
            seen_sym[cur_sym] = 1
            pending_n = 0
            next
        }
        # Objdump instruction line: `  1234:  d5033fdf   isb`
        if (line ~ /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]+[[:space:]]+/) {
            addr = line
            sub(/^[[:space:]]*/, "", addr)
            sub(/:.*$/, "", addr)
            insn = line
            sub(/^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]+[[:space:]]+/, "", insn)
            sub(/\/\/.*$/, "", insn)
            add_insn(1, norm_hex(addr), insn)
            next
        }
        # Skip preprocessor/inline-asm comments like #APP / #NO_APP
        if (line ~ /^[[:space:]]*(#|\/\/)/) next

        # Assembly non-local function label: `sfj_foo:`
        if (line ~ /^[A-Za-z_][A-Za-z0-9_.$]*:/) {
            fn = line
            sub(/:.*$/, "", fn)
            cur_sym = fn
            cur_base = base_fn(fn)
            seen_base[cur_base] = 1
            seen_sym[cur_sym] = 1
            pending_n = 0
            next
        }
        # Assembly local label: `.L29:` or `.LBB0_1:`
        if (cur_sym != "" && line ~ /^\.[A-Za-z0-9_.$]+:/) {
            lbl = line
            sub(/:.*$/, "", lbl)
            pending_n++
            pending_lbl[pending_n] = lbl
            next
        }
        # Assembly instruction line
        if (cur_sym != "" && line ~ /^[[:space:]]+[A-Za-z]/) {
            insn = line
            sub(/\/\/.*$/, "", insn)
            insn = trim(insn)
            if (insn != "" && insn !~ /^\./) {
                add_insn(0, "", insn)
            }
        }
    }

    function build_cfg(    k, raw, op, rest, n, tok, tgt_sym, tgt_has_off, tgt_hex, tgt_lbl, tbase, idx, cf, tmp, m, btok) {
        for (k = 1; k <= total_insns; k++) {
            cf = insn_file[k]
            fall[k] = (k < total_insns && insn_file[k + 1] == cf && insn_sym[k + 1] == insn_sym[k]) ? (k + 1) : 0
            raw = insn_raw[k]
            n = split(raw, tok, /[[:space:]]+/)
            op = tolower(tok[1])
            rest = raw
            sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

            insn_op[k] = op
            insn_rest[k] = rest
            kind[k] = "SEQ"
            jmp_tgt[k] = 0
            call_tgt[k] = ""

            if (op == "ret" || op == "retaa" || op == "retab") {
                kind[k] = "RET"
                continue
            }
            if (op == "brk" || op == "udf" || op == "hlt") {
                kind[k] = "ABORT"
                continue
            }
            if (op == "br" || op == "braa" || op == "brab" || op == "braaz" || op == "brabz") {
                kind[k] = "INDIRECT_BR"
                continue
            }
            if (op == "blr" || op == "blraa" || op == "blrab" || op == "blraaz" || op == "blrabz") {
                kind[k] = "INDIRECT_CALL"
                continue
            }
            if (op == "bl") {
                tgt_sym = ""
                if (rest ~ /<[^>]+>/) {
                    tgt_sym = rest
                    sub(/^.*</, "", tgt_sym)
                    sub(/>.*$/, "", tgt_sym)
                } else {
                    tgt_sym = tok[2]
                }
                tgt_sym = base_fn(tgt_sym)
                if (tgt_sym == "__stack_chk_fail" || tgt_sym == "abort") {
                    kind[k] = "ABORT"
                } else {
                    kind[k] = "CALL"
                    call_tgt[k] = tgt_sym
                }
                continue
            }
            if (op == "b") {
                if (insn_obj[k]) {
                    tgt_sym = ""
                    tgt_has_off = 0
                    if (rest ~ /<[^>]+>/) {
                        tgt_sym = rest
                        sub(/^.*</, "", tgt_sym)
                        sub(/>.*$/, "", tgt_sym)
                        if (tgt_sym ~ /\+/) tgt_has_off = 1
                    }
                    tgt_hex = rest
                    sub(/[[:space:]].*$/, "", tgt_hex)
                    tgt_hex = norm_hex(tgt_hex)
                    tbase = base_fn(tgt_sym)
                    if (tgt_sym != "" && !tgt_has_off && tbase != insn_base[k]) {
                        if (tbase == "__stack_chk_fail" || tbase == "abort") {
                            kind[k] = "ABORT"
                        } else {
                            kind[k] = "TAILCALL"
                            call_tgt[k] = tbase
                        }
                    } else if ((cf SUBSEP tgt_hex) in addr_to_idx) {
                        kind[k] = "JMP"
                        jmp_tgt[k] = addr_to_idx[cf SUBSEP tgt_hex]
                    } else if (tgt_sym != "" && ((cf SUBSEP tgt_sym) in sym_first_idx)) {
                        kind[k] = "JMP"
                        jmp_tgt[k] = sym_first_idx[cf SUBSEP tgt_sym]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                } else {
                    tgt_lbl = tok[2]
                    if (tgt_lbl ~ /^\./) {
                        idx = lbl_to_idx[cf SUBSEP tgt_lbl] + 0
                        if (idx > 0) {
                            kind[k] = "JMP"
                            jmp_tgt[k] = idx
                        } else {
                            kind[k] = "UNRESOLVED"
                        }
                    } else {
                        tbase = base_fn(tgt_lbl)
                        if (tbase == insn_base[k] && ((cf SUBSEP tgt_lbl) in sym_first_idx)) {
                            kind[k] = "JMP"
                            jmp_tgt[k] = sym_first_idx[cf SUBSEP tgt_lbl]
                        } else if (tbase == "__stack_chk_fail" || tbase == "abort") {
                            kind[k] = "ABORT"
                        } else {
                            kind[k] = "TAILCALL"
                            call_tgt[k] = tbase
                        }
                    }
                }
                continue
            }
            if (is_cond_branch_op(op)) {
                kind[k] = "CBR"
                if (insn_obj[k]) {
                    tmp = rest
                    sub(/<.*$/, "", tmp)
                    tmp = trim(tmp)
                    m = split(tmp, btok, /[[:space:],]+/)
                    tgt_hex = norm_hex(btok[m])
                    if ((cf SUBSEP tgt_hex) in addr_to_idx) {
                        jmp_tgt[k] = addr_to_idx[cf SUBSEP tgt_hex]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                } else {
                    m = split(rest, btok, /[[:space:],]+/)
                    tgt_lbl = btok[m]
                    if (tgt_lbl ~ /^\./) {
                        idx = lbl_to_idx[cf SUBSEP tgt_lbl] + 0
                        if (idx > 0) jmp_tgt[k] = idx
                        else kind[k] = "UNRESOLVED"
                    } else if ((cf SUBSEP tgt_lbl) in sym_first_idx) {
                        jmp_tgt[k] = sym_first_idx[cf SUBSEP tgt_lbl]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                }
                continue
            }
        }
    }

    function req_fn(fn) {
        if (!(fn in fn_entry_idx)) {
            printf("FAIL [arm64-dit:%s] missing required function %s\n", label, fn) > "/dev/stderr"
            err++
            return 0
        }
        return 1
    }

    function is_readback_fn(tgt) {
        return (tgt == "sfj_arm_dit_is_active" || tgt == "sfj_arm_dit_read_active")
    }

    # Abstract register/flag transfer for one sequential ARM64 instruction (R1-19).
    # Updates global df_tok, df_tfail, df_rbp, df_rbf, df_mrs, df_flg, df_consumed_rb.
    function step_df_seq(idx,    op, ops, nops, rd, rs1, rs2, rd2, slot, slot2, cond) {
        op = insn_op[idx]
        nops = parse_ops(insn_rest[idx], ops)
        df_consumed_rb = 0

        if (op == "nop" || op == "isb" || op == "dsb" || op == "dmb" || op == "bti" || op == "hint" || op == "paciasp" || op == "autiasp" || op == "msr") {
            return
        }

        # Stack stores: preserve token across spill slots, never modify GPR sets
        if (op == "str" || op == "stur") {
            if (nops >= 2) {
                rs1 = norm_reg(ops[1])
                slot = norm_mem_slot(ops[2])
                if (slot != "") {
                    if (is_xreg(ops[1]) && set_has(df_tok, rs1)) df_tok = set_add(df_tok, slot)
                    else df_tok = set_del(df_tok, slot)
                }
            }
            return
        }
        if (op == "stp") {
            if (nops >= 3) {
                rs1 = norm_reg(ops[1]); rs2 = norm_reg(ops[2])
                slot = norm_mem_slot(ops[3])
                if (slot != "") {
                    slot2 = slot "_hi"
                    if (is_xreg(ops[1]) && set_has(df_tok, rs1)) df_tok = set_add(df_tok, slot)
                    else df_tok = set_del(df_tok, slot)
                    if (is_xreg(ops[2]) && set_has(df_tok, rs2)) df_tok = set_add(df_tok, slot2)
                    else df_tok = set_del(df_tok, slot2)
                }
            }
            return
        }
        if (op ~ /^st(rb|rh|lr|lrb|lrh|r|ur|urb|urh|p|np)$/) {
            return
        }

        # Compare / test instructions: update df_flg only
        if (op == "cmp") {
            rs1 = norm_reg(ops[1])
            if (nops >= 2 && is_zero_imm(ops[2])) {
                if (set_has(df_rbp, rs1)) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
                else if (set_has(df_rbf, rs1)) { df_flg = "Z_ACTIVE"; df_consumed_rb = 1 }
                else df_flg = ""
            } else {
                df_flg = ""
            }
            return
        }
        if (op == "tst") {
            rs1 = norm_reg(ops[1])
            rs2 = (nops >= 2 ? norm_reg(ops[2]) : "")
            if (rs1 != "" && rs1 == rs2 && set_has(df_rbp, rs1)) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
            else if (rs1 != "" && rs1 == rs2 && set_has(df_rbf, rs1)) { df_flg = "Z_ACTIVE"; df_consumed_rb = 1 }
            else if (rs1 != "" && set_has(df_tok, rs1) && nops >= 2 && is_one_imm(ops[2])) { df_flg = "TOK_B0" }
            else if (rs1 != "" && set_has(df_mrs, rs1) && nops >= 2 && is_bit24_mask(ops[2])) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
            else df_flg = ""
            return
        }
        if (op == "ccmp") {
            rs1 = norm_reg(ops[1])
            if (nops >= 4 && is_zero_imm(ops[2])) {
                if (is_four_imm(ops[3]) && set_has(df_rbp, rs1)) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
                else if (is_zero_imm(ops[3]) && set_has(df_rbf, rs1)) { df_flg = "Z_ACTIVE"; df_consumed_rb = 1 }
                else df_flg = ""
            } else {
                df_flg = ""
            }
            return
        }
        if (op == "cmn" || op == "ccmn") {
            df_flg = ""
            return
        }

        # Inline MRS DIT readback
        if (op == "mrs") {
            rd = norm_reg(ops[1])
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd)
                if (is_mrs_dit[idx]) df_mrs = set_add(df_mrs, rd)
                else df_mrs = set_del(df_mrs, rd)
            }
            return
        }

        # Stack reloads
        if (op == "ldr" || op == "ldur") {
            rd = norm_reg(ops[1])
            slot = (nops >= 2 ? norm_mem_slot(ops[2]) : "")
            if (rd != "") {
                df_tfail = set_del(df_tfail, rd); df_rbp = set_del(df_rbp, rd)
                df_rbf = set_del(df_rbf, rd); df_mrs = set_del(df_mrs, rd)
                if (slot != "" && is_xreg(ops[1]) && set_has(df_tok, slot)) df_tok = set_add(df_tok, rd)
                else df_tok = set_del(df_tok, rd)
            }
            return
        }
        if (op == "ldp") {
            rd = norm_reg(ops[1]); rd2 = norm_reg(ops[2])
            slot = (nops >= 3 ? norm_mem_slot(ops[3]) : "")
            slot2 = (slot != "" ? slot "_hi" : "")
            if (rd != "") {
                df_tfail = set_del(df_tfail, rd); df_rbp = set_del(df_rbp, rd)
                df_rbf = set_del(df_rbf, rd); df_mrs = set_del(df_mrs, rd)
                if (slot != "" && is_xreg(ops[1]) && set_has(df_tok, slot)) df_tok = set_add(df_tok, rd)
                else df_tok = set_del(df_tok, rd)
            }
            if (rd2 != "") {
                df_tfail = set_del(df_tfail, rd2); df_rbp = set_del(df_rbp, rd2)
                df_rbf = set_del(df_rbf, rd2); df_mrs = set_del(df_mrs, rd2)
                if (slot2 != "" && is_xreg(ops[2]) && set_has(df_tok, slot2)) df_tok = set_add(df_tok, rd2)
                else df_tok = set_del(df_tok, rd2)
            }
            return
        }

        # Register-to-register move (`mov rd, rs` or `orr rd, xzr/wzr, rs`)
        if (op == "mov" || (op == "orr" && nops >= 3 && is_zero_reg(ops[2]))) {
            rd = norm_reg(ops[1])
            rs1 = (op == "mov" ? norm_reg(ops[2]) : norm_reg(ops[3]))
            if (rd != "") {
                if (rs1 != "") {
                    if (is_xreg(ops[1]) && is_xreg(op == "mov" ? ops[2] : ops[3]) && set_has(df_tok, rs1))
                        df_tok = set_add(df_tok, rd)
                    else
                        df_tok = set_del(df_tok, rd)
                    if (set_has(df_tfail, rs1)) df_tfail = set_add(df_tfail, rd)
                    else df_tfail = set_del(df_tfail, rd)
                    if (set_has(df_rbp, rs1)) df_rbp = set_add(df_rbp, rd)
                    else df_rbp = set_del(df_rbp, rd)
                    if (set_has(df_rbf, rs1)) df_rbf = set_add(df_rbf, rd)
                    else df_rbf = set_del(df_rbf, rd)
                    if (set_has(df_mrs, rs1)) df_mrs = set_add(df_mrs, rd)
                    else df_mrs = set_del(df_mrs, rd)
                } else {
                    df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                    df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd)
                    df_mrs = set_del(df_mrs, rd)
                }
            }
            return
        }

        # Bitwise NOT: `mvn rd, rs` (or `orn rd, xzr/wzr, rs`)
        if (op == "mvn" || (op == "orn" && nops >= 3 && is_zero_reg(ops[2]))) {
            rd = norm_reg(ops[1])
            rs1 = (op == "mvn" ? norm_reg(ops[2]) : norm_reg(ops[3]))
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_rbp = set_del(df_rbp, rd)
                df_rbf = set_del(df_rbf, rd); df_mrs = set_del(df_mrs, rd)
                if (rs1 != "" && set_has(df_tok, rs1)) df_tfail = set_add(df_tfail, rd)
                else df_tfail = set_del(df_tfail, rd)
            }
            return
        }

        # Conditional set (`cset rd, cond` or `csinc rd, wzr/xzr, wzr/xzr, inv_cond`)
        if (op == "cset" || (op == "csinc" && nops >= 4 && is_zero_reg(ops[2]) && is_zero_reg(ops[3]))) {
            rd = norm_reg(ops[1])
            cond = tolower(op == "cset" ? ops[2] : ops[4])
            if (op == "csinc") {
                if (cond == "ne") cond = "eq"
                else if (cond == "eq") cond = "ne"
            }
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd)
                df_mrs = set_del(df_mrs, rd)
                if (cond == "eq") {
                    if (df_flg == "NZ_ACTIVE") { df_rbf = set_add(df_rbf, rd); df_consumed_rb = 1 }
                    else if (df_flg == "Z_ACTIVE") { df_rbp = set_add(df_rbp, rd); df_consumed_rb = 1 }
                    else if (df_flg == "TOK_B0") { df_tfail = set_add(df_tfail, rd) }
                } else if (cond == "ne") {
                    if (df_flg == "NZ_ACTIVE") { df_rbp = set_add(df_rbp, rd); df_consumed_rb = 1 }
                    else if (df_flg == "Z_ACTIVE") { df_rbf = set_add(df_rbf, rd); df_consumed_rb = 1 }
                }
            }
            return
        }

        # Conditional select (`csel`) consumes flags (e.g. post-secret posture update)
        if (op == "csel" || op == "csinc" || op == "csinv" || op == "csneg") {
            rd = norm_reg(ops[1])
            if (df_flg == "NZ_ACTIVE" || df_flg == "Z_ACTIVE") df_consumed_rb = 1
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd)
                df_mrs = set_del(df_mrs, rd)
            }
            return
        }

        # Bitwise OR: sound preservation of RB_FAIL and TOK_FAIL only (kills RB_POS!)
        if (op == "orr") {
            rd = norm_reg(ops[1])
            rs1 = norm_reg(ops[2])
            rs2 = (nops >= 3 ? norm_reg(ops[3]) : "")
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_rbp = set_del(df_rbp, rd); df_mrs = set_del(df_mrs, rd)
                if (set_has(df_rbf, rs1) || set_has(df_rbf, rs2)) df_rbf = set_add(df_rbf, rd)
                else df_rbf = set_del(df_rbf, rd)
                if (set_has(df_tfail, rs1) || set_has(df_tfail, rs2)) df_tfail = set_add(df_tfail, rd)
                else df_tfail = set_del(df_tfail, rd)
            }
            return
        }

        # Bitwise AND / ANDS: preserves RB_POS, extracts bit 24 of MRS_DIT, preserves TOK_FAIL & 1
        if (op == "and" || op == "ands") {
            rd = norm_reg(ops[1])
            rs1 = norm_reg(ops[2])
            rs2 = (nops >= 3 ? norm_reg(ops[3]) : "")
            if (op == "ands") {
                if (set_has(df_tok, rs1) && nops >= 3 && is_one_imm(ops[3])) df_flg = "TOK_B0"
                else if (set_has(df_mrs, rs1) && nops >= 3 && is_bit24_mask(ops[3])) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
                else if (set_has(df_rbp, rs1) && nops >= 3 && is_one_imm(ops[3])) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
                else df_flg = ""
            }
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_rbf = set_del(df_rbf, rd); df_mrs = set_del(df_mrs, rd)
                if (set_has(df_tfail, rs1) && nops >= 3 && is_one_imm(ops[3])) df_tfail = set_add(df_tfail, rd)
                else df_tfail = set_del(df_tfail, rd)
                if ((set_has(df_rbp, rs1) && (rs2 != "" || is_one_imm(ops[3]))) ||
                    (set_has(df_rbp, rs2) && rs1 != "") ||
                    (set_has(df_mrs, rs1) && nops >= 3 && is_bit24_mask(ops[3]))) {
                    df_rbp = set_add(df_rbp, rd)
                } else {
                    df_rbp = set_del(df_rbp, rd)
                }
            }
            return
        }

        # Bit-24 extraction from MRS DIT (`ubfx rd, rs, #24, #1` or `lsr rd, rs, #24`)
        if (op == "ubfx" || op == "lsr") {
            rd = norm_reg(ops[1])
            rs1 = norm_reg(ops[2])
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                df_rbf = set_del(df_rbf, rd); df_mrs = set_del(df_mrs, rd)
                if (set_has(df_mrs, rs1) && nops >= 3 && is_bit24_imm(ops[3])) df_rbp = set_add(df_rbp, rd)
                else df_rbp = set_del(df_rbp, rd)
            }
            return
        }

        # XOR with 1 flips boolean RB_POS <-> RB_FAIL and TOK -> TOK_FAIL
        if (op == "eor") {
            rd = norm_reg(ops[1])
            rs1 = norm_reg(ops[2])
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_mrs = set_del(df_mrs, rd)
                if (nops >= 3 && is_one_imm(ops[3])) {
                    if (set_has(df_rbp, rs1)) { df_rbf = set_add(df_rbf, rd); df_rbp = set_del(df_rbp, rd) }
                    else if (set_has(df_rbf, rs1)) { df_rbp = set_add(df_rbp, rd); df_rbf = set_del(df_rbf, rd) }
                    else { df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd) }
                    if (set_has(df_tok, rs1)) df_tfail = set_add(df_tfail, rd)
                    else df_tfail = set_del(df_tfail, rd)
                } else {
                    df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd); df_tfail = set_del(df_tfail, rd)
                }
            }
            return
        }

        # Default: kill destination register ops[1] and clear flags on flag-setting ALU
        if (nops >= 1) {
            rd = norm_reg(ops[1])
            if (rd != "") {
                df_tok = set_del(df_tok, rd); df_tfail = set_del(df_tfail, rd)
                df_rbp = set_del(df_rbp, rd); df_rbf = set_del(df_rbf, rd)
                df_mrs = set_del(df_mrs, rd)
            }
        }
        if (op ~ /^(adds|subs|bics|adcs|sbcs|negs|ngcs)$/) {
            # Special case: `subs wzr/xzr, rS, #0` is identical to `cmp rS, #0`
            if (op == "subs" && nops >= 3 && is_zero_reg(ops[1]) && is_zero_imm(ops[3])) {
                rs1 = norm_reg(ops[2])
                if (set_has(df_rbp, rs1)) { df_flg = "NZ_ACTIVE"; df_consumed_rb = 1 }
                else if (set_has(df_rbf, rs1)) { df_flg = "Z_ACTIVE"; df_consumed_rb = 1 }
                else df_flg = ""
            } else {
                df_flg = ""
            }
        }
    }

    # Pathwise CFG + dataflow analysis of sfj_arm_dit_enter:
    # Proves MRS->MSR->ISB->readback(verified) on every acquired return path (`ret_bit0 == 1`),
    # trailing ISB after every MSR DIT on every exit, and records exact outcome-correlated
    # path ISB counts in enter_path_isbs[ret_bit0 SUBSEP isb_cnt] = 1.
    function verify_dit_enter(    entry, head, tail, q, vis, st, parts, idx, smrs, smsr, sisb, srb, icnt,
                                  rbp, flg, r0b0, nsmrs, nsmsr, nsisb, nsrb, nicnt, nrbp, nflg, nr0b0,
                                  op, ops, nops, rs1, rd, t_ok, f_ok, t_rb, f_rb, nxt, key, b0, ic) {
        enter_acq_isb_min = 999
        enter_acq_isb_max = 0
        enter_acq_paths = 0
        delete enter_path_isbs
        entry = fn_entry_idx["sfj_arm_dit_enter"]
        delete q; delete vis
        head = 1; tail = 1
        # state: idx, smrs, smsr, sisb, srb_verified, icnt, rbp, flg, r0_bit0 (0|1|2)
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP "" SUBSEP "" SUBSEP 2
        q[1] = st; vis[st] = 1
        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; smrs = parts[2] + 0; smsr = parts[3] + 0
            sisb = parts[4] + 0; srb = parts[5] + 0; icnt = parts[6] + 0
            rbp = parts[7]; flg = parts[8]; r0b0 = parts[9] + 0

            nsmrs = smrs; nsmsr = smsr; nsisb = sisb; nsrb = srb; nicnt = icnt
            nrbp = rbp; nflg = flg; nr0b0 = r0b0
            op = insn_op[idx]
            nops = parse_ops(insn_rest[idx], ops)

            if (is_mrs_dit[idx]) {
                nsmrs = 1
            }
            if (is_msr_dit[idx]) {
                nsmsr = 1
                nsisb = 0
            }
            if (is_isb[idx]) {
                if (nsmsr) nsisb = 1
                if (nicnt < 8) nicnt++
            }
            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter has unanalyzable CFG edge at %s (%s)\n",
                       label, insn_addr[idx], insn_raw[idx]) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue

            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                nrbp = set_kill_caller_saved(nrbp)
                nflg = ""
                nr0b0 = 2
                if (is_readback_fn(call_tgt[idx]) && nsmsr && nsisb) {
                    nrbp = set_add(nrbp, "r0")
                }
            } else if (kind[idx] == "SEQ") {
                # Track r0 return bit 0 and readback result register inside sfj_arm_dit_enter
                rd = (nops >= 1 ? norm_reg(ops[1]) : "")
                if (op == "mov") {
                    rs1 = norm_reg(ops[2])
                    if (rd != "") {
                        if (rs1 != "" && set_has(nrbp, rs1)) nrbp = set_add(nrbp, rd)
                        else nrbp = set_del(nrbp, rd)
                        if (rd == "r0") {
                            if (is_zero_imm(ops[2])) nr0b0 = 0
                            else if (is_one_imm(ops[2])) nr0b0 = 1
                            else nr0b0 = 2
                        }
                    }
                } else if (op == "orr") {
                    if (rd != "") nrbp = set_del(nrbp, rd)
                    if (rd == "r0" && nops >= 3 && is_one_imm(ops[3])) nr0b0 = 1
                    else if (rd == "r0") nr0b0 = 2
                } else if (op == "cmp") {
                    rs1 = norm_reg(ops[1])
                    if (nops >= 2 && is_zero_imm(ops[2]) && set_has(nrbp, rs1)) nflg = "NZ_ACTIVE"
                    else nflg = ""
                } else if (op !~ /^(str|stur|stp|ldp|ldr|ldur|nop|isb|msr|mrs)$/) {
                    if (rd != "") {
                        nrbp = set_del(nrbp, rd)
                        if (rd == "r0") nr0b0 = 2
                    }
                    if (op ~ /^(adds|subs|ands|bics)$/) nflg = ""
                } else if (op == "ldr" || op == "ldur") {
                    if (rd != "") {
                        nrbp = set_del(nrbp, rd)
                        if (rd == "r0") nr0b0 = 2
                    }
                } else if (op == "mrs") {
                    if (rd != "") {
                        nrbp = set_del(nrbp, rd)
                        if (rd == "r0") nr0b0 = 2
                    }
                }
            }

            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                if (nsmsr && !nsisb) {
                    printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter exits without ISB after MSR DIT\n", label) > "/dev/stderr"
                    err++
                }
                if (nr0b0 == 1) {
                    if (!(nsmrs && nsmsr && nsisb && nsrb)) {
                        printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter returns acquired token (bit0=1) without MRS->MSR->ISB->verified-readback (mrs=%d msr=%d isb=%d rb=%d)\n",
                               label, nsmrs, nsmsr, nsisb, nsrb) > "/dev/stderr"
                        err++
                    } else {
                        enter_acq_paths++
                        if (nicnt < enter_acq_isb_min) enter_acq_isb_min = nicnt
                        if (nicnt > enter_acq_isb_max) enter_acq_isb_max = nicnt
                        enter_path_isbs[1 SUBSEP nicnt] = 1
                    }
                } else if (nr0b0 == 0) {
                    enter_path_isbs[0 SUBSEP nicnt] = 1
                } else {
                    # Unknown return bit0 treated conservatively as both 0 and 1 (must satisfy acquired invariants)
                    if (nsmrs && nsmsr && nsisb && nsrb) {
                        enter_acq_paths++
                        if (nicnt < enter_acq_isb_min) enter_acq_isb_min = nicnt
                        if (nicnt > enter_acq_isb_max) enter_acq_isb_max = nicnt
                        enter_path_isbs[1 SUBSEP nicnt] = 1
                    }
                    enter_path_isbs[0 SUBSEP nicnt] = 1
                }
                continue
            }

            if (kind[idx] == "JMP") {
                nxt = jmp_tgt[idx]
                key = nxt SUBSEP nsmrs SUBSEP nsmsr SUBSEP nsisb SUBSEP nsrb SUBSEP nicnt SUBSEP nrbp SUBSEP nflg SUBSEP nr0b0
                if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
            } else if (kind[idx] == "CBR") {
                t_rb = nsrb; f_rb = nsrb
                if (op == "cbz") {
                    rs1 = norm_reg(ops[1])
                    if (set_has(nrbp, rs1)) f_rb = 1
                } else if (op == "cbnz") {
                    rs1 = norm_reg(ops[1])
                    if (set_has(nrbp, rs1)) t_rb = 1
                } else if (op == "b.eq" || op == "beq") {
                    if (nflg == "NZ_ACTIVE") f_rb = 1
                } else if (op == "b.ne" || op == "bne") {
                    if (nflg == "NZ_ACTIVE") t_rb = 1
                }
                nxt = jmp_tgt[idx]
                key = nxt SUBSEP nsmrs SUBSEP nsmsr SUBSEP nsisb SUBSEP t_rb SUBSEP nicnt SUBSEP nrbp SUBSEP nflg SUBSEP nr0b0
                if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                if (fall[idx] > 0) {
                    nxt = fall[idx]
                    key = nxt SUBSEP nsmrs SUBSEP nsmsr SUBSEP nsisb SUBSEP f_rb SUBSEP nicnt SUBSEP nrbp SUBSEP nflg SUBSEP nr0b0
                    if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                }
            } else if (fall[idx] > 0) {
                nxt = fall[idx]
                key = nxt SUBSEP nsmrs SUBSEP nsmsr SUBSEP nsisb SUBSEP nsrb SUBSEP nicnt SUBSEP nrbp SUBSEP nflg SUBSEP nr0b0
                if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
            }
        }
        if (enter_acq_paths < 1 || enter_acq_isb_min >= 999 || enter_acq_isb_min < 1) {
            printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter lacks valid MRS->MSR->ISB->verified-readback acquire path (acq_paths=%d min_isb=%d)\n",
                   label, enter_acq_paths, enter_acq_isb_min) > "/dev/stderr"
            err++
            enter_acq_isb_min = 0
        }
        enter_isb_min = enter_acq_isb_min
    }

    # Pathwise CFG analysis of sfj_arm_dit_leave parametrized by input x0 bit 0 (0 vs 1):
    # Proves x0_bit0 == 1 ALWAYS executes MSR DIT -> ISB before RET (never skips restore),
    # and records exact outcome-correlated leave_path_isbs[b0 SUBSEP isb_cnt] = 1.
    function verify_dit_leave(    b0, entry, head, tail, q, vis, st, parts, idx, smsr, sisb, icnt,
                                  nsmsr, nsisb, nicnt, op, ops, nops, rs1, take_t, take_f, nxt, key, ok_cnt) {
        leave_acq_isb_min = 999
        leave_acq_isb_max = 0
        delete leave_path_isbs
        entry = fn_entry_idx["sfj_arm_dit_leave"]
        for (b0 = 0; b0 <= 1; b0++) {
            delete q; delete vis
            head = 1; tail = 1
            st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0
            q[1] = st; vis[st] = 1
            ok_cnt = 0
            while (head <= tail) {
                st = q[head++]
                split(st, parts, SUBSEP)
                idx = parts[1] + 0; smsr = parts[2] + 0; sisb = parts[3] + 0; icnt = parts[4] + 0
                nsmsr = smsr; nsisb = sisb; nicnt = icnt
                if (is_msr_dit[idx]) { nsmsr = 1; nsisb = 0 }
                if (is_isb[idx]) { if (nsmsr) nsisb = 1; if (nicnt < 8) nicnt++ }
                if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                    printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave has unanalyzable CFG edge (%s)\n", label, insn_raw[idx]) > "/dev/stderr"
                    err++
                    continue
                }
                if (kind[idx] == "ABORT") continue
                if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                    if (nsmsr && !nsisb) {
                        printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave exits without ISB after MSR DIT\n", label) > "/dev/stderr"
                        err++
                    }
                    if (b0 == 1) {
                        if (!nsmsr || !nsisb) {
                            printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave with acquired token (bit0=1) exits without MSR->ISB restore\n", label) > "/dev/stderr"
                            err++
                        } else {
                            ok_cnt++
                            if (nicnt < leave_acq_isb_min) leave_acq_isb_min = nicnt
                            if (nicnt > leave_acq_isb_max) leave_acq_isb_max = nicnt
                            leave_path_isbs[1 SUBSEP nicnt] = 1
                        }
                    } else {
                        leave_path_isbs[0 SUBSEP nicnt] = 1
                    }
                    continue
                }
                if (kind[idx] == "JMP") {
                    nxt = jmp_tgt[idx]
                    key = nxt SUBSEP nsmsr SUBSEP nsisb SUBSEP nicnt
                    if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                } else if (kind[idx] == "CBR") {
                    op = insn_op[idx]
                    nops = parse_ops(insn_rest[idx], ops)
                    take_t = 1; take_f = 1
                    if (op == "tbz" && nops >= 2 && norm_reg(ops[1]) == "r0" && is_zero_imm(ops[2])) {
                        if (b0 == 1) take_t = 0
                        else take_f = 0
                    } else if (op == "tbnz" && nops >= 2 && norm_reg(ops[1]) == "r0" && is_zero_imm(ops[2])) {
                        if (b0 == 1) take_f = 0
                        else take_t = 0
                    }
                    if (take_t) {
                        nxt = jmp_tgt[idx]
                        key = nxt SUBSEP nsmsr SUBSEP nsisb SUBSEP nicnt
                        if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                    }
                    if (take_f && fall[idx] > 0) {
                        nxt = fall[idx]
                        key = nxt SUBSEP nsmsr SUBSEP nsisb SUBSEP nicnt
                        if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                    }
                } else if (fall[idx] > 0) {
                    nxt = fall[idx]
                    key = nxt SUBSEP nsmsr SUBSEP nsisb SUBSEP nicnt
                    if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                }
            }
            if (b0 == 1 && (ok_cnt < 1 || leave_acq_isb_min >= 999 || leave_acq_isb_min < 1)) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave lacks valid MSR->ISB restore path for acquired token\n", label) > "/dev/stderr"
                err++
                leave_acq_isb_min = 0
            }
        }
        leave_isb_min = leave_acq_isb_min
    }

    # Pathwise reachability check on inner *_in_dit leaves:
    # 0 DIT calls, 0 MSR DIT, 0 ISBs, AND workspace scratch wipe on every reachable exit (R1-02).
    function verify_in_dit_leaf(fn,    entry, head, tail, q, vis, st, parts, idx, icnt, wiped,
                                nicnt, nwiped, succs, sn, s, nxt, key, enters, leaves, msrs, isbs,
                                unwiped_exits) {
        entry = fn_entry_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0
        q[1] = st; vis[st] = 1
        enters = 0; leaves = 0; msrs = 0; isbs = 0; unwiped_exits = 0
        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; icnt = parts[2] + 0; wiped = parts[3] + 0
            nicnt = icnt; nwiped = wiped
            if (is_msr_dit[idx]) msrs++
            if (is_isb[idx]) { isbs++; if (nicnt < 8) nicnt++ }
            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                if (call_tgt[idx] == "sfj_arm_dit_enter") enters++
                if (call_tgt[idx] == "sfj_arm_dit_leave") leaves++
                if (call_tgt[idx] == "sfj_arm64_ws_wipe_verify_scratch" ||
                    call_tgt[idx] == "sfj_arm64_ws_wipe_verify_all") {
                    nwiped = 1
                }
            }
            if (kind[idx] == "ABORT") continue
            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                leaf_path_isbs[fn SUBSEP nicnt] = 1
                # Tailcall into an internal leaf helper (e.g. p256_ct_scalar_mul_base_core)
                # is followed only if present; normal RET must have executed workspace wipe.
                if (kind[idx] == "RET" && !nwiped) unwiped_exits++
                continue
            }
            sn = 0
            if (kind[idx] == "JMP") {
                succs[++sn] = jmp_tgt[idx]
            } else if (kind[idx] == "CBR") {
                succs[++sn] = jmp_tgt[idx]
                if (fall[idx] > 0) succs[++sn] = fall[idx]
            } else {
                if (fall[idx] > 0) succs[++sn] = fall[idx]
            }
            for (s = 1; s <= sn; s++) {
                nxt = succs[s]
                if (nxt > 0) {
                    key = nxt SUBSEP nicnt SUBSEP nwiped
                    if (!(key in vis)) {
                        vis[key] = 1
                        q[++tail] = key
                    }
                }
            }
        }
        if (enters != 0 || leaves != 0 || msrs != 0 || isbs != 0) {
            printf("FAIL [arm64-dit:%s] nested DIT transition inside %s (enter=%d leave=%d msr=%d isb=%d)\n",
                   label, fn, enters, leaves, msrs, isbs) > "/dev/stderr"
            err++
        }
        if (unwiped_exits > 0) {
            printf("FAIL [arm64-dit:%s] %s exits without sfj_arm64_ws_wipe_verify_scratch (%d path(s))\n",
                   label, fn, unwiped_exits) > "/dev/stderr"
            err++
        }
    }

    # Full Dataflow-Tracked Pathwise CFG Verification of Outer Vault Bridge Entrypoint (R1-19 + R1-02):
    # Proves along EVERY reachable interprocedural linked path:
    #   (a) DIT readback return value (`w0`/`x0` from `sfj_arm_dit_is_active` / inline MRS bit 24)
    #       flows into the conditional guard branch dominating every `*_in_dit` secret call;
    #   (b) Saved prior DIT token from `sfj_arm_dit_enter` flows intact into `x0` of
    #       `sfj_arm_dit_leave` on EVERY acquired-guard exit path (normal, retry, and error exits);
    #   (c) Post-secret bit-24 readback is executed and consumed before `sfj_arm_dit_leave`;
    #   (d) Workspace `ws` is wiped + readback-verified inside active DIT before `sfj_arm_dit_leave`;
    #   (e) Path-correlated ISB counts are computed along the exact same linked paths.
    function verify_outer_bridge_cfg(fn, k1_in_dit, p256_in_dit, k1_outer, p256_outer,
                                     entry, head, tail, q, vis, st, parts, idx,
                                     g, rbbv, sec, rbat, wsw, pisb,
                                     tok, tok_b0, tfail, rbp, rbf, mrs, flg,
                                     ng, nrbbv, nsec, nrbat, nwsw, npisb,
                                     ntok, ntok_b0, ntfail, nrbp, nrbf, nmrs, nflg,
                                     tgt, op, ops, nops, rs1, take_t, take_f,
                                     t_rbbv, f_rbbv, t_rbat, f_rbat,
                                     nxt, key, ek, b0, eisb, lk, lisb,
                                     seen_k1, seen_p256, secret_exits, early_restore_exits,
                                     min_isb, max_isb,
                                     leaked_rep, dom_rep, tok_rep, post_rb_rep, wipe_rep, states_seen) {
        entry = fn_entry_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        # State tuple:
        # idx|g|rbb_verified|sec|rba_tested|ws_wiped|pisb|tok|tok_b0|tfail|rbp|rbf|mrs|flg
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP "" SUBSEP 2 SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP ""
        q[1] = st; vis[st] = 1
        seen_k1 = 0; seen_p256 = 0
        secret_exits = 0; early_restore_exits = 0
        min_isb = 999; max_isb = 0
        leaked_rep = 0; dom_rep = 0; tok_rep = 0; post_rb_rep = 0; wipe_rep = 0
        states_seen = 0

        while (head <= tail) {
            st = q[head++]
            states_seen++
            if (states_seen > 200000) {
                printf("FAIL [arm64-dit:%s] %s CFG dataflow state cap exceeded\n", label, fn) > "/dev/stderr"
                err++
                return
            }
            split(st, parts, SUBSEP)
            idx    = parts[1] + 0
            g      = parts[2] + 0
            rbbv   = parts[3] + 0
            sec    = parts[4] + 0
            rbat   = parts[5] + 0
            wsw    = parts[6] + 0
            pisb   = parts[7] + 0
            tok    = parts[8]
            tok_b0 = parts[9] + 0
            tfail  = parts[10]
            rbp    = parts[11]
            rbf    = parts[12]
            mrs    = parts[13]
            flg    = parts[14]

            ng = g; nrbbv = rbbv; nsec = sec; nrbat = rbat; nwsw = wsw; npisb = pisb
            df_tok = tok; df_tfail = tfail; df_rbp = rbp; df_rbf = rbf; df_mrs = mrs; df_flg = flg
            ntok_b0 = tok_b0

            if (is_isb[idx] && npisb < 16) npisb++

            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] %s has unanalyzable CFG edge at %s (%s)\n",
                       label, fn, insn_sym[idx], insn_raw[idx]) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue

            if (kind[idx] == "SEQ") {
                step_df_seq(idx)
                if (ng == 1 && nsec == 1 && df_consumed_rb) nrbat = 1
            }

            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                tgt = call_tgt[idx]
                if (tgt == "sfj_arm_dit_enter") {
                    if (ng != 0) {
                        printf("FAIL [arm64-dit:%s] %s re-enters DIT on path where guard=%d\n", label, fn, ng) > "/dev/stderr"
                        err++
                    }
                    # Step interprocedurally over every path-correlated (ret_bit0, enter_isb) outcome
                    df_tok = set_add(set_kill_caller_saved(""), "r0")
                    df_tfail = ""; df_rbp = ""; df_rbf = ""; df_mrs = ""; df_flg = ""
                    if (fall[idx] > 0) {
                        for (ek in enter_path_isbs) {
                            split(ek, ep, SUBSEP)
                            b0 = ep[1] + 0; eisb = ep[2] + 0
                            nxt_isb = npisb + eisb
                            if (nxt_isb > 16) nxt_isb = 16
                            key = fall[idx] SUBSEP 1 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP nxt_isb SUBSEP df_tok SUBSEP b0 SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP ""
                            if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                        }
                    }
                    continue
                } else if (is_readback_fn(tgt)) {
                    df_tok   = set_kill_caller_saved(df_tok)
                    df_tfail = set_kill_caller_saved(df_tfail)
                    df_rbp   = set_add(set_kill_caller_saved(df_rbp), "r0")
                    df_rbf   = set_kill_caller_saved(df_rbf)
                    df_mrs   = set_kill_caller_saved(df_mrs)
                    df_flg   = ""
                } else if (tgt == k1_in_dit || tgt == p256_in_dit) {
                    if (ng != 1 || ntok_b0 != 1 || nrbbv != 1) {
                        if (!dom_rep) {
                            printf("FAIL [arm64-dit:%s] %s reaches secret kernel %s without verified DIT enter(bit0=1)+readback guard branch (guard=%d tok_b0=%d rb_guard_verified=%d)\n",
                                   label, fn, tgt, ng, ntok_b0, nrbbv) > "/dev/stderr"
                            dom_rep = 1
                        }
                        err++
                    }
                    if (tgt == k1_in_dit) seen_k1 = 1
                    if (tgt == p256_in_dit) seen_p256 = 1
                    nsec = 1; nrbat = 0
                    df_tok   = set_kill_caller_saved(df_tok)
                    df_tfail = ""; df_rbp = ""; df_rbf = ""; df_mrs = ""; df_flg = ""
                    if (fall[idx] > 0) {
                        for (lk in leaf_path_isbs) {
                            split(lk, lp, SUBSEP)
                            if (lp[1] != tgt) continue
                            lisb = lp[2] + 0
                            nxt_isb = npisb + lisb
                            if (nxt_isb > 16) nxt_isb = 16
                            key = fall[idx] SUBSEP ng SUBSEP nrbbv SUBSEP nsec SUBSEP nrbat SUBSEP nwsw SUBSEP nxt_isb SUBSEP df_tok SUBSEP ntok_b0 SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP ""
                            if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                        }
                    }
                    continue
                } else if (tgt == k1_outer || tgt == p256_outer) {
                    printf("FAIL [arm64-dit:%s] %s calls nested DIT-wrapped kernel %s on reachable path\n",
                           label, fn, tgt) > "/dev/stderr"
                    err++
                    nsec = 1
                    df_tok = set_kill_caller_saved(df_tok)
                    df_tfail = ""; df_rbp = ""; df_rbf = ""; df_mrs = ""; df_flg = ""
                } else if (tgt == "sfj_arm64_ws_wipe_verify_all" || tgt == "sfj_arm64_ws_wipe_verify_scratch") {
                    if (ng == 1) nwsw = 1
                    df_tok   = set_kill_caller_saved(df_tok)
                    df_tfail = set_kill_caller_saved(df_tfail)
                    df_rbp   = set_kill_caller_saved(df_rbp)
                    df_rbf   = set_kill_caller_saved(df_rbf)
                    df_mrs   = set_kill_caller_saved(df_mrs)
                    df_flg   = ""
                } else if (tgt == "sfj_arm_dit_leave") {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] %s calls sfj_arm_dit_leave without active acquired DIT guard (guard=%d)\n",
                               label, fn, ng) > "/dev/stderr"
                        err++
                    }
                    if (!set_has(df_tok, "r0")) {
                        if (!tok_rep) {
                            printf("FAIL [arm64-dit:%s] %s calls sfj_arm_dit_leave WITHOUT saved DIT token from sfj_arm_dit_enter in x0 (tok_locs=%s)\n",
                                   label, fn, (df_tok == "" ? "<none>" : df_tok)) > "/dev/stderr"
                            tok_rep = 1
                        }
                        err++
                    }
                    if (nsec == 1 && nrbat != 1) {
                        if (!post_rb_rep) {
                            printf("FAIL [arm64-dit:%s] %s leaves DIT after secret call without consuming post-secret bit-24 readback\n",
                                   label, fn) > "/dev/stderr"
                            post_rb_rep = 1
                        }
                        err++
                    }
                    if (nsec == 1 && nwsw != 1) {
                        if (!wipe_rep) {
                            printf("FAIL [arm64-dit:%s] %s leaves DIT after secret call without in-DIT workspace wipe\n",
                                   label, fn) > "/dev/stderr"
                            wipe_rep = 1
                        }
                        err++
                    }
                    ng = 2
                    df_tok = ""; df_tfail = ""; df_rbp = ""; df_rbf = ""; df_mrs = ""; df_flg = ""
                    if (kind[idx] == "TAILCALL") {
                        for (lk in leave_path_isbs) {
                            split(lk, lp, SUBSEP)
                            if ((lp[1] + 0) != ntok_b0) continue
                            nxt_isb = npisb + (lp[2] + 0)
                            if (nxt_isb > 16) nxt_isb = 16
                            if (nsec == 1) {
                                secret_exits++
                                if (nxt_isb < min_isb) min_isb = nxt_isb
                                if (nxt_isb > max_isb) max_isb = nxt_isb
                            } else {
                                early_restore_exits++
                            }
                        }
                        continue
                    }
                    if (fall[idx] > 0) {
                        for (lk in leave_path_isbs) {
                            split(lk, lp, SUBSEP)
                            if ((lp[1] + 0) != ntok_b0) continue
                            nxt_isb = npisb + (lp[2] + 0)
                            if (nxt_isb > 16) nxt_isb = 16
                            key = fall[idx] SUBSEP ng SUBSEP nrbbv SUBSEP nsec SUBSEP nrbat SUBSEP nwsw SUBSEP nxt_isb SUBSEP "" SUBSEP ntok_b0 SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP "" SUBSEP ""
                            if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                        }
                    }
                    continue
                } else {
                    df_tok   = set_kill_caller_saved(df_tok)
                    df_tfail = set_kill_caller_saved(df_tfail)
                    df_rbp   = set_kill_caller_saved(df_rbp)
                    df_rbf   = set_kill_caller_saved(df_rbf)
                    df_mrs   = set_kill_caller_saved(df_mrs)
                    df_flg   = ""
                }
            }

            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                if (ng == 1) {
                    if (!leaked_rep) {
                        printf("FAIL [arm64-dit:%s] %s exits at %s (%s) with acquired DIT guard NOT restored by sfj_arm_dit_leave (secret_done=%d)\n",
                               label, fn, insn_sym[idx], insn_raw[idx], nsec) > "/dev/stderr"
                        leaked_rep = 1
                    }
                    err++
                } else if (ng == 2 && nsec == 1) {
                    secret_exits++
                    if (npisb < min_isb) min_isb = npisb
                    if (npisb > max_isb) max_isb = npisb
                } else if (ng == 2 && nsec == 0) {
                    early_restore_exits++
                }
                continue
            }

            if (kind[idx] == "JMP") {
                nxt = jmp_tgt[idx]
                key = nxt SUBSEP ng SUBSEP nrbbv SUBSEP nsec SUBSEP nrbat SUBSEP nwsw SUBSEP npisb SUBSEP df_tok SUBSEP ntok_b0 SUBSEP df_tfail SUBSEP df_rbp SUBSEP df_rbf SUBSEP df_mrs SUBSEP df_flg
                if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
            } else if (kind[idx] == "CBR") {
                op = insn_op[idx]
                nops = parse_ops(insn_rest[idx], ops)
                take_t = 1; take_f = 1
                t_rbbv = nrbbv; f_rbbv = nrbbv
                t_rbat = nrbat; f_rbat = nrbat

                if (op == "cbz") {
                    rs1 = norm_reg(ops[1])
                    if (set_has(df_rbp, rs1)) {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (set_has(df_rbf, rs1)) {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (ntok_b0 == 0 && set_has(df_tfail, rs1)) take_t = 0
                } else if (op == "cbnz") {
                    rs1 = norm_reg(ops[1])
                    if (set_has(df_rbp, rs1)) {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (set_has(df_rbf, rs1)) {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (ntok_b0 == 0 && set_has(df_tfail, rs1)) take_f = 0
                } else if (op == "tbz") {
                    rs1 = norm_reg(ops[1])
                    if (nops >= 2 && is_zero_imm(ops[2]) && set_has(df_tok, rs1)) {
                        if (ntok_b0 == 0) take_f = 0
                        else if (ntok_b0 == 1) take_t = 0
                    }
                    if (nops >= 2 && is_bit24_imm(ops[2]) && set_has(df_mrs, rs1)) {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (set_has(df_rbp, rs1)) {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                } else if (op == "tbnz") {
                    rs1 = norm_reg(ops[1])
                    if (nops >= 2 && is_zero_imm(ops[2]) && set_has(df_tok, rs1)) {
                        if (ntok_b0 == 0) take_t = 0
                        else if (ntok_b0 == 1) take_f = 0
                    }
                    if (nops >= 2 && is_bit24_imm(ops[2]) && set_has(df_mrs, rs1)) {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                    if (set_has(df_rbp, rs1)) {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    }
                } else if (op == "b.eq" || op == "beq") {
                    if (df_flg == "NZ_ACTIVE") {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    } else if (df_flg == "Z_ACTIVE") {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    } else if (df_flg == "TOK_B0") {
                        if (ntok_b0 == 0) take_f = 0
                        else if (ntok_b0 == 1) take_t = 0
                    }
                } else if (op == "b.ne" || op == "bne") {
                    if (df_flg == "NZ_ACTIVE") {
                        if (ng == 1 && nsec == 0) t_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    } else if (df_flg == "Z_ACTIVE") {
                        if (ng == 1 && nsec == 0) f_rbbv = 1
                        if (ng == 1 && nsec == 1) { t_rbat = 1; f_rbat = 1 }
                    } else if (df_flg == "TOK_B0") {
                        if (ntok_b0 == 0) take_t = 0
                        else if (ntok_b0 == 1) take_f = 0
                    }
                }

                if (take_t) {
                    nxt = jmp_tgt[idx]
                    key = nxt SUBSEP ng SUBSEP t_rbbv SUBSEP nsec SUBSEP t_rbat SUBSEP nwsw SUBSEP npisb SUBSEP df_tok SUBSEP ntok_b0 SUBSEP df_tfail SUBSEP df_rbp SUBSEP df_rbf SUBSEP df_mrs SUBSEP df_flg
                    if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                }
                if (take_f && fall[idx] > 0) {
                    nxt = fall[idx]
                    key = nxt SUBSEP ng SUBSEP f_rbbv SUBSEP nsec SUBSEP f_rbat SUBSEP nwsw SUBSEP npisb SUBSEP df_tok SUBSEP ntok_b0 SUBSEP df_tfail SUBSEP df_rbp SUBSEP df_rbf SUBSEP df_mrs SUBSEP df_flg
                    if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
                }
            } else if (fall[idx] > 0) {
                nxt = fall[idx]
                key = nxt SUBSEP ng SUBSEP nrbbv SUBSEP nsec SUBSEP nrbat SUBSEP nwsw SUBSEP npisb SUBSEP df_tok SUBSEP ntok_b0 SUBSEP df_tfail SUBSEP df_rbp SUBSEP df_rbf SUBSEP df_mrs SUBSEP df_flg
                if (!(key in vis)) { vis[key] = 1; q[++tail] = key }
            }
        }

        if (!seen_k1 || !seen_p256) {
            printf("FAIL [arm64-dit:%s] %s CFG missing reachable *_in_dit secret call (k1=%d p256=%d)\n",
                   label, fn, seen_k1, seen_p256) > "/dev/stderr"
            err++
        }
        if (secret_exits < 1 || min_isb >= 999) {
            printf("FAIL [arm64-dit:%s] %s CFG has no complete enter->readback-guard->secret->wipe->readback->leave(saved_dit)->ret path\n",
                   label, fn) > "/dev/stderr"
            err++
        } else {
            bridge_isb_min[fn] = min_isb
            bridge_isb_max[fn] = max_isb
            if (min_isb != max_isb || max_isb != (enter_acq_isb_min + leave_acq_isb_min)) {
                printf("FAIL [arm64-dit:%s] %s path-correlated ISB count inconsistent (min=%d max=%d want=%d)\n",
                       label, fn, min_isb, max_isb, enter_acq_isb_min + leave_acq_isb_min) > "/dev/stderr"
                err++
            }
        }
    }

    # Pathwise CFG + token-dataflow verification of standalone leaf wrappers (*_ct_arm):
    # every path to *_in_dit is dominated by sfj_arm_dit_enter and every acquired exit
    # passes exact saved token in x0 to sfj_arm_dit_leave.
    function verify_standalone_wrapper_cfg(fn, inner,
                                           entry, head, tail, q, vis, st, parts, idx,
                                           g, done, tok, ng, ndone, tgt, succs, sn, s, nxt, key, seen_inner) {
        entry = fn_entry_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP ""
        q[1] = st; vis[st] = 1
        seen_inner = 0
        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; g = parts[2] + 0; done = parts[3] + 0; tok = parts[4]
            ng = g; ndone = done
            df_tok = tok; df_tfail = ""; df_rbp = ""; df_rbf = ""; df_mrs = ""; df_flg = ""
            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] standalone wrapper %s has unanalyzable CFG edge\n", label, fn) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue
            if (kind[idx] == "SEQ") {
                step_df_seq(idx)
            }
            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                tgt = call_tgt[idx]
                if (tgt == "sfj_arm_dit_enter") {
                    if (ng != 0) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s double-enters DIT\n", label, fn) > "/dev/stderr"
                        err++
                    }
                    ng = 1
                    df_tok = set_add(set_kill_caller_saved(""), "r0")
                } else if (tgt == inner) {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s calls %s without dominating sfj_arm_dit_enter\n",
                               label, fn, inner) > "/dev/stderr"
                        err++
                    }
                    seen_inner = 1
                    ndone = 1
                    df_tok = set_kill_caller_saved(df_tok)
                } else if (tgt == "sfj_arm_dit_leave") {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s leaves DIT without active guard\n", label, fn) > "/dev/stderr"
                        err++
                    }
                    if (!set_has(df_tok, "r0")) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s calls sfj_arm_dit_leave WITHOUT saved DIT token in x0\n",
                               label, fn) > "/dev/stderr"
                        err++
                    }
                    ng = 2
                    df_tok = ""
                } else {
                    df_tok = set_kill_caller_saved(df_tok)
                }
            }
            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                if (ng == 1) {
                    printf("FAIL [arm64-dit:%s] standalone wrapper %s exits without sfj_arm_dit_leave\n", label, fn) > "/dev/stderr"
                    err++
                }
                continue
            }
            sn = 0
            if (kind[idx] == "JMP") {
                succs[++sn] = jmp_tgt[idx]
            } else if (kind[idx] == "CBR") {
                succs[++sn] = jmp_tgt[idx]
                if (fall[idx] > 0) succs[++sn] = fall[idx]
            } else {
                if (fall[idx] > 0) succs[++sn] = fall[idx]
            }
            for (s = 1; s <= sn; s++) {
                nxt = succs[s]
                key = nxt SUBSEP ng SUBSEP ndone SUBSEP df_tok
                if (!(key in vis)) {
                    vis[key] = 1
                    q[++tail] = key
                }
            }
        }
        if (!seen_inner) {
            printf("FAIL [arm64-dit:%s] standalone wrapper %s never reaches %s\n", label, fn, inner) > "/dev/stderr"
            err++
        }
    }

    END {
        err = 0
        build_cfg()

        # 0. Fail closed if ANY symbol containing `_in_dit` is not one of the 4 verified leaves (R1-19)
        split("sfj_k1_sign_core_ct_arm_in_dit sfj_k1_scalar_mul_base_ct_arm_in_dit sfj_p256_sign_core_ct_arm_in_dit sfj_p256_scalar_mul_base_ct_arm_in_dit", in_dit_fns, " ")
        for (i = 1; i <= 4; i++) allowed_in_dit[in_dit_fns[i]] = 1
        for (s in seen_sym) {
            if (s ~ /_in_dit/) {
                sb = base_fn(s)
                if (!(sb in allowed_in_dit)) {
                    printf("FAIL [arm64-dit:%s] unmatched _in_dit symbol %s (base=%s) not matched as a verified leaf\n", label, s, sb) > "/dev/stderr"
                    err++
                }
            }
        }

        # 1. Dispatch DIT primitives (CFG + dataflow + outcome-correlated path ISB counts)
        if (req_fn("sfj_arm_dit_is_active")) {
            if ((dit_mrs["sfj_arm_dit_is_active"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_is_active missing MRS DIT readback\n", label) > "/dev/stderr"; err++
            }
            if ((bit24_chk["sfj_arm_dit_is_active"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_is_active missing bit-24 mask/shift check\n", label) > "/dev/stderr"; err++
            }
        }
        enter_isb_min = 0
        leave_isb_min = 0
        if (req_fn("sfj_arm_dit_enter")) {
            verify_dit_enter()
        }
        if (req_fn("sfj_arm_dit_leave")) {
            verify_dit_leave()
        }

        # 2. Inner *_in_dit leaves: ZERO DIT transitions, ZERO MSR DIT, ZERO ISBs, workspace wiped on exit
        for (i = 1; i <= 4; i++) {
            fn = in_dit_fns[i]
            if (req_fn(fn)) {
                verify_in_dit_leaf(fn)
            }
        }

        # 3. Outer vault signing & scalar-mul frames: dataflow-tracked pathwise CFG verification
        if (req_fn("sfj_vault_sign_core_ct")) {
            verify_outer_bridge_cfg("sfj_vault_sign_core_ct",
                                    "sfj_k1_sign_core_ct_arm_in_dit",
                                    "sfj_p256_sign_core_ct_arm_in_dit",
                                    "sfj_k1_sign_core_ct_arm",
                                    "sfj_p256_sign_core_ct_arm")
        }
        if ("sfj_vault_sign_core_ct_ws" in fn_entry_idx) {
            verify_outer_bridge_cfg("sfj_vault_sign_core_ct_ws",
                                    "sfj_k1_sign_core_ct_arm_in_dit",
                                    "sfj_p256_sign_core_ct_arm_in_dit",
                                    "sfj_k1_sign_core_ct_arm",
                                    "sfj_p256_sign_core_ct_arm")
        }
        if (req_fn("sfj_vault_scalar_mul_base_ct")) {
            verify_outer_bridge_cfg("sfj_vault_scalar_mul_base_ct",
                                    "sfj_k1_scalar_mul_base_ct_arm_in_dit",
                                    "sfj_p256_scalar_mul_base_ct_arm_in_dit",
                                    "sfj_k1_scalar_mul_base_ct_arm",
                                    "sfj_p256_scalar_mul_base_ct_arm")
        }
        if ("sfj_vault_scalar_mul_base_ct_ws" in fn_entry_idx) {
            verify_outer_bridge_cfg("sfj_vault_scalar_mul_base_ct_ws",
                                    "sfj_k1_scalar_mul_base_ct_arm_in_dit",
                                    "sfj_p256_scalar_mul_base_ct_arm_in_dit",
                                    "sfj_k1_scalar_mul_base_ct_arm",
                                    "sfj_p256_scalar_mul_base_ct_arm")
        }

        # 4. Standalone public leaf wrappers: pathwise CFG + saved-token dataflow around *_in_dit
        split("sfj_k1_sign_core_ct_arm sfj_k1_scalar_mul_base_ct_arm sfj_p256_sign_core_ct_arm sfj_p256_scalar_mul_base_ct_arm", pub_fns, " ")
        for (i = 1; i <= 4; i++) {
            fn = pub_fns[i]
            if (req_fn(fn)) {
                verify_standalone_wrapper_cfg(fn, fn "_in_dit")
            }
        }

        if (err > 0) exit 1
        total_isb_per_sign = bridge_isb_max["sfj_vault_sign_core_ct"] + 0
        total_isb_per_mul  = bridge_isb_max["sfj_vault_scalar_mul_base_ct"] + 0
        printf("PASS [ARM64 single-outer DIT dataflow-CFG:%s] df_readback_guard_dominates_secret=true df_saved_token_restored_all_exits=true in_dit_ws_wiped=true inner_dit_ops=0 standalone_leaves_guarded=4/4 path_enter_isb=%d path_leave_isb=%d total_isb_per_sign=%d total_isb_per_mul=%d\n",
               label, enter_isb_min, leave_isb_min, total_isb_per_sign, total_isb_per_mul)
    }
    '
}

audit_dit_ownership() {
    local dispatch_s="$1" bridge_s="$2" k1_s="$3" p256_s="$4"
    local f idx=0
    for f in "$dispatch_s" "$bridge_s" "$k1_s" "$p256_s"; do
        test -s "$f" || fail "missing or empty DIT asm input: $f"
    done
    {
        for f in "$dispatch_s" "$bridge_s" "$k1_s" "$p256_s"; do
            idx=$((idx + 1))
            printf '#__SFJ_FILE_BOUNDARY__ %d\n' "$idx"
            cat "$f"
        done
    } | audit_dit_stream "asm"
}

audit_dit_linked() {
    local elf_bin="$1"
    test -s "$elf_bin" || fail "missing or empty linked ELF binary: $elf_bin"
    objdump -d "$elf_bin" | audit_dit_stream "linked:$(basename "$elf_bin")"
}

run_dit_neg_control() {
    local work_dir="$1" gcc_bin="$2" clang_bin="$3" cflags_common="$4" cflags_arm_ct="$5"
    test -n "$work_dir" && test "$work_dir" != "/" || fail "unsafe dit neg-control work_dir: $work_dir"
    local neg_dir="${work_dir}/dit-neg-ctrl"
    rm -rf "${neg_dir:?}"
    mkdir -p "$neg_dir"

    local script_dir
    script_dir="$(cd "$(dirname "$0")" && pwd)"
    local dispatch_c="${script_dir}/sf_jasmin_dispatch.c"
    local bridge_c="${script_dir}/sf_jasmin_ct_bridge.c"
    local k1_c="${script_dir}/aarch64/secp256k1_point_ct.c"
    local p256_c="${script_dir}/aarch64/p256_point_ct.c"
    local precomp_k1_c="${script_dir}/sf_precomp_secp_ct.c"
    local precomp_p256_c="${script_dir}/sf_precomp_p256_ct.c"

    local cc_name cc_bin
    for cc_pair in "gcc:${gcc_bin}" "clang:${clang_bin}"; do
        cc_name="${cc_pair%%:*}"
        cc_bin="${cc_pair#*:}"
        local d_s="${neg_dir}/dispatch_${cc_name}.s"
        local b_s="${neg_dir}/bridge_${cc_name}.s"
        local k_s="${neg_dir}/k1_${cc_name}.s"
        local p_s="${neg_dir}/p256_${cc_name}.s"

        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$dispatch_c" -o "$d_s"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$bridge_c" -o "$b_s"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_arm_ct -S "$k1_c" -o "$k_s"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_arm_ct -S "$p256_c" -o "$p_s"

        # Positive baseline must pass first
        audit_dit_ownership "$d_s" "$b_s" "$k_s" "$p_s" >/dev/null

        # Negative Control 1: bridge introduces nested DIT guard by calling outer sfj_k1_sign_core_ct_arm
        local neg1_c="${neg_dir}/neg1_nested_bridge_${cc_name}.c"
        local neg1_s="${neg_dir}/neg1_nested_bridge_${cc_name}.s"
        awk '
        /sfj_k1_sign_core_ct_arm_in_dit\(/ {
            sub(/sfj_k1_sign_core_ct_arm_in_dit\(/, "sfj_k1_sign_core_ct_arm(")
            in_call = 1
        }
        in_call && /, ws\);/ {
            sub(/, ws\);/, ");")
            in_call = 0
        }
        { print }
        ' "$bridge_c" > "$neg1_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg1_c" -o "$neg1_s"
        local rc=0
        ( audit_dit_ownership "$d_s" "$neg1_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 1 (nested bridge call, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 2: inner *_in_dit leaf introduces nested sfj_arm_dit_enter/leave
        local neg2_c="${neg_dir}/neg2_nested_leaf_${cc_name}.c"
        local neg2_s="${neg_dir}/neg2_nested_leaf_${cc_name}.s"
        awk '
        { gsub(/#include "\.\.\//, "#include \"") }
        /SFJ_P256_CT_IN_DIT_LINKAGE void sfj_p256_scalar_mul_base_ct_arm_in_dit/ { in_fn = 1 }
        in_fn && /p256_ct_scalar_mul_base_core\(out_x, out_y, k, ws\);/ {
            print "    uint64_t nested = sfj_arm_dit_enter();"
            print "    p256_ct_scalar_mul_base_core(out_x, out_y, k, ws);"
            print "    sfj_arm_dit_leave(nested);"
            in_fn = 0
            next
        }
        { print }
        ' "$p256_c" > "$neg2_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_arm_ct -I"${script_dir}" -I"${script_dir}/aarch64" -S "$neg2_c" -o "$neg2_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$b_s" "$k_s" "$neg2_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 2 (nested leaf DIT, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 3: outer bridge omits pre-secret readback while keeping >=2 post-secret readbacks
        local neg3_c="${neg_dir}/neg3_nondom_readback_${cc_name}.c"
        local neg3_s="${neg_dir}/neg3_nondom_readback_${cc_name}.s"
        awk '
        /int dit_before = sfj_arm_dit_is_active\(\);/ {
            print "    int dit_before = 1;"
            next
        }
        /int dit_after = sfj_arm_dit_is_active\(\);/ {
            print "    int dit_after = sfj_arm_dit_is_active() & sfj_arm_dit_is_active();"
            next
        }
        { print }
        ' "$bridge_c" > "$neg3_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg3_c" -o "$neg3_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg3_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 3 (non-dominating readback, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 4: outer bridge omits DIT restoration everywhere
        local neg4_c="${neg_dir}/neg4_no_restore_${cc_name}.c"
        local neg4_s="${neg_dir}/neg4_no_restore_${cc_name}.s"
        sed 's/sfj_arm_dit_leave(saved_dit);/(void)saved_dit;/g' "$bridge_c" > "$neg4_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg4_c" -o "$neg4_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg4_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 4 (omitted restore everywhere, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 5: outer bridge omits sfj_arm_dit_leave ONLY on the !dit_before error exit
        local neg5_c="${neg_dir}/neg5_omit_error_exit_restore_${cc_name}.c"
        local neg5_s="${neg_dir}/neg5_omit_error_exit_restore_${cc_name}.s"
        awk '
        /if \(\(saved_dit & 1ULL\) == 0ULL \|\| !dit_before\)/ { in_err = 1 }
        in_err && /sfj_arm_dit_leave\(saved_dit\);/ {
            print "        /* R1-19 neg control: omitted sfj_arm_dit_leave on error exit */"
            in_err = 0
            next
        }
        { print }
        ' "$bridge_c" > "$neg5_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg5_c" -o "$neg5_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg5_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 5 (omitted !dit_before error-exit restore, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 6: outer bridge omits sfj_arm_dit_leave ONLY on the !dit_after error exit
        local neg6_c="${neg_dir}/neg6_omit_post_error_exit_restore_${cc_name}.c"
        local neg6_s="${neg_dir}/neg6_omit_post_error_exit_restore_${cc_name}.s"
        awk '
        /if \(!dit_after \|\| wipe_or != 0ULL\)/ { in_post = 1 }
        in_post && /ret = SFJ_ERROR;/ {
            print "        if (acquired_fb) { sfj_arm64_ws_release_fallback(ws); }"
            print "        return SFJ_ERROR; /* R1-19 neg control: leaked DIT on !dit_after exit */"
            in_post = 0
            next
        }
        { print }
        ' "$bridge_c" > "$neg6_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg6_c" -o "$neg6_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg6_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 6 (omitted !dit_after error-exit restore, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 7 (R1-19): outer bridge CALLS sfj_arm_dit_is_active() before secret work
        # but IGNORES its return value in the guard branch (defeats call-order-only CFG; caught strictly
        # by readback dataflow tracking!)
        local neg7_c="${neg_dir}/neg7_ignored_readback_${cc_name}.c"
        local neg7_s="${neg_dir}/neg7_ignored_readback_${cc_name}.s"
        awk '
        /if \(\(saved_dit & 1ULL\) == 0ULL \|\| !dit_before\)/ {
            print "    (void)dit_before;"
            print "    if ((saved_dit & 1ULL) == 0ULL) {"
            next
        }
        { print }
        ' "$bridge_c" > "$neg7_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg7_c" -o "$neg7_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg7_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 7 (ignored readback result before secret dispatch, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 8 (R1-19): outer bridge calls sfj_arm_dit_leave with a WRONG/HARDCODED token
        # instead of saved_dit from sfj_arm_dit_enter (defeats call-presence-only CFG; caught strictly
        # by token register dataflow tracking!)
        local neg8_c="${neg_dir}/neg8_wrong_token_leave_${cc_name}.c"
        local neg8_s="${neg_dir}/neg8_wrong_token_leave_${cc_name}.s"
        awk '
        /sfj_arm_dit_leave\(saved_dit\);/ && !done_mut {
            print "        sfj_arm_dit_leave(1ULL); /* R1-19 neg control: wrong hardcoded token */"
            done_mut = 1
            next
        }
        { print }
        ' "$bridge_c" > "$neg8_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg8_c" -o "$neg8_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg8_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 8 (wrong/hardcoded token to sfj_arm_dit_leave, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 9 (R1-19): unmatched symbol containing `_in_dit` MUST fail closed
        local neg9_s="${neg_dir}/neg9_unmatched_in_dit_${cc_name}.s"
        cp "$k_s" "$neg9_s"
        printf '\nsfj_rogue_unverified_in_dit:\n\tret\n' >> "$neg9_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$b_s" "$neg9_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 9 (unmatched _in_dit symbol, $cc_name) did not fail with exit 1 (rc=$rc)"
    done

    # Linked-ELF Negative Controls (R1-19): link Neg 5 (omitted error-exit restore),
    # Neg 7 (ignored readback result), and Neg 8 (wrong/hardcoded token) into real ARM64 ELFs
    # and verify `audit_dit_linked` rejects all three final linked binaries!
    local driver_c="${neg_dir}/neg_driver.c"
    cat <<'EOF' > "$driver_c"
#include <stdint.h>
#include "sf_jasmin_abi.h"
extern SFJ_HIDDEN int32_t sfj_vault_sign_core_ct(
    uint32_t, uint64_t[4], uint64_t[4], const uint64_t[4], const uint64_t[4], const uint64_t[4]);
extern SFJ_HIDDEN int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t, uint64_t[4], uint64_t[4], const uint64_t[4]);
extern SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm(
    uint64_t[8], const uint64_t[4], const uint64_t[4], const uint64_t[4], const uint64_t *);
extern SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm(
    uint64_t[8], const uint64_t[4], const uint64_t *);
extern SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm(
    uint64_t[4], uint64_t[4], const uint64_t[4], const uint64_t[4], const uint64_t[4]);
extern SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm(
    uint64_t[4], uint64_t[4], const uint64_t[4]);
extern const uint64_t sfj_k1_ct_comb_table[];
int main(void) {
    sfj_arm64_sign_ws_t ws;
    uint64_t r[4]={0}, s[4]={0}, rs[8]={0}, d[4]={1,0,0,0}, k[4]={2,0,0,0}, z[4]={3,0,0,0};
    int32_t rc = sfj_vault_sign_core_ct(SFJ_K1_ECDSA, r, s, d, k, z);
    rc += sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, r, s, d, k, z, &ws);
    rc += sfj_vault_scalar_mul_base_ct(SFJ_P256_ECDSA, r, s, k);
    rc += sfj_vault_scalar_mul_base_ct_ws(SFJ_K1_ECDSA, r, s, k, &ws);
    rc += (int32_t)sfj_k1_sign_core_ct_arm(rs, d, k, z, sfj_k1_ct_comb_table);
    rc += (int32_t)sfj_k1_scalar_mul_base_ct_arm(rs, k, sfj_k1_ct_comb_table);
    rc += sfj_p256_sign_core_ct_arm(r, s, k, d, z);
    sfj_p256_scalar_mul_base_ct_arm(r, s, k);
    return (rc == 9999) ? 1 : 0;
}
EOF
    local pos_elf="${neg_dir}/pos_linked_clean"
    local neg5_elf="${neg_dir}/neg5_linked_omit_err_restore"
    local neg7_elf="${neg_dir}/neg7_linked_ignored_readback"
    local neg8_elf="${neg_dir}/neg8_linked_wrong_token"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$dispatch_c" -o "${neg_dir}/d.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$bridge_c" -o "${neg_dir}/b_pos.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "${neg_dir}/neg5_omit_error_exit_restore_clang.c" -o "${neg_dir}/b_neg5.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "${neg_dir}/neg7_ignored_readback_clang.c" -o "${neg_dir}/b_neg7.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "${neg_dir}/neg8_wrong_token_leave_clang.c" -o "${neg_dir}/b_neg8.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_arm_ct -c "$k1_c" -o "${neg_dir}/k1.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_arm_ct -c "$p256_c" -o "${neg_dir}/p256.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$precomp_k1_c" -o "${neg_dir}/pk1.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$precomp_p256_c" -o "${neg_dir}/pp256.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$driver_c" -o "${neg_dir}/drv.o"

    "$clang_bin" -Wl,-z,noexecstack "${neg_dir}/drv.o" "${neg_dir}/d.o" "${neg_dir}/b_pos.o" \
        "${neg_dir}/k1.o" "${neg_dir}/p256.o" "${neg_dir}/pk1.o" "${neg_dir}/pp256.o" -o "$pos_elf"
    "$clang_bin" -Wl,-z,noexecstack "${neg_dir}/drv.o" "${neg_dir}/d.o" "${neg_dir}/b_neg5.o" \
        "${neg_dir}/k1.o" "${neg_dir}/p256.o" "${neg_dir}/pk1.o" "${neg_dir}/pp256.o" -o "$neg5_elf"
    "$clang_bin" -Wl,-z,noexecstack "${neg_dir}/drv.o" "${neg_dir}/d.o" "${neg_dir}/b_neg7.o" \
        "${neg_dir}/k1.o" "${neg_dir}/p256.o" "${neg_dir}/pk1.o" "${neg_dir}/pp256.o" -o "$neg7_elf"
    "$clang_bin" -Wl,-z,noexecstack "${neg_dir}/drv.o" "${neg_dir}/d.o" "${neg_dir}/b_neg8.o" \
        "${neg_dir}/k1.o" "${neg_dir}/p256.o" "${neg_dir}/pk1.o" "${neg_dir}/pp256.o" -o "$neg8_elf"

    # Positive linked ELF must pass first
    audit_dit_linked "$pos_elf" >/dev/null
    local lrc=0
    ( audit_dit_linked "$neg5_elf" ) >/dev/null 2>&1 || lrc=$?
    [ "$lrc" -eq 1 ] || fail "DIT linked-ELF neg-control 5 (omitted error-exit restore) did not fail with exit 1 (rc=$lrc)"
    lrc=0
    ( audit_dit_linked "$neg7_elf" ) >/dev/null 2>&1 || lrc=$?
    [ "$lrc" -eq 1 ] || fail "DIT linked-ELF neg-control 7 (ignored readback result) did not fail with exit 1 (rc=$lrc)"
    lrc=0
    ( audit_dit_linked "$neg8_elf" ) >/dev/null 2>&1 || lrc=$?
    [ "$lrc" -eq 1 ] || fail "DIT linked-ELF neg-control 8 (wrong/hardcoded token) did not fail with exit 1 (rc=$lrc)"

    rm -rf "${neg_dir:?}"
    echo "PASS [ARM64 DIT dataflow-CFG negative controls] 9/9 defects x2 compilers + 3/3 linked-ELF controls (omitted-error-exit-restore, ignored-readback, wrong-token) rejected exit 1"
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
    --dit-ownership)
        [ "$#" -eq 5 ] || fail "usage: $0 --dit-ownership <dispatch_s> <bridge_s> <k1_point_s> <p256_point_s>"
        audit_dit_ownership "$2" "$3" "$4" "$5"
        ;;
    --dit-linked)
        [ "$#" -eq 2 ] || fail "usage: $0 --dit-linked <elf_binary>"
        audit_dit_linked "$2"
        ;;
    --dit-neg-control)
        [ "$#" -eq 6 ] || fail "usage: $0 --dit-neg-control <work_dir> <gcc> <clang> <cflags_common> <cflags_arm_ct>"
        run_dit_neg_control "$2" "$3" "$4" "$5" "$6"
        ;;
    *)
        fail "unknown mode: $mode"
        ;;
esac
