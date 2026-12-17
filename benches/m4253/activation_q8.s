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
	cmp	x8, x7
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
	cmp	x9, x13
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
