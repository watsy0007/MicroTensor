
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

0000000000000a60 <mt_outlier_branchless_impl>:
 a60:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 a64:	910003fd 	mov	x29, sp
 a68:	f10000ff 	cmp	x7, #0x0
 a6c:	540000ed 	b.le	a88 <mt_outlier_branchless_impl+0x28>
 a70:	8b0708cb 	add	x11, x6, x7, lsl #2
 a74:	f1007c3f 	cmp	x1, #0x1f
 a78:	5400026c 	b.gt	ac4 <mt_outlier_branchless_impl+0x64>
 a7c:	b80044df 	str	wzr, [x6], #4
 a80:	eb06017f 	cmp	x11, x6
 a84:	54ffff81 	b.ne	a74 <mt_outlier_branchless_impl+0x14>  // b.any
 a88:	52800000 	mov	w0, #0x0                   	// #0
 a8c:	a8c17bfd 	ldp	x29, x30, [sp], #16
 a90:	d2800001 	mov	x1, #0x0                   	// #0
 a94:	d2800002 	mov	x2, #0x0                   	// #0
 a98:	d2800003 	mov	x3, #0x0                   	// #0
 a9c:	d2800004 	mov	x4, #0x0                   	// #0
 aa0:	d2800005 	mov	x5, #0x0                   	// #0
 aa4:	d2800006 	mov	x6, #0x0                   	// #0
 aa8:	d2800007 	mov	x7, #0x0                   	// #0
 aac:	d2800008 	mov	x8, #0x0                   	// #0
 ab0:	d2800009 	mov	x9, #0x0                   	// #0
 ab4:	d280000a 	mov	x10, #0x0                   	// #0
 ab8:	d280000b 	mov	x11, #0x0                   	// #0
 abc:	d280000c 	mov	x12, #0x0                   	// #0
 ac0:	d65f03c0 	ret
 ac4:	d345fc2a 	lsr	x10, x1, #5
 ac8:	8b0a114c 	add	x12, x10, x10, lsl #4
 acc:	0f00041a 	movi	v26.2s, #0x0
 ad0:	aa0203e9 	mov	x9, x2
 ad4:	4f00041b 	movi	v27.4s, #0x0
 ad8:	aa0003e1 	mov	x1, x0
 adc:	d2800007 	mov	x7, #0x0                   	// #0
 ae0:	38676888 	ldrb	w8, [x4, x7]
 ae4:	7d40003f 	ldr	h31, [x1]
 ae8:	92401108 	and	x8, x8, #0x1f
 aec:	bc67787d 	ldr	s29, [x3, x7, lsl #2]
 af0:	91000908 	add	x8, x8, #0x2
 af4:	bc6778bc 	ldr	s28, [x5, x7, lsl #2]
 af8:	1ee243ff 	fcvt	s31, h31
 afc:	910004e7 	add	x7, x7, #0x1
 b00:	4f00041e 	movi	v30.4s, #0x0
 b04:	38e86828 	ldrsb	w8, [x1, x8]
 b08:	91008821 	add	x1, x1, #0x22
 b0c:	3cde0039 	ldur	q25, [x1, #-32]
 b10:	1e3c0bfc 	fmul	s28, s31, s28
 b14:	1e3d0bff 	fmul	s31, s31, s29
 b18:	1e22011d 	scvtf	s29, w8
 b1c:	acc16137 	ldp	q23, q24, [x9], #32
 b20:	4e97973e 	sdot	v30.4s, v25.16b, v23.16b
 b24:	3cdf0039 	ldur	q25, [x1, #-16]
 b28:	4e98973e 	sdot	v30.4s, v25.16b, v24.16b
 b2c:	1e3c0bbd 	fmul	s29, s29, s28
 b30:	4e21dbde 	scvtf	v30.4s, v30.4s
 b34:	1e3d2b5a 	fadd	s26, s26, s29
 b38:	4f9f13db 	fmla	v27.4s, v30.4s, v31.s[0]
 b3c:	eb0a00ff 	cmp	x7, x10
 b40:	54fffd0b 	b.lt	ae0 <mt_outlier_branchless_impl+0x80>  // b.tstop
 b44:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
 b48:	8b0c0400 	add	x0, x0, x12, lsl #1
 b4c:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
 b50:	1e3b2b5a 	fadd	s26, s26, s27
 b54:	bc0044da 	str	s26, [x6], #4
 b58:	eb0b00df 	cmp	x6, x11
 b5c:	54fffb81 	b.ne	acc <mt_outlier_branchless_impl+0x6c>  // b.any
 b60:	52800000 	mov	w0, #0x0                   	// #0
 b64:	a8c17bfd 	ldp	x29, x30, [sp], #16
 b68:	d2800001 	mov	x1, #0x0                   	// #0
 b6c:	d2800002 	mov	x2, #0x0                   	// #0
 b70:	d2800003 	mov	x3, #0x0                   	// #0
 b74:	d2800004 	mov	x4, #0x0                   	// #0
 b78:	d2800005 	mov	x5, #0x0                   	// #0
 b7c:	d2800006 	mov	x6, #0x0                   	// #0
 b80:	d2800007 	mov	x7, #0x0                   	// #0
 b84:	d2800008 	mov	x8, #0x0                   	// #0
 b88:	d2800009 	mov	x9, #0x0                   	// #0
 b8c:	d280000a 	mov	x10, #0x0                   	// #0
 b90:	d280000b 	mov	x11, #0x0                   	// #0
 b94:	d280000c 	mov	x12, #0x0                   	// #0
 b98:	d65f03c0 	ret
