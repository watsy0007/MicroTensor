
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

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
