
build/activation_q8_special.o:     file format elf64-littleaarch64


Disassembly of section .text:

0000000000000000 <mt_special_activation_sdot_available>:
       0:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
       4:	52800020 	mov	w0, #0x1                   	// #1
       8:	910003fd 	mov	x29, sp
       c:	a8c17bfd 	ldp	x29, x30, [sp], #16
      10:	d65f03c0 	ret
      14:	d503201f 	nop
      18:	d503201f 	nop
      1c:	d503201f 	nop

0000000000000020 <mt_special_activation_quantize>:
      20:	f100005f 	cmp	x2, #0x0
      24:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
      28:	fa401864 	ccmp	x3, #0x0, #0x4, ne	// ne = any
      2c:	fa401804 	ccmp	x0, #0x0, #0x4, ne	// ne = any
      30:	910003fd 	mov	x29, sp
      34:	1a9f07e4 	cset	w4, ne	// ne = any
      38:	f100003f 	cmp	x1, #0x0
      3c:	1a9fd7e5 	cset	w5, gt
      40:	6a0400bf 	tst	w5, w4
      44:	54000060 	b.eq	50 <mt_special_activation_quantize+0x30>  // b.none
      48:	f2421824 	ands	x4, x1, #0xc00000000000001f
      4c:	54000160 	b.eq	78 <mt_special_activation_quantize+0x58>  // b.none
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
      8c:	54fffe29 	b.ls	50 <mt_special_activation_quantize+0x30>  // b.plast
      90:	eb04003f 	cmp	x1, x4
      94:	54ffff6c 	b.gt	80 <mt_special_activation_quantize+0x60>
      98:	9345fc21 	asr	x1, x1, #5
      9c:	52a85fc4 	mov	w4, #0x42fe0000            	// #1123942400
      a0:	1e27009a 	fmov	s26, w4
      a4:	4f00041b 	movi	v27.4s, #0x0
      a8:	8b011c04 	add	x4, x0, x1, lsl #7
      ac:	4e04075c 	dup	v28.4s, v26.s[0]
      b0:	90000001 	adrp	x1, 0 <mt_special_activation_sdot_available>
      b4:	3dc0003d 	ldr	q29, [x1]
      b8:	14000041 	b	1bc <mt_special_activation_quantize+0x19c>
      bc:	bd00007f 	str	s31, [x3]
      c0:	91008046 	add	x6, x2, #0x20
      c4:	91020005 	add	x5, x0, #0x80
      c8:	eb0000df 	cmp	x6, x0
      cc:	fa458042 	ccmp	x2, x5, #0x2, hi	// hi = pmore
      d0:	54000be3 	b.cc	24c <mt_special_activation_quantize+0x22c>  // b.lo, b.ul, b.last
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
     1b8:	54000460 	b.eq	244 <mt_special_activation_quantize+0x224>  // b.none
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
     220:	54fff4e0 	b.eq	bc <mt_special_activation_quantize+0x9c>  // b.none
     224:	1e202328 	fcmp	s25, #0.0
     228:	bd000079 	str	s25, [x3]
     22c:	54000301 	b.ne	28c <mt_special_activation_quantize+0x26c>  // b.any
     230:	91008046 	add	x6, x2, #0x20
     234:	91020005 	add	x5, x0, #0x80
     238:	a9007c5f 	stp	xzr, xzr, [x2]
     23c:	a9017c5f 	stp	xzr, xzr, [x2, #16]
     240:	17ffffda 	b	1a8 <mt_special_activation_quantize+0x188>
     244:	52800000 	mov	w0, #0x0                   	// #0
     248:	17ffff83 	b	54 <mt_special_activation_quantize+0x34>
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
     284:	54fffee1 	b.ne	260 <mt_special_activation_quantize+0x240>  // b.any
     288:	17ffffc8 	b	1a8 <mt_special_activation_quantize+0x188>
     28c:	1e20433e 	fmov	s30, s25
     290:	17ffff8c 	b	c0 <mt_special_activation_quantize+0xa0>
     294:	d503201f 	nop
     298:	d503201f 	nop
     29c:	d503201f 	nop

00000000000002a0 <mt_special_activation_matvec>:
     2a0:	f100003f 	cmp	x1, #0x0
     2a4:	fa401864 	ccmp	x3, #0x0, #0x4, ne	// ne = any
     2a8:	54000140 	b.eq	2d0 <mt_special_activation_matvec+0x30>  // b.none
     2ac:	f100009f 	cmp	x4, #0x0
     2b0:	fa4018c4 	ccmp	x6, #0x0, #0x4, ne	// ne = any
     2b4:	1a9f07e8 	cset	w8, ne	// ne = any
     2b8:	f10000bf 	cmp	x5, #0x0
     2bc:	1a9fd7e9 	cset	w9, gt
     2c0:	6a08013f 	tst	w9, w8
     2c4:	54000060 	b.eq	2d0 <mt_special_activation_matvec+0x30>  // b.none
     2c8:	f24218bf 	tst	x5, #0xc00000000000001f
     2cc:	540002a0 	b.eq	320 <mt_special_activation_matvec+0x80>  // b.none
     2d0:	12800000 	mov	w0, #0xffffffff            	// #-1
     2d4:	d2800001 	mov	x1, #0x0                   	// #0
     2d8:	d2800002 	mov	x2, #0x0                   	// #0
     2dc:	d2800003 	mov	x3, #0x0                   	// #0
     2e0:	d2800004 	mov	x4, #0x0                   	// #0
     2e4:	d2800005 	mov	x5, #0x0                   	// #0
     2e8:	d2800006 	mov	x6, #0x0                   	// #0
     2ec:	d2800007 	mov	x7, #0x0                   	// #0
     2f0:	d2800008 	mov	x8, #0x0                   	// #0
     2f4:	d2800009 	mov	x9, #0x0                   	// #0
     2f8:	d280000a 	mov	x10, #0x0                   	// #0
     2fc:	d280000b 	mov	x11, #0x0                   	// #0
     300:	d280000c 	mov	x12, #0x0                   	// #0
     304:	d280000d 	mov	x13, #0x0                   	// #0
     308:	d280000e 	mov	x14, #0x0                   	// #0
     30c:	d280000f 	mov	x15, #0x0                   	// #0
     310:	d2800010 	mov	x16, #0x0                   	// #0
     314:	d2800011 	mov	x17, #0x0                   	// #0
     318:	d2800012 	mov	x18, #0x0                   	// #0
     31c:	d65f03c0 	ret
     320:	f10000ff 	cmp	x7, #0x0
     324:	fa40c844 	ccmp	x2, #0x0, #0x4, gt
     328:	7a41c802 	ccmp	w0, #0x1, #0x2, gt
     32c:	54fffd28 	b.hi	2d0 <mt_special_activation_matvec+0x30>  // b.pmore
     330:	9345fca5 	asr	x5, x5, #5
     334:	8b0510b1 	add	x17, x5, x5, lsl #4
     338:	d37ffa31 	lsl	x17, x17, #1
     33c:	9ad10848 	udiv	x8, x2, x17
     340:	9b11890e 	msub	x14, x8, x17, x2
     344:	b5fffc6e 	cbnz	x14, 2d0 <mt_special_activation_matvec+0x30>
     348:	eb0800ff 	cmp	x7, x8
     34c:	54fffc21 	b.ne	2d0 <mt_special_activation_matvec+0x30>  // b.any
     350:	4f00041d 	movi	v29.4s, #0x0
     354:	8b05146d 	add	x13, x3, x5, lsl #5
     358:	6f0707f7 	mvni	v23.4s, #0xff
     35c:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
     360:	d2800010 	mov	x16, #0x0                   	// #0
     364:	52800e0f 	mov	w15, #0x70                  	// #112
     368:	52804012 	mov	w18, #0x200                 	// #512
     36c:	910003fd 	mov	x29, sp
     370:	0f000416 	movi	v22.2s, #0x0
     374:	aa0403ec 	mov	x12, x4
     378:	8b10002a 	add	x10, x1, x16
     37c:	aa0303e9 	mov	x9, x3
     380:	14000022 	b	408 <mt_special_activation_matvec+0x168>
     384:	531f78a8 	lsl	w8, w5, #1
     388:	37481305 	tbnz	w5, #9, 5e8 <mt_special_activation_matvec+0x348>
     38c:	374001a5 	tbnz	w5, #8, 3c0 <mt_special_activation_matvec+0x120>
     390:	531d70a8 	lsl	w8, w5, #3
     394:	373812e5 	tbnz	w5, #7, 5f0 <mt_special_activation_matvec+0x350>
     398:	37300145 	tbnz	w5, #6, 3c0 <mt_special_activation_matvec+0x120>
     39c:	531b68a8 	lsl	w8, w5, #5
     3a0:	372812c5 	tbnz	w5, #5, 5f8 <mt_special_activation_matvec+0x358>
     3a4:	372000e5 	tbnz	w5, #4, 3c0 <mt_special_activation_matvec+0x120>
     3a8:	531960a8 	lsl	w8, w5, #7
     3ac:	371812a5 	tbnz	w5, #3, 600 <mt_special_activation_matvec+0x360>
     3b0:	53185cab 	lsl	w11, w5, #8
     3b4:	37100065 	tbnz	w5, #2, 3c0 <mt_special_activation_matvec+0x120>
     3b8:	f27f005f 	tst	x2, #0x2
     3bc:	1a921168 	csel	w8, w11, w18, ne	// ne = any
     3c0:	530a24a5 	lsl	w5, w5, #22
     3c4:	53122108 	ubfiz	w8, w8, #14, #9
     3c8:	5ac010a5 	clz	w5, w5
     3cc:	4b0501e5 	sub	w5, w15, w5
     3d0:	2a055d08 	orr	w8, w8, w5, lsl #23
     3d4:	53103c42 	lsl	w2, w2, #16
     3d8:	bc40459e 	ldr	s30, [x12], #4
     3dc:	12010042 	and	w2, w2, #0x80000000
     3e0:	5e21dbff 	scvtf	s31, s31
     3e4:	2a080042 	orr	w2, w2, w8
     3e8:	1e27005c 	fmov	s28, w2
     3ec:	91008129 	add	x9, x9, #0x20
     3f0:	9100894a 	add	x10, x10, #0x22
     3f4:	1e3c0bde 	fmul	s30, s30, s28
     3f8:	1e3f0bdf 	fmul	s31, s30, s31
     3fc:	1e3f2ad6 	fadd	s22, s22, s31
     400:	eb0901bf 	cmp	x13, x9
     404:	54000be0 	b.eq	580 <mt_special_activation_matvec+0x2e0>  // b.none
     408:	3cc0215e 	ldur	q30, [x10, #2]
     40c:	7100041f 	cmp	w0, #0x1
     410:	54000301 	b.ne	470 <mt_special_activation_matvec+0x1d0>  // b.any
     414:	4ebd1fbf 	mov	v31.16b, v29.16b
     418:	ad40713b 	ldp	q27, q28, [x9]
     41c:	4e9b97df 	sdot	v31.4s, v30.16b, v27.16b
     420:	3cc1215e 	ldur	q30, [x10, #18]
     424:	4e9c97df 	sdot	v31.4s, v30.16b, v28.16b
     428:	4eb1bbff 	addv	s31, v31.4s
     42c:	79400142 	ldrh	w2, [x10]
     430:	72002445 	ands	w5, w2, #0x3ff
     434:	d34a385e 	ubfx	x30, x2, #10, #5
     438:	1a9f07eb 	cset	w11, ne	// ne = any
     43c:	710003df 	cmp	w30, #0x0
     440:	7a400964 	ccmp	w11, #0x0, #0x4, eq	// eq = none
     444:	54fffa01 	b.ne	384 <mt_special_activation_matvec+0xe4>  // b.any
     448:	52800008 	mov	w8, #0x0                   	// #0
     44c:	34fffc5e 	cbz	w30, 3d4 <mt_special_activation_matvec+0x134>
     450:	531348a5 	lsl	w5, w5, #13
     454:	1101c3c8 	add	w8, w30, #0x70
     458:	2a0b58ab 	orr	w11, w5, w11, lsl #22
     45c:	71007fdf 	cmp	w30, #0x1f
     460:	32091d6b 	orr	w11, w11, #0x7f800000
     464:	2a085ca8 	orr	w8, w5, w8, lsl #23
     468:	1a8b1108 	csel	w8, w8, w11, ne	// ne = any
     46c:	17ffffda 	b	3d4 <mt_special_activation_matvec+0x134>
     470:	6e208bd3 	cmge	v19.16b, v30.16b, #0
     474:	4e1d3bdf 	zip1	v31.16b, v30.16b, v29.16b
     478:	ad406927 	ldp	q7, q26, [x9]
     47c:	0f08a67c 	sxtl	v28.8h, v19.8b
     480:	3cc12159 	ldur	q25, [x10, #18]
     484:	4e1d7bde 	zip2	v30.16b, v30.16b, v29.16b
     488:	4f08a673 	sxtl2	v19.8h, v19.16b
     48c:	4e5d3bf0 	zip1	v16.8h, v31.8h, v29.8h
     490:	2e7f12f8 	uaddw	v24.4s, v23.4s, v31.4h
     494:	0f08a4e5 	sxtl	v5.8h, v7.8b
     498:	0f10a792 	sxtl	v18.4s, v28.4h
     49c:	4e5d3bc2 	zip1	v2.8h, v30.8h, v29.8h
     4a0:	2e7e12e3 	uaddw	v3.4s, v23.4s, v30.4h
     4a4:	4f10a794 	sxtl2	v20.4s, v28.8h
     4a8:	6e781e12 	bsl	v18.16b, v16.16b, v24.16b
     4ac:	4e5d7be1 	zip2	v1.8h, v31.8h, v29.8h
     4b0:	6e208b3b 	cmge	v27.16b, v25.16b, #0
     4b4:	4f08a4e7 	sxtl2	v7.8h, v7.16b
     4b8:	0f10a671 	sxtl	v17.4s, v19.4h
     4bc:	0f10a4bc 	sxtl	v28.4s, v5.4h
     4c0:	6e7f12f8 	uaddw2	v24.4s, v23.4s, v31.8h
     4c4:	4e1d3b24 	zip1	v4.16b, v25.16b, v29.16b
     4c8:	6e631c51 	bsl	v17.16b, v2.16b, v3.16b
     4cc:	0f08a770 	sxtl	v16.8h, v27.8b
     4d0:	6eb41c38 	bit	v24.16b, v1.16b, v20.16b
     4d4:	4f10a666 	sxtl2	v6.4s, v19.8h
     4d8:	0f10a4ff 	sxtl	v31.4s, v7.4h
     4dc:	4e5d7bc2 	zip2	v2.8h, v30.8h, v29.8h
     4e0:	4eb29f9c 	mul	v28.4s, v28.4s, v18.4s
     4e4:	4f10a4a5 	sxtl2	v5.4s, v5.8h
     4e8:	4f08a77b 	sxtl2	v27.8h, v27.16b
     4ec:	6e7e12fe 	uaddw2	v30.4s, v23.4s, v30.8h
     4f0:	4e1d7b39 	zip2	v25.16b, v25.16b, v29.16b
     4f4:	4eb894bc 	mla	v28.4s, v5.4s, v24.4s
     4f8:	0f08a754 	sxtl	v20.8h, v26.8b
     4fc:	6ea61c5e 	bit	v30.16b, v2.16b, v6.16b
     500:	0f10a778 	sxtl	v24.4s, v27.4h
     504:	4eb19fff 	mul	v31.4s, v31.4s, v17.4s
     508:	0f10a612 	sxtl	v18.4s, v16.4h
     50c:	4f10a613 	sxtl2	v19.4s, v16.8h
     510:	4e5d3881 	zip1	v1.8h, v4.8h, v29.8h
     514:	2e6412f0 	uaddw	v16.4s, v23.4s, v4.4h
     518:	4e5d7883 	zip2	v3.8h, v4.8h, v29.8h
     51c:	4f10a4e7 	sxtl2	v7.4s, v7.8h
     520:	6e6412e4 	uaddw2	v4.4s, v23.4s, v4.8h
     524:	4f08a75a 	sxtl2	v26.8h, v26.16b
     528:	0f10a685 	sxtl	v5.4s, v20.4h
     52c:	4ea797df 	mla	v31.4s, v30.4s, v7.4s
     530:	6e701c32 	bsl	v18.16b, v1.16b, v16.16b
     534:	4ebc1f9e 	mov	v30.16b, v28.16b
     538:	4e5d3b26 	zip1	v6.8h, v25.8h, v29.8h
     53c:	2e7912f1 	uaddw	v17.4s, v23.4s, v25.4h
     540:	4e5d7b30 	zip2	v16.8h, v25.8h, v29.8h
     544:	4eb81f1c 	mov	v28.16b, v24.16b
     548:	4f10a694 	sxtl2	v20.4s, v20.8h
     54c:	4f10a77b 	sxtl2	v27.4s, v27.8h
     550:	6e7912f9 	uaddw2	v25.4s, v23.4s, v25.8h
     554:	6e641c73 	bsl	v19.16b, v3.16b, v4.16b
     558:	0f10a758 	sxtl	v24.4s, v26.4h
     55c:	4eb294be 	mla	v30.4s, v5.4s, v18.4s
     560:	6e711cdc 	bsl	v28.16b, v6.16b, v17.16b
     564:	4f10a75a 	sxtl2	v26.4s, v26.8h
     568:	6e791e1b 	bsl	v27.16b, v16.16b, v25.16b
     56c:	4eb3969f 	mla	v31.4s, v20.4s, v19.4s
     570:	4ebc971e 	mla	v30.4s, v24.4s, v28.4s
     574:	4eba977f 	mla	v31.4s, v27.4s, v26.4s
     578:	4ebe87ff 	add	v31.4s, v31.4s, v30.4s
     57c:	17ffffab 	b	428 <mt_special_activation_matvec+0x188>
     580:	bc2e78d6 	str	s22, [x6, x14, lsl #2]
     584:	910005ce 	add	x14, x14, #0x1
     588:	8b110210 	add	x16, x16, x17
     58c:	eb0e00ff 	cmp	x7, x14
     590:	54ffef0c 	b.gt	370 <mt_special_activation_matvec+0xd0>
     594:	52800000 	mov	w0, #0x0                   	// #0
     598:	a8c17bfd 	ldp	x29, x30, [sp], #16
     59c:	d2800001 	mov	x1, #0x0                   	// #0
     5a0:	d2800002 	mov	x2, #0x0                   	// #0
     5a4:	d2800003 	mov	x3, #0x0                   	// #0
     5a8:	d2800004 	mov	x4, #0x0                   	// #0
     5ac:	d2800005 	mov	x5, #0x0                   	// #0
     5b0:	d2800006 	mov	x6, #0x0                   	// #0
     5b4:	d2800007 	mov	x7, #0x0                   	// #0
     5b8:	d2800008 	mov	x8, #0x0                   	// #0
     5bc:	d2800009 	mov	x9, #0x0                   	// #0
     5c0:	d280000a 	mov	x10, #0x0                   	// #0
     5c4:	d280000b 	mov	x11, #0x0                   	// #0
     5c8:	d280000c 	mov	x12, #0x0                   	// #0
     5cc:	d280000d 	mov	x13, #0x0                   	// #0
     5d0:	d280000e 	mov	x14, #0x0                   	// #0
     5d4:	d280000f 	mov	x15, #0x0                   	// #0
     5d8:	d2800010 	mov	x16, #0x0                   	// #0
     5dc:	d2800011 	mov	x17, #0x0                   	// #0
     5e0:	d2800012 	mov	x18, #0x0                   	// #0
     5e4:	d65f03c0 	ret
     5e8:	2a0503e8 	mov	w8, w5
     5ec:	17ffff75 	b	3c0 <mt_special_activation_matvec+0x120>
     5f0:	531e74a8 	lsl	w8, w5, #2
     5f4:	17ffff73 	b	3c0 <mt_special_activation_matvec+0x120>
     5f8:	531c6ca8 	lsl	w8, w5, #4
     5fc:	17ffff71 	b	3c0 <mt_special_activation_matvec+0x120>
     600:	531a64a8 	lsl	w8, w5, #6
     604:	17ffff6f 	b	3c0 <mt_special_activation_matvec+0x120>

0000000000000608 <mt_special_activation_kernel_available>:
     608:	a9bf7bfd 	stp	x29, x30, [sp, #-16]!
     60c:	7100141f 	cmp	w0, #0x5
     610:	1a9f87e0 	cset	w0, ls	// ls = plast
     614:	910003fd 	mov	x29, sp
     618:	a8c17bfd 	ldp	x29, x30, [sp], #16
     61c:	d65f03c0 	ret

0000000000000620 <mt_special_activation_matvec_kernel>:
     620:	d10283ff 	sub	sp, sp, #0xa0
     624:	90000008 	adrp	x8, 0 <__stack_chk_guard>
     628:	f9400108 	ldr	x8, [x8]
     62c:	a9067bfd 	stp	x29, x30, [sp, #96]
     630:	910183fd 	add	x29, sp, #0x60
     634:	a90013e7 	stp	x7, x4, [sp]
     638:	a90753f3 	stp	x19, x20, [sp, #112]
     63c:	aa0603f3 	mov	x19, x6
     640:	aa0303f4 	mov	x20, x3
     644:	a9085bf5 	stp	x21, x22, [sp, #128]
     648:	aa0103f5 	mov	x21, x1
     64c:	aa0503f6 	mov	x22, x5
     650:	a90963f7 	stp	x23, x24, [sp, #144]
     654:	aa0203f8 	mov	x24, x2
     658:	2a0003f7 	mov	w23, w0
     65c:	f9400101 	ldr	x1, [x8]
     660:	f9002fe1 	str	x1, [sp, #88]
     664:	d2800001 	mov	x1, #0x0                   	// #0
     668:	94000000 	bl	608 <mt_special_activation_kernel_available>
     66c:	34000200 	cbz	w0, 6ac <mt_special_activation_matvec_kernel+0x8c>
     670:	a94013e7 	ldp	x7, x4, [sp]
     674:	710006ff 	cmp	w23, #0x1
     678:	5400168d 	b.le	948 <mt_special_activation_matvec_kernel+0x328>
     67c:	f10002bf 	cmp	x21, #0x0
     680:	fa401a84 	ccmp	x20, #0x0, #0x4, ne	// ne = any
     684:	54000140 	b.eq	6ac <mt_special_activation_matvec_kernel+0x8c>  // b.none
     688:	f100009f 	cmp	x4, #0x0
     68c:	fa401a64 	ccmp	x19, #0x0, #0x4, ne	// ne = any
     690:	1a9f07e0 	cset	w0, ne	// ne = any
     694:	f10002df 	cmp	x22, #0x0
     698:	1a9fd7e1 	cset	w1, gt
     69c:	6a00003f 	tst	w1, w0
     6a0:	54000060 	b.eq	6ac <mt_special_activation_matvec_kernel+0x8c>  // b.none
     6a4:	f2421adf 	tst	x22, #0xc00000000000001f
     6a8:	54000420 	b.eq	72c <mt_special_activation_matvec_kernel+0x10c>  // b.none
     6ac:	12800000 	mov	w0, #0xffffffff            	// #-1
     6b0:	90000001 	adrp	x1, 0 <__stack_chk_guard>
     6b4:	f9400021 	ldr	x1, [x1]
     6b8:	f9402fe3 	ldr	x3, [sp, #88]
     6bc:	f9400022 	ldr	x2, [x1]
     6c0:	eb020063 	subs	x3, x3, x2
     6c4:	d2800002 	mov	x2, #0x0                   	// #0
     6c8:	54006261 	b.ne	1314 <mt_special_activation_matvec_kernel+0xcf4>  // b.any
     6cc:	a9467bfd 	ldp	x29, x30, [sp, #96]
     6d0:	a94753f3 	ldp	x19, x20, [sp, #112]
     6d4:	a9485bf5 	ldp	x21, x22, [sp, #128]
     6d8:	a94963f7 	ldp	x23, x24, [sp, #144]
     6dc:	910283ff 	add	sp, sp, #0xa0
     6e0:	d2800001 	mov	x1, #0x0                   	// #0
     6e4:	d2800002 	mov	x2, #0x0                   	// #0
     6e8:	d2800003 	mov	x3, #0x0                   	// #0
     6ec:	d2800004 	mov	x4, #0x0                   	// #0
     6f0:	d2800005 	mov	x5, #0x0                   	// #0
     6f4:	d2800006 	mov	x6, #0x0                   	// #0
     6f8:	d2800007 	mov	x7, #0x0                   	// #0
     6fc:	d2800008 	mov	x8, #0x0                   	// #0
     700:	d2800009 	mov	x9, #0x0                   	// #0
     704:	d280000a 	mov	x10, #0x0                   	// #0
     708:	d280000b 	mov	x11, #0x0                   	// #0
     70c:	d280000c 	mov	x12, #0x0                   	// #0
     710:	d280000d 	mov	x13, #0x0                   	// #0
     714:	d280000e 	mov	x14, #0x0                   	// #0
     718:	d280000f 	mov	x15, #0x0                   	// #0
     71c:	d2800010 	mov	x16, #0x0                   	// #0
     720:	d2800011 	mov	x17, #0x0                   	// #0
     724:	d2800012 	mov	x18, #0x0                   	// #0
     728:	d65f03c0 	ret
     72c:	f10000ff 	cmp	x7, #0x0
     730:	fa40cb04 	ccmp	x24, #0x0, #0x4, gt
     734:	54fffbcd 	b.le	6ac <mt_special_activation_matvec_kernel+0x8c>
     738:	9345fecc 	asr	x12, x22, #5
     73c:	8b0c1190 	add	x16, x12, x12, lsl #4
     740:	d37ffa10 	lsl	x16, x16, #1
     744:	9ad00b00 	udiv	x0, x24, x16
     748:	9b10e008 	msub	x8, x0, x16, x24
     74c:	b5fffb08 	cbnz	x8, 6ac <mt_special_activation_matvec_kernel+0x8c>
     750:	eb07001f 	cmp	x0, x7
     754:	54fffac1 	b.ne	6ac <mt_special_activation_matvec_kernel+0x8c>  // b.any
     758:	710012ff 	cmp	w23, #0x4
     75c:	54003360 	b.eq	dc8 <mt_special_activation_matvec_kernel+0x7a8>  // b.none
     760:	5400288c 	b.gt	c70 <mt_special_activation_matvec_kernel+0x650>
     764:	71000aff 	cmp	w23, #0x2
     768:	54001160 	b.eq	994 <mt_special_activation_matvec_kernel+0x374>  // b.none
     76c:	d341fd8e 	lsr	x14, x12, #1
     770:	aa1503ed 	mov	x13, x21
     774:	4f000416 	movi	v22.4s, #0x0
     778:	52800e09 	mov	w9, #0x70                  	// #112
     77c:	8b0e0c8a 	add	x10, x4, x14, lsl #3
     780:	d37ff9cf 	lsl	x15, x14, #1
     784:	8b0e11d2 	add	x18, x14, x14, lsl #4
     788:	8b0e1a91 	add	x17, x20, x14, lsl #6
     78c:	aa0a03ee 	mov	x14, x10
     790:	5280400b 	mov	w11, #0x200                 	// #512
     794:	d503201f 	nop
     798:	d503201f 	nop
     79c:	d503201f 	nop
     7a0:	aa0d03e2 	mov	x2, x13
     7a4:	f100059f 	cmp	x12, #0x1
     7a8:	54005500 	b.eq	1248 <mt_special_activation_matvec_kernel+0xc28>  // b.none
     7ac:	4f00041b 	movi	v27.4s, #0x0
     7b0:	aa0403e6 	mov	x6, x4
     7b4:	aa1403e5 	mov	x5, x20
     7b8:	aa0d03e3 	mov	x3, x13
     7bc:	4ebb1f7a 	mov	v26.16b, v27.16b
     7c0:	1400004c 	b	8f0 <mt_special_activation_matvec_kernel+0x2d0>
     7c4:	531f7822 	lsl	w2, w1, #1
     7c8:	37481b61 	tbnz	w1, #9, b34 <mt_special_activation_matvec_kernel+0x514>
     7cc:	374001a1 	tbnz	w1, #8, 800 <mt_special_activation_matvec_kernel+0x1e0>
     7d0:	531d7022 	lsl	w2, w1, #3
     7d4:	373821a1 	tbnz	w1, #7, c08 <mt_special_activation_matvec_kernel+0x5e8>
     7d8:	37300141 	tbnz	w1, #6, 800 <mt_special_activation_matvec_kernel+0x1e0>
     7dc:	531b6822 	lsl	w2, w1, #5
     7e0:	37282241 	tbnz	w1, #5, c28 <mt_special_activation_matvec_kernel+0x608>
     7e4:	372000e1 	tbnz	w1, #4, 800 <mt_special_activation_matvec_kernel+0x1e0>
     7e8:	53196022 	lsl	w2, w1, #7
     7ec:	371823e1 	tbnz	w1, #3, c68 <mt_special_activation_matvec_kernel+0x648>
     7f0:	53185c35 	lsl	w21, w1, #8
     7f4:	37100061 	tbnz	w1, #2, 800 <mt_special_activation_matvec_kernel+0x1e0>
     7f8:	f27f001f 	tst	x0, #0x2
     7fc:	1a8b12a2 	csel	w2, w21, w11, ne	// ne = any
     800:	530a2421 	lsl	w1, w1, #22
     804:	53122042 	ubfiz	w2, w2, #14, #9
     808:	5ac01021 	clz	w1, w1
     80c:	4b010121 	sub	w1, w9, w1
     810:	2a015c42 	orr	w2, w2, w1, lsl #23
     814:	53103c01 	lsl	w1, w0, #16
     818:	79404460 	ldrh	w0, [x3, #34]
     81c:	12010021 	and	w1, w1, #0x80000000
     820:	bd4004dd 	ldr	s29, [x6, #4]
     824:	4e21dbff 	scvtf	v31.4s, v31.4s
     828:	2a020021 	orr	w1, w1, w2
     82c:	1e27003e 	fmov	s30, w1
     830:	72002402 	ands	w2, w0, #0x3ff
     834:	d34a3816 	ubfx	x22, x0, #10, #5
     838:	1a9f07f5 	cset	w21, ne	// ne = any
     83c:	1e3e0b9c 	fmul	s28, s28, s30
     840:	710002df 	cmp	w22, #0x0
     844:	4eb61ede 	mov	v30.16b, v22.16b
     848:	7a400aa4 	ccmp	w21, #0x0, #0x4, eq	// eq = none
     84c:	3cc24078 	ldur	q24, [x3, #36]
     850:	4f9c93ff 	fmul	v31.4s, v31.4s, v28.s[0]
     854:	3cc3407c 	ldur	q28, [x3, #52]
     858:	ad4164b7 	ldp	q23, q25, [x5, #32]
     85c:	4e97971e 	sdot	v30.4s, v24.16b, v23.16b
     860:	4e99979e 	sdot	v30.4s, v28.16b, v25.16b
     864:	4e3fd77b 	fadd	v27.4s, v27.4s, v31.4s
     868:	54001160 	b.eq	a94 <mt_special_activation_matvec_kernel+0x474>  // b.none
     86c:	531f7855 	lsl	w21, w2, #1
     870:	37481662 	tbnz	w2, #9, b3c <mt_special_activation_matvec_kernel+0x51c>
     874:	374001a2 	tbnz	w2, #8, 8a8 <mt_special_activation_matvec_kernel+0x288>
     878:	531d7055 	lsl	w21, w2, #3
     87c:	37381c22 	tbnz	w2, #7, c00 <mt_special_activation_matvec_kernel+0x5e0>
     880:	37300142 	tbnz	w2, #6, 8a8 <mt_special_activation_matvec_kernel+0x288>
     884:	531b6855 	lsl	w21, w2, #5
     888:	37281cc2 	tbnz	w2, #5, c20 <mt_special_activation_matvec_kernel+0x600>
     88c:	372000e2 	tbnz	w2, #4, 8a8 <mt_special_activation_matvec_kernel+0x288>
     890:	53196055 	lsl	w21, w2, #7
     894:	37181e22 	tbnz	w2, #3, c58 <mt_special_activation_matvec_kernel+0x638>
     898:	53185c41 	lsl	w1, w2, #8
     89c:	37100062 	tbnz	w2, #2, 8a8 <mt_special_activation_matvec_kernel+0x288>
     8a0:	f27f001f 	tst	x0, #0x2
     8a4:	1a8b1035 	csel	w21, w1, w11, ne	// ne = any
     8a8:	530a2441 	lsl	w1, w2, #22
     8ac:	531222b5 	ubfiz	w21, w21, #14, #9
     8b0:	5ac01021 	clz	w1, w1
     8b4:	4b010121 	sub	w1, w9, w1
     8b8:	2a015ea1 	orr	w1, w21, w1, lsl #23
     8bc:	53103c00 	lsl	w0, w0, #16
     8c0:	910020c6 	add	x6, x6, #0x8
     8c4:	12010000 	and	w0, w0, #0x80000000
     8c8:	91011063 	add	x3, x3, #0x44
     8cc:	2a010000 	orr	w0, w0, w1
     8d0:	1e27001f 	fmov	s31, w0
     8d4:	4e21dbde 	scvtf	v30.4s, v30.4s
     8d8:	910100a5 	add	x5, x5, #0x40
     8dc:	1e3f0bbd 	fmul	s29, s29, s31
     8e0:	4f9d93de 	fmul	v30.4s, v30.4s, v29.s[0]
     8e4:	4e3ed75a 	fadd	v26.4s, v26.4s, v30.4s
     8e8:	eb0a00df 	cmp	x6, x10
     8ec:	54000fa0 	b.eq	ae0 <mt_special_activation_matvec_kernel+0x4c0>  // b.none
     8f0:	4eb61edf 	mov	v31.16b, v22.16b
     8f4:	79400060 	ldrh	w0, [x3]
     8f8:	3cc0207e 	ldur	q30, [x3, #2]
     8fc:	72002401 	ands	w1, w0, #0x3ff
     900:	d34a3815 	ubfx	x21, x0, #10, #5
     904:	1a9f07f6 	cset	w22, ne	// ne = any
     908:	710002bf 	cmp	w21, #0x0
     90c:	bd4000dc 	ldr	s28, [x6]
     910:	ad4074b9 	ldp	q25, q29, [x5]
     914:	4e9997df 	sdot	v31.4s, v30.16b, v25.16b
     918:	7a400ac4 	ccmp	w22, #0x0, #0x4, eq	// eq = none
     91c:	3cc1207e 	ldur	q30, [x3, #18]
     920:	4e9d97df 	sdot	v31.4s, v30.16b, v29.16b
     924:	54fff501 	b.ne	7c4 <mt_special_activation_matvec_kernel+0x1a4>  // b.any
     928:	52800002 	mov	w2, #0x0                   	// #0
     92c:	34fff755 	cbz	w21, 814 <mt_special_activation_matvec_kernel+0x1f4>
     930:	53134821 	lsl	w1, w1, #13
     934:	71007ebf 	cmp	w21, #0x1f
     938:	54000f40 	b.eq	b20 <mt_special_activation_matvec_kernel+0x500>  // b.none
     93c:	1101c2b5 	add	w21, w21, #0x70
     940:	2a155c22 	orr	w2, w1, w21, lsl #23
     944:	17ffffb4 	b	814 <mt_special_activation_matvec_kernel+0x1f4>
     948:	90000000 	adrp	x0, 0 <__stack_chk_guard>
     94c:	f9400000 	ldr	x0, [x0]
     950:	f9402fe2 	ldr	x2, [sp, #88]
     954:	f9400001 	ldr	x1, [x0]
     958:	eb010042 	subs	x2, x2, x1
     95c:	d2800001 	mov	x1, #0x0                   	// #0
     960:	54004da1 	b.ne	1314 <mt_special_activation_matvec_kernel+0xcf4>  // b.any
     964:	a9467bfd 	ldp	x29, x30, [sp, #96]
     968:	aa1303e6 	mov	x6, x19
     96c:	aa1603e5 	mov	x5, x22
     970:	aa1403e3 	mov	x3, x20
     974:	aa1803e2 	mov	x2, x24
     978:	aa1503e1 	mov	x1, x21
     97c:	a94753f3 	ldp	x19, x20, [sp, #112]
     980:	2a1703e0 	mov	w0, w23
     984:	a9485bf5 	ldp	x21, x22, [sp, #128]
     988:	a94963f7 	ldp	x23, x24, [sp, #144]
     98c:	910283ff 	add	sp, sp, #0xa0
     990:	14000000 	b	2a0 <mt_special_activation_matvec>
     994:	8b0c168c 	add	x12, x20, x12, lsl #5
     998:	d280000d 	mov	x13, #0x0                   	// #0
     99c:	5280400e 	mov	w14, #0x200                 	// #512
     9a0:	52800e0b 	mov	w11, #0x70                  	// #112
     9a4:	4f00041d 	movi	v29.4s, #0x0
     9a8:	aa0403ea 	mov	x10, x4
     9ac:	8b0d02a5 	add	x5, x21, x13
     9b0:	aa1403e3 	mov	x3, x20
     9b4:	14000022 	b	a3c <mt_special_activation_matvec_kernel+0x41c>
     9b8:	531f7822 	lsl	w2, w1, #1
     9bc:	37480b81 	tbnz	w1, #9, b2c <mt_special_activation_matvec_kernel+0x50c>
     9c0:	374001a1 	tbnz	w1, #8, 9f4 <mt_special_activation_matvec_kernel+0x3d4>
     9c4:	531d7022 	lsl	w2, w1, #3
     9c8:	37381241 	tbnz	w1, #7, c10 <mt_special_activation_matvec_kernel+0x5f0>
     9cc:	37300141 	tbnz	w1, #6, 9f4 <mt_special_activation_matvec_kernel+0x3d4>
     9d0:	531b6822 	lsl	w2, w1, #5
     9d4:	37281221 	tbnz	w1, #5, c18 <mt_special_activation_matvec_kernel+0x5f8>
     9d8:	372000e1 	tbnz	w1, #4, 9f4 <mt_special_activation_matvec_kernel+0x3d4>
     9dc:	53196022 	lsl	w2, w1, #7
     9e0:	37181401 	tbnz	w1, #3, c60 <mt_special_activation_matvec_kernel+0x640>
     9e4:	53185c26 	lsl	w6, w1, #8
     9e8:	37100061 	tbnz	w1, #2, 9f4 <mt_special_activation_matvec_kernel+0x3d4>
     9ec:	f27f001f 	tst	x0, #0x2
     9f0:	1a8e10c2 	csel	w2, w6, w14, ne	// ne = any
     9f4:	530a2421 	lsl	w1, w1, #22
     9f8:	53122042 	ubfiz	w2, w2, #14, #9
     9fc:	5ac01021 	clz	w1, w1
     a00:	4b010161 	sub	w1, w11, w1
     a04:	2a015c42 	orr	w2, w2, w1, lsl #23
     a08:	53103c00 	lsl	w0, w0, #16
     a0c:	91008063 	add	x3, x3, #0x20
     a10:	12010000 	and	w0, w0, #0x80000000
     a14:	9100114a 	add	x10, x10, #0x4
     a18:	2a020000 	orr	w0, w0, w2
     a1c:	1e27001c 	fmov	s28, w0
     a20:	4e21dbff 	scvtf	v31.4s, v31.4s
     a24:	910088a5 	add	x5, x5, #0x22
     a28:	1e3c0bde 	fmul	s30, s30, s28
     a2c:	4f9e93ff 	fmul	v31.4s, v31.4s, v30.s[0]
     a30:	4e3fd7bd 	fadd	v29.4s, v29.4s, v31.4s
     a34:	eb0c007f 	cmp	x3, x12
     a38:	54000420 	b.eq	abc <mt_special_activation_matvec_kernel+0x49c>  // b.none
     a3c:	4f00041f 	movi	v31.4s, #0x0
     a40:	794000a0 	ldrh	w0, [x5]
     a44:	3cc020bc 	ldur	q28, [x5, #2]
     a48:	72002401 	ands	w1, w0, #0x3ff
     a4c:	d34a3806 	ubfx	x6, x0, #10, #5
     a50:	1a9f07e9 	cset	w9, ne	// ne = any
     a54:	710000df 	cmp	w6, #0x0
     a58:	bd40015e 	ldr	s30, [x10]
     a5c:	ad406c7a 	ldp	q26, q27, [x3]
     a60:	4e9a979f 	sdot	v31.4s, v28.16b, v26.16b
     a64:	7a400924 	ccmp	w9, #0x0, #0x4, eq	// eq = none
     a68:	3cc120bc 	ldur	q28, [x5, #18]
     a6c:	4e9b979f 	sdot	v31.4s, v28.16b, v27.16b
     a70:	54fffa41 	b.ne	9b8 <mt_special_activation_matvec_kernel+0x398>  // b.any
     a74:	52800002 	mov	w2, #0x0                   	// #0
     a78:	34fffc86 	cbz	w6, a08 <mt_special_activation_matvec_kernel+0x3e8>
     a7c:	53134821 	lsl	w1, w1, #13
     a80:	71007cdf 	cmp	w6, #0x1f
     a84:	54000480 	b.eq	b14 <mt_special_activation_matvec_kernel+0x4f4>  // b.none
     a88:	1101c0c6 	add	w6, w6, #0x70
     a8c:	2a065c22 	orr	w2, w1, w6, lsl #23
     a90:	17ffffde 	b	a08 <mt_special_activation_matvec_kernel+0x3e8>
     a94:	52800001 	mov	w1, #0x0                   	// #0
     a98:	34fff136 	cbz	w22, 8bc <mt_special_activation_matvec_kernel+0x29c>
     a9c:	53134842 	lsl	w2, w2, #13
     aa0:	1101c2c1 	add	w1, w22, #0x70
     aa4:	2a155855 	orr	w21, w2, w21, lsl #22
     aa8:	71007edf 	cmp	w22, #0x1f
     aac:	32091eb5 	orr	w21, w21, #0x7f800000
     ab0:	2a015c41 	orr	w1, w2, w1, lsl #23
     ab4:	1a951021 	csel	w1, w1, w21, ne	// ne = any
     ab8:	17ffff81 	b	8bc <mt_special_activation_matvec_kernel+0x29c>
     abc:	6e3dd7bd 	faddp	v29.4s, v29.4s, v29.4s
     ac0:	8b1001ad 	add	x13, x13, x16
     ac4:	6e3dd7bd 	faddp	v29.4s, v29.4s, v29.4s
     ac8:	bc287a7d 	str	s29, [x19, x8, lsl #2]
     acc:	91000508 	add	x8, x8, #0x1
     ad0:	eb0800ff 	cmp	x7, x8
     ad4:	54fff68c 	b.gt	9a4 <mt_special_activation_matvec_kernel+0x384>
     ad8:	52800000 	mov	w0, #0x0                   	// #0
     adc:	17fffef5 	b	6b0 <mt_special_activation_matvec_kernel+0x90>
     ae0:	4eba1f5d 	mov	v29.16b, v26.16b
     ae4:	eb0f019f 	cmp	x12, x15
     ae8:	540002ec 	b.gt	b44 <mt_special_activation_matvec_kernel+0x524>
     aec:	4e3dd77b 	fadd	v27.4s, v27.4s, v29.4s
     af0:	8b1001ad 	add	x13, x13, x16
     af4:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
     af8:	6e3bd77b 	faddp	v27.4s, v27.4s, v27.4s
     afc:	bc287a7b 	str	s27, [x19, x8, lsl #2]
     b00:	91000508 	add	x8, x8, #0x1
     b04:	eb0800ff 	cmp	x7, x8
     b08:	54ffe4cc 	b.gt	7a0 <mt_special_activation_matvec_kernel+0x180>
     b0c:	52800000 	mov	w0, #0x0                   	// #0
     b10:	17fffee8 	b	6b0 <mt_special_activation_matvec_kernel+0x90>
     b14:	2a095829 	orr	w9, w1, w9, lsl #22
     b18:	32091d22 	orr	w2, w9, #0x7f800000
     b1c:	17ffffbb 	b	a08 <mt_special_activation_matvec_kernel+0x3e8>
     b20:	2a165836 	orr	w22, w1, w22, lsl #22
     b24:	32091ec2 	orr	w2, w22, #0x7f800000
     b28:	17ffff3b 	b	814 <mt_special_activation_matvec_kernel+0x1f4>
     b2c:	2a0103e2 	mov	w2, w1
     b30:	17ffffb1 	b	9f4 <mt_special_activation_matvec_kernel+0x3d4>
     b34:	2a0103e2 	mov	w2, w1
     b38:	17ffff32 	b	800 <mt_special_activation_matvec_kernel+0x1e0>
     b3c:	2a0203f5 	mov	w21, w2
     b40:	17ffff5a 	b	8a8 <mt_special_activation_matvec_kernel+0x288>
     b44:	8b1209a2 	add	x2, x13, x18, lsl #2
     b48:	aa1103e3 	mov	x3, x17
     b4c:	aa0e03f5 	mov	x21, x14
     b50:	4eb61edf 	mov	v31.16b, v22.16b
     b54:	79400040 	ldrh	w0, [x2]
     b58:	3cc0205a 	ldur	q26, [x2, #2]
     b5c:	72002401 	ands	w1, w0, #0x3ff
     b60:	d34a3806 	ubfx	x6, x0, #10, #5
     b64:	1a9f07e5 	cset	w5, ne	// ne = any
     b68:	710000df 	cmp	w6, #0x0
     b6c:	bd4002be 	ldr	s30, [x21]
     b70:	ad406478 	ldp	q24, q25, [x3]
     b74:	4e98975f 	sdot	v31.4s, v26.16b, v24.16b
     b78:	7a4008a4 	ccmp	w5, #0x0, #0x4, eq	// eq = none
     b7c:	3cc1205a 	ldur	q26, [x2, #18]
     b80:	4e99975f 	sdot	v31.4s, v26.16b, v25.16b
     b84:	54000560 	b.eq	c30 <mt_special_activation_matvec_kernel+0x610>  // b.none
     b88:	531f7822 	lsl	w2, w1, #1
     b8c:	37483901 	tbnz	w1, #9, 12ac <mt_special_activation_matvec_kernel+0xc8c>
     b90:	374001c1 	tbnz	w1, #8, bc8 <mt_special_activation_matvec_kernel+0x5a8>
     b94:	531d7022 	lsl	w2, w1, #3
     b98:	37383961 	tbnz	w1, #7, 12c4 <mt_special_activation_matvec_kernel+0xca4>
     b9c:	37300161 	tbnz	w1, #6, bc8 <mt_special_activation_matvec_kernel+0x5a8>
     ba0:	531b6822 	lsl	w2, w1, #5
     ba4:	37283981 	tbnz	w1, #5, 12d4 <mt_special_activation_matvec_kernel+0xcb4>
     ba8:	37200101 	tbnz	w1, #4, bc8 <mt_special_activation_matvec_kernel+0x5a8>
     bac:	53196022 	lsl	w2, w1, #7
     bb0:	37183a61 	tbnz	w1, #3, 12fc <mt_special_activation_matvec_kernel+0xcdc>
     bb4:	53185c23 	lsl	w3, w1, #8
     bb8:	37100081 	tbnz	w1, #2, bc8 <mt_special_activation_matvec_kernel+0x5a8>
     bbc:	f27f001f 	tst	x0, #0x2
     bc0:	52804002 	mov	w2, #0x200                 	// #512
     bc4:	1a821062 	csel	w2, w3, w2, ne	// ne = any
     bc8:	530a2421 	lsl	w1, w1, #22
     bcc:	53122042 	ubfiz	w2, w2, #14, #9
     bd0:	5ac01021 	clz	w1, w1
     bd4:	4b010121 	sub	w1, w9, w1
     bd8:	2a015c42 	orr	w2, w2, w1, lsl #23
     bdc:	4e21dbff 	scvtf	v31.4s, v31.4s
     be0:	53103c00 	lsl	w0, w0, #16
     be4:	12010000 	and	w0, w0, #0x80000000
     be8:	2a020000 	orr	w0, w0, w2
     bec:	1e27001a 	fmov	s26, w0
     bf0:	1e3a0bde 	fmul	s30, s30, s26
     bf4:	4f9e93ff 	fmul	v31.4s, v31.4s, v30.s[0]
     bf8:	4e3fd77b 	fadd	v27.4s, v27.4s, v31.4s
     bfc:	17ffffbc 	b	aec <mt_special_activation_matvec_kernel+0x4cc>
     c00:	531e7455 	lsl	w21, w2, #2
     c04:	17ffff29 	b	8a8 <mt_special_activation_matvec_kernel+0x288>
     c08:	531e7422 	lsl	w2, w1, #2
     c0c:	17fffefd 	b	800 <mt_special_activation_matvec_kernel+0x1e0>
     c10:	531e7422 	lsl	w2, w1, #2
     c14:	17ffff78 	b	9f4 <mt_special_activation_matvec_kernel+0x3d4>
     c18:	531c6c22 	lsl	w2, w1, #4
     c1c:	17ffff76 	b	9f4 <mt_special_activation_matvec_kernel+0x3d4>
     c20:	531c6c55 	lsl	w21, w2, #4
     c24:	17ffff21 	b	8a8 <mt_special_activation_matvec_kernel+0x288>
     c28:	531c6c22 	lsl	w2, w1, #4
     c2c:	17fffef5 	b	800 <mt_special_activation_matvec_kernel+0x1e0>
     c30:	52800002 	mov	w2, #0x0                   	// #0
     c34:	34fffd46 	cbz	w6, bdc <mt_special_activation_matvec_kernel+0x5bc>
     c38:	53134821 	lsl	w1, w1, #13
     c3c:	1101c0c2 	add	w2, w6, #0x70
     c40:	2a055823 	orr	w3, w1, w5, lsl #22
     c44:	71007cdf 	cmp	w6, #0x1f
     c48:	32091c63 	orr	w3, w3, #0x7f800000
     c4c:	2a025c22 	orr	w2, w1, w2, lsl #23
     c50:	1a831042 	csel	w2, w2, w3, ne	// ne = any
     c54:	17ffffe2 	b	bdc <mt_special_activation_matvec_kernel+0x5bc>
     c58:	531a6455 	lsl	w21, w2, #6
     c5c:	17ffff13 	b	8a8 <mt_special_activation_matvec_kernel+0x288>
     c60:	531a6422 	lsl	w2, w1, #6
     c64:	17ffff64 	b	9f4 <mt_special_activation_matvec_kernel+0x3d4>
     c68:	531a6422 	lsl	w2, w1, #6
     c6c:	17fffee5 	b	800 <mt_special_activation_matvec_kernel+0x1e0>
     c70:	aa1503ed 	mov	x13, x21
     c74:	710016ff 	cmp	w23, #0x5
     c78:	54ffd1a1 	b.ne	6ac <mt_special_activation_matvec_kernel+0x8c>  // b.any
     c7c:	4f000417 	movi	v23.4s, #0x0
     c80:	d341fd80 	lsr	x0, x12, #1
     c84:	8b000c83 	add	x3, x4, x0, lsl #3
     c88:	d37ff806 	lsl	x6, x0, #1
     c8c:	8b00100a 	add	x10, x0, x0, lsl #4
     c90:	8b001a89 	add	x9, x20, x0, lsl #6
     c94:	aa0303e5 	mov	x5, x3
     c98:	aa0d03e0 	mov	x0, x13
     c9c:	f100059f 	cmp	x12, #0x1
     ca0:	54002de0 	b.eq	125c <mt_special_activation_matvec_kernel+0xc3c>  // b.none
     ca4:	4f000415 	movi	v21.4s, #0x0
     ca8:	aa0403e2 	mov	x2, x4
     cac:	aa1403e1 	mov	x1, x20
     cb0:	aa0d03e0 	mov	x0, x13
     cb4:	4eb51eb6 	mov	v22.16b, v21.16b
     cb8:	d503201f 	nop
     cbc:	d503201f 	nop
     cc0:	7d40441d 	ldr	h29, [x0, #34]
     cc4:	91011000 	add	x0, x0, #0x44
     cc8:	2cc17c5a 	ldp	s26, s31, [x2], #8
     ccc:	1ee243bd 	fcvt	s29, h29
     cd0:	7c5bc01c 	ldur	h28, [x0, #-68]
     cd4:	4eb71efe 	mov	v30.16b, v23.16b
     cd8:	3cdbe019 	ldur	q25, [x0, #-66]
     cdc:	1ee2439c 	fcvt	s28, h28
     ce0:	1e3f0bbd 	fmul	s29, s29, s31
     ce4:	3cdce01f 	ldur	q31, [x0, #-50]
     ce8:	ad406c38 	ldp	q24, q27, [x1]
     cec:	4e98973e 	sdot	v30.4s, v25.16b, v24.16b
     cf0:	4e9b97fe 	sdot	v30.4s, v31.16b, v27.16b
     cf4:	1e3a0b9c 	fmul	s28, s28, s26
     cf8:	4eb71eff 	mov	v31.16b, v23.16b
     cfc:	3cde001b 	ldur	q27, [x0, #-32]
     d00:	ad416839 	ldp	q25, q26, [x1, #32]
     d04:	4e99977f 	sdot	v31.4s, v27.16b, v25.16b
     d08:	91010021 	add	x1, x1, #0x40
     d0c:	3cdf001b 	ldur	q27, [x0, #-16]
     d10:	4e9a977f 	sdot	v31.4s, v27.16b, v26.16b
     d14:	4e21dbde 	scvtf	v30.4s, v30.4s
     d18:	4e21dbff 	scvtf	v31.4s, v31.4s
     d1c:	4f9c93de 	fmul	v30.4s, v30.4s, v28.s[0]
     d20:	4f9d93ff 	fmul	v31.4s, v31.4s, v29.s[0]
     d24:	4e3ed6d6 	fadd	v22.4s, v22.4s, v30.4s
     d28:	4e3fd6b5 	fadd	v21.4s, v21.4s, v31.4s
     d2c:	eb03005f 	cmp	x2, x3
     d30:	54fffc81 	b.ne	cc0 <mt_special_activation_matvec_kernel+0x6a0>  // b.any
     d34:	eb06019f 	cmp	x12, x6
     d38:	5400014c 	b.gt	d60 <mt_special_activation_matvec_kernel+0x740>
     d3c:	4e35d6d6 	fadd	v22.4s, v22.4s, v21.4s
     d40:	6e36d6d6 	faddp	v22.4s, v22.4s, v22.4s
     d44:	6e36d6d6 	faddp	v22.4s, v22.4s, v22.4s
     d48:	bc287a76 	str	s22, [x19, x8, lsl #2]
     d4c:	91000508 	add	x8, x8, #0x1
     d50:	eb0800ff 	cmp	x7, x8
     d54:	54ffec2d 	b.le	ad8 <mt_special_activation_matvec_kernel+0x4b8>
     d58:	8b1001ad 	add	x13, x13, x16
     d5c:	17ffffd2 	b	ca4 <mt_special_activation_matvec_kernel+0x684>
     d60:	8b0a09a0 	add	x0, x13, x10, lsl #2
     d64:	aa0903e1 	mov	x1, x9
     d68:	aa0503e2 	mov	x2, x5
     d6c:	7d40001e 	ldr	h30, [x0]
     d70:	8b1001ad 	add	x13, x13, x16
     d74:	4eb71eff 	mov	v31.16b, v23.16b
     d78:	bd40005d 	ldr	s29, [x2]
     d7c:	3cc0201b 	ldur	q27, [x0, #2]
     d80:	1ee243de 	fcvt	s30, h30
     d84:	ad40703a 	ldp	q26, q28, [x1]
     d88:	4e9a977f 	sdot	v31.4s, v27.16b, v26.16b
     d8c:	1e3d0bde 	fmul	s30, s30, s29
     d90:	3cc1201d 	ldur	q29, [x0, #18]
     d94:	4e9c97bf 	sdot	v31.4s, v29.16b, v28.16b
     d98:	4e21dbff 	scvtf	v31.4s, v31.4s
     d9c:	4f9e93ff 	fmul	v31.4s, v31.4s, v30.s[0]
     da0:	4e36d7ff 	fadd	v31.4s, v31.4s, v22.4s
     da4:	4e35d7ff 	fadd	v31.4s, v31.4s, v21.4s
     da8:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
     dac:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
     db0:	bc287a7f 	str	s31, [x19, x8, lsl #2]
     db4:	91000508 	add	x8, x8, #0x1
     db8:	eb0800ff 	cmp	x7, x8
     dbc:	54fff6ec 	b.gt	c98 <mt_special_activation_matvec_kernel+0x678>
     dc0:	52800000 	mov	w0, #0x0                   	// #0
     dc4:	17fffe3b 	b	6b0 <mt_special_activation_matvec_kernel+0x90>
     dc8:	d342fd9e 	lsr	x30, x12, #2
     dcc:	aa1503ed 	mov	x13, x21
     dd0:	4f000418 	movi	v24.4s, #0x0
     dd4:	d2800012 	mov	x18, #0x0                   	// #0
     dd8:	4f000419 	movi	v25.4s, #0x0
     ddc:	8b1e108f 	add	x15, x4, x30, lsl #4
     de0:	d37ef7de 	lsl	x30, x30, #2
     de4:	52800e0e 	mov	w14, #0x70                  	// #112
     de8:	52804011 	mov	w17, #0x200                 	// #512
     dec:	ad00e3f8 	stp	q24, q24, [sp, #16]
     df0:	ad01e3f8 	stp	q24, q24, [sp, #48]
     df4:	f1000d9f 	cmp	x12, #0x3
     df8:	540023cd 	b.le	1270 <mt_special_activation_matvec_kernel+0xc50>
     dfc:	aa1403e3 	mov	x3, x20
     e00:	aa0403eb 	mov	x11, x4
     e04:	aa0d03e6 	mov	x6, x13
     e08:	910043ea 	add	x10, sp, #0x10
     e0c:	aa0303e9 	mov	x9, x3
     e10:	aa0603e5 	mov	x5, x6
     e14:	d2800008 	mov	x8, #0x0                   	// #0
     e18:	4eb91f3f 	mov	v31.16b, v25.16b
     e1c:	794000a0 	ldrh	w0, [x5]
     e20:	3cc020bc 	ldur	q28, [x5, #2]
     e24:	72002401 	ands	w1, w0, #0x3ff
     e28:	d34a3816 	ubfx	x22, x0, #10, #5
     e2c:	1a9f07f5 	cset	w21, ne	// ne = any
     e30:	710002df 	cmp	w22, #0x0
     e34:	bc68797e 	ldr	s30, [x11, x8, lsl #2]
     e38:	3dc0015d 	ldr	q29, [x10]
     e3c:	7a400aa4 	ccmp	w21, #0x0, #0x4, eq	// eq = none
     e40:	ad406d3a 	ldp	q26, q27, [x9]
     e44:	4e9a979f 	sdot	v31.4s, v28.16b, v26.16b
     e48:	3cc120bc 	ldur	q28, [x5, #18]
     e4c:	4e9b979f 	sdot	v31.4s, v28.16b, v27.16b
     e50:	54001a40 	b.eq	1198 <mt_special_activation_matvec_kernel+0xb78>  // b.none
     e54:	531f7822 	lsl	w2, w1, #1
     e58:	37481b41 	tbnz	w1, #9, 11c0 <mt_special_activation_matvec_kernel+0xba0>
     e5c:	374001a1 	tbnz	w1, #8, e90 <mt_special_activation_matvec_kernel+0x870>
     e60:	531d7022 	lsl	w2, w1, #3
     e64:	37381b21 	tbnz	w1, #7, 11c8 <mt_special_activation_matvec_kernel+0xba8>
     e68:	37300141 	tbnz	w1, #6, e90 <mt_special_activation_matvec_kernel+0x870>
     e6c:	531b6822 	lsl	w2, w1, #5
     e70:	37281b01 	tbnz	w1, #5, 11d0 <mt_special_activation_matvec_kernel+0xbb0>
     e74:	372000e1 	tbnz	w1, #4, e90 <mt_special_activation_matvec_kernel+0x870>
     e78:	53196022 	lsl	w2, w1, #7
     e7c:	37181ae1 	tbnz	w1, #3, 11d8 <mt_special_activation_matvec_kernel+0xbb8>
     e80:	53185c35 	lsl	w21, w1, #8
     e84:	37100061 	tbnz	w1, #2, e90 <mt_special_activation_matvec_kernel+0x870>
     e88:	f27f001f 	tst	x0, #0x2
     e8c:	1a9112a2 	csel	w2, w21, w17, ne	// ne = any
     e90:	530a2421 	lsl	w1, w1, #22
     e94:	53122042 	ubfiz	w2, w2, #14, #9
     e98:	5ac01021 	clz	w1, w1
     e9c:	4b0101c1 	sub	w1, w14, w1
     ea0:	2a015c42 	orr	w2, w2, w1, lsl #23
     ea4:	53103c00 	lsl	w0, w0, #16
     ea8:	91000508 	add	x8, x8, #0x1
     eac:	12010000 	and	w0, w0, #0x80000000
     eb0:	910088a5 	add	x5, x5, #0x22
     eb4:	2a020000 	orr	w0, w0, w2
     eb8:	1e27001c 	fmov	s28, w0
     ebc:	4e21dbff 	scvtf	v31.4s, v31.4s
     ec0:	91008129 	add	x9, x9, #0x20
     ec4:	1e3c0bde 	fmul	s30, s30, s28
     ec8:	4f9e93ff 	fmul	v31.4s, v31.4s, v30.s[0]
     ecc:	4e3dd7ff 	fadd	v31.4s, v31.4s, v29.4s
     ed0:	3c81055f 	str	q31, [x10], #16
     ed4:	f100111f 	cmp	x8, #0x4
     ed8:	54fffa01 	b.ne	e18 <mt_special_activation_matvec_kernel+0x7f8>  // b.any
     edc:	9100416b 	add	x11, x11, #0x10
     ee0:	910220c6 	add	x6, x6, #0x88
     ee4:	91020063 	add	x3, x3, #0x80
     ee8:	eb0f017f 	cmp	x11, x15
     eec:	54fff8e1 	b.ne	e08 <mt_special_activation_matvec_kernel+0x7e8>  // b.any
     ef0:	3dc007ff 	ldr	q31, [sp, #16]
     ef4:	aa1e03e2 	mov	x2, x30
     ef8:	eb1e019f 	cmp	x12, x30
     efc:	5400132d 	b.le	1160 <mt_special_activation_matvec_kernel+0xb40>
     f00:	8b021043 	add	x3, x2, x2, lsl #4
     f04:	d37be845 	lsl	x5, x2, #5
     f08:	4eb91f3e 	mov	v30.16b, v25.16b
     f0c:	8b05028b 	add	x11, x20, x5
     f10:	d37ff866 	lsl	x6, x3, #1
     f14:	8b0305a3 	add	x3, x13, x3, lsl #1
     f18:	d37ef448 	lsl	x8, x2, #2
     f1c:	3ce56a9c 	ldr	q28, [x20, x5]
     f20:	786669a0 	ldrh	w0, [x13, x6]
     f24:	3cc0207d 	ldur	q29, [x3, #2]
     f28:	4e9c97be 	sdot	v30.4s, v29.16b, v28.16b
     f2c:	72002401 	ands	w1, w0, #0x3ff
     f30:	d34a3809 	ubfx	x9, x0, #10, #5
     f34:	1a9f07ea 	cset	w10, ne	// ne = any
     f38:	7100013f 	cmp	w9, #0x0
     f3c:	bc68689d 	ldr	s29, [x4, x8]
     f40:	3dc0057b 	ldr	q27, [x11, #16]
     f44:	7a400944 	ccmp	w10, #0x0, #0x4, eq	// eq = none
     f48:	3cc1207c 	ldur	q28, [x3, #18]
     f4c:	4e9b979e 	sdot	v30.4s, v28.16b, v27.16b
     f50:	54001480 	b.eq	11e0 <mt_special_activation_matvec_kernel+0xbc0>  // b.none
     f54:	531f7823 	lsl	w3, w1, #1
     f58:	37481981 	tbnz	w1, #9, 1288 <mt_special_activation_matvec_kernel+0xc68>
     f5c:	374001a1 	tbnz	w1, #8, f90 <mt_special_activation_matvec_kernel+0x970>
     f60:	531d7023 	lsl	w3, w1, #3
     f64:	373819c1 	tbnz	w1, #7, 129c <mt_special_activation_matvec_kernel+0xc7c>
     f68:	37300141 	tbnz	w1, #6, f90 <mt_special_activation_matvec_kernel+0x970>
     f6c:	531b6823 	lsl	w3, w1, #5
     f70:	37281a21 	tbnz	w1, #5, 12b4 <mt_special_activation_matvec_kernel+0xc94>
     f74:	372000e1 	tbnz	w1, #4, f90 <mt_special_activation_matvec_kernel+0x970>
     f78:	53196023 	lsl	w3, w1, #7
     f7c:	37181b01 	tbnz	w1, #3, 12dc <mt_special_activation_matvec_kernel+0xcbc>
     f80:	53185c29 	lsl	w9, w1, #8
     f84:	37100061 	tbnz	w1, #2, f90 <mt_special_activation_matvec_kernel+0x970>
     f88:	f27f001f 	tst	x0, #0x2
     f8c:	1a911123 	csel	w3, w9, w17, ne	// ne = any
     f90:	530a2421 	lsl	w1, w1, #22
     f94:	53122063 	ubfiz	w3, w3, #14, #9
     f98:	5ac01021 	clz	w1, w1
     f9c:	4b0101c1 	sub	w1, w14, w1
     fa0:	2a015c63 	orr	w3, w3, w1, lsl #23
     fa4:	4e21dbde 	scvtf	v30.4s, v30.4s
     fa8:	53103c00 	lsl	w0, w0, #16
     fac:	12010000 	and	w0, w0, #0x80000000
     fb0:	2a030000 	orr	w0, w0, w3
     fb4:	1e27001c 	fmov	s28, w0
     fb8:	91000440 	add	x0, x2, #0x1
     fbc:	1e3c0bbd 	fmul	s29, s29, s28
     fc0:	4f9d93de 	fmul	v30.4s, v30.4s, v29.s[0]
     fc4:	4e3ed7ff 	fadd	v31.4s, v31.4s, v30.4s
     fc8:	eb00019f 	cmp	x12, x0
     fcc:	54000cad 	b.le	1160 <mt_special_activation_matvec_kernel+0xb40>
     fd0:	910088c0 	add	x0, x6, #0x22
     fd4:	910080a1 	add	x1, x5, #0x20
     fd8:	8b0001a3 	add	x3, x13, x0
     fdc:	8b01028b 	add	x11, x20, x1
     fe0:	4eb91f3e 	mov	v30.16b, v25.16b
     fe4:	8b080088 	add	x8, x4, x8
     fe8:	786069a0 	ldrh	w0, [x13, x0]
     fec:	3ce16a9b 	ldr	q27, [x20, x1]
     ff0:	72002401 	ands	w1, w0, #0x3ff
     ff4:	d34a3809 	ubfx	x9, x0, #10, #5
     ff8:	1a9f07ea 	cset	w10, ne	// ne = any
     ffc:	3cc0207c 	ldur	q28, [x3, #2]
    1000:	4e9b979e 	sdot	v30.4s, v28.16b, v27.16b
    1004:	7100013f 	cmp	w9, #0x0
    1008:	bd40051d 	ldr	s29, [x8, #4]
    100c:	7a400944 	ccmp	w10, #0x0, #0x4, eq	// eq = none
    1010:	3dc0057b 	ldr	q27, [x11, #16]
    1014:	3cc1207c 	ldur	q28, [x3, #18]
    1018:	4e9b979e 	sdot	v30.4s, v28.16b, v27.16b
    101c:	54000f20 	b.eq	1200 <mt_special_activation_matvec_kernel+0xbe0>  // b.none
    1020:	531f7823 	lsl	w3, w1, #1
    1024:	37481401 	tbnz	w1, #9, 12a4 <mt_special_activation_matvec_kernel+0xc84>
    1028:	374001c1 	tbnz	w1, #8, 1060 <mt_special_activation_matvec_kernel+0xa40>
    102c:	531d7023 	lsl	w3, w1, #3
    1030:	37381461 	tbnz	w1, #7, 12bc <mt_special_activation_matvec_kernel+0xc9c>
    1034:	37300161 	tbnz	w1, #6, 1060 <mt_special_activation_matvec_kernel+0xa40>
    1038:	531b6823 	lsl	w3, w1, #5
    103c:	37281481 	tbnz	w1, #5, 12cc <mt_special_activation_matvec_kernel+0xcac>
    1040:	37200101 	tbnz	w1, #4, 1060 <mt_special_activation_matvec_kernel+0xa40>
    1044:	53196023 	lsl	w3, w1, #7
    1048:	371815e1 	tbnz	w1, #3, 1304 <mt_special_activation_matvec_kernel+0xce4>
    104c:	53185c29 	lsl	w9, w1, #8
    1050:	37100081 	tbnz	w1, #2, 1060 <mt_special_activation_matvec_kernel+0xa40>
    1054:	f27f001f 	tst	x0, #0x2
    1058:	52804003 	mov	w3, #0x200                 	// #512
    105c:	1a831123 	csel	w3, w9, w3, ne	// ne = any
    1060:	530a2421 	lsl	w1, w1, #22
    1064:	53122063 	ubfiz	w3, w3, #14, #9
    1068:	5ac01021 	clz	w1, w1
    106c:	4b0101c1 	sub	w1, w14, w1
    1070:	2a015c63 	orr	w3, w3, w1, lsl #23
    1074:	53103c00 	lsl	w0, w0, #16
    1078:	91000842 	add	x2, x2, #0x2
    107c:	4e21dbde 	scvtf	v30.4s, v30.4s
    1080:	12010000 	and	w0, w0, #0x80000000
    1084:	2a030000 	orr	w0, w0, w3
    1088:	1e27001c 	fmov	s28, w0
    108c:	1e3c0bbd 	fmul	s29, s29, s28
    1090:	4f9d93de 	fmul	v30.4s, v30.4s, v29.s[0]
    1094:	4e3ed7ff 	fadd	v31.4s, v31.4s, v30.4s
    1098:	eb02019f 	cmp	x12, x2
    109c:	5400062d 	b.le	1160 <mt_special_activation_matvec_kernel+0xb40>
    10a0:	910110c6 	add	x6, x6, #0x44
    10a4:	910100a5 	add	x5, x5, #0x40
    10a8:	8b0601a2 	add	x2, x13, x6
    10ac:	8b050289 	add	x9, x20, x5
    10b0:	4eb91f3e 	mov	v30.16b, v25.16b
    10b4:	bd40091d 	ldr	s29, [x8, #8]
    10b8:	786669a0 	ldrh	w0, [x13, x6]
    10bc:	3ce56a9b 	ldr	q27, [x20, x5]
    10c0:	72002401 	ands	w1, w0, #0x3ff
    10c4:	d34a3805 	ubfx	x5, x0, #10, #5
    10c8:	1a9f07e3 	cset	w3, ne	// ne = any
    10cc:	3cc0205c 	ldur	q28, [x2, #2]
    10d0:	4e9b979e 	sdot	v30.4s, v28.16b, v27.16b
    10d4:	710000bf 	cmp	w5, #0x0
    10d8:	3dc0053b 	ldr	q27, [x9, #16]
    10dc:	7a400864 	ccmp	w3, #0x0, #0x4, eq	// eq = none
    10e0:	3cc1205c 	ldur	q28, [x2, #18]
    10e4:	4e9b979e 	sdot	v30.4s, v28.16b, v27.16b
    10e8:	540009c0 	b.eq	1220 <mt_special_activation_matvec_kernel+0xc00>  // b.none
    10ec:	531f7822 	lsl	w2, w1, #1
    10f0:	37480fa1 	tbnz	w1, #9, 12e4 <mt_special_activation_matvec_kernel+0xcc4>
    10f4:	374001c1 	tbnz	w1, #8, 112c <mt_special_activation_matvec_kernel+0xb0c>
    10f8:	531d7022 	lsl	w2, w1, #3
    10fc:	37380f81 	tbnz	w1, #7, 12ec <mt_special_activation_matvec_kernel+0xccc>
    1100:	37300161 	tbnz	w1, #6, 112c <mt_special_activation_matvec_kernel+0xb0c>
    1104:	531b6822 	lsl	w2, w1, #5
    1108:	37280f61 	tbnz	w1, #5, 12f4 <mt_special_activation_matvec_kernel+0xcd4>
    110c:	37200101 	tbnz	w1, #4, 112c <mt_special_activation_matvec_kernel+0xb0c>
    1110:	53196022 	lsl	w2, w1, #7
    1114:	37180fc1 	tbnz	w1, #3, 130c <mt_special_activation_matvec_kernel+0xcec>
    1118:	53185c23 	lsl	w3, w1, #8
    111c:	37100081 	tbnz	w1, #2, 112c <mt_special_activation_matvec_kernel+0xb0c>
    1120:	f27f001f 	tst	x0, #0x2
    1124:	52804002 	mov	w2, #0x200                 	// #512
    1128:	1a821062 	csel	w2, w3, w2, ne	// ne = any
    112c:	530a2421 	lsl	w1, w1, #22
    1130:	53122042 	ubfiz	w2, w2, #14, #9
    1134:	5ac01021 	clz	w1, w1
    1138:	4b0101c1 	sub	w1, w14, w1
    113c:	2a015c42 	orr	w2, w2, w1, lsl #23
    1140:	4e21dbde 	scvtf	v30.4s, v30.4s
    1144:	53103c00 	lsl	w0, w0, #16
    1148:	12010000 	and	w0, w0, #0x80000000
    114c:	2a020000 	orr	w0, w0, w2
    1150:	1e27001c 	fmov	s28, w0
    1154:	1e3c0bbd 	fmul	s29, s29, s28
    1158:	4f9d93de 	fmul	v30.4s, v30.4s, v29.s[0]
    115c:	4e3ed7ff 	fadd	v31.4s, v31.4s, v30.4s
    1160:	ad4177fe 	ldp	q30, q29, [sp, #32]
    1164:	8b1001ad 	add	x13, x13, x16
    1168:	4e3ed7ff 	fadd	v31.4s, v31.4s, v30.4s
    116c:	3dc013fe 	ldr	q30, [sp, #64]
    1170:	4e3dd7ff 	fadd	v31.4s, v31.4s, v29.4s
    1174:	4e3ed7ff 	fadd	v31.4s, v31.4s, v30.4s
    1178:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
    117c:	6e3fd7ff 	faddp	v31.4s, v31.4s, v31.4s
    1180:	bc327a7f 	str	s31, [x19, x18, lsl #2]
    1184:	91000652 	add	x18, x18, #0x1
    1188:	eb1200ff 	cmp	x7, x18
    118c:	54ffe30c 	b.gt	dec <mt_special_activation_matvec_kernel+0x7cc>
    1190:	52800000 	mov	w0, #0x0                   	// #0
    1194:	17fffd47 	b	6b0 <mt_special_activation_matvec_kernel+0x90>
    1198:	52800002 	mov	w2, #0x0                   	// #0
    119c:	34ffe856 	cbz	w22, ea4 <mt_special_activation_matvec_kernel+0x884>
    11a0:	53134821 	lsl	w1, w1, #13
    11a4:	1101c2c2 	add	w2, w22, #0x70
    11a8:	2a155835 	orr	w21, w1, w21, lsl #22
    11ac:	71007edf 	cmp	w22, #0x1f
    11b0:	32091eb5 	orr	w21, w21, #0x7f800000
    11b4:	2a025c22 	orr	w2, w1, w2, lsl #23
    11b8:	1a951042 	csel	w2, w2, w21, ne	// ne = any
    11bc:	17ffff3a 	b	ea4 <mt_special_activation_matvec_kernel+0x884>
    11c0:	2a0103e2 	mov	w2, w1
    11c4:	17ffff33 	b	e90 <mt_special_activation_matvec_kernel+0x870>
    11c8:	531e7422 	lsl	w2, w1, #2
    11cc:	17ffff31 	b	e90 <mt_special_activation_matvec_kernel+0x870>
    11d0:	531c6c22 	lsl	w2, w1, #4
    11d4:	17ffff2f 	b	e90 <mt_special_activation_matvec_kernel+0x870>
    11d8:	531a6422 	lsl	w2, w1, #6
    11dc:	17ffff2d 	b	e90 <mt_special_activation_matvec_kernel+0x870>
    11e0:	52800003 	mov	w3, #0x0                   	// #0
    11e4:	34ffee09 	cbz	w9, fa4 <mt_special_activation_matvec_kernel+0x984>
    11e8:	53134823 	lsl	w3, w1, #13
    11ec:	71007d3f 	cmp	w9, #0x1f
    11f0:	54000460 	b.eq	127c <mt_special_activation_matvec_kernel+0xc5c>  // b.none
    11f4:	1101c129 	add	w9, w9, #0x70
    11f8:	2a095c63 	orr	w3, w3, w9, lsl #23
    11fc:	17ffff6a 	b	fa4 <mt_special_activation_matvec_kernel+0x984>
    1200:	52800003 	mov	w3, #0x0                   	// #0
    1204:	34fff389 	cbz	w9, 1074 <mt_special_activation_matvec_kernel+0xa54>
    1208:	53134823 	lsl	w3, w1, #13
    120c:	71007d3f 	cmp	w9, #0x1f
    1210:	54000400 	b.eq	1290 <mt_special_activation_matvec_kernel+0xc70>  // b.none
    1214:	1101c129 	add	w9, w9, #0x70
    1218:	2a095c63 	orr	w3, w3, w9, lsl #23
    121c:	17ffff96 	b	1074 <mt_special_activation_matvec_kernel+0xa54>
    1220:	52800002 	mov	w2, #0x0                   	// #0
    1224:	34fff8e5 	cbz	w5, 1140 <mt_special_activation_matvec_kernel+0xb20>
    1228:	53134821 	lsl	w1, w1, #13
    122c:	1101c0a2 	add	w2, w5, #0x70
    1230:	2a035823 	orr	w3, w1, w3, lsl #22
    1234:	71007cbf 	cmp	w5, #0x1f
    1238:	32091c63 	orr	w3, w3, #0x7f800000
    123c:	2a025c22 	orr	w2, w1, w2, lsl #23
    1240:	1a831042 	csel	w2, w2, w3, ne	// ne = any
    1244:	17ffffbf 	b	1140 <mt_special_activation_matvec_kernel+0xb20>
    1248:	4f00041d 	movi	v29.4s, #0x0
    124c:	aa0403f5 	mov	x21, x4
    1250:	aa1403e3 	mov	x3, x20
    1254:	4ebd1fbb 	mov	v27.16b, v29.16b
    1258:	17fffe3e 	b	b50 <mt_special_activation_matvec_kernel+0x530>
    125c:	4f000416 	movi	v22.4s, #0x0
    1260:	aa0403e2 	mov	x2, x4
    1264:	aa1403e1 	mov	x1, x20
    1268:	4eb61ed5 	mov	v21.16b, v22.16b
    126c:	17fffec0 	b	d6c <mt_special_activation_matvec_kernel+0x74c>
    1270:	4f00041f 	movi	v31.4s, #0x0
    1274:	d2800002 	mov	x2, #0x0                   	// #0
    1278:	17ffff22 	b	f00 <mt_special_activation_matvec_kernel+0x8e0>
    127c:	2a0a586a 	orr	w10, w3, w10, lsl #22
    1280:	32091d43 	orr	w3, w10, #0x7f800000
    1284:	17ffff48 	b	fa4 <mt_special_activation_matvec_kernel+0x984>
    1288:	2a0103e3 	mov	w3, w1
    128c:	17ffff41 	b	f90 <mt_special_activation_matvec_kernel+0x970>
    1290:	2a0a586a 	orr	w10, w3, w10, lsl #22
    1294:	32091d43 	orr	w3, w10, #0x7f800000
    1298:	17ffff77 	b	1074 <mt_special_activation_matvec_kernel+0xa54>
    129c:	531e7423 	lsl	w3, w1, #2
    12a0:	17ffff3c 	b	f90 <mt_special_activation_matvec_kernel+0x970>
    12a4:	2a0103e3 	mov	w3, w1
    12a8:	17ffff6e 	b	1060 <mt_special_activation_matvec_kernel+0xa40>
    12ac:	2a0103e2 	mov	w2, w1
    12b0:	17fffe46 	b	bc8 <mt_special_activation_matvec_kernel+0x5a8>
    12b4:	531c6c23 	lsl	w3, w1, #4
    12b8:	17ffff36 	b	f90 <mt_special_activation_matvec_kernel+0x970>
    12bc:	531e7423 	lsl	w3, w1, #2
    12c0:	17ffff68 	b	1060 <mt_special_activation_matvec_kernel+0xa40>
    12c4:	531e7422 	lsl	w2, w1, #2
    12c8:	17fffe40 	b	bc8 <mt_special_activation_matvec_kernel+0x5a8>
    12cc:	531c6c23 	lsl	w3, w1, #4
    12d0:	17ffff64 	b	1060 <mt_special_activation_matvec_kernel+0xa40>
    12d4:	531c6c22 	lsl	w2, w1, #4
    12d8:	17fffe3c 	b	bc8 <mt_special_activation_matvec_kernel+0x5a8>
    12dc:	531a6423 	lsl	w3, w1, #6
    12e0:	17ffff2c 	b	f90 <mt_special_activation_matvec_kernel+0x970>
    12e4:	2a0103e2 	mov	w2, w1
    12e8:	17ffff91 	b	112c <mt_special_activation_matvec_kernel+0xb0c>
    12ec:	531e7422 	lsl	w2, w1, #2
    12f0:	17ffff8f 	b	112c <mt_special_activation_matvec_kernel+0xb0c>
    12f4:	531c6c22 	lsl	w2, w1, #4
    12f8:	17ffff8d 	b	112c <mt_special_activation_matvec_kernel+0xb0c>
    12fc:	531a6422 	lsl	w2, w1, #6
    1300:	17fffe32 	b	bc8 <mt_special_activation_matvec_kernel+0x5a8>
    1304:	531a6423 	lsl	w3, w1, #6
    1308:	17ffff56 	b	1060 <mt_special_activation_matvec_kernel+0xa40>
    130c:	531a6422 	lsl	w2, w1, #6
    1310:	17ffff87 	b	112c <mt_special_activation_matvec_kernel+0xb0c>
    1314:	94000000 	bl	0 <__stack_chk_fail>
    1318:	d503201f 	nop
    131c:	d503201f 	nop

0000000000001320 <mt_special_activation_stream>:
    1320:	d10103ff 	sub	sp, sp, #0x40
    1324:	f100001f 	cmp	x0, #0x0
    1328:	90000002 	adrp	x2, 0 <__stack_chk_guard>
    132c:	f9400042 	ldr	x2, [x2]
    1330:	fa401824 	ccmp	x1, #0x0, #0x4, ne	// ne = any
    1334:	a9037bfd 	stp	x29, x30, [sp, #48]
    1338:	9100c3fd 	add	x29, sp, #0x30
    133c:	f9400043 	ldr	x3, [x2]
    1340:	f90017e3 	str	x3, [sp, #40]
    1344:	d2800003 	mov	x3, #0x0                   	// #0
    1348:	5400110d 	b.le	1568 <mt_special_activation_stream+0x248>
    134c:	f100802b 	subs	x11, x1, #0x20
    1350:	540013c4 	b.mi	15c8 <mt_special_activation_stream+0x2a8>  // b.first
    1354:	d2800002 	mov	x2, #0x0                   	// #0
    1358:	d2800009 	mov	x9, #0x0                   	// #0
    135c:	d280000a 	mov	x10, #0x0                   	// #0
    1360:	d2800008 	mov	x8, #0x0                   	// #0
    1364:	3ce2681f 	ldr	q31, [x0, x2]
    1368:	8b020004 	add	x4, x0, x2
    136c:	91008042 	add	x2, x2, #0x20
    1370:	4e083fe6 	mov	x6, v31.d[0]
    1374:	4e183fe7 	mov	x7, v31.d[1]
    1378:	3dc0049f 	ldr	q31, [x4, #16]
    137c:	4e083fe4 	mov	x4, v31.d[0]
    1380:	4e183fe5 	mov	x5, v31.d[1]
    1384:	9e6700df 	fmov	d31, x6
    1388:	8b060063 	add	x3, x3, x6
    138c:	8b070108 	add	x8, x8, x7
    1390:	4e181cff 	mov	v31.d[1], x7
    1394:	8b04014a 	add	x10, x10, x4
    1398:	8b050129 	add	x9, x9, x5
    139c:	3c8083ff 	stur	q31, [sp, #8]
    13a0:	9e67009f 	fmov	d31, x4
    13a4:	4e181cbf 	mov	v31.d[1], x5
    13a8:	3c8183ff 	stur	q31, [sp, #24]
    13ac:	eb0b005f 	cmp	x2, x11
    13b0:	54fffdad 	b.le	1364 <mt_special_activation_stream+0x44>
    13b4:	8b0a0108 	add	x8, x8, x10
    13b8:	927be822 	and	x2, x1, #0xffffffffffffffe0
    13bc:	8b090108 	add	x8, x8, x9
    13c0:	eb01005f 	cmp	x2, x1
    13c4:	54000d0a 	b.ge	1564 <mt_special_activation_stream+0x244>  // b.tcont
    13c8:	cb020024 	sub	x4, x1, x2
    13cc:	91000445 	add	x5, x2, #0x1
    13d0:	d1000486 	sub	x6, x4, #0x1
    13d4:	f10038df 	cmp	x6, #0xe
    13d8:	fa458021 	ccmp	x1, x5, #0x1, hi	// hi = pmore
    13dc:	5400036b 	b.lt	1448 <mt_special_activation_stream+0x128>  // b.tstop
    13e0:	3ce2681f 	ldr	q31, [x0, x2]
    13e4:	eb05003f 	cmp	x1, x5
    13e8:	9a9fa484 	csinc	x4, x4, xzr, ge	// ge = tcont
    13ec:	927cec85 	and	x5, x4, #0xfffffffffffffff0
    13f0:	2f08a7fe 	uxtl	v30.8h, v31.8b
    13f4:	6f08a7ff 	uxtl2	v31.8h, v31.16b
    13f8:	2f10a7c0 	uxtl	v0.4s, v30.4h
    13fc:	6f10a7de 	uxtl2	v30.4s, v30.8h
    1400:	2f10a7fc 	uxtl	v28.4s, v31.4h
    1404:	6f10a7ff 	uxtl2	v31.4s, v31.8h
    1408:	6f20a41b 	uxtl2	v27.2d, v0.4s
    140c:	6f20a7dd 	uxtl2	v29.2d, v30.4s
    1410:	2ea0137b 	uaddw	v27.2d, v27.2d, v0.2s
    1414:	2ebe13bd 	uaddw	v29.2d, v29.2d, v30.2s
    1418:	2ebc137b 	uaddw	v27.2d, v27.2d, v28.2s
    141c:	6ebc13bd 	uaddw2	v29.2d, v29.2d, v28.4s
    1420:	2ebf137b 	uaddw	v27.2d, v27.2d, v31.2s
    1424:	6ebf13bd 	uaddw2	v29.2d, v29.2d, v31.4s
    1428:	4efd877d 	add	v29.2d, v27.2d, v29.2d
    142c:	5ef1bbbf 	addp	d31, v29.2d
    1430:	9e6603e6 	fmov	x6, d31
    1434:	8b060063 	add	x3, x3, x6
    1438:	eb05009f 	cmp	x4, x5
    143c:	54000940 	b.eq	1564 <mt_special_activation_stream+0x244>  // b.none
    1440:	8b050042 	add	x2, x2, x5
    1444:	91000445 	add	x5, x2, #0x1
    1448:	38626804 	ldrb	w4, [x0, x2]
    144c:	8b040063 	add	x3, x3, x4
    1450:	eb05003f 	cmp	x1, x5
    1454:	5400088d 	b.le	1564 <mt_special_activation_stream+0x244>
    1458:	38656805 	ldrb	w5, [x0, x5]
    145c:	91000844 	add	x4, x2, #0x2
    1460:	8b050063 	add	x3, x3, x5
    1464:	eb04003f 	cmp	x1, x4
    1468:	540007ed 	b.le	1564 <mt_special_activation_stream+0x244>
    146c:	38646805 	ldrb	w5, [x0, x4]
    1470:	91000c44 	add	x4, x2, #0x3
    1474:	8b050063 	add	x3, x3, x5
    1478:	eb04003f 	cmp	x1, x4
    147c:	5400074d 	b.le	1564 <mt_special_activation_stream+0x244>
    1480:	38646805 	ldrb	w5, [x0, x4]
    1484:	91001044 	add	x4, x2, #0x4
    1488:	8b050063 	add	x3, x3, x5
    148c:	eb04003f 	cmp	x1, x4
    1490:	540006ad 	b.le	1564 <mt_special_activation_stream+0x244>
    1494:	38646805 	ldrb	w5, [x0, x4]
    1498:	91001444 	add	x4, x2, #0x5
    149c:	8b050063 	add	x3, x3, x5
    14a0:	eb04003f 	cmp	x1, x4
    14a4:	5400060d 	b.le	1564 <mt_special_activation_stream+0x244>
    14a8:	38646805 	ldrb	w5, [x0, x4]
    14ac:	91001844 	add	x4, x2, #0x6
    14b0:	8b050063 	add	x3, x3, x5
    14b4:	eb04003f 	cmp	x1, x4
    14b8:	5400056d 	b.le	1564 <mt_special_activation_stream+0x244>
    14bc:	38646805 	ldrb	w5, [x0, x4]
    14c0:	91001c44 	add	x4, x2, #0x7
    14c4:	8b050063 	add	x3, x3, x5
    14c8:	eb04003f 	cmp	x1, x4
    14cc:	540004cd 	b.le	1564 <mt_special_activation_stream+0x244>
    14d0:	38646805 	ldrb	w5, [x0, x4]
    14d4:	91002044 	add	x4, x2, #0x8
    14d8:	8b050063 	add	x3, x3, x5
    14dc:	eb04003f 	cmp	x1, x4
    14e0:	5400042d 	b.le	1564 <mt_special_activation_stream+0x244>
    14e4:	38646805 	ldrb	w5, [x0, x4]
    14e8:	91002444 	add	x4, x2, #0x9
    14ec:	8b050063 	add	x3, x3, x5
    14f0:	eb04003f 	cmp	x1, x4
    14f4:	5400038d 	b.le	1564 <mt_special_activation_stream+0x244>
    14f8:	38646805 	ldrb	w5, [x0, x4]
    14fc:	91002844 	add	x4, x2, #0xa
    1500:	8b050063 	add	x3, x3, x5
    1504:	eb04003f 	cmp	x1, x4
    1508:	540002ed 	b.le	1564 <mt_special_activation_stream+0x244>
    150c:	38646805 	ldrb	w5, [x0, x4]
    1510:	91002c44 	add	x4, x2, #0xb
    1514:	8b050063 	add	x3, x3, x5
    1518:	eb04003f 	cmp	x1, x4
    151c:	5400024d 	b.le	1564 <mt_special_activation_stream+0x244>
    1520:	38646805 	ldrb	w5, [x0, x4]
    1524:	91003044 	add	x4, x2, #0xc
    1528:	8b050063 	add	x3, x3, x5
    152c:	eb04003f 	cmp	x1, x4
    1530:	540001ad 	b.le	1564 <mt_special_activation_stream+0x244>
    1534:	38646805 	ldrb	w5, [x0, x4]
    1538:	91003444 	add	x4, x2, #0xd
    153c:	8b050063 	add	x3, x3, x5
    1540:	eb04003f 	cmp	x1, x4
    1544:	5400010d 	b.le	1564 <mt_special_activation_stream+0x244>
    1548:	38646804 	ldrb	w4, [x0, x4]
    154c:	91003842 	add	x2, x2, #0xe
    1550:	8b040063 	add	x3, x3, x4
    1554:	eb02003f 	cmp	x1, x2
    1558:	5400006d 	b.le	1564 <mt_special_activation_stream+0x244>
    155c:	38626800 	ldrb	w0, [x0, x2]
    1560:	8b000063 	add	x3, x3, x0
    1564:	8b080063 	add	x3, x3, x8
    1568:	90000000 	adrp	x0, 0 <__stack_chk_guard>
    156c:	f9400000 	ldr	x0, [x0]
    1570:	f94017e2 	ldr	x2, [sp, #40]
    1574:	f9400001 	ldr	x1, [x0]
    1578:	eb010042 	subs	x2, x2, x1
    157c:	d2800001 	mov	x1, #0x0                   	// #0
    1580:	540002c1 	b.ne	15d8 <mt_special_activation_stream+0x2b8>  // b.any
    1584:	a9437bfd 	ldp	x29, x30, [sp, #48]
    1588:	aa0303e0 	mov	x0, x3
    158c:	910103ff 	add	sp, sp, #0x40
    1590:	d2800001 	mov	x1, #0x0                   	// #0
    1594:	d2800002 	mov	x2, #0x0                   	// #0
    1598:	d2800003 	mov	x3, #0x0                   	// #0
    159c:	d2800004 	mov	x4, #0x0                   	// #0
    15a0:	d2800005 	mov	x5, #0x0                   	// #0
    15a4:	d2800006 	mov	x6, #0x0                   	// #0
    15a8:	d2800007 	mov	x7, #0x0                   	// #0
    15ac:	d2800008 	mov	x8, #0x0                   	// #0
    15b0:	d2800009 	mov	x9, #0x0                   	// #0
    15b4:	d280000a 	mov	x10, #0x0                   	// #0
    15b8:	d280000b 	mov	x11, #0x0                   	// #0
    15bc:	d2800010 	mov	x16, #0x0                   	// #0
    15c0:	d2800011 	mov	x17, #0x0                   	// #0
    15c4:	d65f03c0 	ret
    15c8:	d2800008 	mov	x8, #0x0                   	// #0
    15cc:	d2800002 	mov	x2, #0x0                   	// #0
    15d0:	d2800003 	mov	x3, #0x0                   	// #0
    15d4:	17ffff7d 	b	13c8 <mt_special_activation_stream+0xa8>
    15d8:	94000000 	bl	0 <__stack_chk_fail>
