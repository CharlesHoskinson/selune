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

# Pathwise CFG Verifier for ARM64 Single-Outer PSTATE.DIT Ownership (V032-H-022 / R1-19)
#
# Parses ARM64 assembly (.s from GCC/Clang) OR final linked ELF disassembly (`objdump -d`)
# into per-function control-flow graphs (stitching compiler `.part`/`.cold` splits) and
# runs finite-state fixed-point reachability proving:
#   (a) DIT enter + live MRS bit-24 readback (`sfj_arm_dit_is_active`) strictly dominate
#       every `*_in_dit` secret kernel call on EVERY reachable entry path;
#   (b) `sfj_arm_dit_leave` executes on EVERY reachable exit after DIT guard acquisition
#       (including `!dit_before` and `!dit_after` error exits, `SFJ_RETRY`, and `SFJ_OK`),
#       and post-secret bit-24 readback executes before leaving after secret work;
#   (c) `total_isb_per_sign` is computed DYNAMICALLY from the CFG traversal of linked
#       `sfj_arm_dit_enter`, `sfj_arm_dit_leave`, `sfj_vault_sign_core_ct`, and `*_in_dit`
#       leaves (never hardcoded text);
#   (d) Inner `*_in_dit` helpers contain 0 reachable DIT calls, 0 DIT MSRs, and 0 ISBs,
#       while standalone `*_ct_arm` wrappers guard their `*_in_dit` target on every path.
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
        sub(/\.(part|cold|isra|constprop)\..*$/, "", b)
        sub(/\.(cold)$/, "", b)
        return b
    }
    function is_cond_branch_op(op) {
        return (op ~ /^b\.(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le|al|nv)$/ ||
                op ~ /^b(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)$/ ||
                op ~ /^bc\.[a-z]+$/ ||
                op == "cbz" || op == "cbnz" || op == "tbz" || op == "tbnz")
    }
    function flush_pending_labels(idx,    p) {
        for (p = 1; p <= pending_n; p++) {
            lbl_to_idx[cur_file SUBSEP pending_lbl[p]] = idx
        }
        pending_n = 0
    }
    function add_insn(is_obj, hex_addr, raw_insn,    low, k) {
        if (cur_sym == "") return
        total_insns++
        k = total_insns
        insn_sym[k] = cur_sym
        insn_base[k] = cur_base
        insn_file[k] = cur_file
        insn_obj[k] = is_obj
        insn_addr[k] = hex_addr
        insn_raw[k] = trim(raw_insn)
        if (!(cur_sym in sym_first_idx)) {
            sym_first_idx[cur_sym] = k
        }
        sym_last_idx[cur_sym] = k
        if (is_obj && hex_addr != "") {
            addr_to_idx[hex_addr] = k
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

    function build_cfg(    k, raw, op, rest, n, tok, tgt_sym, tgt_has_off, tgt_hex, tgt_lbl, tbase, idx) {
        for (k = 1; k <= total_insns; k++) {
            fall[k] = (k < total_insns && insn_sym[k + 1] == insn_sym[k]) ? (k + 1) : 0
            raw = insn_raw[k]
            n = split(raw, tok, /[[:space:]]+/)
            op = tolower(tok[1])
            rest = raw
            sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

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
                    } else if (tgt_hex in addr_to_idx) {
                        kind[k] = "JMP"
                        jmp_tgt[k] = addr_to_idx[tgt_hex]
                    } else if (tgt_sym != "" && (tgt_sym in sym_first_idx)) {
                        kind[k] = "JMP"
                        jmp_tgt[k] = sym_first_idx[tgt_sym]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                } else {
                    tgt_lbl = tok[2]
                    if (tgt_lbl ~ /^\./) {
                        idx = lbl_to_idx[insn_file[k] SUBSEP tgt_lbl] + 0
                        if (idx > 0) {
                            kind[k] = "JMP"
                            jmp_tgt[k] = idx
                        } else {
                            kind[k] = "UNRESOLVED"
                        }
                    } else {
                        tbase = base_fn(tgt_lbl)
                        if (tbase == insn_base[k] && (tgt_lbl in sym_first_idx)) {
                            kind[k] = "JMP"
                            jmp_tgt[k] = sym_first_idx[tgt_lbl]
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
                    # Last operand before `<...>` is the target hex address
                    tmp = rest
                    sub(/<.*$/, "", tmp)
                    tmp = trim(tmp)
                    m = split(tmp, btok, /[[:space:],]+/)
                    tgt_hex = norm_hex(btok[m])
                    if (tgt_hex in addr_to_idx) {
                        jmp_tgt[k] = addr_to_idx[tgt_hex]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                } else {
                    m = split(rest, btok, /[[:space:],]+/)
                    tgt_lbl = btok[m]
                    if (tgt_lbl ~ /^\./) {
                        idx = lbl_to_idx[insn_file[k] SUBSEP tgt_lbl] + 0
                        if (idx > 0) jmp_tgt[k] = idx
                        else kind[k] = "UNRESOLVED"
                    } else if (tgt_lbl in sym_first_idx) {
                        jmp_tgt[k] = sym_first_idx[tgt_lbl]
                    } else {
                        kind[k] = "UNRESOLVED"
                    }
                }
                continue
            }
        }
    }

    function req_fn(fn) {
        if (!(fn in sym_first_idx)) {
            printf("FAIL [arm64-dit:%s] missing required function %s\n", label, fn) > "/dev/stderr"
            err++
            return 0
        }
        return 1
    }

    # Pathwise CFG analysis of sfj_arm_dit_enter:
    # proves MRS/MSR/ISB ordering, trailing ISB after every MSR DIT, and dynamically
    # computes enter_isb_min (normal acquired path ISB count) from actual instructions.
    function verify_dit_enter(    entry, head, tail, q, vis, st, parts, idx, smrs, smsr, sisb, srb, icnt,
                                  nsmrs, nsmsr, nsisb, nsrb, nicnt, nxt, succs, sn, s, key) {
        enter_isb_min = 999
        enter_isb_max = 0
        enter_ok_paths = 0
        entry = sym_first_idx["sfj_arm_dit_enter"]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0
        q[1] = st; vis[st] = 1
        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; smrs = parts[2] + 0; smsr = parts[3] + 0
            sisb = parts[4] + 0; srb = parts[5] + 0; icnt = parts[6] + 0

            nsmrs = smrs; nsmsr = smsr; nsisb = sisb; nsrb = srb; nicnt = icnt
            if (is_mrs_dit[idx]) {
                if (nsmsr && nsisb) nsrb = 1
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
            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                if (call_tgt[idx] == "sfj_arm_dit_is_active" && nsmsr && nsisb) {
                    nsrb = 1
                }
            }
            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter has unanalyzable CFG edge at %s (%s)\n",
                       label, insn_addr[idx], insn_raw[idx]) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue
            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                if (nsmsr && !nsisb) {
                    printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter exits without ISB after MSR DIT\n", label) > "/dev/stderr"
                    err++
                }
                if (nsmrs && nsmsr && nsisb && nsrb) {
                    enter_ok_paths++
                    if (nicnt < enter_isb_min) enter_isb_min = nicnt
                    if (nicnt > enter_isb_max) enter_isb_max = nicnt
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
                key = nxt SUBSEP nsmrs SUBSEP nsmsr SUBSEP nsisb SUBSEP nsrb SUBSEP nicnt
                if (!(key in vis)) {
                    vis[key] = 1
                    q[++tail] = key
                }
            }
        }
        if (enter_ok_paths < 1 || enter_isb_min >= 999 || enter_isb_min < 1) {
            printf("FAIL [arm64-dit:%s] sfj_arm_dit_enter lacks valid MRS->MSR->ISB->readback acquire path (ok_paths=%d min_isb=%d)\n",
                   label, enter_ok_paths, enter_isb_min) > "/dev/stderr"
            err++
            enter_isb_min = 0
        }
    }

    # Pathwise CFG analysis of sfj_arm_dit_leave:
    # proves trailing ISB after every MSR DIT and dynamically computes leave_isb_min.
    function verify_dit_leave(    entry, head, tail, q, vis, st, parts, idx, smsr, sisb, icnt,
                                  nsmsr, nsisb, nicnt, nxt, succs, sn, s, key) {
        leave_isb_min = 999
        leave_isb_max = 0
        leave_ok_paths = 0
        entry = sym_first_idx["sfj_arm_dit_leave"]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0
        q[1] = st; vis[st] = 1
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
                if (nsmsr && nsisb) {
                    leave_ok_paths++
                    if (nicnt < leave_isb_min) leave_isb_min = nicnt
                    if (nicnt > leave_isb_max) leave_isb_max = nicnt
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
                key = nxt SUBSEP nsmsr SUBSEP nsisb SUBSEP nicnt
                if (!(key in vis)) {
                    vis[key] = 1
                    q[++tail] = key
                }
            }
        }
        if (leave_ok_paths < 1 || leave_isb_min >= 999 || leave_isb_min < 1) {
            printf("FAIL [arm64-dit:%s] sfj_arm_dit_leave lacks valid MSR->ISB restore path\n", label) > "/dev/stderr"
            err++
            leave_isb_min = 0
        }
    }

    # Pathwise reachability check on inner *_in_dit helpers: 0 DIT calls, 0 MSR DIT, 0 ISBs.
    function verify_in_dit_leaf(fn,    entry, head, tail, q, vis, idx, succs, sn, s, nxt,
                                enters, leaves, msrs, isbs) {
        entry = sym_first_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        q[1] = entry; vis[entry] = 1
        enters = 0; leaves = 0; msrs = 0; isbs = 0
        while (head <= tail) {
            idx = q[head++]
            if (is_msr_dit[idx]) msrs++
            if (is_isb[idx]) isbs++
            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                if (call_tgt[idx] == "sfj_arm_dit_enter") enters++
                if (call_tgt[idx] == "sfj_arm_dit_leave") leaves++
            }
            if (kind[idx] == "ABORT" || kind[idx] == "RET" || kind[idx] == "TAILCALL") continue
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
                if (nxt > 0 && !(nxt in vis)) {
                    vis[nxt] = 1
                    q[++tail] = nxt
                }
            }
        }
        in_dit_isb[fn] = isbs + enters * enter_isb_min + leaves * leave_isb_min
        if (enters != 0 || leaves != 0 || msrs != 0 || isbs != 0) {
            printf("FAIL [arm64-dit:%s] nested DIT transition inside %s (enter=%d leave=%d msr=%d isb=%d)\n",
                   label, fn, enters, leaves, msrs, isbs) > "/dev/stderr"
            err++
        }
    }

    # Full Pathwise CFG Verification of Outer Vault Bridge Entrypoint:
    # Proves:
    #   (a) DIT enter + bit-24 readback strictly dominate every secret *_in_dit call on ALL paths
    #   (b) sfj_arm_dit_leave executes on EVERY acquired-guard exit (including every error exit!)
    #   (c) post-secret bit-24 readback executes before sfj_arm_dit_leave on every secret path
    #   (d) dynamic ISB count per signing path is computed strictly from actual CFG disassembly
    function verify_outer_bridge_cfg(fn, k1_in_dit, p256_in_dit, k1_outer, p256_outer,
                                     entry, head, tail, q, vis, st, parts, idx,
                                     g, rbb, sec, rba, pisb,
                                     ng, nrbb, nsec, nrba, npisb, tgt,
                                     succs, sn, s, nxt, key,
                                     seen_k1, seen_p256, secret_exits, early_restore_exits,
                                     min_isb, max_isb, leaked_reported, dom_reported, post_rb_reported) {
        entry = sym_first_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0 SUBSEP 0
        q[1] = st; vis[st] = 1
        seen_k1 = 0; seen_p256 = 0
        secret_exits = 0; early_restore_exits = 0
        min_isb = 999; max_isb = 0
        leaked_reported = 0; dom_reported = 0; post_rb_reported = 0

        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; g = parts[2] + 0; rbb = parts[3] + 0
            sec = parts[4] + 0; rba = parts[5] + 0; pisb = parts[6] + 0

            ng = g; nrbb = rbb; nsec = sec; nrba = rba; npisb = pisb
            if (is_isb[idx] && npisb < 16) npisb++

            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] %s has unanalyzable CFG edge at %s (%s)\n",
                       label, fn, insn_sym[idx], insn_raw[idx]) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue

            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                tgt = call_tgt[idx]
                if (tgt == "sfj_arm_dit_enter") {
                    if (ng != 0) {
                        printf("FAIL [arm64-dit:%s] %s re-enters DIT on path where guard=%d\n", label, fn, ng) > "/dev/stderr"
                        err++
                    }
                    ng = 1; nrbb = 0; nsec = 0; nrba = 0
                    npisb += enter_isb_min
                    if (npisb > 16) npisb = 16
                } else if (tgt == "sfj_arm_dit_is_active") {
                    if (ng == 1 && nsec == 0) nrbb = 1
                    else if (ng == 1 && nsec == 1) nrba = 1
                } else if (tgt == k1_in_dit || tgt == p256_in_dit) {
                    if (ng != 1 || nrbb != 1) {
                        if (!dom_reported) {
                            printf("FAIL [arm64-dit:%s] %s reaches secret kernel %s without dominating DIT enter+readback (guard=%d rb_before=%d)\n",
                                   label, fn, tgt, ng, nrbb) > "/dev/stderr"
                            dom_reported = 1
                        }
                        err++
                    }
                    if (tgt == k1_in_dit) seen_k1 = 1
                    if (tgt == p256_in_dit) seen_p256 = 1
                    nsec = 1; nrba = 0
                    npisb += (tgt in in_dit_isb ? in_dit_isb[tgt] : 0)
                    if (npisb > 16) npisb = 16
                } else if (tgt == k1_outer || tgt == p256_outer) {
                    printf("FAIL [arm64-dit:%s] %s calls nested DIT-wrapped kernel %s on reachable path\n",
                           label, fn, tgt) > "/dev/stderr"
                    err++
                    nsec = 1
                    npisb += enter_isb_min + leave_isb_min
                    if (npisb > 16) npisb = 16
                } else if (tgt == "sfj_arm_dit_leave") {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] %s calls sfj_arm_dit_leave without active acquired DIT guard (guard=%d)\n",
                               label, fn, ng) > "/dev/stderr"
                        err++
                    }
                    if (nsec == 1 && nrba != 1) {
                        if (!post_rb_reported) {
                            printf("FAIL [arm64-dit:%s] %s leaves DIT after secret call without post-secret bit-24 readback\n",
                                   label, fn) > "/dev/stderr"
                            post_rb_reported = 1
                        }
                        err++
                    }
                    ng = 2
                    npisb += leave_isb_min
                    if (npisb > 16) npisb = 16
                }
            }

            if (kind[idx] == "RET" || kind[idx] == "TAILCALL") {
                if (ng == 1) {
                    if (!leaked_reported) {
                        printf("FAIL [arm64-dit:%s] %s exits at %s (%s) with acquired DIT guard NOT restored by sfj_arm_dit_leave (secret_done=%d)\n",
                               label, fn, insn_sym[idx], insn_raw[idx], nsec) > "/dev/stderr"
                        leaked_reported = 1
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
                key = nxt SUBSEP ng SUBSEP nrbb SUBSEP nsec SUBSEP nrba SUBSEP npisb
                if (!(key in vis)) {
                    vis[key] = 1
                    q[++tail] = key
                }
            }
        }

        if (!seen_k1 || !seen_p256) {
            printf("FAIL [arm64-dit:%s] %s CFG missing reachable *_in_dit secret call (k1=%d p256=%d)\n",
                   label, fn, seen_k1, seen_p256) > "/dev/stderr"
            err++
        }
        if (secret_exits < 1 || min_isb >= 999) {
            printf("FAIL [arm64-dit:%s] %s CFG has no complete enter->readback->secret->readback->leave->ret path\n",
                   label, fn) > "/dev/stderr"
            err++
        } else {
            bridge_isb_min[fn] = min_isb
            bridge_isb_max[fn] = max_isb
            if (min_isb != max_isb || max_isb != (enter_isb_min + leave_isb_min)) {
                printf("FAIL [arm64-dit:%s] %s dynamic ISB per path inconsistent (min=%d max=%d want=%d)\n",
                       label, fn, min_isb, max_isb, enter_isb_min + leave_isb_min) > "/dev/stderr"
                err++
            }
        }
    }

    # Pathwise CFG verification of standalone leaf wrappers (*_ct_arm):
    # every path to *_in_dit is dominated by sfj_arm_dit_enter and every acquired exit leaves.
    function verify_standalone_wrapper_cfg(fn, inner,
                                           entry, head, tail, q, vis, st, parts, idx,
                                           g, done, ng, ndone, tgt, succs, sn, s, nxt, key, seen_inner) {
        entry = sym_first_idx[fn]
        delete q; delete vis
        head = 1; tail = 1
        st = entry SUBSEP 0 SUBSEP 0
        q[1] = st; vis[st] = 1
        seen_inner = 0
        while (head <= tail) {
            st = q[head++]
            split(st, parts, SUBSEP)
            idx = parts[1] + 0; g = parts[2] + 0; done = parts[3] + 0
            ng = g; ndone = done
            if (kind[idx] == "UNRESOLVED" || kind[idx] == "INDIRECT_BR" || kind[idx] == "INDIRECT_CALL") {
                printf("FAIL [arm64-dit:%s] standalone wrapper %s has unanalyzable CFG edge\n", label, fn) > "/dev/stderr"
                err++
                continue
            }
            if (kind[idx] == "ABORT") continue
            if (kind[idx] == "CALL" || kind[idx] == "TAILCALL") {
                tgt = call_tgt[idx]
                if (tgt == "sfj_arm_dit_enter") {
                    if (ng != 0) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s double-enters DIT\n", label, fn) > "/dev/stderr"
                        err++
                    }
                    ng = 1
                } else if (tgt == inner) {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s calls %s without dominating sfj_arm_dit_enter\n",
                               label, fn, inner) > "/dev/stderr"
                        err++
                    }
                    seen_inner = 1
                    ndone = 1
                } else if (tgt == "sfj_arm_dit_leave") {
                    if (ng != 1) {
                        printf("FAIL [arm64-dit:%s] standalone wrapper %s leaves DIT without active guard\n", label, fn) > "/dev/stderr"
                        err++
                    }
                    ng = 2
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
                key = nxt SUBSEP ng SUBSEP ndone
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

        # 1. Dispatch DIT primitives (CFG + instruction verification + dynamic ISB counts)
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

        # 2. Inner *_in_dit helpers: ZERO reachable DIT transitions, ZERO DIT MSRs, ZERO ISBs
        split("sfj_k1_sign_core_ct_arm_in_dit sfj_k1_scalar_mul_base_ct_arm_in_dit sfj_p256_sign_core_ct_arm_in_dit sfj_p256_scalar_mul_base_ct_arm_in_dit", in_dit_fns, " ")
        for (i = 1; i <= 4; i++) {
            fn = in_dit_fns[i]
            if (req_fn(fn)) {
                verify_in_dit_leaf(fn)
            }
        }

        # 3. Outer vault signing & scalar-mul frames: pathwise CFG verification
        if (req_fn("sfj_vault_sign_core_ct")) {
            verify_outer_bridge_cfg("sfj_vault_sign_core_ct",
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

        # 4. Standalone public leaf wrappers: pathwise CFG guard around *_in_dit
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
        printf("PASS [ARM64 single-outer DIT pathwise-CFG:%s] cfg_readback_dominates_secret=true cfg_all_acquired_exits_restore=true inner_dit_ops=0 standalone_leaves_guarded=4/4 enter_isb=%d leave_isb=%d total_isb_per_sign=%d total_isb_per_mul=%d\n",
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

        # Negative Control 3: outer bridge omits pre-secret readback while keeping >=2 post-secret readbacks
        # (defeats naive static call-count checks; caught strictly by pathwise CFG dominance)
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

        # Negative Control 5 (R1-19): outer bridge omits sfj_arm_dit_leave ONLY on the !dit_before error exit
        # (happy path STILL calls sfj_arm_dit_leave; defeats static counts, caught by pathwise CFG!)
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

        # Negative Control 6 (R1-19): outer bridge omits sfj_arm_dit_leave ONLY on the !dit_after error exit
        # (returns early inside `if (!dit_after)` while normal path still calls sfj_arm_dit_leave)
        local neg6_c="${neg_dir}/neg6_omit_post_error_exit_restore_${cc_name}.c"
        local neg6_s="${neg_dir}/neg6_omit_post_error_exit_restore_${cc_name}.s"
        awk '
        /if \(!dit_after\)/ { in_post = 1 }
        in_post && /ret = SFJ_ERROR;/ {
            print "        return SFJ_ERROR; /* R1-19 neg control: leaked DIT on !dit_after error exit */"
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
    done

    # Linked-ELF Negative Control (R1-19): link Neg 5 (omitted error-exit restore) into a real ARM64 ELF
    # and verify `audit_dit_linked` rejects the final linked binary!
    local driver_c="${neg_dir}/neg5_driver.c"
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
    uint64_t r[4]={0}, s[4]={0}, rs[8]={0}, d[4]={1,0,0,0}, k[4]={2,0,0,0}, z[4]={3,0,0,0};
    int32_t rc = sfj_vault_sign_core_ct(SFJ_K1_ECDSA, r, s, d, k, z);
    rc += sfj_vault_scalar_mul_base_ct(SFJ_P256_ECDSA, r, s, k);
    rc += (int32_t)sfj_k1_sign_core_ct_arm(rs, d, k, z, sfj_k1_ct_comb_table);
    rc += (int32_t)sfj_k1_scalar_mul_base_ct_arm(rs, k, sfj_k1_ct_comb_table);
    rc += sfj_p256_sign_core_ct_arm(r, s, k, d, z);
    sfj_p256_scalar_mul_base_ct_arm(r, s, k);
    return (rc == 9999) ? 1 : 0;
}
EOF
    local neg5_elf="${neg_dir}/neg5_linked_omit_err_restore"
    local pos_elf="${neg_dir}/pos_linked_clean"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$dispatch_c" -o "${neg_dir}/d.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "$bridge_c" -o "${neg_dir}/b_pos.o"
    # shellcheck disable=SC2086
    "$clang_bin" $cflags_common -c "${neg_dir}/neg5_omit_error_exit_restore_clang.c" -o "${neg_dir}/b_neg5.o"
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

    # Positive linked ELF must pass first
    audit_dit_linked "$pos_elf" >/dev/null
    # Mutated linked ELF omitting DIT restore on !dit_before error exit MUST fail with exit 1
    local lrc=0
    ( audit_dit_linked "$neg5_elf" ) >/dev/null 2>&1 || lrc=$?
    [ "$lrc" -eq 1 ] || fail "DIT linked-ELF neg-control (omitted error-exit restore) did not fail with exit 1 (rc=$lrc)"

    rm -rf "${neg_dir:?}"
    echo "PASS [ARM64 DIT pathwise-CFG negative controls] 6/6 defects x2 compilers + linked-ELF omitted-error-exit-restore control rejected exit 1"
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
