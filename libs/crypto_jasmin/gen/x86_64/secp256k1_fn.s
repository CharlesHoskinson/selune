	.att_syntax
	.text
	.p2align	5
	.global	sfj_k1_fn_inv_ct
	.global	sfj_k1_fn_sub
	.global	sfj_k1_fn_add
	.global	sfj_k1_fn_mul
	.type	sfj_k1_fn_inv_ct, %function
sfj_k1_fn_inv_ct:
	movq	%rsp, %rax
	leaq	-408(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 360(%rsp)
	movq	%rbp, 368(%rsp)
	movq	%r12, 376(%rsp)
	movq	%r13, 384(%rsp)
	movq	%r14, 392(%rsp)
	movq	%rax, 400(%rsp)
	movq	%rsi, %r8
	lfence
	movq	$0, %rsi
	orq 	%rsi, %rdi
	orq 	%rsi, %r8
	movq	%rdi, (%rsp)
	movq	(%r8), %rax
	movq	8(%r8), %rcx
	movq	16(%r8), %rdx
	movq	24(%r8), %rdi
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rdi, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %r8
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r13, %r11
	cmovb	%r8, %rax
	cmovb	%r9, %rcx
	cmovb	%r10, %rdx
	cmovb	%r11, %rdi
	movq	$4611686018427387903, %r8
	movq	%rax, %r9
	andq	%r8, %r9
	movq	%r9, 40(%rsp)
	shrq	$62, %rax
	movq	%rcx, %r9
	shlq	$2, %r9
	orq 	%r9, %rax
	andq	%r8, %rax
	movq	%rax, 48(%rsp)
	shrq	$60, %rcx
	movq	%rdx, %rax
	shlq	$4, %rax
	orq 	%rax, %rcx
	andq	%r8, %rcx
	movq	%rcx, 56(%rsp)
	shrq	$58, %rdx
	movq	%rdi, %rax
	shlq	$6, %rax
	orq 	%rax, %rdx
	andq	%r8, %rdx
	movq	%rdx, 64(%rsp)
	shrq	$56, %rdi
	movq	%rdi, 72(%rsp)
	movq	$4598842128380346689, %r8
	movq	%r8, 80(%rsp)
	movq	$3079181878673178862, %r8
	movq	%r8, 88(%rsp)
	movq	$4611686018427387883, %r8
	movq	%r8, 96(%rsp)
	movq	$4611686018427387903, %r8
	movq	%r8, 104(%rsp)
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
	movq	$-1, %rax
	movq	%rax, 8(%rsp)
	movq	$10, %rax
	movq	%rax, 16(%rsp)
	jmp 	.Lsfj_k1_fn_inv_ct$1
.Lsfj_k1_fn_inv_ct$2:
	movq	$-1, %rax
	cmovbe	%rax, %rsi
.Lsfj_k1_fn_inv_ct$1:
	movq	8(%rsp), %rax
	movq	80(%rsp), %rcx
	movq	40(%rsp), %rdx
	movq	$8, %rdi
	movq	$0, %r8
	movq	$0, %r9
	movq	$8, %r10
	movq	$59, %r11
	jmp 	.Lsfj_k1_fn_inv_ct$3
.Lsfj_k1_fn_inv_ct$4:
	movq	$-1, %rbx
	cmovbe	%rbx, %rsi
.Lsfj_k1_fn_inv_ct$3:
	movq	%rax, %rbx
	sarq	$63, %rbx
	movq	%rdx, %rbp
	andq	$1, %rbp
	negq	%rbp
	movq	%rcx, %r13
	xorq	%rbx, %r13
	subq	%rbx, %r13
	movq	%rdi, %r14
	xorq	%rbx, %r14
	subq	%rbx, %r14
	movq	%r8, %r12
	xorq	%rbx, %r12
	subq	%rbx, %r12
	andq	%rbp, %r13
	addq	%r13, %rdx
	andq	%rbp, %r14
	addq	%r14, %r9
	andq	%rbp, %r12
	addq	%r12, %r10
	andq	%rbp, %rbx
	xorq	%rbx, %rax
	decq	%rax
	movq	%rdx, %r12
	andq	%rbx, %r12
	addq	%r12, %rcx
	movq	%r9, %r12
	andq	%rbx, %r12
	addq	%r12, %rdi
	movq	%r10, %r12
	andq	%rbx, %r12
	addq	%r12, %r8
	shrq	$1, %rdx
	shlq	$1, %rdi
	shlq	$1, %r8
	decq	%r11
	cmpq	$0, %r11
	jnbe	.Lsfj_k1_fn_inv_ct$4
	movq	$-1, %rcx
	cmovnbe	%rcx, %rsi
	movq	%rax, 8(%rsp)
	movq	%r9, 24(%rsp)
	movq	%r10, 32(%rsp)
	movq	152(%rsp), %rax
	sarq	$63, %rax
	movq	192(%rsp), %rcx
	sarq	$63, %rcx
	movq	%rdi, %rdx
	andq	%rax, %rdx
	movq	%r8, %rax
	andq	%rcx, %rax
	addq	%rax, %rdx
	movq	120(%rsp), %rcx
	imulq	%rdi, %rcx
	movq	160(%rsp), %rax
	imulq	%r8, %rax
	addq	%rax, %rcx
	movq	$3815112494326173377, %rax
	imulq	%rax, %rcx
	addq	%rdx, %rcx
	movq	$4611686018427387903, %r9
	andq	%r9, %rcx
	movq	%rdx, %rax
	subq	%rcx, %rax
	movq	$0, %r10
	movq	$0, %rcx
	movq	120(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	160(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4598842128380346689, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	128(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	168(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$3079181878673178862, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 200(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	136(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	176(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4611686018427387883, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 208(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	144(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	184(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 216(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	152(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rdi, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	192(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%r8, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$255, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	sarq	$63, %rax
	andq	%rax, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 224(%rsp)
	shrdq	$62, %r10, %rcx
	movq	%rcx, 232(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %rcx
	movq	80(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	40(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	88(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	48(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 240(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 248(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	104(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	64(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 256(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	112(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	andq	%r11, %rdi
	subq	%rdi, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	72(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rdi
	sarq	$63, %rdi
	movq	%r11, %r12
	andq	%rdi, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	andq	%r11, %r8
	subq	%r8, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 264(%rsp)
	shrdq	$62, %r10, %rcx
	movq	%rcx, 272(%rsp)
	movq	24(%rsp), %rdi
	movq	32(%rsp), %r8
	movq	152(%rsp), %rax
	sarq	$63, %rax
	movq	192(%rsp), %rcx
	sarq	$63, %rcx
	movq	%rdi, %rdx
	andq	%rax, %rdx
	movq	%r8, %rax
	andq	%rcx, %rax
	addq	%rax, %rdx
	movq	120(%rsp), %rcx
	imulq	%rdi, %rcx
	movq	160(%rsp), %rax
	imulq	%r8, %rax
	addq	%rax, %rcx
	movq	$3815112494326173377, %rax
	imulq	%rax, %rcx
	addq	%rdx, %rcx
	movq	$4611686018427387903, %r9
	andq	%r9, %rcx
	movq	%rdx, %rax
	subq	%rcx, %rax
	movq	$0, %r10
	movq	$0, %rcx
	movq	120(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	160(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4598842128380346689, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	128(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	168(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$3079181878673178862, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 280(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	136(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	176(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4611686018427387883, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 288(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	144(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	184(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$4611686018427387903, %rdx
	movq	%rdx, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rax, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rdx
	andq	%r9, %rdx
	movq	%rdx, 296(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	152(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%rdi, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	192(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rbx, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	movq	%r8, %r12
	andq	%r11, %r12
	subq	%r12, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	$255, %r11
	movq	%rax, %rdx
	mulxq	%r11, %rbx, %rdx
	sarq	$63, %rax
	andq	%rax, %r11
	subq	%r11, %rdx
	addq	%rbx, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 304(%rsp)
	shrdq	$62, %r10, %rcx
	movq	%rcx, 312(%rsp)
	movq	$4611686018427387903, %r9
	movq	$0, %r10
	movq	$0, %rcx
	movq	80(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	40(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	88(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	48(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 320(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	96(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	56(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 328(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	104(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	64(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rbp
	sarq	$63, %rbp
	andq	%rbp, %r11
	subq	%r11, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 336(%rsp)
	shrdq	$62, %r10, %rcx
	sarq	$62, %r10
	movq	112(%rsp), %r11
	movq	%rdi, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%rdi, %rbp
	sarq	$63, %rbp
	movq	%r11, %r12
	andq	%rbp, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	andq	%r11, %rdi
	subq	%rdi, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	72(%rsp), %r11
	movq	%r8, %rdx
	mulxq	%r11, %rax, %rdx
	movq	%r8, %rdi
	sarq	$63, %rdi
	movq	%r11, %r12
	andq	%rdi, %r12
	subq	%r12, %rdx
	sarq	$63, %r11
	andq	%r11, %r8
	subq	%r8, %rdx
	addq	%rax, %rcx
	adcq	%rdx, %r10
	movq	%rcx, %rax
	andq	%r9, %rax
	movq	%rax, 344(%rsp)
	shrdq	$62, %r10, %rcx
	movq	%rcx, 352(%rsp)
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
	jnbe	.Lsfj_k1_fn_inv_ct$2
	movq	$-1, %rax
	cmovnbe	%rax, %rsi
	movq	120(%rsp), %r8
	movq	128(%rsp), %r11
	movq	136(%rsp), %rcx
	movq	144(%rsp), %rdx
	movq	152(%rsp), %rax
	movq	$4611686018427387903, %r9
	movq	%rax, %rdi
	sarq	$63, %rdi
	movq	$4598842128380346689, %r10
	andq	%rdi, %r10
	addq	%r10, %r8
	movq	%r8, %r10
	andq	%r9, %r10
	shrq	$62, %r8
	movq	$3079181878673178862, %rbx
	andq	%rdi, %rbx
	addq	%r11, %r8
	addq	%rbx, %r8
	movq	%r8, %r11
	andq	%r9, %r11
	shrq	$62, %r8
	movq	$4611686018427387883, %rbx
	andq	%rdi, %rbx
	addq	%rcx, %r8
	addq	%rbx, %r8
	movq	%r8, %rcx
	andq	%r9, %rcx
	shrq	$62, %r8
	movq	$4611686018427387903, %rbx
	andq	%rdi, %rbx
	addq	%rdx, %r8
	addq	%rbx, %r8
	movq	%r8, %rdx
	andq	%r9, %rdx
	shrq	$62, %r8
	movq	$255, %rbx
	andq	%rdi, %rbx
	addq	%r8, %rax
	addq	%rbx, %rax
	movq	112(%rsp), %rdi
	sarq	$63, %rdi
	movq	%rdi, %r8
	notq	%r8
	movq	$0, %rbx
	subq	%r10, %rbx
	movq	%rbx, %rbp
	andq	%r9, %rbp
	sarq	$63, %rbx
	subq	%r11, %rbx
	movq	%rbx, %r12
	andq	%r9, %r12
	sarq	$63, %rbx
	subq	%rcx, %rbx
	movq	%rbx, %r13
	andq	%r9, %r13
	sarq	$63, %rbx
	subq	%rdx, %rbx
	movq	%rbx, %r14
	andq	%r9, %r14
	sarq	$63, %rbx
	subq	%rax, %rbx
	andq	%r8, %r10
	andq	%rdi, %rbp
	orq 	%rbp, %r10
	andq	%r8, %r11
	andq	%rdi, %r12
	orq 	%r12, %r11
	andq	%r8, %rcx
	andq	%rdi, %r13
	orq 	%r13, %rcx
	andq	%r8, %rdx
	andq	%rdi, %r14
	orq 	%r14, %rdx
	andq	%r8, %rax
	andq	%rdi, %rbx
	orq 	%rbx, %rax
	movq	%rax, %rdi
	sarq	$63, %rdi
	movq	$4598842128380346689, %r8
	andq	%rdi, %r8
	addq	%r8, %r10
	movq	%r10, %r8
	andq	%r9, %r8
	shrq	$62, %r10
	movq	$3079181878673178862, %rbx
	andq	%rdi, %rbx
	addq	%r11, %r10
	addq	%rbx, %r10
	movq	%r10, %r11
	andq	%r9, %r11
	shrq	$62, %r10
	movq	$4611686018427387883, %rbx
	andq	%rdi, %rbx
	addq	%rcx, %r10
	addq	%rbx, %r10
	movq	%r10, %rcx
	andq	%r9, %rcx
	shrq	$62, %r10
	movq	$4611686018427387903, %rbx
	andq	%rdi, %rbx
	addq	%rdx, %r10
	addq	%rbx, %r10
	movq	%r10, %rdx
	andq	%r9, %rdx
	shrq	$62, %r10
	movq	$255, %r9
	andq	%rdi, %r9
	addq	%r10, %rax
	addq	%r9, %rax
	movq	%r11, %rdi
	shlq	$62, %rdi
	orq 	%r8, %rdi
	shrq	$2, %r11
	movq	%rcx, %r9
	shlq	$60, %r9
	orq 	%r9, %r11
	shrq	$4, %rcx
	movq	%rdx, %r9
	shlq	$58, %r9
	orq 	%r9, %rcx
	shrq	$6, %rdx
	shlq	$56, %rax
	orq 	%rax, %rdx
	movq	(%rsp), %rax
	orq 	%rsi, %rax
	movq	%rdi, (%rax)
	movq	%r11, 8(%rax)
	movq	%rcx, 16(%rax)
	movq	%rdx, 24(%rax)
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
.Lsfj_k1_fn_inv_ct$5:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fn_inv_ct$5
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fn_sub, %function
sfj_k1_fn_sub:
	movq	%rsp, %rax
	leaq	-40(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%r12, 16(%rsp)
	movq	%r13, 24(%rsp)
	movq	%rax, 32(%rsp)
	movq	%rdx, %r11
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %r11
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r11), %r8
	movq	8(%r11), %r9
	movq	16(%r11), %r10
	movq	24(%r11), %r13
	movq	$0, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	subq	%r8, %rax
	sbbq	%r9, %rcx
	sbbq	%r10, %rdx
	sbbq	%r13, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	movq	$0, %r9
	cmovb	%rbp, %r9
	movq	$0, %r10
	cmovb	%r12, %r10
	subq	%r8, %rax
	sbbq	%r9, %rcx
	sbbq	%r10, %rdx
	sbbq	%r11, %rsi
	movq	$0, %r8
	cmovb	%rbx, %r8
	movq	$0, %r9
	cmovb	%rbp, %r9
	movq	$0, %r10
	cmovb	%r12, %r10
	subq	%r8, %rax
	sbbq	%r9, %rcx
	sbbq	%r10, %rdx
	sbbq	%r11, %rsi
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rsi, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %r8
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r13, %r11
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
	movq	16(%rsp), %r12
	movq	24(%rsp), %r13
	movq	32(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$40, %rsp
	movq	$40, %rdi
.Lsfj_k1_fn_sub$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fn_sub$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fn_add, %function
sfj_k1_fn_add:
	movq	%rsp, %rax
	leaq	-40(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%r12, 16(%rsp)
	movq	%r13, 24(%rsp)
	movq	%rax, 32(%rsp)
	movq	%rdx, %r9
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rsi
	orq 	%rax, %r9
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rsi
	movq	(%r9), %r8
	movq	8(%r9), %r10
	movq	16(%r9), %r11
	movq	24(%r9), %r9
	xorl	%ebx, %ebx
	adcxq	%r8, %rax
	adcxq	%r10, %rcx
	adcxq	%r11, %rdx
	adcxq	%r9, %rsi
	movq	$4624529908474429119, %r8
	movq	$4994812053365940164, %r9
	movq	$1, %r10
	movq	$0, %r11
	cmovb	%r8, %r11
	movq	$0, %rbx
	cmovb	%r9, %rbx
	movq	$0, %rbp
	cmovb	%r10, %rbp
	xorl	%r12d, %r12d
	adcxq	%r11, %rax
	adcxq	%rbx, %rcx
	adcxq	%rbp, %rdx
	adcxq	%r12, %rsi
	movq	$0, %r11
	cmovb	%r8, %r11
	movq	$0, %r8
	cmovb	%r9, %r8
	movq	$0, %r9
	cmovb	%r10, %r9
	xorl	%r10d, %r10d
	adcxq	%r11, %rax
	adcxq	%r8, %rcx
	adcxq	%r9, %rdx
	adcxq	%r10, %rsi
	movq	%rax, %r8
	movq	%rcx, %r9
	movq	%rdx, %r10
	movq	%rsi, %r11
	movq	$4624529908474429119, %rbx
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%rbx, %r8
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r13, %r11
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
	movq	16(%rsp), %r12
	movq	24(%rsp), %r13
	movq	32(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$40, %rsp
	movq	$40, %rdi
.Lsfj_k1_fn_add$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fn_add$1
	movq	%rsi, %rsp
	lfence
	ret
	.type	sfj_k1_fn_mul, %function
sfj_k1_fn_mul:
	movq	%rsp, %rax
	leaq	-72(%rsp), %rsp
	andq	$-8, %rsp
	movq	%rbx, 32(%rsp)
	movq	%rbp, 40(%rsp)
	movq	%r12, 48(%rsp)
	movq	%r13, 56(%rsp)
	movq	%rax, 64(%rsp)
	movq	%rdi, %r11
	movq	%rdx, %r9
	lfence
	movq	$0, %rax
	orq 	%rax, %r11
	orq 	%rax, %rsi
	orq 	%rax, %r9
	movq	(%rsi), %r8
	movq	8(%rsi), %rbp
	movq	16(%rsi), %r10
	movq	24(%rsi), %rdi
	xorl	%r12d, %r12d
	movq	(%r9), %rax
	movq	%r8, %rdx
	mulxq	%rax, %rcx, %rax
	movq	8(%r9), %rsi
	movq	%r8, %rdx
	mulxq	%rsi, %rdx, %rsi
	adcxq	%rdx, %rax
	movq	16(%r9), %r13
	movq	%r8, %rdx
	mulxq	%r13, %rdx, %rbx
	adcxq	%rdx, %rsi
	movq	24(%r9), %r13
	movq	%r8, %rdx
	mulxq	%r13, %rdx, %r8
	adcxq	%rdx, %rbx
	adcxq	%r12, %r8
	xorl	%r12d, %r12d
	movq	(%r9), %r13
	movq	%rbp, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rax
	adoxq	%rdx, %rsi
	movq	8(%r9), %r13
	movq	%rbp, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rbx
	movq	16(%r9), %r13
	movq	%rbp, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r8
	movq	24(%r9), %r13
	movq	%rbp, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	movq	$0, %rbp
	adoxq	%rdx, %rbp
	adcxq	%r12, %rbp
	xorl	%r12d, %r12d
	movq	(%r9), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rbx
	movq	8(%r9), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r8
	movq	16(%r9), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbp
	movq	24(%r9), %r13
	movq	%r10, %rdx
	mulxq	%r13, %r10, %rdx
	adcxq	%r10, %rbp
	movq	$0, %r10
	adoxq	%rdx, %r10
	adcxq	%r12, %r10
	xorl	%r12d, %r12d
	movq	(%r9), %r13
	movq	%rdi, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbx
	adoxq	%rdx, %r8
	movq	8(%r9), %r13
	movq	%rdi, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %r8
	adoxq	%rdx, %rbp
	movq	16(%r9), %r13
	movq	%rdi, %rdx
	mulxq	%r13, %r13, %rdx
	adcxq	%r13, %rbp
	adoxq	%rdx, %r10
	movq	24(%r9), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %rdi, %rdx
	adcxq	%rdi, %r10
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%r12, %rdi
	movq	%r8, (%rsp)
	movq	%rbp, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%rdi, 24(%rsp)
	movq	$4624529908474429119, %rdi
	xorl	%r8d, %r8d
	movq	(%rsp), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %r10, %rdx
	adcxq	%r10, %rcx
	adoxq	%rdx, %rax
	movq	8(%rsp), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %r10, %rdx
	adcxq	%r10, %rax
	adoxq	%rdx, %rsi
	movq	16(%rsp), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rbx
	movq	24(%rsp), %r9
	movq	%rdi, %rdx
	mulxq	%r9, %rdi, %rdx
	adcxq	%rdi, %rbx
	movq	$0, %rdi
	adoxq	%rdx, %rdi
	adcxq	%r8, %rdi
	movq	$4994812053365940164, %r8
	xorl	%r9d, %r9d
	movq	(%rsp), %r10
	movq	%r8, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rax
	adoxq	%rdx, %rsi
	movq	8(%rsp), %r10
	movq	%r8, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rsi
	adoxq	%rdx, %rbx
	movq	16(%rsp), %r10
	movq	%r8, %rdx
	mulxq	%r10, %r10, %rdx
	adcxq	%r10, %rbx
	adoxq	%rdx, %rdi
	movq	24(%rsp), %r10
	movq	%r8, %rdx
	mulxq	%r10, %rdx, %r10
	adcxq	%rdx, %rdi
	movq	$0, %rdx
	adoxq	%r10, %rdx
	adcxq	%r9, %rdx
	xorl	%r8d, %r8d
	movq	(%rsp), %r9
	adcxq	%r9, %rsi
	movq	8(%rsp), %r9
	adcxq	%r9, %rbx
	movq	16(%rsp), %r9
	adcxq	%r9, %rdi
	movq	24(%rsp), %r9
	adcxq	%r9, %rdx
	movq	$0, %r10
	adcxq	%r8, %r10
	movq	%rdx, %r9
	movq	$0, %r8
	movq	$4624529908474429119, %rdx
	movq	%rdx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rdi, %r13, %rdx
	adcxq	%r13, %rcx
	adoxq	%rdx, %rax
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %rax
	adoxq	%rdx, %rsi
	adcxq	%r12, %rsi
	adoxq	%r12, %rbx
	adcxq	%r12, %rbx
	adoxq	%r12, %r8
	adcxq	%r12, %r8
	movq	$4994812053365940164, %rdx
	movq	%rdx, %rbp
	xorl	%r12d, %r12d
	movq	%rbp, %rdx
	mulxq	%rdi, %r13, %rdx
	adcxq	%r13, %rax
	adoxq	%rdx, %rsi
	movq	%rbp, %rdx
	mulxq	%r9, %r13, %rdx
	adcxq	%r13, %rsi
	adoxq	%rdx, %rbx
	adcxq	%r12, %rbx
	adoxq	%r12, %r8
	adcxq	%r12, %r8
	xorl	%edx, %edx
	adcxq	%rdi, %rsi
	adcxq	%r9, %rbx
	adcxq	%rdx, %r8
	movq	%r10, %rdi
	negq	%rdi
	movq	$4624529908474429119, %rdx
	andq	%rdi, %rdx
	movq	$4994812053365940164, %r9
	andq	%rdi, %r9
	xorl	%edi, %edi
	adcxq	%rdx, %rsi
	adcxq	%r9, %rbx
	adcxq	%r10, %r8
	xorl	%r9d, %r9d
	movq	$4624529908474429119, %rdx
	movq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %rcx
	adoxq	%rdx, %rax
	movq	$4994812053365940164, %rdx
	movq	%rdx, %r10
	movq	%r8, %rdx
	mulxq	%r10, %rdi, %rdx
	adcxq	%rdi, %rax
	adoxq	%rdx, %rsi
	adcxq	%r8, %rsi
	adoxq	%r9, %rbx
	adcxq	%r9, %rbx
	movq	$0, %rdx
	adoxq	%r9, %rdx
	adcxq	%r9, %rdx
	movq	%rdx, %rdi
	negq	%rdi
	movq	$4624529908474429119, %r8
	andq	%rdi, %r8
	movq	$4994812053365940164, %r9
	andq	%rdi, %r9
	xorl	%r10d, %r10d
	adcxq	%r8, %rcx
	adcxq	%r9, %rax
	adcxq	%rdx, %rsi
	adcxq	%r10, %rbx
	movq	%rcx, %rdx
	movq	%rax, %r9
	movq	%rsi, %r10
	movq	%rbx, %rdi
	movq	$4624529908474429119, %r8
	movq	$4994812053365940164, %rbp
	movq	$1, %r12
	xorl	%r13d, %r13d
	adcxq	%r8, %rdx
	adcxq	%rbp, %r9
	adcxq	%r12, %r10
	adcxq	%r13, %rdi
	cmovb	%rdx, %rcx
	cmovb	%r9, %rax
	cmovb	%r10, %rsi
	cmovb	%rdi, %rbx
	movq	%rcx, (%r11)
	movq	%rax, 8(%r11)
	movq	%rsi, 16(%r11)
	movq	%rbx, 24(%r11)
	movq	32(%rsp), %rbx
	movq	40(%rsp), %rbp
	movq	48(%rsp), %r12
	movq	56(%rsp), %r13
	movq	64(%rsp), %rsp
	movq	%rsp, %rsi
	andq	$-8, %rsp
	subq	$72, %rsp
	movq	$72, %rdi
.Lsfj_k1_fn_mul$1:
	subq	$8, %rdi
	movq	$0, (%rsp,%rdi)
	jne 	.Lsfj_k1_fn_mul$1
	movq	%rsi, %rsp
	lfence
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
