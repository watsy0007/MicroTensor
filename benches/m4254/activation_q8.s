	.arch armv8.2-a+dotprod+crc+fp16
	.file	"activation_q8.c"
	.text
	.align	2
	.p2align 5,,15
	.global	mt_activation_sdot_available
	.type	mt_activation_sdot_available, %function
mt_activation_sdot_available:
.LFB3893:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	mov	w0, 1
	mov	x29, sp
	ldp	x29, x30, [sp], 16
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	ret
	.cfi_endproc
.LFE3893:
	.size	mt_activation_sdot_available, .-mt_activation_sdot_available
	.align	2
	.p2align 5,,15
	.global	mt_activation_quantize
	.type	mt_activation_quantize, %function
mt_activation_quantize:
.LFB3895:
	.cfi_startproc
	cmp	x2, 0
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	ccmp	x3, 0, 4, ne
	ccmp	x0, 0, 4, ne
	mov	x29, sp
	cset	w4, ne
	cmp	x1, 0
	cset	w5, gt
	tst	w5, w4
	beq	.L5
	ands	x4, x1, -4611686018427387873
	beq	.L27
.L5:
	mov	w0, -1
.L4:
	ldp	x29, x30, [sp], 16
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x7, 0
	ret
.L27:
	.cfi_restore_state
	mov	w6, -16777216
	.p2align 5,,15
.L6:
	ldr	w5, [x0, x4, lsl 2]
	add	x4, x4, 1
	cmp	w6, w5, lsl 1
	bls	.L5
	cmp	x1, x4
	bgt	.L6
	asr	x1, x1, 5
	mov	w4, 1123942400
	fmov	s26, w4
	movi	v27.4s, 0
	add	x4, x0, x1, lsl 7
	dup	v28.4s, v26.s[0]
	adrp	x1, .LC0
	ldr	q29, [x1, #:lo12:.LC0]
	b	.L7
	.p2align 2,,3
.L12:
	str	s31, [x3]
.L8:
	add	x6, x2, 32
	add	x5, x0, 128
	cmp	x6, x0
	ccmp	x2, x5, 2, hi
	bcc	.L15
	dup	v30.4s, v30.s[0]
	ldp	q31, q23, [x0]
	ldp	q25, q24, [x0, 32]
	fdiv	v23.4s, v23.4s, v30.4s
	fdiv	v31.4s, v31.4s, v30.4s
	fdiv	v25.4s, v25.4s, v30.4s
	fdiv	v24.4s, v24.4s, v30.4s
	frinta	v23.4s, v23.4s
	frinta	v31.4s, v31.4s
	fminnm	v23.4s, v23.4s, v28.4s
	frinta	v25.4s, v25.4s
	fminnm	v31.4s, v31.4s, v28.4s
	fmaxnm	v23.4s, v23.4s, v29.4s
	frinta	v24.4s, v24.4s
	fminnm	v25.4s, v25.4s, v28.4s
	fmaxnm	v31.4s, v31.4s, v29.4s
	fcvtzs	v23.4s, v23.4s
	fminnm	v24.4s, v24.4s, v28.4s
	fmaxnm	v25.4s, v25.4s, v29.4s
	fcvtzs	v31.4s, v31.4s
	fmaxnm	v24.4s, v24.4s, v29.4s
	fcvtzs	v25.4s, v25.4s
	uzp1	v31.8h, v31.8h, v23.8h
	fcvtzs	v24.4s, v24.4s
	uzp1	v25.8h, v25.8h, v24.8h
	uzp1	v31.16b, v31.16b, v25.16b
	str	q31, [x2]
	ldp	q31, q23, [x0, 64]
	ldp	q25, q24, [x0, 96]
	fdiv	v23.4s, v23.4s, v30.4s
	fdiv	v24.4s, v24.4s, v30.4s
	fdiv	v31.4s, v31.4s, v30.4s
	fdiv	v25.4s, v25.4s, v30.4s
	frinta	v23.4s, v23.4s
	fminnm	v23.4s, v23.4s, v28.4s
	frinta	v31.4s, v31.4s
	fmaxnm	v23.4s, v23.4s, v29.4s
	frinta	v30.4s, v25.4s
	frinta	v25.4s, v24.4s
	fminnm	v31.4s, v31.4s, v28.4s
	fcvtzs	v24.4s, v23.4s
	fminnm	v30.4s, v30.4s, v28.4s
	fminnm	v25.4s, v25.4s, v28.4s
	fmaxnm	v31.4s, v31.4s, v29.4s
	fmaxnm	v30.4s, v30.4s, v29.4s
	fmaxnm	v25.4s, v25.4s, v29.4s
	fcvtzs	v31.4s, v31.4s
	fcvtzs	v30.4s, v30.4s
	fcvtzs	v25.4s, v25.4s
	uzp1	v31.8h, v31.8h, v24.8h
	uzp1	v30.8h, v30.8h, v25.8h
	uzp1	v31.16b, v31.16b, v30.16b
	str	q31, [x2, 16]
.L9:
	mov	x2, x6
	add	x3, x3, 4
	mov	x0, x5
	cmp	x4, x5
	beq	.L16
.L7:
	ldp	q31, q24, [x0]
	ldp	q30, q25, [x0, 32]
	fabs	v31.4s, v31.4s
	fabs	v24.4s, v24.4s
	fabs	v30.4s, v30.4s
	fabs	v25.4s, v25.4s
	fmaxnm	v31.4s, v31.4s, v27.4s
	fmaxnm	v31.4s, v31.4s, v24.4s
	fmaxnm	v31.4s, v31.4s, v30.4s
	ldp	q30, q24, [x0, 64]
	fmaxnm	v31.4s, v31.4s, v25.4s
	fabs	v30.4s, v30.4s
	fabs	v24.4s, v24.4s
	fmaxnm	v31.4s, v31.4s, v30.4s
	ldp	q25, q30, [x0, 96]
	fmaxnm	v31.4s, v31.4s, v24.4s
	fabs	v25.4s, v25.4s
	fabs	v30.4s, v30.4s
	fmaxnm	v31.4s, v31.4s, v25.4s
	fmaxnm	v31.4s, v30.4s, v31.4s
	fmaxnmv	s31, v31.4s
	fdiv	s25, s31, s26
	fcmp	s31, #0.0
	fmov	s30, s31
	fccmp	s25, s27, 0, ne
	beq	.L12
	fcmp	s25, #0.0
	str	s25, [x3]
	bne	.L14
	add	x6, x2, 32
	add	x5, x0, 128
	stp	xzr, xzr, [x2]
	stp	xzr, xzr, [x2, 16]
	b	.L9
.L16:
	mov	w0, 0
	b	.L4
.L15:
	mov	w7, 1123942400
	mov	x1, 0
	fmov	s24, w7
	mov	w7, -1023541248
	fmov	s25, w7
	.p2align 5,,15
.L10:
	ldr	s31, [x0, x1, lsl 2]
	fdiv	s31, s31, s30
	frinta	s31, s31
	fminnm	s31, s31, s24
	fmaxnm	s31, s31, s25
	fcvtzs	s31, s31
	str	b31, [x2, x1]
	add	x1, x1, 1
	cmp	x1, 32
	bne	.L10
	b	.L9
.L14:
	fmov	s30, s25
	b	.L8
	.cfi_endproc
.LFE3895:
	.size	mt_activation_quantize, .-mt_activation_quantize
	.align	2
	.p2align 5,,15
	.global	mt_activation_matvec
	.type	mt_activation_matvec, %function
mt_activation_matvec:
.LFB3899:
	.cfi_startproc
	cmp	x1, 0
	ccmp	x3, 0, 4, ne
	beq	.L29
	cmp	x4, 0
	ccmp	x6, 0, 4, ne
	cset	w8, ne
	cmp	x5, 0
	cset	w9, gt
	tst	w9, w8
	beq	.L29
	tst	x5, -4611686018427387873
	beq	.L55
.L29:
	mov	w0, -1
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x7, 0
	mov	x8, 0
	mov	x9, 0
	mov	x10, 0
	mov	x11, 0
	mov	x12, 0
	mov	x13, 0
	mov	x14, 0
	mov	x15, 0
	mov	x16, 0
	mov	x17, 0
	mov	x18, 0
	ret
.L55:
	cmp	x7, 0
	ccmp	x2, 0, 4, gt
	ccmp	w0, 1, 2, gt
	bhi	.L29
	asr	x5, x5, 5
	add	x17, x5, x5, lsl 4
	lsl	x17, x17, 1
	udiv	x8, x2, x17
	msub	x14, x8, x17, x2
	cbnz	x14, .L29
	cmp	x7, x8
	bne	.L29
	movi	v29.4s, 0
	add	x13, x3, x5, lsl 5
	mvni	v23.4s, 0xff
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	mov	x16, 0
	mov	w15, 112
	mov	w18, 512
	mov	x29, sp
.L30:
	movi	v22.2s, #0
	mov	x12, x4
	add	x10, x1, x16
	mov	x9, x3
	b	.L37
	.p2align 2,,3
.L57:
	lsl	w8, w5, 1
	tbnz	x5, 9, .L39
	tbnz	x5, 8, .L34
	lsl	w8, w5, 3
	tbnz	x5, 7, .L40
	tbnz	x5, 6, .L34
	lsl	w8, w5, 5
	tbnz	x5, 5, .L41
	tbnz	x5, 4, .L34
	lsl	w8, w5, 7
	tbnz	x5, 3, .L42
	lsl	w11, w5, 8
	tbnz	x5, 2, .L34
	tst	x2, 2
	csel	w8, w11, w18, ne
.L34:
	lsl	w5, w5, 22
	ubfiz	w8, w8, 14, 9
	clz	w5, w5
	sub	w5, w15, w5
	orr	w8, w8, w5, lsl 23
.L35:
	lsl	w2, w2, 16
	ldr	s30, [x12], 4
	and	w2, w2, -2147483648
	scvtf	s31, s31
	orr	w2, w2, w8
	fmov	s28, w2
	add	x9, x9, 32
	add	x10, x10, 34
	fmul	s30, s30, s28
	fmul	s31, s30, s31
	fadd	s22, s22, s31
	cmp	x13, x9
	beq	.L56
.L37:
	ldr	q30, [x10, 2]
	cmp	w0, 1
	bne	.L31
	mov	v31.16b, v29.16b
	ldp	q27, q28, [x9]
	sdot	v31.4s, v30.16b, v27.16b
	ldr	q30, [x10, 18]
	sdot	v31.4s, v30.16b, v28.16b
.L32:
	addv	s31, v31.4s
	ldrh	w2, [x10]
	ands	w5, w2, 1023
	ubfx	x30, x2, 10, 5
	cset	w11, ne
	cmp	w30, 0
	ccmp	w11, 0, 4, eq
	bne	.L57
	mov	w8, 0
	cbz	w30, .L35
	lsl	w5, w5, 13
	add	w8, w30, 112
	orr	w11, w5, w11, lsl 22
	cmp	w30, 31
	orr	w11, w11, 2139095040
	orr	w8, w5, w8, lsl 23
	csel	w8, w8, w11, ne
	b	.L35
	.p2align 2,,3
.L31:
	cmge	v19.16b, v30.16b, #0
	zip1	v31.16b, v30.16b, v29.16b
	ldp	q7, q26, [x9]
	sxtl	v28.8h, v19.8b
	ldr	q25, [x10, 18]
	zip2	v30.16b, v30.16b, v29.16b
	sxtl2	v19.8h, v19.16b
	zip1	v16.8h, v31.8h, v29.8h
	uaddw	v24.4s, v23.4s, v31.4h
	sxtl	v5.8h, v7.8b
	sxtl	v18.4s, v28.4h
	zip1	v2.8h, v30.8h, v29.8h
	uaddw	v3.4s, v23.4s, v30.4h
	sxtl2	v20.4s, v28.8h
	bsl	v18.16b, v16.16b, v24.16b
	zip2	v1.8h, v31.8h, v29.8h
	cmge	v27.16b, v25.16b, #0
	sxtl2	v7.8h, v7.16b
	sxtl	v17.4s, v19.4h
	sxtl	v28.4s, v5.4h
	uaddw2	v24.4s, v23.4s, v31.8h
	zip1	v4.16b, v25.16b, v29.16b
	bsl	v17.16b, v2.16b, v3.16b
	sxtl	v16.8h, v27.8b
	bit	v24.16b, v1.16b, v20.16b
	sxtl2	v6.4s, v19.8h
	sxtl	v31.4s, v7.4h
	zip2	v2.8h, v30.8h, v29.8h
	mul	v28.4s, v28.4s, v18.4s
	sxtl2	v5.4s, v5.8h
	sxtl2	v27.8h, v27.16b
	uaddw2	v30.4s, v23.4s, v30.8h
	zip2	v25.16b, v25.16b, v29.16b
	mla	v28.4s, v5.4s, v24.4s
	sxtl	v20.8h, v26.8b
	bit	v30.16b, v2.16b, v6.16b
	sxtl	v24.4s, v27.4h
	mul	v31.4s, v31.4s, v17.4s
	sxtl	v18.4s, v16.4h
	sxtl2	v19.4s, v16.8h
	zip1	v1.8h, v4.8h, v29.8h
	uaddw	v16.4s, v23.4s, v4.4h
	zip2	v3.8h, v4.8h, v29.8h
	sxtl2	v7.4s, v7.8h
	uaddw2	v4.4s, v23.4s, v4.8h
	sxtl2	v26.8h, v26.16b
	sxtl	v5.4s, v20.4h
	mla	v31.4s, v30.4s, v7.4s
	bsl	v18.16b, v1.16b, v16.16b
	mov	v30.16b, v28.16b
	zip1	v6.8h, v25.8h, v29.8h
	uaddw	v17.4s, v23.4s, v25.4h
	zip2	v16.8h, v25.8h, v29.8h
	mov	v28.16b, v24.16b
	sxtl2	v20.4s, v20.8h
	sxtl2	v27.4s, v27.8h
	uaddw2	v25.4s, v23.4s, v25.8h
	bsl	v19.16b, v3.16b, v4.16b
	sxtl	v24.4s, v26.4h
	mla	v30.4s, v5.4s, v18.4s
	bsl	v28.16b, v6.16b, v17.16b
	sxtl2	v26.4s, v26.8h
	bsl	v27.16b, v16.16b, v25.16b
	mla	v31.4s, v20.4s, v19.4s
	mla	v30.4s, v24.4s, v28.4s
	mla	v31.4s, v27.4s, v26.4s
	add	v31.4s, v31.4s, v30.4s
	b	.L32
.L56:
	str	s22, [x6, x14, lsl 2]
	add	x14, x14, 1
	add	x16, x16, x17
	cmp	x7, x14
	bgt	.L30
	mov	w0, 0
	ldp	x29, x30, [sp], 16
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x7, 0
	mov	x8, 0
	mov	x9, 0
	mov	x10, 0
	mov	x11, 0
	mov	x12, 0
	mov	x13, 0
	mov	x14, 0
	mov	x15, 0
	mov	x16, 0
	mov	x17, 0
	mov	x18, 0
	ret
.L39:
	.cfi_restore_state
	mov	w8, w5
	b	.L34
.L40:
	lsl	w8, w5, 2
	b	.L34
.L41:
	lsl	w8, w5, 4
	b	.L34
.L42:
	lsl	w8, w5, 6
	b	.L34
	.cfi_endproc
.LFE3899:
	.size	mt_activation_matvec, .-mt_activation_matvec
	.align	2
	.p2align 5,,15
	.global	mt_activation_kernel_available
	.type	mt_activation_kernel_available, %function
mt_activation_kernel_available:
.LFB3905:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	cmp	w0, 5
	cset	w0, ls
	mov	x29, sp
	ldp	x29, x30, [sp], 16
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	ret
	.cfi_endproc
.LFE3905:
	.size	mt_activation_kernel_available, .-mt_activation_kernel_available
	.align	2
	.p2align 5,,15
	.global	mt_activation_matvec_kernel
	.type	mt_activation_matvec_kernel, %function
mt_activation_matvec_kernel:
.LFB3906:
	.cfi_startproc
	sub	sp, sp, #160
	.cfi_def_cfa_offset 160
	adrp	x8, :got:__stack_chk_guard
	ldr	x8, [x8, :got_lo12:__stack_chk_guard]
	stp	x29, x30, [sp, 96]
	.cfi_offset 29, -64
	.cfi_offset 30, -56
	add	x29, sp, 96
	stp	x7, x4, [sp]
	stp	x19, x20, [sp, 112]
	.cfi_offset 19, -48
	.cfi_offset 20, -40
	mov	x19, x6
	mov	x20, x3
	stp	x21, x22, [sp, 128]
	.cfi_offset 21, -32
	.cfi_offset 22, -24
	mov	x21, x1
	mov	x22, x5
	stp	x23, x24, [sp, 144]
	.cfi_offset 23, -16
	.cfi_offset 24, -8
	mov	x24, x2
	mov	w23, w0
	ldr	x1, [x8]
	str	x1, [sp, 88]
	mov	x1, 0
	bl	mt_activation_kernel_available
	cbz	w0, .L61
	ldp	x7, x4, [sp]
	cmp	w23, 1
	ble	.L203
	cmp	x21, 0
	ccmp	x20, 0, 4, ne
	beq	.L61
	cmp	x4, 0
	ccmp	x19, 0, 4, ne
	cset	w0, ne
	cmp	x22, 0
	cset	w1, gt
	tst	w1, w0
	beq	.L61
	tst	x22, -4611686018427387873
	beq	.L204
.L61:
	mov	w0, -1
.L60:
	adrp	x1, :got:__stack_chk_guard
	ldr	x1, [x1, :got_lo12:__stack_chk_guard]
	ldr	x3, [sp, 88]
	ldr	x2, [x1]
	subs	x3, x3, x2
	mov	x2, 0
	bne	.L199
	ldp	x29, x30, [sp, 96]
	ldp	x19, x20, [sp, 112]
	ldp	x21, x22, [sp, 128]
	ldp	x23, x24, [sp, 144]
	add	sp, sp, 160
	.cfi_remember_state
	.cfi_restore 23
	.cfi_restore 24
	.cfi_restore 21
	.cfi_restore 22
	.cfi_restore 19
	.cfi_restore 20
	.cfi_restore 29
	.cfi_restore 30
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x7, 0
	mov	x8, 0
	mov	x9, 0
	mov	x10, 0
	mov	x11, 0
	mov	x12, 0
	mov	x13, 0
	mov	x14, 0
	mov	x15, 0
	mov	x16, 0
	mov	x17, 0
	mov	x18, 0
	ret
	.p2align 2,,3
.L204:
	.cfi_restore_state
	cmp	x7, 0
	ccmp	x24, 0, 4, gt
	ble	.L61
	asr	x12, x22, 5
	add	x16, x12, x12, lsl 4
	lsl	x16, x16, 1
	udiv	x0, x24, x16
	msub	x8, x0, x16, x24
	cbnz	x8, .L61
	cmp	x0, x7
	bne	.L61
	cmp	w23, 4
	beq	.L64
	bgt	.L65
	cmp	w23, 2
	beq	.L205
	lsr	x14, x12, 1
	mov	x13, x21
	movi	v22.4s, 0
	mov	w9, 112
	add	x10, x4, x14, lsl 3
	lsl	x15, x14, 1
	add	x18, x14, x14, lsl 4
	add	x17, x20, x14, lsl 6
	mov	x14, x10
	mov	w11, 512
	.p2align 5,,15
.L72:
	mov	x2, x13
	cmp	x12, 1
	beq	.L206
	movi	v27.4s, 0
	mov	x6, x4
	mov	x5, x20
	mov	x3, x13
	mov	v26.16b, v27.16b
	b	.L98
	.p2align 2,,3
.L208:
	lsl	w2, w1, 1
	tbnz	x1, 9, .L137
	tbnz	x1, 8, .L86
	lsl	w2, w1, 3
	tbnz	x1, 7, .L138
	tbnz	x1, 6, .L86
	lsl	w2, w1, 5
	tbnz	x1, 5, .L139
	tbnz	x1, 4, .L86
	lsl	w2, w1, 7
	tbnz	x1, 3, .L140
	lsl	w21, w1, 8
	tbnz	x1, 2, .L86
	tst	x0, 2
	csel	w2, w21, w11, ne
.L86:
	lsl	w1, w1, 22
	ubfiz	w2, w2, 14, 9
	clz	w1, w1
	sub	w1, w9, w1
	orr	w2, w2, w1, lsl 23
.L87:
	lsl	w1, w0, 16
	ldrh	w0, [x3, 34]
	and	w1, w1, -2147483648
	ldr	s29, [x6, 4]
	scvtf	v31.4s, v31.4s
	orr	w1, w1, w2
	fmov	s30, w1
	ands	w2, w0, 1023
	ubfx	x22, x0, 10, 5
	cset	w21, ne
	fmul	s28, s28, s30
	cmp	w22, 0
	mov	v30.16b, v22.16b
	ccmp	w21, 0, 4, eq
	ldr	q24, [x3, 36]
	fmul	v31.4s, v31.4s, v28.s[0]
	ldr	q28, [x3, 52]
	ldp	q23, q25, [x5, 32]
	sdot	v30.4s, v24.16b, v23.16b
	sdot	v30.4s, v28.16b, v25.16b
	fadd	v27.4s, v27.4s, v31.4s
	beq	.L207
	lsl	w21, w2, 1
	tbnz	x2, 9, .L131
	tbnz	x2, 8, .L81
	lsl	w21, w2, 3
	tbnz	x2, 7, .L132
	tbnz	x2, 6, .L81
	lsl	w21, w2, 5
	tbnz	x2, 5, .L133
	tbnz	x2, 4, .L81
	lsl	w21, w2, 7
	tbnz	x2, 3, .L134
	lsl	w1, w2, 8
	tbnz	x2, 2, .L81
	tst	x0, 2
	csel	w21, w1, w11, ne
.L81:
	lsl	w1, w2, 22
	ubfiz	w21, w21, 14, 9
	clz	w1, w1
	sub	w1, w9, w1
	orr	w1, w21, w1, lsl 23
.L82:
	lsl	w0, w0, 16
	add	x6, x6, 8
	and	w0, w0, -2147483648
	add	x3, x3, 68
	orr	w0, w0, w1
	fmov	s31, w0
	scvtf	v30.4s, v30.4s
	add	x5, x5, 64
	fmul	s29, s29, s31
	fmul	v30.4s, v30.4s, v29.s[0]
	fadd	v26.4s, v26.4s, v30.4s
	cmp	x6, x10
	beq	.L84
.L98:
	mov	v31.16b, v22.16b
	ldrh	w0, [x3]
	ldr	q30, [x3, 2]
	ands	w1, w0, 1023
	ubfx	x21, x0, 10, 5
	cset	w22, ne
	cmp	w21, 0
	ldr	s28, [x6]
	ldp	q25, q29, [x5]
	sdot	v31.4s, v30.16b, v25.16b
	ccmp	w22, 0, 4, eq
	ldr	q30, [x3, 18]
	sdot	v31.4s, v30.16b, v29.16b
	bne	.L208
	mov	w2, 0
	cbz	w21, .L87
	lsl	w1, w1, 13
	cmp	w21, 31
	beq	.L88
	add	w21, w21, 112
	orr	w2, w1, w21, lsl 23
	b	.L87
	.p2align 2,,3
.L203:
	adrp	x0, :got:__stack_chk_guard
	ldr	x0, [x0, :got_lo12:__stack_chk_guard]
	ldr	x2, [sp, 88]
	ldr	x1, [x0]
	subs	x2, x2, x1
	mov	x1, 0
	bne	.L199
	ldp	x29, x30, [sp, 96]
	mov	x6, x19
	mov	x5, x22
	mov	x3, x20
	mov	x2, x24
	mov	x1, x21
	ldp	x19, x20, [sp, 112]
	mov	w0, w23
	ldp	x21, x22, [sp, 128]
	ldp	x23, x24, [sp, 144]
	add	sp, sp, 160
	.cfi_remember_state
	.cfi_restore 23
	.cfi_restore 24
	.cfi_restore 21
	.cfi_restore 22
	.cfi_restore 19
	.cfi_restore 20
	.cfi_restore 29
	.cfi_restore 30
	.cfi_def_cfa_offset 0
	b	mt_activation_matvec
.L205:
	.cfi_restore_state
	add	x12, x20, x12, lsl 5
	mov	x13, 0
	mov	w14, 512
	mov	w11, 112
	.p2align 5,,15
.L79:
	movi	v29.4s, 0
	mov	x10, x4
	add	x5, x21, x13
	mov	x3, x20
	b	.L78
	.p2align 2,,3
.L73:
	lsl	w2, w1, 1
	tbnz	x1, 9, .L125
	tbnz	x1, 8, .L76
	lsl	w2, w1, 3
	tbnz	x1, 7, .L126
	tbnz	x1, 6, .L76
	lsl	w2, w1, 5
	tbnz	x1, 5, .L127
	tbnz	x1, 4, .L76
	lsl	w2, w1, 7
	tbnz	x1, 3, .L128
	lsl	w6, w1, 8
	tbnz	x1, 2, .L76
	tst	x0, 2
	csel	w2, w6, w14, ne
.L76:
	lsl	w1, w1, 22
	ubfiz	w2, w2, 14, 9
	clz	w1, w1
	sub	w1, w11, w1
	orr	w2, w2, w1, lsl 23
.L75:
	lsl	w0, w0, 16
	add	x3, x3, 32
	and	w0, w0, -2147483648
	add	x10, x10, 4
	orr	w0, w0, w2
	fmov	s28, w0
	scvtf	v31.4s, v31.4s
	add	x5, x5, 34
	fmul	s30, s30, s28
	fmul	v31.4s, v31.4s, v30.s[0]
	fadd	v29.4s, v29.4s, v31.4s
	cmp	x3, x12
	beq	.L209
.L78:
	movi	v31.4s, 0
	ldrh	w0, [x5]
	ldr	q28, [x5, 2]
	ands	w1, w0, 1023
	ubfx	x6, x0, 10, 5
	cset	w9, ne
	cmp	w6, 0
	ldr	s30, [x10]
	ldp	q26, q27, [x3]
	sdot	v31.4s, v28.16b, v26.16b
	ccmp	w9, 0, 4, eq
	ldr	q28, [x5, 18]
	sdot	v31.4s, v28.16b, v27.16b
	bne	.L73
	mov	w2, 0
	cbz	w6, .L75
	lsl	w1, w1, 13
	cmp	w6, 31
	beq	.L77
	add	w6, w6, 112
	orr	w2, w1, w6, lsl 23
	b	.L75
	.p2align 2,,3
.L207:
	mov	w1, 0
	cbz	w22, .L82
	lsl	w2, w2, 13
	add	w1, w22, 112
	orr	w21, w2, w21, lsl 22
	cmp	w22, 31
	orr	w21, w21, 2139095040
	orr	w1, w2, w1, lsl 23
	csel	w1, w1, w21, ne
	b	.L82
	.p2align 2,,3
.L209:
	faddp	v29.4s, v29.4s, v29.4s
	add	x13, x13, x16
	faddp	v29.4s, v29.4s, v29.4s
	str	s29, [x19, x8, lsl 2]
	add	x8, x8, 1
	cmp	x7, x8
	bgt	.L79
.L80:
	mov	w0, 0
	b	.L60
	.p2align 2,,3
.L84:
	mov	v29.16b, v26.16b
	cmp	x12, x15
	bgt	.L210
.L91:
	fadd	v27.4s, v27.4s, v29.4s
	add	x13, x13, x16
	faddp	v27.4s, v27.4s, v27.4s
	faddp	v27.4s, v27.4s, v27.4s
	str	s27, [x19, x8, lsl 2]
	add	x8, x8, 1
	cmp	x7, x8
	bgt	.L72
	mov	w0, 0
	b	.L60
	.p2align 2,,3
.L77:
	orr	w9, w1, w9, lsl 22
	orr	w2, w9, 2139095040
	b	.L75
	.p2align 2,,3
.L88:
	orr	w22, w1, w22, lsl 22
	orr	w2, w22, 2139095040
	b	.L87
	.p2align 2,,3
.L125:
	mov	w2, w1
	b	.L76
	.p2align 2,,3
.L137:
	mov	w2, w1
	b	.L86
	.p2align 2,,3
.L131:
	mov	w21, w2
	b	.L81
	.p2align 2,,3
.L210:
	add	x2, x13, x18, lsl 2
	mov	x3, x17
	mov	x21, x14
.L97:
	mov	v31.16b, v22.16b
	ldrh	w0, [x2]
	ldr	q26, [x2, 2]
	ands	w1, w0, 1023
	ubfx	x6, x0, 10, 5
	cset	w5, ne
	cmp	w6, 0
	ldr	s30, [x21]
	ldp	q24, q25, [x3]
	sdot	v31.4s, v26.16b, v24.16b
	ccmp	w5, 0, 4, eq
	ldr	q26, [x2, 18]
	sdot	v31.4s, v26.16b, v25.16b
	beq	.L92
	lsl	w2, w1, 1
	tbnz	x1, 9, .L143
	tbnz	x1, 8, .L93
	lsl	w2, w1, 3
	tbnz	x1, 7, .L144
	tbnz	x1, 6, .L93
	lsl	w2, w1, 5
	tbnz	x1, 5, .L145
	tbnz	x1, 4, .L93
	lsl	w2, w1, 7
	tbnz	x1, 3, .L146
	lsl	w3, w1, 8
	tbnz	x1, 2, .L93
	tst	x0, 2
	mov	w2, 512
	csel	w2, w3, w2, ne
.L93:
	lsl	w1, w1, 22
	ubfiz	w2, w2, 14, 9
	clz	w1, w1
	sub	w1, w9, w1
	orr	w2, w2, w1, lsl 23
.L94:
	scvtf	v31.4s, v31.4s
	lsl	w0, w0, 16
	and	w0, w0, -2147483648
	orr	w0, w0, w2
	fmov	s26, w0
	fmul	s30, s30, s26
	fmul	v31.4s, v31.4s, v30.s[0]
	fadd	v27.4s, v27.4s, v31.4s
	b	.L91
	.p2align 2,,3
.L132:
	lsl	w21, w2, 2
	b	.L81
	.p2align 2,,3
.L138:
	lsl	w2, w1, 2
	b	.L86
	.p2align 2,,3
.L126:
	lsl	w2, w1, 2
	b	.L76
.L127:
	lsl	w2, w1, 4
	b	.L76
.L133:
	lsl	w21, w2, 4
	b	.L81
.L139:
	lsl	w2, w1, 4
	b	.L86
.L92:
	mov	w2, 0
	cbz	w6, .L94
	lsl	w1, w1, 13
	add	w2, w6, 112
	orr	w3, w1, w5, lsl 22
	cmp	w6, 31
	orr	w3, w3, 2139095040
	orr	w2, w1, w2, lsl 23
	csel	w2, w2, w3, ne
	b	.L94
.L134:
	lsl	w21, w2, 6
	b	.L81
.L128:
	lsl	w2, w1, 6
	b	.L76
.L140:
	lsl	w2, w1, 6
	b	.L86
.L65:
	mov	x13, x21
	cmp	w23, 5
	bne	.L61
	movi	v23.4s, 0
	lsr	x0, x12, 1
	add	x3, x4, x0, lsl 3
	lsl	x6, x0, 1
	add	x10, x0, x0, lsl 4
	add	x9, x20, x0, lsl 6
	mov	x5, x3
.L70:
	mov	x0, x13
	cmp	x12, 1
	beq	.L211
.L122:
	movi	v21.4s, 0
	mov	x2, x4
	mov	x1, x20
	mov	x0, x13
	mov	v22.16b, v21.16b
	.p2align 5,,15
.L120:
	ldr	h29, [x0, 34]
	add	x0, x0, 68
	ldp	s26, s31, [x2], 8
	fcvt	s29, h29
	ldr	h28, [x0, -68]
	mov	v30.16b, v23.16b
	ldr	q25, [x0, -66]
	fcvt	s28, h28
	fmul	s29, s29, s31
	ldr	q31, [x0, -50]
	ldp	q24, q27, [x1]
	sdot	v30.4s, v25.16b, v24.16b
	sdot	v30.4s, v31.16b, v27.16b
	fmul	s28, s28, s26
	mov	v31.16b, v23.16b
	ldr	q27, [x0, -32]
	ldp	q25, q26, [x1, 32]
	sdot	v31.4s, v27.16b, v25.16b
	add	x1, x1, 64
	ldr	q27, [x0, -16]
	sdot	v31.4s, v27.16b, v26.16b
	scvtf	v30.4s, v30.4s
	scvtf	v31.4s, v31.4s
	fmul	v30.4s, v30.4s, v28.s[0]
	fmul	v31.4s, v31.4s, v29.s[0]
	fadd	v22.4s, v22.4s, v30.4s
	fadd	v21.4s, v21.4s, v31.4s
	cmp	x2, x3
	bne	.L120
	cmp	x12, x6
	bgt	.L121
	fadd	v22.4s, v22.4s, v21.4s
	faddp	v22.4s, v22.4s, v22.4s
	faddp	v22.4s, v22.4s, v22.4s
	str	s22, [x19, x8, lsl 2]
	add	x8, x8, 1
	cmp	x7, x8
	ble	.L80
	add	x13, x13, x16
	b	.L122
	.p2align 2,,3
.L121:
	add	x0, x13, x10, lsl 2
	mov	x1, x9
	mov	x2, x5
.L123:
	ldr	h30, [x0]
	add	x13, x13, x16
	mov	v31.16b, v23.16b
	ldr	s29, [x2]
	ldr	q27, [x0, 2]
	fcvt	s30, h30
	ldp	q26, q28, [x1]
	sdot	v31.4s, v27.16b, v26.16b
	fmul	s30, s30, s29
	ldr	q29, [x0, 18]
	sdot	v31.4s, v29.16b, v28.16b
	scvtf	v31.4s, v31.4s
	fmul	v31.4s, v31.4s, v30.s[0]
	fadd	v31.4s, v31.4s, v22.4s
	fadd	v31.4s, v31.4s, v21.4s
	faddp	v31.4s, v31.4s, v31.4s
	faddp	v31.4s, v31.4s, v31.4s
	str	s31, [x19, x8, lsl 2]
	add	x8, x8, 1
	cmp	x7, x8
	bgt	.L70
	mov	w0, 0
	b	.L60
.L64:
	lsr	x30, x12, 2
	mov	x13, x21
	movi	v24.4s, 0
	mov	x18, 0
	movi	v25.4s, 0
	add	x15, x4, x30, lsl 4
	lsl	x30, x30, 2
	mov	w14, 112
	mov	w17, 512
	.p2align 5,,15
.L71:
	stp	q24, q24, [sp, 16]
	stp	q24, q24, [sp, 48]
	cmp	x12, 3
	ble	.L173
	mov	x3, x20
	mov	x11, x4
	mov	x6, x13
	.p2align 5,,15
.L119:
	add	x10, sp, 16
	mov	x9, x3
	mov	x5, x6
	mov	x8, 0
.L103:
	mov	v31.16b, v25.16b
	ldrh	w0, [x5]
	ldr	q28, [x5, 2]
	ands	w1, w0, 1023
	ubfx	x22, x0, 10, 5
	cset	w21, ne
	cmp	w22, 0
	ldr	s30, [x11, x8, lsl 2]
	ldr	q29, [x10]
	ccmp	w21, 0, 4, eq
	ldp	q26, q27, [x9]
	sdot	v31.4s, v28.16b, v26.16b
	ldr	q28, [x5, 18]
	sdot	v31.4s, v28.16b, v27.16b
	beq	.L99
	lsl	w2, w1, 1
	tbnz	x1, 9, .L149
	tbnz	x1, 8, .L100
	lsl	w2, w1, 3
	tbnz	x1, 7, .L150
	tbnz	x1, 6, .L100
	lsl	w2, w1, 5
	tbnz	x1, 5, .L151
	tbnz	x1, 4, .L100
	lsl	w2, w1, 7
	tbnz	x1, 3, .L152
	lsl	w21, w1, 8
	tbnz	x1, 2, .L100
	tst	x0, 2
	csel	w2, w21, w17, ne
.L100:
	lsl	w1, w1, 22
	ubfiz	w2, w2, 14, 9
	clz	w1, w1
	sub	w1, w14, w1
	orr	w2, w2, w1, lsl 23
.L101:
	lsl	w0, w0, 16
	add	x8, x8, 1
	and	w0, w0, -2147483648
	add	x5, x5, 34
	orr	w0, w0, w2
	fmov	s28, w0
	scvtf	v31.4s, v31.4s
	add	x9, x9, 32
	fmul	s30, s30, s28
	fmul	v31.4s, v31.4s, v30.s[0]
	fadd	v31.4s, v31.4s, v29.4s
	str	q31, [x10], 16
	cmp	x8, 4
	bne	.L103
	add	x11, x11, 16
	add	x6, x6, 136
	add	x3, x3, 128
	cmp	x11, x15
	bne	.L119
	ldr	q31, [sp, 16]
	mov	x2, x30
	cmp	x12, x30
	ble	.L105
.L118:
	add	x3, x2, x2, lsl 4
	lsl	x5, x2, 5
	mov	v30.16b, v25.16b
	add	x11, x20, x5
	lsl	x6, x3, 1
	add	x3, x13, x3, lsl 1
	lsl	x8, x2, 2
	ldr	q28, [x20, x5]
	ldrh	w0, [x13, x6]
	ldr	q29, [x3, 2]
	sdot	v30.4s, v29.16b, v28.16b
	ands	w1, w0, 1023
	ubfx	x9, x0, 10, 5
	cset	w10, ne
	cmp	w9, 0
	ldr	s29, [x4, x8]
	ldr	q27, [x11, 16]
	ccmp	w10, 0, 4, eq
	ldr	q28, [x3, 18]
	sdot	v30.4s, v28.16b, v27.16b
	beq	.L106
	lsl	w3, w1, 1
	tbnz	x1, 9, .L155
	tbnz	x1, 8, .L107
	lsl	w3, w1, 3
	tbnz	x1, 7, .L156
	tbnz	x1, 6, .L107
	lsl	w3, w1, 5
	tbnz	x1, 5, .L157
	tbnz	x1, 4, .L107
	lsl	w3, w1, 7
	tbnz	x1, 3, .L158
	lsl	w9, w1, 8
	tbnz	x1, 2, .L107
	tst	x0, 2
	csel	w3, w9, w17, ne
.L107:
	lsl	w1, w1, 22
	ubfiz	w3, w3, 14, 9
	clz	w1, w1
	sub	w1, w14, w1
	orr	w3, w3, w1, lsl 23
.L108:
	scvtf	v30.4s, v30.4s
	lsl	w0, w0, 16
	and	w0, w0, -2147483648
	orr	w0, w0, w3
	fmov	s28, w0
	add	x0, x2, 1
	fmul	s29, s29, s28
	fmul	v30.4s, v30.4s, v29.s[0]
	fadd	v31.4s, v31.4s, v30.4s
	cmp	x12, x0
	ble	.L105
	add	x0, x6, 34
	add	x1, x5, 32
	add	x3, x13, x0
	add	x11, x20, x1
	mov	v30.16b, v25.16b
	add	x8, x4, x8
	ldrh	w0, [x13, x0]
	ldr	q27, [x20, x1]
	ands	w1, w0, 1023
	ubfx	x9, x0, 10, 5
	cset	w10, ne
	ldr	q28, [x3, 2]
	sdot	v30.4s, v28.16b, v27.16b
	cmp	w9, 0
	ldr	s29, [x8, 4]
	ccmp	w10, 0, 4, eq
	ldr	q27, [x11, 16]
	ldr	q28, [x3, 18]
	sdot	v30.4s, v28.16b, v27.16b
	beq	.L110
	lsl	w3, w1, 1
	tbnz	x1, 9, .L161
	tbnz	x1, 8, .L111
	lsl	w3, w1, 3
	tbnz	x1, 7, .L162
	tbnz	x1, 6, .L111
	lsl	w3, w1, 5
	tbnz	x1, 5, .L163
	tbnz	x1, 4, .L111
	lsl	w3, w1, 7
	tbnz	x1, 3, .L164
	lsl	w9, w1, 8
	tbnz	x1, 2, .L111
	tst	x0, 2
	mov	w3, 512
	csel	w3, w9, w3, ne
.L111:
	lsl	w1, w1, 22
	ubfiz	w3, w3, 14, 9
	clz	w1, w1
	sub	w1, w14, w1
	orr	w3, w3, w1, lsl 23
.L112:
	lsl	w0, w0, 16
	add	x2, x2, 2
	scvtf	v30.4s, v30.4s
	and	w0, w0, -2147483648
	orr	w0, w0, w3
	fmov	s28, w0
	fmul	s29, s29, s28
	fmul	v30.4s, v30.4s, v29.s[0]
	fadd	v31.4s, v31.4s, v30.4s
	cmp	x12, x2
	ble	.L105
	add	x6, x6, 68
	add	x5, x5, 64
	add	x2, x13, x6
	add	x9, x20, x5
	mov	v30.16b, v25.16b
	ldr	s29, [x8, 8]
	ldrh	w0, [x13, x6]
	ldr	q27, [x20, x5]
	ands	w1, w0, 1023
	ubfx	x5, x0, 10, 5
	cset	w3, ne
	ldr	q28, [x2, 2]
	sdot	v30.4s, v28.16b, v27.16b
	cmp	w5, 0
	ldr	q27, [x9, 16]
	ccmp	w3, 0, 4, eq
	ldr	q28, [x2, 18]
	sdot	v30.4s, v28.16b, v27.16b
	beq	.L114
	lsl	w2, w1, 1
	tbnz	x1, 9, .L167
	tbnz	x1, 8, .L115
	lsl	w2, w1, 3
	tbnz	x1, 7, .L168
	tbnz	x1, 6, .L115
	lsl	w2, w1, 5
	tbnz	x1, 5, .L169
	tbnz	x1, 4, .L115
	lsl	w2, w1, 7
	tbnz	x1, 3, .L170
	lsl	w3, w1, 8
	tbnz	x1, 2, .L115
	tst	x0, 2
	mov	w2, 512
	csel	w2, w3, w2, ne
.L115:
	lsl	w1, w1, 22
	ubfiz	w2, w2, 14, 9
	clz	w1, w1
	sub	w1, w14, w1
	orr	w2, w2, w1, lsl 23
.L116:
	scvtf	v30.4s, v30.4s
	lsl	w0, w0, 16
	and	w0, w0, -2147483648
	orr	w0, w0, w2
	fmov	s28, w0
	fmul	s29, s29, s28
	fmul	v30.4s, v30.4s, v29.s[0]
	fadd	v31.4s, v31.4s, v30.4s
.L105:
	ldp	q30, q29, [sp, 32]
	add	x13, x13, x16
	fadd	v31.4s, v31.4s, v30.4s
	ldr	q30, [sp, 64]
	fadd	v31.4s, v31.4s, v29.4s
	fadd	v31.4s, v31.4s, v30.4s
	faddp	v31.4s, v31.4s, v31.4s
	faddp	v31.4s, v31.4s, v31.4s
	str	s31, [x19, x18, lsl 2]
	add	x18, x18, 1
	cmp	x7, x18
	bgt	.L71
	mov	w0, 0
	b	.L60
	.p2align 2,,3
.L99:
	mov	w2, 0
	cbz	w22, .L101
	lsl	w1, w1, 13
	add	w2, w22, 112
	orr	w21, w1, w21, lsl 22
	cmp	w22, 31
	orr	w21, w21, 2139095040
	orr	w2, w1, w2, lsl 23
	csel	w2, w2, w21, ne
	b	.L101
	.p2align 2,,3
.L149:
	mov	w2, w1
	b	.L100
	.p2align 2,,3
.L150:
	lsl	w2, w1, 2
	b	.L100
	.p2align 2,,3
.L151:
	lsl	w2, w1, 4
	b	.L100
	.p2align 2,,3
.L152:
	lsl	w2, w1, 6
	b	.L100
	.p2align 2,,3
.L106:
	mov	w3, 0
	cbz	w9, .L108
	lsl	w3, w1, 13
	cmp	w9, 31
	beq	.L109
	add	w9, w9, 112
	orr	w3, w3, w9, lsl 23
	b	.L108
.L110:
	mov	w3, 0
	cbz	w9, .L112
	lsl	w3, w1, 13
	cmp	w9, 31
	beq	.L113
	add	w9, w9, 112
	orr	w3, w3, w9, lsl 23
	b	.L112
.L114:
	mov	w2, 0
	cbz	w5, .L116
	lsl	w1, w1, 13
	add	w2, w5, 112
	orr	w3, w1, w3, lsl 22
	cmp	w5, 31
	orr	w3, w3, 2139095040
	orr	w2, w1, w2, lsl 23
	csel	w2, w2, w3, ne
	b	.L116
.L206:
	movi	v29.4s, 0
	mov	x21, x4
	mov	x3, x20
	mov	v27.16b, v29.16b
	b	.L97
.L211:
	movi	v22.4s, 0
	mov	x2, x4
	mov	x1, x20
	mov	v21.16b, v22.16b
	b	.L123
.L173:
	movi	v31.4s, 0
	mov	x2, 0
	b	.L118
.L109:
	orr	w10, w3, w10, lsl 22
	orr	w3, w10, 2139095040
	b	.L108
.L155:
	mov	w3, w1
	b	.L107
.L113:
	orr	w10, w3, w10, lsl 22
	orr	w3, w10, 2139095040
	b	.L112
.L156:
	lsl	w3, w1, 2
	b	.L107
.L161:
	mov	w3, w1
	b	.L111
.L143:
	mov	w2, w1
	b	.L93
.L157:
	lsl	w3, w1, 4
	b	.L107
.L162:
	lsl	w3, w1, 2
	b	.L111
.L144:
	lsl	w2, w1, 2
	b	.L93
.L163:
	lsl	w3, w1, 4
	b	.L111
.L145:
	lsl	w2, w1, 4
	b	.L93
.L158:
	lsl	w3, w1, 6
	b	.L107
.L167:
	mov	w2, w1
	b	.L115
.L168:
	lsl	w2, w1, 2
	b	.L115
.L169:
	lsl	w2, w1, 4
	b	.L115
.L146:
	lsl	w2, w1, 6
	b	.L93
.L164:
	lsl	w3, w1, 6
	b	.L111
.L170:
	lsl	w2, w1, 6
	b	.L115
.L199:
	bl	__stack_chk_fail
	.cfi_endproc
.LFE3906:
	.size	mt_activation_matvec_kernel, .-mt_activation_matvec_kernel
	.align	2
	.p2align 5,,15
	.global	mt_activation_stream
	.type	mt_activation_stream, %function
mt_activation_stream:
.LFB3907:
	.cfi_startproc
	sub	sp, sp, #64
	.cfi_def_cfa_offset 64
	cmp	x0, 0
	adrp	x2, :got:__stack_chk_guard
	ldr	x2, [x2, :got_lo12:__stack_chk_guard]
	ccmp	x1, 0, 4, ne
	stp	x29, x30, [sp, 48]
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	add	x29, sp, 48
	ldr	x3, [x2]
	str	x3, [sp, 40]
	mov	x3, 0
	ble	.L212
	subs	x11, x1, #32
	bmi	.L220
	mov	x2, 0
	mov	x9, 0
	mov	x10, 0
	mov	x8, 0
	.p2align 5,,15
.L215:
	ldr	q31, [x0, x2]
	add	x4, x0, x2
	add	x2, x2, 32
	umov	x6, v31.d[0]
	umov	x7, v31.d[1]
	ldr	q31, [x4, 16]
	umov	x4, v31.d[0]
	umov	x5, v31.d[1]
	fmov	d31, x6
	add	x3, x3, x6
	add	x8, x8, x7
	ins	v31.d[1], x7
	add	x10, x10, x4
	add	x9, x9, x5
	str	q31, [sp, 8]
	fmov	d31, x4
	ins	v31.d[1], x5
	str	q31, [sp, 24]
	cmp	x2, x11
	ble	.L215
	add	x8, x8, x10
	and	x2, x1, -32
	add	x8, x8, x9
	cmp	x2, x1
	bge	.L216
.L214:
	sub	x4, x1, x2
	add	x5, x2, 1
	sub	x6, x4, #1
	cmp	x6, 14
	ccmp	x1, x5, 1, hi
	blt	.L217
	ldr	q31, [x0, x2]
	cmp	x1, x5
	csinc	x4, x4, xzr, ge
	and	x5, x4, -16
	uxtl	v30.8h, v31.8b
	uxtl2	v31.8h, v31.16b
	uxtl	v0.4s, v30.4h
	uxtl2	v30.4s, v30.8h
	uxtl	v28.4s, v31.4h
	uxtl2	v31.4s, v31.8h
	uxtl2	v27.2d, v0.4s
	uxtl2	v29.2d, v30.4s
	uaddw	v27.2d, v27.2d, v0.2s
	uaddw	v29.2d, v29.2d, v30.2s
	uaddw	v27.2d, v27.2d, v28.2s
	uaddw2	v29.2d, v29.2d, v28.4s
	uaddw	v27.2d, v27.2d, v31.2s
	uaddw2	v29.2d, v29.2d, v31.4s
	add	v29.2d, v27.2d, v29.2d
	addp	d31, v29.2d
	fmov	x6, d31
	add	x3, x3, x6
	cmp	x4, x5
	beq	.L216
	add	x2, x2, x5
	add	x5, x2, 1
.L217:
	ldrb	w4, [x0, x2]
	add	x3, x3, x4
	cmp	x1, x5
	ble	.L216
	ldrb	w5, [x0, x5]
	add	x4, x2, 2
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 3
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 4
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 5
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 6
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 7
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 8
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 9
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 10
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 11
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 12
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w5, [x0, x4]
	add	x4, x2, 13
	add	x3, x3, x5
	cmp	x1, x4
	ble	.L216
	ldrb	w4, [x0, x4]
	add	x2, x2, 14
	add	x3, x3, x4
	cmp	x1, x2
	ble	.L216
	ldrb	w0, [x0, x2]
	add	x3, x3, x0
	.p2align 5,,15
.L216:
	add	x3, x3, x8
.L212:
	adrp	x0, :got:__stack_chk_guard
	ldr	x0, [x0, :got_lo12:__stack_chk_guard]
	ldr	x2, [sp, 40]
	ldr	x1, [x0]
	subs	x2, x2, x1
	mov	x1, 0
	bne	.L223
	ldp	x29, x30, [sp, 48]
	mov	x0, x3
	add	sp, sp, 64
	.cfi_remember_state
	.cfi_restore 29
	.cfi_restore 30
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x7, 0
	mov	x8, 0
	mov	x9, 0
	mov	x10, 0
	mov	x11, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L220:
	.cfi_restore_state
	mov	x8, 0
	mov	x2, 0
	mov	x3, 0
	b	.L214
.L223:
	bl	__stack_chk_fail
	.cfi_endproc
.LFE3907:
	.size	mt_activation_stream, .-mt_activation_stream
	.section	.rodata
	.align	4
.LC0:
	.word	-1023541248
	.word	-1023541248
	.word	-1023541248
	.word	-1023541248
	.ident	"GCC: (GNU) 16.2.0"
	.section	.note.GNU-stack,"",@progbits

	.aeabi_subsection aeabi_feature_and_bits, optional, ULEB128
	.aeabi_attribute Tag_Feature_BTI, 0
	.aeabi_attribute Tag_Feature_PAC, 0
	.aeabi_attribute Tag_Feature_GCS, 0
