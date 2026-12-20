/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Pico 2 (RP2350), Arm (secure): QSPI flash program / erase / id.

   Runs from RAM: assembled into section amres (core/amforth32.ld,
   amramres), copied to RAM by COLD (arm/words/cold.s). While it runs
   the flash is out of XIP mode, so nothing here may touch the XIP
   window: code, stack, data and literal pools are in RAM, the boot ROM
   functions are in ROM.

   Sequence (pico-sdk hardware_flash/flash.c, RP2350 boot ROM source,
   newpico2.md W0):
     save QMI DIRECT_CSR, M0 + M1 TIMING / RFMT / RCMD and the QSPI pads;
     ROM connect_internal_flash, ROM flash_exit_xip;
     own direct-mode command (06h write enable, 02h page program or 20h
     sector erase, poll 05h until not busy; or 9Fh JEDEC id);
     ROM flash_flush_cache; restore the saved registers (quad XIP again).
   The ROM program call only takes 256-byte pages, so program is our own
   02h command for 1..4 bytes (decision 74), and for a RAM buffer (op 3:
   one 02h per 256-byte chip page it touches, XIP left once a call).

   pico_flash_op ( r0 = op, r1 = flash offset, r2 = value, r3 = bytes )
     op 0 erase the 4K sector at offset, 1 program bytes of value (LE)
     at offset, 2 return the JEDEC id, 3 program r3 bytes from the RAM
     address r2 at offset. Returns r0 = id, 0 done, -1 offset refused
     (erase / program only in [first_boot, fat.end); op 3: the whole range,
     a source outside the XIP window, fewer than 4M bytes), -2 a ROM
     function was not found. Called from code words in
     words/flash-prims.s. AAPCS: clobbers r0-r3, r12, lr; keeps r4-r11.
   Same structure as rv/mcu/pico2/words/flash.k.
*/

.equ FL_XIP_BASE     , 0x10000000
.equ FL_QMI          , 0x400d0000
.equ FL_PADS_QSPI    , 0x40040000   /* voltage_select, then SCLK SD0-3 SS */
.equ FL_DCSR         , 0x00
.equ FL_DTX          , 0x04
.equ FL_DRX          , 0x08
.equ FL_DCSR_EN      , 1 << 0
.equ FL_DCSR_BUSY    , 1 << 1
.equ FL_DCSR_CS0     , 1 << 2
.equ FL_DCSR_TXFULL  , 1 << 10
.equ FL_DCSR_TXEMPTY , 1 << 11
.equ FL_DCSR_RXEMPTY , 1 << 16
.equ FL_DTX_DWIDTH   , 1 << 18
.equ FL_DTX_NOPUSH   , 1 << 20
.equ FL_ROM_LOOKUP   , 0x16         /* Arm: u16 pointer to rom_table_lookup */
.equ FL_RT_ARM_SEC   , 0x0004

/* stack frame (after push {r4-r6, lr}) */
.equ FL_F_OP   , 0
.equ FL_F_OFFS , 4
.equ FL_F_VAL  , 8
.equ FL_F_N    , 12
.equ FL_F_PRIM , 16
.equ FL_F_RES  , 20
.equ FL_F_IF   , 24
.equ FL_F_EX   , 28
.equ FL_F_FC   , 32
.equ FL_FRAME  , 48

.p2align 2
fl_save:                            /* DCSR, M0 x3, M1 x3, pads x7 */
	.space 14 * 4

/* look up ROM function code, store the pointer at slot(sp) */
.macro FL_LOOKUP code, slot
	movw r0, #\code
	movs r1, #FL_RT_ARM_SEC
	movs r4, #FL_ROM_LOOKUP
	ldrh r4, [r4]
	blx r4
	str r0, [sp, #\slot]
.endm

/* queue an 8-bit command with no RX entry */
.macro FL_CMD cmd
	ldr r2, =FL_QMI
	ldr r3, =\cmd | FL_DTX_NOPUSH
	str r3, [r2, #FL_DTX]
.endm

/* 06h write enable */
.macro FL_WREN
	FL_CMD 0x06
	movs r0, #0
	bl fl_xfer
.endm

/* poll 05h status until bit 0 (busy) clears */
.macro FL_WAIT
77:	FL_CMD 0x05
	movs r0, #1
	movs r1, #0
	bl fl_xfer
	lsls r0, r0, #31
	bne 77b
.endm

.p2align 2
.global pico_flash_op
.thumb_func
pico_flash_op:
	push {r4, r5, r6, lr}
	sub sp, sp, #FL_FRAME
	str r0, [sp, #FL_F_OP]
	str r1, [sp, #FL_F_OFFS]
	str r2, [sp, #FL_F_VAL]
	str r3, [sp, #FL_F_N]

	/* erase / program only in [first_boot, fat.end) */
	cmp r0, #2
	beq 1f
	ldr r4, =first_boot - FL_XIP_BASE
	cmp r1, r4
	blo 8f
	ldr r4, =fat.end - FL_XIP_BASE
	cmp r1, r4
	bhs 8f
	cmp r0, #3                      /* op 3: the whole range, a RAM source */
	bne 1f
	lsrs r5, r3, #22
	bne 8f
	adds r5, r1, r3
	cmp r5, r4
	bhi 8f
	lsrs r5, r2, #28
	cmp r5, #1
	beq 8f
1:
	/* ROM lookups while everything is still normal */
	FL_LOOKUP 0x4649, FL_F_IF       /* 'I','F' connect_internal_flash */
	FL_LOOKUP 0x5845, FL_F_EX       /* 'E','X' flash_exit_xip */
	FL_LOOKUP 0x4346, FL_F_FC       /* 'F','C' flash_flush_cache */
	ldr r0, [sp, #FL_F_IF]
	cmp r0, #0
	beq 9f
	ldr r0, [sp, #FL_F_EX]
	cmp r0, #0
	beq 9f
	ldr r0, [sp, #FL_F_FC]
	cmp r0, #0
	beq 9f

	mrs r0, primask                 /* interrupts off */
	str r0, [sp, #FL_F_PRIM]
	cpsid i

	/* save QMI and pads */
	ldr r4, =fl_save
	ldr r5, =FL_QMI
	ldr r0, [r5, #0x00]
	str r0, [r4, #0]
	ldr r0, [r5, #0x0c]
	str r0, [r4, #4]
	ldr r0, [r5, #0x10]
	str r0, [r4, #8]
	ldr r0, [r5, #0x14]
	str r0, [r4, #12]
	ldr r0, [r5, #0x20]
	str r0, [r4, #16]
	ldr r0, [r5, #0x24]
	str r0, [r4, #20]
	ldr r0, [r5, #0x28]
	str r0, [r4, #24]
	ldr r5, =FL_PADS_QSPI
	adds r4, r4, #28
	movs r1, #7
2:	ldr r0, [r5], #4
	str r0, [r4], #4
	subs r1, r1, #1
	bne 2b

	/* flash out of XIP, serial command state */
	ldr r4, [sp, #FL_F_IF]
	blx r4
	ldr r4, [sp, #FL_F_EX]
	blx r4

	ldr r0, [sp, #FL_F_OP]
	cmp r0, #0
	beq 3f
	cmp r0, #1
	beq 4f
	cmp r0, #3
	beq 10f

	/* op 2: 9Fh JEDEC id, 3 bytes */
	FL_CMD 0x9f
	movs r0, #3
	movs r1, #0
	bl fl_xfer
	b 5f

3:	/* op 0: 20h sector erase */
	FL_WREN
	movs r0, #0x20
	ldr r1, [sp, #FL_F_OFFS]
	bl fl_cmd_addr
	movs r0, #0
	bl fl_xfer
	FL_WAIT
	movs r0, #0
	b 5f

4:	/* op 1: 02h page program, n bytes of value */
	FL_WREN
	movs r0, #0x02
	ldr r1, [sp, #FL_F_OFFS]
	bl fl_cmd_addr
	ldr r0, [sp, #FL_F_N]
	ldr r1, [sp, #FL_F_VAL]
	bl fl_xfer
	FL_WAIT
	movs r0, #0
	b 5f

10:	/* op 3: 02h page program from RAM, a chunk per 256-byte chip page;
	   OFFS, VAL (source) and N (bytes left) move on, RES holds the chunk */
	ldr r0, [sp, #FL_F_N]
	cmp r0, #0
	beq 12f
	ldr r1, [sp, #FL_F_OFFS]
	uxtb r5, r1
	rsb r5, r5, #256                /* room left in this chip page */
	cmp r5, r0
	bls 11f
	mov r5, r0
11:	str r5, [sp, #FL_F_RES]
	FL_WREN
	movs r0, #0x02
	ldr r1, [sp, #FL_F_OFFS]
	bl fl_cmd_addr
	ldr r0, [sp, #FL_F_RES]
	ldr r1, [sp, #FL_F_VAL]
	bl fl_send
	FL_WAIT
	ldr r5, [sp, #FL_F_RES]
	ldr r0, [sp, #FL_F_OFFS]
	add r0, r0, r5
	str r0, [sp, #FL_F_OFFS]
	ldr r0, [sp, #FL_F_VAL]
	add r0, r0, r5
	str r0, [sp, #FL_F_VAL]
	ldr r0, [sp, #FL_F_N]
	sub r0, r0, r5
	str r0, [sp, #FL_F_N]
	b 10b
12:	movs r0, #0

5:	str r0, [sp, #FL_F_RES]

	/* flush the XIP cache, release the chip select force */
	ldr r4, [sp, #FL_F_FC]
	blx r4

	/* restore pads, then QMI: quad XIP as before */
	ldr r4, =fl_save
	ldr r5, =FL_PADS_QSPI
	add r6, r4, #28
	movs r1, #7
6:	ldr r0, [r6], #4
	str r0, [r5], #4
	subs r1, r1, #1
	bne 6b
	ldr r5, =FL_QMI
	ldr r0, [r4, #4]
	str r0, [r5, #0x0c]
	ldr r0, [r4, #8]
	str r0, [r5, #0x10]
	ldr r0, [r4, #12]
	str r0, [r5, #0x14]
	ldr r0, [r4, #16]
	str r0, [r5, #0x20]
	ldr r0, [r4, #20]
	str r0, [r5, #0x24]
	ldr r0, [r4, #24]
	str r0, [r5, #0x28]
	ldr r0, [r4, #0]
	str r0, [r5, #0x00]

	ldr r0, [sp, #FL_F_PRIM]        /* interrupts back as they were */
	msr primask, r0

	ldr r0, [sp, #FL_F_RES]
	b 7f

8:	mvn r0, #0                      /* -1 */
	b 7f
9:	mvn r0, #1                      /* -2 */
7:	add sp, sp, #FL_FRAME
	pop {r4, r5, r6, pc}

/* queue command r0 + 24-bit address r1 (two 16-bit entries, low byte
   first on the wire, no RX entries) */
.thumb_func
fl_cmd_addr:
	ldr r2, =FL_QMI
	ldr r3, =FL_DTX_DWIDTH | FL_DTX_NOPUSH
	ubfx r12, r1, #16, #8
	orr r0, r0, r12, lsl #8
	orr r0, r0, r3
	str r0, [r2, #FL_DTX]
	ubfx r12, r1, #8, #8
	uxtb r0, r1
	orr r12, r12, r0, lsl #8
	orr r12, r12, r3
	str r12, [r2, #FL_DTX]
	bx lr

/* assert CS0 and run what is queued, then send r0 (0..4) bytes of r1
   (LE) and collect as many RX bytes into r0 (LE); deassert. */
.thumb_func
fl_xfer:
	push {r4, r5, r6}
	ldr r2, =FL_QMI
	ldr r3, [r2, #FL_DCSR]
	orr r3, r3, #FL_DCSR_EN | FL_DCSR_CS0
	str r3, [r2, #FL_DCSR]
	mov r12, r0                     /* bytes to send; r0 = to receive */
	movs r4, #0                     /* received value */
	movs r5, #0                     /* its shift */
1:	ldr r3, [r2, #FL_DCSR]
	cmp r12, #0
	beq 2f
	tst r3, #FL_DCSR_TXFULL
	bne 2f
	and r6, r1, #0xff
	str r6, [r2, #FL_DTX]
	lsr r1, r1, #8
	sub r12, r12, #1
2:	cmp r0, #0
	beq 3f
	tst r3, #FL_DCSR_RXEMPTY
	bne 1b
	ldr r6, [r2, #FL_DRX]
	and r6, r6, #0xff
	lsl r6, r6, r5
	orr r4, r4, r6
	add r5, r5, #8
	subs r0, r0, #1
	b 1b
3:	cmp r12, #0
	bne 1b
4:	ldr r3, [r2, #FL_DCSR]          /* until shifted out */
	tst r3, #FL_DCSR_BUSY
	bne 4b
	tst r3, #FL_DCSR_TXEMPTY
	beq 4b
	bic r3, r3, #FL_DCSR_EN | FL_DCSR_CS0
	str r3, [r2, #FL_DCSR]
	mov r0, r4
	pop {r4, r5, r6}
	bx lr

/* assert CS0 and run what is queued, then send r0 bytes from the RAM
   address r1 (no RX entries); deassert. For op 3. */
.thumb_func
fl_send:
	ldr r2, =FL_QMI
	ldr r3, [r2, #FL_DCSR]
	orr r3, r3, #FL_DCSR_EN | FL_DCSR_CS0
	str r3, [r2, #FL_DCSR]
	ldr r12, =FL_DTX_NOPUSH
1:	cmp r0, #0
	beq 2f
	ldr r3, [r2, #FL_DCSR]
	tst r3, #FL_DCSR_TXFULL
	bne 1b
	ldrb r3, [r1], #1
	orr r3, r3, r12
	str r3, [r2, #FL_DTX]
	subs r0, r0, #1
	b 1b
2:	ldr r3, [r2, #FL_DCSR]          /* until shifted out */
	tst r3, #FL_DCSR_BUSY
	bne 2b
	tst r3, #FL_DCSR_TXEMPTY
	beq 2b
	bic r3, r3, #FL_DCSR_EN | FL_DCSR_CS0
	str r3, [r2, #FL_DCSR]
	bx lr

.ltorg
