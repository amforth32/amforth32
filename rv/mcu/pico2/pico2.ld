/* SPDX-License-Identifier: GPL-3.0-only */
/*
	Raspberry Pi Pico 2 W (RP2350), stage X: core in QSPI flash, run in
	place through XIP; RAM dictionary only (newpico2.md).

	QSPI flash 0x10000000 - 0x10400000 (4M, W25Q32, 4K sectors).
	SRAM 0x20000000 - 0x20082000 (520K): SRAM0-7 512K striped,
	SRAM8/9 4K each at 0x20080000 / 0x20081000 (unused here).

	FLASH    0x10000000  3.5M  core (read-only at run time: words/flash.s)
	FSFLASH  0x10380000  512K  file system area (stage F): a tar archive written
	                           from the host (make fs-flash), nothing linked into it
	RAM      0x20000000  504K  RAM dictionary, stacks, tasks
	PVFLASH  0x2007E000    8K  pvalue arenas (SRAM, not persistent)

	SRAM is not zero at power up: the startup clears RAM and PVFLASH.
	OpenOCD's flash work area (0x20010000, 64K, backed up) is inside RAM:
	reset after flash operations.
*/
OUTPUT_ARCH( "riscv" )
ENTRY( _start )

PVFLASH_PAGE = 1K;
PVFLASH_CELL = 4;
PVFLASH_ERASED = 0x00000000;
PVFLASH_SIZE = 8K;
RAM_ORIGIN = 0x20000000;
RAM_SIZE = 512K - PVFLASH_SIZE;
PVFLASH_ORIGIN = RAM_ORIGIN + RAM_SIZE;

/* file system area (filesys.md, newpico2.md stage F): the top 512K of the QSPI
   flash; fs.start / fs.end in the image (core/amforth32.ld) */
FS_ORIGIN = 0x10380000;
FS_SIZE = 512K;

/* !! Memory regions are defined early and their parameters MUST NOT be computed from object file symbols !! */
MEMORY
{
   FLASH (RX)    : ORIGIN = 0x10000000, LENGTH = 3584K
   RAM   (WAIXL) : ORIGIN = RAM_ORIGIN, LENGTH = RAM_SIZE
   PVFLASH(WRX)  : ORIGIN = PVFLASH_ORIGIN, LENGTH = PVFLASH_SIZE
   FSFLASH (R)   : ORIGIN = FS_ORIGIN, LENGTH = FS_SIZE
}

INCLUDE amforth32.ld
