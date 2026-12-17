
build/activation_q8.o:     file format elf64-littleaarch64


Disassembly of section .text:

0000000000000000 <mt_activation_sdot_available>:
   0:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
   4:	52800000 	mov	w0, #0x0                   	// #0
   8:	910003fd 	mov	x29, sp
   c:	a8c17bfd 	ldp	x29, x30, [sp], #16
  10:	d65f03c0 	ret
  14:	d503201f 	nop
  18:	d503201f 	nop
  1c:	d503201f 	nop

0000000000000020 <mt_activation_quantize>:
  20:	f100005f 	cmp	x2, #0x0
  24:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
  28:	fa401864 	ccmp	x3, #0x0, #0x4, ne	// ne = any
  2c:	fa401804 	ccmp	x0, #0x0, #0x4, ne	// ne = any
  30:	910003fd 	mov	x29, sp
  34:	1a9f07e4 	cset	w4, ne	// ne = any
  38:	f100003f 	cmp	x1, #0x0
  3c:	1a9fd7e5 	cset	w5, gt
  40:	6a0400bf 	tst	w5, w4
  44:	54000060 	b.eq	50 <mt_activation_quantize+0x30>  // b.none
  48:	f2421824 	ands	x4, x1, #0xc00000000000001f
  4c:	54000160 	b.eq	78 <mt_activation_quantize+0x58>  // b.none
  50:	12800000 	mov	w0, #0xffffffff            	// #-1
  54:	a8c17bfd 	ldp	x29, x30, [sp], #16
  58:	d2800001 	mov	x1, #0x0                   	// #0
  5c:	d2800002 	mov	x2, #0x0                   	// #0
  60:	d2800003 	mov	x3, #0x0                   	// #0
  64:	d2800004 	mov	x4, #0x0                   	// #0
  68:	d2800005 	mov	x5, #0x0                   	// #0
  6c:	d2800006 	mov	x6, #0x0                   	// #0
  70:	d2800007 	mov	x7, #0x0                   	// #0
  74:	d65f03c0 	ret
  78:	52bfe006 	mov	w6, #0xff000000            	// #-16777216
  7c:	d503201f 	nop
  80:	b8647805 	ldr	w5, [x0, x4, lsl #2]
  84:	91000484 	add	x4, x4, #0x1
  88:	6b0504df 	cmp	w6, w5, lsl #1
  8c:	54fffe29 	b.ls	50 <mt_activation_quantize+0x30>  // b.plast
  90:	eb04003f 	cmp	x1, x4
  94:	54ffff6c 	b.gt	80 <mt_activation_quantize+0x60>
  98:	9345fc21 	asr	x1, x1, #5
  9c:	52a85fc4 	mov	w4, #0x42fe0000            	// #1123942400
  a0:	1e27009a 	fmov	s26, w4
  a4:	4f00041b 	movi	v27.4s, #0x0
  a8:	8b011c04 	add	x4, x0, x1, lsl #7
  ac:	4e04075c 	dup	v28.4s, v26.s[0]
  b0:	90000001 	adrp	x1, 0 <mt_activation_sdot_available>
  b4:	3dc0003d 	ldr	q29, [x1]
  b8:	14000041 	b	1bc <mt_activation_quantize+0x19c>
  bc:	bd00007f 	str	s31, [x3]
  c0:	91008046 	add	x6, x2, #0x20
  c4:	91020005 	add	x5, x0, #0x80
  c8:	eb0000df 	cmp	x6, x0
  cc:	fa458042 	ccmp	x2, x5, #0x2, hi	// hi = pmore
  d0:	54000be3 	b.cc	24c <mt_activation_quantize+0x22c>  // b.lo, b.ul, b.last
  d4:	4e0407de 	dup	v30.4s, v30.s[0]
  d8:	ad405c1f 	ldp	q31, q23, [x0]
  dc:	ad416019 	ldp	q25, q24, [x0, #32]
  e0:	6e3efef7 	fdiv	v23.4s, v23.4s, v30.4s
  e4:	6e3effff 	fdiv	v31.4s, v31.4s, v30.4s
  e8:	6e3eff39 	fdiv	v25.4s, v25.4s, v30.4s
  ec:	6e3eff18 	fdiv	v24.4s, v24.4s, v30.4s
  f0:	6e218af7 	frinta	v23.4s, v23.4s
  f4:	6e218bff 	frinta	v31.4s, v31.4s
  f8:	4ebcc6f7 	fminnm	v23.4s, v23.4s, v28.4s
  fc:	6e218b39 	frinta	v25.4s, v25.4s
 100:	4ebcc7ff 	fminnm	v31.4s, v31.4s, v28.4s
 104:	4e3dc6f7 	fmaxnm	v23.4s, v23.4s, v29.4s
 108:	6e218b18 	frinta	v24.4s, v24.4s
 10c:	4ebcc739 	fminnm	v25.4s, v25.4s, v28.4s
 110:	4e3dc7ff 	fmaxnm	v31.4s, v31.4s, v29.4s
 114:	4ea1baf7 	fcvtzs	v23.4s, v23.4s
 118:	4ebcc718 	fminnm	v24.4s, v24.4s, v28.4s
 11c:	4e3dc739 	fmaxnm	v25.4s, v25.4s, v29.4s
 120:	4ea1bbff 	fcvtzs	v31.4s, v31.4s
 124:	4e3dc718 	fmaxnm	v24.4s, v24.4s, v29.4s
 128:	4ea1bb39 	fcvtzs	v25.4s, v25.4s
 12c:	4e571bff 	uzp1	v31.8h, v31.8h, v23.8h
 130:	4ea1bb18 	fcvtzs	v24.4s, v24.4s
 134:	4e581b39 	uzp1	v25.8h, v25.8h, v24.8h
 138:	4e191bff 	uzp1	v31.16b, v31.16b, v25.16b
 13c:	3d80005f 	str	q31, [x2]
 140:	ad425c1f 	ldp	q31, q23, [x0, #64]
 144:	ad436019 	ldp	q25, q24, [x0, #96]
 148:	6e3efef7 	fdiv	v23.4s, v23.4s, v30.4s
 14c:	6e3eff18 	fdiv	v24.4s, v24.4s, v30.4s
 150:	6e3effff 	fdiv	v31.4s, v31.4s, v30.4s
 154:	6e3eff39 	fdiv	v25.4s, v25.4s, v30.4s
 158:	6e218af7 	frinta	v23.4s, v23.4s
 15c:	4ebcc6f7 	fminnm	v23.4s, v23.4s, v28.4s
 160:	6e218bff 	frinta	v31.4s, v31.4s
 164:	4e3dc6f7 	fmaxnm	v23.4s, v23.4s, v29.4s
 168:	6e218b3e 	frinta	v30.4s, v25.4s
 16c:	6e218b19 	frinta	v25.4s, v24.4s
 170:	4ebcc7ff 	fminnm	v31.4s, v31.4s, v28.4s
 174:	4ea1baf8 	fcvtzs	v24.4s, v23.4s
 178:	4ebcc7de 	fminnm	v30.4s, v30.4s, v28.4s
 17c:	4ebcc739 	fminnm	v25.4s, v25.4s, v28.4s
 180:	4e3dc7ff 	fmaxnm	v31.4s, v31.4s, v29.4s
 184:	4e3dc7de 	fmaxnm	v30.4s, v30.4s, v29.4s
 188:	4e3dc739 	fmaxnm	v25.4s, v25.4s, v29.4s
 18c:	4ea1bbff 	fcvtzs	v31.4s, v31.4s
 190:	4ea1bbde 	fcvtzs	v30.4s, v30.4s
 194:	4ea1bb39 	fcvtzs	v25.4s, v25.4s
 198:	4e581bff 	uzp1	v31.8h, v31.8h, v24.8h
 19c:	4e591bde 	uzp1	v30.8h, v30.8h, v25.8h
 1a0:	4e1e1bff 	uzp1	v31.16b, v31.16b, v30.16b
 1a4:	3d80045f 	str	q31, [x2, #16]
 1a8:	aa0603e2 	mov	x2, x6
 1ac:	91001063 	add	x3, x3, #0x4
 1b0:	aa0503e0 	mov	x0, x5
 1b4:	eb05009f 	cmp	x4, x5
 1b8:	54000460 	b.eq	244 <mt_activation_quantize+0x224>  // b.none
 1bc:	ad40601f 	ldp	q31, q24, [x0]
 1c0:	ad41641e 	ldp	q30, q25, [x0, #32]
 1c4:	4ea0fbff 	fabs	v31.4s, v31.4s
 1c8:	4ea0fb18 	fabs	v24.4s, v24.4s
 1cc:	4ea0fbde 	fabs	v30.4s, v30.4s
 1d0:	4ea0fb39 	fabs	v25.4s, v25.4s
 1d4:	4e3bc7ff 	fmaxnm	v31.4s, v31.4s, v27.4s
 1d8:	4e38c7ff 	fmaxnm	v31.4s, v31.4s, v24.4s
 1dc:	4e3ec7ff 	fmaxnm	v31.4s, v31.4s, v30.4s
 1e0:	ad42601e 	ldp	q30, q24, [x0, #64]
 1e4:	4e39c7ff 	fmaxnm	v31.4s, v31.4s, v25.4s
 1e8:	4ea0fbde 	fabs	v30.4s, v30.4s
 1ec:	4ea0fb18 	fabs	v24.4s, v24.4s
 1f0:	4e3ec7ff 	fmaxnm	v31.4s, v31.4s, v30.4s
 1f4:	ad437819 	ldp	q25, q30, [x0, #96]
 1f8:	4e38c7ff 	fmaxnm	v31.4s, v31.4s, v24.4s
 1fc:	4ea0fb39 	fabs	v25.4s, v25.4s
 200:	4ea0fbde 	fabs	v30.4s, v30.4s
 204:	4e39c7ff 	fmaxnm	v31.4s, v31.4s, v25.4s
 208:	4e3fc7df 	fmaxnm	v31.4s, v30.4s, v31.4s
 20c:	6e30cbff 	fmaxnmv	s31, v31.4s
 210:	1e3a1bf9 	fdiv	s25, s31, s26
 214:	1e2023e8 	fcmp	s31, #0.0
 218:	1e2043fe 	fmov	s30, s31
 21c:	1e3b1720 	fccmp	s25, s27, #0x0, ne	// ne = any
 220:	54fff4e0 	b.eq	bc <mt_activation_quantize+0x9c>  // b.none
 224:	1e202328 	fcmp	s25, #0.0
 228:	bd000079 	str	s25, [x3]
 22c:	54000301 	b.ne	28c <mt_activation_quantize+0x26c>  // b.any
 230:	91008046 	add	x6, x2, #0x20
 234:	91020005 	add	x5, x0, #0x80
 238:	a9007c5f 	stp	xzr, xzr, [x2]
 23c:	a9017c5f 	stp	xzr, xzr, [x2, #16]
 240:	17ffffda 	b	1a8 <mt_activation_quantize+0x188>
 244:	52800000 	mov	w0, #0x0                   	// #0
 248:	17ffff83 	b	54 <mt_activation_quantize+0x34>
 24c:	52a85fc7 	mov	w7, #0x42fe0000            	// #1123942400
 250:	d2800001 	mov	x1, #0x0                   	// #0
 254:	1e2700f8 	fmov	s24, w7
 258:	52b85fc7 	mov	w7, #0xc2fe0000            	// #-1023541248
 25c:	1e2700f9 	fmov	s25, w7
 260:	bc61781f 	ldr	s31, [x0, x1, lsl #2]
 264:	1e3e1bff 	fdiv	s31, s31, s30
 268:	1e2643ff 	frinta	s31, s31
 26c:	1e387bff 	fminnm	s31, s31, s24
 270:	1e396bff 	fmaxnm	s31, s31, s25
 274:	5ea1bbff 	fcvtzs	s31, s31
 278:	3c21685f 	str	b31, [x2, x1]
 27c:	91000421 	add	x1, x1, #0x1
 280:	f100803f 	cmp	x1, #0x20
 284:	54fffee1 	b.ne	260 <mt_activation_quantize+0x240>  // b.any
 288:	17ffffc8 	b	1a8 <mt_activation_quantize+0x188>
 28c:	1e20433e 	fmov	s30, s25
 290:	17ffff8c 	b	c0 <mt_activation_quantize+0xa0>
 294:	d503201f 	nop
 298:	d503201f 	nop
 29c:	d503201f 	nop

00000000000002a0 <mt_activation_matvec>:
 2a0:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 2a4:	f100003f 	cmp	x1, #0x0
 2a8:	fa401864 	ccmp	x3, #0x0, #0x4, ne	// ne = any
 2ac:	910003fd 	mov	x29, sp
 2b0:	54000160 	b.eq	2dc <mt_activation_matvec+0x3c>  // b.none
 2b4:	f100009f 	cmp	x4, #0x0
 2b8:	aa0603ee 	mov	x14, x6
 2bc:	fa4018c4 	ccmp	x6, #0x0, #0x4, ne	// ne = any
 2c0:	1a9f07e6 	cset	w6, ne	// ne = any
 2c4:	f10000bf 	cmp	x5, #0x0
 2c8:	1a9fd7e8 	cset	w8, gt
 2cc:	6a06011f 	tst	w8, w6
 2d0:	54000060 	b.eq	2dc <mt_activation_matvec+0x3c>  // b.none
 2d4:	f24218bf 	tst	x5, #0xc00000000000001f
 2d8:	540002c0 	b.eq	330 <mt_activation_matvec+0x90>  // b.none
 2dc:	12800000 	mov	w0, #0xffffffff            	// #-1
 2e0:	a8c17bfd 	ldp	x29, x30, [sp], #16
 2e4:	d2800001 	mov	x1, #0x0                   	// #0
 2e8:	d2800002 	mov	x2, #0x0                   	// #0
 2ec:	d2800003 	mov	x3, #0x0                   	// #0
 2f0:	d2800004 	mov	x4, #0x0                   	// #0
 2f4:	d2800005 	mov	x5, #0x0                   	// #0
 2f8:	d2800006 	mov	x6, #0x0                   	// #0
 2fc:	d2800007 	mov	x7, #0x0                   	// #0
 300:	d2800008 	mov	x8, #0x0                   	// #0
 304:	d2800009 	mov	x9, #0x0                   	// #0
 308:	d280000a 	mov	x10, #0x0                   	// #0
 30c:	d280000b 	mov	x11, #0x0                   	// #0
 310:	d280000c 	mov	x12, #0x0                   	// #0
 314:	d280000d 	mov	x13, #0x0                   	// #0
 318:	d280000e 	mov	x14, #0x0                   	// #0
 31c:	d280000f 	mov	x15, #0x0                   	// #0
 320:	d2800010 	mov	x16, #0x0                   	// #0
 324:	d2800011 	mov	x17, #0x0                   	// #0
 328:	d2800012 	mov	x18, #0x0                   	// #0
 32c:	d65f03c0 	ret
 330:	f10000ff 	cmp	x7, #0x0
 334:	fa40c844 	ccmp	x2, #0x0, #0x4, gt
 338:	7a40c800 	ccmp	w0, #0x0, #0x0, gt
 33c:	54fffd01 	b.ne	2dc <mt_activation_matvec+0x3c>  // b.any
 340:	9345fca5 	asr	x5, x5, #5
 344:	8b0510b0 	add	x16, x5, x5, lsl #4
 348:	d37ffa10 	lsl	x16, x16, #1
 34c:	9ad00840 	udiv	x0, x2, x16
 350:	9b10880c 	msub	x12, x0, x16, x2
 354:	b5fffc4c 	cbnz	x12, 2dc <mt_activation_matvec+0x3c>
 358:	eb0000ff 	cmp	x7, x0
 35c:	54fffc01 	b.ne	2dc <mt_activation_matvec+0x3c>  // b.any
 360:	4f00041e 	movi	v30.4s, #0x0
 364:	8b05146b 	add	x11, x3, x5, lsl #5
 368:	6f0707f8 	mvni	v24.4s, #0xff
 36c:	d280000f 	mov	x15, #0x0                   	// #0
 370:	52800e0d 	mov	w13, #0x70                  	// #112
 374:	52804011 	mov	w17, #0x200                 	// #512
 378:	0f000416 	movi	v22.2s, #0x0
 37c:	8b0f0029 	add	x9, x1, x15
 380:	aa0403ea 	mov	x10, x4
 384:	aa0303e8 	mov	x8, x3
 388:	14000021 	b	40c <mt_activation_matvec+0x16c>
 38c:	531f7845 	lsl	w5, w2, #1
 390:	37481202 	tbnz	w2, #9, 5d0 <mt_activation_matvec+0x330>
 394:	37400182 	tbnz	w2, #8, 3c4 <mt_activation_matvec+0x124>
 398:	531d7045 	lsl	w5, w2, #3
 39c:	373811e2 	tbnz	w2, #7, 5d8 <mt_activation_matvec+0x338>
 3a0:	37300122 	tbnz	w2, #6, 3c4 <mt_activation_matvec+0x124>
 3a4:	531b6845 	lsl	w5, w2, #5
 3a8:	372811c2 	tbnz	w2, #5, 5e0 <mt_activation_matvec+0x340>
 3ac:	372000c2 	tbnz	w2, #4, 3c4 <mt_activation_matvec+0x124>
 3b0:	371811c2 	tbnz	w2, #3, 5e8 <mt_activation_matvec+0x348>
 3b4:	53185c45 	lsl	w5, w2, #8
 3b8:	371011c2 	tbnz	w2, #2, 5f0 <mt_activation_matvec+0x350>
 3bc:	f27f001f 	tst	x0, #0x2
 3c0:	1a9110a5 	csel	w5, w5, w17, ne	// ne = any
 3c4:	530a2442 	lsl	w2, w2, #22
 3c8:	531220a5 	ubfiz	w5, w5, #14, #9
 3cc:	5ac01042 	clz	w2, w2
 3d0:	4b0201a2 	sub	w2, w13, w2
 3d4:	2a025ca5 	orr	w5, w5, w2, lsl #23
 3d8:	53103c00 	lsl	w0, w0, #16
 3dc:	bc40455d 	ldr	s29, [x10], #4
 3e0:	12010000 	and	w0, w0, #0x80000000
 3e4:	5e21dbff 	scvtf	s31, s31
 3e8:	2a050000 	orr	w0, w0, w5
 3ec:	1e27001c 	fmov	s28, w0
 3f0:	91008108 	add	x8, x8, #0x20
 3f4:	91008929 	add	x9, x9, #0x22
 3f8:	1e3c0bbd 	fmul	s29, s29, s28
 3fc:	1e3f0bbf 	fmul	s31, s29, s31
 400:	1e3f2ad6 	fadd	s22, s22, s31
 404:	eb0b011f 	cmp	x8, x11
 408:	54000b00 	b.eq	568 <mt_activation_matvec+0x2c8>  // b.none
 40c:	3cc0213c 	ldur	q28, [x9, #2]
 410:	ad404105 	ldp	q5, q16, [x8]
 414:	6e208b95 	cmge	v21.16b, v28.16b, #0
 418:	79400120 	ldrh	w0, [x9]
 41c:	4e1e3b9f 	zip1	v31.16b, v28.16b, v30.16b
 420:	0f08a4b1 	sxtl	v17.8h, v5.8b
 424:	72002402 	ands	w2, w0, #0x3ff
 428:	3cc1213d 	ldur	q29, [x9, #18]
 42c:	d34a3812 	ubfx	x18, x0, #10, #5
 430:	0f08a6b9 	sxtl	v25.8h, v21.8b
 434:	1a9f07e6 	cset	w6, ne	// ne = any
 438:	4e5e3bf3 	zip1	v19.8h, v31.8h, v30.8h
 43c:	7100025f 	cmp	w18, #0x0
 440:	2e7f131b 	uaddw	v27.4s, v24.4s, v31.4h
 444:	7a4008c4 	ccmp	w6, #0x0, #0x4, eq	// eq = none
 448:	4e1e7b9c 	zip2	v28.16b, v28.16b, v30.16b
 44c:	0f10a732 	sxtl	v18.4s, v25.4h
 450:	4f08a6b5 	sxtl2	v21.8h, v21.16b
 454:	6e208bba 	cmge	v26.16b, v29.16b, #0
 458:	4e5e3b83 	zip1	v3.8h, v28.8h, v30.8h
 45c:	6e7b1e72 	bsl	v18.16b, v19.16b, v27.16b
 460:	0f10a63b 	sxtl	v27.4s, v17.4h
 464:	2e7c1307 	uaddw	v7.4s, v24.4s, v28.4h
 468:	4f10a737 	sxtl2	v23.4s, v25.8h
 46c:	4e5e7be4 	zip2	v4.8h, v31.8h, v30.8h
 470:	4eb29f7b 	mul	v27.4s, v27.4s, v18.4s
 474:	4f08a4a5 	sxtl2	v5.8h, v5.16b
 478:	0f10a6b4 	sxtl	v20.4s, v21.4h
 47c:	6e7f1319 	uaddw2	v25.4s, v24.4s, v31.8h
 480:	4e5e7b82 	zip2	v2.8h, v28.8h, v30.8h
 484:	4f10a6b5 	sxtl2	v21.4s, v21.8h
 488:	6e7c131c 	uaddw2	v28.4s, v24.4s, v28.8h
 48c:	4e1e3ba6 	zip1	v6.16b, v29.16b, v30.16b
 490:	6e671c74 	bsl	v20.16b, v3.16b, v7.16b
 494:	6eb71c99 	bit	v25.16b, v4.16b, v23.16b
 498:	0f08a753 	sxtl	v19.8h, v26.8b
 49c:	4f10a627 	sxtl2	v7.4s, v17.8h
 4a0:	6e7c1c55 	bsl	v21.16b, v2.16b, v28.16b
 4a4:	0f10a4bf 	sxtl	v31.4s, v5.4h
 4a8:	4f08a75a 	sxtl2	v26.8h, v26.16b
 4ac:	4ebb1f7c 	mov	v28.16b, v27.16b
 4b0:	4e1e7bbd 	zip2	v29.16b, v29.16b, v30.16b
 4b4:	4e5e38c3 	zip1	v3.8h, v6.8h, v30.8h
 4b8:	2e661311 	uaddw	v17.4s, v24.4s, v6.4h
 4bc:	4eb994fc 	mla	v28.4s, v7.4s, v25.4s
 4c0:	0f08a617 	sxtl	v23.8h, v16.8b
 4c4:	0f10a672 	sxtl	v18.4s, v19.4h
 4c8:	4e5e78c4 	zip2	v4.8h, v6.8h, v30.8h
 4cc:	4eb49fff 	mul	v31.4s, v31.4s, v20.4s
 4d0:	4f10a673 	sxtl2	v19.4s, v19.8h
 4d4:	0f10a754 	sxtl	v20.4s, v26.4h
 4d8:	6e661306 	uaddw2	v6.4s, v24.4s, v6.8h
 4dc:	4f10a4a5 	sxtl2	v5.4s, v5.8h
 4e0:	6e711c72 	bsl	v18.16b, v3.16b, v17.16b
 4e4:	4f08a61b 	sxtl2	v27.8h, v16.16b
 4e8:	0f10a6e3 	sxtl	v3.4s, v23.4h
 4ec:	4e5e3ba7 	zip1	v7.8h, v29.8h, v30.8h
 4f0:	2e7d1311 	uaddw	v17.4s, v24.4s, v29.4h
 4f4:	4e5e7bb0 	zip2	v16.8h, v29.8h, v30.8h
 4f8:	6e7d1319 	uaddw2	v25.4s, v24.4s, v29.8h
 4fc:	4ea596bf 	mla	v31.4s, v21.4s, v5.4s
 500:	4ebc1f9d 	mov	v29.16b, v28.16b
 504:	4f10a6f7 	sxtl2	v23.4s, v23.8h
 508:	4f10a75a 	sxtl2	v26.4s, v26.8h
 50c:	6e661c93 	bsl	v19.16b, v4.16b, v6.16b
 510:	4eb41e9c 	mov	v28.16b, v20.16b
 514:	0f10a775 	sxtl	v21.4s, v27.4h
 518:	4eb2947d 	mla	v29.4s, v3.4s, v18.4s
 51c:	4f10a77b 	sxtl2	v27.4s, v27.8h
 520:	6e711cfc 	bsl	v28.16b, v7.16b, v17.16b
 524:	6e791e1a 	bsl	v26.16b, v16.16b, v25.16b
 528:	4eb396ff 	mla	v31.4s, v23.4s, v19.4s
 52c:	4ebc96bd 	mla	v29.4s, v21.4s, v28.4s
 530:	4ebb975f 	mla	v31.4s, v26.4s, v27.4s
 534:	4ebd87ff 	add	v31.4s, v31.4s, v29.4s
 538:	4eb1bbff 	addv	s31, v31.4s
 53c:	54fff281 	b.ne	38c <mt_activation_matvec+0xec>  // b.any
 540:	52800005 	mov	w5, #0x0                   	// #0
 544:	34fff4b2 	cbz	w18, 3d8 <mt_activation_matvec+0x138>
 548:	53134842 	lsl	w2, w2, #13
 54c:	1101c245 	add	w5, w18, #0x70
 550:	2a065846 	orr	w6, w2, w6, lsl #22
 554:	71007e5f 	cmp	w18, #0x1f
 558:	32091cc6 	orr	w6, w6, #0x7f800000
 55c:	2a055c45 	orr	w5, w2, w5, lsl #23
 560:	1a8610a5 	csel	w5, w5, w6, ne	// ne = any
 564:	17ffff9d 	b	3d8 <mt_activation_matvec+0x138>
 568:	bc2c79d6 	str	s22, [x14, x12, lsl #2]
 56c:	9100058c 	add	x12, x12, #0x1
 570:	8b1001ef 	add	x15, x15, x16
 574:	eb0c00ff 	cmp	x7, x12
 578:	54fff00c 	b.gt	378 <mt_activation_matvec+0xd8>
 57c:	52800000 	mov	w0, #0x0                   	// #0
 580:	a8c17bfd 	ldp	x29, x30, [sp], #16
 584:	d2800001 	mov	x1, #0x0                   	// #0
 588:	d2800002 	mov	x2, #0x0                   	// #0
 58c:	d2800003 	mov	x3, #0x0                   	// #0
 590:	d2800004 	mov	x4, #0x0                   	// #0
 594:	d2800005 	mov	x5, #0x0                   	// #0
 598:	d2800006 	mov	x6, #0x0                   	// #0
 59c:	d2800007 	mov	x7, #0x0                   	// #0
 5a0:	d2800008 	mov	x8, #0x0                   	// #0
 5a4:	d2800009 	mov	x9, #0x0                   	// #0
 5a8:	d280000a 	mov	x10, #0x0                   	// #0
 5ac:	d280000b 	mov	x11, #0x0                   	// #0
 5b0:	d280000c 	mov	x12, #0x0                   	// #0
 5b4:	d280000d 	mov	x13, #0x0                   	// #0
 5b8:	d280000e 	mov	x14, #0x0                   	// #0
 5bc:	d280000f 	mov	x15, #0x0                   	// #0
 5c0:	d2800010 	mov	x16, #0x0                   	// #0
 5c4:	d2800011 	mov	x17, #0x0                   	// #0
 5c8:	d2800012 	mov	x18, #0x0                   	// #0
 5cc:	d65f03c0 	ret
 5d0:	2a0203e5 	mov	w5, w2
 5d4:	17ffff7c 	b	3c4 <mt_activation_matvec+0x124>
 5d8:	531e7445 	lsl	w5, w2, #2
 5dc:	17ffff7a 	b	3c4 <mt_activation_matvec+0x124>
 5e0:	531c6c45 	lsl	w5, w2, #4
 5e4:	17ffff78 	b	3c4 <mt_activation_matvec+0x124>
 5e8:	531a6445 	lsl	w5, w2, #6
 5ec:	17ffff76 	b	3c4 <mt_activation_matvec+0x124>
 5f0:	53196045 	lsl	w5, w2, #7
 5f4:	17ffff74 	b	3c4 <mt_activation_matvec+0x124>
 5f8:	d503201f 	nop
 5fc:	d503201f 	nop

0000000000000600 <mt_activation_kernel_available>:
 600:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
 604:	7100001f 	cmp	w0, #0x0
 608:	1a9f17e0 	cset	w0, eq	// eq = none
 60c:	910003fd 	mov	x29, sp
 610:	a8c17bfd 	ldp	x29, x30, [sp], #16
 614:	d65f03c0 	ret
 618:	d503201f 	nop
 61c:	d503201f 	nop

0000000000000620 <mt_activation_matvec_kernel>:
 620:	a9bb7bfd 	stp	x29, x30, [sp, #-80]!
 624:	910003fd 	mov	x29, sp
 628:	a90153f3 	stp	x19, x20, [sp, #16]
 62c:	2a0003f3 	mov	w19, w0
 630:	aa0103f4 	mov	x20, x1
 634:	a9021be7 	stp	x7, x6, [sp, #32]
 638:	a90313e5 	stp	x5, x4, [sp, #48]
 63c:	a9040be3 	stp	x3, x2, [sp, #64]
 640:	94000000 	bl	600 <mt_activation_kernel_available>
 644:	7100001f 	cmp	w0, #0x0
 648:	7a411a60 	ccmp	w19, #0x1, #0x0, ne	// ne = any
 64c:	5400012c 	b.gt	670 <mt_activation_matvec_kernel+0x50>
 650:	a9421be7 	ldp	x7, x6, [sp, #32]
 654:	aa1403e1 	mov	x1, x20
 658:	a94313e5 	ldp	x5, x4, [sp, #48]
 65c:	2a1303e0 	mov	w0, w19
 660:	a9440be3 	ldp	x3, x2, [sp, #64]
 664:	a94153f3 	ldp	x19, x20, [sp, #16]
 668:	a8c57bfd 	ldp	x29, x30, [sp], #80
 66c:	14000000 	b	2a0 <mt_activation_matvec>
 670:	a94153f3 	ldp	x19, x20, [sp, #16]
 674:	12800000 	mov	w0, #0xffffffff            	// #-1
 678:	a8c57bfd 	ldp	x29, x30, [sp], #80
 67c:	d2800001 	mov	x1, #0x0                   	// #0
 680:	d2800002 	mov	x2, #0x0                   	// #0
 684:	d2800003 	mov	x3, #0x0                   	// #0
 688:	d2800004 	mov	x4, #0x0                   	// #0
 68c:	d2800005 	mov	x5, #0x0                   	// #0
 690:	d2800006 	mov	x6, #0x0                   	// #0
 694:	d2800007 	mov	x7, #0x0                   	// #0
 698:	d2800010 	mov	x16, #0x0                   	// #0
 69c:	d2800011 	mov	x17, #0x0                   	// #0
 6a0:	d65f03c0 	ret

00000000000006a4 <mt_activation_stream>:
 6a4:	d10103ff 	sub	sp, sp, #0x40
 6a8:	f100001f 	cmp	x0, #0x0
 6ac:	90000002 	adrp	x2, 0 <__stack_chk_guard>
 6b0:	f9400042 	ldr	x2, [x2]
 6b4:	fa401824 	ccmp	x1, #0x0, #0x4, ne	// ne = any
 6b8:	a9037bfd 	stp	x29, x30, [sp, #48]
 6bc:	9100c3fd 	add	x29, sp, #0x30
 6c0:	f9400043 	ldr	x3, [x2]
 6c4:	f90017e3 	str	x3, [sp, #40]
 6c8:	d2800003 	mov	x3, #0x0                   	// #0
 6cc:	5400110d 	b.le	8ec <mt_activation_stream+0x248>
 6d0:	f100802b 	subs	x11, x1, #0x20
 6d4:	540013c4 	b.mi	94c <mt_activation_stream+0x2a8>  // b.first
 6d8:	d2800002 	mov	x2, #0x0                   	// #0
 6dc:	d2800009 	mov	x9, #0x0                   	// #0
 6e0:	d280000a 	mov	x10, #0x0                   	// #0
 6e4:	d2800008 	mov	x8, #0x0                   	// #0
 6e8:	3ce2681f 	ldr	q31, [x0, x2]
 6ec:	8b020004 	add	x4, x0, x2
 6f0:	91008042 	add	x2, x2, #0x20
 6f4:	4e083fe6 	mov	x6, v31.d[0]
 6f8:	4e183fe7 	mov	x7, v31.d[1]
 6fc:	3dc0049f 	ldr	q31, [x4, #16]
 700:	4e083fe4 	mov	x4, v31.d[0]
 704:	4e183fe5 	mov	x5, v31.d[1]
 708:	9e6700df 	fmov	d31, x6
 70c:	8b060063 	add	x3, x3, x6
 710:	8b070108 	add	x8, x8, x7
 714:	4e181cff 	mov	v31.d[1], x7
 718:	8b04014a 	add	x10, x10, x4
 71c:	8b050129 	add	x9, x9, x5
 720:	3c8083ff 	stur	q31, [sp, #8]
 724:	9e67009f 	fmov	d31, x4
 728:	4e181cbf 	mov	v31.d[1], x5
 72c:	3c8183ff 	stur	q31, [sp, #24]
 730:	eb0b005f 	cmp	x2, x11
 734:	54fffdad 	b.le	6e8 <mt_activation_stream+0x44>
 738:	8b0a0108 	add	x8, x8, x10
 73c:	927be822 	and	x2, x1, #0xffffffffffffffe0
 740:	8b090108 	add	x8, x8, x9
 744:	eb01005f 	cmp	x2, x1
 748:	54000d0a 	b.ge	8e8 <mt_activation_stream+0x244>  // b.tcont
 74c:	cb020024 	sub	x4, x1, x2
 750:	91000445 	add	x5, x2, #0x1
 754:	d1000486 	sub	x6, x4, #0x1
 758:	f10038df 	cmp	x6, #0xe
 75c:	fa458021 	ccmp	x1, x5, #0x1, hi	// hi = pmore
 760:	5400036b 	b.lt	7cc <mt_activation_stream+0x128>  // b.tstop
 764:	3ce2681f 	ldr	q31, [x0, x2]
 768:	eb05003f 	cmp	x1, x5
 76c:	9a9fa484 	csinc	x4, x4, xzr, ge	// ge = tcont
 770:	927cec85 	and	x5, x4, #0xfffffffffffffff0
 774:	2f08a7fe 	uxtl	v30.8h, v31.8b
 778:	6f08a7ff 	uxtl2	v31.8h, v31.16b
 77c:	2f10a7c0 	uxtl	v0.4s, v30.4h
 780:	6f10a7de 	uxtl2	v30.4s, v30.8h
 784:	2f10a7fc 	uxtl	v28.4s, v31.4h
 788:	6f10a7ff 	uxtl2	v31.4s, v31.8h
 78c:	6f20a41b 	uxtl2	v27.2d, v0.4s
 790:	6f20a7dd 	uxtl2	v29.2d, v30.4s
 794:	2ea0137b 	uaddw	v27.2d, v27.2d, v0.2s
 798:	2ebe13bd 	uaddw	v29.2d, v29.2d, v30.2s
 79c:	2ebc137b 	uaddw	v27.2d, v27.2d, v28.2s
 7a0:	6ebc13bd 	uaddw2	v29.2d, v29.2d, v28.4s
 7a4:	2ebf137b 	uaddw	v27.2d, v27.2d, v31.2s
 7a8:	6ebf13bd 	uaddw2	v29.2d, v29.2d, v31.4s
 7ac:	4efd877d 	add	v29.2d, v27.2d, v29.2d
 7b0:	5ef1bbbf 	addp	d31, v29.2d
 7b4:	9e6603e6 	fmov	x6, d31
 7b8:	8b060063 	add	x3, x3, x6
 7bc:	eb05009f 	cmp	x4, x5
 7c0:	54000940 	b.eq	8e8 <mt_activation_stream+0x244>  // b.none
 7c4:	8b050042 	add	x2, x2, x5
 7c8:	91000445 	add	x5, x2, #0x1
 7cc:	38626804 	ldrb	w4, [x0, x2]
 7d0:	8b040063 	add	x3, x3, x4
 7d4:	eb05003f 	cmp	x1, x5
 7d8:	5400088d 	b.le	8e8 <mt_activation_stream+0x244>
 7dc:	38656805 	ldrb	w5, [x0, x5]
 7e0:	91000844 	add	x4, x2, #0x2
 7e4:	8b050063 	add	x3, x3, x5
 7e8:	eb04003f 	cmp	x1, x4
 7ec:	540007ed 	b.le	8e8 <mt_activation_stream+0x244>
 7f0:	38646805 	ldrb	w5, [x0, x4]
 7f4:	91000c44 	add	x4, x2, #0x3
 7f8:	8b050063 	add	x3, x3, x5
 7fc:	eb04003f 	cmp	x1, x4
 800:	5400074d 	b.le	8e8 <mt_activation_stream+0x244>
 804:	38646805 	ldrb	w5, [x0, x4]
 808:	91001044 	add	x4, x2, #0x4
 80c:	8b050063 	add	x3, x3, x5
 810:	eb04003f 	cmp	x1, x4
 814:	540006ad 	b.le	8e8 <mt_activation_stream+0x244>
 818:	38646805 	ldrb	w5, [x0, x4]
 81c:	91001444 	add	x4, x2, #0x5
 820:	8b050063 	add	x3, x3, x5
 824:	eb04003f 	cmp	x1, x4
 828:	5400060d 	b.le	8e8 <mt_activation_stream+0x244>
 82c:	38646805 	ldrb	w5, [x0, x4]
 830:	91001844 	add	x4, x2, #0x6
 834:	8b050063 	add	x3, x3, x5
 838:	eb04003f 	cmp	x1, x4
 83c:	5400056d 	b.le	8e8 <mt_activation_stream+0x244>
 840:	38646805 	ldrb	w5, [x0, x4]
 844:	91001c44 	add	x4, x2, #0x7
 848:	8b050063 	add	x3, x3, x5
 84c:	eb04003f 	cmp	x1, x4
 850:	540004cd 	b.le	8e8 <mt_activation_stream+0x244>
 854:	38646805 	ldrb	w5, [x0, x4]
 858:	91002044 	add	x4, x2, #0x8
 85c:	8b050063 	add	x3, x3, x5
 860:	eb04003f 	cmp	x1, x4
 864:	5400042d 	b.le	8e8 <mt_activation_stream+0x244>
 868:	38646805 	ldrb	w5, [x0, x4]
 86c:	91002444 	add	x4, x2, #0x9
 870:	8b050063 	add	x3, x3, x5
 874:	eb04003f 	cmp	x1, x4
 878:	5400038d 	b.le	8e8 <mt_activation_stream+0x244>
 87c:	38646805 	ldrb	w5, [x0, x4]
 880:	91002844 	add	x4, x2, #0xa
 884:	8b050063 	add	x3, x3, x5
 888:	eb04003f 	cmp	x1, x4
 88c:	540002ed 	b.le	8e8 <mt_activation_stream+0x244>
 890:	38646805 	ldrb	w5, [x0, x4]
 894:	91002c44 	add	x4, x2, #0xb
 898:	8b050063 	add	x3, x3, x5
 89c:	eb04003f 	cmp	x1, x4
 8a0:	5400024d 	b.le	8e8 <mt_activation_stream+0x244>
 8a4:	38646805 	ldrb	w5, [x0, x4]
 8a8:	91003044 	add	x4, x2, #0xc
 8ac:	8b050063 	add	x3, x3, x5
 8b0:	eb04003f 	cmp	x1, x4
 8b4:	540001ad 	b.le	8e8 <mt_activation_stream+0x244>
 8b8:	38646805 	ldrb	w5, [x0, x4]
 8bc:	91003444 	add	x4, x2, #0xd
 8c0:	8b050063 	add	x3, x3, x5
 8c4:	eb04003f 	cmp	x1, x4
 8c8:	5400010d 	b.le	8e8 <mt_activation_stream+0x244>
 8cc:	38646804 	ldrb	w4, [x0, x4]
 8d0:	91003842 	add	x2, x2, #0xe
 8d4:	8b040063 	add	x3, x3, x4
 8d8:	eb02003f 	cmp	x1, x2
 8dc:	5400006d 	b.le	8e8 <mt_activation_stream+0x244>
 8e0:	38626800 	ldrb	w0, [x0, x2]
 8e4:	8b000063 	add	x3, x3, x0
 8e8:	8b080063 	add	x3, x3, x8
 8ec:	90000000 	adrp	x0, 0 <__stack_chk_guard>
 8f0:	f9400000 	ldr	x0, [x0]
 8f4:	f94017e2 	ldr	x2, [sp, #40]
 8f8:	f9400001 	ldr	x1, [x0]
 8fc:	eb010042 	subs	x2, x2, x1
 900:	d2800001 	mov	x1, #0x0                   	// #0
 904:	540002c1 	b.ne	95c <mt_activation_stream+0x2b8>  // b.any
 908:	a9437bfd 	ldp	x29, x30, [sp, #48]
 90c:	aa0303e0 	mov	x0, x3
 910:	910103ff 	add	sp, sp, #0x40
 914:	d2800001 	mov	x1, #0x0                   	// #0
 918:	d2800002 	mov	x2, #0x0                   	// #0
 91c:	d2800003 	mov	x3, #0x0                   	// #0
 920:	d2800004 	mov	x4, #0x0                   	// #0
 924:	d2800005 	mov	x5, #0x0                   	// #0
 928:	d2800006 	mov	x6, #0x0                   	// #0
 92c:	d2800007 	mov	x7, #0x0                   	// #0
 930:	d2800008 	mov	x8, #0x0                   	// #0
 934:	d2800009 	mov	x9, #0x0                   	// #0
 938:	d280000a 	mov	x10, #0x0                   	// #0
 93c:	d280000b 	mov	x11, #0x0                   	// #0
 940:	d2800010 	mov	x16, #0x0                   	// #0
 944:	d2800011 	mov	x17, #0x0                   	// #0
 948:	d65f03c0 	ret
 94c:	d2800008 	mov	x8, #0x0                   	// #0
 950:	d2800002 	mov	x2, #0x0                   	// #0
 954:	d2800003 	mov	x3, #0x0                   	// #0
 958:	17ffff7d 	b	74c <mt_activation_stream+0xa8>
 95c:	94000000 	bl	0 <__stack_chk_fail>
