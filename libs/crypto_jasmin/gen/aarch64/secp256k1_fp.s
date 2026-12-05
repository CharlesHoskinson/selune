	.global	sfj_arm_k1_fp_inv_ct
	.global	sfj_arm_k1_fp_cselect
	.global	sfj_arm_k1_fp_neg
	.global	sfj_arm_k1_fp_sub
	.global	sfj_arm_k1_fp_add
	.global	sfj_arm_k1_fp_sqr
	.global	sfj_arm_k1_fp_mul
	.p2align	2
	.type	sfj_arm_k1_fp_inv_ct, %function
sfj_arm_k1_fp_inv_ct:
	str 	x30, [sp, #-16]!
	sub 	x17, sp, #384
	and 	x17, x17, #18446744073709551600
	mov 	x16, sp
	mov 	sp, x17
	str 	x19, [sp, #368]
	str 	x16, [sp, #376]
	str 	x0, [sp]
	ldr 	x0, [x1]
	ldr 	x2, [x1, #8]
	ldr 	x3, [x1, #16]
	ldr 	x1, [x1, #24]
	movz	x4, #977
	movk	x4, #1, lsl #32
	movz	x5, #0
	adds	x4, x0, x4
	adcs	x6, x2, x5
	adcs	x7, x3, x5
	adcs	x8, x1, x5
	adc 	x5, x5, x5
	neg 	x5, x5
	eor 	x4, x4, x0
	and 	x4, x4, x5
	eor 	x0, x0, x4
	eor 	x6, x6, x2
	and 	x6, x6, x5
	eor 	x2, x2, x6
	eor 	x7, x7, x3
	and 	x7, x7, x5
	eor 	x3, x3, x7
	eor 	x8, x8, x1
	and 	x8, x8, x5
	eor 	x1, x1, x8
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	movz	x4, #64559
	movk	x4, #65535, lsl #16
	movk	x4, #65534, lsl #32
	movk	x4, #16383, lsl #48
	str 	x4, [sp, #48]
	movz	x4, #65535
	movk	x4, #65535, lsl #16
	movk	x4, #65535, lsl #32
	movk	x4, #16383, lsl #48
	str 	x4, [sp, #56]
	str 	x4, [sp, #64]
	str 	x4, [sp, #72]
	movz	x4, #255
	str 	x4, [sp, #80]
	and 	x4, x0, x5
	str 	x4, [sp, #88]
	lsr 	x4, x0, #62
	lsl 	x0, x2, #2
	orr 	x4, x4, x0
	and 	x4, x4, x5
	str 	x4, [sp, #96]
	lsr 	x4, x2, #60
	lsl 	x0, x3, #4
	orr 	x4, x4, x0
	and 	x4, x4, x5
	str 	x4, [sp, #104]
	lsr 	x4, x3, #58
	lsl 	x0, x1, #6
	orr 	x4, x4, x0
	and 	x4, x4, x5
	str 	x4, [sp, #112]
	lsr 	x4, x1, #56
	str 	x4, [sp, #120]
	movz	x1, #0
	str 	x1, [sp, #168]
	str 	x1, [sp, #128]
	str 	x1, [sp, #176]
	str 	x1, [sp, #136]
	str 	x1, [sp, #184]
	str 	x1, [sp, #144]
	str 	x1, [sp, #192]
	str 	x1, [sp, #152]
	str 	x1, [sp, #200]
	str 	x1, [sp, #160]
	movz	x4, #1
	str 	x4, [sp, #128]
	movn	x8, #0
	movz	x0, #0
	b   	.Lsfj_arm_k1_fp_inv_ct$4
.Lsfj_arm_k1_fp_inv_ct$5:
	ldr 	x7, [sp, #48]
	ldr 	x12, [sp, #88]
	add 	x1, sp, #16
	bl  	.Lk1_sg59_divsteps$1
.Lsfj_arm_k1_fp_inv_ct$10:
	ldr 	x1, [sp, #16]
	ldr 	x2, [sp, #24]
	ldr 	x3, [sp, #32]
	ldr 	x4, [sp, #40]
	ldr 	x5, [sp, #200]
	asr 	x5, x5, #63
	ldr 	x6, [sp, #160]
	asr 	x6, x6, #63
	ldr 	x7, [sp, #168]
	ldr 	x9, [sp, #128]
	movz	x10, #51919
	movk	x10, #11738, lsl #16
	movk	x10, #63202, lsl #32
	movk	x10, #10183, lsl #48
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	movk	x11, #65535, lsl #32
	movk	x11, #16383, lsl #48
	and 	x12, x1, x5
	and 	x13, x2, x6
	add 	x13, x13, x12
	and 	x5, x3, x5
	and 	x6, x4, x6
	add 	x6, x6, x5
	mul 	x5, x1, x7
	mul 	x12, x2, x9
	add 	x5, x5, x12
	mul 	x5, x5, x10
	add 	x5, x5, x13
	and 	x5, x5, x11
	mul 	x3, x3, x7
	mul 	x12, x4, x9
	add 	x3, x3, x12
	mul 	x3, x3, x10
	add 	x3, x3, x6
	and 	x4, x3, x11
	sub 	x3, x13, x5
	sub 	x4, x6, x4
	str 	x4, [sp, #8]
	add 	x4, sp, #168
	add 	x5, sp, #128
	add 	x6, sp, #328
	bl  	.Lk1_sg62_de_step_fp$1
.Lsfj_arm_k1_fp_inv_ct$9:
	add 	x1, sp, #48
	add 	x2, sp, #88
	add 	x6, sp, #288
	ldr 	x3, [sp, #16]
	ldr 	x4, [sp, #24]
	bl  	.Lk1_sg62_fg_step$1
.Lsfj_arm_k1_fp_inv_ct$8:
	add 	x4, sp, #168
	add 	x5, sp, #128
	add 	x6, sp, #248
	ldr 	x1, [sp, #32]
	ldr 	x2, [sp, #40]
	ldr 	x3, [sp, #8]
	bl  	.Lk1_sg62_de_step_fp$1
.Lsfj_arm_k1_fp_inv_ct$7:
	add 	x1, sp, #48
	add 	x2, sp, #88
	add 	x6, sp, #208
	ldr 	x3, [sp, #32]
	ldr 	x4, [sp, #40]
	bl  	.Lk1_sg62_fg_step$1
.Lsfj_arm_k1_fp_inv_ct$6:
	ldr 	x4, [sp, #328]
	str 	x4, [sp, #168]
	ldr 	x4, [sp, #248]
	str 	x4, [sp, #128]
	ldr 	x4, [sp, #288]
	str 	x4, [sp, #48]
	ldr 	x4, [sp, #208]
	str 	x4, [sp, #88]
	ldr 	x4, [sp, #336]
	str 	x4, [sp, #176]
	ldr 	x4, [sp, #256]
	str 	x4, [sp, #136]
	ldr 	x4, [sp, #296]
	str 	x4, [sp, #56]
	ldr 	x4, [sp, #216]
	str 	x4, [sp, #96]
	ldr 	x4, [sp, #344]
	str 	x4, [sp, #184]
	ldr 	x4, [sp, #264]
	str 	x4, [sp, #144]
	ldr 	x4, [sp, #304]
	str 	x4, [sp, #64]
	ldr 	x4, [sp, #224]
	str 	x4, [sp, #104]
	ldr 	x4, [sp, #352]
	str 	x4, [sp, #192]
	ldr 	x4, [sp, #272]
	str 	x4, [sp, #152]
	ldr 	x4, [sp, #312]
	str 	x4, [sp, #72]
	ldr 	x4, [sp, #232]
	str 	x4, [sp, #112]
	ldr 	x4, [sp, #360]
	str 	x4, [sp, #200]
	ldr 	x4, [sp, #280]
	str 	x4, [sp, #160]
	ldr 	x4, [sp, #320]
	str 	x4, [sp, #80]
	ldr 	x4, [sp, #240]
	str 	x4, [sp, #120]
	add 	x0, x0, #1
.Lsfj_arm_k1_fp_inv_ct$4:
	cmp 	x0, #9
	b.cc	.Lsfj_arm_k1_fp_inv_ct$5
	ldr 	x7, [sp, #48]
	ldr 	x12, [sp, #88]
	add 	x1, sp, #16
	bl  	.Lk1_sg59_divsteps$1
.Lsfj_arm_k1_fp_inv_ct$3:
	ldr 	x1, [sp, #16]
	ldr 	x2, [sp, #24]
	ldr 	x0, [sp, #200]
	asr 	x5, x0, #63
	ldr 	x4, [sp, #160]
	asr 	x6, x4, #63
	ldr 	x7, [sp, #168]
	ldr 	x4, [sp, #128]
	movz	x10, #51919
	movk	x10, #11738, lsl #16
	movk	x10, #63202, lsl #32
	movk	x10, #10183, lsl #48
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	movk	x11, #65535, lsl #32
	movk	x11, #16383, lsl #48
	and 	x0, x1, x5
	and 	x13, x2, x6
	add 	x13, x13, x0
	mul 	x5, x1, x7
	mul 	x0, x2, x4
	add 	x5, x5, x0
	mul 	x5, x5, x10
	add 	x5, x5, x13
	and 	x5, x5, x11
	sub 	x3, x13, x5
	add 	x4, sp, #168
	add 	x5, sp, #128
	add 	x6, sp, #328
	bl  	.Lk1_sg62_de_step_fp$1
.Lsfj_arm_k1_fp_inv_ct$2:
	add 	x1, sp, #48
	add 	x2, sp, #88
	add 	x6, sp, #288
	ldr 	x3, [sp, #16]
	ldr 	x4, [sp, #24]
	bl  	.Lk1_sg62_fg_step$1
.Lsfj_arm_k1_fp_inv_ct$1:
	ldr 	x2, [sp, #328]
	ldr 	x3, [sp, #336]
	ldr 	x4, [sp, #344]
	ldr 	x6, [sp, #352]
	ldr 	x0, [sp, #360]
	ldr 	x1, [sp, #320]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	asr 	x7, x0, #63
	movz	x8, #64559
	movk	x8, #65535, lsl #16
	movk	x8, #65534, lsl #32
	movk	x8, #16383, lsl #48
	and 	x9, x8, x7
	add 	x12, x2, x9
	and 	x2, x12, x5
	lsr 	x12, x12, #62
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movk	x8, #65535, lsl #32
	movk	x8, #16383, lsl #48
	and 	x9, x8, x7
	add 	x12, x12, x3
	add 	x12, x12, x9
	and 	x3, x12, x5
	lsr 	x12, x12, #62
	and 	x9, x8, x7
	add 	x12, x12, x4
	add 	x12, x12, x9
	and 	x4, x12, x5
	lsr 	x12, x12, #62
	and 	x9, x8, x7
	add 	x12, x12, x6
	add 	x12, x12, x9
	and 	x6, x12, x5
	lsr 	x12, x12, #62
	movz	x8, #255
	and 	x9, x8, x7
	add 	x0, x0, x12
	add 	x0, x0, x9
	asr 	x1, x1, #63
	neg 	x12, x2
	and 	x7, x12, x5
	asr 	x12, x12, #63
	sub 	x12, x12, x3
	and 	x8, x12, x5
	asr 	x12, x12, #63
	sub 	x12, x12, x4
	and 	x9, x12, x5
	asr 	x12, x12, #63
	sub 	x12, x12, x6
	and 	x10, x12, x5
	asr 	x12, x12, #63
	sub 	x11, x12, x0
	eor 	x7, x2, x7
	and 	x7, x7, x1
	eor 	x2, x2, x7
	eor 	x7, x3, x8
	and 	x7, x7, x1
	eor 	x3, x3, x7
	eor 	x7, x4, x9
	and 	x7, x7, x1
	eor 	x4, x4, x7
	eor 	x7, x6, x10
	and 	x7, x7, x1
	eor 	x6, x6, x7
	eor 	x7, x0, x11
	and 	x7, x7, x1
	eor 	x0, x0, x7
	asr 	x7, x0, #63
	movz	x8, #64559
	movk	x8, #65535, lsl #16
	movk	x8, #65534, lsl #32
	movk	x8, #16383, lsl #48
	and 	x9, x8, x7
	add 	x12, x2, x9
	and 	x2, x12, x5
	lsr 	x12, x12, #62
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movk	x8, #65535, lsl #32
	movk	x8, #16383, lsl #48
	and 	x9, x8, x7
	add 	x12, x12, x3
	add 	x12, x12, x9
	and 	x3, x12, x5
	lsr 	x12, x12, #62
	and 	x9, x8, x7
	add 	x12, x12, x4
	add 	x12, x12, x9
	and 	x4, x12, x5
	lsr 	x12, x12, #62
	and 	x9, x8, x7
	add 	x12, x12, x6
	add 	x12, x12, x9
	and 	x6, x12, x5
	lsr 	x5, x12, #62
	movz	x8, #255
	and 	x7, x8, x7
	add 	x0, x0, x5
	add 	x0, x0, x7
	lsl 	x7, x3, #62
	orr 	x1, x2, x7
	lsr 	x2, x3, #2
	lsl 	x7, x4, #60
	orr 	x2, x2, x7
	lsr 	x3, x4, #4
	lsl 	x4, x6, #58
	orr 	x3, x3, x4
	lsr 	x4, x6, #6
	lsl 	x6, x0, #56
	orr 	x4, x4, x6
	ldr 	x0, [sp]
	str 	x1, [x0]
	str 	x2, [x0, #8]
	str 	x3, [x0, #16]
	str 	x4, [x0, #24]
	ldr 	x19, [sp, #368]
	ldr 	x17, [sp, #376]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #384
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_k1_fp_inv_ct$11:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_k1_fp_inv_ct$11
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_fp_cselect, %function
sfj_arm_k1_fp_cselect:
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
	.type	sfj_arm_k1_fp_neg, %function
sfj_arm_k1_fp_neg:
	str 	x30, [sp, #-16]!
	ldr 	x2, [x1]
	ldr 	x3, [x1, #8]
	ldr 	x4, [x1, #16]
	ldr 	x1, [x1, #24]
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x6, #0
	adds	x5, x2, x5
	adcs	x7, x3, x6
	adcs	x8, x4, x6
	adcs	x9, x1, x6
	adc 	x12, x6, x6
	neg 	x6, x12
	eor 	x5, x5, x2
	and 	x5, x5, x6
	eor 	x2, x2, x5
	eor 	x7, x7, x3
	and 	x7, x7, x6
	eor 	x5, x3, x7
	eor 	x7, x8, x4
	and 	x7, x7, x6
	eor 	x3, x4, x7
	eor 	x8, x9, x1
	and 	x8, x8, x6
	eor 	x1, x1, x8
	movz	x4, #64559
	movk	x4, #65535, lsl #16
	movk	x4, #65534, lsl #32
	movk	x4, #65535, lsl #48
	movn	x6, #0
	movz	x7, #1
	movn	x8, #0
	mvn 	x2, x2
	mvn 	x5, x5
	mvn 	x3, x3
	mvn 	x1, x1
	adds	x7, x8, x7
	adcs	x2, x4, x2
	adcs	x4, x6, x5
	adcs	x3, x6, x3
	adc 	x1, x6, x1
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x6, #0
	adds	x5, x2, x5
	adcs	x7, x4, x6
	adcs	x8, x3, x6
	adcs	x9, x1, x6
	adc 	x12, x6, x6
	neg 	x6, x12
	eor 	x5, x5, x2
	and 	x5, x5, x6
	eor 	x2, x2, x5
	eor 	x7, x7, x4
	and 	x7, x7, x6
	eor 	x4, x4, x7
	eor 	x7, x8, x3
	and 	x7, x7, x6
	eor 	x3, x3, x7
	eor 	x8, x9, x1
	and 	x8, x8, x6
	eor 	x6, x1, x8
	str 	x2, [x0]
	str 	x4, [x0, #8]
	str 	x3, [x0, #16]
	str 	x6, [x0, #24]
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_fp_sub, %function
sfj_arm_k1_fp_sub:
	str 	x30, [sp, #-16]!
	ldr 	x4, [x1]
	ldr 	x5, [x1, #8]
	ldr 	x6, [x1, #16]
	ldr 	x7, [x1, #24]
	ldr 	x8, [x2]
	ldr 	x9, [x2, #8]
	ldr 	x10, [x2, #16]
	ldr 	x11, [x2, #24]
	movz	x1, #0
	movz	x2, #1
	movn	x3, #0
	mvn 	x8, x8
	mvn 	x9, x9
	mvn 	x10, x10
	mvn 	x11, x11
	adds	x12, x3, x2
	adcs	x4, x4, x8
	adcs	x5, x5, x9
	adcs	x6, x6, x10
	adcs	x7, x7, x11
	adc 	x8, x1, x1
	sub 	x8, x2, x8
	neg 	x8, x8
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x9, x9, x8
	mvn 	x9, x9
	adds	x8, x3, x2
	adcs	x4, x4, x9
	adcs	x5, x5, x3
	adcs	x6, x6, x3
	adcs	x7, x7, x3
	adc 	x8, x1, x1
	sub 	x8, x2, x8
	neg 	x8, x8
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x9, x9, x8
	mvn 	x9, x9
	adds	x1, x3, x2
	adcs	x2, x4, x9
	adcs	x4, x5, x3
	adcs	x1, x6, x3
	adc 	x3, x7, x3
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x6, #0
	adds	x5, x2, x5
	adcs	x7, x4, x6
	adcs	x8, x1, x6
	adcs	x9, x3, x6
	adc 	x12, x6, x6
	neg 	x6, x12
	eor 	x5, x5, x2
	and 	x5, x5, x6
	eor 	x2, x2, x5
	eor 	x7, x7, x4
	and 	x7, x7, x6
	eor 	x4, x4, x7
	eor 	x7, x8, x1
	and 	x7, x7, x6
	eor 	x1, x1, x7
	eor 	x8, x9, x3
	and 	x8, x8, x6
	eor 	x6, x3, x8
	str 	x2, [x0]
	str 	x4, [x0, #8]
	str 	x1, [x0, #16]
	str 	x6, [x0, #24]
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_fp_add, %function
sfj_arm_k1_fp_add:
	str 	x30, [sp, #-16]!
	ldr 	x4, [x1]
	ldr 	x5, [x1, #8]
	ldr 	x3, [x1, #16]
	ldr 	x1, [x1, #24]
	ldr 	x7, [x2]
	ldr 	x8, [x2, #8]
	ldr 	x9, [x2, #16]
	ldr 	x2, [x2, #24]
	movz	x6, #0
	adds	x4, x4, x7
	adcs	x5, x5, x8
	adcs	x3, x3, x9
	adcs	x1, x1, x2
	adc 	x2, x6, x6
	neg 	x8, x2
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x9, x9, x8
	adds	x2, x4, x9
	adcs	x4, x5, x6
	adcs	x3, x3, x6
	adcs	x1, x1, x6
	adc 	x5, x6, x6
	neg 	x5, x5
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x5, x9, x5
	add 	x2, x2, x5
	movz	x5, #977
	movk	x5, #1, lsl #32
	movz	x6, #0
	adds	x5, x2, x5
	adcs	x7, x4, x6
	adcs	x8, x3, x6
	adcs	x9, x1, x6
	adc 	x12, x6, x6
	neg 	x6, x12
	eor 	x5, x5, x2
	and 	x5, x5, x6
	eor 	x2, x2, x5
	eor 	x7, x7, x4
	and 	x7, x7, x6
	eor 	x5, x4, x7
	eor 	x7, x8, x3
	and 	x7, x7, x6
	eor 	x3, x3, x7
	eor 	x8, x9, x1
	and 	x8, x8, x6
	eor 	x1, x1, x8
	str 	x2, [x0]
	str 	x5, [x0, #8]
	str 	x3, [x0, #16]
	str 	x1, [x0, #24]
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_fp_sqr, %function
sfj_arm_k1_fp_sqr:
	str 	x30, [sp, #-16]!
	sub 	x16, sp, #256
	and 	x16, x16, #18446744073709551600
	mov 	x17, sp
	mov 	sp, x16
	str 	x0, [sp]
	ldr 	x4, [x1]
	str 	x4, [sp, #8]
	ldr 	x4, [x1, #8]
	str 	x4, [sp, #16]
	ldr 	x4, [x1, #16]
	str 	x4, [sp, #24]
	ldr 	x4, [x1, #24]
	str 	x4, [sp, #32]
	add 	x1, sp, #8
	add 	x6, sp, #40
	movz	x0, #65535
	movk	x0, #8191, lsl #16
	ldr 	x4, [x1]
	ldr 	x5, [x1, #8]
	ldr 	x8, [x1, #16]
	ldr 	x10, [x1, #24]
	and 	x1, x4, x0
	lsr 	x7, x4, #29
	and 	x2, x7, x0
	lsr 	x4, x4, #58
	lsl 	x7, x5, #6
	orr 	x4, x4, x7
	and 	x3, x4, x0
	lsr 	x4, x5, #23
	and 	x4, x4, x0
	lsr 	x7, x5, #52
	lsl 	x5, x8, #12
	orr 	x7, x7, x5
	and 	x5, x7, x0
	lsr 	x7, x8, #17
	and 	x7, x7, x0
	lsr 	x9, x8, #46
	lsl 	x8, x10, #18
	orr 	x9, x9, x8
	and 	x8, x9, x0
	lsr 	x9, x10, #11
	and 	x9, x9, x0
	lsr 	x10, x10, #40
	mul 	x11, x1, x1
	and 	x12, x11, x0
	str 	x12, [sp, #104]
	lsr 	x11, x11, #29
	mul 	x12, x1, x2
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x12, x11, x0
	str 	x12, [sp, #112]
	lsr 	x11, x11, #29
	mul 	x12, x1, x3
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x2, x2, x11
	and 	x12, x11, x0
	str 	x12, [sp, #120]
	lsr 	x11, x11, #29
	mul 	x12, x1, x4
	madd	x12, x2, x3, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x12, x11, x0
	str 	x12, [sp, #128]
	lsr 	x11, x11, #29
	mul 	x12, x1, x5
	madd	x12, x2, x4, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x3, x3, x11
	and 	x12, x11, x0
	str 	x12, [sp, #136]
	lsr 	x11, x11, #29
	mul 	x12, x1, x7
	madd	x12, x2, x5, x12
	madd	x12, x3, x4, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x12, x11, x0
	str 	x12, [sp, #144]
	lsr 	x11, x11, #29
	mul 	x12, x1, x8
	madd	x12, x2, x7, x12
	madd	x12, x3, x5, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x4, x4, x11
	and 	x12, x11, x0
	str 	x12, [sp, #152]
	lsr 	x11, x11, #29
	mul 	x12, x1, x9
	madd	x12, x2, x8, x12
	madd	x12, x3, x7, x12
	madd	x12, x4, x5, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x12, x11, x0
	str 	x12, [sp, #160]
	lsr 	x11, x11, #29
	mul 	x12, x1, x10
	madd	x12, x2, x9, x12
	madd	x12, x3, x8, x12
	madd	x12, x4, x7, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x5, x5, x11
	and 	x12, x11, x0
	str 	x12, [sp, #168]
	lsr 	x11, x11, #29
	mul 	x12, x2, x10
	madd	x12, x3, x9, x12
	madd	x12, x4, x8, x12
	madd	x12, x5, x7, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x12, x11, x0
	str 	x12, [sp, #176]
	lsr 	x11, x11, #29
	mul 	x12, x3, x10
	madd	x12, x4, x9, x12
	madd	x12, x5, x8, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x7, x7, x11
	and 	x12, x11, x0
	str 	x12, [sp, #184]
	lsr 	x11, x11, #29
	mul 	x12, x4, x10
	madd	x12, x5, x9, x12
	madd	x12, x7, x8, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x4, x11, x0
	str 	x4, [sp, #192]
	lsr 	x11, x11, #29
	mul 	x12, x5, x10
	madd	x12, x7, x9, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x8, x8, x11
	and 	x4, x11, x0
	str 	x4, [sp, #200]
	lsr 	x11, x11, #29
	mul 	x12, x7, x10
	madd	x12, x8, x9, x12
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x4, x11, x0
	str 	x4, [sp, #208]
	lsr 	x11, x11, #29
	mul 	x12, x8, x10
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	madd	x11, x9, x9, x11
	and 	x4, x11, x0
	str 	x4, [sp, #216]
	lsr 	x11, x11, #29
	mul 	x12, x9, x10
	lsl 	x12, x12, #1
	add 	x11, x11, x12
	and 	x4, x11, x0
	str 	x4, [sp, #224]
	lsr 	x11, x11, #29
	madd	x11, x10, x10, x11
	and 	x4, x11, x0
	str 	x4, [sp, #232]
	lsr 	x11, x11, #29
	str 	x11, [sp, #240]
	ldr 	x1, [sp, #104]
	ldr 	x2, [sp, #112]
	ldr 	x3, [sp, #120]
	ldr 	x4, [sp, #128]
	ldr 	x5, [sp, #136]
	ldr 	x7, [sp, #144]
	lsl 	x9, x2, #29
	orr 	x9, x1, x9
	lsl 	x8, x3, #58
	orr 	x9, x9, x8
	str 	x9, [x6]
	lsr 	x9, x3, #6
	lsl 	x8, x4, #23
	orr 	x4, x9, x8
	lsl 	x8, x5, #52
	orr 	x4, x4, x8
	str 	x4, [x6, #8]
	ldr 	x8, [sp, #152]
	ldr 	x9, [sp, #160]
	ldr 	x10, [sp, #168]
	lsr 	x4, x5, #12
	lsl 	x5, x7, #17
	orr 	x4, x4, x5
	lsl 	x5, x8, #46
	orr 	x4, x4, x5
	str 	x4, [x6, #16]
	lsr 	x4, x8, #18
	lsl 	x5, x9, #11
	orr 	x4, x4, x5
	lsl 	x5, x10, #40
	orr 	x4, x4, x5
	str 	x4, [x6, #24]
	ldr 	x2, [sp, #176]
	ldr 	x5, [sp, #184]
	ldr 	x3, [sp, #192]
	ldr 	x1, [sp, #200]
	ldr 	x12, [sp, #208]
	lsr 	x4, x10, #24
	lsl 	x7, x2, #5
	orr 	x4, x4, x7
	lsl 	x5, x5, #34
	orr 	x4, x4, x5
	lsl 	x5, x3, #63
	orr 	x4, x4, x5
	str 	x4, [x6, #32]
	lsr 	x4, x3, #1
	lsl 	x5, x1, #28
	orr 	x4, x4, x5
	lsl 	x5, x12, #57
	orr 	x4, x4, x5
	str 	x4, [x6, #40]
	ldr 	x2, [sp, #216]
	ldr 	x5, [sp, #224]
	ldr 	x3, [sp, #232]
	ldr 	x1, [sp, #240]
	lsr 	x4, x12, #7
	lsl 	x7, x2, #22
	orr 	x4, x4, x7
	lsl 	x7, x5, #51
	orr 	x4, x4, x7
	str 	x4, [x6, #48]
	lsr 	x4, x5, #13
	lsl 	x5, x3, #16
	orr 	x4, x4, x5
	lsl 	x5, x1, #45
	orr 	x4, x4, x5
	str 	x4, [x6, #56]
	add 	x0, sp, #8
	movz	x1, #0
	ldr 	x2, [x6, #32]
	movz	x3, #65535
	movk	x3, #65535, lsl #16
	movz	x4, #977
	and 	x5, x2, x3
	lsr 	x2, x2, #32
	mul 	x7, x5, x4
	mul 	x4, x2, x4
	lsr 	x8, x7, #32
	and 	x9, x4, x3
	add 	x8, x8, x9
	add 	x8, x8, x5
	and 	x7, x7, x3
	lsl 	x9, x8, #32
	orr 	x7, x7, x9
	lsr 	x9, x8, #32
	lsr 	x4, x4, #32
	add 	x9, x9, x4
	add 	x9, x9, x2
	ldr 	x2, [x6]
	adds	x2, x2, x7
	adc 	x3, x9, x1
	ldr 	x4, [x6, #40]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movz	x7, #977
	and 	x8, x4, x5
	lsr 	x4, x4, #32
	mul 	x9, x8, x7
	mul 	x7, x4, x7
	lsr 	x10, x9, #32
	and 	x12, x7, x5
	add 	x10, x10, x12
	add 	x8, x10, x8
	and 	x9, x9, x5
	lsl 	x10, x8, #32
	orr 	x9, x9, x10
	lsr 	x10, x8, #32
	lsr 	x7, x7, #32
	add 	x7, x10, x7
	add 	x7, x7, x4
	ldr 	x4, [x6, #8]
	adds	x4, x4, x9
	adc 	x7, x7, x1
	adds	x3, x4, x3
	adc 	x4, x7, x1
	ldr 	x5, [x6, #48]
	movz	x7, #65535
	movk	x7, #65535, lsl #16
	movz	x8, #977
	and 	x9, x5, x7
	lsr 	x5, x5, #32
	mul 	x10, x9, x8
	mul 	x8, x5, x8
	lsr 	x11, x10, #32
	and 	x12, x8, x7
	add 	x11, x11, x12
	add 	x11, x11, x9
	and 	x7, x10, x7
	lsl 	x9, x11, #32
	orr 	x7, x7, x9
	lsr 	x9, x11, #32
	lsr 	x10, x8, #32
	add 	x9, x9, x10
	add 	x9, x9, x5
	ldr 	x5, [x6, #16]
	adds	x5, x5, x7
	adc 	x7, x9, x1
	adds	x4, x5, x4
	adc 	x5, x7, x1
	ldr 	x7, [x6, #56]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x9, #977
	and 	x10, x7, x8
	lsr 	x7, x7, #32
	mul 	x11, x10, x9
	mul 	x9, x7, x9
	lsr 	x12, x11, #32
	and 	x13, x9, x8
	add 	x12, x12, x13
	add 	x10, x12, x10
	and 	x8, x11, x8
	lsl 	x12, x10, #32
	orr 	x8, x8, x12
	lsr 	x10, x10, #32
	lsr 	x9, x9, #32
	add 	x9, x10, x9
	add 	x7, x9, x7
	ldr 	x6, [x6, #24]
	adds	x6, x6, x8
	adc 	x7, x7, x1
	adds	x6, x6, x5
	adc 	x5, x7, x1
	movz	x7, #65535
	movk	x7, #65535, lsl #16
	movz	x8, #977
	and 	x9, x5, x7
	lsr 	x5, x5, #32
	mul 	x10, x9, x8
	mul 	x8, x5, x8
	lsr 	x11, x10, #32
	and 	x12, x8, x7
	add 	x11, x11, x12
	add 	x11, x11, x9
	and 	x7, x10, x7
	lsl 	x9, x11, #32
	orr 	x7, x7, x9
	lsr 	x9, x11, #32
	lsr 	x10, x8, #32
	add 	x9, x9, x10
	add 	x9, x9, x5
	adds	x5, x2, x7
	adcs	x3, x3, x9
	adcs	x4, x4, x1
	adcs	x2, x6, x1
	adc 	x6, x1, x1
	neg 	x6, x6
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x9, x9, x6
	adds	x5, x5, x9
	adc 	x3, x3, x1
	movz	x9, #977
	movk	x9, #1, lsl #32
	movz	x1, #0
	adds	x6, x5, x9
	adcs	x7, x3, x1
	adcs	x8, x4, x1
	adcs	x9, x2, x1
	adc 	x12, x1, x1
	neg 	x1, x12
	eor 	x6, x6, x5
	and 	x6, x6, x1
	eor 	x5, x5, x6
	eor 	x6, x7, x3
	and 	x6, x6, x1
	eor 	x3, x3, x6
	eor 	x7, x8, x4
	and 	x7, x7, x1
	eor 	x4, x4, x7
	eor 	x8, x9, x2
	and 	x8, x8, x1
	eor 	x6, x2, x8
	str 	x5, [x0]
	str 	x3, [x0, #8]
	str 	x4, [x0, #16]
	str 	x6, [x0, #24]
	ldr 	x1, [sp]
	ldr 	x4, [x0]
	str 	x4, [x1]
	ldr 	x4, [x0, #8]
	str 	x4, [x1, #8]
	ldr 	x4, [x0, #16]
	str 	x4, [x1, #16]
	ldr 	x4, [x0, #24]
	str 	x4, [x1, #24]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #256
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_k1_fp_sqr$1:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_k1_fp_sqr$1
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
	.p2align	2
	.type	sfj_arm_k1_fp_mul, %function
sfj_arm_k1_fp_mul:
	str 	x30, [sp, #-16]!
	sub 	x17, sp, #176
	and 	x17, x17, #18446744073709551600
	mov 	x16, sp
	mov 	sp, x17
	str 	x19, [sp, #136]
	str 	x20, [sp, #144]
	str 	x21, [sp, #152]
	str 	x22, [sp, #160]
	str 	x16, [sp, #168]
	str 	x0, [sp]
	ldr 	x4, [x1]
	str 	x4, [sp, #8]
	ldr 	x4, [x1, #8]
	str 	x4, [sp, #16]
	ldr 	x4, [x1, #16]
	str 	x4, [sp, #24]
	ldr 	x4, [x1, #24]
	str 	x4, [sp, #32]
	ldr 	x4, [x2]
	str 	x4, [sp, #40]
	ldr 	x4, [x2, #8]
	str 	x4, [sp, #48]
	ldr 	x4, [x2, #16]
	str 	x4, [sp, #56]
	ldr 	x4, [x2, #24]
	str 	x4, [sp, #64]
	add 	x3, sp, #8
	add 	x2, sp, #40
	add 	x0, sp, #72
	sub 	sp, sp, #288
	bl  	.Lmul_4x4_9x29$1
.Lsfj_arm_k1_fp_mul$1:
	add 	sp, sp, #288
	add 	x1, sp, #40
	movz	x2, #0
	ldr 	x4, [x0, #32]
	movz	x3, #65535
	movk	x3, #65535, lsl #16
	movz	x7, #977
	and 	x5, x4, x3
	lsr 	x4, x4, #32
	mul 	x9, x5, x7
	mul 	x7, x4, x7
	lsr 	x8, x9, #32
	and 	x6, x7, x3
	add 	x8, x8, x6
	add 	x8, x8, x5
	and 	x9, x9, x3
	lsl 	x6, x8, #32
	orr 	x9, x9, x6
	lsr 	x10, x8, #32
	lsr 	x6, x7, #32
	add 	x7, x10, x6
	add 	x7, x7, x4
	ldr 	x3, [x0]
	adds	x3, x3, x9
	adc 	x4, x7, x2
	ldr 	x5, [x0, #40]
	movz	x7, #65535
	movk	x7, #65535, lsl #16
	movz	x8, #977
	and 	x9, x5, x7
	lsr 	x5, x5, #32
	mul 	x10, x9, x8
	mul 	x8, x5, x8
	lsr 	x11, x10, #32
	and 	x6, x8, x7
	add 	x11, x11, x6
	add 	x11, x11, x9
	and 	x7, x10, x7
	lsl 	x6, x11, #32
	orr 	x7, x7, x6
	lsr 	x9, x11, #32
	lsr 	x6, x8, #32
	add 	x9, x9, x6
	add 	x9, x9, x5
	ldr 	x5, [x0, #8]
	adds	x5, x5, x7
	adc 	x7, x9, x2
	adds	x4, x5, x4
	adc 	x5, x7, x2
	ldr 	x7, [x0, #48]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x9, #977
	and 	x10, x7, x8
	lsr 	x7, x7, #32
	mul 	x11, x10, x9
	mul 	x9, x7, x9
	lsr 	x12, x11, #32
	and 	x6, x9, x8
	add 	x12, x12, x6
	add 	x10, x12, x10
	and 	x8, x11, x8
	lsl 	x6, x10, #32
	orr 	x8, x8, x6
	lsr 	x10, x10, #32
	lsr 	x6, x9, #32
	add 	x9, x10, x6
	add 	x7, x9, x7
	ldr 	x6, [x0, #16]
	adds	x6, x6, x8
	adc 	x7, x7, x2
	adds	x5, x6, x5
	adc 	x6, x7, x2
	ldr 	x7, [x0, #56]
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x9, #977
	and 	x10, x7, x8
	lsr 	x7, x7, #32
	mul 	x11, x10, x9
	mul 	x9, x7, x9
	lsr 	x12, x11, #32
	and 	x13, x9, x8
	add 	x12, x12, x13
	add 	x10, x12, x10
	and 	x8, x11, x8
	lsl 	x12, x10, #32
	orr 	x8, x8, x12
	lsr 	x10, x10, #32
	lsr 	x9, x9, #32
	add 	x9, x10, x9
	add 	x7, x9, x7
	ldr 	x0, [x0, #24]
	adds	x0, x0, x8
	adc 	x7, x7, x2
	adds	x0, x0, x6
	adc 	x7, x7, x2
	movz	x8, #65535
	movk	x8, #65535, lsl #16
	movz	x9, #977
	and 	x10, x7, x8
	lsr 	x7, x7, #32
	mul 	x11, x10, x9
	mul 	x9, x7, x9
	lsr 	x12, x11, #32
	and 	x6, x9, x8
	add 	x12, x12, x6
	add 	x10, x12, x10
	and 	x8, x11, x8
	lsl 	x6, x10, #32
	orr 	x8, x8, x6
	lsr 	x10, x10, #32
	lsr 	x6, x9, #32
	add 	x9, x10, x6
	add 	x7, x9, x7
	adds	x3, x3, x8
	adcs	x4, x4, x7
	adcs	x5, x5, x2
	adcs	x0, x0, x2
	adc 	x6, x2, x2
	neg 	x6, x6
	movz	x9, #977
	movk	x9, #1, lsl #32
	and 	x9, x9, x6
	adds	x3, x3, x9
	adc 	x2, x4, x2
	movz	x4, #977
	movk	x4, #1, lsl #32
	movz	x6, #0
	adds	x4, x3, x4
	adcs	x7, x2, x6
	adcs	x8, x5, x6
	adcs	x9, x0, x6
	adc 	x12, x6, x6
	neg 	x6, x12
	eor 	x4, x4, x3
	and 	x4, x4, x6
	eor 	x3, x3, x4
	eor 	x7, x7, x2
	and 	x7, x7, x6
	eor 	x4, x2, x7
	eor 	x7, x8, x5
	and 	x7, x7, x6
	eor 	x5, x5, x7
	eor 	x8, x9, x0
	and 	x8, x8, x6
	eor 	x0, x0, x8
	str 	x3, [x1]
	str 	x4, [x1, #8]
	str 	x5, [x1, #16]
	str 	x0, [x1, #24]
	ldr 	x0, [sp]
	ldr 	x4, [x1]
	str 	x4, [x0]
	ldr 	x4, [x1, #8]
	str 	x4, [x0, #8]
	ldr 	x4, [x1, #16]
	str 	x4, [x0, #16]
	ldr 	x4, [x1, #24]
	str 	x4, [x0, #24]
	ldr 	x19, [sp, #136]
	ldr 	x20, [sp, #144]
	ldr 	x21, [sp, #152]
	ldr 	x22, [sp, #160]
	ldr 	x17, [sp, #168]
	mov 	sp, x17
	mov 	x2, sp
	movz	x3, #464
	and 	x12, x2, #18446744073709551600
	mov 	sp, x12
	sub 	sp, sp, x3
	mov 	x12, #0
.Lsfj_arm_k1_fp_mul$2:
	subs	x3, x3, #8
	str 	x12, [sp, x3]
	b.ne	.Lsfj_arm_k1_fp_mul$2
	mov 	sp, x2
	ldr 	x30, [sp], #16
	ret
.Lk1_sg62_fg_step$1:
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	movk	x5, #65535, lsl #32
	movk	x5, #16383, lsl #48
	ldr 	x7, [x1]
	movz	x9, #65535
	movk	x9, #65535, lsl #16
	and 	x10, x3, x9
	lsr 	x11, x3, #32
	and 	x12, x7, x9
	lsr 	x13, x7, #32
	mul 	x14, x10, x12
	mul 	x10, x10, x13
	mul 	x12, x11, x12
	mul 	x13, x11, x13
	lsr 	x11, x14, #32
	and 	x15, x10, x9
	add 	x11, x11, x15
	and 	x15, x12, x9
	add 	x11, x11, x15
	and 	x9, x14, x9
	lsl 	x15, x11, #32
	orr 	x9, x9, x15
	lsr 	x11, x11, #32
	lsr 	x10, x10, #32
	add 	x10, x11, x10
	lsr 	x11, x12, #32
	add 	x10, x10, x11
	add 	x10, x10, x13
	asr 	x11, x3, #63
	and 	x7, x7, x11
	sub 	x7, x10, x7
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x9, x9, x11
	adc 	x10, x7, x10
	lsr 	x7, x9, #62
	lsl 	x9, x10, #2
	orr 	x7, x7, x9
	asr 	x9, x10, #62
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
	and 	x10, x7, x5
	str 	x10, [x6]
	lsr 	x7, x7, #62
	lsl 	x10, x9, #2
	orr 	x7, x7, x10
	asr 	x9, x9, #62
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
	and 	x10, x7, x5
	str 	x10, [x6, #8]
	lsr 	x7, x7, #62
	lsl 	x10, x9, #2
	orr 	x7, x7, x10
	asr 	x9, x9, #62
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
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
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x4, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	adds	x7, x7, x11
	adc 	x9, x9, x10
	and 	x10, x7, x5
	str 	x10, [x6, #16]
	lsr 	x7, x7, #62
	lsl 	x10, x9, #2
	orr 	x7, x7, x10
	asr 	x9, x9, #62
	ldr 	x10, [x1, #32]
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	and 	x12, x3, x11
	lsr 	x13, x3, #32
	and 	x14, x10, x11
	lsr 	x15, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x15
	mul 	x14, x13, x14
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x12, x11
	add 	x15, x15, x17
	and 	x17, x14, x11
	add 	x15, x15, x17
	and 	x11, x16, x11
	lsl 	x17, x15, #32
	orr 	x11, x11, x17
	lsr 	x15, x15, #32
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	lsr 	x12, x14, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	asr 	x1, x10, #63
	and 	x10, x10, x12
	sub 	x10, x15, x10
	and 	x1, x3, x1
	sub 	x10, x10, x1
	adds	x7, x7, x11
	adc 	x9, x9, x10
	ldr 	x10, [x2, #32]
	movz	x3, #65535
	movk	x3, #65535, lsl #16
	and 	x2, x4, x3
	lsr 	x11, x4, #32
	and 	x12, x10, x3
	lsr 	x13, x10, #32
	mul 	x14, x2, x12
	mul 	x1, x2, x13
	mul 	x12, x11, x12
	mul 	x13, x11, x13
	lsr 	x11, x14, #32
	and 	x15, x1, x3
	add 	x11, x11, x15
	and 	x15, x12, x3
	add 	x11, x11, x15
	and 	x15, x14, x3
	lsl 	x17, x11, #32
	orr 	x2, x15, x17
	lsr 	x11, x11, #32
	lsr 	x15, x1, #32
	add 	x11, x11, x15
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	add 	x11, x11, x13
	asr 	x12, x4, #63
	asr 	x1, x10, #63
	and 	x10, x10, x12
	sub 	x10, x11, x10
	and 	x1, x4, x1
	sub 	x10, x10, x1
	adds	x7, x7, x2
	adc 	x9, x9, x10
	and 	x10, x7, x5
	str 	x10, [x6, #24]
	lsr 	x7, x7, #62
	lsl 	x4, x9, #2
	orr 	x7, x7, x4
	str 	x7, [x6, #32]
	ret
.Lk1_sg62_de_step_fp$1:
	movz	x7, #65535
	movk	x7, #65535, lsl #16
	movk	x7, #65535, lsl #32
	movk	x7, #16383, lsl #48
	ldr 	x10, [x4]
	movz	x9, #65535
	movk	x9, #65535, lsl #16
	and 	x12, x1, x9
	lsr 	x11, x1, #32
	and 	x14, x10, x9
	lsr 	x13, x10, #32
	mul 	x16, x12, x14
	mul 	x12, x12, x13
	mul 	x14, x11, x14
	mul 	x13, x11, x13
	lsr 	x11, x16, #32
	and 	x15, x12, x9
	add 	x11, x11, x15
	and 	x15, x14, x9
	add 	x11, x11, x15
	and 	x9, x16, x9
	lsl 	x15, x11, #32
	orr 	x9, x9, x15
	lsr 	x11, x11, #32
	lsr 	x12, x12, #32
	add 	x11, x11, x12
	lsr 	x12, x14, #32
	add 	x11, x11, x12
	add 	x11, x11, x13
	asr 	x12, x1, #63
	and 	x10, x10, x12
	sub 	x10, x11, x10
	ldr 	x11, [x5]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x2, x14
	lsr 	x13, x2, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x2, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	movz	x11, #64559
	movk	x11, #65535, lsl #16
	movk	x11, #65534, lsl #32
	movk	x11, #16383, lsl #48
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x3, x14
	lsr 	x13, x3, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	lsr 	x9, x9, #62
	lsl 	x12, x10, #2
	orr 	x9, x9, x12
	asr 	x10, x10, #62
	ldr 	x11, [x4, #8]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x1, x14
	lsr 	x13, x1, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x1, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	ldr 	x11, [x5, #8]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x2, x14
	lsr 	x13, x2, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x2, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	movk	x11, #65535, lsl #32
	movk	x11, #16383, lsl #48
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x3, x14
	lsr 	x13, x3, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	and 	x11, x9, x7
	str 	x11, [x6]
	lsr 	x9, x9, #62
	lsl 	x12, x10, #2
	orr 	x9, x9, x12
	asr 	x10, x10, #62
	ldr 	x11, [x4, #16]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x1, x14
	lsr 	x13, x1, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x1, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	ldr 	x11, [x5, #16]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x2, x14
	lsr 	x13, x2, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x2, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	movk	x11, #65535, lsl #32
	movk	x11, #16383, lsl #48
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x3, x14
	lsr 	x13, x3, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	and 	x11, x9, x7
	str 	x11, [x6, #8]
	lsr 	x9, x9, #62
	lsl 	x12, x10, #2
	orr 	x9, x9, x12
	asr 	x10, x10, #62
	ldr 	x11, [x4, #24]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x1, x14
	lsr 	x13, x1, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x1, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	ldr 	x11, [x5, #24]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x2, x14
	lsr 	x13, x2, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x2, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	movz	x11, #65535
	movk	x11, #65535, lsl #16
	movk	x11, #65535, lsl #32
	movk	x11, #16383, lsl #48
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x12, x3, x14
	lsr 	x13, x3, #32
	and 	x15, x11, x14
	lsr 	x16, x11, #32
	mul 	x17, x12, x15
	mul 	x19, x12, x16
	mul 	x12, x13, x15
	mul 	x13, x13, x16
	lsr 	x15, x17, #32
	and 	x16, x19, x14
	add 	x15, x15, x16
	and 	x16, x12, x14
	add 	x15, x15, x16
	and 	x14, x17, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x16, x19, #32
	add 	x15, x15, x16
	lsr 	x12, x12, #32
	add 	x15, x15, x12
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	adds	x9, x9, x14
	adc 	x10, x10, x11
	and 	x11, x9, x7
	str 	x11, [x6, #16]
	lsr 	x9, x9, #62
	lsl 	x12, x10, #2
	orr 	x9, x9, x12
	asr 	x10, x10, #62
	ldr 	x11, [x4, #32]
	movz	x14, #65535
	movk	x14, #65535, lsl #16
	and 	x4, x1, x14
	lsr 	x13, x1, #32
	and 	x12, x11, x14
	lsr 	x15, x11, #32
	mul 	x16, x4, x12
	mul 	x4, x4, x15
	mul 	x12, x13, x12
	mul 	x13, x13, x15
	lsr 	x15, x16, #32
	and 	x17, x4, x14
	add 	x15, x15, x17
	and 	x17, x12, x14
	add 	x15, x15, x17
	and 	x14, x16, x14
	lsl 	x16, x15, #32
	orr 	x14, x14, x16
	lsr 	x15, x15, #32
	lsr 	x4, x4, #32
	add 	x15, x15, x4
	lsr 	x4, x12, #32
	add 	x15, x15, x4
	add 	x15, x15, x13
	asr 	x12, x1, #63
	asr 	x4, x11, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	and 	x1, x1, x4
	sub 	x11, x11, x1
	adds	x9, x9, x14
	adc 	x10, x10, x11
	ldr 	x11, [x5, #32]
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	and 	x4, x2, x5
	lsr 	x13, x2, #32
	and 	x12, x11, x5
	lsr 	x15, x11, #32
	mul 	x14, x4, x12
	mul 	x1, x4, x15
	mul 	x12, x13, x12
	mul 	x13, x13, x15
	lsr 	x4, x14, #32
	and 	x15, x1, x5
	add 	x15, x4, x15
	and 	x16, x12, x5
	add 	x15, x15, x16
	and 	x4, x14, x5
	lsl 	x16, x15, #32
	orr 	x14, x4, x16
	lsr 	x15, x15, #32
	lsr 	x4, x1, #32
	add 	x15, x15, x4
	lsr 	x4, x12, #32
	add 	x15, x15, x4
	add 	x15, x15, x13
	asr 	x12, x2, #63
	asr 	x1, x11, #63
	and 	x11, x11, x12
	sub 	x11, x15, x11
	and 	x1, x2, x1
	sub 	x11, x11, x1
	adds	x9, x9, x14
	adc 	x10, x10, x11
	movz	x11, #255
	movz	x5, #65535
	movk	x5, #65535, lsl #16
	and 	x2, x3, x5
	lsr 	x13, x3, #32
	and 	x12, x11, x5
	lsr 	x15, x11, #32
	mul 	x4, x2, x12
	mul 	x1, x2, x15
	mul 	x12, x13, x12
	mul 	x13, x13, x15
	lsr 	x14, x4, #32
	and 	x15, x1, x5
	add 	x15, x14, x15
	and 	x16, x12, x5
	add 	x15, x15, x16
	and 	x4, x4, x5
	lsl 	x16, x15, #32
	orr 	x2, x4, x16
	lsr 	x15, x15, #32
	lsr 	x4, x1, #32
	add 	x15, x15, x4
	lsr 	x4, x12, #32
	add 	x15, x15, x4
	add 	x15, x15, x13
	asr 	x12, x3, #63
	and 	x1, x11, x12
	sub 	x11, x15, x1
	adds	x9, x9, x2
	adc 	x10, x10, x11
	and 	x11, x9, x7
	str 	x11, [x6, #24]
	lsr 	x7, x9, #62
	lsl 	x4, x10, #2
	orr 	x7, x7, x4
	str 	x7, [x6, #32]
	ret
.Lk1_sg59_divsteps$1:
	movz	x9, #8
	movz	x2, #0
	movz	x3, #0
	movz	x4, #8
	movz	x5, #1
	movz	x6, #0
	b   	.Lk1_sg59_divsteps$2
.Lk1_sg59_divsteps$3:
	asr 	x10, x8, #63
	and 	x11, x12, x5
	neg 	x11, x11
	eor 	x13, x7, x10
	sub 	x13, x13, x10
	eor 	x14, x9, x10
	sub 	x14, x14, x10
	eor 	x15, x2, x10
	sub 	x15, x15, x10
	and 	x13, x13, x11
	add 	x12, x12, x13
	and 	x14, x14, x11
	add 	x3, x3, x14
	and 	x15, x15, x11
	add 	x4, x4, x15
	and 	x10, x10, x11
	eor 	x8, x8, x10
	sub 	x8, x8, x5
	and 	x13, x12, x10
	add 	x7, x7, x13
	and 	x14, x3, x10
	add 	x9, x9, x14
	and 	x15, x4, x10
	add 	x2, x2, x15
	lsr 	x12, x12, #1
	lsl 	x9, x9, #1
	lsl 	x2, x2, #1
	add 	x6, x6, #1
.Lk1_sg59_divsteps$2:
	cmp 	x6, #59
	b.cc	.Lk1_sg59_divsteps$3
	str 	x9, [x1]
	str 	x2, [x1, #8]
	str 	x3, [x1, #16]
	str 	x4, [x1, #24]
	ret
.Lmul_4x4_9x29$1:
	movz	x1, #65535
	movk	x1, #8191, lsl #16
	ldr 	x4, [x3]
	ldr 	x5, [x3, #8]
	ldr 	x6, [x3, #16]
	ldr 	x7, [x3, #24]
	and 	x9, x4, x1
	str 	x9, [sp]
	lsr 	x9, x4, #29
	and 	x9, x9, x1
	str 	x9, [sp, #8]
	lsr 	x4, x4, #58
	lsl 	x8, x5, #6
	orr 	x4, x4, x8
	and 	x4, x4, x1
	str 	x4, [sp, #16]
	lsr 	x4, x5, #23
	and 	x4, x4, x1
	str 	x4, [sp, #24]
	lsr 	x4, x5, #52
	lsl 	x5, x6, #12
	orr 	x4, x4, x5
	and 	x4, x4, x1
	str 	x4, [sp, #32]
	lsr 	x4, x6, #17
	and 	x4, x4, x1
	str 	x4, [sp, #40]
	lsr 	x4, x6, #46
	lsl 	x5, x7, #18
	orr 	x4, x4, x5
	and 	x4, x4, x1
	str 	x4, [sp, #48]
	lsr 	x4, x7, #11
	and 	x4, x4, x1
	str 	x4, [sp, #56]
	lsr 	x4, x7, #40
	str 	x4, [sp, #64]
	ldr 	x4, [x2]
	ldr 	x5, [x2, #8]
	ldr 	x3, [x2, #16]
	ldr 	x7, [x2, #24]
	and 	x6, x4, x1
	str 	x6, [sp, #72]
	lsr 	x6, x4, #29
	and 	x6, x6, x1
	str 	x6, [sp, #80]
	lsr 	x4, x4, #58
	lsl 	x8, x5, #6
	orr 	x4, x4, x8
	and 	x4, x4, x1
	str 	x4, [sp, #88]
	lsr 	x4, x5, #23
	and 	x4, x4, x1
	str 	x4, [sp, #96]
	lsr 	x4, x5, #52
	lsl 	x5, x3, #12
	orr 	x4, x4, x5
	and 	x4, x4, x1
	str 	x4, [sp, #104]
	lsr 	x4, x3, #17
	and 	x4, x4, x1
	str 	x4, [sp, #112]
	lsr 	x4, x3, #46
	lsl 	x5, x7, #18
	orr 	x4, x4, x5
	and 	x4, x4, x1
	str 	x4, [sp, #120]
	lsr 	x4, x7, #11
	and 	x4, x4, x1
	str 	x4, [sp, #128]
	lsr 	x4, x7, #40
	str 	x4, [sp, #136]
	ldr 	x2, [sp]
	ldr 	x3, [sp, #8]
	ldr 	x4, [sp, #16]
	ldr 	x5, [sp, #24]
	ldr 	x6, [sp, #32]
	ldr 	x7, [sp, #40]
	ldr 	x8, [sp, #48]
	ldr 	x9, [sp, #56]
	ldr 	x10, [sp, #64]
	ldr 	x11, [sp, #72]
	ldr 	x12, [sp, #80]
	ldr 	x13, [sp, #88]
	ldr 	x14, [sp, #96]
	ldr 	x15, [sp, #104]
	ldr 	x16, [sp, #112]
	ldr 	x17, [sp, #120]
	ldr 	x19, [sp, #128]
	ldr 	x20, [sp, #136]
	mul 	x21, x2, x11
	and 	x22, x21, x1
	str 	x22, [sp, #144]
	lsr 	x21, x21, #29
	madd	x21, x2, x12, x21
	madd	x21, x3, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #152]
	lsr 	x21, x21, #29
	madd	x21, x2, x13, x21
	madd	x21, x3, x12, x21
	madd	x21, x4, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #160]
	lsr 	x21, x21, #29
	madd	x21, x2, x14, x21
	madd	x21, x3, x13, x21
	madd	x21, x4, x12, x21
	madd	x21, x5, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #168]
	lsr 	x21, x21, #29
	madd	x21, x2, x15, x21
	madd	x21, x3, x14, x21
	madd	x21, x4, x13, x21
	madd	x21, x5, x12, x21
	madd	x21, x6, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #176]
	lsr 	x21, x21, #29
	madd	x21, x2, x16, x21
	madd	x21, x3, x15, x21
	madd	x21, x4, x14, x21
	madd	x21, x5, x13, x21
	madd	x21, x6, x12, x21
	madd	x21, x7, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #184]
	lsr 	x21, x21, #29
	madd	x21, x2, x17, x21
	madd	x21, x3, x16, x21
	madd	x21, x4, x15, x21
	madd	x21, x5, x14, x21
	madd	x21, x6, x13, x21
	madd	x21, x7, x12, x21
	madd	x21, x8, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #192]
	lsr 	x21, x21, #29
	madd	x21, x2, x19, x21
	madd	x21, x3, x17, x21
	madd	x21, x4, x16, x21
	madd	x21, x5, x15, x21
	madd	x21, x6, x14, x21
	madd	x21, x7, x13, x21
	madd	x21, x8, x12, x21
	madd	x21, x9, x11, x21
	and 	x22, x21, x1
	str 	x22, [sp, #200]
	lsr 	x21, x21, #29
	madd	x2, x2, x20, x21
	madd	x2, x3, x19, x2
	madd	x2, x4, x17, x2
	madd	x2, x5, x16, x2
	madd	x2, x6, x15, x2
	madd	x2, x7, x14, x2
	madd	x2, x8, x13, x2
	madd	x2, x9, x12, x2
	madd	x2, x10, x11, x2
	and 	x11, x2, x1
	str 	x11, [sp, #208]
	lsr 	x11, x2, #29
	madd	x2, x3, x20, x11
	madd	x2, x4, x19, x2
	madd	x2, x5, x17, x2
	madd	x2, x6, x16, x2
	madd	x2, x7, x15, x2
	madd	x2, x8, x14, x2
	madd	x2, x9, x13, x2
	madd	x2, x10, x12, x2
	and 	x11, x2, x1
	str 	x11, [sp, #216]
	lsr 	x11, x2, #29
	madd	x2, x4, x20, x11
	madd	x2, x5, x19, x2
	madd	x2, x6, x17, x2
	madd	x2, x7, x16, x2
	madd	x2, x8, x15, x2
	madd	x2, x9, x14, x2
	madd	x2, x10, x13, x2
	and 	x4, x2, x1
	str 	x4, [sp, #224]
	lsr 	x11, x2, #29
	madd	x2, x5, x20, x11
	madd	x2, x6, x19, x2
	madd	x2, x7, x17, x2
	madd	x2, x8, x16, x2
	madd	x2, x9, x15, x2
	madd	x2, x10, x14, x2
	and 	x4, x2, x1
	str 	x4, [sp, #232]
	lsr 	x11, x2, #29
	madd	x2, x6, x20, x11
	madd	x2, x7, x19, x2
	madd	x2, x8, x17, x2
	madd	x2, x9, x16, x2
	madd	x2, x10, x15, x2
	and 	x4, x2, x1
	str 	x4, [sp, #240]
	lsr 	x11, x2, #29
	madd	x2, x7, x20, x11
	madd	x2, x8, x19, x2
	madd	x2, x9, x17, x2
	madd	x2, x10, x16, x2
	and 	x4, x2, x1
	str 	x4, [sp, #248]
	lsr 	x11, x2, #29
	madd	x2, x8, x20, x11
	madd	x2, x9, x19, x2
	madd	x2, x10, x17, x2
	and 	x4, x2, x1
	str 	x4, [sp, #256]
	lsr 	x11, x2, #29
	madd	x2, x9, x20, x11
	madd	x2, x10, x19, x2
	and 	x4, x2, x1
	str 	x4, [sp, #264]
	lsr 	x11, x2, #29
	madd	x2, x10, x20, x11
	and 	x4, x2, x1
	str 	x4, [sp, #272]
	lsr 	x11, x2, #29
	str 	x11, [sp, #280]
	ldr 	x1, [sp, #144]
	ldr 	x2, [sp, #152]
	ldr 	x3, [sp, #160]
	ldr 	x4, [sp, #168]
	ldr 	x5, [sp, #176]
	ldr 	x7, [sp, #184]
	lsl 	x6, x2, #29
	orr 	x6, x1, x6
	lsl 	x8, x3, #58
	orr 	x6, x6, x8
	str 	x6, [x0]
	lsr 	x6, x3, #6
	lsl 	x8, x4, #23
	orr 	x4, x6, x8
	lsl 	x8, x5, #52
	orr 	x4, x4, x8
	str 	x4, [x0, #8]
	ldr 	x8, [sp, #192]
	ldr 	x9, [sp, #200]
	ldr 	x10, [sp, #208]
	lsr 	x4, x5, #12
	lsl 	x5, x7, #17
	orr 	x4, x4, x5
	lsl 	x5, x8, #46
	orr 	x4, x4, x5
	str 	x4, [x0, #16]
	lsr 	x4, x8, #18
	lsl 	x5, x9, #11
	orr 	x4, x4, x5
	lsl 	x5, x10, #40
	orr 	x4, x4, x5
	str 	x4, [x0, #24]
	ldr 	x11, [sp, #216]
	ldr 	x12, [sp, #224]
	ldr 	x13, [sp, #232]
	ldr 	x14, [sp, #240]
	ldr 	x15, [sp, #248]
	lsr 	x4, x10, #24
	lsl 	x5, x11, #5
	orr 	x4, x4, x5
	lsl 	x5, x12, #34
	orr 	x4, x4, x5
	lsl 	x5, x13, #63
	orr 	x4, x4, x5
	str 	x4, [x0, #32]
	lsr 	x4, x13, #1
	lsl 	x5, x14, #28
	orr 	x4, x4, x5
	lsl 	x5, x15, #57
	orr 	x4, x4, x5
	str 	x4, [x0, #40]
	ldr 	x16, [sp, #256]
	ldr 	x17, [sp, #264]
	ldr 	x1, [sp, #272]
	ldr 	x2, [sp, #280]
	lsr 	x4, x15, #7
	lsl 	x5, x16, #22
	orr 	x4, x4, x5
	lsl 	x5, x17, #51
	orr 	x4, x4, x5
	str 	x4, [x0, #48]
	lsr 	x4, x17, #13
	lsl 	x5, x1, #16
	orr 	x4, x4, x5
	lsl 	x5, x2, #45
	orr 	x4, x4, x5
	str 	x4, [x0, #56]
	ret
	.ident	"Jasmin Compiler 2026.09.0"
	.section	".note.GNU-stack", "", %progbits
