	.att_syntax
	.text
	.p2align	5
	.global	sfj_k1_sign_core_ct_x86
	.global	sfj_k1_scalar_mul_base_ct_x86
	.type	sfj_k1_sign_core_ct_x86, %function
sfj_k1_sign_core_ct_x86:
	movq	%rsp, %rax
	leaq	-528(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 472(%rsp)
	movq	%rbp, 480(%rsp)
	movq	%r12, 488(%rsp)
	movq	%r13, 496(%rsp)
	movq	%r14, 504(%rsp)
	movq	%r15, 512(%rsp)
	movq	%rax, 520(%rsp)
	movq	%rsi, %r9
	lfence
	movq	$0, %rsi
	orq 	%rsi, %rdi
	orq 	%rsi, %r9
	orq 	%rsi, %rdx
	orq 	%rsi, %rcx
	orq 	%rsi, %r8
	movq	%rdi, (%rsp)
	movq	%rdx, 8(%rsp)
	movq	%rcx, 16(%rsp)
	movq	%r8, 24(%rsp)
	movq	(%r9), %rax
	movq	8(%r9), %rcx
	movq	16(%r9), %rdx
	movq	24(%r9), %rdi
	movq	%rax, %r9
	movq	%rcx, %r10
	movq	%rdx, %r8
	movq	%rdi, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%r12, %r8
	adcxq	%r13, %r11
	cmovb	%r9, %rax
	cmovb	%r10, %rcx
	cmovb	%r8, %rdx
	cmovb	%r11, %rdi
	movq	%rax, 32(%rsp)
	movq	%rcx, 40(%rsp)
	movq	%rdx, 48(%rsp)
	movq	%rdi, 56(%rsp)
	movq	16(%rsp), %rcx
	orq 	%rsi, %rcx
	movq	(%rcx), %rax
	movq	8(%rcx), %r9
	movq	16(%rcx), %r10
	movq	24(%rcx), %rdi
	movq	%rax, %rcx
	movq	%r9, %rdx
	movq	%r10, %r8
	movq	%rdi, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %rcx
	adcxq	%rbp, %rdx
	adcxq	%r12, %r8
	adcxq	%r13, %r11
	cmovb	%rcx, %rax
	cmovb	%rdx, %r9
	cmovb	%r8, %r10
	cmovb	%r11, %rdi
	movq	%rax, 64(%rsp)
	movq	%r9, 72(%rsp)
	movq	%r10, 80(%rsp)
	movq	%rdi, 88(%rsp)
	movq	8(%rsp), %rdx
	orq 	%rsi, %rdx
	movq	(%rdx), %rcx
	movq	8(%rdx), %r9
	movq	16(%rdx), %r10
	movq	24(%rdx), %r11
	movq	%rcx, %rax
	movq	%r9, %rdx
	movq	%r10, %r8
	movq	%r11, %rdi
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %rax
	adcxq	%rbp, %rdx
	adcxq	%r12, %r8
	adcxq	%r13, %rdi
	cmovb	%rax, %rcx
	cmovb	%rdx, %r9
	cmovb	%r8, %r10
	cmovb	%rdi, %r11
	movq	%rcx, 96(%rsp)
	movq	%r9, 104(%rsp)
	movq	%r10, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	24(%rsp), %rdx
	orq 	%rsi, %rdx
	leaq	376(%rsp), %rax
	movq	%rdx, 24(%rsp)
	movq	%rcx, %rdi
	andq	$1, %rdi
	decq	%rdi
	movq	$-4624529908474429119, %rdx
	movq	%rdx, %r8
	andq	%rdi, %r8
	movq	$-4994812053365940165, %rdx
	movq	%rdx, %rbx
	andq	%rdi, %rbx
	movq	$-2, %rbp
	andq	%rdi, %rbp
	movq	$-1, %rdx
	andq	%rdi, %rdx
	xorl	%edi, %edi
	adcxq	%r8, %rcx
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%rdx, %r11
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	shrq	$1, %rcx
	movq	%r9, %rdx
	shlq	$63, %rdx
	orq 	%rdx, %rcx
	movq	%r9, %rdx
	shrq	$1, %rdx
	movq	%r10, %rdi
	shlq	$63, %rdi
	orq 	%rdi, %rdx
	movq	%r10, %rdi
	shrq	$1, %rdi
	movq	%r11, %r8
	shlq	$63, %r8
	orq 	%r8, %rdi
	movq	%r11, %r8
	shrq	$1, %r8
	shlq	$63, %rbx
	orq 	%rbx, %r8
	movq	$128, %r9
	movq	%rcx, %r10
	andq	$16777215, %r10
	movq	%r10, 288(%rsp)
	movq	%rcx, %r10
	shrq	$24, %r10
	andq	$16777215, %r10
	movq	%r10, 296(%rsp)
	shrq	$48, %rcx
	movq	%rdx, %r10
	shlq	$16, %r10
	orq 	%r10, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 304(%rsp)
	movq	%rdx, %rcx
	shrq	$8, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 312(%rsp)
	movq	%rdx, %rcx
	shrq	$32, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 320(%rsp)
	shrq	$56, %rdx
	movq	%rdi, %r10
	shlq	$8, %r10
	orq 	%r10, %rdx
	andq	$16777215, %rdx
	movq	%rdx, 328(%rsp)
	movq	%rdi, %rcx
	shrq	$16, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 336(%rsp)
	shrq	$40, %rdi
	andq	$16777215, %rdi
	movq	%rdi, 344(%rsp)
	movq	%r8, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 352(%rsp)
	movq	%r8, %rcx
	shrq	$24, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 360(%rsp)
	shrq	$48, %r8
	shlq	$16, %r9
	orq 	%r9, %r8
	andq	$16777215, %r8
	movq	%r8, 368(%rsp)
	movq	288(%rsp), %rcx
	shrq	$3, %rcx
	movq	%rcx, %rdi
	andq	$1, %rdi
	movq	%rcx, %rdx
	shrq	$3, %rdx
	andq	$2, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$6, %rdx
	andq	$4, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$9, %rdx
	andq	$8, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$12, %rdx
	andq	$16, %rdx
	orq 	%rdx, %rdi
	shrq	$20, %rcx
	andq	$1, %rcx
	movq	$1, %rdx
	subq	%rcx, %rdx
	movq	%rdx, %r8
	negq	%r8
	movq	%rdi, %rcx
	xorq	%r8, %rcx
	andq	$31, %rcx
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	leaq	224(%rsp), %r9
	leaq	-8(%rsp), %rsp
	call	.Lcomb_select_row32$1
.Lsfj_k1_sign_core_ct_x86$10:
	leaq	8(%rsp), %rsp
	movq	(%r9), %rcx
	movq	%rcx, (%rax)
	movq	32(%r9), %rcx
	movq	%rcx, 32(%rax)
	movq	8(%r9), %rcx
	movq	%rcx, 8(%rax)
	movq	40(%r9), %rcx
	movq	%rcx, 40(%rax)
	movq	16(%r9), %rcx
	movq	%rcx, 16(%rax)
	movq	48(%r9), %rcx
	movq	%rcx, 48(%rax)
	movq	24(%r9), %rcx
	movq	%rcx, 24(%rax)
	movq	56(%r9), %rcx
	movq	%rcx, 56(%rax)
	movq	$1, 64(%rax)
	movq	$0, 72(%rax)
	movq	$0, 80(%rax)
	movq	$0, 88(%rax)
	leaq	288(%rsp), %rdi
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	movq	$3, %rcx
	movq	$1, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_sign_core_ct_x86$9:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_sign_core_ct_x86$8:
	leaq	256(%rsp), %rsp
	leaq	288(%rsp), %rdi
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	movq	$2, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_sign_core_ct_x86$7:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_sign_core_ct_x86$6:
	leaq	256(%rsp), %rsp
	leaq	288(%rsp), %rdi
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	movq	$1, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_sign_core_ct_x86$5:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_sign_core_ct_x86$4:
	leaq	256(%rsp), %rsp
	leaq	288(%rsp), %rdi
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	movq	$0, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_sign_core_ct_x86$3:
	leaq	88(%rsp), %rsp
	movq	64(%rax), %rcx
	movq	72(%rax), %r9
	movq	80(%rax), %rdx
	movq	88(%rax), %rdi
	movq	%rcx, %r8
	movq	%r9, %r10
	movq	%rdx, %r11
	movq	%rdi, %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rbp, %r8
	adcxq	%r12, %r10
	adcxq	%r12, %r11
	adcxq	%r12, %rbx
	cmovb	%r8, %rcx
	cmovb	%r10, %r9
	cmovb	%r11, %rdx
	cmovb	%rbx, %rdi
	movq	%rcx, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%rdi, 152(%rsp)
	leaq	128(%rsp), %r9
	leaq	160(%rsp), %rcx
	leaq	-352(%rsp), %rsp
	call	.Lfp_inv_ct_fn$1
.Lsfj_k1_sign_core_ct_x86$2:
	leaq	352(%rsp), %rsp
	movq	(%rax), %rcx
	movq	8(%rax), %r9
	movq	16(%rax), %rdx
	movq	24(%rax), %r12
	movq	%rcx, %r11
	movq	%r9, %rcx
	movq	%rdx, %rax
	xorl	%ebp, %ebp
	movq	160(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	168(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	176(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	184(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%rbp, %r11
	xorl	%ebp, %ebp
	movq	160(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	168(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	176(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	184(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	160(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	168(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	176(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	184(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rax, %rdx
	adcxq	%rax, %rcx
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rbp, %rax
	xorl	%ebp, %ebp
	movq	160(%rsp), %rbx
	movq	%r12, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	168(%rsp), %rbx
	movq	%r12, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	176(%rsp), %rbx
	movq	%r12, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	184(%rsp), %rbx
	movq	%r12, %rdx
	mulxq	%rbx, %rdx, %rbx
	adcxq	%rdx, %rax
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%rbp, %rdx
	movq	%rax, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rax
	xorl	%r12d, %r12d
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	%rax, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %r8
	movq	%rax, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r8
	adoxq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%rbp, %rcx, %rdx
	adcxq	%rcx, %r10
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r12, %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rcx, %rdx
	xorl	%r11d, %r11d
	adcxq	%rcx, %rdi
	adcxq	%rdx, %r9
	adcxq	%r11, %r8
	adcxq	%r11, %r10
	movq	$0, %rcx
	cmovb	%rax, %rcx
	addq	%rcx, %rdi
	adcq	%r11, %r9
	movq	%rdi, %rax
	movq	%r9, %rdx
	movq	%r8, %r11
	movq	%r10, %rcx
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rax
	adcxq	%rbp, %rdx
	adcxq	%rbp, %r11
	adcxq	%rbp, %rcx
	cmovb	%rax, %rdi
	cmovb	%rdx, %r9
	cmovb	%r11, %r8
	cmovb	%rcx, %r10
	movq	%rdi, %rax
	movq	%r9, %rdx
	movq	%r8, %r11
	movq	%r10, %rcx
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %rax
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	adcxq	%r13, %rcx
	cmovb	%rax, %rdi
	cmovb	%rdx, %r9
	cmovb	%r11, %r8
	cmovb	%rcx, %r10
	movq	%rdi, 160(%rsp)
	movq	%r9, 168(%rsp)
	movq	%r8, 176(%rsp)
	movq	%r10, 184(%rsp)
	leaq	96(%rsp), %r8
	leaq	192(%rsp), %rcx
	leaq	-352(%rsp), %rsp
	call	.Lfn_inv_ct_fn$1
.Lsfj_k1_sign_core_ct_x86$1:
	leaq	352(%rsp), %rsp
	movq	160(%rsp), %rax
	movq	168(%rsp), %rbp
	movq	176(%rsp), %rdx
	movq	184(%rsp), %rcx
	movq	%rax, %r11
	movq	%rdx, %rax
	xorl	%r12d, %r12d
	movq	32(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	40(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	48(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r12, %r11
	xorl	%r12d, %r12d
	movq	32(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	40(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	48(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	56(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%r12, %rbx
	xorl	%ebp, %ebp
	movq	32(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	movq	40(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	48(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r11
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rax, %rdx
	adcxq	%rax, %rbx
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rbp, %rax
	xorl	%ebp, %ebp
	movq	32(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	40(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r11
	adoxq	%rdx, %rbx
	movq	48(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %rax
	movq	56(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %rax
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r11, 32(%rsp)
	movq	%rbx, 40(%rsp)
	movq	%rax, 48(%rsp)
	movq	%rcx, 56(%rsp)
	movq	$4624529908474429119, %rax
	xorl	%ecx, %ecx
	movq	32(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	40(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %r8
	movq	48(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r8
	adoxq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rax, %rdx
	adcxq	%rax, %r10
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rcx, %rax
	movq	$4994812053365940164, %rcx
	xorl	%r11d, %r11d
	movq	32(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	40(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	48(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%r11, %rdx
	xorl	%ecx, %ecx
	movq	32(%rsp), %r11
	adcxq	%r11, %r8
	movq	40(%rsp), %r11
	adcxq	%r11, %r10
	movq	48(%rsp), %r11
	adcxq	%r11, %rax
	movq	56(%rsp), %r11
	adcxq	%r11, %rdx
	movq	$0, %rbx
	adcxq	%rcx, %rbx
	movq	%rax, %rcx
	movq	%rdx, %r11
	movq	$0, %rax
	movq	$4624529908474429119, %rdx
	movq	%rdx, %r12
	xorl	%ebp, %ebp
	movq	%r12, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r9
	movq	%r12, %rdx
	mulxq	%r11, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	adoxq	%rbp, %r10
	adcxq	%rbp, %r10
	adoxq	%rbp, %rax
	adcxq	%rbp, %rax
	movq	$4994812053365940164, %rdx
	movq	%rdx, %r12
	xorl	%ebp, %ebp
	movq	%r12, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r8
	movq	%r12, %rdx
	mulxq	%r11, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	adoxq	%rbp, %rax
	adcxq	%rbp, %rax
	xorl	%edx, %edx
	adcxq	%rcx, %r8
	adcxq	%r11, %r10
	adcxq	%rdx, %rax
	movq	%rbx, %rcx
	negq	%rcx
	movq	$4624529908474429119, %rdx
	andq	%rcx, %rdx
	movq	$4994812053365940164, %r11
	andq	%rcx, %r11
	xorl	%ecx, %ecx
	adcxq	%rdx, %r8
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	xorl	%ecx, %ecx
	movq	$4624529908474429119, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rdi
	adoxq	%rdx, %r9
	movq	$4994812053365940164, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %r8
	adcxq	%rax, %r8
	adoxq	%rcx, %r10
	adcxq	%rcx, %r10
	movq	$0, %rax
	adoxq	%rcx, %rax
	adcxq	%rcx, %rax
	movq	%rax, %rcx
	negq	%rcx
	movq	$4624529908474429119, %rdx
	andq	%rcx, %rdx
	movq	$4994812053365940164, %r11
	andq	%rcx, %r11
	xorl	%ecx, %ecx
	adcxq	%rdx, %rdi
	adcxq	%r11, %r9
	adcxq	%rax, %r8
	adcxq	%rcx, %r10
	movq	%rdi, %rax
	movq	%r9, %rdx
	movq	%r8, %r11
	movq	%r10, %rcx
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %rax
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	adcxq	%r13, %rcx
	cmovb	%rax, %rdi
	cmovb	%rdx, %r9
	cmovb	%r11, %r8
	cmovb	%rcx, %r10
	movq	64(%rsp), %rax
	movq	72(%rsp), %rcx
	movq	80(%rsp), %rdx
	movq	88(%rsp), %r11
	xorl	%ebx, %ebx
	adcxq	%rdi, %rax
	adcxq	%r9, %rcx
	adcxq	%r8, %rdx
	adcxq	%r10, %r11
	movq	$4624529908474429119, %rdi
	movq	$4994812053365940164, %r8
	movq	$1, %r9
	movq	$0, %r10
	cmovb	%rdi, %r10
	movq	$0, %rbx
	cmovb	%r8, %rbx
	movq	$0, %rbp
	cmovb	%r9, %rbp
	xorl	%r12d, %r12d
	adcxq	%r10, %rax
	adcxq	%rbx, %rcx
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%rdi, %r10
	movq	$0, %rdi
	cmovb	%r8, %rdi
	movq	$0, %r8
	cmovb	%r9, %r8
	xorl	%r9d, %r9d
	adcxq	%r10, %rax
	adcxq	%rdi, %rcx
	adcxq	%r8, %rdx
	adcxq	%r9, %r11
	movq	%rax, %rdi
	movq	%rcx, %r9
	movq	%rdx, %r8
	movq	%r11, %r10
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %rdi
	adcxq	%rbp, %r9
	adcxq	%r12, %r8
	adcxq	%r13, %r10
	cmovb	%rdi, %rax
	cmovb	%r9, %rcx
	cmovb	%r8, %rdx
	cmovb	%r10, %r11
	movq	%rax, %rdi
	movq	%rdx, %rax
	movq	%r11, %r8
	movq	%rdi, %r11
	xorl	%ebp, %ebp
	movq	192(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	200(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %rbx
	adcxq	%rdx, %r9
	movq	208(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %rbx
	movq	216(%rsp), %r12
	movq	%r11, %rdx
	mulxq	%r12, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%rbp, %r11
	xorl	%ebp, %ebp
	movq	192(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rbx
	movq	200(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %r10
	movq	208(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	216(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	192(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %r10
	movq	200(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	208(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r11
	adoxq	%rdx, %rcx
	movq	216(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rax, %rdx
	adcxq	%rax, %rcx
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rbp, %rax
	xorl	%ebp, %ebp
	movq	192(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	200(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r11
	adoxq	%rdx, %rcx
	movq	208(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rax
	movq	216(%rsp), %r12
	movq	%r8, %rdx
	mulxq	%r12, %r8, %rdx
	adcxq	%r8, %rax
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	movq	%r11, 192(%rsp)
	movq	%rcx, 200(%rsp)
	movq	%rax, 208(%rsp)
	movq	%r8, 216(%rsp)
	movq	$4624529908474429119, %rax
	xorl	%ecx, %ecx
	movq	192(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rdi
	adoxq	%rdx, %r9
	movq	200(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rbx
	movq	208(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rbx
	adoxq	%rdx, %r10
	movq	216(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %rax, %rdx
	adcxq	%rax, %r10
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rcx, %rax
	movq	$4994812053365940164, %rcx
	xorl	%r8d, %r8d
	movq	192(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r9
	adoxq	%rdx, %rbx
	movq	200(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rbx
	adoxq	%rdx, %r10
	movq	208(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rax
	movq	216(%rsp), %r11
	movq	%rcx, %rdx
	mulxq	%r11, %rdx, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%r8, %rdx
	xorl	%ecx, %ecx
	movq	192(%rsp), %r11
	adcxq	%r11, %rbx
	movq	200(%rsp), %r11
	adcxq	%r11, %r10
	movq	208(%rsp), %r11
	adcxq	%r11, %rax
	movq	216(%rsp), %r11
	adcxq	%r11, %rdx
	movq	$0, %r8
	adcxq	%rcx, %r8
	movq	%rax, %rcx
	movq	%rdx, %r11
	movq	$0, %rax
	movq	$4624529908474429119, %rdx
	movq	%rdx, %r12
	xorl	%ebp, %ebp
	movq	%r12, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r9
	movq	%r12, %rdx
	mulxq	%r11, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	adoxq	%rbp, %r10
	adcxq	%rbp, %r10
	adoxq	%rbp, %rax
	adcxq	%rbp, %rax
	movq	$4994812053365940164, %rdx
	movq	%rdx, %r12
	xorl	%ebp, %ebp
	movq	%r12, %rdx
	mulxq	%rcx, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %rbx
	movq	%r12, %rdx
	mulxq	%r11, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	adoxq	%rbp, %rax
	adcxq	%rbp, %rax
	xorl	%edx, %edx
	adcxq	%rcx, %rbx
	adcxq	%r11, %r10
	adcxq	%rdx, %rax
	movq	%r8, %rcx
	negq	%rcx
	movq	$4624529908474429119, %rdx
	andq	%rcx, %rdx
	movq	$4994812053365940164, %r11
	andq	%rcx, %r11
	xorl	%ecx, %ecx
	adcxq	%rdx, %rbx
	adcxq	%r11, %r10
	adcxq	%r8, %rax
	xorl	%ecx, %ecx
	movq	$4624529908474429119, %rdx
	movq	%rdx, %r8
	movq	%rax, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rdi
	adoxq	%rdx, %r9
	movq	$4994812053365940164, %rdx
	movq	%rdx, %r8
	movq	%rax, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rbx
	adcxq	%rax, %rbx
	adoxq	%rcx, %r10
	adcxq	%rcx, %r10
	movq	$0, %rax
	adoxq	%rcx, %rax
	adcxq	%rcx, %rax
	movq	%rax, %rcx
	negq	%rcx
	movq	$4624529908474429119, %rdx
	andq	%rcx, %rdx
	movq	$4994812053365940164, %r8
	andq	%rcx, %r8
	xorl	%ecx, %ecx
	adcxq	%rdx, %rdi
	adcxq	%r8, %r9
	adcxq	%rax, %rbx
	adcxq	%rcx, %r10
	movq	%rdi, %rax
	movq	%r9, %rdx
	movq	%rbx, %r8
	movq	%r10, %rcx
	movq	$4624529908474429119, %r11
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%r11, %rax
	adcxq	%rbp, %rdx
	adcxq	%r12, %r8
	adcxq	%r13, %rcx
	cmovb	%rax, %rdi
	cmovb	%rdx, %r9
	cmovb	%r8, %rbx
	cmovb	%rcx, %r10
	movq	%rdi, 192(%rsp)
	movq	%r9, 200(%rsp)
	movq	%rbx, 208(%rsp)
	movq	%r10, 216(%rsp)
	movq	128(%rsp), %rax
	orq 	136(%rsp), %rax
	orq 	144(%rsp), %rax
	orq 	152(%rsp), %rax
	movq	%rax, %rcx
	negq	%rcx
	orq 	%rcx, %rax
	sarq	$63, %rax
	movq	96(%rsp), %rcx
	orq 	104(%rsp), %rcx
	orq 	112(%rsp), %rcx
	orq 	120(%rsp), %rcx
	movq	%rcx, %rdx
	negq	%rdx
	orq 	%rdx, %rcx
	sarq	$63, %rcx
	movq	160(%rsp), %rdx
	orq 	168(%rsp), %rdx
	orq 	176(%rsp), %rdx
	orq 	184(%rsp), %rdx
	movq	%rdx, %rdi
	negq	%rdi
	orq 	%rdi, %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %rdi
	orq 	200(%rsp), %rdi
	orq 	208(%rsp), %rdi
	orq 	216(%rsp), %rdi
	movq	%rdi, %r8
	negq	%r8
	orq 	%r8, %rdi
	sarq	$63, %rdi
	andq	%rcx, %rax
	andq	%rdx, %rax
	andq	%rdi, %rax
	movq	(%rsp), %rdi
	orq 	%rsi, %rdi
	movq	160(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, (%rdi)
	movq	192(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 32(%rdi)
	movq	168(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 8(%rdi)
	movq	200(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 40(%rdi)
	movq	176(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 16(%rdi)
	movq	208(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 48(%rdi)
	movq	184(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 24(%rdi)
	movq	216(%rsp), %rcx
	andq	%rax, %rcx
	movq	%rcx, 56(%rdi)
	andq	$2, %rax
	movq	$2, %rcx
	subq	%rax, %rcx
	movq	%rcx, %rax
	movq	472(%rsp), %rbx
	movq	480(%rsp), %rbp
	movq	488(%rsp), %r12
	movq	496(%rsp), %r13
	movq	504(%rsp), %r14
	movq	512(%rsp), %r15
	movq	520(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$888, %rsp
	movq	$888, %rdi
.Lsfj_k1_sign_core_ct_x86$11:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_sign_core_ct_x86$11
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_scalar_mul_base_ct_x86, %function
sfj_k1_scalar_mul_base_ct_x86:
	movq	%rsp, %rax
	leaq	-392(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 336(%rsp)
	movq	%rbp, 344(%rsp)
	movq	%r12, 352(%rsp)
	movq	%r13, 360(%rsp)
	movq	%r14, 368(%rsp)
	movq	%r15, 376(%rsp)
	movq	%rax, 384(%rsp)
	movq	%rsi, %rax
	lfence
	movq	$0, %rsi
	orq 	%rsi, %rdi
	orq 	%rsi, %rax
	orq 	%rsi, %rdx
	movq	%rdi, (%rsp)
	movq	(%rax), %rcx
	movq	8(%rax), %rdi
	movq	16(%rax), %r8
	movq	24(%rax), %r9
	movq	%rcx, %rax
	movq	%rdi, %r10
	movq	%r8, %r11
	movq	%r9, %rbx
	movq	$4624529908474429119, %rbp
	movq	$4994812053365940164, %r12
	movq	$1, %r13
	xorl	%r14d, %r14d
	adcxq	%rbp, %rax
	adcxq	%r12, %r10
	adcxq	%r13, %r11
	adcxq	%r14, %rbx
	cmovb	%rax, %rcx
	cmovb	%r10, %rdi
	cmovb	%r11, %r8
	cmovb	%rbx, %r9
	leaq	240(%rsp), %rax
	movq	%rdx, 8(%rsp)
	movq	%rcx, %r10
	andq	$1, %r10
	decq	%r10
	movq	$-4624529908474429119, %rdx
	movq	%rdx, %rbx
	andq	%r10, %rbx
	movq	$-4994812053365940165, %rdx
	movq	%rdx, %rbp
	andq	%r10, %rbp
	movq	$-2, %r12
	andq	%r10, %r12
	movq	$-1, %rdx
	andq	%r10, %rdx
	xorl	%r11d, %r11d
	adcxq	%rbx, %rcx
	adcxq	%rbp, %rdi
	adcxq	%r12, %r8
	adcxq	%rdx, %r9
	movq	$0, %r10
	adcxq	%r11, %r10
	shrq	$1, %rcx
	movq	%rdi, %rdx
	shlq	$63, %rdx
	orq 	%rdx, %rcx
	movq	%rdi, %rdx
	shrq	$1, %rdx
	movq	%r8, %rdi
	shlq	$63, %rdi
	orq 	%rdi, %rdx
	movq	%r8, %rdi
	shrq	$1, %rdi
	movq	%r9, %r8
	shlq	$63, %r8
	orq 	%r8, %rdi
	movq	%r9, %r8
	shrq	$1, %r8
	shlq	$63, %r10
	orq 	%r10, %r8
	movq	$128, %r9
	movq	%rcx, %r10
	andq	$16777215, %r10
	movq	%r10, 152(%rsp)
	movq	%rcx, %r10
	shrq	$24, %r10
	andq	$16777215, %r10
	movq	%r10, 160(%rsp)
	shrq	$48, %rcx
	movq	%rdx, %r10
	shlq	$16, %r10
	orq 	%r10, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 168(%rsp)
	movq	%rdx, %rcx
	shrq	$8, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 176(%rsp)
	movq	%rdx, %rcx
	shrq	$32, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 184(%rsp)
	shrq	$56, %rdx
	movq	%rdi, %r10
	shlq	$8, %r10
	orq 	%r10, %rdx
	andq	$16777215, %rdx
	movq	%rdx, 192(%rsp)
	movq	%rdi, %rcx
	shrq	$16, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 200(%rsp)
	shrq	$40, %rdi
	andq	$16777215, %rdi
	movq	%rdi, 208(%rsp)
	movq	%r8, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 216(%rsp)
	movq	%r8, %rcx
	shrq	$24, %rcx
	andq	$16777215, %rcx
	movq	%rcx, 224(%rsp)
	shrq	$48, %r8
	shlq	$16, %r9
	orq 	%r9, %r8
	andq	$16777215, %r8
	movq	%r8, 232(%rsp)
	movq	152(%rsp), %rcx
	shrq	$3, %rcx
	movq	%rcx, %rdi
	andq	$1, %rdi
	movq	%rcx, %rdx
	shrq	$3, %rdx
	andq	$2, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$6, %rdx
	andq	$4, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$9, %rdx
	andq	$8, %rdx
	orq 	%rdx, %rdi
	movq	%rcx, %rdx
	shrq	$12, %rdx
	andq	$16, %rdx
	orq 	%rdx, %rdi
	shrq	$20, %rcx
	andq	$1, %rcx
	movq	$1, %rdx
	subq	%rcx, %rdx
	movq	%rdx, %r8
	negq	%r8
	movq	%rdi, %rcx
	xorq	%r8, %rcx
	andq	$31, %rcx
	movq	8(%rsp), %r8
	orq 	%rsi, %r8
	leaq	88(%rsp), %r9
	leaq	-8(%rsp), %rsp
	call	.Lcomb_select_row32$1
.Lsfj_k1_scalar_mul_base_ct_x86$9:
	leaq	8(%rsp), %rsp
	movq	(%r9), %rcx
	movq	%rcx, (%rax)
	movq	32(%r9), %rcx
	movq	%rcx, 32(%rax)
	movq	8(%r9), %rcx
	movq	%rcx, 8(%rax)
	movq	40(%r9), %rcx
	movq	%rcx, 40(%rax)
	movq	16(%r9), %rcx
	movq	%rcx, 16(%rax)
	movq	48(%r9), %rcx
	movq	%rcx, 48(%rax)
	movq	24(%r9), %rcx
	movq	%rcx, 24(%rax)
	movq	56(%r9), %rcx
	movq	%rcx, 56(%rax)
	movq	$1, 64(%rax)
	movq	$0, 72(%rax)
	movq	$0, 80(%rax)
	movq	$0, 88(%rax)
	leaq	152(%rsp), %rdi
	movq	8(%rsp), %r8
	orq 	%rsi, %r8
	movq	$3, %rcx
	movq	$1, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_scalar_mul_base_ct_x86$8:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_scalar_mul_base_ct_x86$7:
	leaq	256(%rsp), %rsp
	leaq	152(%rsp), %rdi
	movq	8(%rsp), %r8
	orq 	%rsi, %r8
	movq	$2, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_scalar_mul_base_ct_x86$6:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_scalar_mul_base_ct_x86$5:
	leaq	256(%rsp), %rsp
	leaq	152(%rsp), %rdi
	movq	8(%rsp), %r8
	orq 	%rsi, %r8
	movq	$1, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_scalar_mul_base_ct_x86$4:
	leaq	88(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_dbl$1
.Lsfj_k1_scalar_mul_base_ct_x86$3:
	leaq	256(%rsp), %rsp
	leaq	152(%rsp), %rdi
	movq	8(%rsp), %r8
	orq 	%rsi, %r8
	movq	$0, %rcx
	movq	$0, %rdx
	leaq	-88(%rsp), %rsp
	call	.Lct_comb_phase_fn$1
.Lsfj_k1_scalar_mul_base_ct_x86$2:
	leaq	88(%rsp), %rsp
	movq	64(%rax), %rcx
	movq	72(%rax), %rdx
	movq	80(%rax), %rdi
	movq	88(%rax), %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rdi, %r11
	movq	%r8, %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r12, %r11
	adcxq	%r12, %rbx
	cmovb	%r9, %rcx
	cmovb	%r10, %rdx
	cmovb	%r11, %rdi
	cmovb	%rbx, %r8
	movq	%rcx, %r9
	orq 	%rdx, %r9
	orq 	%rdi, %r9
	orq 	%r8, %r9
	movq	%r9, %r10
	negq	%r10
	orq 	%r10, %r9
	shrq	$63, %r9
	movq	%r9, %r10
	negq	%r10
	movq	%r9, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%rdx, 32(%rsp)
	movq	%rdi, 40(%rsp)
	movq	%r8, 48(%rsp)
	leaq	24(%rsp), %r9
	leaq	56(%rsp), %rcx
	leaq	-352(%rsp), %rsp
	call	.Lfp_inv_ct_fn$1
.Lsfj_k1_scalar_mul_base_ct_x86$1:
	leaq	352(%rsp), %rsp
	movq	(%rax), %rcx
	movq	8(%rax), %r9
	movq	16(%rax), %rbp
	movq	24(%rax), %r12
	movq	%rcx, %r11
	movq	%r9, %rcx
	xorl	%r13d, %r13d
	movq	56(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	64(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	72(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	80(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	56(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	64(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	72(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	80(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	56(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	64(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	72(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	80(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	56(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	64(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	72(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	80(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	%rdi, %rcx
	movq	%r9, %rdx
	movq	%r8, %r11
	movq	%r10, %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rbp, %rcx
	adcxq	%r12, %rdx
	adcxq	%r12, %r11
	adcxq	%r12, %rbx
	cmovb	%rcx, %rdi
	cmovb	%rdx, %r9
	cmovb	%r11, %r8
	cmovb	%rbx, %r10
	movq	%rdi, 24(%rsp)
	movq	%r9, 32(%rsp)
	movq	%r8, 40(%rsp)
	movq	%r10, 48(%rsp)
	movq	32(%rax), %rcx
	movq	40(%rax), %r9
	movq	48(%rax), %rdx
	movq	56(%rax), %rdi
	movq	%rcx, %rbx
	movq	%rdx, %rax
	movq	%rdi, %rcx
	xorl	%ebp, %ebp
	movq	56(%rsp), %rdi
	movq	%rbx, %rdx
	mulxq	%rdi, %rdi, %r11
	movq	64(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r11
	movq	72(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	80(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rdx, %rbx
	adcxq	%rdx, %r10
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	56(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r11
	adoxq	%rdx, %r8
	movq	64(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	movq	72(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	80(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %rbx
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	56(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	movq	64(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	72(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %r9
	movq	80(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rax, %rdx
	adcxq	%rax, %r9
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rbp, %rax
	xorl	%ebp, %ebp
	movq	56(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adoxq	%rdx, %r9
	movq	72(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rax
	movq	80(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rdx, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%rbp, %rdx
	movq	%rax, %rcx
	movq	%rdx, %rbp
	movq	$4294968273, %rax
	xorl	%r12d, %r12d
	movq	%rax, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r11
	adoxq	%rdx, %r8
	movq	%rax, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r8
	adoxq	%rcx, %r10
	movq	%rax, %rdx
	mulxq	%rbp, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adoxq	%rcx, %r9
	adcxq	%r12, %r9
	movq	%rax, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%r9d, %r9d
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r11
	adcxq	%r9, %r8
	adcxq	%r9, %r10
	movq	$0, %rcx
	cmovb	%rax, %rcx
	addq	%rcx, %rdi
	adcq	%r9, %r11
	movq	%rdi, %rax
	movq	%r11, %rdx
	movq	%r8, %rcx
	movq	%r10, %r9
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rax
	adcxq	%rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rbp, %r9
	cmovb	%rax, %rdi
	cmovb	%rdx, %r11
	cmovb	%rcx, %r8
	cmovb	%r9, %r10
	movq	%rdi, 56(%rsp)
	movq	%r11, 64(%rsp)
	movq	%r8, 72(%rsp)
	movq	%r10, 80(%rsp)
	movq	(%rsp), %rdi
	orq 	%rsi, %rdi
	movq	16(%rsp), %r10
	movq	24(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, (%rdi)
	movq	56(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 32(%rdi)
	movq	32(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 8(%rdi)
	movq	64(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 40(%rdi)
	movq	40(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 16(%rdi)
	movq	72(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 48(%rdi)
	movq	48(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 24(%rdi)
	movq	80(%rsp), %rax
	andq	%r10, %rax
	movq	%rax, 56(%rdi)
	movq	8(%rsp), %rax
	movq	336(%rsp), %rbx
	movq	344(%rsp), %rbp
	movq	352(%rsp), %r12
	movq	360(%rsp), %r13
	movq	368(%rsp), %r14
	movq	376(%rsp), %r15
	movq	384(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$752, %rsp
	movq	$752, %rdi
.Lsfj_k1_scalar_mul_base_ct_x86$10:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_scalar_mul_base_ct_x86$10
	movq	%rsi, %rsp
	lfence
	ret
.Lct_comb_phase_fn$1:
	movq	%r8, 8(%rsp)
	movq	%rcx, 16(%rsp)
	movq	%rdx, 24(%rsp)
	jmp 	.Lct_comb_phase_fn$2
.Lct_comb_phase_fn$3:
	movq	$-1, %rcx
	cmovnb	%rcx, %rsi
.Lct_comb_phase_fn$2:
	movq	24(%rsp), %r8
	orq 	%rsi, %r8
	movq	(%rdi,%r8,8), %rdx
	movq	16(%rsp), %rcx
	orq 	%rsi, %rcx
	shrq	%cl, %rdx
	movq	%rdx, %rcx
	andq	$1, %rcx
	movq	%rdx, %r10
	shrq	$3, %r10
	andq	$2, %r10
	orq 	%r10, %rcx
	movq	%rdx, %r10
	shrq	$6, %r10
	andq	$4, %r10
	orq 	%r10, %rcx
	movq	%rdx, %r10
	shrq	$9, %r10
	andq	$8, %r10
	orq 	%r10, %rcx
	movq	%rdx, %r10
	shrq	$12, %r10
	andq	$16, %r10
	orq 	%r10, %rcx
	movq	%rdx, %r9
	shrq	$20, %r9
	andq	$1, %r9
	movq	$1, %rdx
	subq	%r9, %rdx
	movq	%rdx, %r9
	negq	%r9
	xorq	%r9, %rcx
	andq	$31, %rcx
	shlq	$11, %r8
	addq	8(%rsp), %r8
	orq 	%rsi, %r8
	leaq	32(%rsp), %r9
	leaq	-8(%rsp), %rsp
	call	.Lcomb_select_row32$1
.Lct_comb_phase_fn$5:
	leaq	8(%rsp), %rsp
	leaq	-256(%rsp), %rsp
	call	.Lrcb_add_mixed$1
.Lct_comb_phase_fn$4:
	leaq	256(%rsp), %rsp
	movq	24(%rsp), %rdx
	orq 	%rsi, %rdx
	incq	%rdx
	movq	%rdx, 24(%rsp)
	cmpq	$11, %rdx
	jb  	.Lct_comb_phase_fn$3
	movq	$-1, %rcx
	cmovb	%rcx, %rsi
	ret
.Lfn_inv_ct_fn$1:
	movq	(%r8), %rax
	movq	8(%r8), %rdx
	movq	16(%r8), %rdi
	movq	24(%r8), %r8
	movq	%rax, %r9
	movq	%rdx, %r10
	movq	%rdi, %r11
	movq	%r8, %rbx
	movq	$4624529908474429119, %rbp
	movq	$4994812053365940164, %r12
	movq	$1, %r13
	xorl	%r14d, %r14d
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r13, %r11
	adcxq	%r14, %rbx
	cmovb	%r9, %rax
	cmovb	%r10, %rdx
	cmovb	%r11, %rdi
	cmovb	%rbx, %r8
	movq	$4611686018427387903, %r11
	movq	%rax, %r9
	andq	%r11, %r9
	movq	%r9, 40(%rsp)
	shrq	$62, %rax
	movq	%rdx, %r9
	shlq	$2, %r9
	orq 	%r9, %rax
	andq	%r11, %rax
	movq	%rax, 48(%rsp)
	shrq	$60, %rdx
	movq	%rdi, %r9
	shlq	$4, %r9
	orq 	%r9, %rdx
	andq	%r11, %rdx
	movq	%rdx, 56(%rsp)
	shrq	$58, %rdi
	movq	%r8, %rdx
	shlq	$6, %rdx
	orq 	%rdx, %rdi
	andq	%r11, %rdi
	movq	%rdi, 64(%rsp)
	shrq	$56, %r8
	movq	%r8, 72(%rsp)
	movq	$4598842128380346689, %rax
	movq	%rax, 80(%rsp)
	movq	$3079181878673178862, %rax
	movq	%rax, 88(%rsp)
	movq	$4611686018427387883, %rax
	movq	%rax, 96(%rsp)
	movq	$4611686018427387903, %rax
	movq	%rax, 104(%rsp)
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
	jmp 	.Lfn_inv_ct_fn$2
.Lfn_inv_ct_fn$3:
	movq	$-1, %rax
	cmovbe	%rax, %rsi
.Lfn_inv_ct_fn$2:
	movq	8(%rsp), %rdx
	movq	80(%rsp), %r8
	movq	40(%rsp), %r9
	movq	$8, %rdi
	movq	$0, %rax
	movq	$0, %r10
	movq	$8, %r11
	movq	$59, %rbx
	jmp 	.Lfn_inv_ct_fn$4
.Lfn_inv_ct_fn$5:
	movq	$-1, %rbp
	cmovbe	%rbp, %rsi
.Lfn_inv_ct_fn$4:
	movq	%rdx, %r12
	sarq	$63, %r12
	movq	%r9, %rbp
	andq	$1, %rbp
	negq	%rbp
	movq	%r8, %r13
	xorq	%r12, %r13
	subq	%r12, %r13
	andq	%rbp, %r13
	addq	%r13, %r9
	movq	%rdi, %r13
	xorq	%r12, %r13
	subq	%r12, %r13
	andq	%rbp, %r13
	addq	%r13, %r10
	movq	%rax, %r13
	xorq	%r12, %r13
	subq	%r12, %r13
	andq	%rbp, %r13
	addq	%r13, %r11
	andq	%rbp, %r12
	xorq	%r12, %rdx
	decq	%rdx
	movq	%r9, %r13
	andq	%r12, %r13
	addq	%r13, %r8
	movq	%r10, %r13
	andq	%r12, %r13
	addq	%r13, %rdi
	movq	%r11, %r13
	andq	%r12, %r13
	addq	%r13, %rax
	shrq	$1, %r9
	shlq	$1, %rdi
	shlq	$1, %rax
	decq	%rbx
	cmpq	$0, %rbx
	jnbe	.Lfn_inv_ct_fn$5
	movq	$-1, %r8
	cmovnbe	%r8, %rsi
	movq	%rdx, 8(%rsp)
	movq	%r10, 24(%rsp)
	movq	%r11, 32(%rsp)
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %r8
	sarq	$63, %r8
	movq	%rdi, %r10
	andq	%rdx, %r10
	movq	%rax, %rdx
	andq	%r8, %rdx
	addq	%rdx, %r10
	movq	120(%rsp), %rdx
	imulq	%rdi, %rdx
	movq	160(%rsp), %r8
	imulq	%rax, %r8
	addq	%r8, %rdx
	movq	$3815112494326173377, %r8
	imulq	%r8, %rdx
	addq	%r10, %rdx
	movq	$4611686018427387903, %r9
	andq	%r9, %rdx
	movq	%r10, %r11
	subq	%rdx, %r11
	movq	$0, %r10
	movq	$0, %r8
	movq	120(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	160(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4598842128380346689, %rdx
	movq	%rdx, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	128(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	168(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$3079181878673178862, %rdx
	movq	%rdx, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 200(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	136(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	176(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387883, %rdx
	movq	%rdx, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 208(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	144(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	184(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 216(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	152(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%rdi, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	192(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%rax, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$255, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	sarq	$63, %r11
	andq	%r11, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 224(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 232(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %r8
	movq	80(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	40(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	88(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	48(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 240(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 248(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	104(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	64(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 256(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	112(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%r11, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %r11
	andq	%r11, %rdi
	subq	%rdi, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	72(%rsp), %rdi
	movq	%rax, %rdx
	mulxq	%rdi, %r11, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	movq	%rdi, %rbx
	andq	%r12, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rdi
	andq	%rdi, %rax
	subq	%rax, %rdx
	addq	%r11, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 264(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 272(%rsp)
	movq	24(%rsp), %rdi
	movq	32(%rsp), %r11
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %r8
	sarq	$63, %r8
	movq	%rdi, %r10
	andq	%rdx, %r10
	movq	%r11, %rdx
	andq	%r8, %rdx
	addq	%rdx, %r10
	movq	120(%rsp), %rdx
	imulq	%rdi, %rdx
	movq	160(%rsp), %r8
	imulq	%r11, %r8
	addq	%r8, %rdx
	movq	$3815112494326173377, %rax
	imulq	%rax, %rdx
	addq	%r10, %rdx
	movq	$4611686018427387903, %r9
	andq	%r9, %rdx
	movq	%r10, %rax
	subq	%rdx, %rax
	movq	$0, %r10
	movq	$0, %r8
	movq	120(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	160(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4598842128380346689, %rdx
	movq	%rdx, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	128(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	168(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$3079181878673178862, %rdx
	movq	%rdx, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 280(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	136(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	176(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387883, %rdx
	movq	%rdx, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 288(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	144(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	184(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rax, %r12
	sarq	$63, %r12
	andq	%r12, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 296(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	152(%rsp), %rbx
	movq	%rdi, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%rdi, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbp, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%r11, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$255, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rbp, %rdx
	sarq	$63, %rax
	andq	%rax, %rbx
	subq	%rbx, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rax
	andq	%r9, %rax
	movq	%rax, 304(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 312(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %r8
	movq	80(%rsp), %rax
	movq	%rdi, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	40(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	88(%rsp), %rax
	movq	%rdi, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	48(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rax
	andq	%r9, %rax
	movq	%rax, 320(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	96(%rsp), %rax
	movq	%rdi, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	56(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rax
	andq	%r9, %rax
	movq	%rax, 328(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	104(%rsp), %rax
	movq	%rdi, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	64(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	andq	%r12, %rax
	subq	%rax, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	%r8, %rax
	andq	%r9, %rax
	movq	%rax, 336(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	112(%rsp), %rax
	movq	%rdi, %rdx
	mulxq	%rax, %rbx, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%rax, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %rax
	andq	%rax, %rdi
	subq	%rdi, %rdx
	addq	%rbx, %r8
	adcq	%rdx, %r10
	movq	72(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rdi, %rdx
	movq	%r11, %r12
	sarq	$63, %r12
	movq	%rax, %rbx
	andq	%r12, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rax
	andq	%rax, %r11
	subq	%r11, %rdx
	addq	%rdi, %r8
	adcq	%rdx, %r10
	movq	%r8, %rax
	andq	%r9, %rax
	movq	%rax, 344(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 352(%rsp)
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
	orq 	%rsi, %rax
	decq	%rax
	movq	%rax, 16(%rsp)
	cmpq	$0, %rax
	jnbe	.Lfn_inv_ct_fn$3
	movq	$-1, %rax
	cmovnbe	%rax, %rsi
	movq	120(%rsp), %rbx
	movq	128(%rsp), %rdi
	movq	136(%rsp), %r8
	movq	144(%rsp), %r10
	movq	152(%rsp), %rax
	movq	$4611686018427387903, %r9
	movq	%rax, %r11
	sarq	$63, %r11
	movq	$4598842128380346689, %rdx
	andq	%r11, %rdx
	addq	%rdx, %rbx
	movq	%rbx, %rdx
	andq	%r9, %rdx
	shrq	$62, %rbx
	movq	$3079181878673178862, %rbp
	andq	%r11, %rbp
	addq	%rdi, %rbx
	addq	%rbp, %rbx
	movq	%rbx, %rdi
	andq	%r9, %rdi
	shrq	$62, %rbx
	movq	$4611686018427387883, %rbp
	andq	%r11, %rbp
	addq	%r8, %rbx
	addq	%rbp, %rbx
	movq	%rbx, %r8
	andq	%r9, %r8
	shrq	$62, %rbx
	movq	$4611686018427387903, %rbp
	andq	%r11, %rbp
	addq	%r10, %rbx
	addq	%rbp, %rbx
	movq	%rbx, %r10
	andq	%r9, %r10
	shrq	$62, %rbx
	movq	$255, %rbp
	andq	%r11, %rbp
	addq	%rbx, %rax
	addq	%rbp, %rax
	movq	112(%rsp), %r11
	sarq	$63, %r11
	movq	%r11, %rbx
	notq	%rbx
	movq	$0, %rbp
	subq	%rdx, %rbp
	movq	%rbp, %r12
	andq	%r9, %r12
	sarq	$63, %rbp
	andq	%rbx, %rdx
	andq	%r11, %r12
	orq 	%r12, %rdx
	subq	%rdi, %rbp
	movq	%rbp, %r12
	andq	%r9, %r12
	sarq	$63, %rbp
	andq	%rbx, %rdi
	andq	%r11, %r12
	orq 	%r12, %rdi
	subq	%r8, %rbp
	movq	%rbp, %r12
	andq	%r9, %r12
	sarq	$63, %rbp
	andq	%rbx, %r8
	andq	%r11, %r12
	orq 	%r12, %r8
	subq	%r10, %rbp
	movq	%rbp, %r12
	andq	%r9, %r12
	sarq	$63, %rbp
	andq	%rbx, %r10
	andq	%r11, %r12
	orq 	%r12, %r10
	subq	%rax, %rbp
	andq	%rbx, %rax
	andq	%r11, %rbp
	orq 	%rbp, %rax
	movq	%rax, %r11
	sarq	$63, %r11
	movq	$4598842128380346689, %rbx
	andq	%r11, %rbx
	addq	%rbx, %rdx
	movq	%rdx, %rbx
	andq	%r9, %rbx
	shrq	$62, %rdx
	movq	$3079181878673178862, %rbp
	andq	%r11, %rbp
	addq	%rdi, %rdx
	addq	%rbp, %rdx
	movq	%rdx, %rdi
	andq	%r9, %rdi
	shrq	$62, %rdx
	movq	$4611686018427387883, %rbp
	andq	%r11, %rbp
	addq	%r8, %rdx
	addq	%rbp, %rdx
	movq	%rdx, %r8
	andq	%r9, %r8
	shrq	$62, %rdx
	movq	$4611686018427387903, %rbp
	andq	%r11, %rbp
	addq	%r10, %rdx
	addq	%rbp, %rdx
	movq	%rdx, %r10
	andq	%r9, %r10
	shrq	$62, %rdx
	movq	$255, %r9
	andq	%r11, %r9
	addq	%rdx, %rax
	addq	%r9, %rax
	movq	%rdi, %rdx
	shlq	$62, %rdx
	orq 	%rbx, %rdx
	shrq	$2, %rdi
	movq	%r8, %r9
	shlq	$60, %r9
	orq 	%r9, %rdi
	shrq	$4, %r8
	movq	%r10, %r9
	shlq	$58, %r9
	orq 	%r9, %r8
	shrq	$6, %r10
	shlq	$56, %rax
	orq 	%rax, %r10
	movq	%rdx, (%rcx)
	movq	%rdi, 8(%rcx)
	movq	%r8, 16(%rcx)
	movq	%r10, 24(%rcx)
	ret
.Lfp_inv_ct_fn$1:
	movq	(%r9), %rdx
	movq	8(%r9), %rdi
	movq	16(%r9), %r8
	movq	24(%r9), %r9
	movq	%rdx, %r10
	movq	%rdi, %r11
	movq	%r8, %rbx
	movq	%r9, %rbp
	movq	$4294968273, %r12
	xorl	%r13d, %r13d
	adcxq	%r12, %r10
	adcxq	%r13, %r11
	adcxq	%r13, %rbx
	adcxq	%r13, %rbp
	cmovb	%r10, %rdx
	cmovb	%r11, %rdi
	cmovb	%rbx, %r8
	cmovb	%rbp, %r9
	movq	$4611686018427387903, %r11
	movq	%rdx, %r10
	andq	%r11, %r10
	movq	%r10, 40(%rsp)
	shrq	$62, %rdx
	movq	%rdi, %r10
	shlq	$2, %r10
	orq 	%r10, %rdx
	andq	%r11, %rdx
	movq	%rdx, 48(%rsp)
	shrq	$60, %rdi
	movq	%r8, %rdx
	shlq	$4, %rdx
	orq 	%rdx, %rdi
	andq	%r11, %rdi
	movq	%rdi, 56(%rsp)
	shrq	$58, %r8
	movq	%r9, %rdx
	shlq	$6, %rdx
	orq 	%rdx, %r8
	andq	%r11, %r8
	movq	%r8, 64(%rsp)
	shrq	$56, %r9
	movq	%r9, 72(%rsp)
	movq	$4611686014132419631, %rdx
	movq	%rdx, 80(%rsp)
	movq	$4611686018427387903, %rdx
	movq	%rdx, 88(%rsp)
	movq	$4611686018427387903, %rdx
	movq	%rdx, 96(%rsp)
	movq	$4611686018427387903, %rdx
	movq	%rdx, 104(%rsp)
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
	movq	$10, %rdx
	movq	%rdx, 16(%rsp)
	jmp 	.Lfp_inv_ct_fn$2
.Lfp_inv_ct_fn$3:
	movq	$-1, %rdx
	cmovbe	%rdx, %rsi
.Lfp_inv_ct_fn$2:
	movq	8(%rsp), %rdx
	movq	80(%rsp), %r8
	movq	40(%rsp), %r9
	movq	$8, %rdi
	movq	$0, %rbx
	movq	$0, %r10
	movq	$8, %r11
	movq	$59, %rbp
	jmp 	.Lfp_inv_ct_fn$4
.Lfp_inv_ct_fn$5:
	movq	$-1, %r12
	cmovbe	%r12, %rsi
.Lfp_inv_ct_fn$4:
	movq	%rdx, %r12
	sarq	$63, %r12
	movq	%r9, %r13
	andq	$1, %r13
	negq	%r13
	movq	%r8, %r14
	xorq	%r12, %r14
	subq	%r12, %r14
	andq	%r13, %r14
	addq	%r14, %r9
	movq	%rdi, %r14
	xorq	%r12, %r14
	subq	%r12, %r14
	andq	%r13, %r14
	addq	%r14, %r10
	movq	%rbx, %r14
	xorq	%r12, %r14
	subq	%r12, %r14
	andq	%r13, %r14
	addq	%r14, %r11
	andq	%r13, %r12
	xorq	%r12, %rdx
	decq	%rdx
	movq	%r9, %r13
	andq	%r12, %r13
	addq	%r13, %r8
	movq	%r10, %r13
	andq	%r12, %r13
	addq	%r13, %rdi
	movq	%r11, %r13
	andq	%r12, %r13
	addq	%r13, %rbx
	shrq	$1, %r9
	shlq	$1, %rdi
	shlq	$1, %rbx
	decq	%rbp
	cmpq	$0, %rbp
	jnbe	.Lfp_inv_ct_fn$5
	movq	$-1, %r8
	cmovnbe	%r8, %rsi
	movq	%rdx, 8(%rsp)
	movq	%r10, 24(%rsp)
	movq	%r11, 32(%rsp)
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %r8
	sarq	$63, %r8
	movq	%rdi, %r10
	andq	%rdx, %r10
	movq	%rbx, %rdx
	andq	%r8, %rdx
	addq	%rdx, %r10
	movq	120(%rsp), %rdx
	imulq	%rdi, %rdx
	movq	160(%rsp), %r8
	imulq	%rbx, %r8
	addq	%r8, %rdx
	movq	$2866531139136965327, %r8
	imulq	%r8, %rdx
	addq	%r10, %rdx
	movq	$4611686018427387903, %r9
	andq	%r9, %rdx
	movq	%r10, %r11
	subq	%rdx, %r11
	movq	$0, %r10
	movq	$0, %r8
	movq	120(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	160(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686014132419631, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	128(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	168(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 200(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	136(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	176(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 208(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	144(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	184(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 216(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	152(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rbp, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	movq	%r12, %r14
	andq	%r13, %r14
	subq	%r14, %rdx
	sarq	$63, %r12
	movq	%rdi, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	192(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rbp, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	movq	%r12, %r14
	andq	%r13, %r14
	subq	%r14, %rdx
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$255, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	sarq	$63, %r11
	andq	%r11, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 224(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 232(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %r8
	movq	80(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	40(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	88(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	48(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 240(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 248(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	104(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	64(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 256(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	112(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%r11, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %r11
	andq	%r11, %rdi
	subq	%rdi, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	72(%rsp), %rdi
	movq	%rbx, %rdx
	mulxq	%rdi, %r11, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	movq	%rdi, %rbp
	andq	%r12, %rbp
	subq	%rbp, %rdx
	sarq	$63, %rdi
	andq	%rdi, %rbx
	subq	%rbx, %rdx
	addq	%r11, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 264(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 272(%rsp)
	movq	24(%rsp), %rdi
	movq	32(%rsp), %rbx
	movq	152(%rsp), %rdx
	sarq	$63, %rdx
	movq	192(%rsp), %r8
	sarq	$63, %r8
	movq	%rdi, %r10
	andq	%rdx, %r10
	movq	%rbx, %rdx
	andq	%r8, %rdx
	addq	%rdx, %r10
	movq	120(%rsp), %rdx
	imulq	%rdi, %rdx
	movq	160(%rsp), %r8
	imulq	%rbx, %r8
	addq	%r8, %rdx
	movq	$2866531139136965327, %r8
	imulq	%r8, %rdx
	addq	%r10, %rdx
	movq	$4611686018427387903, %r9
	andq	%r9, %rdx
	movq	%r10, %r11
	subq	%rdx, %r11
	movq	$0, %r10
	movq	$0, %r8
	movq	120(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	160(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686014132419631, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	128(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	168(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 280(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	136(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	176(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 288(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	144(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	184(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	movq	%r11, %r13
	sarq	$63, %r13
	andq	%r13, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 296(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	152(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rbp, %rdx
	movq	%rdi, %r13
	sarq	$63, %r13
	movq	%r12, %r14
	andq	%r13, %r14
	subq	%r14, %rdx
	sarq	$63, %r12
	movq	%rdi, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	192(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %rbp, %rdx
	movq	%rbx, %r13
	sarq	$63, %r13
	movq	%r12, %r14
	andq	%r13, %r14
	subq	%r14, %rdx
	sarq	$63, %r12
	movq	%rbx, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	$255, %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r12, %rdx
	sarq	$63, %r11
	andq	%r11, %rbp
	subq	%rbp, %rdx
	addq	%r12, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 304(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 312(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %r8
	movq	80(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	40(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	88(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	48(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 320(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 328(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	104(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	64(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	andq	%r12, %r11
	subq	%r11, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 336(%rsp)
	shrdq	$62, %r10, %r8
	sarq	$62, %r10
	movq	112(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbp, %rdx
	movq	%rdi, %r12
	sarq	$63, %r12
	movq	%r11, %r13
	andq	%r12, %r13
	subq	%r13, %rdx
	sarq	$63, %r11
	andq	%r11, %rdi
	subq	%rdi, %rdx
	addq	%rbp, %r8
	adcq	%rdx, %r10
	movq	72(%rsp), %rdi
	movq	%rbx, %rdx
	mulxq	%rdi, %r11, %rdx
	movq	%rbx, %r12
	sarq	$63, %r12
	movq	%rdi, %rbp
	andq	%r12, %rbp
	subq	%rbp, %rdx
	sarq	$63, %rdi
	andq	%rdi, %rbx
	subq	%rbx, %rdx
	addq	%r11, %r8
	adcq	%rdx, %r10
	movq	%r8, %rdx
	andq	%r9, %rdx
	movq	%rdx, 344(%rsp)
	shrdq	$62, %r10, %r8
	movq	%r8, 352(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 120(%rsp)
	movq	280(%rsp), %rdx
	movq	%rdx, 160(%rsp)
	movq	240(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	320(%rsp), %rdx
	movq	%rdx, 40(%rsp)
	movq	208(%rsp), %rdx
	movq	%rdx, 128(%rsp)
	movq	288(%rsp), %rdx
	movq	%rdx, 168(%rsp)
	movq	248(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	328(%rsp), %rdx
	movq	%rdx, 48(%rsp)
	movq	216(%rsp), %rdx
	movq	%rdx, 136(%rsp)
	movq	296(%rsp), %rdx
	movq	%rdx, 176(%rsp)
	movq	256(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	336(%rsp), %rdx
	movq	%rdx, 56(%rsp)
	movq	224(%rsp), %rdx
	movq	%rdx, 144(%rsp)
	movq	304(%rsp), %rdx
	movq	%rdx, 184(%rsp)
	movq	264(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	movq	344(%rsp), %rdx
	movq	%rdx, 64(%rsp)
	movq	232(%rsp), %rdx
	movq	%rdx, 152(%rsp)
	movq	312(%rsp), %rdx
	movq	%rdx, 192(%rsp)
	movq	272(%rsp), %rdx
	movq	%rdx, 112(%rsp)
	movq	352(%rsp), %rdx
	movq	%rdx, 72(%rsp)
	movq	16(%rsp), %rdx
	orq 	%rsi, %rdx
	decq	%rdx
	movq	%rdx, 16(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lfp_inv_ct_fn$3
	movq	$-1, %rdx
	cmovnbe	%rdx, %rsi
	movq	120(%rsp), %rbp
	movq	128(%rsp), %r8
	movq	136(%rsp), %r10
	movq	144(%rsp), %r11
	movq	152(%rsp), %rdx
	movq	$4611686018427387903, %r9
	movq	%rdx, %rbx
	sarq	$63, %rbx
	movq	$4611686014132419631, %rdi
	andq	%rbx, %rdi
	addq	%rdi, %rbp
	movq	%rbp, %rdi
	andq	%r9, %rdi
	shrq	$62, %rbp
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r8, %rbp
	addq	%r12, %rbp
	movq	%rbp, %r8
	andq	%r9, %r8
	shrq	$62, %rbp
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r10, %rbp
	addq	%r12, %rbp
	movq	%rbp, %r10
	andq	%r9, %r10
	shrq	$62, %rbp
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r11, %rbp
	addq	%r12, %rbp
	movq	%rbp, %r11
	andq	%r9, %r11
	shrq	$62, %rbp
	movq	$255, %r12
	andq	%rbx, %r12
	addq	%rbp, %rdx
	addq	%r12, %rdx
	movq	112(%rsp), %rbx
	sarq	$63, %rbx
	movq	%rbx, %rbp
	notq	%rbp
	movq	$0, %r12
	subq	%rdi, %r12
	movq	%r12, %r13
	andq	%r9, %r13
	sarq	$63, %r12
	andq	%rbp, %rdi
	andq	%rbx, %r13
	orq 	%r13, %rdi
	subq	%r8, %r12
	movq	%r12, %r13
	andq	%r9, %r13
	sarq	$63, %r12
	andq	%rbp, %r8
	andq	%rbx, %r13
	orq 	%r13, %r8
	subq	%r10, %r12
	movq	%r12, %r13
	andq	%r9, %r13
	sarq	$63, %r12
	andq	%rbp, %r10
	andq	%rbx, %r13
	orq 	%r13, %r10
	subq	%r11, %r12
	movq	%r12, %r13
	andq	%r9, %r13
	sarq	$63, %r12
	andq	%rbp, %r11
	andq	%rbx, %r13
	orq 	%r13, %r11
	subq	%rdx, %r12
	andq	%rbp, %rdx
	andq	%rbx, %r12
	orq 	%r12, %rdx
	movq	%rdx, %rbx
	sarq	$63, %rbx
	movq	$4611686014132419631, %rbp
	andq	%rbx, %rbp
	addq	%rbp, %rdi
	movq	%rdi, %rbp
	andq	%r9, %rbp
	shrq	$62, %rdi
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r8, %rdi
	addq	%r12, %rdi
	movq	%rdi, %r8
	andq	%r9, %r8
	shrq	$62, %rdi
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r10, %rdi
	addq	%r12, %rdi
	movq	%rdi, %r10
	andq	%r9, %r10
	shrq	$62, %rdi
	movq	$4611686018427387903, %r12
	andq	%rbx, %r12
	addq	%r11, %rdi
	addq	%r12, %rdi
	movq	%rdi, %r11
	andq	%r9, %r11
	shrq	$62, %rdi
	movq	$255, %r9
	andq	%rbx, %r9
	addq	%rdi, %rdx
	addq	%r9, %rdx
	movq	%r8, %rdi
	shlq	$62, %rdi
	orq 	%rbp, %rdi
	shrq	$2, %r8
	movq	%r10, %r9
	shlq	$60, %r9
	orq 	%r9, %r8
	shrq	$4, %r10
	movq	%r11, %r9
	shlq	$58, %r9
	orq 	%r9, %r10
	shrq	$6, %r11
	shlq	$56, %rdx
	orq 	%rdx, %r11
	movq	%rdi, (%rcx)
	movq	%r8, 8(%rcx)
	movq	%r10, 16(%rcx)
	movq	%r11, 24(%rcx)
	ret
.Lcomb_select_row32$1:
	movq	%rdx, 8(%rsp)
	movq	$0, %rdx
	movq	$0, %r10
	movq	$0, %r11
	movq	$0, %rbx
	movq	$0, %rbp
	movq	$0, %r12
	movq	$0, %r13
	movq	$0, %r14
	movq	$0, %r15
	cmpq	%r15, %rcx
	movq	(%r8), %r15
	cmove	%r15, %rdx
	movq	8(%r8), %r15
	cmove	%r15, %r10
	movq	16(%r8), %r15
	cmove	%r15, %r11
	movq	24(%r8), %r15
	cmove	%r15, %rbx
	movq	32(%r8), %r15
	cmove	%r15, %rbp
	movq	40(%r8), %r15
	cmove	%r15, %r12
	movq	48(%r8), %r15
	cmove	%r15, %r13
	movq	56(%r8), %r15
	cmove	%r15, %r14
	movq	$1, %r15
	cmpq	%r15, %rcx
	movq	64(%r8), %r15
	cmove	%r15, %rdx
	movq	72(%r8), %r15
	cmove	%r15, %r10
	movq	80(%r8), %r15
	cmove	%r15, %r11
	movq	88(%r8), %r15
	cmove	%r15, %rbx
	movq	96(%r8), %r15
	cmove	%r15, %rbp
	movq	104(%r8), %r15
	cmove	%r15, %r12
	movq	112(%r8), %r15
	cmove	%r15, %r13
	movq	120(%r8), %r15
	cmove	%r15, %r14
	movq	$2, %r15
	cmpq	%r15, %rcx
	movq	128(%r8), %r15
	cmove	%r15, %rdx
	movq	136(%r8), %r15
	cmove	%r15, %r10
	movq	144(%r8), %r15
	cmove	%r15, %r11
	movq	152(%r8), %r15
	cmove	%r15, %rbx
	movq	160(%r8), %r15
	cmove	%r15, %rbp
	movq	168(%r8), %r15
	cmove	%r15, %r12
	movq	176(%r8), %r15
	cmove	%r15, %r13
	movq	184(%r8), %r15
	cmove	%r15, %r14
	movq	$3, %r15
	cmpq	%r15, %rcx
	movq	192(%r8), %r15
	cmove	%r15, %rdx
	movq	200(%r8), %r15
	cmove	%r15, %r10
	movq	208(%r8), %r15
	cmove	%r15, %r11
	movq	216(%r8), %r15
	cmove	%r15, %rbx
	movq	224(%r8), %r15
	cmove	%r15, %rbp
	movq	232(%r8), %r15
	cmove	%r15, %r12
	movq	240(%r8), %r15
	cmove	%r15, %r13
	movq	248(%r8), %r15
	cmove	%r15, %r14
	movq	$4, %r15
	cmpq	%r15, %rcx
	movq	256(%r8), %r15
	cmove	%r15, %rdx
	movq	264(%r8), %r15
	cmove	%r15, %r10
	movq	272(%r8), %r15
	cmove	%r15, %r11
	movq	280(%r8), %r15
	cmove	%r15, %rbx
	movq	288(%r8), %r15
	cmove	%r15, %rbp
	movq	296(%r8), %r15
	cmove	%r15, %r12
	movq	304(%r8), %r15
	cmove	%r15, %r13
	movq	312(%r8), %r15
	cmove	%r15, %r14
	movq	$5, %r15
	cmpq	%r15, %rcx
	movq	320(%r8), %r15
	cmove	%r15, %rdx
	movq	328(%r8), %r15
	cmove	%r15, %r10
	movq	336(%r8), %r15
	cmove	%r15, %r11
	movq	344(%r8), %r15
	cmove	%r15, %rbx
	movq	352(%r8), %r15
	cmove	%r15, %rbp
	movq	360(%r8), %r15
	cmove	%r15, %r12
	movq	368(%r8), %r15
	cmove	%r15, %r13
	movq	376(%r8), %r15
	cmove	%r15, %r14
	movq	$6, %r15
	cmpq	%r15, %rcx
	movq	384(%r8), %r15
	cmove	%r15, %rdx
	movq	392(%r8), %r15
	cmove	%r15, %r10
	movq	400(%r8), %r15
	cmove	%r15, %r11
	movq	408(%r8), %r15
	cmove	%r15, %rbx
	movq	416(%r8), %r15
	cmove	%r15, %rbp
	movq	424(%r8), %r15
	cmove	%r15, %r12
	movq	432(%r8), %r15
	cmove	%r15, %r13
	movq	440(%r8), %r15
	cmove	%r15, %r14
	movq	$7, %r15
	cmpq	%r15, %rcx
	movq	448(%r8), %r15
	cmove	%r15, %rdx
	movq	456(%r8), %r15
	cmove	%r15, %r10
	movq	464(%r8), %r15
	cmove	%r15, %r11
	movq	472(%r8), %r15
	cmove	%r15, %rbx
	movq	480(%r8), %r15
	cmove	%r15, %rbp
	movq	488(%r8), %r15
	cmove	%r15, %r12
	movq	496(%r8), %r15
	cmove	%r15, %r13
	movq	504(%r8), %r15
	cmove	%r15, %r14
	movq	$8, %r15
	cmpq	%r15, %rcx
	movq	512(%r8), %r15
	cmove	%r15, %rdx
	movq	520(%r8), %r15
	cmove	%r15, %r10
	movq	528(%r8), %r15
	cmove	%r15, %r11
	movq	536(%r8), %r15
	cmove	%r15, %rbx
	movq	544(%r8), %r15
	cmove	%r15, %rbp
	movq	552(%r8), %r15
	cmove	%r15, %r12
	movq	560(%r8), %r15
	cmove	%r15, %r13
	movq	568(%r8), %r15
	cmove	%r15, %r14
	movq	$9, %r15
	cmpq	%r15, %rcx
	movq	576(%r8), %r15
	cmove	%r15, %rdx
	movq	584(%r8), %r15
	cmove	%r15, %r10
	movq	592(%r8), %r15
	cmove	%r15, %r11
	movq	600(%r8), %r15
	cmove	%r15, %rbx
	movq	608(%r8), %r15
	cmove	%r15, %rbp
	movq	616(%r8), %r15
	cmove	%r15, %r12
	movq	624(%r8), %r15
	cmove	%r15, %r13
	movq	632(%r8), %r15
	cmove	%r15, %r14
	movq	$10, %r15
	cmpq	%r15, %rcx
	movq	640(%r8), %r15
	cmove	%r15, %rdx
	movq	648(%r8), %r15
	cmove	%r15, %r10
	movq	656(%r8), %r15
	cmove	%r15, %r11
	movq	664(%r8), %r15
	cmove	%r15, %rbx
	movq	672(%r8), %r15
	cmove	%r15, %rbp
	movq	680(%r8), %r15
	cmove	%r15, %r12
	movq	688(%r8), %r15
	cmove	%r15, %r13
	movq	696(%r8), %r15
	cmove	%r15, %r14
	movq	$11, %r15
	cmpq	%r15, %rcx
	movq	704(%r8), %r15
	cmove	%r15, %rdx
	movq	712(%r8), %r15
	cmove	%r15, %r10
	movq	720(%r8), %r15
	cmove	%r15, %r11
	movq	728(%r8), %r15
	cmove	%r15, %rbx
	movq	736(%r8), %r15
	cmove	%r15, %rbp
	movq	744(%r8), %r15
	cmove	%r15, %r12
	movq	752(%r8), %r15
	cmove	%r15, %r13
	movq	760(%r8), %r15
	cmove	%r15, %r14
	movq	$12, %r15
	cmpq	%r15, %rcx
	movq	768(%r8), %r15
	cmove	%r15, %rdx
	movq	776(%r8), %r15
	cmove	%r15, %r10
	movq	784(%r8), %r15
	cmove	%r15, %r11
	movq	792(%r8), %r15
	cmove	%r15, %rbx
	movq	800(%r8), %r15
	cmove	%r15, %rbp
	movq	808(%r8), %r15
	cmove	%r15, %r12
	movq	816(%r8), %r15
	cmove	%r15, %r13
	movq	824(%r8), %r15
	cmove	%r15, %r14
	movq	$13, %r15
	cmpq	%r15, %rcx
	movq	832(%r8), %r15
	cmove	%r15, %rdx
	movq	840(%r8), %r15
	cmove	%r15, %r10
	movq	848(%r8), %r15
	cmove	%r15, %r11
	movq	856(%r8), %r15
	cmove	%r15, %rbx
	movq	864(%r8), %r15
	cmove	%r15, %rbp
	movq	872(%r8), %r15
	cmove	%r15, %r12
	movq	880(%r8), %r15
	cmove	%r15, %r13
	movq	888(%r8), %r15
	cmove	%r15, %r14
	movq	$14, %r15
	cmpq	%r15, %rcx
	movq	896(%r8), %r15
	cmove	%r15, %rdx
	movq	904(%r8), %r15
	cmove	%r15, %r10
	movq	912(%r8), %r15
	cmove	%r15, %r11
	movq	920(%r8), %r15
	cmove	%r15, %rbx
	movq	928(%r8), %r15
	cmove	%r15, %rbp
	movq	936(%r8), %r15
	cmove	%r15, %r12
	movq	944(%r8), %r15
	cmove	%r15, %r13
	movq	952(%r8), %r15
	cmove	%r15, %r14
	movq	$15, %r15
	cmpq	%r15, %rcx
	movq	960(%r8), %r15
	cmove	%r15, %rdx
	movq	968(%r8), %r15
	cmove	%r15, %r10
	movq	976(%r8), %r15
	cmove	%r15, %r11
	movq	984(%r8), %r15
	cmove	%r15, %rbx
	movq	992(%r8), %r15
	cmove	%r15, %rbp
	movq	1000(%r8), %r15
	cmove	%r15, %r12
	movq	1008(%r8), %r15
	cmove	%r15, %r13
	movq	1016(%r8), %r15
	cmove	%r15, %r14
	movq	$16, %r15
	cmpq	%r15, %rcx
	movq	1024(%r8), %r15
	cmove	%r15, %rdx
	movq	1032(%r8), %r15
	cmove	%r15, %r10
	movq	1040(%r8), %r15
	cmove	%r15, %r11
	movq	1048(%r8), %r15
	cmove	%r15, %rbx
	movq	1056(%r8), %r15
	cmove	%r15, %rbp
	movq	1064(%r8), %r15
	cmove	%r15, %r12
	movq	1072(%r8), %r15
	cmove	%r15, %r13
	movq	1080(%r8), %r15
	cmove	%r15, %r14
	movq	$17, %r15
	cmpq	%r15, %rcx
	movq	1088(%r8), %r15
	cmove	%r15, %rdx
	movq	1096(%r8), %r15
	cmove	%r15, %r10
	movq	1104(%r8), %r15
	cmove	%r15, %r11
	movq	1112(%r8), %r15
	cmove	%r15, %rbx
	movq	1120(%r8), %r15
	cmove	%r15, %rbp
	movq	1128(%r8), %r15
	cmove	%r15, %r12
	movq	1136(%r8), %r15
	cmove	%r15, %r13
	movq	1144(%r8), %r15
	cmove	%r15, %r14
	movq	$18, %r15
	cmpq	%r15, %rcx
	movq	1152(%r8), %r15
	cmove	%r15, %rdx
	movq	1160(%r8), %r15
	cmove	%r15, %r10
	movq	1168(%r8), %r15
	cmove	%r15, %r11
	movq	1176(%r8), %r15
	cmove	%r15, %rbx
	movq	1184(%r8), %r15
	cmove	%r15, %rbp
	movq	1192(%r8), %r15
	cmove	%r15, %r12
	movq	1200(%r8), %r15
	cmove	%r15, %r13
	movq	1208(%r8), %r15
	cmove	%r15, %r14
	movq	$19, %r15
	cmpq	%r15, %rcx
	movq	1216(%r8), %r15
	cmove	%r15, %rdx
	movq	1224(%r8), %r15
	cmove	%r15, %r10
	movq	1232(%r8), %r15
	cmove	%r15, %r11
	movq	1240(%r8), %r15
	cmove	%r15, %rbx
	movq	1248(%r8), %r15
	cmove	%r15, %rbp
	movq	1256(%r8), %r15
	cmove	%r15, %r12
	movq	1264(%r8), %r15
	cmove	%r15, %r13
	movq	1272(%r8), %r15
	cmove	%r15, %r14
	movq	$20, %r15
	cmpq	%r15, %rcx
	movq	1280(%r8), %r15
	cmove	%r15, %rdx
	movq	1288(%r8), %r15
	cmove	%r15, %r10
	movq	1296(%r8), %r15
	cmove	%r15, %r11
	movq	1304(%r8), %r15
	cmove	%r15, %rbx
	movq	1312(%r8), %r15
	cmove	%r15, %rbp
	movq	1320(%r8), %r15
	cmove	%r15, %r12
	movq	1328(%r8), %r15
	cmove	%r15, %r13
	movq	1336(%r8), %r15
	cmove	%r15, %r14
	movq	$21, %r15
	cmpq	%r15, %rcx
	movq	1344(%r8), %r15
	cmove	%r15, %rdx
	movq	1352(%r8), %r15
	cmove	%r15, %r10
	movq	1360(%r8), %r15
	cmove	%r15, %r11
	movq	1368(%r8), %r15
	cmove	%r15, %rbx
	movq	1376(%r8), %r15
	cmove	%r15, %rbp
	movq	1384(%r8), %r15
	cmove	%r15, %r12
	movq	1392(%r8), %r15
	cmove	%r15, %r13
	movq	1400(%r8), %r15
	cmove	%r15, %r14
	movq	$22, %r15
	cmpq	%r15, %rcx
	movq	1408(%r8), %r15
	cmove	%r15, %rdx
	movq	1416(%r8), %r15
	cmove	%r15, %r10
	movq	1424(%r8), %r15
	cmove	%r15, %r11
	movq	1432(%r8), %r15
	cmove	%r15, %rbx
	movq	1440(%r8), %r15
	cmove	%r15, %rbp
	movq	1448(%r8), %r15
	cmove	%r15, %r12
	movq	1456(%r8), %r15
	cmove	%r15, %r13
	movq	1464(%r8), %r15
	cmove	%r15, %r14
	movq	$23, %r15
	cmpq	%r15, %rcx
	movq	1472(%r8), %r15
	cmove	%r15, %rdx
	movq	1480(%r8), %r15
	cmove	%r15, %r10
	movq	1488(%r8), %r15
	cmove	%r15, %r11
	movq	1496(%r8), %r15
	cmove	%r15, %rbx
	movq	1504(%r8), %r15
	cmove	%r15, %rbp
	movq	1512(%r8), %r15
	cmove	%r15, %r12
	movq	1520(%r8), %r15
	cmove	%r15, %r13
	movq	1528(%r8), %r15
	cmove	%r15, %r14
	movq	$24, %r15
	cmpq	%r15, %rcx
	movq	1536(%r8), %r15
	cmove	%r15, %rdx
	movq	1544(%r8), %r15
	cmove	%r15, %r10
	movq	1552(%r8), %r15
	cmove	%r15, %r11
	movq	1560(%r8), %r15
	cmove	%r15, %rbx
	movq	1568(%r8), %r15
	cmove	%r15, %rbp
	movq	1576(%r8), %r15
	cmove	%r15, %r12
	movq	1584(%r8), %r15
	cmove	%r15, %r13
	movq	1592(%r8), %r15
	cmove	%r15, %r14
	movq	$25, %r15
	cmpq	%r15, %rcx
	movq	1600(%r8), %r15
	cmove	%r15, %rdx
	movq	1608(%r8), %r15
	cmove	%r15, %r10
	movq	1616(%r8), %r15
	cmove	%r15, %r11
	movq	1624(%r8), %r15
	cmove	%r15, %rbx
	movq	1632(%r8), %r15
	cmove	%r15, %rbp
	movq	1640(%r8), %r15
	cmove	%r15, %r12
	movq	1648(%r8), %r15
	cmove	%r15, %r13
	movq	1656(%r8), %r15
	cmove	%r15, %r14
	movq	$26, %r15
	cmpq	%r15, %rcx
	movq	1664(%r8), %r15
	cmove	%r15, %rdx
	movq	1672(%r8), %r15
	cmove	%r15, %r10
	movq	1680(%r8), %r15
	cmove	%r15, %r11
	movq	1688(%r8), %r15
	cmove	%r15, %rbx
	movq	1696(%r8), %r15
	cmove	%r15, %rbp
	movq	1704(%r8), %r15
	cmove	%r15, %r12
	movq	1712(%r8), %r15
	cmove	%r15, %r13
	movq	1720(%r8), %r15
	cmove	%r15, %r14
	movq	$27, %r15
	cmpq	%r15, %rcx
	movq	1728(%r8), %r15
	cmove	%r15, %rdx
	movq	1736(%r8), %r15
	cmove	%r15, %r10
	movq	1744(%r8), %r15
	cmove	%r15, %r11
	movq	1752(%r8), %r15
	cmove	%r15, %rbx
	movq	1760(%r8), %r15
	cmove	%r15, %rbp
	movq	1768(%r8), %r15
	cmove	%r15, %r12
	movq	1776(%r8), %r15
	cmove	%r15, %r13
	movq	1784(%r8), %r15
	cmove	%r15, %r14
	movq	$28, %r15
	cmpq	%r15, %rcx
	movq	1792(%r8), %r15
	cmove	%r15, %rdx
	movq	1800(%r8), %r15
	cmove	%r15, %r10
	movq	1808(%r8), %r15
	cmove	%r15, %r11
	movq	1816(%r8), %r15
	cmove	%r15, %rbx
	movq	1824(%r8), %r15
	cmove	%r15, %rbp
	movq	1832(%r8), %r15
	cmove	%r15, %r12
	movq	1840(%r8), %r15
	cmove	%r15, %r13
	movq	1848(%r8), %r15
	cmove	%r15, %r14
	movq	$29, %r15
	cmpq	%r15, %rcx
	movq	1856(%r8), %r15
	cmove	%r15, %rdx
	movq	1864(%r8), %r15
	cmove	%r15, %r10
	movq	1872(%r8), %r15
	cmove	%r15, %r11
	movq	1880(%r8), %r15
	cmove	%r15, %rbx
	movq	1888(%r8), %r15
	cmove	%r15, %rbp
	movq	1896(%r8), %r15
	cmove	%r15, %r12
	movq	1904(%r8), %r15
	cmove	%r15, %r13
	movq	1912(%r8), %r15
	cmove	%r15, %r14
	movq	$30, %r15
	cmpq	%r15, %rcx
	movq	1920(%r8), %r15
	cmove	%r15, %rdx
	movq	1928(%r8), %r15
	cmove	%r15, %r10
	movq	1936(%r8), %r15
	cmove	%r15, %r11
	movq	1944(%r8), %r15
	cmove	%r15, %rbx
	movq	1952(%r8), %r15
	cmove	%r15, %rbp
	movq	1960(%r8), %r15
	cmove	%r15, %r12
	movq	1968(%r8), %r15
	cmove	%r15, %r13
	movq	1976(%r8), %r15
	cmove	%r15, %r14
	movq	$31, %r15
	cmpq	%r15, %rcx
	movq	1984(%r8), %rcx
	cmove	%rcx, %rdx
	movq	1992(%r8), %rcx
	cmove	%rcx, %r10
	movq	2000(%r8), %rcx
	cmove	%rcx, %r11
	movq	2008(%r8), %rcx
	cmove	%rcx, %rbx
	movq	2016(%r8), %rcx
	cmove	%rcx, %rbp
	movq	2024(%r8), %rcx
	cmove	%rcx, %r12
	movq	2032(%r8), %rcx
	cmove	%rcx, %r13
	movq	2040(%r8), %rcx
	cmove	%rcx, %r14
	movq	%rdx, (%r9)
	movq	%r10, 8(%r9)
	movq	%r11, 16(%r9)
	movq	%rbx, 24(%r9)
	movq	$-4294968273, %rcx
	movq	$-1, %rdx
	movq	$-1, %r8
	movq	$-1, %r10
	subq	%rbp, %rcx
	sbbq	%r12, %rdx
	sbbq	%r13, %r8
	sbbq	%r14, %r10
	movq	8(%rsp), %r11
	testq	%r11, %r11
	cmovne	%rcx, %rbp
	cmovne	%rdx, %r12
	cmovne	%r8, %r13
	cmovne	%r10, %r14
	movq	%rbp, 32(%r9)
	movq	%r12, 40(%r9)
	movq	%r13, 48(%r9)
	movq	%r14, 56(%r9)
	ret
.Lrcb_add_mixed$1:
	movq	(%rax), %rcx
	movq	%rcx, 136(%rsp)
	movq	32(%rax), %rcx
	movq	%rcx, 104(%rsp)
	movq	64(%rax), %rcx
	movq	%rcx, 72(%rsp)
	movq	(%r9), %rcx
	movq	%rcx, 40(%rsp)
	movq	32(%r9), %rcx
	movq	%rcx, 8(%rsp)
	movq	8(%rax), %rcx
	movq	%rcx, 144(%rsp)
	movq	40(%rax), %rcx
	movq	%rcx, 112(%rsp)
	movq	72(%rax), %rcx
	movq	%rcx, 80(%rsp)
	movq	8(%r9), %rcx
	movq	%rcx, 48(%rsp)
	movq	40(%r9), %rcx
	movq	%rcx, 16(%rsp)
	movq	16(%rax), %rcx
	movq	%rcx, 152(%rsp)
	movq	48(%rax), %rcx
	movq	%rcx, 120(%rsp)
	movq	80(%rax), %rcx
	movq	%rcx, 88(%rsp)
	movq	16(%r9), %rcx
	movq	%rcx, 56(%rsp)
	movq	48(%r9), %rcx
	movq	%rcx, 24(%rsp)
	movq	24(%rax), %rcx
	movq	%rcx, 160(%rsp)
	movq	56(%rax), %rcx
	movq	%rcx, 128(%rsp)
	movq	88(%rax), %rcx
	movq	%rcx, 96(%rsp)
	movq	24(%r9), %rcx
	movq	%rcx, 64(%rsp)
	movq	56(%r9), %rcx
	movq	%rcx, 32(%rsp)
	movq	136(%rsp), %rcx
	movq	144(%rsp), %r9
	movq	152(%rsp), %rbp
	movq	160(%rsp), %r13
	movq	%rcx, %rbx
	movq	%r9, %rcx
	xorl	%r12d, %r12d
	movq	40(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	48(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	64(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	40(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	48(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	56(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r12, %rcx
	xorl	%r12d, %r12d
	movq	40(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	48(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	64(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	40(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	48(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	64(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 168(%rsp)
	movq	%r9, 176(%rsp)
	movq	%r10, 184(%rsp)
	movq	%r11, 192(%rsp)
	movq	104(%rsp), %rcx
	movq	112(%rsp), %r9
	movq	120(%rsp), %r13
	movq	128(%rsp), %r12
	movq	%rcx, %rbx
	movq	%r9, %rcx
	xorl	%ebp, %ebp
	movq	8(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	16(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	24(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	32(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	8(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	16(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	24(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	32(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r13, %rbp
	xorl	%r13d, %r13d
	movq	8(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	16(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	24(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	32(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	8(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	16(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	24(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	32(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%rbp, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%r12, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 200(%rsp)
	movq	%r9, 208(%rsp)
	movq	%r10, 216(%rsp)
	movq	%r11, 224(%rsp)
	movq	40(%rsp), %rcx
	movq	8(%rsp), %r10
	movq	48(%rsp), %r9
	movq	16(%rsp), %rbx
	movq	56(%rsp), %rdx
	movq	24(%rsp), %rbp
	movq	64(%rsp), %r11
	movq	32(%rsp), %r12
	movq	$4294968273, %r8
	xorl	%r13d, %r13d
	adcxq	%r10, %rcx
	adcxq	%rbx, %r9
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	xorl	%ebp, %ebp
	adcxq	%r10, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %rdx
	adcxq	%rbp, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	addq	%r10, %rcx
	movq	%rcx, 232(%rsp)
	movq	%r9, 240(%rsp)
	movq	%rdx, 248(%rsp)
	movq	%r11, 256(%rsp)
	movq	136(%rsp), %rcx
	movq	104(%rsp), %r10
	movq	144(%rsp), %r9
	movq	112(%rsp), %rbx
	movq	152(%rsp), %rdx
	movq	120(%rsp), %rbp
	movq	160(%rsp), %r11
	movq	128(%rsp), %r12
	movq	$4294968273, %r8
	xorl	%r13d, %r13d
	adcxq	%r10, %rcx
	adcxq	%rbx, %r9
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	xorl	%ebp, %ebp
	adcxq	%r10, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %rdx
	adcxq	%rbp, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	addq	%r10, %rcx
	movq	%rcx, %rbx
	movq	%r9, %rcx
	movq	%rdx, %r12
	movq	%r11, %r13
	xorl	%ebp, %ebp
	movq	232(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	240(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	248(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	256(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	232(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	240(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	248(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	256(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	232(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	240(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	248(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	256(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	232(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	240(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	248(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	256(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 232(%rsp)
	movq	%r9, 240(%rsp)
	movq	%r10, 248(%rsp)
	movq	%r11, 256(%rsp)
	movq	168(%rsp), %rcx
	movq	200(%rsp), %r10
	movq	176(%rsp), %r9
	movq	208(%rsp), %rbx
	movq	184(%rsp), %rdx
	movq	216(%rsp), %rbp
	movq	192(%rsp), %r11
	movq	224(%rsp), %r12
	movq	$4294968273, %r8
	xorl	%r13d, %r13d
	adcxq	%r10, %rcx
	adcxq	%rbx, %r9
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	xorl	%ebp, %ebp
	adcxq	%r10, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %rdx
	adcxq	%rbp, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	addq	%r10, %rcx
	movq	232(%rsp), %r8
	movq	240(%rsp), %r10
	movq	%rdx, %rbp
	movq	248(%rsp), %rdx
	movq	%r11, %r12
	movq	256(%rsp), %r11
	movq	$4294968273, %rbx
	movq	$0, %r13
	subq	%rcx, %r8
	sbbq	%r9, %r10
	sbbq	%rbp, %rdx
	sbbq	%r12, %r11
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r8
	sbbq	%r13, %r10
	sbbq	%r13, %rdx
	sbbq	%r13, %r11
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r8
	movq	%r8, 232(%rsp)
	movq	%r10, 240(%rsp)
	movq	%rdx, 248(%rsp)
	movq	%r11, 256(%rsp)
	movq	8(%rsp), %rcx
	movq	16(%rsp), %rbp
	movq	24(%rsp), %r8
	movq	32(%rsp), %r12
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	72(%rsp), %r9
	movq	%rbx, %rdx
	mulxq	%r9, %r13, %r9
	movq	80(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	88(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	96(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	72(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	80(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	88(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	96(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r8, %rbp
	xorl	%r8d, %r8d
	movq	72(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	80(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	88(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r8, %rbp
	xorl	%r8d, %r8d
	movq	72(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	80(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	96(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %rdx, %r12
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r12, %rdx
	adcxq	%r8, %rdx
	movq	%r13, %r8
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	104(%rsp), %rdx
	movq	112(%rsp), %rbx
	movq	120(%rsp), %rbp
	movq	128(%rsp), %r12
	movq	$4294968273, %rcx
	xorl	%r13d, %r13d
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%r12, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rdx, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	movq	%r8, 104(%rsp)
	movq	%r9, 112(%rsp)
	movq	%r10, 120(%rsp)
	movq	%r11, 128(%rsp)
	movq	40(%rsp), %rcx
	movq	48(%rsp), %r13
	movq	56(%rsp), %rbp
	movq	64(%rsp), %r12
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	72(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	80(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	88(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	96(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	72(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	80(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	88(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	96(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	72(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	80(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	88(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	72(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	80(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	96(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, %rbx
	movq	136(%rsp), %rdx
	movq	144(%rsp), %r8
	movq	152(%rsp), %rbp
	movq	160(%rsp), %r12
	movq	$4294968273, %rcx
	xorl	%r13d, %r13d
	adcxq	%rdx, %rbx
	adcxq	%r8, %r9
	adcxq	%rbp, %r10
	adcxq	%r12, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	xorl	%r8d, %r8d
	adcxq	%rdx, %rbx
	adcxq	%r8, %r9
	adcxq	%r8, %r10
	adcxq	%r8, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %rbx
	movq	$21, %rcx
	xorl	%r8d, %r8d
	movq	%rcx, %rdx
	mulxq	%rbx, %r13, %r14
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r11, %rdx, %rcx
	adcxq	%rdx, %r10
	adcxq	%r8, %rcx
	movq	$4294968273, %rdx
	movq	%rdx, %r8
	movq	%r8, %rdx
	mulxq	%rcx, %rdx, %rcx
	xorl	%ecx, %ecx
	adcxq	%rdx, %r13
	adcxq	%rcx, %r14
	adcxq	%rcx, %r9
	adcxq	%rcx, %r10
	movq	$0, %rcx
	cmovb	%r8, %rcx
	addq	%rcx, %r13
	movq	%r13, 136(%rsp)
	movq	%r14, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%r10, 160(%rsp)
	movq	168(%rsp), %r10
	movq	176(%rsp), %rbx
	movq	184(%rsp), %rcx
	movq	192(%rsp), %r9
	movq	$3, %r8
	xorl	%r11d, %r11d
	movq	%r8, %rdx
	mulxq	%r10, %r13, %r10
	movq	%r8, %rdx
	mulxq	%rbx, %rdx, %rbx
	adcxq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbx
	movq	%r8, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rcx
	adcxq	%r11, %r8
	movq	$4294968273, %rdx
	movq	%rdx, %r9
	movq	%r9, %rdx
	mulxq	%r8, %r8, %rdx
	xorl	%edx, %edx
	adcxq	%r8, %r13
	adcxq	%rdx, %r10
	adcxq	%rdx, %rbx
	adcxq	%rdx, %rcx
	movq	$0, %rdx
	cmovb	%r9, %rdx
	addq	%rdx, %r13
	movq	%r13, 168(%rsp)
	movq	%r10, 176(%rsp)
	movq	%rbx, 184(%rsp)
	movq	%rcx, 192(%rsp)
	movq	72(%rsp), %r10
	movq	80(%rsp), %rbx
	movq	88(%rsp), %rcx
	movq	96(%rsp), %r9
	movq	$21, %r8
	xorl	%r11d, %r11d
	movq	%r8, %rdx
	mulxq	%r10, %r13, %r10
	movq	%r8, %rdx
	mulxq	%rbx, %rdx, %rbx
	adcxq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbx
	movq	%r8, %rdx
	mulxq	%r9, %rdx, %r8
	adcxq	%rdx, %rcx
	adcxq	%r11, %r8
	movq	$4294968273, %rdx
	movq	%rdx, %r9
	movq	%r9, %rdx
	mulxq	%r8, %r8, %rdx
	xorl	%edx, %edx
	adcxq	%r8, %r13
	adcxq	%rdx, %r10
	adcxq	%rdx, %rbx
	adcxq	%rdx, %rcx
	movq	$0, %rdx
	cmovb	%r9, %rdx
	addq	%rdx, %r13
	movq	%r13, 72(%rsp)
	movq	%r10, 80(%rsp)
	movq	%rbx, 88(%rsp)
	movq	%rcx, 96(%rsp)
	movq	200(%rsp), %rcx
	movq	72(%rsp), %r10
	movq	208(%rsp), %r9
	movq	80(%rsp), %rbx
	movq	216(%rsp), %rdx
	movq	88(%rsp), %rbp
	movq	224(%rsp), %r11
	movq	96(%rsp), %r12
	movq	$4294968273, %r8
	xorl	%r13d, %r13d
	adcxq	%r10, %rcx
	adcxq	%rbx, %r9
	adcxq	%rbp, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	xorl	%ebp, %ebp
	adcxq	%r10, %rcx
	adcxq	%rbp, %r9
	adcxq	%rbp, %rdx
	adcxq	%rbp, %r11
	movq	$0, %r10
	cmovb	%r8, %r10
	addq	%r10, %rcx
	movq	%rcx, 40(%rsp)
	movq	%r9, 48(%rsp)
	movq	%rdx, 56(%rsp)
	movq	%r11, 64(%rsp)
	movq	200(%rsp), %rcx
	movq	72(%rsp), %r10
	movq	208(%rsp), %r9
	movq	80(%rsp), %r8
	movq	216(%rsp), %rdx
	movq	88(%rsp), %rbp
	movq	224(%rsp), %r11
	movq	96(%rsp), %r12
	movq	$4294968273, %rbx
	movq	$0, %r13
	subq	%r10, %rcx
	sbbq	%r8, %r9
	sbbq	%rbp, %rdx
	sbbq	%r12, %r11
	movq	$0, %r10
	cmovb	%rbx, %r10
	subq	%r10, %rcx
	sbbq	%r13, %r9
	sbbq	%r13, %rdx
	sbbq	%r13, %r11
	movq	$0, %r10
	cmovb	%rbx, %r10
	subq	%r10, %rcx
	movq	%rcx, 200(%rsp)
	movq	%r9, 208(%rsp)
	movq	%rdx, 216(%rsp)
	movq	%r11, 224(%rsp)
	movq	104(%rsp), %rcx
	movq	112(%rsp), %rbp
	movq	120(%rsp), %r13
	movq	128(%rsp), %r12
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	136(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	144(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	152(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	160(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	136(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	144(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	152(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	160(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r13, %rbp
	xorl	%r13d, %r13d
	movq	136(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	144(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	152(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	160(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	136(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	144(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	152(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	160(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 72(%rsp)
	movq	%r9, 80(%rsp)
	movq	%r10, 88(%rsp)
	movq	%r11, 96(%rsp)
	movq	232(%rsp), %rcx
	movq	240(%rsp), %r9
	movq	248(%rsp), %rbp
	movq	256(%rsp), %r12
	movq	%rcx, %rbx
	movq	%r9, %rcx
	xorl	%r13d, %r13d
	movq	200(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	208(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	216(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	224(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%r13, %rbx
	xorl	%r13d, %r13d
	movq	200(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	208(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	216(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	224(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	200(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	208(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	216(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	224(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	200(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	208(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	216(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	224(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	72(%rsp), %rcx
	movq	80(%rsp), %rdx
	movq	88(%rsp), %rbp
	movq	96(%rsp), %r12
	movq	$4294968273, %rbx
	movq	$0, %r13
	subq	%rcx, %r8
	sbbq	%rdx, %r9
	sbbq	%rbp, %r10
	sbbq	%r12, %r11
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r8
	sbbq	%r13, %r9
	sbbq	%r13, %r10
	sbbq	%r13, %r11
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r8
	movq	%r8, (%rax)
	movq	%r9, 8(%rax)
	movq	%r10, 16(%rax)
	movq	%r11, 24(%rax)
	movq	136(%rsp), %rcx
	movq	144(%rsp), %r9
	movq	152(%rsp), %r12
	movq	160(%rsp), %r8
	movq	%rcx, %rbx
	movq	%r9, %rcx
	xorl	%ebp, %ebp
	movq	168(%rsp), %r9
	movq	%rbx, %rdx
	mulxq	%r9, %r13, %r9
	movq	176(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	184(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	192(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	168(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	176(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	184(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	192(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	168(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	176(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	184(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	192(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r8, %r12
	xorl	%r8d, %r8d
	movq	168(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	176(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	184(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	192(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %rdx, %r12
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r12, %rdx
	adcxq	%r8, %rdx
	movq	%r13, %r8
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%r10, 152(%rsp)
	movq	%r11, 160(%rsp)
	movq	200(%rsp), %rcx
	movq	208(%rsp), %rbp
	movq	216(%rsp), %r13
	movq	224(%rsp), %r12
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	40(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	48(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	64(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	40(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	48(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	56(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	movq	%r13, %rbp
	xorl	%r13d, %r13d
	movq	40(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	48(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	64(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	40(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	48(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	64(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r12
	movq	%rcx, %r14
	movq	%rbp, %r13
	movq	%rdx, %rbx
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	136(%rsp), %rdx
	movq	144(%rsp), %rbx
	movq	152(%rsp), %rbp
	movq	160(%rsp), %r12
	movq	$4294968273, %rcx
	xorl	%r13d, %r13d
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%r12, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rdx, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	movq	%r8, 32(%rax)
	movq	%r9, 40(%rax)
	movq	%r10, 48(%rax)
	movq	%r11, 56(%rax)
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r13
	movq	184(%rsp), %rbp
	movq	192(%rsp), %r12
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	232(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %r9
	movq	240(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	248(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	256(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	232(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	240(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	248(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	256(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	232(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	240(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	248(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	256(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %r13
	xorl	%r12d, %r12d
	movq	232(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	240(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	248(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	256(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r13
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r13, %rdx
	adcxq	%r12, %rdx
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	%r8, 168(%rsp)
	movq	%r9, 176(%rsp)
	movq	%r10, 184(%rsp)
	movq	%r11, 192(%rsp)
	movq	40(%rsp), %rcx
	movq	48(%rsp), %r12
	movq	56(%rsp), %rbp
	movq	64(%rsp), %r8
	movq	%rcx, %rbx
	xorl	%ecx, %ecx
	movq	104(%rsp), %r9
	movq	%rbx, %rdx
	mulxq	%r9, %r13, %r9
	movq	112(%rsp), %r10
	movq	%rbx, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	120(%rsp), %r11
	movq	%rbx, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r10
	movq	128(%rsp), %r14
	movq	%rbx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%r12, %rcx
	xorl	%r12d, %r12d
	movq	104(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r10
	movq	112(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	120(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	128(%rsp), %r14
	movq	%rcx, %rdx
	mulxq	%r14, %rcx, %rdx
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r12, %rcx
	xorl	%r12d, %r12d
	movq	104(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r11
	movq	112(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	120(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	128(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rbp, %rdx
	adcxq	%rbp, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r8, %r12
	xorl	%r8d, %r8d
	movq	104(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %r11
	adoxq	%rdx, %rbx
	movq	112(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rbx
	adoxq	%rdx, %rcx
	movq	120(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %r14, %rdx
	adcxq	%r14, %rcx
	adoxq	%rdx, %rbp
	movq	128(%rsp), %r14
	movq	%r12, %rdx
	mulxq	%r14, %rdx, %r12
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r12, %rdx
	adcxq	%r8, %rdx
	movq	%r13, %r8
	movq	%rbx, %r13
	movq	%rcx, %r14
	movq	%rbp, %rbx
	movq	%rdx, %r12
	movq	$4294968273, %rcx
	xorl	%ebp, %ebp
	movq	%rcx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	%rcx, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r8
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	adcq	%rbp, %r9
	movq	168(%rsp), %rdx
	movq	176(%rsp), %rbx
	movq	184(%rsp), %rbp
	movq	192(%rsp), %r12
	movq	$4294968273, %rcx
	xorl	%r13d, %r13d
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%r12, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	xorl	%ebp, %ebp
	adcxq	%rdx, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	adcxq	%rbp, %r11
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r8
	movq	%r8, 64(%rax)
	movq	%r9, 72(%rax)
	movq	%r10, 80(%rax)
	movq	%r11, 88(%rax)
	ret
.Lrcb_dbl$1:
	movq	(%rax), %rcx
	movq	%rcx, 72(%rsp)
	movq	32(%rax), %rcx
	movq	%rcx, 40(%rsp)
	movq	64(%rax), %rcx
	movq	%rcx, 8(%rsp)
	movq	8(%rax), %rcx
	movq	%rcx, 80(%rsp)
	movq	40(%rax), %rcx
	movq	%rcx, 48(%rsp)
	movq	72(%rax), %rcx
	movq	%rcx, 16(%rsp)
	movq	16(%rax), %rcx
	movq	%rcx, 88(%rsp)
	movq	48(%rax), %rcx
	movq	%rcx, 56(%rsp)
	movq	80(%rax), %rcx
	movq	%rcx, 24(%rsp)
	movq	24(%rax), %rcx
	movq	%rcx, 96(%rsp)
	movq	56(%rax), %rcx
	movq	%rcx, 64(%rsp)
	movq	88(%rax), %rcx
	movq	%rcx, 32(%rsp)
	movq	40(%rsp), %r13
	movq	48(%rsp), %r9
	movq	56(%rsp), %rcx
	movq	64(%rsp), %rdi
	movq	%r13, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%r9, %r14, %r8
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%rdi, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%rbp, %r11
	movq	%r9, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	%rbx, %rdx
	mulxq	%rdi, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	xorl	%ebp, %ebp
	mulxq	%rdi, %rbp, %rdx
	adcxq	%rbp, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%r14, %r14
	adoxq	%r8, %r8
	adoxq	%r10, %r10
	adoxq	%r11, %r11
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%rdx, %r14
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r8
	adcxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%rdi, %rdx
	mulxq	%rdi, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rcx
	xorl	%edi, %edi
	movq	%rcx, %rdx
	mulxq	%r11, %r9, %rdx
	adcxq	%r9, %r13
	adoxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %r14
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rdi, %r9
	movq	%rcx, %rdx
	mulxq	%r9, %rdi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rdi, %r13
	adcxq	%rdx, %r14
	adcxq	%r9, %r8
	adcxq	%r9, %r10
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r13
	adcq	%r9, %r14
	movq	%r13, 104(%rsp)
	movq	%r14, 112(%rsp)
	movq	%r8, 120(%rsp)
	movq	%r10, 128(%rsp)
	movq	$8, %rcx
	xorl	%edi, %edi
	movq	%rcx, %rdx
	mulxq	%r13, %r11, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rcx
	adcxq	%rdx, %r8
	adcxq	%rdi, %rcx
	movq	$4294968273, %rdx
	movq	%rdx, %rdi
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	xorl	%ecx, %ecx
	adcxq	%rdx, %r11
	adcxq	%rcx, %r9
	adcxq	%rcx, %rbx
	adcxq	%rcx, %r8
	movq	$0, %rcx
	cmovb	%rdi, %rcx
	addq	%rcx, %r11
	movq	%r11, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%rbx, 152(%rsp)
	movq	%r8, 160(%rsp)
	movq	40(%rsp), %rcx
	movq	48(%rsp), %r9
	movq	56(%rsp), %rbp
	movq	64(%rsp), %r12
	movq	%rcx, %r11
	movq	%r9, %rcx
	xorl	%r13d, %r13d
	movq	8(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	16(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	24(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	8(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	16(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	24(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	32(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	8(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	16(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	24(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	32(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	8(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	16(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	24(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	32(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	%rdi, 168(%rsp)
	movq	%r9, 176(%rsp)
	movq	%r8, 184(%rsp)
	movq	%r10, 192(%rsp)
	movq	8(%rsp), %r13
	movq	16(%rsp), %r9
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rdi
	movq	%r13, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%r9, %r14, %r8
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%rdi, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%rbp, %r11
	movq	%r9, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %r11
	movq	%rbx, %rdx
	mulxq	%rdi, %rbx, %rdx
	adcxq	%rbx, %r11
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	xorl	%ebp, %ebp
	mulxq	%rdi, %rbp, %rdx
	adcxq	%rbp, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%r14, %r14
	adoxq	%r8, %r8
	adoxq	%r10, %r10
	adoxq	%r11, %r11
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%rdx, %r14
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r8
	adcxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r11
	adcxq	%rcx, %rbx
	movq	%rdi, %rdx
	mulxq	%rdi, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rdi
	xorl	%ecx, %ecx
	movq	%rdi, %rdx
	mulxq	%r11, %r9, %rdx
	adcxq	%r9, %r13
	adoxq	%rdx, %r14
	movq	%rdi, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %r14
	adoxq	%rdx, %r8
	movq	%rdi, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %r10
	movq	%rdi, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r10
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rcx, %r9
	movq	%rdi, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%r9d, %r9d
	adcxq	%rdx, %r13
	adcxq	%rcx, %r14
	adcxq	%r9, %r8
	adcxq	%r9, %r10
	movq	$0, %rcx
	cmovb	%rdi, %rcx
	addq	%rcx, %r13
	adcq	%r9, %r14
	movq	$21, %rcx
	xorl	%edi, %edi
	movq	%rcx, %rdx
	mulxq	%r13, %r11, %r9
	movq	%rcx, %rdx
	mulxq	%r14, %rdx, %rbx
	adcxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rcx
	adcxq	%rdx, %r8
	adcxq	%rdi, %rcx
	movq	$4294968273, %rdx
	movq	%rdx, %rdi
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	xorl	%ecx, %ecx
	adcxq	%rdx, %r11
	adcxq	%rcx, %r9
	adcxq	%rcx, %rbx
	adcxq	%rcx, %r8
	movq	$0, %rcx
	cmovb	%rdi, %rcx
	addq	%rcx, %r11
	movq	%r9, %rcx
	movq	%r11, 8(%rsp)
	movq	%rcx, 16(%rsp)
	movq	%rbx, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%rbx, %rbp
	movq	%r8, %r12
	xorl	%r13d, %r13d
	movq	136(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	144(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	152(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	160(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	136(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	144(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	152(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	160(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	136(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	144(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	152(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	160(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	136(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	144(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	152(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	160(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	%rdi, 200(%rsp)
	movq	%r9, 208(%rsp)
	movq	%r8, 216(%rsp)
	movq	%r10, 224(%rsp)
	movq	104(%rsp), %rcx
	movq	8(%rsp), %rdi
	movq	112(%rsp), %r9
	movq	16(%rsp), %r10
	movq	120(%rsp), %rdx
	movq	24(%rsp), %r8
	movq	128(%rsp), %r11
	movq	32(%rsp), %r12
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rdi, %rcx
	adcxq	%r10, %r9
	adcxq	%r8, %rdx
	adcxq	%r12, %r11
	movq	$0, %r10
	cmovb	%rbx, %r10
	xorl	%edi, %edi
	adcxq	%r10, %rcx
	adcxq	%rdi, %r9
	adcxq	%rdi, %rdx
	adcxq	%rdi, %r11
	movq	$0, %r10
	cmovb	%rbx, %r10
	addq	%r10, %rcx
	movq	%rcx, 232(%rsp)
	movq	%r9, 240(%rsp)
	movq	%rdx, 248(%rsp)
	movq	%r11, 256(%rsp)
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r9
	movq	184(%rsp), %rbp
	movq	192(%rsp), %r12
	movq	%rcx, %r11
	movq	%r9, %rcx
	xorl	%r13d, %r13d
	movq	136(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	144(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	152(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	160(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	136(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	144(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	152(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	160(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	136(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	144(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	152(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	160(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	136(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	144(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	152(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	160(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	%rdi, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%r8, 152(%rsp)
	movq	%r10, 160(%rsp)
	movq	8(%rsp), %r9
	movq	16(%rsp), %r10
	movq	24(%rsp), %rbx
	movq	32(%rsp), %rcx
	movq	$3, %rdi
	xorl	%r8d, %r8d
	movq	%rdi, %rdx
	mulxq	%r9, %r11, %r9
	movq	%rdi, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	%rdi, %rdx
	mulxq	%rbx, %rdx, %rbx
	adcxq	%rdx, %r10
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbx
	adcxq	%r8, %rcx
	movq	$4294968273, %rdx
	movq	%rdx, %rdi
	movq	%rdi, %rdx
	mulxq	%rcx, %rdx, %rcx
	xorl	%ecx, %ecx
	adcxq	%rdx, %r11
	adcxq	%rcx, %r9
	adcxq	%rcx, %r10
	adcxq	%rcx, %rbx
	movq	$0, %rcx
	cmovb	%rdi, %rcx
	addq	%rcx, %r11
	movq	104(%rsp), %r8
	movq	112(%rsp), %rcx
	movq	120(%rsp), %rdx
	movq	128(%rsp), %rdi
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%r11, %r8
	sbbq	%r9, %rcx
	sbbq	%r10, %rdx
	sbbq	%rbx, %rdi
	movq	$0, %r10
	cmovb	%rbp, %r10
	subq	%r10, %r8
	sbbq	%r12, %rcx
	sbbq	%r12, %rdx
	sbbq	%r12, %rdi
	movq	$0, %r10
	cmovb	%rbp, %r10
	subq	%r10, %r8
	movq	%r8, 104(%rsp)
	movq	%rcx, 112(%rsp)
	movq	%rdx, 120(%rsp)
	movq	%rdi, 128(%rsp)
	movq	%rdx, %rbp
	movq	%rdi, %r12
	movq	%r8, %r11
	xorl	%r13d, %r13d
	movq	232(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	240(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	248(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	256(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	232(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	240(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	248(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	256(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	232(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	240(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	248(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	256(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	232(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	240(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	248(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	256(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	200(%rsp), %rcx
	movq	208(%rsp), %rdx
	movq	216(%rsp), %r11
	movq	224(%rsp), %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rcx, %rdi
	adcxq	%rdx, %r9
	adcxq	%r11, %r8
	adcxq	%rbx, %r10
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	xorl	%edx, %edx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rdx, %r10
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	addq	%rcx, %rdi
	movq	%rdi, 32(%rax)
	movq	%r9, 40(%rax)
	movq	%r8, 48(%rax)
	movq	%r10, 56(%rax)
	movq	72(%rsp), %rcx
	movq	80(%rsp), %r9
	movq	88(%rsp), %rbp
	movq	96(%rsp), %r12
	movq	%rcx, %r11
	movq	%r9, %rcx
	xorl	%r13d, %r13d
	movq	40(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	48(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	56(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	40(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	48(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	56(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	64(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	40(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	48(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	56(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	64(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	40(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	48(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	64(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	%r9, %rcx
	movq	%r8, %rbp
	movq	%r10, %r12
	movq	%rdi, %r11
	xorl	%r13d, %r13d
	movq	104(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %r9
	movq	112(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	120(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r8
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adcxq	%r13, %r11
	xorl	%r13d, %r13d
	movq	104(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	112(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	120(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	128(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %rcx, %rdx
	adcxq	%rcx, %r11
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%r13, %rcx
	xorl	%r13d, %r13d
	movq	104(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	112(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r11
	movq	120(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rdx, %rcx
	movq	128(%rsp), %rbx
	movq	%rbp, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r13, %rbp
	movq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	104(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r10
	adoxq	%rdx, %r11
	movq	112(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r11
	adoxq	%rdx, %rcx
	movq	120(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rbp
	movq	128(%rsp), %r13
	movq	%rbx, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%rbx, %rdx
	adcxq	%r12, %rdx
	movq	%r11, %rbx
	movq	%rcx, %r12
	movq	%rbp, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r11
	xorl	%ebp, %ebp
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	%r11, %rdx
	mulxq	%r12, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	%r11, %rdx
	mulxq	%r13, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %r10
	movq	%r11, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rbx
	adoxq	%rcx, %rbx
	adcxq	%rbp, %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%rdx, %rdi
	adcxq	%rcx, %r9
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%r11, %rcx
	addq	%rcx, %rdi
	adcq	%rbp, %r9
	movq	$4294968273, %rcx
	xorl	%edx, %edx
	adcxq	%rdi, %rdi
	adcxq	%r9, %r9
	adcxq	%r8, %r8
	adcxq	%r10, %r10
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r11, %r9
	adcxq	%r11, %r8
	adcxq	%r11, %r10
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %rdi
	movq	%rdi, (%rax)
	movq	136(%rsp), %rcx
	movq	%rcx, 64(%rax)
	movq	%r9, 8(%rax)
	movq	144(%rsp), %rcx
	movq	%rcx, 72(%rax)
	movq	%r8, 16(%rax)
	movq	152(%rsp), %rcx
	movq	%rcx, 80(%rax)
	movq	%r10, 24(%rax)
	movq	160(%rsp), %rcx
	movq	%rcx, 88(%rax)
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
