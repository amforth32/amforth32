/* SPDX-License-Identifier: GPL-3.0-only */
/*
	Raspberry Pi Pico 2 W (RP2350), stage 1: everything in SRAM.

	SRAM 0x20000000 - 0x20082000 (520K): SRAM0-7 512K striped,
	SRAM8/9 4K each at 0x20080000 / 0x20081000 (unused here).

	FLASH    0x20000000  256K  code, dictionary, Forth "flash" (RAM stores)
	RAM      0x20040000  248K
	PVFLASH  0x2007E000    8K  pvalue arenas (RAM, erased = 0)

	SRAM is not zero at power up: the startup clears RAM, PVFLASH and
	the free part of FLASH (userdict), as QEMU would have them.
*/
OUTPUT_ARCH( "riscv" )
ENTRY( _start )

PVFLASH_PAGE = 1K;
PVFLASH_CELL = 4;
PVFLASH_ERASED = 0x00000000;
PVFLASH_SIZE = 8K;
RAM_ORIGIN = 0x20040000;
RAM_SIZE = 256K - PVFLASH_SIZE;
PVFLASH_ORIGIN = RAM_ORIGIN + RAM_SIZE;

/* !! Memory regions are defined early and their parameters MUST NOT be computed from object file symbols !! */
MEMORY
{
   FLASH (RWX)   : ORIGIN = 0x20000000, LENGTH = 256K
   RAM   (WAIXL) : ORIGIN = RAM_ORIGIN, LENGTH = RAM_SIZE
   PVFLASH(WRX)  : ORIGIN = PVFLASH_ORIGIN, LENGTH = PVFLASH_SIZE
}

INCLUDE amforth32.ld
