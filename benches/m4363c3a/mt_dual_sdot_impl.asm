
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
