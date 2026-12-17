
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

0000000000000150 <mt_outlier_sdot_impl>:
 150:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 154:	910003fd 	mov	x29, sp
 158:	f10000ff 	cmp	x7, #0x0
 15c:	540000ed 	b.le	178 <mt_outlier_sdot_impl+0x28>
 160:	8b0708cc 	add	x12, x6, x7, lsl #2
 164:	f1007c3f 	cmp	x1, #0x1f
 168:	5400028c 	b.gt	1b8 <mt_outlier_sdot_impl+0x68>
 16c:	b80044df 	str	wzr, [x6], #4
 170:	eb06019f 	cmp	x12, x6
 174:	54ffff81 	b.ne	164 <mt_outlier_sdot_impl+0x14>  // b.any
 178:	52800000 	mov	w0, #0x0                   	// #0
 17c:	a8c17bfd 	ldp	x29, x30, [sp], #16
 180:	d2800001 	mov	x1, #0x0                   	// #0
 184:	d2800002 	mov	x2, #0x0                   	// #0
 188:	d2800003 	mov	x3, #0x0                   	// #0
 18c:	d2800004 	mov	x4, #0x0                   	// #0
 190:	d2800005 	mov	x5, #0x0                   	// #0
 194:	d2800006 	mov	x6, #0x0                   	// #0
 198:	d2800007 	mov	x7, #0x0                   	// #0
 19c:	d2800008 	mov	x8, #0x0                   	// #0
 1a0:	d2800009 	mov	x9, #0x0                   	// #0
 1a4:	d280000a 	mov	x10, #0x0                   	// #0
 1a8:	d280000b 	mov	x11, #0x0                   	// #0
 1ac:	d280000c 	mov	x12, #0x0                   	// #0
 1b0:	d280000d 	mov	x13, #0x0                   	// #0
 1b4:	d65f03c0 	ret
 1b8:	d345fc2b 	lsr	x11, x1, #5
 1bc:	8b0b116d 	add	x13, x11, x11, lsl #4
 1c0:	0f000418 	movi	v24.2s, #0x0
 1c4:	aa0203e9 	mov	x9, x2
 1c8:	4f00041c 	movi	v28.4s, #0x0
 1cc:	aa0003e1 	mov	x1, x0
 1d0:	d2800007 	mov	x7, #0x0                   	// #0
 1d4:	d503201f 	nop
 1d8:	d503201f 	nop
 1dc:	d503201f 	nop
 1e0:	4f00041f 	movi	v31.4s, #0x0
 1e4:	7d40003e 	ldr	h30, [x1]
 1e8:	bc67787d 	ldr	s29, [x3, x7, lsl #2]
 1ec:	3cc0203b 	ldur	q27, [x1, #2]
 1f0:	1ee243de 	fcvt	s30, h30
 1f4:	acc16939 	ldp	q25, q26, [x9], #32
 1f8:	4e99977f 	sdot	v31.4s, v27.16b, v25.16b
 1fc:	3cc1203b 	ldur	q27, [x1, #18]
 200:	4e9a977f 	sdot	v31.4s, v27.16b, v26.16b
 204:	1e3d0bdd 	fmul	s29, s30, s29
 208:	4e21dbff 	scvtf	v31.4s, v31.4s
 20c:	38676888 	ldrb	w8, [x4, x7]
 210:	1100090a 	add	w10, w8, #0x2
 214:	4f9d13fc 	fmla	v28.4s, v31.4s, v29.s[0]
 218:	7103fd1f 	cmp	w8, #0xff
 21c:	54000140 	b.eq	244 <mt_outlier_sdot_impl+0xf4>  // b.none
 220:	386ac82a 	ldrb	w10, [x1, w10, sxtw]
 224:	bc6778bf 	ldr	s31, [x5, x7, lsl #2]
 228:	51040148 	sub	w8, w10, #0x100
 22c:	f279015f 	tst	x10, #0x80
 230:	1a8a1108 	csel	w8, w8, w10, ne	// ne = any
 234:	1e3f0bde 	fmul	s30, s30, s31
 238:	1e22011f 	scvtf	s31, w8
 23c:	1e3e0bff 	fmul	s31, s31, s30
 240:	1e3f2b18 	fadd	s24, s24, s31
 244:	910004e7 	add	x7, x7, #0x1
 248:	91008821 	add	x1, x1, #0x22
 24c:	eb0b00ff 	cmp	x7, x11
 250:	54fffc8b 	b.lt	1e0 <mt_outlier_sdot_impl+0x90>  // b.tstop
 254:	6e3cd79c 	faddp	v28.4s, v28.4s, v28.4s
 258:	8b0d0400 	add	x0, x0, x13, lsl #1
 25c:	6e3cd79c 	faddp	v28.4s, v28.4s, v28.4s
 260:	1e3c2b18 	fadd	s24, s24, s28
 264:	bc0044d8 	str	s24, [x6], #4
 268:	eb0c00df 	cmp	x6, x12
 26c:	54fffaa1 	b.ne	1c0 <mt_outlier_sdot_impl+0x70>  // b.any
 270:	52800000 	mov	w0, #0x0                   	// #0
 274:	a8c17bfd 	ldp	x29, x30, [sp], #16
 278:	d2800001 	mov	x1, #0x0                   	// #0
 27c:	d2800002 	mov	x2, #0x0                   	// #0
 280:	d2800003 	mov	x3, #0x0                   	// #0
 284:	d2800004 	mov	x4, #0x0                   	// #0
 288:	d2800005 	mov	x5, #0x0                   	// #0
 28c:	d2800006 	mov	x6, #0x0                   	// #0
 290:	d2800007 	mov	x7, #0x0                   	// #0
 294:	d2800008 	mov	x8, #0x0                   	// #0
 298:	d2800009 	mov	x9, #0x0                   	// #0
 29c:	d280000a 	mov	x10, #0x0                   	// #0
 2a0:	d280000b 	mov	x11, #0x0                   	// #0
 2a4:	d280000c 	mov	x12, #0x0                   	// #0
 2a8:	d280000d 	mov	x13, #0x0                   	// #0
 2ac:	d65f03c0 	ret
