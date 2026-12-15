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
	FATFLASH 0x10300000  512K  FAT area (common/fat.md): FAT12, written at run
	                           time by the FAT words; nothing linked into it
	FSFLASH  0x10380000  512K  file system area (stage F): a tar archive written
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

/* the top 1M of the QSPI flash, right after the pvalue arenas: the FAT
   area, then the file system area (filesys.md, newpico2.md stage F) at
   the very top, so fs.end is the end of the flash (the flash guard in
   words/flash.s allows writes below fs.end: the FAT area is inside it).
   fs.start / fs.end in the image (core/amforth32.ld); fat.start /
   fat.end below. FLASH shrinks when FS_SIZE or FAT_SIZE grows
   (fsappend.md F4). common/fat.md T1. */
FS_SIZE = 512K;
FAT_SIZE = 512K;

FLASH_ORIGIN = 0x10000000;
FLASH_SIZE = 4M - FS_SIZE - FAT_SIZE - PVFLASH_SIZE;
PVFLASH_ORIGIN = FLASH_ORIGIN + FLASH_SIZE;
FAT_ORIGIN = PVFLASH_ORIGIN + PVFLASH_SIZE;
FS_ORIGIN = FAT_ORIGIN + FAT_SIZE;
RAM_ORIGIN = 0x20000000;
RAM_SIZE = 512K;

/* !! Memory regions are defined early and their parameters MUST NOT be computed from object file symbols !! */
MEMORY
{
   FLASH (RX)    : ORIGIN = FLASH_ORIGIN, LENGTH = FLASH_SIZE
   RAM   (WAIXL) : ORIGIN = RAM_ORIGIN, LENGTH = RAM_SIZE
   PVFLASH(WRX)  : ORIGIN = PVFLASH_ORIGIN, LENGTH = PVFLASH_SIZE
   FATFLASH (R)  : ORIGIN = FAT_ORIGIN, LENGTH = FAT_SIZE
   FSFLASH (R)   : ORIGIN = FS_ORIGIN, LENGTH = FS_SIZE
}

/* FAT area bounds, as fs.start / fs.end in core/amforth32.ld */
PROVIDE( fat.start = FAT_ORIGIN );
PROVIDE( fat.end   = FAT_ORIGIN + FAT_SIZE );
ASSERT( fat.start % flash_page == 0 && fat.end % flash_page == 0, "*ERROR* FAT area is not flash_page aligned" )
ASSERT( fat.end <= FS_ORIGIN, "*ERROR* FAT area overlaps the file system area" )
ASSERT( fat.start >= PVFLASH_ORIGIN + PVFLASH_SIZE, "*ERROR* FAT area overlaps PVFLASH" )

INCLUDE amforth32.ld
