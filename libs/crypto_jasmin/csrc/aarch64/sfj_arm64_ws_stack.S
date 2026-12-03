/*
 * Silverfire ARM64 Locked-Workspace Stack-Switch Trampoline (SFC-001)
 *
 * Executes the ARMv8-A Jasmin point/signing kernels with SP pointing strictly
 * inside the caller's mlocked, MADV_DONTDUMP, MADV_DONTFORK workspace buffer
 * ws->jasmin_stack[256] (byte range [ws + 1408, ws + 3456), 2048 bytes,
 * 64-byte aligned).
 *
 * Security invariants:
 * - Zero conditional branches, zero indirect branches, zero division, zero
 *   system registers, zero SIMD/FP registers.
 * - ZERO stores to the caller thread's ordinary stack: caller SP and LR (x30)
 *   are saved inside ws->jasmin_stack[254..255] before branching to the
 *   ARMv8-A Jasmin kernel (which uses <= 704B out of 2032B available), and
 *   all 2048 bytes of ws->jasmin_stack are wiped and readback-verified inside
 *   active PSTATE.DIT by sfj_arm64_ws_wipe_verify_scratch().
 * - Uses `.global` so standalone weak assembly wrappers (`#define global weak`)
 *   automatically emit weak linkage while primary builds emit strong linkage.
 */

	.text

	.global	sfj_arm_k1_scalar_mul_base_ct_ws_stack
	.hidden	sfj_arm_k1_scalar_mul_base_ct_ws_stack
	.p2align	2
	.type	sfj_arm_k1_scalar_mul_base_ct_ws_stack, %function
sfj_arm_k1_scalar_mul_base_ct_ws_stack:
	mov	x9, sp
	add	x10, x3, #3456
	and	x10, x10, #-16
	mov	sp, x10
	stp	x9, x30, [sp, #-16]!
	bl	sfj_arm_k1_scalar_mul_base_ct
	ldp	x9, x30, [sp], #16
	mov	sp, x9
	ret
	.size	sfj_arm_k1_scalar_mul_base_ct_ws_stack, .-sfj_arm_k1_scalar_mul_base_ct_ws_stack

	.global	sfj_arm_k1_sign_core_ct_ws_stack
	.hidden	sfj_arm_k1_sign_core_ct_ws_stack
	.p2align	2
	.type	sfj_arm_k1_sign_core_ct_ws_stack, %function
sfj_arm_k1_sign_core_ct_ws_stack:
	mov	x9, sp
	add	x10, x5, #3456
	and	x10, x10, #-16
	mov	sp, x10
	stp	x9, x30, [sp, #-16]!
	bl	sfj_arm_k1_sign_core_ct
	ldp	x9, x30, [sp], #16
	mov	sp, x9
	ret
	.size	sfj_arm_k1_sign_core_ct_ws_stack, .-sfj_arm_k1_sign_core_ct_ws_stack

	.global	sfj_arm_p256_scalar_mul_base_ct_ws_stack
	.hidden	sfj_arm_p256_scalar_mul_base_ct_ws_stack
	.p2align	2
	.type	sfj_arm_p256_scalar_mul_base_ct_ws_stack, %function
sfj_arm_p256_scalar_mul_base_ct_ws_stack:
	mov	x9, sp
	add	x10, x4, #3456
	and	x10, x10, #-16
	mov	sp, x10
	stp	x9, x30, [sp, #-16]!
	bl	sfj_arm_p256_scalar_mul_base_ct
	ldp	x9, x30, [sp], #16
	mov	sp, x9
	ret
	.size	sfj_arm_p256_scalar_mul_base_ct_ws_stack, .-sfj_arm_p256_scalar_mul_base_ct_ws_stack

	.global	sfj_arm_p256_sign_core_ct_ws_stack
	.hidden	sfj_arm_p256_sign_core_ct_ws_stack
	.p2align	2
	.type	sfj_arm_p256_sign_core_ct_ws_stack, %function
sfj_arm_p256_sign_core_ct_ws_stack:
	mov	x9, sp
	add	x10, x6, #3456
	and	x10, x10, #-16
	mov	sp, x10
	stp	x9, x30, [sp, #-16]!
	bl	sfj_arm_p256_sign_core_ct
	ldp	x9, x30, [sp], #16
	mov	sp, x9
	ret
	.size	sfj_arm_p256_sign_core_ct_ws_stack, .-sfj_arm_p256_sign_core_ct_ws_stack

	.section	".note.GNU-stack", "", %progbits
