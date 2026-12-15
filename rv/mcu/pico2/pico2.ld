/* SPDX-License-Identifier: GPL-3.0-only */
/*
	Raspberry Pi Pico 2 W (RP2350): core in QSPI flash, run in place
	through XIP; flash dictionary written at run time (newpico2.md W).

	QSPI flash 0x10000000 - 0x10400000 (4M, W25Q32, 4K sectors).
	SRAM 0x20000000 - 0x20082000 (520K): SRAM0-7 512K striped,
	SRAM8/9 4K each at 0x20080000 / 0x20081000 (unused here).

	FLASH    0x10000000  3064K core, then the flash dictionary (dp0.flash up;
	                           written by words/flash.s)
	PVFLASH  0x102FE000    8K  pvalue arenas, 2 x 4K sectors (stage W3)
	FSFLASH  0x10300000    1M  file system area (stage F): a tar archive written
	                           from the host (make fs-flash), nothing linked into it
	RAM      0x20000000  512K  RAM dictionary, stacks, tasks

	SRAM is not zero at power up: the startup clears RAM.
	OpenOCD's flash work area (0x20010000, 64K, backed up) is inside RAM:
	reset after flash operations.
*/
OUTPUT_ARCH( "riscv" )
ENTRY( _start )

/* pvalue arenas in flash, just below the file system: one 4K erase
   sector per arena (decision 75); written by words/flash.s */
PVFLASH_PAGE = flash_page;
PVFLASH_CELL = flash_cell;
PVFLASH_ERASED = flash_erased;
PVFLASH_SIZE = 8K;

/* file system area (filesys.md, newpico2.md stage F): the top 1M of the QSPI
   flash, right after the pvalue arenas; fs.start / fs.end in the image
   (core/amforth32.ld). FLASH shrinks when FS_SIZE grows (fsappend.md F4). */
FS_SIZE = 1M;

FLASH_ORIGIN = 0x10000000;
FLASH_SIZE = 4M - FS_SIZE - PVFLASH_SIZE;
PVFLASH_ORIGIN = FLASH_ORIGIN + FLASH_SIZE;
FS_ORIGIN = PVFLASH_ORIGIN + PVFLASH_SIZE;
RAM_ORIGIN = 0x20000000;
RAM_SIZE = 512K;

/* !! Memory regions are defined early and their parameters MUST NOT be computed from object file symbols !! */
MEMORY
{
   FLASH (RX)    : ORIGIN = FLASH_ORIGIN, LENGTH = FLASH_SIZE
   RAM   (WAIXL) : ORIGIN = RAM_ORIGIN, LENGTH = RAM_SIZE
   PVFLASH(WRX)  : ORIGIN = PVFLASH_ORIGIN, LENGTH = PVFLASH_SIZE
   FSFLASH (R)   : ORIGIN = FS_ORIGIN, LENGTH = FS_SIZE
}

INCLUDE amforth32.ld
