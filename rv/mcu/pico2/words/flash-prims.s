# SPDX-License-Identifier: GPL-3.0-only
/*
   Pico 2 (RP2350), RISC-V: raw flash primitives, calling the RAM routine
   pico_flash_op (words/flash.k, section amres). No checks here beyond
   the RAM routine's range check (erase / program only in
   [first_boot, fat.end)); the framework words in words/flash.s guard.
   Arm versions in arm/mcu/pico2/words/flash-prims.s.
*/

CODEWORD "(n!i)", N_STORE_I /* ( x addr -- ) FLASH: raw, program flash.cell bytes of x at addr */
	li a0, 1
	li t0, 0x10000000
	sub a1, s3, t0
	lw a2, 0(s4)
	li a3, flash_cell
	la t0, pico_flash_op
	jalr ra, t0, 0
	lw s3, 4(s4)
	addi s4, s4, 8
	NEXT
END N_STORE_I

CODEWORD "(flash.erase)", PDOFLASH_ERASE /* ( addr -- ) FLASH: raw, erase the 4K sector at addr */
	li a0, 0
	li t0, 0x10000000
	sub a1, s3, t0
	li t0, 0xfffff000
	and a1, a1, t0
	la t0, pico_flash_op
	jalr ra, t0, 0
	loadtos
	NEXT
END PDOFLASH_ERASE

CODEWORD "(flash.program)", PDOFLASH_PROGRAM /* ( src dst len -- ) FLASH: raw, program len bytes from RAM src at dst */
	li a0, 3
	lw a1, 0(s4)
	li t0, 0x10000000
	sub a1, a1, t0
	lw a2, 4(s4)
	mv a3, s3
	la t0, pico_flash_op
	jalr ra, t0, 0
	lw s3, 8(s4)
	addi s4, s4, 12
	NEXT
END PDOFLASH_PROGRAM

CODEWORD "flash.id", FLASH_ID /* ( -- n ) FLASH: JEDEC id of the QSPI flash (9Fh), manufacturer in the low byte */
	savetos
	li a0, 2
	li a1, 0
	la t0, pico_flash_op
	jalr ra, t0, 0
	mv s3, a0
	NEXT
END FLASH_ID
