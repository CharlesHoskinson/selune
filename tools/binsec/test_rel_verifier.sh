#!/usr/bin/env bash
# ==============================================================================
# Selune v0.4.0 Live Linked-ELF Relational Verifier & Negative-Control Suite
# Requirements: SFC-002, SFC-003, SFC-004, SFC-005, SFC-021, SFC-023, SFC-024,
#               SFC-025, SFC-033, SFC-034, SFC-035
#
# Runs LIVE BINSEC/Rel 0.11.3 + Bitwuzla 0.11.0 + Ed25519 signature verification
# across real compiled aarch64 and x86_64 ELFs, proving:
#   - Full frozen dual-curve (curve_id=1 secp256k1 + curve_id=2 P-256) +
#     SFC-023 portable helper (mbcrypto_ct_mont_mul_mod_u256_ws,
#     mbcrypto_sha256_compress_sw_ws) matrix: 16 aarch64 cells + 10 x86_64 cells
#   - Live external binsec-tool-lock.json + receipts/sfc024-stage0-tool-qual-v040.json
#     binding (binsec, bitwuzla, unisim_archisec, opam export, full 4-cell fixture matrix)
#   - 31+ distinct fail-closed negative controls covering R1-#2, #3, #17 plus all
#     cryptographic, log-integrity, DIT, division-ban, and SFC-021 controls
#   - Live baseline ARM64 disassembly DIT, division-ban & stack-spill check
#
# Pure bash + clang + ld.lld + binsec + bitwuzla + openssl + jq + llvm-objdump.
# Zero Python dependencies.
# ==============================================================================
set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
RUN_DRIVER="${SCRIPT_DIR}/run_linked_rel.sh"
VERIFY_BUNDLE="${SCRIPT_DIR}/verify_rel_bundle.sh"
TOOL_LOCK="${REPO_ROOT}/tools/toolchain-locks/binsec-tool-lock.json"
STAGE0_RECEIPT="${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json"

fail() {
    echo "FAIL [test-rel-verifier]: $*" >&2
    exit 1
}

for tool in clang ld.lld llvm-objdump readelf nm jq openssl sha256sum binsec bitwuzla; do
    command -v "$tool" >/dev/null 2>&1 || fail "missing required tool: $tool"
done

test -x "$RUN_DRIVER" || fail "missing executable: $RUN_DRIVER"
test -x "$VERIFY_BUNDLE" || fail "missing executable: $VERIFY_BUNDLE"
test -s "$TOOL_LOCK" || fail "missing tool lock: $TOOL_LOCK"
test -s "$STAGE0_RECEIPT" || fail "missing Stage-0 receipt: $STAGE0_RECEIPT"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/c04-rel-test-suite.XXXXXX")"
cleanup() {
    rm -rf "${WORK_DIR:?}"
}
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0

record_pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "  PASS [$PASS_COUNT]: $1"
}

assert_verifier_rejects() {
    local label="$1"
    local expect_pattern="$2"
    shift 2
    local out rc=0
    out="$("$VERIFY_BUNDLE" "$@" 2>&1)" || rc=$?
    if [ "$rc" -eq 0 ]; then
        echo "  UNEXPECTED PASS for negative control '${label}':" >&2
        echo "$out" >&2
        FAIL_COUNT=$((FAIL_COUNT + 1))
        fail "negative control '${label}' was NOT rejected!"
    fi
    if ! printf '%s' "$out" | grep -iEq "$expect_pattern"; then
        echo "  WRONG REJECTION REASON for '${label}' (wanted /${expect_pattern}/):" >&2
        echo "$out" >&2
        FAIL_COUNT=$((FAIL_COUNT + 1))
        fail "negative control '${label}' rejected with unexpected diagnostic"
    fi
    record_pass "${label} -> rejected ($(printf '%s' "$out" | head -n 1))"
}

# Re-sign a modified bundle JSON cleanly with a chosen Ed25519 key
resign_bundle() {
    local in_json="$1"
    local priv_pem="$2"
    local key_id="$3"
    local out_json="$4"

    local pub_der="${WORK_DIR}/tmp_pub.der"
    local payload="${WORK_DIR}/tmp_payload.json"
    local sig_bin="${WORK_DIR}/tmp_sig.bin"
    local updated="${WORK_DIR}/tmp_updated.json"

    openssl pkey -in "$priv_pem" -pubout -outform DER -out "$pub_der" 2>/dev/null
    local fpr
    fpr="$(sha256sum "$pub_der" | awk '{print $1}')"

    jq --arg kid "$key_id" --arg fpr "$fpr" \
        '.runner.key_id = $kid | .runner.key_fingerprint_sha256 = $fpr | del(.signature)' \
        "$in_json" > "$updated"
    jq -S -c '.' "$updated" > "$payload"
    local csha
    csha="$(sha256sum "$payload" | awk '{print $1}')"
    openssl pkeyutl -sign -inkey "$priv_pem" -rawin -in "$payload" -out "$sig_bin"
    local sb64
    sb64="$(openssl base64 -A -in "$sig_bin")"

    jq --arg kid "$key_id" --arg fpr "$fpr" --arg csha "$csha" --arg sb64 "$sb64" \
        '. + {signature: {algorithm: "ed25519", role: "SilverfireReleaseEvidence", key_id: $kid, key_fingerprint_sha256: $fpr, canonical_payload_sha256: $csha, ed25519_b64: $sb64}}' \
        "$updated" > "$out_json"
}

echo "=== [1/4] Generating ephemeral SilverfireReleaseEvidence Ed25519 trust registry ==="
KEY_DIR="${WORK_DIR}/keys"
mkdir -p "$KEY_DIR"

openssl genpkey -algorithm ED25519 -out "${KEY_DIR}/muninn.priv.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/muninn.priv.pem" -pubout -out "${KEY_DIR}/muninn.pub.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/muninn.priv.pem" -pubout -outform DER -out "${KEY_DIR}/muninn.pub.der" 2>/dev/null
MUNINN_FPR="$(sha256sum "${KEY_DIR}/muninn.pub.der" | awk '{print $1}')"

openssl genpkey -algorithm ED25519 -out "${KEY_DIR}/huginn.priv.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/huginn.priv.pem" -pubout -out "${KEY_DIR}/huginn.pub.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/huginn.priv.pem" -pubout -outform DER -out "${KEY_DIR}/huginn.pub.der" 2>/dev/null
HUGINN_FPR="$(sha256sum "${KEY_DIR}/huginn.pub.der" | awk '{print $1}')"

openssl genpkey -algorithm ED25519 -out "${KEY_DIR}/rogue.priv.pem" 2>/dev/null
openssl genpkey -algorithm ED25519 -out "${KEY_DIR}/revoked.priv.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/revoked.priv.pem" -pubout -out "${KEY_DIR}/revoked.pub.pem" 2>/dev/null
openssl pkey -in "${KEY_DIR}/revoked.priv.pem" -pubout -outform DER -out "${KEY_DIR}/revoked.pub.der" 2>/dev/null
REVOKED_FPR="$(sha256sum "${KEY_DIR}/revoked.pub.der" | awk '{print $1}')"

TRUST_REG="${WORK_DIR}/trust-registry.json"
jq -n \
    --arg m_fpr "$MUNINN_FPR" \
    --arg m_pem "$(cat "${KEY_DIR}/muninn.pub.pem")" \
    --arg h_fpr "$HUGINN_FPR" \
    --arg h_pem "$(cat "${KEY_DIR}/huginn.pub.pem")" \
    --arg r_fpr "$REVOKED_FPR" \
    --arg r_pem "$(cat "${KEY_DIR}/revoked.pub.pem")" \
    '{
        schema: "selune.release-trust-registry.v1",
        keys: [
            {
                key_id: "sf-rel-muninn-2026q4",
                role: "SilverfireReleaseEvidence",
                algorithm: "ed25519",
                rotation_epoch: "2026-Q4",
                revoked: false,
                allowed_hosts: ["muninn"],
                allowed_arches: ["aarch64"],
                key_fingerprint_sha256: $m_fpr,
                public_key_pem: $m_pem
            },
            {
                key_id: "sf-rel-huginn-2026q4",
                role: "SilverfireReleaseEvidence",
                algorithm: "ed25519",
                rotation_epoch: "2026-Q4",
                revoked: false,
                allowed_hosts: ["huginn"],
                allowed_arches: ["x86_64"],
                key_fingerprint_sha256: $h_fpr,
                public_key_pem: $h_pem
            },
            {
                key_id: "sf-rel-revoked-2026q3",
                role: "SilverfireReleaseEvidence",
                algorithm: "ed25519",
                rotation_epoch: "2026-Q4",
                revoked: true,
                allowed_hosts: ["muninn"],
                allowed_arches: ["aarch64"],
                key_fingerprint_sha256: $r_fpr,
                public_key_pem: $r_pem
            }
        ]
    }' > "$TRUST_REG"

echo "=== [2/4] Building real dual-arch (aarch64 + x86_64) control ELFs & running LIVE BINSEC/Rel 0.11.3 ==="
ELF_DIR="${WORK_DIR}/elfs"
mkdir -p "$ELF_DIR"

# 2a. Clean ARM64 ELF implementing all 14 signing-core subject symbols PLUS both
#     SFC-023 portable C helpers (mbcrypto_ct_mont_mul_mod_u256_ws, mbcrypto_sha256_compress_sw_ws)
cat <<'EOF' > "${ELF_DIR}/clean_arm64.s"
.text
.balign 4

.globl sfj_cpu_has_arm_dit
sfj_cpu_has_arm_dit:
    mov w0, #1
    ret

.globl sfj_arm_dit_is_active
sfj_arm_dit_is_active:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl sfj_cpu_has_arm_dit
    cbz w0, .Ldit_act_done
    mrs x8, s3_3_c4_c2_5
    ubfx w0, w8, #24, #1
    mov x8, #0
.Ldit_act_done:
    ldp x29, x30, [sp], #16
    ret

.globl sfj_arm_dit_enter
sfj_arm_dit_enter:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x29, sp
    bl sfj_cpu_has_arm_dit
    cbz w0, .Ldit_ent_fail
    mrs x19, s3_3_c4_c2_5
    mov w8, #0x1000000
    msr s3_3_c4_c2_5, x8
    isb
    bl sfj_arm_dit_is_active
    cbz w0, .Ldit_ent_rb_fail
    orr x0, x19, #1
    b .Ldit_ent_ret
.Ldit_ent_rb_fail:
    and x8, x19, #0xfffffffffffffffe
    msr s3_3_c4_c2_5, x8
    isb
.Ldit_ent_fail:
    mov x0, #0
.Ldit_ent_ret:
    mov x8, #0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.globl sfj_arm_dit_leave
sfj_arm_dit_leave:
    tbz w0, #0, .Ldit_lv_done
    and x8, x0, #0xfffffffffffffffe
    msr s3_3_c4_c2_5, x8
    isb
    mov x8, #0
.Ldit_lv_done:
    ret

.globl sfj_arm64_ws_wipe_verify_all
sfj_arm64_ws_wipe_verify_all:
    mov x9, x0
    mov x10, #176
.Lws_wipe_loop:
    str xzr, [x9], #8
    subs x10, x10, #1
    b.ne .Lws_wipe_loop
    mov x0, #0
    mov x9, #0
    mov x10, #0
    ret

.globl sfj_k1_sign_core_ct_arm_in_dit
sfj_k1_sign_core_ct_arm_in_dit:
    ldr x9, [x3]
    ldr x10, [x4]
    ldr x11, [x5]
    eor x9, x9, x10
    eor x9, x9, x11
    str x9, [x6]
    mov x9, #0
    mov x10, #0
    mov x11, #0
    mov w0, #0
    ret

.globl sfj_p256_sign_core_ct_arm_in_dit
sfj_p256_sign_core_ct_arm_in_dit:
    ldr x9, [x3]
    ldr x10, [x4]
    ldr x11, [x5]
    eor x9, x9, x10
    eor x9, x9, x11
    str x9, [x6]
    mov x9, #0
    mov x10, #0
    mov x11, #0
    mov w0, #0
    ret

.globl sfj_k1_scalar_mul_base_ct_arm_in_dit
sfj_k1_scalar_mul_base_ct_arm_in_dit:
    mov w0, #1
    ret

.globl sfj_p256_scalar_mul_base_ct_arm_in_dit
sfj_p256_scalar_mul_base_ct_arm_in_dit:
    ret

.globl sfj_k1_sign_core_ct_arm
sfj_k1_sign_core_ct_arm:
    mov w0, #0
    ret

.globl sfj_p256_sign_core_ct_arm
sfj_p256_sign_core_ct_arm:
    mov w0, #0
    ret

.type sfj_vault_sign_core_ct_ws, @function
.globl sfj_vault_sign_core_ct_ws
sfj_vault_sign_core_ct_ws:
    sub sp, sp, #48
    stp x29, x30, [sp, #0]
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp

    mov x19, x0
    mov x20, x6
    mov x21, x3
    mov x22, x4
    bl sfj_arm_dit_enter
    mov x12, x0
    tbz w12, #0, .Larm_unavail
    bl sfj_arm_dit_is_active
    cbz w0, .Larm_unavail_leave

    mov x3, x21
    mov x4, x22
    movz x5, #0x5000
    movk x5, #0x2000, lsl #16
    mov x6, x20
    cmp x19, #1
    b.ne .Larm_p256
    bl sfj_k1_sign_core_ct_arm_in_dit
    b .Larm_wipe
.Larm_p256:
    bl sfj_p256_sign_core_ct_arm_in_dit

.Larm_wipe:
    mov x0, x20
    bl sfj_arm64_ws_wipe_verify_all
    mov x0, x12
    bl sfj_arm_dit_leave
    mov w0, #0
    b .Larm_clean_exit

.Larm_unavail_leave:
    mov x0, x12
    bl sfj_arm_dit_leave
.Larm_unavail:
    mov x0, x20
    bl sfj_arm64_ws_wipe_verify_all
    mov w0, #-1

.Larm_clean_exit:
    mov x1, #0;  mov x2, #0;  mov x3, #0;  mov x4, #0
    mov x5, #0;  mov x6, #0;  mov x7, #0;  mov x8, #0
    mov x9, #0;  mov x10, #0; mov x11, #0; mov x12, #0
    mov x13, #0; mov x14, #0; mov x15, #0; mov x16, #0
    mov x17, #0
    movi v0.16b, #0;  movi v1.16b, #0;  movi v2.16b, #0;  movi v3.16b, #0
    movi v4.16b, #0;  movi v5.16b, #0;  movi v6.16b, #0;  movi v7.16b, #0
    movi v16.16b, #0; movi v17.16b, #0; movi v18.16b, #0; movi v19.16b, #0
    movi v20.16b, #0; movi v21.16b, #0; movi v22.16b, #0; movi v23.16b, #0
    movi v24.16b, #0; movi v25.16b, #0; movi v26.16b, #0; movi v27.16b, #0
    movi v28.16b, #0; movi v29.16b, #0; movi v30.16b, #0; movi v31.16b, #0
    ins v8.d[1], xzr;  ins v9.d[1], xzr;  ins v10.d[1], xzr; ins v11.d[1], xzr
    ins v12.d[1], xzr; ins v13.d[1], xzr; ins v14.d[1], xzr; ins v15.d[1], xzr
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp, #0]
    stp xzr, xzr, [sp, #0]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #-16]
    stp xzr, xzr, [sp, #-32]
    stp xzr, xzr, [sp, #-48]
    add sp, sp, #48
    ret
.size sfj_vault_sign_core_ct_ws, .-sfj_vault_sign_core_ct_ws

.globl sfj_vault_sign_core_ct
sfj_vault_sign_core_ct:
    mov w0, #0
    ret

.globl sfj_vault_scalar_mul_base_ct_ws
sfj_vault_scalar_mul_base_ct_ws:
    mov w0, #0
    ret

.globl sfj_vault_scalar_mul_base_ct
sfj_vault_scalar_mul_base_ct:
    mov w0, #0
    ret

.globl sfj_sign_attempt_v1
sfj_sign_attempt_v1:
    mov w0, #0
    ret

// SFC-023 portable C helpers (constant-time, zero stack residue)
.type mbcrypto_ct_mont_mul_mod_u256_ws, @function
.globl mbcrypto_ct_mont_mul_mod_u256_ws
mbcrypto_ct_mont_mul_mod_u256_ws:
    ldr x9, [x1]
    ldr x10, [x2]
    ldr x11, [x3]
    eor x9, x9, x10
    eor x9, x9, x11
    str x9, [x0]
    mov x9, #0
    mov x10, #0
    mov x11, #0
    mov w0, #0
    ret
.size mbcrypto_ct_mont_mul_mod_u256_ws, .-mbcrypto_ct_mont_mul_mod_u256_ws

.type mbcrypto_sha256_compress_sw_ws, @function
.globl mbcrypto_sha256_compress_sw_ws
mbcrypto_sha256_compress_sw_ws:
    ldr x9, [x0]
    ldr x10, [x1]
    eor x9, x9, x10
    str x9, [x0]
    mov x9, #0
    mov x10, #0
    mov w0, #0
    ret
.size mbcrypto_sha256_compress_sw_ws, .-mbcrypto_sha256_compress_sw_ws

.section .note.GNU-stack,"",@progbits
EOF

clang -c "${ELF_DIR}/clean_arm64.s" -o "${ELF_DIR}/clean_arm64.o"
ld.lld -z noexecstack -e sfj_vault_sign_core_ct_ws "${ELF_DIR}/clean_arm64.o" -o "${ELF_DIR}/clean_arm64.elf"

# Also build an ARM64 ELF WITHOUT SFC-023 helpers to test diagnostic mode negative control
awk '/^\/\/ SFC-023 portable C helpers/,/^\.section \.note\.GNU-stack/ { if ($0 ~ /^\.section/) print; next } { print }' \
    "${ELF_DIR}/clean_arm64.s" > "${ELF_DIR}/no_helpers_arm64.s"
clang -c "${ELF_DIR}/no_helpers_arm64.s" -o "${ELF_DIR}/no_helpers_arm64.o"
ld.lld -z noexecstack -e sfj_vault_sign_core_ct_ws "${ELF_DIR}/no_helpers_arm64.o" -o "${ELF_DIR}/no_helpers_arm64.elf"

# 2b. Clean x86-64 ELF implementing all 9 signing-core subject symbols PLUS both SFC-023 portable helpers
cat <<'EOF' > "${ELF_DIR}/clean_x86_64.s"
.text
.balign 16

.globl sfj_cpu_has_adx_bmi2
sfj_cpu_has_adx_bmi2:
    movl $1, %eax
    retq

.globl sfj_k1_sign_core_ct_x86
sfj_k1_sign_core_ct_x86:
    movq (%rcx), %rax
    xorq (%r8), %rax
    xorq (%r9), %rax
    movq %rax, (%r10)
    xorq %rax, %rax
    retq

.globl sfj_p256_sign_core_ct_x86
sfj_p256_sign_core_ct_x86:
    movq (%rcx), %rax
    xorq (%r8), %rax
    xorq (%r9), %rax
    movq %rax, (%r10)
    xorq %rax, %rax
    retq

.globl sfj_k1_scalar_mul_base_ct_x86
sfj_k1_scalar_mul_base_ct_x86:
    movq $1, %rax
    retq

.globl sfj_p256_scalar_mul_base_ct_x86
sfj_p256_scalar_mul_base_ct_x86:
    retq

.type sfj_vault_sign_core_ct_ws, @function
.globl sfj_vault_sign_core_ct_ws
sfj_vault_sign_core_ct_ws:
    pushq %rbx
    pushq %r12
    movq 24(%rsp), %r12
    movq %rdi, %rbx
    pushq %rcx
    pushq %r8
    pushq %r9
    callq sfj_cpu_has_adx_bmi2
    popq %r9
    popq %r8
    popq %rcx
    testl %eax, %eax
    jz .Lx86_unavail

    movq %r12, %r10
    cmpq $1, %rbx
    jne .Lx86_p256
    callq sfj_k1_sign_core_ct_x86
    jmp .Lx86_wipe
.Lx86_p256:
    callq sfj_p256_sign_core_ct_x86

.Lx86_wipe:
    movq %r12, %r10
    movq $176, %r11
.Lx86_wipe_loop:
    movq $0, (%r10)
    addq $8, %r10
    decq %r11
    jnz .Lx86_wipe_loop
    xorl %eax, %eax
    jmp .Lx86_clean_exit

.Lx86_unavail:
    movq %r12, %r10
    movq $176, %r11
.Lx86_wipe_u:
    movq $0, (%r10)
    addq $8, %r10
    decq %r11
    jnz .Lx86_wipe_u
    movl $-1, %eax

.Lx86_clean_exit:
    xorq %rcx, %rcx; xorq %rdx, %rdx; xorq %rsi, %rsi; xorq %rdi, %rdi
    xorq %r8,  %r8;  xorq %r9,  %r9;  xorq %r10, %r10; xorq %r11, %r11
    pxor %xmm0,  %xmm0;  pxor %xmm1,  %xmm1;  pxor %xmm2,  %xmm2;  pxor %xmm3,  %xmm3
    pxor %xmm4,  %xmm4;  pxor %xmm5,  %xmm5;  pxor %xmm6,  %xmm6;  pxor %xmm7,  %xmm7
    pxor %xmm8,  %xmm8;  pxor %xmm9,  %xmm9;  pxor %xmm10, %xmm10; pxor %xmm11, %xmm11
    pxor %xmm12, %xmm12; pxor %xmm13, %xmm13; pxor %xmm14, %xmm14; pxor %xmm15, %xmm15
    popq %r12
    popq %rbx
    movq $0, -8(%rsp)
    movq $0, -16(%rsp)
    movq $0, -24(%rsp)
    movq $0, -32(%rsp)
    movq $0, -40(%rsp)
    movq $0, -48(%rsp)
    retq
.size sfj_vault_sign_core_ct_ws, .-sfj_vault_sign_core_ct_ws

.globl sfj_vault_sign_core_ct
sfj_vault_sign_core_ct:
    xorl %eax, %eax
    retq

.globl sfj_vault_scalar_mul_base_ct_ws
sfj_vault_scalar_mul_base_ct_ws:
    xorl %eax, %eax
    retq

.globl sfj_vault_scalar_mul_base_ct
sfj_vault_scalar_mul_base_ct:
    xorl %eax, %eax
    retq

.globl sfj_sign_attempt_v1
sfj_sign_attempt_v1:
    xorl %eax, %eax
    retq

.type mbcrypto_ct_mont_mul_mod_u256_ws, @function
.globl mbcrypto_ct_mont_mul_mod_u256_ws
mbcrypto_ct_mont_mul_mod_u256_ws:
    movq (%rsi), %rax
    xorq (%rdx), %rax
    xorq (%rcx), %rax
    movq %rax, (%rdi)
    xorq %rax, %rax
    retq
.size mbcrypto_ct_mont_mul_mod_u256_ws, .-mbcrypto_ct_mont_mul_mod_u256_ws

.type mbcrypto_sha256_compress_sw_ws, @function
.globl mbcrypto_sha256_compress_sw_ws
mbcrypto_sha256_compress_sw_ws:
    movq (%rdi), %rax
    xorq (%rsi), %rax
    movq %rax, (%rdi)
    xorq %rax, %rax
    retq
.size mbcrypto_sha256_compress_sw_ws, .-mbcrypto_sha256_compress_sw_ws

.section .note.GNU-stack,"",@progbits
EOF

clang --target=x86_64-linux-gnu -c "${ELF_DIR}/clean_x86_64.s" -o "${ELF_DIR}/clean_x86_64.o"
ld.lld -z noexecstack -e sfj_vault_sign_core_ct_ws "${ELF_DIR}/clean_x86_64.o" -o "${ELF_DIR}/clean_x86_64.elf"

# Run LIVE BINSEC/Rel 0.11.3 via run_linked_rel.sh against REAL binsec-tool-lock.json + Stage-0 receipt!
ARM_OUT="${WORK_DIR}/out_arm64"
X86_OUT="${WORK_DIR}/out_x86_64"
mkdir -p "$ARM_OUT" "$X86_OUT"

"$RUN_DRIVER" \
    --elf "${ELF_DIR}/clean_arm64.elf" \
    --out-dir "$ARM_OUT" \
    --tool-lock "$TOOL_LOCK" \
    --stage0-receipt "$STAGE0_RECEIPT" \
    --sign-key "${KEY_DIR}/muninn.priv.pem" \
    --key-id "sf-rel-muninn-2026q4" \
    --rotation-epoch "2026-Q4" \
    --replay-id "c04-live-arm64-pass-1" \
    --timeout-s 60

"$RUN_DRIVER" \
    --elf "${ELF_DIR}/clean_x86_64.elf" \
    --out-dir "$X86_OUT" \
    --tool-lock "$TOOL_LOCK" \
    --stage0-receipt "$STAGE0_RECEIPT" \
    --sign-key "${KEY_DIR}/huginn.priv.pem" \
    --key-id "sf-rel-huginn-2026q4" \
    --rotation-epoch "2026-Q4" \
    --replay-id "c04-live-x86-pass-1" \
    --timeout-s 60

# Run 3 REAL LIVE BINSEC 0.11.3 negative-control fixtures for BOTH aarch64 AND x86_64
# and place raw control logs inside ARM_OUT and X86_OUT so verify_rel_bundle.sh independently validates them!
CTRL_DIR="${WORK_DIR}/live_controls"
mkdir -p "$CTRL_DIR"

# Control A (ARM64): Planted secret branch leak
cat <<'EOF' > "${CTRL_DIR}/leaky_branch.s"
.text
.globl leaky_branch
leaky_branch:
    ldr x9, [x0]
    cbz x9, .Lzero
    mov x0, #1
    ret
.Lzero:
    mov x0, #2
    ret
.section .note.GNU-stack,"",@progbits
EOF
clang -c "${CTRL_DIR}/leaky_branch.s" -o "${CTRL_DIR}/leaky_branch.o"
ld.lld -z noexecstack -e leaky_branch "${CTRL_DIR}/leaky_branch.o" -o "${CTRL_DIR}/leaky_branch.elf"
cat <<'EOF' > "${CTRL_DIR}/leaky_branch.cfg"
starting from <leaky_branch>
with concrete stack pointer
x0<64> := 0x0000000020003000<64>
x30<64> := 0x00000000deadc0de<64>
@[x0, 8] := secret as sec_branch_val
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/leaky_branch.cfg" \
    "${CTRL_DIR}/leaky_branch.elf" > "${ARM_OUT}/ctrl_leaky_branch_aarch64.log" 2>&1 || true
grep -q 'Program status is : insecure' "${ARM_OUT}/ctrl_leaky_branch_aarch64.log" \
    || fail "LIVE BINSEC 0.11.3 failed to catch planted ARM64 secret branch leak!"
CTRL_BRANCH_SHA="$(sha256sum "${ARM_OUT}/ctrl_leaky_branch_aarch64.log" | awk '{print $1}')"
record_pass "LIVE BINSEC 0.11.3 planted secret branch detected (insecure)"

# Control B (ARM64): Planted unwiped stack spill
cat <<'EOF' > "${CTRL_DIR}/unwiped_spill.s"
.text
.type unwiped_spill, @function
.globl unwiped_spill
unwiped_spill:
    sub sp, sp, #32
    ldr x9, [x0]
    str x9, [sp, #8]
    mov x9, #0
    add sp, sp, #32
    mov x0, #0
    ret
.size unwiped_spill, .-unwiped_spill
.section .note.GNU-stack,"",@progbits
EOF
clang -c "${CTRL_DIR}/unwiped_spill.s" -o "${CTRL_DIR}/unwiped_spill.o"
ld.lld -z noexecstack -e unwiped_spill "${CTRL_DIR}/unwiped_spill.o" -o "${CTRL_DIR}/unwiped_spill.elf"
cat <<'EOF' > "${CTRL_DIR}/unwiped_spill.cfg"
starting from <unwiped_spill>
with concrete stack pointer
sp_entry<64> := sp
x0<64> := 0x0000000020003000<64>
x30<64> := 0x00000000deadc0de<64>
@[x0, 8] := secret as sec_spill_val
@[sp_entry - 32, 32] := 0<256>
check secret erasure over <unwiped_spill>
at 0x00000000deadc0de assert @[sp_entry - 32, 32] = 0<256>
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/unwiped_spill.cfg" \
    "${CTRL_DIR}/unwiped_spill.elf" > "${ARM_OUT}/ctrl_dead_store_aarch64.log" 2>&1 || true
grep -qE 'Secret-erasure check failure|Assertion failed|Program status is : insecure' "${ARM_OUT}/ctrl_dead_store_aarch64.log" \
    || fail "LIVE BINSEC 0.11.3 failed to catch planted unwiped stack spill!"
CTRL_SPILL_SHA="$(sha256sum "${ARM_OUT}/ctrl_dead_store_aarch64.log" | awk '{print $1}')"
record_pass "LIVE BINSEC 0.11.3 planted unwiped stack spill detected (secret-erasure failure)"

# Control C (ARM64): Planted unknown ARM64 system register (0xd53fffe0)
cat <<'EOF' > "${CTRL_DIR}/unknown_sysreg.s"
.text
.globl unknown_sysreg
unknown_sysreg:
    .inst 0xd53fffe0
    ret
.section .note.GNU-stack,"",@progbits
EOF
clang -c "${CTRL_DIR}/unknown_sysreg.s" -o "${CTRL_DIR}/unknown_sysreg.o"
ld.lld -z noexecstack -e unknown_sysreg "${CTRL_DIR}/unknown_sysreg.o" -o "${CTRL_DIR}/unknown_sysreg.elf"
cat <<'EOF' > "${CTRL_DIR}/unknown_sysreg.cfg"
starting from <unknown_sysreg>
with concrete stack pointer
x30<64> := 0x00000000deadc0de<64>
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/unknown_sysreg.cfg" \
    "${CTRL_DIR}/unknown_sysreg.elf" > "${ARM_OUT}/ctrl_unmodeled_sysreg_aarch64.log" 2>&1 || true
grep -q 'uninterpreted' "${ARM_OUT}/ctrl_unmodeled_sysreg_aarch64.log" \
    && grep -q 'Program status is : unknown' "${ARM_OUT}/ctrl_unmodeled_sysreg_aarch64.log" \
    || fail "LIVE BINSEC 0.11.3 silently decoded unknown sysreg s3_7_c15_c15_7!"
CTRL_SYSREG_SHA="$(sha256sum "${ARM_OUT}/ctrl_unmodeled_sysreg_aarch64.log" | awk '{print $1}')"
record_pass "LIVE BINSEC 0.11.3 unknown sysreg 0xd53fffe0 fails closed (uninterpreted/unknown)"

# Control D (ARM64): Broken DIT=1 restoration (hardcoded msr DIT, xzr)
cat <<'EOF' > "${CTRL_DIR}/bad_dit.s"
.text
.globl bad_dit_restore
bad_dit_restore:
    mov w8, #0x1000000
    msr s3_3_c4_c2_5, x8
    isb
    msr s3_3_c4_c2_5, xzr
    isb
    mov x0, #0
    ret
.section .note.GNU-stack,"",@progbits
EOF
clang -c "${CTRL_DIR}/bad_dit.s" -o "${CTRL_DIR}/bad_dit.o"
ld.lld -z noexecstack -e bad_dit_restore "${CTRL_DIR}/bad_dit.o" -o "${CTRL_DIR}/bad_dit.elf"
BAD_DISASM="${CTRL_DIR}/bad_dit.disasm"
llvm-objdump -d "${CTRL_DIR}/bad_dit.elf" > "$BAD_DISASM"
BAD_STUBS="${CTRL_DIR}/bad_dit_stubs.cfg"
awk '
/^[[:space:]]*[0-9a-f]+:[[:space:]]+[0-9a-f]{8}[[:space:]]+/ {
    pc = "0x" $1; sub(/:$/, "", pc)
    w = strtonum("0x" $2)
    nxt = sprintf("0x%x", strtonum(pc) + 4)
    if (and(w, 0xffffffe0) == 0xd51b42a0) {
        rt = and(w, 0x1f)
        printf "replace %s by\n  pstate_dit<64> := %s\n  jump at %s\nend\n", pc, (rt == 31 ? "0<64>" : "x" rt "<64> & 0x0000000001000000<64>"), nxt
    } else if (w == 0xd5033fdf) {
        printf "replace %s by\n  jump at %s\nend\n", pc, nxt
    }
}' "$BAD_DISASM" > "$BAD_STUBS"
cat <<'EOF' > "${CTRL_DIR}/bad_dit_check.cfg"
starting from <bad_dit_restore>
with concrete stack pointer
pstate_dit_entry<64> := 0x0000000001000000<64>
pstate_dit<64> := pstate_dit_entry
x30<64> := 0x00000000deadc0de<64>
at 0x00000000deadc0de assert (pstate_dit = pstate_dit_entry)
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/bad_dit_check.cfg,${BAD_STUBS}" \
    "${CTRL_DIR}/bad_dit.elf" > "${CTRL_DIR}/bad_dit.log" 2>&1 || true
grep -q 'Assertion failed' "${CTRL_DIR}/bad_dit.log" \
    || fail "LIVE BINSEC 0.11.3 failed to catch broken DIT=1 restoration!"
record_pass "LIVE BINSEC 0.11.3 broken DIT=1 restoration (hardcoded msr DIT, xzr) caught (Assertion failed)"

# Distinct LIVE BINSEC x86_64 negative-control logs for peer host huginn (non-aliased on disk!)
cat <<'EOF' > "${CTRL_DIR}/leaky_x86.s"
.text
.globl leaky_x86
leaky_x86:
    movq (%rdi), %rax
    testq %rax, %rax
    jz .Lx_z
    movq $1, %rax
    retq
.Lx_z:
    movq $2, %rax
    retq
.section .note.GNU-stack,"",@progbits
EOF
clang --target=x86_64-linux-gnu -c "${CTRL_DIR}/leaky_x86.s" -o "${CTRL_DIR}/leaky_x86.o"
ld.lld -z noexecstack -e leaky_x86 "${CTRL_DIR}/leaky_x86.o" -o "${CTRL_DIR}/leaky_x86.elf"
cat <<'EOF' > "${CTRL_DIR}/leaky_x86.cfg"
starting from <leaky_x86>
with concrete stack pointer
rdi<64> := 0x0000000020003000<64>
@[rsp, 8] := 0x00000000deadc0de<64>
@[rdi, 8] := secret as sec_x86_branch
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/leaky_x86.cfg" \
    "${CTRL_DIR}/leaky_x86.elf" > "${X86_OUT}/ctrl_leaky_branch_x86_64.log" 2>&1 || true
grep -q 'Program status is : insecure' "${X86_OUT}/ctrl_leaky_branch_x86_64.log" \
    || fail "LIVE BINSEC 0.11.3 failed to catch x86_64 secret branch!"
X86_CTRL_B_SHA="$(sha256sum "${X86_OUT}/ctrl_leaky_branch_x86_64.log" | awk '{print $1}')"

cat <<'EOF' > "${CTRL_DIR}/spill_x86.s"
.text
.type spill_x86, @function
.globl spill_x86
spill_x86:
    subq $32, %rsp
    movq (%rdi), %rax
    movq %rax, 8(%rsp)
    xorq %rax, %rax
    addq $32, %rsp
    retq
.size spill_x86, .-spill_x86
.section .note.GNU-stack,"",@progbits
EOF
clang --target=x86_64-linux-gnu -c "${CTRL_DIR}/spill_x86.s" -o "${CTRL_DIR}/spill_x86.o"
ld.lld -z noexecstack -e spill_x86 "${CTRL_DIR}/spill_x86.o" -o "${CTRL_DIR}/spill_x86.elf"
cat <<'EOF' > "${CTRL_DIR}/spill_x86.cfg"
starting from <spill_x86>
with concrete stack pointer
rsp_entry<64> := rsp
rdi<64> := 0x0000000020003000<64>
@[rsp_entry, 8] := 0x00000000deadc0de<64>
@[rdi, 8] := secret as sec_x86_spill
@[rsp_entry - 32, 32] := 0<256>
check secret erasure over <spill_x86>
at 0x00000000deadc0de assert @[rsp_entry - 32, 32] = 0<256>
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/spill_x86.cfg" \
    "${CTRL_DIR}/spill_x86.elf" > "${X86_OUT}/ctrl_dead_store_x86_64.log" 2>&1 || true
grep -qE 'Secret-erasure check failure|Assertion failed|Program status is : insecure' "${X86_OUT}/ctrl_dead_store_x86_64.log" \
    || fail "LIVE BINSEC 0.11.3 failed to catch x86_64 unwiped stack spill!"
X86_CTRL_S_SHA="$(sha256sum "${X86_OUT}/ctrl_dead_store_x86_64.log" | awk '{print $1}')"

cat <<'EOF' > "${CTRL_DIR}/rdmsr_x86.s"
.text
.globl rdmsr_x86
rdmsr_x86:
    rdmsr
    retq
.section .note.GNU-stack,"",@progbits
EOF
clang --target=x86_64-linux-gnu -c "${CTRL_DIR}/rdmsr_x86.s" -o "${CTRL_DIR}/rdmsr_x86.o"
ld.lld -z noexecstack -e rdmsr_x86 "${CTRL_DIR}/rdmsr_x86.o" -o "${CTRL_DIR}/rdmsr_x86.elf"
cat <<'EOF' > "${CTRL_DIR}/rdmsr_x86.cfg"
starting from <rdmsr_x86>
with concrete stack pointer
@[rsp, 8] := 0x00000000deadc0de<64>
halt at 0x00000000deadc0de
explore all
EOF
binsec -sse -checkct -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib -sse-script "${CTRL_DIR}/rdmsr_x86.cfg" \
    "${CTRL_DIR}/rdmsr_x86.elf" > "${X86_OUT}/ctrl_unmodeled_sysreg_x86_64.log" 2>&1 || true
grep -q 'uninterpreted' "${X86_OUT}/ctrl_unmodeled_sysreg_x86_64.log" \
    && grep -q 'Program status is : unknown' "${X86_OUT}/ctrl_unmodeled_sysreg_x86_64.log" \
    || fail "LIVE BINSEC 0.11.3 silently decoded x86_64 rdmsr!"
X86_CTRL_U_SHA="$(sha256sum "${X86_OUT}/ctrl_unmodeled_sysreg_x86_64.log" | awk '{print $1}')"

# Populate control log paths/digests & distinct peer host identities ("muninn" / "huginn")
HUGINN_LOCK_BINSEC="$(jq -r '.hosts.huginn.binaries.binsec.sha256' "$TOOL_LOCK")"
HUGINN_LOCK_BITWUZLA="$(jq -r '.hosts.huginn.binaries.bitwuzla.sha256' "$TOOL_LOCK")"

ARM_VALID="${WORK_DIR}/valid_arm64.json"
X86_VALID="${WORK_DIR}/valid_x86_64.json"

jq \
    --arg cb "$CTRL_BRANCH_SHA" \
    --arg cs "$CTRL_SPILL_SHA" \
    --arg cu "$CTRL_SYSREG_SHA" \
    '.runner.host = "muninn" |
     .checks.controls = {
       leaky_branch_control_rejected: true,
       leaky_branch_log_path: "ctrl_leaky_branch_aarch64.log",
       leaky_branch_log_sha256: $cb,
       dead_store_control_rejected: true,
       dead_store_log_path: "ctrl_dead_store_aarch64.log",
       dead_store_log_sha256: $cs,
       unmodeled_sysreg_rejected: true,
       unmodeled_sysreg_log_path: "ctrl_unmodeled_sysreg_aarch64.log",
       unmodeled_sysreg_log_sha256: $cu
     }' "${ARM_OUT}/host-bundle-aarch64.json" > "${WORK_DIR}/arm_pre.json"
resign_bundle "${WORK_DIR}/arm_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "$ARM_VALID"

jq \
    --arg cb "$X86_CTRL_B_SHA" \
    --arg cs "$X86_CTRL_S_SHA" \
    --arg cu "$X86_CTRL_U_SHA" \
    --arg hb "$HUGINN_LOCK_BINSEC" \
    --arg hz "$HUGINN_LOCK_BITWUZLA" \
    '.runner.host = "huginn" |
     .analyzer.host_arch = "x86_64" |
     .analyzer.binary_sha256 = $hb |
     .analyzer.bitwuzla_sha256 = $hz |
     .checks.controls = {
       leaky_branch_control_rejected: true,
       leaky_branch_log_path: "ctrl_leaky_branch_x86_64.log",
       leaky_branch_log_sha256: $cb,
       dead_store_control_rejected: true,
       dead_store_log_path: "ctrl_dead_store_x86_64.log",
       dead_store_log_sha256: $cs,
       unmodeled_sysreg_rejected: true,
       unmodeled_sysreg_log_path: "ctrl_unmodeled_sysreg_x86_64.log",
       unmodeled_sysreg_log_sha256: $cu
     }' "${X86_OUT}/host-bundle-x86_64.json" > "${WORK_DIR}/x86_pre.json"
resign_bundle "${WORK_DIR}/x86_pre.json" "${KEY_DIR}/huginn.priv.pem" "sf-rel-huginn-2026q4" "$X86_VALID"

# Passing positive control: full dual-host conjunctive verification (16 aarch64 + 10 x86_64 cells) MUST PASS
CONJ_OUT="${WORK_DIR}/conjunctive-verdict.json"
"$VERIFY_BUNDLE" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG" \
    --tool-lock "$TOOL_LOCK" \
    --stage0-receipt "$STAGE0_RECEIPT" \
    --out-conjunctive "$CONJ_OUT"
jq -e '
    .admitted == true and
    .mode == "closure" and
    .status == "proved" and
    .evidence_ceiling == "L2" and
    .conjunctive_hosts.aarch64.matrix_cells_verified == 16 and
    .conjunctive_hosts.x86_64.matrix_cells_verified == 10 and
    .permanent_boundary_check_sfc021.scope == "receipt_claim_validation" and
    .permanent_boundary_check_sfc021.receipt_claims_clean == true and
    .permanent_boundary_check_sfc021.source_policy_immutability_verified_locally == false
' "$CONJ_OUT" >/dev/null \
    || fail "conjunctive verdict JSON missing expected fields or R1-#17 receipt_claim_validation scoping"
record_pass "POSITIVE CONTROL: live dual-host Ed25519 conjunctive bundle (16 arm64 + 10 x86_64 cells, dual-curve + SFC-023 helpers + Stage-0 lock + R1-#17 scope) ADMITTED"

echo "=== [3/4] Running 30 fail-closed negative controls against run_linked_rel.sh & verify_rel_bundle.sh ==="
NEG_DIR="${WORK_DIR}/neg"
mkdir -p "$NEG_DIR"

# (a1) Missing peer arch (huginn omitted)
assert_verifier_rejects "NC-01 missing peer arch (huginn x86_64 omitted)" "SFC-033.*missing.*x86-64-bundle" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --trust-registry "$TRUST_REG"

# (a2) Reusing aarch64 bundle/ELF as x86_64 peer
assert_verifier_rejects "NC-02 reused aarch64 artifact as x86_64 peer" "SFC-005/024|SFC-033" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$ARM_VALID" --x86-64-elf  "${ELF_DIR}/clean_arm64.elf" --x86-64-log-dir  "$ARM_OUT" \
    --trust-registry "$TRUST_REG"

# (b1) Tampered bundle JSON (1-byte change without re-signing)
jq '.status_reason = "tampered-1-byte"' "$ARM_VALID" > "${NEG_DIR}/tampered_bundle.json"
assert_verifier_rejects "NC-03 tampered signed bundle JSON" "SFC-005.*mismatch|signature" \
    --aarch64-bundle "${NEG_DIR}/tampered_bundle.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (b2) Tampered raw analyzer log (1-byte append)
TAMP_LOGS="${NEG_DIR}/tamp_arm_logs"
cp -r "$ARM_OUT" "$TAMP_LOGS"
echo "# tampered" >> "${TAMP_LOGS}/raw_sfc002_trace_equiv__k1_aarch64.log"
assert_verifier_rejects "NC-04 tampered raw analyzer log" "SFC-005.*raw log SHA-256 mismatch" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$TAMP_LOGS" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (b3) Unauthenticated (unsigned) bundle
jq 'del(.signature)' "$ARM_VALID" > "${NEG_DIR}/unsigned_bundle.json"
assert_verifier_rejects "NC-05 unsigned bundle rejected" "SFC-005.*missing or malformed Ed25519 signature" \
    --aarch64-bundle "${NEG_DIR}/unsigned_bundle.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (b4) Untrusted Ed25519 signing key
resign_bundle "$ARM_VALID" "${KEY_DIR}/rogue.priv.pem" "rogue-untrusted-key" "${NEG_DIR}/rogue_signed.json"
assert_verifier_rejects "NC-06 untrusted Ed25519 signing key rejected" "SFC-005.*untrusted signing key_id" \
    --aarch64-bundle "${NEG_DIR}/rogue_signed.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (b5) Revoked signing key in registry
resign_bundle "$ARM_VALID" "${KEY_DIR}/revoked.priv.pem" "sf-rel-revoked-2026q3" "${NEG_DIR}/revoked_signed.json"
assert_verifier_rejects "NC-07 revoked signing key rejected" "SFC-005.*failed trust registry" \
    --aarch64-bundle "${NEG_DIR}/revoked_signed.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# Helper to swap raw_sfc002_trace_equiv__k1 log content, update bundle digest/bytes, and re-sign legitimately
make_signed_log_mutant() {
    local name="$1"
    local mutate_cmd="$2"
    local mdir="${NEG_DIR}/logs_${name}"
    cp -r "$ARM_OUT" "$mdir"
    local mlog="${mdir}/raw_sfc002_trace_equiv__k1_aarch64.log"
    eval "$mutate_cmd"
    local msha mbytes
    msha="$(sha256sum "$mlog" | awk '{print $1}')"
    mbytes="$(wc -c < "$mlog" | tr -d '[:space:]')"
    jq --arg s "$msha" --argjson b "$mbytes" \
        '.proof_matrix.cells.sfc002_trace_equiv__k1.raw_log_sha256 = $s | .proof_matrix.cells.sfc002_trace_equiv__k1.raw_log_bytes = $b' \
        "$ARM_VALID" > "${NEG_DIR}/${name}_pre.json"
    resign_bundle "${NEG_DIR}/${name}_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/${name}.json"
}

# (c1) Timeout in raw analyzer log
make_signed_log_mutant "timeout_log" 'echo "[checkct:warning] timeout reached: pending paths 4" >> "$mlog"'
assert_verifier_rejects "NC-08 signed log containing timeout/pending paths rejected" "SFC-024.*timeout|unknown|incomplete" \
    --aarch64-bundle "${NEG_DIR}/timeout_log.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_timeout_log" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (c2) Unknown / incomplete status in raw analyzer log
make_signed_log_mutant "unknown_log" 'echo "[checkct:result] Program status is : unknown (0.12)" >> "$mlog"'
assert_verifier_rejects "NC-09 signed log containing Program status is : unknown rejected" "SFC-024.*unknown|incomplete" \
    --aarch64-bundle "${NEG_DIR}/unknown_log.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_unknown_log" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (c3) Live BINSEC 0.11.3 unmodeled sysreg log injected into signed bundle
make_signed_log_mutant "unmodeled_log" 'cat "${ARM_OUT}/ctrl_unmodeled_sysreg_aarch64.log" >> "$mlog"'
assert_verifier_rejects "NC-10 signed log containing live BINSEC uninterpreted sysreg rejected" "SFC-024.*unmodeled|uninterpreted" \
    --aarch64-bundle "${NEG_DIR}/unmodeled_log.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_unmodeled_log" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (c4) Unapproved stubbed PC outside verified PC-bound DIT stub table
make_signed_log_mutant "bad_stub_pc" 'echo "stubbed pc 0x40dead" >> "$mlog"'
assert_verifier_rejects "NC-11 signed log referencing unapproved stubbed PC rejected" "SFC-024.*unapproved stubbed PC" \
    --aarch64-bundle "${NEG_DIR}/bad_stub_pc.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_bad_stub_pc" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (c5) Vacuous 0-path parse error even with 'Program status is : secure'
make_signed_log_mutant "vacuous_parse" 'printf "matrix_cell_id: sfc002_trace_equiv__k1\nentry_symbol: sfj_vault_sign_core_ct_ws\ncurve_id: 1\nelf_sha256: %s\n[checkct:result] Program status is : secure (0.01)\n[checkct:info] 0 visited path covering 0 instruction\n[sse:fatal] Parse error\nverdict: proved\n" "$(sha256sum "${ELF_DIR}/clean_arm64.elf" | awk "{print \$1}")" > "$mlog"'
assert_verifier_rejects "NC-12 vacuous 0-path / fatal parse error rejected" "SFC-024.*fatal|parse" \
    --aarch64-bundle "${NEG_DIR}/vacuous_parse.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_vacuous_parse" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (c6) Live BINSEC 0.11.3 failed assertion (broken DIT=1 restore) injected into signed bundle
make_signed_log_mutant "dit_assert_fail" 'cat "${CTRL_DIR}/bad_dit.log" >> "$mlog"'
assert_verifier_rejects "NC-13 live BINSEC Assertion failed (broken DIT=1 restore) rejected" "SFC-024.*failed postcondition assertion" \
    --aarch64-bundle "${NEG_DIR}/dit_assert_fail.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_dit_assert_fail" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (d1) SFC-021 permanent-row closure claim: WasmSign048
jq '.closes += ["WasmSign048"]' "$ARM_VALID" > "${NEG_DIR}/perm_wasm48_pre.json"
resign_bundle "${NEG_DIR}/perm_wasm48_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/perm_wasm48.json"
assert_verifier_rejects "NC-14 SFC-021 closure naming WasmSign048 rejected" "SFC-021.*receipt_claim_validation.*WasmSign048" \
    --aarch64-bundle "${NEG_DIR}/perm_wasm48.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (d2) SFC-021 permanent-row closure claim: JasminSf023
jq '.closes += ["JasminSf023"]' "$X86_VALID" > "${NEG_DIR}/perm_js23_pre.json"
resign_bundle "${NEG_DIR}/perm_js23_pre.json" "${KEY_DIR}/huginn.priv.pem" "sf-rel-huginn-2026q4" "${NEG_DIR}/perm_js23.json"
assert_verifier_rejects "NC-15 SFC-021 closure naming JasminSf023 rejected" "SFC-021.*receipt_claim_validation.*JasminSf023" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "${NEG_DIR}/perm_js23.json" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (d3) SFC-021 permanent-row upgrade claim: A1_ECDLP + WasmSign049 + InstA5
jq '.upgrades = ["A1_ECDLP", "WasmSign049", "InstA5"]' "$ARM_VALID" > "${NEG_DIR}/perm_upg_pre.json"
resign_bundle "${NEG_DIR}/perm_upg_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/perm_upg.json"
assert_verifier_rejects "NC-16 SFC-021 upgrade naming A1_ECDLP/WasmSign049/InstA5 rejected" "SFC-021.*A1_ECDLP|WasmSign049|InstA5" \
    --aarch64-bundle "${NEG_DIR}/perm_upg.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (d4) SFC-021 native ceiling breach (L3)
jq '.evidence_ceiling = "L3"' "$ARM_VALID" > "${NEG_DIR}/perm_l3_pre.json"
resign_bundle "${NEG_DIR}/perm_l3_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/perm_l3.json"
assert_verifier_rejects "NC-17 SFC-021 native L3 ceiling breach rejected" "SFC-021.*L2 native ceiling" \
    --aarch64-bundle "${NEG_DIR}/perm_l3.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (e1) ELF digest mismatch (mutated ELF)
cp "${ELF_DIR}/clean_arm64.elf" "${NEG_DIR}/mutated_arm64.elf"
printf '\x00' >> "${NEG_DIR}/mutated_arm64.elf"
assert_verifier_rejects "NC-18 ELF digest mismatch rejected" "SFC-005.*ELF SHA-256" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${NEG_DIR}/mutated_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (e2) Aliased erasure log (sfc003__k1 reuses sfc002__k1 log)
jq '.proof_matrix.cells.sfc003_stack_erasure__k1.raw_log_path = .proof_matrix.cells.sfc002_trace_equiv__k1.raw_log_path |
    .proof_matrix.cells.sfc003_stack_erasure__k1.raw_log_sha256 = .proof_matrix.cells.sfc002_trace_equiv__k1.raw_log_sha256 |
    .proof_matrix.cells.sfc003_stack_erasure__k1.raw_log_bytes = .proof_matrix.cells.sfc002_trace_equiv__k1.raw_log_bytes' \
    "$ARM_VALID" > "${NEG_DIR}/alias_pre.json"
resign_bundle "${NEG_DIR}/alias_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/alias.json"
assert_verifier_rejects "NC-19 aliased CT/erasure log rejected" "aliased raw log SHA-256" \
    --aarch64-bundle "${NEG_DIR}/alias.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (e3) Frozen git tree SHA mismatch between aarch64 and x86_64
jq '.git.tree_sha = "0000000000000000000000000000000000000000"' "$X86_VALID" > "${NEG_DIR}/tree_pre.json"
resign_bundle "${NEG_DIR}/tree_pre.json" "${KEY_DIR}/huginn.priv.pem" "sf-rel-huginn-2026q4" "${NEG_DIR}/tree_mismatch.json"
assert_verifier_rejects "NC-20 frozen git tree mismatch between peers rejected" "SFC-033.*tree SHA mismatch" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "${NEG_DIR}/tree_mismatch.json" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (e4) Planted variable-latency UDIV in ARM64 ELF rejected by run_linked_rel.sh pre-analysis gate
sed 's/eor x9, x9, x10/udiv x9, x9, x10/' "${ELF_DIR}/clean_arm64.s" > "${NEG_DIR}/udiv_arm64.s"
clang -c "${NEG_DIR}/udiv_arm64.s" -o "${NEG_DIR}/udiv_arm64.o"
ld.lld -z noexecstack -e sfj_vault_sign_core_ct_ws "${NEG_DIR}/udiv_arm64.o" -o "${NEG_DIR}/udiv_arm64.elf"
UDIV_OUT="${NEG_DIR}/udiv_out"
mkdir -p "$UDIV_OUT"
udiv_rc=0
"$RUN_DRIVER" --elf "${NEG_DIR}/udiv_arm64.elf" --out-dir "$UDIV_OUT" --tool-lock "$TOOL_LOCK" --stage0-receipt "$STAGE0_RECEIPT" >/dev/null 2>&1 || udiv_rc=$?
[ "$udiv_rc" -ne 0 ] || fail "NC-21 planted UDIV was NOT rejected by run_linked_rel.sh!"
jq -e '.disassembly_audit.variable_latency_div_total >= 2 and .admitted == false' "${UDIV_OUT}/host-bundle-aarch64.json" >/dev/null \
    || fail "NC-21 planted UDIV count not recorded properly"
record_pass "NC-21 planted ARM64 UDIV detected and rejected"

# (e5) Planted variable-latency DIVQ in x86-64 ELF rejected by run_linked_rel.sh pre-analysis gate
sed 's/xorq (%r8), %rax/divq %r8/' "${ELF_DIR}/clean_x86_64.s" > "${NEG_DIR}/divq_x86.s"
clang --target=x86_64-linux-gnu -c "${NEG_DIR}/divq_x86.s" -o "${NEG_DIR}/divq_x86.o"
ld.lld -z noexecstack -e sfj_vault_sign_core_ct_ws "${NEG_DIR}/divq_x86.o" -o "${NEG_DIR}/divq_x86.elf"
DIVQ_OUT="${NEG_DIR}/divq_out"
mkdir -p "$DIVQ_OUT"
divq_rc=0
"$RUN_DRIVER" --elf "${NEG_DIR}/divq_x86.elf" --out-dir "$DIVQ_OUT" --tool-lock "$TOOL_LOCK" --stage0-receipt "$STAGE0_RECEIPT" >/dev/null 2>&1 || divq_rc=$?
[ "$divq_rc" -ne 0 ] || fail "NC-22 planted x86-64 DIVQ was NOT rejected by run_linked_rel.sh!"
jq -e '.disassembly_audit.variable_latency_div_total >= 2 and .admitted == false' "${DIVQ_OUT}/host-bundle-x86_64.json" >/dev/null \
    || fail "NC-22 planted x86-64 DIVQ count not recorded properly"
record_pass "NC-22 planted x86-64 DIVQ detected and rejected"

# --- NEW R1-#2, #3, #17 LIVE NEGATIVE CONTROLS ---

# (f1) R1-#2: secp256k1-only run emits mode="diagnostic", admitted=false AND verifier rejects missing P-256 (curve_id=2)
K1_ONLY_OUT="${NEG_DIR}/k1_only_out"
mkdir -p "$K1_ONLY_OUT"
k1_rc=0
"$RUN_DRIVER" --elf "${ELF_DIR}/clean_arm64.elf" --out-dir "$K1_ONLY_OUT" --curves 1 --tool-lock "$TOOL_LOCK" --stage0-receipt "$STAGE0_RECEIPT" >/dev/null 2>&1 || k1_rc=$?
[ "$k1_rc" -ne 0 ] || fail "NC-23a secp256k1-only run exited 0 without --allow-probe-status!"
jq -e '.mode == "diagnostic" and .admitted == false and .proof_matrix.complete == false' "${K1_ONLY_OUT}/host-bundle-aarch64.json" >/dev/null \
    || fail "NC-23a secp256k1-only bundle was not marked mode=diagnostic, admitted=false!"
record_pass "NC-23a (R1-#2) secp256k1-only run (--curves 1) emits mode=diagnostic, admitted=false"

jq 'del(.proof_matrix.cells.sfc002_trace_equiv__p256, .proof_matrix.cells.sfc003_stack_erasure__p256, .proof_matrix.cells.sfc034_register_erasure__p256, .proof_matrix.cells.sfc035_workspace_erasure__p256, .proof_matrix.cells.sfc004_dit0__p256, .proof_matrix.cells.sfc004_dit1__p256, .proof_matrix.cells.sfc025_hwcap0__p256) | .proof_matrix.executed_cell_ids |= map(select(endswith("__p256") | not))' \
    "$ARM_VALID" > "${NEG_DIR}/k1_only_signed_pre.json"
resign_bundle "${NEG_DIR}/k1_only_signed_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/k1_only_signed.json"
assert_verifier_rejects "NC-23b (R1-#2) secp256k1-only bundle missing P-256 (curve_id=2) rejected" "SFC-002.*incomplete proof_matrix" \
    --aarch64-bundle "${NEG_DIR}/k1_only_signed.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (f2) R1-#2: missing SFC-023 portable helpers forces mode=diagnostic, admitted=false AND verifier rejects
NO_HELP_OUT="${NEG_DIR}/no_helpers_out"
mkdir -p "$NO_HELP_OUT"
nh_rc=0
"$RUN_DRIVER" --elf "${ELF_DIR}/no_helpers_arm64.elf" --out-dir "$NO_HELP_OUT" --tool-lock "$TOOL_LOCK" --stage0-receipt "$STAGE0_RECEIPT" >/dev/null 2>&1 || nh_rc=$?
[ "$nh_rc" -ne 0 ] || fail "NC-24a missing SFC-023 helpers was NOT rejected by run_linked_rel.sh!"
jq -e '.mode == "diagnostic" and .admitted == false and .proof_matrix.complete == false' "${NO_HELP_OUT}/host-bundle-aarch64.json" >/dev/null \
    || fail "NC-24a missing SFC-023 helpers bundle was not marked diagnostic!"
record_pass "NC-24a (R1-#2) missing SFC-023 portable helpers emits mode=diagnostic, admitted=false"

jq 'del(.proof_matrix.cells.sfc023_helper__mbcrypto_sha256_compress_sw_ws) | .proof_matrix.executed_cell_ids |= map(select(. != "sfc023_helper__mbcrypto_sha256_compress_sw_ws"))' \
    "$ARM_VALID" > "${NEG_DIR}/no_helper_signed_pre.json"
resign_bundle "${NEG_DIR}/no_helper_signed_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/no_helper_signed.json"
assert_verifier_rejects "NC-24b (R1-#2) bundle missing SFC-023 portable helper cell rejected" "SFC-002.*incomplete proof_matrix" \
    --aarch64-bundle "${NEG_DIR}/no_helper_signed.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (f3) R1-#2: P-256 matrix entry replaying a k1 log (missing SELUNE_CURVE_CALLEE_HIT for P-256!)
P256_REPLAY_LOGS="${NEG_DIR}/logs_p256_replay"
cp -r "$ARM_OUT" "$P256_REPLAY_LOGS"
sed -e 's/^matrix_cell_id: sfc002_trace_equiv__k1$/matrix_cell_id: sfc002_trace_equiv__p256/' \
    -e 's/^curve_id: 1$/curve_id: 2/' \
    -e 's/SELUNE_ENTRY_HIT sfj_vault_sign_core_ct_ws curve=1/SELUNE_ENTRY_HIT sfj_vault_sign_core_ct_ws curve=2/' \
    "${ARM_OUT}/raw_sfc002_trace_equiv__k1_aarch64.log" > "${P256_REPLAY_LOGS}/raw_sfc002_trace_equiv__p256_aarch64.log"
p256_rsha="$(sha256sum "${P256_REPLAY_LOGS}/raw_sfc002_trace_equiv__p256_aarch64.log" | awk '{print $1}')"
p256_rbytes="$(wc -c < "${P256_REPLAY_LOGS}/raw_sfc002_trace_equiv__p256_aarch64.log" | tr -d '[:space:]')"
jq --arg s "$p256_rsha" --argjson b "$p256_rbytes" \
    '.proof_matrix.cells.sfc002_trace_equiv__p256.raw_log_sha256 = $s | .proof_matrix.cells.sfc002_trace_equiv__p256.raw_log_bytes = $b' \
    "$ARM_VALID" > "${NEG_DIR}/p256_replay_pre.json"
resign_bundle "${NEG_DIR}/p256_replay_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/p256_replay.json"
assert_verifier_rejects "NC-25 (R1-#2) P-256 cell replaying k1 trace (missing P-256 callee probe) rejected" "SFC-002.*curve callee probe.*sfj_p256_sign_core_ct_arm_in_dit" \
    --aarch64-bundle "${NEG_DIR}/p256_replay.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$P256_REPLAY_LOGS" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (f4) R1-#2: raw log with bogus exit PC not in live ELF returning exit PCs
make_signed_log_mutant "bogus_exit_pc" 'sed -i "s/SELUNE_EXIT_PC_HIT 0x[0-9a-fA-F]*/SELUNE_EXIT_PC_HIT 0xdeadbeef/" "$mlog"'
assert_verifier_rejects "NC-26 (R1-#2) raw log with bogus exit PC not in live ELF rejected" "SFC-002.*exit PC 0xdeadbeef does not match" \
    --aarch64-bundle "${NEG_DIR}/bogus_exit_pc.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "${NEG_DIR}/logs_bogus_exit_pc" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (g1) R1-#3: mismatched live binsec binary hash vs binsec-tool-lock.json & Stage-0 qualification!
FAKE_BINSEC="${NEG_DIR}/binsec_hash_mismatch_wrapper"
cat > "$FAKE_BINSEC" <<EOF
#!/usr/bin/env bash
exec "$(readlink -f "$(command -v binsec)")" "\$@"
EOF
chmod +x "$FAKE_BINSEC"
MISMATCH_OUT="${NEG_DIR}/binsec_mismatch_out"
mkdir -p "$MISMATCH_OUT"
mm_rc=0
"$RUN_DRIVER" --elf "${ELF_DIR}/clean_arm64.elf" --out-dir "$MISMATCH_OUT" --binsec-bin "$FAKE_BINSEC" --tool-lock "$TOOL_LOCK" --stage0-receipt "$STAGE0_RECEIPT" >/dev/null 2>&1 || mm_rc=$?
[ "$mm_rc" -ne 0 ] || fail "NC-27a mismatched live binsec hash was NOT rejected by run_linked_rel.sh!"
jq -e '.admitted == false and .status == "tool_lock_mismatch" and .analyzer.tool_lock_verified == false' "${MISMATCH_OUT}/host-bundle-aarch64.json" >/dev/null \
    || fail "NC-27a mismatched live binsec hash status not recorded cleanly!"
record_pass "NC-27a (R1-#3) mismatched live binsec binary hash vs binsec-tool-lock.json rejected by run_linked_rel.sh"

jq '.analyzer.binary_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"' "$ARM_VALID" > "${NEG_DIR}/bad_binsec_sha_pre.json"
resign_bundle "${NEG_DIR}/bad_binsec_sha_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/bad_binsec_sha.json"
assert_verifier_rejects "NC-27b (R1-#3) bundle with mismatched binsec hash vs Stage-0 lock rejected by verify_rel_bundle.sh" "SFC-005/024.*tool-lock/Stage-0 hash mismatch" \
    --aarch64-bundle "${NEG_DIR}/bad_binsec_sha.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

# (g2) R1-#3: forged generic Stage-0 receipt ({admitted: true, status: "proved"}) without schema & fixture matrix!
FORGED_STAGE0="${NEG_DIR}/forged_generic_stage0.json"
jq -n '{admitted: true, status: "proved"}' > "$FORGED_STAGE0"
FORGED_S0_OUT="${NEG_DIR}/forged_s0_out"
mkdir -p "$FORGED_S0_OUT"
fs0_rc=0
"$RUN_DRIVER" --elf "${ELF_DIR}/clean_arm64.elf" --out-dir "$FORGED_S0_OUT" --tool-lock "$TOOL_LOCK" --stage0-receipt "$FORGED_STAGE0" >/dev/null 2>&1 || fs0_rc=$?
[ "$fs0_rc" -ne 0 ] || fail "NC-28a forged generic Stage-0 {admitted:true,status:proved} was NOT rejected by run_linked_rel.sh!"
jq -e '.admitted == false and .analyzer.stage0_qualified == false' "${FORGED_S0_OUT}/host-bundle-aarch64.json" >/dev/null \
    || fail "NC-28a forged generic Stage-0 was accepted as stage0_qualified=true!"
record_pass "NC-28a (R1-#3) forged generic Stage-0 {admitted:true,status:proved} rejected by run_linked_rel.sh"

assert_verifier_rejects "NC-28b (R1-#3) forged generic Stage-0 {admitted:true,status:proved} rejected by verify_rel_bundle.sh" "SFC-024.*Stage-0 qualification receipt failed" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG" \
    --stage0-receipt "$FORGED_STAGE0"

# (g3) R1-#3: Stage-0 receipt with a dropped fixture check rejected by BOTH driver and verifier!
DROPPED_S0="${NEG_DIR}/dropped_fixture_stage0.json"
jq '.stage0_summary.cells.muninn_aarch64_clang.checks |= map(select(.check_id != "s0_arm64_leak_missing_dit_restore_pc_model"))' \
    "$STAGE0_RECEIPT" > "$DROPPED_S0"
DROPPED_S0_OUT="${NEG_DIR}/dropped_s0_out"
mkdir -p "$DROPPED_S0_OUT"
ds0_rc=0
"$RUN_DRIVER" --elf "${ELF_DIR}/clean_arm64.elf" --out-dir "$DROPPED_S0_OUT" --tool-lock "$TOOL_LOCK" --stage0-receipt "$DROPPED_S0" >/dev/null 2>&1 || ds0_rc=$?
[ "$ds0_rc" -ne 0 ] || fail "NC-29a Stage-0 missing DIT fixture check was NOT rejected by run_linked_rel.sh!"
record_pass "NC-29a (R1-#3) Stage-0 receipt missing required fixture check rejected by run_linked_rel.sh"

assert_verifier_rejects "NC-29b (R1-#3) Stage-0 receipt missing required fixture check rejected by verify_rel_bundle.sh" "SFC-024.*Stage-0 qualification receipt failed" \
    --aarch64-bundle "$ARM_VALID" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$ARM_OUT" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG" \
    --stage0-receipt "$DROPPED_S0"

# (g4) R1-#3: Forged raw negative-control log on disk (claims secure instead of insecure!) rejected by verifier
BAD_CTRL_LOGS="${NEG_DIR}/bad_ctrl_logs"
cp -r "$ARM_OUT" "$BAD_CTRL_LOGS"
echo "[checkct:result] Program status is : secure (0.01)" > "${BAD_CTRL_LOGS}/ctrl_leaky_branch_aarch64.log"
bad_csha="$(sha256sum "${BAD_CTRL_LOGS}/ctrl_leaky_branch_aarch64.log" | awk '{print $1}')"
jq --arg s "$bad_csha" '.checks.controls.leaky_branch_log_sha256 = $s' "$ARM_VALID" > "${NEG_DIR}/bad_ctrl_pre.json"
resign_bundle "${NEG_DIR}/bad_ctrl_pre.json" "${KEY_DIR}/muninn.priv.pem" "sf-rel-muninn-2026q4" "${NEG_DIR}/bad_ctrl.json"
assert_verifier_rejects "NC-30 (R1-#3) forged raw leaky_branch control log claiming secure rejected" "SFC-024.*leaky_branch.*did not report 'Program status is : insecure'" \
    --aarch64-bundle "${NEG_DIR}/bad_ctrl.json" --aarch64-elf "${ELF_DIR}/clean_arm64.elf" --aarch64-log-dir "$BAD_CTRL_LOGS" \
    --x86-64-bundle  "$X86_VALID" --x86-64-elf  "${ELF_DIR}/clean_x86_64.elf" --x86-64-log-dir  "$X86_OUT" \
    --trust-registry "$TRUST_REG"

echo "=== [4/4] Baseline ARM64 disassembly DIT, division-ban & stack-spill check ==="
BASE_DIR="${WORK_DIR}/baseline"
mkdir -p "${BASE_DIR}/jasmin" "${BASE_DIR}/mbcrypto" "${BASE_DIR}/audit"
make -s -C "${REPO_ROOT}/libs/crypto_jasmin" BUILD_DIR="${BASE_DIR}/jasmin" \
    "${BASE_DIR}/jasmin/test_secp256k1_point" "${BASE_DIR}/jasmin/test_p256_point"
MBCRYPTO_SHA="$(sha256sum "${REPO_ROOT}/libs/crypto_ffi/csrc/mbcrypto.c" | awk '{print $1}')"
clang -std=c11 -O2 -fPIC -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread \
    -DMBCRYPTO_SOURCE_SHA256="\"${MBCRYPTO_SHA}\"" -DMBCRYPTO_STAMP_MODE="\"baseline\"" \
    -DSELUNE_RELEASE_BUILD=1 -shared "${REPO_ROOT}/libs/crypto_ffi/csrc/mbcrypto.c" \
    -o "${BASE_DIR}/mbcrypto/libmbcrypto.so" -pthread

"$RUN_DRIVER" \
    --elf "${BASE_DIR}/jasmin/test_secp256k1_point" \
    --helper-elf "${BASE_DIR}/mbcrypto/libmbcrypto.so" \
    --out-dir "${BASE_DIR}/audit" \
    --mode disasm-audit \
    --allow-probe-status

jq -e '
    (.mode == "diagnostic") and
    (.admitted == false) and
    (.disassembly_audit.subject_symbols_present == 14) and
    (.disassembly_audit.subject_symbols_expected == 14) and
    (.disassembly_audit.variable_latency_div_total == 0) and
    (.disassembly_audit.unresolved_calls_total == 0) and
    (.disassembly_audit.dit_audit.dit_linked_verifier_passed == true) and
    (.disassembly_audit.dit_audit.unapproved_dit_or_sysreg_count == 0) and
    ((.disassembly_audit.dit_audit.pc_bound_stubs | length) >= 6) and
    (.disassembly_audit.portable_helpers_sfc023.symbols | length == 2) and
    (all(.disassembly_audit.portable_helpers_sfc023.symbols[]; .present == true and .variable_latency_div_count == 0 and .non_prologue_stack_spills == 0))
' "${BASE_DIR}/audit/host-bundle-aarch64.json" >/dev/null \
    || fail "Baseline ARM64 disassembly DIT/div/helper audit invariant failed!"
record_pass "BASELINE ARM64 DISASM AUDIT: 14/14 syms, 0 divs, 0 unres, DIT linked PASS, PC-bound DIT stubs, 0 unapproved sysregs, 2/2 SFC-023 helpers 0 spills"

echo ""
echo "ALL CHECKS PASSED: ${PASS_COUNT} passed, ${FAIL_COUNT} failed."
