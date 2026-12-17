
build/ext-activation_extended_sdot.o:     file format elf64-littleaarch64


Disassembly of section .text:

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
