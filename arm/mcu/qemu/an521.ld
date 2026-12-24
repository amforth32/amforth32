/*

The mps2-an521 QEMU machine model emulates the Arm V2M-MPS2 board with the
AN521 FPGA image: the SSE-200 subsystem with two Cortex-M33 cores (FPU, DSP,
MPU each) and TrustZone. The cores boot Secure, as on the RP2350, and
AmForth runs all Secure: everything is linked at the Secure aliases.

Secure memory map (QEMU 11.1.3, info mtree):
	$10000000  SSRAM1, 4M (alias of $00000000): code, PVFLASH. CPU0's
	           boot vector table (INITSVTOR0 resets to $10000000)
	$30000000  SSE-200 SRAM, 128K (alias of $20000000)
	$38000000  SSRAM2/3, 4M (alias of $28000000): RAM
	$50200000  UART0 (alias of $40200000)

The MPCs in front of the SRAMs reset to all blocks Secure, so Secure
accesses need no set-up.

See https://www.qemu.org/docs/master/system/arm/mps2.html

*/

OUTPUT_FORMAT("elf32-littlearm")
OUTPUT_ARCH(arm)

PVFLASH_PAGE = flash_page;
PVFLASH_CELL = flash_cell;
PVFLASH_ERASED = flash_erased;
PVFLASH_SIZE = 8K;

/* !! Memory regions are defined early and their parameters MUST NOT be computed from object file symbols !! */
MEMORY
{
   FLASH(RX)   : ORIGIN = 0x10000000, LENGTH = 256K - PVFLASH_SIZE
   PVFLASH(RW) : ORIGIN = ORIGIN(FLASH) + LENGTH(FLASH), LENGTH = PVFLASH_SIZE
   RAM(WAIL)   : ORIGIN = 0x38000000, LENGTH = 256K
}

INCLUDE amforth32.ld
