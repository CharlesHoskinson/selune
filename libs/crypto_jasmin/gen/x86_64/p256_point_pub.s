	.att_syntax
	.text
	.p2align	5
	.global	sfj_p256_pub_decompress_x86
	.global	sfj_p256_verify_x86
	.type	sfj_p256_pub_decompress_x86, %function
sfj_p256_pub_decompress_x86:
	movq	%rsp, %rax
	leaq	-192(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 152(%rsp)
	movq	%rbp, 160(%rsp)
	movq	%r12, 168(%rsp)
	movq	%r13, 176(%rsp)
	movq	%rax, 184(%rsp)
	movq	$3, %rax
	movq	%rax, (%rsp)
	cmpq	$0, %rdi
	je  	.Lsfj_p256_pub_decompress_x86$1
	cmpq	$0, %rsi
	je  	.Lsfj_p256_pub_decompress_x86$1
	movq	$1, %rax
	movq	%rax, (%rsp)
	movq	%rdi, 8(%rsp)
	movb	(%rsi), %al
	movzbq	%al, %rax
	addq	$-2, %rax
	cmpq	$1, %rax
	jnbe	.Lsfj_p256_pub_decompress_x86$1
	movq	%rax, 16(%rsp)
	movq	25(%rsi), %rdi
	bswapq	%rdi
	movq	17(%rsi), %rcx
	bswapq	%rcx
	movq	9(%rsi), %rax
	bswapq	%rax
	movq	1(%rsi), %r9
	bswapq	%r9
	movq	%rdi, 24(%rsp)
	movq	%rcx, 32(%rsp)
	movq	%rax, 40(%rsp)
	movq	%r9, 48(%rsp)
	movq	$-1, %rdx
	subq	%rdx, %rdi
	movq	$4294967295, %rdx
	sbbq	%rdx, %rcx
	movq	$0, %rdx
	sbbq	%rdx, %rax
	movq	$-4294967295, %rdx
	sbbq	%rdx, %r9
	movq	$0, %r11
	sbbq	%r11, %r11
	cmpq	$0, %r11
	je  	.Lsfj_p256_pub_decompress_x86$1
	leaq	56(%rsp), %rdi
	leaq	24(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_pub_decompress_x86$24:
	leaq	64(%rsp), %rsp
	leaq	88(%rsp), %rax
	leaq	56(%rsp), %rcx
	leaq	-104(%rsp), %rsp
	call	.Lp256_curve_rhs_pub$1
.Lsfj_p256_pub_decompress_x86$23:
	leaq	104(%rsp), %rsp
	movq	88(%rsp), %rcx
	movq	96(%rsp), %rsi
	movq	104(%rsp), %rdx
	movq	112(%rsp), %rax
	movq	%rcx, 56(%rsp)
	movq	%rsi, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%rax, 80(%rsp)
	movq	$1, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$22:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	88(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$21:
	leaq	64(%rsp), %rsp
	movq	56(%rsp), %rcx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rdx
	movq	80(%rsp), %rax
	movq	%rcx, 120(%rsp)
	movq	%rsi, 128(%rsp)
	movq	%rdx, 136(%rsp)
	movq	%rax, 144(%rsp)
	movq	$2, %rax
	leaq	120(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$20:
	leaq	72(%rsp), %rsp
	leaq	120(%rsp), %rax
	leaq	56(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$19:
	leaq	64(%rsp), %rsp
	movq	120(%rsp), %rcx
	movq	128(%rsp), %rsi
	movq	136(%rsp), %rdx
	movq	144(%rsp), %rax
	movq	%rcx, 56(%rsp)
	movq	%rsi, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%rax, 80(%rsp)
	movq	$4, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$18:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	120(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$17:
	leaq	64(%rsp), %rsp
	movq	56(%rsp), %rcx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rdx
	movq	80(%rsp), %rax
	movq	%rcx, 120(%rsp)
	movq	%rsi, 128(%rsp)
	movq	%rdx, 136(%rsp)
	movq	%rax, 144(%rsp)
	movq	$8, %rax
	leaq	120(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$16:
	leaq	72(%rsp), %rsp
	leaq	120(%rsp), %rax
	leaq	56(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$15:
	leaq	64(%rsp), %rsp
	movq	120(%rsp), %rcx
	movq	128(%rsp), %rsi
	movq	136(%rsp), %rdx
	movq	144(%rsp), %rax
	movq	%rcx, 56(%rsp)
	movq	%rsi, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%rax, 80(%rsp)
	movq	$16, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$14:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	120(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$13:
	leaq	64(%rsp), %rsp
	movq	$32, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$12:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	88(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$11:
	leaq	64(%rsp), %rsp
	movq	$96, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$10:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	88(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_pub_decompress_x86$9:
	leaq	64(%rsp), %rsp
	movq	$94, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$8:
	leaq	72(%rsp), %rsp
	movq	56(%rsp), %rcx
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rdx
	movq	80(%rsp), %rax
	movq	%rcx, 120(%rsp)
	movq	%rsi, 128(%rsp)
	movq	%rdx, 136(%rsp)
	movq	%rax, 144(%rsp)
	movq	$1, %rax
	leaq	120(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_pub_decompress_x86$7:
	leaq	72(%rsp), %rsp
	movq	120(%rsp), %rax
	xorq	88(%rsp), %rax
	movq	128(%rsp), %rsi
	xorq	96(%rsp), %rsi
	orq 	%rsi, %rax
	movq	136(%rsp), %rsi
	xorq	104(%rsp), %rsi
	orq 	%rsi, %rax
	movq	144(%rsp), %rsi
	xorq	112(%rsp), %rsi
	orq 	%rsi, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_p256_pub_decompress_x86$1
	movq	56(%rsp), %rdi
	movq	64(%rsp), %r9
	movq	72(%rsp), %rcx
	movq	80(%rsp), %rsi
	movq	$-4294967295, %rax
	movq	%rdi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	mulxq	%rax, %rdx, %rdi
	xorl	%r11d, %r11d
	adcxq	%r8, %r9
	adcxq	%r10, %rcx
	adcxq	%rdx, %rsi
	adcxq	%r11, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	mulxq	%rax, %rdx, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %rcx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rdi
	adcxq	%r11, %r9
	movq	%rcx, %r8
	shlq	$32, %r8
	movq	%rcx, %r11
	shrq	$32, %r11
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %r10
	xorl	%ecx, %ecx
	adcxq	%r8, %rsi
	adcxq	%r11, %rdi
	adcxq	%rdx, %r9
	adcxq	%rcx, %r10
	movq	%rsi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%rax, %rdx, %rax
	xorl	%ecx, %ecx
	adcxq	%r8, %rdi
	adcxq	%r11, %r9
	adcxq	%rdx, %r10
	adcxq	%rcx, %rax
	movq	$0, %r11
	movq	%rdi, %rsi
	movq	%r9, %rcx
	movq	%r10, %rdx
	movq	%rax, %r8
	movq	$-1, %rbx
	subq	%rbx, %rsi
	movq	$4294967295, %rbx
	sbbq	%rbx, %rcx
	movq	$0, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967295, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%rdi, %rsi
	cmovb	%r9, %rcx
	cmovb	%r10, %rdx
	cmovb	%rax, %r8
	movq	%rsi, 56(%rsp)
	movq	%rcx, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%r8, 80(%rsp)
	andq	$1, %rsi
	movq	16(%rsp), %rax
	cmpq	%rax, %rsi
	je  	.Lsfj_p256_pub_decompress_x86$6
	movq	56(%rsp), %rsi
	movq	64(%rsp), %rcx
	movq	72(%rsp), %rax
	movq	80(%rsp), %r9
	movq	%rsi, %rdx
	orq 	%rcx, %rdx
	orq 	%rax, %rdx
	orq 	%r9, %rdx
	movq	$0, %rdi
	subq	%rdx, %rdi
	orq 	%rdx, %rdi
	sarq	$63, %rdi
	movq	$-1, %r10
	subq	%rsi, %r10
	movq	$4294967295, %rdx
	sbbq	%rcx, %rdx
	movq	$0, %rcx
	sbbq	%rax, %rcx
	movq	$-4294967295, %rax
	sbbq	%r9, %rax
	andq	%rdi, %r10
	andq	%rdi, %rdx
	andq	%rdi, %rcx
	andq	%rdi, %rax
	movq	%r10, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%rcx, 72(%rsp)
	movq	%rax, 80(%rsp)
.Lsfj_p256_pub_decompress_x86$6:
	movq	8(%rsp), %rsi
	movq	56(%rsp), %rax
	movq	64(%rsp), %rcx
	movq	72(%rsp), %r10
	movq	80(%rsp), %r9
	bswapq	%r9
	movq	%r9, 32(%rsi)
	bswapq	%r10
	movq	%r10, 40(%rsi)
	bswapq	%rcx
	movq	%rcx, 48(%rsi)
	bswapq	%rax
	movq	%rax, 56(%rsi)
	movq	24(%rsp), %rax
	movq	32(%rsp), %rcx
	movq	40(%rsp), %r10
	movq	48(%rsp), %r9
	bswapq	%r9
	movq	%r9, (%rsi)
	bswapq	%r10
	movq	%r10, 8(%rsi)
	bswapq	%rcx
	movq	%rcx, 16(%rsi)
	bswapq	%rax
	movq	%rax, 24(%rsi)
	movq	$0, %rax
	movq	%rax, (%rsp)
.Lsfj_p256_pub_decompress_x86$5:
.Lsfj_p256_pub_decompress_x86$4:
.Lsfj_p256_pub_decompress_x86$3:
.Lsfj_p256_pub_decompress_x86$2:
.Lsfj_p256_pub_decompress_x86$1:
	movq	(%rsp), %rax
	movq	152(%rsp), %rbx
	movq	160(%rsp), %rbp
	movq	168(%rsp), %r12
	movq	176(%rsp), %r13
	movq	184(%rsp), %rsp
	ret
	.type	sfj_p256_verify_x86, %function
sfj_p256_verify_x86:
	movq	%rsp, %rax
	leaq	-2232(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 2184(%rsp)
	movq	%rbp, 2192(%rsp)
	movq	%r12, 2200(%rsp)
	movq	%r13, 2208(%rsp)
	movq	%r14, 2216(%rsp)
	movq	%rax, 2224(%rsp)
	movq	$3, %rax
	movq	%rax, (%rsp)
	cmpq	$0, %rdi
	je  	.Lsfj_p256_verify_x86$1
	cmpq	$0, %rsi
	je  	.Lsfj_p256_verify_x86$1
	movq	%rdi, 8(%rsp)
	movq	%rsi, 16(%rsp)
	movl	(%rdi), %eax
	movl	4(%rdi), %ecx
	cmpl	$1, %eax
	jne 	.Lsfj_p256_verify_x86$1
	cmpl	$2, %ecx
	jne 	.Lsfj_p256_verify_x86$1
	movq	$1, %rax
	movq	%rax, (%rsp)
	movq	128(%rdi), %rsi
	bswapq	%rsi
	movq	120(%rdi), %rcx
	bswapq	%rcx
	movq	112(%rdi), %rax
	bswapq	%rax
	movq	104(%rdi), %r9
	bswapq	%r9
	movq	%rsi, 24(%rsp)
	movq	%rcx, 32(%rsp)
	movq	%rax, 40(%rsp)
	movq	%r9, 48(%rsp)
	movq	%rsi, %rdx
	orq 	%rcx, %rdx
	orq 	%rax, %rdx
	orq 	%r9, %rdx
	movq	$-884452912994769583, %r8
	subq	%r8, %rsi
	movq	$-4834901526196019580, %r8
	sbbq	%r8, %rcx
	movq	$-1, %r8
	sbbq	%r8, %rax
	movq	$-4294967296, %rax
	sbbq	%rax, %r9
	movq	$0, %r11
	sbbq	%r11, %r11
	movq	$0, %r8
	cmpq	$0, %rdx
	je  	.Lsfj_p256_verify_x86$47
	cmpq	$0, %r11
	je  	.Lsfj_p256_verify_x86$47
	movq	160(%rdi), %rsi
	bswapq	%rsi
	movq	152(%rdi), %rcx
	bswapq	%rcx
	movq	144(%rdi), %rax
	bswapq	%rax
	movq	136(%rdi), %r9
	bswapq	%r9
	movq	%rsi, 120(%rsp)
	movq	%rcx, 128(%rsp)
	movq	%rax, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%rsi, %rdx
	orq 	%rcx, %rdx
	orq 	%rax, %rdx
	orq 	%r9, %rdx
	movq	$-884452912994769583, %r10
	subq	%r10, %rsi
	movq	$-4834901526196019580, %r10
	sbbq	%r10, %rcx
	movq	$-1, %r10
	sbbq	%r10, %rax
	movq	$-4294967296, %rax
	sbbq	%rax, %r9
	movq	$0, %r11
	sbbq	%r11, %r11
	cmpq	$0, %rdx
	je  	.Lsfj_p256_verify_x86$47
	cmpq	$0, %r11
	je  	.Lsfj_p256_verify_x86$47
	movq	64(%rdi), %rsi
	bswapq	%rsi
	movq	56(%rdi), %rcx
	bswapq	%rcx
	movq	48(%rdi), %rax
	bswapq	%rax
	movq	40(%rdi), %r9
	bswapq	%r9
	movq	%rsi, 88(%rsp)
	movq	%rcx, 96(%rsp)
	movq	%rax, 104(%rsp)
	movq	%r9, 112(%rsp)
	movq	$-1, %rdx
	subq	%rdx, %rsi
	movq	$4294967295, %rdx
	sbbq	%rdx, %rcx
	movq	$0, %rdx
	sbbq	%rdx, %rax
	movq	$-4294967295, %rax
	sbbq	%rax, %r9
	movq	$0, %r11
	sbbq	%r11, %r11
	cmpq	$0, %r11
	je  	.Lsfj_p256_verify_x86$47
	movq	96(%rdi), %rsi
	bswapq	%rsi
	movq	88(%rdi), %rcx
	bswapq	%rcx
	movq	80(%rdi), %rax
	bswapq	%rax
	movq	72(%rdi), %r9
	bswapq	%r9
	movq	%rsi, 56(%rsp)
	movq	%rcx, 64(%rsp)
	movq	%rax, 72(%rsp)
	movq	%r9, 80(%rsp)
	movq	$-1, %rdx
	subq	%rdx, %rsi
	movq	$4294967295, %rdx
	sbbq	%rdx, %rcx
	movq	$0, %rdx
	sbbq	%rdx, %rax
	movq	$-4294967295, %rax
	sbbq	%rax, %r9
	movq	$0, %r11
	sbbq	%r11, %r11
	cmpq	$0, %r11
	je  	.Lsfj_p256_verify_x86$47
	movq	$1, %r8
.Lsfj_p256_verify_x86$52:
.Lsfj_p256_verify_x86$51:
.Lsfj_p256_verify_x86$50:
.Lsfj_p256_verify_x86$49:
.Lsfj_p256_verify_x86$48:
.Lsfj_p256_verify_x86$47:
	cmpq	$0, %r8
	je  	.Lsfj_p256_verify_x86$41
	leaq	152(%rsp), %rdi
	leaq	88(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_verify_x86$46:
	leaq	64(%rsp), %rsp
	movq	152(%rsp), %rcx
	movq	160(%rsp), %rdx
	movq	168(%rsp), %rsi
	movq	176(%rsp), %rax
	movq	%rcx, 224(%rsp)
	movq	%rdx, 232(%rsp)
	movq	%rsi, 240(%rsp)
	movq	%rax, 248(%rsp)
	leaq	88(%rsp), %rdi
	leaq	56(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_verify_x86$45:
	leaq	64(%rsp), %rsp
	movq	88(%rsp), %rcx
	movq	96(%rsp), %rdx
	movq	104(%rsp), %rsi
	movq	112(%rsp), %rax
	movq	%rcx, 256(%rsp)
	movq	%rdx, 264(%rsp)
	movq	%rsi, 272(%rsp)
	movq	%rax, 280(%rsp)
	movq	%rcx, 88(%rsp)
	movq	%rdx, 96(%rsp)
	movq	%rsi, 104(%rsp)
	movq	%rax, 112(%rsp)
	movq	$1, %rax
	leaq	88(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_verify_x86$44:
	leaq	72(%rsp), %rsp
	leaq	56(%rsp), %rax
	leaq	152(%rsp), %rcx
	leaq	-104(%rsp), %rsp
	call	.Lp256_curve_rhs_pub$1
.Lsfj_p256_verify_x86$43:
	leaq	104(%rsp), %rsp
	movq	88(%rsp), %rax
	xorq	56(%rsp), %rax
	movq	96(%rsp), %rdx
	xorq	64(%rsp), %rdx
	orq 	%rdx, %rax
	movq	104(%rsp), %rdx
	xorq	72(%rsp), %rdx
	orq 	%rdx, %rax
	movq	112(%rsp), %rdx
	xorq	80(%rsp), %rdx
	orq 	%rdx, %rax
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$41
	movq	$0, %r8
.Lsfj_p256_verify_x86$42:
.Lsfj_p256_verify_x86$41:
	cmpq	$0, %r8
	je  	.Lsfj_p256_verify_x86$1
	movq	8(%rsp), %rdi
	movq	32(%rdi), %rsi
	bswapq	%rsi
	movq	24(%rdi), %rcx
	bswapq	%rcx
	movq	16(%rdi), %rax
	bswapq	%rax
	movq	8(%rdi), %rdi
	bswapq	%rdi
	movq	$0, %r11
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r8
	movq	$-884452912994769583, %rbx
	subq	%rbx, %r9
	movq	$-4834901526196019580, %rbx
	sbbq	%rbx, %r10
	movq	$-1, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967296, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r8
	movq	%r9, 56(%rsp)
	movq	%r10, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%r8, 80(%rsp)
	movq	$3727233105432618321, %rax
	movq	%rax, 184(%rsp)
	movq	$3718823987352861203, %rax
	movq	%rax, 192(%rsp)
	movq	$4611686018427387899, %rax
	movq	%rax, 200(%rsp)
	movq	$4611685743549481023, %rax
	movq	%rax, 208(%rsp)
	movq	$255, %rax
	movq	%rax, 216(%rsp)
	movq	$3687945983376704433, %rax
	leaq	88(%rsp), %rdi
	leaq	120(%rsp), %rcx
	leaq	184(%rsp), %rdx
	leaq	-416(%rsp), %rsp
	call	.Lsafegcd62_modinv_pub$1
.Lsfj_p256_verify_x86$40:
	leaq	416(%rsp), %rsp
	xorl	%edi, %edi
	movq	56(%rsp), %r11
	movq	88(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rsi, %r10
	movq	96(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rcx
	adcxq	%rax, %r10
	movq	104(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %r9
	adcxq	%rax, %rcx
	movq	112(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %r9
	adcxq	%rdi, %rax
	xorl	%r8d, %r8d
	movq	64(%rsp), %r11
	movq	88(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r10
	adoxq	%rdx, %rcx
	movq	96(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %r9
	movq	104(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r9
	adoxq	%rdx, %rax
	movq	112(%rsp), %rdi
	movq	%r11, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	adoxq	%r8, %rdi
	adcxq	%r8, %rdi
	xorl	%r8d, %r8d
	movq	72(%rsp), %r11
	movq	88(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r9
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rax
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %rdi
	adoxq	%r8, %r11
	adcxq	%r8, %r11
	xorl	%r8d, %r8d
	movq	80(%rsp), %rbx
	movq	88(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rax
	movq	96(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %rdi
	movq	104(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r11
	movq	112(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%r8, %rdx
	adcxq	%r8, %rdx
	movq	%rax, 56(%rsp)
	movq	%rdi, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	%rdx, 80(%rsp)
	movq	$-3687945983376704433, %rax
	movq	%rsi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rdi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %r10
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rcx
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %rdi
	adcxq	%r8, %rdi
	movq	$-3687945983376704433, %rax
	movq	%r10, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rsi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rcx
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %rdi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	adcxq	%r8, %rsi
	movq	$-3687945983376704433, %rax
	movq	%rcx, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r10
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %rdi
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	$-3687945983376704433, %rax
	movq	%r9, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %rdi
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adoxq	%rdx, %rsi
	movq	$-1, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %r10
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r10
	adoxq	%rdx, %rax
	adcxq	%r8, %rax
	xorl	%ecx, %ecx
	movq	$0, %r11
	movq	56(%rsp), %r9
	adcxq	%r9, %rdi
	movq	64(%rsp), %r8
	adcxq	%r8, %rsi
	movq	72(%rsp), %r9
	adcxq	%r9, %r10
	movq	80(%rsp), %rdx
	adcxq	%rdx, %rax
	adcxq	%rcx, %r11
	movq	%rdi, %r9
	movq	%rsi, %rcx
	movq	%r10, %rdx
	movq	%rax, %r8
	movq	$-884452912994769583, %rbx
	subq	%rbx, %r9
	movq	$-4834901526196019580, %rbx
	sbbq	%rbx, %rcx
	movq	$-1, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967296, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%rdi, %r9
	cmovb	%rsi, %rcx
	cmovb	%r10, %rdx
	cmovb	%rax, %r8
	movq	%r9, 56(%rsp)
	movq	%rcx, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%r8, 80(%rsp)
	movq	$-8996981949549908318, %rax
	movq	%rax, 120(%rsp)
	movq	$5087230966250696614, %rax
	movq	%rax, 128(%rsp)
	movq	$2901921493521525849, %rax
	movq	%rax, 136(%rsp)
	movq	$7413256579398063648, %rax
	movq	%rax, 144(%rsp)
	xorl	%r8d, %r8d
	movq	56(%rsp), %r11
	movq	120(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %r9, %rsi
	movq	128(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rcx
	adcxq	%rax, %rsi
	movq	136(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdi
	adcxq	%rax, %rcx
	movq	144(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %rdi
	adcxq	%r8, %rax
	xorl	%r10d, %r10d
	movq	64(%rsp), %r11
	movq	120(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %rcx
	movq	128(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %rdi
	movq	136(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rdi
	adoxq	%rdx, %rax
	movq	144(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rax
	adoxq	%r10, %r8
	adcxq	%r10, %r8
	xorl	%r10d, %r10d
	movq	72(%rsp), %r11
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rdi
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rax
	movq	136(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r8
	movq	144(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r8
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%r10d, %r10d
	movq	80(%rsp), %rbx
	movq	120(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rax
	movq	128(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r8
	movq	136(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adoxq	%rdx, %r11
	movq	144(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%r10, %rdx
	adcxq	%r10, %rdx
	movq	%rax, 120(%rsp)
	movq	%r8, 128(%rsp)
	movq	%r11, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	$-3687945983376704433, %rax
	movq	%r9, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r10
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %rsi
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rcx
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	$-3687945983376704433, %rax
	movq	%rsi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r9
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rcx
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r10
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %r9
	adcxq	%r8, %r9
	movq	$-3687945983376704433, %rax
	movq	%rcx, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rsi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %r10
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %r9
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %rsi
	adcxq	%r8, %rsi
	movq	$-3687945983376704433, %rax
	movq	%rdi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adoxq	%rdx, %r10
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r10
	adoxq	%rdx, %r9
	movq	$-1, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %rax
	adcxq	%r8, %rax
	xorl	%ecx, %ecx
	movq	$0, %r11
	movq	120(%rsp), %rdi
	adcxq	%rdi, %r10
	movq	128(%rsp), %rdi
	adcxq	%rdi, %r9
	movq	136(%rsp), %rdx
	adcxq	%rdx, %rsi
	movq	144(%rsp), %rdx
	adcxq	%rdx, %rax
	adcxq	%rcx, %r11
	movq	%r10, %rcx
	movq	%r9, %rdi
	movq	%rsi, %rdx
	movq	%rax, %r8
	movq	$-884452912994769583, %rbx
	subq	%rbx, %rcx
	movq	$-4834901526196019580, %rbx
	sbbq	%rbx, %rdi
	movq	$-1, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967296, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%r10, %rcx
	cmovb	%r9, %rdi
	cmovb	%rsi, %rdx
	cmovb	%rax, %r8
	movq	%rcx, 120(%rsp)
	movq	%rdi, 128(%rsp)
	movq	%rdx, 136(%rsp)
	movq	%r8, 144(%rsp)
	xorl	%r8d, %r8d
	movq	24(%rsp), %r11
	movq	88(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rdi, %rsi
	movq	96(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rcx
	adcxq	%rax, %rsi
	movq	104(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %r9
	adcxq	%rax, %rcx
	movq	112(%rsp), %rax
	movq	%r11, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %r9
	adcxq	%r8, %rax
	xorl	%r10d, %r10d
	movq	32(%rsp), %r11
	movq	88(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %rcx
	movq	96(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %r9
	movq	104(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rax
	movq	112(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rax
	adoxq	%r10, %r8
	adcxq	%r10, %r8
	xorl	%r10d, %r10d
	movq	40(%rsp), %r11
	movq	88(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r9
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rax
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r8
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r8
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	88(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rax
	movq	96(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r8
	movq	104(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adoxq	%rdx, %r11
	movq	112(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%r10, %rdx
	adcxq	%r10, %rdx
	movq	%rax, 88(%rsp)
	movq	%r8, 96(%rsp)
	movq	%r11, 104(%rsp)
	movq	%rdx, 112(%rsp)
	movq	$-3687945983376704433, %rax
	movq	%rdi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r10
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rcx
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	$-3687945983376704433, %rax
	movq	%rsi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rdi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %rcx
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r10
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rdi
	adcxq	%r8, %rdi
	movq	$-3687945983376704433, %rax
	movq	%rcx, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rsi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %r9
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r10
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rdi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	adcxq	%r8, %rsi
	movq	$-3687945983376704433, %rax
	movq	%r9, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %r10
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r10
	adoxq	%rdx, %rdi
	movq	$-1, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %rax
	adcxq	%r8, %rax
	xorl	%ecx, %ecx
	movq	$0, %r11
	movq	88(%rsp), %r9
	adcxq	%r9, %r10
	movq	96(%rsp), %r8
	adcxq	%r8, %rdi
	movq	104(%rsp), %rdx
	adcxq	%rdx, %rsi
	movq	112(%rsp), %rdx
	adcxq	%rdx, %rax
	adcxq	%rcx, %r11
	movq	%r10, %rcx
	movq	%rdi, %r9
	movq	%rsi, %rdx
	movq	%rax, %r8
	movq	$-884452912994769583, %rbx
	subq	%rbx, %rcx
	movq	$-4834901526196019580, %rbx
	sbbq	%rbx, %r9
	movq	$-1, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967296, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%r10, %rcx
	cmovb	%rdi, %r9
	cmovb	%rsi, %rdx
	cmovb	%rax, %r8
	movq	%rcx, 88(%rsp)
	movq	%r9, 96(%rsp)
	movq	%rdx, 104(%rsp)
	movq	%r8, 112(%rsp)
	movq	$-8996981949549908318, %rax
	movq	%rax, 56(%rsp)
	movq	$5087230966250696614, %rax
	movq	%rax, 64(%rsp)
	movq	$2901921493521525849, %rax
	movq	%rax, 72(%rsp)
	movq	$7413256579398063648, %rax
	movq	%rax, 80(%rsp)
	xorl	%r8d, %r8d
	movq	88(%rsp), %rsi
	movq	56(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r9, %r10
	movq	64(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %rax, %rcx
	adcxq	%rax, %r10
	movq	72(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %rax, %rdi
	adcxq	%rax, %rcx
	movq	80(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %rdx, %rax
	adcxq	%rdx, %rdi
	adcxq	%r8, %rax
	xorl	%esi, %esi
	movq	96(%rsp), %r11
	movq	56(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r10
	adoxq	%rdx, %rcx
	movq	64(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %rdi
	movq	72(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rdi
	adoxq	%rdx, %rax
	movq	80(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %rax
	adoxq	%rsi, %r8
	adcxq	%rsi, %r8
	xorl	%esi, %esi
	movq	104(%rsp), %r11
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rdi
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rax
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r8
	movq	80(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r8
	adoxq	%rsi, %r11
	adcxq	%rsi, %r11
	xorl	%esi, %esi
	movq	112(%rsp), %rbx
	movq	56(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rax
	movq	64(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r8
	movq	72(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adoxq	%rdx, %r11
	movq	80(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbx, %rdx
	adcxq	%rbx, %r11
	adoxq	%rsi, %rdx
	adcxq	%rsi, %rdx
	movq	%rax, 56(%rsp)
	movq	%r8, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	%rdx, 80(%rsp)
	movq	$-3687945983376704433, %rax
	movq	%r9, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rsi
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r10
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rcx
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	adcxq	%r8, %rsi
	movq	$-3687945983376704433, %rax
	movq	%r10, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r9
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r10
	adoxq	%rdx, %rcx
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %r9
	adcxq	%r8, %r9
	movq	$-3687945983376704433, %rax
	movq	%rcx, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %r10
	movq	$-884452912994769583, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rcx
	adoxq	%rdx, %rdi
	movq	$-4834901526196019580, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rdi
	adoxq	%rdx, %rsi
	movq	$-1, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %rsi
	adoxq	%rdx, %r9
	movq	$-4294967296, %rax
	movq	%r11, %rdx
	mulxq	%rax, %rax, %rdx
	adcxq	%rax, %r9
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	$-3687945983376704433, %rax
	movq	%rdi, %r11
	imulq	%rax, %r11
	xorl	%r8d, %r8d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adoxq	%rdx, %rsi
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %r9
	movq	$-1, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %r10
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r10
	adoxq	%rdx, %rax
	adcxq	%r8, %rax
	xorl	%ecx, %ecx
	movq	$0, %r11
	movq	56(%rsp), %rdi
	adcxq	%rdi, %rsi
	movq	64(%rsp), %rdi
	adcxq	%rdi, %r9
	movq	72(%rsp), %rdx
	adcxq	%rdx, %r10
	movq	80(%rsp), %rdx
	adcxq	%rdx, %rax
	adcxq	%rcx, %r11
	movq	%rsi, %rcx
	movq	%r9, %rdi
	movq	%r10, %rdx
	movq	%rax, %r8
	movq	$-884452912994769583, %rbx
	subq	%rbx, %rcx
	movq	$-4834901526196019580, %rbx
	sbbq	%rbx, %rdi
	movq	$-1, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967296, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%rsi, %rcx
	cmovb	%r9, %rdi
	cmovb	%r10, %rdx
	cmovb	%rax, %r8
	movq	%rcx, 56(%rsp)
	movq	%rdi, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%r8, 80(%rsp)
	leaq	384(%rsp), %r8
	leaq	224(%rsp), %rax
	leaq	-568(%rsp), %rsp
	call	.Lp256_q_coz_fwd$1
.Lsfj_p256_verify_x86$39:
	leaq	568(%rsp), %rsp
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$1
	movq	1120(%rsp), %rcx
	movq	%rcx, 88(%rsp)
	movq	1128(%rsp), %rcx
	movq	%rcx, 96(%rsp)
	movq	1136(%rsp), %rcx
	movq	%rcx, 104(%rsp)
	movq	1144(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	88(%rsp), %rdi
	movq	96(%rsp), %r9
	movq	104(%rsp), %rcx
	movq	112(%rsp), %rsi
	movq	$-4294967295, %rax
	movq	%rdi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	mulxq	%rax, %rdx, %rdi
	xorl	%r11d, %r11d
	adcxq	%r8, %r9
	adcxq	%r10, %rcx
	adcxq	%rdx, %rsi
	adcxq	%r11, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	mulxq	%rax, %rdx, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %rcx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rdi
	adcxq	%r11, %r9
	movq	%rcx, %r8
	shlq	$32, %r8
	movq	%rcx, %r11
	shrq	$32, %r11
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %r10
	xorl	%ecx, %ecx
	adcxq	%r8, %rsi
	adcxq	%r11, %rdi
	adcxq	%rdx, %r9
	adcxq	%rcx, %r10
	movq	%rsi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%rax, %rdx, %rax
	xorl	%ecx, %ecx
	adcxq	%r8, %rdi
	adcxq	%r11, %r9
	adcxq	%rdx, %r10
	adcxq	%rcx, %rax
	movq	$0, %r11
	movq	%rdi, %rcx
	movq	%r9, %rsi
	movq	%r10, %rdx
	movq	%rax, %r8
	movq	$-1, %rbx
	subq	%rbx, %rcx
	movq	$4294967295, %rbx
	sbbq	%rbx, %rsi
	movq	$0, %rbx
	sbbq	%rbx, %rdx
	movq	$-4294967295, %rbx
	sbbq	%rbx, %r8
	movq	$0, %rbx
	sbbq	%rbx, %r11
	cmovb	%rdi, %rcx
	cmovb	%r9, %rsi
	cmovb	%r10, %rdx
	cmovb	%rax, %r8
	movq	%rcx, 88(%rsp)
	movq	%rsi, 96(%rsp)
	movq	%rdx, 104(%rsp)
	movq	%r8, 112(%rsp)
	movq	$4611686018427387903, %rax
	movq	%rax, 184(%rsp)
	movq	$17179869183, %rax
	movq	%rax, 192(%rsp)
	movq	$0, %rax
	movq	%rax, 200(%rsp)
	movq	$4611685743549481024, %rax
	movq	%rax, 208(%rsp)
	movq	$255, %rax
	movq	%rax, 216(%rsp)
	movq	$4611686018427387903, %rax
	leaq	152(%rsp), %rdi
	leaq	88(%rsp), %rcx
	leaq	184(%rsp), %rdx
	leaq	-416(%rsp), %rsp
	call	.Lsafegcd62_modinv_pub$1
.Lsfj_p256_verify_x86$38:
	leaq	416(%rsp), %rsp
	leaq	88(%rsp), %rdi
	leaq	152(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_verify_x86$37:
	leaq	64(%rsp), %rsp
	movq	88(%rsp), %rcx
	movq	96(%rsp), %rdx
	movq	104(%rsp), %rsi
	movq	112(%rsp), %rax
	movq	%rcx, 1120(%rsp)
	movq	%rdx, 1128(%rsp)
	movq	%rsi, 1136(%rsp)
	movq	%rax, 1144(%rsp)
	leaq	384(%rsp), %rax
	leaq	-240(%rsp), %rsp
	call	.Lp256_q_coz_bwd$1
.Lsfj_p256_verify_x86$36:
	leaq	240(%rsp), %rsp
	movq	$13, %rcx
	leaq	1152(%rsp), %rax
	leaq	120(%rsp), %r8
	call	.Lp256_wnaf_encode_pub$1
.Lsfj_p256_verify_x86$35:
	movq	%rbp, 8(%rsp)
	movq	$5, %rcx
	leaq	1666(%rsp), %rax
	leaq	56(%rsp), %r8
	call	.Lp256_wnaf_encode_pub$1
.Lsfj_p256_verify_x86$34:
	movq	8(%rsp), %rax
	cmpq	%rax, %rbp
	jbe 	.Lsfj_p256_verify_x86$33
	movq	%rbp, %rax
.Lsfj_p256_verify_x86$33:
	movq	$0, %rcx
	movq	%rcx, 288(%rsp)
	movq	%rcx, 296(%rsp)
	movq	%rcx, 304(%rsp)
	movq	%rcx, 312(%rsp)
	movq	%rcx, 320(%rsp)
	movq	%rcx, 328(%rsp)
	movq	%rcx, 336(%rsp)
	movq	%rcx, 344(%rsp)
	movq	%rcx, 352(%rsp)
	movq	%rcx, 360(%rsp)
	movq	%rcx, 368(%rsp)
	movq	%rcx, 376(%rsp)
	movq	%rax, 8(%rsp)
	jmp 	.Lsfj_p256_verify_x86$18
.Lsfj_p256_verify_x86$19:
	leaq	288(%rsp), %r8
	leaq	-296(%rsp), %rsp
	call	.Lp256_jac_dbl_pub$1
.Lsfj_p256_verify_x86$32:
	leaq	296(%rsp), %rsp
	movq	8(%rsp), %rax
	movswq	1152(%rsp,%rax,2), %rax
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$26
	cmpq	$0, %rax
	jnle	.Lsfj_p256_verify_x86$30
	negq	%rax
	decq	%rax
	shrq	$1, %rax
	shlq	$6, %rax
	movq	16(%rsp), %rcx
	addq	%rax, %rcx
	movq	(%rcx), %rsi
	movq	%rsi, 224(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 232(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 240(%rsp)
	movq	24(%rcx), %rax
	movq	%rax, 248(%rsp)
	movq	32(%rcx), %rax
	movq	40(%rcx), %rdx
	movq	48(%rcx), %r10
	movq	56(%rcx), %r9
	movq	%rax, %rsi
	orq 	%rdx, %rsi
	orq 	%r10, %rsi
	orq 	%r9, %rsi
	movq	$0, %rcx
	subq	%rsi, %rcx
	orq 	%rsi, %rcx
	sarq	$63, %rcx
	movq	$-1, %rsi
	subq	%rax, %rsi
	movq	$4294967295, %rax
	sbbq	%rdx, %rax
	movq	$0, %rdx
	sbbq	%r10, %rdx
	movq	$-4294967295, %r8
	sbbq	%r9, %r8
	andq	%rcx, %rsi
	andq	%rcx, %rax
	andq	%rcx, %rdx
	andq	%rcx, %r8
	movq	%rsi, 256(%rsp)
	movq	%rax, 264(%rsp)
	movq	%rdx, 272(%rsp)
	movq	%r8, 280(%rsp)
	jmp 	.Lsfj_p256_verify_x86$31
.Lsfj_p256_verify_x86$30:
	decq	%rax
	shrq	$1, %rax
	shlq	$6, %rax
	movq	16(%rsp), %rcx
	addq	%rax, %rcx
	movq	(%rcx), %rsi
	movq	%rsi, 224(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 232(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 240(%rsp)
	movq	24(%rcx), %rax
	movq	%rax, 248(%rsp)
	movq	32(%rcx), %rsi
	movq	%rsi, 256(%rsp)
	movq	40(%rcx), %rdx
	movq	%rdx, 264(%rsp)
	movq	48(%rcx), %rdx
	movq	%rdx, 272(%rsp)
	movq	56(%rcx), %rax
	movq	%rax, 280(%rsp)
.Lsfj_p256_verify_x86$31:
	leaq	288(%rsp), %r8
	leaq	224(%rsp), %rcx
	leaq	-360(%rsp), %rsp
	call	.Lp256_jac_madd_pub$1
.Lsfj_p256_verify_x86$29:
	leaq	360(%rsp), %rsp
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$26
	leaq	288(%rsp), %r8
	leaq	-296(%rsp), %rsp
	call	.Lp256_jac_dbl_pub$1
.Lsfj_p256_verify_x86$28:
	leaq	296(%rsp), %rsp
.Lsfj_p256_verify_x86$27:
.Lsfj_p256_verify_x86$26:
	movq	8(%rsp), %rax
	movswq	1666(%rsp,%rax,2), %rax
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$20
	cmpq	$0, %rax
	jnle	.Lsfj_p256_verify_x86$24
	negq	%rax
	decq	%rax
	shrq	$1, %rax
	shlq	$3, %rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 224(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 232(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 240(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 248(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rsi
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	incq	%rax
	movq	384(%rsp,%rax,8), %r10
	incq	%rax
	movq	384(%rsp,%rax,8), %rax
	movq	%rsi, %rdx
	orq 	%rcx, %rdx
	orq 	%r10, %rdx
	orq 	%rax, %rdx
	movq	$0, %rdi
	subq	%rdx, %rdi
	orq 	%rdx, %rdi
	sarq	$63, %rdi
	movq	$-1, %r9
	subq	%rsi, %r9
	movq	$4294967295, %rdx
	sbbq	%rcx, %rdx
	movq	$0, %rcx
	sbbq	%r10, %rcx
	movq	$-4294967295, %r8
	sbbq	%rax, %r8
	andq	%rdi, %r9
	andq	%rdi, %rdx
	andq	%rdi, %rcx
	andq	%rdi, %r8
	movq	%r9, 256(%rsp)
	movq	%rdx, 264(%rsp)
	movq	%rcx, 272(%rsp)
	movq	%r8, 280(%rsp)
	jmp 	.Lsfj_p256_verify_x86$25
.Lsfj_p256_verify_x86$24:
	decq	%rax
	shrq	$1, %rax
	shlq	$3, %rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 224(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 232(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 240(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 248(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 256(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 264(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rcx
	movq	%rcx, 272(%rsp)
	incq	%rax
	movq	384(%rsp,%rax,8), %rax
	movq	%rax, 280(%rsp)
.Lsfj_p256_verify_x86$25:
	leaq	288(%rsp), %r8
	leaq	224(%rsp), %rcx
	leaq	-360(%rsp), %rsp
	call	.Lp256_jac_madd_pub$1
.Lsfj_p256_verify_x86$23:
	leaq	360(%rsp), %rsp
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$20
	leaq	288(%rsp), %r8
	leaq	-296(%rsp), %rsp
	call	.Lp256_jac_dbl_pub$1
.Lsfj_p256_verify_x86$22:
	leaq	296(%rsp), %rsp
.Lsfj_p256_verify_x86$21:
.Lsfj_p256_verify_x86$20:
	movq	8(%rsp), %rax
	decq	%rax
	movq	%rax, 8(%rsp)
.Lsfj_p256_verify_x86$18:
	cmpq	$0, %rax
	jnl 	.Lsfj_p256_verify_x86$19
	movq	352(%rsp), %rax
	movq	360(%rsp), %rcx
	movq	368(%rsp), %r10
	movq	376(%rsp), %r9
	movq	%rax, %rdx
	orq 	%rcx, %rdx
	orq 	%r10, %rdx
	orq 	%r9, %rdx
	cmpq	$0, %rdx
	je  	.Lsfj_p256_verify_x86$1
	movq	%rax, 56(%rsp)
	movq	%rcx, 64(%rsp)
	movq	%r10, 72(%rsp)
	movq	%r9, 80(%rsp)
	movq	$1, %rax
	leaq	56(%rsp), %rcx
	leaq	-72(%rsp), %rsp
	call	.Lfp_sqr_n_pub$1
.Lsfj_p256_verify_x86$17:
	leaq	72(%rsp), %rsp
	leaq	120(%rsp), %rdi
	leaq	24(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_verify_x86$16:
	leaq	64(%rsp), %rsp
	leaq	120(%rsp), %rax
	leaq	56(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_verify_x86$15:
	leaq	64(%rsp), %rsp
	movq	288(%rsp), %rax
	xorq	120(%rsp), %rax
	movq	296(%rsp), %rdx
	xorq	128(%rsp), %rdx
	orq 	%rdx, %rax
	movq	304(%rsp), %rdx
	xorq	136(%rsp), %rdx
	orq 	%rdx, %rax
	movq	312(%rsp), %rdx
	xorq	144(%rsp), %rdx
	orq 	%rdx, %rax
	cmpq	$0, %rax
	je  	.Lsfj_p256_verify_x86$8
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rsi
	movq	40(%rsp), %rdx
	movq	48(%rsp), %rdi
	movq	%rdx, %rax
	orq 	%rdi, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_p256_verify_x86$1
	movq	$884452912994769582, %rax
	movq	%rcx, %r8
	subq	%rax, %r8
	movq	$4834901530490986875, %rax
	movq	%rsi, %r8
	sbbq	%rax, %r8
	jnb 	.Lsfj_p256_verify_x86$1
	movq	$-884452912994769583, %rax
	addq	%rax, %rcx
	movq	$-4834901526196019580, %rax
	adcq	%rax, %rsi
	movq	$-1, %rax
	adcq	%rax, %rdx
	movq	$-4294967296, %rax
	adcq	%rax, %rdi
	movq	%rcx, 24(%rsp)
	movq	%rsi, 32(%rsp)
	movq	%rdx, 40(%rsp)
	movq	%rdi, 48(%rsp)
	leaq	120(%rsp), %rdi
	leaq	24(%rsp), %rax
	leaq	-64(%rsp), %rsp
	call	.Lfp_to_mont_cold_pub$1
.Lsfj_p256_verify_x86$14:
	leaq	64(%rsp), %rsp
	leaq	120(%rsp), %rax
	leaq	56(%rsp), %rcx
	leaq	-64(%rsp), %rsp
	call	.Lfp_mul_cold_pub$1
.Lsfj_p256_verify_x86$13:
	leaq	64(%rsp), %rsp
	movq	288(%rsp), %rax
	xorq	120(%rsp), %rax
	movq	296(%rsp), %rdx
	xorq	128(%rsp), %rdx
	orq 	%rdx, %rax
	movq	304(%rsp), %rdx
	xorq	136(%rsp), %rdx
	orq 	%rdx, %rax
	movq	312(%rsp), %rdx
	xorq	144(%rsp), %rdx
	orq 	%rdx, %rax
	cmpq	$0, %rax
	jne 	.Lsfj_p256_verify_x86$1
	movq	$0, %rax
	movq	%rax, (%rsp)
.Lsfj_p256_verify_x86$12:
.Lsfj_p256_verify_x86$11:
.Lsfj_p256_verify_x86$10:
	jmp 	.Lsfj_p256_verify_x86$1
.Lsfj_p256_verify_x86$8:
	movq	$0, %rax
	movq	%rax, (%rsp)
.Lsfj_p256_verify_x86$9:
.Lsfj_p256_verify_x86$7:
.Lsfj_p256_verify_x86$6:
.Lsfj_p256_verify_x86$5:
.Lsfj_p256_verify_x86$4:
.Lsfj_p256_verify_x86$3:
.Lsfj_p256_verify_x86$2:
.Lsfj_p256_verify_x86$1:
	movq	(%rsp), %rax
	movq	2184(%rsp), %rbx
	movq	2192(%rsp), %rbp
	movq	2200(%rsp), %r12
	movq	2208(%rsp), %r13
	movq	2216(%rsp), %r14
	movq	2224(%rsp), %rsp
	ret
.Lp256_curve_rhs_pub$1:
	movq	(%rcx), %rsi
	movq	%rsi, 16(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 24(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 32(%rsp)
	movq	24(%rcx), %rcx
	movq	%rcx, 40(%rsp)
	xorl	%r9d, %r9d
	movq	16(%rsp), %r11
	movq	24(%rsp), %rcx
	movq	%r11, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	32(%rsp), %rsi
	movq	%r11, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	40(%rsp), %r10
	movq	%r11, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %rsi
	adcxq	%r9, %r10
	xorl	%r9d, %r9d
	movq	24(%rsp), %r11
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r10
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r10
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%ebx, %ebx
	movq	32(%rsp), %rdx
	movq	40(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%rbx, %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r10, %r10
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	xorl	%edx, %edx
	movq	16(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	movq	%rbp, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	24(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	movq	32(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adcxq	%rdx, %r11
	movq	40(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adcxq	%rdx, %rbx
	movq	8(%rsp), %rdx
	movq	%r10, 48(%rsp)
	movq	%r11, 56(%rsp)
	movq	%r9, 64(%rsp)
	movq	%rbx, 72(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %r10
	xorl	%ebp, %ebp
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %rdi
	xorl	%ebp, %ebp
	adcxq	%r11, %rcx
	adcxq	%rbx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rbx
	shrq	$32, %rbx
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%r11, %rsi
	adcxq	%rbx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbp, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%ebx, %ebx
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%rbx, %r9
	xorl	%esi, %esi
	movq	$0, %rdx
	movq	48(%rsp), %r11
	adcxq	%r11, %r10
	movq	56(%rsp), %r11
	adcxq	%r11, %rdi
	movq	64(%rsp), %r11
	adcxq	%r11, %rcx
	movq	72(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rsi, %rdx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rbx
	cmovb	%r9, %rbp
	movq	%rsi, 48(%rsp)
	movq	%r11, 56(%rsp)
	movq	%rbx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	xorl	%ecx, %ecx
	movq	16(%rsp), %rsi
	movq	48(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	56(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	64(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	72(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	24(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	32(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	40(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 80(%rsp)
	movq	%r11, 88(%rsp)
	movq	%rdx, 96(%rsp)
	movq	%rbp, 104(%rsp)
	movq	16(%rsp), %rdi
	movq	24(%rsp), %rdx
	movq	32(%rsp), %r11
	movq	40(%rsp), %rbx
	xorl	%ecx, %ecx
	movq	$0, %rbp
	adcxq	%rdi, %rdi
	adcxq	%rdx, %rdx
	adcxq	%r11, %r11
	adcxq	%rbx, %rbx
	adcxq	%rcx, %rbp
	movq	%rdi, %rsi
	movq	%rdx, %rcx
	movq	%r11, %r10
	movq	%rbx, %r9
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %rcx
	movq	$0, %r12
	sbbq	%r12, %r10
	movq	$-4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rbp
	cmovb	%rdi, %rsi
	cmovb	%rdx, %rcx
	cmovb	%r11, %r10
	cmovb	%rbx, %r9
	movq	16(%rsp), %rdi
	movq	24(%rsp), %r11
	movq	32(%rsp), %rbx
	movq	40(%rsp), %rbp
	xorl	%r12d, %r12d
	movq	$0, %rdx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r12, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rbx
	cmovb	%r9, %rbp
	movq	%rdi, 48(%rsp)
	movq	%r11, 56(%rsp)
	movq	%rbx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	movq	80(%rsp), %rsi
	movq	88(%rsp), %rcx
	movq	96(%rsp), %r10
	movq	104(%rsp), %r9
	movq	48(%rsp), %rdi
	movq	56(%rsp), %r11
	movq	64(%rsp), %rdx
	movq	72(%rsp), %rbp
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 80(%rsp)
	movq	%rcx, 88(%rsp)
	movq	%r10, 96(%rsp)
	movq	%r9, 104(%rsp)
	movq	$-2838148052449706529, %rcx
	movq	%rcx, 48(%rsp)
	movq	$-5985277524727025520, %rcx
	movq	%rcx, 56(%rsp)
	movq	$-1899920169839284522, %rcx
	movq	%rcx, 64(%rsp)
	movq	$-2580555864783501260, %rcx
	movq	%rcx, 72(%rsp)
	movq	80(%rsp), %rsi
	movq	88(%rsp), %rcx
	movq	96(%rsp), %r10
	movq	104(%rsp), %r9
	movq	48(%rsp), %rdi
	movq	56(%rsp), %r11
	movq	64(%rsp), %rbx
	movq	72(%rsp), %rbp
	xorl	%r12d, %r12d
	movq	$0, %rdx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r12, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rbx
	cmovb	%r9, %rbp
	movq	%rdi, (%rax)
	movq	%r11, 8(%rax)
	movq	%rbx, 16(%rax)
	movq	%rbp, 24(%rax)
	ret
.Lfp_to_mont_cold_pub$1:
	movq	(%rax), %rcx
	movq	%rcx, 8(%rsp)
	movq	8(%rax), %rcx
	movq	%rcx, 16(%rsp)
	movq	16(%rax), %rcx
	movq	%rcx, 24(%rsp)
	movq	24(%rax), %rax
	movq	%rax, 32(%rsp)
	movq	$3, %rcx
	movq	%rcx, 40(%rsp)
	movq	$-17179869185, %rax
	movq	%rax, 48(%rsp)
	movq	$-2, %rcx
	movq	%rcx, 56(%rsp)
	movq	$21474836477, %rax
	movq	%rax, 64(%rsp)
	xorl	%ecx, %ecx
	movq	40(%rsp), %rsi
	movq	8(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r11, %rax
	movq	16(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rax
	movq	24(%rsp), %r10
	movq	%rsi, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r9
	movq	32(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r10
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	48(%rsp), %r11
	xorl	%ebx, %ebx
	movq	8(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
	adoxq	%rdx, %r9
	movq	16(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %r10
	movq	24(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rsi
	movq	32(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%rbx, %r10
	movq	$-4294967295, %rdx
	movq	%rdx, %rbx
	movq	%rax, %rdx
	mulxq	%rbx, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	56(%rsp), %r11
	xorl	%ebx, %ebx
	movq	8(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %r10
	movq	16(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rsi
	movq	24(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	32(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%rbx, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %r10
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	64(%rsp), %r11
	xorl	%ebx, %ebx
	movq	8(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rsi
	movq	16(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	24(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %rax
	movq	32(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%r10, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r10d, %r10d
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r10, %rbx
	movq	%rsi, %r10
	movq	%rcx, %r11
	movq	%rax, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %r10
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r10
	cmovb	%rcx, %r11
	cmovb	%rax, %rdx
	cmovb	%r9, %rbp
	movq	%r10, (%rdi)
	movq	%r11, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%rbp, 24(%rdi)
	ret
.Lfp_mul_cold_pub$1:
	movq	(%rax), %rdx
	movq	%rdx, 8(%rsp)
	movq	8(%rax), %rdx
	movq	%rdx, 16(%rsp)
	movq	16(%rax), %rdx
	movq	%rdx, 24(%rsp)
	movq	24(%rax), %rsi
	movq	%rsi, 32(%rsp)
	movq	(%rcx), %rdx
	movq	%rdx, 40(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 48(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 56(%rsp)
	movq	24(%rcx), %rcx
	movq	%rcx, 64(%rsp)
	xorl	%ecx, %ecx
	movq	40(%rsp), %rsi
	movq	8(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	16(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	24(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	32(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%r8, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	48(%rsp), %r11
	xorl	%r8d, %r8d
	movq	8(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %rdi
	movq	16(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r8, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r8, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	56(%rsp), %r11
	xorl	%r8d, %r8d
	movq	8(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	16(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r8, %rsi
	movq	$-4294967295, %r8
	mulxq	%r8, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	64(%rsp), %r11
	xorl	%r8d, %r8d
	movq	8(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	16(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r10
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%r8, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r9
	shrq	$32, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %rsi
	adcxq	%r9, %rcx
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %r8
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r8
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %r8
	movq	%r9, (%rax)
	movq	%r11, 8(%rax)
	movq	%rdx, 16(%rax)
	movq	%r8, 24(%rax)
	ret
.Lfp_sqr_n_pub$1:
	movq	(%rcx), %rdx
	movq	%rdx, 16(%rsp)
	movq	8(%rcx), %rdx
	movq	%rdx, 24(%rsp)
	movq	16(%rcx), %rdx
	movq	%rdx, 32(%rsp)
	movq	24(%rcx), %rsi
	movq	%rsi, 40(%rsp)
	jmp 	.Lfp_sqr_n_pub$2
.Lfp_sqr_n_pub$3:
	xorl	%r11d, %r11d
	movq	16(%rsp), %r10
	movq	24(%rsp), %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rdi, %rsi
	movq	32(%rsp), %r9
	movq	%r10, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %r9
	adcxq	%r11, %r10
	xorl	%ebx, %ebx
	movq	24(%rsp), %r11
	movq	32(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %r10
	movq	40(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rdx, %r11
	adcxq	%rdx, %r10
	adoxq	%rbx, %r11
	adcxq	%rbx, %r11
	xorl	%ebp, %ebp
	movq	32(%rsp), %rdx
	movq	40(%rsp), %rbx
	mulxq	%rbx, %rdx, %rbx
	adcxq	%rdx, %r11
	adcxq	%rbp, %rbx
	xorl	%edx, %edx
	movq	$0, %rbp
	adcxq	%rdi, %rdi
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r10, %r10
	adcxq	%r11, %r11
	adcxq	%rbx, %rbx
	adcxq	%rdx, %rbp
	xorl	%edx, %edx
	movq	16(%rsp), %r12
	movq	%r12, %rdx
	mulxq	%r12, %r12, %rdx
	movq	%r12, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	24(%rsp), %r12
	movq	%r12, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rsi
	adcxq	%rdx, %r9
	movq	32(%rsp), %r12
	movq	%r12, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %r10
	adcxq	%rdx, %r11
	movq	40(%rsp), %r12
	movq	%r12, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rbx
	adcxq	%rdx, %rbp
	movq	8(%rsp), %rdx
	movq	%r10, 48(%rsp)
	movq	%r11, 56(%rsp)
	movq	%rbx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	movq	$-4294967295, %r11
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %r10
	xorl	%r12d, %r12d
	adcxq	%rbx, %rdi
	adcxq	%rbp, %rsi
	adcxq	%rdx, %r9
	adcxq	%r12, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %rdi
	xorl	%r12d, %r12d
	adcxq	%rbx, %rsi
	adcxq	%rbp, %r9
	adcxq	%rdx, %r10
	adcxq	%r12, %rdi
	movq	%rsi, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %rsi
	xorl	%r12d, %r12d
	adcxq	%rbx, %r9
	adcxq	%rbp, %r10
	adcxq	%rdx, %rdi
	adcxq	%r12, %rsi
	movq	%r9, %rdx
	movq	%rdx, %rbx
	shlq	$32, %rbx
	movq	%rdx, %rbp
	shrq	$32, %rbp
	mulxq	%r11, %rdx, %r9
	xorl	%r11d, %r11d
	adcxq	%rbx, %r10
	adcxq	%rbp, %rdi
	adcxq	%rdx, %rsi
	adcxq	%r11, %r9
	xorl	%r11d, %r11d
	movq	$0, %rdx
	movq	48(%rsp), %rbx
	adcxq	%rbx, %r10
	movq	56(%rsp), %rbx
	adcxq	%rbx, %rdi
	movq	64(%rsp), %rbx
	adcxq	%rbx, %rsi
	movq	72(%rsp), %rbx
	adcxq	%rbx, %r9
	adcxq	%r11, %rdx
	movq	%r10, %r11
	movq	%rdi, %rbx
	movq	%rsi, %rbp
	movq	%r9, %r12
	movq	$-1, %r13
	subq	%r13, %r11
	movq	$4294967295, %r13
	sbbq	%r13, %rbx
	movq	$0, %r13
	sbbq	%r13, %rbp
	movq	$-4294967295, %r13
	sbbq	%r13, %r12
	movq	$0, %r13
	sbbq	%r13, %rdx
	cmovb	%r10, %r11
	cmovb	%rdi, %rbx
	cmovb	%rsi, %rbp
	cmovb	%r9, %r12
	movq	%r11, 16(%rsp)
	movq	%rbx, 24(%rsp)
	movq	%rbp, 32(%rsp)
	movq	%r12, 40(%rsp)
	decq	%rax
.Lfp_sqr_n_pub$2:
	cmpq	$0, %rax
	jnbe	.Lfp_sqr_n_pub$3
	movq	16(%rsp), %rdx
	movq	%rdx, (%rcx)
	movq	24(%rsp), %rax
	movq	%rax, 8(%rcx)
	movq	32(%rsp), %rdx
	movq	%rdx, 16(%rcx)
	movq	40(%rsp), %rax
	movq	%rax, 24(%rcx)
	ret
.Lp256_wnaf_encode_pub$1:
	movq	$0, %rdx
	movq	$0, %rsi
	jmp 	.Lp256_wnaf_encode_pub$7
.Lp256_wnaf_encode_pub$8:
	movw	%si, (%rax,%rdx,2)
	incq	%rdx
.Lp256_wnaf_encode_pub$7:
	cmpq	$257, %rdx
	jb  	.Lp256_wnaf_encode_pub$8
	movq	(%r8), %rsi
	movq	8(%r8), %rdi
	movq	16(%r8), %rdx
	movq	24(%r8), %r8
	movq	$0, %r9
	movq	$1, %r10
	shlq	%cl, %r10
	movq	%r10, %rcx
	decq	%rcx
	movq	%r10, %r11
	shrq	$1, %r11
	movq	$0, %rbp
	movq	$0, %rbx
	movq	%rsi, %r12
	orq 	%rdi, %r12
	orq 	%rdx, %r12
	orq 	%r8, %r12
	orq 	%r9, %r12
	jmp 	.Lp256_wnaf_encode_pub$2
.Lp256_wnaf_encode_pub$3:
	movq	%rsi, %r12
	andq	$1, %r12
	cmpq	$0, %r12
	je  	.Lp256_wnaf_encode_pub$4
	movq	%rsi, %rbp
	andq	%rcx, %rbp
	cmpq	%r11, %rbp
	jnb 	.Lp256_wnaf_encode_pub$5
	subq	%rbp, %rsi
	jmp 	.Lp256_wnaf_encode_pub$6
.Lp256_wnaf_encode_pub$5:
	movq	%r10, %r12
	subq	%rbp, %r12
	subq	%r10, %rbp
	addq	%r12, %rsi
	movq	$0, %r12
	adcq	%r12, %rdi
	adcq	%r12, %rdx
	adcq	%r12, %r8
	adcq	%r12, %r9
.Lp256_wnaf_encode_pub$6:
	movw	%bp, (%rax,%rbx,2)
	movq	%rbx, %rbp
.Lp256_wnaf_encode_pub$4:
	shrq	$1, %rsi
	movq	%rdi, %r12
	shlq	$63, %r12
	orq 	%r12, %rsi
	shrq	$1, %rdi
	movq	%rdx, %r12
	shlq	$63, %r12
	orq 	%r12, %rdi
	shrq	$1, %rdx
	movq	%r8, %r12
	shlq	$63, %r12
	orq 	%r12, %rdx
	shrq	$1, %r8
	movq	%r9, %r12
	shlq	$63, %r12
	orq 	%r12, %r8
	shrq	$1, %r9
	incq	%rbx
	movq	%rsi, %r12
	orq 	%rdi, %r12
	orq 	%rdx, %r12
	orq 	%r8, %r12
	orq 	%r9, %r12
.Lp256_wnaf_encode_pub$2:
	cmpq	$0, %r12
	jne 	.Lp256_wnaf_encode_pub$3
	ret
.Lp256_q_coz_bwd$1:
	movq	736(%rax), %rcx
	movq	%rcx, 24(%rsp)
	movq	744(%rax), %rcx
	movq	%rcx, 32(%rsp)
	movq	752(%rax), %rcx
	movq	%rcx, 40(%rsp)
	movq	760(%rax), %rcx
	movq	%rcx, 48(%rsp)
	movq	$7, %rcx
	movq	%rcx, 8(%rsp)
	jmp 	.Lp256_q_coz_bwd$2
.Lp256_q_coz_bwd$3:
	xorl	%r8d, %r8d
	movq	24(%rsp), %r9
	movq	32(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	40(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	48(%rsp), %r10
	movq	%r9, %rdx
	mulxq	%r10, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%r8, %r9
	xorl	%r10d, %r10d
	movq	32(%rsp), %r11
	movq	40(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %r9
	movq	48(%rsp), %r8
	movq	%r11, %rdx
	mulxq	%r8, %rdx, %r8
	adcxq	%rdx, %r9
	adoxq	%r10, %r8
	adcxq	%r10, %r8
	xorl	%r10d, %r10d
	movq	40(%rsp), %rdx
	movq	48(%rsp), %r11
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %r8
	adcxq	%r10, %r11
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r8, %r8
	adcxq	%r11, %r11
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	24(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 16(%rsp)
	adcxq	%rdx, %rdi
	movq	32(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r8
	movq	48(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r11
	adcxq	%rdx, %r10
	movq	16(%rsp), %rdx
	movq	%r9, 216(%rsp)
	movq	%r8, 224(%rsp)
	movq	%r11, 232(%rsp)
	movq	%r10, 240(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%r9, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r8, %rdi
	adcxq	%r11, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r11
	shrq	$32, %r11
	mulxq	%r9, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r8, %rcx
	adcxq	%r11, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r8
	shlq	$32, %r8
	movq	%rcx, %r11
	shrq	$32, %r11
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r8, %rsi
	adcxq	%r11, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r11, %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	216(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	224(%rsp), %r8
	adcxq	%r8, %rdi
	movq	232(%rsp), %r11
	adcxq	%r11, %rcx
	movq	240(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rdx
	movq	%r9, %r8
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r8
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rdx
	cmovb	%r9, %r8
	movq	%rsi, 184(%rsp)
	movq	%r11, 192(%rsp)
	movq	%rdx, 200(%rsp)
	movq	%r8, 208(%rsp)
	xorl	%ecx, %ecx
	movq	24(%rsp), %rsi
	movq	184(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	192(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	200(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	208(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%r8, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	32(%rsp), %r11
	xorl	%r8d, %r8d
	movq	184(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %rdi
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r8, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r8, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	40(%rsp), %r11
	xorl	%r8d, %r8d
	movq	184(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r8, %rsi
	movq	$-4294967295, %r8
	mulxq	%r8, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	48(%rsp), %r11
	xorl	%r8d, %r8d
	movq	184(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r10
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%r8, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r9
	shrq	$32, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %rsi
	adcxq	%r9, %rcx
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %r8
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r8
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %r8
	movq	%r9, 152(%rsp)
	movq	%r11, 160(%rsp)
	movq	%rdx, 168(%rsp)
	movq	%r8, 176(%rsp)
	movq	8(%rsp), %r8
	shlq	$3, %r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 120(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 128(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 136(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 144(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 88(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 96(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 104(%rsp)
	incq	%r8
	movq	(%rax,%r8,8), %rcx
	movq	%rcx, 112(%rsp)
	movq	8(%rsp), %r8
	shlq	$3, %r8
	xorl	%ecx, %ecx
	movq	184(%rsp), %rsi
	movq	120(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	128(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	136(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	144(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	192(%rsp), %r11
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rdi
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %rdi
	adcxq	%rbx, %r9
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	200(%rsp), %r11
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%rbx, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	208(%rsp), %r11
	xorl	%ebx, %ebx
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r9d, %r9d
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r9, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %rbp
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %rbp
	movq	%r9, (%rax,%r8,8)
	incq	%r8
	movq	%r11, (%rax,%r8,8)
	incq	%r8
	movq	%rdx, (%rax,%r8,8)
	incq	%r8
	movq	%rbp, (%rax,%r8,8)
	incq	%r8
	xorl	%ecx, %ecx
	movq	152(%rsp), %rsi
	movq	88(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	96(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	104(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	112(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	160(%rsp), %r11
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	168(%rsp), %r11
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	176(%rsp), %r11
	xorl	%ebx, %ebx
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, (%rax,%r8,8)
	incq	%r8
	movq	%r11, (%rax,%r8,8)
	incq	%r8
	movq	%rdx, (%rax,%r8,8)
	incq	%r8
	movq	%rbp, (%rax,%r8,8)
	movq	8(%rsp), %rcx
	cmpq	$1, %rcx
	jbe 	.Lp256_q_coz_bwd$4
	decq	%rcx
	shlq	$2, %rcx
	addq	$64, %rcx
	movq	(%rax,%rcx,8), %rdx
	movq	%rdx, 56(%rsp)
	incq	%rcx
	movq	(%rax,%rcx,8), %rdx
	movq	%rdx, 64(%rsp)
	incq	%rcx
	movq	(%rax,%rcx,8), %rdx
	movq	%rdx, 72(%rsp)
	incq	%rcx
	movq	(%rax,%rcx,8), %rcx
	movq	%rcx, 80(%rsp)
	xorl	%ecx, %ecx
	movq	56(%rsp), %rsi
	movq	24(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	32(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	40(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	48(%rsp), %r8
	movq	%rsi, %rdx
	mulxq	%r8, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%r8, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	64(%rsp), %r11
	xorl	%r8d, %r8d
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r10
	adoxq	%rdx, %r9
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r8, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r8, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	72(%rsp), %r11
	xorl	%r8d, %r8d
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%r8, %r10
	movq	%r9, %rdx
	movq	%rdx, %r8
	shlq	$32, %r8
	movq	%rdx, %r9
	shrq	$32, %r9
	xorl	%r11d, %r11d
	adcxq	%r8, %rdi
	adcxq	%r9, %rsi
	movq	$-4294967295, %r8
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	80(%rsp), %r11
	xorl	%r8d, %r8d
	movq	24(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r10
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%r8, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r8
	shrq	$32, %r8
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r8, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %r8
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r8
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %r8
	movq	%rdi, 24(%rsp)
	movq	%r11, 32(%rsp)
	movq	%rdx, 40(%rsp)
	movq	%r8, 48(%rsp)
.Lp256_q_coz_bwd$4:
	movq	8(%rsp), %rcx
	decq	%rcx
	movq	%rcx, 8(%rsp)
.Lp256_q_coz_bwd$2:
	cmpq	$1, %rcx
	jnb 	.Lp256_q_coz_bwd$3
	ret
.Lp256_q_coz_fwd$1:
	movq	(%rax), %rcx
	movq	8(%rax), %rdx
	movq	16(%rax), %rsi
	movq	24(%rax), %rdi
	movq	%rcx, 32(%rsp)
	movq	%rdx, 40(%rsp)
	movq	%rsi, 48(%rsp)
	movq	%rdi, 56(%rsp)
	movq	%rcx, (%r8)
	movq	%rdx, 8(%r8)
	movq	%rsi, 16(%r8)
	movq	%rdi, 24(%r8)
	movq	32(%rax), %rcx
	movq	40(%rax), %rdx
	movq	48(%rax), %rsi
	movq	56(%rax), %rax
	movq	%rcx, 64(%rsp)
	movq	%rdx, 72(%rsp)
	movq	%rsi, 80(%rsp)
	movq	%rax, 88(%rsp)
	movq	%rcx, 32(%r8)
	movq	%rdx, 40(%r8)
	movq	%rsi, 48(%r8)
	movq	%rax, 56(%r8)
	movq	$1, %rcx
	movq	%rcx, 96(%rsp)
	movq	$-4294967296, %rax
	movq	%rax, 104(%rsp)
	movq	$-1, %rcx
	movq	%rcx, 112(%rsp)
	movq	$4294967294, %rax
	movq	%rax, 120(%rsp)
	xorl	%r9d, %r9d
	movq	64(%rsp), %rax
	movq	72(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	80(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	88(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	72(%rsp), %r10
	movq	80(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	88(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	80(%rsp), %rdx
	movq	88(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	64(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	72(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	80(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	88(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 128(%rsp)
	movq	%r11, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%r10, 152(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	128(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	136(%rsp), %r11
	adcxq	%r11, %rdi
	movq	144(%rsp), %r9
	adcxq	%r9, %rcx
	movq	152(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	xorl	%ecx, %ecx
	movq	128(%rsp), %rsi
	movq	32(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	40(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	48(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	56(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	136(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	144(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r10, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	152(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %rdi
	adcxq	%r10, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r11
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r11
	movq	%r9, 160(%rsp)
	movq	%r10, 168(%rsp)
	movq	%rdx, 176(%rsp)
	movq	%r11, 184(%rsp)
	xorl	%r9d, %r9d
	movq	32(%rsp), %rax
	movq	40(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	48(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	56(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	40(%rsp), %r10
	movq	48(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	56(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	48(%rsp), %rdx
	movq	56(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	32(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	40(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	56(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 192(%rsp)
	movq	%r11, 200(%rsp)
	movq	%r9, 208(%rsp)
	movq	%r10, 216(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	192(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	200(%rsp), %r11
	adcxq	%r11, %rdi
	movq	208(%rsp), %r9
	adcxq	%r9, %rcx
	movq	216(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 192(%rsp)
	movq	%r9, 200(%rsp)
	movq	%rdx, 208(%rsp)
	movq	%r11, 216(%rsp)
	movq	192(%rsp), %rsi
	movq	200(%rsp), %rcx
	movq	208(%rsp), %r10
	movq	216(%rsp), %r9
	movq	96(%rsp), %rdi
	movq	104(%rsp), %r11
	movq	112(%rsp), %rdx
	movq	120(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 96(%rsp)
	movq	%rcx, 104(%rsp)
	movq	%r10, 112(%rsp)
	movq	%r9, 120(%rsp)
	movq	96(%rsp), %rsi
	movq	104(%rsp), %rcx
	movq	112(%rsp), %r10
	movq	120(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %rdx
	movq	%r10, %r11
	movq	%r9, %rax
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %rdx
	movq	$0, %r12
	sbbq	%r12, %r11
	movq	$-4294967295, %r12
	sbbq	%r12, %rax
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %rdx
	cmovb	%r10, %r11
	cmovb	%r9, %rax
	movq	96(%rsp), %rcx
	movq	104(%rsp), %rsi
	movq	112(%rsp), %r9
	movq	120(%rsp), %r10
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%rcx, %rdi
	adcxq	%rsi, %rdx
	adcxq	%r9, %r11
	adcxq	%r10, %rax
	adcxq	%rbx, %rbp
	movq	%rdi, %rcx
	movq	%rdx, %rsi
	movq	%r11, %r10
	movq	%rax, %r9
	movq	%rbp, %rbx
	movq	$-1, %r12
	subq	%r12, %rcx
	movq	$4294967295, %r12
	sbbq	%r12, %rsi
	movq	$0, %r12
	sbbq	%r12, %r10
	movq	$-4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rdi, %rcx
	cmovb	%rdx, %rsi
	cmovb	%r11, %r10
	cmovb	%rax, %r9
	movq	%rcx, 96(%rsp)
	movq	%rsi, 104(%rsp)
	movq	%r10, 112(%rsp)
	movq	%r9, 120(%rsp)
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rcx
	movq	80(%rsp), %r10
	movq	88(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %rdx
	movq	%r10, %r11
	movq	%rax, %r9
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %rdx
	movq	$0, %r12
	sbbq	%r12, %r11
	movq	$-4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %rdx
	cmovb	%r10, %r11
	cmovb	%rax, %r9
	movq	%rdi, 192(%rsp)
	movq	%rdx, 200(%rsp)
	movq	%r11, 208(%rsp)
	movq	%r9, 216(%rsp)
	movq	$0, %rax
	movq	%rax, 8(%rsp)
	orq 	%rdx, %rdi
	orq 	%r11, %rdi
	orq 	%r9, %rdi
	cmpq	$0, %rdi
	je  	.Lp256_q_coz_fwd$2
	movq	160(%rsp), %rsi
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r10
	movq	184(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 160(%rsp)
	movq	%r9, 168(%rsp)
	movq	%rdx, 176(%rsp)
	movq	%r11, 184(%rsp)
	movq	160(%rsp), %rsi
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r10
	movq	184(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 160(%rsp)
	movq	%r9, 168(%rsp)
	movq	%rdx, 176(%rsp)
	movq	%r11, 184(%rsp)
	movq	160(%rsp), %rsi
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r10
	movq	184(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 224(%rsp)
	movq	%r9, 232(%rsp)
	movq	%rdx, 240(%rsp)
	movq	%r11, 248(%rsp)
	xorl	%r9d, %r9d
	movq	96(%rsp), %rax
	movq	104(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	112(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	120(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	104(%rsp), %r10
	movq	112(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	120(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	112(%rsp), %rdx
	movq	120(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	96(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 16(%rsp)
	adcxq	%rdx, %rdi
	movq	104(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	112(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	120(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	16(%rsp), %rdx
	movq	%rax, 256(%rsp)
	movq	%r11, 264(%rsp)
	movq	%r9, 272(%rsp)
	movq	%r10, 280(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	256(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	264(%rsp), %r11
	adcxq	%r11, %rdi
	movq	272(%rsp), %r9
	adcxq	%r9, %rcx
	movq	280(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 256(%rsp)
	movq	%r9, 264(%rsp)
	movq	%rdx, 272(%rsp)
	movq	%r11, 280(%rsp)
	movq	256(%rsp), %rsi
	movq	264(%rsp), %rcx
	movq	272(%rsp), %r10
	movq	280(%rsp), %r9
	movq	224(%rsp), %rdi
	movq	232(%rsp), %r11
	movq	240(%rsp), %rdx
	movq	248(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 224(%rsp)
	movq	%rcx, 232(%rsp)
	movq	%r10, 240(%rsp)
	movq	%r9, 248(%rsp)
	xorl	%r9d, %r9d
	movq	128(%rsp), %rax
	movq	136(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	144(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	152(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	136(%rsp), %r10
	movq	144(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	152(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	144(%rsp), %rdx
	movq	152(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	128(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 16(%rsp)
	adcxq	%rdx, %rdi
	movq	136(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	144(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	152(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	16(%rsp), %rdx
	movq	%rax, 128(%rsp)
	movq	%r11, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%r10, 152(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	128(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	136(%rsp), %r11
	adcxq	%r11, %rdi
	movq	144(%rsp), %r9
	adcxq	%r9, %rcx
	movq	152(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	128(%rsp), %rsi
	movq	136(%rsp), %rcx
	movq	144(%rsp), %r10
	movq	152(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	128(%rsp), %rsi
	movq	136(%rsp), %rcx
	movq	144(%rsp), %r10
	movq	152(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	128(%rsp), %rsi
	movq	136(%rsp), %rcx
	movq	144(%rsp), %r10
	movq	152(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	160(%rsp), %rsi
	movq	168(%rsp), %rcx
	movq	176(%rsp), %r10
	movq	184(%rsp), %r9
	movq	224(%rsp), %rdi
	movq	232(%rsp), %r11
	movq	240(%rsp), %rdx
	movq	248(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 256(%rsp)
	movq	%rcx, 264(%rsp)
	movq	%r10, 272(%rsp)
	movq	%r9, 280(%rsp)
	xorl	%ecx, %ecx
	movq	256(%rsp), %rsi
	movq	96(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	104(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	112(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	120(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	264(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	272(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r10, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	280(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %rdi
	adcxq	%r10, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r11
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r11
	movq	%r9, 96(%rsp)
	movq	%r10, 104(%rsp)
	movq	%rdx, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	96(%rsp), %rsi
	movq	104(%rsp), %rcx
	movq	112(%rsp), %r10
	movq	120(%rsp), %r9
	movq	128(%rsp), %rdi
	movq	136(%rsp), %r11
	movq	144(%rsp), %rdx
	movq	152(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 96(%rsp)
	movq	%rcx, 104(%rsp)
	movq	%r10, 112(%rsp)
	movq	%r9, 120(%rsp)
	xorl	%r9d, %r9d
	movq	192(%rsp), %rax
	movq	200(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	208(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	216(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	200(%rsp), %r10
	movq	208(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	216(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	208(%rsp), %rdx
	movq	216(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	192(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 16(%rsp)
	adcxq	%rdx, %rdi
	movq	200(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	208(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	216(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	16(%rsp), %rdx
	movq	%rax, 128(%rsp)
	movq	%r11, 136(%rsp)
	movq	%r9, 144(%rsp)
	movq	%r10, 152(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	128(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	136(%rsp), %r11
	adcxq	%r11, %rdi
	movq	144(%rsp), %r9
	adcxq	%r9, %rcx
	movq	152(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	%rdx, 144(%rsp)
	movq	%r11, 152(%rsp)
	xorl	%ecx, %ecx
	movq	192(%rsp), %rsi
	movq	128(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	136(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	144(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	152(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	200(%rsp), %r11
	xorl	%r10d, %r10d
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	136(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	144(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	152(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	208(%rsp), %r11
	xorl	%r10d, %r10d
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	136(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	144(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	152(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	216(%rsp), %r11
	xorl	%r10d, %r10d
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	136(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	144(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	152(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 160(%rsp)
	movq	%r10, 168(%rsp)
	movq	%rdx, 176(%rsp)
	movq	%r11, 184(%rsp)
	xorl	%ecx, %ecx
	movq	128(%rsp), %rsi
	movq	32(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	40(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	48(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	56(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	136(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	144(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r10, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	152(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %rdi
	adcxq	%r10, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r11
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r11
	movq	%r9, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	%rdx, 48(%rsp)
	movq	%r11, 56(%rsp)
	xorl	%ecx, %ecx
	movq	160(%rsp), %rsi
	movq	64(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	72(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	80(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	88(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	168(%rsp), %r11
	xorl	%r10d, %r10d
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	80(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	88(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	176(%rsp), %r11
	xorl	%r10d, %r10d
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	80(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	88(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	184(%rsp), %r11
	xorl	%r10d, %r10d
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	80(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	88(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 64(%rsp)
	movq	%r10, 72(%rsp)
	movq	%rdx, 80(%rsp)
	movq	%r11, 88(%rsp)
	movq	192(%rsp), %rcx
	movq	200(%rsp), %rax
	movq	208(%rsp), %rdx
	movq	216(%rsp), %rsi
	movq	%rcx, 192(%rsp)
	movq	%rax, 200(%rsp)
	movq	%rdx, 208(%rsp)
	movq	%rsi, 216(%rsp)
	movq	$1, %rax
	movq	%rax, 8(%rsp)
	movq	$1, %rax
	movq	%rax, 16(%rsp)
	jmp 	.Lp256_q_coz_fwd$4
.Lp256_q_coz_fwd$5:
	movq	32(%rsp), %rsi
	movq	40(%rsp), %rcx
	movq	48(%rsp), %r10
	movq	56(%rsp), %rax
	movq	224(%rsp), %rdi
	movq	232(%rsp), %r11
	movq	240(%rsp), %rdx
	movq	248(%rsp), %r9
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 512(%rsp)
	movq	%rcx, 520(%rsp)
	movq	%r10, 528(%rsp)
	movq	%rax, 536(%rsp)
	movq	%rsi, %rdx
	orq 	%rcx, %rdx
	orq 	%r10, %rdx
	orq 	%rax, %rdx
	cmpq	$0, %rdx
	je  	.Lp256_q_coz_fwd$6
	movq	16(%rsp), %rdx
	decq	%rdx
	shlq	$2, %rdx
	addq	$64, %rdx
	movq	%rsi, (%r8,%rdx,8)
	incq	%rdx
	movq	%rcx, (%r8,%rdx,8)
	incq	%rdx
	movq	%r10, (%r8,%rdx,8)
	incq	%rdx
	movq	%rax, (%r8,%rdx,8)
	movq	64(%rsp), %rsi
	movq	72(%rsp), %rcx
	movq	80(%rsp), %r10
	movq	88(%rsp), %r9
	movq	96(%rsp), %rdi
	movq	104(%rsp), %r11
	movq	112(%rsp), %rdx
	movq	120(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 480(%rsp)
	movq	%rcx, 488(%rsp)
	movq	%r10, 496(%rsp)
	movq	%r9, 504(%rsp)
	xorl	%r9d, %r9d
	movq	512(%rsp), %rax
	movq	520(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	528(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	536(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	520(%rsp), %r10
	movq	528(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	536(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	528(%rsp), %rdx
	movq	536(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	512(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 24(%rsp)
	adcxq	%rdx, %rdi
	movq	520(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	528(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	536(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	24(%rsp), %rdx
	movq	%rax, 544(%rsp)
	movq	%r11, 552(%rsp)
	movq	%r9, 560(%rsp)
	movq	%r10, 568(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	544(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	552(%rsp), %r11
	adcxq	%r11, %rdi
	movq	560(%rsp), %r9
	adcxq	%r9, %rcx
	movq	568(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 448(%rsp)
	movq	%r9, 456(%rsp)
	movq	%rdx, 464(%rsp)
	movq	%r11, 472(%rsp)
	xorl	%ecx, %ecx
	movq	448(%rsp), %rsi
	movq	224(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	232(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	240(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	248(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	456(%rsp), %r11
	xorl	%r10d, %r10d
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	464(%rsp), %r11
	xorl	%r10d, %r10d
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	472(%rsp), %r11
	xorl	%r10d, %r10d
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 416(%rsp)
	movq	%r10, 424(%rsp)
	movq	%rdx, 432(%rsp)
	movq	%r11, 440(%rsp)
	xorl	%ecx, %ecx
	movq	448(%rsp), %rsi
	movq	32(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	40(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	48(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	456(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	464(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	472(%rsp), %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 384(%rsp)
	movq	%r10, 392(%rsp)
	movq	%rdx, 400(%rsp)
	movq	%r11, 408(%rsp)
	movq	384(%rsp), %rsi
	movq	392(%rsp), %rcx
	movq	400(%rsp), %r10
	movq	408(%rsp), %r9
	movq	416(%rsp), %rdi
	movq	424(%rsp), %r11
	movq	432(%rsp), %rdx
	movq	440(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 352(%rsp)
	movq	%rcx, 360(%rsp)
	movq	%r10, 368(%rsp)
	movq	%r9, 376(%rsp)
	xorl	%ecx, %ecx
	movq	352(%rsp), %rsi
	movq	96(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	104(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	112(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	120(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	360(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	368(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	376(%rsp), %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	104(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	112(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	120(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 320(%rsp)
	movq	%r10, 328(%rsp)
	movq	%rdx, 336(%rsp)
	movq	%r11, 344(%rsp)
	xorl	%r9d, %r9d
	movq	480(%rsp), %rax
	movq	488(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	496(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	504(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	488(%rsp), %r10
	movq	496(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	504(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	496(%rsp), %rdx
	movq	504(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	480(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 24(%rsp)
	adcxq	%rdx, %rdi
	movq	488(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	496(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	504(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	24(%rsp), %rdx
	movq	%rax, 544(%rsp)
	movq	%r11, 552(%rsp)
	movq	%r9, 560(%rsp)
	movq	%r10, 568(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	544(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	552(%rsp), %r11
	adcxq	%r11, %rdi
	movq	560(%rsp), %r9
	adcxq	%r9, %rcx
	movq	568(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 256(%rsp)
	movq	%r9, 264(%rsp)
	movq	%rdx, 272(%rsp)
	movq	%r11, 280(%rsp)
	movq	416(%rsp), %rsi
	movq	424(%rsp), %rcx
	movq	432(%rsp), %r10
	movq	440(%rsp), %rax
	movq	384(%rsp), %rdi
	movq	392(%rsp), %r11
	movq	400(%rsp), %rdx
	movq	408(%rsp), %r9
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rdx, %r10
	adcxq	%r9, %rax
	adcxq	%rbx, %rbp
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	%rbp, %rbx
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 288(%rsp)
	movq	%r9, 296(%rsp)
	movq	%rdx, 304(%rsp)
	movq	%r11, 312(%rsp)
	movq	256(%rsp), %rsi
	movq	264(%rsp), %rcx
	movq	272(%rsp), %r10
	movq	280(%rsp), %r9
	movq	288(%rsp), %rdi
	movq	296(%rsp), %r11
	movq	304(%rsp), %rdx
	movq	312(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 128(%rsp)
	movq	%rcx, 136(%rsp)
	movq	%r10, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	416(%rsp), %rsi
	movq	424(%rsp), %rcx
	movq	432(%rsp), %r10
	movq	440(%rsp), %r9
	movq	128(%rsp), %rdi
	movq	136(%rsp), %r11
	movq	144(%rsp), %rdx
	movq	152(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 256(%rsp)
	movq	%rcx, 264(%rsp)
	movq	%r10, 272(%rsp)
	movq	%r9, 280(%rsp)
	xorl	%ecx, %ecx
	movq	256(%rsp), %rsi
	movq	480(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	488(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	496(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	504(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	264(%rsp), %r11
	xorl	%r10d, %r10d
	movq	480(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	488(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	496(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	504(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	272(%rsp), %r11
	xorl	%r10d, %r10d
	movq	480(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	488(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	496(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	504(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r10, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	280(%rsp), %r11
	xorl	%r10d, %r10d
	movq	480(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	488(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	496(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	504(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %rdi
	adcxq	%r10, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r11
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r11
	movq	%r9, 288(%rsp)
	movq	%r10, 296(%rsp)
	movq	%rdx, 304(%rsp)
	movq	%r11, 312(%rsp)
	movq	288(%rsp), %rsi
	movq	296(%rsp), %rcx
	movq	304(%rsp), %r10
	movq	312(%rsp), %r9
	movq	320(%rsp), %rdi
	movq	328(%rsp), %r11
	movq	336(%rsp), %rdx
	movq	344(%rsp), %rax
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 160(%rsp)
	movq	%rcx, 168(%rsp)
	movq	%r10, 176(%rsp)
	movq	%r9, 184(%rsp)
	movq	16(%rsp), %rax
	shlq	$3, %rax
	movq	128(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	136(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	144(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	152(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	160(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	168(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	176(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	incq	%rax
	movq	184(%rsp), %rcx
	movq	%rcx, (%r8,%rax,8)
	movq	416(%rsp), %rcx
	movq	%rcx, 224(%rsp)
	movq	424(%rsp), %rax
	movq	%rax, 232(%rsp)
	movq	432(%rsp), %rcx
	movq	%rcx, 240(%rsp)
	movq	440(%rsp), %rax
	movq	%rax, 248(%rsp)
	movq	320(%rsp), %rcx
	movq	%rcx, 96(%rsp)
	movq	328(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	336(%rsp), %rcx
	movq	%rcx, 112(%rsp)
	movq	344(%rsp), %rax
	movq	%rax, 120(%rsp)
	movq	128(%rsp), %rcx
	movq	%rcx, 32(%rsp)
	movq	136(%rsp), %rax
	movq	%rax, 40(%rsp)
	movq	144(%rsp), %rcx
	movq	%rcx, 48(%rsp)
	movq	152(%rsp), %rax
	movq	%rax, 56(%rsp)
	movq	160(%rsp), %rcx
	movq	%rcx, 64(%rsp)
	movq	168(%rsp), %rax
	movq	%rax, 72(%rsp)
	movq	176(%rsp), %rcx
	movq	%rcx, 80(%rsp)
	movq	184(%rsp), %rax
	movq	%rax, 88(%rsp)
	xorl	%ecx, %ecx
	movq	512(%rsp), %rsi
	movq	192(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	200(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	208(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	216(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	520(%rsp), %r11
	xorl	%r10d, %r10d
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	528(%rsp), %r11
	xorl	%r10d, %r10d
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	536(%rsp), %r11
	xorl	%r10d, %r10d
	movq	192(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	200(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 192(%rsp)
	movq	%r10, 200(%rsp)
	movq	%rdx, 208(%rsp)
	movq	%r11, 216(%rsp)
	movq	16(%rsp), %rax
	incq	%rax
	movq	%rax, 16(%rsp)
	jmp 	.Lp256_q_coz_fwd$4
.Lp256_q_coz_fwd$6:
	movq	$0, %rax
	movq	%rax, 8(%rsp)
	movq	$8, %rax
	movq	%rax, 16(%rsp)
.Lp256_q_coz_fwd$7:
.Lp256_q_coz_fwd$4:
	cmpq	$8, %rax
	jb  	.Lp256_q_coz_fwd$5
	movq	192(%rsp), %rax
	movq	200(%rsp), %rcx
	movq	208(%rsp), %r10
	movq	216(%rsp), %r9
	movq	%rax, 736(%r8)
	movq	%rcx, 744(%r8)
	movq	%r10, 752(%r8)
	movq	%r9, 760(%r8)
	orq 	%rcx, %rax
	orq 	%r10, %rax
	orq 	%r9, %rax
	cmpq	$0, %rax
	jne 	.Lp256_q_coz_fwd$2
	movq	$0, %rax
	movq	%rax, 8(%rsp)
.Lp256_q_coz_fwd$3:
.Lp256_q_coz_fwd$2:
	movq	8(%rsp), %rax
	ret
.Lp256_jac_madd_pub$1:
	movq	$0, %rax
	movq	64(%r8), %rsi
	movq	72(%r8), %rdx
	movq	80(%r8), %r10
	movq	88(%r8), %r9
	movq	%rsi, %rdi
	orq 	%rdx, %rdi
	orq 	%r10, %rdi
	orq 	%r9, %rdi
	cmpq	$0, %rdi
	je  	.Lp256_jac_madd_pub$2
	movq	%rsi, 16(%rsp)
	movq	%rdx, 24(%rsp)
	movq	%r10, 32(%rsp)
	movq	%r9, 40(%rsp)
	movq	(%r8), %rdx
	movq	8(%r8), %rsi
	movq	16(%r8), %rdi
	movq	24(%r8), %r9
	movq	%rdx, 48(%rsp)
	movq	%rsi, 56(%rsp)
	movq	%rdi, 64(%rsp)
	movq	%r9, 72(%rsp)
	movq	32(%r8), %rdx
	movq	40(%r8), %rsi
	movq	48(%r8), %rdi
	movq	56(%r8), %r9
	movq	%rdx, 80(%rsp)
	movq	%rsi, 88(%rsp)
	movq	%rdi, 96(%rsp)
	movq	%r9, 104(%rsp)
	movq	(%rcx), %rdx
	movq	8(%rcx), %rsi
	movq	16(%rcx), %rdi
	movq	24(%rcx), %r9
	movq	%rdx, 112(%rsp)
	movq	%rsi, 120(%rsp)
	movq	%rdi, 128(%rsp)
	movq	%r9, 136(%rsp)
	movq	32(%rcx), %rdx
	movq	40(%rcx), %rsi
	movq	48(%rcx), %rdi
	movq	56(%rcx), %rcx
	movq	%rdx, 144(%rsp)
	movq	%rsi, 152(%rsp)
	movq	%rdi, 160(%rsp)
	movq	%rcx, 168(%rsp)
	xorl	%r10d, %r10d
	movq	16(%rsp), %r9
	movq	24(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	32(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	40(%rsp), %r11
	movq	%r9, %rdx
	mulxq	%r11, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %r9
	xorl	%r10d, %r10d
	movq	24(%rsp), %r11
	movq	32(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%ebx, %ebx
	movq	32(%rsp), %rdx
	movq	40(%rsp), %r10
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r11
	adcxq	%rbx, %r10
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r11, %r11
	adcxq	%r10, %r10
	adcxq	%rdx, %rbx
	xorl	%edx, %edx
	movq	16(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	movq	%rbp, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	24(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	movq	32(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adcxq	%rdx, %r11
	movq	40(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adcxq	%rdx, %rbx
	movq	8(%rsp), %rdx
	movq	%r9, 176(%rsp)
	movq	%r11, 184(%rsp)
	movq	%r10, 192(%rsp)
	movq	%rbx, 200(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %r10
	xorl	%ebp, %ebp
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %rdi
	xorl	%ebp, %ebp
	adcxq	%r11, %rcx
	adcxq	%rbx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rbx
	shrq	$32, %rbx
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%r11, %rsi
	adcxq	%rbx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbp, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%ebx, %ebx
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%rbx, %r9
	xorl	%esi, %esi
	movq	$0, %rdx
	movq	176(%rsp), %r11
	adcxq	%r11, %r10
	movq	184(%rsp), %r11
	adcxq	%r11, %rdi
	movq	192(%rsp), %r11
	adcxq	%r11, %rcx
	movq	200(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rsi, %rdx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rbx
	cmovb	%r9, %rbp
	movq	%rsi, 176(%rsp)
	movq	%r11, 184(%rsp)
	movq	%rbx, 192(%rsp)
	movq	%rbp, 200(%rsp)
	xorl	%ecx, %ecx
	movq	176(%rsp), %rsi
	movq	112(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	120(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	128(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	136(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	184(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	192(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	200(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	%rdx, 128(%rsp)
	movq	%rbp, 136(%rsp)
	xorl	%ecx, %ecx
	movq	16(%rsp), %rsi
	movq	144(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	152(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	160(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	168(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	24(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	32(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	40(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%rbp, 168(%rsp)
	xorl	%ecx, %ecx
	movq	176(%rsp), %rsi
	movq	144(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	152(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	160(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	168(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	184(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rdi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %rdi
	adcxq	%rbx, %r9
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	192(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%rbx, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	200(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r9d, %r9d
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r9, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %rbp
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %rbp
	movq	%r9, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%rbp, 168(%rsp)
	movq	112(%rsp), %rsi
	movq	120(%rsp), %rcx
	movq	128(%rsp), %r10
	movq	136(%rsp), %r9
	movq	48(%rsp), %rdi
	movq	56(%rsp), %r11
	movq	64(%rsp), %rdx
	movq	72(%rsp), %rbp
	subq	%rdi, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdx, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 112(%rsp)
	movq	%rcx, 120(%rsp)
	movq	%r10, 128(%rsp)
	movq	%r9, 136(%rsp)
	orq 	%rcx, %rsi
	orq 	%r10, %rsi
	orq 	%r9, %rsi
	movq	144(%rsp), %rdi
	movq	152(%rsp), %rcx
	movq	160(%rsp), %r10
	movq	168(%rsp), %r9
	movq	80(%rsp), %rdx
	movq	88(%rsp), %r11
	movq	96(%rsp), %rbx
	movq	104(%rsp), %rbp
	subq	%rdx, %rdi
	sbbq	%r11, %rcx
	sbbq	%rbx, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %r11
	andq	%rdx, %r11
	movq	$4294967295, %rbx
	andq	%rdx, %rbx
	movq	$0, %rbp
	andq	%rdx, %rbp
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rbp, %r10
	adcxq	%r12, %r9
	movq	%rdi, 144(%rsp)
	movq	%rcx, 152(%rsp)
	movq	%r10, 160(%rsp)
	movq	%r9, 168(%rsp)
	cmpq	$0, %rsi
	je  	.Lp256_jac_madd_pub$4
	xorl	%r10d, %r10d
	movq	112(%rsp), %r9
	movq	120(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	128(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	136(%rsp), %r11
	movq	%r9, %rdx
	mulxq	%r11, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %r9
	xorl	%r10d, %r10d
	movq	120(%rsp), %r11
	movq	128(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r9
	movq	136(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%ebx, %ebx
	movq	128(%rsp), %rdx
	movq	136(%rsp), %r10
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r11
	adcxq	%rbx, %r10
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r11, %r11
	adcxq	%r10, %r10
	adcxq	%rdx, %rbx
	xorl	%edx, %edx
	movq	112(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	movq	%rbp, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	120(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	movq	128(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adcxq	%rdx, %r11
	movq	136(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adcxq	%rdx, %rbx
	movq	8(%rsp), %rdx
	movq	%r9, 208(%rsp)
	movq	%r11, 216(%rsp)
	movq	%r10, 224(%rsp)
	movq	%rbx, 232(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %r10
	xorl	%ebp, %ebp
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %rdi
	xorl	%ebp, %ebp
	adcxq	%r11, %rcx
	adcxq	%rbx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rbx
	shrq	$32, %rbx
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%r11, %rsi
	adcxq	%rbx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbp, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%ebx, %ebx
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%rbx, %r9
	xorl	%esi, %esi
	movq	$0, %rdx
	movq	208(%rsp), %r11
	adcxq	%r11, %r10
	movq	216(%rsp), %r11
	adcxq	%r11, %rdi
	movq	224(%rsp), %r11
	adcxq	%r11, %rcx
	movq	232(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rsi, %rdx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rbx
	cmovb	%r9, %rbp
	movq	%rsi, 208(%rsp)
	movq	%r11, 216(%rsp)
	movq	%rbx, 224(%rsp)
	movq	%rbp, 232(%rsp)
	movq	208(%rsp), %rsi
	movq	216(%rsp), %rcx
	movq	224(%rsp), %r10
	movq	232(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rdx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	movq	240(%rsp), %rsi
	movq	248(%rsp), %rcx
	movq	256(%rsp), %r10
	movq	264(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rdx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	xorl	%ecx, %ecx
	movq	240(%rsp), %rsi
	movq	112(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	120(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	128(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	136(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	248(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rdi
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %rdi
	adcxq	%rbx, %r9
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	256(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%rbx, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	264(%rsp), %r11
	xorl	%ebx, %ebx
	movq	112(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	120(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	128(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	136(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r9d, %r9d
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r9, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %rbp
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %rbp
	movq	%r9, 272(%rsp)
	movq	%r11, 280(%rsp)
	movq	%rdx, 288(%rsp)
	movq	%rbp, 296(%rsp)
	movq	144(%rsp), %rsi
	movq	152(%rsp), %rcx
	movq	160(%rsp), %r10
	movq	168(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%rbp, 168(%rsp)
	xorl	%ecx, %ecx
	movq	240(%rsp), %rsi
	movq	48(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	56(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r10
	movq	64(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	72(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	248(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %rdi
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %rdi
	adcxq	%rbx, %r9
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	256(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %r9
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%rbx, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %r10
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	264(%rsp), %r11
	xorl	%ebx, %ebx
	movq	48(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	64(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	72(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %rdi
	adcxq	%rbx, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r9d, %r9d
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r9, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%rdi, %rbp
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%rdi, %rbp
	movq	%r9, 48(%rsp)
	movq	%r11, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%rbp, 72(%rsp)
	xorl	%r10d, %r10d
	movq	144(%rsp), %r9
	movq	152(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	160(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	168(%rsp), %r11
	movq	%r9, %rdx
	mulxq	%r11, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %r9
	xorl	%r10d, %r10d
	movq	152(%rsp), %r11
	movq	160(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r9
	movq	168(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%ebx, %ebx
	movq	160(%rsp), %rdx
	movq	168(%rsp), %r10
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r11
	adcxq	%rbx, %r10
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r11, %r11
	adcxq	%r10, %r10
	adcxq	%rdx, %rbx
	xorl	%edx, %edx
	movq	144(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	movq	%rbp, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	152(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	movq	160(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adcxq	%rdx, %r11
	movq	168(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adcxq	%rdx, %rbx
	movq	8(%rsp), %rdx
	movq	%r9, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%r10, 256(%rsp)
	movq	%rbx, 264(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %r10
	xorl	%ebp, %ebp
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %rdi
	xorl	%ebp, %ebp
	adcxq	%r11, %rcx
	adcxq	%rbx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rbx
	shrq	$32, %rbx
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%r11, %rsi
	adcxq	%rbx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbp, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%ebx, %ebx
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%rbx, %r9
	xorl	%esi, %esi
	movq	$0, %rdx
	movq	240(%rsp), %r11
	adcxq	%r11, %r10
	movq	248(%rsp), %r11
	adcxq	%r11, %rdi
	movq	256(%rsp), %r11
	adcxq	%r11, %rcx
	movq	264(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rsi, %rdx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rbx
	cmovb	%r9, %rbp
	movq	%rsi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rbx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	movq	240(%rsp), %rsi
	movq	248(%rsp), %rcx
	movq	256(%rsp), %r10
	movq	264(%rsp), %r9
	movq	272(%rsp), %rdx
	movq	280(%rsp), %r11
	movq	288(%rsp), %rdi
	movq	296(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 240(%rsp)
	movq	%rcx, 248(%rsp)
	movq	%r10, 256(%rsp)
	movq	%r9, 264(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 304(%rsp)
	movq	%r11, 312(%rsp)
	movq	%rdx, 320(%rsp)
	movq	%rbp, 328(%rsp)
	movq	240(%rsp), %rsi
	movq	248(%rsp), %rcx
	movq	256(%rsp), %r10
	movq	264(%rsp), %r9
	movq	304(%rsp), %rdx
	movq	312(%rsp), %r11
	movq	320(%rsp), %rdi
	movq	328(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 336(%rsp)
	movq	%rcx, 344(%rsp)
	movq	%r10, 352(%rsp)
	movq	%r9, 360(%rsp)
	movq	%rsi, (%r8)
	movq	%rcx, 8(%r8)
	movq	%r10, 16(%r8)
	movq	%r9, 24(%r8)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %r9
	movq	336(%rsp), %rdx
	movq	344(%rsp), %r11
	movq	352(%rsp), %rdi
	movq	360(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 240(%rsp)
	movq	%rcx, 248(%rsp)
	movq	%r10, 256(%rsp)
	movq	%r9, 264(%rsp)
	xorl	%ecx, %ecx
	movq	240(%rsp), %rsi
	movq	144(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	152(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	160(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	168(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	248(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	256(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	264(%rsp), %r11
	xorl	%ebx, %ebx
	movq	144(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	152(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	160(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	168(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 304(%rsp)
	movq	%r11, 312(%rsp)
	movq	%rdx, 320(%rsp)
	movq	%rbp, 328(%rsp)
	xorl	%ecx, %ecx
	movq	272(%rsp), %rsi
	movq	80(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %r11, %r10
	movq	88(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %r10
	movq	96(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	104(%rsp), %rbx
	movq	%rsi, %rdx
	mulxq	%rbx, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r11, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%rcx, %r10
	adcxq	%rbx, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	280(%rsp), %r11
	xorl	%ebx, %ebx
	movq	80(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adoxq	%rdx, %r9
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%rbx, %rcx
	movq	%r10, %rdx
	movq	%rdx, %r10
	shlq	$32, %r10
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r10, %r9
	adcxq	%rbx, %rdi
	movq	$-4294967295, %r10
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %r10
	adcxq	%r11, %r10
	movq	288(%rsp), %r11
	xorl	%ebx, %ebx
	movq	80(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rdi
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %r10
	adcxq	%rbx, %r10
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%rbx, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %r10
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	296(%rsp), %r11
	xorl	%ebx, %ebx
	movq	80(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rdi
	adoxq	%rdx, %rsi
	movq	88(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rcx
	movq	96(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adoxq	%rdx, %r10
	movq	104(%rsp), %rbp
	movq	%r11, %rdx
	mulxq	%rbp, %r11, %rdx
	adcxq	%r11, %r10
	adoxq	%rdx, %r9
	adcxq	%rbx, %r9
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	xorl	%edi, %edi
	adcxq	%r11, %rsi
	adcxq	%rbx, %rcx
	movq	$-4294967295, %r11
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %r10
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%rdi, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rdx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	movq	240(%rsp), %rsi
	movq	248(%rsp), %rcx
	movq	256(%rsp), %r10
	movq	264(%rsp), %r9
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%r9, %r9
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rdx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rdx
	cmovb	%r9, %rbp
	movq	%rdi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rdx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	movq	304(%rsp), %rsi
	movq	312(%rsp), %rcx
	movq	320(%rsp), %r10
	movq	328(%rsp), %r9
	movq	240(%rsp), %rdx
	movq	248(%rsp), %r11
	movq	256(%rsp), %rdi
	movq	264(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 32(%r8)
	movq	%rcx, 40(%r8)
	movq	%r10, 48(%r8)
	movq	%r9, 56(%r8)
	movq	16(%rsp), %rsi
	movq	24(%rsp), %rcx
	movq	32(%rsp), %r10
	movq	40(%rsp), %r9
	movq	112(%rsp), %rdi
	movq	120(%rsp), %r11
	movq	128(%rsp), %rbx
	movq	136(%rsp), %rbp
	xorl	%r12d, %r12d
	movq	$0, %rdx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%rbp, %r9
	adcxq	%r12, %rdx
	movq	%rsi, %rdi
	movq	%rcx, %r11
	movq	%r10, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r11
	cmovb	%r10, %rbx
	cmovb	%r9, %rbp
	movq	%rdi, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%rbx, 256(%rsp)
	movq	%rbp, 264(%rsp)
	xorl	%r10d, %r10d
	movq	240(%rsp), %r9
	movq	248(%rsp), %rcx
	movq	%r9, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	256(%rsp), %rsi
	movq	%r9, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	264(%rsp), %r11
	movq	%r9, %rdx
	mulxq	%r11, %rdx, %r9
	adcxq	%rdx, %rsi
	adcxq	%r10, %r9
	xorl	%r10d, %r10d
	movq	248(%rsp), %r11
	movq	256(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %r9
	movq	264(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rdx, %r11
	adcxq	%rdx, %r9
	adoxq	%r10, %r11
	adcxq	%r10, %r11
	xorl	%ebx, %ebx
	movq	256(%rsp), %rdx
	movq	264(%rsp), %r10
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %r11
	adcxq	%rbx, %r10
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%r9, %r9
	adcxq	%r11, %r11
	adcxq	%r10, %r10
	adcxq	%rdx, %rbx
	xorl	%edx, %edx
	movq	240(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	movq	%rbp, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	248(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rcx
	adcxq	%rdx, %rsi
	movq	256(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adcxq	%rdx, %r11
	movq	264(%rsp), %rbp
	movq	%rbp, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r10
	adcxq	%rdx, %rbx
	movq	8(%rsp), %rdx
	movq	%r9, 240(%rsp)
	movq	%r11, 248(%rsp)
	movq	%r10, 256(%rsp)
	movq	%rbx, 264(%rsp)
	movq	$-4294967295, %r9
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %r10
	xorl	%ebp, %ebp
	adcxq	%r11, %rdi
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbp, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rbx
	shrq	$32, %rbx
	mulxq	%r9, %rdx, %rdi
	xorl	%ebp, %ebp
	adcxq	%r11, %rcx
	adcxq	%rbx, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbp, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %rbx
	shrq	$32, %rbx
	movq	%rcx, %rdx
	mulxq	%r9, %rdx, %rcx
	xorl	%ebp, %ebp
	adcxq	%r11, %rsi
	adcxq	%rbx, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbp, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%r9, %rdx, %r9
	xorl	%ebx, %ebx
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%rbx, %r9
	xorl	%esi, %esi
	movq	$0, %rdx
	movq	240(%rsp), %r11
	adcxq	%r11, %r10
	movq	248(%rsp), %r11
	adcxq	%r11, %rdi
	movq	256(%rsp), %r11
	adcxq	%r11, %rcx
	movq	264(%rsp), %r11
	adcxq	%r11, %r9
	adcxq	%rsi, %rdx
	movq	%r10, %rsi
	movq	%rdi, %r11
	movq	%rcx, %rbx
	movq	%r9, %rbp
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	movq	$-4294967295, %r12
	sbbq	%r12, %rbp
	movq	$0, %r12
	sbbq	%r12, %rdx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r11
	cmovb	%rcx, %rbx
	cmovb	%r9, %rbp
	movq	%rsi, 304(%rsp)
	movq	%r11, 312(%rsp)
	movq	%rbx, 320(%rsp)
	movq	%rbp, 328(%rsp)
	movq	304(%rsp), %rsi
	movq	312(%rsp), %rcx
	movq	320(%rsp), %r10
	movq	328(%rsp), %r9
	movq	176(%rsp), %rdx
	movq	184(%rsp), %r11
	movq	192(%rsp), %rdi
	movq	200(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 304(%rsp)
	movq	%rcx, 312(%rsp)
	movq	%r10, 320(%rsp)
	movq	%r9, 328(%rsp)
	movq	304(%rsp), %rsi
	movq	312(%rsp), %rcx
	movq	320(%rsp), %r10
	movq	328(%rsp), %r9
	movq	208(%rsp), %rdx
	movq	216(%rsp), %r11
	movq	224(%rsp), %rdi
	movq	232(%rsp), %rbp
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rbp, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r11
	andq	%rdx, %r11
	movq	$0, %rbx
	andq	%rdx, %rbx
	movq	$-4294967295, %r12
	andq	%rdx, %r12
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r11, %rcx
	adcxq	%rbx, %r10
	adcxq	%r12, %r9
	movq	%rsi, 64(%r8)
	movq	%rcx, 72(%r8)
	movq	%r10, 80(%r8)
	movq	%r9, 88(%r8)
	jmp 	.Lp256_jac_madd_pub$3
.Lp256_jac_madd_pub$4:
	orq 	%rcx, %rdi
	orq 	%r10, %rdi
	orq 	%r9, %rdi
	cmpq	$0, %rdi
	je  	.Lp256_jac_madd_pub$6
	movq	$0, %rcx
	movq	%rcx, (%r8)
	movq	%rcx, 8(%r8)
	movq	%rcx, 16(%r8)
	movq	%rcx, 24(%r8)
	movq	%rcx, 32(%r8)
	movq	%rcx, 40(%r8)
	movq	%rcx, 48(%r8)
	movq	%rcx, 56(%r8)
	movq	%rcx, 64(%r8)
	movq	%rcx, 72(%r8)
	movq	%rcx, 80(%r8)
	movq	%rcx, 88(%r8)
	jmp 	.Lp256_jac_madd_pub$3
.Lp256_jac_madd_pub$6:
	movq	$1, %rax
.Lp256_jac_madd_pub$7:
.Lp256_jac_madd_pub$5:
	jmp 	.Lp256_jac_madd_pub$3
.Lp256_jac_madd_pub$2:
	movq	(%rcx), %rdx
	movq	8(%rcx), %rsi
	movq	16(%rcx), %rdi
	movq	24(%rcx), %r9
	movq	%rdx, (%r8)
	movq	%rsi, 8(%r8)
	movq	%rdi, 16(%r8)
	movq	%r9, 24(%r8)
	movq	32(%rcx), %rdx
	movq	40(%rcx), %rsi
	movq	48(%rcx), %rdi
	movq	56(%rcx), %rcx
	movq	%rdx, 32(%r8)
	movq	%rsi, 40(%r8)
	movq	%rdi, 48(%r8)
	movq	%rcx, 56(%r8)
	movq	$1, %rcx
	movq	%rcx, 64(%r8)
	movq	$-4294967296, %rcx
	movq	%rcx, 72(%r8)
	movq	$-1, %rcx
	movq	%rcx, 80(%r8)
	movq	$4294967294, %rcx
	movq	%rcx, 88(%r8)
.Lp256_jac_madd_pub$3:
	ret
.Lp256_jac_dbl_pub$1:
	movq	64(%r8), %rax
	movq	72(%r8), %rcx
	movq	80(%r8), %r10
	movq	88(%r8), %r9
	movq	%rax, %rdx
	orq 	%rcx, %rdx
	orq 	%r10, %rdx
	orq 	%r9, %rdx
	cmpq	$0, %rdx
	je  	.Lp256_jac_dbl_pub$2
	movq	%rax, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r10, 32(%rsp)
	movq	%r9, 40(%rsp)
	movq	(%r8), %rcx
	movq	8(%r8), %rax
	movq	16(%r8), %rdx
	movq	24(%r8), %rsi
	movq	%rcx, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%rsi, 72(%rsp)
	movq	32(%r8), %rcx
	movq	40(%r8), %rax
	movq	48(%r8), %rdx
	movq	56(%r8), %rsi
	movq	%rcx, 80(%rsp)
	movq	%rax, 88(%rsp)
	movq	%rdx, 96(%rsp)
	movq	%rsi, 104(%rsp)
	xorl	%r9d, %r9d
	movq	16(%rsp), %rax
	movq	24(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	32(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	40(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	24(%rsp), %r10
	movq	32(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	40(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	32(%rsp), %rdx
	movq	40(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	16(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	24(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	32(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	40(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	%r9, 128(%rsp)
	movq	%r10, 136(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	112(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	120(%rsp), %r11
	adcxq	%r11, %rdi
	movq	128(%rsp), %r9
	adcxq	%r9, %rcx
	movq	136(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 112(%rsp)
	movq	%r9, 120(%rsp)
	movq	%rdx, 128(%rsp)
	movq	%r11, 136(%rsp)
	xorl	%r9d, %r9d
	movq	80(%rsp), %rax
	movq	88(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	96(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	104(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	88(%rsp), %r10
	movq	96(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	104(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	96(%rsp), %rdx
	movq	104(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	80(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	88(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	96(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	104(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	%r9, 160(%rsp)
	movq	%r10, 168(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	144(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	152(%rsp), %r11
	adcxq	%r11, %rdi
	movq	160(%rsp), %r9
	adcxq	%r9, %rcx
	movq	168(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%r11, 168(%rsp)
	xorl	%ecx, %ecx
	movq	144(%rsp), %rsi
	movq	48(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	56(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	64(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	72(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	152(%rsp), %r11
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	160(%rsp), %r11
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	168(%rsp), %r11
	xorl	%r10d, %r10d
	movq	48(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	56(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	64(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	72(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 176(%rsp)
	movq	%r10, 184(%rsp)
	movq	%rdx, 192(%rsp)
	movq	%r11, 200(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %r9
	movq	112(%rsp), %rdx
	movq	120(%rsp), %r11
	movq	128(%rsp), %rdi
	movq	136(%rsp), %rax
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%rax, %r9
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %rax
	andq	%rdx, %rax
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%rax, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %r9
	movq	%rsi, 208(%rsp)
	movq	%rcx, 216(%rsp)
	movq	%r10, 224(%rsp)
	movq	%r9, 232(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %rax
	movq	112(%rsp), %rdx
	movq	120(%rsp), %r11
	movq	128(%rsp), %rdi
	movq	136(%rsp), %r9
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%rdx, %rsi
	adcxq	%r11, %rcx
	adcxq	%rdi, %r10
	adcxq	%r9, %rax
	adcxq	%rbx, %rbp
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	%rbp, %rbx
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 48(%rsp)
	movq	%r9, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%r11, 72(%rsp)
	xorl	%ecx, %ecx
	movq	48(%rsp), %rsi
	movq	208(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	216(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %r9
	adcxq	%rdx, %rax
	movq	224(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %r9
	movq	232(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %rdi
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %r9
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rdi
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	56(%rsp), %r11
	xorl	%r10d, %r10d
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %r9
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %r9
	adcxq	%r10, %rdi
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	64(%rsp), %r11
	xorl	%r10d, %r10d
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rdi
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rdi
	adcxq	%r10, %rsi
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rcx
	adcxq	%rdx, %rax
	movq	$0, %r9
	adcxq	%r11, %r9
	movq	72(%rsp), %r11
	xorl	%r10d, %r10d
	movq	208(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %rsi
	movq	216(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	224(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	232(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %r9
	adcxq	%r10, %r9
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rax
	adcxq	%rdx, %r9
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%r9, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%r9, %r11
	movq	%rdi, 240(%rsp)
	movq	%r10, 248(%rsp)
	movq	%rdx, 256(%rsp)
	movq	%r11, 264(%rsp)
	movq	240(%rsp), %rsi
	movq	248(%rsp), %rcx
	movq	256(%rsp), %r10
	movq	264(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %rdx
	movq	%r10, %r11
	movq	%rax, %r9
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %rdx
	movq	$0, %r12
	sbbq	%r12, %r11
	movq	$-4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %rdx
	cmovb	%r10, %r11
	cmovb	%rax, %r9
	movq	240(%rsp), %rcx
	movq	248(%rsp), %rsi
	movq	256(%rsp), %rax
	movq	264(%rsp), %r10
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%rcx, %rdi
	adcxq	%rsi, %rdx
	adcxq	%rax, %r11
	adcxq	%r10, %r9
	adcxq	%rbx, %rbp
	movq	%rdi, %rcx
	movq	%rdx, %rsi
	movq	%r11, %r10
	movq	%r9, %rax
	movq	%rbp, %rbx
	movq	$-1, %r12
	subq	%r12, %rcx
	movq	$4294967295, %r12
	sbbq	%r12, %rsi
	movq	$0, %r12
	sbbq	%r12, %r10
	movq	$-4294967295, %r12
	sbbq	%r12, %rax
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rdi, %rcx
	cmovb	%rdx, %rsi
	cmovb	%r11, %r10
	cmovb	%r9, %rax
	movq	%rcx, 240(%rsp)
	movq	%rsi, 248(%rsp)
	movq	%r10, 256(%rsp)
	movq	%rax, 264(%rsp)
	movq	176(%rsp), %rsi
	movq	184(%rsp), %rcx
	movq	192(%rsp), %r10
	movq	200(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 176(%rsp)
	movq	%r9, 184(%rsp)
	movq	%rdx, 192(%rsp)
	movq	%r11, 200(%rsp)
	movq	176(%rsp), %rsi
	movq	184(%rsp), %rcx
	movq	192(%rsp), %r10
	movq	200(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 176(%rsp)
	movq	%r9, 184(%rsp)
	movq	%rdx, 192(%rsp)
	movq	%r11, 200(%rsp)
	movq	176(%rsp), %rsi
	movq	184(%rsp), %rcx
	movq	192(%rsp), %r10
	movq	200(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 272(%rsp)
	movq	%r9, 280(%rsp)
	movq	%rdx, 288(%rsp)
	movq	%r11, 296(%rsp)
	movq	80(%rsp), %rsi
	movq	88(%rsp), %rcx
	movq	96(%rsp), %r10
	movq	104(%rsp), %rax
	movq	16(%rsp), %rdx
	movq	24(%rsp), %r11
	movq	32(%rsp), %rdi
	movq	40(%rsp), %r9
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%rdx, %rsi
	adcxq	%r11, %rcx
	adcxq	%rdi, %r10
	adcxq	%r9, %rax
	adcxq	%rbx, %rbp
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	%rbp, %rbx
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 208(%rsp)
	movq	%r9, 216(%rsp)
	movq	%rdx, 224(%rsp)
	movq	%r11, 232(%rsp)
	xorl	%r9d, %r9d
	movq	208(%rsp), %rax
	movq	216(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	224(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	232(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	216(%rsp), %r10
	movq	224(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	232(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	224(%rsp), %rdx
	movq	232(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	208(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	216(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	224(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	232(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 16(%rsp)
	movq	%r11, 24(%rsp)
	movq	%r9, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	16(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	24(%rsp), %r11
	adcxq	%r11, %rdi
	movq	32(%rsp), %r9
	adcxq	%r9, %rcx
	movq	40(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 48(%rsp)
	movq	%r9, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%r11, 72(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %rax
	movq	144(%rsp), %rdx
	movq	152(%rsp), %r11
	movq	160(%rsp), %rdi
	movq	168(%rsp), %r9
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 48(%rsp)
	movq	%rcx, 56(%rsp)
	movq	%r10, 64(%rsp)
	movq	%rax, 72(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %rax
	movq	112(%rsp), %rdx
	movq	120(%rsp), %r11
	movq	128(%rsp), %rdi
	movq	136(%rsp), %r9
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 64(%r8)
	movq	%rcx, 72(%r8)
	movq	%r10, 80(%r8)
	movq	%rax, 88(%r8)
	xorl	%r9d, %r9d
	movq	240(%rsp), %rax
	movq	248(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	256(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	264(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	248(%rsp), %r10
	movq	256(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	264(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	256(%rsp), %rdx
	movq	264(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	240(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	248(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	256(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	264(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 112(%rsp)
	movq	%r11, 120(%rsp)
	movq	%r9, 128(%rsp)
	movq	%r10, 136(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	112(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	120(%rsp), %r11
	adcxq	%r11, %rdi
	movq	128(%rsp), %r9
	adcxq	%r9, %rcx
	movq	136(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 208(%rsp)
	movq	%r9, 216(%rsp)
	movq	%rdx, 224(%rsp)
	movq	%r11, 232(%rsp)
	movq	208(%rsp), %rsi
	movq	216(%rsp), %rcx
	movq	224(%rsp), %r10
	movq	232(%rsp), %rax
	movq	272(%rsp), %rdx
	movq	280(%rsp), %r11
	movq	288(%rsp), %rdi
	movq	296(%rsp), %r9
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 272(%rsp)
	movq	%rcx, 280(%rsp)
	movq	%r10, 288(%rsp)
	movq	%rax, 296(%rsp)
	movq	%rsi, (%r8)
	movq	%rcx, 8(%r8)
	movq	%r10, 16(%r8)
	movq	%rax, 24(%r8)
	movq	176(%rsp), %rsi
	movq	184(%rsp), %rcx
	movq	192(%rsp), %r10
	movq	200(%rsp), %rax
	movq	272(%rsp), %rdx
	movq	280(%rsp), %r11
	movq	288(%rsp), %rdi
	movq	296(%rsp), %r9
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 208(%rsp)
	movq	%rcx, 216(%rsp)
	movq	%r10, 224(%rsp)
	movq	%rax, 232(%rsp)
	xorl	%ecx, %ecx
	movq	208(%rsp), %rsi
	movq	240(%rsp), %rax
	movq	%rsi, %rdx
	mulxq	%rax, %r10, %rax
	movq	248(%rsp), %rdi
	movq	%rsi, %rdx
	mulxq	%rdi, %rdx, %rdi
	adcxq	%rdx, %rax
	movq	256(%rsp), %r9
	movq	%rsi, %rdx
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %rdi
	movq	264(%rsp), %r11
	movq	%rsi, %rdx
	mulxq	%r11, %rdx, %rsi
	adcxq	%rdx, %r9
	adcxq	%rcx, %rsi
	movq	%r10, %rdx
	movq	%rdx, %rcx
	shlq	$32, %rcx
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rcx, %rax
	adcxq	%r10, %rdi
	movq	$-4294967295, %rcx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adcxq	%rdx, %rsi
	movq	$0, %rcx
	adcxq	%r11, %rcx
	movq	216(%rsp), %r11
	xorl	%r10d, %r10d
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adoxq	%rdx, %rdi
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	256(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	264(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rcx
	adcxq	%r10, %rcx
	movq	%rax, %rdx
	shlq	$32, %rdx
	movq	%rax, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdx, %rdi
	adcxq	%r10, %r9
	movq	$-4294967295, %rdx
	movq	%rdx, %r10
	movq	%rax, %rdx
	mulxq	%r10, %rax, %rdx
	adcxq	%rax, %rsi
	adcxq	%rdx, %rcx
	movq	$0, %rax
	adcxq	%r11, %rax
	movq	224(%rsp), %r11
	xorl	%r10d, %r10d
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rdi
	adoxq	%rdx, %r9
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	256(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	264(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rcx
	adoxq	%rdx, %rax
	adcxq	%r10, %rax
	movq	%rdi, %rdx
	movq	%rdx, %rdi
	shlq	$32, %rdi
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%rdi, %r9
	adcxq	%r10, %rsi
	movq	$-4294967295, %rdi
	mulxq	%rdi, %rdi, %rdx
	adcxq	%rdi, %rcx
	adcxq	%rdx, %rax
	movq	$0, %rdi
	adcxq	%r11, %rdi
	movq	232(%rsp), %r11
	xorl	%r10d, %r10d
	movq	240(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	248(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rcx
	movq	256(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %rax
	movq	264(%rsp), %rbx
	movq	%r11, %rdx
	mulxq	%rbx, %r11, %rdx
	adcxq	%r11, %rax
	adoxq	%rdx, %rdi
	adcxq	%r10, %rdi
	movq	%r9, %rdx
	movq	%rdx, %r9
	shlq	$32, %r9
	movq	%rdx, %r10
	shrq	$32, %r10
	xorl	%r11d, %r11d
	adcxq	%r9, %rsi
	adcxq	%r10, %rcx
	movq	$-4294967295, %r9
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adcxq	%rdx, %rdi
	movq	$0, %rbx
	adcxq	%r11, %rbx
	movq	%rsi, %r9
	movq	%rcx, %r10
	movq	%rax, %rdx
	movq	%rdi, %r11
	movq	$-1, %r12
	subq	%r12, %r9
	movq	$4294967295, %r12
	sbbq	%r12, %r10
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %r9
	cmovb	%rcx, %r10
	cmovb	%rax, %rdx
	cmovb	%rdi, %r11
	movq	%r9, 48(%rsp)
	movq	%r10, 56(%rsp)
	movq	%rdx, 64(%rsp)
	movq	%r11, 72(%rsp)
	xorl	%r9d, %r9d
	movq	144(%rsp), %rax
	movq	152(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rdi, %rcx
	movq	160(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rcx
	movq	168(%rsp), %r10
	movq	%rax, %rdx
	mulxq	%r10, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r9, %rax
	xorl	%r9d, %r9d
	movq	152(%rsp), %r10
	movq	160(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %r11, %rdx
	adcxq	%r11, %rsi
	adoxq	%rdx, %rax
	movq	168(%rsp), %r11
	movq	%r10, %rdx
	mulxq	%r11, %rdx, %r11
	adcxq	%rdx, %rax
	adoxq	%r9, %r11
	adcxq	%r9, %r11
	xorl	%r10d, %r10d
	movq	160(%rsp), %rdx
	movq	168(%rsp), %r9
	mulxq	%r9, %rdx, %r9
	adcxq	%rdx, %r11
	adcxq	%r10, %r9
	xorl	%edx, %edx
	movq	$0, %r10
	adcxq	%rdi, %rdi
	adcxq	%rcx, %rcx
	adcxq	%rsi, %rsi
	adcxq	%rax, %rax
	adcxq	%r11, %r11
	adcxq	%r9, %r9
	adcxq	%rdx, %r10
	xorl	%edx, %edx
	movq	144(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	movq	%rbx, 8(%rsp)
	adcxq	%rdx, %rdi
	movq	152(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adcxq	%rdx, %rsi
	movq	160(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rax
	adcxq	%rdx, %r11
	movq	168(%rsp), %rbx
	movq	%rbx, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adcxq	%rdx, %r10
	movq	8(%rsp), %rdx
	movq	%rax, 144(%rsp)
	movq	%r11, 152(%rsp)
	movq	%r9, 160(%rsp)
	movq	%r10, 168(%rsp)
	movq	$-4294967295, %rax
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %r10
	xorl	%ebx, %ebx
	adcxq	%r11, %rdi
	adcxq	%r9, %rcx
	adcxq	%rdx, %rsi
	adcxq	%rbx, %r10
	movq	%rdi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %r9
	shrq	$32, %r9
	mulxq	%rax, %rdx, %rdi
	xorl	%ebx, %ebx
	adcxq	%r11, %rcx
	adcxq	%r9, %rsi
	adcxq	%rdx, %r10
	adcxq	%rbx, %rdi
	movq	%rcx, %r11
	shlq	$32, %r11
	movq	%rcx, %r9
	shrq	$32, %r9
	movq	%rcx, %rdx
	mulxq	%rax, %rdx, %rcx
	xorl	%ebx, %ebx
	adcxq	%r11, %rsi
	adcxq	%r9, %r10
	adcxq	%rdx, %rdi
	adcxq	%rbx, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %r11
	shlq	$32, %r11
	movq	%rdx, %rsi
	shrq	$32, %rsi
	mulxq	%rax, %rdx, %rax
	xorl	%r9d, %r9d
	adcxq	%r11, %r10
	adcxq	%rsi, %rdi
	adcxq	%rdx, %rcx
	adcxq	%r9, %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	movq	144(%rsp), %rsi
	adcxq	%rsi, %r10
	movq	152(%rsp), %r11
	adcxq	%r11, %rdi
	movq	160(%rsp), %r9
	adcxq	%r9, %rcx
	movq	168(%rsp), %r11
	adcxq	%r11, %rax
	adcxq	%rdx, %rbx
	movq	%r10, %rsi
	movq	%rdi, %r9
	movq	%rcx, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rsi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%r10, %rsi
	cmovb	%rdi, %r9
	cmovb	%rcx, %rdx
	cmovb	%rax, %r11
	movq	%rsi, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%r11, 168(%rsp)
	movq	144(%rsp), %rsi
	movq	152(%rsp), %rcx
	movq	160(%rsp), %r10
	movq	168(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%r11, 168(%rsp)
	movq	144(%rsp), %rsi
	movq	152(%rsp), %rcx
	movq	160(%rsp), %r10
	movq	168(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%r11, 168(%rsp)
	movq	144(%rsp), %rsi
	movq	152(%rsp), %rcx
	movq	160(%rsp), %r10
	movq	168(%rsp), %rax
	xorl	%edx, %edx
	movq	$0, %rbx
	adcxq	%rsi, %rsi
	adcxq	%rcx, %rcx
	adcxq	%r10, %r10
	adcxq	%rax, %rax
	adcxq	%rdx, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %r9
	movq	%r10, %rdx
	movq	%rax, %r11
	movq	$-1, %r12
	subq	%r12, %rdi
	movq	$4294967295, %r12
	sbbq	%r12, %r9
	movq	$0, %r12
	sbbq	%r12, %rdx
	movq	$-4294967295, %r12
	sbbq	%r12, %r11
	movq	$0, %r12
	sbbq	%r12, %rbx
	cmovb	%rsi, %rdi
	cmovb	%rcx, %r9
	cmovb	%r10, %rdx
	cmovb	%rax, %r11
	movq	%rdi, 144(%rsp)
	movq	%r9, 152(%rsp)
	movq	%rdx, 160(%rsp)
	movq	%r11, 168(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %rcx
	movq	64(%rsp), %r10
	movq	72(%rsp), %rax
	movq	144(%rsp), %rdx
	movq	152(%rsp), %r11
	movq	160(%rsp), %rdi
	movq	168(%rsp), %r9
	subq	%rdx, %rsi
	sbbq	%r11, %rcx
	sbbq	%rdi, %r10
	sbbq	%r9, %rax
	movq	$0, %rdx
	sbbq	%rdx, %rdx
	movq	$-1, %rdi
	andq	%rdx, %rdi
	movq	$4294967295, %r9
	andq	%rdx, %r9
	movq	$0, %r11
	andq	%rdx, %r11
	movq	$-4294967295, %rbx
	andq	%rdx, %rbx
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rcx
	adcxq	%r11, %r10
	adcxq	%rbx, %rax
	movq	%rsi, 32(%r8)
	movq	%rcx, 40(%r8)
	movq	%r10, 48(%r8)
	movq	%rax, 56(%r8)
.Lp256_jac_dbl_pub$2:
	ret
.Lsafegcd62_modinv_pub$1:
	movq	%rax, 8(%rsp)
	movq	(%rdx), %rax
	movq	%rax, 64(%rsp)
	movq	%rax, 104(%rsp)
	movq	8(%rdx), %rax
	movq	%rax, 72(%rsp)
	movq	%rax, 112(%rsp)
	movq	16(%rdx), %rax
	movq	%rax, 80(%rsp)
	movq	%rax, 120(%rsp)
	movq	24(%rdx), %rax
	movq	%rax, 88(%rsp)
	movq	%rax, 128(%rsp)
	movq	32(%rdx), %rax
	movq	%rax, 96(%rsp)
	movq	%rax, 136(%rsp)
	movq	(%rcx), %rdx
	movq	8(%rcx), %rax
	movq	16(%rcx), %rsi
	movq	24(%rcx), %rcx
	movq	%rdx, %r8
	orq 	%rax, %r8
	orq 	%rsi, %r8
	orq 	%rcx, %r8
	cmpq	$0, %r8
	je  	.Lsafegcd62_modinv_pub$2
	movq	$4611686018427387903, %r8
	movq	%rdx, %r9
	andq	%r8, %r9
	movq	%r9, 144(%rsp)
	shrq	$62, %rdx
	movq	%rax, %r9
	shlq	$2, %r9
	orq 	%r9, %rdx
	andq	%r8, %rdx
	movq	%rdx, 152(%rsp)
	shrq	$60, %rax
	movq	%rsi, %rdx
	shlq	$4, %rdx
	orq 	%rdx, %rax
	andq	%r8, %rax
	movq	%rax, 160(%rsp)
	shrq	$58, %rsi
	movq	%rcx, %rax
	shlq	$6, %rax
	orq 	%rax, %rsi
	andq	%r8, %rsi
	movq	%rsi, 168(%rsp)
	shrq	$56, %rcx
	movq	%rcx, 176(%rsp)
	movq	$0, %rax
	movq	%rax, 184(%rsp)
	movq	%rax, 192(%rsp)
	movq	%rax, 200(%rsp)
	movq	%rax, 208(%rsp)
	movq	%rax, 216(%rsp)
	movq	%rax, 232(%rsp)
	movq	%rax, 240(%rsp)
	movq	%rax, 248(%rsp)
	movq	%rax, 256(%rsp)
	movq	$1, %rax
	movq	%rax, 224(%rsp)
	movq	$-1, %rax
	movq	%rax, 16(%rsp)
	movq	$10, %rax
	movq	%rax, 24(%rsp)
	jmp 	.Lsafegcd62_modinv_pub$4
.Lsafegcd62_modinv_pub$5:
	movq	16(%rsp), %rax
	movq	104(%rsp), %rcx
	movq	144(%rsp), %rdx
	movq	%rcx, %rbp
	movq	$1, %r11
	movq	$0, %rbx
	movq	$0, %rsi
	movq	$1, %r8
	movq	$62, %r9
	jmp 	.Lsafegcd62_modinv_pub$8
.Lsafegcd62_modinv_pub$9:
	cmpq	$0, %rdx
	je  	.Lsafegcd62_modinv_pub$14
	tzcntq	%rdx, %r10
	cmpq	%r9, %r10
	jbe 	.Lsafegcd62_modinv_pub$15
	movq	%r9, %r10
.Lsafegcd62_modinv_pub$16:
	jmp 	.Lsafegcd62_modinv_pub$15
.Lsafegcd62_modinv_pub$14:
	movq	%r9, %r10
.Lsafegcd62_modinv_pub$15:
	cmpq	$0, %r10
	jbe 	.Lsafegcd62_modinv_pub$13
	subq	%r10, %rax
	movb	%r10b, %cl
	shrq	%cl, %rdx
	shlq	%cl, %r11
	shlq	%cl, %rbx
	subq	%r10, %r9
.Lsafegcd62_modinv_pub$13:
	cmpq	$0, %r9
	jbe 	.Lsafegcd62_modinv_pub$8
	cmpq	$0, %rax
	jl  	.Lsafegcd62_modinv_pub$11
	decq	%rax
	addq	%rbp, %rdx
	shrq	$1, %rdx
	addq	%r11, %rsi
	shlq	$1, %r11
	addq	%rbx, %r8
	shlq	$1, %rbx
	jmp 	.Lsafegcd62_modinv_pub$12
.Lsafegcd62_modinv_pub$11:
	negq	%rax
	addq	$-2, %rax
	movq	%rbp, %rcx
	movq	%rdx, %rbp
	subq	%rcx, %rdx
	shrq	$1, %rdx
	movq	%r11, %rcx
	movq	%rsi, %r11
	shlq	$1, %r11
	subq	%rcx, %rsi
	movq	%rbx, %rcx
	movq	%r8, %rbx
	shlq	$1, %rbx
	subq	%rcx, %r8
.Lsafegcd62_modinv_pub$12:
	decq	%r9
.Lsafegcd62_modinv_pub$10:
.Lsafegcd62_modinv_pub$8:
	cmpq	$0, %r9
	jnbe	.Lsafegcd62_modinv_pub$9
	movq	%rax, 16(%rsp)
	movq	%r11, 32(%rsp)
	movq	%rbx, 40(%rsp)
	movq	%rsi, 48(%rsp)
	movq	%r8, 56(%rsp)
	movq	32(%rsp), %rsi
	movq	40(%rsp), %r9
	movq	$4611686018427387903, %r10
	movq	$0, %r8
	movq	$0, %rcx
	movq	104(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	144(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	112(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	152(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 264(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	120(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	160(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 272(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	128(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	168(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 280(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	136(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	176(%rsp), %rsi
	movq	%r9, %rax
	imulq	%rsi
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 288(%rsp)
	shrq	$62, %rcx
	shlq	$2, %r8
	orq 	%r8, %rcx
	movq	%rcx, 296(%rsp)
	movq	48(%rsp), %rsi
	movq	56(%rsp), %r9
	movq	$4611686018427387903, %r10
	movq	$0, %r8
	movq	$0, %rcx
	movq	104(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	144(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	112(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	152(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 304(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	120(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	160(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 312(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	128(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	168(%rsp), %r11
	movq	%r9, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 320(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	136(%rsp), %r11
	movq	%rsi, %rax
	imulq	%r11
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	176(%rsp), %rsi
	movq	%r9, %rax
	imulq	%rsi
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 328(%rsp)
	shrq	$62, %rcx
	shlq	$2, %r8
	orq 	%r8, %rcx
	movq	%rcx, 336(%rsp)
	movq	216(%rsp), %rax
	sarq	$63, %rax
	movq	256(%rsp), %rcx
	sarq	$63, %rcx
	movq	184(%rsp), %rdx
	movq	224(%rsp), %r8
	movq	32(%rsp), %r11
	movq	40(%rsp), %rsi
	movq	8(%rsp), %r10
	movq	%r11, %r9
	andq	%rax, %r9
	movq	%rsi, %rax
	andq	%rcx, %rax
	addq	%rax, %r9
	movq	%r11, %rax
	imulq	%rdx, %rax
	movq	%rsi, %rcx
	imulq	%r8, %rcx
	addq	%rcx, %rax
	imulq	%r10, %rax
	addq	%r9, %rax
	movq	$4611686018427387903, %rcx
	andq	%rcx, %rax
	subq	%rax, %r9
	movq	$4611686018427387903, %r10
	movq	$0, %r8
	movq	$0, %rcx
	movq	184(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	224(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	64(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	192(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	232(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	72(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 344(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	200(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	240(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	80(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 352(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	208(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	248(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	88(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 360(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	216(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	256(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	96(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 368(%rsp)
	shrq	$62, %rcx
	shlq	$2, %r8
	orq 	%r8, %rcx
	movq	%rcx, 376(%rsp)
	movq	304(%rsp), %r8
	movq	312(%rsp), %rax
	orq 	%rax, %r8
	movq	320(%rsp), %rax
	orq 	%rax, %r8
	movq	328(%rsp), %rax
	orq 	%rax, %r8
	movq	336(%rsp), %rax
	orq 	%rax, %r8
	cmpq	$0, %r8
	je  	.Lsafegcd62_modinv_pub$6
	movq	216(%rsp), %rax
	sarq	$63, %rax
	movq	256(%rsp), %rcx
	sarq	$63, %rcx
	movq	184(%rsp), %rdx
	movq	224(%rsp), %r8
	movq	48(%rsp), %r11
	movq	56(%rsp), %rsi
	movq	8(%rsp), %r10
	movq	%r11, %r9
	andq	%rax, %r9
	movq	%rsi, %rax
	andq	%rcx, %rax
	addq	%rax, %r9
	movq	%r11, %rax
	imulq	%rdx, %rax
	movq	%rsi, %rcx
	imulq	%r8, %rcx
	addq	%rcx, %rax
	imulq	%r10, %rax
	addq	%r9, %rax
	movq	$4611686018427387903, %rcx
	andq	%rcx, %rax
	subq	%rax, %r9
	movq	$4611686018427387903, %r10
	movq	$0, %r8
	movq	$0, %rcx
	movq	184(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	224(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	64(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	192(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	232(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	72(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 384(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	200(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	240(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	80(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 392(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	208(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	248(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	88(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 400(%rsp)
	shrq	$62, %rcx
	movq	%r8, %rax
	shlq	$2, %rax
	orq 	%rax, %rcx
	sarq	$62, %r8
	movq	216(%rsp), %rdx
	movq	%r11, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	256(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	96(%rsp), %rdx
	movq	%r9, %rax
	imulq	%rdx
	addq	%rax, %rcx
	adcq	%rdx, %r8
	movq	%rcx, %rax
	andq	%r10, %rax
	movq	%rax, 408(%rsp)
	shrq	$62, %rcx
	shlq	$2, %r8
	orq 	%r8, %rcx
	movq	%rcx, 416(%rsp)
	movq	344(%rsp), %rax
	movq	%rax, 184(%rsp)
	movq	352(%rsp), %rax
	movq	%rax, 192(%rsp)
	movq	360(%rsp), %rax
	movq	%rax, 200(%rsp)
	movq	368(%rsp), %rax
	movq	%rax, 208(%rsp)
	movq	376(%rsp), %rax
	movq	%rax, 216(%rsp)
	movq	384(%rsp), %rax
	movq	%rax, 224(%rsp)
	movq	392(%rsp), %rax
	movq	%rax, 232(%rsp)
	movq	400(%rsp), %rax
	movq	%rax, 240(%rsp)
	movq	408(%rsp), %rax
	movq	%rax, 248(%rsp)
	movq	416(%rsp), %rax
	movq	%rax, 256(%rsp)
	movq	264(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	272(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	280(%rsp), %rax
	movq	%rax, 120(%rsp)
	movq	288(%rsp), %rax
	movq	%rax, 128(%rsp)
	movq	296(%rsp), %rax
	movq	%rax, 136(%rsp)
	movq	304(%rsp), %rax
	movq	%rax, 144(%rsp)
	movq	312(%rsp), %rax
	movq	%rax, 152(%rsp)
	movq	320(%rsp), %rax
	movq	%rax, 160(%rsp)
	movq	328(%rsp), %rax
	movq	%rax, 168(%rsp)
	movq	336(%rsp), %rax
	movq	%rax, 176(%rsp)
	movq	24(%rsp), %rax
	decq	%rax
	movq	%rax, 24(%rsp)
	jmp 	.Lsafegcd62_modinv_pub$4
.Lsafegcd62_modinv_pub$6:
	movq	344(%rsp), %rax
	movq	%rax, 184(%rsp)
	movq	352(%rsp), %rax
	movq	%rax, 192(%rsp)
	movq	360(%rsp), %rax
	movq	%rax, 200(%rsp)
	movq	368(%rsp), %rax
	movq	%rax, 208(%rsp)
	movq	376(%rsp), %rax
	movq	%rax, 216(%rsp)
	movq	264(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	272(%rsp), %rax
	movq	%rax, 112(%rsp)
	movq	280(%rsp), %rax
	movq	%rax, 120(%rsp)
	movq	288(%rsp), %rax
	movq	%rax, 128(%rsp)
	movq	296(%rsp), %rax
	movq	%rax, 136(%rsp)
	movq	$0, %rax
	movq	%rax, 24(%rsp)
.Lsafegcd62_modinv_pub$7:
.Lsafegcd62_modinv_pub$4:
	cmpq	$0, %rax
	jnbe	.Lsafegcd62_modinv_pub$5
	movq	184(%rsp), %rdx
	movq	192(%rsp), %r9
	movq	200(%rsp), %r11
	movq	208(%rsp), %r8
	movq	216(%rsp), %rax
	movq	$4611686018427387903, %r10
	movq	%rax, %rcx
	sarq	$63, %rcx
	movq	64(%rsp), %rsi
	andq	%rcx, %rsi
	addq	%rsi, %rdx
	movq	%rdx, %rsi
	andq	%r10, %rsi
	shrq	$62, %rdx
	movq	72(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r9, %rdx
	addq	%rbx, %rdx
	movq	%rdx, %r9
	andq	%r10, %r9
	shrq	$62, %rdx
	movq	80(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r11, %rdx
	addq	%rbx, %rdx
	movq	%rdx, %r11
	andq	%r10, %r11
	shrq	$62, %rdx
	movq	88(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r8, %rdx
	addq	%rbx, %rdx
	movq	%rdx, %r8
	andq	%r10, %r8
	shrq	$62, %rdx
	movq	96(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%rdx, %rax
	addq	%rbx, %rax
	movq	136(%rsp), %rcx
	sarq	$63, %rcx
	movq	%rcx, %rdx
	notq	%rdx
	movq	$0, %rbx
	subq	%rsi, %rbx
	movq	%rbx, %rbp
	andq	%r10, %rbp
	sarq	$63, %rbx
	subq	%r9, %rbx
	movq	%rbx, %r12
	andq	%r10, %r12
	sarq	$63, %rbx
	subq	%r11, %rbx
	movq	%rbx, %r13
	andq	%r10, %r13
	sarq	$63, %rbx
	subq	%r8, %rbx
	movq	%rbx, %r14
	andq	%r10, %r14
	sarq	$63, %rbx
	subq	%rax, %rbx
	andq	%rdx, %rsi
	andq	%rcx, %rbp
	orq 	%rbp, %rsi
	andq	%rdx, %r9
	andq	%rcx, %r12
	orq 	%r12, %r9
	andq	%rdx, %r11
	andq	%rcx, %r13
	orq 	%r13, %r11
	andq	%rdx, %r8
	andq	%rcx, %r14
	orq 	%r14, %r8
	andq	%rdx, %rax
	andq	%rcx, %rbx
	orq 	%rbx, %rax
	movq	%rax, %rcx
	sarq	$63, %rcx
	movq	64(%rsp), %rdx
	andq	%rcx, %rdx
	addq	%rdx, %rsi
	movq	%rsi, %rdx
	andq	%r10, %rdx
	shrq	$62, %rsi
	movq	72(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r9, %rsi
	addq	%rbx, %rsi
	movq	%rsi, %r9
	andq	%r10, %r9
	shrq	$62, %rsi
	movq	80(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r11, %rsi
	addq	%rbx, %rsi
	movq	%rsi, %r11
	andq	%r10, %r11
	shrq	$62, %rsi
	movq	88(%rsp), %rbx
	andq	%rcx, %rbx
	addq	%r8, %rsi
	addq	%rbx, %rsi
	movq	%rsi, %r8
	andq	%r10, %r8
	shrq	$62, %rsi
	movq	96(%rsp), %r10
	andq	%rcx, %r10
	addq	%rsi, %rax
	addq	%r10, %rax
	movq	%r9, %rcx
	shlq	$62, %rcx
	orq 	%rcx, %rdx
	shrq	$2, %r9
	movq	%r11, %rcx
	shlq	$60, %rcx
	orq 	%rcx, %r9
	shrq	$4, %r11
	movq	%r8, %rcx
	shlq	$58, %rcx
	orq 	%rcx, %r11
	shrq	$6, %r8
	shlq	$56, %rax
	orq 	%rax, %r8
	movq	%rdx, (%rdi)
	movq	%r9, 8(%rdi)
	movq	%r11, 16(%rdi)
	movq	%r8, 24(%rdi)
	jmp 	.Lsafegcd62_modinv_pub$3
.Lsafegcd62_modinv_pub$2:
	movq	$0, %rax
	movq	%rax, (%rdi)
	movq	%rax, 8(%rdi)
	movq	%rax, 16(%rdi)
	movq	%rax, 24(%rdi)
.Lsafegcd62_modinv_pub$3:
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
