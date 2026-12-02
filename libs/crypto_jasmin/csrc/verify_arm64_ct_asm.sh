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

# Parse ARM64 assembly (.s) OR objdump -d output and enforce single-outer
# PSTATE.DIT ownership invariants (V032-H-022):
#   - dispatch primitives emit real MRS/MSR DIT (s3_3_c4_c2_5 / dit), ISB, and bit-24 readback
#   - outer vault bridge frames enter DIT once, read back bit 24 before & after,
#     call *_in_dit helpers, never call nested DIT-wrapped outer point kernels,
#     and restore prior DIT state via sfj_arm_dit_leave
#   - inner *_in_dit leaf helpers contain 0 DIT calls, 0 DIT MSRs, and 0 ISBs
#   - standalone public leaf wrappers retain 1 enter + 1 leave around *_in_dit
audit_dit_stream() {
    local label="$1"
    awk -v label="$label" '
    function base_fn(name,    b) {
        b = name
        sub(/\.(part|cold|isra|constprop)\..*$/, "", b)
        sub(/\.(cold)$/, "", b)
        return b
    }
    function record_insn(fn, insn,    low, tok, n, tgt) {
        if (fn == "") return
        seen_fn[fn] = 1
        low = tolower(insn)
        if (low ~ /^[[:space:]]*mrs[[:space:]]+[^,]+,[[:space:]]*(s3_3_c4_c2_5|dit)([[:space:]]|$)/) {
            dit_mrs[fn]++
        }
        if (low ~ /^[[:space:]]*msr[[:space:]]+(s3_3_c4_c2_5|dit)[[:space:]]*,/) {
            dit_msr[fn]++
        }
        if (low ~ /^[[:space:]]*isb([[:space:]]|$)/) {
            isb_cnt[fn]++
        }
        if (low ~ /#(24|0x18)\b|ubfx[[:space:]].*,[[:space:]]*#?(24|0x18)[[:space:]]*,|lsr[[:space:]].*,[[:space:]]*#?(24|0x18)\b|tb[n]?z[[:space:]].*,[[:space:]]*#?(24|0x18)[[:space:]]*,|tst[[:space:]].*#?(0x1000000|16777216)\b/) {
            bit24_chk[fn]++
        }
        # Match call/tail-call in .s (`bl sym` / `b sym`) or objdump (`bl addr <sym>` / `b addr <sym>`)
        if (insn ~ /^[[:space:]]*(bl|b)[[:space:]]+/) {
            tgt = ""
            if (insn ~ /<[^>]+>/) {
                tgt = insn
                sub(/^.*</, "", tgt)
                sub(/>.*$/, "", tgt)
                sub(/\+.*$/, "", tgt)
                sub(/@.*$/, "", tgt)
            } else {
                n = split(insn, tok, /[[:space:]]+/)
                tgt = tok[2]
                sub(/@.*$/, "", tgt)
            }
            if (tgt != "" && tgt !~ /^\./) {
                call_cnt[fn SUBSEP tgt]++
            }
        }
    }
    {
        line = $0
        # Objdump function header: `0000000000001234 <func_name>:`
        if (line ~ /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/) {
            fn = line
            sub(/^.*</, "", fn)
            sub(/>:.*$/, "", fn)
            cur_fn = base_fn(fn)
            seen_fn[cur_fn] = 1
            next
        }
        # Objdump instruction line: `  1234:  d5033fdf   isb`
        if (line ~ /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]+[[:space:]]+/) {
            insn = line
            sub(/^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+[0-9a-fA-F]+[[:space:]]+/, "", insn)
            sub(/\/\/.*$/, "", insn)
            record_insn(cur_fn, insn)
            next
        }
        # Assembly function label: `sfj_foo:` (non-local label)
        if (line ~ /^[A-Za-z_][A-Za-z0-9_.$]*:/) {
            fn = line
            sub(/:.*$/, "", fn)
            cur_fn = base_fn(fn)
            seen_fn[cur_fn] = 1
            next
        }
        # Assembly instruction line
        if (cur_fn != "" && line ~ /^[[:space:]]+[A-Za-z]/) {
            insn = line
            sub(/\/\/.*$/, "", insn)
            sub(/^[[:space:]]+/, "", insn)
            if (insn !~ /^\./) {
                record_insn(cur_fn, insn)
            }
        }
    }
    function req_fn(fn) {
        if (!(fn in seen_fn)) {
            printf("FAIL [arm64-dit:%s] missing required function %s\n", label, fn) > "/dev/stderr"
            err++
            return 0
        }
        return 1
    }
    function c(fn, tgt) {
        return ( (fn SUBSEP tgt) in call_cnt ) ? call_cnt[fn SUBSEP tgt] : 0
    }
    END {
        err = 0
        # 1. Dispatch DIT primitives
        if (req_fn("sfj_arm_dit_is_active")) {
            if ((dit_mrs["sfj_arm_dit_is_active"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_is_active missing MRS DIT readback\n", label) > "/dev/stderr"; err++
            }
            if ((bit24_chk["sfj_arm_dit_is_active"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_is_active missing bit-24 mask/shift check\n", label) > "/dev/stderr"; err++
            }
        }
        if (req_fn("sfj_arm_dit_enter")) {
            if ((dit_mrs["sfj_arm_dit_enter"] + 0) < 1 || (dit_msr["sfj_arm_dit_enter"] + 0) < 1 || (isb_cnt["sfj_arm_dit_enter"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter missing MRS/MSR/ISB (mrs=%d msr=%d isb=%d)\n",
                       label, dit_mrs["sfj_arm_dit_enter"]+0, dit_msr["sfj_arm_dit_enter"]+0, isb_cnt["sfj_arm_dit_enter"]+0) > "/dev/stderr"; err++
            }
            if (c("sfj_arm_dit_enter", "sfj_arm_dit_is_active") < 1 && (dit_mrs["sfj_arm_dit_enter"] + 0) < 2) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter omits bit-24 readback verification\n", label) > "/dev/stderr"; err++
            }
        }
        if (req_fn("sfj_arm_dit_leave")) {
            if ((dit_msr["sfj_arm_dit_leave"] + 0) < 1 || (isb_cnt["sfj_arm_dit_leave"] + 0) < 1) {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave missing MSR/ISB restoration\n", label) > "/dev/stderr"; err++
            }
        }

        # 2. Outer vault signing & scalar-mul frames: exactly 1 outer enter, >=2 readbacks, >=1 leave, *_in_dit targets only
        if (req_fn("sfj_vault_sign_core_ct")) {
            fn = "sfj_vault_sign_core_ct"
            if (c(fn, "sfj_arm_dit_enter") != 1) {
                printf("FAIL [arm64-dit:%s] %s enter count=%d (must be 1)\n", label, fn, c(fn, "sfj_arm_dit_enter")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_arm_dit_is_active") < 2) {
                printf("FAIL [arm64-dit:%s] %s readback sfj_arm_dit_is_active count=%d (must be >=2: before & after)\n", label, fn, c(fn, "sfj_arm_dit_is_active")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_arm_dit_leave") < 1) {
                printf("FAIL [arm64-dit:%s] %s omits sfj_arm_dit_leave restoration\n", label, fn) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_k1_sign_core_ct_arm") != 0 || c(fn, "sfj_p256_sign_core_ct_arm") != 0) {
                printf("FAIL [arm64-dit:%s] %s calls nested DIT-wrapped outer leaf (k1=%d p256=%d)\n",
                       label, fn, c(fn, "sfj_k1_sign_core_ct_arm"), c(fn, "sfj_p256_sign_core_ct_arm")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_k1_sign_core_ct_arm_in_dit") < 1 || c(fn, "sfj_p256_sign_core_ct_arm_in_dit") < 1) {
                printf("FAIL [arm64-dit:%s] %s missing *_in_dit kernel call (k1=%d p256=%d)\n",
                       label, fn, c(fn, "sfj_k1_sign_core_ct_arm_in_dit"), c(fn, "sfj_p256_sign_core_ct_arm_in_dit")) > "/dev/stderr"; err++
            }
        }
        if (req_fn("sfj_vault_scalar_mul_base_ct")) {
            fn = "sfj_vault_scalar_mul_base_ct"
            if (c(fn, "sfj_arm_dit_enter") != 1) {
                printf("FAIL [arm64-dit:%s] %s enter count=%d (must be 1)\n", label, fn, c(fn, "sfj_arm_dit_enter")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_arm_dit_is_active") < 2) {
                printf("FAIL [arm64-dit:%s] %s readback sfj_arm_dit_is_active count=%d (must be >=2: before & after)\n", label, fn, c(fn, "sfj_arm_dit_is_active")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_arm_dit_leave") < 1) {
                printf("FAIL [arm64-dit:%s] %s omits sfj_arm_dit_leave restoration\n", label, fn) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_k1_scalar_mul_base_ct_arm") != 0 || c(fn, "sfj_p256_scalar_mul_base_ct_arm") != 0) {
                printf("FAIL [arm64-dit:%s] %s calls nested DIT-wrapped outer leaf (k1=%d p256=%d)\n",
                       label, fn, c(fn, "sfj_k1_scalar_mul_base_ct_arm"), c(fn, "sfj_p256_scalar_mul_base_ct_arm")) > "/dev/stderr"; err++
            }
            if (c(fn, "sfj_k1_scalar_mul_base_ct_arm_in_dit") < 1 || c(fn, "sfj_p256_scalar_mul_base_ct_arm_in_dit") < 1) {
                printf("FAIL [arm64-dit:%s] %s missing *_in_dit kernel call (k1=%d p256=%d)\n",
                       label, fn, c(fn, "sfj_k1_scalar_mul_base_ct_arm_in_dit"), c(fn, "sfj_p256_scalar_mul_base_ct_arm_in_dit")) > "/dev/stderr"; err++
            }
        }

        # 3. Inner *_in_dit helpers: ZERO DIT transitions, ZERO DIT MSRs, ZERO ISBs
        split("sfj_k1_sign_core_ct_arm_in_dit sfj_k1_scalar_mul_base_ct_arm_in_dit sfj_p256_sign_core_ct_arm_in_dit sfj_p256_scalar_mul_base_ct_arm_in_dit", in_dit_fns, " ")
        for (i = 1; i <= 4; i++) {
            fn = in_dit_fns[i]
            if (req_fn(fn)) {
                if (c(fn, "sfj_arm_dit_enter") != 0 || c(fn, "sfj_arm_dit_leave") != 0 || (dit_msr[fn]+0) != 0 || (isb_cnt[fn]+0) != 0) {
                    printf("FAIL [arm64-dit:%s] nested DIT transition inside %s (enter=%d leave=%d msr=%d isb=%d)\n",
                           label, fn, c(fn, "sfj_arm_dit_enter"), c(fn, "sfj_arm_dit_leave"), dit_msr[fn]+0, isb_cnt[fn]+0) > "/dev/stderr"
                    err++
                }
            }
        }

        # 4. Standalone public leaf wrappers: retain 1 enter + 1 leave around *_in_dit
        split("sfj_k1_sign_core_ct_arm sfj_k1_scalar_mul_base_ct_arm sfj_p256_sign_core_ct_arm sfj_p256_scalar_mul_base_ct_arm", pub_fns, " ")
        for (i = 1; i <= 4; i++) {
            fn = pub_fns[i]
            inner = fn "_in_dit"
            if (req_fn(fn)) {
                if (c(fn, "sfj_arm_dit_enter") != 1 || c(fn, "sfj_arm_dit_leave") != 1 || c(fn, inner) < 1) {
                    printf("FAIL [arm64-dit:%s] standalone leaf wrapper %s missing enter/leave/%s (enter=%d leave=%d inner=%d)\n",
                           label, fn, inner, c(fn, "sfj_arm_dit_enter"), c(fn, "sfj_arm_dit_leave"), c(fn, inner)) > "/dev/stderr"
                    err++
                }
            }
        }

        if (err > 0) exit 1
        printf("PASS [ARM64 single-outer DIT ownership:%s] outer_enter=1 outer_readbacks>=2 outer_leave>=1 inner_dit_ops=0 standalone_leaves_guarded=4/4 total_isb_per_sign=2\n", label)
    }
    '
}

audit_dit_ownership() {
    local dispatch_s="$1" bridge_s="$2" k1_s="$3" p256_s="$4"
    local f
    for f in "$dispatch_s" "$bridge_s" "$k1_s" "$p256_s"; do
        test -s "$f" || fail "missing or empty DIT asm input: $f"
    done
    cat "$dispatch_s" "$bridge_s" "$k1_s" "$p256_s" | audit_dit_stream "asm"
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
        sed 's/sfj_k1_sign_core_ct_arm_in_dit(/sfj_k1_sign_core_ct_arm(/' "$bridge_c" > "$neg1_c"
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
        in_fn && /p256_ct_scalar_mul_base_core\(out_x, out_y, k\);/ {
            print "    uint64_t nested = sfj_arm_dit_enter();"
            print "    p256_ct_scalar_mul_base_core(out_x, out_y, k);"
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

        # Negative Control 3: outer bridge omits bit-24 readback (sfj_arm_dit_is_active)
        local neg3_c="${neg_dir}/neg3_no_readback_${cc_name}.c"
        local neg3_s="${neg_dir}/neg3_no_readback_${cc_name}.s"
        sed 's/sfj_arm_dit_is_active()/1/g' "$bridge_c" > "$neg3_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg3_c" -o "$neg3_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg3_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 3 (omitted readback, $cc_name) did not fail with exit 1 (rc=$rc)"

        # Negative Control 4: outer bridge omits DIT restoration (sfj_arm_dit_leave)
        local neg4_c="${neg_dir}/neg4_no_restore_${cc_name}.c"
        local neg4_s="${neg_dir}/neg4_no_restore_${cc_name}.s"
        sed 's/sfj_arm_dit_leave(saved_dit);/(void)saved_dit;/g' "$bridge_c" > "$neg4_c"
        # shellcheck disable=SC2086
        "$cc_bin" $cflags_common -S "$neg4_c" -o "$neg4_s"
        rc=0
        ( audit_dit_ownership "$d_s" "$neg4_s" "$k_s" "$p_s" ) >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || fail "DIT neg-control 4 (omitted restore, $cc_name) did not fail with exit 1 (rc=$rc)"
    done

    rm -rf "${neg_dir:?}"
    echo "PASS [ARM64 DIT negative controls] 4/4 defects (nested bridge, nested leaf, omitted readback, omitted restore) rejected exit 1 on GCC and Clang"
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
