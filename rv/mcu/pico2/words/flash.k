# SPDX-License-Identifier: GPL-3.0-only
/*
   Pico 2 (RP2350), RISC-V: QSPI flash program / erase / id.

   Runs from RAM: assembled into section amres (core/amforth32.ld,
   amramres), copied to RAM by pico2.startup. While it runs the flash is
   out of XIP mode, so nothing here may touch the XIP window: code, stack
   and data are in RAM, the boot ROM functions are in ROM.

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

   pico_flash_op ( a0 = op, a1 = flash offset, a2 = value, a3 = bytes )
     op 0 erase the 4K sector at offset, 1 program bytes of value (LE)
     at offset, 2 return the JEDEC id, 3 program a3 bytes from the RAM
     address a2 at offset. Returns a0 = id, 0 done, -1 offset refused
     (erase / program only in [first_boot, fat.end); op 3: the whole range,
     a source outside the XIP window, fewer than 4M bytes), -2 a ROM
     function was not found. Called from code words in
     words/flash-prims.s. Uses a0-a7, t0-t6 and the hardware stack (sp).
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
.equ FL_ROM_LOOKUP   , 0x7dfa       /* RISC-V: u16 pointer to rom_table_lookup */
.equ FL_RT_RISCV     , 0x0001

/* stack frame */
.equ FL_F_OP   , 0
.equ FL_F_OFFS , 4
.equ FL_F_VAL  , 8
.equ FL_F_N    , 12
.equ FL_F_MST  , 16
.equ FL_F_RES  , 20
.equ FL_F_IF   , 24
.equ FL_F_EX   , 28
.equ FL_F_FC   , 32
.equ FL_F_RA   , 44
.equ FL_FRAME  , 48

.p2align 2
fl_save:                            /* DCSR, M0 x3, M1 x3, pads x7 */
	.space 14 * 4

/* look up ROM function code c, store the pointer at slot(sp) */
.macro FL_LOOKUP code, slot
	li a0, \code
	li a1, FL_RT_RISCV
	li t0, FL_ROM_LOOKUP
	lhu t0, 0(t0)
	jalr ra, t0, 0
	sw a0, \slot(sp)
.endm

/* queue an 8-bit command with no RX entry */
.macro FL_CMD cmd
	li t0, FL_QMI
	li t1, \cmd | FL_DTX_NOPUSH
	sw t1, FL_DTX(t0)
.endm

/* 06h write enable */
.macro FL_WREN
	FL_CMD 0x06
	li a0, 0
	jal ra, fl_xfer
.endm

/* poll 05h status until bit 0 (busy) clears */
.macro FL_WAIT
77:	FL_CMD 0x05
	li a0, 1
	li a1, 0
	jal ra, fl_xfer
	andi a0, a0, 1
	bnez a0, 77b
.endm

.p2align 2
.globl pico_flash_op
pico_flash_op:
	addi sp, sp, -FL_FRAME
	sw ra, FL_F_RA(sp)
	sw a0, FL_F_OP(sp)
	sw a1, FL_F_OFFS(sp)
	sw a2, FL_F_VAL(sp)
	sw a3, FL_F_N(sp)

	/* erase / program only in [first_boot, fat.end) */
	li t0, 2
	beq a0, t0, 1f
	lui t0, %hi(first_boot - FL_XIP_BASE)
	addi t0, t0, %lo(first_boot - FL_XIP_BASE)
	bltu a1, t0, 8f
	lui t0, %hi(fat.end - FL_XIP_BASE)
	addi t0, t0, %lo(fat.end - FL_XIP_BASE)
	bgeu a1, t0, 8f
	li t1, 3                        /* op 3: the whole range, a RAM source */
	bne a0, t1, 1f
	srli t1, a3, 22
	bnez t1, 8f
	add t1, a1, a3
	bgtu t1, t0, 8f
	srli t1, a2, 28
	li t2, 1
	beq t1, t2, 8f
1:
	/* ROM lookups while everything is still normal */
	FL_LOOKUP 0x4649, FL_F_IF       /* 'I','F' connect_internal_flash */
	FL_LOOKUP 0x5845, FL_F_EX       /* 'E','X' flash_exit_xip */
	FL_LOOKUP 0x4346, FL_F_FC       /* 'F','C' flash_flush_cache */
	lw t0, FL_F_IF(sp)
	beqz t0, 9f
	lw t0, FL_F_EX(sp)
	beqz t0, 9f
	lw t0, FL_F_FC(sp)
	beqz t0, 9f

	csrrci t0, mstatus, 8           /* interrupts off */
	sw t0, FL_F_MST(sp)

	/* save QMI and pads */
	la t1, fl_save
	li t2, FL_QMI
	lw t3, 0x00(t2)
	sw t3, 0(t1)
	lw t3, 0x0c(t2)
	sw t3, 4(t1)
	lw t3, 0x10(t2)
	sw t3, 8(t1)
	lw t3, 0x14(t2)
	sw t3, 12(t1)
	lw t3, 0x20(t2)
	sw t3, 16(t1)
	lw t3, 0x24(t2)
	sw t3, 20(t1)
	lw t3, 0x28(t2)
	sw t3, 24(t1)
	li t2, FL_PADS_QSPI
	addi t1, t1, 28
	li t4, 7
2:	lw t3, 0(t2)
	sw t3, 0(t1)
	addi t2, t2, 4
	addi t1, t1, 4
	addi t4, t4, -1
	bnez t4, 2b

	/* flash out of XIP, serial command state */
	lw t0, FL_F_IF(sp)
	jalr ra, t0, 0
	lw t0, FL_F_EX(sp)
	jalr ra, t0, 0

	lw t0, FL_F_OP(sp)
	beqz t0, 3f
	li t1, 1
	beq t0, t1, 4f
	li t1, 3
	beq t0, t1, 10f

	/* op 2: 9Fh JEDEC id, 3 bytes */
	FL_CMD 0x9f
	li a0, 3
	li a1, 0
	jal ra, fl_xfer
	j 5f

3:	/* op 0: 20h sector erase */
	FL_WREN
	li a0, 0x20
	lw a1, FL_F_OFFS(sp)
	jal ra, fl_cmd_addr
	li a0, 0
	jal ra, fl_xfer
	FL_WAIT
	li a0, 0
	j 5f

4:	/* op 1: 02h page program, n bytes of value */
	FL_WREN
	li a0, 0x02
	lw a1, FL_F_OFFS(sp)
	jal ra, fl_cmd_addr
	lw a0, FL_F_N(sp)
	lw a1, FL_F_VAL(sp)
	jal ra, fl_xfer
	FL_WAIT
	li a0, 0
	j 5f

10:	/* op 3: 02h page program from RAM, a chunk per 256-byte chip page;
	   OFFS, VAL (source) and N (bytes left) move on, RES holds the chunk */
	lw a3, FL_F_N(sp)
	beqz a3, 12f
	lw a1, FL_F_OFFS(sp)
	andi t0, a1, 0xff
	li t1, 256
	sub t1, t1, t0                  /* room left in this chip page */
	bleu t1, a3, 11f
	mv t1, a3
11:	sw t1, FL_F_RES(sp)
	FL_WREN
	li a0, 0x02
	lw a1, FL_F_OFFS(sp)
	jal ra, fl_cmd_addr
	lw a0, FL_F_RES(sp)
	lw a1, FL_F_VAL(sp)
	jal ra, fl_send
	FL_WAIT
	lw t1, FL_F_RES(sp)
	lw t0, FL_F_OFFS(sp)
	add t0, t0, t1
	sw t0, FL_F_OFFS(sp)
	lw t0, FL_F_VAL(sp)
	add t0, t0, t1
	sw t0, FL_F_VAL(sp)
	lw t0, FL_F_N(sp)
	sub t0, t0, t1
	sw t0, FL_F_N(sp)
	j 10b
12:	li a0, 0

5:	sw a0, FL_F_RES(sp)

	/* flush the XIP cache, release the chip select force */
	lw t0, FL_F_FC(sp)
	jalr ra, t0, 0

	/* restore pads, then QMI: quad XIP as before */
	la t1, fl_save
	li t2, FL_PADS_QSPI
	addi t5, t1, 28
	li t4, 7
6:	lw t3, 0(t5)
	sw t3, 0(t2)
	addi t2, t2, 4
	addi t5, t5, 4
	addi t4, t4, -1
	bnez t4, 6b
	li t2, FL_QMI
	lw t3, 4(t1)
	sw t3, 0x0c(t2)
	lw t3, 8(t1)
	sw t3, 0x10(t2)
	lw t3, 12(t1)
	sw t3, 0x14(t2)
	lw t3, 16(t1)
	sw t3, 0x20(t2)
	lw t3, 20(t1)
	sw t3, 0x24(t2)
	lw t3, 24(t1)
	sw t3, 0x28(t2)
	lw t3, 0(t1)
	sw t3, 0x00(t2)

	lw t0, FL_F_MST(sp)             /* interrupts back as they were */
	andi t0, t0, 8
	csrs mstatus, t0

	lw a0, FL_F_RES(sp)
	j 7f

8:	li a0, -1
	j 7f
9:	li a0, -2
7:	lw ra, FL_F_RA(sp)
	addi sp, sp, FL_FRAME
	ret

/* queue command a0 + 24-bit address a1 (two 16-bit entries, low byte
   first on the wire, no RX entries) */
fl_cmd_addr:
	li t0, FL_QMI
	li t2, FL_DTX_DWIDTH | FL_DTX_NOPUSH
	srli t1, a1, 16
	andi t1, t1, 0xff
	slli t1, t1, 8
	or t1, t1, a0
	or t1, t1, t2
	sw t1, FL_DTX(t0)
	srli t1, a1, 8
	andi t1, t1, 0xff
	andi t3, a1, 0xff
	slli t3, t3, 8
	or t1, t1, t3
	or t1, t1, t2
	sw t1, FL_DTX(t0)
	ret

/* assert CS0 and run what is queued, then send a0 (0..4) bytes of a1
   (LE) and collect as many RX bytes into a0 (LE); deassert. */
fl_xfer:
	li t0, FL_QMI
	lw t1, FL_DCSR(t0)
	ori t1, t1, FL_DCSR_EN | FL_DCSR_CS0
	sw t1, FL_DCSR(t0)
	mv t2, a0                       /* bytes to send */
	mv t3, a0                       /* bytes to receive */
	li t4, 0                        /* received value */
	li t5, 0                        /* its shift */
1:	lw t1, FL_DCSR(t0)
	beqz t2, 2f
	li t6, FL_DCSR_TXFULL
	and t6, t1, t6
	bnez t6, 2f
	andi t6, a1, 0xff
	sw t6, FL_DTX(t0)
	srli a1, a1, 8
	addi t2, t2, -1
2:	beqz t3, 3f
	li t6, FL_DCSR_RXEMPTY
	and t6, t1, t6
	bnez t6, 1b
	lw t6, FL_DRX(t0)
	andi t6, t6, 0xff
	sll t6, t6, t5
	or t4, t4, t6
	addi t5, t5, 8
	addi t3, t3, -1
	j 1b
3:	bnez t2, 1b
4:	lw t1, FL_DCSR(t0)              /* until shifted out */
	andi t6, t1, FL_DCSR_BUSY
	bnez t6, 4b
	li t6, FL_DCSR_TXEMPTY
	and t6, t1, t6
	beqz t6, 4b
	andi t1, t1, ~(FL_DCSR_EN | FL_DCSR_CS0)
	sw t1, FL_DCSR(t0)
	mv a0, t4
	ret

/* assert CS0 and run what is queued, then send a0 bytes from the RAM
   address a1 (no RX entries); deassert. For op 3. */
fl_send:
	li t0, FL_QMI
	lw t1, FL_DCSR(t0)
	ori t1, t1, FL_DCSR_EN | FL_DCSR_CS0
	sw t1, FL_DCSR(t0)
	li t2, FL_DTX_NOPUSH
1:	beqz a0, 2f
	lw t1, FL_DCSR(t0)
	li t6, FL_DCSR_TXFULL
	and t6, t1, t6
	bnez t6, 1b
	lbu t6, 0(a1)
	or t6, t6, t2
	sw t6, FL_DTX(t0)
	addi a1, a1, 1
	addi a0, a0, -1
	j 1b
2:	lw t1, FL_DCSR(t0)              /* until shifted out */
	andi t6, t1, FL_DCSR_BUSY
	bnez t6, 2b
	li t6, FL_DCSR_TXEMPTY
	and t6, t1, t6
	beqz t6, 2b
	andi t1, t1, ~(FL_DCSR_EN | FL_DCSR_CS0)
	sw t1, FL_DCSR(t0)
	ret
