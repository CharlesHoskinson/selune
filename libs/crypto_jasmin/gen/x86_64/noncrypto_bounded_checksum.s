	.att_syntax
	.text
	.p2align	5
	.global	sfj_noncrypto_adler16_block4
	.global	sfj_noncrypto_adler16_step
	.type	sfj_noncrypto_adler16_block4, %function
sfj_noncrypto_adler16_block4:
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	orq 	%rax, %rcx
	movb	(%rcx), %al
	movzbq	%al, %rax
	addq	%rax, %rsi
	movq	%rsi, %rax
	movq	%rsi, %r8
	subq	$251, %r8
	cmovnb	%r8, %rax
	subq	$502, %rsi
	cmovnb	%rsi, %rax
	addq	%rax, %rdx
	movq	%rdx, %rsi
	movq	%rdx, %r8
	subq	$251, %r8
	cmovnb	%r8, %rsi
	subq	$502, %rdx
	cmovnb	%rdx, %rsi
	movb	1(%rcx), %dl
	movzbq	%dl, %rdx
	addq	%rdx, %rax
	movq	%rax, %rdx
	movq	%rax, %r8
	subq	$251, %r8
	cmovnb	%r8, %rdx
	subq	$502, %rax
	cmovnb	%rax, %rdx
	addq	%rdx, %rsi
	movq	%rsi, %rax
	movq	%rsi, %r8
	subq	$251, %r8
	cmovnb	%r8, %rax
	subq	$502, %rsi
	cmovnb	%rsi, %rax
	movb	2(%rcx), %sil
	movzbq	%sil, %rsi
	addq	%rsi, %rdx
	movq	%rdx, %rsi
	movq	%rdx, %r8
	subq	$251, %r8
	cmovnb	%r8, %rsi
	subq	$502, %rdx
	cmovnb	%rdx, %rsi
	addq	%rsi, %rax
	movq	%rax, %rdx
	movq	%rax, %r8
	subq	$251, %r8
	cmovnb	%r8, %rdx
	subq	$502, %rax
	cmovnb	%rax, %rdx
	movb	3(%rcx), %al
	movzbq	%al, %rax
	addq	%rax, %rsi
	movq	%rsi, %rax
	movq	%rsi, %r8
	subq	$251, %r8
	cmovnb	%r8, %rax
	subq	$502, %rsi
	cmovnb	%rsi, %rax
	addq	%rax, %rdx
	movq	%rdx, %rsi
	movq	%rdx, %r8
	subq	$251, %r8
	cmovnb	%r8, %rsi
	subq	$502, %rdx
	cmovnb	%rdx, %rsi
	movq	%rax, (%rdi)
	movq	%rsi, 8(%rdi)
	shlq	$8, %rsi
	orq 	%rax, %rsi
	movq	%rsi, %rax
	ret
	.type	sfj_noncrypto_adler16_step, %function
sfj_noncrypto_adler16_step:
	lfence
	movq	$0, %rax
	orq 	%rax, %rdi
	addq	%rcx, %rsi
	movq	%rsi, %rax
	movq	%rsi, %r8
	subq	$251, %r8
	cmovnb	%r8, %rax
	subq	$502, %rsi
	cmovnb	%rsi, %rax
	addq	%rax, %rdx
	movq	%rdx, %rsi
	movq	%rdx, %r8
	subq	$251, %r8
	cmovnb	%r8, %rsi
	subq	$502, %rdx
	cmovnb	%rdx, %rsi
	movq	%rax, (%rdi)
	movq	%rsi, 8(%rdi)
	shlq	$8, %rsi
	orq 	%rax, %rsi
	movq	%rsi, %rax
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
