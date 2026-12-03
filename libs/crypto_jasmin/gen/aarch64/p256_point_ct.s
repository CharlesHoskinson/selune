	.global	sfj_arm_p256_sign_core_ct
	.global	sfj_arm_p256_scalar_mul_base_ct
	.p2align	2
	.type	sfj_arm_p256_sign_core_ct, %function
sfj_arm_p256_sign_core_ct:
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
	str 	x16, [sp, #144]
	str 	x0, [sp]
	str 	x1, [sp, #8]
	str 	x2, [sp, #16]
	str 	x3, [sp, #24]
	str 	x4, [sp, #32]
	str 	x6, [sp, #40]
	add 	x0, x6, #320
	add 	x1, x6, #352
	sub 	sp, sp, #128
	bl  	.Lp256_scalar_mul_base_core$1
.Lsfj_arm_p256_sign_core_ct$5:
	add 	sp, sp, #128
	ldr 	x6, [sp, #40]
	ldr 	x3, [sp, #16]
	ldr 	x0, [x3]
	ldr 	x1, [x3, #8]
	ldr 	x2, [x3, #16]
	ldr 	x3, [x3, #24]
	orr 	x13, x0, x1
	orr 	x13, x13, x2
	orr 	x13, x13, x3
	neg 	x4, x13
	orr 	x4, x13, x4
	asr 	x5, x4, #63
	movz	x4, #0
	movz	x7, #1
	movn	x8, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x8, x8, x7
	adcs	x8, x0, x9
	adcs	x8, x1, x10
	adcs	x8, x2, x11
	adcs	x8, x3, x12
	adc 	x8, x4, x4
	sub 	x7, x7, x8
	neg 	x7, x7
	and 	x5, x7, x5
	str 	x5, [sp, #16]
	movz	x8, #0
	movz	x7, #1
	movn	x5, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x7, x5, x7
	adcs	x7, x0, x9
	adcs	x9, x1, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x4, x4, x5
	adc 	x4, x8, x8
	neg 	x4, x4
	eor 	x13, x0, x7
	and 	x13, x13, x4
	eor 	x0, x0, x13
	eor 	x13, x1, x9
	and 	x13, x13, x4
	eor 	x1, x1, x13
	eor 	x13, x2, x10
	and 	x13, x13, x4
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x4
	eor 	x3, x3, x13
	str 	x0, [x6, #192]
	str 	x1, [x6, #200]
	str 	x2, [x6, #208]
	str 	x3, [x6, #216]
	movz	x13, #9553
	movk	x13, #64611, lsl #16
	movk	x13, #51906, lsl #32
	movk	x13, #13241, lsl #48
	str 	x13, [sp, #48]
	movz	x13, #31251
	movk	x13, #40030, lsl #16
	movk	x13, #60086, lsl #32
	movk	x13, #13211, lsl #48
	str 	x13, [sp, #56]
	movz	x13, #65531
	movk	x13, #65535, lsl #16
	movk	x13, #65535, lsl #32
	movk	x13, #16383, lsl #48
	str 	x13, [sp, #64]
	movz	x13, #63
	movk	x13, #65472, lsl #32
	movk	x13, #16383, lsl #48
	str 	x13, [sp, #72]
	movz	x13, #255
	str 	x13, [sp, #80]
	add 	x0, sp, #48
	movz	x1, #17329
	movk	x1, #4607, lsl #16
	movk	x1, #14165, lsl #32
	movk	x1, #13102, lsl #48
	add 	x7, x6, #416
	add 	x5, x6, #192
	sub 	sp, sp, #400
	bl  	.Lp256_sg62_inv_mem$1
.Lsfj_arm_p256_sign_core_ct$4:
	add 	sp, sp, #400
	ldr 	x0, [sp, #40]
	movz	x4, #0
	ldr 	x1, [x0, #320]
	ldr 	x5, [x0, #328]
	ldr 	x2, [x0, #336]
	ldr 	x3, [x0, #344]
	movz	x8, #0
	movz	x7, #1
	movn	x6, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x7, x6, x7
	adcs	x7, x1, x9
	adcs	x9, x5, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x6, x4, x6
	adc 	x6, x8, x8
	neg 	x6, x6
	eor 	x13, x1, x7
	and 	x13, x13, x6
	eor 	x1, x1, x13
	eor 	x13, x5, x9
	and 	x13, x13, x6
	eor 	x5, x5, x13
	eor 	x13, x2, x10
	and 	x13, x13, x6
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x6
	eor 	x3, x3, x13
	str 	x1, [x0, #384]
	str 	x5, [x0, #392]
	str 	x2, [x0, #400]
	str 	x3, [x0, #408]
	ldr 	x3, [sp, #24]
	ldr 	x5, [x3]
	ldr 	x1, [x3, #8]
	ldr 	x2, [x3, #16]
	ldr 	x3, [x3, #24]
	movz	x8, #0
	movz	x7, #1
	movn	x6, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x7, x6, x7
	adcs	x7, x5, x9
	adcs	x9, x1, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x4, x4, x6
	adc 	x4, x8, x8
	neg 	x4, x4
	eor 	x13, x5, x7
	and 	x13, x13, x4
	eor 	x5, x5, x13
	eor 	x13, x1, x9
	and 	x13, x13, x4
	eor 	x1, x1, x13
	eor 	x13, x2, x10
	and 	x13, x13, x4
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x4
	eor 	x3, x3, x13
	str 	x5, [x0, #192]
	str 	x1, [x0, #200]
	str 	x2, [x0, #208]
	str 	x3, [x0, #216]
	add 	x1, x0, #448
	add 	x7, x0, #384
	add 	x5, x0, #192
	sub 	sp, sp, #32
	bl  	.Lp256_fn_mul_ws$1
.Lsfj_arm_p256_sign_core_ct$3:
	add 	sp, sp, #32
	ldr 	x0, [sp, #40]
	ldr 	x4, [sp, #32]
	movz	x5, #0
	ldr 	x6, [x4]
	ldr 	x1, [x4, #8]
	ldr 	x2, [x4, #16]
	ldr 	x3, [x4, #24]
	movz	x8, #0
	movz	x4, #1
	movn	x7, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x4, x7, x4
	adcs	x4, x6, x9
	adcs	x9, x1, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x5, x5, x7
	adc 	x5, x8, x8
	neg 	x5, x5
	eor 	x13, x6, x4
	and 	x13, x13, x5
	eor 	x4, x6, x13
	eor 	x13, x1, x9
	and 	x13, x13, x5
	eor 	x1, x1, x13
	eor 	x13, x2, x10
	and 	x13, x13, x5
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x5
	eor 	x3, x3, x13
	str 	x4, [x0, #224]
	str 	x1, [x0, #232]
	str 	x2, [x0, #240]
	str 	x3, [x0, #248]
	add 	x7, x0, #480
	add 	x5, x0, #224
	add 	x15, x0, #448
	bl  	.Lp256_fn_add_mem$1
.Lsfj_arm_p256_sign_core_ct$2:
	ldr 	x0, [sp, #40]
	add 	x1, x0, #512
	add 	x7, x0, #416
	add 	x5, x0, #480
	sub 	sp, sp, #32
	bl  	.Lp256_fn_mul_ws$1
.Lsfj_arm_p256_sign_core_ct$1:
	add 	sp, sp, #32
	ldr 	x0, [sp, #40]
	ldr 	x1, [x0, #384]
	ldr 	x5, [x0, #392]
	ldr 	x2, [x0, #400]
	ldr 	x3, [x0, #408]
	orr 	x13, x1, x5
	orr 	x13, x13, x2
	orr 	x13, x13, x3
	neg 	x4, x13
	orr 	x1, x13, x4
	asr 	x1, x1, #63
	ldr 	x4, [x0, #512]
	ldr 	x5, [x0, #520]
	ldr 	x2, [x0, #528]
	ldr 	x3, [x0, #536]
	orr 	x13, x4, x5
	orr 	x13, x13, x2
	orr 	x13, x13, x3
	neg 	x4, x13
	orr 	x2, x13, x4
	asr 	x2, x2, #63
	ldr 	x5, [sp, #16]
	and 	x1, x5, x1
	and 	x1, x1, x2
	ldr 	x2, [sp]
	ldr 	x3, [sp, #8]
	ldr 	x13, [x0, #384]
	and 	x13, x13, x1
	str 	x13, [x2]
	ldr 	x13, [x0, #512]
	and 	x13, x13, x1
	str 	x13, [x3]
	ldr 	x13, [x0, #392]
	and 	x13, x13, x1
	str 	x13, [x2, #8]
	ldr 	x13, [x0, #520]
	and 	x13, x13, x1
	str 	x13, [x3, #8]
	ldr 	x13, [x0, #400]
	and 	x13, x13, x1
	str 	x13, [x2, #16]
	ldr 	x13, [x0, #528]
	and 	x13, x13, x1
	str 	x13, [x3, #16]
	ldr 	x13, [x0, #408]
	and 	x13, x13, x1
	str 	x13, [x2, #24]
	ldr 	x13, [x0, #536]
	and 	x13, x13, x1
	str 	x13, [x3, #24]
	movz	x4, #1
	and 	x13, x1, x4
	sub 	x0, x4, x13
	lsl 	x0, x0, #1
	ldr 	x19, [sp, #88]
	ldr 	x20, [sp, #96]
	ldr 	x21, [sp, #104]
	ldr 	x22, [sp, #112]
	ldr 	x23, [sp, #120]
	ldr 	x24, [sp, #128]
	ldr 	x25, [sp, #136]
	ldr 	x17, [sp, #144]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #688
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_p256_sign_core_ct$6:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_p256_sign_core_ct$6
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_p256_scalar_mul_base_ct, %function
sfj_arm_p256_scalar_mul_base_ct:
	str 	x30, [sp, #-16]!
	sub 	x17, sp, #64
	and 	x17, x17, #18446744073709551600
	mov 	x16, sp
	mov 	sp, x17
	str 	x19, [sp]
	str 	x20, [sp, #8]
	str 	x21, [sp, #16]
	str 	x22, [sp, #24]
	str 	x23, [sp, #32]
	str 	x24, [sp, #40]
	str 	x25, [sp, #48]
	str 	x16, [sp, #56]
	mov 	x5, x3
	mov 	x6, x4
	sub 	sp, sp, #128
	bl  	.Lp256_scalar_mul_base_core$1
.Lsfj_arm_p256_scalar_mul_base_ct$1:
	add 	sp, sp, #128
	ldr 	x19, [sp]
	ldr 	x20, [sp, #8]
	ldr 	x21, [sp, #16]
	ldr 	x22, [sp, #24]
	ldr 	x23, [sp, #32]
	ldr 	x24, [sp, #40]
	ldr 	x25, [sp, #48]
	ldr 	x17, [sp, #56]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #592
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_p256_scalar_mul_base_ct$2:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_p256_scalar_mul_base_ct$2
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
.Lp256_scalar_mul_base_core$1:
	str 	x30, [sp]
	str 	x0, [sp, #8]
	str 	x1, [sp, #16]
	str 	x5, [sp, #24]
	str 	x6, [sp, #32]
	ldr 	x0, [x2]
	ldr 	x1, [x2, #8]
	ldr 	x3, [x2, #16]
	ldr 	x2, [x2, #24]
	str 	x0, [sp, #48]
	str 	x1, [sp, #56]
	str 	x3, [sp, #64]
	str 	x2, [sp, #72]
	lsr 	x0, x0, #5
	lsl 	x13, x1, #59
	orr 	x0, x0, x13
	lsr 	x1, x1, #5
	lsl 	x13, x3, #59
	orr 	x4, x1, x13
	lsr 	x1, x3, #5
	lsl 	x13, x2, #59
	orr 	x3, x1, x13
	lsr 	x5, x2, #5
	and 	x2, x0, #127
	lsr 	x1, x2, #6
	and 	x1, x1, #1
	neg 	x6, x1
	eor 	x2, x2, x6
	and 	x2, x2, #127
	add 	x2, x2, #1
	lsr 	x2, x2, #1
	neg 	x13, x2
	orr 	x6, x2, x13
	asr 	x6, x6, #63
	str 	x6, [sp, #40]
	lsr 	x0, x0, #12
	lsl 	x13, x4, #52
	orr 	x0, x0, x13
	str 	x0, [sp, #80]
	lsr 	x4, x4, #12
	lsl 	x13, x3, #52
	orr 	x4, x4, x13
	str 	x4, [sp, #88]
	lsr 	x3, x3, #12
	lsl 	x13, x5, #52
	orr 	x3, x3, x13
	str 	x3, [sp, #96]
	lsr 	x5, x5, #12
	str 	x5, [sp, #104]
	ldr 	x0, [sp, #32]
	ldr 	x15, [sp, #24]
	add 	x3, x0, #192
	add 	x4, x0, #224
	bl  	.Lp256_booth_scan_row$1
.Lp256_scalar_mul_base_core$21:
	ldr 	x0, [sp, #32]
	ldr 	x1, [sp, #40]
	ldr 	x13, [x0, #192]
	and 	x13, x13, x1
	str 	x13, [x0]
	ldr 	x13, [x0, #200]
	and 	x13, x13, x1
	str 	x13, [x0, #8]
	ldr 	x13, [x0, #208]
	and 	x13, x13, x1
	str 	x13, [x0, #16]
	ldr 	x13, [x0, #216]
	and 	x13, x13, x1
	str 	x13, [x0, #24]
	movz	x13, #1
	ldr 	x2, [x0, #224]
	eor 	x2, x2, x13
	and 	x2, x2, x1
	eor 	x13, x13, x2
	str 	x13, [x0, #32]
	movz	x13, #0
	movk	x13, #65535, lsl #32
	movk	x13, #65535, lsl #48
	ldr 	x2, [x0, #232]
	eor 	x2, x2, x13
	and 	x2, x2, x1
	eor 	x13, x13, x2
	str 	x13, [x0, #40]
	movn	x13, #0
	ldr 	x2, [x0, #240]
	eor 	x2, x2, x13
	and 	x2, x2, x1
	eor 	x13, x13, x2
	str 	x13, [x0, #48]
	movz	x13, #65534
	movk	x13, #65535, lsl #16
	ldr 	x2, [x0, #248]
	eor 	x2, x2, x13
	and 	x2, x2, x1
	eor 	x13, x13, x2
	str 	x13, [x0, #56]
	movz	x13, #1
	and 	x13, x13, x1
	str 	x13, [x0, #64]
	movz	x13, #0
	movk	x13, #65535, lsl #32
	movk	x13, #65535, lsl #48
	and 	x13, x13, x1
	str 	x13, [x0, #72]
	movn	x13, #0
	and 	x13, x13, x1
	str 	x13, [x0, #80]
	movz	x13, #65534
	movk	x13, #65535, lsl #16
	and 	x13, x13, x1
	str 	x13, [x0, #88]
	movz	x0, #1
	b   	.Lp256_scalar_mul_base_core$16
.Lp256_scalar_mul_base_core$17:
	ldr 	x3, [sp, #80]
	ldr 	x4, [sp, #88]
	ldr 	x5, [sp, #96]
	ldr 	x6, [sp, #104]
	and 	x2, x3, #127
	lsr 	x1, x2, #6
	and 	x1, x1, #1
	neg 	x7, x1
	eor 	x2, x2, x7
	and 	x2, x2, #127
	add 	x2, x2, #1
	lsr 	x2, x2, #1
	neg 	x13, x2
	orr 	x7, x2, x13
	asr 	x7, x7, #63
	str 	x7, [sp, #40]
	lsr 	x3, x3, #12
	lsl 	x13, x4, #52
	orr 	x3, x3, x13
	str 	x3, [sp, #80]
	lsr 	x4, x4, #12
	lsl 	x13, x5, #52
	orr 	x4, x4, x13
	str 	x4, [sp, #88]
	lsr 	x3, x5, #12
	lsl 	x13, x6, #52
	orr 	x3, x3, x13
	str 	x3, [sp, #96]
	lsr 	x5, x6, #12
	str 	x5, [sp, #104]
	ldr 	x4, [sp, #32]
	lsl 	x15, x0, #11
	ldr 	x13, [sp, #24]
	add 	x15, x13, x15
	add 	x3, x4, #192
	add 	x4, x4, #224
	bl  	.Lp256_booth_scan_row$1
.Lp256_scalar_mul_base_core$20:
	ldr 	x25, [sp, #32]
	sub 	sp, sp, #16
	bl  	.Lp256_rcb_madd_ct$1
.Lp256_scalar_mul_base_core$19:
	add 	sp, sp, #16
	ldr 	x4, [sp, #32]
	ldr 	x1, [sp, #40]
	bl  	.Lp256_cselect_acc_nxt$1
.Lp256_scalar_mul_base_core$18:
	add 	x0, x0, #1
.Lp256_scalar_mul_base_core$16:
	cmp 	x0, #21
	b.cc	.Lp256_scalar_mul_base_core$17
	movz	x25, #0
	b   	.Lp256_scalar_mul_base_core$13
.Lp256_scalar_mul_base_core$14:
	ldr 	x0, [sp, #32]
	sub 	sp, sp, #16
	bl  	.Lp256_rcb_dbl_ct$1
.Lp256_scalar_mul_base_core$15:
	add 	sp, sp, #16
	add 	x25, x25, #1
.Lp256_scalar_mul_base_core$13:
	cmp 	x25, #6
	b.cc	.Lp256_scalar_mul_base_core$14
	ldr 	x0, [sp, #48]
	ldr 	x1, [sp, #56]
	ldr 	x3, [sp, #64]
	ldr 	x2, [sp, #72]
	lsl 	x4, x0, #1
	str 	x4, [sp, #80]
	lsl 	x4, x1, #1
	lsr 	x13, x0, #63
	orr 	x4, x4, x13
	str 	x4, [sp, #88]
	lsl 	x5, x3, #1
	lsr 	x13, x1, #63
	orr 	x1, x5, x13
	str 	x1, [sp, #96]
	lsl 	x5, x2, #1
	lsr 	x13, x3, #63
	orr 	x5, x5, x13
	str 	x5, [sp, #104]
	lsr 	x0, x2, #63
	str 	x0, [sp, #112]
	movz	x0, #0
	b   	.Lp256_scalar_mul_base_core$8
.Lp256_scalar_mul_base_core$9:
	ldr 	x3, [sp, #80]
	ldr 	x4, [sp, #88]
	ldr 	x5, [sp, #96]
	ldr 	x6, [sp, #104]
	ldr 	x7, [sp, #112]
	and 	x2, x3, #127
	lsr 	x1, x2, #6
	and 	x1, x1, #1
	neg 	x8, x1
	eor 	x2, x2, x8
	and 	x2, x2, #127
	add 	x2, x2, #1
	lsr 	x2, x2, #1
	neg 	x13, x2
	orr 	x8, x2, x13
	asr 	x8, x8, #63
	str 	x8, [sp, #40]
	lsr 	x3, x3, #12
	lsl 	x13, x4, #52
	orr 	x3, x3, x13
	str 	x3, [sp, #80]
	lsr 	x4, x4, #12
	lsl 	x13, x5, #52
	orr 	x4, x4, x13
	str 	x4, [sp, #88]
	lsr 	x3, x5, #12
	lsl 	x13, x6, #52
	orr 	x3, x3, x13
	str 	x3, [sp, #96]
	lsr 	x5, x6, #12
	lsl 	x13, x7, #52
	orr 	x5, x5, x13
	str 	x5, [sp, #104]
	lsr 	x7, x7, #12
	str 	x7, [sp, #112]
	ldr 	x4, [sp, #32]
	lsl 	x15, x0, #11
	ldr 	x13, [sp, #24]
	add 	x15, x13, x15
	add 	x3, x4, #192
	add 	x4, x4, #224
	bl  	.Lp256_booth_scan_row$1
.Lp256_scalar_mul_base_core$12:
	ldr 	x25, [sp, #32]
	sub 	sp, sp, #16
	bl  	.Lp256_rcb_madd_ct$1
.Lp256_scalar_mul_base_core$11:
	add 	sp, sp, #16
	ldr 	x4, [sp, #32]
	ldr 	x1, [sp, #40]
	bl  	.Lp256_cselect_acc_nxt$1
.Lp256_scalar_mul_base_core$10:
	add 	x0, x0, #1
.Lp256_scalar_mul_base_core$8:
	cmp 	x0, #22
	b.cc	.Lp256_scalar_mul_base_core$9
	ldr 	x0, [sp, #32]
	add 	x7, x0, #256
	add 	x5, x0, #64
	bl  	.Lp256_fp_from_mont_mem$1
.Lp256_scalar_mul_base_core$7:
	movz	x13, #65535
	movk	x13, #65535, lsl #16
	movk	x13, #65535, lsl #32
	movk	x13, #16383, lsl #48
	str 	x13, [sp, #80]
	movz	x13, #65535
	movk	x13, #65535, lsl #16
	movk	x13, #3, lsl #32
	str 	x13, [sp, #88]
	movz	x13, #0
	str 	x13, [sp, #96]
	movz	x13, #64
	movk	x13, #65472, lsl #32
	movk	x13, #16383, lsl #48
	str 	x13, [sp, #104]
	movz	x13, #255
	str 	x13, [sp, #112]
	ldr 	x6, [sp, #32]
	add 	x0, sp, #80
	movz	x1, #65535
	movk	x1, #65535, lsl #16
	movk	x1, #65535, lsl #32
	movk	x1, #16383, lsl #48
	add 	x7, x6, #288
	add 	x5, x6, #256
	sub 	sp, sp, #400
	bl  	.Lp256_sg62_inv_mem$1
.Lp256_scalar_mul_base_core$6:
	add 	sp, sp, #400
	ldr 	x0, [sp, #32]
	ldr 	x1, [sp, #8]
	mov 	x7, x0
	add 	x5, x0, #288
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_scalar_mul_base_core$5:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_scalar_mul_base_core$4:
	ldr 	x0, [sp, #32]
	ldr 	x1, [sp, #16]
	add 	x7, x0, #32
	add 	x5, x0, #288
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_scalar_mul_base_core$3:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_scalar_mul_base_core$2:
	ldr 	x30, [sp]
	ret
.Lp256_cselect_acc_nxt$1:
	ldr 	x6, [x4]
	ldr 	x10, [x4, #96]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4]
	ldr 	x6, [x4, #8]
	ldr 	x10, [x4, #104]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #8]
	ldr 	x6, [x4, #16]
	ldr 	x10, [x4, #112]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #16]
	ldr 	x6, [x4, #24]
	ldr 	x10, [x4, #120]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #24]
	ldr 	x6, [x4, #32]
	ldr 	x10, [x4, #128]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #32]
	ldr 	x6, [x4, #40]
	ldr 	x10, [x4, #136]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #40]
	ldr 	x6, [x4, #48]
	ldr 	x10, [x4, #144]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #48]
	ldr 	x6, [x4, #56]
	ldr 	x10, [x4, #152]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #56]
	ldr 	x6, [x4, #64]
	ldr 	x10, [x4, #160]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #64]
	ldr 	x6, [x4, #72]
	ldr 	x10, [x4, #168]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #72]
	ldr 	x6, [x4, #80]
	ldr 	x10, [x4, #176]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #80]
	ldr 	x6, [x4, #88]
	ldr 	x10, [x4, #184]
	eor 	x13, x6, x10
	and 	x13, x13, x1
	eor 	x6, x6, x13
	str 	x6, [x4, #88]
	ret
.Lp256_booth_scan_row$1:
	movz	x5, #0
	movz	x6, #0
	movz	x7, #0
	movz	x8, #0
	movz	x9, #0
	movz	x10, #0
	movz	x11, #0
	movz	x12, #0
	movz	x13, #0
	b   	.Lp256_booth_scan_row$2
.Lp256_booth_scan_row$3:
	add 	x14, x13, #1
	eor 	x14, x14, x2
	neg 	x16, x14
	orr 	x14, x14, x16
	asr 	x14, x14, #63
	mvn 	x14, x14
	ldr 	x16, [x15]
	and 	x16, x16, x14
	orr 	x5, x5, x16
	ldr 	x16, [x15, #8]
	and 	x16, x16, x14
	orr 	x6, x6, x16
	ldr 	x16, [x15, #16]
	and 	x16, x16, x14
	orr 	x7, x7, x16
	ldr 	x16, [x15, #24]
	and 	x16, x16, x14
	orr 	x8, x8, x16
	ldr 	x16, [x15, #32]
	and 	x16, x16, x14
	orr 	x9, x9, x16
	ldr 	x16, [x15, #40]
	and 	x16, x16, x14
	orr 	x10, x10, x16
	ldr 	x16, [x15, #48]
	and 	x16, x16, x14
	orr 	x11, x11, x16
	ldr 	x16, [x15, #56]
	and 	x16, x16, x14
	orr 	x12, x12, x16
	add 	x15, x15, #64
	add 	x13, x13, #1
.Lp256_booth_scan_row$2:
	cmp 	x13, #32
	b.cc	.Lp256_booth_scan_row$3
	str 	x5, [x3]
	str 	x6, [x3, #8]
	str 	x7, [x3, #16]
	str 	x8, [x3, #24]
	orr 	x6, x9, x10
	orr 	x6, x6, x11
	orr 	x6, x6, x12
	neg 	x13, x6
	orr 	x2, x6, x13
	asr 	x2, x2, #63
	movn	x3, #0
	movz	x7, #65535
	movk	x7, #65535, lsl #16
	movz	x5, #0
	movz	x15, #1
	movk	x15, #65535, lsl #32
	movk	x15, #65535, lsl #48
	movz	x6, #1
	movn	x8, #0
	mvn 	x13, x9
	mvn 	x14, x10
	mvn 	x16, x11
	mvn 	x17, x12
	adds	x8, x8, x6
	adcs	x13, x3, x13
	adcs	x14, x7, x14
	adcs	x16, x5, x16
	adc 	x17, x15, x17
	and 	x13, x13, x2
	and 	x14, x14, x2
	and 	x16, x16, x2
	and 	x17, x17, x2
	neg 	x6, x1
	eor 	x13, x9, x13
	and 	x13, x13, x6
	eor 	x9, x9, x13
	eor 	x13, x10, x14
	and 	x13, x13, x6
	eor 	x10, x10, x13
	eor 	x13, x11, x16
	and 	x13, x13, x6
	eor 	x11, x11, x13
	eor 	x13, x12, x17
	and 	x13, x13, x6
	eor 	x12, x12, x13
	str 	x9, [x4]
	str 	x10, [x4, #8]
	str 	x11, [x4, #16]
	str 	x12, [x4, #24]
	ret
.Lp256_rcb_dbl_ct$1:
	str 	x30, [sp]
	str 	x0, [sp, #8]
	movz	x13, #48607
	movk	x13, #10692, lsl #16
	movk	x13, #57186, lsl #32
	movk	x13, #55452, lsl #48
	str 	x13, [x0, #96]
	movz	x13, #12432
	movk	x13, #30852, lsl #16
	movk	x13, #1485, lsl #32
	movk	x13, #44272, lsl #48
	str 	x13, [x0, #104]
	movz	x13, #11990
	movk	x13, #63265, lsl #16
	movk	x13, #8363, lsl #32
	movk	x13, #58786, lsl #48
	str 	x13, [x0, #112]
	movz	x13, #18484
	movk	x13, #1159, lsl #16
	movk	x13, #1565, lsl #32
	movk	x13, #56368, lsl #48
	str 	x13, [x0, #120]
	add 	x1, x0, #608
	mov 	x7, x0
	mov 	x5, x0
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$48:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$47:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #640
	add 	x7, x0, #32
	add 	x5, x0, #32
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$46:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$45:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #672
	add 	x7, x0, #64
	add 	x5, x0, #64
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$44:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$43:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #704
	mov 	x7, x0
	add 	x5, x0, #32
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$42:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$41:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #704
	add 	x5, x0, #704
	add 	x15, x0, #704
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$40:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #736
	mov 	x7, x0
	add 	x5, x0, #64
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$39:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$38:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #736
	add 	x5, x0, #736
	add 	x15, x0, #736
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$37:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #768
	add 	x7, x0, #96
	add 	x5, x0, #672
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$36:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$35:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #800
	add 	x5, x0, #736
	add 	x15, x0, #768
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$34:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #1056
	add 	x5, x0, #800
	add 	x15, x0, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$33:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #800
	add 	x5, x0, #1056
	add 	x15, x0, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$32:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #832
	add 	x5, x0, #640
	add 	x15, x0, #800
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$31:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #864
	add 	x5, x0, #640
	add 	x15, x0, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$30:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #896
	add 	x7, x0, #96
	add 	x5, x0, #736
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$29:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$28:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #1056
	add 	x5, x0, #672
	add 	x15, x0, #672
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$27:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #928
	add 	x5, x0, #1056
	add 	x15, x0, #672
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$26:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #960
	add 	x5, x0, #896
	add 	x15, x0, #928
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$25:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #960
	add 	x5, x0, #960
	add 	x15, x0, #608
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$24:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #1056
	add 	x5, x0, #960
	add 	x15, x0, #960
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$23:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #960
	add 	x5, x0, #1056
	add 	x15, x0, #960
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$22:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #1056
	add 	x5, x0, #608
	add 	x15, x0, #608
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$21:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #992
	add 	x5, x0, #1056
	add 	x15, x0, #608
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$20:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #992
	add 	x5, x0, #992
	add 	x15, x0, #928
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$19:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #1024
	add 	x7, x0, #32
	add 	x5, x0, #64
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$18:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$17:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #1024
	add 	x5, x0, #1024
	add 	x15, x0, #1024
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$16:
	ldr 	x0, [sp, #8]
	mov 	x1, x0
	add 	x7, x0, #864
	add 	x5, x0, #704
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$15:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$14:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #1056
	add 	x7, x0, #1024
	add 	x5, x0, #960
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$13:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$12:
	ldr 	x0, [sp, #8]
	mov 	x7, x0
	mov 	x5, x0
	add 	x15, x0, #1056
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_dbl_ct$11:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #32
	add 	x7, x0, #864
	add 	x5, x0, #832
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$10:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$9:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #1056
	add 	x7, x0, #992
	add 	x5, x0, #960
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$8:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$7:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #32
	add 	x5, x0, #32
	add 	x15, x0, #1056
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$6:
	ldr 	x0, [sp, #8]
	add 	x1, x0, #64
	add 	x7, x0, #1024
	add 	x5, x0, #640
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_dbl_ct$5:
	add 	sp, sp, #288
	add 	x2, x0, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_dbl_ct$4:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #64
	add 	x5, x0, #64
	add 	x15, x0, #64
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$3:
	ldr 	x0, [sp, #8]
	add 	x7, x0, #64
	add 	x5, x0, #64
	add 	x15, x0, #64
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_dbl_ct$2:
	ldr 	x30, [sp]
	ret
.Lp256_rcb_madd_ct$1:
	str 	x30, [sp]
	str 	x25, [sp, #8]
	movz	x13, #48607
	movk	x13, #10692, lsl #16
	movk	x13, #57186, lsl #32
	movk	x13, #55452, lsl #48
	str 	x13, [x25, #1056]
	movz	x13, #12432
	movk	x13, #30852, lsl #16
	movk	x13, #1485, lsl #32
	movk	x13, #44272, lsl #48
	str 	x13, [x25, #1064]
	movz	x13, #11990
	movk	x13, #63265, lsl #16
	movk	x13, #8363, lsl #32
	movk	x13, #58786, lsl #48
	str 	x13, [x25, #1072]
	movz	x13, #18484
	movk	x13, #1159, lsl #16
	movk	x13, #1565, lsl #32
	movk	x13, #56368, lsl #48
	str 	x13, [x25, #1080]
	add 	x1, x25, #608
	mov 	x7, x25
	add 	x5, x25, #192
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$50:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$49:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #640
	add 	x7, x25, #32
	add 	x5, x25, #224
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$48:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$47:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #672
	add 	x5, x4, #192
	add 	x15, x4, #224
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$46:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #704
	mov 	x5, x4
	add 	x15, x4, #32
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$45:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #672
	add 	x7, x25, #672
	add 	x5, x25, #704
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$44:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$43:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #704
	add 	x5, x4, #608
	add 	x15, x4, #640
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$42:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #672
	add 	x5, x4, #672
	add 	x15, x4, #704
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$41:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #704
	add 	x7, x25, #224
	add 	x5, x25, #64
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$40:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$39:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #704
	add 	x5, x4, #704
	add 	x15, x4, #32
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$38:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #736
	add 	x7, x25, #192
	add 	x5, x25, #64
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$37:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$36:
	ldr 	x15, [sp, #8]
	add 	x7, x15, #736
	add 	x5, x15, #736
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$35:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #768
	add 	x7, x25, #1056
	add 	x5, x25, #64
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$34:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$33:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #800
	add 	x5, x4, #736
	add 	x15, x4, #768
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$32:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #1024
	add 	x5, x4, #800
	add 	x15, x4, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$31:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #800
	add 	x5, x4, #1024
	add 	x15, x4, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$30:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #832
	add 	x5, x4, #640
	add 	x15, x4, #800
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$29:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #864
	add 	x5, x4, #640
	add 	x15, x4, #800
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$28:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #896
	add 	x7, x25, #1056
	add 	x5, x25, #736
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$27:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$26:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #1024
	add 	x5, x4, #64
	add 	x15, x4, #64
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$25:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #928
	add 	x5, x4, #1024
	add 	x15, x4, #64
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$24:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #960
	add 	x5, x4, #896
	add 	x15, x4, #928
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$23:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #960
	add 	x5, x4, #960
	add 	x15, x4, #608
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$22:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #1024
	add 	x5, x4, #960
	add 	x15, x4, #960
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$21:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #960
	add 	x5, x4, #1024
	add 	x15, x4, #960
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$20:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #1024
	add 	x5, x4, #608
	add 	x15, x4, #608
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$19:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #992
	add 	x5, x4, #1024
	add 	x15, x4, #608
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$18:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #992
	add 	x5, x4, #992
	add 	x15, x4, #928
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$17:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #96
	add 	x7, x25, #672
	add 	x5, x25, #864
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$16:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$15:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #1024
	add 	x7, x25, #704
	add 	x5, x25, #960
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$14:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$13:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #96
	add 	x5, x4, #96
	add 	x15, x4, #1024
	bl  	.Lp256_fp_sub_mem$1
.Lp256_rcb_madd_ct$12:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #128
	add 	x7, x25, #864
	add 	x5, x25, #832
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$11:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$10:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #1024
	add 	x7, x25, #992
	add 	x5, x25, #960
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$9:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$8:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #128
	add 	x5, x4, #128
	add 	x15, x4, #1024
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$7:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #160
	add 	x7, x25, #704
	add 	x5, x25, #832
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$6:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$5:
	ldr 	x25, [sp, #8]
	add 	x1, x25, #1024
	add 	x7, x25, #672
	add 	x5, x25, #992
	add 	x2, x25, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_rcb_madd_ct$4:
	add 	sp, sp, #288
	add 	x2, x25, #544
	bl  	.Lp256_fp_mont_reduce512_mem$1
.Lp256_rcb_madd_ct$3:
	ldr 	x4, [sp, #8]
	add 	x7, x4, #160
	add 	x5, x4, #160
	add 	x15, x4, #1024
	bl  	.Lp256_fp_add_mem$1
.Lp256_rcb_madd_ct$2:
	ldr 	x30, [sp]
	ret
.Lp256_sg62_inv_mem$1:
	str 	x30, [sp]
	str 	x7, [sp, #8]
	str 	x6, [sp, #16]
	str 	x1, [sp, #24]
	ldr 	x13, [x0]
	str 	x13, [sp, #80]
	str 	x13, [sp, #40]
	ldr 	x13, [x0, #8]
	str 	x13, [sp, #88]
	str 	x13, [sp, #48]
	ldr 	x13, [x0, #16]
	str 	x13, [sp, #96]
	str 	x13, [sp, #56]
	ldr 	x13, [x0, #24]
	str 	x13, [sp, #104]
	str 	x13, [sp, #64]
	ldr 	x13, [x0, #32]
	str 	x13, [sp, #112]
	str 	x13, [sp, #72]
	ldr 	x0, [x5]
	ldr 	x1, [x5, #8]
	ldr 	x2, [x5, #16]
	ldr 	x3, [x5, #24]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	and 	x13, x0, x5
	str 	x13, [sp, #120]
	lsr 	x13, x0, #62
	lsl 	x0, x1, #2
	orr 	x13, x13, x0
	and 	x13, x13, x5
	str 	x13, [sp, #128]
	lsr 	x13, x1, #60
	lsl 	x0, x2, #4
	orr 	x13, x13, x0
	and 	x13, x13, x5
	str 	x13, [sp, #136]
	lsr 	x13, x2, #58
	lsl 	x0, x3, #6
	orr 	x13, x13, x0
	and 	x13, x13, x5
	str 	x13, [sp, #144]
	lsr 	x13, x3, #56
	str 	x13, [sp, #152]
	movz	x8, #0
	str 	x8, [sp, #200]
	str 	x8, [sp, #160]
	str 	x8, [sp, #208]
	str 	x8, [sp, #168]
	str 	x8, [sp, #216]
	str 	x8, [sp, #176]
	str 	x8, [sp, #224]
	str 	x8, [sp, #184]
	str 	x8, [sp, #232]
	str 	x8, [sp, #192]
	movz	x13, #1
	str 	x13, [sp, #160]
	movn	x9, #0
	movz	x0, #0
	b   	.Lp256_sg62_inv_mem$5
.Lp256_sg62_inv_mem$6:
	ldr 	x11, [sp, #40]
	ldr 	x6, [sp, #120]
	ldr 	x1, [sp, #16]
	add 	x1, x1, #1120
	bl  	.Lp256_sg62_divsteps_half$1
.Lp256_sg62_inv_mem$11:
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1120
	ldr 	x1, [x3]
	ldr 	x2, [x3, #8]
	ldr 	x4, [x3, #16]
	ldr 	x3, [x3, #24]
	ldr 	x5, [sp, #232]
	asr 	x5, x5, #63
	ldr 	x13, [sp, #192]
	asr 	x6, x13, #63
	ldr 	x7, [sp, #200]
	ldr 	x13, [sp, #160]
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
	mul 	x11, x2, x13
	add 	x6, x6, x11
	mul 	x6, x6, x8
	add 	x6, x6, x12
	and 	x6, x6, x10
	mul 	x4, x4, x7
	mul 	x11, x3, x13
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
	bl  	.Lp256_sg62_de_step_mod$1
.Lp256_sg62_inv_mem$10:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #320
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1120
	ldr 	x3, [x4]
	ldr 	x4, [x4, #8]
	bl  	.Lp256_sg62_fg_step$1
.Lp256_sg62_inv_mem$9:
	add 	x4, sp, #200
	add 	x5, sp, #160
	add 	x6, sp, #80
	add 	x7, sp, #280
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1120
	ldr 	x1, [x3, #16]
	ldr 	x2, [x3, #24]
	ldr 	x3, [sp, #32]
	bl  	.Lp256_sg62_de_step_mod$1
.Lp256_sg62_inv_mem$8:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #240
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1120
	ldr 	x3, [x4, #16]
	ldr 	x4, [x4, #24]
	bl  	.Lp256_sg62_fg_step$1
.Lp256_sg62_inv_mem$7:
	ldr 	x13, [sp, #360]
	str 	x13, [sp, #200]
	ldr 	x13, [sp, #280]
	str 	x13, [sp, #160]
	ldr 	x13, [sp, #320]
	str 	x13, [sp, #40]
	ldr 	x13, [sp, #240]
	str 	x13, [sp, #120]
	ldr 	x13, [sp, #368]
	str 	x13, [sp, #208]
	ldr 	x13, [sp, #288]
	str 	x13, [sp, #168]
	ldr 	x13, [sp, #328]
	str 	x13, [sp, #48]
	ldr 	x13, [sp, #248]
	str 	x13, [sp, #128]
	ldr 	x13, [sp, #376]
	str 	x13, [sp, #216]
	ldr 	x13, [sp, #296]
	str 	x13, [sp, #176]
	ldr 	x13, [sp, #336]
	str 	x13, [sp, #56]
	ldr 	x13, [sp, #256]
	str 	x13, [sp, #136]
	ldr 	x13, [sp, #384]
	str 	x13, [sp, #224]
	ldr 	x13, [sp, #304]
	str 	x13, [sp, #184]
	ldr 	x13, [sp, #344]
	str 	x13, [sp, #64]
	ldr 	x13, [sp, #264]
	str 	x13, [sp, #144]
	ldr 	x13, [sp, #392]
	str 	x13, [sp, #232]
	ldr 	x13, [sp, #312]
	str 	x13, [sp, #192]
	ldr 	x13, [sp, #352]
	str 	x13, [sp, #72]
	ldr 	x13, [sp, #272]
	str 	x13, [sp, #152]
	add 	x0, x0, #1
.Lp256_sg62_inv_mem$5:
	cmp 	x0, #9
	b.cc	.Lp256_sg62_inv_mem$6
	ldr 	x11, [sp, #40]
	ldr 	x6, [sp, #120]
	ldr 	x1, [sp, #16]
	add 	x1, x1, #1120
	bl  	.Lp256_sg62_divsteps_half$1
.Lp256_sg62_inv_mem$4:
	ldr 	x1, [sp, #16]
	add 	x3, x1, #1120
	ldr 	x1, [x3]
	ldr 	x2, [x3, #8]
	ldr 	x0, [sp, #232]
	asr 	x5, x0, #63
	ldr 	x13, [sp, #192]
	asr 	x6, x13, #63
	ldr 	x3, [sp, #200]
	ldr 	x13, [sp, #160]
	ldr 	x8, [sp, #24]
	movz	x10, #65535
	movk	x10, #65535, lsl #16
	movk	x10, #65535, lsl #32
	movk	x10, #16383, lsl #48
	and 	x0, x1, x5
	and 	x12, x2, x6
	add 	x12, x12, x0
	mul 	x6, x1, x3
	mul 	x0, x2, x13
	add 	x6, x6, x0
	mul 	x6, x6, x8
	add 	x6, x6, x12
	and 	x6, x6, x10
	sub 	x3, x12, x6
	add 	x4, sp, #200
	add 	x5, sp, #160
	add 	x6, sp, #80
	add 	x7, sp, #360
	bl  	.Lp256_sg62_de_step_mod$1
.Lp256_sg62_inv_mem$3:
	add 	x1, sp, #40
	add 	x2, sp, #120
	add 	x7, sp, #320
	ldr 	x3, [sp, #16]
	add 	x4, x3, #1120
	ldr 	x3, [x4]
	ldr 	x4, [x4, #8]
	bl  	.Lp256_sg62_fg_step$1
.Lp256_sg62_inv_mem$2:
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
	and 	x13, x8, x2
	add 	x11, x3, x13
	and 	x3, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #88]
	and 	x13, x8, x2
	add 	x11, x11, x4
	add 	x11, x11, x13
	and 	x4, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #96]
	and 	x13, x8, x2
	add 	x11, x11, x6
	add 	x11, x11, x13
	and 	x6, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #104]
	and 	x13, x8, x2
	add 	x11, x11, x7
	add 	x11, x11, x13
	and 	x7, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #112]
	and 	x13, x8, x2
	add 	x0, x0, x11
	add 	x0, x0, x13
	asr 	x1, x1, #63
	neg 	x11, x3
	and 	x2, x11, x5
	asr 	x11, x11, #63
	sub 	x11, x11, x4
	and 	x8, x11, x5
	asr 	x11, x11, #63
	sub 	x11, x11, x6
	and 	x9, x11, x5
	asr 	x11, x11, #63
	sub 	x11, x11, x7
	and 	x10, x11, x5
	asr 	x11, x11, #63
	sub 	x11, x11, x0
	eor 	x13, x3, x2
	and 	x13, x13, x1
	eor 	x3, x3, x13
	eor 	x13, x4, x8
	and 	x13, x13, x1
	eor 	x4, x4, x13
	eor 	x13, x6, x9
	and 	x13, x13, x1
	eor 	x6, x6, x13
	eor 	x13, x7, x10
	and 	x13, x13, x1
	eor 	x7, x7, x13
	eor 	x13, x0, x11
	and 	x13, x13, x1
	eor 	x0, x0, x13
	asr 	x2, x0, #63
	ldr 	x8, [sp, #80]
	and 	x13, x8, x2
	add 	x11, x3, x13
	and 	x3, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #88]
	and 	x13, x8, x2
	add 	x11, x11, x4
	add 	x11, x11, x13
	and 	x4, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #96]
	and 	x13, x8, x2
	add 	x11, x11, x6
	add 	x11, x11, x13
	and 	x6, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #104]
	and 	x13, x8, x2
	add 	x11, x11, x7
	add 	x11, x11, x13
	and 	x7, x11, x5
	lsr 	x11, x11, #62
	ldr 	x8, [sp, #112]
	and 	x13, x8, x2
	add 	x0, x0, x11
	add 	x0, x0, x13
	lsl 	x13, x4, #62
	orr 	x1, x3, x13
	lsr 	x2, x4, #2
	lsl 	x13, x6, #60
	orr 	x2, x2, x13
	lsr 	x3, x6, #4
	lsl 	x13, x7, #58
	orr 	x3, x3, x13
	lsr 	x4, x7, #6
	lsl 	x13, x0, #56
	orr 	x4, x4, x13
	ldr 	x7, [sp, #8]
	str 	x1, [x7]
	str 	x2, [x7, #8]
	str 	x3, [x7, #16]
	str 	x4, [x7, #24]
	ldr 	x30, [sp]
	ret
.Lp256_sg62_fg_step$1:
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
	adc 	x10, x6, x10
	lsr 	x6, x8, #62
	lsl 	x13, x10, #2
	orr 	x6, x6, x13
	asr 	x8, x10, #62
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
	adds	x6, x6, x11
	adc 	x8, x8, x10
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
	adds	x6, x6, x11
	adc 	x8, x8, x10
	and 	x10, x6, x5
	str 	x10, [x7]
	lsr 	x6, x6, #62
	lsl 	x13, x8, #2
	orr 	x6, x6, x13
	asr 	x8, x8, #62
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
	lsl 	x13, x8, #2
	orr 	x6, x6, x13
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
	lsl 	x13, x8, #2
	orr 	x6, x6, x13
	asr 	x8, x8, #62
	ldr 	x10, [x1, #32]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x1, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x1, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x1, x1, #32
	add 	x13, x13, x1
	lsr 	x1, x12, #32
	add 	x13, x13, x1
	add 	x13, x13, x15
	asr 	x12, x3, #63
	asr 	x1, x10, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	and 	x1, x3, x1
	sub 	x10, x10, x1
	adds	x6, x6, x11
	adc 	x8, x8, x10
	ldr 	x10, [x2, #32]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x4, x11
	lsr 	x13, x4, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x3, x12, x14
	mul 	x1, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x3, #32
	and 	x17, x1, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x3, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x1, x1, #32
	add 	x13, x13, x1
	lsr 	x1, x12, #32
	add 	x13, x13, x1
	add 	x13, x13, x15
	asr 	x12, x4, #63
	asr 	x1, x10, #63
	and 	x10, x10, x12
	sub 	x10, x13, x10
	and 	x1, x4, x1
	sub 	x10, x10, x1
	adds	x6, x6, x11
	adc 	x8, x8, x10
	and 	x10, x6, x5
	str 	x10, [x7, #24]
	lsr 	x6, x6, #62
	lsl 	x13, x8, #2
	orr 	x6, x6, x13
	str 	x6, [x7, #32]
	ret
.Lp256_sg62_de_step_mod$1:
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
	lsl 	x13, x10, #2
	orr 	x11, x11, x13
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
	adc 	x13, x10, x12
	and 	x10, x11, x8
	str 	x10, [x7]
	lsr 	x10, x11, #62
	lsl 	x16, x13, #2
	orr 	x10, x10, x16
	asr 	x11, x13, #62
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
	and 	x12, x10, x8
	str 	x12, [x7, #8]
	lsr 	x10, x10, #62
	lsl 	x13, x11, #2
	orr 	x10, x10, x13
	asr 	x11, x11, #62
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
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
	adds	x10, x10, x16
	adc 	x11, x11, x12
	and 	x12, x10, x8
	str 	x12, [x7, #16]
	lsr 	x10, x10, #62
	lsl 	x13, x11, #2
	orr 	x10, x10, x13
	asr 	x11, x11, #62
	ldr 	x12, [x4, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x4, x1, x16
	lsr 	x13, x1, #32
	and 	x14, x12, x16
	lsr 	x15, x12, #32
	mul 	x17, x4, x14
	mul 	x4, x4, x15
	mul 	x14, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x17, #32
	and 	x20, x4, x16
	add 	x13, x13, x20
	and 	x20, x14, x16
	add 	x13, x13, x20
	and 	x16, x17, x16
	lsl 	x17, x13, #32
	orr 	x16, x16, x17
	lsr 	x13, x13, #32
	lsr 	x4, x4, #32
	add 	x13, x13, x4
	lsr 	x4, x14, #32
	add 	x13, x13, x4
	add 	x13, x13, x15
	asr 	x14, x1, #63
	asr 	x4, x12, #63
	and 	x12, x12, x14
	sub 	x13, x13, x12
	and 	x1, x1, x4
	sub 	x12, x13, x1
	adds	x10, x10, x16
	adc 	x11, x11, x12
	ldr 	x12, [x5, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x4, x2, x16
	lsr 	x13, x2, #32
	and 	x14, x12, x16
	lsr 	x15, x12, #32
	mul 	x17, x4, x14
	mul 	x1, x4, x15
	mul 	x5, x13, x14
	mul 	x15, x13, x15
	lsr 	x4, x17, #32
	and 	x13, x1, x16
	add 	x13, x4, x13
	and 	x4, x5, x16
	add 	x13, x13, x4
	and 	x4, x17, x16
	lsl 	x17, x13, #32
	orr 	x16, x4, x17
	lsr 	x13, x13, #32
	lsr 	x1, x1, #32
	add 	x13, x13, x1
	lsr 	x1, x5, #32
	add 	x13, x13, x1
	add 	x13, x13, x15
	asr 	x14, x2, #63
	asr 	x1, x12, #63
	and 	x12, x12, x14
	sub 	x13, x13, x12
	and 	x1, x2, x1
	sub 	x12, x13, x1
	adds	x10, x10, x16
	adc 	x11, x11, x12
	ldr 	x6, [x6, #32]
	movz	x16, #65535
	movk	x16, #65535, lsl #16
	and 	x4, x3, x16
	lsr 	x13, x3, #32
	and 	x12, x6, x16
	lsr 	x15, x6, #32
	mul 	x14, x4, x12
	mul 	x1, x4, x15
	mul 	x5, x13, x12
	mul 	x15, x13, x15
	lsr 	x4, x14, #32
	and 	x13, x1, x16
	add 	x13, x4, x13
	and 	x4, x5, x16
	add 	x13, x13, x4
	and 	x4, x14, x16
	lsl 	x17, x13, #32
	orr 	x16, x4, x17
	lsr 	x13, x13, #32
	lsr 	x1, x1, #32
	add 	x13, x13, x1
	lsr 	x1, x5, #32
	add 	x13, x13, x1
	add 	x13, x13, x15
	asr 	x12, x3, #63
	and 	x1, x6, x12
	sub 	x12, x13, x1
	adds	x6, x10, x16
	adc 	x10, x11, x12
	and 	x12, x6, x8
	str 	x12, [x7, #24]
	lsr 	x6, x6, #62
	lsl 	x13, x10, #2
	orr 	x6, x6, x13
	str 	x6, [x7, #32]
	ret
.Lp256_sg62_divsteps_half$1:
	movz	x12, #1
	movz	x13, #0
	movz	x2, #0
	movz	x3, #1
	movz	x4, #1
	movz	x5, #0
	b   	.Lp256_sg62_divsteps_half$2
.Lp256_sg62_divsteps_half$3:
	and 	x8, x6, x4
	lsr 	x7, x9, #63
	and 	x17, x7, x8
	neg 	x7, x17
	neg 	x10, x8
	mvn 	x8, x7
	and 	x10, x10, x8
	mov 	x16, x11
	mov 	x14, x2
	mov 	x15, x3
	eor 	x9, x9, x7
	sub 	x9, x9, x4
	and 	x17, x16, x8
	and 	x2, x6, x7
	orr 	x11, x17, x2
	and 	x17, x16, x10
	and 	x2, x16, x7
	add 	x6, x6, x17
	sub 	x6, x6, x2
	lsr 	x6, x6, #1
	and 	x17, x12, x10
	and 	x2, x12, x7
	add 	x3, x14, x17
	sub 	x2, x3, x2
	and 	x17, x13, x10
	and 	x3, x13, x7
	add 	x10, x15, x17
	sub 	x3, x10, x3
	and 	x17, x12, x8
	and 	x10, x14, x7
	orr 	x12, x17, x10
	lsl 	x12, x12, #1
	and 	x13, x13, x8
	and 	x10, x15, x7
	orr 	x13, x13, x10
	lsl 	x13, x13, #1
	add 	x5, x5, #1
.Lp256_sg62_divsteps_half$2:
	cmp 	x5, #62
	b.cc	.Lp256_sg62_divsteps_half$3
	str 	x12, [x1]
	str 	x13, [x1, #8]
	str 	x2, [x1, #16]
	str 	x3, [x1, #24]
	ret
.Lp256_fn_add_mem$1:
	ldr 	x4, [x5]
	ldr 	x8, [x5, #8]
	ldr 	x6, [x5, #16]
	ldr 	x0, [x5, #24]
	ldr 	x12, [x15]
	ldr 	x13, [x15, #8]
	ldr 	x1, [x15, #16]
	ldr 	x2, [x15, #24]
	movz	x3, #0
	adds	x4, x4, x12
	adcs	x8, x8, x13
	adcs	x6, x6, x1
	adcs	x0, x0, x2
	adc 	x5, x3, x3
	movz	x3, #0
	movz	x1, #1
	movn	x2, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x1, x2, x1
	adcs	x1, x4, x9
	adcs	x9, x8, x10
	adcs	x10, x6, x11
	adcs	x11, x0, x12
	adcs	x2, x5, x2
	adc 	x5, x3, x3
	neg 	x5, x5
	eor 	x13, x4, x1
	and 	x13, x13, x5
	eor 	x4, x4, x13
	eor 	x13, x8, x9
	and 	x13, x13, x5
	eor 	x8, x8, x13
	eor 	x13, x6, x10
	and 	x13, x13, x5
	eor 	x6, x6, x13
	eor 	x13, x0, x11
	and 	x13, x13, x5
	eor 	x0, x0, x13
	str 	x4, [x7]
	str 	x8, [x7, #8]
	str 	x6, [x7, #16]
	str 	x0, [x7, #24]
	ret
.Lp256_fn_mul_ws$1:
	str 	x30, [sp]
	str 	x1, [sp, #8]
	str 	x0, [sp, #16]
	add 	x2, x0, #544
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_fn_mul_ws$5:
	add 	sp, sp, #288
	ldr 	x0, [sp, #16]
	add 	x7, x0, #608
	add 	x2, x0, #544
	sub 	sp, sp, #48
	bl  	.Lp256_fn_mont_reduce512_mem$1
.Lp256_fn_mul_ws$4:
	add 	sp, sp, #48
	ldr 	x0, [sp, #16]
	movz	x13, #61090
	movk	x13, #48761, lsl #16
	movk	x13, #19605, lsl #32
	movk	x13, #33572, lsl #48
	str 	x13, [x0, #640]
	movz	x13, #28582
	movk	x13, #18877, lsl #16
	movk	x13, #31132, lsl #32
	movk	x13, #18073, lsl #48
	str 	x13, [x0, #648]
	movz	x13, #60505
	movk	x13, #11115, lsl #16
	movk	x13, #45625, lsl #32
	movk	x13, #10309, lsl #48
	str 	x13, [x0, #656]
	movz	x13, #22048
	movk	x13, #62425, lsl #16
	movk	x13, #11668, lsl #32
	movk	x13, #26337, lsl #48
	str 	x13, [x0, #664]
	add 	x2, x0, #544
	add 	x7, x0, #608
	add 	x5, x0, #640
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_mem$1
.Lp256_fn_mul_ws$3:
	add 	sp, sp, #288
	ldr 	x0, [sp, #16]
	ldr 	x7, [sp, #8]
	add 	x2, x0, #544
	sub 	sp, sp, #48
	bl  	.Lp256_fn_mont_reduce512_mem$1
.Lp256_fn_mul_ws$2:
	add 	sp, sp, #48
	ldr 	x30, [sp]
	ret
.Lp256_fn_mont_reduce512_mem$1:
	str 	x30, [sp]
	ldr 	x13, [x2]
	str 	x13, [sp, #8]
	ldr 	x13, [x2, #8]
	str 	x13, [sp, #16]
	ldr 	x13, [x2, #16]
	str 	x13, [sp, #24]
	ldr 	x13, [x2, #24]
	str 	x13, [sp, #32]
	add 	x0, sp, #8
	bl  	.Lp256_fn_red_step$1
.Lp256_fn_mont_reduce512_mem$5:
	bl  	.Lp256_fn_red_step$1
.Lp256_fn_mont_reduce512_mem$4:
	bl  	.Lp256_fn_red_step$1
.Lp256_fn_mont_reduce512_mem$3:
	bl  	.Lp256_fn_red_step$1
.Lp256_fn_mont_reduce512_mem$2:
	ldr 	x1, [sp, #8]
	ldr 	x3, [sp, #16]
	ldr 	x4, [sp, #24]
	ldr 	x5, [sp, #32]
	ldr 	x0, [x2, #32]
	ldr 	x6, [x2, #40]
	ldr 	x8, [x2, #48]
	ldr 	x9, [x2, #56]
	movz	x10, #0
	adds	x0, x1, x0
	adcs	x1, x3, x6
	adcs	x2, x4, x8
	adcs	x3, x5, x9
	adc 	x4, x10, x10
	movz	x8, #0
	movz	x6, #1
	movn	x5, #0
	movz	x9, #9553
	movk	x9, #64611, lsl #16
	movk	x9, #51906, lsl #32
	movk	x9, #62393, lsl #48
	mvn 	x9, x9
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	mvn 	x10, x10
	movn	x11, #0
	mvn 	x11, x11
	movz	x12, #0
	movk	x12, #65535, lsl #32
	movk	x12, #65535, lsl #48
	mvn 	x12, x12
	adds	x6, x5, x6
	adcs	x6, x0, x9
	adcs	x9, x1, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x4, x4, x5
	adc 	x4, x8, x8
	neg 	x4, x4
	eor 	x13, x0, x6
	and 	x13, x13, x4
	eor 	x0, x0, x13
	eor 	x13, x1, x9
	and 	x13, x13, x4
	eor 	x1, x1, x13
	eor 	x13, x2, x10
	and 	x13, x13, x4
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x4
	eor 	x5, x3, x13
	str 	x0, [x7]
	str 	x1, [x7, #8]
	str 	x2, [x7, #16]
	str 	x5, [x7, #24]
	ldr 	x30, [sp]
	ret
.Lp256_fn_red_step$1:
	ldr 	x1, [x0]
	ldr 	x3, [x0, #8]
	ldr 	x4, [x0, #16]
	ldr 	x5, [x0, #24]
	movz	x6, #48207
	movk	x6, #60928, lsl #16
	movk	x6, #51370, lsl #32
	movk	x6, #52433, lsl #48
	mul 	x6, x1, x6
	movz	x8, #0
	movz	x10, #9553
	movk	x10, #64611, lsl #16
	movk	x10, #51906, lsl #32
	movk	x10, #62393, lsl #48
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x6, x11
	lsr 	x13, x6, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x10, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x10, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x10, x10, #32
	add 	x10, x13, x10
	lsr 	x12, x12, #32
	add 	x10, x10, x12
	add 	x10, x10, x15
	adds	x1, x1, x11
	adc 	x1, x10, x8
	movz	x10, #40580
	movk	x10, #42775, lsl #16
	movk	x10, #64173, lsl #32
	movk	x10, #48358, lsl #48
	movz	x8, #0
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x6, x11
	lsr 	x13, x6, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x10, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x10, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x10, x10, #32
	add 	x10, x13, x10
	lsr 	x12, x12, #32
	add 	x10, x10, x12
	add 	x10, x10, x15
	adds	x12, x3, x11
	adc 	x10, x10, x8
	adds	x1, x12, x1
	adc 	x3, x10, x8
	movn	x10, #0
	movz	x8, #0
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x6, x11
	lsr 	x13, x6, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x10, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x10, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x11, x11, x17
	lsr 	x13, x13, #32
	lsr 	x10, x10, #32
	add 	x10, x13, x10
	lsr 	x12, x12, #32
	add 	x10, x10, x12
	add 	x10, x10, x15
	adds	x12, x4, x11
	adc 	x10, x10, x8
	adds	x3, x12, x3
	adc 	x4, x10, x8
	movz	x10, #0
	movk	x10, #65535, lsl #32
	movk	x10, #65535, lsl #48
	movz	x8, #0
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x6, x11
	lsr 	x13, x6, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x10, x12, x15
	mul 	x12, x13, x14
	mul 	x15, x13, x15
	lsr 	x13, x16, #32
	and 	x17, x10, x11
	add 	x13, x13, x17
	and 	x17, x12, x11
	add 	x13, x13, x17
	and 	x11, x16, x11
	lsl 	x17, x13, #32
	orr 	x6, x11, x17
	lsr 	x11, x13, #32
	lsr 	x10, x10, #32
	add 	x10, x11, x10
	lsr 	x11, x12, #32
	add 	x10, x10, x11
	add 	x10, x10, x15
	adds	x12, x5, x6
	adc 	x6, x10, x8
	adds	x4, x12, x4
	adc 	x5, x6, x8
	str 	x1, [x0]
	str 	x3, [x0, #8]
	str 	x4, [x0, #16]
	str 	x5, [x0, #24]
	ret
.Lp256_fp_sub_mem$1:
	ldr 	x4, [x5]
	ldr 	x11, [x5, #8]
	ldr 	x6, [x5, #16]
	ldr 	x1, [x5, #24]
	ldr 	x12, [x15]
	ldr 	x13, [x15, #8]
	ldr 	x2, [x15, #16]
	ldr 	x3, [x15, #24]
	movz	x8, #0
	movz	x5, #1
	movn	x9, #0
	mvn 	x12, x12
	mvn 	x13, x13
	mvn 	x2, x2
	mvn 	x3, x3
	adds	x9, x9, x5
	adcs	x4, x4, x12
	adcs	x9, x11, x13
	adcs	x2, x6, x2
	adcs	x3, x1, x3
	adc 	x1, x8, x8
	sub 	x1, x5, x1
	neg 	x1, x1
	movn	x14, #0
	and 	x14, x14, x1
	movz	x10, #65535
	movk	x10, #65535, lsl #16
	and 	x10, x10, x1
	movz	x5, #1
	movk	x5, #65535, lsl #32
	movk	x5, #65535, lsl #48
	and 	x5, x5, x1
	adds	x1, x4, x14
	adcs	x9, x9, x10
	adcs	x2, x2, x8
	adc 	x3, x3, x5
	str 	x1, [x7]
	str 	x9, [x7, #8]
	str 	x2, [x7, #16]
	str 	x3, [x7, #24]
	ret
.Lp256_fp_add_mem$1:
	ldr 	x4, [x5]
	ldr 	x8, [x5, #8]
	ldr 	x6, [x5, #16]
	ldr 	x5, [x5, #24]
	ldr 	x12, [x15]
	ldr 	x13, [x15, #8]
	ldr 	x3, [x15, #16]
	ldr 	x9, [x15, #24]
	movz	x10, #0
	adds	x1, x4, x12
	adcs	x2, x8, x13
	adcs	x3, x6, x3
	adcs	x4, x5, x9
	adc 	x5, x10, x10
	movz	x8, #0
	movz	x6, #1
	movn	x9, #0
	movn	x10, #0
	mvn 	x10, x10
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	mvn 	x11, x11
	movz	x12, #0
	mvn 	x12, x12
	movz	x13, #1
	movk	x13, #65535, lsl #32
	movk	x13, #65535, lsl #48
	mvn 	x13, x13
	adds	x6, x9, x6
	adcs	x6, x1, x10
	adcs	x10, x2, x11
	adcs	x11, x3, x12
	adcs	x12, x4, x13
	adcs	x5, x5, x9
	adc 	x5, x8, x8
	neg 	x5, x5
	eor 	x13, x1, x6
	and 	x13, x13, x5
	eor 	x13, x1, x13
	eor 	x16, x2, x10
	and 	x16, x16, x5
	eor 	x8, x2, x16
	eor 	x16, x3, x11
	and 	x16, x16, x5
	eor 	x6, x3, x16
	eor 	x16, x4, x12
	and 	x16, x16, x5
	eor 	x1, x4, x16
	str 	x13, [x7]
	str 	x8, [x7, #8]
	str 	x6, [x7, #16]
	str 	x1, [x7, #24]
	ret
.Lp256_fp_from_mont_mem$1:
	ldr 	x0, [x5]
	ldr 	x1, [x5, #8]
	ldr 	x2, [x5, #16]
	ldr 	x5, [x5, #24]
	lsl 	x3, x0, #32
	lsr 	x4, x0, #32
	mvn 	x6, x3
	mvn 	x8, x4
	movz	x10, #0
	movz	x9, #1
	movn	x11, #0
	adds	x9, x11, x9
	adcs	x6, x0, x6
	adc 	x0, x0, x8
	adds	x1, x1, x3
	adcs	x3, x2, x4
	adcs	x2, x5, x6
	adc 	x5, x0, x10
	lsl 	x0, x1, #32
	lsr 	x4, x1, #32
	mvn 	x6, x0
	mvn 	x8, x4
	movz	x10, #0
	movz	x9, #1
	movn	x11, #0
	adds	x9, x11, x9
	adcs	x6, x1, x6
	adc 	x1, x1, x8
	adds	x0, x3, x0
	adcs	x3, x2, x4
	adcs	x2, x5, x6
	adc 	x5, x1, x10
	lsl 	x1, x0, #32
	lsr 	x4, x0, #32
	mvn 	x6, x1
	mvn 	x8, x4
	movz	x10, #0
	movz	x9, #1
	movn	x11, #0
	adds	x9, x11, x9
	adcs	x6, x0, x6
	adc 	x0, x0, x8
	adds	x1, x3, x1
	adcs	x3, x2, x4
	adcs	x2, x5, x6
	adc 	x5, x0, x10
	lsl 	x0, x1, #32
	lsr 	x4, x1, #32
	mvn 	x6, x0
	mvn 	x8, x4
	movz	x10, #0
	movz	x9, #1
	movn	x11, #0
	adds	x9, x11, x9
	adcs	x6, x1, x6
	adc 	x8, x1, x8
	adds	x0, x3, x0
	adcs	x1, x2, x4
	adcs	x2, x5, x6
	adc 	x3, x8, x10
	movz	x4, #0
	movz	x8, #0
	movz	x5, #1
	movn	x6, #0
	movn	x10, #0
	mvn 	x10, x10
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	mvn 	x11, x11
	movz	x12, #0
	mvn 	x12, x12
	movz	x13, #1
	movk	x13, #65535, lsl #32
	movk	x13, #65535, lsl #48
	mvn 	x13, x13
	adds	x5, x6, x5
	adcs	x5, x0, x10
	adcs	x9, x1, x11
	adcs	x10, x2, x12
	adcs	x11, x3, x13
	adcs	x4, x4, x6
	adc 	x4, x8, x8
	neg 	x4, x4
	eor 	x13, x0, x5
	and 	x13, x13, x4
	eor 	x0, x0, x13
	eor 	x13, x1, x9
	and 	x13, x13, x4
	eor 	x1, x1, x13
	eor 	x13, x2, x10
	and 	x13, x13, x4
	eor 	x2, x2, x13
	eor 	x13, x3, x11
	and 	x13, x13, x4
	eor 	x5, x3, x13
	str 	x0, [x7]
	str 	x1, [x7, #8]
	str 	x2, [x7, #16]
	str 	x5, [x7, #24]
	ret
.Lp256_fp_mont_reduce512_mem$1:
	ldr 	x3, [x2]
	ldr 	x4, [x2, #8]
	ldr 	x5, [x2, #16]
	ldr 	x6, [x2, #24]
	lsl 	x7, x3, #32
	lsr 	x8, x3, #32
	mvn 	x9, x7
	mvn 	x10, x8
	movz	x11, #0
	movz	x12, #1
	movn	x13, #0
	adds	x12, x13, x12
	adcs	x9, x3, x9
	adc 	x3, x3, x10
	adds	x4, x4, x7
	adcs	x5, x5, x8
	adcs	x6, x6, x9
	adc 	x3, x3, x11
	lsl 	x7, x4, #32
	lsr 	x8, x4, #32
	mvn 	x9, x7
	mvn 	x10, x8
	movz	x11, #0
	movz	x12, #1
	movn	x13, #0
	adds	x12, x13, x12
	adcs	x9, x4, x9
	adc 	x4, x4, x10
	adds	x5, x5, x7
	adcs	x6, x6, x8
	adcs	x3, x3, x9
	adc 	x4, x4, x11
	lsl 	x7, x5, #32
	lsr 	x8, x5, #32
	mvn 	x9, x7
	mvn 	x10, x8
	movz	x11, #0
	movz	x12, #1
	movn	x13, #0
	adds	x12, x13, x12
	adcs	x9, x5, x9
	adc 	x5, x5, x10
	adds	x6, x6, x7
	adcs	x3, x3, x8
	adcs	x4, x4, x9
	adc 	x5, x5, x11
	lsl 	x7, x6, #32
	lsr 	x8, x6, #32
	mvn 	x9, x7
	mvn 	x10, x8
	movz	x11, #0
	movz	x12, #1
	movn	x13, #0
	adds	x12, x13, x12
	adcs	x9, x6, x9
	adc 	x6, x6, x10
	adds	x3, x3, x7
	adcs	x4, x4, x8
	adcs	x5, x5, x9
	adc 	x6, x6, x11
	ldr 	x7, [x2, #32]
	ldr 	x8, [x2, #40]
	ldr 	x9, [x2, #48]
	ldr 	x10, [x2, #56]
	movz	x11, #0
	adds	x2, x3, x7
	adcs	x3, x4, x8
	adcs	x4, x5, x9
	adcs	x5, x6, x10
	adc 	x6, x11, x11
	movz	x8, #0
	movz	x7, #1
	movn	x9, #0
	movn	x10, #0
	mvn 	x10, x10
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	mvn 	x11, x11
	movz	x12, #0
	mvn 	x12, x12
	movz	x13, #1
	movk	x13, #65535, lsl #32
	movk	x13, #65535, lsl #48
	mvn 	x13, x13
	adds	x7, x9, x7
	adcs	x7, x2, x10
	adcs	x10, x3, x11
	adcs	x11, x4, x12
	adcs	x12, x5, x13
	adcs	x6, x6, x9
	adc 	x6, x8, x8
	neg 	x6, x6
	eor 	x13, x2, x7
	and 	x13, x13, x6
	eor 	x2, x2, x13
	eor 	x13, x3, x10
	and 	x13, x13, x6
	eor 	x3, x3, x13
	eor 	x13, x4, x11
	and 	x13, x13, x6
	eor 	x4, x4, x13
	eor 	x13, x5, x12
	and 	x13, x13, x6
	eor 	x5, x5, x13
	str 	x2, [x1]
	str 	x3, [x1, #8]
	str 	x4, [x1, #16]
	str 	x5, [x1, #24]
	ret
.Lmul_4x4_mem$1:
	movz	x3, #65535
	movk	x3, #8191, lsl #16
	ldr 	x4, [x7]
	ldr 	x8, [x7, #8]
	ldr 	x6, [x7, #16]
	ldr 	x7, [x7, #24]
	and 	x13, x4, x3
	str 	x13, [sp]
	lsr 	x13, x4, #29
	and 	x13, x13, x3
	str 	x13, [sp, #8]
	lsr 	x13, x4, #58
	lsl 	x4, x8, #6
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #16]
	lsr 	x13, x8, #23
	and 	x13, x13, x3
	str 	x13, [sp, #24]
	lsr 	x13, x8, #52
	lsl 	x4, x6, #12
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #32]
	lsr 	x13, x6, #17
	and 	x13, x13, x3
	str 	x13, [sp, #40]
	lsr 	x13, x6, #46
	lsl 	x4, x7, #18
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #48]
	lsr 	x13, x7, #11
	and 	x13, x13, x3
	str 	x13, [sp, #56]
	lsr 	x13, x7, #40
	str 	x13, [sp, #64]
	ldr 	x4, [x5]
	ldr 	x8, [x5, #8]
	ldr 	x6, [x5, #16]
	ldr 	x7, [x5, #24]
	and 	x13, x4, x3
	str 	x13, [sp, #72]
	lsr 	x13, x4, #29
	and 	x13, x13, x3
	str 	x13, [sp, #80]
	lsr 	x13, x4, #58
	lsl 	x4, x8, #6
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #88]
	lsr 	x13, x8, #23
	and 	x13, x13, x3
	str 	x13, [sp, #96]
	lsr 	x13, x8, #52
	lsl 	x4, x6, #12
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #104]
	lsr 	x13, x6, #17
	and 	x13, x13, x3
	str 	x13, [sp, #112]
	lsr 	x13, x6, #46
	lsl 	x4, x7, #18
	orr 	x13, x13, x4
	and 	x13, x13, x3
	str 	x13, [sp, #120]
	lsr 	x13, x7, #11
	and 	x13, x13, x3
	str 	x13, [sp, #128]
	lsr 	x13, x7, #40
	str 	x13, [sp, #136]
	ldr 	x4, [sp]
	ldr 	x5, [sp, #8]
	ldr 	x6, [sp, #16]
	ldr 	x7, [sp, #24]
	ldr 	x8, [sp, #32]
	ldr 	x9, [sp, #40]
	ldr 	x10, [sp, #48]
	ldr 	x11, [sp, #56]
	ldr 	x12, [sp, #64]
	ldr 	x13, [sp, #72]
	ldr 	x14, [sp, #80]
	ldr 	x15, [sp, #88]
	ldr 	x16, [sp, #96]
	ldr 	x17, [sp, #104]
	ldr 	x19, [sp, #112]
	ldr 	x20, [sp, #120]
	ldr 	x21, [sp, #128]
	ldr 	x22, [sp, #136]
	mul 	x23, x4, x13
	and 	x24, x23, x3
	str 	x24, [sp, #144]
	lsr 	x23, x23, #29
	madd	x23, x4, x14, x23
	madd	x23, x5, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #152]
	lsr 	x23, x23, #29
	madd	x23, x4, x15, x23
	madd	x23, x5, x14, x23
	madd	x23, x6, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #160]
	lsr 	x23, x23, #29
	madd	x23, x4, x16, x23
	madd	x23, x5, x15, x23
	madd	x23, x6, x14, x23
	madd	x23, x7, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #168]
	lsr 	x23, x23, #29
	madd	x23, x4, x17, x23
	madd	x23, x5, x16, x23
	madd	x23, x6, x15, x23
	madd	x23, x7, x14, x23
	madd	x23, x8, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #176]
	lsr 	x23, x23, #29
	madd	x23, x4, x19, x23
	madd	x23, x5, x17, x23
	madd	x23, x6, x16, x23
	madd	x23, x7, x15, x23
	madd	x23, x8, x14, x23
	madd	x23, x9, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #184]
	lsr 	x23, x23, #29
	madd	x23, x4, x20, x23
	madd	x23, x5, x19, x23
	madd	x23, x6, x17, x23
	madd	x23, x7, x16, x23
	madd	x23, x8, x15, x23
	madd	x23, x9, x14, x23
	madd	x23, x10, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #192]
	lsr 	x23, x23, #29
	madd	x23, x4, x21, x23
	madd	x23, x5, x20, x23
	madd	x23, x6, x19, x23
	madd	x23, x7, x17, x23
	madd	x23, x8, x16, x23
	madd	x23, x9, x15, x23
	madd	x23, x10, x14, x23
	madd	x23, x11, x13, x23
	and 	x24, x23, x3
	str 	x24, [sp, #200]
	lsr 	x23, x23, #29
	madd	x4, x4, x22, x23
	madd	x4, x5, x21, x4
	madd	x4, x6, x20, x4
	madd	x4, x7, x19, x4
	madd	x4, x8, x17, x4
	madd	x4, x9, x16, x4
	madd	x4, x10, x15, x4
	madd	x4, x11, x14, x4
	madd	x4, x12, x13, x4
	and 	x13, x4, x3
	str 	x13, [sp, #208]
	lsr 	x4, x4, #29
	madd	x4, x5, x22, x4
	madd	x4, x6, x21, x4
	madd	x4, x7, x20, x4
	madd	x4, x8, x19, x4
	madd	x4, x9, x17, x4
	madd	x4, x10, x16, x4
	madd	x4, x11, x15, x4
	madd	x4, x12, x14, x4
	and 	x13, x4, x3
	str 	x13, [sp, #216]
	lsr 	x4, x4, #29
	madd	x4, x6, x22, x4
	madd	x4, x7, x21, x4
	madd	x4, x8, x20, x4
	madd	x4, x9, x19, x4
	madd	x4, x10, x17, x4
	madd	x4, x11, x16, x4
	madd	x4, x12, x15, x4
	and 	x13, x4, x3
	str 	x13, [sp, #224]
	lsr 	x4, x4, #29
	madd	x4, x7, x22, x4
	madd	x4, x8, x21, x4
	madd	x4, x9, x20, x4
	madd	x4, x10, x19, x4
	madd	x4, x11, x17, x4
	madd	x4, x12, x16, x4
	and 	x13, x4, x3
	str 	x13, [sp, #232]
	lsr 	x4, x4, #29
	madd	x4, x8, x22, x4
	madd	x4, x9, x21, x4
	madd	x4, x10, x20, x4
	madd	x4, x11, x19, x4
	madd	x4, x12, x17, x4
	and 	x13, x4, x3
	str 	x13, [sp, #240]
	lsr 	x4, x4, #29
	madd	x4, x9, x22, x4
	madd	x4, x10, x21, x4
	madd	x4, x11, x20, x4
	madd	x4, x12, x19, x4
	and 	x13, x4, x3
	str 	x13, [sp, #248]
	lsr 	x4, x4, #29
	madd	x4, x10, x22, x4
	madd	x4, x11, x21, x4
	madd	x4, x12, x20, x4
	and 	x13, x4, x3
	str 	x13, [sp, #256]
	lsr 	x4, x4, #29
	madd	x4, x11, x22, x4
	madd	x4, x12, x21, x4
	and 	x13, x4, x3
	str 	x13, [sp, #264]
	lsr 	x4, x4, #29
	madd	x4, x12, x22, x4
	and 	x13, x4, x3
	str 	x13, [sp, #272]
	lsr 	x4, x4, #29
	str 	x4, [sp, #280]
	ldr 	x4, [sp, #144]
	ldr 	x5, [sp, #152]
	ldr 	x6, [sp, #160]
	ldr 	x7, [sp, #168]
	ldr 	x8, [sp, #176]
	ldr 	x9, [sp, #184]
	lsl 	x13, x5, #29
	orr 	x13, x4, x13
	lsl 	x4, x6, #58
	orr 	x13, x13, x4
	str 	x13, [x2]
	lsr 	x13, x6, #6
	lsl 	x3, x7, #23
	orr 	x13, x13, x3
	lsl 	x3, x8, #52
	orr 	x13, x13, x3
	str 	x13, [x2, #8]
	ldr 	x10, [sp, #192]
	ldr 	x11, [sp, #200]
	ldr 	x12, [sp, #208]
	lsr 	x13, x8, #12
	lsl 	x3, x9, #17
	orr 	x13, x13, x3
	lsl 	x3, x10, #46
	orr 	x13, x13, x3
	str 	x13, [x2, #16]
	lsr 	x13, x10, #18
	lsl 	x3, x11, #11
	orr 	x13, x13, x3
	lsl 	x3, x12, #40
	orr 	x13, x13, x3
	str 	x13, [x2, #24]
	ldr 	x3, [sp, #216]
	ldr 	x14, [sp, #224]
	ldr 	x15, [sp, #232]
	ldr 	x16, [sp, #240]
	ldr 	x17, [sp, #248]
	lsr 	x13, x12, #24
	lsl 	x4, x3, #5
	orr 	x13, x13, x4
	lsl 	x3, x14, #34
	orr 	x13, x13, x3
	lsl 	x3, x15, #63
	orr 	x13, x13, x3
	str 	x13, [x2, #32]
	lsr 	x13, x15, #1
	lsl 	x3, x16, #28
	orr 	x13, x13, x3
	lsl 	x3, x17, #57
	orr 	x13, x13, x3
	str 	x13, [x2, #40]
	ldr 	x3, [sp, #256]
	ldr 	x5, [sp, #264]
	ldr 	x4, [sp, #272]
	ldr 	x6, [sp, #280]
	lsr 	x13, x17, #7
	lsl 	x3, x3, #22
	orr 	x13, x13, x3
	lsl 	x3, x5, #51
	orr 	x13, x13, x3
	str 	x13, [x2, #48]
	lsr 	x13, x5, #13
	lsl 	x3, x4, #16
	orr 	x13, x13, x3
	lsl 	x3, x6, #45
	orr 	x13, x13, x3
	str 	x13, [x2, #56]
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
