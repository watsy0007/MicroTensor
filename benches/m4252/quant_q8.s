	.arch armv8.2-a+crc+fp16
	.file	"quant_q8.c"
	.text
	.align	2
	.p2align 5,,15
	.type	matvec_bits, %function
matvec_bits:
.LFB3907:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	mov	x14, x4
	sub	x6, x3, #1
	mov	x29, sp
	mov	x4, 8680820740569200760
	movk	x4, 0x787e, lsl 0
	cmp	x6, x4
	bhi	.L2
	tst	x3, 31
	bne	.L2
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	bne	.L27
.L2:
	mov	w0, -1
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
	ret
.L27:
	.cfi_restore_state
	cmp	x14, 0
	ccmp	x2, x14, 4, ne
	ccmp	x5, 0, 4, ne
	ble	.L2
	cmp	x1, 0
	ble	.L2
	asr	x10, x3, 5
	add	x16, x10, x10, lsl 4
	lsl	x16, x16, 1
	udiv	x4, x1, x16
	msub	x11, x4, x16, x1
	cbnz	x11, .L2
	cmp	x5, x4
	bne	.L2
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L2
	add	x10, x2, x10, lsl 7
	mov	x13, 0
	mov	w12, 112
	mov	w15, 512
	.p2align 5,,15
.L3:
	movi	v19.4s, 0
	add	x7, x0, x13
	mov	x1, x2
	mov	v20.16b, v19.16b
	b	.L8
	.p2align 2,,3
.L29:
	lsl	w6, w3, 1
	tbnz	x3, 9, .L10
	tbnz	x3, 8, .L5
	lsl	w6, w3, 3
	tbnz	x3, 7, .L11
	tbnz	x3, 6, .L5
	lsl	w6, w3, 5
	tbnz	x3, 5, .L12
	tbnz	x3, 4, .L5
	lsl	w6, w3, 7
	tbnz	x3, 3, .L13
	lsl	w8, w3, 8
	tbnz	x3, 2, .L5
	tst	x4, 2
	csel	w6, w8, w15, ne
.L5:
	lsl	w3, w3, 22
	ubfiz	w6, w6, 14, 9
	clz	w3, w3
	sub	w3, w12, w3
	orr	w6, w6, w3, lsl 23
.L6:
	ldr	q30, [x7, 2]
	lsl	w4, w4, 16
	ldr	q31, [x7, 18]
	and	w4, w4, -2147483648
	sxtl	v27.8h, v30.8b
	orr	w3, w4, w6
	ldp	q3, q4, [x1]
	fmov	s29, w3
	sxtl	v28.8h, v31.8b
	add	x7, x7, 34
	sxtl	v23.4s, v27.4h
	movi	v26.4s, 0
	sxtl2	v27.4s, v27.8h
	sxtl	v24.4s, v28.4h
	scvtf	v23.4s, v23.4s
	ldp	q5, q6, [x1, 64]
	scvtf	v27.4s, v27.4s
	fmla	v26.4s, v23.4s, v3.4s
	movi	v23.4s, 0
	sxtl2	v30.8h, v30.16b
	scvtf	v24.4s, v24.4s
	sxtl2	v28.4s, v28.8h
	fmla	v23.4s, v27.4s, v4.4s
	movi	v27.4s, 0
	sxtl2	v31.8h, v31.16b
	sxtl	v21.4s, v30.4h
	scvtf	v28.4s, v28.4s
	fmla	v27.4s, v24.4s, v5.4s
	sxtl2	v30.4s, v30.8h
	movi	v24.4s, 0
	ldp	q7, q16, [x1, 32]
	sxtl	v22.4s, v31.4h
	scvtf	v30.4s, v30.4s
	fmla	v24.4s, v28.4s, v6.4s
	sxtl2	v31.4s, v31.8h
	mov	v28.16b, v26.16b
	mov	v26.16b, v23.16b
	ldp	q17, q18, [x1, 96]
	add	x1, x1, 128
	scvtf	v31.4s, v31.4s
	fmla	v26.4s, v30.4s, v16.4s
	scvtf	v21.4s, v21.4s
	mov	v30.16b, v27.16b
	scvtf	v22.4s, v22.4s
	mov	v27.16b, v24.16b
	fmla	v28.4s, v21.4s, v7.4s
	fmla	v30.4s, v22.4s, v17.4s
	fmla	v27.4s, v31.4s, v18.4s
	fadd	v28.4s, v28.4s, v26.4s
	fadd	v31.4s, v30.4s, v27.4s
	fmla	v20.4s, v28.4s, v29.s[0]
	fmla	v19.4s, v31.4s, v29.s[0]
	cmp	x1, x10
	beq	.L28
.L8:
	ldrh	w4, [x7]
	ands	w3, w4, 1023
	ubfx	x9, x4, 10, 5
	cset	w8, ne
	cmp	w9, 0
	ccmp	w8, 0, 4, eq
	bne	.L29
	mov	w6, 0
	cbz	w9, .L6
	lsl	w3, w3, 13
	add	w6, w9, 112
	orr	w8, w3, w8, lsl 22
	cmp	w9, 31
	orr	w8, w8, 2139095040
	orr	w6, w3, w6, lsl 23
	csel	w6, w6, w8, ne
	b	.L6
	.p2align 2,,3
.L28:
	fadd	v20.4s, v20.4s, v19.4s
	add	x13, x13, x16
	faddp	v20.4s, v20.4s, v20.4s
	faddp	v20.4s, v20.4s, v20.4s
	str	s20, [x14, x11, lsl 2]
	add	x11, x11, 1
	cmp	x5, x11
	bgt	.L3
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
	ret
	.p2align 2,,3
.L10:
	.cfi_restore_state
	mov	w6, w3
	b	.L5
	.p2align 2,,3
.L11:
	lsl	w6, w3, 2
	b	.L5
.L12:
	lsl	w6, w3, 4
	b	.L5
.L13:
	lsl	w6, w3, 6
	b	.L5
	.cfi_endproc
.LFE3907:
	.size	matvec_bits, .-matvec_bits
	.align	2
	.p2align 5,,15
	.global	mt_fp16_to_f32
	.type	mt_fp16_to_f32, %function
mt_fp16_to_f32:
.LFB3886:
	.cfi_startproc
	stp	x29, x30, [sp, -32]!
	.cfi_def_cfa_offset 32
	.cfi_offset 29, -32
	.cfi_offset 30, -24
	and	w3, w0, 65535
	ubfx	w1, w0, 10, 5
	mov	x29, sp
	and	w0, w0, 1023
	cbz	w1, .L37
	cmp	w1, 31
	bne	.L33
	cbz	w0, .L35
	mov	w0, 2143289344
	fmov	s0, w0
	tst	x3, 32768
	fneg	s31, s0
	ldp	x29, x30, [sp], 32
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	fcsel	s0, s31, s0, ne
	mov	x0, 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L33:
	.cfi_restore_state
	add	w2, w0, 1024
	sub	w0, w1, #25
	str	w3, [sp, 28]
	scvtf	s0, w2
	bl	ldexpf
	fneg	s31, s0
	ldr	w3, [sp, 28]
	ldp	x29, x30, [sp], 32
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	tst	x3, 32768
	fcsel	s0, s31, s0, ne
	mov	x0, 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L37:
	.cfi_restore_state
	ucvtf	s0, w0
	mov	w0, -24
	str	w3, [sp, 28]
	bl	ldexpf
	fneg	s31, s0
	ldr	w3, [sp, 28]
	ldp	x29, x30, [sp], 32
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	tst	x3, 32768
	fcsel	s0, s31, s0, ne
	mov	x0, 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L35:
	.cfi_restore_state
	mov	w0, 2139095040
	fmov	s0, w0
	tst	x3, 32768
	fneg	s31, s0
	ldp	x29, x30, [sp], 32
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	fcsel	s0, s31, s0, ne
	mov	x0, 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.cfi_endproc
.LFE3886:
	.size	mt_fp16_to_f32, .-mt_fp16_to_f32
	.align	2
	.p2align 5,,15
	.global	mt_scale_hardware_available
	.type	mt_scale_hardware_available, %function
mt_scale_hardware_available:
.LFB3922:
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
.LFE3922:
	.size	mt_scale_hardware_available, .-mt_scale_hardware_available
	.align	2
	.p2align 5,,15
	.global	mt_scale_decode
	.type	mt_scale_decode, %function
mt_scale_decode:
.LFB3897:
	.cfi_startproc
	cmp	x1, 0
	ccmp	x2, 0, 4, ne
	beq	.L77
	stp	x29, x30, [sp, -48]!
	.cfi_def_cfa_offset 48
	.cfi_offset 29, -48
	.cfi_offset 30, -40
	mov	x5, 4611686018427387902
	mov	x29, sp
	stp	x19, x20, [sp, 16]
	.cfi_offset 19, -32
	.cfi_offset 20, -24
	mov	x19, x2
	sub	x2, x3, #1
	cmp	x2, x5
	bhi	.L41
	cmp	w0, 2
	beq	.L42
	bgt	.L43
	cbz	w0, .L58
	mov	x2, 0
	mov	w8, 112
	mov	w9, 512
	cmp	w0, 1
	beq	.L45
.L41:
	ldp	x19, x20, [sp, 16]
	mov	w0, -1
	ldp	x29, x30, [sp], 48
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 19
	.cfi_restore 20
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
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L81:
	.cfi_restore_state
	lsl	w5, w4, 1
	tbnz	x4, 9, .L60
	tbnz	x4, 8, .L49
	lsl	w5, w4, 3
	tbnz	x4, 7, .L61
	tbnz	x4, 6, .L49
	lsl	w5, w4, 5
	tbnz	x4, 5, .L62
	tbnz	x4, 4, .L49
	lsl	w5, w4, 7
	tbnz	x4, 3, .L63
	lsl	w6, w4, 8
	tbnz	x4, 2, .L49
	tst	x0, 2
	csel	w5, w6, w9, ne
.L49:
	lsl	w4, w4, 22
	ubfiz	w5, w5, 14, 9
	clz	w4, w4
	sub	w4, w8, w4
	orr	w5, w5, w4, lsl 23
.L50:
	lsl	w0, w0, 16
	and	w0, w0, -2147483648
	orr	w0, w0, w5
	str	w0, [x19, x2, lsl 2]
	add	x2, x2, 1
	cmp	x3, x2
	beq	.L52
.L45:
	ldrh	w0, [x1, x2, lsl 1]
	ands	w4, w0, 1023
	ubfx	x7, x0, 10, 5
	cset	w6, ne
	cmp	w7, 0
	ccmp	w6, 0, 4, eq
	bne	.L81
	mov	w5, 0
	cbz	w7, .L50
	lsl	w4, w4, 13
	add	w5, w7, 112
	orr	w6, w4, w6, lsl 22
	cmp	w7, 31
	orr	w6, w6, 2139095040
	orr	w5, w4, w5, lsl 23
	lsl	w0, w0, 16
	csel	w5, w5, w6, ne
	and	w0, w0, -2147483648
	orr	w0, w0, w5
	str	w0, [x19, x2, lsl 2]
	add	x2, x2, 1
	cmp	x3, x2
	bne	.L45
	.p2align 5,,15
.L52:
	mov	w0, 0
.L82:
	ldp	x19, x20, [sp, 16]
	ldp	x29, x30, [sp], 48
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 19
	.cfi_restore 20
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
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L43:
	.cfi_restore_state
	cmp	w0, 3
	bne	.L41
	cbz	x4, .L41
	mov	x0, 0
	.p2align 5,,15
.L57:
	ldrh	w2, [x1, x0, lsl 1]
	ldr	s31, [x4, x2, lsl 2]
	str	s31, [x19, x0, lsl 2]
	add	x0, x0, 1
	cmp	x3, x0
	bne	.L57
	mov	w0, 0
	b	.L82
	.p2align 2,,3
.L58:
	stp	x21, x22, [sp, 32]
	.cfi_offset 22, -8
	.cfi_offset 21, -16
	mov	x22, x3
	mov	x21, x1
	mov	x20, 0
	.p2align 5,,15
.L44:
	ldrh	w0, [x21, x20, lsl 1]
	bl	mt_fp16_to_f32
	str	s0, [x19, x20, lsl 2]
	add	x20, x20, 1
	cmp	x22, x20
	bne	.L44
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	mov	w0, 0
	ldp	x19, x20, [sp, 16]
	ldp	x29, x30, [sp], 48
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 19
	.cfi_restore 20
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
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L42:
	.cfi_def_cfa_offset 48
	.cfi_offset 19, -32
	.cfi_offset 20, -24
	.cfi_offset 29, -48
	.cfi_offset 30, -40
	cmp	x2, 6
	bls	.L66
	lsr	x4, x3, 3
	mov	x0, x19
	mov	x2, x1
	add	x5, x19, x4, lsl 5
	.p2align 5,,15
.L54:
	ldr	q31, [x2], 16
	fcvtl	v30.4s, v31.4h
	fcvtl2	v31.4s, v31.8h
	stp	q30, q31, [x0], 32
	cmp	x5, x0
	bne	.L54
	lsl	x0, x4, 3
	mov	x2, x0
	cmp	x3, x0
	beq	.L52
.L53:
	sub	x4, x3, x0
	sub	x5, x4, #1
	cmp	x5, 2
	bls	.L56
	lsl	x6, x0, 1
	lsl	x0, x0, 2
	and	x5, x4, -4
	ldr	d29, [x1, x6]
	fcvtl	v29.4s, v29.4h
	str	q29, [x19, x0]
	cmp	x5, x4
	beq	.L52
	add	x2, x2, x5
.L56:
	ldr	h31, [x1, x2, lsl 1]
	lsl	x0, x2, 2
	add	x4, x2, 1
	fcvt	s31, h31
	str	s31, [x19, x0]
	cmp	x3, x4
	ble	.L52
	add	x1, x1, x2, lsl 1
	add	x0, x19, x0
	add	x2, x2, 2
	ldr	h31, [x1, 2]
	fcvt	s31, h31
	str	s31, [x0, 4]
	cmp	x3, x2
	ble	.L52
	ldr	h31, [x1, 4]
	fcvt	s31, h31
	str	s31, [x0, 8]
	mov	w0, 0
	b	.L82
	.p2align 2,,3
.L60:
	mov	w5, w4
	b	.L49
	.p2align 2,,3
.L61:
	lsl	w5, w4, 2
	b	.L49
.L62:
	lsl	w5, w4, 4
	b	.L49
.L63:
	lsl	w5, w4, 6
	b	.L49
.L66:
	mov	x0, 0
	mov	x2, 0
	b	.L53
.L77:
	.cfi_def_cfa_offset 0
	.cfi_restore 19
	.cfi_restore 20
	.cfi_restore 29
	.cfi_restore 30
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
	mov	x16, 0
	mov	x17, 0
	ret
	.cfi_endproc
.LFE3897:
	.size	mt_scale_decode, .-mt_scale_decode
	.align	2
	.p2align 5,,15
	.global	mt_q8_dequant
	.type	mt_q8_dequant, %function
mt_q8_dequant:
.LFB3898:
	.cfi_startproc
	orr	x4, x3, x1
	tbnz	x4, #63, .L96
	mov	x5, -1085102592571150096
	stp	x29, x30, [sp, -48]!
	.cfi_def_cfa_offset 48
	.cfi_offset 29, -48
	.cfi_offset 30, -40
	movk	x5, 0xf0f1, lsl 0
	mov	x29, sp
	and	x6, x3, 31
	umulh	x5, x1, x5
	stp	x21, x22, [sp, 32]
	lsr	x5, x5, 5
	add	x4, x5, x5, lsl 4
	sub	x4, x1, x4, lsl 1
	.cfi_offset 21, -16
	.cfi_offset 22, -8
	orr	x22, x4, x6
	cbnz	x22, .L84
	asr	x21, x3, 5
	cmp	x5, x21
	bne	.L84
	cbz	x3, .L91
	cmp	x0, 0
	mov	x1, 4611686018427387903
	ccmp	x2, 0, 4, ne
	ccmp	x3, x1, 2, ne
	bhi	.L84
	stp	x19, x20, [sp, 16]
	.cfi_offset 20, -24
	.cfi_offset 19, -32
	mov	x20, x2
	add	x19, x0, 2
	b	.L90
	.p2align 2,,3
.L101:
	ldr	q31, [x19]
	add	x22, x22, 1
	add	x19, x19, 34
	zip1	v23.16b, v31.16b, v30.16b
	zip2	v31.16b, v31.16b, v30.16b
	zip1	v21.8h, v23.8h, v30.8h
	zip1	v22.8h, v31.8h, v30.8h
	zip2	v23.8h, v23.8h, v30.8h
	zip2	v31.8h, v31.8h, v30.8h
	add	v17.4s, v21.4s, v29.4s
	add	v19.4s, v22.4s, v29.4s
	add	v18.4s, v23.4s, v29.4s
	add	v20.4s, v31.4s, v29.4s
	cmge	v25.4s, v28.4s, v21.4s
	cmge	v24.4s, v28.4s, v23.4s
	cmge	v27.4s, v28.4s, v22.4s
	cmge	v26.4s, v28.4s, v31.4s
	bsl	v25.16b, v21.16b, v17.16b
	bsl	v24.16b, v23.16b, v18.16b
	bsl	v27.16b, v22.16b, v19.16b
	bsl	v26.16b, v31.16b, v20.16b
	scvtf	v25.4s, v25.4s
	scvtf	v24.4s, v24.4s
	scvtf	v31.4s, v27.4s
	scvtf	v27.4s, v26.4s
	fmul	v26.4s, v25.4s, v0.s[0]
	fmul	v25.4s, v24.4s, v0.s[0]
	fmul	v31.4s, v31.4s, v0.s[0]
	fmul	v27.4s, v27.4s, v0.s[0]
	stp	q26, q25, [x3]
	stp	q31, q27, [x3, 32]
	ldr	q31, [x19, -18]
	zip1	v23.16b, v31.16b, v30.16b
	zip2	v31.16b, v31.16b, v30.16b
	zip1	v21.8h, v23.8h, v30.8h
	zip1	v22.8h, v31.8h, v30.8h
	zip2	v23.8h, v23.8h, v30.8h
	zip2	v31.8h, v31.8h, v30.8h
	cmge	v25.4s, v28.4s, v21.4s
	add	v17.4s, v21.4s, v29.4s
	cmge	v24.4s, v28.4s, v23.4s
	cmge	v26.4s, v28.4s, v31.4s
	add	v20.4s, v31.4s, v29.4s
	add	v18.4s, v23.4s, v29.4s
	cmge	v27.4s, v28.4s, v22.4s
	add	v19.4s, v22.4s, v29.4s
	bsl	v26.16b, v31.16b, v20.16b
	bsl	v25.16b, v21.16b, v17.16b
	bsl	v24.16b, v23.16b, v18.16b
	bsl	v27.16b, v22.16b, v19.16b
	scvtf	v25.4s, v25.4s
	scvtf	v24.4s, v24.4s
	scvtf	v31.4s, v27.4s
	scvtf	v27.4s, v26.4s
	fmul	v26.4s, v25.4s, v0.s[0]
	fmul	v25.4s, v24.4s, v0.s[0]
	fmul	v31.4s, v31.4s, v0.s[0]
	fmul	v27.4s, v27.4s, v0.s[0]
	stp	q26, q25, [x3, 64]
	stp	q31, q27, [x3, 96]
	cmp	x21, x22
	ble	.L100
.L90:
	ldrh	w0, [x19, -2]
	bl	mt_fp16_to_f32
	mov	x3, x20
	add	x0, x19, 32
	add	x20, x20, 128
	cmp	x0, x3
	movi	v28.4s, 0x7f
	ccmp	x19, x20, 2, hi
	mvni	v29.4s, 0xff
	movi	v30.4s, 0
	bcs	.L101
	mov	x1, 0
	.p2align 5,,15
.L87:
	ldrb	w0, [x19, x1]
	cmp	w0, 127
	sub	w2, w0, #256
	csel	w0, w2, w0, gt
	scvtf	s31, w0
	fmul	s31, s31, s0
	str	s31, [x3, x1, lsl 2]
	add	x1, x1, 1
	cmp	x1, 32
	bne	.L87
	add	x22, x22, 1
	add	x19, x19, 34
	cmp	x21, x22
	bgt	.L90
.L100:
	ldp	x19, x20, [sp, 16]
	.cfi_restore 20
	.cfi_restore 19
.L91:
	mov	w0, 0
	ldp	x21, x22, [sp, 32]
	ldp	x29, x30, [sp], 48
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 21
	.cfi_restore 22
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x16, 0
	mov	x17, 0
	ret
.L84:
	.cfi_restore_state
	ldp	x21, x22, [sp, 32]
	mov	w0, -1
	ldp	x29, x30, [sp], 48
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 21
	.cfi_restore 22
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x16, 0
	mov	x17, 0
	ret
.L96:
	mov	w0, -1
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x16, 0
	mov	x17, 0
	ret
	.cfi_endproc
.LFE3898:
	.size	mt_q8_dequant, .-mt_q8_dequant
	.align	2
	.p2align 5,,15
	.global	mt_f32_read
	.type	mt_f32_read, %function
mt_f32_read:
.LFB3899:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	orr	x4, x3, x1
	mov	x29, sp
	tbnz	x4, #63, .L103
	ands	x4, x1, 3
	bne	.L103
	cmp	x3, x1, asr 2
	bne	.L103
	cbz	x3, .L108
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L103
	sub	x1, x3, #1
	cmp	x1, 5
	bls	.L109
	sub	x1, x2, #1
	sub	x1, x1, x0
	cmp	x1, 14
	bls	.L109
	lsr	x5, x3, 2
	mov	x1, 0
	lsl	x4, x5, 4
	.p2align 5,,15
.L107:
	ldr	q31, [x0, x1]
	str	q31, [x2, x1]
	add	x1, x1, 16
	cmp	x4, x1
	bne	.L107
	lsl	x1, x5, 2
	cmp	x3, x1
	beq	.L108
	ldr	w6, [x0, x4]
	add	x5, x1, 1
	str	w6, [x2, x4]
	cmp	x3, x5
	ble	.L108
	add	x5, x4, 4
	add	x1, x1, 2
	ldr	w6, [x0, x5]
	str	w6, [x2, x5]
	cmp	x1, x3
	bge	.L108
	add	x4, x4, 8
	ldr	w0, [x0, x4]
	str	w0, [x2, x4]
	.p2align 5,,15
.L108:
	mov	w0, 0
.L102:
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
	ret
	.p2align 2,,3
.L109:
	.cfi_restore_state
	ldr	w1, [x0, x4, lsl 2]
	str	w1, [x2, x4, lsl 2]
	add	x4, x4, 1
	cmp	x3, x4
	ble	.L108
	ldr	w1, [x0, x4, lsl 2]
	str	w1, [x2, x4, lsl 2]
	add	x4, x4, 1
	cmp	x3, x4
	bgt	.L109
	b	.L108
.L103:
	mov	w0, -1
	b	.L102
	.cfi_endproc
.LFE3899:
	.size	mt_f32_read, .-mt_f32_read
	.align	2
	.p2align 5,,15
	.global	mt_q8_matvec_scalar
	.type	mt_q8_matvec_scalar, %function
mt_q8_matvec_scalar:
.LFB3901:
	.cfi_startproc
	stp	x29, x30, [sp, -112]!
	.cfi_def_cfa_offset 112
	.cfi_offset 29, -112
	.cfi_offset 30, -104
	sub	x6, x3, #1
	mov	x29, sp
	stp	x25, x26, [sp, 64]
	.cfi_offset 25, -48
	.cfi_offset 26, -40
	mov	x26, x4
	mov	x4, 8680820740569200760
	movk	x4, 0x787e, lsl 0
	cmp	x6, x4
	bhi	.L115
	tst	x3, 31
	bne	.L115
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	bne	.L131
.L115:
	ldp	x25, x26, [sp, 64]
	mov	w0, -1
	ldp	x29, x30, [sp], 112
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 25
	.cfi_restore 26
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x16, 0
	mov	x17, 0
	ret
.L131:
	.cfi_restore_state
	cmp	x26, 0
	ccmp	x2, x26, 4, ne
	ccmp	x5, 0, 4, ne
	ble	.L115
	cmp	x1, 0
	ble	.L115
	asr	x4, x3, 5
	stp	x23, x24, [sp, 48]
	.cfi_offset 24, -56
	.cfi_offset 23, -64
	add	x4, x4, x4, lsl 4
	stp	x21, x22, [sp, 32]
	.cfi_offset 22, -72
	.cfi_offset 21, -80
	lsl	x23, x4, 1
	udiv	x4, x1, x23
	msub	x22, x4, x23, x1
	cbnz	x22, .L130
	cmp	x5, x4
	bne	.L130
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L130
	stp	d14, d15, [sp, 96]
	.cfi_offset 79, -8
	.cfi_offset 78, -16
	movi	v15.2s, #0
	mov	x25, x5
	add	x21, x0, x23
	stp	x27, x28, [sp, 80]
	.cfi_offset 28, -24
	.cfi_offset 27, -32
	mov	x28, x2
	mov	x27, x0
	mov	x24, 0
	stp	x19, x20, [sp, 16]
	.cfi_offset 20, -88
	.cfi_offset 19, -96
.L116:
	movi	v14.2s, #0
	add	x20, x27, x24
	mov	x19, x28
	.p2align 5,,15
.L117:
	ldrh	w0, [x20]
	add	x20, x20, 34
	bl	mt_fp16_to_f32
	ldr	q23, [x20, -32]
	movi	v29.4s, 0
	movi	v27.4s, 0x7f
	mvni	v28.4s, 0xff
	ldp	q19, q20, [x19]
	zip1	v30.16b, v23.16b, v29.16b
	zip2	v23.16b, v23.16b, v29.16b
	ldp	q7, q6, [x19, 32]
	zip1	v26.8h, v30.8h, v29.8h
	zip2	v30.8h, v30.8h, v29.8h
	zip1	v22.8h, v23.8h, v29.8h
	zip2	v23.8h, v23.8h, v29.8h
	add	v21.4s, v26.4s, v28.4s
	cmge	v31.4s, v27.4s, v26.4s
	add	v24.4s, v30.4s, v28.4s
	cmge	v25.4s, v27.4s, v30.4s
	add	v18.4s, v23.4s, v28.4s
	bsl	v31.16b, v26.16b, v21.16b
	cmge	v26.4s, v27.4s, v23.4s
	bsl	v25.16b, v30.16b, v24.16b
	add	v30.4s, v22.4s, v28.4s
	scvtf	v31.4s, v31.4s
	cmge	v24.4s, v27.4s, v22.4s
	scvtf	v25.4s, v25.4s
	bsl	v26.16b, v23.16b, v18.16b
	fmul	v31.4s, v31.4s, v19.4s
	bsl	v24.16b, v22.16b, v30.16b
	fmul	v25.4s, v25.4s, v20.4s
	scvtf	v26.4s, v26.4s
	dup	s16, v31.s[1]
	fadd	s22, s15, s31
	dup	s19, v31.s[2]
	dup	s30, v31.s[3]
	scvtf	v31.4s, v24.4s
	fadd	s24, s22, s16
	dup	s17, v25.s[1]
	dup	s20, v25.s[2]
	fmul	v7.4s, v7.4s, v31.4s
	fadd	s31, s19, s24
	dup	s21, v25.s[3]
	ldr	q22, [x20, -16]
	fadd	s30, s30, s31
	dup	s16, v7.s[1]
	dup	s18, v7.s[2]
	zip1	v24.16b, v22.16b, v29.16b
	fmul	v26.4s, v26.4s, v6.4s
	fadd	s30, s30, s25
	dup	s31, v7.s[3]
	zip2	v22.16b, v22.16b, v29.16b
	zip1	v6.8h, v24.8h, v29.8h
	fadd	s30, s30, s17
	zip2	v25.8h, v24.8h, v29.8h
	dup	s17, v26.s[1]
	cmge	v23.4s, v27.4s, v6.4s
	fadd	s30, s20, s30
	add	v5.4s, v6.4s, v28.4s
	dup	s19, v26.s[2]
	cmge	v24.4s, v27.4s, v25.4s
	fadd	s30, s21, s30
	bsl	v23.16b, v6.16b, v5.16b
	add	v21.4s, v25.4s, v28.4s
	ldp	q6, q5, [x19, 64]
	fadd	s30, s30, s7
	dup	s20, v26.s[3]
	bif	v25.16b, v21.16b, v24.16b
	scvtf	v24.4s, v23.4s
	fadd	s30, s30, s16
	zip1	v4.8h, v22.8h, v29.8h
	scvtf	v25.4s, v25.4s
	fmul	v6.4s, v6.4s, v24.4s
	fadd	s18, s18, s30
	add	v30.4s, v4.4s, v28.4s
	fmul	v24.4s, v5.4s, v25.4s
	dup	s5, v6.s[1]
	fadd	s31, s31, s18
	dup	s7, v6.s[2]
	dup	s16, v6.s[3]
	cmge	v25.4s, v27.4s, v4.4s
	fadd	s31, s31, s26
	dup	s18, v24.s[1]
	dup	s21, v24.s[2]
	bsl	v25.16b, v4.16b, v30.16b
	fadd	s31, s31, s17
	dup	s23, v24.s[3]
	ldp	q4, q17, [x19, 96]
	add	x19, x19, 128
	fadd	s31, s31, s19
	scvtf	v25.4s, v25.4s
	zip2	v26.8h, v22.8h, v29.8h
	fadd	s31, s31, s20
	fmul	v25.4s, v4.4s, v25.4s
	add	v22.4s, v26.4s, v28.4s
	cmge	v30.4s, v27.4s, v26.4s
	fadd	s31, s31, s6
	dup	s6, v25.s[1]
	dup	s19, v25.s[2]
	bsl	v30.16b, v26.16b, v22.16b
	fadd	s31, s31, s5
	dup	s20, v25.s[3]
	scvtf	v30.4s, v30.4s
	fadd	s31, s31, s7
	fmul	v30.4s, v30.4s, v17.4s
	fadd	s31, s31, s16
	dup	s17, v30.s[1]
	fadd	s31, s31, s24
	dup	s22, v30.s[2]
	dup	s26, v30.s[3]
	fadd	s31, s31, s18
	fadd	s31, s31, s21
	fadd	s31, s31, s23
	fadd	s31, s31, s25
	fadd	s31, s31, s6
	fadd	s31, s31, s19
	fadd	s31, s31, s20
	fadd	s31, s31, s30
	fadd	s31, s31, s17
	fadd	s31, s31, s22
	fadd	s31, s31, s26
	fmul	s31, s31, s0
	fadd	s14, s14, s31
	cmp	x20, x21
	bne	.L117
	str	s14, [x26, x22, lsl 2]
	add	x22, x22, 1
	add	x24, x24, x23
	add	x21, x20, x23
	cmp	x25, x22
	bgt	.L116
	ldp	x19, x20, [sp, 16]
	.cfi_restore 20
	.cfi_restore 19
	mov	w0, 0
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	ldp	x23, x24, [sp, 48]
	.cfi_restore 24
	.cfi_restore 23
	ldp	x27, x28, [sp, 80]
	.cfi_restore 28
	.cfi_restore 27
	ldp	x25, x26, [sp, 64]
	ldp	d14, d15, [sp, 96]
	.cfi_restore 79
	.cfi_restore 78
	ldp	x29, x30, [sp], 112
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 25
	.cfi_restore 26
	.cfi_def_cfa_offset 0
	mov	x1, 0
	mov	x2, 0
	mov	x3, 0
	mov	x4, 0
	mov	x5, 0
	mov	x6, 0
	mov	x16, 0
	mov	x17, 0
	ret
.L130:
	.cfi_def_cfa_offset 112
	.cfi_offset 21, -80
	.cfi_offset 22, -72
	.cfi_offset 23, -64
	.cfi_offset 24, -56
	.cfi_offset 25, -48
	.cfi_offset 26, -40
	.cfi_offset 29, -112
	.cfi_offset 30, -104
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	ldp	x23, x24, [sp, 48]
	.cfi_restore 24
	.cfi_restore 23
	b	.L115
	.cfi_endproc
.LFE3901:
	.size	mt_q8_matvec_scalar, .-mt_q8_matvec_scalar
	.align	2
	.p2align 5,,15
	.global	mt_f32_matvec_scalar
	.type	mt_f32_matvec_scalar, %function
mt_f32_matvec_scalar:
.LFB3902:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	sub	x13, x3, #1
	mov	x6, 2305843009213693950
	mov	x29, sp
	cmp	x13, x6
	bhi	.L135
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L135
	cmp	x4, 0
	ccmp	x2, x4, 4, ne
	beq	.L135
	cmp	x5, 0
	ble	.L135
	cmp	x1, 0
	ble	.L135
	lsl	x12, x3, 2
	udiv	x6, x1, x12
	msub	x1, x6, x12, x1
	cbnz	x1, .L135
	cmp	x5, x6
	bne	.L135
	lsr	x10, x3, 2
	add	x11, x4, x5, lsl 2
	mov	x7, x4
	mov	x6, 0
	lsl	x5, x10, 4
	lsl	x10, x10, 2
	.p2align 5,,15
.L136:
	cmp	x13, 2
	bls	.L144
.L141:
	movi	v30.2s, #0
	add	x4, x0, x6
	mov	x1, 0
	.p2align 5,,15
.L139:
	ldr	q29, [x4, x1]
	ldr	q31, [x2, x1]
	add	x1, x1, 16
	fmul	v31.4s, v31.4s, v29.4s
	dup	s28, v31.s[1]
	fadd	s30, s30, s31
	dup	s29, v31.s[2]
	dup	s31, v31.s[3]
	fadd	s30, s28, s30
	fadd	s30, s29, s30
	fadd	s30, s30, s31
	cmp	x1, x5
	bne	.L139
	cmp	x3, x10
	beq	.L137
	mov	x1, x10
.L143:
	add	x9, x0, x1, lsl 2
	lsl	x4, x1, 2
	add	x8, x1, 1
	ldr	s31, [x2, x4]
	ldr	s29, [x9, x6]
	fmul	s31, s31, s29
	fadd	s31, s31, s30
	cmp	x3, x8
	ble	.L138
	add	x8, x4, 4
	add	x1, x1, 2
	add	x9, x0, x8
	ldr	s30, [x2, x8]
	ldr	s29, [x9, x6]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L138
	add	x4, x4, 8
	add	x1, x0, x6
	ldr	s30, [x2, x4]
	ldr	s29, [x1, x4]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
.L138:
	add	x6, x6, x12
	str	s31, [x7], 4
	cmp	x7, x11
	bne	.L136
	mov	w0, 0
.L155:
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
	ret
	.p2align 2,,3
.L135:
	.cfi_restore_state
	mov	w0, -1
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
	ret
	.p2align 2,,3
.L137:
	.cfi_restore_state
	add	x6, x6, x12
	str	s30, [x7], 4
	cmp	x7, x11
	bne	.L141
	mov	w0, 0
	b	.L155
	.p2align 2,,3
.L144:
	movi	v30.2s, #0
	mov	x1, 0
	b	.L143
	.cfi_endproc
.LFE3902:
	.size	mt_f32_matvec_scalar, .-mt_f32_matvec_scalar
	.align	2
	.p2align 5,,15
	.global	mt_matvec_backend
	.type	mt_matvec_backend, %function
mt_matvec_backend:
.LFB3903:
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
.LFE3903:
	.size	mt_matvec_backend, .-mt_matvec_backend
	.align	2
	.p2align 5,,15
	.global	mt_q8_matvec_scale
	.type	mt_q8_matvec_scale, %function
mt_q8_matvec_scale:
.LFB3910:
	.cfi_startproc
	stp	x29, x30, [sp, -128]!
	.cfi_def_cfa_offset 128
	.cfi_offset 29, -128
	.cfi_offset 30, -120
	mov	x29, sp
	stp	x23, x24, [sp, 48]
	.cfi_offset 23, -80
	.cfi_offset 24, -72
	mov	x23, x5
	stp	x27, x28, [sp, 80]
	.cfi_offset 27, -48
	.cfi_offset 28, -40
	mov	x27, x1
	mov	x1, x2
	mov	x2, x3
	mov	x3, x4
	cmp	w0, 2
	beq	.L159
	bgt	.L160
	cbz	w0, .L161
	cmp	w0, 1
	bne	.L163
	mov	x4, x23
	mov	x0, x27
	ldp	x23, x24, [sp, 48]
	mov	x5, x6
	ldp	x27, x28, [sp, 80]
	ldp	x29, x30, [sp], 128
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 27
	.cfi_restore 28
	.cfi_restore 23
	.cfi_restore 24
	.cfi_def_cfa_offset 0
	b	matvec_bits
	.p2align 2,,3
.L160:
	.cfi_restore_state
	cmp	w0, 3
	bne	.L163
	sub	x0, x4, #1
	cmp	x7, 0
	mov	x4, 8680820740569200760
	movk	x4, 0x787e, lsl 0
	ccmp	x0, x4, 2, ne
	bhi	.L163
	tst	x3, 31
	bne	.L163
	cmp	x27, 0
	ccmp	x2, 0, 4, ne
	beq	.L163
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	bgt	.L201
.L163:
	ldp	x23, x24, [sp, 48]
	mov	w0, -1
	ldp	x27, x28, [sp, 80]
	ldp	x29, x30, [sp], 128
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 27
	.cfi_restore 28
	.cfi_restore 23
	.cfi_restore 24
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
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L159:
	.cfi_restore_state
	mov	x0, 8680820740569200760
	sub	x4, x4, #1
	movk	x0, 0x787e, lsl 0
	cmp	x4, x0
	bhi	.L163
	tst	x3, 31
	bne	.L163
	cmp	x27, 0
	ccmp	x2, 0, 4, ne
	beq	.L163
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	ble	.L163
	cmp	x1, 0
	ble	.L163
	asr	x4, x3, 5
	add	x0, x4, x4, lsl 4
	lsl	x0, x0, 1
	udiv	x5, x1, x0
	msub	x7, x5, x0, x1
	cbnz	x7, .L163
	cmp	x6, x5
	bne	.L163
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L163
	add	x4, x2, x4, lsl 7
	mov	x8, 0
	.p2align 5,,15
.L169:
	movi	v19.4s, 0
	add	x3, x27, x8
	mov	x1, x2
	mov	v20.16b, v19.16b
	.p2align 5,,15
.L170:
	ldr	q30, [x3, 2]
	add	x3, x3, 34
	ldr	q31, [x3, -16]
	sxtl	v28.8h, v30.8b
	ldr	h26, [x3, -34]
	ldp	q3, q4, [x1]
	sxtl	v29.8h, v31.8b
	sxtl	v23.4s, v28.4h
	movi	v27.4s, 0
	sxtl2	v28.4s, v28.8h
	sxtl	v24.4s, v29.4h
	scvtf	v23.4s, v23.4s
	ldp	q5, q6, [x1, 64]
	fcvt	s26, h26
	scvtf	v28.4s, v28.4s
	fmla	v27.4s, v23.4s, v3.4s
	movi	v23.4s, 0
	sxtl2	v30.8h, v30.16b
	scvtf	v24.4s, v24.4s
	sxtl2	v29.4s, v29.8h
	fmla	v23.4s, v28.4s, v4.4s
	movi	v28.4s, 0
	sxtl2	v31.8h, v31.16b
	sxtl	v21.4s, v30.4h
	scvtf	v29.4s, v29.4s
	fmla	v28.4s, v24.4s, v5.4s
	sxtl2	v30.4s, v30.8h
	movi	v24.4s, 0
	ldp	q7, q16, [x1, 32]
	sxtl	v22.4s, v31.4h
	scvtf	v30.4s, v30.4s
	fmla	v24.4s, v29.4s, v6.4s
	sxtl2	v31.4s, v31.8h
	mov	v29.16b, v27.16b
	mov	v27.16b, v23.16b
	ldp	q17, q18, [x1, 96]
	add	x1, x1, 128
	scvtf	v31.4s, v31.4s
	fmla	v27.4s, v30.4s, v16.4s
	scvtf	v21.4s, v21.4s
	mov	v30.16b, v28.16b
	scvtf	v22.4s, v22.4s
	mov	v28.16b, v24.16b
	fmla	v29.4s, v21.4s, v7.4s
	fmla	v30.4s, v22.4s, v17.4s
	fmla	v28.4s, v31.4s, v18.4s
	fadd	v29.4s, v29.4s, v27.4s
	fadd	v31.4s, v30.4s, v28.4s
	fmla	v20.4s, v29.4s, v26.s[0]
	fmla	v19.4s, v31.4s, v26.s[0]
	cmp	x1, x4
	bne	.L170
	fadd	v20.4s, v20.4s, v19.4s
	add	x8, x8, x0
	faddp	v20.4s, v20.4s, v20.4s
	faddp	v20.4s, v20.4s, v20.4s
	str	s20, [x23, x7, lsl 2]
	add	x7, x7, 1
	cmp	x6, x7
	bgt	.L169
	mov	w0, 0
.L203:
	ldp	x23, x24, [sp, 48]
	ldp	x27, x28, [sp, 80]
	ldp	x29, x30, [sp], 128
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 27
	.cfi_restore 28
	.cfi_restore 23
	.cfi_restore 24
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
	mov	x16, 0
	mov	x17, 0
	ret
	.p2align 2,,3
.L161:
	.cfi_restore_state
	mov	x0, 8680820740569200760
	sub	x4, x4, #1
	movk	x0, 0x787e, lsl 0
	cmp	x4, x0
	bhi	.L163
	tst	x3, 31
	bne	.L163
	cmp	x27, 0
	ccmp	x2, 0, 4, ne
	beq	.L163
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	ble	.L163
	cmp	x1, 0
	ble	.L163
	asr	x0, x3, 5
	stp	x25, x26, [sp, 64]
	.cfi_offset 26, -56
	.cfi_offset 25, -64
	add	x0, x0, x0, lsl 4
	stp	x21, x22, [sp, 32]
	.cfi_offset 22, -88
	.cfi_offset 21, -96
	lsl	x26, x0, 1
	udiv	x0, x1, x26
	msub	x21, x0, x26, x1
	cbnz	x21, .L199
	cmp	x6, x0
	beq	.L202
.L199:
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	ldp	x25, x26, [sp, 64]
	.cfi_restore 26
	.cfi_restore 25
	b	.L163
.L201:
	cmp	x1, 0
	ble	.L163
	asr	x8, x3, 5
	add	x0, x8, x8, lsl 4
	lsl	x0, x0, 1
	udiv	x4, x1, x0
	msub	x9, x4, x0, x1
	cbnz	x9, .L163
	cmp	x6, x4
	bne	.L163
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L163
	add	x8, x2, x8, lsl 7
	mov	x10, 0
	.p2align 5,,15
.L172:
	movi	v30.4s, 0
	add	x3, x27, x10
	mov	x1, x2
	mov	v29.16b, v30.16b
	.p2align 5,,15
.L173:
	ldr	q7, [x3, 2]
	add	x3, x3, 34
	ldr	q25, [x3, -16]
	sxtl	v20.8h, v7.8b
	ldrh	w4, [x3, -34]
	sxtl2	v7.8h, v7.16b
	sxtl	v2.8h, v25.8b
	sxtl2	v25.8h, v25.16b
	sxtl	v22.4s, v20.4h
	ldr	s28, [x7, x4, lsl 2]
	sxtl2	v20.4s, v20.8h
	sxtl	v4.4s, v2.4h
	sxtl2	v2.4s, v2.8h
	ldp	q21, q19, [x1]
	ldp	q3, q1, [x1, 64]
	sxtl	v18.4s, v7.4h
	sxtl	v23.4s, v25.4h
	movi	v16.4s, 0
	movi	v5.4s, 0
	movi	v24.4s, 0
	movi	v26.4s, 0
	scvtf	v22.4s, v22.4s
	scvtf	v20.4s, v20.4s
	sxtl2	v7.4s, v7.8h
	scvtf	v4.4s, v4.4s
	scvtf	v2.4s, v2.4s
	sxtl2	v25.4s, v25.8h
	ldp	q17, q6, [x1, 32]
	ldp	q0, q27, [x1, 96]
	add	x1, x1, 128
	fmla	v16.4s, v22.4s, v21.4s
	scvtf	v18.4s, v18.4s
	scvtf	v7.4s, v7.4s
	fmla	v5.4s, v20.4s, v19.4s
	fmla	v24.4s, v4.4s, v3.4s
	scvtf	v23.4s, v23.4s
	scvtf	v25.4s, v25.4s
	fmla	v26.4s, v2.4s, v1.4s
	fmla	v16.4s, v18.4s, v17.4s
	fmla	v5.4s, v7.4s, v6.4s
	fmla	v24.4s, v23.4s, v0.4s
	fmla	v26.4s, v25.4s, v27.4s
	fadd	v5.4s, v16.4s, v5.4s
	fadd	v26.4s, v24.4s, v26.4s
	fmla	v29.4s, v5.4s, v28.s[0]
	fmla	v30.4s, v26.4s, v28.s[0]
	cmp	x8, x1
	bne	.L173
	fadd	v29.4s, v29.4s, v30.4s
	add	x10, x10, x0
	faddp	v29.4s, v29.4s, v29.4s
	faddp	v29.4s, v29.4s, v29.4s
	str	s29, [x23, x9, lsl 2]
	add	x9, x9, 1
	cmp	x6, x9
	bgt	.L172
	mov	w0, 0
	b	.L203
.L202:
	.cfi_offset 21, -96
	.cfi_offset 22, -88
	.cfi_offset 25, -64
	.cfi_offset 26, -56
	mov	x0, 4611686018427387903
	cmp	x3, x0
	bhi	.L199
	mov	x25, x6
	mov	x28, x2
	add	x22, x27, x26
	mov	x24, 0
	stp	x19, x20, [sp, 16]
	.cfi_offset 20, -104
	.cfi_offset 19, -112
	.p2align 5,,15
.L167:
	add	x20, x27, x24
	movi	v20.4s, 0
	mov	x19, x28
	mov	v21.16b, v20.16b
	.p2align 5,,15
.L168:
	ldrh	w0, [x20]
	add	x20, x20, 34
	stp	q21, q20, [sp, 96]
	bl	mt_fp16_to_f32
	ldr	q30, [x20, -32]
	ldr	q31, [x20, -16]
	sxtl	v28.8h, v30.8b
	ldp	q4, q5, [x19]
	sxtl	v29.8h, v31.8b
	sxtl	v24.4s, v28.4h
	movi	v27.4s, 0
	sxtl2	v28.4s, v28.8h
	sxtl	v25.4s, v29.4h
	scvtf	v24.4s, v24.4s
	ldp	q6, q7, [x19, 64]
	scvtf	v28.4s, v28.4s
	fmla	v27.4s, v24.4s, v4.4s
	movi	v24.4s, 0
	sxtl2	v30.8h, v30.16b
	scvtf	v25.4s, v25.4s
	sxtl2	v29.4s, v29.8h
	fmla	v24.4s, v28.4s, v5.4s
	movi	v28.4s, 0
	sxtl2	v31.8h, v31.16b
	sxtl	v22.4s, v30.4h
	scvtf	v29.4s, v29.4s
	fmla	v28.4s, v25.4s, v6.4s
	sxtl2	v30.4s, v30.8h
	movi	v25.4s, 0
	ldp	q16, q17, [x19, 32]
	sxtl	v23.4s, v31.4h
	scvtf	v30.4s, v30.4s
	fmla	v25.4s, v29.4s, v7.4s
	sxtl2	v31.4s, v31.8h
	mov	v29.16b, v27.16b
	mov	v27.16b, v24.16b
	ldp	q18, q19, [x19, 96]
	add	x19, x19, 128
	scvtf	v31.4s, v31.4s
	fmla	v27.4s, v30.4s, v17.4s
	scvtf	v22.4s, v22.4s
	mov	v30.16b, v28.16b
	scvtf	v23.4s, v23.4s
	mov	v28.16b, v25.16b
	fmla	v29.4s, v22.4s, v16.4s
	ldp	q21, q20, [sp, 96]
	fmla	v30.4s, v23.4s, v18.4s
	fmla	v28.4s, v31.4s, v19.4s
	fadd	v29.4s, v29.4s, v27.4s
	fadd	v31.4s, v30.4s, v28.4s
	fmla	v21.4s, v29.4s, v0.s[0]
	fmla	v20.4s, v31.4s, v0.s[0]
	cmp	x20, x22
	bne	.L168
	fadd	v21.4s, v21.4s, v20.4s
	add	x24, x24, x26
	add	x22, x20, x26
	faddp	v21.4s, v21.4s, v21.4s
	faddp	v21.4s, v21.4s, v21.4s
	str	s21, [x23, x21, lsl 2]
	add	x21, x21, 1
	cmp	x25, x21
	bgt	.L167
	ldp	x19, x20, [sp, 16]
	.cfi_restore 20
	.cfi_restore 19
	mov	w0, 0
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	ldp	x25, x26, [sp, 64]
	.cfi_restore 26
	.cfi_restore 25
	ldp	x23, x24, [sp, 48]
	ldp	x27, x28, [sp, 80]
	ldp	x29, x30, [sp], 128
	.cfi_restore 30
	.cfi_restore 29
	.cfi_restore 27
	.cfi_restore 28
	.cfi_restore 23
	.cfi_restore 24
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
	mov	x16, 0
	mov	x17, 0
	ret
	.cfi_endproc
.LFE3910:
	.size	mt_q8_matvec_scale, .-mt_q8_matvec_scale
	.align	2
	.p2align 5,,15
	.global	mt_f32_matvec
	.type	mt_f32_matvec, %function
mt_f32_matvec:
.LFB3911:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	sub	x7, x3, #1
	mov	x6, 2305843009213693950
	mov	x29, sp
	cmp	x7, x6
	bhi	.L205
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L205
	cmp	x4, 0
	ccmp	x2, x4, 4, ne
	beq	.L205
	cmp	x5, 0
	ble	.L205
	cmp	x1, 0
	ble	.L205
	lsl	x10, x3, 2
	udiv	x6, x1, x10
	msub	x1, x6, x10, x1
	cbnz	x1, .L205
	cmp	x5, x6
	bne	.L205
	lsr	x8, x3, 3
	add	x9, x4, x5, lsl 2
	mov	x7, x4
	mov	x5, x0
	lsl	x12, x8, 5
	sub	x11, x3, #8
	lsl	x8, x8, 3
	.p2align 5,,15
.L212:
	tbnz	x11, #63, .L214
	mov	x6, x8
.L210:
	movi	v31.4s, 0
	mov	x1, x2
	add	x4, x12, x5
	mov	x0, x5
	mov	v30.16b, v31.16b
	.p2align 5,,15
.L207:
	ldp	q29, q27, [x1], 32
	ldp	q28, q26, [x0], 32
	fmla	v31.4s, v27.4s, v26.4s
	fmla	v30.4s, v28.4s, v29.4s
	cmp	x4, x0
	bne	.L207
	fadd	v31.4s, v31.4s, v30.4s
	faddp	v31.4s, v31.4s, v31.4s
	faddp	v31.4s, v31.4s, v31.4s
	fmov	s30, s31
	cmp	x3, x8
	ble	.L224
.L206:
	lsl	x0, x6, 2
	add	x1, x6, 1
	ldr	s31, [x2, x0]
	ldr	s29, [x5, x0]
	fmul	s31, s31, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L211
	add	x1, x0, 4
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 2
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L211
	add	x1, x0, 8
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 3
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L211
	add	x1, x0, 12
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 4
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L211
	add	x1, x0, 16
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 5
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x1, x3
	bge	.L211
	add	x1, x0, 20
	add	x6, x6, 6
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x6
	ble	.L211
	add	x0, x0, 24
	ldr	s30, [x2, x0]
	ldr	s29, [x5, x0]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
.L211:
	add	x5, x5, x10
	str	s31, [x7], 4
	cmp	x9, x7
	bne	.L212
.L213:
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
	ret
	.p2align 2,,3
.L205:
	.cfi_restore_state
	mov	w0, -1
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
	ret
	.p2align 2,,3
.L224:
	.cfi_restore_state
	str	s31, [x7], 4
	cmp	x9, x7
	beq	.L213
	add	x5, x5, x10
	b	.L210
	.p2align 2,,3
.L214:
	movi	v30.2s, #0
	mov	x6, 0
	b	.L206
	.cfi_endproc
.LFE3911:
	.size	mt_f32_matvec, .-mt_f32_matvec
	.align	2
	.p2align 5,,15
	.global	mt_q8_matvec
	.type	mt_q8_matvec, %function
mt_q8_matvec:
.LFB3912:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	mov	x29, sp
	ldp	x29, x30, [sp], 16
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	b	matvec_bits
	.cfi_endproc
.LFE3912:
	.size	mt_q8_matvec, .-mt_q8_matvec
	.align	2
	.p2align 5,,15
	.global	mt_q8_kernel_available
	.type	mt_q8_kernel_available, %function
mt_q8_kernel_available:
.LFB3919:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	cmp	w0, 4
	cset	w0, ls
	mov	x29, sp
	ldp	x29, x30, [sp], 16
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	ret
	.cfi_endproc
.LFE3919:
	.size	mt_q8_kernel_available, .-mt_q8_kernel_available
	.align	2
	.p2align 5,,15
	.global	mt_q8_matvec_kernel
	.type	mt_q8_matvec_kernel, %function
mt_q8_matvec_kernel:
.LFB3920:
	.cfi_startproc
	sub	sp, sp, #256
	.cfi_def_cfa_offset 256
	adrp	x7, :got:__stack_chk_guard
	ldr	x7, [x7, :got_lo12:__stack_chk_guard]
	stp	x29, x30, [sp, 192]
	.cfi_offset 29, -64
	.cfi_offset 30, -56
	add	x29, sp, 192
	str	x4, [sp, 8]
	stp	x19, x20, [sp, 208]
	.cfi_offset 19, -48
	.cfi_offset 20, -40
	mov	x19, x1
	mov	x20, x5
	stp	x21, x22, [sp, 224]
	.cfi_offset 21, -32
	.cfi_offset 22, -24
	mov	x22, x3
	mov	x21, x6
	stp	x23, x24, [sp, 240]
	.cfi_offset 23, -16
	.cfi_offset 24, -8
	mov	x23, x2
	mov	w24, w0
	stp	q26, q27, [sp, 16]
	ldr	x1, [x7]
	str	x1, [sp, 184]
	mov	x1, 0
	bl	mt_q8_kernel_available
	cmp	w0, 0
	ldr	x3, [sp, 8]
	mov	x0, 8680820740569200760
	movk	x0, 0x787e, lsl 0
	sub	x1, x3, #1
	ccmp	x1, x0, 2, ne
	bhi	.L230
	tst	x3, 31
	bne	.L230
	cmp	x19, 0
	ccmp	x22, 0, 4, ne
	bne	.L331
.L230:
	mov	w0, -1
.L229:
	adrp	x1, :got:__stack_chk_guard
	ldr	x1, [x1, :got_lo12:__stack_chk_guard]
	ldr	x3, [sp, 184]
	ldr	x2, [x1]
	subs	x3, x3, x2
	mov	x2, 0
	bne	.L329
	ldp	x29, x30, [sp, 192]
	ldp	x19, x20, [sp, 208]
	ldp	x21, x22, [sp, 224]
	ldp	x23, x24, [sp, 240]
	add	sp, sp, 256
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
.L331:
	.cfi_restore_state
	cmp	x20, 0
	ccmp	x22, x20, 4, ne
	ccmp	x21, 0, 4, ne
	ble	.L230
	cmp	x23, 0
	ble	.L230
	asr	x8, x3, 5
	add	x1, x8, x8, lsl 4
	lsl	x1, x1, 1
	udiv	x0, x23, x1
	msub	x5, x0, x1, x23
	cbnz	x5, .L230
	cmp	x21, x0
	bne	.L230
	mov	x0, 4611686018427387903
	cmp	x3, x0
	bhi	.L230
	cmp	w24, 2
	beq	.L233
	bgt	.L234
	cbz	w24, .L235
	cmp	w24, 1
	bne	.L230
	sub	x15, x21, #2
	cmp	x21, 1
	beq	.L279
	add	x14, x8, x8, lsl 4
	mov	x12, x1
	add	x8, x22, x8, lsl 7
	add	x13, x20, 4
	mov	x11, 0
	mov	w9, 112
	mov	w10, 512
.L242:
	movi	v26.4s, 0
	add	x7, x19, x11
	add	x6, x19, x12
	mov	x2, x22
	mov	v24.16b, v26.16b
	mov	v27.16b, v26.16b
	mov	v25.16b, v26.16b
	b	.L255
	.p2align 2,,3
.L252:
	lsl	w16, w0, 1
	tbnz	x0, 9, .L280
	tbnz	x0, 8, .L244
	lsl	w16, w0, 3
	tbnz	x0, 7, .L281
	tbnz	x0, 6, .L244
	lsl	w16, w0, 5
	tbnz	x0, 5, .L282
	tbnz	x0, 4, .L244
	lsl	w16, w0, 7
	tbnz	x0, 3, .L283
	lsl	w17, w0, 8
	tbnz	x0, 2, .L244
	tst	x4, 2
	csel	w16, w17, w10, ne
.L244:
	lsl	w0, w0, 22
	ubfiz	w16, w16, 14, 9
	clz	w0, w0
	sub	w0, w9, w0
	orr	w16, w16, w0, lsl 23
.L245:
	ldr	q3, [x6, 2]
	lsl	w4, w4, 16
	ldr	q4, [x6, 18]
	and	w4, w4, -2147483648
	sxtl	v29.8h, v3.8b
	orr	w0, w4, w16
	sxtl2	v3.8h, v3.16b
	add	x2, x2, 128
	sxtl	v30.8h, v4.8b
	add	x7, x7, 34
	sxtl2	v4.8h, v4.16b
	add	x6, x6, 34
	sxtl	v5.4s, v29.4h
	sxtl2	v29.4s, v29.8h
	sxtl	v16.4s, v30.4h
	sxtl2	v30.4s, v30.8h
	scvtf	v5.4s, v5.4s
	sxtl	v1.4s, v3.4h
	sxtl	v2.4s, v4.4h
	scvtf	v29.4s, v29.4s
	fmul	v5.4s, v5.4s, v28.4s
	fmov	s31, w0
	sxtl2	v3.4s, v3.8h
	scvtf	v16.4s, v16.4s
	scvtf	v30.4s, v30.4s
	sxtl2	v4.4s, v4.8h
	fmul	v29.4s, v29.4s, v17.4s
	fmul	v28.4s, v16.4s, v19.4s
	fmul	v30.4s, v30.4s, v18.4s
	scvtf	v17.4s, v1.4s
	scvtf	v3.4s, v3.4s
	scvtf	v18.4s, v2.4s
	scvtf	v4.4s, v4.4s
	mov	v19.16b, v5.16b
	fmla	v29.4s, v3.4s, v22.4s
	fmla	v28.4s, v18.4s, v20.4s
	fmla	v30.4s, v4.4s, v21.4s
	fmla	v19.4s, v17.4s, v23.4s
	fadd	v30.4s, v28.4s, v30.4s
	fadd	v29.4s, v19.4s, v29.4s
	mov	v28.16b, v25.16b
	fmla	v28.4s, v29.4s, v31.s[0]
	mov	v29.16b, v27.16b
	mov	v25.16b, v28.16b
	fmla	v29.4s, v30.4s, v31.s[0]
	mov	v27.16b, v29.16b
	cmp	x2, x8
	beq	.L247
.L255:
	ldrh	w0, [x7]
	ldp	q28, q17, [x2]
	ands	w4, w0, 1023
	ubfx	x17, x0, 10, 5
	cset	w18, ne
	cmp	w17, 0
	ldp	q23, q22, [x2, 32]
	ccmp	w18, 0, 4, eq
	ldp	q19, q18, [x2, 64]
	ldp	q20, q21, [x2, 96]
	beq	.L248
	lsl	w16, w4, 1
	tbnz	x4, 9, .L286
	tbnz	x4, 8, .L249
	lsl	w16, w4, 3
	tbnz	x4, 7, .L287
	tbnz	x4, 6, .L249
	lsl	w16, w4, 5
	tbnz	x4, 5, .L288
	tbnz	x4, 4, .L249
	lsl	w16, w4, 7
	tbnz	x4, 3, .L289
	lsl	w17, w4, 8
	tbnz	x4, 2, .L249
	tst	x0, 2
	csel	w16, w17, w10, ne
.L249:
	lsl	w4, w4, 22
	ubfiz	w16, w16, 14, 9
	clz	w4, w4
	sub	w4, w9, w4
	orr	w16, w16, w4, lsl 23
.L250:
	ldr	q7, [x7, 2]
	lsl	w0, w0, 16
	ldr	q16, [x7, 18]
	and	w0, w0, -2147483648
	sxtl	v30.8h, v7.8b
	orr	w0, w0, w16
	sxtl2	v7.8h, v7.16b
	ldrh	w4, [x6]
	sxtl	v31.8h, v16.8b
	sxtl2	v16.8h, v16.16b
	sxtl	v5.4s, v30.4h
	ubfx	x18, x4, 10, 5
	sxtl2	v30.4s, v30.8h
	sxtl	v6.4s, v31.4h
	sxtl	v3.4s, v7.4h
	sxtl2	v31.4s, v31.8h
	scvtf	v30.4s, v30.4s
	sxtl2	v7.4s, v7.8h
	scvtf	v6.4s, v6.4s
	sxtl	v4.4s, v16.4h
	scvtf	v5.4s, v5.4s
	scvtf	v7.4s, v7.4s
	fmul	v6.4s, v6.4s, v19.4s
	fmov	s29, w0
	scvtf	v31.4s, v31.4s
	ands	w0, w4, 1023
	sxtl2	v16.4s, v16.8h
	cset	w17, ne
	fmul	v30.4s, v30.4s, v17.4s
	cmp	w18, 0
	fmul	v5.4s, v5.4s, v28.4s
	ccmp	w17, 0, 4, eq
	scvtf	v3.4s, v3.4s
	fmul	v31.4s, v31.4s, v18.4s
	fmla	v30.4s, v7.4s, v22.4s
	scvtf	v4.4s, v4.4s
	mov	v7.16b, v6.16b
	scvtf	v16.4s, v16.4s
	fmla	v5.4s, v3.4s, v23.4s
	mov	v6.16b, v26.16b
	fmla	v7.4s, v4.4s, v20.4s
	fmla	v31.4s, v16.4s, v21.4s
	fadd	v30.4s, v30.4s, v5.4s
	fadd	v31.4s, v31.4s, v7.4s
	mov	v7.16b, v24.16b
	fmla	v6.4s, v31.4s, v29.s[0]
	fmla	v7.4s, v30.4s, v29.s[0]
	mov	v26.16b, v6.16b
	mov	v24.16b, v7.16b
	bne	.L252
	mov	w16, 0
	cbz	w18, .L245
	lsl	w0, w0, 13
	add	w16, w18, 112
	orr	w17, w0, w17, lsl 22
	cmp	w18, 31
	orr	w17, w17, 2139095040
	orr	w16, w0, w16, lsl 23
	csel	w16, w16, w17, ne
	b	.L245
	.p2align 2,,3
.L248:
	mov	w16, 0
	cbz	w17, .L250
	lsl	w16, w4, 13
	cmp	w17, 31
	beq	.L251
	add	w17, w17, 112
	orr	w16, w16, w17, lsl 23
	b	.L250
.L247:
	fadd	v6.4s, v6.4s, v7.4s
	add	x12, x12, x14, lsl 2
	fadd	v28.4s, v28.4s, v29.4s
	add	x11, x11, x14, lsl 2
	faddp	v6.4s, v6.4s, v6.4s
	faddp	v28.4s, v28.4s, v28.4s
	faddp	v6.4s, v6.4s, v6.4s
	faddp	v28.4s, v28.4s, v28.4s
	str	s6, [x20, x5, lsl 2]
	str	s28, [x13, x5, lsl 2]
	add	x5, x5, 2
	cmp	x5, x15
	ble	.L242
	lsr	x0, x21, 1
	and	x5, x21, -2
	tbnz	x21, 0, .L332
.L256:
	mov	w0, 0
	b	.L229
.L332:
	madd	x19, x1, x5, x19
	add	x20, x20, x0, lsl 3
	sub	x5, x21, x5
.L241:
	adrp	x0, :got:__stack_chk_guard
	ldr	x0, [x0, :got_lo12:__stack_chk_guard]
	ldr	x4, [sp, 184]
	ldr	x2, [x0]
	subs	x4, x4, x2
	mov	x2, 0
	bne	.L329
	mul	x1, x1, x5
.L328:
	ldp	x29, x30, [sp, 192]
	mov	x4, x20
	ldp	x23, x24, [sp, 240]
	mov	x2, x22
	mov	x0, x19
	ldp	x21, x22, [sp, 224]
	ldp	x19, x20, [sp, 208]
	add	sp, sp, 256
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
	b	matvec_bits
.L251:
	.cfi_restore_state
	orr	w18, w16, w18, lsl 22
	orr	w16, w18, 2139095040
	b	.L250
.L280:
	mov	w16, w0
	b	.L244
.L286:
	mov	w16, w4
	b	.L249
.L281:
	lsl	w16, w0, 2
	b	.L244
.L287:
	lsl	w16, w4, 2
	b	.L249
.L234:
	cmp	w24, 3
	beq	.L237
	cmp	w24, 4
	bne	.L230
	add	x8, x22, x8, lsl 7
	mov	x11, 0
	mov	w10, 112
	mov	w12, 512
.L238:
	movi	v21.4s, 0
	add	x6, x19, x11
	mov	x0, x22
	mov	v22.16b, v21.16b
	b	.L277
	.p2align 2,,3
.L334:
	lsl	w4, w2, 1
	tbnz	x2, 9, .L304
	tbnz	x2, 8, .L274
	lsl	w4, w2, 3
	tbnz	x2, 7, .L305
	tbnz	x2, 6, .L274
	lsl	w4, w2, 5
	tbnz	x2, 5, .L306
	tbnz	x2, 4, .L274
	lsl	w4, w2, 7
	tbnz	x2, 3, .L307
	lsl	w7, w2, 8
	tbnz	x2, 2, .L274
	tst	x3, 2
	csel	w4, w7, w12, ne
.L274:
	lsl	w2, w2, 22
	ubfiz	w4, w4, 14, 9
	clz	w2, w2
	sub	w2, w10, w2
	orr	w4, w4, w2, lsl 23
.L275:
	ldr	q30, [x6, 2]
	lsl	w3, w3, 16
	ldr	q31, [x6, 18]
	and	w3, w3, -2147483648
	sxtl	v25.8h, v30.8b
	orr	w2, w3, w4
	sxtl2	v30.8h, v30.16b
	add	x6, x6, 34
	sxtl	v26.8h, v31.8b
	ldp	q27, q23, [x0]
	fmov	s29, w2
	scvtf	v25.8h, v25.8h
	scvtf	v26.8h, v26.8h
	ldp	q28, q24, [x0, 64]
	fcvtl	v16.4s, v25.4h
	scvtf	v30.8h, v30.8h
	fcvtl	v7.4s, v26.4h
	sxtl2	v31.8h, v31.16b
	fcvtl2	v25.4s, v25.8h
	ldp	q17, q18, [x0, 32]
	scvtf	v31.8h, v31.8h
	fmul	v27.4s, v27.4s, v16.4s
	fmul	v25.4s, v23.4s, v25.4s
	fcvtl	v16.4s, v30.4h
	fmul	v28.4s, v28.4s, v7.4s
	fcvtl2	v30.4s, v30.8h
	fcvtl2	v26.4s, v26.8h
	ldp	q19, q20, [x0, 96]
	add	x0, x0, 128
	fcvtl	v23.4s, v31.4h
	fmla	v25.4s, v30.4s, v18.4s
	fcvtl2	v31.4s, v31.8h
	mov	v30.16b, v28.16b
	fmul	v26.4s, v24.4s, v26.4s
	fmla	v27.4s, v16.4s, v17.4s
	fmla	v30.4s, v23.4s, v19.4s
	fmla	v26.4s, v31.4s, v20.4s
	fadd	v28.4s, v27.4s, v25.4s
	fadd	v31.4s, v30.4s, v26.4s
	fmla	v22.4s, v28.4s, v29.s[0]
	fmla	v21.4s, v31.4s, v29.s[0]
	cmp	x8, x0
	beq	.L333
.L277:
	ldrh	w3, [x6]
	ands	w2, w3, 1023
	ubfx	x9, x3, 10, 5
	cset	w7, ne
	cmp	w9, 0
	ccmp	w7, 0, 4, eq
	bne	.L334
	mov	w4, 0
	cbz	w9, .L275
	lsl	w2, w2, 13
	add	w4, w9, 112
	orr	w7, w2, w7, lsl 22
	cmp	w9, 31
	orr	w7, w7, 2139095040
	orr	w4, w2, w4, lsl 23
	csel	w4, w4, w7, ne
	b	.L275
.L333:
	fadd	v22.4s, v22.4s, v21.4s
	add	x11, x11, x1
	faddp	v22.4s, v22.4s, v22.4s
	faddp	v22.4s, v22.4s, v22.4s
	str	s22, [x20, x5, lsl 2]
	add	x5, x5, 1
	cmp	x21, x5
	bgt	.L238
	mov	w0, 0
	b	.L229
.L304:
	mov	w4, w2
	b	.L274
.L305:
	lsl	w4, w2, 2
	b	.L274
.L306:
	lsl	w4, w2, 4
	b	.L274
.L288:
	lsl	w16, w4, 4
	b	.L249
.L282:
	lsl	w16, w0, 4
	b	.L244
.L283:
	lsl	w16, w0, 6
	b	.L244
.L289:
	lsl	w16, w4, 6
	b	.L249
.L307:
	lsl	w4, w2, 6
	b	.L274
.L237:
	movi	v25.4s, 0
	add	x9, sp, 48
	add	x12, sp, 112
	mov	x11, 0
	mov	x13, 0
	mov	w10, 112
	mov	w14, 512
.L272:
	add	x5, x19, x13
	mov	x2, x22
	mov	x6, 0
	stp	q25, q25, [sp, 48]
	stp	q25, q25, [sp, 112]
	b	.L271
	.p2align 2,,3
.L336:
	lsl	w4, w0, 1
	tbnz	x0, 9, .L298
	tbnz	x0, 8, .L268
	lsl	w4, w0, 3
	tbnz	x0, 7, .L299
	tbnz	x0, 6, .L268
	lsl	w4, w0, 5
	tbnz	x0, 5, .L300
	tbnz	x0, 4, .L268
	lsl	w4, w0, 7
	tbnz	x0, 3, .L301
	lsl	w7, w0, 8
	tbnz	x0, 2, .L268
	tst	x3, 2
	csel	w4, w7, w14, ne
.L268:
	lsl	w0, w0, 22
	ubfiz	w4, w4, 14, 9
	clz	w0, w0
	sub	w0, w10, w0
	orr	w4, w4, w0, lsl 23
.L269:
	ldr	q30, [x5, 2]
	ubfiz	x0, x6, 4, 1
	ldr	q31, [x5, 18]
	lsl	w3, w3, 16
	sxtl	v27.8h, v30.8b
	and	w3, w3, -2147483648
	ldp	q5, q6, [x2]
	orr	w3, w3, w4
	sxtl	v28.8h, v31.8b
	add	x6, x6, 1
	sxtl	v23.4s, v27.4h
	add	x5, x5, 34
	mov	v26.16b, v25.16b
	sxtl2	v27.4s, v27.8h
	sxtl2	v30.8h, v30.16b
	scvtf	v23.4s, v23.4s
	sxtl	v24.4s, v28.4h
	scvtf	v27.4s, v27.4s
	ldp	q7, q16, [x2, 64]
	fmov	s29, w3
	fmla	v26.4s, v23.4s, v5.4s
	mov	v23.16b, v25.16b
	sxtl2	v31.8h, v31.16b
	sxtl	v21.4s, v30.4h
	scvtf	v24.4s, v24.4s
	fmla	v23.4s, v27.4s, v6.4s
	sxtl2	v28.4s, v28.8h
	sxtl2	v30.4s, v30.8h
	mov	v27.16b, v25.16b
	ldp	q17, q18, [x2, 32]
	scvtf	v28.4s, v28.4s
	fmla	v27.4s, v24.4s, v7.4s
	sxtl	v22.4s, v31.4h
	scvtf	v30.4s, v30.4s
	sxtl2	v31.4s, v31.8h
	mov	v24.16b, v25.16b
	ldp	q19, q20, [x2, 96]
	add	x2, x2, 128
	scvtf	v31.4s, v31.4s
	fmla	v24.4s, v28.4s, v16.4s
	fmla	v23.4s, v30.4s, v18.4s
	mov	v28.16b, v26.16b
	mov	v30.16b, v27.16b
	scvtf	v21.4s, v21.4s
	scvtf	v22.4s, v22.4s
	ldr	q27, [x12, x0]
	fmla	v28.4s, v21.4s, v17.4s
	fmla	v30.4s, v22.4s, v19.4s
	fmla	v24.4s, v31.4s, v20.4s
	ldr	q26, [x9, x0]
	fadd	v28.4s, v28.4s, v23.4s
	fadd	v31.4s, v30.4s, v24.4s
	mov	v30.16b, v27.16b
	fmla	v26.4s, v28.4s, v29.s[0]
	fmla	v30.4s, v31.4s, v29.s[0]
	str	q26, [x9, x0]
	str	q30, [x12, x0]
	cmp	x8, x6
	beq	.L335
.L271:
	ldrh	w3, [x5]
	ands	w0, w3, 1023
	ubfx	x15, x3, 10, 5
	cset	w7, ne
	cmp	w15, 0
	ccmp	w7, 0, 4, eq
	bne	.L336
	mov	w4, 0
	cbz	w15, .L269
	lsl	w0, w0, 13
	add	w4, w15, 112
	orr	w7, w0, w7, lsl 22
	cmp	w15, 31
	orr	w7, w7, 2139095040
	orr	w4, w0, w4, lsl 23
	csel	w4, w4, w7, ne
	b	.L269
.L335:
	ldp	q31, q30, [sp, 48]
	add	x13, x13, x1
	ldp	q28, q29, [sp, 112]
	fadd	v31.4s, v31.4s, v28.4s
	fadd	v30.4s, v30.4s, v29.4s
	fadd	v31.4s, v31.4s, v30.4s
	faddp	v31.4s, v31.4s, v31.4s
	faddp	v31.4s, v31.4s, v31.4s
	str	s31, [x20, x11, lsl 2]
	add	x11, x11, 1
	cmp	x21, x11
	bgt	.L272
	mov	w0, 0
	b	.L229
.L298:
	mov	w4, w0
	b	.L268
.L299:
	lsl	w4, w0, 2
	b	.L268
.L300:
	lsl	w4, w0, 4
	b	.L268
.L301:
	lsl	w4, w0, 6
	b	.L268
.L233:
	subs	x18, x21, #4
	bmi	.L239
	movi	v23.4s, 0
	mov	x16, x20
	add	x17, x8, x8, lsl 4
	add	x13, x22, x8, lsl 7
	mov	x6, x19
	add	x12, sp, 112
	mov	w2, 112
	mov	w15, 512
.L240:
	mov	x11, x22
	mov	x14, 0
	stp	q23, q23, [sp, 48]
	stp	q23, q23, [sp, 80]
	stp	q23, q23, [sp, 112]
	stp	q23, q23, [sp, 144]
	.p2align 5,,15
.L265:
	add	x8, x14, x6
	ldp	q18, q17, [x11]
	add	x9, sp, 48
	ldp	q20, q19, [x11, 32]
	mov	x10, x12
	ldp	q22, q21, [x11, 64]
	ldp	q25, q24, [x11, 96]
.L262:
	ldrh	w4, [x8]
	ands	w0, w4, 1023
	ubfx	x23, x4, 10, 5
	cset	w30, ne
	cmp	w23, 0
	ccmp	w30, 0, 4, eq
	beq	.L258
	lsl	w7, w0, 1
	tbnz	x0, 9, .L292
	tbnz	x0, 8, .L259
	lsl	w7, w0, 3
	tbnz	x0, 7, .L293
	tbnz	x0, 6, .L259
	lsl	w7, w0, 5
	tbnz	x0, 5, .L294
	tbnz	x0, 4, .L259
	lsl	w7, w0, 7
	tbnz	x0, 3, .L295
	lsl	w23, w0, 8
	tbnz	x0, 2, .L259
	tst	x4, 2
	csel	w7, w23, w15, ne
.L259:
	lsl	w0, w0, 22
	ubfiz	w7, w7, 14, 9
	clz	w0, w0
	sub	w0, w2, w0
	orr	w7, w7, w0, lsl 23
.L260:
	ldr	q26, [x8, 2]
	lsl	w4, w4, 16
	ldr	q16, [x8, 18]
	and	w4, w4, -2147483648
	sxtl	v30.8h, v26.8b
	orr	w0, w4, w7
	sxtl2	v26.8h, v26.16b
	add	x8, x8, x1
	sxtl	v29.8h, v16.8b
	sxtl2	v16.8h, v16.16b
	sxtl	v28.4s, v30.4h
	sxtl2	v30.4s, v30.8h
	sxtl	v27.4s, v29.4h
	sxtl2	v29.4s, v29.8h
	sxtl	v6.4s, v16.4h
	sxtl	v7.4s, v26.4h
	scvtf	v27.4s, v27.4s
	scvtf	v29.4s, v29.4s
	sxtl2	v16.4s, v16.8h
	scvtf	v28.4s, v28.4s
	scvtf	v30.4s, v30.4s
	sxtl2	v26.4s, v26.8h
	fmul	v27.4s, v27.4s, v22.4s
	fmov	s31, w0
	fmul	v29.4s, v29.4s, v21.4s
	scvtf	v6.4s, v6.4s
	scvtf	v26.4s, v26.4s
	scvtf	v16.4s, v16.4s
	fmul	v28.4s, v28.4s, v18.4s
	fmul	v30.4s, v30.4s, v17.4s
	scvtf	v7.4s, v7.4s
	fmla	v27.4s, v6.4s, v25.4s
	fmla	v29.4s, v16.4s, v24.4s
	fmla	v30.4s, v26.4s, v19.4s
	ldr	q26, [x10]
	fmla	v28.4s, v7.4s, v20.4s
	fadd	v29.4s, v27.4s, v29.4s
	ldr	q27, [x9]
	fadd	v30.4s, v28.4s, v30.4s
	mov	v28.16b, v26.16b
	fmla	v28.4s, v29.4s, v31.s[0]
	mov	v29.16b, v27.16b
	str	q28, [x10], 16
	fmla	v29.4s, v30.4s, v31.s[0]
	str	q29, [x9], 16
	cmp	x9, x12
	bne	.L262
	add	x11, x11, 128
	add	x14, x14, 34
	cmp	x13, x11
	bne	.L265
	ldp	q25, q27, [sp, 48]
	add	x5, x5, 4
	ldp	q29, q31, [sp, 80]
	add	x6, x6, x17, lsl 3
	ldp	q24, q26, [sp, 112]
	add	x16, x16, 16
	ldp	q28, q30, [sp, 144]
	fadd	v24.4s, v25.4s, v24.4s
	fadd	v26.4s, v27.4s, v26.4s
	fadd	v28.4s, v29.4s, v28.4s
	fadd	v30.4s, v31.4s, v30.4s
	faddp	v24.4s, v24.4s, v24.4s
	faddp	v26.4s, v26.4s, v26.4s
	faddp	v28.4s, v28.4s, v28.4s
	faddp	v30.4s, v30.4s, v30.4s
	faddp	v24.4s, v24.4s, v24.4s
	faddp	v26.4s, v26.4s, v26.4s
	faddp	v28.4s, v28.4s, v28.4s
	faddp	v30.4s, v30.4s, v30.4s
	stp	s24, s26, [x16, -16]
	stp	s28, s30, [x16, -8]
	cmp	x5, x18
	ble	.L240
	and	x0, x21, -4
	lsr	x2, x21, 2
	cmp	x21, x0
	beq	.L256
	madd	x19, x1, x0, x19
	sub	x21, x21, x0
	add	x20, x20, x2, lsl 4
.L239:
	adrp	x0, :got:__stack_chk_guard
	ldr	x0, [x0, :got_lo12:__stack_chk_guard]
	ldr	x4, [sp, 184]
	ldr	x2, [x0]
	subs	x4, x4, x2
	mov	x2, 0
	bne	.L329
	mul	x1, x1, x21
	mov	x5, x21
	b	.L328
	.p2align 2,,3
.L258:
	mov	w7, 0
	cbz	w23, .L260
	lsl	w0, w0, 13
	add	w7, w23, 112
	orr	w30, w0, w30, lsl 22
	cmp	w23, 31
	orr	w30, w30, 2139095040
	orr	w7, w0, w7, lsl 23
	csel	w7, w7, w30, ne
	b	.L260
	.p2align 2,,3
.L292:
	mov	w7, w0
	b	.L259
	.p2align 2,,3
.L293:
	lsl	w7, w0, 2
	b	.L259
.L294:
	lsl	w7, w0, 4
	b	.L259
.L295:
	lsl	w7, w0, 6
	b	.L259
.L235:
	adrp	x0, :got:__stack_chk_guard
	ldr	x0, [x0, :got_lo12:__stack_chk_guard]
	ldr	x2, [sp, 184]
	ldr	x1, [x0]
	subs	x2, x2, x1
	mov	x1, 0
	bne	.L329
	ldp	x29, x30, [sp, 192]
	mov	x5, x21
	mov	x4, x20
	mov	x2, x22
	mov	x1, x23
	mov	x0, x19
	ldp	x21, x22, [sp, 224]
	ldp	x19, x20, [sp, 208]
	ldp	x23, x24, [sp, 240]
	add	sp, sp, 256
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
	b	matvec_bits
.L279:
	.cfi_restore_state
	mov	x5, 1
	b	.L241
.L329:
	bl	__stack_chk_fail
	.cfi_endproc
.LFE3920:
	.size	mt_q8_matvec_kernel, .-mt_q8_matvec_kernel
	.ident	"GCC: (GNU) 16.2.0"
	.section	.note.GNU-stack,"",@progbits

	.aeabi_subsection aeabi_feature_and_bits, optional, ULEB128
	.aeabi_attribute Tag_Feature_BTI, 0
	.aeabi_attribute Tag_Feature_PAC, 0
	.aeabi_attribute Tag_Feature_GCS, 0
