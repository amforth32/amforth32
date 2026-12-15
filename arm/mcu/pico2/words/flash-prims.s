/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Pico 2 (RP2350), Arm: raw flash primitives, calling the RAM routine
   pico_flash_op (words/flash.k, section amres). No checks here beyond
   the RAM routine's range check (erase / program only in
   [first_boot, fs.end)); the framework words in words/flash.s guard.
   RISC-V versions in rv/mcu/pico2/words/flash-prims.s.
*/

CODEWORD "(n!i)", N_STORE_I /* ( x addr -- ) FLASH: raw, program flash.cell bytes of x at addr */
	movs r0, #1
	sub r1, TOS, #0x10000000
	ldr r2, [DSP]
	movs r3, #flash_cell
	ldr r4, =pico_flash_op
	orr r4, r4, #1
	blx r4
	ldr TOS, [DSP, #4]
	add DSP, DSP, #8
	NEXT
END N_STORE_I

CODEWORD "(flash.erase)", PDOFLASH_ERASE /* ( addr -- ) FLASH: raw, erase the 4K sector at addr */
	movs r0, #0
	sub r1, TOS, #0x10000000
	bic r1, r1, #0xff
	bic r1, r1, #0xf00
	ldr r4, =pico_flash_op
	orr r4, r4, #1
	blx r4
	loadtos
	NEXT
END PDOFLASH_ERASE

CODEWORD "flash.id", FLASH_ID /* ( -- n ) FLASH: JEDEC id of the QSPI flash (9Fh), manufacturer in the low byte */
	savetos
	movs r0, #2
	movs r1, #0
	ldr r4, =pico_flash_op
	orr r4, r4, #1
	blx r4
	mov TOS, r0
	NEXT
END FLASH_ID
