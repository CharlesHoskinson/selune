	.att_syntax
	.text
	.p2align	5
	.global	sfj_k1_fp_sqrt_pub
	.global	sfj_k1_fp_inv_ct
	.global	sfj_k1_fp_cselect
	.global	sfj_k1_fp_neg
	.global	sfj_k1_fp_sub
	.global	sfj_k1_fp_add
	.global	sfj_k1_fp_sqr
	.global	sfj_k1_fp_mul
	.type	sfj_k1_fp_sqrt_pub, %function
sfj_k1_fp_sqrt_pub:
	movq	%rsp, %rax
	leaq	-248(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 208(%rsp)
	movq	%rbp, 216(%rsp)
	movq	%r12, 224(%rsp)
	movq	%r13, 232(%rsp)
	movq	%rax, 240(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	%rdi, (%rsp)
	movq	(%rsi), %rcx
	movq	8(%rsi), %r8
	movq	16(%rsi), %rdi
	movq	24(%rsi), %r11
	movq	%rcx, %rdx
	movq	%r8, %rsi
	movq	%rdi, %r9
	movq	%r11, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rcx
	cmovb	%rsi, %r8
	cmovb	%r9, %rdi
	cmovb	%r10, %r11
	movq	%rcx, 16(%rsp)
	movq	%r8, 24(%rsp)
	movq	%rdi, 32(%rsp)
	movq	%r11, 40(%rsp)
	movq	%rcx, %r10
	movq	%r8, %rsi
	movq	%rdi, %r9
	movq	%r11, %rcx
	movq	%r10, %r11
	xorl	%r12d, %r12d
	movq	%r11, %rdx
	mulxq	%rsi, %rbx, %rdi
	movq	%r11, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%r12, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%rbx, %rbx
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rsi, %rdx
	adcxq	%rsi, %r12
	adcxq	%rdx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rbx
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r10, %rdx
	xorl	%r9d, %r9d
	adcxq	%r10, %rcx
	adcxq	%rdx, %rbx
	adcxq	%r9, %rdi
	adcxq	%r9, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r9, %rbx
	movq	%rcx, %rdx
	movq	%rbx, %rsi
	movq	%rdi, %r9
	movq	%r8, %r10
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	adcxq	%r11, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rcx
	cmovb	%rsi, %rbx
	cmovb	%r9, %rdi
	cmovb	%r10, %r8
	movq	%rdi, %r10
	movq	%r8, %rsi
	movq	%rcx, %rdi
	xorl	%r12d, %r12d
	movq	16(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %r9, %r11
	movq	24(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	32(%rsp), %r8
	movq	%rdi, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	40(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %rdx, %rdi
	adcxq	%rdx, %r8
	adcxq	%r12, %rdi
	xorl	%r12d, %r12d
	movq	16(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	24(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	32(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %rdi
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	16(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	24(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	32(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %rbp
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r10, %rdx
	adcxq	%r10, %rbp
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	xorl	%r12d, %r12d
	movq	16(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	24(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %rbp
	movq	32(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rbp
	adoxq	%rdx, %r10
	movq	40(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rsi, %rdx
	adcxq	%r12, %rdx
	movq	%rdx, %rbx
	movq	$4294968273, %rsi
	xorl	%r12d, %r12d
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %r11
	movq	%rsi, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r11
	adoxq	%rdx, %rcx
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbx, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %r9
	adcq	%r10, %r11
	movq	%r11, %rsi
	movq	%r9, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rdi, %rsi
	cmovb	%r10, %rcx
	cmovb	%r11, %r8
	movq	%r9, 48(%rsp)
	movq	%rsi, 56(%rsp)
	movq	%rcx, 64(%rsp)
	movq	%r8, 72(%rsp)
	movq	%r9, %r11
	movq	%rsi, %r9
	movq	%r8, %rsi
	movq	%r11, %rbx
	xorl	%r12d, %r12d
	movq	%rbx, %rdx
	mulxq	%r9, %r8, %rdi
	movq	%rbx, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %rdi
	movq	%rbx, %rdx
	mulxq	%rsi, %rdx, %rbx
	adcxq	%rdx, %r10
	adcxq	%r12, %rbx
	movq	%r9, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rbx
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %rbx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rcx, %rdx
	xorl	%r12d, %r12d
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r10, %r10
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r11, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rdi
	adcxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rcx, %r9, %rdx
	adcxq	%r9, %rbx
	adcxq	%rdx, %rbp
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r12
	adcxq	%rdx, %r13
	movq	%r11, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r10
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r10
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r9, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r9, %rdx
	xorl	%r11d, %r11d
	adcxq	%r9, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r10
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%r10, %r11
	movq	%rcx, %rdx
	movq	%r8, %rsi
	movq	%rdi, %r9
	movq	%r11, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rcx
	cmovb	%rsi, %r8
	cmovb	%r9, %rdi
	cmovb	%r10, %r11
	movq	%r8, %r10
	movq	%rdi, %rbx
	movq	%r11, %rdi
	movq	%rcx, %r11
	xorl	%r12d, %r12d
	movq	16(%rsp), %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %r9, %rsi
	movq	24(%rsp), %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	32(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	40(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%r12, %r11
	xorl	%r12d, %r12d
	movq	16(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rcx
	movq	24(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	32(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	40(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	xorl	%ebp, %ebp
	movq	16(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	24(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	32(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	40(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	movq	$0, %r12
	adoxq	%rdx, %r12
	adcxq	%rbp, %r12
	xorl	%ebp, %ebp
	movq	16(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	24(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	32(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r12
	movq	40(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rdx, %rdi
	adcxq	%rdx, %r12
	movq	$0, %rdx
	adoxq	%rdi, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbx
	movq	$4294968273, %rdi
	xorl	%ebp, %ebp
	movq	%rdi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %rsi
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rcx
	movq	%rdi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %r8
	movq	%rdi, %rdx
	mulxq	%rbx, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rdx, %rsi
	adcxq	%r11, %rcx
	adcxq	%r11, %r8
	movq	$0, %rdx
	cmovb	%rdi, %rdx
	addq	%rdx, %r9
	adcq	%r11, %rsi
	movq	%r9, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rdi, %rsi
	cmovb	%r10, %rcx
	cmovb	%r11, %r8
	movq	%r9, 80(%rsp)
	movq	%rsi, 88(%rsp)
	movq	%rcx, 96(%rsp)
	movq	%r8, 104(%rsp)
	movq	$3, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$21
.Lsfj_k1_fp_sqrt_pub$22:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$21:
	movq	%r9, %r10
	movq	%rcx, %r9
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rsi, %rbx, %rdi
	movq	%r11, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%rbx, %rbx
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rsi, %rdx
	adcxq	%rsi, %r12
	adcxq	%rdx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rbx
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rcx
	adcxq	%rdx, %rbx
	adcxq	%r10, %rdi
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r10, %rbx
	movq	%rcx, %r9
	movq	%rbx, %rsi
	movq	%rdi, %rcx
	movq	%r9, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rdi, %rsi
	cmovb	%r10, %rcx
	cmovb	%r11, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$22
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%r9, %rdi
	movq	%rsi, %rbx
	movq	%rcx, %r10
	movq	%r8, %rcx
	xorl	%ebp, %ebp
	movq	80(%rsp), %rsi
	movq	%rdi, %rdx
	mulxq	%rsi, %rsi, %r8
	movq	88(%rsp), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r8
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r9
	movq	104(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r11
	adcxq	%rbp, %rdi
	xorl	%r12d, %r12d
	movq	80(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	88(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	96(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	104(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %rdi
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	80(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	88(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	96(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %rbp
	movq	104(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %r10, %rdx
	adcxq	%r10, %rbp
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	xorl	%r12d, %r12d
	movq	80(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	88(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %rbp
	movq	96(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rbp
	adoxq	%rdx, %r10
	movq	104(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%r12, %rdx
	movq	%rdx, %rbx
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rsi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%rbx, %rdi, %rdx
	adcxq	%rdi, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %rsi
	adcxq	%rdx, %r8
	adcxq	%r10, %r9
	adcxq	%r10, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %rsi
	adcq	%r10, %r8
	movq	%r9, %rcx
	movq	%rsi, %rdx
	movq	%r8, %rdi
	movq	%rcx, %r9
	movq	%r11, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r8
	cmovb	%r9, %rcx
	cmovb	%r10, %r11
	movq	$3, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$19
.Lsfj_k1_fp_sqrt_pub$20:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$19:
	movq	%rsi, %r9
	movq	%r8, %rsi
	movq	%rcx, %r10
	movq	%r11, %rcx
	movq	%r9, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rsi, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %rbx
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %rbx
	adcxq	%rbp, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r10, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r10, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%rbx, %rbx
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%r10, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r9, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rcx
	adcxq	%rdx, %r8
	adcxq	%r10, %rdi
	adcxq	%r10, %rbx
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r10, %r8
	movq	%rcx, %rsi
	movq	%rdi, %rcx
	movq	%rbx, %r11
	movq	%rsi, %rdx
	movq	%r8, %rdi
	movq	%rcx, %r9
	movq	%r11, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r8
	cmovb	%r9, %rcx
	cmovb	%r10, %r11
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$20
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%r8, %r10
	movq	%rcx, %rdi
	movq	%r11, %rbx
	movq	%rsi, %r9
	xorl	%ebp, %ebp
	movq	80(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rsi, %r11
	movq	88(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	96(%rsp), %r8
	movq	%r9, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	104(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	104(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r9
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	88(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	96(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	104(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %r10
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	88(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	96(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rdi
	movq	104(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdi, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rdi
	xorl	%r12d, %r12d
	movq	%rdi, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rsi
	adoxq	%rdx, %r11
	movq	%rdi, %rdx
	mulxq	%r10, %r9, %rdx
	adcxq	%r9, %r11
	adoxq	%rdx, %rcx
	movq	%rdi, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %rcx
	adoxq	%rdx, %r8
	movq	%rdi, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rsi
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rdi, %rdx
	addq	%rdx, %rsi
	adcq	%r10, %r11
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	$2, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$17
.Lsfj_k1_fp_sqrt_pub$18:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$17:
	movq	%rsi, %r10
	movq	%r11, %rsi
	movq	%rcx, %r9
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rsi, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%r9, %rdx, %rbx
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %rbx
	adcxq	%rbp, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%rbx, %rbx
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rbx
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rcx
	adcxq	%rdx, %r8
	adcxq	%r10, %rdi
	adcxq	%r10, %rbx
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r10, %r8
	movq	%rcx, %rsi
	movq	%r8, %r11
	movq	%rdi, %rcx
	movq	%rbx, %r8
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$18
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%r11, %r10
	movq	%rcx, %r9
	movq	%r8, %rbx
	movq	%rsi, %rdi
	xorl	%ebp, %ebp
	movq	48(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rsi, %r11
	movq	56(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	64(%rsp), %r8
	movq	%rdi, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	72(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r8
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	64(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	72(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	56(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	64(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r10
	movq	72(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	56(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r10
	movq	64(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r9
	movq	72(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %r9
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdi, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rdi
	xorl	%r12d, %r12d
	movq	%rdi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %r11
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r11
	adoxq	%rdx, %rcx
	movq	%rdi, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adoxq	%rdx, %r8
	movq	%rdi, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rsi
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rdi, %rdx
	addq	%rdx, %rsi
	adcq	%r10, %r11
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	%rsi, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	%rcx, 128(%rsp)
	movq	%r8, 136(%rsp)
	movq	$11, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$15
.Lsfj_k1_fp_sqrt_pub$16:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$15:
	movq	%rsi, %r10
	movq	%r11, %rbx
	movq	%rcx, %rsi
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rbx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adcxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rsi
	movq	%r8, %r11
	movq	%rdi, %rcx
	movq	%r9, %r8
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$16
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%r11, %r10
	movq	%rcx, %r9
	movq	%r8, %rcx
	movq	%rsi, %r11
	xorl	%ebp, %ebp
	movq	112(%rsp), %rsi
	movq	%r11, %rdx
	mulxq	%rsi, %rbx, %rsi
	movq	120(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rsi
	movq	128(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	136(%rsp), %r12
	movq	%r11, %rdx
	mulxq	%r12, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	xorl	%ebp, %ebp
	movq	112(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rdi
	movq	120(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	128(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	136(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	112(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	120(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	128(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	136(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	112(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	120(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	128(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r9
	movq	136(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rdx, %rcx
	adcxq	%rdx, %r9
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rbx
	adoxq	%rdx, %rsi
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rbx
	adcxq	%rdx, %rsi
	adcxq	%r10, %rdi
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %rbx
	adcq	%r10, %rsi
	movq	%rbx, %rdx
	movq	%rsi, %rcx
	movq	%rdi, %r9
	movq	%r8, %r10
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	adcxq	%r11, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rbx
	cmovb	%rcx, %rsi
	cmovb	%r9, %rdi
	cmovb	%r10, %r8
	movq	%rbx, 144(%rsp)
	movq	%rsi, 152(%rsp)
	movq	%rdi, 160(%rsp)
	movq	%r8, 168(%rsp)
	movq	$22, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$13
.Lsfj_k1_fp_sqrt_pub$14:
	movq	$-1, %rcx
	cmovbe	%rcx, %rax
.Lsfj_k1_fp_sqrt_pub$13:
	movq	%rbx, %r10
	movq	%rsi, %rbx
	movq	%rdi, %rsi
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rbx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adcxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rbx
	movq	%r8, %rsi
	movq	%r9, %r8
	movq	%rbx, %rdx
	movq	%rsi, %rcx
	movq	%rdi, %r9
	movq	%r8, %r10
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	adcxq	%r11, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rbx
	cmovb	%rcx, %rsi
	cmovb	%r9, %rdi
	cmovb	%r10, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$14
	movq	$-1, %rcx
	cmovnbe	%rcx, %rax
	movq	%rbx, %rcx
	movq	%rsi, %r10
	movq	%rdi, %rbx
	movq	%r8, %rsi
	movq	%rcx, %rdi
	xorl	%ebp, %ebp
	movq	144(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %r9, %r11
	movq	152(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	160(%rsp), %r8
	movq	%rdi, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	168(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r8
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	144(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	152(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	160(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	168(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	144(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	152(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	160(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r10
	movq	168(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r10
	movq	$0, %r12
	adoxq	%rdx, %r12
	adcxq	%rbp, %r12
	xorl	%ebp, %ebp
	movq	144(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %rdi
	movq	152(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r10
	movq	160(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r12
	movq	168(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r12
	movq	$0, %rdx
	adoxq	%rsi, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbx
	movq	$4294968273, %rsi
	xorl	%ebp, %ebp
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %r11
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %r11
	adoxq	%rdx, %rcx
	movq	%rsi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbx, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %r9
	adcq	%r10, %r11
	movq	%r9, %rsi
	movq	%rcx, %rdi
	movq	%rsi, %rdx
	movq	%r11, %rcx
	movq	%rdi, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rcx, %r11
	cmovb	%r9, %rdi
	cmovb	%r10, %r8
	movq	%rsi, 176(%rsp)
	movq	%r11, 184(%rsp)
	movq	%rdi, 192(%rsp)
	movq	%r8, 200(%rsp)
	movq	$44, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$11
.Lsfj_k1_fp_sqrt_pub$12:
	movq	$-1, %rcx
	cmovbe	%rcx, %rax
.Lsfj_k1_fp_sqrt_pub$11:
	movq	%rsi, %r10
	movq	%r11, %rcx
	movq	%rdi, %rsi
	movq	%r8, %rbx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rcx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rcx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rdx, %rcx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbp
	movq	%rbx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rsi
	movq	%r8, %r11
	movq	%r9, %r8
	movq	%rsi, %rdx
	movq	%r11, %rcx
	movq	%rdi, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rcx, %r11
	cmovb	%r9, %rdi
	cmovb	%r10, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$12
	movq	$-1, %rcx
	cmovnbe	%rcx, %rax
	movq	%r11, %r10
	movq	%rdi, %r9
	movq	%r8, %rbx
	movq	%rsi, %rdi
	xorl	%ebp, %ebp
	movq	176(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rsi, %r11
	movq	184(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	192(%rsp), %r8
	movq	%rdi, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	200(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r8
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	184(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	192(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	200(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	184(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	192(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r10
	movq	200(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rdi
	movq	184(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r10
	movq	192(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r9
	movq	200(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %r9
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdi, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rdi
	xorl	%r12d, %r12d
	movq	%rdi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r11
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r11
	adoxq	%rdx, %rcx
	movq	%rdi, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adoxq	%rdx, %r8
	movq	%rdi, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rsi
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rdi, %rdx
	addq	%rdx, %rsi
	adcq	%r10, %r11
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	%rsi, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	%rcx, 128(%rsp)
	movq	%r8, 136(%rsp)
	movq	$88, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$9
.Lsfj_k1_fp_sqrt_pub$10:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$9:
	movq	%rsi, %r10
	movq	%r11, %rsi
	movq	%rcx, %r9
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rsi, %rbx, %rdi
	movq	%r11, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%rbx, %rbx
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rbx
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rcx
	adcxq	%rdx, %rbx
	adcxq	%r10, %rdi
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r10, %rbx
	movq	%rcx, %rsi
	movq	%rbx, %r11
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	movq	%r11, %rdi
	movq	%rcx, %r9
	movq	%r8, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %r11
	cmovb	%r9, %rcx
	cmovb	%r10, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$10
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%r11, %r10
	movq	%rcx, %rbx
	movq	%r8, %rcx
	movq	%rsi, %r11
	xorl	%ebp, %ebp
	movq	112(%rsp), %rsi
	movq	%r11, %rdx
	mulxq	%rsi, %r9, %rsi
	movq	120(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rsi
	movq	128(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	136(%rsp), %r12
	movq	%r11, %rdx
	mulxq	%r12, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	xorl	%ebp, %ebp
	movq	112(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rdi
	movq	120(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	128(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	136(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	112(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	120(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	128(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	136(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r10
	movq	$0, %r12
	adoxq	%rdx, %r12
	adcxq	%rbp, %r12
	xorl	%ebp, %ebp
	movq	112(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r11
	movq	120(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %r10
	movq	128(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r12
	movq	136(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %r12
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbx
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %rsi
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbx, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rdx, %rsi
	adcxq	%r11, %rdi
	adcxq	%r11, %r8
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r9
	adcq	%r11, %rsi
	movq	%r9, %rdx
	movq	%rsi, %rcx
	movq	%rdi, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rcx, %rsi
	cmovb	%r10, %rdi
	cmovb	%r11, %r8
	movq	$44, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$7
.Lsfj_k1_fp_sqrt_pub$8:
	movq	$-1, %rcx
	cmovbe	%rcx, %rax
.Lsfj_k1_fp_sqrt_pub$7:
	movq	%r9, %r10
	movq	%rdi, %r9
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rsi, %rbx, %rdi
	movq	%r11, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%rbx, %rbx
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rbx
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r9, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %r9, %rdx
	xorl	%r10d, %r10d
	adcxq	%r9, %rcx
	adcxq	%rdx, %rbx
	adcxq	%r10, %rdi
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r10, %rbx
	movq	%rcx, %r9
	movq	%rbx, %rsi
	movq	%r9, %rdx
	movq	%rsi, %rcx
	movq	%rdi, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rcx, %rsi
	cmovb	%r10, %rdi
	cmovb	%r11, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$8
	movq	$-1, %rcx
	cmovnbe	%rcx, %rax
	movq	%rsi, %r10
	movq	%r8, %rcx
	movq	%r9, %r11
	xorl	%ebp, %ebp
	movq	176(%rsp), %rsi
	movq	%r11, %rdx
	mulxq	%rsi, %r9, %rsi
	movq	184(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %rbx
	adcxq	%rdx, %rsi
	movq	192(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rbx
	movq	200(%rsp), %r12
	movq	%r11, %rdx
	mulxq	%r12, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%rbp, %r11
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rbx
	movq	184(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r8
	movq	192(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	200(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r8
	movq	184(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	192(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	200(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %r10
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	176(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r11
	movq	184(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %r10
	movq	192(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rdi
	movq	200(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rdx, %rcx
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %rsi
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rbx
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %rbx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r9
	adcq	%r10, %rsi
	movq	%r9, %rcx
	movq	%r8, %r11
	movq	%rcx, %rdx
	movq	%rsi, %rdi
	movq	%rbx, %r9
	movq	%r11, %r10
	movq	$4294968273, %r8
	xorl	%ebp, %ebp
	adcxq	%r8, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rcx
	cmovb	%rdi, %rsi
	cmovb	%r9, %rbx
	cmovb	%r10, %r11
	movq	$3, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$5
.Lsfj_k1_fp_sqrt_pub$6:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$5:
	movq	%rcx, %r10
	movq	%rsi, %rcx
	movq	%rbx, %rsi
	movq	%r11, %rbx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rcx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rcx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rdx, %rcx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbp
	movq	%rbx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%r8, %rsi
	movq	%rdi, %rbx
	movq	%r9, %r11
	movq	%rcx, %rdx
	movq	%rsi, %rdi
	movq	%rbx, %r9
	movq	%r11, %r10
	movq	$4294968273, %r8
	xorl	%ebp, %ebp
	adcxq	%r8, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rcx
	cmovb	%rdi, %rsi
	cmovb	%r9, %rbx
	cmovb	%r10, %r11
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$6
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%rsi, %r8
	movq	%rbx, %r10
	movq	%r11, %rsi
	movq	%rcx, %rdi
	xorl	%ebp, %ebp
	movq	80(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %r9, %rbx
	movq	88(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbx
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rcx
	movq	104(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r11
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r11
	movq	96(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	104(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r8, %rdx
	adcxq	%r8, %rdi
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r11
	movq	88(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	96(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	104(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	80(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	88(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r10
	movq	104(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %rdx, %rsi
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rsi, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbp
	movq	$4294968273, %rsi
	xorl	%r12d, %r12d
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%r8, %rdi, %rdx
	adcxq	%rdi, %rbx
	adoxq	%rdx, %rcx
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r11
	movq	%rsi, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %r9
	adcxq	%rdx, %rbx
	adcxq	%r10, %rcx
	adcxq	%r10, %r11
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %r9
	adcq	%r10, %rbx
	movq	%r9, %rsi
	movq	%rsi, %rdx
	movq	%rbx, %rdi
	movq	%rcx, %r9
	movq	%r11, %r10
	movq	$4294968273, %r8
	xorl	%ebp, %ebp
	adcxq	%r8, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %rbx
	cmovb	%r9, %rcx
	cmovb	%r10, %r11
	movq	$23, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$3
.Lsfj_k1_fp_sqrt_pub$4:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$3:
	movq	%rsi, %r10
	movq	%rcx, %rsi
	movq	%r11, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rbx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adcxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rsi
	movq	%r8, %rbx
	movq	%rdi, %rcx
	movq	%r9, %r11
	movq	%rsi, %rdx
	movq	%rbx, %rdi
	movq	%rcx, %r9
	movq	%r11, %r10
	movq	$4294968273, %r8
	xorl	%ebp, %ebp
	adcxq	%r8, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rdx, %rsi
	cmovb	%rdi, %rbx
	cmovb	%r9, %rcx
	cmovb	%r10, %r11
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$4
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%rbx, %r8
	movq	%rcx, %r10
	movq	%r11, %rbx
	movq	%rsi, %rdi
	xorl	%ebp, %ebp
	movq	144(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %r9, %rsi
	movq	152(%rsp), %rcx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	160(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rcx
	movq	168(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdx, %rdi
	adcxq	%rdx, %r11
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	144(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rcx
	movq	152(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r11
	movq	160(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	168(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r8, %rdx
	adcxq	%r8, %rdi
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	xorl	%ebp, %ebp
	movq	144(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r11
	movq	152(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	160(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	168(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	144(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rdi
	movq	152(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	160(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r10
	movq	168(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdi, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rdi
	xorl	%r12d, %r12d
	movq	%rdi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	%rdi, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %rcx
	movq	%rdi, %rdx
	mulxq	%r10, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %r11
	movq	%rdi, %rdx
	mulxq	%rbp, %r8, %rdx
	adcxq	%r8, %r11
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r8, %rdx
	xorl	%r10d, %r10d
	adcxq	%r8, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %rcx
	adcxq	%r10, %r11
	movq	$0, %rdx
	cmovb	%rdi, %rdx
	addq	%rdx, %r9
	adcq	%r10, %rsi
	movq	%r11, %r8
	movq	%r9, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rdi, %rsi
	cmovb	%r10, %rcx
	cmovb	%r11, %r8
	movq	$6, %rdx
	movq	%rdx, 8(%rsp)
	jmp 	.Lsfj_k1_fp_sqrt_pub$1
.Lsfj_k1_fp_sqrt_pub$2:
	movq	$-1, %rdx
	cmovbe	%rdx, %rax
.Lsfj_k1_fp_sqrt_pub$1:
	movq	%r9, %r11
	movq	%rcx, %r9
	movq	%r8, %rcx
	movq	%r11, %rdi
	xorl	%ebp, %ebp
	movq	%rdi, %rdx
	mulxq	%rsi, %r8, %rbx
	movq	%rdi, %rdx
	mulxq	%r9, %rdx, %r10
	adcxq	%rdx, %rbx
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rdi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rsi, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rdi
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rdi
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r9, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rbx, %rbx
	adoxq	%r10, %r10
	adoxq	%rdi, %rdi
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r11, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rbx
	adcxq	%rdx, %r10
	movq	%r9, %rdx
	mulxq	%r9, %rsi, %rdx
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r11, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r8
	adoxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %rbx
	adoxq	%rdx, %r10
	movq	%rsi, %rdx
	mulxq	%r13, %rdi, %rdx
	adcxq	%rdi, %r10
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r9, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r8
	adcxq	%r9, %rbx
	adcxq	%r9, %r10
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r9, %r8
	movq	%rcx, %r9
	movq	%r8, %rsi
	movq	%rbx, %rcx
	movq	%r10, %r8
	movq	%r9, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %r9
	cmovb	%rdi, %rsi
	cmovb	%r10, %rcx
	cmovb	%r11, %r8
	movq	8(%rsp), %rdx
	orq 	%rax, %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lsfj_k1_fp_sqrt_pub$2
	movq	$-1, %rdx
	cmovnbe	%rdx, %rax
	movq	%rsi, %r10
	movq	%rcx, %rdi
	movq	%r8, %rsi
	movq	%r9, %rbx
	xorl	%ebp, %ebp
	movq	48(%rsp), %rcx
	movq	%rbx, %rdx
	mulxq	%rcx, %r9, %r11
	movq	56(%rsp), %rcx
	movq	%rbx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	movq	64(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rcx
	movq	72(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %r8
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	64(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbx
	movq	72(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %r8
	movq	56(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r10
	movq	72(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %r10
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r10
	movq	64(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rdi
	movq	72(%rsp), %r12
	movq	%rsi, %rdx
	mulxq	%r12, %rdx, %rsi
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rsi, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbp
	movq	$4294968273, %rsi
	xorl	%r12d, %r12d
	movq	%rsi, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r11
	movq	%rsi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r11
	adoxq	%rdx, %rcx
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%rsi, %rdx
	mulxq	%r10, %rdi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rdi, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %rcx
	adcxq	%r10, %r8
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %r9
	adcq	%r10, %r11
	movq	%r9, %rdx
	movq	%r11, %rsi
	movq	%rcx, %r10
	movq	%r8, %rdi
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r10
	adcxq	%rbp, %rdi
	cmovb	%rdx, %r9
	cmovb	%rsi, %r11
	cmovb	%r10, %rcx
	cmovb	%rdi, %r8
	movq	%r9, %r10
	movq	%r11, %rbx
	movq	%rcx, %rsi
	movq	%r8, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rbx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adcxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rdx
	movq	%r8, %rsi
	movq	%rdi, %r10
	movq	%r9, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %rcx
	cmovb	%rsi, %r8
	cmovb	%r10, %rdi
	cmovb	%r11, %r9
	movq	%rcx, %r10
	movq	%r8, %rbx
	movq	%rdi, %rsi
	movq	%r9, %rcx
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %r8, %rdi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rbx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adcxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r11
	adcxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%r9, %rdx
	movq	%rcx, %rsi
	movq	%r8, %r9
	movq	%rdi, %r10
	movq	%rdx, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rsi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rsi, %rcx
	cmovb	%r9, %r8
	cmovb	%r10, %rdi
	cmovb	%r11, %rdx
	movq	%rcx, 112(%rsp)
	movq	%r8, 120(%rsp)
	movq	%rdi, 128(%rsp)
	movq	%rdx, 136(%rsp)
	movq	%rcx, %r11
	movq	%r8, %r9
	movq	%rdi, %rcx
	movq	%rdx, %rsi
	movq	%r11, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%r9, %r8, %rdi
	movq	%rbx, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %rdi
	movq	%rbx, %rdx
	mulxq	%rsi, %rdx, %rbx
	adcxq	%rdx, %r10
	adcxq	%rbp, %rbx
	movq	%r9, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %rbx
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %rbx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rcx, %rdx
	xorl	%r12d, %r12d
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rdi, %rdi
	adoxq	%r10, %r10
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r11, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rdi
	adcxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbx
	adcxq	%rcx, %rbp
	movq	%rsi, %rdx
	mulxq	%rsi, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r11, %rcx
	movq	$4294968273, %rsi
	xorl	%r9d, %r9d
	movq	%rsi, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r10
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r10
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r9, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r9, %rdx
	xorl	%r11d, %r11d
	adcxq	%r9, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rdi
	adcxq	%r11, %r10
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rdx
	movq	%r8, %rsi
	movq	%rdi, %r9
	movq	%r10, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r11
	cmovb	%rdx, %rcx
	cmovb	%rsi, %r8
	cmovb	%r9, %rdi
	cmovb	%r11, %r10
	xorq	16(%rsp), %rcx
	xorq	24(%rsp), %r8
	orq 	%r8, %rcx
	xorq	32(%rsp), %rdi
	orq 	%rdi, %rcx
	xorq	40(%rsp), %r10
	orq 	%r10, %rcx
	movq	%rcx, %rdx
	negq	%rdx
	orq 	%rdx, %rcx
	shrq	$63, %rcx
	movq	$1, %rdx
	subq	%rcx, %rdx
	movq	%rdx, %rsi
	negq	%rsi
	movq	(%rsp), %rdi
	orq 	%rax, %rdi
	movq	112(%rsp), %r8
	andq	%rsi, %r8
	movq	%r8, (%rdi)
	movq	120(%rsp), %r8
	andq	%rsi, %r8
	movq	%r8, 8(%rdi)
	movq	128(%rsp), %r8
	andq	%rsi, %r8
	movq	%r8, 16(%rdi)
	movq	136(%rsp), %r8
	andq	%rsi, %r8
	movq	%r8, 24(%rdi)
	movq	%rdx, %rax
	movq	208(%rsp), %rbx
	movq	216(%rsp), %rbp
	movq	224(%rsp), %r12
	movq	232(%rsp), %r13
	movq	240(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$248, %rsp
	movq	$248, %rdi
.Lsfj_k1_fp_sqrt_pub$23:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_sqrt_pub$23
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_inv_ct, %function
sfj_k1_fp_inv_ct:
	movq	%rsp, %rax
	leaq	-408(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 360(%rsp)
	movq	%rbp, 368(%rsp)
	movq	%r12, 376(%rsp)
	movq	%r13, 384(%rsp)
	movq	%r14, 392(%rsp)
	movq	%rax, 400(%rsp)
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	movq	%rdi, (%rsp)
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	%rax, %rdi
	movq	%rcx, %r9
	movq	%rdx, %r8
	movq	%rsi, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdi
	adcxq	%rbp, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r11
	cmovb	%rdi, %rax
	cmovb	%r9, %rcx
	cmovb	%r8, %rdx
	cmovb	%r11, %rsi
	movq	$4611686018427387903, %rdi
	movq	%rax, %r8
	andq	%rdi, %r8
	movq	%r8, 40(%rsp)
	shrq	$62, %rax
	movq	%rcx, %r9
	shlq	$2, %r9
	orq 	%r9, %rax
	andq	%rdi, %rax
	movq	%rax, 48(%rsp)
	shrq	$60, %rcx
	movq	%rdx, %r9
	shlq	$4, %r9
	orq 	%r9, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 56(%rsp)
	shrq	$58, %rdx
	movq	%rsi, %rcx
	shlq	$6, %rcx
	orq 	%rcx, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 64(%rsp)
	shrq	$56, %rsi
	movq	%rsi, 72(%rsp)
	movq	$4611686014132419631, %rcx
	movq	%rcx, 80(%rsp)
	movq	$4611686018427387903, %rcx
	movq	%rcx, 88(%rsp)
	movq	$4611686018427387903, %rcx
	movq	%rcx, 96(%rsp)
	movq	$4611686018427387903, %rcx
	movq	%rcx, 104(%rsp)
	movq	$255, 112(%rsp)
	movq	$0, 120(%rsp)
	movq	$0, 128(%rsp)
	movq	$0, 136(%rsp)
	movq	$0, 144(%rsp)
	movq	$0, 152(%rsp)
	movq	$1, 160(%rsp)
	movq	$0, 168(%rsp)
	movq	$0, 176(%rsp)
	movq	$0, 184(%rsp)
	movq	$0, 192(%rsp)
	movq	$-1, %rdx
	movq	%rdx, 8(%rsp)
	movq	$10, %rax
	movq	%rax, 16(%rsp)
	jmp 	.Lsfj_k1_fp_inv_ct$1
.Lsfj_k1_fp_inv_ct$2:
	movq	$-1, %rax
	cmovbe	%rax, %r10
.Lsfj_k1_fp_inv_ct$1:
	movq	8(%rsp), %rdx
	movq	80(%rsp), %rsi
	movq	40(%rsp), %rdi
	movq	$8, %rax
	movq	$0, %rcx
	movq	$0, %r8
	movq	$8, %r9
	movq	$59, %r11
	jmp 	.Lsfj_k1_fp_inv_ct$3
.Lsfj_k1_fp_inv_ct$4:
	movq	$-1, %rbx
	cmovbe	%rbx, %r10
.Lsfj_k1_fp_inv_ct$3:
	movq	%rdx, %rbx
	sarq	$63, %rbx
	movq	%rdi, %rbp
	andq	$1, %rbp
	negq	%rbp
	movq	%rsi, %r13
	xorq	%rbx, %r13
	subq	%rbx, %r13
	movq	%rax, %r14
	xorq	%rbx, %r14
	subq	%rbx, %r14
	movq	%rcx, %r12
	xorq	%rbx, %r12
	subq	%rbx, %r12
	andq	%rbp, %r13
	addq	%r13, %rdi
	andq	%rbp, %r14
	addq	%r14, %r8
	andq	%rbp, %r12
	addq	%r12, %r9
	andq	%rbp, %rbx
	xorq	%rbx, %rdx
	decq	%rdx
	movq	%rdi, %r12
	andq	%rbx, %r12
	addq	%r12, %rsi
	movq	%r8, %r12
	andq	%rbx, %r12
	addq	%r12, %rax
	movq	%r9, %r12
	andq	%rbx, %r12
	addq	%r12, %rcx
	shrq	$1, %rdi
	shlq	$1, %rax
	shlq	$1, %rcx
	decq	%r11
	cmpq	$0, %r11
	jnbe	.Lsfj_k1_fp_inv_ct$4
	movq	$-1, %rsi
	cmovnbe	%rsi, %r10
	movq	%rdx, 8(%rsp)
	movq	%r8, 24(%rsp)
	movq	%r9, 32(%rsp)
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %rsi
	sarq	$63, %rsi
	movq	%rax, %rdi
	andq	%rdx, %rdi
	movq	%rcx, %rdx
	andq	%rsi, %rdx
	addq	%rdx, %rdi
	movq	120(%rsp), %rdx
	imulq	%rax, %rdx
	movq	160(%rsp), %rsi
	imulq	%rcx, %rsi
	addq	%rsi, %rdx
	movq	$2866531139136965327, %rsi
	imulq	%rsi, %rdx
	addq	%rdi, %rdx
	movq	$4611686018427387903, %r8
	andq	%r8, %rdx
	movq	%rdi, %r9
	subq	%rdx, %r9
	movq	$0, %rdi
	movq	$0, %rsi
	movq	120(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	160(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	$4611686014132419631, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	128(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	168(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 200(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	136(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	176(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 208(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	144(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	184(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 216(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	152(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rax, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	192(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rcx, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	$255, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	sarq	$63, %r9
	andq	%r9, %r11
	subq	%r11, %rdx
	addq	%rbx, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 224(%rsp)
	shrdq	$62, %rdi, %rsi
	movq	%rsi, 232(%rsp)
	movq	$4611686018427387903, %r8
	movq	$0, %rdi
	movq	$0, %rsi
	movq	80(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	40(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	88(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	48(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 240(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	96(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	56(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 248(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	104(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	64(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 256(%rsp)
	shrdq	$62, %rdi, %rsi
	sarq	$62, %rdi
	movq	112(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	movq	%r9, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r9
	andq	%r9, %rax
	subq	%rax, %rdx
	addq	%r11, %rsi
	adcq	%rdx, %rdi
	movq	72(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %rax, %rdx
	movq	%rcx, %r11
	sarq	$63, %r11
	movq	%r9, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	sarq	$63, %r9
	andq	%r9, %rcx
	subq	%rcx, %rdx
	addq	%rax, %rsi
	adcq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%r8, %rdx
	movq	%rdx, 264(%rsp)
	shrdq	$62, %rdi, %rsi
	movq	%rsi, 272(%rsp)
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rsi
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %rax
	sarq	$63, %rax
	movq	%rcx, %rdi
	andq	%rdx, %rdi
	movq	%rsi, %rdx
	andq	%rax, %rdx
	addq	%rdx, %rdi
	movq	120(%rsp), %rdx
	imulq	%rcx, %rdx
	movq	160(%rsp), %rax
	imulq	%rsi, %rax
	addq	%rax, %rdx
	movq	$2866531139136965327, %r8
	imulq	%r8, %rdx
	addq	%rdi, %rdx
	movq	$4611686018427387903, %r8
	andq	%r8, %rdx
	movq	%rdi, %r9
	subq	%rdx, %r9
	movq	$0, %rdi
	movq	$0, %rax
	movq	120(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	160(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	$4611686014132419631, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	128(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	168(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 280(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	136(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	176(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 288(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	144(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	184(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	$4611686018427387903, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r9, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 296(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	152(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rcx, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	192(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rsi, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	$255, %r11
	movq	%r9, %rdx
	mulxq	%r11, %rbx, %rdx
	sarq	$63, %r9
	andq	%r9, %r11
	subq	%r11, %rdx
	addq	%rbx, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 304(%rsp)
	shrdq	$62, %rdi, %rax
	movq	%rax, 312(%rsp)
	movq	$4611686018427387903, %r8
	movq	$0, %rdi
	movq	$0, %rax
	movq	80(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	40(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	88(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	48(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 320(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	96(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	56(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 328(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	104(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	64(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r9
	subq	%r9, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 336(%rsp)
	shrdq	$62, %rdi, %rax
	sarq	$62, %rdi
	movq	112(%rsp), %r9
	movq	%rcx, %rdx
	mulxq	%r9, %r11, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	movq	%r9, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r9
	andq	%r9, %rcx
	subq	%rcx, %rdx
	addq	%r11, %rax
	adcq	%rdx, %rdi
	movq	72(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r9, %rdx
	movq	%rsi, %r11
	sarq	$63, %r11
	movq	%rcx, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	sarq	$63, %rcx
	andq	%rcx, %rsi
	subq	%rsi, %rdx
	addq	%r9, %rax
	adcq	%rdx, %rdi
	movq	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 344(%rsp)
	shrdq	$62, %rdi, %rax
	movq	%rax, 352(%rsp)
	movq	200(%rsp), %rax
	movq	%rax, 120(%rsp)
	movq	280(%rsp), %rax
	movq	%rax, 160(%rsp)
	movq	240(%rsp), %rax
	movq	%rax, 80(%rsp)
	movq	320(%rsp), %rax
	movq	%rax, 40(%rsp)
	movq	208(%rsp), %rax
	movq	%rax, 128(%rsp)
	movq	288(%rsp), %rax
	movq	%rax, 168(%rsp)
	movq	248(%rsp), %rax
	movq	%rax, 88(%rsp)
	movq	328(%rsp), %rax
	movq	%rax, 48(%rsp)
	movq	216(%rsp), %rax
	movq	%rax, 136(%rsp)
	movq	296(%rsp), %rax
	movq	%rax, 176(%rsp)
	movq	256(%rsp), %rax
	movq	%rax, 96(%rsp)
	movq	336(%rsp), %rax
	movq	%rax, 56(%rsp)
	movq	224(%rsp), %rax
	movq	%rax, 144(%rsp)
	movq	304(%rsp), %rax
	movq	%rax, 184(%rsp)
	movq	264(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	344(%rsp), %rax
	movq	%rax, 64(%rsp)
	movq	232(%rsp), %rax
	movq	%rax, 152(%rsp)
	movq	312(%rsp), %rax
	movq	%rax, 192(%rsp)
	movq	272(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	352(%rsp), %rax
	movq	%rax, 72(%rsp)
	movq	16(%rsp), %rax
	orq 	%r10, %rax
	decq	%rax
	movq	%rax, 16(%rsp)
	cmpq	$0, %rax
	jnbe	.Lsfj_k1_fp_inv_ct$2
	movq	$-1, %rax
	cmovnbe	%rax, %r10
	movq	120(%rsp), %rdi
	movq	128(%rsp), %r11
	movq	136(%rsp), %rcx
	movq	144(%rsp), %rdx
	movq	152(%rsp), %rax
	movq	$4611686018427387903, %r8
	movq	%rax, %rsi
	sarq	$63, %rsi
	movq	$4611686014132419631, %r9
	andq	%rsi, %r9
	addq	%r9, %rdi
	movq	%rdi, %r9
	andq	%r8, %r9
	shrq	$62, %rdi
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%r11, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %r11
	andq	%r8, %r11
	shrq	$62, %rdi
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%rcx, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %rcx
	andq	%r8, %rcx
	shrq	$62, %rdi
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%rdx, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %rdx
	andq	%r8, %rdx
	shrq	$62, %rdi
	movq	$255, %rbx
	andq	%rsi, %rbx
	addq	%rdi, %rax
	addq	%rbx, %rax
	movq	112(%rsp), %rsi
	sarq	$63, %rsi
	movq	%rsi, %rdi
	notq	%rdi
	movq	$0, %rbx
	subq	%r9, %rbx
	movq	%rbx, %rbp
	andq	%r8, %rbp
	sarq	$63, %rbx
	subq	%r11, %rbx
	movq	%rbx, %r12
	andq	%r8, %r12
	sarq	$63, %rbx
	subq	%rcx, %rbx
	movq	%rbx, %r13
	andq	%r8, %r13
	sarq	$63, %rbx
	subq	%rdx, %rbx
	movq	%rbx, %r14
	andq	%r8, %r14
	sarq	$63, %rbx
	subq	%rax, %rbx
	andq	%rdi, %r9
	andq	%rsi, %rbp
	orq 	%rbp, %r9
	andq	%rdi, %r11
	andq	%rsi, %r12
	orq 	%r12, %r11
	andq	%rdi, %rcx
	andq	%rsi, %r13
	orq 	%r13, %rcx
	andq	%rdi, %rdx
	andq	%rsi, %r14
	orq 	%r14, %rdx
	andq	%rdi, %rax
	andq	%rsi, %rbx
	orq 	%rbx, %rax
	movq	%rax, %rsi
	sarq	$63, %rsi
	movq	$4611686014132419631, %rdi
	andq	%rsi, %rdi
	addq	%rdi, %r9
	movq	%r9, %rdi
	andq	%r8, %rdi
	shrq	$62, %r9
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%r11, %r9
	addq	%rbx, %r9
	movq	%r9, %r11
	andq	%r8, %r11
	shrq	$62, %r9
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%rcx, %r9
	addq	%rbx, %r9
	movq	%r9, %rcx
	andq	%r8, %rcx
	shrq	$62, %r9
	movq	$4611686018427387903, %rbx
	andq	%rsi, %rbx
	addq	%rdx, %r9
	addq	%rbx, %r9
	movq	%r9, %rdx
	andq	%r8, %rdx
	shrq	$62, %r9
	movq	$255, %r8
	andq	%rsi, %r8
	addq	%r9, %rax
	addq	%r8, %rax
	movq	%r11, %rsi
	shlq	$62, %rsi
	orq 	%rdi, %rsi
	shrq	$2, %r11
	movq	%rcx, %r8
	shlq	$60, %r8
	orq 	%r8, %r11
	shrq	$4, %rcx
	movq	%rdx, %r8
	shlq	$58, %r8
	orq 	%r8, %rcx
	shrq	$6, %rdx
	shlq	$56, %rax
	orq 	%rax, %rdx
	movq	(%rsp), %rdi
	orq 	%r10, %rdi
	movq	%rsi, (%rdi)
	movq	%r11, 8(%rdi)
	movq	%rcx, 16(%rdi)
	movq	%rdx, 24(%rdi)
	movq	360(%rsp), %rbx
	movq	368(%rsp), %rbp
	movq	376(%rsp), %r12
	movq	384(%rsp), %r13
	movq	392(%rsp), %r14
	movq	400(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$408, %rsp
	movq	$408, %rdi
.Lsfj_k1_fp_inv_ct$5:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_inv_ct$5
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_cselect, %function
sfj_k1_fp_cselect:
	movq	%rsp, %rax
	leaq	-16(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rax, 8(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %rdx
	movq	(%rsi), %r9
	movq	8(%rsi), %r8
	movq	16(%rsi), %r10
	movq	24(%rsi), %rsi
	movq	(%rdx), %rax
	movq	8(%rdx), %r11
	movq	16(%rdx), %rbx
	movq	24(%rdx), %rdx
	testq	%rcx, %rcx
	cmovne	%rax, %r9
	cmovne	%r11, %r8
	cmovne	%rbx, %r10
	cmovne	%rdx, %rsi
	movq	%r9, (%rdi)
	movq	%r8, 8(%rdi)
	movq	%r10, 16(%rdi)
	movq	%rsi, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$16, %rsp
	movq	$16, %rdi
.Lsfj_k1_fp_cselect$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_cselect$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_neg, %function
sfj_k1_fp_neg:
	movq	%rsp, %rax
	leaq	-24(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%rsi, %rdx
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rdx
	movq	(%rdx), %rcx
	movq	8(%rdx), %rsi
	movq	16(%rdx), %rax
	movq	24(%rdx), %r8
	movq	%rcx, %rdx
	movq	%rsi, %r9
	movq	%rax, %r10
	movq	%r8, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %rcx
	cmovb	%r9, %rsi
	cmovb	%r10, %rax
	cmovb	%r11, %r8
	movq	$-4294968273, %rdx
	movq	$-1, %r9
	movq	$-1, %r10
	movq	$-1, %r11
	subq	%rcx, %rdx
	sbbq	%rsi, %r9
	sbbq	%rax, %r10
	sbbq	%r8, %r11
	movq	%rdx, %rax
	movq	%r9, %rcx
	movq	%r10, %r8
	movq	%r11, %rsi
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rax
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r8
	adcxq	%rbp, %rsi
	cmovb	%rax, %rdx
	cmovb	%rcx, %r9
	cmovb	%r8, %r10
	cmovb	%rsi, %r11
	movq	%rdx, (%rdi)
	movq	%r9, 8(%rdi)
	movq	%r10, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$24, %rsp
	movq	$24, %rdi
.Lsfj_k1_fp_neg$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_neg$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_sub, %function
sfj_k1_fp_sub:
	movq	%rsp, %rax
	leaq	-24(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%rdx, %r8
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %r8
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r8), %r9
	movq	8(%r8), %r10
	movq	16(%r8), %r11
	movq	24(%r8), %r8
	movq	$4294968273, %rbx
	movq	$0, %rbp
	subq	%r9, %rax
	sbbq	%r10, %rcx
	sbbq	%r11, %rdx
	sbbq	%r8, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	subq	%r8, %rax
	sbbq	%rbp, %rcx
	sbbq	%rbp, %rdx
	sbbq	%rbp, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	subq	%r8, %rax
	sbbq	%rbp, %rcx
	sbbq	%rbp, %rdx
	sbbq	%rbp, %rsi
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rsi, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%r8, %rax
	cmovb	%r9, %rcx
	cmovb	%r10, %rdx
	cmovb	%r11, %rsi
	movq	%rax, (%rdi)
	movq	%rcx, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%rsi, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$24, %rsp
	movq	$24, %rdi
.Lsfj_k1_fp_sub$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_sub$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_add, %function
sfj_k1_fp_add:
	movq	%rsp, %rax
	leaq	-24(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%rdx, %r8
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %r8
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r8), %r9
	movq	8(%r8), %r10
	movq	16(%r8), %r11
	movq	24(%r8), %r8
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%r9, %rax
	adcxq	%r10, %rcx
	adcxq	%r11, %rdx
	adcxq	%r8, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	xorl	%r9d, %r9d
	adcxq	%r8, %rax
	adcxq	%r9, %rcx
	adcxq	%r9, %rdx
	adcxq	%r9, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	addq	%r8, %rax
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rsi, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%r8, %rax
	cmovb	%r9, %rcx
	cmovb	%r10, %rdx
	cmovb	%r11, %rsi
	movq	%rax, (%rdi)
	movq	%rcx, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%rsi, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$24, %rsp
	movq	$24, %rdi
.Lsfj_k1_fp_add$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_add$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_sqr, %function
sfj_k1_fp_sqr:
	movq	%rsp, %rax
	leaq	-40(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%r12, 16(%rsp)
	movq	%r13, 24(%rsp)
	movq	%rax, 32(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	(%rsi), %r10
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rax
	movq	24(%rsi), %rbx
	movq	%rax, %rsi
	movq	%r10, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rcx, %r8, %rax
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adcxq	%rbp, %r11
	movq	%rcx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rsi, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r11
	movq	%rbp, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r11
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%rsi, %rdx
	xorl	%r12d, %r12d
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %rbp
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %r13
	adoxq	%r8, %r8
	adoxq	%rax, %rax
	adoxq	%r9, %r9
	adoxq	%r11, %r11
	adoxq	%rbp, %rbp
	adoxq	%r12, %r12
	adoxq	%rdx, %r13
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rax
	adcxq	%rcx, %r9
	movq	%rsi, %rdx
	mulxq	%rsi, %rdx, %rcx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbp
	movq	%rbx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %r13
	movq	%r10, %rcx
	movq	$4294968273, %rsi
	xorl	%r10d, %r10d
	movq	%rsi, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %rax
	movq	%rsi, %rdx
	mulxq	%r12, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	movq	%rsi, %rdx
	mulxq	%r13, %r11, %rdx
	adcxq	%r11, %r9
	movq	$0, %r11
	adoxq	%rdx, %r11
	adcxq	%r10, %r11
	movq	%rsi, %rdx
	mulxq	%r11, %r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%r10, %rcx
	adcxq	%rdx, %r8
	adcxq	%r11, %rax
	adcxq	%r11, %r9
	movq	$0, %rdx
	cmovb	%rsi, %rdx
	addq	%rdx, %rcx
	adcq	%r11, %r8
	movq	%rcx, %rdx
	movq	%r8, %rsi
	movq	%rax, %r10
	movq	%r9, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	cmovb	%rdx, %rcx
	cmovb	%rsi, %r8
	cmovb	%r10, %rax
	cmovb	%r11, %r9
	movq	%rcx, (%rdi)
	movq	%r8, 8(%rdi)
	movq	%rax, 16(%rdi)
	movq	%r9, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %r12
	movq	24(%rsp), %r13
	movq	32(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$40, %rsp
	movq	$40, %rdi
.Lsfj_k1_fp_sqr$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_sqr$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fp_mul, %function
sfj_k1_fp_mul:
	movq	%rsp, %rax
	leaq	-40(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%r12, 16(%rsp)
	movq	%r13, 24(%rsp)
	movq	%rax, 32(%rsp)
	movq	%rdx, %rax
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	orq 	%r10, %rax
	movq	(%rsi), %rcx
	movq	8(%rsi), %r10
	movq	16(%rsi), %r9
	movq	24(%rsi), %rdx
	movq	%rcx, %rbx
	movq	%rdx, %rcx
	xorl	%r12d, %r12d
	movq	(%rax), %rsi
	movq	%rbx, %rdx
	mulxq	%rsi, %rsi, %r8
	movq	8(%rax), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %rbp
	adcxq	%rdx, %r8
	movq	16(%rax), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rbp
	movq	24(%rax), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	(%rax), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbp
	movq	8(%rax), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbp
	adoxq	%rdx, %r11
	movq	16(%rax), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rbx
	movq	24(%rax), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	xorl	%r12d, %r12d
	movq	(%rax), %r13
	movq	%r9, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbp
	adoxq	%rdx, %r11
	movq	8(%rax), %r13
	movq	%r9, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rbx
	movq	16(%rax), %r13
	movq	%r9, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r10
	movq	24(%rax), %r13
	movq	%r9, %rdx
	mulxq	%r13, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%r12, %r9
	movq	%rcx, %r12
	xorl	%ecx, %ecx
	movq	(%rax), %r13
	movq	%r12, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rbx
	movq	8(%rax), %r13
	movq	%r12, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r10
	movq	16(%rax), %r13
	movq	%r12, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r9
	movq	24(%rax), %rax
	movq	%r12, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %r9
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%rcx, %rdx
	movq	%rdx, %rax
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r8
	adoxq	%rdx, %rbp
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rbp
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %r11
	movq	$0, %r10
	adoxq	%rax, %r10
	adcxq	%r12, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%rdx, %rsi
	adcxq	%rax, %r8
	adcxq	%r9, %rbp
	adcxq	%r9, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %rsi
	adcq	%r9, %r8
	movq	%rsi, %rax
	movq	%r8, %rcx
	movq	%rbp, %r9
	movq	%r11, %rdx
	movq	$4294968273, %r10
	xorl	%r12d, %r12d
	adcxq	%r10, %rax
	adcxq	%r12, %rcx
	adcxq	%r12, %r9
	adcxq	%r12, %rdx
	cmovb	%rax, %rsi
	cmovb	%rcx, %r8
	cmovb	%r9, %rbp
	cmovb	%rdx, %r11
	movq	%rsi, (%rdi)
	movq	%r8, 8(%rdi)
	movq	%rbp, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %r12
	movq	24(%rsp), %r13
	movq	32(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$40, %rsp
	movq	$40, %rdi
.Lsfj_k1_fp_mul$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fp_mul$1
	movq	%rsi, %rsp
	lfence
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
