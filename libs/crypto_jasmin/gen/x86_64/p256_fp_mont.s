	.att_syntax
	.text
	.p2align	5
	.global	sfj_p256_fp_sqrt_pub
	.global	sfj_p256_fp_inv_ct
	.global	sfj_p256_fp_cselect
	.global	sfj_p256_fp_neg
	.global	sfj_p256_fp_sub
	.global	sfj_p256_fp_add
	.global	sfj_p256_fp_sqr_mont
	.global	sfj_p256_fp_mul_mont
	.global	sfj_p256_fp_from_mont
	.global	sfj_p256_fp_to_mont
	.type	sfj_p256_fp_sqrt_pub, %function
sfj_p256_fp_sqrt_pub:
	movq	%rsp, %rax
	leaq	-120(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 80(%rsp)
	movq	%rbp, 88(%rsp)
	movq	%r12, 96(%rsp)
	movq	%r13, 104(%rsp)
	movq	%rax, 112(%rsp)
	movq	%rdi, %rax
	lfence
	movq	$0, %rdi
	orq 	%rdi, %rax
	orq 	%rdi, %rsi
	movq	%rax, (%rsp)
	movq	(%rsi), %r8
	movq	8(%rsi), %rax
	movq	16(%rsi), %r9
	movq	24(%rsi), %r11
	movq	$3, %rcx
	movq	$-17179869185, %rdx
	movq	$-2, %rsi
	movq	$21474836477, %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$31:
	leaq	64(%rsp), %rsp
	movq	%r8, 16(%rsp)
	movq	%rax, 24(%rsp)
	movq	%r9, 32(%rsp)
	movq	%r11, 40(%rsp)
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$30:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rcx
	movq	24(%rsp), %rdx
	movq	32(%rsp), %rsi
	movq	40(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$29:
	leaq	64(%rsp), %rsp
	movq	%r8, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	$2, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$26
.Lsfj_p256_fp_sqrt_pub$27:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$28:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$26:
	jnbe	.Lsfj_p256_fp_sqrt_pub$27
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	48(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$25:
	leaq	64(%rsp), %rsp
	movq	%r8, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	$4, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$22
.Lsfj_p256_fp_sqrt_pub$23:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$24:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$22:
	jnbe	.Lsfj_p256_fp_sqrt_pub$23
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	48(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$21:
	leaq	64(%rsp), %rsp
	movq	%r8, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	$8, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$18
.Lsfj_p256_fp_sqrt_pub$19:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$20:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$18:
	jnbe	.Lsfj_p256_fp_sqrt_pub$19
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	48(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$17:
	leaq	64(%rsp), %rsp
	movq	%r8, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	$16, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$14
.Lsfj_p256_fp_sqrt_pub$15:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$16:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$14:
	jnbe	.Lsfj_p256_fp_sqrt_pub$15
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	48(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$13:
	leaq	64(%rsp), %rsp
	movq	$32, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$10
.Lsfj_p256_fp_sqrt_pub$11:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$12:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$10:
	jnbe	.Lsfj_p256_fp_sqrt_pub$11
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	16(%rsp), %rcx
	movq	24(%rsp), %rdx
	movq	32(%rsp), %rsi
	movq	40(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$9:
	leaq	64(%rsp), %rsp
	movq	$96, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$6
.Lsfj_p256_fp_sqrt_pub$7:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$8:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$6:
	jnbe	.Lsfj_p256_fp_sqrt_pub$7
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	16(%rsp), %rcx
	movq	24(%rsp), %rdx
	movq	32(%rsp), %rsi
	movq	40(%rsp), %r10
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$5:
	leaq	64(%rsp), %rsp
	movq	$94, %rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jmp 	.Lsfj_p256_fp_sqrt_pub$2
.Lsfj_p256_fp_sqrt_pub$3:
	movq	$-1, %rcx
	cmovbe	%rcx, %rdi
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$4:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
.Lsfj_p256_fp_sqrt_pub$2:
	jnbe	.Lsfj_p256_fp_sqrt_pub$3
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	%r8, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%r11, 72(%rsp)
	leaq	-32(%rsp), %rsp
	call	.Lfp_sqr_mont_reg$1
.Lsfj_p256_fp_sqrt_pub$1:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rcx
	xorq	%rcx, %r8
	movq	24(%rsp), %rdx
	xorq	%rdx, %rax
	movq	32(%rsp), %rsi
	xorq	%rsi, %r9
	movq	40(%rsp), %r10
	xorq	%r10, %r11
	orq 	%rax, %r8
	orq 	%r9, %r8
	orq 	%r11, %r8
	movq	$0, %rcx
	subq	%r8, %rcx
	orq 	%r8, %rcx
	shrq	$63, %rcx
	movq	$1, %rax
	subq	%rcx, %rax
	movq	$0, %rcx
	subq	%rax, %rcx
	movq	48(%rsp), %r9
	movq	56(%rsp), %rsi
	movq	64(%rsp), %r8
	movq	72(%rsp), %r10
	movq	$-4294967295, %r11
	movq	%r9, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %r9
	xorl	%r12d, %r12d
	adcxq	%rbx, %rsi
	adcxq	%rbp, %r8
	adcxq	%rdx, %r10
	adcxq	%r12, %r9
	movq	%rsi, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%rbx, %r8
	adcxq	%rbp, %r10
	adcxq	%rdx, %r9
	adcxq	%r12, %rsi
	movq	%r8, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %r8
	xorl	%r12d, %r12d
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%rdx, %rsi
	adcxq	%r12, %r8
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %r11, %rdx
	xorl	%r12d, %r12d
	adcxq	%r10, %r9
	adcxq	%rbp, %rsi
	adcxq	%r11, %r8
	adcxq	%r12, %rdx
	movq	$0, %r12
	movq	%r9, %r10
	movq	%rsi, %r11
	movq	%r8, %rbx
	movq	%rdx, %rbp
	movq	$-1, %r13
	subq	%r13, %r10
	movq	$4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %rbx
	movq	$-4294967295, %r13
	sbbq	%r13, %rbp
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%r9, %r10
	cmovb	%rsi, %r11
	cmovb	%r8, %rbx
	cmovb	%rdx, %rbp
	andq	%rcx, %r10
	andq	%rcx, %r11
	andq	%rcx, %rbx
	andq	%rcx, %rbp
	movq	(%rsp), %rcx
	orq 	%rdi, %rcx
	movq	%r10, (%rcx)
	movq	%r11, 8(%rcx)
	movq	%rbx, 16(%rcx)
	movq	%rbp, 24(%rcx)
	movq	80(%rsp), %rbx
	movq	88(%rsp), %rbp
	movq	96(%rsp), %r12
	movq	104(%rsp), %r13
	movq	112(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$192, %rsp
	movq	$192, %rdi
.Lsfj_p256_fp_sqrt_pub$32:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_sqrt_pub$32
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_inv_ct, %function
sfj_p256_fp_inv_ct:
	movq	%rsp, %rax
	leaq	-344(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 296(%rsp)
	movq	%rbp, 304(%rsp)
	movq	%r12, 312(%rsp)
	movq	%r13, 320(%rsp)
	movq	%r14, 328(%rsp)
	movq	%rax, 336(%rsp)
	movq	%rdi, %rax
	lfence
	movq	$0, %rdi
	orq 	%rdi, %rax
	orq 	%rdi, %rsi
	movq	%rax, (%rsp)
	movq	(%rsi), %r9
	movq	8(%rsi), %rax
	movq	16(%rsi), %rcx
	movq	24(%rsi), %rdx
	movq	$4611686018427387903, %r10
	movq	%r9, %r8
	andq	%r10, %r8
	movq	%r8, 56(%rsp)
	shrq	$62, %r9
	movq	%rax, %rsi
	shlq	$2, %rsi
	orq 	%rsi, %r9
	andq	%r10, %r9
	movq	%r9, 64(%rsp)
	shrq	$60, %rax
	movq	%rcx, %rsi
	shlq	$4, %rsi
	orq 	%rsi, %rax
	andq	%r10, %rax
	movq	%rax, 72(%rsp)
	shrq	$58, %rcx
	movq	%rdx, %rsi
	shlq	$6, %rsi
	orq 	%rsi, %rcx
	andq	%r10, %rcx
	movq	%rcx, 80(%rsp)
	shrq	$56, %rdx
	movq	%rdx, 88(%rsp)
	movq	$4611686018427387903, %rdx
	movq	%rdx, 96(%rsp)
	movq	$17179869183, %rdx
	movq	%rdx, 104(%rsp)
	movq	$0, %rax
	movq	%rax, 112(%rsp)
	movq	$4611685743549481024, %rdx
	movq	%rdx, 120(%rsp)
	movq	$255, %rax
	movq	%rax, 128(%rsp)
	movq	$0, %rax
	movq	%rax, 136(%rsp)
	movq	%rax, 144(%rsp)
	movq	%rax, 152(%rsp)
	movq	%rax, 160(%rsp)
	movq	%rax, 168(%rsp)
	movq	%rax, 184(%rsp)
	movq	%rax, 192(%rsp)
	movq	%rax, 200(%rsp)
	movq	%rax, 208(%rsp)
	movq	$1, %rax
	movq	%rax, 176(%rsp)
	movq	$-1, %rax
	movq	%rax, 8(%rsp)
	movq	$9, %rax
	movq	%rax, 16(%rsp)
	cmpq	$0, %rax
	jmp 	.Lsfj_p256_fp_inv_ct$3
.Lsfj_p256_fp_inv_ct$4:
	movq	$-1, %rax
	cmovbe	%rax, %rdi
	movq	8(%rsp), %rax
	movq	96(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	$1, %rsi
	movq	$0, %r8
	movq	$0, %r9
	movq	$1, %r10
	movq	$62, %r11
	cmpq	$0, %r11
	jmp 	.Lsfj_p256_fp_inv_ct$5
.Lsfj_p256_fp_inv_ct$6:
	movq	$-1, %rbx
	cmovbe	%rbx, %rdi
	movq	%rdx, %r13
	andq	$1, %r13
	movq	%rax, %rbp
	shrq	$63, %rbp
	andq	%r13, %rbp
	movq	$0, %rbx
	subq	%rbp, %rbx
	movq	%rbx, %rbp
	notq	%rbp
	movq	$0, %r12
	subq	%r13, %r12
	andq	%rbp, %r12
	xorq	%rbx, %rax
	decq	%rax
	movq	%rcx, %r13
	andq	%rbp, %rcx
	movq	%rdx, %r14
	andq	%rbx, %r14
	orq 	%r14, %rcx
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %rdx
	andq	%rbx, %r13
	subq	%r13, %rdx
	shrq	$1, %rdx
	movq	%rsi, %r13
	movq	%r9, %r14
	andq	%rbp, %rsi
	andq	%rbx, %r14
	orq 	%r14, %rsi
	shlq	$1, %rsi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r9
	andq	%rbx, %r13
	subq	%r13, %r9
	movq	%r8, %r13
	movq	%r10, %r14
	andq	%rbp, %r8
	andq	%rbx, %r14
	orq 	%r14, %r8
	shlq	$1, %r8
	movq	%r13, %rbp
	andq	%r12, %rbp
	addq	%rbp, %r10
	andq	%rbx, %r13
	subq	%r13, %r10
	decq	%r11
	cmpq	$0, %r11
.Lsfj_p256_fp_inv_ct$5:
	jnbe	.Lsfj_p256_fp_inv_ct$6
	movq	$-1, %rcx
	cmovnbe	%rcx, %rdi
	movq	%rax, 8(%rsp)
	movq	%rsi, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%r9, 40(%rsp)
	movq	%r10, 48(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rcx
	sarq	$63, %rcx
	movq	136(%rsp), %r8
	movq	176(%rsp), %rdx
	movq	24(%rsp), %r11
	movq	32(%rsp), %rsi
	movq	%r11, %r9
	andq	%rax, %r9
	movq	%rsi, %rax
	andq	%rcx, %rax
	movq	%r9, %r10
	addq	%rax, %r10
	movq	%r11, %rax
	imulq	%r8, %rax
	movq	%rsi, %rcx
	imulq	%rdx, %rcx
	addq	%rcx, %rax
	movq	$4611686018427387903, %rdx
	imulq	%rdx, %rax
	addq	%r10, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %r10
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	136(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	176(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611686018427387903, %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	144(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	184(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$17179869183, %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 216(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	152(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	192(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 224(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	160(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	200(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611685743549481024, %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 232(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	168(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	208(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$255, %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 240(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 248(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rcx
	sarq	$63, %rcx
	movq	136(%rsp), %r8
	movq	176(%rsp), %rdx
	movq	40(%rsp), %r10
	movq	48(%rsp), %r11
	movq	%r10, %r9
	andq	%rax, %r9
	movq	%r11, %rax
	andq	%rcx, %rax
	movq	%r9, %rsi
	addq	%rax, %rsi
	movq	%r10, %rax
	imulq	%r8, %rax
	movq	%r11, %rcx
	imulq	%rdx, %rcx
	addq	%rcx, %rax
	movq	$4611686018427387903, %rdx
	imulq	%rdx, %rax
	addq	%rsi, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %rsi
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	136(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	176(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611686018427387903, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	144(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	184(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$17179869183, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 256(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	152(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	192(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 264(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	160(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	200(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611685743549481024, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 272(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	168(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	208(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$255, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 280(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 288(%rsp)
	movq	216(%rsp), %rax
	movq	%rax, 136(%rsp)
	movq	224(%rsp), %rax
	movq	%rax, 144(%rsp)
	movq	232(%rsp), %rax
	movq	%rax, 152(%rsp)
	movq	240(%rsp), %rax
	movq	%rax, 160(%rsp)
	movq	248(%rsp), %rax
	movq	%rax, 168(%rsp)
	movq	256(%rsp), %rax
	movq	%rax, 176(%rsp)
	movq	264(%rsp), %rax
	movq	%rax, 184(%rsp)
	movq	272(%rsp), %rax
	movq	%rax, 192(%rsp)
	movq	280(%rsp), %rax
	movq	%rax, 200(%rsp)
	movq	288(%rsp), %rax
	movq	%rax, 208(%rsp)
	movq	24(%rsp), %r10
	movq	32(%rsp), %rsi
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	96(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	56(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	104(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	64(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 256(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	112(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	72(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 264(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	120(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	80(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 272(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	128(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	88(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 280(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 288(%rsp)
	movq	40(%rsp), %rsi
	movq	48(%rsp), %r10
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	96(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	56(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	104(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	64(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 216(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	112(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	72(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 224(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	120(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	80(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 232(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	128(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	88(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 240(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 248(%rsp)
	movq	256(%rsp), %rax
	movq	%rax, 96(%rsp)
	movq	264(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	272(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	280(%rsp), %rax
	movq	%rax, 120(%rsp)
	movq	288(%rsp), %rax
	movq	%rax, 128(%rsp)
	movq	216(%rsp), %rax
	movq	%rax, 56(%rsp)
	movq	224(%rsp), %rax
	movq	%rax, 64(%rsp)
	movq	232(%rsp), %rax
	movq	%rax, 72(%rsp)
	movq	240(%rsp), %rax
	movq	%rax, 80(%rsp)
	movq	248(%rsp), %rax
	movq	%rax, 88(%rsp)
	movq	16(%rsp), %rax
	decq	%rax
	movq	%rax, 16(%rsp)
	cmpq	$0, %rax
.Lsfj_p256_fp_inv_ct$3:
	jnbe	.Lsfj_p256_fp_inv_ct$4
	movq	$-1, %rax
	cmovnbe	%rax, %rdi
	movq	8(%rsp), %rax
	movq	96(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	$1, %rsi
	movq	$0, %r8
	movq	$0, %r9
	movq	$1, %r10
	movq	$62, %r11
	cmpq	$0, %r11
	jmp 	.Lsfj_p256_fp_inv_ct$1
.Lsfj_p256_fp_inv_ct$2:
	movq	$-1, %rbx
	cmovbe	%rbx, %rdi
	movq	%rdx, %r13
	andq	$1, %r13
	movq	%rax, %rbp
	shrq	$63, %rbp
	andq	%r13, %rbp
	movq	$0, %rbx
	subq	%rbp, %rbx
	movq	%rbx, %rbp
	notq	%rbp
	movq	$0, %r12
	subq	%r13, %r12
	andq	%rbp, %r12
	xorq	%rbx, %rax
	decq	%rax
	movq	%rcx, %r13
	andq	%rbp, %rcx
	movq	%rdx, %r14
	andq	%rbx, %r14
	orq 	%r14, %rcx
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %rdx
	andq	%rbx, %r13
	subq	%r13, %rdx
	shrq	$1, %rdx
	movq	%rsi, %r13
	movq	%r9, %r14
	andq	%rbp, %rsi
	andq	%rbx, %r14
	orq 	%r14, %rsi
	shlq	$1, %rsi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r9
	andq	%rbx, %r13
	subq	%r13, %r9
	movq	%r8, %r13
	movq	%r10, %r14
	andq	%rbp, %r8
	andq	%rbx, %r14
	orq 	%r14, %r8
	shlq	$1, %r8
	movq	%r13, %rbp
	andq	%r12, %rbp
	addq	%rbp, %r10
	andq	%rbx, %r13
	subq	%r13, %r10
	decq	%r11
	cmpq	$0, %r11
.Lsfj_p256_fp_inv_ct$1:
	jnbe	.Lsfj_p256_fp_inv_ct$2
	movq	$-1, %rax
	cmovnbe	%rax, %rdi
	movq	%rsi, 8(%rsp)
	movq	%r8, 16(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rcx
	sarq	$63, %rcx
	movq	136(%rsp), %r8
	movq	176(%rsp), %rdx
	movq	8(%rsp), %r10
	movq	16(%rsp), %rsi
	movq	%r10, %r9
	andq	%rax, %r9
	movq	%rsi, %rax
	andq	%rcx, %rax
	movq	%r9, %r11
	addq	%rax, %r11
	movq	%r10, %rax
	imulq	%r8, %rax
	movq	%rsi, %rcx
	imulq	%rdx, %rcx
	addq	%rcx, %rax
	movq	$4611686018427387903, %rdx
	imulq	%rdx, %rax
	addq	%r11, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %r11
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	136(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	176(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611686018427387903, %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	144(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	184(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$17179869183, %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 216(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	152(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	192(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 224(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	160(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	200(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$4611685743549481024, %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 232(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	168(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	208(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	$255, %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 240(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 248(%rsp)
	movq	8(%rsp), %rsi
	movq	16(%rsp), %r10
	movq	$4611686018427387903, %r8
	movq	$0, %rcx
	movq	$0, %r9
	movq	96(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	56(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	104(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	64(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 176(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	112(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	72(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 184(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	120(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	80(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 192(%rsp)
	shrq	$62, %r9
	movq	%rcx, %rax
	shlq	$2, %rax
	orq 	%rax, %r9
	sarq	$62, %rcx
	movq	128(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	88(%rsp), %rdx
	movq	%r10, %rax
	imulq	%rdx
	addq	%rax, %r9
	adcq	%rdx, %rcx
	movq	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 200(%rsp)
	shrq	$62, %r9
	shlq	$2, %rcx
	orq 	%rcx, %r9
	movq	%r9, 208(%rsp)
	movq	216(%rsp), %r9
	movq	224(%rsp), %r11
	movq	232(%rsp), %rcx
	movq	240(%rsp), %rdx
	movq	248(%rsp), %rax
	movq	$4611686018427387903, %r8
	movq	%rax, %rsi
	sarq	$63, %rsi
	movq	$4611686018427387903, %r10
	andq	%rsi, %r10
	addq	%r10, %r9
	movq	%r9, %r10
	andq	%r8, %r10
	shrq	$62, %r9
	movq	$17179869183, %r13
	andq	%rsi, %r13
	addq	%r11, %r9
	addq	%r13, %r9
	movq	%r9, %r11
	andq	%r8, %r11
	shrq	$62, %r9
	addq	%rcx, %r9
	movq	%r9, %rcx
	andq	%r8, %rcx
	shrq	$62, %r9
	movq	$4611685743549481024, %r13
	andq	%rsi, %r13
	addq	%rdx, %r9
	addq	%r13, %r9
	movq	%r9, %rdx
	andq	%r8, %rdx
	shrq	$62, %r9
	movq	$255, %r13
	andq	%rsi, %r13
	addq	%r9, %rax
	addq	%r13, %rax
	movq	208(%rsp), %rsi
	sarq	$63, %rsi
	movq	%rsi, %r9
	notq	%r9
	movq	$0, %rbx
	subq	%r10, %rbx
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
	andq	%r9, %r10
	andq	%rsi, %rbp
	orq 	%rbp, %r10
	andq	%r9, %r11
	andq	%rsi, %r12
	orq 	%r12, %r11
	andq	%r9, %rcx
	andq	%rsi, %r13
	orq 	%r13, %rcx
	andq	%r9, %rdx
	andq	%rsi, %r14
	orq 	%r14, %rdx
	andq	%r9, %rax
	andq	%rsi, %rbx
	orq 	%rbx, %rax
	movq	%rax, %rsi
	sarq	$63, %rsi
	movq	$4611686018427387903, %r9
	andq	%rsi, %r9
	addq	%r9, %r10
	movq	%r10, %r9
	andq	%r8, %r9
	shrq	$62, %r10
	movq	$17179869183, %r13
	andq	%rsi, %r13
	addq	%r11, %r10
	addq	%r13, %r10
	movq	%r10, %r11
	andq	%r8, %r11
	shrq	$62, %r10
	addq	%rcx, %r10
	movq	%r10, %rcx
	andq	%r8, %rcx
	shrq	$62, %r10
	movq	$4611685743549481024, %r13
	andq	%rsi, %r13
	addq	%rdx, %r10
	addq	%r13, %r10
	movq	%r10, %rdx
	andq	%r8, %rdx
	shrq	$62, %r10
	movq	$255, %r8
	andq	%rsi, %r8
	addq	%r10, %rax
	addq	%r8, %rax
	movq	%r11, %r8
	shlq	$62, %r8
	orq 	%r8, %r9
	shrq	$2, %r11
	movq	%rcx, %rsi
	shlq	$60, %rsi
	orq 	%rsi, %r11
	shrq	$4, %rcx
	movq	%rdx, %rsi
	shlq	$58, %rsi
	orq 	%rsi, %rcx
	shrq	$6, %rdx
	shlq	$56, %rax
	orq 	%rax, %rdx
	movq	(%rsp), %rax
	orq 	%rdi, %rax
	movq	%r9, (%rax)
	movq	%r11, 8(%rax)
	movq	%rcx, 16(%rax)
	movq	%rdx, 24(%rax)
	movq	296(%rsp), %rbx
	movq	304(%rsp), %rbp
	movq	312(%rsp), %r12
	movq	320(%rsp), %r13
	movq	328(%rsp), %r14
	movq	336(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$344, %rsp
	movq	$344, %rdi
.Lsfj_p256_fp_inv_ct$7:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_inv_ct$7
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_cselect, %function
sfj_p256_fp_cselect:
	movq	%rsp, %rax
	leaq	-24(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%rax, 16(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %rdx
	movq	(%rsi), %r8
	movq	8(%rsi), %rax
	movq	16(%rsi), %r9
	movq	24(%rsi), %r11
	movq	(%rdx), %rsi
	movq	8(%rdx), %r10
	movq	16(%rdx), %rbx
	movq	24(%rdx), %rdx
	movq	$0, %rbp
	subq	%rcx, %rbp
	orq 	%rcx, %rbp
	sarq	$63, %rbp
	movq	%rbp, %rcx
	notq	%rcx
	andq	%rcx, %r8
	andq	%rbp, %rsi
	orq 	%rsi, %r8
	andq	%rcx, %rax
	andq	%rbp, %r10
	orq 	%r10, %rax
	andq	%rcx, %r9
	andq	%rbp, %rbx
	orq 	%rbx, %r9
	andq	%rcx, %r11
	andq	%rbp, %rdx
	orq 	%rdx, %r11
	movq	%r8, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%r9, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rbp
	movq	16(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$24, %rsp
	movq	$24, %rdi
.Lsfj_p256_fp_cselect$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_cselect$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_neg, %function
sfj_p256_fp_neg:
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	(%rsi), %r8
	movq	8(%rsi), %rax
	movq	16(%rsi), %r9
	movq	24(%rsi), %rcx
	movq	%r8, %rdx
	orq 	%rax, %rdx
	orq 	%r9, %rdx
	orq 	%rcx, %rdx
	movq	$0, %rsi
	subq	%rdx, %rsi
	orq 	%rdx, %rsi
	sarq	$63, %rsi
	movq	$-1, %r10
	subq	%r8, %r10
	movq	$4294967295, %rdx
	sbbq	%rax, %rdx
	movq	$0, %r8
	sbbq	%r9, %r8
	movq	$-4294967295, %r9
	sbbq	%rcx, %r9
	andq	%rsi, %r10
	andq	%rsi, %rdx
	andq	%rsi, %r8
	andq	%rsi, %r9
	movq	%r10, (%rdi)
	movq	%rdx, 8(%rdi)
	movq	%r8, 16(%rdi)
	movq	%r9, 24(%rdi)
	ret
	.type	sfj_p256_fp_sub, %function
sfj_p256_fp_sub:
	movq	%rsp, %rax
	leaq	-16(%rsp), %rsp
	andq	$-8, %rsp
	movq	%r13, (%rsp)
	movq	%rax, 8(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %rdx
	movq	(%rsi), %r10
	movq	8(%rsi), %r11
	movq	16(%rsi), %rax
	movq	24(%rsi), %rcx
	movq	(%rdx), %rsi
	movq	8(%rdx), %r8
	movq	16(%rdx), %r9
	movq	24(%rdx), %rdx
	subq	%rsi, %r10
	sbbq	%r8, %r11
	sbbq	%r9, %rax
	sbbq	%rdx, %rcx
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rsi
	andq	%rdx, %rsi
	movq	$4294967295, %r8
	andq	%rdx, %r8
	movq	$0, %r9
	andq	%rdx, %r9
	movq	$-4294967295, %r13
	andq	%rdx, %r13
	xorl	%edx, %edx
	adcxq	%rsi, %r10
	adcxq	%r8, %r11
	adcxq	%r9, %rax
	adcxq	%r13, %rcx
	movq	%r10, (%rdi)
	movq	%r11, 8(%rdi)
	movq	%rax, 16(%rdi)
	movq	%rcx, 24(%rdi)
	movq	(%rsp), %r13
	movq	8(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$16, %rsp
	movq	$16, %rdi
.Lsfj_p256_fp_sub$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_sub$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_add, %function
sfj_p256_fp_add:
	movq	%rsp, %rax
	leaq	-32(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%r12, 8(%rsp)
	movq	%r13, 16(%rsp)
	movq	%rax, 24(%rsp)
	movq	%rsi, %rcx
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rcx
	orq 	%rax, %rdx
	movq	(%rcx), %rsi
	movq	8(%rcx), %r11
	movq	16(%rcx), %rax
	movq	24(%rcx), %rcx
	movq	(%rdx), %r8
	movq	8(%rdx), %r10
	movq	16(%rdx), %r9
	movq	24(%rdx), %rdx
	xorl	%r12d, %r12d
	movq	$0, %rbx
	adcxq	%r8, %rsi
	adcxq	%r10, %r11
	adcxq	%r9, %rax
	adcxq	%rdx, %rcx
	adcxq	%r12, %rbx
	movq	%rsi, %r10
	movq	%r11, %rdx
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rbx, %r12
	movq	$-1, %r13
	subq	%r13, %r10
	movq	$4294967295, %r13
	sbbq	%r13, %rdx
	movq	$0, %r13
	sbbq	%r13, %r8
	movq	$-4294967295, %r13
	sbbq	%r13, %r9
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r10
	cmovb	%r11, %rdx
	cmovb	%rax, %r8
	cmovb	%rcx, %r9
	movq	%r10, (%rdi)
	movq	%rdx, 8(%rdi)
	movq	%r8, 16(%rdi)
	movq	%r9, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %r12
	movq	16(%rsp), %r13
	movq	24(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$32, %rsp
	movq	$32, %rdi
.Lsfj_p256_fp_add$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_add$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_sqr_mont, %function
sfj_p256_fp_sqr_mont:
	movq	%rsp, %rax
	leaq	-72(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 32(%rsp)
	movq	%rbp, 40(%rsp)
	movq	%r12, 48(%rsp)
	movq	%r13, 56(%rsp)
	movq	%rax, 64(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	(%rsi), %r8
	movq	%r8, (%rsp)
	movq	8(%rsi), %rax
	movq	%rax, 8(%rsp)
	movq	16(%rsi), %rax
	movq	%rax, 16(%rsp)
	movq	24(%rsi), %rcx
	movq	%rcx, 24(%rsp)
	xorl	%r10d, %r10d
	movq	(%rsp), %rsi
	movq	8(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rax, %rcx
	movq	16(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %r9
	adcxq	%rdx, %rcx
	movq	24(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%r10, %rsi
	xorl	%r11d, %r11d
	movq	8(%rsp), %r10
	movq	16(%rsp), %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r8
	movq	%r10, %rdx
	mulxq	%r8, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	16(%rsp), %rdx
	movq	24(%rsp), %r8
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r10
	adcxq	%r11, %r8
	xorl	%edx, %edx
	movq	$0, %r11
	adcxq	%rax, %rax
	adcxq	%rcx, %rcx
	adcxq	%r9, %r9
	adcxq	%rsi, %rsi
	adcxq	%r10, %r10
	adcxq	%r8, %r8
	adcxq	%rdx, %r11
	xorl	%edx, %edx
	movq	(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rdx, %rax
	movq	8(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %r9
	movq	16(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rdx, %r10
	movq	24(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adcxq	%rdx, %r11
	movq	%rsi, (%rsp)
	movq	%r10, 8(%rsp)
	movq	%r8, 16(%rsp)
	movq	%r11, 24(%rsp)
	movq	$-4294967295, %r8
	movq	%rbx, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%r8, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%r10, %rax
	adcxq	%r11, %rcx
	adcxq	%rdx, %r9
	adcxq	%r12, %rsi
	movq	%rax, %r11
	shlq	$32, %r11
	movq	%rax, %rbp
	shrq	$32, %rbp
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r10
	xorl	%eax, %eax
	adcxq	%r11, %rcx
	adcxq	%rbp, %r9
	adcxq	%rdx, %rsi
	adcxq	%rax, %r10
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rax
	shrq	$32, %rax
	movq	%rcx, %rdx
	mulxq	%r8, %rdx, %rcx
	xorl	%r12d, %r12d
	adcxq	%r11, %r9
	adcxq	%rax, %rsi
	adcxq	%rdx, %r10
	adcxq	%r12, %rcx
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rax
	shrq	$32, %rax
	mulxq	%r8, %r8, %rdx
	xorl	%r9d, %r9d
	adcxq	%r11, %rsi
	adcxq	%rax, %r10
	adcxq	%r8, %rcx
	adcxq	%r9, %rdx
	xorl	%eax, %eax
	movq	$0, %rbx
	movq	(%rsp), %r8
	adcxq	%r8, %rsi
	movq	8(%rsp), %r8
	adcxq	%r8, %r10
	movq	16(%rsp), %r8
	adcxq	%r8, %rcx
	movq	24(%rsp), %r11
	adcxq	%r11, %rdx
	adcxq	%rax, %rbx
	movq	%rsi, %r8
	movq	%r10, %rax
	movq	%rcx, %r9
	movq	%rdx, %r11
	movq	%rbx, %r12
	movq	$-1, %r13
	subq	%r13, %r8
	movq	$4294967295, %r13
	sbbq	%r13, %rax
	movq	$0, %r13
	sbbq	%r13, %r9
	movq	$-4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r8
	cmovb	%r10, %rax
	cmovb	%rcx, %r9
	cmovb	%rdx, %r11
	movq	%r8, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%r9, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	32(%rsp), %rbx
	movq	40(%rsp), %rbp
	movq	48(%rsp), %r12
	movq	56(%rsp), %r13
	movq	64(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$72, %rsp
	movq	$72, %rdi
.Lsfj_p256_fp_sqr_mont$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_sqr_mont$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_mul_mont, %function
sfj_p256_fp_mul_mont:
	movq	%rsp, %rax
	leaq	-104(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	movq	%r12, 80(%rsp)
	movq	%r13, 88(%rsp)
	movq	%rax, 96(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %rdx
	movq	(%rsi), %r8
	movq	%r8, (%rsp)
	movq	8(%rsi), %rax
	movq	%rax, 8(%rsp)
	movq	16(%rsi), %rax
	movq	%rax, 16(%rsp)
	movq	24(%rsi), %rcx
	movq	%rcx, 24(%rsp)
	movq	(%rdx), %rsi
	movq	%rsi, 32(%rsp)
	movq	8(%rdx), %rax
	movq	%rax, 40(%rsp)
	movq	16(%rdx), %rax
	movq	%rax, 48(%rsp)
	movq	24(%rdx), %rcx
	movq	%rcx, 56(%rsp)
	xorl	%r10d, %r10d
	movq	(%rsp), %rsi
	movq	32(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %r8, %rax
	movq	40(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %rax
	movq	48(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rcx
	adcxq	%r10, %rsi
	xorl	%r11d, %r11d
	movq	8(%rsp), %r10
	movq	32(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	16(%rsp), %rbx
	movq	32(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %r10
	movq	56(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rdx, %rbx
	adcxq	%rdx, %r10
	adoxq	%r11, %rbx
	adcxq	%r11, %rbx
	xorl	%r11d, %r11d
	movq	24(%rsp), %rbp
	movq	32(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rsi
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r10
	movq	48(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %rbp, %rdx
	adcxq	%rbp, %rbx
	adoxq	%r11, %rdx
	adcxq	%r11, %rdx
	movq	%rsi, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	%rbx, 48(%rsp)
	movq	%rdx, 56(%rsp)
	movq	$-4294967295, %r10
	movq	%r8, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r8
	shrq	$32, %r8
	mulxq	%r10, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%r11, %rax
	adcxq	%r8, %r9
	adcxq	%rdx, %rcx
	adcxq	%r12, %rsi
	movq	%rax, %r11
	shlq	$32, %r11
	movq	%rax, %rbp
	shrq	$32, %rbp
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %r8
	xorl	%eax, %eax
	adcxq	%r11, %r9
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rax, %r8
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rax
	shrq	$32, %rax
	mulxq	%r10, %rdx, %r9
	xorl	%r12d, %r12d
	adcxq	%r11, %rcx
	adcxq	%rax, %rsi
	adcxq	%rdx, %r8
	adcxq	%r12, %r9
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rax
	shrq	$32, %rax
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rcx
	xorl	%r10d, %r10d
	adcxq	%r11, %rsi
	adcxq	%rax, %r8
	adcxq	%rdx, %r9
	adcxq	%r10, %rcx
	xorl	%eax, %eax
	movq	$0, %rbx
	movq	32(%rsp), %rdx
	adcxq	%rdx, %rsi
	movq	40(%rsp), %r10
	adcxq	%r10, %r8
	movq	48(%rsp), %rdx
	adcxq	%rdx, %r9
	movq	56(%rsp), %rdx
	adcxq	%rdx, %rcx
	adcxq	%rax, %rbx
	movq	%rsi, %r10
	movq	%r8, %rax
	movq	%r9, %rdx
	movq	%rcx, %r11
	movq	%rbx, %r12
	movq	$-1, %r13
	subq	%r13, %r10
	movq	$4294967295, %r13
	sbbq	%r13, %rax
	movq	$0, %r13
	sbbq	%r13, %rdx
	movq	$-4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r10
	cmovb	%r8, %rax
	cmovb	%r9, %rdx
	cmovb	%rcx, %r11
	movq	%r10, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	64(%rsp), %rbx
	movq	72(%rsp), %rbp
	movq	80(%rsp), %r12
	movq	88(%rsp), %r13
	movq	96(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$104, %rsp
	movq	$104, %rdi
.Lsfj_p256_fp_mul_mont$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_mul_mont$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_from_mont, %function
sfj_p256_fp_from_mont:
	movq	%rsp, %rax
	leaq	-32(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbp, (%rsp)
	movq	%r12, 8(%rsp)
	movq	%r13, 16(%rsp)
	movq	%rax, 24(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	(%rsi), %rax
	movq	8(%rsi), %r9
	movq	16(%rsi), %rcx
	movq	24(%rsi), %r8
	movq	$-4294967295, %r11
	movq	%rax, %r10
	shlq	$32, %r10
	movq	%rax, %rbp
	shrq	$32, %rbp
	movq	%rax, %rdx
	mulxq	%r11, %rdx, %rsi
	xorl	%eax, %eax
	adcxq	%r10, %r9
	adcxq	%rbp, %rcx
	adcxq	%rdx, %r8
	adcxq	%rax, %rsi
	movq	%r9, %rdx
	movq	%rdx, %rax
	shlq	$32, %rax
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%r11, %rdx, %r10
	xorl	%r12d, %r12d
	adcxq	%rax, %rcx
	adcxq	%r9, %r8
	adcxq	%rdx, %rsi
	adcxq	%r12, %r10
	movq	%rcx, %rax
	shlq	$32, %rax
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%r11, %rdx, %rcx
	xorl	%r12d, %r12d
	adcxq	%rax, %r8
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%r12, %rcx
	movq	%r8, %rdx
	movq	%rdx, %rax
	shlq	$32, %rax
	movq	%rdx, %r8
	shrq	$32, %r8
	mulxq	%r11, %r11, %rdx
	xorl	%r9d, %r9d
	adcxq	%rax, %rsi
	adcxq	%r8, %r10
	adcxq	%r11, %rcx
	adcxq	%r9, %rdx
	movq	$0, %r12
	movq	%rsi, %r8
	movq	%r10, %rax
	movq	%rcx, %r9
	movq	%rdx, %r11
	movq	$-1, %r13
	subq	%r13, %r8
	movq	$4294967295, %r13
	sbbq	%r13, %rax
	movq	$0, %r13
	sbbq	%r13, %r9
	movq	$-4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r8
	cmovb	%r10, %rax
	cmovb	%rcx, %r9
	cmovb	%rdx, %r11
	movq	%r8, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%r9, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	(%rsp), %rbp
	movq	8(%rsp), %r12
	movq	16(%rsp), %r13
	movq	24(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$32, %rsp
	movq	$32, %rdi
.Lsfj_p256_fp_from_mont$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_from_mont$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fp_to_mont, %function
sfj_p256_fp_to_mont:
	movq	%rsp, %rax
	leaq	-104(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	movq	%r12, 80(%rsp)
	movq	%r13, 88(%rsp)
	movq	%rax, 96(%rsp)
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	movq	(%rsi), %r8
	movq	%r8, (%rsp)
	movq	8(%rsi), %rax
	movq	%rax, 8(%rsp)
	movq	16(%rsi), %rax
	movq	%rax, 16(%rsp)
	movq	24(%rsi), %rcx
	movq	%rcx, 24(%rsp)
	movq	$3, %rsi
	movq	%rsi, 32(%rsp)
	movq	$-17179869185, %rdx
	movq	%rdx, 40(%rsp)
	movq	$-2, %rax
	movq	%rax, 48(%rsp)
	movq	$21474836477, %rdx
	movq	%rdx, 56(%rsp)
	xorl	%r10d, %r10d
	movq	(%rsp), %rsi
	movq	32(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r8, %rax
	movq	40(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %rax
	movq	48(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rcx
	adcxq	%r10, %rsi
	xorl	%r11d, %r11d
	movq	8(%rsp), %r10
	movq	32(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	16(%rsp), %rbx
	movq	32(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %r10
	movq	56(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rdx, %rbx
	adcxq	%rdx, %r10
	adoxq	%r11, %rbx
	adcxq	%r11, %rbx
	xorl	%r11d, %r11d
	movq	24(%rsp), %rbp
	movq	32(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rsi
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r10
	movq	48(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %rbp, %rdx
	adcxq	%rbp, %rbx
	adoxq	%r11, %rdx
	adcxq	%r11, %rdx
	movq	%rsi, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	%rbx, 48(%rsp)
	movq	%rdx, 56(%rsp)
	movq	$-4294967295, %r10
	movq	%r8, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r8
	shrq	$32, %r8
	mulxq	%r10, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%r11, %rax
	adcxq	%r8, %r9
	adcxq	%rdx, %rcx
	adcxq	%r12, %rsi
	movq	%rax, %r11
	shlq	$32, %r11
	movq	%rax, %rbp
	shrq	$32, %rbp
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %r8
	xorl	%eax, %eax
	adcxq	%r11, %r9
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rax, %r8
	movq	%r9, %rdx
	movq	%rdx, %rax
	shlq	$32, %rax
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%r10, %rdx, %r9
	xorl	%r12d, %r12d
	adcxq	%rax, %rcx
	adcxq	%r11, %rsi
	adcxq	%rdx, %r8
	adcxq	%r12, %r9
	movq	%rcx, %rax
	shlq	$32, %rax
	movq	%rcx, %r11
	shrq	$32, %r11
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rcx
	xorl	%r10d, %r10d
	adcxq	%rax, %rsi
	adcxq	%r11, %r8
	adcxq	%rdx, %r9
	adcxq	%r10, %rcx
	xorl	%eax, %eax
	movq	$0, %rbx
	movq	32(%rsp), %rdx
	adcxq	%rdx, %rsi
	movq	40(%rsp), %r10
	adcxq	%r10, %r8
	movq	48(%rsp), %rdx
	adcxq	%rdx, %r9
	movq	56(%rsp), %rdx
	adcxq	%rdx, %rcx
	adcxq	%rax, %rbx
	movq	%rsi, %r10
	movq	%r8, %rax
	movq	%r9, %rdx
	movq	%rcx, %r11
	movq	%rbx, %r12
	movq	$-1, %r13
	subq	%r13, %r10
	movq	$4294967295, %r13
	sbbq	%r13, %rax
	movq	$0, %r13
	sbbq	%r13, %rdx
	movq	$-4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r10
	cmovb	%r8, %rax
	cmovb	%r9, %rdx
	cmovb	%rcx, %r11
	movq	%r10, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	64(%rsp), %rbx
	movq	72(%rsp), %rbp
	movq	80(%rsp), %r12
	movq	88(%rsp), %r13
	movq	96(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$104, %rsp
	movq	$104, %rdi
.Lsfj_p256_fp_to_mont$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fp_to_mont$1
	movq	%rsi, %rsp
	lfence
	ret
.Lfp_sqr_mont_reg$1:
	movq	%r8, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%r9, 24(%rsp)
	movq	%r11, 32(%rsp)
	xorl	%r10d, %r10d
	movq	8(%rsp), %rsi
	movq	16(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rax, %rcx
	movq	24(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %r9
	adcxq	%rdx, %rcx
	movq	32(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%r10, %rsi
	xorl	%r11d, %r11d
	movq	16(%rsp), %r10
	movq	24(%rsp), %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rsi
	movq	32(%rsp), %r8
	movq	%r10, %rdx
	mulxq	%r8, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	24(%rsp), %rdx
	movq	32(%rsp), %r8
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r10
	adcxq	%r11, %r8
	xorl	%edx, %edx
	movq	$0, %r11
	adcxq	%rax, %rax
	adcxq	%rcx, %rcx
	adcxq	%r9, %r9
	adcxq	%rsi, %rsi
	adcxq	%r10, %r10
	adcxq	%r8, %r8
	adcxq	%rdx, %r11
	xorl	%edx, %edx
	movq	8(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rdx, %rax
	movq	16(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %r9
	movq	24(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rdx, %r10
	movq	32(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adcxq	%rdx, %r11
	movq	%rsi, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%r8, 24(%rsp)
	movq	%r11, 32(%rsp)
	movq	$-4294967295, %r8
	movq	%rbx, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%r8, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%r10, %rax
	adcxq	%r11, %rcx
	adcxq	%rdx, %r9
	adcxq	%r12, %rsi
	movq	%rax, %r11
	shlq	$32, %r11
	movq	%rax, %rbp
	shrq	$32, %rbp
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r10
	xorl	%eax, %eax
	adcxq	%r11, %rcx
	adcxq	%rbp, %r9
	adcxq	%rdx, %rsi
	adcxq	%rax, %r10
	movq	%rcx, %rax
	shlq	$32, %rax
	movq	%rcx, %r11
	shrq	$32, %r11
	movq	%rcx, %rdx
	mulxq	%r8, %rdx, %rcx
	xorl	%r12d, %r12d
	adcxq	%rax, %r9
	adcxq	%r11, %rsi
	adcxq	%rdx, %r10
	adcxq	%r12, %rcx
	movq	%r9, %rdx
	movq	%rdx, %rax
	shlq	$32, %rax
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%r8, %r8, %rdx
	xorl	%r11d, %r11d
	adcxq	%rax, %rsi
	adcxq	%r9, %r10
	adcxq	%r8, %rcx
	adcxq	%r11, %rdx
	xorl	%eax, %eax
	movq	$0, %rbx
	movq	8(%rsp), %r8
	adcxq	%r8, %rsi
	movq	16(%rsp), %r8
	adcxq	%r8, %r10
	movq	24(%rsp), %r8
	adcxq	%r8, %rcx
	movq	32(%rsp), %r11
	adcxq	%r11, %rdx
	adcxq	%rax, %rbx
	movq	%rsi, %r8
	movq	%r10, %rax
	movq	%rcx, %r9
	movq	%rdx, %r11
	movq	%rbx, %r12
	movq	$-1, %r13
	subq	%r13, %r8
	movq	$4294967295, %r13
	sbbq	%r13, %rax
	movq	$0, %r13
	sbbq	%r13, %r9
	movq	$-4294967295, %r13
	sbbq	%r13, %r11
	movq	$0, %r13
	sbbq	%r13, %r12
	cmovb	%rsi, %r8
	cmovb	%r10, %rax
	cmovb	%rcx, %r9
	cmovb	%rdx, %r11
	ret
.Lfp_mul_mont_reg$1:
	movq	%r8, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%r9, 24(%rsp)
	movq	%r11, 32(%rsp)
	movq	%rcx, 40(%rsp)
	movq	%rdx, 48(%rsp)
	movq	%rsi, 56(%rsp)
	movq	%r10, 64(%rsp)
	xorl	%r10d, %r10d
	movq	8(%rsp), %rsi
	movq	40(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r8, %rax
	movq	48(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %rax
	movq	56(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r9
	movq	64(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rcx
	adcxq	%r10, %rsi
	xorl	%r11d, %r11d
	movq	16(%rsp), %r10
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r9
	movq	48(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	56(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	64(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	24(%rsp), %rbx
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %r10
	movq	64(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rdx, %rbx
	adcxq	%rdx, %r10
	adoxq	%r11, %rbx
	adcxq	%r11, %rbx
	xorl	%r11d, %r11d
	movq	32(%rsp), %rbp
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rsi
	movq	48(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r10
	movq	56(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %rbp, %rdx
	adcxq	%rbp, %rbx
	adoxq	%r11, %rdx
	adcxq	%r11, %rdx
	movq	%rsi, 40(%rsp)
	movq	%r10, 48(%rsp)
	movq	%rbx, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	$-4294967295, %r10
	movq	%r8, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r8
	shrq	$32, %r8
	mulxq	%r10, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%r11, %rax
	adcxq	%r8, %r9
	adcxq	%rdx, %rcx
	adcxq	%r12, %rsi
	movq	%rax, %r11
	shlq	$32, %r11
	movq	%rax, %r8
	shrq	$32, %r8
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rbx
	xorl	%eax, %eax
	adcxq	%r11, %r9
	adcxq	%r8, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rax, %rbx
	movq	%r9, %rdx
	movq	%rdx, %rax
	shlq	$32, %rax
	movq	%rdx, %r8
	shrq	$32, %r8
	mulxq	%r10, %rdx, %rbp
	xorl	%r9d, %r9d
	adcxq	%rax, %rcx
	adcxq	%r8, %rsi
	adcxq	%rdx, %rbx
	adcxq	%r9, %rbp
	movq	%rcx, %rax
	shlq	$32, %rax
	movq	%rcx, %r8
	shrq	$32, %r8
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rcx
	xorl	%r9d, %r9d
	adcxq	%rax, %rsi
	adcxq	%r8, %rbx
	adcxq	%rdx, %rbp
	adcxq	%r9, %rcx
	xorl	%eax, %eax
	movq	$0, %rdx
	movq	40(%rsp), %r8
	adcxq	%r8, %rsi
	movq	48(%rsp), %r8
	adcxq	%r8, %rbx
	movq	56(%rsp), %r8
	adcxq	%r8, %rbp
	movq	64(%rsp), %r11
	adcxq	%r11, %rcx
	adcxq	%rax, %rdx
	movq	%rsi, %r8
	movq	%rbx, %rax
	movq	%rbp, %r9
	movq	%rcx, %r11
	movq	$-1, %r10
	subq	%r10, %r8
	movq	$4294967295, %r10
	sbbq	%r10, %rax
	movq	$0, %r10
	sbbq	%r10, %r9
	movq	$-4294967295, %r10
	sbbq	%r10, %r11
	movq	$0, %r10
	sbbq	%r10, %rdx
	cmovb	%rsi, %r8
	cmovb	%rbx, %rax
	cmovb	%rbp, %r9
	cmovb	%rcx, %r11
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
