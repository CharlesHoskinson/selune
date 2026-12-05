	.global	sfj_arm_table_select_ct
	.global	sfj_arm_cselect256_ct
	.global	sfj_arm_add256_ct
	.p2align	2
	.type	sfj_arm_table_select_ct, %function
sfj_arm_table_select_ct:
	str 	x30, [sp, #-16]!
	movz	x4, #0
	movz	x5, #0
	movz	x6, #0
	movz	x7, #0
	movz	x8, #0
	b   	.Lsfj_arm_table_select_ct$1
.Lsfj_arm_table_select_ct$2:
	ldr 	x9, [x1]
	ldr 	x10, [x1, #8]
	ldr 	x11, [x1, #16]
	ldr 	x12, [x1, #24]
	eor 	x13, x8, x3
	neg 	x14, x13
	orr 	x13, x13, x14
	asr 	x13, x13, #63
	mvn 	x13, x13
	and 	x9, x9, x13
	orr 	x4, x4, x9
	and 	x10, x10, x13
	orr 	x5, x5, x10
	and 	x11, x11, x13
	orr 	x6, x6, x11
	and 	x12, x12, x13
	orr 	x7, x7, x12
	add 	x1, x1, #32
	add 	x8, x8, #1
.Lsfj_arm_table_select_ct$1:
	cmp 	x8, x2
	b.cc	.Lsfj_arm_table_select_ct$2
	str 	x4, [x0]
	str 	x5, [x0, #8]
	str 	x6, [x0, #16]
	str 	x7, [x0, #24]
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_cselect256_ct, %function
sfj_arm_cselect256_ct:
	str 	x30, [sp, #-16]!
	ldr 	x4, [x1]
	ldr 	x5, [x1, #8]
	ldr 	x6, [x1, #16]
	ldr 	x1, [x1, #24]
	ldr 	x7, [x2]
	ldr 	x8, [x2, #8]
	ldr 	x9, [x2, #16]
	ldr 	x2, [x2, #24]
	neg 	x10, x3
	orr 	x3, x3, x10
	asr 	x3, x3, #63
	eor 	x7, x4, x7
	and 	x7, x7, x3
	eor 	x4, x4, x7
	eor 	x7, x5, x8
	and 	x7, x7, x3
	eor 	x5, x5, x7
	eor 	x7, x6, x9
	and 	x7, x7, x3
	eor 	x6, x6, x7
	eor 	x7, x1, x2
	and 	x7, x7, x3
	eor 	x1, x1, x7
	str 	x4, [x0]
	str 	x5, [x0, #8]
	str 	x6, [x0, #16]
	str 	x1, [x0, #24]
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_add256_ct, %function
sfj_arm_add256_ct:
	str 	x30, [sp, #-16]!
	ldr 	x4, [x1]
	ldr 	x5, [x1, #8]
	ldr 	x6, [x1, #16]
	ldr 	x1, [x1, #24]
	ldr 	x7, [x2]
	ldr 	x8, [x2, #8]
	ldr 	x9, [x2, #16]
	ldr 	x2, [x2, #24]
	adds	x4, x4, x7
	adcs	x5, x5, x8
	adcs	x6, x6, x9
	adcs	x1, x1, x2
	str 	x4, [x0]
	str 	x5, [x0, #8]
	str 	x6, [x0, #16]
	str 	x1, [x0, #24]
	movz	x0, #0
	adc 	x0, x0, x0
	ldr 	x30, [sp], #16
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
