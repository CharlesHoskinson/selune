	.global	sfj_arm_k1_sign_core_ct
	.global	sfj_arm_k1_scalar_mul_base_ct
	.p2align	2
	.type	sfj_arm_k1_sign_core_ct, %function
sfj_arm_k1_sign_core_ct:
	str 	x30, [sp, #-16]!
	sub 	x17, sp, #160
	and 	x17, x17, #18446744073709551600
	mov 	x16, sp
	mov 	sp, x17
	str 	x19, [sp, #88]
	str 	x20, [sp, #96]
	str 	x21, [sp, #104]
	str 	x22, [sp, #112]
	str 	x23, [sp, #120]
	str 	x24, [sp, #128]
	str 	x25, [sp, #136]
	str 	x26, [sp, #144]
	str 	x16, [sp, #152]
	mov 	x6, x1
	mov 	x7, x2
	mov 	x2, x4
	mov 	x1, x5
	str 	x0, [sp]
	str 	x6, [sp, #8]
	str 	x7, [sp, #16]
	str 	x3, [sp, #24]
	str 	x1, [sp, #32]
	sub 	sp, sp, #32
	bl  	.Lk1_comb_mul_hom$1
.Lsfj_arm_k1_sign_core_ct$10:
	add 	sp, sp, #32
	ldr 	x1, [sp, #32]
	ldr 	x0, [x1, #64]
	ldr 	x2, [x1, #72]
	ldr 	x3, [x1, #80]
	ldr 	x4, [x1, #88]
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x10
	adcs	x8, x3, x10
	adcs	x7, x4, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x5, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x6, x2, x6
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x8, x3, x8
	eor 	x7, x7, x4
	and 	x7, x7, x9
	eor 	x7, x4, x7
	str 	x5, [x1, #64]
	str 	x6, [x1, #72]
	str 	x8, [x1, #80]
	str 	x7, [x1, #88]
	orr 	x0, x5, x6
	orr 	x0, x0, x8
	orr 	x0, x0, x7
	neg 	x14, x0
	orr 	x0, x0, x14
	asr 	x0, x0, #63
	str 	x0, [sp, #40]
	movz	x14, #64559
	movk	x14, #65535, lsl #16
	movk	x14, #65534, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #48]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	movk	x14, #65535, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #56]
	str 	x14, [sp, #64]
	str 	x14, [sp, #72]
	movz	x14, #255
	str 	x14, [sp, #80]
	add 	x6, sp, #48
	movz	x0, #51919
	movk	x0, #11738, lsl #16
	movk	x0, #63202, lsl #32
	movk	x0, #10183, lsl #48
	add 	x2, x1, #288
	add 	x7, x1, #64
	sub 	sp, sp, #400
	bl  	.Lk1_sg59_inv_mem$1
.Lsfj_arm_k1_sign_core_ct$9:
	add 	sp, sp, #400
	ldr 	x1, [sp, #32]
	add 	x2, x1, #320
	mov 	x7, x1
	add 	x9, x1, #288
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lsfj_arm_k1_sign_core_ct$8:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lsfj_arm_k1_sign_core_ct$7:
	ldr 	x1, [sp, #32]
	ldr 	x0, [x1, #320]
	ldr 	x2, [x1, #328]
	ldr 	x3, [x1, #336]
	ldr 	x4, [x1, #344]
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x6
	adcs	x8, x3, x7
	adcs	x7, x4, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x5, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x6, x2, x6
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x8, x3, x8
	eor 	x7, x7, x4
	and 	x7, x7, x9
	eor 	x7, x4, x7
	str 	x5, [x1, #384]
	str 	x6, [x1, #392]
	str 	x8, [x1, #400]
	str 	x7, [x1, #408]
	ldr 	x2, [sp, #16]
	ldr 	x0, [x2]
	ldr 	x3, [x2, #8]
	ldr 	x4, [x2, #16]
	ldr 	x2, [x2, #24]
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x3, x6
	adcs	x8, x4, x7
	adcs	x7, x2, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x5, x0, x5
	eor 	x6, x6, x3
	and 	x6, x6, x9
	eor 	x6, x3, x6
	eor 	x8, x8, x4
	and 	x8, x8, x9
	eor 	x4, x4, x8
	eor 	x7, x7, x2
	and 	x7, x7, x9
	eor 	x7, x2, x7
	str 	x5, [x1, #352]
	str 	x6, [x1, #360]
	str 	x4, [x1, #368]
	str 	x7, [x1, #376]
	movz	x14, #16705
	movk	x14, #53302, lsl #16
	movk	x14, #24204, lsl #32
	movk	x14, #16338, lsl #48
	str 	x14, [sp, #48]
	movz	x14, #33006
	movk	x14, #48418, lsl #16
	movk	x14, #29594, lsl #32
	movk	x14, #10939, lsl #48
	str 	x14, [sp, #56]
	movz	x14, #65515
	movk	x14, #65535, lsl #16
	movk	x14, #65535, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #64]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	movk	x14, #65535, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #72]
	movz	x14, #255
	str 	x14, [sp, #80]
	add 	x6, sp, #48
	movz	x0, #20161
	movk	x0, #43639, lsl #16
	movk	x0, #153, lsl #32
	movk	x0, #13554, lsl #48
	add 	x2, x1, #416
	add 	x7, x1, #352
	sub 	sp, sp, #400
	bl  	.Lk1_sg59_inv_mem$1
.Lsfj_arm_k1_sign_core_ct$6:
	add 	sp, sp, #400
	ldr 	x1, [sp, #32]
	ldr 	x6, [sp, #8]
	ldr 	x0, [x6]
	ldr 	x2, [x6, #8]
	ldr 	x3, [x6, #16]
	ldr 	x4, [x6, #24]
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x6
	adcs	x8, x3, x7
	adcs	x7, x4, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x5, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x6, x2, x6
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x8, x3, x8
	eor 	x7, x7, x4
	and 	x7, x7, x9
	eor 	x7, x4, x7
	str 	x5, [x1, #192]
	str 	x6, [x1, #200]
	str 	x8, [x1, #208]
	str 	x7, [x1, #216]
	add 	x3, x1, #544
	add 	x7, x1, #384
	add 	x9, x1, #192
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lsfj_arm_k1_sign_core_ct$5:
	add 	sp, sp, #288
	ldr 	x1, [sp, #32]
	add 	x2, x1, #448
	add 	x3, x1, #544
	bl  	.Lk1_fn_reduce512_mem$1
.Lsfj_arm_k1_sign_core_ct$4:
	ldr 	x1, [sp, #32]
	ldr 	x3, [sp, #24]
	ldr 	x0, [x3]
	ldr 	x2, [x3, #8]
	ldr 	x4, [x3, #16]
	ldr 	x3, [x3, #24]
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x6
	adcs	x8, x4, x7
	adcs	x7, x3, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x5, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x6, x2, x6
	eor 	x8, x8, x4
	and 	x8, x8, x9
	eor 	x4, x4, x8
	eor 	x7, x7, x3
	and 	x7, x7, x9
	eor 	x7, x3, x7
	str 	x5, [x1, #224]
	str 	x6, [x1, #232]
	str 	x4, [x1, #240]
	str 	x7, [x1, #248]
	add 	x2, x1, #480
	add 	x7, x1, #224
	add 	x9, x1, #448
	bl  	.Lk1_fn_add_mem$1
.Lsfj_arm_k1_sign_core_ct$3:
	ldr 	x1, [sp, #32]
	add 	x3, x1, #544
	add 	x7, x1, #416
	add 	x9, x1, #480
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lsfj_arm_k1_sign_core_ct$2:
	add 	sp, sp, #288
	ldr 	x1, [sp, #32]
	add 	x2, x1, #512
	add 	x3, x1, #544
	bl  	.Lk1_fn_reduce512_mem$1
.Lsfj_arm_k1_sign_core_ct$1:
	ldr 	x1, [sp, #32]
	ldr 	x5, [x1, #352]
	ldr 	x6, [x1, #360]
	ldr 	x4, [x1, #368]
	ldr 	x7, [x1, #376]
	orr 	x0, x5, x6
	orr 	x0, x0, x4
	orr 	x0, x0, x7
	neg 	x14, x0
	orr 	x0, x0, x14
	asr 	x0, x0, #63
	ldr 	x5, [x1, #384]
	ldr 	x6, [x1, #392]
	ldr 	x4, [x1, #400]
	ldr 	x7, [x1, #408]
	orr 	x2, x5, x6
	orr 	x2, x2, x4
	orr 	x2, x2, x7
	neg 	x14, x2
	orr 	x2, x2, x14
	asr 	x2, x2, #63
	ldr 	x5, [x1, #512]
	ldr 	x6, [x1, #520]
	ldr 	x4, [x1, #528]
	ldr 	x7, [x1, #536]
	orr 	x3, x5, x6
	orr 	x3, x3, x4
	orr 	x3, x3, x7
	neg 	x14, x3
	orr 	x3, x3, x14
	asr 	x3, x3, #63
	ldr 	x4, [sp, #40]
	and 	x0, x4, x0
	and 	x0, x0, x2
	and 	x0, x0, x3
	ldr 	x2, [sp]
	ldr 	x14, [x1, #384]
	and 	x14, x14, x0
	str 	x14, [x2]
	ldr 	x14, [x1, #512]
	and 	x14, x14, x0
	str 	x14, [x2, #32]
	ldr 	x14, [x1, #392]
	and 	x14, x14, x0
	str 	x14, [x2, #8]
	ldr 	x14, [x1, #520]
	and 	x14, x14, x0
	str 	x14, [x2, #40]
	ldr 	x14, [x1, #400]
	and 	x14, x14, x0
	str 	x14, [x2, #16]
	ldr 	x14, [x1, #528]
	and 	x14, x14, x0
	str 	x14, [x2, #48]
	ldr 	x14, [x1, #408]
	and 	x14, x14, x0
	str 	x14, [x2, #24]
	ldr 	x14, [x1, #536]
	and 	x14, x14, x0
	str 	x14, [x2, #56]
	movz	x5, #1
	and 	x14, x0, x5
	sub 	x0, x5, x14
	lsl 	x0, x0, #1
	ldr 	x19, [sp, #88]
	ldr 	x20, [sp, #96]
	ldr 	x21, [sp, #104]
	ldr 	x22, [sp, #112]
	ldr 	x23, [sp, #120]
	ldr 	x24, [sp, #128]
	ldr 	x25, [sp, #136]
	ldr 	x26, [sp, #144]
	ldr 	x17, [sp, #152]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #560
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_k1_sign_core_ct$11:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_k1_sign_core_ct$11
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_scalar_mul_base_ct, %function
sfj_arm_k1_scalar_mul_base_ct:
	str 	x30, [sp, #-16]!
	sub 	x17, sp, #144
	and 	x17, x17, #18446744073709551600
	mov 	x16, sp
	mov 	sp, x17
	str 	x19, [sp, #72]
	str 	x20, [sp, #80]
	str 	x21, [sp, #88]
	str 	x22, [sp, #96]
	str 	x23, [sp, #104]
	str 	x24, [sp, #112]
	str 	x25, [sp, #120]
	str 	x26, [sp, #128]
	str 	x16, [sp, #136]
	mov 	x7, x1
	mov 	x1, x3
	str 	x0, [sp]
	str 	x1, [sp, #8]
	sub 	sp, sp, #32
	bl  	.Lk1_comb_mul_hom$1
.Lsfj_arm_k1_scalar_mul_base_ct$6:
	add 	sp, sp, #32
	ldr 	x1, [sp, #8]
	ldr 	x0, [x1, #64]
	ldr 	x2, [x1, #72]
	ldr 	x3, [x1, #80]
	ldr 	x4, [x1, #88]
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x10
	adcs	x8, x3, x10
	adcs	x7, x4, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x0, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x2, x2, x6
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x3, x3, x8
	eor 	x7, x7, x4
	and 	x7, x7, x9
	eor 	x4, x4, x7
	str 	x0, [x1, #64]
	str 	x2, [x1, #72]
	str 	x3, [x1, #80]
	str 	x4, [x1, #88]
	orr 	x0, x0, x2
	orr 	x0, x0, x3
	orr 	x0, x0, x4
	neg 	x14, x0
	orr 	x0, x0, x14
	asr 	x0, x0, #63
	and 	x2, x0, #1
	str 	x2, [sp, #16]
	str 	x0, [sp, #24]
	movz	x14, #64559
	movk	x14, #65535, lsl #16
	movk	x14, #65534, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #32]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	movk	x14, #65535, lsl #32
	movk	x14, #16383, lsl #48
	str 	x14, [sp, #40]
	str 	x14, [sp, #48]
	str 	x14, [sp, #56]
	movz	x14, #255
	str 	x14, [sp, #64]
	add 	x6, sp, #32
	movz	x0, #51919
	movk	x0, #11738, lsl #16
	movk	x0, #63202, lsl #32
	movk	x0, #10183, lsl #48
	add 	x2, x1, #288
	add 	x7, x1, #64
	sub 	sp, sp, #400
	bl  	.Lk1_sg59_inv_mem$1
.Lsfj_arm_k1_scalar_mul_base_ct$5:
	add 	sp, sp, #400
	ldr 	x1, [sp, #8]
	add 	x2, x1, #320
	mov 	x7, x1
	add 	x9, x1, #288
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lsfj_arm_k1_scalar_mul_base_ct$4:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lsfj_arm_k1_scalar_mul_base_ct$3:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #352
	add 	x7, x1, #32
	add 	x9, x1, #288
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lsfj_arm_k1_scalar_mul_base_ct$2:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lsfj_arm_k1_scalar_mul_base_ct$1:
	ldr 	x1, [sp, #8]
	ldr 	x0, [sp]
	ldr 	x2, [sp, #24]
	ldr 	x14, [x1, #320]
	and 	x14, x14, x2
	str 	x14, [x0]
	ldr 	x14, [x1, #352]
	and 	x14, x14, x2
	str 	x14, [x0, #32]
	ldr 	x14, [x1, #328]
	and 	x14, x14, x2
	str 	x14, [x0, #8]
	ldr 	x14, [x1, #360]
	and 	x14, x14, x2
	str 	x14, [x0, #40]
	ldr 	x14, [x1, #336]
	and 	x14, x14, x2
	str 	x14, [x0, #16]
	ldr 	x14, [x1, #368]
	and 	x14, x14, x2
	str 	x14, [x0, #48]
	ldr 	x14, [x1, #344]
	and 	x14, x14, x2
	str 	x14, [x0, #24]
	ldr 	x14, [x1, #376]
	and 	x14, x14, x2
	str 	x14, [x0, #56]
	ldr 	x0, [sp, #16]
	ldr 	x19, [sp, #72]
	ldr 	x20, [sp, #80]
	ldr 	x21, [sp, #88]
	ldr 	x22, [sp, #96]
	ldr 	x23, [sp, #104]
	ldr 	x24, [sp, #112]
	ldr 	x25, [sp, #120]
	ldr 	x26, [sp, #128]
	ldr 	x17, [sp, #136]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #544
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_k1_scalar_mul_base_ct$7:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_k1_scalar_mul_base_ct$7
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
.Lk1_comb_mul_hom$1:
	str 	x30, [sp]
	str 	x1, [sp, #8]
	str 	x2, [sp, #16]
	bl  	.Lk1_recode_264_ws$1
.Lk1_comb_mul_hom$14:
	ldr 	x1, [sp, #8]
	ldr 	x16, [sp, #16]
	movz	x0, #65535
	movk	x0, #65535, lsl #16
	ldr 	x2, [x1, #1152]
	and 	x2, x2, x0
	lsr 	x2, x2, #3
	movz	x5, #1
	and 	x0, x2, x5
	lsr 	x14, x2, #3
	and 	x14, x14, #2
	orr 	x0, x0, x14
	lsr 	x14, x2, #6
	and 	x14, x14, #4
	orr 	x0, x0, x14
	lsr 	x14, x2, #9
	and 	x14, x14, #8
	orr 	x0, x0, x14
	lsr 	x14, x2, #12
	and 	x14, x14, #16
	orr 	x0, x0, x14
	lsr 	x2, x2, #20
	and 	x2, x2, x5
	sub 	x14, x5, x2
	neg 	x2, x14
	eor 	x3, x0, x2
	and 	x3, x3, #31
	mov 	x4, x1
	add 	x5, x1, #32
	bl  	.Lk1_comb_select_row32$1
.Lk1_comb_mul_hom$13:
	ldr 	x1, [sp, #8]
	movz	x5, #1
	movz	x0, #0
	str 	x5, [x1, #64]
	str 	x0, [x1, #72]
	str 	x0, [x1, #80]
	str 	x0, [x1, #88]
	movz	x0, #1
	b   	.Lk1_comb_mul_hom$9
.Lk1_comb_mul_hom$10:
	ldr 	x1, [sp, #8]
	ldr 	x4, [sp, #16]
	lsr 	x3, x0, #1
	lsl 	x3, x3, #3
	add 	x3, x3, #1152
	add 	x3, x1, x3
	ldr 	x2, [x3]
	and 	x3, x0, #1
	lsl 	x3, x3, #5
	lsr 	x2, x2, x3
	movz	x3, #65535
	movk	x3, #65535, lsl #16
	and 	x2, x2, x3
	lsr 	x2, x2, #3
	movz	x5, #1
	and 	x3, x2, x5
	lsr 	x14, x2, #3
	and 	x14, x14, #2
	orr 	x3, x3, x14
	lsr 	x14, x2, #6
	and 	x14, x14, #4
	orr 	x3, x3, x14
	lsr 	x14, x2, #9
	and 	x14, x14, #8
	orr 	x3, x3, x14
	lsr 	x14, x2, #12
	and 	x14, x14, #16
	orr 	x3, x3, x14
	lsr 	x2, x2, #20
	and 	x2, x2, x5
	sub 	x14, x5, x2
	neg 	x2, x14
	eor 	x3, x3, x2
	and 	x3, x3, #31
	lsl 	x16, x0, #11
	add 	x16, x4, x16
	add 	x4, x1, #192
	add 	x5, x1, #224
	bl  	.Lk1_comb_select_row32$1
.Lk1_comb_mul_hom$12:
	ldr 	x26, [sp, #8]
	sub 	sp, sp, #16
	bl  	.Lk1_rcb_add_mixed$1
.Lk1_comb_mul_hom$11:
	add 	sp, sp, #16
	add 	x0, x0, #1
.Lk1_comb_mul_hom$9:
	cmp 	x0, #11
	b.cc	.Lk1_comb_mul_hom$10
	movz	x0, #2
	b   	.Lk1_comb_mul_hom$2
.Lk1_comb_mul_hom$3:
	ldr 	x1, [sp, #8]
	sub 	sp, sp, #16
	bl  	.Lk1_rcb_dbl$1
.Lk1_comb_mul_hom$8:
	add 	sp, sp, #16
	movz	x1, #0
	b   	.Lk1_comb_mul_hom$4
.Lk1_comb_mul_hom$5:
	ldr 	x5, [sp, #8]
	ldr 	x4, [sp, #16]
	lsr 	x3, x1, #1
	lsl 	x3, x3, #3
	add 	x3, x3, #1152
	add 	x3, x5, x3
	ldr 	x2, [x3]
	and 	x3, x1, #1
	lsl 	x3, x3, #5
	lsr 	x2, x2, x3
	movz	x3, #65535
	movk	x3, #65535, lsl #16
	and 	x2, x2, x3
	lsr 	x2, x2, x0
	movz	x3, #1
	and 	x6, x2, x3
	lsr 	x14, x2, #3
	and 	x14, x14, #2
	orr 	x6, x6, x14
	lsr 	x14, x2, #6
	and 	x14, x14, #4
	orr 	x6, x6, x14
	lsr 	x14, x2, #9
	and 	x14, x14, #8
	orr 	x6, x6, x14
	lsr 	x14, x2, #12
	and 	x14, x14, #16
	orr 	x6, x6, x14
	lsr 	x2, x2, #20
	and 	x2, x2, x3
	sub 	x14, x3, x2
	neg 	x2, x14
	eor 	x3, x6, x2
	and 	x3, x3, #31
	lsl 	x16, x1, #11
	add 	x16, x4, x16
	add 	x4, x5, #192
	add 	x5, x5, #224
	bl  	.Lk1_comb_select_row32$1
.Lk1_comb_mul_hom$7:
	ldr 	x26, [sp, #8]
	sub 	sp, sp, #16
	bl  	.Lk1_rcb_add_mixed$1
.Lk1_comb_mul_hom$6:
	add 	sp, sp, #16
	add 	x1, x1, #1
.Lk1_comb_mul_hom$4:
	cmp 	x1, #11
	b.cc	.Lk1_comb_mul_hom$5
	sub 	x0, x0, #1
.Lk1_comb_mul_hom$2:
	cmp 	x0, #3
	b.cc	.Lk1_comb_mul_hom$3
	ldr 	x30, [sp]
	ret
.Lk1_comb_select_row32$1:
	movz	x6, #0
	movz	x7, #0
	movz	x8, #0
	movz	x9, #0
	movz	x10, #0
	movz	x11, #0
	movz	x12, #0
	movz	x13, #0
	movz	x14, #0
	b   	.Lk1_comb_select_row32$2
.Lk1_comb_select_row32$3:
	eor 	x15, x14, x3
	neg 	x17, x15
	orr 	x15, x15, x17
	asr 	x15, x15, #63
	mvn 	x15, x15
	ldr 	x17, [x16]
	and 	x17, x17, x15
	orr 	x6, x6, x17
	ldr 	x17, [x16, #8]
	and 	x17, x17, x15
	orr 	x7, x7, x17
	ldr 	x17, [x16, #16]
	and 	x17, x17, x15
	orr 	x8, x8, x17
	ldr 	x17, [x16, #24]
	and 	x17, x17, x15
	orr 	x9, x9, x17
	ldr 	x17, [x16, #32]
	and 	x17, x17, x15
	orr 	x10, x10, x17
	ldr 	x17, [x16, #40]
	and 	x17, x17, x15
	orr 	x11, x11, x17
	ldr 	x17, [x16, #48]
	and 	x17, x17, x15
	orr 	x12, x12, x17
	ldr 	x17, [x16, #56]
	and 	x17, x17, x15
	orr 	x13, x13, x17
	add 	x16, x16, #64
	add 	x14, x14, #1
.Lk1_comb_select_row32$2:
	cmp 	x14, #32
	b.cc	.Lk1_comb_select_row32$3
	str 	x6, [x4]
	str 	x7, [x4, #8]
	str 	x8, [x4, #16]
	str 	x9, [x4, #24]
	movz	x3, #64559
	movk	x3, #65535, lsl #16
	movk	x3, #65534, lsl #32
	movk	x3, #65535, lsl #48
	movn	x4, #0
	movz	x6, #1
	movn	x7, #0
	mvn 	x8, x10
	mvn 	x9, x11
	mvn 	x14, x12
	mvn 	x15, x13
	adds	x6, x7, x6
	adcs	x8, x3, x8
	adcs	x9, x4, x9
	adcs	x14, x4, x14
	adc 	x15, x4, x15
	eor 	x17, x10, x8
	and 	x17, x17, x2
	eor 	x10, x10, x17
	eor 	x17, x11, x9
	and 	x17, x17, x2
	eor 	x11, x11, x17
	eor 	x14, x12, x14
	and 	x14, x14, x2
	eor 	x12, x12, x14
	eor 	x14, x13, x15
	and 	x14, x14, x2
	eor 	x13, x13, x14
	str 	x10, [x5]
	str 	x11, [x5, #8]
	str 	x12, [x5, #16]
	str 	x13, [x5, #24]
	ret
.Lk1_recode_264_ws$1:
	ldr 	x0, [x7]
	ldr 	x2, [x7, #8]
	ldr 	x3, [x7, #16]
	ldr 	x4, [x7, #24]
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x0, x5
	adcs	x6, x2, x6
	adcs	x8, x3, x7
	adcs	x7, x4, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x0
	and 	x5, x5, x9
	eor 	x0, x0, x5
	eor 	x6, x6, x2
	and 	x6, x6, x9
	eor 	x2, x2, x6
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x3, x3, x8
	eor 	x7, x7, x4
	and 	x7, x7, x9
	eor 	x4, x4, x7
	movz	x5, #1
	movz	x10, #0
	and 	x6, x0, x5
	sub 	x6, x5, x6
	neg 	x5, x6
	movz	x6, #16705
	movk	x6, #53302, lsl #16
	movk	x6, #24204, lsl #32
	movk	x6, #49106, lsl #48
	and 	x6, x6, x5
	movz	x7, #41019
	movk	x7, #44872, lsl #16
	movk	x7, #56550, lsl #32
	movk	x7, #47790, lsl #48
	and 	x7, x7, x5
	movn	x8, #1
	and 	x8, x8, x5
	movn	x9, #0
	and 	x9, x9, x5
	adds	x0, x0, x6
	adcs	x2, x2, x7
	adcs	x3, x3, x8
	adcs	x4, x4, x9
	adc 	x5, x10, x10
	lsr 	x0, x0, #1
	lsl 	x6, x2, #63
	orr 	x6, x0, x6
	lsr 	x0, x2, #1
	lsl 	x2, x3, #63
	orr 	x7, x0, x2
	lsr 	x0, x3, #1
	lsl 	x2, x4, #63
	orr 	x0, x0, x2
	lsr 	x2, x4, #1
	lsl 	x3, x5, #63
	orr 	x2, x2, x3
	movz	x3, #128
	movz	x4, #65535
	movk	x4, #255, lsl #16
	and 	x5, x6, x4
	lsr 	x8, x6, #24
	and 	x8, x8, x4
	lsl 	x8, x8, #32
	orr 	x5, x5, x8
	str 	x5, [x1, #1152]
	lsr 	x5, x6, #48
	lsl 	x8, x7, #16
	orr 	x5, x5, x8
	and 	x5, x5, x4
	lsr 	x8, x7, #8
	and 	x8, x8, x4
	lsl 	x8, x8, #32
	orr 	x5, x5, x8
	str 	x5, [x1, #1160]
	lsr 	x5, x7, #32
	and 	x5, x5, x4
	lsr 	x6, x7, #56
	lsl 	x8, x0, #8
	orr 	x8, x6, x8
	and 	x8, x8, x4
	lsl 	x8, x8, #32
	orr 	x5, x5, x8
	str 	x5, [x1, #1168]
	lsr 	x5, x0, #16
	and 	x5, x5, x4
	lsr 	x8, x0, #40
	and 	x8, x8, x4
	lsl 	x8, x8, #32
	orr 	x5, x5, x8
	str 	x5, [x1, #1176]
	and 	x5, x2, x4
	lsr 	x8, x2, #24
	and 	x8, x8, x4
	lsl 	x8, x8, #32
	orr 	x5, x5, x8
	str 	x5, [x1, #1184]
	lsr 	x2, x2, #48
	lsl 	x8, x3, #16
	orr 	x5, x2, x8
	and 	x5, x5, x4
	str 	x5, [x1, #1192]
	ret
.Lk1_rcb_add_mixed$1:
	str 	x30, [sp]
	str 	x26, [sp, #8]
	add 	x2, x26, #608
	mov 	x7, x26
	add 	x9, x26, #192
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$37:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$36:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #640
	add 	x7, x26, #32
	add 	x9, x26, #224
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$35:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$34:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #704
	add 	x7, x3, #192
	add 	x9, x3, #224
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$33:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #736
	mov 	x7, x3
	add 	x9, x3, #32
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$32:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #704
	add 	x7, x26, #704
	add 	x9, x26, #736
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$31:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$30:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #736
	add 	x7, x3, #608
	add 	x9, x3, #640
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$29:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #704
	add 	x7, x3, #704
	add 	x9, x3, #736
	bl  	.Lk1_fp_sub_mem$1
.Lk1_rcb_add_mixed$28:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #736
	add 	x7, x26, #224
	add 	x9, x26, #64
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$27:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$26:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #736
	add 	x7, x3, #736
	add 	x9, x3, #32
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$25:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #800
	add 	x7, x26, #192
	add 	x9, x26, #64
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$24:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$23:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #800
	add 	x7, x3, #800
	mov 	x9, x3
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$22:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #608
	add 	x14, x3, #608
	movz	x3, #3
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_add_mixed$21:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #672
	add 	x14, x3, #64
	movz	x3, #21
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_add_mixed$20:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #832
	add 	x7, x3, #640
	add 	x9, x3, #672
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$19:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #640
	add 	x7, x3, #640
	add 	x9, x3, #672
	bl  	.Lk1_fp_sub_mem$1
.Lk1_rcb_add_mixed$18:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #800
	add 	x14, x3, #800
	movz	x3, #21
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_add_mixed$17:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #768
	add 	x7, x26, #736
	add 	x9, x26, #800
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$16:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$15:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #672
	add 	x7, x26, #704
	add 	x9, x26, #640
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$14:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$13:
	ldr 	x3, [sp, #8]
	mov 	x2, x3
	add 	x7, x3, #672
	add 	x9, x3, #768
	bl  	.Lk1_fp_sub_mem$1
.Lk1_rcb_add_mixed$12:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #800
	add 	x7, x26, #800
	add 	x9, x26, #608
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$11:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$10:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #640
	add 	x7, x26, #640
	add 	x9, x26, #832
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$9:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$8:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #32
	add 	x7, x3, #640
	add 	x9, x3, #800
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$7:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #608
	add 	x7, x26, #608
	add 	x9, x26, #704
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$6:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$5:
	ldr 	x26, [sp, #8]
	add 	x2, x26, #832
	add 	x7, x26, #832
	add 	x9, x26, #736
	add 	x3, x26, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_add_mixed$4:
	add 	sp, sp, #288
	add 	x3, x26, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_add_mixed$3:
	ldr 	x3, [sp, #8]
	add 	x2, x3, #64
	add 	x7, x3, #832
	add 	x9, x3, #608
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_add_mixed$2:
	ldr 	x30, [sp]
	ret
.Lk1_rcb_dbl$1:
	str 	x30, [sp]
	str 	x1, [sp, #8]
	add 	x2, x1, #608
	add 	x7, x1, #32
	add 	x9, x1, #32
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$24:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$23:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #832
	add 	x14, x1, #608
	movz	x3, #8
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_dbl$22:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #640
	add 	x7, x1, #32
	add 	x9, x1, #64
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$21:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$20:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #672
	add 	x7, x1, #64
	add 	x9, x1, #64
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$19:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$18:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #672
	add 	x14, x1, #672
	movz	x3, #21
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_dbl$17:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #768
	add 	x7, x1, #672
	add 	x9, x1, #832
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$16:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$15:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #800
	add 	x7, x1, #608
	add 	x9, x1, #672
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_dbl$14:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #832
	add 	x7, x1, #640
	add 	x9, x1, #832
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$13:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$12:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #672
	add 	x14, x1, #672
	movz	x3, #3
	bl  	.Lk1_fp_mul_small_mem$1
.Lk1_rcb_dbl$11:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #608
	add 	x7, x1, #608
	add 	x9, x1, #672
	bl  	.Lk1_fp_sub_mem$1
.Lk1_rcb_dbl$10:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #800
	add 	x7, x1, #608
	add 	x9, x1, #800
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$9:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$8:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #800
	add 	x7, x1, #768
	add 	x9, x1, #800
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_dbl$7:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #640
	mov 	x7, x1
	add 	x9, x1, #32
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$6:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$5:
	ldr 	x1, [sp, #8]
	add 	x2, x1, #768
	add 	x7, x1, #608
	add 	x9, x1, #640
	add 	x3, x1, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lk1_rcb_dbl$4:
	add 	sp, sp, #288
	add 	x3, x1, #544
	bl  	.Lk1_fp_reduce512_mem$1
.Lk1_rcb_dbl$3:
	ldr 	x1, [sp, #8]
	mov 	x2, x1
	add 	x7, x1, #768
	add 	x9, x1, #768
	bl  	.Lk1_fp_add_mem$1
.Lk1_rcb_dbl$2:
	ldr 	x1, [sp, #8]
	ldr 	x14, [x1, #800]
	str 	x14, [x1, #32]
	ldr 	x14, [x1, #832]
	str 	x14, [x1, #64]
	ldr 	x14, [x1, #808]
	str 	x14, [x1, #40]
	ldr 	x14, [x1, #840]
	str 	x14, [x1, #72]
	ldr 	x14, [x1, #816]
	str 	x14, [x1, #48]
	ldr 	x14, [x1, #848]
	str 	x14, [x1, #80]
	ldr 	x14, [x1, #824]
	str 	x14, [x1, #56]
	ldr 	x14, [x1, #856]
	str 	x14, [x1, #88]
	ldr 	x30, [sp]
	ret
.Lk1_sg59_inv_mem$1:
	str 	x30, [sp]
	str 	x2, [sp, #8]
	str 	x1, [sp, #16]
	str 	x0, [sp, #24]
	ldr 	x14, [x6]
	str 	x14, [sp, #80]
	str 	x14, [sp, #40]
	ldr 	x14, [x6, #8]
	str 	x14, [sp, #88]
	str 	x14, [sp, #48]
	ldr 	x14, [x6, #16]
	str 	x14, [sp, #96]
	str 	x14, [sp, #56]
	ldr 	x14, [x6, #24]
	str 	x14, [sp, #104]
	str 	x14, [sp, #64]
	ldr 	x14, [x6, #32]
	str 	x14, [sp, #112]
	str 	x14, [sp, #72]
	ldr 	x0, [x7]
	ldr 	x1, [x7, #8]
	ldr 	x2, [x7, #16]
	ldr 	x3, [x7, #24]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	and 	x14, x0, x5
	str 	x14, [sp, #120]
	lsr 	x14, x0, #62
	lsl 	x8, x1, #2
	orr 	x14, x14, x8
	and 	x14, x14, x5
	str 	x14, [sp, #128]
	lsr 	x14, x1, #60
	lsl 	x8, x2, #4
	orr 	x14, x14, x8
	and 	x14, x14, x5
	str 	x14, [sp, #136]
	lsr 	x14, x2, #58
	lsl 	x8, x3, #6
	orr 	x14, x14, x8
	and 	x14, x14, x5
	str 	x14, [sp, #144]
	lsr 	x14, x3, #56
	str 	x14, [sp, #152]
	movz	x0, #0
	str 	x0, [sp, #200]
	str 	x0, [sp, #160]
	str 	x0, [sp, #208]
	str 	x0, [sp, #168]
	str 	x0, [sp, #216]
	str 	x0, [sp, #176]
	str 	x0, [sp, #224]
	str 	x0, [sp, #184]
	str 	x0, [sp, #232]
	str 	x0, [sp, #192]
	movz	x14, #1
	str 	x14, [sp, #160]
	movn	x9, #0
	movz	x0, #0
	b   	.Lk1_sg59_inv_mem$5
.Lk1_sg59_inv_mem$6:
	ldr 	x6, [sp, #40]
	ldr 	x11, [sp, #120]
	ldr 	x1, [sp, #16]
	add 	x1, x1, #1088
	bl  	.Lk1_sg59_divsteps$1
.Lk1_sg59_inv_mem$11:
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1088
	ldr 	x1, [x3]
	ldr 	x2, [x3, #8]
	ldr 	x4, [x3, #16]
	ldr 	x3, [x3, #24]
	ldr 	x5, [sp, #232]
	asr 	x5, x5, #63
	ldr 	x14, [sp, #192]
	asr 	x6, x14, #63
	ldr 	x7, [sp, #200]
	ldr 	x14, [sp, #160]
	ldr 	x8, [sp, #24]
	movz	x10, #65535
	movk	x10, #65535, lsl #16
	movk	x10, #65535, lsl #32
	movk	x10, #16383, lsl #48
	and 	x11, x1, x5
	and 	x12, x2, x6
	add 	x12, x12, x11
	and 	x11, x4, x5
	and 	x5, x3, x6
	add 	x5, x5, x11
	mul 	x6, x1, x7
	mul 	x11, x2, x14
	add 	x6, x6, x11
	mul 	x6, x6, x8
	add 	x6, x6, x12
	and 	x6, x6, x10
	mul 	x4, x4, x7
	mul 	x11, x3, x14
	add 	x4, x4, x11
	mul 	x4, x4, x8
	add 	x4, x4, x5
	and 	x4, x4, x10
	sub 	x3, x12, x6
	sub 	x4, x5, x4
	str 	x4, [sp, #32]
	add 	x4, sp, #200
	add 	x5, sp, #160
	add 	x6, sp, #80
	add 	x7, sp, #360
	bl  	.Lk1_sg62_de_step_mod$1
.Lk1_sg59_inv_mem$10:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #320
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1088
	ldr 	x3, [x4]
	ldr 	x4, [x4, #8]
	bl  	.Lk1_sg62_fg_step$1
.Lk1_sg59_inv_mem$9:
	add 	x4, sp, #200
	add 	x5, sp, #160
	add 	x6, sp, #80
	add 	x7, sp, #280
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1088
	ldr 	x1, [x3, #16]
	ldr 	x2, [x3, #24]
	ldr 	x3, [sp, #32]
	bl  	.Lk1_sg62_de_step_mod$1
.Lk1_sg59_inv_mem$8:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #240
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1088
	ldr 	x3, [x4, #16]
	ldr 	x4, [x4, #24]
	bl  	.Lk1_sg62_fg_step$1
.Lk1_sg59_inv_mem$7:
	ldr 	x14, [sp, #360]
	str 	x14, [sp, #200]
	ldr 	x14, [sp, #280]
	str 	x14, [sp, #160]
	ldr 	x14, [sp, #320]
	str 	x14, [sp, #40]
	ldr 	x14, [sp, #240]
	str 	x14, [sp, #120]
	ldr 	x14, [sp, #368]
	str 	x14, [sp, #208]
	ldr 	x14, [sp, #288]
	str 	x14, [sp, #168]
	ldr 	x14, [sp, #328]
	str 	x14, [sp, #48]
	ldr 	x14, [sp, #248]
	str 	x14, [sp, #128]
	ldr 	x14, [sp, #376]
	str 	x14, [sp, #216]
	ldr 	x14, [sp, #296]
	str 	x14, [sp, #176]
	ldr 	x14, [sp, #336]
	str 	x14, [sp, #56]
	ldr 	x14, [sp, #256]
	str 	x14, [sp, #136]
	ldr 	x14, [sp, #384]
	str 	x14, [sp, #224]
	ldr 	x14, [sp, #304]
	str 	x14, [sp, #184]
	ldr 	x14, [sp, #344]
	str 	x14, [sp, #64]
	ldr 	x14, [sp, #264]
	str 	x14, [sp, #144]
	ldr 	x14, [sp, #392]
	str 	x14, [sp, #232]
	ldr 	x14, [sp, #312]
	str 	x14, [sp, #192]
	ldr 	x14, [sp, #352]
	str 	x14, [sp, #72]
	ldr 	x14, [sp, #272]
	str 	x14, [sp, #152]
	add 	x0, x0, #1
.Lk1_sg59_inv_mem$5:
	cmp 	x0, #9
	b.cc	.Lk1_sg59_inv_mem$6
	ldr 	x6, [sp, #40]
	ldr 	x11, [sp, #120]
	ldr 	x1, [sp, #16]
	add 	x1, x1, #1088
	bl  	.Lk1_sg59_divsteps$1
.Lk1_sg59_inv_mem$4:
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1088
	ldr 	x1, [x3]
	ldr 	x2, [x3, #8]
	ldr 	x0, [sp, #232]
	asr 	x5, x0, #63
	ldr 	x14, [sp, #192]
	asr 	x6, x14, #63
	ldr 	x3, [sp, #200]
	ldr 	x14, [sp, #160]
	ldr 	x0, [sp, #24]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movk	x8, #65535, lsl #32
	movk	x8, #16383, lsl #48
	and 	x9, x1, x5
	and 	x12, x2, x6
	add 	x12, x12, x9
	mul 	x6, x1, x3
	mul 	x9, x2, x14
	add 	x6, x6, x9
	mul 	x6, x6, x0
	add 	x6, x6, x12
	and 	x6, x6, x8
	sub 	x3, x12, x6
	add 	x4, sp, #200
	add 	x5, sp, #160
	add 	x6, sp, #80
	add 	x7, sp, #360
	bl  	.Lk1_sg62_de_step_mod$1
.Lk1_sg59_inv_mem$3:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #320
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1088
	ldr 	x3, [x4]
	ldr 	x4, [x4, #8]
	bl  	.Lk1_sg62_fg_step$1
.Lk1_sg59_inv_mem$2:
	ldr 	x3, [sp, #360]
	ldr 	x4, [sp, #368]
	ldr 	x6, [sp, #376]
	ldr 	x7, [sp, #384]
	ldr 	x0, [sp, #392]
	ldr 	x1, [sp, #352]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	asr 	x2, x0, #63
	ldr 	x8, [sp, #80]
	and 	x14, x8, x2
	add 	x8, x3, x14
	and 	x3, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #88]
	and 	x14, x9, x2
	add 	x8, x8, x4
	add 	x8, x8, x14
	and 	x4, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #96]
	and 	x14, x9, x2
	add 	x8, x8, x6
	add 	x8, x8, x14
	and 	x6, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #104]
	and 	x14, x9, x2
	add 	x8, x8, x7
	add 	x8, x8, x14
	and 	x7, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #112]
	and 	x14, x9, x2
	add 	x0, x0, x8
	add 	x0, x0, x14
	asr 	x1, x1, #63
	neg 	x8, x3
	and 	x2, x8, x5
	asr 	x8, x8, #63
	sub 	x8, x8, x4
	and 	x9, x8, x5
	asr 	x8, x8, #63
	sub 	x8, x8, x6
	and 	x10, x8, x5
	asr 	x8, x8, #63
	sub 	x8, x8, x7
	and 	x11, x8, x5
	asr 	x8, x8, #63
	sub 	x8, x8, x0
	eor 	x14, x3, x2
	and 	x14, x14, x1
	eor 	x3, x3, x14
	eor 	x14, x4, x9
	and 	x14, x14, x1
	eor 	x4, x4, x14
	eor 	x14, x6, x10
	and 	x14, x14, x1
	eor 	x6, x6, x14
	eor 	x14, x7, x11
	and 	x14, x14, x1
	eor 	x7, x7, x14
	eor 	x14, x0, x8
	and 	x14, x14, x1
	eor 	x0, x0, x14
	asr 	x2, x0, #63
	ldr 	x8, [sp, #80]
	and 	x14, x8, x2
	add 	x8, x3, x14
	and 	x3, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #88]
	and 	x14, x9, x2
	add 	x8, x8, x4
	add 	x8, x8, x14
	and 	x4, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #96]
	and 	x14, x9, x2
	add 	x8, x8, x6
	add 	x8, x8, x14
	and 	x6, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #104]
	and 	x14, x9, x2
	add 	x8, x8, x7
	add 	x8, x8, x14
	and 	x7, x8, x5
	lsr 	x8, x8, #62
	ldr 	x9, [sp, #112]
	and 	x14, x9, x2
	add 	x0, x0, x8
	add 	x0, x0, x14
	lsl 	x14, x4, #62
	orr 	x1, x3, x14
	lsr 	x2, x4, #2
	lsl 	x14, x6, #60
	orr 	x2, x2, x14
	lsr 	x8, x6, #4
	lsl 	x14, x7, #58
	orr 	x8, x8, x14
	lsr 	x3, x7, #6
	lsl 	x14, x0, #56
	orr 	x3, x3, x14
	ldr 	x7, [sp, #8]
	str 	x1, [x7]
	str 	x2, [x7, #8]
	str 	x8, [x7, #16]
	str 	x3, [x7, #24]
	ldr 	x30, [sp]
	ret
.Lk1_sg62_fg_step$1:
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	ldr 	x6, [x1]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	and 	x10, x3, x8
	lsr 	x11, x3, #32
	and 	x12, x6, x8
	lsr 	x13, x6, #32
	mul 	x14, x10, x12
	mul 	x10, x10, x13
	mul 	x15, x11, x12
	mul 	x16, x11, x13
	lsr 	x11, x14, #32
	and 	x12, x10, x8
	add 	x11, x11, x12
	and 	x12, x15, x8
	add 	x11, x11, x12
	and 	x8, x14, x8
	lsl 	x12, x11, #32
	orr 	x8, x8, x12
	lsr 	x11, x11, #32
	lsr 	x10, x10, #32
	add 	x10, x11, x10
	lsr 	x11, x15, #32
	add 	x10, x10, x11
	add 	x10, x10, x16
	asr 	x11, x3, #63
	and 	x6, x6, x11
	sub 	x6, x10, x6
	ldr 	x10, [x2]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x8, x8, x11
	adc 	x6, x6, x10
	lsr 	x8, x8, #62
	lsl 	x14, x6, #2
	orr 	x8, x8, x14
	asr 	x6, x6, #62
	ldr 	x10, [x1, #8]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x8, x8, x11
	adc 	x6, x6, x10
	ldr 	x10, [x2, #8]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x8, x8, x11
	adc 	x10, x6, x10
	and 	x6, x8, x5
	str 	x6, [x7]
	lsr 	x6, x8, #62
	lsl 	x14, x10, #2
	orr 	x6, x6, x14
	asr 	x8, x10, #62
	ldr 	x10, [x1, #16]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x6, x6, x11
	adc 	x8, x8, x10
	ldr 	x10, [x2, #16]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x6, x6, x11
	adc 	x8, x8, x10
	and 	x10, x6, x5
	str 	x10, [x7, #8]
	lsr 	x6, x6, #62
	lsl 	x14, x8, #2
	orr 	x6, x6, x14
	asr 	x8, x8, #62
	ldr 	x10, [x1, #24]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x6, x6, x11
	adc 	x8, x8, x10
	ldr 	x10, [x2, #24]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	adds	x6, x6, x11
	adc 	x8, x8, x10
	and 	x10, x6, x5
	str 	x10, [x7, #16]
	lsr 	x6, x6, #62
	lsl 	x14, x8, #2
	orr 	x6, x6, x14
	asr 	x8, x8, #62
	ldr 	x1, [x1, #32]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x10, x3, x11
	lsr 	x13, x3, #32
	and 	x12, x1, x11
	lsr 	x15, x1, #32
	mul 	x14, x10, x12
	mul 	x10, x10, x15
	mul 	x12, x13, x12
	mul 	x15, x13, x15
	lsr 	x13, x14, #32
	and 	x17, x10, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x14, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x10, x10, #32
	add 	x10, x13, x10
	lsr 	x12, x12, #32
	add 	x10, x10, x12
	add 	x10, x10, x15
	asr 	x12, x3, #63
	asr 	x13, x1, #63
	and 	x1, x1, x12
	sub 	x10, x10, x1
	and 	x1, x3, x13
	sub 	x10, x10, x1
	adds	x6, x6, x11
	adc 	x8, x8, x10
	ldr 	x1, [x2, #32]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x10, x4, x11
	lsr 	x13, x4, #32
	and 	x12, x1, x11
	lsr 	x15, x1, #32
	mul 	x3, x10, x12
	mul 	x2, x10, x15
	mul 	x12, x13, x12
	mul 	x15, x13, x15
	lsr 	x10, x3, #32
	and 	x17, x2, x11
	add 	x13, x10, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x10, x3, x11
	lsl 	x3, x13, #32
	orr 	x11, x10, x3
	lsr 	x10, x13, #32
	lsr 	x13, x2, #32
	add 	x10, x10, x13
	lsr 	x12, x12, #32
	add 	x10, x10, x12
	add 	x10, x10, x15
	asr 	x12, x4, #63
	asr 	x13, x1, #63
	and 	x1, x1, x12
	sub 	x10, x10, x1
	and 	x1, x4, x13
	sub 	x10, x10, x1
	adds	x6, x6, x11
	adc 	x8, x8, x10
	and 	x10, x6, x5
	str 	x10, [x7, #24]
	lsr 	x6, x6, #62
	lsl 	x14, x8, #2
	orr 	x6, x6, x14
	str 	x6, [x7, #32]
	ret
.Lk1_sg62_de_step_mod$1:
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movk	x8, #65535, lsl #32
	movk	x8, #16383, lsl #48
	ldr 	x10, [x4]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x1, x11
	lsr 	x13, x1, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x1, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	ldr 	x12, [x5]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x2, x16
	lsr 	x15, x2, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x2, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x6]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x3, x16
	lsr 	x15, x3, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x3, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	lsr 	x11, x11, #62
	lsl 	x14, x10, #2
	orr 	x11, x11, x14
	asr 	x10, x10, #62
	ldr 	x12, [x4, #8]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x1, x16
	lsr 	x15, x1, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x1, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x5, #8]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x2, x16
	lsr 	x15, x2, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x2, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x6, #8]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x3, x16
	lsr 	x15, x3, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x3, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	and 	x12, x11, x8
	str 	x12, [x7]
	lsr 	x11, x11, #62
	lsl 	x14, x10, #2
	orr 	x11, x11, x14
	asr 	x10, x10, #62
	ldr 	x12, [x4, #16]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x1, x16
	lsr 	x15, x1, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x1, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x5, #16]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x2, x16
	lsr 	x15, x2, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x2, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x6, #16]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x3, x16
	lsr 	x15, x3, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x3, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	and 	x12, x11, x8
	str 	x12, [x7, #8]
	lsr 	x11, x11, #62
	lsl 	x14, x10, #2
	orr 	x11, x11, x14
	asr 	x10, x10, #62
	ldr 	x12, [x4, #24]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x1, x16
	lsr 	x15, x1, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x1, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x5, #24]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x2, x16
	lsr 	x15, x2, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x2, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x12, [x6, #24]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x3, x16
	lsr 	x15, x3, #32
	and 	x14, x12, x16
	lsr 	x17, x12, #32
	mul 	x19, x13, x14
	mul 	x13, x13, x17
	mul 	x14, x15, x14
	mul 	x15, x15, x17
	lsr 	x17, x19, #32
	and 	x20, x13, x16
	add 	x17, x17, x20
	and 	x20, x14, x16
	add 	x17, x17, x20
	and 	x16, x19, x16
	lsl 	x20, x17, #32
	orr 	x16, x16, x20
	lsr 	x17, x17, #32
	lsr 	x13, x13, #32
	add 	x13, x17, x13
	lsr 	x17, x14, #32
	add 	x13, x13, x17
	add 	x13, x13, x15
	asr 	x14, x3, #63
	and 	x12, x12, x14
	sub 	x12, x13, x12
	adds	x11, x11, x16
	adc 	x10, x10, x12
	and 	x12, x11, x8
	str 	x12, [x7, #16]
	lsr 	x11, x11, #62
	lsl 	x14, x10, #2
	orr 	x11, x11, x14
	asr 	x10, x10, #62
	ldr 	x4, [x4, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x1, x16
	lsr 	x13, x1, #32
	and 	x14, x4, x16
	lsr 	x15, x4, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x17, #32
	and 	x20, x12, x16
	add 	x13, x13, x20
	and 	x20, x14, x16
	add 	x13, x13, x20
	and 	x16, x17, x16
	lsl 	x17, x13, #32
	orr 	x16, x16, x17
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	asr 	x12, x1, #63
	asr 	x14, x4, #63
	and 	x12, x4, x12
	sub 	x13, x13, x12
	and 	x1, x1, x14
	sub 	x12, x13, x1
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x1, [x5, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x2, x16
	lsr 	x13, x2, #32
	and 	x14, x1, x16
	lsr 	x15, x1, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x5, x17, #32
	and 	x4, x12, x16
	add 	x13, x5, x4
	and 	x4, x14, x16
	add 	x13, x13, x4
	and 	x5, x17, x16
	lsl 	x4, x13, #32
	orr 	x16, x5, x4
	lsr 	x13, x13, #32
	lsr 	x5, x12, #32
	add 	x13, x13, x5
	lsr 	x5, x14, #32
	add 	x13, x13, x5
	add 	x13, x13, x15
	asr 	x12, x2, #63
	asr 	x14, x1, #63
	and 	x1, x1, x12
	sub 	x13, x13, x1
	and 	x1, x2, x14
	sub 	x12, x13, x1
	adds	x11, x11, x16
	adc 	x10, x10, x12
	ldr 	x1, [x6, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x3, x16
	lsr 	x6, x3, #32
	and 	x14, x1, x16
	lsr 	x13, x1, #32
	mul 	x17, x12, x14
	mul 	x2, x12, x13
	mul 	x12, x6, x14
	mul 	x15, x6, x13
	lsr 	x5, x17, #32
	and 	x4, x2, x16
	add 	x13, x5, x4
	and 	x4, x12, x16
	add 	x13, x13, x4
	and 	x5, x17, x16
	lsl 	x4, x13, #32
	orr 	x16, x5, x4
	lsr 	x6, x13, #32
	lsr 	x5, x2, #32
	add 	x6, x6, x5
	lsr 	x5, x12, #32
	add 	x6, x6, x5
	add 	x6, x6, x15
	asr 	x12, x3, #63
	and 	x1, x1, x12
	sub 	x12, x6, x1
	adds	x6, x11, x16
	adc 	x10, x10, x12
	and 	x8, x6, x8
	str 	x8, [x7, #24]
	lsr 	x6, x6, #62
	lsl 	x14, x10, #2
	orr 	x6, x6, x14
	str 	x6, [x7, #32]
	ret
.Lk1_sg59_divsteps$1:
	movz	x7, #8
	movz	x2, #0
	movz	x3, #0
	movz	x4, #8
	movz	x5, #1
	movz	x14, #0
	b   	.Lk1_sg59_divsteps$2
.Lk1_sg59_divsteps$3:
	asr 	x8, x9, #63
	and 	x10, x11, x5
	neg 	x10, x10
	eor 	x12, x6, x8
	sub 	x12, x12, x8
	eor 	x13, x7, x8
	sub 	x13, x13, x8
	eor 	x15, x2, x8
	sub 	x15, x15, x8
	and 	x12, x12, x10
	add 	x11, x11, x12
	and 	x13, x13, x10
	add 	x3, x3, x13
	and 	x15, x15, x10
	add 	x4, x4, x15
	and 	x8, x8, x10
	eor 	x9, x9, x8
	sub 	x9, x9, x5
	and 	x12, x11, x8
	add 	x6, x6, x12
	and 	x13, x3, x8
	add 	x7, x7, x13
	and 	x15, x4, x8
	add 	x2, x2, x15
	lsr 	x11, x11, #1
	lsl 	x7, x7, #1
	lsl 	x2, x2, #1
	add 	x14, x14, #1
.Lk1_sg59_divsteps$2:
	cmp 	x14, #59
	b.cc	.Lk1_sg59_divsteps$3
	str 	x7, [x1]
	str 	x2, [x1, #8]
	str 	x3, [x1, #16]
	str 	x4, [x1, #24]
	ret
.Lk1_fn_add_mem$1:
	ldr 	x8, [x7]
	ldr 	x6, [x7, #8]
	ldr 	x5, [x7, #16]
	ldr 	x4, [x7, #24]
	ldr 	x12, [x9]
	ldr 	x7, [x9, #8]
	ldr 	x1, [x9, #16]
	ldr 	x3, [x9, #24]
	movz	x0, #0
	adds	x8, x8, x12
	adcs	x6, x6, x7
	adcs	x5, x5, x1
	adcs	x4, x4, x3
	adc 	x1, x0, x0
	neg 	x9, x1
	movz	x1, #48831
	movk	x1, #12233, lsl #16
	movk	x1, #41331, lsl #32
	movk	x1, #16429, lsl #48
	and 	x1, x1, x9
	movz	x3, #24516
	movk	x3, #20663, lsl #16
	movk	x3, #8985, lsl #32
	movk	x3, #17745, lsl #48
	and 	x3, x3, x9
	movz	x7, #1
	and 	x7, x7, x9
	adds	x8, x8, x1
	adcs	x6, x6, x3
	adcs	x5, x5, x7
	adcs	x4, x4, x0
	adc 	x1, x0, x0
	neg 	x9, x1
	movz	x1, #48831
	movk	x1, #12233, lsl #16
	movk	x1, #41331, lsl #32
	movk	x1, #16429, lsl #48
	and 	x1, x1, x9
	movz	x3, #24516
	movk	x3, #20663, lsl #16
	movk	x3, #8985, lsl #32
	movk	x3, #17745, lsl #48
	and 	x3, x3, x9
	movz	x7, #1
	and 	x7, x7, x9
	adds	x1, x8, x1
	adcs	x3, x6, x3
	adcs	x5, x5, x7
	adc 	x4, x4, x0
	movz	x0, #48831
	movk	x0, #12233, lsl #16
	movk	x0, #41331, lsl #32
	movk	x0, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x8, x1, x0
	adcs	x6, x3, x6
	adcs	x9, x5, x7
	adcs	x7, x4, x10
	adc 	x11, x10, x10
	neg 	x0, x11
	eor 	x8, x8, x1
	and 	x8, x8, x0
	eor 	x8, x1, x8
	eor 	x6, x6, x3
	and 	x6, x6, x0
	eor 	x6, x3, x6
	eor 	x9, x9, x5
	and 	x9, x9, x0
	eor 	x5, x5, x9
	eor 	x7, x7, x4
	and 	x7, x7, x0
	eor 	x4, x4, x7
	str 	x8, [x2]
	str 	x6, [x2, #8]
	str 	x5, [x2, #16]
	str 	x4, [x2, #24]
	ret
.Lk1_fn_reduce512_mem$1:
	movz	x0, #0
	ldr 	x6, [x3]
	ldr 	x7, [x3, #8]
	ldr 	x8, [x3, #16]
	ldr 	x9, [x3, #24]
	movz	x1, #48831
	movk	x1, #12233, lsl #16
	movk	x1, #41331, lsl #32
	movk	x1, #16429, lsl #48
	movz	x4, #24516
	movk	x4, #20663, lsl #16
	movk	x4, #8985, lsl #32
	movk	x4, #17745, lsl #48
	movz	x5, #0
	ldr 	x11, [x3, #32]
	movz	x10, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x11, x16
	lsr 	x11, x11, #32
	and 	x14, x1, x16
	lsr 	x13, x1, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x11, x14
	mul 	x15, x11, x13
	lsr 	x11, x17, #32
	and 	x13, x12, x16
	add 	x11, x11, x13
	and 	x13, x14, x16
	add 	x11, x11, x13
	and 	x13, x17, x16
	lsl 	x17, x11, #32
	orr 	x16, x13, x17
	lsr 	x11, x11, #32
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	lsr 	x12, x14, #32
	add 	x11, x11, x12
	add 	x11, x11, x15
	adds	x6, x6, x16
	adc 	x11, x11, x10
	adds	x5, x6, x5
	adc 	x6, x11, x10
	ldr 	x11, [x3, #40]
	movz	x10, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x11, x16
	lsr 	x11, x11, #32
	and 	x14, x1, x16
	lsr 	x13, x1, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x11, x14
	mul 	x15, x11, x13
	lsr 	x11, x17, #32
	and 	x13, x12, x16
	add 	x11, x11, x13
	and 	x13, x14, x16
	add 	x11, x11, x13
	and 	x13, x17, x16
	lsl 	x17, x11, #32
	orr 	x16, x13, x17
	lsr 	x11, x11, #32
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	lsr 	x12, x14, #32
	add 	x11, x11, x12
	add 	x11, x11, x15
	adds	x7, x7, x16
	adc 	x11, x11, x10
	adds	x6, x7, x6
	adc 	x7, x11, x10
	ldr 	x11, [x3, #48]
	movz	x10, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x11, x16
	lsr 	x11, x11, #32
	and 	x14, x1, x16
	lsr 	x13, x1, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x11, x14
	mul 	x15, x11, x13
	lsr 	x11, x17, #32
	and 	x13, x12, x16
	add 	x11, x11, x13
	and 	x13, x14, x16
	add 	x11, x11, x13
	and 	x13, x17, x16
	lsl 	x17, x11, #32
	orr 	x16, x13, x17
	lsr 	x11, x11, #32
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	lsr 	x12, x14, #32
	add 	x11, x11, x12
	add 	x11, x11, x15
	adds	x8, x8, x16
	adc 	x11, x11, x10
	adds	x8, x8, x7
	adc 	x7, x11, x10
	ldr 	x11, [x3, #56]
	movz	x10, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x12, x11, x16
	lsr 	x11, x11, #32
	and 	x14, x1, x16
	lsr 	x13, x1, #32
	mul 	x17, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x11, x14
	mul 	x15, x11, x13
	lsr 	x11, x17, #32
	and 	x13, x12, x16
	add 	x11, x11, x13
	and 	x13, x14, x16
	add 	x11, x11, x13
	and 	x13, x17, x16
	lsl 	x17, x11, #32
	orr 	x16, x13, x17
	lsr 	x11, x11, #32
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	lsr 	x12, x14, #32
	add 	x11, x11, x12
	add 	x11, x11, x15
	adds	x9, x9, x16
	adc 	x11, x11, x10
	adds	x7, x9, x7
	adc 	x9, x11, x10
	movz	x10, #0
	ldr 	x12, [x3, #32]
	movz	x11, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x12, x16
	lsr 	x15, x12, #32
	and 	x12, x4, x16
	lsr 	x17, x4, #32
	mul 	x19, x13, x12
	mul 	x13, x13, x17
	mul 	x14, x15, x12
	mul 	x15, x15, x17
	lsr 	x12, x19, #32
	and 	x17, x13, x16
	add 	x17, x12, x17
	and 	x12, x14, x16
	add 	x17, x17, x12
	and 	x12, x19, x16
	lsl 	x16, x17, #32
	orr 	x16, x12, x16
	lsr 	x17, x17, #32
	lsr 	x12, x13, #32
	add 	x13, x17, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	adds	x6, x6, x16
	adc 	x13, x13, x11
	adds	x6, x6, x10
	adc 	x10, x13, x11
	ldr 	x12, [x3, #40]
	movz	x11, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x12, x16
	lsr 	x15, x12, #32
	and 	x12, x4, x16
	lsr 	x17, x4, #32
	mul 	x19, x13, x12
	mul 	x13, x13, x17
	mul 	x14, x15, x12
	mul 	x15, x15, x17
	lsr 	x12, x19, #32
	and 	x17, x13, x16
	add 	x17, x12, x17
	and 	x12, x14, x16
	add 	x17, x17, x12
	and 	x12, x19, x16
	lsl 	x16, x17, #32
	orr 	x16, x12, x16
	lsr 	x17, x17, #32
	lsr 	x12, x13, #32
	add 	x13, x17, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	adds	x8, x8, x16
	adc 	x13, x13, x11
	adds	x8, x8, x10
	adc 	x10, x13, x11
	ldr 	x12, [x3, #48]
	movz	x11, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x12, x16
	lsr 	x15, x12, #32
	and 	x12, x4, x16
	lsr 	x17, x4, #32
	mul 	x19, x13, x12
	mul 	x13, x13, x17
	mul 	x14, x15, x12
	mul 	x15, x15, x17
	lsr 	x12, x19, #32
	and 	x17, x13, x16
	add 	x17, x12, x17
	and 	x12, x14, x16
	add 	x17, x17, x12
	and 	x12, x19, x16
	lsl 	x16, x17, #32
	orr 	x16, x12, x16
	lsr 	x17, x17, #32
	lsr 	x12, x13, #32
	add 	x13, x17, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	adds	x7, x7, x16
	adc 	x13, x13, x11
	adds	x7, x7, x10
	adc 	x10, x13, x11
	ldr 	x12, [x3, #56]
	movz	x11, #0
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x13, x12, x16
	lsr 	x15, x12, #32
	and 	x12, x4, x16
	lsr 	x17, x4, #32
	mul 	x19, x13, x12
	mul 	x13, x13, x17
	mul 	x14, x15, x12
	mul 	x15, x15, x17
	lsr 	x12, x19, #32
	and 	x17, x13, x16
	add 	x17, x12, x17
	and 	x12, x14, x16
	add 	x17, x17, x12
	and 	x12, x19, x16
	lsl 	x16, x17, #32
	orr 	x16, x12, x16
	lsr 	x17, x17, #32
	lsr 	x12, x13, #32
	add 	x13, x17, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x15
	adds	x9, x9, x16
	adc 	x13, x13, x11
	adds	x12, x9, x10
	adc 	x11, x13, x11
	ldr 	x9, [x3, #32]
	adds	x9, x8, x9
	ldr 	x8, [x3, #40]
	adcs	x10, x7, x8
	ldr 	x8, [x3, #48]
	adcs	x12, x12, x8
	ldr 	x8, [x3, #56]
	adcs	x7, x11, x8
	adc 	x8, x0, x0
	mov 	x3, x12
	movz	x11, #0
	movz	x12, #0
	movz	x13, #0
	movz	x17, #65535
	movk	x17, #65535, lsl #16
	and 	x14, x3, x17
	lsr 	x16, x3, #32
	and 	x15, x1, x17
	lsr 	x19, x1, #32
	mul 	x20, x14, x15
	mul 	x14, x14, x19
	mul 	x15, x16, x15
	mul 	x16, x16, x19
	lsr 	x19, x20, #32
	and 	x21, x14, x17
	add 	x19, x19, x21
	and 	x21, x15, x17
	add 	x19, x19, x21
	and 	x17, x20, x17
	lsl 	x20, x19, #32
	orr 	x17, x17, x20
	lsr 	x19, x19, #32
	lsr 	x14, x14, #32
	add 	x14, x19, x14
	lsr 	x15, x15, #32
	add 	x14, x14, x15
	add 	x14, x14, x16
	adds	x5, x5, x17
	adc 	x14, x14, x13
	adds	x5, x5, x12
	adc 	x12, x14, x13
	movz	x13, #0
	movz	x17, #65535
	movk	x17, #65535, lsl #16
	and 	x14, x7, x17
	lsr 	x16, x7, #32
	and 	x15, x1, x17
	lsr 	x19, x1, #32
	mul 	x20, x14, x15
	mul 	x14, x14, x19
	mul 	x15, x16, x15
	mul 	x16, x16, x19
	lsr 	x19, x20, #32
	and 	x21, x14, x17
	add 	x19, x19, x21
	and 	x21, x15, x17
	add 	x19, x19, x21
	and 	x17, x20, x17
	lsl 	x20, x19, #32
	orr 	x17, x17, x20
	lsr 	x19, x19, #32
	lsr 	x14, x14, #32
	add 	x14, x19, x14
	lsr 	x15, x15, #32
	add 	x14, x14, x15
	add 	x14, x14, x16
	adds	x6, x6, x17
	adc 	x14, x14, x13
	adds	x6, x6, x12
	adc 	x12, x14, x13
	adds	x9, x9, x12
	adcs	x10, x10, x0
	adc 	x11, x11, x0
	movz	x12, #0
	movz	x13, #0
	movz	x17, #65535
	movk	x17, #65535, lsl #16
	and 	x14, x3, x17
	lsr 	x16, x3, #32
	and 	x15, x4, x17
	lsr 	x19, x4, #32
	mul 	x20, x14, x15
	mul 	x14, x14, x19
	mul 	x15, x16, x15
	mul 	x16, x16, x19
	lsr 	x19, x20, #32
	and 	x21, x14, x17
	add 	x19, x19, x21
	and 	x21, x15, x17
	add 	x19, x19, x21
	and 	x17, x20, x17
	lsl 	x20, x19, #32
	orr 	x17, x17, x20
	lsr 	x19, x19, #32
	lsr 	x14, x14, #32
	add 	x14, x19, x14
	lsr 	x15, x15, #32
	add 	x14, x14, x15
	add 	x14, x14, x16
	adds	x6, x6, x17
	adc 	x14, x14, x13
	adds	x6, x6, x12
	adc 	x12, x14, x13
	movz	x13, #0
	movz	x17, #65535
	movk	x17, #65535, lsl #16
	and 	x14, x7, x17
	lsr 	x16, x7, #32
	and 	x15, x4, x17
	lsr 	x19, x4, #32
	mul 	x20, x14, x15
	mul 	x14, x14, x19
	mul 	x15, x16, x15
	mul 	x16, x16, x19
	lsr 	x19, x20, #32
	and 	x21, x14, x17
	add 	x19, x19, x21
	and 	x21, x15, x17
	add 	x19, x19, x21
	and 	x17, x20, x17
	lsl 	x20, x19, #32
	orr 	x17, x17, x20
	lsr 	x19, x19, #32
	lsr 	x14, x14, #32
	add 	x14, x19, x14
	lsr 	x15, x15, #32
	add 	x14, x14, x15
	add 	x14, x14, x16
	adds	x9, x9, x17
	adc 	x14, x14, x13
	adds	x9, x9, x12
	adc 	x12, x14, x13
	adds	x10, x10, x12
	adc 	x11, x11, x0
	adds	x9, x9, x3
	adcs	x7, x10, x7
	adc 	x11, x11, x0
	neg 	x3, x8
	and 	x16, x1, x3
	and 	x10, x4, x3
	adds	x9, x9, x16
	adcs	x7, x7, x10
	adc 	x3, x11, x8
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	and 	x10, x3, x8
	lsr 	x11, x3, #32
	and 	x12, x1, x8
	lsr 	x13, x1, #32
	mul 	x14, x10, x12
	mul 	x10, x10, x13
	mul 	x12, x11, x12
	mul 	x15, x11, x13
	lsr 	x11, x14, #32
	and 	x13, x10, x8
	add 	x11, x11, x13
	and 	x13, x12, x8
	add 	x11, x11, x13
	and 	x8, x14, x8
	lsl 	x13, x11, #32
	orr 	x8, x8, x13
	lsr 	x11, x11, #32
	lsr 	x10, x10, #32
	add 	x10, x11, x10
	lsr 	x11, x12, #32
	add 	x10, x10, x11
	add 	x10, x10, x15
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x4, x11
	lsr 	x15, x4, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x16, x13, #32
	orr 	x11, x11, x16
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x12, x13, x15
	adds	x5, x5, x8
	adc 	x8, x0, x0
	adds	x6, x6, x10
	adc 	x10, x0, x0
	adds	x6, x6, x11
	adc 	x10, x10, x0
	adds	x6, x6, x8
	adc 	x8, x10, x0
	adds	x9, x9, x12
	adc 	x11, x0, x0
	adds	x9, x9, x3
	adc 	x11, x11, x0
	adds	x8, x9, x8
	adc 	x9, x11, x0
	adds	x7, x7, x9
	adc 	x3, x0, x0
	neg 	x9, x3
	and 	x11, x1, x9
	and 	x10, x4, x9
	adds	x1, x5, x11
	adcs	x4, x6, x10
	adcs	x3, x8, x3
	adc 	x0, x7, x0
	movz	x5, #48831
	movk	x5, #12233, lsl #16
	movk	x5, #41331, lsl #32
	movk	x5, #16429, lsl #48
	movz	x6, #24516
	movk	x6, #20663, lsl #16
	movk	x6, #8985, lsl #32
	movk	x6, #17745, lsl #48
	movz	x7, #1
	movz	x10, #0
	adds	x5, x1, x5
	adcs	x6, x4, x6
	adcs	x8, x3, x7
	adcs	x7, x0, x10
	adc 	x9, x10, x10
	neg 	x9, x9
	eor 	x5, x5, x1
	and 	x5, x5, x9
	eor 	x1, x1, x5
	eor 	x5, x6, x4
	and 	x5, x5, x9
	eor 	x4, x4, x5
	eor 	x8, x8, x3
	and 	x8, x8, x9
	eor 	x3, x3, x8
	eor 	x7, x7, x0
	and 	x7, x7, x9
	eor 	x7, x0, x7
	str 	x1, [x2]
	str 	x4, [x2, #8]
	str 	x3, [x2, #16]
	str 	x7, [x2, #24]
	ret
.Lk1_fp_mul_small_mem$1:
	ldr 	x11, [x14]
	ldr 	x7, [x14, #8]
	ldr 	x5, [x14, #16]
	ldr 	x4, [x14, #24]
	movz	x10, #0
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	and 	x12, x11, x8
	lsr 	x6, x11, #32
	and 	x14, x3, x8
	lsr 	x13, x3, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x6, x14
	mul 	x9, x6, x13
	lsr 	x11, x16, #32
	and 	x6, x12, x8
	add 	x11, x11, x6
	and 	x6, x14, x8
	add 	x11, x11, x6
	and 	x8, x16, x8
	lsl 	x6, x11, #32
	orr 	x6, x8, x6
	lsr 	x8, x11, #32
	lsr 	x11, x12, #32
	add 	x8, x8, x11
	lsr 	x11, x14, #32
	add 	x8, x8, x11
	add 	x8, x8, x9
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x7, x11
	lsr 	x13, x7, #32
	and 	x14, x3, x11
	lsr 	x7, x3, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x7
	mul 	x14, x13, x14
	mul 	x9, x13, x7
	lsr 	x13, x16, #32
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x17, x14, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x16, x13, #32
	orr 	x11, x11, x16
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x9
	adds	x7, x11, x8
	adc 	x8, x13, x10
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x5, x11
	lsr 	x13, x5, #32
	and 	x14, x3, x11
	lsr 	x15, x3, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x9, x13, x15
	lsr 	x5, x16, #32
	and 	x13, x12, x11
	add 	x13, x5, x13
	and 	x5, x14, x11
	add 	x13, x13, x5
	and 	x5, x16, x11
	lsl 	x16, x13, #32
	orr 	x11, x5, x16
	lsr 	x13, x13, #32
	lsr 	x5, x12, #32
	add 	x13, x13, x5
	lsr 	x5, x14, #32
	add 	x13, x13, x5
	add 	x13, x13, x9
	adds	x5, x11, x8
	adc 	x8, x13, x10
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x3, x11
	lsr 	x15, x3, #32
	mul 	x3, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x9, x13, x15
	lsr 	x13, x3, #32
	and 	x4, x12, x11
	add 	x13, x13, x4
	and 	x4, x14, x11
	add 	x13, x13, x4
	and 	x11, x3, x11
	lsl 	x3, x13, #32
	orr 	x11, x11, x3
	lsr 	x13, x13, #32
	lsr 	x12, x12, #32
	add 	x13, x13, x12
	lsr 	x12, x14, #32
	add 	x13, x13, x12
	add 	x13, x13, x9
	adds	x4, x11, x8
	adc 	x8, x13, x10
	movz	x9, #977
	movk	x9, #1, lsl #32
	mul 	x8, x8, x9
	adds	x6, x6, x8
	adcs	x7, x7, x10
	adcs	x3, x5, x10
	adcs	x4, x4, x10
	adc 	x8, x10, x10
	neg 	x5, x8
	and 	x5, x9, x5
	add 	x5, x6, x5
	movz	x9, #977
	movk	x9, #1, lsl #32
	movz	x10, #0
	adds	x8, x5, x9
	adcs	x6, x7, x10
	adcs	x9, x3, x10
	adcs	x11, x4, x10
	adc 	x12, x10, x10
	neg 	x10, x12
	eor 	x8, x8, x5
	and 	x8, x8, x10
	eor 	x5, x5, x8
	eor 	x6, x6, x7
	and 	x6, x6, x10
	eor 	x7, x7, x6
	eor 	x8, x9, x3
	and 	x8, x8, x10
	eor 	x3, x3, x8
	eor 	x11, x11, x4
	and 	x10, x11, x10
	eor 	x4, x4, x10
	str 	x5, [x2]
	str 	x7, [x2, #8]
	str 	x3, [x2, #16]
	str 	x4, [x2, #24]
	ret
.Lk1_fp_sub_mem$1:
	ldr 	x8, [x7]
	ldr 	x6, [x7, #8]
	ldr 	x4, [x7, #16]
	ldr 	x7, [x7, #24]
	ldr 	x12, [x9]
	ldr 	x13, [x9, #8]
	ldr 	x11, [x9, #16]
	ldr 	x9, [x9, #24]
	movz	x10, #0
	movz	x5, #1
	movn	x3, #0
	mvn 	x12, x12
	mvn 	x13, x13
	mvn 	x11, x11
	mvn 	x9, x9
	adds	x14, x3, x5
	adcs	x8, x8, x12
	adcs	x6, x6, x13
	adcs	x4, x4, x11
	adcs	x7, x7, x9
	adc 	x9, x10, x10
	sub 	x9, x5, x9
	neg 	x9, x9
	movz	x11, #977
	movk	x11, #1, lsl #32
	and 	x9, x11, x9
	mvn 	x9, x9
	adds	x11, x3, x5
	adcs	x8, x8, x9
	adcs	x6, x6, x3
	adcs	x4, x4, x3
	adcs	x7, x7, x3
	adc 	x9, x10, x10
	sub 	x9, x5, x9
	neg 	x9, x9
	movz	x11, #977
	movk	x11, #1, lsl #32
	and 	x9, x11, x9
	mvn 	x9, x9
	adds	x5, x3, x5
	adcs	x5, x8, x9
	adcs	x6, x6, x3
	adcs	x4, x4, x3
	adc 	x3, x7, x3
	movz	x9, #977
	movk	x9, #1, lsl #32
	movz	x10, #0
	adds	x8, x5, x9
	adcs	x12, x6, x10
	adcs	x9, x4, x10
	adcs	x7, x3, x10
	adc 	x11, x10, x10
	neg 	x10, x11
	eor 	x8, x8, x5
	and 	x8, x8, x10
	eor 	x8, x5, x8
	eor 	x5, x12, x6
	and 	x5, x5, x10
	eor 	x6, x6, x5
	eor 	x9, x9, x4
	and 	x9, x9, x10
	eor 	x4, x4, x9
	eor 	x7, x7, x3
	and 	x7, x7, x10
	eor 	x7, x3, x7
	str 	x8, [x2]
	str 	x6, [x2, #8]
	str 	x4, [x2, #16]
	str 	x7, [x2, #24]
	ret
.Lk1_fp_add_mem$1:
	ldr 	x8, [x7]
	ldr 	x6, [x7, #8]
	ldr 	x4, [x7, #16]
	ldr 	x7, [x7, #24]
	ldr 	x12, [x9]
	ldr 	x13, [x9, #8]
	ldr 	x11, [x9, #16]
	ldr 	x3, [x9, #24]
	movz	x10, #0
	adds	x8, x8, x12
	adcs	x6, x6, x13
	adcs	x4, x4, x11
	adcs	x7, x7, x3
	adc 	x3, x10, x10
	neg 	x5, x3
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x5, x9, x5
	adds	x8, x8, x5
	adcs	x6, x6, x10
	adcs	x3, x4, x10
	adcs	x4, x7, x10
	adc 	x5, x10, x10
	neg 	x5, x5
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x5, x9, x5
	add 	x5, x8, x5
	movz	x9, #977
	movk	x9, #1, lsl #32
	movz	x10, #0
	adds	x8, x5, x9
	adcs	x12, x6, x10
	adcs	x9, x3, x10
	adcs	x7, x4, x10
	adc 	x11, x10, x10
	neg 	x10, x11
	eor 	x8, x8, x5
	and 	x8, x8, x10
	eor 	x8, x5, x8
	eor 	x5, x12, x6
	and 	x5, x5, x10
	eor 	x6, x6, x5
	eor 	x9, x9, x3
	and 	x9, x9, x10
	eor 	x5, x3, x9
	eor 	x7, x7, x4
	and 	x7, x7, x10
	eor 	x4, x4, x7
	str 	x8, [x2]
	str 	x6, [x2, #8]
	str 	x5, [x2, #16]
	str 	x4, [x2, #24]
	ret
.Lk1_fp_reduce512_mem$1:
	movz	x10, #0
	ldr 	x12, [x3, #32]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x4, #977
	and 	x5, x12, x8
	lsr 	x6, x12, #32
	mul 	x7, x5, x4
	mul 	x4, x6, x4
	lsr 	x11, x7, #32
	and 	x14, x4, x8
	add 	x11, x11, x14
	add 	x11, x11, x5
	and 	x8, x7, x8
	lsl 	x14, x11, #32
	orr 	x8, x8, x14
	lsr 	x11, x11, #32
	lsr 	x14, x4, #32
	add 	x11, x11, x14
	add 	x11, x11, x6
	ldr 	x5, [x3]
	adds	x6, x5, x8
	adc 	x4, x11, x10
	ldr 	x12, [x3, #40]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x5, #977
	and 	x7, x12, x8
	lsr 	x9, x12, #32
	mul 	x11, x7, x5
	mul 	x5, x9, x5
	lsr 	x13, x11, #32
	and 	x14, x5, x8
	add 	x13, x13, x14
	add 	x13, x13, x7
	and 	x8, x11, x8
	lsl 	x14, x13, #32
	orr 	x8, x8, x14
	lsr 	x11, x13, #32
	lsr 	x14, x5, #32
	add 	x11, x11, x14
	add 	x11, x11, x9
	ldr 	x7, [x3, #8]
	adds	x7, x7, x8
	adc 	x8, x11, x10
	adds	x7, x7, x4
	adc 	x4, x8, x10
	ldr 	x12, [x3, #48]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x5, #977
	and 	x9, x12, x8
	lsr 	x11, x12, #32
	mul 	x12, x9, x5
	mul 	x5, x11, x5
	lsr 	x13, x12, #32
	and 	x14, x5, x8
	add 	x13, x13, x14
	add 	x13, x13, x9
	and 	x8, x12, x8
	lsl 	x14, x13, #32
	orr 	x8, x8, x14
	lsr 	x13, x13, #32
	lsr 	x14, x5, #32
	add 	x13, x13, x14
	add 	x11, x13, x11
	ldr 	x5, [x3, #16]
	adds	x5, x5, x8
	adc 	x8, x11, x10
	adds	x5, x5, x4
	adc 	x4, x8, x10
	ldr 	x12, [x3, #56]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x9, #977
	and 	x11, x12, x8
	lsr 	x12, x12, #32
	mul 	x13, x11, x9
	mul 	x9, x12, x9
	lsr 	x17, x13, #32
	and 	x14, x9, x8
	add 	x17, x17, x14
	add 	x11, x17, x11
	and 	x8, x13, x8
	lsl 	x14, x11, #32
	orr 	x8, x8, x14
	lsr 	x11, x11, #32
	lsr 	x14, x9, #32
	add 	x11, x11, x14
	add 	x11, x11, x12
	ldr 	x3, [x3, #24]
	adds	x3, x3, x8
	adc 	x8, x11, x10
	adds	x3, x3, x4
	adc 	x12, x8, x10
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x4, #977
	and 	x9, x12, x8
	lsr 	x11, x12, #32
	mul 	x12, x9, x4
	mul 	x4, x11, x4
	lsr 	x13, x12, #32
	and 	x14, x4, x8
	add 	x13, x13, x14
	add 	x13, x13, x9
	and 	x8, x12, x8
	lsl 	x14, x13, #32
	orr 	x8, x8, x14
	lsr 	x13, x13, #32
	lsr 	x14, x4, #32
	add 	x13, x13, x14
	add 	x11, x13, x11
	adds	x6, x6, x8
	adcs	x7, x7, x11
	adcs	x4, x5, x10
	adcs	x3, x3, x10
	adc 	x5, x10, x10
	neg 	x5, x5
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x5, x9, x5
	adds	x5, x6, x5
	adc 	x6, x7, x10
	movz	x9, #977
	movk	x9, #1, lsl #32
	movz	x10, #0
	adds	x8, x5, x9
	adcs	x12, x6, x10
	adcs	x9, x4, x10
	adcs	x7, x3, x10
	adc 	x11, x10, x10
	neg 	x10, x11
	eor 	x8, x8, x5
	and 	x8, x8, x10
	eor 	x5, x5, x8
	eor 	x12, x12, x6
	and 	x12, x12, x10
	eor 	x6, x6, x12
	eor 	x8, x9, x4
	and 	x8, x8, x10
	eor 	x4, x4, x8
	eor 	x7, x7, x3
	and 	x7, x7, x10
	eor 	x3, x3, x7
	str 	x5, [x2]
	str 	x6, [x2, #8]
	str 	x4, [x2, #16]
	str 	x3, [x2, #24]
	ret
.Lmul_4x4_mem$1:
	movz	x4, #65535
	movk	x4, #8191, lsl #16
	ldr 	x8, [x7]
	ldr 	x6, [x7, #8]
	ldr 	x5, [x7, #16]
	ldr 	x7, [x7, #24]
	and 	x14, x8, x4
	str 	x14, [sp]
	lsr 	x14, x8, #29
	and 	x14, x14, x4
	str 	x14, [sp, #8]
	lsr 	x14, x8, #58
	lsl 	x8, x6, #6
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #16]
	lsr 	x14, x6, #23
	and 	x14, x14, x4
	str 	x14, [sp, #24]
	lsr 	x14, x6, #52
	lsl 	x8, x5, #12
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #32]
	lsr 	x14, x5, #17
	and 	x14, x14, x4
	str 	x14, [sp, #40]
	lsr 	x14, x5, #46
	lsl 	x8, x7, #18
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #48]
	lsr 	x14, x7, #11
	and 	x14, x14, x4
	str 	x14, [sp, #56]
	lsr 	x14, x7, #40
	str 	x14, [sp, #64]
	ldr 	x8, [x9]
	ldr 	x6, [x9, #8]
	ldr 	x5, [x9, #16]
	ldr 	x7, [x9, #24]
	and 	x14, x8, x4
	str 	x14, [sp, #72]
	lsr 	x14, x8, #29
	and 	x14, x14, x4
	str 	x14, [sp, #80]
	lsr 	x14, x8, #58
	lsl 	x8, x6, #6
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #88]
	lsr 	x14, x6, #23
	and 	x14, x14, x4
	str 	x14, [sp, #96]
	lsr 	x14, x6, #52
	lsl 	x8, x5, #12
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #104]
	lsr 	x14, x5, #17
	and 	x14, x14, x4
	str 	x14, [sp, #112]
	lsr 	x14, x5, #46
	lsl 	x8, x7, #18
	orr 	x14, x14, x8
	and 	x14, x14, x4
	str 	x14, [sp, #120]
	lsr 	x14, x7, #11
	and 	x14, x14, x4
	str 	x14, [sp, #128]
	lsr 	x14, x7, #40
	str 	x14, [sp, #136]
	ldr 	x5, [sp]
	ldr 	x6, [sp, #8]
	ldr 	x7, [sp, #16]
	ldr 	x8, [sp, #24]
	ldr 	x9, [sp, #32]
	ldr 	x10, [sp, #40]
	ldr 	x11, [sp, #48]
	ldr 	x12, [sp, #56]
	ldr 	x13, [sp, #64]
	ldr 	x14, [sp, #72]
	ldr 	x15, [sp, #80]
	ldr 	x16, [sp, #88]
	ldr 	x17, [sp, #96]
	ldr 	x19, [sp, #104]
	ldr 	x20, [sp, #112]
	ldr 	x21, [sp, #120]
	ldr 	x22, [sp, #128]
	ldr 	x23, [sp, #136]
	mul 	x24, x5, x14
	and 	x25, x24, x4
	str 	x25, [sp, #144]
	lsr 	x24, x24, #29
	madd	x24, x5, x15, x24
	madd	x24, x6, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #152]
	lsr 	x24, x24, #29
	madd	x24, x5, x16, x24
	madd	x24, x6, x15, x24
	madd	x24, x7, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #160]
	lsr 	x24, x24, #29
	madd	x24, x5, x17, x24
	madd	x24, x6, x16, x24
	madd	x24, x7, x15, x24
	madd	x24, x8, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #168]
	lsr 	x24, x24, #29
	madd	x24, x5, x19, x24
	madd	x24, x6, x17, x24
	madd	x24, x7, x16, x24
	madd	x24, x8, x15, x24
	madd	x24, x9, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #176]
	lsr 	x24, x24, #29
	madd	x24, x5, x20, x24
	madd	x24, x6, x19, x24
	madd	x24, x7, x17, x24
	madd	x24, x8, x16, x24
	madd	x24, x9, x15, x24
	madd	x24, x10, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #184]
	lsr 	x24, x24, #29
	madd	x24, x5, x21, x24
	madd	x24, x6, x20, x24
	madd	x24, x7, x19, x24
	madd	x24, x8, x17, x24
	madd	x24, x9, x16, x24
	madd	x24, x10, x15, x24
	madd	x24, x11, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #192]
	lsr 	x24, x24, #29
	madd	x24, x5, x22, x24
	madd	x24, x6, x21, x24
	madd	x24, x7, x20, x24
	madd	x24, x8, x19, x24
	madd	x24, x9, x17, x24
	madd	x24, x10, x16, x24
	madd	x24, x11, x15, x24
	madd	x24, x12, x14, x24
	and 	x25, x24, x4
	str 	x25, [sp, #200]
	lsr 	x24, x24, #29
	madd	x5, x5, x23, x24
	madd	x5, x6, x22, x5
	madd	x5, x7, x21, x5
	madd	x5, x8, x20, x5
	madd	x5, x9, x19, x5
	madd	x5, x10, x17, x5
	madd	x5, x11, x16, x5
	madd	x5, x12, x15, x5
	madd	x5, x13, x14, x5
	and 	x14, x5, x4
	str 	x14, [sp, #208]
	lsr 	x5, x5, #29
	madd	x5, x6, x23, x5
	madd	x5, x7, x22, x5
	madd	x5, x8, x21, x5
	madd	x5, x9, x20, x5
	madd	x5, x10, x19, x5
	madd	x5, x11, x17, x5
	madd	x5, x12, x16, x5
	madd	x5, x13, x15, x5
	and 	x14, x5, x4
	str 	x14, [sp, #216]
	lsr 	x5, x5, #29
	madd	x5, x7, x23, x5
	madd	x5, x8, x22, x5
	madd	x5, x9, x21, x5
	madd	x5, x10, x20, x5
	madd	x5, x11, x19, x5
	madd	x5, x12, x17, x5
	madd	x5, x13, x16, x5
	and 	x14, x5, x4
	str 	x14, [sp, #224]
	lsr 	x5, x5, #29
	madd	x5, x8, x23, x5
	madd	x5, x9, x22, x5
	madd	x5, x10, x21, x5
	madd	x5, x11, x20, x5
	madd	x5, x12, x19, x5
	madd	x5, x13, x17, x5
	and 	x14, x5, x4
	str 	x14, [sp, #232]
	lsr 	x5, x5, #29
	madd	x5, x9, x23, x5
	madd	x5, x10, x22, x5
	madd	x5, x11, x21, x5
	madd	x5, x12, x20, x5
	madd	x5, x13, x19, x5
	and 	x14, x5, x4
	str 	x14, [sp, #240]
	lsr 	x5, x5, #29
	madd	x5, x10, x23, x5
	madd	x5, x11, x22, x5
	madd	x5, x12, x21, x5
	madd	x5, x13, x20, x5
	and 	x14, x5, x4
	str 	x14, [sp, #248]
	lsr 	x5, x5, #29
	madd	x5, x11, x23, x5
	madd	x5, x12, x22, x5
	madd	x5, x13, x21, x5
	and 	x14, x5, x4
	str 	x14, [sp, #256]
	lsr 	x5, x5, #29
	madd	x5, x12, x23, x5
	madd	x5, x13, x22, x5
	and 	x14, x5, x4
	str 	x14, [sp, #264]
	lsr 	x5, x5, #29
	madd	x5, x13, x23, x5
	and 	x14, x5, x4
	str 	x14, [sp, #272]
	lsr 	x5, x5, #29
	str 	x5, [sp, #280]
	ldr 	x5, [sp, #144]
	ldr 	x6, [sp, #152]
	ldr 	x7, [sp, #160]
	ldr 	x8, [sp, #168]
	ldr 	x9, [sp, #176]
	ldr 	x10, [sp, #184]
	lsl 	x14, x6, #29
	orr 	x14, x5, x14
	lsl 	x4, x7, #58
	orr 	x14, x14, x4
	str 	x14, [x3]
	lsr 	x14, x7, #6
	lsl 	x4, x8, #23
	orr 	x14, x14, x4
	lsl 	x4, x9, #52
	orr 	x14, x14, x4
	str 	x14, [x3, #8]
	ldr 	x11, [sp, #192]
	ldr 	x12, [sp, #200]
	ldr 	x13, [sp, #208]
	lsr 	x14, x9, #12
	lsl 	x4, x10, #17
	orr 	x14, x14, x4
	lsl 	x4, x11, #46
	orr 	x14, x14, x4
	str 	x14, [x3, #16]
	lsr 	x14, x11, #18
	lsl 	x4, x12, #11
	orr 	x14, x14, x4
	lsl 	x4, x13, #40
	orr 	x14, x14, x4
	str 	x14, [x3, #24]
	ldr 	x5, [sp, #216]
	ldr 	x15, [sp, #224]
	ldr 	x16, [sp, #232]
	ldr 	x17, [sp, #240]
	ldr 	x4, [sp, #248]
	lsr 	x14, x13, #24
	lsl 	x8, x5, #5
	orr 	x14, x14, x8
	lsl 	x8, x15, #34
	orr 	x14, x14, x8
	lsl 	x8, x16, #63
	orr 	x14, x14, x8
	str 	x14, [x3, #32]
	lsr 	x14, x16, #1
	lsl 	x8, x17, #28
	orr 	x14, x14, x8
	lsl 	x8, x4, #57
	orr 	x14, x14, x8
	str 	x14, [x3, #40]
	ldr 	x6, [sp, #256]
	ldr 	x7, [sp, #264]
	ldr 	x8, [sp, #272]
	ldr 	x5, [sp, #280]
	lsr 	x14, x4, #7
	lsl 	x4, x6, #22
	orr 	x14, x14, x4
	lsl 	x4, x7, #51
	orr 	x14, x14, x4
	str 	x14, [x3, #48]
	lsr 	x14, x7, #13
	lsl 	x4, x8, #16
	orr 	x14, x14, x4
	lsl 	x4, x5, #45
	orr 	x14, x14, x4
	str 	x14, [x3, #56]
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
