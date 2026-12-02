	.att_syntax
	.text
	.p2align	5
	.global	sfj_p256_fn_inv_ct
	.global	sfj_p256_fn_sub
	.global	sfj_p256_fn_add
	.global	sfj_p256_fn_mul
	.type	sfj_p256_fn_inv_ct, %function
sfj_p256_fn_inv_ct:
	movq	%rsp, %rax
	leaq	-344(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 296(%rsp)
	movq	%rbp, 304(%rsp)
	movq	%r12, 312(%rsp)
	movq	%r13, 320(%rsp)
	movq	%r14, 328(%rsp)
	movq	%rax, 336(%rsp)
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	movq	%rdi, (%rsp)
	movq	(%rsi), %rdi
	movq	8(%rsi), %rax
	movq	16(%rsi), %rcx
	movq	24(%rsi), %rdx
	movq	$4611686018427387903, %rsi
	movq	%rdi, %r8
	andq	%rsi, %r8
	movq	%r8, 56(%rsp)
	shrq	$62, %rdi
	movq	%rax, %r8
	shlq	$2, %r8
	orq 	%r8, %rdi
	andq	%rsi, %rdi
	movq	%rdi, 64(%rsp)
	shrq	$60, %rax
	movq	%rcx, %r8
	shlq	$4, %r8
	orq 	%r8, %rax
	andq	%rsi, %rax
	movq	%rax, 72(%rsp)
	shrq	$58, %rcx
	movq	%rdx, %r8
	shlq	$6, %r8
	orq 	%r8, %rcx
	andq	%rsi, %rcx
	movq	%rcx, 80(%rsp)
	shrq	$56, %rdx
	movq	%rdx, 88(%rsp)
	movq	$3727233105432618321, %rsi
	movq	%rsi, 96(%rsp)
	movq	$3718823987352861203, %rsi
	movq	%rsi, 104(%rsp)
	movq	$4611686018427387899, %rsi
	movq	%rsi, 112(%rsp)
	movq	$4611685743549481023, %rsi
	movq	%rsi, 120(%rsp)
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
	jmp 	.Lsfj_p256_fn_inv_ct$3
.Lsfj_p256_fn_inv_ct$4:
	movq	$-1, %rax
	cmovbe	%rax, %r10
	movq	8(%rsp), %rax
	movq	96(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	$1, %rsi
	movq	$0, %rdi
	movq	$0, %r8
	movq	$1, %r9
	movq	$62, %r11
	cmpq	$0, %r11
	jmp 	.Lsfj_p256_fn_inv_ct$5
.Lsfj_p256_fn_inv_ct$6:
	movq	$-1, %rbx
	cmovbe	%rbx, %r10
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
	movq	%r8, %r14
	andq	%rbp, %rsi
	andq	%rbx, %r14
	orq 	%r14, %rsi
	shlq	$1, %rsi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r8
	andq	%rbx, %r13
	subq	%r13, %r8
	movq	%rdi, %r13
	movq	%r9, %r14
	andq	%rbp, %rdi
	andq	%rbx, %r14
	orq 	%r14, %rdi
	shlq	$1, %rdi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r9
	andq	%rbx, %r13
	subq	%r13, %r9
	decq	%r11
	cmpq	$0, %r11
.Lsfj_p256_fn_inv_ct$5:
	jnbe	.Lsfj_p256_fn_inv_ct$6
	movq	$-1, %rcx
	cmovnbe	%rcx, %r10
	movq	%rax, 8(%rsp)
	movq	%rsi, 24(%rsp)
	movq	%rdi, 32(%rsp)
	movq	%r8, 40(%rsp)
	movq	%r9, 48(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rdx
	sarq	$63, %rdx
	movq	136(%rsp), %r8
	movq	176(%rsp), %r9
	movq	24(%rsp), %rdi
	movq	32(%rsp), %rcx
	movq	%rdi, %rsi
	andq	%rax, %rsi
	movq	%rcx, %rax
	andq	%rdx, %rax
	addq	%rax, %rsi
	movq	%rdi, %rax
	imulq	%r8, %rax
	movq	%rcx, %r8
	imulq	%r9, %r8
	addq	%r8, %rax
	movq	$3687945983376704433, %rdx
	imulq	%rdx, %rax
	addq	%rsi, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	136(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	176(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3727233105432618321, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	144(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	184(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3718823987352861203, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 216(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	152(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	192(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611686018427387899, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 224(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	160(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	200(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611685743549481023, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 232(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	168(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	208(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$255, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 240(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 248(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rdx
	sarq	$63, %rdx
	movq	136(%rsp), %r8
	movq	176(%rsp), %r9
	movq	40(%rsp), %rdi
	movq	48(%rsp), %rcx
	movq	%rdi, %rsi
	andq	%rax, %rsi
	movq	%rcx, %rax
	andq	%rdx, %rax
	addq	%rax, %rsi
	movq	%rdi, %rax
	imulq	%r8, %rax
	movq	%rcx, %r8
	imulq	%r9, %r8
	addq	%r8, %rax
	movq	$3687945983376704433, %rdx
	imulq	%rdx, %rax
	addq	%rsi, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	136(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	176(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3727233105432618321, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	144(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	184(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3718823987352861203, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 256(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	152(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	192(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611686018427387899, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 264(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	160(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	200(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611685743549481023, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 272(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	168(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	208(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$255, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 280(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 288(%rsp)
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
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	96(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	56(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	104(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	64(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 256(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	112(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	72(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 264(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	120(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	80(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 272(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	128(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	88(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 280(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 288(%rsp)
	movq	40(%rsp), %rcx
	movq	48(%rsp), %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	96(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	56(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	104(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	64(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 216(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	112(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	72(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 224(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	120(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	80(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 232(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	128(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	88(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 240(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 248(%rsp)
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
.Lsfj_p256_fn_inv_ct$3:
	jnbe	.Lsfj_p256_fn_inv_ct$4
	movq	$-1, %rax
	cmovnbe	%rax, %r10
	movq	8(%rsp), %rax
	movq	96(%rsp), %rcx
	movq	56(%rsp), %rdx
	movq	$1, %rsi
	movq	$0, %rdi
	movq	$0, %r8
	movq	$1, %r9
	movq	$62, %r11
	cmpq	$0, %r11
	jmp 	.Lsfj_p256_fn_inv_ct$1
.Lsfj_p256_fn_inv_ct$2:
	movq	$-1, %rbx
	cmovbe	%rbx, %r10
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
	movq	%r8, %r14
	andq	%rbp, %rsi
	andq	%rbx, %r14
	orq 	%r14, %rsi
	shlq	$1, %rsi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r8
	andq	%rbx, %r13
	subq	%r13, %r8
	movq	%rdi, %r13
	movq	%r9, %r14
	andq	%rbp, %rdi
	andq	%rbx, %r14
	orq 	%r14, %rdi
	shlq	$1, %rdi
	movq	%r13, %r14
	andq	%r12, %r14
	addq	%r14, %r9
	andq	%rbx, %r13
	subq	%r13, %r9
	decq	%r11
	cmpq	$0, %r11
.Lsfj_p256_fn_inv_ct$1:
	jnbe	.Lsfj_p256_fn_inv_ct$2
	movq	$-1, %rax
	cmovnbe	%rax, %r10
	movq	%rsi, 8(%rsp)
	movq	%rdi, 16(%rsp)
	movq	168(%rsp), %rax
	sarq	$63, %rax
	movq	208(%rsp), %rdx
	sarq	$63, %rdx
	movq	136(%rsp), %r8
	movq	176(%rsp), %r9
	movq	8(%rsp), %rdi
	movq	16(%rsp), %rcx
	movq	%rdi, %rsi
	andq	%rax, %rsi
	movq	%rcx, %rax
	andq	%rdx, %rax
	addq	%rax, %rsi
	movq	%rdi, %rax
	imulq	%r8, %rax
	movq	%rcx, %r8
	imulq	%r9, %r8
	addq	%r8, %rax
	movq	$3687945983376704433, %rdx
	imulq	%rdx, %rax
	addq	%rsi, %rax
	movq	$4611686018427387903, %rdx
	andq	%rdx, %rax
	subq	%rax, %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	136(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	176(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3727233105432618321, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	144(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	184(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$3718823987352861203, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 216(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	152(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	192(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611686018427387899, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 224(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	160(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	200(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$4611685743549481023, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 232(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	168(%rsp), %rdx
	movq	%rdi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	208(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	$255, %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 240(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 248(%rsp)
	movq	8(%rsp), %rcx
	movq	16(%rsp), %rsi
	movq	$4611686018427387903, %r11
	movq	$0, %r9
	movq	$0, %r8
	movq	96(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	56(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	104(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	64(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 176(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	112(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	72(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 184(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	120(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	80(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 192(%rsp)
	shrq	$62, %r8
	movq	%r9, %rax
	shlq	$2, %rax
	orq 	%rax, %r8
	sarq	$62, %r9
	movq	128(%rsp), %rdx
	movq	%rcx, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	88(%rsp), %rdx
	movq	%rsi, %rax
	imulq	%rdx
	addq	%rax, %r8
	adcq	%rdx, %r9
	movq	%r8, %rax
	andq	%r11, %rax
	movq	%rax, 200(%rsp)
	shrq	$62, %r8
	shlq	$2, %r9
	orq 	%r9, %r8
	movq	%r8, 208(%rsp)
	movq	216(%rsp), %rdi
	movq	224(%rsp), %r9
	movq	232(%rsp), %rcx
	movq	240(%rsp), %rdx
	movq	248(%rsp), %rax
	movq	$4611686018427387903, %r11
	movq	%rax, %rsi
	sarq	$63, %rsi
	movq	$3727233105432618321, %r8
	andq	%rsi, %r8
	addq	%r8, %rdi
	movq	%rdi, %r8
	andq	%r11, %r8
	shrq	$62, %rdi
	movq	$3718823987352861203, %rbx
	andq	%rsi, %rbx
	addq	%r9, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %r9
	andq	%r11, %r9
	shrq	$62, %rdi
	movq	$4611686018427387899, %rbx
	andq	%rsi, %rbx
	addq	%rcx, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %rcx
	andq	%r11, %rcx
	shrq	$62, %rdi
	movq	$4611685743549481023, %rbx
	andq	%rsi, %rbx
	addq	%rdx, %rdi
	addq	%rbx, %rdi
	movq	%rdi, %rdx
	andq	%r11, %rdx
	shrq	$62, %rdi
	movq	$255, %rbx
	andq	%rsi, %rbx
	addq	%rdi, %rax
	addq	%rbx, %rax
	movq	208(%rsp), %rsi
	sarq	$63, %rsi
	movq	%rsi, %rdi
	notq	%rdi
	movq	$0, %rbx
	subq	%r8, %rbx
	movq	%rbx, %rbp
	andq	%r11, %rbp
	sarq	$63, %rbx
	subq	%r9, %rbx
	movq	%rbx, %r12
	andq	%r11, %r12
	sarq	$63, %rbx
	subq	%rcx, %rbx
	movq	%rbx, %r13
	andq	%r11, %r13
	sarq	$63, %rbx
	subq	%rdx, %rbx
	movq	%rbx, %r14
	andq	%r11, %r14
	sarq	$63, %rbx
	subq	%rax, %rbx
	andq	%rdi, %r8
	andq	%rsi, %rbp
	orq 	%rbp, %r8
	andq	%rdi, %r9
	andq	%rsi, %r12
	orq 	%r12, %r9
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
	movq	$3727233105432618321, %rdi
	andq	%rsi, %rdi
	addq	%rdi, %r8
	movq	%r8, %rdi
	andq	%r11, %rdi
	shrq	$62, %r8
	movq	$3718823987352861203, %rbx
	andq	%rsi, %rbx
	addq	%r9, %r8
	addq	%rbx, %r8
	movq	%r8, %r9
	andq	%r11, %r9
	shrq	$62, %r8
	movq	$4611686018427387899, %rbx
	andq	%rsi, %rbx
	addq	%rcx, %r8
	addq	%rbx, %r8
	movq	%r8, %rcx
	andq	%r11, %rcx
	shrq	$62, %r8
	movq	$4611685743549481023, %rbx
	andq	%rsi, %rbx
	addq	%rdx, %r8
	addq	%rbx, %r8
	movq	%r8, %rdx
	andq	%r11, %rdx
	shrq	$62, %r8
	movq	$255, %r11
	andq	%rsi, %r11
	addq	%r8, %rax
	addq	%r11, %rax
	movq	%r9, %rsi
	shlq	$62, %rsi
	orq 	%rsi, %rdi
	shrq	$2, %r9
	movq	%rcx, %r8
	shlq	$60, %r8
	orq 	%r8, %r9
	shrq	$4, %rcx
	movq	%rdx, %r8
	shlq	$58, %r8
	orq 	%r8, %rcx
	shrq	$6, %rdx
	shlq	$56, %rax
	orq 	%rax, %rdx
	movq	(%rsp), %rax
	orq 	%r10, %rax
	movq	%rdi, (%rax)
	movq	%r9, 8(%rax)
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
.Lsfj_p256_fn_inv_ct$7:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fn_inv_ct$7
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fn_sub, %function
sfj_p256_fn_sub:
	movq	%rsp, %rax
	leaq	-16(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rax, 8(%rsp)
	movq	%rdx, %r8
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	orq 	%r10, %r8
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r8), %r9
	movq	8(%r8), %r10
	movq	16(%r8), %r11
	movq	24(%r8), %r8
	subq	%r9, %rax
	sbbq	%r10, %rcx
	sbbq	%r11, %rdx
	sbbq	%r8, %rsi
	movq	$0, %r10
	sbbq	%r10, %r10
	movq	$-884452912994769583, %r8
	andq	%r10, %r8
	movq	$-4834901526196019580, %r11
	andq	%r10, %r11
	movq	$-1, %r9
	andq	%r10, %r9
	movq	$-4294967296, %rbx
	andq	%r10, %rbx
	xorl	%r10d, %r10d
	adcxq	%r8, %rax
	adcxq	%r11, %rcx
	adcxq	%r9, %rdx
	adcxq	%rbx, %rsi
	movq	%rax, (%rdi)
	movq	%rcx, 8(%rdi)
	movq	%rdx, 16(%rdi)
	movq	%rsi, 24(%rdi)
	movq	(%rsp), %rbx
	movq	8(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$16, %rsp
	movq	$16, %rdi
.Lsfj_p256_fn_sub$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fn_sub$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fn_add, %function
sfj_p256_fn_add:
	movq	%rsp, %rax
	leaq	-24(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%rdx, %r8
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	orq 	%r10, %r8
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r8), %r9
	movq	8(%r8), %r10
	movq	16(%r8), %r11
	movq	24(%r8), %r8
	xorl	%ebx, %ebx
	movq	$0, %rbp
	adcxq	%r9, %rax
	adcxq	%r10, %rcx
	adcxq	%r11, %rdx
	adcxq	%r8, %rsi
	adcxq	%rbx, %rbp
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rsi, %r11
	movq	%rbp, %rbx
	movq	$-884452912994769583, %rbp
	subq	%rbp, %r8
	movq	$-4834901526196019580, %rbp
	sbbq	%rbp, %r9
	movq	$-1, %rbp
	sbbq	%rbp, %r10
	movq	$-4294967296, %rbp
	sbbq	%rbp, %r11
	movq	$0, %rbp
	sbbq	%rbp, %rbx
	cmovb	%rax, %r8
	cmovb	%rcx, %r9
	cmovb	%rdx, %r10
	cmovb	%rsi, %r11
	movq	%r8, (%rdi)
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
.Lsfj_p256_fn_add$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fn_add$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_p256_fn_mul, %function
sfj_p256_fn_mul:
	movq	%rsp, %rax
	leaq	-128(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 96(%rsp)
	movq	%rbp, 104(%rsp)
	movq	%r12, 112(%rsp)
	movq	%rax, 120(%rsp)
	lfence
	movq	$0, %r10
	orq 	%r10, %rdi
	orq 	%r10, %rsi
	orq 	%r10, %rdx
	movq	(%rsi), %rax
	movq	%rax, (%rsp)
	movq	8(%rsi), %rax
	movq	%rax, 8(%rsp)
	movq	16(%rsi), %rax
	movq	%rax, 16(%rsp)
	movq	24(%rsi), %rsi
	movq	%rsi, 24(%rsp)
	movq	(%rdx), %rax
	movq	%rax, 32(%rsp)
	movq	8(%rdx), %rax
	movq	%rax, 40(%rsp)
	movq	16(%rdx), %rax
	movq	%rax, 48(%rsp)
	movq	24(%rdx), %rsi
	movq	%rsi, 56(%rsp)
	xorl	%r10d, %r10d
	movq	(%rsp), %rax
	movq	32(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %r8, %rcx
	movq	40(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %r9
	adcxq	%rdx, %rcx
	movq	48(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r9
	movq	56(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r10, %rax
	xorl	%r11d, %r11d
	movq	8(%rsp), %r10
	movq	32(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r9
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %rax
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	16(%rsp), %rbx
	movq	32(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r9
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rax
	movq	48(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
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
	adcxq	%r12, %rsi
	adoxq	%rdx, %rax
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rax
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
	movq	%rax, 64(%rsp)
	movq	%r10, 72(%rsp)
	movq	%rbx, 80(%rsp)
	movq	%rdx, 88(%rsp)
	movq	$-3687945983376704433, %rdx
	movq	%r8, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %rcx
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %r9
	movq	$-1, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %r9
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rdx
	movq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %rax
	adcxq	%r11, %rax
	movq	$-3687945983376704433, %rdx
	movq	%rcx, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %r8
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r9
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %rsi
	movq	$-1, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %rax
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rax
	adoxq	%rdx, %r8
	adcxq	%r11, %r8
	movq	$-3687945983376704433, %rdx
	movq	%r9, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %rcx
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %rsi
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rsi
	adoxq	%rdx, %rax
	movq	$-1, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adoxq	%rdx, %r8
	movq	$-4294967296, %rdx
	movq	%rdx, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %rcx
	adcxq	%r11, %rcx
	movq	$-3687945983376704433, %rdx
	movq	%rsi, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %r9
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rax
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rax
	adoxq	%rdx, %r8
	movq	$-1, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r8
	adoxq	%rdx, %rcx
	movq	$-4294967296, %rdx
	movq	%rdx, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rcx
	adoxq	%rdx, %r9
	adcxq	%r11, %r9
	xorl	%r10d, %r10d
	movq	$0, %rbp
	movq	64(%rsp), %rdx
	adcxq	%rdx, %rax
	movq	72(%rsp), %rdx
	adcxq	%rdx, %r8
	movq	80(%rsp), %rdx
	adcxq	%rdx, %rcx
	movq	88(%rsp), %rdx
	adcxq	%rdx, %r9
	adcxq	%r10, %rbp
	movq	%rax, %rdx
	movq	%r8, %rsi
	movq	%rcx, %r10
	movq	%r9, %r11
	movq	%rbp, %rbx
	movq	$-884452912994769583, %rbp
	subq	%rbp, %rdx
	movq	$-4834901526196019580, %rbp
	sbbq	%rbp, %rsi
	movq	$-1, %rbp
	sbbq	%rbp, %r10
	movq	$-4294967296, %rbp
	sbbq	%rbp, %r11
	movq	$0, %rbp
	sbbq	%rbp, %rbx
	cmovb	%rax, %rdx
	cmovb	%r8, %rsi
	cmovb	%rcx, %r10
	cmovb	%r9, %r11
	movq	%rdx, (%rsp)
	movq	%rsi, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%r11, 24(%rsp)
	movq	$-8996981949549908318, %rdx
	movq	%rdx, 32(%rsp)
	movq	$5087230966250696614, %rdx
	movq	%rdx, 40(%rsp)
	movq	$2901921493521525849, %rdx
	movq	%rdx, 48(%rsp)
	movq	$7413256579398063648, %rdx
	movq	%rdx, 56(%rsp)
	xorl	%r10d, %r10d
	movq	(%rsp), %rax
	movq	32(%rsp), %rcx
	movq	%rax, %rdx
	mulxq	%rcx, %rcx, %r9
	movq	40(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %r8
	adcxq	%rdx, %r9
	movq	48(%rsp), %rsi
	movq	%rax, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %r8
	movq	56(%rsp), %r11
	movq	%rax, %rdx
	mulxq	%r11, %rdx, %rax
	adcxq	%rdx, %rsi
	adcxq	%r10, %rax
	xorl	%r11d, %r11d
	movq	8(%rsp), %r10
	movq	32(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	40(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %rsi
	movq	48(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rax
	movq	56(%rsp), %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rdx, %r10
	adcxq	%rdx, %rax
	adoxq	%r11, %r10
	adcxq	%r11, %r10
	xorl	%r11d, %r11d
	movq	16(%rsp), %rbx
	movq	32(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %r8
	adoxq	%rdx, %rsi
	movq	40(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rsi
	adoxq	%rdx, %rax
	movq	48(%rsp), %rbp
	movq	%rbx, %rdx
	mulxq	%rbp, %rbp, %rdx
	adcxq	%rbp, %rax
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
	adcxq	%r12, %rsi
	adoxq	%rdx, %rax
	movq	40(%rsp), %r12
	movq	%rbp, %rdx
	mulxq	%r12, %r12, %rdx
	adcxq	%r12, %rax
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
	movq	%rax, 32(%rsp)
	movq	%r10, 40(%rsp)
	movq	%rbx, 48(%rsp)
	movq	%rdx, 56(%rsp)
	movq	$-3687945983376704433, %rdx
	movq	%rcx, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %rax
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rcx
	adoxq	%rdx, %r9
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r9
	adoxq	%rdx, %r8
	movq	$-1, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %r8
	adoxq	%rdx, %rsi
	movq	$-4294967296, %rdx
	movq	%rdx, %rcx
	movq	%r10, %rdx
	mulxq	%rcx, %rcx, %rdx
	adcxq	%rcx, %rsi
	adoxq	%rdx, %rax
	adcxq	%r11, %rax
	movq	$-3687945983376704433, %rdx
	movq	%r9, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %rcx
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r9
	adoxq	%rdx, %r8
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %r8
	adoxq	%rdx, %rsi
	movq	$-1, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rsi
	adoxq	%rdx, %rax
	movq	$-4294967296, %rdx
	movq	%rdx, %r9
	movq	%r10, %rdx
	mulxq	%r9, %r9, %rdx
	adcxq	%r9, %rax
	adoxq	%rdx, %rcx
	adcxq	%r11, %rcx
	movq	$-3687945983376704433, %rdx
	movq	%r8, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %r9
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %r8
	adoxq	%rdx, %rsi
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rsi
	adoxq	%rdx, %rax
	movq	$-1, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rax
	adoxq	%rdx, %rcx
	movq	$-4294967296, %rdx
	movq	%rdx, %r8
	movq	%r10, %rdx
	mulxq	%r8, %r8, %rdx
	adcxq	%r8, %rcx
	adoxq	%rdx, %r9
	adcxq	%r11, %r9
	movq	$-3687945983376704433, %rdx
	movq	%rsi, %r10
	imulq	%rdx, %r10
	xorl	%r11d, %r11d
	movq	$0, %r8
	movq	$-884452912994769583, %rdx
	movq	%rdx, %rbx
	movq	%r10, %rdx
	mulxq	%rbx, %rbx, %rdx
	adcxq	%rbx, %rsi
	adoxq	%rdx, %rax
	movq	$-4834901526196019580, %rdx
	movq	%rdx, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rax
	adoxq	%rdx, %rcx
	movq	$-1, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %rcx
	adoxq	%rdx, %r9
	movq	$-4294967296, %rdx
	movq	%rdx, %rsi
	movq	%r10, %rdx
	mulxq	%rsi, %rsi, %rdx
	adcxq	%rsi, %r9
	adoxq	%rdx, %r8
	adcxq	%r11, %r8
	xorl	%r10d, %r10d
	movq	$0, %rbp
	movq	32(%rsp), %rdx
	adcxq	%rdx, %rax
	movq	40(%rsp), %rdx
	adcxq	%rdx, %rcx
	movq	48(%rsp), %rdx
	adcxq	%rdx, %r9
	movq	56(%rsp), %rdx
	adcxq	%rdx, %r8
	adcxq	%r10, %rbp
	movq	%rax, %rdx
	movq	%rcx, %rsi
	movq	%r9, %r10
	movq	%r8, %r11
	movq	%rbp, %rbx
	movq	$-884452912994769583, %rbp
	subq	%rbp, %rdx
	movq	$-4834901526196019580, %rbp
	sbbq	%rbp, %rsi
	movq	$-1, %rbp
	sbbq	%rbp, %r10
	movq	$-4294967296, %rbp
	sbbq	%rbp, %r11
	movq	$0, %rbp
	sbbq	%rbp, %rbx
	cmovb	%rax, %rdx
	cmovb	%rcx, %rsi
	cmovb	%r9, %r10
	cmovb	%r8, %r11
	movq	%rdx, (%rdi)
	movq	%rsi, 8(%rdi)
	movq	%r10, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	96(%rsp), %rbx
	movq	104(%rsp), %rbp
	movq	112(%rsp), %r12
	movq	120(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$128, %rsp
	movq	$128, %rdi
.Lsfj_p256_fn_mul$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_p256_fn_mul$1
	movq	%rsi, %rsp
	lfence
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
