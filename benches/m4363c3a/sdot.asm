
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

0000000000000000 <mt_dual_sdot_impl>:
   0:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
   4:	910003fd 	mov	x29, sp
   8:	f10000ff 	cmp	x7, #0x0
   c:	540000ed 	b.le	28 <mt_dual_sdot_impl+0x28>
  10:	8b0708cc 	add	x12, x6, x7, lsl #2
  14:	f1007c3f 	cmp	x1, #0x1f
  18:	5400028c 	b.gt	68 <mt_dual_sdot_impl+0x68>
  1c:	b80044df 	str	wzr, [x6], #4
  20:	eb06019f 	cmp	x12, x6
  24:	54ffff81 	b.ne	14 <mt_dual_sdot_impl+0x14>  // b.any
  28:	52800000 	mov	w0, #0x0                   	// #0
  2c:	a8c17bfd 	ldp	x29, x30, [sp], #16
  30:	d2800001 	mov	x1, #0x0                   	// #0
  34:	d2800002 	mov	x2, #0x0                   	// #0
  38:	d2800003 	mov	x3, #0x0                   	// #0
  3c:	d2800004 	mov	x4, #0x0                   	// #0
  40:	d2800005 	mov	x5, #0x0                   	// #0
  44:	d2800006 	mov	x6, #0x0                   	// #0
  48:	d2800007 	mov	x7, #0x0                   	// #0
  4c:	d2800008 	mov	x8, #0x0                   	// #0
  50:	d2800009 	mov	x9, #0x0                   	// #0
  54:	d280000a 	mov	x10, #0x0                   	// #0
  58:	d280000b 	mov	x11, #0x0                   	// #0
  5c:	d280000c 	mov	x12, #0x0                   	// #0
  60:	d280000d 	mov	x13, #0x0                   	// #0
  64:	d65f03c0 	ret
  68:	d345fc29 	lsr	x9, x1, #5
  6c:	9100404b 	add	x11, x2, #0x10
  70:	9100408a 	add	x10, x4, #0x10
  74:	8b09112d 	add	x13, x9, x9, lsl #4
  78:	d503201f 	nop
  7c:	d503201f 	nop
  80:	4f00041c 	movi	v28.4s, #0x0
  84:	aa0003e8 	mov	x8, x0
  88:	d2800001 	mov	x1, #0x0                   	// #0
  8c:	d2800007 	mov	x7, #0x0                   	// #0
  90:	3cc02119 	ldur	q25, [x8, #2]
  94:	3cc1211a 	ldur	q26, [x8, #18]
  98:	4f00041d 	movi	v29.4s, #0x0
  9c:	7c42251f 	ldr	h31, [x8], #34
  a0:	3ce1685e 	ldr	q30, [x2, x1]
  a4:	1ee243ff 	fcvt	s31, h31
  a8:	bc67787b 	ldr	s27, [x3, x7, lsl #2]
  ac:	4e9e973d 	sdot	v29.4s, v25.16b, v30.16b
  b0:	bc6778be 	ldr	s30, [x5, x7, lsl #2]
  b4:	910004e7 	add	x7, x7, #0x1
  b8:	3ce16977 	ldr	q23, [x11, x1]
  bc:	4e97975d 	sdot	v29.4s, v26.16b, v23.16b
  c0:	4e21dbbd 	scvtf	v29.4s, v29.4s
  c4:	1e3b0bfb 	fmul	s27, s31, s27
  c8:	1e3e0bff 	fmul	s31, s31, s30
  cc:	4f00041e 	movi	v30.4s, #0x0
  d0:	3ce16897 	ldr	q23, [x4, x1]
  d4:	4f9b13bc 	fmla	v28.4s, v29.4s, v27.s[0]
  d8:	4e97973e 	sdot	v30.4s, v25.16b, v23.16b
  dc:	3ce16959 	ldr	q25, [x10, x1]
  e0:	4e99975e 	sdot	v30.4s, v26.16b, v25.16b
  e4:	91008021 	add	x1, x1, #0x20
  e8:	4e21dbde 	scvtf	v30.4s, v30.4s
  ec:	4f9f13dc 	fmla	v28.4s, v30.4s, v31.s[0]
  f0:	eb0900ff 	cmp	x7, x9
  f4:	54fffceb 	b.lt	90 <mt_dual_sdot_impl+0x90>  // b.tstop
  f8:	6e3cd79c 	faddp	v28.4s, v28.4s, v28.4s
  fc:	8b0d0400 	add	x0, x0, x13, lsl #1
 100:	6e3cd79c 	faddp	v28.4s, v28.4s, v28.4s
 104:	bc0044dc 	str	s28, [x6], #4
 108:	eb0c00df 	cmp	x6, x12
 10c:	54fffba1 	b.ne	80 <mt_dual_sdot_impl+0x80>  // b.any
 110:	52800000 	mov	w0, #0x0                   	// #0
 114:	a8c17bfd 	ldp	x29, x30, [sp], #16
 118:	d2800001 	mov	x1, #0x0                   	// #0
 11c:	d2800002 	mov	x2, #0x0                   	// #0
 120:	d2800003 	mov	x3, #0x0                   	// #0
 124:	d2800004 	mov	x4, #0x0                   	// #0
 128:	d2800005 	mov	x5, #0x0                   	// #0
 12c:	d2800006 	mov	x6, #0x0                   	// #0
 130:	d2800007 	mov	x7, #0x0                   	// #0
 134:	d2800008 	mov	x8, #0x0                   	// #0
 138:	d2800009 	mov	x9, #0x0                   	// #0
 13c:	d280000a 	mov	x10, #0x0                   	// #0
 140:	d280000b 	mov	x11, #0x0                   	// #0
 144:	d280000c 	mov	x12, #0x0                   	// #0
 148:	d280000d 	mov	x13, #0x0                   	// #0
 14c:	d65f03c0 	ret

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

0000000000000408 <mt_dual_opt2_impl>:
 408:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 40c:	910003fd 	mov	x29, sp
 410:	f10000ff 	cmp	x7, #0x0
 414:	54000d6d 	b.le	5c0 <mt_dual_opt2_impl+0x1b8>
 418:	f100003f 	cmp	x1, #0x0
 41c:	91007c2c 	add	x12, x1, #0x1f
 420:	9a81b18c 	csel	x12, x12, x1, lt	// lt = tstop
 424:	d1002070 	sub	x16, x3, #0x8
 428:	4f000407 	movi	v7.4s, #0x0
 42c:	d10020af 	sub	x15, x5, #0x8
 430:	9345fd8c 	asr	x12, x12, #5
 434:	d100106e 	sub	x14, x3, #0x4
 438:	d10010ad 	sub	x13, x5, #0x4
 43c:	d2800011 	mov	x17, #0x0                   	// #0
 440:	d341fd92 	lsr	x18, x12, #1
 444:	8b121252 	add	x18, x18, x18, lsl #4
 448:	4f000414 	movi	v20.4s, #0x0
 44c:	f100fc3f 	cmp	x1, #0x3f
 450:	54000e2d 	b.le	614 <mt_dual_opt2_impl+0x20c>
 454:	4eb41e93 	mov	v19.16b, v20.16b
 458:	aa0203eb 	mov	x11, x2
 45c:	4eb41e92 	mov	v18.16b, v20.16b
 460:	aa0403ea 	mov	x10, x4
 464:	4eb41e96 	mov	v22.16b, v20.16b
 468:	aa0003e8 	mov	x8, x0
 46c:	d2800049 	mov	x9, #0x2                   	// #2
 470:	4f00041b 	movi	v27.4s, #0x0
 474:	7d40011e 	ldr	h30, [x8]
 478:	ad40457c 	ldp	q28, q17, [x11]
 47c:	91011108 	add	x8, x8, #0x44
 480:	3cdbe11d 	ldur	q29, [x8, #-66]
 484:	4e9c97bb 	sdot	v27.4s, v29.16b, v28.16b
 488:	1ee243de 	fcvt	s30, h30
 48c:	4f00041c 	movi	v28.4s, #0x0
 490:	7c5de11f 	ldur	h31, [x8, #-34]
 494:	bc697a17 	ldr	s23, [x16, x9, lsl #2]
 498:	bc6979fa 	ldr	s26, [x15, x9, lsl #2]
 49c:	1ee243ff 	fcvt	s31, h31
 4a0:	bc6979b0 	ldr	s16, [x13, x9, lsl #2]
 4a4:	bc6979d8 	ldr	s24, [x14, x9, lsl #2]
 4a8:	1e370bd7 	fmul	s23, s30, s23
 4ac:	ad405546 	ldp	q6, q21, [x10]
 4b0:	4e8697bc 	sdot	v28.4s, v29.16b, v6.16b
 4b4:	1e3a0bda 	fmul	s26, s30, s26
 4b8:	4f00041d 	movi	v29.4s, #0x0
 4bc:	1e380bf8 	fmul	s24, s31, s24
 4c0:	3cdce11e 	ldur	q30, [x8, #-50]
 4c4:	4e9197db 	sdot	v27.4s, v30.16b, v17.16b
 4c8:	4e9597dc 	sdot	v28.4s, v30.16b, v21.16b
 4cc:	1e300bff 	fmul	s31, s31, s16
 4d0:	ad41417e 	ldp	q30, q16, [x11, #32]
 4d4:	91000929 	add	x9, x9, #0x2
 4d8:	3cde0115 	ldur	q21, [x8, #-32]
 4dc:	4e9e96bd 	sdot	v29.4s, v21.16b, v30.16b
 4e0:	9101016b 	add	x11, x11, #0x40
 4e4:	4f00041e 	movi	v30.4s, #0x0
 4e8:	ad414546 	ldp	q6, q17, [x10, #32]
 4ec:	9101014a 	add	x10, x10, #0x40
 4f0:	4e21db7b 	scvtf	v27.4s, v27.4s
 4f4:	4e8696be 	sdot	v30.4s, v21.16b, v6.16b
 4f8:	3cdf0115 	ldur	q21, [x8, #-16]
 4fc:	4e9096bd 	sdot	v29.4s, v21.16b, v16.16b
 500:	4e9196be 	sdot	v30.4s, v21.16b, v17.16b
 504:	4e21db9c 	scvtf	v28.4s, v28.4s
 508:	4e21dbbd 	scvtf	v29.4s, v29.4s
 50c:	4e21dbde 	scvtf	v30.4s, v30.4s
 510:	4f971376 	fmla	v22.4s, v27.4s, v23.s[0]
 514:	4f9a1393 	fmla	v19.4s, v28.4s, v26.s[0]
 518:	4f9813b2 	fmla	v18.4s, v29.4s, v24.s[0]
 51c:	4f9f13d4 	fmla	v20.4s, v30.4s, v31.s[0]
 520:	eb09019f 	cmp	x12, x9
 524:	54fffa6a 	b.ge	470 <mt_dual_opt2_impl+0x68>  // b.tcont
 528:	8b120800 	add	x0, x0, x18, lsl #2
 52c:	927ff988 	and	x8, x12, #0xfffffffffffffffe
 530:	eb08019f 	cmp	x12, x8
 534:	5400032d 	b.le	598 <mt_dual_opt2_impl+0x190>
 538:	d37be909 	lsl	x9, x8, #5
 53c:	bc68787c 	ldr	s28, [x3, x8, lsl #2]
 540:	9100412a 	add	x10, x9, #0x10
 544:	bc6878b8 	ldr	s24, [x5, x8, lsl #2]
 548:	4f00041d 	movi	v29.4s, #0x0
 54c:	3cc0201a 	ldur	q26, [x0, #2]
 550:	3cc1201b 	ldur	q27, [x0, #18]
 554:	7c42241f 	ldr	h31, [x0], #34
 558:	3cea685e 	ldr	q30, [x2, x10]
 55c:	3ce96857 	ldr	q23, [x2, x9]
 560:	4e97975d 	sdot	v29.4s, v26.16b, v23.16b
 564:	4e9e977d 	sdot	v29.4s, v27.16b, v30.16b
 568:	1ee243ff 	fcvt	s31, h31
 56c:	4f00041e 	movi	v30.4s, #0x0
 570:	3ce96897 	ldr	q23, [x4, x9]
 574:	4e21dbbd 	scvtf	v29.4s, v29.4s
 578:	1e3c0bfc 	fmul	s28, s31, s28
 57c:	4e97975e 	sdot	v30.4s, v26.16b, v23.16b
 580:	3cea689a 	ldr	q26, [x4, x10]
 584:	4e9a977e 	sdot	v30.4s, v27.16b, v26.16b
 588:	1e380bff 	fmul	s31, s31, s24
 58c:	4e21dbde 	scvtf	v30.4s, v30.4s
 590:	4f9c13b6 	fmla	v22.4s, v29.4s, v28.s[0]
 594:	4f9f13d3 	fmla	v19.4s, v30.4s, v31.s[0]
 598:	4e36d67f 	fadd	v31.4s, v19.4s, v22.4s
 59c:	4e34d654 	fadd	v20.4s, v18.4s, v20.4s
 5a0:	4e27d7ff 	fadd	v31.4s, v31.4s, v7.4s
 5a4:	4e34d7ff 	fadd	v31.4s, v31.4s, v20.4s
 5a8:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
 5ac:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
 5b0:	bc3178df 	str	s31, [x6, x17, lsl #2]
 5b4:	91000631 	add	x17, x17, #0x1
 5b8:	eb1100ff 	cmp	x7, x17
 5bc:	54fff461 	b.ne	448 <mt_dual_opt2_impl+0x40>  // b.any
 5c0:	52800000 	mov	w0, #0x0                   	// #0
 5c4:	a8c17bfd 	ldp	x29, x30, [sp], #16
 5c8:	d2800001 	mov	x1, #0x0                   	// #0
 5cc:	d2800002 	mov	x2, #0x0                   	// #0
 5d0:	d2800003 	mov	x3, #0x0                   	// #0
 5d4:	d2800004 	mov	x4, #0x0                   	// #0
 5d8:	d2800005 	mov	x5, #0x0                   	// #0
 5dc:	d2800006 	mov	x6, #0x0                   	// #0
 5e0:	d2800007 	mov	x7, #0x0                   	// #0
 5e4:	d2800008 	mov	x8, #0x0                   	// #0
 5e8:	d2800009 	mov	x9, #0x0                   	// #0
 5ec:	d280000a 	mov	x10, #0x0                   	// #0
 5f0:	d280000b 	mov	x11, #0x0                   	// #0
 5f4:	d280000c 	mov	x12, #0x0                   	// #0
 5f8:	d280000d 	mov	x13, #0x0                   	// #0
 5fc:	d280000e 	mov	x14, #0x0                   	// #0
 600:	d280000f 	mov	x15, #0x0                   	// #0
 604:	d2800010 	mov	x16, #0x0                   	// #0
 608:	d2800011 	mov	x17, #0x0                   	// #0
 60c:	d2800012 	mov	x18, #0x0                   	// #0
 610:	d65f03c0 	ret
 614:	4eb41e93 	mov	v19.16b, v20.16b
 618:	d2800008 	mov	x8, #0x0                   	// #0
 61c:	4eb41e92 	mov	v18.16b, v20.16b
 620:	4eb41e96 	mov	v22.16b, v20.16b
 624:	17ffffc3 	b	530 <mt_dual_opt2_impl+0x128>

0000000000000628 <mt_dual_opt4_impl>:
 628:	f10000ff 	cmp	x7, #0x0
 62c:	54001f2d 	b.le	a10 <mt_dual_opt4_impl+0x3e8>
 630:	f100003f 	cmp	x1, #0x0
 634:	91007c2d 	add	x13, x1, #0x1f
 638:	9a81b1ad 	csel	x13, x13, x1, lt	// lt = tstop
 63c:	a9bc7bfd 	stp	x29, x30, [sp, #-64]!
 640:	8b0708ce 	add	x14, x6, x7, lsl #2
 644:	9345fdad 	asr	x13, x13, #5
 648:	910003fd 	mov	x29, sp
 64c:	4f000403 	movi	v3.4s, #0x0
 650:	d10005b0 	sub	x16, x13, #0x1
 654:	d342fdaf 	lsr	x15, x13, #2
 658:	6d012fea 	stp	d10, d11, [sp, #16]
 65c:	8b0f11ef 	add	x15, x15, x15, lsl #4
 660:	6d0237ec 	stp	d12, d13, [sp, #32]
 664:	6d033fee 	stp	d14, d15, [sp, #48]
 668:	4f000412 	movi	v18.4s, #0x0
 66c:	f101fc3f 	cmp	x1, #0x7f
 670:	54001bed 	b.le	9ec <mt_dual_opt4_impl+0x3c4>
 674:	4eb21e44 	mov	v4.16b, v18.16b
 678:	aa0203e9 	mov	x9, x2
 67c:	4eb21e45 	mov	v5.16b, v18.16b
 680:	aa0403e8 	mov	x8, x4
 684:	4eb21e51 	mov	v17.16b, v18.16b
 688:	aa0303eb 	mov	x11, x3
 68c:	4eb21e46 	mov	v6.16b, v18.16b
 690:	aa0503ea 	mov	x10, x5
 694:	4eb21e47 	mov	v7.16b, v18.16b
 698:	aa0003e7 	mov	x7, x0
 69c:	4eb21e50 	mov	v16.16b, v18.16b
 6a0:	d280008c 	mov	x12, #0x4                   	// #4
 6a4:	4eb21e53 	mov	v19.16b, v18.16b
 6a8:	4f00040f 	movi	v15.4s, #0x0
 6ac:	7d4000fe 	ldr	h30, [x7]
 6b0:	4f000401 	movi	v1.4s, #0x0
 6b4:	9100118c 	add	x12, x12, #0x4
 6b8:	ad40653c 	ldp	q28, q25, [x9]
 6bc:	1ee243de 	fcvt	s30, h30
 6c0:	3cc020fd 	ldur	q29, [x7, #2]
 6c4:	4e9c97af 	sdot	v15.4s, v29.16b, v28.16b
 6c8:	910220e7 	add	x7, x7, #0x88
 6cc:	ad40691c 	ldp	q28, q26, [x8]
 6d0:	4e9c97a1 	sdot	v1.4s, v29.16b, v28.16b
 6d4:	2d400162 	ldp	s2, s0, [x11]
 6d8:	2d40715d 	ldp	s29, s28, [x10]
 6dc:	4f000414 	movi	v20.4s, #0x0
 6e0:	1e220bc2 	fmul	s2, s30, s2
 6e4:	4f000415 	movi	v21.4s, #0x0
 6e8:	4f000416 	movi	v22.4s, #0x0
 6ec:	1e3d0bdb 	fmul	s27, s30, s29
 6f0:	3cd8a0fe 	ldur	q30, [x7, #-118]
 6f4:	4e9997cf 	sdot	v15.4s, v30.16b, v25.16b
 6f8:	4e9a97c1 	sdot	v1.4s, v30.16b, v26.16b
 6fc:	4f000417 	movi	v23.4s, #0x0
 700:	7c59a0fe 	ldur	h30, [x7, #-102]
 704:	3cd9c0fd 	ldur	q29, [x7, #-100]
 708:	1ee243de 	fcvt	s30, h30
 70c:	ad41653a 	ldp	q26, q25, [x9, #32]
 710:	4e9a97b4 	sdot	v20.4s, v29.16b, v26.16b
 714:	ad416918 	ldp	q24, q26, [x8, #32]
 718:	4e9897b5 	sdot	v21.4s, v29.16b, v24.16b
 71c:	1e200bc0 	fmul	s0, s30, s0
 720:	3cdac0fd 	ldur	q29, [x7, #-84]
 724:	4e9997b4 	sdot	v20.4s, v29.16b, v25.16b
 728:	4e9a97b5 	sdot	v21.4s, v29.16b, v26.16b
 72c:	1e3c0bdc 	fmul	s28, s30, s28
 730:	7c5bc0fe 	ldur	h30, [x7, #-68]
 734:	3cdbe0fd 	ldur	q29, [x7, #-66]
 738:	ad42653a 	ldp	q26, q25, [x9, #64]
 73c:	4e9a97b6 	sdot	v22.4s, v29.16b, v26.16b
 740:	1ee243de 	fcvt	s30, h30
 744:	ad426918 	ldp	q24, q26, [x8, #64]
 748:	4e9897b7 	sdot	v23.4s, v29.16b, v24.16b
 74c:	3cdce0fd 	ldur	q29, [x7, #-50]
 750:	4e9997b6 	sdot	v22.4s, v29.16b, v25.16b
 754:	4e9a97b7 	sdot	v23.4s, v29.16b, v26.16b
 758:	2d41616e 	ldp	s14, s24, [x11, #8]
 75c:	9100416b 	add	x11, x11, #0x10
 760:	2d41355d 	ldp	s29, s13, [x10, #8]
 764:	9100414a 	add	x10, x10, #0x10
 768:	4f000419 	movi	v25.4s, #0x0
 76c:	1e2e0bce 	fmul	s14, s30, s14
 770:	ad432d3a 	ldp	q26, q11, [x9, #96]
 774:	1e3d0bdd 	fmul	s29, s30, s29
 778:	3cde00fe 	ldur	q30, [x7, #-32]
 77c:	4e9a97d9 	sdot	v25.4s, v30.16b, v26.16b
 780:	91020129 	add	x9, x9, #0x80
 784:	4f00041a 	movi	v26.4s, #0x0
 788:	ad43310a 	ldp	q10, q12, [x8, #96]
 78c:	91020108 	add	x8, x8, #0x80
 790:	4e21d9ef 	scvtf	v15.4s, v15.4s
 794:	4e8a97da 	sdot	v26.4s, v30.16b, v10.16b
 798:	3cdf00fe 	ldur	q30, [x7, #-16]
 79c:	4e8b97d9 	sdot	v25.4s, v30.16b, v11.16b
 7a0:	4e8c97da 	sdot	v26.4s, v30.16b, v12.16b
 7a4:	4e21d821 	scvtf	v1.4s, v1.4s
 7a8:	7c5de0fe 	ldur	h30, [x7, #-34]
 7ac:	4e21da94 	scvtf	v20.4s, v20.4s
 7b0:	4e21dab5 	scvtf	v21.4s, v21.4s
 7b4:	1ee243de 	fcvt	s30, h30
 7b8:	4e21dad6 	scvtf	v22.4s, v22.4s
 7bc:	4e21daf7 	scvtf	v23.4s, v23.4s
 7c0:	4e21db39 	scvtf	v25.4s, v25.4s
 7c4:	4e21db5a 	scvtf	v26.4s, v26.4s
 7c8:	1e380bd8 	fmul	s24, s30, s24
 7cc:	1e2d0bde 	fmul	s30, s30, s13
 7d0:	4f8211f3 	fmla	v19.4s, v15.4s, v2.s[0]
 7d4:	4f9b1031 	fmla	v17.4s, v1.4s, v27.s[0]
 7d8:	4f801290 	fmla	v16.4s, v20.4s, v0.s[0]
 7dc:	4f9c12a5 	fmla	v5.4s, v21.4s, v28.s[0]
 7e0:	4f8e12c7 	fmla	v7.4s, v22.4s, v14.s[0]
 7e4:	4f9d12e4 	fmla	v4.4s, v23.4s, v29.s[0]
 7e8:	4f981326 	fmla	v6.4s, v25.4s, v24.s[0]
 7ec:	4f9e1352 	fmla	v18.4s, v26.4s, v30.s[0]
 7f0:	eb0c01bf 	cmp	x13, x12
 7f4:	54fff5aa 	b.ge	6a8 <mt_dual_opt4_impl+0x80>  // b.tcont
 7f8:	8b0f0c00 	add	x0, x0, x15, lsl #3
 7fc:	927ef5a7 	and	x7, x13, #0xfffffffffffffffc
 800:	eb0701bf 	cmp	x13, x7
 804:	54000acd 	b.le	95c <mt_dual_opt4_impl+0x334>
 808:	7d40001e 	ldr	h30, [x0]
 80c:	d37ef4e9 	lsl	x9, x7, #2
 810:	d37be8e8 	lsl	x8, x7, #5
 814:	910004ea 	add	x10, x7, #0x1
 818:	3cc0201a 	ldur	q26, [x0, #2]
 81c:	1ee243de 	fcvt	s30, h30
 820:	bc6968bc 	ldr	s28, [x5, x9]
 824:	9100410b 	add	x11, x8, #0x10
 828:	bc69687b 	ldr	s27, [x3, x9]
 82c:	3ce8685d 	ldr	q29, [x2, x8]
 830:	1e3b0bdb 	fmul	s27, s30, s27
 834:	1e3c0bde 	fmul	s30, s30, s28
 838:	4f00041c 	movi	v28.4s, #0x0
 83c:	3ceb6858 	ldr	q24, [x2, x11]
 840:	3ce86897 	ldr	q23, [x4, x8]
 844:	4e9d975c 	sdot	v28.4s, v26.16b, v29.16b
 848:	4f00041d 	movi	v29.4s, #0x0
 84c:	3ceb6899 	ldr	q25, [x4, x11]
 850:	4e97975d 	sdot	v29.4s, v26.16b, v23.16b
 854:	3cc1201a 	ldur	q26, [x0, #18]
 858:	4e98975c 	sdot	v28.4s, v26.16b, v24.16b
 85c:	4e99975d 	sdot	v29.4s, v26.16b, v25.16b
 860:	4e21db9c 	scvtf	v28.4s, v28.4s
 864:	4e21dbbd 	scvtf	v29.4s, v29.4s
 868:	4f9b1393 	fmla	v19.4s, v28.4s, v27.s[0]
 86c:	4f9e13b1 	fmla	v17.4s, v29.4s, v30.s[0]
 870:	eb0a01bf 	cmp	x13, x10
 874:	540006cd 	b.le	94c <mt_dual_opt4_impl+0x324>
 878:	91008111 	add	x17, x8, #0x20
 87c:	7d40441e 	ldr	h30, [x0, #34]
 880:	4f00041c 	movi	v28.4s, #0x0
 884:	9100112b 	add	x11, x9, #0x4
 888:	3cc2401a 	ldur	q26, [x0, #36]
 88c:	1ee243de 	fcvt	s30, h30
 890:	3cf1685d 	ldr	q29, [x2, x17]
 894:	4e9d975c 	sdot	v28.4s, v26.16b, v29.16b
 898:	9100c10a 	add	x10, x8, #0x30
 89c:	4f00041d 	movi	v29.4s, #0x0
 8a0:	bc6b68b9 	ldr	s25, [x5, x11]
 8a4:	bc6b687b 	ldr	s27, [x3, x11]
 8a8:	3cea6858 	ldr	q24, [x2, x10]
 8ac:	3cf16897 	ldr	q23, [x4, x17]
 8b0:	4e97975d 	sdot	v29.4s, v26.16b, v23.16b
 8b4:	1e3b0bdb 	fmul	s27, s30, s27
 8b8:	3cc3401a 	ldur	q26, [x0, #52]
 8bc:	4e98975c 	sdot	v28.4s, v26.16b, v24.16b
 8c0:	1e390bde 	fmul	s30, s30, s25
 8c4:	3cea6899 	ldr	q25, [x4, x10]
 8c8:	4e99975d 	sdot	v29.4s, v26.16b, v25.16b
 8cc:	910008ea 	add	x10, x7, #0x2
 8d0:	4e21db9c 	scvtf	v28.4s, v28.4s
 8d4:	4e21dbbd 	scvtf	v29.4s, v29.4s
 8d8:	4f9b1393 	fmla	v19.4s, v28.4s, v27.s[0]
 8dc:	4f9e13b1 	fmla	v17.4s, v29.4s, v30.s[0]
 8e0:	eb0a01bf 	cmp	x13, x10
 8e4:	5400034d 	b.le	94c <mt_dual_opt4_impl+0x324>
 8e8:	9101010a 	add	x10, x8, #0x40
 8ec:	7d40881e 	ldr	h30, [x0, #68]
 8f0:	4f00041c 	movi	v28.4s, #0x0
 8f4:	91002129 	add	x9, x9, #0x8
 8f8:	3cc4601a 	ldur	q26, [x0, #70]
 8fc:	1ee243de 	fcvt	s30, h30
 900:	3cea685d 	ldr	q29, [x2, x10]
 904:	4e9d975c 	sdot	v28.4s, v26.16b, v29.16b
 908:	91014108 	add	x8, x8, #0x50
 90c:	4f00041d 	movi	v29.4s, #0x0
 910:	bc6968b9 	ldr	s25, [x5, x9]
 914:	bc69687b 	ldr	s27, [x3, x9]
 918:	3ce86858 	ldr	q24, [x2, x8]
 91c:	3cea6897 	ldr	q23, [x4, x10]
 920:	4e97975d 	sdot	v29.4s, v26.16b, v23.16b
 924:	1e3b0bdb 	fmul	s27, s30, s27
 928:	3cc5601a 	ldur	q26, [x0, #86]
 92c:	4e98975c 	sdot	v28.4s, v26.16b, v24.16b
 930:	1e390bde 	fmul	s30, s30, s25
 934:	3ce86899 	ldr	q25, [x4, x8]
 938:	4e99975d 	sdot	v29.4s, v26.16b, v25.16b
 93c:	4e21db9c 	scvtf	v28.4s, v28.4s
 940:	4e21dbbd 	scvtf	v29.4s, v29.4s
 944:	4f9b1393 	fmla	v19.4s, v28.4s, v27.s[0]
 948:	4f9e13b1 	fmla	v17.4s, v29.4s, v30.s[0]
 94c:	cb070207 	sub	x7, x16, x7
 950:	91008800 	add	x0, x0, #0x22
 954:	8b0710e7 	add	x7, x7, x7, lsl #4
 958:	8b070400 	add	x0, x0, x7, lsl #1
 95c:	4e31d67e 	fadd	v30.4s, v19.4s, v17.4s
 960:	4e30d4b0 	fadd	v16.4s, v5.4s, v16.4s
 964:	4e24d4e7 	fadd	v7.4s, v7.4s, v4.4s
 968:	4e32d4d2 	fadd	v18.4s, v6.4s, v18.4s
 96c:	4e23d7de 	fadd	v30.4s, v30.4s, v3.4s
 970:	4e30d7de 	fadd	v30.4s, v30.4s, v16.4s
 974:	4e27d7de 	fadd	v30.4s, v30.4s, v7.4s
 978:	4e32d7de 	fadd	v30.4s, v30.4s, v18.4s
 97c:	6e3ed7de 	faddp	v30.4s, v30.4s, v30.4s
 980:	6e3ed7de 	faddp	v30.4s, v30.4s, v30.4s
 984:	bc0044de 	str	s30, [x6], #4
 988:	eb0601df 	cmp	x14, x6
 98c:	54ffe6e1 	b.ne	668 <mt_dual_opt4_impl+0x40>  // b.any
 990:	6d412fea 	ldp	d10, d11, [sp, #16]
 994:	52800000 	mov	w0, #0x0                   	// #0
 998:	6d4237ec 	ldp	d12, d13, [sp, #32]
 99c:	6d433fee 	ldp	d14, d15, [sp, #48]
 9a0:	a8c47bfd 	ldp	x29, x30, [sp], #64
 9a4:	d2800001 	mov	x1, #0x0                   	// #0
 9a8:	d2800002 	mov	x2, #0x0                   	// #0
 9ac:	d2800003 	mov	x3, #0x0                   	// #0
 9b0:	d2800004 	mov	x4, #0x0                   	// #0
 9b4:	d2800005 	mov	x5, #0x0                   	// #0
 9b8:	d2800006 	mov	x6, #0x0                   	// #0
 9bc:	d2800007 	mov	x7, #0x0                   	// #0
 9c0:	d2800008 	mov	x8, #0x0                   	// #0
 9c4:	d2800009 	mov	x9, #0x0                   	// #0
 9c8:	d280000a 	mov	x10, #0x0                   	// #0
 9cc:	d280000b 	mov	x11, #0x0                   	// #0
 9d0:	d280000c 	mov	x12, #0x0                   	// #0
 9d4:	d280000d 	mov	x13, #0x0                   	// #0
 9d8:	d280000e 	mov	x14, #0x0                   	// #0
 9dc:	d280000f 	mov	x15, #0x0                   	// #0
 9e0:	d2800010 	mov	x16, #0x0                   	// #0
 9e4:	d2800011 	mov	x17, #0x0                   	// #0
 9e8:	d65f03c0 	ret
 9ec:	4eb21e44 	mov	v4.16b, v18.16b
 9f0:	d2800007 	mov	x7, #0x0                   	// #0
 9f4:	4eb21e45 	mov	v5.16b, v18.16b
 9f8:	4eb21e51 	mov	v17.16b, v18.16b
 9fc:	4eb21e46 	mov	v6.16b, v18.16b
 a00:	4eb21e47 	mov	v7.16b, v18.16b
 a04:	4eb21e50 	mov	v16.16b, v18.16b
 a08:	4eb21e53 	mov	v19.16b, v18.16b
 a0c:	17ffff7d 	b	800 <mt_dual_opt4_impl+0x1d8>
 a10:	52800000 	mov	w0, #0x0                   	// #0
 a14:	d2800001 	mov	x1, #0x0                   	// #0
 a18:	d2800002 	mov	x2, #0x0                   	// #0
 a1c:	d2800003 	mov	x3, #0x0                   	// #0
 a20:	d2800004 	mov	x4, #0x0                   	// #0
 a24:	d2800005 	mov	x5, #0x0                   	// #0
 a28:	d2800006 	mov	x6, #0x0                   	// #0
 a2c:	d2800007 	mov	x7, #0x0                   	// #0
 a30:	d2800008 	mov	x8, #0x0                   	// #0
 a34:	d2800009 	mov	x9, #0x0                   	// #0
 a38:	d280000a 	mov	x10, #0x0                   	// #0
 a3c:	d280000b 	mov	x11, #0x0                   	// #0
 a40:	d280000c 	mov	x12, #0x0                   	// #0
 a44:	d280000d 	mov	x13, #0x0                   	// #0
 a48:	d280000e 	mov	x14, #0x0                   	// #0
 a4c:	d280000f 	mov	x15, #0x0                   	// #0
 a50:	d2800010 	mov	x16, #0x0                   	// #0
 a54:	d2800011 	mov	x17, #0x0                   	// #0
 a58:	d65f03c0 	ret
 a5c:	d503201f 	nop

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
