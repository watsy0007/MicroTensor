	.arch armv8-a
	.file	"quant_q8.c"
	.text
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
	cbz	w1, .L9
	cmp	w1, 31
	bne	.L4
	cbz	w0, .L6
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
.L4:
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
.L9:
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
.L6:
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
.LFB3913:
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
.LFE3913:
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
	beq	.L49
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
	bhi	.L13
	cmp	w0, 2
	beq	.L14
	bgt	.L15
	cbz	w0, .L30
	mov	x2, 0
	mov	w8, 112
	mov	w9, 512
	cmp	w0, 1
	beq	.L17
.L13:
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
.L53:
	.cfi_restore_state
	lsl	w5, w4, 1
	tbnz	x4, 9, .L32
	tbnz	x4, 8, .L21
	lsl	w5, w4, 3
	tbnz	x4, 7, .L33
	tbnz	x4, 6, .L21
	lsl	w5, w4, 5
	tbnz	x4, 5, .L34
	tbnz	x4, 4, .L21
	lsl	w5, w4, 7
	tbnz	x4, 3, .L35
	lsl	w6, w4, 8
	tbnz	x4, 2, .L21
	tst	x0, 2
	csel	w5, w6, w9, ne
.L21:
	lsl	w4, w4, 22
	ubfiz	w5, w5, 14, 9
	clz	w4, w4
	sub	w4, w8, w4
	orr	w5, w5, w4, lsl 23
.L22:
	lsl	w0, w0, 16
	and	w0, w0, -2147483648
	orr	w0, w0, w5
	str	w0, [x19, x2, lsl 2]
	add	x2, x2, 1
	cmp	x3, x2
	beq	.L24
.L17:
	ldrh	w0, [x1, x2, lsl 1]
	ands	w4, w0, 1023
	ubfx	x7, x0, 10, 5
	cset	w6, ne
	cmp	w7, 0
	ccmp	w6, 0, 4, eq
	bne	.L53
	mov	w5, 0
	cbz	w7, .L22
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
	bne	.L17
	.p2align 5,,15
.L24:
	mov	w0, 0
.L54:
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
.L15:
	.cfi_restore_state
	cmp	w0, 3
	bne	.L13
	cbz	x4, .L13
	mov	x0, 0
	.p2align 5,,15
.L29:
	ldrh	w2, [x1, x0, lsl 1]
	ldr	s31, [x4, x2, lsl 2]
	str	s31, [x19, x0, lsl 2]
	add	x0, x0, 1
	cmp	x3, x0
	bne	.L29
	mov	w0, 0
	b	.L54
	.p2align 2,,3
.L30:
	stp	x21, x22, [sp, 32]
	.cfi_offset 22, -8
	.cfi_offset 21, -16
	mov	x22, x3
	mov	x21, x1
	mov	x20, 0
	.p2align 5,,15
.L16:
	ldrh	w0, [x21, x20, lsl 1]
	bl	mt_fp16_to_f32
	str	s0, [x19, x20, lsl 2]
	add	x20, x20, 1
	cmp	x22, x20
	bne	.L16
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
.L14:
	.cfi_def_cfa_offset 48
	.cfi_offset 19, -32
	.cfi_offset 20, -24
	.cfi_offset 29, -48
	.cfi_offset 30, -40
	cmp	x2, 6
	bls	.L38
	lsr	x4, x3, 3
	mov	x0, x19
	mov	x2, x1
	add	x5, x19, x4, lsl 5
	.p2align 5,,15
.L26:
	ldr	q31, [x2], 16
	fcvtl	v30.4s, v31.4h
	fcvtl2	v31.4s, v31.8h
	stp	q30, q31, [x0], 32
	cmp	x5, x0
	bne	.L26
	lsl	x0, x4, 3
	mov	x2, x0
	cmp	x3, x0
	beq	.L24
.L25:
	sub	x4, x3, x0
	sub	x5, x4, #1
	cmp	x5, 2
	bls	.L28
	lsl	x6, x0, 1
	lsl	x0, x0, 2
	and	x5, x4, -4
	ldr	d29, [x1, x6]
	fcvtl	v29.4s, v29.4h
	str	q29, [x19, x0]
	cmp	x5, x4
	beq	.L24
	add	x2, x2, x5
.L28:
	ldr	h31, [x1, x2, lsl 1]
	lsl	x0, x2, 2
	add	x4, x2, 1
	fcvt	s31, h31
	str	s31, [x19, x0]
	cmp	x3, x4
	ble	.L24
	add	x1, x1, x2, lsl 1
	add	x0, x19, x0
	add	x2, x2, 2
	ldr	h31, [x1, 2]
	fcvt	s31, h31
	str	s31, [x0, 4]
	cmp	x3, x2
	ble	.L24
	ldr	h31, [x1, 4]
	fcvt	s31, h31
	str	s31, [x0, 8]
	mov	w0, 0
	b	.L54
	.p2align 2,,3
.L32:
	mov	w5, w4
	b	.L21
	.p2align 2,,3
.L33:
	lsl	w5, w4, 2
	b	.L21
.L34:
	lsl	w5, w4, 4
	b	.L21
.L35:
	lsl	w5, w4, 6
	b	.L21
.L38:
	mov	x0, 0
	mov	x2, 0
	b	.L25
.L49:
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
	tbnz	x4, #63, .L68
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
	cbnz	x22, .L56
	asr	x21, x3, 5
	cmp	x5, x21
	bne	.L56
	cbz	x3, .L63
	cmp	x0, 0
	mov	x1, 4611686018427387903
	ccmp	x2, 0, 4, ne
	ccmp	x3, x1, 2, ne
	bhi	.L56
	stp	x19, x20, [sp, 16]
	.cfi_offset 20, -24
	.cfi_offset 19, -32
	mov	x20, x2
	add	x19, x0, 2
	b	.L62
	.p2align 2,,3
.L73:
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
	ble	.L72
.L62:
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
	bcs	.L73
	mov	x1, 0
	.p2align 5,,15
.L59:
	ldrb	w0, [x19, x1]
	cmp	w0, 127
	sub	w2, w0, #256
	csel	w0, w2, w0, gt
	scvtf	s31, w0
	fmul	s31, s31, s0
	str	s31, [x3, x1, lsl 2]
	add	x1, x1, 1
	cmp	x1, 32
	bne	.L59
	add	x22, x22, 1
	add	x19, x19, 34
	cmp	x21, x22
	bgt	.L62
.L72:
	ldp	x19, x20, [sp, 16]
	.cfi_restore 20
	.cfi_restore 19
.L63:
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
.L56:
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
.L68:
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
	tbnz	x4, #63, .L75
	ands	x4, x1, 3
	bne	.L75
	cmp	x3, x1, asr 2
	bne	.L75
	cbz	x3, .L80
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L75
	sub	x1, x3, #1
	cmp	x1, 5
	bls	.L81
	sub	x1, x2, #1
	sub	x1, x1, x0
	cmp	x1, 14
	bls	.L81
	lsr	x5, x3, 2
	mov	x1, 0
	lsl	x4, x5, 4
	.p2align 5,,15
.L79:
	ldr	q31, [x0, x1]
	str	q31, [x2, x1]
	add	x1, x1, 16
	cmp	x4, x1
	bne	.L79
	lsl	x1, x5, 2
	cmp	x3, x1
	beq	.L80
	ldr	w6, [x0, x4]
	add	x5, x1, 1
	str	w6, [x2, x4]
	cmp	x3, x5
	ble	.L80
	add	x5, x4, 4
	add	x1, x1, 2
	ldr	w6, [x0, x5]
	str	w6, [x2, x5]
	cmp	x1, x3
	bge	.L80
	add	x4, x4, 8
	ldr	w0, [x0, x4]
	str	w0, [x2, x4]
	.p2align 5,,15
.L80:
	mov	w0, 0
.L74:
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
.L81:
	.cfi_restore_state
	ldr	w1, [x0, x4, lsl 2]
	str	w1, [x2, x4, lsl 2]
	add	x4, x4, 1
	cmp	x3, x4
	ble	.L80
	ldr	w1, [x0, x4, lsl 2]
	str	w1, [x2, x4, lsl 2]
	add	x4, x4, 1
	cmp	x3, x4
	bgt	.L81
	b	.L80
.L75:
	mov	w0, -1
	b	.L74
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
	bhi	.L87
	tst	x3, 31
	bne	.L87
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	bne	.L103
.L87:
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
.L103:
	.cfi_restore_state
	cmp	x26, 0
	ccmp	x2, x26, 4, ne
	ccmp	x5, 0, 4, ne
	ble	.L87
	cmp	x1, 0
	ble	.L87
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
	cbnz	x22, .L102
	cmp	x5, x4
	bne	.L102
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L102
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
.L88:
	movi	v14.2s, #0
	add	x20, x27, x24
	mov	x19, x28
	.p2align 5,,15
.L89:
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
	bne	.L89
	str	s14, [x26, x22, lsl 2]
	add	x22, x22, 1
	add	x24, x24, x23
	add	x21, x20, x23
	cmp	x25, x22
	bgt	.L88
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
.L102:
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
	b	.L87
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
	bhi	.L107
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L107
	cmp	x4, 0
	ccmp	x2, x4, 4, ne
	beq	.L107
	cmp	x5, 0
	ble	.L107
	cmp	x1, 0
	ble	.L107
	lsl	x12, x3, 2
	udiv	x6, x1, x12
	msub	x1, x6, x12, x1
	cbnz	x1, .L107
	cmp	x5, x6
	bne	.L107
	lsr	x10, x3, 2
	add	x11, x4, x5, lsl 2
	mov	x7, x4
	mov	x6, 0
	lsl	x5, x10, 4
	lsl	x10, x10, 2
	.p2align 5,,15
.L108:
	cmp	x13, 2
	bls	.L116
.L113:
	movi	v30.2s, #0
	add	x4, x0, x6
	mov	x1, 0
	.p2align 5,,15
.L111:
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
	bne	.L111
	cmp	x3, x10
	beq	.L109
	mov	x1, x10
.L115:
	add	x9, x0, x1, lsl 2
	lsl	x4, x1, 2
	add	x8, x1, 1
	ldr	s31, [x2, x4]
	ldr	s29, [x9, x6]
	fmul	s31, s31, s29
	fadd	s31, s31, s30
	cmp	x3, x8
	ble	.L110
	add	x8, x4, 4
	add	x1, x1, 2
	add	x9, x0, x8
	ldr	s30, [x2, x8]
	ldr	s29, [x9, x6]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L110
	add	x4, x4, 8
	add	x1, x0, x6
	ldr	s30, [x2, x4]
	ldr	s29, [x1, x4]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
.L110:
	add	x6, x6, x12
	str	s31, [x7], 4
	cmp	x7, x11
	bne	.L108
	mov	w0, 0
.L127:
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
.L107:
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
.L109:
	.cfi_restore_state
	add	x6, x6, x12
	str	s30, [x7], 4
	cmp	x7, x11
	bne	.L113
	mov	w0, 0
	b	.L127
	.p2align 2,,3
.L116:
	movi	v30.2s, #0
	mov	x1, 0
	b	.L115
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
	.global	mt_q8_matvec
	.type	mt_q8_matvec, %function
mt_q8_matvec:
.LFB3906:
	.cfi_startproc
	stp	x29, x30, [sp, -128]!
	.cfi_def_cfa_offset 128
	.cfi_offset 29, -128
	.cfi_offset 30, -120
	sub	x6, x3, #1
	mov	x29, sp
	stp	x25, x26, [sp, 64]
	.cfi_offset 25, -64
	.cfi_offset 26, -56
	mov	x25, x4
	mov	x4, 8680820740569200760
	movk	x4, 0x787e, lsl 0
	cmp	x6, x4
	bhi	.L131
	tst	x3, 31
	bne	.L131
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	bne	.L147
.L131:
	ldp	x25, x26, [sp, 64]
	mov	w0, -1
	ldp	x29, x30, [sp], 128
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
.L147:
	.cfi_restore_state
	cmp	x25, 0
	ccmp	x2, x25, 4, ne
	ccmp	x5, 0, 4, ne
	ble	.L131
	cmp	x1, 0
	ble	.L131
	asr	x4, x3, 5
	stp	x23, x24, [sp, 48]
	.cfi_offset 24, -72
	.cfi_offset 23, -80
	add	x4, x4, x4, lsl 4
	stp	x21, x22, [sp, 32]
	.cfi_offset 22, -88
	.cfi_offset 21, -96
	lsl	x24, x4, 1
	udiv	x4, x1, x24
	msub	x22, x4, x24, x1
	cbnz	x22, .L146
	cmp	x5, x4
	bne	.L146
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L146
	mov	x26, x5
	add	x21, x0, x24
	stp	x27, x28, [sp, 80]
	.cfi_offset 28, -40
	.cfi_offset 27, -48
	mov	x27, x2
	mov	x28, x0
	mov	x23, 0
	stp	x19, x20, [sp, 16]
	.cfi_offset 20, -104
	.cfi_offset 19, -112
	.p2align 5,,15
.L132:
	add	x20, x28, x23
	movi	v20.4s, 0
	mov	x19, x27
	mov	v21.16b, v20.16b
	.p2align 5,,15
.L133:
	ldrh	w0, [x20]
	add	x20, x20, 34
	stp	q20, q21, [sp, 96]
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
	ldp	q20, q21, [sp, 96]
	fmla	v30.4s, v23.4s, v18.4s
	fmla	v28.4s, v31.4s, v19.4s
	fadd	v29.4s, v29.4s, v27.4s
	fadd	v31.4s, v30.4s, v28.4s
	fmla	v21.4s, v29.4s, v0.s[0]
	fmla	v20.4s, v31.4s, v0.s[0]
	cmp	x21, x20
	bne	.L133
	fadd	v21.4s, v21.4s, v20.4s
	add	x23, x23, x24
	add	x21, x21, x24
	faddp	v21.4s, v21.4s, v21.4s
	faddp	v21.4s, v21.4s, v21.4s
	str	s21, [x25, x22, lsl 2]
	add	x22, x22, 1
	cmp	x26, x22
	bgt	.L132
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
	ldp	x29, x30, [sp], 128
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
.L146:
	.cfi_def_cfa_offset 128
	.cfi_offset 21, -96
	.cfi_offset 22, -88
	.cfi_offset 23, -80
	.cfi_offset 24, -72
	.cfi_offset 25, -64
	.cfi_offset 26, -56
	.cfi_offset 29, -128
	.cfi_offset 30, -120
	ldp	x21, x22, [sp, 32]
	.cfi_restore 22
	.cfi_restore 21
	ldp	x23, x24, [sp, 48]
	.cfi_restore 24
	.cfi_restore 23
	b	.L131
	.cfi_endproc
.LFE3906:
	.size	mt_q8_matvec, .-mt_q8_matvec
	.align	2
	.p2align 5,,15
	.global	mt_q8_matvec_scale
	.type	mt_q8_matvec_scale, %function
mt_q8_matvec_scale:
.LFB3910:
	.cfi_startproc
	stp	x29, x30, [sp, -16]!
	.cfi_def_cfa_offset 16
	.cfi_offset 29, -16
	.cfi_offset 30, -8
	mov	x11, x1
	mov	x10, x5
	mov	x29, sp
	mov	x1, x2
	mov	x2, x3
	mov	x3, x4
	cmp	w0, 2
	beq	.L149
	bgt	.L150
	cbz	w0, .L151
	cmp	w0, 1
	bne	.L153
	mov	x0, 8680820740569200760
	sub	x4, x4, #1
	movk	x0, 0x787e, lsl 0
	cmp	x4, x0
	bhi	.L153
	tst	x3, 31
	bne	.L153
	cmp	x11, 0
	ccmp	x2, 0, 4, ne
	beq	.L153
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	bgt	.L199
.L153:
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
	mov	x17, 0
	ret
.L150:
	.cfi_restore_state
	cmp	w0, 3
	bne	.L153
	sub	x0, x4, #1
	cmp	x7, 0
	mov	x4, 8680820740569200760
	movk	x4, 0x787e, lsl 0
	ccmp	x0, x4, 2, ne
	bhi	.L153
	tst	x3, 31
	bne	.L153
	cmp	x11, 0
	ccmp	x2, 0, 4, ne
	beq	.L153
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	ble	.L153
	cmp	x1, 0
	ble	.L153
	asr	x4, x3, 5
	add	x9, x4, x4, lsl 4
	lsl	x9, x9, 1
	udiv	x0, x1, x9
	msub	x5, x0, x9, x1
	cbnz	x5, .L153
	cmp	x6, x0
	bne	.L153
	mov	x0, 4611686018427387903
	cmp	x3, x0
	bhi	.L153
	add	x4, x2, x4, lsl 7
	mov	x8, 0
	.p2align 5,,15
.L166:
	movi	v30.4s, 0
	add	x3, x11, x8
	mov	x1, x2
	mov	v29.16b, v30.16b
	.p2align 5,,15
.L167:
	ldr	q7, [x3, 2]
	add	x3, x3, 34
	ldr	q25, [x3, -16]
	sxtl	v20.8h, v7.8b
	ldrh	w0, [x3, -34]
	sxtl2	v7.8h, v7.16b
	sxtl	v2.8h, v25.8b
	sxtl2	v25.8h, v25.16b
	sxtl	v22.4s, v20.4h
	ldr	s28, [x7, x0, lsl 2]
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
	cmp	x1, x4
	bne	.L167
	fadd	v29.4s, v29.4s, v30.4s
	add	x8, x8, x9
	faddp	v29.4s, v29.4s, v29.4s
	faddp	v29.4s, v29.4s, v29.4s
	str	s29, [x10, x5, lsl 2]
	add	x5, x5, 1
	cmp	x6, x5
	bgt	.L166
	mov	w0, 0
.L200:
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
	ret
.L149:
	.cfi_restore_state
	mov	x0, 8680820740569200760
	sub	x4, x4, #1
	movk	x0, 0x787e, lsl 0
	cmp	x4, x0
	bhi	.L153
	tst	x3, 31
	bne	.L153
	cmp	x11, 0
	ccmp	x2, 0, 4, ne
	beq	.L153
	cmp	x5, 0
	ccmp	x2, x5, 4, ne
	ccmp	x6, 0, 4, ne
	ble	.L153
	cmp	x1, 0
	ble	.L153
	asr	x0, x3, 5
	add	x7, x0, x0, lsl 4
	lsl	x7, x7, 1
	udiv	x5, x1, x7
	msub	x4, x5, x7, x1
	cbnz	x4, .L153
	cmp	x6, x5
	bne	.L153
	mov	x1, 4611686018427387903
	cmp	x3, x1
	bhi	.L153
	add	x0, x2, x0, lsl 7
	mov	x5, 0
	.p2align 5,,15
.L164:
	movi	v19.4s, 0
	add	x3, x11, x5
	mov	x1, x2
	mov	v20.16b, v19.16b
	.p2align 5,,15
.L165:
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
	cmp	x1, x0
	bne	.L165
	fadd	v20.4s, v20.4s, v19.4s
	add	x5, x5, x7
	faddp	v20.4s, v20.4s, v20.4s
	faddp	v20.4s, v20.4s, v20.4s
	str	s20, [x10, x4, lsl 2]
	add	x4, x4, 1
	cmp	x6, x4
	bgt	.L164
	mov	w0, 0
	b	.L200
.L151:
	ldp	x29, x30, [sp], 16
	.cfi_remember_state
	.cfi_restore 30
	.cfi_restore 29
	.cfi_def_cfa_offset 0
	mov	x5, x6
	mov	x4, x10
	mov	x0, x11
	b	mt_q8_matvec
.L199:
	.cfi_restore_state
	cmp	x1, 0
	ble	.L153
	asr	x5, x3, 5
	add	x15, x5, x5, lsl 4
	lsl	x15, x15, 1
	udiv	x0, x1, x15
	msub	x12, x0, x15, x1
	cbnz	x12, .L153
	cmp	x6, x0
	bne	.L153
	mov	x0, 4611686018427387903
	cmp	x3, x0
	bhi	.L153
	add	x5, x2, x5, lsl 7
	mov	x14, 0
	mov	w13, 112
	mov	w16, 512
	.p2align 5,,15
.L157:
	movi	v19.4s, 0
	add	x8, x11, x14
	mov	x1, x2
	mov	v20.16b, v19.16b
	b	.L162
	.p2align 2,,3
.L202:
	lsl	w7, w3, 1
	tbnz	x3, 9, .L168
	tbnz	x3, 8, .L159
	lsl	w7, w3, 3
	tbnz	x3, 7, .L169
	tbnz	x3, 6, .L159
	lsl	w7, w3, 5
	tbnz	x3, 5, .L170
	tbnz	x3, 4, .L159
	lsl	w7, w3, 7
	tbnz	x3, 3, .L171
	lsl	w0, w3, 8
	tbnz	x3, 2, .L159
	tst	x4, 2
	csel	w7, w0, w16, ne
.L159:
	lsl	w3, w3, 22
	ubfiz	w7, w7, 14, 9
	clz	w3, w3
	sub	w3, w13, w3
	orr	w7, w7, w3, lsl 23
.L160:
	ldr	q30, [x8, 2]
	lsl	w4, w4, 16
	ldr	q31, [x8, 18]
	and	w4, w4, -2147483648
	sxtl	v27.8h, v30.8b
	orr	w0, w4, w7
	ldp	q3, q4, [x1]
	fmov	s29, w0
	sxtl	v28.8h, v31.8b
	add	x8, x8, 34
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
	cmp	x1, x5
	beq	.L201
.L162:
	ldrh	w4, [x8]
	ands	w3, w4, 1023
	ubfx	x0, x4, 10, 5
	cset	w9, ne
	cmp	w0, 0
	ccmp	w9, 0, 4, eq
	bne	.L202
	mov	w7, 0
	cbz	w0, .L160
	lsl	w3, w3, 13
	add	w7, w0, 112
	orr	w9, w3, w9, lsl 22
	cmp	w0, 31
	orr	w9, w9, 2139095040
	orr	w7, w3, w7, lsl 23
	csel	w7, w7, w9, ne
	b	.L160
	.p2align 2,,3
.L201:
	fadd	v20.4s, v20.4s, v19.4s
	add	x14, x14, x15
	faddp	v20.4s, v20.4s, v20.4s
	faddp	v20.4s, v20.4s, v20.4s
	str	s20, [x10, x12, lsl 2]
	add	x12, x12, 1
	cmp	x6, x12
	bgt	.L157
	mov	w0, 0
	b	.L200
	.p2align 2,,3
.L168:
	mov	w7, w3
	b	.L159
	.p2align 2,,3
.L169:
	lsl	w7, w3, 2
	b	.L159
.L170:
	lsl	w7, w3, 4
	b	.L159
.L171:
	lsl	w7, w3, 6
	b	.L159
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
	bhi	.L204
	cmp	x0, 0
	ccmp	x2, 0, 4, ne
	beq	.L204
	cmp	x4, 0
	ccmp	x2, x4, 4, ne
	beq	.L204
	cmp	x5, 0
	ble	.L204
	cmp	x1, 0
	ble	.L204
	lsl	x10, x3, 2
	udiv	x6, x1, x10
	msub	x1, x6, x10, x1
	cbnz	x1, .L204
	cmp	x5, x6
	bne	.L204
	lsr	x8, x3, 3
	add	x9, x4, x5, lsl 2
	mov	x7, x4
	mov	x5, x0
	lsl	x12, x8, 5
	sub	x11, x3, #8
	lsl	x8, x8, 3
	.p2align 5,,15
.L211:
	tbnz	x11, #63, .L213
	mov	x6, x8
.L209:
	movi	v31.4s, 0
	mov	x1, x2
	add	x4, x12, x5
	mov	x0, x5
	mov	v30.16b, v31.16b
	.p2align 5,,15
.L206:
	ldp	q29, q27, [x1], 32
	ldp	q28, q26, [x0], 32
	fmla	v31.4s, v27.4s, v26.4s
	fmla	v30.4s, v28.4s, v29.4s
	cmp	x4, x0
	bne	.L206
	fadd	v31.4s, v31.4s, v30.4s
	faddp	v31.4s, v31.4s, v31.4s
	faddp	v31.4s, v31.4s, v31.4s
	fmov	s30, s31
	cmp	x3, x8
	ble	.L223
.L205:
	lsl	x0, x6, 2
	add	x1, x6, 1
	ldr	s31, [x2, x0]
	ldr	s29, [x5, x0]
	fmul	s31, s31, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L210
	add	x1, x0, 4
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 2
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L210
	add	x1, x0, 8
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 3
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L210
	add	x1, x0, 12
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 4
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x1
	ble	.L210
	add	x1, x0, 16
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	add	x1, x6, 5
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x1, x3
	bge	.L210
	add	x1, x0, 20
	add	x6, x6, 6
	ldr	s30, [x2, x1]
	ldr	s29, [x5, x1]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
	cmp	x3, x6
	ble	.L210
	add	x0, x0, 24
	ldr	s30, [x2, x0]
	ldr	s29, [x5, x0]
	fmul	s30, s30, s29
	fadd	s31, s31, s30
.L210:
	add	x5, x5, x10
	str	s31, [x7], 4
	cmp	x9, x7
	bne	.L211
.L212:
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
.L204:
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
.L223:
	.cfi_restore_state
	str	s31, [x7], 4
	cmp	x9, x7
	beq	.L212
	add	x5, x5, x10
	b	.L209
	.p2align 2,,3
.L213:
	movi	v30.2s, #0
	mov	x6, 0
	b	.L205
	.cfi_endproc
.LFE3911:
	.size	mt_f32_matvec, .-mt_f32_matvec
	.ident	"GCC: (GNU) 16.2.0"
	.section	.note.GNU-stack,"",@progbits

	.aeabi_subsection aeabi_feature_and_bits, optional, ULEB128
	.aeabi_attribute Tag_Feature_BTI, 0
	.aeabi_attribute Tag_Feature_PAC, 0
	.aeabi_attribute Tag_Feature_GCS, 0
