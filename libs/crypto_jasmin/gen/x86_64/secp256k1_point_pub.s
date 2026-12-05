	.att_syntax
	.text
	.p2align	5
	.global	sfj_k1_pub_decompress_x86
	.global	sfj_k1_verify_bip340_x86
	.global	sfj_k1_verify_ecdsa_x86
	.type	sfj_k1_pub_decompress_x86, %function
sfj_k1_pub_decompress_x86:
	movq	%rsp, %rax
	leaq	-360(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 304(%rsp)
	movq	%rbp, 312(%rsp)
	movq	%r12, 320(%rsp)
	movq	%r13, 328(%rsp)
	movq	%r14, 336(%rsp)
	movq	%r15, 344(%rsp)
	movq	%rax, 352(%rsp)
	movq	%rdi, (%rsp)
	movq	%rdx, 8(%rsp)
	movq	(%rsi), %rcx
	movq	%rcx, 16(%rsp)
	movq	8(%rsi), %r9
	movq	%r9, 24(%rsp)
	movq	16(%rsi), %r8
	movq	%r8, 32(%rsp)
	movq	24(%rsi), %rax
	movq	%rax, 40(%rsp)
	movq	$-4294968273, %rdx
	movq	$-1, %rsi
	movq	$-1, %r10
	movq	$-1, %r11
	subq	%rdx, %rcx
	sbbq	%rsi, %r9
	sbbq	%r10, %r8
	sbbq	%r11, %rax
	movq	$0, %r11
	movq	$1, %rax
	cmovb	%rax, %r11
	cmpq	$0, %r11
	je  	.Lsfj_k1_pub_decompress_x86$1
	movq	16(%rsp), %rdx
	movq	%rdx, 48(%rsp)
	movq	24(%rsp), %rdx
	movq	%rdx, 56(%rsp)
	movq	32(%rsp), %rdx
	movq	%rdx, 64(%rsp)
	movq	40(%rsp), %rdx
	movq	%rdx, 72(%rsp)
	leaq	48(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$34:
	leaq	40(%rsp), %rsp
	movq	16(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	24(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	32(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	40(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$33:
	leaq	32(%rsp), %rsp
	movq	(%r9), %r10
	movq	8(%r9), %rdi
	movq	16(%r9), %r8
	movq	24(%r9), %rax
	movq	$7, %rcx
	movq	$0, %rdx
	movq	$0, %rsi
	movq	$0, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rcx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rsi, %r8
	adcxq	%r11, %rax
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	xorl	%esi, %esi
	adcxq	%rcx, %r10
	adcxq	%rsi, %rdi
	adcxq	%rsi, %r8
	adcxq	%rsi, %rax
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	addq	%rcx, %r10
	movq	%r10, %rcx
	movq	%rdi, %rdx
	movq	%r8, %rsi
	movq	%rax, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rcx
	adcxq	%rbp, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r11
	cmovb	%rcx, %r10
	cmovb	%rdx, %rdi
	cmovb	%rsi, %r8
	cmovb	%r11, %rax
	movq	%r10, 112(%rsp)
	movq	%r10, (%r9)
	movq	%rdi, 120(%rsp)
	movq	%rdi, 8(%r9)
	movq	%r8, 128(%rsp)
	movq	%r8, 16(%r9)
	movq	%rax, 136(%rsp)
	movq	%rax, 24(%r9)
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$32:
	leaq	40(%rsp), %rsp
	movq	112(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	120(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	128(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	136(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$31:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 144(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 152(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 160(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 168(%rsp)
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$30:
	leaq	40(%rsp), %rsp
	movq	112(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	120(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	128(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	136(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$29:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 176(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 184(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 192(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 200(%rsp)
	movq	$3, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$28:
	leaq	40(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	184(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	192(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$27:
	leaq	32(%rsp), %rsp
	movq	$3, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$26:
	leaq	40(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	184(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	192(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$25:
	leaq	32(%rsp), %rsp
	movq	$2, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$24:
	leaq	40(%rsp), %rsp
	movq	144(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	152(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	160(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	168(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$23:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 208(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 216(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 224(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 232(%rsp)
	movq	$11, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$22:
	leaq	40(%rsp), %rsp
	movq	208(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	216(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	224(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	232(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$21:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 240(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 248(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 256(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 264(%rsp)
	movq	$22, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$20:
	leaq	40(%rsp), %rsp
	movq	240(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	248(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	256(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	264(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$19:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 272(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 280(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 288(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 296(%rsp)
	movq	$44, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$18:
	leaq	40(%rsp), %rsp
	movq	272(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	280(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	288(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	296(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$17:
	leaq	32(%rsp), %rsp
	movq	(%r9), %rdx
	movq	%rdx, 208(%rsp)
	movq	8(%r9), %rdx
	movq	%rdx, 216(%rsp)
	movq	16(%r9), %rdx
	movq	%rdx, 224(%rsp)
	movq	24(%r9), %rdx
	movq	%rdx, 232(%rsp)
	movq	$88, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$16:
	leaq	40(%rsp), %rsp
	movq	208(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	216(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	224(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	232(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$15:
	leaq	32(%rsp), %rsp
	movq	$44, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$14:
	leaq	40(%rsp), %rsp
	movq	272(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	280(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	288(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	296(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$13:
	leaq	32(%rsp), %rsp
	movq	$3, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$12:
	leaq	40(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	184(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	192(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$11:
	leaq	32(%rsp), %rsp
	movq	$23, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$10:
	leaq	40(%rsp), %rsp
	movq	240(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	248(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	256(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	264(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$9:
	leaq	32(%rsp), %rsp
	movq	$6, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$8:
	leaq	40(%rsp), %rsp
	movq	144(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	152(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	160(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	168(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_pub_decompress_x86$7:
	leaq	32(%rsp), %rsp
	movq	$2, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$6:
	leaq	40(%rsp), %rsp
	movq	(%r9), %rcx
	movq	8(%r9), %rdi
	movq	16(%r9), %r8
	movq	24(%r9), %rax
	movq	%rcx, %r10
	movq	%rdi, %rdx
	movq	%r8, %rsi
	movq	%rax, %r11
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbp, %r11
	cmovb	%r10, %rcx
	cmovb	%rdx, %rdi
	cmovb	%rsi, %r8
	cmovb	%r11, %rax
	movq	%rcx, 208(%rsp)
	movq	%rcx, (%r9)
	movq	%rdi, 216(%rsp)
	movq	%rdi, 8(%r9)
	movq	%r8, 224(%rsp)
	movq	%r8, 16(%r9)
	movq	%rax, 232(%rsp)
	movq	%rax, 24(%r9)
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_pub_decompress_x86$5:
	leaq	40(%rsp), %rsp
	movq	(%r9), %rax
	movq	112(%rsp), %rcx
	movq	8(%r9), %rdx
	movq	120(%rsp), %rsi
	movq	16(%r9), %rdi
	movq	128(%rsp), %r8
	movq	24(%r9), %r9
	movq	136(%rsp), %r10
	movq	%rax, %r11
	movq	%rdx, %rbp
	movq	%rdi, %r13
	movq	%r9, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %rax
	cmovb	%rbp, %rdx
	cmovb	%r13, %rdi
	cmovb	%r12, %r9
	movq	%rcx, %r11
	movq	%rsi, %rbp
	movq	%r8, %r13
	movq	%r10, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %rcx
	cmovb	%rbp, %rsi
	cmovb	%r13, %r8
	cmovb	%r12, %r10
	xorq	%rcx, %rax
	xorq	%rsi, %rdx
	orq 	%rdx, %rax
	xorq	%r8, %rdi
	orq 	%rdi, %rax
	xorq	%r10, %r9
	orq 	%r9, %rax
	movq	(%rsp), %rdi
	cmpq	$0, %rax
	jne 	.Lsfj_k1_pub_decompress_x86$3
	movq	208(%rsp), %rax
	movq	216(%rsp), %rcx
	movq	224(%rsp), %rdx
	movq	232(%rsp), %rsi
	movq	%rax, %r8
	xorq	8(%rsp), %r8
	andq	$1, %r8
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r11
	movq	$-1, %rbx
	subq	%rax, %r9
	sbbq	%rcx, %r10
	sbbq	%rdx, %r11
	sbbq	%rsi, %rbx
	testq	%r8, %r8
	cmovne	%r9, %rax
	cmovne	%r10, %rcx
	cmovne	%r11, %rdx
	cmovne	%rbx, %rsi
	movq	16(%rsp), %r8
	movq	%r8, (%rdi)
	movq	%rax, 32(%rdi)
	movq	24(%rsp), %r8
	movq	%r8, 8(%rdi)
	movq	%rcx, 40(%rdi)
	movq	32(%rsp), %rcx
	movq	%rcx, 16(%rdi)
	movq	%rdx, 48(%rdi)
	movq	40(%rsp), %rcx
	movq	%rcx, 24(%rdi)
	movq	%rsi, 56(%rdi)
	movq	$0, %rax
	jmp 	.Lsfj_k1_pub_decompress_x86$2
.Lsfj_k1_pub_decompress_x86$3:
	movq	$0, (%rdi)
	movq	$0, 8(%rdi)
	movq	$0, 16(%rdi)
	movq	$0, 24(%rdi)
	movq	$0, 32(%rdi)
	movq	$0, 40(%rdi)
	movq	$0, 48(%rdi)
	movq	$0, 56(%rdi)
	movq	$1, %rax
.Lsfj_k1_pub_decompress_x86$4:
	jmp 	.Lsfj_k1_pub_decompress_x86$2
.Lsfj_k1_pub_decompress_x86$1:
	movq	$0, (%rdi)
	movq	$0, 8(%rdi)
	movq	$0, 16(%rdi)
	movq	$0, 24(%rdi)
	movq	$0, 32(%rdi)
	movq	$0, 40(%rdi)
	movq	$0, 48(%rdi)
	movq	$0, 56(%rdi)
	movq	$1, %rax
.Lsfj_k1_pub_decompress_x86$2:
	movq	304(%rsp), %rbx
	movq	312(%rsp), %rbp
	movq	320(%rsp), %r12
	movq	328(%rsp), %r13
	movq	336(%rsp), %r14
	movq	344(%rsp), %r15
	movq	352(%rsp), %rsp
	ret
	.type	sfj_k1_verify_bip340_x86, %function
sfj_k1_verify_bip340_x86:
	movq	%rsp, %rax
	leaq	-328(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 272(%rsp)
	movq	%rbp, 280(%rsp)
	movq	%r12, 288(%rsp)
	movq	%r13, 296(%rsp)
	movq	%r14, 304(%rsp)
	movq	%r15, 312(%rsp)
	movq	%rax, 320(%rsp)
	movq	%r8, (%rsp)
	movq	(%rdi), %r9
	movq	%r9, 80(%rsp)
	movq	(%rsi), %r9
	movq	%r9, 48(%rsp)
	movq	(%rdx), %r9
	movq	%r9, 16(%rsp)
	movq	8(%rdi), %r9
	movq	%r9, 88(%rsp)
	movq	8(%rsi), %r9
	movq	%r9, 56(%rsp)
	movq	8(%rdx), %r9
	movq	%r9, 24(%rsp)
	movq	16(%rdi), %r9
	movq	%r9, 96(%rsp)
	movq	16(%rsi), %r9
	movq	%r9, 64(%rsp)
	movq	16(%rdx), %r9
	movq	%r9, 32(%rsp)
	movq	24(%rdi), %r9
	movq	%r9, 104(%rsp)
	movq	24(%rsi), %r9
	movq	%r9, 72(%rsp)
	movq	24(%rdx), %rdx
	movq	%rdx, 40(%rsp)
	movq	(%rcx), %rdx
	movq	%rdx, 112(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 120(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 128(%rsp)
	movq	24(%rcx), %rdx
	movq	%rdx, 136(%rsp)
	movq	32(%rcx), %rdx
	movq	%rdx, 144(%rsp)
	movq	40(%rcx), %rdx
	movq	%rdx, 152(%rsp)
	movq	48(%rcx), %rdx
	movq	%rdx, 160(%rsp)
	movq	56(%rcx), %rdx
	movq	%rdx, 168(%rsp)
	movq	$1, 8(%rsp)
	movq	$-4294968273, %rdx
	movq	$-1, %rcx
	movq	$-1, %rsi
	movq	$-1, %rax
	movq	48(%rsp), %r10
	movq	56(%rsp), %rdi
	movq	64(%rsp), %r8
	movq	72(%rsp), %r9
	subq	%rdx, %r10
	sbbq	%rcx, %rdi
	sbbq	%rsi, %r8
	sbbq	%rax, %r9
	movq	$0, %r11
	movq	$1, %rax
	cmovb	%rax, %r11
	cmpq	$0, %r11
	je  	.Lsfj_k1_verify_bip340_x86$1
	movq	$-4624529908474429119, %rdx
	movq	$-4994812053365940165, %r9
	movq	$-2, %rsi
	movq	$-1, %rax
	movq	16(%rsp), %rcx
	movq	24(%rsp), %rdi
	movq	32(%rsp), %r8
	movq	40(%rsp), %r10
	subq	%rdx, %rcx
	sbbq	%r9, %rdi
	sbbq	%rsi, %r8
	sbbq	%rax, %r10
	movq	$0, %r11
	movq	$1, %rax
	cmovb	%rax, %r11
	movq	144(%rsp), %r8
	andq	$1, %r8
	cmpq	$0, %r11
	je  	.Lsfj_k1_verify_bip340_x86$1
	cmpq	$0, %r8
	jne 	.Lsfj_k1_verify_bip340_x86$1
	leaq	112(%rsp), %rax
	leaq	-96(%rsp), %rsp
	call	.Lpub_point_is_valid_fn$1
.Lsfj_k1_verify_bip340_x86$16:
	leaq	96(%rsp), %rsp
	cmpq	$0, %rcx
	je  	.Lsfj_k1_verify_bip340_x86$1
	movq	80(%rsp), %rax
	movq	88(%rsp), %rcx
	movq	96(%rsp), %rdx
	movq	104(%rsp), %rsi
	movq	%rax, %r10
	movq	%rcx, %rdi
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	$4624529908474429119, %r11
	movq	$4994812053365940164, %rbx
	movq	$1, %r14
	xorl	%ebp, %ebp
	adcxq	%r11, %r10
	adcxq	%rbx, %rdi
	adcxq	%r14, %r8
	adcxq	%rbp, %r9
	cmovb	%r10, %rax
	cmovb	%rdi, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	movq	$0, %rdi
	movq	$0, %r8
	movq	$0, %r9
	movq	$0, %r10
	movq	$0, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	subq	%rax, %rdi
	sbbq	%rcx, %r8
	sbbq	%rdx, %r9
	sbbq	%rsi, %r10
	movq	$0, %rax
	cmovb	%rbx, %rax
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	movq	$0, %rdx
	cmovb	%r14, %rdx
	subq	%rax, %rdi
	sbbq	%rcx, %r8
	sbbq	%rdx, %r9
	sbbq	%r11, %r10
	movq	%rdi, %rax
	movq	%r8, %rdx
	movq	%r9, %rcx
	movq	%r10, %rsi
	movq	$4624529908474429119, %r11
	movq	$4994812053365940164, %rbx
	movq	$1, %r14
	xorl	%ebp, %ebp
	adcxq	%r11, %rax
	adcxq	%rbx, %rdx
	adcxq	%r14, %rcx
	adcxq	%rbp, %rsi
	cmovb	%rax, %rdi
	cmovb	%rdx, %r8
	cmovb	%rcx, %r9
	cmovb	%rsi, %r10
	movq	%rdi, 80(%rsp)
	movq	%r8, 88(%rsp)
	movq	%r9, 96(%rsp)
	movq	%r10, 104(%rsp)
	leaq	176(%rsp), %r11
	leaq	16(%rsp), %rdx
	leaq	80(%rsp), %rcx
	leaq	112(%rsp), %rax
	movq	(%rsp), %r8
	leaq	-2176(%rsp), %rsp
	call	.Lpub_verify_linear_comb_fn$1
.Lsfj_k1_verify_bip340_x86$15:
	leaq	2176(%rsp), %rsp
	cmpq	$0, %rax
	jne 	.Lsfj_k1_verify_bip340_x86$1
	movq	64(%r11), %rax
	movq	%rax, 80(%rsp)
	movq	72(%r11), %rdx
	movq	%rdx, 88(%rsp)
	movq	80(%r11), %rdi
	movq	%rdi, 96(%rsp)
	movq	88(%r11), %r9
	movq	%r9, 104(%rsp)
	movq	%rax, %rcx
	movq	%rdx, %r8
	movq	%rdi, %r10
	movq	%r9, %rsi
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rcx
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	adcxq	%rbp, %rsi
	cmovb	%rcx, %rax
	cmovb	%r8, %rdx
	cmovb	%r10, %rdi
	cmovb	%rsi, %r9
	orq 	%rdx, %rax
	orq 	%r9, %rdi
	orq 	%rdi, %rax
	cmpq	$0, %rax
	je  	.Lsfj_k1_verify_bip340_x86$1
	movq	80(%rsp), %rdx
	movq	%rdx, 16(%rsp)
	movq	88(%rsp), %rdx
	movq	%rdx, 24(%rsp)
	movq	96(%rsp), %rdx
	movq	%rdx, 32(%rsp)
	movq	104(%rsp), %rdx
	movq	%rdx, 40(%rsp)
	leaq	16(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_verify_bip340_x86$14:
	leaq	40(%rsp), %rsp
	leaq	48(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_verify_bip340_x86$13:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rax
	movq	(%r11), %rcx
	movq	24(%rsp), %rdx
	movq	8(%r11), %rsi
	movq	32(%rsp), %rdi
	movq	16(%r11), %r8
	movq	40(%rsp), %r9
	movq	24(%r11), %r10
	movq	%rax, %rbx
	movq	%rdx, %rbp
	movq	%rdi, %r13
	movq	%r9, %r12
	movq	$4294968273, %r14
	xorl	%r15d, %r15d
	adcxq	%r14, %rbx
	adcxq	%r15, %rbp
	adcxq	%r15, %r13
	adcxq	%r15, %r12
	cmovb	%rbx, %rax
	cmovb	%rbp, %rdx
	cmovb	%r13, %rdi
	cmovb	%r12, %r9
	movq	%rcx, %rbx
	movq	%rsi, %rbp
	movq	%r8, %r13
	movq	%r10, %r12
	movq	$4294968273, %r14
	xorl	%r15d, %r15d
	adcxq	%r14, %rbx
	adcxq	%r15, %rbp
	adcxq	%r15, %r13
	adcxq	%r15, %r12
	cmovb	%rbx, %rcx
	cmovb	%rbp, %rsi
	cmovb	%r13, %r8
	cmovb	%r12, %r10
	xorq	%rcx, %rax
	xorq	%rsi, %rdx
	orq 	%rdx, %rax
	xorq	%r8, %rdi
	orq 	%rdi, %rax
	xorq	%r10, %r9
	orq 	%r9, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_k1_verify_bip340_x86$1
	leaq	80(%rsp), %rsi
	leaq	48(%rsp), %r9
	movq	$0, %rdi
	leaq	-392(%rsp), %rsp
	call	.Lpub_modinv62_fn$1
.Lsfj_k1_verify_bip340_x86$12:
	leaq	392(%rsp), %rsp
	movq	48(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	56(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	64(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	72(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_verify_bip340_x86$11:
	leaq	40(%rsp), %rsp
	leaq	48(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_verify_bip340_x86$10:
	leaq	32(%rsp), %rsp
	movq	32(%r11), %rdx
	movq	%rdx, 16(%rsp)
	movq	40(%r11), %rdx
	movq	%rdx, 24(%rsp)
	movq	48(%r11), %rdx
	movq	%rdx, 32(%rsp)
	movq	56(%r11), %rdx
	movq	%rdx, 40(%rsp)
	leaq	16(%rsp), %r9
	leaq	80(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_verify_bip340_x86$9:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rax
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rdx
	movq	40(%rsp), %rsi
	movq	%rax, %r10
	movq	$4294968273, %r9
	xorl	%r8d, %r8d
	adcxq	%r9, %r10
	adcxq	%r8, %rcx
	adcxq	%r8, %rdx
	adcxq	%r8, %rsi
	cmovb	%r10, %rax
	andq	$1, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_k1_verify_bip340_x86$1
	movq	$0, 8(%rsp)
.Lsfj_k1_verify_bip340_x86$8:
.Lsfj_k1_verify_bip340_x86$7:
.Lsfj_k1_verify_bip340_x86$6:
.Lsfj_k1_verify_bip340_x86$5:
.Lsfj_k1_verify_bip340_x86$4:
.Lsfj_k1_verify_bip340_x86$3:
.Lsfj_k1_verify_bip340_x86$2:
.Lsfj_k1_verify_bip340_x86$1:
	movq	8(%rsp), %rax
	movq	272(%rsp), %rbx
	movq	280(%rsp), %rbp
	movq	288(%rsp), %r12
	movq	296(%rsp), %r13
	movq	304(%rsp), %r14
	movq	312(%rsp), %r15
	movq	320(%rsp), %rsp
	ret
	.type	sfj_k1_verify_ecdsa_x86, %function
sfj_k1_verify_ecdsa_x86:
	movq	%rsp, %rax
	leaq	-360(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 304(%rsp)
	movq	%rbp, 312(%rsp)
	movq	%r12, 320(%rsp)
	movq	%r13, 328(%rsp)
	movq	%r14, 336(%rsp)
	movq	%r15, 344(%rsp)
	movq	%rax, 352(%rsp)
	movq	%r8, (%rsp)
	movq	(%rdi), %r9
	movq	%r9, 80(%rsp)
	movq	(%rsi), %r9
	movq	%r9, 48(%rsp)
	movq	(%rdx), %r9
	movq	%r9, 16(%rsp)
	movq	8(%rdi), %r9
	movq	%r9, 88(%rsp)
	movq	8(%rsi), %r9
	movq	%r9, 56(%rsp)
	movq	8(%rdx), %r9
	movq	%r9, 24(%rsp)
	movq	16(%rdi), %r9
	movq	%r9, 96(%rsp)
	movq	16(%rsi), %r9
	movq	%r9, 64(%rsp)
	movq	16(%rdx), %r9
	movq	%r9, 32(%rsp)
	movq	24(%rdi), %r9
	movq	%r9, 104(%rsp)
	movq	24(%rsi), %r9
	movq	%r9, 72(%rsp)
	movq	24(%rdx), %rdx
	movq	%rdx, 40(%rsp)
	movq	(%rcx), %rdx
	movq	%rdx, 144(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 152(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 160(%rsp)
	movq	24(%rcx), %rdx
	movq	%rdx, 168(%rsp)
	movq	32(%rcx), %rdx
	movq	%rdx, 176(%rsp)
	movq	40(%rcx), %rdx
	movq	%rdx, 184(%rsp)
	movq	48(%rcx), %rdx
	movq	%rdx, 192(%rsp)
	movq	56(%rcx), %rdx
	movq	%rdx, 200(%rsp)
	movq	$1, 8(%rsp)
	movq	$-4624529908474429119, %rax
	movq	$-4994812053365940165, %rcx
	movq	$-2, %rdx
	movq	$-1, %rsi
	movq	48(%rsp), %rdi
	orq 	56(%rsp), %rdi
	orq 	64(%rsp), %rdi
	orq 	72(%rsp), %rdi
	movq	48(%rsp), %r10
	movq	56(%rsp), %r9
	movq	64(%rsp), %r8
	movq	72(%rsp), %r11
	subq	%rax, %r10
	sbbq	%rcx, %r9
	sbbq	%rdx, %r8
	sbbq	%rsi, %r11
	movq	$0, %r11
	movq	$1, %r8
	cmovb	%r8, %r11
	cmpq	$0, %rdi
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	cmpq	$0, %r11
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	movq	16(%rsp), %r10
	movq	24(%rsp), %rdi
	movq	32(%rsp), %r8
	movq	40(%rsp), %r9
	movq	%r10, %r11
	orq 	%rdi, %r11
	orq 	%r8, %r11
	orq 	%r9, %r11
	subq	%rax, %r10
	sbbq	%rcx, %rdi
	sbbq	%rdx, %r8
	sbbq	%rsi, %r9
	movq	$0, %rax
	movq	$1, %rcx
	cmovb	%rcx, %rax
	cmpq	$0, %r11
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	cmpq	$0, %rax
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	leaq	144(%rsp), %rax
	leaq	-96(%rsp), %rsp
	call	.Lpub_point_is_valid_fn$1
.Lsfj_k1_verify_ecdsa_x86$19:
	leaq	96(%rsp), %rsp
	cmpq	$0, %rcx
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	movq	80(%rsp), %rax
	movq	88(%rsp), %rcx
	movq	96(%rsp), %rdx
	movq	104(%rsp), %rsi
	movq	%rax, %r10
	movq	%rcx, %rdi
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	$4624529908474429119, %r11
	movq	$4994812053365940164, %rbx
	movq	$1, %r14
	xorl	%ebp, %ebp
	adcxq	%r11, %r10
	adcxq	%rbx, %rdi
	adcxq	%r14, %r8
	adcxq	%rbp, %r9
	cmovb	%r10, %rax
	cmovb	%rdi, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	movq	%rax, 80(%rsp)
	movq	%rcx, 88(%rsp)
	movq	%rdx, 96(%rsp)
	movq	%rsi, 104(%rsp)
	leaq	16(%rsp), %rsi
	leaq	112(%rsp), %r9
	movq	$1, %rdi
	leaq	-392(%rsp), %rsp
	call	.Lpub_modinv62_fn$1
.Lsfj_k1_verify_ecdsa_x86$18:
	leaq	392(%rsp), %rsp
	leaq	16(%rsp), %rbx
	leaq	80(%rsp), %rsi
	leaq	112(%rsp), %r9
	leaq	-32(%rsp), %rsp
	call	.Lfn_mul_pub_fn$1
.Lsfj_k1_verify_ecdsa_x86$17:
	leaq	32(%rsp), %rsp
	leaq	80(%rsp), %rbx
	leaq	48(%rsp), %rsi
	leaq	112(%rsp), %r9
	leaq	-32(%rsp), %rsp
	call	.Lfn_mul_pub_fn$1
.Lsfj_k1_verify_ecdsa_x86$16:
	leaq	32(%rsp), %rsp
	leaq	208(%rsp), %r11
	leaq	16(%rsp), %rdx
	leaq	80(%rsp), %rcx
	leaq	144(%rsp), %rax
	movq	(%rsp), %r8
	leaq	-2176(%rsp), %rsp
	call	.Lpub_verify_linear_comb_fn$1
.Lsfj_k1_verify_ecdsa_x86$15:
	leaq	2176(%rsp), %rsp
	cmpq	$0, %rax
	jne 	.Lsfj_k1_verify_ecdsa_x86$1
	movq	64(%r11), %rax
	movq	%rax, 80(%rsp)
	movq	72(%r11), %rdx
	movq	%rdx, 88(%rsp)
	movq	80(%r11), %rdi
	movq	%rdi, 96(%rsp)
	movq	88(%r11), %r9
	movq	%r9, 104(%rsp)
	movq	%rax, %rcx
	movq	%rdx, %r8
	movq	%rdi, %r10
	movq	%r9, %rsi
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rcx
	adcxq	%rbp, %r8
	adcxq	%rbp, %r10
	adcxq	%rbp, %rsi
	cmovb	%rcx, %rax
	cmovb	%r8, %rdx
	cmovb	%r10, %rdi
	cmovb	%rsi, %r9
	orq 	%rdx, %rax
	orq 	%r9, %rdi
	orq 	%rdi, %rax
	cmpq	$0, %rax
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	leaq	80(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_k1_verify_ecdsa_x86$14:
	leaq	40(%rsp), %rsp
	movq	80(%rsp), %rax
	movq	%rax, 16(%rsp)
	movq	88(%rsp), %rax
	movq	%rax, 24(%rsp)
	movq	96(%rsp), %rax
	movq	%rax, 32(%rsp)
	movq	104(%rsp), %rax
	movq	%rax, 40(%rsp)
	leaq	16(%rsp), %r9
	leaq	48(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_verify_ecdsa_x86$13:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rax
	movq	(%r11), %rcx
	movq	24(%rsp), %rdx
	movq	8(%r11), %rsi
	movq	32(%rsp), %rdi
	movq	16(%r11), %r8
	movq	40(%rsp), %r9
	movq	24(%r11), %r10
	movq	%rax, %rbx
	movq	%rdx, %rbp
	movq	%rdi, %r13
	movq	%r9, %r12
	movq	$4294968273, %r14
	xorl	%r15d, %r15d
	adcxq	%r14, %rbx
	adcxq	%r15, %rbp
	adcxq	%r15, %r13
	adcxq	%r15, %r12
	cmovb	%rbx, %rax
	cmovb	%rbp, %rdx
	cmovb	%r13, %rdi
	cmovb	%r12, %r9
	movq	%rcx, %rbx
	movq	%rsi, %rbp
	movq	%r8, %r13
	movq	%r10, %r12
	movq	$4294968273, %r14
	xorl	%r15d, %r15d
	adcxq	%r14, %rbx
	adcxq	%r15, %rbp
	adcxq	%r15, %r13
	adcxq	%r15, %r12
	cmovb	%rbx, %rcx
	cmovb	%rbp, %rsi
	cmovb	%r13, %r8
	cmovb	%r12, %r10
	xorq	%rcx, %rax
	xorq	%rsi, %rdx
	orq 	%rdx, %rax
	xorq	%r8, %rdi
	orq 	%rdi, %rax
	xorq	%r10, %r9
	orq 	%r9, %rax
	cmpq	$0, %rax
	je  	.Lsfj_k1_verify_ecdsa_x86$8
	movq	$4624529904179460846, %rax
	movq	$4994812053365940164, %rcx
	movq	$1, %rdx
	movq	$0, %rsi
	movq	48(%rsp), %r10
	movq	56(%rsp), %rdi
	movq	64(%rsp), %r8
	movq	72(%rsp), %r9
	subq	%rax, %r10
	sbbq	%rcx, %rdi
	sbbq	%rdx, %r8
	sbbq	%rsi, %r9
	movq	$0, %rax
	movq	$1, %rcx
	cmovb	%rcx, %rax
	cmpq	$0, %rax
	je  	.Lsfj_k1_verify_ecdsa_x86$1
	movq	$-4624529908474429119, %rax
	movq	$-4994812053365940165, %rcx
	movq	$-2, %rdx
	movq	$-1, %rsi
	movq	48(%rsp), %r10
	movq	56(%rsp), %rdi
	movq	64(%rsp), %r8
	movq	72(%rsp), %r9
	xorl	%ebx, %ebx
	adcxq	%rax, %r10
	adcxq	%rcx, %rdi
	adcxq	%rdx, %r8
	adcxq	%rsi, %r9
	movq	%r10, 48(%rsp)
	movq	80(%rsp), %rax
	movq	%rax, 16(%rsp)
	movq	%rdi, 56(%rsp)
	movq	88(%rsp), %rax
	movq	%rax, 24(%rsp)
	movq	%r8, 64(%rsp)
	movq	96(%rsp), %rax
	movq	%rax, 32(%rsp)
	movq	%r9, 72(%rsp)
	movq	104(%rsp), %rax
	movq	%rax, 40(%rsp)
	leaq	16(%rsp), %r9
	leaq	48(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lsfj_k1_verify_ecdsa_x86$12:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rax
	movq	(%r11), %rcx
	movq	24(%rsp), %rdx
	movq	8(%r11), %rsi
	movq	32(%rsp), %rdi
	movq	16(%r11), %r8
	movq	40(%rsp), %r9
	movq	24(%r11), %r10
	movq	%rax, %r11
	movq	%rdx, %rbp
	movq	%rdi, %r13
	movq	%r9, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %rax
	cmovb	%rbp, %rdx
	cmovb	%r13, %rdi
	cmovb	%r12, %r9
	movq	%rcx, %r11
	movq	%rsi, %rbp
	movq	%r8, %r13
	movq	%r10, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %rcx
	cmovb	%rbp, %rsi
	cmovb	%r13, %r8
	cmovb	%r12, %r10
	xorq	%rcx, %rax
	xorq	%rsi, %rdx
	orq 	%rdx, %rax
	xorq	%r8, %rdi
	orq 	%rdi, %rax
	xorq	%r10, %r9
	orq 	%r9, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_k1_verify_ecdsa_x86$1
	movq	$0, 8(%rsp)
.Lsfj_k1_verify_ecdsa_x86$11:
.Lsfj_k1_verify_ecdsa_x86$10:
	jmp 	.Lsfj_k1_verify_ecdsa_x86$1
.Lsfj_k1_verify_ecdsa_x86$8:
	movq	$0, 8(%rsp)
.Lsfj_k1_verify_ecdsa_x86$9:
.Lsfj_k1_verify_ecdsa_x86$7:
.Lsfj_k1_verify_ecdsa_x86$6:
.Lsfj_k1_verify_ecdsa_x86$5:
.Lsfj_k1_verify_ecdsa_x86$4:
.Lsfj_k1_verify_ecdsa_x86$3:
.Lsfj_k1_verify_ecdsa_x86$2:
.Lsfj_k1_verify_ecdsa_x86$1:
	movq	8(%rsp), %rax
	movq	304(%rsp), %rbx
	movq	312(%rsp), %rbp
	movq	320(%rsp), %r12
	movq	328(%rsp), %r13
	movq	336(%rsp), %r14
	movq	344(%rsp), %r15
	movq	352(%rsp), %rsp
	ret
.Lpub_verify_linear_comb_fn$1:
	movq	%r8, 8(%rsp)
	movq	(%rcx), %r9
	movq	%r9, 88(%rsp)
	movq	8(%rcx), %r9
	movq	%r9, 96(%rsp)
	movq	16(%rcx), %r9
	movq	%r9, 104(%rsp)
	movq	24(%rcx), %rcx
	movq	%rcx, 112(%rsp)
	movq	(%rax), %rcx
	movq	%rcx, 200(%rsp)
	movq	8(%rax), %rcx
	movq	%rcx, 208(%rsp)
	movq	16(%rax), %rcx
	movq	%rcx, 216(%rsp)
	movq	24(%rax), %rcx
	movq	%rcx, 224(%rsp)
	movq	32(%rax), %rcx
	movq	%rcx, 232(%rsp)
	movq	40(%rax), %rcx
	movq	%rcx, 240(%rsp)
	movq	48(%rax), %rcx
	movq	%rcx, 248(%rsp)
	movq	56(%rax), %rax
	movq	%rax, 256(%rsp)
	leaq	152(%rsp), %rcx
	leaq	-168(%rsp), %rsp
	call	.Lpub_glv_split_fn$1
.Lpub_verify_linear_comb_fn$60:
	leaq	168(%rsp), %rsp
	movq	(%rcx), %rax
	movq	%rax, 16(%rsp)
	movq	24(%rcx), %rax
	movq	%rax, 24(%rsp)
	movq	8(%rcx), %rbx
	movq	16(%rcx), %rbp
	movq	$8192, %rax
	leaq	1128(%rsp), %rdx
	call	.Lpub_wnaf_encode_128$1
.Lpub_verify_linear_comb_fn$59:
	movq	%rdi, 32(%rsp)
	movq	32(%rcx), %rbx
	movq	40(%rcx), %rbp
	movq	$8192, %rax
	leaq	1392(%rsp), %rdx
	call	.Lpub_wnaf_encode_128$1
.Lpub_verify_linear_comb_fn$58:
	movq	%rdi, 40(%rsp)
	leaq	152(%rsp), %rcx
	leaq	88(%rsp), %rdx
	leaq	-168(%rsp), %rsp
	call	.Lpub_glv_split_fn$1
.Lpub_verify_linear_comb_fn$57:
	leaq	168(%rsp), %rsp
	movq	(%rcx), %rax
	movq	%rax, 48(%rsp)
	movq	24(%rcx), %rax
	movq	%rax, 56(%rsp)
	movq	8(%rcx), %rbx
	movq	16(%rcx), %rbp
	movq	$32, %rax
	leaq	1656(%rsp), %rdx
	call	.Lpub_wnaf_encode_128$1
.Lpub_verify_linear_comb_fn$56:
	movq	%rdi, 64(%rsp)
	movq	32(%rcx), %rbx
	movq	40(%rcx), %rbp
	movq	$32, %rax
	leaq	1920(%rsp), %rdx
	call	.Lpub_wnaf_encode_128$1
.Lpub_verify_linear_comb_fn$55:
	movq	%rdi, 72(%rsp)
	movq	32(%rsp), %rax
	movq	40(%rsp), %rdi
	cmpq	%rax, %rdi
	jbe 	.Lpub_verify_linear_comb_fn$54
	movq	%rdi, %rax
.Lpub_verify_linear_comb_fn$54:
	movq	64(%rsp), %rdi
	cmpq	%rax, %rdi
	jbe 	.Lpub_verify_linear_comb_fn$53
	movq	%rdi, %rax
.Lpub_verify_linear_comb_fn$53:
	movq	72(%rsp), %rdi
	cmpq	%rax, %rdi
	jbe 	.Lpub_verify_linear_comb_fn$52
	movq	%rdi, %rax
.Lpub_verify_linear_comb_fn$52:
	movq	%rax, 80(%rsp)
	movw	$0, %cx
	movq	32(%rsp), %rdi
	jmp 	.Lpub_verify_linear_comb_fn$50
.Lpub_verify_linear_comb_fn$51:
	movw	%cx, 1128(%rsp,%rdi,2)
	incq	%rdi
.Lpub_verify_linear_comb_fn$50:
	cmpq	%rax, %rdi
	jb  	.Lpub_verify_linear_comb_fn$51
	movq	40(%rsp), %rdi
	jmp 	.Lpub_verify_linear_comb_fn$48
.Lpub_verify_linear_comb_fn$49:
	movw	%cx, 1392(%rsp,%rdi,2)
	incq	%rdi
.Lpub_verify_linear_comb_fn$48:
	cmpq	%rax, %rdi
	jb  	.Lpub_verify_linear_comb_fn$49
	movq	64(%rsp), %rdi
	jmp 	.Lpub_verify_linear_comb_fn$46
.Lpub_verify_linear_comb_fn$47:
	movw	%cx, 1656(%rsp,%rdi,2)
	incq	%rdi
.Lpub_verify_linear_comb_fn$46:
	cmpq	%rax, %rdi
	jb  	.Lpub_verify_linear_comb_fn$47
	movq	72(%rsp), %rdi
	jmp 	.Lpub_verify_linear_comb_fn$44
.Lpub_verify_linear_comb_fn$45:
	movw	%cx, 1920(%rsp,%rdi,2)
	incq	%rdi
.Lpub_verify_linear_comb_fn$44:
	cmpq	%rax, %rdi
	jb  	.Lpub_verify_linear_comb_fn$45
	movq	$1, 88(%rsp)
	movq	$0, 96(%rsp)
	movq	$0, 104(%rsp)
	movq	$0, 112(%rsp)
	movq	$0, (%r11)
	movq	$0, 8(%r11)
	movq	$0, 16(%r11)
	movq	$0, 24(%r11)
	movq	$1, 32(%r11)
	movq	$0, 40(%r11)
	movq	$0, 48(%r11)
	movq	$0, 56(%r11)
	movq	$0, 64(%r11)
	movq	$0, 72(%r11)
	movq	$0, 80(%r11)
	movq	$0, 88(%r11)
	movq	$1, %rcx
	movq	%rcx, 40(%rsp)
	cmpq	$0, %rax
	jbe 	.Lpub_verify_linear_comb_fn$2
	movq	64(%rsp), %rdi
	orq 	72(%rsp), %rdi
	cmpq	$0, %rdi
	je  	.Lpub_verify_linear_comb_fn$3
	leaq	584(%rsp), %rax
	leaq	200(%rsp), %rcx
	leaq	-744(%rsp), %rsp
	call	.Lpub_build_q_globalz_8$1
.Lpub_verify_linear_comb_fn$43:
	leaq	744(%rsp), %rsp
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$2
	movq	1096(%rsp), %rax
	movq	%rax, 88(%rsp)
	movq	1104(%rsp), %rax
	movq	%rax, 96(%rsp)
	movq	1112(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	1120(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	72(%rsp), %rdi
	cmpq	$0, %rdi
	je  	.Lpub_verify_linear_comb_fn$41
	movq	$-4523465429756870162, %rax
	movq	%rax, 120(%rsp)
	movq	$-7138124642204153451, %rax
	movq	%rax, 128(%rsp)
	movq	$7954561588662645993, %rax
	movq	%rax, 136(%rsp)
	movq	$8856726876819556112, %rax
	movq	%rax, 144(%rsp)
	movq	$0, %rcx
	movq	%rcx, 72(%rsp)
.Lpub_verify_linear_comb_fn$42:
	movq	72(%rsp), %rcx
	movq	584(%rsp,%rcx,8), %rax
	movq	592(%rsp,%rcx,8), %rdx
	movq	600(%rsp,%rcx,8), %r10
	movq	608(%rsp,%rcx,8), %r13
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	120(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	128(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	136(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	144(%rsp), %rbp
	movq	%rax, %rdx
	mulxq	%rbp, %rdx, %rax
	adcxq	%rdx, %r8
	adcxq	%rbx, %rax
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r9
	movq	128(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r8
	movq	136(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	144(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %rcx, %rdx
	adcxq	%rcx, %rax
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r8
	movq	128(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	136(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rcx
	movq	144(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rcx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	128(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rcx
	movq	136(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rcx
	adoxq	%rdx, %r10
	movq	144(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %rdx, %r15
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%rcx, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %rax, %rdx
	adcxq	%rax, %r8
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%r12, %rax
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	xorl	%r10d, %r10d
	adcxq	%rax, %rsi
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	adcxq	%r10, %r8
	movq	$0, %rax
	cmovb	%rcx, %rax
	addq	%rax, %rsi
	adcq	%r10, %rdi
	movq	72(%rsp), %rcx
	movq	%rsi, 328(%rsp,%rcx,8)
	movq	%rdi, 336(%rsp,%rcx,8)
	movq	%r9, 344(%rsp,%rcx,8)
	movq	%r8, 352(%rsp,%rcx,8)
	addq	$4, %rcx
	movq	%rcx, 72(%rsp)
	cmpq	$32, %rcx
	jb  	.Lpub_verify_linear_comb_fn$42
.Lpub_verify_linear_comb_fn$41:
	movq	80(%rsp), %rax
	decq	%rax
	movq	%rax, 80(%rsp)
.Lpub_verify_linear_comb_fn$21:
	movq	80(%rsp), %rax
	movswq	1128(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$38
	movq	16(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$40
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$40:
	decq	%rcx
	shrq	$1, %rcx
	shlq	$6, %rcx
	movq	8(%rsp), %rdx
	addq	%rcx, %rdx
	movq	(%rdx), %rcx
	movq	%rcx, 200(%rsp)
	movq	8(%rdx), %rdi
	movq	%rdi, 208(%rsp)
	movq	16(%rdx), %rdi
	movq	%rdi, 216(%rsp)
	movq	24(%rdx), %rsi
	movq	%rsi, 224(%rsp)
	movq	32(%rdx), %rcx
	movq	40(%rdx), %rdi
	movq	48(%rdx), %r8
	movq	56(%rdx), %rsi
	movq	$-4294968273, %rdx
	movq	$-1, %r10
	movq	$-1, %r9
	movq	$-1, %rbx
	subq	%rcx, %rdx
	sbbq	%rdi, %r10
	sbbq	%r8, %r9
	sbbq	%rsi, %rbx
	testq	%rax, %rax
	cmovne	%rdx, %rcx
	cmovne	%r10, %rdi
	cmovne	%r9, %r8
	cmovne	%rbx, %rsi
	movq	%rcx, 232(%rsp)
	movq	%rdi, 240(%rsp)
	movq	%r8, 248(%rsp)
	movq	%rsi, 256(%rsp)
	leaq	200(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	orq 	$2, %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$39:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$38:
	movq	80(%rsp), %rax
	movswq	1392(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$35
	movq	24(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$37
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$37:
	decq	%rcx
	shrq	$1, %rcx
	movq	%rcx, %rdx
	shlq	$5, %rdx
	addq	$131072, %rdx
	addq	8(%rsp), %rdx
	movq	(%rdx), %rsi
	movq	%rsi, 200(%rsp)
	movq	8(%rdx), %rsi
	movq	%rsi, 208(%rsp)
	movq	16(%rdx), %rsi
	movq	%rsi, 216(%rsp)
	movq	24(%rdx), %rdx
	movq	%rdx, 224(%rsp)
	shlq	$6, %rcx
	addq	8(%rsp), %rcx
	movq	32(%rcx), %rsi
	movq	40(%rcx), %rdx
	movq	48(%rcx), %rdi
	movq	56(%rcx), %rcx
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r8
	movq	$-1, %rbx
	subq	%rsi, %r9
	sbbq	%rdx, %r10
	sbbq	%rdi, %r8
	sbbq	%rcx, %rbx
	testq	%rax, %rax
	cmovne	%r9, %rsi
	cmovne	%r10, %rdx
	cmovne	%r8, %rdi
	cmovne	%rbx, %rcx
	movq	%rsi, 232(%rsp)
	movq	%rdx, 240(%rsp)
	movq	%rdi, 248(%rsp)
	movq	%rcx, 256(%rsp)
	leaq	200(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	orq 	$2, %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$36:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$35:
	movq	80(%rsp), %rax
	movswq	1656(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$32
	movq	48(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$34
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$34:
	movq	%rcx, %rdi
	decq	%rdi
	shrq	$1, %rdi
	shlq	$2, %rdi
	movq	584(%rsp,%rdi,8), %rcx
	movq	%rcx, 200(%rsp)
	movq	592(%rsp,%rdi,8), %rcx
	movq	%rcx, 208(%rsp)
	movq	600(%rsp,%rdi,8), %rcx
	movq	%rcx, 216(%rsp)
	movq	608(%rsp,%rdi,8), %rcx
	movq	%rcx, 224(%rsp)
	movq	840(%rsp,%rdi,8), %rcx
	movq	848(%rsp,%rdi,8), %rdx
	movq	856(%rsp,%rdi,8), %rsi
	movq	864(%rsp,%rdi,8), %rdi
	movq	%rcx, %r10
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	%rdi, %r12
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r10
	adcxq	%rbp, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r12
	cmovb	%r10, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	cmovb	%r12, %rdi
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r8
	movq	$-1, %rbx
	subq	%rcx, %r9
	sbbq	%rdx, %r10
	sbbq	%rsi, %r8
	sbbq	%rdi, %rbx
	testq	%rax, %rax
	cmovne	%r9, %rcx
	cmovne	%r10, %rdx
	cmovne	%r8, %rsi
	cmovne	%rbx, %rdi
	movq	%rcx, %rax
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	%rdi, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rax
	adcxq	%rbp, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rax, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	cmovb	%r10, %rdi
	movq	%rcx, 232(%rsp)
	movq	%rdx, 240(%rsp)
	movq	%rsi, 248(%rsp)
	movq	%rdi, 256(%rsp)
	leaq	200(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$33:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$32:
	movq	80(%rsp), %rax
	movswq	1920(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$29
	movq	56(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$31
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$31:
	movq	%rcx, %rdi
	decq	%rdi
	shrq	$1, %rdi
	shlq	$2, %rdi
	movq	328(%rsp,%rdi,8), %rcx
	movq	%rcx, 200(%rsp)
	movq	336(%rsp,%rdi,8), %rcx
	movq	%rcx, 208(%rsp)
	movq	344(%rsp,%rdi,8), %rcx
	movq	%rcx, 216(%rsp)
	movq	352(%rsp,%rdi,8), %rcx
	movq	%rcx, 224(%rsp)
	movq	840(%rsp,%rdi,8), %rcx
	movq	848(%rsp,%rdi,8), %rdx
	movq	856(%rsp,%rdi,8), %rsi
	movq	864(%rsp,%rdi,8), %rdi
	movq	%rcx, %r10
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	%rdi, %r12
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r10
	adcxq	%rbp, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r12
	cmovb	%r10, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	cmovb	%r12, %rdi
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r8
	movq	$-1, %rbx
	subq	%rcx, %r9
	sbbq	%rdx, %r10
	sbbq	%rsi, %r8
	sbbq	%rdi, %rbx
	testq	%rax, %rax
	cmovne	%r9, %rcx
	cmovne	%r10, %rdx
	cmovne	%r8, %rsi
	cmovne	%rbx, %rdi
	movq	%rcx, %rax
	movq	%rdx, %r8
	movq	%rsi, %r9
	movq	%rdi, %r10
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %rax
	adcxq	%rbp, %r8
	adcxq	%rbp, %r9
	adcxq	%rbp, %r10
	cmovb	%rax, %rcx
	cmovb	%r8, %rdx
	cmovb	%r9, %rsi
	cmovb	%r10, %rdi
	movq	%rcx, 232(%rsp)
	movq	%rdx, 240(%rsp)
	movq	%rsi, 248(%rsp)
	movq	%rdi, 256(%rsp)
	leaq	200(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$30:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$29:
	movq	80(%rsp), %rax
	cmpq	$0, %rax
	jnbe	.Lpub_verify_linear_comb_fn$22
	movq	$0, %rax
	jmp 	.Lpub_verify_linear_comb_fn$23
.Lpub_verify_linear_comb_fn$22:
	movq	$0, %rcx
.Lpub_verify_linear_comb_fn$26:
	decq	%rax
	incq	%rcx
	movswq	1128(%rsp,%rax,2), %rdx
	movswq	1392(%rsp,%rax,2), %rdi
	orq 	%rdi, %rdx
	movswq	1656(%rsp,%rax,2), %rdi
	orq 	%rdi, %rdx
	movswq	1920(%rsp,%rax,2), %rdi
	orq 	%rdi, %rdx
	cmpq	$0, %rdx
	je  	.Lpub_verify_linear_comb_fn$27
	movq	$0, %rdi
	jmp 	.Lpub_verify_linear_comb_fn$28
.Lpub_verify_linear_comb_fn$27:
	movq	%rax, %rdi
.Lpub_verify_linear_comb_fn$28:
	cmpq	$0, %rdi
	jnbe	.Lpub_verify_linear_comb_fn$26
	movq	%rax, 80(%rsp)
	movq	40(%rsp), %rax
	cmpq	$0, %rax
	jne 	.Lpub_verify_linear_comb_fn$24
	leaq	-232(%rsp), %rsp
	call	.Lpub_jac_dbl_n$1
.Lpub_verify_linear_comb_fn$25:
	leaq	232(%rsp), %rsp
.Lpub_verify_linear_comb_fn$24:
	movq	$1, %rax
.Lpub_verify_linear_comb_fn$23:
	cmpq	$0, %rax
	jne 	.Lpub_verify_linear_comb_fn$21
	movq	40(%rsp), %rax
	cmpq	$0, %rax
	jne 	.Lpub_verify_linear_comb_fn$2
	movq	64(%r11), %rax
	movq	72(%r11), %rcx
	movq	80(%r11), %r10
	movq	88(%r11), %r13
	xorl	%ebx, %ebx
	movq	88(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	96(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	104(%rsp), %r9
	movq	%rax, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r8
	movq	112(%rsp), %rbp
	movq	%rax, %rdx
	mulxq	%rbp, %rdx, %rax
	adcxq	%rdx, %r9
	adcxq	%rbx, %rax
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r8
	movq	96(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %r9
	movq	104(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rax
	movq	112(%rsp), %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %rcx, %rdx
	adcxq	%rcx, %rax
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %r9
	movq	96(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rax
	movq	104(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rcx
	movq	112(%rsp), %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %rcx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rax
	movq	96(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rcx
	movq	104(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %rcx
	adoxq	%rdx, %r10
	movq	112(%rsp), %rbp
	movq	%r13, %rdx
	mulxq	%rbp, %rdx, %r15
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%rcx, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%rbp, %rax, %rdx
	adcxq	%rax, %r9
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%r12, %rax
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	xorl	%r10d, %r10d
	adcxq	%rax, %rsi
	adcxq	%rdx, %rdi
	adcxq	%r10, %r8
	adcxq	%r10, %r9
	movq	$0, %rax
	cmovb	%rcx, %rax
	addq	%rax, %rsi
	adcq	%r10, %rdi
	movq	%rsi, 64(%r11)
	movq	%rdi, 72(%r11)
	movq	%r8, 80(%r11)
	movq	%r9, 88(%r11)
.Lpub_verify_linear_comb_fn$20:
.Lpub_verify_linear_comb_fn$19:
	jmp 	.Lpub_verify_linear_comb_fn$2
.Lpub_verify_linear_comb_fn$3:
	decq	%rax
	movq	%rax, 64(%rsp)
.Lpub_verify_linear_comb_fn$5:
	movq	64(%rsp), %rax
	movswq	1128(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$16
	movq	16(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$18
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$18:
	decq	%rcx
	shrq	$1, %rcx
	shlq	$6, %rcx
	movq	8(%rsp), %rdx
	addq	%rcx, %rdx
	movq	(%rdx), %rcx
	movq	%rcx, 264(%rsp)
	movq	8(%rdx), %rcx
	movq	%rcx, 272(%rsp)
	movq	16(%rdx), %rcx
	movq	%rcx, 280(%rsp)
	movq	24(%rdx), %rcx
	movq	%rcx, 288(%rsp)
	movq	32(%rdx), %rcx
	movq	40(%rdx), %rsi
	movq	48(%rdx), %rdi
	movq	56(%rdx), %rdx
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r8
	movq	$-1, %rbx
	subq	%rcx, %r9
	sbbq	%rsi, %r10
	sbbq	%rdi, %r8
	sbbq	%rdx, %rbx
	testq	%rax, %rax
	cmovne	%r9, %rcx
	cmovne	%r10, %rsi
	cmovne	%r8, %rdi
	cmovne	%rbx, %rdx
	movq	%rcx, 296(%rsp)
	movq	%rsi, 304(%rsp)
	movq	%rdi, 312(%rsp)
	movq	%rdx, 320(%rsp)
	leaq	264(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$17:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$16:
	movq	64(%rsp), %rax
	movswq	1392(%rsp,%rax,2), %rcx
	cmpq	$0, %rcx
	je  	.Lpub_verify_linear_comb_fn$13
	movq	24(%rsp), %rax
	cmpq	$0, %rcx
	jnl 	.Lpub_verify_linear_comb_fn$15
	xorq	$1, %rax
	negq	%rcx
.Lpub_verify_linear_comb_fn$15:
	decq	%rcx
	shrq	$1, %rcx
	movq	%rcx, %rdx
	shlq	$5, %rdx
	addq	$131072, %rdx
	addq	8(%rsp), %rdx
	movq	(%rdx), %rsi
	movq	%rsi, 264(%rsp)
	movq	8(%rdx), %rsi
	movq	%rsi, 272(%rsp)
	movq	16(%rdx), %rsi
	movq	%rsi, 280(%rsp)
	movq	24(%rdx), %rdx
	movq	%rdx, 288(%rsp)
	shlq	$6, %rcx
	addq	8(%rsp), %rcx
	movq	32(%rcx), %rsi
	movq	40(%rcx), %rdx
	movq	48(%rcx), %rdi
	movq	56(%rcx), %rcx
	movq	$-4294968273, %r9
	movq	$-1, %r10
	movq	$-1, %r8
	movq	$-1, %rbx
	subq	%rsi, %r9
	sbbq	%rdx, %r10
	sbbq	%rdi, %r8
	sbbq	%rcx, %rbx
	testq	%rax, %rax
	cmovne	%r9, %rsi
	cmovne	%r10, %rdx
	cmovne	%r8, %rdi
	cmovne	%rbx, %rcx
	movq	%rsi, 296(%rsp)
	movq	%rdx, 304(%rsp)
	movq	%rdi, 312(%rsp)
	movq	%rcx, 320(%rsp)
	leaq	264(%rsp), %r10
	leaq	88(%rsp), %rax
	movq	40(%rsp), %rcx
	leaq	-224(%rsp), %rsp
	call	.Lpub_jac_add_mixed$1
.Lpub_verify_linear_comb_fn$14:
	leaq	224(%rsp), %rsp
	movq	%rax, 40(%rsp)
.Lpub_verify_linear_comb_fn$13:
	movq	64(%rsp), %rax
	cmpq	$0, %rax
	jnbe	.Lpub_verify_linear_comb_fn$6
	movq	$0, %rax
	jmp 	.Lpub_verify_linear_comb_fn$7
.Lpub_verify_linear_comb_fn$6:
	movq	$0, %rcx
.Lpub_verify_linear_comb_fn$10:
	decq	%rax
	incq	%rcx
	movswq	1128(%rsp,%rax,2), %rdx
	movswq	1392(%rsp,%rax,2), %rdi
	orq 	%rdi, %rdx
	cmpq	$0, %rdx
	je  	.Lpub_verify_linear_comb_fn$11
	movq	$0, %rdi
	jmp 	.Lpub_verify_linear_comb_fn$12
.Lpub_verify_linear_comb_fn$11:
	movq	%rax, %rdi
.Lpub_verify_linear_comb_fn$12:
	cmpq	$0, %rdi
	jnbe	.Lpub_verify_linear_comb_fn$10
	movq	%rax, 64(%rsp)
	movq	40(%rsp), %rax
	cmpq	$0, %rax
	jne 	.Lpub_verify_linear_comb_fn$8
	leaq	-232(%rsp), %rsp
	call	.Lpub_jac_dbl_n$1
.Lpub_verify_linear_comb_fn$9:
	leaq	232(%rsp), %rsp
.Lpub_verify_linear_comb_fn$8:
	movq	$1, %rax
.Lpub_verify_linear_comb_fn$7:
	cmpq	$0, %rax
	jne 	.Lpub_verify_linear_comb_fn$5
.Lpub_verify_linear_comb_fn$4:
.Lpub_verify_linear_comb_fn$2:
	movq	40(%rsp), %rax
	ret
.Lpub_point_is_valid_fn$1:
	movq	$-4294968273, %rcx
	movq	$-1, %rdx
	movq	$-1, %rsi
	movq	$-1, %r10
	movq	(%rax), %rdi
	movq	%rdi, 8(%rsp)
	movq	8(%rax), %r9
	movq	%r9, 16(%rsp)
	movq	16(%rax), %r8
	movq	%r8, 24(%rsp)
	movq	24(%rax), %r11
	movq	%r11, 32(%rsp)
	subq	%rcx, %rdi
	sbbq	%rdx, %r9
	sbbq	%rsi, %r8
	sbbq	%r10, %r11
	movq	$0, %r11
	movq	$1, %rdi
	cmovb	%rdi, %r11
	movq	32(%rax), %rdi
	movq	%rdi, 40(%rsp)
	movq	40(%rax), %r9
	movq	%r9, 48(%rsp)
	movq	48(%rax), %r8
	movq	%r8, 56(%rsp)
	movq	56(%rax), %rax
	movq	%rax, 64(%rsp)
	subq	%rcx, %rdi
	sbbq	%rdx, %r9
	sbbq	%rsi, %r8
	sbbq	%r10, %rax
	movq	$0, %rax
	movq	$1, %rcx
	cmovb	%rcx, %rax
	movq	%r11, %rcx
	andq	%rax, %rcx
	cmpq	$0, %rcx
	je  	.Lpub_point_is_valid_fn$2
	leaq	40(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_point_is_valid_fn$7:
	leaq	40(%rsp), %rsp
	movq	8(%rsp), %rax
	movq	%rax, 72(%rsp)
	movq	16(%rsp), %rax
	movq	%rax, 80(%rsp)
	movq	24(%rsp), %rax
	movq	%rax, 88(%rsp)
	movq	32(%rsp), %rax
	movq	%rax, 96(%rsp)
	leaq	72(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_point_is_valid_fn$6:
	leaq	40(%rsp), %rsp
	leaq	8(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_point_is_valid_fn$5:
	leaq	32(%rsp), %rsp
	movq	72(%rsp), %r10
	movq	40(%rsp), %rcx
	movq	80(%rsp), %rdi
	movq	48(%rsp), %rdx
	movq	88(%rsp), %r8
	movq	56(%rsp), %rsi
	movq	96(%rsp), %r9
	movq	64(%rsp), %rax
	movq	$7, %rbx
	movq	$0, %rbp
	movq	$0, %r12
	movq	$0, %r13
	movq	$4294968273, %r11
	xorl	%r14d, %r14d
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdi
	adcxq	%r12, %r8
	adcxq	%r13, %r9
	movq	$0, %rbx
	cmovb	%r11, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r8
	adcxq	%rbp, %r9
	movq	$0, %rbx
	cmovb	%r11, %rbx
	addq	%rbx, %r10
	movq	%r10, %r11
	movq	%rdi, %rbp
	movq	%r8, %r13
	movq	%r9, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %r10
	cmovb	%rbp, %rdi
	cmovb	%r13, %r8
	cmovb	%r12, %r9
	movq	%rcx, %r11
	movq	%rdx, %rbp
	movq	%rsi, %r13
	movq	%rax, %r12
	movq	$4294968273, %rbx
	xorl	%r14d, %r14d
	adcxq	%rbx, %r11
	adcxq	%r14, %rbp
	adcxq	%r14, %r13
	adcxq	%r14, %r12
	cmovb	%r11, %rcx
	cmovb	%rbp, %rdx
	cmovb	%r13, %rsi
	cmovb	%r12, %rax
	xorq	%rcx, %r10
	xorq	%rdx, %rdi
	orq 	%rdi, %r10
	xorq	%rsi, %r8
	orq 	%r8, %r10
	xorq	%rax, %r9
	orq 	%r9, %r10
	cmpq	$0, %r10
	je  	.Lpub_point_is_valid_fn$3
	movq	$0, %rcx
	jmp 	.Lpub_point_is_valid_fn$2
.Lpub_point_is_valid_fn$3:
	movq	$1, %rcx
.Lpub_point_is_valid_fn$4:
.Lpub_point_is_valid_fn$2:
	ret
.Lpub_build_q_globalz_8$1:
	movq	(%rcx), %rdx
	movq	%rdx, 48(%rsp)
	movq	32(%rcx), %rdx
	movq	%rdx, 16(%rsp)
	movq	16(%rsp), %r10
	movq	8(%rcx), %rdx
	movq	%rdx, 56(%rsp)
	movq	40(%rcx), %rdx
	movq	%rdx, 24(%rsp)
	movq	24(%rsp), %rdi
	movq	16(%rcx), %rdx
	movq	%rdx, 64(%rsp)
	movq	48(%rcx), %rdx
	movq	%rdx, 32(%rsp)
	movq	32(%rsp), %r8
	movq	24(%rcx), %rdx
	movq	%rdx, 72(%rsp)
	movq	56(%rcx), %rcx
	movq	%rcx, 40(%rsp)
	movq	40(%rsp), %r9
	movq	%r10, %rdx
	movq	%rdi, %rbp
	movq	%r8, %rcx
	movq	%r9, %rsi
	movq	$4294968273, %rbx
	xorl	%r12d, %r12d
	adcxq	%rbx, %rdx
	adcxq	%r12, %rbp
	adcxq	%r12, %rcx
	adcxq	%r12, %rsi
	cmovb	%rdx, %r10
	cmovb	%rbp, %rdi
	cmovb	%rcx, %r8
	cmovb	%rsi, %r9
	orq 	%rdi, %r10
	orq 	%r9, %r8
	orq 	%r8, %r10
	cmpq	$0, %r10
	je  	.Lpub_build_q_globalz_8$2
	movq	16(%rsp), %rcx
	movq	%rcx, 112(%rsp)
	movq	48(%rsp), %rcx
	movq	%rcx, 80(%rsp)
	movq	24(%rsp), %rcx
	movq	%rcx, 120(%rsp)
	movq	56(%rsp), %rcx
	movq	%rcx, 88(%rsp)
	movq	32(%rsp), %rcx
	movq	%rcx, 128(%rsp)
	movq	64(%rsp), %rcx
	movq	%rcx, 96(%rsp)
	movq	40(%rsp), %rcx
	movq	%rcx, 136(%rsp)
	movq	72(%rsp), %rcx
	movq	%rcx, 104(%rsp)
	leaq	80(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_build_q_globalz_8$30:
	leaq	40(%rsp), %rsp
	movq	80(%rsp), %r10
	movq	80(%rsp), %rcx
	movq	88(%rsp), %rdi
	movq	88(%rsp), %rdx
	movq	96(%rsp), %r8
	movq	96(%rsp), %rsi
	movq	104(%rsp), %r9
	movq	104(%rsp), %rbx
	movq	%rcx, %rbp
	andq	$1, %rbp
	negq	%rbp
	shrdq	$1, %rdx, %rcx
	shrdq	$1, %rsi, %rdx
	shrdq	$1, %rbx, %rsi
	shrq	$1, %rbx
	movq	$-2147484136, %r12
	andq	%rbp, %r12
	movq	$-1, %r13
	andq	%rbp, %r13
	movq	%r13, %r14
	movq	$9223372036854775807, %r15
	andq	%rbp, %r15
	xorl	%ebp, %ebp
	adcxq	%r12, %rcx
	adcxq	%r13, %rdx
	adcxq	%r14, %rsi
	adcxq	%r15, %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rcx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rsi, %r8
	adcxq	%rbx, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	xorl	%esi, %esi
	adcxq	%rcx, %r10
	adcxq	%rsi, %rdi
	adcxq	%rsi, %r8
	adcxq	%rsi, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	addq	%rcx, %r10
	movq	%r10, 176(%rsp)
	movq	%r10, 144(%rsp)
	movq	%rdi, 184(%rsp)
	movq	%rdi, 152(%rsp)
	movq	%r8, 192(%rsp)
	movq	%r8, 160(%rsp)
	movq	%r9, 200(%rsp)
	movq	%r9, 168(%rsp)
	leaq	144(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_build_q_globalz_8$29:
	leaq	40(%rsp), %rsp
	movq	16(%rsp), %rcx
	movq	%rcx, 208(%rsp)
	movq	24(%rsp), %rcx
	movq	%rcx, 216(%rsp)
	movq	32(%rsp), %rcx
	movq	%rcx, 224(%rsp)
	movq	40(%rsp), %rcx
	movq	%rcx, 232(%rsp)
	leaq	208(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_build_q_globalz_8$28:
	leaq	40(%rsp), %rsp
	movq	208(%rsp), %rcx
	movq	%rcx, 16(%rsp)
	movq	216(%rsp), %rcx
	movq	%rcx, 24(%rsp)
	movq	224(%rsp), %rcx
	movq	%rcx, 32(%rsp)
	movq	232(%rsp), %rcx
	movq	%rcx, 40(%rsp)
	leaq	16(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_build_q_globalz_8$27:
	leaq	40(%rsp), %rsp
	movq	16(%rsp), %rcx
	movq	%rcx, 304(%rsp)
	movq	48(%rsp), %rcx
	movq	%rcx, 240(%rsp)
	movq	24(%rsp), %rcx
	movq	%rcx, 312(%rsp)
	movq	56(%rsp), %rcx
	movq	%rcx, 248(%rsp)
	movq	32(%rsp), %rcx
	movq	%rcx, 320(%rsp)
	movq	64(%rsp), %rcx
	movq	%rcx, 256(%rsp)
	movq	40(%rsp), %rcx
	movq	%rcx, 328(%rsp)
	movq	72(%rsp), %rcx
	movq	%rcx, 264(%rsp)
	leaq	240(%rsp), %r9
	leaq	208(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$26:
	leaq	32(%rsp), %rsp
	movq	240(%rsp), %rcx
	movq	%rcx, 272(%rsp)
	movq	240(%rsp), %rcx
	movq	144(%rsp), %r10
	movq	248(%rsp), %rdx
	movq	%rdx, 280(%rsp)
	movq	248(%rsp), %rdx
	movq	152(%rsp), %rdi
	movq	256(%rsp), %r9
	movq	%r9, 288(%rsp)
	movq	256(%rsp), %rsi
	movq	160(%rsp), %r8
	movq	264(%rsp), %r9
	movq	%r9, 296(%rsp)
	movq	264(%rsp), %r9
	movq	168(%rsp), %r14
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rcx, %rcx
	adcxq	%rdx, %rdx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	movq	$0, %rbp
	cmovb	%rbx, %rbp
	xorl	%r12d, %r12d
	adcxq	%rbp, %rcx
	adcxq	%r12, %rdx
	adcxq	%r12, %rsi
	adcxq	%r12, %r9
	movq	$0, %rbp
	cmovb	%rbx, %rbp
	addq	%rbp, %rcx
	movq	$4294968273, %rbx
	movq	$0, %rbp
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%rsi, %r8
	sbbq	%r9, %r14
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r10
	sbbq	%rbp, %rdi
	sbbq	%rbp, %r8
	sbbq	%rbp, %r14
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r10
	movq	%r10, 336(%rsp)
	movq	240(%rsp), %rcx
	movq	%rdi, 344(%rsp)
	movq	%rdi, %rdx
	movq	248(%rsp), %rdi
	movq	%r8, 352(%rsp)
	movq	%r8, %rsi
	movq	256(%rsp), %r8
	movq	%r14, 360(%rsp)
	movq	264(%rsp), %r9
	movq	$4294968273, %rbx
	movq	$0, %rbp
	subq	%r10, %rcx
	sbbq	%rdx, %rdi
	sbbq	%rsi, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%rbx, %rdx
	subq	%rdx, %rcx
	sbbq	%rbp, %rdi
	sbbq	%rbp, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%rbx, %rdx
	subq	%rdx, %rcx
	movq	%rcx, 80(%rsp)
	movq	%rdi, 88(%rsp)
	movq	%r8, 96(%rsp)
	movq	%r9, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	176(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$25:
	leaq	32(%rsp), %rsp
	movq	80(%rsp), %rcx
	movq	16(%rsp), %rdx
	movq	88(%rsp), %rdi
	movq	24(%rsp), %rsi
	movq	96(%rsp), %r8
	movq	32(%rsp), %r9
	movq	104(%rsp), %r10
	movq	40(%rsp), %rbx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rdx, %rcx
	sbbq	%rsi, %rdi
	sbbq	%r9, %r8
	sbbq	%rbx, %r10
	movq	$0, %rdx
	cmovb	%rbp, %rdx
	subq	%rdx, %rcx
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %r10
	movq	$0, %rdx
	cmovb	%rbp, %rdx
	subq	%rdx, %rcx
	movq	%rcx, 368(%rsp)
	movq	%rdi, 376(%rsp)
	movq	%r8, 384(%rsp)
	movq	%r10, 392(%rsp)
	movq	$1, %rdx
	movq	%rdx, 8(%rsp)
.Lpub_build_q_globalz_8$16:
	leaq	272(%rsp), %rcx
	movq	8(%rsp), %rdx
	cmpq	$7, %rdx
	jb  	.Lpub_build_q_globalz_8$23
	movq	$0, %rdx
	jmp 	.Lpub_build_q_globalz_8$24
.Lpub_build_q_globalz_8$23:
	movq	$1, %rdx
.Lpub_build_q_globalz_8$24:
	leaq	-264(%rsp), %rsp
	call	.Lpub_coz_fwd_step$1
.Lpub_build_q_globalz_8$22:
	leaq	264(%rsp), %rsp
	cmpq	$0, %rcx
	jne 	.Lpub_build_q_globalz_8$17
	movq	$0, %rdx
	jmp 	.Lpub_build_q_globalz_8$18
.Lpub_build_q_globalz_8$17:
	movq	8(%rsp), %rdx
	cmpq	$1, %rdx
	jne 	.Lpub_build_q_globalz_8$21
	movq	432(%rsp), %r9
	movq	%r9, (%rax)
	movq	464(%rsp), %r9
	movq	%r9, 256(%rax)
	movq	440(%rsp), %r9
	movq	%r9, 8(%rax)
	movq	472(%rsp), %r9
	movq	%r9, 264(%rax)
	movq	448(%rsp), %r9
	movq	%r9, 16(%rax)
	movq	480(%rsp), %r9
	movq	%r9, 272(%rax)
	movq	456(%rsp), %r9
	movq	%r9, 24(%rax)
	movq	488(%rsp), %r9
	movq	%r9, 280(%rax)
.Lpub_build_q_globalz_8$21:
	movq	%rdx, %rsi
	shlq	$2, %rsi
	movq	272(%rsp), %r9
	movq	%r9, (%rax,%rsi,8)
	movq	304(%rsp), %r9
	movq	%r9, 256(%rax,%rsi,8)
	movq	400(%rsp), %r9
	movq	%r9, 496(%rsp,%rsi,8)
	movq	280(%rsp), %r9
	movq	%r9, 8(%rax,%rsi,8)
	movq	312(%rsp), %r9
	movq	%r9, 264(%rax,%rsi,8)
	movq	408(%rsp), %r9
	movq	%r9, 504(%rsp,%rsi,8)
	movq	288(%rsp), %r9
	movq	%r9, 16(%rax,%rsi,8)
	movq	320(%rsp), %r9
	movq	%r9, 272(%rax,%rsi,8)
	movq	416(%rsp), %r9
	movq	%r9, 512(%rsp,%rsi,8)
	movq	296(%rsp), %r9
	movq	%r9, 24(%rax,%rsi,8)
	movq	328(%rsp), %r9
	movq	%r9, 280(%rax,%rsi,8)
	movq	424(%rsp), %r9
	movq	%r9, 520(%rsp,%rsi,8)
	incq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$8, %rdx
	jb  	.Lpub_build_q_globalz_8$19
	movq	$0, %rdx
	jmp 	.Lpub_build_q_globalz_8$18
.Lpub_build_q_globalz_8$19:
	movq	$1, %rdx
.Lpub_build_q_globalz_8$20:
.Lpub_build_q_globalz_8$18:
	cmpq	$0, %rdx
	jne 	.Lpub_build_q_globalz_8$16
	cmpq	$0, %rcx
	je  	.Lpub_build_q_globalz_8$3
	movq	720(%rsp), %rdx
	movq	%rdx, 176(%rsp)
	movq	728(%rsp), %rdx
	movq	%rdx, 184(%rsp)
	movq	736(%rsp), %rdx
	movq	%rdx, 192(%rsp)
	movq	744(%rsp), %rdx
	movq	%rdx, 200(%rsp)
	movq	$6, %rdx
	movq	%rdx, 8(%rsp)
.Lpub_build_q_globalz_8$9:
	movq	176(%rsp), %rdx
	movq	%rdx, 208(%rsp)
	movq	184(%rsp), %rdx
	movq	%rdx, 216(%rsp)
	movq	192(%rsp), %rdx
	movq	%rdx, 224(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 232(%rsp)
	leaq	208(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_build_q_globalz_8$15:
	leaq	40(%rsp), %rsp
	movq	208(%rsp), %rdx
	movq	%rdx, 16(%rsp)
	movq	216(%rsp), %rdx
	movq	%rdx, 24(%rsp)
	movq	224(%rsp), %rdx
	movq	%rdx, 32(%rsp)
	movq	232(%rsp), %rdx
	movq	%rdx, 40(%rsp)
	leaq	16(%rsp), %r9
	leaq	176(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$14:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rdx
	shlq	$2, %rdx
	movq	(%rax,%rdx,8), %r9
	movq	%r9, 80(%rsp)
	movq	8(%rax,%rdx,8), %r9
	movq	%r9, 88(%rsp)
	movq	16(%rax,%rdx,8), %r9
	movq	%r9, 96(%rsp)
	movq	24(%rax,%rdx,8), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	208(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$13:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rdx
	shlq	$2, %rdx
	movq	80(%rsp), %r9
	movq	%r9, (%rax,%rdx,8)
	movq	256(%rax,%rdx,8), %r9
	movq	%r9, 80(%rsp)
	movq	88(%rsp), %r9
	movq	%r9, 8(%rax,%rdx,8)
	movq	264(%rax,%rdx,8), %r9
	movq	%r9, 88(%rsp)
	movq	96(%rsp), %r9
	movq	%r9, 16(%rax,%rdx,8)
	movq	272(%rax,%rdx,8), %r9
	movq	%r9, 96(%rsp)
	movq	104(%rsp), %r9
	movq	%r9, 24(%rax,%rdx,8)
	movq	280(%rax,%rdx,8), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	16(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$12:
	leaq	32(%rsp), %rsp
	movq	8(%rsp), %rdx
	movq	%rdx, %rsi
	shlq	$2, %rsi
	movq	80(%rsp), %r9
	movq	%r9, 256(%rax,%rsi,8)
	movq	88(%rsp), %r9
	movq	%r9, 264(%rax,%rsi,8)
	movq	96(%rsp), %r9
	movq	%r9, 272(%rax,%rsi,8)
	movq	104(%rsp), %r9
	movq	%r9, 280(%rax,%rsi,8)
	cmpq	$1, %rdx
	jbe 	.Lpub_build_q_globalz_8$10
	movq	496(%rsp,%rsi,8), %rdx
	movq	%rdx, 240(%rsp)
	movq	504(%rsp,%rsi,8), %rdx
	movq	%rdx, 248(%rsp)
	movq	512(%rsp,%rsi,8), %rdx
	movq	%rdx, 256(%rsp)
	movq	520(%rsp,%rsi,8), %rdx
	movq	%rdx, 264(%rsp)
	leaq	176(%rsp), %r9
	leaq	240(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$11:
	leaq	32(%rsp), %rsp
.Lpub_build_q_globalz_8$10:
	movq	8(%rsp), %rdx
	decq	%rdx
	movq	%rdx, 8(%rsp)
	cmpq	$0, %rdx
	jnbe	.Lpub_build_q_globalz_8$9
	movq	(%rax), %rdx
	movq	%rdx, 80(%rsp)
	movq	8(%rax), %rdx
	movq	%rdx, 88(%rsp)
	movq	16(%rax), %rdx
	movq	%rdx, 96(%rsp)
	movq	24(%rax), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	208(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$8:
	leaq	32(%rsp), %rsp
	movq	80(%rsp), %rdx
	movq	%rdx, (%rax)
	movq	256(%rax), %rdx
	movq	%rdx, 80(%rsp)
	movq	88(%rsp), %rdx
	movq	%rdx, 8(%rax)
	movq	264(%rax), %rdx
	movq	%rdx, 88(%rsp)
	movq	96(%rsp), %rdx
	movq	%rdx, 16(%rax)
	movq	272(%rax), %rdx
	movq	%rdx, 96(%rsp)
	movq	104(%rsp), %rdx
	movq	%rdx, 24(%rax)
	movq	280(%rax), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	16(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$7:
	leaq	32(%rsp), %rsp
	movq	80(%rsp), %rdx
	movq	%rdx, 256(%rax)
	movq	528(%rsp), %rdx
	movq	%rdx, 240(%rsp)
	movq	88(%rsp), %rdx
	movq	%rdx, 264(%rax)
	movq	536(%rsp), %rdx
	movq	%rdx, 248(%rsp)
	movq	96(%rsp), %rdx
	movq	%rdx, 272(%rax)
	movq	544(%rsp), %rdx
	movq	%rdx, 256(%rsp)
	movq	104(%rsp), %rdx
	movq	%rdx, 280(%rax)
	movq	552(%rsp), %rdx
	movq	%rdx, 264(%rsp)
	leaq	176(%rsp), %r9
	leaq	240(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$6:
	leaq	32(%rsp), %rsp
	leaq	112(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_build_q_globalz_8$5:
	leaq	32(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 512(%rax)
	movq	184(%rsp), %rdx
	movq	%rdx, 520(%rax)
	movq	192(%rsp), %rdx
	movq	%rdx, 528(%rax)
	movq	200(%rsp), %rdx
	movq	%rdx, 536(%rax)
.Lpub_build_q_globalz_8$4:
	jmp 	.Lpub_build_q_globalz_8$3
.Lpub_build_q_globalz_8$2:
	movq	$0, %rcx
.Lpub_build_q_globalz_8$3:
	ret
.Lpub_coz_fwd_step$1:
	movq	%rdx, 8(%rsp)
	movq	(%rcx), %rdx
	movq	%rdx, 112(%rsp)
	movq	32(%rcx), %rdx
	movq	%rdx, 80(%rsp)
	movq	64(%rcx), %rdx
	movq	%rdx, 48(%rsp)
	movq	96(%rcx), %rdx
	movq	%rdx, 16(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 120(%rsp)
	movq	40(%rcx), %rdx
	movq	%rdx, 88(%rsp)
	movq	72(%rcx), %rdx
	movq	%rdx, 56(%rsp)
	movq	104(%rcx), %rdx
	movq	%rdx, 24(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 128(%rsp)
	movq	48(%rcx), %rdx
	movq	%rdx, 96(%rsp)
	movq	80(%rcx), %rdx
	movq	%rdx, 64(%rsp)
	movq	112(%rcx), %rdx
	movq	%rdx, 32(%rsp)
	movq	24(%rcx), %rdx
	movq	%rdx, 136(%rsp)
	movq	56(%rcx), %rdx
	movq	%rdx, 104(%rsp)
	movq	88(%rcx), %rdx
	movq	%rdx, 72(%rsp)
	movq	120(%rcx), %rdx
	movq	%rdx, 40(%rsp)
	movq	48(%rsp), %r10
	movq	112(%rsp), %rdx
	movq	56(%rsp), %rdi
	movq	120(%rsp), %rsi
	movq	64(%rsp), %r8
	movq	128(%rsp), %rbx
	movq	72(%rsp), %r9
	movq	136(%rsp), %rbp
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	%r10, 48(%rsp)
	movq	%rdi, 56(%rsp)
	movq	%r8, 64(%rsp)
	movq	%r9, 72(%rsp)
	movq	%r10, %rbx
	movq	%rdi, %rdx
	movq	%r8, %rsi
	movq	%r9, %r12
	movq	$4294968273, %rbp
	xorl	%r14d, %r14d
	adcxq	%rbp, %rbx
	adcxq	%r14, %rdx
	adcxq	%r14, %rsi
	adcxq	%r14, %r12
	cmovb	%rbx, %r10
	cmovb	%rdx, %rdi
	cmovb	%rsi, %r8
	cmovb	%r12, %r9
	orq 	%rdi, %r10
	orq 	%r9, %r8
	orq 	%r8, %r10
	cmpq	$0, %r10
	je  	.Lpub_coz_fwd_step$2
	movq	16(%rsp), %r10
	movq	80(%rsp), %rdx
	movq	24(%rsp), %rdi
	movq	88(%rsp), %rsi
	movq	32(%rsp), %r8
	movq	96(%rsp), %rbx
	movq	40(%rsp), %r9
	movq	104(%rsp), %rbp
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	%r10, 144(%rsp)
	movq	%rdi, 152(%rsp)
	movq	%r8, 160(%rsp)
	movq	%r9, 168(%rsp)
	movq	48(%rsp), %rdx
	movq	%rdx, 176(%rsp)
	movq	56(%rsp), %rdx
	movq	%rdx, 184(%rsp)
	movq	64(%rsp), %rdx
	movq	%rdx, 192(%rsp)
	movq	72(%rsp), %rdx
	movq	%rdx, 200(%rsp)
	leaq	176(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_coz_fwd_step$11:
	leaq	40(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 208(%rsp)
	movq	184(%rsp), %rdx
	movq	%rdx, 216(%rsp)
	movq	192(%rsp), %rdx
	movq	%rdx, 224(%rsp)
	movq	200(%rsp), %rdx
	movq	%rdx, 232(%rsp)
	leaq	208(%rsp), %r9
	leaq	48(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_coz_fwd_step$10:
	leaq	32(%rsp), %rsp
	movq	112(%rsp), %rdx
	movq	%rdx, 240(%rsp)
	movq	120(%rsp), %rdx
	movq	%rdx, 248(%rsp)
	movq	128(%rsp), %rdx
	movq	%rdx, 256(%rsp)
	movq	136(%rsp), %rdx
	movq	%rdx, 264(%rsp)
	leaq	240(%rsp), %r9
	leaq	176(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_coz_fwd_step$9:
	leaq	32(%rsp), %rsp
	movq	240(%rsp), %rdx
	movq	%rdx, 160(%rcx)
	movq	248(%rsp), %rdx
	movq	%rdx, 168(%rcx)
	movq	256(%rsp), %rdx
	movq	%rdx, 176(%rcx)
	movq	264(%rsp), %rdx
	movq	%rdx, 184(%rcx)
	movq	80(%rsp), %rdx
	movq	%rdx, 176(%rsp)
	movq	88(%rsp), %rdx
	movq	%rdx, 184(%rsp)
	movq	96(%rsp), %rdx
	movq	%rdx, 192(%rsp)
	movq	104(%rsp), %rdx
	movq	%rdx, 200(%rsp)
	leaq	176(%rsp), %r9
	leaq	208(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_coz_fwd_step$8:
	leaq	32(%rsp), %rsp
	movq	176(%rsp), %rdx
	movq	%rdx, 192(%rcx)
	movq	184(%rsp), %rdx
	movq	%rdx, 200(%rcx)
	movq	192(%rsp), %rdx
	movq	%rdx, 208(%rcx)
	movq	200(%rsp), %rdx
	movq	%rdx, 216(%rcx)
	movq	144(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	152(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	160(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	168(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	movq	$1, %rdi
	leaq	-40(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lpub_coz_fwd_step$7:
	leaq	40(%rsp), %rsp
	movq	80(%rsp), %r10
	movq	208(%rsp), %rdx
	movq	88(%rsp), %rdi
	movq	216(%rsp), %rsi
	movq	96(%rsp), %r8
	movq	224(%rsp), %rbx
	movq	104(%rsp), %r9
	movq	232(%rsp), %rbp
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	240(%rsp), %rdx
	movq	248(%rsp), %rsi
	movq	256(%rsp), %rbx
	movq	264(%rsp), %rbp
	movq	$4294968273, %r12
	xorl	%r13d, %r13d
	adcxq	%rdx, %rdx
	adcxq	%rsi, %rsi
	adcxq	%rbx, %rbx
	adcxq	%rbp, %rbp
	movq	$0, %r13
	cmovb	%r12, %r13
	xorl	%r14d, %r14d
	adcxq	%r13, %rdx
	adcxq	%r14, %rsi
	adcxq	%r14, %rbx
	adcxq	%r14, %rbp
	movq	$0, %r13
	cmovb	%r12, %r13
	addq	%r13, %rdx
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	%r10, 112(%rsp)
	movq	%r10, (%rcx)
	movq	%rdi, 120(%rsp)
	movq	%rdi, 8(%rcx)
	movq	%r8, 128(%rsp)
	movq	%r8, 16(%rcx)
	movq	%r9, 136(%rsp)
	movq	%r9, 24(%rcx)
	movq	112(%rsp), %rdx
	movq	240(%rsp), %r10
	movq	120(%rsp), %rsi
	movq	248(%rsp), %rdi
	movq	128(%rsp), %rbx
	movq	256(%rsp), %r8
	movq	136(%rsp), %rbp
	movq	264(%rsp), %r9
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	%r10, 80(%rsp)
	movq	%rdi, 88(%rsp)
	movq	%r8, 96(%rsp)
	movq	%r9, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	144(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_coz_fwd_step$6:
	leaq	32(%rsp), %rsp
	movq	80(%rsp), %r10
	movq	176(%rsp), %rdx
	movq	88(%rsp), %rdi
	movq	184(%rsp), %rsi
	movq	96(%rsp), %r8
	movq	192(%rsp), %rbx
	movq	104(%rsp), %r9
	movq	200(%rsp), %rbp
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %r10
	sbbq	%rsi, %rdi
	sbbq	%rbx, %r8
	sbbq	%rbp, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	sbbq	%r14, %rdi
	sbbq	%r14, %r8
	sbbq	%r14, %r9
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %r10
	movq	%r10, 32(%rcx)
	movq	48(%rsp), %rdx
	movq	%rdx, 128(%rcx)
	movq	%rdi, 40(%rcx)
	movq	56(%rsp), %rdx
	movq	%rdx, 136(%rcx)
	movq	%r8, 48(%rcx)
	movq	64(%rsp), %rdx
	movq	%rdx, 144(%rcx)
	movq	%r9, 56(%rcx)
	movq	72(%rsp), %rdx
	movq	%rdx, 152(%rcx)
	movq	8(%rsp), %rdx
	cmpq	$0, %rdx
	je  	.Lpub_coz_fwd_step$4
	movq	240(%rsp), %rdx
	movq	208(%rsp), %r10
	movq	248(%rsp), %rsi
	movq	216(%rsp), %rbp
	movq	256(%rsp), %rdi
	movq	224(%rsp), %rbx
	movq	264(%rsp), %r8
	movq	232(%rsp), %r13
	movq	$4294968273, %r9
	xorl	%r12d, %r12d
	adcxq	%r10, %rdx
	adcxq	%rbp, %rsi
	adcxq	%rbx, %rdi
	adcxq	%r13, %r8
	movq	$0, %r10
	cmovb	%r9, %r10
	xorl	%ebx, %ebx
	adcxq	%r10, %rdx
	adcxq	%rbx, %rsi
	adcxq	%rbx, %rdi
	adcxq	%rbx, %r8
	movq	$0, %r10
	cmovb	%r9, %r10
	addq	%r10, %rdx
	movq	%rdx, 64(%rcx)
	movq	%rsi, 72(%rcx)
	movq	%rdi, 80(%rcx)
	movq	%r8, 88(%rcx)
	movq	16(%rsp), %rdx
	movq	%rdx, 80(%rsp)
	movq	24(%rsp), %rdx
	movq	%rdx, 88(%rsp)
	movq	32(%rsp), %rdx
	movq	%rdx, 96(%rsp)
	movq	40(%rsp), %rdx
	movq	%rdx, 104(%rsp)
	leaq	80(%rsp), %r9
	leaq	208(%rsp), %rsi
	leaq	-32(%rsp), %rsp
	call	.Lfp_mul_pub_fn$1
.Lpub_coz_fwd_step$5:
	leaq	32(%rsp), %rsp
	movq	80(%rsp), %rdx
	movq	%rdx, 96(%rcx)
	movq	88(%rsp), %rdx
	movq	%rdx, 104(%rcx)
	movq	96(%rsp), %rdx
	movq	%rdx, 112(%rcx)
	movq	104(%rsp), %rdx
	movq	%rdx, 120(%rcx)
.Lpub_coz_fwd_step$4:
	movq	$1, %rcx
	jmp 	.Lpub_coz_fwd_step$3
.Lpub_coz_fwd_step$2:
	movq	$0, %rcx
.Lpub_coz_fwd_step$3:
	ret
.Lpub_jac_add_mixed$1:
	movq	(%r10), %rdx
	movq	%rdx, 72(%rsp)
	movq	32(%r10), %rdx
	movq	%rdx, 40(%rsp)
	movq	(%rax), %rdx
	movq	%rdx, 8(%rsp)
	movq	8(%r10), %rdx
	movq	%rdx, 80(%rsp)
	movq	40(%r10), %rdx
	movq	%rdx, 48(%rsp)
	movq	8(%rax), %rdx
	movq	%rdx, 16(%rsp)
	movq	16(%r10), %rdx
	movq	%rdx, 88(%rsp)
	movq	48(%r10), %rdx
	movq	%rdx, 56(%rsp)
	movq	16(%rax), %rdx
	movq	%rdx, 24(%rsp)
	movq	24(%r10), %rdx
	movq	%rdx, 96(%rsp)
	movq	56(%r10), %rdx
	movq	%rdx, 64(%rsp)
	movq	24(%rax), %rax
	movq	%rax, 32(%rsp)
	movq	%rcx, %rax
	andq	$1, %rax
	andq	$2, %rcx
	cmpq	$0, %rax
	jne 	.Lpub_jac_add_mixed$2
	movq	(%r11), %rdx
	movq	%rdx, 168(%rsp)
	movq	32(%r11), %rdx
	movq	%rdx, 136(%rsp)
	movq	64(%r11), %rdx
	movq	%rdx, 104(%rsp)
	movq	8(%r11), %rdx
	movq	%rdx, 176(%rsp)
	movq	40(%r11), %rdx
	movq	%rdx, 144(%rsp)
	movq	72(%r11), %rdx
	movq	%rdx, 112(%rsp)
	movq	16(%r11), %rdx
	movq	%rdx, 184(%rsp)
	movq	48(%r11), %rdx
	movq	%rdx, 152(%rsp)
	movq	80(%r11), %rdx
	movq	%rdx, 120(%rsp)
	movq	24(%r11), %rdx
	movq	%rdx, 192(%rsp)
	movq	56(%r11), %rdx
	movq	%rdx, 160(%rsp)
	movq	88(%r11), %rdx
	movq	%rdx, 128(%rsp)
	cmpq	$0, %rcx
	jne 	.Lpub_jac_add_mixed$11
	movq	104(%rsp), %rcx
	movq	%rcx, 8(%rsp)
	movq	112(%rsp), %rcx
	movq	%rcx, 16(%rsp)
	movq	120(%rsp), %rcx
	movq	%rcx, 24(%rsp)
	movq	128(%rsp), %rcx
	movq	%rcx, 32(%rsp)
	jmp 	.Lpub_jac_add_mixed$12
.Lpub_jac_add_mixed$11:
	movq	104(%rsp), %rcx
	movq	112(%rsp), %rdx
	movq	120(%rsp), %rbp
	movq	128(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	8(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	16(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	24(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	32(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r8
	movq	16(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	32(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	16(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	24(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rcx
	movq	32(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	16(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rcx
	movq	24(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rcx
	adoxq	%rdx, %rbp
	movq	32(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 8(%rsp)
	movq	%rdi, 16(%rsp)
	movq	%r8, 24(%rsp)
	movq	%rsi, 32(%rsp)
.Lpub_jac_add_mixed$12:
	movq	8(%rsp), %r13
	movq	16(%rsp), %rsi
	movq	24(%rsp), %r10
	movq	32(%rsp), %rcx
	movq	%r13, %r9
	xorl	%ebp, %ebp
	movq	%r9, %rdx
	mulxq	%rsi, %rdi, %rbx
	movq	%r9, %rdx
	mulxq	%r10, %rdx, %r8
	adcxq	%rdx, %rbx
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rbp, %r9
	movq	%rsi, %r15
	xorl	%ebp, %ebp
	movq	%r15, %rdx
	mulxq	%r10, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r9
	movq	%r15, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %r14
	adoxq	%rdx, %r14
	adcxq	%rbp, %r14
	movq	%r10, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r14
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%rbx, %rbx
	adoxq	%r8, %r8
	adoxq	%r9, %r9
	adoxq	%r14, %r14
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rbx
	adcxq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%r10, %rsi, %rdx
	adcxq	%rsi, %r9
	adcxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r13
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%r14, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %rbx
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rsi, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rsi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rsi, %r13
	adcxq	%rdx, %rdi
	adcxq	%r9, %rbx
	adcxq	%r9, %r8
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r13
	adcq	%r9, %rdi
	movq	%rdi, %rcx
	movq	%r13, 200(%rsp)
	movq	%rcx, 208(%rsp)
	movq	%rbx, 216(%rsp)
	movq	%r8, 224(%rsp)
	movq	%r13, %r9
	movq	%rbx, %rbp
	movq	%r8, %r13
	xorl	%ebx, %ebx
	movq	72(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	80(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	88(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	80(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	88(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	96(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	80(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	88(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	80(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	96(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	168(%rsp), %rcx
	movq	176(%rsp), %rdx
	movq	184(%rsp), %r9
	movq	192(%rsp), %rbx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%r9, %r8
	sbbq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	movq	%r10, 72(%rsp)
	movq	%rdi, 80(%rsp)
	movq	%r8, 88(%rsp)
	movq	%rsi, 96(%rsp)
	movq	%r10, %rbx
	movq	%rdi, %rbp
	movq	%r8, %rdx
	movq	%rsi, %r9
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	adcxq	%rcx, %rbx
	adcxq	%r12, %rbp
	adcxq	%r12, %rdx
	adcxq	%r12, %r9
	movq	%r10, %rcx
	cmovb	%rbx, %rcx
	cmovb	%rbp, %rdi
	cmovb	%rdx, %r8
	cmovb	%r9, %rsi
	orq 	%rdi, %rcx
	orq 	%rsi, %r8
	orq 	%r8, %rcx
	movq	8(%rsp), %rsi
	movq	16(%rsp), %rbx
	movq	24(%rsp), %rbp
	movq	32(%rsp), %r13
	movq	%rsi, %r15
	xorl	%r8d, %r8d
	movq	200(%rsp), %rsi
	movq	%r15, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	208(%rsp), %r9
	movq	%r15, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	216(%rsp), %r10
	movq	%r15, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	224(%rsp), %r12
	movq	%r15, %rdx
	mulxq	%r12, %rdx, %r12
	adcxq	%rdx, %r10
	adcxq	%r8, %r12
	movq	%rbx, %r8
	xorl	%ebx, %ebx
	movq	200(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r9
	movq	208(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r10
	movq	216(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	224(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r8, %rdx
	adcxq	%r8, %r12
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbx, %r8
	xorl	%ebx, %ebx
	movq	200(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r10
	movq	208(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	216(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	224(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r8
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	200(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	208(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	216(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rbp
	movq	224(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r12, %r13
	movq	%r8, %r15
	movq	%rbp, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %r8
	xorl	%r12d, %r12d
	movq	%r8, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rdi
	movq	%r8, %rdx
	mulxq	%r15, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r9
	movq	%r8, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r10
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r8, %rdx
	mulxq	%rbp, %r12, %rdx
	xorl	%ebx, %ebx
	adcxq	%r12, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rbx, %r9
	adcxq	%rbx, %r10
	movq	$0, %rdx
	cmovb	%r8, %rdx
	addq	%rdx, %rsi
	adcq	%rbx, %rdi
	movq	%rdi, %rbx
	movq	%r9, %rbp
	movq	%r10, %r13
	movq	%rsi, %r15
	xorl	%r8d, %r8d
	movq	40(%rsp), %rsi
	movq	%r15, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	48(%rsp), %r9
	movq	%r15, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	56(%rsp), %r10
	movq	%r15, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	64(%rsp), %r12
	movq	%r15, %rdx
	mulxq	%r12, %rdx, %r12
	adcxq	%rdx, %r10
	adcxq	%r8, %r12
	movq	%rbx, %r8
	xorl	%ebx, %ebx
	movq	40(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r9
	movq	48(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r10
	movq	56(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	64(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r8, %rdx
	adcxq	%r8, %r12
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbx, %r8
	xorl	%ebx, %ebx
	movq	40(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r10
	movq	48(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	56(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	64(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r8
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	40(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %r12
	movq	48(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	56(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rbp
	movq	64(%rsp), %r14
	movq	%r13, %rdx
	mulxq	%r14, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r12, %r13
	movq	%r8, %r15
	movq	%rbp, %rbx
	movq	%rdx, %rbp
	movq	$4294968273, %r8
	xorl	%r12d, %r12d
	movq	%r8, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rdi
	movq	%r8, %rdx
	mulxq	%r15, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r9
	movq	%r8, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r9
	adoxq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r10
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r8, %rdx
	mulxq	%rbp, %r12, %rdx
	xorl	%ebx, %ebx
	adcxq	%r12, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rbx, %r9
	adcxq	%rbx, %r10
	movq	$0, %rdx
	cmovb	%r8, %rdx
	addq	%rdx, %rsi
	adcq	%rbx, %rdi
	movq	136(%rsp), %rdx
	movq	144(%rsp), %r8
	movq	152(%rsp), %rbx
	movq	160(%rsp), %rbp
	movq	$4294968273, %r12
	movq	$0, %r14
	subq	%rdx, %rsi
	sbbq	%r8, %rdi
	sbbq	%rbx, %r9
	sbbq	%rbp, %r10
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %rsi
	sbbq	%r14, %rdi
	sbbq	%r14, %r9
	sbbq	%r14, %r10
	movq	$0, %rdx
	cmovb	%r12, %rdx
	subq	%rdx, %rsi
	movq	%rsi, 40(%rsp)
	movq	%rdi, 48(%rsp)
	movq	%r9, 56(%rsp)
	movq	%r10, 64(%rsp)
	movq	%rsi, %rbx
	movq	%rdi, %rdx
	movq	%r9, %r8
	movq	%r10, %r12
	movq	$4294968273, %rbp
	xorl	%r14d, %r14d
	adcxq	%rbp, %rbx
	adcxq	%r14, %rdx
	adcxq	%r14, %r8
	adcxq	%r14, %r12
	cmovb	%rbx, %rsi
	cmovb	%rdx, %rdi
	cmovb	%r8, %r9
	cmovb	%r12, %r10
	orq 	%rdi, %rsi
	orq 	%r10, %r9
	orq 	%r9, %rsi
	cmpq	$0, %rcx
	je  	.Lpub_jac_add_mixed$6
	movq	72(%rsp), %r13
	movq	80(%rsp), %rsi
	movq	88(%rsp), %rbx
	movq	96(%rsp), %rcx
	movq	%r13, %r10
	xorl	%ebp, %ebp
	movq	%r10, %rdx
	mulxq	%rsi, %rdi, %r8
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r9
	adcxq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %r9
	adcxq	%rbp, %r10
	movq	%rsi, %r15
	xorl	%ebp, %ebp
	movq	%r15, %rdx
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %r10
	movq	%r15, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r10
	movq	$0, %r14
	adoxq	%rdx, %r14
	adcxq	%rbp, %r14
	movq	%rbx, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r14
	movq	$0, %r12
	adcxq	%rdx, %r12
	xorl	%edx, %edx
	movq	$0, %rbp
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r9, %r9
	adoxq	%r10, %r10
	adoxq	%r14, %r14
	adoxq	%r12, %r12
	adoxq	%rdx, %rbp
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adcxq	%rdx, %r9
	movq	%rbx, %rdx
	mulxq	%rbx, %rsi, %rdx
	adcxq	%rsi, %r10
	adcxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r12
	adcxq	%rcx, %rbp
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r13
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%r14, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %r9
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rsi, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rsi, %rdx
	xorl	%r10d, %r10d
	adcxq	%rsi, %r13
	adcxq	%rdx, %rdi
	adcxq	%r10, %r8
	adcxq	%r10, %r9
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r13
	adcq	%r10, %rdi
	movq	%rdi, %rcx
	movq	%r13, 200(%rsp)
	movq	%rcx, 208(%rsp)
	movq	%r8, 216(%rsp)
	movq	%r9, 224(%rsp)
	movq	%r13, %rsi
	movq	%r8, %rbp
	movq	%r9, %r13
	movq	%rsi, %r9
	xorl	%ebx, %ebx
	movq	72(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	80(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	88(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	80(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	88(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	96(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	80(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	88(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	80(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	96(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 8(%rsp)
	movq	%rdi, 16(%rsp)
	movq	%r8, 24(%rsp)
	movq	%rsi, 32(%rsp)
	movq	168(%rsp), %rcx
	movq	176(%rsp), %rdx
	movq	184(%rsp), %rbp
	movq	192(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	200(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	208(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	216(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	224(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	200(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	208(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	216(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	224(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	200(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	208(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	216(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	224(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	200(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	208(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	216(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	224(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 200(%rsp)
	movq	%rdi, 208(%rsp)
	movq	%r8, 216(%rsp)
	movq	%rsi, 224(%rsp)
	movq	104(%rsp), %rcx
	movq	112(%rsp), %rdx
	movq	120(%rsp), %rbp
	movq	128(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	72(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	80(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	88(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	80(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	88(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	96(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	80(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	88(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	72(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	80(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	88(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	96(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 64(%r11)
	movq	%rdi, 72(%r11)
	movq	%r8, 80(%r11)
	movq	%rsi, 88(%r11)
	movq	40(%rsp), %r10
	movq	48(%rsp), %rsi
	movq	56(%rsp), %r13
	movq	64(%rsp), %rcx
	movq	%r10, %rbp
	xorl	%ebx, %ebx
	movq	%rbp, %rdx
	mulxq	%rsi, %rdi, %r8
	movq	%rbp, %rdx
	mulxq	%r13, %rdx, %r9
	adcxq	%rdx, %r8
	movq	%rbp, %rdx
	mulxq	%rcx, %rdx, %r12
	adcxq	%rdx, %r9
	adcxq	%rbx, %r12
	movq	%rsi, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%r13, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r12
	movq	%rbx, %rdx
	mulxq	%rcx, %r15, %rdx
	adcxq	%r15, %r12
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%r13, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r15, %rdx
	adcxq	%r15, %rbx
	movq	$0, %r14
	adcxq	%rdx, %r14
	xorl	%edx, %edx
	movq	$0, %rbp
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r9, %r9
	adoxq	%r12, %r12
	adoxq	%rbx, %rbx
	adoxq	%r14, %r14
	adoxq	%rdx, %rbp
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rdi
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adcxq	%rdx, %r9
	movq	%r13, %rdx
	mulxq	%r13, %rsi, %rdx
	adcxq	%rsi, %r12
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r14
	adcxq	%rcx, %rbp
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r14, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r9
	movq	%rcx, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rsi, %rbp
	movq	%rcx, %rdx
	mulxq	%rbp, %rsi, %rdx
	xorl	%ebx, %ebx
	adcxq	%rsi, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %r9
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r10
	adcq	%rbx, %rdi
	movq	8(%rsp), %rcx
	movq	16(%rsp), %rdx
	movq	24(%rsp), %rsi
	movq	32(%rsp), %rbx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%rsi, %r8
	sbbq	%rbx, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	movq	200(%rsp), %rcx
	movq	208(%rsp), %rdx
	movq	216(%rsp), %rsi
	movq	224(%rsp), %rbx
	movq	$4294968273, %rbp
	xorl	%r12d, %r12d
	adcxq	%rcx, %rcx
	adcxq	%rdx, %rdx
	adcxq	%rsi, %rsi
	adcxq	%rbx, %rbx
	movq	$0, %r13
	cmovb	%rbp, %r13
	xorl	%r12d, %r12d
	adcxq	%r13, %rcx
	adcxq	%r12, %rdx
	adcxq	%r12, %rsi
	adcxq	%r12, %rbx
	movq	$0, %r13
	cmovb	%rbp, %r13
	addq	%r13, %rcx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%rsi, %r8
	sbbq	%rbx, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	movq	%r10, (%r11)
	movq	%r10, 72(%rsp)
	movq	%rdi, 8(%r11)
	movq	%rdi, 80(%rsp)
	movq	%r8, 16(%r11)
	movq	%r8, 88(%rsp)
	movq	%r9, 24(%r11)
	movq	%r9, 96(%rsp)
	movq	72(%rsp), %rcx
	movq	200(%rsp), %r10
	movq	80(%rsp), %rdx
	movq	208(%rsp), %rdi
	movq	88(%rsp), %r9
	movq	216(%rsp), %r8
	movq	96(%rsp), %rbx
	movq	224(%rsp), %rsi
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%r9, %r8
	sbbq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	movq	%r10, %r9
	movq	%rdi, %rcx
	movq	%r8, %rbp
	movq	%rsi, %r13
	xorl	%ebx, %ebx
	movq	40(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	48(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	56(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	64(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	40(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	48(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	56(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	64(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	48(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	56(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	64(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	40(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	48(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	56(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	64(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 72(%rsp)
	movq	%rdi, 80(%rsp)
	movq	%r8, 88(%rsp)
	movq	%rsi, 96(%rsp)
	movq	136(%rsp), %rcx
	movq	144(%rsp), %rdx
	movq	152(%rsp), %rbp
	movq	160(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	8(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	16(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	24(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	32(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	16(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	32(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	16(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	24(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	32(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	8(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	16(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	24(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	32(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, %rcx
	movq	%rsi, %r9
	movq	72(%rsp), %rdx
	movq	%rdi, %r10
	movq	80(%rsp), %rsi
	movq	88(%rsp), %rdi
	movq	96(%rsp), %rbx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %rdx
	sbbq	%r10, %rsi
	sbbq	%r8, %rdi
	sbbq	%r9, %rbx
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %rdx
	sbbq	%r12, %rsi
	sbbq	%r12, %rdi
	sbbq	%r12, %rbx
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %rdx
	movq	%rdx, 32(%r11)
	movq	%rsi, 40(%r11)
	movq	%rdi, 48(%r11)
	movq	%rbx, 56(%r11)
	jmp 	.Lpub_jac_add_mixed$3
.Lpub_jac_add_mixed$6:
	cmpq	$0, %rsi
	je  	.Lpub_jac_add_mixed$8
	movq	$0, (%r11)
	movq	$0, 8(%r11)
	movq	$0, 16(%r11)
	movq	$0, 24(%r11)
	movq	$1, 32(%r11)
	movq	$0, 40(%r11)
	movq	$0, 48(%r11)
	movq	$0, 56(%r11)
	movq	$0, 64(%r11)
	movq	$0, 72(%r11)
	movq	$0, 80(%r11)
	movq	$0, 88(%r11)
	movq	$1, %rax
	jmp 	.Lpub_jac_add_mixed$3
.Lpub_jac_add_mixed$8:
	movq	$1, %rcx
	leaq	-232(%rsp), %rsp
	call	.Lpub_jac_dbl_n$1
.Lpub_jac_add_mixed$10:
	leaq	232(%rsp), %rsp
.Lpub_jac_add_mixed$9:
.Lpub_jac_add_mixed$7:
	jmp 	.Lpub_jac_add_mixed$3
.Lpub_jac_add_mixed$2:
	cmpq	$0, %rcx
	jne 	.Lpub_jac_add_mixed$4
	movq	72(%rsp), %rax
	movq	%rax, (%r11)
	movq	40(%rsp), %rax
	movq	%rax, 32(%r11)
	movq	80(%rsp), %rax
	movq	%rax, 8(%r11)
	movq	48(%rsp), %rax
	movq	%rax, 40(%r11)
	movq	88(%rsp), %rax
	movq	%rax, 16(%r11)
	movq	56(%rsp), %rax
	movq	%rax, 48(%r11)
	movq	96(%rsp), %rax
	movq	%rax, 24(%r11)
	movq	64(%rsp), %rax
	movq	%rax, 56(%r11)
	jmp 	.Lpub_jac_add_mixed$5
.Lpub_jac_add_mixed$4:
	movq	8(%rsp), %r13
	movq	16(%rsp), %r9
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rsi
	movq	%r13, %rax
	xorl	%ebx, %ebx
	movq	%rax, %rdx
	mulxq	%r9, %rdi, %r8
	movq	%rax, %rdx
	mulxq	%rcx, %rdx, %r10
	adcxq	%rdx, %r8
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rax
	adcxq	%rdx, %r10
	adcxq	%rbx, %rax
	movq	%r9, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rcx, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %rax
	movq	%rbx, %rdx
	mulxq	%rsi, %r15, %rdx
	adcxq	%r15, %rax
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rcx, %rdx
	xorl	%ebp, %ebp
	mulxq	%rsi, %r15, %rdx
	adcxq	%r15, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r10, %r10
	adoxq	%rax, %rax
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r8
	adcxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdx
	mulxq	%rsi, %rcx, %rdx
	adcxq	%rcx, %rbp
	adcxq	%rdx, %r12
	movq	%r13, %rsi
	movq	$4294968273, %rcx
	xorl	%r9d, %r9d
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %rax, %rdx
	adcxq	%rax, %r8
	adoxq	%rdx, %r10
	movq	%rcx, %rdx
	mulxq	%r12, %rax, %rdx
	adcxq	%rax, %r10
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%r9, %rax
	movq	%rcx, %rdx
	mulxq	%rax, %rax, %rdx
	xorl	%r9d, %r9d
	adcxq	%rax, %rsi
	adcxq	%rdx, %rdi
	adcxq	%r9, %r8
	adcxq	%r9, %r10
	movq	$0, %rax
	cmovb	%rcx, %rax
	addq	%rax, %rsi
	adcq	%r9, %rdi
	movq	%r10, %rax
	movq	%rsi, 104(%rsp)
	movq	%rdi, 112(%rsp)
	movq	%r8, 120(%rsp)
	movq	%rax, 128(%rsp)
	movq	%rdi, %rbx
	movq	%r8, %r10
	movq	%rsi, %r9
	xorl	%ebp, %ebp
	movq	72(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rcx, %rdi
	movq	80(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	88(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	96(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	72(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r8
	movq	80(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	88(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	96(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	72(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	80(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	88(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rbx
	movq	96(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	72(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	80(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rbx
	movq	88(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rbx
	adoxq	%rdx, %r10
	movq	96(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rdx, %rax
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%rbp, %rdx
	movq	%r9, %rax
	movq	%rdx, %rbp
	movq	$4294968273, %r9
	xorl	%r12d, %r12d
	movq	%r9, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %rcx
	adoxq	%rax, %rdi
	movq	%r9, %rdx
	mulxq	%rbx, %rdx, %rax
	adcxq	%rdx, %rdi
	adoxq	%rax, %r8
	movq	%r9, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %r8
	adoxq	%rax, %rsi
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rax
	adcxq	%rdx, %rsi
	movq	$0, %r10
	adoxq	%rax, %r10
	adcxq	%r12, %r10
	movq	%r9, %rdx
	mulxq	%r10, %rdx, %rax
	xorl	%r10d, %r10d
	adcxq	%rdx, %rcx
	adcxq	%rax, %rdi
	adcxq	%r10, %r8
	adcxq	%r10, %rsi
	movq	$0, %rax
	cmovb	%r9, %rax
	addq	%rax, %rcx
	adcq	%r10, %rdi
	movq	%rcx, (%r11)
	movq	%rdi, 8(%r11)
	movq	%r8, 16(%r11)
	movq	%rsi, 24(%r11)
	movq	104(%rsp), %rax
	movq	112(%rsp), %rcx
	movq	120(%rsp), %rdi
	movq	128(%rsp), %rsi
	movq	%rax, %r9
	movq	%rsi, %rax
	xorl	%ebp, %ebp
	movq	8(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rbx
	movq	16(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rbx
	movq	24(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	32(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	8(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rbx
	adoxq	%rdx, %r8
	movq	16(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	32(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbp, %rcx
	xorl	%ebp, %ebp
	movq	8(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rsi
	movq	16(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	24(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rcx
	movq	32(%rsp), %r12
	movq	%rdi, %rdx
	mulxq	%r12, %rdi, %rdx
	adcxq	%rdi, %rcx
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbp, %rdi
	xorl	%ebp, %ebp
	movq	8(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r9
	movq	16(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %rcx
	movq	24(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rcx
	adoxq	%rdx, %rdi
	movq	32(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rdx, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%rbp, %rdx
	movq	%rcx, %rax
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r10
	adoxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %rbx
	adoxq	%rax, %r8
	movq	%rcx, %rdx
	mulxq	%rdi, %rdx, %rax
	adcxq	%rdx, %r8
	adoxq	%rax, %rsi
	movq	%rcx, %rdx
	mulxq	%rbp, %rdx, %rax
	adcxq	%rdx, %rsi
	movq	$0, %rdi
	adoxq	%rax, %rdi
	adcxq	%r12, %rdi
	movq	%rcx, %rdx
	mulxq	%rdi, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%rdx, %r10
	adcxq	%rax, %rbx
	adcxq	%r9, %r8
	adcxq	%r9, %rsi
	movq	$0, %rax
	cmovb	%rcx, %rax
	addq	%rax, %r10
	adcq	%r9, %rbx
	movq	%rsi, %rcx
	movq	%r10, %rax
	movq	%r8, %r10
	xorl	%ebp, %ebp
	movq	40(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	48(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	56(%rsp), %r8
	movq	%rax, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	movq	64(%rsp), %r12
	movq	%rax, %rdx
	mulxq	%r12, %rdx, %rax
	adcxq	%rdx, %r8
	adcxq	%rbp, %rax
	xorl	%ebp, %ebp
	movq	40(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r9
	movq	48(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r8
	movq	56(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	64(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rax
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	xorl	%ebp, %ebp
	movq	40(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r8
	movq	48(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	56(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rbx
	movq	64(%rsp), %r12
	movq	%r10, %rdx
	mulxq	%r12, %r10, %rdx
	adcxq	%r10, %rbx
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%rbp, %r10
	xorl	%ebp, %ebp
	movq	40(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rax
	movq	48(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rax
	adoxq	%rdx, %rbx
	movq	56(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r15, %rdx
	adcxq	%r15, %rbx
	adoxq	%rdx, %r10
	movq	64(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rdx, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdx
	adoxq	%rcx, %rdx
	adcxq	%rbp, %rdx
	movq	%rdx, %rbp
	movq	$4294968273, %rcx
	xorl	%r12d, %r12d
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %rsi
	adoxq	%rax, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %rdx, %rax
	adcxq	%rdx, %rdi
	adoxq	%rax, %r9
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %r9
	adoxq	%rax, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %rdx, %rax
	adcxq	%rdx, %r8
	movq	$0, %r10
	adoxq	%rax, %r10
	adcxq	%r12, %r10
	movq	%rcx, %rdx
	mulxq	%r10, %rdx, %rax
	xorl	%r10d, %r10d
	adcxq	%rdx, %rsi
	adcxq	%rax, %rdi
	adcxq	%r10, %r9
	adcxq	%r10, %r8
	movq	$0, %rax
	cmovb	%rcx, %rax
	addq	%rax, %rsi
	adcq	%r10, %rdi
	movq	%rsi, 32(%r11)
	movq	%rdi, 40(%r11)
	movq	%r9, 48(%r11)
	movq	%r8, 56(%r11)
.Lpub_jac_add_mixed$5:
	movq	$1, 64(%r11)
	movq	$0, 72(%r11)
	movq	$0, 80(%r11)
	movq	$0, 88(%r11)
	movq	$0, %rax
.Lpub_jac_add_mixed$3:
	ret
.Lpub_jac_dbl_n$1:
	movq	(%r11), %rdx
	movq	%rdx, 80(%rsp)
	movq	32(%r11), %rdx
	movq	%rdx, 48(%rsp)
	movq	64(%r11), %rdx
	movq	%rdx, 16(%rsp)
	movq	8(%r11), %rdx
	movq	%rdx, 88(%rsp)
	movq	40(%r11), %rdx
	movq	%rdx, 56(%rsp)
	movq	72(%r11), %rdx
	movq	%rdx, 24(%rsp)
	movq	16(%r11), %rdx
	movq	%rdx, 96(%rsp)
	movq	48(%r11), %rdx
	movq	%rdx, 64(%rsp)
	movq	80(%r11), %rdx
	movq	%rdx, 32(%rsp)
	movq	24(%r11), %rdx
	movq	%rdx, 104(%rsp)
	movq	56(%r11), %rdx
	movq	%rdx, 72(%rsp)
	movq	88(%r11), %rdx
	movq	%rdx, 40(%rsp)
	movq	%rcx, 8(%rsp)
.Lpub_jac_dbl_n$2:
	movq	80(%rsp), %r10
	movq	88(%rsp), %r13
	movq	96(%rsp), %rsi
	movq	104(%rsp), %rcx
	movq	%r10, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r13, %rdi, %r8
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r14
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %r14
	adcxq	%rbx, %r9
	movq	%r13, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rsi, %r12, %rdx
	adcxq	%r12, %r14
	adoxq	%rdx, %r9
	movq	%rbx, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rsi, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r14, %r14
	adoxq	%r9, %r9
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rdi
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adcxq	%rdx, %r14
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r10
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r14
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rsi, %r9
	movq	%rcx, %rdx
	mulxq	%r9, %rsi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rsi, %r10
	adcxq	%rdx, %rdi
	adcxq	%r9, %r8
	adcxq	%r9, %r14
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r10
	adcq	%r9, %rdi
	movq	%r10, %rcx
	movq	%rdi, %rdx
	movq	%r8, %rsi
	movq	%r14, %r9
	movq	%rcx, %rbp
	andq	$1, %rbp
	negq	%rbp
	shrdq	$1, %rdx, %rcx
	shrdq	$1, %rsi, %rdx
	shrdq	$1, %r9, %rsi
	shrq	$1, %r9
	movq	$-2147484136, %r12
	andq	%rbp, %r12
	movq	$-1, %r13
	andq	%rbp, %r13
	movq	%r13, %rbx
	movq	$9223372036854775807, %r15
	andq	%rbp, %r15
	xorl	%ebp, %ebp
	adcxq	%r12, %rcx
	adcxq	%r13, %rdx
	adcxq	%rbx, %rsi
	adcxq	%r15, %r9
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rcx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rsi, %r8
	adcxq	%r9, %r14
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	xorl	%edx, %edx
	adcxq	%rcx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rdx, %r8
	adcxq	%rdx, %r14
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	addq	%rcx, %r10
	movq	%r10, 112(%rsp)
	movq	%rdi, 120(%rsp)
	movq	%r8, 128(%rsp)
	movq	%r14, 136(%rsp)
	movq	%rdi, %r15
	movq	%r8, %rsi
	movq	%r14, %rcx
	movq	%r10, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r15, %rdi, %r13
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %r13
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	movq	%r15, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rsi, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r9
	movq	%rbx, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rsi, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%r13, %r13
	adoxq	%r8, %r8
	adoxq	%r9, %r9
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rdi
	movq	%r15, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r13
	adcxq	%rdx, %r8
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r10
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %r13
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r13
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r8
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rsi, %r9
	movq	%rcx, %rdx
	mulxq	%r9, %rsi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rsi, %r10
	adcxq	%rdx, %rdi
	adcxq	%r9, %r13
	adcxq	%r9, %r8
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r10
	adcq	%r9, %rdi
	movq	%r10, 144(%rsp)
	movq	%rdi, 152(%rsp)
	movq	%r13, 160(%rsp)
	movq	%r8, 168(%rsp)
	movq	48(%rsp), %r10
	movq	56(%rsp), %r13
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rcx
	movq	%r10, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r13, %rdi, %r8
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r14
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %r9
	adcxq	%rdx, %r14
	adcxq	%rbx, %r9
	movq	%r13, %rbx
	xorl	%ebp, %ebp
	movq	%rbx, %rdx
	mulxq	%rsi, %r12, %rdx
	adcxq	%r12, %r14
	adoxq	%rdx, %r9
	movq	%rbx, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%rbp, %rbx
	movq	%rsi, %rdx
	xorl	%ebp, %ebp
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r14, %r14
	adoxq	%r9, %r9
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rdi
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adcxq	%rdx, %r14
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adcxq	%rdx, %rbx
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rcx
	xorl	%esi, %esi
	movq	%rcx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r10
	adoxq	%rdx, %rdi
	movq	%rcx, %rdx
	mulxq	%rbx, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %r8
	movq	%rcx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %r14
	movq	%rcx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %r14
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rsi, %r9
	movq	%rcx, %rdx
	mulxq	%r9, %rsi, %rdx
	xorl	%r9d, %r9d
	adcxq	%rsi, %r10
	adcxq	%rdx, %rdi
	adcxq	%r9, %r8
	adcxq	%r9, %r14
	movq	$0, %rdx
	cmovb	%rcx, %rdx
	addq	%rdx, %r10
	adcq	%r9, %rdi
	movq	%r8, %rcx
	movq	%r14, %rbx
	movq	%r10, 176(%rsp)
	movq	%rdi, 184(%rsp)
	movq	%rcx, 192(%rsp)
	movq	%rbx, 200(%rsp)
	movq	%rdi, %r13
	movq	%r10, %r9
	xorl	%ebp, %ebp
	movq	%r9, %rdx
	mulxq	%r13, %rdi, %r8
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbx, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r9
	movq	%r13, %r15
	xorl	%ebp, %ebp
	movq	%r15, %rdx
	mulxq	%rcx, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	%r15, %rdx
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %r9
	movq	$0, %r14
	adoxq	%rdx, %r14
	adcxq	%rbp, %r14
	movq	%rcx, %rdx
	xorl	%ebp, %ebp
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %r14
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r12
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%rsi, %rsi
	adoxq	%r9, %r9
	adoxq	%r14, %r14
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r12
	movq	%r10, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%rdx, %rdi
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adcxq	%rdx, %rsi
	movq	%rcx, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %r9
	adcxq	%rcx, %r14
	movq	%rbx, %rdx
	mulxq	%rbx, %rdx, %rcx
	adcxq	%rdx, %rbp
	adcxq	%rcx, %r12
	movq	$4294968273, %rbx
	xorl	%ecx, %ecx
	movq	%rbx, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r10
	adoxq	%rdx, %rdi
	movq	%rbx, %rdx
	mulxq	%r14, %r9, %rdx
	adcxq	%r9, %rdi
	adoxq	%rdx, %r8
	movq	%rbx, %rdx
	mulxq	%rbp, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %rsi
	movq	%rbx, %rdx
	mulxq	%r12, %r9, %rdx
	adcxq	%r9, %rsi
	movq	$0, %r9
	adoxq	%rdx, %r9
	adcxq	%rcx, %r9
	movq	%rbx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%r9d, %r9d
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%r9, %r8
	adcxq	%r9, %rsi
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	addq	%rcx, %r10
	adcq	%r9, %rdi
	movq	%r10, 208(%rsp)
	movq	%rdi, 216(%rsp)
	movq	%r8, 224(%rsp)
	movq	%rsi, 232(%rsp)
	movq	80(%rsp), %rcx
	movq	88(%rsp), %rdx
	movq	96(%rsp), %rbp
	movq	104(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	176(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	184(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	192(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	200(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	176(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	184(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	192(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	200(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	176(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	184(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	192(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	200(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	176(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	184(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	192(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	200(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 176(%rsp)
	movq	%rdi, 184(%rsp)
	movq	%r8, 192(%rsp)
	movq	%rsi, 200(%rsp)
	movq	48(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	64(%rsp), %rbp
	movq	72(%rsp), %r13
	movq	%rcx, %r9
	movq	%rdx, %rcx
	xorl	%ebx, %ebx
	movq	16(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	24(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	32(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	40(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	16(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	24(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	32(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	40(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	16(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	32(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	16(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	24(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	32(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	40(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	%r10, 16(%rsp)
	movq	%rdi, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%rsi, 40(%rsp)
	movq	176(%rsp), %rcx
	movq	184(%rsp), %rdx
	movq	192(%rsp), %rsi
	movq	200(%rsp), %r9
	movq	$4294968273, %r8
	xorl	%edi, %edi
	adcxq	%rcx, %rcx
	adcxq	%rdx, %rdx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	movq	$0, %r10
	cmovb	%r8, %r10
	xorl	%edi, %edi
	adcxq	%r10, %rcx
	adcxq	%rdi, %rdx
	adcxq	%rdi, %rsi
	adcxq	%rdi, %r9
	movq	$0, %r10
	cmovb	%r8, %r10
	addq	%r10, %rcx
	movq	144(%rsp), %r13
	movq	152(%rsp), %rdi
	movq	160(%rsp), %r8
	movq	168(%rsp), %r10
	movq	$4294968273, %rbx
	movq	$0, %rbp
	subq	%rcx, %r13
	sbbq	%rdx, %rdi
	sbbq	%rsi, %r8
	sbbq	%r9, %r10
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r13
	sbbq	%rbp, %rdi
	sbbq	%rbp, %r8
	sbbq	%rbp, %r10
	movq	$0, %rcx
	cmovb	%rbx, %rcx
	subq	%rcx, %r13
	movq	%r13, 80(%rsp)
	movq	%rdi, 88(%rsp)
	movq	%r8, 96(%rsp)
	movq	%r10, 104(%rsp)
	movq	%r13, %rcx
	movq	176(%rsp), %rsi
	movq	%rdi, %rdx
	movq	184(%rsp), %rdi
	movq	%r8, %rbx
	movq	192(%rsp), %r8
	movq	200(%rsp), %r9
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %rsi
	sbbq	%rdx, %rdi
	sbbq	%rbx, %r8
	sbbq	%r10, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %rsi
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %r9
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %rsi
	movq	%rdi, %rcx
	movq	%r8, %rbp
	movq	%r9, %r13
	movq	%rsi, %r9
	xorl	%ebx, %ebx
	movq	112(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %rdi
	movq	120(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	128(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	136(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	112(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	120(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	128(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	136(%rsp), %r12
	movq	%rcx, %rdx
	mulxq	%r12, %rcx, %rdx
	adcxq	%rcx, %r9
	movq	$0, %rcx
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	xorl	%ebx, %ebx
	movq	112(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	120(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	128(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	136(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%rbx, %rbp
	xorl	%ebx, %ebx
	movq	112(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	120(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %rcx
	movq	128(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rcx
	adoxq	%rdx, %rbp
	movq	136(%rsp), %r12
	movq	%r13, %rdx
	mulxq	%r12, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rbx, %rdx
	movq	%r9, %r12
	movq	%rcx, %r13
	movq	%rdx, %rcx
	movq	$4294968273, %r9
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rdi
	movq	%r9, %rdx
	mulxq	%r13, %r12, %rdx
	adcxq	%r12, %rdi
	adoxq	%rdx, %r8
	movq	%r9, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %rsi
	movq	%r9, %rdx
	mulxq	%rcx, %rdx, %rcx
	adcxq	%rdx, %rsi
	movq	$0, %rbp
	adoxq	%rcx, %rbp
	adcxq	%rbx, %rbp
	movq	%r9, %rdx
	mulxq	%rbp, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%rdx, %r10
	adcxq	%rcx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%r9, %rcx
	addq	%rcx, %r10
	adcq	%rbx, %rdi
	movq	208(%rsp), %rcx
	movq	216(%rsp), %rdx
	movq	224(%rsp), %r9
	movq	232(%rsp), %rbx
	movq	$4294968273, %rbp
	movq	$0, %r12
	subq	%rcx, %r10
	sbbq	%rdx, %rdi
	sbbq	%r9, %r8
	sbbq	%rbx, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	sbbq	%r12, %rdi
	sbbq	%r12, %r8
	sbbq	%r12, %rsi
	movq	$0, %rcx
	cmovb	%rbp, %rcx
	subq	%rcx, %r10
	movq	%r10, 48(%rsp)
	movq	%rdi, 56(%rsp)
	movq	%r8, 64(%rsp)
	movq	%rsi, 72(%rsp)
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
	cmpq	$0, %rcx
	jnbe	.Lpub_jac_dbl_n$2
	movq	80(%rsp), %rcx
	movq	%rcx, (%r11)
	movq	48(%rsp), %rcx
	movq	%rcx, 32(%r11)
	movq	16(%rsp), %rcx
	movq	%rcx, 64(%r11)
	movq	88(%rsp), %rcx
	movq	%rcx, 8(%r11)
	movq	56(%rsp), %rcx
	movq	%rcx, 40(%r11)
	movq	24(%rsp), %rcx
	movq	%rcx, 72(%r11)
	movq	96(%rsp), %rcx
	movq	%rcx, 16(%r11)
	movq	64(%rsp), %rcx
	movq	%rcx, 48(%r11)
	movq	32(%rsp), %rcx
	movq	%rcx, 80(%r11)
	movq	104(%rsp), %rcx
	movq	%rcx, 24(%r11)
	movq	72(%rsp), %rcx
	movq	%rcx, 56(%r11)
	movq	40(%rsp), %rcx
	movq	%rcx, 88(%r11)
	ret
.Lpub_wnaf_encode_128$1:
	movq	$0, %rsi
	movq	$0, %rdi
	movq	%rax, %r8
	shrq	$1, %r8
	movq	%rax, %r9
	decq	%r9
	movq	$0, %r10
	jmp 	.Lpub_wnaf_encode_128$2
.Lpub_wnaf_encode_128$3:
	movq	%rbx, %r12
	andq	$1, %r12
	cmpq	$0, %r12
	jne 	.Lpub_wnaf_encode_128$4
	movw	$0, %r13w
	movw	%r13w, (%rdx,%rdi,2)
	jmp 	.Lpub_wnaf_encode_128$5
.Lpub_wnaf_encode_128$4:
	movq	%rbx, %r12
	andq	%r9, %r12
	cmpq	%r8, %r12
	jnb 	.Lpub_wnaf_encode_128$6
	movw	%r12w, %r13w
	movw	%r13w, (%rdx,%rdi,2)
	subq	%r12, %rbx
	jmp 	.Lpub_wnaf_encode_128$5
.Lpub_wnaf_encode_128$6:
	subq	%rax, %r12
	movw	%r12w, %r13w
	movw	%r13w, (%rdx,%rdi,2)
	negq	%r12
	addq	%r12, %rbx
	adcq	%r10, %rbp
	adcq	%r10, %rsi
.Lpub_wnaf_encode_128$7:
.Lpub_wnaf_encode_128$5:
	shrdq	$1, %rbp, %rbx
	shrdq	$1, %rsi, %rbp
	shrq	$1, %rsi
	incq	%rdi
.Lpub_wnaf_encode_128$2:
	movq	%rbx, %r12
	orq 	%rbp, %r12
	orq 	%rsi, %r12
	cmpq	$0, %r12
	jne 	.Lpub_wnaf_encode_128$3
	ret
.Lpub_glv_split_fn$1:
	movq	(%rdx), %rax
	movq	%rax, 16(%rsp)
	movq	8(%rdx), %rbx
	movq	%rbx, 24(%rsp)
	movq	16(%rdx), %rdi
	movq	%rdi, 32(%rsp)
	movq	24(%rdx), %rdx
	movq	%rdx, 40(%rsp)
	movq	$-1687969588364726223, %r8
	movq	%r8, 48(%rsp)
	movq	$4443515802769476223, %r8
	movq	%r8, 56(%rsp)
	movq	$-1698823648040391915, %r8
	movq	%r8, 64(%rsp)
	movq	$3496713202691238861, %r8
	movq	%r8, 72(%rsp)
	movq	%rax, %r9
	movq	%rdx, %rax
	xorl	%ebp, %ebp
	movq	48(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rsi, %r8
	movq	56(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r10
	adcxq	%rdx, %r8
	movq	64(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r10
	movq	72(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	movq	56(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r10
	adoxq	%rdx, %rsi
	movq	64(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %r9
	movq	72(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rsi
	movq	56(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %r9
	movq	64(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r9
	adoxq	%rdx, %r8
	movq	72(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	56(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adoxq	%rdx, %r8
	movq	64(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adoxq	%rdx, %rdi
	movq	72(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%r10, %rdx
	shrq	$63, %r8
	movq	%rdi, %r9
	movq	%rdx, %rax
	addq	%r8, %r9
	adcq	%r10, %rax
	movq	$8022177200260244675, %rsi
	movq	$-1998614352016537560, %rdi
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %r8
	movq	%r9, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adoxq	%rdx, %r9
	movq	%rax, %rdx
	mulxq	%rdi, %rdx, %rax
	adcxq	%rdx, %r9
	movq	$0, %rsi
	adoxq	%rax, %rsi
	adcxq	%rbx, %rsi
	movq	%r10, 80(%rsp)
	movq	%r8, 88(%rsp)
	movq	%r9, 96(%rsp)
	movq	%rsi, 104(%rsp)
	movq	16(%rsp), %rax
	movq	24(%rsp), %rbx
	movq	32(%rsp), %rdi
	movq	40(%rsp), %rdx
	movq	$1545214808910233457, %rsi
	movq	%rsi, 48(%rsp)
	movq	$2455034284347819718, %rsi
	movq	%rsi, 56(%rsp)
	movq	$8022177200260244676, %rsi
	movq	%rsi, 64(%rsp)
	movq	$-1998614352016537560, %rsi
	movq	%rsi, 72(%rsp)
	movq	%rax, %r9
	movq	%rdx, %rax
	xorl	%ebp, %ebp
	movq	48(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rsi, %r8
	movq	56(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %r10
	adcxq	%rdx, %r8
	movq	64(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r10
	movq	72(%rsp), %r12
	movq	%r9, %rdx
	mulxq	%r12, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r9
	xorl	%ebp, %ebp
	movq	48(%rsp), %r12
	movq	%rbx, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r8
	adoxq	%rdx, %r10
	movq	56(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r10
	adoxq	%rdx, %rsi
	movq	64(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %r9
	movq	72(%rsp), %r8
	movq	%rbx, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r10
	adoxq	%rdx, %rsi
	movq	56(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %r9
	movq	64(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %r9
	adoxq	%rdx, %r8
	movq	72(%rsp), %r10
	movq	%rdi, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %r9
	movq	56(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adoxq	%rdx, %r8
	movq	64(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adoxq	%rdx, %rdi
	movq	72(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%r10, %rdx
	shrq	$63, %r8
	movq	%rdi, %r9
	movq	%rdx, %rax
	addq	%r8, %r9
	adcq	%r10, %rax
	movq	$-1698823648040391915, %rsi
	movq	$3496713202691238861, %rdi
	xorl	%ebx, %ebx
	movq	%r9, %rdx
	mulxq	%rsi, %r10, %r8
	movq	%r9, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r8
	adcxq	%rbx, %r9
	xorl	%ebx, %ebx
	movq	%rax, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adoxq	%rdx, %r9
	movq	%rax, %rdx
	mulxq	%rdi, %rax, %rdx
	adcxq	%rax, %r9
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%rbx, %rax
	movq	80(%rsp), %rdx
	movq	88(%rsp), %rsi
	movq	96(%rsp), %rdi
	movq	104(%rsp), %rbx
	movq	%rdx, %rbp
	subq	%r10, %rbp
	movq	%rsi, %rbp
	sbbq	%r8, %rbp
	sbbq	%r9, %rdi
	sbbq	%rax, %rbx
	movq	$0, %rax
	movq	$1, %rdi
	cmovb	%rdi, %rax
	movq	$-2377172193522762382, %rdi
	movq	%rdi, 48(%rsp)
	movq	$1310022930574435960, %rdi
	movq	%rdi, 56(%rsp)
	movq	$-6546514211138018214, %rdi
	movq	%rdi, 64(%rsp)
	movq	$6008836872998760672, %rdi
	movq	%rdi, 72(%rsp)
	cmpq	$0, %rax
	jne 	.Lpub_glv_split_fn$7
	movq	$0, %rax
	subq	%r10, %rdx
	sbbq	%r8, %rsi
	movq	%rax, 8(%rsp)
	movq	%rax, 24(%rcx)
	movq	%rdx, 32(%rcx)
	movq	%rsi, 40(%rcx)
	movq	%rdx, 112(%rsp)
	movq	%rsi, 120(%rsp)
	movq	$0, 128(%rsp)
	movq	$0, 136(%rsp)
	jmp 	.Lpub_glv_split_fn$8
.Lpub_glv_split_fn$7:
	movq	$1, %rax
	subq	%rdx, %r10
	sbbq	%rsi, %r8
	movq	%rax, 8(%rsp)
	movq	%rax, 24(%rcx)
	movq	%r10, 32(%rcx)
	movq	%r8, 40(%rcx)
	movq	%r10, 112(%rsp)
	movq	%r8, 120(%rsp)
	movq	$0, 128(%rsp)
	movq	$0, 136(%rsp)
.Lpub_glv_split_fn$8:
	leaq	144(%rsp), %rbx
	leaq	112(%rsp), %rsi
	leaq	48(%rsp), %r9
	leaq	-32(%rsp), %rsp
	call	.Lfn_mul_pub_fn$1
.Lpub_glv_split_fn$6:
	leaq	32(%rsp), %rsp
	movq	16(%rsp), %rax
	movq	144(%rsp), %r10
	movq	24(%rsp), %rdx
	movq	152(%rsp), %r8
	movq	32(%rsp), %rsi
	movq	160(%rsp), %r9
	movq	40(%rsp), %rdi
	movq	168(%rsp), %rbx
	movq	8(%rsp), %rbp
	cmpq	$0, %rbp
	jne 	.Lpub_glv_split_fn$4
	movq	$0, %rbp
	movq	$4624529908474429119, %r12
	movq	$4994812053365940164, %r13
	movq	$1, %r14
	subq	%r10, %rax
	sbbq	%r8, %rdx
	sbbq	%r9, %rsi
	sbbq	%rbx, %rdi
	movq	$0, %r8
	cmovb	%r12, %r8
	movq	$0, %r9
	cmovb	%r13, %r9
	movq	$0, %r10
	cmovb	%r14, %r10
	subq	%r8, %rax
	sbbq	%r9, %rdx
	sbbq	%r10, %rsi
	sbbq	%rbp, %rdi
	movq	%rax, %r10
	movq	%rdx, %r9
	movq	%rsi, %r8
	movq	%rdi, %r12
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	xorl	%r15d, %r15d
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r14, %r8
	adcxq	%r15, %r12
	cmovb	%r10, %rax
	cmovb	%r9, %rdx
	cmovb	%r8, %rsi
	cmovb	%r12, %rdi
	movq	%rax, 80(%rsp)
	movq	%rdx, 88(%rsp)
	movq	%rsi, 96(%rsp)
	movq	%rdi, 104(%rsp)
	jmp 	.Lpub_glv_split_fn$5
.Lpub_glv_split_fn$4:
	xorl	%ebp, %ebp
	adcxq	%r10, %rax
	adcxq	%r8, %rdx
	adcxq	%r9, %rsi
	adcxq	%rbx, %rdi
	movq	$4624529908474429119, %r8
	movq	$4994812053365940164, %r9
	movq	$1, %r10
	movq	$0, %r12
	cmovb	%r8, %r12
	movq	$0, %r8
	cmovb	%r9, %r8
	movq	$0, %r9
	cmovb	%r10, %r9
	xorl	%r10d, %r10d
	adcxq	%r12, %rax
	adcxq	%r8, %rdx
	adcxq	%r9, %rsi
	adcxq	%r10, %rdi
	movq	%rax, %r10
	movq	%rdx, %r9
	movq	%rsi, %r8
	movq	%rdi, %r12
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	xorl	%r15d, %r15d
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r14, %r8
	adcxq	%r15, %r12
	cmovb	%r10, %rax
	cmovb	%r9, %rdx
	cmovb	%r8, %rsi
	cmovb	%r12, %rdi
	movq	%rax, 80(%rsp)
	movq	%rdx, 88(%rsp)
	movq	%rsi, 96(%rsp)
	movq	%rdi, 104(%rsp)
.Lpub_glv_split_fn$5:
	movq	$-2312264954237214560, %rax
	movq	$6725966010171805725, %rdx
	movq	$-1, %rsi
	movq	$9223372036854775807, %rdi
	movq	80(%rsp), %r10
	movq	88(%rsp), %r9
	movq	96(%rsp), %rbx
	movq	104(%rsp), %rbp
	subq	%r10, %rax
	sbbq	%r9, %rdx
	sbbq	%rbx, %rsi
	sbbq	%rbp, %rdi
	movq	$0, %rax
	movq	$1, %rdx
	cmovb	%rdx, %rax
	cmpq	$0, %rax
	jne 	.Lpub_glv_split_fn$2
	movq	$0, %rax
	movq	%rax, (%rcx)
	movq	%r10, 8(%rcx)
	movq	%r9, 16(%rcx)
	jmp 	.Lpub_glv_split_fn$3
.Lpub_glv_split_fn$2:
	movq	$1, %rax
	movq	$0, %rdx
	movq	$0, %rsi
	movq	$0, %rdi
	movq	$0, %r8
	movq	$0, %r12
	movq	$4624529908474429119, %r13
	movq	$4994812053365940164, %r14
	movq	$1, %r15
	subq	%r10, %rdx
	sbbq	%r9, %rsi
	sbbq	%rbx, %rdi
	sbbq	%rbp, %r8
	movq	$0, %r9
	cmovb	%r13, %r9
	movq	$0, %r10
	cmovb	%r14, %r10
	movq	$0, %rbx
	cmovb	%r15, %rbx
	subq	%r9, %rdx
	sbbq	%r10, %rsi
	sbbq	%rbx, %rdi
	sbbq	%r12, %r8
	movq	%rdx, %r10
	movq	%rsi, %r9
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	xorl	%r12d, %r12d
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r14, %rdi
	adcxq	%r12, %r8
	cmovb	%r10, %rdx
	cmovb	%r9, %rsi
	movq	%rax, (%rcx)
	movq	%rdx, 8(%rcx)
	movq	%rsi, 16(%rcx)
.Lpub_glv_split_fn$3:
	ret
.Lpub_modinv62_fn$1:
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	cmpq	$0, %rdi
	je  	.Lpub_modinv62_fn$15
	movq	$4598842128380346689, %rdi
	movq	%rdi, 352(%rsp)
	movq	$3079181878673178862, %rdi
	movq	%rdi, 360(%rsp)
	movq	$4611686018427387883, %rdi
	movq	%rdi, 368(%rsp)
	movq	$4611686018427387903, %rdi
	movq	%rdi, 376(%rsp)
	movq	$255, 384(%rsp)
	movq	$3815112494326173377, %rdi
	movq	%rdi, 392(%rsp)
	movq	%rax, %r10
	movq	%rcx, %rdi
	movq	%rdx, %r8
	movq	%rsi, %r12
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	xorl	%r15d, %r15d
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdi
	adcxq	%r14, %r8
	adcxq	%r15, %r12
	cmovb	%r10, %rax
	cmovb	%rdi, %rcx
	cmovb	%r8, %rdx
	cmovb	%r12, %rsi
	movq	%rax, (%r9)
	movq	%rcx, 8(%r9)
	movq	%rdx, 16(%r9)
	movq	%rsi, 24(%r9)
	jmp 	.Lpub_modinv62_fn$16
.Lpub_modinv62_fn$15:
	movq	$4611686014132419631, %rdi
	movq	%rdi, 352(%rsp)
	movq	$4611686018427387903, %rdi
	movq	%rdi, 360(%rsp)
	movq	$4611686018427387903, %rdi
	movq	%rdi, 368(%rsp)
	movq	$4611686018427387903, %rdi
	movq	%rdi, 376(%rsp)
	movq	$255, 384(%rsp)
	movq	$2866531139136965327, %rdi
	movq	%rdi, 392(%rsp)
	movq	%rax, %r10
	movq	%rcx, %rdi
	movq	%rdx, %r8
	movq	%rsi, %r12
	movq	$4294968273, %rbx
	xorl	%ebp, %ebp
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdi
	adcxq	%rbp, %r8
	adcxq	%rbp, %r12
	cmovb	%r10, %rax
	cmovb	%rdi, %rcx
	cmovb	%r8, %rdx
	cmovb	%r12, %rsi
	movq	%rax, (%r9)
	movq	%rcx, 8(%r9)
	movq	%rdx, 16(%r9)
	movq	%rsi, 24(%r9)
.Lpub_modinv62_fn$16:
	movq	(%r9), %rcx
	movq	8(%r9), %rdx
	movq	16(%r9), %rdi
	movq	24(%r9), %rsi
	movq	%rcx, %rax
	orq 	%rdx, %rax
	orq 	%rdi, %rax
	orq 	%rsi, %rax
	cmpq	$0, %rax
	je  	.Lpub_modinv62_fn$2
	movq	$4611686018427387903, %r8
	movq	%rcx, %r10
	andq	%r8, %r10
	movq	%r10, 32(%rsp)
	shrq	$62, %rcx
	movq	%rdx, %r10
	shlq	$2, %r10
	orq 	%r10, %rcx
	andq	%r8, %rcx
	movq	%rcx, 40(%rsp)
	shrq	$60, %rdx
	movq	%rdi, %r10
	shlq	$4, %r10
	orq 	%r10, %rdx
	andq	%r8, %rdx
	movq	%rdx, 48(%rsp)
	shrq	$58, %rdi
	movq	%rsi, %r10
	shlq	$6, %r10
	orq 	%r10, %rdi
	andq	%r8, %rdi
	movq	%rdi, 56(%rsp)
	shrq	$56, %rsi
	movq	%rsi, 64(%rsp)
	movq	352(%rsp), %rcx
	movq	%rcx, 72(%rsp)
	movq	360(%rsp), %rcx
	movq	%rcx, 80(%rsp)
	movq	368(%rsp), %rcx
	movq	%rcx, 88(%rsp)
	movq	376(%rsp), %rcx
	movq	%rcx, 96(%rsp)
	movq	384(%rsp), %rcx
	movq	%rcx, 104(%rsp)
	movq	$0, 112(%rsp)
	movq	$0, 120(%rsp)
	movq	$0, 128(%rsp)
	movq	$0, 136(%rsp)
	movq	$0, 144(%rsp)
	movq	$1, 152(%rsp)
	movq	$0, 160(%rsp)
	movq	$0, 168(%rsp)
	movq	$0, 176(%rsp)
	movq	$0, 184(%rsp)
	movq	$-1, %rcx
	movq	%rcx, 8(%rsp)
	jmp 	.Lpub_modinv62_fn$4
.Lpub_modinv62_fn$5:
	movq	8(%rsp), %rax
	movq	72(%rsp), %rbp
	movq	32(%rsp), %rbx
	movq	$1, %rsi
	movq	$0, %r8
	movq	$0, %r10
	movq	$1, %rdx
	movq	$62, %rdi
	jmp 	.Lpub_modinv62_fn$6
.Lpub_modinv62_fn$7:
	cmpq	$0, %rbx
	je  	.Lpub_modinv62_fn$12
	tzcntq	%rbx, %r12
	cmpq	%rdi, %r12
	jbe 	.Lpub_modinv62_fn$13
	movq	%rdi, %r12
.Lpub_modinv62_fn$14:
	jmp 	.Lpub_modinv62_fn$13
.Lpub_modinv62_fn$12:
	movq	%rdi, %r12
.Lpub_modinv62_fn$13:
	movb	%r12b, %cl
	shrq	%cl, %rbx
	shlq	%cl, %rsi
	shlq	%cl, %r8
	subq	%r12, %rax
	subq	%r12, %rdi
	cmpq	$0, %rdi
	jbe 	.Lpub_modinv62_fn$6
	cmpq	$0, %rax
	jnl 	.Lpub_modinv62_fn$11
	negq	%rax
	movq	%rbp, %rcx
	movq	%rbx, %rbp
	negq	%rcx
	movq	%rcx, %rbx
	movq	%rsi, %rcx
	movq	%r10, %rsi
	negq	%rcx
	movq	%rcx, %r10
	movq	%r8, %rcx
	movq	%rdx, %r8
	negq	%rcx
	movq	%rcx, %rdx
.Lpub_modinv62_fn$11:
	movq	%rax, %rcx
	incq	%rcx
	cmpq	%rdi, %rcx
	jbe 	.Lpub_modinv62_fn$10
	movq	%rdi, %rcx
.Lpub_modinv62_fn$10:
	cmpq	$6, %rcx
	jbe 	.Lpub_modinv62_fn$9
	movq	$6, %rcx
.Lpub_modinv62_fn$9:
	movq	$64, %r12
	subq	%rcx, %r12
	movb	%r12b, %cl
	movq	$-1, %r12
	shrq	%cl, %r12
	movq	%rbp, %rcx
	imulq	%rbp, %rcx
	addq	$-2, %rcx
	imulq	%rbp, %rcx
	imulq	%rbx, %rcx
	andq	%r12, %rcx
	movq	%rbp, %r12
	imulq	%rcx, %r12
	addq	%r12, %rbx
	movq	%rsi, %r12
	imulq	%rcx, %r12
	addq	%r12, %r10
	movq	%r8, %r12
	imulq	%rcx, %r12
	addq	%r12, %rdx
.Lpub_modinv62_fn$8:
.Lpub_modinv62_fn$6:
	cmpq	$0, %rdi
	jnbe	.Lpub_modinv62_fn$7
	movq	%rax, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%rdx, 24(%rsp)
	movq	144(%rsp), %rax
	sarq	$63, %rax
	movq	184(%rsp), %rcx
	sarq	$63, %rcx
	movq	%rsi, %rdx
	andq	%rax, %rdx
	movq	%r8, %rax
	andq	%rcx, %rax
	addq	%rax, %rdx
	movq	112(%rsp), %rax
	imulq	%rsi, %rax
	movq	152(%rsp), %rcx
	imulq	%r8, %rcx
	addq	%rcx, %rax
	movq	392(%rsp), %rcx
	imulq	%rcx, %rax
	addq	%rdx, %rax
	movq	$4611686018427387903, %rdi
	andq	%rdi, %rax
	movq	%rdx, %rcx
	subq	%rax, %rcx
	movq	$0, %r10
	movq	$0, %rax
	movq	112(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	152(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	352(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	120(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	160(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	360(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 192(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	128(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	168(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	368(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 200(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	136(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	176(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	376(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 208(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	144(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	movq	%rbx, %r13
	andq	%rbp, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%rsi, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	184(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%rbx, %r13
	andq	%rbp, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%r8, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	384(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	sarq	$63, %rcx
	andq	%rcx, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 216(%rsp)
	shrdq	$62, %r10, %rax
	movq	%rax, 224(%rsp)
	movq	$4611686018427387903, %rdi
	movq	$0, %r10
	movq	$0, %rax
	movq	72(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	32(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	80(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	40(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 232(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	88(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	48(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 240(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	96(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	56(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 248(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	104(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	movq	%rcx, %rbx
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rcx
	andq	%rcx, %rsi
	subq	%rsi, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	64(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %rsi, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%rcx, %rbx
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rcx
	andq	%rcx, %r8
	subq	%r8, %rdx
	addq	%rsi, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 256(%rsp)
	shrdq	$62, %r10, %rax
	movq	%rax, 264(%rsp)
	movq	16(%rsp), %r8
	movq	24(%rsp), %rsi
	movq	144(%rsp), %rax
	sarq	$63, %rax
	movq	184(%rsp), %rcx
	sarq	$63, %rcx
	movq	%r8, %rdx
	andq	%rax, %rdx
	movq	%rsi, %rax
	andq	%rcx, %rax
	addq	%rax, %rdx
	movq	112(%rsp), %rax
	imulq	%r8, %rax
	movq	152(%rsp), %rcx
	imulq	%rsi, %rcx
	addq	%rcx, %rax
	movq	392(%rsp), %rcx
	imulq	%rcx, %rax
	addq	%rdx, %rax
	movq	$4611686018427387903, %rdi
	andq	%rdi, %rax
	movq	%rdx, %rcx
	subq	%rax, %rcx
	movq	$0, %r10
	movq	$0, %rax
	movq	112(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	152(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	352(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	120(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	160(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	360(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 272(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	128(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	168(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	368(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 280(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	136(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	176(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	376(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rcx, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rdx
	andq	%rdi, %rdx
	movq	%rdx, 288(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	144(%rsp), %rbx
	movq	%r8, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%rbx, %r13
	andq	%rbp, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%r8, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	184(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	movq	%rbx, %r13
	andq	%rbp, %r13
	subq	%r13, %rdx
	sarq	$63, %rbx
	movq	%rsi, %r13
	andq	%rbx, %r13
	subq	%r13, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	384(%rsp), %rbx
	movq	%rcx, %rdx
	mulxq	%rbx, %r12, %rdx
	sarq	$63, %rcx
	andq	%rcx, %rbx
	subq	%rbx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 296(%rsp)
	shrdq	$62, %r10, %rax
	movq	%rax, 304(%rsp)
	movq	$4611686018427387903, %rdi
	movq	$0, %r10
	movq	$0, %rax
	movq	72(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	32(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	80(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	40(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 312(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	88(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	48(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 320(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	96(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	56(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %rcx
	subq	%rcx, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 328(%rsp)
	shrdq	$62, %r10, %rax
	sarq	$62, %r10
	movq	104(%rsp), %rcx
	movq	%r8, %rdx
	mulxq	%rcx, %r12, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%rcx, %rbx
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rcx
	andq	%rcx, %r8
	subq	%r8, %rdx
	addq	%r12, %rax
	adcq	%rdx, %r10
	movq	64(%rsp), %rcx
	movq	%rsi, %rdx
	mulxq	%rcx, %r8, %rdx
	movq	%rsi, %rbp
	sarq	$63, %rbp
	movq	%rcx, %rbx
	andq	%rbp, %rbx
	subq	%rbx, %rdx
	sarq	$63, %rcx
	andq	%rcx, %rsi
	subq	%rsi, %rdx
	addq	%r8, %rax
	adcq	%rdx, %r10
	movq	%rax, %rcx
	andq	%rdi, %rcx
	movq	%rcx, 336(%rsp)
	shrdq	$62, %r10, %rax
	movq	%rax, 344(%rsp)
	movq	$0, %rax
	movq	192(%rsp), %rcx
	movq	%rcx, 112(%rsp)
	movq	272(%rsp), %rcx
	movq	%rcx, 152(%rsp)
	movq	232(%rsp), %rcx
	movq	%rcx, 72(%rsp)
	movq	312(%rsp), %rcx
	movq	%rcx, 32(%rsp)
	orq 	%rcx, %rax
	movq	200(%rsp), %rcx
	movq	%rcx, 120(%rsp)
	movq	280(%rsp), %rcx
	movq	%rcx, 160(%rsp)
	movq	240(%rsp), %rcx
	movq	%rcx, 80(%rsp)
	movq	320(%rsp), %rcx
	movq	%rcx, 40(%rsp)
	orq 	%rcx, %rax
	movq	208(%rsp), %rcx
	movq	%rcx, 128(%rsp)
	movq	288(%rsp), %rcx
	movq	%rcx, 168(%rsp)
	movq	248(%rsp), %rcx
	movq	%rcx, 88(%rsp)
	movq	328(%rsp), %rcx
	movq	%rcx, 48(%rsp)
	orq 	%rcx, %rax
	movq	216(%rsp), %rcx
	movq	%rcx, 136(%rsp)
	movq	296(%rsp), %rcx
	movq	%rcx, 176(%rsp)
	movq	256(%rsp), %rcx
	movq	%rcx, 96(%rsp)
	movq	336(%rsp), %rcx
	movq	%rcx, 56(%rsp)
	orq 	%rcx, %rax
	movq	224(%rsp), %rcx
	movq	%rcx, 144(%rsp)
	movq	304(%rsp), %rcx
	movq	%rcx, 184(%rsp)
	movq	264(%rsp), %rcx
	movq	%rcx, 104(%rsp)
	movq	344(%rsp), %rcx
	movq	%rcx, 64(%rsp)
	orq 	%rcx, %rax
.Lpub_modinv62_fn$4:
	cmpq	$0, %rax
	jne 	.Lpub_modinv62_fn$5
	movq	112(%rsp), %r10
	movq	120(%rsp), %rcx
	movq	128(%rsp), %rdx
	movq	136(%rsp), %rsi
	movq	144(%rsp), %rax
	movq	$4611686018427387903, %rdi
	movq	%rax, %r8
	sarq	$63, %r8
	movq	352(%rsp), %rbx
	andq	%r8, %rbx
	addq	%rbx, %r10
	movq	%r10, %rbx
	andq	%rdi, %rbx
	shrq	$62, %r10
	movq	360(%rsp), %rbp
	andq	%r8, %rbp
	addq	%rcx, %r10
	addq	%rbp, %r10
	movq	%r10, %rcx
	andq	%rdi, %rcx
	shrq	$62, %r10
	movq	368(%rsp), %r13
	andq	%r8, %r13
	addq	%rdx, %r10
	addq	%r13, %r10
	movq	%r10, %rdx
	andq	%rdi, %rdx
	shrq	$62, %r10
	movq	376(%rsp), %r12
	andq	%r8, %r12
	addq	%rsi, %r10
	addq	%r12, %r10
	movq	%r10, %rsi
	andq	%rdi, %rsi
	shrq	$62, %r10
	movq	384(%rsp), %rbp
	andq	%r8, %rbp
	addq	%r10, %rax
	addq	%rbp, %rax
	movq	104(%rsp), %r8
	sarq	$63, %r8
	movq	%r8, %r10
	notq	%r10
	movq	$0, %rbp
	subq	%rbx, %rbp
	movq	%rbp, %r12
	andq	%rdi, %r12
	sarq	$63, %rbp
	andq	%r10, %rbx
	andq	%r8, %r12
	orq 	%r12, %rbx
	subq	%rcx, %rbp
	movq	%rbp, %r12
	andq	%rdi, %r12
	sarq	$63, %rbp
	andq	%r10, %rcx
	andq	%r8, %r12
	orq 	%r12, %rcx
	subq	%rdx, %rbp
	movq	%rbp, %r12
	andq	%rdi, %r12
	sarq	$63, %rbp
	andq	%r10, %rdx
	andq	%r8, %r12
	orq 	%r12, %rdx
	subq	%rsi, %rbp
	movq	%rbp, %r12
	andq	%rdi, %r12
	sarq	$63, %rbp
	andq	%r10, %rsi
	andq	%r8, %r12
	orq 	%r12, %rsi
	subq	%rax, %rbp
	andq	%r10, %rax
	andq	%r8, %rbp
	orq 	%rbp, %rax
	movq	%rax, %r8
	sarq	$63, %r8
	movq	352(%rsp), %r10
	andq	%r8, %r10
	addq	%r10, %rbx
	movq	%rbx, %r10
	andq	%rdi, %r10
	shrq	$62, %rbx
	movq	360(%rsp), %rbp
	andq	%r8, %rbp
	addq	%rcx, %rbx
	addq	%rbp, %rbx
	movq	%rbx, %rcx
	andq	%rdi, %rcx
	shrq	$62, %rbx
	movq	368(%rsp), %r13
	andq	%r8, %r13
	addq	%rdx, %rbx
	addq	%r13, %rbx
	movq	%rbx, %rdx
	andq	%rdi, %rdx
	shrq	$62, %rbx
	movq	376(%rsp), %r12
	andq	%r8, %r12
	addq	%rsi, %rbx
	addq	%r12, %rbx
	movq	%rbx, %rsi
	andq	%rdi, %rsi
	shrq	$62, %rbx
	movq	384(%rsp), %rdi
	andq	%r8, %rdi
	addq	%rbx, %rax
	addq	%rdi, %rax
	movq	%rcx, %rdi
	shlq	$62, %rdi
	orq 	%r10, %rdi
	shrq	$2, %rcx
	movq	%rdx, %r10
	shlq	$60, %r10
	orq 	%r10, %rcx
	shrq	$4, %rdx
	movq	%rsi, %r10
	shlq	$58, %r10
	orq 	%r10, %rdx
	shrq	$6, %rsi
	shlq	$56, %rax
	orq 	%rax, %rsi
	movq	%rdi, (%r9)
	movq	%rcx, 8(%r9)
	movq	%rdx, 16(%r9)
	movq	%rsi, 24(%r9)
	jmp 	.Lpub_modinv62_fn$3
.Lpub_modinv62_fn$2:
	movq	$0, (%r9)
	movq	$0, 8(%r9)
	movq	$0, 16(%r9)
	movq	$0, 24(%r9)
.Lpub_modinv62_fn$3:
	ret
.Lfn_mul_pub_fn$1:
	movq	(%rsi), %rax
	movq	(%r9), %rdx
	movq	%rdx, 8(%rsp)
	movq	8(%rsi), %rbp
	movq	8(%r9), %rdx
	movq	%rdx, 16(%rsp)
	movq	16(%rsi), %rdi
	movq	16(%r9), %rdx
	movq	%rdx, 24(%rsp)
	movq	24(%rsi), %rsi
	movq	24(%r9), %rdx
	movq	%rdx, 32(%rsp)
	movq	%rax, %r15
	movq	%rsi, %rax
	xorl	%r8d, %r8d
	movq	8(%rsp), %rsi
	movq	%r15, %rdx
	mulxq	%rsi, %r10, %r9
	movq	16(%rsp), %rsi
	movq	%r15, %rdx
	mulxq	%rsi, %rdx, %r13
	adcxq	%rdx, %r9
	movq	24(%rsp), %rsi
	movq	%r15, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r13
	movq	32(%rsp), %r12
	movq	%r15, %rdx
	mulxq	%r12, %rdx, %r12
	adcxq	%rdx, %rsi
	adcxq	%r8, %r12
	movq	%rbp, %r8
	xorl	%ebp, %ebp
	movq	8(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r9
	adoxq	%rdx, %r13
	movq	16(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r13
	adoxq	%rdx, %rsi
	movq	24(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r12
	movq	32(%rsp), %r14
	movq	%r8, %rdx
	mulxq	%r14, %r8, %rdx
	adcxq	%r8, %r12
	movq	$0, %r8
	adoxq	%rdx, %r8
	adcxq	%rbp, %r8
	xorl	%ebp, %ebp
	movq	8(%rsp), %r14
	movq	%rdi, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r13
	adoxq	%rdx, %rsi
	movq	16(%rsp), %r14
	movq	%rdi, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r12
	movq	24(%rsp), %r14
	movq	%rdi, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	32(%rsp), %r14
	movq	%rdi, %rdx
	mulxq	%r14, %rdi, %rdx
	adcxq	%rdi, %r8
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%rbp, %rdi
	movq	%rax, %rbp
	xorl	%eax, %eax
	movq	8(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %r12
	movq	16(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r12
	adoxq	%rdx, %r8
	movq	24(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %rdi
	movq	32(%rsp), %r14
	movq	%rbp, %rdx
	mulxq	%r14, %rdx, %r15
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%rax, %rdx
	movq	%r12, 8(%rsp)
	movq	%r8, 16(%rsp)
	movq	%rdi, 24(%rsp)
	movq	%rdx, 32(%rsp)
	movq	$4624529908474429119, %rax
	xorl	%r8d, %r8d
	movq	8(%rsp), %rdi
	movq	%rax, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r10
	adoxq	%rdx, %r9
	movq	16(%rsp), %rdi
	movq	%rax, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %r13
	movq	24(%rsp), %rdi
	movq	%rax, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r13
	adoxq	%rdx, %rsi
	movq	32(%rsp), %rdi
	movq	%rax, %rdx
	mulxq	%rdi, %rax, %rdx
	adcxq	%rax, %rsi
	movq	$0, %rax
	adoxq	%rdx, %rax
	adcxq	%r8, %rax
	movq	$4994812053365940164, %rdi
	xorl	%r8d, %r8d
	movq	8(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r9
	adoxq	%rdx, %r13
	movq	16(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %r13
	adoxq	%rdx, %rsi
	movq	24(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %r12, %rdx
	adcxq	%r12, %rsi
	adoxq	%rdx, %rax
	movq	32(%rsp), %rbp
	movq	%rdi, %rdx
	mulxq	%rbp, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	$0, %rdx
	adoxq	%rdi, %rdx
	adcxq	%r8, %rdx
	xorl	%edi, %edi
	movq	8(%rsp), %r8
	adcxq	%r8, %r13
	movq	16(%rsp), %r8
	adcxq	%r8, %rsi
	movq	24(%rsp), %r8
	adcxq	%r8, %rax
	movq	32(%rsp), %r8
	adcxq	%r8, %rdx
	movq	$0, %r8
	adcxq	%rdi, %r8
	movq	%rdx, %rdi
	movq	%r8, %rbp
	movq	$0, %r8
	movq	$4624529908474429119, %r15
	xorl	%r12d, %r12d
	movq	%r15, %rdx
	mulxq	%rax, %r14, %rdx
	adcxq	%r14, %r10
	adoxq	%rdx, %r9
	movq	%r15, %rdx
	mulxq	%rdi, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r13
	adcxq	%r12, %r13
	adoxq	%r12, %rsi
	adcxq	%r12, %rsi
	adoxq	%r12, %r8
	adcxq	%r12, %r8
	movq	$4994812053365940164, %r15
	xorl	%r12d, %r12d
	movq	%r15, %rdx
	mulxq	%rax, %r14, %rdx
	adcxq	%r14, %r9
	adoxq	%rdx, %r13
	movq	%r15, %rdx
	mulxq	%rdi, %r14, %rdx
	adcxq	%r14, %r13
	adoxq	%rdx, %rsi
	adcxq	%r12, %rsi
	adoxq	%r12, %r8
	adcxq	%r12, %r8
	xorl	%edx, %edx
	adcxq	%rax, %r13
	adcxq	%rdi, %rsi
	adcxq	%rdx, %r8
	movq	%rbp, %rax
	negq	%rax
	movq	$4624529908474429119, %rdx
	andq	%rax, %rdx
	movq	$4994812053365940164, %rdi
	andq	%rax, %rdi
	xorl	%eax, %eax
	adcxq	%rdx, %r13
	adcxq	%rdi, %rsi
	adcxq	%rbp, %r8
	xorl	%eax, %eax
	movq	$4624529908474429119, %rdx
	movq	%rdx, %rdi
	movq	%r8, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r10
	adoxq	%rdx, %r9
	movq	$4994812053365940164, %rdx
	movq	%rdx, %rdi
	movq	%r8, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %r13
	adcxq	%r8, %r13
	adoxq	%rax, %rsi
	adcxq	%rax, %rsi
	movq	$0, %rdx
	adoxq	%rax, %rdx
	adcxq	%rax, %rdx
	movq	%rdx, %rax
	negq	%rax
	movq	$4624529908474429119, %rdi
	andq	%rax, %rdi
	movq	$4994812053365940164, %r8
	andq	%rax, %r8
	xorl	%eax, %eax
	adcxq	%rdi, %r10
	adcxq	%r8, %r9
	adcxq	%rdx, %r13
	adcxq	%rax, %rsi
	movq	%r10, %rax
	movq	%r9, %rdx
	movq	%r13, %rdi
	movq	%rsi, %r8
	movq	$4624529908474429119, %r12
	movq	$4994812053365940164, %rbp
	movq	$1, %r14
	xorl	%r15d, %r15d
	adcxq	%r12, %rax
	adcxq	%rbp, %rdx
	adcxq	%r14, %rdi
	adcxq	%r15, %r8
	cmovb	%rax, %r10
	cmovb	%rdx, %r9
	cmovb	%rdi, %r13
	cmovb	%r8, %rsi
	movq	%r10, (%rbx)
	movq	%r9, 8(%rbx)
	movq	%r13, 16(%rbx)
	movq	%rsi, 24(%rbx)
	ret
.Lfp_sqr_n_pub$1:
	movq	(%r9), %rsi
	movq	8(%r9), %rdx
	movq	16(%r9), %r8
	movq	24(%r9), %r10
	movq	%rdi, 8(%rsp)
.Lfp_sqr_n_pub$2:
	movq	%rsi, 16(%rsp)
	movq	%rdx, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	16(%rsp), %rsi
	xorl	%r10d, %r10d
	movq	24(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdi, %r8
	movq	32(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %r14
	adcxq	%rdx, %r8
	movq	40(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %r12
	adcxq	%rdx, %r14
	adcxq	%r10, %r12
	movq	24(%rsp), %rsi
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r14
	adoxq	%rdx, %r12
	movq	40(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rsi, %rdx
	adcxq	%rsi, %r12
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%r10, %rbx
	movq	32(%rsp), %rdx
	xorl	%esi, %esi
	movq	40(%rsp), %rsi
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rbx
	movq	$0, %rbp
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	$0, %r10
	adoxq	%rdi, %rdi
	adoxq	%r8, %r8
	adoxq	%r14, %r14
	adoxq	%r12, %r12
	adoxq	%rbx, %rbx
	adoxq	%rbp, %rbp
	adoxq	%rdx, %r10
	movq	16(%rsp), %rsi
	movq	%rsi, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rdx, %rdi
	movq	24(%rsp), %r13
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adcxq	%rdx, %r14
	movq	32(%rsp), %r13
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r12
	adcxq	%rdx, %rbx
	movq	40(%rsp), %r13
	movq	%r13, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbp
	adcxq	%rdx, %r10
	movq	%r12, %r15
	movq	%rbx, %r13
	movq	%r10, %rbx
	movq	$4294968273, %r10
	xorl	%r12d, %r12d
	movq	%r10, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %rsi
	adoxq	%rdx, %rdi
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rdi
	adoxq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%rbp, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %r14
	movq	%r10, %rdx
	mulxq	%rbx, %r13, %rdx
	adcxq	%r13, %r14
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	movq	%r10, %rdx
	mulxq	%rbp, %r12, %rdx
	xorl	%ebx, %ebx
	adcxq	%r12, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %r14
	movq	$0, %rdx
	cmovb	%r10, %rdx
	addq	%rdx, %rsi
	adcq	%rbx, %rdi
	movq	%rdi, %rdx
	movq	%r14, %r10
	movq	8(%rsp), %rdi
	decq	%rdi
	movq	%rdi, 8(%rsp)
	cmpq	$0, %rdi
	jnbe	.Lfp_sqr_n_pub$2
	movq	%rsi, (%r9)
	movq	%rdx, 8(%r9)
	movq	%r8, 16(%r9)
	movq	%r10, 24(%r9)
	ret
.Lfp_mul_pub_fn$1:
	movq	(%rsi), %rdx
	movq	%rdx, 8(%rsp)
	movq	8(%rsi), %rdx
	movq	%rdx, 16(%rsp)
	movq	16(%rsi), %rdx
	movq	%rdx, 24(%rsp)
	movq	24(%rsi), %rdx
	movq	%rdx, 32(%rsp)
	movq	(%r9), %rsi
	movq	8(%r9), %rbx
	movq	16(%r9), %rbp
	movq	24(%r9), %r13
	movq	%rsi, %r10
	xorl	%r12d, %r12d
	movq	8(%rsp), %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdi
	movq	16(%rsp), %r8
	movq	%r10, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rdi
	movq	24(%rsp), %r14
	movq	%r10, %rdx
	mulxq	%r14, %rdx, %r14
	adcxq	%rdx, %r8
	movq	32(%rsp), %r15
	movq	%r10, %rdx
	mulxq	%r15, %rdx, %r10
	adcxq	%rdx, %r14
	adcxq	%r12, %r10
	xorl	%r12d, %r12d
	movq	8(%rsp), %r15
	movq	%rbx, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %rdi
	adoxq	%rdx, %r8
	movq	16(%rsp), %r15
	movq	%rbx, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r8
	adoxq	%rdx, %r14
	movq	24(%rsp), %r15
	movq	%rbx, %rdx
	mulxq	%r15, %rdx, %r15
	adcxq	%rdx, %r14
	adoxq	%r15, %r10
	movq	32(%rsp), %r15
	movq	%rbx, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r10
	movq	$0, %rbx
	adoxq	%rdx, %rbx
	adcxq	%r12, %rbx
	xorl	%r12d, %r12d
	movq	8(%rsp), %r15
	movq	%rbp, %rdx
	mulxq	%r15, %rdx, %r15
	adcxq	%rdx, %r8
	adoxq	%r15, %r14
	movq	16(%rsp), %r15
	movq	%rbp, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r14
	adoxq	%rdx, %r10
	movq	24(%rsp), %r15
	movq	%rbp, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %rbx
	movq	32(%rsp), %r15
	movq	%rbp, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %rbx
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	8(%rsp), %r15
	movq	%r13, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r14
	adoxq	%rdx, %r10
	movq	16(%rsp), %r15
	movq	%r13, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %r10
	adoxq	%rdx, %rbx
	movq	24(%rsp), %r15
	movq	%r13, %rdx
	mulxq	%r15, %r15, %rdx
	adcxq	%r15, %rbx
	adoxq	%rdx, %rbp
	movq	32(%rsp), %r15
	movq	%r13, %rdx
	mulxq	%r15, %rdx, %r15
	adcxq	%rdx, %rbp
	movq	$0, %rdx
	adoxq	%r15, %rdx
	adcxq	%r12, %rdx
	movq	%rdx, %r13
	movq	$4294968273, %r15
	xorl	%r12d, %r12d
	movq	%r15, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %rsi
	adoxq	%r10, %rdi
	movq	%r15, %rdx
	mulxq	%rbx, %r10, %rdx
	adcxq	%r10, %rdi
	adoxq	%rdx, %r8
	movq	%r15, %rdx
	mulxq	%rbp, %r10, %rdx
	adcxq	%r10, %r8
	adoxq	%rdx, %r14
	movq	%r15, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %r14
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	movq	%r15, %rdx
	mulxq	%r10, %r10, %rdx
	xorl	%ebx, %ebx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rbx, %r8
	adcxq	%rbx, %r14
	movq	$0, %rdx
	cmovb	%r15, %rdx
	addq	%rdx, %rsi
	adcq	%rbx, %rdi
	movq	%rsi, (%r9)
	movq	%rdi, 8(%r9)
	movq	%r8, 16(%r9)
	movq	%r14, 24(%r9)
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
