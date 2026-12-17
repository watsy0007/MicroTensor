
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

00000000000002b0 <mt_dual_opt1_impl>:
 2b0:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 2b4:	910003fd 	mov	x29, sp
 2b8:	f10000ff 	cmp	x7, #0x0
 2bc:	540000ed 	b.le	2d8 <mt_dual_opt1_impl+0x28>
 2c0:	8b0708cc 	add	x12, x6, x7, lsl #2
 2c4:	f1007c3f 	cmp	x1, #0x1f
 2c8:	5400028c 	b.gt	318 <mt_dual_opt1_impl+0x68>
 2cc:	b80044df 	str	wzr, [x6], #4
 2d0:	eb06019f 	cmp	x12, x6
 2d4:	54ffff81 	b.ne	2c4 <mt_dual_opt1_impl+0x14>  // b.any
 2d8:	52800000 	mov	w0, #0x0                   	// #0
 2dc:	a8c17bfd 	ldp	x29, x30, [sp], #16
 2e0:	d2800001 	mov	x1, #0x0                   	// #0
 2e4:	d2800002 	mov	x2, #0x0                   	// #0
 2e8:	d2800003 	mov	x3, #0x0                   	// #0
 2ec:	d2800004 	mov	x4, #0x0                   	// #0
 2f0:	d2800005 	mov	x5, #0x0                   	// #0
 2f4:	d2800006 	mov	x6, #0x0                   	// #0
 2f8:	d2800007 	mov	x7, #0x0                   	// #0
 2fc:	d2800008 	mov	x8, #0x0                   	// #0
 300:	d2800009 	mov	x9, #0x0                   	// #0
 304:	d280000a 	mov	x10, #0x0                   	// #0
 308:	d280000b 	mov	x11, #0x0                   	// #0
 30c:	d280000c 	mov	x12, #0x0                   	// #0
 310:	d280000d 	mov	x13, #0x0                   	// #0
 314:	d65f03c0 	ret
 318:	d345fc29 	lsr	x9, x1, #5
 31c:	0f000414 	movi	v20.2s, #0x0
 320:	9100404b 	add	x11, x2, #0x10
 324:	9100408a 	add	x10, x4, #0x10
 328:	8b09112d 	add	x13, x9, x9, lsl #4
 32c:	4f000418 	movi	v24.4s, #0x0
 330:	aa0003e8 	mov	x8, x0
 334:	d2800001 	mov	x1, #0x0                   	// #0
 338:	d2800007 	mov	x7, #0x0                   	// #0
 33c:	4eb81f1b 	mov	v27.16b, v24.16b
 340:	4f00041d 	movi	v29.4s, #0x0
 344:	bc67787c 	ldr	s28, [x3, x7, lsl #2]
 348:	3cc02119 	ldur	q25, [x8, #2]
 34c:	3cc1211a 	ldur	q26, [x8, #18]
 350:	7c42251f 	ldr	h31, [x8], #34
 354:	3ce1685e 	ldr	q30, [x2, x1]
 358:	4e9e973d 	sdot	v29.4s, v25.16b, v30.16b
 35c:	3ce1697e 	ldr	q30, [x11, x1]
 360:	4e9e975d 	sdot	v29.4s, v26.16b, v30.16b
 364:	1ee243ff 	fcvt	s31, h31
 368:	4f00041e 	movi	v30.4s, #0x0
 36c:	bc6778b6 	ldr	s22, [x5, x7, lsl #2]
 370:	3ce16895 	ldr	q21, [x4, x1]
 374:	910004e7 	add	x7, x7, #0x1
 378:	4e21dbbd 	scvtf	v29.4s, v29.4s
 37c:	1e3c0bfc 	fmul	s28, s31, s28
 380:	4e95973e 	sdot	v30.4s, v25.16b, v21.16b
 384:	3ce16959 	ldr	q25, [x10, x1]
 388:	4e99975e 	sdot	v30.4s, v26.16b, v25.16b
 38c:	1e360bff 	fmul	s31, s31, s22
 390:	4e21dbde 	scvtf	v30.4s, v30.4s
 394:	91008021 	add	x1, x1, #0x20
 398:	4f9c13b8 	fmla	v24.4s, v29.4s, v28.s[0]
 39c:	4f9f13db 	fmla	v27.4s, v30.4s, v31.s[0]
 3a0:	eb0900ff 	cmp	x7, x9
 3a4:	54fffceb 	b.lt	340 <mt_dual_opt1_impl+0x90>  // b.tstop
 3a8:	4e38d77b 	fadd	v27.4s, v27.4s, v24.4s
 3ac:	8b0d0400 	add	x0, x0, x13, lsl #1
 3b0:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
 3b4:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
 3b8:	1e3b2a9b 	fadd	s27, s20, s27
 3bc:	bc0044db 	str	s27, [x6], #4
 3c0:	eb0c00df 	cmp	x6, x12
 3c4:	54fffb41 	b.ne	32c <mt_dual_opt1_impl+0x7c>  // b.any
 3c8:	52800000 	mov	w0, #0x0                   	// #0
 3cc:	a8c17bfd 	ldp	x29, x30, [sp], #16
 3d0:	d2800001 	mov	x1, #0x0                   	// #0
 3d4:	d2800002 	mov	x2, #0x0                   	// #0
 3d8:	d2800003 	mov	x3, #0x0                   	// #0
 3dc:	d2800004 	mov	x4, #0x0                   	// #0
 3e0:	d2800005 	mov	x5, #0x0                   	// #0
 3e4:	d2800006 	mov	x6, #0x0                   	// #0
 3e8:	d2800007 	mov	x7, #0x0                   	// #0
 3ec:	d2800008 	mov	x8, #0x0                   	// #0
 3f0:	d2800009 	mov	x9, #0x0                   	// #0
 3f4:	d280000a 	mov	x10, #0x0                   	// #0
 3f8:	d280000b 	mov	x11, #0x0                   	// #0
 3fc:	d280000c 	mov	x12, #0x0                   	// #0
 400:	d280000d 	mov	x13, #0x0                   	// #0
 404:	d65f03c0 	ret
